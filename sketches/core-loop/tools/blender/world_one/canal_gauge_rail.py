"""The water gauge boards and the pipe handrail that mark the canal's second drop.

canal_gauge_board_1..4         3 wide x 2 tall: an enamel plate with its number, a ruler and a red high
                               water mark, on two iron posts
canal_gauge_board_1..4_broken  the two post stumps, which stay, and the plate in three torn pieces
canal_rail                     10 x 1.2: a two-pipe handrail on six posts
canal_rail_broken              the two end posts, which stay, and the run in four bent lengths

Pivots are on the floor at the middle; faces are -z, upstream.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/world_one/canal_gauge_rail.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _canal_common as c  # noqa: E402
from _canal_common import TAU, V, g, kit, mix, noise, shade  # noqa: E402

RECIPE = "canal_gauge_rail.py"
W = 1.5
Y0, Y1 = 0.5, 2.0
ENAMEL = "ded6be"
POSTS = (-1.05, 1.05)


def plate(b, text, x0, x1, left=None, right=None):
    """The part of the board between x0 and x1; left and right are jagged cut lines [(x, y)] or None."""
    ys = [Y0, Y0 + 0.3, Y0 + 0.65, Y0 + 1.0, Y1 - 0.25, Y1]

    def edge(cut, x, y):
        if cut is None:
            return x
        for (xa, ya), (xb, yb) in zip(cut, cut[1:]):
            if ya <= y <= yb:
                return xa + (xb - xa) * (y - ya) / (yb - ya)
        return x

    def ring(y):
        a, d = edge(left, x0, y), edge(right, x1, y)
        return [V(a, y, -0.06), V(d, y, -0.06), V(d, y, 0.04), V(a, y, 0.04)]

    def paint(seg, side):
        if side == 0 and 0 <= seg < len(ys) - 1:
            return shade(ENAMEL, 0.9 + 0.12 * noise("enamel", seg, round(x0, 1)))
        return c.IRON if side == 2 else mix(ENAMEL, c.RUST, 0.6)

    c.loft(b, "flat_paint", [ring(y) for y in ys], paint)
    inside = lambda x: x0 + 0.03 < x < x1 - 0.03
    # The frame: an iron strip top and bottom, and its sides where the plate is whole.
    for y in (Y0 + 0.04, Y1 - 0.04):
        a, d = edge(left, x0, y), edge(right, x1, y)
        c.slab(b, "sluice_iron", (a, y - 0.06, -0.11), (d, y + 0.06, 0.07), c.IRON, chamfer=0.02, edge=c.IRON_EDGE)
        for x in (a + 0.14, d - 0.14):
            b.bolt("sluice_iron", (x, y, -0.11), (0, 0, -1), 0.055, c.IRON_EDGE, h=0.03,
                   drip=[((x, y - 0.05, -0.064), 0.03), ((x, y - 0.3, -0.064), 0.0)] if y > 1.0 else None,
                   drip_color=c.RUST)
    for x, cut in ((x0, left), (x1, right)):
        if cut is None:
            s = 1.0 if x < 0 else -1.0
            c.slab(b, "sluice_iron", *((min(x, x + s * 0.12), Y0, -0.11), (max(x, x + s * 0.12), Y1, 0.07)),
                   c.IRON, chamfer=0.02, edge=c.IRON_EDGE)
    # The ruler down the reader's left (+x), its ticks long and short.
    for i in range(9):
        y = Y0 + 0.2 + 0.15 * i
        length = 0.4 if i % 4 == 0 else 0.22
        a, d = 1.28 - length, 1.28
        if inside(a) and inside(d):
            c.stroke(b, "flat_paint", [(d, y, -0.06), (a, y, -0.06)], 0.06 if i % 4 else 0.085, (0, 0, -1),
                     c.PAINT_BLACK, key=("tick", i), wear=0.2)
    # The high water mark: a red bar and pointer at the old tide.
    for seg in ((0.8, 0.62), (0.62, 0.45)):
        if inside(seg[0]) and inside(seg[1]):
            c.stroke(b, "flat_paint", [(seg[0], Y1 - 0.4, -0.06), (seg[1], Y1 - 0.4, -0.06)], 0.13, (0, 0, -1),
                     c.PAINT_BLUE, key=("mark", seg), wear=0.2)
    # The number, big, painted stroke by stroke so a torn plate keeps its own part of it.
    unit = 0.27
    ox, oy = -0.25 + unit, Y0 + 0.21
    for j, path in enumerate(c.DIGITS[text]):
        pts = [(ox - x * unit, oy + y * unit) for x, y in path]
        for p, q in zip(pts, pts[1:]):
            mid = (p[0] + q[0]) / 2.0
            if x0 <= mid < x1:
                c.stroke(b, "flat_paint", [(p[0], p[1], -0.06), (q[0], q[1], -0.06)], 0.17, (0, 0, -1),
                         c.PAINT_BLACK, lift=0.016 + 0.001 * (j % 3), key=(text, p, q), wear=0.18)


def post(b, x, top, bent=0.0):
    c.slab(b, "sluice_iron", (x - 0.07, 0.0, 0.06), (x + 0.07, top, 0.2), c.IRON, chamfer=0.025, edge=c.IRON_EDGE)
    c.slab(b, "sluice_iron", (x - 0.2, 0.0, -0.06), (x + 0.2, 0.08, 0.32), c.IRON_DARK, chamfer=0.02,
           edge=c.IRON_EDGE)
    for dx in (-0.13, 0.13):
        b.bolt("sluice_iron", (x + dx, 0.08, 0.02), (0, 1, 0), 0.05, c.IRON_EDGE)


def gauge(number):
    name = "canal_gauge_board_%s" % number
    root = kit.node("CanalGaugeBoardModel")
    b = c.Build("GaugeBoard")
    boxes = c.Boxes()
    for x in POSTS:
        with boxes.around(b, "post_%s" % ("neg_x" if x < 0 else "pos_x")):
            post(b, x, 1.9)
    with boxes.around(b, "plate"):
        plate(b, number, -W, W)
    b.done(parent=root)
    c.ship(root, name, "prop", RECIPE, "Enamel gauge board %s: ruler, red high water mark, big worn number" % number,
           "floor, middle; face towards -z (upstream)", boxes)

    root = kit.node("CanalGaugeBoardBrokenModel")
    b = c.Build("GaugeStumps")
    for x in POSTS:
        post(b, x, 0.55 + 0.15 * noise("stump", x))
        for k in range(3):
            top = 0.55 + 0.15 * noise("stump", x)
            b.beam("sluice_iron", (x - 0.04 + 0.04 * k, top - 0.05, 0.13),
                   (x - 0.07 + 0.07 * k, top + 0.1 + 0.1 * noise(x, k), 0.13 + 0.06 * (k - 1)), 0.035,
                   color=c.IRON_EDGE)
    b.done(parent=root)

    def cut(x, key):
        return [(x + (noise(key, i) - 0.5) * 0.34, y) for i, y in
                enumerate((Y0, Y0 + 0.3, Y0 + 0.65, Y0 + 1.0, Y1 - 0.25, Y1))]

    a, d = cut(-0.6, "cut_a"), cut(0.55, "cut_b")
    for label, x0, x1, left, right in (("GaugeShardNegX", -W, -0.6, None, a), ("GaugeShardMid", -0.6, 0.55, a, d),
                                       ("GaugeShardPosX", 0.55, W, d, None)):
        b = c.Build(label)
        plate(b, number, x0, x1, left, right)
        b.done(origin=((x0 + x1) / 2.0, (Y0 + Y1) / 2.0, 0.0), parent=root)
    c.ship(root, name + "_broken", "chunk", RECIPE,
           "Post stumps (they stay) and the plate torn in three, in place", "model origin as the whole board")


def pipe(b, points, r, colour, segs=8):
    b.tube("sluice_iron", points, r, segs, colour, smooth=False)


def rail_post(b, x, top=1.16):
    pipe(b, [(x, 0.0, 0.0), (x, top, 0.0)], 0.085, c.IRON)
    c.slab(b, "sluice_iron", (x - 0.2, 0.0, -0.2), (x + 0.2, 0.06, 0.2), c.IRON_DARK, chamfer=0.02, edge=c.IRON_EDGE)
    for dx in (-0.13, 0.13):
        for dz in (-0.13, 0.13):
            b.bolt("sluice_iron", (x + dx, 0.06, dz), (0, 1, 0), 0.04, c.IRON_EDGE)
    if top < 0.65:
        return  # a torn stump
    # A painted warning round its middle.
    b.tube("dam_concrete", [(x, 0.3, 0.0), (x, 0.52, 0.0)], 0.098, 8, c.PAINT_BLUE, smooth=False)
    b.tube("dam_concrete", [(x, 0.52, 0.0), (x, 0.64, 0.0)], 0.096, 8, c.PAINT_WHITE, smooth=False)


XS = [-4.8, -2.88, -0.96, 0.96, 2.88, 4.8]


def rail():
    root = kit.node("CanalRailModel")
    b = c.Build("Rail")
    boxes = c.Boxes()
    for x in XS:
        rail_post(b, x)
    for y, r in ((1.13, 0.09), (0.72, 0.065)):
        pipe(b, [(-5.0, y, 0.0), (5.0, y, 0.0)], r, c.IRON_EDGE if y > 1.0 else c.IRON)
        for x in XS[1:-1]:
            b.cyl("sluice_iron", (x - 0.09, y, 0), (x + 0.09, y, 0), r + 0.035, 8, c.RUST, smooth=False)
    b.done(parent=root)
    boxes.add("rail", [V(-5.0, 0.0, -0.1), V(5.0, 1.22, 0.1)], "Rail")
    c.ship(root, "canal_rail", "prop", RECIPE, "10 m two-pipe handrail on six bolted posts with painted bands",
           "floor, middle; along x", boxes)

    root = kit.node("CanalRailBrokenModel")
    b = c.Build("RailEnds")
    for x, lean in ((XS[0], 1.0), (XS[-1], -1.0)):
        rail_post(b, x)
        for y, r in ((1.13, 0.09), (0.72, 0.065)):
            far = -5.0 if x < 0 else 5.0
            pipe(b, [(far, y, 0.0), (x + lean * 0.35, y, 0.04), (x + lean * 0.75, y - 0.14, 0.3)], r, c.IRON)
    # The stumps the four lengths tore from.
    for x in XS[1:-1]:
        rail_post(b, x, top=0.17)
    b.done(parent=root)
    for n, (x0, x1) in enumerate(((-4.15, -2.1), (-1.95, 0.1), (0.2, 2.2), (2.3, 4.15))):
        b = c.Build("RailLength%d" % (n + 1))
        mid = (x0 + x1) / 2.0
        bow = 0.3 + 0.35 * noise("bow", n)
        for y, r in ((1.13, 0.09), (0.72, 0.065)):
            pipe(b, [(x0, y - 0.06 * noise(n, y), 0.0), (mid, y - 0.04, bow * y / 1.13), (x1, y, 0.05)], r,
                 c.IRON_EDGE if y > 1.0 else c.IRON)
        px = XS[n + 1]
        if x0 < px < x1:
            t = (px - x0) / (x1 - x0)
            z = bow * (1.0 - abs(2.0 * t - 1.0))
            pipe(b, [(px, 0.16, 0.0), (px, 0.72, z * 0.65), (px, 1.14, z)], 0.085, c.IRON)
        b.done(origin=(mid, 0.8, 0.0), parent=root)
    c.ship(root, "canal_rail_broken", "chunk", RECIPE,
           "The two end posts with torn pipe and four stumps (they stay) and four bent lengths, in place",
           "model origin as the whole rail")


for n in "1234":
    gauge(n)
rail()
