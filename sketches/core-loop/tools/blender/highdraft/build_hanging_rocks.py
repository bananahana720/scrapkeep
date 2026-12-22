"""Build World 3 (Highdraft) Zhangjiajie / Meteora jointed sandstone pillars,
broad split blocks, pillar groups, sky mesas, island slab keels, Shiprock dike,
and balanced hoodoo.

Two scales of truth:
  1. Two vertical joint sets ~80 degrees apart (4-15 m spacing), fractured and
     chamfered so slabs read like broken rock towers rather than boxes.
     Whole slab corners/tiers shed off cleanly at bed joints as you go up,
     leaving stepped buttresses, shoulders, and flat-bottomed overhangs.
  2. Horizontal beds copied verbatim from src/core/rock_beds.gd (PERIOD 48 m):
     hard beds jut out 0.3-1.5 m, soft beds recede into dark ledges.

Material contract:
  - Single material slot named `world_rock` (zero textures).
  - Exactly ONE vertex color layer (`COLOR_0`):
      R = dust / soil / moss on upward ledges & flat crowns
      G = wet / damp undersides & vertical seep streaks
      B = old dark varnish (0.0 on fresh niche breaks / flat undersides)
  - Foot datum at Y = 0 in Godot (Z = 0 in Blender); root buried below 0.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/highdraft/build_hanging_rocks.py -- [--milestone]
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
SKETCH_ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
OUT_DIR = os.path.join(SKETCH_ROOT, "assets", "models", "highdraft")

# Copied verbatim from sketches/core-loop/src/core/rock_beds.gd
ROCK_BED_PERIOD = 48.0
ROCK_BEDS = [
    (0.0, 3.4, 0.52),
    (3.4, 1.1, 0.18),
    (4.5, 8.3, 0.86),
    (12.8, 1.2, 0.24),
    (14.0, 3.6, 0.61),
    (17.6, 2.4, 0.39),
    (20.0, 0.9, 0.14),
    (20.9, 10.5, 0.92),
    (31.4, 1.4, 0.27),
    (32.8, 3.2, 0.68),
    (36.0, 1.0, 0.19),
    (37.0, 6.8, 0.79),
    (43.8, 3.1, 0.48),
    (46.9, 1.1, 0.15),
]

JOINT_ANGLE = math.radians(80.0)
J1 = Vector((1.0, 0.0))
J2 = Vector((math.cos(JOINT_ANGLE), math.sin(JOINT_ANGLE)))


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _hash3(x, y, z):
    n = math.sin(x * 127.1 + y * 311.7 + z * 74.7) * 43758.5453123
    return n - math.floor(n)


def _noise3(x, y, z):
    ix, iy, iz = math.floor(x), math.floor(y), math.floor(z)
    fx, fy, fz = x - ix, y - iy, z - iz
    ux = fx * fx * (3.0 - 2.0 * fx)
    uy = fy * fy * (3.0 - 2.0 * fy)
    uz = fz * fz * (3.0 - 2.0 * fz)
    c000 = _hash3(ix, iy, iz)
    c100 = _hash3(ix + 1, iy, iz)
    c010 = _hash3(ix, iy + 1, iz)
    c110 = _hash3(ix + 1, iy + 1, iz)
    c001 = _hash3(ix, iy, iz + 1)
    c101 = _hash3(ix + 1, iy, iz + 1)
    c011 = _hash3(ix, iy + 1, iz + 1)
    c111 = _hash3(ix + 1, iy + 1, iz + 1)
    x00 = c000 + (c100 - c000) * ux
    x10 = c010 + (c110 - c010) * ux
    x01 = c001 + (c101 - c001) * ux
    x11 = c011 + (c111 - c011) * ux
    y0 = x00 + (x10 - x00) * uy
    y1 = x01 + (x11 - x01) * uy
    return y0 + (y1 - y0) * uz


def _fbm3(x, y, z, octaves=3):
    val = 0.0
    amp = 0.55
    freq = 1.0
    for _ in range(octaves):
        val += (_noise3(x * freq, y * freq, z * freq) - 0.5) * 2.0 * amp
        freq *= 2.07
        amp *= 0.48
    return val


def sample_bed(z_world):
    """Return (hardness, bed_index, under_hard_lip, dist_to_joint)."""
    h = z_world % ROCK_BED_PERIOD
    idx = 0
    for i in range(len(ROCK_BEDS) - 1, -1, -1):
        if h >= ROCK_BEDS[i][0]:
            idx = i
            break
    start, thick, hard = ROCK_BEDS[idx]
    dist_lo = h - start
    dist_hi = (start + thick) - h
    next_hard = ROCK_BEDS[(idx + 1) % len(ROCK_BEDS)][2]
    under_lip = hard < 0.38 and next_hard >= 0.65 and dist_hi < 1.35
    return hard, idx, under_lip, min(dist_lo, dist_hi)


def bed_z_levels(z_min, z_max, min_step=2.6, max_step=8.5, detail=1.0):
    """Vertical rings locked to RockBeds.ROWS transitions + fine intermediate rings for craggy fracture."""
    zs = [z_min]
    base_p = math.floor(z_min / ROCK_BED_PERIOD) * ROCK_BED_PERIOD
    raw = []
    p = base_p
    while p <= z_max + ROCK_BED_PERIOD:
        for start, thick, _hard in ROCK_BEDS:
            z0 = p + start
            if z_min + 0.8 < z0 < z_max - 0.8:
                raw.append(z0)
            if detail >= 0.8 and thick >= 4.0:
                n_sub = max(1, int(thick / max_step))
                for k in range(1, n_sub):
                    raw.append(z0 + thick * (k / n_sub))
            elif detail >= 0.4 and thick >= 8.0:
                raw.append(z0 + thick * 0.5)
        p += ROCK_BED_PERIOD
    raw.sort()
    for z in raw:
        if z_min + 0.8 < z < z_max - 0.8 and (z - zs[-1]) >= min_step:
            zs.append(z)
    if z_max - zs[-1] > 1.0:
        zs.append(z_max)
    else:
        zs[-1] = z_max
    return zs


def _fractured_joint_polygon(u0, u1, v0, v1, seed, seg_len=5.8, max_segs=5):
    """Create a chamfered/stepped sandstone slab polygon aligned to J1/J2 joints.
    Corners are chipped/stepped asymmetrically along the joint axes so columns
    read as naturally cleaved stone rather than clean extruded rectangles."""
    rng = random.Random(seed)
    w = u1 - u0
    d = v1 - v0
    # Slight random corner chamfers (10-24% of slab width) along the two joint sets
    ch = [rng.uniform(0.08, 0.24) * min(w, d) for _ in range(4)]
    corners = [
        (u0 + ch[0], v0),
        (u1 - ch[1], v0),
        (u1, v0 + ch[1] * 0.9),
        (u1, v1 - ch[2] * 0.9),
        (u1 - ch[2], v1),
        (u0 + ch[3], v1),
        (u0, v1 - ch[3] * 0.9),
        (u0, v0 + ch[0] * 0.9),
    ]
    pts = []
    n_c = len(corners)
    for i in range(n_c):
        a = Vector(corners[i])
        b = Vector(corners[(i + 1) % n_c])
        edge = b - a
        elen = edge.length
        if elen < 1e-3:
            continue
        segs = 1 if elen < seg_len * 1.1 else max(1, min(max_segs, int(round(elen / seg_len))))
        # Outward normal in (u, v) for CCW polygon
        out_uv = Vector((edge.y, -edge.x)).normalized()
        face_id = i // 2  # 0..3 cardinal joint faces
        for s in range(segs):
            t = s / segs
            p = a.lerp(b, t)
            pts.append((p.x, p.y, out_uv.x, out_uv.y, face_id, (s + 0.5) / segs))
    return pts


def _add_zhangjiajie_slab(
    bm,
    fresh_layer,
    u0,
    u1,
    v0,
    v1,
    z_bot,
    z_top,
    seed,
    bed_phase=0.0,
    detail=1.0,
    lean_u=0.0,
    lean_v=0.0,
    flare_foot=0.32,
    taper_top=0.14,
    min_step=None,
    max_step=None,
):
    """Build one craggy, stepped, vertically jointed sandstone tower slab.
    Uses RockBeds.ROWS for crisp horizontal ledges, organic tier-stepping where
    blocks shed at bed planes, deep rectangular block-fall niches with flat
    undersides, and strong angular rock fracture across vertical walls."""
    rng = random.Random(seed)
    seg_len = 5.4 if detail >= 0.8 else (12.0 if detail >= 0.4 else 28.0)
    max_segs = 4 if detail >= 0.8 else (2 if detail >= 0.4 else 1)
    if min_step is None:
        min_step = 3.2 if detail >= 0.8 else (10.0 if detail >= 0.4 else 32.0)
    if max_step is None:
        max_step = 7.5 if detail >= 0.8 else (16.0 if detail >= 0.4 else 42.0)

    perim = _fractured_joint_polygon(u0, u1, v0, v1, seed, seg_len=seg_len, max_segs=max_segs)
    n_p = len(perim)
    zs = bed_z_levels(z_bot, z_top, min_step=min_step, max_step=max_step, detail=detail)

    cu = (u0 + u1) * 0.5
    cv = (v0 + v1) * 0.5
    w = max(4.0, u1 - u0)
    d = max(4.0, v1 - v0)
    min_wd = min(w, d)

    # Whole-side block-shedding steps along the height (creates real Zhangjiajie stepped shoulders!)
    steps = []
    if detail >= 0.4:
        for side in range(4):
            # Each face can step back at 1-2 bed elevations above z=35%
            for _ in range(rng.randint(1, 2)):
                sz = rng.uniform(z_bot + (z_top - z_bot) * 0.30, z_top - 18.0)
                depth = rng.uniform(0.06, 0.22) * min_wd
                steps.append((side, sz, depth))

    # Crisp rectangular block-fall niches with flat horizontal undersides
    niches = []
    if detail >= 0.45:
        for _ in range(rng.randint(2, 4) if detail >= 0.8 else 1):
            side = rng.randint(0, 3)
            fa = rng.uniform(0.0, 0.45)
            fb = min(1.0, fa + rng.uniform(0.32, 0.62))
            za = rng.uniform(z_bot + 32.0, max(z_bot + 38.0, z_top - 30.0))
            zb = min(z_top - 12.0, za + rng.uniform(7.0, 18.0))
            depth = rng.uniform(1.4, 3.8) * min(1.0, min_wd / 16.0)
            niches.append((side, fa, fb, za, zb, depth))

    # Random vertical joint slot recesses on 1-2 faces
    flutes = [(rng.uniform(0.0, 1.0), rng.uniform(0.14, 0.28), rng.uniform(0.9, 2.6)) for _ in range(2)]

    rings = []
    meta = []
    for iz, z in enumerate(zs):
        t = (z - z_bot) / max(1.0, z_top - z_bot)
        hard, b_idx, under_lip, _dj = sample_bed(z + bed_phase)
        # Hard beds jut out 0.3-1.4 m (subtle & varied by face, NOT uniform accordion!)
        bed_out = (hard - 0.50) * 1.95
        if under_lip:
            bed_out -= 0.78

        # Realistic flared talus/buttress foot & mild upper taper toward square crown
        foot_flare = flare_foot * max(0.0, (0.34 - t) / 0.34) ** 1.75
        scale_t = 1.0 + foot_flare - taper_top * (t ** 1.15)
        shift_u = lean_u * (t ** 1.25)
        shift_v = lean_v * (t ** 1.25)

        ring = []
        fresh_flags = []
        for ip, (pu, pv, nu, nv, face_id, frac) in enumerate(perim):
            u = cu + (pu - cu) * scale_t + shift_u
            v = cv + (pv - cv) * scale_t + shift_v

            # Side block-shedding step above elevation sz
            shed = 0.0
            for s_face, sz, s_depth in steps:
                if s_face == face_id and z > sz:
                    shed += s_depth

            # Block-fall niche carving with crisp flat underside
            in_niche = False
            niche_cut = 0.0
            for ns, fa, fb, za, zb, nd in niches:
                if ns == face_id and fa <= frac <= fb and za <= z <= zb:
                    niche_cut = max(niche_cut, nd)
                    in_niche = True

            # Irregular vertical joint groove (only partially continuous across beds!)
            groove = 0.0
            if detail >= 0.6:
                for gf, gw, gd in flutes:
                    dist = abs(frac - gf)
                    if dist < gw * 0.5 and (b_idx % 3 != 0):
                        groove = max(groove, gd * (1.0 - dist / (gw * 0.5)) * 0.65)

            # Strong 3D sandstone crag displacement so vertical lines never look extruded
            world_approx = J1 * u + J2 * v
            crag_scale = 0.075 * min_wd if detail >= 0.8 else (0.045 * min_wd if detail >= 0.4 else 0.025 * min_wd)
            crag = _fbm3(world_approx.x * 0.065 + seed * 0.7, world_approx.y * 0.065, z * 0.032, octaves=3)
            bed_var = 0.65 + 0.70 * _noise3(world_approx.x * 0.04, world_approx.y * 0.04, b_idx * 0.7 + seed)
            fine = _noise3(world_approx.x * 0.16, world_approx.y * 0.16, z * 0.11) - 0.5 if detail >= 0.8 else 0.0

            disp = bed_out * bed_var + crag * crag_scale + fine * 1.15 - shed - niche_cut - groove
            u += nu * disp
            v += nv * disp

            zz = z
            if iz == len(zs) - 1:
                # Uneven stepped flat-bed crown (NO cone, NO pancake!)
                zz += _fbm3(world_approx.x * 0.05 + seed, world_approx.y * 0.05, 3.1, 2) * 3.8
            xy = J1 * u + J2 * v
            ring.append(bm.verts.new((xy.x, xy.y, zz)))
            fresh_flags.append(in_niche or (under_lip and hard < 0.35))
        rings.append(ring)
        meta.append(fresh_flags)

    # Compute slab-local signed volume & enforce outward winding BEFORE combining slabs (avoids L33).
    created_faces = []
    # Side walls
    for iz in range(len(rings) - 1):
        r0, r1 = rings[iz], rings[iz + 1]
        nf0, nf1 = meta[iz], meta[iz + 1]
        for ip in range(n_p):
            np = (ip + 1) % n_p
            f = bm.faces.new((r0[ip], r0[np], r1[np], r1[ip]))
            f[fresh_layer] = 1 if (nf0[ip] and nf1[ip]) else 0
            created_faces.append(f)

    # Flat craggy crown cap
    top_ring = rings[-1]
    c_top = sum((v.co for v in top_ring), Vector((0, 0, 0))) / n_p
    c_top.z += rng.uniform(0.5, 2.2)
    tv = bm.verts.new(c_top)
    for ip in range(n_p):
        np = (ip + 1) % n_p
        f = bm.faces.new((top_ring[ip], top_ring[np], tv))
        f[fresh_layer] = 0
        created_faces.append(f)

    # Closed bottom cap below cloud sea
    bot_ring = rings[0]
    c_bot = sum((v.co for v in bot_ring), Vector((0, 0, 0))) / n_p
    bv = bm.verts.new(c_bot)
    for ip in range(n_p):
        np = (ip + 1) % n_p
        f = bm.faces.new((bot_ring[np], bot_ring[ip], bv))
        f[fresh_layer] = 0
        created_faces.append(f)

    bmesh.ops.recalc_face_normals(bm, faces=created_faces)
    # Verify positive signed volume relative to slab center.
    cen = Vector((cu, cv, 0.5 * (z_bot + z_top)))
    vol = 0.0
    for f in created_faces:
        vs = f.verts
        p0 = vs[0].co - cen
        for k in range(1, len(vs) - 1):
            p1 = vs[k].co - cen
            p2 = vs[k + 1].co - cen
            vol += p0.dot(p1.cross(p2))
    if vol < 0.0:
        bmesh.ops.reverse_faces(bm, faces=created_faces)


def _ensure_world_rock_mat():
    mat = bpy.data.materials.get("world_rock")
    if mat is None:
        mat = bpy.data.materials.new("world_rock")
        mat.use_nodes = True
        nt = mat.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        bsdf.inputs["Roughness"].default_value = 0.90
        vc = nt.nodes.new("ShaderNodeVertexColor")
        vc.layer_name = "Color"
        nt.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def _paint_and_finalize(bm, stem, seed=1, z_bot=-24.0, z_top=240.0, crease_deg=40.0):
    """Triangulate, crease-split for crisp rock facets, paint smooth noise-based COLOR_0 ONLY."""
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    # Normals were already oriented outward per slab; do not recalc globally across overlapping slabs.

    bm.edges.ensure_lookup_table()
    sharp_edges = [
        e for e in bm.edges
        if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > math.radians(crease_deg)
    ]
    if sharp_edges:
        bmesh.ops.split_edges(bm, edges=sharp_edges)

    me = bpy.data.meshes.new(stem)
    bm.to_mesh(me)
    bm.free()

    while len(me.color_attributes) > 0:
        me.color_attributes.remove(me.color_attributes[0])
    ca = me.color_attributes.new(name="Color", type="BYTE_COLOR", domain="CORNER")

    attr_fresh = me.attributes.get("fresh")
    z_span = max(1.0, z_top - z_bot)

    for pi, p in enumerate(me.polygons):
        p.use_smooth = True
        n = p.normal
        cen = p.center
        zn = max(0.0, min(1.0, (cen.z - z_bot) / z_span))
        is_fresh = bool(attr_fresh.data[pi].value) if attr_fresh is not None else False
        up_ness = max(0.0, n.z)
        down_ness = max(0.0, -n.z)

        # R = dust/moss/soil on upward-facing ledges and crowns
        r = max(0.0, min(1.0, (up_ness - 0.30) / 0.52))
        if zn > 0.88 and up_ness > 0.45:
            r = max(r, 0.85)
        # Moss stains clinging gently to upper rough shelves
        if zn > 0.50 and up_ness > 0.20:
            r = max(r, 0.38 * max(0.0, _noise3(cen.x * 0.06, cen.y * 0.06, cen.z * 0.05)))

        # G = wet/damp undersides, base cloud dampness, and irregular water seepage
        foot_wet = max(0.0, 1.0 - max(0.0, cen.z) / 68.0) * 0.58
        seep = max(0.0, _fbm3(cen.x * 0.055 + seed, cen.y * 0.055, cen.z * 0.008, 2))
        g = max(0.0, min(1.0, foot_wet + down_ness * 0.42 + seep * 0.48 * (1.0 - up_ness)))

        # B = old dark desert varnish / weathered rock; 0.0 on fresh breaks and flat undersides!
        if is_fresh or down_ness > 0.42:
            b = 0.05
        elif up_ness > 0.65:
            b = 0.14
        else:
            v_broad = _fbm3(cen.x * 0.032 + seed * 0.4, cen.y * 0.032, cen.z * 0.011, 3)
            v_fine = _noise3(cen.x * 0.11, cen.y * 0.11, cen.z * 0.03)
            b = max(0.18, min(0.92, 0.50 + 0.38 * v_broad + 0.18 * (v_fine - 0.5)))

        col = (r, g, b, 1.0)
        for li in p.loop_indices:
            ca.data[li].color = col

    if me.attributes.get("fresh") is not None:
        me.attributes.remove(me.attributes["fresh"])

    obj = bpy.data.objects.new(stem, me)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.clear()
    obj.data.materials.append(_ensure_world_rock_mat())
    obj.data.update()
    return obj


def _export_glb(obj, stem, out_dir=OUT_DIR):
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, f"{stem}.glb")
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_normals=True,
        export_texcoords=False,
        export_attributes=True,
        export_vertex_color="MATERIAL",
        export_extras=False,
        export_animations=False,
        export_cameras=False,
        export_lights=False,
    )
    tris = sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)
    verts = len(obj.data.vertices)
    print(f"HR_EXPORT {stem}: {tris} tris, {verts} verts ({os.path.getsize(path)} bytes)")
    assert tris <= 8000, f"{stem} exceeded landform tri cap: {tris} > 8000"
    assert verts <= 24000, f"{stem} exceeded landform vert cap: {verts} > 24000"


def _build_and_export_slabs(stem, slabs, seed, bed_phase=0.0, z_bot=-24.0, crease_deg=40.0):
    z_top_max = max(s[4] for s in slabs)
    for suf, detail in (("", 1.0), ("_mid", 0.55), ("_far", 0.2)):
        reset_scene()
        bm = bmesh.new()
        fl = bm.faces.layers.int.new("fresh")
        for i, row in enumerate(slabs):
            u0, u1, v0, v1, zt, lu, lv = row[:7]
            flare = row[7] if len(row) > 7 else 0.34
            taper = row[8] if len(row) > 8 else 0.14
            _add_zhangjiajie_slab(
                bm, fl, u0, u1, v0, v1, z_bot, zt,
                seed=seed + i * 53,
                bed_phase=bed_phase + (i % 3) * 1.4,
                detail=detail,
                lean_u=lu,
                lean_v=lv,
                flare_foot=flare,
                taper_top=taper,
            )
        obj = _paint_and_finalize(bm, f"{stem}{suf}", seed=seed, z_bot=z_bot, z_top=z_top_max, crease_deg=crease_deg)
        _export_glb(obj, f"{stem}{suf}")


def build_pillar_a():
    # Slender Zhangjiajie tower (~36 m thick, 232 m tall) with stepped shoulder buttresses
    slabs = [
        (-13.0, 12.5, -12.0, 12.0, 232.0, 3.0, -1.8, 0.36, 0.16),
        (-22.5, -6.5, -8.5, 13.0, 178.0, -1.5, 1.4, 0.42, 0.22),
        (5.5, 20.5, -14.5, 6.5, 148.0, 2.0, -2.2, 0.44, 0.24),
        (-6.0, 12.0, 7.5, 21.5, 118.0, 0.8, 2.5, 0.48, 0.28),
    ]
    _build_and_export_slabs("hr_pillar_a", slabs, seed=101, bed_phase=4.0)


def build_pillar_b():
    slabs = [
        (-10.5, 10.5, -11.0, 10.5, 256.0, -2.8, 2.0, 0.38, 0.18),
        (-17.5, -3.0, 1.5, 16.5, 196.0, -2.0, 1.2, 0.42, 0.24),
        (3.5, 17.5, -15.5, -1.0, 164.0, 2.4, -1.8, 0.45, 0.26),
    ]
    _build_and_export_slabs("hr_pillar_b", slabs, seed=202, bed_phase=16.5)


def build_pillar_c():
    slabs = [
        (-16.0, 14.0, -14.0, 13.0, 208.0, 1.4, 2.2, 0.34, 0.14),
        (8.0, 24.5, -6.5, 15.0, 176.0, 2.6, 1.0, 0.40, 0.20),
        (-23.0, -9.0, -17.5, 3.0, 148.0, -1.8, -1.4, 0.44, 0.24),
        (-9.0, 11.0, -22.5, -10.0, 122.0, 0.6, -2.4, 0.46, 0.26),
    ]
    _build_and_export_slabs("hr_pillar_c", slabs, seed=303, bed_phase=29.0)


def build_pillar_d():
    slabs = [
        (-9.5, 9.5, -14.0, 14.0, 244.0, 4.5, -1.4, 0.38, 0.18),
        (-18.0, -6.0, -9.5, 8.0, 186.0, 3.0, 0.8, 0.42, 0.22),
        (3.5, 16.0, 1.0, 17.5, 154.0, 2.0, 2.0, 0.46, 0.25),
    ]
    _build_and_export_slabs("hr_pillar_d", slabs, seed=404, bed_phase=38.0)


def build_block_a():
    # Broad sandstone block (~122 m wide, 186 m tall) split by deep joint clefts into stepped towers
    slabs = [
        (-56.0, -18.0, -28.0, 24.0, 178.0, -1.6, 1.0, 0.32, 0.14),
        (-14.0, 20.0, -32.0, 28.0, 188.0, 0.6, -0.6, 0.28, 0.12),
        (24.0, 60.0, -24.0, 30.0, 168.0, 2.2, 1.2, 0.34, 0.16),
        (-38.0, -4.0, 18.0, 44.0, 142.0, -1.0, 1.8, 0.38, 0.20),
        (6.0, 40.0, -46.0, -18.0, 134.0, 1.1, -1.6, 0.40, 0.22),
    ]
    _build_and_export_slabs("hr_block_a", slabs, seed=505, bed_phase=8.0)


def build_block_b():
    slabs = [
        (-66.0, -26.0, -30.0, 24.0, 188.0, -1.8, -0.8, 0.32, 0.14),
        (-22.0, 16.0, -36.0, 30.0, 194.0, 0.4, 1.0, 0.28, 0.12),
        (20.0, 62.0, -26.0, 34.0, 174.0, 1.8, 0.6, 0.34, 0.16),
        (-50.0, -8.0, 22.0, 48.0, 152.0, -1.2, 1.8, 0.38, 0.20),
        (24.0, 66.0, -48.0, -18.0, 138.0, 2.0, -1.6, 0.40, 0.22),
    ]
    _build_and_export_slabs("hr_block_b", slabs, seed=606, bed_phase=22.0)


def build_block_c():
    slabs = [
        (-48.0, -10.0, -28.0, 24.0, 168.0, -1.0, 1.4, 0.32, 0.14),
        (-6.0, 32.0, -24.0, 30.0, 160.0, 1.4, -0.8, 0.30, 0.12),
        (24.0, 50.0, -16.0, 22.0, 136.0, 1.8, 0.8, 0.36, 0.18),
        (-30.0, 14.0, -42.0, -18.0, 128.0, -0.6, -1.6, 0.38, 0.20),
    ]
    _build_and_export_slabs("hr_block_c", slabs, seed=707, bed_phase=34.0)


def build_group_a():
    # 4 tall Zhangjiajie pillars from one deep submerged mountain ridge (NO box tray above 0!)
    slabs = [
        (-54.0, 52.0, -34.0, 34.0, 6.0, 0.0, 0.0, 0.45, 0.30),       # submerged saddle root
        (-46.0, -22.0, -15.0, 13.0, 228.0, -2.5, 1.2, 0.44, 0.18),
        (-13.0, 11.0, -20.0, 11.0, 254.0, 1.2, -1.8, 0.42, 0.16),
        (20.0, 44.0, -9.0, 19.0, 206.0, 2.6, 1.4, 0.46, 0.20),
        (2.0, 24.0, 16.0, 35.0, 174.0, -1.0, 2.4, 0.48, 0.22),
    ]
    _build_and_export_slabs("hr_group_a", slabs, seed=808, bed_phase=11.0)


def build_group_b():
    slabs = [
        (-60.0, 58.0, -40.0, 38.0, 4.0, 0.0, 0.0, 0.45, 0.30),
        (-52.0, -30.0, -10.0, 12.0, 218.0, -2.4, -1.0, 0.44, 0.18),
        (-22.0, -1.0, -28.0, -6.0, 244.0, -0.8, -2.2, 0.42, 0.16),
        (8.0, 28.0, -13.0, 9.0, 262.0, 1.6, 0.8, 0.42, 0.16),
        (36.0, 55.0, -24.0, -2.0, 192.0, 2.8, -1.4, 0.46, 0.20),
        (-16.0, 7.0, 15.0, 34.0, 182.0, 0.5, 2.6, 0.48, 0.22),
    ]
    _build_and_export_slabs("hr_group_b", slabs, seed=909, bed_phase=27.0)


def _export_glb_uv(obj, stem, out_dir=OUT_DIR, max_tris=8000, max_verts=24000):
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, f"{stem}.glb")
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_normals=True,
        export_texcoords=True,
        export_attributes=True,
        export_vertex_color="MATERIAL",
        export_extras=False,
        export_animations=False,
        export_cameras=False,
        export_lights=False,
    )
    tris = sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)
    verts = len(obj.data.vertices)
    print(f"HR_EXPORT {stem}: {tris} tris, {verts} verts ({os.path.getsize(path)} bytes)")
    assert tris <= max_tris, f"{stem} exceeded tri cap: {tris} > {max_tris}"
    assert verts <= max_verts, f"{stem} exceeded vert cap: {verts} > {max_verts}"


def build_sky_mesa():
    """Replace floating cone sky_mesa.glb with a distant flat-topped jointed sandstone monolith (<=950 tris)."""
    reset_scene()
    bm = bmesh.new()
    fl = bm.faces.layers.int.new("fresh")
    slabs = [
        (-22.0, 22.0, -16.0, 16.0, 48.0, 1.5, -1.0, 0.28, 0.14),
        (-30.0, -10.0, -12.0, 14.0, 38.0, -1.0, 0.8, 0.34, 0.18),
        (10.0, 28.0, -14.0, 10.0, 32.0, 1.2, -0.8, 0.36, 0.20),
    ]
    for i, (u0, u1, v0, v1, zt, lu, lv, flare, taper) in enumerate(slabs):
        _add_zhangjiajie_slab(
            bm, fl, u0, u1, v0, v1, -6.0, zt,
            seed=1200 + i * 41, bed_phase=6.0, detail=0.62,
            lean_u=lu, lean_v=lv, flare_foot=flare, taper_top=taper,
            min_step=8.5, max_step=14.0,
        )
    obj = _paint_and_finalize(bm, "MesaHull", seed=1200, z_bot=-6.0, z_top=48.0, crease_deg=44.0)
    # Keep object and mesh named MesaHull for arena_mind_dress.gd and highdraft_scenery.gd
    obj.name = "MesaHull"
    obj.data.name = "MesaHull"
    _export_glb(obj, "sky_mesa", max_tris=1400) if False else None
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, "sky_mesa.glb")
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True, export_yup=True,
        export_apply=True, export_materials="EXPORT", export_normals=True,
        export_texcoords=False, export_attributes=True, export_vertex_color="MATERIAL",
        export_extras=False, export_animations=False, export_cameras=False, export_lights=False,
    )
    tris = sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)
    verts = len(obj.data.vertices)
    print(f"HR_EXPORT sky_mesa: {tris} tris, {verts} verts ({os.path.getsize(path)} bytes)")
    assert tris <= 1500 and verts <= 3000, f"sky_mesa exceeded scenery cap: {tris}T / {verts}V"


def _build_island_slab(stem, radius, depth=9.0, segs_a=36, seed=1):
    """Build a torn-off sandstone mountain slab keel matching highdraft_scenery.gd::_island_mesh.
    Top flat disc at Z=0 (exact radius), skirt rim down to -1.3 for net stitching,
    jointed flat-bedded torn slab keel underneath down to -depth (NO spikes!)."""
    reset_scene()
    rng = random.Random(seed)
    bm = bmesh.new()

    # Concentric top rings at Z = 0 so _island_mesh hugs terrain height cleanly
    top_center = bm.verts.new((0.0, 0.0, 0.0))
    ring_inner = []
    ring_rim = []
    for ia in range(segs_a):
        ang = (ia / segs_a) * math.tau
        ca, sa = math.cos(ang), math.sin(ang)
        ring_inner.append(bm.verts.new((ca * radius * 0.55, sa * radius * 0.55, 0.0)))
        ring_rim.append(bm.verts.new((ca * radius, sa * radius, 0.0)))

    for ia in range(segs_a):
        na = (ia + 1) % segs_a
        bm.faces.new((top_center, ring_inner[ia], ring_inner[na]))
        bm.faces.new((ring_inner[ia], ring_rim[ia], ring_rim[na], ring_inner[na]))

    # Skirt & stepped jointed slab keel below Z = 0 (NO inverted cone spike!)
    z_levels = [-0.65, -1.26, -2.10, -2.95, -3.90, -4.85, -5.80, -6.70, -7.55, -8.20, -depth]
    r_fracs = [1.015, 0.99, 0.96, 0.92, 0.89, 0.83, 0.77, 0.69, 0.60, 0.50, 0.42]
    prev_ring = ring_rim
    for lz, rf in zip(z_levels, r_fracs):
        hard, _bi, _ul, _dj = sample_bed(abs(lz) * 2.8 + seed)
        bed_step = (hard - 0.5) * 1.35 if lz < -1.35 else 0.0
        cur_ring = []
        for ia in range(segs_a):
            ang = (ia / segs_a) * math.tau
            # Crisp joint-facet break-outs below the rim (never round bowl, never sharp spike!)
            facet = 0.0
            if lz < -1.35:
                joint_wave = abs(math.cos(ang * 3.0 + seed * 0.7)) * 0.55 + abs(math.sin(ang * 5.0 - seed)) * 0.45
                facet = (joint_wave - 0.5) * 1.85 + _fbm3(math.cos(ang) * 2.4 + seed, math.sin(ang) * 2.4, lz * 0.65, 3) * 2.15
            rad = max(2.2, radius * rf + bed_step + facet)
            zz = lz + (_fbm3(math.cos(ang) * 2.0, math.sin(ang) * 2.0 + seed, lz * 0.45, 2) * 0.55 if lz < -2.0 else 0.0)
            cur_ring.append(bm.verts.new((math.cos(ang) * rad, math.sin(ang) * rad, zz)))
        for ia in range(segs_a):
            na = (ia + 1) % segs_a
            bm.faces.new((prev_ring[ia], cur_ring[ia], cur_ring[na], prev_ring[na]))
        prev_ring = cur_ring

    # Flat torn-off bedding bottom cap (NO spike tip!)
    bot_c = bm.verts.new((rng.uniform(-0.8, 0.8), rng.uniform(-0.8, 0.8), -depth + 0.35))
    for ia in range(segs_a):
        na = (ia + 1) % segs_a
        bm.faces.new((prev_ring[na], prev_ring[ia], bot_c))

    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new("IslandStone")
    bm.to_mesh(me)
    bm.free()

    # Create planar UV0 (required by _island_mesh) + COLOR_0 ONLY
    uv = me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            uv.data[li].uv = (co.x / (radius * 2.0) + 0.5, co.y / (radius * 2.0) + 0.5)

    while len(me.color_attributes) > 0:
        me.color_attributes.remove(me.color_attributes[0])
    ca = me.color_attributes.new(name="Color", type="BYTE_COLOR", domain="CORNER")
    for p in me.polygons:
        p.use_smooth = True
        n = p.normal
        cen = p.center
        up_ness = max(0.0, n.z)
        down_ness = max(0.0, -n.z)
        r = max(0.0, min(1.0, up_ness * 0.9))
        g = max(0.0, min(1.0, down_ness * 0.45 + max(0.0, -cen.z / depth) * 0.35))
        b = 0.08 if down_ness > 0.45 else max(0.18, min(0.88, 0.52 + 0.30 * _fbm3(cen.x * 0.09, cen.y * 0.09, cen.z * 0.12, 2)))
        col = (r, g, b, 1.0)
        for li in p.loop_indices:
            ca.data[li].color = col

    obj = bpy.data.objects.new("IslandStone", me)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.clear()
    obj.data.materials.append(_ensure_world_rock_mat())
    obj.data.update()
    _export_glb_uv(obj, stem, max_tris=8000, max_verts=24000)


def build_islands():
    _build_island_slab("island_small", 14.0, depth=8.0, segs_a=48, seed=1301)
    _build_island_slab("island_medium", 18.0, depth=8.5, segs_a=56, seed=1302)
    _build_island_slab("island_large", 22.0, depth=9.5, segs_a=64, seed=1303)


def build_shiprock_dike():
    """Thin dark volcanic dike wall like Shiprock's radiating fins (~84 m long, ~34 m tall, ~8 m thick)."""
    reset_scene()
    bm = bmesh.new()
    fl = bm.faces.layers.int.new("fresh")
    # Series of jagged thin wall fins aligned along X with slight tectonic offsets
    fins = [
        (-42.0, -24.0, -3.4, 3.2, 16.0, 0.6, 0.2, 0.36, 0.48),
        (-26.0, -6.0, -4.4, 4.2, 28.0, -0.4, 0.3, 0.32, 0.42),
        (-9.0, 12.0, -5.2, 5.0, 34.0, 0.3, -0.2, 0.28, 0.36),
        (9.0, 29.0, -4.0, 3.8, 25.0, -0.3, 0.2, 0.34, 0.46),
        (26.0, 42.0, -3.0, 2.8, 14.0, 0.5, -0.2, 0.38, 0.52),
    ]
    for i, (u0, u1, v0, v1, zt, lu, lv, flare, taper) in enumerate(fins):
        _add_zhangjiajie_slab(
            bm, fl, u0, u1, v0, v1, -2.5, zt,
            seed=1400 + i * 29, bed_phase=12.0, detail=0.95,
            lean_u=lu, lean_v=lv, flare_foot=flare, taper_top=taper,
            min_step=1.8, max_step=3.8,
        )
    obj = _paint_and_finalize(bm, "ShiprockDike", seed=1400, z_bot=-2.5, z_top=34.0, crease_deg=36.0)
    # Darken basalt dike strongly (high varnish B, low dust R)
    ca = obj.data.color_attributes["Color"]
    for d in ca.data:
        c = d.color
        d.color = (c[0] * 0.25, max(c[1], 0.32), max(c[2], 0.78), 1.0)
    obj.name = "ShiprockDike"
    obj.data.name = "ShiprockDike"
    _export_glb(obj, "w3_shiprock_dike")


def build_balanced_hoodoo():
    """Real balanced sandstone pedestal + solid eroded neck + heavy flat-bedded cap rock (~25.5 m tall)."""
    reset_scene()
    bm = bmesh.new()
    fl = bm.faces.layers.int.new("fresh")
    # Heavy grounded talus plinth -> slender sculpted pedestal -> slightly overhanging flat-bedded cap
    tiers = [
        (-7.2, 7.2, -6.8, 6.8, 5.2, 0.0, 0.0, 0.25, 0.22),
        (-4.8, 4.6, -4.6, 4.5, 13.8, 0.4, -0.3, 0.18, 0.34),
        (-2.9, 3.1, -2.8, 3.0, 17.6, 0.3, -0.2, 0.10, 0.05),
        (-6.6, 6.8, -6.2, 6.0, 25.5, 0.5, -0.3, 0.06, 0.14),
    ]
    for i, (u0, u1, v0, v1, zt, lu, lv, flare, taper) in enumerate(tiers):
        z_bot = -2.2 if i == 0 else tiers[i - 1][4] - 0.8
        _add_zhangjiajie_slab(
            bm, fl, u0, u1, v0, v1, z_bot, zt,
            seed=1500 + i * 47, bed_phase=20.0 + i * 4.0, detail=0.95,
            lean_u=lu, lean_v=lv, flare_foot=flare, taper_top=taper,
            min_step=1.4, max_step=2.8,
        )
    obj = _paint_and_finalize(bm, "BalancedHoodoo", seed=1500, z_bot=-2.2, z_top=25.5, crease_deg=40.0)
    obj.name = "BalancedHoodoo"
    obj.data.name = "BalancedHoodoo"
    _export_glb(obj, "w3_balanced_hoodoo")


def build_all(milestone_only=False):
    build_pillar_a()
    build_block_a()
    build_group_a()
    if not milestone_only:
        build_pillar_b()
        build_pillar_c()
        build_pillar_d()
        build_block_b()
        build_block_c()
        build_group_b()
        build_sky_mesa()
        build_islands()
        build_shiprock_dike()
        build_balanced_hoodoo()
    print("HANGING_ROCKS_DONE", "milestone" if milestone_only else "all")


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build_all(milestone_only=("--milestone" in args))
