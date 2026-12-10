#!/usr/bin/env python3
# Simulated touchscreen for testing shell gestures without a finger.
# Copies the axes of the real Goodix touchscreen so Hyprland maps it the same.
# Usage: touchsim.py tap X Y            (logical px, screen 558x1240)
#        touchsim.py swipe X1 Y1 X2 Y2 [ms]
#        touchsim.py drag X1 Y1 HOLDms X2 Y2 ms [X3 Y3 ms ...]   (long press, then along the points)
#        touchsim.py swipe2 X1 Y1 X2 Y2 [ms] [gap]   (two fingers, gap px apart in x)
import sys, time
from evdev import UInput, InputDevice, ecodes as e, list_devices

SCREEN_W, SCREEN_H = 558, 1240

real = next(InputDevice(p) for p in list_devices() if "Goodix" in InputDevice(p).name)
absinfo = dict(real.capabilities(absinfo=True)[e.EV_ABS])
caps = {
    e.EV_KEY: [e.BTN_TOUCH],
    e.EV_ABS: [(c, absinfo[c]) for c in (e.ABS_MT_SLOT, e.ABS_MT_TRACKING_ID,
                                         e.ABS_MT_POSITION_X, e.ABS_MT_POSITION_Y) if c in absinfo],
}
mx = absinfo[e.ABS_MT_POSITION_X].max
my = absinfo[e.ABS_MT_POSITION_Y].max
ui = UInput(caps, name="nx769j-touchsim", input_props=[e.INPUT_PROP_DIRECT])
time.sleep(1.0)  # let Hyprland pick the device up
tid = 100

def sx(x): return int(x * mx / SCREEN_W)
def sy(y): return int(y * my / SCREEN_H)

def frame(points, down):
    """points: list of (slot, x, y); down: list of slots going down / None for up"""
    for slot, x, y in points:
        ui.write(e.EV_ABS, e.ABS_MT_SLOT, slot)
        ui.write(e.EV_ABS, e.ABS_MT_POSITION_X, sx(x))
        ui.write(e.EV_ABS, e.ABS_MT_POSITION_Y, sy(y))
    ui.syn()

def press(slots_xy):
    global tid
    for slot, x, y in slots_xy:
        ui.write(e.EV_ABS, e.ABS_MT_SLOT, slot)
        ui.write(e.EV_ABS, e.ABS_MT_TRACKING_ID, tid); tid += 1
        ui.write(e.EV_ABS, e.ABS_MT_POSITION_X, sx(x))
        ui.write(e.EV_ABS, e.ABS_MT_POSITION_Y, sy(y))
    ui.write(e.EV_KEY, e.BTN_TOUCH, 1)
    ui.syn()

def release(slots):
    for slot in slots:
        ui.write(e.EV_ABS, e.ABS_MT_SLOT, slot)
        ui.write(e.EV_ABS, e.ABS_MT_TRACKING_ID, -1)
    ui.write(e.EV_KEY, e.BTN_TOUCH, 0)
    ui.syn()

def move(fingers, x1, y1, x2, y2, ms, gap=0):
    steps = max(2, ms // 10)
    for i in range(1, steps + 1):
        t = i / steps
        x, y = x1 + (x2 - x1) * t, y1 + (y2 - y1) * t
        frame([(s, x + s * gap, y) for s in range(fingers)], None)
        time.sleep(ms / 1000 / steps)

cmd = sys.argv[1]
a = [float(v) for v in sys.argv[2:]]
if cmd == "tap":
    press([(0, a[0], a[1])]); time.sleep(0.06); release([0])
elif cmd == "swipe":
    ms = int(a[4]) if len(a) > 4 else 250
    press([(0, a[0], a[1])]); move(1, *a[:4], ms); release([0])
elif cmd == "drag":
    x, y = a[0], a[1]
    press([(0, x, y)]); time.sleep(a[2] / 1000)
    for i in range(3, len(a) - 2, 3):
        move(1, x, y, a[i], a[i + 1], int(a[i + 2])); x, y = a[i], a[i + 1]
        time.sleep(0.5)
    release([0])
elif cmd == "swipe2":
    ms = int(a[4]) if len(a) > 4 else 250
    gap = a[5] if len(a) > 5 else 120
    press([(0, a[0], a[1]), (1, a[0] + gap, a[1])]); time.sleep(0.03)
    move(2, *a[:4], ms, gap); release([0, 1])
time.sleep(0.3)
ui.close()
