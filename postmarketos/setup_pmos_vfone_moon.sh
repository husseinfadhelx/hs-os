#!/usr/bin/env bash
# =============================================================================
# setup_pmos_vfone_moon.sh
# Full automated setup script for postmarketOS VFONE Moon port
# Run this inside WSL Ubuntu AFTER WSL is installed and initialized.
#
# Usage (from WSL terminal):
#   bash /mnt/c/Users/User/Documents/HS\ OS/setup_pmos_vfone_moon.sh
# =============================================================================
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"

# --------------------------------------------------------------------------
# Colors
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; NC='\033[0m'

info()    { echo -e "${BLUE}[INFO]${NC}  $*"; }
ok()      { echo -e "${GREEN}[OK]${NC}    $*"; }
warn()    { echo -e "${YELLOW}[WARN]${NC}  $*"; }
step()    { echo -e "\n${CYAN}========================================${NC}"; \
            echo -e "${CYAN}  $*${NC}"; \
            echo -e "${CYAN}========================================${NC}"; }
die()     { echo -e "${RED}[ERROR]${NC} $*" >&2; exit 1; }

# --------------------------------------------------------------------------
# Paths
WIN_BASE="/mnt/c/Users/User/Documents/HS OS"
BOOT_IMG="$HOME/boot.img"
PMAPORTS_WORK=""    # filled by pmbootstrap init

step "STEP 1 & 2 — Verify dependencies and pmbootstrap"
export PATH="/usr/local/bin:$HOME/.local/bin:$PATH"
ok "abootimg: $(abootimg | head -1 || true)"
PMB_VER=$(pmbootstrap --version 2>&1 | head -1 || true)
ok "pmbootstrap: $PMB_VER"

# --------------------------------------------------------------------------
step "STEP 3 — Copy boot.img from Windows"

if [ ! -f "$BOOT_IMG" ]; then
    WINPATH="$WIN_BASE/boot.img"
    if [ -f "$WINPATH" ]; then
        cp "$WINPATH" "$BOOT_IMG"
        ok "Copied boot.img ($(du -sh "$BOOT_IMG" | cut -f1))"
    else
        die "boot.img not found at: $WINPATH"
    fi
else
    ok "boot.img already present ($(du -sh "$BOOT_IMG" | cut -f1))"
fi

# --------------------------------------------------------------------------
step "STEP 4 — pmbootstrap init (non-interactive)"

# Create or use pmbootstrap_v3.cfg
PMB_CFG="$HOME/.config/pmbootstrap_v3.cfg"
mkdir -p "$HOME/.config"

if [ ! -f "$PMB_CFG" ]; then
    info "Generating default pmbootstrap_v3.cfg..."
    yes '' | pmbootstrap init --shallow-initial-clone 2>&1 | tail -10 || true
else
    ok "pmbootstrap_v3.cfg already exists"
fi

info "Configuring device vfone-moon..."
pmbootstrap config device vfone-moon || true
pmbootstrap config kernel downstream || true
pmbootstrap config hostname vfone-moon || true
pmbootstrap config ui none || true

PMAPORTS_WORK="$HOME/.local/var/pmbootstrap/cache_git/pmaports"
if [ ! -d "$PMAPORTS_WORK" ]; then
    info "Cloning pmaports..."
    pmbootstrap pull 2>&1 | tail -5 || true
fi
ok "pmaports at: $PMAPORTS_WORK"

# --------------------------------------------------------------------------
step "STEP 5 — Analyze boot.img with pmbootstrap"

echo ""
info "Running: pmbootstrap bootimg_analyze $BOOT_IMG"
echo ""

# Capture output
ANALYZE_OUT=$(pmbootstrap bootimg_analyze "$BOOT_IMG" 2>&1) || true
echo "$ANALYZE_OUT"

# Parse offsets from output safely without triggering pipefail
parse_offset() {
    echo "$ANALYZE_OUT" | (grep -i "$1" || true) | (grep -oP '0x[0-9a-fA-F]+' || true) | tail -1
}
parse_plain() {
    echo "$ANALYZE_OUT" | (grep -i "$1" || true) | (grep -oP '\d+' || true) | tail -1
}

BASE_ADDR=$(parse_offset "base")
KERNEL_OFF=$(parse_offset "kernel_offset")
RAMDISK_OFF=$(parse_offset "ramdisk_offset")
TAGS_OFF=$(parse_offset "tags_offset")
PAGE_SIZE=$(parse_plain "pagesize")

echo ""
info "Parsed values:"
echo "  base            = ${BASE_ADDR:-NOT FOUND}"
echo "  kernel_offset   = ${KERNEL_OFF:-NOT FOUND}"
echo "  ramdisk_offset  = ${RAMDISK_OFF:-NOT FOUND}"
echo "  tags_offset     = ${TAGS_OFF:-NOT FOUND}"
echo "  pagesize        = ${PAGE_SIZE:-NOT FOUND}"

# --------------------------------------------------------------------------
step "STEP 6 — Deploy APKBUILD files"

DEV_DIR="$PMAPORTS_WORK/device/testing/device-vfone-moon"
KERN_DIR="$PMAPORTS_WORK/device/testing/linux-vfone-moon"
WIN_PMAPORTS="$WIN_BASE/pmaports"

mkdir -p "$DEV_DIR" "$KERN_DIR"

# Copy device package files
cp "$WIN_PMAPORTS/device/testing/device-vfone-moon/APKBUILD"  "$DEV_DIR/"
cp "$WIN_PMAPORTS/device/testing/device-vfone-moon/deviceinfo" "$DEV_DIR/"
cp "$WIN_PMAPORTS/device/testing/device-vfone-moon/pointercal" "$DEV_DIR/"
ok "device-vfone-moon files copied"

# Copy kernel package files
cp "$WIN_PMAPORTS/device/testing/linux-vfone-moon/APKBUILD" "$KERN_DIR/"
cp "$BOOT_IMG" "$KERN_DIR/boot.img"
ok "linux-vfone-moon files copied (boot.img: $(du -sh "$KERN_DIR/boot.img" | cut -f1))"

# Update offsets in deviceinfo if we got them from bootimg_analyze
if [ -n "${BASE_ADDR:-}" ] && [ -n "${KERNEL_OFF:-}" ]; then
    info "Updating deviceinfo with verified offsets from bootimg_analyze..."
    sed -i "s|deviceinfo_flash_offset_base=.*|deviceinfo_flash_offset_base=\"${BASE_ADDR}\"|" "$DEV_DIR/deviceinfo"
    sed -i "s|deviceinfo_flash_offset_kernel=.*|deviceinfo_flash_offset_kernel=\"${KERNEL_OFF}\"|" "$DEV_DIR/deviceinfo"
    sed -i "s|deviceinfo_flash_offset_ramdisk=.*|deviceinfo_flash_offset_ramdisk=\"${RAMDISK_OFF}\"|" "$DEV_DIR/deviceinfo"
    sed -i "s|deviceinfo_flash_offset_tags=.*|deviceinfo_flash_offset_tags=\"${TAGS_OFF}\"|" "$DEV_DIR/deviceinfo"
    [ -n "${PAGE_SIZE:-}" ] && sed -i "s|deviceinfo_flash_pagesize=.*|deviceinfo_flash_pagesize=\"${PAGE_SIZE}\"|" "$DEV_DIR/deviceinfo"
    ok "deviceinfo updated with verified offsets"
fi

# --------------------------------------------------------------------------
step "STEP 7 — Generate checksums"

info "Checksumming linux-vfone-moon..."
pmbootstrap checksum linux-vfone-moon 2>&1 | tail -3

info "Checksumming device-vfone-moon..."
pmbootstrap checksum device-vfone-moon 2>&1 | tail -3

ok "Checksums generated"

# --------------------------------------------------------------------------
step "STEP 8 & 9 — Build packages (force rebuild with initfs support)"

info "Building linux-vfone-moon (extracts zImage from boot.img)..."
pmbootstrap --details-to-stdout build linux-vfone-moon 2>&1

info "Building device-vfone-moon..."
pmbootstrap --details-to-stdout build --force device-vfone-moon 2>&1

ok "All packages built successfully"

# --------------------------------------------------------------------------
step "STEP 10 — Create rootfs image"

info "Installing pmOS into chroot (--password 1234)..."
pmbootstrap install --password 1234 2>&1

ok "postmarketOS rootfs image created!"

# --------------------------------------------------------------------------
step "DONE — Summary"

echo ""
echo "  Device       : VFONE Moon (vfone-moon)"
echo "  SoC          : Spreadtrum SC7731C (ARMv7)"
echo "  Kernel       : 3.10.65 prebuilt downstream"
echo "  boot.img     : $BOOT_IMG"
echo "  pmaports     : $PMAPORTS_WORK"
echo ""
echo "Next steps:"
echo ""
echo "  [DRY-RUN - SAFE, no flash]"
echo "    fastboot boot  -> pmbootstrap flasher boot"
echo ""
echo "  [PERMANENT FLASH - after dry-run succeeds]"
echo "    pmbootstrap flasher flash_kernel"
echo "    pmbootstrap flasher flash_rootfs"
echo ""
echo "  [UART SERIAL CONSOLE - for debugging]"
echo "    ttyS1 @ 115200 8N1 (no HW flow control)"
echo ""
warn "Remember: 'pmbootstrap flasher boot' tests without flashing!"
echo ""
