package com.hsos.kiosk;

import android.content.BroadcastReceiver;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.ServiceConnection;
import android.os.Bundle;
import android.os.Handler;
import android.os.IBinder;
import android.support.v4.content.LocalBroadcastManager;
import android.app.Activity;
import android.util.Log;
import android.view.KeyEvent;
import android.view.View;
import android.view.Window;
import android.view.WindowManager;
import android.widget.CompoundButton;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.ToggleButton;

/**
 * MainActivity — HS OS Kiosk Control Panel
 *
 * <p>Layout: Left sidebar (250dp) + Right dashboard (FrameLayout fragment host)</p>
 *
 * <p>Responsibilities:</p>
 * <ul>
 *   <li>Enforce immersive sticky mode in onResume (hide status + nav bars)</li>
 *   <li>Bind toggle buttons to {@link NetworkEngine} for hotspot/BT/WiFi control</li>
 *   <li>Bind to {@link TcpMasterService} for TCP server lifecycle</li>
 *   <li>Receive {@link TcpMasterService} broadcasts and update sidebar telemetry</li>
 * </ul>
 *
 * Target: Android 6.0 API 23 · 960×480 landscape
 */
public class MainActivity extends Activity {

    private static final String TAG = "MainActivity";

    /* ── UI references ──────────────────────────────────────────── */
    private ToggleButton mToggleHotspot;
    private ToggleButton mToggleBluetooth;
    private ToggleButton mToggleWifi;
    private TextView     mTvTcpPort;
    private TextView     mTvTcpClientCount;
    private TextView     mTvTcpStatus;
    private TextView     mTvDebugLog;
    private ScrollView   mScrollDebugLog;

    /* ── Debug log buffer (last 80 lines max) ───────────────────── */
    private static final int MAX_DEBUG_LINES = 80;
    private final StringBuilder mDebugBuffer = new StringBuilder();
    private int mDebugLineCount = 0;

    /* ── NetworkEngine ──────────────────────────────────────────── */
    private NetworkEngine mNetworkEngine;

    /* ── TcpMasterService binding ───────────────────────────────── */
    private TcpMasterService mTcpService;
    private boolean mTcpBound = false;

    /* ── Broadcast receiver for TCP telemetry ───────────────────── */
    private final BroadcastReceiver mTcpReceiver = new BroadcastReceiver() {
        @Override
        public void onReceive(Context context, Intent intent) {
            String action = intent.getAction();
            if (action == null) return;

            switch (action) {
                case TcpMasterService.ACTION_TELEMETRY_RECEIVED:
                    handleTelemetry(intent);
                    break;
                case TcpMasterService.ACTION_CLIENT_CONNECTED:
                    handleClientConnected(intent);
                    break;
                case TcpMasterService.ACTION_CLIENT_DISCONNECTED:
                    handleClientDisconnected(intent);
                    break;
                case TcpMasterService.ACTION_RAW_MESSAGE:
                    handleRawMessage(intent);
                    break;
            }
        }
    };

    /* ── Service connection callback ────────────────────────────── */
    private final ServiceConnection mTcpConnection = new ServiceConnection() {
        @Override
        public void onServiceConnected(ComponentName name, IBinder service) {
            TcpMasterService.LocalBinder binder =
                    (TcpMasterService.LocalBinder) service;
            mTcpService = binder.getService();
            mTcpBound = true;
            Log.i(TAG, "TcpMasterService bound");

            /* Update UI with current state */
            updateTcpStatusUi();
            appendDebugLog("[SYS] TCP service connected");
        }

        @Override
        public void onServiceDisconnected(ComponentName name) {
            mTcpService = null;
            mTcpBound = false;
            Log.i(TAG, "TcpMasterService unbound");
            appendDebugLog("[SYS] TCP service disconnected");
        }
    };

    /* ── Handler for delayed UI updates ─────────────────────────── */
    private final Handler mHandler = new Handler();

    /* ═════════════════════════════════════════════════════════════════
     *  LIFECYCLE
     * ═════════════════════════════════════════════════════════════════ */

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        /* Full-screen window flags — hide status bar at creation */
        requestWindowFeature(Window.FEATURE_NO_TITLE);
        getWindow().setFlags(
                WindowManager.LayoutParams.FLAG_FULLSCREEN
                        | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS
                        | WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON,
                WindowManager.LayoutParams.FLAG_FULLSCREEN
                        | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS
                        | WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        );

        setContentView(R.layout.activity_main);

        /* Initialise NetworkEngine singleton */
        mNetworkEngine = NetworkEngine.getInstance(this);

        /* Bind all UI references */
        bindViews();

        /* Set up toggle button listeners */
        setupToggleListeners();

        /* Start and bind TcpMasterService */
        startTcpService();

        /* Register broadcast receivers */
        registerTcpReceivers();

        /* Initial UI state sync */
        syncToggleStates();
        appendDebugLog("[SYS] HS OS Kiosk initialized");
        appendDebugLog("[SYS] Screen: 960×480 · API 23");
        appendDebugLog("[SYS] NetworkEngine ready");

        /* ── KIOSK LOCKDOWN: Pin screen via native screen pinning ── */
        try {
            startLockTask();
            appendDebugLog("[SYS] Screen pinning ACTIVE");
        } catch (Exception e) {
            Log.w(TAG, "startLockTask failed: " + e.getMessage());
            appendDebugLog("[SYS] startLockTask failed (non-critical)");
        }
    }

    @Override
    protected void onResume() {
        super.onResume();
        enforceImmersiveMode();

        /* Re-sync toggle states in case system settings changed */
        syncToggleStates();
        updateTcpStatusUi();
    }

    @Override
    protected void onPause() {
        super.onPause();
    }

    /* ═════════════════════════════════════════════════════════════════
     *  KIOSK LOCKDOWN — Back, Key Events, Window Focus
     * ═════════════════════════════════════════════════════════════════ */

    /**
     * Kills the software back button.  Completely empty — no escape.
     */
    @Override
    public void onBackPressed() {
        /* Intentionally empty — back button is disabled in kiosk mode */
    }

    /**
     * Intercepts ALL physical key events at the Activity dispatch level
     * and consumes them before the OS can act on them.
     *
     * <p>Covers: VOLUME_UP, VOLUME_DOWN, MENU, BACK, HOME, POWER,
     * CAMERA, HEADSETHOOK, APP_SWITCH, and any other keycode.</p>
     *
     * @param event the incoming KeyEvent
     * @return {@code true} always — event is consumed and ignored
     */
    @Override
    public boolean dispatchKeyEvent(KeyEvent event) {
        /* Consume every key event — the OS never sees it */
        return true;
    }

    /**
     * Re-applies immersive mode aggressively every time the window
     * gains or loses focus.  This catches focus changes from:
     *   • Notification toasts
     *   • Permission dialogs
     *   • System UI overlays
     *   • Phone calls
     *   • Screen on/off transitions
     *
     * <p>The combination of flags completely eliminates both bars:</p>
     * <ul>
     *   <li>SYSTEM_UI_FLAG_IMMERSIVE_STICKY — bars auto-hide after swipe</li>
     *   <li>SYSTEM_UI_FLAG_FULLSCREEN — hide status bar</li>
     *   <li>SYSTEM_UI_FLAG_HIDE_NAVIGATION — hide navigation bar</li>
     *   <li>SYSTEM_UI_FLAG_LAYOUT_STABLE — prevent layout shift</li>
     *   <li>SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN — draw behind status bar</li>
     *   <li>SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION — draw behind nav bar</li>
     * </ul>
     */
    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus) {
            enforceImmersiveMode();
            Log.d(TAG, "Window focus regained — immersive re-enforced");
        }
    }

    @Override
    protected void onDestroy() {
        /* Unbind services */
        if (mTcpBound) {
            unbindService(mTcpConnection);
            mTcpBound = false;
        }

        /* Unregister broadcast receivers */
        LocalBroadcastManager.getInstance(this)
                .unregisterReceiver(mTcpReceiver);

        super.onDestroy();
    }

    /* ═════════════════════════════════════════════════════════════════
     *  IMMERSIVE MODE
     * ═════════════════════════════════════════════════════════════════ */

    /**
     * Forces immersive sticky mode, permanently hiding the status bar
     * and navigation bar.  Called from onResume so it re-applies after
     * any system interruption (calls, dialogs, etc.).
     *
     * <p>API 23 immersive sticky flags:</p>
     * <ul>
     *   <li>SYSTEM_UI_FLAG_IMMERSIVE_STICKY — bars auto-hide after swipe</li>
     *   <li>SYSTEM_UI_FLAG_FULLSCREEN — hide status bar</li>
     *   <li>SYSTEM_UI_FLAG_HIDE_NAVIGATION — hide navigation bar</li>
     *   <li>SYSTEM_UI_FLAG_LAYOUT_STABLE — prevent layout shift</li>
     *   <li>SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN — draw behind status bar</li>
     *   <li>SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION — draw behind nav bar</li>
     * </ul>
     */
    private void enforceImmersiveMode() {
        getWindow().getDecorView().setSystemUiVisibility(
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                        | View.SYSTEM_UI_FLAG_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                        | View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                        | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
        );

        /* Additionally, keep screen on and prevent sleep */
        getWindow().addFlags(
                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                        | WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED
                        | WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
        );

        Log.d(TAG, "Immersive mode enforced");
    }

    /* ═════════════════════════════════════════════════════════════════
     *  VIEW BINDING
     * ═════════════════════════════════════════════════════════════════ */

    private void bindViews() {
        mToggleHotspot    = (ToggleButton) findViewById(R.id.toggle_hotspot);
        mToggleBluetooth  = (ToggleButton) findViewById(R.id.toggle_bluetooth);
        mToggleWifi       = (ToggleButton) findViewById(R.id.toggle_wifi);
        mTvTcpPort        = (TextView)     findViewById(R.id.tv_tcp_port);
        mTvTcpClientCount = (TextView)     findViewById(R.id.tv_tcp_client_count);
        mTvTcpStatus      = (TextView)     findViewById(R.id.tv_tcp_status);
        mTvDebugLog       = (TextView)     findViewById(R.id.tv_debug_log);
        mScrollDebugLog   = (ScrollView)   findViewById(R.id.scroll_debug_log);
    }

    /* ═════════════════════════════════════════════════════════════════
     *  TOGGLE BUTTONS — NetworkEngine binding
     * ═════════════════════════════════════════════════════════════════ */

    private void setupToggleListeners() {

        /* ── Hotspot ────────────────────────────────────────────── */
        mToggleHotspot.setOnCheckedChangeListener(
                new CompoundButton.OnCheckedChangeListener() {
            @Override
            public void onCheckedChanged(CompoundButton buttonView,
                                         boolean isChecked) {
                if (isChecked) {
                    appendDebugLog("[NET] Enabling hotspot...");
                    mNetworkEngine.enableHotspotAsync(
                            new NetworkEngine.HotspotCallback() {
                        @Override
                        public void onResult(boolean enabled) {
                            appendDebugLog(enabled
                                    ? "[NET] Hotspot ON — SSID: HS_CORE"
                                    : "[NET] Hotspot FAILED");
                            /* Sync UI if it failed */
                            if (!enabled) {
                                mHandler.post(new Runnable() {
                                    @Override
                                    public void run() {
                                        mToggleHotspot.setChecked(false);
                                    }
                                });
                            }
                        }
                    });
                } else {
                    appendDebugLog("[NET] Disabling hotspot...");
                    boolean off = mNetworkEngine.disableHotspot();
                    appendDebugLog(off
                            ? "[NET] Hotspot OFF"
                            : "[NET] Hotspot disable FAILED");
                }
            }
        });

        /* ── Bluetooth ──────────────────────────────────────────── */
        mToggleBluetooth.setOnCheckedChangeListener(
                new CompoundButton.OnCheckedChangeListener() {
            @Override
            public void onCheckedChanged(CompoundButton buttonView,
                                         boolean isChecked) {
                if (isChecked) {
                    appendDebugLog("[BT] Enabling Bluetooth...");
                    mNetworkEngine.enableBluetoothAsync(
                            new NetworkEngine.BluetoothCallback() {
                        @Override
                        public void onResult(boolean enabled) {
                            appendDebugLog(enabled
                                    ? "[BT] Bluetooth ON"
                                    : "[BT] Bluetooth FAILED");
                            if (!enabled) {
                                mHandler.post(new Runnable() {
                                    @Override
                                    public void run() {
                                        mToggleBluetooth.setChecked(false);
                                    }
                                });
                            }
                        }
                    });
                } else {
                    appendDebugLog("[BT] Disabling Bluetooth...");
                    boolean off = mNetworkEngine.disableBluetooth();
                    appendDebugLog(off
                            ? "[BT] Bluetooth OFF"
                            : "[BT] Bluetooth disable FAILED");
                }
            }
        });

        /* ── WiFi ───────────────────────────────────────────────── */
        mToggleWifi.setOnCheckedChangeListener(
                new CompoundButton.OnCheckedChangeListener() {
            @Override
            public void onCheckedChanged(CompoundButton buttonView,
                                         final boolean isChecked) {
                android.net.wifi.WifiManager wm =
                        (android.net.wifi.WifiManager)
                                getApplicationContext().getSystemService(
                                        Context.WIFI_SERVICE);
                if (wm == null) {
                    appendDebugLog("[WIFI] WifiManager unavailable");
                    mToggleWifi.setChecked(false);
                    return;
                }

                try {
                    boolean result = wm.setWifiEnabled(isChecked);
                    appendDebugLog(isChecked
                            ? "[WIFI] " + (result ? "WiFi ON" : "WiFi FAILED")
                            : "[WIFI] " + (result ? "WiFi OFF" : "WiFi disable FAILED"));
                    if (!result) {
                        mHandler.post(new Runnable() {
                            @Override
                            public void run() {
                                mToggleWifi.setChecked(!isChecked);
                            }
                        });
                    }
                } catch (SecurityException e) {
                    appendDebugLog("[WIFI] Permission denied: " + e.getMessage());
                    mHandler.post(new Runnable() {
                        @Override
                        public void run() {
                            mToggleWifi.setChecked(!isChecked);
                        }
                    });
                }
            }
        });
    }

    /**
     * Reads the current hardware state and sets each toggle button to
     * match, without triggering the OnCheckedChangeListener.
     */
    private void syncToggleStates() {
        /* Suppress listeners during sync to avoid toggle feedback loops */
        mToggleHotspot.setOnCheckedChangeListener(null);
        mToggleBluetooth.setOnCheckedChangeListener(null);
        mToggleWifi.setOnCheckedChangeListener(null);

        /* Hotspot */
        mToggleHotspot.setChecked(mNetworkEngine.isHotspotEnabled());

        /* Bluetooth */
        mToggleBluetooth.setChecked(mNetworkEngine.isBluetoothEnabled());

        /* WiFi */
        android.net.wifi.WifiManager wm =
                (android.net.wifi.WifiManager)
                        getApplicationContext().getSystemService(
                                Context.WIFI_SERVICE);
        boolean wifiOn = (wm != null) && wm.isWifiEnabled();
        mToggleWifi.setChecked(wifiOn);

        /* Re-attach listeners */
        setupToggleListeners();

        Log.d(TAG, "Toggle states synced — Hotspot:" + mNetworkEngine.isHotspotEnabled()
                + " BT:" + mNetworkEngine.isBluetoothEnabled()
                + " WiFi:" + wifiOn);
    }

    /* ═════════════════════════════════════════════════════════════════
     *  TcpMasterService — Start, Bind, Broadcast Receiver
     * ═════════════════════════════════════════════════════════════════ */

    private void startTcpService() {
        Intent serviceIntent = new Intent(this, TcpMasterService.class);
        startService(serviceIntent);
        bindService(serviceIntent, mTcpConnection, Context.BIND_AUTO_CREATE);
    }

    private void registerTcpReceivers() {
        IntentFilter filter = new IntentFilter();
        filter.addAction(TcpMasterService.ACTION_TELEMETRY_RECEIVED);
        filter.addAction(TcpMasterService.ACTION_CLIENT_CONNECTED);
        filter.addAction(TcpMasterService.ACTION_CLIENT_DISCONNECTED);
        filter.addAction(TcpMasterService.ACTION_RAW_MESSAGE);

        LocalBroadcastManager.getInstance(this)
                .registerReceiver(mTcpReceiver, filter);
    }

    /* ═════════════════════════════════════════════════════════════════
     *  BROADCAST HANDLERS — TCP Events
     * ═════════════════════════════════════════════════════════════════ */

    private void handleTelemetry(Intent intent) {
        int clientId = intent.getIntExtra(TcpMasterService.EXTRA_CLIENT_ID, -1);
        String clientIp = intent.getStringExtra(TcpMasterService.EXTRA_CLIENT_IP);
        String jsonData = intent.getStringExtra(TcpMasterService.EXTRA_JSON_DATA);

        appendDebugLog("[TCP←C" + clientId + "] " + jsonData);
        updateTcpStatusUi();
    }

    private void handleClientConnected(Intent intent) {
        int clientId = intent.getIntExtra(TcpMasterService.EXTRA_CLIENT_ID, -1);
        String clientIp = intent.getStringExtra(TcpMasterService.EXTRA_CLIENT_IP);

        appendDebugLog("[TCP] Slave connected: C" + clientId + " @ " + clientIp);
        updateTcpStatusUi();
    }

    private void handleClientDisconnected(Intent intent) {
        int clientId = intent.getIntExtra(TcpMasterService.EXTRA_CLIENT_ID, -1);

        appendDebugLog("[TCP] Slave disconnected: C" + clientId);
        updateTcpStatusUi();
    }

    private void handleRawMessage(Intent intent) {
        int clientId = intent.getIntExtra(TcpMasterService.EXTRA_CLIENT_ID, -1);
        String rawLine = intent.getStringExtra(TcpMasterService.EXTRA_RAW_LINE);

        /* Raw messages are logged but don't duplicate telemetry */
        Log.d(TAG, "Raw from C" + clientId + ": " + rawLine);
    }

    /* ═════════════════════════════════════════════════════════════════
     *  UI UPDATE HELPERS
     * ═════════════════════════════════════════════════════════════════ */

    /**
     * Refreshes the TCP status display in the sidebar based on
     * the current state of the bound TcpMasterService.
     */
    private void updateTcpStatusUi() {
        mHandler.post(new Runnable() {
            @Override
            public void run() {
                if (mTcpBound && mTcpService != null) {
                    int count = mTcpService.getConnectedClientCount();
                    mTvTcpClientCount.setText(String.valueOf(count));

                    if (count > 0) {
                        mTvTcpStatus.setText("ACTIVE");
                        mTvTcpStatus.setTextColor(
                                getResources().getColor(R.color.accent_green));
                    } else {
                        mTvTcpStatus.setText("LISTENING");
                        mTvTcpStatus.setTextColor(
                                getResources().getColor(R.color.accent_cyan));
                    }
                } else {
                    mTvTcpClientCount.setText("0");
                    mTvTcpStatus.setText("UNBOUND");
                    mTvTcpStatus.setTextColor(
                            getResources().getColor(R.color.status_off));
                }
            }
        });
    }

    /**
     * Appends a timestamped line to the debug log panel and auto-
     * scrolls to the bottom.
     *
     * @param message the log line to append
     */
    private void appendDebugLog(final String message) {
        mHandler.post(new Runnable() {
            @Override
            public void run() {
                /* Format: [HH:MM:SS] message */
                long now = System.currentTimeMillis();
                int secs = (int) ((now / 1000) % 60);
                int mins = (int) ((now / 60000) % 60);
                int hrs   = (int) ((now / 3600000) % 24);
                String timestamp = String.format("[%02d:%02d:%02d] ", hrs, mins, secs);

                mDebugLineCount++;
                mDebugBuffer.append(timestamp).append(message).append('\n');

                /* Trim to last MAX_DEBUG_LINES lines */
                if (mDebugLineCount > MAX_DEBUG_LINES) {
                    int idx = 0;
                    int lineNum = 0;
                    while (idx < mDebugBuffer.length() && lineNum < 1) {
                        if (mDebugBuffer.charAt(idx) == '\n') {
                            lineNum++;
                        }
                        idx++;
                    }
                    if (idx < mDebugBuffer.length()) {
                        mDebugBuffer.delete(0, idx);
                        mDebugLineCount = MAX_DEBUG_LINES;
                    }
                }

                mTvDebugLog.setText(mDebugBuffer.toString());
                mScrollDebugLog.fullScroll(View.FOCUS_DOWN);
            }
        });
    }

    /**
     * Clears the debug log panel.
     */
    private void clearDebugLog() {
        mDebugBuffer.setLength(0);
        mDebugLineCount = 0;
        mTvDebugLog.setText("");
    }

    /* ═════════════════════════════════════════════════════════════════
     *  PUBLIC API — For Fragments in dashboard_container
     * ═════════════════════════════════════════════════════════════════ */

    /**
     * Returns the bound TcpMasterService instance, or null if unbound.
     * Fragments loaded into dashboard_container can call this via
     * ((MainActivity) getActivity()).getTcpService()
     *
     * @return the TcpMasterService, or null
     */
    public TcpMasterService getTcpService() {
        return mTcpService;
    }

    /**
     * Returns the NetworkEngine singleton.
     */
    public NetworkEngine getNetworkEngine() {
        return mNetworkEngine;
    }

    /**
     * Returns the debug log ScrollView so fragments can scroll it.
     */
    public ScrollView getDebugScrollPane() {
        return mScrollDebugLog;
    }
}
