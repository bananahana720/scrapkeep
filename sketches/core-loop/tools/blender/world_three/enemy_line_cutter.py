"""Measured Highdraft line cutter; three opaque vertex-colour surfaces.

Riveted petrol/slate spherical torso with proud 4-rivet cream chest bib, rear hatch,
left-flank brass-bezeled armored port, sturdy knee-jointed mech legs on flanged petrol
boots, riveted rust fox helm with dark-rimmed goggle eyes, chunky multi-jointed hydraulic
throw arm, and machined worn-steel cutter disc with 24 crisp hazard/charcoal rim teeth.
Godot metres (X,Y,Z) become Blender (X,-Z,Y). Floor is Y=-1.1.
Run: blender -b --python <this file> -- [--out file.glb] [--render dir]
"""
import json
import math
import os
import struct
import sys

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common
import cycles_device
import polish
from common import Part


def g(x, y, z):
    return (x, -z, y)


common.reset()
polish.enable(detail=2, bevel=0.022, fit=True, edge=0.0, ao_strength=0.48)
common.SLOTS["fleet_paint"] = {"vc": True, "rough": 0.78}
common.SLOTS["working_tool"] = {"vc": True, "rough": 0.42, "metal": 0.58}
root = common.empty("LineCutter")

STEEL = "3b5663"
WORN = "a8aaa3"
CHAR = "charcoal"
DARK = "242a28"
BRASS = "brass"

body = Part("CutterCrewBody")
core_points = []

# Riveted petrol/slate spherical torso with cream pelvis bowl (sleek 0.72 wall so chest bib, rear hatch & flank ports sit 100% proud; equatorial belt hits exact r=0.8000!).
with body.region(bevel=0, subsurf=1):
    rows = []
    for y, radius in [(-0.55, 0.48), (-0.2, 0.67), (0.55, 0.72), (0.90, 0.58), (1.10, 0.42)]:
        row = []
        for i in range(12):
            a = math.tau * i / 12
            p = (radius * math.cos(a), y, radius * math.sin(a))
            core_points.append(p)
            row.append(body.bm.verts.new(Vector(g(*p))))
        rows.append(row)
    body.paint([body.bm.faces.new(list(reversed(rows[0]))), body.bm.faces.new(rows[-1])],
               "fleet_paint", CHAR)
    for j in range(len(rows) - 1):
        for i in range(12):
            n = (i + 1) % 12
            face = body.bm.faces.new((rows[j][i], rows[j][n], rows[j + 1][n], rows[j + 1][i]))
            color = "bone" if j == 0 else STEEL
            body.paint([face], "fleet_paint", color)

# Equatorial armor belt (exact outer r=0.8000 -> measured diameter 1.6000!), proud framed 4-rivet cream chest bib, bold rear hatch, BOTH left+right brass-bezeled flank hub ports!
with body.region(bevel=0, subsurf=0, detail=1):
    body.ring("fleet_paint", 0.68, 0.8000, 0.068, segs=16, loc=g(0, 0.08, 0), color=CHAR)
    for k in range(12):
        a = math.tau * k / 12.0
        body.cyl("fleet_paint", 0.016, 0.016, 0.018, segs=5,
                 loc=g(0.772 * math.cos(a), 0.08, 0.772 * math.sin(a)),
                 rot=(0, math.pi / 2, a), color=WORN)
    body.ring("fleet_paint", 0.34, 0.45, 0.075, segs=12, loc=g(0, 1.04, 0), color=CHAR)
    # Proud framed 4-rivet cream chest bib (+Z, hypot(0.24, 0.758) = 0.795 <= 0.8000!)
    body.box("fleet_paint", (0.48, 0.055, 0.52), loc=g(0, 0.42, 0.715), color=CHAR)
    body.box("fleet_paint", (0.40, 0.062, 0.44), loc=g(0, 0.42, 0.725), color="bone")
    for sx in (-0.15, 0.15):
        for sy in (-0.16, 0.16):
            body.cyl("fleet_paint", 0.022, 0.022, 0.026, segs=5,
                     loc=g(sx, 0.42 + sy, 0.758), rot=(math.pi / 2, 0, 0), color=CHAR)
    # Proud bolted rear cream inspection hatch (-Z, hypot(0.24, 0.758) = 0.795 <= 0.8000!)
    body.box("fleet_paint", (0.48, 0.055, 0.50), loc=g(0.0, 0.40, -0.715), color=CHAR)
    body.box("fleet_paint", (0.40, 0.062, 0.42), loc=g(0.0, 0.40, -0.725), color="bone")
    for sx in (-0.15, 0.15):
        for sy in (-0.15, 0.15):
            body.cyl("fleet_paint", 0.022, 0.022, 0.026, segs=5,
                     loc=g(sx, 0.40 + sy, -0.758), rot=(math.pi / 2, 0, 0), color=CHAR)
    # BOTH left & right circular brass-bezeled mechanical flank hub ports proudly seated on 0.72 wall (r <= 0.790!)
    for side in (-1, 1):
        body.cyl("fleet_paint", 0.21, 0.21, 0.090, segs=10, loc=g(side * 0.692, 0.42, -0.02),
                 rot=(0, math.pi / 2, 0), color=BRASS)
        body.cyl("fleet_paint", 0.140, 0.140, 0.105, segs=10, loc=g(side * 0.702, 0.42, -0.02),
                 rot=(0, math.pi / 2, 0), color=DARK)
        for k in range(6):
            a = math.tau * k / 6.0
            body.cyl("fleet_paint", 0.016, 0.016, 0.022, segs=5,
                     loc=g(side * 0.742, 0.42 + 0.175 * math.cos(a), -0.02 + 0.175 * math.sin(a)),
                     rot=(0, math.pi / 2, 0), color=CHAR)
    # Shoulder harness straps + chest buckle studs cleanly seated on upper shoulder curve
    for side in (-1, 1):
        body.rod("fleet_paint", g(side * 0.44, 0.14, 0.48), g(side * 0.36, 0.76, 0.42),
                 0.028, segs=5, color=WORN)
        body.cyl("fleet_paint", 0.030, 0.030, 0.030, segs=6,
                 loc=g(side * 0.36, 0.74, 0.52), rot=(math.pi / 2, 0, 0), color=CHAR)

# Sturdy knee-jointed mech legs: hip sockets, dark piston thighs, bolted cream knee collars, flanged petrol boots!
for side in (-1, 1):
    with body.region(bevel=0, subsurf=0, detail=1):
        body.cyl("fleet_paint", 0.17, 0.15, 0.14, segs=8, loc=g(side * 0.32, -0.46, 0), color=STEEL)
        body.rod("fleet_paint", g(side * 0.32, -0.48, 0.0), g(side * 0.40, -0.92, 0.08),
                 0.125, segs=8, color=CHAR)
        body.cyl("fleet_paint", 0.165, 0.125, 0.18, segs=8, loc=g(side * 0.35, -0.64, 0.02), color="bone")
        body.ring("fleet_paint", 0.135, 0.175, 0.045, segs=8, loc=g(side * 0.36, -0.64, 0.02), color=CHAR)
    with body.region(bevel=0.012, detail=1):
        body.box("fleet_paint", (0.31, 0.42, 0.18), loc=g(side * 0.40, -1.01, 0.12), color=STEEL)
    with body.region(bevel=0, subsurf=0, detail=1):
        body.box("fleet_paint", (0.33, 0.44, 0.055), loc=g(side * 0.40, -1.0725, 0.12), color=CHAR)
        body.box("fleet_paint", (0.24, 0.10, 0.08), loc=g(side * 0.40, -0.95, 0.30), color=WORN)

# Riveted rust fox helm with dark-rimmed goggle eyes, cream muzzle, dark ear tips (head_top == 1.82 exact!).
with body.region(bevel=0, subsurf=2, detail=1):
    body.uv("fleet_paint", 0.38, u=10, v=6, loc=g(0, 1.30, 0), color="oxide")
    body.uv("fleet_paint", 0.14, u=8, v=4, loc=g(0, 1.23, 0.29),
            scale=(1.25, 0.80, 0.85), color="bone")
for side in (-1, 1):
    with body.region(bevel=0, subsurf=1, detail=1):
        body.cyl("fleet_paint", 0.13, 0.045, 0.20, segs=6, loc=g(side * 0.20, 1.60, 0), color="oxide")
        body.cyl("fleet_paint", 0.068, 0.0, 0.14, segs=6, loc=g(side * 0.20, 1.75, 0), color=CHAR)
    with body.region(bevel=0, subsurf=0, detail=1):
        # Dark-rimmed aviator goggles with pale lenses
        body.cyl("fleet_paint", 0.082, 0.082, 0.055, segs=8,
                 loc=g(side * 0.15, 1.36, 0.335), rot=(math.pi / 2, 0, 0), color=CHAR)
        body.cyl("fleet_paint", 0.054, 0.054, 0.066, segs=8,
                 loc=g(side * 0.15, 1.36, 0.342), rot=(math.pi / 2, 0, 0), color=WORN)
with body.region(bevel=0, subsurf=0, detail=1):
    body.box("fleet_paint", (0.075, 0.055, 0.055), loc=g(0, 1.26, 0.415), color=CHAR)
    body.ring("fleet_paint", 0.34, 0.385, 0.05, segs=10, loc=g(0, 1.39, 0), color=CHAR)

# Armored off-hand stabilizer arm (+X, strictly inside r<=0.795).
with body.region(bevel=0, subsurf=1, detail=1):
    body.rod("fleet_paint", g(0.46, 0.70, 0), g(0.56, 0.32, 0.20), 0.09, segs=6, color=CHAR)
    body.uv("fleet_paint", 0.135, u=6, v=4, loc=g(0.50, 0.16, 0.31), color="bone")
with body.region(bevel=0, subsurf=0, detail=1):
    body.cyl("fleet_paint", 0.12, 0.12, 0.09, segs=8, loc=g(0.46, 0.70, 0), rot=(0, math.pi / 2, 0), color=STEEL)

bmesh.ops.recalc_face_normals(body.bm, faces=body.bm.faces[:])
crew = body.to_object(parent=root)

# Chunky multi-jointed outward-offset hydraulic ThrowArm (origin at throw_shoulder (-0.48, 0.7, 0)).
arm = Part("ThrowArm")
arm.bevel = 0.012
with arm.region(bevel=0, subsurf=0, detail=1):
    # Bolted shoulder trunnion housing + outward offset shoulder yoke
    arm.cyl("fleet_paint", 0.15, 0.15, 0.24, segs=10, loc=g(-0.52, 0.70, 0), rot=(0, math.pi / 2, 0), color="bone")
    arm.cyl("fleet_paint", 0.09, 0.09, 0.28, segs=8, loc=g(-0.52, 0.70, 0), rot=(0, math.pi / 2, 0), color=CHAR)
    # Twin-rod hydraulic upper arm angled slightly outward to prominent elbow clevis at x=-0.62
    arm.rod("fleet_paint", g(-0.54, 0.70, 0.055), g(-0.62, 1.25, 0.055), 0.048, segs=8, color=CHAR)
    arm.rod("fleet_paint", g(-0.54, 0.70, -0.055), g(-0.62, 1.25, -0.055), 0.048, segs=8, color=WORN)
    arm.cyl("fleet_paint", 0.098, 0.098, 0.16, segs=8, loc=g(-0.58, 0.98, 0), color=BRASS)
    # Clevis elbow joint
    arm.cyl("fleet_paint", 0.145, 0.145, 0.21, segs=10, loc=g(-0.62, 1.25, 0), rot=(0, math.pi / 2, 0), color="bone")
    arm.cyl("fleet_paint", 0.082, 0.082, 0.24, segs=8, loc=g(-0.62, 1.25, 0), rot=(0, math.pi / 2, 0), color=CHAR)
    # Petrol forearm drive housing + vertical strut
    arm.rod("fleet_paint", g(-0.62, 1.25, 0), g(-0.58, 1.80, 0), 0.072, segs=8, color=CHAR)
    arm.cyl("fleet_paint", 0.118, 0.118, 0.30, segs=8, loc=g(-0.60, 1.56, 0), color=STEEL)
    arm.ring("fleet_paint", 0.115, 0.136, 0.05, segs=8, loc=g(-0.60, 1.56, 0), color=BRASS)
    # 90-deg horizontal crank + flanged rotor spindle hub
    arm.box("fleet_paint", (0.15, 0.15, 0.15), loc=g(-0.58, 1.80, 0), color=CHAR)
    arm.rod("fleet_paint", g(-0.58, 1.80, 0), g(0.0, 1.80, 0), 0.050, segs=8, color=CHAR)
    arm.cyl("fleet_paint", 0.11, 0.11, 0.10, segs=8, loc=g(0, 1.80, 0), color=STEEL)
    arm.cyl("fleet_paint", 0.082, 0.082, 0.34, segs=10, loc=g(0, 1.91, 0), color=WORN)
bmesh.ops.recalc_face_normals(arm.bm, faces=arm.bm.faces[:])
throw_arm = arm.to_object(origin=g(-0.48, 0.7, 0), parent=root)

# Beveled machined steel CutterDisc: EXACT r=0.70, thickness=0.08 (y in [2.06, 2.14]), basis IDENTITY, crisp top hazard teeth + brass ring + charcoal hub!
disc = Part("CutterDisc")
disc.bevel = 0
with disc.region(bevel=0, subsurf=0, detail=1):
    # Main disc body slightly recessed vertically (y in [2.064, 2.136]) so proud brass torque ring & hex hub NEVER z-fight!
    rings = []
    for y, radius in [(2.064, 0.52), (2.072, 0.70), (2.128, 0.70), (2.136, 0.52)]:
        rings.append([disc.bm.verts.new(Vector(g(radius * math.cos(math.tau * i / 24), y,
                                                radius * math.sin(math.tau * i / 24)))) for i in range(24)])
    disc.paint([disc.bm.faces.new(list(reversed(rings[0]))), disc.bm.faces.new(rings[3])],
               "working_tool", STEEL)
    for row in range(3):
        for i in range(24):
            n = (i + 1) % 24
            face = disc.bm.faces.new((rings[row][i], rings[row][n], rings[row + 1][n], rings[row + 1][i]))
            disc.paint([face], "working_tool", "hazard" if i % 2 == 0 else CHAR)
    # Proud machined brass torque ring + central dark charcoal hex axle nut hitting exact y in [2.060, 2.140]!
    disc.ring("working_tool", 0.25, 0.36, 0.080, segs=12, loc=g(0, 2.10, 0), color=BRASS)
    disc.cyl("working_tool", 0.16, 0.16, 0.080, segs=6, loc=g(0, 2.10, 0), color=CHAR)
bmesh.ops.recalc_face_normals(disc.bm, faces=disc.bm.faces[:])
cutter_disc = disc.to_object(origin=g(0, 2.1, 0), parent=root)

for obj in (crew, throw_arm, cutter_disc):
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

for name, pos in [("CutterHead", (0, 1.3, 0)), ("DiscRack", (0, 1.9, 0)),
                  ("throw_shoulder", (-0.48, 0.7, 0)), ("disc_rest", (0, 2.1, 0)),
                  ("disc_launch", (0, 2.2, 0))]:
    common.empty(name, g(*pos), parent=root)

bpy.context.view_layer.update()
assert max(math.hypot(x, z) for x, y, z in core_points) <= 0.800001
assert all(-1.1 <= y <= 1.1 for x, y, z in core_points)
assert max(math.hypot(v.co.x, v.co.y) for v in crew.data.vertices if v.co.z <= 1.100001) <= 0.800001
assert min(v.co.z for v in crew.data.vertices) >= -1.100001
assert common.tri_total(root) <= 6000, common.tri_total(root)
opts = common.args()
path = opts["out"] or os.path.join(common.MODELS, "world_three", "enemy_line_cutter.glb")
common.export(root, path)
data = open(path, "rb").read()
size = struct.unpack_from("<I", data, 12)[0]
glb = json.loads(data[20:20 + size])
primitives = [p for m in glb["meshes"] for p in m["primitives"]]
vertices = sum(glb["accessors"][p["attributes"]["POSITION"]]["count"] for p in primitives)
triangles = sum(glb["accessors"][p["indices"]]["count"] // 3 for p in primitives)
assert vertices <= 9000 and triangles <= 6000 and len(primitives) == 3, (vertices, triangles, len(primitives))
print(f"ELC EXPORTED: {vertices} V / {triangles} T / {len(primitives)} D; core radius 0.8, floor -1.1")


def preview(outdir):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    cycles_device.use(scene)
    scene.cycles.samples = 12
    scene.cycles.use_denoising = True
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 8
    scene.render.resolution_x = 960
    scene.render.resolution_y = 960
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "AgX"
    scene.world = bpy.data.worlds.new("PreviewWorld")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.25, 0.30, 0.36, 1)
    scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.6
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, -1.1))
    bpy.context.object.data.materials.append(common._flat("Floor", "a8aaa3"))
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=1,
                                       location=(-2.1, 0, -0.1))
    ball = bpy.context.object
    ball.name = "ReferenceBall_2m"
    ball.data.materials.append(common._flat("ReferenceBone", "bone"))
    for poly in ball.data.polygons:
        poly.use_smooth = True
    for label, at, power, area in [("Key", (3, -5, 7), 1000, 5), ("Fill", (-4, -1, 4), 500, 4)]:
        light = bpy.data.lights.new(label, "AREA")
        light.energy = power
        light.shape = "DISK"
        light.size = area
        obj = bpy.data.objects.new(label, light)
        scene.collection.objects.link(obj)
        obj.location = at
        common._look(obj, (0, 0, 0.5))
    camera = bpy.data.objects.new("PreviewCamera", bpy.data.cameras.new("PreviewCamera"))
    scene.collection.objects.link(camera)
    scene.camera = camera
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 5.8
    os.makedirs(outdir, exist_ok=True)
    for label, at in [("front", (-1, -10, 1)), ("side", (-10, -0.01, 1)),
                      ("three_quarter", (-7, -10, 6)), ("windup", (-7, -10, 6))]:
        ball.location = g(0, -0.1, -2.1) if label == "side" else g(-2.1, -0.1, 0)
        if label == "windup":
            crew.rotation_euler.x = 0.08
            throw_arm.rotation_euler.x = -0.52
            throw_arm.location = crew.rotation_euler.to_matrix() @ Vector(g(-0.48, 0.7, 0))
            cutter_disc.location = throw_arm.location + throw_arm.rotation_euler.to_matrix() @ Vector(g(0.48, 1.4, 0))
        camera.location = at
        common._look(camera, (-0.8, 0, 0.5) if label != "side" else (0, 0.8, 0.5))
        scene.render.filepath = os.path.join(outdir, label + ".png")
        bpy.ops.render.render(write_still=True)
    print("ELC PREVIEWS: CPU Cycles, 12 samples, front / side / three_quarter / windup, 2 m sphere")


if opts["render"]:
    preview(opts["render"])
