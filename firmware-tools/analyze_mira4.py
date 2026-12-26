import struct, os, mmap

MIRA = r'C:\Users\User\Documents\HS OS\SCxx_260720130853.mira'
filesize = os.path.getsize(MIRA)

with open(MIRA, 'rb') as f:
    mm = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)

# Partition table
partitions = [
    ('prodnv',     0x00001000,  0x00500000),
    ('wfixnv1',    0x00501000,  0x00100000),
    ('splloader',  0x00601000,  0x00400000),
    ('wmodem',     0x00A01000,  0x00F00000),
    ('wdsp',       0x01901000,  0x00200000),
    ('wcnmodem',   0x01B01000,  0x00100000),
    ('logo',       0x01C01000,  0x00100000),
    ('fbootlogo',  0x01D01000,  0x00100000),
    ('boot',       0x01E01000,  0x01100000),
    ('recovery',   0x02F01000,  0x01000000),
    ('persist',    0x03F01000,  0x00200000),
    ('system',     0x04101000,  0x51400000),
    ('cache',      0x55501000,  0x09600000),
    ('userdata',   0x5EB01000,  0xFFFFE000),
]

# ---- 1. Verify boot.img is valid Android boot image ----
print('=== VERIFY BOOT.IMG ===')
boot_off = 0x01E01000
boot_data = mm[boot_off:boot_off+256]
# Standard Android boot image: ANDROID! at offset 0
# But our data has 4 bytes prefix: 00 00 00 00
# Check if there's a secondary header
print(f'  First 32 bytes: {boot_data[:32].hex()}')

# Maybe the Miracle format adds a 4-byte header per partition?
# Try reading boot image starting at offset +4
boot2 = boot_data[4:]
if boot2[:8] == b'ANDROID!':
    print(f'  ANDROID! found at +4 offset (Miracle header = 4 bytes)')
    ks = struct.unpack_from('<I', boot2, 8)[0]
    ka = struct.unpack_from('<I', boot2, 12)[0]
    rs = struct.unpack_from('<I', boot2, 16)[0]
    ra = struct.unpack_from('<I', boot2, 20)[0]
    ps = struct.unpack_from('<I', boot2, 36)[0]
    print(f'  kernel_size=0x{ks:08X} ({ks//1048576}MB) kernel_addr=0x{ka:08X}')
    print(f'  ramdisk_size=0x{rs:08X} ({rs//1048576}MB) ramdisk_addr=0x{ra:08X}')
    print(f'  page_size={ps}')
    
    # The real data starts at boot_off + 4 + ps
    real_data_start = boot_off + 4 + ps
    first_kernel_bytes = mm[real_data_start:real_data_start+4]
    print(f'  Kernel data @ 0x{real_data_start:08X}: {first_kernel_bytes.hex()}')
    # ARM kernel starts with specific instructions
    if first_kernel_bytes[0:2] == b'\x00\x00' or first_kernel_bytes[2:4] == b'\x00\x00':
        print(f'  Looks like valid ARM kernel (zImage)')

# ---- 2. Check all partition offsets for ext4 superblock at +0x400 ----
print('\n=== EXT4 SUPERBLOCK SCAN WITHIN EACH PARTITION ===')
for name, off, size in partitions:
    if name == 'userdata':
        continue
    actual_size = min(size, filesize - off)
    
    # ext4 superblock is at byte 1024 (0x400) from partition start
    sb_pos = off + 0x400
    if sb_pos + 1024 > filesize:
        continue
    
    # Read 1024 bytes of superblock area
    sb_data = mm[sb_pos:sb_pos+1024]
    magic = sb_data[0x38:0x3A]  # ext4 magic at offset 0x38 within superblock (absolute offset 0x438 from partition start)
    
    # Wait - ext4 superblock structure:
    # offset 0x00: s_inodes_count
    # offset 0x04: s_blocks_count_lo
    # offset 0x08: s_r_blocks_count_lo
    # offset 0x0C: s_free_blocks_count_lo
    # offset 0x10: s_free_inodes_count
    # offset 0x14: s_first_data_block
    # offset 0x18: s_block_size
    # The magic 0x53EF is at offset 0x38 within the superblock
    
    # So from partition start, superblock is at 0x400, and magic is at 0x400+0x38 = 0x438
    # From file start: off + 0x438
    magic_pos = off + 0x438
    if magic_pos + 2 > filesize:
        continue
    magic_bytes = mm[magic_pos:magic_pos+2]
    
    if magic_bytes == b'\x53\xef':
        # Read full superblock
        sb_start = off + 0x400
        sb = mm[sb_start:sb_start+1024]
        inode_count = struct.unpack_from('<I', sb, 0)[0]
        blocks_lo = struct.unpack_from('<I', sb, 4)[0]
        r_blocks_lo = struct.unpack_from('<I', sb, 8)[0]
        free_blocks_lo = struct.unpack_from('<I', sb, 0x0C)[0]
        free_inodes = struct.unpack_from('<I', sb, 0x10)[0]
        first_data = struct.unpack_from('<I', sb, 0x14)[0]
        block_size = struct.unpack_from('<I', sb, 0x18)[0]
        blocks_per_group = struct.unpack_from('<I', sb, 0x1C)[0]
        inodes_per_group = struct.unpack_from('<I', sb, 0x20)[0]
        feature_compat = struct.unpack_from('<I', sb, 0x5C)[0]
        feature_incompat = struct.unpack_from('<I', sb, 0x60)[0]
        feature_ro_compat = struct.unpack_from('<I', sb, 0x64)[0]
        vol_name = sb[0x68:0x78].split(b'\x00')[0].decode('ascii', errors='replace')
        
        total_size = blocks_lo * block_size if block_size in (1024, 2048, 4096) else 0
        
        print(f'  {name:12s}: ext4 FOUND @ 0x{off:08X}+0x400')
        print(f'    inode_count={inode_count} blocks={blocks_lo} bs={block_size} vol="{vol_name.encode("ascii","replace").decode("ascii")}"')
        print(f'    feature_compat=0x{feature_compat:08X} incompat=0x{feature_incompat:08X} ro_compat=0x{feature_ro_compat:08X}')
        print(f'    total_size={total_size//1048576}MB first_data_block={first_data}')
    else:
        # Check at offset +0x400 directly
        sb_raw = mm[off+0x400:off+0x402]
        first16 = mm[off:off+16].hex()
        print(f'  {name:12s}: NO ext4 at +0x400 (magic={sb_raw.hex()}) first16={first16}')

# ---- 3. Deep scan of system partition ----
print('\n=== SYSTEM PARTITION DEEP SCAN ===')
sys_off = 0x04101000
sys_size = 0x51400000
if sys_off + sys_size > filesize:
    sys_size = filesize - sys_off

print(f'  Scanning {sys_size//1048576}MB for non-zero data...')

# Find first non-zero byte
first_nonzero = None
for i in range(0, min(sys_size, 67108864), 4096):  # Check first 64MB
    chunk = mm[sys_off+i:sys_off+i+4096]
    if any(b != 0 for b in chunk):
        # Find exact position
        for j in range(4096):
            if sys_off+i+j < filesize and mm[sys_off+i+j] != 0:
                first_nonzero = sys_off + i + j
                break
        if first_nonzero:
            break

if first_nonzero:
    print(f'  First non-zero byte @ 0x{first_nonzero:08X} (delta=+{(first_nonzero-sys_off):08X} from partition start)')
    # Show context
    ctx = mm[first_nonzero:first_nonzero+64]
    hexb = ' '.join(f'{b:02X}' for b in ctx[:32])
    ascii_b = ''.join(chr(b) if 32 <= b < 127 else '.' for b in ctx[:32])
    print(f'  Context: {hexb}')
    print(f'  ASCII:   {ascii_b}')
else:
    print(f'  WARNING: Entire system partition is all zeros in first 64MB!')
    # Check further
    for i in range(67108864, min(sys_size, sys_size), 1048576):  # Check each MB
        chunk = mm[sys_off+i:sys_off+i+1024]
        if any(b != 0 for b in chunk):
            first_nonzero = sys_off + i
            print(f'  First non-zero byte found much later @ 0x{first_nonzero:08X} (delta=+{(first_nonzero-sys_off):08X})')
            ctx = mm[first_nonzero:first_nonzero+32]
            hexb = ' '.join(f'{b:02X}' for b in ctx)
            print(f'  Context: {hexb}')
            break
    if not first_nonzero:
        print(f'  ENTIRE system partition is zeros!')

# ---- 4. Check what data follows each partition ----
print('\n=== PARTITION BOUNDARY DATA ===')
for i, (name, off, size) in enumerate(partitions):
    if name == 'userdata':
        continue
    actual_end = off + min(size, filesize - off)
    if actual_end + 256 <= filesize:
        after = mm[actual_end:actual_end+64]
        non_zero = any(b != 0 for b in after)
        print(f'  After {name}: @ 0x{actual_end:08X} non-zero={non_zero} hex={after[:16].hex()}')

# ---- 5. Check if there's a secondary header after the primary one ----
print('\n=== CHECKING FOR SECONDARY HEADER @ 0x2000 ===')
sec = mm[0x2000:0x2000+256]
hexb = sec[:64].hex()
print(f'  @ 0x2000: {hexb}')
# Parse as possible secondary partition entries
for i in range(10):
    entry_off = 0x2000 + i * 0x30
    if entry_off + 0x30 > 0x3000:
        break
    entry = mm[entry_off:entry_off+0x30]
    name_bytes = entry[0x02:0x1A].split(b'\x00')[0]
    if name_bytes and len(name_bytes) >= 3:
        try:
            name_str = name_bytes.decode('ascii')
            field_20 = struct.unpack_from('<I', entry, 0x20)[0]
            field_28 = struct.unpack_from('<I', entry, 0x28)[0]
            print(f'  Entry {i}: "{name_str}" field_20=0x{field_20:08X} field_28=0x{field_28:08X}')
        except:
            pass

# ---- 6. Try reading ext4 at non-standard positions within system ----
print('\n=== SEARCHING FOR EXT4 WITHIN SYSTEM (any 1024-byte boundary) ===')
sys_data_start = first_nonzero if first_nonzero else sys_off
# Search within system partition
search_end = min(sys_off + sys_size, filesize)
found = 0
for check in range(sys_off, search_end, 1024):
    if check + 0x438 + 2 > filesize:
        break
    if mm[check+0x438:check+0x438+2] == b'\x53\xef':
        sb = mm[check:check+1024]
        bs = struct.unpack_from('<I', sb, 0x18)[0]
        if bs in (1024, 2048, 4096):
            tb = struct.unpack_from('<I', sb, 0x04)[0]
            ic = struct.unpack_from('<I', sb, 0)[0]
            if tb > 1000 and ic > 100:
                vol = sb[0x68:0x78].split(b'\x00')[0].decode('ascii', errors='replace')
                print(f'  ext4 @ 0x{check:08X} (delta=+{(check-sys_off):08X}) bs={bs} blocks={tb} size={tb*bs//1048576}MB vol="{vol.encode("ascii","replace").decode("ascii")}"')
                found += 1
                if found >= 5:
                    break

if found == 0:
    print('  No ext4 found within system partition')

mm.close()
