#!/system/bin/sh
# post-fs-data.d — runs BEFORE zygote
# Move packages.xml aside so Android rebuilds it clean
# Without deleted packages → no crash loops → ADB stays alive

LOG="/data/local/tmp/postfsdata.log"
log() { echo "$1" >> "$LOG"; }

log "=== post-fs-data v2 START ==="

# Wait for /data
i=0; while [ $i -lt 30 ]; do
    if [ -d /data/system ]; then break; fi
    sleep 1; i=$((i+1))
done

PKGXML="/data/system/packages.xml"
PKGBAK="/data/system/packages.xml.bak2"

if [ -f "$PKGXML" ]; then
    # Backup first
    cp "$PKGXML" "$PKGBAK"
    log "Backed up packages.xml"
    
    # Move it aside — Android rebuilds on next boot
    mv "$PKGXML" "${PKGXML}.old"
    log "Moved packages.xml aside"
    
    # Also clear packages.list so PMS rebuilds from scratch
    mv /data/system/packages.list /data/system/packages.list.old 2>/dev/null
    
    chmod 644 "$PKGBAK"
    log "Done — PMS will rebuild clean packages.xml"
else
    log "packages.xml not found — already clean"
fi

log "=== post-fs-data v2 DONE ==="
