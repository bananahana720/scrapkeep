"""Toller (world 3): a tower bell that left its tower. It hangs in a timber frame on four castors, beside the big rope
wheel that swings it, and rings full circle: mouth down, up to one side, higher to the other, then mouth up on its stay.
The game swings the bell itself, as a pendulum, about the axle. Mouth down is 0.
"""
import math

from mathutils import Matrix, Vector

import kit
from kit import Machine, mat4
from world_two import _wheel

AXLE = 2.42
SIDE = 1.34


def toller():
    m = Machine("toller")
    f = m.part("TollerFrame", (0, 0, 0.5))
    for s in (-1, 1):
        x = s * SIDE
        # Two leaning legs and a sill on each side. Between them the way is open, front to back.
        f.beam((x, -1.30, 0.62), (x, 1.30, 0.62), 0.24, 0.26, "timber", ch=0.03)
        for y in (-1, 1):
            f.beam((x, y * 1.12, 0.66), (x, y * 0.16, AXLE - 0.06), 0.20, 0.24, "timber", ch=0.025, up=(1, 0, 0))
            f.box((0.30, 0.34, 0.24), (x, y * 1.20, 0.62), mat="cast", ch=0.03)
            f.beam((x + s * 0.11, y * 0.86, 1.02), (x + s * 0.11, y * 0.72, 1.32), 0.05, 0.30, "cast", ch=0.01, up=(1, 0, 0))
        f.beam((x, -0.66, 1.42), (x, 0.66, 1.42), 0.14, 0.18, "timber", ch=0.02)
        # The bearing block, and the plate with the number.
        f.box((0.34, 0.52, 0.30), (x, 0, AXLE), mat="cast", ch=0.04)
        f.disc((x + s * 0.18, 0, AXLE), (1, 0, 0), 0.13, 0.07, 14, "brass")
        f.plate([(-0.42, 0.74), (0.42, 0.74), (0.32, 1.30), (-0.32, 1.30)], 0.06,
                Matrix(((0, 0, 1, x + s * 0.09), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1))), "painted", "petrol", 0.015)
        f.number((x + s * 0.125, 0, 1.02), (s, 0, 0), 0.40)
        f.grease((x, 0, AXLE), 0.35)
        if not kit.COARSE:
            for y in (-1, 1):
                f.nut((x + s * 0.07, y * 0.40, 1.42), (s, 0, 0), 0.05)
                f.nut((x + s * 0.13, y * 0.95, 0.62), (s, 0, 0), 0.05)
    # Low ties under the bell stay under the ball's middle, flat on the ground side.
    for y in (-1.20, 1.20):
        f.box((SIDE * 2, 0.30, 0.10), (0, y, 0.30), mat="painted", paint="slate", ch=0.02)
        for s in (-1, 1):
            f.box((0.16, 0.24, 0.30), (s * (SIDE - 0.12), y, 0.44), mat="cast", ch=0.02)
    for name, x, y in (("WheelFL", -SIDE, 1.20), ("WheelFR", SIDE, 1.20), ("WheelRL", -SIDE, -1.20), ("WheelRR", SIDE, -1.20)):
        side = -1 if x < 0 else 1
        w = m.part(name, (x + side * 0.22, y, 0.30), "TollerFrame")
        _wheel(w, x + side * 0.22, y, 0.30, r=0.30, width=0.16, spokes=4)
        m.roll(name, 0.30)
    m.lamp("TollerFrame", (-SIDE - 0.04, 0.86, 2.36), (0, 1, -0.05), 0.95, (-SIDE - 0.02, 0.42, 1.74))

    # The bell, hung mouth down from its headstock.
    b = m.part("Bell", (0, 0, AXLE), "TollerFrame")
    b.beam((-SIDE + 0.20, 0, AXLE + 0.06), (SIDE - 0.20, 0, AXLE + 0.06), 0.34, 0.40, "timber", ch=0.04)
    b.rod((-SIDE, 0, AXLE), (SIDE, 0, AXLE), 0.08, 10, "steel")
    for x in (-0.42, 0.42):
        b.box((0.09, 0.42, 0.50), (x, 0, AXLE + 0.02), mat="cast", ch=0.015)
    top = AXLE - 0.16
    outer = [(0.0, 0.0), (0.0, 0.34), (0.05, 0.46), (0.16, 0.53), (0.36, 0.57), (0.62, 0.62), (0.86, 0.71), (1.06, 0.84), (1.20, 1.00), (1.27, 1.04)]
    inner = [(1.27, 0.92), (1.10, 0.80), (0.86, 0.64), (0.55, 0.54), (0.18, 0.46), (0.10, 0.0)]
    b.lathe(outer, (0, 0, top), (0, 0, top - 1), 28, "brass", smooth=40)
    b.lathe([(1.27, 1.04), (1.30, 0.99), (1.27, 0.92)], (0, 0, top), (0, 0, top - 1), 28, "steel", smooth=60)
    b.lathe(inner, (0, 0, top), (0, 0, top - 1), 24, "cast", smooth=50)
    for at, r in ((0.30, 0.575), (0.98, 0.80), (1.10, 0.895)):
        b.lathe([(at, r - 0.02), (at + 0.015, r + 0.03), (at + 0.045, r + 0.03), (at + 0.06, r)], (0, 0, top), (0, 0, top - 1), 24, "brass")
    # The rope wheel on one side: the bell never looks the same from left and right.
    b.spoked((0.98, 0, AXLE), (1, 0, 0), 1.12, 0.12, 8, "timber", hub=0.13, segs=28, rim=0.08)
    b.disc((0.98, 0, AXLE), (1, 0, 0), 1.15, 0.04, 28, "rope", bore=1.10)
    # The stay stands on the headstock, opposite the mouth. It carries the bell when the bell is up.
    t = m.part("Stay", (-0.72, 0, AXLE + 0.24), "Bell")
    t.beam((-0.72, 0, AXLE + 0.18), (-0.72, 0, AXLE + 0.98), 0.13, 0.15, "timber", ch=0.02)
    t.box((0.18, 0.20, 0.10), (-0.72, 0, AXLE + 0.92), mat="painted", paint="cream", ch=0.015)
    # The clapper: a rod with a heavy ball that shows under the lip.
    c = m.part("Clapper", (0, 0, top - 0.14), "Bell")
    c.rod((0, 0, top - 0.10), (0, 0, top - 1.12), 0.055, 8, "steel")
    c.lathe([(0, 0), (0.05, 0.13), (0.17, 0.19), (0.29, 0.13), (0.36, 0.06), (0.48, 0.05), (0.50, 0)], (0, 0, top - 0.98), (0, 0, top - 2), 14, "cast", smooth=60)

    m.breaks = [
        ["Part_Bell", "Bell", 2.6],
        ["Part_Stay", "Stay", 0.3],
        ["Part_WheelL", "WheelFL", 0.3],
        ["Part_WheelR", "WheelRR", 0.3],
    ]
    m.rolling, m.tools = ["Part_Bell", "Part_WheelL", "Part_WheelR"], ["Part_Bell"]

    # The bell's own turn comes from the game. These are what the frame does about it, never more than a few degrees.
    m.pose("rest")
    m.pose("notice", TollerFrame=((0, 0, 0), (-2, 0, 0)))
    m.pose("gather", TollerFrame=((0, 0, 0), (1.5, 0, 0)))
    m.pose("windup", TollerFrame=((0, 0, 0.0), (2, 0, 0)))
    m.pose("strike", TollerFrame=((0, 0, -0.03), (-2, 0, 0)))
    m.pose("spent", TollerFrame=((0, 0, 0), (-1, 0, 0)))
    m.pose("work")
    m.pose("off", TollerFrame=((0, 0, 0), (0, 2, 0)))
    m.pose("crouch", TollerFrame=((0, 0, -0.06), (0, 0, 0)))
    m.pose("stumble", TollerFrame=((0, 0, 0.08), (-5, 6, 4)))
    m.pose("wave", TollerFrame=((0, 0, 0.03), (0, 3, 0)))
    m.pose("brace", TollerFrame=((0, -0.05, -0.05), (-2, 0, 0)))
    m.pose("hang", TollerFrame=((0, 0, 0), (0, 12, 0)))
    m.pose("lean", TollerFrame=((0.08, 0, 0.10), (0, 8, 0)))
    m.pose("hop", TollerFrame=((0, 0, 0.16), (-3, 0, 0)))
    m.pose("open", TollerFrame=((0, 0, 0.12), (0, 10, 0)))
    m.pose("dragged", TollerFrame=((0, 0, 0.06), (6, 0, 0)))
    # For the picture tools: the bell at the key angles of its swing.
    return m


ALL = {"toller": toller}
