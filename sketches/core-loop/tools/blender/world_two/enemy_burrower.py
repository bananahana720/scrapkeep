"""EBU: compact Fleet shovel rig; metres, Godot +Z forward, floor Y=-1.1.

Procedural bmesh only. Two body surfaces and one marker surface. The marker's
flat working inset shares part_state vertex paint and has a MarkerWorkingLip
shape key, so its WARN motion adds no fourth draw or independent attack clock.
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


def g(x, y, z):
    return (x, -z, y)


def G(*p):
    return Vector(g(*p))


common.reset()
polish.enable(detail=2, bevel=0.02, fit=True, edge=0.0, ao_strength=0.48)
common.SLOTS["fleet_paint"] = {"vc": True, "rough": 0.78}
common.SLOTS["working_tool"] = {"vc": True, "rough": 0.48, "metal": 0.42}
common.SLOTS["part_state"] = {"vc": True, "rough": 0.82}
root = common.empty("Burrower")
body_root = common.empty("BurrowBody", parent=root)

STEEL = "53686d"
WORN = "a8aaa3"
CHAR = "charcoal"
BRASS = "brass"
DARK = "242a28"

b = Part("BurrowHull")

# Sculpted panelized petrol-teal & cream/bone egg capsule (12 radial segments, subsurf 1).
with b.region(bevel=0, subsurf=1):
    rows = []
    profile = [
        (-1.10, 0.39),
        (-0.95, 0.66),
        (-0.35, 0.74),
        (0.24, 0.65),
        (0.59, 0.43),
        (0.70, 0.27),
    ]
    SEGS = 12
    for y, radius in profile:
        row = []
        for k in range(SEGS):
            a = math.tau * k / SEGS
            x, z = radius * math.cos(a), radius * math.sin(a)
            if z > 0 and y >= -0.35:
                z *= 0.75
            yy = y - (max(0.0, z) * 0.54 if y > -0.35 else 0.0)
            row.append(b.bm.verts.new(G(x, yy, z)))
        rows.append(row)
    b.paint([b.bm.faces.new(list(reversed(rows[0])))], "fleet_paint", CHAR)
    for j in range(len(rows) - 1):
        for k in range(SEGS):
            if j == 0:
                col = CHAR
            elif j >= 4:
                col = "bone" if k in (1, 2, 3, 4, 8, 9, 10) else "petrol"
            else:
                col = "petrol" if k in (0, 1, 5, 6, 7, 11) else "bone"
            face = b.bm.faces.new((rows[j][k], rows[j][(k + 1) % SEGS],
                                   rows[j + 1][(k + 1) % SEGS], rows[j + 1][k]))
            b.paint([face], "fleet_paint", col)
    b.paint([b.bm.faces.new(rows[-1])], "fleet_paint", "bone")

# Subtle equatorial seam ring, dorsal vertical spine flange, lower trim & panel dome rivets.
with b.region(bevel=0, subsurf=0, detail=1):
    b.ring("fleet_paint", 0.71, 0.752, 0.036, segs=14, loc=g(0, -0.34, -0.02), color=CHAR)
    b.ring("fleet_paint", 0.62, 0.672, 0.030, segs=14, loc=g(0, -0.94, 0.0), color=STEEL)
    # Crisp vertical rear/dorsal seam rib matching NB3 turnaround
    b.rod("fleet_paint", g(0, -0.86, -0.68), g(0, -0.32, -0.74), 0.024, segs=6, color=CHAR)
    b.rod("fleet_paint", g(0, -0.32, -0.74), g(0, 0.24, -0.65), 0.024, segs=6, color=CHAR)
    b.rod("fleet_paint", g(0, 0.24, -0.65), g(0, 0.62, -0.42), 0.024, segs=6, color=CHAR)
    for a_deg in (20, 160, 205, 245, 295, 335):
        a = math.radians(a_deg)
        for y, r in ((-0.58, 0.735), (-0.12, 0.715), (0.24, 0.625)):
            x, z = r * math.cos(a), r * math.sin(a)
            if z > 0.25:
                continue
            b.cyl("fleet_paint", 0.020, 0.015, 0.024, segs=5,
                  loc=g(x, y, z), rot=(0, math.pi / 2, a), color=WORN)

for name, at in [("SidePaddles", (0, -0.95, -0.1)), ("CrewVisor", (0, 0.5, 0.35)),
                 ("Exhaust", (0, 0.925, -0.4)), ("ShovelNose", (0, -0.65, 0.52))]:
    common.empty(name, g(*at), body_root)

# Armored side track/paddle pods with roller hubs, brass rivets, mudguards and piston arms.
for s in (-1, 1):
    with b.region(bevel=0.012, detail=1):
        b.box("fleet_paint", (0.19, 0.50, 0.19), loc=g(s * 0.545, -0.95, -0.10), color="petrol")
        b.box("fleet_paint", (0.21, 0.52, 0.042), loc=g(s * 0.545, -0.84, -0.10), color="bone")
    with b.region(bevel=0, subsurf=0, detail=1):
        b.box("fleet_paint", (0.16, 0.45, 0.065), loc=g(s * 0.545, -1.062, -0.10), color=CHAR)
        for z in (-0.27, -0.10, 0.07):
            b.cyl("fleet_paint", 0.054, 0.054, 0.036, segs=7,
                  loc=g(s * 0.642, -0.96, z), rot=(0, math.pi / 2, 0), color=CHAR)
            b.cyl("fleet_paint", 0.025, 0.025, 0.046, segs=5,
                  loc=g(s * 0.646, -0.96, z), rot=(0, math.pi / 2, 0), color=BRASS)
        b.rod("fleet_paint", g(s * 0.585, -0.44, -0.18), g(s * 0.585, -0.88, -0.18), 0.064, segs=7, color=CHAR)
        b.rod("fleet_paint", g(s * 0.585, -0.58, -0.18), g(s * 0.585, -0.84, -0.18), 0.044, segs=7, color=WORN)
        b.box("fleet_paint", (0.042, 0.18, 0.27), loc=g(s * 0.635, -0.37, -0.18), color=CHAR)
        b.box("fleet_paint", (0.048, 0.15, 0.052), loc=g(s * 0.640, -0.33, -0.12), color="bone")
        for y in (-0.25, -0.49):
            b.rod("fleet_paint", g(s * 0.62, y, -0.18), g(s * 0.665, y, -0.18), 0.026, segs=5, color=WORN)

# Overhanging beveled cream-capped visor hood with corner bolts + fox pilot gripping sill.
with b.region(bevel=0.012, detail=1):
    b.box("fleet_paint", (0.55, 0.26, 0.35), loc=g(0, 0.49, 0.34), color=CHAR)
    b.box("fleet_paint", (0.61, 0.32, 0.055), loc=g(0, 0.685, 0.365), color="bone")
with b.region(bevel=0, subsurf=0, detail=1):
    b.box("fleet_paint", (0.45, 0.18, 0.25), loc=g(0, 0.48, 0.405), color=DARK)
    b.box("fleet_paint", (0.57, 0.09, 0.046), loc=g(0, 0.32, 0.465), color=STEEL)
    for s in (-1, 1):
        b.box("fleet_paint", (0.068, 0.28, 0.33), loc=g(s * 0.285, 0.49, 0.345), color="petrol")
        b.cyl("fleet_paint", 0.025, 0.025, 0.026, segs=6, loc=g(s * 0.23, 0.72, 0.44), color=WORN)
        b.cyl("fleet_paint", 0.025, 0.025, 0.026, segs=6, loc=g(s * 0.23, 0.72, 0.27), color=WORN)
with b.region(bevel=0, subsurf=2, detail=1):
    b.uv("fleet_paint", 0.132, u=8, v=4, loc=g(0, 0.50, 0.45), scale=(1.0, 0.72, 1.0), color="oxide")
    b.uv("fleet_paint", 1.0, u=6, v=4, loc=g(0, 0.455, 0.555), scale=(0.068, 0.028, 0.032), color="bone")
with b.region(bevel=0, subsurf=1, detail=1):
    for s in (-1, 1):
        b.cyl("fleet_paint", 0.046, 0.012, 0.072, segs=5, loc=g(s * 0.082, 0.60, 0.44), color="oxide")
        b.cyl("fleet_paint", 0.026, 0.0, 0.050, segs=5, loc=g(s * 0.082, 0.648, 0.44), color=CHAR)
        b.uv("fleet_paint", 0.060, u=6, v=4, loc=g(s * 0.18, 0.35, 0.485), color="oxide")
with b.region(bevel=0, subsurf=0, detail=1):
    b.box("fleet_paint", (0.032, 0.024, 0.022), loc=g(0, 0.47, 0.583), color=CHAR)
    for s in (-1, 1):
        b.box("fleet_paint", (0.026, 0.018, 0.028), loc=g(s * 0.050, 0.535, 0.572), color=CHAR)

# Stepped flanged exhaust stack (top reaches exactly y = 1.1000).
with b.region(bevel=0, subsurf=0, detail=1):
    b.cyl("fleet_paint", 0.14, 0.13, 0.055, segs=10, loc=g(0, 0.56, -0.40), color=CHAR)
    b.cyl("fleet_paint", 0.115, 0.10, 0.24, segs=10, loc=g(0, 0.69, -0.40), color=STEEL)
    b.cyl("fleet_paint", 0.092, 0.092, 0.26, segs=10, loc=g(0, 0.93, -0.40), color="petrol")
    for yy in (0.85, 0.96):
        b.ring("fleet_paint", 0.092, 0.112, 0.026, segs=10, loc=g(0, yy, -0.40), color=CHAR)
    b.cyl("fleet_paint", 0.112, 0.122, 0.044, segs=10, loc=g(0, 1.078, -0.40), color=CHAR)
    b.cyl("fleet_paint", 0.070, 0.070, 0.016, segs=10, loc=g(0, 1.092, -0.40), color=DARK)

# Armored teal shovel cheek housings flanking the blade (strictly inside r <= 0.79).
with b.region(bevel=0.010, detail=1):
    for s in (-1, 1):
        b.box("fleet_paint", (0.068, 0.32, 0.45), loc=g(s * 0.382, -0.68, 0.48), color="petrol")
        b.box("fleet_paint", (0.078, 0.28, 0.050), loc=g(s * 0.382, -0.455, 0.47), color="bone")
with b.region(bevel=0, subsurf=0, detail=1):
    for s in (-1, 1):
        b.cyl("fleet_paint", 0.030, 0.030, 0.036, segs=6,
              loc=g(s * 0.422, -0.68, 0.50), rot=(0, math.pi / 2, 0), color=WORN)

# Hero canted shovel blade (working_tool, 100% closed manifold!) + beveled worn lip + hazard chevron bars.
blade_pts = [
    (-0.355, -0.92, 0.35), (0.355, -0.92, 0.35), (0.32, -0.92, 0.678), (-0.32, -0.92, 0.678),
    (-0.355, -0.42, 0.35), (0.355, -0.42, 0.35), (0.32, -0.52, 0.678), (-0.32, -0.52, 0.678),
]
blade = [b.bm.verts.new(G(*p)) for p in blade_pts]
for indices in [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]:
    b.paint([b.bm.faces.new([blade[i] for i in indices])], "working_tool", CHAR)

with b.region(bevel=0, subsurf=0, detail=1):
    b.box("working_tool", (0.62, 0.085, 0.052), loc=g(0, -0.915, 0.684), color=WORN)
    for s in (-1, 1):
        b.rod("working_tool", g(s * 0.21, -0.58, 0.34), g(s * 0.21, -0.68, 0.61), 0.040, segs=6, color=WORN)
        b.cyl("working_tool", 0.026, 0.026, 0.036, segs=6,
              loc=g(s * 0.26, -0.56, 0.682), rot=(math.pi / 2, 0, 0), color=WORN)

with b.region(bevel=0, subsurf=0):
    for x0 in (-0.27, -0.04, 0.17):
        x1 = min(x0 + 0.11, 0.295)
        x2 = min(x0 + 0.195, 0.295)
        x3 = min(x0 + 0.085, 0.295)
        y_lo, y_hi = -0.87, -0.555
        z0, z1 = 0.680, 0.694
        quad_xy = [(x0, y_lo), (x1, y_lo), (x2, y_hi), (x3, y_hi)]
        back = [b.bm.verts.new(G(px, py, z0)) for px, py in quad_xy]
        front = [b.bm.verts.new(G(px, py, z1)) for px, py in quad_xy]
        faces = [
            b.bm.faces.new(list(reversed(back))),
            b.bm.faces.new(front),
        ]
        for i in range(4):
            ni = (i + 1) % 4
            faces.append(b.bm.faces.new((back[i], back[ni], front[ni], front[i])))
        b.paint(faces, "working_tool", "hazard")

bmesh.ops.recalc_face_normals(b.bm, faces=b.bm.faces[:])
body = b.to_object(parent=body_root)

# Clean weathered charcoal BurrowMarker disc with front-only hazard rim blocks + 3 front indicator pods (100% manifold!).
m = Part("BurrowMarker")
m.bevel = 0
m.subsurf = 0
m.cyl("part_state", 1.60, 1.60, 0.044, segs=12, loc=g(0, -1.102, 0), color=CHAR)
m.cyl("part_state", 1.40, 1.40, 0.020, segs=12, loc=g(0, -1.074, 0), color=DARK)
m.ring("part_state", 1.42, 1.585, 0.018, segs=12, loc=g(0, -1.070, 0), color=common.mix("charcoal", "bone", 0.30))
for k in range(12):
    a = math.tau * k / 12.0
    m.cyl("part_state", 0.026, 0.026, 0.012, segs=3, loc=g(1.50 * math.cos(a), -1.058, 1.50 * math.sin(a)), color=STEEL)
# Front-only 3 bold hazard warning pads (+Z arc, matching NB3 ref!)
for i in range(3):
    a = math.radians(66 + i * 24)
    px, pz = 1.48 * math.cos(a), 1.48 * math.sin(a)
    m.box("part_state", (0.22, 0.13, 0.014), loc=g(px, -1.058, pz),
          rot=(0, 0, -(a - math.pi / 2)), color="hazard")

# MarkerWorkingLip: 5 separate closed prisms with 0.008 gaps so 0 non-manifold edges!
# Base verts: abs(x) <= 0.50, z in [0.90, 1.10], y in [-1.143, -1.133].
for i in range(5):
    x0 = -0.5 + i * 0.2 + 0.004
    x1 = -0.5 + (i + 1) * 0.2 - 0.004
    m.prism("part_state", [(x0, -0.905), (x1, -0.905), (x1, -1.095), (x0, -1.095)], 0.010,
            matrix=common.mtx(g(0, -1.138, 0)), color="hazard" if i % 2 == 0 else CHAR)
bmesh.ops.recalc_face_normals(m.bm, faces=m.bm.faces[:])
marker = m.to_object(parent=root)

for obj in (body, marker):
    uv = obj.data.uv_layers.new(name="UVMap")
    for loop in obj.data.loops:
        p = obj.data.vertices[loop.vertex_index].co
        uv.data[loop.index].uv = (p.x * 0.25 + 0.5, p.y * 0.25 + 0.5)

# Select MarkerWorkingLip vertices spatially on the final mesh (immune to any bmesh re-indexing!).
lip_ids = [v.index for v in marker.data.vertices
           if abs(v.co.x) <= 0.501 and -1.101 <= v.co.y <= -0.899 and v.co.z <= -1.130]
assert len(lip_ids) == 40, len(lip_ids)
marker.shape_key_add(name="Basis")
lip_key = marker.shape_key_add(name="MarkerWorkingLip")
for i in lip_ids:
    lip_key.data[i].co.z += 0.07

common.empty("MarkerWorkingLip", g(0, -1.07, 1.0), root)
for name, at in [("burrow_root", (0, 0, 0)), ("nose_forward", (0, -0.65, 0.70)),
                 ("marker_center", (0, -1.1, 0)), ("lane_origin", (0, 0, 0))]:
    common.empty(name, g(*at), root)

bpy.context.view_layer.update()
points = [body.matrix_world @ v.co for v in body.data.vertices]
radial = max(math.hypot(p.x, p.y) for p in points)
bottom, top = min(p.z for p in points), max(p.z for p in points)
m_pts = [marker.matrix_world @ v.co for v in marker.data.vertices]
m_h = max(p.z for p in m_pts) - min(p.z for p in m_pts)
tris = common.tri_total(root)
draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
print("EBU measured: %d T, %d D; body radial %.4f, Y %.4f..%.4f; marker H %.4f" % (
    tris, draws, radial, bottom, top, m_h))
assert tris <= 6000 and draws <= 3, (tris, draws)
assert radial <= 0.8001 and bottom >= -1.1001 and top <= 1.1001, (radial, bottom, top)
assert abs((top - bottom) - 2.2) <= 0.002, (bottom, top)
assert m_h <= 0.1005, m_h

opts = common.args()
path = opts["out"] or os.path.join(common.MODELS, "world_two", "enemy_burrower.glb")
os.makedirs(os.path.dirname(path), exist_ok=True)
polish.bake(root)
for obj in bpy.context.scene.objects:
    obj.select_set(False)
for obj in common.tree(root):
    obj.select_set(True)
bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                          export_yup=True, export_materials="EXPORT", export_vertex_color="ACTIVE",
                          export_extras=False, export_animations=False, export_cameras=False,
                          export_lights=False, export_try_sparse_sk=False)
common.canonical_indices(path, vertices=True)
print("EXPORTED", path)


def preview(outdir):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    cycles_device.use(scene)
    scene.cycles.samples = 12
    scene.cycles.use_denoising = True
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 4
    scene.render.resolution_x, scene.render.resolution_y = 960, 640
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "Standard"
    world = bpy.data.worlds.new("PreviewWorld")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.50, 0.55, 0.60, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.7
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, -1.13))
    bpy.context.object.data.materials.append(common._flat("floor", "bone"))
    ref = Part("ReferenceBall_2m")
    ref.uv("part_state", 1.0, u=32, v=16, loc=g(2.75, -0.1, 0), color="bone")
    ref.to_object()
    light = bpy.data.lights.new("softbox", "AREA")
    light.energy, light.size = 1300, 6
    lamp = bpy.data.objects.new("softbox", light)
    scene.collection.objects.link(lamp)
    lamp.location = (0, -4, 7)
    common._look(lamp, g(0, 0, 0))
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    scene.collection.objects.link(camera)
    scene.camera = camera
    os.makedirs(outdir, exist_ok=True)
    for label, at, target, ortho in [
        ("front", (1.3, -12, 0.1), (1.3, 0, 0.1), 6.5),
        ("side", (12, -1.3, 0.1), (0, -1.3, 0.1), 6.5),
        ("three-quarter", (7, -10, 5.5), (1.2, 0, -0.1), 6.5),
        ("wind-up", (7, -10, 6.5), (1.2, 0, -0.1), 6.5),
    ]:
        ball = bpy.data.objects["ReferenceBall_2m"]
        ball.location = (0, -2.75, 0) if label == "side" else (0, 0, 0)
        if label == "side":
            ball.location.x = -2.75
        body_root.location.z = -3 if label == "wind-up" else 0
        marker.hide_render = label != "wind-up"
        lip_key.value = 1 if label == "wind-up" else 0
        camera.data.type = "ORTHO"
        camera.data.ortho_scale = ortho
        camera.location = at
        common._look(camera, target)
        scene.render.filepath = os.path.join(outdir, label + ".png")
        bpy.ops.render.render(write_still=True)
    print("EBU previews: CPU Cycles, 12 samples, four views, 2 m reference ball")


if opts["render"]:
    preview(opts["render"])
