package com.hsos.kiosk;

import android.app.Application;
import android.util.Log;

/**
 * HsOsApplication — Application entry point for HS OS.
 * Initialises singletons and global state on process creation.
 */
public class HsOsApplication extends Application {

    private static final String TAG = "HsOsApplication";

    @Override
    public void onCreate() {
        super.onCreate();
        Log.i(TAG, "HS OS Application starting...");

        /* Pre-initialise NetworkEngine singleton */
        NetworkEngine.getInstance(this);

        Log.i(TAG, "HS OS Application initialised.");
    }
}
