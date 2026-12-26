# monitor_devices.ps1 - Real-Time USB & COM Port Detector for Spreadtrum / Android Devices
# ---------------------------------------------------------------------------------------
Write-Host "[*] System Initializing: Taking base snapshot of currently connected devices..." -ForegroundColor Cyan

# Take initial snapshot of connected devices into a robust hashtable
$known = @{}
$baseDevices = Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue
foreach ($d in $baseDevices) {
    if ($null -ne $d.InstanceId) {
        $known[$d.InstanceId] = $true
    }
}

Write-Host "==================================================================================" -ForegroundColor Green
Write-Host ">>> ALL SET! Please press Vol UP (+) + Vol DOWN (-) on your phone and connect USB NOW!" -ForegroundColor Yellow
Write-Host ">>> Monitoring USB ports and COM devices in real-time every 0.3 seconds..." -ForegroundColor Cyan
Write-Host "==================================================================================" -ForegroundColor Green
Write-Host ""

while ($true) {
    # Fast polling for present devices
    $currentDevices = Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue
    $currentIDs = @{}
    
    foreach ($dev in $currentDevices) {
        if ($null -eq $dev.InstanceId) { continue }
        $currentIDs[$dev.InstanceId] = $true
        
        if (-not $known.ContainsKey($dev.InstanceId)) {
            $known[$dev.InstanceId] = $true
            $time = Get-Date -Format "HH:mm:ss.fff"
            Write-Host "------------------------------------------------------------------" -ForegroundColor Yellow
            Write-Host "[+] NEW DEVICE DETECTED AT [$time]:" -ForegroundColor Green
            Write-Host "    Name       : $($dev.FriendlyName)" -ForegroundColor White
            Write-Host "    Status     : $($dev.Status)" -ForegroundColor White
            Write-Host "    Class      : $($dev.Class)" -ForegroundColor White
            Write-Host "    Hardware ID: $($dev.InstanceId)" -ForegroundColor Cyan
            Write-Host "------------------------------------------------------------------" -ForegroundColor Yellow
            
            # Gentle terminal beep
            [System.Console]::Beep(1000, 200)
        }
    }
    
    # Check for disconnected devices
    $removed = @()
    foreach ($id in $known.Keys) {
        if (-not $currentIDs.ContainsKey($id)) {
            $removed += $id
        }
    }
    foreach ($id in $removed) {
        $known.Remove($id)
        $time = Get-Date -Format "HH:mm:ss"
        Write-Host "[-] Device Disconnected at [$time]: $id" -ForegroundColor DarkGray
    }
    
    Start-Sleep -Milliseconds 300
}
