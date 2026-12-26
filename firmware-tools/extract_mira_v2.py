import os
import struct

def extract_mira(file_path, out_dir):
    if not os.path.exists(out_dir):
        os.makedirs(out_dir)

    with open(file_path, 'rb') as f:
        header = f.read(16)
        
        while True:
            entry_header = f.read(48)
            if len(entry_header) < 48:
                break
                
            name_len = struct.unpack('<H', entry_header[0:2])[0]
            if name_len == 0:
                break
                
            name = entry_header[2:2+name_len].decode('ascii', errors='ignore').strip('\x00')
            offset = struct.unpack('<Q', entry_header[32:40])[0]
            # Mask out flags from the size field (upper 32-bits)
            size = struct.unpack('<Q', entry_header[40:48])[0] & 0xFFFFFFFF
            
            print(f"Extracting {name}... (Offset: {offset}, Size: {size})")
            
            # Save current position
            curr_pos = f.tell()
            
            # Go to offset and read data
            f.seek(offset)
            data = f.read(size)
            
            # Write data to output file
            ext = ".img"
            if name in ["splloader", "uboot", "sml", "trustos", "fdl1", "fdl2"]:
                ext = ".bin"
                
            out_file = os.path.join(out_dir, f"{name}{ext}")
            with open(out_file, 'wb') as out_f:
                out_f.write(data)
                
            # Restore position for next entry
            f.seek(curr_pos)
            
    print("Extraction complete!")

mira_file = r"C:\Users\User\Desktop\SCxx_260720130853.mira"
out_dir = r"C:\Users\User\Desktop\Moon_Extracted"
extract_mira(mira_file, out_dir)
