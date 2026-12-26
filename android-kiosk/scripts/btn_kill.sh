#!/system/bin/sh
set -e
TAG="HS_BTNKILL"
log() { echo "[$TAG] $1"; }

log "Remounting /system rw..."
mount -o remount,rw /system

log "Patching build.prop..."
sed -i 's/qemu\.hw\.mainkeys=0/qemu.hw.mainkeys=1/' /system/build.prop
grep qemu.hw.mainkeys /system/build.prop

log "Patching sci-keypad.kl..."
sed -i 's/^key 114   VOLUME_DOWN       WAKE$/# key 114   VOLUME_DOWN       WAKE/' /system/usr/keylayout/sci-keypad.kl
sed -i 's/^key 115   VOLUME_UP         WAKE$/# key 115   VOLUME_UP         WAKE/' /system/usr/keylayout/sci-keypad.kl
sed -i 's/^key 102   HOME         WAKE$/# key 102   HOME         WAKE/' /system/usr/keylayout/sci-keypad.kl
sed -i 's/^key 212     CAMERA$/# key 212     CAMERA/' /system/usr/keylayout/sci-keypad.kl
cat /system/usr/keylayout/sci-keypad.kl

log "Patching headset-keyboard.kl..."
sed -i 's/^key 226     HEADSETHOOK     WAKE$/# key 226     HEADSETHOOK     WAKE/' /system/usr/keylayout/headset-keyboard.kl
sed -i 's/^key 107     ENDCALL         WAKE$/# key 107     ENDCALL         WAKE/' /system/usr/keylayout/headset-keyboard.kl
sed -i 's/^key 223     CALL            WAKE$/# key 223     CALL            WAKE/' /system/usr/keylayout/headset-keyboard.kl
sed -i 's/^key 139     MENU            WAKE$/# key 139     MENU            WAKE/' /system/usr/keylayout/headset-keyboard.kl
sed -i 's/^key 114     VOLUME_DOWN     WAKE$/# key 114     VOLUME_DOWN     WAKE/' /system/usr/keylayout/headset-keyboard.kl
sed -i 's/^key 115     VOLUME_UP       WAKE$/# key 115     VOLUME_UP       WAKE/' /system/usr/keylayout/headset-keyboard.kl
cat /system/usr/keylayout/headset-keyboard.kl

log "Patching gpio-keys.kl..."
sed -i 's/^key 102   HOME         WAKE$/# key 102   HOME         WAKE/' /system/usr/keylayout/gpio-keys.kl
cat /system/usr/keylayout/gpio-keys.kl

log "Creating Vendor_0000_Product_0000.kl for focaltech touchscreen..."
cat > /system/usr/keylayout/Vendor_0000_Product_0000.kl << 'EOF'
# HS OS — Focaltech Touchscreen Button Kill
# Maps MENU/BACK/HOMEPAGE to UNKNOWN so Android ignores them
key 139   UNKNOWN
key 158   UNKNOWN
key 172   UNKNOWN
key 330   UNKNOWN
EOF
cat /system/usr/keylayout/Vendor_0000_Product_0000.kl

log "Syncing and remounting ro..."
sync
mount -o remount,ro /system

log "============================================"
log "  BUTTON KILL COMPLETE"
log "  build.prop: $(grep qemu.hw.mainkeys /system/build.prop)"
log "  Reboot required to apply keylayout changes"
log "============================================"
