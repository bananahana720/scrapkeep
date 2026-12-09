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
# Explicit chamfers + 24-ray AO (edge=0.0 avoids UV2 edge_lift cream washout in live Vulkan).
polish.enable(detail=1, subsurf=0, bevel=0.0, sharp_angle=65.0, edge=0.0, ao_strength=0.48)
root = common.empty("Deflector")

GROUND = -1.1
CEN_Z = 0.2
CEN_Y = -1.30
RIM_Y = -1.65
RIM_OUT = 1.95
RIM_TUBE = 0.09
SECTORS = 16
RINGS = (0.45, 0.95, 1.40, 1.86)
SKIN = 0.14
DOWN = 0.64
CHAR = "charcoal"
SLATE = "4b555a"
SLATE_DARK = "343d42"
WORN = common.mix("charcoal", "bone", 0.55)
PLATE_DEEP = common.mix("oxide", "charcoal", 0.30)
PLATE = common.mix("oxide", "charcoal", 0.14)
PLATE_HI = common.mix("oxide", "bone", 0.06)
PLATE_WARM = common.mix("oxide", "amber", 0.10)
IRON = common.mix("charcoal", "oxide", 0.24)
BRASS = "brass"
HALF_PI = math.pi / 2


def shade(c):
    c = common.srgb(c) if isinstance(c, str) else c
    ch = common.srgb("charcoal")
    return tuple(c[i] + (ch[i] - c[i]) * 0.05 for i in range(3))


def dish_xz(r, a):
    s = math.sin(a)
    return r * math.cos(a), CEN_Z + r * s * (DOWN if s < 0 else 1.0)


def face_y(r):
    return CEN_Y + (RIM_Y - CEN_Y) * (r / RIM_OUT) ** 2


# DeflectorBody: compact riveted Fleet crew barrel braced behind the shield dish.
# All fleet_paint vertices stay inside Godot z < 0.9 (Blender y > -0.9) and y < 1.6 (Blender z < 1.6).
b = Part("DeflectorBody")
b.subsurf = 0
b.bevel = 0.0

with b.region(bevel=0.012, subsurf=0):
    b.cyl("fleet_paint", 0.61, 0.72, 1.00, segs=12, loc=(0, 0, -0.60))
    b.cyl("fleet_paint", 0.71, 0.58, 0.88, segs=12, loc=(0, 0, 0.42))
    b.cyl("paint", 0.65, 0.63, 0.11, segs=12, loc=(0, 0, -1.045), color=CHAR)
    b.cyl("paint", 0.745, 0.745, 0.14, segs=12, loc=(0, 0, -0.06), color=CHAR)
    b.cyl("paint", 0.62, 0.59, 0.09, segs=12, loc=(0, 0, 0.84), color=IRON)
    b.box("paint", (0.58, 0.24, 0.64), loc=(0, 0.72, 0.28), color=CHAR)
    b.box("paint", (0.48, 0.06, 0.50), loc=(0, 0.85, 0.28), color=SLATE)
    b.box("paint", (0.28, 0.05, 0.18), loc=(0, 0.865, 0.32), color=BRASS)

# Jet-deflector elbow nozzle head (fleet_paint stays <= z 1.55)
crew.jet_deflector_head(b, (0, -0.05, 1.08), 0.34)

with b.region(bevel=0.0, subsurf=0):
    # Vertical seam straps, armored side flank guards & generator pressure conduits
    for k in range(6):
        a = math.radians(30 + 60 * k)
        rx, ry = 0.66 * math.cos(a), 0.66 * math.sin(a)
        b.box("paint", (0.06, 0.05, 0.88), loc=(rx, ry, -0.56), rot=(0, 0, a), color=IRON)
    for s in (-1, 1):
        # Rear-flank armored guards placed cleanly aft (y=0.30) so "09" & "HIRED" stencils at y=-0.199 stay 100% clear!
        b.box("paint", (0.09, 0.24, 0.50), loc=(s * 0.66, 0.30, 0.34), color=IRON)
        b.box("paint", (0.10, 0.20, 0.06), loc=(s * 0.67, 0.30, 0.58), color=CHAR)
        b.cyl("paint", 0.06, 0.06, 0.52, segs=6, loc=(s * 0.26, 0.76, 0.30), color=IRON)
    b.cyl("paint", 0.07, 0.07, 0.28, segs=8, loc=(0, 0.74, 0.68), color=IRON)
    # Waist belt & rear backpack corner rivets (strictly slot="paint" so SURFACES stays == 3!)
    for k in range(8):
        a = k * math.tau / 8.0
        nx, ny = math.cos(a), math.sin(a)
        b.paint(b.bolt((nx * 0.74, ny * 0.74, -0.05), (nx, ny, 0), r=0.032, h=0.025, segs=4, slot="paint"), "paint", WORN)
    for s in (-1, 1):
        for dz in (-0.18, 0.18):
            b.paint(b.bolt((s * 0.21, 0.87, 0.28 + dz), (0, 1, 0), r=0.026, h=0.02, segs=4, slot="paint"), "paint", BRASS)
    crew.cast_number(b, "paint", "09", (0.613, -0.199, 0.35), (0.951, -0.309, 0), 0.2)
    crew.hired(b, "paint", (-0.613, -0.199, 0.35), (-0.951, -0.309, 0), 0.1)

bmesh.ops.recalc_face_normals(b.bm, faces=b.bm.faces[:])
body = b.to_object(parent=root)

# DishWall: monumental segmented iron-oxide parabolic shield dish with riveted petals,
# heavy steel tubular bumper rim with flush radial iron clamp straps, bolted hub & rear X-truss.
w = Part("DishWall")
w.subsurf = 0
w.bevel = 0.0
bm = w.bm

step = 2 * math.pi / SECTORS
centre_f = bm.verts.new(Vector((0.0, CEN_Y, CEN_Z)))
centre_b = bm.verts.new(Vector((0.0, CEN_Y + SKIN, CEN_Z)))
front = [[bm.verts.new(Vector((dish_xz(r, k * step)[0], face_y(r), dish_xz(r, k * step)[1]))) for k in range(SECTORS)] for r in RINGS]
back = [[bm.verts.new(Vector((dish_xz(r, k * step)[0], face_y(r) + SKIN, dish_xz(r, k * step)[1]))) for k in range(SECTORS)] for r in RINGS]
BAND = [CHAR, PLATE_DEEP, PLATE, PLATE_WARM]
for k in range(SECTORS):
    n = (k + 1) % SECTORS
    w.paint([bm.faces.new((centre_f, front[0][n], front[0][k]))], "paint", SLATE_DARK)
    w.paint([bm.faces.new((centre_b, back[0][k], back[0][n]))], "paint", CHAR)
    for j in range(len(RINGS) - 1):
        # Uniform weathered rust-oxide concentric bands (subtle 5% organic panel variation, ZERO checkerboard!)
        col = BAND[j + 1] if k % 2 == 0 else shade(BAND[j + 1])
        w.paint([bm.faces.new((front[j][k], front[j][n], front[j + 1][n], front[j + 1][k]))], "paint", col)
        # Uniform weathered dark-slate dish back (ZERO dartboard checkerboard!)
        w.paint([bm.faces.new((back[j][n], back[j][k], back[j + 1][k], back[j + 1][n]))], "paint", SLATE_DARK if j < 2 else CHAR)
    w.paint([bm.faces.new((front[-1][k], front[-1][n], back[-1][n], back[-1][k]))], "paint", CHAR)

# Continuous weathered dark-steel tubular bumper rim reaching exact RIM_OUT = 1.95 m (ZERO alternating stripes!)
SECT = 6
rim_rows = []
for k in range(SECTORS):
    a = k * step
    px, pz = dish_xz(RIM_OUT - RIM_TUBE, a)
    u = Vector((px, 0.0, pz - CEN_Z)).normalized()
    cy = RIM_Y + SKIN * 0.4
    row = []
    for i in range(SECT):
        t = 2 * math.pi * i / SECT
        row.append(bm.verts.new(Vector((px, cy, pz)) + u * (RIM_TUBE * math.cos(t)) + Vector((0, RIM_TUBE * 1.15 * math.sin(t), 0))))
    rim_rows.append(row)
for k in range(SECTORS):
    n = (k + 1) % SECTORS
    for i in range(SECT):
        j = (i + 1) % SECT
        w.paint([bm.faces.new((rim_rows[k][i], rim_rows[n][i], rim_rows[n][j], rim_rows[k][j]))], "paint", SLATE)

# Flush radial iron clamp bands + 8 bold dark-iron radial structural dish seam ribs (matching NB3!) + concentric rivets
for k in range(0, SECTORS, 2):
    a = k * step
    px, pz = dish_xz(RIM_OUT - RIM_TUBE - 0.012, a)
    cy = RIM_Y + SKIN * 0.4
    tangent_angle = math.atan2(pz - CEN_Z, px)
    w.box("paint", (0.165, 0.22, 0.085), loc=(px, cy, pz), rot=(0, -tangent_angle, 0), color=CHAR)
    # Crisp dark-iron radial seam rib dividing the front oxide petals cleanly from hub to rim!
    ix, iz = dish_xz(0.46, a)
    rx, rz = dish_xz(1.82, a)
    w.rod("paint", (ix, face_y(0.46) - 0.012, iz), (rx, face_y(1.82) - 0.012, rz), 0.028, segs=4, color=CHAR)
    mx, mz = dish_xz(1.18, a + step * 0.5)
    my = face_y(1.18) - 0.015
    w.paint(w.bolt((mx, my, mz), (0, -1, 0), r=0.040, h=0.028, segs=4, slot="paint"), "paint", WORN)
    ox, oz = dish_xz(1.62, a + step * 0.5)
    oy = face_y(1.62) - 0.015
    w.paint(w.bolt((ox, oy, oz), (0, -1, 0), r=0.038, h=0.026, segs=4, slot="paint"), "paint", CHAR)

# Raised dark-iron front hub boss collar + brass hub cap + 8 brass hub bolts
w.ring("paint", 0.34, 0.48, 0.08, segs=12, loc=(0, CEN_Y - 0.025, CEN_Z), rot=(HALF_PI, 0, 0), color=CHAR)
w.cyl("paint", 0.22, 0.18, 0.09, segs=10, loc=(0, CEN_Y - 0.045, CEN_Z), rot=(HALF_PI, 0, 0), color=SLATE)
w.cyl("paint", 0.10, 0.08, 0.11, segs=8, loc=(0, CEN_Y - 0.055, CEN_Z), rot=(HALF_PI, 0, 0), color=BRASS)
for k in range(8):
    a = k * math.tau / 8.0
    hx, hz = dish_xz(0.41, a)
    w.paint(w.bolt((hx, CEN_Y - 0.06, hz), (0, -1, 0), r=0.036, h=0.028, segs=4, slot="paint"), "paint", BRASS)

# Rear structural mount drum, bolted cross-braces, diagonal X-ribs & twin heavy mounting struts
by = CEN_Y + SKIN
w.cyl("paint", 0.36, 0.30, 0.30, segs=10, loc=(0, by + 0.15, CEN_Z), rot=(HALF_PI, 0, 0), color=CHAR)
w.ring("paint", 0.26, 0.39, 0.07, segs=10, loc=(0, by + 0.04, CEN_Z), rot=(HALF_PI, 0, 0), color=IRON)
w.box("paint", (0.18, 0.11, 2.05), loc=(0, by + 0.06, CEN_Z + 0.12), color=IRON)
w.box("paint", (2.85, 0.11, 0.18), loc=(0, by + 0.06, CEN_Z), color=IRON)
for s in (-1, 1):
    w.rod("paint", (s * 0.22, by + 0.07, CEN_Z + 0.12), (s * 1.15, face_y(1.55) + SKIN + 0.03, CEN_Z + 0.98), 0.065, segs=5, color=SLATE)
    w.rod("paint", (s * 0.22, by + 0.07, CEN_Z - 0.10), (s * 1.10, face_y(1.45) + SKIN + 0.03, CEN_Z - 0.62), 0.065, segs=5, color=SLATE)
    w.rod("paint", (s * 0.50, -0.32, 0.54), (s * 0.26, by + 0.18, CEN_Z + 0.05), 0.095, segs=6, color=IRON)
    w.rod("paint", (s * 0.26, by + 0.18, CEN_Z + 0.05), (s * 0.26, by + 0.34, CEN_Z + 0.05), 0.115, segs=6, color=CHAR)
    w.rod("paint", (s * 0.44, -0.35, -0.05), (s * 0.24, by + 0.14, CEN_Z - 0.18), 0.070, segs=6, color=SLATE)

bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
wall = w.to_object(origin=(0, CEN_Y, CEN_Z), parent=root)
bpy.context.view_layer.update()

tris = common.tri_total(root)
points = [obj.matrix_world @ v.co for obj in (body, wall) for v in obj.data.vertices]
xs = [v.x for v in points]
ys = [v.y for v in points]
zs = [v.z for v in points]
surfaces = len(body.data.materials) + len(wall.data.materials)
print("TRIS", tris, "BODY", common.tris(body), "WALL", common.tris(wall), "SURFACES", surfaces,
      "BODY_X", round(min(xs), 3), round(max(xs), 3),
      "BODY_Y", round(min(ys), 3), round(max(ys), 3), "BODY_Z", round(min(zs), 3), round(max(zs), 3))
if tris > 3200 or tris < 2670 or surfaces > 3 or max(abs(x) for x in xs) > 1.951 or min(ys) < -1.75 or max(ys) > 0.9 \
        or min(zs) < GROUND - 0.001 or max(zs) > 2.3:
    raise SystemExit("C17 limits exceeded")

opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_deflector.glb"))
