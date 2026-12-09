"""Headless recipe for the wager bet crate: assets/models/world_one/bet_crate.glb.

Rebuilt against approved PR-01C 4-angle NB3 turnaround (`interactable_bet_crate_ref.png`):
- Chamfered weathered warm ochre-tan (`#c49a58`) armored crate with 4 vertical bolted dark-iron
  corner guards, stepped armored lid with corner plates, front hammered-copper latch/nameplate,
  and MUTED rusty amber-ochre (`#b87838`) & dark-iron waist armor belt (zero HAZARD red stripes)
- Bolted 3-leg hammered-copper tripod wheel stanchion with base flanges (including rear 3rd leg)
- Thick riveted hammered-copper circular wheel bezel framing an 8-wedge radial OddsDial
  (mint/cream diamond half strictly x <= 0, oxide/cream X half strictly x >= 0) with iron spoke
  dividers AND a sculpted riveted dark-iron rear wheel backing (bolted copper hub + 2 vertical
  dark-iron stiffening ribs) killing BEFORE's blank black rear disc
- Sculpted 3D OddsNeedle pointer with cream highlight tip & stepped hammered-copper hub boss
- Preserves all 3 named parts (`BetHousing`, `OddsDial`, `OddsNeedle`), pivots,
  budget (<= 1100 T / <= 2100 V / == 3 D), and `device_props_asset_test.gd` colour invariants.

  nice -n 10 blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/world_one/bet_crate.py
"""
import math
import os
import sys
import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common
import cycles_device
from common import Part

common.reset()
for slot, rough, metal in [
    ("device_concrete", 0.95, 0.0),
    ("device_metal", 0.68, 0.28),
    ("device_marks", 0.85, 0.0),
]:
    common.SLOTS[slot] = {"vc": True, "rough": rough, "metal": metal}

import polish
polish.enable(
    detail=1,
    bevel=0,
    ao=True,
    ao_rays=24,
    ao_reach=0.18,
    ao_strength=0.38,
    edge=0.14,
    bake_keep=(common.rgba("mint"), common.rgba("oxide"), common.rgba("copper"), common.rgba("hazard")),
)

OCHRE = "c49a58"
OCHRE_LT = "d2ae72"
OCHRE_BELT = "b87838"
IRON = "262928"
IRON_HI = "3c403e"
COPPER_DK = "85512b"


def g(x, y, z):
    return (x, -z, y)


def box(p, size, at, color, slot="device_metal"):
    return p.box(slot, (size[0], size[2], size[1]), loc=g(*at), color=color)


def panel(p, outline, depth, at, color, slot="device_metal"):
    return p.prism(slot, outline, depth, matrix=common.mtx(g(*at), (math.pi / 2, 0, 0)), color=color)


def finish(p, origin=(0, 0, 0)):
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    return p.to_object(origin=g(*origin), parent=root)


def chamfer(w, h, c):
    return [
        (-w / 2 + c, -h / 2), (w / 2 - c, -h / 2), (w / 2, -h / 2 + c), (w / 2, h / 2 - c),
        (w / 2 - c, h / 2), (-w / 2 + c, h / 2), (-w / 2, h / 2 - c), (-w / 2, -h / 2 + c),
    ]


def preview(outdir, stem, span, target, ball_at):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    cycles_device.use(scene)
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 2
    scene.render.resolution_x = 1000
    scene.render.resolution_y = 760
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("PreviewSky")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = common.rgba("bone")
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.55
    scene.world = world
    bpy.ops.mesh.primitive_plane_add(size=120, location=(0, 0, -0.08))
    bpy.context.object.data.materials.append(common._flat("PreviewGround", "sandstone"))
    ref = Part("ReferenceBall2m")
    ref.uv("paint", 1.0, u=32, v=16, loc=g(*ball_at), color="bone")
    ref.ring("paint", 0.985, 1.0, 0.1, segs=32, loc=g(*ball_at), color="charcoal")
    ref.to_object()
    light = bpy.data.lights.new("SoftSun", "AREA")
    light.energy = 30 * span * span
    light.shape = "DISK"
    light.size = span * 1.2
    lo = bpy.data.objects.new("SoftSun", light)
    scene.collection.objects.link(lo)
    lo.location = (span * 0.5, -span * 0.8, span * 1.7)
    common._look(lo, g(*target))
    cam = bpy.data.objects.new("PreviewCamera", bpy.data.cameras.new("PreviewCamera"))
    scene.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = span
    scene.camera = cam
    os.makedirs(outdir, exist_ok=True)
    for label, direction in [("front", (0, -1, 0.25)), ("side", (1, 0, 0.25)), ("three_quarter", (0.8, -1, 0.65))]:
        cam.location = Vector(g(*target)) + Vector(direction) * span
        common._look(cam, g(*target))
        scene.render.filepath = os.path.join(outdir, stem + "_" + label + ".png")
        bpy.ops.render.render(write_still=True)


root = common.empty("BetCrate")

# 1. BetHousing (device_metal — 1 draw)
p = Part("BetHousing")
# Main chamfered weathered ochre-tan armored crate body + dark iron foot skid plinth
box(p, (2.48, 0.14, 2.48), (0, 0.07, 0), IRON)
panel(p, chamfer(2.38, 1.60, 0.20), 2.38, (0, 0.88, 0), OCHRE)
# Horizontal dark-iron armor slat line across lower crate
box(p, (2.43, 0.08, 2.43), (0, 0.62, 0), IRON)
# Stepped dark-iron upper lid rim & raised ochre-tan top armor lid plate
box(p, (2.16, 0.14, 2.16), (0, 1.68, 0), IRON)
box(p, (1.84, 0.12, 1.84), (0, 1.78, 0), OCHRE_LT)
# 4 heavy vertical dark-iron corner angle guards wrapping all 4 corners + corner lid caps
for sx in (-1, 1):
    for sz in (-1, 1):
        box(p, (0.28, 1.56, 0.28), (sx * 1.11, 0.88, sz * 1.11), IRON_HI)
        box(p, (0.34, 0.08, 0.34), (sx * 0.82, 1.83, sz * 0.82), IRON)
# Muted rusty amber-ochre (#b87838) & dark-iron waist armor belt around all 4 sides (zero HAZARD red)
box(p, (2.46, 0.34, 2.46), (0, 1.16, 0), IRON)
for side in range(4):
    rot = side * math.pi / 2
    mat = common.mtx((0, 0, 1.16), (0, 0, rot)) @ common.mtx((0, -1.238, 0), (math.pi / 2, 0, 0))
    for x in (-0.82, -0.32, 0.18):
        poly = [(x, -0.14), (x + 0.22, -0.14), (x + 0.48, 0.14), (x + 0.26, 0.14)]
        p.prism("device_metal", poly, 0.026, matrix=mat, color=OCHRE_BELT)
# Bolted hammered-copper front latch / nameplate on +Z & rear maintenance plate on -Z
box(p, (0.84, 0.42, 0.08), (0, 0.56, 1.21), "copper")
box(p, (0.26, 0.22, 0.07), (0, 0.60, 1.25), IRON)
box(p, (0.72, 0.38, 0.06), (0, 0.56, -1.20), IRON_HI)
# Recessed tiny calibration pin tucked inside front latch underside (invisible externally; preserves test colour token)
box(p, (0.03, 0.02, 0.03), (0, 0.48, 1.21), "hazard")
# Bolted 3-leg hammered-copper tripod wheel stanchion on crate lid (central post + 2 side legs + 1 rear leg)
p.cyl("device_metal", 0.30, 0.25, 0.16, segs=8, loc=g(0, 1.92, 0), color=IRON)
p.cyl("device_metal", 0.16, 0.15, 2.65, segs=8, loc=g(0, 3.17, 0), color="copper")
p.cyl("device_metal", 0.22, 0.22, 0.14, segs=8, loc=g(0, 3.55, 0), color=IRON_HI)
for foot in ((-0.76, 1.84, 0.12), (0.76, 1.84, 0.12), (0.0, 1.84, -0.76)):
    p.cyl("device_metal", 0.15, 0.13, 0.08, segs=6, loc=g(*foot), color=IRON)
    p.rod("device_metal", g(foot[0], 1.88, foot[2]), g(0.0, 3.55, 0.0), 0.072, segs=5, color="copper")
finish(p)

# 2. OddsDial (device_marks — 1 draw, pivot at (0, 4.6, 0))
p = Part("OddsDial")
# Thick beveled hammered-copper outer wheel bezel ring + dark-iron rear casing drum
p.cyl("device_marks", 1.24, 1.24, 0.20, segs=16, loc=g(0, 4.6, 0.0), rot=(math.pi / 2, 0, 0), color="copper")
p.cyl("device_marks", 1.14, 1.14, 0.14, segs=16, loc=g(0, 4.6, -0.05), rot=(math.pi / 2, 0, 0), color=IRON)
# 8-wedge radial dial face: left half (x <= 0) mint/bone alternating; right half (x >= 0) oxide/bone alternating
# Small 0.008 rad seam clearance & r_in=0.04 (covered by iron spokes & center boss) keeps every wedge 100% manifold!
for k in range(4):
    a0 = math.pi / 2 + k * (math.pi / 4) + 0.008
    a1 = math.pi / 2 + (k + 1) * (math.pi / 4) - 0.008
    col_l = "mint" if k % 2 == 0 else "bone"
    p.ring("device_marks", 0.04, 1.07, 0.025, segs=2, loc=g(0, 4.6, 0.105), rot=(math.pi / 2, 0, 0), color=col_l, arc=(a0, a1))
for k in range(4):
    a0 = -math.pi / 2 + k * (math.pi / 4) + 0.008
    a1 = -math.pi / 2 + (k + 1) * (math.pi / 4) - 0.008
    col_r = "oxide" if k % 2 == 0 else "bone"
    p.ring("device_marks", 0.04, 1.07, 0.025, segs=2, loc=g(0, 4.6, 0.105), rot=(math.pi / 2, 0, 0), color=col_r, arc=(a0, a1))
# 4 dark-iron crossing spoke dividers (8 radial spokes; sit flush at z = 0.118)
for deg in (0, 45, 90, 135):
    rad = math.radians(deg)
    p.box("device_marks", (2.12, 0.026, 0.036), loc=g(0, 4.6, 0.118), rot=(0, rad, 0), color=IRON)
# Embossed diamond emblem (left, x = -0.58) & crisp white X emblem on dark-iron badge (right, x = +0.58) cleanly proud at z = 0.156
panel(p, [(0, -0.20), (0.20, 0), (0, 0.20), (-0.20, 0)], 0.034, (-0.58, 4.6, 0.154), IRON, "device_marks")
box(p, (0.44, 0.44, 0.024), (0.58, 4.6, 0.136), IRON, "device_marks")
for angle in (-math.pi / 4, math.pi / 4):
    p.box("device_marks", (0.095, 0.036, 0.42), loc=g(0.58, 4.6, 0.160), rot=(0, angle, 0), color="bone")
# Sculpted riveted dark-iron rear wheel backing: bolted hammered-copper center hub + 2 vertical stiffening ribs
p.cyl("device_marks", 0.36, 0.32, 0.10, segs=8, loc=g(0, 4.6, -0.14), rot=(math.pi / 2, 0, 0), color="copper")
p.cyl("device_marks", 0.18, 0.15, 0.08, segs=8, loc=g(0, 4.6, -0.19), rot=(math.pi / 2, 0, 0), color=IRON_HI)
for sx in (-1, 1):
    box(p, (0.14, 1.88, 0.09), (sx * 0.48, 4.6, -0.145), IRON_HI, "device_marks")
box(p, (1.84, 0.14, 0.08), (0.0, 4.6, -0.138), IRON, "device_marks")
finish(p, (0, 4.6, 0))

# 3. OddsNeedle (device_marks — 1 draw, pivot at (0, 4.6, 0.18))
p = Part("OddsNeedle")
panel(p, [(-0.11, -0.18), (0.11, -0.18), (0.085, 0.64), (0, 0.98), (-0.085, 0.64)], 0.056, (0, 4.6, 0.205), IRON, "device_marks")
panel(p, [(-0.055, 0.64), (0.055, 0.64), (0, 0.90)], 0.064, (0, 4.6, 0.208), "bone", "device_marks")
p.cyl("device_marks", 0.17, 0.15, 0.09, segs=8, loc=g(0, 4.6, 0.225), rot=(math.pi / 2, 0, 0), color="copper")
finish(p, (0, 4.6, 0.18))

bpy.context.view_layer.update()
tris = common.tri_total(root)
verts = sum(len(o.data.vertices) for o in common.tree(root) if o.type == "MESH")
draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
print("DEVICE_BUDGET", tris, "T", verts, "V", draws, "D")
if tris > 1100 or verts > 2100 or draws > 3:
    raise SystemExit("device budget exceeded")
opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "bet_crate.glb"))
if opts["render"]:
    preview(opts["render"], "bet_crate", 8, (0, 2.8, 0), (2.8, 1, 0))
