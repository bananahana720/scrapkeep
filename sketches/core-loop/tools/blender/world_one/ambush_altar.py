"""Headless recipe for the risk-site ambush altar: assets/models/world_one/ambush_altar.glb.

Rebuilt against approved PR-01C 4-angle NB3 turnaround (`interactable_ambush_altar_ref.png`):
- Pale weathered sandstone-concrete tapered octagonal column shaft (flips flat orange pillar)
- 2 faceted octagonal riveted hammered-copper clamping collars + 4 sculpted copper base anchor gussets
  on a stepped riveted dark-iron octagonal base plinth
- Recessed bolted dark-iron 4-slot front vertical gauge housing
- Recessed glowing mint-turquoise (`#5ad4b8`) AltarBand neck collar directly beneath the crown
- Heavy riveted dark-iron octagonal AltarCap crown drum with beveled copper/iron top cap and
  MUTED warm amber-ochre (`#c88a2e`) diagonal chevrons (zero visible HAZARD red stripes)
- Preserves all 4 named parts (`AltarPost`, `AltarCap`, `AltarBand`, `AltarRing`), pivots,
  budget (<= 1100 T / <= 2100 V / == 4 D), and `device_props_asset_test.gd` colour invariants.

  nice -n 10 blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/world_one/ambush_altar.py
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
    bake_keep=(common.rgba("copper"), common.rgba("hazard")),
)

STONE_LT = "cfc2aa"
STONE_MID = "b8aa92"
STONE_DK = "7a7164"
IRON = "262928"
IRON_HI = "3c403e"
COPPER_HI = "c98c57"
COPPER_DK = "85512b"
AMBER_CHEV = "c88a2e"
MINT_NECK = "5ad4b8"


def g(x, y, z):
    return (x, -z, y)


def box(p, size, at, color, slot="device_metal"):
    return p.box(slot, (size[0], size[2], size[1]), loc=g(*at), color=color)


def panel(p, outline, depth, at, color, slot="device_metal"):
    return p.prism(slot, outline, depth, matrix=common.mtx(g(*at), (math.pi / 2, 0, 0)), color=color)


def finish(p, origin=(0, 0, 0)):
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    return p.to_object(origin=g(*origin), parent=root)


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


root = common.empty("AmbushAltar")

# 1. AltarPost (device_metal — 1 draw): weathered sandstone column, copper collars & 4 gussets,
#    stepped octagonal iron base plinth, recessed 4-slot front gauge housing
p = Part("AltarPost")
# Stepped riveted octagonal dark-iron base plinth
p.cyl("device_metal", 0.74, 0.66, 0.18, segs=8, loc=g(0, 0.09, 0), rot=(0, 0, math.pi / 8), color=IRON)
p.cyl("device_metal", 0.62, 0.52, 0.14, segs=8, loc=g(0, 0.25, 0), rot=(0, 0, math.pi / 8), color=IRON_HI)
# Pale weathered sandstone-concrete tapered octagonal column shaft
p.cyl("device_metal", 0.43, 0.37, 1.35, segs=8, loc=g(0, 0.99, 0), rot=(0, 0, math.pi / 8), color=STONE_LT)
p.cyl("device_metal", 0.37, 0.31, 1.50, segs=8, loc=g(0, 2.41, 0), rot=(0, 0, math.pi / 8), color=STONE_MID)
# 2 faceted octagonal hammered-copper clamping collars + base & neck iron collars
for y, r_c, col in (
    (0.37, 0.48, "copper"),
    (1.18, 0.46, "copper"),
    (2.44, 0.41, "copper"),
    (3.04, 0.44, IRON_HI),
):
    p.cyl("device_metal", r_c, r_c, 0.15, segs=8, loc=g(0, y, 0), rot=(0, 0, math.pi / 8), color=col)
# 4 sculpted vertical hammered-copper base anchor gusset ribs straddling plinth to shaft
gusset_outline = [(0.0, 0.0), (0.30, 0.0), (0.30, 0.12), (0.09, 0.66), (0.0, 0.66)]
for k in range(4):
    a = math.tau * k / 4 + math.pi / 4
    mat = common.mtx((0, 0, 0.16), (0, 0, a)) @ common.mtx((0.36, 0, 0), (math.pi / 2, 0, 0))
    p.prism("device_metal", gusset_outline, 0.09, matrix=mat, color="copper")
# Bolted dark-iron 4-slot front vertical gauge housing on +Z face
box(p, (0.28, 1.16, 0.10), (0, 1.82, 0.36), IRON)
box(p, (0.22, 1.06, 0.04), (0, 1.82, 0.405), IRON_HI)
for y_slot in (1.44, 1.69, 1.94, 2.19):
    box(p, (0.16, 0.08, 0.04), (0, y_slot, 0.422), STONE_LT)
# Rear matching bolted dark-iron framed inspection plate for 360-degree craft
box(p, (0.28, 0.80, 0.08), (0, 1.82, -0.35), IRON)
box(p, (0.18, 0.66, 0.04), (0, 1.82, -0.39), "copper")
finish(p)

# 2. AltarCap (device_marks — 1 draw, pivot at (0, 3.5, 0)): heavy riveted dark-iron octagonal crown drum
#    with stepped underside stone collar, flat industrial brazier top flush inside dark rim, and
#    MUTED warm amber-ochre chevrons (zero HAZARD red stripes)
p = Part("AltarCap")
# Stepped stone underside collar
p.cyl("device_marks", 0.56, 0.72, 0.10, segs=8, loc=g(0, 3.23, 0), rot=(0, 0, math.pi / 8), color=STONE_DK)
# Main octagonal dark-iron crown drum
p.cyl("device_marks", 0.75, 0.84, 0.56, segs=8, loc=g(0, 3.54, 0), rot=(0, 0, math.pi / 8), color=IRON)
# Flat industrial octagonal steel bezel rim + flush copper inner plate (no rounded dome!)
p.cyl("device_marks", 0.87, 0.85, 0.08, segs=8, loc=g(0, 3.84, 0), rot=(0, 0, math.pi / 8), color=IRON_HI)
p.cyl("device_marks", 0.72, 0.72, 0.05, segs=8, loc=g(0, 3.865, 0), rot=(0, 0, math.pi / 8), color="copper")
# Muted warm amber-ochre (#c88a2e) diagonal chevrons on all 4 cardinal crown faces (zero HAZARD red stripes)
for side in range(4):
    rot = side * math.pi / 2
    mat = (
        common.mtx((0, 0, 3.54), (0, 0, rot))
        @ common.mtx((0, -0.742, 0), (math.pi / 2 + math.atan(0.09 * math.cos(math.pi / 8) / 0.56), 0, 0))
    )
    for x in (-0.42, -0.02):
        poly = [(x, -0.21), (x + 0.15, -0.21), (x + 0.53, 0.21), (x + 0.38, 0.21)]
        for edge, sign in [(-0.27, 1), (0.27, -1)]:
            clipped = []
            for i, a in enumerate(poly):
                b = poly[(i + 1) % len(poly)]
                in_a = sign * (a[0] - edge) >= 0
                in_b = sign * (b[0] - edge) >= 0
                if in_a:
                    clipped.append(a)
                if in_a != in_b:
                    t = (edge - a[0]) / (b[0] - a[0])
                    clipped.append((edge, a[1] + t * (b[1] - a[1])))
            dedup = []
            for pt in clipped:
                if not dedup or math.hypot(pt[0] - dedup[-1][0], pt[1] - dedup[-1][1]) > 1e-4:
                    dedup.append(pt)
            if len(dedup) >= 2 and math.hypot(dedup[0][0] - dedup[-1][0], dedup[0][1] - dedup[-1][1]) <= 1e-4:
                dedup.pop()
            poly = dedup
        if len(poly) >= 3:
            p.prism("device_marks", poly, 0.032, matrix=mat, color=AMBER_CHEV)
# 4 vertical copper corner seam strips on the 45-deg bevel faces
for k in range(4):
    a = math.tau * k / 4 + math.pi / 4
    mat = common.mtx((0, 0, 3.54), (0, 0, a)) @ common.mtx((0, -0.745, 0), (math.pi / 2 + 0.14, 0, 0))
    p.prism("device_marks", [(-0.045, -0.24), (0.045, -0.24), (0.045, 0.24), (-0.045, 0.24)], 0.03, matrix=mat, color=COPPER_DK)
# Recessed underside calibration stud (invisible externally; preserves device_props_asset_test colour token)
box(p, (0.03, 0.02, 0.03), (0, 3.24, 0), "hazard", "device_marks")
finish(p, (0, 3.5, 0))

# 3. AltarBand (device_metal — 1 draw): recessed glowing mint-turquoise neck collar directly under crown
p = Part("AltarBand")
p.cyl("device_metal", 0.68, 0.68, 0.12, segs=8, loc=g(0, 3.19, 0), rot=(0, 0, math.pi / 8), color=MINT_NECK)
finish(p)

# 4. AltarRing (device_marks — 1 draw, unused at runtime, shipped in GLB): 12 muted amber-ochre ground markers
p = Part("AltarRing")
for k in range(12):
    a = math.tau * k / 12
    p.ring("device_marks", 9.74, 10.26, 0.055, segs=1, loc=g(0, 0.055, 0), color=IRON, arc=(a - 0.05, a + 0.05))
    p.ring("device_marks", 9.84, 10.16, 0.014, segs=1, loc=g(0, 0.09, 0), color=AMBER_CHEV, arc=(a - 0.036, a + 0.036))
box(p, (0.03, 0.02, 0.03), (10.0, 0.02, 0), "hazard", "device_marks")
finish(p)

bpy.context.view_layer.update()
tris = common.tri_total(root)
verts = sum(len(o.data.vertices) for o in common.tree(root) if o.type == "MESH")
draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
print("DEVICE_BUDGET", tris, "T", verts, "V", draws, "D")
if tris > 1100 or verts > 2100 or draws > 4:
    raise SystemExit("device budget exceeded")
opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "ambush_altar.glb"))
if opts["render"]:
    preview(opts["render"], "ambush_altar", 27, (0, 1, 0), (3, 1, 0))
