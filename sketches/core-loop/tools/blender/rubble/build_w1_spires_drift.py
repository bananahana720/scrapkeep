"""World 1 rubble kit (group 2): w1_spire_a..c (world_rock) and w1_drift_a..c (1 shared 1024 wood sheet).

Spires (replace drawn part of anchor_hoodoo_* pegs; keep colliders/places untouched):
  - w1_spire_a:  8.0 m tall above ground (-0.65 m buried), cap ~2.9 m, eroded pinched neck ~1.35 m
  - w1_spire_b: 11.0 m tall above ground (-0.70 m buried), cap ~3.4 m, double-ledge neck ~1.60 m
  - w1_spire_c: 14.0 m tall above ground (-0.75 m buried), cap ~3.9 m, tall eroded shaft + skewed cap
  Material: `world_rock` (zero textures, R=dust up, G=wet foot, B=old varnish / 0 fresh breaks).
  LODs: 3000 / 900 / 200 tris, closed simple _solid (~200 tris) within 0.2 m.

Driftwood tangles (4 to 8 m):
  - w1_drift_a: ~4.8 m tangle (dead_tree_trunk_02 + root_cluster_01 + branches + reeds + broken plank)
  - w1_drift_b: ~6.4 m tangle (dead_tree_trunk_02 + dead_tree_trunk + roots + branches + reeds + faded sign board)
  - w1_drift_c: ~7.9 m tangle (double trunks + root_cluster_01 + stump + branches + reeds + broken rail plank)
  Material: `w1_drift_wood` using ONE shared 1024x1024 sheet:
    assets/textures/rubble/w1_drift_wood_albedo.jpg (with .LICENSE.txt).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/rubble/build_w1_spires_drift.py
"""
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
import share_sheet  # noqa: E402

TEX_DIR = os.path.normpath(os.path.join(HERE, "..", "..", "..", "assets", "textures", "rubble"))
WOOD_ATLAS_PATH = os.path.join(TEX_DIR, "w1_drift_wood_albedo.jpg")


def _build_wood_atlas():
    """Assemble one shared 1024x1024 albedo sheet from Poly Haven CC0 wood scans (deterministic)."""
    from PIL import Image, ImageEnhance, ImageDraw

    os.makedirs(TEX_DIR, exist_ok=True)
    atlas = Image.new("RGB", (1024, 1024), (110, 96, 82))

    def load_rgb(scan_id, fname, size):
        p = os.path.join(rc.RAW_DIR, scan_id, "textures", fname)
        im = Image.open(p).convert("RGB").resize(size, Image.Resampling.LANCZOS)
        return im

    # Top-left (Blender UV v in [0.5, 1.0]): bleached fallen cottonwood trunk
    t1 = load_rgb("dead_tree_trunk", "dead_tree_trunk_diff_2k.jpg", (512, 512))
    t1 = ImageEnhance.Color(t1).enhance(0.68)
    t1 = ImageEnhance.Brightness(t1).enhance(1.18)
    atlas.paste(t1, (0, 0))

    # Top-right: heavy cracked driftwood bark
    t2 = load_rgb("dead_tree_trunk_02", "dead_tree_trunk_02_diff_2k.jpg", (512, 512))
    t2 = ImageEnhance.Color(t2).enhance(0.75)
    t2 = ImageEnhance.Brightness(t2).enhance(1.12)
    atlas.paste(t2, (512, 0))

    # Bottom-left (Blender UV v in [0.0, 0.5]): twisted root cluster wood
    rt = load_rgb("root_cluster_01", "root_cluster_01_diff_2k.jpg", (512, 512))
    rt = ImageEnhance.Color(rt).enhance(0.72)
    rt = ImageEnhance.Brightness(rt).enhance(1.16)
    atlas.paste(rt, (0, 512))

    # Bottom-right top half (Blender UV v in [0.25, 0.5]): dry branches
    br = load_rgb("dry_branches_medium_01", "dry_branches_medium_01_diff_2k.jpg", (512, 256))
    br = ImageEnhance.Color(br).enhance(0.65)
    br = ImageEnhance.Brightness(br).enhance(1.22)
    atlas.paste(br, (512, 512))

    # Bottom-right lower-left (256x256): weathered painted sign/plank (sun-bleached ochre-red warning stripe)
    plank = t1.crop((64, 64, 320, 320)).copy()
    plank = ImageEnhance.Color(plank).enhance(0.50)
    plank = ImageEnhance.Brightness(plank).enhance(1.24)
    draw = ImageDraw.Draw(plank, "RGBA")
    # Faded peeling old dam-era ochre-rust paint band across the plank face
    draw.rectangle((0, 74, 256, 178), fill=(166, 98, 52, 130))
    draw.rectangle((0, 114, 256, 138), fill=(214, 188, 128, 120))
    rng = random.Random(7)
    for _ in range(90):
        x0 = rng.randint(0, 256)
        y0 = rng.randint(68, 186)
        w = rng.randint(4, 24)
        h = rng.randint(1, 3)
        draw.rectangle((x0, y0, x0 + w, y0 + h), fill=(138, 126, 112, 150))
    atlas.paste(plank, (512, 768))

    # Bottom-right lower-right (256x256): pale sun-dried flood reed straw
    reed = t1.crop((128, 0, 384, 256)).copy().resize((256, 256))
    reed = ImageEnhance.Color(reed).enhance(0.82)
    reed = ImageEnhance.Brightness(reed).enhance(1.36)
    r_px = reed.load()
    for y in range(256):
        for x in range(256):
            r, g, b = r_px[x, y]
            r_px[x, y] = (min(255, int(r * 1.12)), min(255, int(g * 1.06)), min(255, int(b * 0.78)))
    atlas.paste(reed, (768, 768))

    atlas.save(WOOD_ATLAS_PATH, "JPEG", quality=88, optimize=True)
    lic = (
        "Shared 1024x1024 albedo sheet for World 1 driftwood tangles (w1_drift_a..c).\n"
        "Derived from Poly Haven CC0 1.0 Universal (public domain dedication) scans:\n"
        "- dead_tree_trunk (https://polyhaven.com/a/dead_tree_trunk) — bleached/cropped to top-left 512x512, base for plank & reeds.\n"
        "- dead_tree_trunk_02 (https://polyhaven.com/a/dead_tree_trunk_02) — desaturated/brightened, top-right 512x512.\n"
        "- root_cluster_01 (https://polyhaven.com/a/root_cluster_01) — desaturated/brightened, bottom-left 512x512.\n"
        "- dry_branches_medium_01 (https://polyhaven.com/a/dry_branches_medium_01) — desaturated/brightened, lower-right top 512x256.\n"
        "Licence: CC0 1.0 Universal, https://polyhaven.com/license\n"
    )
    with open(WOOD_ATLAS_PATH + ".LICENSE.txt", "w", encoding="utf-8") as fh:
        fh.write(lic)
    print(f"WOOD_ATLAS_SAVED {WOOD_ATLAS_PATH} ({os.path.getsize(WOOD_ATLAS_PATH)} bytes)")


def _carve_bedding_profile(obj, height_total, sink, waist_bands, seed=1):
    """Pinch horizontal soft-mudstone beds inward around real scan rock mass (zero lathe cylinders!)."""
    me = obj.data
    for v in me.vertices:
        zn = (v.co.z + sink) / max(0.5, height_total)  # 0 at foot, 1 at top
        ang = math.atan2(v.co.y, v.co.x)
        radial = math.hypot(v.co.x, v.co.y)
        if radial < 1e-4:
            continue
        # Asymmetric horizontal bedding profile
        scale = 1.0
        for cz, hw, amp in waist_bands:
            t = (zn - cz) / max(0.03, hw)
            if abs(t) < 2.4:
                scale -= amp * math.exp(-t * t)
        # Fine crisp sandstone strata ledges + angular cross-bed asymmetry
        strata = math.sin(v.co.z * 3.8 + seed * 0.7) * 0.055 + math.cos(v.co.z * 8.4 - seed) * 0.030
        asym = math.cos(ang * 2.0 + seed * 1.3 + v.co.z * 0.35) * 0.06
        factor = max(0.42, scale + strata + asym)
        v.co.x *= factor
        v.co.y *= factor
    me.update()


def _make_rock_tier(scan_id, target_xyz, rot_euler, place_xyz, dec_tris=2400):
    objs = rc.load_scan_meshes(scan_id)
    o = rc.join_objects(objs, f"tier_{scan_id}")
    rc.decimate_to(o, dec_tris)
    rc.keep_largest_component(o)
    rc.ensure_closed_manifold(o)
    rc.normalize_and_scale(o, target_xyz, rot_euler=rot_euler, sink=0.0)
    o.data.transform(Matrix.Translation(place_xyz))
    o.data.update()
    return o


def build_spires():
    specs = [
        # (stem, top_h, sink, seed, waist_bands, tiers, cap_spec)
        # Generous vertical overlap between tiers + voxel-weld shaft into ONE continuous carved sandstone pillar!
        (
            "w1_spire_a", 8.0, 0.65, 11,
            [(0.62, 0.14, 0.34), (0.34, 0.08, 0.12)],
            [
                ("namaqualand_boulder_03", (2.70, 2.30, 3.60), (0.04, -0.06, 0.4), (0.0, 0.0, -0.65), 1100),
                ("namaqualand_boulder_05", (2.25, 1.95, 5.80), (0.06, 0.05, 1.8), (0.06, -0.04, 1.35), 1400),
            ],
            ("namaqualand_boulder_04", (3.20, 2.70, 2.35), (0.05, -0.08, 0.85), (-0.08, 0.10, 5.65),
             [((0, 0, 7.98), (0.04, -0.05, 1.0), True),
              ((0, 0, 6.08), (-0.03, 0.04, -1.0), True),
              ((-1.38, 0.0, 7.0), (-0.94, 0.25, 0.15), False)]),
        ),
        (
            "w1_spire_b", 11.0, 0.70, 23,
            [(0.69, 0.12, 0.35), (0.42, 0.09, 0.16), (0.20, 0.07, 0.08)],
            [
                ("boulder_01", (3.65, 3.10, 4.40), (0.04, -0.05, -0.6), (0.0, 0.0, -0.80), 1200),
                ("namaqualand_boulder_03", (2.75, 2.40, 5.20), (-0.06, 0.04, 1.1), (0.04, 0.06, 1.90), 1100),
                ("namaqualand_boulder_06", (2.30, 2.00, 5.10), (0.04, -0.05, 2.4), (-0.06, 0.04, 4.85), 1200),
            ],
            ("boulder_01", (3.70, 3.10, 2.70), (-0.04, 0.06, -1.2), (0.12, -0.06, 8.35),
             [((0, 0, 10.98), (-0.05, 0.04, 1.0), True),
              ((0, 0, 8.78), (0.03, -0.02, -1.0), True),
              ((1.58, 0.1, 9.9), (0.95, -0.22, 0.12), False),
              ((-1.42, -0.3, 9.9), (-0.90, -0.38, 0.16), False)]),
        ),
        (
            "w1_spire_c", 14.0, 0.75, 37,
            [(0.74, 0.11, 0.36), (0.50, 0.08, 0.18), (0.26, 0.07, 0.10)],
            [
                ("namaqualand_boulder_03", (4.10, 3.55, 5.20), (-0.04, 0.05, 0.9), (0.0, 0.0, -0.85), 1200),
                ("boulder_01", (3.20, 2.80, 5.80), (0.05, -0.04, -0.7), (-0.06, 0.08, 2.40), 1000),
                ("namaqualand_boulder_04", (2.65, 2.30, 5.90), (0.03, 0.06, 2.1), (0.08, -0.04, 5.70), 1000),
                ("namaqualand_boulder_05", (2.30, 1.98, 4.40), (-0.05, -0.03, 0.2), (-0.04, 0.06, 8.70), 1000),
            ],
            ("namaqualand_boulder_03", (4.15, 3.45, 3.05), (0.06, -0.07, 1.5), (-0.14, -0.08, 11.10),
             [((0, 0, 13.98), (0.04, 0.06, 1.0), True),
              ((0, 0, 11.55), (-0.02, -0.04, -1.0), True),
              ((-1.72, 0.2, 12.8), (-0.93, 0.30, 0.18), False),
              ((0.3, -1.42, 12.7), (0.24, -0.95, 0.14), False)]),
        ),
    ]

    for stem, top_h, sink, seed, waists, tiers, cap_spec in specs:
        rc.reset_scene()
        shaft_parts = [_make_rock_tier(sid, xyz, rot, pos, dec) for sid, xyz, rot, pos, dec in tiers]
        shaft = rc.join_objects(shaft_parts, f"{stem}_shaft")
        # Fuse overlapping shaft boulders into ONE continuous watertight sandstone monolith (zero gaps/snowman joints!)
        rc.solid_voxel_remesh(shaft, target_res=46)
        _carve_bedding_profile(shaft, top_h + sink, sink, waists, seed=seed)

        csid, cxyz, crot, cpos, cplanes = cap_spec
        cap = _make_rock_tier(csid, cxyz, crot, cpos, dec_tris=2000)
        rc.fracture_slab(cap, cplanes, undulate=0.05, rng_seed=seed + 100)
        rc.ensure_closed_manifold(cap)

        spire = rc.join_objects([shaft, cap], stem)
        # Ensure exact top height & foot sink
        zs = [v.co.z for v in spire.data.vertices]
        cur_h = max(zs) - min(zs)
        spire.data.transform(Matrix.Translation((0.0, 0.0, -min(zs))))
        spire.data.transform(Matrix.Diagonal((1.0, 1.0, (top_h + sink) / max(1e-4, cur_h), 1.0)))
        spire.data.transform(Matrix.Translation((0.0, 0.0, -sink)))
        spire.data.update()
        rc.print_dims(spire, stem)

        # LOD0 (3000)
        l0 = spire.copy(); l0.data = spire.data.copy(); bpy.context.collection.objects.link(l0)
        rc.decimate_to(l0, 3000)
        rc.ensure_closed_manifold(l0)
        rc.paint_world_rock_vc(l0, wet_height=0.85, old_dir=None)
        rc.export_glb(l0, stem)

        # Solid (single closed outer shell within 0.2 m of visual)
        sol = spire.copy(); sol.data = spire.data.copy(); bpy.context.collection.objects.link(sol)
        rc.solid_voxel_remesh(sol, target_res=20)
        rc.decimate_to(sol, 200)
        rc.ensure_closed_manifold(sol)
        sol.data.materials.clear()
        sol.data.materials.append(rc.make_world_rock_material())
        rc.export_glb(sol, f"{stem}_solid")

        # LOD1 (900)
        l1 = spire.copy(); l1.data = spire.data.copy(); bpy.context.collection.objects.link(l1)
        rc.solid_voxel_remesh(l1, target_res=34)
        rc.decimate_to(l1, 900)
        rc.ensure_closed_manifold(l1)
        rc.paint_world_rock_vc(l1, wet_height=0.85, old_dir=None)
        rc.export_glb(l1, f"{stem}_lod1")

        # LOD2 (200)
        l2 = l1.copy(); l2.data = l1.data.copy(); bpy.context.collection.objects.link(l2)
        rc.decimate_to(l2, 200)
        rc.keep_largest_component(l2)
        rc.ensure_closed_manifold(l2)
        rc.paint_world_rock_vc(l2, wet_height=0.85, old_dir=None)
        rc.export_glb(l2, f"{stem}_lod2")

        for o in (spire, l0, sol, l1, l2):
            bpy.data.objects.remove(o, do_unlink=True)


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
    bsdf.inputs["Roughness"].default_value = 0.89
    bsdf.inputs["Metallic"].default_value = 0.0
    tex = nt.nodes.new("ShaderNodeTexImage")
    img = bpy.data.images.load(WOOD_ATLAS_PATH, check_existing=True)
    img.name = "w1_drift_wood_albedo"
    tex.image = img
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def _remap_uv_rect(obj, u0, v0, u1, v1, wrap=True):
    """Map mesh UV coordinates strictly into a sub-rectangle of the shared wood sheet (4 px margin)."""
    me = obj.data
    if not me.uv_layers:
        uv = me.uv_layers.new(name="UVMap")
    else:
        uv = me.uv_layers[0]
    pad = 0.006
    su0, sv0, su1, sv1 = u0 + pad, v0 + pad, u1 - pad, v1 - pad
    for d in uv.data:
        uu = d.uv.x % 1.0 if wrap else max(0.0, min(1.0, d.uv.x))
        vv = d.uv.y % 1.0 if wrap else max(0.0, min(1.0, d.uv.y))
        d.uv.x = su0 + uu * (su1 - su0)
        d.uv.y = sv0 + vv * (sv1 - sv0)


def _load_wood_part(scan_id, mesh_idx, dec_tris, uv_rect, target_len=None, loc=(0, 0, 0), rot=(0, 0, 0), scale_xyz=(1, 1, 1)):
    folder = os.path.join(rc.RAW_DIR, scan_id)
    import glob
    files = sorted(glob.glob(os.path.join(folder, "*.gltf")))
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=files[0])
    objs = sorted([o for o in bpy.data.objects if o not in before and o.type == "MESH"], key=lambda o: o.name)
    pick = objs[min(mesh_idx, len(objs) - 1)]
    for o in objs:
        if o != pick:
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.ops.object.select_all(action="DESELECT")
    pick.select_set(True)
    bpy.context.view_layer.objects.active = pick
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    pick.data.materials.clear()
    # Clean unused images/materials immediately so only w1_drift_wood ships
    for img in list(bpy.data.images):
        if "w1_drift_wood" not in img.name:
            bpy.data.images.remove(img, do_unlink=True)
    for m in list(bpy.data.materials):
        if m.name != "w1_drift_wood":
            bpy.data.materials.remove(m, do_unlink=True)
    rc.decimate_to(pick, dec_tris)
    # Weld UV-seam-split crumbs & drop stray floating twig/bark flakes (fixes L35!)
    rc.keep_largest_component(pick)
    xs = [v.co.x for v in pick.data.vertices]
    ys = [v.co.y for v in pick.data.vertices]
    zs = [v.co.z for v in pick.data.vertices]
    cx, cy, cz = (min(xs) + max(xs)) * 0.5, (min(ys) + max(ys)) * 0.5, (min(zs) + max(zs)) * 0.5
    pick.data.transform(Matrix.Translation((-cx, -cy, -cz)))
    if target_len is not None:
        span = max(1e-4, max(max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)))
        s = target_len / span
        pick.data.transform(Matrix.Diagonal((s, s, s, 1.0)))
    pick.data.transform(Matrix.Diagonal((scale_xyz[0], scale_xyz[1], scale_xyz[2], 1.0)))
    pick.data.transform(Euler(rot).to_matrix().to_4x4())
    # Every wood piece rests flush at z = 0.00 before final burial shift so zero islands hover above groundY (L35!)
    z_lo = min(v.co.z for v in pick.data.vertices)
    pick.data.transform(Matrix.Translation((loc[0], loc[1], -z_lo)))
    pick.data.update()
    _remap_uv_rect(pick, *uv_rect, wrap=True)
    return pick


def _make_broken_plank(length, width, thickness, loc, rot, seed=1):
    """Weathered broken wooden plank / faded dam-era sign board lodged in flood tangle."""
    rng = random.Random(seed)
    bm = bmesh.new()
    segs = 8
    top_rings = []
    bot_rings = []
    for i in range(segs + 1):
        t = i / segs
        x = (t - 0.5) * length
        # Jagged splintered break on +X end
        jitter_x = rng.uniform(-0.18, 0.22) if i == segs else rng.uniform(-0.02, 0.02)
        hw = width * 0.5 * (1.0 - 0.15 * t if i == segs else 1.0)
        ht = thickness * 0.5
        warp = math.sin(t * 3.1 + seed) * 0.03
        v_bl = bm.verts.new((x + jitter_x, -hw, -ht + warp))
        v_br = bm.verts.new((x + rng.uniform(-0.05, 0.05) * (i == segs), hw, -ht + warp))
        v_tr = bm.verts.new((x + rng.uniform(-0.05, 0.05) * (i == segs), hw, ht + warp))
        v_tl = bm.verts.new((x + jitter_x, -hw, ht + warp))
        bot_rings.append((v_bl, v_br))
        top_rings.append((v_tl, v_tr))
    for i in range(segs):
        bm.faces.new((top_rings[i][0], top_rings[i + 1][0], top_rings[i + 1][1], top_rings[i][1]))
        bm.faces.new((bot_rings[i][1], bot_rings[i + 1][1], bot_rings[i + 1][0], bot_rings[i][0]))
        bm.faces.new((bot_rings[i][0], top_rings[i][0], top_rings[i + 1][0], bot_rings[i + 1][0]))
        bm.faces.new((bot_rings[i][1], bot_rings[i + 1][1], top_rings[i + 1][1], top_rings[i][1]))
    bm.faces.new((bot_rings[0][0], bot_rings[0][1], top_rings[0][1], top_rings[0][0]))
    bm.faces.new((bot_rings[-1][1], bot_rings[-1][0], top_rings[-1][0], top_rings[-1][1]))
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new("plank")
    bm.to_mesh(me)
    bm.free()
    # UV strictly into painted sign/plank tile: x=[512..768], y=[768..1024] -> Blender UV u=[0.50..0.75], v=[0.00..0.25]
    uv = me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            uu = (co.x / max(0.1, length)) + 0.5
            vv = (co.y / max(0.1, width)) + 0.5
            uv.data[li].uv = (0.508 + max(0.0, min(1.0, uu)) * 0.234, 0.008 + max(0.0, min(1.0, vv)) * 0.234)
    obj = bpy.data.objects.new("plank", me)
    bpy.context.collection.objects.link(obj)
    obj.data.transform(Euler(rot).to_matrix().to_4x4())
    z_lo = min(v.co.z for v in obj.data.vertices)
    obj.data.transform(Matrix.Translation((loc[0], loc[1], -z_lo)))
    obj.data.update()
    return obj


def _make_reed_clump(count, origin_xyz, seed=1):
    """Dry bent flood reeds pushed against the upstream side of a driftwood tangle (grounded deep to avoid L35)."""
    rng = random.Random(seed)
    bm = bmesh.new()
    for _ in range(count):
        bx = origin_xyz[0] + rng.uniform(-0.85, 0.85)
        by = origin_xyz[1] + rng.uniform(-0.55, 0.55)
        # Every reed root starts flush at z = 0.00 before final burial shift so nothing floats!
        bz = 0.00
        yaw = rng.uniform(-0.9, 0.9)
        lean = rng.uniform(0.35, 0.95)
        h = rng.uniform(0.85, 1.75)
        w0 = rng.uniform(0.032, 0.055)
        segs = 4
        dx, dy = math.cos(yaw), math.sin(yaw)
        px, py = -dy, dx
        prev = None
        for s in range(segs + 1):
            t = s / segs
            bend = lean * (t ** 1.75)
            w = w0 * (1.0 - 0.82 * t)
            cx = bx + dx * bend
            cy = by + dy * bend
            cz = bz + h * t * (1.0 - 0.16 * bend)
            vl = bm.verts.new((cx - px * w, cy - py * w, cz))
            vr = bm.verts.new((cx + px * w, cy + py * w, cz))
            if prev is not None:
                bm.faces.new((prev[0], prev[1], vr, vl))
            prev = (vl, vr)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new("reeds")
    bm.to_mesh(me)
    bm.free()
    # UV strictly into reed straw tile: x=[768..1024], y=[768..1024] -> Blender UV u=[0.75..1.0], v=[0.00..0.25]
    uv = me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            uu = (co.x * 0.5) % 1.0
            vv = max(0.0, min(1.0, (co.z + 0.1) / 1.6))
            uv.data[li].uv = (0.758 + uu * 0.234, 0.008 + vv * 0.234)
    obj = bpy.data.objects.new("reeds", me)
    bpy.context.collection.objects.link(obj)
    return obj


def _export_wood_glb(obj, stem, out_dir=rc.OUT_DIR):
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
        export_image_format="JPEG",
        export_extras=False,
        export_animations=False,
        export_cameras=False,
        export_lights=False,
    )
    if out_dir == rc.OUT_DIR:
        share_sheet.share(path)
    tris = sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)
    print(f"DRIFT_EXPORT {stem}: {tris} tris ({os.path.getsize(path)} bytes) -> {path}")


def build_drift():
    # UV rects in Blender bottom-up UV space:
    UV_T1 = (0.0, 0.5, 0.5, 1.0)
    UV_T2 = (0.5, 0.5, 1.0, 1.0)
    UV_ROOT = (0.0, 0.0, 0.5, 0.5)
    UV_BR = (0.5, 0.25, 1.0, 0.5)

    configs = [
        # NO root_cluster_01 (its photogrammetry scan has a giant flat ground dirt disc!).
        # Grounded loc[2] offsets: 0.00 = resting flush/embedded in sand, >0 = slightly propped on another log.
        ("w1_drift_a", 4.8, 101, [
            ("dead_tree_trunk_02", 0, 760, UV_T2, 4.1, (-0.25, 0.0, 0.00), (0.06, 0.12, 0.18), (0.85, 0.85, 0.85)),
            ("dead_tree_trunk", 0, 520, UV_T1, 3.6, (0.55, 0.35, 0.02), (-0.12, 0.24, -0.52), (1.15, 1.15, 1.15)),
            ("dry_branches_medium_01", 0, 220, UV_BR, 2.2, (-1.10, -0.40, 0.00), (1.26, 0.42, 0.72), (1.1, 1.1, 1.1)),
            ("dry_branches_medium_01", 1, 200, UV_BR, 1.9, (0.30, 0.60, 0.00), (1.02, -0.56, -1.12), (1.15, 1.15, 1.15)),
            ("dry_branches_medium_01", 2, 180, UV_BR, 1.6, (1.35, -0.20, 0.00), (1.16, 0.36, 2.10), (1.05, 1.05, 1.05)),
        ], (1.35, 0.30, 0.045, (-0.25, -0.42, 0.18), (0.28, 0.42, -0.58)), 18, (-0.9, 0.2, 0.0)),

        ("w1_drift_b", 6.4, 202, [
            ("dead_tree_trunk_02", 0, 720, UV_T2, 5.1, (-0.35, 0.08, 0.00), (-0.06, 0.10, -0.18), (0.95, 0.90, 0.88)),
            ("dead_tree_trunk", 0, 480, UV_T1, 4.4, (0.72, -0.30, 0.02), (0.14, -0.20, 0.62), (1.15, 1.15, 1.15)),
            ("dead_tree_trunk", 0, 400, UV_T1, 3.4, (-1.50, 0.40, 0.00), (-0.18, -0.26, -0.85), (1.05, 1.05, 1.05)),
            ("dry_branches_medium_01", 0, 190, UV_BR, 2.4, (1.45, 0.50, 0.00), (1.14, 0.30, 1.4), (1.15, 1.15, 1.15)),
            ("dry_branches_medium_01", 1, 170, UV_BR, 2.0, (-0.80, -0.60, 0.00), (1.30, -0.42, -0.4), (1.1, 1.1, 1.1)),
            ("dry_branches_medium_01", 2, 160, UV_BR, 1.7, (0.20, 0.72, 0.00), (1.08, 0.52, -2.1), (1.1, 1.1, 1.1)),
        ], (1.65, 0.36, 0.05, (0.55, 0.48, 0.22), (-0.22, 0.48, 0.72)), 24, (-1.2, -0.4, 0.0)),

        ("w1_drift_c", 7.8, 303, [
            ("dead_tree_trunk_02", 0, 680, UV_T2, 6.0, (-0.45, 0.0, 0.00), (0.04, -0.09, 0.12), (1.0, 0.95, 0.92)),
            ("dead_tree_trunk", 0, 440, UV_T1, 5.0, (1.05, 0.38, 0.02), (-0.12, 0.22, -0.48), (1.2, 1.2, 1.2)),
            ("dead_tree_trunk_02", 0, 500, UV_T2, 3.8, (1.80, -0.35, 0.00), (0.14, -0.18, 0.86), (0.76, 0.74, 0.72)),
            ("tree_stump_01", 0, 360, UV_ROOT, 1.55, (-2.25, -0.32, 0.00), (0.45, -0.18, 0.95), (0.95, 0.95, 0.95)),
            ("dry_branches_medium_01", 0, 160, UV_BR, 2.5, (-0.9, 0.72, 0.00), (1.10, 0.45, -1.2), (1.2, 1.2, 1.2)),
            ("dry_branches_medium_01", 1, 150, UV_BR, 2.1, (0.65, -0.75, 0.00), (1.24, -0.35, 0.85), (1.15, 1.15, 1.15)),
            ("dry_branches_medium_01", 2, 150, UV_BR, 1.8, (2.25, 0.32, 0.00), (1.05, 0.55, 2.2), (1.1, 1.1, 1.1)),
        ], (1.85, 0.34, 0.05, (-0.85, -0.38, 0.24), (0.24, -0.44, 0.45)), 28, (0.8, -0.5, 0.0)),
    ]

    for stem, target_len, seed, parts, plank_spec, reed_cnt, reed_org in configs:
        rc.reset_scene()
        wood_mat = _make_wood_mat()
        objs = [_load_wood_part(*p) for p in parts]
        objs.append(_make_broken_plank(*plank_spec, seed=seed))
        objs.append(_make_reed_clump(reed_cnt, reed_org, seed=seed + 17))
        drift = rc.join_objects(objs, stem)
        # Scale footprint cleanly to target_len and embed bottom ~0.16 m into mud/sand
        xs = [v.co.x for v in drift.data.vertices]
        ys = [v.co.y for v in drift.data.vertices]
        zs = [v.co.z for v in drift.data.vertices]
        cx, cy = (min(xs) + max(xs)) * 0.5, (min(ys) + max(ys)) * 0.5
        span_xy = max(max(xs) - min(xs), max(ys) - min(ys))
        s = target_len / max(1e-4, span_xy)
        drift.data.transform(Matrix.Translation((-cx, -cy, -min(zs))))
        drift.data.transform(Matrix.Diagonal((s, s, s * 0.90, 1.0)))
        drift.data.transform(Matrix.Translation((0.0, 0.0, -0.18)))
        drift.data.materials.clear()
        drift.data.materials.append(wood_mat)
        for p in drift.data.polygons:
            p.material_index = 0
            p.use_smooth = False
        drift.data.update()
        rc.print_dims(drift, stem)

        # Keep every grounded log, limb, plank & reed; drop tiny decimation chips AND snap any remaining island base to exact z=-0.18 (silt line!)
        def _clean_and_seat(o, min_tris=4):
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bm.verts.ensure_lookup_table()
            vis = set()
            drop = []
            seat_shift = []
            g_z = min((v.co.z for v in bm.verts), default=-0.18)
            for v in bm.verts:
                if v.index in vis:
                    continue
                comp = []
                fs = set()
                st = [v]
                vis.add(v.index)
                while st:
                    c = st.pop()
                    comp.append(c)
                    for f in c.link_faces:
                        fs.add(f)
                    for e in c.link_edges:
                        ov = e.other_vert(c)
                        if ov.index not in vis:
                            vis.add(ov.index)
                            st.append(ov)
                if len(fs) < min_tris:
                    drop.extend(comp)
                else:
                    c_lo = min((cv.co.z for cv in comp), default=g_z)
                    if abs(c_lo - g_z) > 0.02:
                        seat_shift.append((comp, g_z - c_lo))
            for comp, dz in seat_shift:
                for cv in comp:
                    cv.co.z += dz
            if drop:
                bmesh.ops.delete(bm, geom=drop, context="VERTS")
            bm.to_mesh(o.data)
            bm.free()
            o.data.update()

        _clean_and_seat(drift, min_tris=4)
        _export_wood_glb(drift, stem)
        l1 = drift.copy(); l1.data = drift.data.copy(); bpy.context.collection.objects.link(l1)
        rc.decimate_to(l1, 900)
        _clean_and_seat(l1, min_tris=6)
        _export_wood_glb(l1, f"{stem}_lod1")
        l2 = l1.copy(); l2.data = l1.data.copy(); bpy.context.collection.objects.link(l2)
        rc.decimate_to(l2, 260)
        _clean_and_seat(l2, min_tris=24)
        rc.keep_largest_component(l2)
        _export_wood_glb(l2, f"{stem}_lod2")
        for o in (drift, l1, l2):
            bpy.data.objects.remove(o, do_unlink=True)


def main():
    if not os.path.exists(WOOD_ATLAS_PATH):
        raise FileNotFoundError(f"Missing shared wood sheet {WOOD_ATLAS_PATH}; run build_wood_atlas.py with python3 first")
    build_spires()
    build_drift()
    print("W1_SPIRES_DRIFT_DONE")


if __name__ == "__main__":
    main()
