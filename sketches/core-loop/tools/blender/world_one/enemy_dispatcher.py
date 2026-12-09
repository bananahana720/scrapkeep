"""Dispatcher: a kill-first spawner, the octagonal cache body clamped to a perch, wearing an
operator headset, with ONE front corrugated pneumatic chute that drops a chaser every 8 s.

Godot metres (X,Y,Z) map to Blender (X,-Z,Y). It faces Godot -Z (Blender +Y).
Three meshes, three surfaces, all opaque vertex colour:
  DispatcherBody    fleet_paint: octagonal riveted box, lid, clamp feet, headset & mic boom,
                    ticket printer & tongue, single front corrugated pneumatic tube.
  DispatcherRadar   fleet_paint: slatted radar paddle on mast head (Radar bone).
  DispatcherSignal  requisition_tag: chute flange rings & flared mouth bell, twin eye lenses,
                    mic capsule & top beacon (brass at rest, runtime lights on tell).
Sockets: drop_mouth, Beacon, TicketSlot, RadarPivot, perch_foot.
Rig and clips (idle, tell, break): kill_first_motion.dispatcher.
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
common.SLOTS["requisition_tag"] = {"vc": True, "rough": 0.38, "metal": 0.55}
# Explicit chamfers + 24-ray AO (edge=0.0 eliminates live Vulkan UV2 edge_lift cream washout).
polish.enable(detail=1, subsurf=0, bevel=0.011, bevel_angle=65.0, sharp_angle=65.0, edge=0.0, ao_strength=0.45)
root = common.empty("Dispatcher")

FLOOR = -1.5
PETROL = common.mix("petrol", "charcoal", 0.14)
PETROL_DARK = common.mix("petrol", "charcoal", 0.42)
PETROL_CAP = common.mix("petrol", "bone", 0.06)
OXIDE = "944933"
OXIDE_DARK = common.mix("oxide", "charcoal", 0.30)
CHAR = "1e2423"
SLATE = "4d595e"
WORN = common.mix("charcoal", "bone", 0.55)
BONE = "bone"
BRASS = "brass"
PIVOT = (0.0, 2.3, 0.7)


def g(x, y, z):
    return (x, -z, y)


def G(x, y, z):
    return Vector(g(x, y, z))


def gbox(part, slot, size, loc, color=None, rot=(0, 0, 0)):
    """A box sized in Godot order (width X, height Y, depth Z)."""
    return part.box(slot, (size[0], size[2], size[1]), loc=loc, rot=rot, color=color)


body = Part("DispatcherBody")
body.subsurf = 0
body.bevel = 0.011
signal = Part("DispatcherSignal")
signal.subsurf = 0
signal.bevel = 0.008

# Squat octagonal petrol-teal safe chassis with overhanging beveled lid & heavy charcoal floor plinth
FOOT = [(-1.25, -1.44), (1.25, -1.44), (1.44, -1.25), (1.44, 1.25),
        (1.25, 1.44), (-1.25, 1.44), (-1.44, 1.25), (-1.44, -1.25)]
body.prism("fleet_paint", FOOT, 2.28, color=PETROL)
body.prism("fleet_paint", [(x * 1.045, y * 1.045) for x, y in FOOT], 0.18,
           matrix=common.mtx(g(0, 1.14, 0)), color=PETROL_CAP)
body.prism("fleet_paint", [(x * 0.94, y * 0.94) for x, y in FOOT], 0.08,
           matrix=common.mtx(g(0, 1.25, 0)), color=PETROL_DARK)
body.prism("fleet_paint", [(x * 1.03, y * 1.03) for x, y in FOOT], 0.16,
           matrix=common.mtx(g(0, -1.20, 0)), color=CHAR)

# Corner angle-iron vertical strips, recessed rear/side wall panels & bolted side inspection hatch
for sx in (-1, 1):
    for sz in (-1, 1):
        body.box("fleet_paint", (0.12, 0.12, 2.24), loc=g(sx * 1.32, 0.0, sz * 1.32),
                 rot=(0, 0, math.pi * 0.25), color=SLATE)
# Rear (+Z Godot) recessed flat backplate (strictly NO second chute on rear!) & side plates
gbox(body, "fleet_paint", (1.96, 1.72, 0.05), loc=g(0.0, 0.0, 1.445), color=PETROL_DARK)
gbox(body, "fleet_paint", (0.05, 1.66, 1.84), loc=g(1.445, 0.0, 0.0), color=PETROL_DARK)
gbox(body, "fleet_paint", (0.05, 1.66, 1.84), loc=g(-1.445, 0.0, 0.0), color=PETROL_DARK)
# Left side riveted oxide access plaque & latch
gbox(body, "fleet_paint", (0.07, 0.64, 0.94), loc=g(-1.465, -0.34, 0.32), color=OXIDE)
gbox(body, "fleet_paint", (0.05, 0.70, 1.00), loc=g(-1.455, -0.34, 0.32), color=CHAR)

# Front face (-Z Godot): twin bolted brass eye lenses (bound to EyeL/EyeR via exact centers),
# recessed brow plate, ticket printer housing & curled bone paper tongue (Tongue bone).
gbox(body, "fleet_paint", (1.84, 0.62, 0.06), loc=g(0.0, 0.55, -1.45), color=PETROL_DARK)
for sx in (-1, 1):
    body.cyl("fleet_paint", 0.33, 0.31, 0.10, segs=12, loc=g(sx * 0.52, 0.55, -1.47),
             rot=(math.pi / 2, 0, 0), color=CHAR)
    body.ring("fleet_paint", 0.22, 0.33, 0.05, segs=12, loc=g(sx * 0.52, 0.55, -1.52),
              rot=(math.pi / 2, 0, 0), color=SLATE)
    signal.cyl("requisition_tag", 0.21, 0.19, 0.11, segs=12, loc=g(sx * 0.52, 0.55, -1.50),
               rot=(math.pi / 2, 0, 0), color=BRASS)
gbox(body, "fleet_paint", (1.02, 0.26, 0.15), loc=g(-0.10, -0.05, -1.48), color=CHAR)
gbox(body, "fleet_paint", (0.84, 0.08, 0.12), loc=g(-0.10, -0.05, -1.53), color=SLATE)
# Straight, cleanly aligned bone receipt tongue emerging from ticket slot (ZERO crooked diagonal slant!)
TONGUE = [(-0.10, -0.06, -1.55), (-0.10, -0.26, -1.70), (-0.10, -0.58, -1.66)]
for a, b_pt in zip(TONGUE, TONGUE[1:]):
    body.beam("fleet_paint", G(*a), G(*b_pt), 0.46, 0.028, color=BONE)

# Overhead operator headset arch, layered heavy ear-cups (charcoal ring + oxide cap) & curved mic boom
body.ring("fleet_paint", 1.42, 1.56, 0.22, segs=12, loc=g(0, 0.40, -0.25), rot=(math.pi / 2, 0, 0),
          arc=(0.0, math.pi), color=CHAR)
body.ring("fleet_paint", 1.48, 1.59, 0.10, segs=12, loc=g(0, 0.40, -0.25), rot=(math.pi / 2, 0, 0),
          arc=(0.35, math.pi - 0.35), color=SLATE)
for sx in (-1, 1):
    body.cyl("fleet_paint", 0.46, 0.44, 0.22, segs=12, loc=g(sx * 1.55, 0.40, -0.25),
             rot=(0, math.pi / 2, 0), color=CHAR)
    body.cyl("fleet_paint", 0.32, 0.28, 0.09, segs=12, loc=g(sx * 1.67, 0.40, -0.25),
             rot=(0, math.pi / 2, 0), color=OXIDE)
    body.cyl("fleet_paint", 0.12, 0.12, 0.06, segs=8, loc=g(sx * 1.72, 0.40, -0.25),
             rot=(0, math.pi / 2, 0), color=SLATE)
BOOM = [(-1.60, 0.40, -0.25), (-1.55, 0.0, -1.20), (-1.00, -0.20, -1.70), (-0.55, -0.22, -1.78)]
for a, b_pt in zip(BOOM, BOOM[1:]):
    body.rod("fleet_paint", G(*a), G(*b_pt), 0.052, segs=6, color=CHAR)
signal.uv("requisition_tag", 0.12, u=8, v=5, loc=g(*BOOM[-1]), color=BRASS)

# Four splayed magnetic perch clamp legs & circular clamp pads (FLOOR = -1.5, bound to Root bone)
for sx in (-1, 1):
    for sz in (-1, 1):
        body.rod("fleet_paint", G(sx * 0.95, -1.18, sz * 0.95), G(sx * 1.20, -1.36, sz * 1.20), 0.115,
                 segs=6, color=CHAR)
        body.cyl("fleet_paint", 0.32, 0.28, 0.09, segs=8, loc=g(sx * 1.20, FLOOR + 0.045, sz * 1.20), color=CHAR)
        body.cyl("fleet_paint", 0.22, 0.22, 0.05, segs=8, loc=g(sx * 1.20, FLOOR + 0.095, sz * 1.20), color=SLATE)

# SINGLE front corrugated pneumatic drop chute (strictly ONLY ONE chute, at front x=+0.62, -Z Godot!)
# Corrugated rust-oxide hose segments + raised ribbing rings + heavy brass flange collars + flared mouth bell.
TUBE = [(0.62, -0.55, -1.20), (0.62, -0.45, -2.15), (0.62, -0.62, -2.85), (0.62, -0.90, -3.25)]
for a, b_pt in zip(TUBE, TUBE[1:]):
    va, vb = Vector(a), Vector(b_pt)
    body.rod("fleet_paint", G(*va), G(*vb), 0.37, segs=10, color=OXIDE)
    # Corrugated accordion bellows ribs along each hose segment
    seg_d = vb - va
    for t_rib in (0.24, 0.50, 0.76):
        p0 = va + seg_d * (t_rib - 0.055)
        p1 = va + seg_d * (t_rib + 0.055)
        body.rod("fleet_paint", G(*p0), G(*p1), 0.425, segs=10, color=OXIDE_DARK)
for i, p_pt in enumerate(TUBE[1:-1]):
    p_v = Vector(p_pt)
    body.uv("fleet_paint", 0.39, u=10, v=5, loc=g(*p_v), color=OXIDE)
    d = (Vector(TUBE[i + 2]) - p_v).normalized()
    signal.rod("requisition_tag", G(*(p_v + d * 0.05)), G(*(p_v + d * 0.23)), 0.455, segs=10, color=BRASS)
# Heavy wall mounting collar where chute leaves front box
body.cyl("fleet_paint", 0.54, 0.54, 0.14, segs=10, loc=g(0.62, -0.55, -1.44), rot=(math.pi / 2, 0, 0), color=CHAR)
signal.rod("requisition_tag", G(*TUBE[0]) + Vector(g(0, 0, -0.18)), G(*TUBE[0]) + Vector(g(0, 0, -0.42)),
           0.47, segs=10, color=BRASS)
out = (Vector(TUBE[-1]) - Vector(TUBE[-2])).normalized()
mouth = Vector(TUBE[-1])
# Watertight double-walled HOLLOW flared brass chute bell (ZERO flat yellow disk cap!) + deep dark charcoal throat bore!
bell_side = out.cross(Vector((0, 1, 0))).normalized()
bell_up = bell_side.cross(out).normalized()
bell_segs = 12
BELL_PROF = [
    (-0.16, 0.42), (0.04, 0.52), (0.14, 0.61), (0.16, 0.58),
    (0.15, 0.50), (0.04, 0.42), (-0.16, 0.34),
]
bell_rings = []
for t_off, rad in BELL_PROF:
    c_pt = mouth + out * t_off
    bell_rings.append([signal.bm.verts.new(g(*(c_pt + (bell_side * math.cos(i * math.tau / bell_segs) +
                                                       bell_up * math.sin(i * math.tau / bell_segs)) * rad)))
                       for i in range(bell_segs)])
bell_faces = [signal.bm.faces.new(list(reversed(bell_rings[0]))), signal.bm.faces.new(bell_rings[-1])]
for lo, hi in zip(bell_rings, bell_rings[1:]):
    for i in range(bell_segs):
        j = (i + 1) % bell_segs
        bell_faces.append(signal.bm.faces.new((lo[i], lo[j], hi[j], hi[i])))
signal.paint(bell_faces, "requisition_tag", BRASS)
# Deep recessed dark charcoal inner throat inside the hollow brass bell (reads as a real open pneumatic nozzle!)
body.rod("fleet_paint", G(*(mouth - out * 0.28)), G(*(mouth + out * 0.04)), 0.32, segs=10, r2=0.41, color="121617")

# Top radar mast, mounting flange & brass beacon sphere
body.cyl("fleet_paint", 0.24, 0.18, 0.16, segs=8, loc=g(0, 1.24, 0.70), color=CHAR)
body.rod("fleet_paint", G(0, 1.18, 0.70), G(*PIVOT), 0.115, segs=8, color=CHAR)
body.cyl("fleet_paint", 0.16, 0.16, 0.10, segs=8, loc=g(0, 1.80, 0.70), color=SLATE)
body.rod("fleet_paint", G(*PIVOT), G(PIVOT[0], PIVOT[1] + 0.56, PIVOT[2]), 0.055, segs=6, color=CHAR)
BEACON = (PIVOT[0], PIVOT[1] + 0.68, PIVOT[2])
signal.uv("requisition_tag", 0.18, u=8, v=5, loc=g(*BEACON), color=BRASS)

with body.region(bevel=0.0, subsurf=0):
    # Crisp un-beveled rivets along front/rear/side upper & lower seams (keeps poly budget tight & crisp!)
    for rx in (-0.95, 0.0, 0.95):
        for ry in (-0.98, 0.98):
            body.paint(body.bolt(g(rx, ry, 1.46), g(0, 0, 1), r=0.036, h=0.024, segs=4, slot="fleet_paint"), "fleet_paint", WORN)
    for rz in (-0.85, 0.0, 0.85):
        for sx in (-1, 1):
            body.paint(body.bolt(g(sx * 1.46, 0.98, rz), g(sx, 0, 0), r=0.036, h=0.024, segs=4, slot="fleet_paint"), "fleet_paint", WORN)
            body.paint(body.bolt(g(sx * 1.46, -0.98, rz), g(sx, 0, 0), r=0.036, h=0.024, segs=4, slot="fleet_paint"), "fleet_paint", WORN)
    for rx in (-1.05, 1.05):
        body.paint(body.bolt(g(rx, 1.14, -1.48), g(0, 0, -1), r=0.036, h=0.024, segs=4, slot="fleet_paint"), "fleet_paint", CHAR)

bmesh.ops.recalc_face_normals(body.bm, faces=body.bm.faces[:])
bmesh.ops.recalc_face_normals(signal.bm, faces=signal.bm.faces[:])
body_obj = body.to_object(parent=root)
signal_obj = signal.to_object(parent=root)

# DispatcherRadar: slatted dieselpunk rotating radar paddle with framed stiffeners
radar = Part("DispatcherRadar")
radar.subsurf = 0
radar.bevel = 0.008
tilt = (math.radians(-18), 0, 0)
gbox(radar, "fleet_paint", (1.92, 0.44, 0.08), loc=g(0, 0.20, -0.05), rot=tilt, color=common.mix("petrol", "bone", 0.22))
gbox(radar, "fleet_paint", (1.96, 0.07, 0.11), loc=g(0, 0.40, -0.11), rot=tilt, color=CHAR)
gbox(radar, "fleet_paint", (1.96, 0.07, 0.11), loc=g(0, 0.01, 0.01), rot=tilt, color=CHAR)
for x in (-0.90, -0.35, 0.35, 0.90):
    gbox(radar, "fleet_paint", (0.065, 0.46, 0.10), loc=g(x, 0.20, -0.06), rot=tilt, color=CHAR)
radar.cyl("fleet_paint", 0.16, 0.16, 0.18, segs=8, loc=g(0, 0.0, 0), color=CHAR)
bmesh.ops.translate(radar.bm, vec=Vector(g(*PIVOT)), verts=radar.bm.verts)
bmesh.ops.recalc_face_normals(radar.bm, faces=radar.bm.faces[:])
radar_obj = radar.to_object(origin=g(*PIVOT), parent=root)

drop = common.empty("drop_mouth", G(*(mouth + out * 0.14)), parent=root)
drop.rotation_euler = (Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0))) @
                       Vector((0, 0, -1)).rotation_difference(out).to_matrix() @
                       Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0)))).to_euler()
common.empty("Beacon", G(*BEACON), parent=root)
common.empty("TicketSlot", G(-0.1, -0.05, -1.55), parent=root)
common.empty("RadarPivot", G(*PIVOT), parent=root)
common.empty("perch_foot", G(0, FLOOR, 0), parent=root)

bpy.context.view_layer.update()
objs = (body_obj, signal_obj, radar_obj)
points = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
low = min(p.z for p in points)
high = max(p.z for p in points)
reach = max(p.y for p in points)
tris = common.tri_total(root)
print("DISPATCHER floor %.3f top %.3f front reach %.3f tris %d" % (low, high, reach, tris))
assert low >= FLOOR - 1e-4 and high <= 3.2 and reach <= 3.75
assert tris <= 8100

opts = common.args()
path = opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_dispatcher.glb")
import kill_first_motion
import kill_first_rig
rig = kill_first_motion.dispatcher(root, body_obj, signal_obj, radar_obj)
stats = rig.export(path, draws=3)
print(f"DISPATCHER EXPORTED: {stats['verts']} V / {stats['tris']} T / {stats['draws']} D, "
      f"{stats['joints']} joints, clips {stats['clips']}")
if kill_first_rig.sheet_dir():
    kill_first_rig.contact_sheet("dispatcher", rig, FLOOR, kill_first_rig.sheet_dir(), focus=(0, -1.2, 0.6),
                                 scale=7.5, shots=kill_first_motion.DISPATCHER_SHOTS, lit_clips=("tell",))

if opts["render"]:
    import kill_first_preview

    def perch():
        bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=1.75, depth=7.0, location=(0, 0, FLOOR - 3.5))
        bpy.context.object.data.materials.append(common._flat("PerchPost", "6f6a5e"))

    kill_first_preview.render("dispatcher", root, opts["render"], FLOOR - 7.0, focus=(0, -1.0, 0.4), scale=8.0,
                              ball_x=-30, extras=perch, game_target=(0, 0, -3.0))
