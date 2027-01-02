"""World 3 (the sky islands) crew machines. Rigging yard and balloon field: spruce spars, sailcloth,
hemp, winch iron. Sails wear the Fleet's petrol in broad panels, so they read against a pale sky and
against dark rock. No red outside the warning lamp.
"""
import math

from mathutils import Euler, Matrix, Vector

import kit
from kit import Machine, circle, frame


def _sail(part, corners, belly=(0, 0, 0), across=4, along=2, mat="canvas", paint=0, thick=0.025):
    """A cloth between four corners a, b, c, d, filled by the wind towards belly. It has two sides."""
    a, b, c, d = (Vector(p) for p in corners)
    belly = Vector(belly)
    nu, nv = (1, 1) if kit.COARSE else (across, along)
    flat = (b - a).cross(d - a).normalized()

    def spot(u, v):
        return a.lerp(b, u).lerp(d.lerp(c, u), v) + belly * (math.sin(math.pi * u) * (0.45 + 0.55 * math.sin(math.pi * v)))

    def lean(u, v):
        e = 0.02
        n = (spot(u + e, v) - spot(u - e, v)).cross(spot(u, v + e) - spot(u, v - e))
        return n.normalized() if n.length > 1e-9 else flat

    for i in range(nu):
        for j in range(nv):
            uv = [(i / nu, j / nv), ((i + 1) / nu, j / nv), ((i + 1) / nu, (j + 1) / nv), (i / nu, (j + 1) / nv)]
            n = [lean(*p) for p in uv]
            wear = [0.6 if p[1] in (0.0, 1.0) else 0.1 for p in uv]
            part.face([spot(*p) + k * thick / 2 for p, k in zip(uv, n)], mat, paint, wear, n)
            part.face([spot(*p) - k * thick / 2 for p, k in zip(reversed(uv), reversed(n))], mat, paint, wear[::-1], [-k for k in reversed(n)])


def _saw(teeth, outer, inner):
    """The outline of a cutter: every tooth leans the way it turns."""
    ring = []
    for i in range(teeth):
        for share, r in ((0.0, inner), (0.62, outer), (0.80, outer * 0.985)):
            g = math.tau * (i + share) / teeth
            ring.append((r * math.cos(g), r * math.sin(g)))
    return ring


def line_cutter():
    """The rope yard's cutter on a gun carriage. It lays its arm forward with the disc flat. Then the arm goes over
    backwards and the whole disc turns its face to you, turning. It throws from the top of the swing."""
    m = Machine("line_cutter")
    b = m.part("CutterCarriage", (0, 0, 0.60))
    # Two cheeks on an axle, and a split trail with its spade in the ground.
    b.rod((-0.92, 0, 0.60), (0.92, 0, 0.60), 0.07, 10, "steel")
    for s in (-1, 1):
        cheek = [(-0.46, 0.44), (0.46, 0.44), (0.72, 0.78), (0.66, 1.18), (0.22, 1.36), (0.12, 1.74), (-0.24, 1.74), (-0.42, 1.20)]
        b.plate(cheek, 0.10, Matrix(((0, 0, 1, s * 0.46), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1))), "painted", "petrol", 0.02,
                holes=() if kit.COARSE else [circle(0.13, 10, (-0.10, 0.92))], edge=0.04)
        b.beam((s * 0.40, -0.25, 0.62), (s * 0.13, -1.12, 0.20), 0.15, 0.17, "timber")
        b.box((0.19, 0.10, 0.21), (s * 0.27, -0.68, 0.41), (26, 0, s * 16), "cast")
        b.disc((s * 0.53, -0.06, 1.55), (1, 0, 0), 0.17, 0.07, 14, "brass")
        b.nut((s * 0.565, -0.06, 1.55), (s, 0, 0), 0.07, 0.05)
        b.rivets([(s * 0.512, y, z) for y, z in ((-0.36, 0.52), (0.40, 0.52), (0.60, 0.80), (0.56, 1.10), (0.14, 1.32), (-0.34, 1.16))], (s, 0, 0), 0.03, "steel")
    b.box((0.48, 0.10, 0.36), (0, -1.14, 0.20), (-14, 0, 0), "cast")
    b.box((0.84, 0.10, 0.20), (0, -0.40, 0.70), mat="cast")
    b.box((0.84, 0.14, 0.12), (0, 0.44, 0.46), mat="timber")
    # Spare discs, one behind the other on a peg at its back: from behind one knows what it throws.
    b.rod((0, -0.36, 1.10), (0, -0.66, 1.10), 0.06, 8, "steel")
    for y, r in ((-0.52, 0.40), (-0.62, 0.40)):
        b.plate(_saw(9, r, r * 0.84), 0.035, frame((0, y - 0.01, 1.10), (0, y + 0.01, 1.10))[0], "steel", 0, 0.008, edge=0.02)
    b.lathe([(0, 0), (0, 0.27), (0.02, 0.25), (0.02, 0)], (0, -0.635, 1.10), (0, -1.6, 1.10), 16, "painted", "cream")
    b.number((0, -0.658, 1.10), (0, -1, 0), 0.28)
    # The cloth it was cut from, rolled and lashed across the front of its trail.
    b.rod((-0.42, -0.62, 0.66), (0.42, -0.62, 0.66), 0.13, 10, "canvas")
    for x in (-0.24, 0.24):
        b.disc((x, -0.62, 0.66), (1, 0, 0), 0.142, 0.06, 10, "rope")
    for s in (-1, 1):
        b.number((s * 0.513, 0.36, 0.98), (s, 0, 0), 0.30)
    b.grease((0, -0.06, 1.55), 0.5)
    for name, s in (("WheelL", -1), ("WheelR", 1)):
        w = m.part(name, (s * 0.80, 0, 0.60), "CutterCarriage")
        w.spoked((s * 0.80, 0, 0.60), (1, 0, 0), 0.60, 0.15, 8, "timber", tyre="cast", hub=0.13, rim=0.09, segs=20)
        w.disc((s * 0.88, 0, 0.60), (1, 0, 0), 0.12, 0.10, 12, "cast")
        m.roll(name, 0.60)
    # The line it has already cut, wound up in front.
    d = m.part("CutterDrum", (0, 0.32, 0.90), "CutterCarriage")
    for s in (-1, 1):
        d.disc((s * 0.355, 0.32, 0.90), (1, 0, 0), 0.47, 0.05, 20, "painted", "cream")
    coils = 7
    wound = [(0, 0)]
    for i in range(coils):
        wound += [(0.66 * i / coils, 0.35), (0.66 * (i + 0.5) / coils, 0.40)]
    d.lathe(wound + [(0.66, 0.35), (0.66, 0)], (-0.33, 0.32, 0.90), (1, 0.32, 0.90), 18, "rope", smooth=70)
    m.roll("CutterDrum", 0.60)

    # The arm stands up here: that is how it stands as it lets go.
    a = m.part("CutterArm", (0, -0.06, 1.55), "CutterCarriage")
    a.rod((-0.50, -0.06, 1.55), (0.50, -0.06, 1.55), 0.075, 10, "steel")
    for s in (-1, 1):
        a.beam((s * 0.27, -0.06, 1.40), (s * 0.09, -0.06, 3.12), 0.11, 0.17, "timber")
        a.box((0.14, 0.21, 0.12), (s * 0.245, -0.06, 1.64), mat="cast")
    for z, w in ((1.95, 0.44), (2.35, 0.36), (2.75, 0.28)):
        a.box((w, 0.20, 0.08), (0, -0.06, z), mat="cast", ch=0.012)
    a.rod((0, -0.06, 3.0), (0, -0.06, 3.27), 0.10, 10, "cast")
    # The ratchet it is wound up on.
    a.plate(_saw(10, 0.33, 0.28), 0.07, Matrix(((0, 0, 1, 0.36), (1, 0, 0, -0.06), (0, 1, 0, 1.55), (0, 0, 0, 1))), "steel", 0, 0.008, edge=0.012)
    a.tube([(-0.16, 0.05, 1.9), (-0.10, 0.10, 2.4), (-0.02, 0.06, 2.95)], 0.03, 6, "rope", steps=3)

    c = m.part("CutterDisc", (0, -0.06, 3.30), "CutterArm")
    c.plate(_saw(12, 0.98, 0.82), 0.05, Matrix.Translation((0, -0.06, 3.30)), "steel", 0, 0.012, edge=0.05)
    for z, up in ((3.325, 1), (3.275, -1)):
        c.lathe([(0, 0.76), (0.03, 0.74), (0.03, 0.56), (0, 0.54)], (0, -0.06, z), (0, -0.06, z + up), 24, "painted", "cream", wear=0.3)
        c.lathe([(0, 0.54), (0.03, 0.52), (0.07, 0.18), (0.07, 0)], (0, -0.06, z), (0, -0.06, z + up), 20, "painted", "petrol")
        # Three dark slots break the ring, so that one sees it turn.
        for i in range(3):
            g = math.tau * i / 3
            with c.at((0, -0.06, z + up * 0.03), (0, 0, math.degrees(g))):
                c.box((0.24, 0.20, 0.03), (0.65, 0, 0), mat="cast", ch=0.005)
    c.rod((0, -0.06, 3.18), (0, -0.06, 3.42), 0.12, 6, "cast")
    m.lamp("CutterCarriage", (-0.62, 0.42, 1.98), (0, 1, -0.05), 1.45, (-0.50, 0.28, 1.12))
    m.socket("Muzzle", (0, -0.06, 3.30), "CutterArm", (0, 1, 0))
    m.socket("Exhaust", (0.30, -0.40, 1.30), "CutterCarriage", (0, -0.3, 1))

    m.load = "CutterDisc"
    m.look.append(["load", "CutterDisc", 0.5])
    m.breaks = [["Part_Carriage", "CutterCarriage", 1.4], ["Part_Arm", "CutterArm", 0.8], ["Part_Drum", "CutterDrum", 0.7], ["Part_WheelL", "WheelL", 0.4], ["Part_WheelR", "WheelR", 0.4]]
    m.rolling, m.tools = ["Part_Drum", "Part_WheelL", "Part_WheelR"], ["Part_Arm"]

    m.pose("rest", CutterArm=((0, 0, 0), (-44, 0, 0)), CutterDisc=((0, 0, 0), (34, 0, 0)))
    m.pose("notice", CutterArm=((0, 0, 0), (-30, 0, 0)), CutterDisc=((0, 0, 0), (42, 0, 0)))
    m.pose("windup", CutterCarriage=((0, -0.06, 0), (5, 0, 0)), CutterArm=((0, 0, 0), (34, 0, 0)), CutterDisc=((0, 0, 0), (46, 0, 0)))
    m.pose("release", CutterArm=((0, 0, 0), (0, 0, 0)), CutterDisc=((0, 0, 0), (0, 0, 0)))
    m.pose("strike", CutterCarriage=((0, 0.10, 0), (-5, 0, 0)), CutterArm=((0, 0, 0), (-66, 0, 0)))
    m.pose("spent", CutterCarriage=((0, 0.06, 0), (-7, 0, 6)), CutterArm=((0, 0, 0), (-92, 0, 0)), CutterDisc=((0, 0, 0), (60, 0, 0)))
    m.pose("work", CutterArm=((0, 0, 0), (-58, 0, 0)), CutterDisc=((0, 0, 0), (58, 0, 0)))
    m.pose("off", CutterArm=((0, 0, 0), (-104, 0, 0)), CutterDisc=((0, 0, 0), (30, 0, 0)))
    m.pose("crouch", CutterCarriage=((0.06, 0, 0), (0, 6, 0)), CutterArm=((0, 0, 0), (-78, 0, 0)), CutterDisc=((0, 0, 0), (70, 0, 0)))
    m.pose("stumble", CutterCarriage=((0, 0.06, 0.06), (-10, -12, 10)), CutterArm=((0, 0, 0), (-20, 0, 0)), CutterDisc=((0, 0, 0), (10, 20, 0)))
    m.pose("wave", CutterCarriage=((0, 0, 0), (0, 0, 14)), CutterArm=((0, 0, 0), (-12, 0, 0)), CutterDisc=((0, 0, 0), (60, 0, 0)))
    m.pose("brace", CutterCarriage=((0, -0.10, 0), (4, 0, 0)), CutterArm=((0, 0, 0), (-70, 0, 0)), CutterDisc=((0, 0, 0), (70, 0, 0)))
    m.pose("gather", CutterCarriage=((0, 0, 0), (-4, 0, 0)), CutterArm=((0, 0, 0), (-62, 0, 0)), CutterDisc=((0, 0, 0), (60, 0, 0)))
    m.pose("hang", CutterCarriage=((0, 0, 0), (0, 0, -10)), CutterArm=((0, 0, 0), (-30, 0, 0)), CutterDisc=((0, 0, 0), (30, 26, 0)))
    m.pose("lean", CutterCarriage=((0.16, 0, 0), (0, 20, 0)), CutterArm=((0, 0, 0), (-50, 0, 0)), CutterDisc=((0, 0, 0), (40, 0, 0)))
    m.pose("hop", CutterCarriage=((0, 0, 0.16), (8, 6, 0)), CutterArm=((0, 0, 0), (-64, 0, 0)), CutterDisc=((0, 0, 0), (60, 0, 0)))
    m.pose("open", CutterCarriage=((-0.05, 0, 0), (-6, -10, 8)), CutterArm=((0, 0, 0), (-88, 0, 0)), CutterDisc=((0, 0, 0), (40, 0, 0)))
    m.pose("dragged", CutterCarriage=((0, -0.10, 0.10), (-16, 0, 0)), CutterArm=((0, 0, 0), (-70, 0, 0)), CutterDisc=((0, 0, 0), (30, 0, 0)))
    return m


def _cell(p, half, y0, y1, low, high, dark):
    """One box of a box kite: a top cloth, a bottom cloth and two sides, on four spars."""
    top, side = ("painted", "petrol") if dark else ("canvas", 0), ("canvas", 0) if dark else ("painted", "petrol")
    _sail(p, [(-half, y0, high), (half, y0, high), (half, y1, high), (-half, y1, high)], (0, 0, 0.09), 5, 2, *top)
    _sail(p, [(-half, y0, low), (half, y0, low), (half, y1, low), (-half, y1, low)], (0, 0, 0.09), 5, 2, *top)
    for s in (-1, 1):
        _sail(p, [(s * half, y0, low), (s * half, y1, low), (s * half, y1, high), (s * half, y0, high)], (s * 0.04, 0, 0), 2, 2, *side)
    for y in (y0, y1):
        for z in (low, high):
            p.rod((-half, y, z), (half, y, z), 0.035, 6, "timber")


def kite_drone():
    """A man-lifting kite that nobody rides any more: two sail boxes on spruce, bat wings, and under it a
    basket with a boarding iron. Its wings go up like a cat's back before it drops."""
    m = Machine("kite_drone")
    b = m.part("KiteBasket", (0, 0, 1.0))
    # Woven basket with a padded rim.
    b.lathe([(0, 0), (0, 0.30), (0.05, 0.36), (0.20, 0.40), (0.52, 0.46), (0.56, 0.46), (0.56, 0)], (0, -0.12, 0.42), None, 14, "rope", smooth=50)
    b.lathe([(0, 0.40), (0, 0.50), (0.05, 0.53), (0.10, 0.50), (0.10, 0.40)], (0, -0.12, 0.92), None, 16, "painted", "cream", smooth=60)
    for z, r in ((0.60, 0.415), (0.80, 0.455)):
        b.disc((0, -0.12, z), (0, 0, 1), r + 0.02, 0.05, 14, "painted", "petrol", bore=r - 0.03)
    if not kit.COARSE:
        b.number((0, -0.59, 0.71), (0, -1, 0), 0.26)
    b.disc((0, -0.12, 0.40), (0, 0, 1), 0.30, 0.08, 12, "cast")
    b.lathe([(0, 0.10), (0.30, 0.10), (0.34, 0.14), (0.42, 0.14), (0.42, 0.06)], (0, -0.12, 0.98), None, 10, "brass")
    m.socket("Exhaust", (0, -0.12, 1.42), "KiteBasket", (0, 0, 1))
    m.lamp("KiteBasket", (0, 0.72, 1.02), (0, 1, -0.22), 1.45, (0, 0.30, 0.86))
    # The boarding iron: it points where it will come down.
    t = m.part("KiteIron", (0, 0.10, 0.52), "KiteBasket")
    t.rod((0, 0.02, 0.60), (0, 0.44, 0.20), 0.075, 8, "steel")
    t.lathe([(0, 0.09), (0.03, 0.17), (0.12, 0.16), (0.36, 0.0)], (0, 0.42, 0.23), (0, 0.84, -0.17), 8, "steel", wear=0.9)
    m1 = frame((0, 0.30, 0.34), (0, 0.72, -0.06))[0]
    for i in range(3):
        with t.on(Matrix.Translation((0, 0.36, 0.28)) @ m1.to_3x3().to_4x4() @ Matrix.Rotation(math.tau * i / 3 + 0.5, 4, "Z")):
            t.beam((0.05, 0, 0.12), (0.30, 0, -0.10), 0.06, 0.10, "steel", ch=0.01)

    f = m.part("KiteFrame", (0, -0.10, 1.75), "KiteBasket")
    low, high = 1.62, 2.46
    for s in (-1, 1):
        for z in (low, high):
            f.rod((s * 0.72, 1.06, z), (s * 0.58, -1.62, z), 0.04, 6, "timber")
        for y, w in ((0.92, 0.72), (0.10, 0.67), (-0.86, 0.62), (-1.52, 0.585)):
            f.rod((s * w, y, low - 0.05), (s * w, y, high + 0.05), 0.035, 6, "timber")
        # Rigging down to the basket.
        for y in (0.80, -0.80):
            f.rod((s * 0.64, y, low), (s * 0.40, -0.12 + 0.18 * (1 if y > 0 else -1), 0.98), 0.028, 5, "rope")
        with f.detail():
            f.rod((s * 0.67, 0.10, low), (s * 0.62, -0.86, high), 0.012, 4, "steel")
            f.rod((s * 0.67, 0.10, high), (s * 0.62, -0.86, low), 0.012, 4, "steel")
    _cell(f, 0.71, 0.10, 0.92, low, high, True)
    _cell(f, 0.60, -1.52, -0.86, low, high, False)
    for y in (0.92, 0.10, -0.86, -1.52):
        w = 0.72 if y > 0 else 0.60
        r = 0.032 if y < -1 else 0.022  # The last pair carries the tail.
        f.rod((-w, y, low), (w, y, high), r, 5, "timber")
        f.rod((-w, y, high), (w, y, low), r, 5, "timber")
    for s in (-1, 1):
        f.number((s * (0.735 if kit.COARSE else 0.765), 0.51, 2.04), (s, 0, 0), 0.42)

    # Bat wings: a spar along the front, three ribs, and cloth cut in scallops between them.
    for side, s in (("L", -1), ("R", 1)):
        w = m.part("KiteWing" + side, (s * 0.72, 0.62, high), "KiteFrame")
        root = Vector((s * 0.72, 0.0, high))
        front = [Vector((s * 0.72, 0.92, high)), Vector((s * 1.40, 1.02, high + 0.24)), Vector((s * 2.02, 0.80, high + 0.36)), Vector((s * 2.52, 0.34, high + 0.38))]
        ends = [Vector((s * 0.72, 0.0, high)), Vector((s * 1.34, -0.30, high + 0.18)), Vector((s * 1.98, -0.34, high + 0.30)), front[3] + Vector((0, -0.10, 0))]
        w.tube(front, 0.045, 7, "timber", steps=2)
        for i in range(3):
            # The hem hangs in between two ribs.
            notch = (ends[i] + ends[i + 1]) / 2 + Vector((0, 0.20, 0.03))
            mid = (front[i] + front[i + 1]) / 2
            cloth = ("painted", "petrol") if i % 2 else ("canvas", 0)
            for quad in ([ends[i], notch, mid, front[i]], [notch, ends[i + 1], front[i + 1], mid]):
                quad = quad if s > 0 else quad[::-1]
                _sail(w, quad, (0, 0, 0.05), 2, 2, *cloth)
        for i in (0, 1, 2):
            w.rod(front[i], ends[i] + Vector((0, -0.05, 0)), 0.030, 6, "timber", r2=0.02)
        w.disc(front[0], (0, 1, 0), 0.09, 0.14, 10, "brass")
        # A brace from the lower spar holds it out.
        w.rod((s * 0.74, 0.85, high - 0.10), front[1] + Vector((0, 0, -0.03)), 0.02, 5, "steel")

    # Bows on a line. They follow it round every bend.
    up = "KiteFrame"
    at = Vector((0, -1.52, (low + high) / 2))  # Where the rear spars cross.
    for i in range(3):
        name = "KiteTail%d" % i
        z = m.part(name, at, up)
        end = at + Vector((0, -0.78, -0.13))
        z.rod(at, end, 0.032, 5, "rope")  # Under 3 cm the far mesh would drop it and leave the bows in the air.
        size = 0.34 - 0.05 * i
        for s in (-1, 1):
            quad = [end + Vector((0, 0.05, 0.0)), end + Vector((s * size, 0.16, 0.06)), end + Vector((s * size, -0.16, -0.06)), end + Vector((0, -0.05, 0.0))]
            _sail(z, quad if s < 0 else quad[::-1], (0, 0, 0.04), 2, 1, *(("canvas", 0) if i % 2 else ("painted", "cream")))
        z.disc(end, (0, 1, 0), 0.05, 0.10, 8, "rope")
        at, up = end, name

    m.breaks = [["Part_Sails", "KiteFrame", 1.2], ["Part_Basket", "KiteBasket", 1.0], ["Part_WingL", "KiteWingL", 0.4], ["Part_WingR", "KiteWingR", 0.4], ["Part_Iron", "KiteIron", 0.6]]
    m.rolling, m.tools = ["Part_Basket"], ["Part_Iron"]

    # A kite flies nose up, and so shows its sails to whoever stands before it.
    m.pose("rest", KiteFrame=((0, 0, 0), (17, 0, 0)))
    m.pose("notice", KiteBasket=((0, 0, 0.10), (6, 0, 0)), KiteFrame=((0, 0, 0), (20, 0, 0)), KiteWingL=((0, 0, 0), (0, 14, 0)), KiteWingR=((0, 0, 0), (0, -14, 0)))
    # It backs up on the wind, nose high, wings up with their cloth to the front, and the iron comes forward.
    m.pose("windup", KiteBasket=((0, -0.25, 0.30), (20, 0, 0)), KiteFrame=((0, 0, 0), (14, 0, 0)), KiteIron=((0, 0.18, -0.10), (10, 0, 0)),
           KiteWingL=((0, 0, 0), (0, 66, 50)), KiteWingR=((0, 0, 0), (0, -66, -50)),
           KiteTail0=((0, 0, 0), (-30, 0, 0)), KiteTail1=((0, 0, 0), (-26, 0, 0)), KiteTail2=((0, 0, 0), (-20, 0, 0)))
    # Nose down, wings laid back along the boxes: a dart. The lamp stays up, or its own hood hides the red.
    m.pose("strike", KiteBasket=((0, 0.20, 0), (-42, 0, 0)), KiteFrame=((0, 0, 0), (-6, 0, 0)), KiteIron=((0, 0.30, -0.24), (0, 0, 0)),
           Look=((0, 0, 0), (42, 0, 0)),
           KiteWingL=((0, 0, 0), (0, -14, 56)), KiteWingR=((0, 0, 0), (0, 14, -56)),
           KiteTail0=((0, 0, 0), (14, 0, 0)), KiteTail1=((0, 0, 0), (12, 0, 0)))
    m.pose("spent", KiteBasket=((0, 0, -0.05), (-8, 10, 0)), KiteFrame=((0, 0, 0), (8, 8, 0)), KiteIron=((0, 0, 0), (-24, 0, 0)),
           KiteWingL=((0, 0, 0), (0, -46, 0)), KiteWingR=((0, 0, 0), (0, 34, 0)),
           KiteTail0=((0, 0, 0), (36, 0, 10)), KiteTail1=((0, 0, 0), (26, 0, -14)))
    m.pose("work", KiteWingL=((0, 0, 0), (0, 10, 0)), KiteWingR=((0, 0, 0), (0, -10, 0)), KiteIron=((0, 0, 0), (-14, 0, 0)), KiteFrame=((0, 0, 0), (10, 0, 0)))
    m.pose("off", KiteFrame=((0, -0.10, -0.12), (12, 14, 0)), KiteWingL=((0, 0, 0), (0, -58, 0)), KiteWingR=((0, 0, 0), (0, 62, 0)), KiteTail0=((0, 0, 0), (50, 0, 0)))
    m.pose("crouch", KiteBasket=((0.10, 0, -0.10), (0, 12, 0)), KiteWingL=((0, 0, 0), (0, 34, 0)), KiteWingR=((0, 0, 0), (0, -34, 0)))
    m.pose("stumble", KiteBasket=((0, 0, 0), (-16, -24, 14)), KiteWingL=((0, 0, 0), (0, -30, 0)), KiteWingR=((0, 0, 0), (0, -40, 0)))
    m.pose("wave", KiteBasket=((0, 0, 0), (0, 16, 0)), KiteWingL=((0, 0, 0), (0, 24, 0)), KiteWingR=((0, 0, 0), (0, -6, 0)))
    m.pose("brace", KiteBasket=((0, -0.10, 0), (12, 0, 0)), KiteWingL=((0, 0, 0), (0, 20, 0)), KiteWingR=((0, 0, 0), (0, -20, 0)))
    m.pose("gather", KiteBasket=((0, 0, -0.14), (-12, 0, 0)), KiteWingL=((0, 0, 0), (0, -16, 0)), KiteWingR=((0, 0, 0), (0, 16, 0)))
    m.pose("hang", KiteBasket=((0, 0, 0), (0, 0, -12)), KiteWingL=((0, 0, 0), (0, 44, 0)), KiteWingR=((0, 0, 0), (0, 30, 0)), KiteTail0=((0, 0, 0), (30, 0, 24)))
    m.pose("lean", KiteBasket=((0.20, 0, 0), (0, 30, 0)), KiteWingL=((0, 0, 0), (0, 10, 0)), KiteWingR=((0, 0, 0), (0, -30, 0)))
    m.pose("hop", KiteBasket=((0, 0, 0.20), (12, 8, 0)), KiteWingL=((0, 0, 0), (0, -34, 0)), KiteWingR=((0, 0, 0), (0, 34, 0)))
    m.pose("open", KiteBasket=((0, 0, 0), (-10, -20, 10)), KiteWingL=((0, 0, 0), (0, -40, 0)), KiteWingR=((0, 0, 0), (0, -30, 0)))
    m.pose("dragged", KiteBasket=((0, -0.10, 0.10), (-24, 0, 0)), KiteWingL=((0, 0, 0), (0, 10, 40)), KiteWingR=((0, 0, 0), (0, -10, -40)))
    return m


def _link(p, at, along, flat, long=0.30, wide=0.17, r=0.040):
    """One link of chain, welded shut. `flat` is the side it lies on: the next one stands on edge."""
    at, u, n = Vector(at), Vector(along).normalized(), Vector(flat).normalized()
    v = n.cross(u)
    ring = [(0.5, 0.25), (0.5, -0.25), (0.22, -0.5), (-0.22, -0.5), (-0.5, -0.25), (-0.5, 0.25), (-0.22, 0.5), (0.22, 0.5)]
    p.tube([at + u * a * long + v * b * wide for a, b in ring], r, 4, "cast", close=True, wear=0.45)


def _chain(p, points, pitch=0.215, **size):
    """Links from point to point, each turned a quarter against the last."""
    points = [Vector(q) for q in points]
    k, left = 0, 0.0
    for a, b in zip(points, points[1:]):
        way, length = (b - a).normalized(), (b - a).length
        side = way.cross(Vector((0, 0, 1)) if abs(way.z) < 0.9 else Vector((0, 1, 0))).normalized()
        while left <= length:
            _link(p, a + way * left, way, side if k % 2 else way.cross(side), **size)
            k, left = k + 1, left + pitch
        left -= length


def anchor_crew():
    """A deck winch that throws its anchor: a low round carriage, and one mast that heels to its right with the anchor
    hanging at its side. It hauls the mast upright and whirls the anchor over its head like a hammer, then the mast
    whips over and lets it go down the lane. Then it winds it home, pull by pull.

    Numbers. Size: 2.3 m wide and 1.2 m high to the deck, mast head 4 m up; an anchor of 1.7 m, 1.5 m over its
    flukes, about 500 kg (estimate). Seconds and degrees of the blow:
      wind-up  1.0 s       mast from 30 right to upright in five pulls, 10 back; the anchor goes round 540, slow at
                           first, and passes 27 m/s at the end, as a thrown hammer does
      strike   0.06 s      mast to 70 forward, the carriage dives 7 and slides 0.12 m
      flight   0.4 s       18 m of lane at 45 m/s
      haul     1.3 s       five pulls: mast between 60 and 38 forward, the drum turns as fast as the chain comes in
      recovery 0.6 + 0.75  thrown back 6, then upright and over to its right, the anchor swings out under it
    What it can never do: the mast has one step and goes 75 forward, 20 back, 35 to a side. Chain only pulls."""
    m = Machine("anchor_crew")
    b = m.part("AnchorDeck", (0, 0, 0.45))
    # A round iron deck, like the bed of a gun turret, with a bulwark in plates.
    b.lathe([(0, 0), (0, 0.72), (0.10, 0.78), (0.20, 0.80), (0.28, 1.11), (0.34, 1.13), (0.37, 1.10)], (0, 0, 0.18), None, 18, "cast")
    b.lathe([(0, 1.10), (0.02, 1.13), (0.40, 1.07), (0.42, 1.10), (0.49, 1.10), (0.52, 1.05), (0.52, 0.92), (0.40, 0.90), (0.40, 0)], (0, 0, 0.54), None, 18, "painted", "petrol", smooth=20)
    for i in range(10):
        g = math.tau * (i + 0.5) / 10
        c, s = math.cos(g), math.sin(g)
        if s < -0.8:
            continue
        b.beam((1.13 * c, 1.13 * s, 0.54), (1.085 * c, 1.085 * s, 0.98), 0.11, 0.06, "cast", ch=0.0, up=(c, s, 0))
    b.box((0.62, 0.09, 0.40), (0, 1.10, 0.76), (-6, 0, 0), "painted", "cream", ch=0.015)
    b.number((0, 1.152, 0.765), (0, 1, 0.1), 0.32)
    # Its own chain lies round it in swags.
    for s in (-1, 1):
        _chain(b, [(s * 0.42, 1.07, 0.93), (s * 0.56, 0.92, 0.72), (s * 0.79, 0.73, 0.70), (s * 1.02, 0.46, 0.93)], 0.24, long=0.33, r=0.040)
    for s in (-1, 1):
        b.box((0.14, 1.20, 0.16), (s * 0.84, 0, 0.36), mat="cast", ch=0.02)
        for y in (-0.37, 0.37):
            b.rod((s * 0.74, y, 0.31), (s * 1.11, y, 0.31), 0.06, 8, "steel")
    # Mast step: two cheeks with the pin through them.
    for s in (-1, 1):
        cheek = [(-0.46, 0.90), (0.34, 0.90), (0.16, 1.40), (-0.02, 1.52), (-0.28, 1.52), (-0.40, 1.36)]
        b.plate(cheek, 0.09, Matrix(((0, 0, 1, s * 0.27), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1))), "painted", "cream", 0.015, edge=0.03)
        b.disc((s * 0.33, -0.15, 1.30), (1, 0, 0), 0.13, 0.06, 12, "brass")
    b.rod((-0.36, -0.15, 1.30), (0.36, -0.15, 1.30), 0.06, 8, "steel")
    # Bearings of the winch behind it, with a boiler plate between.
    for s in (-1, 1):
        cheek = [(-1.36, 0.80), (-0.72, 0.80), (-0.84, 1.48), (-0.94, 1.58), (-1.16, 1.58), (-1.26, 1.48)]
        b.plate(cheek, 0.08, Matrix(((0, 0, 1, s * 0.50), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1))), "painted", "petrol", 0.015, edge=0.03)
        b.disc((s * 0.56, -1.05, 1.36), (1, 0, 0), 0.12, 0.08, 12, "brass")
    b.box((1.06, 0.62, 0.30), (0, -1.02, 0.78), mat="cast", ch=0.03)
    b.lathe([(0, 0.085), (0.62, 0.085), (0.62, 0.13), (0.76, 0.13), (0.76, 0.07), (0.60, 0.06)], (-0.72, -0.52, 0.92), None, 10, "rust")
    m.socket("Exhaust", (-0.72, -0.52, 1.70), "AnchorDeck", (0, 0, 1))
    b.grease((0, -0.15, 1.30), 0.5)
    b.grease((0, -1.05, 1.36), 0.5)
    for name, s, y in (("WheelFL", -1, 0.37), ("WheelFR", 1, 0.37), ("WheelBL", -1, -0.37), ("WheelBR", 1, -0.37)):
        w = m.part(name, (s * 1.00, y, 0.31), "AnchorDeck")
        w.spoked((s * 1.00, y, 0.31), (1, 0, 0), 0.31, 0.16, 4, "steel", tyre="cast", hub=0.10, rim=0.08, segs=14)
        m.roll(name, 0.31)

    # The drum. Cream arms on its dark cheeks show how it turns.
    d = m.part("AnchorDrum", (0, -1.05, 1.36), "AnchorDeck")
    d.rod((-0.62, -1.05, 1.36), (0.62, -1.05, 1.36), 0.06, 8, "steel")
    wound = [(0, 0)]
    for i in range(5):
        wound += [(0.62 * i / 5, 0.27), (0.62 * (i + 0.5) / 5, 0.33)]
    d.lathe(wound + [(0.62, 0.27), (0.62, 0)], (-0.31, -1.05, 1.36), (1, -1.05, 1.36), 14, "cast", smooth=70, wear=0.4)
    for s in (-1, 1):
        d.disc((s * 0.37, -1.05, 1.36), (1, 0, 0), 0.46, 0.06, 18, "cast")
        for i in range(3):
            g = math.tau * i / 3
            y, z = math.cos(g), math.sin(g)
            d.beam((s * 0.425, -1.05 + 0.10 * y, 1.36 + 0.10 * z), (s * 0.425, -1.05 + 0.42 * y, 1.36 + 0.42 * z), 0.13, 0.05, "painted", "cream", ch=0.01, up=(1, 0, 0))

    # The mast stands upright here.
    head = Vector((0, 0.36, 3.97))
    a = m.part("AnchorMast", (0, -0.15, 1.30), "AnchorDeck")
    a.rod((0, -0.15, 1.12), (0, -0.15, 4.11), 0.135, 12, "timber", r2=0.095)
    for z, r in ((1.34, 0.155), (1.95, 0.148), (2.62, 0.140), (3.35, 0.130)):
        a.disc((0, -0.15, z), (0, 0, 1), r, 0.09, 12, "cast")
    a.lathe([(0, 0.135), (0.42, 0.128), (0.42, 0)], (0, -0.15, 2.03), None, 12, "painted", "cream")
    a.lathe([(0, 0.128), (0.42, 0.120), (0.42, 0)], (0, -0.15, 2.63), None, 12, "painted", "petrol")
    # Its head: a short bracket to the front with the chain wheel in it, clear of the mast by a hand.
    for s in (-1, 1):
        cheek = [(-0.30, 3.67), (-0.02, 3.67), (0.46, 3.91), (0.50, 4.11), (0.36, 4.31), (0.10, 4.35), (-0.30, 4.17)]
        a.plate(cheek, 0.06, Matrix(((0, 0, 1, s * 0.15), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1))), "painted", "cream", 0.012, edge=0.03)
    a.disc((0, 0.26, 4.11), (1, 0, 0), 0.17, 0.12, 14, "steel")
    a.rod((-0.21, 0.26, 4.11), (0.21, 0.26, 4.11), 0.045, 8, "brass")
    # The chain comes up the back of the mast and over the wheel.
    _chain(a, [(0, -0.33, 1.42), (0, -0.29, 3.95), (0, -0.10, 4.27)], 0.36, long=0.47, r=0.036)

    # What hangs from it: a stub of chain, and on that the anchor.
    h = m.part("AnchorChain", head, "AnchorMast")
    _chain(h, [head + Vector((0, 0, 0.06)), head - Vector((0, 0, 0.62))])
    ring = head - Vector((0, 0, 0.78))
    n = m.part("AnchorIron", ring, "AnchorChain")
    with n.on(Matrix.Translation(ring) @ Matrix.Scale(1.2, 4)):
        n.tube([(0.13 * math.cos(math.tau * i / 8), 0, -0.02 + 0.13 * math.sin(math.tau * i / 8)) for i in range(8)], 0.04, 5, "steel", close=True, wear=0.7)
        n.beam((0, 0, -0.10), (0, 0, -1.20), 0.17, 0.14, "cast", ch=0.03, up=(0, 1, 0))
        n.rod((0, -0.27, -0.26), (0, 0.27, -0.26), 0.055, 8, "timber")
        for s in (-1, 1):
            n.disc((0, s * 0.27, -0.26), (0, 1, 0), 0.075, 0.06, 8, "cast")
            n.tube([(0, 0, -1.22), (s * 0.24, 0, -1.17), (s * 0.42, 0, -1.00), (s * 0.52, 0, -0.76)], [0.13, 0.115, 0.10, 0.06], 7, "cast", wear=0.5)
            # A fluke is a barb from the front and a spade from the side.
            barb = [(0.55, -0.98), (0.62, -0.56), (0.30, -0.76), (0.36, -0.94)]
            n.plate([(s * u, v) for u, v in barb], 0.10, Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1))), "steel", 0, 0.015, edge=0.03)
            up, out = Vector((s * 0.16, 0, 0.99)).normalized(), Vector((0, 1, 0))
            palm = Matrix((out, up, out.cross(up))).transposed().to_4x4()
            palm.translation = (s * 0.50, 0, -0.80)
            n.plate([(-0.17, -0.14), (0.17, -0.14), (0.15, 0.06), (0.0, 0.26), (-0.15, 0.06)], 0.05, palm, "steel", 0, 0.012, edge=0.04)
        n.lathe([(0, 0), (0.05, 0.11), (0.16, 0.14), (0.24, 0.10)], (0, 0, -1.38), None, 8, "cast", wear=0.7)

    m.lamp("AnchorDeck", (-0.68, 0.62, 1.50), (0, 1, -0.05), 1.30, (-0.60, 0.50, 1.00))
    m.socket("Muzzle", ring, "AnchorChain", (0, 0, -1))

    m.load = "AnchorIron"
    m.look.append(["load", "AnchorIron", 1.2])
    m.breaks = [["Part_Deck", "AnchorDeck", 1.8], ["Part_Mast", "AnchorMast", 0.9], ["Part_Drum", "AnchorDrum", 0.8], ["Part_WheelFL", "WheelFL", 0.3], ["Part_WheelFR", "WheelFR", 0.3],
                ["Part_WheelBL", "WheelBL", 0.3], ["Part_WheelBR", "WheelBR", 0.3]]
    m.rolling, m.tools = ["Part_Drum", "Part_WheelFL", "Part_WheelFR", "Part_WheelBL", "Part_WheelBR"], ["Part_Mast"]

    def stand(name, deck=((0, 0, 0), (0, 0, 0)), mast=(0, 30, 0), up=0.0, hang=None, drum=0):
        """The anchor hangs plumb whichever way the mast leans, unless it is told otherwise. `up`: so much chain is in."""
        moves = {"AnchorDeck": deck, "AnchorMast": ((0, 0, 0), mast), "AnchorDrum": ((0, 0, 0), (drum, 0, 0))}
        if hang is None:
            q = (Euler([math.radians(g) for g in deck[1]]).to_matrix() @ Euler([math.radians(g) for g in mast]).to_matrix()).inverted()
            hang = [math.degrees(g) for g in q.to_euler()]
        moves["AnchorChain"] = ((0, 0, up), hang)
        m.pose(name, **moves)

    # In the warning the game turns the anchor round the mast head, from hanging along the mast to straight up on it.
    # In the blow it is thrown over forward, and while it hauls the stub points down the lane.
    along = (0, 0, 0)
    stand("rest")
    stand("notice", mast=(0, 24, 0), up=0.10)
    stand("windup", ((0, -0.08, 0), (4, 0, 0)), (10, 0, 0), 0.22, along, -150)
    stand("release", ((0, 0.04, 0), (-2, 0, 0)), (-34, 0, 0), 0.22, along, -150)
    stand("strike", ((0, 0.12, 0), (-7, 0, 0)), (-63, 0, 0), 0.0, (170, 0, 0), 0)
    stand("haul", ((0, 0.10, 0), (-6, 0, 0)), (-54, 0, 0), 0.0, (95, 0, 0), 0)
    stand("heave", ((0, -0.10, 0), (5, 0, 0)), (-43, 0, 0), 0.0, (73, 0, 0), 0)
    stand("spent", ((0, -0.06, 0), (6, 0, 4)), (-6, 12, 0), 0.0)
    stand("work", mast=(0, 18, 0), up=0.20, drum=-90)
    stand("off", ((0, 0, 0), (-3, 3, 0)), (-40, 26, 0))
    stand("crouch", ((0.05, 0, 0), (0, 5, 0)), (8, 14, 0))
    stand("stumble", ((0, 0, 0), (-6, -9, 12)), (-14, 30, 0))
    stand("wave", ((0, 0, 0), (0, 0, 12)), (0, 14, 0), 0.10)
    stand("brace", ((0, -0.08, 0), (4, 0, 0)), (14, 20, 0))
    stand("gather", mast=(0, 12, 0), up=0.18)
    stand("hang", ((0, 0, 0), (0, 0, -10)), (0, 20, 0))
    stand("lean", ((0.14, 0, 0), (0, 14, 0)), (0, -8, 0))
    stand("hop", ((0, 0, 0.14), (6, 5, 0)), (6, 20, 0))
    stand("open", ((-0.04, 0, 0), (-4, -8, 8)), (-10, 34, 0))
    stand("dragged", ((0, 0, 0), (0, 0, 0)), (-66, 0, 0), 0.0, along)
    return m


def gap_net():
    """A net hoister: a long iron sledge that stands on its four spades at a rim. A dynamo with its flywheel lies at one
    end, the drum with the net's rope at the other, and between them stands a mast with two arms. It waits with them
    folded down like a shut umbrella, the spare net rolled along each. It cranks them up to a V while the flywheel runs
    up. Then both fall level in one blow, and the net is live for as long as they stay there.

    Numbers. Size: 3.0 m long, 1.5 m deep, deck load to 1.7 m, mast head 3.9 m; arms of 1.7 m.
      wind-up  0.9 or 1.0 s  arms from 56 down to 60 up in five pulls, the mast runs out 0.35 m, the flywheel spins up
      strike   0.06 s        arms to 6 under level, the mast drops home, the sledge dives 3
      live     3.5 s         it stays so and the flywheel keeps its speed
    What it can never do: the sledge does not turn or walk; an arm goes 75 down and 70 up, and only sideways. The game turns the mast in its
    shoe to show its arms to the ball, so nothing that stands beside it may reach up to them."""
    m = Machine("gap_net")
    b = m.part("NetSledge", (0, 0.24, 0.55))
    for y in (-0.36, 0.84):
        b.beam((-1.28, y, 0.50), (1.66, y, 0.50), 0.16, 0.22, "timber")
        for x in (-1.27, 1.65):
            b.box((0.10, 0.20, 0.26), (x, y, 0.50), mat="cast", ch=0.015)
    for x in (-1.02, 1.40):
        b.beam((x, -0.46, 0.38), (x, 0.94, 0.38), 0.16, 0.12, "cast")
        for y in (-0.42, 0.90):
            # A spade on a screw, as a gun trail has it.
            s = 1 if y > 0 else -1
            b.rod((x, y, 0.62), (x, y + s * 0.03, 0.10), 0.055, 8, "steel")
            b.lathe([(0, 0), (0, 0.19), (0.05, 0.17), (0.12, 0.07)], (x, y + s * 0.03, 0.0), None, 10, "cast", wear=0.5)
            b.disc((x, y, 0.66), (0, 0, 1), 0.09, 0.06, 6, "brass")
    b.box((2.86, 1.34, 0.10), (0.19, 0.24, 0.66), mat="painted", paint="petrol", ch=0.02)
    b.box((1.10, 0.08, 0.34), (0.19, 0.945, 0.72), (-5, 0, 0), "painted", "cream", ch=0.015)
    b.number((0.42, 0.99, 0.72), (0, 1, 0.09), 0.27)
    with b.detail():
        b.rivets([(x, 0.992, 0.72) for x in (-0.28, -0.12, 0.64)], (0, 1, 0.09), 0.025, "steel")
    # The dynamo. Ribs carry its heat off, a brass cover holds the brushes.
    at = (-0.74, 0.24, 0.70)
    b.lathe([(0, 0), (0, 0.60), (0.06, 0.62), (0.10, 0.56), (0.20, 0.56), (0.22, 0.60), (0.27, 0.60), (0.29, 0.56), (0.38, 0.56), (0.40, 0.60), (0.45, 0.60),
             (0.47, 0.56), (0.56, 0.56), (0.58, 0.60), (0.64, 0.58), (0.68, 0.36), (0.68, 0)], at, None, 16, "painted", "petrol", smooth=30)
    b.lathe([(0, 0.20), (0.0, 0.22), (0.10, 0.20), (0.12, 0)], (-0.74, 0.24, 1.36), None, 12, "brass")
    for s in (-1, 1):
        b.box((0.20, 0.14, 0.36), (-0.74 + s * 0.30, 0.78, 1.02), (0, 0, -s * 30), "cast", ch=0.02)
        b.disc((-0.74 + s * 0.32, 0.855, 1.10), (s * 0.5, 0.86, 0), 0.055, 0.06, 8, "brass")
    # Its cable to the mast, through two china bells.
    b.tube([(-0.36, 0.56, 1.24), (-0.20, 0.50, 1.50), (-0.10, 0.34, 1.62)], 0.035, 6, "rubber", steps=3)
    b.lathe([(0, 0.05), (0.03, 0.10), (0.07, 0.05), (0.10, 0.09), (0.14, 0.04)], (-0.36, 0.56, 1.18), None, 10, "enamel", 3)
    # The foot of the mast: a square timber in an iron shoe, stayed fore and aft.
    b.box((0.44, 0.44, 0.34), (0, 0.10, 0.86), mat="cast", ch=0.03)
    b.beam((0, 0.10, 0.80), (0, 0.10, 2.86), 0.25, 0.25, "timber", ch=0.02)
    for z in (1.28, 1.95, 2.50):
        b.box((0.30, 0.30, 0.09), (0, 0.10, z), mat="cast", ch=0.012)
    b.box((0.34, 0.34, 0.20), (0, 0.10, 2.80), mat="painted", paint="cream", ch=0.02)
    for s in (-1, 1):
        b.rod((s * 0.13, 0.10, 1.95), (s * 0.46, -0.34, 0.72), 0.035, 6, "steel")
    # The crank that runs the mast out: a rack up its back and a pinion.
    b.box((0.09, 0.05, 1.70), (0, -0.05, 1.98), mat="steel", ch=0.006)
    b.plate(_saw(9, 0.16, 0.12), 0.07, Matrix(((0, 0, 1, 0), (1, 0, 0, -0.20), (0, 1, 0, 1.45), (0, 0, 0, 1))), "brass", 0, 0.006, edge=0.01)
    b.rod((-0.20, -0.20, 1.45), (0.24, -0.20, 1.45), 0.035, 8, "steel")
    b.beam((0.24, -0.20, 1.45), (0.24, -0.44, 1.60), 0.05, 0.07, "steel", ch=0.01)
    b.rod((0.20, -0.44, 1.60), (0.44, -0.44, 1.60), 0.035, 8, "timber")
    # Bearings of the rope drum.
    for s in (-1, 1):
        cheek = [(-0.16, 0.70), (0.64, 0.70), (0.44, 1.26), (0.34, 1.38), (0.14, 1.38), (0.04, 1.26)]
        b.plate(cheek, 0.08, Matrix(((0, 0, 1, 1.05 + s * 0.53), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1))), "painted", "cream", 0.015, edge=0.03)
        b.disc((1.05 + s * 0.59, 0.24, 1.20), (1, 0, 0), 0.11, 0.07, 12, "brass")
    b.lathe([(0, 0.07), (0.72, 0.07), (0.72, 0.115), (0.86, 0.115), (0.86, 0.06), (0.70, 0.05)], (0.40, -0.30, 0.72), None, 10, "rust")
    m.socket("Exhaust", (0.40, -0.30, 1.60), "NetSledge", (0, 0, 1))
    b.grease((1.05, 0.24, 1.20), 0.5)
    b.grease((0, -0.20, 1.45), 0.4)

    w = m.part("NetFlywheel", (-0.74, 0.24, 1.56), "NetSledge")
    # It lies flat, so that everyone sees it run: cream spokes on dark iron.
    w.lathe([(-0.07, 0.50), (-0.07, 0.62), (-0.04, 0.655), (0.06, 0.655), (0.09, 0.62), (0.09, 0.50), (-0.07, 0.50)], (-0.74, 0.24, 1.56), None, 18, "cast", wear=0.4)
    w.rod((-0.74, 0.24, 1.40), (-0.74, 0.24, 1.76), 0.07, 8, "steel")
    w.lathe([(0, 0.15), (0.10, 0.13), (0.14, 0.0)], (-0.74, 0.24, 1.58), None, 10, "brass")
    for i in range(3):
        g = math.tau * i / 3
        c, s = math.cos(g), math.sin(g)
        w.beam((-0.74 + 0.10 * c, 0.24 + 0.10 * s, 1.58), (-0.74 + 0.56 * c, 0.24 + 0.56 * s, 1.58), 0.17, 0.08, "painted", "cream", ch=0.012)
        w.box((0.16, 0.20, 0.05), (-0.74 + 0.58 * c, 0.24 + 0.58 * s, 1.655), (0, 0, math.degrees(g)), "painted", "cream", ch=0.008)

    d = m.part("NetDrum", (1.05, 0.24, 1.20), "NetSledge")
    d.rod((0.50, 0.24, 1.20), (1.60, 0.24, 1.20), 0.05, 8, "steel")
    wound = [(0, 0)]
    for i in range(6):
        wound += [(0.78 * i / 6, 0.34), (0.78 * (i + 0.5) / 6, 0.39)]
    d.lathe(wound + [(0.78, 0.34), (0.78, 0)], (0.66, 0.24, 1.20), (2, 0.24, 1.20), 16, "rope", smooth=70)
    for s in (-1, 1):
        d.disc((1.05 + s * 0.42, 0.24, 1.20), (1, 0, 0), 0.50, 0.05, 18, "painted", "petrol")
        for i in range(4):
            g = math.tau * (i + 0.5) / 4
            d.disc((1.05 + s * 0.45, 0.24 + 0.33 * math.cos(g), 1.20 + 0.33 * math.sin(g)), (1, 0, 0), 0.09, 0.03, 6, "painted", "cream")

    # What runs out of the mast. It stands all the way in here, as in the blow.
    head = 3.72
    a = m.part("NetMast", (0, 0.10, 2.80), "NetSledge")
    a.rod((0, 0.10, 2.10), (0, 0.10, 3.95), 0.095, 10, "steel")
    a.box((0.40, 0.16, 0.34), (0, 0.10, head), mat="cast", ch=0.03)
    for y in (0.0, 0.20):
        a.plate([(-0.30, head - 0.14), (0.30, head - 0.14), (0.34, head + 0.02), (0.14, head + 0.24), (-0.14, head + 0.24), (-0.34, head + 0.02)], 0.05,
                Matrix(((1, 0, 0, 0), (0, 0, 1, y), (0, 1, 0, 0), (0, 0, 0, 1))), "painted", "cream", 0.01, edge=0.03)
    # A china head with a brass ball: what comes up the mast leaves here for the net.
    a.lathe([(0, 0.07), (0.03, 0.17), (0.08, 0.08), (0.11, 0.15), (0.16, 0.07), (0.19, 0.12), (0.24, 0.05), (0.26, 0)], (0, 0.10, 3.92), None, 12, "enamel", 3)
    a.lathe([(0, 0.0), (0.02, 0.07), (0.09, 0.105), (0.16, 0.07), (0.19, 0.0)], (0, 0.10, 4.14), None, 10, "brass", smooth=80)
    m.socket("Muzzle", (0, 0.10, 4.24), "NetMast", (0, 0, 1))

    for side, s in (("L", -1), ("R", 1)):
        r = m.part("NetArm" + side, (s * 0.24, 0.10, head), "NetMast")
        root, tip = Vector((s * 0.24, 0.10, head)), Vector((s * 1.90, 0.10, head))
        r.disc(root, (0, 1, 0), 0.13, 0.13, 12, "steel")
        r.beam(root, tip, 0.15, 0.13, "timber", ch=0.015)
        for x in (0.52, 1.15, 1.72):
            r.box((0.09, 0.18, 0.20), (s * x, 0.10, head), mat="cast", ch=0.012)
        # A truss under nothing but its own weight would bend without this.
        r.rod((s * 0.52, 0.10, head + 0.10), (s * 1.15, 0.10, head + 0.30), 0.022, 5, "steel")
        r.rod((s * 1.15, 0.10, head + 0.30), (s * 1.72, 0.10, head + 0.10), 0.022, 5, "steel")
        r.rod((s * 1.15, 0.10, head), (s * 1.15, 0.10, head + 0.31), 0.03, 6, "cast")
        # The spare net, rolled and lashed along it.
        roll = [(0, 0), (0.05, 0.08), (0.20, 0.135), (0.48, 0.12), (0.72, 0.145), (0.98, 0.115), (1.14, 0.06), (1.16, 0)]
        r.lathe(roll, (s * 0.48, 0.10, head - 0.19), (s * 3, 0.10, head - 0.19), 8, "rope", smooth=70)
        for x in (0.64, 1.02, 1.40):
            r.disc((s * x, 0.10, head - 0.19), (1, 0, 0), 0.155, 0.06, 8, "canvas", ch=0.0)
        # Its end: two china bells and a brass ball.
        r.lathe([(0, 0.06), (0.03, 0.15), (0.08, 0.07), (0.11, 0.13), (0.16, 0.05)], tip - Vector((s * 0.04, 0, 0)), tip + Vector((s, 0, 0)), 8, "enamel", 3)
        r.lathe([(0, 0), (0.02, 0.075), (0.10, 0.115), (0.18, 0.075), (0.20, 0)], tip + Vector((s * 0.10, 0, 0)), tip + Vector((s, 0, 0)), 10, "brass", smooth=80)

    m.lamp("NetSledge", (0.34, 0.86, 1.98), (0, 1, -0.05), 1.35, (0.34, 0.80, 0.69))

    m.breaks = [["Part_Sledge", "NetSledge", 1.8], ["Part_Mast", "NetMast", 0.8], ["Part_ArmL", "NetArmL", 0.5], ["Part_ArmR", "NetArmR", 0.5], ["Part_Drum", "NetDrum", 0.8],
                ["Part_Flywheel", "NetFlywheel", 0.6]]
    # What it loses in the end is its drum: both arms stay, and hang.
    m.rolling, m.tools = ["Part_Drum", "Part_Flywheel"], ["Part_Drum"]

    def stand(name, left=56, right=None, up=0.0, deck=((0, 0, 0), (0, 0, 0)), drum=0, mast=(0, 0, 0)):
        """left and right: degrees the arms hang under level, less than 0 over it. up: so far the mast is out."""
        right = left if right is None else right
        m.pose(name, NetSledge=deck, NetMast=((0, 0, up), mast), NetDrum=((0, 0, 0), (drum, 0, 0)), NetArmL=((0, 0, 0), (0, -left, 0)), NetArmR=((0, 0, 0), (0, right, 0)))

    stand("rest")
    stand("notice", 40, up=0.06, drum=-20)
    stand("windup", -60, up=0.35, deck=((0, -0.05, 0), (3, 0, 0)), drum=-170)
    stand("strike", 6, deck=((0, 0.04, 0), (-3, 0, 0)))
    stand("spent", 46, 60, deck=((0, 0, 0), (-2, 0, 0)), drum=40)
    stand("work", 30, 44, up=0.14, drum=-60)
    stand("off", 62, 20, deck=((0, 0, 0), (-3, 4, 0)), mast=(-9, 7, 0))
    stand("crouch", 60, deck=((0.05, 0, 0), (0, 4, 0)))
    stand("stumble", 20, 60, deck=((0, 0, 0), (-5, -7, 6)))
    stand("wave", 54, -30, deck=((0, 0, 0), (0, 0, 5)))
    stand("brace", 62, deck=((0, -0.06, 0), (3, 0, 0)))
    stand("gather", 30, up=0.12, drum=-60)
    stand("hang", 30, 10, deck=((0, 0, 0), (0, 0, -6)))
    stand("lean", 20, 60, deck=((0.10, 0, 0), (0, 9, 0)))
    stand("hop", 30, deck=((0, 0, 0.12), (4, 3, 0)))
    stand("open", 10, 50, deck=((-0.04, 0, 0), (-4, -6, 5)))
    stand("dragged", 62, deck=((0, 0, 0), (0, 0, 0)))
    return m


def ballast_heavy():
    """A tamper: a low iron barge on four rollers, loaded with ingots, and before them a gate with a slab of ballast in
    it. It climbs the slab up the racks of its gate, far over its own head, and lets go. The slab falls back on the
    machine's own nose and drives all of it into the ground. Then it lies slumped over the slab it cannot lift yet.

    Numbers. Size: 3.2 m wide, 2.6 m deep, load to 1.45 m, gate 3.0 m, and 4.1 m when it is run out.
      wind-up  1.1 s    slab 2.25 m up in five pulls, gate 1.05 m out behind it, claws down 0.24 m, nose up 4
      strike   0.06 s   slab home, nose down 5; a free fall from there takes 0.42 s, so the gate shoots it down
      slumped  1.4 s    nose down 8, gate hanging 7 forward
      tug      0.9 s    it digs in its claws and rears back 14, slab down; the drum winds for 1.6 s
    What it can never do: the slab runs in its racks and nowhere else."""
    m = Machine("ballast_heavy")
    b = m.part("BallastBarge", (0, 0.10, 0.45))
    # The barge: a riveted pan with a fender round it.
    b.box((2.92, 2.31, 0.34), (0, 0.05, 0.45), mat="painted", paint="petrol", ch=0.05)
    b.box((3.16, 0.16, 0.20), (0, 1.20, 0.46), mat="timber", ch=0.03)
    b.box((3.16, 0.16, 0.20), (0, -1.10, 0.46), mat="timber", ch=0.03)
    for s in (-1, 1):
        b.box((0.13, 2.18, 0.20), (s * 1.515, 0.05, 0.46), mat="timber", ch=0.03)
        for y in (-1.10, 1.20):
            b.box((0.24, 0.20, 0.26), (s * 1.48, y, 0.46), mat="cast", ch=0.03)
    # The anvil the slab falls on, on four fat buffers.
    b.box((2.36, 0.86, 0.10), (0, 0.79, 0.665), mat="steel", ch=0.02)
    # Ingots behind it, in two stacks and crosswise, each stack under two straps.
    for s in (-1, 1):
        for k in range(3):
            z = 0.62 + 0.27 * k + 0.13
            if k % 2:
                for y in (-0.87, -0.43, 0.01):
                    b.box((0.98, 0.41, 0.25), (s * 0.98, y, z), mat="cast", ch=0.035)
            else:
                for x in (0.73, 1.23):
                    b.box((0.47, 1.32, 0.25), (s * x, -0.43, z), mat="cast", ch=0.035)
        for y in (-0.80, -0.06):
            b.box((1.06, 0.09, 0.025), (s * 0.98, y, 1.438), mat="rust", ch=0.0)
            for x in (0.455, 1.505):
                b.box((0.025, 0.09, 0.84), (s * x, y, 1.03), mat="rust", ch=0.0)
        b.box((0.06, 0.60, 0.52), (s * 1.495, -0.43, 1.02), mat="painted", paint="petrol", ch=0.0)
        b.number((s * 1.53, -0.43, 1.02), (s, 0, 0), 0.42)
    # The gate posts: a rack between two plates.
    for s in (-1, 1):
        b.box((0.24, 0.66, 0.78), (s * 1.40, 0.82, 1.00), mat="painted", paint="petrol", ch=0.04)
        for y in (0.71, 0.93):
            b.box((0.15, 0.06, 2.35), (s * 1.39, y, 1.80), mat="painted", paint="cream", ch=0.012)
        b.box((0.10, 0.17, 2.30), (s * 1.42, 0.82, 1.78), mat="steel", ch=0.0)
        for i in range(5):
            b.box((0.19, 0.30, 0.07), (s * 1.39, 0.82, 1.48 + 0.36 * i), mat="cast", ch=0.0)
        b.rod((s * 1.42, 0.50, 2.40), (s * 1.30, -0.55, 1.40), 0.05, 8, "steel")
    b.lathe([(0, 0.085), (0.74, 0.085), (0.74, 0.135), (0.90, 0.135), (0.90, 0.07), (0.72, 0.06)], (0.98, -0.72, 1.44), None, 10, "rust")
    m.socket("Exhaust", (0.98, -0.72, 2.36), "BallastBarge", (0, 0, 1))
    for s in (-1, 1):
        b.plate([(-0.98, 0.60), (-0.16, 0.60), (-0.34, 1.12), (-0.48, 1.24), (-0.66, 1.24), (-0.80, 1.12)], 0.07, Matrix(((0, 0, 1, s * 0.40), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1))), "painted", "cream", 0.012, edge=0.03)
    # The engine house between the stacks. An elite wears its crest on the roof.
    b.box((0.84, 0.36, 1.02), (0, 0.04, 1.13), mat="painted", paint="petrol", ch=0.03)
    b.box((0.92, 0.44, 0.07), (0, 0.04, 1.665), mat="painted", paint="cream", ch=0.015)
    b.grease((0, -0.57, 1.06), 0.5)
    for s in (-1, 1):
        b.grease((s * 1.40, 0.82, 1.5), 0.4)

    d = m.part("BallastDrum", (0, -0.57, 1.06), "BallastBarge")
    d.rod((-0.48, -0.57, 1.06), (0.48, -0.57, 1.06), 0.06, 8, "steel")
    wound = [(0, 0)]
    for i in range(4):
        wound += [(0.52 * i / 4, 0.24), (0.52 * (i + 0.5) / 4, 0.29)]
    d.lathe(wound + [(0.52, 0.24), (0.52, 0)], (-0.26, -0.57, 1.06), (1, -0.57, 1.06), 14, "brass", smooth=70, wear=0.4)
    for s in (-1, 1):
        d.disc((s * 0.30, -0.57, 1.06), (1, 0, 0), 0.38, 0.05, 16, "cast")
        for i in range(3):
            g = math.tau * i / 3
            d.box((0.03, 0.12, 0.12), (s * 0.335, -0.57 + 0.25 * math.cos(g), 1.06 + 0.25 * math.sin(g)), (math.degrees(g), 0, 0), "painted", "cream", ch=0.0)

    for name, s, y in (("WheelFL", -1, 0.88), ("WheelFR", 1, 0.88), ("WheelBL", -1, -0.66), ("WheelBR", 1, -0.66)):
        w = m.part(name, (s * 1.02, y, 0.32), "BallastBarge")
        w.disc((s * 1.02, y, 0.32), (1, 0, 0), 0.32, 0.62, 14, "cast", ch=0.0)
        for x in (0.70, 1.34):
            w.disc((s * x, y, 0.32), (1, 0, 0), 0.22, 0.04, 10, "painted", "cream")
        for i in range(4):
            g = math.tau * i / 4
            w.box((0.05, 0.09, 0.09), (s * 1.345, y + 0.15 * math.cos(g), 0.32 + 0.15 * math.sin(g)), mat="cast", ch=0.0)
        m.roll(name, 0.32)

    # Four claws on one frame: they come down before the slab goes up.
    c = m.part("BallastClaws", (0, 0.10, 0.50), "BallastBarge")
    for s in (-1, 1):
        for y in (1.12, -0.92):
            c.box((0.10, 0.26, 0.42), (s * 1.625, y, 0.52), mat="steel", ch=0.015)
            for k in (-1, 0, 1):
                tooth = [(k * 0.10 - 0.05, 0.34), (k * 0.10, 0.23), (k * 0.10 + 0.05, 0.34)]
                c.plate(tooth, 0.14, Matrix(((0, 0, 1, s * 1.625), (1, 0, 0, y), (0, 1, 0, 0), (0, 0, 0, 1))), "steel", 0, 0.0, edge=0.03)
            c.disc((s * 1.685, y, 0.60), (1, 0, 0), 0.07, 0.04, 8, "brass")

    # The second length of the gate, with the head that stops the slab.
    g2 = m.part("BallastGate", (0, 0.82, 0.90), "BallastBarge")
    for s in (-1, 1):
        g2.box((0.07, 0.11, 2.10), (s * 1.30, 0.82, 1.92), mat="steel", ch=0.0)
    g2.box((3.02, 0.34, 0.24), (0, 0.82, 3.06), mat="painted", paint="petrol", ch=0.03)
    g2.box((1.24, 0.04, 0.17), (0, 1.00, 3.06), mat="painted", paint="cream", ch=0.01)
    for s in (-1, 1):
        g2.disc((s * 1.05, 1.00, 3.06), (0, 1, 0), 0.10, 0.06, 8, "brass")
        g2.box((0.30, 0.42, 0.34), (s * 1.40, 0.82, 3.06), mat="cast", ch=0.03)
        g2.rod((s * 0.55, 0.82, 2.94), (s * 0.55, 0.82, 2.78), 0.10, 10, "rubber")

    # The slab: cast iron with a cream face and eyes to lift it by. It fills the nose of the machine while it is down.
    t = m.part("BallastSlab", (0, 0.82, 1.08), "BallastBarge")
    t.box((2.34, 0.90, 0.66), (0, 0.80, 1.065), mat="cast", ch=0.07)
    t.box((1.90, 0.06, 0.40), (0, 1.255, 1.065), mat="painted", paint="cream", ch=0.015)
    t.number((0, 1.287, 1.065), (0, 1, 0), 0.36)
    for s in (-1, 1):
        t.box((0.16, 0.05, 0.34), (s * 0.66, 1.28, 1.065), (0, s * 30, 0), "cast", ch=0.0)
        t.box((0.13, 0.96, 0.72), (s * 0.95, 0.80, 1.065), mat="steel", ch=0.02)
        # A pinion on either side climbs the rack.
        t.box((0.10, 0.34, 0.30), (s * 1.215, 0.82, 1.27), mat="cast", ch=0.02)
        t.plate(_saw(8, 0.17, 0.12), 0.10, Matrix(((0, 0, 1, s * 1.27), (1, 0, 0, 1.03), (0, 1, 0, 1.30), (0, 0, 0, 1))), "brass", 0, 0.006, edge=0.01)
        t.tube([(s * 0.45 - 0.12, 0.84, 1.38), (s * 0.45 - 0.10, 0.84, 1.53), (s * 0.45 + 0.10, 0.84, 1.53), (s * 0.45 + 0.12, 0.84, 1.38)], 0.04, 6, "steel", steps=2)

    m.socket("Chest", (0, 1.41, 1.065), "BallastSlab", (0, 1, 0))
    m.lamp("BallastBarge", (-0.72, 0.10, 2.02), (0, 1, -0.08), 1.5, (-0.80, -0.05, 1.40))

    m.breaks = [["Part_Barge", "BallastBarge", 2.6], ["Part_Slab", "BallastSlab", 2.0], ["Part_Gate", "BallastGate", 0.8], ["Part_Drum", "BallastDrum", 0.6], ["Part_WheelFL", "WheelFL", 0.5],
                ["Part_WheelFR", "WheelFR", 0.5]]
    m.rolling, m.tools = ["Part_Drum", "Part_WheelFL", "Part_WheelFR"], ["Part_Slab"]

    def stand(name, slab=0.0, gate=0.0, claws=0.0, barge=((0, 0, 0), (0, 0, 0)), drum=0, lean=0):
        m.pose(name, BallastBarge=barge, BallastSlab=((0, 0, slab), (0, 0, 0)), BallastGate=((0, 0, gate), (lean, 0, 0)), BallastClaws=((0, 0, claws), (0, 0, 0)), BallastDrum=((0, 0, 0), (drum, 0, 0)))

    stand("rest")
    stand("notice", 0.16, 0.05, -0.05, drum=30)
    stand("windup", 2.25, 1.05, -0.24, ((0, -0.05, 0.02), (4, 0, 0)), 170)
    stand("strike", 0.0, 0.0, -0.24, ((0, 0.06, -0.04), (-5, 0, 0)))
    stand("spent", 0.0, 0.10, -0.10, ((0, 0.06, -0.05), (-8, 3, 0)), lean=-3)
    # The tug: it digs in and leans on its line.
    stand("clench", 0.0, 0.0, -0.24, ((0, -0.10, 0.12), (10, 0, 0)), -120)
    stand("fling", 0.0, 0.0, -0.24, ((0, -0.22, 0.17), (14, 0, 0)), 150)
    stand("work", 0.35, 0.10, drum=60)
    stand("off", 0.0, 0.0, 0.0, ((0, 0, 0), (-3, 5, 0)), lean=-5)
    stand("crouch", 0.05, barge=((0.05, 0, 0), (0, 4, 0)))
    stand("stumble", 0.22, 0.10, barge=((0, 0, 0), (-4, -7, 5)))
    stand("wave", 0.5, 0.2, barge=((0, 0, 0), (0, 0, 5)))
    stand("brace", 0.0, 0.0, -0.20, ((0, -0.06, 0), (3, 0, 0)))
    stand("gather", 0.7, 0.3, -0.20)
    stand("hang", 0.30, 0.15, barge=((0, 0, 0), (0, 0, -6)))
    stand("lean", 0.05, barge=((0.10, 0, 0), (0, 8, 0)))
    stand("hop", 0.28, 0.1, barge=((0, 0, 0.12), (3, 3, 0)))
    stand("open", 0.15, 0.1, barge=((-0.04, 0, 0), (-3, -6, 5)))
    stand("dragged")
    return m


ALL = {f.__name__: f for f in (line_cutter, kite_drone, anchor_crew, gap_net, ballast_heavy)}
