"""Repeatable trim for spillway_cableway.glb (no original Blender recipe in tools/blender/).

Removes the decorative east sheave assembly (on the powerhouse roof), the two unrideable
cables spanning across to it, and the six cable collars/spreaders. Keeps only the west
sheave & yoke perched on the cable_west pier at (60, 18, 530), where the real rim_zip ends.

Idempotent: running it again removes 0 extra islands.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/park/trim_cableway_east.py
"""
import collections
import os
import sys

import bmesh
import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
import common  # noqa: E402

GLB = os.path.join(common.SKETCH, "assets", "models", "park", "spillway_cableway.glb")
# World-space (glTF Y-up) west sheave & yoke stay within X <= 60.62.
# In Blender Z-up after glTF import, world X matches Godot X.
KEEP_MAX_WORLD_X = 60.7


def main():
    common.reset()
    bpy.ops.import_scene.gltf(filepath=GLB)
    removed_islands = 0
    kept_islands = 0
    for obj in list(bpy.context.scene.objects):
        if obj.type != "MESH":
            continue
        mw = obj.matrix_world
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bm.verts.ensure_lookup_table()
        seen = set()
        drop = []
        for v0 in bm.verts:
            if v0.index in seen:
                continue
            comp = []
            q = collections.deque([v0])
            seen.add(v0.index)
            while q:
                v = q.popleft()
                comp.append(v)
                for e in v.link_edges:
                    ov = e.other_vert(v)
                    if ov.index not in seen:
                        seen.add(ov.index)
                        q.append(ov)
            max_wx = max((mw @ v.co).x for v in comp)
            min_wx = min((mw @ v.co).x for v in comp)
            if max_wx > KEEP_MAX_WORLD_X:
                drop.extend(comp)
                removed_islands += 1
                print(f"  DROP island v={len(comp):4d} world_X[{min_wx:.2f},{max_wx:.2f}]")
            else:
                kept_islands += 1
                print(f"  KEEP island v={len(comp):4d} world_X[{min_wx:.2f},{max_wx:.2f}]")
        if drop:
            bmesh.ops.delete(bm, geom=drop, context="VERTS")
        bm.to_mesh(obj.data)
        bm.free()
        obj.data.update()
    print(f"TRIM_CABLEWAY removed={removed_islands} kept={kept_islands}")
    if kept_islands == 0:
        raise SystemExit("no west sheave islands kept — aborting")
    bpy.ops.export_scene.gltf(
        filepath=GLB,
        export_format="GLB",
        export_apply=True,
        export_yup=True,
        export_materials="EXPORT",
        export_attributes=True,
    )
    print(f"WROTE {GLB}")


if __name__ == "__main__":
    main()
