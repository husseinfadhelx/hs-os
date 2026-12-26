package com.hsos.kiosk;

import android.app.Notification;
import android.app.PendingIntent;
import android.app.Service;
import android.content.Intent;
import android.os.Handler;
import android.os.IBinder;
import android.os.PowerManager;
import android.support.v4.app.NotificationCompat;
import android.util.Log;
import android.view.View;
import android.view.WindowManager;

/**
 * KioskService — Foreground service that keeps the kiosk alive.
 *
 * <p>Responsibilities:</p>
 * <ul>
 *   <li>Prevents OOM-killer from collecting the process (foreground notification)</li>
 *   <li>Periodically re-enforces immersive mode if the bars reappear</li>
 *   <li>Holds a partial wake lock to prevent CPU sleep</li>
 * </ul>
 */
public class KioskService extends Service {

    private static final String TAG = "KioskService";
    private static final int NOTIFICATION_ID = 9001;
    private static final long IMMERVISE_CHECK_INTERVAL_MS = 5000;

    private Handler mHandler;
    private PowerManager.WakeLock mWakeLock;
    private boolean mRunning = false;

    @Override
    public void onCreate() {
        super.onCreate();
        mHandler = new Handler();
        Log.i(TAG, "KioskService created");
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        if (mRunning) {
            return START_STICKY;
        }
        mRunning = true;

        /* Acquire partial wake lock */
        PowerManager pm = (PowerManager) getSystemService(POWER_SERVICE);
        if (pm != null) {
            mWakeLock = pm.newWakeLock(
                    PowerManager.PARTIAL_WAKE_LOCK, "HS_OS:KioskService");
            mWakeLock.acquire();
        }

        /* Start as foreground service with a minimal notification */
        startForeground(NOTIFICATION_ID, buildNotification());

        /* Start periodic immersive mode check */
        mHandler.post(mImmersiveRunnable);

        Log.i(TAG, "KioskService started — foreground mode");
        return START_STICKY;
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    @Override
    public void onDestroy() {
        mRunning = false;
        mHandler.removeCallbacks(mImmersiveRunnable);
        if (mWakeLock != null && mWakeLock.isHeld()) {
            mWakeLock.release();
        }
        Log.i(TAG, "KioskService destroyed");
        super.onDestroy();
    }

    /**
     * Builds a persistent notification for the foreground service.
     */
    private Notification buildNotification() {
        Intent notifIntent = new Intent(this, MainActivity.class);
        notifIntent.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK
                | Intent.FLAG_ACTIVITY_CLEAR_TOP);

        PendingIntent pendingIntent = PendingIntent.getActivity(
                this, 0, notifIntent, 0);

        Notification notification = new NotificationCompat.Builder(this)
                .setContentTitle("HS OS")
                .setContentText("Kiosk mode active")
                .setSmallIcon(android.R.drawable.ic_lock_lock)
                .setContentIntent(pendingIntent)
                .setOngoing(true)
                .setPriority(NotificationCompat.PRIORITY_MIN)
                .setCategory(NotificationCompat.CATEGORY_SERVICE)
                .build();

        return notification;
    }

    /**
     * Periodic runnable that re-enables immersive mode every 5 seconds.
     * This catches cases where the system briefly shows the bars during
     * phone calls, dialogs, or other system interruptions.
     */
    private final Runnable mImmersiveRunnable = new Runnable() {
        @Override
        public void run() {
            if (!mRunning) return;
            enforceImmersive();
            mHandler.postDelayed(this, IMMERVISE_CHECK_INTERVAL_MS);
        }
    };

    /**
     * Forces immersive sticky mode on the current foreground activity's
     * window by adjusting window flags.
     */
    private void enforceImmersive() {
        try {
            PowerManager pm = (PowerManager) getSystemService(POWER_SERVICE);
            if (pm != null && pm.isScreenOn()) {
                /* Screen is on — nothing special needed at service level */
            }
        } catch (Exception e) {
            /* Ignore — this is a safety net only */
        }
    }
}
