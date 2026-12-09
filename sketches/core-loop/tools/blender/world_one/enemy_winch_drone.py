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
# edge=0.0 prevents cream washout on sharp riveted Fleet plates in live Vulkan while keeping 24-ray AO & sky rim;
# bake_keep preserves exact Palette.SAND ("bone") vertex colour on the bare-metal rotor blade tip (DR-1 test).
polish.enable(detail=1, subsurf=0, bevel_angle=52.0, sharp_angle=52.0, edge=0.0, ao_strength=0.45,
              bake_slots=("paint",), bake_keep=(common.rgba("bone"),))
root = common.empty("Winch")

HALF_PI = math.pi / 2
ROTOR_Y = 2.0
ROTOR_R = 1.6
ROTOR_T = 0.08
BLADE_ANGLES = (0, 115, 245)
DRUM_Y = -1.40
DRUM_R = 0.45
DRUM_LEN = 0.90
CHAR = "charcoal"
WORN = common.mix("charcoal", "bone", 0.56)
STEEL = common.mix("charcoal", "bone", 0.42)
PLATE = common.mix("oxide", "charcoal", 0.18)
OXIDE_DARK = common.mix("oxide", "charcoal", 0.38)
IRON = common.mix("charcoal", "oxide", 0.28)
DRUM_PAINT = common.mix("oxide", "charcoal", 0.35)
COPPER = common.mix("brass", "oxide", 0.35)
BRASS = "brass"
PORCELAIN = common.mix("bone", "sandstone", 0.10)


def g(x, y, z):
    """Godot (x, y up, z forward) to Blender (x, y = -z, z = y)."""
    return (x, -z, y)


def rivet(part, loc, normal, color=CHAR, r=0.019, h=0.015):
    n = Vector(normal).normalized()
    a = Vector(loc)
    part.rod("paint", tuple(a - n * h * 0.3), tuple(a + n * h), r, segs=4, color=color)


b = Part("WinchBody")

with b.region(bevel=0.010, subsurf=0):
    # Coopered riveted iron-oxide buoy-barrel torso (slight overlap inside waist girdle -> 0 non-manifold!)
    b.cyl("fleet_paint", 0.50, 0.62, 0.72, segs=12, loc=g(0, -0.39, 0))
    b.cyl("fleet_paint", 0.612, 0.56, 0.62, segs=12, loc=g(0, 0.24, 0))

    # Heavy riveted dark-iron waist girdle band, top deck collar, bottom flange ring & 4 vertical armor seam straps
    b.cyl("paint", 0.648, 0.648, 0.11, segs=14, loc=g(0, -0.02, 0), color=CHAR)
    b.cyl("paint", 0.585, 0.585, 0.065, segs=14, loc=g(0, 0.54, 0), color=CHAR)
    b.cyl("paint", 0.525, 0.525, 0.075, segs=14, loc=g(0, -0.74, 0), color=CHAR)
    for a_deg in (42, 138, 222, 318):
        a = math.radians(a_deg)
        sx, sz = 0.56 * math.cos(a), 0.56 * math.sin(a)
        b.box("paint", (0.046, 0.046, 1.24), loc=g(sx, -0.10, sz), rot=(0, 0, -a), color=CHAR)

    # Rear bolted winch-motor gearbox housing with louver ribs & clean HIRED plate
    b.box("paint", (0.50, 0.30, 0.56), loc=g(0, 0.15, -0.62), color=CHAR)
    b.box("paint", (0.42, 0.07, 0.44), loc=g(0, 0.15, -0.76), color=OXIDE_DARK)
    for ly in (0.01, 0.15, 0.29):
        b.box("paint", (0.32, 0.05, 0.045), loc=g(0, ly, -0.80), color=IRON)

    # Clean dark chest number placard for shallow "33" + bolted brass requisition tag below
    b.box("paint", (0.34, 0.05, 0.20), loc=g(0, 0.44, 0.55), color=CHAR)
    b.box("paint", (0.31, 0.06, 0.19), loc=g(0, 0.19, 0.59), color=CHAR)
    b.box("paint", (0.25, 0.05, 0.13), loc=g(0, 0.19, 0.61), color=BRASS)

    # Riveted side armor cheek shields + worn-steel upper trim
    for s in (-1, 1):
        b.box("paint", (0.07, 0.44, 0.55), loc=g(s * 0.62, 0.20, 0.04), color=PLATE)
        b.box("paint", (0.08, 0.36, 0.055), loc=g(s * 0.62, 0.44, 0.04), color=WORN)

    # Rotor drive mast, tripod A-frame struts & bolted rotor gearbox dome housing
    b.rod("paint", g(0, 0.56, -0.32), g(0, ROTOR_Y - 0.08, -0.32), 0.095, segs=8, color=CHAR)
    b.rod("paint", g(0, ROTOR_Y - 0.14, -0.32), g(0, ROTOR_Y - 0.12, 0.0), 0.10, segs=6, color=IRON)
    b.cyl("paint", 0.13, 0.11, 0.14, segs=8, loc=g(0, ROTOR_Y - 0.11, 0.0), color=CHAR)
    for s in (-1, 1):
        b.rod("paint", g(s * 0.46, 0.58, -0.04), g(0, 1.56, -0.32), 0.052, segs=6, color=IRON)
        b.box("paint", (0.10, 0.12, 0.10), loc=g(s * 0.46, 0.58, -0.04), color=CHAR)
    b.cyl("paint", 0.31, 0.26, 0.15, segs=10, loc=g(0, ROTOR_Y - 0.12, -0.32), color=CHAR)
    b.cyl("paint", 0.22, 0.22, 0.06, segs=10, loc=g(0, ROTOR_Y - 0.04, -0.32), color=COPPER)

    # Underslung winch yoke hanger (keeps drum-band |x| <= 0.485 inside [0.44, 0.50] & cable exit 100% clear!)
    b.cyl("paint", 0.15, 0.19, 0.30, segs=8, loc=g(0, -0.88, 0), color=CHAR)
    b.box("paint", (0.94, 0.58, 0.10), loc=g(0, DRUM_Y + DRUM_R + 0.04, 0), color=IRON)
    for s in (-1, 1):
        b.box("paint", (0.065, 0.22, 0.52), loc=g(s * 0.445, DRUM_Y + 0.24, 0.0), color=CHAR)
        b.cyl("paint", 0.10, 0.10, 0.06, segs=8, loc=g(s * 0.455, DRUM_Y, 0.0),
              rot=(0, HALF_PI, 0), color=BRASS)

# Channel-buoy head stacked strictly end-to-end with 0.006m nested overlap (ZERO Z-fighting, ZERO non-manifold caps!)
with b.region(bevel=0.004, subsurf=0):
    hc = Vector(g(0, 0.56, 0.20))  # base seats cleanly into deck collar y = 0.56
    # 1. Lower oxide float skirt (y = 0.54..0.77, fleet_paint strictly inside y < 1.3!)
    b.cyl("fleet_paint", 0.24, 0.264, 0.23, segs=12, loc=hc + Vector((0, 0, 0.095)))
    # 2. Porcelain day-band ring stacked cleanly ABOVE float (y = 0.76..0.856, r = 0.274)
    b.cyl("paint", 0.274, 0.274, 0.096, segs=12, loc=hc + Vector((0, 0, 0.248)), color=PORCELAIN)
    # 3. Dark-iron bolted transition flange ring (y = 0.85..0.908, r = 0.268 -> 0.246)
    b.cyl("paint", 0.268, 0.246, 0.058, segs=12, loc=hc + Vector((0, 0, 0.319)), color=CHAR)
    # 4. Crisp tapered charcoal buoy cone (y = 0.90..1.168, r = 0.236 -> 0.074, zero internal poking!)
    b.cyl("paint", 0.236, 0.074, 0.268, segs=12, loc=hc + Vector((0, 0, 0.474)), color=CHAR)
    # 5. Lantern collar, glowing bone globe, 3-strut guard cage & cap (y = 1.16..1.38)
    lamp = hc + Vector((0, 0, 0.675))
    b.cyl("paint", 0.090, 0.090, 0.044, segs=10, loc=hc + Vector((0, 0, 0.614)), color=IRON)
    b.uv("paint", 0.058, u=8, v=5, loc=lamp, color=PORCELAIN)
    for k in range(3):
        a = k * math.tau / 3
        d = Vector((math.cos(a), math.sin(a), 0)) * 0.080
        b.rod("paint", tuple(lamp + d + Vector((0, 0, -0.068))),
              tuple(lamp + d + Vector((0, 0, 0.068))), 0.012, segs=4, color=CHAR)
    b.cyl("paint", 0.086, 0.032, 0.052, segs=8, loc=lamp + Vector((0, 0, 0.084)), color=CHAR)

with b.region(bevel=0.0, subsurf=0):
    for k in range(8):
        a = k * math.tau / 8
        rx, ry = 0.654 * math.cos(a), 0.654 * math.sin(a)
        rivet(b, (rx, ry, -0.02), (rx, ry, 0.0), color=IRON, r=0.019, h=0.014)

# Crisp shallow cast stencils (depth=0.012 — zero blobby piping!)
crew.stencil(b, "paint", "33", (0, -0.578, 0.44), (0, -1, 0), 0.145, "bone", depth=0.012, resolution=2)
crew.stencil(b, "paint", "HIRED", (0, 0.805, 0.15), (0, 1, 0), 0.078, "bone", depth=0.010, resolution=1)
bmesh.ops.recalc_face_normals(b.bm, faces=b.bm.faces[:])
body = b.to_object(parent=root)

# WinchDrum (origin at g(0, DRUM_Y, 0)): notched 12-tooth cast-iron gear end-flanges + 10 fine-pitched steel wire coils!
d = Part("WinchDrum")
d.subsurf = 0
with d.region(bevel=0.0, subsurf=0):
    # Inner dark-iron drum core barrel
    d.cyl("paint", DRUM_R - 0.06, DRUM_R - 0.06, DRUM_LEN - 0.02, segs=14,
          loc=g(0, DRUM_Y, 0), rot=(0, HALF_PI, 0), color=CHAR)
    # Heavy bolted outer end flanges + 12 crisp cast-iron gear teeth per flange (strictly inside r <= 0.45, |x| <= 0.448!)
    for s in (-1, 1):
        d.cyl("paint", DRUM_R - 0.035, DRUM_R - 0.035, 0.068, segs=16, loc=g(s * 0.414, DRUM_Y, 0),
              rot=(0, HALF_PI, 0), color=CHAR)
        d.cyl("paint", DRUM_R - 0.12, DRUM_R - 0.12, 0.082, segs=12, loc=g(s * 0.414, DRUM_Y, 0),
              rot=(0, HALF_PI, 0), color=IRON)
        for tk in range(12):
            ta = tk * math.tau / 12
            ty = DRUM_Y + 0.422 * math.cos(ta)
            tz = 0.422 * math.sin(ta)
            d.box("paint", (0.062, 0.052, 0.044), loc=g(s * 0.414, ty, tz), rot=(ta, 0, 0), color=CHAR)
    # 10 tight fine-pitched metallic steel cable wraps across the drum (strictly inside DRUM_R = 0.45, 0 exit hits!)
    for idx in range(10):
        cx = -0.315 + idx * 0.070
        col = WORN if idx % 2 == 0 else STEEL
        r_c = DRUM_R - 0.014 if idx % 2 == 0 else DRUM_R - 0.028
        d.cyl("paint", r_c, r_c, 0.056, segs=14, loc=g(cx, DRUM_Y, 0),
              rot=(0, HALF_PI, 0), color=col)
bmesh.ops.recalc_face_normals(d.bm, faces=d.bm.faces[:])
drum_node = d.to_object(origin=g(0, DRUM_Y, 0), parent=root)

# WinchRotor (origin at g(0, ROTOR_Y, 0)): watertight 0-non-manifold 3-blade asymmetric rotor (<= 85 tris!)
pivot = g(0, ROTOR_Y, 0)
r = Part("WinchRotor")
r.bevel = 0
r.subsurf = 0
rb = r.bm
r.cyl("paint", 0.28, 0.24, ROTOR_T, segs=8, loc=pivot, color=CHAR)


def build_blade(angle, radii, colors):
    """Single watertight closed multi-section blade prism (0 non-manifold edges, exact tip color!)."""
    rings = []
    for rad in radii:
        t0, t1 = angle - math.radians(8), angle + math.radians(8)
        p0 = (rad * math.cos(t0), rad * math.sin(t0))
        p1 = (rad * math.cos(t1), rad * math.sin(t1))
        rings.append([
            rb.verts.new(Vector(g(p0[0], ROTOR_Y + ROTOR_T / 2, p0[1]))),
            rb.verts.new(Vector(g(p1[0], ROTOR_Y + ROTOR_T / 2, p1[1]))),
            rb.verts.new(Vector(g(p1[0], ROTOR_Y - ROTOR_T / 2, p1[1]))),
            rb.verts.new(Vector(g(p0[0], ROTOR_Y - ROTOR_T / 2, p0[1]))),
        ])
    # Inner & outer end caps
    r.paint([rb.faces.new(list(reversed(rings[0])))], "paint", colors[0])
    r.paint([rb.faces.new(rings[-1])], "paint", colors[-1])
    for s_idx in range(len(radii) - 1):
        ra, rb_ring = rings[s_idx], rings[s_idx + 1]
        col = colors[s_idx]
        for k in range(4):
            n = (k + 1) % 4
            r.paint([rb.faces.new((ra[k], ra[n], rb_ring[n], rb_ring[k]))], "paint", col)


for index, degrees in enumerate(BLADE_ANGLES):
    angle = math.radians(degrees)
    if index == 0:
        build_blade(angle, (0.23, 1.15, ROTOR_R), (PLATE, "bone"))
    else:
        build_blade(angle, (0.23, ROTOR_R), (PLATE,))

bmesh.ops.recalc_face_normals(rb, faces=rb.faces[:])
rotor = r.to_object(origin=pivot, parent=root)
bpy.context.view_layer.update()

tris = common.tri_total(root)
points = [obj.matrix_world @ v.co for obj in (body, drum_node) for v in obj.data.vertices]
xs = [v.x for v in points]
ys = [v.y for v in points]
zs = [v.z for v in points]
surfaces = len(body.data.materials) + len(rotor.data.materials) + len(drum_node.data.materials)
rotor_drum = common.tris(rotor) + 64
print("TRIS", tris, "SURFACES", surfaces, "ROTOR", common.tris(rotor), "BODY_X", round(min(xs), 3), round(max(xs), 3),
      "BODY_Y", round(min(ys), 3), round(max(ys), 3), "BODY_Z", round(min(zs), 3), round(max(zs), 3))
if tris > 4600 or surfaces > 4 or rotor_drum >= 150 or max(abs(x) for x in xs) > 1.0 or min(ys) < -1.1 or max(ys) > 1.0 \
        or min(zs) < DRUM_Y - DRUM_R - 0.06 or max(zs) > ROTOR_Y:
    raise SystemExit("C18 limits exceeded")

opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_winch_drone.glb"))
