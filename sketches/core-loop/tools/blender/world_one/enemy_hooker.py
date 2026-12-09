import math
import os
import sys

import bpy

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common
import crew
import polish
from common import Part

common.reset()
polish.enable(detail=1, subsurf=1, bevel_angle=65.0, sharp_angle=65.0)
root = common.empty("Hooker")

GROUND = -1.1
POST_X = 0.9
HEAD_Z = 3.1
PIVOT = (POST_X, 0.0, HEAD_Z)
CHAR = "charcoal"
WORN = common.mix("charcoal", "bone", 0.18)
IRON = common.mix("charcoal", "oxide", 0.28)
ROPE = common.mix("bone", "sandstone", 0.42)
HAZ = "hazard"
BRASS = "brass"
HALF_PI = math.pi / 2

b = Part("HookerBody")
# Riveted dieselpunk boiler-drum chassis (fleet_paint oxide) + bollard cap
b.cyl("fleet_paint", 0.68, 0.80, 1.08, segs=12, loc=(0, 0, -0.52))
b.cyl("fleet_paint", 0.80, 0.70, 1.08, segs=12, loc=(0, 0, 0.56))
crew.bollard_head(b, (0, 0, 1.30), 0.38)

# Crisp hard-surface dieselpunk trim: iron barrel hoops, rope coils, crane mast, winch, yoke, anchor crown
with b.region(bevel=0.014, subsurf=0):
    # Heavy cast-iron base skirt flange & three riveted iron barrel hoops
    b.cyl("paint", 0.76, 0.72, 0.12, segs=14, loc=(0, 0, GROUND + 0.06), color=CHAR)
    b.cyl("paint", 0.82, 0.82, 0.11, segs=14, loc=(0, 0, 0.06), color=CHAR)
    b.cyl("paint", 0.75, 0.75, 0.09, segs=14, loc=(0, 0, -0.78), color=IRON)
    b.cyl("paint", 0.74, 0.74, 0.09, segs=14, loc=(0, 0, 0.92), color=IRON)
    # Coiled mooring rope around the bollard neck (warm bone/sandstone, matches NB3 turnaround)
    for rz in (1.14, 1.24, 1.34):
        b.ring("paint", 0.34, 0.45, 0.085, segs=14, loc=(0, 0, rz), color=ROPE)
    # Beveled brass nameplate & iron mounting frame on front (-Y)
    b.box("paint", (0.44, 0.07, 0.30), loc=(0, -0.78, 0.30), color=CHAR)
    b.box("paint", (0.36, 0.07, 0.23), loc=(0, -0.81, 0.30), color=BRASS)
    # Heavy welded side bridge coupling the boiler drum to the crane mast
    b.box("paint", (0.56, 0.32, 0.24), loc=(0.58, 0.0, 0.86), color=IRON)
    b.box("paint", (0.52, 0.28, 0.22), loc=(0.58, 0.0, -0.52), color=IRON)
    b.beam("paint", (0.48, 0.28, -0.52), (POST_X - 0.04, 0.10, 0.86), 0.10, 0.10, color=CHAR)
    b.beam("paint", (0.48, -0.28, -0.52), (POST_X - 0.04, -0.10, 0.86), 0.10, 0.10, color=CHAR)

    # Vertical crane mast: bolted cast-iron baseplate, gusset struts, stepped mast + iron collar rings
    b.box("paint", (0.98, 0.98, 0.12), loc=(POST_X, 0, GROUND + 0.06), color=WORN)
    b.cyl("paint", 0.22, 0.13, 4.18, segs=10, loc=(POST_X, 0, HEAD_Z - 2.09), color=CHAR)
    for cz, cr in ((-0.75, 0.25), (1.15, 0.21), (2.25, 0.18)):
        b.cyl("paint", cr, cr, 0.14, segs=10, loc=(POST_X, 0, cz), color=IRON)
    # Four diagonal base gusset struts anchoring the mast
    for sy in (-1, 1):
        b.rod("paint", (POST_X, sy * 0.42, GROUND + 0.10), (POST_X, 0, GROUND + 1.48), 0.055, segs=6, color=IRON)
    b.rod("paint", (POST_X + 0.42, 0.0, GROUND + 0.10), (POST_X, 0, GROUND + 1.42), 0.055, segs=6, color=IRON)

    # Side-mounted cable winch drum with spoked flanges, axle hub, gear box & crank handle
    b.cyl("paint", 0.34, 0.34, 0.34, segs=14, loc=(POST_X, 0, 0.46), rot=(HALF_PI, 0, 0), color=WORN)
    b.cyl("paint", 0.36, 0.36, 0.24, segs=14, loc=(POST_X, 0, 0.46), rot=(HALF_PI, 0, 0), color=ROPE)
    for sy in (-1, 1):
        b.cyl("paint", 0.44, 0.44, 0.06, segs=14, loc=(POST_X, sy * 0.20, 0.46), rot=(HALF_PI, 0, 0), color=IRON)
        b.cyl("paint", 0.14, 0.14, 0.10, segs=8, loc=(POST_X, sy * 0.24, 0.46), rot=(HALF_PI, 0, 0), color=CHAR)
    # Winch hand-crank arm on +Y side
    b.box("paint", (0.28, 0.06, 0.08), loc=(POST_X + 0.10, 0.30, 0.46), color=BRASS)
    b.cyl("paint", 0.045, 0.045, 0.16, segs=6, loc=(POST_X + 0.22, 0.38, 0.46), rot=(HALF_PI, 0, 0), color=CHAR)

    # Top harpoon launcher cradle & breech block
    for sx in (-1, 1):
        b.box("paint", (0.07, 1.04, 0.18), loc=(POST_X + sx * 0.15, -0.24, HEAD_Z - 0.16), color=IRON)
        b.box("paint", (0.10, 0.22, 0.12), loc=(POST_X + sx * 0.15, -0.66, HEAD_Z - 0.04), color=CHAR)
    b.box("paint", (0.44, 0.32, 0.30), loc=(POST_X, 0.06, HEAD_Z - 0.02), color=WORN)
    # Heavy horned mooring-anchor crown & rigging pulley ring
    b.box("paint", (1.28, 0.16, 0.16), loc=(POST_X, 0, HEAD_Z + 0.42), color=CHAR)
    for sx in (-1, 1):
        b.rod("paint", (POST_X + sx * 0.02, 0, HEAD_Z + 0.02), (POST_X + sx * 0.58, 0, HEAD_Z + 0.42), 0.08, segs=6, color=CHAR)
        b.rod("paint", (POST_X + sx * 0.58, 0, HEAD_Z + 0.42), (POST_X + sx * 0.64, 0, HEAD_Z + 0.80), 0.08, segs=6,
              color=CHAR, r2=0.025)
        b.box("paint", (0.14, 0.20, 0.14), loc=(POST_X + sx * 0.56, 0, HEAD_Z + 0.42), color=IRON)
    b.ring("paint", 0.13, 0.23, 0.11, segs=12, loc=(POST_X, 0, HEAD_Z + 0.64), rot=(HALF_PI, 0, 0), color=IRON)
    b.cyl("paint", 0.055, 0.055, 0.22, segs=6, loc=(POST_X, 0, HEAD_Z + 0.46), rot=(HALF_PI, 0, 0), color=BRASS)

with b.region(bevel=0.0, subsurf=0):
    # Barrel hoop rivets, baseplate anchor bolts, and nameplate rivets
    for k in range(8):
        ang = k * math.tau / 8.0
        nx, ny = math.cos(ang), math.sin(ang)
        b.paint(b.bolt((nx * 0.82, ny * 0.82, 0.06), (nx, ny, 0.0), r=0.026, h=0.024, segs=5, slot="paint"), "paint", IRON)
    for sx in (-0.38, 0.38):
        for sy in (-0.38, 0.38):
            b.paint(b.bolt((POST_X + sx, sy, GROUND + 0.12), (0, 0, 1), r=0.04, h=0.035, segs=6, slot="paint"), "paint", CHAR)
    for sx in (-0.15, 0.15):
        for sz in (0.21, 0.39):
            b.paint(b.bolt((sx, -0.84, sz), (0, -1, 0), r=0.018, h=0.018, segs=5, slot="paint"), "paint", CHAR)
    crew.cast_number(b, "paint", "12", (0, -0.715, 0.74), (0, -1, 0), 0.26)
    crew.hired(b, "paint", (0, 0.745, -0.3), (0, 1, 0), 0.11)

body = b.to_object(parent=root)

# Barbed mechanical harpoon spear (rest Y strictly inside [-2.35, 0.65] for Godot warn/live tests)
pivot = common.empty("HookerHarpoon", PIVOT, root)
h = Part("HookerHarpoonMesh")
h.subsurf = 0
h.bevel = 0.008
px, py, pz = PIVOT
h.rod("paint", (px, py + 0.54, pz), (px, py - 1.72, pz), 0.075, segs=8, color=CHAR)
# Collar stop rings along harpoon shaft
for sy in (0.36, -0.58, -1.56):
    h.cyl("paint", 0.11, 0.11, 0.09, segs=8, loc=(px, py + sy, pz), rot=(HALF_PI, 0, 0), color=IRON)
# Sharp faceted harpoon arrowhead + socket collar + 4 swept-back barb fins
h.rod("paint", (px, py - 1.70, pz), (px, py - 2.34, pz), 0.20, segs=8, color=HAZ, r2=0.0)
h.cyl("paint", 0.16, 0.14, 0.14, segs=8, loc=(px, py - 1.70, pz), rot=(HALF_PI, 0, 0), color=IRON)
for roll in (0.0, HALF_PI):
    h.box("paint", (0.44, 0.24, 0.055), loc=(px, py - 1.84, pz), rot=(0, roll, 0), color=HAZ)
    h.box("paint", (0.32, 0.14, 0.07), loc=(px, py - 1.72, pz), rot=(0, roll, 0), color=IRON)
# Rear lanyard shackle eye (max Y <= 0.65)
h.ring("paint", 0.06, 0.13, 0.08, segs=10, loc=(px, py + 0.58, pz), rot=(HALF_PI, 0, 0), color=IRON)
harpoon = h.to_object(origin=PIVOT, parent=pivot)
bpy.context.view_layer.update()

tris = common.tri_total(root)
xs = [v.co.x for v in body.data.vertices]
ys = [v.co.y for v in body.data.vertices]
zs = [v.co.z for v in body.data.vertices]
hys = [v.co.y + PIVOT[1] for v in harpoon.data.vertices]
hzs = [v.co.z + PIVOT[2] for v in harpoon.data.vertices]
surfaces = len(body.data.materials) + len(harpoon.data.materials)
print("TRIS", tris, "SURFACES", surfaces, "BODY_X", round(min(xs), 3), round(max(xs), 3),
      "BODY_Y", round(min(ys), 3), round(max(ys), 3), "BODY_Z", round(min(zs), 3), round(max(zs), 3),
      "HARPOON_Y", round(min(hys), 3), round(max(hys), 3), "HARPOON_Z", round(min(hzs), 3), round(max(hzs), 3))
if tris > 6800 or surfaces > 3 or max(abs(x) for x in xs) > 1.6 or min(ys) < -1.0 or max(ys) > 1.0 \
        or min(zs) < GROUND - 0.001 or max(zs) > 4.0 or min(hys) < -2.5 or max(hys) > 0.8:
    raise SystemExit("C14 limits exceeded")

opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_hooker.glb"))
