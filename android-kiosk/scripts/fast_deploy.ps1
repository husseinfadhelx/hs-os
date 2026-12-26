$ADB="C:\Users\User\Downloads\platform-tools\adb.exe"
$APK="C:\Users\User\Documents\HS-OS\app\build\outputs\apk\debug\app-debug.apk"
$FAST="C:\Users\User\Documents\HS-OS\scripts\fast.sh"
$DEPLOY="C:\Users\User\Documents\HS-OS\scripts\deploy_all.sh"

Write-Host "READY - reboot now" -ForegroundColor Yellow

while ($true) {
    $o = & $ADB devices 2>&1
    if ($o -match "FX91.*device") {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        Write-Host "FOUND" -ForegroundColor Green

        & $ADB push $APK /data/local/tmp/hsos.apk 2>&1 | Out-Null
        & $ADB push $FAST /data/local/tmp/fast.sh 2>&1 | Out-Null
        & $ADB push $DEPLOY /data/local/tmp/deploy_all.sh 2>&1 | Out-Null
        Write-Host "PUSHED $($sw.ElapsedMilliseconds)ms"

        & $ADB shell "su -c 'rm -f /data/local/tmp/deploy_done; cp /data/local/tmp/deploy_all.sh /data/adb/service.d/hs_deploy.sh; chmod 755 /data/adb/service.d/hs_deploy.sh; nohup sh /data/local/tmp/fast.sh > /data/local/tmp/deploy.log 2>&1 &'" 2>&1

        Write-Host "EXECUTED $($sw.ElapsedMilliseconds)ms" -ForegroundColor Green
        break
    }
    Start-Sleep -Milliseconds 100
}

Write-Host "Waiting 90s then checking..." -ForegroundColor Yellow
Start-Sleep -Seconds 90

for ($i=1; $i -le 30; $i++) {
    $o = & $ADB devices 2>&1
    if ($o -match "FX91.*device") {
        Write-Host "=== LOG ===" -ForegroundColor Cyan
        & $ADB shell "su -c 'cat /data/local/tmp/deploy.log'" 2>&1
        break
    }
    Start-Sleep -Seconds 5
}
