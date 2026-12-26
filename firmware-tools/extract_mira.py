import struct, os, sys

MIRA = r'C:\Users\User\Documents\HS OS\SCxx_260720130853.mira'
OUTDIR = r'C:\Users\User\Documents\HS-OS\firmware'
os.makedirs(OUTDIR, exist_ok=True)

f = open(MIRA, 'rb')
data = f.read()
f.close()

print(f'File size: {len(data):,} bytes ({len(data)//1048576} MB)')

# Parse .mira header
# Header: 8 bytes magic, then entries of 48 bytes each
header_end = 8
entries = []

for i in range(50):
    start = 8 + i * 48
    if start + 48 > 4096:
        break
    entry = data[start:start+48]
    name = entry[10:42].split(b'\x00')[0].decode('ascii', errors='replace')
    if not name or len(name) < 2:
        continue
    
    # Decode fields
    # Try: bytes 2-5 = offset from data_start (little-endian u32)
    #      bytes 42-45 = size in bytes (little-endian u32)
    offset_raw = struct.unpack_from('<I', entry, 2)[0]
    size_raw = struct.unpack_from('<I', entry, 42)[0]
    
    entries.append({
        'name': name,
        'offset_raw': offset_raw,
        'size_raw': size_raw,
        'entry_idx': i
    })
    print(f'  [{i:2d}] {name:20s} offset_raw=0x{offset_raw:08X} ({offset_raw:>12,}) size_raw=0x{size_raw:08X} ({size_raw:>12,})')

# Now scan for ext4 superblocks to validate
print('\n--- Scanning for ext4 superblocks ---')
MAGIC = b'\x53\xef'
ext4_images = []
pos = 0

while pos < len(data) - 0x500:
    idx = data.find(MAGIC, pos)
    if idx == -1:
        break
    sb = idx - 0x438
    if sb < 0 or sb >= len(data) - 0x500:
        pos = idx + 2
        continue
    
    try:
        block_size = struct.unpack_from('<I', data, sb + 0x18)[0]
        if block_size not in (1024, 2048, 4096):
            pos = idx + 2
            continue
        total_blocks = struct.unpack_from('<I', data, sb + 0x04)[0]
        inode_count = struct.unpack_from('<I', data, sb)[0]
        if total_blocks < 10 or inode_count < 2:
            pos = idx + 2
            continue
        vol_raw = data[sb + 0x68:sb + 0x78]
        vol_name = vol_raw.split(b'\x00')[0].decode('ascii', errors='replace')
        part_size = total_blocks * block_size
        # Sanity check
        if part_size > len(data) or part_size < 4096:
            pos = idx + 2
            continue
        ext4_images.append((sb, part_size, vol_name, block_size))
        print(f'  ext4 @ 0x{sb:08X} ({sb:>12,}) size={part_size//1048576:>5}MB bs={block_size} vol="{vol_name}"')
    except:
        pass
    pos = idx + 2

# Extract partitions that match .mira header entries
print('\n--- Extracting partitions ---')
for entry in entries:
    name = entry['name']
    for sb, part_size, vol_name, bs in ext4_images:
        # Match by name or by offset proximity
        if vol_name and (vol_name.lower() in name.lower() or name.lower() in vol_name.lower()):
            outpath = os.path.join(OUTDIR, f'{name}.img')
            print(f'  Extracting {name} from 0x{sb:08X}, size={part_size//1048576}MB -> {outpath}')
            with open(outpath, 'wb') as out:
                out.write(data[sb:sb+part_size])
            break
    else:
        # Try matching by position
        if entry['offset_raw'] > 0 and entry['offset_raw'] < len(data):
            # Use raw offset as approximate position
            approx_start = entry['offset_raw'] + 4096  # header offset
            if approx_start < len(data):
                # Find nearest ext4 superblock
                best = None
                for sb, ps, vn, bs in ext4_images:
                    if abs(sb - approx_start) < 1048576:  # within 1MB
                        best = (sb, ps, vn, bs)
                        break
                if best:
                    sb, ps, vn, bs = best
                    outpath = os.path.join(OUTDIR, f'{name}.img')
                    print(f'  Extracting {name} from 0x{sb:08X} (matched by position), size={ps//1048576}MB -> {outpath}')
                    with open(outpath, 'wb') as out:
                        out.write(data[sb:sb+ps])

print('\n--- Done ---')
print(f'Output: {OUTDIR}')
for f2 in os.listdir(OUTDIR):
    fpath = os.path.join(OUTDIR, f2)
    print(f'  {f2}: {os.path.getsize(fpath):,} bytes ({os.path.getsize(fpath)//1048576}MB)')
