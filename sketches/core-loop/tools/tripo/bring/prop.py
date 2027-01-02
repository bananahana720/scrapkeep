"""Fourth step for a thing that stands still: its states, each near, middle and far, all in the same three pictures.

The far one has no pictures. It carries their colours as plain paint, so the park can draw it in one piece with its neighbours.
A state of the recipe is {scale: number or [x, y, z], below zero for a mirror image, turn: degrees about [x, y, z], sink: metres
into the ground, falls: it tips over from there and lies still, perch: a bird may sit on its top}; its foot is then set on the ground."""
import json
import math
import struct

import bpy
import bmesh
import numpy as np
from mathutils import Euler, Matrix, Vector
from mathutils.bvhtree import BVHTree
from PIL import Image
from scipy.spatial import ConvexHull, cKDTree

from common import NAME, RECIPE, note, table, weigh, work

SHARES = (1.0, 0.45, 0.11)
LEAST_FAR = 60
HELD_M = 0.025
GRAINS = 110  # how finely the far one is cast, along its longest side
MAPS = (("color", "baseColorTexture"), ("orm", "metallicRoughnessTexture"), ("normal", "normalTexture"), ("orm", "occlusionTexture"))


def _linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def _thinned(ob, faces):
    less = ob.modifiers.new("less", "DECIMATE")
    less.ratio = min(1.0, faces / len(ob.data.polygons))
    weigh(ob)
    less.vertex_group, less.vertex_group_factor = "give", 1.0
    _apply(ob, less)
    ob.vertex_groups.clear()


def _outward(mesh):
    """A small fold can tip over when sides are lost. Its old shading would then light it from behind."""
    soft = table(mesh.corner_normals, "vector").reshape(-1, 3, 3)
    flat = table(mesh.polygons, "normal")
    over = np.einsum("nx,nkx->nk", flat, soft) < 0
    soft[over] = np.repeat(flat[:, None], 3, axis=1)[over]
    mesh.normals_split_custom_set([tuple(row) for row in soft.reshape(-1, 3)])
    mesh.update()


def _apply(ob, modifier):
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier=modifier.name)


def _pieces(bm):
    """Groups of corners that hang together."""
    left, pieces = set(bm.verts), []
    while left:
        edge = [left.pop()]
        piece = set(edge)
        while edge:
            vert = edge.pop()
            for near in (e.other_vert(vert) for e in vert.link_edges):
                if near in left:
                    left.discard(near)
                    piece.add(near)
                    edge.append(near)
        pieces.append(piece)
    return pieces


def _held(ob, small, crumb=0.0):
    """What held a small piece may be lost when sides are: a wire, a thin pipe. Then the piece goes too, or it hangs in the air.
    Small is a share of the longest side, and so is crumb: what is smaller than that goes wherever it is."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.verts.index_update()
    size, gone = max(ob.dimensions), []
    tree, pieces = BVHTree.FromBMesh(bm), _pieces(bm)
    whose = {vert.index: k for k, piece in enumerate(pieces) for vert in piece}
    owner = [whose[face.verts[0].index] for face in bm.faces]
    for k, piece in enumerate(pieces):
        long = np.ptp([vert.co for vert in piece], axis=0).max()
        if long > small * size:
            continue
        if long < crumb * size or not any(owner[hit[2]] != k for vert in piece for hit in tree.find_nearest_range(vert.co, HELD_M)):
            gone.extend(piece)
    bmesh.ops.delete(bm, geom=gone, context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()


def _level(low, hi, level):
    """Near, as it is. Middle, the same with fewer sides. Far, cast anew as one solid: hollow walls of so few sides turn into spikes.
    A thing of cloth (`thin`) is padded first, or the cast is all holes."""
    thin = RECIPE.get("thin")
    ob = (hi if level == 2 and not thin else low).copy()
    ob.data = ob.data.copy()
    bpy.context.scene.collection.objects.link(ob)
    if level == 2:
        if thin:
            pad = ob.modifiers.new("pad", "SOLIDIFY")
            pad.thickness, pad.offset = thin, 0.0
            _apply(ob, pad)
        solid = ob.modifiers.new("solid", "REMESH")
        solid.mode, solid.voxel_size = "VOXEL", thin / 2 if thin else max(hi.dimensions) / GRAINS
        _apply(ob, solid)
        _held(ob, 0.2)
        _apply(ob, ob.modifiers.new("sides", "TRIANGULATE"))
    if level:
        _thinned(ob, max(SHARES[level] * len(low.data.polygons), LEAST_FAR))
    if level == 2:
        for face in ob.data.polygons:
            face.use_smooth = True
        ob.data.set_sharp_from_angle(angle=math.radians(35))
    elif level:
        _outward(ob.data)
    _held(ob, 0.06, 0.01 if level == 2 else 0.0)
    return ob


def _plain(ob, low):
    """Every far face takes the middle colour of the picture around it, darkened where the folds are.
    The recipe's `tone` darkens it more for a thing that is all folds or gaps, as a woven mat: smooth, it would catch more sun."""
    tone = RECIPE.get("tone", 1.0)
    mesh = low.data
    side = Image.open(work("color.jpg")).size[0]
    colour = _linear(np.array(Image.open(work("color.jpg"))).astype(float) / 255)
    shade = np.array(Image.open(work("orm.jpg")))[..., :1] / 255
    of = table(mesh.polygons, "vertices", 3, np.int32)
    uv = table(mesh.uv_layers[0].data, "uv", 2).reshape(len(of), 3, 2)
    dice = np.random.default_rng(3)
    area = table(mesh.polygons, "area", 1)
    face = dice.choice(len(of), 60000, p=area / area.sum())
    share = dice.dirichlet((1, 1, 1), len(face))
    at = np.einsum("nc,ncx->nx", share, table(mesh.vertices, "co")[of[face]])
    spot = (np.einsum("nc,ncx->nx", share, uv[face]) * side).astype(int).clip(0, side - 1)
    seen = (colour * tone * (0.8 + 0.2 * shade))[side - 1 - spot[:, 1], spot[:, 0]]
    far = ob.data
    # A place that faces the same way counts as nearer, or the dark inside of a wall paints its outside.
    way = 0.15 * max(low.dimensions)
    tree = cKDTree(np.c_[at, way * table(mesh.polygons, "normal")[face]])
    near = tree.query(np.c_[table(far.polygons, "center"), way * table(far.polygons, "normal")], k=60)[1]
    paint = seen[near].mean(1)
    # Half alpha tells the shader of the park that this paint is finished: no grain, no rust, no tar on top (park_prop.gdshader).
    layer = far.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    layer.data.foreach_set("color", np.repeat(np.c_[paint, np.full(len(paint), 0.5)], 3, axis=0).ravel())
    far.color_attributes.active_color = layer
    while far.uv_layers:
        far.uv_layers.remove(far.uv_layers[0])
    far.materials.clear()
    mat = bpy.data.materials.new("paint")
    mat.use_nodes = True
    how = mat.node_tree.nodes["Principled BSDF"].inputs
    how["Base Color"].default_value, how["Roughness"].default_value = (1, 1, 1, 1), 0.8  # the paint alone is its colour
    far.materials.append(mat)


def _lain(at):
    """How a fallen thing turns from there until it lies still: on the flat side nearest to down that has its weight above it."""
    hull = ConvexHull(at)
    weight = at[hull.vertices].mean(0)
    best, least = None, -1.0
    for way in np.unique(hull.equations[:, :3].round(2), axis=0):
        way = way / np.linalg.norm(way)
        depth = at[hull.vertices] @ way
        foot = at[hull.vertices][depth > depth.max() - 0.02 * np.ptp(at, axis=0).max()]
        turn = Vector(way).rotation_difference(Vector((0, 0, -1))).to_matrix()
        foot, over = foot @ np.array(turn).T[:, :2], np.array(turn @ Vector(weight))[:2]
        if -way[2] > least and np.linalg.matrix_rank(foot - foot[0], tol=1e-3) == 2 and (ConvexHull(foot).equations @ [*over, 1.0] < 0).all():
            best, least = turn, -way[2]
    return best


def _place(mesh, state):
    """Where the whole thing goes in this state. Worked out once and used for all levels, or they would jump where they change."""
    size = state.get("scale", 1.0)
    grow = Matrix.Diagonal((*(size if isinstance(size, list) else [size] * 3), 1.0))
    turn = Euler([math.radians(a) for a in state.get("turn", (0, 0, 0))]).to_matrix().to_4x4() @ grow
    at = table(mesh.vertices, "co") @ np.array(turn.to_3x3()).T
    if state.get("falls"):
        lain = _lain(at).to_4x4()
        turn, at = lain @ turn, at @ np.array(lain.to_3x3()).T
    middle = (at.min(0) + at.max(0)) / 2
    return Matrix.Translation((-middle[0], -middle[1], -at[:, 2].min() - state.get("sink", 0.0))) @ turn


def _move(mesh, place):
    """A mirrored state (a size below zero) also turns its sides over, and keeps its shading."""
    mesh.transform(place)
    mesh.update()
    if place.determinant() < 0:
        soft = table(mesh.corner_normals, "vector").reshape(-1, 3, 3)
        mesh.flip_normals()
        mesh.update()
        ahead = np.einsum("nx,nx->n", table(mesh.polygons, "normal"), soft.mean(1))
        soft = soft[:, [0, 2, 1]] * (1 if np.median(ahead) > 0 else -1)
        mesh.normals_split_custom_set([tuple(row) for row in soft.reshape(-1, 3)])
        mesh.update()


def _perch(mesh):
    """Where a bird can sit: the middle of the highest side that faces up, in Godot's axes."""
    middle, flat, area = table(mesh.polygons, "center"), table(mesh.polygons, "normal")[:, 2] > 0.9, table(mesh.polygons, "area", 1)
    wide = np.nonzero(flat & (area > 0.02 * area.max()))[0]
    x, y, z = middle[wide[np.argmax(middle[wide, 2])]]
    return [round(float(a), 3) for a in (x, z, -y)]


def _wear(file, kind):
    """Names the three pictures that lie beside the file, instead of putting them into each one."""
    raw = open(file, "rb").read()
    length = struct.unpack("<I", raw[12:16])[0]
    head, rest = json.loads(raw[20:20 + length]), raw[20 + length:]
    names = ["color", "orm", "normal"]
    head["images"] = [{"uri": "%s_t_%s.jpg" % (kind, name), "name": "%s_t_%s" % (kind, name)} for name in names]
    head["samplers"] = [{"magFilter": 9729, "minFilter": 9987, "wrapS": 33071, "wrapT": 33071}]
    head["textures"] = [{"source": i, "sampler": 0} for i in range(3)]
    look = {"name": kind, "pbrMetallicRoughness": {}}
    for name, slot in MAPS:
        place = look["pbrMetallicRoughness"] if slot in ("baseColorTexture", "metallicRoughnessTexture") else look
        place[slot] = {"index": names.index(name)}
    head["materials"] = [look]
    text = json.dumps(head, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    open(file, "wb").write(struct.pack("<III", 0x46546C67, 2, 20 + len(text) + len(rest)) + struct.pack("<II", len(text), 0x4E4F534A) + text + rest)


bpy.ops.wm.open_mainfile(filepath=work("low.blend"))
hi, low = bpy.data.objects["hi"], bpy.data.objects[NAME]
if "fill" in low.data.attributes:
    low.data.attributes.remove(low.data.attributes["fill"])
kind = RECIPE["to"].split("/")[-1]
low.data.materials.clear()
low.data.materials.append(bpy.data.materials.new(kind))
rows = {}
for state, how in RECIPE["states"].items():
    row = rows[state] = {"tris": [], "bounds": []}
    place = _place(low.data, how)
    for level in range(len(SHARES)):
        ob = _level(low, hi, level)
        if level == 2:
            _plain(ob, low)
        _move(ob.data, place)
        ob.name = ob.data.name = "%s_%s%s" % (kind, state, "_lod%d" % level if level else "")
        for other in bpy.context.scene.objects:
            other.select_set(other is ob)
        file = work(ob.name + ".glb")
        bpy.ops.export_scene.gltf(filepath=file, use_selection=True, export_format="GLB", export_image_format="NONE", export_animations=False, export_texcoords=True, export_vertex_color="ACTIVE" if level == 2 else "NONE")
        if level < 2:
            _wear(file, kind)
        at = table(ob.data.vertices, "co")
        row["tris"].append(len(ob.data.polygons))
        # Godot's axes.
        x, y, z = at[:, 0], at[:, 2], -at[:, 1]
        row["bounds"].append([[round(float(a.min()), 4) for a in (x, y, z)], [round(float(a.max()), 4) for a in (x, y, z)]])
        if level == 0:
            row["radius"] = round(float(np.hypot(x, z).max()), 3)
            row["height"] = round(float(y.max()), 3)
            if how.get("perch"):
                row["perch"] = _perch(ob.data)
note(states=rows)
