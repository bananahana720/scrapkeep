"""Round-2 rubble rebuild addressing exact art-direction review:
  1. w1_spire_a..c (material `world_rock`, COLOR_0 only):
       One continuous body driven by src/core/rock_beds.gd hardness table!
       Hard beds stick out with sharp 0.1-0.3 m undercuts below them; soft beds recede.
       5-9 vertical flutes stopping cleanly at bed joints. Taper to 35-50% of foot, broken tip,
       NO mushroom cap. b = twins joined at foot, c = triplets joined at foot. Each runs out into its own scree.
  2. w2_column_a..d (standing `world_rock`, fallen `world_rock_loose`, COLOR_0 only):
       Packed 5-7-sided Voronoi polygon cells (columnar-basalt-02.jpg), flat slightly dished broken tops,
       cut into 0.4-1.2 m drums by thin joints with small offsets, edges worn 3-6 cm.
       a = 17 packed stair-stepping columns (standing)
       b = fallen bundle of 6 packed columns (loose)
       c = 12 packed broken stumps (standing)
       d = one fallen column broken into 3 drums (loose)
  3. w1_drift_a..c (silver-grey barkless driftwood, single shared 1024 sheet):
       Long thin tapering branches (3-12 cm), few slender logs, at most ONE sawn board (b).
  4. w3_cap_a..b (`world_rock_loose`, COLOR_0 only):
       Same one-body method as spires; top hard bed 15-35% wider than neck, NO mushroom cap.
  5. w1_block_a..d underside smoothing + w1_scree_a..c voxel-welded LOD1 (1500) / LOD2 (300),
     ALL loose pieces tagged `world_rock_loose` and ALL rock GLBs (including solids) carrying COLOR_0 ONLY.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/rubble/build_rubble_r2.py
"""
import glob
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import build_rubble_common as rc  # noqa: E402

TEX_DIR = os.path.normpath(os.path.join(HERE, "..", "..", "..", "assets", "textures", "rubble"))
WOOD_ATLAS_PATH = os.path.join(TEX_DIR, "w1_drift_wood_albedo.jpg")

# Copied verbatim from sketches/core-loop/src/core/rock_beds.gd (PERIOD = 48.0)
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


def _sample_bed(y_world):
    """Return (hardness, dist_below_lip, dist_to_nearest_joint, bed_index) from rock_beds.gd table."""
    h = y_world % ROCK_BED_PERIOD
    idx = 0
    for i in range(len(ROCK_BEDS) - 1, -1, -1):
        if h >= ROCK_BEDS[i][0]:
            idx = i
            break
    b_start, b_thick, hard = ROCK_BEDS[idx]
    dist_lo = h - b_start
    dist_hi = (b_start + b_thick) - h
    dist_joint = min(dist_lo, dist_hi)
    # Check if we sit directly underneath a hard bed (for sharp 0.1-0.3 m undercut!)
    next_idx = (idx + 1) % len(ROCK_BEDS)
    next_hard = ROCK_BEDS[next_idx][2]
    undercut = 0.0
    if hard < 0.60 and next_hard >= 0.60 and dist_hi < 0.65:
        undercut = math.exp(-((dist_hi - 0.14) / 0.22) ** 2)
    return hard, dist_joint, undercut, idx


def _build_one_body_spire(height, base_rx, base_ry, sink, seed, bed_phase, taper_end=0.42, n_flutes=7, wide_top_pct=0.0):
    """One continuous hoodoo/spire body shaped directly by rock_beds.gd hardness + vertical flutes."""
    rng = random.Random(seed)
    segs_a = 38
    segs_z = max(36, int(height * 4.5))
    flute_phases = [rng.uniform(0, math.tau) for _ in range(2)]

    bm = bmesh.new()
    fresh_layer = bm.faces.layers.int.new("fresh")
    rings = []
    # Broken diagonal top plane
    tip_dir = rng.uniform(0.0, math.tau)
    tip_dx, tip_dy = math.cos(tip_dir), math.sin(tip_dir)

    for iz in range(segs_z + 1):
        t = iz / segs_z  # 0 = buried foot (-sink), 1 = broken top (+height)
        z = -sink + t * (height + sink)
        z_above = max(0.0, z)
        zn = z_above / max(0.5, height)

        # Natural taper to 35-50% of foot at tip (or cap neck/flare for w3_cap_a..b)
        if wide_top_pct > 0.0:
            # One-body balanced cap: tapers cleanly to neck at ~0.68 height, then flares into top hard bed +15..35%!
            neck_t = math.exp(-((zn - 0.66) / 0.16) ** 2)
            top_lip = math.exp(-((zn - 0.88) / 0.13) ** 2)
            taper = 1.0 - 0.22 * zn - 0.34 * neck_t + wide_top_pct * 0.56 * top_lip
            # Keep soft bed shelf right under top lip
            if zn > 0.72 and zn < 0.79:
                taper -= 0.08
        else:
            taper = 1.0 - (1.0 - taper_end) * (zn ** 0.88)
            # Flared grounded foot below 18% height
            if zn < 0.18:
                taper += 0.24 * ((1.0 - zn / 0.18) ** 1.8)

        hard, dist_joint, undercut, b_idx = _sample_bed(z_above * 1.15 + bed_phase)
        # Sharp Bryce-style stepped ledges: hard beds jut out with crisp 0.15-0.30 m undercut shadows below!
        bed_scale = 0.74 + 0.42 * (hard ** 1.15)
        undercut_m = (0.14 + 0.20 * (hard < 0.40)) * undercut
        # Vertical flutes stop cleanly at bed joints (smoothstep to 0 within 0.20 m of joint)
        joint_mask = max(0.0, min(1.0, (dist_joint - 0.04) / 0.18))
        joint_mask = joint_mask * joint_mask * (3.0 - 2.0 * joint_mask)

        lean_x = math.sin(zn * 2.4 + seed) * 0.11 * base_rx * zn
        lean_y = math.cos(zn * 1.9 - seed * 0.7) * 0.10 * base_ry * zn

        ring = []
        for ia in range(segs_a):
            ang = (ia / segs_a) * math.tau
            # Craggy angular cross-section + crisp ridged 5-9 vertical flutes stopped at bed joints!
            asym = (
                1.0
                + 0.16 * math.cos(ang * 2.0 + seed * 1.1 + b_idx * 0.35)
                + 0.11 * math.sin(ang * 3.0 - seed * 0.6 + zn * 2.2)
            )
            fw = math.cos(ang * n_flutes + flute_phases[0] + b_idx * 0.52)
            flute_ridge = (max(0.0, fw) ** 0.72)
            flute_depth = 0.175 * (0.55 + 0.45 * math.sin(ang * 2.0 + flute_phases[1]))
            flute = 1.0 - flute_depth * flute_ridge * joint_mask
            crag = (
                0.068 * rc._noise3(math.cos(ang) * 2.2 + seed, math.sin(ang) * 2.2, z * 0.95)
                + 0.036 * rc._noise3(math.cos(ang) * 4.8 - seed, math.sin(ang) * 4.8, z * 2.1)
            )

            rx = max(0.28, base_rx * taper * bed_scale * asym * flute + crag * base_rx - undercut_m)
            ry = max(0.28, base_ry * taper * bed_scale * asym * flute + crag * base_ry - undercut_m)
            zz = z
            if iz == segs_z:
                # Craggy broken stepped tip (never rounded dome or mushroom!)
                zz += (math.cos(ang) * tip_dx + math.sin(ang) * tip_dy) * 0.42 * max(base_rx, base_ry) * taper
                zz += 0.28 * math.sin(ang * 3.0 + seed) + 0.14 * math.cos(ang * 5.0 - seed)
            ring.append(bm.verts.new((lean_x + math.cos(ang) * rx, lean_y + math.sin(ang) * ry, zz)))
        rings.append(ring)

    for iz in range(segs_z):
        for ia in range(segs_a):
            na = (ia + 1) % segs_a
            f = bm.faces.new((rings[iz][ia], rings[iz][na], rings[iz + 1][na], rings[iz + 1][ia]))
            f[fresh_layer] = 0

    top_c = sum((v.co for v in rings[-1]), Vector((0, 0, 0))) / segs_a
    top_c.z += rng.uniform(0.08, 0.28)
    tv = bm.verts.new(top_c)
    for ia in range(segs_a):
        na = (ia + 1) % segs_a
        f = bm.faces.new((rings[-1][ia], rings[-1][na], tv))
        f[fresh_layer] = 1

    bot_c = Vector((0.0, 0.0, -sink))
    bv = bm.verts.new(bot_c)
    for ia in range(segs_a):
        na = (ia + 1) % segs_a
        f = bm.faces.new((rings[0][na], rings[0][ia], bv))
        f[fresh_layer] = 0

    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(f"spire_{seed}")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(f"spire_{seed}", me)
    bpy.context.collection.objects.link(obj)
    return obj


def _make_foot_scree_apron(radius_x, radius_y, seed):
    """Low grounded scree apron around a spire's foot so foot runs naturally into fallen stones."""
    rng = random.Random(seed)
    bm = bmesh.new()
    fresh_layer = bm.faces.layers.int.new("fresh")
    segs_a = 20
    rings = []
    for r_frac, hz in ((0.35, 0.55), (0.68, 0.28), (1.0, -0.05), (1.0, -0.45)):
        ring = []
        for ia in range(segs_a):
            ang = (ia / segs_a) * math.tau
            jit = 0.86 + 0.22 * math.sin(ang * 3.0 + seed) + 0.10 * math.cos(ang * 5.0 - seed)
            x = math.cos(ang) * radius_x * r_frac * jit
            y = math.sin(ang) * radius_y * r_frac * jit
            z = hz + (rng.uniform(-0.08, 0.12) if r_frac < 0.99 else 0.0)
            ring.append(bm.verts.new((x, y, z)))
        rings.append(ring)
    for ir in range(len(rings) - 1):
        for ia in range(segs_a):
            na = (ia + 1) % segs_a
            f = bm.faces.new((rings[ir][ia], rings[ir][na], rings[ir + 1][na], rings[ir + 1][ia]))
            f[fresh_layer] = 0
    top_c = bm.verts.new((0.0, 0.0, 0.65))
    bot_c = bm.verts.new((0.0, 0.0, -0.45))
    for ia in range(segs_a):
        na = (ia + 1) % segs_a
        f1 = bm.faces.new((rings[0][ia], rings[0][na], top_c))
        f2 = bm.faces.new((rings[-1][na], rings[-1][ia], bot_c))
        f1[fresh_layer] = 0
        f2[fresh_layer] = 0
    # Add 6-10 embedded angular scree chunks around apron perimeter
    for k in range(8):
        ang = (k / 8.0) * math.tau + rng.uniform(-0.22, 0.22)
        dist = rng.uniform(0.55, 0.90)
        cx = math.cos(ang) * radius_x * dist
        cy = math.sin(ang) * radius_y * dist
        sr = rng.uniform(0.28, 0.56)
        ret = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=sr)
        for v in ret["verts"]:
            v.co.x = cx + v.co.x * rng.uniform(0.9, 1.35)
            v.co.y = cy + v.co.y * rng.uniform(0.85, 1.25)
            v.co.z = 0.02 + v.co.z * rng.uniform(0.45, 0.72)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(f"apron_{seed}")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(f"apron_{seed}", me)
    bpy.context.collection.objects.link(obj)
    return obj


def _export_one_body_rock(obj, stem, wet_height=0.85, mat_name="world_rock", solid=True, is_joined=False):
    """Preserve crisp rock ledges & vertical flutes on LOD0; high-res voxel-weld only joined twins/triplets."""
    if is_joined:
        rc.solid_voxel_remesh(obj, target_res=84)
    rc.print_dims(obj, stem)
    # LOD0: decimate directly from crisp carved body (NO smoothing voxel melt!)
    l0 = obj.copy(); l0.data = obj.data.copy(); bpy.context.collection.objects.link(l0)
    rc.decimate_to(l0, 3000)
    rc.keep_largest_component(l0)
    rc.ensure_closed_manifold(l0)
    rc.paint_world_rock_vc(l0, wet_height=wet_height, mat_name=mat_name)
    # Crisp angular shading on spires/caps (>34 deg ledges & flutes stay razor sharp!)
    me0 = l0.data
    vp = {}
    for pi, p in enumerate(me0.polygons):
        for vi in p.vertices: vp.setdefault(vi, []).append(pi)
    ct = math.cos(math.radians(34.0))
    for pi, p in enumerate(me0.polygons):
        p.use_smooth = not any(ni != pi and p.normal.dot(me0.polygons[ni].normal) < ct for vi in p.vertices for ni in vp.get(vi, ()))
    rc.export_glb(l0, stem)
    # Solid (voxel welded closed outer shell within 0.2 m, with COLOR_0!)
    if solid:
        sol = obj.copy(); sol.data = obj.data.copy(); bpy.context.collection.objects.link(sol)
        rc.solid_voxel_remesh(sol, target_res=24)
        rc.decimate_to(sol, 200)
        rc.ensure_closed_manifold(sol)
        rc.paint_world_rock_vc(sol, wet_height=wet_height, mat_name=mat_name)
        rc.export_glb(sol, f"{stem}_solid")
        bpy.data.objects.remove(sol, do_unlink=True)
    # LOD1
    l1 = l0.copy(); l1.data = l0.data.copy(); bpy.context.collection.objects.link(l1)
    rc.decimate_to(l1, 900)
    rc.keep_largest_component(l1)
    rc.ensure_closed_manifold(l1)
    rc.paint_world_rock_vc(l1, wet_height=wet_height, mat_name=mat_name)
    rc.export_glb(l1, f"{stem}_lod1")
    # LOD2
    l2 = l1.copy(); l2.data = l1.data.copy(); bpy.context.collection.objects.link(l2)
    rc.decimate_to(l2, 200)
    rc.keep_largest_component(l2)
    rc.ensure_closed_manifold(l2)
    rc.paint_world_rock_vc(l2, wet_height=wet_height, mat_name=mat_name)
    rc.export_glb(l2, f"{stem}_lod2")
    for o in (obj, l0, l1, l2):
        bpy.data.objects.remove(o, do_unlink=True)


def build_spires():
    # a = single 8 m spire + foot scree
    rc.reset_scene()
    s1 = _build_one_body_spire(8.0, 1.38, 1.18, 0.65, seed=101, bed_phase=2.8, taper_end=0.40, n_flutes=7)
    ap = _make_foot_scree_apron(2.45, 2.15, seed=102)
    _export_one_body_rock(rc.join_objects([s1, ap], "w1_spire_a"), "w1_spire_a", wet_height=0.85, mat_name="world_rock", solid=True, is_joined=True)

    # b = TWINS joined at foot (11.0 m hero + 6.9 m sibling + foot scree)
    rc.reset_scene()
    m1 = _build_one_body_spire(11.0, 1.56, 1.34, 0.70, seed=201, bed_phase=19.2, taper_end=0.38, n_flutes=8)
    m2 = _build_one_body_spire(6.9, 1.12, 0.98, 0.70, seed=202, bed_phase=19.2, taper_end=0.46, n_flutes=6)
    m2.data.transform(Matrix.Translation((1.42, 0.38, 0.0)))
    ap = _make_foot_scree_apron(3.10, 2.35, seed=203)
    ap.data.transform(Matrix.Translation((0.55, 0.15, 0.0)))
    _export_one_body_rock(rc.join_objects([m1, m2, ap], "w1_spire_b"), "w1_spire_b", wet_height=0.90, mat_name="world_rock", solid=True, is_joined=True)

    # c = TRIPLETS joined at foot (14.0 m hero + 9.4 m + 5.8 m siblings + foot scree)
    rc.reset_scene()
    t1 = _build_one_body_spire(14.0, 1.72, 1.50, 0.75, seed=301, bed_phase=35.4, taper_end=0.36, n_flutes=9)
    t2 = _build_one_body_spire(9.4, 1.24, 1.08, 0.75, seed=302, bed_phase=35.4, taper_end=0.44, n_flutes=6)
    t2.data.transform(Matrix.Translation((-1.55, 0.42, 0.0)))
    t3 = _build_one_body_spire(5.8, 1.04, 0.94, 0.75, seed=303, bed_phase=35.4, taper_end=0.50, n_flutes=5)
    t3.data.transform(Matrix.Translation((1.58, -0.32, 0.0)))
    ap = _make_foot_scree_apron(3.65, 2.65, seed=304)
    _export_one_body_rock(rc.join_objects([t1, t2, t3, ap], "w1_spire_c"), "w1_spire_c", wet_height=0.95, mat_name="world_rock", solid=True, is_joined=True)


def build_w3_caps():
    # One-body method matching spires; top hard bed 15-35% wider than neck, NO mushroom cap!
    rc.reset_scene()
    c1 = _build_one_body_spire(4.5, 1.32, 1.12, 0.55, seed=401, bed_phase=12.4, n_flutes=6, wide_top_pct=0.26)
    _export_one_body_rock(c1, "w3_cap_a", wet_height=0.60, mat_name="world_rock_loose", solid=True)

    rc.reset_scene()
    c2 = _build_one_body_spire(6.1, 1.54, 1.32, 0.65, seed=402, bed_phase=31.0, n_flutes=7, wide_top_pct=0.33)
    _export_one_body_rock(c2, "w3_cap_b", wet_height=0.70, mat_name="world_rock_loose", solid=True)


# --- Basalt packed Voronoi cells (columnar-basalt-02.jpg) ---

def _clip_poly_halfplane(poly, ox, oy, nx, ny):
    """Clip 2D convex CCW polygon against half-plane (p - o) . n <= 0."""
    if not poly:
        return []
    out = []
    n = len(poly)
    for i in range(n):
        p1 = poly[i]
        p2 = poly[(i + 1) % n]
        d1 = (p1[0] - ox) * nx + (p1[1] - oy) * ny
        d2 = (p2[0] - ox) * nx + (p2[1] - oy) * ny
        in1 = d1 <= 1e-9
        in2 = d2 <= 1e-9
        if in1:
            out.append(p1)
        if in1 != in2:
            t = d1 / (d1 - d2)
            out.append((p1[0] + t * (p2[0] - p1[0]), p1[1] + t * (p2[1] - p1[1])))
    return out


def _packed_voronoi_cells(target_count, spacing, seed):
    """Generate jittered hex-packed 5-7-sided Voronoi polygon cells sorted from center outward."""
    rng = random.Random(seed)
    pts = []
    for gy in range(-4, 5):
        for gx in range(-4, 5):
            px = (gx + (0.5 if gy % 2 else 0.0)) * spacing + rng.uniform(-0.14, 0.14) * spacing
            py = gy * spacing * 0.866 + rng.uniform(-0.14, 0.14) * spacing
            pts.append((px, py))
    # Sort closest to origin first and pick target_count sites
    pts.sort(key=lambda p: p[0] * p[0] + p[1] * p[1])
    keep = pts[:target_count]
    cells = []
    gap = 0.018  # thin cooling crack between packed columns
    for i, (cx, cy) in enumerate(keep):
        # Start with generous bounding box around site
        r = spacing * 1.15
        poly = [(cx - r, cy - r), (cx + r, cy - r), (cx + r, cy + r), (cx - r, cy + r)]
        for j, (ox, oy) in enumerate(pts):
            if (ox - cx) ** 2 + (oy - cy) ** 2 < 1e-6 or (ox - cx) ** 2 + (oy - cy) ** 2 > (spacing * 2.5) ** 2:
                continue
            dx, dy = ox - cx, oy - cy
            d = math.hypot(dx, dy)
            nx, ny = dx / d, dy / d
            mx, my = cx + dx * 0.5 - nx * gap, cy + dy * 0.5 - ny * gap
            poly = _clip_poly_halfplane(poly, mx, my, nx, ny)
            if len(poly) < 3:
                break
        if len(poly) >= 4:
            # Ensure CCW winding and clamp any tiny short edge
            cells.append((cx, cy, poly))
    return cells


def _shrink_poly(poly, cx, cy, amt):
    """Inset polygon vertices toward center by amt metres (for worn 3-6 cm edges & thin drum joints!)."""
    out = []
    for px, py in poly:
        dx, dy = px - cx, py - cy
        d = max(1e-4, math.hypot(dx, dy))
        s = max(0.35, (d - amt) / d)
        out.append((cx + dx * s, cy + dy * s))
    return out


def _add_drummed_column(bm, fresh_layer, cx, cy, poly, z_bot, z_top, seed, wear=0.045, xform=None):
    """Cut one packed polygon column into 0.4-1.2 m drums with worn edges and flat slightly dished top."""
    rng = random.Random(seed)
    # Build drum Z intervals of 0.42-1.15 m
    z_breaks = [z_bot]
    zc = z_bot
    while zc + 0.50 < z_top:
        step = rng.uniform(0.45, 1.12)
        if zc + step > z_top - 0.30:
            break
        zc += step
        z_breaks.append(zc)
    z_breaks.append(z_top)

    n = len(poly)
    for di in range(len(z_breaks) - 1):
        za, zb = z_breaks[di], z_breaks[di + 1]
        is_top = (di == len(z_breaks) - 2)
        # Small lateral offset per drum (basalt drum slippage!)
        ox = rng.uniform(-0.022, 0.022) if di > 0 else 0.0
        oy = rng.uniform(-0.022, 0.022) if di > 0 else 0.0
        poly_inner = _shrink_poly(poly, cx, cy, wear)
        poly_j = _shrink_poly(poly, cx, cy, wear + 0.028)

        # Bottom bevel ring -> body ring -> top worn rim bevel (4 rings per drum!)
        bevel = min(0.055, (zb - za) * 0.14)
        levels = [
            (za + 0.004, poly_j),
            (za + bevel, poly_inner),
            (zb - bevel, poly_inner),
            (zb - 0.004, poly_j),
        ]
        rings = []
        for lz, lpoly in levels:
            ring = []
            for px, py in lpoly:
                co = Vector((px + ox, py + oy, lz))
                if xform is not None:
                    co = xform @ co
                ring.append(bm.verts.new(co))
            rings.append(ring)

        for ri in range(len(rings) - 1):
            for s in range(n):
                ns = (s + 1) % n
                f = bm.faces.new((rings[ri][s], rings[ri][ns], rings[ri + 1][ns], rings[ri + 1][s]))
                f[fresh_layer] = 0

        # Flat, slightly dished broken top cap (tagged fresh=1 -> B=0!)
        dish = rng.uniform(0.022, 0.048) if is_top else 0.015
        tc = Vector((cx + ox, cy + oy, zb - dish))
        if xform is not None:
            tc = xform @ tc
        tv = bm.verts.new(tc)
        for s in range(n):
            ns = (s + 1) % n
            f = bm.faces.new((rings[-1][s], rings[-1][ns], tv))
            f[fresh_layer] = 1 if is_top else 0

        bc = Vector((cx + ox, cy + oy, za + 0.008))
        if xform is not None:
            bc = xform @ bc
        bv = bm.verts.new(bc)
        for s in range(n):
            ns = (s + 1) % n
            f = bm.faces.new((rings[0][ns], rings[0][s], bv))
            f[fresh_layer] = 0


def _export_basalt_obj(bm, stem, wet_height=0.60, mat_name="world_rock", weld_lods=False):
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(stem)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(stem, me)
    bpy.context.collection.objects.link(obj)
    rc.print_dims(obj, stem)

    # LOD0 (<=3000)
    l0 = obj.copy(); l0.data = obj.data.copy(); bpy.context.collection.objects.link(l0)
    if weld_lods:
        rc.solid_voxel_remesh(l0, target_res=48)
    rc.decimate_to(l0, 3000)
    rc.paint_world_rock_vc(l0, wet_height=wet_height, mat_name=mat_name)
    rc.export_glb(l0, stem)
    # Solid (<=200, with COLOR_0!)
    sol = obj.copy(); sol.data = obj.data.copy(); bpy.context.collection.objects.link(sol)
    rc.solid_voxel_remesh(sol, target_res=24)
    rc.decimate_to(sol, 200)
    rc.ensure_closed_manifold(sol)
    rc.paint_world_rock_vc(sol, wet_height=wet_height, mat_name=mat_name)
    rc.export_glb(sol, f"{stem}_solid")
    # LOD1 (<=900)
    l1 = obj.copy(); l1.data = obj.data.copy(); bpy.context.collection.objects.link(l1)
    if weld_lods:
        rc.solid_voxel_remesh(l1, target_res=36)
    rc.decimate_to(l1, 900)
    rc.paint_world_rock_vc(l1, wet_height=wet_height, mat_name=mat_name)
    rc.export_glb(l1, f"{stem}_lod1")
    # LOD2 (<=200)
    l2 = sol.copy(); l2.data = sol.data.copy(); bpy.context.collection.objects.link(l2)
    rc.decimate_to(l2, 200)
    rc.keep_largest_component(l2)
    rc.ensure_closed_manifold(l2)
    rc.paint_world_rock_vc(l2, wet_height=wet_height, mat_name=mat_name)
    rc.export_glb(l2, f"{stem}_lod2")
    for o in (obj, l0, sol, l1, l2):
        bpy.data.objects.remove(o, do_unlink=True)


def build_w2_columns():
    # a = 17 packed polygon columns stepping like stairs (STANDING -> world_rock)
    rc.reset_scene()
    cells_a = _packed_voronoi_cells(17, spacing=0.92, seed=501)
    bm = bmesh.new(); fl = bm.faces.layers.int.new("fresh")
    for i, (cx, cy, poly) in enumerate(cells_a):
        # Step diagonally like Giant's Causeway stairs from ~0.55 m up to ~4.6 m!
        stair = max(0.0, min(1.0, (cx * 0.65 + cy * 0.45 + 2.2) / 4.4))
        h = 0.55 + stair * 4.05 + ((i * 37) % 11 - 5) * 0.08
        _add_drummed_column(bm, fl, cx, cy, poly, -0.60, h, seed=510 + i, wear=0.042)
    _export_basalt_obj(bm, "w2_column_a", wet_height=0.70, mat_name="world_rock")

    # b = fallen bundle of 6 packed columns (LOOSE -> world_rock_loose; weld_lods closes stacked row contacts!)
    rc.reset_scene()
    cells_b = _packed_voronoi_cells(6, spacing=0.88, seed=601)
    bm = bmesh.new(); fl = bm.faces.layers.int.new("fresh")
    rot_fall = Euler((math.radians(87.0), math.radians(4.0), math.radians(16.0))).to_matrix().to_4x4()
    for i, (cx, cy, poly) in enumerate(cells_b):
        lng = 2.6 + (i % 4) * 0.65
        xf = Matrix.Translation((0.0, 0.0, 0.48)) @ rot_fall @ Matrix.Translation((cx * 0.04, cy * 0.04, -lng * 0.45))
        _add_drummed_column(bm, fl, cx, cy, poly, 0.0, lng, seed=610 + i, wear=0.045, xform=xf)
    # Seat fallen bundle bottom cleanly at -0.28 m
    z_lo = min(v.co.z for v in bm.verts)
    for v in bm.verts:
        v.co.z += (-0.28 - z_lo)
    _export_basalt_obj(bm, "w2_column_b", wet_height=0.45, mat_name="world_rock_loose", weld_lods=True)

    # c = 12 packed broken stumps stepping low (STANDING -> world_rock)
    rc.reset_scene()
    cells_c = _packed_voronoi_cells(12, spacing=0.94, seed=701)
    bm = bmesh.new(); fl = bm.faces.layers.int.new("fresh")
    for i, (cx, cy, poly) in enumerate(cells_c):
        h = 0.28 + ((i * 53) % 13) * 0.095
        _add_drummed_column(bm, fl, cx, cy, poly, -0.45, h, seed=710 + i, wear=0.048)
    _export_basalt_obj(bm, "w2_column_c", wet_height=0.55, mat_name="world_rock")

    # d = ONE fallen column in THREE offset drums (LOOSE -> world_rock_loose)
    rc.reset_scene()
    poly_d = _packed_voronoi_cells(1, spacing=1.08, seed=801)[0][2]
    cx0 = sum(p[0] for p in poly_d) / len(poly_d)
    cy0 = sum(p[1] for p in poly_d) / len(poly_d)
    bm = bmesh.new(); fl = bm.faces.layers.int.new("fresh")
    drum_specs = [
        (1.05, (-1.15, -0.06, 0.0), (1.55, 0.02, 0.14)),
        (0.92, (0.04, 0.12, 0.0), (1.58, -0.04, 0.02)),
        (0.82, (1.18, -0.10, 0.0), (1.54, 0.05, -0.18)),
    ]
    for idx, (lng, loc, rot) in enumerate(drum_specs):
        xf = Matrix.Translation(loc) @ Euler(rot).to_matrix().to_4x4() @ Matrix.Translation((-cx0, -cy0, -lng * 0.5))
        _add_drummed_column(bm, fl, cx0, cy0, poly_d, 0.0, lng, seed=820 + idx, wear=0.050, xform=xf)
    # Seat all three drums cleanly into ground at -0.24 m
    z_lo = min(v.co.z for v in bm.verts)
    for v in bm.verts:
        v.co.z += (-0.24 - z_lo)
    _export_basalt_obj(bm, "w2_column_d", wet_height=0.40, mat_name="world_rock_loose")


# --- World 1 silver-grey barkless driftwood (no burnt brown planks!) ---

def _make_wood_mat():
    mat = bpy.data.materials.get("w1_drift_wood")
    if mat is not None:
        return mat
    mat = bpy.data.materials.new("w1_drift_wood")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.90
    bsdf.inputs["Metallic"].default_value = 0.0
    tex = nt.nodes.new("ShaderNodeTexImage")
    img = bpy.data.images.load(WOOD_ATLAS_PATH, check_existing=True)
    img.name = "w1_drift_wood_albedo"
    tex.image = img
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def _make_tapered_branch(pts, r_start, r_end, sides=7, uv_rect=(0.0, 0.5, 0.5, 1.0), name="br"):
    """Smooth tapering silver-grey barkless branch/log (3-12 cm branches up to slender logs)."""
    bm = bmesh.new()
    rings = []
    n = len(pts)
    for i, pt in enumerate(pts):
        t = i / max(1, n - 1)
        r = r_start * (1.0 - t) + r_end * t
        if i == 0:
            tan = (pts[1] - pts[0]).normalized()
        elif i == n - 1:
            tan = (pts[-1] - pts[-2]).normalized()
        else:
            tan = (pts[i + 1] - pts[i - 1]).normalized()
        up = Vector((0, 0, 1)) if abs(tan.z) < 0.9 else Vector((1, 0, 0))
        u = tan.cross(up).normalized()
        v = tan.cross(u).normalized()
        ring = []
        for s in range(sides):
            ang = (s / sides) * math.tau
            jit = 0.92 + 0.14 * math.sin(ang * 2.0 + t * 5.0)
            ring.append(bm.verts.new(pt + (u * math.cos(ang) + v * math.sin(ang)) * (r * jit)))
        rings.append(ring)
    for i in range(n - 1):
        for s in range(sides):
            ns = (s + 1) % sides
            bm.faces.new((rings[i][s], rings[i][ns], rings[i + 1][ns], rings[i + 1][s]))
    # Cap ends
    c0 = bm.verts.new(pts[0]); c1 = bm.verts.new(pts[-1])
    for s in range(sides):
        ns = (s + 1) % sides
        bm.faces.new((rings[0][ns], rings[0][s], c0))
        bm.faces.new((rings[-1][s], rings[-1][ns], c1))
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    uv = me.uv_layers.new(name="UVMap")
    u0, v0, u1, v1 = uv_rect[0] + 0.01, uv_rect[1] + 0.01, uv_rect[2] - 0.01, uv_rect[3] - 0.01
    for p in me.polygons:
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            uu = (co.x * 0.35 + co.y * 0.25) % 1.0
            vv = (co.z * 0.45 + co.x * 0.2) % 1.0
            uv.data[li].uv = (u0 + uu * (u1 - u0), v0 + vv * (v1 - v0))
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    return o


def _make_curve_pts(p0, p1, bow_xyz, segs=6):
    pts = []
    for i in range(segs + 1):
        t = i / segs
        p = p0.lerp(p1, t) + bow_xyz * math.sin(t * math.pi)
        pts.append(p)
    return pts


def _make_sawn_board(length, width, thickness, loc, rot, seed=1):
    rng = random.Random(seed)
    bm = bmesh.new()
    segs = 7
    top_r, bot_r = [], []
    for i in range(segs + 1):
        t = i / segs
        x = (t - 0.5) * length
        jx = rng.uniform(-0.14, 0.16) if i == segs else 0.0
        hw = width * 0.5 * (0.85 if i == segs else 1.0)
        ht = thickness * 0.5
        warp = math.sin(t * 2.8 + seed) * 0.025
        bot_r.append((bm.verts.new((x + jx, -hw, -ht + warp)), bm.verts.new((x, hw, -ht + warp))))
        top_r.append((bm.verts.new((x + jx, -hw, ht + warp)), bm.verts.new((x, hw, ht + warp))))
    for i in range(segs):
        bm.faces.new((top_r[i][0], top_r[i + 1][0], top_r[i + 1][1], top_r[i][1]))
        bm.faces.new((bot_r[i][1], bot_r[i + 1][1], bot_r[i + 1][0], bot_r[i][0]))
        bm.faces.new((bot_r[i][0], top_r[i][0], top_r[i + 1][0], bot_r[i + 1][0]))
        bm.faces.new((bot_r[i][1], bot_r[i + 1][1], top_r[i + 1][1], top_r[i][1]))
    bm.faces.new((bot_r[0][0], bot_r[0][1], top_r[0][1], top_r[0][0]))
    bm.faces.new((bot_r[-1][1], bot_r[-1][0], top_r[-1][0], top_r[-1][1]))
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new("board")
    bm.to_mesh(me)
    bm.free()
    uv = me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            uu = max(0.0, min(1.0, co.x / length + 0.5))
            vv = max(0.0, min(1.0, co.y / width + 0.5))
            uv.data[li].uv = (0.51 + uu * 0.23, 0.01 + vv * 0.23)
    o = bpy.data.objects.new("board", me)
    bpy.context.collection.objects.link(o)
    o.data.transform(Euler(rot).to_matrix().to_4x4())
    z_lo = min(v.co.z for v in o.data.vertices)
    o.data.transform(Matrix.Translation((loc[0], loc[1], -z_lo)))
    o.data.update()
    return o


def _export_wood(obj, stem):
    path = os.path.join(rc.OUT_DIR, f"{stem}.glb")
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True, export_yup=True,
        export_apply=True, export_materials="EXPORT", export_normals=True,
        export_texcoords=True, export_image_format="JPEG", export_extras=False,
        export_animations=False, export_cameras=False, export_lights=False,
    )
    tris = sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)
    print(f"DRIFT_R2 {stem}: {tris} tris ({os.path.getsize(path)} bytes)")


def _build_drift_tangle(stem, target_len, seed, log_specs, branch_specs, board_spec=None):
    rc.reset_scene()
    wood_mat = _make_wood_mat()
    parts = []
    # Main silver-grey bleached slender logs (always grounded at z=0)
    for i, (p0, p1, bow, r0, r1) in enumerate(log_specs):
        o = _make_tapered_branch(_make_curve_pts(Vector(p0), Vector(p1), Vector(bow), segs=10), r0, r1, sides=9, uv_rect=(0.0, 0.5, 0.5, 1.0), name=f"log_{i}")
        z_lo = min(v.co.z for v in o.data.vertices)
        o.data.transform(Matrix.Translation((0.0, 0.0, -z_lo)))
        parts.append(o)
    # Long thin tapering branches (3-12 cm!)
    for i, (p0, p1, bow, r0, r1) in enumerate(branch_specs):
        o = _make_tapered_branch(_make_curve_pts(Vector(p0), Vector(p1), Vector(bow), segs=7), r0, r1, sides=6, uv_rect=(0.5, 0.5, 1.0, 1.0), name=f"br_{i}")
        z_lo = min(v.co.z for v in o.data.vertices)
        o.data.transform(Matrix.Translation((0.0, 0.0, -z_lo)))
        parts.append(o)
    if board_spec is not None:
        parts.append(_make_sawn_board(*board_spec, seed=seed))

    obj = rc.join_objects(parts, stem)
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    cx, cy = (min(xs) + max(xs)) * 0.5, (min(ys) + max(ys)) * 0.5
    span = max(max(xs) - min(xs), max(ys) - min(ys))
    s = target_len / max(1e-4, span)
    obj.data.transform(Matrix.Translation((-cx, -cy, -min(zs))))
    obj.data.transform(Matrix.Diagonal((s, s, s, 1.0)))
    obj.data.transform(Matrix.Translation((0.0, 0.0, -0.06)))
    obj.data.materials.clear()
    obj.data.materials.append(wood_mat)
    for p in obj.data.polygons:
        p.material_index = 0
        p.use_smooth = True
    obj.data.update()
    rc.print_dims(obj, stem)

    _export_wood(obj, stem)
    l1 = obj.copy(); l1.data = obj.data.copy(); bpy.context.collection.objects.link(l1)
    rc.decimate_to(l1, 700)
    _export_wood(l1, f"{stem}_lod1")
    l2 = l1.copy(); l2.data = l1.data.copy(); bpy.context.collection.objects.link(l2)
    rc.decimate_to(l2, 220)
    _export_wood(l2, f"{stem}_lod2")
    for o in (obj, l1, l2):
        bpy.data.objects.remove(o, do_unlink=True)


def build_driftwood():
    _build_drift_tangle(
        "w1_drift_a", 4.8, 101,
        log_specs=[((-2.3, -0.25, 0.0), (2.2, 0.35, 0.14), (0.0, 0.22, 0.18), 0.14, 0.075)],
        branch_specs=[
            ((-1.4, -0.4, 0.0), (0.8, 0.9, 0.55), (0.2, 0.1, 0.22), 0.055, 0.018),
            ((-0.2, 0.35, 0.0), (2.1, -0.65, 0.32), (0.15, -0.2, 0.16), 0.050, 0.016),
            ((-2.0, 0.3, 0.0), (-0.1, -0.85, 0.42), (-0.1, 0.15, 0.18), 0.042, 0.015),
            ((0.6, 0.1, 0.0), (2.3, 0.85, 0.65), (-0.1, 0.2, 0.15), 0.036, 0.014),
            ((-0.8, 0.1, 0.0), (1.1, -0.9, 0.18), (0.1, -0.1, 0.14), 0.032, 0.012),
        ],
    )
    _build_drift_tangle(
        "w1_drift_b", 6.4, 202,
        log_specs=[
            ((-3.1, -0.1, 0.0), (2.8, 0.4, 0.12), (0.0, -0.25, 0.20), 0.16, 0.08),
            ((-1.2, 0.85, 0.0), (2.9, -0.75, 0.24), (0.15, 0.20, 0.14), 0.11, 0.05),
        ],
        branch_specs=[
            ((-2.5, 0.45, 0.0), (0.2, -0.95, 0.52), (0.1, 0.2, 0.18), 0.058, 0.018),
            ((-0.8, -0.45, 0.0), (2.1, 1.05, 0.68), (0.2, -0.1, 0.22), 0.052, 0.016),
            ((0.9, 0.3, 0.0), (3.1, -0.25, 0.44), (-0.1, 0.25, 0.16), 0.045, 0.015),
            ((-1.9, -0.6, 0.0), (0.8, 0.7, 0.28), (-0.15, 0.15, 0.14), 0.040, 0.014),
            ((0.2, -0.8, 0.0), (2.6, 0.55, 0.38), (0.1, -0.2, 0.12), 0.035, 0.012),
            ((-2.8, -0.3, 0.0), (-0.6, 1.0, 0.45), (0.1, 0.1, 0.18), 0.038, 0.014),
        ],
        board_spec=(1.55, 0.24, 0.04, (0.45, -0.32, 0.0), (0.24, 0.32, -0.42)),
    )
    _build_drift_tangle(
        "w1_drift_c", 7.8, 303,
        log_specs=[
            ((-3.8, 0.0, 0.0), (3.5, 0.45, 0.16), (0.0, 0.32, 0.22), 0.18, 0.09),
            ((-0.6, -1.0, 0.0), (3.6, 0.85, 0.22), (-0.2, 0.15, 0.18), 0.12, 0.06),
        ],
        branch_specs=[
            ((-3.4, -0.6, 0.0), (-0.4, 1.15, 0.62), (0.2, -0.1, 0.24), 0.060, 0.018),
            ((-2.0, 0.7, 0.0), (1.1, -1.05, 0.48), (-0.1, 0.2, 0.18), 0.055, 0.017),
            ((-0.4, -0.2, 0.0), (2.9, 1.25, 0.78), (0.15, 0.2, 0.25), 0.052, 0.016),
            ((1.1, -0.9, 0.0), (3.7, 0.35, 0.50), (0.1, -0.2, 0.18), 0.048, 0.016),
            ((-2.9, 0.2, 0.0), (-0.1, -0.8, 0.26), (0.1, 0.15, 0.14), 0.042, 0.015),
            ((0.3, 0.9, 0.0), (3.4, -0.85, 0.36), (-0.15, 0.15, 0.14), 0.040, 0.014),
            ((-1.4, -0.9, 0.0), (1.8, 0.75, 0.42), (0.1, -0.1, 0.16), 0.036, 0.013),
            ((1.8, 0.4, 0.0), (3.8, -0.5, 0.62), (0.05, 0.2, 0.18), 0.032, 0.012),
        ],
    )


def _retag_and_fix_w1_blocks_and_scree():
    """Rebuild W1 blocks (smoothed undersides, world_rock_loose) + W1 scree (voxel LOD1 1500 / LOD2 300)."""
    import build_w1_rubble as w1

    # W1 blocks with smoothed undersides (`z < 0.18`) & `world_rock_loose`
    for stem, scan_id, dims, rot, sink, planes, old_dir in w1.BLOCKS:
        rc.reset_scene()
        objs = rc.load_scan_meshes(scan_id)
        obj = rc.join_objects(objs, stem)
        rc.decimate_to(obj, 7000)
        rc.keep_largest_component(obj)
        rc.ensure_closed_manifold(obj)
        rc.normalize_and_scale(obj, dims, rot_euler=rot, sink=sink)
        rc.fracture_slab(obj, planes, undulate=0.05, rng_seed=hash(stem) & 0xFFFF)
        # Smooth crumpled small triangles on rough undersides (`z < 0.22`)
        bm = bmesh.new(); bm.from_mesh(obj.data)
        low_verts = [v for v in bm.verts if v.co.z < 0.22]
        if low_verts:
            bmesh.ops.smooth_vert(bm, verts=low_verts, factor=0.55, use_axis_x=True, use_axis_y=True, use_axis_z=True)
            bmesh.ops.smooth_vert(bm, verts=low_verts, factor=0.45, use_axis_x=True, use_axis_y=True, use_axis_z=True)
        bm.to_mesh(obj.data); bm.free(); obj.data.update()
        rc.ensure_closed_manifold(obj)
        rc.print_dims(obj, stem)
        rc.export_lods(obj, stem, lod_tris=(3000, 900, 200), wet_height=0.65, old_dir=old_dir, solid=True, mat_name="world_rock_loose")

    # W1 scree with W2's voxel-welded LOD1 (1500) & LOD2 (300) path & `world_rock_loose`
    protos = w1._load_scree_library()
    for stem, width, depth, height, count, seed in w1.SCREE:
        rng = random.Random(seed)
        bm_all = bmesh.new()
        segs_x, segs_y = 14, 10
        grid = []
        for iy in range(segs_y + 1):
            row = []
            v = (iy / segs_y) * 2.0 - 1.0
            for ix in range(segs_x + 1):
                u = (ix / segs_x) * 2.0 - 1.0
                ang = math.atan2(v, u)
                r_mod = 0.88 + 0.14 * math.sin(ang * 2.0 + seed) + 0.08 * math.cos(ang * 3.0 - seed * 0.7)
                rr = math.hypot(u, v) / r_mod
                mound = max(0.0, 1.0 - rr * rr)
                back_bias = 0.65 + 0.35 * max(-0.4, v)
                hz = -0.05 + (height * 0.22) * (mound ** 1.15) * back_bias
                if rr >= 0.90:
                    hz = -0.08
                row.append(bm_all.verts.new((u * width * 0.44, v * depth * 0.44, hz)))
            grid.append(row)
        for iy in range(segs_y):
            for ix in range(segs_x):
                bm_all.faces.new((grid[iy][ix], grid[iy][ix + 1], grid[iy + 1][ix + 1], grid[iy + 1][ix]))
        bot_c = bm_all.verts.new((0.0, 0.0, -0.22))
        border = ([grid[0][ix] for ix in range(segs_x)] + [grid[iy][segs_x] for iy in range(segs_y)]
                  + [grid[segs_y][ix] for ix in range(segs_x, 0, -1)] + [grid[iy][0] for iy in range(segs_y, 0, -1)])
        for i in range(len(border)):
            bm_all.faces.new((bot_c, border[(i + 1) % len(border)], border[i]))
        for i in range(count):
            proto = protos[i % len(protos)]
            rr = rng.random() ** 0.62
            ang = rng.uniform(0.0, math.tau)
            r_mod = 0.88 + 0.14 * math.sin(ang * 2.0 + seed) + 0.08 * math.cos(ang * 3.0 - seed * 0.7)
            u = math.cos(ang) * rr * r_mod * 0.88
            v = math.sin(ang) * rr * r_mod * 0.88
            px, py = u * width * 0.45, v * depth * 0.45
            mound = max(0.0, 1.0 - (math.hypot(u, v) / r_mod) ** 2)
            base_z = -0.04 + height * 0.22 * (mound ** 1.15) * (0.65 + 0.35 * max(-0.4, v))
            sz_base = (1.58 - 1.05 * (rr ** 1.15)) * (0.58 + 0.88 * (rng.random() ** 1.65))
            sx, sy, sz = sz_base * rng.uniform(0.88, 1.48), sz_base * rng.uniform(0.80, 1.32), sz_base * rng.uniform(0.46, 0.84)
            if base_z + sz > height:
                sz = max(0.24, height - base_z)
            sink = sz * rng.uniform(0.28, 0.38)
            rot = Euler((rng.uniform(-0.28, 0.28), rng.uniform(-0.28, 0.28), rng.uniform(0.0, math.tau))).to_matrix().to_4x4()
            xf = Matrix.Translation((px, py, base_z - sink)) @ rot @ Matrix.Diagonal((sx, sy, sz, 1.0))
            bm_p = bmesh.new(); bm_p.from_mesh(proto.data)
            bmesh.ops.transform(bm_p, matrix=xf, verts=bm_p.verts[:])
            vmap = {vert.index: bm_all.verts.new(vert.co) for vert in bm_p.verts}
            for face in bm_p.faces:
                try:
                    bm_all.faces.new([vmap[vert.index] for vert in face.verts])
                except ValueError:
                    pass
            bm_p.free()
        me = bpy.data.meshes.new(stem)
        bm_all.to_mesh(me); bm_all.free()
        obj = bpy.data.objects.new(stem, me)
        bpy.context.collection.objects.link(obj)
        rc.ensure_closed_manifold(obj)
        rc.print_dims(obj, stem)
        rc.decimate_to(obj, 5000)
        w1._drop_micro_crumbs(obj, min_faces=6)
        rc.paint_world_rock_vc(obj, wet_height=0.35, mat_name="world_rock_loose")
        rc.export_glb(obj, stem)
        l1 = obj.copy(); l1.data = obj.data.copy(); bpy.context.collection.objects.link(l1)
        rc.solid_voxel_remesh(l1, target_res=36)
        rc.decimate_to(l1, 1500)
        rc.ensure_closed_manifold(l1)
        rc.paint_world_rock_vc(l1, wet_height=0.35, mat_name="world_rock_loose")
        rc.export_glb(l1, f"{stem}_lod1")
        l2 = l1.copy(); l2.data = l1.data.copy(); bpy.context.collection.objects.link(l2)
        rc.decimate_to(l2, 300)
        rc.keep_largest_component(l2)
        rc.ensure_closed_manifold(l2)
        rc.paint_world_rock_vc(l2, wet_height=0.35, mat_name="world_rock_loose")
        rc.export_glb(l2, f"{stem}_lod2")
        for o in (obj, l1, l2):
            bpy.data.objects.remove(o, do_unlink=True)


def _retag_existing_loose_glbs():
    """Retag untouched accepted loose rock GLBs (`w1_stone_*`, `w2_block_*`, `w2_scree_*`, `w3_slab_*`) to `world_rock_loose` + ensure COLOR_0."""
    import json, struct
    stems = (
        [f"w1_stone_{c}" for c in "abcd"]
        + [f"w2_block_{c}" for c in "abc"]
        + [f"w2_scree_{c}" for c in "abc"]
        + [f"w3_slab_{c}" for c in "abcd"]
    )
    patched = 0
    for stem in stems:
        for suf in ("", "_lod1", "_lod2", "_solid"):
            path = os.path.join(rc.OUT_DIR, f"{stem}{suf}.glb")
            if not os.path.exists(path):
                continue
            # If solid lacks COLOR_0, re-export via Blender quickly
            data = open(path, "rb").read()
            jlen = struct.unpack_from("<I", data, 12)[0]
            g = json.loads(data[20:20 + jlen])
            has_col = any("COLOR_0" in pr.get("attributes", {}) for m in g.get("meshes", []) for pr in m.get("primitives", []))
            if not has_col:
                rc.reset_scene()
                bpy.ops.import_scene.gltf(filepath=path)
                o = [x for x in bpy.data.objects if x.type == "MESH"][0]
                rc.paint_world_rock_vc(o, wet_height=0.55, mat_name="world_rock_loose")
                rc.export_glb(o, f"{stem}{suf}")
                patched += 1
                continue
            # Pure JSON material rename (preserves geometry byte-for-byte!)
            changed = False
            for mat in g.get("materials", []):
                if mat.get("name") != "world_rock_loose":
                    mat["name"] = "world_rock_loose"
                    changed = True
            if changed:
                jbytes = json.dumps(g, separators=(",", ":")).encode("utf-8")
                pad = (4 - (len(jbytes) % 4)) % 4
                jbytes += b" " * pad
                bin_chunk = data[20 + jlen:]
                total = 12 + 8 + len(jbytes) + len(bin_chunk)
                out = struct.pack("<III", 0x46546C67, 2, total) + struct.pack("<II", len(jbytes), 0x4E4F534A) + jbytes + bin_chunk
                open(path, "wb").write(out)
                patched += 1
    print(f"RETAGGED_LOOSE_GLBS {patched}")


def main():
    build_spires()
    build_w3_caps()
    build_w2_columns()
    build_driftwood()
    _retag_and_fix_w1_blocks_and_scree()
    _retag_existing_loose_glbs()
    print("RUBBLE_R2_ALL_DONE")


if __name__ == "__main__":
    main()
