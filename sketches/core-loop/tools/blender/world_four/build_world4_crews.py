"""World 4 crews (Coal Cart, Groove Sweepers + 6 m Brush) — coloured model builder & verifier.

Builds clean vertex/material-coloured GLBs with named moving parts and renders multi-angle
preview sheets beside a 2 m bright-orange reference ball. The stokers themselves: build_stokers.py.
"""
import math
import os
import random
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import one_draw

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "/tmp/w4_crews"
MODE = sys.argv[sys.argv.index("--") + 2] if "--" in sys.argv and len(sys.argv) > sys.argv.index("--") + 2 else "views"
os.makedirs(OUT, exist_ok=True)


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, rgba, metallic=0.0, roughness=0.75, emission=None, emission_strength=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.diffuse_color = rgba
    m.metallic = metallic
    m.roughness = roughness
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    if emission is not None and emission_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = emission
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return m


def palette():
    return {
        "clay": make_mat("clay_body", (0.58, 0.34, 0.23, 1.0), metallic=0.0, roughness=0.84),
        "clay_dark": make_mat("clay_dark", (0.36, 0.20, 0.13, 1.0), metallic=0.0, roughness=0.88),
        "bronze": make_mat("bronze_joint", (0.62, 0.42, 0.17, 1.0), metallic=0.78, roughness=0.38),
        "bronze_dark": make_mat("bronze_cart", (0.34, 0.24, 0.14, 1.0), metallic=0.62, roughness=0.52),
        "ash": make_mat("ash_sleeve", (0.68, 0.65, 0.60, 1.0), metallic=0.0, roughness=0.94),
        "coal": make_mat("coal_dark", (0.065, 0.055, 0.050, 1.0), metallic=0.0, roughness=0.94),
        "ember": make_mat("coal_brown", (0.15, 0.095, 0.060, 1.0), metallic=0.0, roughness=0.92),
        "lamp": make_mat("lamp_pale", (0.93, 1.0, 0.80, 1.0), metallic=0.0, roughness=0.25,
                         emission=(0.93, 1.0, 0.80, 1.0), emission_strength=2.2),
        "tail": make_mat("tail_amber", (0.80, 0.56, 0.24, 1.0), metallic=0.0, roughness=0.3,
                         emission=(0.82, 0.58, 0.24, 1.0), emission_strength=1.4),
        "blade": make_mat("shovel_blade", (0.60, 0.65, 0.67, 1.0), metallic=0.68, roughness=0.40),
        "bristle": make_mat("bristle_light", (0.64, 0.52, 0.30, 1.0), metallic=0.0, roughness=0.95),
        "bristle_dark": make_mat("bristle_dark", (0.42, 0.32, 0.19, 1.0), metallic=0.0, roughness=0.97),
        "ball": make_mat("ref_ball_orange", (1.0, 0.34, 0.03, 1.0), metallic=0.1, roughness=0.35),
        "floor": make_mat("ref_floor", (0.16, 0.16, 0.17, 1.0), metallic=0.0, roughness=0.92),
    }


def make_empty(name, loc=(0, 0, 0), parent=None):
    obj = bpy.data.objects.new(name, None)
    obj.location = loc
    bpy.context.scene.collection.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def _assign_mat(faces, mat_idx):
    for f in faces:
        if f.is_valid:
            f.material_index = mat_idx


def link_mesh(name, bm, mats, parent=None, smooth=True):
    mesh = bpy.data.meshes.new(name)
    bm.normal_update()
    bm.to_mesh(mesh)
    bm.free()
    for m in mats:
        mesh.materials.append(m)
    if smooth:
        for p in mesh.polygons:
            p.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def add_lathe(bm, profile, segs=22, matrix=None, mat_idx=0):
    """Transforms ONLY the newly created vertices (bugfix from clay_sheet.py)."""
    created_verts = []
    created_faces = []
    rings = []
    for r, z in profile:
        if r <= 1e-4:
            v = bm.verts.new((0.0, 0.0, z))
            created_verts.append(v)
            rings.append([v])
        else:
            ring = []
            for i in range(segs):
                a = math.tau * i / segs
                v = bm.verts.new((r * math.cos(a), r * math.sin(a), z))
                created_verts.append(v)
                ring.append(v)
            rings.append(ring)
    for k in range(len(rings) - 1):
        a, b = rings[k], rings[k + 1]
        if len(a) == 1 and len(b) == 1:
            continue
        elif len(a) == 1:
            for i in range(segs):
                created_faces.append(bm.faces.new((a[0], b[(i + 1) % segs], b[i])))
        elif len(b) == 1:
            for i in range(segs):
                created_faces.append(bm.faces.new((a[i], a[(i + 1) % segs], b[0])))
        else:
            for i in range(segs):
                ni = (i + 1) % segs
                created_faces.append(bm.faces.new((a[i], a[ni], b[ni], b[i])))
    if len(rings[0]) > 1:
        created_faces.append(bm.faces.new(list(reversed(rings[0]))))
    if len(rings[-1]) > 1:
        created_faces.append(bm.faces.new(rings[-1]))
    if matrix is not None:
        bmesh.ops.transform(bm, matrix=matrix, verts=created_verts)
    _assign_mat(created_faces, mat_idx)


def add_box(bm, size, center=(0, 0, 0), rot=(0, 0, 0), bevel=0.0, mat_idx=0):
    m = (Matrix.Translation(center)
         @ Matrix.Rotation(rot[2], 4, "Z")
         @ Matrix.Rotation(rot[1], 4, "Y")
         @ Matrix.Rotation(rot[0], 4, "X")
         @ Matrix.Diagonal((size[0], size[1], size[2], 1.0)))
    res = bmesh.ops.create_cube(bm, size=1.0, matrix=m)
    verts = res["verts"]
    faces = list({f for v in verts for f in v.link_faces})
    if bevel > 0.0:
        edges = list({e for v in verts for e in v.link_edges})
        bev = bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=2, affect="EDGES", clamp_overlap=True)
        faces = list(set(faces) | {g for g in bev.get("faces", [])})
    _assign_mat(faces, mat_idx)


def add_cyl(bm, r1, r2, depth, segs=14, center=(0, 0, 0), rot=(0, 0, 0), mat_idx=0):
    m = (Matrix.Translation(center)
         @ Matrix.Rotation(rot[2], 4, "Z")
         @ Matrix.Rotation(rot[1], 4, "Y")
         @ Matrix.Rotation(rot[0], 4, "X"))
    res = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=depth, matrix=m)
    faces = list({f for v in res["verts"] for f in v.link_faces})
    _assign_mat(faces, mat_idx)


def add_rod_between(bm, p0, p1, radius=0.032, segs=10, mat_idx=0):
    v0, v1 = Vector(p0), Vector(p1)
    diff = v1 - v0
    length = diff.length
    if length < 1e-4:
        return
    mid = (v0 + v1) * 0.5
    q = Vector((0, 0, 1)).rotation_difference(diff.normalized())
    m = Matrix.Translation(mid) @ q.to_matrix().to_4x4()
    res = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=radius, radius2=radius, depth=length, matrix=m)
    faces = list({f for v in res["verts"] for f in v.link_faces})
    _assign_mat(faces, mat_idx)


def add_torus(bm, major_r, minor_r, segs=22, ring_segs=8, center=(0, 0, 0), rot=(0, 0, 0), mat_idx=0):
    rmat = (Matrix.Translation(center)
            @ Matrix.Rotation(rot[2], 4, "Z")
            @ Matrix.Rotation(rot[1], 4, "Y")
            @ Matrix.Rotation(rot[0], 4, "X"))
    rings = []
    for i in range(segs):
        a = math.tau * i / segs
        ca, sa = math.cos(a), math.sin(a)
        ring = []
        for j in range(ring_segs):
            b = math.tau * j / ring_segs
            r = major_r + minor_r * math.cos(b)
            z = minor_r * math.sin(b)
            ring.append(bm.verts.new(rmat @ Vector((r * ca, r * sa, z))))
        rings.append(ring)
    faces = []
    for i in range(segs):
        ni = (i + 1) % segs
        for j in range(ring_segs):
            nj = (j + 1) % ring_segs
            faces.append(bm.faces.new((rings[i][j], rings[ni][j], rings[ni][nj], rings[i][nj])))
    _assign_mat(faces, mat_idx)


def add_coal_lump(bm, center, radii, rng, mat_idx=0):
    """Irregular faceted rock/coal lump (no discs, no stepped plates)."""
    res = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
    verts = res["verts"]
    faces = list({f for v in verts for f in v.link_faces})
    # Pick deterministic angular bumps so lumps feel fractured and organic
    px, py, pz = rng.uniform(0, 6.28), rng.uniform(0, 6.28), rng.uniform(0, 6.28)
    for v in verts:
        n = v.co.normalized()
        bump = 1.0 + 0.19 * math.sin(n.x * 3.7 + px) * math.cos(n.y * 4.1 + py) + 0.12 * math.sin(n.z * 5.3 + pz)
        v.co = Vector((n.x * radii[0] * bump, n.y * radii[1] * bump, n.z * radii[2] * bump)) + Vector(center)
    _assign_mat(faces, mat_idx)


# Blender forward = +Y (Godot forward = -Z), Blender up = +Z (Godot up = +Y).
# Materials list index mapping:
# 0:clay, 1:clay_dark, 2:bronze, 3:bronze_dark, 4:ash, 5:coal, 6:ember, 7:lamp, 8:tail, 9:blade, 10:bristle, 11:bristle_dark


def build_coal_cart(mats_dict, loc=(0, 0, 0), name_prefix="CoalCart"):
    mat_list = [mats_dict[k] for k in ("clay", "clay_dark", "bronze", "bronze_dark", "ash", "coal", "ember")]
    root = make_empty(name_prefix, loc)

    bm = bmesh.new()
    # Riveted bronze-and-clay hopper bin (2.0 m wide, 3.0 m long, ~2.0 m tall with mounded coal heap)
    add_box(bm, (1.56, 2.52, 0.44), center=(0, 0, 0.66), bevel=0.05, mat_idx=3)
    add_box(bm, (1.88, 2.86, 0.80), center=(0, 0, 1.24), bevel=0.07, mat_idx=1)
    # Bronze reinforcing belts + flared rim lip
    add_box(bm, (2.02, 3.00, 0.13), center=(0, 0, 1.65), bevel=0.04, mat_idx=2)
    for bz in (0.98, 1.38):
        add_box(bm, (1.96, 2.94, 0.075), center=(0, 0, bz), bevel=0.02, mat_idx=2)
    # Axles spanning between wheels
    for ay in (-0.96, 0.96):
        add_cyl(bm, 0.075, 0.075, 2.04, segs=10, center=(0, ay, 0.45), rot=(0, math.pi / 2, 0), mat_idx=3)
    # Rear twin-stoker push bar (-Y) with ash-wrapped grips
    for px in (-0.60, 0.60):
        add_rod_between(bm, (px, -1.42, 1.16), (px, -1.82, 1.16), radius=0.044, segs=8, mat_idx=2)
    add_cyl(bm, 0.052, 0.052, 1.68, segs=10, center=(0, -1.82, 1.16), rot=(0, math.pi / 2, 0), mat_idx=4)
    # Front rounded bumper rail (+Y)
    for sx in (-0.75, 0.75):
        add_rod_between(bm, (sx, 1.40, 0.88), (sx, 1.56, 0.88), radius=0.044, segs=8, mat_idx=2)
    add_cyl(bm, 0.06, 0.06, 1.66, segs=10, center=(0, 1.56, 0.88), rot=(0, math.pi / 2, 0), mat_idx=2)

    # One irregular heap of coal lumps (NO stepped plates, NO discs!), with dark soot outer lumps and dimmer inner embers
    rng = random.Random(42)
    # Solid irregular core mound filling the bin mouth so no empty floor shows between lumps
    add_coal_lump(bm, (0.0, 0.0, 1.62), (0.86, 1.32, 0.36), rng, mat_idx=5)
    lump_specs = [
        ((-0.44, -0.82, 1.72), (0.34, 0.30, 0.22), 5),
        ((0.28, -0.88, 1.74), (0.36, 0.28, 0.20), 5),
        ((-0.08, -0.52, 1.82), (0.38, 0.34, 0.24), 6),
        ((0.46, -0.44, 1.76), (0.32, 0.30, 0.22), 5),
        ((-0.48, -0.22, 1.79), (0.33, 0.35, 0.24), 5),
        ((0.06, -0.04, 1.90), (0.40, 0.36, 0.26), 6),
        ((0.48, 0.14, 1.78), (0.30, 0.34, 0.23), 5),
        ((-0.38, 0.34, 1.84), (0.36, 0.32, 0.25), 6),
        ((0.18, 0.48, 1.81), (0.35, 0.33, 0.24), 5),
        ((-0.46, 0.84, 1.72), (0.31, 0.30, 0.21), 5),
        ((0.36, 0.88, 1.73), (0.34, 0.30, 0.20), 5),
        ((-0.06, 0.94, 1.76), (0.36, 0.28, 0.22), 5),
        ((-0.18, 0.12, 1.95), (0.28, 0.26, 0.20), 5),
        ((0.24, -0.26, 1.88), (0.26, 0.25, 0.19), 5),
    ]
    for pos, rad, mi in lump_specs:
        add_coal_lump(bm, pos, rad, rng, mat_idx=mi)
    link_mesh(f"{name_prefix}_Bin", bm, mat_list, root)

    # 4 flanged cast-bronze mine-cart wheels grounded at z = 0
    for sx, lx in ((-1, "L"), (1, "R")):
        for sy, ly in ((-1, "B"), (1, "F")):
            bmw = bmesh.new()
            add_cyl(bmw, 0.45, 0.45, 0.22, segs=18, rot=(0, math.pi / 2, 0), mat_idx=3)
            add_torus(bmw, 0.41, 0.055, segs=18, ring_segs=7, rot=(0, math.pi / 2, 0), mat_idx=2)
            add_cyl(bmw, 0.16, 0.16, 0.30, segs=12, rot=(0, math.pi / 2, 0), mat_idx=2)
            for sp in range(4):
                add_box(bmw, (0.10, 0.78, 0.10), rot=(sp * math.pi / 4.0, 0, 0), bevel=0.015, mat_idx=2)
            link_mesh(f"{name_prefix}_Wheel{ly}{lx}", bmw, mat_list, make_empty(f"{name_prefix}_W{ly}{lx}", (sx * 1.0, sy * 0.96, 0.45), root))
    return root


def build_sweeper(mats_dict, loc=(0, 0, 0), name_prefix="Sweeper"):
    mat_list = [mats_dict[k] for k in ("clay", "clay_dark", "bronze", "bronze_dark", "ash", "lamp", "tail", "bristle", "bristle_dark")]
    root = make_empty(name_prefix, loc)

    # 1. Skirt: flared bristle bell (1.9 m wide, 0.75 m tall)
    bm_s = bmesh.new()
    add_lathe(bm_s, [
        (0.0, 0.0), (0.94, 0.0), (0.91, 0.15), (0.84, 0.38),
        (0.73, 0.58), (0.61, 0.75), (0.57, 0.80), (0.0, 0.80)
    ], segs=24, mat_idx=8)
    for k in range(18):
        a = math.tau * k / 18.0
        mi = 7 if k % 2 == 0 else 8
        add_cyl(bm_s, 0.11, 0.072, 0.58, segs=8,
                center=(0.80 * math.cos(a), 0.80 * math.sin(a), 0.28),
                rot=(0.30 * math.sin(a), -0.30 * math.cos(a), 0), mat_idx=mi)
    add_torus(bm_s, 0.62, 0.055, segs=22, ring_segs=8, center=(0, 0, 0.75), mat_idx=2)
    # Rear tail lamp housing at (0, -0.78, 0.42)
    add_box(bm_s, (0.44, 0.14, 0.18), center=(0, -0.78, 0.42), bevel=0.04, mat_idx=2)
    add_box(bm_s, (0.34, 0.06, 0.11), center=(0, -0.84, 0.42), bevel=0.015, mat_idx=6)
    link_mesh(f"{name_prefix}_Skirt", bm_s, mat_list, root)

    # 2. Torso
    bm_t = bmesh.new()
    add_lathe(bm_t, [
        (0.0, 0.76), (0.57, 0.76), (0.58, 0.94), (0.54, 1.18),
        (0.46, 1.38), (0.35, 1.48), (0.0, 1.48)
    ], segs=20, mat_idx=0)
    add_torus(bm_t, 0.48, 0.085, segs=20, ring_segs=8, center=(0, 0, 1.36), mat_idx=4)
    add_cyl(bm_t, 0.14, 0.14, 0.08, segs=12, center=(0, 0.50, 1.12), rot=(math.pi / 2, 0, 0), mat_idx=2)
    for sx in (-1, 1):
        add_cyl(bm_t, 0.11, 0.11, 0.16, segs=10, center=(sx * 0.54, 0.06, 1.24), rot=(0, math.pi / 2, 0), mat_idx=2)
        add_rod_between(bm_t, (sx * 0.54, 0.06, 1.24), (sx * 0.52, 0.54, 1.02), radius=0.115, segs=10, mat_idx=4)
        add_box(bm_t, (0.18, 0.22, 0.16), center=(sx * 0.52, 0.58, 1.00), bevel=0.05, mat_idx=0)
    link_mesh(f"{name_prefix}_Torso", bm_t, mat_list, root)

    # 3. Head — brow lamp nudged 4 cm forward (0.34 -> 0.38 in Blender Y) per Lead!
    # Origin at (0, 0, 1.72) so Godot sweeper_view.gd head.position.y = 1.72 matches with zero change.
    bm_h = bmesh.new()
    add_lathe(bm_h, [
        (0.0, 1.46 - 1.72), (0.30, 1.46 - 1.72), (0.36, 1.58 - 1.72), (0.37, 1.72 - 1.72),
        (0.32, 1.86 - 1.72), (0.20, 1.96 - 1.72), (0.0, 2.00 - 1.72)
    ], segs=20, mat_idx=0)
    add_torus(bm_h, 0.38, 0.05, segs=22, ring_segs=8, center=(0, 0, 1.66 - 1.72), mat_idx=2)
    add_box(bm_h, (0.14, 0.14, 0.12), center=(0, 0.34, 1.80 - 1.72), bevel=0.02, mat_idx=2)
    add_lathe(bm_h, [
        (0.0, 1.67 - 1.72), (0.11, 1.69 - 1.72), (0.125, 1.80 - 1.72), (0.11, 1.92 - 1.72), (0.0, 1.94 - 1.72)
    ], segs=12, matrix=Matrix.Translation((0, 0.38, 0)), mat_idx=5)
    add_lathe(bm_h, [
        (0.0, 1.93 - 1.72), (0.14, 1.93 - 1.72), (0.11, 1.98 - 1.72), (0.0, 2.00 - 1.72)
    ], segs=12, matrix=Matrix.Translation((0, 0.38, 0)), mat_idx=2)
    link_mesh(f"{name_prefix}_Head", bm_h, mat_list, make_empty(f"{name_prefix}_HeadPivot", (0, 0, 1.72), root))
    return root


def build_brush(mats_dict, loc=(0, 0, 0), name_prefix="Brush"):
    mat_list = [mats_dict[k] for k in ("bronze", "bronze_dark", "ash", "bristle", "bristle_dark")]
    root = make_empty(name_prefix, loc)

    # Frame & yoke (no floating parts; rear caster wheels touch floor)
    bm_f = bmesh.new()
    add_cyl(bm_f, 0.08, 0.08, 5.20, segs=10, center=(0, -3.30, 1.00), rot=(0, math.pi / 2, 0), mat_idx=0)
    for sx in (-2.0, 0.0, 2.0):
        add_cyl(bm_f, 0.11, 0.11, 0.48, segs=10, center=(sx, -3.30, 1.00), rot=(0, math.pi / 2, 0), mat_idx=2)
    for sx in (-1.3, 1.3):
        add_rod_between(bm_f, (sx, -3.30, 1.00), (0.0, -0.35, 1.02), radius=0.08, segs=8, mat_idx=0)
    add_rod_between(bm_f, (0.0, -3.30, 1.00), (0.0, 0.0, 1.02), radius=0.10, segs=8, mat_idx=1)
    add_lathe(bm_f, [(0.0, 0.86), (0.64, 0.86), (0.54, 1.04), (0.30, 1.22), (0.0, 1.26)], segs=16, mat_idx=0)
    for sx in (-1.85, 1.85):
        add_cyl(bm_f, 0.06, 0.06, 0.76, segs=8, center=(sx, -3.30, 0.62), mat_idx=1)
        add_cyl(bm_f, 0.24, 0.24, 0.16, segs=14, center=(sx, -3.30, 0.24), rot=(0, math.pi / 2, 0), mat_idx=1)
    link_mesh(f"{name_prefix}_Frame", bm_f, mat_list, root)

    # Rotating 6 m round brush — clearly rougher ring of uneven bristle tufts touching the ground!
    bm_d = bmesh.new()
    # Smooth central bronze hub (smaller so bristle ring dominates visually!)
    add_lathe(bm_d, [
        (0.0, 0.34), (1.72, 0.34), (1.78, 0.56), (1.54, 0.76), (0.68, 0.88), (0.0, 0.88)
    ], segs=22, mat_idx=1)
    add_torus(bm_d, 1.72, 0.07, segs=24, ring_segs=8, center=(0, 0, 0.56), mat_idx=0)
    # 36 tighter uneven bristle tufts fanning down to z = 0 (reads unmistakably as a rough brush, not logs)
    rng = random.Random(7)
    for k in range(36):
        a = math.tau * k / 36.0 + rng.uniform(-0.03, 0.03)
        outer_r = 2.86 + rng.uniform(-0.14, 0.14)
        mi = 3 if k % 2 == 0 else 4
        dx, dy = math.cos(a), math.sin(a)
        p0 = Vector((1.62 * dx, 1.62 * dy, 0.48 + rng.uniform(-0.03, 0.03)))
        p1 = Vector((outer_r * dx, outer_r * dy, 0.04 + rng.uniform(-0.02, 0.03)))
        diff = p1 - p0
        mid = (p0 + p1) * 0.5
        q = Vector((0, 0, 1)).rotation_difference(diff.normalized())
        res = bmesh.ops.create_cone(
            bm_d, cap_ends=True, cap_tris=False, segments=6,
            radius1=0.12 + rng.uniform(-0.02, 0.02),
            radius2=0.165 + rng.uniform(-0.02, 0.025),
            depth=diff.length,
            matrix=Matrix.Translation(mid) @ q.to_matrix().to_4x4(),
        )
        _assign_mat(list({f for v in res["verts"] for f in v.link_faces}), mi)
        # Second staggered upper tuft ring tucked between outer tufts
        a2 = a + math.tau / 72.0
        dx2, dy2 = math.cos(a2), math.sin(a2)
        p0b = Vector((1.72 * dx2, 1.72 * dy2, 0.56 + rng.uniform(-0.03, 0.02)))
        p1b = Vector(((outer_r - 0.18 + rng.uniform(-0.10, 0.10)) * dx2, (outer_r - 0.18 + rng.uniform(-0.10, 0.10)) * dy2, 0.12 + rng.uniform(-0.03, 0.04)))
        diff2 = p1b - p0b
        mid2 = (p0b + p1b) * 0.5
        q2 = Vector((0, 0, 1)).rotation_difference(diff2.normalized())
        res2 = bmesh.ops.create_cone(
            bm_d, cap_ends=True, cap_tris=False, segments=6,
            radius1=0.095 + rng.uniform(-0.015, 0.015),
            radius2=0.135 + rng.uniform(-0.015, 0.02),
            depth=diff2.length,
            matrix=Matrix.Translation(mid2) @ q2.to_matrix().to_4x4(),
        )
        _assign_mat(list({f for v in res2["verts"] for f in v.link_faces}), 4 if mi == 3 else 3)
    # Subtle dark bristle backing core so no sky shows through between tufts
    add_lathe(bm_d, [
        (0.0, 0.0), (2.52, 0.0), (2.55, 0.16), (2.30, 0.38), (1.68, 0.48), (0.0, 0.48)
    ], segs=22, mat_idx=4)
    link_mesh(f"{name_prefix}_Disc", bm_d, mat_list, root)
    return root


def add_ref_ball(mats_dict, loc):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=16, radius=1.0, matrix=Matrix.Translation(loc))
    link_mesh("Ball2m", bm, [mats_dict["ball"]])


def add_floor(mats_dict):
    bm = bmesh.new()
    add_box(bm, (60, 60, 0.04), center=(0, 0, -0.02), mat_idx=0)
    link_mesh("Floor", bm, [mats_dict["floor"]], smooth=False)


def setup_eevee_render(res_x, res_y, cam_loc, cam_target, ortho_scale):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.show_shadows = True
    sc.display.shading.show_cavity = True
    sc.display.shading.cavity_type = "BOTH"
    sc.display.shading.color_type = "MATERIAL"
    sc.display.shading.show_backface_culling = True
    sc.display.render_aa = "16"
    sc.view_settings.view_transform = "Standard"
    sc.world = bpy.data.worlds.new("NightWorkshop")
    sc.world.color = (0.11, 0.12, 0.16)
    sc.render.film_transparent = False
    sc.render.resolution_x = res_x
    sc.render.resolution_y = res_y
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = ortho_scale
    cam.location = Vector(cam_loc)
    d = (Vector(cam_target) - cam.location).normalized()
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


def render_view(fname, builder, res_x, res_y, cam_loc, cam_target, ortho_scale):
    clear_scene()
    mats = palette()
    builder(mats)
    add_floor(mats)
    setup_eevee_render(res_x, res_y, cam_loc, cam_target, ortho_scale)
    path = os.path.join(OUT, fname)
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def render_views():
    def sw_brush_34(m):
        build_brush(m, (0.0, 1.6, 0.0), name_prefix="Brush")
        for i, sx in enumerate((-2.0, 0.0, 2.0)):
            build_sweeper(m, (sx, -2.26, 0.0), name_prefix=f"Sw{i}")
        add_ref_ball(m, (4.8, 1.2, 1.0))

    def sw_side(m):
        build_sweeper(m, (0.0, -1.2, 0.0), name_prefix="Sw")
        add_ref_ball(m, (0.0, 1.6, 1.0))

    render_view("sw_side.png", sw_side, 720, 540, (14.0, 0.2, 1.4), (0.0, 0.2, 1.1), 5.9)
    render_view("sw_brush_34.png", sw_brush_34, 1440, 620, (6.0, 18.0, 7.6), (1.0, 0.2, 0.8), 13.0)


def check_tris():
    for label, fn in [
        ("CoalCart", build_coal_cart),
        ("Sweeper", build_sweeper),
        ("Brush6m", build_brush),
    ]:
        clear_scene()
        fn(palette())
        tris = sum(sum(max(1, len(p.vertices) - 2) for p in o.data.polygons) for o in bpy.data.objects if o.type == "MESH")
        print(f"TRIS {label}: {tris}", flush=True)


def _export_glb(filepath, *joins):
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
    )
    one_draw.fold(filepath, joins)
    print("EXPORTED", filepath, os.path.getsize(filepath), flush=True)


def export_all():
    glb_dir = os.path.join(OUT, "glb")
    os.makedirs(glb_dir, exist_ok=True)
    # 1. Coal cart
    clear_scene()
    build_coal_cart(palette(), (0, 0, 0), name_prefix="CoalCart")
    _export_glb(os.path.join(glb_dir, "w4_coal_cart.glb"), ("CoalCart_WheelBR", "CoalCart_WheelBL"), ("CoalCart_WheelFR", "CoalCart_WheelFL"))
    # 2. Groove sweeper
    clear_scene()
    build_sweeper(palette(), (0, 0, 0), name_prefix="Sweeper")
    _export_glb(os.path.join(glb_dir, "w4_sweeper.glb"))
    # 3. 6 m round brush
    clear_scene()
    build_brush(palette(), (0, 0, 0), name_prefix="Brush")
    _export_glb(os.path.join(glb_dir, "w4_brush.glb"))


if MODE == "views":
    render_views()
    check_tris()
elif MODE == "export":
    export_all()
