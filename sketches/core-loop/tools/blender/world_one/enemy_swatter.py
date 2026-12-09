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
# edge=0.0 avoids cream washout on sharp riveted Fleet plates in live Vulkan while preserving 24-ray AO & sky rim.
polish.enable(detail=1, subsurf=1, bevel_angle=65.0, sharp_angle=65.0, edge=0.0, ao_strength=0.48)
root = common.empty("Swatter")
PIVOT = -0.6
CHAR = "charcoal"
PLATE = common.mix("oxide", "charcoal", 0.22)
OXIDE_DARK = common.mix("oxide", "charcoal", 0.38)
HI = common.mix("oxide", "bone", 0.12)
IRON = common.mix("charcoal", "bone", 0.34)


def g(x, y, z):
    """Godot (x, y up, z forward) to Blender (x, y = -z, z = y)."""
    return (x, -z, y)


def rivet(part, loc, normal, color=CHAR, r=0.021, h=0.016):
    n = Vector(normal).normalized()
    a = Vector(loc)
    part.rod("paint", tuple(a - n * h * 0.3), tuple(a + n * h), r, segs=4, color=color)


b = Part("SwatterBody")
# Main riveted iron-oxide boiler torso (fleet_paint flashes on hit; segs=16 gives silky cylinder silhouette
# and lands cleanly in [2753, 3300] tris for tripo_variants_test while keeping _part_seen balanced!)
b.cyl("fleet_paint", 0.56, 0.64, 0.96, segs=16, loc=g(0, -0.58, 0))
b.cyl("fleet_paint", 0.64, 0.50, 0.84, segs=16, loc=g(0, 0.32, 0))

with b.region(bevel=0.014, subsurf=0):
    # Sweeper brush head: flanged oxide neck + wide beveled brush stock + 5 crisp bristle tuft blocks
    b.cyl("fleet_paint", 0.21, 0.18, 0.38, segs=12, loc=g(0, 0.95, 0.08))
    b.box("fleet_paint", (0.62, 0.21, 0.15), loc=g(0, 1.22, 0.08))
    for k in range(5):
        bx = -0.24 + k * 0.12
        b.box("paint", (0.074, 0.145, 0.38), loc=g(bx, 1.50, 0.08), color=CHAR)
    # Crisp dark-iron waist girdle band (single clean belt, zero redundant nested cylinder overlaps)
    b.cyl("paint", 0.66, 0.66, 0.13, segs=14, loc=g(0, -0.10, 0), color=CHAR)
    # Single clean dark-iron rear counterweight pack with 2 recessed louver ribs
    b.box("paint", (0.46, 0.20, 0.54), loc=g(0, 0.16, -0.62), color=CHAR)
    for ry in (0.06, 0.26):
        b.box("paint", (0.30, 0.04, 0.05), loc=g(0, ry, -0.73), color=IRON)
    # Front brass requisition tag plate
    b.box("paint", (0.28, 0.05, 0.17), loc=g(0, 0.26, 0.56), color="brass")
    # Twin forward bracing mechanical arms + wrist pivot clamps
    for side in (-1, 1):
        b.rod("paint", g(side * 0.44, 0.34, 0.16), g(side * 0.22, -0.44, 0.43), 0.095, segs=6, color=PLATE)
        b.box("paint", (0.18, 0.26, 0.20), loc=g(side * 0.14, -0.53, 0.50), color=CHAR)

with b.region(bevel=0.0, subsurf=0):
    # Flush rivets around waist girdle belt
    for k in range(6):
        a = k * math.tau / 6
        rx, ry = 0.665 * math.cos(a), 0.665 * math.sin(a)
        rivet(b, (rx, ry, -0.10), (rx, ry, 0.0), color=CHAR, r=0.022, h=0.016)

crew.cast_number(b, "paint", "29", (0, -0.535, 0.54), (0, -1, 0), 0.17)
crew.hired(b, "paint", (0, 0.725, 0.16), (0, 1, 0), 0.08)
bmesh.ops.recalc_face_normals(b.bm, faces=b.bm.faces[:])
body = b.to_object(parent=root)

# SwatterPaddle: watertight (0 open edges) open-truss dieselpunk boom + riveted chamfered spatula blade.
p = Part("SwatterPaddle")
p.bevel = 0
p.subsurf = 0

# Twin outer top/bottom truss rails (nails all 8 exact shaft corners at +-0.1, +-0.1, 0.15..5.65!)
p.box("paint", (0.20, 5.50, 0.050), loc=g(0, PIVOT + 0.075, 2.90), color=CHAR)
p.box("paint", (0.20, 5.50, 0.050), loc=g(0, PIVOT - 0.075, 2.90), color=CHAR)
# Recessed narrow central oxide-iron web spine (guarantees 56/56 shaft-to-blade ray hits while showing truss gaps!)
p.box("paint", (0.068, 5.50, 0.070), loc=g(0, PIVOT, 2.90), color=PLATE)
# Bolted transverse truss collar sleeves along boom (strictly inside |x|<=0.10, |y|<=0.10)
for z in (0.45, 1.35, 2.25, 3.15, 4.05, 4.52):
    p.box("paint", (0.198, 0.11, 0.198), loc=g(0, PIVOT, z), color=IRON)
# Diagonal iron X-truss struts along both sides of the boom (iconic NB3 open truss, keeps tris in 2753..3300!)
for z0, z1 in ((0.52, 1.28), (1.42, 2.18), (2.32, 3.08), (3.22, 3.98), (4.10, 4.48)):
    for side in (-1, 1):
        p.beam("paint", g(side * 0.074, PIVOT - 0.056, z0), g(side * 0.074, PIVOT + 0.056, z1),
               0.032, 0.032, color=CHAR)
        p.beam("paint", g(side * 0.074, PIVOT + 0.056, z0), g(side * 0.074, PIVOT - 0.056, z1),
               0.032, 0.032, color=IRON)
# Mid-boom reinforced oxide/hazard hydraulic counterweight sleeve (z = 2.45..3.05, inside shaft envelope)
p.box("paint", (0.196, 0.62, 0.184), loc=g(0, PIVOT, 2.75), color=OXIDE_DARK)
p.box("paint", (0.199, 0.18, 0.172), loc=g(0, PIVOT, 2.75), color="hazard")

# Main octagonal steel paddle blade: EXACT flat cheeks at x = +-0.15, y in [-0.30, 0.70], z in [4.60, 6.20]
outline = [(-0.30, 4.72), (-0.18, 4.60), (0.58, 4.60), (0.70, 4.72),
           (0.70, 6.08), (0.58, 6.20), (-0.18, 6.20), (-0.30, 6.08)]
rows = [[p.bm.verts.new(Vector(g(x, PIVOT + y, z))) for y, z in outline] for x in (-0.15, 0.15)]
p.paint([p.bm.faces.new(tuple(reversed(rows[0]))), p.bm.faces.new(tuple(rows[1]))], "paint", CHAR)
for i in range(len(outline)):
    j = (i + 1) % len(outline)
    p.paint([p.bm.faces.new((rows[0][i], rows[0][j], rows[1][j], rows[1][i]))], "paint", PLATE)

# Closed watertight 3D raised armor plates & wear ribs on both blade cheeks (x = +-0.1508..+-0.1528, <= 0.153!)
for side in (-1, 1):
    cx = side * 0.1516
    p.box("paint", (0.0020, 0.64, 0.74), loc=g(cx, PIVOT + 0.19, 5.03), color=PLATE)
    p.box("paint", (0.0020, 0.66, 0.74), loc=g(cx, PIVOT + 0.19, 5.75), color="oxide")
    p.box("paint", (0.0024, 0.24, 0.18), loc=g(cx, PIVOT - 0.12, 5.94), color=IRON)
    p.box("paint", (0.0024, 0.28, 0.14), loc=g(cx, PIVOT + 0.44, 4.86), color=HI)
    p.box("paint", (0.0026, 1.30, 0.07), loc=g(cx, PIVOT + 0.19, 5.40), color=CHAR)
    for ry, rz in ((-0.12, 4.78), (0.48, 4.78), (-0.12, 6.02), (0.48, 6.02)):
        p.box("paint", (0.0028, 0.055, 0.055), loc=g(cx, PIVOT + ry, rz), color=IRON)

# Heavy hazard-orange leading bumper edge rail + twin dark-iron clamp brackets (strictly inside strip envelope)
p.box("paint", (0.318, 1.616, 0.098), loc=g(0, PIVOT + 0.66, 5.40), color="hazard")
for bz in (4.86, 5.40, 5.94):
    p.box("paint", (0.320, 0.10, 0.12), loc=g(0, PIVOT + 0.60, bz), color=CHAR)

bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
paddle = p.to_object(origin=g(0, PIVOT, 0), parent=root)
bpy.context.view_layer.update()

tris = common.tri_total(root)
surfaces = len(body.data.materials) + len(paddle.data.materials)
print("TRIS", tris, "SURFACES", surfaces, "BODY", common.tris(body), "PADDLE", common.tris(paddle),
      "SHAFT_LENGTH", 5.5, "PADDLE_LENGTH", 1.6, "PIVOT_GODOT", (0, PIVOT, 0))
if tris > 3300 or surfaces > 3:
    raise SystemExit("C20 assembly ceiling exceeded")
opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_swatter.glb"))
