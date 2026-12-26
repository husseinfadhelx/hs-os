#!/system/bin/sh
set -e
log() { echo "[HS_FIX] $1"; }

mount -o remount,rw /system

# Fix sci-keypad.kl — only keep POWER
log "Rewriting sci-keypad.kl..."
cat > /system/usr/keylayout/sci-keypad.kl << 'EOF'
key 116   POWER             WAKE
EOF
cat /system/usr/keylayout/sci-keypad.kl

# Fix headset-keyboard.kl — kill all keys
log "Rewriting headset-keyboard.kl..."
cat > /system/usr/keylayout/headset-keyboard.kl << 'EOF'
# HS OS — all headset keys disabled
EOF
cat /system/usr/keylayout/headset-keyboard.kl

# Fix gpio-keys.kl — kill HOME
log "Rewriting gpio-keys.kl..."
cat > /system/usr/keylayout/gpio-keys.kl << 'EOF'
# HS OS — gpio HOME key disabled
EOF
cat /system/usr/keylayout/gpio-keys.kl

# Fix Vendor_0000_Product_0000.kl for focaltech touchscreen
log "Creating Vendor_0000_Product_0000.kl..."
cat > /system/usr/keylayout/Vendor_0000_Product_0000.kl << 'EOF'
# HS OS — Focaltech Touchscreen Button Kill
key 139   UNKNOWN
key 158   UNKNOWN
key 172   UNKNOWN
key 330   UNKNOWN
EOF
cat /system/usr/keylayout/Vendor_0000_Product_0000.kl

# Fix build.prop — use Python-free approach with dd to handle binary junk
log "Fixing build.prop..."
# Remove any binary null bytes first
tr -d '\0' < /system/build.prop > /system/build.prop.tmp
# Now do the replacement
sed -i 's/qemu\.hw\.mainkeys=0/qemu.hw.mainkeys=1/g' /system/build.prop.tmp
sed -i 's/qemu\.hw\.mainkeys=1\(.*\)qemu\.hw\.mainkeys=0/\1/g' /system/build.prop.tmp 2>/dev/null || true
cp /system/build.prop.tmp /system/build.prop
rm -f /system/build.prop.tmp
log "build.prop mainkeys line:"
grep "qemu.hw.mainkeys" /system/build.prop || log "WARNING: mainkeys line not found"

sync
mount -o remount,ro /system

log "============================================"
log "  ALL FILES FIXED"
log "============================================"
