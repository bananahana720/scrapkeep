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


def rivet(part, loc, normal, color="charcoal", r=0.021, h=0.016):
    n = Vector(normal).normalized()
    a = Vector(loc)
    part.rod("paint", tuple(a - n * h * 0.3), tuple(a + n * h), r, segs=4, color=color)


common.reset()
# edge=0.0 keeps neutral UV2.y=0.5 so sharp riveted plates show zero cream washout in live Vulkan.
polish.enable(detail=1, subsurf=0, bevel_angle=52.0, sharp_angle=52.0, edge=0.0, ao_strength=0.48)
root = common.empty("RampFlipper")

CHAR = "charcoal"
OXIDE_DARK = common.mix("oxide", "charcoal", 0.38)
PLATE = common.mix("oxide", "charcoal", 0.18)
IRON = common.mix("charcoal", "bone", 0.30)
WEAR = common.mix("charcoal", "bone", 0.50)
HUB = common.mix("oxide", "bone", 0.14)
PETROL_PATINA = common.mix("petrol", "charcoal", 0.18)

b = Part("RampBody")
with b.region(bevel=0.012, subsurf=0):
    # Coopered riveted iron-oxide boiler crew torso (slight waist overlap inside girdle -> 0 non-manifold!)
    b.cyl("fleet_paint", 0.54, 0.62, 0.94, segs=12, loc=g(0, -0.33, 0))
    b.cyl("fleet_paint", 0.612, 0.48, 0.74, segs=12, loc=g(0, 0.47, 0))

    # Gate-valve handwheel head: ribbed cast bonnet + bolted neck flange + spindle + 6-spoke wheel
    b.cyl("fleet_paint", 0.24, 0.16, 0.42, segs=10, loc=g(0, 1.04, 0.03))
    b.cyl("paint", 0.28, 0.28, 0.06, segs=10, loc=g(0, 0.85, 0.03), color=CHAR)
    b.cyl("paint", 0.20, 0.14, 0.07, segs=10, loc=g(0, 1.24, 0.03), color=CHAR)
    hub = g(0, 1.07, 0.33)
    b.ring("paint", 0.185, 0.255, 0.058, segs=14, loc=hub, rot=(math.pi / 2, 0, 0), color=CHAR)

    # Heavy waist girdle band, upper shoulder collar & front bolted brass requisition tag
    b.cyl("paint", 0.642, 0.642, 0.11, segs=12, loc=g(0, 0.02, 0), color=CHAR)
    b.cyl("paint", 0.505, 0.505, 0.07, segs=12, loc=g(0, 0.82, 0), color=CHAR)
    b.box("paint", (0.31, 0.06, 0.19), loc=g(0, 0.38, 0.56), color=CHAR)
    b.box("paint", (0.25, 0.05, 0.13), loc=g(0, 0.38, 0.58), color="brass")
    b.box("paint", (0.34, 0.05, 0.22), loc=g(0, 0.66, 0.49), color=CHAR)
    # Bolted rear breather box
    b.box("paint", (0.34, 0.16, 0.42), loc=g(0, 0.28, -0.58), color=CHAR)
    # Heavy wheeled bogie chassis slab
    b.box("paint", (1.00, 0.72, 0.15), loc=g(0, -0.88, 0), color=CHAR)
    b.box("paint", (0.86, 0.78, 0.07), loc=g(0, -0.78, 0), color=OXIDE_DARK)

# Secondary sharp mechanical fittings at bevel=0.0 (saves ~1000 bevel tris while keeping razor crisp silhouettes!)
with b.region(bevel=0.0, subsurf=0):
    b.rod("paint", g(0, 1.07, 0.14), hub, 0.050, segs=6, color=CHAR)
    b.cyl("paint", 0.072, 0.072, 0.08, segs=6, loc=hub, rot=(math.pi / 2, 0, 0), color="brass")
    for k in range(3):
        a = k * math.pi / 3
        dx, dz = 0.205 * math.cos(a), 0.205 * math.sin(a)
        b.rod("paint", (hub[0] - dx, hub[1], hub[2] - dz), (hub[0] + dx, hub[1], hub[2] + dz),
              0.025, segs=4, color=IRON)
    for a_deg in (42, 138, 222, 318):
        a = math.radians(a_deg)
        sx, sz = 0.56 * math.cos(a), 0.56 * math.sin(a)
        b.box("paint", (0.05, 0.05, 1.48), loc=g(sx, 0.08, sz), rot=(0, 0, -a), color=CHAR)
    b.rod("paint", g(0.18, 0.36, -0.60), g(0.18, 0.84, -0.56), 0.050, segs=6, color=IRON)
    for wz in (-0.26, 0.26):
        b.cyl("paint", 0.055, 0.055, 1.18, segs=6, loc=g(0, -0.94, wz), rot=(0, math.pi / 2, 0), color=IRON)
        for side in (-1, 1):
            b.cyl("paint", 0.145, 0.145, 0.13, segs=10, loc=g(side * 0.56, -0.94, wz),
                  rot=(0, math.pi / 2, 0), color=CHAR)
            b.cyl("paint", 0.088, 0.088, 0.145, segs=8, loc=g(side * 0.56, -0.94, wz),
                  rot=(0, math.pi / 2, 0), color=IRON)
            b.cyl("paint", 0.048, 0.048, 0.155, segs=6, loc=g(side * 0.56, -0.94, wz),
                  rot=(0, math.pi / 2, 0), color="brass")
    for side in (-1, 1):
        b.box("paint", (0.06, 0.70, 0.10), loc=g(side * 0.50, -0.88, 0), color=IRON)
        b.box("paint", (0.065, 0.34, 0.40), loc=g(side * 0.61, 0.34, 0.0), color=PLATE)
        b.cyl("paint", 0.10, 0.10, 0.12, segs=8, loc=g(side * 0.44, 0.60, -0.14),
              rot=(0, math.pi / 2, 0), color=CHAR)
        b.rod("paint", g(side * 0.44, 0.60, -0.14), g(side * 0.47, 1.12, -0.34), 0.072, segs=6, color=OXIDE_DARK)
        b.cyl("paint", 0.085, 0.085, 0.10, segs=6, loc=g(side * 0.47, 1.12, -0.34),
              rot=(0, math.pi / 2, 0), color=IRON)
    for k in range(8):
        a = k * math.tau / 8
        rx, ry = 0.650 * math.cos(a), 0.650 * math.sin(a)
        rivet(b, (rx, ry, 0.02), (rx, ry, 0.0), color=IRON, r=0.021, h=0.015)

# Crisp shallow cast stencils
crew.stencil(b, "paint", "27", (0, -0.520, 0.66), (0, -1, 0), 0.145, "bone", depth=0.012, resolution=2)
crew.stencil(b, "paint", "HIRED", (0, 0.665, 0.28), (0, 1, 0), 0.075, "bone", depth=0.010, resolution=1)
bmesh.ops.recalc_face_normals(b.bm, faces=b.bm.faces[:])
b.to_object(parent=root)

# RampPlate: EXACT 5.76 x 5.76 x 0.18 m industrial riveted flip deck (x,z in [-2.88,2.88], y in [-0.09,0.09]),
# 100% watertight (0 open edges, 0 non-manifold edges) with 5 cast-iron hinge knuckles, 6 bolted deck plates,
# heavy perimeter I-beam frame + perimeter bolts, petrol patina zone & bold hazard launch-corner stripes!
p = Part("RampPlate")
p.bevel = 0
p.subsurf = 0

# Structural dark-steel under-frame slab (pins exact x/z = +-2.88 and y_min = -0.09)
p.box("paint", (5.76, 5.76, 0.080), loc=g(0, -0.050, 0), color=CHAR)
# Heavy perimeter steel I-beam channel frame (all 4 sides, cleanly offset in Y -> 0 non-manifold)
for side in (-1, 1):
    p.box("paint", (0.22, 5.74, 0.082), loc=g(side * 2.77, 0.036, 0), color=CHAR)
    p.box("paint", (0.12, 5.56, 0.010), loc=g(side * 2.77, 0.082, 0), color=IRON)
    # 6 perimeter frame bolt bosses per side rail
    for rz in (-2.45, -1.48, -0.50, 0.50, 1.48, 2.45):
        p.box("paint", (0.09, 0.09, 0.014), loc=g(side * 2.77, 0.082, rz), color="brass")
for z in (-2.77, 2.77):
    p.box("paint", (5.30, 0.22, 0.082), loc=g(0, 0.036, z), color=CHAR)
    p.box("paint", (5.14, 0.12, 0.010), loc=g(0, 0.082, z), color=IRON)
    for rx in (-2.05, -1.05, 1.05, 2.05):
        p.box("paint", (0.09, 0.09, 0.014), loc=g(rx, 0.082, z), color="brass")

# 6 segmented riveted armor deck panels (3 fore-to-aft x 2 left/right) with crisp recessed dark-iron seam gaps
panel_specs = [
    # (side, z_center, z_len, color)
    (-1, -1.78, 1.66, PLATE),
    (-1, 0.00, 1.66, "oxide"),
    (-1, 1.78, 1.66, OXIDE_DARK),
    (1, -1.78, 1.66, "oxide"),
    (1, 0.00, 1.66, PLATE),
    (1, 1.78, 1.66, PETROL_PATINA),
]
for side, zc, zl, col in panel_specs:
    p.box("paint", (2.36, zl, 0.070), loc=g(side * 1.44, 0.030, zc), color=col)
    # Twin recessed steel deck cross-ribs & 4 corner rivets on each panel
    p.box("paint", (2.28, 0.08, 0.010), loc=g(side * 1.44, 0.071, zc), color=CHAR)
    for rx_off in (-1.04, 1.04):
        for rz_off in (-0.70, 0.70):
            p.box("paint", (0.07, 0.07, 0.012), loc=g(side * 1.44 + rx_off, 0.071, zc + rz_off), color=IRON)

# Transverse dark-iron seam channel beams between the 3 fore-to-aft deck bays
for z_seam in (-0.89, 0.89):
    p.box("paint", (5.26, 0.14, 0.076), loc=g(0, 0.036, z_seam), color=CHAR)

# Heavy central hinge axle spine running full length + 5 bolted cast-iron pillow-block hinge knuckles
# Pillow block brass bolt tops sit at exact y = +0.090 (pins exact y_max = +0.09 -> total thickness 0.180 m!)
p.rod("paint", g(0, 0.002, -2.87), g(0, 0.002, 2.87), 0.078, segs=8, color=IRON)
for z in (-2.16, -1.08, 0.0, 1.08, 2.16):
    p.box("paint", (0.36, 0.42, 0.094), loc=g(0, 0.041, z), color=OXIDE_DARK)
    p.box("paint", (0.24, 0.30, 0.012), loc=g(0, 0.082, z), color=CHAR)
    for sx in (-0.12, 0.12):
        for sz in (-0.13, 0.13):
            p.box("paint", (0.048, 0.048, 0.012), loc=g(sx, 0.084, z + sz), color="brass")

# Clean watertight raised stencil & wear plates (offset strictly above y=0.065 -> 0 non-manifold!)
def deck_mark(outline, color, y_mid=0.073, thick=0.008):
    p.prism("paint", [(x, -z) for x, z in outline], thick,
            matrix=common.mtx(g(0, y_mid, 0)), color=color)

# Brushed worn-steel skid wear patches + petrol patina streaks matching NB3
for side in (-1, 1):
    deck_mark([(side * 2.28, -2.52), (side * 2.54, -2.52), (side * 2.54, -0.96),
               (side * 2.42, -1.20), (side * 2.38, -1.80)], WEAR)
    deck_mark([(side * 0.42, -2.52), (side * 1.72, -2.52), (side * 1.50, -2.36),
               (side * 0.66, -2.39)], WEAR)
    # Bold alternating hazard-orange & charcoal diagonal warning stripes along launch front corners!
    for k in range(3):
        x0 = side * (1.28 + k * 0.42)
        p.box("paint", (0.24, 0.24, 0.010), loc=g(x0, 0.078, 2.48), rot=(0, 0, side * 0.55), color="hazard")
    p.box("paint", (0.64, 0.14, 0.010), loc=g(side * 2.26, 0.082, 2.66), color="hazard")
    p.box("paint", (0.14, 0.52, 0.010), loc=g(side * 2.66, 0.082, 2.28), color="hazard")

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
