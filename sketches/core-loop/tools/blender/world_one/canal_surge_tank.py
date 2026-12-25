"""The surge tank that breaks loose and rolls down ahead of the ball, and the chocks that held it.

surge_tank        a riveted iron drum on its side, 7 across and 8 long, axis along x. It rolls, so it
                  is finished all round: three courses, butt straps and rivet hoops, dished heads, a
                  manway, a hazard band and big stencilled numbers that show it turning
surge_tank_chock  one of five timber chocks; its hollow face takes the drum's curve

The tank's pivot is the middle of its axis. A chock's pivot is the floor under that axis, so it goes
at the tank's own (x, z), shifted along x to its place; turn it 180 degrees for the far side.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/world_one/canal_surge_tank.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _canal_common as c  # noqa: E402
from _canal_common import TAU, V, g, kit, mix, noise, shade  # noqa: E402

RECIPE = "canal_surge_tank.py"
R = 3.5
HALF = 4.0
SEGS = 36
COURSES = [-3.4, -1.2, 1.2, 3.4]
# Rust on the sluice iron slot.
BLOOM = "8a6246"


def round_point(x, a, r=R):
    """On the drum: a turns from the top (0) towards +z."""
    return V(x, r * math.cos(a), r * math.sin(a))


def out(a):
    return V(0.0, math.cos(a), math.sin(a))


def shell(b):
    profile = [(-HALF, 1.7), (-3.93, 2.55), (-3.77, 3.12), (-3.57, 3.43), (-3.4, 3.49), (-2.3, 3.5), (-1.2, 3.49),
               (-1.19, 3.46), (0.0, 3.46), (1.19, 3.46), (1.2, 3.49), (2.3, 3.5), (3.4, 3.49), (3.57, 3.43),
               (3.77, 3.12), (3.93, 2.55), (HALF, 1.7)]
    rings = [[round_point(x, TAU * k / SEGS, r) for k in range(SEGS)] for x, r in profile]

    def paint(seg, side):
        plate = (max(0, min(seg, len(profile) - 2)), side // 4)
        tone = 0.86 + 0.2 * noise("tank", *plate)
        return shade(c.PLATE_DARK if noise("patch", *plate) > 0.82 else c.PLATE, tone)

    faces = c.loft(b, "sluice_iron", rings, paint, smooth=False)
    # Rust has come through in patches, thickest beside the seams and on the heads.
    for i, f in enumerate(faces[:(len(profile) - 1) * SEGS]):
        seg, side = divmod(i, SEGS)
        x = (profile[seg][0] + profile[seg + 1][0]) / 2.0
        near = min(abs(x - s) for s in COURSES) < 0.9 or abs(x) > 3.6
        if noise("rust", seg, (side + seg % 2) // 2) > (0.66 if near else 0.88):
            b.p.paint([f], "sluice_iron", shade(BLOOM, 0.8 + 0.4 * noise("bloom", seg, side)))


def hoop(b, mat, x0, x1, r_in, r_out, colour, segs=SEGS):
    """A closed band round the drum. colour is one colour or fn(k)."""
    corners = [(x0, r_in), (x0, r_out), (x1, r_out), (x1, r_in)]
    rows = [[b.bm.verts.new(g(round_point(x, TAU * k / segs, r))) for x, r in corners] for k in range(segs)]
    faces = []
    for k in range(segs):
        tone = colour(k) if callable(colour) else colour
        for i in range(4):
            j = (i + 1) % 4
            f = b.bm.faces.new((rows[k][i], rows[k][j], rows[(k + 1) % segs][j], rows[(k + 1) % segs][i]))
            b.p.paint([f], mat, tone)
            faces.append(f)
    return c.solid(b, faces)


def seams(b):
    """The four riveted hoops and each course's long strap, staggered."""
    for n, x in enumerate(COURSES):
        hoop(b, "sluice_iron", x - 0.16, x + 0.16, R - 0.08, R + 0.035, c.IRON)
        for k in range(26):
            a = TAU * (k + 0.5 * (n % 2)) / 26
            at = round_point(x, a, R + 0.035)
            run = None
            if noise("seam", n, k) > 0.7:
                edge = 1.0 if x < 0 else -1.0
                run = [(round_point(x + 0.1 * edge, a, R + 0.038), 0.045),
                       (round_point(x + 0.5 * edge, a, R + 0.004), 0.0)]
            b.bolt("sluice_iron", at, out(a), 0.085, c.IRON_EDGE, h=0.045, drip=run, drip_color=c.RUST_DARK)
    for n, (x0, x1) in enumerate(zip(COURSES, COURSES[1:])):
        a = (0.55, 2.9, 4.6)[n]
        half = 0.035
        rings = [[round_point(x, a + s * half, r) for s, r in ((-1, R - 0.08), (-1, R + 0.025), (1, R + 0.025),
                                                              (1, R - 0.08))] for x in (x0 + 0.1, x1 - 0.1)]
        c.loft(b, "sluice_iron", rings, c.IRON)
        for i in range(4):
            x = x0 + (x1 - x0) * (i + 0.5) / 4.0
            b.bolt("sluice_iron", round_point(x, a, R + 0.025), out(a), 0.08, c.IRON_EDGE, h=0.04)


def heads(b):
    """Both ends: a rivet circle, a boss at the middle, and on one a manway, on the other a drain."""
    for side in (-1, 1):
        x = side * HALF
        for k in range(22):
            a = TAU * k / 22
            b.bolt("sluice_iron", V(x, 1.45 * math.cos(a), 1.45 * math.sin(a)), (side, 0, 0), 0.085, c.IRON_EDGE,
                   h=0.045)
        # Stiffeners, so a turning end can be seen to turn.
        for k in range(4):
            a = TAU * k / 4 + 0.35
            b.beam("sluice_iron", (x, 0.45 * math.cos(a), 0.45 * math.sin(a)),
                   (x, 1.62 * math.cos(a), 1.62 * math.sin(a)), 0.16, 0.09,
                   color=c.IRON_EDGE if k == 0 else c.PLATE_DARK)
    b.cyl("sluice_iron", (HALF - 0.05, 0, 0), (HALF + 0.14, 0, 0), 0.5, 14, c.IRON, smooth=False)
    for k in range(8):
        a = TAU * k / 8
        b.bolt("sluice_iron", (HALF + 0.14, 0.36 * math.cos(a), 0.36 * math.sin(a)), (1, 0, 0), 0.07, c.IRON_EDGE)
    b.beam("sluice_iron", (HALF + 0.17, -0.3, 0), (HALF + 0.17, 0.3, 0), 0.1, color=c.PAINT_RUST)
    b.cyl("sluice_iron", (-HALF + 0.05, 0, 0), (-HALF - 0.16, 0, 0), 0.34, 10, c.IRON_DARK, smooth=False)
    b.cyl("sluice_iron", (-HALF - 0.14, 0, 0), (-HALF - 0.24, 0, 0), 0.44, 10, c.PAINT_RUST, smooth=False)


def on_drum_stroke(b, mat, path, width, colour, key, wear=0.3):
    """A painted line lying round the drum: path is (x, a) points."""
    for s, ((x0, a0), (x1, a1)) in enumerate(zip(path, path[1:])):
        length = math.hypot(x1 - x0, (a1 - a0) * R)
        steps = max(1, int(math.ceil(length / 0.3)))
        dx, da = (x1 - x0) / length, (a1 - a0) * R / length
        # Across the line, in the same (along x, round the drum) terms.
        px, pa = -da * width / 2.0, dx * width / 2.0 / R
        for i in range(steps):
            if noise(key, s, i) < wear * 0.3:
                continue
            ends = []
            for u in ((i - (0.3 if i == 0 else 0.0)) / steps, (i + (1.3 if i == steps - 1 else 1.0)) / steps):
                x, a = x0 + (x1 - x0) * u, a0 + (a1 - a0) * u
                ends.append([round_point(x - px, a - pa, R - 0.06), round_point(x - px, a - pa, R + 0.018),
                             round_point(x + px, a + pa, R + 0.018), round_point(x + px, a + pa, R - 0.06)])
            c.loft(b, mat, ends, colour)


def stencil(b, text, x_mid, a_mid, height):
    """A number painted on the drum, upright when its patch faces -z with x running to the reader's left."""
    unit = height / 4.0
    width = len(text) * 2.0 * unit + (len(text) - 1) * unit
    for n, ch in enumerate(text):
        left = x_mid + width / 2.0 - n * 3.0 * unit
        for j, path in enumerate(c.DIGITS[ch]):
            # Higher on the glyph is nearer the top of the drum.
            pts = [(left - x * unit, a_mid + (height / 2.0 - y * unit) / R * (1 if a_mid > math.pi else -1))
                   for x, y in path]
            on_drum_stroke(b, "dam_concrete", pts, height * 0.15, c.PAINT_WHITE, (text, a_mid, n, j))


def tank():
    root = kit.node("SurgeTankModel")
    b = c.Build("SurgeTank")
    shell(b)
    seams(b)
    heads(b)
    stencil(b, "4", 0.0, TAU * 0.76, 2.1)
    stencil(b, "4", 0.0, TAU * 0.26, 2.1)
    # A hazard band by the drain end.
    hoop(b, "dam_concrete", 2.15, 2.75, R - 0.1, R + 0.012, lambda k: shade(c.PAINT_RUST, 0.8 + 0.3 * noise("band", k)) if noise("worn", k) > 0.3 else c.PLATE_DARK)
    # The torn stubs of the pipes it was joined by.
    for x, a in ((-2.4, 0.15), (0.6, 3.5)):
        base = round_point(x, a, R - 0.1)
        b.cyl("sluice_iron", base, round_point(x, a, R + 0.14), 0.42, 12, c.IRON_DARK, smooth=False)
        b.cyl("sluice_iron", round_point(x, a, R + 0.02), round_point(x, a, R + 0.1), 0.55, 12, c.PAINT_RUST, smooth=False)
        for k in range(6):
            turn = TAU * k / 6
            d = V(math.cos(turn), -math.sin(turn) * math.sin(a), math.sin(turn) * math.cos(a)) * 0.48
            b.bolt("sluice_iron", round_point(x, a, R + 0.1) + d, out(a), 0.055, c.IRON_EDGE, h=0.025)
    b.done(parent=root)
    boxes = c.Boxes()
    boxes.shape("drum", "SurgeTank", shape="cylinder", axis="x", center=[0, 0, 0], radius=R + 0.035,
                height=HALF * 2)
    c.ship(root, "surge_tank", "park_large", RECIPE,
           "Riveted iron drum: three courses, strapped seams with rivets, rust bloom, dished ends with a manway and "
           "a drain, hazard band, stencilled 4 twice, torn pipe stubs", "middle of the drum's axis, which lies "
           "along x; it rolls towards +z", boxes)


def chock():
    root = kit.node("SurgeTankChockModel")
    b = c.Build("SurgeTankChock")
    boxes = c.Boxes()

    def under(z):
        """The drum's underside z from its axis, when its axis stands R above the floor."""
        return R - math.sqrt(R * R - z * z)

    hollow = [(z, under(z)) for z in (1.3, 1.65, 2.0, 2.35, 2.6)]
    profile = [(1.3, 0.0)] + hollow + [(3.15, under(2.6)), (3.65, 0.3), (3.65, 0.0)]
    for n, (x0, x1) in enumerate(((-0.6, -0.02), (0.02, 0.6))):
        rings = [[V(x, y, z) for z, y in profile] for x in (x0, x1)]
        c.loft(b, "canal_timber", rings, lambda seg, side, n=n: shade(c.TIMBER, (0.8 if seg < 0 or seg > 0 else 1.0)
                                                                   * (0.9 + 0.25 * noise("chock", n, side))))
    top = under(2.6)
    # A strap over the back, pinned down, and the ring a ram catches.
    for x in (-0.34, 0.34):
        for p, q in (((x, top + 0.02, 2.6), (x, top + 0.02, 3.17)), ((x, top + 0.02, 3.15), (x, 0.3, 3.67)),
                     ((x, 0.32, 3.66), (x, 0.0, 3.66))):
            b.beam("sluice_iron", p, q, 0.14, 0.07, color=c.IRON)
        b.bolt("sluice_iron", (x, top + 0.055, 2.88), (0, 1, 0), 0.075, c.IRON_EDGE)
        b.bolt("sluice_iron", (x, 0.16, 3.695), (0, 0, 1), 0.065, c.IRON_EDGE)
    ring = [(0.3 * math.sin(TAU * k / 12), 0.56 + 0.3 * math.cos(TAU * k / 12), 3.56) for k in range(13)]
    b.tube("sluice_iron", ring, 0.055, 6, c.PAINT_RUST, caps=False)
    for x in (-0.6, 0.6):
        side = 1.0 if x > 0 else -1.0
        b.bolt("sluice_iron", (x, 0.3, 2.5), (side, 0, 0), 0.11, c.IRON_EDGE, h=0.07)
        c.stroke(b, "sluice_iron", [(x, 0.12, 1.9), (x, under(2.3) - 0.1, 2.5), (x, 0.12, 3.1)], 0.12, (side, 0, 0),
                 c.PAINT_WHITE, key=("chock", side), wear=0.3)
    b.done(parent=root)
    boxes.shape("chock", "SurgeTankChock", shape="convex",
                points=[[x, round(y, 3), z] for x in (-0.6, 0.6) for z, y in profile])
    c.ship(root, "surge_tank_chock", "prop", RECIPE,
           "A two-piece timber chock with a hollow face for the drum, an iron strap, a red pull ring and side "
           "arrows", "floor under the tank's axis: place at the tank's x and z; 180 degrees for the far side", boxes)


tank()
chock()
