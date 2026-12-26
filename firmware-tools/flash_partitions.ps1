# flash_partitions.ps1 - Flash extracted .mira partitions to VFONE Moon
# With polling/waiting for device at every step

$ADB = "C:\Users\User\Downloads\platform-tools\adb.exe"
$FW  = "C:\Users\User\Documents\HS-OS\firmware"

function Wait-ADB {
    param([int]$TimeoutSec = 300, [string]$Label = "device")
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    while ($sw.Elapsed.TotalSeconds -lt $TimeoutSec) {
        $out = & $ADB devices 2>&1
        $lines = ($out | Where-Object { $_ -match '^\S+\s+device$' })
        if ($lines.Count -gt 0) {
            Write-Host "  $Label found after $([math]::Round($sw.Elapsed.TotalSeconds,0))s" -ForegroundColor Green
            return $true
        }
        Write-Host "  Waiting for $Label... ($([math]::Round($sw.Elapsed.TotalSeconds,0))s / ${TimeoutSec}s)" -ForegroundColor DarkGray
        Start-Sleep -Seconds 3
    }
    Write-Host "  TIMEOUT: $Label not found after ${TimeoutSec}s" -ForegroundColor Red
    return $false
}

function Get-DeviceState {
    $out = & $ADB devices 2>&1
    foreach ($line in $out) {
        if ($line -match '^(\S+)\s+(device|recovery|sideload|bootloader)$') {
            return $Matches[2]
        }
    }
    return "none"
}

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "   HS-OS Recovery Flasher (with wait)   " -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan

# ---- PHASE 1: Wait for device ----
Write-Host "`n[PHASE 1] Waiting for device..." -ForegroundColor Yellow

$state = Get-DeviceState
Write-Host "  Current state: $state"

if ($state -eq "none") {
    Write-Host "  Device not detected. Trying adb reboot recovery..." -ForegroundColor Yellow
    & $ADB reboot recovery 2>$null
    Start-Sleep -Seconds 5
    
    $ok = Wait-ADB -TimeoutSec 60 -Label "recovery device"
    if (-not $ok) {
        Write-Host "  Still nothing. Trying fastboot reboot recovery..." -ForegroundColor Yellow
        & "C:\Users\User\Downloads\platform-tools\fastboot.exe" reboot recovery 2>$null
        Start-Sleep -Seconds 5
        $ok = Wait-ADB -TimeoutSec 60 -Label "recovery device (fastboot)"
    }
    if (-not $ok) {
        Write-Host "  FAILED: Device not reachable. Check USB cable." -ForegroundColor Red
        exit 1
    }
}

$state = Get-DeviceState
Write-Host "  Device state: $state" -ForegroundColor Green

# If in normal mode, reboot to recovery
if ($state -eq "device") {
    Write-Host "  Device in normal mode. Rebooting to recovery..." -ForegroundColor Yellow
    & $ADB reboot recovery 2>$null
    Start-Sleep -Seconds 10
    $ok = Wait-ADB -TimeoutSec 120 -Label "recovery"
    if (-not $ok) {
        Write-Host "  Trying sideload mode instead..." -ForegroundColor Yellow
        $state = Get-DeviceState
    }
}

$state = Get-DeviceState
Write-Host "  Final device state: $state" -ForegroundColor Green

if ($state -ne "recovery" -and $state -ne "sideload" -and $state -ne "device") {
    Write-Host "  ERROR: Device not in expected state" -ForegroundColor Red
    exit 1
}

# ---- PHASE 2: Discover block device paths ----
Write-Host "`n[PHASE 2] Discovering block device paths..." -ForegroundColor Yellow

# First try: if in normal mode with root, use root
if ($state -eq "device") {
    & $ADB root 2>$null
    Start-Sleep -Seconds 3
}

# Search for by-name directories
$blockDir = $null
$searchPaths = @(
    "/dev/block/platform/soc/soc:ap-ahb/17200000.sci0-nand/by-name",
    "/dev/block/platform/soc/soc:ap-ahb/17240000.sci0-nand/by-name",
    "/dev/block/platform/soc/17200000.sci0-nand/by-name"
)

foreach ($p in $searchPaths) {
    $check = & $ADB shell "ls $p/system 2>/dev/null" 2>$null
    if ($check -and $check.Count -gt 0 -and $check[0] -notmatch "No such file") {
        $blockDir = $p
        Write-Host "  Found: $p" -ForegroundColor Green
        break
    }
}

if (-not $blockDir) {
    Write-Host "  Standard paths failed. Searching..." -ForegroundColor Yellow
    $found = & $ADB shell "find /dev/block -path '*/by-name/system' 2>/dev/null | head -3" 2>$null
    foreach ($f in $found) {
        $f = $f.Trim()
        if ($f) {
            $blockDir = $f -replace '/system$', ''
            Write-Host "  Found via search: $blockDir" -ForegroundColor Green
            break
        }
    }
}

if (-not $blockDir) {
    Write-Host "  Trying all block devices..." -ForegroundColor Yellow
    & $ADB shell "ls -la /dev/block/platform/ 2>/dev/null" 2>$null
    & $ADB shell "find /dev/block -maxdepth 4 -type l 2>/dev/null | head -20" 2>$null
    
    # Last resort: try the raw block device approach
    Write-Host "  Attempting direct block device enumeration..." -ForegroundColor Yellow
    $partitions = & $ADB shell "ls /dev/block/platform/*/by-name/ 2>/dev/null || ls /dev/block/platform/*/*/by-name/ 2>/dev/null || ls /dev/block/platform/*/*/*/by-name/ 2>/dev/null" 2>$null
    Write-Host "  Partitions found: $partitions"
    
    if ($partitions -match "system") {
        # Extract the directory from output
        $blockDir = & $ADB shell "find /dev/block -name system -path '*/by-name/*' 2>/dev/null | head -1 | xargs dirname 2>/dev/null" 2>$null
        $blockDir = $blockDir.Trim()
        if ($blockDir) {
            Write-Host "  Found block dir: $blockDir" -ForegroundColor Green
        }
    }
}

if (-not $blockDir) {
    Write-Host "  FATAL: Cannot find block device paths!" -ForegroundColor Red
    Write-Host "  Dumping all block info for debugging:" -ForegroundColor Yellow
    & $ADB shell "ls -laR /dev/block/platform/ 2>/dev/null"
    exit 1
}

# Define all paths
$partPaths = @{
    "boot"     = "$blockDir/boot"
    "recovery" = "$blockDir/recovery"
    "system"   = "$blockDir/system"
    "cache"    = "$blockDir/cache"
    "persist"  = "$blockDir/persist"
}

Write-Host "`n  Block device paths:" -ForegroundColor Cyan
foreach ($k in $partPaths.Keys) {
    Write-Host "    $k = $($partPaths[$k])"
}

# ---- PHASE 3: Verify firmware files ----
Write-Host "`n[PHASE 3] Verifying firmware files..." -ForegroundColor Yellow
$files = @{}
foreach ($name in @("boot", "recovery", "system", "cache", "persist")) {
    $path = "$FW\$name.img"
    if (Test-Path $path) {
        $size = (Get-Item $path).Length
        $files[$name] = $path
        Write-Host "  $name`: $([math]::Round($size/1MB, 1)) MB" -ForegroundColor Green
    } else {
        Write-Host "  MISSING: $name.img" -ForegroundColor Red
        exit 1
    }
}

# ---- PHASE 4: Push images to device ----
Write-Host "`n[PHASE 4] Pushing images to device..." -ForegroundColor Yellow

# Push smallest first
$pushOrder = @("persist", "boot", "recovery", "cache", "system")
foreach ($name in $pushOrder) {
    $src = $files[$name]
    $size = (Get-Item $src).Length
    $sizeMB = [math]::Round($size/1MB, 1)
    Write-Host "  Pushing $name ($sizeMB MB)..." -ForegroundColor Yellow -NoNewline
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $result = & $ADB push $src "/data/local/tmp/${name}.img" 2>&1
    $sw.Stop()
    $speed = [math]::Round($size / $sw.Elapsed.TotalSeconds / 1MB, 1)
    Write-Host " done ($([math]::Round($sw.Elapsed.TotalSeconds,0))s, ${speed} MB/s)" -ForegroundColor Green
}

# ---- PHASE 5: Flash partitions ----
Write-Host "`n[PHASE 5] Flashing partitions..." -ForegroundColor Yellow

# Flash small partitions first
$smallParts = @("boot", "recovery", "persist", "cache")
foreach ($name in $smallParts) {
    $target = $partPaths[$name]
    Write-Host "  Flashing $name -> $target ..." -ForegroundColor Yellow -NoNewline
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $result = & $ADB shell "dd if=/data/local/tmp/${name}.img of=$target bs=4096 2>&1" 2>&1
    $sw.Stop()
    # Extract bytes transferred
    $bytesLine = ($result | Select-String -Pattern 'bytes copied' | Select-Object -First 1).ToString()
    Write-Host " done ($([math]::Round($sw.Elapsed.TotalSeconds,1))s) $bytesLine" -ForegroundColor Green
}

# Flash system (large)
Write-Host "  Flashing system -> $($partPaths['system']) (1300MB)..." -ForegroundColor Yellow
$sw = [System.Diagnostics.Stopwatch]::StartNew()

# Use larger block size for faster transfer
$result = & $ADB shell "dd if=/data/local/tmp/system.img of=$($partPaths['system']) bs=65536 2>&1" 2>&1
$sw.Stop()

$bytesLine = ($result | Select-String -Pattern 'bytes copied' | Select-Object -First 1).ToString()
$mins = [math]::Round($sw.Elapsed.TotalMinutes, 1)
Write-Host "  System flash done in ${mins} minutes. $bytesLine" -ForegroundColor Green

# ---- PHASE 6: Wipe caches for clean boot ----
Write-Host "`n[PHASE 6] Wiping caches..." -ForegroundColor Yellow
& $ADB shell "rm -rf /data/dalvik-cache/*" 2>$null
& $ADB shell "rm -rf /data/system/package_cache/*" 2>$null
Write-Host "  Caches wiped" -ForegroundColor Green

# ---- PHASE 7: Cleanup ----
Write-Host "`n[PHASE 7] Cleaning up temp files..." -ForegroundColor Yellow
& $ADB shell "rm -f /data/local/tmp/persist.img /data/local/tmp/boot.img /data/local/tmp/recovery.img /data/local/tmp/cache.img" 2>$null
# Keep system.img until reboot succeeds in case we need to re-flash
Write-Host "  Small images cleaned. system.img kept until reboot confirms." -ForegroundColor Green

# ---- PHASE 8: Reboot and wait ----
Write-Host "`n[PHASE 8] Rebooting device..." -ForegroundColor Yellow
& $ADB reboot 2>$null

Write-Host "  Waiting for device to boot (up to 3 minutes)..." -ForegroundColor Yellow
$sw = [System.Diagnostics.Stopwatch]::StartNew()
$booted = $false

while ($sw.Elapsed.TotalSeconds -lt 180) {
    Start-Sleep -Seconds 5
    $elapsed = [math]::Round($sw.Elapsed.TotalSeconds, 0)
    $state = Get-DeviceState
    
    if ($state -eq "device") {
        # Check if fully booted by looking for boot_completed
        $bootComplete = & $ADB shell "getprop sys.boot_completed 2>/dev/null" 2>$null
        if ($bootComplete -and $bootComplete.Trim() -eq "1") {
            Write-Host "  Device FULLY BOOTED after ${elapsed}s!" -ForegroundColor Green
            $booted = $true
            break
        } else {
            Write-Host "  Device detected (state=device) but still booting... (${elapsed}s)" -ForegroundColor DarkGray
        }
    } elseif ($state -ne "none") {
        Write-Host "  Device state: $state (${elapsed}s)" -ForegroundColor DarkGray
    } else {
        if ($elapsed % 15 -eq 0) {
            Write-Host "  Still waiting... (${elapsed}s)" -ForegroundColor DarkGray
        }
    }
}

# ---- FINAL: Verify system ----
if ($booted) {
    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host "   FLASH SUCCESSFUL!" -ForegroundColor Green
    Write-Host "========================================" -ForegroundColor Cyan
    
    # Quick verification
    Write-Host "`n  System verification:" -ForegroundColor Yellow
    $sdkVer = & $ADB shell "getprop ro.build.version.sdk 2>/dev/null" 2>$null
    $device = & $ADB shell "getprop ro.product.model 2>/dev/null" 2>$null
    Write-Host "    Device: $($device.Trim())"
    Write-Host "    SDK: $($sdkVer.Trim()) (Android 6.0 = 23)"
    
    # Check if our packages exist
    $hasSystemUI = & $ADB shell "pm list packages com.android.systemui 2>/dev/null" 2>$null
    $hasPhone = & $ADB shell "pm list packages com.android.phone 2>/dev/null" 2>$null
    Write-Host "    SystemUI: $(if ($hasSystemUI -match 'systemui') {'PRESENT'} else {'MISSING'})"
    Write-Host "    Phone: $(if ($hasPhone -match 'phone') {'PRESENT'} else {'MISSING'})"
    
    # Clean up system.img
    Write-Host "`n  Cleaning up system.img from device..." -ForegroundColor Yellow
    & $ADB shell "rm -f /data/local/tmp/system.img" 2>$null
    Write-Host "  Done." -ForegroundColor Green
    
} else {
    Write-Host "`n========================================" -ForegroundColor Red
    Write-Host "   WARNING: Device did not fully boot" -ForegroundColor Red
    Write-Host "========================================" -ForegroundColor Red
    Write-Host "`n  Device may need manual intervention." -ForegroundColor Yellow
    Write-Host "  Check:" -ForegroundColor Yellow
    Write-Host "    1. Is device showing any screen activity?" -ForegroundColor Yellow
    Write-Host "    2. Try holding Power 10s to force restart" -ForegroundColor Yellow
    Write-Host "    3. If stuck in boot loop, re-enter recovery and re-flash" -ForegroundColor Yellow
}

Write-Host "`n=== FLASH PROCESS COMPLETE ===" -ForegroundColor Cyan
