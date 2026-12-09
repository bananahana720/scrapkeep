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


def g(x, y, z):
    """Godot (x, y up, z forward) to Blender (x, y = -z, z = y)."""
    return (x, -z, y)


def rivet(part, loc, normal, color="charcoal", r=0.022, h=0.018):
    n = Vector(normal).normalized()
    a = Vector(loc)
    part.rod("paint", tuple(a - n * h * 0.3), tuple(a + n * h), r, segs=4, color=color)


common.reset()
# edge=0.0 keeps neutral UV2.y=0.5 so sharp riveted plates show zero cream washout in live Vulkan.
polish.enable(detail=1, subsurf=1, bevel_angle=65.0, sharp_angle=65.0, edge=0.0, ao_strength=0.48)
root = common.empty("RampFlipper")

CHAR = "charcoal"
OXIDE_DARK = common.mix("oxide", "charcoal", 0.35)
PLATE = common.mix("oxide", "charcoal", 0.18)
IRON = common.mix("charcoal", "bone", 0.30)
WEAR = common.mix("charcoal", "bone", 0.52)
HUB = common.mix("oxide", "bone", 0.14)

b = Part("RampBody")
# Riveted iron-oxide boiler crew torso (fleet_paint flashes on hit)
b.cyl("fleet_paint", 0.54, 0.62, 0.92, segs=12, loc=g(0, -0.34, 0))
b.cyl("fleet_paint", 0.62, 0.48, 0.72, segs=12, loc=g(0, 0.48, 0))

with b.region(bevel=0.014, subsurf=0):
    # Gate-valve handwheel head: cast oxide bonnet + flanged collar + spindle + 6-spoke handwheel
    b.cyl("fleet_paint", 0.24, 0.16, 0.42, segs=10, loc=g(0, 1.04, 0.03))
    b.cyl("paint", 0.27, 0.27, 0.06, segs=10, loc=g(0, 0.85, 0.03), color=CHAR)
    hub = g(0, 1.07, 0.32)
    b.rod("paint", g(0, 1.07, 0.14), hub, 0.048, segs=6, color=CHAR)
    b.cyl("paint", 0.068, 0.068, 0.08, segs=6, loc=hub, rot=(math.pi / 2, 0, 0), color="brass")
    b.ring("paint", 0.18, 0.245, 0.055, segs=16, loc=hub, rot=(math.pi / 2, 0, 0), color=CHAR)
    for k in range(3):
        a = k * math.pi / 3
        dx, dz = 0.20 * math.cos(a), 0.20 * math.sin(a)
        b.rod("paint", (hub[0] - dx, hub[1], hub[2] - dz), (hub[0] + dx, hub[1], hub[2] + dz),
              0.024, segs=4, color=IRON)
    # Waist iron girdle band, upper shoulder collar & front bolted brass requisition tag
    b.cyl("paint", 0.635, 0.635, 0.11, segs=12, loc=g(0, 0.02, 0), color=CHAR)
    b.cyl("paint", 0.50, 0.50, 0.07, segs=12, loc=g(0, 0.82, 0), color=OXIDE_DARK)
    b.box("paint", (0.31, 0.06, 0.20), loc=g(0, 0.40, 0.56), color=CHAR)
    b.box("paint", (0.25, 0.05, 0.14), loc=g(0, 0.40, 0.58), color="brass")
    # Heavy wheeled bogie cart undercarriage (strictly inside r <= 0.80, y >= -1.10!)
    b.box("paint", (1.02, 0.68, 0.16), loc=g(0, -0.88, 0), color=CHAR)
    b.box("paint", (0.86, 0.74, 0.07), loc=g(0, -0.78, 0), color=OXIDE_DARK)
    b.cyl("paint", 0.065, 0.065, 1.24, segs=8, loc=g(0, -0.92, 0.04), rot=(0, math.pi / 2, 0), color=IRON)
    for side in (-1, 1):
        # Twin heavy flanged industrial bogie wheels with oxide-bone hub caps
        b.cyl("paint", 0.18, 0.18, 0.15, segs=12, loc=g(side * 0.58, -0.92, 0.04),
              rot=(0, math.pi / 2, 0), color=CHAR)
        b.cyl("paint", 0.12, 0.12, 0.165, segs=10, loc=g(side * 0.58, -0.92, 0.04),
              rot=(0, math.pi / 2, 0), color=IRON)
        b.cyl("paint", 0.075, 0.075, 0.175, segs=6, loc=g(side * 0.58, -0.92, 0.04),
              rot=(0, math.pi / 2, 0), color=HUB)
        # Side armor cheek shields & twin braced hydraulic lift arms holding carried ramp
        b.box("paint", (0.06, 0.32, 0.38), loc=g(side * 0.61, 0.34, 0.0), color=PLATE)
        b.cyl("paint", 0.10, 0.10, 0.12, segs=8, loc=g(side * 0.44, 0.60, -0.14),
              rot=(0, math.pi / 2, 0), color=CHAR)
        b.rod("paint", g(side * 0.44, 0.60, -0.14), g(side * 0.47, 1.12, -0.34), 0.072, segs=6, color=OXIDE_DARK)
        b.cyl("paint", 0.085, 0.085, 0.10, segs=6, loc=g(side * 0.47, 1.12, -0.34),
              rot=(0, math.pi / 2, 0), color=IRON)

with b.region(bevel=0.0, subsurf=0):
    for k in range(8):
        a = k * math.tau / 8
        rx, ry = 0.642 * math.cos(a), 0.642 * math.sin(a)
        rivet(b, (rx, ry, 0.02), (rx, ry, 0.0), color=IRON, r=0.021, h=0.015)

crew.cast_number(b, "paint", "27", (0, -0.515, 0.68), (0, -1, 0), 0.16)
crew.hired(b, "paint", (0, 0.59, 0.28), (0, 1, 0), 0.08)
bmesh.ops.recalc_face_normals(b.bm, faces=b.bm.faces[:])
b.to_object(parent=root)

# RampPlate: EXACT 5.76 x 5.76 x 0.18 m industrial riveted flip deck (x,z in [-2.88,2.88], y in [-0.09,0.09]),
# 100% watertight (0 open edges, 0 non-manifold edges) with hinge pillow blocks, wear strips & hazard corners!
p = Part("RampPlate")
p.bevel = 0
p.subsurf = 0

# Structural steel under-frame slab (pins exact x/z = +-2.88 and y_min = -0.09)
p.box("paint", (5.76, 5.76, 0.084), loc=g(0, -0.048, 0), color=CHAR)
# Perimeter heavy I-beam guard rails (z = +-2.79, x = +-2.79, y in [-0.004, 0.082])
for side in (-1, 1):
    p.box("paint", (0.18, 5.74, 0.084), loc=g(side * 2.79, 0.038, 0), color=OXIDE_DARK)
    # Twin broad riveted oxide deck panels (separated cleanly from frame by 0.004 gap -> 0 non-manifold!)
    p.box("paint", (2.46, 5.34, 0.072), loc=g(side * 1.41, 0.032, 0),
          color="oxide" if side < 0 else PLATE)
    # Recessed transverse deck stiffener ribs across each plate
    for rz in (-1.75, 0.0, 1.75):
        p.box("paint", (2.42, 0.14, 0.012), loc=g(side * 1.41, 0.075, rz), color=CHAR)
    # Raised perimeter corner bolt lugs along deck edges
    for rz in (-2.42, -0.90, 0.90, 2.42):
        p.box("paint", (0.09, 0.09, 0.014), loc=g(side * 2.79, 0.082, rz), color=IRON)
for z in (-2.79, 2.79):
    p.box("paint", (5.38, 0.18, 0.084), loc=g(0, 0.038, z), color=CHAR)

# Heavy central hinge axle spine running full length + 3 bolted saddle-clamp bearing pillow blocks
# Pillow block tops sit at exact y = +0.090 (pins exact y_max = +0.09 -> total thickness 0.180 m!)
p.rod("paint", g(0, 0.002, -2.87), g(0, 0.002, 2.87), 0.078, segs=8, color=IRON)
for z in (-1.85, 0.0, 1.85):
    p.box("paint", (0.34, 0.46, 0.096), loc=g(0, 0.042, z), color=OXIDE_DARK)
    p.box("paint", (0.24, 0.34, 0.014), loc=g(0, 0.083, z), color=CHAR)
    for sx in (-0.12, 0.12):
        for sz in (-0.15, 0.15):
            p.box("paint", (0.045, 0.045, 0.012), loc=g(sx, 0.084, z + sz), color="brass")

# Clean watertight raised stencil & wear plates (offset 0.002 above deck y=0.068 -> y in 0.070..0.080, 0 non-manifold!)
def deck_mark(outline, color, y_mid=0.075, thick=0.008):
    p.prism("paint", [(x, -z) for x, z in outline], thick,
            matrix=common.mtx(g(0, y_mid, 0)), color=color)

# Petrol-teal industrial stencil zone on right launch quadrant
deck_mark([(0.32, 0.78), (2.56, 0.78), (2.56, 2.52), (0.32, 2.52)], "petrol")
# Brushed worn-steel skid wear patches + bold hazard-orange corner flip chevrons
for side in (-1, 1):
    deck_mark([(side * 2.38, -2.56), (side * 2.58, -2.56), (side * 2.58, -0.94),
               (side * 2.50, -1.14), (side * 2.46, -1.72)], WEAR)
    deck_mark([(side * 0.38, -2.56), (side * 1.68, -2.56), (side * 1.46, -2.40),
               (side * 0.64, -2.43)], WEAR)
    # Bold hazard corner flip stripes on leading launch corners (separate clean prisms inside y <= 0.086)
    p.box("paint", (0.58, 0.14, 0.010), loc=g(side * 2.34, 0.083, 2.72), color="hazard")
    p.box("paint", (0.14, 0.46, 0.010), loc=g(side * 2.72, 0.083, 2.38), color="hazard")

bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
p.to_object(parent=root)
bpy.context.view_layer.update()

tris = common.tri_total(root)
surfaces = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
verts = sum(len(o.data.vertices) for o in common.tree(root) if o.type == "MESH")
print("C21 TRIS", tris, "VERTS", verts, "SURFACES", surfaces)
if tris > 4400 or surfaces > 3:
    raise SystemExit("C21 assembly budget exceeded")
opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_ramp_flipper.glb"))
