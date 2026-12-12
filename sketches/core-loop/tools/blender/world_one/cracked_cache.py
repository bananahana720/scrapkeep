"""Headless recipe for the destructible cracked cache: assets/models/world_one/cracked_cache.glb.

Rebuilt against approved PR-01C 4-angle NB3 turnaround (`interactable_cracked_cache_ref.png`):
- Complete palette & silhouette overhaul from flat teal box into a weathered warm grey/sandstone
  concrete masonry vault chest (`#aba79b` / `#b4aea0`)
- 4 full-height L-shaped dark-iron corner angle guards wrapping every vertical corner
- Hammered-copper horizontal retaining straps wrapping side & rear faces plus central front clasp
- 4 heavy riveted rear lid barrel hinges along the back upper rim (kills blank rear face)
- Thick overhanging beveled stone slab roof lid with notched/chipped corners & iron corner brackets
- Deep 3D V-carved jagged front fissures with warm glowing molten amber-gold core (`#ffb845`)
  shining unmistakably from behind the fractured stone slabs
- Armored inner CacheChest (retaining verdigris `petrol` panels for colour-language test) with
  copper bands & forged-iron padlock/hasp, beveled CacheLid, and stepped CachePedestal
- Preserves all 6 named parts (`CacheShell`, `CacheRoof`, `CacheWall`, `CacheChest`, `CacheLid`,
  `CachePedestal`), pivots, collider envelopes, and budget (<= 1100 T / <= 2100 V / == 6 D).

  nice -n 10 blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/world_one/cracked_cache.py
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
    ao_reach=0.22,
    ao_strength=0.38,
    edge=0.14,
    bake_keep=(common.rgba("petrol"), common.rgba("ffb845"), common.rgba("e59630")),
)

STONE_LT = "b5afa1"
STONE_MID = "aba79b"
STONE_DK = "8f8a7f"
STONE_DEEP = "5e5a53"
IRON = "262928"
IRON_HI = "3c403e"
COPPER_DK = "85512b"
AMBER_CORE = "ffb845"
AMBER_MID = "e59630"


def g(x, y, z):
    return (x, -z, y)


def box(p, size, at, color, slot="device_metal"):
    return p.box(slot, (size[0], size[2], size[1]), loc=g(*at), color=color)


def panel(p, outline, depth, at, color, slot="device_metal", side_color=None):
    return p.prism(
        slot,
        outline,
        depth,
        matrix=common.mtx(g(*at), (math.pi / 2, 0, 0)),
        color=color,
        side_slot=slot if side_color is not None else None,
        side_color=side_color,
    )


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


root = common.empty("CrackedCache")

# 1. CacheShell (device_concrete — 1 draw): sandstone-concrete vault walls, 4 full-height L-iron
#    corner angle guards, 2 ALIGNED continuous hammered-copper retaining straps at identical Y-heights
#    (y = 0.95 and y = 4.45) wrapping sides, rear, AND front cleanly into corner guards, plus 4 chunky
#    rear lid barrel hinges. Strictly fits activities_test.gd shell AABB (x in +-7.12, y in [-1.5, 6.0], z in [-6.35, 6.20]).
p = Part("CacheShell")
# Side & rear weathered sandstone-concrete masonry walls
for s in (-1, 1):
    box(p, (1.0, 7.5, 12.0), (s * 6.5, 2.25, 0.0), STONE_MID, "device_concrete")
    # 2 hammered-copper horizontal retaining straps at IDENTICAL heights (0.95, 4.45) across sides & rear
    for y_band in (0.95, 4.45):
        box(p, (1.18, 0.46, 12.14), (s * 6.5, y_band, 0.0), "copper", "device_concrete")
    # Recessed horizontal masonry course groove
    box(p, (1.06, 0.14, 11.8), (s * 6.5, 2.70, 0.0), STONE_DEEP, "device_concrete")
shutter = p.bm.verts.layers.int.new("shutter")
rear = list(box(p, (13.96, 7.5, 1.0), (0.0, 2.25, -5.5), STONE_MID, "device_concrete"))
for y_band in (0.95, 4.45):
    rear.extend(box(p, (14.18, 0.46, 1.18), (0.0, y_band, -5.5), "copper", "device_concrete"))
# 4 full-height L-shaped forged dark-iron corner angle guards strictly within x in +-7.12 and y in [-1.49, 5.99]
for sx in (-1, 1):
    for sz in (-1, 1):
        box(p, (0.90, 7.48, 0.28), (sx * 6.65, 2.25, sz * 5.98), IRON, "device_concrete")
        box(p, (0.28, 7.46, 0.90), (sx * 6.98, 2.25, sz * 5.65), IRON, "device_concrete")
# 4 chunky riveted rear lid barrel hinges cleanly inset clear of corner guards & within y <= 5.98, z >= -6.20
for x_h in (-4.65, -1.60, 1.60, 4.65):
    rear.extend(box(p, (0.86, 1.38, 0.20), (x_h, 5.20, -6.04), "copper", "device_concrete"))
    rear.extend(box(p, (1.02, 0.44, 0.26), (x_h, 5.74, -6.07), IRON, "device_concrete"))
for v in p.verts_of(rear):
    v[shutter] = 1
# The back drops into the floor on the two through routes. The frame stays put.
shell = finish(p)
shell.shape_key_add(name="Basis", from_mix=False)
opened = shell.shape_key_add(name="Open", from_mix=False)
mask = shell.data.attributes["shutter"]
for i, mark in enumerate(mask.data):
    if mark.value:
        opened.data[i].co.z = -1.5
shell.data.attributes.remove(mask)

# 2. CacheRoof (device_concrete — 1 draw): monolithic chipped overhanging stone vault lid slab + iron corner brackets
p = Part("CacheRoof")
panel(p, chamfer(14.6, 1.12, 0.28), 12.6, (0.0, 6.52, 0.0), STONE_LT, "device_concrete")
for sx in (-1, 1):
    for sz in (-1, 1):
        box(p, (1.20, 0.58, 1.20), (sx * 6.72, 6.38, sz * 5.72), IRON, "device_concrete")
finish(p)

# 3. CacheWall (device_concrete — 1 draw, pivot at (0, 2.25, 5.5)): tight jagged stone fractures
#    closing cleanly to all 4 edges (zero black top/bottom voids!) with intense molten amber-gold core glow
p = Part("CacheWall")
for y_band in (0.95, 4.45):
    box(p, (12.15, 0.46, 0.20), (0.0, y_band, 6.08), "copper", "device_concrete")
# Recessed backing plate painted deep molten amber-gold directly behind the tight branching fissures
box(p, (11.96, 7.46, 0.62), (0.0, 2.25, 5.42), AMBER_MID, "device_concrete")
box(p, (7.6, 5.6, 0.24), (-0.2, 2.25, 5.74), AMBER_CORE, "device_concrete")
# 4 tightly fitted fractured sandstone-concrete slabs leaving narrow (0.24-0.42 m) jagged V-cracks
# branching from the glowing central core (all 4 outer edges close cleanly!)
polys = [
    [(-6.0, -3.75), (-0.28, -3.75), (-0.65, -1.55), (-1.45, -0.35), (-3.85, 0.48), (-6.0, 0.12)],
    [(0.06, -3.75), (6.0, -3.75), (6.0, -0.15), (2.45, 0.35), (0.35, -0.45), (-0.25, -1.62)],
    [(-6.0, 0.38), (-3.80, 0.78), (-1.22, -0.02), (-0.42, 1.45), (-0.18, 3.75), (-6.0, 3.75)],
    [(0.12, 3.75), (0.18, 1.38), (0.58, -0.08), (2.52, 0.68), (6.0, 0.14), (6.0, 3.75)],
]
slab_tones = (STONE_MID, STONE_LT, STONE_LT, STONE_DK)
for poly, tone in zip(polys, slab_tones):
    panel(p, poly, 0.66, (0.0, 2.25, 5.78), tone, "device_concrete", side_color="3a2e22")
finish(p, (0, 2.25, 5.5))

# 4. CacheChest (device_metal — 1 draw, pivot at (0, 0, -3.8)): verdigris-paneled treasure vault chest
#    (retains exact Palette.VERDIGRIS on side_color="petrol" for device_props_asset_test!)
p = Part("CacheChest")
panel(p, chamfer(2.04, 1.20, 0.16), 1.44, (0, 0.60, -3.8), common.mix("petrol", "bone", 0.32), side_color="petrol")
box(p, (1.80, 0.14, 1.24), (0, 1.16, -3.8), IRON)
# Hammered-copper vertical retaining bands & bottom iron trim
for x in (-0.74, 0.74):
    box(p, (0.18, 1.06, 1.50), (x, 0.60, -3.8), "copper")
box(p, (2.12, 0.14, 1.52), (0, 0.07, -3.8), IRON)
# Forged-iron padlock & hasp plate on front face
box(p, (0.34, 0.42, 0.12), (0, 0.84, -3.04), IRON)
box(p, (0.20, 0.24, 0.14), (0, 0.78, -2.96), "copper")
box(p, (0.08, 0.10, 0.10), (0, 0.78, -2.90), IRON_HI)
finish(p, (0, 0, -3.8))

# 5. CacheLid (device_metal — 1 draw, pivot at (0, 1.35, -3.8))
p = Part("CacheLid")
panel(p, chamfer(2.14, 0.32, 0.08), 1.54, (0, 1.35, -3.8), common.mix("petrol", "bone", 0.34))
for x in (-0.74, 0.74):
    box(p, (0.18, 0.36, 1.58), (x, 1.35, -3.8), "copper")
box(p, (1.48, 0.08, 0.88), (0, 1.54, -3.8), IRON_HI)
finish(p, (0, 1.35, -3.8))

# 6. CachePedestal (device_metal — 1 draw)
p = Part("CachePedestal")
p.cyl("device_metal", 0.84, 0.66, 0.48, segs=8, loc=g(0, 0.24, 0), color=IRON)
p.ring("device_metal", 0.44, 0.72, 0.14, segs=8, loc=g(0, 0.54, 0), color="copper")
for s in (-1, 1):
    box(p, (0.16, 0.46, 0.30), (s * 0.50, 0.76, 0), IRON_HI)
finish(p)

bpy.context.view_layer.update()
tris = common.tri_total(root)
verts = sum(len(o.data.vertices) for o in common.tree(root) if o.type == "MESH")
draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
print("DEVICE_BUDGET", tris, "T", verts, "V", draws, "D")
if tris > 1100 or verts > 2100 or draws > 6:
    raise SystemExit("device budget exceeded")
opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "cracked_cache.glb"))
if opts["render"]:
    preview(opts["render"], "cracked_cache", 23, (0, 2.5, 0), (8.7, 1, 5))
