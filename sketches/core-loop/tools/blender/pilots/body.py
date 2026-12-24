"""Shared body work for every pilot: straps, eyes, lids, lathes, skinning, face shapes, export."""
import json
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

import bake
import clay
from clay import F, length, near, noise, ramp, v3

FACES = ["blink", "wince_squint", "cheer_grin", "brace_grimace", "shout_open", "species_quirk"]


def obj(name, verts, faces, uv=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(map(float, v)) for v in verts], [], [tuple(int(i) for i in f) for f in faces])
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    if uv is not None:
        lay = me.uv_layers.new(name="own")
        for l in me.loops:
            lay.data[l.index].uv = uv[l.vertex_index]
    return ob


def outward(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def net(rows, close_u=False, close_v=False):
    """Faces of a grid of rows x cols vertices."""
    r, c = rows
    out = []
    for i in range(r if close_v else r - 1):
        for j in range(c if close_u else c - 1):
            a, b = i * c + j, i * c + (j + 1) % c
            d, e = ((i + 1) % r) * c + j, ((i + 1) % r) * c + (j + 1) % c
            out.append((a, b, e, d))
    return out


def frame(axis, up=(0, 0, 1)):
    z = v3(axis) / np.linalg.norm(axis)
    x = np.cross(v3(up), z)
    if np.linalg.norm(x) < 1e-3:
        x = np.cross((1.0, 0.0, 0.0), z)
    x = x / np.linalg.norm(x)
    return np.stack([x, np.cross(z, x), z], 1).astype(F)


def lathe(name, at, axis, profile, sides=24, up=(0, 0, 1), arc=1.0):
    """profile: (radius, height) along the axis, a closed body when both ends reach radius 0."""
    m = frame(axis, up)
    rows = []
    for r, h in profile:
        for k in range(sides):
            a = math.tau * k / sides * arc
            rows.append(v3(at) + m @ v3((r * math.cos(a), r * math.sin(a), h)))
    return outward(obj(name, rows, net((len(profile), sides), close_u=arc == 1.0)))


def tube(name, points_, radii, sides=8, flat=1.0, cap=True):
    pts = [v3(p) for p in points_]
    rows, last = [], None
    for i, p in enumerate(pts):
        t = pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]
        t = t / np.linalg.norm(t)
        x = np.cross((0.0, 0.0, 1.0), t) if last is None else last - t * np.dot(last, t)
        if np.linalg.norm(x) < 1e-4:
            x = np.cross((1.0, 0.0, 0.0), t)
        x = x / np.linalg.norm(x)
        y = np.cross(t, x)
        last = x
        for k in range(sides):
            a = math.tau * k / sides
            rows.append(p + (x * math.cos(a) + y * math.sin(a) * flat) * radii[i])
    faces = net((len(pts), sides), close_u=True)
    if cap:
        faces += [tuple(range(sides))[::-1], tuple((len(pts) - 1) * sides + k for k in range(sides))]
    return outward(obj(name, rows, faces))


def curve(points_, steps):
    """A smooth line through the points."""
    p = [v3(q) for q in points_]
    p = [2 * p[0] - p[1]] + p + [2 * p[-1] - p[-2]]
    out = []
    for i in range(1, len(p) - 2):
        for s in range(steps):
            t = s / steps
            out.append(0.5 * ((2 * p[i]) + (p[i + 1] - p[i - 1]) * t + (2 * p[i - 1] - 5 * p[i] + 4 * p[i + 1] - p[i + 2]) * t * t
                              + (3 * p[i] - p[i - 1] - 3 * p[i + 1] + p[i + 2]) * t ** 3))
    return np.array(out + [p[-2]], F)


def strap(name, body, points_, width, thick, steps=6, sink=0.003, loop=False):
    """A flat band lying on a Clay body along the points."""
    pts = curve(list(points_) + ([points_[0]] if loop else []), steps)
    if loop:
        pts = pts[:-1]
    for _ in range(6):
        n, slope = body.grad(pts)
        pts = pts - n * np.clip(body.dist(pts) / np.maximum(slope, 0.3), -0.05, 0.05)[:, None]
    n, _ = body.grad(pts)
    k = len(pts)
    rows = []
    for i in range(k):
        t = pts[(i + 1) % k] - pts[i - 1] if loop else pts[min(i + 1, k - 1)] - pts[max(i - 1, 0)]
        t = t / max(np.linalg.norm(t), 1e-6)
        s = np.cross(n[i], t)
        s = s / max(np.linalg.norm(s), 1e-6)
        for a, h in ((-1, -sink), (-1, thick * 0.7), (-0.86, thick), (0.86, thick), (1, thick * 0.7), (1, -sink)):
            q = pts[i] + s * a * width * 0.5
            q = q - n[i] * float(np.clip(body.dist(q[None])[0], -0.02, 0.02)) * 0.85
            rows.append(q + n[i] * h)
    faces = net((k, 6), close_u=True, close_v=loop)
    if not loop:
        faces += [tuple(range(6))[::-1], tuple((k - 1) * 6 + j for j in range(6))]
    return outward(obj(name, rows, faces))


def ball_patch(name, at, radius, turn, yaws, lows, highs, cols=14, rows=5):
    """A strip of a sphere between two edge curves, all in degrees seen from the sphere's own front (+Y)."""
    out = []
    for j in range(rows):
        t = j / (rows - 1)
        for i in range(cols):
            u = i / (cols - 1) * 2 - 1
            yaw = math.radians(u * yaws)
            pitch = math.radians(lows(u) * (1 - t) + highs(u) * t)
            r = radius(t) if callable(radius) else radius
            out.append(v3(at) + turn @ v3((r * math.sin(yaw) * math.cos(pitch), r * math.cos(yaw) * math.cos(pitch), r * math.sin(pitch))))
    return out, net((rows, cols))


def join(obs, name):
    clay.only(obs[0])
    for o in obs:
        o.select_set(True)
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = ob.data.name = name
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bm.to_mesh(ob.data)
    bm.free()
    return ob


def split(ob, attr, names):
    """Takes the faces marked 1, 2, ... out of ob into meshes of their own, skinned to the same bones."""
    out = []
    for value, name in enumerate(["", *names]):
        one = ob if value == 0 else ob.copy()
        if value:
            one.data = source.copy()
            one.name = one.data.name = name
            bpy.context.scene.collection.objects.link(one)
        else:
            source = ob.data.copy()
        bm = bmesh.new()
        bm.from_mesh(one.data)
        mark = bm.faces.layers.int[attr]
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[mark] != value], context="FACES")
        bm.to_mesh(one.data)
        bm.free()
        out.append(one)
    bpy.data.meshes.remove(source)
    return out


def tag(ob, value, attr="part"):
    a = ob.data.attributes.get(attr) or ob.data.attributes.new(attr, "INT", "FACE")
    a.data.foreach_set("value", np.full(len(ob.data.polygons), value, np.int32))
    return ob


def smooth(ob, degrees=40):
    clay.only(ob)
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(degrees))
    return ob


def unwrap(ob, margin=0.004, angle=62, scale_attr=None):
    me = ob.data
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    me.uv_layers.new(name="UVMap")
    clay.only(ob)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(angle), island_margin=margin, area_weight=0.2, scale_to_bounds=False)
    bpy.ops.uv.average_islands_scale()
    if scale_attr:
        bpy.ops.object.mode_set(mode="OBJECT")
        big = np.empty(len(me.polygons), F)
        me.attributes[scale_attr].data.foreach_get("value", big)
        uv = me.uv_layers.active.data
        for f in me.polygons:
            for l in f.loop_indices:
                uv[l].uv = uv[l].uv * float(big[f.index])
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(margin=margin, rotate=True, scale=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    return ob


def whole_frames():
    """4.2 s comes back as frame 125.99999, and the export would stop at 125."""
    for action in bpy.data.actions:
        for bag in (bag for layer in action.layers for strip in layer.strips for bag in strip.channelbags):
            for curve in bag.fcurves:
                for key in curve.keyframe_points:
                    key.co.x = round(key.co.x)
                curve.update()


class Rig:
    """The pilot skeleton with its clips, taken from the pilot that is already in the game."""

    def __init__(self, glb):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        # The clips are written at 30. At Blender's own 24 their ends fall between two frames and are cut off.
        bpy.context.scene.render.fps = 30
        bpy.ops.import_scene.gltf(filepath=glb)
        whole_frames()
        self.arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
        for o in [o for o in bpy.data.objects if o.type == "MESH"]:
            bpy.data.objects.remove(o)
        for m in list(bpy.data.materials):
            bpy.data.materials.remove(m)
        self.at = {b.name: np.array(b.head_local, F) for b in self.arm.data.bones}

    def bind(self, ob, weights):
        """weights: {bone: (N,) array}. The four strongest are kept and add up to 1."""
        names = [k for k in weights if k in self.at]
        w = np.stack([np.broadcast_to(np.asarray(weights[k], F), (len(ob.data.vertices),)) for k in names], 1).copy()
        if w.shape[1] > 4:
            cut = np.sort(w, 1)[:, -4][:, None]
            w[w < cut] = 0.0
        w[w < 0.02] = 0.0
        w /= np.maximum(w.sum(1), 1e-6)[:, None]
        for j, k in enumerate(names):
            g = ob.vertex_groups.get(k) or ob.vertex_groups.new(name=k)
            for i in np.nonzero(w[:, j])[0]:
                g.add([int(i)], float(w[i, j]), "REPLACE")
        return ob

    def by_bones(self, p, chains, soft=0.045):
        """Weights from the distance to bone segments: chains = [(bone, a, b)]."""
        d = []
        for _k, a, b in chains:
            a, b = v3(a), v3(b)
            ax = b - a
            t = np.clip(((p - a) @ ax) / max(float(ax @ ax), 1e-8), 0, 1)
            d.append(length(p - a - np.outer(t, ax)))
        d = np.stack(d, 1)
        w = np.exp(-(d - d.min(1, keepdims=True)) / soft)
        out = {}
        for j, (k, _a, _b) in enumerate(chains):
            out[k] = out.get(k, 0) + w[:, j]
        return out

    def add(self, bone, parent, at):
        """A bone the old clips do not know: it rides on its parent until something moves it."""
        clay.only(self.arm)
        bpy.ops.object.mode_set(mode="EDIT")
        b = self.arm.data.edit_bones.new(bone)
        b.head, b.tail = tuple(at), (at[0], at[1] + 0.05, at[2])
        b.parent = self.arm.data.edit_bones[parent]
        bpy.ops.object.mode_set(mode="OBJECT")
        self.at[bone] = np.array(at, F)

    def enlarge(self, bone, size):
        """Every clip holds this bone, and all that hangs from it, at another size."""
        hold = self.arm.pose.bones[bone].constraints.new("LIMIT_SCALE")
        for axis in "xyz":
            setattr(hold, "use_min_" + axis, True)
            setattr(hold, "use_max_" + axis, True)
            setattr(hold, "min_" + axis, size)
            setattr(hold, "max_" + axis, size)
        hold.owner_space = "LOCAL"

    def finish(self, ob):
        ob.parent = self.arm
        ob.modifiers.new("Armature", "ARMATURE").object = self.arm


def face_shapes(ob, moves):
    """moves: {name: f(p) -> offsets}. Every pilot has all six, the game asks for them by name."""
    p = clay.points(ob.data)
    ob.shape_key_add(name="Basis")
    for k in FACES:
        key = ob.shape_key_add(name=k)
        key.value = 0.0
        q = p + (moves[k](p) if k in moves else 0.0)
        key.data.foreach_set("co", np.asarray(q, F).ravel())


def turn_about(p, pivot, axis, degrees, amount):
    """Offsets that turn p about an axis, faded by amount (N,)."""
    a = v3(axis) / np.linalg.norm(axis)
    q = p - v3(pivot)
    th = np.radians(degrees) * amount
    c, s = np.cos(th)[:, None], np.sin(th)[:, None]
    return q * c + np.cross(a, q) * s + np.outer(q @ a, a) * (1 - c) - q


def slot(ob, name):
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    return ob


def export(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_animations=True, export_animation_mode="ACTIONS",
                              export_yup=True, export_apply=False, export_tangents=True, export_morph=True,
                              export_morph_normal=True, export_materials="EXPORT", export_image_format="NONE")
    tris = {o.name: sum(len(f.vertices) - 2 for f in o.data.polygons) for o in bpy.data.objects if o.type == "MESH"}
    print("PILOT", json.dumps({"file": path, "kb": os.path.getsize(path) // 1024, "tris": tris}))
