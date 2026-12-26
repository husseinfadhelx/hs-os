$ADB = "C:\Users\User\Downloads\platform-tools\adb.exe"
$APK = "C:\Users\User\Documents\HS-OS\app\build\outputs\apk\debug\app-debug.apk"
$FIX = "C:\Users\User\Documents\HS-OS\scripts\fix_boot.sh"

Write-Host "=== HS OS RAPID DEPLOY ===" -ForegroundColor Cyan
Write-Host "Polling for device (Ctrl+C to stop)..." -ForegroundColor Yellow

while ($true) {
    $out = & $ADB devices 2>&1
    if ($out -match "FX91.*device") {
        Write-Host "[!] DEVICE FOUND — deploying NOW" -ForegroundColor Green

        # Push both files
        Write-Host "  Pushing APK..."
        & $ADB push $APK /data/local/tmp/hsos.apk 2>&1 | Out-Null
        Write-Host "  Pushing fix script..."
        & $ADB push $FIX /data/local/tmp/fix_boot.sh 2>&1 | Out-Null

        # Install
        Write-Host "  Installing..."
        & $ADB shell "su -c 'pm install -r -d -g /data/local/tmp/hsos.apk'" 2>&1 | Out-Null

        # Grant permissions
        Write-Host "  Granting permissions..."
        $perms = @("ACCESS_FINE_LOCATION","ACCESS_COARSE_LOCATION","CAMERA","READ_EXTERNAL_STORAGE","WRITE_EXTERNAL_STORAGE","READ_PHONE_STATE","RECORD_AUDIO","READ_CONTACTS","WRITE_CONTACTS")
        foreach ($p in $perms) {
            & $ADB shell "su -c 'pm grant com.hsos.kiosk android.permission.$p'" 2>&1 | Out-Null
        }
        $ops = @("SYSTEM_ALERT_WINDOW allow","WRITE_SETTINGS allow","CAMERA allow","READ_EXTERNAL_STORAGE allow","WRITE_EXTERNAL_STORAGE allow","READ_PHONE_STATE allow","RECORD_AUDIO allow","READ_CONTACTS allow","WRITE_CONTACTS allow")
        foreach ($o in $ops) {
            & $ADB shell "su -c 'appops set com.hsos.kiosk $o'" 2>&1 | Out-Null
        }

        # Run fix script (survives disconnect)
        Write-Host "  Running fix script (nohup)..."
        & $ADB shell "su -c 'nohup sh /data/local/tmp/fix_boot.sh > /data/local/tmp/fix_log.txt 2>&1 &'" 2>&1 | Out-Null

        # Launch app
        Write-Host "  Launching HS OS..."
        & $ADB shell "su -c 'input keyevent 82'" 2>&1 | Out-Null
        & $ADB shell "su -c 'am force-stop com.android.systemui'" 2>&1 | Out-Null
        & $ADB shell "su -c 'am start -n com.hsos.kiosk/.KioskLauncherActivity'" 2>&1 | Out-Null

        Write-Host ""
        Write-Host "=== HS OS DEPLOYED ===" -ForegroundColor Green
        Write-Host "Fix script running in background (survives disconnect)" -ForegroundColor Green
        break
    }
    Start-Sleep -Milliseconds 200
}
