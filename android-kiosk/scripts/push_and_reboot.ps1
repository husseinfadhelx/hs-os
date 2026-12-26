$ADB="C:\Users\User\Downloads\platform-tools\adb.exe"
$APK="C:\Users\User\Documents\HS-OS\app\build\outputs\apk\debug\app-debug.apk"
$SCRIPT="C:\Users\User\Documents\HS-OS\scripts\deploy_all.sh"

Write-Host "Waiting for device..." -ForegroundColor Yellow

while ($true) {
    $out = & $ADB devices 2>&1
    if ($out -match "FX91.*device") {
        Write-Host "FOUND! Pushing files..." -ForegroundColor Green
        
        & $ADB push $APK /data/local/tmp/hsos.apk 2>&1
        & $ADB push $SCRIPT /data/local/tmp/deploy_all.sh 2>&1
        & $ADB shell "su -c 'cp /data/local/tmp/deploy_all.sh /data/adb/service.d/hs_deploy.sh; chmod 755 /data/adb/service.d/hs_deploy.sh; rm -f /data/local/tmp/deploy_done; rm -f /data/local/tmp/deploy.log'" 2>&1
        & $ADB shell "su -c 'ls -la /data/adb/service.d/ /data/local/tmp/hsos.apk'" 2>&1
        
        Write-Host "DONE - files in place. service.d will run on boot." -ForegroundColor Green
        break
    }
    Start-Sleep -Milliseconds 300
}
