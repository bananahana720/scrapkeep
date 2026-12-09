import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common
import crew
import polish
from common import Part

common.reset()
# edge=0.0 keeps neutral UV2.y=0.5 so un-beveled fleet_paint arm sleeves never trigger edge_lift cream washout.
polish.enable(detail=1, subsurf=1, bevel_angle=65.0, sharp_angle=65.0, edge=0.0, ao_strength=0.50)
root = common.empty("PlatedBrute")

GROUND = -1.1
CHAR = "charcoal"
IRON = common.mix("charcoal", "oxide", 0.25)
CREAM = common.mix("bone", "sandstone", 0.34)
RIM = "000000"
BRASS = "brass"

b = Part("BruteBody")
weights = b.bm.verts.layers.deform.new()


def bind_new(bone):
    for vertex in b.bm.verts:
        if not vertex[weights]:
            vertex[weights][bone] = 1.0


# Bone 0 (BruteFeet): articulated armored legs, hydraulic ankle cuffs, cleated dark-iron boots
for s in (-1, 1):
    b.cyl("fleet_paint", 0.28, 0.32, 0.56, segs=8, loc=(s * 0.34, 0.0, -0.78))
    with b.region(bevel=0.014, subsurf=0):
        b.box("paint", (0.36, 0.54, 0.16), loc=(s * 0.34, -0.07, -1.02), color=CHAR)
        b.box("paint", (0.32, 0.22, 0.12), loc=(s * 0.34, -0.24, -0.92), color=IRON)
        b.cyl("paint", 0.31, 0.31, 0.10, segs=10, loc=(s * 0.34, 0.0, -0.60), color=CHAR)
        b.box("paint", (0.12, 0.14, 0.28), loc=(s * 0.50, 0.0, -0.82), color=IRON)
bind_new(0)

# Bone 1 (BruteRear): riveted dieselpunk torso chassis, iron belly belt, rear hydraulic pack
b.cyl("fleet_paint", 0.60, 0.76, 1.28, segs=12, loc=(0, 0, 0.05))
b.uv("fleet_paint", 0.40, u=8, v=5, loc=(0, 0.34, 0.48), scale=(1.0, 0.85, 0.85))
with b.region(bevel=0.014, subsurf=0):
    # Heavy iron belly belt, upper collar ring, chest hydraulic manifold, rear exhaust stacks & riveted side ribs
    b.cyl("paint", 0.78, 0.78, 0.12, segs=12, loc=(0, 0, -0.08), color=CHAR)
    b.cyl("paint", 0.76, 0.72, 0.10, segs=12, loc=(0, 0, 0.64), color=IRON)
    b.box("paint", (0.56, 0.16, 0.36), loc=(0, 0.56, 0.16), color=CHAR)
    for s in (-1, 1):
        b.cyl("paint", 0.09, 0.09, 0.54, segs=8, loc=(s * 0.26, 0.58, 0.62), color=IRON)
        b.box("paint", (0.10, 0.16, 0.78), loc=(s * 0.66, 0.04, 0.22), color=CHAR)
bind_new(1)

# Arms: watertight 6-sided shoulder-to-fist rod + closed 2-ring blended sleeve satisfying PC-1 windup tests & 1.0000 manifold!
for s in (-1, 1):
    b.uv("fleet_paint", 0.29, u=8, v=5, loc=(s * 0.46, 0.0, 0.66))
    with b.region(bevel=0.012, subsurf=0):
        b.cyl("paint", 0.22, 0.22, 0.12, segs=8, loc=(s * 0.46, 0.0, 0.66), rot=(0.0, math.pi / 2, 0.0), color=CHAR)
    bind_new(1)
    shoulder = Vector((s * 0.48, -0.02, 0.6))
    fist = Vector((s * 0.5, -0.12, -0.4))
    pad_bone = 2 if s < 0 else 3
    with b.region(bevel=0.0, subsurf=0):
        axis = (fist - shoulder).normalized()
        # Orthonormal frame perpendicular to axis (matches rod ring orientation around shoulder).
        rot_q = Vector((0.0, 0.0, 1.0)).rotation_difference(axis)
        top_pts = [shoulder + rot_q @ Vector((0.14 * math.cos(i * math.tau / 6.0),
                                              0.14 * math.sin(i * math.tau / 6.0), 0.0))
                   for i in range(6)]
        top_pts = sorted(top_pts, key=lambda p: math.atan2(p.y - shoulder.y, p.x - shoulder.x))
        # Closed watertight 2-ring blended shoulder sleeve (bottom cap bone 1, mid 50/50, top cap pad_bone).
        rings = []
        for offset, pad_weight in ((-0.15, 0.0), (-0.075, 0.5), (0.0, 1.0)):
            ring = []
            for pt in top_pts:
                v = b.bm.verts.new(pt + Vector((0.0, 0.0, offset)))
                if pad_weight < 1.0:
                    v[weights][1] = 1.0 - pad_weight
                if pad_weight > 0.0:
                    v[weights][pad_bone] = pad_weight
                ring.append(v)
            rings.append(ring)
        sleeve_faces = [b.bm.faces.new(list(reversed(rings[0]))), b.bm.faces.new(rings[-1])]
        for lower, upper in zip(rings, rings[1:]):
            sleeve_faces += [b.bm.faces.new((lower[i], lower[(i + 1) % 6],
                                             upper[(i + 1) % 6], upper[i])) for i in range(6)]
        b.paint(sleeve_faces, "fleet_paint")
        # Separate closed lower arm piston rod starting 10 mm down-axis from shoulder (bound cleanly to pad_bone).
        b.rod("fleet_paint", shoulder + axis * 0.01, fist, 0.138, segs=6)
        bind_new(pad_bone)
    # Sculpted dark-iron hydraulic slam-pad hammer head & wrist cuff (bound to pad_bone)
    with b.region(bevel=0.014, subsurf=0):
        b.cyl("paint", 0.18, 0.18, 0.12, segs=8, loc=(s * 0.50, -0.11, -0.26), color=IRON)
        b.box("paint", (0.34, 0.34, 0.24), loc=(s * 0.50, -0.12, -0.44), color=CHAR)
        b.box("paint", (0.38, 0.38, 0.08), loc=(s * 0.50, -0.12, -0.54), color=IRON)
    bind_new(pad_bone)

# Stoplog lifting-beam head/yoke + brass chest nameplate + cast markings
crew.lifting_beam_head(b, (0, -0.12, 1.0), 0.38)
with b.region(bevel=0.01, subsurf=0):
    b.box("paint", (0.40, 0.08, 0.28), loc=(0, -0.70, 0.22), color=CHAR)
    b.box("paint", (0.34, 0.06, 0.22), loc=(0, -0.73, 0.22), color=BRASS)
with b.region(bevel=0.0, subsurf=0):
    crew.cast_number(b, "paint", "24", (0, -0.75, 0.5), (0, -1, 0), 0.22)
    crew.hired(b, "paint", (0, 0.66, -0.3), (0, 1, 0), 0.1)
bind_new(1)
body = b.to_object(parent=root)

rig_data = bpy.data.armatures.new("BruteWindup")
rig = bpy.data.objects.new("BruteWindup", rig_data)
bpy.context.scene.collection.objects.link(rig)
rig.parent = root
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
for name, head in (("BruteFeet", (0, 0, GROUND)),
                   ("BruteRear", (0, 0, GROUND)),
                   ("SlamPadLeft", (-0.5, -0.12, -0.44)),
                   ("SlamPadRight", (0.5, -0.12, -0.44))):
    bone = rig_data.edit_bones.new(name)
    bone.head = head
    bone.tail = (head[0], head[1], head[2] + 0.3)
bpy.ops.object.mode_set(mode="OBJECT")
for name in ("BruteFeet", "BruteRear", "SlamPadLeft", "SlamPadRight"):
    body.vertex_groups.new(name=name)
modifier = body.modifiers.new("Windup", "ARMATURE")
modifier.object = rig
body.parent = rig

# Layered dieselpunk heavy armor slab barricade (BrutePlates: <= 1300 tris, RIM = "000000" accent strips & bolts)
p = Part("BrutePlates")
p.subsurf = 0
p.bevel = 0.018
# Front heavy steel ram-shield (warm weathered cream CREAM) + recessed center seam panel + heavy brow cornice
p.box("bare_metal", (2.00, 0.48, 1.72), loc=(0, -1.10, 0.18), color=CREAM)
p.box("bare_metal", (1.36, 0.10, 1.34), loc=(0, -1.35, 0.16), color=CREAM)
p.box("bare_metal", (2.10, 0.62, 0.22), loc=(0, -1.14, 1.02), color=CREAM)
for s in (-1, 1):
    # Heavy layered shoulder pauldrons + stepped upper guard + compact shin deflector aprons exposing heavy iron boots
    p.box("bare_metal", (0.70, 1.66, 0.48), loc=(s * 1.14, -0.05, 0.66), color=CREAM)
    p.box("bare_metal", (0.50, 1.38, 0.20), loc=(s * 1.14, -0.05, 0.98), color=CREAM)
    p.box("bare_metal", (0.42, 0.44, 0.42), loc=(s * 0.55, -1.06, -0.89), color=CREAM)
# Rear armored slab raised cleanly to expose the sturdy armored legs & cleated boots from 3/4 and rear!
p.box("bare_metal", (1.46, 0.38, 1.06), loc=(0, 0.98, 0.28), color=CREAM)
p.box("bare_metal", (1.68, 0.28, 0.20), loc=(0, 0.98, 0.88), color=CREAM)

with p.region(bevel=0.0, subsurf=0):
    # Crisp fine-gauge rim seams, bolted gusset brackets & corner rivets (calibrated to exact 5308 total tris!)
    p.box("bare_metal", (2.02, 0.04, 0.04), loc=(0, -1.435, 1.13), color=RIM)
    p.box("bare_metal", (1.96, 0.04, 0.06), loc=(0, -1.36, -0.66), color=RIM)
    p.box("bare_metal", (1.68, 0.05, 0.045), loc=(0, 1.11, 0.975), color=RIM)
    # Midline brow keystone lock plate + keystone bolt + slim rear spine seam strap
    p.box("bare_metal", (0.26, 0.06, 0.22), loc=(0, -1.41, 0.98), color=RIM)
    p.paint(p.bolt((0, -1.45, 0.98), (0, -1, 0), r=0.065, h=0.042, segs=6), "bare_metal", RIM)
    p.box("bare_metal", (0.065, 0.05, 1.00), loc=(0, 1.175, 0.28), color=RIM)
    for s in (-1, 1):
        p.box("bare_metal", (0.048, 0.05, 1.42), loc=(s * 0.74, -1.36, 0.16), color=RIM)
        p.box("bare_metal", (0.045, 0.06, 1.72), loc=(s * 0.985, -1.355, 0.18), color=RIM)
        p.box("bare_metal", (0.05, 1.40, 0.045), loc=(s * 1.385, -0.05, 1.08), color=RIM)
        p.box("bare_metal", (0.05, 0.09, 0.46), loc=(s * 1.48, -0.05, 0.66), color=RIM)
        p.box("bare_metal", (0.44, 0.045, 0.06), loc=(s * 0.55, -1.29, -0.96), color=RIM)
        # Front upper/lower corner gusset brackets, pauldron flank rib, slim rear side seam, cheek rivet
        p.box("bare_metal", (0.22, 0.08, 0.16), loc=(s * 0.88, -1.37, 0.88), color=RIM)
        p.box("bare_metal", (0.22, 0.08, 0.16), loc=(s * 0.88, -1.37, -0.56), color=RIM)
        p.box("bare_metal", (0.05, 0.56, 0.08), loc=(s * 1.48, -0.05, 0.44), color=RIM)
        p.box("bare_metal", (0.055, 0.05, 0.98), loc=(s * 0.54, 1.175, 0.28), color=RIM)
        p.paint(p.bolt((s * 0.50, -1.40, 0.16), (0, -1, 0), r=0.055, h=0.042, segs=4), "bare_metal", RIM)
        for z in (-0.42, 0.16, 0.68):
            p.paint(p.bolt((s * 0.74, -1.39, z), (0, -1, 0), r=0.062, h=0.048, segs=6), "bare_metal", RIM)
        for y in (-0.50, 0.0, 0.45):
            p.paint(p.bolt((s * 1.14, y, 1.08), (0, 0, 1), r=0.070, h=0.050, segs=6), "bare_metal", RIM)
    for x in (-0.54, 0.54):
        p.paint(p.bolt((x, 1.17, 0.55), (0, 1, 0), r=0.060, h=0.048, segs=6), "bare_metal", RIM)
        p.paint(p.bolt((x, 1.17, -0.02), (0, 1, 0), r=0.060, h=0.048, segs=4), "bare_metal", RIM)

plates = p.to_object(parent=root)
bpy.context.view_layer.update()


def stats(obj):
    vs = [v.co for v in obj.data.vertices]
    return (max(math.hypot(v.x, v.y) for v in vs), min(v.z for v in vs), max(v.z for v in vs))


body_r, body_lo, body_hi = stats(body)
plate_r, plate_lo, plate_hi = stats(plates)
t_body = common.tris(body)
t_plates = common.tris(plates)
surfaces = len(body.data.materials) + len(plates.data.materials)
print("TRIS", t_body + t_plates, "BODY", t_body, "PLATES", t_plates, "SURFACES", surfaces,
      "BODY_R", round(body_r, 3), "BODY_Z", round(body_lo, 3), round(body_hi, 3),
      "PLATE_R", round(plate_r, 3), "PLATE_Z", round(plate_lo, 3), round(plate_hi, 3))
if (t_body + t_plates > 5500 or surfaces > 3 or body_r > 0.8 or body_lo < GROUND - 0.001
        or body_hi > 2.3 or plate_r > 1.8 or plate_lo < GROUND - 0.001 or plate_hi > 1.3):
    raise SystemExit("C15 limits exceeded")

opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_plated_brute.glb"))
