#!/usr/bin/env python3
"""Annotate objdump -d output of an aarch64 .so with the C strings that
adrp+add / adr pairs point at. Usage: annot.py lib.so in.dis out.dis"""
import re, sys, subprocess

lib, src, dst = sys.argv[1:4]
data = open(lib, 'rb').read()
ph = subprocess.run(['readelf', '-lW', lib], capture_output=True, text=True).stdout
loads = []
for l in ph.splitlines():
    f = l.split()
    if f and f[0] == 'LOAD':
        loads.append((int(f[1], 16), int(f[2], 16), int(f[4], 16)))

def cstr(va):
    for off, v, fs in loads:
        if v <= va < v + fs:
            o = off + va - v
            end = data.find(b'\0', o, o + 200)
            if end <= o:
                return None
            s = data[o:end]
            if all(32 <= c < 127 or c in (9, 10) for c in s) and len(s) >= 2:
                return s.decode().replace('\n', '\\n')
    return None

adrp = {}
out = []
for line in open(src):
    line = line.rstrip('\n')
    m = re.search(r'\tadrp\t(x\d+), ([0-9a-f]+)', line)
    if m:
        adrp[m.group(1)] = int(m.group(2), 16)
    note = None
    m = re.search(r'\tadd\t(x\d+), (x\d+), #0x([0-9a-f]+)', line)
    if m and m.group(2) in adrp:
        note = cstr(adrp[m.group(2)] + int(m.group(3), 16))
    m = re.search(r'\tadr\t(x\d+), ([0-9a-f]+)', line)
    if m:
        note = cstr(int(m.group(2), 16))
    m = re.search(r'\tldr\t\w+, \[(x\d+), #0x([0-9a-f]+)\]', line)
    if m and m.group(1) in adrp:
        note = None
    line = re.sub(r' <[^>]*@@Base[+-]0x[0-9a-f]+>', '', line)
    if note:
        line += f'    ; "{note}"'
    out.append(line)
open(dst, 'w').write('\n'.join(out) + '\n')
