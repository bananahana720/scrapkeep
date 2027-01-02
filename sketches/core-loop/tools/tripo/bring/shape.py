"""First step: the bought mesh in its true place and size, and a light closed copy of it with a fresh picture layout.

hi.blend: the bought mesh, one skin, turned, scaled and stood on the origin. low.blend: both, the light one bound to its joints.
Thinning is not even: the recipe's `keep` names balls [x, y, z, radius, share] in metres where less is taken away (0 = nothing).
"""
import math

import bpy  # first: the others live inside it
import bmesh
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

from common import JOINTS, NAME, PIXEL, RECIPE, main_bone, note, table, weigh, work
from mend import mend

DIRS = np.array([[0, 1, 0], [0, -1, 0], [1, 0, 0], [-1, 0, 0], [0, 0, 1], [0, 0, -1]], float)
FILL = 0.62
SIGHTS = 32


def only(*keep):
    for other in list(bpy.data.objects):
        if other not in keep:
            bpy.data.objects.remove(other, do_unlink=True)


def active(ob):
    for other in bpy.context.scene.objects:
        other.select_set(other is ob)
    bpy.context.view_layer.objects.active = ob


def bought():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=work("raw.glb"))
    parts = [ob for ob in bpy.context.scene.objects if ob.type == "MESH"]
    for ob in bpy.context.scene.objects:
        ob.select_set(ob in parts)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    mesh = ob.data
    mesh.transform(Matrix.Rotation(math.radians(RECIPE.get("turn", 0)), 4, "Z") @ ob.matrix_world)
    ob.parent = None
    ob.matrix_world = Matrix()
    only(ob)
    at = table(mesh.vertices, "co")
    low, high = at.min(0), at.max(0)
    size = high - low
    grow = RECIPE["tall"] / size[2] if "tall" in RECIPE else RECIPE["wide"] / max(size[0], size[1])
    middle = (low + high) / 2
    stretch = Matrix.Diagonal((*RECIPE.get("stretch", (1, 1, 1)), 1))
    mesh.transform(Matrix.Translation((0, 0, RECIPE.get("foot", 0))) @ stretch @ Matrix.Scale(grow, 4) @ Matrix.Translation(Vector((-middle[0], -middle[1], -low[2]))))
    if stretch.determinant() < 0:  # a mirror image
        mesh.flip_normals()
    mesh.update()
    ob.name = mesh.name = "hi"
    return ob


def add_booms(ob):
    """Lattice booms, which no picture gives as more than mush: {along: [[x, y, z], ...], wide: [m, m], bar: m, like: [x, y, z]}. Four
    beams and their cross-bars from point to point, in metres, painted like the spot of the bought mesh that is nearest to `like`."""
    mesh = ob.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.faces.ensure_lookup_table()
    uv = bm.loops.layers.uv.active
    for boom in RECIPE.get("booms", []):
        like = bm.faces[BVHTree.FromBMesh(bm).find_nearest(Vector(boom["like"]))[2]]
        middle = sum((loop[uv].uv for loop in like.loops), Vector((0, 0))) / len(like.loops)
        points = [Vector(point) for point in boom["along"]]
        bars = []
        for k, (start, end) in enumerate(zip(points, points[1:])):
            way = (end - start).normalized()
            side = way.cross(Vector((0, 0, 1))).normalized()
            up = side.cross(way)
            share = [boom["wide"][0] + (boom["wide"][1] - boom["wide"][0]) * (k + step) / (len(points) - 1) for step in (0, 1)]
            bays = max(1, round((end - start).length / (1.6 * boom["wide"][0])))

            def at(t, a, b, start=start, end=end, side=side, up=up, share=share):
                return start.lerp(end, t) + (side * a + up * b) * (share[0] + (share[1] - share[0]) * t) / 2

            corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
            bars += [(at(0, *corner), at(1, *corner), boom["bar"]) for corner in corners]
            for bay in range(bays + 1):
                for one, two in zip(corners, corners[1:] + corners[:1]):
                    bars.append((at(bay / bays, *one), at(bay / bays, *two), 0.6 * boom["bar"]))
                    if bay < bays:
                        one, two = (one, two) if bay % 2 else (two, one)
                        bars.append((at(bay / bays, *one), at((bay + 1) / bays, *two), 0.6 * boom["bar"]))
        for k, (start, end, thick) in enumerate(bars):
            turn = (end - start).to_track_quat("Z", "Y").to_matrix().to_4x4()
            size = Matrix.Diagonal((thick, thick, (end - start).length, 1))
            made = bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Translation((start + end) / 2) @ turn @ size)
            for face in {face for vert in made["verts"] for face in vert.link_faces}:
                for j, loop in enumerate(face.loops):
                    loop[uv].uv = middle + Vector(((j in (1, 2)) * 0.006 + k % 5 * 0.001, (j > 1) * 0.006))
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()


def cut(ob):
    """Takes scraps away that the bought mesh left hanging in the air: every side that lies in a box of the recipe's `without`."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for low, high in RECIPE.get("without", []):
        gone = [vert for vert in bm.verts if all(low[i] <= vert.co[i] <= high[i] for i in range(3))]
        if not gone:
            raise SystemExit("without: nothing lies in %s to %s" % (low, high))
        bmesh.ops.delete(bm, geom=gone, context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()


def thin(hi):
    """A light copy: 150,000 evenly, then 30,000 and the recipe's number by what each place may lose."""
    bm = bmesh.new()
    bm.from_mesh(hi.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6 * max(hi.dimensions))
    bmesh.ops.triangulate(bm, faces=[face for face in bm.faces if len(face.verts) > 3])
    mesh = bpy.data.meshes.new(NAME)
    bm.to_mesh(mesh)
    bm.free()
    low = bpy.data.objects.new(NAME, mesh)
    bpy.context.scene.collection.objects.link(low)
    mesh.materials.clear()
    active(low)
    if "solid" in RECIPE:
        cast = low.modifiers.new("solid", "REMESH")
        cast.mode, cast.voxel_size = "VOXEL", max(hi.dimensions) / RECIPE["solid"]
        bpy.ops.object.modifier_apply(modifier=cast.name)
        sides = low.modifiers.new("sides", "TRIANGULATE")
        bpy.ops.object.modifier_apply(modifier=sides.name)
    _take(low, 150000, "")
    weigh(low)
    _take(low, 30000, "give")
    if not JOINTS:
        note(unseen=_drop_unseen(low.data))
    _take(low, RECIPE["triangles"], "give")
    low.vertex_groups.clear()
    return low


def _drop_unseen(mesh):
    """Takes away the sides that no straight line from outside can reach: inner walls, backs of boards. Returns how many."""
    size = max(mesh.vertices[i].co.length for i in range(0, len(mesh.vertices), 7))
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.normal_update()
    tree = BVHTree.FromBMesh(bm)
    step = np.arange(SIGHTS) + 0.5
    lift, round_ = np.sqrt(1 - step / SIGHTS), step * math.pi * (1 + math.sqrt(5))  # evenly over the half ball above a face
    flat = np.sqrt(1 - lift**2)
    half = [Vector(row) for row in np.c_[flat * np.cos(round_), flat * np.sin(round_), lift]]
    gone = []
    stands = "states" in RECIPE and not any(abs(a) > 10 for state in RECIPE.get("states", {}).values() for a in state.get("turn", (0, 0, 0))[:2])  # its foot is never seen
    for face in bm.faces:
        turn = face.normal.to_track_quat("Z", "Y")
        corners = [vert.co for vert in face.verts]
        middle = (corners[0] + corners[1] + corners[2]) / 3
        spots = [middle] + [middle.lerp(corner, 0.8) for corner in corners]
        ways = [turn @ way for way in half]
        if stands and face.normal.z < -0.9 and middle.z < 0.03 * size or all(tree.ray_cast(spot + way * 1e-4 * size, way)[0] for spot in spots for way in ways):
            gone.append(face)
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    bm.to_mesh(mesh)
    bm.free()
    return len(gone)


def mesh_of(ob):
    return ob.data


def _take(ob, most, group):
    if len(ob.data.polygons) <= most:
        return
    less = ob.modifiers.new("less", "DECIMATE")
    less.ratio = most / len(ob.data.polygons)
    if group:
        less.vertex_group = group
        less.vertex_group_factor = 1.0
    bpy.ops.object.modifier_apply(modifier=less.name)


def bind(low):
    """Joints from the recipe, {name: [parent, from, to]}, and weights by how heat would spread through the body."""
    bones = bpy.data.objects.new("bones", bpy.data.armatures.new("bones"))
    bpy.context.scene.collection.objects.link(bones)
    active(bones)
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (parent, start, end) in JOINTS.items():
        bone = bones.data.edit_bones.new(name)
        bone.head, bone.tail = start, end
        if parent:
            bone.parent = bones.data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    low.select_set(True)
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    active(low)
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.vertex_group_clean(group_select_mode="ALL", limit=0.02)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
    loose = [vert.index for vert in low.data.vertices if not vert.groups]
    if loose:
        raise SystemExit("bring: %d corners of %s hang on no joint" % (len(loose), NAME))


def _softened(mesh):
    """Where every corner would lie on a smoothed copy, or each tuft becomes a scrap of picture of its own."""
    at = table(mesh.vertices, "co")
    ends = table(mesh.edges, "vertices", 2, np.int32)
    many = np.maximum(np.bincount(ends.ravel(), minlength=len(at)), 1)[:, None]
    for _ in range(8):
        sums = np.zeros_like(at)
        np.add.at(sums, ends[:, 0], at[ends[:, 1]])
        np.add.at(sums, ends[:, 1], at[ends[:, 0]])
        at = at + 0.6 * (sums / many - at)
    return at


def _pieces(label, beside):
    """Faces that touch and carry the same label."""
    piece = -np.ones(len(label), int)
    out = []
    for first in range(len(label)):
        if piece[first] >= 0:
            continue
        piece[first] = len(out)
        todo, found = [first], []
        while todo:
            face = todo.pop()
            found.append(face)
            for other in beside[face]:
                if piece[other] < 0 and label[other] == label[face]:
                    piece[other] = piece[first]
                    todo.append(other)
        out.append(found)
    return piece, out


def _labels(mesh, names):
    """One label for each part and way it faces; a small scrap joins the piece around it."""
    normal = table(mesh.polygons, "normal")
    label = main_bone(mesh, names) * 6 + np.argmax(normal @ DIRS.T + np.array([0.15, 0.1, 0, 0, 0, 0]), axis=1)
    if "face" in RECIPE:
        x, y, z, radius = RECIPE["face"]
        label[np.linalg.norm(table(mesh.polygons, "center") - np.array((x, y, z)), axis=1) < radius] = 9000
    beside, first = [[] for _ in label], {}
    for face in mesh.polygons:
        for edge in face.edge_keys:
            if edge in first:
                beside[face.index].append(first[edge])
                beside[first[edge]].append(face.index)
            else:
                first[edge] = face.index
    for least in (4, 10, 20, 35):
        for _ in range(6):
            piece, out = _pieces(label, beside)
            moved = False
            for faces in sorted(out, key=len):
                if len(faces) >= least:
                    break
                near = [label[other] for face in faces for other in beside[face] if piece[other] != piece[face]]
                if near:
                    label[faces] = np.bincount(near).argmax()
                    moved = True
            if not moved:
                break
    return _pieces(label, beside)[0]


def lay_out_built(low):
    """A built or broken thing: each side flat and straight. Softening, as fur needs it, would shear its boards."""
    import xatlas

    mesh = low.data
    of = table(mesh.polygons, "vertices", 3, np.uint32)
    atlas = xatlas.Atlas()
    atlas.add_mesh(table(mesh.vertices, "co").astype(np.float32), of)
    charts, packed = xatlas.ChartOptions(), xatlas.PackOptions()
    charts.max_iterations = 4
    charts.normal_deviation_weight = 1.0
    charts.max_cost = 6.0
    packed.resolution, packed.padding, packed.bilinear = 1024, 2, True
    atlas.generate(charts, packed)
    _, corner, uv = atlas[0]
    mesh.uv_layers.new(name="UVMap").data.foreach_set("uv", uv[corner.ravel()].ravel())
    for face in mesh.polygons:
        face.use_smooth = True
    shade(mesh)
    return atlas.chart_count


def lay_out(low):
    mesh = low.data
    mesh.uv_layers.new(name="UVMap")
    for face in mesh.polygons:
        face.use_smooth = True
    at = table(mesh.vertices, "co")
    mesh.vertices.foreach_set("co", _softened(mesh).ravel())
    mesh.update()
    piece = _labels(mesh, [group.name for group in low.vertex_groups])
    around = {}
    for face in mesh.polygons:
        for edge in face.edge_keys:
            around.setdefault(edge, set()).add(piece[face.index])
    for edge in mesh.edges:
        edge.use_seam = len(around.get(tuple(sorted(edge.vertices[:])), ())) > 1
    active(low)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.0)
    bpy.ops.uv.minimize_stretch(blend=0.0, iterations=60, fill_holes=True)
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(margin=0.004, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    mesh.vertices.foreach_set("co", at.ravel())
    mesh.update()
    shade(mesh)
    return int(piece.max()) + 1


def shade(mesh):
    """Soft shading, but a side that would be lit from behind by it is shaded by itself."""
    soft = table(mesh.vertices, "normal")
    of = table(mesh.polygons, "vertices", 3, np.int32)
    flat = table(mesh.polygons, "normal")
    split = soft[of]
    split[np.einsum("fcx,fx->f", split, flat) <= 0.6] = flat[np.einsum("fcx,fx->f", split, flat) <= 0.6][:, None]
    mesh.normals_split_custom_set([tuple(row) for row in split.reshape(-1, 3)])


def picture_for(area):
    """The smallest picture that still has a dot for every pixel when the player is `near_m` away; figures never under 2048."""
    dots = 1.0 / (RECIPE.get("near_m", 3.0) * PIXEL)
    side = math.sqrt(area * dots * dots / FILL)
    return max(2048 if JOINTS else 1024, min(2048, 2 ** math.ceil(math.log2(side))))


hi = bought()
cut(hi)
if "booms" in RECIPE:
    add_booms(hi)
note(bought=len(hi.data.polygons), size=[round(float(x), 3) for x in hi.dimensions])
low = thin(hi)
holes = 0
if JOINTS:  # only then must the skin be closed; closing a wall with two sides twists it inside out
    holes = mend(low.data)
    bind(low)
while low.data.uv_layers:
    low.data.uv_layers.remove(low.data.uv_layers[0])
pieces = lay_out(low) if JOINTS else lay_out_built(low)
area = float(table(low.data.polygons, "area", 1).sum())
note(triangles=len(low.data.polygons), filled=holes, pieces=pieces, area=round(area, 3), picture=RECIPE.get("picture") or picture_for(area))
bpy.ops.wm.save_as_mainfile(filepath=work("low.blend"))
