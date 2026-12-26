import struct, os, mmap

MIRA = r'C:\Users\User\Documents\HS OS\SCxx_260720130853.mira'
OUTDIR = r'C:\Users\User\Documents\HS-OS\firmware'
filesize = os.path.getsize(MIRA)
print(f'File size: {filesize:,} bytes ({filesize//1048576} MB)')

with open(MIRA, 'rb') as f:
    mm = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)

# ---- PHASE 1: Parse header ----
# Header: 8 bytes magic, then partition entries of 48 bytes each
# Each entry structure (48 bytes):
#   [0x00-0x01]: u16 partition_index (or type)
#   [0x02-0x09]: 8 bytes - name appears at offset 2
#   Actually let's re-examine. Entry starts at 0x10 + i*0x30

# From the hex dump, entries clearly start at 0x10, spaced 0x30 apart
# Entry i at offset: 0x10 + i * 0x30

print('\n=== PARSING HEADER ENTRIES ===')
PARTITIONS = []
for i in range(20):
    entry_off = 0x10 + i * 0x30
    if entry_off + 0x30 > 4096:
        break
    entry = mm[entry_off:entry_off + 0x30]
    
    # Extract name (appears to start at offset 2 of entry, null-padded)
    raw_name = entry[0x02:0x1A]
    name = raw_name.split(b'\x00')[0].decode('ascii', errors='replace')
    if not name or len(name) < 2:
        break
    
    # Print full entry hex for analysis
    hex_str = ' '.join(f'{b:02X}' for b in entry)
    print(f'\n  Entry {i}: "{name}" @ 0x{entry_off:04X}')
    print(f'    Hex: {hex_str}')
    
    # Try different field interpretations
    # Field at 0x00-0x01: looks like partition index/type
    field_00 = struct.unpack_from('<H', entry, 0x00)[0]
    # Fields after name (at entry+0x1C to entry+0x30)
    field_1C = struct.unpack_from('<I', entry, 0x1C)[0]  # 4 bytes
    field_20 = struct.unpack_from('<I', entry, 0x20)[0]  # 4 bytes
    field_24 = struct.unpack_from('<I', entry, 0x24)[0]  # 4 bytes
    field_28 = struct.unpack_from('<I', entry, 0x28)[0]  # 4 bytes
    field_2C = struct.unpack_from('<H', entry, 0x2C)[0]  # 2 bytes
    
    print(f'    field_00=0x{field_00:04X} field_1C=0x{field_1C:08X} field_20=0x{field_20:08X} field_24=0x{field_24:08X} field_28=0x{field_28:08X} field_2C=0x{field_2C:04X}')
    
    # Check bytes at specific positions
    b30 = entry[0x30-1]  # last byte
    b31 = entry[0x30-2]  # second to last
    print(f'    last bytes: [{entry[0x2C]:02X} {entry[0x2D]:02X} {entry[0x2E]:02X} {entry[0x2F]:02X}]')
    
    PARTITIONS.append({
        'index': i,
        'name': name,
        'field_1C': field_1C,
        'field_20': field_20,
        'field_24': field_24,
        'field_28': field_28,
    })

# ---- PHASE 2: Try to figure out offsets from field values ----
print('\n=== ANALYZING FIELD VALUES ===')
print('  Trying to match fields to known positions...')

# The ANDROID! boot images were found at 0x1E01000 and 0x2F01000
# These likely correspond to boot and recovery partitions
# Let's see if any field values match these
android_offsets = [0x1E01000, 0x2F01000]
for p in PARTITIONS:
    name = p['name']
    for field_name in ['field_1C', 'field_20', 'field_24', 'field_28']:
        val = p[field_name]
        for ao in android_offsets:
            if val == ao or val == ao // 512 or val == ao // 4096:
                print(f'  MATCH: {name}.{field_name} = 0x{val:08X} matches ANDROID @ 0x{ao:08X}')

# ---- PHASE 3: Direct scan - find each partition by looking at header values ----
# Let's try the field_24 value (which for system is 0x1E101004) 
# and field_20 (0x1E514040)
# These look too large for simple offsets...
# 
# Alternative: Maybe the header doesn't contain offset/size info.
# Maybe all partitions are just concatenated after the header.
# The header ends at some point, then data follows.

# Let's check: where does the header end?
print('\n=== FINDING HEADER END ===')
last_entry_end = 0x10 + len(PARTITIONS) * 0x30
print(f'  Last entry ends at: 0x{last_entry_end:04X}')

# Check what's right after the header
for test_offset in [last_entry_end, 0x1000, 0x2000, 0x4000, 0x8000, 0x10000, 0x20000]:
    chunk = mm[test_offset:test_offset+16]
    hex_str = chunk.hex()
    is_zero = all(b == 0 for b in chunk)
    print(f'  @ 0x{test_offset:06X}: {hex_str} {"(zeros)" if is_zero else ""}')

# ---- PHASE 4: Try field_24 as block offset (in 512-byte sectors) ----
print('\n=== TESTING FIELD_24 AS SECTOR OFFSET (x512) ===')
for p in PARTITIONS:
    sector_off = p['field_24']
    byte_off = sector_off * 512
    if byte_off < filesize and byte_off > 0:
        chunk = mm[byte_off:byte_off+16]
        hex_str = ' '.join(f'{b:02X}' for b in chunk)
        # Check for known patterns
        is_android = chunk[:8] == b'\x00\x00\x00\x00ANDROID!'
        is_ext4 = chunk[0x438:0x43A] == b'\x53\xef' if byte_off + 0x43A < filesize else False
        is_zeros = all(b == 0 for b in chunk)
        print(f'  {p["name"]}: sector=0x{sector_off:08X} byte=0x{byte_off:08X} ({byte_off//1048576}MB) hex={hex_str} {"ANDROID!" if is_android else ""} {"zeros" if is_zeros else ""}')

# ---- PHASE 5: Try field_20 as block offset (in 512-byte sectors) ----
print('\n=== TESTING FIELD_20 AS SECTOR OFFSET (x512) ===')
for p in PARTITIONS:
    sector_off = p['field_20']
    byte_off = sector_off * 512
    if byte_off < filesize and byte_off > 0:
        chunk = mm[byte_off:byte_off+16]
        hex_str = ' '.join(f'{b:02X}' for b in chunk)
        is_zeros = all(b == 0 for b in chunk)
        print(f'  {p["name"]}: sector=0x{sector_off:08X} byte=0x{byte_off:08X} ({byte_off//1048576}MB) hex={hex_str} {"zeros" if is_zeros else ""}')

# ---- PHASE 6: Try field_1C as block offset (in 512-byte sectors) ----
print('\n=== TESTING FIELD_1C AS SECTOR OFFSET (x512) ===')
for p in PARTITIONS:
    sector_off = p['field_1C']
    byte_off = sector_off * 512
    if byte_off < filesize and byte_off > 0:
        chunk = mm[byte_off:byte_off+16]
        hex_str = ' '.join(f'{b:02X}' for b in chunk)
        is_zeros = all(b == 0 for b in chunk)
        print(f'  {p["name"]}: sector=0x{sector_off:08X} byte=0x{byte_off:08X} ({byte_off//1048576}MB) hex={hex_str} {"zeros" if is_zeros else ""}')

# ---- PHASE 7: Try interpreting as little-endian values at different offsets ----
print('\n=== REINTERPRETING HEADER FIELDS ===')
for i, p in enumerate(PARTITIONS):
    entry_off = 0x10 + i * 0x30
    entry = mm[entry_off:entry_off + 0x30]
    
    # Read all possible u32 values from entry
    vals = []
    for off in range(0, 0x2C, 4):
        v = struct.unpack_from('<I', entry, off)[0]
        vals.append((off, v))
    
    print(f'\n  {p["name"]} u32 values:')
    for off, v in vals:
        if v > 0 and v < filesize:
            byte_v = v * 512 if v < 10000000 else v  # heuristic
            if byte_v < filesize:
                chunk = mm[byte_v:byte_v+8]
                hex_preview = chunk.hex()
                print(f'    +0x{off:02X}: 0x{v:08X} ({v:>12,}) -> if sector*512=0x{v*512:08X} hex={hex_preview}')

mm.close()
