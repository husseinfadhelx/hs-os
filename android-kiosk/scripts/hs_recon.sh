#!/system/bin/sh
#
# HS OS — Exhaustive Hardware, Software & Network Reconnaissance
# Run: adb shell su -c "sh /data/local/tmp/hs_recon.sh"
# Output: /sdcard/hs_os_recon.txt
#

OUT="/sdcard/hs_os_recon.txt"

# Wipe previous run
echo "" > "$OUT"

section() {
    echo "" >> "$OUT"
    echo "========================================================================" >> "$OUT"
    echo "  $1" >> "$OUT"
    echo "========================================================================" >> "$OUT"
    echo "" >> "$OUT"
}

kv() {
    echo "  $1 = $2" >> "$OUT"
}

echo "[HS-RECON] Starting reconnaissance..."
echo "[HS-RECON] Output: $OUT"

# ======================================================================
#  HEADER
# ======================================================================
echo "HS OS — EXHAUSTIVE SYSTEM RECONNAISSANCE" >> "$OUT"
echo "Generated: $(date)" >> "$OUT"
echo "Device: $(getprop ro.product.model)" >> "$OUT"
echo "Android: $(getprop ro.build.version.release) (API $(getprop ro.build.version.sdk))" >> "$OUT"
echo "Build: $(getprop ro.build.display.id)" >> "$OUT"

# ======================================================================
#  1. CPU / RAM / KERNEL
# ======================================================================
section "1. CPU, RAM & KERNEL SPECS"

echo "--- /proc/cpuinfo ---" >> "$OUT"
cat /proc/cpuinfo >> "$OUT"
echo "" >> "$OUT"

echo "--- /proc/meminfo ---" >> "$OUT"
cat /proc/meminfo >> "$OUT"
echo "" >> "$OUT"

echo "--- uname -a ---" >> "$OUT"
uname -a >> "$OUT"
echo "" >> "$OUT"

echo "--- uname -s ---" >> "$OUT"
uname -s >> "$OUT"
echo "--- uname -r ---" >> "$OUT"
uname -r >> "$OUT"
echo "--- uname -m ---" >> "$OUT"
uname -m >> "$OUT"
echo "--- uname -v ---" >> "$OUT"
uname -v >> "$OUT"
echo "" >> "$OUT"

echo "--- CPU frequency scaling ---" >> "$OUT"
if [ -d /sys/devices/system/cpu/cpu0/cpufreq ]; then
    kv "cpu_freq_cur" "$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq 2>/dev/null)"
    kv "cpu_freq_min" "$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_min_freq 2>/dev/null)"
    kv "cpu_freq_max" "$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq 2>/dev/null)"
    kv "cpu_governor" "$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null)"
    kv "cpu_available_governors" "$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_available_governors 2>/dev/null)"
else
    echo "  cpufreq sysfs not found" >> "$OUT"
fi
echo "" >> "$OUT"

echo "--- CPU cores online ---" >> "$OUT"
cat /sys/devices/system/cpu/online 2>/dev/null >> "$OUT"
echo "" >> "$OUT"

echo "--- /proc/version ---" >> "$OUT"
cat /proc/version >> "$OUT"
echo "" >> "$OUT"

echo "--- /proc/cmdline ---" >> "$OUT"
cat /proc/cmdline >> "$OUT"
echo "" >> "$OUT"

echo "--- /proc/loadavg ---" >> "$OUT"
cat /proc/loadavg >> "$OUT"
echo "" >> "$OUT"

echo "--- /proc/stat (first 5 lines) ---" >> "$OUT"
head -5 /proc/stat >> "$OUT"
echo "" >> "$OUT"

echo "--- zram / swap ---" >> "$OUT"
cat /proc/swaps >> "$OUT"
echo "" >> "$OUT"

# ======================================================================
#  2. DISPLAY & FRAMEBUFFER
# ======================================================================
section "2. DISPLAY & FRAMEBUFFER METRICS"

echo "--- dumpsys window displays ---" >> "$OUT"
dumpsys window displays >> "$OUT"
echo "" >> "$OUT"

echo "--- dumpsys window policy (display) ---" >> "$OUT"
dumpsys window policy >> "$OUT" 2>/dev/null
echo "" >> "$OUT"

echo "--- dumpsys SurfaceFlinger ---" >> "$OUT"
dumpsys SurfaceFlinger >> "$OUT"
echo "" >> "$OUT"

echo "--- /sys/class/graphics/fb0/ details ---" >> "$OUT"
for f in /sys/class/graphics/fb0/*; do
    if [ -f "$f" ]; then
        fname=$(basename "$f")
        val=$(cat "$f" 2>/dev/null)
        kv "$fname" "$val"
    fi
done
echo "" >> "$OUT"

echo "--- /sys/class/graphics/ listing ---" >> "$OUT"
ls -la /sys/class/graphics/ >> "$OUT"
echo "" >> "$OUT"

echo "--- framebuffer info ---" >> "$OUT"
if [ -d /sys/class/graphics/fb0 ]; then
    kv "fb_var_xres" "$(cat /sys/class/graphics/fb0/virtual_size 2>/dev/null)"
    kv "fb_var_yres" "$(cat /sys/class/graphics/fb0/stride 2>/dev/null)"
    kv "fb_bits_per_pixel" "$(cat /sys/class/graphics/fb0/bits_per_pixel 2>/dev/null)"
    kv "fb_mode" "$(cat /sys/class/graphics/fb0/modes 2>/dev/null)"
fi
echo "" >> "$OUT"

echo "--- dumpsys display ---" >> "$OUT"
dumpsys display >> "$OUT"
echo "" >> "$OUT"

echo "--- wm size ---" >> "$OUT"
wm size >> "$OUT"
echo "" >> "$OUT"

echo "--- wm density ---" >> "$OUT"
wm density >> "$OUT"
echo "" >> "$OUT"

echo "--- dumpsys power (display section) ---" >> "$OUT"
dumpsys power | head -50 >> "$OUT"
echo "" >> "$OUT"

# ======================================================================
#  3. INPUT DEVICE MAPPING
# ======================================================================
section "3. INPUT DEVICE MAPPING"

echo "--- getevent -p ---" >> "$OUT"
getevent -p >> "$OUT"
echo "" >> "$OUT"

echo "--- getevent -pl ---" >> "$OUT"
getevent -pl >> "$OUT" 2>/dev/null
echo "" >> "$OUT"

echo "--- dumpsys input ---" >> "$OUT"
dumpsys input >> "$OUT"
echo "" >> "$OUT"

echo "--- /proc/bus/input/devices ---" >> "$OUT"
cat /proc/bus/input/devices >> "$OUT"
echo "" >> "$OUT"

echo "--- /sys/class/input/ listing ---" >> "$OUT"
ls -la /sys/class/input/ >> "$OUT"
echo "" >> "$OUT"

echo "--- input device sysfs details ---" >> "$OUT"
for dev in /sys/class/input/event*; do
    if [ -d "$dev" ]; then
        devname=$(cat "$dev/device/name" 2>/dev/null)
        devphys=$(cat "$dev/device/phys" 2>/dev/null)
        devuniq=$(cat "$dev/device/uniq" 2>/dev/null)
        echo "  $dev: name=$devname phys=$devphys uniq=$devuniq" >> "$OUT"
    fi
done
echo "" >> "$OUT"

# ======================================================================
#  4. PACKAGES & APPLICATIONS
# ======================================================================
section "4. INSTALLED PACKAGES & APPLICATIONS"

echo "--- pm list packages -s (system packages) ---" >> "$OUT"
pm list packages -s >> "$OUT"
echo "" >> "$OUT"

echo "--- pm list packages -f -s (system packages with paths) ---" >> "$OUT"
pm list packages -f -s >> "$OUT"
echo "" >> "$OUT"

echo "--- pm list packages -3 (third-party packages) ---" >> "$OUT"
pm list packages -3 >> "$OUT"
echo "" >> "$OUT"

echo "--- pm list packages -3 -f (third-party with paths) ---" >> "$OUT"
pm list packages -3 -f >> "$OUT"
echo "" >> "$OUT"

echo "--- pm list packages -d (disabled packages) ---" >> "$OUT"
pm list packages -d >> "$OUT"
echo "" >> "$OUT"

echo "--- FILTER: Launcher packages ---" >> "$OUT"
pm list packages -s -f | grep -iE "launcher|home|trebuchet|nova|go" >> "$OUT"
echo "" >> "$OUT"

echo "--- FILTER: SystemUI packages ---" >> "$OUT"
pm list packages -s -f | grep -iE "systemui|statusbar|navigation" >> "$OUT"
echo "" >> "$OUT"

echo "--- FILTER: Dialer / Phone packages ---" >> "$OUT"
pm list packages -s -f | grep -iE "dialer|dialpad|phone|telecom|incall" >> "$OUT"
echo "" >> "$OUT"

echo "--- FILTER: Contacts packages ---" >> "$OUT"
pm list packages -s -f | grep -iE "contacts|contact|people" >> "$OUT"
echo "" >> "$OUT"

echo "--- FILTER: Spreadtrum / Unisoc / SPRD packages ---" >> "$OUT"
pm list packages -s -f | grep -iE "sprd|spreadtrum|unisoc|sc77|sprdroid" >> "$OUT"
echo "" >> "$OUT"

echo "--- FILTER: Google / GMS packages ---" >> "$OUT"
pm list packages -s -f | grep -iE "google|gms|gsf|vending|quicksearch" >> "$OUT"
echo "" >> "$OUT"

echo "--- FILTER: Keyboard / Input packages ---" >> "$OUT"
pm list packages -s -f | grep -iE "keyboard|inputmethod|ime|latin|sogou|baidu|iflytek" >> "$OUT"
echo "" >> "$OUT"

echo "--- FILTER: Carrier / OEM bloatware ---" >> "$OUT"
pm list packages -s -f | grep -iE "vivo|bbk|browser|email|gallery|weather|camera|video|music|theme|wallpaper|cloud|phonemanager|appstore|share|screen" >> "$OUT"
echo "" >> "$OUT"

echo "--- Default launcher ---" >> "$OUT"
dumpsys package resolver | grep -A 2 "android.intent.category.HOME" >> "$OUT" 2>/dev/null
echo "" >> "$OUT"

echo "--- dumpsys package com.android.launcher3 ---" >> "$OUT"
dumpsys package com.android.launcher3 >> "$OUT" 2>/dev/null
echo "" >> "$OUT"

echo "--- dumpsys package com.android.systemui ---" >> "$OUT"
dumpsys package com.android.systemui >> "$OUT" 2>/dev/null
echo "" >> "$OUT"

echo "--- Package sizes (top 20 by /data/app size) ---" >> "$OUT"
du -sh /data/app/*/ 2>/dev/null | sort -rh | head -20 >> "$OUT"
echo "" >> "$OUT"

# ======================================================================
#  5. NETWORK INTERFACE, WIFI, TETHERING
# ======================================================================
section "5. NETWORK INTERFACES, WIFI & TETHERING"

echo "--- ifconfig ---" >> "$OUT"
ifconfig >> "$OUT" 2>/dev/null
echo "" >> "$OUT"

echo "--- ip addr ---" >> "$OUT"
ip addr >> "$OUT" 2>/dev/null
echo "" >> "$OUT"

echo "--- ip link ---" >> "$OUT"
ip link >> "$OUT" 2>/dev/null
echo "" >> "$OUT"

echo "--- ip route ---" >> "$OUT"
ip route >> "$OUT" 2>/dev/null
echo "" >> "$OUT"

echo "--- /proc/net/ dev stats ---" >> "$OUT"
cat /proc/net/dev >> "$OUT"
echo "" >> "$OUT"

echo "--- dumpsys wifi ---" >> "$OUT"
dumpsys wifi >> "$OUT"
echo "" >> "$OUT"

echo "--- iwconfig ---" >> "$OUT"
iwconfig >> "$OUT" 2>/dev/null
echo "" >> "$OUT"

echo "--- iw list ---" >> "$OUT"
iw list >> "$OUT" 2>/dev/null
echo "" >> "$OUT"

echo "--- /sys/class/net/ listing ---" >> "$OUT"
ls -la /sys/class/net/ >> "$OUT"
echo "" >> "$OUT"

echo "--- Network interface sysfs details ---" >> "$OUT"
for iface in /sys/class/net/*; do
    ifname=$(basename "$iface")
    kv "interface" "$ifname"
    kv "  address" "$(cat $iface/address 2>/dev/null)"
    kv "  mtu" "$(cat $iface/mtu 2>/dev/null)"
    kv "  operstate" "$(cat $iface/operstate 2>/dev/null)"
    kv "  type" "$(cat $iface/type 2>/dev/null)"
    if [ -f "$iface/uevent" ]; then
        kv "  uevent" "$(cat $iface/uevent 2>/dev/null)"
    fi
done
echo "" >> "$OUT"

echo "--- settings get global tether_supported ---" >> "$OUT"
settings get global tether_supported >> "$OUT"
echo "" >> "$OUT"

echo "--- dumpsys connectivity ---" >> "$OUT"
dumpsys connectivity >> "$OUT"
echo "" >> "$OUT"

echo "--- dumpsys tethering ---" >> "$OUT"
dumpsys tethering >> "$OUT" 2>/dev/null
echo "" >> "$OUT"

echo "--- WiFi driver info ---" >> "$OUT"
cat /sys/module/wlan/parameters/version 2>/dev/null >> "$OUT"
lsmod | grep -iE "wlan|wifi|sprdwl|bcmdhd" >> "$OUT"
echo "" >> "$OUT"

echo "--- WiFi firmware ---" >> "$OUT"
ls -la /system/etc/firmware/ 2>/dev/null | grep -iE "wlan|wifi|sprd|nvram" >> "$OUT"
ls -la /vendor/firmware/ 2>/dev/null | grep -iE "wlan|wifi|sprd|nvram" >> "$OUT"
echo "" >> "$OUT"

echo "--- Bluetooth ---" >> "$OUT"
dumpsys bluetooth_manager >> "$OUT" 2>/dev/null
echo "" >> "$OUT"

# ======================================================================
#  6. MOUNT POINTS & PARTITIONS
# ======================================================================
section "6. MOUNT POINTS & PARTITIONS"

echo "--- mount ---" >> "$OUT"
mount >> "$OUT"
echo "" >> "$OUT"

echo "--- df -h ---" >> "$OUT"
df -h >> "$OUT"
echo "" >> "$OUT"

echo "--- df -h (app-specific) ---" >> "$OUT"
df -h /data /system /cache /vendor /persist /cust /mnt/vendor >> "$OUT" 2>/dev/null
echo "" >> "$OUT"

echo "--- /proc/partitions ---" >> "$OUT"
cat /proc/partitions >> "$OUT"
echo "" >> "$OUT"

echo "--- /proc/mtd ---" >> "$OUT"
cat /proc/mtd >> "$OUT" 2>/dev/null
echo "" >> "$OUT"

echo "--- /proc/dumchar (Spreadtrum partitions) ---" >> "$OUT"
cat /proc/dumchar >> "$OUT" 2>/dev/null
echo "" >> "$OUT"

echo "--- /fstab entries ---" >> "$OUT"
cat /fstab.* 2>/dev/null >> "$OUT"
cat /fstab 2>/dev/null >> "$OUT"
echo "" >> "$OUT"

echo "--- /etc/fstab ---" >> "$OUT"
cat /etc/fstab 2>/dev/null >> "$OUT"
echo "" >> "$OUT"

echo "--- block device tree ---" >> "$OUT"
ls -la /dev/block/by-name/ 2>/dev/null >> "$OUT"
echo "" >> "$OUT"

echo "--- emmc / block info ---" >> "$OUT"
for dev in /sys/block/mmcblk* /sys/block/sd*; do
    if [ -d "$dev" ]; then
        kv "$(basename $dev) size_sectors" "$(cat $dev/size 2>/dev/null)"
        kv "$(basename $dev) removable" "$(cat $dev/removable 2>/dev/null)"
        kv "$(basename $dev) ro" "$(cat $dev/ro 2>/dev/null)"
    fi
done
echo "" >> "$OUT"

echo "--- /data filesystem type ---" >> "$OUT"
mount | grep " /data " >> "$OUT"
echo "" >> "$OUT"

echo "--- /system filesystem type ---" >> "$OUT"
mount | grep " /system " >> "$OUT"
echo "" >> "$OUT"

# ======================================================================
#  7. ADDITIONAL SYSTEM PROPERTIES
# ======================================================================
section "7. KEY SYSTEM PROPERTIES"

echo "--- Board & Hardware ---" >> "$OUT"
kv "ro.product.board" "$(getprop ro.product.board)"
kv "ro.board.platform" "$(getprop ro.board.platform)"
kv "ro.hardware" "$(getprop ro.hardware)"
kv "ro.hardware.chipname" "$(getprop ro.hardware.chipname)"
kv "ro.build.product" "$(getprop ro.build.product)"
kv "ro.product.device" "$(getprop ro.product.device)"
kv "ro.product.name" "$(getprop ro.product.name)"
kv "ro.product.model" "$(getprop ro.product.model)"
kv "ro.product.brand" "$(getprop ro.product.brand)"
kv "ro.product.manufacturer" "$(getprop ro.product.manufacturer)"
echo "" >> "$OUT"

echo "--- Build Info ---" >> "$OUT"
kv "ro.build.display.id" "$(getprop ro.build.display.id)"
kv "ro.build.version.sdk" "$(getprop ro.build.version.sdk)"
kv "ro.build.version.release" "$(getprop ro.build.version.release)"
kv "ro.build.version.security_patch" "$(getprop ro.build.version.security_patch)"
kv "ro.build.date" "$(getprop ro.build.date)"
kv "ro.build.fingerprint" "$(getprop ro.build.fingerprint)"
kv "ro.build.description" "$(getprop ro.build.description)"
echo "" >> "$OUT"

echo "--- Boot & Recovery ---" >> "$OUT"
kv "ro.bootmode" "$(getprop ro.bootmode)"
kv "ro.boot.hardware" "$(getprop ro.boot.hardware)"
kv "ro.boot.serialno" "$(getprop ro.boot.serialno)"
kv "ro.boot.bootreason" "$(getprop ro.boot.bootreason)"
echo "" >> "$OUT"

echo "--- Storage ---" >> "$OUT"
kv "ro.crypto.state" "$(getprop ro.crypto.state)"
kv "ro.hardware" "$(getprop ro.hardware)"
kv "persist.sys.sd.default" "$(getprop persist.sys.sd.default)"
echo "" >> "$OUT"

echo "--- Spreadtrum-specific ---" >> "$OUT"
getprop | grep -iE "sprd|sp9832|sc7731|sprdroid|unisoc" >> "$OUT"
echo "" >> "$OUT"

echo "--- All properties (full dump) ---" >> "$OUT"
getprop >> "$OUT"
echo "" >> "$OUT"

# ======================================================================
#  8. DUMPSYS SUMMARIES
# ======================================================================
section "8. DUMPSYS SUMMARIES"

echo "--- dumpsys activity activities ---" >> "$OUT"
dumpsys activity activities >> "$OUT"
echo "" >> "$OUT"

echo "--- dumpsys activity services ---" >> "$OUT"
dumpsys activity services >> "$OUT"
echo "" >> "$OUT"

echo "--- dumpsys activity processes ---" >> "$OUT"
dumpsys activity processes >> "$OUT"
echo "" >> "$OUT"

echo "--- dumpsys meminfo (summary) ---" >> "$OUT"
dumpsys meminfo >> "$OUT"
echo "" >> "$OUT"

echo "--- dumpsys battery ---" >> "$OUT"
dumpsys battery >> "$OUT"
echo "" >> "$OUT"

echo "--- dumpsys alarm ---" >> "$OUT"
dumpsys alarm | head -50 >> "$OUT"
echo "" >> "$OUT"

echo "--- dumpsys job ---" >> "$OUT"
dumpsys jobscheduler | head -50 >> "$OUT"
echo "" >> "$OUT"

# ======================================================================
#  DONE
# ======================================================================
echo "" >> "$OUT"
echo "========================================================================" >> "$OUT"
echo "  RECONNAISSANCE COMPLETE" >> "$OUT"
echo "  File: $OUT" >> "$OUT"
echo "  Size: $(wc -c < $OUT) bytes" >> "$OUT"
echo "  Lines: $(wc -l < $OUT)" >> "$OUT"
echo "========================================================================" >> "$OUT"

echo "[HS-RECON] Done. Output: $OUT ($(wc -c < $OUT) bytes)"
