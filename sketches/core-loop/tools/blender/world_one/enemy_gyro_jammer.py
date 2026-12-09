import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common
import crew
import polish
from common import Part

common.reset()
# Crisp chamfered dieselpunk geometry + 24-ray AO (edge=0.0 prevents live Vulkan UV2 cream washout).
polish.enable(detail=1, subsurf=0, bevel=0.011, bevel_angle=65.0, sharp_angle=65.0, edge=0.0, ao_strength=0.48)
root = common.empty("GyroJammer")

CHAR = "charcoal"
SLATE = "495458"
PLATE = common.mix("oxide", "charcoal", 0.16)
PLATE_HI = common.mix("oxide", "bone", 0.12)
IRON = common.mix("charcoal", "oxide", 0.26)
WORN = common.mix("charcoal", "bone", 0.55)
BRASS = "brass"
COPPER = "copper"
PIVOT = (0, 2.6, -0.2)
CENTER = (0, 3.55, -0.2)


def g(x, y, z):
    return (x, -z, y)


b = Part("GyroBody")
b.subsurf = 0
b.bevel = 0.011

# Core iron-oxide barrel body (strictly within radial <= 0.79, Godot y >= -1.10)
b.cyl("fleet_paint", 0.53, 0.61, 0.98, segs=12, loc=g(0, -0.58, 0))
b.cyl("fleet_paint", 0.61, 0.50, 0.80, segs=12, loc=g(0, 0.30, -0.04))
# Current-meter cup-rotor head shifted slightly forward (+0.05) to clear mast struts;
# tone pale bone cup faces to weathered brass-tan so they never blow out bright white in live Vulkan!
before_head = set(b.bm.faces)
crew.current_meter_head(b, g(0, 1.02, 0.18), 0.30)
col_layer = b.bm.loops.layers.color.get("Col")
if col_layer is not None:
    cup_tint = common.rgba(common.mix("brass", "bone", 0.32))
    for f in b.bm.faces:
        if f not in before_head:
            c0 = f.loops[0][col_layer]
            if c0[0] > 0.68 and c0[1] > 0.62 and c0[2] > 0.45:
                for lp in f.loops:
                    lp[col_layer] = cup_tint

# Heavy base boot collar, waist iron belt, upper yoke collar & front brass badge
b.cyl("paint", 0.56, 0.54, 0.10, segs=12, loc=g(0, -1.04, 0), color=CHAR)
b.cyl("paint", 0.635, 0.635, 0.11, segs=12, loc=g(0, -0.06, 0), color=CHAR)
b.cyl("paint", 0.52, 0.49, 0.08, segs=12, loc=g(0, 0.72, -0.04), color=IRON)
b.box("paint", (0.30, 0.08, 0.22), loc=g(0, 0.27, 0.56), color=CHAR)
b.box("paint", (0.24, 0.05, 0.16), loc=g(0, 0.27, 0.59), color=BRASS)

# Layered cheek/shoulder armor shields, worn highlight lips, cleanly seated outer brace arms & vertical hull ribs
for s in (-1, 1):
    b.box("paint", (0.09, 0.48, 0.44), loc=g(s * 0.59, 0.27, -0.03), color=PLATE)
    b.box("paint", (0.10, 0.40, 0.06), loc=g(s * 0.595, 0.49, -0.03), color=WORN)
    b.box("paint", (0.10, 0.40, 0.05), loc=g(s * 0.595, 0.06, -0.03), color=CHAR)
    # Front shoulder brace seated cleanly outside barrel contour (zero grazing tear!)
    b.rod("paint", g(s * 0.44, 0.60, 0.28), g(s * 0.38, 0.32, 0.52), 0.065, segs=6, color=IRON)
    b.cyl("paint", 0.09, 0.09, 0.10, segs=8, loc=g(s * 0.44, 0.60, 0.28), rot=(0, math.pi / 2, 0), color=CHAR)
    b.cyl("paint", 0.08, 0.08, 0.09, segs=8, loc=g(s * 0.38, 0.32, 0.52), rot=(math.pi / 2, 0, 0), color=CHAR)
    b.box("paint", (0.06, 0.06, 0.86), loc=g(s * 0.56, -0.56, 0.04), color=IRON)

# Bolted rear generator pack (kept strictly within radial <= 0.785)
b.box("paint", (0.46, 0.24, 0.58), loc=g(0, 0.25, -0.60), color=CHAR)
b.box("paint", (0.36, 0.05, 0.44), loc=g(0, 0.25, -0.71), color=SLATE)
for dz in (-0.12, 0.0, 0.12):
    b.box("paint", (0.28, 0.05, 0.045), loc=g(0, 0.25 + dz, -0.73), color=CHAR)
b.rod("paint", g(0.14, 0.52, -0.54), g(0.06, 1.05, -0.22), 0.038, segs=5, color=COPPER)
b.rod("paint", g(-0.14, 0.52, -0.54), g(-0.06, 1.05, -0.22), 0.038, segs=5, color=BRASS)

# Tall reinforced iron mast, bolted conical base collar, mid-mast tuning sleeves, guy struts & gimbal bearing hub
b.cyl("paint", 0.068, 0.062, 3.40, segs=8, loc=g(*PIVOT), color=CHAR)
b.cyl("paint", 0.18, 0.23, 0.34, segs=10, loc=g(0, 0.98, -0.20), color=PLATE)
b.cyl("paint", 0.24, 0.24, 0.07, segs=10, loc=g(0, 0.82, -0.20), color=CHAR)
for y_col in (1.52, 2.30, 2.95):
    b.cyl("paint", 0.10, 0.10, 0.12, segs=8, loc=g(0, y_col, -0.20), color=IRON if y_col != 2.30 else BRASS)
for s in (-1, 1):
    b.rod("paint", g(s * 0.42, 0.52, -0.23), g(0, 1.52, -0.20), 0.048, segs=6, color=IRON)
    b.box("paint", (0.10, 0.10, 0.12), loc=g(s * 0.42, 0.52, -0.23), color=CHAR)
# Gimbal bearing housing & brass crown finial inside the spinning hoops
b.cyl("paint", 0.115, 0.115, 0.20, segs=10, loc=g(*CENTER), color=CHAR)
b.ring("paint", 0.08, 0.14, 0.06, segs=10, loc=g(0, 3.66, -0.20), color=BRASS)
b.ring("paint", 0.08, 0.14, 0.06, segs=10, loc=g(0, 3.44, -0.20), color=BRASS)
b.cyl("paint", 0.055, 0.025, 0.18, segs=8, loc=g(0, 4.19, -0.20), color=BRASS)

with b.region(bevel=0.0, subsurf=0):
    # Crisp un-beveled rivets on waist strap, cheek shields & mast base (slot="paint" -> SURFACES == 3!)
    for k in range(8):
        a = k * math.tau / 8.0
        nx, nz = math.cos(a), math.sin(a)
        b.paint(b.bolt(g(nx * 0.635, -0.06, nz * 0.635), g(nx, 0, nz), r=0.024, h=0.02, segs=4, slot="paint"), "paint", WORN)
    for s in (-1, 1):
        for dy in (0.14, 0.40):
            b.paint(b.bolt(g(s * 0.635, dy, -0.03), g(s, 0, 0), r=0.024, h=0.02, segs=4, slot="paint"), "paint", BRASS)
    crew.cast_number(b, "paint", "11", (0, -0.474, 0.52), (0, -1, 0), 0.2)
    crew.hired(b, "paint", (0, 0.745, 0.25), (0, 1, 0), 0.08)

bmesh.ops.recalc_face_normals(b.bm, faces=b.bm.faces[:])
body = b.to_object(parent=root)

# GyroAerial: MUST keep exact 3 connected 16x4 nested torus hoops (384 tris, 64 welded verts/hoop,
# exact outer radii 0.55 / 0.43 / 0.31) per enemy_gyro_jammer_asset_test.gd!
r = Part("GyroAerial")
r.bevel = 0
r.subsurf = 0
HOOP_PAL = [
    (PLATE_HI, CHAR, WORN),     # outer weathered oxide/steel tuning ring
    (COPPER, IRON, BRASS),      # middle copper/iron gimbal ring
    (BRASS, CHAR, WORN),        # inner burnished brass oscillator ring
]
for ring, (radius, angles) in enumerate([
    (0.55, (70, 0, 20)), (0.43, (40, 0, -45)), (0.31, (100, 35, 0)),
]):
    rot = Euler(tuple(math.radians(a) for a in angles), "XYZ").to_matrix()
    rows = []
    tube = 0.035
    primary, inner_col, accent = HOOP_PAL[ring]
    for k in range(16):
        a = math.tau * k / 16
        radial = Vector((math.cos(a), 0, math.sin(a)))
        row = []
        for j in range(4):
            t = math.tau * j / 4
            local = radial * (radius - tube + tube * math.cos(t)) + Vector((0, tube * math.sin(t), 0))
            p = Vector(CENTER) + rot @ local
            row.append(r.bm.verts.new(Vector(g(*p))))
        rows.append(row)
    for k in range(16):
        for j in range(4):
            n, q = (k + 1) % 16, (j + 1) % 4
            face = r.bm.faces.new((rows[k][j], rows[n][j], rows[n][q], rows[k][q]))
            col = inner_col if j in (1, 2) else primary
            if j == 0 and k in (2 + ring, 6 + ring, 10 + ring, 14 + ring):
                col = accent
            r.paint([face], "paint", col)
bmesh.ops.recalc_face_normals(r.bm, faces=r.bm.faces[:])
aerial = r.to_object(origin=g(*PIVOT), parent=root)
bpy.context.view_layer.update()

tris = common.tri_total(root)
surfaces = len(body.data.materials) + len(aerial.data.materials)
print("TRIS", tris, "BODY", common.tris(body), "HOOPS", common.tris(aerial), "SURFACES", surfaces)
if tris > 5000 or surfaces > 3 or common.tris(aerial) != 384:
    raise SystemExit("C19 limits exceeded")
opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_gyro_jammer.glb"))
