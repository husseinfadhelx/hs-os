#!/usr/bin/env python3
"""
carve_boot.py -- Android Boot Image Carver for Miracle Box .mira backups
-------------------------------------------------------------------------
Device  : VFONE Moon (Spreadtrum SC7731C)
Kernel  : 3.10.65 ARMv7

Scans the input file for the ANDROID! magic bytes, parses the v0 boot
image header, computes the exact page-aligned size, and writes boot.img.

Usage:
    python carve_boot.py [input_file] [output_file]

Defaults:
    input_file  = SCxx_260720130853.mira  (same directory as this script)
    output_file = boot.img                (same directory as this script)
"""

import sys
import os
import struct

# --------------------------------------------------------------------------
# Constants
# --------------------------------------------------------------------------

MAGIC       = b"ANDROID!"
MAGIC_LEN   = 8
HEADER_SIZE = 608           # full v0 header (magic + all fields + name + cmdline)
SCAN_CHUNK  = 4 * 1024 * 1024   # 4 MiB read chunks for scanning
OVERLAP     = MAGIC_LEN - 1     # bytes to keep between chunks for boundary hits

# Android Boot Image v0 header -- all fields little-endian
# Offset  Size  Field
#   0      8    magic = "ANDROID!"
#   8      4    kernel_size
#  12      4    kernel_addr
#  16      4    ramdisk_size
#  20      4    ramdisk_addr
#  24      4    second_size
#  28      4    second_addr
#  32      4    tags_addr
#  36      4    page_size
#  40      4    header_version (0 for v0)
#  44      4    os_version
#  48     16    name (product name, NUL-terminated)
#  64    512    cmdline (NUL-terminated)
# 576     32    id (sha-1 of kernel+ramdisk+second)

HEADER_FMT  = "<8sIIIIIIIIII"
HEADER_BYTES = struct.calcsize(HEADER_FMT)   # 48 bytes


# --------------------------------------------------------------------------
# Helpers
# --------------------------------------------------------------------------

def align(n, page):
    """Round n up to the next multiple of page."""
    if n == 0:
        return 0
    return ((n + page - 1) // page) * page


def parse_header(data, base_offset):
    """
    Parse the Android boot image header at data[0].
    Returns a dict of field values, or raises ValueError on bad magic/data.
    """
    if len(data) < HEADER_BYTES:
        raise ValueError("Not enough data to parse header")

    fields = struct.unpack(HEADER_FMT, data[:HEADER_BYTES])
    (magic, kernel_size, kernel_addr, ramdisk_size, ramdisk_addr,
     second_size, second_addr, tags_addr, page_size,
     header_version, os_version) = fields

    if magic != MAGIC:
        raise ValueError("Bad magic: %r" % magic)

    if page_size == 0:
        raise ValueError("page_size is zero -- invalid header")

    name_start = HEADER_BYTES
    name_end   = name_start + 16
    cmd_start  = name_end
    cmd_end    = cmd_start + 512

    name    = data[name_start:name_end].rstrip(b'\x00').decode('ascii', errors='replace')
    cmdline = data[cmd_start:cmd_end].rstrip(b'\x00').decode('ascii', errors='replace')

    return {
        "magic"          : magic.decode(),
        "kernel_size"    : kernel_size,
        "kernel_addr"    : kernel_addr,
        "ramdisk_size"   : ramdisk_size,
        "ramdisk_addr"   : ramdisk_addr,
        "second_size"    : second_size,
        "second_addr"    : second_addr,
        "tags_addr"      : tags_addr,
        "page_size"      : page_size,
        "header_version" : header_version,
        "os_version"     : os_version,
        "name"           : name,
        "cmdline"        : cmdline,
        "file_offset"    : base_offset,
    }


def compute_bootimg_size(hdr):
    """
    Compute exact boot.img size using the page-alignment formula:
        size = page_size
             + align(kernel_size,  page_size)
             + align(ramdisk_size, page_size)
             + align(second_size,  page_size)
    """
    p = hdr["page_size"]
    return (p
            + align(hdr["kernel_size"],  p)
            + align(hdr["ramdisk_size"], p)
            + align(hdr["second_size"],  p))


def human_size(n):
    units = ["B", "KiB", "MiB", "GiB", "TiB"]
    n = float(n)
    for unit in units[:-1]:
        if n < 1024.0:
            return "%.1f %s" % (n, unit)
        n /= 1024.0
    return "%.1f %s" % (n, units[-1])


def separator(char="=", width=62):
    print(char * width)


# --------------------------------------------------------------------------
# Scanner
# --------------------------------------------------------------------------

def find_magic(path):
    """
    Scan the file for all occurrences of ANDROID! and return their offsets.
    Uses a sliding-window approach so hits spanning chunk boundaries are caught.
    """
    hits = []
    file_size = os.path.getsize(path)

    print("[*] Scanning %s (%s) for ANDROID! magic ..." % (
        os.path.basename(path), human_size(file_size)))

    with open(path, "rb") as fh:
        buf      = b""
        read_pos = 0
        prev_mib_mark = -1

        while read_pos < file_size:
            chunk = fh.read(SCAN_CHUNK)
            if not chunk:
                break

            # keep tail of previous buffer to catch cross-boundary matches
            buf      = buf[-OVERLAP:] + chunk
            buf_base = read_pos - min(OVERLAP, read_pos)

            start = 0
            while True:
                idx = buf.find(MAGIC, start)
                if idx == -1:
                    break
                file_off = buf_base + idx
                hits.append(file_off)
                print("    >> ANDROID! found at file offset 0x%08X (%s)" % (
                    file_off, human_size(file_off)))
                start = idx + MAGIC_LEN

            read_pos += len(chunk)

            # Progress every 256 MiB
            mib_mark = read_pos // (256 * 1024 * 1024)
            if mib_mark != prev_mib_mark:
                pct = 100.0 * read_pos / file_size
                print("    ... %s / %s (%.0f%%)" % (
                    human_size(read_pos), human_size(file_size), pct))
                prev_mib_mark = mib_mark

    return hits


# --------------------------------------------------------------------------
# Main
# --------------------------------------------------------------------------

def main():
    script_dir = os.path.dirname(os.path.abspath(__file__))

    input_path  = sys.argv[1] if len(sys.argv) > 1 else \
                  os.path.join(script_dir, "SCxx_260720130853.mira")
    output_path = sys.argv[2] if len(sys.argv) > 2 else \
                  os.path.join(script_dir, "boot.img")

    if not os.path.isfile(input_path):
        print("[!] Input file not found: %s" % input_path)
        sys.exit(1)

    # -- Step 1: Find all ANDROID! magic occurrences -----------------------
    hits = find_magic(input_path)

    if not hits:
        print("[!] No ANDROID! magic bytes found in the file.")
        print("    The boot partition may be stored raw without the magic,")
        print("    or the file may be encrypted / compressed.")
        sys.exit(1)

    print("\n[+] Found %d ANDROID! candidate(s).\n" % len(hits))

    # -- Step 2: Parse each hit, collect valid headers ---------------------
    valid_headers = []
    with open(input_path, "rb") as fh:
        for offset in hits:
            fh.seek(offset)
            raw = fh.read(HEADER_SIZE)
            try:
                hdr = parse_header(raw, offset)
                valid_headers.append(hdr)
                print("[OK] Valid header at 0x%08X:" % offset)
                print("     page_size    = %d bytes" % hdr["page_size"])
                print("     kernel_size  = %d bytes (%s)" % (
                    hdr["kernel_size"], human_size(hdr["kernel_size"])))
                print("     ramdisk_size = %d bytes (%s)" % (
                    hdr["ramdisk_size"], human_size(hdr["ramdisk_size"])))
                print("     second_size  = %d bytes" % hdr["second_size"])
                print("     kernel_addr  = 0x%08X" % hdr["kernel_addr"])
                print("     ramdisk_addr = 0x%08X" % hdr["ramdisk_addr"])
                print("     second_addr  = 0x%08X" % hdr["second_addr"])
                print("     tags_addr    = 0x%08X" % hdr["tags_addr"])
                if hdr["name"]:
                    print("     name         = %r" % hdr["name"])
                if hdr["cmdline"]:
                    print("     cmdline      = %r" % hdr["cmdline"])
                print()
            except ValueError as e:
                print("[SKIP] 0x%08X: %s\n" % (offset, e))

    if not valid_headers:
        print("[!] No valid Android boot image headers found.")
        sys.exit(1)

    # Prefer the first header with non-zero kernel AND ramdisk
    chosen = valid_headers[0]
    for h in valid_headers:
        if h["kernel_size"] > 0 and h["ramdisk_size"] > 0:
            chosen = h
            break

    print("[*] Using header at offset 0x%08X" % chosen["file_offset"])

    # -- Step 3: Compute exact boot.img size --------------------------------
    p   = chosen["page_size"]
    k   = align(chosen["kernel_size"],  p)
    r   = align(chosen["ramdisk_size"], p)
    s   = align(chosen["second_size"],  p)
    img_size = p + k + r + s

    print("[*] Calculated boot.img size: %d bytes (%s)" % (
        img_size, human_size(img_size)))
    print("    Formula  : page_size + align(kernel,page) + align(ramdisk,page) + align(second,page)")
    print("    Values   : %d + %d + %d + %d" % (p, k, r, s))

    # Sanity check
    file_size = os.path.getsize(input_path)
    end_offset = chosen["file_offset"] + img_size
    if end_offset > file_size:
        print("[!] WARNING: image end (0x%08X) exceeds file size (0x%08X)." % (
            end_offset, file_size))
        print("    Clamping to file boundary -- image may be truncated.")
        img_size = file_size - chosen["file_offset"]

    # -- Step 4: Carve and write boot.img -----------------------------------
    print("\n[*] Carving %d bytes -> %s ..." % (img_size, output_path))
    with open(input_path, "rb") as fh, open(output_path, "wb") as out:
        fh.seek(chosen["file_offset"])
        remaining = img_size
        while remaining > 0:
            chunk = fh.read(min(SCAN_CHUNK, remaining))
            if not chunk:
                break
            out.write(chunk)
            remaining -= len(chunk)

    carved_size = os.path.getsize(output_path)
    print("[+] Done! boot.img written: %d bytes (%s)" % (
        carved_size, human_size(carved_size)))
    print("    Path: %s" % output_path)

    # -- Step 5: Deviceinfo-ready summary -----------------------------------
    separator()
    print("  DEVICEINFO OFFSETS  (postmarketOS / pmbootstrap)")
    separator()

    # Standard approach: base = kernel_addr - page_size
    # (matches how mkbootimg stores things for Spreadtrum devices)
    base        = chosen["kernel_addr"] - p
    kernel_off  = chosen["kernel_addr"]  - base
    ramdisk_off = chosen["ramdisk_addr"] - base
    tags_off    = chosen["tags_addr"]    - base
    second_off  = (chosen["second_addr"] - base) if chosen["second_size"] > 0 else 0

    print('  deviceinfo_flash_offset_base       = "0x%08x"' % base)
    print('  deviceinfo_flash_offset_kernel     = "0x%08x"' % kernel_off)
    print('  deviceinfo_flash_offset_ramdisk    = "0x%08x"' % ramdisk_off)
    print('  deviceinfo_flash_offset_tags       = "0x%08x"' % tags_off)
    print('  deviceinfo_flash_offset_second     = "0x%08x"' % second_off)
    print('  deviceinfo_flash_pagesize          = "%d"'     % p)
    separator()
    print()
    print("[*] Next step: run 'pmbootstrap bootimg_analyze boot.img' in WSL to verify.")


if __name__ == "__main__":
    main()
