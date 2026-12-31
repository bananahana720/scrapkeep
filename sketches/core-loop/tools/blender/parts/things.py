"""Parts that guard, store, pull and pay."""
import math

from mathutils import Vector

from shape import round_line, turn
from guns import BOLT

SHIELD = [(-1.75, 1.75), (0, 2.05), (1.75, 1.75), (1.75, 0.2), (1.3, -1.0), (0, -2.15), (-1.3, -1.0), (-1.75, 0.2)]


def rivet_plating(s):
    """A shield with a plus on it."""
    s.slab(SHIELD, 0.5, paint="petrol")
    s.box(2.0, 0.6, 0.8, 0, 0.45, paint="cream")
    s.box(0.6, 2.0, 0.8, 0, 0.45, paint="cream")
    s.bolts([(-1.35, 1.45), (1.35, 1.45), (0, -1.55)], 0.2, 0.5)


def cracked_plating(s):
    """The same shield, broken across."""
    s.slab([(-1.75, 1.75), (0.1, 2.05), (-0.3, 1.1), (0.35, 0.7), (-0.25, -0.1), (0.15, -0.55), (-0.45, -1.7), (-1.3, -1.0), (-1.75, 0.2)], 0.5, -0.15, 0, 0, 5, "rust")
    s.slab([(0.75, 1.95), (1.75, 1.75), (1.75, 0.2), (1.3, -1.0), (0.2, -2.1), (0.65, -0.6), (0.2, -0.05), (0.85, 0.75), (0.25, 1.15)], 0.5, 0.2, -0.1, 0, -7, "rust")
    s.bolts([(-1.45, 1.25), (1.6, 1.2)], 0.2, 0.5)


def deflect_plate(s):
    """A round shield, and the shot that glances off it."""
    s.dish([(0.0, 1.75), (0.18, 1.72), (0.35, 1.45), (0.5, 0.6), (0.52, 0.0)], -0.25, -0.35, paint="petrol", smooth=40)
    s.ring(1.72, 0.16, -0.25, -0.35, mat="steel", segs=30)
    s.ball(0.42, -0.25, -0.35, mat="brass", squash=(1, 1, 1.6), segs=16)
    a = Vector((1.05, 1.0, 0))
    s.rod((2.25, 0.35), a, 0.1, 0.16, "steel", segs=8)
    s.rod(a, (0.75, 2.2), 0.16, 0.1, "steel", segs=8)
    s.spike((0.9, 1.7), (0.7, 2.4), 0.3, "steel")


def ballast_drum(s):
    """An oil drum, full."""
    prof = [(-2.1, 0), (-2.1, 1.35), (-1.95, 1.42), (-1.85, 1.35), (-0.8, 1.35), (-0.7, 1.46), (-0.6, 1.35), (0.6, 1.35), (0.7, 1.46), (0.8, 1.35), (1.85, 1.35), (1.95, 1.42), (2.1, 1.35), (2.1, 1.25), (1.98, 1.2), (1.98, 0)]
    s.tin(prof, paint="cobalt", segs=28)
    s.tin([(-0.45, 1.36), (0.45, 1.36)], paint="graphite", segs=28, wear=0.2)
    s.tin([(1.9, 0.28), (2.15, 0.28), (2.2, 0)], 0.6, mat="brass", segs=10)


def brace_frame(s):
    """A frame with a cross in it."""
    for k in (-1, 1):
        s.box(0.6, 4.3, 0.9, 1.85 * k, 0, mat="painted", paint="petrol")
        s.box(3.1, 0.6, 0.9, 0, 1.85 * k, mat="painted", paint="petrol")
        s.beam((-1.6, -1.6 * k), (1.6, 1.6 * k), 0.42, 0.5, "steel")
    s.wheel(0.62, 0.95, mat="cast", segs=20)
    s.bolts([(x, y) for x in (-1.85, 1.85) for y in (-1.85, 1.85)] + [(0, 0)], 0.22, 0.95)


def scrap_armor(s):
    """A breastplate of patches."""
    s.slab([(-1.9, 1.55), (-1.15, 2.0), (-0.7, 1.35), (0.7, 1.35), (1.15, 2.0), (1.9, 1.55), (1.45, 0.55), (1.6, -1.2), (1.0, -1.95), (-1.0, -1.95), (-1.6, -1.2), (-1.45, 0.55)], 0.8, mat="steel")
    for x, y, w, h, roll, paint in ((-0.6, 0.45, 1.3, 1.1, 8, "petrol"), (0.75, 0.1, 1.1, 1.3, -6, "cobalt"), (-0.3, -1.05, 1.5, 0.95, -4, "cream")):
        s.box(w, h, 1.0, x, y, 0, roll, paint=paint)
        c = [Vector((sx * (w / 2 - 0.2), sy * (h / 2 - 0.2))) for sx in (-1, 1) for sy in (-1, 1)]
        g = math.radians(roll)
        s.bolts([(x + v.x * math.cos(g) - v.y * math.sin(g), y + v.x * math.sin(g) + v.y * math.cos(g)) for v in c], 0.1, 1.0, "steel")


def crush_guard(s):
    """A miner's helmet."""
    s.tin([(-0.6, 1.95), (-0.45, 2.0), (-0.4, 1.6), (0.2, 1.5), (0.85, 1.2), (1.3, 0.7), (1.48, 0)], paint="cream", smooth=50, segs=28)
    s.tin([(-0.6, 0), (-0.6, 1.95)], mat="cast", wear=0.2, segs=28)
    s.beam((0, 1.45, 0), (0, 1.52, 0), 0.3, 2.0, "steel")
    with s.at(0, 0.45, 1.35):
        s.wheel(0.5, 0.55, mat="brass", segs=16)
        s.wheel(0.36, 0.65, mat="painted", paint="cream", segs=16)
    for k in (-1, 1):
        s.tube([(1.5 * k, -0.55), (1.2 * k, -1.4), (0, -1.85)], 0.09, "canvas", steps=5, segs=6)


def spare_frame(s):
    """A life ring."""
    s.ring(1.6, 0.55, paint="cream", mat="painted", segs=36, thick=12)
    for i in range(4):
        a = math.radians(45 + 90 * i)
        with s.at(math.cos(a) * 1.6, math.sin(a) * 1.6, 0, 45 + 90 * i):
            s.p.lathe([(-0.32, 0.5), (-0.3, 0.62), (0.3, 0.62), (0.32, 0.5)], (0, 0, 0), (0, 1, 0), 14, "painted", "petrol")
    s.ring(2.2, 0.08, mat="rope", segs=36, thick=6)


def spare_cell(s):
    """A battery with its two posts."""
    s.box(3.6, 2.7, 1.7, 0, -0.75, mat="rubber")
    s.box(3.75, 0.5, 1.85, 0, 0.6, paint="petrol")
    for x, mat in ((-1.1, "brass"), (1.1, "steel")):
        s.tin([(0.8, 0.5), (1.05, 0.5), (1.1, 0.36), (1.7, 0.33), (1.75, 0)], x, mat=mat, segs=14)
    for k in (-1, 1):
        s.box(0.95, 0.26, 0.12, 0.9, -0.85, 0.87 * k, paint="cream", ch=0.03)
        s.box(0.95, 0.26, 0.12, -0.9, -0.85, 0.87 * k, paint="cream", ch=0.03)
        s.box(0.26, 0.95, 0.12, -0.9, -0.85, 0.87 * k, paint="cream", ch=0.03)


def cap_relay(s):
    """A knife switch, thrown."""
    s.box(4.2, 0.55, 1.6, 0, -1.8, mat="timber")
    for x in (-1.4, 1.4):
        s.box(0.7, 0.9, 1.1, x, -1.2, mat="brass")
    for z in (-0.3, 0.3):
        s.beam((-1.4, -1.0, z), (0.75, 1.3, z), 0.38, 0.16, "steel", ch=0.04)
    s.beam((0.45, 1.0), (1.55, 2.15), 0.62, 0.8, "painted", "petrol")
    s.wheel(0.26, 1.3, -1.4, -1.0, mat="cast", segs=12)


def sprint_cell(s):
    """A boot with a wing."""
    s.slab([(-1.1, 2.0), (0.25, 2.0), (0.3, 0.1), (1.0, -0.45), (1.75, -0.7), (2.0, -1.15), (2.0, -1.5), (-1.15, -1.5), (-1.25, -0.6)], 1.1, mat="canvas", ch=0.14)
    s.slab([(-1.3, -1.45), (2.1, -1.45), (2.1, -1.85), (-0.2, -1.85), (-0.25, -1.75), (-0.4, -2.1), (-1.3, -2.1)], 1.3, mat="rubber", ch=0.03, edge=0.03)
    s.box(1.55, 0.35, 1.25, -0.42, 1.8, mat="brass")
    for z in (-0.62, 0.62):
        s.slab([(-0.5, 0.35), (-0.75, 1.15), (-2.25, 1.55), (-1.75, 1.05), (-2.05, 0.85), (-1.55, 0.6), (-1.75, 0.3), (-0.95, -0.05)], 0.14, z=z, paint="petrol", ch=0.03, edge=0.06)


def echo_charge(s):
    """The horn of an old gramophone."""
    w = Vector((0.75, 0.66, 0))
    a = Vector((-0.55, -0.55, 0))
    s.p.lathe([(0, 0.2), (0.7, 0.32), (1.4, 0.62), (1.9, 1.1), (2.15, 1.75), (2.2, 1.65), (1.9, 0.95), (1.3, 0.4), (1.2, 0)], a, a + w, 24, "brass", 0, 45)
    s.tube([(-0.5, -0.5), (-1.2, -1.0), (-1.45, -0.6), (-1.2, -0.15), (-0.9, -0.5), (-0.95, -1.4)], 0.2, "brass", steps=5)
    s.box(2.6, 0.75, 1.6, -0.75, -1.8, mat="timber")
    s.box(2.8, 0.2, 1.8, -0.75, -1.38, paint="petrol", ch=0.05)


def overcharge_coil(s):
    """A bulb about to burst."""
    s.tin([(-0.7, 0.55), (-0.45, 0.75), (0.1, 1.3), (0.75, 1.48), (1.4, 1.25), (1.85, 0.7), (2.0, 0)], paint="frost", smooth=50, segs=24, wear=0)
    s.tin([(-2.2, 0), (-2.15, 0.3), (-1.95, 0.6), (-0.65, 0.68), (-0.6, 0)], mat="brass")
    for y in (-1.75, -1.4, -1.05):
        s.tin([(y - 0.1, 0.62), (y, 0.76), (y + 0.1, 0.62)], mat="brass", wear=0.7)
    s.slab([(x * 0.45, y * 0.42 + 0.72) for x, y in BOLT], 3.1, paint="cobalt", ch=0.04, edge=0.05)


def cloak_flask(s):
    """A round flask with a cork."""
    s.ball(1.5, 0, -0.65, mat="painted", paint="cobalt", segs=26, rings=12)
    s.tin([(0.65, 0.5), (1.4, 0.42), (1.45, 0.62), (1.65, 0.62), (1.7, 0.4)], paint="cobalt")
    s.tin([(1.55, 0.38), (2.1, 0.46), (2.15, 0)], mat="timber")
    s.tin([(-0.85, 1.48), (-0.83, 1.58), (-0.47, 1.58), (-0.45, 1.48)], mat="cast", segs=26)
    for i in range(3):
        a = math.tau * i / 3 + 0.5
        s.rod((math.cos(a) * 1.2, -2.2, math.sin(a) * 1.0), (math.cos(a) * 1.35, -0.6, math.sin(a) * 1.35), 0.11, 0.11, "cast", segs=6)


def quick_spool(s):
    """A bobbin of thread."""
    s.tin([(-2.0, 0), (-2.0, 1.55), (-1.8, 1.65), (-1.55, 1.55), (-1.3, 0.7), (1.3, 0.7), (1.55, 1.55), (1.8, 1.65), (2.0, 1.55), (2.0, 0.3), (1.7, 0)], mat="timber", segs=26)
    s.coil(1.0, -1.15, 1.15, 9, 0.17, mat="painted", paint="petrol", segs=6, each=14)
    s.tube([(1.0, -1.1), (1.7, -1.0), (2.0, -1.5), (1.9, -2.1)], 0.1, "painted", "petrol", segs=6)


def pylon_capacitor(s):
    """A power pylon with its insulators."""
    for k in (-1, 1):
        s.beam((1.2 * k, -2.15), (0.2 * k, 2.1), 0.28, 0.34, "steel")
        s.beam((1.0 * k, -1.35), (-0.65 * k, 0.1), 0.2, 0.22, "steel")
        for x, y in ((1.95, 1.35), (1.45, 0.3)):
            s.tin([(y - 1.0, 0), (y - 0.95, 0.3), (y - 0.75, 0.38), (y - 0.65, 0.2), (y - 0.55, 0.34), (y - 0.4, 0.2), (y, 0.12)], x * k, paint="cobalt", segs=14)
    s.box(4.3, 0.28, 0.45, 0, 1.35, mat="steel")
    s.box(3.3, 0.28, 0.45, 0, 0.3, mat="steel")


def runner_overclock(s):
    """A stopwatch."""
    s.wheel(1.5, 0.7, 0, -0.4, mat="painted", paint="cream", segs=32)
    s.ring(1.5, 0.3, 0, -0.4, paint="petrol", mat="painted", segs=32)
    s.tin([(1.3, 0.28), (1.75, 0.28), (1.78, 0.52), (2.15, 0.52), (2.2, 0)], mat="brass", segs=16)
    for k in (-1, 1):
        s.rod((1.15 * k, 0.9), (1.6 * k, 1.4), 0.2, 0.3, "brass")
        for i in range(12):
            w = turn(30 * i) * 1.12
            s.box(0.09, 0.24, 0.05, w.x, w.y - 0.4, 0.36 * k, 30 * i, "cast", ch=0.01)
        s.beam((0, -0.4, 0.4 * k), (0, 0.55, 0.4 * k), 0.16, 0.1, "cast", ch=0.02)
        s.beam((0, -0.4, 0.4 * k), (0.6, 0.0, 0.4 * k), 0.16, 0.1, "cast", ch=0.02)


def magnet_spool(s):
    """A horseshoe magnet."""
    line = [(-1.7, -1.3), (-1.7, 0.35)] + [(-math.cos(math.pi * i / 14) * 1.7, 0.35 + math.sin(math.pi * i / 14) * 1.7) for i in range(1, 14)] + [(1.7, 0.35), (1.7, -1.3)]
    line += [(0.7, -1.3), (0.7, 0.35)] + [(math.cos(math.pi * i / 10) * 0.7, 0.35 + math.sin(math.pi * i / 10) * 0.7) for i in range(1, 10)] + [(-0.7, 0.35), (-0.7, -1.3)]
    s.slab(line, 1.0, paint="cobalt")
    for k in (-1, 1):
        s.box(1.06, 0.85, 1.06, 1.2 * k, -1.65, mat="steel")


def magnet_coil(s):
    """The magnet of a scrap crane on its three chains."""
    s.tin([(-1.7, 0), (-1.7, 1.75), (-1.55, 1.95), (-0.95, 1.95), (-0.75, 1.7), (-0.6, 0.8), (-0.35, 0.7), (-0.3, 0)], paint="petrol", segs=30)
    s.tin([(-1.45, 1.96), (-1.1, 1.96)], mat="brass", wear=0.5, segs=30)
    s.ring(0.36, 0.12, 0, 1.85, mat="steel", segs=16)
    for i in range(3):
        a = math.tau * i / 3 + math.pi / 6
        s.chain((math.cos(a) * 1.5, -0.7, math.sin(a) * 1.5), (0, 1.55, 0), 7, 0.3)
    for x, y, roll in ((-1.0, -1.95, 20), (0.25, -2.0, -12), (1.1, -1.9, 35)):
        s.box(0.75, 0.35, 0.4, x, y, 0, roll, "rust", ch=0.05)


def fast_hands(s):
    """An open glove with a coin in it."""
    s.box(1.8, 1.6, 0.8, 0, -0.6, mat="canvas", ch=0.18)
    for i, far in enumerate((1.5, 1.95, 1.85, 1.35)):
        w = turn(19 - 12.6 * i)
        foot = Vector((-0.66 + 0.44 * i, 0.0, 0))
        s.rod(foot, foot + w * far, 0.27, 0.22, "canvas", ch=0.15)
    s.rod((0.6, -1.0), (1.8, 0.0), 0.34, 0.25, "canvas", ch=0.15)
    s.tin([(-2.15, 0), (-2.15, 1.0), (-1.4, 0.85), (-1.35, 0)], paint="petrol")
    s.wheel(0.55, 1.05, 0, -0.5, mat="brass", segs=20)


def beacon_lamp(s):
    """A lighthouse with its beam."""
    s.tin([(-2.2, 0), (-2.2, 1.0), (-2.0, 0.95), (0.55, 0.55), (0.6, 0)], paint="cream")
    for y in (-1.6, -0.6):
        r = 0.95 - (y + 2.0) * 0.157
        s.tin([(y, r + 0.03), (y + 0.5, r - 0.05)], paint="red_lead", wear=0.4)
    s.tin([(0.5, 0), (0.5, 0.85), (0.72, 0.85), (0.75, 0.0)], mat="cast")
    s.tin([(0.7, 0.42), (1.45, 0.42)], mat="brass", segs=10)
    s.tin([(1.4, 0), (1.4, 0.75), (1.5, 0.75), (2.15, 0.06), (2.2, 0)], paint="petrol", segs=14)
    for k in (-1, 1):
        s.slab([(0.4 * k, 0.95), (2.15 * k, 0.7), (2.15 * k, 1.55), (0.4 * k, 1.25)][::k], 0.3, paint="cream", ch=0.04, edge=0.05)


def echo_locator(s):
    """Waves that go out from one point."""
    s.ball(0.42, 0, -1.6, mat="brass", segs=16)
    for r, thick in ((0.95, 0.2), (1.8, 0.23), (2.65, 0.26)):
        s.tube([(math.sin(math.radians(g)) * r, -1.6 + math.cos(math.radians(g)) * r) for g in range(-46, 47, 7)], thick, "painted", "petrol", 1, 10)
    s.rod((0, -1.6), (0, 1.05), 0.08, 0.08, "cast", segs=8)
    s.box(1.6, 0.3, 0.9, 0, -2.1, mat="cast")


def cache_key(s):
    """An old iron key."""
    s.ring(0.85, 0.24, -0.0, 1.25, mat="brass", segs=24)
    s.rod((0, 0.45), (0, -2.2), 0.24, 0.24, "brass")
    s.tin([(0.05, 0.24), (0.1, 0.42), (0.3, 0.42), (0.35, 0.24)], mat="brass", segs=14)
    s.slab([(0.1, -1.0), (1.25, -1.0), (1.25, -1.35), (0.85, -1.35), (0.85, -1.55), (1.25, -1.55), (1.25, -2.0), (0.1, -2.0)], 0.36, mat="brass", ch=0.05, edge=0.08)


def re_rack(s):
    """Balls in their triangle."""
    c = [Vector((0, 2.2, 0)), Vector((-2.15, -1.6, 0)), Vector((2.15, -1.6, 0))]
    for a, b in zip(c, c[1:] + c[:1]):
        s.beam(a, b, 0.34, 0.8, "timber")
    paints = ["petrol", "ochre", "cream", "cobalt", "red_lead", "graphite"]
    n = 0
    for row in range(3):
        for i in range(row + 1):
            s.ball(0.52, (i - row / 2) * 1.06, 0.85 - row * 0.94, mat="painted", paint=paints[n], segs=16, rings=8)
            n += 1


def synergy_lens(s):
    """A pair of spectacles."""
    for k in (-1, 1):
        s.ring(0.95, 0.18, 1.2 * k, 0, mat="brass", segs=26)
        s.ball(0.85, 1.2 * k, 0, mat="painted", paint="petrol" if k < 0 else "cobalt", squash=(1, 1, 0.2), segs=22)
        s.tube([(2.1 * k, 0.2), (2.3 * k, 0.6), (2.15 * k, 1.2)], 0.12, "brass")
    s.tube([(-0.35, 0.2), (0, 0.5), (0.35, 0.2)], 0.14, "brass")


def par_chip(s):
    """A chequered flag."""
    s.rod((-1.7, -2.2), (-1.7, 2.2), 0.16, 0.16, "steel")
    s.ball(0.26, -1.7, 2.2, mat="brass", segs=12, rings=6)
    for i in range(4):
        for j in range(3):
            s.box(0.92, 0.82, 0.24, -1.1 + 0.9 * i, 1.7 - 0.8 * j + 0.16 * math.sin(i * 1.6), 0.1 * math.sin(i * 1.6), paint="cream" if (i + j) % 2 else "graphite", ch=0.04)


def halo_rig(s):
    """A ball with a crown of satellites."""
    s.ball(0.95, mat="painted", paint="petrol", segs=24)
    s.ring(1.85, 0.12, mat="brass", tilt=62, segs=36)
    s.rod((-1.85, 0), (1.85, 0), 0.08, 0.08, "brass", segs=8)
    for i in range(6):
        a = math.tau * i / 6 + 0.26
        t = math.radians(62)
        s.ball(0.36, math.cos(a) * 1.85, math.sin(a) * 1.85 * math.cos(t), math.sin(a) * 1.85 * math.sin(t), "steel", segs=12, rings=7)


def second_bell(s):
    """Two bells on one yoke, swinging against each other."""
    s.box(4.2, 0.45, 0.8, 0, 1.75, mat="timber")
    s.bolts([(-1.05, 1.75), (1.05, 1.75)], 0.2, 0.8)
    for k in (-1, 1):
        with s.at(1.05 * k, 1.5, 0, 16 * k, 0.95):
            s.tin([(0, 0), (0, 0.24), (-0.3, 0.3), (-0.42, 0.62), (-0.8, 0.78), (-1.9, 0.92), (-2.5, 1.12), (-3.0, 1.45), (-3.15, 1.42), (-3.1, 1.25), (-2.4, 0.9), (-1.0, 0.6), (-0.9, 0)][::-1], mat="brass", smooth=45, segs=24)
            s.rod((0, -1.0), (0, -3.1), 0.08, 0.1, "steel", segs=6)
            s.ball(0.3, 0, -3.3, mat="cast", segs=12, rings=7)


def long_leash(s):
    """A snap hook on a coil of rope."""
    for r, z in ((1.25, 0.18), (1.5, -0.12), (1.32, -0.35)):
        s.ring(r, 0.2, 0.25, -0.75, z, mat="rope", segs=30, thick=8)
    s.box(0.55, 0.95, 1.1, 0.25, -2.05, mat="canvas", ch=0.1)
    s.tube([(-0.95, 0.0), (-1.15, 0.7)], 0.2, "rope", steps=1)
    with s.at(-1.0, 1.35, 0, 18):
        s.tube([(0.45, 0.55), (0.35, 0.85), (-0.1, 0.9), (-0.45, 0.6), (-0.45, -0.5), (-0.1, -0.8), (0.35, -0.7), (0.45, -0.4)], 0.17, "steel", steps=4)
        s.rod((0.45, -0.45), (0.45, 0.6), 0.14, 0.14, "brass", segs=8)


def thin_pickings(s):
    """The bones of a fish."""
    s.tube([(1.0, 0), (-1.6, 0)], 0.15, "painted", "cream", 1)
    for i in range(6):
        x = 0.65 - 0.4 * i
        h = 1.15 - 0.15 * i
        for k in (-1, 1):
            s.beam((x, 0), (x - 0.35, h * k), 0.17, 0.2, "painted", "cream", ch=0.04)
    s.slab([(0.85, 0.8), (1.55, 0.7), (2.25, 0.05), (1.75, -0.2), (2.05, -0.45), (1.55, -0.75), (0.85, -0.8)], 0.55, paint="cream", holes=[round_line(0.2, 10, (1.45, 0.28))], ch=0.02, edge=0.02)
    s.slab([(-1.5, 0), (-2.25, 1.0), (-1.95, 0), (-2.25, -1.0)], 0.3, paint="cream", ch=0.05, edge=0.07)


def slack_coil(s):
    """A spring that has lost its strength."""
    s.box(2.4, 0.4, 1.8, -0.6, -1.95, mat="rust")
    s.coil(0.85, -1.75, 0.6, 3.2, 0.2, x=-0.6, mat="rust", segs=8, lean=1.0)
    s.tube([(0.66, 0.6, 0.8), (1.25, 0.85, 0.5), (1.4, 1.6), (0.7, 2.1), (0.2, 1.6), (0.9, 1.1), (1.8, 0.7), (2.1, -0.4)], 0.2, "rust", steps=5)


ALL = [rivet_plating, cracked_plating, deflect_plate, ballast_drum, brace_frame, scrap_armor, crush_guard, spare_frame, spare_cell, cap_relay, sprint_cell,
       echo_charge, overcharge_coil, cloak_flask, quick_spool, pylon_capacitor, runner_overclock, magnet_spool, magnet_coil, fast_hands, beacon_lamp, echo_locator,
       cache_key, re_rack, synergy_lens, par_chip, halo_rig, second_bell, long_leash, thin_pickings, slack_coil]
