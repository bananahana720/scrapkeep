"""PMB: monumental Fleet scrap impact-press Miniboss, three opaque surfaces with rigid pose bones.

Origin is the unchanged 2.3 m / 6.9 m collider centre; forward is Godot -Z (Blender +Y).
Matching enemy_miniboss_ref.png across all 4 angles:
- Broad petrol-teal & weathered rust-oxide press hull with 5 dorsal crown spikes, armored visor
  brow, twin rear exhaust smokestacks, hydraulic hoses, and bolted stomp feet.
- Colossal blocky riveted rectangular crusher gauntlets on heavy wide hydraulic piston arms,
  100% consistent in bulk and silhouette from front, 3/4, side, and rear!
- Giant bolted slate-steel double-door armor shutters framing the recessed central mint core,
  plus elevated mint halo ring with 3 crown prongs.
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
import common
import cycles_device
import polish
from common import Part

common.reset()
common.SLOTS["fleet_paint"] = {"vc": True, "rough": 0.74}
common.SLOTS["part_state"] = {"vc": True, "rough": 0.42, "metal": 0.58}
common.SLOTS["core_state"] = {"color": "petrol", "rough": 0.4}
# Explicit chamfers + sharp_angle=72 shares bevel normals cleanly -> stays <=4900 V & 0 UV2 cream washout!
polish.enable(detail=1, subsurf=0, bevel=0.0, sharp_angle=72.0, edge=0.0, ao_strength=0.46)
root = common.empty("Miniboss")

GROUND = -3.45
PETROL = common.mix("petrol", "charcoal", 0.14)
PETROL_DARK = common.mix("petrol", "charcoal", 0.40)
PETROL_HI = common.mix("petrol", "bone", 0.08)
OXIDE = "8e442c"
OXIDE_DARK = common.mix("oxide", "charcoal", 0.32)
CHAR = "1d2221"
SLATE = "495761"
SLATE_DARK = "343f47"
WORN = common.mix("charcoal", "bone", 0.48)
BRASS = "brass"
MINT = "mint"


def g(x, y, z):
    return (x, -z, y)


bone_rows = [
    ("MinibossBody", (0, 0, 0)),
    ("MinibossFootLeft", (-1.15, -1.9, 0)),
    ("MinibossFootRight", (1.15, -1.9, 0)),
    ("MinibossFistLeft", (-1.9, 1.5, 0)),
    ("MinibossFistRight", (1.9, 1.5, 0)),
    ("MinibossPlateLeft", (-2.05, 0.5, -1.95)),
    ("MinibossPlateRight", (2.05, 0.5, -1.95)),
    ("MinibossHalo", (0, 4.65, 0)),
]


def weights(part):
    layer = part.bm.verts.layers.deform.new()

    def bind(index):
        for vertex in part.bm.verts:
            if not vertex[layer]:
                vertex[layer][index] = 1.0
    return bind


def front_prism(part, slot, outline, depth, at, color):
    return part.prism(slot, outline, depth,
                      matrix=common.mtx(g(*at), (math.pi / 2, 0, 0)), color=color)


def finish(part):
    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    obj = part.to_object(parent=root)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    layer = bm.verts.layers.deform.active
    if layer is not None:
        for vertex in bm.verts:
            w = vertex[layer]
            if len(w) > 1:
                keep = max(sorted(w.keys()), key=lambda k: w[k])
                w.clear()
                w[keep] = 1.0
        bm.to_mesh(obj.data)
    bm.free()
    return obj


b = Part("MinibossHull")
b.subsurf = 0
b.bevel = 0.0
bind = weights(b)
SLOT = "fleet_paint"

# --- Bone 0 (MinibossBody): broad petrol-teal press hull, armored shoulders, visor brow, 5 dorsal spikes, rear stacks ---
b.cyl(SLOT, 1.58, 1.28, 1.44, segs=10, loc=g(0, -0.65, 0.12), color=PETROL)
b.cyl(SLOT, 1.58, 2.08, 2.04, segs=10, loc=g(0, 1.06, 0.12), color=PETROL)
# Heavy waist belt, hip buckle block, chest armor collar & rear armored boiler plate
b.cyl(SLOT, 1.66, 1.66, 0.24, segs=10, loc=g(0, -0.10, 0.12), color=CHAR)
b.box(SLOT, (0.72, 0.26, 0.42), loc=g(0, -0.10, 1.62), color=SLATE_DARK)
b.box(SLOT, (0.42, 0.10, 0.24), loc=g(0, -0.10, 1.74), color=BRASS)
b.cyl(SLOT, 2.12, 1.98, 0.18, segs=10, loc=g(0, 2.10, 0.12), color=CHAR)
# Rear armored boiler manifold, recessed louvre vents & tight rear-mounted exhaust stacks (no stray armpit rods!)
b.box(SLOT, (2.30, 0.46, 1.88), loc=g(0, 1.02, 1.36), color=PETROL_DARK)
b.box(SLOT, (1.88, 0.12, 1.48), loc=g(0, 1.02, 1.60), color=SLATE_DARK)
for ry in (0.52, 1.02, 1.52):
    b.box(SLOT, (1.46, 0.14, 0.14), loc=g(0, ry, 1.68), color=CHAR)
# Armored press-head visor hood
front_prism(b, SLOT, [(-.72, -.38), (.72, -.38), (.92, .12), (.66, .58), (-.66, .58), (-.92, .12)],
            .88, (0, 2.42, -.80), PETROL)
b.box(SLOT, (1.16, .12, .18), loc=g(0, 2.46, -1.27), color=CHAR)
b.box(SLOT, (1.56, .56, .24), loc=g(0, 2.86, -.88), color=WORN)
# Broad armored shoulder pauldrons (left weathered rust-oxide, right petrol-teal) + recessed rear exhaust manifolds
for side in (-1, 1):
    sh_col = OXIDE if side < 0 else PETROL_HI
    front_prism(b, SLOT, [(-.82, -.58), (.74, -.58), (.96, .08), (.64, .64), (-.68, .60)],
                1.78, (side * 1.68, 1.72, .08), sh_col)
    # Heavy shoulder armor yoke strap & outer joint cap
    b.box(SLOT, (0.28, 1.84, 0.24), loc=g(side * 1.68, 2.26, 0.08), color=CHAR)
    b.cyl(SLOT, 0.34, 0.34, 0.22, segs=8, loc=g(side * 2.28, 1.60, 0.04), rot=(0, math.pi / 2, 0), color=CHAR)
    # Heavy twin rear exhaust flue pipes hugged tight to upper back boiler (no awkward mushroom-cap funnels!)
    b.box(SLOT, (0.48, 0.44, 1.24), loc=g(side * .82, 1.62, 1.58), color=CHAR)
    b.box(SLOT, (0.54, 0.50, 0.18), loc=g(side * .82, 2.24, 1.58), color=SLATE_DARK)
    # Vertical front shutter hinge guide columns (cleanly framed, zero stray armpit rods!)
    b.rod(SLOT, g(side * 2.05, -.95, -1.95), g(side * 2.05, 1.78, -1.95), .15, segs=6, color=CHAR)
    for hy in (-0.65, 0.55, 1.55):
        b.cyl(SLOT, 0.23, 0.23, 0.24, segs=6, loc=g(side * 2.05, hy, -1.95), color=SLATE_DARK)
# 5 iconic angled dorsal crown spikes DEEPLY EMBEDDED into shoulders & upper hull with cast-iron collars (ZERO floating!)
for x, y_base, height in [(-1.42, 2.00, 1.25), (-.72, 2.18, 1.50), (0.0, 2.30, 1.66), (.72, 2.18, 1.40), (1.42, 2.00, 1.20)]:
    b.box(SLOT, (0.58, 0.62, 0.24), loc=g(x, y_base + 0.14, 0.14), color=CHAR)
    front_prism(b, SLOT, [(-.25, 0), (.25, 0), (.13, height), (-.09, height + .10)],
                .52, (x, y_base, .14), OXIDE if x < -0.1 else (SLATE_DARK if x > 0.1 else WORN))
bind(0)

# --- Bones 1 & 2 (MinibossFootLeft, MinibossFootRight): heavy hydraulic legs & wide cleated industrial stomp boots ---
for side, index in [(-1, 1), (1, 2)]:
    foot_col = OXIDE if side < 0 else PETROL
    b.rod(SLOT, g(side * 1.02, -1.40, .06), g(side * 1.15, -2.75, .26), .36, segs=6, color=CHAR)
    b.rod(SLOT, g(side * 1.22, -1.55, -.40), g(side * 1.15, -2.75, -.22), .16, segs=5, color=WORN)
    b.cyl(SLOT, 0.44, 0.44, 0.24, segs=8, loc=g(side * 1.15, -2.62, 0.0), color=SLATE_DARK)
    front_prism(b, SLOT, [(-.72, -.30), (.72, -.30), (.75, .08), (.48, .54), (-.48, .54), (-.72, .16)],
                1.62, (side * 1.15, -3.15, -.18), foot_col)
    # Heavy charcoal stomp sole plate & armored toe cleat bumper
    b.box(SLOT, (1.48, 1.66, 0.18), loc=g(side * 1.15, -3.36, -.18), color=CHAR)
    b.box(SLOT, (1.16, 0.22, 0.30), loc=g(side * 1.15, -3.18, -1.02), color=WORN)
    bind(index)

# --- Bones 3 & 4 (MinibossFistLeft, MinibossFistRight): MASSIVE hulking armored upper arms + colossal crusher gauntlets! ---
for side, index in [(-1, 3), (1, 4)]:
    arm_col = OXIDE if side < 0 else PETROL
    # Bulky armored upper-arm casing (NO skinny broomstick tubes!) + elbow drum knuckle + outer hydraulic piston
    b.box(SLOT, (0.86, 0.96, 1.38), loc=g(side * 2.34, 0.68, -0.18), color=arm_col)
    b.box(SLOT, (0.94, 1.04, 0.22), loc=g(side * 2.34, 1.18, -0.16), color=CHAR)
    b.cyl(SLOT, 0.58, 0.58, 0.42, segs=8, loc=g(side * 2.46, -0.12, -0.40), rot=(0, math.pi / 2, 0), color=CHAR)
    b.rod(SLOT, g(side * 2.62, 1.24, -0.42), g(side * 2.74, -0.18, -0.78), .16, segs=6, color=WORN)
    # Colossal blocky rectangular riveted steel crusher gauntlet (wide in X, deep in Y/Z -> reads monumental all 4 angles!)
    fx, fy, fz = side * 2.52, -1.04, -0.48
    b.box(SLOT, (1.42, 1.62, 1.48), loc=g(fx, fy, fz), color=SLATE_DARK)
    # Stepped bare-steel lower ram anvil face, thick upper wrist collar & armored thumb/knuckle guards
    b.box(SLOT, (1.50, 1.70, 0.28), loc=g(fx, fy - 0.68, fz), color=WORN)
    b.box(SLOT, (1.50, 1.70, 0.22), loc=g(fx, fy + 0.66, fz), color=CHAR)
    # Outer bolted rust-oxide armor flank + front/rear iron knuckle bumper bars + 4 heavy hex-bolts
    b.box(SLOT, (0.16, 1.24, 1.02), loc=g(fx + side * 0.72, fy, fz), color=OXIDE_DARK)
    b.box(SLOT, (1.12, 0.16, 0.24), loc=g(fx, fy - 0.18, fz - 0.84), color=WORN)
    b.box(SLOT, (1.12, 0.16, 0.24), loc=g(fx, fy - 0.18, fz + 0.84), color=WORN)
    for dy in (-0.38, 0.34):
        for dz in (-0.44, 0.44):
            b.paint(b.bolt(g(fx + side * 0.80, fy + dy, fz + dz), g(side, 0, 0),
                           r=0.10, h=0.065, segs=4, slot=SLOT), SLOT, WORN)
    bind(index)

# --- Bone 7 (MinibossHalo): elevated mint vent halo ring with 3 vertical crown prongs ---
b.ring(SLOT, 1.45, 1.66, .14, segs=12, loc=g(0, 4.65, 0), color=MINT)
for angle in (0.0, 2.1, 4.2):
    b.cyl(SLOT, .13, .0, .44, segs=4,
          loc=g(math.cos(angle) * 1.55, 4.92, math.sin(angle) * 1.55), color=MINT)
bind(7)
hull = finish(b)

# --- MinibossArmour (Bones 5 & 6): Giant bolted slate-steel double-door shield shutters! ---
# "000000" vertices map to miniboss.gd's rim-glow mask channel; SLATE vertices render as heavy steel plates.
p = Part("MinibossArmour")
p.subsurf = 0
p.bevel = 0.0
bind_plate = weights(p)
for side, index in [(-1, 5), (1, 6)]:
    outline = [(-.96, -1.72), (.96, -1.72), (1.04, -.95), (.96, 1.56), (.56, 1.92), (-.72, 1.78), (-1.04, .70)]
    front_prism(p, "part_state", outline, .46, (side * 1.02, .55, -2.00), SLATE)
    # Proud chamfered inner armor panel relief on each shutter leaf
    inner_out = [(-.74, -1.36), (.74, -1.36), (.80, -.75), (.74, 1.24), (.42, 1.54), (-.54, 1.44), (-.80, .54)]
    front_prism(p, "part_state", inner_out, .10, (side * 1.02, .52, -2.26), SLATE)
    # Center interlocking diamond/chevron latch half + outer dark steel frame strips + heavy hex bolts ("000000" mask!)
    p.box("part_state", (.14, .12, 2.74), loc=g(side * 1.82, .45, -2.30), color="000000")
    p.box("part_state", (1.62, .12, .14), loc=g(side * 1.02, 1.95, -2.30), color="000000")
    p.box("part_state", (1.62, .12, .14), loc=g(side * 1.02, -1.04, -2.30), color="000000")
    # Center diamond clasp boss where the two doors meet
    p.box("part_state", (0.38, 0.14, 0.56), loc=g(side * 0.22, 0.42, -2.33),
          rot=(0, math.radians(side * 14), 0), color="000000")
    # Oversized shutter corner hex-bolt studs
    for bx, by in ((side * 1.76, -0.68), (side * 1.76, 1.42), (side * 0.38, 1.42), (side * 0.38, -0.68)):
        p.paint(p.bolt(g(bx, by, -2.31), g(0, 0, -1), r=0.13, h=0.075, segs=6, slot="part_state"),
                "part_state", "000000")
    bind_plate(index)
armour = finish(p)

# --- MinibossCore: recessed central petrol/mint power core (cleanly tucked behind closed shutters at rest!) ---
c = Part("MinibossCore")
c.subsurf = 0
c.bevel = 0.0
c.uv("core_state", 0.74, u=10, v=6, loc=g(0, .60, -1.725), scale=(0.90, 0.42, 0.90))
core = c.to_object(origin=g(0, .60, -1.725), parent=root)

# --- Rigid 8-bone pose skeleton ---
rig_data = bpy.data.armatures.new("MinibossPose")
rig = bpy.data.objects.new("MinibossPose", rig_data)
bpy.context.scene.collection.objects.link(rig)
rig.parent = root
bpy.context.view_layer.objects.active = rig
rig.select_set(True)
bpy.ops.object.mode_set(mode="EDIT")
for name, at in bone_rows:
    bone = rig_data.edit_bones.new(name)
    bone.head = g(*at)
    bone.tail = Vector(bone.head) + Vector((0, 0, .3))
bpy.ops.object.mode_set(mode="OBJECT")
for mesh in (hull, armour):
    for name, _ in bone_rows:
        mesh.vertex_groups.new(name=name)
    modifier = mesh.modifiers.new("RigidPose", "ARMATURE")
    modifier.object = rig
    mesh.parent = rig

bpy.context.view_layer.update()
triangles = common.tri_total(root)
draws = sum(len(o.data.materials) for o in (hull, armour, core))
if triangles > 8800 or draws != 3:
    raise SystemExit("PMB budget exceeded: %d T / %d D" % (triangles, draws))
opts = common.args()
out = opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_miniboss.glb")
common.export(root, out)

with open(out, "rb") as stream:
    data = stream.read()
gltf = json.loads(data[20:20 + struct.unpack_from("<I", data, 12)[0]])
vertices = sum(gltf["accessors"][s["attributes"]["POSITION"]]["count"]
               for mesh in gltf["meshes"] for s in mesh["primitives"])
print("PMB_ASSET %d T / %d V / %d D" % (triangles, vertices, draws))
if vertices > 4900:
    raise SystemExit("PMB vertex ceiling exceeded: %d" % vertices)


def preview_pose(state):
    crouch = state == "crouch"
    vented = state == "vented"
    drop = -.9 if crouch else (-.3 if vented else 0)
    for name, _ in bone_rows:
        bone = rig.pose.bones[name]
        bone.matrix = rig_data.bones[name].matrix_local.copy()
        if name in ("MinibossBody", "MinibossFistLeft", "MinibossFistRight", "MinibossPlateLeft", "MinibossPlateRight"):
            bone.matrix = Matrix.Translation((0, 0, drop)) @ bone.matrix
        if "Fist" in name and crouch:
            bone.matrix = Matrix.Translation((0, -.5, .35)) @ bone.matrix
        if "Plate" in name and vented:
            side = -1 if name.endswith("Left") else 1
            pivot = Vector(g(side * 2.05, .5 + drop, -1.95))
            bone.matrix = (Matrix.Translation(pivot) @ Matrix.Rotation(side * 1.15, 4, "Z")
                           @ Matrix.Translation(-pivot) @ bone.matrix)
        if name == "MinibossHalo" and not vented:
            bone.scale = (0, 0, 0)
    core.location = Vector(g(0, .6 + drop, -1.725))
    core.scale = (1.5, 1.5, 1.5) if vented else (.8, .8, .8)
    bsdf = core.data.materials[0].node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = common.rgba("mint" if vented else "petrol")
    bsdf.inputs["Emission Color"].default_value = common.rgba("mint")
    bsdf.inputs["Emission Strength"].default_value = 1.2 if vented else 0
    bpy.context.view_layer.update()


def render_previews(directory):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    cycles_device.use(scene)
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    scene.render.threads_mode = "FIXED"
    scene.render.threads = 8
    scene.render.resolution_x = 900
    scene.render.resolution_y = 900
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = "Standard"
    scene.world = bpy.data.worlds.new("PMB preview world")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs["Color"].default_value = (.35, .42, .5, 1)
    scene.world.node_tree.nodes["Background"].inputs["Strength"].default_value = .5
    bpy.ops.mesh.primitive_plane_add(size=200, location=(0, 0, GROUND))
    bpy.context.object.data.materials.append(common._flat("Preview ground", "sandstone"))
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=1, location=(5, 0, GROUND + 1))
    bpy.context.object.data.materials.append(common._flat("2 m reference ball", "bone"))
    for name, at, energy, size in [("Key", (-6, 8, 11), 1800, 7), ("Fill", (7, 4, 7), 1100, 6), ("Rim", (1, -6, 8), 1800, 5)]:
        light = bpy.data.lights.new(name, "AREA")
        light.energy = energy
        light.shape = "DISK"
        light.size = size
        obj = bpy.data.objects.new(name, light)
        scene.collection.objects.link(obj)
        obj.location = at
        common._look(obj, (0, 0, 0))
    cam = bpy.data.objects.new("Preview camera", bpy.data.cameras.new("Preview camera"))
    scene.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 13
    cam.location = (1.4, 22, 5.5)
    common._look(cam, (1.4, 0, .3))
    scene.camera = cam
    os.makedirs(directory, exist_ok=True)
    for label, yaw, state in [("front", 0, "closed"), ("side", math.pi / 2, "closed"),
                              ("three-quarter", -.65, "closed"), ("crouch", -.65, "crouch"),
                              ("vented", -.65, "vented")]:
        preview_pose(state)
        root.rotation_euler.z = yaw
        scene.render.filepath = os.path.join(directory, label + ".png")
        bpy.ops.render.render(write_still=True)
    print("PMB_PREVIEWS Cycles", bpy.context.scene.cycles.device, "/ 24 samples / five views / reference ball diameter 2 m")


if opts["render"]:
    render_previews(opts["render"])
