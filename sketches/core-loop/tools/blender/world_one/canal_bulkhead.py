"""The steel bulkhead across the rock slot, and the plank walk that leads to it.

slot_bulkhead          10 x 8: patched, rusted iron gate in six cracked panels with open daylight gaps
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
HAZARD_YELLOW = "d8a93a"
TORN_LIP = "ded4c2"
# Panel joints: the torn pieces and the whole gate share them.
XS = [-4.5, -1.6, 1.7, 4.5]
YS = [0.25, 3.9, 7.75]
BEAMS = [0.55, 2.35, 4.15, 5.95, 7.55]

# High-contrast mismatched sheet colours so the patched gate reads clearly at 100 m.
PANEL_COLORS = {
    (0, 0): "5c4438",  # deep oxidized iron-brown
    (1, 0): "b3a38c",  # pale weathered steel-tan
    (2, 0): "9e5433",  # heavy rust-orange
    (0, 1): "4f4741",  # dark soot-slate
    (1, 1): "855e49",  # rusted warm brown
    (2, 1): "b9ab94",  # bleached replacement sheet
}

# Bolted repair patch plates: (panel_i, panel_j, x0, y0, x1, y1, color, thickness).
PATCHES = [
    (0, 0, -4.15, 1.15, -2.55, 3.05, "a89882", 0.07),
    (1, 0, -0.75, 0.95, 0.65, 2.15, "8e4729", 0.08),
    (2, 0, 2.25, 1.55, 3.95, 3.15, "4a423d", 0.075),
    (0, 1, -3.95, 4.85, -2.35, 6.45, "a45634", 0.08),
    (2, 1, 2.15, 4.75, 3.85, 6.15, "5c524a", 0.07),
]


def joint(x, y):
    """A panel corner or edge point, jagged inside the plate and straight where it meets the frame."""
    jx = 0.0 if x in (XS[0], XS[-1]) else (noise("jx", x, round(y, 1)) - 0.5) * 0.5
    jy = 0.0 if y in (YS[0], YS[-1]) else (noise("jy", round(x, 1), y) - 0.5) * 0.5
    return (x + jx, y + jy)


def along(a, b, steps=5):
    return [a[0] + (b[0] - a[0]) * i / steps for i in range(steps + 1)], \
           [a[1] + (b[1] - a[1]) * i / steps for i in range(steps + 1)]


def outline(i, j, open_gaps=True):
    """The panel's edge, counter-clockwise as seen from -z (so +x runs to the viewer's left).
    Interior edges pull inward to leave real jagged daylight cracks through the gate."""
    x0, x1, y0, y1 = XS[i], XS[i + 1], YS[j], YS[j + 1]
    cx, cy = (x0 + x1) * 0.5, (y0 + y1) * 0.5

    def side(p, q):
        xs, ys = along(p, q)
        return [joint(x, y) for x, y in zip(xs, ys)][:-1]

    pts = side((x1, y0), (x0, y0)) + side((x0, y0), (x0, y1)) + side((x0, y1), (x1, y1)) + side((x1, y1), (x1, y0))
    if not open_gaps:
        return pts

    inset_pts = []
    for k, (px, py) in enumerate(pts):
        on_outer_x = abs(px - XS[0]) < 1e-4 or abs(px - XS[-1]) < 1e-4
        on_outer_y = abs(py - YS[0]) < 1e-4 or abs(py - YS[-1]) < 1e-4
        nx, ny = px, py
        if not on_outer_x:
            # Widen the vertical seams so daylight slices cleanly through the gate even at 100 m.
            near_left = abs(px - x0) < 0.7
            near_right = abs(px - x1) < 0.7
            if near_left or near_right:
                sgn = 1.0 if px < cx else -1.0
                # Bold jagged daylight fissures along both interior vertical joints (~0.45-0.75 m wide).
                is_center_seam = abs(px - XS[1]) < 0.65 or abs(px - XS[2]) < 0.65
                bite = 0.24 + 0.16 * noise("gx", i, j, k) if is_center_seam else 0.16 + 0.10 * noise("gx", i, j, k)
                nx = px + sgn * bite
        if not on_outer_y:
            near_bot = abs(py - y0) < 0.7
            near_top = abs(py - y1) < 0.7
            if near_bot or near_top:
                sgn = 1.0 if py < cy else -1.0
                bite = 0.18 + 0.14 * noise("gy", i, j, k)
                ny = py + sgn * bite
        inset_pts.append((nx, ny))
    return inset_pts


def plate(b, points, color):
    """A 22 cm steel plate with that outline."""
    front = [V(x, y, -0.02) for x, y in points]
    back = [V(x, y, 0.2) for x, y in points]
    faces = b.poly_solid("sluice_iron", front, back, color)
    c.solid(b, faces)


def beam(b, x0, x1, y, key, edge_color=c.IRON_EDGE):
    """A stiffener across the face: web and flange, the flange paler, rivets along it."""
    if x1 - x0 < 0.35:
        return
    c.slab(b, "sluice_iron", (x0, y - 0.09, -0.24), (x1, y + 0.09, 0.0), c.PLATE_DARK, chamfer=0.02)
    c.slab(b, "sluice_iron", (x0, y - 0.22, -0.34), (x1, y + 0.22, -0.23), c.PLATE, chamfer=0.035, edge=edge_color)
    n = max(1, int((x1 - x0) / 0.55))
    for k in range(n):
        x = x0 + (x1 - x0) * (k + 0.5) / n
        run = None
        if noise(key, "drip", k) > 0.52:
            end = max(0.28, y - 0.55 - 0.55 * noise(key, "run", k))
            run = [((x, y - 0.23, -0.026), 0.06), ((x, end, -0.026), 0.0)]
        b.bolt("sluice_iron", (x, y, -0.34), (0, 0, -1), 0.075, edge_color, h=0.045, drip=run, drip_color=c.RUST)


def panel_details(b, i, j, points):
    """Repair patch plates, diagonal weld straps, rust crust and bright torn lips around open cracks."""
    # Bolted overlapping scrap patch plates.
    for pi, pj, x0, y0, x1, y1, col, thick in PATCHES:
        if pi == i and pj == j:
            z_front = -0.02 - thick
            c.slab(b, "sluice_iron", (x0, y0, z_front), (x1, y1, -0.015), col, chamfer=0.022, edge=c.IRON_EDGE)
            for bx in (x0 + 0.14, x1 - 0.14):
                for by in (y0 + 0.16, y1 - 0.16):
                    b.bolt("sluice_iron", (bx, by, z_front), (0, 0, -1), 0.065, TORN_LIP, h=0.04,
                           drip=[((bx, by - 0.08, -0.024), 0.045), ((bx, max(y0 - 0.35, by - 0.55), -0.024), 0.0)]
                           if by < (y0 + y1) * 0.7 else None, drip_color=c.RUST_DARK)

    # Two vertical bolted iron splice straps tying the top-middle panel down onto the lower middle panel
    # so the cracked gate reads as hanging together by weak mended iron (and never floats).
    if (i, j) == (1, 1):
        for sx in (-0.95, 1.05):
            c.slab(b, "sluice_iron", (sx - 0.14, 3.25, -0.10), (sx + 0.14, 4.75, -0.015), c.RUST_DARK,
                   chamfer=0.02, edge=c.IRON_EDGE)
            for sy in (3.50, 4.45):
                b.bolt("sluice_iron", (sx, sy, -0.10), (0, 0, -1), 0.06, TORN_LIP, h=0.04)

    # Diagonal corroded angle-iron braces across outer panels, sitting proud over patches and under beams.
    if (i, j) in ((0, 0), (2, 1)):
        c.stroke(b, "sluice_iron", [(XS[i] + 0.35, YS[j] + 0.75, -0.02), (XS[i + 1] - 0.45, YS[j + 1] - 0.75, -0.02)],
                 0.20, (0, 0, -1), c.PLATE_DARK, lift=0.105, key=("diag", i, j))
        c.stroke(b, "flat_paint", [(XS[i] + 0.35, YS[j] + 0.85, -0.02), (XS[i + 1] - 0.45, YS[j + 1] - 0.65, -0.02)],
                 0.06, (0, 0, -1), TORN_LIP, lift=0.12, key=("diaglip", i, j))
    elif (i, j) in ((2, 0), (0, 1)):
        c.stroke(b, "sluice_iron", [(XS[i] + 0.45, YS[j + 1] - 0.75, -0.02), (XS[i + 1] - 0.35, YS[j] + 0.75, -0.02)],
                 0.20, (0, 0, -1), c.RUST_DARK, lift=0.105, key=("diag", i, j))
        c.stroke(b, "flat_paint", [(XS[i] + 0.45, YS[j + 1] - 0.65, -0.02), (XS[i + 1] - 0.35, YS[j] + 0.85, -0.02)],
                 0.06, (0, 0, -1), TORN_LIP, lift=0.12, key=("diaglip", i, j))

    # Along every interior daylight-crack edge: rust band + bright freshly torn metal lip (both faces!).
    cx, cy = (XS[i] + XS[i + 1]) * 0.5, (YS[j] + YS[j + 1]) * 0.5
    for k, (p, q) in enumerate(zip(points, points[1:] + points[:1])):
        outer_x = (abs(p[0] - XS[0]) < 1e-4 and abs(q[0] - XS[0]) < 1e-4) or \
                  (abs(p[0] - XS[-1]) < 1e-4 and abs(q[0] - XS[-1]) < 1e-4)
        outer_y = (abs(p[1] - YS[0]) < 1e-4 and abs(q[1] - YS[0]) < 1e-4) or \
                  (abs(p[1] - YS[-1]) < 1e-4 and abs(q[1] - YS[-1]) < 1e-4)
        if outer_x or outer_y:
            continue
        pull = 0.055
        a_f = V(p[0] + (cx - p[0]) * pull, p[1] + (cy - p[1]) * pull, -0.02)
        d_f = V(q[0] + (cx - q[0]) * pull, q[1] + (cy - q[1]) * pull, -0.02)
        # Rust stain bordering the crack on the front face.
        c.stroke(b, "sluice_iron", [a_f, d_f], 0.24, (0, 0, -1), "6e3018", lift=0.014, key=("rcrack", i, j, k))
        # Bright torn steel edge right on the crack lip so it reads against dark shadow & daylight gaps at 100 m.
        a_e = V(p[0] + (cx - p[0]) * 0.01, p[1] + (cy - p[1]) * 0.01, -0.02)
        d_e = V(q[0] + (cx - q[0]) * 0.01, q[1] + (cy - q[1]) * 0.01, -0.02)
        c.stroke(b, "flat_paint", [a_e, d_e], 0.095, (0, 0, -1), TORN_LIP, lift=0.026, key=("tornf", i, j, k))


def frame(b, boxes):
    for side in (-1, 1):
        label = "neg_x" if side < 0 else "pos_x"
        x0, x1 = sorted((side * 4.45, side * 5.0))
        with boxes.around(b, "post_" + label):
            c.slab(b, "sluice_iron", (x0, 0.0, -0.42), (x1, 8.0, 0.38), c.PLATE, chamfer=0.05, edge=c.IRON_EDGE)
        # Sturdy bolted corner cap gusset on the permanent jamb (stays inside 10 x 8 x 1.05 bounds).
        gx0, gx1 = sorted((side * 4.18, side * 4.95))
        c.slab(b, "sluice_iron", (gx0, 7.35, -0.36), (gx1, 7.98, 0.32), c.IRON_DARK, chamfer=0.03, edge=c.IRON_EDGE)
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
            c.stroke(b, "sluice_iron", [(x0, 0.08, -0.4), (x0 + 0.22, 0.21, -0.4)], 0.14, (0, 0, -1),
                     HAZARD_YELLOW, key=("sill", k), wear=0.18)


def build_panel_geometry(b, i, j):
    points = outline(i, j, open_gaps=True)
    plate(b, points, PANEL_COLORS[(i, j)])
    lo_x = XS[i] + (0.04 if i == 0 else 0.32)
    hi_x = XS[i + 1] - (0.04 if i == len(XS) - 2 else 0.32)
    for m, y in enumerate(BEAMS):
        if YS[j] + 0.22 < y < YS[j + 1] - 0.22:
            # Beam stubs stop short of the open cracks so daylight cuts right across the stiffeners.
            xl = lo_x + (0.28 * noise("end", i, j, m) if i > 0 else 0.0)
            xr = hi_x - (0.28 * noise("end2", i, j, m) if i < len(XS) - 2 else 0.0)
            beam(b, xl, xr, y, ("panel", i, j, m), edge_color=TORN_LIP if (i == 1 or m in (1, 2, 3)) else c.IRON_EDGE)
    panel_details(b, i, j, points)


def whole():
    root = kit.node("SlotBulkheadModel")
    b = c.Build("Bulkhead")
    boxes = c.Boxes()
    frame(b, boxes)
    with boxes.around(b, "plate"):
        for j in range(len(YS) - 1):
            for i in range(len(XS) - 1):
                build_panel_geometry(b, i, j)
    b.done(parent=root)
    c.ship(root, "slot_bulkhead", "park_large", RECIPE,
           "Six mismatched patched, rusted iron panels held by bolted jambs and hazard sill, with jagged open "
           "daylight cracks and bright torn edges so it reads as breakable from 100 m",
           "floor, middle; face towards -z (the slot's approach)", boxes)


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
            build_panel_geometry(b, i, j)
            b.done(origin=((XS[i] + XS[i + 1]) / 2.0, (YS[j] + YS[j + 1]) / 2.0, 0.0), parent=root)
    c.ship(root, "slot_bulkhead_broken", "chunk", RECIPE,
           "Posts and sill (they stay) and six torn patched panels that match the whole gate; panels are visual chunks",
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
