import struct, os, mmap, sys

MIRA = r'C:\Users\User\Documents\HS OS\SCxx_260720130853.mira'
OUTDIR = r'C:\Users\User\Documents\HS-OS\firmware'
filesize = os.path.getsize(MIRA)
os.makedirs(OUTDIR, exist_ok=True)

with open(MIRA, 'rb') as f:
    mm = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)

# Partition table (offset, size in bytes)
partitions = {
    'boot':      (0x01E01000, 0x01100000),   # 17MB - Android boot image
    'recovery':  (0x02F01000, 0x01000000),   # 16MB - Android boot image
    'system':    (0x04101000, 0x51400000),   # 1300MB - ext4 filesystem
    'cache':     (0x55501000, 0x09600000),   # 150MB
}

def extract_partition(name, offset, size, outpath):
    """Extract partition from .mira file in chunks"""
    actual_size = min(size, filesize - offset)
    print(f'  {name}: extracting 0x{actual_size:08X} bytes ({actual_size//1048576}MB) from offset 0x{offset:08X}')
    
    CHUNK = 1048576  # 1MB chunks
    written = 0
    with open(outpath, 'wb') as f:
        while written < actual_size:
            to_read = min(CHUNK, actual_size - written)
            data = mm[offset + written:offset + written + to_read]
            f.write(data)
            written += to_read
            pct = written * 100 // actual_size
            if pct % 10 == 0 or written == actual_size:
                print(f'    {pct}% ({written//1048576}MB/{actual_size//1048576}MB)', end='\r')
    print()
    actual = os.path.getsize(outpath)
    print(f'  {name}: written {actual:,} bytes ({actual//1048576}MB) to {outpath}')
    return actual

# Verify ext4 in system partition
print('=== VERIFYING EXT4 SUPERBLOCK ===')
sys_off = 0x04101000
sb = mm[sys_off + 0x400:sys_off + 0x400 + 1024]
magic = struct.unpack_from('<H', sb, 0x38)[0]
inodes = struct.unpack_from('<I', sb, 0)[0]
blocks = struct.unpack_from('<I', sb, 4)[0]
log_bs = struct.unpack_from('<I', sb, 0x18)[0]
block_size = 1024 << log_bs
vol = sb[0x68:0x78].split(b'\x00')[0].decode('ascii', errors='replace')
print(f'  Magic: 0x{magic:04X} (expected 0xEF53)')
print(f'  Volume: {vol.encode("ascii","replace").decode("ascii")}')
print(f'  Inodes: {inodes}')
print(f'  Blocks: {blocks}')
print(f'  Block size: {block_size} bytes')
print(f'  Filesystem size: {blocks * block_size // 1048576} MB')

# Verify boot.img
print('\n=== VERIFYING BOOT.IMG ===')
boot_off = 0x01E01000
boot_magic = mm[boot_off:boot_off+8]
print(f'  Magic: {boot_magic}')
if boot_magic == b'ANDROID!':
    ks = struct.unpack_from('<I', mm, boot_off + 8)[0]
    rs = struct.unpack_from('<I', mm, boot_off + 16)[0]
    ps = struct.unpack_from('<I', mm, boot_off + 36)[0]
    print(f'  Kernel: {ks//1048576}MB, Ramdisk: {rs//1048576}MB, PageSize: {ps}')
else:
    print('  WARNING: Not a valid Android boot image!')

# Verify recovery.img
print('\n=== VERIFYING RECOVERY.IMG ===')
rec_off = 0x02F01000
rec_magic = mm[rec_off:rec_off+8]
print(f'  Magic: {rec_magic}')

# Extract partitions
print('\n=== EXTRACTING PARTITIONS ===')
for name, (offset, size) in partitions.items():
    outpath = os.path.join(OUTDIR, f'{name}.img')
    extract_partition(name, offset, size, outpath)

# Also extract persist (might be needed)
persist_off = 0x03F01000
persist_size = 0x00200000
outpath = os.path.join(OUTDIR, 'persist.img')
print(f'\n  persist: extracting 0x{persist_size:08X} bytes ({persist_size//1048576}MB)')
with open(outpath, 'wb') as f:
    f.write(mm[persist_off:persist_off+persist_size])
print(f'  persist: written to {outpath}')

mm.close()
print('\n=== EXTRACTION COMPLETE ===')
for f in sorted(os.listdir(OUTDIR)):
    if f.endswith('.img'):
        fpath = os.path.join(OUTDIR, f)
        print(f'  {f}: {os.path.getsize(fpath):,} bytes ({os.path.getsize(fpath)//1048576}MB)')
