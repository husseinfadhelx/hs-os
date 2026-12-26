#!/system/bin/sh
# Grant root + deploy all
exec > /data/local/tmp/grant_log.txt 2>&1

echo "=== START ==="
echo "UID=$(id)"

# Find UID of our app
UID_NUM=$(pm list packages -U com.hsos.kiosk 2>/dev/null | grep com.hsos.kiosk | awk '{print $2}' | sed 's/uid://')
echo "App UID: $UID_NUM"

# Method 1: magisk --sqlite
echo "Trying magisk --sqlite..."
magisk --sqlite "REPLACE INTO policies (uid, package_name, policy, until, logging, notification) VALUES ($UID_NUM, 'com.hsos.kiosk', 1, -1, 1, 1);" 2>&1

# Method 2: sqlite3 direct
echo "Trying sqlite3..."
sqlite3 /data/adb/magisk.db "REPLACE INTO policies (uid, package_name, policy, until, logging, notification) VALUES ($UID_NUM, 'com.hsos.kiosk', 1, -1, 1, 1);" 2>&1

# Method 3: magiskpolicy
echo "Trying magiskpolicy..."
magiskpolicy --live "allow untrusted_app su su" 2>&1

# Verify
echo "=== Verify ==="
magisk --sqlite "SELECT * FROM policies;" 2>&1
magisk --sqlite "SELECT * FROM policies WHERE uid=$UID_NUM;" 2>&1

echo "=== DONE ==="
