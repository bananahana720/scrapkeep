"""World 2 Sinkhole Warden piece #1: 3 repeating 22.5-degree floor wedge variants (whole & bulged).

Exports 6 GLBs (all share identical ±11.25 deg boundary seams, r=8..40 m, sleepers at r=33,26,18,
studs at r=26,18 so any mix of A/B/C around the 16 slots butts seamlessly and kills the 16-spoke
starburst at 60 m):
  - bc_floor_whole.glb, bc_floor_whole_b.glb, bc_floor_whole_c.glb
  - bc_floor_bulged.glb, bc_floor_bulged_b.glb, bc_floor_bulged_c.glb

Craft:
  - Variable plank widths across every course (never equal slices)
  - Staggered radial plank ends that do not line up cleanly
  - Cross-laid scab-patch boards over an old plugged hole (variants B and C)
  - Irregular oozing pale mud caulk beads along seams
  - Cooler, lighter ring beams / sleepers / studs (counteracts w2_timber_beam red tint)
  - Flat top decking within 3 cm ([-0.013, +0.012]) except _bulged inside r <= 14 m (up to +0.12 m)

Origin: (0, 0, 0) at floor center on ground plane (Y = 0.0).
Budgets: <= 2,812 tris per wedge (16x <= 45,000 T), <= 6 shared draws.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/bc_floor.py
"""
import math
import os
import sys

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, hn, mix3, mul3, g  # noqa: E402
import common  # noqa: E402

HALF_A = math.pi / 16.0  # 11.25 deg (full wedge = 22.5 deg)
R_INNER = 8.0
R_OUTER = 40.0

# Lifted one step lighter than _camp_w2_common; ring beams shifted cooler/less red
# to neutralize w2_timber_beam's reddish brown albedo.
C_DECK_A = (0.76, 0.65, 0.52)
C_DECK_B = (0.68, 0.59, 0.47)
C_DECK_C = (0.73, 0.63, 0.51)
C_DECK_WET = (0.58, 0.52, 0.45)
C_DECK_NEW = (0.85, 0.76, 0.60)
C_DECK_EDGE = (0.83, 0.74, 0.60)
C_BEAM = (0.80, 0.92, 0.88)          # cooler + lighter counter-tint for red w2_timber_beam
C_SLEEPER = (0.84, 0.94, 0.89)
C_STUD = (0.87, 0.96, 0.90)
C_CAULK_MUD = (0.78, 0.67, 0.50)     # warm ochre-tan mud caulk
C_CAULK_OOZE = (0.82, 0.72, 0.55)    # paler freshly squeezed ooze
C_STEEL = (0.68, 0.67, 0.65)
C_STEEL_LT = (0.86, 0.84, 0.80)
C_STEEL_DK = (0.50, 0.50, 0.51)
C_RUST = (0.72, 0.44, 0.29)
C_VERDIGRIS = (0.50, 0.70, 0.60)
C_NAIL_SHANK = (0.92, 0.90, 0.86)
C_GAP_GLOW = (0.98, 0.62, 0.22)

# Three wedge variants (A='', B='_b', C='_c') with distinct plank width weights,
# replacement board indices, staggered ends, and old-hole patch locations.
VARIANTS = {
    "": {
        "seed": 11,
        "weights": {
            0: (1.28, 0.78, 1.15, 0.86, 1.08),
            1: (1.28, 0.78, 1.15, 0.86, 1.08),
            2: (0.82, 1.32, 0.94, 1.18, 0.76, 1.10),
            3: (1.14, 0.78, 1.24, 0.88, 1.08, 0.74, 1.16),
            4: (0.84, 1.18, 0.92, 1.28, 0.76, 1.06, 1.22, 0.80),
        },
        "new": {0: (2,), 2: (4,), 4: ()},
        "patch": None,
        "glow_joints": (0, 2),
        "ooze": ((2, 1), (3, 4), (4, 2)),
    },
    "_b": {
        "seed": 37,
        "weights": {
            0: (0.80, 1.22, 0.88, 1.34, 0.92),
            1: (0.80, 1.22, 0.88, 1.34, 0.92),
            2: (1.25, 0.74, 1.08, 0.88, 1.30, 0.82),
            3: (0.86, 1.28, 0.78, 1.18, 0.92, 1.24, 0.80),
            4: (1.20, 0.76, 1.12, 0.84, 1.30, 0.88, 0.78, 1.18),
        },
        "new": {0: (0,), 3: (2,), 4: (5,)},
        # Short cross-laid boards patching an old hole in Course 2
        "patch": {"r": 21.8, "ang": -0.048, "boards": 2, "w": 2.45},
        "glow_joints": (1, 3),
        "ooze": ((2, 3), (3, 1), (4, 5)),
    },
    "_c": {
        "seed": 73,
        "weights": {
            0: (1.06, 1.30, 0.74, 0.96, 1.22),
            1: (1.06, 1.30, 0.74, 0.96, 1.22),
            2: (0.92, 0.78, 1.36, 1.08, 0.82, 1.16),
            3: (1.26, 0.90, 0.76, 1.22, 1.12, 0.84, 0.98),
            4: (0.78, 1.10, 1.32, 0.82, 0.94, 1.24, 0.86, 1.12),
        },
        "new": {2: (1,), 3: (6,), 4: (3,)},
        # Short cross-laid boards patching an old hole in Course 3
        "patch": {"r": 29.6, "ang": 0.052, "boards": 2, "w": 2.75},
        "glow_joints": (0, 3),
        "ooze": ((2, 0), (3, 3), (4, 6)),
    },
}


def _setup_slots():
    w2.setup_w2_slots()
    common.SLOTS["steel"] = {"vc": True, "rough": 0.78, "metal": 0.42}
    common.SLOTS["timber"] = {"vc": True, "rough": 0.86, "metal": 0.04}
    common.SLOTS["timber_beam"] = {"vc": True, "rough": 0.84, "metal": 0.04}
    common.SLOTS["timber_post"] = {"vc": True, "rough": 0.84, "metal": 0.04}
    common.SLOTS["rock"] = {"vc": True, "rough": 0.94, "metal": 0.0}
    common.SLOTS["lamp"] = {"color": "ffab40", "emit": 2.3, "rough": 0.25}


def _pt(r, ang, y):
    return Vector(g(math.sin(ang) * r, y, math.cos(ang) * r))


def _ensure_positive_volume(bm):
    bm.faces.ensure_lookup_table()
    visited = set()
    for start in bm.faces:
        if start in visited:
            continue
        stack = [start]
        island = []
        visited.add(start)
        while stack:
            f = stack.pop()
            island.append(f)
            for e in f.edges:
                for nf in e.link_faces:
                    if nf not in visited:
                        visited.add(nf)
                        stack.append(nf)
        vol = 0.0
        for f in island:
            vs = [v.co for v in f.verts]
            for i in range(1, len(vs) - 1):
                vol += vs[0].dot(vs[i].cross(vs[i + 1])) / 6.0
        if vol < 0.0:
            bmesh.ops.reverse_faces(bm, faces=island)


def _radial_plank(part, slot, r0, r1, a0, a1, y_bot, y_top, ch=0.014,
                  top_lifts=(0.0, 0.0, 0.0, 0.0), bot_lifts=None,
                  col=C_DECK_A, edge_col=None):
    """Closed manifold radial trapezoidal board with top-edge chamfer (10 quads = 20 tris)."""
    if bot_lifts is None:
        bot_lifts = top_lifts
    ch_a0 = min(ch / max(r0, 1.0), (a1 - a0) * 0.20)
    ch_a1 = min(ch / max(r1, 1.0), (a1 - a0) * 0.20)
    ch_r = min(ch, (r1 - r0) * 0.16)
    ch_y = min(ch * 0.9, (y_top - y_bot) * 0.25)

    corners = [(r0, a0), (r1, a0), (r1, a1), (r0, a1)]
    in_corners = [
        (r0 + ch_r, a0 + ch_a0),
        (r1 - ch_r, a0 + ch_a1),
        (r1 - ch_r, a1 - ch_a1),
        (r0 + ch_r, a1 - ch_a0),
    ]
    vb = [part.bm.verts.new(_pt(r, a, y_bot + bot_lifts[i])) for i, (r, a) in enumerate(corners)]
    vs = [part.bm.verts.new(_pt(r, a, y_top - ch_y + top_lifts[i])) for i, (r, a) in enumerate(corners)]
    vt = [part.bm.verts.new(_pt(r, a, y_top + top_lifts[i])) for i, (r, a) in enumerate(in_corners)]

    f_bot = part.bm.faces.new((vb[3], vb[2], vb[1], vb[0]))
    f_top = part.bm.faces.new((vt[0], vt[1], vt[2], vt[3]))
    sides = []
    chamfs = []
    for i in range(4):
        j = (i + 1) % 4
        sides.append(part.bm.faces.new((vb[i], vb[j], vs[j], vs[i])))
        chamfs.append(part.bm.faces.new((vs[i], vs[j], vt[j], vt[i])))

    part.paint([f_top], slot, col)
    part.paint([f_bot], slot, mul3(col, 0.72))
    part.paint(sides, slot, mul3(col, 0.80))
    part.paint(chamfs, slot, edge_col if edge_col is not None else mix3(col, C_DECK_EDGE, 0.45))


def _arc_band(part, slot, r0, r1, a_start, a_end, y0, y1, segs, col):
    in_b, out_b, in_t, out_t = [], [], [], []
    for s in range(segs + 1):
        ang = a_start + (a_end - a_start) * s / float(segs)
        in_b.append(part.bm.verts.new(_pt(r0, ang, y0)))
        out_b.append(part.bm.verts.new(_pt(r1, ang, y0)))
        in_t.append(part.bm.verts.new(_pt(r0, ang, y1)))
        out_t.append(part.bm.verts.new(_pt(r1, ang, y1)))
    faces = []
    for s in range(segs):
        faces.append(part.bm.faces.new((in_b[s + 1], in_b[s], out_b[s], out_b[s + 1])))
        faces.append(part.bm.faces.new((in_t[s], out_t[s], out_t[s + 1], in_t[s + 1])))
        faces.append(part.bm.faces.new((in_b[s], in_b[s + 1], in_t[s + 1], in_t[s])))
        faces.append(part.bm.faces.new((out_b[s + 1], out_b[s], out_t[s], out_t[s + 1])))
    faces.append(part.bm.faces.new((in_b[0], in_t[0], out_t[0], out_b[0])))
    faces.append(part.bm.faces.new((out_b[-1], out_t[-1], in_t[-1], in_b[-1])))
    part.paint(faces, slot, col)


def _radial_strip(part, slot, r0, r1, a0, a1, y0, y1, col):
    corners = [(r0, a0), (r1, a0), (r1, a1), (r0, a1)]
    vb = [part.bm.verts.new(_pt(r, a, y0)) for r, a in corners]
    vt = [part.bm.verts.new(_pt(r, a, y1)) for r, a in corners]
    f_bot = part.bm.faces.new((vb[3], vb[2], vb[1], vb[0]))
    f_top = part.bm.faces.new((vt[0], vt[1], vt[2], vt[3]))
    sides = [part.bm.faces.new((vb[i], vb[(i + 1) % 4], vt[(i + 1) % 4], vt[i])) for i in range(4)]
    part.paint([f_bot, f_top] + sides, slot, col)


def _oriented_box(part, slot, r, ang, y_bot, y_top, w_tan, d_rad, ch=0.015,
                  tilt_r=0.0, tilt_t=0.0, col=C_STEEL):
    y_mid = 0.5 * (y_bot + y_top)
    h = y_top - y_bot
    rot_m = Matrix.Rotation(ang, 4, "Z") @ Matrix.Rotation(tilt_r, 4, "X") @ Matrix.Rotation(tilt_t, 4, "Y")
    sub = bmesh.new()
    bmesh.ops.create_cube(sub, size=1.0, matrix=Matrix.Diagonal((w_tan, d_rad, h, 1.0)))
    cx = min(ch, w_tan * 0.25, d_rad * 0.25, h * 0.25)
    if cx > 1e-4:
        bmesh.ops.bevel(sub, geom=list(sub.edges), offset=cx, segments=1, affect="EDGES", clamp_overlap=True)
    xf = Matrix.Translation(_pt(r, ang, y_mid)) @ rot_m
    vmap = {v: part.bm.verts.new(xf @ v.co) for v in sub.verts}
    faces = [part.bm.faces.new([vmap[v] for v in f.verts]) for f in sub.faces]
    sub.free()
    part.paint(faces, slot, col)


def _nail_head(part, r, ang, y_deck, pull=0.0, tilt_t=0.0, tilt_r=0.0, col_head=C_STEEL_LT):
    base_y = y_deck - 0.035
    if pull > 0.015:
        shank_h = pull + 0.055
        p0 = _pt(r, ang, base_y)
        p1 = _pt(r, ang, y_deck + pull) + Vector((math.sin(tilt_t) * shank_h * 0.22, 0.0, 0.0))
        part.rod("steel", p0, p1, 0.026, segs=4, color=C_NAIL_SHANK)
        _oriented_box(part, "steel", r, ang, y_deck + pull - 0.008, y_deck + pull + 0.026,
                      0.105, 0.105, ch=0.0, tilt_r=tilt_r, tilt_t=tilt_t, col=col_head)
    else:
        _oriented_box(part, "steel", r, ang, y_deck - 0.018, y_deck + 0.020,
                      0.092, 0.092, ch=0.0, tilt_r=tilt_r, tilt_t=tilt_t, col=col_head)


def _bulge_lift(r, ang, plank_idx, bulged, seed=11):
    if not bulged or r >= 14.0:
        return 0.0
    t = max(0.0, min(1.0, (14.0 - r) / 6.0))
    env = t * t * (3.0 - 2.0 * t)
    board_bias = 0.68 + 0.32 * hn(plank_idx, seed, 19)
    joint_wave = 0.78 + 0.22 * math.sin(ang * 24.0 + plank_idx * 1.9 + seed)
    return min(0.12, 0.12 * env * board_bias * joint_wave)


def _weather_floor(part, seed=11):
    part.bm.faces.ensure_lookup_table()
    col_layer = part.col
    for f in part.bm.faces:
        slot = part.slots[f.material_index]
        if slot == "lamp":
            continue
        cb = f.calc_center_median()
        gx, gy, gz = cb.x, cb.z, -cb.y
        r = math.hypot(gx, gz)
        ny = f.normal.z
        lin = f.loops[0][col_layer]
        srgb = tuple(max(0.0, min(1.0, lin[i] ** (1.0 / 2.2))) for i in range(3))
        if slot == "steel":
            n = hn(round(gx * 2.1), round(gy * 3.0), round(gz * 2.1), seed)
            if n > 0.74:
                srgb = mix3(srgb, C_RUST, (n - 0.74) * 0.85)
            elif n < 0.13:
                srgb = mix3(srgb, C_VERDIGRIS, (0.13 - n) * 1.9)
        elif slot in ("timber", "timber_beam", "timber_post"):
            if r > 35.0:
                wet = min(1.0, (r - 35.0) / 5.0) * 0.20
                srgb = mix3(srgb, C_DECK_WET, wet)
            n = hn(round(gx * 1.7), round(gz * 1.7), round(gy * 2.0), seed)
            srgb = mul3(srgb, 0.92 + 0.15 * n)
        if ny > 0.55 and slot != "timber_beam":
            srgb = mix3(srgb, (0.95, 0.93, 0.88), 0.08)
        srgb = tuple(max(0.32, min(1.0, c)) for c in srgb)
        out = common.rgba(srgb)
        for loop in f.loops:
            loop[col_layer] = out


def _weighted_edges(weights):
    tot = sum(weights)
    edges = [-HALF_A]
    acc = 0.0
    for w in weights:
        acc += w
        edges.append(-HALF_A + (2.0 * HALF_A) * (acc / tot))
    edges[-1] = HALF_A
    return edges


def build_floor(bulged=False, suffix=""):
    _setup_slots()
    cfg = VARIANTS[suffix]
    seed = cfg["seed"]
    tag = "bulged" if bulged else "whole"
    name = f"bc_floor_{tag}{suffix}"
    root = common.empty(f"BCFloor{tag.title()}{suffix.replace('_', '').upper()}")
    part = Part("FloorWedge")

    # 1. Under-deck structural slab (flush ±HALF_A)
    _arc_band(part, "timber_beam", 14.0, R_OUTER - 0.35, -HALF_A, HALF_A, -0.96, -0.20, 4, mul3(C_BEAM, 0.86))
    if bulged:
        _arc_band(part, "timber_beam", R_INNER, 13.98, -HALF_A, HALF_A, -0.96, -0.34, 4, mul3(C_BEAM, 0.72))
    else:
        _arc_band(part, "timber_beam", R_INNER, 13.98, -HALF_A, HALF_A, -0.96, -0.20, 4, mul3(C_BEAM, 0.86))

    # 2. Outer iron caisson rim & recessed mud caulk
    _arc_band(part, "steel", R_OUTER - 0.60, R_OUTER, -HALF_A, HALF_A, -1.00, 0.024, 4, C_STEEL_LT)
    _arc_band(part, "rock", R_OUTER - 0.78, R_OUTER - 0.61, -HALF_A, HALF_A, -0.24, 0.008, 4, C_CAULK_MUD)
    for b in range(5):
        ang = -HALF_A + (2.0 * HALF_A) * (b + 0.5) / 5.0
        _nail_head(part, R_OUTER - 0.30, ang, 0.020, pull=0.0, col_head=C_STEEL_LT)

    # 3. Three concentric ring binding strips at r = 18.0, 26.0, 33.0 (cooler/lighter C_BEAM)
    for rr in (18.0, 26.0, 33.0):
        _arc_band(part, "timber_beam", rr - 0.36, rr + 0.36, -HALF_A, HALF_A, -0.24, 0.015, 3, C_BEAM)
        _arc_band(part, "rock", rr - 0.44, rr - 0.37, -HALF_A, HALF_A, -0.18, -0.012, 3, C_CAULK_MUD)
        _arc_band(part, "rock", rr + 0.37, rr + 0.44, -HALF_A, HALF_A, -0.18, -0.012, 3, C_CAULK_MUD)
        plate_half_a = 0.24 / rr
        _oriented_box(part, "steel", rr, -HALF_A + plate_half_a, -0.02, 0.024, 0.44, 0.72, ch=0.0, col=C_STEEL_LT)
        _oriented_box(part, "steel", rr, HALF_A - plate_half_a, -0.02, 0.024, 0.44, 0.72, ch=0.0, col=C_STEEL_LT)

    # 4. Variable-width radial plank courses with staggered ends + oozing caulk beads
    courses = [
        (R_INNER + 0.04, 13.92, 0.0052 if bulged else 0.0018),
        (14.08, 17.55, 0.0018),
        (18.45, 25.55, 0.0015),
        (26.45, 32.55, 0.0013),
        (33.45, R_OUTER - 0.79, 0.0011),
    ]
    glow_joints = set(cfg["glow_joints"])
    ooze_set = set(cfg["ooze"])

    for ci, (r0, r1, gap_a) in enumerate(courses):
        edges = _weighted_edges(cfg["weights"][ci])
        n_planks = len(edges) - 1
        new_idxs = cfg["new"].get(ci, ())
        for pi in range(n_planks):
            a0 = edges[pi] + gap_a * 0.5
            a1 = edges[pi + 1] - gap_a * 0.5
            # Subtle staggered ends (ends don't line up straight across the ring!)
            # Keep r=14.0 flush on _bulged inner boards so the lifted seam still closes cleanly.
            stagger0 = (hn(ci, pi, seed, 41) - 0.5) * 0.14 if not (bulged and ci == 0) else 0.0
            stagger1 = (hn(ci, pi, seed, 43) - 0.5) * 0.14 if not (bulged and ci == 0) else 0.0
            pr0 = r0 + (stagger0 if ci >= 2 else 0.0)
            pr1 = r1 + (stagger1 if ci in (1, 2, 3) else 0.0)
            is_new = pi in new_idxs
            if is_new:
                base_col = C_DECK_NEW
            else:
                pick = (pi + ci + seed) % 3
                base_col = C_DECK_A if pick == 0 else (C_DECK_B if pick == 1 else C_DECK_C)
                base_col = mul3(base_col, 0.94 + 0.14 * hn(ci, pi, seed, 7))
            y_top = (hn(ci, pi, seed, 31) - 0.5) * 0.020
            if is_new:
                y_top = 0.006

            if bulged and ci == 0:
                bias_l = 0.55 + 0.45 * hn(pi, seed, 3)
                bias_r = 0.55 + 0.45 * hn(pi, seed, 5)
                l0 = _bulge_lift(pr0, a0, pi, True, seed) * bias_l
                l3 = _bulge_lift(pr0, a1, pi, True, seed) * bias_r
                _radial_plank(part, "timber", pr0, pr1, a0, a1, -0.36, y_top, ch=0.018,
                              top_lifts=(l0, 0.0, 0.0, l3), bot_lifts=(l0 * 0.25, 0.0, 0.0, l3 * 0.25),
                              col=base_col, edge_col=C_DECK_EDGE)
                if pi in glow_joints and pi < n_planks - 1:
                    a_gap = edges[pi + 1]
                    gw = max(0.012, gap_a * pr0 * 0.65)
                    r_end = 11.4 + 1.3 * hn(pi, seed, 13)
                    _radial_strip(part, "lamp", pr0 + 0.10, r_end, a_gap - gw / 10.0, a_gap + gw / 10.0,
                                  -0.36, -0.20, C_GAP_GLOW)
                a_mid = 0.5 * (a0 + a1)
                for nr_off, pull_base in ((pr0 + 0.42, 0.075), (pr0 + 2.8, 0.042)):
                    surf_y = y_top + _bulge_lift(nr_off, a_mid, pi, True, seed) * 0.5 * (bias_l + bias_r)
                    pull = pull_base + 0.025 * hn(pi, int(nr_off), seed, 23)
                    _nail_head(part, nr_off, a_mid - (a1 - a0) * 0.18, surf_y, pull=pull,
                               tilt_t=(hn(pi, seed, 9) - 0.5) * 0.35, tilt_r=(hn(pi, seed, 11) - 0.5) * 0.25)
                    _nail_head(part, nr_off, a_mid + (a1 - a0) * 0.18, surf_y, pull=pull * 0.75,
                               tilt_t=(hn(pi, seed, 13) - 0.5) * 0.35, tilt_r=(hn(pi, seed, 15) - 0.5) * 0.25)
            else:
                _radial_plank(part, "timber", pr0, pr1, a0, a1, -0.22, y_top, ch=0.014,
                              col=base_col, edge_col=C_DECK_EDGE)
                if pi < n_planks - 1:
                    a_gap = edges[pi + 1]
                    if (ci, pi) in ooze_set:
                        # Oozing caulk mud squeezed up slightly proud between boards (+0.016 m puffy lump)
                        r_oz = pr0 + (pr1 - pr0) * (0.28 + 0.42 * hn(ci, pi, seed, 53))
                        _radial_strip(part, "rock", r_oz - 0.65, r_oz + 0.65,
                                      a_gap - 0.0042, a_gap + 0.0042, -0.16, 0.016, C_CAULK_OOZE)
                    else:
                        _radial_strip(part, "rock", pr0 + 0.08, pr1 - 0.08,
                                      a_gap - 0.0016, a_gap + 0.0016, -0.18, -0.012, C_CAULK_MUD)
                a_mid = 0.5 * (a0 + a1)
                if ci in (0, 2, 3, 4) and (pi + seed) % 2 == 0:
                    _nail_head(part, pr0 + 0.38, a_mid, y_top, pull=0.0)
                    _nail_head(part, pr1 - 0.38, a_mid, y_top, pull=0.0)

        if ci == 0 and not bulged:
            _radial_strip(part, "rock", 13.94, 14.06, -HALF_A, HALF_A, -0.18, -0.012, C_CAULK_MUD)
        if ci == 0 and bulged:
            _radial_strip(part, "lamp", R_INNER + 0.04, R_INNER + 0.28, -HALF_A + 0.025, HALF_A - 0.025,
                          -0.36, -0.21, C_GAP_GLOW)

    # 5. Cross-laid scab-patch boards laid across an old plugged hole (variants B and C)
    if cfg["patch"] is not None:
        pc = cfg["patch"]
        for bi in range(pc["boards"]):
            dr = (bi - 0.5 * (pc["boards"] - 1)) * 0.44
            _oriented_box(part, "timber", pc["r"] + dr, pc["ang"], -0.012, 0.026,
                          pc["w"], 0.36, ch=0.0, tilt_t=(bi - 0.5) * 0.004,
                          col=C_DECK_NEW if bi == 0 else C_DECK_A)
            # Nails pinning patch ends
            for dt in (-0.42, 0.42):
                _nail_head(part, pc["r"] + dr, pc["ang"] + dt * pc["w"] / pc["r"], 0.024, pull=0.0)

    # 6. Iron mending straps spanning plank joints (unique angle per variant!)
    strap_ang = -0.055 if suffix == "" else (0.042 if suffix == "_b" else -0.018)
    if bulged:
        strap_r = 10.6
        strap_y = 0.5 * (_bulge_lift(strap_r, strap_ang, 1, True, seed)
                         + _bulge_lift(strap_r, strap_ang, 2, True, seed)) - 0.025
        _oriented_box(part, "steel", strap_r, strap_ang, strap_y - 0.030, strap_y + 0.032, 1.35, 0.24, ch=0.0,
                      tilt_r=0.018, tilt_t=-0.025, col=C_STEEL_LT)
    else:
        _oriented_box(part, "steel", 10.6, strap_ang, -0.018, 0.022, 1.35, 0.24, ch=0.0, col=C_STEEL)
    _oriented_box(part, "steel", 22.0, 0.068 if suffix != "_b" else -0.072, -0.018, 0.022, 1.55, 0.24, ch=0.0, col=C_STEEL)
    _oriented_box(part, "steel", 29.8, -0.048 if suffix != "_c" else 0.054, -0.018, 0.022, 1.80, 0.24, ch=0.0, col=C_STEEL_LT)

    # 7. Exact Sleepers & Studs on +Z ray (identical positions across all 3 variants)
    for rr in (33.0, 26.0, 18.0):
        _oriented_box(part, "timber_beam", rr, 0.0, -0.025, 0.325, 0.55, 2.60, ch=0.028, col=C_SLEEPER)
        for dr in (-0.88, 0.88):
            _oriented_box(part, "steel", rr + dr, 0.0, -0.025, 0.348, 0.62, 0.18, ch=0.0, col=C_STEEL_LT)
            _nail_head(part, rr + dr, -0.18 / rr, 0.345, pull=0.0, col_head=C_STEEL_LT)
            _nail_head(part, rr + dr, 0.18 / rr, 0.345, pull=0.0, col_head=C_STEEL_LT)
        if rr in (26.0, 18.0):
            _oriented_box(part, "steel", rr, 0.0, 0.29, 0.39, 0.44, 0.44, ch=0.0, col=C_STEEL_DK)
            _oriented_box(part, "timber_post", rr, 0.0, 0.34, 0.82, 0.35, 0.35, ch=0.022, col=C_STUD)
            _oriented_box(part, "steel", rr, 0.0, 0.80, 0.86, 0.40, 0.40, ch=0.0, col=C_STEEL_LT)

    _weather_floor(part, seed=seed)
    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    _ensure_positive_volume(part.bm)
    part.to_object(origin=g(0.0, 0.0, 0.0), parent=root)

    bpy_tris = common.tri_total(root)
    draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
    print(f"BC_FLOOR {name}: {bpy_tris} tris / {draws} draws (16x = {bpy_tris * 16} tris, cap 45000 T / 6 D)")
    if bpy_tris * 16 > 45000 or draws > 6:
        raise SystemExit(f"{name} exceeded budget: 16x={bpy_tris * 16} T, {draws} D")

    dst = os.path.join(common.MODELS, "world_two", name + ".glb")
    common.export(root, dst, recalc_closed=False)


if __name__ == "__main__":
    for sfx in ("", "_b", "_c"):
        build_floor(bulged=False, suffix=sfx)
        build_floor(bulged=True, suffix=sfx)
