"""Board-marked concrete sluice valve house & riveted steel pressure pipe (Part D, F18).

Preserves the exact WorkMachines contract:
  - Root `WorksSluiceModel`, moving nodes `Gate` and `Wheel` (origin at WHEEL_AT)
  - Side walls (x = +-4.5, y = 0..3.4, z = -9..9) and piers (x = +-4.6, y = 0..10, z = -1.5..1.5)
    matching work_machines.gd `solid` collision boxes and open water channel width/height exactly.
  - Uses repo material slot names `concrete` and `steel` (no embedded custom photos/textures).
  - Features: 2.4 m riveted steel pressure-pipe rings with double rivet rows & lengthwise lap seam,
    bolted expansion-joint collar every 5 rings, rust seam stains & white lime drip streaks,
    board-marked poured concrete walls & valve house, steel door, stair with rail, one caged lamp,
    outside geared handwheel on cast-iron pedestal. No floating spool.

Run:
  nice -n 10 blender --background --threads 2 --python-exit-code 1 --python \
    sketches/core-loop/tools/blender/world_one/works_sluice.py -- [--out PATH]
"""
import math
import os
import sys
import bmesh
import bpy

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common
from common import Part

common.reset()
common.SLOTS["concrete"] = {"vc": True, "rough": 0.88, "metal": 0.0}
common.SLOTS["steel"] = {"vc": True, "rough": 0.52, "metal": 0.82}

CONC_SLOT = "concrete"
IRON_SLOT = "steel"

# Muted real-world dam-era concrete, lime drips, rust streaks, and dark riveted iron.
CONCRETE = common.mix("sandstone", "bone", 0.28)
CONCRETE_BOARD = common.mix("sandstone", "charcoal", 0.14)
CONCRETE_DARK = common.mix("sandstone", "charcoal", 0.36)
LIME = common.mix("bone", "sandstone", 0.10)
STAIN = common.mix("charcoal", "oxide", 0.28)
IRON = common.mix("charcoal", "petrol", 0.18)
IRON_HI = common.mix("charcoal", "bone", 0.32)
RUST = common.mix("oxide", "charcoal", 0.30)
RUST_HI = common.mix("oxide", "sandstone", 0.12)
WET = common.mix("charcoal", "petrol", 0.45)
YELLOW = common.mix("amber", "sandstone", 0.18)
LAMP_GLASS = common.mix("bone", "amber", 0.35)

HALF_W = 4.0
WALL = 1.0
WALL_H = 3.4
LEN = 18.0
PIER_H = 10.0
LEAF_H = 3.6
DECK_Y = PIER_H
WHEEL_AT = (HALF_W + 1.6, DECK_Y + 2.2, 1.6)


def g(x, y, z):
    return (x, -z, y)


def box(p, slot, size, at, color, rot=(0, 0, 0)):
    return p.box(slot, (size[0], size[2], size[1]), loc=g(*at), rot=rot, color=color)


def beam(p, slot, a, b, w, color, h=None):
    return p.beam(slot, g(*a), g(*b), w, h or w, color=color)


def finish(p, origin=(0, 0, 0), parent=None):
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    return p.to_object(origin=g(*origin), parent=parent)


root = common.empty("WorksSluiceModel")

# ---------------------------------------------------------------------------
# Static concrete base, board-marked piers, pressure pipe, valve house, stair
# ---------------------------------------------------------------------------
p = Part("Base")

# Deep concrete apron slab so sloped ground never leaves air beneath the walls.
box(p, CONC_SLOT, (2 * HALF_W + 2 * WALL + 0.6, 2.2, LEN + 0.4), (0, -1.1, 0), CONCRETE_DARK)

for side in (-1, 1):
    x = side * (HALF_W + WALL / 2)
    # Channel wing wall with horizontal formwork plank grooves & white lime drip lip.
    box(p, CONC_SLOT, (WALL, WALL_H, LEN), (x, WALL_H / 2, 0), CONCRETE)
    for by in (0.85, 1.7, 2.55):
        box(p, CONC_SLOT, (WALL + 0.06, 0.08, LEN - 0.1), (x, by, 0), CONCRETE_BOARD)
    # Coping ledge with dark stain below and lime streak lip on inner water side.
    box(p, CONC_SLOT, (WALL + 0.28, 0.28, LEN + 0.1), (x, WALL_H + 0.14, 0), CONCRETE_DARK)
    box(p, CONC_SLOT, (0.08, 0.65, LEN - 2.0), (side * (HALF_W + 0.03), WALL_H - 0.42, 0), LIME)

    # Tall central gate pier with horizontal board-formwork bands & lower damp band.
    px = side * (HALF_W + 0.6)
    box(p, CONC_SLOT, (WALL + 1.2, PIER_H, 3.0), (px, PIER_H / 2, 0), CONCRETE)
    box(p, CONC_SLOT, (WALL + 1.28, 1.6, 3.08), (px, 0.8, 0), STAIN)
    for py in (2.8, 4.4, 6.0, 7.6, 9.0):
        box(p, CONC_SLOT, (WALL + 1.28, 0.10, 3.06), (px, py, 0), CONCRETE_BOARD)
    # Pier cap slab & lime drip face.
    box(p, CONC_SLOT, (WALL + 1.5, 0.42, 3.5), (px, PIER_H + 0.21, 0), CONCRETE_DARK)
    box(p, CONC_SLOT, (0.10, 2.1, 2.6), (side * (HALF_W - 0.02), PIER_H - 1.2, 0), LIME)
    # Gate guide channel irons recessed against inner pier face.
    box(p, IRON_SLOT, (0.32, PIER_H - 0.4, 0.65), (side * (HALF_W + 0.05), PIER_H / 2 + 0.2, 0), IRON)
    # Downstream buttress pier nose.
    p.prism(CONC_SLOT, [(0, -1.5), (1.6, 0), (0, 1.5)], PIER_H - 1.8,
            matrix=common.mtx(g(px, (PIER_H - 1.8) / 2, 1.5), (0, 0, -math.pi / 2)), color=CONCRETE_BOARD)

# Wet floor strip inside channel + bottom gate sill seal.
box(p, CONC_SLOT, (2 * HALF_W - 0.2, 0.06, LEN / 2 - 0.8), (0, 0.03, -LEN / 4 - 0.4), WET)
box(p, IRON_SLOT, (2 * HALF_W, 0.52, 0.22), (0, 0.26, -0.7), RUST)

# Overhead riveted steel pressure pipe spanning between the two concrete piers (12 m = 5 rings of 2.4 m!).
# Clear above the 3.4 m water exit channel; centered at y = 6.2 m, radius 1.45 m.
PIPE_Y = 6.2
PIPE_R = 1.45
RING_LEN = 2.4
PIPE_X0 = -6.0
for ri in range(5):
    cx = PIPE_X0 + (ri + 0.5) * RING_LEN
    r_col = IRON if ri % 2 == 0 else common.mix("charcoal", "oxide", 0.20)
    p.cyl(IRON_SLOT, PIPE_R, PIPE_R, RING_LEN + 0.04, segs=16, loc=g(cx, PIPE_Y, 0.0), rot=(0, math.pi / 2, 0), color=r_col)
    # Lengthwise lap seam bar along front/side of each ring + rust drip stain below seam.
    box(p, IRON_SLOT, (RING_LEN, 0.09, 0.14), (cx, PIPE_Y - 0.12, -(PIPE_R + 0.03)), RUST)
    box(p, CONC_SLOT, (RING_LEN * 0.65, 0.28, 0.04), (cx, PIPE_Y - PIPE_R + 0.18, -0.4), LIME)
    # Double rivet collar band at each 2.4 m ring joint.
    for jx_off in (-RING_LEN * 0.46, RING_LEN * 0.46):
        jx = cx + jx_off
        p.ring(IRON_SLOT, PIPE_R - 0.02, PIPE_R + 0.06, 0.16, segs=16, loc=g(jx, PIPE_Y, 0.0), rot=(0, math.pi / 2, 0), color=IRON_HI)
        # Raised rivet heads around the visible front half.
        for rk in range(8):
            ang = rk * math.tau / 8.0 + 0.2
            ry = PIPE_Y + math.sin(ang) * (PIPE_R + 0.065)
            rz = math.cos(ang) * (PIPE_R + 0.065)
            box(p, IRON_SLOT, (0.08, 0.08, 0.08), (jx, ry, rz), RUST_HI)

# Bolted expansion-joint collar every 5 rings (center joint at x = 0, flange bolts as big as a fist!).
p.ring(IRON_SLOT, PIPE_R - 0.02, PIPE_R + 0.26, 0.46, segs=16, loc=g(0.0, PIPE_Y, 0.0), rot=(0, math.pi / 2, 0), color=RUST)
for bk in range(10):
    ang = bk * math.tau / 10.0
    by = PIPE_Y + math.sin(ang) * (PIPE_R + 0.18)
    bz = math.cos(ang) * (PIPE_R + 0.18)
    box(p, IRON_SLOT, (0.62, 0.13, 0.13), (0.0, by, bz), IRON_HI)
# Concrete saddle cradles resting on the two piers beneath the pressure pipe ends.
for sx in (-HALF_W - 0.6, HALF_W + 0.6):
    box(p, CONC_SLOT, (1.4, 2.2, 2.8), (sx, PIPE_Y - PIPE_R - 0.6, 0.0), CONCRETE_BOARD)

# Deck steel girders & grating walkway spanning top of piers.
for z in (-1.0, 1.0):
    beam(p, IRON_SLOT, (-HALF_W - 1.4, DECK_Y + 0.5, z), (HALF_W + 1.4, DECK_Y + 0.5, z), 0.5, IRON, 0.8)
box(p, IRON_SLOT, (2 * HALF_W + 2.8, 0.16, 2.8), (0, DECK_Y + 0.95, 0), IRON_HI)

# Board-marked poured concrete valve house on deck (no cream plastic box!).
VH_W, VH_H, VH_D = 3.4, 2.75, 2.5
VH_Z = 0.2
box(p, CONC_SLOT, (VH_W, VH_H, VH_D), (0, DECK_Y + 1.0 + VH_H * 0.5, VH_Z), CONCRETE)
for vy in (DECK_Y + 1.65, DECK_Y + 2.35, DECK_Y + 3.05):
    box(p, CONC_SLOT, (VH_W + 0.06, 0.07, VH_D + 0.06), (0, vy, VH_Z), CONCRETE_BOARD)
# Pitched corrugated dark-iron roof with overhang & eaves trim.
roof = [(-2.05, 0.0), (2.05, 0.0), (0.0, 0.82)]
p.prism(IRON_SLOT, roof, VH_D + 0.45, matrix=common.mtx(g(0, DECK_Y + 1.0 + VH_H, VH_Z), (math.pi / 2, 0, 0)), color=RUST)
# Heavy steel door with strap hinges & handle on the front (-Z) wall.
box(p, IRON_SLOT, (1.08, 1.92, 0.12), (0.55, DECK_Y + 1.96, VH_Z - VH_D * 0.5 - 0.04), IRON)
for hy in (DECK_Y + 1.38, DECK_Y + 2.52):
    box(p, IRON_SLOT, (0.72, 0.08, 0.15), (0.38, hy, VH_Z - VH_D * 0.5 - 0.07), RUST)
box(p, IRON_SLOT, (0.10, 0.26, 0.18), (0.95, DECK_Y + 1.92, VH_Z - VH_D * 0.5 - 0.10), YELLOW)

# One caged industrial lamp mounted above the steel door (real hood + glass lens).
lamp_z = VH_Z - VH_D * 0.5 - 0.36
box(p, IRON_SLOT, (0.16, 0.14, 0.36), (0.55, DECK_Y + 3.22, VH_Z - VH_D * 0.5 - 0.18), IRON)
p.cyl(IRON_SLOT, 0.26, 0.10, 0.20, segs=8, loc=g(0.55, DECK_Y + 3.12, lamp_z), color=IRON_HI)
p.cyl(IRON_SLOT, 0.11, 0.10, 0.18, segs=8, loc=g(0.55, DECK_Y + 2.98, lamp_z), color=LAMP_GLASS)

# Outside valve gearbox & cast-iron pedestal directly supporting the Handwheel (zero floating!).
box(p, IRON_SLOT, (0.65, 2.3, 0.65), (WHEEL_AT[0] - 0.62, DECK_Y + 1.15, WHEEL_AT[2]), IRON)
p.cyl(IRON_SLOT, 0.65, 0.65, 0.34, segs=12, loc=g(1.65, DECK_Y + 2.2, 1.6), rot=(0, math.pi / 2, 0), color=IRON_HI)
p.rod(IRON_SLOT, g(1.5, DECK_Y + 2.2, 1.6), g(WHEEL_AT[0] - 0.18, WHEEL_AT[1], WHEEL_AT[2]), 0.15, segs=8, color=IRON)

# Deck safety railings (yellow industrial top rail matching gate-valve-house-02 / minehead ref).
for side in (-1, 1):
    for x in (-HALF_W - 1.2, -2.0, 2.0, HALF_W + 1.2):
        p.rod(IRON_SLOT, g(x, DECK_Y + 1.0, side * 1.25), g(x, DECK_Y + 2.15, side * 1.25), 0.055, segs=4, color=IRON)
    p.rod(IRON_SLOT, g(-HALF_W - 1.2, DECK_Y + 2.12, side * 1.25), g(HALF_W + 1.2, DECK_Y + 2.12, side * 1.25), 0.06, segs=4, color=YELLOW)
# Hoist lifting shaft cap above roof.
p.cyl(IRON_SLOT, 0.32, 0.32, 1.85, segs=8, loc=g(0, DECK_Y + 4.35, 0), color=IRON)

# Steel access stair with handrail anchored to the +X pier descending from deck to ground!
st_x = HALF_W + 1.45
n_steps = 10
st_z0, st_z1 = -1.2, 7.6
st_y0, st_y1 = DECK_Y + 0.8, 0.1
for side_r in (-0.38, 0.38):
    beam(p, IRON_SLOT, (st_x + side_r, st_y0, st_z0), (st_x + side_r, st_y1, st_z1), 0.10, IRON, 0.22)
    beam(p, IRON_SLOT, (st_x + side_r, st_y0 + 1.05, st_z0), (st_x + side_r, st_y1 + 1.05, st_z1), 0.06, YELLOW)
for k in range(n_steps):
    t = (k + 0.5) / n_steps
    sy = st_y0 + (st_y1 - st_y0) * t
    sz = st_z0 + (st_z1 - st_z0) * t
    box(p, IRON_SLOT, (0.76, 0.08, 0.34), (st_x, sy, sz), IRON_HI)
for k in (0, 3, 6, 9):
    t = k / 9.0
    sy = st_y0 + (st_y1 - st_y0) * t
    sz = st_z0 + (st_z1 - st_z0) * t
    p.rod(IRON_SLOT, g(st_x + 0.38, sy, sz), g(st_x + 0.38, sy + 1.05, sz), 0.05, segs=4, color=IRON)
    # Bottom anchor post down to foundation grade.
    if k == 9:
        box(p, CONC_SLOT, (1.1, 1.4, 0.8), (st_x, -0.5, sz), CONCRETE_DARK)

finish(p, parent=root)

# ---------------------------------------------------------------------------
# Moving riveted sluice gate leaf (keeps exact pivot and LEAF_H!)
# ---------------------------------------------------------------------------
gate = common.empty("Gate", parent=root)
p = Part("Leaf")
box(p, IRON_SLOT, (2 * HALF_W + 0.4, LEAF_H, 0.26), (0, LEAF_H / 2, 0), IRON_HI)
for y in (0.4, 1.3, 2.2, 3.1):
    box(p, IRON_SLOT, (2 * HALF_W + 0.2, 0.32, 0.50), (0, y, 0.28), IRON)
for x in (-2.6, 0.0, 2.6):
    box(p, IRON_SLOT, (0.26, LEAF_H - 0.2, 0.46), (x, LEAF_H / 2, 0.26), IRON)
box(p, IRON_SLOT, (2 * HALF_W + 0.4, 0.52, 0.32), (0, 0.26, -0.02), RUST)
box(p, IRON_SLOT, (2 * HALF_W + 0.5, 0.22, 0.50), (0, LEAF_H, 0.15), IRON)
p.rod(IRON_SLOT, g(0, LEAF_H, 0), g(0, DECK_Y + 5.2, 0), 0.16, segs=8, color=IRON_HI)
for k in range(6):
    p.cyl(IRON_SLOT, 0.22, 0.22, 0.09, segs=8, loc=g(0, LEAF_H + 1.0 + k * 1.5, 0), color=RUST)
finish(p, parent=gate)

# ---------------------------------------------------------------------------
# Moving outside valve handwheel (keeps exact WHEEL_AT pivot!)
# ---------------------------------------------------------------------------
wheel = common.empty("Wheel", loc=g(*WHEEL_AT), parent=root)
p = Part("Handwheel")
wx, wy, wz = WHEEL_AT
p.ring(IRON_SLOT, 1.18, 1.42, 0.22, segs=18, loc=g(wx, wy, wz), rot=(0, math.pi / 2, 0), color=RUST_HI)
for k in range(5):
    a = k * 2 * math.pi / 5
    beam(p, IRON_SLOT, (wx, wy, wz), (wx, wy + 1.25 * math.sin(a), wz + 1.25 * math.cos(a)), 0.13, IRON)
p.cyl(IRON_SLOT, 0.26, 0.26, 0.42, segs=8, loc=g(wx, wy, wz), rot=(0, math.pi / 2, 0), color=IRON)
p.rod(IRON_SLOT, g(wx + 0.1, wy + 1.30 * math.sin(0.6), wz + 1.30 * math.cos(0.6)),
      g(wx + 0.58, wy + 1.30 * math.sin(0.6), wz + 1.30 * math.cos(0.6)), 0.075, segs=6, color=YELLOW)
finish(p, origin=WHEEL_AT, parent=wheel)

bpy.context.view_layer.update()
tris = common.tri_total(root)
draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
print("WORKS_SLUICE_BUDGET", tris, "T", draws, "D")
if tris > 6000 or draws > 6:
    raise SystemExit("works sluice budget exceeded")
opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "works_sluice.glb"))
