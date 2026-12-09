"""Gap net: the Highdraft's net post, the netcaster re-homed (WORLD-ROSTERS.md, the Highdraft roster).

Two of these clamp onto facing island rims with a live net strung across the gap between them.
Three meshes, three surfaces, opaque vertex colour, no baked glow, 100% manifold.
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
BRASS = "brass"
BATTEN_X = 1.15
NET_LOW = -0.55
NET_HIGH = 2.85
TILE = 2.0


def g(x, y, z):
    return (x, -z, y)


def G(*p):
    return Vector(g(*p))


post = Part("GapNetPost")
MAST = [(0.0, FLOOR + 0.1, 0), (0.0, 0.9, 0), (0.3, 2.15, 0), (0.85, 3.05, 0), (BATTEN_X, 3.2, 0)]
POST_SOCKETS = gap_net_post.build(post, MAST, outrigger=BATTEN_X, net_low=NET_LOW)
bmesh.ops.recalc_face_normals(post.bm, faces=post.bm.faces[:])
post_obj = post.to_object(parent=root)

# Upright tubular batten with upper/lower coiled tension springs and dual hazard rings.
batten = Part("GapNetBatten")
with batten.region(bevel=0, subsurf=0, detail=1):
    batten.cyl("working_tool", 0.068, 0.068, NET_HIGH - NET_LOW + 0.24, segs=8,
               loc=g(BATTEN_X, (NET_LOW + NET_HIGH) / 2.0, 0), color=WORN)
    for y in (NET_LOW, NET_HIGH):
        batten.cyl("working_tool", 0.10, 0.10, 0.38, segs=8, loc=g(BATTEN_X - 0.14, y, 0),
                   rot=(0, math.pi / 2, 0), color=STEEL)
        for coil in range(4):
            cx = BATTEN_X - 0.26 + coil * 0.075
            batten.ring("working_tool", 0.095, 0.135, 0.036, segs=8,
                        loc=g(cx, y, 0), rot=(0, math.pi / 2, 0), color=WORN)
        batten.cyl("working_tool", 0.165, 0.165, 0.065, segs=8, loc=g(BATTEN_X - 0.32, y, 0),
                   rot=(0, math.pi / 2, 0), color=CHAR)
    for y in (0.45, 1.75):
        batten.cyl("working_tool", 0.115, 0.115, 0.18, segs=8, loc=g(BATTEN_X, y, 0), color="hazard")
        batten.ring("working_tool", 0.095, 0.13, 0.04, segs=8, loc=g(BATTEN_X, y + 0.11, 0), color=CHAR)
bmesh.ops.recalc_face_normals(batten.bm, faces=batten.bm.faces[:])
batten_obj = batten.to_object(origin=g(BATTEN_X, 0, 0), parent=root)

# Rigid dark charcoal-iron 4-sided frame + dense 5x6 dark steel diamond mesh (100% manifold, high contrast!).
span = Part("GapNetSpan")
span.bevel = 0
span.subsurf = 0
H = NET_HIGH - NET_LOW
ROWS = 6
COLS = 5
with span.region(bevel=0, subsurf=0, detail=1):
    # Rigid 4-sided charcoal-iron perimeter frame (top, bottom, left/right stiles)
    for y in (NET_LOW, NET_HIGH):
        span.beam("requisition_tag", G(BATTEN_X, y, 0), G(BATTEN_X + TILE, y, 0), 0.095, 0.095, color=CHAR)
    span.beam("requisition_tag", G(BATTEN_X + 0.045, NET_LOW + 0.06, 0),
              G(BATTEN_X + 0.045, NET_HIGH - 0.06, 0), 0.075, 0.075, color=CHAR)
    span.beam("requisition_tag", G(BATTEN_X + TILE - 0.045, NET_LOW + 0.06, 0),
              G(BATTEN_X + TILE - 0.045, NET_HIGH - 0.06, 0), 0.075, 0.075, color=CHAR)
    for j in range(ROWS):
        y0 = NET_LOW + H * j / ROWS
        y1 = NET_LOW + H * (j + 1) / ROWS
        for i in range(COLS):
            x0 = BATTEN_X + TILE * i / COLS
            x1 = BATTEN_X + TILE * (i + 1) / COLS
            p_a = Vector((x0, y0, 0.014))
            p_b = Vector((x1, y1, 0.014))
            p_c = Vector((x0, y1, -0.014))
            p_d = Vector((x1, y0, -0.014))
            span.beam("requisition_tag", G(*p_a.lerp(p_b, 0.05)), G(*p_a.lerp(p_b, 0.95)), 0.042, 0.036, color=STEEL)
            span.beam("requisition_tag", G(*p_c.lerp(p_d, 0.05)), G(*p_c.lerp(p_d, 0.95)), 0.042, 0.036, color=CHAR)
    for i in range(1, COLS):
        xk = BATTEN_X + TILE * i / COLS
        for y in (NET_LOW, NET_HIGH):
            span.box("requisition_tag", (0.10, 0.11, 0.11), loc=g(xk, y, 0), color=BRASS)
bmesh.ops.recalc_face_normals(span.bm, faces=span.bm.faces[:])
span_obj = span.to_object(origin=g(BATTEN_X, 0, 0), parent=root)

for obj in (post_obj, batten_obj, span_obj):
    uv = obj.data.uv_layers.new(name="UVMap")
    for loop in obj.data.loops:
        pt = obj.data.vertices[loop.vertex_index].co
        uv.data[loop.index].uv = (pt.x * 0.25 + 0.5, pt.y * 0.25 + 0.5)

for name, pos in [("net_high", (BATTEN_X, NET_HIGH, 0)), ("net_low", (BATTEN_X, NET_LOW, 0)),
                  *[(k, tuple(v)) for k, v in POST_SOCKETS.items()]]:
    common.empty(name, g(*pos), parent=root)

bpy.context.view_layer.update()
objs = (post_obj, batten_obj, span_obj)
points = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
low = min(p.z for p in points)
high = max(p.z for p in points)
print("GAP NET floor %.3f top %.3f tris %d" % (low, high, common.tri_total(root)),
      [(o.name, common.tris(o)) for o in objs])
assert low >= FLOOR - 1e-4 and high <= 4.0, (low, high)
assert common.tri_total(root) <= 6000, common.tri_total(root)

opts = common.args()
path = opts["out"] or os.path.join(common.MODELS, "world_three", "enemy_gap_net.glb")
common.export(root, path)
import world_preview
world_preview.budget(path, 3, tris=6000, verts=9000)

if opts["render"]:
    tiles = []

    def far_side():
        for k in range(1, 4):
            t = span_obj.copy()
            t.data = span_obj.data
            bpy.context.scene.collection.objects.link(t)
            t.parent = root
            t.location = span_obj.location + Vector((TILE * k, 0, 0))
            tiles.append(t)
        far = bpy.data.objects.new("FarPost", None)
        bpy.context.scene.collection.objects.link(far)
        far.parent = root
        far.location = (2 * BATTEN_X + 4 * TILE, 0, 0)
        far.rotation_euler.z = math.pi
        for o in (post_obj, batten_obj):
            c = o.copy()
            bpy.context.scene.collection.objects.link(c)
            c.parent = far
            c.location = o.location
        bpy.data.objects["PreviewFloor"].location.z = -40
        for x0, x1 in ((-30, 1.15), (2 * BATTEN_X + 4 * TILE - 1.15, 40)):
            bpy.ops.mesh.primitive_cube_add(size=1, location=((x0 + x1) / 2, 0, FLOOR - 3))
            isle = bpy.context.object
            isle.scale = (x1 - x0, 14, 6)
            isle.data.materials.append(common._flat("Island", "9aa7a0"))

    def tell():
        mat = bpy.data.materials.get("requisition_tag")
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Emission Color"].default_value = (1.0, 0.97, 0.9, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 4.0

    world_preview.render(
        "gap_net", root, opts["render"], FLOOR, "highdraft", focus=(0.6, 0, 1.4), scale=6.5, ball_x=-3.6,
        game_extras=far_side, game_target=(5.3, 0, 1.0), game_back=16.0, game_up=5.0, face_yaw=0, game_yaw=0,
        poses=[("game_live", tell)])
