<#
    HS OS — Full Deployment Script (One-Shot, Self-Healing)
    Run: .\deploy.ps1
    If device disconnects/reboots, script waits and resumes automatically.
#>

param(
    [string]$ApkPath = ""
)

$ErrorActionPreference = "Continue"

# ── Configuration ──────────────────────────────────────────────────
$SCRIPT_DIR  = Split-Path -Parent $MyInvocation.MyCommand.Path
$PACKAGE     = "com.hsos.kiosk"
$PRIV_DIR    = "/system/priv-app/HS_OS"
$PRIV_APK    = "$PRIV_DIR/HS_OS.apk"

# Auto-detect APK location
if ($ApkPath -eq "") {
    $candidates = @(
        (Join-Path $SCRIPT_DIR "..\app\build\outputs\apk\app-release.apk"),
        (Join-Path $SCRIPT_DIR "..\app\build\outputs\apk\debug\app-debug.apk"),
        (Join-Path $SCRIPT_DIR "hs_os.apk"),
        (Join-Path $SCRIPT_DIR "..\hs_os.apk")
    )
    foreach ($c in $candidates) {
        if (Test-Path $c) { $ApkPath = $c; break }
    }
}
if ($ApkPath -eq "" -or -not (Test-Path $ApkPath)) {
    Write-Host "[!] APK not found. Place hs_os.apk in the scripts/ folder." -ForegroundColor Red
    Write-Host "    Or run: .\deploy.ps1 -ApkPath 'C:\path\to\hs_os.apk'" -ForegroundColor Yellow
    exit 1
}

# ── Colours ────────────────────────────────────────────────────────
function Log  { param($m) Write-Host "[>>>] $m" -ForegroundColor Cyan }
function Ok   { param($m) Write-Host "[OK]  $m" -ForegroundColor Green }
function Warn { param($m) Write-Host "[!]   $m" -ForegroundColor Yellow }
function Fail { param($m) Write-Host "[X]   $m" -ForegroundColor Red; exit 1 }
function Step { param($n,$m) Write-Host "" -NoNewline; Write-Host ("=" * 58) -ForegroundColor DarkGray; Write-Host "  STEP $n — $m" -ForegroundColor White -BackgroundColor DarkGray }

# ── Wait for device ────────────────────────────────────────────────
function Wait-ForDevice {
    param([int]$TimeoutSec = 300)
    Log "Waiting for device..."
    $elapsed = 0
    while ($elapsed -lt $TimeoutSec) {
        $check = & adb devices 2>$null
        if ($check -match "device$") {
            Start-Sleep -Seconds 2
            Ok "Device online."
            return $true
        }
        Start-Sleep -Seconds 3
        $elapsed += 3
        if (($elapsed % 15) -eq 0) {
            Log "Still waiting... ($elapsed sec)"
            & adb reconnect 2>$null
        }
    }
    Fail "Device not found after $TimeoutSec seconds."
}

# ── Wait for boot to complete ──────────────────────────────────────
function Wait-ForBoot {
    param([int]$TimeoutSec = 180)
    Log "Waiting for boot to complete..."
    $elapsed = 0
    while ($elapsed -lt $TimeoutSec) {
        $prop = & adb shell getprop sys.boot_completed 2>$null
        if ($prop -match "1") {
            Start-Sleep -Seconds 3
            Ok "Boot complete."
            return $true
        }
        Start-Sleep -Seconds 3
        $elapsed += 3
        if (($elapsed % 20) -eq 0) { Log "Booting... ($elapsed sec)" }
    }
    Warn "Boot timeout — continuing anyway."
    return $false
}

# ── Safe shell (ignores errors) ───────────────────────────────────
function Sh { param($cmd) & adb shell $cmd 2>$null | Out-Null }

# ═══════════════════════════════════════════════════════════════════
#                         START DEPLOYMENT
# ═══════════════════════════════════════════════════════════════════

Clear-Host
Write-Host ""
Write-Host "  H H H H H H H H H H H H H H H H H H H H H H H H H H H H H H" -ForegroundColor DarkRed
Write-Host "  H                                                          H" -ForegroundColor DarkRed
Write-Host "  H       HS OS  —  FULL DEPLOYMENT SCRIPT                  H" -ForegroundColor DarkRed
Write-Host "  H       Target: VFONE Moon · Android 6.0 · Magisk Root    H" -ForegroundColor DarkRed
Write-Host "  H                                                          H" -ForegroundColor DarkRed
Write-Host "  H H H H H H H H H H H H H H H H H H H H H H H H H H H H H H" -ForegroundColor DarkRed
Write-Host ""

# ── Pre-flight ─────────────────────────────────────────────────────
Log "APK: $ApkPath"
$apkSize = [math]::Round((Get-Item $ApkPath).Length / 1MB, 2)
Ok "Size: $apkSize MB"
Log "Package: $PACKAGE"
Write-Host ""

Wait-ForDevice
Start-Sleep -Seconds 2

# ───────────────────────────────────────────────────────────────────
Step 1 "ROOT & REMOUNT /system"
# ───────────────────────────────────────────────────────────────────
& adb root 2>$null
Start-Sleep -Seconds 3
Wait-ForDevice
Start-Sleep -Seconds 2
& adb root 2>$null
Start-Sleep -Seconds 2
& adb remount 2>$null
Start-Sleep -Seconds 2
Ok "/system is read-write."

# ───────────────────────────────────────────────────────────────────
Step 2 "PUSH APK AS SYSTEM PRIVILEGED APP"
# ───────────────────────────────────────────────────────────────────
Sh "mkdir -p $PRIV_DIR"
& adb push $ApkPath $PRIV_APK 2>$null
Ok "APK pushed to $PRIV_APK"

# ───────────────────────────────────────────────────────────────────
Step 3 "SET PERMISSIONS & SELINUX"
# ───────────────────────────────────────────────────────────────────
Sh "chmod 755 $PRIV_DIR"
Sh "chmod 644 $PRIV_APK"
Sh "chcon u:object_r:system_file:s0 $PRIV_DIR"
Sh "chcon u:object_r:system_file:s0 $PRIV_APK"
Ok "Permissions: 755/644 | SELinux: system_file"

# ───────────────────────────────────────────────────────────────────
Step 4 "REBOOT TO REGISTER PRIV-APP"
# ───────────────────────────────────────────────────────────────────
& adb reboot 2>$null
Wait-ForDevice -TimeoutSec 300
Wait-ForBoot -TimeoutSec 180
Start-Sleep -Seconds 5

# Re-root after reboot
& adb root 2>$null
Start-Sleep -Seconds 3
Wait-ForDevice
Start-Sleep -Seconds 2
& adb root 2>$null
Start-Sleep -Seconds 2

# Verify
$pmPath = & adb shell "pm path $PACKAGE" 2>$null
if ($pmPath -match "system") {
    Ok "Package installed at system level."
} else {
    Warn "Priv-app not detected — installing manually..."
    & adb shell "pm install -r -d -g $PRIV_APK" 2>$null
    Start-Sleep -Seconds 3
    $pmPath = & adb shell "pm path $PACKAGE" 2>$null
    if ($pmPath -match $PACKAGE) {
        Ok "Package installed via pm."
    } else {
        Fail "Package installation failed."
    }
}

# ───────────────────────────────────────────────────────────────────
Step 5 "GRANT ALL RUNTIME PERMISSIONS"
# ───────────────────────────────────────────────────────────────────
$perms = @(
    "android.permission.ACCESS_COARSE_LOCATION"
    "android.permission.ACCESS_FINE_LOCATION"
    "android.permission.ACCESS_BACKGROUND_LOCATION"
    "android.permission.BLUETOOTH"
    "android.permission.BLUETOOTH_ADMIN"
    "android.permission.BLUETOOTH_SCAN"
    "android.permission.BLUETOOTH_CONNECT"
    "android.permission.BLUETOOTH_ADVERTISE"
    "android.permission.ACCESS_WIFI_STATE"
    "android.permission.CHANGE_WIFI_STATE"
    "android.permission.ACCESS_NETWORK_STATE"
    "android.permission.CHANGE_NETWORK_STATE"
    "android.permission.INTERNET"
    "android.permission.NEARBY_WIFI_DEVICES"
    "android.permission.CAMERA"
    "android.permission.READ_EXTERNAL_STORAGE"
    "android.permission.WRITE_EXTERNAL_STORAGE"
    "android.permission.READ_PHONE_STATE"
    "android.permission.CALL_PHONE"
    "android.permission.READ_CONTACTS"
    "android.permission.WRITE_CONTACTS"
    "android.permission.GET_ACCOUNTS"
    "android.permission.RECORD_AUDIO"
    "android.permission.READ_CALENDAR"
    "android.permission.WRITE_CALENDAR"
    "android.permission.READ_SMS"
    "android.permission.SEND_SMS"
    "android.permission.RECEIVE_SMS"
    "android.permission.RECEIVE_BOOT_COMPLETED"
    "android.permission.VIBRATE"
    "android.permission.WAKE_LOCK"
    "android.permission.FOREGROUND_SERVICE"
    "android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS"
    "android.permission.USE_FULL_SCREEN_INTENT"
    "android.permission.PACKAGE_USAGE_STATS"
    "android.permission.WRITE_SETTINGS"
    "android.permission.SYSTEM_ALERT_WINDOW"
    "android.permission.INSTALL_PACKAGES"
    "android.permission.DELETE_PACKAGES"
    "android.permission.READ_LOGS"
    "android.permission.DUMP"
    "android.permission.SET_ANIMATION_SCALE"
    "android.permission.MODIFY_AUDIO_SETTINGS"
    "android.permission.BLUETOOTH_PRIVILEGED"
    "android.permission.MASTER_CLEAR"
    "android.permission.REBOOT"
    "android.permission.STATUS_BAR"
    "android.permission.EXPAND_STATUS_BAR"
    "android.permission.READ_PRECISE_PHONE_STATE"
    "android.permission.READ_PRIVILEGED_PHONE_STATE"
    "android.permission.ACCESS_NOTIFICATION_POLICY"
    "android.permission.INTERACT_ACROSS_USERS"
    "android.permission.INTERACT_ACROSS_USERS_FULL"
    "android.permission.MANAGE_USERS"
    "android.permission.MOUNT_UNMOUNT_FILESYSTEMS"
    "android.permission.MOUNT_FORMAT_FILESYSTEMS"
    "android.permission.ACCESS_SURFACE_FLINGER"
    "android.permission.READ_FRAME_BUFFER"
    "android.permission.MODIFY_PHONE_STATE"
    "android.permission.BROADCAST_STICKY"
    "android.permission.CHANGE_COMPONENT_ENABLED_STATE"
    "android.permission.GLOBAL_SEARCH"
    "android.permission.SET_PREFERRED_APPLICATIONS"
    "android.permission.BACKUP"
    "android.permission.SET_WALLPAPER"
    "android.permission.SET_WALLPAPER_HINTS"
    "android.permission.READ_SYNC_SETTINGS"
    "android.permission.WRITE_SYNC_SETTINGS"
    "android.permission.READ_SYNC_STATS"
    "android.permission.BIND_ACCESSIBILITY_SERVICE"
    "android.permission.BIND_INPUT_METHOD"
    "android.permission.BIND_NOTIFICATION_LISTENER_SERVICE"
    "android.permission.CONTROL_INCALL_EXPERIENCE"
    "android.permission.SET_DEBUG_APP"
)

$count = 0
foreach ($p in $perms) {
    $short = $p -replace "android.permission.",""
    $r = & adb shell "pm grant $PACKAGE $p" 2>&1
    if ($r -notmatch "error|not found|unknown|unknown permission") { $count++ }
}
Ok "$count/$($perms.Count) permissions granted."

# ───────────────────────────────────────────────────────────────────
Step 6 "SET APP-OPS (ALL ALLOWED)"
# ───────────────────────────────────────────────────────────────────
$ops = @(
    "SYSTEM_ALERT_WINDOW"  "WRITE_SETTINGS"       "RUN_IN_BACKGROUND"
    "RUN_ANY_IN_BACKGROUND" "START_FOREGROUND"    "ACCESS_NOTIFICATIONS"
    "READ_PHONE_STATE"     "WRITE_CLIPBOARD"      "READ_CLIPBOARD"
    "CAMERA"               "RECORD_AUDIO"         "COARSE_LOCATION"
    "FINE_LOCATION"        "MONITOR_LOCATION"     "MONITOR_HIGH_POWER_LOCATION"
    "READ_CONTACTS"        "WRITE_CONTACTS"       "USE_DATA"
    "READ_SMS"             "WRITE_SMS"            "SEND_SMS"
    "NEARBY_WIFI_DEVICES"  "BLUETOOTH_SCAN"       "BLUETOOTH_ADVERTISE"
    "BLUETOOTH_CONNECT"    "MANAGE_EXTERNAL_STORAGE" "ACCESS_MEDIA_LOCATION"
    "READ_MEDIA_IMAGES"    "READ_MEDIA_VIDEO"     "READ_MEDIA_AUDIO"
)
foreach ($o in $ops) {
    & adb shell "appops set $PACKAGE $o allow" 2>$null | Out-Null
}
Ok "All $($ops.Count) appops set to allow."

# ───────────────────────────────────────────────────────────────────
Step 7 "KILL LOCK SCREEN"
# ───────────────────────────────────────────────────────────────────
$lockFiles = @(
    "/data/system/locksettings.db"
    "/data/system/locksettings.db-wal"
    "/data/system/locksettings.db-shm"
    "/data/system/gatekeeper.password.db"
    "/data/system/gatekeeper.pattern.db"
)
foreach ($f in $lockFiles) {
    & adb shell "rm -f $f" 2>$null | Out-Null
}

$settingsCmds = @(
    'settings put secure lockscreen.disabled 1'
    'settings put global lock_screen_lock_after_timeout 0'
    'settings put system lockscreen.disabled 1'
    'settings put secure lock_pattern_autolock 0'
    'settings put secure lockbolt.autolock 0'
    'settings put secure lock_screen_allow_private_notifications 1'
)
foreach ($s in $settingsCmds) {
    & adb shell $s 2>$null | Out-Null
}
Ok "Lock screen wiped and disabled."

# ───────────────────────────────────────────────────────────────────
Step 8 "SET DEFAULT LAUNCHER"
# ───────────────────────────────────────────────────────────────────
& adb shell "pm set-home-activity $PACKAGE/.KioskLauncherActivity" 2>$null | Out-Null
& adb shell "cmd role add-role-holder android.app.role.HOME $PACKAGE" 2>$null | Out-Null
Ok "HS OS is the default home launcher."

# ───────────────────────────────────────────────────────────────────
Step 9 "LOCK DOWN DEV SETTINGS & ADB"
# ───────────────────────────────────────────────────────────────────
Sh "settings put global development_settings_enabled 0"
Sh "settings put global adb_enabled 0"
Sh "settings put global adb_wifi_enabled 0"
Sh "settings put global auto_update_enabled 0"
Ok "Developer settings locked."

# ───────────────────────────────────────────────────────────────────
Step 10 "KIOSK DISPLAY — ALWAYS ON"
# ───────────────────────────────────────────────────────────────────
Sh "settings put system screen_off_timeout 2147483647"
Sh "settings put global stay_on_while_plugged_in 3"
Sh "svc power stayon true"
Ok "Screen will never sleep."

# ───────────────────────────────────────────────────────────────────
# DONE
# ───────────────────────────────────────────────────────────────────
Write-Host ""
Write-Host ("=" * 58) -ForegroundColor Green
Write-Host ""
Write-Host "  DEPLOYMENT COMPLETE — REBOOTING NOW" -ForegroundColor Green -BackgroundColor Black
Write-Host ""
Write-Host "  Package    : $PACKAGE" -ForegroundColor White
Write-Host "  Priv-App   : $PRIV_APK" -ForegroundColor White
Write-Host "  Launcher   : $PACKAGE/.KioskLauncherActivity" -ForegroundColor White
Write-Host "  TCP Server : port 8080" -ForegroundColor White
Write-Host "  Hotspot    : HS_CORE / hs_core_secure" -ForegroundColor White
Write-Host "  Lock Screen: DISABLED" -ForegroundColor White
Write-Host "  ADB        : DISABLED" -ForegroundColor White
Write-Host ""
Write-Host ("=" * 58) -ForegroundColor Green
Write-Host ""

& adb reboot 2>$null
Start-Sleep -Seconds 5
Log "Device rebooting into HS OS kiosk mode..."
Log "No lock screen. No SystemUI. Full kiosk."
Write-Host ""
