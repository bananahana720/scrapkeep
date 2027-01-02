"""press_key.py <name of the key> [hold]: presses a key on the screen that DISPLAY names, the way xdotool does."""

import ctypes
import sys
import time

x11 = ctypes.CDLL("libX11.so.6")
xtst = ctypes.CDLL("libXtst.so.6")
x11.XOpenDisplay.restype = ctypes.c_void_p
x11.XStringToKeysym.restype = ctypes.c_ulong
x11.XKeysymToKeycode.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
x11.XKeysymToKeycode.restype = ctypes.c_ubyte
x11.XSync.argtypes = [ctypes.c_void_p, ctypes.c_int]
xtst.XTestFakeKeyEvent.argtypes = [ctypes.c_void_p, ctypes.c_uint, ctypes.c_int, ctypes.c_ulong]

display = x11.XOpenDisplay(None)
if not display:
    sys.exit("no screen to press a key on")
code = x11.XKeysymToKeycode(display, x11.XStringToKeysym(sys.argv[1].encode()))
if not code:
    sys.exit(f"this screen has no key {sys.argv[1]}")
for down in [1] if "hold" in sys.argv else [1, 0]:
    xtst.XTestFakeKeyEvent(display, code, down, 0)
    x11.XSync(display, 0)
    time.sleep(0.2)
