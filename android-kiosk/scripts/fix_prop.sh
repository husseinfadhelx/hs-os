#!/system/bin/sh
mount -o remount,rw /system

TMP="/data/local/tmp/build_fix"

# Remove all null bytes and the duplicate mainkeys line
grep -a -v "qemu.hw.mainkeys" /system/build.prop > "$TMP"
echo "qemu.hw.mainkeys=1" >> "$TMP"

# Verify before overwriting
echo "=== Lines in new file: $(wc -l < "$TMP") ==="
echo "=== Old file lines: $(wc -l < /system/build.prop) ==="
echo "=== New mainkeys line: ==="
grep "mainkeys" "$TMP"

# Overwrite
cp "$TMP" /system/build.prop
rm -f "$TMP"

# Verify result
echo "=== After overwrite ==="
grep -a "mainkeys" /system/build.prop

sync
mount -o remount,ro /system
echo "=== DONE ==="
