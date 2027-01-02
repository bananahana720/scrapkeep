"""Cuts the four generated stokers into the parts stoker_view.gd moves, and paints them.

    python3 build_stokers.py <out folder>      (a python that has bpy, or blender -b -P build_stokers.py -- <out folder>)

In: stokers/stoker_1..4.glb, as they came from the generator, one plain mesh each, arms straight out, face to -y.
Out: w4_stoker_1..4.glb. Stoker_Body stands still, Stoker_Arm hangs under Stoker_ArmPivot, Stoker_ShovelArm under
Stoker_LeftPivot. One material, its plain colours in one small picture (one_draw.py), one draw for each part. The soot, the
shade in the folds and the rubbed edges are in COLOR_0. Number 3 carries the shovel.
They get knocked over, so look at them from below too.
"""
import json
import math
import os
import random
import struct
import sys

import bpy  # first: it brings the others
import bmesh
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import one_draw  # noqa: E402

# Colour (linear), metal, roughness, glow.
PAINTS = {
    "clay": ((0.47, 0.215, 0.12), 0.0, 0.84, 0.0),
    "clay_dark": ((0.26, 0.135, 0.09), 0.0, 0.9, 0.0),
    "bronze": ((0.50, 0.33, 0.13), 0.75, 0.42, 0.0),
    "bronze_dark": ((0.20, 0.14, 0.085), 0.6, 0.55, 0.0),
    "ash": ((0.56, 0.52, 0.45), 0.0, 0.95, 0.0),
    "leather": ((0.075, 0.040, 0.025), 0.0, 0.66, 0.0),
    "wool": ((0.11, 0.15, 0.24), 0.0, 0.97, 0.0),
    "shadow": ((0.018, 0.013, 0.012), 0.0, 0.95, 0.0),
    "blade": ((0.46, 0.50, 0.52), 0.68, 0.42, 0.0),
    "lamp": ((0.93, 1.0, 0.80), 0.0, 0.25, 2.2),
}
NAMES = list(PAINTS)
# Each has a blanket of their own.
WOOL = {1: (0.075, 0.10, 0.17), 2: (0.12, 0.135, 0.07), 3: (0.15, 0.085, 0.105), 4: (0.24, 0.20, 0.125)}

# From the generator's metres to ours: wider than tall, as such a pot is.
WIDE, TALL, ARM = 2.5, 1.94, 2.3
SHOULDER = Vector((0.62, 0.0, 1.30))
CREASE = 24.0
SMOOTH = 60.0
LAMP_AT = Vector((0.35, -0.10, 2.05))

# What each of them wears, by the patches between the creases, the largest first (see patches()). What is not named here is
# found by where it lies (paint_of).
WEARS = {
    1: {"clay": [0, 1, 7], "leather": [2, 6, 10], "bronze": [3, 14, 4, 5], "bronze_dark": [11]},
    2: {"clay": [0, 1, 14], "leather": [2, 9], "bronze": [15, 16, 6, 7, 13], "bronze_dark": [23], "clay_dark": [3, 4, 5, 8, 10, 11, 12]},
    3: {"clay": [0, 1, 12], "leather": [4, 9, 19, 22], "bronze": [7, 20, 5, 6, 16, 23], "bronze_dark": [18], "clay_dark": [3, 8, 17]},
    4: {"clay": [0, 1, 8], "leather": [2, 6, 13], "bronze": [5, 3, 4, 16], "bronze_dark": [12], "clay_dark": [7, 14, 15]},
}


def load(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    source = next(o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("Icosphere"))
    bm = bmesh.new()
    bm.from_mesh(source.data)
    bm.transform(source.matrix_world)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.faces.ensure_lookup_table()
    return bm


def spread(bm, goes_on):
    """Groups of faces that hang together over the edges goes_on lets through."""
    seen, groups = set(), []
    for first in bm.faces:
        if first.index in seen:
            continue
        seen.add(first.index)
        todo, group = [first], []
        while todo:
            face = todo.pop()
            group.append(face)
            for edge in face.edges:
                if len(edge.link_faces) == 2 and goes_on(edge):
                    for other in edge.link_faces:
                        if other.index not in seen:
                            seen.add(other.index)
                            todo.append(other)
        groups.append(group)
    return groups


def patches(bm):
    most, least = math.radians(CREASE), -math.radians(CREASE * 0.6)
    found = spread(bm, lambda edge: least < edge.calc_face_angle_signed(0) < most)
    return sorted(found, key=lambda group: -sum(f.calc_area() for f in group))


def box(faces):
    at = [v.co for f in faces for v in f.verts]
    return Vector([min(p[i] for p in at) for i in range(3)]), Vector([max(p[i] for p in at) for i in range(3)])


def paint_of(lo, hi, whole_lo, whole_hi, whole_size):
    """lo and hi: the patch, whole_: everything it hangs together with."""
    mid = (lo + hi) * 0.5
    if abs(mid.x) > 0.335:
        return "clay"
    if abs(mid.x) > 0.235 and mid.z > 0.58:
        return "ash"
    if whole_lo.y > 0.08 and whole_lo.z > 0.45:
        return "leather" if whole_hi.z < 0.73 and whole_size < 200 else "wool"
    if whole_size < 40:
        return "bronze"
    if mid.z > 0.855:
        return "bronze"
    if 0.69 < mid.z < 0.86:
        if hi.z - lo.z < 0.03 and mid.y < -0.08 and hi.x - lo.x > 0.03 and mid.z > 0.79:
            return "shadow"
        return "clay" if mid.z > 0.785 else "ash"
    if mid.y < -0.13 and 0.1 < mid.z < 0.7:
        return "leather"
    if 0.41 < mid.z < 0.52:
        return "bronze"
    return "clay" if mid.z > 0.07 else "clay_dark"


def paint(bm, number):
    wears = {rank: name for name, ranks in WEARS[number].items() for rank in ranks}
    whole = {}
    for group in spread(bm, lambda edge: True):
        lo, hi = box(group)
        for f in group:
            whole[f.index] = (lo, hi, len(group))
    for rank, group in enumerate(patches(bm)):
        name = wears.get(rank) or paint_of(*box(group), *whole[group[0].index])
        for f in group:
            f.material_index = NAMES.index(name)


def smooth_corner(face, vert):
    near = math.cos(math.radians(SMOOTH))
    out = Vector()
    for other in vert.link_faces:
        if other.normal.dot(face.normal) > near:
            out += other.normal * other.calc_area()
    return out.normalized() if out.length > 0 else face.normal


def rays():
    rng = random.Random(7)
    out = []
    while len(out) < 40:
        p = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))
        if 0.1 < p.length < 1:
            out.append(p.normalized())
    return out


RAYS = rays()


def shade(tree, at, normal):
    """Darker where little sky reaches it, and sooty towards the ground."""
    open_to, all_of = 0.0, 0.0
    for ray in RAYS:
        weight = ray.dot(normal)
        if weight <= 0.05:
            continue
        all_of += weight
        hit = tree.ray_cast(at + normal * 0.006, ray, 0.45)
        open_to += weight if hit[0] is None else weight * min(1.0, hit[3] / 0.45) * 0.7
    sky = open_to / max(all_of, 1e-6)
    return 0.38 + 0.62 * sky


def soot(at):
    low = max(0.0, 1.0 - at.z / 0.55)
    wave = 0.5 + 0.5 * math.sin(at.x * 9.0 + 2.0 * math.sin(at.y * 7.0)) * math.cos(at.y * 8.0 + at.x * 3.0)
    return 1.0 - 0.55 * low * (0.55 + 0.45 * wave)


def corners(bm, move, tree, dirty=True):
    """Position, normal, paint and shade of every corner, in our metres."""
    turn = move.to_3x3().inverted().transposed()
    bm.normal_update()
    edge_wear = {}
    for v in bm.verts:
        bent = [e.calc_face_angle_signed(0) for e in v.link_edges if len(e.link_faces) == 2]
        edge_wear[v.index] = max(bent, default=0.0)
    kept, out = {}, []
    for f in bm.faces:
        for v in f.verts:
            normal = (turn @ smooth_corner(f, v)).normalized()
            at = move @ v.co
            key = (v.index, f.material_index, tuple(round(c, 1) for c in normal))
            if key not in kept:
                light = shade(tree, at, normal)
                if dirty:
                    light *= soot(at)
                if edge_wear[v.index] > math.radians(38) and NAMES[f.material_index] != "shadow":
                    light = min(1.0, light * 1.25)
                kept[key] = (at, normal, f.material_index, light)
            out.append(kept[key])
    return out


def rod(bm, a, b, radius, name, segments=8, radius2=None):
    way = b - a
    turn = Vector((0, 0, 1)).rotation_difference(way.normalized()).to_matrix().to_4x4()
    made = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=True, segments=segments, radius1=radius, radius2=radius if radius2 is None else radius2,
                                 depth=way.length, matrix=Matrix.Translation((a + b) * 0.5) @ turn)
    dye(made["verts"], name)


def ball(bm, at, radius, name):
    dye(bmesh.ops.create_uvsphere(bm, u_segments=14, v_segments=8, radius=radius, matrix=Matrix.Translation(at))["verts"], name)


def slab(bm, size, at, name, lean=0.0):
    place = Matrix.Translation(at) @ Matrix.Rotation(lean, 4, "X") @ Matrix.Diagonal((*size, 1.0))
    dye(bmesh.ops.create_cube(bm, size=1.0, matrix=place)["verts"], name)


def dye(verts, name):
    for f in {f for v in verts for f in v.link_faces}:
        f.material_index = NAMES.index(name)


def lantern(bm):
    """On a staff out of the bedroll. Its light hangs where stoker_view.gd puts the halo."""
    foot, bend, tip = Vector((0.40, -0.52, 1.28)), Vector((0.44, -0.36, 2.26)), Vector((LAMP_AT.x, LAMP_AT.y, 2.36))
    rod(bm, foot, bend, 0.030, "leather", 7, 0.024)
    rod(bm, bend, tip, 0.024, "bronze", 7)
    rod(bm, tip, LAMP_AT + Vector((0, 0, 0.19)), 0.009, "bronze", 5)
    rod(bm, LAMP_AT + Vector((0, 0, 0.11)), LAMP_AT + Vector((0, 0, 0.20)), 0.135, "bronze", 10, 0.03)
    rod(bm, LAMP_AT - Vector((0, 0, 0.12)), LAMP_AT + Vector((0, 0, 0.11)), 0.088, "lamp", 10, 0.105)
    rod(bm, LAMP_AT - Vector((0, 0, 0.16)), LAMP_AT - Vector((0, 0, 0.12)), 0.11, "bronze", 10)
    for i in range(4):
        a = math.tau * (i + 0.5) / 4
        off = Vector((math.cos(a), math.sin(a), 0)) * 0.112
        rod(bm, LAMP_AT + off - Vector((0, 0, 0.13)), LAMP_AT + off + Vector((0, 0, 0.12)), 0.009, "bronze", 4)


def shovel(bm):
    """In the left hand, from the shoulder: the scoop lies just over the ground ahead."""
    grip, neck = Vector((0.02, -0.34, 0.07)), Vector((0.02, 1.20, -1.02))
    rod(bm, grip, neck, 0.036, "leather", 8)
    rod(bm, grip + Vector((-0.11, 0, 0)), grip + Vector((0.11, 0, 0)), 0.032, "bronze", 7)
    rod(bm, neck - (neck - grip).normalized() * 0.22, neck, 0.052, "bronze", 8, 0.062)
    at, lean = Vector((0.02, 1.50, -1.12)), -0.10
    slab(bm, (0.60, 0.68, 0.035), at, "blade", lean)
    for side in (-0.30, 0.30):
        slab(bm, (0.035, 0.66, 0.15), at + Vector((side, 0, 0.055)), "blade", lean)
    slab(bm, (0.60, 0.035, 0.19), at + Vector((0, -0.33, 0.10)), "blade", lean)


def part(bm, keep):
    out = bm.copy()
    out.faces.ensure_lookup_table()
    bmesh.ops.delete(out, geom=[f for f in out.faces if f.index not in keep], context="FACES")
    return out


def closed(bm, name, below=math.inf):
    """No hole where an arm was cut off, nor under somebody who is knocked over."""
    rims = [e for e in bm.edges if e.is_boundary and all(v.co.z < below for v in e.verts)]
    for f in bmesh.ops.holes_fill(bm, edges=rims, sides=0)["faces"]:
        f.material_index = NAMES.index(name)


def add(into, bm, move, tree, dirty=True):
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    bm.verts.index_update()
    into += corners(bm, move, tree, dirty)


def build(number, out):
    bm = load(os.path.join(HERE, "stokers", "stoker_%d.glb" % number))
    paint(bm, number)
    cut = 0.262
    arms = {side: {f.index for f in bm.faces if f.calc_center_median().x * side > cut and f.calc_center_median().z > 0.56} for side in (-1, 1)}
    body = part(bm, {f.index for f in bm.faces} - arms[-1] - arms[1])
    closed(body, "clay_dark", 0.02)
    about = Matrix.Rotation(math.pi, 4, "Z")
    stand = Matrix.Diagonal((WIDE, WIDE, TALL, 1.0)) @ about
    more = bmesh.new()
    lantern(more)
    tree_bm = body.copy()
    tree_bm.transform(stand)
    tree = BVHTree.FromBMesh(tree_bm)
    meshes = {"Stoker_Body": []}
    add(meshes["Stoker_Body"], body, stand, tree)
    add(meshes["Stoker_Body"], more, Matrix.Identity(4), tree, False)
    # As seen from behind, its right arm is on -x. In the file it lies on +x.
    for name, side in (("Stoker_Arm", 1), ("Stoker_ShovelArm", -1)):
        arm = part(bm, arms[side])
        closed(arm, "ash")
        lo, hi = box(arm.faces)
        root = Vector((cut * side, (lo.y + hi.y) * 0.5, (lo.z + hi.z) * 0.5))
        # From straight out to straight ahead, and a little down. The hand with the shovel is down on its shaft.
        carries = number == 3 and side == -1
        ahead = Matrix.Rotation(math.radians(-47 if carries else -14), 4, "X") @ Matrix.Rotation(-math.pi / 2 * side, 4, "Z") @ about
        move = Matrix.Translation((0, 0.06, -0.02)) @ ahead @ Matrix.Scale(ARM, 4) @ Matrix.Translation(-root)
        joint = bmesh.new()
        ball(joint, Vector((0, 0, 0)), 0.175, "bronze")
        if carries:
            shovel(joint)
        seen = arm.copy()
        seen.transform(move)
        tree = BVHTree.FromBMesh(seen)
        meshes[name] = []
        add(meshes[name], arm, move, tree, False)
        add(meshes[name], joint, Matrix.Identity(4), tree, False)
    write(os.path.join(out, "w4_stoker_%d.glb" % number), meshes, number)


def write(path, meshes, number):
    chunks, views, accessors, made = [], [], [], []

    def put(data, target=None):
        views.append({"buffer": 0, "byteOffset": sum(map(len, chunks)), "byteLength": len(data)} | ({"target": target} if target else {}))
        chunks.append(data + b"\0" * (-len(data) % 4))
        return len(views) - 1

    def add_rows(rows, kind, form, code, target, **how):
        flat = [x for row in rows for x in row] if kind != "SCALAR" else rows
        row = {"bufferView": put(struct.pack("<%d%s" % (len(flat), form), *flat), target), "componentType": code, "count": len(rows), "type": kind} | how
        accessors.append(row)
        return len(accessors) - 1

    def godot(v):
        return (v.x, v.z, -v.y)

    for name, rows in meshes.items():
        index, order, spots = {}, [], []
        for row in rows:
            if id(row) not in index:
                index[id(row)] = len(spots)
                spots.append(row)
            order.append(index[id(row)])
        at = [godot(s[0]) for s in spots]
        made.append({"name": name, "primitives": [{"material": 0, "indices": add_rows(order, "SCALAR", "H", 5123, 34963), "attributes": {
            "POSITION": add_rows(at, "VEC3", "f", 5126, 34962, min=[min(c) for c in zip(*at)], max=[max(c) for c in zip(*at)]),
            "NORMAL": add_rows([godot(s[1]) for s in spots], "VEC3", "f", 5126, 34962),
            "TEXCOORD_0": add_rows([((s[2] + 0.5) / len(NAMES), 0.5) for s in spots], "VEC2", "f", 5126, 34962),
            "COLOR_0": add_rows([(*[one_draw.byte(s[3])] * 3, 255) for s in spots], "VEC4", "B", 5121, 34962, normalized=True)}}]})
        print(number, name, len(order) // 3, "triangles", len(spots), "corners")
    paints = PAINTS | {"wool": (WOOL[number], *PAINTS["wool"][1:])}
    brightest = max(p[3] for p in paints.values())
    pictures = {"colour": [[one_draw.srgb(c) for c in p[0]] for p in paints.values()],
                "metal": [[0, one_draw.byte(p[2]), one_draw.byte(p[1])] for p in paints.values()],
                "glow": [[one_draw.srgb(c * p[3] / brightest) for c in p[0]] for p in paints.values()]}
    images = [{"name": name, "mimeType": "image/png", "bufferView": put(one_draw.png(columns))} for name, columns in pictures.items()]
    right, left = [-SHOULDER.x, SHOULDER.z, 0], [SHOULDER.x, SHOULDER.z, 0]
    nodes = [{"name": "Stoker_Body", "mesh": 0}, {"name": "Stoker_Arm", "mesh": 1}, {"name": "Stoker_ArmPivot", "translation": right, "children": [1]},
             {"name": "Stoker_ShovelArm", "mesh": 2}, {"name": "Stoker_LeftPivot", "translation": left, "children": [3]},
             {"name": "Stoker", "children": [0, 2, 4]}]
    blob = b"".join(chunks)
    doc = {"asset": {"version": "2.0", "generator": "build_stokers.py"}, "scene": 0, "scenes": [{"nodes": [5]}], "nodes": nodes, "meshes": made,
           "materials": [{"name": "colours", "pbrMetallicRoughness": {"baseColorTexture": {"index": 0}, "metallicRoughnessTexture": {"index": 1}},
                          "emissiveTexture": {"index": 2}, "emissiveFactor": [1, 1, 1],
                          "extensions": {"KHR_materials_emissive_strength": {"emissiveStrength": brightest}}}],
           "accessors": accessors, "bufferViews": views, "images": images, "samplers": [{"magFilter": 9728, "minFilter": 9728, "wrapS": 33071, "wrapT": 33071}],
           "textures": [{"sampler": 0, "source": i} for i in range(3)], "buffers": [{"byteLength": len(blob)}],
           "extensionsUsed": ["KHR_materials_emissive_strength"]}
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)) + struct.pack("<I4s", len(text), b"JSON") + text
                + struct.pack("<I4s", len(blob), b"BIN\0") + blob)


if __name__ == "__main__":
    folder = sys.argv[-1]
    os.makedirs(folder, exist_ok=True)
    for who in (1, 2, 3, 4):
        build(who, folder)
