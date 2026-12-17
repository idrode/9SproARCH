#!/usr/bin/env python3
"""Phonewave's voiceprofile.py (MIT, https://github.com/denialwm/phonewave,
services/audio/voicegen) with several `joins` per side: the original takes one
`join` and repeats it in every record it touches.

VOICEGEN=/path/to/voicegen nx769j-voiceprofile.py voice.toml OUT.bin --vault DIR
"""
import os, struct, sys
sys.path.insert(0, os.environ['VOICEGEN'])
import voiceprofile as vp
from audioreach import CTRL_LINK, MODULE_CONN, params
original, build = vp.without_modules, vp.build

def without_modules(payload, drop, joins):
    # The ADSP takes the records in order: the joins go in the last
    # MODULE_CONN, once every module exists. No empty records either.
    recs = [[m, p, v] for m, p, v in params(original(payload, drop, None))]
    conn = [r for r in recs if r[1] == MODULE_CONN]
    if joins:
        n, = struct.unpack_from('<I', conn[-1][2])
        conn[-1][2] = (vp.u32s(n + len(joins)) + conn[-1][2][4:4 + 16 * n] +
                       b''.join(vp.u32s(*j) for j in joins))
    return b''.join(vp.param(m, p, v) for m, p, v in recs
                    if not (p in (MODULE_CONN, CTRL_LINK) and v[:4] == bytes(4)))

def build_with_joins(voice, *rest):
    for side in ('rx', 'tx'):
        if 'joins' in voice[side]:
            voice[side]['join'] = voice[side]['joins']
    return build(voice, *rest)

vp.without_modules, vp.build = without_modules, build_with_joins
vp.main()
