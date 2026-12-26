import struct, os, mmap, zlib

MIRA = r'C:\Users\User\Documents\HS OS\SCxx_260720130853.mira'
filesize = os.path.getsize(MIRA)

with open(MIRA, 'rb') as f:
    mm = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)

# Partition table from header analysis
# field_20 = file offset, field_28 = size
partitions = [
    ('prodnv',     0x00200000,  0x00500000),
    ('wfixnv1',    0x00A02000,  0x00100000),
    ('splloader',  0x00C02000,  0x00400000),
    ('wmodem',     0x01402000,  0x00F00000),
    ('wdsp',       0x03202000,  0x00200000),
    ('wcnmodem',   0x03602000,  0x00100000),
    ('logo',       0x03802000,  0x00100000),
    ('fbootlogo',  0x03A02000,  0x00100000),
    ('boot',       0x03C02000,  0x01100000),
    ('recovery',   0x05E02000,  0x01000000),
    ('persist',    0x07E02000,  0x00200000),
    ('system',     0x08202000,  0x51400000),
    ('cache',      0x59602000,  0x09600000),
    ('userdata',   0x62C02000,  0xFFFFE000),
]

# Actually wait - the field_20 values were:
# prodnv: 0x00001000, wfixnv1: 0x00501000, etc.
# These are the values AS READ from the header entries
# The TEST showed that boot.field_20 = 0x01E01000 matches ANDROID! at 0x01E01000
# So field_20 IS the direct file offset

partitions_v2 = [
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

print('=== PARTITION FORMAT DETECTION ===')
print(f'File size: {filesize:,} bytes ({filesize//1048576} MB)\n')

for name, offset, size in partitions_v2:
    if offset >= filesize:
        print(f'  {name:12s}: offset 0x{offset:08X} BEYOND EOF')
        continue
    
    # Read first 512 bytes
    hdr = mm[offset:offset+512]
    magic = hdr[:16].hex()
    
    # Detect format
    fmt = 'UNKNOWN'
    if hdr[0:8] == b'\x00\x00\x00\x00ANDROID!':
        fmt = 'Android Boot Image'
    elif hdr[0:2] == b'\x53\xef':
        fmt = 'ext4/raw filesystem'
    elif hdr[0:2] == b'\x1f\x8b':
        fmt = 'GZIP compressed'
    elif hdr[0:3] == b'\xfd7zXZ':
        fmt = 'XZ compressed'
    elif hdr[0:6] == b'\x28\xb5\x2f\xfd\x00\x00':
        fmt = 'ZSTD compressed'
    elif hdr[0:5] == b'\x5d\x00\x00\x80\x00':
        fmt = 'LZMA compressed'
    elif hdr[0:4] == b'\x4c\x5a\x49\x42':
        fmt = 'LZ4 compressed'
    elif hdr[0:4] == b'\x02\x00\x00\x00':
        fmt = 'possibly Android sparse image'
    elif hdr[0:4] == b'\xed\x26\xff\x3a':
        fmt = 'Android sparse image'
    elif size == 0xFFFFE000:
        fmt = 'FILL_TO_END (rest of file)'
    
    # Also check for ext4 at offset+0x438
    sb_check = offset + 0x438
    if sb_check + 2 <= filesize:
        sb_magic = mm[sb_check:sb_check+2]
        if sb_magic == b'\x53\xef':
            bs = struct.unpack_from('<I', mm, sb_check + 0x18)[0]
            tb = struct.unpack_from('<I', mm, sb_check + 0x04)[0]
            ic = struct.unpack_from('<I', mm, sb_check)[0]
            vol = mm[sb_check+0x68:sb_check+0x78].split(b'\x00')[0].decode('ascii', errors='replace')
            if bs in (1024, 2048, 4096):
                fmt += f' + ext4@+0x438 (vol="{vol}", bs={bs}, blocks={tb})'
    
    actual_size = min(size, filesize - offset)
    print(f'  {name:12s}: @ 0x{offset:08X} ({offset//1048576:>3}MB) size=0x{size:08X} ({size//1048576:>4}MB) [{fmt}]')
    print(f'               magic: {magic}')

# ---- Deep check: read system partition data to detect format ----
print('\n=== SYSTEM PARTITION DEEP ANALYSIS ===')
sys_off = 0x04101000
sys_size = 0x51400000

if sys_off + sys_size > filesize:
    sys_size = filesize - sys_off
    print(f'  Adjusted size to 0x{sys_size:08X} (end of file)')

# Read several chunks to look for ext4
print(f'  Scanning system partition for ext4 superblocks...')
found_ext4 = False
for scan_off in range(sys_off, sys_off + sys_size, 4096):
    if scan_off + 0x438 + 2 > filesize:
        break
    if mm[scan_off + 0x438:scan_off + 0x438 + 2] == b'\x53\xef':
        bs = struct.unpack_from('<I', mm, scan_off + 0x438 + 0x18)[0]
        if bs in (1024, 2048, 4096):
            tb = struct.unpack_from('<I', mm, scan_off + 0x438 + 0x04)[0]
            ic = struct.unpack_from('<I', mm, scan_off + 0x438)[0]
            if tb > 100 and ic > 10:
                part_size = tb * bs
                vol = mm[scan_off + 0x438 + 0x68:scan_off + 0x438 + 0x78].split(b'\x00')[0].decode('ascii', errors='replace')
                print(f'  FOUND ext4 @ 0x{scan_off:08X} (delta=+{(scan_off-sys_off):08X}) bs={bs} blocks={tb} size={part_size//1048576}MB vol="{vol}"')
                found_ext4 = True
                break

if not found_ext4:
    # Check compression signatures at system start
    data_start = mm[sys_off:sys_off+64]
    print(f'  First 64 bytes: {data_start.hex()}')
    
    # Try to decompress as various formats
    import io
    test_sizes = [65536, 262144, 1048576]
    for tsz in test_sizes:
        chunk = mm[sys_off:sys_off+tsz]
        
        # Try gzip
        try:
            import gzip
            decompressed = gzip.decompress(chunk)
            print(f'  GZIP decompress succeeded! First 16 bytes: {decompressed[:16].hex()}')
        except:
            pass
        
        # Try zlib
        try:
            decompressed = zlib.decompress(chunk)
            print(f'  ZLIB decompress succeeded! First 16 bytes: {decompressed[:16].hex()}')
        except:
            pass
        
        # Try xz
        try:
            import lzma
            decompressed = lzma.decompress(chunk)
            print(f'  XZ/LZMA decompress succeeded! First 16 bytes: {decompressed[:16].hex()}')
        except:
            pass
        
        # Try raw deflate
        try:
            decompressed = zlib.decompress(chunk, -15)
            print(f'  Raw deflate decompress succeeded! First 16 bytes: {decompressed[:16].hex()}')
        except:
            pass

# ---- Check what's actually at system offset ----
print('\n=== FIRST 4KB OF SYSTEM PARTITION ===')
sys_data = mm[sys_off:sys_off+4096]
for row in range(0, min(256, len(sys_data)), 16):
    chunk = sys_data[row:row+16]
    hexb = ' '.join(f'{b:02X}' for b in chunk)
    ascii_b = ''.join(chr(b) if 32 <= b < 127 else '.' for b in chunk)
    print(f'  {row:04X}: {hexb}  {ascii_b}')

# ---- Also check boot.img ----
print('\n=== BOOT.IMG HEADER ===')
boot_off = 0x01E01000
boot_hdr = mm[boot_off:boot_off+256]
# Android boot image header: https://source.android.com/docs/core/architecture/bootimage/boot-image-header
if boot_hdr[0:8] == b'\x00\x00\x00\x00ANDROID!':
    kernel_size = struct.unpack_from('<I', boot_hdr, 8)[0]
    kernel_addr = struct.unpack_from('<I', boot_hdr, 12)[0]
    ramdisk_size = struct.unpack_from('<I', boot_hdr, 16)[0]
    ramdisk_addr = struct.unpack_from('<I', boot_hdr, 20)[0]
    second_size = struct.unpack_from('<I', boot_hdr, 24)[0]
    second_addr = struct.unpack_from('<I', boot_hdr, 28)[0]
    tags_addr = struct.unpack_from('<I', boot_hdr, 32)[0]
    page_size = struct.unpack_from('<I', boot_hdr, 36)[0]
    dtb_size = struct.unpack_from('<I', boot_hdr, 1024-32+8) if boot_off + 1024 <= filesize else b'\x00\x00\x00\x00'
    print(f'  Page size: {page_size}')
    print(f'  Kernel: size=0x{kernel_size:08X} ({kernel_size//1048576}MB) addr=0x{kernel_addr:08X}')
    print(f'  Ramdisk: size=0x{ramdisk_size:08X} ({ramdisk_size//1048576}MB) addr=0x{ramdisk_addr:08X}')
    print(f'  Second: size=0x{second_size:08X} addr=0x{second_addr:08X}')
    print(f'  Tags: addr=0x{tags_addr:08X}')
    
    # Calculate kernel start within boot.img
    kernel_start = page_size  # kernel always follows header page
    print(f'  Kernel data @ boot_off+0x{page_size:X} = 0x{boot_off+page_size:08X}')
    kernel_magic = mm[boot_off+page_size:boot_off+page_size+4]
    print(f'  Kernel first 4 bytes: {kernel_magic.hex()}')

# ---- Check if partitions have gaps (headers between them) ----
print('\n=== CHECKING INTER-PARTITION HEADERS ===')
for i in range(len(partitions_v2) - 1):
    name1, off1, sz1 = partitions_v2[i]
    name2, off2, sz2 = partitions_v2[i+1]
    gap_start = off1 + sz1
    gap_end = off2
    if gap_start < gap_end and gap_end < filesize:
        gap = gap_end - gap_start
        if gap > 0 and gap < 1048576:
            gap_data = mm[gap_start:gap_start+min(64, gap)]
            print(f'  Gap between {name1} and {name2}: 0x{gap_start:08X}-0x{gap_end:08X} ({gap} bytes) first16={gap_data[:16].hex()}')

# ---- Check for total data size consistency ----
last_part = partitions_v2[-1]
end_of_data = last_part[1] + last_part[2]
print(f'\n=== DATA LAYOUT ===')
print(f'  Last partition (userdata) ends at: 0x{end_of_data:08X} ({end_of_data//1048576}MB)')
print(f'  File size: 0x{filesize:08X} ({filesize//1048576}MB)')
print(f'  Overlap/difference: {end_of_data - filesize:+d} bytes')

mm.close()
