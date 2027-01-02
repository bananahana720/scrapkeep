"""Fourth step: the light mesh in its pictures as one GLB, with its bones if it has any, and a picture of it beside the bought one."""
import bpy
import bmesh
import numpy as np
from mathutils import Vector
from PIL import Image

from common import JOINTS, NAME, RECIPE, table, work


def _picture(tree, kind, space):
    node = tree.nodes.new("ShaderNodeTexImage")
    node.image = bpy.data.images.load(work(kind + ".jpg"))
    node.image.colorspace_settings.name = space
    node.image.name = "t_" + kind
    return node.outputs[0]


def _paint():
    mat = bpy.data.materials.new(NAME)
    mat.use_nodes = True
    tree = mat.node_tree
    paint = tree.nodes["Principled BSDF"]
    tree.links.new(_picture(tree, "color", "sRGB"), paint.inputs["Base Color"])
    relief = tree.nodes.new("ShaderNodeNormalMap")
    tree.links.new(_picture(tree, "normal", "Non-Color"), relief.inputs["Color"])
    tree.links.new(relief.outputs[0], paint.inputs["Normal"])
    split = tree.nodes.new("ShaderNodeSeparateColor")
    tree.links.new(_picture(tree, "orm", "Non-Color"), split.inputs[0])
    tree.links.new(split.outputs[1], paint.inputs["Roughness"])
    tree.links.new(split.outputs[2], paint.inputs["Metallic"])
    group = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
    group.interface.new_socket("Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    node = tree.nodes.new("ShaderNodeGroup")
    node.node_tree = group
    tree.links.new(split.outputs[0], node.inputs[0])
    return mat


def _darkest():
    """A spot of the picture that is as good as black, as a place on it."""
    seen = np.asarray(Image.open(work("color.jpg")).convert("L").reduce(8), float)
    seen[seen < 1] = 255  # where nothing was painted
    y, x = np.unravel_index(seen.argmin(), seen.shape)
    return Vector(((x + 0.5) / seen.shape[1], 1 - (y + 0.5) / seen.shape[0]))


def _on(edge, low, high, origin=Vector()):
    """Whether this edge lies on one of the four cuts."""
    a, b = (vert.co + origin for vert in edge.verts)
    within = all(low[k] - 1e-4 <= at[2 * k] <= high[k] + 1e-4 for at in (a, b) for k in (0, 1))
    return within and any(abs(a[2 * k] - side[k]) < 1e-4 and abs(b[2 * k] - side[k]) < 1e-4 for k in (0, 1) for side in (low, high))


def _close(bm, rim, low, high, origin, depth, out):
    """Dark walls from these edges to a flat end at that depth: they look into the hollow, or with `out` away from the leaf's middle."""
    made = bmesh.ops.extrude_edge_only(bm, edges=rim)["geom"]
    for part in made:
        if isinstance(part, bmesh.types.BMVert):
            part.co.y = depth
    walls = [part for part in made if isinstance(part, bmesh.types.BMFace)]
    for wall in walls:  # wound like the side it grows from
        for edge in wall.edges:
            beside = [loop for loop in edge.link_loops if loop.face not in walls]
            own = next(loop for loop in edge.link_loops if loop.face == wall)
            if beside and beside[0].vert == own.vert:
                wall.normal_flip()
                break
    walls.append(bm.faces.new([bm.verts.new(Vector((x, depth, z)) - Vector((origin.x, 0, origin.z))) for x, z in (low, (high[0], low[1]), high, (low[0], high[1]))]))
    bm.normal_update()
    middle = Vector(((low[0] + high[0]) / 2 - origin.x, depth - (0.01 if out else 0.1), (low[1] + high[1]) / 2 - origin.z))
    uv, dark = bm.loops.layers.uv.active, _darkest()
    for face in walls:
        if face == walls[-1] and (face.normal.dot(middle - face.calc_center_median()) < 0) == (not out):
            face.normal_flip()
        for loop in face.loops:
            loop[uv].uv = dark
    bmesh.ops.triangulate(bm, faces=walls)


def cut_door(ob):
    """Cuts a door out of the front (-Y), so the game can swing it: {name, low: [x, z], high: [x, z], behind: y, deep: m}. It hangs
    on its low x side. Behind it lies a dark hollow."""
    door = RECIPE["door"]
    low, high = door["low"], door["high"]
    mesh = ob.data
    # The pictures were made for this shading, so each corner carries it through the cuts.
    soft = mesh.attributes.new("soft", "FLOAT_VECTOR", "CORNER")
    soft.data.foreach_set("vector", table(mesh.corner_normals, "vector").ravel())
    bm = bmesh.new()
    bm.from_mesh(mesh)
    for axis, at in ((0, low[0]), (0, high[0]), (2, low[1]), (2, high[1])):
        way = Vector((float(axis == 0), 0, float(axis == 2)))
        front = [face for face in bm.faces if face.calc_center_median().y < door["behind"]]
        near = {part for face in front for part in [face, *face.edges, *face.verts]}
        bmesh.ops.bisect_plane(bm, geom=list(near), plane_co=way * at, plane_no=way)

    def inside(at, room=0.0):
        return at.y < door["behind"] and all(low[k] - room <= at[2 * k] <= high[k] + room for k in (0, 1))

    leaf = [face for face in bm.faces if all(inside(vert.co, 1e-4) for vert in face.verts)]
    inner = [face for face in bm.faces if face not in leaf and inside(face.calc_center_median())]  # walls of a hollow the picture's maker guessed
    leaf_mesh = bpy.data.meshes.new(door["name"])
    bm.faces.index_update()
    numbers = {face.index for face in leaf}
    other = bm.copy()
    other.faces.index_update()
    bmesh.ops.delete(other, geom=[face for face in other.faces if face.index not in numbers], context="FACES")
    bmesh.ops.delete(other, geom=[vert for vert in other.verts if not vert.link_faces], context="VERTS")
    hinge = Vector((low[0], max(vert.co.y for vert in other.verts), (low[1] + high[1]) / 2))
    bmesh.ops.translate(other, verts=other.verts, vec=-hinge)
    _close(other, [edge for edge in other.edges if edge.is_boundary and _on(edge, low, high, hinge)], low, high, hinge, 0.0, True)
    other.to_mesh(leaf_mesh)
    other.free()
    bmesh.ops.delete(bm, geom=leaf + inner, context="FACES")
    _close(bm, [edge for edge in bm.edges if edge.is_boundary and _on(edge, low, high) and edge.verts[0].co.y < door["behind"]], low, high, Vector(), door["behind"] + door["deep"], False)
    bm.to_mesh(ob.data)
    bm.free()
    leaf = bpy.data.objects.new(door["name"], leaf_mesh)
    bpy.context.scene.collection.objects.link(leaf)
    leaf.location = hinge
    leaf_mesh.materials.append(ob.data.materials[0])
    for mesh in (ob.data, leaf_mesh):
        for face in mesh.polygons:
            face.use_smooth = True
        mesh.update()
        soft = table(mesh.attributes["soft"].data, "vector")
        flat = np.repeat(table(mesh.polygons, "normal"), table(mesh.polygons, "loop_total", 1, np.int32), axis=0)
        long = np.linalg.norm(soft, axis=1, keepdims=True)
        # New sides, and the back of the leaf, are flat.
        good = (long[:, 0] > 0.5) & (np.einsum("nx,nx->n", soft, flat) > 0.3)
        mesh.normals_split_custom_set([tuple(row) for row in np.where(good[:, None], soft / np.maximum(long, 1e-6), flat)])
        mesh.attributes.remove(mesh.attributes["soft"])


bpy.ops.wm.open_mainfile(filepath=work("low.blend"))
low = bpy.data.objects[NAME]
bpy.data.objects.remove(bpy.data.objects["hi"], do_unlink=True)
if "fill" in low.data.attributes:
    low.data.attributes.remove(low.data.attributes["fill"])
low.data.materials.clear()
low.data.materials.append(_paint())
if "door" in RECIPE:
    cut_door(low)
bpy.ops.export_scene.gltf(filepath=work("out.glb"), export_format="GLB", export_animations=False, export_yup=True, export_image_format="AUTO", export_tangents=False, export_skins=bool(JOINTS))
