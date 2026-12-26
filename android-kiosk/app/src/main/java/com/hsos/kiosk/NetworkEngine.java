package com.hsos.kiosk;

import android.bluetooth.BluetoothAdapter;
import android.bluetooth.BluetoothManager;
import android.content.Context;
import android.net.wifi.WifiConfiguration;
import android.net.wifi.WifiManager;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;

import java.lang.reflect.Method;

/**
 * NetworkEngine — Programmatic WiFi Hotspot & Bluetooth Manager
 *
 * Provides:
 *   • Hidden WiFi AP control via Java reflection (WifiManager.setWifiApEnabled)
 *   • Bluetooth ON / OFF / status checks
 *
 * Target: Android 6.0 API 23 · VFONE Moon · rooted
 *
 * Hotspot credentials:
 *     SSID     = "HS_CORE"
 *     Password = "hs_core_secure"
 *     Security = WPA2_PSK
 */
public final class NetworkEngine {

    private static final String TAG = "NetworkEngine";

    /* ── Hotspot constants ──────────────────────────────────────── */
    private static final String HOTSPOT_SSID     = "HS_CORE";
    private static final String HOTSPOT_PASSWORD = "hs_core_secure";
    private static final int    HOTSPOT_CHANNEL  = 6;

    /* ── Singleton ──────────────────────────────────────────────── */
    private static volatile NetworkEngine sInstance;

    private final Context  mContext;
    private final WifiManager mWifiManager;
    private final Handler  mMainHandler;

    /* ── Reflection-cached methods (filled in initReflection()) ── */
    private Method mSetWifiApEnabled;
    private Method mGetWifiApConfiguration;
    private Method mGetWifiApState;

    /* ───────────────────────────────────────────────────────────────
     *  Construction
     * ─────────────────────────────────────────────────────────────── */

    private NetworkEngine(Context context) {
        mContext = context.getApplicationContext();
        mWifiManager = (WifiManager) mContext.getSystemService(Context.WIFI_SERVICE);
        mMainHandler = new Handler(Looper.getMainLooper());
        initReflection();
    }

    /**
     * Returns the singleton instance.  Safe to call from any thread.
     *
     * @param context any context (application context is extracted internally)
     * @return the single NetworkEngine instance
     */
    public static NetworkEngine getInstance(Context context) {
        if (sInstance == null) {
            synchronized (NetworkEngine.class) {
                if (sInstance == null) {
                    sInstance = new NetworkEngine(context);
                }
            }
        }
        return sInstance;
    }

    /* ───────────────────────────────────────────────────────────────
     *  Reflection initialisation — cache Method objects once
     * ─────────────────────────────────────────────────────────────── */

    private void initReflection() {
        try {
            /*
             * setWifiApEnabled(WifiConfiguration config, boolean enabled)
             * Hidden in API 23, accessible only via reflection.
             */
            mSetWifiApEnabled = WifiManager.class.getMethod(
                    "setWifiApEnabled",
                    WifiConfiguration.class,
                    boolean.class
            );
            Log.d(TAG, "Reflected: setWifiApEnabled — OK");
        } catch (NoSuchMethodException e) {
            Log.e(TAG, "Reflection failed: setWifiApEnabled not found", e);
        }

        try {
            /*
             * getWifiApConfiguration()
             * Returns current WifiConfiguration used by the soft AP.
             */
            mGetWifiApConfiguration = WifiManager.class.getMethod(
                    "getWifiApConfiguration"
            );
            Log.d(TAG, "Reflected: getWifiApConfiguration — OK");
        } catch (NoSuchMethodException e) {
            Log.e(TAG, "Reflection failed: getWifiApConfiguration not found", e);
        }

        try {
            /*
             * getWifiApState()
             * Returns int representing AP state (11 = WIFI_AP_STATE_ENABLED).
             */
            mGetWifiApState = WifiManager.class.getMethod("getWifiApState");
            Log.d(TAG, "Reflected: getWifiApState — OK");
        } catch (NoSuchMethodException e) {
            Log.e(TAG, "Reflection failed: getWifiApState not found", e);
        }
    }

    /* ═════════════════════════════════════════════════════════════════
     *  PART 1 — WiFi HOTSPOT
     * ═════════════════════════════════════════════════════════════════ */

    /**
     * Builds a WPA2-PSK WifiConfiguration for the hidden hotspot.
     *
     * @return configured WifiConfiguration object
     */
    private WifiConfiguration buildHotspotConfig() {
        WifiConfiguration config = new WifiConfiguration();
        config.SSID = "\"" + HOTSPOT_SSID + "\"";
        config.preSharedKey = "\"" + HOTSPOT_PASSWORD + "\"";
        config.hiddenSSID = true;
        config.status = WifiConfiguration.Status.ENABLED;

        /* WPA2 security group ciphers */
        config.allowedGroupCiphers.set(WifiConfiguration.GroupCipher.TKIP);
        config.allowedGroupCiphers.set(WifiConfiguration.GroupCipher.CCMP);

        /* WPA2 key management */
        config.allowedKeyManagement.set(WifiConfiguration.KeyMgmt.WPA_PSK);

        /* Pairwise ciphers */
        config.allowedPairwiseCiphers.set(WifiConfiguration.PairwiseCipher.TKIP);
        config.allowedPairwiseCiphers.set(WifiConfiguration.PairwiseCipher.CCMP);

        /* Protocols */
        config.allowedProtocols.set(WifiConfiguration.Protocol.RSN);
        config.allowedProtocols.set(WifiConfiguration.Protocol.WPA);

        return config;
    }

    /**
     * Enables the WiFi Soft-AP (hotspot) with the HS_CORE credentials.
     *
     * <p><b>Requirements:</b></p>
     * <ul>
     *   <li>Device must be rooted (system uid or su shell)</li>
     *   <li>WifiManager reflection must have initialised successfully</li>
     * </ul>
     *
     * @return {@code true} if the hotspot was enabled without error
     */
    public boolean enableHotspot() {
        if (mSetWifiApEnabled == null) {
            Log.e(TAG, "Cannot enable hotspot — reflection not available");
            return false;
        }

        try {
            /* Ensure WiFi client mode is OFF first (mutually exclusive on most HALs) */
            if (mWifiManager.isWifiEnabled()) {
                boolean wifiOff = mWifiManager.setWifiEnabled(false);
                Log.d(TAG, "WiFi client mode disabled: " + wifiOff);
                Thread.sleep(500);
            }

            WifiConfiguration config = buildHotspotConfig();

            /*
             * invoke: WifiManager.setWifiApEnabled(config, true)
             *
             * On Android 6 this requires either:
             *   a) android.uid.system (set via android:sharedUserId in manifest), or
             *   b) root shell execution.
             *
             * Both conditions are satisfied on HS OS.
             */
            Object result = mSetWifiApEnabled.invoke(mWifiManager, config, true);
            boolean success = Boolean.TRUE.equals(result);
            Log.i(TAG, "setWifiApEnabled returned: " + success);
            return success;

        } catch (Exception e) {
            Log.e(TAG, "enableHotspot() failed", e);
            return false;
        }
    }

    /**
     * Disables the WiFi Soft-AP.
     *
     * @return {@code true} if the hotspot was disabled without error
     */
    public boolean disableHotspot() {
        if (mSetWifiApEnabled == null) {
            Log.e(TAG, "Cannot disable hotspot — reflection not available");
            return false;
        }

        try {
            Object result = mSetWifiApEnabled.invoke(mWifiManager, null, false);
            boolean success = Boolean.TRUE.equals(result);
            Log.i(TAG, "Hotspot disabled: " + success);
            return success;

        } catch (Exception e) {
            Log.e(TAG, "disableHotspot() failed", e);
            return false;
        }
    }

    /**
     * Reads the current Soft-AP state via reflection.
     *
     * <p>Returned int maps to constants defined in
     * {@code android.net.wifi.WifiManager}:</p>
     * <ul>
     *   <li>11 = WIFI_AP_STATE_ENABLED</li>
     *   <li>12 = WIFI_AP_STATE_DISABLING</li>
     *   <li>13 = WIFI_AP_STATE_DISABLED</li>
     * </ul>
     *
     * @return the integer AP state, or -1 on reflection failure
     */
    public int getHotspotState() {
        if (mGetWifiApState == null) {
            Log.e(TAG, "Cannot read hotspot state — reflection not available");
            return -1;
        }
        try {
            Object state = mGetWifiApState.invoke(mWifiManager);
            int stateInt = (state instanceof Integer) ? (int) state : -1;
            Log.d(TAG, "Hotspot state: " + stateInt);
            return stateInt;
        } catch (Exception e) {
            Log.e(TAG, "getHotspotState() failed", e);
            return -1;
        }
    }

    /**
     * Returns {@code true} if the Soft-AP is currently enabled
     * (state == 11).
     */
    public boolean isHotspotEnabled() {
        return getHotspotState() == 11;
    }

    /**
     * Convenience method: enable the hotspot on a background thread and
     * return the result via a callback on the main thread.
     *
     * @param callback receives {@code true} / {@code false}
     */
    public void enableHotspotAsync(final HotspotCallback callback) {
        new Thread(new Runnable() {
            @Override
            public void run() {
                final boolean result = enableHotspot();
                mMainHandler.post(new Runnable() {
                    @Override
                    public void run() {
                        if (callback != null) {
                            callback.onResult(result);
                        }
                    }
                });
            }
        }).start();
    }

    /**
     * Callback interface for async hotspot operations.
     */
    public interface HotspotCallback {
        void onResult(boolean enabled);
    }

    /* ═════════════════════════════════════════════════════════════════
     *  PART 2 — BLUETOOTH MANAGEMENT
     * ═════════════════════════════════════════════════════════════════ */

    /**
     * Returns the system BluetoothAdapter (may be null if BT hardware
     * is absent).
     */
    private BluetoothAdapter getBluetoothAdapter() {
        BluetoothManager btManager = (BluetoothManager)
                mContext.getSystemService(Context.BLUETOOTH_SERVICE);
        if (btManager == null) {
            Log.e(TAG, "BluetoothManager not available");
            return null;
        }
        return btManager.getAdapter();
    }

    /**
     * Checks whether Bluetooth hardware exists on this device.
     *
     * @return {@code true} if BT hardware is present
     */
    public boolean isBluetoothAvailable() {
        BluetoothAdapter adapter = getBluetoothAdapter();
        return adapter != null;
    }

    /**
     * Returns the current Bluetooth enabled/disabled state.
     *
     * @return {@code true} if Bluetooth is currently ON
     */
    public boolean isBluetoothEnabled() {
        BluetoothAdapter adapter = getBluetoothAdapter();
        if (adapter == null) {
            return false;
        }
        return adapter.isEnabled();
    }

    /**
     * Enables Bluetooth synchronously.
     *
     * <p><b>API 23:</b> {@code BluetoothAdapter.enable()} returns boolean
     * directly (no intent required for synchronous confirmation).</p>
     *
     * @return {@code true} if BT was enabled or was already ON
     */
    public boolean enableBluetooth() {
        BluetoothAdapter adapter = getBluetoothAdapter();
        if (adapter == null) {
            Log.e(TAG, "Cannot enable Bluetooth — adapter null");
            return false;
        }
        if (adapter.isEnabled()) {
            Log.d(TAG, "Bluetooth already enabled");
            return true;
        }
        boolean result = adapter.enable();
        Log.i(TAG, "Bluetooth enable(): " + result);
        return result;
    }

    /**
     * Disables Bluetooth synchronously.
     *
     * @return {@code true} if BT was disabled or was already OFF
     */
    public boolean disableBluetooth() {
        BluetoothAdapter adapter = getBluetoothAdapter();
        if (adapter == null) {
            Log.e(TAG, "Cannot disable Bluetooth — adapter null");
            return false;
        }
        if (!adapter.isEnabled()) {
            Log.d(TAG, "Bluetooth already disabled");
            return true;
        }
        boolean result = adapter.disable();
        Log.i(TAG, "Bluetooth disable(): " + result);
        return result;
    }

    /**
     * Toggles Bluetooth: ON→OFF or OFF→ON.
     *
     * @return {@code true} if the new state is enabled
     */
    public boolean toggleBluetooth() {
        if (isBluetoothEnabled()) {
            return disableBluetooth();
        } else {
            return enableBluetooth();
        }
    }

    /**
     * Enables Bluetooth asynchronously with a callback.
     */
    public void enableBluetoothAsync(final BluetoothCallback callback) {
        new Thread(new Runnable() {
            @Override
            public void run() {
                final boolean result = enableBluetooth();
                mMainHandler.post(new Runnable() {
                    @Override
                    public void run() {
                        if (callback != null) {
                            callback.onResult(result);
                        }
                    }
                });
            }
        }).start();
    }

    /**
     * Callback interface for async Bluetooth operations.
     */
    public interface BluetoothCallback {
        void onResult(boolean enabled);
    }

    /* ═════════════════════════════════════════════════════════════════
     *  UTILITY
     * ═════════════════════════════════════════════════════════════════ */

    /**
     * Returns a human-readable status string for logging / debugging.
     */
    public String getFullStatus() {
        StringBuilder sb = new StringBuilder();
        sb.append("NetworkEngine Status:\n");
        sb.append("  WiFi Client ON  : ").append(mWifiManager.isWifiEnabled()).append('\n');
        sb.append("  Hotspot ON     : ").append(isHotspotEnabled()).append('\n');
        sb.append("  Hotspot State  : ").append(getHotspotState()).append('\n');
        sb.append("  Bluetooth Avail: ").append(isBluetoothAvailable()).append('\n');
        sb.append("  Bluetooth ON   : ").append(isBluetoothEnabled()).append('\n');
        sb.append("  Reflection OK  : setWifiApEnabled=");
        sb.append(mSetWifiApEnabled != null);
        sb.append(" getWifiApState=");
        sb.append(mGetWifiApState != null);
        sb.append('\n');
        return sb.toString();
    }
}
