package com.hsos.kiosk;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.util.Log;
import android.view.View;
import android.view.WindowManager;

/**
 * ScreenOnReceiver — Re-enforces immersive mode on screen events.
 *
 * <p>Listens for SCREEN_ON and SCREEN_OFF broadcasts.  On screen-on,
 * it sends an intent to MainActivity to re-apply immersive mode
 * (though MainActivity also does this in onResume).</p>
 */
public class ScreenOnReceiver extends BroadcastReceiver {

    private static final String TAG = "ScreenOnReceiver";

    @Override
    public void onReceive(Context context, Intent intent) {
        String action = intent.getAction();
        if (action == null) return;

        Log.d(TAG, "Screen event: " + action);

        if (Intent.ACTION_SCREEN_ON.equals(action)) {
            /* Launch MainActivity (singleTask — just brings it to front)
             * which will enforce immersive mode in onResume */
            Intent launchIntent = new Intent(context, MainActivity.class);
            launchIntent.addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK
                            | Intent.FLAG_ACTIVITY_CLEAR_TOP
                            | Intent.FLAG_ACTIVITY_SINGLE_TOP
                            | Intent.FLAG_ACTIVITY_NO_HISTORY
            );
            context.startActivity(launchIntent);
            Log.i(TAG, "Screen ON — re-launching MainActivity for immersive mode");
        }
    }
}
