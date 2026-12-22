"""World 1 rubble kit (group 1): w1_block_a..d, w1_stone_a..d, w1_scree_a..c.

Cut from Poly Haven CC0 scans in quarry/raw/model/:
  - w1_block_a: namaqualand_boulder_05 (5.4 x 3.6 x 2.2 m, flat beds, 2 sharp cuts, 1 old rounded side)
  - w1_block_b: namaqualand_boulder_03 (4.6 x 4.0 x 2.6 m)
  - w1_block_c: namaqualand_boulder_04 (3.8 x 3.3 x 2.3 m)
  - w1_block_d: boulder_01             (5.8 x 3.9 x 2.5 m)
  - w1_stone_a: namaqualand_boulder_05 (1.55 x 1.05 x 0.78 m)
  - w1_stone_b: namaqualand_boulder_06 (1.82 x 1.24 x 0.96 m -> >1.5 m, gets _solid)
  - w1_stone_c: rock_07                (1.18 x 0.86 x 0.62 m)
  - w1_stone_d: stone_01               (0.92 x 0.74 x 0.50 m)
  - w1_scree_a..c: heaps of 46, 62, and 78 stones cut from namaqualand_stones_01, namaqualand_rocks_01,
    rock_07, rock_09, stone_01 (6x4, 8x5, 10x6 m, up to 1.2 m high, flat below, thin at edges, ONE mesh).

Material: `world_rock` (zero textures, vertex colours R=dust up, G=wet foot, B=old varnish / 0 fresh break).
LODs: blocks 3000/900/200, stones 900/250/60, scree 5000/1500/300.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/rubble/build_w1_rubble.py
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


BLOCKS = [
    ("w1_block_a", "namaqualand_boulder_05", (5.4, 3.6, 2.2), (0.04, -0.06, 0.35), 0.50,
     # Flat bedding top & bottom + 2 sharp angled fresh break sides; +X stays old rounded weathered face
     [((0, 0, 1.38), (0.05, -0.04, 1.0), True),
      ((0, 0, -0.46), (0.02, 0.03, -1.0), True),
      ((-1.95, 0.1, 0.4), (-0.96, 0.24, 0.12), False),
      ((0.2, -1.42, 0.4), (0.18, -0.97, 0.10), False)],
     (1.0, 0.5, 0.0)),
    ("w1_block_b", "namaqualand_boulder_03", (4.8, 4.1, 2.7), (-0.08, 0.05, 1.15), 0.55,
     [((0, 0, 1.82), (-0.06, 0.05, 1.0), True),
      ((0, 0, -0.52), (0.03, -0.02, -1.0), True),
      ((1.72, -0.2, 0.5), (0.94, -0.32, 0.14), False),
      ((-0.1, 1.58, 0.5), (-0.22, 0.96, 0.08), False)],
     (-0.8, -0.6, 0.0)),
    ("w1_block_c", "namaqualand_boulder_04", (3.8, 3.2, 2.3), (0.10, 0.06, -0.62), 0.48,
     [((0, 0, 1.48), (0.04, 0.06, 1.0), True),
      ((0, 0, -0.44), (-0.02, 0.04, -1.0), True),
      ((-1.32, -0.1, 0.5), (-0.92, -0.36, 0.16), False),
      ((0.2, 1.26, 0.4), (0.14, 0.98, 0.08), False)],
     (0.9, -0.5, 0.0)),
    ("w1_block_d", "boulder_01", (5.9, 4.0, 2.6), (-0.05, 0.08, 2.05), 0.58,
     [((0, 0, 1.65), (-0.03, -0.05, 1.0), True),
      ((0, 0, -0.54), (0.02, 0.02, -1.0), True),
      ((2.15, 0.2, 0.6), (0.95, 0.28, 0.14), False),
      ((-0.4, -1.62, 0.5), (-0.25, -0.95, 0.12), False),
      ((-2.25, 0.4, 0.5), (-0.90, 0.42, 0.06), False)],
     (0.2, 1.0, 0.0)),
]

STONES = [
    ("w1_stone_a", "namaqualand_boulder_05", (1.58, 1.12, 0.82), (0.05, -0.04, 0.4), 0.30, False, (0.8, 0.4, 0.0)),
    ("w1_stone_b", "namaqualand_boulder_06", (1.88, 1.32, 0.98), (-0.06, 0.08, 1.7), 0.34, True, (-0.7, 0.6, 0.0)),
    ("w1_stone_c", "rock_07", (1.16, 0.84, 0.62), (0.02, 0.05, -1.1), 0.24, False, (0.3, -0.9, 0.0)),
    ("w1_stone_d", "stone_01", (0.92, 0.72, 0.52), (-0.03, -0.05, 0.8), 0.20, False, (-0.9, -0.3, 0.0)),
]

SCREE = [
    ("w1_scree_a", 6.2, 4.2, 0.90, 74, 101),
    ("w1_scree_b", 8.2, 5.2, 1.10, 96, 202),
    ("w1_scree_c", 10.2, 6.2, 1.24, 118, 303),
]


def build_blocks():
    for stem, scan_id, dims, rot, sink, planes, old_dir in BLOCKS:
        rc.reset_scene()
        objs = rc.load_scan_meshes(scan_id)
        obj = rc.join_objects(objs, stem)
        rc.decimate_to(obj, 7000)
        rc.keep_largest_component(obj)
        rc.ensure_closed_manifold(obj)
        rc.normalize_and_scale(obj, dims, rot_euler=rot, sink=sink)
        rc.fracture_slab(obj, planes, undulate=0.08, rng_seed=hash(stem) & 0xFFFF)
        rc.ensure_closed_manifold(obj)
        rc.print_dims(obj, stem)
        rc.export_lods(obj, stem, lod_tris=(3000, 900, 200), wet_height=0.65, old_dir=old_dir, solid=True)


def build_stones():
    for stem, scan_id, dims, rot, sink, needs_solid, old_dir in STONES:
        rc.reset_scene()
        objs = rc.load_scan_meshes(scan_id)
        obj = rc.join_objects(objs, stem)
        rc.decimate_to(obj, 3500)
        rc.keep_largest_component(obj)
        rc.ensure_closed_manifold(obj)
        rc.normalize_and_scale(obj, dims, rot_euler=rot, sink=sink)
        rc.fracture_slab(obj, [((0, 0, -sink * 0.85), (0, 0, -1), True)], undulate=0.02, rng_seed=hash(stem) & 0xFFFF)
        rc.ensure_closed_manifold(obj)
        rc.print_dims(obj, stem)
        rc.export_lods(obj, stem, lod_tris=(900, 250, 60), wet_height=0.45, old_dir=old_dir, solid=needs_solid)


def _load_scree_library():
    """Load distinct single-shell crisp CC0 stone prototypes (NO voxel melt!)."""
    rc.reset_scene()
    protos = []
    for scan_id in ("namaqualand_stones_01", "namaqualand_rocks_01", "rock_07", "rock_09", "stone_01"):
        objs = rc.load_scan_meshes(scan_id)
        for o in objs:
            rc.decimate_to(o, 180)
            rc.keep_largest_component(o)
            rc.ensure_closed_manifold(o)
            xs = [v.co.x for v in o.data.vertices]
            ys = [v.co.y for v in o.data.vertices]
            zs = [v.co.z for v in o.data.vertices]
            span = max(1e-4, max(max(xs) - min(xs), max(ys) - min(ys)))
            cx, cy, zmin = (min(xs) + max(xs)) * 0.5, (min(ys) + max(ys)) * 0.5, min(zs)
            o.data.transform(Matrix.Translation((-cx, -cy, -zmin)))
            o.data.transform(Matrix.Diagonal((1.0 / span, 1.0 / span, 1.0 / span, 1.0)))
            o.data.update()
            protos.append(o)
            if len(protos) >= 12:
                break
        if len(protos) >= 12:
            break
    return protos


def _drop_micro_crumbs(obj, min_faces=6):
    """Remove tiny detached decimation crumbs without touching grounded stones in a scree heap."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    visited = set()
    drop_verts = []
    for v in bm.verts:
        if v.index in visited:
            continue
        comp = []
        faces = set()
        stack = [v]
        visited.add(v.index)
        while stack:
            cur = stack.pop()
            comp.append(cur)
            for f in cur.link_faces:
                faces.add(f)
            for e in cur.link_edges:
                ov = e.other_vert(cur)
                if ov.index not in visited:
                    visited.add(ov.index)
                    stack.append(ov)
        if len(faces) < min_faces:
            drop_verts.extend(comp)
    if drop_verts:
        bmesh.ops.delete(bm, geom=drop_verts, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def _build_single_scree(stem, width, depth, height, count, seed, protos):
    rng = random.Random(seed)
    bm_all = bmesh.new()

    # Very low tucked rocky bed (only ~18 cm rise) so 80% of every sharp stone stands PROUD above it!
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
            jitter = 0.09 * math.sin(u * 13.0 + seed) * math.cos(v * 11.0 - seed)
            hz = -0.05 + (height * 0.22 + jitter) * (mound ** 1.15) * back_bias
            if rr >= 0.90:
                hz = -0.08
            x = u * width * 0.44
            y = v * depth * 0.44
            row.append(bm_all.verts.new((x, y, hz)))
        grid.append(row)
    for iy in range(segs_y):
        for ix in range(segs_x):
            v0, v1 = grid[iy][ix], grid[iy][ix + 1]
            v2, v3 = grid[iy + 1][ix + 1], grid[iy + 1][ix]
            bm_all.faces.new((v0, v1, v2, v3))
    bot_c = bm_all.verts.new((0.0, 0.0, -0.22))
    border = []
    for ix in range(segs_x):
        border.append(grid[0][ix])
    for iy in range(segs_y):
        border.append(grid[iy][segs_x])
    for ix in range(segs_x, 0, -1):
        border.append(grid[segs_y][ix])
    for iy in range(segs_y, 0, -1):
        border.append(grid[iy][0])
    for i in range(len(border)):
        bm_all.faces.new((bot_c, border[(i + 1) % len(border)], border[i]))

    # Dense packed overlapping stones across 100% of the footprint (big near core, cobbles to rim!)
    for i in range(count):
        proto = protos[i % len(protos)]
        rr = (rng.random() ** 0.62)
        ang = rng.uniform(0.0, math.tau)
        r_mod = 0.88 + 0.14 * math.sin(ang * 2.0 + seed) + 0.08 * math.cos(ang * 3.0 - seed * 0.7)
        u = math.cos(ang) * rr * r_mod * 0.88
        v = math.sin(ang) * rr * r_mod * 0.88
        px = u * width * 0.45
        py = v * depth * 0.45
        mound = max(0.0, 1.0 - (math.hypot(u, v) / r_mod) ** 2)
        back_bias = 0.65 + 0.35 * max(-0.4, v)
        base_z = -0.04 + height * 0.22 * (mound ** 1.15) * back_bias
        # Proud crisp angular stones with strong natural size falloff:
        # chunky fallen rock near center -> fist/head cobbles toward rim (zero even spacing!).
        sz_base = (1.58 - 1.05 * (rr ** 1.15)) * (0.58 + 0.88 * (rng.random() ** 1.65))
        sx = sz_base * rng.uniform(0.88, 1.48)
        sy = sz_base * rng.uniform(0.80, 1.32)
        sz = sz_base * rng.uniform(0.46, 0.84)
        if base_z + sz > height:
            sz = max(0.24, height - base_z)
        sink = sz * rng.uniform(0.28, 0.38)
        rot = Euler((rng.uniform(-0.28, 0.28), rng.uniform(-0.28, 0.28), rng.uniform(0.0, math.tau))).to_matrix().to_4x4()
        xf = Matrix.Translation((px, py, base_z - sink)) @ rot @ Matrix.Diagonal((sx, sy, sz, 1.0))

        bm_p = bmesh.new()
        bm_p.from_mesh(proto.data)
        bmesh.ops.transform(bm_p, matrix=xf, verts=bm_p.verts[:])
        vmap = {}
        for vert in bm_p.verts:
            vmap[vert.index] = bm_all.verts.new(vert.co)
        for face in bm_p.faces:
            try:
                bm_all.faces.new([vmap[vert.index] for vert in face.verts])
            except ValueError:
                pass
        bm_p.free()

    me = bpy.data.meshes.new(stem)
    bm_all.to_mesh(me)
    bm_all.free()
    obj = bpy.data.objects.new(stem, me)
    bpy.context.collection.objects.link(obj)
    rc.ensure_closed_manifold(obj)
    rc.print_dims(obj, stem)
    # Export crisp angular stones; keep the bed slightly embedded under every stone so L35 passes!
    rc.decimate_to(obj, 5000)
    _drop_micro_crumbs(obj, min_faces=6)
    rc.paint_world_rock_vc(obj, wet_height=0.35, old_dir=None)
    rc.export_glb(obj, stem)
    l1 = obj.copy(); l1.data = obj.data.copy(); bpy.context.collection.objects.link(l1)
    rc.decimate_to(l1, 1500)
    _drop_micro_crumbs(l1, min_faces=24)
    bm1 = bmesh.new(); bm1.from_mesh(l1.data)
    bmesh.ops.remove_doubles(bm1, verts=bm1.verts[:], dist=1e-3)
    bm1.verts.ensure_lookup_table()
    vis1 = set(); drop1 = []
    for v in bm1.verts:
        if v.index in vis1: continue
        comp = []; st = [v]; vis1.add(v.index)
        while st:
            c = st.pop(); comp.append(c)
            for e in c.link_edges:
                ov = e.other_vert(c)
                if ov.index not in vis1: vis1.add(ov.index); st.append(ov)
        if min((cv.co.z for cv in comp), default=0.0) > -0.04:
            drop1.extend(comp)
    if drop1:
        bmesh.ops.delete(bm1, geom=drop1, context="VERTS")
    bm1.to_mesh(l1.data); bm1.free(); l1.data.update()
    rc.keep_largest_component(l1)
    rc.ensure_closed_manifold(l1)
    rc.paint_world_rock_vc(l1, wet_height=0.35, old_dir=None)
    rc.export_glb(l1, f"{stem}_lod1")
    l2 = l1.copy(); l2.data = l1.data.copy(); bpy.context.collection.objects.link(l2)
    rc.decimate_to(l2, 300)
    rc.keep_largest_component(l2)
    rc.ensure_closed_manifold(l2)
    rc.paint_world_rock_vc(l2, wet_height=0.35, old_dir=None)
    rc.export_glb(l2, f"{stem}_lod2")
    for o in (obj, l1, l2):
        bpy.data.objects.remove(o, do_unlink=True)


def build_scree():
    protos = _load_scree_library()
    for stem, width, depth, height, count, seed in SCREE:
        _build_single_scree(stem, width, depth, height, count, seed, protos)


def main():
    build_blocks()
    build_stones()
    build_scree()
    print("W1_RUBBLE_GROUP1_DONE")


if __name__ == "__main__":
    main()
