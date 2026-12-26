package com.hsos.kiosk;

import android.app.Notification;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Intent;
import android.os.Binder;
import android.os.IBinder;
import android.support.v4.content.LocalBroadcastManager;
import android.util.Log;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.BufferedReader;
import java.io.BufferedWriter;
import java.io.IOException;
import java.io.InputStreamReader;
import java.io.OutputStreamWriter;
import java.io.PrintWriter;
import java.net.ServerSocket;
import java.net.Socket;
import java.net.SocketException;
import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;

/**
 * TcpMasterService — Background TCP Server for ESP32 Slave Nodes
 *
 * <p>Listens on port <b>8080</b> and accepts multiple concurrent ESP32
 * connections.  Each client is managed in its own thread via a cached
 * thread pool.  Incoming JSON telemetry is parsed and forwarded to the
 * UI layer through {@link LocalBroadcastManager}.</p>
 *
 * <h3>Broadcast Actions</h3>
 * <ul>
 *   <li>{@link #ACTION_TELEMETRY_RECEIVED} — new telemetry from an ESP32</li>
 *   <li>{@link #ACTION_CLIENT_CONNECTED}    — an ESP32 just connected</li>
 *   <li>{@link #ACTION_CLIENT_DISCONNECTED} — an ESP32 disconnected</li>
 *   <li>{@link #ACTION_RAW_MESSAGE}         — raw line for debugging</li>
 * </ul>
 *
 * <h3>Extra Keys</h3>
 * <ul>
 *   <li>{@link #EXTRA_CLIENT_ID}    — integer client identifier</li>
 *   <li>{@link #EXTRA_CLIENT_IP}    — remote IP string</li>
 *   <li>{@link #EXTRA_JSON_DATA}    — raw JSON string</li>
 *   <li>{@link #EXTRA_RAW_LINE}     — unprocessed line text</li>
 *   <li>{@link #EXTRA_TIMESTAMP}    — System.currentTimeMillis()</li>
 * </ul>
 *
 * Target: Android 6.0 API 23 · HS OS
 */
public class TcpMasterService extends Service {

    private static final String TAG = "TcpMasterService";

    /* ── Network ─────────────────────────────────────────────────── */
    public static final int SERVER_PORT = 8080;
    private ServerSocket mServerSocket;

    /* ── Thread management ───────────────────────────────────────── */
    private final ExecutorService mPool = Executors.newCachedThreadPool();
    private final AtomicBoolean mRunning = new AtomicBoolean(false);
    private final AtomicInteger mNextClientId = new AtomicInteger(0);

    /* ── Connected clients: clientId → ClientHandler ─────────────── */
    private final ConcurrentHashMap<Integer, ClientHandler> mClients =
            new ConcurrentHashMap<>();

    /* ── Binder (for bound-service callers) ──────────────────────── */
    private final IBinder mBinder = new LocalBinder();

    /* ── Broadcast Actions ───────────────────────────────────────── */
    public static final String ACTION_TELEMETRY_RECEIVED =
            "com.hsos.kiosk.ACTION_TELEMETRY_RECEIVED";
    public static final String ACTION_CLIENT_CONNECTED =
            "com.hsos.kiosk.ACTION_CLIENT_CONNECTED";
    public static final String ACTION_CLIENT_DISCONNECTED =
            "com.hsos.kiosk.ACTION_CLIENT_DISCONNECTED";
    public static final String ACTION_RAW_MESSAGE =
            "com.hsos.kiosk.ACTION_RAW_MESSAGE";

    /* ── Broadcast Extra Keys ────────────────────────────────────── */
    public static final String EXTRA_CLIENT_ID  = "client_id";
    public static final String EXTRA_CLIENT_IP  = "client_ip";
    public static final String EXTRA_JSON_DATA  = "json_data";
    public static final String EXTRA_RAW_LINE   = "raw_line";
    public static final String EXTRA_TIMESTAMP  = "timestamp";

    /* ── JSON field constants ────────────────────────────────────── */
    public static final String JSON_KEY_TYPE       = "type";
    public static final String JSON_KEY_CLIENT_ID  = "client_id";
    public static final String JSON_KEY_TIMESTAMP  = "timestamp";
    public static final String JSON_KEY_PAYLOAD    = "payload";
    public static final String JSON_KEY_COMMAND    = "command";
    public static final String JSON_KEY_PARAMS     = "params";
    public static final String JSON_KEY_STATUS     = "status";
    public static final String JSON_KEY_ERROR      = "error";

    /* ═════════════════════════════════════════════════════════════════
     *  Service Lifecycle
     * ═════════════════════════════════════════════════════════════════ */

    @Override
    public void onCreate() {
        super.onCreate();
        Log.i(TAG, "TcpMasterService created");
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        if (!mRunning.get()) {
            startServer();
        }
        /* If killed, restart automatically */
        return START_STICKY;
    }

    @Override
    public IBinder onBind(Intent intent) {
        if (!mRunning.get()) {
            startServer();
        }
        return mBinder;
    }

    @Override
    public void onDestroy() {
        stopServer();
        super.onDestroy();
        Log.i(TAG, "TcpMasterService destroyed");
    }

    /* ═════════════════════════════════════════════════════════════════
     *  Server Lifecycle
     * ═════════════════════════════════════════════════════════════════ */

    /**
     * Opens the server socket and spawns the accept loop on a
     * dedicated thread.
     */
    private void startServer() {
        mRunning.set(true);
        mPool.execute(new Runnable() {
            @Override
            public void run() {
                acceptLoop();
            }
        });
        Log.i(TAG, "TCP server starting on port " + SERVER_PORT);
    }

    /**
     * Stops the server socket, disconnects all clients, and shuts
     * down the thread pool.
     */
    private void stopServer() {
        mRunning.set(false);

        /* Close server socket so accept() throws and the loop exits */
        try {
            if (mServerSocket != null && !mServerSocket.isClosed()) {
                mServerSocket.close();
            }
        } catch (IOException e) {
            Log.e(TAG, "Error closing ServerSocket", e);
        }

        /* Disconnect every active client */
        for (Map.Entry<Integer, ClientHandler> entry : mClients.entrySet()) {
            entry.getValue().disconnect();
        }
        mClients.clear();

        /* Shut down thread pool */
        mPool.shutdownNow();
        Log.i(TAG, "TCP server stopped");
    }

    /* ═════════════════════════════════════════════════════════════════
     *  Accept Loop (runs on pool thread)
     * ═════════════════════════════════════════════════════════════════ */

    private void acceptLoop() {
        try {
            mServerSocket = new ServerSocket(SERVER_PORT);
            mServerSocket.setReuseAddress(true);
            Log.i(TAG, "ServerSocket bound to port " + SERVER_PORT);

            while (mRunning.get()) {
                try {
                    Socket clientSocket = mServerSocket.accept();
                    clientSocket.setTcpNoDelay(true);
                    clientSocket.setKeepAlive(true);

                    int clientId = mNextClientId.getAndIncrement();
                    String clientIp = clientSocket.getInetAddress().getHostAddress();

                    ClientHandler handler = new ClientHandler(clientId, clientSocket);
                    mClients.put(clientId, handler);
                    mPool.execute(handler);

                    Log.i(TAG, "Client connected: id=" + clientId + " ip=" + clientIp);
                    broadcastClientEvent(ACTION_CLIENT_CONNECTED, clientId, clientIp);

                } catch (SocketException e) {
                    if (mRunning.get()) {
                        Log.e(TAG, "Socket error in accept loop", e);
                    }
                    /* else: server was intentionally stopped */
                }
            }

        } catch (IOException e) {
            Log.e(TAG, "ServerSocket bind/accept failed", e);
        }
    }

    /* ═════════════════════════════════════════════════════════════════
     *  Client Handler — per-connection read/write thread
     * ═════════════════════════════════════════════════════════════════ */

    private class ClientHandler implements Runnable {

        final int mId;
        final Socket mSocket;
        final String mIp;
        BufferedReader mReader;
        PrintWriter mWriter;
        volatile boolean mDisconnected = false;

        ClientHandler(int id, Socket socket) {
            mId = id;
            mSocket = socket;
            mIp = socket.getInetAddress().getHostAddress();
        }

        @Override
        public void run() {
            try {
                mReader = new BufferedReader(
                        new InputStreamReader(mSocket.getInputStream(), "UTF-8"));
                mWriter = new PrintWriter(
                        new BufferedWriter(
                                new OutputStreamWriter(mSocket.getOutputStream(), "UTF-8")),
                        true);

                Log.d(TAG, "Client " + mId + " handler started");

                /* ── Read loop: one JSON line per iteration ────── */
                String line;
                while (!mDisconnected && (line = mReader.readLine()) != null) {
                    line = line.trim();
                    if (line.isEmpty()) {
                        continue;
                    }

                    Log.d(TAG, "Client " + mId + " ← " + line);

                    /* Broadcast raw line for debugging */
                    broadcastRawLine(mId, mIp, line);

                    /* Parse & broadcast structured telemetry */
                    processIncomingLine(mId, mIp, line);
                }

            } catch (SocketException e) {
                if (!mDisconnected) {
                    Log.w(TAG, "Client " + mId + " socket reset: " + e.getMessage());
                }
            } catch (IOException e) {
                if (!mDisconnected) {
                    Log.e(TAG, "Client " + mId + " I/O error", e);
                }
            } catch (Exception e) {
                Log.e(TAG, "Client " + mId + " unexpected error", e);
            } finally {
                disconnect();
                mClients.remove(mId);
                Log.i(TAG, "Client " + mId + " handler ended");
                broadcastClientEvent(ACTION_CLIENT_DISCONNECTED, mId, mIp);
            }
        }

        /**
         * Parses a single line as JSON and broadcasts it as telemetry.
         */
        private void processIncomingLine(int clientId, String clientIp, String line) {
            try {
                JSONObject json = new JSONObject(line);

                /* Attach metadata */
                json.put(JSON_KEY_CLIENT_ID, clientId);
                if (!json.has(JSON_KEY_TIMESTAMP)) {
                    json.put(JSON_KEY_TIMESTAMP, System.currentTimeMillis());
                }

                /* Broadcast structured JSON */
                Intent intent = new Intent(ACTION_TELEMETRY_RECEIVED);
                intent.putExtra(EXTRA_CLIENT_ID, clientId);
                intent.putExtra(EXTRA_CLIENT_IP, clientIp);
                intent.putExtra(EXTRA_JSON_DATA, json.toString());
                intent.putExtra(EXTRA_TIMESTAMP, System.currentTimeMillis());
                LocalBroadcastManager.getInstance(
                        TcpMasterService.this).sendBroadcast(intent);

                Log.d(TAG, "Telemetry broadcast for client " + clientId);

            } catch (JSONException e) {
                Log.w(TAG, "Non-JSON from client " + clientId + ": " + line);
            }
        }

        /**
         * Sends a raw string line to this client.
         *
         * @param line the line to send (a newline is appended automatically)
         * @return {@code true} if the write succeeded
         */
        synchronized boolean sendLine(String line) {
            if (mDisconnected || mWriter == null) {
                return false;
            }
            try {
                mWriter.println(line);
                mWriter.flush();
                return !mWriter.checkError();
            } catch (Exception e) {
                Log.e(TAG, "sendLine to client " + mId + " failed", e);
                return false;
            }
        }

        /**
         * Sends a JSONObject to this client as a single newline-terminated
         * line.
         *
         * @param json the JSONObject to send
         * @return {@code true} if the write succeeded
         */
        boolean sendJson(JSONObject json) {
            return sendLine(json.toString());
        }

        /**
         * Gracefully disconnects this client.
         */
        void disconnect() {
            mDisconnected = true;
            try {
                if (mReader != null) mReader.close();
            } catch (IOException ignored) { }
            try {
                if (mWriter != null) mWriter.close();
            } catch (Exception ignored) { }
            try {
                if (mSocket != null && !mSocket.isClosed()) mSocket.close();
            } catch (IOException ignored) { }
        }
    }

    /* ═════════════════════════════════════════════════════════════════
     *  PUBLIC API — Send commands to ESP32 nodes
     * ═════════════════════════════════════════════════════════════════ */

    /**
     * Builds a JSON command payload and sends it to a specific client.
     *
     * @param clientId the target client's integer id
     * @param command  the command string (e.g. "RELAY_ON", "READ_SENSOR")
     * @param params   optional key-value parameters (may be null)
     * @return {@code true} if the command was sent successfully
     */
    public boolean sendCommand(int clientId, String command, JSONObject params) {
        ClientHandler handler = mClients.get(clientId);
        if (handler == null) {
            Log.w(TAG, "sendCommand: client " + clientId + " not connected");
            return false;
        }

        try {
            JSONObject cmd = new JSONObject();
            cmd.put(JSON_KEY_TYPE, "command");
            cmd.put(JSON_KEY_COMMAND, command);
            cmd.put(JSON_KEY_TIMESTAMP, System.currentTimeMillis());
            if (params != null) {
                cmd.put(JSON_KEY_PARAMS, params);
            }

            boolean sent = handler.sendJson(cmd);
            Log.d(TAG, "Command '" + command + "' → client " + clientId + ": " + sent);
            return sent;

        } catch (JSONException e) {
            Log.e(TAG, "Failed to build command JSON", e);
            return false;
        }
    }

    /**
     * Sends the same command to <b>all</b> connected clients (broadcast).
     *
     * @param command the command string
     * @param params  optional parameters (may be null)
     * @return the number of clients that received the command
     */
    public int broadcastCommand(String command, JSONObject params) {
        int count = 0;
        for (Map.Entry<Integer, ClientHandler> entry : mClients.entrySet()) {
            if (sendCommand(entry.getKey(), command, params)) {
                count++;
            }
        }
        Log.i(TAG, "broadcastCommand '" + command + "' sent to " + count + " clients");
        return count;
    }

    /**
     * Sends a raw JSON string to a specific client.
     *
     * @param clientId target client id
     * @param jsonString raw JSON text
     * @return {@code true} on success
     */
    public boolean sendRawJson(int clientId, String jsonString) {
        ClientHandler handler = mClients.get(clientId);
        if (handler == null) {
            return false;
        }
        return handler.sendLine(jsonString);
    }

    /**
     * Returns the number of currently connected ESP32 nodes.
     */
    public int getConnectedClientCount() {
        return mClients.size();
    }

    /**
     * Returns an integer array of all currently connected client IDs.
     */
    public int[] getConnectedClientIds() {
        int[] ids = new int[mClients.size()];
        int i = 0;
        for (Integer id : mClients.keySet()) {
            ids[i++] = id;
        }
        return ids;
    }

    /**
     * Disconnects a specific client by id.
     */
    public void disconnectClient(int clientId) {
        ClientHandler handler = mClients.remove(clientId);
        if (handler != null) {
            handler.disconnect();
            Log.i(TAG, "Disconnected client " + clientId);
        }
    }

    /**
     * Disconnects all clients.
     */
    public void disconnectAllClients() {
        for (Map.Entry<Integer, ClientHandler> entry : mClients.entrySet()) {
            entry.getValue().disconnect();
        }
        mClients.clear();
        Log.i(TAG, "All clients disconnected");
    }

    /* ═════════════════════════════════════════════════════════════════
     *  BROADCAST HELPERS
     * ═════════════════════════════════════════════════════════════════ */

    /**
     * Broadcasts a client connection or disconnection event.
     */
    private void broadcastClientEvent(String action, int clientId, String clientIp) {
        Intent intent = new Intent(action);
        intent.putExtra(EXTRA_CLIENT_ID, clientId);
        intent.putExtra(EXTRA_CLIENT_IP, clientIp);
        intent.putExtra(EXTRA_TIMESTAMP, System.currentTimeMillis());
        LocalBroadcastManager.getInstance(this).sendBroadcast(intent);
    }

    /**
     * Broadcasts a raw message line for debugging.
     */
    private void broadcastRawLine(int clientId, String clientIp, String line) {
        Intent intent = new Intent(ACTION_RAW_MESSAGE);
        intent.putExtra(EXTRA_CLIENT_ID, clientId);
        intent.putExtra(EXTRA_CLIENT_IP, clientIp);
        intent.putExtra(EXTRA_RAW_LINE, line);
        intent.putExtra(EXTRA_TIMESTAMP, System.currentTimeMillis());
        LocalBroadcastManager.getInstance(this).sendBroadcast(intent);
    }

    /* ═════════════════════════════════════════════════════════════════
     *  JSON BUILDER HELPERS
     * ═════════════════════════════════════════════════════════════════ */

    /**
     * Creates a new command JSONObject with the given command name.
     *
     * @param command the command string
     * @return a new JSONObject with type=command set
     * @throws JSONException if something goes wrong (won't — keys are constant)
     */
    public static JSONObject createCommandJson(String command) throws JSONException {
        JSONObject json = new JSONObject();
        json.put(JSON_KEY_TYPE, "command");
        json.put(JSON_KEY_COMMAND, command);
        json.put(JSON_KEY_TIMESTAMP, System.currentTimeMillis());
        return json;
    }

    /**
     * Creates a command JSONObject with nested params.
     *
     * @param command the command string
     * @param params  the parameters object
     * @return a new JSONObject
     * @throws JSONException on error
     */
    public static JSONObject createCommandJson(String command, JSONObject params)
            throws JSONException {
        JSONObject json = createCommandJson(command);
        if (params != null) {
            json.put(JSON_KEY_PARAMS, params);
        }
        return json;
    }

    /**
     * Safely extracts a string field from a JSONObject, returning
     * {@code defaultValue} if the key is missing or not a string.
     */
    public static String jsonString(JSONObject json, String key, String defaultValue) {
        if (json == null || !json.has(key)) return defaultValue;
        try {
            return json.getString(key);
        } catch (JSONException e) {
            return defaultValue;
        }
    }

    /**
     * Safely extracts an integer field from a JSONObject.
     */
    public static int jsonInt(JSONObject json, String key, int defaultValue) {
        if (json == null || !json.has(key)) return defaultValue;
        try {
            return json.getInt(key);
        } catch (JSONException e) {
            return defaultValue;
        }
    }

    /* ═════════════════════════════════════════════════════════════════
     *  LocalBinder — allows Activity to call service methods directly
     * ═════════════════════════════════════════════════════════════════ */

    public class LocalBinder extends Binder {
        /**
         * Returns the outer service instance for direct method calls.
         */
        public TcpMasterService getService() {
            return TcpMasterService.this;
        }
    }
}
