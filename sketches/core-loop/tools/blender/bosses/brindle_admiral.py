"""Admiral Brindle, a badger: built and vertex-painted like the pilots.

Points are written in Godot's frame (y up, -z forward), the frame the fight code poses him in.
Every part belongs to one joint, which becomes its bone.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/bosses/brindle_admiral.py
      [-- --out DIR]
"""
import math
import os
import sys

import bmesh
from mathutils import Matrix, Vector as V, noise as mnoise

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common  # noqa: E402

FUR_BLACK = "25262a"
FUR_WHITE = "ece3cf"
FUR_GREY = "77736d"
FUR_CHIN = "3b3734"
FUR_CREAM = "d9cdb2"
BROW = "aaa396"
NOSE = "17161a"
EYE_WHITE = "f0e2bd"
IRIS = "d9801f"
PUPIL = "140f0c"
GLINT = "fffaf0"
SKIN = "9a6a62"
MOUTH = "571f20"
TONGUE = "c4685f"
TOOTH = "efe6cc"
HAT = "222c42"
HAT_EDGE = "303c58"
GOLD = "dfae3f"
GOLD_DARK = "a9762a"
PLUME = "c2452f"
PLUME_TIP = "ead9b4"

parts = {}


def g(p):
    return V((p[0], -p[2], p[1]))


def part(joint):
    if joint not in parts:
        parts[joint] = common.Part(joint)
    return parts[joint]


def toned(colour, p, amount=0.05, size=7.0):
    """The hand-painted unevenness of fur and felt: value only, no direction, no shadow."""
    base = common.srgb(colour) if isinstance(colour, str) else colour
    k = 1.0 + amount * mnoise.noise(V((p[0] * size, p[1] * size, p[2] * size * 0.5)))
    return tuple(max(0.0, min(1.0, c * k)) for c in base)


def face(p, points, colour, slot="pilot", smooth=True, amount=0.05):
    verts = [p.bm.verts.new(g(q)) for q in points]
    f = p.bm.faces.new(verts)
    f.smooth = smooth
    p.paint([f], slot, colour)
    if amount:
        for loop, q in zip(f.loops, points):
            loop[p.col] = common.rgba(toned(colour, q, amount))
    return f


def skin(p, rings, colour, slot="pilot", caps=(True, True), smooth=True, amount=0.05, shade=None):
    """A closed smooth surface through rings of equal length. colour is one colour or fn(i, k);
    shade(colour, point) paints gradients from vertex to vertex."""
    pick = colour if callable(colour) else (lambda _i, _k: colour)
    verts = [[p.bm.verts.new(g(q)) for q in ring] for ring in rings]
    n = len(rings[0])

    def paint(f, c, points):
        f.smooth = smooth
        p.paint([f], slot, c)
        if amount or shade:
            for loop, q in zip(f.loops, points):
                loop[p.col] = common.rgba(toned(shade(c, q) if shade else c, q, amount))

    for i in range(len(rings) - 1):
        for k in range(n):
            j = (k + 1) % n
            quad = (verts[i][k], verts[i][j], verts[i + 1][j], verts[i + 1][k])
            paint(p.bm.faces.new(quad), pick(i, k), (rings[i][k], rings[i][j], rings[i + 1][j], rings[i + 1][k]))
    if caps[0]:
        paint(p.bm.faces.new(list(reversed(verts[0]))), pick(0, 0), list(reversed(rings[0])))
    if caps[1]:
        paint(p.bm.faces.new(verts[-1]), pick(len(rings) - 2, 0), rings[-1])


def smooth_path(keys, per=3):
    """Catmull-Rom through tuples of numbers."""
    out = []
    pts = [keys[0]] + list(keys) + [keys[-1]]
    for i in range(1, len(pts) - 2):
        a, b, c, d = pts[i - 1], pts[i], pts[i + 1], pts[i + 2]
        for s in range(per):
            t = s / per
            out.append(tuple(0.5 * (2 * b[j] + (c[j] - a[j]) * t + (2 * a[j] - 5 * b[j] + 4 * c[j] - d[j]) * t * t
                                    + (3 * b[j] - a[j] - 3 * c[j] + d[j]) * t * t * t) for j in range(len(b))))
    out.append(keys[-1])
    return out


def tube(p, path, radii, sides, colour, slot="pilot", squash=1.0, up=(0, 1, 0), amount=0.04, shade=None):
    """A rounded tapering form along a path; squash flattens it towards `up`."""
    path = [V(q) for q in path]
    rings = []
    for i, at in enumerate(path):
        along = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        side = along.cross(V(up)).normalized()
        if side.length < 0.5:
            side = along.cross(V((1, 0, 0))).normalized()
        lift = side.cross(along).normalized()
        r = radii[i]
        rings.append([at + side * (r * math.cos(k * math.tau / sides)) + lift * (r * squash * math.sin(k * math.tau / sides))
                      for k in range(sides)])
    skin(p, rings, colour, slot=slot, amount=amount, shade=shade)


def blob(p, at, radii, colour, slot="pilot", seg=12, stacks=7, rot=None, amount=0.04):
    at = V(at)
    m = rot or Matrix.Identity(3)
    rings = []
    for i in range(1, stacks):
        a = math.pi * i / stacks
        rings.append([at + m @ V((radii[0] * math.sin(a) * math.cos(k * math.tau / seg), -radii[1] * math.cos(a),
                                  radii[2] * math.sin(a) * math.sin(k * math.tau / seg))) for k in range(seg)])
    skin(p, rings, colour, slot=slot, amount=amount)


def lock(p, outline, middle, thick, colour, shade):
    """A cushion of fur with its points cut into the outline: what a brush draws as one clump."""
    middle = V(middle)
    # Each (point, sharp) pair: a rounded valley is eased towards its neighbours, a point is kept.
    n = len(outline)
    eased = []
    for i, q in enumerate(outline):
        a, q, b = V(outline[i - 1]), V(q), V(outline[(i + 1) % n])
        eased += [q, q.lerp(b, 0.5) + ((q.lerp(b, 0.5) - middle) * 0.09)]
    outline = eased
    front = V((0, 0, -thick))
    inner = lambda lift: [middle.lerp(q, 0.62) + front * lift for q in outline]
    rings = [[middle.lerp(q, 0.04) - front * 0.8 for q in outline], inner(-0.75), outline, inner(0.85),
             [middle.lerp(q, 0.04) + front for q in outline]]
    skin(p, rings, colour, shade=shade)


def blend(a, b, t):
    """common.mix for colours that are names, hex or already triples."""
    a = common.srgb(a) if isinstance(a, str) else a
    b = common.srgb(b) if isinstance(b, str) else b
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def fade(to, far, near):
    """Shade towards `to` as a point gets further from near[0] than near[1]."""
    centre, start, reach = near[0], near[1], far

    def shade(c, q):
        t = max(0.0, min(1.0, ((V(q) - V(centre)).length - start) / reach))
        return blend(c, to, t)

    return shade


# ---------------------------------------------------------------- head
# (z, half width, height above the axis, height below it, axis height)
SKULL = [(0.74, 0.20, 0.20, 0.16, 1.72), (0.62, 0.56, 0.44, 0.36, 1.73), (0.40, 0.80, 0.57, 0.50, 1.72),
         (0.10, 0.86, 0.60, 0.55, 1.69), (-0.18, 0.80, 0.54, 0.52, 1.66), (-0.40, 0.58, 0.42, 0.39, 1.61),
         (-0.58, 0.40, 0.31, 0.26, 1.57), (-0.76, 0.30, 0.24, 0.19, 1.56), (-0.92, 0.23, 0.18, 0.14, 1.57),
         (-1.01, 0.15, 0.11, 0.09, 1.57)]
# Stripe edges round the head, in degrees from the crown, at each of the same stations.
# The white blaze ends at the first, the black eye stripe at the second, the white cheek at the third.
STRIPES = [(20, 70, 135), (20, 72, 135), (18, 74, 132), (16, 78, 128), (17, 80, 122), (22, 80, 118),
           (30, 80, 118), (40, 82, 120), (48, 86, 125), (55, 90, 130)]
BANDS = (2, 6, 4, 3)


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
    return V((w * math.copysign(abs(s) ** e, s), cy + (top if c >= 0 else bot) * math.copysign(abs(c) ** e, c), z))


def coat(c, q):
    """The painted turns of his pelt: the stripes grey out at the nape, the white dirties under the jaw."""
    base = common.srgb(c) if isinstance(c, str) else c
    nape = max(0.0, min(1.0, (q[2] - 0.15) / 0.55))
    under = max(0.0, min(1.0, (1.48 - q[1]) / 0.35))
    if sum(base) < 1.0:
        return blend(base, FUR_GREY, nape)
    return blend(blend(base, FUR_CREAM, under), FUR_GREY, nape * 0.55)


def head():
    p = part("head")
    rows = smooth_path([s + t for s, t in zip(SKULL, STRIPES)], 2)
    half = sum(BANDS)
    rings = []
    for row in rows:
        side = angles(row[5:8])
        ring = [skull_point(row[:5], a) for a in side] + [skull_point(row[:5], -a) for a in reversed(side[1:-1])]
        rings.append(ring)
    n = half * 2
    colours = [FUR_WHITE] * BANDS[0] + [FUR_BLACK] * BANDS[1] + [FUR_WHITE] * BANDS[2] + [FUR_CHIN] * BANDS[3]
    skin(p, rings, lambda i, k: colours[k if k < half else n - 1 - k], amount=0.07, shade=coat)
    # Jowls: one swept clump a side with three soft points, which is what makes him broad.
    for side in (-1, 1):
        outline = [(0.42, 1.76, -0.10), (0.80, 1.80, -0.04), (1.06, 1.68, 0.08), (1.24, 1.58, 0.24),
                   (1.04, 1.46, 0.08), (1.14, 1.28, 0.18), (0.90, 1.24, 0.02), (0.84, 1.04, 0.08),
                   (0.62, 1.14, -0.08), (0.36, 1.24, -0.16)]
        lock(p, [(x * side, y, z) for x, y, z in outline], (0.64 * side, 1.43, -0.06), 0.22, FUR_WHITE,
             fade(FUR_GREY, 0.55, ((0.45 * side, 1.62, -0.2), 0.48)))
    nose(p)
    for side in (-1, 1):
        whiskers(p, side)
        # The upper fangs, seen when he shouts.
        tube(p, [(0.15 * side, 1.47, -0.82), (0.165 * side, 1.40, -0.855), (0.165 * side, 1.34, -0.855)],
             [0.045, 0.028, 0.004], 6, TOOTH, amount=0.0)
    # The line of the mouth and the philtrum.
    tube(p, [(0.0, 1.50, -1.04), (0.0, 1.44, -0.97)], [0.018, 0.018], 4, NOSE, amount=0.0)


def nose(p):
    blob(p, (0, 1.64, -1.02), (0.175, 0.12, 0.115), NOSE, seg=12, stacks=7)
    for side in (-1, 1):
        blob(p, (0.07 * side, 1.615, -1.115), (0.038, 0.028, 0.022), "050506", seg=6, stacks=4, amount=0.0)
    blob(p, (-0.055, 1.705, -1.10), (0.045, 0.022, 0.018), "7c7d86", seg=6, stacks=4, amount=0.0)


def whiskers(p, side):
    for n, (y, lift) in enumerate(((1.54, 0.05), (1.48, -0.04), (1.43, -0.14))):
        root = V((0.20 * side, y, -0.83 + 0.05 * n))
        tip = root + V((0.52 * side, lift, 0.10))
        mid = root.lerp(tip, 0.55) + V((0, 0.045, -0.035))
        tube(p, [root, mid, tip], [0.011, 0.008, 0.002], 3, FUR_WHITE, amount=0.0)


def jaw():
    p = part("jaw")
    keys = [(-0.02, 0.44, 0.10, 0.22, 1.44), (-0.30, 0.38, 0.09, 0.20, 1.42), (-0.55, 0.28, 0.08, 0.15, 1.42),
            (-0.74, 0.21, 0.08, 0.11, 1.43), (-0.86, 0.13, 0.06, 0.08, 1.44), (-0.91, 0.04, 0.02, 0.03, 1.45)]
    rows = smooth_path(keys, 2)
    n = 14
    rings = [[skull_point(row, 360.0 * k / n) for k in range(n)] for row in rows]
    skin(p, rings, lambda i, k: MOUTH if k in (0, n - 1) else (FUR_CHIN if 5 < k < n - 6 else FUR_WHITE))
    tube(p, [(0, 1.43, -0.22), (0, 1.445, -0.50), (0, 1.435, -0.70)], [0.13, 0.11, 0.06], 8, TONGUE, squash=0.3)
    for side in (-1, 1):
        tube(p, [(0.10 * side, 1.41, -0.77), (0.105 * side, 1.47, -0.78), (0.105 * side, 1.50, -0.78)],
             [0.03, 0.018, 0.003], 6, TOOTH, amount=0.0)
    # The goatee an admiral would insist on.
    lock(p, [(-0.19, 1.34, -0.62), (0.19, 1.34, -0.62), (0.14, 1.18, -0.66), (0.18, 1.04, -0.60),
             (0.04, 1.13, -0.67), (-0.01, 0.93, -0.62), (-0.07, 1.13, -0.67), (-0.18, 1.08, -0.60),
             (-0.13, 1.19, -0.66)], (0.0, 1.22, -0.64), 0.08, FUR_CREAM, fade(FUR_GREY, 0.2, ((0, 1.34, -0.6), 0.08)))


EYE = V((0.41, 1.90, -0.52))


def eyes():
    """Small amber eyes set in the black stripe, a lid on each cut low and aslant, a heavy brow over it."""
    for side, tag in ((-1, "l"), (1, "r")):
        p = part("head")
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
        lid = part("lid." + tag)
        # The upper lid: the top of a slightly larger ball, its edge lower towards the nose.
        rings = []
        for i in range(0, 4):
            a = math.radians(2 + 76 * i / 3)
            ring = []
            for k in range(11):
                u = k / 10.0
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
        brow = part("brow." + tag)
        outline = [(0.06, 1.98, -0.72), (0.06, 2.12, -0.73), (0.26, 2.23, -0.73), (0.52, 2.27, -0.65),
                   (0.88, 2.34, -0.42), (0.72, 2.14, -0.49), (0.52, 2.07, -0.64), (0.26, 1.99, -0.71)]
        lock(brow, [(x * side, y, z) for x, y, z in outline], (0.34 * side, 2.12, -0.67), 0.15, BROW,
             fade(FUR_WHITE, 0.3, ((0.30 * side, 2.03, -0.7), 0.14)))


def ears():
    p = part("head")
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

        rings = [ring(0.55, 0.11), ring(0.94, 0.075), ring(1.04, 0.0), ring(0.96, -0.075), ring(0.70, -0.085),
                 ring(0.46, -0.035)]
        colours = [FUR_BLACK, FUR_BLACK, FUR_WHITE, FUR_WHITE, SKIN]
        skin(p, rings, lambda i, k: colours[i], caps=(True, True))


# ---------------------------------------------------------------- hat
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
        tube(p, [at(a, b * 0.7, 0.03), at(a + 0.01, b * 1.3, 0.03)], [0.011, 0.011], 4, thread, amount=0.0)


def hat():
    p = part("hat")
    us = [math.sin((i / 20.0 - 0.5) * math.pi) for i in range(21)]
    vs = [0.0, 0.12, 0.28, 0.46, 0.64, 0.80, 0.92, 1.0]
    rings = []
    for u in us:
        ring = [hat_point(u, v, True) for v in vs] + [hat_point(u, v, False) for v in reversed(vs)]
        rings.append(ring)
    n = len(vs)
    skin(p, rings, lambda i, k: HAT_EDGE if k in (0, 2 * n - 2, 2 * n - 1) else HAT, amount=0.09)
    # Braid along the top edge, and a second line just above the brim on the face he shows.
    top = [hat_point(u, 1.0, True) + V((0, 0.012, -0.012)) for u in us]
    tube(p, top, [0.052] * len(top), 6, GOLD, slot="hydraulic", amount=0.0)
    brim = [hat_point(u, 0.1, True) + V((0, 0, -0.02)) for u in us[1:-1]]
    tube(p, brim, [0.033] * len(brim), 4, GOLD_DARK, slot="hydraulic", amount=0.0)
    # Bullion fringe hung from each tip.
    for u in (us[0], us[-1]):
        end = hat_point(u, 0.0, True)
        side = 1 if u > 0 else -1
        blob(p, end, (0.11, 0.09, 0.11), GOLD, slot="hydraulic", seg=8, stacks=5)
        for k in range(4):
            x = end.x + side * (-0.07 + 0.05 * k)
            tube(p, [V((x, end.y - 0.04, end.z - 0.03)), V((x + side * 0.02, end.y - 0.30 + 0.03 * (k % 2), end.z - 0.03))],
                 [0.022, 0.03], 5, GOLD, slot="hydraulic", amount=0.0)
    anchor(p, hat_point(0.0, 0.48, True) + V((0, 0, -0.035)))
    patch(p, 0.50, 0.46, 0.11, 0.16, "4b6b72", "e8d9ae")
    patch(p, -0.62, 0.40, 0.08, 0.14, "7a4a36", "d9c48a")
    plume(p)
    bmesh.ops.translate(p.bm, verts=p.bm.verts, vec=g((0.0, HAT_LIFT, 0.0)))


def disc(p, at, radius, thick, colour, slot="hydraulic", sides=14):
    ring = lambda r, z: [at + V((r * math.cos(k * math.tau / sides), r * math.sin(k * math.tau / sides), z))
                         for k in range(sides)]
    skin(p, [ring(radius * 0.9, thick * 0.5), ring(radius, 0), ring(radius * 0.9, -thick * 0.5),
             ring(radius * 0.6, -thick * 0.62)], colour, slot=slot, amount=0.0)


def anchor(p, at):
    """The badge: a brass disc with a dark field and a gold anchor standing on it."""
    disc(p, at, 0.25, 0.09, GOLD)
    disc(p, at + V((0, 0, -0.03)), 0.19, 0.06, HAT, slot="pilot")
    z = at.z - 0.085

    def line(points, r):
        tube(p, [V((at.x + x, at.y + y, z)) for x, y in points], [r] * len(points), 4, GOLD, slot="hydraulic",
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
        tube(p, path, radii, 8, colour, squash=0.5, up=(0, 0, 1), amount=0.09, shade=pale)
    blob(p, root, (0.11, 0.10, 0.10), GOLD, slot="hydraulic", seg=8, stacks=5)


def build():
    parts.clear()
    head()
    jaw()
    eyes()
    ears()
    hat()


# Where each joint turns, in Godot's frame.
PIVOTS = {
    "head": (0.0, 1.18, 0.12),
    "jaw": (0.0, 1.45, -0.02),
    "lid.l": (-EYE.x, EYE.y, EYE.z), "lid.r": (EYE.x, EYE.y, EYE.z),
    "brow.l": (-0.34, 2.07, -0.62), "brow.r": (0.34, 2.07, -0.62),
    "hat": (0.0, 2.18, 0.08),
}
# How far the hat rides above the crown: the brows need air under it.
HAT_LIFT = 0.02


def export(path):
    root = common.empty("Admiral")
    for joint, p in parts.items():
        obj = p.to_object(origin=g(PIVOTS[joint]), parent=root)
        obj.name = joint
    tris = common.tri_total(root)
    print("TRIS", tris, {o.name: common.tris(o) for o in common.tree(root) if o.type == "MESH"})
    common.export(root, path)


if __name__ == "__main__":
    out = sys.argv[sys.argv.index("--out") + 1] if "--out" in sys.argv else os.path.join(common.MODELS, "bosses")
    common.reset()
    build()
    export(os.path.join(out, "brindle_head.glb"))
