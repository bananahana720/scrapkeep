"""World 3 Highdraft Islands Warden pieces #4, #5, #6, #7:
  - iw_tie.glb          : Ø9 m upper rope eye laid round a grooved forged iron thimble, spliced
                          back with FIVE visible over-under tucks + flanged bolted rock-anchor plate.
  - iw_whip.glb         : 165 m × Ø5.6 m round torn strand (hinge at foot 0,0,0), broom-frayed tip
                          with alpha fibre cards + real thin 3-sided yarns.
  - iw_ballast.glb      : Ø7 m × 5 m pile of big `world_rock_loose` boulders (COLOR_0 = dust/wet/varnish
                          mask, no texture) inside an OPEN real-rope diamond net (0.28..0.34 m rope,
                          1.8..2.2 m mesh, crossing knots) + separate mid-height `Band` node.
  - iw_ballast_burst.glb: burst open net & spilled `world_rock_loose` boulders + snapped `Band`.
  - iw_eye_ring_26.glb, iw_eye_ring_22.glb, iw_eye_ring_18.glb: 64-seg forged iron eyes
                          (thickness 1.5 m, normal +Z, bright wear inside throat).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_three/iw_rig_extras.py
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, hn, mix3, mul3, g  # noqa: E402
import common  # noqa: E402
from iw_strand import add_broom_fray, build_rope_fray_material  # noqa: E402

C_TAR = (0.58, 0.54, 0.50)
C_HEMP = (0.94, 0.88, 0.72)
C_HEMP_PALE = (0.98, 0.94, 0.84)
C_HEMP_FRESH = (0.98, 0.82, 0.44)
C_CABLE = (0.74, 0.78, 0.84)
C_IRON = (0.62, 0.66, 0.72)
C_IRON_LT = (0.78, 0.82, 0.88)
C_IRON_WORN = (0.96, 0.98, 1.00)
C_RUST = (0.88, 0.34, 0.22)


def _setup_slots():
    w3.setup_w3_slots()
    common.SLOTS["tarred_rope"] = {"vc": True, "rough": 0.90, "metal": 0.02}
    common.SLOTS["cast_bronze"] = {"vc": True, "rough": 0.64, "metal": 0.44}
    common.SLOTS["rope_fray"] = {"vc": True, "rough": 0.92, "metal": 0.0}
    common.SLOTS["world_rock_loose"] = {"vc": True, "rough": 0.88, "metal": 0.0}


def _make_world_rock_loose_material():
    """Textureless `world_rock_loose` material: COLOR_0 holds mask (R=dust, G=wet, B=varnish)."""
    if "world_rock_loose" in bpy.data.materials:
        return bpy.data.materials["world_rock_loose"]
    mat = bpy.data.materials.new("world_rock_loose")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.88
    bsdf.inputs["Metallic"].default_value = 0.0
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    nt.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def _tube(part, slot, pts_g, radii, segs, col, uv_scale=0.38):
    uv_layer = part.bm.loops.layers.uv.verify()
    pts = [Vector(g(*p)) for p in pts_g]
    rings = []
    arc = [0.0]
    for i in range(1, len(pts)):
        arc.append(arc[-1] + (pts[i] - pts[i - 1]).length)
    prev_side = None
    for i, pt in enumerate(pts):
        if i == 0:
            tan = (pts[1] - pts[0]).normalized()
        elif i == len(pts) - 1:
            tan = (pts[-1] - pts[-2]).normalized()
        else:
            tan = (pts[i + 1] - pts[i - 1]).normalized()
        # Parallel transport frame avoids twisting pinch along curved eye splice!
        if prev_side is None:
            ref = Vector((1, 0, 0)) if abs(tan.x) < 0.8 else Vector((0, 1, 0))
            side = tan.cross(ref).normalized()
        else:
            side = prev_side - tan * prev_side.dot(tan)
            if side.length < 1e-4:
                ref = Vector((1, 0, 0)) if abs(tan.x) < 0.8 else Vector((0, 1, 0))
                side = tan.cross(ref).normalized()
            else:
                side.normalize()
        prev_side = side
        ortho = side.cross(tan).normalized()
        r = radii[i]
        rings.append([part.bm.verts.new(pt + (side * math.cos(k * math.tau / segs) + ortho * math.sin(k * math.tau / segs)) * r)
                      for k in range(segs)])
    c0 = part.bm.faces.new(tuple(reversed(rings[0])))
    c1 = part.bm.faces.new(tuple(rings[-1]))
    part.paint([c0, c1], slot, col)
    for ff in (c0, c1):
        for lp in ff.loops:
            lp[uv_layer].uv = (0.35, 0.55)
    s_idx = part._slot(slot)
    for i in range(len(rings) - 1):
        ra, rb = rings[i], rings[i + 1]
        va, vb = arc[i] * uv_scale, arc[i + 1] * uv_scale
        for k in range(segs):
            kn = (k + 1) % segs
            f = part.bm.faces.new((ra[k], ra[kn], rb[kn], rb[k]))
            f.material_index = s_idx
            f.smooth = True
            f.loops[0][uv_layer].uv = (k / float(segs), va)
            f.loops[1][uv_layer].uv = ((k + 1) / float(segs), va)
            f.loops[2][uv_layer].uv = ((k + 1) / float(segs), vb)
            f.loops[3][uv_layer].uv = (k / float(segs), vb)
            for lp in f.loops:
                lp[part.col] = common.rgba(col)


def _export_w3_iw(root, name, max_tris, recalc_closed=True):
    tris = common.tri_total(root)
    mats = set()
    for o in common.tree(root):
        if o.type == "MESH":
            for m in o.data.materials:
                if m:
                    mats.add(m.name)
    print(f"IW_EXTRA {name}: {tris} tris / {len(mats)} mats {sorted(mats)}")
    if tris > max_tris or len(mats) > 3:
        raise SystemExit(f"{name} exceeded budget: {tris} T / {len(mats)} mats")
    dst = os.path.join(common.MODELS, "world_three", name + ".glb")
    common.export(root, dst, recalc_closed=recalc_closed)


def _add_rock_loose_boulder(part, center_g, rad, seed, scale=(1.0, 1.0, 1.0)):
    """Rugged chipped boulder assigned to `world_rock_loose` with COLOR_0 = (dust, wet, varnish) mask."""
    sub = bmesh.new()
    bmesh.ops.create_icosphere(sub, subdivisions=2, radius=rad)
    # Displace vertices organically for flat quarry facets + ridges
    for vi, v in enumerate(sub.verts):
        p = v.co.normalized()
        n = (0.82
             + 0.18 * math.sin(p.x * 3.1 + seed) * math.cos(p.y * 2.7 - seed * 0.7)
             + 0.12 * math.sin(p.z * 4.3 + seed * 1.3))
        v.co = Vector((p.x * rad * n * scale[0], p.y * rad * n * scale[2], p.z * rad * n * scale[1]))
    xf = (Matrix.Translation(g(*center_g))
          @ Matrix.Rotation(hn(seed, 1, 13) * math.tau, 4, "Z")
          @ Matrix.Rotation(hn(seed, 2, 17) * 1.2, 4, "X"))
    vmap = {v: part.bm.verts.new(xf @ v.co) for v in sub.verts}
    s_idx = part._slot("world_rock_loose")
    uv_layer = part.bm.loops.layers.uv.verify()
    cx, cy, cz = g(*center_g)
    for f in sub.faces:
        nf = part.bm.faces.new([vmap[v] for v in f.verts])
        nf.material_index = s_idx
        nf.smooth = False  # crisp rock fracture planes catch sunlight!
        # Compute local height & outwardness for COLOR_0 mask: R=dust, G=wet, B=varnish
        fn = nf.normal
        fc = nf.calc_center_median()
        rel_z = max(-1.0, min(1.0, (fc.z - cz) / max(0.2, rad)))
        dust = max(0.0, min(1.0, 0.15 + 0.85 * max(0.0, fn.z)))
        wet = max(0.0, min(1.0, max(0.0, -rel_z * 0.9 - fn.z * 0.25)))
        varnish = max(0.0, min(1.0, 0.20 + 0.65 * max(0.0, (fc - Vector((cx, cy, cz))).length / max(0.2, rad) - 0.55)))
        for lp in nf.loops:
            lp[part.col] = (dust, wet, varnish, 1.0)
            lp[uv_layer].uv = (0.0, 0.0)
    sub.free()


def build_tie():
    """Ø9 m upper rope eye laid round a grooved forged iron thimble, spliced back with FIVE visible tucks."""
    _setup_slots()
    root = common.empty("IWTie")
    part = Part("Tie")

    # 1. Forged grooved iron thimble (36 segments around teardrop, concave U-channel!)
    th_steps = 36
    eye_cy = 2.0
    r_in = 1.65
    r_mid = 2.45
    thick = 1.25
    # Build smooth closed ring with U-groove profile (6 cross-section verts)
    prof = [
        (r_in, -thick * 0.5),
        (r_mid + 0.35, -thick * 0.58),
        (r_mid + 0.10, -thick * 0.22),
        (r_mid + 0.10, thick * 0.22),
        (r_mid + 0.35, thick * 0.58),
        (r_in, thick * 0.5),
    ]
    rings = []
    for s in range(th_steps):
        a = s * (math.tau / th_steps)
        # Teardrop pinch slightly toward the bottom throat (-Y)
        drop = 0.55 * max(0.0, -math.cos(a)) ** 2
        ca, sa = math.sin(a), math.cos(a)
        row = []
        for rp, zp in prof:
            rx = ca * rp * (1.0 - 0.12 * drop)
            ry = eye_cy + sa * rp - drop * 1.15
            row.append(part.bm.verts.new(g(rx, ry, zp)))
        rings.append(row)
    for s in range(th_steps):
        ns = (s + 1) % th_steps
        for k in range(len(prof)):
            nk = (k + 1) % len(prof)
            f = part.bm.faces.new((rings[s][k], rings[ns][k], rings[ns][nk], rings[s][nk]))
            f.smooth = True
            col = C_IRON_WORN if k in (2, 5) else (C_IRON_LT if k in (1, 3) else C_IRON)
            part.paint([f], "cast_bronze", col)

    # Heavy forged anchor pin + proud twin clevis cheeks + visible bolted rock-anchor plate atop eye!
    # Note: Part.box size is Blender (x, y=-godot_z, z=godot_y).
    part.cyl("cast_bronze", 0.92, 0.92, 2.55, segs=20, loc=g(0.0, eye_cy, 0.0), rot=(math.pi * 0.5, 0.0, 0.0), color=C_IRON_WORN)
    for sz in (-0.98, 0.98):
        # Twin vertical clevis straps carrying pin cleanly up to the proud anchor plate!
        part.box("cast_bronze", (2.45, 0.44, 5.25), loc=g(0.0, eye_cy + 2.35, sz), color=C_IRON_LT)
    # Bold visible flanged steel rock-anchor plate ABOVE the rope loop (Y = 6.25 .. 6.85) + 6 hex bolts!
    part.box("cast_bronze", (5.6, 3.2, 0.58), loc=g(0.0, 6.55, 0.0), color=C_IRON_LT)
    part.box("cast_bronze", (4.2, 2.1, 0.46), loc=g(0.0, 7.05, 0.0), color=C_IRON)
    for bx in (-2.05, 0.0, 2.05):
        for bz in (-1.05, 1.05):
            part.cyl("cast_bronze", 0.24, 0.24, 0.36, segs=6, loc=g(bx, 6.96, bz), color=C_IRON_WORN)

    # 2. Three real thick laid rope strands wrapping tightly around the grooved thimble (segs=12 round!)
    eye_steps = 34
    for k in range(3):
        ph0 = k * (math.tau / 3.0)
        pts = []
        rads = []
        for i in range(eye_steps + 1):
            t = i / float(eye_steps)
            a = -math.pi * 0.94 + t * math.pi * 1.88
            drop = 0.55 * max(0.0, -math.cos(a)) ** 2
            twist = ph0 + t * 5.2 * math.tau
            r_center = r_mid + 0.68
            r_lay = 0.58
            cx = math.sin(a) * (r_center * (1.0 - 0.12 * drop))
            cy = eye_cy + math.cos(a) * r_center - drop * 1.15
            # Strand offset around local cross section
            nx, ny = math.sin(a), math.cos(a)
            pts.append((cx + nx * math.cos(twist) * r_lay, cy + ny * math.cos(twist) * r_lay, math.sin(twist) * r_lay))
            rads.append(0.86 if k == 0 else 0.80)
        _tube(part, "tarred_rope", pts, rads, 12, C_HEMP if k == 0 else (C_TAR if k == 1 else C_CABLE))

    # 3. Standing rope body (3 round laid strands converging from throat Y=-1.6 down to Y=-8.0 m, NO flat black cap!)
    stem_steps = 40
    for k in range(3):
        ph0 = k * (math.tau / 3.0)
        pts = []
        rads = []
        for i in range(stem_steps + 1):
            t = i / float(stem_steps)
            y = -1.45 - 6.65 * t
            # 5 full visible helical lay waves along the splice body
            ang = ph0 + t * 5.0 * (math.tau / 3.0) * 3.0
            rr = 1.62 - 0.22 * t
            pts.append((math.sin(ang) * rr, y, math.cos(ang) * rr))
            rads.append(1.18 - 0.18 * t)
        _tube(part, "tarred_rope", pts, rads, 12, C_TAR if k == 1 else C_HEMP)

    # 4. FIVE unmistakable visible eye-splice TUCKS spiraling over & under down the throat!
    for k in range(3):
        ph0 = k * (math.tau / 3.0) + math.pi / 3.0
        pts = []
        rads = []
        n_tuck = 46
        for i in range(n_tuck + 1):
            t = i / float(n_tuck)
            y = -1.10 - 5.45 * t
            # 5 bold over-under waves per working strand -> clearly countable 1-2-3-4-5!
            wave = math.sin(t * 5.0 * math.tau)
            ang = ph0 + t * 3.3 * math.tau
            rr = (2.15 - 0.35 * t) + 0.58 * wave
            pts.append((math.sin(ang) * rr, y, math.cos(ang) * rr))
            # Taper tuck strand gradually over tucks 4 & 5 just like a tapered marlinespike splice!
            rads.append(0.84 * (1.0 - 0.52 * max(0.0, (t - 0.48) / 0.52)))
        _tube(part, "tarred_rope", pts, rads, 10, C_HEMP_FRESH if k == 0 else (C_HEMP_PALE if k == 1 else C_CABLE))

    # Crisp iron seizing throat collar binding the splice right beneath the thimble!
    part.ring("cast_bronze", 2.05, 2.75, 0.52, segs=32, loc=g(0.0, -1.28, 0.0), color=C_IRON_LT)
    part.ring("cast_bronze", 1.85, 2.45, 0.44, segs=32, loc=g(0.0, -6.95, 0.0), color=C_RUST)

    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    part.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    _export_w3_iw(root, "iw_tie", max_tris=16000)


def build_whip():
    """165 m long × Ø5.6 m round torn strand (hinge at foot 0,0,0) with broom-frayed tip."""
    _setup_slots()
    root = common.empty("IWWhip")
    part = Part("Whip")
    uv_layer = part.bm.loops.layers.uv.verify()

    segs = 22
    # Round core (10 sides!) + 8 round outer twisted ropes (10 sides each, NOT square rods!)
    core_pts = [(0.0, 150.0 * i / segs, 0.0) for i in range(segs + 1)]
    _tube(part, "tarred_rope", core_pts, [1.28] * (segs + 1), 10, C_TAR, uv_scale=0.18)
    add_broom_fray(part, uv_layer, core_pts[-1], (0.0, 1.0, 0.0), 1.28,
                   n_cards=14, n_yarns=32, broom_len=4.2, seed=701, is_cable=False)

    for k in range(8):
        th0 = k * (math.tau / 8.0)
        end_y = 152.0 + 13.0 * hn(k, 1, 13)
        is_cable = (k % 4 == 1)
        is_wild = (k in (2, 6))
        col = C_CABLE if is_cable else (C_HEMP if k % 3 == 0 else C_TAR)
        pts = []
        rads = []
        for i in range(segs + 1):
            t = i / float(segs)
            y = end_y * t
            if t < 0.86:
                flare = 0.0
            else:
                u = (t - 0.86) / 0.14
                flare = ((u ** 1.45) * (2.9 if is_wild else (0.95 + 0.9 * hn(k, 2, 19))))
            ang = th0 + 1.5 * math.tau * t
            rr = 2.05 + flare
            pts.append((math.sin(ang) * rr, y, math.cos(ang) * rr))
            rads.append(0.75 * (1.0 - 0.16 * max(0.0, (t - 0.86) / 0.14)))
        _tube(part, "tarred_rope", pts, rads, 10, col, uv_scale=0.18)
        tdir = tuple(Vector(pts[-1]) - Vector(pts[-2]))
        add_broom_fray(part, uv_layer, pts[-1], tdir, rads[-1],
                       n_cards=14, n_yarns=34, broom_len=3.8 + 1.0 * hn(k, 3, 29),
                       seed=k * 41 + 19, is_cable=is_cable)

    # Round steel lashing bands every ~26 m
    for by in (12.0, 38.0, 64.0, 90.0, 116.0, 140.0):
        part.cyl("cast_bronze", 2.94, 2.94, 1.35, segs=20, loc=g(0.0, by, 0.0), color=C_RUST if by > 100 else C_IRON_LT)

    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    fray_mat = build_rope_fray_material()
    part_obj = part.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    for slot in part_obj.material_slots:
        if slot.name == "rope_fray":
            slot.material = fray_mat
    _export_w3_iw(root, "iw_whip", max_tris=12000, recalc_closed=False)


def _add_net_strand(part, pts_g, rope_r=0.155, segs=8, col=C_HEMP):
    _tube(part, "tarred_rope", pts_g, [rope_r] * len(pts_g), segs, col, uv_scale=0.65)


def build_ballast(burst=False):
    """Ø7.0 m × 5.0 m pile of big `world_rock_loose` boulders inside an open real-rope net (0.3 m rope)."""
    _setup_slots()
    name = "iw_ballast_burst" if burst else "iw_ballast"
    root = common.empty("IWBallastBurst" if burst else "IWBallast")
    bag = Part("Ballast")
    band = Part("Band")

    # 1. Big rugged cloud-stone boulders (`world_rock_loose`, COLOR_0 = mask, NO texture!)
    if not burst:
        boulder_specs = (
            ((0.0, 0.1, 0.0), 1.85, 11, (1.15, 0.92, 1.08)),
            ((1.55, 0.65, 1.05), 1.35, 23, (1.1, 0.85, 0.95)),
            ((-1.60, 0.50, 0.95), 1.42, 31, (1.0, 0.95, 1.15)),
            ((0.25, 0.72, -1.72), 1.38, 47, (1.2, 0.88, 0.92)),
            ((1.28, -0.95, -1.10), 1.28, 59, (1.05, 0.82, 1.1)),
            ((-1.32, -0.88, -1.02), 1.34, 67, (1.15, 0.86, 0.95)),
            ((0.15, -1.25, 1.45), 1.25, 73, (1.12, 0.80, 1.0)),
            ((-0.25, 1.45, 0.35), 1.18, 89, (1.08, 0.78, 1.12)),
        )
    else:
        boulder_specs = (
            ((0.0, -0.85, 0.0), 1.72, 11, (1.18, 0.82, 1.05)),
            ((2.15, -1.45, 1.65), 1.25, 23, (1.15, 0.76, 1.0)),
            ((-2.30, -1.55, 1.45), 1.30, 31, (1.05, 0.80, 1.12)),
            ((1.85, -1.35, -2.05), 1.18, 47, (1.22, 0.74, 0.95)),
            ((-1.75, -1.45, -2.15), 1.24, 59, (1.08, 0.78, 1.1)),
            ((0.35, -1.65, 2.85), 1.15, 67, (1.16, 0.72, 1.05)),
            ((-0.55, -1.62, -2.75), 1.10, 73, (1.12, 0.75, 1.0)),
            ((3.10, -1.78, -0.35), 0.95, 89, (1.20, 0.70, 0.95)),
            ((-3.25, -1.72, -0.25), 1.02, 97, (1.10, 0.74, 1.08)),
            ((0.15, 0.35, 0.45), 1.22, 103, (1.05, 0.85, 1.02)),
        )
    for pos, rad, seed, sc in boulder_specs:
        _add_rock_loose_boulder(bag, pos, rad, seed, scale=sc)

    # 2. Open REAL-ROPE diamond cargo net (rope Ø0.30 m -> r=0.15 m, mesh ~1.8..2.2 m wide, knots at crossings!)
    n_mesh = 10
    net_r_eq = 3.22 if not burst else 3.48
    net_h_lo, net_h_hi = (-2.15, 2.25) if not burst else (-2.05, 1.15)
    for direction in (-1.0, 1.0):
        for m in range(n_mesh):
            a0 = m * (math.tau / n_mesh)
            pts = []
            for i in range(13):
                t = i / 12.0
                # Burst: open & splay upper net strands outward away from spilled boulders!
                if burst and t > 0.45:
                    u = (t - 0.45) / 0.55
                    lat = math.sin(math.pi * min(1.0, t * 0.72))
                    r = net_r_eq * (0.42 + 0.68 * lat) + 1.45 * (u ** 1.35)
                    y = net_h_lo + (net_h_hi - net_h_lo) * (0.45 + 0.25 * u) - 0.95 * (u ** 2.0)
                else:
                    lat = math.sin(math.pi * t)
                    r = max(0.75, net_r_eq * (0.30 + 0.70 * lat))
                    y = net_h_lo + (net_h_hi - net_h_lo) * t
                a = a0 + direction * t * (math.tau * 0.40)
                pts.append((math.sin(a) * r, y, math.cos(a) * r))
            _add_net_strand(bag, pts, rope_r=0.155, segs=7, col=C_HEMP if m % 2 == 0 else C_TAR)

    # Knots at the exact real rope crossings (t = 0.25, 0.50, 0.75 -> 2.0 m diamond openings!)
    for ti, t in enumerate((0.25, 0.50, 0.75)):
        if burst and ti == 2:
            continue
        lat = math.sin(math.pi * t)
        r = max(0.75, net_r_eq * (0.30 + 0.70 * lat)) + 0.04
        y = net_h_lo + (net_h_hi - net_h_lo) * t
        for m in range(n_mesh):
            a = m * (math.tau / n_mesh) + t * (math.tau * 0.40)
            bag.ico("tarred_rope", 0.27, subdiv=1, loc=g(math.sin(a) * r, y, math.cos(a) * r), color=C_HEMP_PALE)

    # Top gathering rope grommet + lifting iron shackle + scrap iron I-beams poking through net!
    bag.ring("tarred_rope", 0.62, 1.02, 0.36, segs=20, loc=g(0.0, 2.25 if not burst else 1.25, 0.0), color=C_HEMP)
    bag.ring("cast_bronze", 0.42, 0.78, 0.26, segs=18, loc=g(0.0, 2.75 if not burst else 1.75, 0.0),
             rot=(math.pi * 0.5, 0.0, 0.0), color=C_IRON_LT)
    for k in range(3):
        a = k * (math.tau / 3.0) + 0.4
        bag.beam("cast_bronze",
                 g(math.sin(a) * 0.8, -0.5 if not burst else -1.6, math.cos(a) * 0.8),
                 g(math.sin(a) * (3.75 if not burst else 4.25), 1.35 if not burst else -0.5, math.cos(a) * (3.75 if not burst else 4.25)),
                 0.36, h=0.22, color=C_RUST if k == 0 else C_IRON_LT)

    # Separate waist `Band` node (Ø7.0 m mid-height ring; snapped & sprung open on burst!)
    segs = 28
    r_in, r_out, h = 3.38, 3.72, 0.54
    a0, a1 = (0.45, math.tau - 0.45) if burst else (0.0, math.tau)
    closed = not burst
    steps = segs if closed else segs + 1
    ib, ob, it, ot = [], [], [], []
    for s in range(steps):
        frac = s / float(segs)
        a = a0 + (a1 - a0) * frac
        flare = (0.85 * (1.0 - min(frac, 1.0 - frac) / 0.20) ** 1.3) if (burst and min(frac, 1.0 - frac) < 0.20) else 0.0
        ca, sa = math.cos(a), math.sin(a)
        ib.append(band.bm.verts.new(g(ca * (r_in + flare), -h * 0.5, sa * (r_in + flare))))
        ob.append(band.bm.verts.new(g(ca * (r_out + flare), -h * 0.5, sa * (r_out + flare))))
        it.append(band.bm.verts.new(g(ca * (r_in + flare), h * 0.5, sa * (r_in + flare))))
        ot.append(band.bm.verts.new(g(ca * (r_out + flare), h * 0.5, sa * (r_out + flare))))
    for s in range(segs):
        ns = (s + 1) % segs if closed else s + 1
        f_bot = band.bm.faces.new((ib[ns], ib[s], ob[s], ob[ns]))
        f_top = band.bm.faces.new((it[s], ot[s], ot[ns], it[ns]))
        f_in = band.bm.faces.new((ib[s], ib[ns], it[ns], it[s]))
        f_out = band.bm.faces.new((ob[ns], ob[s], ot[s], ot[ns]))
        band.paint([f_bot, f_top, f_in, f_out], "cast_bronze", C_RUST if not burst else C_IRON_WORN)
        f_in.smooth = True
        f_out.smooth = True
    if not closed:
        band.paint([
            band.bm.faces.new((ib[0], it[0], ot[0], ob[0])),
            band.bm.faces.new((ob[-1], ot[-1], it[-1], ib[-1])),
        ], "cast_bronze", C_IRON_WORN)

    bmesh.ops.recalc_face_normals(bag.bm, faces=bag.bm.faces[:])
    bmesh.ops.recalc_face_normals(band.bm, faces=band.bm.faces[:])
    rock_mat = _make_world_rock_loose_material()
    bag_obj = bag.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    for slot in bag_obj.material_slots:
        if slot.name == "world_rock_loose":
            slot.material = rock_mat
    band.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    _export_w3_iw(root, name, max_tris=12000)


def build_eye_ring(outer_d):
    """64-segment forged iron eye ring, normal along +Z, bright wear inside throat."""
    _setup_slots()
    name = f"iw_eye_ring_{outer_d}"
    root = common.empty(f"IWEyeRing{outer_d}")
    part = Part("EyeRing")

    r_out = outer_d * 0.5
    thick = 1.50
    r_in = r_out - thick
    depth = 1.45
    segs = 64
    ib, ob, it, ot = [], [], [], []
    for s in range(segs):
        a = s * (math.tau / segs)
        # Subtle organic hand-forged variation smooth across high segment count
        jit = 0.05 * math.sin(a * 5.0 + outer_d) + 0.03 * math.cos(a * 9.0)
        ro = r_out + jit
        ri = r_in + jit * 0.55
        ca, sa = math.cos(a), math.sin(a)
        ib.append(part.bm.verts.new(g(ca * ri, sa * ri, -depth * 0.5)))
        ob.append(part.bm.verts.new(g(ca * ro, sa * ro, -depth * 0.5)))
        it.append(part.bm.verts.new(g(ca * ri, sa * ri, depth * 0.5)))
        ot.append(part.bm.verts.new(g(ca * ro, sa * ro, depth * 0.5)))
    for s in range(segs):
        ns = (s + 1) % segs
        a = s * (math.tau / segs)
        rust_w = 0.12 + 0.20 * max(0.0, -math.sin(a)) * (0.5 + 0.5 * math.sin(a * 7.0))
        part.paint([part.bm.faces.new((ib[ns], ib[s], ob[s], ob[ns])),
                    part.bm.faces.new((it[s], ot[s], ot[ns], it[ns]))],
                   "cast_bronze", mix3(C_IRON, C_RUST, rust_w))
        f_in = part.bm.faces.new((ib[s], ib[ns], it[ns], it[s]))
        f_out = part.bm.faces.new((ob[ns], ob[s], ot[s], ot[ns]))
        part.paint([f_in], "cast_bronze", C_IRON_WORN)
        part.paint([f_out], "cast_bronze", C_IRON_LT)
        f_in.smooth = True
        f_out.smooth = True

    # Riveted lap-joint forged gusset plates (beveled!)
    for k in range(4):
        a = k * (math.pi * 0.5) + math.pi * 0.25
        ca, sa = math.cos(a), math.sin(a)
        sub = bmesh.new()
        bmesh.ops.create_cube(sub, size=1.0, matrix=Matrix.Diagonal((1.75, depth + 0.30, 2.05, 1.0)))
        bmesh.ops.bevel(sub, geom=list(sub.edges), offset=0.12, segments=1, affect="EDGES", clamp_overlap=True)
        xf = Matrix.Translation(g(ca * (r_out - 0.55), sa * (r_out - 0.55), 0.0)) @ Matrix.Rotation(a, 4, "Y")
        vmap = {v: part.bm.verts.new(xf @ v.co) for v in sub.verts}
        part.paint([part.bm.faces.new([vmap[v] for v in f.verts]) for f in sub.faces], "cast_bronze", C_IRON_LT)
        sub.free()

    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    part.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    _export_w3_iw(root, name, max_tris=2000)


if __name__ == "__main__":
    build_tie()
    build_whip()
    build_ballast(burst=False)
    build_ballast(burst=True)
    for d in (26, 22, 18):
        build_eye_ring(d)
