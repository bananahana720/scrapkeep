"""Gap net, curtain cut: the Highdraft mid-gap net hoist + pleated 16 m curtain tile.

Same node names and sockets as enemy_gap_net.glb, 100% closed manifold (capped cordage
strands, zero open or non-manifold edges).
Run: blender -b --factory-startup -P <this file> -- [--out file.glb] [--render dir]
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
sys.path.insert(0, os.path.join(HERE, "..", "world_two"))
sys.path.insert(0, HERE)
import common
import polish
from common import Part
import gap_net_post

common.reset()
polish.enable(detail=2, bevel=0.022, fit=True, edge=0.0, ao_strength=0.48)
common.SLOTS["fleet_paint"] = {"vc": True, "rough": 0.78}
common.SLOTS["working_tool"] = {"vc": True, "rough": 0.45, "metal": 0.45}
common.SLOTS["requisition_tag"] = {"vc": True, "rough": 0.38, "metal": 0.55}
root = common.empty("GapNet")

FLOOR = -1.1
STEEL = "53686d"
WORN = "a8aaa3"
CHAR = "charcoal"
OXIDE = "9b513a"
BRASS = "brass"
TILE = 2.0
CURTAIN_H = 16.0
HEM = 0.4
COLS = 4
ROWS = 8
PLEAT = 0.22
BELLY = 0.5
REEL = Vector((0.6, FLOOR + 0.48, -0.3))


def g(x, y, z):
    return (x, -z, y)


def G(*p):
    return Vector(g(*p))


post = Part("GapNetPost")
MAST = [(0.0, FLOOR + 0.1, 0), (0.0, 0.9, 0), (0.0, 2.15, 0), (0.0, 3.05, 0), (0.0, 3.35, 0)]
POST_SOCKETS = gap_net_post.build(post, MAST)
post.beam("fleet_paint", G(-0.55, 3.20, 0), G(0.84, 3.20, 0), 0.18, 0.18, color=OXIDE)
with post.region(bevel=0, subsurf=0, detail=1):
    # Diagonal yard knee brace + grooved hoist block sheave + hoist cable to reel
    post.beam("fleet_paint", G(0.0, 2.65, 0), G(0.58, 3.16, 0), 0.10, 0.10, color=STEEL)
    post.box("fleet_paint", (0.24, 0.34, 0.34), loc=g(0.74, 3.02, 0), color=STEEL)
    post.cyl("fleet_paint", 0.14, 0.14, 0.10, segs=8, loc=g(0.74, 2.98, 0), rot=(math.pi / 2, 0, 0), color=WORN)
    post.rod("fleet_paint", G(0.80, 2.92, 0), G(REEL.x + 0.26, REEL.y + 0.12, REEL.z), 0.038, segs=5, color=BRASS)
bmesh.ops.recalc_face_normals(post.bm, faces=post.bm.faces[:])
post_obj = post.to_object(parent=root)

# Flanged dual-hazard cable hoist reel with wound ribbed brass coils (GapNetBatten).
reel = Part("GapNetBatten")
with reel.region(bevel=0, subsurf=0, detail=1):
    reel.cyl("working_tool", 0.28, 0.28, 0.52, segs=10, loc=g(*REEL), rot=(math.pi / 2, 0, 0), color=CHAR)
    for k in range(4):
        cz = REEL.z - 0.165 + k * 0.11
        reel.ring("working_tool", 0.27, 0.33, 0.075, segs=10, loc=g(REEL.x, REEL.y, cz),
                  rot=(math.pi / 2, 0, 0), color=BRASS if k % 2 == 0 else "c2a06c")
    for dz in (-0.28, 0.28):
        reel.cyl("working_tool", 0.43, 0.43, 0.055, segs=10, loc=g(REEL.x, REEL.y, REEL.z + dz),
                 rot=(math.pi / 2, 0, 0), color="hazard")
        reel.cyl("working_tool", 0.16, 0.16, 0.09, segs=8, loc=g(REEL.x, REEL.y, REEL.z + dz),
                 rot=(math.pi / 2, 0, 0), color=CHAR)
    # Axle bracket pedestals
    for dz in (-0.34, 0.34):
        reel.box("working_tool", (0.20, 0.07, 0.42), loc=g(REEL.x, REEL.y - 0.14, REEL.z + dz), color=STEEL)
bmesh.ops.recalc_face_normals(reel.bm, faces=reel.bm.faces[:])
reel_obj = reel.to_object(origin=g(*REEL), parent=root)


def fold(i):
    return PLEAT if i % 2 == 0 else -PLEAT


def at(i, y):
    """A knot of the curtain: column i (0..COLS) at height y, pleated and bellied."""
    z = fold(i) + BELLY * math.sin(math.pi * (y - HEM) / (CURTAIN_H - HEM))
    return G(TILE * i / COLS, y, z)


def strand(part, a, b, r, color):
    """A 100% closed watertight 3-sided prism cord from a to b (both ends capped!)."""
    vec = b - a
    if vec.length < 1e-4:
        return
    axis = vec.normalized()
    u = axis.cross(Vector((0, 0, 1)) if abs(axis.z) < 0.9 else Vector((1, 0, 0))).normalized()
    v = axis.cross(u)
    ring = [[p + (u * math.cos(t) + v * math.sin(t)) * r for t in (0, 2.094395, 4.18879)] for p in (a, b)]
    lo = [part.bm.verts.new(p) for p in ring[0]]
    hi = [part.bm.verts.new(p) for p in ring[1]]
    faces = [
        part.bm.faces.new(list(reversed(lo))),
        part.bm.faces.new(hi),
    ] + [part.bm.faces.new((lo[k], lo[(k + 1) % 3], hi[(k + 1) % 3], hi[k])) for k in range(3)]
    part.paint(faces, "requisition_tag", color)


# Pleated 16 m curtain tile (100% watertight manifold, exact local X in [0..2], Y in [0..16]!).
span = Part("GapNetSpan")
span.bevel = 0
span.subsurf = 0
TOP = CURTAIN_H - 0.12
for i in range(COLS):
    a_t, b_t = at(i, TOP), at(i + 1, TOP)
    a_h, b_h = at(i, HEM), at(i + 1, HEM)
    strand(span, a_t.lerp(b_t, 0.03), a_t.lerp(b_t, 0.97), 0.12, CHAR)
    strand(span, a_h.lerp(b_h, 0.03), a_h.lerp(b_h, 0.97), 0.095, CHAR)
for j in range(ROWS):
    y0 = HEM + (TOP - HEM) * j / ROWS
    y1 = HEM + (TOP - HEM) * (j + 1) / ROWS
    for i in range(COLS):
        a, b = (y0, y1) if (i + j) % 2 == 0 else (y1, y0)
        p0, p1 = at(i, a), at(i + 1, b)
        strand(span, p0.lerp(p1, 0.04), p0.lerp(p1, 0.96), 0.062, STEEL)
        # Second cross-strand for crisp diamond weave offset slightly in Blender Y (-Godot Z)
        c, d = (y1, y0) if (i + j) % 2 == 0 else (y0, y1)
        q0 = at(i, c) + Vector((0, 0.04, 0))
        q1 = at(i + 1, d) + Vector((0, 0.04, 0))
        strand(span, q0.lerp(q1, 0.04), q0.lerp(q1, 0.96), 0.055, CHAR)

# 4 weighted tapered hazard-orange/charcoal lead drops along the hem (strictly x in [0..TILE]).
with span.region(bevel=0, subsurf=0, detail=1):
    for i in (0.5, 1.5, 2.5, 3.5):
        ci = int(i)
        p = at(ci, HEM).lerp(at(ci + 1, HEM), 0.5)
        span.cyl("requisition_tag", 0.15, 0.09, HEM - 0.02, segs=6,
                 loc=(p.x, p.y, HEM / 2.0), color="hazard" if ci % 2 == 0 else CHAR)

for vert in span.bm.verts:
    vert.co.x = min(max(vert.co.x, 0.0), TILE)
bmesh.ops.recalc_face_normals(span.bm, faces=span.bm.faces[:])
span_obj = span.to_object(origin=(0, 0, 0), parent=root)

for obj in (post_obj, reel_obj, span_obj):
    uv = obj.data.uv_layers.new(name="UVMap")
    for loop in obj.data.loops:
        pt = obj.data.vertices[loop.vertex_index].co
        uv.data[loop.index].uv = (pt.x * 0.25 + 0.5, pt.y * 0.25 + 0.5)

for name, pos in [("net_high", (TILE / 2, TOP, 0)), ("net_low", (TILE / 2, HEM, 0)),
                  *[(k, tuple(v)) for k, v in POST_SOCKETS.items()]]:
    common.empty(name, g(*pos), parent=root)

bpy.context.view_layer.update()
objs = (post_obj, reel_obj, span_obj)
points = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
tile = [span_obj.matrix_world @ v.co for v in span_obj.data.vertices]
low = min(p.z for p in points)
post_top = max((post_obj.matrix_world @ v.co).z for v in post_obj.data.vertices)
print("GAP NET CURTAIN floor %.3f post top %.3f tile x %.3f..%.3f y %.3f..%.3f tris %d" % (
    low, post_top, min(p.x for p in tile), max(p.x for p in tile), min(p.z for p in tile), max(p.z for p in tile),
    common.tri_total(root)), [(o.name, common.tris(o)) for o in objs])
assert low >= FLOOR - 1e-4 and post_top <= 4.3, (low, post_top)
assert common.tri_total(root) <= 6000, common.tri_total(root)

opts = common.args()
path = opts["out"] or os.path.join(common.MODELS, "world_three", "enemy_gap_net_curtain.glb")
common.export(root, path)
import world_preview
world_preview.budget(path, 3, tris=6000, verts=9000)

if opts["render"]:
    RIM = 1.0
    GAP = 12.0
    WIDTH = 14.0

    def hide_span():
        span_obj.hide_render = True

    def gap():
        span_obj.hide_render = False
        mid = RIM + GAP / 2
        for k in range(int(WIDTH / TILE)):
            t = span_obj if k == 0 else span_obj.copy()
            if k:
                bpy.context.scene.collection.objects.link(t)
                t.parent = root
            t.location = (-WIDTH / 2 + TILE * k, mid, FLOOR - 9.0)
        bpy.data.objects["PreviewFloor"].location.z = -60
        for y0, y1 in ((-30, RIM), (RIM + GAP, 50)):
            bpy.ops.mesh.primitive_cube_add(size=1, location=(0, (y0 + y1) / 2, FLOOR - 4))
            isle = bpy.context.object
            isle.scale = (40, y1 - y0, 8)
            isle.data.materials.append(common._flat("Island", "9aa7a0"))
        bpy.data.objects["ReferenceBall_2m"].location = (2.5, RIM + 2.0, FLOOR + 2.4)

    def live():
        mat = bpy.data.materials.get("requisition_tag")
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Emission Color"].default_value = (1.0, 0.97, 0.9, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 4.0

    world_preview.render(
        "gap_net_curtain", root, opts["render"], FLOOR, "highdraft", focus=(0.1, 0, 1.6), scale=6.5, ball_x=-3.6,
        extras=hide_span, game_extras=gap, game_target=(0, RIM + GAP / 2, 0.5), game_back=15.0, game_up=4.0,
        face_yaw=0, game_yaw=0, poses=[("game_live", live)])
