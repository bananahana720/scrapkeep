"""World 2 Sinkhole Warden piece #1: bc_floor_whole.glb, bc_floor_bulged.glb.

One 22.5-degree wedge (radius 8.0 m to 40.0 m) that repeats 16 times around Y at +22.5 deg steps
to form the sealed Ø80 m wooden caisson floor. Centered on the +Z ray (theta in [-11.25, +11.25] deg).

Top decking surface Y stays within 3 cm of 0.0 m ([-0.014, +0.012]) so a ball at 35 m/s rolls
silently. Slab underside drops to Y = -1.0 m matching SwarmPoolFloor thickness.

Matches sinkhole-warden-parts-list.md:
  - Sleeper on +Z ray at r = 33, 26, 18: 0.55 x 0.35 x 2.6, centered Y = +0.15 (embedded -0.025..+0.325)
  - Stud on +Z ray at r = 26, 18: 0.35 wide, seated into sleeper at Y = +0.29 up to Y = +0.86
    (no floating gap above sleeper; collar + cap plate)

Two versions:
  - bc_floor_whole.glb  : nailed shut, pale mud caulk beads in seams, a few subtle newer boards.
  - bc_floor_bulged.glb : identical for r > 14.0 m; inside r <= 14.0 m planks buckle upward at
                          joints by up to 0.12 m, nails/straps pop proud with visible shanks,
                          caulk drops away exposing fissures, warm lamp strips glow from below.

Origin: (0, 0, 0) at the floor center on the ground plane (Y = 0.0).
Budgets: <= 2,812 tris per wedge (<= 45,000 tris across all 16), <= 6 shared draws.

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

HALF_A = math.pi / 16.0  # 11.25 degrees (full wedge = 22.5 deg)
R_INNER = 8.0
R_OUTER = 40.0

# Lifted one step lighter than _camp_w2_common so dark Sinkhole shaft shadows keep readable hue.
C_DECK_A = (0.76, 0.64, 0.50)
C_DECK_B = (0.68, 0.57, 0.45)
C_DECK_WET = (0.58, 0.50, 0.42)
C_DECK_NEW = (0.86, 0.74, 0.56)      # newer unweathered replacement board (subtle, avoids pinwheel)
C_DECK_EDGE = (0.84, 0.73, 0.58)
C_BEAM = (0.94, 0.80, 0.62)          # lifted strongly so w2_timber_beam matches deck warmth
C_SLEEPER = (0.96, 0.83, 0.64)
C_STUD = (0.98, 0.86, 0.67)
C_CAULK_MUD = (0.76, 0.63, 0.46)     # warm ochre-tan mud caulk (counters cool basalt_stone tint)
C_STEEL = (0.68, 0.67, 0.65)
C_STEEL_LT = (0.86, 0.84, 0.80)
C_STEEL_DK = (0.50, 0.50, 0.51)
C_RUST = (0.72, 0.44, 0.29)
C_VERDIGRIS = (0.50, 0.70, 0.60)
C_NAIL_SHANK = (0.92, 0.90, 0.86)
C_GAP_GLOW = (0.98, 0.64, 0.24)


def _setup_slots():
    w2.setup_w2_slots()
    common.SLOTS["steel"] = {"vc": True, "rough": 0.78, "metal": 0.42}
    common.SLOTS["timber"] = {"vc": True, "rough": 0.86, "metal": 0.04}
    common.SLOTS["timber_beam"] = {"vc": True, "rough": 0.84, "metal": 0.04}
    common.SLOTS["timber_post"] = {"vc": True, "rough": 0.84, "metal": 0.04}
    common.SLOTS["rock"] = {"vc": True, "rough": 0.94, "metal": 0.0}
    common.SLOTS["lamp"] = {"color": "ffab40", "emit": 2.4, "rough": 0.25}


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
    """Closed manifold radial trapezoidal board with top-edge chamfer (10 quads = 20 tris).

    Corner order: (r0,a0), (r1,a0), (r1,a1), (r0,a1).
    """
    if bot_lifts is None:
        bot_lifts = top_lifts
    r_mid = 0.5 * (r0 + r1)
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
    return r_mid


def _arc_band(part, slot, r0, r1, a_start, a_end, y0, y1, segs, col):
    """Single continuous closed manifold curved prism (zero welded internal walls, fewer tris)."""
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


def _radial_strip(part, slot, r0, r1, a0, a1, y0, y1, col, lifts=(0.0, 0.0, 0.0, 0.0)):
    """Simple closed 6-quad radial prism (12 tris) for caulk beads, straps, and ring curbs."""
    corners = [(r0, a0), (r1, a0), (r1, a1), (r0, a1)]
    vb = [part.bm.verts.new(_pt(r, a, y0 + lifts[i])) for i, (r, a) in enumerate(corners)]
    vt = [part.bm.verts.new(_pt(r, a, y1 + lifts[i])) for i, (r, a) in enumerate(corners)]
    f_bot = part.bm.faces.new((vb[3], vb[2], vb[1], vb[0]))
    f_top = part.bm.faces.new((vt[0], vt[1], vt[2], vt[3]))
    sides = [part.bm.faces.new((vb[i], vb[(i + 1) % 4], vt[(i + 1) % 4], vt[i])) for i in range(4)]
    part.paint([f_bot, f_top] + sides, slot, col)


def _oriented_box(part, slot, r, ang, y_bot, y_top, w_tan, d_rad, ch=0.015,
                  tilt_r=0.0, tilt_t=0.0, col=C_STEEL):
    """Chamfered box aligned to local radial frame at (r, ang)."""
    y_mid = 0.5 * (y_bot + y_top)
    h = y_top - y_bot
    rot_m = Matrix.Rotation(ang, 4, "Z") @ Matrix.Rotation(tilt_r, 4, "X") @ Matrix.Rotation(tilt_t, 4, "Y")
    # Build in Blender local axes (X tangent, Y radial-back=-Z, Z up)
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
    """Watertight forged square-dome nail head (12 tris); when pulled, adds thick bare steel shank."""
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


def _bulge_lift(r, ang, plank_idx, bulged):
    """Smooth lift up to +0.12 m ONLY inside r <= 14.0 m, tapering strictly to 0.0 at r = 14.0 m."""
    if not bulged or r >= 14.0:
        return 0.0
    t = max(0.0, min(1.0, (14.0 - r) / 6.0))
    # Stronger heave right at the inner joints (r = 8.0..11.2)
    env = t * t * (3.0 - 2.0 * t)
    # Deterministic per-board tilt/offset so adjacent boards open real cracks up to ~12 cm high
    board_bias = 0.72 + 0.28 * hn(plank_idx, 3, 19)
    joint_wave = 0.78 + 0.22 * math.sin(ang * 24.0 + plank_idx * 1.9)
    return min(0.12, 0.12 * env * board_bias * joint_wave)


def _weather_floor(part):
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
            n = hn(round(gx * 2.1), round(gy * 3.0), round(gz * 2.1))
            if n > 0.74:
                srgb = mix3(srgb, C_RUST, (n - 0.74) * 0.85)
            elif n < 0.13:
                srgb = mix3(srgb, C_VERDIGRIS, (0.13 - n) * 1.9)
        elif slot in ("timber", "timber_beam", "timber_post"):
            # Subtle damp ring darkening near outer caisson wall (r > 35 m) without going black
            if r > 35.0:
                wet = min(1.0, (r - 35.0) / 5.0) * 0.22
                srgb = mix3(srgb, C_DECK_WET, wet)
            n = hn(round(gx * 1.7), round(gz * 1.7), round(gy * 2.0))
            srgb = mul3(srgb, 0.92 + 0.14 * n)
        if ny > 0.55:
            srgb = mix3(srgb, (0.95, 0.92, 0.86), 0.10)
        # Keep shadow base readable in Sinkhole cenote lighting
        srgb = tuple(max(0.30, min(1.0, c)) for c in srgb)
        out = common.rgba(srgb)
        for loop in f.loops:
            loop[col_layer] = out


def build_floor(bulged=False):
    _setup_slots()
    name = "bc_floor_bulged" if bulged else "bc_floor_whole"
    root = common.empty("BCFloorBulged" if bulged else "BCFloorWhole")
    part = Part("FloorWedge")

    # 1. Structural under-deck slab & radial ribs (Y = -1.0 .. -0.22) so seams never show holes from side/rim
    #    Keep exact radial bounds [-HALF_A, +HALF_A] so 16 copies butt flush with zero overlap.
    _arc_band(part, "timber_beam", 14.0, R_OUTER - 0.35, -HALF_A, HALF_A, -0.96, -0.20, 4, mul3(C_BEAM, 0.78))
    if bulged:
        _arc_band(part, "timber_beam", R_INNER, 13.98, -HALF_A, HALF_A, -0.96, -0.34, 4, mul3(C_BEAM, 0.62))
    else:
        _arc_band(part, "timber_beam", R_INNER, 13.98, -HALF_A, HALF_A, -0.96, -0.20, 4, mul3(C_BEAM, 0.78))

    # 2. Outer iron caisson flange (r = 39.4 .. 40.0) & pale mud caulk fillet
    _arc_band(part, "steel", R_OUTER - 0.60, R_OUTER, -HALF_A, HALF_A, -1.00, 0.024, 4, C_STEEL_LT)
    _arc_band(part, "rock", R_OUTER - 0.78, R_OUTER - 0.61, -HALF_A, HALF_A, -0.24, 0.008, 4, C_CAULK_MUD)

    # Outer rim bolts along r = 39.70
    for b in range(5):
        ang = -HALF_A + (2.0 * HALF_A) * (b + 0.5) / 5.0
        _nail_head(part, R_OUTER - 0.30, ang, 0.020, pull=0.0, col_head=C_STEEL_LT)

    # 3. Three concentric ring binding strips at r = 18.0, 26.0, 33.0 (flush top +0.014..+0.024 m so ball rolls smooth)
    for rr in (18.0, 26.0, 33.0):
        _arc_band(part, "timber_beam", rr - 0.36, rr + 0.36, -HALF_A, HALF_A, -0.24, 0.014, 4, C_BEAM)
        # Twin recessed warm mud caulk edges framing each ring beam (0.01 m gap from beam edge so zero weld!)
        _arc_band(part, "rock", rr - 0.44, rr - 0.37, -HALF_A, HALF_A, -0.18, -0.012, 4, C_CAULK_MUD)
        _arc_band(part, "rock", rr + 0.37, rr + 0.44, -HALF_A, HALF_A, -0.18, -0.012, 4, C_CAULK_MUD)
        # Flush iron splice plates centered on each ring timber edge (now tangent-aligned with +ang!)
        plate_half_a = 0.24 / rr
        _oriented_box(part, "steel", rr, -HALF_A + plate_half_a, -0.02, 0.024, 0.44, 0.72, ch=0.0, col=C_STEEL_LT)
        _oriented_box(part, "steel", rr, HALF_A - plate_half_a, -0.02, 0.024, 0.44, 0.72, ch=0.0, col=C_STEEL_LT)

    # 4. Radial plank courses between the ring seams.
    #    Course 1 (8.0..18.0) splits at r=14.0 so bulged lifts ONLY inside r <= 14.0 while r >= 14.0 matches _whole!
    #    (r0, r1, plank_count, new_board_indices, gap_rad)
    courses = [
        (R_INNER + 0.04, 13.92, 5, (3,), 0.0052 if bulged else 0.0018),
        (14.08, 17.55, 5, (), 0.0018),
        (18.45, 25.55, 6, (2,), 0.0015),
        (26.45, 32.55, 7, (5,), 0.0013),
        (33.45, R_OUTER - 0.79, 8, (1,), 0.0011),
    ]

    for ci, (r0, r1, n_planks, new_idxs, gap_a) in enumerate(courses):
        da = (2.0 * HALF_A) / n_planks
        for pi in range(n_planks):
            a0 = -HALF_A + pi * da + gap_a * 0.5
            a1 = -HALF_A + (pi + 1) * da - gap_a * 0.5
            is_new = pi in new_idxs
            if is_new:
                base_col = C_DECK_NEW
            else:
                base_col = C_DECK_A if (pi + ci) % 2 == 0 else C_DECK_B
                base_col = mul3(base_col, 0.94 + 0.12 * hn(ci, pi, 7))
            # Flat deck top strictly within [-0.012, +0.011] (2.3 cm <= 3.0 cm!)
            y_top = (hn(ci, pi, 31) - 0.5) * 0.020
            if is_new:
                y_top = 0.006

            if bulged and r1 <= 14.05:
                # Asymmetric corner lifts so radial cracks widen & boards pry up up to +0.12 m!
                bias_l = 0.55 + 0.45 * hn(pi, 11, 3)
                bias_r = 0.55 + 0.45 * hn(pi, 17, 5)
                l0 = _bulge_lift(r0, a0, pi, True) * bias_l
                l1 = 0.0  # anchors smoothly to r = 14.0!
                l2 = 0.0
                l3 = _bulge_lift(r0, a1, pi, True) * bias_r
                top_lifts = (l0, l1, l2, l3)
                bot_lifts = (l0 * 0.85, 0.0, 0.0, l3 * 0.85)
                _radial_plank(part, "timber", r0, r1, a0, a1, -0.22, y_top, ch=0.018,
                              top_lifts=top_lifts, bot_lifts=bot_lifts,
                              col=base_col, edge_col=C_DECK_EDGE)
                # Recessed, irregular glowing fissure strips underneath ONLY the widest pried joints
                # (deeply recessed so it reads like lantern light leaking up, not LED neon ruler lines!)
                if pi in (0, 2):
                    a_gap = -HALF_A + (pi + 1) * da
                    gw = max(0.012, gap_a * r0 * 0.65)
                    r_end = 11.4 + 1.3 * hn(pi, 5, 13)
                    _radial_strip(part, "lamp", r0 + 0.10, r_end, a_gap - gw / 10.0, a_gap + gw / 10.0,
                                  -0.36, -0.20, C_GAP_GLOW)
                # Nail heads near inner butt joint (r = 8.45) and r = 11.2 visibly PULLED upward!
                a_mid = 0.5 * (a0 + a1)
                for nr_off, pull_base in ((r0 + 0.42, 0.075), (r0 + 2.8, 0.042)):
                    surf_y = y_top + _bulge_lift(nr_off, a_mid, pi, True) * 0.5 * (bias_l + bias_r)
                    pull = pull_base + 0.025 * hn(pi, int(nr_off), 23)
                    _nail_head(part, nr_off, a_mid - da * 0.18, surf_y, pull=pull,
                               tilt_t=(hn(pi, 1, 9) - 0.5) * 0.35, tilt_r=(hn(pi, 2, 9) - 0.5) * 0.25)
                    _nail_head(part, nr_off, a_mid + da * 0.18, surf_y, pull=pull * 0.75,
                               tilt_t=(hn(pi, 3, 9) - 0.5) * 0.35, tilt_r=(hn(pi, 4, 9) - 0.5) * 0.25)
            else:
                _radial_plank(part, "timber", r0, r1, a0, a1, -0.22, y_top, ch=0.014,
                              col=base_col, edge_col=C_DECK_EDGE)
                # Warm recessed mud caulk bead tucked into seam between planks (not shiny sky-blue!)
                if pi < n_planks - 1:
                    a_gap = -HALF_A + (pi + 1) * da
                    _radial_strip(part, "rock", r0 + 0.08, r1 - 0.08, a_gap - 0.0016, a_gap + 0.0016,
                                  -0.18, -0.014, C_CAULK_MUD)
                # Crew-driven iron nail heads seated flush into butt ends
                a_mid = 0.5 * (a0 + a1)
                if ci in (0, 2, 3, 4) and pi % 2 == 0:
                    _nail_head(part, r0 + 0.35, a_mid, y_top, pull=0.0)
                    _nail_head(part, r1 - 0.35, a_mid, y_top, pull=0.0)

        # In _whole, also tuck a recessed warm mud seam bead at r = 14.0
        if ci == 0 and not bulged:
            _radial_strip(part, "rock", 13.94, 14.06, -HALF_A, HALF_A, -0.18, -0.012, C_CAULK_MUD)
        if ci == 0 and bulged:
            # Subtle inner-collar under-glow right under the lifted inner lip near the knock plate
            _radial_strip(part, "lamp", R_INNER + 0.04, R_INNER + 0.28, -HALF_A + 0.025, HALF_A - 0.025,
                          -0.36, -0.21, C_GAP_GLOW)

    # 5. Iron mending straps spanning plank joints (flush +0.024 m in whole; seated cleanly onto bulged lift!)
    if bulged:
        strap_r = 10.6
        strap_a = -0.055
        strap_y = 0.5 * (_bulge_lift(strap_r, strap_a, 1, True) + _bulge_lift(strap_r, strap_a, 2, True)) - 0.025
        _oriented_box(part, "steel", strap_r, strap_a, strap_y - 0.030, strap_y + 0.032, 1.35, 0.24, ch=0.0,
                      tilt_r=0.018, tilt_t=-0.025, col=C_STEEL_LT)
    else:
        _oriented_box(part, "steel", 10.6, -0.055, -0.018, 0.022, 1.35, 0.24, ch=0.0, col=C_STEEL)
    _oriented_box(part, "steel", 22.0, 0.068, -0.018, 0.022, 1.60, 0.24, ch=0.0, col=C_STEEL)
    _oriented_box(part, "steel", 29.8, -0.048, -0.018, 0.022, 1.85, 0.24, ch=0.0, col=C_STEEL_LT)

    # 6. Exact Sleepers & Studs from sinkhole-warden-parts-list.md on the +Z centerline ray (theta = 0):
    #    - 3 sleepers per ray at r = 33, 26, 18: 0.55 x 0.35 x 2.6, centered Y = +0.15 (-0.025 .. +0.325)
    #    - 2 studs per ray at r = 26, 18: 0.35 x 0.42 x 0.35, grounded into sleeper top (-0.03 embedded!)
    #      up to Y = +0.86 so silhouettes match list without floating!
    for rr in (33.0, 26.0, 18.0):
        _oriented_box(part, "timber_beam", rr, 0.0, -0.025, 0.325, 0.55, 2.60, ch=0.028, col=C_SLEEPER)
        # Twin iron collar straps hugging the sleeper cleanly down into deck
        for dr in (-0.88, 0.88):
            _oriented_box(part, "steel", rr + dr, 0.0, -0.025, 0.348, 0.62, 0.18, ch=0.0, col=C_STEEL_LT)
            _nail_head(part, rr + dr, -0.18 / rr, 0.345, pull=0.0, col_head=C_STEEL_LT)
            _nail_head(part, rr + dr, 0.18 / rr, 0.345, pull=0.0, col_head=C_STEEL_LT)

        if rr in (26.0, 18.0):
            # Iron foot shoe embedded into sleeper top (Y = 0.29 .. 0.39)
            _oriented_box(part, "steel", rr, 0.0, 0.29, 0.39, 0.44, 0.44, ch=0.0, col=C_STEEL_DK)
            # Upright stud (timber_post: 0.35 x 0.56 x 0.35 -> H/W = 1.6 < 2.5 so L36 safe!)
            _oriented_box(part, "timber_post", rr, 0.0, 0.34, 0.82, 0.35, 0.35, ch=0.022, col=C_STUD)
            # Iron cap plate tying stud top (Y = 0.80 .. 0.86)
            _oriented_box(part, "steel", rr, 0.0, 0.80, 0.86, 0.40, 0.40, ch=0.0, col=C_STEEL_LT)

    _weather_floor(part)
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
    build_floor(bulged=False)
    build_floor(bulged=True)
