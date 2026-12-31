"""The Admiral's brushes: soft closed forms written in Godot's frame (y up, -z forward),
each painted vertex by vertex, gathered into one mesh per joint."""
import colorsys
import math
import os
import sys

from mathutils import Matrix, Vector as V, noise as mnoise

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common  # noqa: E402

FUR_BLACK = "2b282a"
FUR_DEEP = "151316"
FUR_WHITE = "f0e3c4"
FUR_CREAM = "e2cda2"
FUR_TAN = "a98a62"
FUR_GREY = "7d6f60"
FUR_NAPE = "6b5b4c"
FUR_CHIN = "342c2a"
BROW = "a89c85"
NOSE = "17161a"
EYE_WHITE = "ecd9a6"
IRIS = "d9801f"
PUPIL = "140f0c"
GLINT = "fffaf0"
SKIN = "9a6a62"
MOUTH = "571f20"
TONGUE = "c4685f"
TOOTH = "efe6cc"
HAT = "28365a"
HAT_EDGE = "384a72"
GOLD = "e6b23a"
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


def off_purple(colour):
    """Purple is the Foreman's (ambient_palette_test.gd). Navy worn into red passes through it, so there it turns to rose.
    Judged as Godot keeps it, cut to 8 linear bits, where a warm black can come out purple: that one turns grey."""
    linear = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in colour[:3]]
    kept = [int(c * 255.0) / 255.0 for c in linear]
    drawn = [12.92 * c if c <= 0.0031308 else 1.055 * c ** (1.0 / 2.4) - 0.055 for c in kept]
    hue, sat, value = colorsys.rgb_to_hsv(*drawn)
    if value < 0.12 or sat < 0.14 or not 236.0 <= hue * 360.0 <= 332.0:
        return colour
    if value < 0.2:
        return (sum(colour[:3]) / 3.0,) * 3
    return colorsys.hsv_to_rgb(345.0 / 360.0, sat, value)


def toned(colour, p, amount=0.05, size=7.0):
    """The hand-painted unevenness of fur and felt: value only, no direction, no shadow."""
    base = common.srgb(colour) if isinstance(colour, str) else colour
    k = 1.0 + amount * mnoise.noise(V((p[0] * size, p[1] * size, p[2] * size * 0.5)))
    return off_purple(tuple(max(0.0, min(1.0, c * k)) for c in base))


def skin(p, rings, colour, slot="pilot", caps=(True, True), smooth=True, amount=0.05, shade=None, ladder=False):
    """A closed smooth surface through rings of equal length. colour is one colour or fn(i, k);
    shade(colour, point) paints gradients from vertex to vertex. ladder closes the ends rung by rung,
    for rings that run out along one face of a sheet and back along the other."""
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
    if ladder:
        for k in range(n // 2 - 1):
            for row, order, i in ((0, (k + 1, k, n - 1 - k, n - 2 - k), 0), (-1, (k, k + 1, n - 2 - k, n - 1 - k), len(rings) - 2)):
                paint(p.bm.faces.new([verts[row][m] for m in order]), pick(i, k), [rings[row][m] for m in order])
        return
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
