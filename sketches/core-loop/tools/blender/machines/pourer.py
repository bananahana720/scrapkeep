"""Pourer (world 4): a ladle car. A thick cast pot hangs on two trunnions between the towers of a six wheeled car, with
a toothed quadrant each side. It rolls up, the winch at its back tips the pot over its front lip, and what is in it runs
out along the ground. The melt itself is the game's: the pot is only iron.
"""
import math

from mathutils import Matrix, Vector

import kit
from kit import Machine, mat4
from world_two import _wheel

PIN = (0, 0.12, 1.62)
WIDE = 1.16


def pourer():
    m = Machine("pourer")
    b = m.part("PourerCar", (0, -0.2, 0.6))
    for s in (-1, 1):
        # Deep side beams, longer at the back where the winch stands.
        b.plate([(-1.75, 0.46), (1.40, 0.42), (1.50, 0.50), (1.50, 0.66), (0.70, 0.92), (-1.75, 0.92)], 0.20,
                Matrix(((0, 0, 1, s * WIDE), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1))), "painted", "slate", 0.03)
        # The tower that carries the pin.
        b.plate([(-0.62, 0.88), (0.80, 0.88), (0.40, 1.68), (0.24, 1.86), (0.0, 1.86), (-0.16, 1.68)], 0.18,
                Matrix(((0, 0, 1, s * WIDE), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1))), "painted", "petrol", 0.03)
        b.disc((s * (WIDE + 0.13), PIN[1], PIN[2]), (1, 0, 0), 0.20, 0.10, 18, "cast")
        b.number((s * (WIDE + 0.105), 0.10, 1.14), (s, 0, 0), 0.36)
        b.grease((s * WIDE, PIN[1], PIN[2]), 0.4)
        if not kit.COARSE:
            for y in (-1.5, -1.1, 0.95):
                b.nut((s * (WIDE + 0.10), y, 0.72), (s, 0, 0), 0.05)
            b.rivets([(s * (WIDE + 0.095), y, 0.98) for y in (-0.45, 0.62)], (s, 0, 0), 0.026, "steel")
    b.box((2 * WIDE, 0.24, 0.26), (0, -1.66, 0.68), mat="cast", ch=0.03)
    b.box((2 * WIDE, 0.16, 0.14), (0, 1.40, 0.50), mat="cast", ch=0.03)
    # The winch and its ballast sit behind the pot: the raised side, and the side to hit.
    b.box((1.55, 0.62, 0.50), (0, -1.36, 1.08), mat="painted", paint="ochre", ch=0.05)
    b.disc((0, -1.10, 1.40), (1, 0, 0), 0.24, 1.0, 18, "rope")
    for s in (-1, 1):
        b.disc((s * 0.55, -1.10, 1.40), (1, 0, 0), 0.32, 0.07, 18, "cast")
        b.box((0.10, 0.34, 0.36), (s * 0.66, -1.12, 1.36), mat="cast", ch=0.02)
    b.rod((-0.45, -1.52, 1.30), (-0.45, -1.52, 1.86), 0.10, 10, "rust")
    b.lathe([(0, 0.10), (0, 0.15), (0.10, 0.15), (0.10, 0.10)], (-0.45, -1.52, 1.78), (-0.45, -1.52, 2.8), 10, "cast")
    for name, x, y in (("WheelFL", -1, 0.98), ("WheelFR", 1, 0.98), ("WheelML", -1, -0.28), ("WheelMR", 1, -0.28), ("WheelRL", -1, -1.42), ("WheelRR", 1, -1.42)):
        w = m.part(name, (x * (WIDE + 0.24), y, 0.38), "PourerCar")
        _wheel(w, x * (WIDE + 0.24), y, 0.38, r=0.38, width=0.18, spokes=5)
        m.roll(name, 0.38)
    for y in (0.98, -0.28, -1.42):
        b.rod((-WIDE - 0.20, y, 0.40), (WIDE + 0.20, y, 0.40), 0.07, 8, "steel")
    m.lamp("PourerCar", (WIDE + 0.02, 0.62, 2.06), (0, 1, -0.05), 1.0, (WIDE, 0.10, 1.84))

    # The pot. Its pin sits a little over its middle, so it hangs mouth up by itself.
    p = m.part("Pot", PIN, "PourerCar")
    x, y, z = PIN
    low = z - 0.86
    p.lathe([(0.0, 0.0), (0.0, 0.42), (0.06, 0.58), (0.22, 0.72), (0.60, 0.84), (1.16, 0.93), (1.30, 0.95)], (0, y, low), (0, y, low + 1), 26, "cast", smooth=45)
    p.lathe([(1.30, 0.95), (1.32, 1.02), (1.42, 1.02), (1.44, 0.95), (1.42, 0.84), (1.34, 0.80)], (0, y, low), (0, y, low + 1), 26, "rust", smooth=30)
    p.lathe([(1.34, 0.80), (1.10, 0.78), (0.62, 0.70), (0.44, 0.0)], (0, y, low), (0, y, low + 1), 22, "stone", smooth=50)
    for at, r in ((0.46, 0.81), (0.98, 0.905)):
        p.lathe([(at, r - 0.03), (at + 0.02, r + 0.05), (at + 0.10, r + 0.06), (at + 0.12, r)], (0, y, low), (0, y, low + 1), 24, "cast")
    # The spout at its front, a trough that widens the lip.
    lip = low + 1.36
    p.plate([(-0.42, 0.78), (0.42, 0.78), (0.34, 1.42), (-0.34, 1.42)], 0.10, mat4((0, y, lip - 0.10), (4, 0, 0)), "rust", ch=0.02)
    for s in (-1, 1):
        p.beam((s * 0.44, y + 0.80, lip + 0.02), (s * 0.36, y + 1.40, lip + 0.06), 0.09, 0.22, "cast", ch=0.02)
        p.disc((s * 0.98, y, z), (1, 0, 0), 0.26, 0.10, 18, "cast")
        p.rod((s * 0.9, y, z), (s * (WIDE + 0.06), y, z), 0.13, 12, "steel")
    if not kit.COARSE:
        for i in range(8):
            a = i * math.tau / 8 + 0.4
            p.nut((0.885 * math.sin(a), y + 0.885 * math.cos(a), low + 0.86), (math.sin(a), math.cos(a), 0), 0.05)
    # The bail over the pot, with the hook the winch pulls.
    p.tube([(-0.98, y, z + 0.02), (-0.98, y - 0.30, z + 0.62), (-0.60, y - 0.52, z + 0.98), (0.60, y - 0.52, z + 0.98), (0.98, y - 0.30, z + 0.62), (0.98, y, z + 0.02)], 0.075, 8, "steel", steps=2)
    p.box((0.34, 0.16, 0.22), (0, y - 0.54, z + 0.98), mat="painted", paint="cream", ch=0.03)
    m.socket("muzzle", (0, y + 1.42, lip + 0.02), "Pot", (0, 1, 0))

    m.breaks = [
        ["Part_Pot", "Pot", 3.0],
        ["Part_WheelL", "WheelFL", 0.4],
        ["Part_WheelR", "WheelRR", 0.4],
        ["Part_WheelM", "WheelMR", 0.4],
    ]
    m.rolling, m.tools = ["Part_Pot", "Part_WheelL", "Part_WheelR", "Part_WheelM"], ["Part_Pot"]

    m.pose("rest")
    m.pose("notice", PourerCar=((0, 0, 0), (1.5, 0, 0)), Pot=((0, 0, 0), (6, 0, 0)))
    m.pose("gather", PourerCar=((0, 0, 0), (2, 0, 0)), Pot=((0, 0, 0), (9, 0, 0)))
    m.pose("windup", PourerCar=((0, 0, 0), (-1.5, 0, 0)), Pot=((0, 0, 0), (-46, 0, 0)))
    m.pose("strike", PourerCar=((0, 0, 0), (-3, 0, 0)), Pot=((0, 0, 0), (-78, 0, 0)))
    m.pose("spent", PourerCar=((0, 0, 0), (-1, 0, 0)), Pot=((0, 0, 0), (-84, 0, 0)))
    m.pose("work", Pot=((0, 0, 0), (-8, 0, 0)))
    m.pose("off", PourerCar=((0, 0, 0), (0, 2, 0)), Pot=((0, 0, 0), (-20, 0, 0)))
    m.pose("crouch", PourerCar=((0, 0, -0.05), (0, 0, 0)), Pot=((0, 0, 0), (4, 0, 0)))
    m.pose("stumble", PourerCar=((0, 0, 0.08), (-5, 6, 4)), Pot=((0, 0, 0), (-24, 0, 0)))
    m.pose("wave", PourerCar=((0, 0, 0.03), (0, 3, 0)), Pot=((0, 0, 0), (-12, 0, 0)))
    m.pose("brace", PourerCar=((0, -0.05, -0.04), (-2, 0, 0)), Pot=((0, 0, 0), (10, 0, 0)))
    m.pose("hang", PourerCar=((0, 0, 0), (0, 12, 0)), Pot=((0, 0, 0), (-35, 0, 0)))
    m.pose("lean", PourerCar=((0.08, 0, 0.10), (0, 8, 0)), Pot=((0, 0, 0), (-6, 0, 0)))
    m.pose("hop", PourerCar=((0, 0, 0.14), (-3, 0, 0)), Pot=((0, 0, 0), (8, 0, 0)))
    m.pose("open", PourerCar=((0, 0, 0.12), (0, 10, 0)), Pot=((0, 0, 0), (-30, 0, 0)))
    m.pose("dragged", PourerCar=((0, 0, 0.06), (6, 0, 0)), Pot=((0, 0, 0), (-14, 0, 0)))
    return m


ALL = {"pourer": pourer}
