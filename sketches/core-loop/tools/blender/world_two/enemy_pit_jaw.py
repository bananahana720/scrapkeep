"""Pit jaw: the Dig's floor trap, the catch trap re-homed (WORLD-ROSTERS.md, the Dig roster).

A sprung pair of toothed jaws lying flush in a hazard-ringed floor plate, with a Fleet miner
crew peeking out of a riveted manhole behind it, hand on the trip lever.
Godot metres (X,Y,Z) map to Blender (X,-Z,Y). Floor Y = -1.1; faces Godot +Z.
Three meshes, three surfaces, opaque vertex colour, no baked glow:
  PitJawFrame  fleet_paint: watertight hazard-apron floor plate, riveted bone pressure plate,
               bolted U-saddle spring hinge pods, flanged manhole hatch, miner crew, trip lever
               and brass trip conduit.
  PitJawA      working_tool: the +Z curved steel jaw, 7 pyramidal steel/bone teeth, latch tab.
  PitJawB      working_tool: the -Z curved steel jaw, 7 pyramidal steel/bone teeth, latch tab.
Sockets: press_plate, catch_centre, crew_head, trip_lever.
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
sys.path.insert(0, HERE)
import common
import polish
from common import Part

common.reset()
polish.enable(detail=2, bevel=0.022, fit=True, edge=0.0, ao_strength=0.48)
common.SLOTS["fleet_paint"] = {"vc": True, "rough": 0.78}
common.SLOTS["working_tool"] = {"vc": True, "rough": 0.42, "metal": 0.58}
root = common.empty("PitJaw")

FLOOR = -1.1
HINGE_Y = FLOOR + 0.06
AX, AZ = 1.3, 2.05
BAND = 0.17
STEEL = "53686d"
WORN = "a8aaa3"
CHAR = "charcoal"
DARK = "1a1d1c"
OXIDE = "9b513a"
BRASS = "brass"
SEGS = 14
TEETH = 7
LIFT = math.radians(12)


def g(x, y, z):
    return (x, -z, y)


def G(*p):
    return Vector(g(*p))


def oval(a, sx=AX, sz=AZ):
    return math.cos(a) * sx, math.sin(a) * sz


frame = Part("PitJawFrame")

# 100% watertight solid oval hazard apron ring + watertight recessed pit floor slab (0 open edges!).
with frame.region(bevel=0, subsurf=0):
    RING = 24
    inner, outer = [], []
    for k in range(RING):
        a = math.tau * k / RING
        ix, iz = oval(a, AX + 0.03, AZ + 0.03)
        ox, oz = oval(a, AX + 0.45, AZ + 0.45)
        inner.append((frame.bm.verts.new(g(ix, FLOOR, iz)), frame.bm.verts.new(g(ix, FLOOR + 0.075, iz))))
        outer.append((frame.bm.verts.new(g(ox, FLOOR, oz)), frame.bm.verts.new(g(ox, FLOOR + 0.052, oz))))
    for k in range(RING):
        n = (k + 1) % RING
        color = "hazard" if k % 2 == 0 else CHAR
        frame.paint([frame.bm.faces.new((inner[k][1], outer[k][1], outer[n][1], inner[n][1]))], "fleet_paint", color)
        frame.paint([frame.bm.faces.new((outer[k][0], inner[k][0], inner[n][0], outer[n][0]))], "fleet_paint", CHAR)
        frame.paint([frame.bm.faces.new((outer[k][0], outer[n][0], outer[n][1], outer[k][1]))], "fleet_paint", CHAR)
        frame.paint([frame.bm.faces.new((inner[n][0], inner[k][0], inner[k][1], inner[n][1]))], "fleet_paint", CHAR)

    # Watertight recessed pit floor slab (top + bottom + perimeter wall)
    pit_lo, pit_hi = [], []
    for k in range(RING):
        x, z = oval(math.tau * k / RING, AX + 0.025, AZ + 0.025)
        pit_lo.append(frame.bm.verts.new(g(x, FLOOR, z)))
        pit_hi.append(frame.bm.verts.new(g(x, FLOOR + 0.016, z)))
    frame.paint([frame.bm.faces.new(pit_lo)], "fleet_paint", DARK)
    frame.paint([frame.bm.faces.new(list(reversed(pit_hi)))], "fleet_paint", DARK)
    for k in range(RING):
        n = (k + 1) % RING
        frame.paint([frame.bm.faces.new((pit_lo[k], pit_lo[n], pit_hi[n], pit_hi[k]))], "fleet_paint", DARK)

# Perimeter rivets & radial seam ribs around the oval hazard apron.
with frame.region(bevel=0, subsurf=0, detail=1):
    for k in range(12):
        a = math.tau * k / 12.0
        rx, rz = oval(a, AX + 0.35, AZ + 0.35)
        frame.cyl("fleet_paint", 0.036, 0.036, 0.024, segs=5, loc=g(rx, FLOOR + 0.068, rz), color=WORN)
    # Recessed pit cross-grate ribs in the dark trough
    for sx in (-0.55, 0.55):
        frame.box("fleet_paint", (0.06, 2.75, 0.020), loc=g(sx, FLOOR + 0.024, 0), color=CHAR)
    for sz in (-0.95, 0.95):
        frame.box("fleet_paint", (1.85, 0.06, 0.020), loc=g(0, FLOOR + 0.024, sz), color=CHAR)

# Chamfered riveted cream pressure plate with bold center hazard trigger button.
with frame.region(bevel=0.012, detail=1):
    frame.cyl("fleet_paint", 1.02, 0.98, 0.065, segs=12, loc=g(0, FLOOR + 0.038, 0), color=CHAR)
    frame.cyl("fleet_paint", 0.88, 0.84, 0.062, segs=12, loc=g(0, FLOOR + 0.064, 0), color="bone")
    frame.cyl("fleet_paint", 0.36, 0.33, 0.048, segs=12, loc=g(0, FLOOR + 0.095, 0), color="hazard")
with frame.region(bevel=0, subsurf=0, detail=1):
    frame.ring("fleet_paint", 0.37, 0.44, 0.028, segs=12, loc=g(0, FLOOR + 0.092, 0), color=STEEL)
    for k in range(8):
        a = math.tau * k / 8.0
        frame.cyl("fleet_paint", 0.032, 0.032, 0.024, segs=5,
                  loc=g(0.72 * math.cos(a), FLOOR + 0.098, 0.72 * math.sin(a)), color=CHAR)

# Mechanical twin-cylinder side hinge pods bolted under squared U-saddle clamps + hex bolts.
for side in (-1, 1):
    x = side * (AX + 0.22)
    with frame.region(bevel=0.010, detail=1):
        frame.box("fleet_paint", (0.58, 0.96, 0.11), loc=g(x, FLOOR + 0.055, 0), color=STEEL)
        frame.box("fleet_paint", (0.48, 0.24, 0.40), loc=g(x, HINGE_Y + 0.16, 0), color=CHAR)
    with frame.region(bevel=0, subsurf=0, detail=1):
        frame.cyl("fleet_paint", 0.18, 0.18, 0.68, segs=10, loc=g(x, HINGE_Y + 0.16, 0),
                  rot=(0, math.pi / 2, 0), color=CHAR)
        frame.cyl("fleet_paint", 0.215, 0.215, 0.12, segs=10, loc=g(x, HINGE_Y + 0.16, 0),
                  rot=(0, math.pi / 2, 0), color=STEEL)
        for dx in (-0.28, 0.28):
            frame.cyl("fleet_paint", 0.20, 0.20, 0.07, segs=8, loc=g(x + dx, HINGE_Y + 0.16, 0),
                      rot=(0, math.pi / 2, 0), color=CHAR)
        # 4 corner anchor bolts on hinge mounting footpad
        for bx in (-0.21, 0.21):
            for bz in (-0.38, 0.38):
                frame.cyl("fleet_paint", 0.038, 0.038, 0.04, segs=6,
                          loc=g(x + bx, FLOOR + 0.125, bz), color=CHAR)

# Rear flanged riveted manhole hatch + propped rust-iron lid + russet miner fox + trip lever + conduit.
HATCH = (0.0, FLOOR, -(AZ + 0.95))
hx, _, hz = HATCH
with frame.region(bevel=0.012, detail=1):
    frame.cyl("fleet_paint", 0.68, 0.64, 0.16, segs=12, loc=g(hx, FLOOR + 0.08, hz), color=CHAR)
    frame.cyl("fleet_paint", 0.50, 0.50, 0.17, segs=12, loc=g(hx, FLOOR + 0.09, hz), color=DARK)
with frame.region(bevel=0, subsurf=0, detail=1):
    for k in range(8):
        a = math.tau * k / 8.0
        frame.cyl("fleet_paint", 0.032, 0.032, 0.03, segs=5,
                  loc=g(hx + 0.58 * math.cos(a), FLOOR + 0.165, hz + 0.58 * math.sin(a)), color=WORN)
    # Flanged riveted rust-iron lid propped open ~72 deg + cross-strap + handle + hinge knuckle
    lid_rot = (math.radians(-72), 0, 0)
    frame.cyl("fleet_paint", 0.57, 0.57, 0.075, segs=12, loc=g(hx, FLOOR + 0.60, hz - 0.65),
              rot=lid_rot, color=OXIDE)
    frame.ring("fleet_paint", 0.48, 0.58, 0.04, segs=12, loc=g(hx, FLOOR + 0.60, hz - 0.62),
               rot=lid_rot, color=CHAR)
    frame.box("fleet_paint", (0.76, 0.11, 0.08), loc=g(hx, FLOOR + 0.62, hz - 0.60),
              rot=lid_rot, color="bone")
    frame.box("fleet_paint", (0.14, 0.24, 0.10), loc=g(hx, FLOOR + 0.14, hz - 0.56), color=STEEL)

CREW = Vector((hx, FLOOR + 0.62, hz + 0.05))
with frame.region(bevel=0, subsurf=2, detail=1):
    frame.cyl("fleet_paint", 0.34, 0.30, 0.42, segs=8, loc=g(CREW.x, FLOOR + 0.30, CREW.z), color=OXIDE)
    frame.uv("fleet_paint", 0.27, u=8, v=5, loc=g(*CREW), color=OXIDE)
    frame.uv("fleet_paint", 1.0, u=6, v=4, loc=g(CREW.x, CREW.y - 0.06, CREW.z + 0.26),
             scale=(0.075, 0.10, 0.06), color="bone")
with frame.region(bevel=0, subsurf=0, detail=1):
    frame.ring("fleet_paint", 0.28, 0.36, 0.09, segs=8, loc=g(CREW.x, FLOOR + 0.42, CREW.z), color="petrol")
    frame.box("fleet_paint", (0.07, 0.05, 0.055), loc=g(CREW.x, CREW.y - 0.03, CREW.z + 0.36), color=CHAR)
    for side in (-1, 1):
        frame.box("fleet_paint", (0.05, 0.03, 0.04),
                  loc=g(CREW.x + side * 0.10, CREW.y + 0.05, CREW.z + 0.24), color=CHAR)
    frame.cyl("fleet_paint", 0.31, 0.20, 0.16, segs=10, loc=g(CREW.x, CREW.y + 0.19, CREW.z), color=CHAR)
    frame.cyl("fleet_paint", 0.39, 0.39, 0.034, segs=10, loc=g(CREW.x, CREW.y + 0.11, CREW.z), color=CHAR)
    frame.cyl("fleet_paint", 0.085, 0.085, 0.06, segs=6, loc=g(CREW.x, CREW.y + 0.20, CREW.z + 0.28),
              rot=(math.pi / 2, 0, 0), color="bone")
with frame.region(bevel=0, subsurf=1, detail=1):
    for side in (-1, 1):
        frame.cyl("fleet_paint", 0.072, 0.025, 0.12, segs=5,
                  loc=g(CREW.x + side * 0.17, CREW.y + 0.29, CREW.z - 0.04), color=OXIDE)
        frame.cyl("fleet_paint", 0.042, 0.0, 0.08, segs=5,
                  loc=g(CREW.x + side * 0.17, CREW.y + 0.37, CREW.z - 0.04), color=CHAR)

LEVER = Vector((hx + 0.62, FLOOR + 0.95, hz + 0.25))
with frame.region(bevel=0, subsurf=0, detail=1):
    frame.box("fleet_paint", (0.26, 0.26, 0.14), loc=g(hx + 0.50, FLOOR + 0.07, hz + 0.10), color=STEEL)
    frame.rod("fleet_paint", G(hx + 0.50, FLOOR + 0.12, hz + 0.10), G(*LEVER), 0.042, segs=6, color=CHAR)
    frame.cyl("fleet_paint", 0.095, 0.095, 0.11, segs=8, loc=g(*LEVER), color="hazard")
with frame.region(bevel=0, subsurf=1, detail=1):
    frame.rod("fleet_paint", G(CREW.x + 0.22, CREW.y - 0.25, CREW.z + 0.08),
              G(LEVER.x - 0.05, LEVER.y - 0.04, LEVER.z), 0.062, segs=5, color=OXIDE)
    frame.rod("fleet_paint", G(CREW.x - 0.22, CREW.y - 0.25, CREW.z + 0.08),
              G(hx - 0.42, FLOOR + 0.22, hz + 0.28), 0.062, segs=5, color=OXIDE)
with frame.region(bevel=0, subsurf=0, detail=1):
    # Brass trip conduit cable with floor hold-down clips to right hinge pod
    p0 = Vector((hx + 0.50, FLOOR + 0.04, hz + 0.10))
    p1 = Vector((AX + 0.22, FLOOR + 0.04, -0.35))
    frame.rod("fleet_paint", G(*p0), G(*p1), 0.032, segs=6, color=BRASS)
    for t in (0.25, 0.55, 0.82):
        cp = p0.lerp(p1, t)
        frame.box("fleet_paint", (0.14, 0.10, 0.06), loc=g(cp.x, FLOOR + 0.03, cp.z), color=CHAR)

bmesh.ops.recalc_face_normals(frame.bm, faces=frame.bm.faces[:])
frame_obj = frame.to_object(parent=root)


def jaw(name, sign):
    """One half oval (sign +1: the +Z half), lying open on the plate, teeth standing up."""
    part = Part(name)
    part.bevel = 0.014
    rows = []
    for k in range(SEGS + 1):
        a = math.pi * k / SEGS
        ox, oz = oval(a)
        ix, iz = oval(a, AX - BAND, AZ - BAND)
        oz, iz = oz * sign, iz * sign
        rows.append([part.bm.verts.new(g(*p)) for p in (
            (ix, FLOOR + 0.03, iz),
            (ox, FLOOR + 0.03, oz),
            (ox, FLOOR + 0.135, oz),
            (ix, FLOOR + 0.135, iz),
        )])
    for k in range(SEGS):
        a, b = rows[k], rows[k + 1]
        for i in range(4):
            j = (i + 1) % 4
            quad = (a[i], b[i], b[j], a[j]) if sign > 0 else (a[j], b[j], b[i], a[i])
            color = WORN if i == 2 else (CHAR if i == 0 else STEEL)
            part.paint([part.bm.faces.new(quad)], "working_tool", color)
    for row, flip in ((rows[0], True), (rows[-1], False)):
        part.paint([part.bm.faces.new(list(reversed(row)) if flip == (sign > 0) else row)], "working_tool", CHAR)

    # 7 tall, razor-sharp faceted pyramidal steel/bone teeth with welded base sockets.
    with part.region(bevel=0, subsurf=0, detail=1):
        for t in range(TEETH):
            a = math.pi * (t + 0.5) / TEETH
            cx, cz = oval(a, AX - BAND * 0.5, AZ - BAND * 0.5)
            cz *= sign
            tangent = Vector((-math.sin(a) * AX, 0, math.cos(a) * AZ * sign)).normalized()
            radial = tangent.cross(Vector((0, 1, 0))).normalized()
            base = Vector((cx, FLOOR + 0.135, cz))
            half_t = 0.135 if t % 2 == 0 else 0.115
            half_r = 0.055 if t % 2 == 0 else 0.046
            h = 0.415 if t % 2 == 0 else 0.325
            # 4-sided pyramidal tooth (diamond base -> sharp apex tip!)
            b0 = part.bm.verts.new(g(*(base - tangent * half_t)))
            b1 = part.bm.verts.new(g(*(base + radial * half_r)))
            b2 = part.bm.verts.new(g(*(base + tangent * half_t)))
            b3 = part.bm.verts.new(g(*(base - radial * half_r)))
            tip = part.bm.verts.new(g(*(base + Vector((0, h, 0)))))
            tfaces = [
                part.bm.faces.new((b0, b3, b2, b1)),
                part.bm.faces.new((b0, b1, tip)),
                part.bm.faces.new((b1, b2, tip)),
                part.bm.faces.new((b2, b3, tip)),
                part.bm.faces.new((b3, b0, tip)),
            ]
            part.paint(tfaces, "working_tool", "bone" if t % 2 == 0 else WORN)
            # Dark riveted collar socket at tooth base
            part.cyl("working_tool", 0.085, 0.075, 0.045, segs=6, loc=g(cx, FLOOR + 0.145, cz), color=CHAR)
        # Rivet studs along the outer jaw spine
        for k in range(1, SEGS, 2):
            a = math.pi * k / SEGS
            rx, rz = oval(a, AX - 0.025, AZ - 0.025)
            part.cyl("working_tool", 0.028, 0.028, 0.026, segs=5, loc=g(rx, FLOOR + 0.145, rz * sign), color=WORN)

    # Bold hazard latch tab at jaw apex
    cx, cz = oval(math.pi / 2, AX + 0.03, AZ + 0.03)
    with part.region(bevel=0.010, detail=1):
        part.box("working_tool", (0.46, 0.18, 0.14), loc=g(cx, FLOOR + 0.095, cz * sign), color="hazard")
    with part.region(bevel=0, subsurf=0, detail=1):
        part.box("working_tool", (0.30, 0.20, 0.05), loc=g(cx, FLOOR + 0.145, cz * sign), color=CHAR)

    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    return part.to_object(origin=g(0, HINGE_Y, 0), parent=root)


jaw_a = jaw("PitJawA", 1)
jaw_b = jaw("PitJawB", -1)

for obj in (frame_obj, jaw_a, jaw_b):
    uv = obj.data.uv_layers.new(name="UVMap")
    for loop in obj.data.loops:
        pt = obj.data.vertices[loop.vertex_index].co
        uv.data[loop.index].uv = (pt.x * 0.25 + 0.5, pt.y * 0.25 + 0.5)

for name, pos in [("press_plate", (0, FLOOR + 0.09, 0)), ("catch_centre", (0, FLOOR + 1.0, 0)),
                  ("crew_head", tuple(CREW)), ("trip_lever", tuple(LEVER))]:
    common.empty(name, g(*pos), parent=root)

bpy.context.view_layer.update()
objs = (frame_obj, jaw_a, jaw_b)
points = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
low = min(p.z for p in points)
high = max(p.z for p in points)
jaw_high = max((o.matrix_world @ v.co).z for o in (jaw_a, jaw_b) for v in o.data.vertices)
print("PIT JAW floor %.3f top %.3f jaw top %.3f tris %d" % (low, high, jaw_high, common.tri_total(root)))
print("PER", [(o.name, common.tris(o)) for o in objs])
assert low >= FLOOR - 1e-4 and jaw_high <= FLOOR + 0.56 and high <= FLOOR + 1.2, (low, jaw_high, high)
assert common.tri_total(root) <= 7000, common.tri_total(root)

opts = common.args()
path = opts["out"] or os.path.join(common.MODELS, "world_two", "enemy_pit_jaw.glb")
common.export(root, path)
import world_preview
world_preview.budget(path, 3, tris=7000, verts=10000)


def _set(angle):
    jaw_a.rotation_euler.x = -angle
    jaw_b.rotation_euler.x = angle


if opts["render"]:
    def caught():
        ball = world_preview.ball(FLOOR, 0, 0, FLOOR + 1.0, name="CaughtBall")
        ball.parent = root

    world_preview.render(
        "pit_jaw", root, opts["render"], FLOOR, "dig", focus=(0, 0, -0.5), scale=7.5, ball_x=-3.6,
        game_target=(0, 0, -0.6), face_yaw=0, game_yaw=-20,
        poses=[("game_tell", lambda: _set(LIFT)),
               ("game_shut", lambda: (_set(math.radians(90)), caught()))],
        rest=lambda: _set(0.0))
