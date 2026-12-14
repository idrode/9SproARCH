#!/usr/bin/env python3
"""Dump C++ vtables of an Android aarch64 .so, resolving pointers through
Android packed RELA (APS2) and RELR relocations.
Usage: vtables.py lib.so [substring-of-demangled-class ...]"""
import subprocess, struct, sys

L = sys.argv[1]
want = sys.argv[2:]
d = open(L, 'rb').read()

def run(*a):
    return subprocess.run(a, capture_output=True, text=True).stdout

loads = [(int(f[1], 16), int(f[2], 16), int(f[4], 16))
         for f in (l.split() for l in run('readelf', '-lW', L).splitlines())
         if f and f[0] == 'LOAD']
def off(va):
    for o, v, fs in loads:
        if v <= va < v + fs:
            return o + va - v

sec = {}
for l in run('readelf', '-SW', L).splitlines():
    f = l.replace('[ ', '[').split()
    if len(f) > 5 and f[0].startswith("[") and f[0] != "[Nr]":
        sec[f[1]] = (int(f[3], 16), int(f[4], 16), int(f[5], 16))

relocs = {}
absrel = {}
# APS2 packed RELA
if '.rela.dyn' in sec:
    _, o, size = sec['.rela.dyn']
    buf = d[o:o + size]
    assert buf[:4] == b'APS2', buf[:4]
    pos = 4
    def sleb():
        global pos
        r = s = 0
        while True:
            b = buf[pos]; pos += 1
            r |= (b & 0x7f) << s; s += 7
            if not b & 0x80:
                if b & 0x40:
                    r -= 1 << s
                return r
    n = sleb(); offset = sleb(); addend = 0
    done = 0
    while done < n:
        gsize = sleb(); gflags = sleb()
        by_info = gflags & 1; by_off = gflags & 2; by_add = gflags & 4; has_add = gflags & 8
        if by_off: odelta = sleb()
        if by_info: info = sleb()
        if has_add and by_add: addend += sleb()
        if not has_add: addend = 0
        for _ in range(gsize):
            offset += odelta if by_off else sleb()
            if not by_info: info = sleb()
            if has_add and not by_add: addend += sleb()
            t = info & 0xffffffff
            if t == 1027:  # R_AARCH64_RELATIVE
                relocs[offset] = addend
            elif t == 257:  # R_AARCH64_ABS64 against a symbol
                absrel[offset] = (info >> 32, addend)
        done += gsize
# RELR
if '.relr.dyn' in sec:
    _, o, size = sec['.relr.dyn']
    where = 0
    for i in range(0, size, 8):
        e = struct.unpack_from('<Q', d, o + i)[0]
        if e & 1 == 0:
            where = e
            relocs[where] = struct.unpack_from('<Q', d, off(where))[0]
            where += 8
        else:
            b = e >> 1
            for k in range(63):
                if b >> k & 1:
                    a = where + k * 8
                    relocs[a] = struct.unpack_from('<Q', d, off(a))[0]
            where += 63 * 8

# symbol index -> value for ABS64
dsym = {}
for l in run('readelf', '-W', '--dyn-syms', L).splitlines():
    f = l.split()
    if len(f) >= 8 and f[0].endswith(':') and f[0][:-1].isdigit():
        dsym[int(f[0][:-1])] = int(f[1], 16)
for a, (si, add) in absrel.items():
    if dsym.get(si):
        relocs[a] = dsym[si] + add

syms = {}
for l in run('nm', '-DC', '--defined-only', L).splitlines():
    f = l.split(' ', 2)
    if len(f) == 3:
        syms.setdefault(int(f[0], 16), f[2])
for l in run('nm', '-D', '--defined-only', L).splitlines():
    f = l.split()
    if len(f) == 3 and f[2].startswith('_ZTV'):
        dem = run('c++filt', f[2]).strip()
        if want and not any(w in dem for w in want):
            continue
        base = int(f[0], 16) + 16
        print('==', dem)
        for i in range(80):
            p = relocs.get(base + i * 8)
            if p is None:
                break
            print(f'  +{i*8:3d} {syms.get(p, hex(p))[:100]}')
