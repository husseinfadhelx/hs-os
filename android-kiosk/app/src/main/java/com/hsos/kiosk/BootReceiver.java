package com.hsos.kiosk;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.util.Log;

/**
 * BootReceiver — Starts the kiosk automatically on device boot.
 *
 * <p>Listens for BOOT_COMPLETED, QUICKBOOT_POWERON, and
 * LOCKED_BOOT_COMPLETED.  Launches KioskLauncherActivity which
 * immediately redirects to MainActivity.</p>
 */
public class BootReceiver extends BroadcastReceiver {

    private static final String TAG = "BootReceiver";

    @Override
    public void onReceive(Context context, Intent intent) {
        String action = intent.getAction();
        Log.i(TAG, "Boot broadcast received: " + action);

        /* Start the kiosk launcher */
        Intent launchIntent = new Intent(context, KioskLauncherActivity.class);
        launchIntent.addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK
                        | Intent.FLAG_ACTIVITY_CLEAR_TOP
                        | Intent.FLAG_ACTIVITY_SINGLE_TOP
        );
        context.startActivity(launchIntent);

        Log.i(TAG, "Kiosk launcher started from boot.");
    }
}
