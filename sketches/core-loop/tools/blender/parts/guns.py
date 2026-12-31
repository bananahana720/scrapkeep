"""Parts that change what the guns do."""
import math

from mathutils import Vector

from shape import round_line, turn


def double_feed(s):
    """Two magazines that feed one block."""
    s.box(1.7, 1.0, 1.2, 0, -1.75, mat="cast")
    s.bolts([(-0.55, -1.75), (0.55, -1.75)], deep=1.2)
    for k in (-1, 1):
        s.round(k * 1.15, 0.25, 0.95, -k * 28, band="petrol")


def slag_rounds(s):
    """One fat round, tip up."""
    s.tin([(-2.2, 0), (-2.2, 1.35), (-1.9, 1.35), (-1.82, 1.1), (-1.6, 1.1), (-1.5, 1.28), (0.1, 1.28)], mat="brass", segs=26)
    s.tin([(0.0, 1.2), (0.05, 1.4), (0.45, 1.4), (0.5, 1.15)], paint="cream", segs=26)
    s.tin([(0.45, 1.15), (0.9, 1.1), (1.4, 0.86), (1.85, 0.5), (2.2, 0)], mat="rust", smooth=50, segs=26)


def loose_trigger(s):
    """A trigger in its guard, and the grip behind it."""
    s.box(4.3, 0.85, 0.9, 0, 1.4, mat="steel")
    s.bolts([(-1.75, 1.4), (0.2, 1.4)], deep=0.9)
    s.ring(1.25, 0.2, -0.75, -0.05, mat="cast")
    s.tube([(-0.45, 1.1), (-0.75, 0.6), (-0.95, 0.0), (-0.75, -0.55)], [0.34, 0.32, 0.3, 0.27, 0.25, 0.23, 0.21, 0.2, 0.19, 0.18, 0.17, 0.16, 0.15], "brass")
    s.slab([(0.75, 1.0), (1.75, 1.0), (2.25, -1.95), (1.15, -2.1)], 0.95, mat="timber")
    s.bolts([(1.35, 0.4), (1.6, -1.4)], deep=0.95)


def long_barrel(s):
    """Longer than anything else that hangs, and it points up and away."""
    w = Vector((0.92, 0.39, 0))
    s.rod(w * -2.4, w * -0.9, 0.95, 0.85, "cast", segs=20)
    s.rod(w * -1.0, w * 0.65, 0.62, 0.6, "painted", "petrol", segs=20)
    s.rod(w * 0.5, w * 2.2, 0.46, 0.44, "steel", segs=20)
    for at, r in ((-1.0, 1.0), (0.5, 0.74), (2.1, 0.66)):
        s.rod(w * at, w * (at + 0.32), r, r, "brass", segs=20)


def focus_lens(s):
    """A glass as wide as a wheel."""
    s.ring(1.6, 0.3, 0.35, 0.45, mat="brass", segs=32)
    s.ball(1.45, 0.35, 0.45, mat="painted", paint="frost", squash=(1, 1, 0.22), segs=28)
    s.rod((-0.8, -0.7), (-1.15, -1.05), 0.34, 0.34, "steel")
    s.rod((-1.05, -0.95), (-2.05, -1.95), 0.38, 0.46, "timber")


def gatling_heart(s):
    """Six barrels in a bundle, seen from the muzzle."""
    s.wheel(1.95, 0.7, mat="painted", paint="petrol", segs=30)
    s.ring(1.95, 0.2, mat="cast", segs=30)
    for i in range(6):
        w = turn(60 * i) * 1.12
        s.p.lathe([(-1.1, 0), (-1.1, 0.46), (-1.02, 0.52), (1.02, 0.52), (1.1, 0.46), (1.1, 0.30), (0.5, 0.28), (0.5, 0)], (w.x, w.y, 0), (w.x, w.y, 1), 14, "steel")
    s.wheel(0.5, 2.0, mat="brass", segs=16)
    for i in range(6):
        w = turn(60 * i + 30) * 2.05
        s.box(0.5, 0.45, 0.9, w.x, w.y, 0, 60 * i + 30, "cast")


def sunforged_core(s):
    """A sun with eight plate rays."""
    for i in range(8):
        far = 2.25 if i % 2 == 0 else 1.75
        s.slab([(-0.46, 1.05), (0.46, 1.05), (0, far)], 0.45, roll=45 * i, mat="brass")
    s.ring(1.18, 0.24, mat="cast", segs=30)
    s.ball(1.1, mat="brass", squash=(1, 1, 0.7), segs=26)


def horizon_optic(s):
    """Field glasses."""
    for k in (-1, 1):
        s.tin([(-2.0, 0), (-2.0, 0.95), (-1.8, 1.02), (-1.45, 1.02), (-1.35, 0.9), (-0.3, 0.72), (0.5, 0.66), (0.6, 0.5), (1.5, 0.5), (1.55, 0.66), (1.95, 0.7), (2.05, 0.6), (2.05, 0)], k * 1.12, mat="painted", paint="petrol")
        s.tin([(-1.75, 1.08), (-1.45, 1.08)], k * 1.12, mat="brass", wear=0.8)
        s.tin([(0.45, 0.72), (0.75, 0.72)], k * 1.12, mat="brass", wear=0.8)
    s.box(1.3, 0.4, 0.5, 0, 0.35, mat="cast")
    s.box(1.3, 0.4, 0.5, 0, -0.85, mat="cast")
    s.tin([(-1.1, 0), (-1.1, 0.26), (0.9, 0.26), (0.95, 0.4), (1.3, 0.4), (1.35, 0)], mat="brass", segs=12)


def load_dividend(s):
    """A pair of scales."""
    s.tin([(-2.1, 0), (-2.1, 1.1), (-1.9, 1.1), (-1.7, 0.35), (-1.6, 0.2), (1.7, 0.16), (1.75, 0.3), (2.0, 0.24), (2.15, 0)], mat="cast")
    a, b = Vector((-1.75, 1.0, 0)), Vector((1.75, 1.75, 0))
    s.beam(a, b, 0.3, 0.3, "brass")
    for end, low, k in ((a, -0.9, 1), (b, 0.1, -1)):
        for x in (-0.75, 0.75):
            s.rod((end.x, end.y), (end.x + x, low), 0.07, 0.07, "steel", segs=6)
        s.tin([(low - 0.45, 0), (low - 0.4, 0.35), (low - 0.1, 0.78), (low + 0.05, 0.8), (low, 0.7), (low - 0.25, 0)], end.x, paint="petrol", segs=18)
    s.box(0.7, 0.55, 0.6, a.x, -0.75, mat="cast")


def cross_split(s):
    """Four ways out of one middle."""
    for i in range(4):
        w = turn(90 * i)
        s.rod(w * 0.4, w * 1.3, 0.32, 0.32, "steel")
        s.slab([(-0.72, 0), (0.72, 0), (0, 1.15)], 0.6, w.x * 1.1, w.y * 1.1, roll=90 * i, paint="cream")
    s.box(1.15, 1.15, 1.15, roll=45, mat="cast")
    s.wheel(0.38, 1.4, mat="brass", segs=14)


def spiral_wave(s):
    """A flat spring, wound out from its hub."""
    pts = []
    for i in range(52):
        g = i / 51
        a = g * math.tau * 2.35 + 0.4
        pts.append((math.cos(a) * (0.55 + 1.55 * g), math.sin(a) * (0.55 + 1.55 * g), 0))
    s.tube(pts, 0.21, "painted", "petrol", 1, 8)
    s.ball(0.5, mat="brass", segs=16)
    s.wheel(0.32, 0.8, pts[-1][0], pts[-1][1], mat="cast", segs=12)


def chain_arc(s):
    """Two balls, and the spark that jumps from one to the other."""
    for k in (-1, 1):
        s.ball(0.85, k * 1.4, k * 1.3, mat="brass")
        s.ring(0.9, 0.15, k * 1.4, k * 1.3, mat="cast")
    pts = [(-1.1, -0.75), (0.45, -0.45), (-0.45, 0.45), (1.1, 0.75)]
    for a, b in zip(pts, pts[1:]):
        s.beam(a, b, 0.4, 0.4, "painted", "frost")


BOLT = [(0.55, 2.1), (-1.25, -0.25), (-0.15, -0.25), (-0.65, -2.1), (1.25, 0.45), (0.15, 0.45)]


def static_burr(s):
    """A burr with spikes all round."""
    s.ball(1.1, mat="painted", paint="cobalt", segs=20)
    for i in range(12):
        s.spike(turn(30 * i) * 0.75, turn(30 * i) * (2.15 if i % 2 == 0 else 1.6), 0.27, "brass")
    for k in (-1, 1):
        for i in range(4):
            w = turn(90 * i + 45)
            s.spike((w.x * 0.5, w.y * 0.5, 0.55 * k), (w.x * 1.0, w.y * 1.0, 1.35 * k), 0.22, "brass")
        s.spike((0, 0, 0.7 * k), (0, 0, 1.6 * k), 0.24, "brass")


def frost_barb(s):
    """A snow crystal of iron bars."""
    for i in range(6):
        w, side = turn(60 * i), turn(60 * i - 90)
        s.beam(w * 0.3, w * 2.15, 0.26, 0.3, "painted", "frost")
        for far, wide in ((1.0, 0.55), (1.55, 0.42)):
            for k in (-1, 1):
                s.beam(w * far, w * (far + wide * 0.75) + side * wide * k, 0.2, 0.24, "painted", "frost")
    s.wheel(0.5, 0.6, mat="cast", segs=6)


def pin_setter(s):
    """A single bowling pin."""
    s.tin([(-2.2, 0), (-2.2, 0.5), (-2.05, 0.56), (-1.0, 0.92), (-0.5, 0.96), (0.1, 0.78), (0.65, 0.46), (1.0, 0.38), (1.35, 0.46), (1.75, 0.56), (2.05, 0.42), (2.2, 0)], paint="cream", smooth=50)
    for y in (0.72, 1.02):
        s.tin([(y, 0.45), (y + 0.02, 0.5), (y + 0.16, 0.48), (y + 0.18, 0.42)], paint="red_lead")
    s.tin([(-2.25, 0), (-2.25, 0.62), (-2.0, 0.62), (-1.98, 0.5)], mat="cast")


def ten_pin(s):
    """A bowling ball, and the pins it throws over."""
    for x, lean in ((-1.1, 24), (0.1, 6), (1.35, -20)):
        with s.at(x, 0.65, -0.1, lean, 0.72):
            s.tin([(-2.1, 0), (-2.1, 0.5), (-1.0, 0.92), (-0.4, 0.92), (0.65, 0.46), (1.0, 0.38), (1.35, 0.46), (1.75, 0.56), (2.05, 0.42), (2.2, 0)], paint="cream", smooth=50, segs=14)
            s.tin([(0.8, 0.48), (1.1, 0.46)], paint="red_lead", segs=14, wear=0.4)
    s.ball(1.15, 0, -1.1, 0.0, "painted", "petrol", segs=26, rings=14)
    for k in (-1, 1):
        for x, y in ((-0.28, -0.75), (0.2, -0.7), (0.0, -1.2)):
            s.wheel(0.17, 0.12, x, y, 1.02 * k, "cast", segs=10, ch=0.02)


def hairline_fracture(s):
    """A plate that is cracked through."""
    s.slab([(-2.0, 1.95), (0.05, 2.0), (-0.45, 1.0), (0.2, 0.35), (-0.55, -0.65), (0.05, -2.0), (-1.95, -1.9)], 0.55, paint="slate")
    s.slab([(0.5, 1.95), (2.0, 1.75), (2.1, -2.0), (0.5, -1.95), (-0.1, -0.65), (0.65, 0.35), (0.0, 1.0)], 0.55, 0.06, -0.06, paint="slate")
    s.bolts([(-1.6, 1.55), (-1.6, -1.5), (1.7, 1.35), (1.7, -1.6)], 0.24, 0.55)


def barrage_spring(s):
    """Three rounds that wait on a spring."""
    s.coil(0.8, -2.1, -0.75, 3.5, 0.15)
    s.box(3.4, 0.32, 1.3, 0, -0.6, mat="cast")
    for x, y in ((-1.15, 0.45), (0, 0.8), (1.15, 0.45)):
        s.round(x, y, 0.58 if x else 0.75, band="petrol")


def overpressure(s):
    """A round boiler that blows off steam."""
    s.ball(1.45, 0, -0.75, mat="painted", paint="petrol", segs=26, rings=12)
    s.tin([(-0.95, 1.4), (-0.93, 1.66), (-0.57, 1.66), (-0.55, 1.4)], mat="cast", segs=26)
    s.tin([(0.5, 0.45), (1.2, 0.42), (1.22, 0.66), (1.45, 0.66), (1.5, 0.3), (1.5, 0)], mat="brass")
    for x, y, r in ((0.05, 1.75, 0.42), (0.6, 1.95, 0.45), (-0.55, 2.0, 0.5)):
        s.ball(r, x, y, mat="painted", paint="cream", segs=12, rings=7)
    s.wheel(0.5, 3.0, 0, -0.1, mat="brass", segs=16)


def hot_rivets(s):
    """One huge rivet, driven through a plate."""
    s.tin([(0.75, 0), (0.75, 1.5), (0.9, 1.55), (1.35, 1.35), (1.75, 0.9), (1.95, 0.35), (1.98, 0)], mat="rust", smooth=45, segs=26)
    s.box(4.2, 0.7, 1.9, 0, 0.42, mat="steel")
    s.tin([(-2.1, 0), (-2.1, 0.7), (-1.95, 0.82), (0.2, 0.82)], mat="rust")
    s.tin([(-1.6, 0.86), (-1.3, 0.86)], paint="cream", wear=0.6)


def impact_driver(s):
    """A road breaker."""
    s.rod((-1.35, 1.75), (1.35, 1.75), 0.24, 0.24, "rubber")
    for k in (-1, 1):
        s.beam((k * 1.1, 1.7), (k * 0.4, 1.05), 0.3, 0.35, "cast")
    s.tin([(-0.7, 0), (-0.7, 0.5), (-0.5, 0.72), (1.1, 0.72), (1.3, 0.5), (1.3, 0)], paint="petrol")
    for y in (-0.25, 0.8):
        s.tin([(y, 0.7), (y + 0.02, 0.82), (y + 0.24, 0.82), (y + 0.26, 0.7)], mat="brass")
    s.coil(0.38, -1.25, -0.65, 2.5, 0.1)
    s.tin([(-2.3, 0), (-1.7, 0.26), (-0.6, 0.26)], mat="steel", segs=8)


def ram_plow(s):
    """A bumper with teeth. They point away from the ball that wears it."""
    s.box(4.5, 1.35, 0.95, 0, -0.55, paint="petrol", ch=0.14)
    for x in (-1.55, -0.52, 0.52, 1.55):
        s.beam((x - 0.24, -1.05, 0), (x + 0.24, -0.05, 0), 0.34, 1.04, "painted", "cream", 0.03)
        s.spike((x, 0.05), (x * 1.08, 1.95), 0.5, "steel", segs=10)
    for k in (-1, 1):
        s.rod((k * 1.2, -1.15), (k * 0.75, -2.1), 0.3, 0.3, "cast")
    s.box(2.3, 0.4, 0.8, 0, -2.05, mat="cast")


def crystal(s, at, far, roll, r):
    a = Vector((*at, 0))
    w = turn(roll)
    s.p.lathe([(0, r * 0.7), (far * 0.68, r), (far, 0)], a, a + w, 6, "painted", "frost", 20)


def rime_rounds(s):
    """A round with a tip of ice."""
    s.tin([(-2.2, 0), (-2.2, 1.0), (-1.95, 1.0), (-1.88, 0.82), (-1.7, 0.82), (-1.6, 0.96), (-0.1, 0.96)], mat="brass")
    s.tin([(-0.2, 0.9), (-0.15, 1.1), (0.15, 1.1), (0.2, 0.9)], mat="cast")
    for x, far, roll, r in ((0, 2.1, 0, 0.42), (-0.4, 1.55, 26, 0.34), (0.4, 1.7, -24, 0.34), (-0.6, 1.0, 58, 0.26), (0.6, 1.05, -55, 0.26)):
        crystal(s, (x, 0.05), far, roll, r)


def galvanic_rounds(s):
    """A round with a bolt for a tip."""
    s.tin([(-2.2, 0), (-2.2, 1.0), (-1.95, 1.0), (-1.88, 0.82), (-1.7, 0.82), (-1.6, 0.96), (-0.45, 0.96)], mat="brass")
    s.tin([(-0.55, 0.9), (-0.5, 1.1), (-0.2, 1.1), (-0.15, 0.7), (-0.1, 0)], mat="cast")
    s.slab([(x * 0.85, y * 0.66 + 0.95) for x, y in BOLT], 0.42, paint="cobalt")


def fan_spread(s):
    """Five barrels, spread like a fan."""
    for i in range(5):
        w = turn(27 * (i - 2))
        root = Vector((0, -1.45, 0))
        s.rod(root + w * 0.4, root + w * 3.2, 0.3, 0.36, "steel", segs=12)
        s.rod(root + w * 3.0, root + w * 3.4, 0.46, 0.46, "brass", segs=12)
    s.slab([(-1.0, -0.75), (1.0, -0.75), (0.6, -2.1), (-0.6, -2.1)], 1.05, paint="petrol")
    s.bolts([(0, -1.35)], 0.3, 1.05)


def helix_drill(s):
    """An auger."""
    n, turns = 60, 4
    for i in range(n):
        a, b = i / n, (i + 1) / n
        for flat in (0.0,):
            r0, r1 = 0.95 * min(1, 0.15 + 1.6 * a), 0.95 * min(1, 0.15 + 1.6 * b)
            g0, g1 = a * turns * math.tau, b * turns * math.tau
            y0, y1 = -2.2 + 3.1 * a, -2.2 + 3.1 * b
            p = lambda r, g, y, d: (math.cos(g) * r, y + d, math.sin(g) * r)
            for d, back in ((0.08, False), (-0.08, True)):
                q = [p(0.12, g0, y0, d), p(0.12, g1, y1, d), p(r1, g1, y1, d), p(r0, g0, y0, d)]
                s.p.face(q[::-1] if back else q, "steel", 0, [0.1, 0.1, 0.95, 0.95])
            q = [p(r0, g0, y0, -0.08), p(r0, g0, y0, 0.08), p(r1, g1, y1, 0.08), p(r1, g1, y1, -0.08)]
            s.p.face(q, "steel", 0, [1.0] * 4)
    s.tin([(-2.3, 0), (-1.6, 0.24), (1.0, 0.24)], mat="cast", segs=10)
    s.tin([(0.9, 0), (0.9, 0.7), (1.0, 0.8), (1.35, 0.8), (1.45, 0.6), (1.75, 0.6), (1.85, 0.4), (2.2, 0.36), (2.25, 0)], paint="petrol", segs=6, smooth=5)


def domino_wire(s):
    """Three dominoes, the first two falling."""
    s.box(4.4, 0.3, 1.2, 0, -2.0, mat="cast")
    for x, y, roll in ((-1.05, -0.7, -48), (0.15, -0.35, -24), (1.55, -0.36, 0)):
        with s.at(x, y, 0, roll):
            s.box(0.5, 3.0, 1.1, paint="cream")
            s.box(0.56, 0.12, 1.14, mat="cast", ch=0.02)
    for k in (-1, 1):
        s.tube([(-1.95, 0.35, 0.3 * k), (-0.45, 1.2, 0.3 * k), (1.5, 1.2, 0.3 * k)], 0.06, "brass", steps=5, segs=5)


def last_word(s):
    """Knuckle dusters."""
    for i, x in enumerate((-1.5, -0.5, 0.5, 1.5)):
        y = 0.65 - 0.14 * (abs(x) - 0.5)
        s.ring(0.56, 0.24, x, y, mat="brass", segs=18)
        s.spike((x, y + 0.65), (x, y + 1.35), 0.3, "steel")
    s.slab([(-1.7, 0.1), (1.7, 0.1), (1.35, -0.6), (0.5, -0.75), (0.5, -1.05), (1.6, -1.2), (1.6, -1.75), (0, -1.95), (-1.6, -1.75), (-1.6, -1.2), (-0.5, -1.05), (-0.5, -0.75), (-1.35, -0.6)], 0.7, mat="brass")


def tracer_round(s):
    """An arrow that has left."""
    w = Vector((0.8, 0.6, 0))
    side = Vector((-0.6, 0.8, 0))
    s.rod(w * -2.3, w * 1.5, 0.17, 0.17, "timber", segs=10)
    tip = [w * 2.6, w * 1.0 + side * 0.72, w * 1.3, w * 1.0 - side * 0.72]
    s.slab([(v.x, v.y) for v in tip], 0.34, mat="steel")
    for k in (-1, 1):
        for far in (-2.45, -1.95, -1.45):
            q = [w * far + side * 0.12 * k, w * (far + 0.42) + side * 0.12 * k, w * (far + 0.12) + side * 0.8 * k, w * (far - 0.3) + side * 0.8 * k]
            s.slab([(v.x, v.y) for v in q], 0.16, paint="petrol", ch=0.02, edge=0.04)


def slag_pike(s):
    """A trident."""
    s.rod((0, -2.3), (0, 0.3), 0.17, 0.17, "timber", segs=10)
    s.tin([(-0.2, 0.24), (-0.1, 0.32), (0.35, 0.36), (0.45, 0.24)], mat="brass", segs=12)
    for k in (-1, 1):
        s.tube([(0, 0.45), (0.75 * k, 0.55), (1.15 * k, 0.95), (1.2 * k, 1.5)], 0.2, "steel", steps=4)
    for x, y in ((0, 1.3), (1.2, 1.05), (-1.2, 1.05)):
        s.slab([(0, 1.0), (-0.42, 0.2), (-0.14, 0.28), (-0.14, -0.2), (0.14, -0.2), (0.14, 0.28), (0.42, 0.2)], 0.26, x, y, mat="steel", ch=0.05, edge=0.06)
    s.rod((0, 0.3), (0, 1.4), 0.2, 0.17, "steel", segs=10)


def boomerang_spool(s):
    """A boomerang."""
    s.slab([(-2.2, -1.25), (-1.9, -1.65), (-1.45, -1.45), (-0.35, 0.35), (0, 0.6), (0.35, 0.35), (1.45, -1.45), (1.9, -1.65), (2.2, -1.25), (0.75, 1.4), (0, 1.75), (-0.75, 1.4)], 0.42, mat="timber")
    for k in (-1, 1):
        for g in (0.32, 0.62):
            a = Vector((0.55 * k, 1.05, 0)).lerp(Vector((1.85 * k, -1.35, 0)), g)
            s.box(0.95, 0.22, 0.5, a.x, a.y, 0, k * 32, paint="petrol", ch=0.04)
    s.bolts([(0, 1.15)], 0.3, 0.42)


def orbital_flywheel(s):
    """A wheel with scrap that circles it."""
    s.wheel(1.2, 0.7, mat="cast", bore=0.85, segs=28)
    s.wheel(0.35, 0.9, mat="brass", segs=14)
    for i in range(5):
        s.beam(turn(72 * i) * 0.25, turn(72 * i) * 0.95, 0.2, 0.34, "cast")
    s.ring(1.85, 0.07, mat="steel", segs=36, thick=6)
    for i in range(3):
        w = turn(120 * i + 20) * 1.85
        s.rod((w.x * 0.6, w.y * 0.6), (w.x, w.y), 0.07, 0.07, "steel", segs=6)
        s.ball(0.42, w.x, w.y, mat="painted", paint="petrol", segs=14, rings=8)


def prism_splitter(s):
    """A glass prism: one ray in, three out."""
    tri = [(0, 1.45), (-1.35, -0.95), (1.35, -0.95)]
    s.slab(tri, 1.1, paint="frost", ch=0.12)
    for a, b in zip(tri, tri[1:] + tri[:1]):
        for k in (-1, 1):
            s.rod((*a, 0.55 * k), (*b, 0.55 * k), 0.12, 0.12, "brass", segs=6)
    s.rod((-2.3, 0.05), (-0.75, 0.25), 0.13, 0.13, "steel", segs=8)
    for y, paint in ((0.75, "ochre"), (0.1, "petrol"), (-0.55, "cobalt")):
        s.rod((0.7, 0.2), (2.3, y), 0.1, 0.16, "painted", paint, segs=8)


def slag_furnace(s):
    """A crucible that pours."""
    with s.at(0.35, 0.25, 0, 32):
        s.tin([(-1.3, 0), (-1.3, 0.75), (-1.1, 0.95), (0.9, 1.3), (1.15, 1.4), (1.3, 1.3), (1.2, 1.1), (0.7, 1.05), (0.7, 0)], mat="cast", segs=26)
        s.tin([(0.75, 0), (0.85, 1.08)], paint="ochre", wear=0)
        s.tin([(-0.2, 1.1), (-0.15, 1.24), (0.2, 1.3), (0.25, 1.16)], mat="rust", segs=26)
    s.tube([(-1.35, 0.95), (-1.75, 0.55), (-1.85, -0.4), (-1.85, -1.7)], [0.36, 0.33, 0.3, 0.28, 0.26, 0.25, 0.24, 0.23, 0.22, 0.22, 0.22, 0.22, 0.22], "painted", "ochre")
    s.ball(0.55, -1.85, -1.95, mat="painted", paint="ochre", squash=(1.5, 0.45, 1.2), segs=14, rings=6)
    for k in (-1, 1):
        s.wheel(0.32, 0.4, 0.35, 0.25, 1.3 * k, "brass", segs=12)


def basalt_ram(s):
    """A ram's head of iron, with pale horns that fill its outline."""
    s.slab([(-0.7, 1.45), (0.7, 1.45), (0.88, 0.45), (0.56, -1.3), (0.4, -1.95), (-0.4, -1.95), (-0.56, -1.3), (-0.88, 0.45)], 1.25, mat="cast")
    for k in (-1, 1):
        pts = []
        for i in range(24):
            g = i / 23
            a = math.pi * 0.66 - g * math.tau * 0.98
            r = 1.2 - 0.62 * g
            pts.append((k * (1.30 + math.cos(a) * r), 0.35 + math.sin(a) * r, 0))
        s.tube(pts, [0.56 - 0.40 * i / 23 for i in range(24)], "painted", "cream", steps=1, segs=10)
        for z in (0.66, -0.66):
            s.wheel(0.2, 0.12, 0.44 * k, 0.35, z, "brass", segs=8, ch=0.02)


def storm_capacitor(s):
    """A cloud of plate, and the bolt under it."""
    for x, y, r in ((-1.15, 0.85, 0.75), (-0.2, 1.3, 0.95), (0.95, 0.95, 0.85), (0.1, 0.7, 0.8)):
        s.ball(r, x, y, mat="painted", paint="slate", squash=(1, 1, 0.62), segs=18)
    s.box(3.3, 0.35, 0.9, -0.05, 0.25, mat="cast")
    s.slab([(x * 0.7, y * 0.58 - 0.98) for x, y in BOLT], 0.4, paint="frost", ch=0.04, edge=0.05)


def arc_coil(s):
    """A Tesla coil."""
    s.tin([(-2.2, 0), (-2.2, 1.25), (-1.85, 1.25), (-1.8, 0.62), (-1.7, 0.55), (0.75, 0.5), (0.8, 0)], mat="cast")
    s.coil(0.62, -1.6, 0.7, 9, 0.1, mat="brass", segs=5, each=11)
    with s.at(0, 1.3, 0, 0, 1, 90):
        s.ring(1.25, 0.5, mat="steel", segs=26, thick=12)
    s.tin([(0.75, 0.3), (1.3, 0.3), (1.32, 0.85), (1.45, 0.85), (1.47, 0)], mat="steel")
    for k in (-1, 1):
        for a, b in (((1.65 * k, 1.1), (2.0 * k, 0.55)), ((2.0 * k, 0.55), (1.6 * k, 0.2)), ((1.6 * k, 0.2), (2.05 * k, -0.65))):
            s.beam(a, b, 0.17, 0.17, "painted", "frost", ch=0.03)


ALL = [double_feed, slag_rounds, loose_trigger, long_barrel, focus_lens, gatling_heart, sunforged_core, horizon_optic, load_dividend, cross_split,
       spiral_wave, chain_arc, static_burr, frost_barb, pin_setter, ten_pin, hairline_fracture, barrage_spring, overpressure, hot_rivets, impact_driver, ram_plow,
       rime_rounds, galvanic_rounds, fan_spread, helix_drill, domino_wire, last_word, tracer_round, slag_pike, boomerang_spool, orbital_flywheel,
       prism_splitter, slag_furnace, basalt_ram, storm_capacitor, arc_coil]
