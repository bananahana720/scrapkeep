"""Stepped sandstone ledges and talus buttresses breaking the straight outline of dam_incline_spine.

Uses the baked heightfield (assets/park/park_dam/ground.bin) so every stepped ledge and fallen block
sits cleanly against the ridge flanks while staying strictly outside the central rail-bed (x=12.5..17.5).
Material slot is Cutbank (mapped to SANDSTONE / spillway_wall.tres in spillway_scenery.gd so world-space
bedding layers run seamlessly at the exact same height as the ridge and neighbouring arches).

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/park/dam_incline_ledges.py
"""
import math
import random
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent))
import bpy  # noqa: E402
import bmesh  # noqa: E402
import common  # noqa: E402
import dam_dressing as dd  # noqa: E402

OUT_GLB = dd.MODELS / "dam_incline_ledges.glb"


def add_rock_box(bm, cx, cy, cz, sx, sy, sz, yaw, rng, flat_bottom=None):
    """Creates a faceted angular sandstone slab/block centered at Godot (cx, cy, cz)."""
    sub = bmesh.new()
    bmesh.ops.create_cube(sub, size=1.0)
    bmesh.ops.subdivide_edges(sub, edges=list(sub.edges), cuts=1, use_grid_fill=True)
    ca, sa = math.cos(yaw), math.sin(yaw)
    for v in sub.verts:
        lx = v.co.x * sx * rng.uniform(0.84, 1.12)
        ly = v.co.y * sy * rng.uniform(0.88, 1.08)
        lz = v.co.z * sz * rng.uniform(0.86, 1.12)
        if v.co.y > 0.2:
            lx *= 0.86
            lz *= 0.88
        wx = cx + lx * ca - lz * sa
        wz = cz + lx * sa + lz * ca
        wy = flat_bottom if (flat_bottom is not None and v.co.y < -0.2) else (cy + ly)
        v.co = (wx, -wz, wy)  # Godot (x, y, z) -> Blender (x, -z, y)
    sub.verts.index_update()
    verts = [bm.verts.new(v.co) for v in sub.verts]
    for f in sub.faces:
        nf = bm.faces.new([verts[v.index] for v in f.verts])
        nf.smooth = False
    sub.free()


def main():
    ground = dd.Ground()
    rng = random.Random(20261222)
    common.reset()
    root = common.empty("dam_incline_ledges_root")
    bm = bmesh.new()

    # Continuous stepped sandstone ledges + overlapping talus along both flanks of incline_spine (x=15, z=320..420).
    # Each step slightly overlaps its downhill neighbour so the formation reads as one fractured rock outcrop
    # grounded at the canyon floor and stays clear of the central rail bed (x=12.5..17.5).
    steps_z = [326.0, 336.0, 346.0, 356.0, 366.0, 376.0, 386.0, 396.0, 406.0, 414.0]
    base_floor = min(ground.h(15.0 + s * 10.5, 414.0) for s in (-1, 1)) - 6.0
    for side in (-1, 1):
        for k, z in enumerate(steps_z):
            # Vary width & height strongly so the flank silhouette breaks into irregular shelves & spurs.
            out_m = 7.4 + (3.0 if k % 3 == 1 else (1.2 if k % 2 == 0 else 2.2)) + rng.uniform(-0.4, 0.7)
            x = 15.0 + side * out_m
            sx = 5.4 + (2.4 if k % 3 == 1 else 0.6) + rng.uniform(-0.3, 0.9)
            sz = 13.8 + rng.uniform(0.0, 2.6)
            y_in = ground.h(15.0 + side * 4.8, z)
            y_out = ground.h(15.0 + side * (out_m + sx * 0.45), z)
            # Keep every ledge seated below the ridge top and extending cleanly under the slope floor.
            y_top = min(y_in - 1.4, max(y_out + 2.8 + (2.6 if k % 3 == 1 else 0.4), y_in - 4.8))
            y_bot = base_floor if k == len(steps_z) - 1 else min(y_out, ground.h(15.0 + side * (out_m + 3.0), min(418.0, z + 10.0))) - 2.5
            sy = max(4.2, y_top - y_bot)
            add_rock_box(bm, x, (y_top + y_bot) * 0.5, z, sx, sy, sz, side * rng.uniform(-0.14, 0.14), rng,
                         flat_bottom=base_floor if k == len(steps_z) - 1 else None)

            # Fallen angular sandstone boulder shoulder hugging the foot of alternate ledges.
            if k % 2 == 0:
                bx = 15.0 + side * (out_m + sx * 0.35 + rng.uniform(0.2, 1.1))
                bz = z + rng.uniform(-2.0, 2.0)
                bsx = rng.uniform(3.2, 5.2)
                bsy = rng.uniform(2.6, 4.4)
                bsz = rng.uniform(3.4, 5.6)
                by_g = ground.h(bx, bz)
                add_rock_box(bm, bx, by_g + bsy * 0.42 - 0.9, bz, bsx, bsy, bsz, rng.uniform(0, math.tau), rng)

    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    mesh = bpy.data.meshes.new("dam_incline_ledges")
    bm.to_mesh(mesh)
    bm.free()

    mat = bpy.data.materials.new("Cutbank")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (0.57, 0.247, 0.135, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.88
    mesh.materials.append(mat)

    obj = bpy.data.objects.new("dam_incline_ledges", mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = root
    common.export(root, str(OUT_GLB))
    print(f"EXPORTED {OUT_GLB} tris={sum(len(p.vertices) - 2 for p in mesh.polygons)}")


if __name__ == "__main__":
    main()
