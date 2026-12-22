"""Build Part A litter assets:
  - Missing small stones: w2_stone_{a,b}, w3_stone_{a,b} (world_rock_loose, COLOR_0 only)
  - Per-world scrap pieces (real thickness, UV0 in metres, named PBR slots, NO embedded textures):
      W1: w1_scrap_plate, w1_scrap_pipe, w1_scrap_angle, w1_scrap_rebar_slab
      W2: w2_scrap_timber, w2_scrap_wedge, w2_scrap_chain, w2_scrap_lamp
      W3: w3_scrap_rope, w3_scrap_block, w3_scrap_canvas, w3_scrap_spar

Exports LOD0, _lod1, _lod2 into sketches/core-loop/assets/models/litter/ (and
w2_stone_*/w3_stone_* into assets/models/rubble/).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/litter/build_litter_scrap.py
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
SKETCH_ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
OUT_LITTER = os.path.join(SKETCH_ROOT, "assets", "models", "litter")
OUT_RUBBLE = os.path.join(SKETCH_ROOT, "assets", "models", "rubble")

if os.path.join(SKETCH_ROOT, "tools", "blender", "rubble") not in sys.path:
    sys.path.insert(0, os.path.join(SKETCH_ROOT, "tools", "blender", "rubble"))
import build_rubble_common as rc  # noqa: E402


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _mat(name, rgba=(0.5, 0.5, 0.5, 1.0), rough=0.85, metal=0.0):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        if bsdf is not None:
            bsdf.inputs["Base Color"].default_value = rgba
            bsdf.inputs["Roughness"].default_value = rough
            bsdf.inputs["Metallic"].default_value = metal
    return m


def _box_uv(me, scale=1.0):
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


def _finalize_scrap(objs, stem, out_dir=OUT_LITTER, uv_scale=1.0, sink=0.02):
    os.makedirs(out_dir, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = stem
    obj.data.name = stem
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Seat lowest vertex at -sink
    z_lo = min(v.co.z for v in obj.data.vertices)
    obj.data.transform(Matrix.Translation((0.0, 0.0, -z_lo - sink)))
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(obj.data)
    bm.free()
    _box_uv(obj.data, scale=uv_scale)
    for p in obj.data.polygons:
        p.use_smooth = False
    obj.data.update()

    def _export_one(target, sname):
        path = os.path.join(out_dir, f"{sname}.glb")
        bpy.ops.object.select_all(action="DESELECT")
        target.select_set(True)
        bpy.context.view_layer.objects.active = target
        bpy.ops.export_scene.gltf(
            filepath=path, export_format="GLB", use_selection=True,
            export_yup=True, export_apply=True, export_materials="EXPORT",
            export_normals=True, export_texcoords=True, export_extras=False,
            export_animations=False, export_cameras=False, export_lights=False,
        )
        tris = sum(max(0, len(p.vertices) - 2) for p in target.data.polygons)
        print(f"LITTER_EXPORT {sname}: {tris} tris ({os.path.getsize(path)} bytes)")

    _export_one(obj, stem)
    base_tris = sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)
    for suf, frac in (("_lod1", 0.50), ("_lod2", 0.22)):
        dup = obj.copy()
        dup.data = obj.data.copy()
        bpy.context.collection.objects.link(dup)
        tgt = max(24, int(base_tris * frac))
        if base_tris > tgt:
            rc.decimate_to(dup, tgt, allow_voxel=False)
        dup.data.validate(clean_customdata=False)
        _export_one(dup, f"{stem}{suf}")
        bpy.data.objects.remove(dup, do_unlink=True)


def _add_beveled_box(name, size, loc=(0, 0, 0), rot=(0, 0, 0), bevel=0.012, mat=None):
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
    if mat is not None:
        o.data.materials.clear()
        o.data.materials.append(mat)
    return o


# ---------- Missing small stone sizes (world_rock_loose, COLOR_0 only) ----------

def build_missing_stones():
    specs = [
        ("w2_stone_a", "rock_07", (1.32, 0.96, 0.58), (0.08, -0.05, 0.4), 0.14),
        ("w2_stone_b", "rock_09", (0.88, 0.72, 0.44), (-0.06, 0.10, 1.2), 0.11),
        ("w3_stone_a", "namaqualand_boulder_05", (1.06, 0.78, 0.28), (0.02, -0.03, 0.3), 0.08),
        ("w3_stone_b", "stone_01", (0.68, 0.56, 0.22), (-0.04, 0.02, 1.1), 0.06),
    ]
    for stem, scan_id, dims, rot, sink in specs:
        rc.reset_scene()
        objs = rc.load_scan_meshes(scan_id)
        obj = rc.join_objects(objs, stem)
        rc.decimate_to(obj, 1800)
        rc.keep_largest_component(obj)
        rc.ensure_closed_manifold(obj)
        rc.normalize_and_scale(obj, dims, rot_euler=rot, sink=sink)
        rc.print_dims(obj, stem)
        rc.export_lods(obj, stem, lod_tris=(900, 320, 96), wet_height=0.35, old_dir=(0.7, 0.3, 0.5), solid=False, mat_name="world_rock_loose")


# ---------- World 1 scrap (rusted steel, concrete + rebar) ----------

def build_w1_scrap():
    # 1. w1_scrap_plate: bent rusted steel sheet (1.55 x 1.05 m, 22 mm thick, torn edge)
    reset_scene()
    m_steel = _mat("litter_steel", (0.36, 0.23, 0.17, 1.0), 0.72, 0.75)
    bm = bmesh.new()
    nx, ny = 9, 7
    thick = 0.024
    rng = random.Random(101)
    top_v, bot_v = [], []
    for iy in range(ny):
        row_t, row_b = [], []
        for ix in range(nx):
            u = ix / (nx - 1) - 0.5
            v = iy / (ny - 1) - 0.5
            x = u * 1.55
            y = v * 1.05
            # Torn jagged edge on +X
            if ix == nx - 1:
                x -= rng.uniform(0.02, 0.28)
            z = 0.06 * math.sin(u * 4.2) + 0.11 * max(0.0, u + 0.1) ** 1.6 + 0.04 * math.cos(v * 5.0)
            row_t.append(bm.verts.new((x, y, z + thick * 0.5)))
            row_b.append(bm.verts.new((x, y, z - thick * 0.5)))
        top_v.append(row_t)
        bot_v.append(row_b)
    for iy in range(ny - 1):
        for ix in range(nx - 1):
            bm.faces.new((top_v[iy][ix], top_v[iy][ix + 1], top_v[iy + 1][ix + 1], top_v[iy + 1][ix]))
            bm.faces.new((bot_v[iy][ix + 1], bot_v[iy][ix], bot_v[iy + 1][ix], bot_v[iy + 1][ix + 1]))
    for ix in range(nx - 1):
        bm.faces.new((bot_v[0][ix], bot_v[0][ix + 1], top_v[0][ix + 1], top_v[0][ix]))
        bm.faces.new((bot_v[-1][ix + 1], bot_v[-1][ix], top_v[-1][ix], top_v[-1][ix + 1]))
    for iy in range(ny - 1):
        bm.faces.new((bot_v[iy + 1][0], bot_v[iy][0], top_v[iy][0], top_v[iy + 1][0]))
        bm.faces.new((bot_v[iy][-1], bot_v[iy + 1][-1], top_v[iy + 1][-1], top_v[iy][-1]))
    me = bpy.data.meshes.new("plate")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("plate", me)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(m_steel)
    _finalize_scrap([o], "w1_scrap_plate", uv_scale=0.85, sink=0.025)

    # 2. w1_scrap_pipe: hollow flanged steel pipe stub (0.92 m long, 0.28 m OD, 26 mm wall)
    reset_scene()
    m_steel = _mat("litter_steel", (0.36, 0.23, 0.17, 1.0), 0.72, 0.75)
    bm = bmesh.new()
    segs = 18
    r_out, r_in, length = 0.14, 0.112, 0.92
    r_fl = 0.21
    ring_specs = [
        (0.0, r_fl), (0.04, r_fl), (0.04, r_out), (length, r_out),
    ]
    out_rings, in_rings = [], []
    for y, ro in ring_specs:
        out_rings.append([bm.verts.new((math.cos(i * math.tau / segs) * ro, y, math.sin(i * math.tau / segs) * ro)) for i in range(segs)])
    for y in (0.0, length):
        in_rings.append([bm.verts.new((math.cos(i * math.tau / segs) * r_in, y, math.sin(i * math.tau / segs) * r_in)) for i in range(segs)])
    for ri in range(len(out_rings) - 1):
        for i in range(segs):
            ni = (i + 1) % segs
            bm.faces.new((out_rings[ri][i], out_rings[ri][ni], out_rings[ri + 1][ni], out_rings[ri + 1][i]))
    for i in range(segs):
        ni = (i + 1) % segs
        bm.faces.new((in_rings[0][ni], in_rings[0][i], in_rings[1][i], in_rings[1][ni]))
        bm.faces.new((out_rings[0][i], in_rings[0][i], in_rings[0][ni], out_rings[0][ni]))
        bm.faces.new((in_rings[1][i], out_rings[-1][i], out_rings[-1][ni], in_rings[1][ni]))
    me = bpy.data.meshes.new("pipe")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("pipe", me)
    bpy.context.collection.objects.link(o)
    o.data.transform(Euler((0.04, 0.0, 0.35)).to_matrix().to_4x4())
    o.data.materials.append(m_steel)
    _finalize_scrap([o], "w1_scrap_pipe", uv_scale=1.2, sink=0.04)

    # 3. w1_scrap_angle: bent L-section rusted angle iron (1.75 m)
    reset_scene()
    m_steel = _mat("litter_steel", (0.36, 0.23, 0.17, 1.0), 0.72, 0.75)
    a = _add_beveled_box("leg_a", (1.75, 0.13, 0.022), loc=(0, 0, 0.011), bevel=0.004, mat=m_steel)
    b = _add_beveled_box("leg_b", (1.75, 0.022, 0.13), loc=(0, -0.054, 0.065), bevel=0.004, mat=m_steel)
    for o in (a, b):
        o.data.transform(Euler((0.0, 0.06, 0.22)).to_matrix().to_4x4())
    _finalize_scrap([a, b], "w1_scrap_angle", uv_scale=0.95, sink=0.018)

    # 4. w1_scrap_rebar_slab: broken concrete chunk + 3 bent exposed rusted rebar rods
    reset_scene()
    m_conc = _mat("litter_concrete", (0.50, 0.49, 0.45, 1.0), 0.92, 0.0)
    m_steel = _mat("litter_steel", (0.36, 0.23, 0.17, 1.0), 0.72, 0.75)
    slab = _add_beveled_box("slab", (1.18, 0.78, 0.34), loc=(-0.18, 0, 0.17), rot=(0.05, -0.08, 0.15), bevel=0.04, mat=m_conc)
    # Chip corners slightly
    for v in slab.data.vertices:
        v.co.x += 0.07 * math.sin(v.co.y * 5.0 + v.co.z * 7.0)
        v.co.y += 0.06 * math.cos(v.co.x * 4.5)
    parts = [slab]
    for ry, bend in ((-0.22, 0.16), (0.02, -0.10), (0.24, 0.12)):
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.018, depth=0.82, location=(0.55, ry, 0.18), rotation=(0.0, math.pi * 0.5 + bend, ry * 0.4))
        rod = bpy.context.active_object
        rod.data.materials.append(m_steel)
        parts.append(rod)
    _finalize_scrap(parts, "w1_scrap_rebar_slab", uv_scale=0.85, sink=0.06)


# ---------- World 2 scrap (mine timber, wedges, hoist chain, broken lamp) ----------

def build_w2_scrap():
    # 1. w2_scrap_timber: splintered square mine prop beam (1.85 m)
    reset_scene()
    m_timb = _mat("litter_timber", (0.32, 0.22, 0.14, 1.0), 0.90, 0.0)
    beam = _add_beveled_box("beam", (1.85, 0.23, 0.23), loc=(0, 0, 0.115), bevel=0.016, mat=m_timb)
    rng = random.Random(201)
    for v in beam.data.vertices:
        if v.co.x > 0.72:
            v.co.x += rng.uniform(-0.18, 0.24)
            v.co.z += rng.uniform(-0.04, 0.04)
    _finalize_scrap([beam], "w2_scrap_timber", uv_scale=0.75, sink=0.03)

    # 2. w2_scrap_wedge: pair of battered cribbing wedges + iron spike
    reset_scene()
    m_timb = _mat("litter_timber", (0.32, 0.22, 0.14, 1.0), 0.90, 0.0)
    m_iron = _mat("litter_iron", (0.20, 0.21, 0.22, 1.0), 0.62, 0.85)
    parts = []
    for loc, rot in (((-0.12, -0.08, 0.05), (0.0, 0.0, 0.25)), ((0.24, 0.18, 0.05), (0.0, 0.0, -1.15))):
        w = _add_beveled_box("w", (0.48, 0.16, 0.11), loc=loc, rot=rot, bevel=0.01, mat=m_timb)
        for v in w.data.vertices:
            if v.co.x > 0.10:
                v.co.z *= 0.24
        parts.append(w)
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.018, depth=0.34, location=(0.04, 0.28, 0.03), rotation=(math.pi * 0.5, 0.0, 0.72))
    spike = bpy.context.active_object
    spike.data.materials.append(m_iron)
    parts.append(spike)
    _finalize_scrap(parts, "w2_scrap_wedge", uv_scale=1.4, sink=0.015)

    # 3. w2_scrap_chain: heavy hoist chain coil resting flat (1.05 m)
    reset_scene()
    m_iron = _mat("litter_iron", (0.20, 0.21, 0.22, 1.0), 0.62, 0.85)
    parts = []
    for i in range(9):
        t = i / 8.0
        ang = t * math.pi * 2.2
        r = 0.16 + t * 0.28
        cx, cy = math.cos(ang) * r, math.sin(ang) * r
        bpy.ops.mesh.primitive_torus_add(
            major_radius=0.095, minor_radius=0.024, major_segments=10, minor_segments=6,
            location=(cx, cy, 0.032 + (0.024 if i % 2 else 0.0)),
            rotation=(0.35 if i % 2 else 0.06, 0.12, ang + 0.5),
        )
        lk = bpy.context.active_object
        lk.scale = (1.35, 0.82, 1.0)
        bpy.ops.object.transform_apply(scale=True)
        lk.data.materials.append(m_iron)
        parts.append(lk)
    _finalize_scrap(parts, "w2_scrap_chain", uv_scale=2.0, sink=0.018)

    # 4. w2_scrap_lamp: broken caged miner's storm lamp on its side (bars embedded firmly inside base & cap)
    reset_scene()
    m_brass = _mat("litter_brass", (0.56, 0.42, 0.20, 1.0), 0.48, 0.88)
    m_iron = _mat("litter_iron", (0.20, 0.21, 0.22, 1.0), 0.62, 0.85)
    parts = []
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.13, depth=0.13, location=(0, 0, 0.065))
    base = bpy.context.active_object; base.data.materials.append(m_brass); parts.append(base)
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.105, depth=0.055, location=(0, 0, 0.32))
    cap = bpy.context.active_object; cap.data.materials.append(m_iron); parts.append(cap)
    # Central chimney core + 4 heavy ribs connecting base and cap solidly through all LODs
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.055, depth=0.30, location=(0, 0, 0.19))
    chimney = bpy.context.active_object; chimney.data.materials.append(m_brass); parts.append(chimney)
    for k in range(4):
        ang = k * math.tau / 4.0
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.016, depth=0.31, location=(math.cos(ang) * 0.095, math.sin(ang) * 0.095, 0.19))
        bar = bpy.context.active_object; bar.data.materials.append(m_iron); parts.append(bar)
    for o in parts:
        o.data.transform(Euler((math.radians(82.0), 0.0, 0.45)).to_matrix().to_4x4())
    _finalize_scrap(parts, "w2_scrap_lamp", uv_scale=2.2, sink=0.03)


# ---------- World 3 scrap (frayed rope, split rigging block, canvas rag, snapped spar) ----------

def build_w3_scrap():
    # 1. w3_scrap_rope: coiled tarred mooring rope lying flat (1.15 m)
    reset_scene()
    m_rope = _mat("litter_rope", (0.34, 0.28, 0.20, 1.0), 0.94, 0.0)
    bm = bmesh.new()
    steps = 44
    sides = 7
    rings = []
    for i in range(steps):
        t = i / (steps - 1)
        ang = t * math.tau * 2.35
        r = 0.18 + t * 0.34
        cx, cy = math.cos(ang) * r, math.sin(ang) * r
        cz = 0.042 + 0.018 * math.sin(t * 9.0)
        tan = Vector((-math.sin(ang), math.cos(ang), 0.0)).normalized()
        up = Vector((0, 0, 1))
        rad = 0.042 * (1.0 - 0.35 * max(0.0, (t - 0.85) / 0.15))
        side = tan.cross(up).normalized()
        rings.append([bm.verts.new(Vector((cx, cy, cz)) + (side * math.cos(k * math.tau / sides) + up * math.sin(k * math.tau / sides)) * rad) for k in range(sides)])
    for i in range(steps - 1):
        for k in range(sides):
            nk = (k + 1) % sides
            bm.faces.new((rings[i][k], rings[i][nk], rings[i + 1][nk], rings[i + 1][k]))
    me = bpy.data.meshes.new("rope")
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new("rope", me)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(m_rope)
    _finalize_scrap([o], "w3_scrap_rope", uv_scale=2.4, sink=0.015)

    # 2. w3_scrap_block: split wooden rigging pulley block + iron strap
    reset_scene()
    m_spar = _mat("litter_spar", (0.48, 0.38, 0.26, 1.0), 0.88, 0.0)
    m_iron = _mat("litter_iron", (0.20, 0.21, 0.22, 1.0), 0.62, 0.85)
    c1 = _add_beveled_box("cheek_a", (0.52, 0.30, 0.08), loc=(0.0, 0.0, 0.04), rot=(0.0, 0.0, 0.14), bevel=0.02, mat=m_spar)
    c2 = _add_beveled_box("cheek_b", (0.48, 0.28, 0.08), loc=(0.24, 0.16, 0.04), rot=(0.05, 0.0, -0.52), bevel=0.02, mat=m_spar)
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.11, depth=0.07, location=(0.02, 0.0, 0.10))
    wheel = bpy.context.active_object; wheel.data.materials.append(m_iron)
    _finalize_scrap([c1, c2, wheel], "w3_scrap_block", uv_scale=1.6, sink=0.015)

    # 3. w3_scrap_canvas: crumpled torn sailcloth scrap lying flat
    reset_scene()
    m_canv = _mat("litter_canvas", (0.76, 0.72, 0.62, 1.0), 0.94, 0.0)
    bm = bmesh.new()
    nx, ny = 8, 7
    thick = 0.018
    top_v, bot_v = [], []
    for iy in range(ny):
        rt, rb = [], []
        for ix in range(nx):
            u = ix / (nx - 1) - 0.5
            v = iy / (ny - 1) - 0.5
            x = u * 1.48 + 0.08 * math.sin(v * 6.0)
            y = v * 1.05 + 0.07 * math.cos(u * 5.0)
            z = 0.055 + 0.055 * math.sin(u * 7.5 + v * 5.0) * math.cos(v * 4.0)
            rt.append(bm.verts.new((x, y, z + thick * 0.5)))
            rb.append(bm.verts.new((x, y, z - thick * 0.5)))
        top_v.append(rt); bot_v.append(rb)
    for iy in range(ny - 1):
        for ix in range(nx - 1):
            bm.faces.new((top_v[iy][ix], top_v[iy][ix + 1], top_v[iy + 1][ix + 1], top_v[iy + 1][ix]))
            bm.faces.new((bot_v[iy][ix + 1], bot_v[iy][ix], bot_v[iy + 1][ix], bot_v[iy + 1][ix + 1]))
    for ix in range(nx - 1):
        bm.faces.new((bot_v[0][ix], bot_v[0][ix + 1], top_v[0][ix + 1], top_v[0][ix]))
        bm.faces.new((bot_v[-1][ix + 1], bot_v[-1][ix], top_v[-1][ix], top_v[-1][ix + 1]))
    for iy in range(ny - 1):
        bm.faces.new((bot_v[iy + 1][0], bot_v[iy][0], top_v[iy][0], top_v[iy + 1][0]))
        bm.faces.new((bot_v[iy][-1], bot_v[iy + 1][-1], top_v[iy + 1][-1], top_v[iy][-1]))
    me = bpy.data.meshes.new("canvas")
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new("canvas", me)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(m_canv)
    _finalize_scrap([o], "w3_scrap_canvas", uv_scale=0.8, sink=0.015)

    # 4. w3_scrap_spar: snapped ash rigging spar + iron ferrule band (2.1 m)
    reset_scene()
    m_spar = _mat("litter_spar", (0.48, 0.38, 0.26, 1.0), 0.88, 0.0)
    m_iron = _mat("litter_iron", (0.20, 0.21, 0.22, 1.0), 0.62, 0.85)
    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.09, depth=2.1, location=(0, 0, 0.09), rotation=(0.0, math.pi * 0.5, 0.0))
    spar = bpy.context.active_object
    rng = random.Random(304)
    for v in spar.data.vertices:
        if v.co.x > 0.85:
            v.co.x += rng.uniform(-0.18, 0.26)
    spar.data.materials.append(m_spar)
    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.102, depth=0.14, location=(-0.55, 0, 0.09), rotation=(0.0, math.pi * 0.5, 0.0))
    band = bpy.context.active_object; band.data.materials.append(m_iron)
    _finalize_scrap([spar, band], "w3_scrap_spar", uv_scale=0.75, sink=0.025)


def main():
    build_missing_stones()
    build_w1_scrap()
    build_w2_scrap()
    build_w3_scrap()
    print("LITTER_SCRAP_ALL_DONE")


if __name__ == "__main__":
    main()
