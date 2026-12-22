"""The pipe pig and the hump with its rack.

canal_pig       2 across and 3 long, nose towards +z: two cups, two rings of wire brush, a teal body
                and a face painted on the nose. Pivot at the middle of its axis
canal_pig_rack  12 x 2.5 x 9: a concrete hump that throws the ball up, its ramp on -z marked with
                arrows, and a steel cradle on top for five pigs side by side. Pivot on the floor at
                the middle. A racked pig sits at x = -4.4 + 2.2 i, y = 3.0, z = 1.6

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/world_one/canal_pig.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _canal_common as c  # noqa: E402
from _canal_common import TAU, V, g, kit, mix, noise, shade  # noqa: E402

RECIPE = "canal_pig.py"
SEGS = 20
BODY_PAINT = "6fa49b"
CUP = "a2532f"
CUP_EDGE = "c9774c"


def circle(z, r, segs=SEGS):
    return [V(r * math.cos(TAU * k / segs), r * math.sin(TAU * k / segs), z) for k in range(segs)]


def turned(b, mat, profile, colour, segs=SEGS):
    """A solid of revolution about z from (z, radius) points."""
    return c.loft(b, mat, [circle(z, r, segs) for z, r in profile], colour)


def brush(b, z, key):
    """A wire brush: a hub ring and two staggered rows of bristle tufts."""
    turned(b, "sluice_iron", [(z - 0.17, 0.7), (z - 0.15, 0.8), (z + 0.15, 0.8), (z + 0.17, 0.7)], c.IRON)
    for row, dz in enumerate((-0.08, 0.08)):
        for k in range(24):
            a = TAU * (k + 0.5 * row) / 24
            d = V(math.cos(a), math.sin(a), 0.0)
            across = V(-math.sin(a), math.cos(a), 0.0)
            reach = 0.96 + 0.05 * noise(key, row, k)
            lean = (noise(key, row, k, "lean") - 0.5) * 0.08
            base = d * 0.74 + V(0, 0, z + dz)
            tip = d * reach + V(0, 0, z + dz + lean)
            c.loft(b, "sluice_iron",
                   [[base - across * 0.075, base + V(0, 0, -0.06), base + across * 0.075, base + V(0, 0, 0.06)],
                    [tip - across * 0.045, tip + V(0, 0, -0.025), tip + across * 0.045, tip + V(0, 0, 0.025)]],
                   shade("e8e2d6", 0.85 + 0.3 * noise(key, row, k, "c")))


def cup(b, z, facing):
    """A scraper cup: a thick disc with a lip turned towards the way it wipes."""
    f = facing
    profile = [(z - f * 0.17, 0.62), (z - f * 0.15, 0.92), (z + f * 0.02, 0.95), (z + f * 0.19, 1.0),
               (z + f * 0.21, 0.9), (z + f * 0.12, 0.62)]
    turned(b, "dam_concrete", profile,
           lambda seg, side: shade(CUP_EDGE if seg in (2, 3) else CUP, 0.9 + 0.2 * noise("cup", z, side)))
    for k in range(8):
        a = TAU * (k + 0.5) / 8
        b.bolt("sluice_iron", V(0.6 * math.cos(a), 0.6 * math.sin(a), z + f * 0.13), (0, 0, f), 0.075, c.IRON_EDGE,
               h=0.05)


def face(b):
    """Eyes and a toothed grin painted on the nose, facing +z and wrapped to its slope."""

    def on_nose(x, y, lift=0.012):
        r = math.hypot(x, y)
        # The nose dome's surface: the same (radius, z) steps it is turned from.
        steps = [(0.0, 1.5), (0.2, 1.48), (0.42, 1.4), (0.6, 1.25), (0.72, 1.05), (0.76, 0.86)]
        z = steps[-1][1]
        for (r0, z0), (r1, z1) in zip(steps, steps[1:]):
            if r <= r1:
                z = z0 + (z1 - z0) * (r - r0) / (r1 - r0)
                break
        return V(x, y, z + lift)

    def patch(points, colour):
        """A painted polygon laid on the nose as a thin closed skin."""
        front = [on_nose(x, y) for x, y in points]
        back = [on_nose(x, y, -0.05) for x, y in points]
        c.loft(b, "dam_concrete", [back, front], colour)

    for side in (-1.0, 1.0):
        x = side * 0.3
        patch([(x + 0.15 * math.cos(TAU * k / 8), 0.3 + 0.17 * math.sin(TAU * k / 8)) for k in range(8)],
              c.PAINT_WHITE)
        patch([(x - side * 0.04 + 0.07 * math.cos(TAU * k / 6), 0.28 + 0.07 * math.sin(TAU * k / 6))
               for k in range(6)], c.PAINT_BLACK)
    # The mouth in three lengths so it follows the dome, then its teeth.
    xs = [-0.5, -0.18, 0.18, 0.5]
    top = [-0.02, -0.16, -0.16, -0.02]
    bottom = [-0.12, -0.46, -0.46, -0.12]
    for i in range(3):
        patch([(xs[i], bottom[i]), (xs[i + 1], bottom[i + 1]), (xs[i + 1], top[i + 1]), (xs[i], top[i])],
              c.PAINT_BLACK)
    for i in range(5):
        x = -0.3 + 0.15 * i
        y = -0.02 - 0.14 * min(1.0, (0.5 - abs(x)) / 0.32)
        front = [on_nose(x - 0.06, y, 0.03), on_nose(x, y - 0.13, 0.03), on_nose(x + 0.06, y, 0.03)]
        c.loft(b, "dam_concrete", [[p - V(0, 0, 0.05) for p in front], front], c.PAINT_WHITE)


def pig():
    root = kit.node("CanalPigModel")
    b = c.Build("Pig")
    # The body between the cups, with a waist for each brush.
    turned(b, "dam_concrete", [(-1.2, 0.68), (-0.92, 0.72), (-0.2, 0.72), (-0.14, 0.62), (0.14, 0.62), (0.2, 0.72),
                               (0.9, 0.74)],
           lambda seg, side: shade(BODY_PAINT, (0.86 + 0.24 * noise("pig", seg, side // 2))))
    turned(b, "dam_concrete", [(0.86, 0.76), (1.05, 0.72), (1.25, 0.6), (1.4, 0.42), (1.48, 0.2), (1.5, 0.05)],
           lambda seg, side: shade(c.PAINT_RED, 0.92 + 0.14 * noise("nose", seg, side)))
    face(b)
    cup(b, -1.12, -1.0)
    cup(b, 0.68, 1.0)
    brush(b, -0.6, "b1")
    brush(b, 0.17, "b2")
    for z in (-0.22, -0.9):
        turned(b, "sluice_iron", [(z - 0.04, 0.7), (z - 0.03, 0.765), (z + 0.03, 0.765), (z + 0.04, 0.7)], c.IRON)
        for k in range(10):
            a = TAU * k / 10
            b.bolt("sluice_iron", V(0.765 * math.cos(a), 0.765 * math.sin(a), z), (math.cos(a), math.sin(a), 0), 0.04,
                   c.IRON_EDGE)
    # The tail: a boss and the eye it is hauled back by.
    turned(b, "sluice_iron", [(-1.34, 0.3), (-1.3, 0.38), (-1.18, 0.38)], c.IRON, segs=12)
    eye = [V(0.2 * math.cos(TAU * k / 10), 0.2 * math.sin(TAU * k / 10), -1.41) for k in range(11)]
    b.tube("sluice_iron", eye, 0.07, 6, c.PAINT_RED, caps=False)
    b.done(parent=root)
    boxes = c.Boxes()
    boxes.shape("pig", "Pig", shape="cylinder", axis="z", center=[0, 0, 0.02], radius=1.0, height=2.95)
    c.ship(root, "canal_pig", "landmark", RECIPE,
           "A pipe pig: two scraper cups, two wire brush rings, teal body, a painted face on a red nose, a hauling "
           "eye at the tail", "middle of its axis, nose towards +z; lay it across the canal (yaw 90) to roll it",
           boxes)


# The hump's side view, (z, y), from the foot of the ramp round to the foot of the back.
HUMP = [(-4.5, 0.0), (-3.2, 0.22), (-2.0, 0.68), (-0.9, 1.3), (0.0, 1.9), (3.3, 1.9), (4.5, 0.55), (4.5, 0.0)]
HUMP_HALF = 6.0


def rack():
    root = kit.node("CanalPigRackModel")
    boxes = c.Boxes()
    b = c.Build("PigRack")
    for n in range(4):
        x0 = -HUMP_HALF + 3.0 * n + 0.012
        x1 = x0 + 3.0 - 0.024
        rings = [[V(x, y, z) for z, y in HUMP] for x in (x0, x1)]

        def paint(seg, side, n=n):
            base = c.CONCRETE if side < 4 else c.CONCRETE_DARK
            if side == 4:
                base = c.CONCRETE
            return shade(base, 0.94 + 0.12 * noise("hump", n, side))

        c.loft(b, "dam_concrete", rings, paint)
    boxes.shape("hump", "PigRack", shape="convex",
                points=[[x, y, z] for x in (-HUMP_HALF, HUMP_HALF) for z, y in HUMP])

    def ramp_y(z):
        for (z0, y0), (z1, y1) in zip(HUMP, HUMP[1:]):
            if z0 <= z <= z1:
                return y0 + (y1 - y0) * (z - z0) / (z1 - z0)
        return 0.0

    # Big arrows up the ramp, saying it throws; worn where the pigs have run.
    for x in (-3.6, 0.0, 3.6):
        for tip in (-2.2, -0.7):
            for side in (-1.0, 1.0):
                path = [(x + side * 1.25, tip - 0.85), (x + side * 0.62, tip - 0.42), (x, tip)]
                for (xa, za), (xb, zb) in zip(path, path[1:]):
                    steep = V(0.0, zb - za, 0.0)
                    a, d = V(xa, ramp_y(za), za), V(xb, ramp_y(zb), zb)
                    slope = (ramp_y(zb) - ramp_y(za)) / (zb - za)
                    normal = V(0.0, 1.0, -slope).normalized()
                    c.stroke(b, "dam_concrete", [a + normal * 0.012, d + normal * 0.012], 0.42, normal,
                             c.PAINT_RED, lift=0.02, key=("arrow", x, tip, side, za), wear=0.25)
    # A steel nose on the lip.
    c.slab(b, "sluice_iron", (-HUMP_HALF, 1.8, -0.12), (HUMP_HALF, 1.94, 0.22), c.IRON, chamfer=0.035,
           edge=c.IRON_EDGE)
    for i in range(12):
        b.bolt("sluice_iron", (-5.5 + i, 1.94, 0.07), (0, 1, 0), 0.08, c.IRON_EDGE, h=0.03)
    # The cradle: two teal rails on stools, a chock either side of every pig.
    for z in (0.9, 2.45):
        with boxes.around(b, "rail_%s" % ("front" if z < 2 else "back")):
            c.slab(b, "teal_paint", (-5.75, 2.02, z - 0.14), (5.75, 2.3, z + 0.14), kit.TEAL, chamfer=0.04,
                   edge=(1.0, 1.0, 0.98))
        for i in range(6):
            x = -5.5 + 2.2 * i
            c.slab(b, "teal_paint", (x - 0.14, 1.88, z - 0.2), (x + 0.14, 2.06, z + 0.2), kit.TEAL_DARK,
                   chamfer=0.02)
        for i in range(5):
            x = -4.4 + 2.2 * i
            for side in (-1.0, 1.0):
                profile = [(x + side * 0.42, 2.28), (x + side * 0.96, 2.28), (x + side * 0.9, 2.5),
                           (x + side * 0.72, 2.5)]
                c.loft(b, "teal_paint", [[V(px, py, zz) for px, py in profile] for zz in (z - 0.12, z + 0.12)],
                       kit.TEAL)
                b.bolt("sluice_iron", (x + side * 0.82, 2.36, z - 0.12), (0, 0, -1), 0.06, c.IRON_EDGE)
    # Numbers on the back rail's face would hide; they go on the hump's ends.
    for x, right in ((HUMP_HALF - 0.012, (0, 0, 1)), (-HUMP_HALF + 0.012, (0, 0, -1))):
        side = 1.0 if x > 0 else -1.0
        c.number(b, "dam_concrete", "5", (x, 0.95, 1.9), 1.1, (side, 0, 0), right, c.PAINT_RED, key=side)
    b.done(parent=root)
    c.ship(root, "canal_pig_rack", "park_large", RECIPE,
           "A poured hump with painted arrows up its ramp and a steel lip, a teal cradle for five pigs on top. The "
           "hump stays when the pigs go; use the convex shape for it", "floor, middle; the ramp is on -z "
           "(upstream)", boxes)


pig()
rack()
