#!/usr/bin/env python3
"""For every call to *::invokeCommand in the annotated disassembly, print the
calling function and the immediates stored at offsets +4 (target) and +8
(cmd id) of the command struct, best effort (tracks mov/movk constants)."""
import re, sys
lines = open(sys.argv[1]).read().splitlines()
func = None
win = []
for l in lines:
    m = re.match(r'^[0-9a-f]+ <(.*)@@Base>:', l)
    if m:
        func, win = m.group(1), []
        continue
    win.append(l)
    if re.search(r'\tbl\t\w+ <goodix::\w+::invokeCommand', l):
        regs, found = {}, []
        for w in win[-60:]:
            mm = re.search(r'\tmov\t([wx]\d+), #0x([0-9a-f]+)', w)
            if mm:
                regs[mm.group(1)[1:]] = int(mm.group(2), 16)
            mm = re.search(r'\tmovk\t([wx]\d+), #0x([0-9a-f]+), lsl #(\d+)', w)
            if mm and mm.group(1)[1:] in regs:
                regs[mm.group(1)[1:]] |= int(mm.group(2), 16) << int(mm.group(3))
            mm = re.search(r'\tmov\t([wx]\d+), (?:wzr|xzr)', w)
            if mm:
                regs[mm.group(1)[1:]] = 0
            mm = re.search(r'\tstu?r\t([wx])(\d+), \[(\w+)(?:, #(-?0x[0-9a-f]+|-?\d+))?\]', w)
            if mm and mm.group(2) in regs:
                found.append(f'{mm.group(1)}{mm.group(2)}=0x{regs[mm.group(2)]:x}->[{mm.group(3)},{mm.group(4)}]')
            mm = re.search(r'\tstp\tw(\d+), w(\d+), \[(\w+)(?:, #(-?0x[0-9a-f]+|-?\d+))?\]', w)
            if mm:
                a = regs.get(mm.group(1)); b = regs.get(mm.group(2))
                found.append(f'stp({a and hex(a)},{b and hex(b)})->[{mm.group(3)},{mm.group(4)}]')
        size = regs.get('2')
        print(f'{func[:70]:70s} size={size and hex(size)} :: ' + ' '.join(found[-4:]))
