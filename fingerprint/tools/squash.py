#!/usr/bin/env python3
"""Join a split Qualcomm image (name.mdt + name.bNN) into one ELF (.mbn),
placing each segment at its p_offset, like pil-squasher."""
import struct, sys, os

mdt, out = sys.argv[1], sys.argv[2]
base = mdt[:-4]
hdr = open(mdt, 'rb').read()
assert hdr[:4] == b'\x7fELF' and hdr[4] == 2, 'expects ELF64'
phoff, = struct.unpack_from('<Q', hdr, 0x20)
phentsize, phnum = struct.unpack_from('<HH', hdr, 0x36)
img = bytearray()

def put(off, data):
    if len(img) < off + len(data):
        img.extend(b'\0' * (off + len(data) - len(img)))
    img[off:off + len(data)] = data

put(0, hdr)
for i in range(phnum):
    p_type, p_flags, p_offset, _, _, p_filesz = struct.unpack_from(
        '<IIQQQQ', hdr, phoff + i * phentsize)
    seg = f'{base}.b{i:02d}'
    if p_filesz == 0 or not os.path.exists(seg):
        continue
    data = open(seg, 'rb').read()
    assert len(data) == p_filesz, f'{seg}: {len(data)} != {p_filesz}'
    put(p_offset, data)
    print(f'seg {i}: off=0x{p_offset:x} size={p_filesz} flags=0x{p_flags:x}')
open(out, 'wb').write(img)
print(f'{out}: {len(img)} bytes')
