"""Wave-3 Forge Track 4: Mojulo -> Blender UV2-Baked Worlds 1-3 Setting Props & Ally Clamp-Shackle.

Finishes the 4 bespoke Mojulo workbench GLBs (authored under tools/mojulo/*.json) in Blender:
  1. assets/models/world_props/w1_sluice_gauge_tower.glb  (Spillway riveted pressure-gauge & valve tower)
  2. assets/models/world_props/w2_dig_bore_thumper.glb    (Dig subterranean seismic thumper rig)
  3. assets/models/world_props/w3_highdraft_wind_pylon.glb (Highdraft anemometer & tether mast)
  4. assets/models/ally_husk/ally_clamp_shackle.glb       (Industrial rescue clamp-shackle ring)

Each asset is:
  - Imported from its Mojulo workbench lit GLB (--mojulo-dir)
  - Colour-matched to canon src/core/palette.gd hexes (solves Mojulo BLK-12 sRGB->linear,
    zero HAZARD #ff5a3c, zero KINDNESS #d936b0)
  - Split cleanly into at most 2 material slots: `hydraulic` (vertex-colour metallic) +
    `cons_amber_rim` (warm emissive AMBER #e5a044 beacon/spark)
  - Welded, normal-recalculated, grounded at minZ = 0.0, and budget-fit (<= 2000 tris,
    <= 4600 verts, <= 2 draws, `prop` class in assets/asset_budgets.json)
  - UV2-baked (`Bake` UV layer + vertex-colour AO/curvature wear) via `polish.bake()`
  - Optionally rendered to 4-angle turnaround contact sheets (--render DIR)

Run headless on ahana:
  /home/andrew/.local/bin/blender -b --factory-startup --python-exit-code 1 \
    -P sketches/core-loop/tools/blender/tom3_world_props_finish.py -- \
    --mojulo-dir /tmp/tom3_mojulo_raw --out-models /tmp/tom3_out [--render /tmp/tom3_renders]
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.normpath(os.path.join(HERE, "..")))

import common
import palette_gd
import polish

# Canon palette.gd hexes (strictly zero HAZARD #ff5a3c, zero KINDNESS #d936b0)
CANON_HEXES = {
    "SAND": palette_gd.HEX["SAND"],
    "SANDSTONE": palette_gd.HEX["SANDSTONE"],
    "RUST": palette_gd.HEX["RUST"],
    "COPPER": palette_gd.HEX["COPPER"],
    "CHARCOAL": palette_gd.HEX["CHARCOAL"],
    "VERDIGRIS": palette_gd.HEX["VERDIGRIS"],
    "AMBER": palette_gd.HEX["AMBER"],
    "BRASS": palette_gd.HEX["BRASS"],
    "STEEL": palette_gd.HEX["STEEL"],
    "MAST_STEEL": palette_gd.HEX["MAST_STEEL"],
}
FORBIDDEN = {palette_gd.HEX["HAZARD"], palette_gd.HEX["KINDNESS"]}
assert set(CANON_HEXES.values()).isdisjoint(FORBIDDEN), "Forbidden palette hex present"

AMBER_HEX = CANON_HEXES["AMBER"]
METAL = "hydraulic"
AMBER_GLOW = "cons_amber_rim"

TRIS_CAP = 2000
VERTS_CAP = 4600
DRAWS_CAP = 2
DECIMATE_TRIGGER = 1920
DECIMATE_TARGET = 1800

ASSETS = {
    "w1_sluice_gauge_tower": {
        "subdir": "world_props",
        "polish": {"detail": 1, "bevel": 0.0, "ao_strength": 0.36, "ao_reach": 0.55, "edge": 0.14},
        "sockets": {
            "SocketBase": (0.0, 0.0, 0.0),
            "SocketDial": (0.0, -0.38, 2.44),
            "SocketValve": (0.68, 0.0, 1.28),
            "SocketBeacon": (0.0, 0.0, 3.26),
        },
        "cam_dist": 5.2,
    },
    "w2_dig_bore_thumper": {
        "subdir": "world_props",
        "polish": {"detail": 1, "bevel": 0.0, "ao_strength": 0.38, "ao_reach": 0.55, "edge": 0.14},
        "sockets": {
            "SocketBase": (0.0, 0.0, 0.0),
            "SocketAnvil": (0.0, 0.0, 0.22),
            "SocketBeacon": (0.0, 0.0, 2.76),
        },
        "cam_dist": 4.8,
    },
    "w3_highdraft_wind_pylon": {
        "subdir": "world_props",
        "polish": {"detail": 1, "bevel": 0.0, "ao_strength": 0.34, "ao_reach": 0.50, "edge": 0.14},
        "sockets": {
            "SocketBase": (0.0, 0.0, 0.0),
            "SocketTether": (0.58, 0.0, 0.26),
            "SocketAnemometer": (0.0, 0.0, 3.24),
            "SocketBeacon": (0.0, 0.0, 3.74),
        },
        "cam_dist": 6.0,
    },
    "ally_clamp_shackle": {
        "subdir": "ally_husk",
        "polish": {"detail": 1, "bevel": 0.0, "ao_strength": 0.34, "ao_reach": 0.38, "edge": 0.15},
        "sockets": {
            "SocketPin": (0.0, 0.0, 0.18),
            "SocketClamp": (0.0, 0.0, 0.80),
            "SocketSpark": (0.0, 0.0, 0.96),
        },
        "cam_dist": 2.1,
    },
}


def _parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    opts = {
        "mojulo_dir": None,
        "out_models": common.MODELS,
        "render": None,
    }
    i = 0
    while i < len(argv):
        if argv[i] == "--mojulo-dir" and i + 1 < len(argv):
            opts["mojulo_dir"] = argv[i + 1]
            i += 2
        elif argv[i] == "--out-models" and i + 1 < len(argv):
            opts["out_models"] = argv[i + 1]
            i += 2
        elif argv[i] == "--render" and i + 1 < len(argv):
            opts["render"] = argv[i + 1]
            i += 2
        else:
            i += 1
    return opts


def _register_slots():
    common.SLOTS[METAL] = {"vc": True, "rough": 0.42, "metal": 0.48}
    common.SLOTS[AMBER_GLOW] = {"color": AMBER_HEX, "rough": 0.30, "metal": 0.15, "emit": 1.25}


def _linear_to_srgb_ch(x):
    x = max(0.0, min(1.0, x))
    return 12.92 * x if x <= 0.0031308 else 1.055 * (x ** (1.0 / 2.4)) - 0.055


def _nearest_canon_hex(rgb_vals):
    """Match an imported RGB triple (testing both as-is sRGB and linear->sRGB)
    to the nearest canon palette.gd hex."""
    candidates = [
        rgb_vals,
        tuple(_linear_to_srgb_ch(c) for c in rgb_vals),
    ]
    best_hex = CANON_HEXES["STEEL"]
    best_d = 1e9
    for cand in candidates:
        for hx in CANON_HEXES.values():
            ref = common.srgb(hx)
            d = sum((cand[i] - ref[i]) ** 2 for i in range(3))
            if d < best_d:
                best_d = d
                best_hex = hx
    return best_hex


def _face_canon_hexes(obj):
    """Return a list of canonical palette hexes, one per polygon of obj.
    Reads per-face vertex colour from Mojulo's COLOR_0 attribute (handling both
    CORNER and POINT domains, solving BLK-12 sRGB->linear), falling back to
    material Base Color if no colour attribute exists."""
    me = obj.data
    n_polys = len(me.polygons)
    fallback_hex = CANON_HEXES["STEEL"]
    for mat in me.materials:
        if mat and mat.use_nodes:
            bsdf = mat.node_tree.nodes.get("Principled BSDF")
            if bsdf:
                c = bsdf.inputs["Base Color"].default_value
                fallback_hex = _nearest_canon_hex((c[0], c[1], c[2]))
                break

    if not me.color_attributes:
        return [fallback_hex] * n_polys

    attr = me.color_attributes[0]
    domain = attr.domain
    data = attr.data
    out = []
    for poly in me.polygons:
        r = g = b = 0.0
        cnt = 0
        if domain == "CORNER":
            for li in poly.loop_indices:
                c = data[li].color
                r += c[0]
                g += c[1]
                b += c[2]
                cnt += 1
        elif domain == "POINT":
            for vi in poly.vertices:
                c = data[vi].color
                r += c[0]
                g += c[1]
                b += c[2]
                cnt += 1
        if cnt > 0:
            out.append(_nearest_canon_hex((r / cnt, g / cnt, b / cnt)))
        else:
            out.append(fallback_hex)
    return out


def _ground_root(root):
    bpy.context.view_layer.update()
    lo_z = math.inf
    for o in common.tree(root):
        if o.type != "MESH":
            continue
        for v in o.data.vertices:
            wz = (o.matrix_world @ v.co).z
            if wz < lo_z:
                lo_z = wz
    if math.isfinite(lo_z) and abs(lo_z) > 1e-6:
        for o in root.children:
            if o.type == "MESH":
                o.location.z -= lo_z
        bpy.context.view_layer.update()


def _finish_asset(name, cfg, mojulo_dir):
    raw_path = os.path.join(mojulo_dir, f"{name}.glb")
    if not os.path.isfile(raw_path):
        raise FileNotFoundError(f"Missing Mojulo raw GLB: {raw_path}")

    common.reset()
    _register_slots()
    polish.enable(**cfg["polish"])

    bpy.ops.import_scene.gltf(filepath=raw_path)
    bpy.context.view_layer.update()

    imported_meshes = []
    for o in bpy.context.scene.objects:
        if o.type != "MESH" or len(o.data.polygons) == 0:
            continue
        # Strip Mojulo workbench's studio measurement grid slab (node "static" sitting below z=0)
        zs = [(o.matrix_world @ v.co).z for v in o.data.vertices]
        if o.name == "static" or (max(zs) < -1e-4 and (max(zs) - min(zs)) < 0.02):
            continue
        imported_meshes.append(o)
    if not imported_meshes:
        raise RuntimeError(f"No meshes imported from {raw_path}")

    # Build one unified bmesh with clean canon linear vertex colors & 2 material slots
    bm = bmesh.new()
    col_layer = bm.loops.layers.float_color.new("Color")
    slots = [METAL, AMBER_GLOW]

    for src_obj in imported_meshes:
        face_hexes = _face_canon_hexes(src_obj)

        sub = bmesh.new()
        sub.from_mesh(src_obj.data)
        bmesh.ops.transform(sub, matrix=src_obj.matrix_world, verts=sub.verts)

        # Tag each face with its canon hex index BEFORE remove_doubles / recalc
        hex_list = sorted(set(face_hexes))
        hex_to_idx = {h: i for i, h in enumerate(hex_list)}
        tag_layer = sub.faces.layers.int.new("canon_hex")
        sub.faces.ensure_lookup_table()
        for f, hx in zip(sub.faces, face_hexes):
            f[tag_layer] = hex_to_idx[hx]

        bmesh.ops.remove_doubles(sub, verts=sub.verts, dist=1e-4)
        bmesh.ops.recalc_face_normals(sub, faces=sub.faces[:])
        sub.verts.index_update()

        # Copy vertices & faces into unified bm
        vmap = {}
        for v in sub.verts:
            vmap[v.index] = bm.verts.new(v.co)
        for f in sub.faces:
            hx = hex_list[f[tag_layer]]
            is_amber = (hx == AMBER_HEX)
            mat_idx = 1 if is_amber else 0
            lin_rgba = common.rgba(hx)
            try:
                nf = bm.faces.new([vmap[v.index] for v in f.verts])
            except ValueError:
                continue
            nf.material_index = mat_idx
            nf.smooth = True
            for loop in nf.loops:
                loop[col_layer] = lin_rgba
        sub.free()

    # Remove all imported scene objects
    for o in list(bpy.context.scene.objects):
        bpy.data.objects.remove(o, do_unlink=True)

    # Clean up and mark sharp edges (> 50 deg)
    bm.normal_update()
    bmesh.ops.dissolve_degenerate(bm, dist=1e-5, edges=bm.edges[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:], quad_method="FIXED", ngon_method="EAR_CLIP")
    for f in bm.faces:
        f.smooth = True
    for e in bm.edges:
        if len(e.link_faces) == 2:
            ang = math.degrees(e.link_faces[0].normal.angle(e.link_faces[1].normal, 0.0))
            e.smooth = ang <= 50.0
        else:
            e.smooth = False

    root = common.empty(name)
    mesh = bpy.data.meshes.new(name + "_mesh")
    bm.to_mesh(mesh)
    bm.free()

    for slot in slots:
        mesh.materials.append(common.material(slot))
    if mesh.color_attributes.get("Color") is not None:
        mesh.color_attributes.active_color = mesh.color_attributes["Color"]
        mesh.color_attributes.render_color_index = mesh.color_attributes.active_color_index

    obj = bpy.data.objects.new(name + "_mesh", mesh)
    bpy.context.scene.collection.objects.link(obj)
    common.place(obj, (0, 0, 0), root)

    # Budget-fit decimation if Mojulo raw mesh exceeds prop tris cap
    raw_tris = common.tris(obj)
    if raw_tris > DECIMATE_TRIGGER:
        ratio = max(0.05, min(0.95, DECIMATE_TARGET / float(raw_tris)))
        mod = obj.modifiers.new("BudgetFit", "DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.modifier_apply(modifier=mod.name)
        obj.select_set(False)

        # Re-ensure active color attribute & sharp edges after decimate
        me2 = obj.data
        if me2.color_attributes.get("Color") is not None:
            me2.color_attributes.active_color = me2.color_attributes["Color"]
            me2.color_attributes.render_color_index = me2.color_attributes.active_color_index

    # Drop unused materials (e.g., if an asset had no amber faces)
    used_mats = {p.material_index for p in obj.data.polygons}
    if len(used_mats) < len(obj.data.materials):
        for idx in reversed(range(len(obj.data.materials))):
            if idx not in used_mats:
                obj.data.materials.pop(index=idx)

    _ground_root(root)

    # Add sockets
    for sname, sloc in cfg["sockets"].items():
        common.empty(sname, loc=sloc, parent=root)

    return root, obj, raw_tris


def _render_turnaround_sheet(root, obj, name, out_dir, cam_dist):
    """Render 4-angle (0, 90, 180, 270 deg) CPU Cycles stills and stitch into a 2x2 PNG sheet."""
    os.makedirs(out_dir, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = False
    scene.render.resolution_x = 512
    scene.render.resolution_y = 512
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "Standard"

    world = bpy.data.worlds.new("preview") if scene.world is None else scene.world
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = common.rgba(common.mix("sandstone", "bone", 0.45))
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.85

    # Ground plane
    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 0, 0))
    ground = bpy.context.active_object
    ground.data.materials.append(common._flat("ground", "sandstone"))

    # Key + fill sun
    sun_data = bpy.data.lights.new("sun_key", "SUN")
    sun_data.energy = 3.0
    sun_obj = bpy.data.objects.new("sun_key", sun_data)
    sun_obj.rotation_euler = (math.radians(48), math.radians(12), math.radians(38))
    scene.collection.objects.link(sun_obj)

    fill_data = bpy.data.lights.new("sun_fill", "SUN")
    fill_data.energy = 1.0
    fill_obj = bpy.data.objects.new("sun_fill", fill_data)
    fill_obj.rotation_euler = (math.radians(60), math.radians(-20), math.radians(-140))
    scene.collection.objects.link(fill_obj)

    cam_data = bpy.data.cameras.new("cam")
    cam_data.lens = 50.0
    cam = bpy.data.objects.new("cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam

    bpy.context.view_layer.update()
    lo = [min((obj.matrix_world @ v.co)[i] for v in obj.data.vertices) for i in range(3)]
    hi = [max((obj.matrix_world @ v.co)[i] for v in obj.data.vertices) for i in range(3)]
    target = Vector(((lo[0] + hi[0]) * 0.5, (lo[1] + hi[1]) * 0.5, (lo[2] + hi[2]) * 0.5))

    pitch = math.radians(22.0)
    cam.location = target + Vector((0.0, -cam_dist * math.cos(pitch), cam_dist * math.sin(pitch)))
    common._look(cam, target)

    yaws = (0, 90, 180, 270)
    frame_paths = []
    for yaw in yaws:
        root.rotation_euler = (0.0, 0.0, math.radians(yaw))
        fp = os.path.join(out_dir, f"{name}_{yaw:03d}.png")
        scene.render.filepath = fp
        bpy.ops.render.render(write_still=True)
        frame_paths.append(fp)
    root.rotation_euler = (0.0, 0.0, 0.0)

    # Stitch 2x2 contact sheet natively in Blender Image API (zero external ImageMagick dependency)
    imgs = [bpy.data.images.load(p) for p in frame_paths]
    w, h = imgs[0].size[0], imgs[0].size[1]
    sheet = bpy.data.images.new(f"{name}_sheet", width=w * 2, height=h * 2, alpha=False)
    dst = [0.0] * (w * 2 * h * 2 * 4)
    # Placements: top-left=0, top-right=90, bottom-left=180, bottom-right=270 (Blender Y is bottom-up)
    offsets = [(0, h), (w, h), (0, 0), (w, 0)]
    for img, (ox, oy) in zip(imgs, offsets):
        px = list(img.pixels)
        for row in range(h):
            src_start = row * w * 4
            dst_start = ((oy + row) * (w * 2) + ox) * 4
            dst[dst_start:dst_start + w * 4] = px[src_start:src_start + w * 4]
    sheet.pixels = dst
    sheet_path = os.path.join(out_dir, f"{name}_turnaround.png")
    sheet.filepath_raw = sheet_path
    sheet.file_format = "PNG"
    sheet.save()
    print(f"SHEET {sheet_path}")
    return sheet_path


def main():
    opts = _parse_args()
    if not opts["mojulo_dir"]:
        raise SystemExit("Usage: blender -b -P tom3_world_props_finish.py -- --mojulo-dir DIR [--out-models DIR] [--render DIR]")

    for name, cfg in ASSETS.items():
        root, obj, raw_tris = _finish_asset(name, cfg, opts["mojulo_dir"])
        out_path = os.path.join(opts["out_models"], cfg["subdir"], f"{name}.glb")
        common.export(root, out_path)

        tris = common.tris(obj)
        verts = len(obj.data.vertices)
        draws = len(obj.data.materials)
        uv_count = len(obj.data.uv_layers)
        lo = [min((obj.matrix_world @ v.co)[i] for v in obj.data.vertices) for i in range(3)]
        hi = [max((obj.matrix_world @ v.co)[i] for v in obj.data.vertices) for i in range(3)]
        dims = [hi[i] - lo[i] for i in range(3)]
        size_kb = os.path.getsize(out_path) / 1024.0
        print(
            f"PROP {name:26s} raw={raw_tris:4d}T -> {tris:4d}T {verts:4d}V {draws}D "
            f"UV={uv_count} size=({dims[0]:.2f}, {dims[1]:.2f}, {dims[2]:.2f})m "
            f"minZ={lo[2]:.4f} {size_kb:.1f}KB"
        )
        assert tris <= TRIS_CAP, f"{name}: {tris} tris exceeds {TRIS_CAP}"
        assert verts <= VERTS_CAP, f"{name}: {verts} verts exceeds {VERTS_CAP}"
        assert draws <= DRAWS_CAP, f"{name}: {draws} draws exceeds {DRAWS_CAP}"
        assert uv_count >= 2, f"{name}: expected >= 2 UV layers (UV2 bake), got {uv_count}"
        assert abs(lo[2]) < 1e-3, f"{name}: minZ {lo[2]} not grounded at 0"
        assert size_kb < 50 * 1024, f"{name}: file size {size_kb:.1f}KB exceeds 50MB"

        if opts["render"]:
            _render_turnaround_sheet(root, obj, name, opts["render"], cfg["cam_dist"])


if __name__ == "__main__":
    main()
