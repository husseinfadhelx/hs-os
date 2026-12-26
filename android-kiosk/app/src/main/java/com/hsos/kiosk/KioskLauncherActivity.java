package com.hsos.kiosk;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
import android.os.Handler;
import android.util.Log;
import android.view.View;
import android.view.Window;
import android.view.WindowManager;
import java.io.DataOutputStream;
import java.io.IOException;

/**
 * KioskLauncherActivity — Home Launcher entry point.
 *
 * <p>Responds to HOME intent, runs system cleanup to suppress
 * crash dialogs from deleted packages, then launches MainActivity.</p>
 */
public class KioskLauncherActivity extends Activity {

    private static final String TAG = "KioskLauncher";

    /* ── Packages that were deleted from /system but may still have
     *    leftover data causing crash loops ─────────────────────── */
    private static final String[] DELETED_PACKAGES = {
            "com.android.launcher3",
            "com.android.systemui",
            "com.google.android.googlequicksearchbox",
            "com.google.android.gms",
            "com.google.android.gsf",
            "com.android.vending",
            "com.android.dialer",
            "com.android.contacts",
            "com.android.phone",
            "com.android.incallui",
            "com.android.deskclock",
            "com.android.calendar",
            "com.android.calculator2",
            "com.android.camera2",
            "com.android.email",
            "com.android.exchange",
            "com.android.music",
            "com.android.fmradio",
            "com.android.soundrecorder",
            "com.android.browser",
            "com.android.gallery3d",
            "com.android.mms",
            "com.android.messaging",
            "com.sprd.engineermode",
            "com.sprd.drmgalleryplugin",
            "com.sprd.drmvideoplugin",
            "com.sprd.omacp",
            "com.sprd.validationtools",
            "com.sprd.systemupdate",
            "com.sprd.fileexplorer",
            "com.sprd.bootres",
            "com.sprd.heartbeatsynchronization",
            "com.sprd.uasetting",
            "com.sprd.fileexploreraddon",
            "com.lxt.ntorch",
            "com.adups.fota",
            "com.example.faceunlock",
            "com.efun.facelock",
            "com.android.providers.contacts",
            "com.android.providers.calendar",
            "com.android.providers.media",
            "com.android.vpndialogs",
            "com.android.wallpapercropper",
            "com.android.stk",
            "com.android.fdn",
            "com.android.cellbroadcastreceiver",
            "com.android.bluetooth",
            "com.android.musicfx",
            "com.android.webview",
            "com.android.htmlviewer",
            "com.android.proxyhandler",
            "com.android.inputdevices",
            "com.android.shell",
            "com.android.providers.downloads",
            "com.android.providers.downloads.ui",
            "com.android.externalstorage",
            "com.android.printspooler",
            "com.android.certinstaller",
            "com.android.documentsui",
            "com.android.pacprocessor",
            "com.android.statementservice",
            "com.android.sharedstoragebackup",
            "com.android.calllogbackup",
            "com.android.backuprestore",
            "com.android.calendarprovider",
            "com.android.carrierconfig",
            "com.android.bluetoothmidi",
            "com.google.android.packageinstaller",
            "com.google.android.onetimeinitializer",
            "com.google.android.backuptransport",
            "com.google.android.feedback",
            "com.google.android.googlelogin",
            "com.google.android.partnersetup",
            "com.spread.cachefdn",
            "com.android.managedprovisioning",
    };

    private boolean mCleanupDone = false;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        /* Full-screen flags */
        requestWindowFeature(Window.FEATURE_NO_TITLE);
        getWindow().setFlags(
                WindowManager.LayoutParams.FLAG_FULLSCREEN
                        | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS
                        | WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON,
                WindowManager.LayoutParams.FLAG_FULLSCREEN
                        | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS
                        | WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        );

        /* Force immersive mode */
        getWindow().getDecorView().setSystemUiVisibility(
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                        | View.SYSTEM_UI_FLAG_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                        | View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                        | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
        );

        Log.i(TAG, "Kiosk launcher started — running cleanup");

        /* Run system cleanup on a background thread */
        if (!mCleanupDone) {
            mCleanupDone = true;
            new Thread(new Runnable() {
                @Override
                public void run() {
                    runSystemCleanup();
                }
            }).start();
        }

        /* Small delay to let cleanup start, then launch main UI */
        new Handler().postDelayed(new Runnable() {
            @Override
            public void run() {
                Intent mainIntent = new Intent(
                        KioskLauncherActivity.this, MainActivity.class);
                mainIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK
                        | Intent.FLAG_ACTIVITY_CLEAR_TOP
                        | Intent.FLAG_ACTIVITY_SINGLE_TOP
                        | Intent.FLAG_ACTIVITY_NO_HISTORY);
                startActivity(mainIntent);
                finish();
            }
        }, 500);
    }

    @Override
    protected void onResume() {
        super.onResume();
        getWindow().getDecorView().setSystemUiVisibility(
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                        | View.SYSTEM_UI_FLAG_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                        | View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                        | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                        | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
        );
    }

    @Override
    public void onBackPressed() {
        /* Do nothing — kiosk mode */
    }

    /* ═════════════════════════════════════════════════════════════════
     *  SYSTEM CLEANUP — Runs via root shell
     * ═════════════════════════════════════════════════════════════════ */

    /**
     * Executes a series of shell commands as root to:
     * 1. Clear leftover data for deleted packages (stops crash loops)
     * 2. Disable package verification (stops install/security dialogs)
     * 3. Suppress notification sounds
     * 4. Set immersive mode policy
     * 5. Kill any remaining crashing processes
     */
    private void runSystemCleanup() {
        try {
            Process process = Runtime.getRuntime().exec("su");
            DataOutputStream os = new DataOutputStream(process.getOutputStream());

            /* ── Clear deleted package data ─────────────────────── */
            for (String pkg : DELETED_PACKAGES) {
                os.writeBytes("pm clear " + pkg + " 2>/dev/null\n");
                os.writeBytes("pm disable " + pkg + " 2>/dev/null\n");
            }

            /* ── Suppress crash/ANR dialogs ────────────────────── */
            os.writeBytes("settings put global package_verifier_enable 0 2>/dev/null\n");
            os.writeBytes("settings put global heads_up_notifications_enabled 0 2>/dev/null\n");

            /* ── Disable notification sounds ───────────────────── */
            os.writeBytes("settings put system notification_sound 2>/dev/null\n");

            /* ── Force immersive mode policy ───────────────────── */
            os.writeBytes("settings put global policy_control immersive.full=com.hsos.kiosk 2>/dev/null\n");

            /* ── Kill leftover crashing processes ──────────────── */
            String[] killList = {
                    "com.android.launcher3",
                    "com.android.systemui",
                    "com.google.android.gms",
                    "com.google.android.googlequicksearchbox",
                    "com.android.phone",
                    "com.android.dialer",
                    "com.android.contacts",
            };
            for (String proc : killList) {
                os.writeBytes("am force-stop " + proc + " 2>/dev/null\n");
            }

            /* ── Screen settings ───────────────────────────────── */
            os.writeBytes("settings put system screen_off_timeout 2147483647 2>/dev/null\n");
            os.writeBytes("settings put global stay_on_while_plugged_in 3 2>/dev/null\n");
            os.writeBytes("settings put secure lockscreen.disabled 1 2>/dev/null\n");

            /* ── Force landscape rotation ──────────────────────── */
            os.writeBytes("settings put system accelerometer_rotation 0 2>/dev/null\n");
            os.writeBytes("settings put system user_rotation 1 2>/dev/null\n");

            os.flush();
            os.close();

            process.waitFor();
            Log.i(TAG, "System cleanup completed");

        } catch (IOException e) {
            Log.e(TAG, "System cleanup IO error", e);
        } catch (InterruptedException e) {
            Log.e(TAG, "System cleanup interrupted", e);
        }
    }
}
