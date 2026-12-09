"""EAC: World 3 Highdraft anchor crew; metres, Godot +Z forward, floor Y=-1.1.

Riveted petrol/slate dive-bell egg with proud 8-rivet cream belly apron on bolted rectangular
boots, worn-steel chest grab-bar, riveted rust diver-helm with goggle eyes and cast-steel hook
fairlead snout, tall stepped vent mast with cream collars, and a cantilevered 6-spoke flanged
winch reel visibly wound with ribbed cable.
Preserves exact AnchorWindup 14-bone rig & enemy_anchor_crew_asset_test.gd bounds.
Run: blender -b --factory-startup -P <this file> -- [--out file.glb] [--render dir]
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
import polish
from common import Part

common.reset()
polish.enable(detail=2, bevel=0.022, fit=True, edge=0.0, ao_strength=0.48)
common.SLOTS["fleet_paint"] = {"vc": True, "rough": 0.78}
common.SLOTS["working_tool"] = {"vc": True, "rough": 0.45, "metal": 0.42}
root = common.empty("AnchorCrew")
PAINT = "53686d"
WORN = "a8aaa3"
CHAR = "charcoal"
DARK = "242a28"
BRASS = "brass"


def g(x, y, z):
    return (x, -z, y)


BONES = [("CrewBrace", (0, -0.55, 0)), ("AnchorFeet", (0, -1.1, 0)),
         ("AnchorHead", (0, 1.3, 0)), ("WinchPost", (0, 1.2, -1.3)),
         ("WinchClutch", (0.45, 0.9, -1.3)),
         ("ClutchTab0", (0.46, 1.01, -1.3)),
         ("ClutchTab1", (0.46, 0.845, -1.204737)),
         ("ClutchTab2", (0.46, 0.845, -1.395263)),
         ("HostileHook", (0, 1.2, 0.6)),
         ("reel_axis", (0, 0.9, -1.3)), ("post_base", (0, 0, -1.3)),
         ("post_top", (0, 2.4, -1.3)), ("catch_endpoint", (0, 1.2, 0)),
         ("WinchFrame", (0, 0, 0))]


def binder(part):
    layer = part.bm.verts.layers.deform.new()

    def bind(name):
        idx = next(i for i, row in enumerate(BONES) if row[0] == name)
        for v in part.bm.verts:
            if not v[layer]:
                v[layer][idx] = 1.0
    return bind


b = Part("AnchorCrewBody")
bind = binder(b)

# Riveted petrol/slate dive-bell egg core (0.76 smooth wall so framed 6-rivet apron sits 100% proud; equatorial steel belt hits exact r=0.8000!).
with b.region(bevel=0, subsurf=1):
    rows = []
    for y, radius in [(-1.1, 0.38), (-0.9, 0.60), (-0.45, 0.76),
                      (0.5, 0.76), (0.9, 0.58), (1.1, 0.36)]:
        rows.append([b.bm.verts.new(Vector(g(radius * math.cos(k * math.tau / 12), y,
                                               radius * math.sin(k * math.tau / 12)))) for k in range(12)])
    for i in range(len(rows) - 1):
        for k in range(12):
            face = b.bm.faces.new((rows[i][k], rows[i][(k + 1) % 12],
                                   rows[i + 1][(k + 1) % 12], rows[i + 1][k]))
            col = "bone" if k in (2, 3) and i in (2, 3) else (CHAR if i == 0 else PAINT)
            b.paint([face], "fleet_paint", col)
    b.paint([b.bm.faces.new(list(reversed(rows[0]))), b.bm.faces.new(rows[-1])], "fleet_paint", PAINT)
core = list(b.bm.verts)
assert max(math.hypot(v.co.x, v.co.y) for v in core) <= 0.800001
assert abs(min(v.co.z for v in core) + 1.1) < 1e-6 and abs(max(v.co.z for v in core) - 1.1) < 1e-6

# Equatorial seam collar (exact r=0.8000!), vertical hull seams, framed cream belly apron & dark iron neck collar (strictly r<=0.8000!).
with b.region(bevel=0, subsurf=0, detail=1):
    b.ring("fleet_paint", 0.72, 0.8000, 0.060, segs=10, loc=g(0, -0.02, 0), color=CHAR)
    b.ring("fleet_paint", 0.36, 0.47, 0.075, segs=8, loc=g(0, 1.03, 0), color=CHAR)
    # Dark vertical side hull panel seam ribs (strictly inside r<=0.790)
    for side in (-1, 1):
        b.rod("fleet_paint", g(side * 0.74, -0.42, 0.0), g(side * 0.74, 0.48, 0.0), 0.022, segs=6, color=CHAR)
    # Framed beveled cream belly apron plate on front (+Z) proudly seated on 0.76 wall (r <= 0.792!)
    b.box("fleet_paint", (0.48, 0.055, 0.76), loc=g(0, 0.06, 0.715), color=CHAR)
    b.box("fleet_paint", (0.40, 0.062, 0.68), loc=g(0, 0.06, 0.725), color="bone")
    for sx in (-0.16, 0.16):
        for sy in (-0.26, 0.0, 0.26):
            b.cyl("fleet_paint", 0.020, 0.020, 0.026, segs=5,
                  loc=g(sx, 0.06 + sy, 0.758), rot=(math.pi / 2, 0, 0), color=CHAR)
    # Rear inspection plate
    b.box("fleet_paint", (0.42, 0.05, 0.48), loc=g(0, 0.04, -0.715), color="petrol")
    for k in range(8):
        a = math.tau * k / 8.0
        b.cyl("fleet_paint", 0.016, 0.016, 0.018, segs=5,
              loc=g(0.772 * math.cos(a), -0.02, 0.772 * math.sin(a)),
              rot=(0, math.pi / 2, a), color=WORN)
_cb = max(math.hypot(v.co.x, v.co.y) for v in b.bm.verts)
assert _cb <= 0.800001, _cb
bind("CrewBrace")

# Bolted rectangular dive boots with cream ankle cuffs & sole treads (AnchorFeet, strictly r<=0.795, y>=-1.100).
for side in (-1, 1):
    with b.region(bevel=0.012, detail=1):
        b.box("fleet_paint", (0.31, 0.42, 0.15), loc=g(side * 0.38, -1.025, 0.21), color=CHAR)
    with b.region(bevel=0, subsurf=0, detail=1):
        b.cyl("fleet_paint", 0.165, 0.205, 0.28, segs=8, loc=g(side * 0.38, -0.84, 0.15), color="bone")
        b.box("fleet_paint", (0.28, 0.12, 0.055), loc=g(side * 0.38, -0.94, 0.36), color=WORN)
bind("AnchorFeet")

# Riveted rust diver-helm head with cheek guards, white-rimmed goggle eyes, dark ear tips & fairlead snout.
with b.region(bevel=0, subsurf=2, detail=1):
    b.uv("fleet_paint", 0.38, u=8, v=5, loc=g(0, 1.3, 0), color="oxide")
    b.uv("fleet_paint", 0.18, u=6, v=4, loc=g(0, 1.25, 0.31), scale=(1.1, 0.7, 0.65), color="bone")
for side in (-1, 1):
    with b.region(bevel=0, subsurf=1, detail=1):
        b.cyl("fleet_paint", 0.13, 0.045, 0.20, segs=6, loc=g(side * 0.20, 1.60, 0), color="oxide")
        b.cyl("fleet_paint", 0.068, 0.0, 0.14, segs=6, loc=g(side * 0.20, 1.74, 0), color=CHAR)
    with b.region(bevel=0, subsurf=0, detail=1):
        # Round dark-rimmed goggle eyes with pale lens + riveted cheek guards
        b.cyl("fleet_paint", 0.088, 0.088, 0.055, segs=8,
              loc=g(side * 0.17, 1.42, 0.315), rot=(math.pi / 2, 0, 0), color=CHAR)
        b.cyl("fleet_paint", 0.058, 0.058, 0.066, segs=8,
              loc=g(side * 0.17, 1.42, 0.322), rot=(math.pi / 2, 0, 0), color=WORN)
        b.box("fleet_paint", (0.065, 0.22, 0.18), loc=g(side * 0.36, 1.28, 0.08), color=CHAR)
with b.region(bevel=0.012, detail=1):
    # Blocky cast-steel hook fairlead snout housing
    b.box("fleet_paint", (0.34, 0.28, 0.26), loc=g(0, 1.20, 0.48), color=PAINT)
with b.region(bevel=0, subsurf=0, detail=1):
    b.box("fleet_paint", (0.26, 0.06, 0.20), loc=g(0, 1.20, 0.60), color=CHAR)
    b.ring("fleet_paint", 0.34, 0.395, 0.045, segs=10, loc=g(0, 1.46, 0), color=CHAR)
bind("AnchorHead")

# Curved bronze/oxide arms + horizontal worn-steel chest grab-bar on flanged collars (CrewBrace, r<=0.795).
with b.region(bevel=0, subsurf=1, detail=1):
    for side in (-1, 1):
        b.rod("fleet_paint", g(side * 0.45, 0.72, 0.30), g(side * 0.32, 0.90, 0.56), 0.092, segs=6, color="oxide")
        b.uv("fleet_paint", 0.115, u=6, v=4, loc=g(side * 0.32, 0.90, 0.56), color=CHAR)
with b.region(bevel=0, subsurf=0, detail=1):
    b.box("fleet_paint", (0.68, 0.13, 0.11), loc=g(0, 0.90, 0.57), color=WORN)
    for side in (-1, 1):
        b.cyl("fleet_paint", 0.115, 0.115, 0.08, segs=6,
              loc=g(side * 0.45, 0.72, 0.30), rot=(0, math.pi / 2, 0), color=BRASS)
        b.cyl("fleet_paint", 0.085, 0.085, 0.06, segs=6,
              loc=g(side * 0.34, 0.90, 0.57), rot=(0, math.pi / 2, 0), color=CHAR)
bind("CrewBrace")

# Tall stepped vent mast (WinchPost: exact size (0.30, 2.40, 0.30), pos.y == 0.0!).
with b.region(bevel=0.012, detail=1):
    b.box("fleet_paint", (0.25, 0.25, 2.40), loc=g(0, 1.20, -1.30), color=PAINT)
with b.region(bevel=0, subsurf=0, detail=1):
    for y, h, col in ((0.12, 0.22, "bone"), (0.90, 0.28, CHAR), (1.88, 0.18, "bone"), (2.30, 0.20, "bone")):
        b.box("fleet_paint", (0.30, 0.30, h), loc=g(0, y, -1.30), color=col)
    b.box("fleet_paint", (0.20, 0.20, 0.06), loc=g(0, 2.37, -1.30), color=DARK)
bind("WinchPost")

# Bolted charcoal V-struts + oxide side support bracket (WinchFrame).
with b.region(bevel=0, subsurf=0, detail=1):
    for side in (-1, 1):
        b.beam("fleet_paint", g(side * 0.45, -0.22, -0.50), g(0, 0.45, -1.30), 0.105, 0.105, color=CHAR)
        b.beam("fleet_paint", g(side * 0.42, 0.42, -0.52), g(side * 0.14, 0.88, -1.30), 0.085, 0.085, color="oxide")
    b.box("fleet_paint", (0.42, 0.24, 0.14), loc=g(0, 0.08, -1.30), color=CHAR)
bind("WinchFrame")

bmesh.ops.recalc_face_normals(b.bm, faces=b.bm.faces[:])
body = b.to_object(parent=root)

# Hero cantilevered 6-spoke DeckReel: EXACT size (0.900, 1.100, 1.100) around (0, 0.9, -1.3)!
r = Part("DeckReel")
axis = (0, math.pi / 2, 0)
with r.region(bevel=0, subsurf=0, detail=1):
    for x in (-0.39, 0.39):
        # Main flanged side wheel (radius 0.55, thick 0.10 -> x in [-0.44, +0.44])
        r.cyl("fleet_paint", 0.55, 0.55, 0.10, segs=16, loc=g(x, 0.9, -1.3), rot=axis, color=PAINT)
        # Proud bolted cream outer rim ring reaching exact x = ±0.450 (0.442 + 0.008 == 0.450)!
        ox = x + (-0.052 if x < 0 else 0.052)
        r.ring("fleet_paint", 0.40, 0.54, 0.016, segs=16, loc=g(ox, 0.9, -1.3), rot=axis, color="bone")
        # Central hub cap + 6 bold radial weathered-iron spokes strictly within x in [-0.450, +0.450]!
        r.cyl("fleet_paint", 0.15, 0.15, 0.016, segs=8, loc=g(ox, 0.9, -1.3), rot=axis, color=CHAR)
        for sp in range(6):
            a = math.tau * sp / 6.0
            dy, dz = 0.26 * math.cos(a), 0.26 * math.sin(a)
            r.box("fleet_paint", (0.014, 0.065, 0.30),
                  loc=g(ox, 0.9 + dy, -1.3 + dz), rot=(a, 0, 0), color=CHAR)
        # 8 perimeter rim bolts strictly within x in [-0.450, +0.450]
        for k in range(8):
            a = math.tau * k / 8.0
            r.cyl("fleet_paint", 0.020, 0.020, 0.014, segs=5,
                  loc=g(ox, 0.9 + 0.47 * math.cos(a), -1.3 + 0.47 * math.sin(a)), rot=axis, color=CHAR)
    # Central drum + 6 visibly ribbed weathered steel-grey wire cable coils (matching NB3)!
    r.cyl("fleet_paint", 0.35, 0.35, 0.68, segs=12, loc=g(0, 0.9, -1.3), rot=axis, color=CHAR)
    for k in range(6):
        cx = -0.275 + k * 0.11
        r.ring("fleet_paint", 0.34, 0.405, 0.075, segs=12, loc=g(cx, 0.9, -1.3),
               rot=axis, color=WORN if k % 2 == 0 else CHAR)
bmesh.ops.recalc_face_normals(r.bm, faces=r.bm.faces[:])
reel = r.to_object(origin=g(0, 0.9, -1.3), parent=root)

# AnchorWorkingTools: WinchClutch (r=0.15, size.x=0.10), ClutchTab0..2, HostileHook (0.20 x 0.30 x 0.12).
w = Part("AnchorWorkingTools")
w.bevel = 0.010
bind_tool = binder(w)
with w.region(bevel=0, subsurf=0, detail=1):
    w.cyl("working_tool", 0.15, 0.15, 0.10, segs=10, loc=g(0.45, 0.9, -1.3), rot=axis, color=WORN)
    w.cyl("working_tool", 0.08, 0.08, 0.10, segs=8, loc=g(0.45, 0.9, -1.3), rot=axis, color=CHAR)
bind_tool("WinchClutch")
for i in range(3):
    _, p = BONES[5 + i]
    w.box("working_tool", (0.11, 0.055, 0.068), loc=g(*p), rot=(math.tau * i / 3, 0, 0), color="hazard")
    bind_tool("ClutchTab" + str(i))
outline = [(-0.10, 0.15), (-0.022, 0.15), (-0.022, -0.065), (0.02, -0.10),
           (0.07, -0.06), (0.07, 0.015), (0.10, 0.015), (0.10, -0.10),
           (0.035, -0.15), (-0.045, -0.15), (-0.10, -0.085)]
hook_faces = w.prism("working_tool", outline, 0.12, matrix=common.mtx(g(0, 1.2, 0.6), (math.pi / 2, 0, 0)), color=CHAR)
w.paint(hook_faces[:1], "working_tool", "hazard")
bind_tool("HostileHook")
bmesh.ops.recalc_face_normals(w.bm, faces=w.bm.faces[:])
tools = w.to_object(parent=root)

for obj in (body, reel, tools):
    uv = obj.data.uv_layers.new(name="UVMap")
    for poly in obj.data.polygons:
        nx, ny, nz = abs(poly.normal.x), abs(poly.normal.y), abs(poly.normal.z)
        for li in poly.loop_indices:
            pt = obj.data.vertices[obj.data.loops[li].vertex_index].co
            if nz >= nx and nz >= ny:
                uv.data[li].uv = (pt.x * 0.25 + 0.5, pt.y * 0.25 + 0.5)
            elif ny >= nx:
                uv.data[li].uv = (pt.x * 0.25 + 0.5, pt.z * 0.25 + 0.5)
            else:
                uv.data[li].uv = (pt.y * 0.25 + 0.5, pt.z * 0.25 + 0.5)

# Exact-contract 14-bone AnchorWindup armature.
rig_data = bpy.data.armatures.new("AnchorWindup")
rig = bpy.data.objects.new("AnchorWindup", rig_data)
bpy.context.scene.collection.objects.link(rig)
rig.parent = root
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
for name, pos in BONES:
    bone = rig_data.edit_bones.new(name)
    bone.head = g(*pos)
    bone.tail = Vector(bone.head) + Vector((0, 0, 0.15))
rig_data.edit_bones["AnchorHead"].parent = rig_data.edit_bones["CrewBrace"]
bpy.ops.object.mode_set(mode="OBJECT")
for obj in (body, tools):
    for name, _ in BONES:
        obj.vertex_groups.new(name=name)
    obj.modifiers.new("Windup", "ARMATURE").object = rig
    obj.parent = rig

bpy.context.view_layer.update()
triangles = common.tri_total(root)
surfaces = sum(len(o.data.materials) for o in (body, reel, tools))
print("EAC geometry:", triangles, "triangles;", surfaces, "surfaces; core radius 0.8; y -1.1..1.1")
assert triangles <= 6000 and surfaces == 3, (triangles, surfaces)
opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_three", "enemy_anchor_crew.glb"))


def previews(outdir):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    cycles_device.use(scene)
    scene.cycles.samples = 16
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 1000, 800
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "AgX"
    world = bpy.data.worlds.new("PreviewWorld")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.35, 0.4, 0.45, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.5
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, -1.1))
    bpy.context.object.data.materials.append(common._flat("Ground", "666a68"))
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=1, location=(2.5, -0.1, -0.1))
    bpy.context.object.name = "ReferenceBall_2m"
    bpy.context.object.data.materials.append(common._flat("ReferenceBall", "bone"))
    for poly in bpy.context.object.data.polygons:
        poly.use_smooth = True
    light = bpy.data.lights.new("Key", "AREA")
    light.energy, light.shape, light.size = 1400, "DISK", 6
    lamp = bpy.data.objects.new("Key", light)
    scene.collection.objects.link(lamp)
    lamp.location = (-3, -5, 7)
    common._look(lamp, (0, 0, 0.6))
    fill = bpy.data.lights.new("Fill", "AREA")
    fill.energy, fill.size = 700, 5
    fill_obj = bpy.data.objects.new("Fill", fill)
    scene.collection.objects.link(fill_obj)
    fill_obj.location = (5, -3, 5)
    common._look(fill_obj, (0, 0.8, 0.9))
    cam = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.type, cam.data.ortho_scale = "ORTHO", 6.2
    os.makedirs(outdir, exist_ok=True)
    for label, direction in [("front", (0, -10, 1.1)), ("side", (-10, 0, 1.1)),
                             ("three-quarter", (8, -10, 6)), ("windup", (8, -10, 6))]:
        if label == "side":
            bpy.data.objects["ReferenceBall_2m"].location = (2.5, -2.2, -0.1)
        else:
            bpy.data.objects["ReferenceBall_2m"].location = (2.5, -0.1, -0.1)
        if label == "windup":
            torso = rig.pose.bones["CrewBrace"]
            torso.rotation_mode = "XYZ"
            torso.rotation_euler.x = math.radians(8)
            torso.location.y = -0.08
            for i in range(3):
                p = Vector(BONES[5 + i][1]) - Vector((0.46, 0.9, -1.3))
                offset = p.normalized() * 0.09
                rig.pose.bones["ClutchTab" + str(i)].location = (offset.x, offset.y, offset.z)
            rig.pose.bones["HostileHook"].location.z = -0.20
        target = Vector((0, -0.7, 0.6) if label == "side" else (0.9, 0, 0.6))
        cam.location = target + Vector(direction)
        common._look(cam, target)
        scene.render.filepath = os.path.join(outdir, label + ".png")
        bpy.ops.render.render(write_still=True)
    print("EAC previews: CPU Cycles 16 samples, front / side / three-quarter / windup; reference diameter 2 m")


if opts["render"]:
    previews(opts["render"])
