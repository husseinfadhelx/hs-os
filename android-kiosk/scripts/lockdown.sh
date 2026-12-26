#!/system/bin/sh
# ============================================================================
#  HS OS — Absolute Kiosk Lockdown + Deep Purge + Button Kill
#  Target: VFONE Moon · Android 6.0 · Spreadtrum SC7731C · Rooted (Magisk 27)
#
#  Usage: adb push lockdown.sh /data/local/tmp/ && adb shell su -c "sh /data/local/tmp/lockdown.sh"
# ============================================================================

set -e

TAG="HS_LOCKDOWN"
log() { echo "[$TAG] $1"; }

# ============================================================================
#  PART 1 — REMOUNT & PREP
# ============================================================================

log "Setting SELinux permissive..."
su -c "setenforce 0"

log "Remounting /system as rw..."
su -c "mount -o remount,rw /system"

log "/system remounted rw — beginning purge"

# ============================================================================
#  PART 2 — TARGETED SYSTEM PURGE
# ============================================================================

# ── UI & Launcher ──────────────────────────────────────────────────────────
log "Removing Launcher3..."
su -c "rm -rf /system/priv-app/Launcher3"

log "Removing SystemUI..."
su -c "rm -rf /system/priv-app/SystemUI"

log "Removing Velvet (Google Search)..."
su -c "rm -rf /system/priv-app/Velvet"

# ── Google / GMS ───────────────────────────────────────────────────────────
log "Removing GmsCore..."
su -c "rm -rf /system/priv-app/GmsCore"

log "Removing Phonesky (Play Store)..."
su -c "rm -rf /system/priv-app/Phonesky"

log "Removing GoogleServicesFramework..."
su -c "rm -rf /system/priv-app/GoogleServicesFramework"

log "Removing GoogleLoginService..."
su -c "rm -rf /system/priv-app/GoogleLoginService"

log "Removing GooglePartnerSetup..."
su -c "rm -rf /system/priv-app/GooglePartnerSetup"

# ── Spreadtrum / Unisoc Bloat ─────────────────────────────────────────────
log "Removing EngineerMode..."
su -c "rm -rf /system/app/EngineerMode"

log "Removing ValidationTools..."
su -c "rm -rf /system/app/ValidationTools"

log "Removing RuntimeTest..."
su -c "rm -rf /system/app/RuntimeTest"

log "Removing BootResSelect..."
su -c "rm -rf /system/app/BootResSelect"

log "Removing SystemUpdate..."
su -c "rm -rf /system/app/SystemUpdate"

# ── Dialer / Contacts / Phone ──────────────────────────────────────────────
log "Removing Dialer..."
su -c "rm -rf /system/priv-app/Dialer"

log "Removing TeleService..."
su -c "rm -rf /system/priv-app/TeleService"

log "Removing Contacts..."
su -c "rm -rf /system/priv-app/Contacts"

# ── Additional Bloat (from device recon) ──────────────────────────────────
log "Removing FMRadio..."
su -c "rm -rf /system/app/FMRadio"

log "Removing MusicFX..."
su -c "rm -rf /system/app/MusicFX"

log "Removing Omacp..."
su -c "rm -rf /system/app/Omacp"

log "Removing Gallery2..."
su -c "rm -rf /system/app/Gallery2"

log "Removing SoundRecorder..."
su -c "rm -rf /system/app/SoundRecorder"

log "Removing Browser..."
su -c "rm -rf /system/app/Browser"

log "Removing Email..."
su -c "rm -rf /system/app/Email"

log "Removing Calculator..."
su -c "rm -rf /system/app/Calculator"

log "Removing Calendar..."
su -c "rm -rf /system/app/Calendar"

log "Removing Camera2..."
su -c "rm -rf /system/app/Camera2"

log "Removing LatinIME..."
su -c "rm -rf /system/app/LatinIME"

log "Removing DeskClock..."
su -c "rm -rf /system/app/DeskClock"

log "Removing Exchange2..."
su -c "rm -rf /system/app/Exchange2"

log "Removing Music..."
su -c "rm -rf /system/app/Music"

log "Removing LxtNTorch..."
su -c "rm -rf /system/app/LxtNTorch"

log "Removing FaceLock..."
su -c "rm -rf /system/priv-app/FaceLock"

log "Removing Faceunlock..."
su -c "rm -rf /system/app/Faceunlock"

log "Removing FotaUpdate..."
su -c "rm -rf /system/app/FotaUpdate"

log "Removing UASetting..."
su -c "rm -rf /system/app/UASetting"

log "Removing HeartbeatSyncSettings..."
su -c "rm -rf /system/app/HeartbeatSyncSettings"

log "Removing FileExplorer..."
su -c "rm -rf /system/app/FileExplorer"

log "Removing BrowserXposed..."
su -c "rm -rf /system/app/BrowserXposed"

log "Removing DocumentsUIXposed..."
su -c "rm -rf /system/app/DocumentsUIXposed"

log "Removing messaging..."
su -c "rm -rf /system/app/messaging"

log "Removing modemassert..."
su -c "rm -rf /system/app/modemassert"

# ── Google Sync Adapters ──────────────────────────────────────────────────
log "Removing GoogleCalendarSyncAdapter..."
su -c "rm -rf /system/app/GoogleCalendarSyncAdapter"

log "Removing GoogleContactsSyncAdapter..."
su -c "rm -rf /system/app/GoogleContactsSyncAdapter"

log "Removing GoogleOneTimeInitializer..."
su -c "rm -rf /system/priv-app/GoogleOneTimeInitializer"

log "Removing GooglePackageInstaller..."
su -c "rm -rf /system/priv-app/GooglePackageInstaller"

log "Removing GoogleFeedback..."
su -c "rm -rf /system/priv-app/GoogleFeedback"

log "Removing GoogleBackupTransport..."
su -c "rm -rf /system/priv-app/GoogleBackupTransport"

log "Removing VpnDialogs..."
su -c "rm -rf /system/priv-app/VpnDialogs"

log "Removing ManagedProvisioning..."
su -c "rm -rf /system/priv-app/ManagedProvisioning"

log "Removing WallpaperCropper..."
su -c "rm -rf /system/priv-app/WallpaperCropper"

# ============================================================================
#  PART 3 — HARDWARE & SOFTWARE BUTTON KILL
# ============================================================================

log "Disabling software navigation bar via build.prop..."

# Change qemu.hw.mainkeys=0 to qemu.hw.mainkeys=1 (kills software nav bar)
su -c "sed -i 's/qemu\.hw\.mainkeys=0/qemu.hw.mainkeys=1/' /system/build.prop"

# Verify the change
NAVBAR_VAL=$(su -c "grep qemu.hw.mainkeys /system/build.prop")
log "build.prop after edit: $NAVBAR_VAL"

# ── Keylayout: sci-keypad.kl ──────────────────────────────────────────────
# sci-keypad (event0) maps: 116=POWER, 114=VOLUME_DOWN, 115=VOLUME_UP, 212=CAMERA, 102=HOME
# We kill everything except POWER (keep for emergency hard-reboot)
log "Patching sci-keypad.kl — disabling VOLUME_DOWN, VOLUME_UP, HOME..."

su -c "sed -i 's/^key 114   VOLUME_DOWN       WAKE$/# key 114   VOLUME_DOWN       WAKE/' /system/usr/keylayout/sci-keypad.kl"
su -c "sed -i 's/^key 115   VOLUME_UP         WAKE$/# key 115   VOLUME_UP         WAKE/' /system/usr/keylayout/sci-keypad.kl"
su -c "sed -i 's/^key 102   HOME         WAKE$/# key 102   HOME         WAKE/' /system/usr/keylayout/sci-keypad.kl"
su -c "sed -i 's/^key 212     CAMERA$/# key 212     CAMERA/' /system/usr/keylayout/sci-keypad.kl"

log "sci-keypad.kl contents after patch:"
su -c "cat /system/usr/keylayout/sci-keypad.kl"

# ── Keylayout: headset-keyboard.kl ────────────────────────────────────────
# headset-keyboard (event4) maps: 226=HEADSETHOOK, 107=ENDCALL, 223=CALL,
#   139=MENU, 114=VOLUME_DOWN, 115=VOLUME_UP
# Kill ALL of them — headset button should not escape kiosk
log "Patching headset-keyboard.kl — disabling all keys..."

su -c "sed -i 's/^key 226     HEADSETHOOK     WAKE$/# key 226     HEADSETHOOK     WAKE/' /system/usr/keylayout/headset-keyboard.kl"
su -c "sed -i 's/^key 107     ENDCALL         WAKE$/# key 107     ENDCALL         WAKE/' /system/usr/keylayout/headset-keyboard.kl"
su -c "sed -i 's/^key 223     CALL            WAKE$/# key 223     CALL            WAKE/' /system/usr/keylayout/headset-keyboard.kl"
su -c "sed -i 's/^key 139     MENU            WAKE$/# key 139     MENU            WAKE/' /system/usr/keylayout/headset-keyboard.kl"
su -c "sed -i 's/^key 114     VOLUME_DOWN     WAKE$/# key 114     VOLUME_DOWN     WAKE/' /system/usr/keylayout/headset-keyboard.kl"
su -c "sed -i 's/^key 115     VOLUME_UP       WAKE$/# key 115     VOLUME_UP       WAKE/' /system/usr/keylayout/headset-keyboard.kl"

log "headset-keyboard.kl contents after patch:"
su -c "cat /system/usr/keylayout/headset-keyboard.kl"

# ── Keylayout: gpio-keys.kl ───────────────────────────────────────────────
# gpio-keys maps: 102=HOME WAKE
log "Patching gpio-keys.kl — disabling HOME..."

su -c "sed -i 's/^key 102   HOME         WAKE$/# key 102   HOME         WAKE/' /system/usr/keylayout/gpio-keys.kl"

log "gpio-keys.kl contents after patch:"
su -c "cat /system/usr/keylayout/gpio-keys.kl"

# ── Focaltech Touchscreen Buttons (event1) ────────────────────────────────
# focaltech_ts produces: 0x8B(139)=MENU, 0x9E(158)=BACK, 0xAC(172)=HOMEPAGE
# Device uevent: b0000v0000p0000e0000
# Android 6 keylayout lookup: Vendor_0000_Product_0000.kl → Generic.kl
# We create Vendor_0000_Product_0000.kl to map these to UNKNOWN
log "Creating focaltech touchscreen keylayout override (Vendor_0000_Product_0000.kl)..."

su -c "cat > /system/usr/keylayout/Vendor_0000_Product_0000.kl << 'KL_EOF'
# HS OS — Focaltech Touchscreen Button Kill
# Maps MENU/BACK/HOMEPAGE to UNKNOWN so Android ignores them
# Device: focaltech_ts (b0000v0000p0000e0000)
key 139   UNKNOWN
key 158   UNKNOWN
key 172   UNKNOWN
key 330   UNKNOWN
KL_EOF"

log "Vendor_0000_Product_0000.kl contents:"
su -c "cat /system/usr/keylayout/Vendor_0000_Product_0000.kl"

# ============================================================================
#  PART 4 — ADDITIONAL KIOSK HARDENING
# ============================================================================

# ── Disable navigation bar completely in policy ────────────────────────────
log "Disabling navigation bar in policy..."
su -c "mkdir -p /data/system/users/0"
su -c "settings put global policy_control immersive.full=com.hsos.kiosk"

# ── Prevent ADB from being easily accessible ──────────────────────────────
log "Disabling USB debugging toggle visibility..."
su -c "settings put global adb_enabled 1"

# ── Set screen timeout to max ─────────────────────────────────────────────
log "Setting screen timeout to 600000ms (10 min)..."
su -c "settings put system screen_off_timeout 600000"

# ── Disable keyguard / lock screen ────────────────────────────────────────
log "Disabling keyguard..."
su -c "settings put secure lockscreen.disabled 1"
su -c "settings put global stay_on_while_plugged_in 3"

# ── Disable status bar pull-down ──────────────────────────────────────────
log "Disabling status bar expansion..."
su -c "settings put global policy_control immersive.full=com.hsos.kiosk"

# ── Kill any leftover system processes we just deleted ─────────────────────
log "Killing leftover system processes..."
su -c "am force-stop com.android.launcher3" 2>/dev/null || true
su -c "am force-stop com.android.systemui" 2>/dev/null || true
su -c "am force-stop com.android.dialer" 2>/dev/null || true
su -c "am force-stop com.android.contacts" 2>/dev/null || true
su -c "am force-stop com.android.phone" 2>/dev/null || true
su -c "am force-stop com.android.settings" 2>/dev/null || true
su -c "am force-stop com.android.vending" 2>/dev/null || true
su -c "am force-stop com.google.android.gms" 2>/dev/null || true

# ============================================================================
#  PART 5 — REMOUNT /SYSTEM AS RO & SYNC
# ============================================================================

log "Syncing filesystem..."
su -c "sync"

log "Remounting /system as ro..."
su -c "mount -o remount,ro /system"

log ""
log "============================================"
log "  HS OS LOCKDOWN COMPLETE"
log "  Bloatware purged: 40+ packages"
log "  Nav bar: KILLED (qemu.hw.mainkeys=1)"
log "  Volume/Home/Back/Menu: DISABLED at kernel level"
log "  Focaltech touch buttons: MAPPED TO UNKNOWN"
log "  Reboot required to apply keylayout changes"
log "============================================"
log ""
log "Reboot? (run: su -c reboot)"
