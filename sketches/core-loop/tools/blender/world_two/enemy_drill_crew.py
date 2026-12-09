"""EDC: World 2 Dig drill crew; metres, Godot +Z forward, floor Y=-1.1.

Riveted petrol egg torso on 4 chunky notched tread feet, beveled U-channel
gearbox with side plates, levers and slide rails, 3-turn helical auger bit
with hazard-orange warning edge, chamfered bolted cream rear shield plate,
and russet fox pilot gripping the carriage rails.
Run: blender -b --factory-startup -P <this file> -- [--out file.glb] [--render dir]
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

common.reset()
polish.enable(detail=2, bevel=0.022, fit=True, edge=0.0, ao_strength=0.48)
for slot, rough, metal in (("fleet_paint", 0.78, 0.0), ("working_tool", 0.45, 0.48),
                           ("part_state", 0.72, 0.22)):
    common.SLOTS[slot] = {"vc": True, "rough": rough, "metal": metal}
root = common.empty("DrillCrew")

STEEL = "53686d"
WORN = "a8aaa3"
CHAR = "charcoal"
DARK = "242a28"
BRASS = "brass"


def g(x, y, z):
    return (x, -z, y)


def G(*p):
    return Vector(g(*p))


def box(part, slot, size, at, color):
    return part.box(slot, (size[0], size[2], size[1]), loc=g(*at), color=color)


def measured(part, faces, lo, hi):
    points = [v.co for v in part.verts_of(faces)]
    low = tuple(min(p[i] for p in points) for i in range(3))
    high = tuple(max(p[i] for p in points) for i in range(3))
    expect_lo, expect_hi = g(lo[0], lo[1], hi[2]), g(hi[0], hi[1], lo[2])
    assert all(abs(low[i] - expect_lo[i]) < 1e-5 and abs(high[i] - expect_hi[i]) < 1e-5
               for i in range(3)), (low, high, expect_lo, expect_hi)


def measured_part(part, lo, hi):
    points = [v.co for v in part.bm.verts]
    low = tuple(min(p[i] for p in points) for i in range(3))
    high = tuple(max(p[i] for p in points) for i in range(3))
    expect_lo, expect_hi = g(lo[0], lo[1], hi[2]), g(hi[0], hi[1], lo[2])
    assert all(abs(low[i] - expect_lo[i]) < 1e-4 and abs(high[i] - expect_hi[i]) < 1e-4
               for i in range(3)), (low, high, expect_lo, expect_hi)


b = Part("DrillCrewBody")

# Exact-contract egg torso island: (-0.8,-1.1,-0.8)..(0.8,1.1,0.8).
with b.region(bevel=0, subsurf=2, detail=1):
    core = b.uv("fleet_paint", 0.8, u=8, v=6, scale=(1, 1, 1.375), color="petrol")
core_vertices = b.verts_of(core)
assert all(math.hypot(v.co.x, v.co.y) <= 0.800001 and -1.100001 <= v.co.z <= 1.100001
           for v in core_vertices)
measured(b, core, (-0.8, -1.1, -0.8), (0.8, 1.1, 0.8))

# Separate equatorial seam strap, chest collar, and crisp rivets on torso.
with b.region(bevel=0, subsurf=0, detail=1):
    b.ring("fleet_paint", 0.72, 0.785, 0.055, segs=12, loc=g(0, -0.04, 0), color=CHAR)
    b.ring("fleet_paint", 0.56, 0.635, 0.048, segs=10, loc=g(0, 0.82, 0), color=STEEL)
    b.ring("fleet_paint", 0.52, 0.585, 0.038, segs=10, loc=g(0, -0.84, 0), color=CHAR)
    for k in range(8):
        a = math.tau * k / 8.0
        b.cyl("fleet_paint", 0.022, 0.016, 0.024, segs=5,
              loc=g(0.785 * math.cos(a), -0.04, 0.785 * math.sin(a)), rot=(0, math.pi / 2, a), color=WORN)

# Exact-contract fox head island: 0.76m sphere at (0, 1.3, 0) + muzzle, dark-tipped ears, collar, arms.
with b.region(bevel=0, subsurf=2, detail=1):
    head = b.uv("fleet_paint", 0.38, u=8, v=6, loc=g(0, 1.3, 0), color="oxide")
for face in core + head:
    face.smooth = True
for side in (-1, 1):
    with b.region(bevel=0, subsurf=1, detail=1):
        b.cyl("fleet_paint", 0.135, 0.048, 0.20, segs=5, loc=g(side * 0.20, 1.60, -0.01), color="oxide")
        b.cyl("fleet_paint", 0.072, 0.0, 0.14, segs=5, loc=g(side * 0.20, 1.74, -0.01), color=CHAR)
    with b.region(bevel=0, detail=1):
        b.uv("fleet_paint", 0.040, u=6, v=4, loc=g(side * 0.145, 1.365, 0.342), color=CHAR)
    with b.region(bevel=0, subsurf=1, detail=1):
        b.rod("fleet_paint", g(side * 0.35, 0.94, 0.18), g(side * 0.38, 0.91, 0.68),
              0.105, segs=6, color="oxide")
        b.uv("fleet_paint", 0.122, u=6, v=4, loc=g(side * 0.38, 0.91, 0.68), color=CHAR)
    with b.region(bevel=0, subsurf=0, detail=1):
        b.cyl("fleet_paint", 0.128, 0.128, 0.085, segs=7, loc=g(side * 0.35, 0.93, 0.20),
              rot=(math.pi / 2, 0, 0), color=STEEL)
with b.region(bevel=0, subsurf=2, detail=1):
    b.uv("fleet_paint", 0.165, u=8, v=4, loc=g(0, 1.205, 0.345), scale=(1.05, 1.0, 0.66), color="bone")
with b.region(bevel=0.012, detail=1):
    box(b, "fleet_paint", (0.102, 0.070, 0.062), (0, 1.255, 0.485), CHAR)
with b.region(bevel=0, subsurf=0, detail=1):
    b.ring("fleet_paint", 0.31, 0.425, 0.085, segs=10, loc=g(0, 0.99, 0.0), color="bone")

# Exact-contract U-channel gearbox carriage island: (-0.8, 0.05, 0.5)..(0.8, 0.95, 2.1).
outline = [(-0.65, -0.8), (-0.8, -0.65), (-0.8, 0.65), (-0.65, 0.8),
           (0.65, 0.8), (0.8, 0.65), (0.8, -0.65), (0.65, -0.8),
           (0.58, -0.8), (0.58, 0.45), (-0.58, 0.45), (-0.58, -0.8)]
carriage = b.prism("fleet_paint", outline, 0.9, matrix=common.mtx(g(0, 0.5, 1.3)), color="petrol")
measured(b, carriage, (-0.8, 0.05, 0.5), (0.8, 0.95, 2.1))

# Recessed riveted side plates, cream front cheek strips, exact rails & 4 feet.
for side in (-1, 1):
    with b.region(bevel=0, subsurf=0, detail=1):
        box(b, "fleet_paint", (0.28, 0.72, 0.034), (side * 0.59, 0.50, 2.095), "bone")
        box(b, "fleet_paint", (0.038, 0.54, 1.18), (side * 0.805, 0.51, 1.28), STEEL)
        box(b, "fleet_paint", (0.044, 0.42, 1.04), (side * 0.812, 0.51, 1.28), "bone" if side < 0 else "petrol")
        box(b, "fleet_paint", (0.14, 0.075, 1.36), (side * 0.66, 0.025, 1.30), CHAR)
        for dz in (0.85, 1.28, 1.71):
            for dy in (0.34, 0.68):
                b.cyl("fleet_paint", 0.018, 0.018, 0.022, segs=5,
                      loc=g(side * 0.836, dy, dz), rot=(0, math.pi / 2, 0), color=CHAR)
    # Exact-contract slide rail island: (0.1, 0.1, 1.6) at (side*0.5, 0.3, 1.3)
    rail = box(b, "fleet_paint", (0.1, 0.1, 1.6), (side * 0.5, 0.3, 1.3), WORN)
    measured(b, rail, (side * 0.5 - 0.05, 0.25, 0.5), (side * 0.5 + 0.05, 0.35, 2.1))
    # Exact-contract 4 feet islands: (0.25, 0.15, 0.35) at y=-1.025 (floor -1.1) inside r<=0.8
    for z in (-0.37, 0.37):
        foot = box(b, "fleet_paint", (0.25, 0.15, 0.35), (side * 0.40, -1.025, z), CHAR)
        assert all(math.hypot(v.co.x, v.co.y) <= 0.8 for v in b.verts_of(foot))
        with b.region(bevel=0, subsurf=0, detail=1):
            box(b, "fleet_paint", (0.18, 0.075, 0.24), (side * 0.40, -0.90, z), STEEL)

# Gearbox interior drive housing, brass gauge block, throttle bar, hazard plate, control levers.
with b.region(bevel=0, subsurf=0, detail=1):
    b.ring("fleet_paint", 0.28, 0.455, 0.13, segs=10, loc=g(0, 0.5, 1.12),
           rot=(math.pi / 2, 0, 0), color=CHAR)
    b.cyl("fleet_paint", 0.33, 0.33, 0.20, segs=10, loc=g(0, 0.5, 0.94),
          rot=(math.pi / 2, 0, 0), color=STEEL)
    box(b, "fleet_paint", (0.36, 0.075, 0.22), (0, 0.955, 1.38), BRASS)
    box(b, "fleet_paint", (0.26, 0.055, 0.14), (0, 0.992, 1.38), DARK)
    box(b, "fleet_paint", (0.54, 0.062, 0.058), (-0.25, 0.96, 1.80), WORN)
    box(b, "fleet_paint", (0.24, 0.085, 0.028), (0.60, 0.80, 2.114), DARK)
    box(b, "fleet_paint", (0.22, 0.068, 0.028), (-0.60, 0.80, 2.114), "hazard")
    for side in (-1, 1):
        b.rod("fleet_paint", g(side * 0.38, 0.92, 0.64), g(side * 0.38, 1.07, 0.80),
              0.042, segs=5, color=CHAR)
        b.cyl("fleet_paint", 0.052, 0.052, 0.065, segs=6,
              loc=g(side * 0.38, 1.095, 0.82), color="hazard" if side > 0 else BRASS)

bmesh.ops.recalc_face_normals(b.bm, faces=b.bm.faces[:])
body = b.to_object(parent=root)

# Hero 3-turn helical auger bit (exact r=0.45, size.z=2.4, end.z=3.6, faces>600).
d = Part("DrillBit")
d.bevel = 0.010
with d.region(bevel=0, subsurf=0, detail=1):
    d.cyl("working_tool", 0.32, 0.32, 0.20, segs=10, loc=g(0, 0.5, 1.30), rot=(math.pi / 2, 0, 0), color=CHAR)
    for k in range(6):
        a = math.tau * k / 6.0
        d.cyl("working_tool", 0.032, 0.032, 0.042, segs=5,
              loc=g(0.32 * math.cos(a), 0.5 + 0.32 * math.sin(a), 1.30),
              rot=(0, math.pi / 2, a), color=WORN)
d.rod("working_tool", g(0, 0.5, 1.20), g(0, 0.5, 3.60), 0.225, r2=0.0, segs=12, color=WORN)
rows = []
steps = 34
for k in range(steps + 1):
    t = k / steps
    angle = math.tau * 3.1 * t
    axial = 1.24 + 2.24 * t
    outer = 0.45 * (1.0 - 0.83 * max(0.0, (t - 0.38) / 0.62))
    inner = 0.21 * (1.0 - (axial - 1.2) / 2.4)
    profile_pts = [
        (inner, -0.038),
        (outer, -0.026),
        (outer, 0.026),
        (inner, 0.038),
    ]
    rows.append([d.bm.verts.new(G(r * math.cos(angle), 0.5 + r * math.sin(angle), axial + dz))
                 for r, dz in profile_pts])
for k in range(steps):
    for j in range(4):
        q = (j + 1) % 4
        face = d.bm.faces.new((rows[k][j], rows[k + 1][j], rows[k + 1][q], rows[k][q]))
        if j in (0, 1):
            col = "hazard" if (k % 6 < 4) else CHAR
        else:
            col = STEEL if j == 2 else CHAR
        d.paint([face], "working_tool", col)
for row in (list(reversed(rows[0])), rows[-1]):
    d.paint([d.bm.faces.new(row)], "working_tool", CHAR)
bmesh.ops.recalc_face_normals(d.bm, faces=d.bm.faces[:])
bit = d.to_object(origin=g(0, 0.5, 2.4), parent=root)

# Clean bold bolted cream rear shield plate: EXACT AABB (-1.1,-0.3,-1.125)..(1.1,1.5,-0.875) matching NB3!
p = Part("DrillPlate")
box(p, "part_state", (2.2, 1.8, 0.21), (0, 0.6, -0.98), "bone")
with p.region(bevel=0.008, detail=1):
    # Subtle perimeter rim frame reaching exact -1.125..-0.875
    box(p, "part_state", (2.2, 0.085, 0.25), (0, 1.4575, -1.0), STEEL)
    box(p, "part_state", (2.2, 0.085, 0.25), (0, -0.2575, -1.0), CHAR)
with p.region(bevel=0, subsurf=0, detail=1):
    for side in (-1, 1):
        box(p, "part_state", (0.085, 1.64, 0.25), (side * 1.0575, 0.60, -1.0), STEEL)
        for y in (-0.06, 1.26):
            p.cyl("part_state", 0.075, 0.075, 0.045, segs=6, loc=g(side * 0.88, y, -1.102),
                  rot=(math.pi / 2, 0, 0), color=CHAR)
            p.cyl("part_state", 0.045, 0.045, 0.055, segs=6, loc=g(side * 0.88, y, -1.097),
                  rot=(math.pi / 2, 0, 0), color=WORN)
measured_part(p, (-1.1, -0.3, -1.125), (1.1, 1.5, -0.875))
bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
plate = p.to_object(origin=g(0, 0.6, -1.0), parent=root)

for obj in (body, bit, plate):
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

for name, at in (("DrillHead", (0, 1.3, 0)), ("DrillCarriage", (0, 0.5, 1.3)),
                 ("DrillRails", (0, 0.3, 1.3)), ("DrillFeet", (0, -1.025, 0)),
                 ("bit_axis", (0, 0.5, 2.4)), ("bit_tip", (0, 0.5, 3.6)),
                 ("rail_slide", (0, 0.5, 1.3)), ("plate_attach", (0, 0.6, -1.0))):
    common.empty(name, g(*at), parent=root)

bpy.context.view_layer.update()
print("MESH_COUNTS", [(o.name, common.tris(o)) for o in (body, bit, plate)])
assert common.tri_total(root) <= 7500, common.tri_total(root)
assert sum(len(o.data.materials) for o in (body, bit, plate)) == 3
print("EDC RECIPE: %d T / 3 surfaces; core radius 0.8, height 2.2; screw 0.9 x 2.4; plate rear" % common.tri_total(root))
opts = common.args()
output = opts["out"] or os.path.join(common.MODELS, "world_two", "enemy_drill_crew.glb")
common.export(root, output)
with open(output, "rb") as handle:
    exported = handle.read()
gltf = json.loads(exported[20:20 + struct.unpack_from("<I", exported, 12)[0]])
vertices = sum(gltf["accessors"][primitive["attributes"]["POSITION"]]["count"]
               for mesh in gltf["meshes"] for primitive in mesh["primitives"])
assert vertices <= 9000, vertices
print("EDC EXPORT: %d T / %d V / 3 D" % (common.tri_total(root), vertices))


def preview(outdir):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    cycles_device.use(scene)
    scene.cycles.samples = 12
    scene.cycles.use_denoising = True
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 4
    scene.render.resolution_x, scene.render.resolution_y = 960, 720
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "Standard"
    scene.world = bpy.data.worlds.new("PreviewWorld")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.45, 0.49, 0.53, 1)
    scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.65
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, -1.105))
    bpy.context.object.data.materials.append(common._flat("PreviewFloor", "b9b4a7"))
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=1.0, location=g(-2.4, -0.1, 0.6))
    ball = bpy.context.object
    ball.name = "ReferenceBall_2m"
    ball.data.materials.append(common._flat("ReferenceBone", "bone"))
    for polygon in ball.data.polygons:
        polygon.use_smooth = True
    lamp = bpy.data.lights.new("PreviewKey", "AREA")
    lamp.energy, lamp.shape, lamp.size = 1500, "DISK", 7
    light = bpy.data.objects.new("PreviewKey", lamp)
    scene.collection.objects.link(light)
    light.location = (-3, -4, 8)
    common._look(light, (0, -1, 0.4))
    cam = bpy.data.objects.new("PreviewCamera", bpy.data.cameras.new("PreviewCamera"))
    scene.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    scene.camera = cam
    os.makedirs(outdir, exist_ok=True)
    corners = [Vector((x, y, z)) for x in (-3.4, 1.1) for y in (-3.6, 1.125) for z in (-1.1, 1.82)]
    for name, direction, withdrawal in (("front", (0, -1, 0), 0), ("side", (1, 0, 0), 0),
                                        ("three-quarter", (1, -1.5, 0.85), 0),
                                        ("wind-up", (1, -1.5, 0.85), 0.25)):
        bit.location = Vector(g(0, 0.5, 2.4 - withdrawal))
        target = Vector((-1.15, -1.2375, 0.36))
        cam.location = target + Vector(direction).normalized() * 14
        common._look(cam, target)
        rotation = cam.rotation_euler.to_matrix().transposed()
        points = [rotation @ (point - target) for point in corners]
        width = max(v.x for v in points) - min(v.x for v in points)
        height = max(v.y for v in points) - min(v.y for v in points)
        cam.data.ortho_scale = max(width, height * 4 / 3) * 1.14
        scene.render.filepath = os.path.join(outdir, name + ".png")
        bpy.ops.render.render(write_still=True)
    bit.location = Vector(g(0, 0.5, 2.4))
    with open(os.path.join(outdir, "preview.json"), "w") as handle:
        json.dump({"engine": "Cycles", "device": bpy.context.scene.cycles.device, "samples": 12, "reference_ball_diameter_m": 2,
                   "views": ["front", "side", "three-quarter", "wind-up"], "windup_withdrawal_m": 0.25}, handle, indent=2)


if opts["render"]:
    preview(opts["render"])
