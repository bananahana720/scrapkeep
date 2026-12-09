"""ELS: measured Fleet lamp crew, dressed as the Dig's floodlight rig. Godot metres, +Z attack facing.

WORLD-ROSTERS.md: the lamp swarm becomes the floodlight rig, the Dig crew that throws the light
that plates its pack. Alternating petrol/cream riveted barrel turret with bolted charcoal waist
and shoulder straps, miner fox in brimmed headlamp helmet, rear bolted generator junction box
with curving power conduit cables, collared beacon mast, and three floodlight booms with deep
beveled housings, inset bone bezels, and louver shutters.
Geometry contract preserved (tests/enemy_lamp_swarm_asset_test.gd): exact 50-vert barrel core
(tallest island), bones, sockets, rest positions, bulb/hood/shutter sizes, 1.6 m formation.
Run: blender -b --python <this file> -- [--out file.glb] [--render directory]
"""
import json
import math
import os
import struct
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import common
import cycles_device
import polish
from common import Part
import fleet_crew

common.reset()
polish.enable(detail=2, bevel=0.022, fit=True, edge=0.0, ao_strength=0.48)
common.SLOTS["fleet_paint"] = {"vc": True, "rough": 0.78}
common.SLOTS["working_tool"] = {"vc": True, "rough": 0.46, "metal": 0.35}
root = common.empty("LampSwarm")

STEEL = "53686d"
WORN = "a8aaa3"
CHAR = "charcoal"
DARK = "242a28"
BRASS = "brass"


def g(x, y, z):
    return Vector((x, -z, y))


REST = [Vector((math.cos(math.tau * i / 3) * 1.3, 1.6,
                math.sin(math.tau * i / 3) * 1.3)) for i in range(3)]
body = Part("LampCrewBody")

# Exact-contract 5-ring x 10-seg core shell (50 verts, radial == 0.8, Y -1.1..1.1, tallest island!).
with body.region(bevel=0, subsurf=0):
    rows = []
    for y, radius in [(-1.1, 0.32), (-0.9, 0.56), (-0.3, 0.8), (0.55, 0.74), (1.1, 0.46)]:
        rows.append([body.bm.verts.new(g(radius * math.cos(k * math.tau / 10), y,
                                         radius * math.sin(k * math.tau / 10))) for k in range(10)])
    for j in range(len(rows) - 1):
        for k in range(10):
            face = body.bm.faces.new((rows[j][k], rows[j][(k + 1) % 10],
                                      rows[j + 1][(k + 1) % 10], rows[j + 1][k]))
            if j == 0:
                col = CHAR
            else:
                col = "petrol" if k % 2 == 0 else "bone"
            body.paint([face], "fleet_paint", col)
    body.paint([body.bm.faces.new(list(reversed(rows[0]))), body.bm.faces.new(rows[-1])],
               "fleet_paint", CHAR)

# Bolted charcoal waist strap, lower stability cleats, shoulder armor plates, rivets, and miner arms.
for side in (-1, 1):
    # Chunky lower stability feet/cleats strictly inside core r<=0.8, Y in [-1.1, 1.1]
    body.box("fleet_paint", (0.28, 0.40, 0.22), loc=g(side * 0.38, -0.74, 0.30), color=CHAR)
    with body.region(bevel=0, subsurf=0, detail=1):
        body.box("fleet_paint", (0.20, 0.30, 0.06), loc=g(side * 0.38, -0.92, 0.30), color=STEEL)
    with body.region(bevel=0, subsurf=1, detail=1):
        body.rod("fleet_paint", g(side * 0.43, 0.72, 0.20), g(side * 0.23, 0.63, 0.53),
                 0.092, segs=5, color="oxide")
        body.uv("fleet_paint", 0.115, u=6, v=4, loc=g(side * 0.23, 0.63, 0.53), color=CHAR)
    # Bolted slate shoulder armor plates + rivets
    with body.region(bevel=0.012, detail=1):
        body.box("fleet_paint", (0.40, 0.56, 0.12), loc=g(side * 0.48, 0.85, 0.0),
                 rot=(0, side * 0.34, 0), color=STEEL)
    with body.region(bevel=0, subsurf=0, detail=1):
        body.box("fleet_paint", (0.12, 0.036, 0.11), loc=g(side * 0.40, 0.35, 0.59), color=CHAR)
        for dz in (-0.18, 0.18):
            body.cyl("fleet_paint", 0.024, 0.024, 0.03, segs=5,
                     loc=g(side * 0.54, 0.90, dz), color=WORN)

with body.region(bevel=0, subsurf=0, detail=1):
    # Front control console / brass switch bar gripped by miner paws
    body.box("fleet_paint", (0.34, 0.075, 0.14), loc=g(0, 0.64, 0.56), color=CHAR)
    body.box("fleet_paint", (0.22, 0.082, 0.055), loc=g(0, 0.64, 0.57), color=BRASS)
    # Raised bolted charcoal waist & lower trim bands + rivets (strictly r<=0.790)
    body.ring("fleet_paint", 0.67, 0.745, 0.10, segs=10, loc=g(0, 0.55, 0), color=CHAR)
    body.ring("fleet_paint", 0.71, 0.778, 0.065, segs=10, loc=g(0, -0.28, 0), color=CHAR)
    for k in range(10):
        a = math.tau * k / 10.0
        body.cyl("fleet_paint", 0.018, 0.018, 0.020, segs=5,
                 loc=g(0.742 * math.cos(a), 0.55, 0.742 * math.sin(a)),
                 rot=(0, math.pi / 2, a), color=WORN)
        body.cyl("fleet_paint", 0.018, 0.018, 0.020, segs=5,
                 loc=g(0.774 * math.cos(a), -0.28, 0.774 * math.sin(a)),
                 rot=(0, math.pi / 2, a), color=WORN)

core_points = [v.co.copy() for v in body.bm.verts]
assert max(math.hypot(v.x, v.y) for v in core_points) <= 0.800001
assert min(v.z for v in core_points) >= -1.100001 and max(v.z for v in core_points) <= 1.100001
print("ELS core: radial %.6f m, Y %.6f..%.6f m" % (max(math.hypot(v.x, v.y) for v in core_points),
      min(v.z for v in core_points), max(v.z for v in core_points)))

# Miner fox in brimmed headlamp helmet (with dark ear tips and collar ring).
fleet_crew.head(body, (0, 1.3, 0), r=0.34, hat="helmet")
with body.region(bevel=0, subsurf=0, detail=1):
    body.ring("fleet_paint", 0.28, 0.39, 0.075, segs=10, loc=g(0, 1.02, 0), color="bone")

# Rear bolted square steel generator/junction box with cooling louvers, corner bolts & hazard badge.
with body.region(bevel=0.014, detail=1):
    body.box("fleet_paint", (0.64, 0.38, 0.64), loc=g(0, 0.45, -0.88), color=STEEL)
with body.region(bevel=0, subsurf=0, detail=1):
    body.box("fleet_paint", (0.50, 0.04, 0.48), loc=g(0, 0.45, -1.07), color="bone")
    for yy in (0.31, 0.45, 0.59):
        body.box("fleet_paint", (0.38, 0.045, 0.055), loc=g(0, yy, -1.08), color=CHAR)
    for sx in (-0.25, 0.25):
        for sy in (0.20, 0.70):
            body.cyl("fleet_paint", 0.024, 0.024, 0.03, segs=5,
                     loc=g(sx, sy, -1.075), rot=(math.pi / 2, 0, 0), color=CHAR)
    body.box("fleet_paint", (0.42, 0.06, 0.12), loc=g(0, 0.78, -0.88), color="hazard")

# Collared tall beacon mast (height 1.60 < 2.20 so core stays tallest island!) + hazard beacon bulb.
with body.region(bevel=0, subsurf=0, detail=1):
    body.rod("fleet_paint", g(0, 0.77, -0.90), g(0, 2.34, -0.90), 0.052, segs=8, color=CHAR)
    for yy, r_c in ((0.88, 0.09), (1.36, 0.08), (1.84, 0.08), (2.28, 0.095)):
        body.cyl("fleet_paint", r_c, r_c, 0.07, segs=8, loc=g(0, yy, -0.90), color=STEEL)
    body.cyl("fleet_paint", 0.125, 0.105, 0.055, segs=8, loc=g(0, 2.35, -0.90), color=CHAR)
    body.cyl("fleet_paint", 0.115, 0.085, 0.16, segs=8, loc=g(0, 2.45, -0.90), color="hazard")
    body.cyl("fleet_paint", 0.085, 0.065, 0.035, segs=8, loc=g(0, 2.54, -0.90), color=CHAR)

common.empty("LampHead", loc=g(0, 1.3, 0), parent=root)

# Three collared steel booms + 3D curving rubber conduit cables from junction box to booms!
for i, rest in enumerate(REST):
    shoulder = Vector((rest.x * 0.25, 0.87, rest.z * 0.25))
    assert 0.9 <= (rest - shoulder).length <= 1.3
    mid = shoulder.lerp(rest, 0.5)
    with body.region(bevel=0, subsurf=0, detail=1):
        body.rod("fleet_paint", g(*shoulder), g(*rest), 0.044, segs=6, color="petrol")
        body.cyl("fleet_paint", 0.085, 0.085, 0.10, segs=6, loc=g(*shoulder), color=CHAR)
        body.cyl("fleet_paint", 0.068, 0.068, 0.09, segs=6, loc=g(*mid), color=STEEL)
        # 2-segment curved conduit cable from rear junction box top to boom midpoint (each < 1.2 m!)
        j_pt = Vector((rest.x * 0.16, 0.72, -0.82))
        arc_pt = Vector((rest.x * 0.42, 0.98, (rest.z * 0.35 - 0.82) * 0.5))
        boom_pt = shoulder.lerp(rest, 0.72) + Vector((0, -0.07, 0))
        body.rod("fleet_paint", g(*j_pt), g(*arc_pt), 0.026, segs=5, color=DARK)
        body.rod("fleet_paint", g(*arc_pt), g(*boom_pt), 0.026, segs=5, color=DARK)
    common.empty("LampArm%d" % i, loc=g(*shoulder), parent=root)

bmesh.ops.recalc_face_normals(body.bm, faces=body.bm.faces[:])
body_obj = body.to_object(parent=root)

# Exact-contract LampRig skeleton.
rig_data = bpy.data.armatures.new("LampRig")
rig = bpy.data.objects.new("LampRig", rig_data)
bpy.context.scene.collection.objects.link(rig)
rig.parent = root
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")


def bone(name, at, parent=None):
    b = rig_data.edit_bones.new(name)
    b.head = g(*at)
    b.tail = b.head + Vector((0, 0, 0.1))
    b.align_roll(Vector((0, -1, 0)))
    if parent:
        b.parent = rig_data.edit_bones[parent]
    return b


bone("lamp_root", (0, 0, 0))
for i, rest in enumerate(REST):
    base = "LampBulb%d" % i
    bone(base, rest, "lamp_root")
    bone("LampHood%d" % i, rest, base)
    bone("LampLens%d" % i, rest, base)
    for suffix, side in [("", -1), ("B", 1)]:
        bone("LampShutter%d%s" % (i, suffix), rest + Vector((side * 0.10, 0, 0.15)), base)
bpy.ops.object.mode_set(mode="OBJECT")
rig.select_set(False)

# Sculpted floodlight heads (strictly preserving LampBulb/Hood/Lens/Shutter bounds + 100% manifold!).
lamps = Part("LampAssembly")
lamps.bevel = 0.010
deform = lamps.bm.verts.layers.deform.verify()
groups = []


def weighted(name, draw):
    if name not in groups:
        groups.append(name)
    before = set(lamps.bm.verts)
    draw()
    for vert in lamps.bm.verts:
        if vert not in before:
            vert[deform][groups.index(name)] = 1.0


for i, rest in enumerate(REST):
    # Tapered octagonal floodlight housing: exact size.x=0.60, size.y=0.60, end.y=1.90, formation==1.60000!
    housing = [(-0.22, 0.14), (0.22, 0.14), (0.30, 0.0), (0.27, -0.05), (-0.27, -0.05), (-0.30, 0.0)]
    with lamps.region(bevel=0, subsurf=0, detail=1):
        weighted("LampBulb%d" % i, lambda rest=rest: lamps.prism("working_tool", housing, 0.60,
                   matrix=Matrix.Translation(g(*rest)), color=CHAR))
        # Cooling fins on rear of floodlight box (strictly inside size.x<=0.52, size.y<=0.54, formation<=1.58)
        for dy in (-0.16, 0.0, 0.16):
            weighted("LampBulb%d" % i, lambda rest=rest, dy=dy: lamps.box("working_tool", (0.38, 0.04, 0.05),
                       loc=g(*(rest + Vector((0, dy, -0.15)))), color=STEEL))
        # Mounting yoke bracket at bottom of housing (inside y>=1.32)
        weighted("LampBulb%d" % i, lambda rest=rest: lamps.box("working_tool", (0.20, 0.14, 0.08),
                   loc=g(*(rest + Vector((0, -0.24, -0.05)))), color=WORN))
    # Inset bone hexagonal bezel (exact radius <= 0.28 <= 0.30, size.z == 0.18!)
    with lamps.region(bevel=0, subsurf=0, detail=1):
        weighted("LampHood%d" % i, lambda rest=rest: lamps.ring("fleet_paint", 0.175, 0.265, 0.18, segs=6,
                   loc=g(*(rest + Vector((0, 0, 0.09)))), rot=(math.pi / 2, math.pi / 6, 0), color="bone"))
        weighted("LampHood%d" % i, lambda rest=rest: lamps.ring("fleet_paint", 0.245, 0.285, 0.045, segs=6,
                   loc=g(*(rest + Vector((0, 0, 0.145)))), rot=(math.pi / 2, math.pi / 6, 0), color=STEEL))
    # Warm reflector dish + bright bone lens center (LampLens)
    with lamps.region(bevel=0, subsurf=0, detail=1):
        weighted("LampLens%d" % i, lambda rest=rest: lamps.cyl("working_tool", 0.16, 0.12, 0.024,
                   segs=8, loc=g(*(rest + Vector((0, 0, 0.055)))), rot=(math.pi / 2, 0, 0), color="hazard"))
        weighted("LampLens%d" % i, lambda rest=rest: lamps.cyl("working_tool", 0.115, 0.115, 0.016,
                   segs=8, loc=g(*(rest + Vector((0, 0, 0.072)))), rot=(math.pi / 2, 0, 0), color="f3f0e8"))
    # Barn-door shutters: exact size.x=0.10, size.y=0.24, size.z=0.030 <= 0.0331; 0.002 center seam -> 0 non-manifold!
    for suffix, side in [("", -1), ("B", 1)]:
        name = "LampShutter%d%s" % (i, suffix)
        with lamps.region(bevel=0, subsurf=0, detail=1):
            weighted(name, lambda rest=rest, side=side: lamps.box("working_tool", (0.10, 0.022, 0.24),
                      loc=g(*(rest + Vector((side * 0.052, 0, 0.146)))), color=CHAR))
            weighted(name, lambda rest=rest, side=side: lamps.box("working_tool", (0.032, 0.005, 0.21),
                      loc=g(*(rest + Vector((side * 0.064, 0, 0.1615)))), color="hazard"))
            weighted(name, lambda rest=rest, side=side: lamps.box("working_tool", (0.018, 0.004, 0.22),
                      loc=g(*(rest + Vector((side * 0.024, 0, 0.161)))), color=WORN))

bmesh.ops.recalc_face_normals(lamps.bm, faces=lamps.bm.faces[:])
lamp_obj = lamps.to_object(parent=root)
lamp_obj.parent = rig
for obj in (body_obj, lamp_obj):
    uv = obj.data.uv_layers.new(name="UVMap")
    for loop in obj.data.loops:
        pt = obj.data.vertices[loop.vertex_index].co
        uv.data[loop.index].uv = (pt.x * 0.25 + 0.5, pt.y * 0.25 + 0.5)
for name in groups:
    lamp_obj.vertex_groups.new(name=name)
modifier = lamp_obj.modifiers.new("RigidLamps", "ARMATURE")
modifier.object = rig

opts = common.args()
out = opts["out"] or os.path.join(common.MODELS, "world_two", "enemy_lamp_swarm.glb")
common.export(root, out)
data = open(out, "rb").read()
length = struct.unpack_from("<I", data, 12)[0]
doc = json.loads(data[20:20 + length])
prims = [p for mesh in doc["meshes"] for p in mesh["primitives"]]
triangles = sum(doc["accessors"][p["indices"]]["count"] // 3 for p in prims)
vertices = sum(doc["accessors"][p["attributes"]["POSITION"]]["count"] for p in prims)
assert triangles <= 7500 and vertices <= 11000 and len(prims) <= 3, (triangles, vertices, len(prims))
print("ELS geometry: %d T / %d V / %d D" % (triangles, vertices, len(prims)))


def preview(directory):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    cycles_device.use(scene)
    scene.cycles.samples = 16
    scene.cycles.use_denoising = True
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 4
    scene.render.resolution_x, scene.render.resolution_y = 960, 720
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "AgX"
    world = bpy.data.worlds.new("PreviewWorld")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.35, 0.38, 0.4, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.45
    scene.world = world
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, -1.1))
    bpy.context.object.data.materials.append(common._flat("Floor", "sandstone"))
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=1, location=(3.2, 0, -0.1))
    bpy.context.object.name = "ReferenceBall2m"
    bpy.context.object.data.materials.append(common._flat("ReferenceNeutral", "bone"))
    for name, loc, power, size in [("Key", (1, -4, 6), 1000, 5), ("Fill", (-4, 1, 3), 700, 4)]:
        light = bpy.data.objects.new(name, bpy.data.lights.new(name, "AREA"))
        scene.collection.objects.link(light)
        light.location = loc
        light.data.energy, light.data.shape, light.data.size = power, "DISK", size
        common._look(light, (0, 0, 0.5))
    cam = bpy.data.objects.new("PreviewCamera", bpy.data.cameras.new("PreviewCamera"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 6.9
    os.makedirs(directory, exist_ok=True)
    for label, direction, opened in [("front", (0, -10, 0), False), ("side", (10, 0, 0), False),
                                     ("three-quarter", (7, -10, 5), False), ("wind-up", (7, -10, 5), True)]:
        for i in range(3):
            rig.pose.bones["LampLens%d" % i].scale = (1, 1, 1) if opened else (0.001, 0.001, 0.001)
            for suffix, side in [("", -1), ("B", 1)]:
                pb = rig.pose.bones["LampShutter%d%s" % (i, suffix)]
                pb.rotation_mode = "XYZ"
                pb.rotation_euler = (0, side * math.radians(100) if opened else 0, 0)
        forward = Vector(direction).normalized()
        right = forward.cross(Vector((0, 0, 1))).normalized()
        bpy.data.objects["ReferenceBall2m"].location = right * 3.2 + Vector((0, 0, -0.1))
        target = right * 1.25 + Vector((0, 0, 0.5))
        cam.location = target + Vector(direction)
        common._look(cam, target)
        scene.render.filepath = os.path.join(directory, label + "-final.png")
        bpy.ops.render.render(write_still=True)
    print("ELS previews: CPU Cycles, 16 samples, 4 views, 2 m reference")


if opts["render"]:
    preview(opts["render"])
