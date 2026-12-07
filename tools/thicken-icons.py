# tools/thicken-icons.py W SRC DST: give every shape of a white symbolic SVG a white
# outline W units wide (16-unit grid), so its strokes get W thicker.
import re, sys
w, src, dst = sys.argv[1], sys.argv[2], sys.argv[3]
s = open(src).read()
s = re.sub(r'stroke:none;?', '', s)
# Inkscape leaves stroke-width on shapes that had no stroke colour: drop it
s = re.sub(r'\s*stroke-width=([\'"])[^\'"]*\1', '', s)
s = re.sub(r'stroke-width:[^;\'"]*;?', '', s)
s = re.sub(r'<svg\b', f'<svg stroke="#ffffff" stroke-width="{w}" stroke-linejoin="round" stroke-linecap="round"', s, count=1)
open(dst, 'w').write(s)
