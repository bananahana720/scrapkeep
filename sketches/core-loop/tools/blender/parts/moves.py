"""Parts that change how the ball rolls, jumps, dashes and hooks."""
import math

from mathutils import Vector

from shape import round_line, turn


def grip_tread(s):
    """A crawler track round its wheels."""
    far, apart, n = 1.12, 1.05, 16
    straight, bend = apart * 2, math.pi * far
    for i in range(n):
        on = i / n * 2 * (straight + bend)
        side = 1
        if on >= straight + bend:
            on, side = on - straight - bend, -1
        if on < straight:
            x, y, roll = side * (on - apart), side * far, 0 if side > 0 else 180
        else:
            g = math.pi / 2 - (on - straight) / far
            x, y, roll = side * (apart + math.cos(g) * far), side * math.sin(g) * far, math.degrees(g) - 90 + (0 if side > 0 else 180)
        s.box(0.72, 0.26, 1.5, x, y, 0, roll, "steel", ch=0.05)
        w = turn(roll) * 0.2
        s.box(0.16, 0.3, 1.5, x + w.x, y + w.y, 0, roll, "steel", ch=0.04)
    for x in (-apart, apart):
        s.wheel(1.0, 0.9, x, mat="painted", paint="petrol", segs=22)
        s.wheel(0.32, 1.15, x, mat="brass", segs=12)
    s.wheel(0.5, 0.9, 0, -0.3, mat="cast", segs=16)


def live_line(s):
    """A grapnel."""
    s.rod((0, -0.9), (0, 1.35), 0.22, 0.2, "steel")
    s.ring(0.42, 0.13, 0, 1.75, mat="steel", segs=18)
    for k, z in ((-1, 0), (1, 0), (0, 1), (0, -1)):
        pts = [(0, -0.8), (0.45, -1.7), (1.25, -1.75), (1.85, -0.95), (1.95, -0.35)]
        s.tube([(x * k, y, x * z * 0.75) for x, y in pts], [0.25] * 12 + [0.2, 0.16, 0.11, 0.07, 0.03], "steel")
        s.spike((1.5 * k, -0.72, 1.5 * z * 0.75), (1.95 * k, -0.62, 1.95 * z * 0.75), 0.16, "steel")
    s.tin([(-1.1, 0), (-1.1, 0.36), (-0.6, 0.42), (-0.5, 0.3)], paint="petrol", segs=14)
    s.coil(0.3, 0.15, 1.2, 4, 0.12, mat="rope", segs=6)


def vent_baffle(s):
    """A louvre: slats in a frame."""
    for k in (-1, 1):
        s.box(0.45, 4.2, 1.1, 1.85 * k, 0, paint="petrol")
        s.box(3.4, 0.45, 1.1, 0, 1.88 * k, paint="petrol")
    for i in range(5):
        with s.at(0, 1.2 - 0.6 * i, 0, 0, 1, 38):
            s.box(3.4, 0.14, 0.95, mat="steel", ch=0.04)
    s.bolts([(x, y) for x in (-1.85, 1.85) for y in (-1.85, 0, 1.85)], 0.17, 1.1)


def spring_shims(s):
    """A coil spring between two plates."""
    s.box(3.0, 0.4, 2.0, 0, 1.95, mat="cast")
    s.box(3.0, 0.4, 2.0, 0, -1.95, mat="cast")
    s.coil(1.05, -1.75, 1.75, 4, 0.22, paint="petrol", mat="painted", segs=8, each=16)


def drop_weight(s):
    """A cast weight with a ring to lift it by."""
    s.slab([(-1.55, 0.35), (-1.2, 0.75), (1.2, 0.75), (1.55, 0.35), (2.0, -1.75), (1.8, -2.05), (-1.8, -2.05), (-2.0, -1.75)], 1.9, mat="cast", ch=0.14)
    s.box(0.9, 0.5, 0.9, 0, 0.9, mat="cast")
    s.ring(0.62, 0.2, 0, 1.55, mat="steel", segs=20)
    for k in (-1, 1):
        s.box(2.0, 0.28, 0.12, 0, -0.35, 0.96 * k, paint="cream", ch=0.03)
        s.box(2.4, 0.28, 0.12, 0, -1.2, 0.96 * k, paint="cream", ch=0.03)


def grapple_coil(s):
    """A drum of cable with its hook hanging."""
    with s.at(0, 0.7, 0, 90):
        s.tin([(-1.6, 0), (-1.6, 1.4), (-1.35, 1.4), (-1.3, 0.95), (1.3, 0.95), (1.35, 1.4), (1.6, 1.4), (1.6, 0)], paint="petrol", segs=26)
        s.coil(1.05, -1.2, 1.2, 8, 0.15, mat="rope", segs=6, each=14)
    s.rod((-2.05, 0.7), (2.05, 0.7), 0.3, 0.3, "steel")
    s.rod((0.6, -0.2, 0.95), (0.6, -1.2, 0.2), 0.1, 0.1, "rope", segs=6)
    s.tube([(0.6, -1.1), (0.62, -1.45), (0.35, -2.0), (-0.2, -2.0), (-0.4, -1.55)], [0.2] * 9 + [0.19, 0.18, 0.16, 0.14, 0.12, 0.09, 0.06, 0.03], "steel")


def winch_pawl(s):
    """A ratchet wheel and the pawl that holds it."""
    line = []
    n = 14
    for i in range(n):
        for r, g in ((1.72, 0.0), (1.34, 0.12)):
            a = math.tau * (i + g) / n
            line.append((math.cos(a) * r - 0.3, math.sin(a) * r - 0.4))
    s.slab(line, 0.6, mat="steel", ch=0.05, edge=0.08)
    s.wheel(0.95, 0.75, -0.3, -0.4, mat="painted", paint="petrol", segs=22)
    s.wheel(0.36, 1.1, -0.3, -0.4, mat="brass", segs=14)
    s.slab([(1.95, 2.0), (1.45, 2.15), (0.3, 1.1), (0.55, 0.85), (1.0, 1.1), (1.95, 1.45)], 0.7, mat="cast", ch=0.04, edge=0.05)
    s.wheel(0.3, 1.0, 1.6, 1.78, mat="brass", segs=12)


def glide_vane(s):
    """A glider."""
    s.slab([(0, 1.0), (2.25, -0.55), (2.25, -0.95), (0.35, -0.45), (-0.35, -0.45), (-2.25, -0.95), (-2.25, -0.55)], 0.24, mat="canvas")
    s.slab([(0, -1.2), (0.95, -1.95), (0.95, -2.2), (0, -1.85), (-0.95, -2.2), (-0.95, -1.95)], 0.22, paint="petrol", ch=0.03, edge=0.04)
    s.tin([(-2.1, 0), (-2.0, 0.14), (-0.6, 0.3), (1.0, 0.34), (1.7, 0.24), (2.2, 0)], mat="brass", smooth=50, segs=14)
    for k in (-1, 1):
        s.beam((0.2 * k, 0.75, 0.16), (2.1 * k, -0.62, 0.16), 0.12, 0.12, "timber", ch=0.02)
        s.beam((0.2 * k, 0.75, -0.16), (2.1 * k, -0.62, -0.16), 0.12, 0.12, "timber", ch=0.02)


def jet_vent(s):
    """The nozzle of a jet, its flame below."""
    s.tin([(2.1, 0), (2.1, 0.85), (1.9, 1.0), (1.2, 1.05), (0.9, 0.72), (0.55, 0.68), (0.1, 0.95), (-0.55, 1.35), (-0.6, 1.2), (0.1, 0.8), (0.4, 0)][::-1], paint="petrol", segs=26)
    for y in (1.75, 1.2):
        s.tin([(y - 0.12, 1.0), (y - 0.1, 1.14), (y + 0.1, 1.14), (y + 0.12, 1.0)], mat="brass", segs=26)
    s.tin([(-2.25, 0), (-1.6, 0.3), (-0.9, 0.72), (-0.3, 0.85), (0.1, 0.5)], paint="frost", smooth=50, segs=16, wear=0)
    for i in range(8):
        a = math.tau * i / 8
        s.beam((math.cos(a) * 0.9, 0.2, math.sin(a) * 0.9), (math.cos(a) * 1.34, -0.5, math.sin(a) * 1.34), 0.14, 0.14, "cast", ch=0.03)


def backwash(s):
    """A paddle wheel."""
    for z in (-0.6, 0.6):
        s.p.disc((0, 0, z), (0, 0, 1), 1.55, 0.18, 28, "cast", 0, 1.3, 0.04)
    for i in range(8):
        w = turn(45 * i)
        s.beam(w * 0.3, w * 1.6, 0.18, 1.0, "cast")
        s.box(0.24, 0.85, 1.75, w.x * 1.78, w.y * 1.78, 0, 45 * i, "timber", ch=0.05)
    s.wheel(0.5, 1.8, mat="painted", paint="petrol", segs=16)
    s.wheel(0.24, 2.1, mat="brass", segs=10)


def barbed_reel(s):
    """A fish hook, bound with wire."""
    s.ring(0.38, 0.13, 0.75, 1.8, mat="steel", segs=16)
    pts = [(0.75, 1.45), (0.75, -0.4), (0.45, -1.55), (-0.45, -2.0), (-1.3, -1.5), (-1.55, -0.5), (-1.5, 0.1)]
    s.tube(pts, [0.24] * 18 + [0.22, 0.2, 0.17, 0.14, 0.1, 0.06, 0.02], "steel", steps=4)
    s.spike((-1.5, -0.55), (-0.75, -0.95), 0.2, "steel")
    with s.at(0.75, 0.55):
        s.coil(0.3, -0.7, 0.7, 5, 0.12, mat="brass", segs=6)
    for y in (0.95, 0.1):
        s.spike((0.95, y), (1.75, y + 0.35), 0.14, "steel")
        s.spike((0.55, y), (-0.2, y - 0.3), 0.14, "steel")


def faultline_cap(s):
    """A pickaxe."""
    s.beam((0, -2.2), (0, 1.5), 0.42, 0.5, "timber")
    pts = [(-2.2, 0.55), (-1.3, 1.25), (-0.4, 1.55), (0.4, 1.55), (1.3, 1.25), (2.2, 0.55)]
    s.tube(pts, [0.04, 0.1, 0.16, 0.2, 0.24, 0.27, 0.3, 0.33, 0.36, 0.38, 0.4, 0.38, 0.36, 0.33, 0.3, 0.27, 0.24, 0.2, 0.16, 0.1, 0.04], "steel", segs=8)
    s.box(0.85, 0.85, 0.95, 0, 1.55, paint="petrol")


def rivet_seam(s):
    """A heart, riveted together."""
    line = []
    for i in (0, 3, 4, 5, 6, 7, 8, 9, 10, 12, 14, 15, 16, 17, 18, 19, 20, 21):  # none crowd into the notch or the tip
        t = math.tau * i / 24
        line.append((16 * math.sin(t) ** 3 * 0.13, (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t) + 2.5) * 0.13))
    s.slab(line, 0.7, paint="petrol", ch=0.05, edge=0.08)
    s.box(0.75, 3.1, 0.95, 0, -0.35, mat="brass")
    s.bolts([(0, y) for y in (0.8, 0.05, -0.7, -1.45)], 0.2, 0.95, "steel")


ALL = [grip_tread, live_line, vent_baffle, spring_shims, drop_weight, grapple_coil, winch_pawl, glide_vane, jet_vent, backwash, barbed_reel, faultline_cap, rivet_seam]
