"""The steel bulkhead across the rock slot, and the plank walk that leads to it.

slot_bulkhead          10 x 8: riveted teal plate on five beams between two posts, rust opening it
slot_bulkhead_broken   the posts and sill, which stay, and six torn panels
slot_plank             6 long x 1.2: one thick plank with iron-strapped ends (the walk takes five)
slot_plank_snap        the same plank in two splintered halves

Pivots: the bulkhead on the floor at the middle, face -z; a plank at its own middle, long axis x.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/world_one/canal_bulkhead.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _canal_common as c  # noqa: E402
from _canal_common import V, g, kit, mix, noise, shade  # noqa: E402

RECIPE = "canal_bulkhead.py"
TEAL_EDGE = (1.0, 1.0, 0.98)
HAZARD_YELLOW = "d8a93a"
# Panel joints: the torn pieces and the whole plate share them.
XS = [-4.5, -1.6, 1.7, 4.5]
YS = [0.25, 3.9, 7.75]
BEAMS = [0.55, 2.35, 4.15, 5.95, 7.55]


def joint(x, y):
    """A panel corner or edge point, jagged inside the plate and straight where it meets the frame."""
    jx = 0.0 if x in (XS[0], XS[-1]) else (noise("jx", x, round(y, 1)) - 0.5) * 0.5
    jy = 0.0 if y in (YS[0], YS[-1]) else (noise("jy", round(x, 1), y) - 0.5) * 0.5
    return (x + jx, y + jy)


def along(a, b, steps=5):
    return [a[0] + (b[0] - a[0]) * i / steps for i in range(steps + 1)], \
           [a[1] + (b[1] - a[1]) * i / steps for i in range(steps + 1)]


def outline(i, j):
    """The panel's edge, counter-clockwise as seen from -z (so +x runs to the viewer's left)."""
    x0, x1, y0, y1 = XS[i], XS[i + 1], YS[j], YS[j + 1]

    def side(p, q):
        xs, ys = along(p, q)
        return [joint(x, y) for x, y in zip(xs, ys)][:-1]

    return side((x1, y0), (x0, y0)) + side((x0, y0), (x0, y1)) + side((x0, y1), (x1, y1)) + side((x1, y1), (x1, y0))


def plate(b, points, key):
    """A 22 cm steel plate with that outline."""
    front = [V(x, y, -0.02) for x, y in points]
    back = [V(x, y, 0.2) for x, y in points]
    faces = b.poly_solid("teal_paint", front, back, kit.TEAL_DARK)
    c.solid(b, faces)


def beam(b, x0, x1, y, key):
    """A stiffener across the face: web and flange, the flange paler, rivets along it."""
    c.slab(b, "teal_paint", (x0, y - 0.09, -0.24), (x1, y + 0.09, 0.0), kit.TEAL_DARK, chamfer=0.02)
    c.slab(b, "teal_paint", (x0, y - 0.24, -0.34), (x1, y + 0.24, -0.23), kit.TEAL, chamfer=0.035, edge=TEAL_EDGE)
    n = max(1, int((x1 - x0) / 0.55))
    for k in range(n):
        x = x0 + (x1 - x0) * (k + 0.5) / n
        run = None
        if noise(key, "drip", k) > 0.6:
            end = max(0.12, y - 0.5 - 0.4 * noise(key, "run", k))
            run = [((x, y - 0.25, -0.024), 0.05), ((x, end, -0.024), 0.0)]
        b.bolt("sluice_iron", (x, y, -0.34), (0, 0, -1), 0.075, c.IRON_EDGE, h=0.045, drip=run, drip_color=c.RUST)


def split(b, x0, x1, y0, y1):
    """Where the plate has started to go: a rusted tear and the bright lip beside it."""
    pts = [(0.55, 1.35), (0.15, 1.95), (0.62, 2.62), (-0.05, 3.2), (0.3, 3.9), (-0.35, 4.55), (-0.05, 5.2)]
    branches = [[pts[2], (1.45, 2.9), (1.9, 3.5)], [pts[4], (-0.8, 3.75), (-1.35, 4.1)]]
    for k, path in enumerate([pts] + branches):
        run = [V(x, y, -0.02) for x, y in path if x0 <= x <= x1 and y0 <= y <= y1]
        if len(run) > 1:
            c.stroke(b, "sluice_iron", run, 0.16 if not k else 0.09, (0, 0, -1), "5a2c1c", lift=0.014,
                     key=("split", k))
            # On flat paint: bare metal is what shows in the Dam's shade, and iron goes black there.
            c.stroke(b, "flat_paint", [p + V(0.12, 0.02, 0) for p in run], 0.07 if not k else 0.045, (0, 0, -1),
                     c.IRON_EDGE, lift=0.022, key=("lip", k))


def frame(b, boxes):
    for side in (-1, 1):
        label = "neg_x" if side < 0 else "pos_x"
        x0, x1 = sorted((side * 4.45, side * 5.0))
        with boxes.around(b, "post_" + label):
            c.slab(b, "teal_paint", (x0, 0.0, -0.42), (x1, 8.0, 0.38), kit.TEAL, chamfer=0.05, edge=TEAL_EDGE)
        for k in range(14):
            y = 0.45 + 0.55 * k
            b.bolt("sluice_iron", (side * 4.72, y, -0.42), (0, 0, -1), 0.1, c.IRON_EDGE, h=0.06,
                   drip=[((side * 4.72, y - 0.08, -0.424), 0.05), ((side * 4.72, y - 0.42, -0.424), 0.0)]
                   if noise("post", side, k) > 0.65 else None, drip_color=c.RUST)
        # The shoe the post stands in.
        with boxes.around(b, "shoe_" + label):
            c.slab(b, "sluice_iron", (x0 - 0.08 if side > 0 else x0, 0.0, -0.55),
                   (x1 if side > 0 else x1 + 0.08, 0.3, 0.5), c.IRON, chamfer=0.04, edge=c.IRON_EDGE)
    with boxes.around(b, "sill"):
        c.slab(b, "sluice_iron", (-4.45, 0.0, -0.4), (4.45, 0.26, 0.34), c.IRON_DARK, chamfer=0.04, edge=c.IRON_EDGE)
        for k in range(15):
            x0 = -4.35 + 0.6 * k
            c.stroke(b, "sluice_iron", [(x0, 0.04, -0.4), (x0 + 0.22, 0.22, -0.4)], 0.13, (0, 0, -1),
                     HAZARD_YELLOW, key=("sill", k), wear=0.25)


def whole():
    root = kit.node("SlotBulkheadModel")
    b = c.Build("Bulkhead")
    boxes = c.Boxes()
    frame(b, boxes)
    with boxes.around(b, "plate"):
        c.slab(b, "teal_paint", (XS[0], YS[0], -0.02), (XS[-1], YS[-1], 0.2), kit.TEAL_DARK, chamfer=0.03)
        for n, y in enumerate(BEAMS):
            beam(b, XS[0], XS[-1], y, ("beam", n))
    for x in (-2.4, 2.5):
        c.slab(b, "teal_paint", (x - 0.11, YS[0], -0.2), (x + 0.11, YS[-1], 0.0), kit.TEAL, chamfer=0.025,
               edge=TEAL_EDGE)
    split(b, XS[0], XS[-1], YS[0], YS[-1])
    b.done(parent=root)
    c.ship(root, "slot_bulkhead", "park_large", RECIPE,
           "Riveted teal plate on five beams between two posts, sill with hazard paint, a rusted split with two "
           "branches where it will give", "floor, middle; face towards -z (the slot's approach)", boxes)


def broken():
    root = kit.node("SlotBulkheadBrokenModel")
    b = c.Build("BulkheadFrame")
    boxes = c.Boxes()
    frame(b, boxes)
    b.done(parent=root)
    n = 0
    for j in range(len(YS) - 1):
        for i in range(len(XS) - 1):
            n += 1
            b = c.Build("BulkheadPanel%d" % n)
            points = outline(i, j)
            plate(b, points, n)
            lo_x, hi_x = XS[i] + 0.3, XS[i + 1] - 0.3
            for m, y in enumerate(BEAMS):
                if YS[j] + 0.3 < y < YS[j + 1] - 0.3:
                    # Torn off short of the panel's own ragged edge.
                    beam(b, lo_x + 0.3 * noise("end", n, m), hi_x - 0.3 * noise("end2", n, m), y, ("panel", n, m))
            split(b, XS[i] + 0.3, XS[i + 1] - 0.3, YS[j] + 0.3, YS[j + 1] - 0.3)
            # Bright torn metal along the cut edges.
            for k, (p, q) in enumerate(zip(points, points[1:] + points[:1])):
                inner = not (abs(p[0] - q[0]) < 1e-6 and abs(abs(p[0]) - 4.5) < 1e-6) and not (
                    abs(p[1] - q[1]) < 1e-6 and p[1] in (YS[0], YS[-1]))
                if inner and k % 2 == 0:
                    cx, cy = (XS[i] + XS[i + 1]) / 2.0, (YS[j] + YS[j + 1]) / 2.0
                    pull = 0.05
                    a = V(p[0] + (cx - p[0]) * pull / 2, p[1] + (cy - p[1]) * pull / 2, -0.02)
                    d = V(q[0] + (cx - q[0]) * pull / 2, q[1] + (cy - q[1]) * pull / 2, -0.02)
                    c.stroke(b, "sluice_iron", [a, d], 0.07, (0, 0, -1), c.IRON_EDGE, key=("torn", n, k))
            b.done(origin=((XS[i] + XS[i + 1]) / 2.0, (YS[j] + YS[j + 1]) / 2.0, 0.0), parent=root)
    c.ship(root, "slot_bulkhead_broken", "chunk", RECIPE,
           "Posts and sill (they stay) and six torn panels that fit together in place; panels are visual chunks",
           "model origin as the whole bulkhead; each panel's node sits at its own middle")


PLANK_Y, PLANK_Z = 0.11, 0.58


def timber(b, x0, x1, key, broken_end=None):
    """The plank from x0 to x1; broken_end is +1 or -1 for the end that snapped."""
    xs = [x0] + [x for x in (-2.0, -1.0, 0.0, 1.0, 2.0) if x0 + 0.25 < x < x1 - 0.25] + [x1]
    spec = [(-PLANK_Y, -PLANK_Z + 0.04), (-PLANK_Y + 0.04, -PLANK_Z), (PLANK_Y - 0.04, -PLANK_Z),
            (PLANK_Y, -PLANK_Z + 0.04), (PLANK_Y, -0.2), (PLANK_Y, -0.17), (PLANK_Y, 0.2), (PLANK_Y, 0.23),
            (PLANK_Y, PLANK_Z - 0.04), (PLANK_Y - 0.04, PLANK_Z), (-PLANK_Y + 0.04, PLANK_Z),
            (-PLANK_Y, PLANK_Z - 0.04)]
    rings = []
    for x in xs:
        ring = []
        for k, (y, z) in enumerate(spec):
            jag = 0.0
            if broken_end and x == (x1 if broken_end > 0 else x0):
                jag = (noise("snap", key, z > 0, k // 2) - 0.5) * 0.7
            # Two checks along the top.
            groove = 0.035 if k in (5, 7) and abs(x) < 2.2 else 0.0
            wear = 0.012 * noise("wear", round(x, 1), k)
            ring.append(V(x + jag, y - groove - (wear if y > 0 else 0.0), z))
        rings.append(ring)

    def paint(seg, side):
        if seg < 0 or seg >= len(xs) - 1:
            snapped = broken_end and ((seg < 0) == (broken_end < 0))
            return c.TIMBER_FRESH if snapped else c.TIMBER_END
        base = mix(c.TIMBER, c.TIMBER_DRY if noise("grain", side) > 0.5 else c.TIMBER_DARK, noise("mix", side, seg))
        if side in (0, 2, 8, 10):
            base = shade(base, 1.45 if side in (2, 8) else 0.7)
        return base

    c.loft(b, "canal_timber", rings, paint)
    if broken_end:
        x = x1 if broken_end > 0 else x0
        for k in range(7):
            z = -0.48 + 0.16 * k
            length = 0.18 + 0.4 * noise("splinter", key, k)
            tip = V(x + broken_end * length, (noise("lift", key, k) - 0.5) * 0.24, z)
            base = [V(x - broken_end * 0.25, -0.07, z - 0.05), V(x - broken_end * 0.25, -0.07, z + 0.05),
                    V(x - broken_end * 0.25, 0.07, z)]
            v = [b.bm.verts.new(g(q)) for q in base + [tip]]
            faces = [b.bm.faces.new([v[i] for i in tri]) for tri in ((0, 1, 2), (1, 0, 3), (2, 1, 3), (0, 2, 3))]
            b.p.paint(faces, "canal_timber", c.TIMBER_FRESH)
            b.p.paint([faces[0]], "canal_timber", c.TIMBER_END)
            c.solid(b, faces)


def strap(b, side):
    x0, x1 = sorted((side * 2.6, side * 2.95))
    c.slab(b, "sluice_iron", (x0, -PLANK_Y - 0.025, -PLANK_Z - 0.025), (x1, PLANK_Y + 0.025, PLANK_Z + 0.025),
           c.IRON, chamfer=0.02, edge=c.IRON_EDGE)
    for z in (-0.38, 0.0, 0.38):
        b.bolt("sluice_iron", ((x0 + x1) / 2.0, PLANK_Y + 0.025, z), (0, 1, 0), 0.055, c.IRON_EDGE, h=0.03)


def planks():
    root = kit.node("SlotPlankModel")
    b = c.Build("Plank")
    timber(b, -3.0, 3.0, "whole")
    for side in (-1, 1):
        strap(b, side)
    b.done(parent=root)
    boxes = c.Boxes()
    boxes.add("plank", [V(-3.0, -0.14, -0.61), V(3.0, 0.14, 0.61)], "Plank")
    c.ship(root, "slot_plank", "prop", RECIPE,
           "A thick checked plank, strapped with iron at both ends; the slot's walk is five of them",
           "middle of the plank; long axis x, top at y = +0.11", boxes)

    root = kit.node("SlotPlankSnapModel")
    for name, x0, x1, end, side in (("PlankHalfNegX", -3.0, 0.3, 1, -1), ("PlankHalfPosX", 0.3, 3.0, -1, 1)):
        b = c.Build(name)
        timber(b, x0, x1, "snap", broken_end=end)
        strap(b, side)
        b.done(origin=((x0 + x1) / 2.0, 0.0, 0.0), parent=root)
    c.ship(root, "slot_plank_snap", "chunk", RECIPE, "The plank in two splintered halves; visual chunks, no collision",
           "model origin as the whole plank; each half's node sits at its own middle")


whole()
broken()
planks()
