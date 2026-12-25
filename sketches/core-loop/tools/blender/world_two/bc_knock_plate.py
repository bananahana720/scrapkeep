"""World 2 Sinkhole Warden piece #2: bc_knock_plate_whole.glb, _dented.glb, _torn.glb.

Ø17.0 m horizontal iron manhole cover (r = 8.5 m, 0.45 m thick, ground Y = 0.0) that sits in
the middle of the sealed caisson floor. Reads as "HIT ME" from 60 m purely by shape and wear
(bright worn raw steel anvil ring + domed boss against darker oxidized moat, NO lamps!).

Updates from v3 review:
  - Chalk tally marks: razor-thin 4 mm relief (never chunky bars!), uneven widths/lengths,
    broken ends, varied stroke pressure (bright hard-pressed vs faint), plus wide faint
    hand-smear smudge across one group. Eight men counted days here.
  - Torn flap: smoother bent/uneven peeled curve (12 x 16 grid, smooth interior, organic
    buckle ripple, no flat facets). Ribs and lifting eye sit on the TOP outer face; bare
    underside faces the black hole with rusty sheared edges and bent hanging bolts.

Origin: (0, 0, 0) at floor center on ground plane (Y = 0.0).
Budgets: park_large (<= 16,000 tris, <= 3 draws -> 2 draws: steel + rock).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/bc_knock_plate.py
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

R_PLATE = 8.50       # Ø17.0 m
R_RIM_IN = 7.25
R_RING_OUT = 5.45
R_RING_IN = 3.25
R_BOSS = 2.15
H_RIM = 0.42
H_MOAT = 0.24
H_RING = 0.56
H_BOSS = 0.64

C_IRON = (0.36, 0.33, 0.31)
C_IRON_MOAT = (0.21, 0.20, 0.20)
C_IRON_LT = (0.52, 0.48, 0.44)
C_WORN = (0.98, 0.92, 0.79)
C_WORN_SCUFF = (0.84, 0.76, 0.63)
C_RUST = (0.42, 0.27, 0.18)
C_VERDIGRIS = (0.24, 0.31, 0.27)
C_CHALK_HARD = (0.99, 0.97, 0.92)
C_CHALK_SOFT = (0.92, 0.90, 0.84)
C_CHALK_SMEAR = (0.90, 0.88, 0.82)
C_SCORCH = (0.24, 0.21, 0.19)
C_BRUISES = (0.72, 1.57, 2.95, 4.12, 5.43)
C_SHEAR = (0.95, 0.94, 0.92)
C_HOLE_BLACK = (0.004, 0.005, 0.007)


def _setup_slots():
    w2.setup_w2_slots()
    common.SLOTS["steel"] = {"vc": True, "rough": 0.62, "metal": 0.48}
    common.SLOTS["rock"] = {"vc": True, "rough": 0.97, "metal": 0.0}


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


def _profile_y(r, dent=False):
    if r <= R_BOSS - 0.25:
        base = H_BOSS
    elif r <= R_BOSS:
        t = (r - (R_BOSS - 0.25)) / 0.25
        base = H_BOSS + (H_MOAT - H_BOSS) * t
    elif r <= R_RING_IN:
        base = H_MOAT
    elif r <= R_RING_IN + 0.35:
        t = (r - R_RING_IN) / 0.35
        base = H_MOAT + (H_RING - H_MOAT) * t
    elif r <= R_RING_OUT - 0.35:
        base = H_RING
    elif r <= R_RING_OUT:
        t = (r - (R_RING_OUT - 0.35)) / 0.35
        base = H_RING + (H_MOAT - H_RING) * t
    elif r <= R_RIM_IN:
        base = H_MOAT
    elif r <= R_RIM_IN + 0.25:
        t = (r - R_RIM_IN) / 0.25
        base = H_MOAT + (H_RIM - H_MOAT) * t
    elif r <= R_PLATE - 0.30:
        base = H_RIM
    else:
        t = (r - (R_PLATE - 0.30)) / 0.30
        base = H_RIM * (1.0 - 0.52 * t)

    if dent and r < 6.0:
        dn = r / 6.0
        bowl = -0.46 * (max(0.0, 1.0 - dn * dn) ** 1.45)
        lip = 0.08 * math.exp(-((dn - 0.84) / 0.14) ** 2)
        base = max(0.08, base + bowl + lip)
    return base


def _plate_color(r, ang, dent=False, is_top=True):
    if not is_top:
        return C_IRON_MOAT
    if R_RING_IN + 0.22 <= r <= R_RING_OUT - 0.22:
        scuff = 0.82 + 0.18 * math.sin(ang * 5.0 + r * 2.1)
        col = mix3(C_WORN_SCUFF, C_WORN, scuff)
    elif r <= R_BOSS - 0.22:
        col = mix3(C_IRON_LT, C_WORN, 0.72)
    elif r >= R_RIM_IN + 0.20:
        col = C_IRON
    else:
        col = C_IRON_MOAT

    # Where it was struck before: the cream is bruised down to dark iron. Paint only, the plate stays flat.
    if R_RING_IN < r < R_RING_OUT:
        for at in C_BRUISES:
            if abs((ang - at + math.pi) % (2.0 * math.pi) - math.pi) < 0.10:
                col = mix3(col, C_SCORCH, 0.72)

    if dent:
        dn = r / 6.0
        if dn < 0.58:
            s = (1.0 - dn / 0.58) ** 1.3
            col = mix3(col, C_SCORCH, 0.58 * s)
        elif dn < 0.90:
            lip = math.exp(-((dn - 0.74) / 0.14) ** 2)
            col = mix3(col, C_WORN, 0.65 * lip)
    return col


def _oriented_box(part, slot, r, ang, y_bot, y_top, w_tan, d_rad, ch=0.015,
                  tilt_r=0.0, tilt_t=0.0, yaw_add=0.0, col=C_IRON):
    y_mid = 0.5 * (y_bot + y_top)
    h = y_top - y_bot
    rot_m = (Matrix.Rotation(ang + yaw_add, 4, "Z")
             @ Matrix.Rotation(tilt_r, 4, "X")
             @ Matrix.Rotation(tilt_t, 4, "Y"))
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


def _add_lifting_eye(part, r, ang, y_base, tilt_rad=0.0, yaw_twist=0.0, col_pad=C_IRON, col_ring=C_IRON_LT,
                     xf_extra=None):
    sub = Part("_eye")
    sub.box("steel", (0.96, 1.18, 0.22), loc=(0.0, 0.0, 0.05), color=col_pad)
    for sx in (-0.34, 0.34):
        for sy in (-0.42, 0.42):
            sub.cyl("steel", 0.075, 0.075, 0.14, segs=6, loc=(sx, sy, 0.16), color=C_IRON_LT)
    for sx in (-0.22, 0.22):
        sub.box("steel", (0.14, 0.46, 0.46), loc=(sx, 0.0, 0.28), color=col_pad)
    sub.cyl("steel", 0.08, 0.08, 0.72, segs=8, loc=(0.0, 0.0, 0.38), rot=(0.0, math.pi * 0.5, 0.0), color=col_ring)
    ring_segs = 12
    ring_r = 0.44
    tube_r = 0.095
    tube_segs = 6
    ring_xf = Matrix.Translation((0.0, 0.0, 0.38)) @ Matrix.Rotation(tilt_rad, 4, "X") @ Matrix.Translation((0.0, 0.0, 0.34))
    rings = []
    for i in range(ring_segs):
        a = 2.0 * math.pi * i / ring_segs
        ca, sa = math.cos(a), math.sin(a)
        center = Vector((ca * ring_r, 0.0, sa * ring_r))
        rad_dir = Vector((ca, 0.0, sa))
        row = []
        for k in range(tube_segs):
            b = 2.0 * math.pi * k / tube_segs
            pt = center + rad_dir * (math.cos(b) * tube_r) + Vector((0.0, math.sin(b) * tube_r, 0.0))
            row.append(sub.bm.verts.new(ring_xf @ pt))
        rings.append(row)
    rfaces = []
    for i in range(ring_segs):
        ni = (i + 1) % ring_segs
        for k in range(tube_segs):
            nk = (k + 1) % tube_segs
            rfaces.append(sub.bm.faces.new((rings[i][k], rings[ni][k], rings[ni][nk], rings[i][nk])))
    sub.paint(rfaces, "steel", col_ring)

    if xf_extra is None:
        xf = Matrix.Translation(_pt(r, ang, y_base)) @ Matrix.Rotation(ang + yaw_twist, 4, "Z")
    else:
        xf = xf_extra
    vmap = {v: part.bm.verts.new(xf @ v.co) for v in sub.bm.verts}
    col_layer = part.col
    s_idx = part._slot("steel")
    for f in sub.bm.faces:
        nf = part.bm.faces.new([vmap[v] for v in f.verts])
        nf.material_index = s_idx
        c0 = tuple(f.loops[0][sub.col])
        for loop in nf.loops:
            loop[col_layer] = c0
    sub.bm.free()


def _chalk_stroke(part, r_c, ang_c, y_base, w, length, yaw_add, col):
    """Thin 5-6 mm chalk stroke embedded into plate steel (clean depth clearance, never chunky bar)."""
    _oriented_box(part, "rock", r_c, ang_c, y_base - 0.005, y_base + 0.006,
                  w, length, ch=0.0, yaw_add=yaw_add, col=col)


def _add_chalk_tally_group(part, r_center, ang_center, y_base, count=5, smear=False, extra_slash=False, seed=1):
    """Thin uneven hand-chalked tallies (5-6 mm relief, broken ends, varied pressure, streaked hand smear)."""
    step = 0.27
    n_bars = min(count, 4)
    start_x = -0.5 * (n_bars - 1) * step
    if smear:
        # Three faint diagonal palm-wipe streaks (no dark rectangular block!)
        for si in range(3):
            sr = r_center + (si - 1) * 0.14
            _oriented_box(part, "rock", sr, ang_center + (si - 1) * 0.015,
                          y_base - 0.004, y_base + 0.0048,
                          step * (n_bars + 0.55) * (0.82 + 0.10 * si), 0.075,
                          ch=0.0, yaw_add=0.14 + si * 0.03, col=C_CHALK_SMEAR)
    for i in range(n_bars):
        ox = start_x + i * step + (hn(i, seed, 3) - 0.5) * 0.05
        ang = ang_center + ox / r_center
        yaw = (hn(i, seed, 7) - 0.5) * (0.20 if smear else 0.11)
        w = 0.046 + 0.030 * hn(i, seed, 11)
        # Varied chalk pressure: some bright hard-pressed, others faint and worn
        press = hn(i, seed, 17)
        col = mix3(C_CHALK_SOFT, C_CHALK_HARD, 0.35 + 0.65 * press)
        if smear and i in (1, 2):
            col = mix3(col, C_CHALK_SMEAR, 0.45)
        total_l = 0.92 + 0.32 * hn(i, seed, 19)
        r_off = (hn(i, seed, 23) - 0.5) * 0.12
        # Break every other stroke into two slightly misaligned segments like worn chalk skipping over iron
        if hn(i, seed, 29) > 0.45:
            gap = 0.07 + 0.06 * hn(i, seed, 31)
            seg_a = total_l * (0.48 + 0.12 * hn(i, seed, 37))
            seg_b = total_l - seg_a - gap
            _chalk_stroke(part, r_center + r_off - (seg_b + gap) * 0.46, ang, y_base, w, seg_a, yaw, col)
            _chalk_stroke(part, r_center + r_off + (seg_a + gap) * 0.46, ang + 0.002, y_base,
                          w * 0.80, max(0.18, seg_b), yaw + 0.05, mul3(col, 0.88))
        else:
            _chalk_stroke(part, r_center + r_off, ang, y_base, w, total_l, yaw, col)

    if count >= 5:
        slash_col = mix3(C_CHALK_SOFT, C_CHALK_HARD, 0.88)
        _chalk_stroke(part, r_center - 0.02, ang_center - 0.015, y_base + 0.0008,
                      0.055, step * 2.55, 1.15 + (0.14 if smear else 0.0), slash_col)
        _chalk_stroke(part, r_center + 0.12, ang_center + 0.055, y_base + 0.0008,
                      0.042, step * 1.45, 1.21, mul3(slash_col, 0.86))

    if extra_slash:
        # One frantic crooked extra mark pressed hard: "it knocked back one more"
        _chalk_stroke(part, r_center - 0.06, ang_center + (start_x + n_bars * step + 0.34) / r_center,
                      y_base + 0.001, 0.062, 1.24, -0.24, C_CHALK_HARD)


def _add_intact_disc(part, segs=48, dent=False, skip_arc=None):
    radii = [0.0, 0.95, 1.90, R_BOSS, 2.55, R_RING_IN, 3.60, 4.35, 5.10, R_RING_OUT, 6.20, R_RIM_IN, 7.50, 8.20, R_PLATE]
    if skip_arc is None:
        top_rings, bot_rings = [], []
        vt_c = part.bm.verts.new(_pt(0.0, 0.0, _profile_y(0.0, dent)))
        vb_c = part.bm.verts.new(_pt(0.0, 0.0, 0.0))
        for r in radii[1:]:
            rt, rb = [], []
            yt = _profile_y(r, dent)
            for s in range(segs):
                ang = 2.0 * math.pi * s / segs
                rt.append(part.bm.verts.new(_pt(r, ang, yt)))
                rb.append(part.bm.verts.new(_pt(r, ang, 0.0)))
            top_rings.append(rt)
            bot_rings.append(rb)
        for s in range(segs):
            ns = (s + 1) % segs
            ang_m = 2.0 * math.pi * (s + 0.5) / segs
            ft = part.bm.faces.new((vt_c, top_rings[0][ns], top_rings[0][s]))
            fb = part.bm.faces.new((vb_c, bot_rings[0][s], bot_rings[0][ns]))
            ft.smooth = True
            part.paint([ft], "steel", _plate_color(0.45, ang_m, dent, True))
            part.paint([fb], "steel", _plate_color(0.45, ang_m, dent, False))
        for ri in range(len(top_rings) - 1):
            rm = 0.5 * (radii[ri + 1] + radii[ri + 2])
            for s in range(segs):
                ns = (s + 1) % segs
                ang_m = 2.0 * math.pi * (s + 0.5) / segs
                ft = part.bm.faces.new((top_rings[ri][s], top_rings[ri][ns], top_rings[ri + 1][ns], top_rings[ri + 1][s]))
                fb = part.bm.faces.new((bot_rings[ri][ns], bot_rings[ri][s], bot_rings[ri + 1][s], bot_rings[ri + 1][ns]))
                ft.smooth = True
                part.paint([ft], "steel", _plate_color(rm, ang_m, dent, True))
                part.paint([fb], "steel", _plate_color(rm, ang_m, dent, False))
        for s in range(segs):
            ns = (s + 1) % segs
            fo = part.bm.faces.new((bot_rings[-1][s], top_rings[-1][s], top_rings[-1][ns], bot_rings[-1][ns]))
            part.paint([fo], "steel", C_IRON_LT if s % 2 == 0 else C_IRON)
        return

    a_skip0, a_skip1 = skip_arc
    span = (a_skip0 + 2.0 * math.pi) - a_skip1
    t_segs = 32
    sub_radii = [0.90, 1.90, R_BOSS, 2.55, R_RING_IN, 3.60, 4.35, 5.10, R_RING_OUT, 6.20, R_RIM_IN, 7.50, 8.20, R_PLATE]
    top_grid, bot_grid = [], []
    for ri, r in enumerate(sub_radii):
        rt, rb = [], []
        yt = _profile_y(r, False)
        for s in range(t_segs + 1):
            ang = a_skip1 + span * (s / float(t_segs))
            r_use, ang_use = r, ang
            if s == 0:
                ang_use += (hn(ri, 1, 7) - 0.5) * 0.14
            elif s == t_segs:
                ang_use += (hn(ri, 2, 13) - 0.5) * 0.14
            if ri == 0:
                r_use = max(0.55, r + (hn(s, 3, 29) - 0.5) * 0.55)
            rt.append(part.bm.verts.new(_pt(r_use, ang_use, yt)))
            rb.append(part.bm.verts.new(_pt(r_use, ang_use, 0.0)))
        top_grid.append(rt)
        bot_grid.append(rb)
    for ri in range(len(sub_radii) - 1):
        rm = 0.5 * (sub_radii[ri] + sub_radii[ri + 1])
        for s in range(t_segs):
            ang_m = a_skip1 + span * (s + 0.5) / float(t_segs)
            ft = part.bm.faces.new((top_grid[ri][s], top_grid[ri][s + 1], top_grid[ri + 1][s + 1], top_grid[ri + 1][s]))
            fb = part.bm.faces.new((bot_grid[ri][s + 1], bot_grid[ri][s], bot_grid[ri + 1][s], bot_grid[ri + 1][s + 1]))
            ft.smooth = True
            near_tear = (s == 0 or s == t_segs - 1 or ri == 0)
            col_t = mix3(_plate_color(rm, ang_m, False, True), C_SHEAR, 0.55 if near_tear else 0.0)
            part.paint([ft], "steel", col_t)
            part.paint([fb], "steel", C_IRON_MOAT)
    for s in range(t_segs):
        fo = part.bm.faces.new((bot_grid[-1][s], top_grid[-1][s], top_grid[-1][s + 1], bot_grid[-1][s + 1]))
        fi = part.bm.faces.new((top_grid[0][s], bot_grid[0][s], bot_grid[0][s + 1], top_grid[0][s + 1]))
        part.paint([fo], "steel", C_IRON_LT if s % 2 == 0 else C_IRON)
        part.paint([fi], "steel", C_SHEAR)
    for ri in range(len(sub_radii) - 1):
        f0 = part.bm.faces.new((bot_grid[ri][0], top_grid[ri][0], top_grid[ri + 1][0], bot_grid[ri + 1][0]))
        f1 = part.bm.faces.new((top_grid[ri][-1], bot_grid[ri][-1], bot_grid[ri + 1][-1], top_grid[ri + 1][-1]))
        part.paint([f0, f1], "steel", C_SHEAR)


def _add_curled_flap(part, a_start, a_end, hinge_r=1.35):
    """Smoothly bent, unevenly buckled peeled-up lid: ribs & lifting eye on TOP, bare plate
    with rusty edges and hanging sheared bolts on the UNDERSIDE facing the black hole."""
    r_steps = 12
    a_steps = 16
    a_mid = 0.5 * (a_start + a_end)
    thick = 0.34
    top_g, bot_g = [], []
    hinge_origin = Vector((math.sin(a_mid) * hinge_r, 0.28, math.cos(a_mid) * hinge_r))
    axis_g = Vector((math.cos(a_mid), 0.0, -math.sin(a_mid))).normalized()

    def map_curl(r, ang, y_local):
        p_flat = Vector((math.sin(ang) * r, y_local, math.cos(ang) * r))
        t = max(0.0, (r - hinge_r) / (R_PLATE - hinge_r))
        u = (ang - a_mid) / max(0.1, (a_end - a_start) * 0.5)
        # Asymmetric S-bend & organic corner buckle so silhouette has zero flat facets!
        curl_ang = -(math.radians(22.0) + math.radians(48.0) * (t ** 1.38) + math.radians(10.0) * t * u)
        buckle = (0.28 * math.sin(u * 2.1 + t * 2.6) + 0.16 * math.cos(u * 3.4 - t * 1.8)) * t
        rel = p_flat - hinge_origin
        m = Matrix.Rotation(curl_ang, 3, axis_g) @ Matrix.Rotation(0.11 * t, 3, Vector((0, 1, 0)))
        out_g = hinge_origin + m @ rel
        out_g.y += 0.28 + 0.45 * t + buckle
        return Vector(g(out_g.x, out_g.y, out_g.z))

    def _flap_frame(r, ang, face="top"):
        y0 = _profile_y(r, False) if face == "top" else _profile_y(r, False) - thick
        p0 = map_curl(r, ang, y0)
        pr = map_curl(r + 0.35, ang, y0)
        pt = map_curl(r, ang + 0.05, y0)
        vr = (pr - p0).normalized()
        vt = (pt - p0).normalized()
        vn = vr.cross(vt).normalized()
        # Cross(vr, vt) gives normal on ONE side; verify against radial center so top = AWAY from hole!
        # Since flap tilts toward hinge (+Y/outward from hole), top normal has Blender +Z > 0.
        if face == "top" and vn.z < 0.0:
            vn = -vn
        elif face == "bot" and vn.z > 0.0:
            vn = -vn
        vt = vn.cross(vr).normalized()
        return p0, Matrix(((vt.x, vr.x, vn.x, 0.0),
                           (vt.y, vr.y, vn.y, 0.0),
                           (vt.z, vr.z, vn.z, 0.0),
                           (0.0, 0.0, 0.0, 1.0)))

    for ri in range(r_steps + 1):
        r = hinge_r + (R_PLATE - hinge_r) * (ri / float(r_steps))
        rt, rb = [], []
        for ai in range(a_steps + 1):
            ang = a_start + (a_end - a_start) * (ai / float(a_steps))
            ang_j = ang + ((hn(ri, ai, 31) - 0.5) * 0.10 if ai in (0, a_steps) else 0.0)
            r_j = r + ((hn(ai, 5, 19) - 0.5) * 0.44 if ri == 0 else 0.0)
            yt = _profile_y(r, False)
            rt.append(part.bm.verts.new(map_curl(r_j, ang_j, yt)))
            rb.append(part.bm.verts.new(map_curl(r_j, ang_j, yt - thick)))
        top_g.append(rt)
        bot_g.append(rb)

    for ri in range(r_steps):
        rm = hinge_r + (R_PLATE - hinge_r) * (ri + 0.5) / float(r_steps)
        for ai in range(a_steps):
            am = a_start + (a_end - a_start) * (ai + 0.5) / float(a_steps)
            ft = part.bm.faces.new((top_g[ri][ai], top_g[ri][ai + 1], top_g[ri + 1][ai + 1], top_g[ri + 1][ai]))
            fb = part.bm.faces.new((bot_g[ri][ai + 1], bot_g[ri][ai], bot_g[ri + 1][ai], bot_g[ri + 1][ai + 1]))
            ft.smooth = True
            fb.smooth = True
            near_edge = (ri == 0 or ai == 0 or ai == a_steps - 1)
            col_t = _plate_color(rm, am, False, True)
            if near_edge:
                col_t = mix3(col_t, C_SHEAR, 0.65)
            # Bare underside: weathered iron with heavy rust along torn edges!
            col_b = mix3(C_IRON, C_RUST, 0.68 if near_edge else 0.28 + 0.18 * hn(ri, ai, 9))
            part.paint([ft], "steel", col_t)
            part.paint([fb], "steel", col_b)

    for ai in range(a_steps):
        f0 = part.bm.faces.new((top_g[0][ai], bot_g[0][ai], bot_g[0][ai + 1], top_g[0][ai + 1]))
        f1 = part.bm.faces.new((bot_g[-1][ai], top_g[-1][ai], top_g[-1][ai + 1], bot_g[-1][ai + 1]))
        part.paint([f0], "steel", C_SHEAR)
        part.paint([f1], "steel", C_IRON_LT)
    for ri in range(r_steps):
        f0 = part.bm.faces.new((bot_g[ri][0], top_g[ri][0], top_g[ri + 1][0], bot_g[ri + 1][0]))
        f1 = part.bm.faces.new((top_g[ri][-1], bot_g[ri][-1], bot_g[ri + 1][-1], top_g[ri + 1][-1]))
        part.paint([f0, f1], "steel", mix3(C_RUST, C_SHEAR, 0.60))

    # TOP side ONLY: ribs, locking teeth, and lifting eye
    for i in range(16):
        ang = (i + 0.5) * (math.pi / 8.0)
        if a_start + 0.08 <= ang <= a_end - 0.08:
            p0, rm_xf = _flap_frame(6.25, ang, face="top")
            sub = bmesh.new()
            bmesh.ops.create_cube(sub, size=1.0, matrix=Matrix.Diagonal((0.36, 2.25, 0.24, 1.0)))
            xf = Matrix.Translation(p0) @ rm_xf
            vmap = {v: part.bm.verts.new(xf @ v.co) for v in sub.verts}
            part.paint([part.bm.faces.new([vmap[v] for v in f.verts]) for f in sub.faces],
                       "steel", C_RUST if i % 3 == 0 else C_IRON_LT)
            sub.free()
    for i in range(16):
        ang_t = i * (math.pi / 8.0)
        if a_start + 0.06 <= ang_t <= a_end - 0.06:
            p_t, rm_xf = _flap_frame(8.18, ang_t, face="top")
            sub = bmesh.new()
            bmesh.ops.create_cube(sub, size=1.0, matrix=Matrix.Diagonal((1.76, 1.32, 0.26, 1.0)))
            xf = Matrix.Translation(p_t) @ rm_xf
            vmap = {v: part.bm.verts.new(xf @ v.co) for v in sub.verts}
            part.paint([part.bm.faces.new([vmap[v] for v in f.verts]) for f in sub.faces], "steel", C_IRON_LT)
            sub.free()

    a_eye = a_mid + 0.20
    p_eye, rm_eye = _flap_frame(6.28, a_eye, face="top")
    _add_lifting_eye(part, 6.28, a_eye, 0.0, tilt_rad=-0.85, xf_extra=Matrix.Translation(p_eye) @ rm_eye)

    # UNDERSIDE ONLY: a few hanging bent/sheared bolts protruding downward from bare plate!
    hanging_bolts = (
        (3.8, -0.35), (4.6, 0.42), (5.5, -0.18), (6.2, 0.65),
        (6.9, -0.52), (7.4, 0.14), (7.8, 0.85), (5.1, 0.88),
    )
    for k, (rb, rel_a) in enumerate(hanging_bolts):
        ang_b = a_mid + rel_a
        if not (a_start + 0.10 <= ang_b <= a_end - 0.10):
            continue
        pb, rm_b = _flap_frame(rb, ang_b, face="bot")
        # Direction pointing downward out of the underside toward the hole + slight bend
        n_down = Vector((rm_b[0][2], rm_b[1][2], rm_b[2][2])).normalized()
        bend = Vector(((hn(k, 1, 7) - 0.5) * 0.35, (hn(k, 2, 13) - 0.5) * 0.35, -0.45)).normalized()
        bolt_len = 0.28 + 0.26 * hn(k, 3, 19)
        p_start = pb - n_down * 0.08  # embedded solidly inside the plate
        p_end = pb + (n_down * 0.65 + bend * 0.35).normalized() * bolt_len
        part.rod("steel", p_start, p_end, 0.048, segs=6, color=C_SHEAR if k % 2 == 0 else C_RUST)


def _add_black_hole_liner(part, a_start, a_end):
    segs = 14
    r_out = 8.15
    r_in = 0.65
    y_bot = -1.85
    bot_o, bot_i, slab_top, slab_in = [], [], [], []
    for s in range(segs + 1):
        ang = a_start + (a_end - a_start) * s / float(segs)
        bot_o.append(part.bm.verts.new(_pt(r_out, ang, y_bot)))
        bot_i.append(part.bm.verts.new(_pt(r_in, ang, y_bot)))
        slab_top.append(part.bm.verts.new(_pt(r_out, ang, -0.05)))
        slab_in.append(part.bm.verts.new(_pt(r_in, ang, -0.05)))
    for s in range(segs):
        f_top = part.bm.faces.new((slab_in[s], slab_in[s + 1], slab_top[s + 1], slab_top[s]))
        f_bot = part.bm.faces.new((bot_i[s + 1], bot_i[s], bot_o[s], bot_o[s + 1]))
        f_o = part.bm.faces.new((bot_o[s], slab_top[s], slab_top[s + 1], bot_o[s + 1]))
        f_i = part.bm.faces.new((slab_in[s], bot_i[s], bot_i[s + 1], slab_in[s + 1]))
        part.paint([f_top, f_bot, f_o, f_i], "rock", C_HOLE_BLACK)
    f_l = part.bm.faces.new((bot_i[0], slab_in[0], slab_top[0], bot_o[0]))
    f_r = part.bm.faces.new((slab_in[-1], bot_i[-1], bot_o[-1], slab_top[-1]))
    part.paint([f_l, f_r], "rock", C_HOLE_BLACK)


def _weather_plate(part, keep_black=False):
    part.bm.faces.ensure_lookup_table()
    col_layer = part.col
    for f in part.bm.faces:
        slot = part.slots[f.material_index]
        lin = f.loops[0][col_layer]
        srgb = tuple(max(0.0, min(1.0, lin[i] ** (1.0 / 2.2))) for i in range(3))
        if keep_black and max(srgb) < 0.15:
            continue
        cb = f.calc_center_median()
        gx, gy, gz = cb.x, cb.z, -cb.y
        if slot == "steel":
            n = hn(round(gx * 1.4), round(gy * 3.0), round(gz * 1.4))
            lum = (srgb[0] + srgb[1] + srgb[2]) / 3.0
            if lum < 0.82:
                if n > 0.72:
                    srgb = mix3(srgb, C_RUST, (n - 0.72) * 0.90)
                elif n < 0.14:
                    srgb = mix3(srgb, C_VERDIGRIS, (0.14 - n) * 1.8)
            if f.normal.z > 0.55:
                srgb = mix3(srgb, (0.98, 0.96, 0.92), 0.08)
            srgb = tuple(max(0.16, min(1.0, c)) for c in srgb)
        elif slot == "rock":
            # Keep chalk bright against rock slot's cool basalt_stone texture multiplier
            srgb = tuple(max(0.86, min(1.0, c)) for c in srgb)
        out = common.rgba(srgb)
        for loop in f.loops:
            loop[col_layer] = out


def build_plate(variant="whole"):
    _setup_slots()
    dent = variant == "dented"
    torn = variant == "torn"
    name = f"bc_knock_plate_{variant}"
    root_names = {"whole": "BCKnockPlateWhole", "dented": "BCKnockPlateDented", "torn": "BCKnockPlateTorn"}
    root = common.empty(root_names[variant])
    part = Part("KnockPlate")

    skip_arc = (math.radians(-42.0), math.radians(78.0)) if torn else None
    _add_intact_disc(part, segs=48, dent=dent, skip_arc=skip_arc)

    if torn:
        _add_curled_flap(part, skip_arc[0], skip_arc[1], hinge_r=1.35)
        _add_black_hole_liner(part, skip_arc[0] + 0.02, skip_arc[1] - 0.02)

    def in_tear(ang):
        if not torn:
            return False
        a = ((ang + math.pi) % (2.0 * math.pi)) - math.pi
        return skip_arc[0] - 0.08 <= a <= skip_arc[1] + 0.08

    for i in range(16):
        ang = i * (math.pi / 8.0)
        if in_tear(ang):
            continue
        col_t = C_IRON_LT if i % 2 == 0 else C_IRON
        _oriented_box(part, "steel", 8.22, ang, -0.02, 0.34, 1.80, 1.38, ch=0.032, col=col_t)
        for dt in (-0.54, 0.54):
            _oriented_box(part, "steel", 8.10, ang + dt / 8.10, 0.30, 0.42, 0.20, 0.20, ch=0.020, col=C_IRON_LT)

    for i in range(16):
        ang = (i + 0.5) * (math.pi / 8.0)
        if in_tear(ang):
            continue
        col_r = C_RUST if i % 3 == 0 else C_IRON_LT
        h_rib = 0.40 if not dent else (0.38 if i % 2 == 0 else 0.33)
        tilt_r = -0.04 if (dent and i % 3 == 1) else 0.0
        _oriented_box(part, "steel", 6.32, ang, 0.20, h_rib, 0.34, 2.25, ch=0.028, tilt_r=tilt_r, col=col_r)
        if i % 2 == 0:
            y_in = 0.42 if not dent else 0.24
            _oriented_box(part, "steel", 2.72, ang, 0.06, y_in, 0.28, 1.50, ch=0.024,
                          tilt_r=-0.12 if dent else 0.0, col=C_IRON_LT if not dent else C_SCORCH)

    for i in range(32):
        ang = (i + 0.5) * (math.pi / 16.0)
        if in_tear(ang):
            continue
        if dent and i in (3, 14, 25):
            continue
        _oriented_box(part, "steel", 7.82, ang, 0.34, 0.49, 0.18, 0.18, ch=0.020, col=C_IRON_LT)

    for k in range(4):
        ang = math.radians(45.0 + k * 90.0)
        if in_tear(ang):
            continue
        tilt = 0.55 if k % 2 == 0 else -0.45
        twist = 0.38 if (dent and k == 2) else 0.0
        if dent and k == 2:
            tilt = 1.05
        _add_lifting_eye(part, 6.28, ang, 0.24, tilt_rad=tilt, yaw_twist=twist)

    # Eight men counted days in chalk (thin 4 mm relief, broken uneven strokes, hand smear!)
    if torn:
        _add_chalk_tally_group(part, 6.32, math.radians(-67.5), 0.24, count=5, smear=False, seed=11)
        _add_chalk_tally_group(part, 6.32, math.radians(-90.0), 0.24, count=5, smear=True, extra_slash=True, seed=23)
        _add_chalk_tally_group(part, 6.32, math.radians(180.0), 0.24, count=4, smear=False, seed=31)
    else:
        _add_chalk_tally_group(part, 6.32, math.radians(0.0), 0.24, count=5, smear=True, seed=11)
        _add_chalk_tally_group(part, 6.32, math.radians(-22.5), 0.24, count=5, smear=dent, extra_slash=dent, seed=23)
        _add_chalk_tally_group(part, 6.32, math.radians(22.5), 0.24, count=4, smear=dent, seed=37)
        _add_chalk_tally_group(part, 6.32, math.radians(180.0), 0.24, count=5, smear=False, seed=47)
        _add_chalk_tally_group(part, 6.32, math.radians(157.5), 0.24, count=3, smear=False, seed=59)

    _weather_plate(part, keep_black=torn)
    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    _ensure_positive_volume(part.bm)
    part.to_object(origin=g(0.0, 0.0, 0.0), parent=root)

    bpy_tris = common.tri_total(root)
    draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
    print(f"BC_KNOCK_PLATE {name}: {bpy_tris} tris / {draws} draws (cap 16000 T / 3 D)")
    if bpy_tris > 16000 or draws > 3:
        raise SystemExit(f"{name} exceeded budget: {bpy_tris} T, {draws} D")

    dst = os.path.join(common.MODELS, "world_two", name + ".glb")
    common.export(root, dst, recalc_closed=False)


if __name__ == "__main__":
    build_plate("whole")
    build_plate("dented")
    build_plate("torn")
