"""Things put together from parts: boards, lathe work and tubes, each part tagged with its paint and with the node it moves with."""
import math

import bmesh
import bpy
import numpy as np
from mathutils import Matrix

import body
import clay
from clay import F, v3


class Bench:
    def __init__(self, node=0):
        self.parts, self.node = [], node

    def keep(self, ob, part, node=None):
        body.tag(ob, part)
        body.tag(ob, self.node if node is None else node, "node")
        self.parts.append(ob)
        return ob

    def block(self, at, size, part, node=None, turn=None, bevel=0.006, cell=0.4):
        """A board with broken edges, cut up so that baked shade has corners to sit in."""
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts:
            v.co = [v.co[i] * size[i] for i in range(3)]
        if bevel:
            bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(bevel, min(size) * 0.3), segments=1, affect="EDGES")
        for ax in range(3):
            n = int(size[ax] / cell) + 1
            for i in range(1, n):
                at_, way = [0.0] * 3, [0.0] * 3
                at_[ax], way[ax] = size[ax] * (i / n - 0.5), 1.0
                bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=at_, plane_no=way)
        me = bpy.data.meshes.new("block")
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new("block", me)
        bpy.context.scene.collection.objects.link(ob)
        p = clay.points(me)
        clay.put(me, (p @ turn.T if turn is not None else p) + v3(at))
        return self.keep(ob, part, node)

    def lathe(self, at, axis, profile, sides, part, node=None):
        return self.keep(body.lathe("lathe", v3(at), axis, profile, sides), part, node)

    def tube(self, points, radius, sides, part, node=None, cap=True):
        return self.keep(body.tube("tube", points, [radius] * len(points), sides, cap=cap), part, node)

    def lantern(self, at, iron, glass, flame, glass_node, flame_node):
        """A storm lantern with its flame at `at`; it stands 0.165 below. Glass and flame are nodes of their own: one is seen through, one burns."""
        at = v3(at)
        up = (0, 0, 1)
        self.lathe(at, up, [(0.0, -0.165), (0.082, -0.165), (0.088, -0.150), (0.080, -0.105), (0.052, -0.090), (0.0, -0.090)], 18, iron)
        self.lathe(at, up, [(0.0, 0.088), (0.056, 0.088), (0.092, 0.098), (0.086, 0.112), (0.046, 0.150), (0.040, 0.190), (0.0, 0.198)], 18, iron)
        self.lathe(at, up, [(0.0, -0.090), (0.046, -0.090), (0.068, -0.030), (0.066, 0.030), (0.050, 0.088), (0.0, 0.088)], 18, glass, glass_node)
        self.lathe(at, up, [(0.0, -0.088), (0.022, -0.088), (0.020, -0.062), (0.0, -0.058)], 10, iron)
        self.lathe(at, (0.06, 0.03, 1), [(0.0, -0.060), (0.017, -0.048), (0.026, -0.020), (0.021, 0.012), (0.009, 0.044), (0.0, 0.066)], 12, flame, flame_node)
        for a in (45, 135, 225, 315):
            way = v3((math.cos(math.radians(a)), math.sin(math.radians(a)), 0))
            self.tube([at + way * 0.076 + v3((0, 0, -0.12)), at + way * 0.084, at + way * 0.076 + v3((0, 0, 0.105))], 0.0045, 5, iron)
        self.tube([at + v3((0.075 * math.cos(a), 0, 0.12 + 0.15 * math.sin(a))) for a in np.linspace(0, math.pi, 11)], 0.0045, 5, iron)

    def one(self, name="All"):
        """All parts as one mesh, ready to be unwrapped. Tangents exist only for triangles and quads."""
        ob = body.join(self.parts, name)
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
        bm.to_mesh(ob.data)
        bm.free()
        return body.smooth(ob, 40)


def faces(ob, name):
    a = np.empty(len(ob.data.polygons), np.int32)
    ob.data.attributes[name].data.foreach_get("value", a)
    return a


def split(ob, names, frames, drop=("part", "node", "big")):
    """One mesh for each thing that moves. names: {node: name}; frames: {node: (origin, turn or None)}."""
    for key, name in names.items():
        one = ob.copy()
        one.data = ob.data.copy()
        one.name = one.data.name = name
        bpy.context.scene.collection.objects.link(one)
        bm = bmesh.new()
        bm.from_mesh(one.data)
        tag = bm.faces.layers.int["node"]
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[tag] != key], context="FACES")
        if key in frames:
            at, turn = frames[key]
            m = Matrix.Translation([float(x) for x in at])
            if turn is not None:
                m = m @ Matrix([[float(x) for x in row] for row in turn]).to_4x4()
            bm.transform(m.inverted())
            one.matrix_world = m
        bm.to_mesh(one.data)
        bm.free()
        for a in [a.name for a in one.data.attributes if a.name in drop]:
            one.data.attributes.remove(one.data.attributes[a])
    bpy.data.objects.remove(ob)


def empty(name, at):
    e = bpy.data.objects.new(name, None)
    e.location = [float(x) for x in at]
    bpy.context.scene.collection.objects.link(e)
    return e
