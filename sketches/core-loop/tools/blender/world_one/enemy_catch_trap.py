import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common
import crew
import polish
from common import Part

common.reset()
# edge=0.0 keeps neutral UV2.y=0.5 so BakeLook edge_lift preserves deep oxide/iron/brass contrast in Vulkan
polish.enable(detail=1, subsurf=0, bevel=0.0, bevel_angle=65.0, sharp_angle=65.0, edge=0.0, ao_strength=0.45)
root = common.empty("CatchTrap")

CHAR = "charcoal"
DARK_IRON = common.mix("charcoal", "oxide", 0.16)
IRON = common.mix("charcoal", "oxide", 0.25)
WORN = common.mix("charcoal", "bone", 0.48)
PLATE = common.mix("oxide", "charcoal", 0.14)
BRASS = "brass"
HAZ = "hazard"
HALF_PI = math.pi / 2


def g(x, y, z):
    """Godot (X, Y, Z) -> Blender (X, -Z, Y)."""
    return (x, -z, y)


def lathe_body(part, slot, profile, centre_xz=(0.0, 0.08), segs=18, color=None):
    """Watertight solid of revolution along Godot Y (Blender Z): profile is [(godot_y, radius)]."""
    cx, cz = centre_xz
    rows = []
    for gy, r in profile:
        if r <= 1e-6:
            rows.append([part.bm.verts.new(Vector(g(cx, gy, cz)))])
        else:
            rows.append([
                part.bm.verts.new(Vector(g(cx + r * math.cos(math.tau * k / segs), gy,
                                           cz + r * math.sin(math.tau * k / segs))))
                for k in range(segs)
            ])
    faces = []
    for r0, r1 in zip(rows, rows[1:]):
        for k in range(segs):
            j = (k + 1) % segs
            if len(r0) == 1:
                faces.append(part.bm.faces.new((r0[0], r1[j], r1[k])))
            elif len(r1) == 1:
                faces.append(part.bm.faces.new((r0[k], r0[j], r1[0])))
            else:
                faces.append(part.bm.faces.new((r0[k], r0[j], r1[j], r1[k])))
    bmesh.ops.recalc_face_normals(part.bm, faces=faces)
    return part.paint(faces, slot, color)


# ---------------------------------------------------------------------------
# 1. CATCH BODY (tall riveted oxide boiler-crew + pulley sheave head + twin lift arms)
# Strict collider footprint: radial r <= 0.80, Godot y in [-1.1, 2.0]
# Slots: fleet_paint, paint ONLY!
# ---------------------------------------------------------------------------
b = Part("CatchBody")

# Sculpted tapered riveted boiler torso with subtle waist and flared upper funnel collar
TORSO_PROFILE = [
    (-0.84, 0.0),
    (-0.84, 0.30),
    (-0.76, 0.33),
    (-0.18, 0.355),
    (0.08, 0.365),
    (0.46, 0.395),
    (0.54, 0.31),
    (0.54, 0.0),
]
with b.region(bevel=0.0, subsurf=0):
    lathe_body(b, "fleet_paint", TORSO_PROFILE, centre_xz=(0.0, 0.08), segs=18)
    # Bolted iron lower rim, waist belt, and upper flared hopper lip
    b.ring("paint", 0.30, 0.355, 0.07, segs=18, loc=g(0, -0.78, 0.08), color=CHAR)
    b.ring("paint", 0.34, 0.385, 0.085, segs=18, loc=g(0, -0.04, 0.08), color=CHAR)
    b.ring("paint", 0.35, 0.415, 0.075, segs=18, loc=g(0, 0.48, 0.08), color=DARK_IRON)

# Upgraded hoist-block sheave head (thick cast cheeks, grooved charcoal pulley, bone line, axle bolts)
crew.sheave_head(b, g(0, 0.78, 0.16), 0.24)

with b.region(bevel=0.010, subsurf=0):
    # Dual chunky dark-iron stomping boots with ankle collars (flush at floor Godot y = -1.10)
    for side in (-1, 1):
        b.box("paint", (0.24, 0.38, 0.18), loc=g(side * 0.19, -1.01, 0.13), color=CHAR)
        b.box("paint", (0.20, 0.28, 0.11), loc=g(side * 0.19, -0.88, 0.11), color=DARK_IRON)
        # Twin angled forged iron lift-rod arms cradling the carried cup
        b.rod("paint", g(side * 0.30, 0.36, 0.04), g(side * 0.32, 1.24, -0.24), 0.062, segs=8, color=DARK_IRON)
        b.cyl("paint", 0.09, 0.09, 0.10, segs=8, loc=g(side * 0.30, 0.36, 0.04), rot=(0, HALF_PI, 0), color=CHAR)
        b.cyl("paint", 0.075, 0.075, 0.08, segs=8, loc=g(side * 0.32, 1.24, -0.24), rot=(0, HALF_PI, 0), color=CHAR)
    # Front twin-wing brass clasp emblem (matches NB3 turnaround front chest badge!)
    b.box("paint", (0.24, 0.045, 0.13), loc=g(0, 0.24, 0.445), color=CHAR)
    b.box("paint", (0.18, 0.045, 0.09), loc=g(0, 0.24, 0.46), color=BRASS)
    for side in (-1, 1):
        b.box("paint", (0.09, 0.04, 0.12), loc=g(side * 0.11, 0.24, 0.455), rot=(0, 0, side * 0.22), color=BRASS)
    # Rear heavy cast-iron counterweight & ratchet winch pack
    b.box("paint", (0.40, 0.22, 0.48), loc=g(0, 0.08, -0.32), color=CHAR)
    b.box("paint", (0.34, 0.08, 0.36), loc=g(0, 0.08, -0.44), color=DARK_IRON)
    # Side vertical riveted armor seams on torso
    for side in (-1, 1):
        b.box("paint", (0.045, 0.05, 1.20), loc=g(side * 0.365, -0.16, 0.08), color=DARK_IRON)

with b.region(bevel=0.0, subsurf=0):
    # Fine rivets around waist belt, upper collar, and boot toes
    for k in range(10):
        a = k * math.tau / 10.0
        nx, nz = math.cos(a), math.sin(a)
        b.paint(b.bolt(g(nx * 0.38, -0.04, 0.08 + nz * 0.38), g(nx, 0, nz),
                       r=0.017, h=0.015, segs=5, slot="paint"), "paint", CHAR)
        if k % 2 == 0:
            b.paint(b.bolt(g(nx * 0.41, 0.48, 0.08 + nz * 0.41), g(nx, 0, nz),
                           r=0.017, h=0.015, segs=5, slot="paint"), "paint", CHAR)
    # Stenciled crew number "05" and "HIRED" on the pulley head cheeks
    crew.cast_number(b, "paint", "05", (0.185, -0.16, 0.80), (1, 0, 0), 0.15)
    crew.hired(b, "paint", (-0.185, -0.16, 0.80), (-1, 0, 0), 0.05)

bmesh.ops.recalc_face_normals(b.bm, faces=b.bm.faces[:])
body = b.to_object(parent=root)

# ---------------------------------------------------------------------------
# 2. CATCH CUP (exact open-well raycast geometry + riveted iron bands & release latch!)
# Contract: mouth r=0.48 at y=0.40, base r=0.30 at y=-0.40, recessed floor y=-0.28,
# zero triangles inside inset 16-gon well, external release at x >= 0.439, y in [-0.19, 0.31].
# ---------------------------------------------------------------------------
c = Part("CatchCup")
c.bevel = 0.0
c.subsurf = 0
bm = c.bm
N = 16
spec = [(0.30, -0.40), (0.48, 0.40), (0.42, 0.40), (0.24, -0.28)]
rows = [[bm.verts.new(Vector(g(r * math.cos(k * math.tau / N), y, r * math.sin(k * math.tau / N))))
         for k in range(N)] for r, y in spec]
bottom = bm.verts.new(Vector(g(0, -0.40, 0)))
floor = bm.verts.new(Vector(g(0, -0.28, 0)))
for k in range(N):
    n = (k + 1) % N
    col = "oxide" if k % 4 in (0, 1) else PLATE
    c.paint([bm.faces.new((rows[0][k], rows[0][n], rows[1][n], rows[1][k]))], "paint", col)
    c.paint([bm.faces.new((rows[1][k], rows[1][n], rows[2][n], rows[2][k]))], "paint", WORN)
    c.paint([bm.faces.new((rows[2][k], rows[2][n], rows[3][n], rows[3][k]))], "paint", CHAR)
    c.paint([bm.faces.new((rows[3][k], rows[3][n], floor))], "paint", CHAR)
    c.paint([bm.faces.new((rows[0][n], rows[0][k], bottom))], "paint", CHAR)

# External riveted iron strengthening hoops (strictly OUTSIDE outer wall: r_outer(y) = 0.30 + 0.18*(y+0.4)/0.8)
with c.region(bevel=0.0, subsurf=0):
    for gy, thick in ((-0.32, 0.055), (0.04, 0.055), (0.31, 0.065)):
        r_wall = 0.30 + 0.18 * (gy + 0.40) / 0.80
        c.ring("paint", r_wall - 0.005, r_wall + 0.022, thick, segs=16, loc=g(0, gy, 0), color=CHAR)
    for k in range(8):
        a = k * math.tau / 8.0 + math.pi / 8.0
        nx, nz = math.cos(a), math.sin(a)
        c.paint(c.bolt(g(nx * 0.478, 0.31, nz * 0.478), g(nx, 0, nz),
                       r=0.016, h=0.014, segs=5, slot="paint"), "paint", DARK_IRON)

# External spring-release paddle, mounting rail, pivot drum, and hazard latch knob on +X
c.box("paint", (0.048, 0.11, 0.42), loc=g(0.418, -0.02, 0.02), color=CHAR)
for y in (-0.16, -0.06, 0.04, 0.14):
    c.box("paint", (0.058, 0.14, 0.04), loc=g(0.428, y, 0.02), color=DARK_IRON)
c.box("paint", (0.045, 0.095, 0.52), loc=g(0.462, 0.06, -0.04), color=WORN)
c.cyl("paint", 0.058, 0.058, 0.075, segs=10, loc=g(0.448, -0.15, -0.04), rot=(0, HALF_PI, 0), color=CHAR)
c.cyl("paint", 0.028, 0.028, 0.095, segs=6, loc=g(0.448, -0.15, -0.04), rot=(0, HALF_PI, 0), color=BRASS)
c.box("paint", (0.04, 0.085, 0.085), loc=g(0.465, 0.27, -0.04), color=HAZ)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
cup = c.to_object(parent=root)
bpy.context.view_layer.update()

tris = common.tri_total(root)
surfaces = len(body.data.materials) + len(cup.data.materials)
print("TRIS", tris, "SURFACES", surfaces, "CUP_MOUTH_R", 0.48, "CUP_BASE_R", 0.30,
      "CUP_HEIGHT", 0.80, "BODY_TRIS", common.tris(body), "CUP_TRIS", common.tris(cup))
if tris > 3600 or surfaces > 3:
    raise SystemExit("C22 budget exceeded")
for obj, offset in ((body, Vector(g(0, 0, 0))), (cup, Vector(g(0, 1.6, -0.3)))):
    for v in obj.data.vertices:
        p = v.co + offset
        if math.hypot(p.x, p.y) > 0.8001:
            raise SystemExit("C22 carried collider footprint exceeded")

opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_catch_trap.glb"))
