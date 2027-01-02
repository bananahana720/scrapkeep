"""What the recipes of the places people left share: weathered timber, iron, loose pieces, one mesh of everything still.

Godot's axes in every number: x along the front, y up, +z the open side. What the names of the nodes mean stands at the
head of src/world/scene_set.gd, which reads them.
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common
import cycles_device
from common import Part

for _slot, _metal in {"canal_timber": 0.0, "canal_beam": 0.0, "whitewash": 0.0, "whitewash_beam": 0.0, "sluice_iron": 0.35, "canyon_curb": 0.0, "flat_paint": 0.0}.items():
    common.SLOTS[_slot] = {"vc": True, "rough": 0.85, "metal": _metal}

WOOD = (0.80, 0.82, 0.84)
OLD_WOOD = (0.62, 0.64, 0.66)
IRON = (0.34, 0.29, 0.26)
RUSTED = (0.55, 0.30, 0.17)
BRASS = (0.55, 0.42, 0.18)
DUST = (0.60, 0.54, 0.45)


def at(x, y, z):
    return Vector((x, -z, y))


def shade(rgb, f):
    return tuple(min(max(c * f, 0.0), 1.0) for c in rgb)


def blend(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def chain(p, a, b, colour, link=0.085, wire=0.0085):
    """Links turned a quarter from one to the next."""
    way = b - a
    count = max(2, round(way.length / (link * 0.78)))
    turn = way.to_track_quat("Z", "Y")
    for k in range(count):
        mid = a + way * ((k + 0.5) / count)
        spin = turn @ Matrix.Rotation(math.pi / 2 * (k % 2), 3, "Z").to_quaternion()
        ring = [mid + spin @ Vector((math.cos(t) * link * 0.29, 0, math.sin(t) * link * 0.55)) for t in (math.tau * q / 6 for q in range(6))]
        centre, idx, paint = mid, p._slot("sluice_iron"), common.rgba(colour)
        side = spin @ Vector((0, 1, 0))
        wires = []
        for v in ring:
            out = (v - centre).normalized()
            wires.append([p.bm.verts.new(v + (out * math.cos(t) + side * math.sin(t)) * wire) for t in (0.0, math.tau / 3, math.tau * 2 / 3)])
        for q in range(6):
            a3, b3 = wires[q], wires[(q + 1) % 6]
            for e in range(3):
                f = p.bm.faces.new((a3[e], b3[e], b3[(e + 1) % 3], a3[(e + 1) % 3]))
                f.material_index, f.smooth = idx, True
                for loop in f.loops:
                    loop[p.col] = paint


def bent(p, points, r, colour, segs=6):
    for a, b in zip(points, points[1:]):
        p.rod("sluice_iron", a, b, r, segs, colour)


def loft(p, rings, colours, close=True):
    idx = p._slot("flat_paint")
    grid = [[p.bm.verts.new(v) for v in ring] for ring in rings]
    n = len(rings[0])
    for k in range(len(grid) - 1):
        for i in range(n):
            f = p.bm.faces.new((grid[k][i], grid[k][(i + 1) % n], grid[k + 1][(i + 1) % n], grid[k + 1][i]))
            f.material_index, f.smooth = idx, True
            for loop in f.loops:
                loop[p.col] = common.rgba(colours[k])
    if close:
        for ring, c in ((grid[0][::-1], colours[0]), (grid[-1], colours[-1])):
            f = p.bm.faces.new(ring)
            f.material_index = idx
            for loop in f.loops:
                loop[p.col] = common.rgba(c)


def tone(rng, base=WOOD, spread=0.13):
    return shade(base, rng.uniform(1 - spread, 1 + spread))


def beam(p, a, b, w, h, rng, base=WOOD):
    """w is its width seen from above, h its height, for a beam that lies along the shed."""
    if abs(b[0] - a[0]) > abs(b[1] - a[1]) + abs(b[2] - a[2]):
        w, h = h, w
    stands = abs(b[1] - a[1]) > abs(b[0] - a[0]) + abs(b[2] - a[2])
    p.beam("canal_timber" if stands else "canal_beam", at(*a), at(*b), w, h, color=tone(rng, base), roll=0.0)


class Bits(Part):
    """A Part made of loose things: split() is called where one ends and the next begins."""

    def __init__(self, name):
        super().__init__(name)
        self.ends = []

    def split(self):
        self.ends.append(len(self.bm.verts))

    def bits(self):
        self.bm.verts.ensure_lookup_table()
        edges = sorted({0, len(self.bm.verts), *self.ends})
        idx = {v: k for k, v in enumerate(self.bm.verts)}
        out = []
        for n, (lo, hi) in enumerate(zip(edges, edges[1:])):
            part = Part("bit_%s_%d" % (self.name, n))
            new = {}
            for f in self.bm.faces:
                if lo <= idx[f.verts[0]] < hi:
                    for v in f.verts:
                        if v not in new:
                            new[v] = part.bm.verts.new(v.co)
                    g = part.bm.faces.new([new[v] for v in f.verts])
                    g.material_index, g.smooth = part._slot(self.slots[f.material_index]), f.smooth
                    for a, b in zip(g.loops, f.loops):
                        a[part.col] = b[self.col]
            out.append(part)
        return out


def stand(part, root, origin=None):
    """Into the scene with its origin in its own middle, unless told where."""
    if origin is None:
        lo = [min(v.co[k] for v in part.bm.verts) for k in range(3)]
        hi = [max(v.co[k] for v in part.bm.verts) for k in range(3)]
        origin = [(a + b) / 2 for a, b in zip(lo, hi)]
    smooth = [f.smooth for f in part.bm.faces]
    obj = part.to_object(origin=origin, parent=root)
    del smooth
    return obj


def join(name, objs, root):
    copies = []
    for o in objs:
        c = o.copy()
        c.data = o.data.copy()
        c.parent = None
        c.matrix_world = Matrix.Translation(Vector(o["world_origin"]))
        bpy.context.scene.collection.objects.link(c)
        copies.append(c)
    bpy.context.view_layer.update()
    for o in bpy.context.scene.objects:
        o.select_set(False)
    for c in copies:
        c.select_set(True)
    bpy.context.view_layer.objects.active = copies[0]
    bpy.ops.object.join()
    whole = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    whole.name = whole.data.name = name
    whole["world_origin"] = [0.0, 0.0, 0.0]
    whole.parent = root
    return whole


def render(folder, still, views):
    """Looks for the eye of whoever builds it; nothing the game uses. views: name, eye, aim, lens."""
    for o in still:
        o.hide_render = True
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples, scene.cycles.use_denoising = 32, True
    scene.render.resolution_x, scene.render.resolution_y = 1600, 900
    scene.view_settings.exposure = 1.1
    cycles_device.use(scene)
    world = bpy.data.worlds.new("sky")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.50, 0.62, 0.80, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.8
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.data.angle = 4.0, 0.01
    sun.rotation_euler = (math.radians(-38), math.radians(25), 0)
    scene.collection.objects.link(sun)
    for size, loc in (((80, 80), (0, 0, 0)),):
        bpy.ops.mesh.primitive_plane_add(size=size[0], location=loc)
        bpy.context.object.data.materials.append(common._flat("ground", "b9b0a0"))
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 24, 10), scale=(80, 1, 24))
    bpy.context.object.data.materials.append(common._flat("cliff", "8f8a80"))
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    os.makedirs(folder, exist_ok=True)
    for name, eye, aim_at, lens in views:
        cam.location, cam.data.lens = at(*eye), lens
        cam.rotation_euler = (at(*aim_at) - at(*eye)).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(folder, name + ".png")
        bpy.ops.render.render(write_still=True)
