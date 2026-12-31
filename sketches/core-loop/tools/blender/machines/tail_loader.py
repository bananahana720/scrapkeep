"""Tail loader (world 2): the low belt loader of a mine. Two crab claws rake rock onto a pan at its nose, a chain belt
carries it up a long tail, and the tail throws it off behind. It fights with its back to the ball, so +Y, the way every
machine faces, is its tail here, and its nose is at -Y.
"""
import math

from mathutils import Matrix, Vector

import kit
from kit import Machine, mat4
from world_two import _wheel

SLOPE = 14.0
LONG = 3.05
FOOT = (0, -0.30, 0.98)
HUNG = mat4(FOOT, (SLOPE, 0, 0))


def _along(metres):
    """A way up the belt, as the move of a part that hangs on the tail."""
    g = math.radians(SLOPE)
    return (0, metres * math.cos(g), metres * math.sin(g))


def _claw(part, side, pivot):
    """One curved finger that rakes the pan, on a big crank disc."""
    x, y, z = pivot
    part.disc((x, y, z + 0.02), (0, 0, 1), 0.30, 0.10, 18, "cast")
    part.disc((x, y, z + 0.10), (0, 0, 1), 0.13, 0.10, 12, "steel")
    spine = [(0.0, 0.05), (0.34, -0.10), (0.60, -0.42), (0.66, -0.85), (0.50, -1.24), (0.20, -1.46), (-0.10, -1.50)]
    wide = (0.17, 0.17, 0.16, 0.14, 0.12, 0.09, 0.055)
    outer, inner = [], []
    for i, (px, py) in enumerate(spine):
        a, c = Vector(spine[max(0, i - 1)]), Vector(spine[min(len(spine) - 1, i + 1)])
        way = (c - a).normalized()
        outer.append((px - way.y * wide[i], py + way.x * wide[i]))
        inner.append((px + way.y * wide[i], py - way.x * wide[i]))
    ring = [(side * px, py) for px, py in outer + inner[::-1]]
    # The finger leans down to the pan.
    part.plate(ring, 0.15, mat4((x, y, z + 0.13), (19, 0, 0)), "steel", ch=0.025, edge=0.035)
    if not kit.COARSE:
        part.beam((x + side * 0.30, y - 0.18, z + 0.16), (x + side * 0.55, y - 0.50, z + 0.06), 0.09, 0.12, "cast")
    if not kit.COARSE:
        part.nut((x, y, z + 0.17), (0, 0, 1), 0.07, 0.05)


def tail_loader():
    m = Machine("tail_loader")
    b = m.part("LoaderBody", (0, -0.2, 0.55))
    # A low hull, open in the middle for the belt.
    for s in (-1, 1):
        b.plate([(-1.35, 0.34), (0.95, 0.34), (1.12, 0.52), (1.12, 0.86), (0.72, 1.08), (-0.85, 1.08), (-1.35, 0.72)], 0.42,
                Matrix(((0, 0, 1, s * 0.66), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1))), "painted", "petrol", 0.04)
        b.box((0.05, 0.92, 0.36), (s * 0.885, -0.24, 0.80), mat="painted", paint="petrol", ch=0.012)
        b.number((s * 0.915, -0.24, 0.80), (s, 0, 0), 0.30)
        if not kit.COARSE:
            b.rivets([(s * 0.878, y, 1.0) for y in (-0.8, -0.55, 0.32, 0.58)], (s, 0, 0), 0.026, "steel")
    b.box((0.98, 2.1, 0.20), (0, -0.12, 0.44), mat="cast", ch=0.02)
    b.box((1.72, 0.18, 0.30), (0, 1.12, 0.60), mat="cast", ch=0.03)
    # The motor on one side and the oil tank on the other, so the two sides never look alike.
    b.lathe([(0, 0), (0, 0.25), (0.08, 0.30), (0.78, 0.30), (0.86, 0.25), (0.86, 0)], (-0.68, -0.72, 1.30), (-0.68, 0.3, 1.30), 18, "cast")
    for i in range(0 if kit.COARSE else 6):
        b.disc((-0.68, -0.58 + i * 0.11, 1.30), (0, 1, 0), 0.335, 0.03, 18, "cast", bore=0.26, ch=0.006)
    b.box((0.44, 0.82, 0.42), (0.68, -0.30, 1.28), mat="painted", paint="slate", ch=0.05)
    b.disc((0.68, -0.30, 1.52), (0, 0, 1), 0.10, 0.08, 12, "brass")
    b.lathe([(0, 0.075), (0.46, 0.075), (0.46, 0.11), (0.56, 0.11), (0.56, 0.06)], (0.68, 0.0, 1.46), None, 10, "rust")
    m.socket("Exhaust", (0.68, 0.0, 2.04), "LoaderBody", (0, 0, 1))
    for s, y in ((-1, 0.10), (-1, 0.22)):
        b.tube([(-0.62, 0.02, 1.42), (-0.50, 0.30 + y * 0.4, 1.62), (-0.36, 0.62 + y, 1.40), (-0.42, 0.40, 1.06)], 0.045, 7, "rubber", steps=4)
    # The fork that carries the tail.
    for s in (-1, 1):
        b.plate([(-0.24, 0.0), (0.24, 0.0), (0.12, 0.44), (-0.12, 0.44)], 0.09,
                Matrix(((0, 0, 1, s * 0.52), (1, 0, 0, FOOT[1]), (0, 1, 0, 0.72), (0, 0, 0, 1))), "cast", ch=0.015, edge=0.03)
        b.disc((s * 0.52, FOOT[1], FOOT[2]), (1, 0, 0), 0.15, 0.13, 16, "steel")
    b.grease((0, FOOT[1], FOOT[2]), 0.5)
    for name, x, y in (("WheelFL", -0.98, 0.62), ("WheelFR", 0.98, 0.62), ("WheelRL", -0.98, -0.80), ("WheelRR", 0.98, -0.80)):
        w = m.part(name, (x, y, 0.36), "LoaderBody")
        _wheel(w, x, y, 0.36, r=0.36, width=0.20, spokes=5)
        m.roll(name, 0.36)
    for y in (0.62, -0.80):
        b.rod((-0.96, y, 0.36), (0.96, y, 0.36), 0.06, 8, "cast")
    m.lamp("LoaderBody", (0.62, 0.86, 1.72), (0, 1, -0.05), 0.95, (0.62, 0.66, 1.08))

    # The pan: a wide steel tongue on the ground, with raised cheeks. Scoured bright by rock.
    p = m.part("Pan", (0, -1.22, 0.62), "LoaderBody")
    tongue = Matrix(((1, 0, 0, 0), (0, 0.919, -0.394, -1.72), (0, 0.394, 0.919, 0.34), (0, 0, 0, 1)))
    p.plate([(-1.18, -0.80), (1.18, -0.80), (0.98, 0.62), (-0.98, 0.62)], 0.09, tongue, "steel", ch=0.02)
    p.beam((-1.22, -2.46, 0.075), (1.22, -2.46, 0.075), 0.15, 0.09, "steel")
    for s in (-1, 1):
        p.plate([(-2.36, 0.06), (-1.18, 0.40), (-1.16, 0.98), (-1.52, 0.90), (-2.30, 0.36)], 0.07,
                Matrix(((0, 0, 1, s * 1.08), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1))), "painted", "ochre", 0.015)
    p.rod((-1.0, -1.20, 0.62), (1.0, -1.20, 0.62), 0.07, 10, "cast")
    for s, name in ((-1, "ClawL"), (1, "ClawR")):
        c = m.part(name, (s * 0.70, -1.12, 1.02), "LoaderBody")
        _claw(c, s, (s * 0.70, -1.12, 1.02))

    # The tail: a trough with a chain belt in it.
    t = m.part("Tail", FOOT, "LoaderBody")
    with t.on(HUNG):
        for s in (-1, 1):
            t.plate([(-0.30, -0.14), (LONG, -0.14), (LONG, 0.20), (2.2, 0.32), (0.5, 0.32), (-0.30, 0.10)], 0.07,
                    Matrix(((0, 0, 1, s * 0.44), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1))), "painted", "slate", 0.015,
                    holes=[] if kit.COARSE else [kit.circle(0.07, 10, (y, 0.06)) for y in (0.8, 1.35, 1.9, 2.45)])
            t.beam((s * 0.44, 0.45, 0.335), (s * 0.44, 2.3, 0.335), 0.10, 0.05, "painted", "cream", ch=0.01)
        t.box((0.82, LONG + 0.2, 0.05), (0, LONG / 2 - 0.05, -0.02), mat="cast", ch=0.01)
        for i in range(5 if kit.COARSE else 11):
            t.beam((-0.38, 0.05 + i * (0.6 if kit.COARSE else 0.275), 0.03), (0.38, 0.05 + i * (0.6 if kit.COARSE else 0.275), 0.03), 0.07, 0.06, "steel", ch=0.01)
        for y in (-0.22, LONG - 0.02):
            t.rod((-0.52, y, 0.0), (0.52, y, 0.0), 0.12, 12, "cast")
        for y in (0.9, 1.7, 2.5):
            t.beam((-0.46, y, -0.17), (0.46, y, -0.17), 0.10, 0.07, "cast", ch=0.0)
        # The strut that lifts it.
        t.rod((0, 0.35, -0.10), (0, 1.35, -0.22), 0.07, 10, "steel")
    # The spout at its end curls like a sting.
    end = HUNG @ Vector((0, LONG, 0.02))
    q = m.part("Spout", end, "Tail")
    with q.on(HUNG @ Matrix.Translation((0, LONG, 0.02)) @ mat4(rot=(16, 0, 0))):
        for s in (-1, 1):
            q.plate([(-0.12, -0.20), (0.30, -0.24), (0.92, 0.02), (0.98, 0.22), (0.30, 0.30), (-0.12, 0.22)], 0.07,
                    Matrix(((0, 0, 1, s * 0.52), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1))), "painted", "cream", 0.015)
        q.beam((0, -0.05, -0.18), (0, 0.34, -0.20), 0.98, 0.05, "steel")
        q.beam((0, 0.32, -0.20), (0, 0.95, 0.05), 0.98, 0.05, "steel")
        q.beam((-0.55, 0.95, 0.07), (0.55, 0.95, 0.07), 0.11, 0.11, "cast")
    # What it throws, on its way up the belt.
    k = m.part("Lump", HUNG @ Vector((0, 0.30, 0.20)), "Tail")
    with k.on(HUNG):
        for i, (x, y, z, r) in enumerate(((-0.17, 0.22, 0.20, 0.25), (0.18, 0.30, 0.20, 0.23), (0.0, 0.46, 0.24, 0.27), (0.02, 0.16, 0.42, 0.20))):
            k.stone((x, y, z), r, 40 + i)
    m.look.append(["load", "Lump", 0.3])
    m.load = "Lump"
    m.socket("Muzzle", HUNG @ Vector((0, LONG + 0.9, 0.35)), "Spout", (0, 1, 0.3))

    m.breaks = [
        ["Part_Tail", "Tail", 1.6],
        ["Part_Pan", "Pan", 1.0],
        ["Part_ClawL", "ClawL", 0.35],
        ["Part_ClawR", "ClawR", 0.35],
        ["Part_WheelL", "WheelFL", 0.35],
        ["Part_WheelR", "WheelRR", 0.35],
    ]
    m.rolling, m.tools = ["Part_WheelL", "Part_WheelR"], ["Part_Tail"]

    def claws(turn):
        return {"ClawL": ((0, 0, 0), (0, 0, turn)), "ClawR": ((0, 0, 0), (0, 0, -turn))}

    wide, shut = claws(-38), claws(24)
    m.pose("rest")
    m.pose("notice", LoaderBody=((0, 0, 0.02), (-2, 0, 0)), Tail=((0, 0, 0), (8, 0, 0)), Spout=((0, 0, 0), (14, 0, 0)), **wide)
    # The nose bites down first; the tail comes up over it while the load climbs the belt.
    m.pose("gather", LoaderBody=((0, 0, 0.0), (3, 0, 0)), Pan=((0, 0, 0), (-3, 0, 0)), Tail=((0, 0, 0), (-7, 0, 0)), Spout=((0, 0, 0), (-10, 0, 0)), **wide)
    m.pose("windup", LoaderBody=((0, -0.10, 0.03), (3, 0, 0)), Tail=((0, 0, 0), (46, 0, 0)), Spout=((0, 0, 0), (42, 0, 0)),
           Lump=(_along(2.55), (0, 0, 0)), **shut)
    # The whip: down and back out, the spout last.
    m.pose("strike", LoaderBody=((0, 0.16, 0.06), (-4, 0, 0)), Tail=((0, 0, 0), (6, 0, 0)), Spout=((0, 0, 0), (-34, 0, 0)),
           Lump=(_along(2.55), (0, 0, 0)), **shut)
    # Spent: the empty tail lies low, the claws hang open, the nose is bare.
    m.pose("spent", LoaderBody=((0, 0.05, 0.0), (0, 0, 0)), Tail=((0, 0, 0), (-9, 0, 0)), Spout=((0, 0, 0), (-22, 0, 0)), **claws(-62))
    m.pose("work", Tail=((0, 0, 0), (4, 0, 0)), Lump=(_along(1.6), (0, 0, 0)), **shut)
    m.pose("off", LoaderBody=((0, 0, -0.03), (0, 0, 0)), Tail=((0, 0, 0), (-10, 0, 0)), Spout=((0, 0, 0), (-26, 0, 0)), **claws(-20))
    m.pose("crouch", LoaderBody=((0, 0, -0.10), (0, 0, 0)), Tail=((0, 0, 0), (-9, 0, 0)), Spout=((0, 0, 0), (20, 0, 0)), **shut)
    m.pose("stumble", LoaderBody=((0, -0.08, 0.06), (6, 8, 6)), Tail=((0, 0, 0), (16, 0, 9)), Spout=((0, 0, 0), (-24, 0, 0)), **wide)
    m.pose("wave", Tail=((0, 0, 0), (18, 0, 14)), Spout=((0, 0, 0), (24, 0, 0)))
    m.pose("brace", LoaderBody=((0, -0.06, -0.06), (2, 0, 0)), Tail=((0, 0, 0), (-6, 0, 0)), **shut)
    m.pose("hang", LoaderBody=((0, 0, 0), (0, 14, 0)), Tail=((0, 0, 0), (-12, 0, 16)), Spout=((0, 0, 0), (-30, 0, 0)), **wide)
    m.pose("lean", LoaderBody=((0.08, 0, 0.08), (0, 11, 0)), Tail=((0, 0, 0), (4, 0, 8)))
    m.pose("hop", LoaderBody=((0, 0, 0.18), (4, 0, 0)), Tail=((0, 0, 0), (12, 0, 0)), Spout=((0, 0, 0), (-12, 0, 0)))
    m.pose("open", LoaderBody=((0, 0, 0.10), (0, 13, 0)), Tail=((0, 0, 0), (14, 0, -16)), **claws(-55))
    m.pose("dragged", LoaderBody=((0, 0, 0.05), (-5, 0, 0)), Tail=((0, 0, 0), (-8, 0, 0)), Spout=((0, 0, 0), (-28, 0, 0)), **claws(-55))
    return m


ALL = {"tail_loader": tail_loader}
