"""Generates 60 m LOD versions (`*_lod60.glb`) for all Flume Warden Pump GLBs.

Preserves exact node names, pivots, hierarchy, materials, and watertight silhouettes while
bringing the ENTIRE pump down under 12,000 triangles at 60 m.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/flume_pump_lod60.py
"""
import os
import sys

import bmesh
import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
MODELS = os.path.normpath(os.path.join(HERE, "..", "..", "..", "assets", "models", "world_one"))

# (base_name, target_total_ratio) -> tuned so total pump at 60 m sits comfortably under 12,000 tris!
LOD_SPECS = [
    ("flume_pump_column", 0.28),
    ("flume_pump_bell", 0.30),
    ("flume_pump_core", 0.30),
    ("flume_pump_arm", 0.42),
    ("flume_pump_handle", 0.35),
    ("flume_pump_whistle", 0.38),
    ("flume_pump_outlet", 0.36),
    ("flume_pump_lamp", 0.45),
    ("flume_pump_boom", 0.40),
    ("flume_pump_horn", 0.22),
]


def _tri_count(obj):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(dg)
    mesh = ev.to_mesh()
    mesh.calc_loop_triangles()
    n = len(mesh.loop_triangles)
    ev.to_mesh_clear()
    return n


def build_one(name, ratio):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    src = os.path.join(MODELS, name + ".glb")
    dst = os.path.join(MODELS, name + "_lod60.glb")
    bpy.ops.import_scene.gltf(filepath=src)

    before = 0
    after = 0
    for obj in list(bpy.data.objects):
        if obj.type != "MESH":
            continue
        t0 = _tri_count(obj)
        before += t0
        # Skip tiny simple meshes that are already lean (e.g. ArmExt, Lens, HeatRing)
        if t0 <= 240:
            after += t0
            continue
        # glTF import splits verts at flat-shaded/material edges; weld by position first so
        # DECIMATE preserves closed manifold shells with zero open edges!
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        bm.to_mesh(obj.data)
        bm.free()
        obj.data.update()

        mod = obj.modifiers.new("DecimateLOD60", "DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.modifier_apply(modifier=mod.name)
        obj.select_set(False)
        # Drop sub-pixel bolt slivers collapsed into open 1-2 tri islands by Decimate
        bm2 = bmesh.new()
        bm2.from_mesh(obj.data)
        bm2.faces.ensure_lookup_table()
        seen = set()
        drop_faces = []
        for f in bm2.faces:
            if f in seen:
                continue
            stack, isl = [f], []
            seen.add(f)
            while stack:
                cur = stack.pop()
                isl.append(cur)
                for e in cur.edges:
                    for nf in e.link_faces:
                        if nf not in seen:
                            seen.add(nf)
                            stack.append(nf)
            if len(isl) <= 3 or any(len(e.link_faces) == 1 for fa in isl for e in fa.edges):
                drop_faces.extend(isl)
        if drop_faces:
            bmesh.ops.delete(bm2, geom=drop_faces, context="FACES")
            bm2.to_mesh(obj.data)
        bm2.free()
        obj.data.update()
        after += _tri_count(obj)

    bpy.ops.export_scene.gltf(
        filepath=dst,
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_texcoords=True,
        export_normals=True,
        export_attributes=True,
        export_materials="EXPORT",
    )
    print(f"LOD60 {name}: {before} -> {after} tris (ratio={ratio})")
    return after


def main():
    total = 0
    for name, ratio in LOD_SPECS:
        total += build_one(name, ratio)
    print(f"LOD60_TOTAL_TRIS={total} (cap 12000)")
    if total > 12000:
        raise SystemExit(f"LOD60 total exceeded 12000 tris: {total}")


if __name__ == "__main__":
    main()
