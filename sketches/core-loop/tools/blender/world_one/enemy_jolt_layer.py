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
# edge=0.0 prevents live Vulkan cream washout on sharp riveted plates while keeping 24-ray AO & sky rim.
polish.enable(detail=1, subsurf=1, bevel_angle=65.0, sharp_angle=65.0, edge=0.0, ao_strength=0.48)
root = common.empty("JoltLayer")
CHAR = "charcoal"
PLATE = common.mix("oxide", "charcoal", 0.18)
OXIDE_DARK = common.mix("oxide", "charcoal", 0.36)
IRON = common.mix("charcoal", "oxide", 0.28)
WORN = common.mix("charcoal", "bone", 0.52)
COPPER = common.mix("brass", "oxide", 0.32)
PORCELAIN = common.mix("bone", "sandstone", 0.14)
AXLE = (0, 2.0, -0.25)
COIL = (0, 2.4, -0.25)


def g(x, y, z):
    """Godot (x, y up, z forward) to Blender (x, y = -z, z = y)."""
    return (x, -z, y)


def rivet(part, loc, normal, color=CHAR, r=0.022, h=0.018):
    n = Vector(normal).normalized()
    a = Vector(loc)
    part.rod("paint", tuple(a - n * h * 0.3), tuple(a + n * h), r, segs=4, color=color)


b = Part("JoltBody")
# Riveted iron-oxide utility drum torso (fleet_paint flashes on hit)
b.cyl("fleet_paint", 0.54, 0.62, 0.98, segs=12, loc=g(0, -0.60, 0))
b.cyl("fleet_paint", 0.62, 0.50, 0.80, segs=12, loc=g(0, 0.30, -0.04))

with b.region(bevel=0.012, subsurf=0):
    # Sculpted 3-shed fluted porcelain-bone ceramic insulator head (matches enemy_jolt_layer_ref.png!)
    ic = Vector(g(0, 1.02, 0.13))
    b.cyl("paint", 0.10, 0.10, 0.78, segs=10, loc=ic + Vector((0, 0, 0.08)), color=CHAR)
    b.cyl("paint", 0.22, 0.20, 0.09, segs=10, loc=ic + Vector((0, 0, -0.26)), color=CHAR)
    for k, dz in ((1.18, -0.10), (0.98, 0.10), (0.80, 0.30)):
        r_out = 0.30 * k
        # Wide flared ceramic shed bell + dark recessed undercut collar ring
        b.cyl("paint", r_out, r_out * 0.46, 0.11, segs=12, loc=ic + Vector((0, 0, dz)), color=PORCELAIN)
        b.cyl("paint", r_out * 0.60, r_out * 0.52, 0.045, segs=12, loc=ic + Vector((0, 0, dz - 0.06)), color=IRON)
    b.cyl("fleet_paint", 0.135, 0.095, 0.14, segs=10, loc=ic + Vector((0, 0, 0.46)))
    b.cyl("paint", 0.075, 0.055, 0.06, segs=8, loc=ic + Vector((0, 0, 0.54)), color=COPPER)

    # Flanged dark-iron base skirt, riveted mid-waist collar & shoulder cap ring
    b.cyl("paint", 0.56, 0.56, 0.09, segs=12, loc=g(0, -1.06, 0), color=CHAR)
    b.cyl("paint", 0.635, 0.635, 0.10, segs=12, loc=g(0, -0.06, 0), color=CHAR)
    b.cyl("paint", 0.52, 0.52, 0.06, segs=12, loc=g(0, 0.68, -0.04), color=OXIDE_DARK)
    # Bolted brass front requisition tag plate & charcoal bezel
    b.box("paint", (0.29, 0.055, 0.19), loc=g(0, 0.27, 0.55), color=CHAR)
    b.box("paint", (0.23, 0.045, 0.13), loc=g(0, 0.27, 0.57), color="brass")

    # Bolted flank armor plates, worn-steel upper edge strips & twin high gantry A-frame reel arms
    for s in (-1, 1):
        b.box("paint", (0.075, 0.50, 0.42), loc=g(s * 0.59, 0.27, -0.03), color=PLATE)
        b.box("paint", (0.082, 0.40, 0.055), loc=g(s * 0.59, 0.48, -0.03), color=WORN)
        # Forward articulated stabilizer arms + elbow knuckles
        b.cyl("paint", 0.10, 0.10, 0.11, segs=8, loc=g(s * 0.44, 0.60, 0.16), rot=(0, math.pi / 2, 0), color=CHAR)
        b.rod("paint", g(s * 0.42, 0.58, 0.16), g(s * 0.23, 0.28, 0.40), 0.075, segs=6, color=IRON)
        # Heavy upright reel gantry mast + angled rear brace + bolted axle pillow block
        b.box("paint", (0.095, 0.18, 0.16), loc=g(s * 0.41, 0.64, -0.25), color=CHAR)
        b.beam("paint", g(s * 0.41, 0.64, -0.25), g(s * 0.41, AXLE[1], AXLE[2]), 0.085, 0.10, color=IRON)
        b.beam("paint", g(s * 0.39, 0.52, -0.44), g(s * 0.41, 1.56, -0.25), 0.055, 0.065, color=CHAR)
        b.box("paint", (0.11, 0.22, 0.22), loc=g(s * 0.41, AXLE[1], AXLE[2]), color=CHAR)
        # Heavy twin flanged reel side cheeks + recessed concentric inner face + 4 radial ribs
        b.cyl("paint", 0.56, 0.56, 0.065, segs=16, loc=g(s * 0.30, AXLE[1], AXLE[2]),
              rot=(0, math.pi / 2, 0), color=CHAR)
        b.cyl("paint", 0.47, 0.47, 0.072, segs=16, loc=g(s * 0.30, AXLE[1], AXLE[2]),
              rot=(0, math.pi / 2, 0), color=OXIDE_DARK)
        b.cyl("paint", 0.20, 0.20, 0.09, segs=10, loc=g(s * 0.31, AXLE[1], AXLE[2]),
              rot=(0, math.pi / 2, 0), color=IRON)
        for rk in range(4):
            ra = rk * math.pi / 2
            p0 = g(s * 0.335, AXLE[1] + 0.18 * math.cos(ra), AXLE[2] + 0.18 * math.sin(ra))
            p1 = g(s * 0.335, AXLE[1] + 0.51 * math.cos(ra), AXLE[2] + 0.51 * math.sin(ra))
            b.beam("paint", p0, p1, 0.045, 0.025, color=CHAR)
        # Protruding axle nut caps
        b.cyl("paint", 0.095, 0.095, 0.08, segs=6, loc=g(s * 0.47, AXLE[1], AXLE[2]),
              rot=(0, math.pi / 2, 0), color=COPPER)

    # Central horizontal wound-cable drum barrel with alternating ribbed dark-iron & copper/worn cable coils
    b.cyl("paint", 0.40, 0.40, 0.56, segs=14, loc=g(*AXLE), rot=(0, math.pi / 2, 0), color=IRON)
    for idx, cx in enumerate((-0.21, -0.14, -0.07, 0.0, 0.07, 0.14, 0.21)):
        col = COPPER if idx in (1, 4) else (WORN if idx == 3 else CHAR)
        r_coil = 0.445 if idx % 2 == 0 else 0.435
        b.cyl("paint", r_coil, r_coil, 0.058, segs=14, loc=g(cx, AXLE[1], AXLE[2]),
              rot=(0, math.pi / 2, 0), color=col)
    b.cyl("paint", 0.075, 0.075, 0.94, segs=8, loc=g(*AXLE), rot=(0, math.pi / 2, 0), color=CHAR)

    # Rear bolted cable-guide bracket + draped heavy power cable looping cleanly to the ground
    b.box("paint", (0.16, 0.14, 0.12), loc=g(0.14, 0.38, -0.62), color=CHAR)
    cable = [(0.12, 1.60, -0.62), (0.18, 0.85, -0.86), (0.12, -0.15, -1.00),
             (0.02, -0.95, -1.24), (-0.18, -1.06, -1.66)]
    for a, c in zip(cable, cable[1:]):
        b.rod("paint", g(*a), g(*c), 0.052, segs=6, color=CHAR)
    for pt in cable[1:-1]:
        b.cyl("paint", 0.068, 0.068, 0.07, segs=6, loc=g(*pt), color=COPPER)

with b.region(bevel=0.0, subsurf=0):
    for k in range(8):
        a = k * math.tau / 8
        rx, ry = 0.642 * math.cos(a), 0.642 * math.sin(a)
        rivet(b, (rx, ry, -0.06), (rx, ry, 0.0), color=IRON, r=0.021, h=0.015)

crew.cast_number(b, "paint", "16", (0, -0.49, 0.52), (0, -1, 0), 0.19)
crew.hired(b, "paint", (0, 0.585, -0.58), (0, 1, 0), 0.10)
bmesh.ops.recalc_face_normals(b.bm, faces=b.bm.faces[:])
body = b.to_object(parent=root)

# Top rotating Tesla/arc induction coil (origin MUST stay g(*COIL) for jolt_layer.gd spin & pulse!)
c = Part("JoltCoil")
c.subsurf = 0
with c.region(bevel=0.010, subsurf=0):
    # Bolted base flange mounting collar on top of reel axle
    c.cyl("paint", 0.14, 0.12, 0.09, segs=10, loc=g(0, COIL[1] + 0.04, COIL[2]), color=CHAR)
    c.cyl("paint", 0.065, 0.065, 0.84, segs=10, loc=g(0, COIL[1] + 0.44, COIL[2]), color=CHAR)
    # 6 stacked chamfered copper/oxide induction rings with recessed spacer collars
    for k in range(6):
        y = COIL[1] + 0.14 + k * 0.125
        rad = 0.175 - k * 0.006
        col = COPPER if k % 2 == 0 else PLATE
        c.cyl("paint", rad, rad, 0.065, segs=12, loc=g(0, y, COIL[2]), color=col)
        c.cyl("paint", 0.095, 0.095, 0.055, segs=10, loc=g(0, y + 0.06, COIL[2]), color=IRON)
    # Flared twin-lip discharge finial crown cap
    c.cyl("paint", 0.20, 0.12, 0.10, segs=12, loc=g(0, COIL[1] + 0.89, COIL[2]), color=CHAR)
    c.cyl("paint", 0.11, 0.05, 0.09, segs=10, loc=g(0, COIL[1] + 0.97, COIL[2]), color=COPPER)
bmesh.ops.recalc_face_normals(c.bm, faces=c.bm.faces[:])
coil = c.to_object(origin=g(*COIL), parent=root)

bpy.context.view_layer.update()
tris = common.tri_total(root)
surfaces = len(body.data.materials) + len(coil.data.materials)
print("TRIS", tris, "SURFACES", surfaces, "COIL", common.tris(coil))
if tris > 6800 or surfaces > 3:
    raise SystemExit("E27 limits exceeded")
opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_jolt_layer.glb"))
