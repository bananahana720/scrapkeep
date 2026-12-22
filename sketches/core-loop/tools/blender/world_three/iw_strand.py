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

# Rope color palettes (honest material color only -- NO painted shadows in vertex colors!)
C_TAR = (0.58, 0.54, 0.50)
C_TAR_DK = (0.48, 0.45, 0.43)
C_HEMP = (0.94, 0.88, 0.72)
C_HEMP_PALE = (0.98, 0.94, 0.84)
C_HEMP_FRESH = (0.98, 0.82, 0.44)  # fresh golden fibre inside parted broom core
C_WEATHERED_GREY = (0.72, 0.71, 0.68)  # weathered silvery-grey outer frayed fibres
C_CABLE = (0.74, 0.78, 0.84)
C_OXBLOOD = (0.86, 0.48, 0.42)
C_IRON = (0.62, 0.66, 0.72)
C_IRON_LT = (0.78, 0.82, 0.88)
C_RUST = (0.88, 0.34, 0.22)
C_CANVAS = (0.94, 0.92, 0.86)
C_STRIPE = (0.86, 0.30, 0.22)
C_PLANK = (0.90, 0.83, 0.70)
C_PLANK_DK = (0.72, 0.65, 0.54)


def _setup_slots():
    w3.setup_w3_slots()
    common.SLOTS["tarred_rope"] = {"vc": True, "rough": 0.90, "metal": 0.02}
    common.SLOTS["cast_bronze"] = {"vc": True, "rough": 0.64, "metal": 0.44}
    common.SLOTS["ash_planks"] = {"vc": True, "rough": 0.84, "metal": 0.02}
    common.SLOTS["rope_fray"] = {"vc": True, "rough": 0.92, "metal": 0.0}


def build_rope_fray_material():
    """Packed 256x256 RGBA alpha-masked broom-fibre card material (`rope_fray`, double-sided MASK)."""
    import bpy
    if "rope_fray" in bpy.data.materials:
        return bpy.data.materials["rope_fray"]
    w, h = 256, 256
    img = bpy.data.images.new("rope_fray_tex", width=w, height=h, alpha=True)
    pixels = [0.0] * (w * h * 4)
    n_fibres = 68
    for fi in range(n_fibres):
        base_x = 0.08 + 0.84 * (fi + 0.5) / float(n_fibres) + (hn(fi, 1, 7) - 0.5) * 0.018
        drift = (hn(fi, 2, 13) - 0.5) * 0.08
        bend = (hn(fi, 3, 19) - 0.5) * 0.05
        length = 0.58 + 0.40 * hn(fi, 4, 23)
        half_w_px = 1.4 + 2.1 * hn(fi, 5, 29)
        is_inner = hn(fi, 6, 31) < 0.55
        c_root = (0.94, 0.78, 0.40) if is_inner else (0.76, 0.71, 0.60)
        c_tip = (0.80, 0.74, 0.58) if is_inner else (0.64, 0.63, 0.60)
        for py in range(int(h * length)):
            t = py / float(h * length)
            u_c = base_x + drift * t + bend * (t * t)
            cx = u_c * w
            hw = half_w_px * (1.0 - 0.68 * (t ** 1.6))
            x0 = max(0, int(cx - hw - 1))
            x1 = min(w - 1, int(cx + hw + 1))
            r = c_root[0] + (c_tip[0] - c_root[0]) * t
            g_c = c_root[1] + (c_tip[1] - c_root[1]) * t
            b = c_root[2] + (c_tip[2] - c_root[2]) * t
            for px in range(x0, x1 + 1):
                d = abs(px - cx)
                if d <= hw:
                    a = min(1.0, (1.0 - d / max(0.5, hw)) * 1.45) * (1.0 - 0.55 * (t ** 2.6))
                    idx = (py * w + px) * 4
                    if a > pixels[idx + 3]:
                        pixels[idx] = r
                        pixels[idx + 1] = g_c
                        pixels[idx + 2] = b
                        pixels[idx + 3] = a
    # Solid root fringe band (bottom 8% so card joins rope neck cleanly)
    for py in range(int(h * 0.08)):
        for px in range(int(w * 0.14), int(w * 0.86)):
            idx = (py * w + px) * 4
            if pixels[idx + 3] < 0.85:
                pixels[idx] = 0.86
                pixels[idx + 1] = 0.74
                pixels[idx + 2] = 0.46
                pixels[idx + 3] = 0.92
    img.pixels.foreach_set(pixels)
    img.pack()

    mat = bpy.data.materials.new("rope_fray")
    mat.use_nodes = True
    mat.use_backface_culling = False
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.92
    bsdf.inputs["Metallic"].default_value = 0.0
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    mul = nt.nodes.new("ShaderNodeMix")
    mul.data_type = "RGBA"
    mul.blend_type = "MULTIPLY"
    mul.inputs["Factor"].default_value = 1.0
    nt.links.new(tex.outputs["Color"], mul.inputs[6])
    nt.links.new(vc.outputs["Color"], mul.inputs[7])
    nt.links.new(mul.outputs[2], bsdf.inputs["Base Color"])
    clip = nt.nodes.new("ShaderNodeMath")
    clip.operation = "GREATER_THAN"
    clip.inputs[1].default_value = 0.35
    nt.links.new(tex.outputs["Alpha"], clip.inputs[0])
    nt.links.new(clip.outputs["Value"], bsdf.inputs["Alpha"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def add_broom_fray(part, uv_layer, tip_g, dir_g, rope_r, n_cards=14, n_yarns=34,
                   broom_len=2.1, seed=0, is_cable=False, card_slot="rope_fray"):
    """Build a broom-like parted rope end: curved alpha fibre cards + real thin 3-sided yarns.
    All roughly aligned along dir_g with a few bent out; golden fresh inside, weathered grey outside.
    """
    tip = Vector(g(*tip_g))
    tdir = Vector(g(*dir_g)).normalized()
    ref = Vector((1, 0, 0)) if abs(tdir.x) < 0.8 else Vector((0, 1, 0))
    s1 = tdir.cross(ref).normalized()
    s2 = s1.cross(tdir).normalized()

    # 1. Curved alpha-masked fibre cards (2-segment slightly flared ribbon fanning smoothly around tip)
    s_idx = part._slot(card_slot)
    for ci in range(n_cards):
        ring_frac = ci / float(n_cards)
        a = ring_frac * math.tau + hn(seed, ci, 3) * 0.25
        layer = 0.30 + 0.60 * hn(seed, ci, 5)
        rad = s1 * math.cos(a) + s2 * math.sin(a)
        tan = (-s1 * math.sin(a) + s2 * math.cos(a))
        is_wild = hn(seed, ci, 7) < 0.14
        splay = (0.38 + 0.28 * hn(seed, ci, 11)) if is_wild else (0.14 + 0.22 * layer)
        clen = broom_len * (0.78 + 0.36 * hn(seed, ci, 13))
        cw0 = rope_r * (0.68 + 0.28 * layer)
        cw1 = cw0 * (1.28 + 0.30 * layer)
        cw2 = cw0 * (1.42 + 0.35 * layer)
        base_c = tip - tdir * (rope_r * 0.55) + rad * (rope_r * 0.32 * layer)
        mid_c = base_c + (tdir + rad * (splay * 0.65)).normalized() * (clen * 0.52)
        end_c = mid_c + (tdir + rad * (splay * 1.15) - Vector((0, 0, 0.22 if is_wild else 0.06))).normalized() * (clen * 0.52)
        v0l = part.bm.verts.new(base_c - tan * cw0)
        v0r = part.bm.verts.new(base_c + tan * cw0)
        v1l = part.bm.verts.new(mid_c - tan * cw1)
        v1r = part.bm.verts.new(mid_c + tan * cw1)
        v2l = part.bm.verts.new(end_c - tan * cw2)
        v2r = part.bm.verts.new(end_c + tan * cw2)
        col_c = (C_CABLE if is_cable else mix3(C_HEMP_FRESH, C_WEATHERED_GREY, layer * 0.72))
        for va, vb, vc_, vd, v_lo, v_hi in (
            (v0l, v0r, v1r, v1l, 0.0, 0.52),
            (v1l, v1r, v2r, v2l, 0.52, 1.0),
        ):
            f = part.bm.faces.new((va, vb, vc_, vd))
            f.material_index = s_idx
            f.smooth = True
            f.loops[0][uv_layer].uv = (0.0, v_lo)
            f.loops[1][uv_layer].uv = (1.0, v_lo)
            f.loops[2][uv_layer].uv = (1.0, v_hi)
            f.loops[3][uv_layer].uv = (0.0, v_hi)
            for lp in f.loops:
                lp[part.col] = common.rgba(col_c)

    # 2. Real thin 3-sided yarns (1.2 to 2.8 cm radius), 2-seg gentle sweep, golden inside / grey outside
    r_slot = part._slot("tarred_rope")
    for yi in range(n_yarns):
        a = hn(seed, yi, 17) * math.tau
        layer = math.sqrt(hn(seed, yi, 19))       # 0 = core (fresh golden), 1 = rim (weathered grey)
        rad = s1 * math.cos(a) + s2 * math.sin(a)
        is_wild = hn(seed, yi, 23) < 0.12
        splay = (0.45 + 0.35 * hn(seed, yi, 29)) if is_wild else (0.06 + 0.24 * layer)
        ylen = broom_len * (0.68 + 0.42 * hn(seed, yi, 31))
        yr = 0.012 + 0.016 * hn(seed, yi, 37)     # 1.2 .. 2.8 cm!
        p0 = tip - tdir * (rope_r * 0.45) + rad * (rope_r * 0.85 * layer)
        d1 = (tdir + rad * (splay * 0.55)).normalized()
        p1 = p0 + d1 * (ylen * 0.54)
        d2 = (tdir + rad * (splay * 1.12) - Vector((0, 0, 0.24 if is_wild else 0.05))).normalized()
        p2 = p1 + d2 * (ylen * 0.48)
        col_y = C_CABLE if is_cable else mix3(C_HEMP_FRESH, C_WEATHERED_GREY, layer * 0.90)
        # Build lightweight closed 3-sided 2-segment tapered yarn (10 tris!)
        rings_y = []
        for pt, rr_y in ((p0, yr), (p1, yr * 0.78), (p2, yr * 0.36)):
            row = []
            for k in range(3):
                ang = k * (math.tau / 3.0) + a
                d = s1 * math.cos(ang) + s2 * math.sin(ang)
                row.append(part.bm.verts.new(pt + d * rr_y))
            rings_y.append(row)
        c_end = part.bm.faces.new(tuple(rings_y[-1]))
        c_start = part.bm.faces.new(tuple(reversed(rings_y[0])))
        for ff in (c_start, c_end):
            ff.material_index = r_slot
            for lp in ff.loops:
                lp[uv_layer].uv = (0.35, 0.55)
                lp[part.col] = common.rgba(col_y)
        for ri in range(2):
            ra, rb = rings_y[ri], rings_y[ri + 1]
            for k in range(3):
                kn = (k + 1) % 3
                f = part.bm.faces.new((ra[k], ra[kn], rb[kn], rb[k]))
                f.material_index = r_slot
                f.smooth = True
                for lp in f.loops:
                    lp[uv_layer].uv = (0.25 + 0.5 * (k / 3.0), 0.25 + 0.5 * (ri / 2.0))
                    lp[part.col] = common.rgba(col_y)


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
                  taper_cap=False, uv_pitch=2.2, col_end=None, flat_start=False):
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
        frame_tan = Vector((0, 0, 1)) if ((not taper_cap and (i == 0 or i == n_rings - 1)) or (flat_start and i == 0)) else tan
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
                # No painted shadows in vertex colours -- real scene light shades the grooves!
                if groove_shade and rad_out.length > 0.1:
                    out_dot = nd.dot(rad_out)
                    if out_dot > 0.15:
                        # Subtle sun-bleached outer weather tone only (zero shadow darkening)
                        col = mix3(col, C_HEMP_PALE, min(0.18, (out_dot - 0.15) * 0.20))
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
    """Last 24 m after the cut: lower end matches iw_strand, upper ropes open like a broom!"""
    _setup_slots()
    uv_layer_init = None
    root = common.empty("IWStrandTorn")
    part = Part("StrandTorn")
    uv_layer = part.bm.loops.layers.uv.verify()

    y_segs = 16
    # Core snaps shorter (~14.5 m) with a tight golden fibre broom head
    core_pts = [(0.0, 0.0, 0.0), (0.0, 5.2, 0.0), (0.2, 10.2, -0.15), (0.6, 14.5, -0.35)]
    _rope_tube_uv(part, "tarred_rope", core_pts, [1.45, 1.38, 1.15, 0.92], 8, C_HEMP_FRESH,
                  groove_shade=False, taper_cap=True)
    add_broom_fray(part, uv_layer, core_pts[-1],
                   tuple(Vector(core_pts[-1]) - Vector(core_pts[-2])),
                   0.92, n_cards=14, n_yarns=32, broom_len=2.6, seed=901, is_cable=False)

    # All 36 surrounding ropes open cohesively upward like a broom (a few wild/bent out, zero tree forks!)
    for ring_name, count, ring_r, base_r, len_lo, len_hi in (
        ("inner", 6, INNER_RING_R, 0.72, 13.5, 18.0),
        ("mid", 12, MID_RING_R, 0.68, 15.0, 20.5),
        ("outer", 18, OUTER_RING_R, 0.66, 16.5, 22.8),
    ):
        for k in range(count):
            th0 = k * (math.tau / count) + (0.14 if ring_name == "mid" else 0.0)
            rr = _outer_rope_radius(k) if ring_name == "outer" else base_r
            is_cable = (ring_name == "outer" and k % 4 == 1)
            is_wild = (ring_name == "outer" and k in (3, 11, 15))
            total_y = len_lo + (len_hi - len_lo) * hn(k, len(ring_name), 13)
            # Cohesive upward broom cone (1.6..4.4 m flare; only 3 wild outer ropes kick wider!)
            flare_max = (5.2 + 1.8 * hn(k, len(ring_name), 29)) if is_wild else (1.4 + 2.8 * hn(k, len(ring_name), 31))
            curl_drop = (1.6 + 1.4 * hn(k, len(ring_name), 47)) if is_wild else (0.15 + 0.55 * hn(k, len(ring_name), 47))
            col = C_CABLE if is_cable else _rope_palette("a" if k % 2 == 0 else "b", ring_name, k)

            pts = []
            radii = []
            for i in range(y_segs + 1):
                t = i / float(y_segs)
                y = total_y * t
                if y <= 5.5:
                    ang = th0 + TWIST_TURNS * math.tau * (y / STRAND_H)
                    rad = ring_r
                    yy = y
                else:
                    u = (y - 5.5) / max(1.0, total_y - 5.5)
                    ang = th0 + TWIST_TURNS * math.tau * (5.5 / STRAND_H) + (u * 0.22 * (1 if k % 2 == 0 else -1))
                    rad = ring_r + flare_max * (u ** 1.45)
                    yy = y - curl_drop * (u ** 2.2)
                pts.append((math.sin(ang) * rad, yy, math.cos(ang) * rad))
                radii.append(rr * (1.0 - 0.18 * max(0.0, (y - 11.0) / 12.0)))
            _rope_tube_uv(part, "tarred_rope", pts, radii, 7 if ring_name == "outer" else 5,
                          col, groove_shade=False, taper_cap=True, flat_start=True)

            # Broom head: alpha fibre cards + real thin 3-sided yarns (NO twig forks!)
            tdir = tuple(Vector(pts[-1]) - Vector(pts[-2]))
            if ring_name == "outer":
                add_broom_fray(part, uv_layer, pts[-1], tdir, radii[-1],
                               n_cards=14, n_yarns=34, broom_len=2.25 + 0.7 * hn(k, 2, 17),
                               seed=k * 37 + 11, is_cable=is_cable)
            elif ring_name == "mid":
                add_broom_fray(part, uv_layer, pts[-1], tdir, radii[-1],
                               n_cards=12, n_yarns=22, broom_len=2.0 + 0.5 * hn(k, 3, 23),
                               seed=k * 53 + 29, is_cable=False)
            else:
                add_broom_fray(part, uv_layer, pts[-1], tdir, radii[-1],
                               n_cards=12, n_yarns=16, broom_len=1.8,
                               seed=k * 71 + 41, is_cable=False)

    # Lower band intact-but-strained at Y = 5.2 m, upper band ripped open & skewed at Y = 10.6 m
    _add_lashing_band(part, 5.2, segs=24, col_band=C_IRON, add_bolts=True, add_canvas=True)
    _add_lashing_band(part, 10.6, r_in=5.95, r_out=6.62, segs=18, open_arc=True,
                      tilt=(0.24, -0.18), col_band=C_RUST, add_bolts=True, add_canvas=False)

    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    # Assign packed double-sided alpha-masked broom fibre material on `rope_fray` slot!
    import bpy
    fray_mat = build_rope_fray_material()
    part_obj = part.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    for idx, slot in enumerate(part_obj.material_slots):
        if slot.name == "rope_fray":
            slot.material = fray_mat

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
