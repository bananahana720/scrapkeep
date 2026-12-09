"""Linker: a kill-first emplacement that holds a dish over a partner on a long boom.

Godot metres (X,Y,Z) map to Blender (X,-Z,Y). Three meshes, three surfaces, opaque vertex colour:
  LinkerBody   fleet_paint: riveted tripod pylon, winch drum, armored operator cab with scout
               crew, lattice truss boom and counterweight. Flashes with the enemy.
  LinkerDish   working_tool: 10-sided faceted riveted parabolic reflector dish, hazard warning
               perimeter rim and articulated hinge struts skinned to DishBrace under DishAim.
  LinkerCable  requisition_tag: sagging braided brass tether cable with ribbed ferrules and
               bold hazard-striped mid-span coupling sleeve (the cut mark).
Sockets: LinkerHinge, boom_tip, cable_base, cable_dish, cable_cut, partner_spot, LinkerCab.
Rig and clips (idle, brace, braced, slack, cut): kill_first_motion.linker.
"""
import math
import os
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

common.reset()
common.SLOTS["fleet_paint"] = {"vc": True, "rough": 0.8}
common.SLOTS["working_tool"] = {"vc": True, "rough": 0.48, "metal": 0.55}
common.SLOTS["requisition_tag"] = {"vc": True, "rough": 0.4, "metal": 0.5}
# edge=0.0 keeps neutral UV2.y=0.5 so BakeLook edge_lift preserves deep oxide/steel/brass contrast in Vulkan
polish.enable(detail=1, subsurf=0, bevel=0.0, bevel_angle=65.0, sharp_angle=65.0, edge=0.0, ao_strength=0.45)
root = common.empty("Linker")

FLOOR = -1.1
OXIDE = "9b513a"
OXIDE_DEEP = common.mix("oxide", "charcoal", 0.30)
STEEL = "53686d"
DARK_IRON = common.mix("charcoal", "oxide", 0.18)
WORN = "a8aaa3"
CHAR = "charcoal"
BRASS = "brass"
HAZ = "hazard"
BONE = "bone"
PIVOT = (0.0, 1.25, 0.0)
TIP = (3.6, 2.85, 0.75)
HINGE = (3.6, 2.7, 0.95)
DISH_R = 1.35
TILT = math.radians(28)
DISH_C = (3.6, 1.75, 1.65)
DRUM = (0.42, -0.35, 0.0)
PARTNER = (3.6, FLOOR, 0.0)
HALF_PI = math.pi / 2


def g(x, y, z):
    """Godot (X, Y, Z) -> Blender (X, -Z, Y)."""
    return (x, -z, y)


def G(p):
    return Vector(g(*p))


# ---------------------------------------------------------------------------
# 1. LINKER BODY (riveted tripod pylon, winch drum, operator cab + crew, lattice boom, counterweight)
# Preserves exact kill_first_motion.linker bone-binding spatial zones!
# ---------------------------------------------------------------------------
body = Part("LinkerBody")

with body.region(bevel=0.012, subsurf=0):
    # Heavy bolted tripod pylon base (Root bone zone: y < 0.5, hypot(x, z) < 1.1)
    body.cyl("fleet_paint", 0.74, 0.64, 0.13, segs=12, loc=g(0, FLOOR + 0.065, 0), color=CHAR)
    body.cyl("fleet_paint", 0.48, 0.42, 0.18, segs=12, loc=g(0, FLOOR + 0.19, 0), color=DARK_IRON)
    for k in range(3):
        a = math.radians(90 + 120 * k)
        ca, sa = math.cos(a), math.sin(a)
        foot = (0.82 * ca, FLOOR + 0.10, 0.82 * sa)
        body.rod("fleet_paint", G((0.20 * ca, -0.24, 0.20 * sa)), G(foot), 0.09, segs=8, color=CHAR)
        body.rod("fleet_paint", G((0.24 * ca, -0.68, 0.24 * sa)), G((0.72 * ca, FLOOR + 0.12, 0.72 * sa)),
                 0.05, segs=6, color=DARK_IRON)
        body.box("fleet_paint", (0.32, 0.32, 0.09), loc=g(foot[0], FLOOR + 0.045, foot[2]),
                 rot=(0, 0, -a), color=WORN)

    # Riveted tapered oxide main pylon column + cast-iron flange collars (Root zone up to y=0.5, Cab above)
    body.cyl("fleet_paint", 0.36, 0.30, 1.90, segs=14, loc=g(0, -0.10, 0), color=OXIDE)
    body.ring("fleet_paint", 0.32, 0.41, 0.14, segs=14, loc=g(0, 0.45, 0), color=WORN)
    body.ring("fleet_paint", 0.34, 0.40, 0.10, segs=14, loc=g(0, -0.58, 0), color=CHAR)

    # Side-mounted cable winch drum at DRUM = (0.42, -0.35, 0.0) (Root zone: x < 0.7, y < 0.5)
    body.cyl("fleet_paint", 0.21, 0.21, 0.40, segs=12, loc=g(*DRUM), rot=(HALF_PI, 0, 0), color=STEEL)
    for dz in (-0.22, 0.22):
        body.cyl("fleet_paint", 0.31, 0.31, 0.055, segs=12, loc=g(DRUM[0], DRUM[1], dz),
                 rot=(HALF_PI, 0, 0), color=CHAR)
    body.cyl("fleet_paint", 0.09, 0.09, 0.54, segs=8, loc=g(*DRUM), rot=(HALF_PI, 0, 0), color=BRASS)

    # Armored riveted operator cab (Cab bone zone: |x + 0.1| < 0.55, 0.7 < y < 1.5, |z| < 0.5)
    body.box("fleet_paint", (0.94, 0.78, 0.62), loc=g(-0.10, 1.08, 0.0), color=OXIDE)
    body.box("fleet_paint", (1.02, 0.86, 0.09), loc=g(-0.10, 1.42, 0.0), color=CHAR)
    body.box("fleet_paint", (0.98, 0.82, 0.08), loc=g(-0.10, 0.78, 0.0), color=DARK_IRON)
    # Recessed visor slit & armor brow frame on front of cab (+Z Godot -> -Y Blender)
    body.box("fleet_paint", (0.64, 0.06, 0.22), loc=g(-0.12, 1.12, 0.40), color=CHAR)
    body.box("fleet_paint", (0.72, 0.08, 0.06), loc=g(-0.12, 1.25, 0.41), color=DARK_IRON)
    # Side armor hatch plates on cab
    body.box("fleet_paint", (0.06, 0.48, 0.40), loc=g(-0.56, 1.08, 0.0), color=OXIDE_DEEP)

    # Scout crew head + snout + dark goggles (Crew bone zone: |x + 0.12| < 0.1, z > 0.25, 1.1 < y < 1.3)
    body.uv("fleet_paint", 0.22, u=10, v=6, loc=g(-0.12, 1.20, 0.31), color=OXIDE)
    body.box("fleet_paint", (0.12, 0.10, 0.085), loc=g(-0.12, 1.16, 0.52), color=BONE)
    body.box("fleet_paint", (0.16, 0.05, 0.055), loc=g(-0.12, 1.23, 0.48), color=CHAR)

    # Diagonal lattice crane boom (Boom bone zone: x >= 0.30..3.60)
    lo_root, hi_root = (0.30, 1.05, 0.0), (0.30, 1.45, 0.0)
    lo_tip, hi_tip = (TIP[0], TIP[1] - 0.18, TIP[2]), (TIP[0], TIP[1] + 0.12, TIP[2])
    body.beam("fleet_paint", G(lo_root), G(lo_tip), 0.15, 0.15, color=OXIDE)
    body.beam("fleet_paint", G(hi_root), G(hi_tip), 0.115, 0.115, color=OXIDE)
    # Bolted steel lattice diagonals + vertical truss spacers along boom
    for k in range(6):
        t0, t1 = k / 6.0, (k + 1) / 6.0
        a = Vector(lo_root).lerp(Vector(lo_tip), t0) if k % 2 == 0 else Vector(hi_root).lerp(Vector(hi_tip), t0)
        b_pt = Vector(hi_root).lerp(Vector(hi_tip), t1) if k % 2 == 0 else Vector(lo_root).lerp(Vector(lo_tip), t1)
        body.beam("fleet_paint", G(a), G(b_pt), 0.065, 0.065, color=CHAR)
        if k > 0:
            v_lo = Vector(lo_root).lerp(Vector(lo_tip), t0)
            v_hi = Vector(hi_root).lerp(Vector(hi_tip), t0)
            body.beam("fleet_paint", G(v_lo), G(v_hi), 0.055, 0.055, color=DARK_IRON)
    # Cream/bone warning collar sleeve near boom tip
    stripe = Vector(lo_root).lerp(Vector(lo_tip), 0.82)
    body.beam("fleet_paint", G(stripe - Vector((0.15, 0.12, 0))), G(stripe + Vector((0.15, 0.12, 0))),
              0.21, 0.21, color=BONE)
    # Heavy cast-iron boom tip clevis housing & hinge pin block
    body.box("fleet_paint", (0.36, 0.52, 0.36), loc=g(TIP[0], TIP[1] - 0.03, TIP[2]), color=CHAR)
    body.cyl("fleet_paint", 0.22, 0.22, 0.32, segs=12, loc=g(*PIVOT), rot=(HALF_PI, 0, 0), color=STEEL)
    # Rear counterweight arm + heavy riveted ballast block with hazard stripe
    body.beam("fleet_paint", G((-0.34, 1.24, 0.0)), G((-1.05, 1.15, 0.0)), 0.14, 0.14, color=CHAR)
    body.beam("fleet_paint", G((-0.34, 0.96, 0.0)), G((-1.02, 1.00, 0.0)), 0.09, 0.09, color=DARK_IRON)
    body.box("fleet_paint", (0.64, 0.64, 0.62), loc=g(-1.20, 1.05, 0.0), color=STEEL)
    body.box("fleet_paint", (0.68, 0.68, 0.12), loc=g(-1.20, 1.10, 0.0), color=HAZ)
    body.box("fleet_paint", (0.66, 0.66, 0.06), loc=g(-1.20, 0.78, 0.0), color=CHAR)
    body.box("fleet_paint", (0.66, 0.66, 0.06), loc=g(-1.20, 1.32, 0.0), color=CHAR)

with body.region(bevel=0.0, subsurf=0):
    # Pointed scout ears strictly in Ears bone zone (hi.y > 1.45, c.z > 0.2, |c.x + 0.12| < 0.3)
    for side in (-1, 1):
        body.cyl("fleet_paint", 0.085, 0.0, 0.27, segs=6, loc=g(-0.12 + side * 0.14, 1.52, 0.30), color=CHAR)
    # Rivet studs on tripod foot pads, pylon collar, and counterweight
    for k in range(3):
        a = math.radians(90 + 120 * k)
        foot = (0.82 * math.cos(a), FLOOR + 0.09, 0.82 * math.sin(a))
        body.paint(body.bolt(G(foot), (0, 0, 1), r=0.032, h=0.028, segs=6, slot="fleet_paint"), "fleet_paint", CHAR)
    for k in range(8):
        a = k * math.tau / 8.0
        nx, nz = math.cos(a), math.sin(a)
        body.paint(body.bolt(G((nx * 0.40, 0.45, nz * 0.40)), G((nx, 0, nz)),
                             r=0.02, h=0.018, segs=5, slot="fleet_paint"), "fleet_paint", CHAR)
    # Brass lifting eye on top of rear counterweight block
    body.ring("fleet_paint", 0.06, 0.12, 0.06, segs=10, loc=g(-1.20, 1.44, 0.0), rot=(HALF_PI, 0, 0), color=BRASS)

bmesh.ops.recalc_face_normals(body.bm, faces=body.bm.faces[:])
body_obj = body.to_object(parent=root)

# ---------------------------------------------------------------------------
# 2. LINKER DISH (10-sided faceted riveted parabolic reflector + radial ribs + hazard perimeter)
# Slot: working_tool ONLY! Skinned whole to DishBrace under DishAim at HINGE.
# ---------------------------------------------------------------------------
dish = Part("LinkerDish")
dish.subsurf = 0
dish.bevel = 0.0
N = Vector((0.0, -math.sin(TILT), math.cos(TILT)))
U = Vector((1.0, 0.0, 0.0))
V = N.cross(U)
C = Vector(DISH_C)


def on_dish(u, v, w):
    return G(C + U * u + V * v + N * w)


SECT = 10
RINGS = [0.0, 0.45, 0.94, DISH_R]
DEPTH = 0.34
SKIN = 0.12


def bowl(r):
    return -DEPTH * (1.0 - (r / DISH_R) ** 2)


front, back = [], []
for r in RINGS:
    fr, bk = [], []
    for k in range(SECT if r > 0 else 1):
        a = math.tau * k / SECT
        u, v = r * math.cos(a), r * math.sin(a)
        fr.append(dish.bm.verts.new(on_dish(u, v, bowl(r))))
        bk.append(dish.bm.verts.new(on_dish(u, v, bowl(r) - SKIN - 0.06 * (1 - r / DISH_R))))
    front.append(fr)
    back.append(bk)
for rows, flip, color in ((front, False, WORN), (back, True, CHAR)):
    for j in range(len(rows) - 1):
        for k in range(SECT):
            n = (k + 1) % SECT
            if j == 0:
                quad = (rows[0][0], rows[1][k], rows[1][n])
            else:
                quad = (rows[j][k], rows[j + 1][k], rows[j + 1][n], rows[j][n])
            f = dish.bm.faces.new(tuple(reversed(quad)) if flip else quad)
            c = BONE if (rows is front and j == 1) else (STEEL if (rows is front and j == 0) else color)
            dish.paint([f], "working_tool", c)
for k in range(SECT):
    n = (k + 1) % SECT
    f = dish.bm.faces.new((front[-1][k], back[-1][k], back[-1][n], front[-1][n]))
    dish.paint([f], "working_tool", HAZ if k % 2 == 0 else CHAR)

# Radial structural reinforcing seam ribs on front & rear of the 10-sided dish (matches NB3 turnaround!)
n_rot = Vector((0, 0, 1)).rotation_difference(Vector(g(*N))).to_euler()
for k in range(SECT):
    a = math.tau * k / SECT
    ca, sa = math.cos(a), math.sin(a)
    p_in = on_dish(0.32 * ca, 0.32 * sa, bowl(0.32) + 0.015)
    p_out = on_dish(DISH_R * 0.96 * ca, DISH_R * 0.96 * sa, bowl(DISH_R * 0.96) + 0.015)
    dish.beam("working_tool", p_in, p_out, 0.04, 0.04, color=CHAR)
    # Rear radial structural ribs
    b_in = on_dish(0.26 * ca, 0.26 * sa, bowl(0.26) - SKIN - 0.06)
    b_out = on_dish(DISH_R * 0.92 * ca, DISH_R * 0.92 * sa, bowl(DISH_R * 0.92) - SKIN - 0.03)
    dish.beam("working_tool", b_in, b_out, 0.055, 0.055, color=DARK_IRON)

# Front focal emitter feed-horn cap & rear steel mounting hub + twin hinge struts (strictly behind bowl(r) - SKIN!)
dish.cyl("working_tool", 0.24, 0.14, 0.14, segs=10, loc=on_dish(0, 0, bowl(0) + 0.05), color=STEEL, rot=n_rot)
dish.cyl("working_tool", 0.10, 0.07, 0.16, segs=8, loc=on_dish(0, 0, bowl(0) + 0.16), color=BRASS, rot=n_rot)
hub = C + N * (bowl(0.0) - SKIN - 0.14)
dish.cyl("working_tool", 0.26, 0.19, 0.18, segs=10, loc=G(hub), color=STEEL, rot=n_rot)
dish.beam("working_tool", G(hub), G(HINGE), 0.12, 0.12, color=CHAR)
top_back = C + V * 0.92 + N * (bowl(0.92) - SKIN - 0.07)
dish.beam("working_tool", G(top_back), G(HINGE), 0.08, 0.08, color=CHAR)
for sx in (-0.42, 0.42):
    r_st = math.hypot(sx, 0.55)
    strut_back = C + U * sx + V * 0.55 + N * (bowl(r_st) - SKIN - 0.08)
    dish.beam("working_tool", G(strut_back), G(HINGE), 0.058, 0.058, color=DARK_IRON)
dish.cyl("working_tool", 0.13, 0.13, 0.40, segs=10, loc=g(*HINGE), rot=(0, HALF_PI, 0), color=STEEL)
dish.cyl("working_tool", 0.065, 0.065, 0.46, segs=8, loc=g(*HINGE), rot=(0, HALF_PI, 0), color=BRASS)
bmesh.ops.recalc_face_normals(dish.bm, faces=dish.bm.faces[:])
dish_obj = dish.to_object(origin=g(*HINGE), parent=root)

# ---------------------------------------------------------------------------
# 3. LINKER CABLE (sagging braided brass tether + ribbed ferrules + bold hazard cut coupling)
# Slot: requisition_tag ONLY!
# ---------------------------------------------------------------------------
cable = Part("LinkerCable")
cable.subsurf = 0
cable.bevel = 0.0
start = Vector((DRUM[0] + 0.05, DRUM[1] + 0.22, DRUM[2] + 0.1))
end = C - V * 0.95 + N * (bowl(0.95) - SKIN - 0.06)
SAG = 0.75
SEGS_C = 12
pts = []
for i in range(SEGS_C + 1):
    t = i / SEGS_C
    p = start.lerp(end, t)
    p.y -= SAG * 4 * t * (1 - t)
    pts.append(p)
for i, (a, b_pt) in enumerate(zip(pts, pts[1:])):
    # Slightly overlap consecutive rods so each segment is a clean closed cylinder with zero shared vertices
    seg_dir = (b_pt - a).normalized()
    cable.rod("requisition_tag", G(a - seg_dir * 0.015), G(b_pt + seg_dir * 0.015), 0.068, segs=8, color=BRASS)
    if i in (2, 4, 8, 10):
        c_mid = a.lerp(b_pt, 0.5)
        cable.rod("requisition_tag", G(c_mid - seg_dir * 0.045), G(c_mid + seg_dir * 0.045),
                  0.095, segs=8, color=DARK_IRON)
# Prominent oversized bolted hazard-orange coupling cut sleeve at mid-span (cable_cut weak point!)
mid = pts[SEGS_C // 2]
tan = (pts[SEGS_C // 2 + 1] - pts[SEGS_C // 2 - 1]).normalized()
cable.rod("requisition_tag", G(mid - tan * 0.24), G(mid + tan * 0.24), 0.145, segs=10, color=HAZ)
for sgn in (-1, 1):
    end_c = mid + tan * (sgn * 0.22)
    cable.rod("requisition_tag", G(end_c - tan * 0.04), G(end_c + tan * 0.04), 0.165, segs=10, color=CHAR)
bmesh.ops.recalc_face_normals(cable.bm, faces=cable.bm.faces[:])
cable_obj = cable.to_object(parent=root)

for name, pos in [("LinkerHinge", HINGE), ("boom_tip", TIP), ("cable_base", tuple(start)),
                  ("cable_cut", tuple(mid)), ("partner_spot", PARTNER), ("LinkerCab", (-0.12, 1.2, 0.3))]:
    common.empty(name, g(*pos), parent=root)
common.empty("cable_dish", g(*end), parent=dish_obj)

bpy.context.view_layer.update()
post = [body_obj.matrix_world @ v.co for v in body_obj.data.vertices]
core = max(math.hypot(p.x, p.y) for p in post if p.z < 0.6)
low = min((o.matrix_world @ v.co).z for o in (body_obj, dish_obj, cable_obj) for v in o.data.vertices)
print("LINKER core %.3f floor %.3f tris %d" % (core, low, common.tri_total(root)))
assert low >= FLOOR - 1e-4 and core <= 1.1
assert common.tri_total(root) <= 7400

opts = common.args()
path = opts["out"] or os.path.join(common.MODELS, "world_one", "enemy_linker.glb")
import kill_first_motion
import kill_first_rig
rig = kill_first_motion.linker(root, body_obj, dish_obj, cable_obj, start, end, SAG, HINGE, DISH_C, FLOOR, PIVOT)
stats = rig.export(path, draws=3)
print(f"LINKER EXPORTED: {stats['verts']} V / {stats['tris']} T / {stats['draws']} D, "
      f"{stats['joints']} joints, clips {stats['clips']}")
if kill_first_rig.sheet_dir():
    kill_first_rig.contact_sheet("linker", rig, FLOOR, kill_first_rig.sheet_dir(), focus=(1.6, 0, 0.9), scale=8.5,
                                 shots=kill_first_motion.LINKER_SHOTS, yaw=145, lit_clips=("brace", "braced"))

if opts["render"]:
    import kill_first_preview

    def partner():
        bpy.ops.import_scene.gltf(filepath=os.path.join(common.MODELS, "world_one", "enemy_chaser.glb"))
        for o in bpy.context.selected_objects:
            if o.parent is None:
                o.parent = root
                o.location = Vector(g(PARTNER[0], FLOOR + 1.5, PARTNER[2]))
                o.rotation_euler.z = math.pi

    kill_first_preview.render("linker", root, opts["render"], FLOOR, focus=(0, 0, 1.0), scale=10.5,
                              ball_x=-3.0, extras=partner, game_target=(1.6, 0, 0.6), face_yaw=0)
