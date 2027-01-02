"""Puts a skeleton into the four generated stokers, gives them legs, boots and upper arms, and paints them.

    python3 build_stokers.py <out folder>      (a python that has bpy, or blender -b -P build_stokers.py -- <out folder>)

In: stokers/stoker_1..4.glb, as they came from the generator, one plain mesh each, arms straight out, face to -y.
Out: w4_stoker_1..4.glb. Stoker_Body is one skin with the bones crew_body.gd sets (no bone hangs under another), Stoker_Load what
they throw. One material, its plain colours in one small picture (one_draw.py). The soot, the shade in the folds and the rubbed
edges are in COLOR_0. Number 3 carries the shovel, on a bone of its own. The waist, the neck and the wrists bend softly, all else
hangs on one bone. They get knocked over, so look at them from below too.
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
import build_world4_crews as crews  # noqa: E402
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
    "coal": ((1.0, 0.107, 0.007), 0.0, 0.8, 2.2),
}
NAMES = list(PAINTS)
# Each has a blanket of their own.
WOOL = {1: (0.075, 0.10, 0.17), 2: (0.12, 0.135, 0.07), 3: (0.15, 0.085, 0.105), 4: (0.24, 0.20, 0.125)}

# From the generator's metres to ours: wider than tall, as such a pot is. It stands on legs, so high over the ground.
WIDE, TALL, ARM, LIFT = 2.5, 1.68, 2.3, 0.34
# Where the joints are, as stoker_view.gd has them in BODY. The body is cut from its arms at CUT, and the wrist is at WRIST, both in
# the generator's metres.
HIP, CHEST, HEAD, SHOULDER = Vector((0.24, 0.0, 0.62)), 0.80, 1.56, Vector((0.62, 0.0, 1.44))
THIGH, SHIN, UPPER, FORE, GRIP = 0.28, 0.27, 0.46, 0.40, 0.15
CUT, WRIST = 0.262, 0.385
# From here to there the waist and the neck bend, and so far to both sides of the wrist.
WAIST, NECK, BENDS = (0.98, 1.30), (1.54, 1.66), 0.04
CREASE = 24.0
SMOOTH = 60.0
LAMP_AT = Vector((0.35, -0.10, 2.13))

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


def soft(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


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


def lantern(staff, light):
    """On a staff out of the bedroll, the light swinging under its tip."""
    foot, bend, tip = Vector((0.40, -0.52, 1.36)), Vector((0.44, -0.36, 2.34)), Vector((LAMP_AT.x, LAMP_AT.y, LAMP_AT.z + 0.31))
    rod(staff, foot, bend, 0.030, "leather", 7, 0.024)
    rod(staff, bend, tip, 0.024, "bronze", 7)
    rod(light, tip, LAMP_AT + Vector((0, 0, 0.19)), 0.009, "bronze", 5)
    rod(light, LAMP_AT + Vector((0, 0, 0.11)), LAMP_AT + Vector((0, 0, 0.20)), 0.135, "bronze", 10, 0.03)
    rod(light, LAMP_AT - Vector((0, 0, 0.12)), LAMP_AT + Vector((0, 0, 0.11)), 0.088, "lamp", 10, 0.105)
    rod(light, LAMP_AT - Vector((0, 0, 0.16)), LAMP_AT - Vector((0, 0, 0.12)), 0.11, "bronze", 10)
    for i in range(4):
        a = math.tau * (i + 0.5) / 4
        off = Vector((math.cos(a), math.sin(a), 0)) * 0.112
        rod(light, LAMP_AT + off - Vector((0, 0, 0.13)), LAMP_AT + off + Vector((0, 0, 0.12)), 0.009, "bronze", 4)
    return tip


def shovel(bm):
    """Along +y from its grip, the middle of the blade at 1.42 m (BLADE_M)."""
    neck = Vector((0, 1.10, 0))
    rod(bm, Vector((0, 0, 0)), neck, 0.034, "leather", 8)
    rod(bm, Vector((-0.11, 0, 0)), Vector((0.11, 0, 0)), 0.032, "bronze", 7)
    rod(bm, neck - Vector((0, 0.22, 0)), neck + Vector((0, 0.04, 0)), 0.05, "bronze", 8, 0.06)
    slab(bm, (0.50, 0.60, 0.035), Vector((0, 1.42, -0.02)), "blade")
    for side in (-0.25, 0.25):
        slab(bm, (0.035, 0.58, 0.14), Vector((side, 1.42, 0.035)), "blade")
    slab(bm, (0.50, 0.035, 0.18), Vector((0, 1.13, 0.06)), "blade")


def coals(bm):
    rng = random.Random(5)
    for _ in range(4):
        at = Vector((rng.uniform(-0.1, 0.1), rng.uniform(-0.1, 0.1), rng.uniform(-0.05, 0.08)))
        made = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=rng.uniform(0.13, 0.18), matrix=Matrix.Translation(at))["verts"]
        for v in made:
            v.co += Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * 0.025
        dye(made, "coal")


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


def add(into, bm, move, tree, hangs, dirty=True):
    """`hangs`: the bone of all of it, or what says how a corner hangs on two: (at, paint) -> {bone: share}."""
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    bm.verts.index_update()
    known = {}
    for row in corners(bm, move, tree, dirty):
        if id(row) not in known:
            known[id(row)] = (*row, {hangs: 1.0} if isinstance(hangs, str) else hangs(row[0], NAMES[row[2]]))
        into.append(known[id(row)])


def of_body(at, name):
    """Belly, chest or head. What is on the back goes with the chest, however high it is."""
    if name in ("wool", "leather") and at.y < 0.0:
        return {"Chest": 1.0}
    up = soft(*NECK, at.z)
    if up > 0.0:
        return {"Head": up, "Chest": 1.0 - up}
    up = soft(*WAIST, at.z)
    return {"Chest": up, "Hips": 1.0 - up}


def build(number, out):
    bm = load(os.path.join(HERE, "stokers", "stoker_%d.glb" % number))
    paint(bm, number)
    arms = {side: {f.index for f in bm.faces if f.calc_center_median().x * side > CUT and f.calc_center_median().z > 0.56} for side in (-1, 1)}
    body = part(bm, {f.index for f in bm.faces} - arms[-1] - arms[1])
    closed(body, "clay_dark", 0.02)
    closed(body, "ash")
    stand = Matrix.Translation((0, 0, LIFT)) @ Matrix.Diagonal((WIDE, WIDE, TALL, 1.0)) @ Matrix.Rotation(math.pi, 4, "Z")
    tree_bm = body.copy()
    tree_bm.transform(stand)
    tree = BVHTree.FromBMesh(tree_bm)
    rows = []
    bones = {"Hips": Vector((0, 0, HIP.z)), "Chest": Vector((0, 0, CHEST)), "Head": Vector((0, 0, HEAD))}
    add(rows, body, stand, tree, of_body)
    staff, light = bmesh.new(), bmesh.new()
    bones["Lamp"] = lantern(staff, light)
    still = Matrix.Identity(4)
    add(rows, staff, still, tree, "Chest", False)
    add(rows, light, still, tree, "Lamp", False)
    ash, clay, leather, dark = (NAMES.index(name) for name in ("ash", "clay", "leather", "bronze_dark"))
    for side, l in ((-1, "L"), (1, "R")):
        hip = Vector((HIP.x * side, 0, HIP.z))
        knee, foot = hip - Vector((0, 0, THIGH)), Vector((hip.x, 0.13, 0))
        shoulder = Vector((SHOULDER.x * side, 0, SHOULDER.z))
        elbow = shoulder - Vector((0, 0, UPPER))
        bones |= {"Thigh" + l: hip, "Shin" + l: knee, "Foot" + l: foot, "Upper" + l: shoulder, "Fore" + l: elbow, "Hand" + l: elbow - Vector((0, 0, FORE + GRIP))}
        thigh, shin, boot, upper = (bmesh.new() for _ in range(4))
        crews.add_limb(thigh, THIGH, 0.175, 0.135, 0.01, clay)
        crews.add_limb(shin, SHIN, 0.135, 0.12, 0.015, ash, leather)
        crews.add_boot(boot, 0.44, 0.27, 0.25, leather, dark)
        rod(upper, Vector((0, 0, 0)), Vector((0, 0, -UPPER)), 0.135, "clay", 12, 0.125)
        ball(upper, Vector((0, 0, 0)), 0.175, "bronze")
        fold = bmesh.new()
        ball(fold, Vector((0, 0, 0)), 0.135, "clay")
        for made, at, bone in ((thigh, hip, "Thigh"), (shin, knee, "Shin"), (boot, foot, "Foot"), (upper, shoulder, "Upper"), (fold, elbow, "Fore")):
            add(rows, made, Matrix.Translation(at), tree, bone + l, bone not in ("Upper", "Fore"))
        # As it came the arm is straight out to the side, the palm down, and the one on +x is the left one when they face ahead.
        # Here it hangs, the palm back.
        arm = part(bm, arms[-side])
        closed(arm, "ash")
        near = box([f for f in arm.faces if abs(f.calc_center_median().x) < WRIST])
        middle = (near[0] + near[1]) * 0.5
        turn = Matrix(((0, side, 0), (0, 0, 1), (side, 0, 0))).to_4x4()
        move = Matrix.Translation(elbow - Vector((0, 0, FORE))) @ turn @ Matrix.Scale(ARM, 4) @ Matrix.Translation(-Vector((-WRIST * side, middle.y, middle.z)))
        seen = arm.copy()
        seen.transform(move)
        wrist = elbow.z - FORE

        def of_arm(at, _name, l=l, wrist=wrist):
            down = soft(wrist + BENDS, wrist - BENDS, at.z) if at.z > wrist - BENDS else 1.0
            return {"Hand" + l: down, "Fore" + l: 1.0 - down}
        add(rows, arm, move, BVHTree.FromBMesh(seen), of_arm, False)
    if number == 3:
        made = bmesh.new()
        shovel(made)
        bones["Shovel"] = Vector((0, 0, 0))
        add(rows, made, still, tree, "Shovel", False)
    load_rows, made = [], bmesh.new()
    coals(made)
    add(load_rows, made, still, BVHTree.FromBMesh(made), "", False)
    write(os.path.join(out, "w4_stoker_%d.glb" % number), {"Stoker_Body": rows, "Stoker_Load": load_rows}, bones, number)


def write(path, meshes, bones, number):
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
        names = list(bones)
        hangs = [sorted(((share, names.index(bone)) for bone, share in s[4].items() if share > 0.0), reverse=True) for s in spots] if name == "Stoker_Body" else []
        skin = {"JOINTS_0": add_rows([(*[bone for _, bone in h], *[0] * (4 - len(h))) for h in hangs], "VEC4", "B", 5121, 34962),
                "WEIGHTS_0": add_rows([(*[share for share, _ in h], *[0.0] * (4 - len(h))) for h in hangs], "VEC4", "f", 5126, 34962)} if hangs else {}
        made.append({"name": name, "primitives": [{"material": 0, "indices": add_rows(order, "SCALAR", "H", 5123, 34963), "attributes": skin | {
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
    # A hanging hand points down, the back of it ahead. As a bone it points to -z, its back up.
    nodes, back = [], []
    for name, at in bones.items():
        x, y, z = godot(at)
        hand = name.startswith("Hand")
        nodes.append({"name": name, "translation": [x, y, z]} | ({"rotation": [-math.sqrt(0.5), 0, 0, math.sqrt(0.5)]} if hand else {}))
        back.append((1, 0, 0, 0, 0, 0, 1, 0, 0, -1, 0, 0, -x, z, -y, 1) if hand else (1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, -x, -y, -z, 1))
    many = len(nodes)
    nodes += [{"name": "Stoker_Body", "mesh": 0, "skin": 0}, {"name": "Stoker_Load", "mesh": 1}, {"name": "Stoker", "children": list(range(many + 2))}]
    skins = [{"name": "Stoker", "joints": list(range(many)), "inverseBindMatrices": add_rows(back, "MAT4", "f", 5126, None)}]
    blob = b"".join(chunks)
    doc = {"asset": {"version": "2.0", "generator": "build_stokers.py"}, "scene": 0, "scenes": [{"nodes": [many + 2]}], "nodes": nodes, "meshes": made, "skins": skins,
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
