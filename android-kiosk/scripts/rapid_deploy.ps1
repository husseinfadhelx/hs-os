# ============================================================================
#  HS OS — Rapid Deploy Script (runs from PC)
#  Waits for ADB, pushes APK + fix script, installs, runs cleanup
# ============================================================================
param(
    [int]$WaitTimeout = 120,
    [int]$BootWait = 30
)

$ADB = "C:\Users\User\Downloads\platform-tools\adb.exe"
$APK = "C:\Users\User\Documents\HS-OS\app\build\outputs\apk\debug\app-debug.apk"
$FIX = "C:\Users\User\Documents\HS-OS\scripts\fix_boot.sh"

Write-Host "[1/7] Waiting for device (reboot if needed)..." -ForegroundColor Yellow

# Wait for device to appear
$deadline = (Get-Date).AddSeconds($WaitTimeout)
while ((Get-Date) -lt $deadline) {
    $devices = & $ADB devices 2>&1
    if ($devices -match "device$") {
        Write-Host "[OK] Device found!" -ForegroundColor Green
        break
    }
    Start-Sleep -Seconds 2
}

# Quick health check
Start-Sleep -Seconds 3
$root = & $ADB shell "su -c id" 2>&1
if ($root -notmatch "uid=0") {
    Write-Host "[WARN] Root not available yet, waiting..." -ForegroundColor Yellow
    Start-Sleep -Seconds 5
}

Write-Host "[2/7] Pushing APK..." -ForegroundColor Yellow
& $ADB push $APK /data/local/tmp/hsos.apk 2>&1 | Out-Null

Write-Host "[3/7] Pushing fix script..." -ForegroundColor Yellow
& $ADB push $FIX /data/local/tmp/fix_boot.sh 2>&1 | Out-Null

Write-Host "[4/7] Installing APK..." -ForegroundColor Yellow
& $ADB shell "su -c 'pm install -r -d -g /data/local/tmp/hsos.apk'" 2>&1

Write-Host "[5/7] Granting permissions..." -ForegroundColor Yellow
# Dangerous permissions
foreach ($perm in @(
    "android.permission.ACCESS_FINE_LOCATION",
    "android.permission.ACCESS_COARSE_LOCATION",
    "android.permission.CAMERA",
    "android.permission.READ_EXTERNAL_STORAGE",
    "android.permission.WRITE_EXTERNAL_STORAGE",
    "android.permission.READ_PHONE_STATE",
    "android.permission.RECORD_AUDIO",
    "android.permission.READ_CONTACTS",
    "android.permission.WRITE_CONTACTS"
)) {
    & $ADB shell "su -c 'pm grant com.hsos.kiosk $perm'" 2>&1 | Out-Null
}

# Special permissions
foreach ($op in @(
    "SYSTEM_ALERT_WINDOW allow",
    "WRITE_SETTINGS allow",
    "COARSE_LOCATION allow",
    "FINE_LOCATION allow",
    "CAMERA allow",
    "READ_EXTERNAL_STORAGE allow",
    "WRITE_EXTERNAL_STORAGE allow",
    "READ_PHONE_STATE allow",
    "RECORD_AUDIO allow",
    "READ_CONTACTS allow",
    "WRITE_CONTACTS allow"
)) {
    & $ADB shell "su -c 'appops set com.hsos.kiosk $op'" 2>&1 | Out-Null
}

Write-Host "[6/7] Running cleanup script (survives disconnect)..." -ForegroundColor Yellow
& $ADB shell "su -c 'nohup sh /data/local/tmp/fix_boot.sh > /data/local/tmp/fix_log.txt 2>&1 &'" 2>&1

Write-Host "[7/7] Killing lock screen & launching HS OS..." -ForegroundColor Yellow
& $ADB shell "su -c 'am force-stop com.android.systemui'" 2>&1 | Out-Null
& $ADB shell "su -c 'input keyevent 82'" 2>&1 | Out-Null
& $ADB shell "su -c 'am start -n com.hsos.kiosk/.KioskLauncherActivity'" 2>&1 | Out-Null

Write-Host ""
Write-Host "============================================" -ForegroundColor Green
Write-Host "  HS OS DEPLOYED!" -ForegroundColor Green
Write-Host "  APK installed + cleanup running" -ForegroundColor Green
Write-Host "  Cleanup continues even if ADB disconnects" -ForegroundColor Green
Write-Host "============================================" -ForegroundColor Green
