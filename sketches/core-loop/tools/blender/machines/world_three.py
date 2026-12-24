"""The third world's crew machines. Everything here hangs: weathered spars, linen, rope and thin plate, and
a rope end on every one of them. Each is the one tool that hits you, on the simplest thing that could carry it.
What you should watch on it is painted in the indigo of the sails up here, and nothing else is."""
import math

from mathutils import Matrix, Vector

import kit
from kit import Machine, circle, mat4

# An outline drawn in (forward, up) or in (right, up), standing in the machine.
SIDE = Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
FRONT = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def _segs(n):
    return max(6, round(n * 0.6)) if kit.COARSE else n


def _wound(part, a, b, r, thick=0.07, flange=0.0, mat="rope"):
    """Rope lying in turns on a drum from a to b."""
    a, b = Vector(a), Vector(b)
    length = (b - a).length
    turns = max(2, round(length / (thick * 2.2)))
    step = length / turns
    profile = [(0, r - thick)]
    for i in range(turns):
        profile += [(step * (i + 0.18), r), (step * (i + 0.82), r), (step * (i + 1), r - thick * 0.7)]
    part.lathe(profile, a, b, _segs(18), mat, wear=0.25, smooth=70)
    if flange:
        d = (b - a).normalized()
        for at in (a, b):
            part.disc(at, d, flange, 0.07, _segs(20), "cast")


def _lashing(part, at, axis, r, width=0.16):
    """Where two spars cross they are tied, and somebody has tied it again since."""
    d = Vector(axis).normalized() * width / 2
    _wound(part, Vector(at) - d, Vector(at) + d, r, 0.022)


def _rope_end(part, points, r=0.032):
    """The loose end every machine up here has, with its whipping."""
    part.tube(points, r, 6, "rope", steps=4)
    part.rod(Vector(points[-1]) + Vector((0, 0, 0.05)), Vector(points[-1]) - Vector((0, 0, 0.07)), r * 1.45, 7, "linen")


def _cartwheel(m, name, at, parent, r, width=0.10, spokes=8):
    w = m.part(name, at, parent)
    w.spoked(at, (1, 0, 0), r, width, spokes=spokes, mat="silver", tyre="steel", hub=r * 0.2, rim=0.075, segs=_segs(20))
    w.grease(at, r * 0.4)
    m.roll(name, r)


# -- line cutter -------------------------------------------------------------------------------

# Where the cutter leaves, above the feet.
CUTTER_UP = 3.3


def line_cutter():
    """Rope-yard cutter: a toothed ring on a spindle that a wound rope spins up. It wears the ring like a hat,
    tips it back until its whole face looks at you, and lets it fly off the top."""
    m = Machine("line_cutter")
    c = m.part("CutterCart", (0, 0, 0.55))
    for s in (-1, 1):
        c.beam((s * 0.62, 0.78, 0.62), (s * 0.30, -1.32, 0.50), 0.13, 0.15, "silver")
        # Three spars carry the spindle.
        c.beam((s * 0.58, 0.42, 0.60), (s * 0.15, 0.03, 2.42), 0.12, 0.12, "silver", up=(0, 1, 0))
        c.box((0.24, 0.24, 0.16), (s * 0.58, 0.42, 0.66), mat="cast", ch=0.02)
    c.beam((0, -1.12, 0.54), (0, -0.10, 2.42), 0.12, 0.12, "silver")
    c.rod((-0.86, 0.22, 0.55), (0.86, 0.22, 0.55), 0.055, 8, "cast")
    c.beam((-0.62, 0.62, 0.62), (0.62, 0.62, 0.62), 0.12, 0.12, "silver")
    c.beam((-0.40, -0.95, 0.54), (0.40, -0.95, 0.54), 0.12, 0.12, "silver")
    _cartwheel(m, "WheelL", (-0.88, 0.22, 0.55), "CutterCart", 0.55)
    _cartwheel(m, "WheelR", (0.88, 0.22, 0.55), "CutterCart", 0.55)
    _cartwheel(m, "WheelTail", (0, -1.36, 0.24), "CutterCart", 0.24, 0.09, 5)
    c.box((0.30, 0.20, 0.26), (0, -1.24, 0.46), mat="cast", ch=0.02)
    # Bottom and top bearing of the spindle.
    c.disc((0, 0, 0.62), (0, 0, 1), 0.26, 0.16, _segs(16), "cast")
    c.lathe([(0, 0.0), (0, 0.24), (0.10, 0.28), (0.24, 0.28), (0.32, 0.18), (0.42, 0.16), (0.42, 0)], (0, 0, 2.34), None, _segs(16), "cast")
    _lashing(c, (0, 0, 2.28), (0, 0, 1), 0.30, 0.20)
    c.box((0.86, 0.06, 0.40), (0, -1.08, 0.92), (24, 0, 0), "painted", "graphite", ch=0.012)
    c.number((0, -1.125, 0.905), (0, -1, -0.44), 0.30)
    # The crank that winds the rope back on.
    c.rod((0.30, -0.35, 1.18), (0.78, -0.35, 1.18), 0.04, 8, "steel")
    c.beam((0.76, -0.35, 1.18), (0.76, -0.62, 1.44), 0.07, 0.05, "cast")
    c.rod((0.74, -0.62, 1.44), (0.98, -0.62, 1.44), 0.045, 8, "silver")
    d = m.part("CutterDrum", (0, 0, 1.18), "CutterCart")
    d.rod((0, 0, 0.66), (0, 0, 2.40), 0.075, 10, "steel")
    _wound(d, (0, 0, 0.86), (0, 0, 1.50), 0.36, 0.06, 0.47)
    _rope_end(c, [(0.33, -0.10, 1.30), (0.46, -0.42, 1.24), (0.52, -0.62, 0.84), (0.50, -0.66, 0.36)])
    m.lamp("CutterCart", (0, 0.52, 2.16), (0, 1, -0.05), 1.30, (0, 0.20, 1.80))
    # The knuckle under the ring: this is what tips.
    h = m.part("CutterHead", (0, 0, 2.86), "CutterCart")
    h.disc((0, 0, 2.86), (1, 0, 0), 0.17, 0.34, _segs(16), "cast")
    h.rod((0, 0, 2.86), (0, 0, CUTTER_UP - 0.04), 0.085, 10, "steel")
    h.disc((0, 0, CUTTER_UP - 0.10), (0, 0, 1), 0.26, 0.07, _segs(16), "cast")
    for s in (-1, 1):
        c.box((0.07, 0.24, 0.34), (s * 0.21, 0, 2.82), mat="cast", ch=0.02)
    k = m.part("CutterDisc", (0, 0, CUTTER_UP), "CutterHead")
    teeth, blade = 13, []
    for i in range(teeth):
        for turn, r in ((0.0, 1.06), (0.45, 1.13), (0.98, 1.40), (0.90, 1.08)):
            g = math.tau * (i + turn) / teeth
            blade.append((r * math.cos(g), r * math.sin(g)))
    k.plate(blade, 0.075, Matrix.Translation((0, 0, CUTTER_UP)), "steel", 0, 0.02, holes=[circle(0.84, _segs(26))], edge=0.03)
    # The broad rim of the wheel it is bolted to, painted on both faces.
    k.lathe([(-0.07, 0.66), (-0.07, 1.02), (0.07, 1.02), (0.07, 0.66), (-0.07, 0.66)], (0, 0, CUTTER_UP), None, _segs(28), "painted", "indigo")
    for i in range(5):
        g = math.tau * i / 5
        u = Vector((math.cos(g), math.sin(g), 0))
        k.beam(u * 0.14 + Vector((0, 0, CUTTER_UP)), u * 0.72 + Vector((0, 0, CUTTER_UP)), 0.13, 0.07, "silver", ch=0.012)
        k.nut(u * 0.94 + Vector((0, 0, CUTTER_UP + 0.07)), (0, 0, 1), 0.045)
        k.nut(u * 0.94 + Vector((0, 0, CUTTER_UP - 0.07)), (0, 0, -1), 0.045)
    k.disc((0, 0, CUTTER_UP), (0, 0, 1), 0.23, 0.17, _segs(16), "cast")
    m.socket("Muzzle", (0, 0, CUTTER_UP), "CutterDisc", (0, 0, 1))
    m.load = "CutterDisc"
    m.look.append(["load", "CutterDisc", 0.6])
    m.breaks = [["Part_Cart", "CutterCart", 1.1], ["Part_Drum", "CutterDrum", 0.8], ["Part_WheelL", "WheelL", 0.35], ["Part_WheelR", "WheelR", 0.35]]
    m.rolling, m.tools = ["Part_Drum", "Part_WheelL", "Part_WheelR"], ["Part_Drum"]
    # It carries its wheel tipped forward, so the painted face is seen from the ball.
    m.crest("CutterCart", (0, -1.80, 1.45), [w for s in (-1, 1) for w in ([(s * 0.30, -1.15, 1.06), (s * 0.20, -1.58, 1.39)], [(s * 0.30, -1.28, 0.58), (s * 0.20, -1.98, 1.39)])])
    m.pose("rest", CutterHead=((0, 0, 0), (-26, 0, 0)))
    m.pose("notice", CutterHead=((0, 0, 0), (12, 0, 0)), CutterCart=((0, 0, 0), (3, 0, 0)))
    m.pose("windup", CutterCart=((0, -0.10, 0), (7, 0, 0)), CutterHead=((0, 0, 0), (66, 0, 0)), CutterDisc=((0, 0, 0), (0, 0, 170)), CutterDrum=((0, 0, 0), (0, 0, 170)))
    m.pose("release", CutterHead=((0, 0, 0), (0, 0, 0)), CutterDisc=((0, 0, 0), (0, 0, 330)))
    m.pose("strike", CutterCart=((0, 0.10, 0), (-8, 0, 0)), CutterHead=((0, 0, 0), (-34, 0, 0)))
    # The bare spindle hangs its head: nothing left to throw.
    m.pose("spent", CutterCart=((0, 0.06, 0), (-5, 0, 0)), CutterHead=((0, 0, 0), (-82, 0, 0)))
    m.pose("work", CutterHead=((0, 0, 0), (-34, 0, 0)), CutterDisc=((0, 0, 0), (0, 0, 60)))
    m.pose("off", CutterHead=((0, 0, 0), (-38, 0, 0)), CutterCart=((0, 0, 0), (-3, 0, 0)))
    m.pose("stumble", CutterCart=((0.05, 0, 0.06), (6, 15, 8)), CutterHead=((0, 0, 0), (-30, 22, 0)))
    m.pose("hang", CutterCart=((0, 0, 0), (0, 12, 0)), CutterHead=((0, 0, 0), (-48, -20, 0)))
    return m


# -- anchor crew -------------------------------------------------------------------------------

# The sheave the cable leaves over: forward, up.
CABLE_FROM = (0.0, 2.3)
# Bow: where an arm is clamped, how long it is, how far it lies back at rest, and where the string is held.
BOW_X, BOW_Y, BOW_ARM, BOW_LIE, NOCK_Y = 0.16, 1.02, 1.62, 16.0, 0.42


def _bow(nock):
    """How far an arm bends and its half of the string turns when the string is held at `nock`. Its length never changes."""
    def tip(turn):
        g = math.radians(BOW_LIE + turn)
        return Vector((BOW_X + BOW_ARM * math.cos(g), BOW_Y - BOW_ARM * math.sin(g)))
    length = (tip(0) - Vector((0, NOCK_Y))).length
    low, high = -30.0, 75.0
    for _ in range(40):
        mid = (low + high) / 2
        if (tip(mid) - Vector((0, nock))).length > length:
            low = mid
        else:
            high = mid
    def lies(turn, y):
        d = Vector((0, y)) - tip(turn)
        return math.degrees(math.atan2(d.y, d.x))
    return low, lies(low, nock) - lies(0, NOCK_Y)


def anchor_crew():
    """Deck capstan with a spring bow on it, and a ship's anchor for a bolt. The cable comes up off the drum,
    over the sheave on top, and is shackled to the anchor's ring."""
    m = Machine("anchor_crew")
    b = m.part("AnchorDeck", (0, 0, 0.35))
    for s in (-1, 1):
        b.beam((s * 0.74, -1.40, 0.13), (s * 0.74, 1.12, 0.13), 0.26, 0.20, "silver")
        b.beam((s * 0.74, 1.10, 0.13), (s * 0.74, 1.36, 0.27), 0.26, 0.16, "silver")
    for y in (-0.92, 0.72):
        b.beam((-1.02, y, 0.31), (1.02, y, 0.31), 0.24, 0.18, "silver")
    b.disc((0, 0, 0.43), (0, 0, 1), 1.02, 0.12, _segs(24), "cast")
    b.disc((0, 0, 1.345), (0, 0, 1), 0.52, 0.23, _segs(18), "cast")
    # The engine sits behind, where it holds the bow down.
    b.box((0.80, 0.70, 0.84), (0, -1.14, 0.84), mat="painted", paint="graphite", ch=0.04)
    b.box((0.84, 0.06, 0.20), (0, -1.49, 1.08), mat="painted", paint="cream", ch=0.012)
    b.number((0, -1.492, 0.74), (0, -1, 0), 0.38)
    b.lathe([(0, 0.075), (0.72, 0.075), (0.72, 0.11), (0.84, 0.11), (0.84, 0.06), (0.70, 0.055)], (-0.26, -1.20, 1.24), None, _segs(10), "rust")
    m.socket("Exhaust", (-0.26, -1.20, 2.08), "AnchorDeck", (0, 0, 1))
    _rope_end(b, [(0.62, -0.52, 1.02), (0.92, -0.80, 0.90), (1.02, -1.02, 0.46), (1.04, -1.30, 0.10)])
    d = m.part("AnchorDrum", (0, 0, 0.9), "AnchorDeck")
    _wound(d, (0, 0, 0.55), (0, 0, 1.20), 0.80, 0.085, 0.98)
    for i in range(8):
        g = math.tau * i / 8
        d.box((0.10, 0.26, 0.09), (0.84 * math.cos(g), 0.84 * math.sin(g), 1.26), (0, 0, math.degrees(g) + 90), "cast", ch=0.015)
    # The stock turns on a post and a yoke over the drum.
    b.lathe([(0, 0.49), (0.07, 0.47), (0.10, 0.18), (0.38, 0.13), (0.38, 0)], (0, 0, 1.45), None, _segs(18), "cast")
    y0, z0 = CABLE_FROM
    k = m.part("AnchorStock", (0, 0, 1.78), "AnchorDeck")
    for s in (-1, 1):
        b.plate([(-0.30, 1.40), (0.30, 1.40), (0.13, 1.92), (-0.13, 1.92)], 0.08, Matrix.Translation((s * 0.235, 0, 0)) @ SIDE, "cast", 0, 0.015, edge=0.02)
        k.plate([(-0.16, 1.84), (0.16, 1.84), (0.10, z0 + 0.10), (-0.10, z0 + 0.10)], 0.05, Matrix.Translation((s * 0.17, 0, 0)) @ SIDE, "painted", "graphite", 0.012, edge=0.015)
    k.rod((-0.34, 0, 1.78), (0.34, 0, 1.78), 0.07, 10, "steel")
    k.beam((0, -1.26, 1.86), (0, 1.24, 1.86), 0.24, 0.24, "silver", ch=0.025)
    k.disc((0, y0, z0 - 0.10), (1, 0, 0), 0.20, 0.13, _segs(18), "brass")
    k.rod((-0.22, y0, z0 - 0.10), (0.22, y0, z0 - 0.10), 0.04, 8, "steel")
    k.tube([(0, -0.10, 1.40), (0, -0.19, 1.80), (0, -0.17, z0 - 0.02), (0, 0.0, z0 + 0.06), (0, 0.22, z0)], 0.045, 7, "rope", steps=3)
    for y in (0.62, 1.12):
        k.box((0.34, 0.13, 0.34), (0, y, 1.92), mat="cast", ch=0.02)
    k.box((0.44, 0.26, 0.28), (0, BOW_Y, 2.02), mat="cast", ch=0.03)
    # Bow arms: packs of cart springs, each leaf a little shorter.
    for side, s in (("L", -1), ("R", 1)):
        g = math.radians(BOW_LIE)
        along, back = Vector((s * math.cos(g), -math.sin(g), 0)), Vector((-s * math.sin(g), -math.cos(g), 0))
        root = Vector((s * BOW_X, BOW_Y, 2.06))
        a = m.part("AnchorBow" + side, root, "AnchorStock")
        for i, reach in enumerate((1.0, 0.76, 0.52, 0.30)):
            shift = back * -0.062 * i
            a.beam(root + shift, root + along * BOW_ARM * reach + shift, 0.055, 0.24 - 0.02 * i, "painted" if i == 0 else "steel", "cream", ch=0.012, up=(0, 0, 1) if s > 0 else (0, 0, -1))
        for f in (0.30, 0.62):
            a.box((0.09, 0.26, 0.30), tuple(root + along * BOW_ARM * f - back * 0.05), (0, 0, -s * BOW_LIE), "cast", ch=0.015)
        tip = root + along * BOW_ARM
        a.disc(tip, (0, 0, 1), 0.075, 0.30, 10, "cast")
        c = m.part("AnchorCord" + side, tip, "AnchorBow" + side)
        c.tube([tip, Vector((0, NOCK_Y, 2.06))], 0.035, 6, "rope")
    # The anchor: four arms, so that from in front it is a claw and from the side an anchor.
    n = m.part("AnchorIron", (0, 0.40, z0), "AnchorStock")
    n.box((0.26, 0.20, 0.30), (0, NOCK_Y, z0 - 0.17), mat="cast", ch=0.02)
    n.rod((0, 0.42, z0), (0, 2.02, z0), 0.095, 10, "cast", r2=0.13)
    n.tube([(0, 0.44, z0), (0.13, 0.32, z0), (0, 0.20, z0), (-0.13, 0.32, z0), (0, 0.44, z0)], 0.036, 7, "steel", steps=3)
    n.lathe([(0, 0.13), (0.05, 0.21), (0.18, 0.21), (0.30, 0.0)], (0, 1.94, z0), (0, 3, z0), _segs(14), "cast")
    outer, inner = [], []
    for i in range(9):
        g = math.radians(68 * i / 8)
        fat = 0.08 + 0.075 * math.cos(g * 1.25)
        outer.append((1.04 + 1.10 * math.cos(g), 1.10 * math.sin(g)))
        inner.append((1.04 + (1.10 - 2 * fat) * math.cos(g), (1.10 - fat) * math.sin(g)))
    g = math.radians(57)
    palm = [(-0.09, -0.30), (0.09, -0.30), (0.12, -0.08), (0.36, -0.22), (0.27, 0.10), (0.0, 0.56), (-0.27, 0.10), (-0.36, -0.22), (-0.12, -0.08)]
    for quarter in range(4):
        turned = Matrix.Translation((0, 0, z0)) @ Matrix.Rotation(math.radians(45 + 90 * quarter), 4, "Y")
        n.plate(outer + inner[::-1], 0.17, turned @ SIDE, "painted", "indigo", 0.02, edge=0.02)
        # A broad palm on each, bright from every rock it has bitten.
        n.plate(palm, 0.07, turned @ Matrix.Translation((0, 1.04 + 1.0 * math.cos(g), 1.0 * math.sin(g))) @ Matrix.Rotation(g + math.radians(28), 4, "X"), "steel", 0, 0.02, edge=0.05)
    # What pays out behind it lies inside the hollow stock until it flies.
    line = m.part("AnchorLine", (0, 0.0, z0), "AnchorStock")
    line.rod((0, 0.02, z0), (0, 1.42, z0), 0.045, 7, "rope")
    m.lamp("AnchorDeck", (0, -0.70, 3.18), (0, 1, -0.12), 1.35, (0, -0.94, 1.24))
    m.load = "AnchorIron"
    m.look.append(["load", "AnchorIron", 1.0])
    m.breaks = [["Part_Deck", "AnchorDeck", 1.5], ["Part_Drum", "AnchorDrum", 1.0], ["Part_Bow", "AnchorStock", 0.8]]
    m.rolling, m.tools = ["Part_Drum"], ["Part_Bow"]
    y0 = NOCK_Y

    def drawn(nock, **more):
        bend, turn = _bow(nock)
        # A bow arm's own turn carries its cord along.
        cord = turn + bend
        # The line shows only as far as the anchor has gone. The rest of it is in the stock.
        line = {"AnchorLine": ((0, -1.22, -0.44), (0, 0, 0))}
        return {**line, "AnchorBowR": ((0, 0, 0), (0, 0, -bend)), "AnchorBowL": ((0, 0, 0), (0, 0, bend)),
                "AnchorCordR": ((0, 0, 0), (0, 0, cord)), "AnchorCordL": ((0, 0, 0), (0, 0, -cord)), **more}

    # Off duty it looks past you. Winding up it swings round, and the claw points at you.
    # Up past the lamp, which swings between the two stanchions: lower down the anchor hides it from the ball.
    m.crest("AnchorDeck", (0, -1.20, 3.52), [[(s * 0.20, -1.40, 1.22), (s * 0.34, -1.30, 2.30), (s * 0.20, -1.20, 3.46)] for s in (-1, 1)])
    m.pose("rest", **drawn(y0, AnchorStock=((0, 0, 0), (-9, 0, 52))))
    m.pose("notice", **drawn(y0 - 0.15, AnchorStock=((0, 0, 0), (-2, 0, 24)), AnchorIron=((0, -0.15, 0), (0, 0, 0))))
    m.pose("windup", **drawn(y0 - 0.86, AnchorDeck=((0, -0.06, 0.05), (2.5, 0, 0)), AnchorStock=((0, 0, 0), (7, 0, 0)), AnchorIron=((0, -0.86, 0), (0, 0, 0)), AnchorDrum=((0, 0, 0), (0, 0, 150))))
    m.pose("strike", **drawn(y0 + 0.10, AnchorDeck=((0, -0.16, 0.13), (6, 0, 0)), AnchorStock=((0, 0, 0), (-4, 0, 0)), AnchorIron=((0, 1.25, 0), (0, 0, 0)), AnchorLine=((0, 0, 0), (0, 0, 0)), AnchorDrum=((0, 0, 0), (0, 0, -100))))
    m.pose("spent", **drawn(y0, AnchorStock=((0, 0, 0), (-22, 0, 0)), AnchorIron=((0, 0.75, 0), (0, 0, 0)), AnchorLine=((0, -0.45, 0), (0, 0, 0))))
    m.pose("work", **drawn(y0, AnchorDrum=((0, 0, 0), (0, 0, 120)), AnchorStock=((0, 0, 0), (-12, 0, 0))))
    m.pose("off", **drawn(y0, AnchorStock=((0, 0, 0), (-26, 0, 0)), AnchorDeck=((0, 0, 0), (0, 0, 0))))
    m.pose("stumble", **drawn(y0, AnchorDeck=((0, 0, 0.08), (8, 11, 0)), AnchorStock=((0, 0, 0), (22, 0, 14))))
    m.pose("hang", **drawn(y0, AnchorDeck=((0, 0, 0), (0, 12, 0)), AnchorStock=((0, 0, 0), (-30, 0, 24))))
    # Torn off its feet it is dragged by its own cable, bow first.
    m.pose("dragged", **drawn(y0, AnchorStock=((0, 0, 0), (28, 0, 0))))
    return m


# -- kite --------------------------------------------------------------------------------------

def kite_drone():
    """Lifting kite: a box of linen with two sails holds up an iron plumb bob. The bob shows where it will come
    down. The sails clap together over it, and it falls like a shuttlecock."""
    m = Machine("kite_drone")
    f = m.part("KiteFrame", (0, 0, 1.6))
    f.rod((0, 0, 1.40), (0, 0, 3.02), 0.065, 8, "silver")
    lo, hi = 1.62, 2.78
    for sx in (-1, 1):
        for sy in (-1, 1):
            f.rod((sx * 0.52, sy * 0.46, lo - 0.06), (sx * 0.52, sy * 0.46, hi + 0.06), 0.045, 7, "silver")
            f.beam((sx * 0.52, sy * 0.46, 2.20), (0, 0, 2.20), 0.05, 0.05, "silver", ch=0.0)
            f.beam((sx * 0.50, sy * 0.44, lo + 0.03), (0, 0, 1.46), 0.055, 0.055, "silver", ch=0.0)
    # Two bands of cloth with wind between them: a box kite.
    for z, paint in ((lo + 0.19, "linen"), (hi - 0.19, "linen")):
        for s in (-1, 1):
            f.box((1.06, 0.035, 0.40), (0, s * 0.48, z), mat=paint, ch=0.01)
            f.box((0.035, 0.94, 0.40), (s * 0.54, 0, z), mat=paint, ch=0.01)
    f.box((1.08, 0.045, 0.13), (0, 0.49, hi - 0.19), mat="painted", paint="graphite", ch=0.01)
    f.box((1.08, 0.045, 0.13), (0, -0.49, hi - 0.19), mat="painted", paint="graphite", ch=0.01)
    f.number((0, -0.505, lo + 0.19), (0, -1, 0), 0.32)
    # Tail: a boom, a fin, and streamers that show the wind.
    f.beam((0, 0.0, 2.20), (0, -1.70, 2.36), 0.06, 0.06, "silver")
    f.plate([(-1.02, 2.30), (-1.76, 2.40), (-1.92, 2.98), (-1.62, 2.92)], 0.035, SIDE, "linen", 0, 0.01, edge=0.03)
    t = m.part("KiteTail", (0, -1.72, 2.36), "KiteFrame")
    for s in (-1, 1):
        # A long strip of cloth, each length turned a little against the last.
        edge = [(0.04, -1.72, 2.36, 0.05), (0.15, -2.02, 2.33, 0.11), (0.17, -2.34, 2.18, 0.12), (0.30, -2.66, 2.14, 0.11), (0.33, -2.98, 1.98, 0.09), (0.46, -3.24, 1.94, 0.02)]
        for i, (p, q) in enumerate(zip(edge, edge[1:])):
            tilt = lambda n: Vector((math.cos(n * 0.9), 0, math.sin(n * 0.9)))
            a, b2 = Vector((s * p[0], p[1], p[2])), Vector((s * q[0], q[1], q[2]))
            ring = [a - tilt(i) * p[3], a + tilt(i) * p[3], b2 + tilt(i + 1) * q[3], b2 - tilt(i + 1) * q[3]]
            n = (ring[1] - ring[0]).cross(ring[2] - ring[0]).normalized() * 0.012
            t.face([v + n for v in ring], "linen", 0, [0.6] * 4)
            t.face([v - n for v in ring[::-1]], "linen", 0, [0.6] * 4)
    for side, s in (("L", -1), ("R", 1)):
        w = m.part("KiteWing" + side, (s * 0.54, 0, 2.52), "KiteFrame")
        # Each sail climbs outwards and is sewn double: a deep mouth in front that the wind blows open, and one
        # thin edge behind. The numbers are out, front, back, up, and how deep the mouth is there.
        ribs = [(0.0, 0.70, -0.74, 0.0, 0.40), (0.64, 0.84, -0.92, 0.36, 0.46), (1.28, 0.66, -0.74, 0.80, 0.38), (1.86, 0.20, -0.42, 1.26, 0.12)]
        rows = [[Vector((s * (0.54 + x), y0, 2.52 + z)), Vector((s * (0.54 + x), y0 - 0.12, 2.52 + z - deep)), Vector((s * (0.54 + x), y1, 2.52 + z))] for x, y0, y1, z, deep in ribs]
        def sheet(ring, out, mat="linen", wear=0.6, paint=0):
            n = (ring[1] - ring[0]).cross(ring[2] - ring[1])
            w.face(ring if n.dot(Vector(out)) > 0 else ring[::-1], mat, paint, [wear] * len(ring))
        for (a0, a1, a2), (b0, b1, b2) in zip(rows, rows[1:]):
            # The trailing edge is cut in a curve between the battens.
            mid = (a2 + b2) / 2 + Vector((0, 0.13, 0.02))
            for ring, out in (([a0, a2, mid, b2, b0], (0, 0, 1)), ([a1, a2, mid, b2, b1], (0, 0, -1))):
                for i in range(1, 4):
                    sheet([ring[0], ring[i], ring[i + 1]], out)
            # The mouth: a hem of cloth all round and the dark inside.
            hem = lambda p, q, k: p.lerp(q, k)
            sheet([a0, b0, hem(b0, b1, 0.26), hem(a0, a1, 0.26)], (0, 1, 0))
            sheet([hem(a0, a1, 0.80), hem(b0, b1, 0.80), b1, a1], (0, 1, 0))
            sheet([hem(a0, a1, 0.26), hem(b0, b1, 0.26), hem(b0, b1, 0.80), hem(a0, a1, 0.80)], (0, 1, 0), "painted", 0.0, "graphite")
        sheet(rows[-1], (s, 0, 0))
        w.tube([r[0] + Vector((0, 0.02, 0)) for r in rows], [0.06, 0.055, 0.045, 0.03], 7, "silver")
        for r in rows[:-1]:
            w.tube([r[0], r[1]], 0.03, 5, "silver")
        for r in rows[1:]:
            w.tube([r[0] + Vector((0, 0, 0.015)), r[2] + Vector((0, 0, 0.015))], 0.026, 5, "silver")
        w.disc((s * 0.54, 0, 2.52), (0, 1, 0), 0.075, 1.0, 8, "cast")
    m.lamp("KiteFrame", (0, 0.88, 1.92), (0, 1, -0.38), 1.25, (0, 0.46, 1.62))
    # The tool.
    k = m.part("KiteBob", (0, 0, 1.45), "KiteFrame")
    k.rod((0, 0, 2.30), (0, 0, 0.98), 0.05, 8, "steel")
    k.tube([(0, 0, 1.18), (0.12, 0, 1.08), (0, 0, 0.98), (-0.12, 0, 1.08), (0, 0, 1.18)], 0.03, 6, "steel", steps=3)
    k.lathe([(0, 0), (0, 0.17), (0.09, 0.22), (0.15, 0.52), (0.26, 0.64), (0.46, 0.64), (0.54, 0.58)], (0, 0, 1.04), (0, 0, 0), _segs(22), "painted", "indigo", smooth=45)
    k.lathe([(0.45, 0.645), (0.47, 0.675), (0.57, 0.67), (0.59, 0.60)], (0, 0, 1.04), (0, 0, 0), _segs(22), "brass")
    k.lathe([(0.56, 0.60), (1.06, 0.24)], (0, 0, 1.04), (0, 0, 0), _segs(22), "painted", "indigo")
    k.lathe([(1.04, 0.255), (1.10, 0.23), (1.34, 0.0)], (0, 0, 1.04), (0, 0, 0), _segs(22), "steel", wear=0.9)
    _rope_end(f, [(0.10, 0.10, 1.55), (0.36, 0.30, 1.42), (0.44, 0.34, 1.12), (0.42, 0.36, 0.82)])
    m.breaks = [["Part_Frame", "KiteFrame", 0.8], ["Part_Bob", "KiteBob", 1.3], ["Part_SailL", "KiteWingL", 0.4], ["Part_SailR", "KiteWingR", 0.4]]
    m.rolling, m.tools = ["Part_Bob"], ["Part_Bob"]

    def sails(right, left=None, sweep=0, **more):
        """Both sails this many degrees above where they were sewn, and swept back."""
        left = right if left is None else left
        return {"KiteBob": ((0, 0, 0.30), (0, 0, 0)), "KiteWingR": ((0, 0, 0), (0, -right, -sweep)), "KiteWingL": ((0, 0, 0), (0, left, sweep)), **more}

    m.crest("KiteFrame", (0, -1.20, 2.72), [[(0, -1.08, 2.34), (0, -1.10, 2.66)]] + [[(s * 0.40, -0.50, 2.78), (s * 0.20, -0.98, 2.66)] for s in (-1, 1)])
    m.pose("rest", **sails(0))
    m.pose("notice", **sails(16, KiteFrame=((0, 0, 0.05), (-8, 0, 0))))
    m.pose("windup", **sails(48, KiteFrame=((0, 0, 0.30), (0, 0, 0)), KiteBob=((0, 0, -0.62), (0, 0, 0)), KiteTail=((0, 0, 0), (-40, 0, 0))))
    m.pose("strike", **sails(58, KiteFrame=((0, 0, 0.10), (0, 0, 0)), KiteBob=((0, 0, -0.62), (0, 0, 0)), KiteTail=((0, 0, 0), (-75, 0, 0))))
    # The bob is stuck, and the sails come down over it like a wet umbrella.
    m.pose("spent", **sails(-62, -74, KiteFrame=((0, 0, 0.0), (-9, 12, 0)), KiteBob=((0, 0, 0.18), (9, -12, 0)), KiteTail=((0, 0, 0), (55, 0, 0))))
    # The swoop: it rears with its sails spread flat and the bob slung forward, then lies down on the wind.
    m.pose("charge", **sails(-26, KiteFrame=((0, -0.35, 0.25), (38, 0, 0)), KiteBob=((0, 0.10, 0.10), (-14, 0, 0)), KiteTail=((0, 0, 0), (-30, 0, 0))))
    m.pose("rush", **sails(-20, None, 24, KiteFrame=((0, 0.35, 0), (-32, 0, 0)), KiteBob=((0, 0, 0.20), (-40, 0, 0)), KiteTail=((0, 0, 0), (44, 0, 0))))
    m.pose("work", **sails(12, 0, KiteFrame=((0, 0, 0.08), (0, 9, 0))))
    m.pose("off", **sails(-52, KiteFrame=((0, 0, 0), (-4, 5, 0))))
    m.pose("stumble", **sails(-54, -30, KiteFrame=((0, 0, 0), (10, 24, 0))))
    m.pose("hang", **sails(26, -12, KiteFrame=((0, 0, 0), (0, 10, 0)), KiteBob=((0, 0, 0.25), (0, -16, 0))))
    return m


# -- ballast crew ------------------------------------------------------------------------------

# How far the stone goes up, and where it hangs in front of the middle.
HOIST, STONE_Y = 2.02, 0.72


def ballast_heavy():
    """Sheerlegs on a sled with a dressed granite block in a sling. With the stone down nothing moves it. With
    the stone up under the head it stands on two poles, and that is when you push."""
    m = Machine("ballast_heavy")
    b = m.part("BallastSled", (0, -0.2, 0.2))
    top = Vector((0, 0.10, 4.16))
    for s in (-1, 1):
        b.beam((s * 1.42, -1.36, 0.16), (s * 1.42, 1.16, 0.16), 0.26, 0.28, "silver", ch=0.03)
        b.beam((s * 1.42, 1.12, 0.16), (s * 1.42, 1.48, 0.34), 0.26, 0.22, "silver", ch=0.03)
        foot = Vector((s * 1.40, -0.98, 0.34))
        head = top + Vector((s * 0.13, 0, 0.10))
        b.beam(foot, head, 0.23, 0.23, "silver", ch=0.04, up=(0, 1, 0))
        b.box((0.40, 0.44, 0.26), (s * 1.40, -0.98, 0.40), mat="cast", ch=0.03)
        for u in (0.36, 0.70):
            _lashing(b, foot.lerp(head, u), head - foot, 0.18, 0.26)
    b.beam((-1.42, -1.20, 0.34), (1.42, -1.20, 0.34), 0.28, 0.24, "silver", ch=0.03)
    # A tie between the legs, mended with a fish plate.
    lo, hi = Vector((-0.90, -0.52, 1.92)), Vector((0.90, -0.52, 1.92))
    b.beam(lo, hi, 0.15, 0.17, "silver")
    b.box((0.44, 0.22, 0.10), (0.24, -0.52, 1.92), mat="steel", ch=0.015)
    # The head: two cheeks and a sheave out in front, where the stone's rope comes down.
    for s in (-1, 1):
        b.plate([(-0.24, 3.98), (0.10, 3.98), (STONE_Y + 0.24, 4.10), (STONE_Y + 0.24, 4.36), (0.05, 4.46), (-0.24, 4.36)], 0.07, Matrix.Translation((s * 0.17, 0, 0)) @ SIDE, "painted", "graphite", 0.02, edge=0.03)
        b.number((s * 0.207, 0.34, 4.22), (s, 0, 0), 0.26)
    b.disc((0, STONE_Y - 0.05, 4.24), (1, 0, 0), 0.25, 0.16, _segs(20), "brass")
    b.rod((-0.26, STONE_Y - 0.05, 4.24), (0.26, STONE_Y - 0.05, 4.24), 0.05, 8, "steel")
    b.rod((-0.30, 0.02, 4.20), (0.30, 0.02, 4.20), 0.09, 10, "cast")
    # The rope stays where it is and the stone comes up round it.
    b.rod((0, STONE_Y, 4.24), (0, STONE_Y, 1.96), 0.055, 8, "rope")
    b.tube([(0, STONE_Y - 0.10, 4.48), (0, 0.0, 4.44), (0, -0.62, 2.70), (0, -1.02, 1.22)], 0.05, 7, "rope", steps=2)
    # Winch behind, and the eye the guy rope to the stake is made fast to.
    for s in (-1, 1):
        b.plate([(-1.46, 0.40), (-0.74, 0.40), (-0.92, 1.24), (-1.28, 1.24)], 0.08, Matrix.Translation((s * 0.86, 0, 0)) @ SIDE, "painted", "graphite", 0.02, edge=0.03)
        b.beam((s * 1.02, -1.10, 0.94), (s * 1.02, -1.42, 1.26), 0.08, 0.06, "cast")
        b.rod((s * 1.00, -1.42, 1.26), (s * 1.30, -1.42, 1.26), 0.05, 8, "silver")
    b.tube([(0, -1.34, 0.40), (0.17, -1.52, 0.42), (0, -1.68, 0.44), (-0.17, -1.52, 0.42), (0, -1.34, 0.40)], 0.05, 7, "steel", steps=3)
    b.tube([(0, 0.02, 4.44), (0, -1.50, 0.46)], 0.04, 6, "rope")
    m.socket("Guy", (0, -1.66, 0.44), "BallastSled", (0, -1, 0))
    _rope_end(b, [(0.42, -1.00, 1.28), (0.62, -0.62, 1.20), (0.70, -0.54, 0.70), (0.72, -0.44, 0.18)])
    d = m.part("BallastDrum", (0, -1.10, 0.94), "BallastSled")
    _wound(d, (-0.72, -1.10, 0.94), (0.72, -1.10, 0.94), 0.36, 0.06, 0.45)
    d.rod((-1.06, -1.10, 0.94), (1.06, -1.10, 0.94), 0.07, 10, "steel")
    m.lamp("BallastSled", (0, 0.42, 4.92), (0, 1, -0.22), 1.45, (0, 0.16, 4.44))
    # The tool.
    k = m.part("BallastStone", (0, STONE_Y, 0.8), "BallastSled")
    sx, sy, z0, z1 = 1.10, 0.62, 0.12, 1.42
    outline = [(-sx, z0 + 0.10), (-sx + 0.12, z0), (sx - 0.16, z0), (sx, z0 + 0.14), (sx - 0.03, z1 - 0.20), (sx - 0.22, z1), (-sx + 0.10, z1), (-sx, z1 - 0.12)]
    k.plate(outline, sy * 2, Matrix.Translation((0, STONE_Y, 0)) @ FRONT, "granite", 0, 0.05, edge=0.12)
    for x in (-0.62, 0.62):
        for y in (-1, 1):
            k.box((0.17, 0.035, z1 - z0 + 0.02), (x, STONE_Y + y * (sy + 0.012), (z0 + z1) / 2), mat="cast", ch=0.008)
        k.box((0.17, sy * 2 + 0.06, 0.035), (x, STONE_Y, z1 + 0.012), mat="cast", ch=0.008)
        k.box((0.17, sy * 2 + 0.06, 0.035), (x, STONE_Y, z0 - 0.012), mat="cast", ch=0.008)
        for y in (-1, 1):
            k.tube([(x, STONE_Y + y * sy * 0.86, z1 + 0.02), (x * 0.45, STONE_Y + y * sy * 0.36, z1 + 0.42), (0, STONE_Y, z1 + 0.66)], 0.05, 6, "rope")
    k.disc((0, STONE_Y, z1 + 0.68), (0, 0, 1), 0.13, 0.16, 12, "cast")
    # It wears an iron shoe where it strikes, with what it weighs in cream on the face that comes at you.
    deep, high = sy * 2 + 0.12, 0.84
    k.box((sx * 2 + 0.14, deep, high), (0, STONE_Y, 0.06 + high / 2), mat="painted", paint="indigo", ch=0.05, inset=0.09)
    for y in (-1, 1):
        k.rivets([(x * 0.33, STONE_Y + y * deep / 2, 0.06 + high - 0.10) for x in range(-3, 4)], (0, y, 0), 0.035, "steel")
    k.box((0.60, 0.03, 0.40), (0, STONE_Y + deep / 2 + 0.006, 0.42), mat="painted", paint="cream", ch=0.006)
    m.tools = ["Part_Stone"]
    m.breaks = [["Part_Stone", "BallastStone", 2.0], ["Part_Legs", "BallastSled", 1.2], ["Part_Drum", "BallastDrum", 0.7]]
    m.rolling = ["Part_Drum"]
    # A trestle on the cheeks of the winch, tied to the legs: behind the head, where the stone's rope never comes.
    m.crest("BallastSled", (0, -1.20, 3.30), [w for s in (-1, 1) for w in ([(s * 0.86, -1.10, 1.20), (s * 0.20, -1.36, 3.24)], [(s * 0.57, -0.28, 2.90), (s * 0.20, -0.98, 3.24)])])
    m.pose("rest")
    m.pose("notice", BallastStone=((0, 0, 0.24), (0, 0, 5)), BallastDrum=((0, 0, 0), (40, 0, 0)))
    m.pose("windup", BallastSled=((0, -0.05, 0.05), (4, 0, 0)), BallastStone=((0, 0, HOIST), (-4, 0, 0)), BallastDrum=((0, 0, 0), (170, 0, 0)))
    m.pose("strike", BallastStone=((0, 0, -0.10), (0, 0, 0)))
    # It lies crooked in its own dent, and the poles lean after it.
    m.pose("spent", BallastSled=((0, 0, 0), (0, 3, 0)), BallastStone=((0.03, 0, -0.07), (0, 6, 10)))
    m.pose("work", BallastStone=((0, 0, 0.45), (0, 0, -7)), BallastDrum=((0, 0, 0), (80, 0, 0)))
    m.pose("off", BallastStone=((0, 0, -0.10), (0, 0, 4)), BallastSled=((0, 0, 0), (-2, 0, 0)))
    m.pose("stumble", BallastSled=((0, 0, 0.30), (3, 11, 0)), BallastStone=((0.18, 0, 0.55), (0, -20, 12)))
    m.pose("hang", BallastSled=((0, 0, 0), (0, 10, 0)), BallastStone=((0.10, 0, 0.25), (0, -22, 8)))
    # The pull: it rears back into the guy rope with its nose off the ground, and hauls. Its heels stay down: the sled goes up
    # by what they would dig in, 1.16 sin a + 0.18 cos a - 0.20.
    m.pose("haul", BallastSled=((0, -0.30, 0.29), (17, 0, 0)), BallastStone=((0, 0, 0.62), (-17, 0, 0)), BallastDrum=((0, 0, 0), (-120, 0, 0)))
    m.pose("hauling", BallastSled=((0, -0.42, 0.41), (24, 0, 0)), BallastStone=((0, 0, 0.30), (-24, 0, 0)), BallastDrum=((0, 0, 0), (-290, 0, 0)))
    m.pose("brace", BallastSled=((0, -0.12, 0.22), (13, 0, 0)), BallastStone=((0, 0, 0.10), (-13, 0, 0)))
    return m


# -- gap net -----------------------------------------------------------------------------------

# The masthead the net's own ropes start from, above the feet.
MASTHEAD = 4.0
# The roll lies this far in front of the middle.
ROLL_Y = 0.46
# The yard's height at rest and hoisted, where it runs behind the mast, half its length, and the foot of the net.
YARD_LOW, YARD_HIGH, YARD_Y, YARD_X, NET_FOOT = 2.72, 5.36, -0.46, 1.62, 1.56
# The net under the yard hangs in this many folds. Hoisted they are one flat net.
FOLDS = 4
FOLD = (YARD_HIGH - 0.10 - NET_FOOT) / FOLDS
# The arms at the ends of the yard: how long, and how deep the net on each is.
ARM, ARM_NET = 1.22, 1.46


def _netting(part, x0, x1, low, top, y, cell=0.29):
    """Knotted rope on the slant between two sides, a foot and a head."""
    high = top - low
    middle, width = (x0 + x1) / 2, x1 - x0
    for i in range(int((width + high) / cell) + 1):
        x = -width / 2 - high + (i + 0.5) * cell
        # One rope leans right on its way up, its twin leans left.
        a, b = max(0.0, -width / 2 - x), min(high, width / 2 - x)
        if b - a < 0.05:
            continue
        for s in (-1, 1):
            part.beam((middle + s * (x + a), y + 0.012 * s, low + a), (middle + s * (x + b), y + 0.012 * s, low + b), 0.042, 0.042, "rope", ch=0.0, up=(0, 1, 0))


def gap_net():
    """Seine hauler: a fat roll of net on a bed at the edge, a mast, and behind it a yard that hauls the net up past
    the lamp and throws out an arm at each end. The big net's ropes run off the masthead, and a magneto puts the
    current on them."""
    m = Machine("gap_net")
    b = m.part("NetBed", (0, 0, 0.3))
    for y in (-0.62, 0.98):
        b.beam((-1.62, y, 0.15), (1.42, y, 0.15), 0.26, 0.26, "silver", ch=0.03)
    for x in (-1.46, 1.26):
        b.beam((x, -0.74, 0.34), (x, 1.10, 0.34), 0.22, 0.18, "silver")
        b.plate([(-0.20, 0.40), (1.04, 0.40), (0.82, 1.34), (0.60, 1.52), (0.28, 1.52), (0.06, 1.34)], 0.10, Matrix.Translation((x, 0, 0)) @ SIDE, "painted", "graphite", 0.025, holes=[circle(0.11, 10, (0.44, 0.66))], edge=0.03)
        b.disc((x, ROLL_Y, 1.10), (1, 0, 0), 0.17, 0.22, _segs(14), "cast")
    b.number((1.313, 0.22, 0.92), (1, 0, 0), 0.32)
    b.number((-1.513, 0.22, 0.92), (-1, 0, 0), 0.32)
    # Mast, and its shrouds in front, so that the net has the back to itself.
    b.beam((0, -0.24, 0.26), (0, -0.24, MASTHEAD + 0.16), 0.22, 0.22, "silver", ch=0.04)
    b.beam((-0.80, -0.36, 0.34), (0.80, -0.36, 0.34), 0.22, 0.20, "silver")
    for z in (1.90, 2.92):
        _lashing(b, (0, -0.24, z), (0, 0, 1), 0.165, 0.20)
        # The staples the yard's pole runs in.
        b.box((0.28, 0.34, 0.09), (0, -0.44, z + 0.24), mat="cast", ch=0.015)
    for x in (-1.46, 1.26):
        b.tube([(x, 1.02, 0.44), (0, -0.14, MASTHEAD - 0.06)], 0.032, 6, "rope")
    # Masthead: the two sheaves of the big net's ropes, on cream insulators.
    b.box((0.34, 0.44, 0.16), (0, -0.06, MASTHEAD + 0.16), mat="cast", ch=0.03)
    for s in (-1, 1):
        b.disc((s * 0.10, 0.02, MASTHEAD), (1, 0, 0), 0.20, 0.09, _segs(18), "brass")
        for i in range(3):
            b.disc((s * (0.26 + 0.10 * i), -0.02, MASTHEAD), (1, 0, 0), 0.15 - 0.025 * i, 0.055, _segs(14), "enamel", "cream", ch=0.02)
    b.rod((-0.56, -0.02, MASTHEAD), (0.56, -0.02, MASTHEAD), 0.035, 8, "steel")
    # Magneto on the right, its cable up the front of the mast.
    b.lathe([(0, 0.0), (0, 0.24), (0.06, 0.30), (0.52, 0.30), (0.58, 0.24), (0.58, 0)], (0.42, -0.66, 0.78), (1.42, -0.66, 0.78), _segs(18), "brass")
    b.box((0.46, 0.40, 0.18), (0.71, -0.66, 0.50), mat="cast", ch=0.02)
    b.tube([(0.58, -0.60, 1.06), (0.36, -0.34, 1.30), (0.15, -0.20, 1.86), (0.15, -0.20, 3.40), (0.26, -0.06, 3.88)], 0.036, 6, "rubber", steps=2)
    _rope_end(b, [(-0.12, -0.12, 2.00), (-0.34, -0.06, 1.90), (-0.40, -0.10, 1.72), (-0.38, -0.12, 1.40)])
    m.lamp("NetBed", (0, 0.12, 4.86), (0, 1, -0.24), 1.35, (0, -0.10, MASTHEAD + 0.24))
    r = m.part("NetRoll", (0, ROLL_Y, 1.10), "NetBed")
    r.rod((-1.62, ROLL_Y, 1.10), (1.42, ROLL_Y, 1.10), 0.075, 10, "steel")
    lumps = [(0, 0), (0, 0.40)]
    for i in range(7):
        lumps += [(0.10 + 0.34 * i, 0.56 + 0.05 * ((i * 5) % 3)), (0.27 + 0.34 * i, 0.50 + 0.03 * (i % 2))]
    r.lathe(lumps + [(2.46, 0.40), (2.46, 0)], (-1.33, ROLL_Y, 1.10), (1, ROLL_Y, 1.10), _segs(18), "rope", smooth=75, wear=0.3)
    for x in (-0.92, -0.10, 0.72):
        r.disc((x, ROLL_Y, 1.10), (1, 0, 0), 0.615, 0.10, _segs(18), "linen")
    # The yard on its pole. The pole stands beside the mast until it is hoisted. It is built hoisted, where the net is flat.
    a = m.part("NetYard", (0, YARD_Y, YARD_HIGH), "NetBed")
    a.beam((-YARD_X, YARD_Y, YARD_HIGH), (YARD_X, YARD_Y, YARD_HIGH), 0.19, 0.30, "painted", paint="indigo", ch=0.03)
    a.rod((0, YARD_Y - 0.02, YARD_HIGH - 2.30), (0, YARD_Y - 0.02, YARD_HIGH), 0.075, 9, "steel")
    a.box((0.36, 0.30, 0.42), (0, YARD_Y, YARD_HIGH), mat="cast", ch=0.03)
    part, top = a, YARD_HIGH - 0.10
    for i in range(FOLDS):
        n = m.part("NetFold%d" % (i + 1), (0, YARD_Y, top), part.name)
        _netting(n, -1.58, 1.58, top - FOLD, top, YARD_Y, 0.35)
        part, top = n, top - FOLD
    part.rod((-1.58, YARD_Y, top), (1.58, YARD_Y, top), 0.034, 6, "rope")
    # The arms hang down in front of the net, each with a net of its own on the inner side. Swung out, that hangs under them.
    front = YARD_Y + 0.13
    for side, s in (("L", -1), ("R", 1)):
        w = m.part("NetArm" + side, (s * YARD_X, front, YARD_HIGH), "NetYard")
        w.disc((s * YARD_X, front, YARD_HIGH), (0, 1, 0), 0.17, 0.12, _segs(14), "cast")
        w.beam((s * YARD_X, front, YARD_HIGH + 0.10), (s * YARD_X, front, YARD_HIGH - ARM), 0.22, 0.12, "painted", paint="indigo", ch=0.02, up=(0, 1, 0))
        for i in range(3):
            w.disc((s * YARD_X, front, YARD_HIGH - ARM - 0.05 - 0.08 * i), (0, 0, 1), 0.18 - 0.03 * i, 0.055, _segs(14), "enamel", "cream", ch=0.02)
        inner, outer = s * (YARD_X - ARM_NET), s * (YARD_X - 0.06)
        _netting(w, min(inner, outer), max(inner, outer), YARD_HIGH - ARM, YARD_HIGH + 0.02, front, 0.31)
        for z in (YARD_HIGH - ARM, YARD_HIGH + 0.02):
            w.rod((inner, front, z), (outer, front, z), 0.03, 5, "rope")
        w.rod((inner, front, YARD_HIGH - ARM), (inner, front, YARD_HIGH + 0.02), 0.03, 5, "rope")
    m.breaks = [["Part_Roll", "NetRoll", 1.2], ["Part_Bed", "NetBed", 1.4], ["Part_Yard", "NetYard", 0.7]]
    m.rolling, m.tools = ["Part_Roll"], ["Part_Yard"]

    def hoisted(up, arms, left=None, yard=0, **more):
        """The yard at this height above its rest and its arms swung out this far. The net under it lies in folds
        as deep as it is slack."""
        room = YARD_LOW + up - 0.10 - NET_FOOT
        fold = math.degrees(math.acos(max(0.0, min(1.0, room / (FOLDS * FOLD)))))
        folds = {"NetFold%d" % (i + 1): ((0, 0, 0), (-fold if i == 0 else fold * 2 * (1 if i % 2 else -1), 0, 0)) for i in range(FOLDS)}
        return {**folds, "NetYard": ((0, 0, YARD_LOW + up - YARD_HIGH), (0, yard, 0)), "NetArmR": ((0, 0, 0), (0, -arms, 0)), "NetArmL": ((0, 0, 0), (0, arms if left is None else left, 0)), **more}

    high = YARD_HIGH - YARD_LOW
    m.crest("NetBed", (0, 1.10, 2.55), [[(s * 0.08, -0.16, 2.50), (s * 0.20, 1.34, 2.49)] for s in (-1, 1)] + [[(0, -0.16, 1.80), (0, 1.00, 2.49)]])
    m.pose("rest", **hoisted(0.0, 0))
    m.pose("notice", **hoisted(0.25, 14, NetRoll=((0, 0, 0), (30, 0, 0))))
    m.pose("windup", **hoisted(high, 99, NetRoll=((0, 0, 0), (170, 0, 0))))
    m.pose("strike", **hoisted(high - 0.10, 78, NetBed=((0, 0.04, 0), (-4, 0, 0)), NetRoll=((0, 0, 0), (130, 0, 0))))
    m.pose("spent", **hoisted(-0.10, 8, 30, 11))
    m.pose("work", **hoisted(0.40, 0, NetRoll=((0, 0, 0), (90, 0, 0))))
    m.pose("off", **hoisted(-0.30, 0))
    m.pose("stumble", **hoisted(0.0, 34, 6, -14, NetBed=((0, 0, 0.05), (5, 8, 0))))
    m.pose("hang", **hoisted(0.15, 40, 12, -16, NetBed=((0, 0, 0), (0, 10, 0))))
    return m


def ballast_stake():
    """What the ballast crew ties itself to, eye towards the crew, and 0.6 m of the rope between them: the game lays as many pieces as it takes."""
    m = Machine("ballast_stake")
    p = m.part("Stake")
    foot, head = Vector((0, 0.09, -0.45)), Vector((0, -0.13, 0.94))
    way = (head - foot).normalized()
    p.beam(foot, head, 0.20, 0.20, "timber", ch=0.045, up=(0, 1, 0))
    p.disc(head - way * 0.06, way, 0.145, 0.10, 12, "cast")
    p.disc(head + way * 0.01, way, 0.125, 0.05, 12, "timber")
    p.beam(foot.lerp(head, 0.74), foot.lerp(head, 0.88), 0.212, 0.212, "painted", "cream", ch=0.045, up=(0, 1, 0))
    _lashing(p, foot.lerp(head, 0.62), way, 0.155, 0.20)
    eye = Vector((0, 0.14, 0.50))
    p.rod(eye - Vector((0, 0.16, 0)), eye, 0.03, 8, "steel")
    p.tube([eye + Vector((0, 0.07 + 0.07 * math.cos(a), 0.07 * math.sin(a))) for a in [math.tau * i / 10 for i in range(11)]], 0.02, 6, "steel")
    _rope_end(p, [(0.13, 0.05, 0.44), (0.20, 0.08, 0.26), (0.19, 0.14, 0.05)], 0.028)
    r = m.part("GuyRope")
    r.tube([(0, 0, 0), (0, 0, 0.6)], 0.045, 8, "rope")
    return m


ALL = {f.__name__: f for f in (line_cutter, anchor_crew, kite_drone, ballast_heavy, gap_net)}
