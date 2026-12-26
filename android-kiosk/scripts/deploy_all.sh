#!/system/bin/sh
# EMERGENCY DEPLOY — runs in background via nohup
# Must kill crash loops FAST to stabilize ADB
exec > /data/local/tmp/deploy.log 2>&1

echo "=== EMERGENCY START ==="

# IMMEDIATELY kill all crashing services
for proc in com.android.phone com.android.incallui com.android.server.telecom com.android.systemui com.android.launcher3 com.google.android.gms com.google.android.googlequicksearchbox com.google.android.gsf com.android.vending; do
    am force-stop "$proc" 2>/dev/null
    kill $(pidof "$proc" 2>/dev/null) 2>/dev/null
done

# Wait for PM
i=0; while [ $i -lt 20 ]; do
    if pm list packages > /dev/null 2>&1; then break; fi
    sleep 0.5; i=$((i+1))
done

# Install APK
pm install -r -d -g /data/local/tmp/hsos.apk 2>&1

# Grant root to HS OS
UID_NUM=$(pm list packages -U com.hsos.kiosk 2>/dev/null | grep com.hsos.kiosk | awk '{print $2}' | sed 's/uid://')
[ -z "$UID_NUM" ] && UID_NUM=10217
magisk --sqlite "REPLACE INTO policies (uid, package_name, policy, until, logging, notification) VALUES ($UID_NUM, 'com.hsos.kiosk', 1, -1, 1, 1);" 2>&1

# Permissions
for p in android.permission.ACCESS_FINE_LOCATION android.permission.ACCESS_COARSE_LOCATION android.permission.CAMERA android.permission.READ_EXTERNAL_STORAGE android.permission.WRITE_EXTERNAL_STORAGE android.permission.READ_PHONE_STATE android.permission.RECORD_AUDIO android.permission.READ_CONTACTS android.permission.WRITE_CONTACTS; do
    pm grant --user 0 com.hsos.kiosk "$p" 2>/dev/null
done
for o in "SYSTEM_ALERT_WINDOW allow" "WRITE_SETTINGS allow" "CAMERA allow" "READ_EXTERNAL_STORAGE allow" "WRITE_EXTERNAL_STORAGE allow" "READ_PHONE_STATE allow" "RECORD_AUDIO allow" "READ_CONTACTS allow" "WRITE_CONTACTS allow"; do
    appops set com.hsos.kiosk $o 2>/dev/null
done

# AGGRESSIVELY kill + disable ALL crash sources
for i in 1 2 3 4 5; do
    for proc in com.android.phone com.android.incallui com.android.server.telecom com.android.services.telephony com.android.telephony com.android.systemui com.android.launcher3 com.google.android.gms com.google.android.googlequicksearchbox com.google.android.gsf com.android.vending; do
        am force-stop "$proc" 2>/dev/null
    done
    sleep 0.5
done

# Disable ALL
for pkg in com.android.phone com.android.incallui com.android.server.telecom com.android.services.telephony com.android.telephony com.android.launcher3 com.android.systemui com.google.android.googlequicksearchbox com.google.android.gms com.google.android.gsf com.android.vending com.android.dialer com.android.contacts com.android.deskclock com.android.calendar com.android.calculator2 com.android.camera2 com.android.email com.android.exchange com.android.music com.android.fmradio com.android.soundrecorder com.android.browser com.android.gallery3d com.android.mms com.android.messaging com.sprd.engineermode com.sprd.omacp com.sprd.validationtools com.sprd.systemupdate com.sprd.fileexplorer com.sprd.bootres com.sprd.uasetting com.lxt.ntorch com.adups.fota com.android.providers.contacts com.android.providers.calendar com.android.providers.media com.android.vpndialogs com.android.wallpapercropper com.android.stk com.android.fdn com.android.cellbroadcastreceiver com.android.bluetooth com.android.musicfx com.android.proxyhandler com.android.inputdevices com.android.providers.downloads com.android.providers.downloads.ui com.android.externalstorage com.android.printspooler com.android.certinstaller com.android.documentsui com.android.pacprocessor com.android.statementservice com.android.sharedstoragebackup com.android.calendarprovider com.android.carrierconfig com.google.android.packageinstaller com.google.android.onetimeinitializer com.google.android.backuptransport com.google.android.feedback com.google.android.partnersetup com.spread.cachefdn com.android.managedprovisioning com.android.fusedlocation com.android.drmclient; do
    pm disable-user --user 0 "$pkg" 2>/dev/null
done

# Kill AGAIN after disable
for i in 1 2 3 4 5 6 7 8 9 10; do
    for proc in com.android.phone com.android.incallui com.android.server.telecom com.android.services.telephony com.android.telephony com.android.systemui com.android.launcher3 com.google.android.gms com.google.android.googlequicksearchbox com.google.android.gsf; do
        am force-stop "$proc" 2>/dev/null
    done
    sleep 1
done

# Settings
settings put global package_verifier_enable 0 2>/dev/null
settings put global heads_up_notifications_enabled 0 2>/dev/null
settings put global policy_control "immersive.full=com.hsos.kiosk" 2>/dev/null
settings put system screen_off_timeout 2147483647 2>/dev/null
settings put global stay_on_while_plugged_in 3 2>/dev/null
settings put secure lockscreen.disabled 1 2>/dev/null
settings put system accelerometer_rotation 0 2>/dev/null
settings put system user_rotation 1 2>/dev/null
settings put global adb_enabled 1 2>/dev/null

# Final launch
am start -W -n com.hsos.kiosk/.KioskLauncherActivity 2>&1

echo "=== EMERGENCY COMPLETE ==="
