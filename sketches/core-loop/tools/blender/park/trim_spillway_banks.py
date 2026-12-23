"""Removes connected mesh islands from spillway_penstock_banks.glb that intrude inside
wasteway_chute's footprint (half-width 15 m + 1 m = 16 m, half-length 107 m + 1 m = 108 m),
leaving the rest of the forecourt relief GLB untouched.

Usage:
  Blender --background --python-exit-code 1 --python sketches/core-loop/tools/blender/park/trim_spillway_banks.py
"""
import math
from pathlib import Path

import bmesh
import bpy

ROOT = Path(__file__).resolve().parents[3]
GLB = ROOT / "assets" / "models" / "park" / "spillway_penstock_banks.glb"

# wasteway_chute row from src/world/park/park_flume.json
CHUTE_AT = (85.0, 335.0)
CHUTE_YAW_DEG = 37.4
CHUTE_HALF_W = 15.0 + 1.0   # width 30 / 2 + 1 m margin
CHUTE_HALF_L = 107.0 + 1.0  # length 214 / 2 + 1 m margin


def _in_chute(wx, wz):
    a = math.radians(CHUTE_YAW_DEG)
    dx = wx - CHUTE_AT[0]
    dz = wz - CHUTE_AT[1]
    lx = dx * math.cos(a) - dz * math.sin(a)
    lz = dx * math.sin(a) + dz * math.cos(a)
    return abs(lx) <= CHUTE_HALF_W and abs(lz) <= CHUTE_HALF_L


def _find(parent, x):
    while parent[x] != x:
        parent[x] = parent[parent[x]]
        x = parent[x]
    return x


def _union(parent, a, b):
    ra, rb = _find(parent, a), _find(parent, b)
    if ra != rb:
        parent[rb] = ra


def main():
    assert GLB.exists(), f"missing {GLB}"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(GLB))

    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    assert len(objs) == 1, f"expected 1 mesh object, got {[o.name for o in objs]}"
    obj = objs[0]
    mw = obj.matrix_world

    # Remember: glTF Y-up imports into Blender Z-up as (x, -z, y) -> world Godot XZ = (bl.x, -bl.y)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()

    # Weld-key by rounded 3D position so split UV/normal seams stay grouped in their true island
    n_verts = len(bm.verts)
    parent = list(range(n_verts))
    pos_rep = {}
    for v in bm.verts:
        key = (round(v.co.x, 3), round(v.co.y, 3), round(v.co.z, 3))
        if key in pos_rep:
            _union(parent, v.index, pos_rep[key])
        else:
            pos_rep[key] = v.index
    for f in bm.faces:
        vs = f.verts
        for i in range(1, len(vs)):
            _union(parent, vs[0].index, vs[i].index)

    bad_roots = set()
    all_roots = set()
    for v in bm.verts:
        r = _find(parent, v.index)
        all_roots.add(r)
        bl_w = mw @ v.co
        # Blender Z-up -> Godot Y-up: (x, z, -y), so Godot XZ = (bl_w.x, -bl_w.y)
        if _in_chute(bl_w.x, -bl_w.y):
            bad_roots.add(r)

    del_faces = [f for f in bm.faces if _find(parent, f.verts[0].index) in bad_roots]
    kept_faces = len(bm.faces) - len(del_faces)
    before_faces = len(bm.faces)
    bmesh.ops.delete(bm, geom=del_faces, context="FACES")
    loose_verts = [v for v in bm.verts if not v.link_faces]
    if loose_verts:
        bmesh.ops.delete(bm, geom=loose_verts, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()

    # Re-export cleanly preserving node name, translation, materials, normals, UVs, and vertex colors
    bpy.ops.export_scene.gltf(
        filepath=str(GLB),
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_texcoords=True,
        export_normals=True,
        export_attributes=True,
        export_materials="EXPORT",
    )
    print(
        f"TRIM_SPILLWAY_BANKS islands_total={len(all_roots)} removed={len(bad_roots)} "
        f"faces_before={before_faces} faces_removed={len(del_faces)} faces_kept={kept_faces} "
        f"loose_verts_removed={len(loose_verts)}"
    )
    assert len(bad_roots) > 0, "expected to remove intruding islands inside wasteway_chute"
    assert kept_faces > 0, "refusing to emit empty mesh"


if __name__ == "__main__":
    main()
