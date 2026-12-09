"""Ballast heavy: the Highdraft's slab crew, a stack of barge ballast on castors (WORLD-ROSTERS.md).

Squat 3-tier riveted petrol/slate ingot barge separated by crisp beveled oxide flanges,
raised riveted front cream tonnage bars, 4 corner bollards anchoring flared hazard-orange
claw-brake shoes with 4 downward sawtooth teeth, 4 recessed steel castors in forked yokes,
rear spool visibly wound with ribbed brass cable, seated goggled fox pilot gripping lever,
and tall flagpole flying a two-tone hazard/cream swallowtail pennant.
Godot metres (X,Y,Z) map to Blender (X,-Z,Y). Floor Y = -1.1; faces Godot +Z.
Two meshes, three surfaces, opaque vertex colour, no baked glow.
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
import common
import polish
from common import Part
import fleet_crew

common.reset()
polish.enable(detail=2, bevel=0.022, fit=True, edge=0.0, ao_strength=0.48)
common.SLOTS["fleet_paint"] = {"vc": True, "rough": 0.78}
common.SLOTS["working_tool"] = {"vc": True, "rough": 0.48, "metal": 0.52}
root = common.empty("BallastHeavy")

FLOOR = -1.1
BRACE_DROP = 0.3
IRON = "3b4446"
IRON_HI = "53686d"
WORN = "a8aaa3"
CHAR = "charcoal"
OXIDE = "9b513a"
BRASS = "brass"


def g(x, y, z):
    return (x, -z, y)


def G(*p):
    return Vector(g(*p))


def ingot(part, slot, y0, y1, bottom, top, color, side_color=None):
    """A rectangular frustum: bottom (sx, sz) at y0 narrowing to top (sx, sz) at y1."""
    lo = [part.bm.verts.new(g(sx * bottom[0] / 2, y0, sz * bottom[1] / 2)) for sx, sz in
          ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    hi = [part.bm.verts.new(g(sx * top[0] / 2, y1, sz * top[1] / 2)) for sx, sz in
          ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    faces = [part.bm.faces.new(lo), part.bm.faces.new(list(reversed(hi)))]
    part.paint(faces, slot, color)
    for i in range(4):
        j = (i + 1) % 4
        f = part.bm.faces.new((lo[j], lo[i], hi[i], hi[j]))
        part.paint([f], slot, side_color or color)


body = Part("BallastBody")

# 3-tier riveted slate/petrol iron ingot barge separated by crisp metallic oxide flanges.
STACK = [(-0.78, -0.18, (2.7, 2.1), (2.45, 1.9)),
         (-0.18, 0.32, (2.3, 1.8), (2.1, 1.62)),
         (0.32, 0.72, (1.9, 1.5), (1.66, 1.3))]
for k, (y0, y1, bottom, top) in enumerate(STACK):
    ingot(body, "working_tool", y0, y1, bottom, top, IRON, IRON_HI)
    with body.region(bevel=0.010, detail=1):
        ingot(body, "fleet_paint", y0 - 0.006, y0 + 0.105,
              (bottom[0] + 0.055, bottom[1] + 0.055),
              (bottom[0] + 0.025, bottom[1] + 0.025), OXIDE)
    # Corner lifting lugs & side seam rivet studs on each ingot tier
    with body.region(bevel=0, subsurf=0, detail=1):
        ym = (y0 + y1) / 2.0 + 0.04
        mx = (bottom[0] + top[0]) / 4.0 + 0.015
        mz = (bottom[1] + top[1]) / 4.0 + 0.015
        for sx in (-1, 1):
            for sz in (-0.65, 0.0, 0.65):
                body.cyl("working_tool", 0.026, 0.026, 0.032, segs=5,
                         loc=g(sx * mx, ym, sz * (mz * 0.8)), rot=(0, math.pi / 2, 0), color=WORN)

# Raised riveted front cream tonnage bars (mounted on dark backing plates).
for k, (y0, y1, bottom, top) in enumerate(STACK):
    zf = (bottom[1] + top[1]) / 4.0 + 0.035
    ym = (y0 + y1) / 2.0 + 0.045
    with body.region(bevel=0, subsurf=0, detail=1):
        count = k + 1
        body.box("fleet_paint", (count * 0.24 + 0.10, 0.03, 0.32), loc=g(0, ym, zf - 0.01), color=CHAR)
        for i in range(count):
            bx = (i - k / 2.0) * 0.22
            body.box("fleet_paint", (0.11, 0.055, 0.26), loc=g(bx, ym, zf + 0.01), color="bone")

# 4 tall bolted slate corner bollards + hazard corner guards on bottom ingot.
for sx in (-1, 1):
    for sz in (-1, 1):
        with body.region(bevel=0.010, detail=1):
            body.box("fleet_paint", (0.32, 0.32, 0.18), loc=g(sx * 1.24, -0.62, sz * 0.94), color="hazard")
        with body.region(bevel=0, subsurf=0, detail=1):
            body.cyl("working_tool", 0.11, 0.11, 0.26, segs=8, loc=g(sx * 1.15, -0.08, sz * 0.88), color=CHAR)
            body.cyl("working_tool", 0.145, 0.145, 0.055, segs=8, loc=g(sx * 1.15, 0.06, sz * 0.88), color=WORN)

# 4 recessed steel castors in heavy forked wheel yokes + axles inboard!
for sx in (-1, 1):
    for sz in (-1, 1):
        x, z = sx * 1.0, sz * 0.72
        with body.region(bevel=0, subsurf=0, detail=1):
            body.box("working_tool", (0.28, 0.30, 0.14), loc=g(x, -0.83, z), color=CHAR)
            for dx in (-0.11, 0.11):
                body.box("working_tool", (0.045, 0.16, 0.22), loc=g(x + dx, FLOOR + 0.27, z), color=IRON_HI)
            body.cyl("working_tool", 0.21, 0.21, 0.14, segs=10, loc=g(x, FLOOR + 0.21, z),
                     rot=(0, math.pi / 2, 0), color=WORN)
            body.cyl("working_tool", 0.075, 0.075, 0.26, segs=6, loc=g(x, FLOOR + 0.21, z),
                     rot=(0, math.pi / 2, 0), color=CHAR)

# Rear horizontal cable spool visibly wound with smooth horizontal brass cable drum inside charcoal cheeks!
WINCH = Vector((0.0, 0.05, -1.0))
with body.region(bevel=0, subsurf=0, detail=1):
    body.cyl("working_tool", 0.25, 0.25, 0.72, segs=12, loc=g(*WINCH), rot=(0, math.pi / 2, 0), color=BRASS)
    for sx in (-0.40, 0.40):
        body.cyl("working_tool", 0.31, 0.31, 0.09, segs=10, loc=g(sx, WINCH.y, WINCH.z),
                 rot=(0, math.pi / 2, 0), color=CHAR)
        body.box("working_tool", (0.12, 0.34, 0.34), loc=g(sx * 1.08, WINCH.y, WINCH.z + 0.12), color=IRON_HI)
    for k in range(3):
        cx = -0.20 + k * 0.20
        body.ring("working_tool", 0.245, 0.268, 0.04, segs=12, loc=g(cx, WINCH.y, WINCH.z),
                  rot=(0, math.pi / 2, 0), color="c2a06c")

# Seated russet fox pilot in white-rimmed goggles + riveted slate suit + bolted spring seat + lever.
SEAT = Vector((0.0, 0.72, -0.15))
with body.region(bevel=0.010, detail=1):
    body.box("fleet_paint", (0.68, 0.56, 0.12), loc=g(SEAT.x, SEAT.y + 0.21, SEAT.z), color=CHAR)
    body.box("fleet_paint", (0.62, 0.12, 0.44), loc=g(SEAT.x, SEAT.y + 0.46, SEAT.z - 0.25), color=IRON_HI)
with body.region(bevel=0, subsurf=0, detail=1):
    body.cyl("fleet_paint", 0.11, 0.15, 0.21, segs=8, loc=g(SEAT.x, SEAT.y + 0.10, SEAT.z), color=CHAR)
    body.box("fleet_paint", (0.44, 0.44, 0.05), loc=g(SEAT.x, SEAT.y + 0.025, SEAT.z), color=WORN)

CREW = Vector((0.0, 1.62, -0.12))
with body.region(bevel=0, subsurf=2, detail=1):
    body.cyl("fleet_paint", 0.30, 0.26, 0.62, segs=8, loc=g(CREW.x, SEAT.y + 0.55, CREW.z), color=OXIDE)
with body.region(bevel=0.010, detail=1):
    body.box("fleet_paint", (0.56, 0.38, 0.16), loc=g(CREW.x, SEAT.y + 0.68, CREW.z), color="petrol")
with body.region(bevel=0, subsurf=0, detail=1):
    body.box("fleet_paint", (0.60, 0.42, 0.07), loc=g(CREW.x, SEAT.y + 0.48, CREW.z), color=CHAR)
    body.ring("fleet_paint", 0.24, 0.33, 0.07, segs=8, loc=g(CREW.x, SEAT.y + 0.82, CREW.z), color="bone")
fleet_crew.head(body, CREW, r=0.27, facing=(0.0, 1.0), hat="goggles")

LEVER = Vector((0.42, 1.3, 0.3))
with body.region(bevel=0, subsurf=0, detail=1):
    body.box("fleet_paint", (0.20, 0.20, 0.10), loc=g(0.30, 0.77, 0.20), color=CHAR)
    body.rod("fleet_paint", G(0.30, 0.76, 0.20), G(*LEVER), 0.036, segs=6, color=CHAR)
    body.cyl("fleet_paint", 0.085, 0.085, 0.10, segs=8, loc=g(*LEVER), color="hazard")
with body.region(bevel=0, subsurf=1, detail=1):
    body.rod("fleet_paint", G(CREW.x + 0.26, CREW.y - 0.42, CREW.z + 0.08),
             G(LEVER.x - 0.04, LEVER.y, LEVER.z - 0.04), 0.062, segs=5, color=OXIDE)
    body.rod("fleet_paint", G(CREW.x - 0.26, CREW.y - 0.42, CREW.z + 0.08), G(-0.42, 1.05, 0.25), 0.062, segs=5,
             color=OXIDE)

# Tall flagpole flying crisp two-tone (hazard-orange / cream) swallowtail pennant (top <= 3.16 <= 3.2!).
POLE = (-0.62, 0.72, -0.5)
with body.region(bevel=0, subsurf=0, detail=1):
    body.cyl("fleet_paint", 0.10, 0.08, 0.18, segs=6, loc=g(POLE[0], 0.81, POLE[2]), color=CHAR)
    body.rod("fleet_paint", G(*POLE), G(POLE[0], 3.12, POLE[2]), 0.042, segs=6, color=CHAR)
    body.cyl("fleet_paint", 0.065, 0.065, 0.075, segs=6, loc=g(POLE[0], 3.14, POLE[2]), color=BRASS)
    for k, (y, color) in enumerate(((2.965, "hazard"), (2.725, "bone"))):
        tip = 1.12 - 0.18 * k
        body.prism("fleet_paint", [(0.0, 0.110), (tip, 0.04), (tip - 0.22, -0.02), (tip - 0.04, -0.095), (0.0, -0.110)],
                   0.032, matrix=common.mtx(g(POLE[0] + 0.035, y, POLE[2]), (math.pi / 2, 0, 0)), color=color)

bmesh.ops.recalc_face_normals(body.bm, faces=body.bm.faces[:])
body_obj = body.to_object(parent=root)

# BallastBrakes: 4 corner hydraulic rams anchoring flared hazard claw-brake shoes + 4 sharp sawtooth teeth each!
brakes = Part("BallastBrakes")
FOOT_Y = FLOOR + BRACE_DROP
for sx in (-1, 1):
    for sz in (-1, 1):
        x, z = sx * 1.38, sz * 1.06
        with brakes.region(bevel=0.012, detail=1):
            brakes.box("working_tool", (0.28, 0.28, 0.54), loc=g(sx * 1.30, -0.44, sz * 0.98), color=IRON_HI)
            brakes.box("working_tool", (0.52, 0.48, 0.11), loc=g(x, FOOT_Y + 0.10, z), color="hazard")
        with brakes.region(bevel=0, subsurf=0, detail=1):
            brakes.box("working_tool", (0.32, 0.32, 0.07), loc=g(sx * 1.30, -0.18, sz * 0.98), color=CHAR)
            brakes.rod("working_tool", G(sx * 1.32, -0.50, sz * 1.00), G(x, FOOT_Y + 0.14, z), 0.085, segs=8, color=WORN)
            brakes.box("working_tool", (0.36, 0.36, 0.05), loc=g(x, FOOT_Y + 0.17, z), color=CHAR)
            # 4 sharp downward charcoal sawtooth teeth per claw shoe (tips reach FOOT_Y - 0.07)
            for tx in (-0.15, 0.15):
                for tz in (-0.13, 0.13):
                    brakes.cyl("working_tool", 0.068, 0.0, 0.14, segs=4,
                               loc=g(x + tx, FOOT_Y, z + tz), rot=(math.pi, 0, math.pi / 4), color=CHAR)
bmesh.ops.recalc_face_normals(brakes.bm, faces=brakes.bm.faces[:])
brakes_obj = brakes.to_object(origin=g(0, FOOT_Y, 0), parent=root)

for obj in (body_obj, brakes_obj):
    uv = obj.data.uv_layers.new(name="UVMap")
    for loop in obj.data.loops:
        pt = obj.data.vertices[loop.vertex_index].co
        uv.data[loop.index].uv = (pt.x * 0.25 + 0.5, pt.y * 0.25 + 0.5)

for name, pos in [("cable_anchor", tuple(WINCH)), ("brace_lever", tuple(LEVER)), ("crew_head", tuple(CREW)),
                  ("push_face", (0, -0.45, 1.05))]:
    common.empty(name, g(*pos), parent=root)

bpy.context.view_layer.update()
objs = (body_obj, brakes_obj)
points = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
low = min(p.z for p in points)
high = max(p.z for p in points)
brake_low = min((brakes_obj.matrix_world @ v.co).z for v in brakes_obj.data.vertices)
print("BALLAST floor %.3f top %.3f brake feet %.3f tris %d" % (low, high, brake_low, common.tri_total(root)),
      [(o.name, common.tris(o)) for o in objs])
assert low >= FLOOR - 1e-4 and abs(brake_low - (FLOOR + BRACE_DROP - 0.07)) < 0.08 and high <= 3.2, (low, brake_low, high)
assert common.tri_total(root) <= 6000, common.tri_total(root)

opts = common.args()
path = opts["out"] or os.path.join(common.MODELS, "world_three", "enemy_ballast_heavy.glb")
common.export(root, path)
import world_preview
world_preview.budget(path, 3, tris=6000, verts=9000)

if opts["render"]:
    rest_z = brakes_obj.location.z

    def brace():
        brakes_obj.location.z = rest_z - BRACE_DROP

    def rest():
        brakes_obj.location.z = rest_z

    world_preview.render(
        "ballast_heavy", root, opts["render"], FLOOR, "highdraft", focus=(0, 0, 0.7), scale=7.0, ball_x=-3.6,
        game_target=(0, 0, 0.4), face_yaw=0, game_yaw=-30, poses=[("game_brace", brace)], rest=rest)
