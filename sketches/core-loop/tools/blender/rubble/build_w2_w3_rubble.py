"""World 2 & World 3 rubble kit (group 3):
  World 2 (volcanic basalt & cinder, textureless `world_rock`):
    - w2_column_a: upright cluster of 5 irregular 6-sided basalt columns (0.8-1.2 m thick, 1.6-5.2 m tall)
    - w2_column_b: 2 fallen broken basalt columns lying cross-angled (4.8 m & 2.7 m)
    - w2_column_c: 3 jagged snapped column stubs wedged leaning (2.2-3.9 m)
    - w2_column_d: single long stepped fractured basalt column lying flat (5.8 m)
    - w2_block_a..c: sharp fractured basalt/cinder blocks (3.5-5.8 m, LOD 3000/900/200 + _solid)
    - w2_scree_a..c: sharp angular basalt/cinder scree heaps (6-10 m, LOD 5000/1500/300, no _solid)
  World 3 (pale wind-worn limestone slabs & balanced cap rocks, textureless `world_rock`):
    - w3_slab_a..d: pale wind-worn slabs 2-5 m lying like fallen books (LOD 3000/900/200 + _solid)
    - w3_cap_a..b: two balanced cap rocks on narrow wind-eroded necks (4.4 m & 6.0 m, LOD 3000/900/200 + _solid)

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/rubble/build_w2_w3_rubble.py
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


def _make_irregular_hex_column(radius, length, seed=1, segs_z=12):
    """Build an authentic irregular 6-sided basalt column (never a regular prism!)."""
    rng = random.Random(seed)
    # 5, 6, or 7 sides weighted strongly to irregular 6-sided columnar jointing
    sides = 6 if rng.random() < 0.80 else rng.choice([5, 7])
    angles = []
    radii = []
    for i in range(sides):
        base_a = (i / sides) * math.tau
        angles.append(base_a + rng.uniform(-0.22, 0.22))
        radii.append(radius * rng.uniform(0.80, 1.18))
    angles.sort()

    bm = bmesh.new()
    rings = []
    for iz in range(segs_z + 1):
        t = iz / segs_z
        z = t * length
        # Subtle axial bow + columnar pinch/swell + cross-joint horizontal fracture steps
        bow_x = math.sin(t * math.pi + seed) * radius * 0.08
        bow_y = math.cos(t * math.pi * 0.8 + seed) * radius * 0.06
        joint = 1.0 - 0.045 * math.exp(-((t - 0.35) / 0.04) ** 2) - 0.055 * math.exp(-((t - 0.72) / 0.045) ** 2)
        ring = []
        for s in range(sides):
            ang = angles[s] + math.sin(t * 2.5 + seed + s) * 0.03
            rr = radii[s] * joint * (1.0 + math.sin(t * 6.0 + s * 1.9 + seed) * 0.035)
            # Jagged top & bottom ball-and-socket cross-fractures!
            zz = z
            if iz == segs_z:
                zz += rng.uniform(-0.14, 0.16) * radius + math.sin(ang * 2.0 + seed) * 0.08 * radius
            elif iz == 0:
                zz += rng.uniform(-0.08, 0.08) * radius
            ring.append(bm.verts.new((bow_x + math.cos(ang) * rr, bow_y + math.sin(ang) * rr, zz)))
        rings.append(ring)

    fresh_layer = bm.faces.layers.int.new("fresh")
    for iz in range(segs_z):
        for s in range(sides):
            ns = (s + 1) % sides
            f = bm.faces.new((rings[iz][s], rings[iz][ns], rings[iz + 1][ns], rings[iz + 1][s]))
            f[fresh_layer] = 0

    # Ball-and-socket concave/convex fractured top & bottom caps (tagged fresh=1 -> B=0 varnish!)
    top_c = sum((v.co for v in rings[-1]), Vector((0, 0, 0))) / sides
    top_c.z += rng.uniform(-0.16, 0.14) * radius
    tv = bm.verts.new(top_c)
    for s in range(sides):
        ns = (s + 1) % sides
        f = bm.faces.new((rings[-1][s], rings[-1][ns], tv))
        f[fresh_layer] = 1

    bot_c = sum((v.co for v in rings[0]), Vector((0, 0, 0))) / sides
    bot_c.z -= rng.uniform(-0.05, 0.12) * radius
    bv = bm.verts.new(bot_c)
    for s in range(sides):
        ns = (s + 1) % sides
        f = bm.faces.new((rings[0][ns], rings[0][s], bv))
        f[fresh_layer] = 1

    # Add subtle bevelled sharp-edge micro-chipped detail via edge subdivision along longitudinal edges
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(f"col_{seed}")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(f"col_{seed}", me)
    bpy.context.collection.objects.link(obj)
    # Give each column a crisp chisel-break notch across the top so it never reads as a flat cut cylinder
    n_ang = rng.uniform(0.0, math.tau)
    no = (math.cos(n_ang) * 0.28, math.sin(n_ang) * 0.28, 0.96)
    rc.fracture_slab(obj, [((0.0, 0.0, length - radius * 0.10), no, False)], undulate=0.04, rng_seed=seed)
    return obj


def _export_column_group(obj, stem, wet_height=0.65):
    """Export multi-column basalt group WITHOUT keep_largest_component (keeps all 5/2/3 columns intact!)."""
    rc.ensure_closed_manifold(obj)
    rc.print_dims(obj, stem)
    # LOD0
    l0 = obj.copy(); l0.data = obj.data.copy(); bpy.context.collection.objects.link(l0)
    rc.paint_world_rock_vc(l0, wet_height=wet_height)
    rc.export_glb(l0, stem)
    # Solid (single clean proxy per group — keep all columns!)
    sol = obj.copy(); sol.data = obj.data.copy(); bpy.context.collection.objects.link(sol)
    rc.decimate_to(sol, 200)
    rc.ensure_closed_manifold(sol)
    sol.data.materials.clear()
    sol.data.materials.append(rc.make_world_rock_material())
    rc.export_glb(sol, f"{stem}_solid")
    # LOD1
    l1 = obj.copy(); l1.data = obj.data.copy(); bpy.context.collection.objects.link(l1)
    rc.decimate_to(l1, 900)
    rc.ensure_closed_manifold(l1)
    rc.paint_world_rock_vc(l1, wet_height=wet_height)
    rc.export_glb(l1, f"{stem}_lod1")
    # LOD2
    l2 = l1.copy(); l2.data = l1.data.copy(); bpy.context.collection.objects.link(l2)
    rc.decimate_to(l2, 200)
    rc.ensure_closed_manifold(l2)
    rc.paint_world_rock_vc(l2, wet_height=wet_height)
    rc.export_glb(l2, f"{stem}_lod2")
    for o in (obj, l0, sol, l1, l2):
        bpy.data.objects.remove(o, do_unlink=True)


def build_w2_columns():
    # w2_column_a: group of FIVE irregular basalt columns still upright (hero 5.2 m + 4 stepped siblings)
    rc.reset_scene()
    cols = []
    cluster = [
        (0.56, 5.85, (0.0, 0.0, -0.65), (0.02, -0.02, 0.2), 11),
        (0.50, 4.90, (0.86, 0.34, -0.65), (0.03, 0.02, 1.1), 12),
        (0.46, 3.85, (-0.78, 0.42, -0.65), (-0.02, 0.04, 2.3), 13),
        (0.52, 2.95, (0.36, -0.82, -0.65), (0.04, -0.03, -0.7), 14),
        (0.43, 2.25, (-0.54, -0.64, -0.65), (-0.03, -0.02, 0.8), 15),
    ]
    for r, h, loc, rot, seed in cluster:
        c = _make_irregular_hex_column(r, h, seed=seed, segs_z=12)
        c.data.transform(Euler(rot).to_matrix().to_4x4())
        c.data.transform(Matrix.Translation(loc))
        c.data.update()
        cols.append(c)
    obj = rc.join_objects(cols, "w2_column_a")
    _export_column_group(obj, "w2_column_a", wet_height=0.75)

    # w2_column_b: 2 fallen broken basalt columns crossed cleanly on the ground (both grounded at -0.34!)
    rc.reset_scene()
    c1 = _make_irregular_hex_column(0.52, 4.8, seed=21, segs_z=14)
    c1.data.transform(Euler((1.51, 0.0, 0.22)).to_matrix().to_4x4())
    c1_lo = min(v.co.z for v in c1.data.vertices)
    c1.data.transform(Matrix.Translation((-1.6, -0.35, -c1_lo - 0.34)))
    c2 = _make_irregular_hex_column(0.46, 2.8, seed=22, segs_z=10)
    c2.data.transform(Euler((1.42, 0.0, -0.88)).to_matrix().to_4x4())
    c2_lo = min(v.co.z for v in c2.data.vertices)
    c2.data.transform(Matrix.Translation((0.7, 0.75, -c2_lo - 0.34)))
    obj = rc.join_objects([c1, c2], "w2_column_b")
    _export_column_group(obj, "w2_column_b", wet_height=0.55)

    # w2_column_c: 3 jagged snapped basalt stubs leaning outward from a broken socket (all buried at -0.60)
    rc.reset_scene()
    stubs = [
        (0.54, 4.0, (0.28, -0.18, 0.2), (-0.4, -0.2, -0.60), 31),
        (0.48, 3.1, (-0.34, 0.26, 1.4), (0.55, 0.30, -0.60), 32),
        (0.44, 2.4, (0.14, 0.42, -0.9), (0.15, -0.65, -0.60), 33),
    ]
    scols = []
    for r, h, rot, loc, seed in stubs:
        c = _make_irregular_hex_column(r, h, seed=seed, segs_z=10)
        c.data.transform(Euler(rot).to_matrix().to_4x4())
        z_lo = min(v.co.z for v in c.data.vertices)
        c.data.transform(Matrix.Translation((loc[0], loc[1], -z_lo - 0.60)))
        scols.append(c)
    obj = rc.join_objects(scols, "w2_column_c")
    _export_column_group(obj, "w2_column_c", wet_height=0.65)

    # w2_column_d: single long fractured 6-sided basalt column lying flat (5.8 m)
    rc.reset_scene()
    c = _make_irregular_hex_column(0.58, 5.8, seed=41, segs_z=16)
    c.data.transform(Euler((1.53, 0.05, 0.14)).to_matrix().to_4x4())
    zs = [v.co.z for v in c.data.vertices]
    xs = [v.co.x for v in c.data.vertices]
    ys = [v.co.y for v in c.data.vertices]
    c.data.transform(Matrix.Translation((-(min(xs) + max(xs)) * 0.5, -(min(ys) + max(ys)) * 0.5, -min(zs) - 0.38)))
    c.data.update()
    c.name = "w2_column_d"
    _export_column_group(c, "w2_column_d", wet_height=0.50)


W2_BLOCKS = [
    ("w2_block_a", "namaqualand_boulder_04", (4.8, 3.6, 2.8), (0.12, -0.08, 0.6), 0.55,
     [((0, 0, 1.95), (0.28, -0.18, 0.94), False),
      ((-1.75, 0.1, 0.6), (-0.92, 0.32, 0.22), False),
      ((1.68, -0.2, 0.6), (0.88, -0.40, 0.25), False),
      ((0.2, -1.35, 0.5), (0.12, -0.96, 0.22), False)],
     (0.0, 1.0, 0.0)),
    ("w2_block_b", "boulder_01", (5.6, 4.1, 3.0), (-0.10, 0.06, -0.8), 0.60,
     [((0, 0, 2.15), (-0.30, 0.22, 0.92), False),
      ((1.88, 0.3, 0.7), (0.94, 0.24, 0.22), False),
      ((-1.92, -0.2, 0.6), (-0.86, -0.44, 0.26), False),
      ((0.0, 1.48, 0.5), (-0.16, 0.94, 0.30), False)],
     (0.5, -0.8, 0.0)),
    ("w2_block_c", "namaqualand_boulder_03", (3.7, 3.1, 2.4), (0.08, 0.10, 1.9), 0.50,
     [((0, 0, 1.62), (0.22, 0.32, 0.92), False),
      ((-1.28, -0.1, 0.5), (-0.95, -0.22, 0.20), False),
      ((1.22, 0.2, 0.5), (0.92, 0.36, 0.16), False),
      ((0.1, -1.12, 0.4), (0.18, -0.95, 0.26), False)],
     (-0.7, 0.7, 0.0)),
]

W2_SCREE = [
    ("w2_scree_a", 6.0, 4.4, 0.95, 76, 401),
    ("w2_scree_b", 8.0, 5.4, 1.15, 98, 502),
    ("w2_scree_c", 10.0, 6.2, 1.28, 120, 603),
]


def build_w2_blocks():
    for stem, scan_id, dims, rot, sink, planes, old_dir in W2_BLOCKS:
        rc.reset_scene()
        objs = rc.load_scan_meshes(scan_id)
        obj = rc.join_objects(objs, stem)
        rc.decimate_to(obj, 7000)
        rc.keep_largest_component(obj)
        rc.ensure_closed_manifold(obj)
        rc.normalize_and_scale(obj, dims, rot_euler=rot, sink=sink)
        rc.fracture_slab(obj, planes, undulate=0.07, rng_seed=hash(stem) & 0xFFFF)
        rc.ensure_closed_manifold(obj)
        rc.print_dims(obj, stem)
        rc.export_lods(obj, stem, lod_tris=(3000, 900, 200), wet_height=0.65, old_dir=old_dir, solid=True)


def build_w2_scree():
    rc.reset_scene()
    protos = []
    # Sharp angular cinder & broken basalt fragments
    for scan_id in ("rock_07", "rock_09", "namaqualand_rocks_01", "namaqualand_stones_01"):
        for o in rc.load_scan_meshes(scan_id):
            rc.decimate_to(o, 150)
            rc.keep_largest_component(o)
            rc.ensure_closed_manifold(o)
            xs = [v.co.x for v in o.data.vertices]
            ys = [v.co.y for v in o.data.vertices]
            zs = [v.co.z for v in o.data.vertices]
            span = max(1e-4, max(max(xs) - min(xs), max(ys) - min(ys)))
            o.data.transform(Matrix.Translation((-(min(xs) + max(xs)) * 0.5, -(min(ys) + max(ys)) * 0.5, -min(zs))))
            o.data.transform(Matrix.Diagonal((1.0 / span, 1.0 / span, 1.0 / span, 1.0)))
            o.data.update()
            protos.append(o)
            if len(protos) >= 10:
                break
        if len(protos) >= 10:
            break
    # Add 2 broken short hex column chunks mixed into basalt scree heaps!
    for sid in (71, 72):
        hc = _make_irregular_hex_column(0.42, 0.95, seed=sid, segs_z=3)
        xs = [v.co.x for v in hc.data.vertices]
        ys = [v.co.y for v in hc.data.vertices]
        zs = [v.co.z for v in hc.data.vertices]
        span = max(1e-4, max(max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)))
        hc.data.transform(Matrix.Translation((-(min(xs) + max(xs)) * 0.5, -(min(ys) + max(ys)) * 0.5, -min(zs))))
        hc.data.transform(Matrix.Diagonal((1.0 / span, 1.0 / span, 1.0 / span, 1.0)))
        hc.data.update()
        protos.append(hc)

    for stem, width, depth, height, count, seed in W2_SCREE:
        rng = random.Random(seed)
        bm_all = bmesh.new()
        segs_x, segs_y = 14, 10
        grid = []
        for iy in range(segs_y + 1):
            row = []
            v = (iy / segs_y) * 2.0 - 1.0
            for ix in range(segs_x + 1):
                u = (ix / segs_x) * 2.0 - 1.0
                ang = math.atan2(v, u)
                r_mod = 0.86 + 0.16 * math.sin(ang * 2.0 + seed) + 0.09 * math.cos(ang * 3.0 - seed * 0.6)
                rr = math.hypot(u, v) / r_mod
                mound = max(0.0, 1.0 - rr * rr)
                hz = -0.05 + height * 0.22 * (mound ** 1.15)
                if rr >= 0.90:
                    hz = -0.08
                row.append(bm_all.verts.new((u * width * 0.44, v * depth * 0.44, hz)))
            grid.append(row)
        for iy in range(segs_y):
            for ix in range(segs_x):
                bm_all.faces.new((grid[iy][ix], grid[iy][ix + 1], grid[iy + 1][ix + 1], grid[iy + 1][ix]))
        bot_c = bm_all.verts.new((0.0, 0.0, -0.22))
        border = ([grid[0][ix] for ix in range(segs_x)] + [grid[iy][segs_x] for iy in range(segs_y)]
                  + [grid[segs_y][ix] for ix in range(segs_x, 0, -1)] + [grid[iy][0] for iy in range(segs_y, 0, -1)])
        for i in range(len(border)):
            bm_all.faces.new((bot_c, border[(i + 1) % len(border)], border[i]))

        for i in range(count):
            proto = protos[i % len(protos)]
            rr = rng.random() ** 0.62
            ang = rng.uniform(0.0, math.tau)
            r_mod = 0.86 + 0.16 * math.sin(ang * 2.0 + seed) + 0.09 * math.cos(ang * 3.0 - seed * 0.6)
            u = math.cos(ang) * rr * r_mod * 0.88
            v = math.sin(ang) * rr * r_mod * 0.88
            px, py = u * width * 0.45, v * depth * 0.45
            mound = max(0.0, 1.0 - (math.hypot(u, v) / r_mod) ** 2)
            base_z = -0.04 + height * 0.22 * (mound ** 1.15)
            sz_base = (1.52 - 0.98 * (rr ** 1.1)) * (0.55 + 0.92 * (rng.random() ** 1.5))
            sx = sz_base * rng.uniform(0.85, 1.55)
            sy = sz_base * rng.uniform(0.70, 1.25)
            sz = sz_base * rng.uniform(0.55, 0.95)
            if base_z + sz > height:
                sz = max(0.24, height - base_z)
            sink = sz * rng.uniform(0.22, 0.34)
            rot = Euler((rng.uniform(-0.45, 0.45), rng.uniform(-0.45, 0.45), rng.uniform(0.0, math.tau))).to_matrix().to_4x4()
            xf = Matrix.Translation((px, py, base_z - sink)) @ rot @ Matrix.Diagonal((sx, sy, sz, 1.0))
            bm_p = bmesh.new()
            bm_p.from_mesh(proto.data)
            bmesh.ops.transform(bm_p, matrix=xf, verts=bm_p.verts[:])
            vmap = {vert.index: bm_all.verts.new(vert.co) for vert in bm_p.verts}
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
        rc.decimate_to(obj, 5000)
        rc.paint_world_rock_vc(obj, wet_height=0.35)
        rc.export_glb(obj, stem)
        l1 = obj.copy(); l1.data = obj.data.copy(); bpy.context.collection.objects.link(l1)
        rc.solid_voxel_remesh(l1, target_res=36)
        rc.decimate_to(l1, 1500)
        rc.ensure_closed_manifold(l1)
        rc.paint_world_rock_vc(l1, wet_height=0.35)
        rc.export_glb(l1, f"{stem}_lod1")
        l2 = l1.copy(); l2.data = l1.data.copy(); bpy.context.collection.objects.link(l2)
        rc.decimate_to(l2, 300)
        rc.keep_largest_component(l2)
        rc.ensure_closed_manifold(l2)
        rc.paint_world_rock_vc(l2, wet_height=0.35)
        rc.export_glb(l2, f"{stem}_lod2")
        for o in (obj, l1, l2):
            bpy.data.objects.remove(o, do_unlink=True)


W3_SLABS = [
    # (stem, plates_list) — pale wind-worn slabs lying like fallen books!
    ("w3_slab_a", [
        ("namaqualand_boulder_05", (2.8, 2.0, 0.52), (0.14, 0.08, 0.2), (-0.1, 0.0, -0.22)),
        ("namaqualand_boulder_03", (2.3, 1.7, 0.42), (0.28, -0.06, 0.45), (0.35, 0.20, 0.16)),
    ]),
    ("w3_slab_b", [
        ("boulder_01", (4.0, 2.6, 0.62), (-0.10, 0.16, -0.3), (-0.3, -0.1, -0.26)),
        ("namaqualand_boulder_04", (3.2, 2.1, 0.48), (-0.24, 0.12, 0.15), (0.45, 0.35, 0.18)),
        ("namaqualand_boulder_06", (2.4, 1.6, 0.38), (0.08, 0.34, 0.65), (-0.55, -0.30, 0.36)),
    ]),
    ("w3_slab_c", [
        ("namaqualand_boulder_03", (4.9, 3.0, 0.68), (0.08, -0.12, 0.18), (0.0, 0.0, -0.30)),
        ("namaqualand_boulder_05", (3.8, 2.4, 0.50), (0.20, -0.05, -0.25), (0.40, -0.28, 0.22)),
    ]),
    ("w3_slab_d", [
        ("namaqualand_boulder_04", (3.3, 2.3, 0.56), (-0.06, 0.22, 0.55), (0.0, 0.0, -0.24)),
        ("boulder_01", (2.5, 1.8, 0.44), (0.16, 0.18, -0.4), (-0.35, 0.24, 0.18)),
    ]),
]


def build_w3_slabs():
    for stem, plates in W3_SLABS:
        rc.reset_scene()
        parts = []
        for idx, (sid, dims, rot, loc) in enumerate(plates):
            objs = rc.load_scan_meshes(sid)
            o = rc.join_objects(objs, f"plate_{idx}")
            rc.decimate_to(o, 2200)
            rc.keep_largest_component(o)
            rc.ensure_closed_manifold(o)
            rc.normalize_and_scale(o, dims, rot_euler=(0, 0, 0), sink=0.0)
            # Crisp flat bedding planes top & bottom so slabs read like wind-worn stone books
            t_z = dims[2] * 0.86
            b_z = dims[2] * 0.14
            rc.fracture_slab(o, [((0, 0, t_z), (0.02, -0.03, 1.0), True), ((0, 0, b_z), (0.0, 0.02, -1.0), True)],
                             undulate=0.035, rng_seed=hash(stem) + idx * 13)
            o.data.transform(Euler(rot).to_matrix().to_4x4())
            o.data.transform(Matrix.Translation(loc))
            o.data.update()
            parts.append(o)
        obj = rc.join_objects(parts, stem)
        rc.print_dims(obj, stem)
        # Export LODs + watertight solid
        l0 = obj.copy(); l0.data = obj.data.copy(); bpy.context.collection.objects.link(l0)
        rc.decimate_to(l0, 3000)
        rc.ensure_closed_manifold(l0)
        rc.paint_world_rock_vc(l0, wet_height=0.45)
        rc.export_glb(l0, stem)
        sol = obj.copy(); sol.data = obj.data.copy(); bpy.context.collection.objects.link(sol)
        rc.solid_voxel_remesh(sol, target_res=20)
        rc.decimate_to(sol, 200)
        rc.ensure_closed_manifold(sol)
        sol.data.materials.clear()
        sol.data.materials.append(rc.make_world_rock_material())
        rc.export_glb(sol, f"{stem}_solid")
        l1 = obj.copy(); l1.data = obj.data.copy(); bpy.context.collection.objects.link(l1)
        rc.solid_voxel_remesh(l1, target_res=32)
        rc.decimate_to(l1, 900)
        rc.ensure_closed_manifold(l1)
        rc.paint_world_rock_vc(l1, wet_height=0.45)
        rc.export_glb(l1, f"{stem}_lod1")
        l2 = l1.copy(); l2.data = l1.data.copy(); bpy.context.collection.objects.link(l2)
        rc.decimate_to(l2, 200)
        rc.keep_largest_component(l2)
        rc.ensure_closed_manifold(l2)
        rc.paint_world_rock_vc(l2, wet_height=0.45)
        rc.export_glb(l2, f"{stem}_lod2")
        for o in (obj, l0, sol, l1, l2):
            bpy.data.objects.remove(o, do_unlink=True)


def build_w3_caps():
    caps = [
        ("w3_cap_a", 4.5, 0.55, 81,
         ("namaqualand_boulder_05", (2.05, 1.80, 3.60), (0.04, -0.05, 0.6), (0.0, 0.0, -0.55)),
         ("namaqualand_boulder_03", (3.60, 2.95, 1.75), (0.06, -0.04, 1.2), (0.14, -0.10, 2.75))),
        ("w3_cap_b", 6.1, 0.65, 97,
         ("namaqualand_boulder_03", (2.65, 2.35, 5.20), (-0.05, 0.04, -0.4), (0.0, 0.0, -0.65)),
         ("boulder_01", (4.35, 3.40, 2.15), (-0.04, 0.07, 0.9), (-0.14, 0.10, 3.65))),
    ]
    for stem, top_h, sink, seed, neck_spec, cap_spec in caps:
        rc.reset_scene()
        nsid, nxyz, nrot, npos = neck_spec
        nobj = rc.join_objects(rc.load_scan_meshes(nsid), "neck")
        rc.decimate_to(nobj, 1800)
        rc.keep_largest_component(nobj)
        rc.ensure_closed_manifold(nobj)
        rc.normalize_and_scale(nobj, nxyz, rot_euler=nrot, sink=0.0)
        nobj.data.transform(Matrix.Translation(npos))
        # Pinch soft limestone waist tightly under the balanced cap (keep solid neck contact!)
        for v in nobj.data.vertices:
            zn = (v.co.z + sink) / max(0.5, top_h + sink)
            pinch = 1.0 - 0.42 * math.exp(-((zn - 0.56) / 0.15) ** 2)
            strata = math.sin(v.co.z * 5.2 + seed) * 0.05
            f = max(0.46, pinch + strata)
            v.co.x *= f
            v.co.y *= f
        nobj.data.update()

        csid, cxyz, crot, cpos = cap_spec
        cobj = rc.join_objects(rc.load_scan_meshes(csid), "cap")
        rc.decimate_to(cobj, 2200)
        rc.keep_largest_component(cobj)
        rc.ensure_closed_manifold(cobj)
        rc.normalize_and_scale(cobj, cxyz, rot_euler=crot, sink=0.0)
        cobj.data.transform(Matrix.Translation(cpos))
        rc.fracture_slab(cobj, [
            ((0, 0, cpos[2] + cxyz[2] * 0.88), (0.04, -0.04, 1.0), True),
            ((0, 0, cpos[2] + cxyz[2] * 0.18), (-0.02, 0.03, -1.0), True),
        ], undulate=0.04, rng_seed=seed)

        obj = rc.join_objects([nobj, cobj], stem)
        zs = [v.co.z for v in obj.data.vertices]
        cur_h = max(zs) - min(zs)
        obj.data.transform(Matrix.Translation((0.0, 0.0, -min(zs))))
        obj.data.transform(Matrix.Diagonal((1.0, 1.0, (top_h + sink) / max(1e-4, cur_h), 1.0)))
        obj.data.transform(Matrix.Translation((0.0, 0.0, -sink)))
        obj.data.update()
        rc.print_dims(obj, stem)

        l0 = obj.copy(); l0.data = obj.data.copy(); bpy.context.collection.objects.link(l0)
        rc.decimate_to(l0, 3000)
        rc.ensure_closed_manifold(l0)
        rc.paint_world_rock_vc(l0, wet_height=0.65)
        rc.export_glb(l0, stem)
        sol = obj.copy(); sol.data = obj.data.copy(); bpy.context.collection.objects.link(sol)
        rc.solid_voxel_remesh(sol, target_res=20)
        rc.decimate_to(sol, 200)
        rc.ensure_closed_manifold(sol)
        sol.data.materials.clear()
        sol.data.materials.append(rc.make_world_rock_material())
        rc.export_glb(sol, f"{stem}_solid")
        l1 = obj.copy(); l1.data = obj.data.copy(); bpy.context.collection.objects.link(l1)
        rc.solid_voxel_remesh(l1, target_res=32)
        rc.decimate_to(l1, 900)
        rc.ensure_closed_manifold(l1)
        rc.paint_world_rock_vc(l1, wet_height=0.65)
        rc.export_glb(l1, f"{stem}_lod1")
        l2 = l1.copy(); l2.data = l1.data.copy(); bpy.context.collection.objects.link(l2)
        rc.decimate_to(l2, 200)
        rc.keep_largest_component(l2)
        rc.ensure_closed_manifold(l2)
        rc.paint_world_rock_vc(l2, wet_height=0.65)
        rc.export_glb(l2, f"{stem}_lod2")
        for o in (obj, l0, sol, l1, l2):
            bpy.data.objects.remove(o, do_unlink=True)


def main():
    build_w2_columns()
    build_w2_blocks()
    build_w2_scree()
    build_w3_slabs()
    build_w3_caps()
    print("W2_W3_RUBBLE_DONE")


if __name__ == "__main__":
    main()
