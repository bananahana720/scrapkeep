"""Bellows (world 4): a smith's double bellows on a cart, with the fire basket at its nose. The lower board drops and is
pushed up again by the lever at its side; each push fills the upper lung by a step. Full, the upper board stands high at
the back, and its own weight drives the air out through the fire.

The leather is a stack of bands. Each turns about the nose like the ribs of a fan and slides out of the one before it, so
nothing bends. The game works out every angle; here all of it is shut.
"""
import math
import os

from mathutils import Matrix, Vector

import kit
from kit import Machine
from world_two import _wheel

NOSE = (0, 1.30, 1.50)
# How high each band stands, in degrees. A lung opens by three times that.
UP, DOWN = 8.5, 5.5
# One side of a board: along the machine, and out from its middle.
SIDE = [(1.12, 0.22), (0.62, 0.42), (0.05, 0.68), (-0.55, 0.90), (-1.05, 0.98), (-1.45, 0.86), (-1.70, 0.58), (-1.82, 0.22)]
BEAM = 1.24
LEVER = (1.40, 0.10, 2.02)
ARM = 1.2
TILT = 17.0
LINK_Y = LEVER[1] - ARM * math.cos(math.radians(TILT))


def _round(slim=0.0):
    side = SIDE[::2] + SIDE[-1:] if kit.COARSE else SIDE
    half = [(w - slim, y + (slim if y < -1.5 else 0)) for y, w in side]
    return half + [(-x, y) for x, y in reversed(half)]


def _at(x, y, degrees):
    a, r = math.radians(degrees), NOSE[1] - y
    return (x, NOSE[1] - r * math.cos(a), NOSE[2] + r * math.sin(a))


def _band(part, start, tall, slim):
    """A band of leather round the lung, with a sharp fold outward along its middle."""
    ring = _round(slim)
    fold = _round(slim - 0.055)
    rows = [[_at(x, y, start) for x, y in ring], [_at(x, y, start + tall * 0.5) for x, y in fold], [_at(x, y, start + tall) for x, y in ring]]
    if tall < 0:
        rows.reverse()
    n = len(ring)
    for low, high in zip(rows, rows[1:]):
        for i in range(n - 1):
            part.face([low[i + 1], low[i], high[i], high[i + 1]], "canvas", wear=[0.5, 0.5, 0.35, 0.35])
    if not kit.COARSE:
        # A row of nails holds it to its rib.
        for i in range(1, n - 1, 2):
            a, b = Vector(rows[1][i]), Vector(rows[1][i + 1])
            out = Vector((b - a).cross(Vector((0, 0, 1)))).normalized()
            if out.dot(Vector(((a + b).x, (a + b).y + 1.0, 0))) < 0:
                out = -out
            part.rivets([a.lerp(b, 0.5) + out * 0.004], out, 0.03, "brass", segs=5)


def _board(part, degrees, slab, mat="timber", paint=0):
    """A plank board, turned about the nose. slab: how far its middle lies off the leather."""
    a = math.radians(degrees)
    m = Matrix.Translation(Vector(NOSE)) @ Matrix.Rotation(-a, 4, "X") @ Matrix.Translation(Vector((0, -NOSE[1], slab)))
    out = [(x * 1.05, y) for x, y in _round(-0.03)]
    part.plate(out, 0.11, m, mat, paint, 0.025)
    return m


def bellows():
    m = Machine("bellows")
    b = m.part("BellowsCart", (0, -0.2, 0.6))
    for s in (-1, 1):
        b.box((0.17, 4.0, 0.20), (s * BEAM, -0.05, 0.42), mat="painted", paint="slate", ch=0.03)
        # Two posts carry the middle board by its ears.
        b.beam((s * BEAM, -0.85, 0.48), (s * BEAM, -0.85, 1.58), 0.15, 0.20, "painted", "petrol", ch=0.025)
        b.box((0.36, 0.22, 0.09), (s * 1.08, -0.85, 1.50), mat="cast", ch=0.02)
        b.beam((s * BEAM, -1.60, 0.50), (s * BEAM, -0.90, 1.22), 0.09, 0.11, "painted", "petrol", ch=0.02)
        b.beam((s * BEAM, 1.75, 0.48), (s * 0.34, 1.40, 1.44), 0.12, 0.14, "painted", "petrol", ch=0.02)
        b.grease((s * BEAM, -0.85, 1.5), 0.3)
        b.number((s * (BEAM + 0.09), 0.62, 0.42), (s, 0, 0), 0.15)
        if not kit.COARSE:
            for y in (-1.9, 0.9, 1.7):
                b.nut((s * (BEAM + 0.09), y, 0.42), (s, 0, 0), 0.045)
            b.rivets([(s * (BEAM + 0.08), -0.85, z) for z in (0.75, 1.35)], (s, 0, 0), 0.03, "steel")
    b.box((2 * BEAM, 0.20, 0.20), (0, -2.02, 0.42), mat="cast", ch=0.03)
    b.box((2 * BEAM, 0.20, 0.20), (0, 1.90, 0.42), mat="cast", ch=0.03)
    # The middle board does not move. A band of each lung is nailed to it.
    ears = [(x * 1.07, y) for x, y in _round(-0.03)]
    b.plate(ears, 0.12, Matrix.Translation((0, 0, NOSE[2])), "timber", 0, 0.03)
    _band(b, 0.0, UP, 0.0)
    _band(b, 0.0, -DOWN, 0.0)
    # The nose block, and the pipe down into the fire.
    b.lathe([(0.0, 0.0), (0.0, 0.33), (0.10, 0.36), (0.34, 0.27), (0.40, 0.24), (0.46, 0.24), (0.46, 0.0)], (0, 1.06, 1.50), (0, 2.0, 1.44), 18, "cast", smooth=40)
    b.lathe([(0.0, 0.17), (0.42, 0.11), (0.46, 0.14), (0.54, 0.14), (0.54, 0.08)], (0, 1.46, 1.47), (0, 2.2, 1.28), 16, "brass", smooth=40)
    # The fire basket: a ring of fired brick in an iron cage, open to the front.
    low = (0, 2.16, 0.62)
    b.lathe([(0.0, 0.0), (0.0, 0.26), (0.14, 0.40), (0.40, 0.52), (0.54, 0.55), (0.56, 0.47), (0.42, 0.42), (0.36, 0.0)], low, None, 20, "stone", smooth=30)
    b.lathe([(0.40, 0.53), (0.42, 0.59), (0.52, 0.60), (0.55, 0.55)], low, None, 20, "brass", smooth=30)
    for i in range(6):
        a = math.tau * (i + 0.5) / 6
        x, y = math.sin(a), math.cos(a)
        b.beam((0.50 * x, 2.16 + 0.50 * y, 0.92), (0.66 * x, 2.16 + 0.66 * y, 1.34), 0.07, 0.05, "cast", ch=0.01, up=(x, y, 0))
    b.beam((0, 1.95, 0.42), (0, 2.16, 0.66), 0.5, 0.16, "cast", ch=0.02, up=(0, 1, 0))
    for name, s, y in (("WheelFL", -1, 1.22), ("WheelFR", 1, 1.22), ("WheelRL", -1, -1.62), ("WheelRR", 1, -1.62)):
        w = m.part(name, (s * (BEAM + 0.22), y, 0.42), "BellowsCart")
        _wheel(w, s * (BEAM + 0.22), y, 0.42, r=0.42, width=0.17, spokes=6)
        m.roll(name, 0.42)
    for y in (1.22, -1.62):
        b.rod((-BEAM - 0.2, y, 0.42), (BEAM + 0.2, y, 0.42), 0.06, 8, "steel")
    m.lamp("BellowsCart", (-BEAM - 0.02, 1.20, 1.62), (0, 1, -0.05), 1.0, (-BEAM, 1.20, 0.52))
    # The post of the lever.
    b.beam((LEVER[0] - 0.14, LEVER[1], 0.50), (LEVER[0] - 0.14, LEVER[1], LEVER[2] + 0.14), 0.13, 0.20, "painted", "petrol", ch=0.02)
    b.rod((LEVER[0] - 0.24, *LEVER[1:]), (LEVER[0] + 0.10, *LEVER[1:]), 0.055, 10, "steel")

    # The two lungs. A band further out is a little narrower and slides out from inside its neighbour.
    for lung, tall, far in (("Upper", UP, "UpperBoard"), ("Lower", -DOWN, "LowerBoard")):
        for i, slim in ((1, 0.02), (2, 0.04)):
            fold = m.part(f"{lung}Fold{i}", NOSE, "BellowsCart")
            fold.least_sky = 0.6
            _band(fold, 0.0, tall, slim)
        p = m.part(far, NOSE, "BellowsCart")
        p.least_sky = 0.6
        _band(p, 0.0, tall, 0.06)
        s = 1 if tall > 0 else -1
        on = _board(p, tall, 0.055 * s)
        with p.on(on):
            for y in (-0.10, -1.05):
                wide = 1.36 if y > -0.5 else 1.86
                p.box((wide, 0.18, 0.09), (0, y, 0.09 * s), mat="cast", ch=0.02)
                if not kit.COARSE:
                    for x in (-1, 1):
                        p.nut((x * wide * 0.42, y, 0.135 * s), (0, 0, s), 0.05)
            p.box((0.34, 0.24, 0.12), (0, 1.02, 0.07 * s), mat="cast", ch=0.02)
            if s > 0:
                # Where to come down on it.
                p.lathe([(0.0, 0.40), (0.03, 0.40), (0.03, 0.28), (0.0, 0.28)], (0, -0.58, 0.055), None, 22, "painted", "cream", smooth=30)
                p.lathe([(0.0, 0.13), (0.03, 0.13), (0.03, 0.0)], (0, -0.58, 0.055), None, 14, "painted", "cream", smooth=30)
            else:
                # The flap that lets the air in.
                p.box((0.44, 0.40, 0.05), (0, -0.55, -0.075), mat="brass", ch=0.015)
    low_board = m.parts["LowerBoard"]
    hook = _at(0.0, LINK_Y, -DOWN)
    low_board.rod((0.80, LINK_Y, hook[2] - 0.05), (LEVER[0] + 0.06, LINK_Y, hook[2] - 0.05), 0.05, 8, "steel")

    # The lever: its back end hangs on the lower board, its front end is a weight.
    a = math.radians(TILT)
    v = m.part("Lever", LEVER, "BellowsCart")
    x, y, z = LEVER
    back = (x, y - ARM * math.cos(a), z + ARM * math.sin(a))
    front = (x, y + 1.15 * math.cos(a), z - 1.15 * math.sin(a))
    v.beam((x, back[1] - 0.10, back[2] + 0.03), front, 0.10, 0.17, "timber", ch=0.025)
    v.disc(LEVER, (1, 0, 0), 0.14, 0.15, 14, "cast")
    v.lathe([(-0.18, 0.0), (-0.18, 0.13), (-0.10, 0.19), (0.08, 0.19), (0.16, 0.13), (0.16, 0.0)], front, (x, front[1] + 1.0, front[2] - math.tan(a)), 14, "cast", smooth=50)
    link = m.part("Link", back, "Lever")
    link.rod((x, back[1], back[2] + 0.04), (x, LINK_Y, hook[2] - 0.10), 0.04, 8, "steel")
    link.disc(back, (1, 0, 0), 0.085, 0.16, 12, "cast")
    link.disc((x, LINK_Y, hook[2] - 0.05), (1, 0, 0), 0.085, 0.10, 12, "cast")
    m.socket("muzzle", (0, 2.45, 1.15), "BellowsCart", (0, 1, 0))

    m.breaks = [
        ["Part_Top", "UpperBoard", 1.6],
        ["Part_Low", "LowerBoard", 1.4],
        ["Part_Lever", "Lever", 0.7],
        ["Part_WheelL", "WheelFL", 0.4],
        ["Part_WheelR", "WheelRR", 0.4],
    ]
    m.rolling, m.tools = ["Part_WheelL", "Part_WheelR"], ["Part_Top"]
    cart = "BellowsCart"
    m.pose("rest")
    for name, off, turn in (("notice", (0, 0, 0), (1.5, 0, 0)), ("gather", (0, 0, 0), (1.0, 0, 0)), ("windup", (0, -0.05, 0), (2.0, 0, 0)),
                            ("strike", (0, -0.10, 0), (-2.0, 0, 0)), ("spent", (0, 0, 0), (-1.0, 0, 0)), ("work", (0, 0, 0), (0.6, 0, 0)),
                            ("off", (0, 0, 0), (0, 2, 0)), ("crouch", (0, 0, -0.05), (0, 0, 0)), ("stumble", (0, 0, 0.08), (-5, 6, 4)),
                            ("wave", (0, 0, 0.03), (0, 3, 0)), ("brace", (0, -0.05, -0.04), (-2, 0, 0)), ("hang", (0, 0, 0), (0, 12, 0)),
                            ("lean", (0.08, 0, 0.10), (0, 8, 0)), ("hop", (0, 0, 0.14), (-3, 0, 0)), ("open", (0, 0, 0.12), (0, 10, 0)),
                            ("dragged", (0, 0, 0.06), (6, 0, 0))):
        m.pose(name, **{cart: (off, turn)})
    if os.environ.get("LUNGS"):
        # Only for look.py: both lungs so far open, 0 to 1 each.
        up, down = (float(v) for v in os.environ["LUNGS"].split(","))
        swing = math.degrees(math.asin((1.0 - 2.0 * down) * math.sin(a)))
        turns = {"Lever": TILT - swing, "Link": swing - TILT}
        for lung, x, tall in (("Upper", up, -UP), ("Lower", down, DOWN)):
            gaps = [x + x * (1 - x) * k for k in (-1, 0, 1)]
            for i, part in enumerate((f"{lung}Fold1", f"{lung}Fold2", f"{lung}Board")):
                turns[part] = sum(gaps[:i + 1]) * tall
        m.pose("open", **{k: ((0, 0, 0), (v, 0, 0)) for k, v in turns.items()})
    return m


ALL = {"bellows": bellows}
