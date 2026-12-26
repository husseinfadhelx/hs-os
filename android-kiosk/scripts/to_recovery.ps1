$ADB="C:\Users\User\Downloads\platform-tools\adb.exe"
Write-Host "Waiting for device..." -ForegroundColor Yellow
while ($true) {
    $o = & $ADB devices 2>&1
    if ($o -match "FX91.*device") {
        Write-Host "FOUND - REBOOTING TO RECOVERY" -ForegroundColor Green
        & $ADB reboot recovery 2>&1
        Write-Host "DONE" -ForegroundColor Green
        break
    }
    Start-Sleep -Milliseconds 100
}
