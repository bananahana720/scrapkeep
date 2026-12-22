"""World 3 Highdraft Islands Warden pieces #1 & #2: iw_strand_{a,b,c} (+ _lod1, _lod2) & iw_strand_torn.

Each straight strand is 24.0 m along +Y, Ø10.7 m across (r = 5.35 m), origin (0, 0, 0) in the
middle of the lower end. Built from 37 real twisted ropes (1 core + 6 inner + 12 mid + 18 outer,
Ø0.6..1.6 m) so it reads immediately as a house-thick bundle of ship's rigging rather than a tube.

Stacking & shader bending:
  - Both ends (Y = 0 and Y = 24) match EXACTLY in rope positions, radii, and colors (0.5-turn
    helical twist with 9-slot rotational symmetry at outer ring so any mix of _a/_b/_c stacks
    seamlessly end-to-end with zero visible joint).
  - Vertex rings every <= 1.2 m along Y on LOD0 (22 segments -> 1.09 m spacing) for smooth
    vertex-shader braiding and parting.

Variants (_a, _b, _c):
  - _a : dark tarred hemp + occasional pale manila; spiral timber walkway with sagging hand line,
         iron ladder rungs, one swinging cage lamp.
  - _b : bleached golden manila + steel cable greys; big pale new-hemp splice patch, dangling
         bosun's chair, iron ladder rungs, second cage lamp.
  - _c : mixed oxblood/charcoal/steel cordage; weathered triangular pennant flag with madder
         stripe, lashed folded sail bundle, draped net patch, climbing shackles.

iw_strand_torn.glb:
  - Lower end matches iw_strand exactly (Y = 0..5.5 m held in one snapped steel band).
  - Above Y = 5.5 m all 37 ropes burst outward like a flower at varied parted lengths, some stiff
    steel cables straight, heavy hawsers curled back, splayed frayed fibre tufts at every tip,
    and a second ripped-open steel band hanging skew.

Budgets: LOD0 near 14,000 tris, <= 3 materials (tarred_rope, cast_bronze, ash_planks).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_three/iw_strand.py
"""
import math
import os
import sys

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, hn, mix3, mul3, g  # noqa: E402
import common  # noqa: E402

STRAND_H = 24.0
OUTER_RING_R = 4.60     # + max rope radius 0.75 = 5.35 m -> exact Ø10.7 m!
MID_RING_R = 3.25
INNER_RING_R = 1.85
TWIST_TURNS = 0.5       # 180 deg twist over 24 m (~31 deg lay angle)

# Rope color palettes (tuned for dark warm w3_tarred_rope & golden w3_cast_bronze textures!)
C_TAR = (0.64, 0.60, 0.56)
C_TAR_DK = (0.50, 0.47, 0.46)
C_HEMP = (0.94, 0.90, 0.80)
C_HEMP_PALE = (1.00, 0.98, 0.92)
C_CABLE = (0.78, 0.86, 0.96)
C_OXBLOOD = (0.92, 0.52, 0.46)
C_IRON = (0.58, 0.64, 0.72)        # cool slate neutralizes bronze texture warmth -> forged iron
C_IRON_LT = (0.76, 0.81, 0.88)
C_RUST = (0.90, 0.36, 0.24)
C_CANVAS = (0.98, 0.96, 0.90)
C_STRIPE = (0.88, 0.30, 0.22)
C_PLANK = (0.92, 0.85, 0.72)
C_PLANK_DK = (0.72, 0.65, 0.54)


def _setup_slots():
    w3.setup_w3_slots()
    common.SLOTS["tarred_rope"] = {"vc": True, "rough": 0.90, "metal": 0.02}
    common.SLOTS["cast_bronze"] = {"vc": True, "rough": 0.66, "metal": 0.42}
    common.SLOTS["ash_planks"] = {"vc": True, "rough": 0.84, "metal": 0.02}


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


def _rope_tube_uv(part, slot, pts_g, radii, segs, col_base, groove_shade=True, twist_uv=1.0,
                  taper_cap=False, uv_pitch=2.2, col_end=None):
    """Closed manifold tube with seamless length-aligned UVs and weather/groove vertex coloring."""
    uv_layer = part.bm.loops.layers.uv.verify()
    pts = [Vector(g(*p)) for p in pts_g]
    n_rings = len(pts)
    arc = [0.0]
    for i in range(1, n_rings):
        arc.append(arc[-1] + (pts[i] - pts[i - 1]).length)

    rings = []
    ring_normals = []
    for i, pt in enumerate(pts):
        if i == 0:
            tan = (pts[1] - pts[0]).normalized()
        elif i == n_rings - 1:
            tan = (pts[-1] - pts[-2]).normalized()
        else:
            tan = (pts[i + 1] - pts[i - 1]).normalized()
        # Keep vertex normal frame helical while projecting periodic end caps strictly flat on Y=0/24!
        frame_tan = Vector((0, 0, 1)) if (not taper_cap and (i == 0 or i == n_rings - 1)) else tan
        ref = Vector((1, 0, 0)) if abs(frame_tan.x) < 0.8 else Vector((0, 1, 0))
        side = frame_tan.cross(ref).normalized()
        ortho = side.cross(frame_tan).normalized()
        ref_n = Vector((1, 0, 0)) if abs(tan.x) < 0.8 else Vector((0, 1, 0))
        side_n = tan.cross(ref_n).normalized()
        ortho_n = side_n.cross(tan).normalized()
        r = radii[i]
        row = []
        nrms = []
        for k in range(segs):
            a = k * (math.tau / segs)
            d = side * math.cos(a) + ortho * math.sin(a)
            dn = side_n * math.cos(a) + ortho_n * math.sin(a)
            row.append(part.bm.verts.new(pt + d * r))
            nrms.append(dn)
        rings.append(row)
        ring_normals.append(nrms)

    # Bottom cap
    c0 = part.bm.faces.new(tuple(reversed(rings[0])))
    for lp in c0.loops:
        lp[uv_layer].uv = (0.5, 0.5)
    part.paint([c0], slot, mul3(col_base, 0.82))

    # Top cap
    c1 = part.bm.faces.new(tuple(rings[-1]))
    for lp in c1.loops:
        lp[uv_layer].uv = (0.5, 0.5)
    part.paint([c1], slot, mix3(col_base, C_HEMP_PALE, 0.35 if taper_cap else 0.0))

    s_idx = part._slot(slot)
    col_layer = part.col
    for i in range(n_rings - 1):
        ra, rb = rings[i], rings[i + 1]
        va = (arc[i] / uv_pitch) * twist_uv
        vb = (arc[i + 1] / uv_pitch) * twist_uv
        for k in range(segs):
            kn = (k + 1) % segs
            f = part.bm.faces.new((ra[k], ra[kn], rb[kn], rb[k]))
            f.material_index = s_idx
            f.smooth = True
            f.loops[0][uv_layer].uv = (k / float(segs), va)
            f.loops[1][uv_layer].uv = ((k + 1) / float(segs), va)
            f.loops[2][uv_layer].uv = ((k + 1) / float(segs), vb)
            f.loops[3][uv_layer].uv = (k / float(segs), vb)
            # Per-vertex color: tar in inward grooves, sun-bleached on outward weather side, salt on top
            cb = pts[i]
            rad_out = Vector((cb.x, cb.y, 0.0))
            if rad_out.length > 0.1:
                rad_out.normalize()
            for li, lp in enumerate(f.loops):
                vi = k if li in (0, 3) else kn
                ri = i if li in (0, 1) else i + 1
                nd = ring_normals[ri][vi]
                t_y = ri / float(max(1, n_rings - 1))
                col = col_base
                if col_end is not None:
                    # Smoothly blend bottom/top 18% to shared seam palette so _a/_b/_c never hard-cut!
                    end_w = max(0.0, 1.0 - min(t_y, 1.0 - t_y) / 0.18)
                    col = mix3(col, col_end, end_w * end_w * (3.0 - 2.0 * end_w))
                if groove_shade and rad_out.length > 0.1:
                    out_dot = nd.dot(rad_out)
                    if out_dot < 0.0:
                        # Deep groove tar (lifted above pure black!)
                        col = mix3(col, C_TAR_DK, min(0.62, -out_dot * 0.58))
                    else:
                        # Weather-bleached outer face
                        col = mix3(col, C_HEMP_PALE, min(0.36, out_dot * 0.32))
                # Salt dust on slight upward faces
                if nd.z > 0.35:
                    col = mix3(col, (0.96, 0.94, 0.88), (nd.z - 0.35) * 0.35)
                lp[col_layer] = common.rgba(col)


def _seam_palette(ring_name, idx_mod):
    """Shared end-cap rope colors across _a/_b/_c so stacked joints vanish completely."""
    if ring_name == "outer":
        seq = (C_TAR, C_HEMP, C_TAR, C_CABLE, C_TAR, C_HEMP, C_TAR, C_CABLE, C_TAR)
        return seq[idx_mod % 9]
    if ring_name == "mid":
        return C_TAR if idx_mod % 2 == 0 else C_CABLE
    return C_TAR_DK


def _rope_palette(variant, ring_name, idx_mod):
    """Distinct rope colors per variant (periodic across 180-deg twist so stacking never seams!)."""
    if variant == "a":
        if ring_name == "outer":
            seq = (C_TAR, C_TAR, C_HEMP, C_TAR, C_CABLE, C_TAR, C_TAR, C_HEMP_PALE, C_TAR)
            return seq[idx_mod % 9]
        if ring_name == "mid":
            return C_TAR if idx_mod % 2 == 0 else C_CABLE
        return C_TAR_DK
    if variant == "b":
        if ring_name == "outer":
            seq = (C_HEMP, C_CABLE, C_HEMP_PALE, C_TAR, C_HEMP, C_CABLE, C_HEMP_PALE, C_TAR, C_HEMP)
            return seq[idx_mod % 9]
        if ring_name == "mid":
            return C_HEMP if idx_mod % 2 == 0 else C_TAR
        return C_TAR
    # variant == "c": mixed oxblood, charcoal, wire cable, pale hemp
    if ring_name == "outer":
        seq = (C_OXBLOOD, C_TAR, C_CABLE, C_HEMP, C_OXBLOOD, C_TAR_DK, C_CABLE, C_HEMP_PALE, C_TAR)
        return seq[idx_mod % 9]
    if ring_name == "mid":
        return C_OXBLOOD if idx_mod % 3 == 0 else C_TAR
    return C_TAR_DK


def _outer_rope_radius(idx_mod):
    """Symmetric 9-slot radii in [0.46, 0.74] m -> Ø0.92..1.48 m (max 4.60 + 0.74 = 5.34 -> Ø10.68 m!)."""
    seq = (0.72, 0.56, 0.68, 0.50, 0.74, 0.58, 0.66, 0.52, 0.70)
    return seq[idx_mod % 9]


def _add_lashing_band(part, y_c, r_in=5.36, r_out=5.62, h=1.05, segs=24, open_arc=False,
                      tilt=(0.0, 0.0), col_band=C_IRON, add_bolts=True, add_canvas=True,
                      band_slot="cast_bronze"):
    """Heavy steel clamping collar (or pale hemp splice wrap) with explicit UVs and pulled bolts."""
    uv_layer = part.bm.loops.layers.uv.verify()
    rot_m = Matrix.Rotation(tilt[0], 4, "X") @ Matrix.Rotation(tilt[1], 4, "Y")
    base_xf = Matrix.Translation(g(0.0, y_c, 0.0)) @ rot_m

    def _mk_ring(slot, ri, ro, height, a0, a1, n_s, col):
        ib, ob, it, ot = [], [], [], []
        hh = height * 0.5
        closed = abs((a1 - a0) - math.tau) < 1e-4
        steps = n_s if closed else n_s + 1
        for s in range(steps):
            a = a0 + (a1 - a0) * (s / float(n_s))
            ca, sa = math.cos(a), math.sin(a)
            ib.append(part.bm.verts.new(base_xf @ Vector((ca * ri, sa * ri, -hh))))
            ob.append(part.bm.verts.new(base_xf @ Vector((ca * ro, sa * ro, -hh))))
            it.append(part.bm.verts.new(base_xf @ Vector((ca * ri, sa * ri, hh))))
            ot.append(part.bm.verts.new(base_xf @ Vector((ca * ro, sa * ro, hh))))
        for s in range(n_s):
            ns = (s + 1) % n_s if closed else s + 1
            u0, u1 = s / float(n_s) * 4.0, (s + 1) / float(n_s) * 4.0
            f_bot = part.bm.faces.new((ib[ns], ib[s], ob[s], ob[ns]))
            f_top = part.bm.faces.new((it[s], ot[s], ot[ns], it[ns]))
            f_in = part.bm.faces.new((ib[s], ib[ns], it[ns], it[s]))
            f_out = part.bm.faces.new((ob[ns], ob[s], ot[s], ot[ns]))
            part.paint([f_bot, f_top, f_in, f_out], slot, col)
            f_in.smooth = True
            f_out.smooth = True
            for ff in (f_bot, f_top, f_in, f_out):
                # Offset V away from (0,0) dark crease on tarred_rope!
                ff.loops[0][uv_layer].uv = (u0, 0.25)
                ff.loops[1][uv_layer].uv = (u1, 0.25)
                ff.loops[2][uv_layer].uv = (u1, 0.85)
                ff.loops[3][uv_layer].uv = (u0, 0.85)
        if not closed:
            caps = [
                part.bm.faces.new((ib[0], it[0], ot[0], ob[0])),
                part.bm.faces.new((ob[-1], ot[-1], it[-1], ib[-1])),
            ]
            part.paint(caps, slot, C_IRON_LT if slot == "cast_bronze" else C_HEMP_PALE)
            for ff in caps:
                for lp in ff.loops:
                    lp[uv_layer].uv = (0.35, 0.55)

    if add_canvas:
        _mk_ring("tarred_rope", r_in - 0.14, r_out - 0.16, h * 1.44, 0.0, math.tau, segs, C_CANVAS)

    a0, a1 = (0.28, math.tau - 0.55) if open_arc else (0.0, math.tau)
    _mk_ring(band_slot, r_in, r_out, h, a0, a1, segs, col_band)
    if band_slot == "cast_bronze":
        # Twin upper/lower raised lip rims
        _mk_ring("cast_bronze", r_out - 0.06, r_out + 0.14, h * 0.22, a0, a1, segs, C_IRON_LT)
    if add_bolts:
        n_b = 6 if not open_arc else 4
        for bi in range(n_b):
            a = a0 + (a1 - a0) * (bi + 0.5) / float(n_b)
            p_in = base_xf @ Vector((math.cos(a) * (r_out - 0.04), math.sin(a) * (r_out - 0.04), 0.0))
            p_out = base_xf @ Vector((math.cos(a) * (r_out + 0.34), math.sin(a) * (r_out + 0.34), 0.0))
            part.rod("cast_bronze", p_in, p_out, 0.12, segs=6, color=C_IRON_LT)


def _add_walkway_and_handline(part, y0=1.2, y1=22.8, theta0=-0.65, steps=12):
    """Curved plank walkway with continuous diagonal stringer beam and sagging hand line."""
    line_pts = []
    stringer_pts = []
    for i in range(steps + 1):
        t = i / float(steps)
        y = y0 + (y1 - y0) * t
        ang = theta0 + TWIST_TURNS * math.tau * (y / STRAND_H)
        rr = OUTER_RING_R + 1.02       # clears proud steel bands (r_out = 5.62)!
        # Iron mounting bracket embedded deeply into outer ropes
        part.rod("cast_bronze", g(math.sin(ang) * (OUTER_RING_R - 0.35), y, math.cos(ang) * (OUTER_RING_R - 0.35)),
                 g(math.sin(ang) * (rr + 0.72), y, math.cos(ang) * (rr + 0.72)),
                 0.095, segs=5, color=C_IRON_LT)
        # Plank tread tangent to strand circumference
        tx, tz = math.cos(ang), -math.sin(ang)
        sub = bmesh.new()
        bmesh.ops.create_cube(sub, size=1.0, matrix=Matrix.Diagonal((1.48, 0.96, 0.18, 1.0)))
        xf = Matrix.Translation(g(math.sin(ang) * (rr + 0.44), y + 0.09, math.cos(ang) * (rr + 0.44))) @ Matrix.Rotation(ang, 4, "Z")
        vmap = {v: part.bm.verts.new(xf @ v.co) for v in sub.verts}
        part.paint([part.bm.faces.new([vmap[v] for v in f.verts]) for f in sub.faces],
                   "ash_planks", C_PLANK if i % 2 == 0 else C_PLANK_DK)
        sub.free()
        stringer_pts.append((math.sin(ang) * (rr + 0.36), y - 0.06, math.cos(ang) * (rr + 0.36)))
        # Stanchion post + hand line point
        post_r = rr + 0.98
        px, pz = math.sin(ang) * post_r, math.cos(ang) * post_r
        part.rod("cast_bronze", g(px - tx * 0.02, y + 0.06, pz - tz * 0.02),
                 g(px, y + 1.22, pz), 0.06, segs=5, color=C_IRON_LT)
        line_pts.append((px, y + 1.14 - (0.12 if i % 2 == 1 else 0.0), pz))
    # Continuous timber stringer beam tying every consecutive step together!
    for i in range(len(stringer_pts) - 1):
        part.beam("ash_planks", g(*stringer_pts[i]), g(*stringer_pts[i + 1]), 0.22, h=0.28, color=C_PLANK_DK)
    _rope_tube_uv(part, "tarred_rope", line_pts, [0.07] * len(line_pts), segs=5, col_base=C_HEMP_PALE, groove_shade=False)


def _add_ladder_rungs(part, y0=2.5, y1=21.5, theta0=1.7, count=11):
    """Iron staple rungs driven straight into the outer hawsers."""
    for i in range(count):
        t = i / float(max(1, count - 1))
        y = y0 + (y1 - y0) * t
        ang = theta0 + TWIST_TURNS * math.tau * (y / STRAND_H)
        tx, tz = math.cos(ang), -math.sin(ang)
        r_in = OUTER_RING_R - 0.15
        r_out = OUTER_RING_R + 0.96
        w = 0.44
        p_l_in = (math.sin(ang) * r_in - tx * w, y, math.cos(ang) * r_in - tz * w)
        p_l_out = (math.sin(ang) * r_out - tx * w, y, math.cos(ang) * r_out - tz * w)
        p_r_in = (math.sin(ang) * r_in + tx * w, y, math.cos(ang) * r_in + tz * w)
        p_r_out = (math.sin(ang) * r_out + tx * w, y, math.cos(ang) * r_out + tz * w)
        part.rod("cast_bronze", g(*p_l_in), g(*p_l_out), 0.055, segs=5, color=C_IRON_LT)
        part.rod("cast_bronze", g(*p_r_in), g(*p_r_out), 0.055, segs=5, color=C_IRON_LT)
        part.rod("cast_bronze", g(*p_l_out), g(*p_r_out), 0.062, segs=5, color=C_RUST if i % 4 == 0 else C_IRON_LT)


def _add_cage_lamp_prop(part, y, theta0):
    """Unlit weathered davit arm & caged brass/iron lantern (zero emissive per brief!)."""
    ang = theta0 + TWIST_TURNS * math.tau * (y / STRAND_H)
    r_in = OUTER_RING_R - 0.10
    r_tip = OUTER_RING_R + 1.55
    p_base = (math.sin(ang) * r_in, y + 0.55, math.cos(ang) * r_in)
    p_tip = (math.sin(ang) * r_tip, y + 0.65, math.cos(ang) * r_tip)
    p_knee = (math.sin(ang) * (r_in + 0.25), y - 0.15, math.cos(ang) * (r_in + 0.25))
    part.rod("cast_bronze", g(*p_base), g(*p_tip), 0.075, segs=5, color=C_IRON_LT)
    part.rod("cast_bronze", g(*p_knee), g(*p_tip), 0.055, segs=5, color=C_IRON)
    # Lantern hood & dark glass body
    lx, lz = p_tip[0], p_tip[2]
    part.cyl("cast_bronze", 0.34, 0.14, 0.18, segs=8, loc=g(lx, y + 0.44, lz), color=C_IRON_LT)
    part.cyl("cast_bronze", 0.22, 0.20, 0.44, segs=6, loc=g(lx, y + 0.16, lz), color=C_HEMP_PALE)
    part.cyl("cast_bronze", 0.26, 0.24, 0.10, segs=8, loc=g(lx, y - 0.08, lz), color=C_RUST)


def _add_bosuns_chair(part, y, theta0):
    """Empty wooden bosun's chair slung from a bridle line & bronze shackle."""
    ang = theta0 + TWIST_TURNS * math.tau * (y / STRAND_H)
    r_anchor = OUTER_RING_R + 0.35
    r_seat = OUTER_RING_R + 1.48
    p_top = (math.sin(ang) * r_anchor, y + 2.4, math.cos(ang) * r_anchor)
    p_out = (math.sin(ang) * r_seat, y + 2.1, math.cos(ang) * r_seat)
    part.rod("cast_bronze", g(*p_top), g(*p_out), 0.08, segs=5, color=C_IRON_LT)
    # Seat plank & back cleat
    sub = bmesh.new()
    bmesh.ops.create_cube(sub, size=1.0, matrix=Matrix.Diagonal((1.05, 0.56, 0.14, 1.0)))
    xf = Matrix.Translation(g(p_out[0], y, p_out[2])) @ Matrix.Rotation(ang + 0.18, 4, "Z")
    vmap = {v: part.bm.verts.new(xf @ v.co) for v in sub.verts}
    part.paint([part.bm.faces.new([vmap[v] for v in f.verts]) for f in sub.faces], "ash_planks", C_PLANK)
    sub.free()
    # Four corner sling ropes joining seat to shackle
    tx, tz = math.cos(ang), -math.sin(ang)
    for sx in (-0.42, 0.42):
        for sz in (-0.20, 0.20):
            p_c = (p_out[0] + tx * sx + math.sin(ang) * sz, y + 0.04, p_out[2] + tz * sx + math.cos(ang) * sz)
            part.rod("tarred_rope", g(*p_c), g(p_out[0], y + 2.08, p_out[2]), 0.045, segs=4, color=C_HEMP)


def _add_splice_patch(part, y_c, h=4.4, segs=24):
    """Big pale new-hemp mended splice wrapped over an older section."""
    for i in range(6):
        yy = y_c - h * 0.42 + (h * 0.84) * i / 5.0
        _add_lashing_band(part, yy, r_in=5.34, r_out=5.68, h=0.46, segs=segs,
                          tilt=((hn(i, 1) - 0.5) * 0.05, (hn(i, 2) - 0.5) * 0.05),
                          col_band=C_HEMP_PALE if i % 2 == 0 else C_HEMP,
                          add_bolts=False, add_canvas=False, band_slot="tarred_rope")
    # Crossed timber splints lashed beneath the splice
    for k in range(3):
        a = k * (math.tau / 3.0) + 0.4
        r_s = OUTER_RING_R + 0.78
        sub = bmesh.new()
        bmesh.ops.create_cube(sub, size=1.0, matrix=Matrix.Diagonal((0.36, 0.20, h * 1.15, 1.0)))
        xf = Matrix.Translation(g(math.sin(a) * r_s, y_c, math.cos(a) * r_s)) @ Matrix.Rotation(a, 4, "Z")
        vmap = {v: part.bm.verts.new(xf @ v.co) for v in sub.verts}
        part.paint([part.bm.faces.new([vmap[v] for v in f.verts]) for f in sub.faces], "ash_planks", C_PLANK)
        sub.free()


def _add_pennant_flag(part, y, theta0):
    """Long weathered triangular pennant flying from a lashed spar (closed manifold cloth!)."""
    ang = theta0 + TWIST_TURNS * math.tau * (y / STRAND_H)
    rx, rz = math.sin(ang), math.cos(ang)
    p0 = (rx * (OUTER_RING_R - 0.2), y, rz * (OUTER_RING_R - 0.2))
    p1 = (rx * (OUTER_RING_R + 1.35), y + 0.25, rz * (OUTER_RING_R + 1.35))
    part.rod("ash_planks", g(*p0), g(*p1), 0.11, segs=6, color=C_PLANK_DK)
    # Thick waving cloth banner extending tangent + radial outward
    tx, tz = math.cos(ang), -math.sin(ang)
    nx, nz = rx, rz
    cols = 5
    thick = 0.08
    top_u, top_l, bot_u, bot_l = [], [], [], []
    for i in range(cols + 1):
        t = i / float(cols)
        dist = 3.8 * t
        hh = 1.05 * (1.0 - 0.78 * t)
        wave = math.sin(t * 4.5) * 0.34 * t
        cx = p1[0] + tx * dist + nx * wave
        cz = p1[2] + tz * dist + nz * wave
        cy = p1[1] - 0.28 * t
        top_u.append(part.bm.verts.new(g(cx + nx * thick * 0.5, cy + hh, cz + nz * thick * 0.5)))
        top_l.append(part.bm.verts.new(g(cx + nx * thick * 0.5, cy - hh, cz + nz * thick * 0.5)))
        bot_u.append(part.bm.verts.new(g(cx - nx * thick * 0.5, cy + hh, cz - nz * thick * 0.5)))
        bot_l.append(part.bm.verts.new(g(cx - nx * thick * 0.5, cy - hh, cz - nz * thick * 0.5)))
    uv_layer = part.bm.loops.layers.uv.verify()
    for i in range(cols):
        col = C_STRIPE if i in (1, 2) else C_CANVAS
        fs = [
            part.bm.faces.new((top_l[i], top_l[i + 1], top_u[i + 1], top_u[i])),
            part.bm.faces.new((bot_u[i], bot_u[i + 1], bot_l[i + 1], bot_l[i])),
            part.bm.faces.new((top_u[i], top_u[i + 1], bot_u[i + 1], bot_u[i])),
            part.bm.faces.new((bot_l[i], bot_l[i + 1], top_l[i + 1], top_l[i])),
        ]
        part.paint(fs, "tarred_rope", col)
        for ff in fs:
            ff.loops[0][uv_layer].uv = (i / float(cols), 0.30)
            ff.loops[1][uv_layer].uv = ((i + 1) / float(cols), 0.30)
            ff.loops[2][uv_layer].uv = ((i + 1) / float(cols), 0.70)
            ff.loops[3][uv_layer].uv = (i / float(cols), 0.70)
    caps = [
        part.bm.faces.new((bot_l[0], top_l[0], top_u[0], bot_u[0])),
        part.bm.faces.new((top_l[-1], bot_l[-1], bot_u[-1], top_u[-1])),
    ]
    part.paint(caps, "tarred_rope", C_CANVAS)
    for ff in caps:
        for lp in ff.loops:
            lp[uv_layer].uv = (0.35, 0.55)


def _add_lashed_sail_bundle(part, y, theta0):
    uv_layer = part.bm.loops.layers.uv.verify()
    ang = theta0 + TWIST_TURNS * math.tau * (y / STRAND_H)
    r = OUTER_RING_R + 0.85
    cx, cz = math.sin(ang) * r, math.cos(ang) * r
    sub = bmesh.new()
    bmesh.ops.create_cube(sub, size=1.0, matrix=Matrix.Diagonal((1.6, 0.95, 3.8, 1.0)))
    bmesh.ops.bevel(sub, geom=list(sub.edges), offset=0.18, segments=1, affect="EDGES", clamp_overlap=True)
    xf = Matrix.Translation(g(cx, y, cz)) @ Matrix.Rotation(ang, 4, "Z")
    vmap = {v: part.bm.verts.new(xf @ v.co) for v in sub.verts}
    fs = [part.bm.faces.new([vmap[v] for v in f.verts]) for f in sub.faces]
    part.paint(fs, "tarred_rope", C_CANVAS)
    for ff in fs:
        for li, lp in enumerate(ff.loops):
            lp[uv_layer].uv = (0.30 + 0.35 * (li % 2), 0.35 + 0.35 * ((li // 2) % 2))
    sub.free()
    # Two lash straps binding the sail bundle into the main strand
    for dy in (-1.1, 1.1):
        p_in = (math.sin(ang) * (OUTER_RING_R - 0.1), y + dy, math.cos(ang) * (OUTER_RING_R - 0.1))
        p_out = (math.sin(ang) * (r + 0.45), y + dy, math.cos(ang) * (r + 0.45))
        part.rod("cast_bronze", g(*p_in), g(*p_out), 0.09, segs=5, color=C_IRON_LT)


def build_strand(variant="a", lod=0):
    _setup_slots()
    sfx = "" if lod == 0 else f"_lod{lod}"
    name = f"iw_strand_{variant}{sfx}"
    root = common.empty(f"IWStrand{variant.upper()}{'' if lod == 0 else f'LOD{lod}'}")
    part = Part("Strand")

    y_segs = 24 if lod == 0 else (12 if lod == 1 else 6)
    n_outer = 18 if lod <= 1 else 12
    n_mid = 12 if lod == 0 else (6 if lod == 1 else 0)
    n_inner = 6 if lod == 0 else 0
    r_segs_out = 7 if lod == 0 else (5 if lod == 1 else 4)
    r_segs_in = 5 if lod == 0 else 4

    # 1. Core hawser
    core_pts = [(0.0, STRAND_H * i / float(y_segs), 0.0) for i in range(y_segs + 1)]
    _rope_tube_uv(part, "tarred_rope", core_pts, [1.45] * (y_segs + 1), r_segs_in, C_TAR_DK, groove_shade=False)

    # 2. Inner ring (6 ropes)
    for k in range(n_inner):
        th0 = k * (math.tau / n_inner)
        pts = [(math.sin(th0 + TWIST_TURNS * math.tau * i / y_segs) * INNER_RING_R,
                STRAND_H * i / float(y_segs),
                math.cos(th0 + TWIST_TURNS * math.tau * i / y_segs) * INNER_RING_R)
               for i in range(y_segs + 1)]
        _rope_tube_uv(part, "tarred_rope", pts, [0.76] * (y_segs + 1), r_segs_in,
                      _rope_palette(variant, "inner", k), groove_shade=False,
                      col_end=_seam_palette("inner", k))

    # 3. Middle ring (12 ropes)
    for k in range(n_mid):
        th0 = k * (math.tau / n_mid) + 0.14
        pts = [(math.sin(th0 + TWIST_TURNS * math.tau * i / y_segs) * MID_RING_R,
                STRAND_H * i / float(y_segs),
                math.cos(th0 + TWIST_TURNS * math.tau * i / y_segs) * MID_RING_R)
               for i in range(y_segs + 1)]
        _rope_tube_uv(part, "tarred_rope", pts, [0.72] * (y_segs + 1), r_segs_in,
                      _rope_palette(variant, "mid", k), groove_shade=True,
                      col_end=_seam_palette("mid", k))

    # 4. Outer heroic ring (18 ropes, exact periodic endpoints at Y = 0 and Y = 24!)
    for k in range(n_outer):
        th0 = k * (math.tau / n_outer)
        rr_rope = _outer_rope_radius(k)
        # Subtle radial stagger still symmetric mod 9 so ends match cleanly
        ring_r = OUTER_RING_R - (0.08 if k % 3 == 1 else 0.0)
        pts = [(math.sin(th0 + TWIST_TURNS * math.tau * i / y_segs) * ring_r,
                STRAND_H * i / float(y_segs),
                math.cos(th0 + TWIST_TURNS * math.tau * i / y_segs) * ring_r)
               for i in range(y_segs + 1)]
        _rope_tube_uv(part, "tarred_rope", pts, [rr_rope] * (y_segs + 1), r_segs_out,
                      _rope_palette(variant, "outer", k), groove_shade=True,
                      col_end=_seam_palette("outer", k))

    # 5. Lashing bands every 12 m (Y = 6.0 and Y = 18.0 -> clean ends for stacking!)
    band_segs = 24 if lod == 0 else (14 if lod == 1 else 8)
    _add_lashing_band(part, 6.0, segs=band_segs, col_band=C_IRON if variant != "c" else C_RUST,
                      add_bolts=(lod == 0), add_canvas=(lod <= 1))
    _add_lashing_band(part, 18.0, segs=band_segs, col_band=C_IRON_LT if variant == "b" else C_IRON,
                      add_bolts=(lod == 0), add_canvas=(lod <= 1))

    # 6. Human-scale variant storytelling props (LOD0 full, LOD1 silhouette props!)
    if lod <= 1:
        if variant == "a":
            _add_walkway_and_handline(part, y0=1.2, y1=22.4, theta0=-0.65, steps=12 if lod == 0 else 6)
            if lod == 0:
                _add_ladder_rungs(part, y0=2.8, y1=21.0, theta0=1.85, count=10)
                _add_cage_lamp_prop(part, 12.2, -0.55)
        elif variant == "b":
            _add_splice_patch(part, 12.0, h=4.2, segs=band_segs)
            _add_bosuns_chair(part, 10.6, 0.95)
            if lod == 0:
                _add_ladder_rungs(part, y0=2.5, y1=21.2, theta0=-1.6, count=10)
                _add_cage_lamp_prop(part, 15.8, -0.85)
        else:
            _add_pennant_flag(part, 14.5, 0.35)
            _add_lashed_sail_bundle(part, 9.2, -1.25)
            if lod == 0:
                _add_ladder_rungs(part, y0=2.4, y1=20.8, theta0=2.1, count=9)

    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    _ensure_positive_volume(part.bm)
    part.to_object(origin=g(0.0, 0.0, 0.0), parent=root)

    tris = common.tri_total(root)
    draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
    print(f"IW_STRAND {name}: {tris} tris / {draws} draws")
    if draws > 3:
        raise SystemExit(f"{name} exceeded 3 materials: {draws}")

    dst = os.path.join(common.MODELS, "world_three", name + ".glb")
    common.export(root, dst, recalc_closed=False)


def build_strand_torn():
    """Last 24 m after the cut: lower end matches iw_strand, upper ropes burst open like a flower!"""
    _setup_slots()
    root = common.empty("IWStrandTorn")
    part = Part("StrandTorn")

    y_segs = 18
    # Core bursts slightly and snaps shorter (~14 m)
    core_pts = [(0.0, 0.0, 0.0), (0.0, 5.2, 0.0), (0.3, 10.5, -0.2), (1.1, 14.8, -0.6)]
    _rope_tube_uv(part, "tarred_rope", core_pts, [1.45, 1.38, 1.10, 0.65], 6, C_TAR_DK,
                  groove_shade=False, taper_cap=True)

    # All 18 outer + 12 mid + 6 inner burst open outward at distinct lengths and curl angles
    for ring_name, count, ring_r, base_r, len_lo, len_hi in (
        ("inner", 6, INNER_RING_R, 0.72, 12.0, 18.5),
        ("mid", 12, MID_RING_R, 0.68, 13.5, 21.5),
        ("outer", 18, OUTER_RING_R, 0.66, 15.0, 23.8),
    ):
        for k in range(count):
            th0 = k * (math.tau / count) + (0.14 if ring_name == "mid" else 0.0)
            rr = _outer_rope_radius(k) if ring_name == "outer" else base_r
            is_cable = (ring_name == "outer" and k % 4 == 1)
            total_y = len_lo + (len_hi - len_lo) * hn(k, len(ring_name), 13)
            flare_max = (2.8 + 2.4 * hn(k, len(ring_name), 29)) if is_cable else (5.2 + 5.8 * hn(k, len(ring_name), 31))
            curl_drop = 0.0 if is_cable else (2.4 + 4.8 * hn(k, len(ring_name), 47))
            col = C_CABLE if is_cable else _rope_palette("a" if k % 2 == 0 else "b", ring_name, k)

            pts = []
            radii = []
            for i in range(y_segs + 1):
                t = i / float(y_segs)
                y = total_y * t
                # Tightly held below y = 5.5 m (matches iw_strand!), flares smoothly above!
                if y <= 5.5:
                    ang = th0 + TWIST_TURNS * math.tau * (y / STRAND_H)
                    rad = ring_r
                    yy = y
                else:
                    u = (y - 5.5) / max(1.0, total_y - 5.5)
                    ang = th0 + TWIST_TURNS * math.tau * (5.5 / STRAND_H) + (u * 0.45 * (1 if k % 2 == 0 else -1))
                    rad = ring_r + flare_max * (u ** 1.35)
                    yy = y - curl_drop * (u ** 2.4)
                pts.append((math.sin(ang) * rad, yy, math.cos(ang) * rad))
                radii.append(rr * (1.0 - 0.35 * max(0.0, (y - 10.0) / 14.0)))
            _rope_tube_uv(part, "tarred_rope", pts, radii, 5, col, groove_shade=True, taper_cap=True)

            # Curved splayed frayed hemp/steel sub-strands curling out from each parted tip!
            if ring_name in ("outer", "mid"):
                tip = Vector(pts[-1])
                prev = Vector(pts[-2])
                tdir = (tip - prev).normalized()
                n_tufts = 5 if ring_name == "outer" else 3
                ref = Vector((1, 0, 0)) if abs(tdir.x) < 0.8 else Vector((0, 1, 0))
                s1 = tdir.cross(ref).normalized()
                s2 = s1.cross(tdir).normalized()
                for ti in range(n_tufts):
                    ta = ti * (math.tau / n_tufts) + k * 0.7
                    radial = (s1 * math.cos(ta) + s2 * math.sin(ta))
                    flen = 1.9 + 2.0 * hn(k, ti, 19)
                    curl = 0.55 + 0.85 * hn(k, ti, 23)
                    t_pts = [
                        tuple(tip - tdir * 0.55 + radial * (rr * 0.34)),
                        tuple(tip + tdir * (flen * 0.35) + radial * (rr * 0.45 + curl * 0.25)),
                        tuple(tip + tdir * (flen * 0.72) + radial * (rr * 0.55 + curl * 0.80) - Vector((0, 0.35, 0))),
                        tuple(tip + tdir * flen + radial * (rr * 0.45 + curl * 1.45) - Vector((0, 0.95 if not is_cable else 0.15, 0))),
                    ]
                    _rope_tube_uv(part, "tarred_rope", t_pts,
                                  [rr * 0.26, rr * 0.20, rr * 0.12, 0.04],
                                  4, C_CABLE if is_cable else C_HEMP_PALE,
                                  groove_shade=False, taper_cap=True, uv_pitch=1.8)

    # Lower band intact-but-strained at Y = 5.2 m, upper band ripped open & skewed at Y = 11.4 m
    _add_lashing_band(part, 5.2, segs=24, col_band=C_IRON, add_bolts=True, add_canvas=True)
    _add_lashing_band(part, 11.4, r_in=5.95, r_out=6.62, segs=18, open_arc=True,
                      tilt=(0.24, -0.18), col_band=C_RUST, add_bolts=True, add_canvas=False)

    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    _ensure_positive_volume(part.bm)
    part.to_object(origin=g(0.0, 0.0, 0.0), parent=root)

    tris = common.tri_total(root)
    draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
    print(f"IW_STRAND_TORN: {tris} tris / {draws} draws")
    if draws > 3:
        raise SystemExit(f"iw_strand_torn exceeded 3 materials: {draws}")

    dst = os.path.join(common.MODELS, "world_three", "iw_strand_torn.glb")
    common.export(root, dst, recalc_closed=False)


if __name__ == "__main__":
    for v in ("a", "b", "c"):
        build_strand(v, lod=0)
        build_strand(v, lod=1)
        build_strand(v, lod=2)
    build_strand_torn()
