import struct, os, sys, mmap

MIRA = r'C:\Users\User\Documents\HS OS\SCxx_260720130853.mira'
filesize = os.path.getsize(MIRA)
print(f'File size: {filesize:,} bytes ({filesize//1048576} MB)')

# Memory map the file (read-only, no need to load all into RAM)
with open(MIRA, 'rb') as f:
    mm = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)

# ---- PHASE 1: Header hex dump ----
print('\n=== HEADER (first 512 bytes) ===')
for row in range(0, 512, 16):
    chunk = mm[row:row+16]
    hexb = ' '.join(f'{b:02X}' for b in chunk)
    ascii_b = ''.join(chr(b) if 32 <= b < 127 else '.' for b in chunk)
    print(f'  {row:04X}: {hexb}  {ascii_b}')

# ---- PHASE 2: Find ext4 superblocks ----
print('\n=== SCANNING FOR EXT4 SUPERBLOCKS ===')
MAGIC = b'\x53\xef'
ext4_found = []

# Scan at 4096-byte boundaries first (ext4 superblock is at offset 0x438 within a 1KB block)
pos = 0
scan_step = 4096  # Check every 4KB
while pos < filesize - 1024:
    sb_pos = pos + 0x438
    if sb_pos + 2 > filesize:
        break
    if mm[sb_pos:sb_pos+2] == MAGIC:
        block_size = struct.unpack_from('<I', mm, sb_pos + 0x18)[0]
        if block_size in (512, 1024, 2048, 4096):
            total_blocks = struct.unpack_from('<I', mm, sb_pos + 0x04)[0]
            inode_count = struct.unpack_from('<I', mm, sb_pos)[0]
            if total_blocks >= 100 and inode_count >= 10:
                part_size = total_blocks * block_size
                if part_size <= filesize and part_size >= 65536:
                    vol_raw = mm[sb_pos + 0x68:sb_pos + 0x78]
                    vol_name = vol_raw.split(b'\x00')[0].decode('ascii', errors='replace')
                    feature_compat = struct.unpack_from('<I', mm, sb_pos + 0x005C)[0]
                    feature_incompat = struct.unpack_from('<I', mm, sb_pos + 0x0060)[0]
                    # Check for duplicates
                    dup = any(abs(e[0] - pos) < 4096 for e in ext4_found)
                    if not dup:
                        ext4_found.append((pos, sb_pos, part_size, vol_name, block_size, total_blocks))
                        print(f'  ext4 @ 0x{pos:08X} sb=0x{sb_pos:08X} size={part_size//1048576:>5}MB bs={block_size} blocks={total_blocks} vol="{vol_name}" feat_incompat=0x{feature_incompat:04X}')
    pos += scan_step

if not ext4_found:
    print('  No ext4 found at 4096-aligned. Scanning at 512-byte...')
    pos = 0
    while pos < filesize - 1024:
        sb_pos = pos + 0x438
        if sb_pos + 2 > filesize:
            break
        if mm[sb_pos:sb_pos+2] == MAGIC:
            block_size = struct.unpack_from('<I', mm, sb_pos + 0x18)[0]
            if block_size in (512, 1024, 2048, 4096):
                total_blocks = struct.unpack_from('<I', mm, sb_pos + 0x04)[0]
                inode_count = struct.unpack_from('<I', mm, sb_pos)[0]
                if total_blocks >= 100 and inode_count >= 10:
                    part_size = total_blocks * block_size
                    if part_size <= filesize and part_size >= 65536:
                        vol_raw = mm[sb_pos + 0x68:sb_pos + 0x78]
                        vol_name = vol_raw.split(b'\x00')[0].decode('ascii', errors='replace')
                        dup = any(abs(e[0] - pos) < 4096 for e in ext4_found)
                        if not dup:
                            ext4_found.append((pos, sb_pos, part_size, vol_name, block_size, total_blocks))
                            print(f'  ext4 @ 0x{pos:08X} sb=0x{sb_pos:08X} size={part_size//1048576:>5}MB bs={block_size} blocks={total_blocks} vol="{vol_name}"')
        pos += 512

# ---- PHASE 3: Also scan for raw ext4 magic at any position ----
print(f'\n=== RAW MAGIC SCAN (all 0x53EF occurrences, first 50) ===')
pos = 0
count = 0
while pos < filesize and count < 50:
    idx = mm.find(MAGIC, pos)
    if idx == -1:
        break
    # Check context around this magic
    # Is there a valid block_size nearby?
    nearby = False
    for delta in range(-0x438, 0x438+2, 512):
        check_pos = idx - delta
        if 0 <= check_pos < filesize - 0x100:
            try:
                bs = struct.unpack_from('<I', mm, check_pos + 0x18)[0]
                if bs in (512, 1024, 2048, 4096):
                    nearby = True
                    break
            except:
                pass
    print(f'  Magic @ 0x{idx:08X} ({idx:>12,}) nearby_valid_sb={nearby}')
    count += 1
    pos = idx + 2

# ---- PHASE 4: Analyze first 4KB header for partition table ----
print('\n=== MIRA HEADER STRUCTURE ANALYSIS ===')
header = mm[:4096]

# Dump all non-zero regions
print('  Non-zero regions in header:')
prev_nonzero = False
region_start = 0
for i in range(4096):
    is_nonzero = header[i] != 0
    if is_nonzero and not prev_nonzero:
        region_start = i
    elif not is_nonzero and prev_nonzero:
        region_data = header[region_start:i]
        hex_preview = region_data[:32].hex()
        ascii_preview = ''.join(chr(b) if 32 <= b < 127 else '.' for b in region_data[:32])
        print(f'    0x{region_start:04X}-0x{i:04X} ({i-region_start} bytes): {hex_preview} | {ascii_preview}')
    prev_nonzero = is_nonzero
if prev_nonzero:
    region_data = header[region_start:4096]
    hex_preview = region_data[:32].hex()
    ascii_preview = ''.join(chr(b) if 32 <= b < 127 else '.' for b in region_data[:32])
    print(f'    0x{region_start:04X}-0x1000 ({4096-region_start} bytes): {hex_preview} | {ascii_preview}')

# ---- PHASE 5: Scan 2nd MB boundary for patterns ----
print('\n=== SCAN FOR "ANDROID-BOOT" / "FBPK" / "FFBM" markers ===')
markers = [b'FBPK', b'FFBM', b'ANDR', b'bootimg', b'ANDROID-BOOT', b'mira', b'MIRA', 
           b'system', b'boot\x00', b'recovery\x00', b'cache\x00', b'userdata\x00',
           b'prodnv', b'splloader']
for marker in markers:
    pos = 0
    found_count = 0
    while found_count < 5:
        idx = mm.find(marker, pos)
        if idx == -1:
            break
        context = mm[max(0,idx-4):idx+len(marker)+16]
        print(f'  "{marker.decode("ascii",errors="replace")}" @ 0x{idx:08X}: {context.hex()}')
        found_count += 1
        pos = idx + len(marker)

# ---- PHASE 6: Check for Android sparse image header ----
print('\n=== ANDROID SPARSE IMAGE CHECK ===')
# Android sparse image magic: 0xED26FF3A
sparse_magic = struct.pack('<I', 0xED26FF3A)
pos = 0
while True:
    idx = mm.find(sparse_magic, pos)
    if idx == -1:
        break
    major = struct.unpack_from('<H', mm, idx+4)[0]
    minor = struct.unpack_from('<H', mm, idx+6)[0]
    hdr_sz = struct.unpack_from('<H', mm, idx+8)[0]
    blk_sz = struct.unpack_from('<H', mm, idx+10)[0]
    total_blks = struct.unpack_from('<I', mm, idx+12)[0]
    total_chunks = struct.unpack_from('<I', mm, idx+16)[0]
    img_checksum = struct.unpack_from('<I', mm, idx+20)[0]
    print(f'  Sparse image @ 0x{idx:08X}: v{major}.{minor} hdr_sz={hdr_sz} blk_sz={blk_sz} total_blks={total_blks} chunks={total_chunks}')
    pos = idx + hdr_sz

# ---- SUMMARY ----
print('\n=== SUMMARY ===')
print(f'Total ext4 partitions found: {len(ext4_found)}')
for i, (pos, sb, size, name, bs, blocks) in enumerate(ext4_found):
    print(f'  [{i}] 0x{sb:08X}: "{name}" ({size//1048576}MB, {blocks} blocks, bs={bs})')

mm.close()
