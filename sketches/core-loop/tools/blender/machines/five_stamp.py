"""Five stamp (world 2, the crew's mini-boss): an ore stamp mill on wheels. Five iron stamps stand side by side in one tall
frame, a shaft with a cam for each lifts them, and they fall by their own weight. The bull wheel that turns the shaft stands
low and open at the back. The game lifts the stamps and turns the shaft and the wheel. All stamps down is 0.
"""
import math

import kit
from kit import Machine
from world_two import _wheel

PITCH = 1.2
STAMPS = [(i - 2) * PITCH for i in range(5)]
FRONT = 0.95
SIDE = 3.15
TOP = 5.55
SHAFT = (0.18, 3.75)
BULL = (0.6, -1.55, 1.98)
BULL_R = 1.52
# The five cams stand a fifth of a half turn apart, in the order in which real mills let the stamps fall.
ORDER = [0, 3, 1, 4, 2]


def _cam(part, x, turned):
    """Two curved arms on a hub. Each lifts the stamp once in a turn."""
    y, z = SHAFT
    part.disc((x, y, z), (1, 0, 0), 0.22, 0.20, 12, "cast")
    n = 3 if kit.COARSE else 6
    for half in (0.0, math.pi):
        pts = []
        for i in range(n + 1):
            t = i / n
            g = turned + half + t * 1.25
            r = 0.16 + 0.58 * t
            pts.append((x, y + math.cos(g) * r, z + math.sin(g) * r))
        for a, b in zip(pts, pts[1:]):
            part.beam(a, b, 0.15, 0.17, "steel", ch=0.0, up=(1, 0, 0))


def five_stamp():
    m = Machine("five_stamp")
    f = m.part("StampFrame", (0, -0.4, 0.8))
    for s in (-1, 1):
        x = s * SIDE
        # The sill on its wheels, the post, and the long strut that takes the blows.
        f.beam((x, -2.7, 0.72), (x, 1.75, 0.72), 0.34, 0.36, "timber", ch=0.04)
        f.beam((x, FRONT, 0.88), (x, FRONT, TOP), 0.40, 0.44, "timber", ch=0.04, up=(1, 0, 0))
        f.beam((x, -2.35, 0.90), (x, FRONT - 0.18, TOP - 0.55), 0.26, 0.30, "timber", ch=0.03, up=(1, 0, 0))
        f.beam((x, SHAFT[0] - 0.55, 0.90), (x, SHAFT[0] - 0.05, SHAFT[1] - 0.1), 0.24, 0.26, "timber", ch=0.03, up=(1, 0, 0))
        f.box((0.40, 0.62, 0.40), (x, SHAFT[0], SHAFT[1]), mat="cast", ch=0.05)
        f.disc((x + s * 0.22, SHAFT[0], SHAFT[1]), (1, 0, 0), 0.17, 0.08, 14, "brass")
        f.box((0.06, 1.15, 0.80), (x + s * 0.19, -0.95, 1.10), mat="painted", paint="petrol", ch=0.02)
        f.number((x + s * 0.23, -0.95, 1.10), (s, 0, 0), 0.55)
        f.box((0.50, 0.56, 0.20), (x, FRONT, TOP + 0.08), mat="cast", ch=0.04)
        f.grease((x, SHAFT[0], SHAFT[1]), 0.5)
        if not kit.COARSE:
            for z in (1.35, 2.6, 4.75):
                f.nut((x + s * 0.21, FRONT, z), (s, 0, 0), 0.075)
    # Two guides across the front hold the stems, a cap ties the posts, two beams tie the sills.
    for z, d in ((2.55, 0.26), (4.72, 0.26)):
        f.beam((-SIDE, FRONT + 0.24, z), (SIDE, FRONT + 0.24, z), 0.18, d, "timber", ch=0.02)
        f.beam((-SIDE, FRONT - 0.24, z), (SIDE, FRONT - 0.24, z), 0.18, d, "timber", ch=0.02)
        for x in STAMPS:
            f.box((0.40, 0.70, 0.12), (x, FRONT, z + 0.16), mat="painted", paint="petrol", ch=0.015)
    f.beam((-SIDE, FRONT - 0.30, TOP - 0.06), (SIDE, FRONT - 0.30, TOP - 0.06), 0.24, 0.34, "timber", ch=0.03)
    f.beam((-SIDE, -2.45, 0.72), (SIDE, -2.45, 0.72), 0.30, 0.32, "timber", ch=0.03)
    f.beam((-SIDE, -0.35, 0.66), (SIDE, -0.35, 0.66), 0.30, 0.30, "timber", ch=0.03)
    # The box the ore lies in: a back, two ends, and an iron die under each stamp. The front is open.
    f.box((2 * SIDE - 0.3, 0.14, 0.80), (0, FRONT - 0.62, 0.62), mat="cast", ch=0.03)
    f.box((2 * SIDE - 0.4, 1.15, 0.16), (0, FRONT, 0.22), mat="cast", ch=0.03)
    for x in STAMPS:
        f.disc((x, FRONT, 0.34), (0, 0, 1), 0.46, 0.10, 14, "steel")
    # The stand of the bull wheel.
    bx, by, bz = BULL
    for s in (-1, 1):
        x = bx + s * 0.48
        f.beam((x, by - 0.85, 0.80), (x, by, bz + 0.05), 0.18, 0.20, "timber", ch=0.02, up=(1, 0, 0))
        f.beam((x, by + 0.85, 0.80), (x, by, bz + 0.05), 0.18, 0.20, "timber", ch=0.02, up=(1, 0, 0))
        f.box((0.20, 0.34, 0.28), (x, by, bz), mat="cast", ch=0.03)
        f.beam((x, -2.45, 0.74), (x, -0.35, 0.74), 0.18, 0.20, "timber", ch=0.02)
    # The belt from the bull wheel up to the shaft.
    dy, dz = SHAFT[0] - by, SHAFT[1] - bz
    far = math.hypot(dy, dz)
    uy, uz = dy / far, dz / far
    for s in (-1, 1):
        ny, nz = -uz * s, uy * s
        lean = (BULL_R - 0.52) / far
        a = (bx, by + ny * (BULL_R + 0.02) - uy * 0.0 * lean, bz + nz * (BULL_R + 0.02))
        b = (bx, SHAFT[0] + ny * 0.54, SHAFT[1] + nz * 0.54)
        f.beam(a, b, 0.34, 0.035, "canvas", ch=0.0, up=(0, ny, nz))
    for name, x, y in (("WheelFL", -SIDE, 1.35), ("WheelFR", SIDE, 1.35), ("WheelRL", -SIDE, -2.05), ("WheelRR", SIDE, -2.05)):
        side = -1 if x < 0 else 1
        w = m.part(name, (x + side * 0.32, y, 0.56), "StampFrame")
        _wheel(w, x + side * 0.32, y, 0.56, r=0.56, width=0.24, spokes=6)
        m.roll(name, 0.56)
    m.lamp("StampFrame", (-SIDE, FRONT + 0.30, TOP + 0.75), (0, 1, -0.22), 1.7, (-SIDE, FRONT, TOP + 0.18))

    # The shaft with a cam for each stamp, a little behind the stems, and the pulley of the belt.
    c = m.part("Camshaft", (0, SHAFT[0], SHAFT[1]), "StampFrame")
    c.rod((-SIDE, SHAFT[0], SHAFT[1]), (SIDE, SHAFT[0], SHAFT[1]), 0.13, 12, "steel")
    for i, x in enumerate(STAMPS):
        _cam(c, x - 0.24, math.pi * ORDER[i] / 5)
    c.disc((bx, SHAFT[0], SHAFT[1]), (1, 0, 0), 0.52, 0.40, 20, "cast")

    # The bull wheel: big, pale and open to the back.
    w = m.part("BullWheel", BULL, "StampFrame")
    w.spoked(BULL, (1, 0, 0), BULL_R, 0.42, 8, "painted", "cream", hub=0.24, segs=20 if kit.COARSE else 32, rim=0.16)
    w.rod((bx - 0.62, by, bz), (bx + 0.62, by, bz), 0.12, 12, "steel")
    w.disc(BULL, (1, 0, 0), 0.20, 0.64, 14, "brass")

    # A stamp: the long stem, the collar the cam takes hold of, the heavy head and its shoe.
    for i, x in enumerate(STAMPS):
        t = m.part(f"Stamp{i + 1}", (x, FRONT, 0.40), "StampFrame")
        t.rod((x, FRONT, 1.20), (x, FRONT, 5.75), 0.085, 10, "steel")
        t.lathe([(0.0, 0.0), (0.0, 0.40), (0.05, 0.44), (0.42, 0.44), (0.46, 0.38), (1.00, 0.36), (1.10, 0.24), (1.16, 0.12)],
                (x, FRONT, 0.40), (x, FRONT, 1.40), 16, "steel", smooth=40)
        t.lathe([(0.0, 0.435), (0.0, 0.47), (0.10, 0.47), (0.10, 0.435)], (x, FRONT, 0.62), (x, FRONT, 1.62), 16, "painted", "ochre", smooth=30)
        t.disc((x, FRONT, 3.62), (0, 0, 1), 0.27, 0.26, 14, "brass")
        t.disc((x, FRONT, 5.72), (0, 0, 1), 0.15, 0.12, 12, "painted", "cream")
        t.grease((x, FRONT, 3.62), 0.3)

    m.breaks = [["Part_BullWheel", "BullWheel", 3.0], ["Part_Camshaft", "Camshaft", 2.2], ["Part_Stamp1", "Stamp1", 1.2],
                ["Part_Stamp4", "Stamp4", 1.2], ["Part_WheelL", "WheelFL", 0.6], ["Part_WheelR", "WheelRR", 0.6]]
    m.rolling, m.tools = ["Part_BullWheel", "Part_WheelL", "Part_WheelR"], ["Part_Stamp1", "Part_Stamp4"]
    m.socket("Exhaust", (SIDE, FRONT, TOP + 0.2), "StampFrame", (0, 0, 1))

    F = "StampFrame"
    m.pose("rest")
    m.pose("notice", **{F: ((0, 0, 0), (-1, 0, 0))})
    m.pose("gather", **{F: ((0, 0, 0), (1, 0, 0))})
    m.pose("windup", **{F: ((0, -0.05, 0), (1.5, 0, 0))})
    m.pose("strike", **{F: ((0, 0.03, -0.04), (-1, 0, 0))})
    m.pose("spent")
    m.pose("work")
    m.pose("off", **{F: ((0, 0, 0), (0, 1, 0))})
    m.pose("crouch", **{F: ((0, 0, -0.06), (0, 0, 0))})
    m.pose("stumble", **{F: ((0, 0, 0.10), (-3, 4, 2))})
    m.pose("wave", **{F: ((0, 0, 0.02), (0, 1.5, 0))})
    m.pose("brace", **{F: ((0, -0.05, -0.05), (-1, 0, 0))})
    m.pose("hang", **{F: ((0, 0, 0), (0, 6, 0))})
    m.pose("lean", **{F: ((0.05, 0, 0.08), (0, 4, 0))})
    m.pose("hop", **{F: ((0, 0, 0.12), (-2, 0, 0))})
    m.pose("open", **{F: ((0, 0, 0.10), (0, 5, 0))})
    m.pose("dragged", **{F: ((0, 0, 0.06), (3, 0, 0))})
    return m


ALL = {"five_stamp": five_stamp}
