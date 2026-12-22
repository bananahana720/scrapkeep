"""Build the Dam's four real-size storytelling scenes (Part B replacement).

Each scene exports to sketches/core-loop/assets/models/park/scenes/dam/<id>{,_lod1,_lod2}.glb:
  - Real-world metre dimensions (table 0.7 m, cup 0.09 m, drum 0.58x0.88 m, post 2.6-3.35 m).
  - Real chamfers (3-8 mm), zero embedded textures, metre-scale box UV0, <= 4 PBR material slots.
  - One Hit_<what> pivot node positioned on the real hinge, rotated around local X.
  - <= 12,000 triangles at LOD0, clean _lod1 (~50%) and _lod2 (~22%).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/scenes/build_dam_scenes.py
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
SKETCH_ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
OUT_DIR = os.path.join(SKETCH_ROOT, "assets", "models", "park", "scenes", "dam")

if os.path.join(SKETCH_ROOT, "tools", "blender", "rubble") not in sys.path:
    sys.path.insert(0, os.path.join(SKETCH_ROOT, "tools", "blender", "rubble"))
import build_rubble_common as rc  # noqa: E402


# Named PBR material slots mapped at runtime by park_scenes.gd to origin/t3/look-materials tiles.
MAT_DEFS = {
    "w1_timber": (0.40, 0.28, 0.18, 1.0, 0.88, 0.0),
    "w1_timber_beam": (0.34, 0.23, 0.15, 1.0, 0.90, 0.0),
    "w1_teal_paint": (0.24, 0.42, 0.42, 1.0, 0.68, 0.18),
    "w1_signal_orange": (0.72, 0.30, 0.16, 1.0, 0.62, 0.10),
    "nb3_w1_sluice_iron": (0.22, 0.22, 0.24, 1.0, 0.72, 0.76),
    "w3_cast_bronze": (0.68, 0.50, 0.22, 1.0, 0.42, 0.88),
    "nb3_w3_sailcloth_canopy": (0.80, 0.77, 0.70, 1.0, 0.92, 0.0),
    "w1_mooring_rope": (0.46, 0.38, 0.26, 1.0, 0.94, 0.0),
}


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(slot):
    m = bpy.data.materials.get(slot)
    if m is None:
        r, g, b, a, rough, metal = MAT_DEFS[slot]
        m = bpy.data.materials.new(slot)
        m.use_nodes = True
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (r, g, b, a)
            bsdf.inputs["Roughness"].default_value = rough
            bsdf.inputs["Metallic"].default_value = metal
    return m


def box_uv(me, scale=0.85):
    uv = me.uv_layers[0] if me.uv_layers else me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        n = p.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            if az >= ax and az >= ay:
                uv.data[li].uv = (co.x * scale, co.y * scale)
            elif ax >= ay:
                uv.data[li].uv = (co.y * scale, co.z * scale)
            else:
                uv.data[li].uv = (co.x * scale, co.z * scale)


def chamfer_box(name, size, loc=(0, 0, 0), rot=(0, 0, 0), bevel=0.006, slot="w1_timber"):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if bevel > 0.0:
        mod = o.modifiers.new("Bev", "BEVEL")
        mod.width = bevel
        mod.segments = 1
        bpy.ops.object.modifier_apply(modifier=mod.name)
    o.data.materials.clear()
    o.data.materials.append(mat(slot))
    return o


def cyl(name, radius, depth, verts=16, loc=(0, 0, 0), rot=(0, 0, 0), slot="nb3_w1_sluice_iron", bevel=0.004):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if bevel > 0.0:
        mod = o.modifiers.new("Bev", "BEVEL")
        mod.width = bevel
        mod.segments = 1
        bpy.ops.object.modifier_apply(modifier=mod.name)
    o.data.materials.clear()
    o.data.materials.append(mat(slot))
    return o


def hollow_cyl(name, r_out, r_in, depth, segs=18, loc=(0, 0, 0), rot=(0, 0, 0), slot="nb3_w1_sluice_iron"):
    bm = bmesh.new()
    h = depth * 0.5
    to = [bm.verts.new((math.cos(i * math.tau / segs) * r_out, math.sin(i * math.tau / segs) * r_out, h)) for i in range(segs)]
    bo = [bm.verts.new((math.cos(i * math.tau / segs) * r_out, math.sin(i * math.tau / segs) * r_out, -h)) for i in range(segs)]
    ti = [bm.verts.new((math.cos(i * math.tau / segs) * r_in, math.sin(i * math.tau / segs) * r_in, h)) for i in range(segs)]
    bi = [bm.verts.new((math.cos(i * math.tau / segs) * r_in, math.sin(i * math.tau / segs) * r_in, -h)) for i in range(segs)]
    for i in range(segs):
        ni = (i + 1) % segs
        bm.faces.new((bo[i], bo[ni], to[ni], to[i]))
        bm.faces.new((bi[ni], bi[i], ti[i], ti[ni]))
        bm.faces.new((to[i], to[ni], ti[ni], ti[i]))
        bm.faces.new((bi[i], bi[ni], bo[ni], bo[i]))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = rot
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    o.data.materials.append(mat(slot))
    return o


def rope_tube(name, points, radius=0.014, sides=8, slot="w1_mooring_rope"):
    bm = bmesh.new()
    rings = []
    for idx, pt in enumerate(points):
        p = Vector(pt)
        if idx == 0:
            tan = (Vector(points[1]) - p).normalized()
        elif idx == len(points) - 1:
            tan = (p - Vector(points[-2])).normalized()
        else:
            tan = (Vector(points[idx + 1]) - Vector(points[idx - 1])).normalized()
        up = Vector((0, 0, 1)) if abs(tan.z) < 0.9 else Vector((1, 0, 0))
        side = tan.cross(up).normalized()
        up = side.cross(tan).normalized()
        rings.append([bm.verts.new(p + (side * math.cos(k * math.tau / sides) + up * math.sin(k * math.tau / sides)) * radius) for k in range(sides)])
    for i in range(len(rings) - 1):
        for k in range(sides):
            nk = (k + 1) % sides
            bm.faces.new((rings[i][k], rings[i][nk], rings[i + 1][nk], rings[i + 1][k]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(mat(slot))
    return o


def join_parts(parts, name, origin=None, uv_scale=0.95):
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = name
    obj.data.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if origin is not None:
        ox, oy, oz = origin
        obj.data.transform(Matrix.Translation((-ox, -oy, -oz)))
        obj.location = (ox, oy, oz)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(obj.data)
    bm.free()
    box_uv(obj.data, scale=uv_scale)
    for p in obj.data.polygons:
        p.use_smooth = False
    obj.data.update()
    return obj


def export_scene_lods(stem, static_obj, hit_obj, hit_pivot, root_empty_name=None):
    os.makedirs(OUT_DIR, exist_ok=True)
    # Seat combined bottom slightly at z = 0 in Blender (Y-up after export).
    def tris_of(o):
        return sum(max(0, len(p.vertices) - 2) for p in o.data.polygons)

    def _export_one(s_obj, h_obj, suffix):
        root = bpy.data.objects.new(root_empty_name or stem, None)
        bpy.context.collection.objects.link(root)
        s_obj.parent = root
        h_obj.parent = root
        bpy.ops.object.select_all(action="DESELECT")
        for t in (root, s_obj, h_obj):
            t.select_set(True)
        bpy.context.view_layer.objects.active = root
        path = os.path.join(OUT_DIR, f"{stem}{suffix}.glb")
        bpy.ops.export_scene.gltf(
            filepath=path, export_format="GLB", use_selection=True,
            export_yup=True, export_apply=True, export_materials="EXPORT",
            export_normals=True, export_texcoords=True, export_extras=False,
            export_animations=False, export_cameras=False, export_lights=False,
        )
        total = tris_of(s_obj) + tris_of(h_obj)
        slots = sorted({m.name for m in list(s_obj.data.materials) + list(h_obj.data.materials) if m})
        print(f"SCENE_EXPORT {stem}{suffix}: {total} tris (static={tris_of(s_obj)}, hit={tris_of(h_obj)}), slots={len(slots)} {slots}, {os.path.getsize(path)} B")
        bpy.data.objects.remove(root, do_unlink=True)

    _export_one(static_obj, hit_obj, "")
    base_s = tris_of(static_obj)
    base_h = tris_of(hit_obj)
    for suf, frac in (("_lod1", 0.50), ("_lod2", 0.22)):
        ds = static_obj.copy(); ds.data = static_obj.data.copy()
        dh = hit_obj.copy(); dh.data = hit_obj.data.copy()
        ds.name = static_obj.name; dh.name = hit_obj.name
        bpy.context.collection.objects.link(ds)
        bpy.context.collection.objects.link(dh)
        tgt_s = max(60, int(base_s * frac))
        tgt_h = max(24, int(base_h * frac))
        if base_s > tgt_s:
            rc.decimate_to(ds, tgt_s, allow_voxel=False)
        if base_h > tgt_h:
            rc.decimate_to(dh, tgt_h, allow_voxel=False)
        ds.data.validate(clean_customdata=False)
        dh.data.validate(clean_customdata=False)
        _export_one(ds, dh, suf)
        bpy.data.objects.remove(ds, do_unlink=True)
        bpy.data.objects.remove(dh, do_unlink=True)


# ---------- Scene 1: dam_gate_crew_break (Hit_bell, axis X) ----------

def build_gate_crew_break():
    reset_scene()
    s = []
    # Two real cable drums supporting plank table (0.66 m drum height + 0.05 m plank = 0.71 m).
    for dx in (-0.64, 0.64):
        s.append(cyl("d_bot", 0.34, 0.05, 18, (dx, 0.0, 0.025), slot="w1_timber", bevel=0.005))
        s.append(cyl("d_core", 0.20, 0.56, 16, (dx, 0.0, 0.33), slot="nb3_w1_sluice_iron", bevel=0.004))
        s.append(cyl("d_top", 0.34, 0.05, 18, (dx, 0.0, 0.635), slot="w1_timber", bevel=0.005))
        for ang in (0.0, 1.57, 3.14, 4.71):
            s.append(cyl("bolt", 0.016, 0.065, 6, (dx + math.cos(ang) * 0.14, math.sin(ang) * 0.14, 0.64), slot="nb3_w1_sluice_iron", bevel=0.002))
    # Table plank across drums (1.85 x 0.54 x 0.05 m)
    s.append(chamfer_box("plank_a", (1.86, 0.26, 0.05), (0.0, -0.135, 0.685), (0, 0, 0.01), 0.006, "w1_timber"))
    s.append(chamfer_box("plank_b", (1.84, 0.26, 0.05), (0.02, 0.135, 0.685), (0, 0, -0.01), 0.006, "w1_timber"))

    # Two sitting crates (0.38 m high).
    for cx, cy, yaw in ((-0.52, -0.78, 0.12), (0.48, -0.72, -0.18)):
        s.append(chamfer_box("crate_body", (0.42, 0.36, 0.34), (cx, cy, 0.17), (0, 0, yaw), 0.006, "w1_timber"))
        s.append(chamfer_box("crate_lid", (0.44, 0.38, 0.035), (cx, cy, 0.357), (0, 0, yaw), 0.005, "w1_timber"))

    # Cut oil drum stove (0.58 m dia x 0.52 m tall) + iron legs + pot on grate.
    sx, sy = 1.48, 0.22
    s.append(hollow_cyl("stove_drum", 0.29, 0.272, 0.44, 20, (sx, sy, 0.32), slot="nb3_w1_sluice_iron"))
    s.append(cyl("stove_base", 0.28, 0.02, 18, (sx, sy, 0.11), slot="nb3_w1_sluice_iron", bevel=0.002))
    for k in range(3):
        a = k * math.tau / 3.0 + 0.3
        s.append(chamfer_box("leg", (0.04, 0.025, 0.12), (sx + math.cos(a) * 0.27, sy + math.sin(a) * 0.27, 0.06), (0, 0, a), 0.003, "nb3_w1_sluice_iron"))
    for gy in (-0.12, 0.0, 0.12):
        s.append(cyl("grate", 0.012, 0.56, 6, (sx, sy + gy, 0.55), (0, math.pi * 0.5, 0.15), "nb3_w1_sluice_iron", bevel=0.001))
    # Cooking pot on stove (0.26 m dia x 0.20 m tall)
    s.append(hollow_cyl("pot", 0.13, 0.118, 0.19, 16, (sx, sy, 0.65), slot="nb3_w1_sluice_iron"))
    s.append(cyl("pot_lid", 0.135, 0.022, 16, (sx, sy, 0.755), slot="w1_teal_paint", bevel=0.004))
    s.append(chamfer_box("pot_knob", (0.04, 0.04, 0.03), (sx, sy, 0.78), (0, 0, 0), 0.004, "w3_cast_bronze"))

    # Cups (0.09 m) + lunch tin (0.26 m) on plank table (top z = 0.71 m).
    for mx, my, slot_m in ((-0.26, -0.06, "w1_teal_paint"), (0.14, 0.11, "w3_cast_bronze")):
        s.append(hollow_cyl("cup", 0.045, 0.038, 0.092, 12, (mx, my, 0.756), slot=slot_m))
        s.append(cyl("cup_bot", 0.042, 0.012, 12, (mx, my, 0.716), slot=slot_m, bevel=0.001))
        s.append(chamfer_box("handle", (0.03, 0.012, 0.055), (mx + 0.052, my, 0.756), (0, 0, 0), 0.002, slot_m))
    # Lunch tin
    s.append(chamfer_box("tin_base", (0.26, 0.15, 0.12), (-0.54, 0.08, 0.77), (0, 0, 0.24), 0.005, "w1_teal_paint"))
    s.append(chamfer_box("tin_lid", (0.27, 0.16, 0.04), (-0.54, 0.08, 0.845), (0.06, 0, 0.24), 0.006, "w1_teal_paint"))
    s.append(chamfer_box("tin_bail", (0.12, 0.012, 0.055), (-0.54, 0.08, 0.885), (0, 0, 0.24), 0.002, "nb3_w1_sluice_iron"))

    # Shift-bell post (tall outline: 2.68 m tall) + bracket arm.
    px, py = -1.28, 0.36
    s.append(chamfer_box("post_foot", (0.34, 0.34, 0.10), (px, py, 0.05), (0, 0, 0), 0.008, "nb3_w1_sluice_iron"))
    s.append(chamfer_box("post", (0.14, 0.14, 2.64), (px, py, 1.37), (0, 0, 0), 0.008, "w1_timber"))
    s.append(chamfer_box("arm", (0.58, 0.08, 0.09), (px + 0.29, py, 2.42), (0, 0, 0), 0.006, "nb3_w1_sluice_iron"))
    s.append(chamfer_box("brace", (0.48, 0.06, 0.06), (px + 0.22, py, 2.22), (0, -0.78, 0), 0.005, "nb3_w1_sluice_iron"))
    s.append(chamfer_box("cap", (0.20, 0.20, 0.05), (px, py, 2.70), (0, 0, 0), 0.005, "w1_teal_paint"))

    static_obj = join_parts(s, "Static_dam_gate_crew_break")

    # Hit_bell: brass shift bell hanging from bracket pivot (origin on hinge pin, swings on X).
    pivot = (px + 0.48, py, 2.36)
    hb = []
    # Yoke + strap
    hb.append(chamfer_box("yoke", (0.06, 0.04, 0.08), (pivot[0], pivot[1], pivot[2] - 0.03), (0, 0, 0), 0.003, "nb3_w1_sluice_iron"))
    # Flared bronze bell rings
    bell_rings = [
        (0.06, 0.09, 0.06), (0.09, 0.11, 0.09), (0.11, 0.14, 0.09), (0.14, 0.18, 0.06),
    ]
    z_cur = pivot[2] - 0.07
    for r_top, r_bot, h in bell_rings:
        bpy.ops.mesh.primitive_cone_add(vertices=18, radius1=r_bot, radius2=r_top, depth=h, location=(pivot[0], pivot[1], z_cur - h * 0.5))
        seg = bpy.context.active_object
        seg.data.materials.append(mat("w3_cast_bronze"))
        hb.append(seg)
        z_cur -= h
    hb.append(cyl("clapper", 0.025, 0.06, 10, (pivot[0], pivot[1], z_cur - 0.02), slot="nb3_w1_sluice_iron", bevel=0.003))
    hit_obj = join_parts(hb, "Hit_bell", origin=pivot, uv_scale=1.6)
    export_scene_lods("dam_gate_crew_break", static_obj, hit_obj, pivot)


# ---------- Scene 2: dam_stoplog_rack (Hit_top_log, axis X) ----------

def build_stoplog_rack():
    reset_scene()
    s = []
    # Concrete-pad sloped timber cradle bunks for stoplogs (2.2 m wide rack).
    for rx in (-1.10, 1.10):
        s.append(chamfer_box("bunk_pad", (0.28, 1.95, 0.14), (rx, 0.0, 0.07), (0, 0, 0), 0.008, "nb3_w1_sluice_iron"))
        s.append(chamfer_box("bunk_beam", (0.22, 1.85, 0.22), (rx, 0.0, 0.25), (0.04, 0, 0), 0.008, "w1_timber_beam"))
        s.append(chamfer_box("stop_f", (0.22, 0.14, 0.24), (rx, -0.84, 0.42), (0, 0, 0), 0.006, "w1_signal_orange"))
        s.append(chamfer_box("stop_b", (0.22, 0.14, 0.42), (rx, 0.84, 0.50), (0, 0, 0), 0.006, "nb3_w1_sluice_iron"))

    # Bottom row of 3 square stoplogs (3.2 x 0.28 x 0.26 m) with signal-orange end stripes & iron straps.
    for ly in (-0.42, 0.0, 0.42):
        s.append(chamfer_box("log", (3.25, 0.27, 0.25), (0.0, ly, 0.49), (0, 0, 0), 0.008, "w1_timber_beam"))
        for ex in (-1.52, 1.52):
            s.append(chamfer_box("cap", (0.14, 0.28, 0.26), (ex, ly, 0.49), (0, 0, 0), 0.005, "w1_signal_orange"))
            s.append(chamfer_box("strap", (0.06, 0.29, 0.27), (ex * 0.78, ly, 0.49), (0, 0, 0), 0.004, "nb3_w1_sluice_iron"))
    # Middle tier of 2 stoplogs
    for ly in (-0.21, 0.21):
        s.append(chamfer_box("log2", (3.25, 0.27, 0.25), (0.0, ly, 0.76), (0, 0, 0), 0.008, "w1_timber_beam"))
        for ex in (-1.52, 1.52):
            s.append(chamfer_box("cap2", (0.14, 0.28, 0.26), (ex, ly, 0.76), (0, 0, 0), 0.005, "w1_signal_orange"))

    # Tall teal A-frame hoist gantry (3.85 m wide x 3.25 m tall) — unmistakable silhouette from 25 m.
    for gx in (-1.88, 1.88):
        s.append(chamfer_box("foot", (0.36, 1.65, 0.12), (gx, 0.0, 0.06), (0, 0, 0), 0.008, "nb3_w1_sluice_iron"))
        s.append(chamfer_box("leg_f", (0.14, 0.14, 3.28), (gx, -0.44, 1.64), (-0.22, 0, 0), 0.008, "w1_teal_paint"))
        s.append(chamfer_box("leg_b", (0.14, 0.14, 3.28), (gx, 0.44, 1.64), (0.22, 0, 0), 0.008, "w1_teal_paint"))
        s.append(chamfer_box("brace", (0.10, 0.90, 0.10), (gx, 0.0, 1.40), (0, 0, 0), 0.006, "nb3_w1_sluice_iron"))
    # Top I-beam girder + chain hoist block + hanging chain/hook
    s.append(chamfer_box("beam_web", (4.10, 0.06, 0.22), (0.0, 0.0, 3.16), (0, 0, 0), 0.006, "nb3_w1_sluice_iron"))
    s.append(chamfer_box("beam_top", (4.12, 0.20, 0.04), (0.0, 0.0, 3.28), (0, 0, 0), 0.004, "w1_teal_paint"))
    s.append(chamfer_box("beam_bot", (4.12, 0.20, 0.04), (0.0, 0.0, 3.04), (0, 0, 0), 0.004, "w1_teal_paint"))
    s.append(chamfer_box("trolley", (0.36, 0.28, 0.26), (0.35, 0.0, 2.94), (0, 0, 0), 0.006, "w1_signal_orange"))
    s.append(cyl("chain_drop", 0.022, 1.40, 8, (0.35, 0.0, 2.15), slot="nb3_w1_sluice_iron", bevel=0.002))
    s.append(chamfer_box("hook_blk", (0.14, 0.10, 0.18), (0.35, 0.0, 1.44), (0, 0, 0), 0.005, "w1_signal_orange"))
    s.append(cyl("pull_chain", 0.015, 1.85, 6, (0.58, 0.10, 1.92), slot="nb3_w1_sluice_iron", bevel=0.001))

    static_obj = join_parts(s, "Static_dam_stoplog_rack")

    # Hit_top_log: top stoplog sitting loosely at z = 1.03, rolls off downhill around X axis.
    pivot = (0.0, -0.13, 0.90)
    hl = [chamfer_box("top_log", (3.25, 0.27, 0.25), (0.0, 0.0, 1.03), (0, 0, 0), 0.008, "w1_timber_beam")]
    for ex in (-1.52, 1.52):
        hl.append(chamfer_box("tcap", (0.14, 0.28, 0.26), (ex, 0.0, 1.03), (0, 0, 0), 0.005, "w1_signal_orange"))
        hl.append(chamfer_box("tstrap", (0.06, 0.29, 0.27), (ex * 0.72, 0.0, 1.03), (0, 0, 0), 0.004, "nb3_w1_sluice_iron"))
        hl.append(cyl("eye", 0.038, 0.03, 10, (ex * 0.72, 0.0, 1.19), (math.pi * 0.5, 0, 0), "nb3_w1_sluice_iron", bevel=0.003))
    hit_obj = join_parts(hl, "Hit_top_log", origin=pivot, uv_scale=0.9)
    export_scene_lods("dam_stoplog_rack", static_obj, hit_obj, pivot)


# ---------- Scene 3: dam_gauge_board (Hit_needle, axis X) ----------

def build_gauge_board():
    reset_scene()
    s = []
    # Two upright iron/timber posts (2.82 m tall) on bolted concrete-iron pads.
    for px in (-1.05, 1.05):
        s.append(chamfer_box("pad", (0.34, 0.34, 0.14), (px, 0.0, 0.07), (0, 0, 0), 0.008, "nb3_w1_sluice_iron"))
        s.append(chamfer_box("post", (0.14, 0.14, 2.75), (px, 0.0, 1.44), (0, 0, 0), 0.007, "nb3_w1_sluice_iron"))
        s.append(chamfer_box("raker", (0.08, 1.25, 0.08), (px, 0.45, 0.56), (0.82, 0, 0), 0.005, "nb3_w1_sluice_iron"))

    # Sloped teal backing board (2.30 x 0.10 x 1.95 m) + overhanging hood.
    s.append(chamfer_box("board", (2.28, 0.10, 1.88), (0.0, 0.06, 1.56), (0, 0, 0), 0.008, "w1_teal_paint"))
    s.append(chamfer_box("hood", (2.52, 0.62, 0.07), (0.0, -0.18, 2.58), (0.26, 0, 0), 0.006, "w1_teal_paint"))
    s.append(chamfer_box("trim", (2.52, 0.06, 0.08), (0.0, -0.46, 2.49), (0, 0, 0), 0.004, "w1_signal_orange"))

    # Staff gauge strip (left side) — bright cream enamel with raised iron tick bars.
    s.append(chamfer_box("staff_plate", (0.36, 0.035, 1.62), (-0.74, -0.01, 1.48), (0, 0, 0), 0.004, "nb3_w3_sailcloth_canopy"))
    for k in range(11):
        z = 0.78 + k * 0.14
        w = 0.24 if k % 2 == 0 else 0.14
        s.append(chamfer_box("tick", (w, 0.02, 0.025), (-0.74 - (0.24 - w) * 0.5, -0.032, z), (0, 0, 0), 0.002, "nb3_w1_sluice_iron"))

    # Two vertical sight-glass standpipes (center-right) bolted firmly into the backing board.
    for gx in (0.72, 0.92):
        s.append(cyl("sg_pipe", 0.032, 1.48, 12, (gx, -0.06, 1.37), slot="nb3_w3_sailcloth_canopy", bevel=0.002))
        for cz in (0.76, 1.42, 2.08):
            s.append(cyl("sg_col", 0.058, 0.065, 12, (gx, -0.06, cz), slot="nb3_w1_sluice_iron", bevel=0.003))
            s.append(chamfer_box("sg_brkt", (0.065, 0.14, 0.055), (gx, -0.005, cz), (0, 0, 0), 0.003, "nb3_w1_sluice_iron"))
        s.append(cyl("sg_tap", 0.024, 0.22, 8, (gx, -0.06, 0.60), slot="w1_signal_orange", bevel=0.002))

    # Big circular pressure/head dial (0.94 m diameter — bright cream face, iron rim, orange bezel ticks!).
    dx, dy, dz = 0.04, -0.04, 1.68
    s.append(cyl("dial_case", 0.48, 0.14, 24, (dx, dy, dz), (math.pi * 0.5, 0, 0), "nb3_w1_sluice_iron", bevel=0.008))
    s.append(cyl("dial_face", 0.42, 0.04, 24, (dx, dy - 0.065, dz), (math.pi * 0.5, 0, 0), "nb3_w3_sailcloth_canopy", bevel=0.003))
    s.append(hollow_cyl("dial_rim", 0.48, 0.42, 0.06, 24, (dx, dy - 0.09, dz), (math.pi * 0.5, 0, 0), "w1_signal_orange"))
    for k in range(12):
        ang = k * math.tau / 12.0
        s.append(chamfer_box("dtick", (0.028, 0.022, 0.085), (dx + math.sin(ang) * 0.34, dy - 0.09, dz + math.cos(ang) * 0.34), (0, ang, 0), 0.002, "nb3_w1_sluice_iron"))

    # Low valve manifold base across bottom
    s.append(chamfer_box("manifold", (1.92, 0.16, 0.22), (0.0, -0.08, 0.24), (0, 0, 0), 0.006, "nb3_w1_sluice_iron"))
    static_obj = join_parts(s, "Static_dam_gauge_board")

    # Hit_needle: signal-orange pointer needle, origin at dial spindle center (rotates around X/Y; pivot local X axis!).
    pivot = (dx, dy - 0.115, dz)
    hn = [
        cyl("hub", 0.065, 0.045, 14, pivot, (math.pi * 0.5, 0, 0), "nb3_w1_sluice_iron", bevel=0.004),
        chamfer_box("blade", (0.042, 0.022, 0.36), (pivot[0] + 0.12, pivot[1] - 0.015, pivot[2] + 0.12), (0, 0.78, 0), 0.003, "w1_signal_orange"),
        cyl("tail", 0.052, 0.022, 12, (pivot[0] - 0.09, pivot[1] - 0.015, pivot[2] - 0.09), (math.pi * 0.5, 0, 0), "w1_signal_orange", bevel=0.002),
    ]
    hit_obj = join_parts(hn, "Hit_needle", origin=pivot, uv_scale=1.5)
    export_scene_lods("dam_gauge_board", static_obj, hit_obj, pivot)


# ---------- Scene 4: dam_wash_line (Hit_laundry, axis X) ----------

def build_wash_line():
    reset_scene()
    s = []
    # Two riveted dam gooseneck lamp posts (2.92 m tall), 4.2 m apart along X.
    for sx, side in ((-2.10, 1.0), (2.10, -1.0)):
        s.append(cyl("lbase", 0.22, 0.12, 8, (sx, 0.0, 0.06), slot="nb3_w1_sluice_iron", bevel=0.006))
        s.append(cyl("lpost_lo", 0.075, 1.35, 10, (sx, 0.0, 0.76), slot="nb3_w1_sluice_iron", bevel=0.004))
        s.append(cyl("lpost_hi", 0.052, 1.55, 10, (sx, 0.0, 2.15), slot="nb3_w1_sluice_iron", bevel=0.003))
        # Swan-neck lamp arm + enamel shade + wire bulb cage (no glow strip!)
        pts = [
            (sx, 0.0, 2.86), (sx + side * 0.18, 0.0, 3.04), (sx + side * 0.42, 0.0, 3.04), (sx + side * 0.52, 0.0, 2.88),
        ]
        s.append(rope_tube("goose", pts, radius=0.024, sides=8, slot="nb3_w1_sluice_iron"))
        s.append(cyl("shade", 0.19, 0.08, 14, (sx + side * 0.52, 0.0, 2.82), slot="w1_teal_paint", bevel=0.004))
        s.append(cyl("bulb_core", 0.055, 0.10, 10, (sx + side * 0.52, 0.0, 2.74), slot="nb3_w3_sailcloth_canopy", bevel=0.003))
        # Tie cleat hook at z = 2.24 m
        s.append(chamfer_box("cleat", (0.10, 0.06, 0.05), (sx + side * 0.09, 0.0, 2.24), (0, 0, 0), 0.003, "nb3_w1_sluice_iron"))

    # Wash tub (0.58 m dia x 0.36 m tall) & stool (0.36 m) beside right post.
    s.append(hollow_cyl("tub", 0.29, 0.27, 0.34, 18, (1.52, 0.32, 0.18), slot="w1_teal_paint"))
    s.append(cyl("tub_bot", 0.28, 0.025, 16, (1.52, 0.32, 0.02), slot="nb3_w1_sluice_iron", bevel=0.002))
    s.append(chamfer_box("stool_top", (0.42, 0.28, 0.04), (1.02, 0.44, 0.36), (0, 0, 0.22), 0.005, "nb3_w3_sailcloth_canopy"))
    for lx in (-0.15, 0.15):
        s.append(chamfer_box("stool_leg", (0.05, 0.24, 0.34), (1.02 + lx, 0.44, 0.17), (0, 0, 0.22), 0.004, "nb3_w1_sluice_iron"))

    static_obj = join_parts(s, "Static_dam_wash_line")

    # Hit_laundry: sagging rope + bright overalls, shirt, towel, socks (pivot at left post hook, axis X).
    pivot = (-2.01, 0.0, 2.24)
    hl = []
    n_pts = 17
    rope_pts = []
    for i in range(n_pts):
        t = i / (n_pts - 1)
        x = -2.01 + t * 4.02
        z = 2.24 - 0.34 * math.sin(t * math.pi)
        rope_pts.append((x, 0.0, z))
    hl.append(rope_tube("line", rope_pts, radius=0.015, sides=6, slot="w1_mooring_rope"))

    def line_z(x):
        t = (x + 2.01) / 4.02
        return 2.24 - 0.34 * math.sin(t * math.pi)

    # 1. Cream towel (left)
    tx = -1.32
    hl.append(chamfer_box("towel", (0.52, 0.025, 0.78), (tx, 0.02, line_z(tx) - 0.39), (0.05, 0, 0.03), 0.004, "nb3_w3_sailcloth_canopy"))
    # 2. Faded teal dungaree overalls (center-left)
    ox = -0.52
    oz = line_z(ox)
    hl.append(chamfer_box("ov_bib", (0.48, 0.04, 0.54), (ox, -0.01, oz - 0.27), (-0.06, 0, -0.02), 0.005, "w1_teal_paint"))
    hl.append(chamfer_box("ov_leg_l", (0.21, 0.045, 0.62), (ox - 0.13, -0.02, oz - 0.78), (-0.08, 0, 0.04), 0.005, "w1_teal_paint"))
    hl.append(chamfer_box("ov_leg_r", (0.21, 0.045, 0.62), (ox + 0.13, 0.01, oz - 0.78), (0.05, 0, -0.04), 0.005, "w1_teal_paint"))
    # 3. Pale cream work shirt (center-right)
    cx = 0.42
    cz = line_z(cx)
    hl.append(chamfer_box("shirt_body", (0.56, 0.04, 0.64), (cx, 0.01, cz - 0.32), (0.06, 0, 0.02), 0.005, "nb3_w3_sailcloth_canopy"))
    hl.append(chamfer_box("shirt_sl_l", (0.22, 0.038, 0.42), (cx - 0.34, 0.02, cz - 0.22), (0.06, 0.28, 0), 0.004, "nb3_w3_sailcloth_canopy"))
    hl.append(chamfer_box("shirt_sl_r", (0.22, 0.038, 0.42), (cx + 0.34, -0.01, cz - 0.22), (-0.04, -0.28, 0), 0.004, "nb3_w3_sailcloth_canopy"))
    # 4. Pair of socks (right)
    for sx_off in (1.16, 1.38):
        hl.append(chamfer_box("sock", (0.11, 0.028, 0.34), (sx_off, 0.0, line_z(sx_off) - 0.17), (0.04, 0, 0.05), 0.003, "nb3_w3_sailcloth_canopy"))
    # Clothespins along the line
    for px in (-1.50, -1.14, -0.70, -0.34, 0.22, 0.62, 1.16, 1.38):
        hl.append(chamfer_box("pin", (0.025, 0.032, 0.09), (px, 0.0, line_z(px) + 0.015), (0, 0, 0), 0.002, "w1_mooring_rope"))
    hit_obj = join_parts(hl, "Hit_laundry", origin=pivot, uv_scale=1.1)
    export_scene_lods("dam_wash_line", static_obj, hit_obj, pivot)


def main():
    build_gate_crew_break()
    build_stoplog_rack()
    build_gauge_board()
    build_wash_line()
    print("DAM_SCENES_ALL_DONE")


if __name__ == "__main__":
    main()
