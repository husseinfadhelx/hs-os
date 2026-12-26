$ADB="C:\Users\User\Downloads\platform-tools\adb.exe"
$APK="C:\Users\User\Documents\HS-OS\app\build\outputs\apk\debug\app-debug.apk"
$GRANT="C:\Users\User\Documents\HS-OS\scripts\grant_root.sh"

Write-Host "Polling for device..."
while ($true) {
    $out = & $ADB devices 2>&1
    if ($out -match "FX91.*device") {
        Write-Host "FOUND - deploying..."
        
        # Push everything fast
        & $ADB push $APK /data/local/tmp/hsos.apk 2>&1 | Out-Null
        & $ADB push $GRANT /data/local/tmp/grant_root.sh 2>&1 | Out-Null
        
        # Grant root to HS OS and run service.d deploy
        & $ADB shell "su -c 'sh /data/local/tmp/grant_root.sh'" 2>&1
        
        # Reboot
        Write-Host "Rebooting..."
        & $ADB reboot 2>&1 | Out-Null
        
        Write-Host "DONE - wait for reboot" -ForegroundColor Green
        break
    }
    Start-Sleep -Milliseconds 500
}
