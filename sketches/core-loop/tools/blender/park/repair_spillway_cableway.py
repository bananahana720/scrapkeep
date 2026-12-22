"""Repeatable repair for spillway_cableway.glb (no original Blender recipe in tools/blender/).

Raises the detached low end-pulley assembly (Godot X > 29.5, Z < -14.0, Y < 5.0)
by +1.52 m so it seats onto the cableway terminus instead of hanging 1.519 m below the span.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/park/repair_spillway_cableway.py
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
# In Blender Z-up after glTF import (Godot (x, y, z) -> Blender (x, -z, y)):
# Low pulley group is X in [30.1, 32.2], Y in [14.2, 17.8], Z in [1.14, 4.66].
SHIFT_Z = 1.52


def main():
    common.reset()
    bpy.ops.import_scene.gltf(filepath=GLB)
    moved_islands = 0
    for obj in list(bpy.context.scene.objects):
        if obj.type != "MESH":
            continue
        mw = obj.matrix_world
        mwi = mw.inverted()
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bm.verts.ensure_lookup_table()
        # Group connected components via BFS
        seen = set()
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
            ws = [v.co.copy() for v in comp]
            xs = [w.x for w in ws]
            ys = [w.y for w in ws]
            zs = [w.z for w in ws]
            # Local space (relative to obj loc (69, -548, 15)): low end-pulley cluster is X[30.1,32.2], Z[1.14,4.66]
            if min(xs) > 29.8 and min(zs) < 4.5 and max(zs) < 5.0:
                print(f"  MATCH local X[{min(xs):.2f},{max(xs):.2f}] Y[{min(ys):.2f},{max(ys):.2f}] Z[{min(zs):.2f},{max(zs):.2f}] v={len(comp)}")
                for v in comp:
                    v.co.z += SHIFT_Z
                moved_islands += 1
        bm.to_mesh(obj.data)
        bm.free()
        obj.data.update()
    print(f"REPAIR_CABLEWAY moved_islands={moved_islands} shift_z={SHIFT_Z}")
    if moved_islands == 0:
        for obj in list(bpy.context.scene.objects):
            if obj.type == "MESH":
                print("  OBJ", obj.name, "loc=", tuple(obj.location), "matrix_pos=", tuple(obj.matrix_world.translation), "verts=", len(obj.data.vertices))
                ws = [obj.matrix_world @ v.co for v in obj.data.vertices]
                print("   X[%.2f,%.2f] Y[%.2f,%.2f] Z[%.2f,%.2f]" % (min(w.x for w in ws), max(w.x for w in ws), min(w.y for w in ws), max(w.y for w in ws), min(w.z for w in ws), max(w.z for w in ws)))
        raise SystemExit("no low pulley islands matched — aborting")
    bpy.ops.export_scene.gltf(
        filepath=GLB,
        export_format="GLB",
        export_apply=True,
        export_yup=True,
        export_materials="EXPORT",
    )
    print("EXPORTED", GLB)


if __name__ == "__main__":
    main()
