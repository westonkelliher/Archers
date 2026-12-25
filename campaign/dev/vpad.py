#!/usr/bin/env python3
"""Virtual GameCube-adapter port (same ids/buttons/axes as wii-u-gc-adapter) for
end-to-end tests of the real SDL joypad path. usage: vpad.py <script>
script = comma list of steps: start, a, right, stop, cup, crel, wait:<s>"""
import sys, time
from evdev import UInput, AbsInfo, ecodes as e

caps = {
    e.EV_KEY: [e.BTN_NORTH, e.BTN_SOUTH, e.BTN_EAST, e.BTN_WEST, e.BTN_START,
               e.BTN_DPAD_UP, e.BTN_DPAD_DOWN, e.BTN_DPAD_LEFT, e.BTN_DPAD_RIGHT,
               e.BTN_TL, e.BTN_TR, e.BTN_TR2],
    e.EV_ABS: [(a, AbsInfo(128, 20, 235, 0, 0, 0)) for a in
               (e.ABS_X, e.ABS_Y, e.ABS_RX, e.ABS_RY, e.ABS_Z, e.ABS_RZ)],
}
ui = UInput(caps, name="Wii U GameCube Adapter Port 1", vendor=0x057e, product=0x0337, version=0, bustype=3)
def ab(a, v): ui.write(e.EV_ABS, a, v); ui.syn()
def tap(b): ui.write(e.EV_KEY, b, 1); ui.syn(); time.sleep(0.1); ui.write(e.EV_KEY, b, 0); ui.syn()
for a in (e.ABS_X, e.ABS_Y, e.ABS_RX, e.ABS_RY): ab(a, 128)
ab(e.ABS_Z, 30); ab(e.ABS_RZ, 30)
for step in sys.argv[1].split(","):
    k, _, arg = step.partition(":")
    if k == "wait": time.sleep(float(arg))
    elif k == "start": tap(e.BTN_START)
    elif k == "a": tap(e.BTN_SOUTH)
    elif k == "right": ab(e.ABS_X, 215)
    elif k == "stop": ab(e.ABS_X, 131)
    elif k == "cup": ab(e.ABS_RY, 45)
    elif k == "crel": ab(e.ABS_RY, 128)
    print("vpad:", step, flush=True)
ui.close()
