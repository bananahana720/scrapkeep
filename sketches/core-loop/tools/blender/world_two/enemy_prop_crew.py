"""Prop crew: the Dig's shoring crew (WORLD-ROSTERS.md, the Dig roster).

A Fleet miner holds a threaded steel screw-jack prop under an architectural timber head-tree
table loaded with sharp-planed boulders lashed by hemp ropes, sheltering its pack.
Ram the prop (the one steel upright with bold dual hazard bands) and the roof comes down.

Godot metres (X,Y,Z) map to Blender (X,-Z,Y). Origin at crew collider centre, floor Y = -1.1;
faces Godot +Z. Canopy spans 5.2 m (X) by 4.0 m (Z), underside Y = 2.2.
Three meshes, three surfaces, opaque vertex colour, no baked glow:
  PropCrewBody  fleet_paint: miner crew in helmet/lamp, two timber rear legs + cross-beam +
                knee braces + bolted iron floor shoes + tally plaque.
  PropShore     working_tool: front-right threaded steel screw-jack prop with dual hazard bands,
                crank collar/handles, ribbed acme screw shaft, 4-bolt footpad & top saddle.
  PropCanopy    part_state: timber headers, 9 separated beveled wood planks, riveted charcoal
                front steel channel with hazard stripes, 6 chiseled boulders & taut hemp ropes.
Sockets: prop_hit, canopy_centre, crew_head.
Run: blender -b --factory-startup -P <this file> -- [--out file.glb] [--render dir]
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
sys.path.insert(0, HERE)
import common
import polish
from common import Part
import fleet_crew

common.reset()
polish.enable(detail=2, bevel=0.022, fit=True, edge=0.0, ao_strength=0.48)
common.SLOTS["fleet_paint"] = {"vc": True, "rough": 0.78}
common.SLOTS["working_tool"] = {"vc": True, "rough": 0.45, "metal": 0.50}
common.SLOTS["part_state"] = {"vc": True, "rough": 0.88}
root = common.empty("PropCrew")

FLOOR = -1.1
TIMBER = "7a5533"
TIMBER_DK = "583c24"
TIMBER_HI = "966b43"
ROPE = "b8935c"
STEEL = "53686d"
WORN = "a8aaa3"
CHAR = "charcoal"
OXIDE = "9b513a"
UNDER = 2.2
CX, CZ = 0.0, -1.3
HALF_X, HALF_Z = 2.6, 2.0
PROP = (0.75, FLOOR, CZ + HALF_Z - 0.35)
LEGS = [(-HALF_X + 0.35, CZ - HALF_Z + 0.35), (HALF_X - 0.35, CZ - HALF_Z + 0.35)]


def g(x, y, z):
    return (x, -z, y)


def G(*p):
    return Vector(g(*p))


body = Part("PropCrewBody")

# Two chamfered heavy rear timber legs + iron collar brackets + 4-bolt floor shoes + cross-beam + braces.
for x, z in LEGS:
    body.beam("fleet_paint", G(x, FLOOR + 0.10, z), G(x, UNDER, z), 0.32, 0.32, color=TIMBER)
    body.box("fleet_paint", (0.66, 0.66, 0.11), loc=g(x, FLOOR + 0.055, z), color=CHAR)
    with body.region(bevel=0, subsurf=0, detail=1):
        # 4 corner bolts on iron floor shoe + steel shoe collar + top iron head-bracket
        body.box("fleet_paint", (0.42, 0.42, 0.14), loc=g(x, FLOOR + 0.16, z), color=STEEL)
        body.box("fleet_paint", (0.42, 0.42, 0.14), loc=g(x, UNDER - 0.09, z), color=CHAR)
        for bx in (-0.23, 0.23):
            for bz in (-0.23, 0.23):
                body.cyl("fleet_paint", 0.032, 0.032, 0.04, segs=5,
                         loc=g(x + bx, FLOOR + 0.125, z + bz), color=WORN)
        # Diagonal timber knee brace from leg toward center cross-beam
        inward = 0.72 if x < 0 else -0.72
        body.beam("fleet_paint", G(x, 1.42, z), G(x + inward, UNDER - 0.04, z), 0.14, 0.14, color=TIMBER_DK)

body.beam("fleet_paint", G(LEGS[0][0], 1.40, LEGS[0][1]), G(LEGS[1][0], 1.40, LEGS[1][1]), 0.22, 0.22, color=TIMBER_DK)

# Cream timber tally plaque on left rear leg with iron straps and dark tally bars.
with body.region(bevel=0, subsurf=0, detail=1):
    px0, pz0 = LEGS[0][0] + 0.28, LEGS[0][1] + 0.20
    body.box("fleet_paint", (0.54, 0.06, 0.64), loc=g(px0, 0.52, pz0), color="bone")
    body.box("fleet_paint", (0.58, 0.04, 0.08), loc=g(px0, 0.80, pz0), color=CHAR)
    body.box("fleet_paint", (0.58, 0.04, 0.08), loc=g(px0, 0.24, pz0), color=CHAR)
    for i in range(4):
        body.box("fleet_paint", (0.045, 0.03, 0.34), loc=g(px0 - 0.16 + i * 0.105, 0.52, pz0 + 0.04), color=CHAR)

# Detailed russet miner fox gripping the front-right screw-jack crank.
CREW = Vector((0.0, 0.55, CZ + HALF_Z - 0.1))
with body.region(bevel=0, subsurf=2, detail=1):
    body.cyl("fleet_paint", 0.42, 0.34, 1.18, segs=8, loc=g(CREW.x, FLOOR + 0.62, CREW.z), color=OXIDE)
with body.region(bevel=0.012, detail=1):
    body.box("fleet_paint", (0.80, 0.52, 0.20), loc=g(CREW.x, FLOOR + 0.94, CREW.z), color="petrol")
    body.box("fleet_paint", (0.86, 0.56, 0.10), loc=g(CREW.x, FLOOR + 0.50, CREW.z), color="hazard")
with body.region(bevel=0, subsurf=0, detail=1):
    body.box("fleet_paint", (0.18, 0.10, 0.14), loc=g(CREW.x, FLOOR + 0.50, CREW.z + 0.28), color=WORN)
    for side in (-1, 1):
        body.box("fleet_paint", (0.28, 0.38, 0.20), loc=g(CREW.x + side * 0.21, FLOOR + 0.10, CREW.z + 0.06), color=CHAR)
        body.box("fleet_paint", (0.22, 0.14, 0.07), loc=g(CREW.x + side * 0.21, FLOOR + 0.035, CREW.z + 0.22), color=STEEL)
fleet_crew.head(body, CREW, r=0.34, facing=(0.0, 1.0), hat="helmet")
with body.region(bevel=0, subsurf=1, detail=1):
    body.rod("fleet_paint", G(CREW.x + 0.36, 0.02, CREW.z), G(PROP[0] - 0.14, 0.58, PROP[2]), 0.085, segs=6, color=OXIDE)
    body.uv("fleet_paint", 0.105, u=6, v=4, loc=g(PROP[0] - 0.14, 0.58, PROP[2]), color=CHAR)
    body.rod("fleet_paint", G(CREW.x - 0.36, 0.02, CREW.z), G(CREW.x - 0.58, -0.35, CREW.z + 0.28), 0.085, segs=6, color=OXIDE)
    body.uv("fleet_paint", 0.105, u=6, v=4, loc=g(CREW.x - 0.58, -0.35, CREW.z + 0.28), color=CHAR)
bmesh.ops.recalc_face_normals(body.bm, faces=body.bm.faces[:])
body_obj = body.to_object(parent=root)

# Hero mechanical front-right steel screw-jack prop (PropShore: ram target!).
shore = Part("PropShore")
px, _, pz = PROP
with shore.region(bevel=0.012, detail=1):
    shore.box("working_tool", (0.62, 0.62, 0.11), loc=g(px, FLOOR + 0.055, pz), color=CHAR)
    shore.box("working_tool", (0.64, 0.64, 0.13), loc=g(px, UNDER - 0.065, pz), color=CHAR)
with shore.region(bevel=0, subsurf=0, detail=1):
    # 4 footpad bolts + base collar
    shore.cyl("working_tool", 0.21, 0.17, 0.14, segs=8, loc=g(px, FLOOR + 0.16, pz), color=STEEL)
    for bx in (-0.22, 0.22):
        for bz in (-0.22, 0.22):
            shore.cyl("working_tool", 0.032, 0.032, 0.04, segs=5,
                      loc=g(px + bx, FLOOR + 0.125, pz + bz), color=WORN)
    # Lower steel barrel with bold dual hazard bands
    shore.cyl("working_tool", 0.145, 0.145, 1.56, segs=8, loc=g(px, FLOOR + 0.90, pz), color=STEEL)
    for k in range(2):
        shore.cyl("working_tool", 0.19, 0.19, 0.21, segs=8, loc=g(px, 0.02 + k * 0.36, pz), color="hazard")
        shore.ring("working_tool", 0.16, 0.20, 0.04, segs=8, loc=g(px, 0.02 + k * 0.36 + 0.12, pz), color=CHAR)
    # Hex crank collar nut + twin crank turn-handles with grip balls
    shore.cyl("working_tool", 0.23, 0.23, 0.24, segs=6, loc=g(px, FLOOR + 1.75, pz), color=CHAR)
    shore.rod("working_tool", G(px - 0.48, FLOOR + 1.75, pz), G(px + 0.48, FLOOR + 1.75, pz), 0.042, segs=6, color=WORN)
    for sx in (-0.48, 0.48):
        shore.cyl("working_tool", 0.068, 0.068, 0.09, segs=6,
                  loc=g(px + sx, FLOOR + 1.75, pz), rot=(0, math.pi / 2, 0), color="hazard")
    # Ribbed/threaded vertical acme screw shaft (central rod + 7 crisp thread rings!)
    shore.cyl("working_tool", 0.10, 0.10, 1.46, segs=8, loc=g(px, FLOOR + 2.52, pz), color=WORN)
    for t in range(7):
        ty = FLOOR + 1.98 + t * 0.175
        shore.ring("working_tool", 0.095, 0.132, 0.048, segs=6, loc=g(px, ty, pz), color=STEEL)
    # Top saddle collar gussets
    shore.cyl("working_tool", 0.19, 0.23, 0.12, segs=8, loc=g(px, UNDER - 0.16, pz), color=STEEL)

bmesh.ops.recalc_face_normals(shore.bm, faces=shore.bm.faces[:])
shore_obj = shore.to_object(origin=g(px, FLOOR, pz), parent=root)

# Architectural timber head-tree table + separated beveled planks + front hazard steel channel + boulders + ropes!
canopy = Part("PropCanopy")
# Heavy front & rear timber headers + steel end-cap straps
for z in (CZ - HALF_Z + 0.35, CZ + HALF_Z - 0.35):
    canopy.beam("part_state", G(-HALF_X, UNDER + 0.15, z), G(HALF_X, UNDER + 0.15, z), 0.34, 0.30, color=TIMBER_DK)
    with canopy.region(bevel=0, subsurf=0, detail=1):
        for sx in (-HALF_X + 0.14, HALF_X - 0.14):
            canopy.box("part_state", (0.18, 0.38, 0.34), loc=g(sx, UNDER + 0.15, z), color=CHAR)

# 8 truly separated beveled wood planks with crisp dark shadow gaps between them!
PLANKS = 8
plank_step = (2 * HALF_X) / PLANKS
with canopy.region(bevel=0.010, detail=1):
    for i in range(PLANKS):
        x = -HALF_X + (i + 0.5) * plank_step
        col = TIMBER if i % 3 == 0 else (TIMBER_HI if i % 3 == 1 else TIMBER_DK)
        canopy.box("part_state", (plank_step - 0.075, 2 * HALF_Z, 0.13), loc=g(x, UNDER + 0.365, CZ), color=col)

# Front riveted charcoal steel channel beam carrying bold alternating hazard/charcoal warning blocks!
with canopy.region(bevel=0, subsurf=0, detail=1):
    canopy.box("part_state", (2 * HALF_X + 0.04, 0.08, 0.30), loc=g(0, UNDER + 0.16, CZ + HALF_Z - 0.17), color=CHAR)
    for i in range(8):
        bw = (2 * HALF_X - 0.16) / 8.0
        bx = -HALF_X + 0.08 + (i + 0.5) * bw
        canopy.box("part_state", (bw - 0.03, 0.04, 0.21), loc=g(bx, UNDER + 0.16, CZ + HALF_Z - 0.12),
                   color="hazard" if i % 2 == 0 else CHAR)
    for i in range(9):
        rx = -HALF_X + 0.18 + i * ((2 * HALF_X - 0.36) / 8.0)
        canopy.cyl("part_state", 0.028, 0.028, 0.04, segs=5,
                   loc=g(rx, UNDER + 0.27, CZ + HALF_Z - 0.115), rot=(math.pi / 2, 0, 0), color=WORN)

# 6 chiseled sharp-planed faceted boulders (strictly keeping top <= 4.35 <= 4.4!).
rng = random.Random(7)
ROCKS = [
    (-1.45, -0.55, 0.78, (1.20, 0.95, 0.76), "7b6a58"),
    (0.15, -0.25, 0.96, (1.15, 1.05, 0.80), "8f7a62"),
    (1.52, -0.82, 0.74, (1.12, 0.92, 0.78), "6b5c4c"),
    (-0.62, 0.72, 0.82, (1.18, 0.96, 0.74), "706860"),
    (1.02, 0.76, 0.70, (1.10, 0.92, 0.76), "8f7a62"),
    (-1.90, 0.96, 0.54, (1.15, 0.95, 0.75), "6b5c4c"),
]
with canopy.region(bevel=0, subsurf=0, detail=1):
    for rx, rz, s, sc, col in ROCKS:
        y = UNDER + 0.42 + s * sc[2] * 0.62
        rock_faces = canopy.ico("part_state", s, loc=g(rx, y, CZ + rz), scale=sc,
                                rot=(rng.uniform(0.2, 1.1), rng.uniform(0.2, 1.1), rng.uniform(0, 3.1)), color=col)
        for rf in rock_faces:
            rf.smooth = False

# Taut hemp lashing ropes draped snugly over the actual boulder crests (zero midair V-peaks!) down to iron tie-down cleats on headers!
with canopy.region(bevel=0, subsurf=0, detail=1):
    rope_paths = [
        # Left strap: rear cleat -> Rock 0 (-1.45, -0.55) -> Rock 3 (-0.62, 0.72) -> front cleat
        [
            Vector((-1.45, UNDER + 0.40, CZ - HALF_Z + 0.22)),
            Vector((-1.42, UNDER + 1.24, CZ - 0.55)),
            Vector((-0.98, UNDER + 1.08, CZ + 0.12)),
            Vector((-0.66, UNDER + 1.24, CZ + 0.70)),
            Vector((-0.78, UNDER + 0.40, CZ + HALF_Z - 0.22)),
        ],
        # Center strap: rear cleat -> Rock 1 (0.15, -0.25) -> Rock 1 front face -> front cleat
        [
            Vector((0.15, UNDER + 0.40, CZ - HALF_Z + 0.22)),
            Vector((0.15, UNDER + 1.50, CZ - 0.25)),
            Vector((0.16, UNDER + 1.18, CZ + 0.42)),
            Vector((0.15, UNDER + 0.40, CZ + HALF_Z - 0.22)),
        ],
        # Right strap: rear cleat -> Rock 2 (1.52, -0.82) -> Rock 4 (1.02, 0.76) -> front cleat
        [
            Vector((1.50, UNDER + 0.40, CZ - HALF_Z + 0.22)),
            Vector((1.48, UNDER + 1.20, CZ - 0.78)),
            Vector((1.22, UNDER + 1.00, CZ - 0.02)),
            Vector((1.02, UNDER + 1.14, CZ + 0.72)),
            Vector((1.08, UNDER + 0.40, CZ + HALF_Z - 0.22)),
        ],
    ]
    for path_pts in rope_paths:
        for p0, p1 in zip(path_pts, path_pts[1:]):
            canopy.rod("part_state", G(*p0), G(*p1), 0.050, segs=5, color=ROPE)
        # Iron anchor cleats at rear and front header tie-downs
        canopy.box("part_state", (0.16, 0.12, 0.10), loc=g(*path_pts[0]), color=CHAR)
        canopy.box("part_state", (0.16, 0.12, 0.10), loc=g(*path_pts[-1]), color=CHAR)
    # Lateral cross-tie rope hugging the three main rear-ridge boulder crowns (Rock 0 -> Rock 1 -> Rock 2)
    canopy.rod("part_state", G(-1.40, UNDER + 1.22, CZ - 0.54), G(0.15, UNDER + 1.48, CZ - 0.25), 0.046, segs=5, color=ROPE)
    canopy.rod("part_state", G(0.15, UNDER + 1.48, CZ - 0.25), G(1.46, UNDER + 1.18, CZ - 0.76), 0.046, segs=5, color=ROPE)

bmesh.ops.recalc_face_normals(canopy.bm, faces=canopy.bm.faces[:])
canopy_obj = canopy.to_object(origin=g(0, UNDER, CZ - HALF_Z + 0.35), parent=root)

for obj in (body_obj, shore_obj, canopy_obj):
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

for name, pos in [("prop_hit", (px, 0.23, pz)), ("canopy_centre", (CX, FLOOR, CZ)), ("crew_head", tuple(CREW))]:
    common.empty(name, g(*pos), parent=root)

bpy.context.view_layer.update()
objs = (body_obj, shore_obj, canopy_obj)
points = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
low = min(p.z for p in points)
high = max(p.z for p in points)
print("PROP CREW floor %.3f top %.3f tris %d" % (low, high, common.tri_total(root)),
      [(o.name, common.tris(o)) for o in objs])
assert low >= FLOOR - 1e-4 and high <= 4.4, (low, high)
assert common.tri_total(root) <= 6000, common.tri_total(root)

opts = common.args()
path = opts["out"] or os.path.join(common.MODELS, "world_two", "enemy_prop_crew.glb")
common.export(root, path)
import world_preview
world_preview.budget(path, 3, tris=6000, verts=9000)

if opts["render"]:
    rest_canopy = (canopy_obj.location.copy(), canopy_obj.rotation_euler.copy())

    def collapse():
        shore_obj.rotation_euler.x = math.radians(-70)
        canopy_obj.rotation_euler.x = math.radians(-14)
        canopy_obj.location.z -= 2.2

    def rest():
        shore_obj.rotation_euler.x = 0.0
        canopy_obj.location, canopy_obj.rotation_euler = rest_canopy[0].copy(), rest_canopy[1].copy()

    def pack():
        for x in (-1.3, 1.2):
            world_preview.ball(FLOOR, x, -CZ - 0.2, name="PackStandIn")

    world_preview.render(
        "prop_crew", root, opts["render"], FLOOR, "dig", focus=(0, 0, 1.2), scale=8.5, ball_x=-4.6,
        game_extras=pack, game_target=(0, -CZ * 0.5, 1.0), game_back=15.0, face_yaw=0, game_yaw=-25,
        poses=[("game_collapse", collapse)], rest=rest)
