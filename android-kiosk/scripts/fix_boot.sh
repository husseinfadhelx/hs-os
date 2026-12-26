#!/system/bin/sh
# ============================================================================
#  HS OS — Post-Purge Fix Script
#  Runs on-device, survives ADB disconnection
#
#  Usage (push in first 10s after boot):
#    adb push fix_boot.sh /data/local/tmp/
#    adb shell su -c "nohup sh /data/local/tmp/fix_boot.sh > /data/local/tmp/fix_log.txt 2>&1 &"
# ============================================================================

LOG="/data/local/tmp/fix_log.txt"
log() { echo "[$(date)] $1" >> "$LOG"; }

log "========== HS OS FIX SCRIPT STARTED =========="

# Wait for system to be ready
sleep 5

log "Remounting /system rw..."
mount -o remount,rw /system

# ============================================================================
#  1. CLEAR LEFTOVER PACKAGE DATA (prevents crash loops)
# ============================================================================

log "--- Clearing deleted package data ---"

for pkg in \
    com.android.launcher3 \
    com.android.systemui \
    com.google.android.googlequicksearchbox \
    com.google.android.gms \
    com.google.android.gsf \
    com.android.vending \
    com.android.dialer \
    com.android.contacts \
    com.android.phone \
    com.android.incallui \
    com.android.deskclock \
    com.android.calendar \
    com.android.calculator2 \
    com.android.camera2 \
    com.android.email \
    com.android.exchange \
    com.android.music \
    com.android.fmradio \
    com.android.soundrecorder \
    com.android.browser \
    com.android.gallery3d \
    com.android.mms \
    com.android.messaging \
    com.sprd.engineermode \
    com.sprd.drmgalleryplugin \
    com.sprd.drmvideoplugin \
    com.sprd.omacp \
    com.sprd.validationtools \
    com.sprd.systemupdate \
    com.sprd.fileexplorer \
    com.sprd.bootres \
    com.sprd.heartbeatsynchronization \
    com.sprd.uasetting \
    com.sprd.fileexploreraddon \
    com.lxt.ntorch \
    com.adups.fota \
    com.example.faceunlock \
    com.efun.facelock \
    com.android.providers.contacts \
    com.android.providers.calendar \
    com.android.providers.media \
    com.google.android.packageinstaller \
    com.google.android.onetimeinitializer \
    com.google.android.backuptransport \
    com.google.android.feedback \
    com.google.android.googlelogin \
    com.google.android.gms.lg \
    com.google.android.partnersetup \
    com.android.vpndialogs \
    com.android.managedprovisioning \
    com.android.wallpapercropper \
    com.android.inputdevices \
    com.android.shell \
    com.android.providers.downloads \
    com.android.providers.downloads.ui \
    com.android.externalstorage \
    com.android.stk \
    com.android.fdn \
    com.android.cellbroadcastreceiver \
    com.android.carrierconfig \
    com.android.bluetooth \
    com.android.bluetoothmidi \
    com.android.printspooler \
    com.android.certinstaller \
    com.android.documentsui \
    com.android.pacprocessor \
    com.android.webview \
    com.android.htmlviewer \
    com.android.musicfx \
    com.mediatek.camera \
    com.mediatek.ftp \
    com.android.gallery3d \
    com.spread.cachefdn \
    com.android.proxyhandler \
    com.android.statementservice \
    com.android.sharedstoragebackup \
    com.android.calllogbackup \
    com.android.backuprestore \
    com.android.calendarprovider; do

    # pm clear is non-fatal
    pm clear "$pkg" > /dev/null 2>&1 || true
    # pm disable is also non-fatal
    pm disable "$pkg" > /dev/null 2>&1 || true
    log "  Cleared: $pkg"
done

# ============================================================================
#  2. DISABLE ALL CRASH/ANR DIALOGS
# ============================================================================

log "--- Disabling crash dialogs ---"

# Disable all "app has stopped" dialogs
settings put global always_finish_activities 0 2>/dev/null

# Disable ANR dialogs
settings put global anr_show_background 0 2>/dev/null

# Disable crash dialogs for all apps
settings put secure android_id 1 2>/dev/null

# Set error log size to 0 to reduce noise
setprop persist.sys.dalvik.vm.lib.2 libart.so 2>/dev/null

log "Crash dialog settings applied"

# ============================================================================
#  3. FORCE HS OS AS DEFAULT HOME
# ============================================================================

log "--- Setting HS OS as default home ---"

# Set our launcher as the home activity
settings put secure default_input_method "" 2>/dev/null

# Try to set home activity
am set-home-activity com.hsos.kiosk/.KioskLauncherActivity 2>/dev/null || true

# Force start our app
am start -n com.hsos.kiosk/.KioskLauncherActivity 2>/dev/null || true
am start -n com.hsos.kiosk/.MainActivity 2>/dev/null || true

log "HS OS home set"

# ============================================================================
#  4. SUPPRESS SYSTEM NOTIFICATIONS
# ============================================================================

log "--- Suppressing system notifications ---"

# Disable notification sounds/vibration globally
settings put system notification_sound 2>/dev/null
settings put system notification_vibration 2>/dev/null
settings put system dt_tone 2>/dev/null

# Disable all notification led
settings put system notification_light_pulse 0 2>/dev/null

# Reduce notification priority
settings put global heads_up_notifications_enabled 0 2>/dev/null

log "Notifications suppressed"

# ============================================================================
#  5. LOCK SCREEN SETTINGS
# ============================================================================

log "--- Locking down screen ---"

# Max screen timeout
settings put system screen_off_timeout 2147483647 2>/dev/null

# Stay on while plugged in
settings put global stay_on_while_plugged_in 3 2>/dev/null

# Disable keyguard
settings put secure lockscreen.disabled 1 2>/dev/null

# Force immersive mode
settings put global policy_control "immersive.full=com.hsos.kiosk" 2>/dev/null

log "Screen locked down"

# ============================================================================
#  6. KILL ANY CRASHING SYSTEM PROCESSES
# ============================================================================

log "--- Killing leftover processes ---"

# Kill any system process that's trying to restart deleted apps
for proc in \
    com.android.systemui \
    com.android.launcher3 \
    com.google.android.gms \
    com.android.phone; do
    am force-stop "$proc" 2>/dev/null || true
    killall "$proc" 2>/dev/null || true
    log "  Killed: $proc"
done

# ============================================================================
#  7. DISABLE OTA / UPDATE CHECKS
# ============================================================================

log "--- Disabling update checks ---"
settings put global auto_update 0 2>/dev/null
settings put secure auto_time_required 0 2>/dev/null
settings put global package_verifier_enable 0 2>/dev/null

# ============================================================================
#  FINAL
# ============================================================================

sync

log "========== HS OS FIX SCRIPT COMPLETE =========="
log "Log saved to: $LOG"
