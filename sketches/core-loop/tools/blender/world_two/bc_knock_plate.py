"""World 2 Sinkhole Warden piece #2: bc_knock_plate_whole.glb, _dented.glb, _torn.glb.

Ø17.0 m horizontal iron manhole cover (r = 8.5 m, 0.45 m thick, ground Y = 0.0) that sits in
the middle of the sealed caisson floor. Reads as "HIT ME" from 60 m purely by shape and wear
(bright worn raw steel anvil ring + domed boss against darker oxidized moat, NO lamps!).

Matches sinkhole-warden-parts-list.md:
  - KnockPlate: horizontal disc Ø17 x 0.45 thick, centered Y +0.22 (spans Y = 0.0 .. +0.445)
  - 16 locking teeth at +Z every 22.5 deg (1.8 tangent x 0.18..0.24 tall, bridging r = 7.7..8.85)
  - 4 heavy forged lifting eyes at 45, 135, 225, 315 deg
  - Chalk tally marks of the crew that counted knocks (matte `rock` slot, embedded 0.02 m)

Three variants (same origin (0, 0, 0) at floor center on Y = 0.0):
  - bc_knock_plate_whole.glb  : flat bolted cover, gleaming worn hit ring, 14+ chalk knock tallies
  - bc_knock_plate_dented.glb : center crater hammered ~0.46 m down, buckled ribs, popped bolts,
                                twisted lifting eye, smeared chalk + one extra frantic slash
  - bc_knock_plate_torn.glb   : ~120 deg (one-third) peeled & curled upward to Y ~ 4.1 m,
                                sheared silver edges, dangling lifting eye, deep black hole below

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
R_RING_OUT = 5.45    # outer edge of gleaming raised hit ring
R_RING_IN = 3.25     # inner edge of raised hit ring
R_BOSS = 2.15        # central anvil boss
H_RIM = 0.42
H_MOAT = 0.24
H_RING = 0.56
H_BOSS = 0.64

# Lifted one step lighter than _camp_w2_common so dark Sinkhole shaft shadows keep readable hue.
C_IRON = (0.62, 0.61, 0.60)
C_IRON_MOAT = (0.48, 0.48, 0.50)
C_IRON_LT = (0.82, 0.80, 0.77)
C_WORN = (0.96, 0.94, 0.90)       # bright raw scuffed metal where balls hit it
C_WORN_SCUFF = (0.90, 0.87, 0.82)
C_RUST = (0.68, 0.40, 0.26)
C_VERDIGRIS = (0.48, 0.68, 0.59)
C_CHALK = (0.96, 0.94, 0.87)      # matte chalk tally marks on rock slot
C_SCORCH = (0.36, 0.34, 0.33)
C_SHEAR = (0.95, 0.94, 0.92)      # bright torn steel edge
C_HOLE_BLACK = (0.004, 0.005, 0.007)  # explicit black hole inside torn cover


def _setup_slots():
    w2.setup_w2_slots()
    common.SLOTS["steel"] = {"vc": True, "rough": 0.62, "metal": 0.48}
    common.SLOTS["rock"] = {"vc": True, "rough": 0.96, "metal": 0.0}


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
    """Height profile of the manhole cover top surface."""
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
        # Dramatic concave hammered bowl pushed down in center (bottom stays >= 0.02!)
        dn = r / 6.0
        bowl = -0.46 * (max(0.0, 1.0 - dn * dn) ** 1.45)
        lip = 0.08 * math.exp(-((dn - 0.84) / 0.14) ** 2)
        base = max(0.08, base + bowl + lip)
    return base


def _plate_color(r, ang, dent=False, is_top=True):
    """Shape-driven wear painting: gleaming worn hit ring & boss so cover screams 'HIT ME' at 60 m."""
    if not is_top:
        return C_IRON_MOAT
    # Hit ring crown = bright scuffed bare metal
    if R_RING_IN + 0.22 <= r <= R_RING_OUT - 0.22:
        scuff = 0.82 + 0.18 * math.sin(ang * 5.0 + r * 2.1)
        col = mix3(C_WORN_SCUFF, C_WORN, scuff)
    elif r <= R_BOSS - 0.22:
        col = mix3(C_IRON_LT, C_WORN, 0.72)
    elif r >= R_RIM_IN + 0.20:
        col = C_IRON
    else:
        # Recessed moat reads clearly darker than hit ring, still lifted above black
        col = C_IRON_MOAT

    if dent:
        dn = r / 6.0
        if dn < 0.58:
            # Scorched impact bruise right in center of dent
            s = (1.0 - dn / 0.58) ** 1.3
            col = mix3(col, C_SCORCH, 0.58 * s)
        elif dn < 0.90:
            # Bright stretched steel lip around dent rim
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
    """Forged bolted pad-eye bracket + heavy upright/tilted octagonal D-ring shackle."""
    bm_tmp = bmesh.new()
    sub = Part("_eye")
    # Pad plate anchored deeply into plate deck
    sub.box("steel", (0.96, 1.18, 0.22), loc=(0.0, 0.0, 0.05), color=col_pad)
    # 4 hex bolts at pad corners
    for sx in (-0.34, 0.34):
        for sy in (-0.42, 0.42):
            sub.cyl("steel", 0.075, 0.075, 0.14, segs=6, loc=(sx, sy, 0.16), color=C_IRON_LT)
    # Twin upright forged cheek lugs holding pivot pin
    for sx in (-0.22, 0.22):
        sub.box("steel", (0.14, 0.46, 0.46), loc=(sx, 0.0, 0.28), color=col_pad)
    sub.cyl("steel", 0.08, 0.08, 0.72, segs=8, loc=(0.0, 0.0, 0.38), rot=(0.0, math.pi * 0.5, 0.0), color=col_ring)
    # Heavy forged iron lifting ring (12-segment closed torus tilted realistically)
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

    # Transform sub into target part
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
    bm_tmp.free()


def _add_chalk_tally_group(part, r_center, ang_center, y_base, count=5, smear=False, extra_slash=False):
    """Chunky matte 3D chalk strokes (rock slot) seated strictly inside open bays between ribs."""
    stroke_w = 0.135
    stroke_l = 1.18
    step = 0.29
    base_h = 0.048
    n_bars = min(count, 4)
    start_x = -0.5 * (n_bars - 1) * step
    for i in range(n_bars):
        ox = start_x + i * step
        jitter = (hn(i, round(ang_center * 10), 17) - 0.5) * (0.14 if smear else 0.03)
        ang = ang_center + ox / r_center
        len_i = stroke_l * (0.76 if smear and i == 1 else 1.0)
        _oriented_box(part, "rock", r_center + jitter * 0.4, ang,
                      y_base - 0.030, y_base + base_h,
                      stroke_w, len_i, ch=0.010,
                      yaw_add=jitter * 0.65, col=C_CHALK)
    if count >= 5:
        _oriented_box(part, "rock", r_center, ang_center,
                      y_base - 0.025, y_base + base_h + 0.012,
                      stroke_w * 1.10, step * 4.5, ch=0.010,
                      yaw_add=1.18 + (0.16 if smear else 0.0), col=C_CHALK)
    if extra_slash:
        # One frantic crooked extra mark: "it knocked back one more"
        _oriented_box(part, "rock", r_center - 0.08, ang_center + (start_x + n_bars * step + 0.36) / r_center,
                      y_base - 0.026, y_base + base_h + 0.016,
                      stroke_w * 1.18, stroke_l * 1.18, ch=0.010,
                      yaw_add=-0.22, col=C_CHALK)


def _add_intact_disc(part, segs=48, dent=False, skip_arc=None):
    """Build closed manifold concentric profile disc; if skip_arc=(a_start, a_end), leaves jagged tear opening."""
    radii = [0.0, 0.95, 1.90, R_BOSS, 2.55, R_RING_IN, 3.60, 4.35, 5.10, R_RING_OUT, 6.20, R_RIM_IN, 7.50, 8.20, R_PLATE]
    nr = len(radii) - 1

    # When intact (skip_arc is None), build full 360 closed ring grid.
    if skip_arc is None:
        top_rings = []
        bot_rings = []
        # Center vertex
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
        # Center fan
        for s in range(segs):
            ns = (s + 1) % segs
            ang_m = 2.0 * math.pi * (s + 0.5) / segs
            ft = part.bm.faces.new((vt_c, top_rings[0][ns], top_rings[0][s]))
            fb = part.bm.faces.new((vb_c, bot_rings[0][s], bot_rings[0][ns]))
            ft.smooth = True
            part.paint([ft], "steel", _plate_color(0.45, ang_m, dent, True))
            part.paint([fb], "steel", _plate_color(0.45, ang_m, dent, False))
        # Concentric bands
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
        # Outer vertical rim wall
        for s in range(segs):
            ns = (s + 1) % segs
            fo = part.bm.faces.new((bot_rings[-1][s], top_rings[-1][s], top_rings[-1][ns], bot_rings[-1][ns]))
            part.paint([fo], "steel", C_IRON_LT if s % 2 == 0 else C_IRON)
        return

    # Torn variant: build the remaining ~240 deg closed manifold solid sector with jagged shear walls
    a_skip0, a_skip1 = skip_arc
    # Arc runs from a_skip1 around to a_skip0 + 2*pi
    span = (a_skip0 + 2.0 * math.pi) - a_skip1
    t_segs = 32
    r_inner_hole = 0.90  # jagged bite right across the center boss!
    sub_radii = [r_inner_hole, 1.90, R_BOSS, 2.55, R_RING_IN, 3.60, 4.35, 5.10, R_RING_OUT, 6.20, R_RIM_IN, 7.50, 8.20, R_PLATE]
    top_grid, bot_grid = [], []
    for ri, r in enumerate(sub_radii):
        rt, rb = [], []
        yt = _profile_y(r, False)
        for s in range(t_segs + 1):
            frac = s / float(t_segs)
            ang = a_skip1 + span * frac
            # Jagged fracture jitter right at the two cut ends (s == 0, s == t_segs) and inner rim (ri == 0)
            r_use = r
            ang_use = ang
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
    # Outer vertical wall
    for s in range(t_segs):
        fo = part.bm.faces.new((bot_grid[-1][s], top_grid[-1][s], top_grid[-1][s + 1], bot_grid[-1][s + 1]))
        part.paint([fo], "steel", C_IRON_LT if s % 2 == 0 else C_IRON)
    # Inner jagged bright-sheared wall
    for s in range(t_segs):
        fi = part.bm.faces.new((top_grid[0][s], bot_grid[0][s], bot_grid[0][s + 1], top_grid[0][s + 1]))
        part.paint([fi], "steel", C_SHEAR)
    # Two radial torn edge caps (bright sheared steel!)
    for ri in range(len(sub_radii) - 1):
        f0 = part.bm.faces.new((bot_grid[ri][0], top_grid[ri][0], top_grid[ri + 1][0], bot_grid[ri + 1][0]))
        f1 = part.bm.faces.new((top_grid[ri][-1], bot_grid[ri][-1], bot_grid[ri + 1][-1], top_grid[ri + 1][-1]))
        part.paint([f0, f1], "steel", C_SHEAR)


def _add_curled_flap(part, a_start, a_end, hinge_r=1.35):
    """Peeled-up one-third iron flap bent upward like a torn manhole lid (flat-to-curled ~68 deg, NOT a dome!)."""
    r_steps = 8
    a_steps = 12
    a_mid = 0.5 * (a_start + a_end)
    thick = 0.36
    top_g, bot_g = [], []
    hinge_origin = Vector((math.sin(a_mid) * hinge_r, 0.28, math.cos(a_mid) * hinge_r))
    axis_g = Vector((math.cos(a_mid), 0.0, -math.sin(a_mid))).normalized()

    def map_curl(r, ang, y_local):
        p_flat = Vector((math.sin(ang) * r, y_local, math.cos(ang) * r))
        # Peel upward cleanly like stiff torn boiler plate (bent 62 deg at tip, never rolling into a ball!)
        t = max(0.0, (r - hinge_r) / (R_PLATE - hinge_r))
        curl_ang = -(math.radians(24.0) + math.radians(44.0) * (t ** 1.45))
        rel = p_flat - hinge_origin
        m = Matrix.Rotation(curl_ang, 3, axis_g) @ Matrix.Rotation(0.08 * t, 3, Vector((0, 1, 0)))
        out_g = hinge_origin + m @ rel
        out_g.y += 0.28 + 0.45 * t
        return Vector(g(out_g.x, out_g.y, out_g.z))

    def _flap_frame(r, ang):
        y0 = _profile_y(r, False)
        p0 = map_curl(r, ang, y0)
        pr = map_curl(r + 0.35, ang, y0)
        pt = map_curl(r, ang + 0.05, y0)
        vr = (pr - p0).normalized()
        vt = (pt - p0).normalized()
        vn = vr.cross(vt).normalized()
        # Ensure normal points upward/outward on top face of flap
        if vn.z < 0.0:
            vn = -vn
        vt = vn.cross(vr).normalized()
        return p0, Matrix(((vt.x, vr.x, vn.x, 0.0),
                           (vt.y, vr.y, vn.y, 0.0),
                           (vt.z, vr.z, vn.z, 0.0),
                           (0.0, 0.0, 0.0, 1.0)))

    for ri in range(r_steps + 1):
        rf = ri / float(r_steps)
        r = hinge_r + (R_PLATE - hinge_r) * rf
        rt, rb = [], []
        for ai in range(a_steps + 1):
            af = ai / float(a_steps)
            ang = a_start + (a_end - a_start) * af
            ang_j = ang
            r_j = r
            if ai in (0, a_steps):
                ang_j += (hn(ri, ai, 31) - 0.5) * 0.11
            if ri == 0:
                r_j += (hn(ai, 5, 19) - 0.5) * 0.46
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
            ft.smooth = False
            col_t = _plate_color(rm, am, False, True)
            if ri == 0 or ai in (0, a_steps - 1):
                col_t = mix3(col_t, C_SHEAR, 0.72)
            part.paint([ft], "steel", col_t)
            part.paint([fb], "steel", mix3(C_IRON, C_RUST, 0.32))
    # Close all 4 flap edges (bright sheared steel along tear edges!)
    for ai in range(a_steps):
        f0 = part.bm.faces.new((top_g[0][ai], bot_g[0][ai], bot_g[0][ai + 1], top_g[0][ai + 1]))
        f1 = part.bm.faces.new((bot_g[-1][ai], top_g[-1][ai], top_g[-1][ai + 1], bot_g[-1][ai + 1]))
        part.paint([f0], "steel", C_SHEAR)
        part.paint([f1], "steel", C_IRON_LT)
    for ri in range(r_steps):
        f0 = part.bm.faces.new((bot_g[ri][0], top_g[ri][0], top_g[ri + 1][0], bot_g[ri + 1][0]))
        f1 = part.bm.faces.new((top_g[ri][-1], bot_g[ri][-1], bot_g[ri + 1][-1], top_g[ri + 1][-1]))
        part.paint([f0, f1], "steel", C_SHEAR)

    # Carry radial ribs + locking teeth onto the peeled-up flap so it reads unmistakably as the torn lid!
    for i in range(16):
        ang = (i + 0.5) * (math.pi / 8.0)
        if a_start + 0.08 <= ang <= a_end - 0.08:
            p0, rm_xf = _flap_frame(6.25, ang)
            sub = bmesh.new()
            bmesh.ops.create_cube(sub, size=1.0, matrix=Matrix.Diagonal((0.36, 2.30, 0.24, 1.0)))
            xf = Matrix.Translation(p0) @ rm_xf
            vmap = {v: part.bm.verts.new(xf @ v.co) for v in sub.verts}
            part.paint([part.bm.faces.new([vmap[v] for v in f.verts]) for f in sub.faces],
                       "steel", C_RUST if i % 3 == 0 else C_IRON_LT)
            sub.free()
    for i in range(16):
        ang_t = i * (math.pi / 8.0)
        if a_start + 0.06 <= ang_t <= a_end - 0.06:
            p_t, rm_xf = _flap_frame(8.18, ang_t)
            sub = bmesh.new()
            bmesh.ops.create_cube(sub, size=1.0, matrix=Matrix.Diagonal((1.76, 1.32, 0.26, 1.0)))
            xf = Matrix.Translation(p_t) @ rm_xf
            vmap = {v: part.bm.verts.new(xf @ v.co) for v in sub.verts}
            part.paint([part.bm.faces.new([vmap[v] for v in f.verts]) for f in sub.faces], "steel", C_IRON_LT)
            sub.free()

    # Dangling lifting eye riveted to the peeled-up flap outer face!
    a_eye = a_mid + 0.20
    p_eye, rm_eye = _flap_frame(6.28, a_eye)
    _add_lifting_eye(part, 6.28, a_eye, 0.0, tilt_rad=-0.85, xf_extra=Matrix.Translation(p_eye) @ rm_eye)


def _add_black_hole_liner(part, a_start, a_end):
    """Closed manifold dead-black matte abyss pocket (uses rock slot so zero metallic/rivet sheen!)."""
    segs = 14
    r_out = 8.15
    r_in = 0.65
    y_top = 0.02
    y_bot = -1.85
    bot_o, bot_i = [], []
    slab_top, slab_in = [], []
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
            # Don't muddy the bright worn hit ring or sheared silver edges!
            lum = (srgb[0] + srgb[1] + srgb[2]) / 3.0
            if lum < 0.82:
                if n > 0.72:
                    srgb = mix3(srgb, C_RUST, (n - 0.72) * 0.90)
                elif n < 0.14:
                    srgb = mix3(srgb, C_VERDIGRIS, (0.14 - n) * 1.8)
            if f.normal.z > 0.55:
                srgb = mix3(srgb, (0.98, 0.96, 0.92), 0.08)
            srgb = tuple(max(0.32, min(1.0, c)) for c in srgb)
        elif slot == "rock":
            if keep_black and max(srgb) < 0.15:
                continue
            srgb = tuple(max(0.82, min(1.0, c)) for c in srgb)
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

    # Torn cut sector: one-third (120 deg) centered near +Z/+X so curled flap dominates hero view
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

    # 16 locking teeth (PlateTooth from parts list: start +Z every 22.5 deg, 1.8 tangent x 0.22..0.28 thick,
    # centered at r = 8.15 extending outward to r = 8.92 so they visibly lock into the wooden floor!)
    for i in range(16):
        ang = i * (math.pi / 8.0)
        if in_tear(ang):
            continue
        col_t = C_IRON_LT if i % 2 == 0 else C_IRON
        _oriented_box(part, "steel", 8.22, ang, -0.02, 0.34, 1.80, 1.38, ch=0.032, col=col_t)
        # Twin heavy locking bolts on each tooth tab
        for dt in (-0.54, 0.54):
            _oriented_box(part, "steel", 8.10, ang + dt / 8.10, 0.30, 0.42, 0.20, 0.20, ch=0.020, col=C_IRON_LT)

    # 16 radial stiffening ribs connecting outer rim across moat to raised hit ring & boss
    for i in range(16):
        ang = (i + 0.5) * (math.pi / 8.0)
        if in_tear(ang):
            continue
        # Outer rib across moat (r = 5.20 .. 7.45)
        col_r = C_RUST if i % 3 == 0 else C_IRON_LT
        h_rib = 0.40 if not dent else (0.38 if i % 2 == 0 else 0.33)
        tilt_r = -0.04 if (dent and i % 3 == 1) else 0.0
        _oriented_box(part, "steel", 6.32, ang, 0.20, h_rib, 0.34, 2.25, ch=0.028, tilt_r=tilt_r, col=col_r)
        # Inner rib crossing boss moat (r = 2.00 .. 3.45) on every other ray
        if i % 2 == 0:
            y_in = 0.42 if not dent else 0.24
            _oriented_box(part, "steel", 2.72, ang, 0.06, y_in, 0.28, 1.50, ch=0.024,
                          tilt_r=-0.12 if dent else 0.0, col=C_IRON_LT if not dent else C_SCORCH)

    # Outer rim bolts (32 around r = 7.82)
    for i in range(32):
        ang = (i + 0.5) * (math.pi / 16.0)
        if in_tear(ang):
            continue
        # In dented, pop/skip 3 bolts to hint at violent impact shock
        if dent and i in (3, 14, 25):
            continue
        _oriented_box(part, "steel", 7.82, ang, 0.34, 0.49, 0.18, 0.18, ch=0.020, col=C_IRON_LT)

    # Four massive lifting eyes at 45, 135, 225, 315 deg
    for k in range(4):
        ang = math.radians(45.0 + k * 90.0)
        if in_tear(ang):
            continue
        tilt = 0.55 if k % 2 == 0 else -0.45
        twist = 0.38 if (dent and k == 2) else 0.0
        if dent and k == 2:
            tilt = 1.05
        _add_lifting_eye(part, 6.28, ang, 0.24, tilt_rad=tilt, yaw_twist=twist)

    # Chalk tally marks (rock slot: matte cream-white) strictly centered in open bays between ribs!
    # Ribs sit at (i + 0.5) * 22.5 deg (11.25, 33.75, 56.25...), so clear bays are 0, -22.5, 22.5, -67.5, 180!
    if torn:
        _add_chalk_tally_group(part, 6.32, math.radians(-67.5), 0.24, count=5, smear=False)
        _add_chalk_tally_group(part, 6.32, math.radians(-90.0), 0.24, count=5, smear=False, extra_slash=True)
        _add_chalk_tally_group(part, 6.32, math.radians(180.0), 0.24, count=4, smear=False)
    else:
        _add_chalk_tally_group(part, 6.32, math.radians(0.0), 0.24, count=5, smear=dent)
        _add_chalk_tally_group(part, 6.32, math.radians(-22.5), 0.24, count=5, smear=dent, extra_slash=dent)
        _add_chalk_tally_group(part, 6.32, math.radians(180.0), 0.24, count=4, smear=False)
        _add_chalk_tally_group(part, 6.32, math.radians(22.5), 0.24, count=3, smear=dent)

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
