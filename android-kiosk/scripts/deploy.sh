#!/bin/bash
#
# HS OS — Deployment & Privileged Installation Script
# Run from host PC:  bash deploy.sh
# Prerequisites: ADB accessible in PATH, device connected via USB
#

set -euo pipefail

# ── Configuration ──────────────────────────────────────────────────
APK_NAME="hs_os.apk"
APK_PATH="$(dirname "$0")/${APK_NAME}"
PACKAGE="com.hsos.kiosk"
PRIV_DIR="/system/priv-app/HS_OS"
PRIV_APK="${PRIV_DIR}/HS_OS.apk"
LOCK_DB="/data/system/locksettings.db"
LOCK_DB_WAL="/data/system/locksettings.db-wal"
LOCK_DB_SHM="/data/system/locksettings.db-shm"
GATEWAY_DB="/data/system/gatekeeper.password.db"
GATEWAY_PATTERN="/data/system/gatekeeper.pattern.db"

# ── Colours ────────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

log()  { echo -e "${CYAN}[HS-DEPLOY]${NC} $*"; }
ok()   { echo -e "${GREEN}[HS-DEPLOY]${NC} $*"; }
warn() { echo -e "${YELLOW}[HS-DEPLOY]${NC} $*"; }
fail() { echo -e "${RED}[HS-DEPLOY]${NC} $*"; exit 1; }

# ── Pre-flight checks ─────────────────────────────────────────────
echo ""
echo -e "${CYAN}══════════════════════════════════════════════════════${NC}"
echo -e "${CYAN}  HS OS — Privileged Deployment Script${NC}"
echo -e "${CYAN}══════════════════════════════════════════════════════${NC}"
echo ""

log "Checking ADB connection..."
adb devices | grep -qw "device$" || fail "No ADB device found. Check USB connection and enable USB debugging."
ok "ADB device connected."

log "Checking APK exists at: ${APK_PATH}"
[ -f "${APK_PATH}" ] || fail "APK not found: ${APK_PATH}"
ok "APK found ($(du -h "${APK_PATH}" | cut -f1))."

# ── 1. Gain root and remount /system ──────────────────────────────
log ""
log ">>> STEP 1: Root & remount /system"
adb root
sleep 2
adb remount
sleep 1
ok "/system partition mounted read-write."

# ── 2. Create priv-app directory and push APK ─────────────────────
log ""
log ">>> STEP 2: Install as privileged system app"
adb shell "mkdir -p ${PRIV_DIR}"
adb push "${APK_PATH}" "${PRIV_APK}"
ok "APK pushed to ${PRIV_APK}"

# ── 3. Set filesystem permissions ─────────────────────────────────
log ""
log ">>> STEP 3: Set filesystem permissions"
adb shell "chmod 755 ${PRIV_DIR}"
adb shell "chmod 644 ${PRIV_APK}"
ok "Directory: 755  APK: 644"

# ── 4. Set SELinux context for privileged app ─────────────────────
log ""
log ">>> STEP 4: Set SELinux context"
adb shell "chcon u:object_r:system_file:s0 ${PRIV_DIR}"
adb shell "chcon u:object_r:system_file:s0 ${PRIV_APK}"
ok "SELinux context: system_file"

# ── 5. Reboot to let Android recognise the priv-app ───────────────
log ""
log ">>> STEP 5: Reboot to register privileged app"
adb reboot
log "Waiting for device to come back online..."
adb wait-for-device
sleep 15
adb root
sleep 3
ok "Device back online."

# ── 6. Verify installation ────────────────────────────────────────
log ""
log ">>> STEP 6: Verify package is installed"
PKG_PATH=$(adb shell "pm path ${PACKAGE}" 2>/dev/null || echo "")
if echo "${PKG_PATH}" | grep -q "${PRIV_APK}"; then
    ok "Package confirmed installed at system privilege level."
else
    warn "Package not yet in priv-app — attempting manual register..."
    adb shell "pm install -r -d -g ${PRIV_APK}"
    sleep 3
    PKG_PATH=$(adb shell "pm path ${PACKAGE}" 2>/dev/null || echo "")
    echo "${PKG_PATH}" | grep -q "${PACKAGE}" || fail "Package installation failed."
    ok "Package installed via pm install."
fi

# ── 7. Grant all runtime permissions silently ─────────────────────
log ""
log ">>> STEP 7: Grant all runtime permissions"
RUNTIME_PERMISSIONS="
android.permission.ACCESS_COARSE_LOCATION
android.permission.ACCESS_FINE_LOCATION
android.permission.ACCESS_BACKGROUND_LOCATION
android.permission.BLUETOOTH
android.permission.BLUETOOTH_ADMIN
android.permission.BLUETOOTH_SCAN
android.permission.BLUETOOTH_CONNECT
android.permission.BLUETOOTH_ADVERTISE
android.permission.ACCESS_WIFI_STATE
android.permission.CHANGE_WIFI_STATE
android.permission.ACCESS_NETWORK_STATE
android.permission.CHANGE_NETWORK_STATE
android.permission.INTERNET
android.permission.NEARBY_WIFI_DEVICES
android.permission.CAMERA
android.permission.READ_EXTERNAL_STORAGE
android.permission.WRITE_EXTERNAL_STORAGE
android.permission.READ_PHONE_STATE
android.permission.CALL_PHONE
android.permission.READ_CONTACTS
android.permission.WRITE_CONTACTS
android.permission.GET_ACCOUNTS
android.permission.RECORD_AUDIO
android.permission.READ_CALENDAR
android.permission.WRITE_CALENDAR
android.permission.READ_SMS
android.permission.SEND_SMS
android.permission.RECEIVE_SMS
android.permission.RECEIVE_MMS
android.permission.RECEIVE_BOOT_COMPLETED
android.permission.VIBRATE
android.permission.WAKE_LOCK
android.permission.FOREGROUND_SERVICE
android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS
android.permission.USE_BIOMETRIC
android.permission.USE_FINGERPRINT
android.permission.USE_FULL_SCREEN_INTENT
android.permission.PACKAGE_USAGE_STATS
android.permission.WRITE_SETTINGS
android.permission.SYSTEM_ALERT_WINDOW
android.permission.INSTALL_PACKAGES
android.permission.DELETE_PACKAGES
android.permission.READ_LOGS
android.permission.DUMP
android.permission.SET_ANIMATION_SCALE
android.permission.MODIFY_AUDIO_SETTINGS
android.permission.BLUETOOTH_PRIVILEGED
android.permission.MASTER_CLEAR
android.permission.REBOOT
android.permission.STATUS_BAR
android.permission.STATUS_BAR_SERVICE
android.permission.EXPAND_STATUS_BAR
android.permission.READ_PRECISE_PHONE_STATE
android.permission.READ_PRIVILEGED_PHONE_STATE
android.permission.ACCESS_NOTIFICATION_POLICY
android.permission.INTERACT_ACROSS_USERS
android.permission.INTERACT_ACROSS_USERS_FULL
android.permission.MANAGE_USERS
android.permission.MOUNT_UNMOUNT_FILESYSTEMS
android.permission.MOUNT_FORMAT_FILESYSTEMS
android.permission.ACCESS_SURFACE_FLINGER
android.permission.READ_FRAME_BUFFER
android.permission.CONFIGURE_WIFI_DISPLAY
android.permission.MODIFY_PHONE_STATE
android.permission.PERFORM_IMS_SINGLE_REGISTRATION
android.permission.BROADCAST_STICKY
android.permission.CHANGE_COMPONENT_ENABLED_STATE
android.permission.GLOBAL_SEARCH
android.permission.SET_PREFERRED_APPLICATIONS
android.permission.BACKUP
android.permission.RETRIEVE_WINDOW_CONTENT
android.permission.SET_WALLPAPER
android.permission.SET_WALLPAPER_HINTS
android.permission.GLOBAL_SEARCH_CONTROL
android.permission.READ_USER_DICTIONARY
android.permission.WRITE_USER_DICTIONARY
android.permission.READ_SYNC_SETTINGS
android.permission.WRITE_SYNC_SETTINGS
android.permission.READ_SYNC_STATS
android.permission.SUBSCRIBED_FEEDS_READ
android.permission.SUBSCRIBED_FEEDS_WRITE
android.permission.READ_PROFILE
android.permission.WRITE_PROFILE
android.permission.READ_SOCIAL_STREAM
android.permission.WRITE_SOCIAL_STREAM
android.permission.READ_SMS
android.permission.RECEIVE_WAP_PUSH
android.permission.BIND_ACCESSIBILITY_SERVICE
android.permission.BIND_INPUT_METHOD
android.permission.BIND_NFC_SERVICE
android.permission.BIND_PRINT_SERVICE
android.permission.BIND_DEVICE_ADMIN
android.permission.BIND_NOTIFICATION_LISTENER_SERVICE
android.permission.BIND_VPN_SERVICE
android.permission.BIND_WALLPAPER
android.permission.BIND_APPWIDGET
android.permission.CONTROL_INCALL_EXPERIENCE
android.permission.MANAGE_APP_PERMISSIONS
android.permission.MANAGE_VOICE_KEYPHRASES
android.permission.MANAGE_DEBUG_LOGGING
android.permission.READ_SEARCH_PROVIDER_ADVICE
android.permission.SET_DEBUG_APP
android.permission.MOUNT_UNMOUNT_FILESYSTEMS
android.permission.READ_MEDIA_IMAGES
android.permission.READ_MEDIA_VIDEO
android.permission.READ_MEDIA_AUDIO
"

for perm in ${RUNTIME_PERMISSIONS}; do
    RESULT=$(adb shell "pm grant ${PACKAGE} ${perm}" 2>&1 || true)
    if echo "${RESULT}" | grep -qi "error\|not found\|unknown"; then
        :  # Silently skip permissions not supported on API 23
    fi
done
ok "All supported runtime permissions granted."

# ── 8. Grant special / app-ops permissions ────────────────────────
log ""
log ">>> STEP 8: Grant special permissions via appops"
APPOPS_PERMISSIONS="
SYSTEM_ALERT_WINDOW
WRITE_SETTINGS
RUN_IN_BACKGROUND
RUN_ANY_IN_BACKGROUND
START_FOREGROUND
ACCESS_NOTIFICATIONS
READ_PHONE_STATE
WRITE_CLIPBOARD
READ_CLIPBOARD
CAMERA
RECORD_AUDIO
COARSE_LOCATION
FINE_LOCATION
MONITOR_LOCATION
MONITOR_HIGH_POWER_LOCATION
READ_CONTACTS
WRITE_CONTACTS
USE_DATA
READ_SMS
WRITE_SMS
SEND_SMS
READ_MEDIA_IMAGES
READ_MEDIA_VIDEO
READ_MEDIA_AUDIO
NEARBY_WIFI_DEVICES
BLUETOOTH_SCAN
BLUETOOTH_ADVERTISE
BLUETOOTH_CONNECT
MANAGE_EXTERNAL_STORAGE
ACCESS_MEDIA_LOCATION
"

for op in ${APPOPS_PERMISSIONS}; do
    adb shell "appops set ${PACKAGE} ${op} allow" 2>/dev/null || true
done
ok "All appops set to allow."

# ── 9. Set privileged appops (requires root) ──────────────────────
log ""
log ">>> STEP 9: Set privileged appops via appops set"
adb shell "appops set ${PACKAGE} SYSTEM_ALERT_WINDOW allow" 2>/dev/null || true
adb shell "appops set ${PACKAGE} WRITE_SETTINGS allow" 2>/dev/null || true
adb shell "appops set ${PACKAGE} SEND_SMS allow" 2>/dev/null || true
adb shell "appops set ${PACKAGE} READ_SMS allow" 2>/dev/null || true
adb shell "appops set ${PACKAGE} CAMERA allow" 2>/dev/null || true
adb shell "appops set ${PACKAGE} RECORD_AUDIO allow" 2>/dev/null || true
adb shell "appops set ${PACKAGE} COARSE_LOCATION allow" 2>/dev/null || true
adb shell "appops set ${PACKAGE} FINE_LOCATION allow" 2>/dev/null || true
adb shell "appops set ${PACKAGE} READ_CONTACTS allow" 2>/dev/null || true
adb shell "appops set ${PACKAGE} WRITE_CONTACTS allow" 2>/dev/null || true
adb shell "appops set ${PACKAGE} READ_PHONE_STATE allow" 2>/dev/null || true
adb shell "appops set ${PACKAGE} RUN_IN_BACKGROUND allow" 2>/dev/null || true
adb shell "appops set ${PACKAGE} RUN_ANY_IN_BACKGROUND allow" 2>/dev/null || true
adb shell "appops set ${PACKAGE} START_FOREGROUND allow" 2>/dev/null || true
ok "Privileged appops applied."

# ── 10. Delete lock settings (bypass PIN / swipe / pattern) ───────
log ""
log ">>> STEP 10: Delete lock screen database"
adb shell "rm -f ${LOCK_DB}"      2>/dev/null || true
adb shell "rm -f ${LOCK_DB_WAL}"  2>/dev/null || true
adb shell "rm -f ${LOCK_DB_SHM}"  2>/dev/null || true
adb shell "rm -f ${GATEWAY_DB}"   2>/dev/null || true
adb shell "rm -f ${GATEWAY_PATTERN}" 2>/dev/null || true
ok "Lock databases deleted."

# ── 11. Disable lock screen via settings ──────────────────────────
log ""
log ">>> STEP 11: Disable lock screen via settings"
adb shell "settings put secure lockscreen.disabled 1"    2>/dev/null || true
adb shell "settings put global lock_screen_lock_after_timeout 0" 2>/dev/null || true
adb shell "settings put system lockscreen.disabled 1"    2>/dev/null || true
adb shell "settings put secure lock_pattern_autolock 0"  2>/dev/null || true
adb shell "settings put secure lockbolt.autolock 0"      2>/dev/null || true
adb shell "settings put secure lock_screen_allow_private_notifications 1" 2>/dev/null || true
adb shell "settings put global stay_on_while_plugged_in 3" 2>/dev/null || true
ok "Lock screen disabled via settings."

# ── 12. Set HS OS as default launcher ──────────────────────────────
log ""
log ">>> STEP 12: Set default home launcher"
adb shell "pm set-home-activity ${PACKAGE}/.MainActivity" 2>/dev/null || true
adb shell "cmd role add-role-holder android.app.role.HOME ${PACKAGE}" 2>/dev/null || true
adb shell "settings put secure default_input_method ${PACKAGE}" 2>/dev/null || true

# Clear any other home activities from resolver
adb shell "pm set-home-activity ${PACKAGE}/.KioskLauncherActivity" 2>/dev/null || true
ok "Default launcher set."

# ── 13. Disable developer options and ADB ─────────────────────────
log ""
log ">>> STEP 13: Lock down dev settings"
adb shell "settings put global development_settings_enabled 0" 2>/dev/null || true
adb shell "settings put global adb_enabled 0" 2>/dev/null || true
adb shell "settings put global adb_wifi_enabled 0" 2>/dev/null || true
adb shell "settings put global auto_update_enabled 0" 2>/dev/null || true
ok "Developer settings locked."

# ── 14. Final reboot into kiosk mode ──────────────────────────────
log ""
log ">>> STEP 14: Final reboot into kiosk mode"
adb shell "settings put system screen_off_timeout 2147483647" 2>/dev/null || true
adb shell "settings put global stay_on_while_plugged_in 3" 2>/dev/null || true
adb shell "svc power stayon true" 2>/dev/null || true
ok "Screen set to always-on."

log ""
log "Rebooting device..."
adb reboot

echo ""
echo -e "${GREEN}══════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}  HS OS — Deployment Complete${NC}"
echo -e "${GREEN}══════════════════════════════════════════════════════${NC}"
echo ""
log "Package:       ${PACKAGE}"
log "Priv-App Path: ${PRIV_APK}"
log "Launcher:      ${PACKAGE}/.KioskLauncherActivity"
log "TCP Server:    port 8080"
log "Hotspot:       HS_CORE / hs_core_secure"
log ""
log "Device will reboot into full kiosk mode."
log "No lock screen. No SystemUI. No launcher selection prompt."
log ""
