"""The Admiral's head: a badger's striped face with its own jaw, lids and brows, under a bicorne."""
import math

import bmesh
from mathutils import Matrix, Vector as V

import common
from brindle_brush import *  # noqa: F403

# (z, half width, height above the axis, height below it, axis height)
SKULL = [(0.74, 0.20, 0.20, 0.16, 1.72), (0.62, 0.56, 0.45, 0.36, 1.73), (0.40, 0.82, 0.62, 0.50, 1.72),
         (0.10, 0.88, 0.67, 0.55, 1.69), (-0.18, 0.81, 0.61, 0.50, 1.66), (-0.40, 0.58, 0.43, 0.29, 1.61),
         (-0.58, 0.40, 0.31, 0.17, 1.57), (-0.76, 0.30, 0.24, 0.12, 1.56), (-0.92, 0.23, 0.18, 0.11, 1.57),
         (-1.01, 0.15, 0.11, 0.09, 1.57)]
# Stripe edges round the head, in degrees from the crown, at each of the same stations.
# The white blaze ends at the first, the black eye stripe at the second, the white cheek at the third.
STRIPES = [(20, 70, 135), (20, 72, 135), (18, 74, 132), (16, 78, 128), (17, 80, 122), (22, 80, 118),
           (30, 80, 118), (40, 82, 120), (48, 86, 125), (55, 90, 130)]
BANDS = (2, 4, 3, 2)


def angles(edges):
    """Vertex angles on one side, crown to chin, with a vertex row on every stripe edge."""
    marks = [0.0, edges[0], edges[1], edges[2], 180.0]
    out = []
    for b, n in enumerate(BANDS):
        out += [marks[b] + (marks[b + 1] - marks[b]) * i / n for i in range(n)]
    return out + [180.0]


def skull_point(row, deg):
    z, w, top, bot, cy = row
    a = math.radians(deg)
    s, c = math.sin(a), math.cos(a)
    e = 0.86
    # The crown is squarer than the rest, so that no daylight shows between it and the hat.
    flat = 0.68 if c >= 0 and z > -0.3 else e
    return V((w * math.copysign(abs(s) ** flat, s), cy + (top if c >= 0 else bot) * math.copysign(abs(c) ** flat, c), z))


def on_muzzle(z, y, out=0.012):
    """The point on his right side of the face at this depth and height."""
    i = next((i for i in range(len(SKULL) - 2) if SKULL[i + 1][0] <= z), len(SKULL) - 2)
    a, b = SKULL[i], SKULL[i + 1]
    t = max(0.0, min(1.0, (a[0] - z) / (a[0] - b[0])))
    _z, w, _top, bot, cy = [x + (yy - x) * t for x, yy in zip(a, b)]
    c = min(1.0, max(0.0, (cy - y) / bot)) ** (1 / 0.86)
    return V((w * math.sqrt(max(0.0, 1 - c * c)) ** 0.86 + out, y, z))


def pelt(c, q):
    """The painted turns of his pelt: cream on top, tan towards the back and round the eyes,
    the dark stripes deepest at the eye and greying out at the nape."""
    base = common.srgb(c) if isinstance(c, str) else c
    nape = max(0.0, min(1.0, (q[2] + 0.05) / 0.65))
    socket = max(0.0, 1.0 - (V((abs(q[0]), q[1], q[2])) - V((EYE.x, EYE.y, EYE.z))).length / 0.40)
    if sum(base) < 1.2:
        return blend(blend(base, FUR_DEEP, socket * 1.5), FUR_GREY, nape * 0.9)
    under = max(0.0, min(1.0, (1.62 - q[1]) / 0.40)) if q[2] > -0.45 else 0.0
    warm = blend(blend(base, FUR_CREAM, under), FUR_TAN, min(1.0, socket * 1.3))
    return blend(blend(warm, FUR_TAN, nape), FUR_GREY, max(0.0, min(1.0, (q[2] - 0.25) / 0.4)))


def head():
    p = part("Head")
    rows = smooth_path([s + t for s, t in zip(SKULL, STRIPES)], 2)
    half = sum(BANDS)
    rings = []
    for row in rows:
        side = angles(row[5:8])
        ring = [skull_point(row[:5], a) for a in side] + [skull_point(row[:5], -a) for a in reversed(side[1:-1])]
        rings.append(ring)
    n = half * 2
    colours = [FUR_WHITE] * BANDS[0] + [FUR_BLACK] * BANDS[1] + [FUR_WHITE] * BANDS[2] + [FUR_CHIN] * BANDS[3]
    def colour(i, k):
        band = k if k < half else n - 1 - k
        # Under the muzzle he is light; the dark below the mouth is all jaw.
        return FUR_CREAM if band >= half - BANDS[3] and rows[i][0] < -0.3 else colours[band]

    skin(p, rings, colour, amount=0.07, shade=pelt)
    # Jowls: one swept clump a side with three soft points, rooted as far down as the jaw.
    for side in (-1, 1):
        outline = [(0.42, 1.76, -0.10), (0.80, 1.80, -0.04), (1.06, 1.68, 0.08), (1.26, 1.57, 0.24),
                   (1.04, 1.45, 0.08), (1.16, 1.27, 0.18), (0.90, 1.22, 0.02), (0.84, 1.00, 0.08),
                   (0.58, 1.11, -0.08), (0.26, 1.16, -0.30)]
        lock(p, [(x * side, y, z) for x, y, z in outline], (0.60 * side, 1.40, -0.08), 0.22, FUR_WHITE,
             fade(FUR_GREY, 0.50, ((0.42 * side, 1.62, -0.2), 0.36)))
    # His stripes run on down the back of his head as locks of fur, over the collar.
    for x, top, low, width, colour in ((0.0, 2.14, 1.42, 0.24, FUR_TAN), (-0.33, 2.16, 1.52, 0.21, FUR_BLACK),
                                       (0.33, 2.16, 1.52, 0.21, FUR_BLACK), (-0.58, 2.04, 1.50, 0.19, FUR_GREY),
                                       (0.58, 2.04, 1.50, 0.19, FUR_GREY)):
        back = 0.80 - abs(x) * 0.45
        tube(p, [(x * 0.8, top, back - 0.20), (x, (top + low) / 2 + 0.06, back + 0.04), (x * 1.15, low, back + 0.05)],
             [width, width * 0.8, 0.006], 7, colour, squash=0.42, up=(0, 0, 1), amount=0.08,
             shade=fade(FUR_GREY, 0.45, ((x, top, back), 0.2)))
    nose(p)
    for side in (-1, 1):
        whiskers(p, side)
        # His upper lip droops to either side of the nose, and the one line of his mouth runs under it,
        # turned hard down at the corners, where the light fur meets the dark of the jaw.
        lip = [V((x * side, y, z)) for x, y, z in
               ((0.02, 1.560, -0.965), (0.19, 1.545, -0.925), (0.36, 1.445, -0.79), (0.49, 1.265, -0.64))]
        girth = [0.105, 0.125, 0.092, 0.020]
        tube(p, lip, girth, 9, FUR_CREAM, up=(0, 0, 1), amount=0.05, shade=fade(FUR_TAN, 0.3, ((0, 1.56, -0.97), 0.25)))
        seam = [q + V((0.004 * side, -r * 0.94 - 0.004, -0.030)) for q, r in zip(lip, girth)]
        seam[0].x = 0.0
        tube(p, seam, [0.028, 0.036, 0.040, 0.016], 5, FUR_DEEP, amount=0.0)
        # The upper fangs, seen when he shouts.
        tube(p, [(0.17 * side, 1.43, -0.91), (0.18 * side, 1.37, -0.95), (0.175 * side, 1.32, -0.945)],
             [0.038, 0.024, 0.004], 6, TOOTH, amount=0.0)
    # The philtrum.
    tube(p, [(0.0, 1.57, -1.075), (0.0, 1.49, -1.04)], [0.018, 0.018], 4, NOSE, amount=0.0)


def nose(p):
    blob(p, (0, 1.665, -1.02), (0.165, 0.11, 0.11), NOSE, seg=12, stacks=7)
    for side in (-1, 1):
        blob(p, (0.066 * side, 1.642, -1.11), (0.038, 0.028, 0.022), "050506", seg=6, stacks=4, amount=0.0)
    blob(p, (-0.052, 1.725, -1.095), (0.045, 0.022, 0.018), "7c7d86", seg=6, stacks=4, amount=0.0)


def whiskers(p, side):
    for n, (y, lift) in enumerate(((1.54, 0.05), (1.48, -0.04), (1.43, -0.14))):
        root = V((0.20 * side, y, -0.83 + 0.05 * n))
        tip = root + V((0.52 * side, lift, 0.10))
        mid = root.lerp(tip, 0.55) + V((0, 0.045, -0.035))
        tube(p, [root, mid, tip], [0.011, 0.008, 0.002], 3, FUR_WHITE, amount=0.0)


def jaw():
    p = part("Jaw")
    keys = [(-0.02, 0.46, 0.08, 0.26, 1.42), (-0.30, 0.40, 0.07, 0.22, 1.40), (-0.55, 0.40, 0.06, 0.18, 1.40),
            (-0.74, 0.28, 0.05, 0.14, 1.41), (-0.86, 0.14, 0.04, 0.09, 1.43), (-0.92, 0.04, 0.02, 0.03, 1.44)]
    rows = smooth_path(keys, 2)
    n = 14
    rings = [[skull_point(row, 360.0 * k / n) for k in range(n)] for row in rows]
    skin(p, rings, lambda i, k: MOUTH if k in (0, n - 1) else FUR_CHIN)
    tube(p, [(0, 1.43, -0.22), (0, 1.445, -0.50), (0, 1.435, -0.70)], [0.13, 0.11, 0.06], 8, TONGUE, squash=0.3)
    for side in (-1, 1):
        tube(p, [(0.10 * side, 1.41, -0.77), (0.105 * side, 1.46, -0.78), (0.105 * side, 1.49, -0.78)],
             [0.03, 0.018, 0.003], 6, TOOTH, amount=0.0)
    # The goatee an admiral would insist on: two layers of locks out of the chin, long behind, short in front.
    for x, root_y, z, tip_y, width, colour in ((-0.17, 1.22, -0.56, 0.97, 0.10, FUR_GREY),
                                              (0.17, 1.22, -0.56, 0.95, 0.10, FUR_GREY),
                                              (0.0, 1.23, -0.60, 0.84, 0.13, FUR_TAN),
                                              (-0.08, 1.24, -0.68, 1.02, 0.09, FUR_CREAM),
                                              (0.09, 1.24, -0.68, 1.00, 0.09, FUR_CREAM)):
        tube(p, [(x, root_y, z + 0.06), (x * 1.25, (root_y + tip_y) / 2 + 0.02, z - 0.07),
                 (x * 1.6, tip_y, z - 0.02)], [width, width * 0.72, 0.004], 7, colour, squash=0.75,
             up=(0, 0, 1), amount=0.07, shade=fade(FUR_GREY, 0.2, ((x, root_y, z), 0.1)))


EYE = V((0.41, 1.90, -0.52))


def eyes():
    """Small amber eyes set in the black stripe, a lid on each cut low and aslant, a heavy brow over it."""
    for side, tag in ((-1, "l"), (1, "r")):
        p = part("Head")
        at = V((EYE.x * side, EYE.y, EYE.z))
        look = V((0.30 * side, 0.02, -1.0)).normalized()
        right = look.cross(V((0, 1, 0))).normalized()
        upward = right.cross(look).normalized()
        frame = Matrix((right, upward, -look)).transposed()
        blob(p, at, (0.175, 0.145, 0.11), EYE_WHITE, seg=12, stacks=7, rot=frame, amount=0.0)
        iris = at + look * 0.085 + right * (0.012 * side) + upward * (-0.012)
        blob(p, iris, (0.105, 0.105, 0.04), IRIS, seg=12, stacks=5, rot=frame, amount=0.0)
        blob(p, iris + look * 0.028, (0.055, 0.062, 0.025), PUPIL, seg=10, stacks=4, rot=frame, amount=0.0)
        blob(p, iris + look * 0.05 + upward * 0.035 - right * 0.03, (0.026, 0.026, 0.012), GLINT, seg=6,
             stacks=3, rot=frame, amount=0.0)
        lid = part("Lids")
        # The upper lid: the top of a slightly larger ball, its edge lower towards the nose.
        rings = []
        for i in range(0, 4):
            a = math.radians(2 + 76 * i / 3)
            ring = []
            for k in range(9):
                u = k / 8.0
                lon = math.radians(-96 + 192 * u)
                drop = (u - 0.5) * 2.0 * -side  # +1 towards the nose
                elev = math.pi / 2 - a * (1.0 + 0.16 * drop)
                local = V((0.19 * math.cos(elev) * math.sin(lon), 0.16 * math.sin(elev),
                           -0.135 * math.cos(elev) * math.cos(lon)))
                ring.append(at + right * local.x + upward * local.y + look * -local.z)
            rings.append(ring)
        under = [[at + (q - at) * 0.93 for q in ring] for ring in rings]
        shell = [ring + list(reversed(inner)) for ring, inner in zip(rings, under)]
        skin(lid, shell, FUR_BLACK, amount=0.04)
        tube(lid, rings[-1], [0.016] * len(rings[-1]), 5, "0d0d10", amount=0.0)
        brow = part("Brows")
        outline = [(0.06, 1.98, -0.72), (0.06, 2.12, -0.73), (0.26, 2.23, -0.73), (0.52, 2.27, -0.65),
                   (0.88, 2.34, -0.42), (0.72, 2.14, -0.49), (0.52, 2.07, -0.64), (0.26, 1.99, -0.71)]
        lock(brow, [(x * side, y, z) for x, y, z in outline], (0.34 * side, 2.12, -0.67), 0.15, BROW,
             fade(FUR_WHITE, 0.3, ((0.30 * side, 2.03, -0.7), 0.14)))


def ears():
    p = part("Head")
    for side in (-1, 1):
        torn = side > 0
        centre = V((0.93 * side, 2.00, 0.00))
        lean = Matrix.Rotation(math.radians(-48 * side), 3, "Z") @ Matrix.Rotation(math.radians(-10 * side), 3, "Y")
        # The ear's outline, counter-clockwise from the front; the torn one has a bite out of it.
        outline = [(-0.20, -0.10), (-0.24, 0.08), (-0.19, 0.24), (-0.08, 0.34), (0.06, 0.35), (0.18, 0.26),
                   (0.24, 0.10), (0.20, -0.10), (0.0, -0.18)]
        if torn:
            outline = [(-0.20, -0.10), (-0.24, 0.08), (-0.19, 0.24), (-0.08, 0.34), (0.0, 0.30), (0.02, 0.12),
                       (0.11, 0.27), (0.18, 0.24), (0.24, 0.08), (0.20, -0.10), (0.0, -0.18)]
        mirror = [(x * side, y) for x, y in outline]
        if side < 0:
            mirror.reverse()

        def ring(scale, z, centre=centre, lean=lean, mirror=mirror):
            return [centre + lean @ V((x * scale * 1.2, (y * scale + 0.02 * (1 - scale)) * 1.2, z)) for x, y in mirror]

        tipped = fade(FUR_DEEP, 0.16, (centre - V((0, 0.2, 0)), 0.34))
        rings = [ring(0.55, 0.11), ring(0.94, 0.075), ring(1.04, 0.0), ring(0.96, -0.075), ring(0.70, -0.085),
                 ring(0.46, -0.035)]
        colours = [FUR_BLACK, FUR_BLACK, FUR_WHITE, FUR_WHITE, SKIN]
        skin(p, rings, lambda i, k: colours[i], caps=(True, True), shade=tipped)


# ---------------------------------------------------------------- hat
# How far the hat rides from where it was drawn: low enough that no daylight shows under it.
HAT_LIFT = -0.05


def hat_edges(u):
    """Lower and upper edge of the bicorne at u from -1 (his left tip) to 1."""
    low = 2.29 + 0.13 * u * u
    high = 2.29 + 1.00 * max(0.0, 1.0 - abs(u) ** 2.1) ** 0.72 + 0.20 * u * u
    return low, max(high, low + 0.015)


def hat_point(u, v, front):
    low, high = hat_edges(u)
    y = low + (high - low) * v
    x = 1.55 * u
    deep = 0.50 * max(0.0, 1.0 - abs(u) ** 1.8) ** 0.55 + 0.035
    belly = math.cos(v * math.pi / 2) ** 0.6 if v < 1.0 else 0.0
    z = 0.06 + (-1 if front else 1) * (0.028 + (deep - 0.028) * belly)
    z += 0.10 * u * u
    return V((x, y - 0.17 * z, z + 0.16 * (y - 2.29)))


def patch(p, u, v, wide, tall, colour, thread):
    """A square of somebody else's cloth sewn over a tear, with its stitches."""
    def at(a, b, lift):
        return hat_point(u + a, v + b, True) + V((0, 0, -lift))
    ring = lambda lift, k: [at(-wide * k, -tall * k, lift), at(wide * k, -tall * k, lift),
                            at(wide * k, tall * k, lift), at(-wide * k, tall * k, lift)]
    skin(p, [ring(-0.02, 1.0), ring(0.022, 0.96)], colour, caps=(True, True), smooth=False, amount=0.1)
    for n in range(8):
        a = -wide + 2 * wide * (n // 2 + 0.5) / 4
        b = tall if n % 2 else -tall
        tube(p, [at(a, b * 0.7, 0.03), at(a + 0.01, b * 1.3, 0.03)], [0.011, 0.011], 3, thread, amount=0.0)


def hat():
    p = part("Hat")
    us = [math.sin((i / 20.0 - 0.5) * math.pi) for i in range(21)]
    vs = [0.0, 0.14, 0.34, 0.60, 0.84, 1.0]
    rings = []
    for u in us:
        ring = [hat_point(u, v, True) for v in vs] + [hat_point(u, v, False) for v in reversed(vs)]
        rings.append(ring)
    n = len(vs)
    skin(p, rings, lambda i, k: HAT_EDGE if k in (0, 2 * n - 2, 2 * n - 1) else HAT, amount=0.09)
    # Braid along the top edge, and a second line just above the brim on the face he shows.
    top = [hat_point(u, 1.0, True) + V((0, 0.012, -0.012)) for u in us]
    tube(p, top, [0.052] * len(top), 6, GOLD, amount=0.0)
    brim = [hat_point(u, 0.1, True) + V((0, 0, -0.02)) for u in us[1:-1]]
    tube(p, brim, [0.033] * len(brim), 4, GOLD_DARK, amount=0.0)
    # Bullion fringe hung from each tip.
    for u in (us[0], us[-1]):
        end = hat_point(u, 0.0, True)
        side = 1 if u > 0 else -1
        blob(p, end, (0.11, 0.09, 0.11), GOLD, seg=8, stacks=5)
        for k in range(4):
            x = end.x + side * (-0.07 + 0.05 * k)
            tube(p, [V((x, end.y - 0.04, end.z - 0.03)), V((x + side * 0.02, end.y - 0.30 + 0.03 * (k % 2), end.z - 0.03))],
                 [0.022, 0.03], 5, GOLD, amount=0.0)
    anchor(p, hat_point(0.0, 0.48, True) + V((0, 0, -0.035)))
    patch(p, 0.50, 0.46, 0.11, 0.16, "4b6b72", "e8d9ae")
    patch(p, -0.62, 0.40, 0.08, 0.14, "7a4a36", "d9c48a")
    plume(p)
    bmesh.ops.translate(p.bm, verts=p.bm.verts, vec=g((0.0, HAT_LIFT, 0.0)))


def disc(p, at, radius, thick, colour, slot="pilot", sides=14):
    ring = lambda r, z: [at + V((r * math.cos(k * math.tau / sides), r * math.sin(k * math.tau / sides), z))
                         for k in range(sides)]
    skin(p, [ring(radius * 0.9, thick * 0.5), ring(radius, 0), ring(radius * 0.9, -thick * 0.5),
             ring(radius * 0.6, -thick * 0.62)], colour, slot=slot, amount=0.0)


def anchor(p, at):
    """The badge: a brass disc with a dark field and a gold anchor standing on it."""
    disc(p, at, 0.25, 0.09, GOLD)
    disc(p, at + V((0, 0, -0.03)), 0.19, 0.06, HAT)
    z = at.z - 0.085

    def line(points, r):
        tube(p, [V((at.x + x, at.y + y, z)) for x, y in points], [r] * len(points), 4, GOLD,
             up=(0, 0, 1), amount=0.0)

    line([(0, 0.085), (0, -0.12)], 0.022)
    line([(-0.075, 0.045), (0.075, 0.045)], 0.018)
    line([(-0.115, -0.025), (-0.09, -0.095), (-0.04, -0.125), (0, -0.13), (0.04, -0.125), (0.09, -0.095),
          (0.115, -0.025)], 0.022)
    ring = [(0.038 * math.cos(k * math.tau / 10), 0.12 + 0.038 * math.sin(k * math.tau / 10)) for k in range(11)]
    line(ring, 0.014)


def plume(p):
    """Three feathers, taken from somebody else's hat; the longest has given up."""
    root = hat_point(-0.22, 1.0, True) + V((0, -0.05, 0.03))
    feathers = (((0.00, 0.62, 0.05), (-0.62, 0.92, 0.14), (-1.08, 0.36, 0.22), 0.17, PLUME),
                ((0.04, 0.60, 0.00), (-0.22, 0.98, 0.02), (-0.66, 0.78, 0.06), 0.15, PLUME),
                ((0.10, 0.42, -0.04), (0.16, 0.74, -0.05), (-0.12, 0.82, -0.06), 0.12, PLUME_TIP))
    pale = fade(PLUME_TIP, 0.3, (root, 0.62))
    for c1, c2, end, width, colour in feathers:
        a, b, c, d = root, root + V(c1), root + V(c2), root + V(end)
        n = 10
        ts = [i / (n - 1) for i in range(n)]
        path = [a * (1 - t) ** 3 + b * 3 * t * (1 - t) ** 2 + c * 3 * t * t * (1 - t) + d * t ** 3 for t in ts]
        radii = [0.012 + width * math.sin(math.pi * min(1.0, t * 0.9 + 0.03)) ** 0.8 for t in ts[:-1]] + [0.008]
        tube(p, path, radii, 6, colour, squash=0.5, up=(0, 0, 1), amount=0.09, shade=pale)
    blob(p, root, (0.11, 0.10, 0.10), GOLD, seg=8, stacks=5)


def build():
    head()
    jaw()
    eyes()
    ears()
    hat()
