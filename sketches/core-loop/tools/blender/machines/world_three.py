"""World 3 (the sky islands) crew machines. Rigging yard and balloon field: spruce spars, sailcloth,
hemp, winch iron. Sails wear the Fleet's petrol in broad panels, so they read against a pale sky and
against dark rock. No red outside the warning lamp.
"""
import math

from mathutils import Matrix, Vector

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


ALL = {f.__name__: f for f in (line_cutter, kite_drone)}
