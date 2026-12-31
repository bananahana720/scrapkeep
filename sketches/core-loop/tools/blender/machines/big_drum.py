"""Big drum (world 3): the drum of a procession on its cart. It hangs by two pins between two posts and tips like a pan:
skin to the sky on the road, skin to the front when it stands. Two mallets stand behind it. The game tips the drum and
swings the mallets, and it draws the front skin itself, because that one gives way and swings. Skin to the front is 0.
"""
import math

import kit
from kit import Machine
from world_two import _wheel

AXLE = 1.74
SIDE = 1.62
R = 1.24
HALF = 0.74
# Behind the skin that the game draws, deeper than it is ever pushed in.
INNER = 0.40


def big_drum():
    m = Machine("big_drum")
    f = m.part("DrumFrame", (0, 0, 0.5))
    for s in (-1, 1):
        x = s * SIDE
        f.beam((x, -1.55, 0.58), (x, 1.25, 0.58), 0.22, 0.24, "timber", ch=0.03)
        # One thick post, propped from behind and before.
        f.beam((x, 0, 0.62), (x, 0, AXLE + 0.10), 0.24, 0.34, "timber", ch=0.03, up=(1, 0, 0))
        f.beam((x, -1.10, 0.66), (x, -0.10, AXLE - 0.30), 0.15, 0.18, "timber", ch=0.02, up=(1, 0, 0))
        f.beam((x, 0.90, 0.66), (x, 0.10, AXLE - 0.42), 0.15, 0.18, "timber", ch=0.02, up=(1, 0, 0))
        f.box((0.32, 0.46, 0.20), (x, 0, AXLE + 0.14), mat="cast", ch=0.04)
        f.disc((x + s * 0.17, 0, AXLE), (1, 0, 0), 0.12, 0.06, 14, "brass")
        f.box((0.05, 0.62, 0.40), (x + s * 0.13, 0.42, 0.72), mat="painted", paint="petrol", ch=0.015)
        f.number((x + s * 0.16, 0.42, 0.72), (s, 0, 0), 0.30)
        f.grease((x, 0, AXLE), 0.35)
        if not kit.COARSE:
            for y in (-1.10, 0.90):
                f.nut((x + s * 0.12, y, 0.62), (s, 0, 0), 0.05)
    # The front one lies low and close, so that a ball reaches the skin before it reaches the wood.
    for y, z, h in ((-1.42, 0.52, 0.16), (0.84, 0.28, 0.12)):
        f.beam((-SIDE, y, z), (SIDE, y, z), 0.26, h, "timber", ch=0.02)
    for s in (-1, 1):
        f.box((0.18, 0.24, 0.30), (s * SIDE, 0.84, 0.40), mat="cast", ch=0.02)
    for name, x, y in (("WheelFL", -SIDE, 1.05), ("WheelFR", SIDE, 1.05), ("WheelRL", -SIDE, -1.25), ("WheelRR", SIDE, -1.25)):
        side = -1 if x < 0 else 1
        w = m.part(name, (x + side * 0.22, y, 0.36), "DrumFrame")
        _wheel(w, x + side * 0.22, y, 0.36, r=0.36, width=0.15, spokes=6)
        m.roll(name, 0.36)
    m.lamp("DrumFrame", (-SIDE - 0.02, 0.16, AXLE + 0.62), (0, 1, -0.05), 0.95, (-SIDE, 0.02, AXLE + 0.20))

    # The barrel, fattest in the middle, its skins nailed down behind a hoop at each end.
    d = m.part("Drum", (0, 0, AXLE), "DrumFrame")
    a, b = (0, -HALF, AXLE), (0, HALF, AXLE)
    long = 2 * HALF
    d.lathe([(0.0, R - 0.02), (0.16, R + 0.06), (0.45, R + 0.13), (long / 2, R + 0.15), (long - 0.45, R + 0.13), (long - 0.16, R + 0.06), (long, R - 0.02)],
            a, b, 32, "painted", "cobalt", smooth=50)
    d.lathe([(0.0, 0.0), (0.0, R - 0.06), (0.03, R + 0.005), (0.15, R + 0.075), (0.16, R + 0.05)], a, b, 32, "canvas", smooth=50)
    d.lathe([(long, R - 0.05), (long - INNER, R - 0.08), (long - INNER, 0.0)], a, b, 28, "canvas", smooth=30)
    d.lathe([(long - 0.16, R + 0.05), (long - 0.15, R + 0.075), (long - 0.03, R + 0.02), (long, R - 0.05)], a, b, 32, "canvas", smooth=50)
    for at in (0.19, long - 0.25):
        d.lathe([(at, R + 0.05), (at, R + 0.12), (at + 0.06, R + 0.125), (at + 0.06, R + 0.05)], a, b, 32, "cast", smooth=20)
    if not kit.COARSE:
        for y in (-HALF + 0.09, HALF - 0.09):
            for i in range(28):
                g = math.tau * i / 28
                n = (math.cos(g), 0, math.sin(g))
                d.rivets([((R + 0.045) * n[0], y, AXLE + (R + 0.045) * n[2])], n, 0.035, "brass", 0, 6)
    # The pins it tips on, and a handle that shows from the side how far it has tipped.
    for s in (-1, 1):
        d.rod((s * (R + 0.08), 0, AXLE), (s * (SIDE + 0.02), 0, AXLE), 0.09, 10, "steel")
        d.disc((s * (R + 0.16), 0, AXLE), (1, 0, 0), 0.24, 0.05, 18, "cast")
    d.tube([(SIDE + 0.26, 0, AXLE), (SIDE + 0.26, 0, AXLE + 0.42), (SIDE + 0.40, 0, AXLE + 0.42)], 0.04, 6, "steel")
    d.rod((SIDE, 0, AXLE), (SIDE + 0.28, 0, AXLE), 0.05, 8, "steel")

    # Two mallets on long sticks. They stand behind the drum and fall forward on its back skin.
    for name, s in (("MalletL", -1), ("MalletR", 1)):
        x = s * 0.52
        t = m.part(name, (x, -1.42, 0.66), "DrumFrame")
        t.box((0.20, 0.22, 0.20), (x, -1.42, 0.66), mat="cast", ch=0.03)
        t.rod((x, -1.42, 0.70), (x, -1.42, 1.66), 0.05, 8, "timber", r2=0.038)
        t.lathe([(-0.02, 0.0), (0.0, 0.10), (0.06, 0.17), (0.17, 0.20), (0.28, 0.17), (0.34, 0.10), (0.36, 0.0)], (x, -1.60, 1.74), (x, 0, 1.74), 14, "rope", smooth=60)

    m.breaks = [["Part_Drum", "Drum", 2.4], ["Part_MalletL", "MalletL", 0.3], ["Part_WheelL", "WheelFL", 0.3], ["Part_WheelR", "WheelRR", 0.3]]
    m.rolling, m.tools = ["Part_Drum", "Part_WheelL", "Part_WheelR"], ["Part_Drum", "Part_MalletL"]

    F = "DrumFrame"
    m.pose("rest")
    m.pose("notice", **{F: ((0, 0, 0), (-2, 0, 0))})
    m.pose("gather", **{F: ((0, 0, 0), (2, 0, 0))})
    m.pose("windup", **{F: ((0, -0.04, 0), (2.5, 0, 0))})
    m.pose("strike", **{F: ((0, 0.05, -0.02), (-2.5, 0, 0))})
    m.pose("spent")
    m.pose("work")
    m.pose("off", **{F: ((0, 0, 0), (0, 2, 0))})
    m.pose("crouch", **{F: ((0, 0, -0.06), (0, 0, 0))})
    m.pose("stumble", **{F: ((0, 0, 0.08), (-5, 6, 4))})
    m.pose("wave", **{F: ((0, 0, 0.03), (0, 3, 0))})
    m.pose("brace", **{F: ((0, -0.05, -0.05), (-2, 0, 0))})
    m.pose("hang", **{F: ((0, 0, 0), (0, 12, 0))})
    m.pose("lean", **{F: ((0.08, 0, 0.10), (0, 8, 0))})
    m.pose("hop", **{F: ((0, 0, 0.16), (-3, 0, 0))})
    m.pose("open", **{F: ((0, 0, 0.12), (0, 10, 0))})
    m.pose("dragged", **{F: ((0, 0, 0.06), (6, 0, 0))})
    return m


ALL = {"big_drum": big_drum}
