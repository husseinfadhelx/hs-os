import struct, os, mmap

MIRA = r'C:\Users\User\Documents\HS OS\SCxx_260720130853.mira'
filesize = os.path.getsize(MIRA)

with open(MIRA, 'rb') as f:
    mm = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)

# System partition
sys_off = 0x04101000
sys_size = 0x51400000

print('=== SYSTEM PARTITION: FIRST 8KB DUMP ===')
for row in range(0, 8192, 16):
    chunk = mm[sys_off+row:sys_off+row+16]
    hexb = ' '.join(f'{b:02X}' for b in chunk)
    ascii_b = ''.join(chr(b) if 32 <= b < 127 else '.' for b in chunk)
    print(f'  {row:04X}: {hexb}  {ascii_b}')

# The non-zero data starts at +0x400 (first 0x400 bytes are zeros)
# Let's look at what's at +0x400 more carefully
print('\n=== SYSTEM @ +0x400 (where ext4 superblock SHOULD be) ===')
sb_off = sys_off + 0x400
sb = mm[sb_off:sb_off+1024]
print(f'  First 128 bytes:')
for row in range(0, 128, 16):
    chunk = sb[row:row+16]
    hexb = ' '.join(f'{b:02X}' for b in chunk)
    print(f'  +{row:04X}: {hexb}')

# Parse as ext4 superblock
print(f'\n  Parsing as ext4 superblock:')
print(f'    s_inodes_count    = 0x{struct.unpack_from("<I", sb, 0)[0]:08X} ({struct.unpack_from("<I", sb, 0)[0]})')
print(f'    s_blocks_count_lo = 0x{struct.unpack_from("<I", sb, 4)[0]:08X} ({struct.unpack_from("<I", sb, 4)[0]})')
print(f'    s_r_blocks_count  = 0x{struct.unpack_from("<I", sb, 8)[0]:08X}')
print(f'    s_free_blocks_lo  = 0x{struct.unpack_from("<I", sb, 0x0C)[0]:08X}')
print(f'    s_free_inodes     = 0x{struct.unpack_from("<I", sb, 0x10)[0]:08X}')
print(f'    s_first_data_blck = 0x{struct.unpack_from("<I", sb, 0x14)[0]:08X}')
print(f'    s_block_size      = 0x{struct.unpack_from("<I", sb, 0x18)[0]:08X} ({struct.unpack_from("<I", sb, 0x18)[0]})')
print(f'    s_blocks_per_grp  = 0x{struct.unpack_from("<I", sb, 0x1C)[0]:08X}')
print(f'    s_inodes_per_grp  = 0x{struct.unpack_from("<I", sb, 0x20)[0]:08X}')
print(f'    s_mtime           = 0x{struct.unpack_from("<I", sb, 0x2C)[0]:08X}')
print(f'    s_wtime           = 0x{struct.unpack_from("<I", sb, 0x30)[0]:08X}')
print(f'    s_magic           = 0x{struct.unpack_from("<H", sb, 0x38)[0]:04X}')
print(f'    s_state           = 0x{struct.unpack_from("<H", sb, 0x3A)[0]:04X}')
print(f'    s_errors          = 0x{struct.unpack_from("<H", sb, 0x3C)[0]:04X}')
print(f'    s_minor_rev       = 0x{struct.unpack_from("<H", sb, 0x3E)[0]:04X}')
print(f'    s_creator_os      = 0x{struct.unpack_from("<I", sb, 0x44)[0]:08X}')
print(f'    s_feature_compat  = 0x{struct.unpack_from("<I", sb, 0x5C)[0]:08X}')
print(f'    s_feature_incompat= 0x{struct.unpack_from("<I", sb, 0x60)[0]:08X}')
print(f'    s_feature_ro_comp = 0x{struct.unpack_from("<I", sb, 0x64)[0]:08X}')
vol = sb[0x68:0x78]
print(f'    s_volume_name     = {vol.hex()} = "{vol.decode("ascii","replace")}"')
print(f'    s_last_mounted    = {sb[0x78:0x88].hex()}')
print(f'    s_algo_bitmap     = 0x{struct.unpack_from("<I", sb, 0x17C)[0]:08X}')

# Now let's check: maybe the data at +0x400 is NOT an ext4 superblock but something else
# Check common signatures at different offsets
print('\n=== SIGNATURE SCAN WITHIN SYSTEM PARTITION ===')
sys_end = min(sys_off + sys_size, filesize)
sigs = [
    (b'\x53\xef', 'ext4 magic'),
    (b'ANDROID!', 'Android boot'),
    (b'\xed\x26\xff\x3a', 'Android sparse'),
    (b'\x02\x00\x00\x00', 'ext4 s_state'),
    (b'UBI#', 'UBI'),
    (b'jffs2', 'JFFS2'),
    (b'hsqs', 'SquashFS (big)'),
    (b'sqsh', 'SquashFS (le)'),
]
for sig, desc in sigs:
    pos = sys_off
    while True:
        idx = mm.find(sig, pos, sys_end)
        if idx == -1:
            break
        print(f'  {desc} @ 0x{idx:08X} (delta=+{(idx-sys_off):08X})')
        pos = idx + len(sig)

# ---- Try to extract boot.img and recovery.img ----
print('\n=== EXTRACTING BOOT.IMG ===')
boot_off = 0x01E01000
boot_size = 0x01100000
boot_data = mm[boot_off:boot_off+boot_size]
boot_path = r'C:\Users\User\Documents\HS-OS\firmware\boot.img'
os.makedirs(os.path.dirname(boot_path), exist_ok=True)
with open(boot_path, 'wb') as f:
    f.write(boot_data)
print(f'  Written {boot_size//1048576}MB to {boot_path}')

print('\n=== EXTRACTING RECOVERY.IMG ===')
rec_off = 0x02F01000
rec_size = 0x01000000
rec_data = mm[rec_off:rec_off+rec_size]
rec_path = r'C:\Users\User\Documents\HS-OS\firmware\recovery.img'
with open(rec_path, 'wb') as f:
    f.write(rec_data)
print(f'  Written {rec_size//1048576}MB to {rec_path}')

# ---- Extract system partition (raw) ----
print('\n=== EXTRACTING SYSTEM.PARTITION (raw) ===')
sys_data_start = sys_off
sys_data_end = min(sys_off + sys_size, filesize)
actual_sys_size = sys_data_end - sys_data_start

# Skip leading zeros
first_nonzero = 0
for i in range(0, actual_sys_size, 4096):
    chunk = mm[sys_data_start+i:sys_data_start+i+4096]
    if any(b != 0 for b in chunk):
        first_nonzero = i
        break

print(f'  First {first_nonzero//1048576}MB are zeros, actual data starts at +0x{first_nonzero:X}')

# Write system partition (skip leading zeros for now)
sys_path = r'C:\Users\User\Documents\HS-OS\firmware\system.img.raw'
print(f'  Extracting {actual_sys_size//1048576}MB...')
# Write in chunks to avoid memory issues
with open(sys_path, 'wb') as f:
    for i in range(0, actual_sys_size, 1048576):
        chunk = mm[sys_data_start+i:sys_data_start+i+1048576]
        f.write(chunk)
print(f'  Written to {sys_path}')

# Also try: extract only the non-zero part
sys_nz_path = r'C:\Users\User\Documents\HS-OS\firmware\system.img.nz'
print(f'  Extracting non-zero portion ({(actual_sys_size-first_nonzero)//1048576}MB)...')
with open(sys_nz_path, 'wb') as f:
    for i in range(first_nonzero, actual_sys_size, 1048576):
        chunk = mm[sys_data_start+i:sys_data_start+i+1048576]
        f.write(chunk)
print(f'  Written to {sys_nz_path}')

# Check if non-zero portion has ext4
print('\n=== CHECK IF NON-ZERO SYSTEM DATA IS EXT4 ===')
nz_start = sys_off + first_nonzero
# Check various positions for ext4 magic
for offset in range(0, min(65536, actual_sys_size - first_nonzero), 512):
    check = nz_start + offset
    if check + 0x438 + 2 > filesize:
        break
    if mm[check+0x438:check+0x438+2] == b'\x53\xef':
        bs = struct.unpack_from('<I', mm, check+0x438+0x18)[0]
        print(f'  ext4 magic at nz+0x{offset:X} (file@0x{check:08X}) block_size={bs}')

# Try reading non-zero data as ext4 starting at different offsets
for offset in [0, 0x400, 0x1000, 0x1400, 0x2000, 0x10000]:
    check = nz_start + offset
    if check + 0x43A > filesize:
        break
    if mm[check+0x438:check+0x43A] == b'\x53\xef':
        bs = struct.unpack_from('<I', mm, check+0x438+0x18)[0]
        print(f'  ext4 at nz+0x{offset:X}+0x400 block_size={bs}')

# ---- Try: what if system is actually at a DIFFERENT offset? ----
# Maybe field_20 includes some header bytes that shift the actual data
print('\n=== TRY ALTERNATIVE SYSTEM OFFSETS ===')
# Try: system data might start AFTER a per-partition header
# The 0x400 zeros might be the header, and ext4 starts at 0x400
# But we need the superblock to be somewhere...

# Let's try: read ext4 from the non-zero data with block_size=4096
# and first_data_block=0, which means the superblock IS at offset 0x400
# from the filesystem start. But where does the filesystem start?

# If filesystem starts at sys_off+0x400 (after the zero header):
fs_start = sys_off + 0x400
fs_sb = mm[fs_start:fs_start+1024]
fs_magic = struct.unpack_from('<H', fs_sb, 0x38)[0]
print(f'  fs_start=0x{fs_start:08X} magic=0x{fs_magic:04X}')
if fs_magic == 0x53EF:
    print(f'  VALID EXT4 at fs_start!')

# What if filesystem starts at sys_off + 0x1000?
fs_start2 = sys_off + 0x1000
fs_sb2 = mm[fs_start2:fs_start2+1024]
fs_magic2 = struct.unpack_from('<H', fs_sb2, 0x38)[0]
print(f'  fs_start2=0x{fs_start2:08X} magic=0x{fs_magic2:04X}')

# What about checking at every 4096 boundary within system partition?
print(f'\n  Checking ext4 at every 4096 boundary...')
for i in range(0, min(actual_sys_size, 10485760), 4096):  # Check first 10MB
    check_sb = sys_off + i + 0x400
    if check_sb + 0x40 > filesize:
        break
    if mm[check_sb+0x38:check_sb+0x3A] == b'\x53\xef':
        bs = struct.unpack_from('<I', mm, check_sb+0x18)[0]
        print(f'  FOUND ext4 magic at sys+0x{i:X}+0x400 (file@0x{check_sb:08X}) block_size={bs}')

mm.close()
print('\n=== DONE ===')
