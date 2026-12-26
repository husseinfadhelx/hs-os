#!/system/bin/sh
# v5 — Ultra fast, kills crash sources in parallel
exec > /data/local/tmp/deploy.log 2>&1
echo "=== v5 START ==="

# IMMEDIATELY kill everything crashing
pkill -f com.android.phone 2>/dev/null
pkill -f com.android.incallui 2>/dev/null
pkill -f com.android.server.telecom 2>/dev/null
pkill -f com.android.services.telephony 2>/dev/null
pkill -f com.android.telephony 2>/dev/null
pkill -f com.android.systemui 2>/dev/null
pkill -f com.android.launcher3 2>/dev/null
pkill -f com.google.android.gms 2>/dev/null
pkill -f com.google.android.googlequicksearchbox 2>/dev/null
pkill -f com.google.android.gsf 2>/dev/null
pkill -f com.android.vending 2>/dev/null
pkill -f com.android.dialer 2>/dev/null
pkill -f com.android.contacts 2>/dev/null

# Disable ALL at once
pm disable-user --user 0 com.android.phone 2>/dev/null
pm disable-user --user 0 com.android.incallui 2>/dev/null
pm disable-user --user 0 com.android.server.telecom 2>/dev/null
pm disable-user --user 0 com.android.services.telephony 2>/dev/null
pm disable-user --user 0 com.android.telephony 2>/dev/null
pm disable-user --user 0 com.android.systemui 2>/dev/null
pm disable-user --user 0 com.android.launcher3 2>/dev/null
pm disable-user --user 0 com.google.android.googlequicksearchbox 2>/dev/null
pm disable-user --user 0 com.google.android.gms 2>/dev/null
pm disable-user --user 0 com.google.android.gsf 2>/dev/null
pm disable-user --user 0 com.android.vending 2>/dev/null
pm disable-user --user 0 com.android.dialer 2>/dev/null
pm disable-user --user 0 com.android.contacts 2>/dev/null
pm disable-user --user 0 com.android.deskclock 2>/dev/null
pm disable-user --user 0 com.android.calendar 2>/dev/null
pm disable-user --user 0 com.android.calculator2 2>/dev/null
pm disable-user --user 0 com.android.camera2 2>/dev/null
pm disable-user --user 0 com.android.email 2>/dev/null
pm disable-user --user 0 com.android.exchange 2>/dev/null
pm disable-user --user 0 com.android.music 2>/dev/null
pm disable-user --user 0 com.android.fmradio 2>/dev/null
pm disable-user --user 0 com.android.soundrecorder 2>/dev/null
pm disable-user --user 0 com.android.browser 2>/dev/null
pm disable-user --user 0 com.android.gallery3d 2>/dev/null
pm disable-user --user 0 com.android.mms 2>/dev/null
pm disable-user --user 0 com.android.messaging 2>/dev/null
pm disable-user --user 0 com.sprd.engineermode 2>/dev/null
pm disable-user --user 0 com.sprd.omacp 2>/dev/null
pm disable-user --user 0 com.sprd.validationtools 2>/dev/null
pm disable-user --user 0 com.sprd.systemupdate 2>/dev/null
pm disable-user --user 0 com.sprd.fileexplorer 2>/dev/null
pm disable-user --user 0 com.sprd.bootres 2>/dev/null
pm disable-user --user 0 com.sprd.uasetting 2>/dev/null
pm disable-user --user 0 com.lxt.ntorch 2>/dev/null
pm disable-user --user 0 com.adups.fota 2>/dev/null
pm disable-user --user 0 com.android.providers.contacts 2>/dev/null
pm disable-user --user 0 com.android.providers.calendar 2>/dev/null
pm disable-user --user 0 com.android.providers.media 2>/dev/null
pm disable-user --user 0 com.android.vpndialogs 2>/dev/null
pm disable-user --user 0 com.android.wallpapercropper 2>/dev/null
pm disable-user --user 0 com.android.stk 2>/dev/null
pm disable-user --user 0 com.android.cellbroadcastreceiver 2>/dev/null
pm disable-user --user 0 com.android.bluetooth 2>/dev/null
pm disable-user --user 0 com.android.musicfx 2>/dev/null
pm disable-user --user 0 com.android.proxyhandler 2>/dev/null
pm disable-user --user 0 com.android.externalstorage 2>/dev/null
pm disable-user --user 0 com.android.printspooler 2>/dev/null
pm disable-user --user 0 com.android.certinstaller 2>/dev/null
pm disable-user --user 0 com.android.documentsui 2>/dev/null
pm disable-user --user 0 com.android.pacprocessor 2>/dev/null
pm disable-user --user 0 com.android.statementservice 2>/dev/null
pm disable-user --user 0 com.android.sharedstoragebackup 2>/dev/null
pm disable-user --user 0 com.android.calendarprovider 2>/dev/null
pm disable-user --user 0 com.android.carrierconfig 2>/dev/null
pm disable-user --user 0 com.google.android.packageinstaller 2>/dev/null
pm disable-user --user 0 com.google.android.onetimeinitializer 2>/dev/null
pm disable-user --user 0 com.google.android.backuptransport 2>/dev/null
pm disable-user --user 0 com.google.android.feedback 2>/dev/null
pm disable-user --user 0 com.google.android.partnersetup 2>/dev/null
pm disable-user --user 0 com.spread.cachefdn 2>/dev/null
pm disable-user --user 0 com.android.managedprovisioning 2>/dev/null
pm disable-user --user 0 com.android.fusedlocation 2>/dev/null
pm disable-user --user 0 com.android.drmclient 2>/dev/null

echo "Disabled all"

# Kill again after disable
pkill -f com.android.phone 2>/dev/null
pkill -f com.android.systemui 2>/dev/null
pkill -f com.android.server.telecom 2>/dev/null
pkill -f com.android.incallui 2>/dev/null

# Install
pm install -r -d -g /data/local/tmp/hsos.apk 2>&1
echo "Install done"

# Grant root to HS OS via Magisk DB
# Try to find UID
UID_NUM=""
UID_LINE=$(dumpsys package com.hsos.kiosk 2>/dev/null | grep "userId=" | head -1)
if [ -n "$UID_LINE" ]; then
    UID_NUM=$(echo "$UID_LINE" | sed 's/.*userId=//;s/[^0-9].*//')
fi
if [ -z "$UID_NUM" ]; then
    UID_LINE=$(cat /data/system/packages.xml 2>/dev/null | grep -A1 "com.hsos.kiosk" | grep "userId" | head -1)
    if [ -n "$UID_LINE" ]; then
        UID_NUM=$(echo "$UID_LINE" | sed 's/.*userId="//;s/".*//')
    fi
fi
if [ -z "$UID_NUM" ]; then
    UID_NUM=10217
fi
echo "App UID: $UID_NUM"

# Grant root
magisk --sqlite "REPLACE INTO policies (uid, package_name, policy, until, logging, notification) VALUES ($UID_NUM, 'com.hsos.kiosk', 1, -1, 1, 1);" 2>&1
echo "Root grant done"

# Permissions
pm grant --user 0 com.hsos.kiosk android.permission.ACCESS_FINE_LOCATION 2>/dev/null
pm grant --user 0 com.hsos.kiosk android.permission.ACCESS_COARSE_LOCATION 2>/dev/null
pm grant --user 0 com.hsos.kiosk android.permission.CAMERA 2>/dev/null
pm grant --user 0 com.hsos.kiosk android.permission.READ_EXTERNAL_STORAGE 2>/dev/null
pm grant --user 0 com.hsos.kiosk android.permission.WRITE_EXTERNAL_STORAGE 2>/dev/null
pm grant --user 0 com.hsos.kiosk android.permission.READ_PHONE_STATE 2>/dev/null
pm grant --user 0 com.hsos.kiosk android.permission.RECORD_AUDIO 2>/dev/null
pm grant --user 0 com.hsos.kiosk android.permission.READ_CONTACTS 2>/dev/null
pm grant --user 0 com.hsos.kiosk android.permission.WRITE_CONTACTS 2>/dev/null
appops set com.hsos.kiosk SYSTEM_ALERT_WINDOW allow 2>/dev/null
appops set com.hsos.kiosk WRITE_SETTINGS allow 2>/dev/null

# Settings
settings put global package_verifier_enable 0 2>/dev/null
settings put global heads_up_notifications_enabled 0 2>/dev/null
settings put global policy_control "immersive.full=com.hsos.kiosk" 2>/dev/null
settings put system screen_off_timeout 2147483647 2>/dev/null
settings put global stay_on_while_plugged_in 3 2>/dev/null
settings put secure lockscreen.disabled 1 2>/dev/null
settings put system accelerometer_rotation 0 2>/dev/null
settings put system user_rotation 1 2>/dev/null

# Launch
am start -W -n com.hsos.kiosk/.KioskLauncherActivity 2>&1

touch /data/local/tmp/deploy_done
echo "=== v5 COMPLETE ==="
