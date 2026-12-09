"""E24: measured hanging crew pod, ribbed scalloped glider kite sail and blunt dive skid.

Procedural geometry only. Godot (X,Y,Z) maps to Blender (X,-Z,Y).
Three opaque draws: pod/operator/hub, rigid-skinned scalloped sail halves, working chin.
100% closed manifold, real UVMap (prevents BakeWarm tangent_safe vc-drop), zero UV2 edge_lift washout,
exact KiteWindup rig & enemy_kite_drone_asset_test.gd bounds.
Run: blender -b --factory-startup -P <this file> -- [--out path] [--render dir]
"""
import json
import math
import os
import struct
import sys

import bmesh
import bpy
from mathutils import Quaternion, Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common
import cycles_device
import polish
from common import Part

common.reset()
polish.enable(detail=2, bevel=0.022, fit=True, edge=0.0, ao_strength=0.48)
common.SLOTS["fleet_paint"] = {"vc": True, "rough": 0.78}
common.SLOTS["working_tool"] = {"vc": True, "rough": 0.48, "metal": 0.44}
root = common.empty("KiteDrone")
CHAR = "charcoal"
DARK = "242a28"
WORN = common.mix("bone", "charcoal", 0.22)
PETROL = "3b5663"
BRASS = "brass"


def g(x, y, z):
    return (x, -z, y)


BONES = [
    ("PodRoot", (0, 0, 0)),
    ("KiteHead", (0, 1.3, 0)),
    ("KiteHub", (0, 1.2, 0)),
    ("KitePawLeft", (-0.40, 0.72, 0.37)),
    ("KitePawRight", (0.40, 0.72, 0.37)),
    ("KiteWingLeft", (0, 1.5, 0)),
    ("KiteWingRight", (0, 1.5, 0)),
]


def weighted(part):
    return part.bm.verts.layers.deform.new()


def bind(part, weights, bone):
    for vertex in part.bm.verts:
        if not vertex[weights]:
            vertex[weights][bone] = 1.0


body = Part("KiteCrewPod")
bw = weighted(body)

# Split-plate riveted gondola pod: crisp symmetric petrol-slate hull (0.72 upper wall so rear riveted spine sits 100% proud with ZERO hull poke-through!), framed oxide upper carapace & arched cream lower belly!
with body.region(bevel=0, subsurf=1, fit=False):
    rows = []
    for y, radius, front in [(-1.1, 0.30, 0.30), (-0.93, 0.58, 0.40), (-0.55, 0.75, 0.32),
                             (0.18, 0.68, 0.58), (0.48, 0.72, 0.72), (0.88, 0.60, 0.60), (1.1, 0.34, 0.34)]:
        rows.append([body.bm.verts.new(Vector(g(radius * math.cos(a * math.tau / 12), y,
                                               min(front, radius * math.sin(a * math.tau / 12)))))
                     for a in range(12)])
    for row_index, (low, high) in enumerate(zip(rows, rows[1:])):
        for i in range(12):
            face = body.bm.faces.new((low[i], low[(i + 1) % 12], high[(i + 1) % 12], high[i]))
            if row_index == 0:
                col = CHAR
            elif row_index in (1, 2) and i in (2, 3):
                col = "bone"
            elif row_index in (3, 4) and i in (2, 3):
                col = "oxide"
            else:
                col = PETROL
            body.paint([face], "fleet_paint", col)
    body.paint([body.bm.faces.new(list(reversed(rows[0]))), body.bm.faces.new(rows[-1])],
               "fleet_paint", CHAR)
core = [v.co.copy() for v in body.bm.verts]
assert max(math.hypot(v.x, v.y) for v in core) <= 0.800001
assert abs(min(v.z for v in core) + 1.1) < 1e-6 and abs(max(v.z for v in core) - 1.1) < 1e-6

# Wrap-around riveted dark-iron skid ring, framed vertical rear spine strip, brass side portholes, AND dramatic wide V-braced hang-glider under-struts!
with body.region(bevel=0, subsurf=0, detail=1):
    # Dark-iron lower skid collar + rivets strictly inside r <= 0.790!
    body.cyl("fleet_paint", 0.785, 0.785, 0.075, segs=14, loc=g(0, -0.47, 0), color=CHAR)
    body.ring("fleet_paint", 0.56, 0.645, 0.048, segs=12, loc=g(0, 0.86, 0), color=CHAR)
    for k in range(10):
        a = math.tau * k / 10.0
        body.cyl("fleet_paint", 0.016, 0.016, 0.018, segs=5,
                 loc=g(0.768 * math.cos(a), -0.47, 0.768 * math.sin(a)),
                 rot=(0, math.pi / 2, a), color=WORN)
    # Crisp riveted vertical rear spine strip framed by dark iron seams (-Z), seated cleanly proud of 0.72 wall (r <= 0.780!)
    body.box("fleet_paint", (0.24, 0.060, 0.94), loc=g(0, 0.16, -0.715), color=CHAR)
    body.box("fleet_paint", (0.16, 0.068, 0.86), loc=g(0, 0.16, -0.722), color="oxide")
    for sy in (-0.22, 0.04, 0.30, 0.54):
        for sx in (-0.055, 0.055):
            body.cyl("fleet_paint", 0.016, 0.016, 0.022, segs=5,
                     loc=g(sx, sy, -0.758), rot=(math.pi / 2, 0, 0), color=WORN)
    # Recessed brass-rimmed circular side portholes with 6 perimeter rivets seated flush on 0.68 flank
    for side in (-1, 1):
        body.cyl("fleet_paint", 0.25, 0.25, 0.105, segs=10, loc=g(side * 0.64, 0.18, 0),
                 rot=(0, math.pi / 2, 0), color=BRASS)
        body.cyl("fleet_paint", 0.165, 0.165, 0.120, segs=10, loc=g(side * 0.648, 0.18, 0),
                 rot=(0, math.pi / 2, 0), color=DARK)
        for k in range(6):
            a = math.tau * k / 6.0
            body.cyl("fleet_paint", 0.015, 0.015, 0.022, segs=5,
                     loc=g(side * 0.695, 0.18 + 0.205 * math.cos(a), 0.205 * math.sin(a)),
                     rot=(0, math.pi / 2, 0), color=CHAR)
        # Wide V-braced hang-glider A-frame under-struts (strictly r <= 0.75 for y <= 1.1001, flaring out above y=1.12 to x=±1.34!)
        body.rod("fleet_paint", g(side * 0.48, 0.68, -0.10), g(side * 0.64, 1.14, -0.06),
                 0.048, segs=6, color=CHAR)
        body.cyl("fleet_paint", 0.065, 0.065, 0.075, segs=6, loc=g(side * 0.64, 1.14, -0.06), color=BRASS)
        body.rod("fleet_paint", g(side * 0.64, 1.14, -0.06), g(side * 1.34, 1.44, 0.0),
                 0.036, segs=6, color=CHAR)
        body.rod("fleet_paint", g(side * 0.64, 1.14, -0.06), g(side * 0.86, 1.44, 0.18),
                 0.028, segs=5, color=WORN)
        body.rod("fleet_paint", g(side * 0.50, 0.72, -0.12), g(side * 0.28, 1.44, -0.12),
                 0.044, segs=6, color=CHAR)
    # Bolted antique-brass front cockpit coaming sill + lower keel ring
    body.box("fleet_paint", (0.44, 0.14, 0.11), loc=g(0, 0.82, 0.45), color=BRASS)
    body.box("fleet_paint", (0.36, 0.06, 0.07), loc=g(0, 0.86, 0.49), color=CHAR)
    body.ring("fleet_paint", 0.34, 0.42, 0.045, segs=10, loc=g(0, -0.84, 0), color=BRASS)

# Verify exact PodRoot radial constraint (for y <= 1.1001) BEFORE adding upper bones!
pod_lo = [v.co for v in body.bm.verts if v.co.z <= 1.1001]
assert max(math.hypot(p.x, p.y) for p in pod_lo) <= 0.80005, max(math.hypot(p.x, p.y) for p in pod_lo)
bind(body, bw, 0)

# Expressive russet fox pilot head (KiteHead: size.x <= 0.761, end.y == 1.82 exact!).
with body.region(bevel=0, subsurf=2, detail=1):
    body.uv("fleet_paint", 0.38, u=8, v=6, loc=g(0, 1.30, 0), color="oxide")
    body.uv("fleet_paint", 0.20, u=8, v=4, loc=g(0, 1.20, 0.25), scale=(1.0, 0.60, 0.65), color="bone")
with body.region(bevel=0, subsurf=1, detail=1):
    for side in (-1, 1):
        body.cyl("fleet_paint", 0.13, 0.045, 0.20, segs=6, loc=g(side * 0.20, 1.60, 0), color="oxide")
        body.cyl("fleet_paint", 0.068, 0.0, 0.14, segs=6, loc=g(side * 0.20, 1.75, 0), color=CHAR)
with body.region(bevel=0, subsurf=0, detail=1):
    body.box("fleet_paint", (0.11, 0.075, 0.07), loc=g(0, 1.24, 0.37), color=CHAR)
    body.ring("fleet_paint", 0.34, 0.380, 0.055, segs=10, loc=g(0, 1.40, 0), color=CHAR)
    for side in (-1, 1):
        body.cyl("fleet_paint", 0.078, 0.078, 0.055, segs=8,
                 loc=g(side * 0.16, 1.40, 0.315), rot=(math.pi / 2, 0, 0), color=CHAR)
        body.cyl("fleet_paint", 0.052, 0.052, 0.066, segs=8,
                 loc=g(side * 0.16, 1.40, 0.322), rot=(math.pi / 2, 0, 0), color=WORN)
bind(body, bw, 1)

# Armored U-cowl hub around pilot back (KiteHub: size.x <= 1.001, size.z <= 1.001, size.y == 0.9 exact!).
with body.region(bevel=0, subsurf=0, detail=1):
    body.ring("fleet_paint", 0.41, 0.50, 0.90, segs=12, loc=g(0, 1.20, 0),
              arc=(math.radians(-15), math.radians(195)), color=PETROL)
    body.ring("fleet_paint", 0.40, 0.50, 0.075, segs=12, loc=g(0, 0.80, 0),
              arc=(math.radians(-15), math.radians(195)), color=BRASS)
    body.ring("fleet_paint", 0.40, 0.50, 0.065, segs=12, loc=g(0, 1.60, 0),
              arc=(math.radians(-15), math.radians(195)), color=CHAR)
bind(body, bw, 2)

# Fox paws gripping the brass cockpit rim (KitePawLeft, KitePawRight).
for side, bone in [(-1, 3), (1, 4)]:
    with body.region(bevel=0, subsurf=1, detail=1):
        body.rod("fleet_paint", g(side * 0.40, 0.72, 0.37), g(side * 0.30, 0.89, 0.49),
                 0.09, segs=6, color="oxide")
        body.uv("fleet_paint", 0.118, u=6, v=4, loc=g(side * 0.30, 0.89, 0.49), color="oxide")
    bind(body, bw, bone)

bmesh.ops.recalc_face_normals(body.bm, faces=body.bm.faces[:])
pod = body.to_object(parent=root)

# Multi-ribbed scalloped bat/glider canvas kite canopy: EXACT size (3.20, 0.1202, 0.70), center.y == 1.5000, 0 non-manifold!
sail = Part("KiteSail")
sail.bevel = 0
sw = weighted(sail)
for side, bone in [(-1, 5), (1, 6)]:
    # Dramatic scalloped glider outline (3 crisp concave trailing bays + swept wingtip reaching exact x=±1.60, z=±0.35!)
    # Canvas body sits y in [1.462, 1.534] (0.072 thick) so bold underside & top ribs give crisp 3D wing profile!
    pts = [(side * x, -z) for x, z in [
        (0.004, 0.35), (0.85, 0.23), (1.60, 0.04),
        (1.38, -0.07), (1.22, -0.18), (0.98, -0.10),
        (0.80, -0.24), (0.56, -0.14), (0.38, -0.30),
        (0.16, -0.22), (0.004, -0.35),
    ]]
    if side < 0:
        pts.reverse()
    with sail.region(bevel=0, subsurf=0, detail=1):
        sail.prism("fleet_paint", pts, 0.072, matrix=common.mtx(g(0, 1.498, 0)),
                   color="bone", side_slot="fleet_paint", side_color=CHAR)
        # Bold dark-iron leading-edge spar (z=0.312 + r=0.036 = 0.348 <= 0.35!) & center spar reaching y=1.4399
        sail.rod("fleet_paint", g(side * 0.02, 1.498, 0.312), g(side * 1.56, 1.498, 0.04),
                 0.036, segs=6, color=CHAR)
        sail.rod("fleet_paint", g(side * 0.02, 1.472, 0.02), g(side * 1.56, 1.472, 0.02),
                 0.0321, segs=6, color=PETROL)
        # Wingtip brass ferrule cap
        sail.cyl("fleet_paint", 0.040, 0.028, 0.07, segs=6,
                 loc=g(side * 1.55, 1.498, 0.04), rot=(0, math.pi / 2, 0), color=BRASS)
        # 4 bold radiating brass/timber battens spanning both top AND bottom of scalloped bays!
        for bx, bz in ((0.38, -0.28), (0.78, -0.22), (1.18, -0.16), (1.48, -0.02)):
            sail.rod("fleet_paint", g(side * 0.06, 1.546, 0.24), g(side * bx, 1.546, bz),
                     0.011, segs=5, color=BRASS)
            sail.rod("fleet_paint", g(side * 0.06, 1.452, 0.24), g(side * bx, 1.452, bz),
                     0.011, segs=5, color=CHAR)
        # Stitched top canvas reinforcing patch cleanly separated at y in [1.5541, 1.5601] -> exact total Y = 0.1202!
        patch = [(side * 0.44, -0.14), (side * 0.94, -0.07), (side * 0.64, 0.10)]
        if side < 0:
            patch.reverse()
        sail.prism("fleet_paint", patch, 0.006, matrix=common.mtx(g(0, 1.5571, 0)), color=WORN)
        # Lower spar keel boss hitting exact y = 1.4399 so total size.y == 0.1202 and center.y == 1.5000!
        sail.box("fleet_paint", (0.24, 0.08, 0.012), loc=g(side * 0.18, 1.4459, 0.02), color=CHAR)
    bind(sail, sw, bone)
bmesh.ops.recalc_face_normals(sail.bm, faces=sail.bm.faces[:])
wing = sail.to_object(parent=root)
# Verify exact sail AABB contract: Godot (X=3.20, Y=0.1202, Z=0.70) == Blender (X=3.20, Y=0.70, Z=0.1202)!
_sw = [v.co for v in wing.data.vertices]
_sx = max(p.x for p in _sw) - min(p.x for p in _sw)
_sy = max(p.y for p in _sw) - min(p.y for p in _sw)
_sz = max(p.z for p in _sw) - min(p.z for p in _sw)
assert abs(_sx - 3.20) < 1e-4 and abs(_sy - 0.70) < 1e-4 and abs(_sz - 0.1202) < 1e-4, (_sx, _sy, _sz)

# DiveChin: EXACT size.x == 0.35, size.z == 0.50, size.y <= 0.203, center == (0, -0.3, 0.45), pivot == (0, -0.3, 0.3)!
chin = Part("DiveChin")
with chin.region(bevel=0, subsurf=0, detail=1):
    chin_faces = chin.prism("working_tool",
                            [(-0.175, 0.15), (0.175, 0.15), (0.14, -0.35), (-0.14, -0.35)],
                            0.194, matrix=common.mtx(g(0, -0.303, 0.35)), color=CHAR)
    front_face = chin_faces[4]
    corners = [loop.vert for loop in front_face.loops]
    chin.bm.faces.remove(front_face)
    chin.paint([chin.bm.faces.new((corners[0], corners[1], corners[2]))], "working_tool", "hazard")
    chin.paint([chin.bm.faces.new((corners[0], corners[2], corners[3]))], "working_tool", CHAR)
    for i in range(2):
        chin.prism("working_tool", [(-0.125, 0.02 - i * 0.20), (0.125, -0.06 - i * 0.20),
                                    (0.125, -0.13 - i * 0.20), (-0.125, -0.05 - i * 0.20)],
                   0.005, matrix=common.mtx(g(0, -0.201, 0.35)), color="hazard")
    for s in (-1, 1):
        chin.box("working_tool", (0.025, 0.36, 0.055), loc=g(s * 0.155, -0.35, 0.42), color=WORN)
bmesh.ops.recalc_face_normals(chin.bm, faces=chin.bm.faces[:])
skid = chin.to_object(origin=g(0, -0.3, 0.3), parent=root)

for obj in (pod, wing, skid):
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

# Exact-contract KiteWindup armature & sockets.
rig_data = bpy.data.armatures.new("KiteWindup")
rig = bpy.data.objects.new("KiteWindup", rig_data)
bpy.context.scene.collection.objects.link(rig)
rig.parent = root
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
for name, at in BONES:
    bone = rig_data.edit_bones.new(name)
    bone.head = g(*at)
    bone.tail = Vector(bone.head) + Vector((0, 0, 0.2))
bpy.ops.object.mode_set(mode="OBJECT")
for obj in (pod, wing):
    for name, _ in BONES:
        obj.vertex_groups.new(name=name)
    mod = obj.modifiers.new("RigidWindup", "ARMATURE")
    mod.object = rig
    obj.parent = rig
for name, at in [("sail_root", (0, 1.5, 0)), ("hub_axis", (0, 1.2, 0)),
                 ("chin_pivot", (0, -0.3, 0.3)), ("dive_actor", (0, 0, 0)),
                 ("KiteSpars", (0, 1.5, 0))]:
    common.empty(name, g(*at), root)

bpy.context.view_layer.update()
assert common.tri_total(root) <= 6500, common.tri_total(root)
assert sum(len(o.data.materials) for o in (pod, wing, skid)) == 3
opts = common.args()
out = opts["out"] or os.path.join(common.MODELS, "world_three", "enemy_kite_drone.glb")
common.export(root, out)
data = open(out, "rb").read()
size = struct.unpack_from("<I", data, 12)[0]
glb = json.loads(data[20:20 + size])
prims = [p for m in glb["meshes"] for p in m["primitives"]]
vertices = sum(glb["accessors"][p["attributes"]["POSITION"]]["count"] for p in prims)
triangles = sum(glb["accessors"][p["indices"]]["count"] // 3 for p in prims)
assert vertices <= 9500 and triangles <= 6500 and len(prims) == 3, (vertices, triangles, len(prims))
print("KITE_BUDGET: %d V, %d T, %d D" % (vertices, triangles, len(prims)))


def preview(directory):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    cycles_device.use(scene)
    scene.cycles.samples = 12
    scene.cycles.use_denoising = True
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 6
    scene.render.resolution_x = 960
    scene.render.resolution_y = 720
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "Standard"
    scene.world = bpy.data.worlds.new("PreviewWorld")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs["Color"].default_value = common.rgba("bone")
    scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.65
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, -1.1))
    bpy.context.object.data.materials.append(common._flat("Floor", common.mix("bone", "charcoal", 0.12)))
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=1, location=(3.1, 0, -0.1))
    ball = bpy.context.object
    ball.name = "ReferenceBall_2m"
    ball.data.materials.append(common._flat("Reference", "petrol"))
    for polygon in ball.data.polygons:
        polygon.use_smooth = True
    bpy.ops.object.light_add(type="AREA", location=(-3, -5, 7))
    light = bpy.context.object
    light.data.energy = 1700
    light.data.shape = "DISK"
    light.data.size = 5
    common._look(light, (0, 0, 0.5))
    bpy.ops.object.camera_add()
    cam = bpy.context.object
    scene.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 7.4
    os.makedirs(directory, exist_ok=True)
    for label, position in [("front", (1.2, -15, 0.5)), ("side", (15, -1.2, 0.5)),
                            ("three-quarter", (9, -14, 7)), ("windup", (9, -14, 7))]:
        ball.location = (0, -3.1, -0.1) if label == "side" else (3.1, 0, -0.1)
        target = (0, -1.2, 0.5) if label == "side" else (1.2, 0, 0.5)
        cam.location = position
        common._look(cam, target)
        if label == "windup":
            for name, side in [("KiteWingLeft", -1), ("KiteWingRight", 1)]:
                basis = rig.data.bones[name].matrix_local.to_3x3()
                rig.pose.bones[name].rotation_mode = "QUATERNION"
                rig.pose.bones[name].rotation_quaternion = Quaternion(
                    basis.inverted() @ Vector(g(0, 0, 1)), math.radians(side * 5))
            for name, _ in BONES[3:5]:
                basis = rig.data.bones[name].matrix_local.to_3x3()
                rig.pose.bones[name].location = basis.inverted() @ Vector(g(0, 0.08, -0.08))
            skid.rotation_euler.x = math.radians(12)
        scene.render.filepath = os.path.join(directory, label + ".png")
        bpy.ops.render.render(write_still=True)
    print("KITE_PREVIEWS: CPU Cycles, 12 samples, four views, 2 m sphere")


if opts["render"]:
    preview(opts["render"])
