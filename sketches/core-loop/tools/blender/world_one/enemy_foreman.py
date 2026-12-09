"""Foreman: a kill-first pack-buffer officer, the wheeled rust-orange lobber cart crowned by
a riveted punch-clock cabinet, yellow safety hard hat, rear pressure dial, and tall twin brass
steam horns. Strictly warm rust-orange, charcoal iron, yellow hard hat, bone, and brass —
ZERO purple or violet anywhere on the mesh!

Three meshes, three surfaces, all opaque vertex colour:
  ForemanBody    fleet_paint: riveted cart, spoked wheels, cabinet, front & rear dials, hard hat,
                 mast, corner cable reels, bristle handlebar moustache.
  ForemanHand    fleet_paint: clock hand skinned to the Hand bone on the front dial centre.
  ForemanSignal  requisition_tag: solid closed double-walled brass horn bells, dial rims, tether
                 reel caps & steam valve (brass at rest; runtime lights on foreman_tell).
Sockets: HornMouth, ClockFace, tether_a..d, SteamValve.
Rig and clips (idle, tell, break): kill_first_motion.foreman.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
sys.path.insert(0, HERE)
import common
import polish
from common import Part

common.reset()
common.SLOTS["fleet_paint"] = {"vc": True, "rough": 0.78}
common.SLOTS["requisition_tag"] = {"vc": True, "rough": 0.36, "metal": 0.58}
# Explicit chamfers + 24-ray AO (edge=0.0 eliminates live Vulkan UV2 edge_lift cream washout).
polish.enable(detail=1, subsurf=0, bevel=0.011, bevel_angle=65.0, sharp_angle=65.0, edge=0.0, ao_strength=0.45)
root = common.empty("Foreman")

FLOOR = -2.0
HALF = 1.2
TOP = 5.95
# Warm rust-orange Fleet officer palette (ZERO purple/violet! Matte deep iron wheels never wash out!)
OXIDE = "94472c"
OXIDE_HI = "ad5a38"
OXIDE_DEEP = "6d3320"
CHAR = "1d2221"
SLATE = "3d4649"
WORN = common.mix("charcoal", "bone", 0.55)
BONE = "bone"
HAT = "f0a81c"
HAT_HI = common.mix(HAT, "bone", 0.28)
BRASS = "brass"
COPPER = "copper"
DIAL = (0.0, 2.25, -0.50)
DIAL_R = 0.42


def g(x, y, z):
    return (x, -z, y)


def G(x, y, z):
    return Vector(g(x, y, z))


def gbox(part, slot, size, loc, color=None, rot=(0, 0, 0)):
    """A box sized in Godot order (width X, height Y, depth Z)."""
    return part.box(slot, (size[0], size[2], size[1]), loc=loc, rot=rot, color=color)


def hull(part, slot, pts, color=None):
    """Convex hull of Godot points."""
    verts = [part.bm.verts.new(g(*p)) for p in pts]
    res = bmesh.ops.convex_hull(part.bm, input=verts)
    faces = [f for f in res["geom"] if isinstance(f, bmesh.types.BMFace)]
    return part.paint(faces, slot, color)


def block(y0, y1, w0, w1, d0, d1, z=0.0):
    return [(sx * w0, y0, z + sz * d0) for sx in (-1, 1) for sz in (-1, 1)] + \
           [(sx * w1, y1, z + sz * d1) for sx in (-1, 1) for sz in (-1, 1)]


body = Part("ForemanBody")
body.subsurf = 0
body.bevel = 0.011
signal = Part("ForemanSignal")
signal.subsurf = 0
signal.bevel = 0.008

# --- Lower wheeled rust-orange lobber cart chassis (strictly within |x|,|z| <= 1.2, floor == -2.0) ---
hull(body, "fleet_paint", block(-1.30, -0.62, 1.00, 1.00, 1.08, 1.08), OXIDE)
hull(body, "fleet_paint", block(-0.62, 0.95, 0.88, 0.72, 0.88, 0.74), OXIDE)
hull(body, "fleet_paint", block(0.95, 1.20, 1.15, 1.15, 1.15, 1.15), OXIDE_HI)
# Heavy dark-iron lower chassis bumper frame, waist armor belt & overhanging deck lip
gbox(body, "fleet_paint", (2.06, 0.14, 2.18), loc=g(0, -0.96, 0), color=CHAR)
gbox(body, "fleet_paint", (1.68, 0.13, 1.54), loc=g(0, 0.28, 0), color=CHAR)
gbox(body, "fleet_paint", (2.32, 0.09, 2.32), loc=g(0, 1.21, 0), color=CHAR)
# Recessed dark-oxide front/rear access panels & vertical corner frame struts on the cart
gbox(body, "fleet_paint", (1.18, 1.28, 0.06), loc=g(0, 0.12, -0.82), color=OXIDE_DEEP)
gbox(body, "fleet_paint", (1.18, 1.28, 0.06), loc=g(0, 0.12, 0.82), color=OXIDE_DEEP)
gbox(body, "fleet_paint", (0.58, 0.44, 0.08), loc=g(0, -0.92, -1.10), color=SLATE)
gbox(body, "fleet_paint", (0.58, 0.44, 0.08), loc=g(0, -0.92, 1.10), color=SLATE)

# Heavy spoked/hubbed industrial cart wheels on axles (centroid y = -1.46 < -1.25 -> bound to Root!)
for sx in (-1, 1):
    for sz in (-1, 1):
        body.cyl("fleet_paint", 0.535, 0.535, 0.26, segs=12, loc=g(sx * 1.02, -1.465, sz * 0.64),
                 rot=(0, math.pi / 2, 0), color=CHAR)
        body.cyl("fleet_paint", 0.36, 0.36, 0.28, segs=10, loc=g(sx * 1.02, -1.465, sz * 0.64),
                 rot=(0, math.pi / 2, 0), color=SLATE)
        body.cyl("fleet_paint", 0.15, 0.15, 0.31, segs=8, loc=g(sx * 1.02, -1.465, sz * 0.64),
                 rot=(0, math.pi / 2, 0), color=OXIDE_DEEP)
    body.rod("fleet_paint", G(sx * 0.96, -1.465, -0.64), G(sx * 0.96, -1.465, 0.64), 0.11, segs=6, color=CHAR)
    body.rod("fleet_paint", G(-0.96, -1.465, sx * 0.64), G(0.96, -1.465, sx * 0.64), 0.09, segs=6, color=CHAR)

# --- Upper punch-clock cabinet (y in 1.2..3.05, |x| < 0.75, |z| < 0.6 -> bound to Cabinet!) ---
hull(body, "fleet_paint", block(1.20, 3.05, 0.68, 0.60, 0.48, 0.42), OXIDE)
# Corner iron trim rails on the cabinet
for sx in (-1, 1):
    for sz in (-1, 1):
        body.rod("fleet_paint", G(sx * 0.67, 1.24, sz * 0.47), G(sx * 0.59, 3.00, sz * 0.41), 0.048, segs=4, color=CHAR)
# Front punch-clock dial (bone face + 12 crisp hour tick marks + bolted brass bezel ring)
body.cyl("fleet_paint", DIAL_R, DIAL_R, 0.06, segs=16, loc=g(*DIAL), rot=(math.pi / 2, 0, 0), color=BONE)
for k in range(12):
    a = k * math.tau / 12.0
    r_tick = 0.33
    tx = DIAL[0] + r_tick * math.sin(a)
    ty = DIAL[1] + r_tick * math.cos(a)
    thick = 0.036 if k % 3 == 0 else 0.022
    tlen = 0.085 if k % 3 == 0 else 0.055
    gbox(body, "fleet_paint", (thick, tlen, 0.03), loc=g(tx, ty, DIAL[2] - 0.038), rot=(0, -a, 0), color=CHAR)
signal.ring("requisition_tag", DIAL_R - 0.02, DIAL_R + 0.075, 0.10, segs=16, loc=g(*DIAL),
            rot=(math.pi / 2, 0, 0), color=BRASS)

# Secondary REAR boiler-pressure dial on the cabinet back (z = +0.46, abs(c.z) < 0.6 -> binds to Cabinet!)
REAR_DIAL = (0.0, 2.22, 0.46)
body.cyl("fleet_paint", 0.28, 0.28, 0.055, segs=12, loc=g(*REAR_DIAL), rot=(math.pi / 2, 0, 0), color=BONE)
signal.ring("requisition_tag", 0.25, 0.33, 0.08, segs=12, loc=g(*REAR_DIAL), rot=(math.pi / 2, 0, 0), color=BRASS)
body.beam("fleet_paint", G(0.0, 2.22, 0.495), G(0.14, 2.38, 0.495), 0.035, 0.025, color=CHAR)
# Rear cabinet riveted louvre inspection plate below rear dial
gbox(body, "fleet_paint", (0.72, 0.42, 0.05), loc=g(0.0, 1.56, 0.48), color=OXIDE_DEEP)
for ly in (1.46, 1.56, 1.66):
    gbox(body, "fleet_paint", (0.54, 0.04, 0.06), loc=g(0.0, ly, 0.505), color=CHAR)

# Front timecard punch slot & side timecard rack with white paper punch cards
gbox(body, "fleet_paint", (0.54, 0.05, 0.10), loc=g(0, 1.54, -0.49), color=CHAR)
gbox(body, "fleet_paint", (0.08, 0.36, 0.64), loc=g(0.64, 1.96, 0.0), color=CHAR)
for i in range(3):
    gbox(body, "fleet_paint", (0.04, 0.42, 0.14), loc=g(0.67, 2.12 + i * 0.04, -0.18 + i * 0.18), color=BONE)
# Left side louvered vent housing
gbox(body, "fleet_paint", (0.08, 0.58, 0.48), loc=g(-0.64, 2.02, 0.0), color=SLATE)
for ly in (1.86, 2.02, 2.18):
    gbox(body, "fleet_paint", (0.09, 0.05, 0.36), loc=g(-0.66, ly, 0.0), color=CHAR)

# Sculpted charcoal bristle handlebar moustache (1.65 < c.y < 1.85, c.z < -0.45, |c.x| < 0.5 -> Moustache bone!)
body.beam("fleet_paint", G(-0.28, 1.76, -0.50), G(0.28, 1.76, -0.50), 0.11, 0.13, color=CHAR)
for sx in (-1, 1):
    body.beam("fleet_paint", G(sx * 0.25, 1.78, -0.50), G(sx * 0.43, 1.62, -0.50), 0.09, 0.11, color=CHAR)

# --- Bright Industrial Yellow Safety Hard Hat (#F0A81C, c.y > 2.95, |c.z| < 0.65 -> Hat bone!) ---
# Brim radius 0.78 centered at z=-0.10 -> rear brim edge at z=+0.68, leaving 65 mm clear gap ahead of rear mast (z=+0.86)!
body.uv("fleet_paint", 0.68, u=12, v=7, loc=g(0, 3.06, -0.05), scale=(1.0, 0.90, 0.64), color=HAT)
body.cyl("fleet_paint", 0.78, 0.76, 0.07, segs=16, loc=g(0, 3.08, -0.10), color=HAT)
body.ring("fleet_paint", 0.62, 0.71, 0.07, segs=14, loc=g(0, 3.15, -0.05), color=CHAR)
body.beam("fleet_paint", G(0, 3.45, -0.42), G(0, 3.45, 0.34), 0.14, 0.11, color=HAT_HI)
gbox(body, "fleet_paint", (0.28, 0.16, 0.06), loc=g(0, 3.26, -0.60), color=CHAR)

# --- Tall Rear Steam-Horn Mast (z=+0.86 cleanly BEHIND the hard hat brim; struts frame rear dial cleanly!) ---
MAST_BASE = Vector((0.0, 1.20, 0.86))
MAST_TOP = Vector((0.0, 4.46, 0.86))
body.cyl("fleet_paint", 0.24, 0.18, 0.18, segs=8, loc=g(0, 1.30, 0.86), color=CHAR)
body.rod("fleet_paint", G(*MAST_BASE), G(*MAST_TOP), 0.115, segs=8, color=CHAR)
for y_col in (2.10, 3.12, 4.10):
    body.cyl("fleet_paint", 0.16, 0.16, 0.11, segs=8, loc=g(0, y_col, 0.86), color=SLATE)
# Side-framing mast stay struts anchored outside the rear dial face (y=1.22 -> yoke at y=3.12)
gbox(body, "fleet_paint", (0.92, 0.11, 0.12), loc=g(0.0, 3.12, 0.86), color=CHAR)
for sx in (-1, 1):
    body.rod("fleet_paint", G(sx * 0.90, 1.22, 0.92), G(sx * 0.42, 3.12, 0.86), 0.055, segs=6, color=CHAR)
# Copper parallel steam pipe + brass steam valve collar & handwheel clear behind brim
body.rod("fleet_paint", G(0.18, 1.22, 0.90), G(0.18, 4.24, 0.90), 0.048, segs=6, color=COPPER)
gbox(body, "fleet_paint", (0.54, 0.18, 0.42), loc=g(0, 4.42, 0.84), color=CHAR)
signal.cyl("requisition_tag", 0.15, 0.15, 0.24, segs=10, loc=g(0.18, 4.12, 0.90), color=BRASS)
signal.ring("requisition_tag", 0.10, 0.16, 0.04, segs=10, loc=g(0.18, 4.26, 0.90), color=BRASS)

# --- Two Solid Closed-Manifold Flared Brass Steam Horns (1.0000 manifold! Zero open edges!) ---
# Outer flare profile + rolled bell lip + inner wall returning cleanly to throat cap!
HORN_PROFILE = [
    (0.00, 1.05), (0.35, 1.18), (0.66, 1.48), (0.84, 2.35), (0.95, 3.70), (1.00, 4.45),
    (1.01, 4.10), (0.94, 3.25), (0.80, 1.95), (0.55, 1.05),
]


def solid_horn(throat, direction, length, r, segs=12):
    """Watertight double-walled flared brass steam-horn bell (zero open edges!) + dark inner throat."""
    a = Vector(throat)
    d = Vector(direction).normalized()
    side = d.cross(Vector((0, 1, 0))).normalized()
    up = side.cross(d).normalized()
    rings = []
    for t, k in HORN_PROFILE:
        c = a + d * (length * t)
        rings.append([signal.bm.verts.new(g(*(c + (side * math.cos(i * math.tau / segs) +
                                                   up * math.sin(i * math.tau / segs)) * r * k)))
                      for i in range(segs)])
    # Cap both ends of the closed hollow shell (back base cap + recessed inner throat disc)
    faces = [signal.bm.faces.new(list(reversed(rings[0]))), signal.bm.faces.new(rings[-1])]
    for lo, hi in zip(rings, rings[1:]):
        for i in range(segs):
            j = (i + 1) % segs
            faces.append(signal.bm.faces.new((lo[i], lo[j], hi[j], hi[i])))
    signal.paint(faces, "requisition_tag", BRASS)
    # Dark charcoal acoustic throat plug inside the inner cavity (same HornBig/HornSmall centroid!)
    mouth = a + d * length
    body.rod("fleet_paint", G(*(a + d * (length * 0.56))), G(*(a + d * (length * 0.88))), r * 0.95, segs=8,
             r2=r * 2.55, color=CHAR)
    # Reinforcement flange collar near the horn throat
    signal.rod("requisition_tag", G(*(a + d * (length * 0.12))), G(*(a + d * (length * 0.24))), r * 1.45, segs=10,
               color=BRASS)
    return mouth, d


HORNS = [solid_horn((-0.10, 4.50, 0.76), (-0.32, 0.84, -0.44), 1.30, 0.11, segs=12),
         solid_horn((0.14, 4.50, 0.76), (0.50, 0.80, -0.20), 0.95, 0.075, segs=10)]

# Four corner tether cable reels with dark charcoal drums & gleaming brass end-caps
TETHERS = []
for name, sx, sz in (("a", -1, -1), ("b", 1, -1), ("c", 1, 1), ("d", -1, 1)):
    c = Vector((sx * 0.94, 1.38, sz * 0.94))
    body.cyl("fleet_paint", 0.21, 0.21, 0.22, segs=8, loc=g(*c), rot=(0, math.pi / 2, 0), color=CHAR)
    signal.cyl("requisition_tag", 0.14, 0.14, 0.27, segs=8, loc=g(*c), rot=(0, math.pi / 2, 0), color=BRASS)
    TETHERS.append((name, c + Vector((0, 0.20, 0))))

with body.region(bevel=0.0, subsurf=0):
    # Crisp rivets along cart deck & waist belt (strictly inside |x|,|z| <= 1.2!)
    for sx in (-0.82, 0.0, 0.82):
        for sz in (-1, 1):
            body.paint(body.bolt(g(sx, -0.96, sz * 1.095), g(0, 0, sz), r=0.036, h=0.025, segs=4, slot="fleet_paint"), "fleet_paint", WORN)
            body.paint(body.bolt(g(sx, 1.08, sz * 1.155), g(0, 0, sz), r=0.036, h=0.022, segs=4, slot="fleet_paint"), "fleet_paint", CHAR)

bmesh.ops.recalc_face_normals(body.bm, faces=body.bm.faces[:])
bmesh.ops.recalc_face_normals(signal.bm, faces=signal.bm.faces[:])
body_obj = body.to_object(parent=root)
signal_obj = signal.to_object(parent=root)

# ForemanHand: crisp sculpted pointer hand pivoting cleanly on the dial centre
hand = Part("ForemanHand")
hand.subsurf = 0
hand.bevel = 0.006
hand.beam("fleet_paint", G(0, -0.07, 0), G(0, 0.34, 0), 0.065, 0.04, color=CHAR)
hand.cyl("fleet_paint", 0.075, 0.075, 0.055, segs=8, rot=(math.pi / 2, 0, 0), color=CHAR)
bmesh.ops.translate(hand.bm, vec=Vector(g(*DIAL)) + Vector(g(0, 0, -0.06)), verts=hand.bm.verts)
bmesh.ops.recalc_face_normals(hand.bm, faces=hand.bm.faces[:])
hand_obj = hand.to_object(origin=g(DIAL[0], DIAL[1], DIAL[2] - 0.06), parent=root)

big_mouth, big_dir = HORNS[0]
horn_socket = common.empty("HornMouth", G(*big_mouth), parent=root)
horn_socket.rotation_euler = (Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0))) @
                              Vector((0, 0, -1)).rotation_difference(big_dir).to_matrix() @
                              Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))).to_euler()
common.empty("ClockFace", G(DIAL[0], DIAL[1], DIAL[2] - 0.08), parent=root)
common.empty("SteamValve", G(0.18, 4.26, 0.90), parent=root)
for name, at in TETHERS:
    common.empty("tether_" + name, G(*at), parent=root)

bpy.context.view_layer.update()
objs = (body_obj, signal_obj, hand_obj)
points = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
cart = [o.matrix_world @ v.co for o in (body_obj,) for v in o.data.vertices if (o.matrix_world @ v.co).z < 3.6]
half_x = max(abs(p.x) for p in cart)
half_z = max(abs(p.y) for p in cart)
low = min(p.z for p in points)
high = max(p.z for p in points)
tris = common.tri_total(root)
print("FOREMAN cart half %.3f x %.3f floor %.3f top %.3f tris %d" % (half_x, half_z, low, high, tris))
assert half_x <= HALF + 1e-4 and half_z <= HALF + 1e-4
assert low >= FLOOR - 1e-4 and high <= TOP + 1e-4
assert tris <= 8700

opts = common.args()
path = opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_foreman.glb")
import kill_first_motion
import kill_first_rig
rig = kill_first_motion.foreman(root, body_obj, signal_obj, hand_obj)
stats = rig.export(path, draws=3)
print(f"FOREMAN EXPORTED: {stats['verts']} V / {stats['tris']} T / {stats['draws']} D, "
      f"{stats['joints']} joints, clips {stats['clips']}")
if kill_first_rig.sheet_dir():
    kill_first_rig.contact_sheet("foreman", rig, FLOOR, kill_first_rig.sheet_dir(), focus=(0, 0, 1.9),
                                 scale=9.5, shots=kill_first_motion.FOREMAN_SHOTS, lit_clips=("tell",))

if opts["render"]:
    import kill_first_preview
    kill_first_preview.render("foreman", root, opts["render"], FLOOR, focus=(0, 0, 1.75), scale=9.0,
                              ball_x=-3.6, game_target=(0, 0, 1.0))
