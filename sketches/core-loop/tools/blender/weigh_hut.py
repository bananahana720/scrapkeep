"""The weighing hut by the road in the Pit: a limewashed brick hut, a cast plate in the ground, a tall beam on a post
that swings out as far as the ball is heavy, and the small scale and book the weigher works at.

QUARRY=<folder of CC0 scans> blender -b -P weigh_hut.py -- <out glb> [texture size]
Writes <out>.glb and beside it <out>_{c,n,m}.png. One texture, one material `weigh_hut`.

Metres, standing on the ground in the middle of the hut: +Y out of the door, +Z up, +X to the right of who looks out.
The hut is turned TURN degrees from square to the road, its face toward the ball that comes; plate and dial are placed by the road.
Nodes: Hut, Plate, Arm (turns about its own X, 0 is level toward the road), Counter, Rider and Pebble1 (the weigher's
bones move them: tools/blender/pilots/brindle_moves.py), Ink, and the empties SlateNow, SlateLast, Stand, PlateMiddle.
"""
import math
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "pilots"))

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

import bake
import body
import clay
import joinery
from clay import F, lay, length, noise, ramp, rot, srgb, v3

ARGS = sys.argv[sys.argv.index("--") + 1:]
OUT = ARGS[0]
SIZE = int(ARGS[1]) if len(ARGS) > 1 else 2048
STEM = os.path.splitext(OUT)[0]

LONG, DEEP, EAVES, RIDGE = 4.4, 3.2, 2.25, 4.50  # a steep roof: its point stands clear of the level bands in the rock behind
TURN = 20.0
ROAD = rot(z=-TURN)  # from the road's own directions (+X the way the ball rolls, +Y from the hut to the road) to the hut's
PLATE_AT, PLATE_LONG, PLATE_WIDE = (0.0, 10.0), 6.0, 4.0  # by the road
PIVOT = ROAD @ v3((4.7, 3.7, 3.75))
BEAM_YAW = -48.0 - TURN  # by the road 48 degrees: the fan looks at the ball just when it is weighed
ARM_LONG = 2.60
REST_DEG, FULL_DEG = -48.0, 62.0
DESK = v3((-0.75, 3.30, 0.0))  # the tall desk he works at; he stands behind it, back to the wall
DESK_TOP = 0.88

BRICK, LIME, ROOF, WOOD, PAINT, IRON, CAST, DARK, STONE, BRASS, SLATE, PAPER, PALE, PEBBLE, GLASS, FLAME, ROOM = range(1, 18)
HUT, PLATE, ARM, COUNTER, RIDER, P1, INK, LAMP, FIRE = range(9)
NODES = {HUT: "Hut", PLATE: "Plate", ARM: "Arm", COUNTER: "Counter", RIDER: "Rider", P1: "Pebble1", INK: "Ink", LAMP: "LampGlass", FIRE: "LampFlame"}
parts = []
for o in list(bpy.data.objects):  # the start scene
    bpy.data.objects.remove(o)


def keep(ob, part, node=HUT):
    body.tag(ob, part)
    body.tag(ob, node, "node")
    parts.append(ob)
    return ob


def cut_up(bm, cell):
    """More corners on long faces, so that baked shade has somewhere to sit."""
    for ax in range(3):
        lo, hi = min(v.co[ax] for v in bm.verts), max(v.co[ax] for v in bm.verts)
        for i in range(1, int((hi - lo) / cell) + 1):
            at, way = [0.0] * 3, [0.0] * 3
            at[ax], way[ax] = lo + (hi - lo) * i / (int((hi - lo) / cell) + 1), 1.0
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=at, plane_no=way)


def block(at, size, part, node=HUT, turn=None, bevel=0.008, cell=0.6):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = [v.co[i] * size[i] for i in range(3)]
    if bevel:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(bevel, min(size) * 0.3), segments=1, affect="EDGES")
    cut_up(bm, cell)
    me = bpy.data.meshes.new("block")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("block", me)
    bpy.context.scene.collection.objects.link(ob)
    p = clay.points(me)
    clay.put(me, (p @ turn.T if turn is not None else p) + v3(at))
    return keep(ob, part, node)


def wall(corner, along, wide, holes, part, gable=False, cell=0.30):
    """A wall seen from outside, with its openings cut in and their cheeks turned inward. along: unit vector in the ground."""
    u, up = v3(along), v3((0, 0, 1))
    inward = -np.cross(u, up)
    high = RIDGE if gable else EAVES
    lines = lambda end, marks: sorted({0.0, end, *marks, *[round(end * i / int(end / cell), 4) for i in range(1, int(end / cell))]})
    xs = lines(wide, [m for h in holes for m in h[:2]])
    zs = lines(high, [m for h in holes for m in h[2:]])
    verts, faces, seen = [], [], {}

    def corner_of(x, z, deep=0.0):
        key = (round(x, 4), round(z, 4), deep)
        if key not in seen:
            seen[key] = len(verts)
            verts.append(v3(corner) + u * x + up * z + inward * deep)
        return seen[key]

    for x0, x1 in zip(xs, xs[1:]):
        for z0, z1 in zip(zs, zs[1:]):
            mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
            if any(h[0] < mx < h[1] and h[2] < mz < h[3] for h in holes):
                continue
            faces.append([corner_of(x0, z0), corner_of(x1, z0), corner_of(x1, z1), corner_of(x0, z1)])
    for x0, x1, z0, z1 in holes:
        d = 0.24
        for a, b in (((x0, z0), (x0, z1)), ((x0, z1), (x1, z1)), ((x1, z1), (x1, z0)), ((x1, z0), (x0, z0))):
            faces.append([corner_of(*a), corner_of(*b), corner_of(*b, d), corner_of(*a, d)])
    ob = body.obj("wall", verts, faces)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    if gable:
        rise = (RIDGE - EAVES) / (wide / 2)
        for s in (1, -1):
            way = u * s * rise + up
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=v3(corner) + u * wide / 2 + up * RIDGE, plane_no=way, clear_outer=True)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    out = sum((f.normal @ Vector([float(x) for x in -inward])) * f.calc_area() for f in bm.faces)
    if out < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    for x0, x1, z0, z1 in holes:
        mid = v3(corner) + u * (x0 + x1) / 2 + up * (z0 + z1) / 2 + inward * 0.27
        size = np.abs(u) * (x1 - x0 + 0.1) + up * (z1 - z0 + 0.1) + np.abs(inward) * 0.04
        block(mid, size, ROOM, FIRE, bevel=0, cell=9)  # the room behind it, painted with its own light
    return keep(ob, part)


# ---------------------------------------------------------------- the hut

x0, y0 = -LONG / 2, -DEEP / 2
DOOR, WINDOW, SIDE = (2.95, 3.80, 0.12, 2.02), (0.75, 2.25, 0.98, 1.92), (0.95, 1.85, 1.00, 1.90)
KITCHEN, BACK = (1.10, 2.00, 1.00, 1.90), (2.70, 3.30, 1.15, 1.75)  # for who comes up the road from below, and from the rocks
INSIDE = v3((1.45, -0.25, 1.62))  # the lamp in the room
wall((-x0, -y0, 0), (-1, 0, 0), LONG, [(LONG - DOOR[1], LONG - DOOR[0], *DOOR[2:]), (LONG - WINDOW[1], LONG - WINDOW[0], *WINDOW[2:])], LIME)
wall((x0, y0, 0), (1, 0, 0), LONG, [BACK], LIME)
wall((x0, -y0, 0), (0, -1, 0), DEEP, [SIDE], LIME, gable=True)
wall((-x0, y0, 0), (0, 1, 0), DEEP, [KITCHEN], LIME, gable=True)
block((0, 0, 0.06), (LONG + 0.16, DEEP + 0.16, 0.24), STONE, bevel=0.02, cell=0.5)

front = -y0


def opening(mid, wide, z0, z1, way, bars):
    """Lintel, sill, painted frame and the bars of a window; way: the wall's outward direction."""
    out, side = v3(way), np.abs(v3((way[1], way[0], 0)))
    at = lambda s, z, o: v3(mid) + side * s + v3((0, 0, z)) + out * o
    size = lambda s, z, o: side * s + v3((0, 0, z)) + np.abs(out) * o
    block(at(0, z1 + 0.09, -0.01), size(wide + 0.34, 0.18, 0.10), STONE, bevel=0.012)
    block(at(0, z0 - 0.05, 0.02), size(wide + 0.26, 0.09, 0.16), STONE, bevel=0.012)
    for s in (1, -1):
        block(at(s * (wide / 2 - 0.035), (z0 + z1) / 2, -0.10), size(0.07, z1 - z0, 0.08), PAINT)
    for z in (z0 + 0.035, z1 - 0.035):
        block(at(0, z, -0.10), size(wide, 0.07, 0.08), PAINT)
    for i in range(1, bars):
        block(at(-wide / 2 + wide * i / bars, (z0 + z1) / 2, -0.11), size(0.032, z1 - z0, 0.045), PAINT, bevel=0.004)
    if bars:
        block(at(0, z0 + (z1 - z0) * 0.62, -0.11), size(wide, 0.032, 0.045), PAINT, bevel=0.004)


opening((x0 + sum(WINDOW[:2]) / 2, front, 0), WINDOW[1] - WINDOW[0], *WINDOW[2:], (0, 1, 0), 4)
opening((x0, front - sum(SIDE[:2]) / 2, 0), SIDE[1] - SIDE[0], *SIDE[2:], (-1, 0, 0), 2)
opening((-x0, y0 + sum(KITCHEN[:2]) / 2, 0), KITCHEN[1] - KITCHEN[0], *KITCHEN[2:], (1, 0, 0), 2)
opening((x0 + sum(BACK[:2]) / 2, y0, 0), BACK[1] - BACK[0], *BACK[2:], (0, -1, 0), 0)
door_x = x0 + sum(DOOR[:2]) / 2
opening((door_x, front, 0), DOOR[1] - DOOR[0], DOOR[2], DOOR[3], (0, 1, 0), 0)
# A stable door: the lower leaf shut, the upper one hooked back against the wall.
for i in range(5):
    block((door_x - 0.30 + i * 0.15, front - 0.12, 0.62), (0.143, 0.04, 0.94), PAINT, bevel=0.005)
hook = rot(z=8)
hinge = v3((x0 + DOOR[1] + 0.02, front + 0.07, 0))
for i in range(4):
    block(hinge + hook @ v3((0.10 + i * 0.15, 0, 1.56)), (0.143, 0.04, 0.84), PAINT, turn=hook, bevel=0.005)
for z in (1.28, 1.84):
    block(hinge + hook @ v3((0.32, 0.032, z)), (0.60, 0.025, 0.09), PAINT, turn=hook, bevel=0.004)
    block(hinge + v3((0.03, -0.03, z)), (0.06, 0.11, 0.07), IRON, bevel=0.005)  # the pin in the wall it hangs on
for z in (0.28, 0.98):
    block((door_x, front - 0.088, z), (0.72, 0.025, 0.09), PAINT, bevel=0.004)

# Corrugated sheets, really waved, a little past the walls all round; the two slopes are one bent sheet each.
WAVE, OVER = 0.0762, 0.24
slope = v3((0, DEEP / 2, EAVES - RIDGE))
run = float(np.linalg.norm(slope))
for s in (1, -1):
    down = v3((0, s * DEEP / 2, EAVES - RIDGE)) / run
    out = v3((0, s * (RIDGE - EAVES), DEEP / 2)) / run
    n_x = int((LONG + 2 * OVER) / WAVE * 4)
    rows = []
    for j in range(5):
        t = -0.03 + (run + OVER + 0.03) * j / 4
        for i in range(n_x + 1):
            x = -LONG / 2 - OVER + (LONG + 2 * OVER) * i / n_x
            lift = 0.075 + 0.0105 * math.sin(math.tau * x / WAVE) + 0.012 * math.sin(x * 2.3 + j) * (j / 4) ** 2
            rows.append(v3((x, 0, RIDGE)) + down * t + out * lift)
    grid = body.net((5, n_x + 1))
    k = len(rows)
    rows += [r - out * 0.006 for r in rows]
    faces = [f if s < 0 else f[::-1] for f in grid] + [tuple(k + i for i in (f[::-1] if s < 0 else f)) for f in grid]
    ring = [i for i in range(n_x + 1)], [4 * (n_x + 1) + i for i in range(n_x + 1)]
    for r, flip in ((ring[0], s > 0), (ring[1], s < 0)):
        for a, b in zip(r, r[1:]):
            faces.append((a, b, k + b, k + a) if flip else (b, a, k + a, k + b))
    keep(body.obj("sheet", rows, faces), ROOF)
    for e in (1, -1):  # barge boards up both gables
        mid = v3((e * (LONG / 2 + 0.17), 0, RIDGE)) + down * (run + 0.18) / 2
        m = np.stack([v3((1, 0, 0)), down * s, out], 1).astype(F)
        block(mid, (0.035, run + 0.18, 0.17), PAINT, turn=m)
    m = np.stack([v3((1, 0, 0)), down * s, out], 1).astype(F)
    block(v3((0, 0, RIDGE + 0.055)) + down * 0.13 + out * 0.036, (LONG + 2 * OVER + 0.02, 0.27, 0.012), IRON, turn=m, bevel=0.003)
    block(v3((0, s * (DEEP / 2 + 0.03), EAVES - 0.05)), (LONG + 0.30, 0.05, 0.15), PAINT)
# A stove pipe that has been hit once: straight through the roof, then leaning over the gable, with its hat askew.
pipe = v3((-1.30, -0.62, 0))
lean = v3((-0.24, 0.10, 1.0)) / np.linalg.norm(v3((-0.24, 0.10, 1.0)))
knee = pipe + v3((0, 0, 4.42))
keep(body.lathe("pipe", pipe + v3((0, 0, 2.9)), (0, 0, 1), [(0.0, 0.0), (0.095, 0.0), (0.095, 1.46), (0.108, 1.47), (0.108, 1.55), (0.0, 1.56)], 14), IRON)
keep(body.lathe("pipe", knee, lean, [(0.0, -0.04), (0.104, -0.04), (0.104, 0.05), (0.093, 0.06), (0.093, 0.62), (0.104, 0.63), (0.104, 0.70), (0.093, 0.71), (0.093, 1.28), (0.0, 1.28)], 14), IRON)
tip = body.frame(lean)
crown = knee + lean * 1.46
keep(body.lathe("hat", crown, lean + v3((-0.16, 0, 0)), [(0.0, 0.13), (0.20, 0.0), (0.19, -0.010), (0.0, 0.115)], 14), IRON)
for a in (0, 120, 240):
    way = tip @ v3((math.cos(math.radians(a)), math.sin(math.radians(a)), 0))
    keep(body.tube("leg", [knee + lean * 1.22 + way * 0.088, crown + way * 0.15], [0.008, 0.008], 5), IRON)
# A loft hatch in the gable the ball sees first.
block((x0 - 0.02, 0, 3.05), (0.05, 0.62, 0.72), PAINT, bevel=0.006)
block((x0 - 0.05, 0, 3.05), (0.03, 0.66, 0.08), WOOD, bevel=0.005)

# The slate by the door, with room for two numbers.
SL = v3((x0 + 0.38, front + 0.03, 1.46))
block(SL, (0.50, 0.03, 0.62), SLATE, bevel=0.0, cell=0.3)
for s in (1, -1):
    block(SL + v3((s * 0.265, 0.008, 0)), (0.05, 0.05, 0.72), WOOD, bevel=0.006)
    block(SL + v3((0, 0.008, s * 0.335)), (0.50, 0.05, 0.05), WOOD, bevel=0.006)

# ---------------------------------------------------------------- the plate in the ground

PX, PY = PLATE_AT
on_road = lambda x, y, z: ROAD @ v3((x, y, z))
for s in (1, -1):  # two cast leaves in an angle frame
    block(on_road(PX + s * PLATE_LONG * 0.2455, PY, 0.004), (PLATE_LONG * 0.485, PLATE_WIDE - 0.16, 0.034), CAST, PLATE, turn=ROAD, bevel=0.004, cell=0.5)
    block(on_road(PX + s * (PLATE_LONG / 2 - 0.03), PY, 0.0), (0.06, PLATE_WIDE, 0.044), IRON, PLATE, turn=ROAD, bevel=0.006)
    block(on_road(PX, PY + s * (PLATE_WIDE / 2 - 0.03), 0.0), (PLATE_LONG - 0.12, 0.06, 0.044), IRON, PLATE, turn=ROAD, bevel=0.006)
for sx in (1, -1):
    for sy in (1, -1):  # lifting eyes, sunk
        ring = [on_road(PX + sx * 2.55 + 0.055 * math.cos(a), PY + sy * 1.5 + 0.055 * math.sin(a), 0.024) for a in np.linspace(0, math.tau, 15)]
        keep(body.tube("eye", ring, [0.009] * 15, 6, cap=False), IRON, PLATE)
# The cover over the rod from the plate to the post, flush like the rest.
a, b = on_road(PX + 2.6, PY - PLATE_WIDE / 2, 0), v3((PIVOT[0], PIVOT[1], 0))
way = (b - a) / np.linalg.norm(b - a)
turn = np.stack([way, np.cross(v3((0, 0, 1)), way), v3((0, 0, 1))], 1).astype(F)
n_ = 5
for i in range(n_):
    span = float(np.linalg.norm(b - a)) / n_
    block(a + way * span * (i + 0.5), (span - 0.012, 0.34, 0.036), CAST, turn=turn, bevel=0.005)

# ---------------------------------------------------------------- the post, the fan and the arm

yaw = rot(z=BEAM_YAW)
on = lambda x, y, z: PIVOT + yaw @ v3((x, y, z))  # -x looks at the ball, +y toward the road
block((PIVOT[0], PIVOT[1], PIVOT[2] / 2 + 0.21), (0.20, 0.20, PIVOT[2] + 0.42), WOOD, turn=yaw, bevel=0.02, cell=0.4)
block((PIVOT[0], PIVOT[1], 0.10), (0.52, 0.52, 0.26), STONE, turn=yaw, bevel=0.03)
for z in (0.42, 2.2, PIVOT[2] + 0.32):
    block((PIVOT[0], PIVOT[1], z), (0.225, 0.225, 0.06), IRON, turn=yaw, bevel=0.005)
for s in (1, -1):
    keep(body.tube("stay", [on(0, s * 0.95, 0.02 - PIVOT[2]), on(0, s * 0.10, -1.45)], [0.022, 0.022], 7), IRON)
    block(on(0, s * 0.98, 0.03 - PIVOT[2]), (0.20, 0.20, 0.10), STONE, turn=yaw, bevel=0.02)
keep(body.tube("rod", [on(0.13, 0.0, 0.10 - PIVOT[2]), on(0.13, 0.0, -0.10)], [0.016, 0.016], 7), IRON)
# The fan: a sheet cut to the swing, its edge rolled, longer and longer marks toward the heavy end.
R0, R1 = 0.34, 1.62
swing = [math.radians(REST_DEG - 7 + (FULL_DEG - REST_DEG + 22) * i / 30) for i in range(31)]
rows = [on(x, r * math.cos(a_), r * math.sin(a_)) for x in (-0.135, -0.155) for r in np.linspace(R0, R1, 5) for a_ in swing]
k = 5 * 31
faces = body.net((5, 31)) + [tuple(k + i for i in f[::-1]) for f in body.net((5, 31))]
rim = [i for i in range(31)] + [31 * j + 30 for j in range(1, 5)] + [124 + i for i in range(29, -1, -1)] + [31 * j for j in range(3, 0, -1)]
faces += [(i, j, k + j, k + i) for i, j in zip(rim, rim[1:] + rim[:1])]
keep(body.outward(body.obj("fan", rows, faces)), SLATE)
keep(body.tube("edge", [on(-0.145, R1 * math.cos(a_), R1 * math.sin(a_)) for a_ in swing], [0.016] * 31, 6), IRON)
for face in (-0.160, -0.130):
    for i in range(6):
        a_ = math.radians(REST_DEG + (FULL_DEG - REST_DEG) * i / 5)
        long_ = 0.20 + 0.11 * i
        m = np.stack([yaw @ v3((1, 0, 0)), yaw @ v3((0, math.cos(a_), math.sin(a_))), yaw @ v3((0, -math.sin(a_), math.cos(a_)))], 1).astype(F)
        r = R1 - 0.06 - long_ / 2
        block(on(face, r * math.cos(a_), r * math.sin(a_)), (0.008, long_, 0.060 + 0.010 * i), PALE, turn=m, bevel=0.0, cell=9)
for s in (1, -1):
    block(on(-0.115, 0.16, s * 0.42 - 0.02), (0.03, 0.5, 0.05), IRON, turn=yaw, bevel=0.005)
keep(body.tube("axle", [on(-0.30, 0, 0), on(0.13, 0, 0)], [0.035, 0.035], 12), IRON)
# The arm, drawn level: paddle toward the road, round weight behind.
arm = []
sect = [(0.10, 0.075), (0.9, 0.060), (ARM_LONG - 0.30, 0.040)]
for (r_a, h_a), (r_b, h_b) in zip(sect, sect[1:]):
    rows = [on(x, r, s * h) for r, h in ((r_a, h_a), (r_b, h_b)) for x, s in ((-0.235, -1), (-0.205, -1), (-0.205, 1), (-0.235, 1))]
    arm.append(body.outward(body.obj("bar", rows, body.net((2, 4), close_u=True) + [(0, 1, 2, 3), (4, 5, 6, 7)])))
for ob in arm:
    keep(ob, PALE, ARM)
keep(body.lathe("hub", on(-0.265, 0, 0), yaw @ v3((1, 0, 0)), [(0.0, 0.0), (0.12, 0.0), (0.13, 0.012), (0.13, 0.066), (0.12, 0.078), (0.0, 0.078)], 22), IRON, ARM)
disc = lambda r, x_, w, part: keep(body.lathe("disc", on(x_, ARM_LONG - 0.02, 0), yaw @ v3((1, 0, 0)), [(0.0, 0.0), (r - 0.008, 0.0), (r, 0.008), (r, w - 0.008), (r - 0.008, w), (0.0, w)], 30), part, ARM)
disc(0.30, -0.236, 0.032, PALE)
disc(0.175, -0.244, 0.048, SLATE)
block(on(-0.22, -0.26, 0), (0.05, 0.36, 0.09), IRON, ARM, turn=yaw, bevel=0.008)
keep(body.lathe("weight", on(-0.32, -0.50, 0), yaw @ v3((1, 0, 0)), [(0.0, 0.0), (0.15, 0.0), (0.17, 0.02), (0.17, 0.18), (0.15, 0.20), (0.0, 0.20)], 22), IRON, ARM)

# ---------------------------------------------------------------- the tall desk, the small scale, the book

D = DESK
block(D + v3((0, 0, DESK_TOP - 0.02)), (1.10, 0.52, 0.04), WOOD, bevel=0.008, cell=0.3)
for sx in (1, -1):
    for sy in (1, -1):
        block(D + v3((sx * 0.49, sy * 0.20, (DESK_TOP - 0.08) / 2)), (0.06, 0.06, DESK_TOP), WOOD, bevel=0.008)
    block(D + v3((sx * 0.49, 0, 0.20)), (0.035, 0.36, 0.05), WOOD)
block(D + v3((0, 0.225, DESK_TOP - 0.11)), (0.96, 0.025, 0.14), WOOD)
# One lantern, on the side the ball comes from: just above his cap's peak, so it lights his face and never hangs before it.
# Its pole stands back at the wall between slate and window, clear of him from the road and from the plate; the arm reaches out over the desk.
LIGHT = D + v3((-0.80, 0.02, 1.82))
POLE = D + v3((-0.75, -1.25, 0))
block(POLE + v3((0, 0, 0.06)), (0.26, 0.26, 0.18), STONE, bevel=0.02)
keep(body.tube("pole", [POLE, POLE + v3((0, 0, 1.2)), POLE + v3((0, 0, 2.20))], [0.021, 0.019, 0.017], 9), IRON)
arm_line = body.curve([POLE + v3((0, 0, 2.17)), POLE + v3((-0.01, 0.10, 2.27)), POLE + v3((-0.03, 0.62, 2.31)), LIGHT + v3((0.0, -0.10, 0.45)), LIGHT + v3((0, 0, 0.40)), LIGHT + v3((0, 0, 0.262))], 4)
keep(body.tube("arm", arm_line, [0.013] * len(arm_line), 7), IRON)
keep(body.tube("brace", [POLE + v3((0, 0.0, 1.80)), POLE + v3((-0.02, 0.44, 2.30))], [0.009, 0.009], 6), IRON)
lamp = joinery.Bench(HUT)
lamp.parts = parts
lamp.lantern(LIGHT, IRON, GLASS, FLAME, LAMP, FIRE)
# Open book, by his right paw.
bk = D + v3((0.29, -0.02, DESK_TOP))
block(bk + v3((0, 0, 0.007)), (0.46, 0.31, 0.012), PAINT, bevel=0.003)
for s in (1, -1):
    rows = [bk + v3((s * 0.215 * i / 6, y, 0.014 + 0.030 * math.sin(math.pi * min(1.0, i / 6 + 0.12)) ** 0.7)) for y in (-0.145, 0.145) for i in range(7)]
    rows += [r * v3((1, 1, 0)) + v3((0, 0, DESK_TOP + 0.012)) for r in rows]
    top = body.net((2, 7))
    side = [(i, i + 1, 14 + i + 1, 14 + i) for i in range(6)] + [(7 + i + 1, 7 + i, 21 + i, 21 + i + 1) for i in range(6)] + [(6, 13, 27, 20), (7, 0, 14, 21)]
    keep(body.outward(body.obj("page", rows, top + side)), PAPER)
# Steelyard: a column, a long beam with a sliding weight, one pan.
SC = D + v3((-0.20, 0.06, DESK_TOP))
PIN = SC + v3((0, 0, 0.36))
keep(body.lathe("foot", SC, (0, 0, 1), [(0.0, 0.0), (0.085, 0.0), (0.085, 0.012), (0.050, 0.026), (0.014, 0.040), (0.011, 0.20), (0.016, 0.22), (0.010, 0.24), (0.010, 0.385), (0.016, 0.395), (0.0, 0.41)], 18), BRASS)
block(PIN + v3((0.065, 0, 0)), (0.43, 0.007, 0.018), BRASS, COUNTER, bevel=0.002, cell=0.2)
keep(body.lathe("knob", PIN + v3((0.28, 0, 0)), (1, 0, 0), [(0.0, 0.0), (0.012, 0.004), (0.012, 0.016), (0.0, 0.022)], 10), BRASS, COUNTER)
hang = PIN + v3((-0.13, 0, 0))
PAN = hang + v3((0, 0, -0.27))
for a in (90, 210, 330):
    keep(body.tube("chain", [hang, PAN + v3((0.092 * math.cos(math.radians(a)), 0.092 * math.sin(math.radians(a)), 0.0))], [0.0028, 0.0028], 5), BRASS, COUNTER)
keep(body.lathe("pan", PAN, (0, 0, 1), [(0.0, -0.020), (0.055, -0.016), (0.095, 0.004), (0.099, 0.004), (0.060, -0.021), (0.0, -0.026)], 22), BRASS, COUNTER)
RID = PIN + v3((0.10, 0, 0))
keep(body.lathe("rider", RID + v3((0, 0, -0.075)), (0, 0, 1), [(0.0, 0.0), (0.024, 0.0), (0.026, 0.004), (0.026, 0.040), (0.018, 0.048), (0.006, 0.054), (0.006, 0.088), (0.0, 0.090)], 14), BRASS, RIDER)
stones = [(PAN + v3((0.0, 0.0, 0.012)), (0.040, 0.031, 0.025)), (D + v3((-0.43, -0.08, DESK_TOP + 0.022)), (0.036, 0.044, 0.024)), (D + v3((-0.40, 0.13, DESK_TOP + 0.018)), (0.030, 0.026, 0.019))]
for i, (at, r) in enumerate(stones):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1.0)
    me = bpy.data.meshes.new("pebble")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("pebble", me)
    bpy.context.scene.collection.objects.link(ob)
    p = clay.points(me)
    clay.put(me, p * v3(r) * (0.85 + 0.3 * noise(p + i * 3.1, 0.9))[:, None] + at)
    keep(ob, PEBBLE, HUT if i else P1)
# The ink pot, right at the front edge until a fight comes near.
POT = D + v3((0.46, 0.195, DESK_TOP))
keep(body.lathe("pot", POT, (0, 0, 1), [(0.0, 0.0), (0.050, 0.0), (0.056, 0.010), (0.056, 0.046), (0.030, 0.060), (0.030, 0.074), (0.038, 0.080), (0.036, 0.086), (0.024, 0.086)], 14), PALE, INK)
keep(body.lathe("ink", POT + v3((0, 0, 0.080)), (0, 0, 1), [(0.0, 0.0), (0.030, 0.0)], 14), DARK, INK)

# ---------------------------------------------------------------- light and paint

ALL = body.join(parts, "All")
bm = bmesh.new()
bm.from_mesh(ALL.data)
bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])  # tangents exist only for triangles and quads
bm.to_mesh(ALL.data)
bm.free()
body.smooth(ALL, 40)
face = lambda name: (lambda a_: (ALL.data.attributes[name].data.foreach_get("value", a_), a_)[1])(np.empty(len(ALL.data.polygons), np.int32))
part, node = face("part"), face("node")
mid = np.empty(len(ALL.data.polygons) * 3, F)
ALL.data.polygons.foreach_get("center", mid)
mid = mid.reshape(-1, 3)
nor = np.empty(len(ALL.data.polygons) * 3, F)
ALL.data.polygons.foreach_get("normal", nor)
nor = nor.reshape(-1, 3)
big = np.ones(len(part), F)
big[np.isin(part, (DARK,))] = 0.15
big[(nor[:, 2] < -0.5) | ((nor[:, 1] < -0.9) & (part == LIME))] = 0.45  # undersides and the back wall
big[(length(mid * v3((1, 1, 0)) - D * v3((1, 1, 0))) < 0.8) & (mid[:, 2] > 0.7) & (mid[:, 1] > 2.9)] = 2.4  # what he works with
big[(part == SLATE) | (part == PALE)] = 0.8
big[node == INK] = 2.0
big[part == ROOM] = 0.5
ALL.data.attributes.new("big", "FLOAT", "FACE").data.foreach_set("value", big)
body.unwrap(ALL, 0.002, 60, "big")
vp, vn = clay.points(ALL.data), clay.normals(ALL.data)
near_ao, far_ao = clay.shade([ALL], vp, vn, 24, 0.35), clay.shade([ALL], vp, vn, 24, 1.6)
print("HUT shaded", len(vp))

sheet = bake.Sheet(ALL, SIZE, "part")
p, n = sheet.p, sheet.n
ao = sheet.vertex(near_ao * 0.6 + far_ao * 0.4)
ao *= np.where(np.isin(sheet.tag, (LIME, STONE, WOOD, CAST)), 0.72 + 0.28 * ramp(p[:, 2], -0.02, 0.45), 1.0)  # the ground it stands on
S = lambda *ks: np.isin(sheet.tag, ks)
flat = lambda h: np.tile(srgb(h), (len(p), 1)).astype(F)
grime = noise(p, 0.50) * 0.5 + noise(p, 0.16) * 0.3 + noise(p, 0.05) * 0.2
fine = noise(p, 0.022)
scan = lambda name, kind, metres: bake.lay_scan(name, kind, p, n, metres, SIZE)


def grey(name, metres):
    g_ = scan(name, "Diffuse", metres).mean(1)
    return g_ / max(float(g_.mean()), 1e-4)


col, rgh, met = np.zeros_like(p), np.full(len(p), 0.85, F), np.zeros(len(p), F)


def paint(ks, colour, rough, metal=0.0):
    k_ = S(*ks)
    col[k_] = colour[k_]
    rgh[k_] = rough[k_] if isinstance(rough, np.ndarray) else rough
    met[k_] = metal[k_] if isinstance(metal, np.ndarray) else metal


BRICK_M = 1.05
brick = scan("large_red_bricks", "Diffuse", BRICK_M) * v3((0.78, 0.82, 0.86))
relief = scan("large_red_bricks", "Displacement", BRICK_M)[:, 0]
# Limewash, worn off where rain, boots and carts get at it, first from the proud faces of the bricks.
worn = ramp(grime + (relief - 0.5) * 0.35 + 0.30 * ramp(p[:, 2], 0.95, 0.15) + 0.16 * ramp(p[:, 2], 2.0, 2.5), 0.60, 0.72)
wash = flat("ddd0b6") * (0.86 + 0.14 * noise(p, 0.3))[:, None] * (0.80 + 0.28 * relief)[:, None]
paint((LIME, BRICK), lay(wash, brick, worn), 0.90)
paint((STONE,), flat("a89a84") * np.clip(grey("rough_concrete", 0.9), 0.6, 1.4)[:, None], 0.9)
rust_scan = scan("rusty_metal_02", "Diffuse", 0.8)
rusty = ramp(rust_scan[:, 0] - rust_scan[:, 2], 0.10, 0.40)
sheet_no = np.floor((p[:, 0] + 3.0) / 0.686)
tint = 0.82 + 0.30 * noise(np.stack([sheet_no * 1.7, np.sign(p[:, 1]) * 3.0, sheet_no * 0], 1), 1.0)
rust_on = np.clip(rusty * 0.7 + ramp(grime + 0.12 * (tint - 1.0), 0.46, 0.64), 0, 1) * np.where(np.abs(sheet_no - 5) < 0.5, 0.25, 1.0)
rust_col = lay(flat("6e3d22"), srgb("9a5a2c"), fine) * (0.8 + 0.4 * noise(p, 0.09))[:, None]
rust_on *= 0.22
paint((ROOF,), lay(flat("4a5256") * tint[:, None], rust_col, rust_on), 0.55 + 0.35 * rust_on, 0.65 * (1 - rust_on))
paint((WOOD,), flat("3e2918") * np.clip(grey("weathered_planks", 1.3), 0.35, 1.9)[:, None], 0.84)  # the brown of the mine's own timber
flakes = ramp(noise(p, 0.05) * 0.6 + fine * 0.4 + 0.10 * ramp(p[:, 2], 0.8, 0.2), 0.60, 0.68)
paint((PAINT,), lay(flat("2f4a4c") * (0.85 + 0.3 * grime)[:, None], srgb("8a7458"), flakes * 0.85), 0.62 + 0.25 * flakes)
paint((IRON,), lay(flat("35322f"), srgb("6a4028"), ramp(grime + (fine - 0.5) * 0.4, 0.44, 0.66) * 0.75), 0.60 + 0.2 * grime, 0.45)
# Cast plate: ribs polished by wheels, rust and red dust in between.


def studs(q_):
    a_, b_ = np.mod(q_[:, 0], 0.090) / 0.090 - 0.5, np.mod(q_[:, 1], 0.090) / 0.090 - 0.5
    odd = np.mod(np.floor(q_[:, 0] / 0.090) + np.floor(q_[:, 1] / 0.090), 2) > 0.5
    long_, short = np.where(odd, a_, b_), np.where(odd, b_, a_)
    return ramp(np.maximum(np.abs(long_) / 0.40, np.abs(short) / 0.17), 1.12, 0.86)


by_road = p @ ROAD
stud = studs(by_road) * (n[:, 2] > 0.7)
track = np.maximum(ramp(np.abs(by_road[:, 1] - PY - 1.3), 0.55, 0.15), ramp(np.abs(by_road[:, 1] - PY + 1.3), 0.55, 0.15)) * (by_road[:, 1] > PY - 2)
bed = lay(lay(flat("3a2f29"), srgb("704327"), ramp(grime, 0.38, 0.62)), srgb("9c6f4c"), ramp(grime + fine * 0.2, 0.55, 0.78) * 0.6)
shine = stud * (0.35 + 0.65 * track)
paint((CAST,), lay(lay(bed, srgb("5b4a3e"), stud * 0.7), srgb("a39a90"), shine * 0.8), 0.80 - 0.42 * shine, 0.75 * shine)
paint((DARK,), flat("0d0c0b"), 0.35)
# The room: warm near its lamp and dark at the far end, so the window behind him stays quiet. In the gable a shelf, jars, a kettle and a curtain.
near = np.clip(1.5 / (1 + (length(p - INSIDE) / 0.80) ** 2) ** 1.6 * (0.85 + 0.3 * grime), 0, 1)
room = lay(lay(flat("0d0a08"), srgb("8a5a2c"), ramp(near, 0.03, 0.60)), srgb("ffc06a"), ramp(near, 0.15, 0.9))
sy, sz = p[:, 1], p[:, 2]
box = lambda y0_, y1_, z0_, z1_: (sy > y0_) & (sy < y1_) & (sz > z0_) & (sz < z1_)
things = box(-0.6, 0.6, 1.300, 1.325) | box(-0.33, -0.22, 1.32, 1.47) | box(-0.18, -0.09, 1.32, 1.42) | box(-0.05, 0.04, 1.32, 1.50) | (((sy - 0.22) / 0.115) ** 2 + ((sz - 1.40) / 0.085) ** 2 < 1) | box(0.20, 0.24, 1.46, 1.52)
cloth = np.abs(sy + 0.05) > 0.47 - 0.24 * ramp(sz, 1.30, 1.85)
in_gable = p[:, 0] > 1.75
room = lay(room, srgb("4a2a14"), things * in_gable * 0.92)
room = lay(room, srgb("b98a4a") * (0.55 + 0.45 * (np.mod(sy, 0.055) < 0.03))[:, None], cloth * in_gable * 0.85)
paint((ROOM,), room, 0.9)
paint((GLASS,), flat("ffcf8a"), 0.15)
paint((FLAME,), lay(flat("ff8a2a"), srgb("ffd27a"), ramp(p[:, 2], LIGHT[2] + 0.02, LIGHT[2] - 0.045)), 0.9)
paint((BRASS,), lay(flat("a9803a"), srgb("4f4a2c"), ramp(fine * 0.6 + grime * 0.4, 0.5, 0.7) * 0.6), 0.34 + 0.2 * fine, 0.9)
paint((SLATE,), lay(flat("23292b"), srgb("6d6f6b"), ramp(noise(p * v3((1, 1, 0.35)), 0.07), 0.55, 0.9) * 0.35), 0.72)
paint((PALE,), lay(lay(flat("e6dcc4"), srgb("6a4028"), flakes * 0.7), srgb("b9a789"), ramp(grime, 0.45, 0.7) * 0.4), 0.60)
ruled = (np.mod(p[:, 1], 0.024) < 0.0045) & (np.abs(np.abs(p[:, 0] - bk[0]) - 0.105) < 0.080) & (noise(np.stack([p[:, 0], np.floor(p[:, 1] / 0.024) * 0.1, p[:, 0] * 0], 1), 0.030) > 0.36)
paint((PAPER,), lay(flat("e9dcbc"), srgb("2b2f3d"), ruled * 0.8), 0.9)
paint((PEBBLE,), lay(flat("8f8880"), srgb("c9bfae"), ramp(noise(p, 0.02), 0.4, 0.7)) * (0.7 + 0.6 * noise(p, 0.008))[:, None], 0.6)
# Red dust of the Pit: on every ledge, and thrown up the foot of the walls.
dusty = ramp(n[:, 2], 0.45, 0.95) * ramp(grime, 0.30, 0.65) * 0.55 * ~S(PAPER, BRASS, CAST, PEBBLE, SLATE) + ramp(p[:, 2] + (grime - 0.5) * 0.5, 0.62, 0.05) * 0.60 * S(LIME, STONE, WOOD, PAINT)
col = lay(col, srgb("a8714b"), np.clip(dusty, 0, 0.8))
met *= 1 - np.clip(dusty * 1.4, 0, 1)
rgh = np.clip(rgh + dusty * 0.2, 0.05, 1)
col *= np.where(S(FLAME, GLASS, ROOM), 1.0, 0.42 + 0.58 * ao)[:, None]


def height(q_, m):
    tag, h = sheet.tag, np.zeros(len(q_), F)
    k_ = np.isin(tag, (LIME, BRICK))
    h[k_] = bake.lay_scan("large_red_bricks", "Displacement", q_[k_], m[k_], BRICK_M, SIZE)[:, 0] * (0.010 + 0.006 * worn[k_])
    k_ = tag == WOOD
    h[k_] = bake.lay_scan("weathered_planks", "Displacement", q_[k_], m[k_], 1.3, SIZE)[:, 0] * 0.004
    k_ = tag == CAST
    h[k_] = studs(q_[k_] @ ROAD) * 0.007 * (m[k_, 2] > 0.7)
    k_ = np.isin(tag, (STONE, IRON, PAINT, PEBBLE))
    h[k_] = noise(q_[k_], 0.035) * 0.0022 + noise(q_[k_], 0.012) * 0.0007
    return h


bake.save(sheet.image(col), STEM + "_c.png", True)
bake.save(sheet.image(np.stack([ao, rgh, met], 1), 0.0), STEM + "_m.png")
bake.save(sheet.image(sheet.bend(height, 0.0022), 0.5), STEM + "_n.png")
print("HUT painted")

# ---------------------------------------------------------------- one mesh for each thing that moves

body.slot(ALL, "weigh_hut")
FRAMES = {ARM: (PIVOT, yaw), COUNTER: (PIN, None), RIDER: (RID, None), P1: (stones[0][0], None), INK: (POT, None), PLATE: (on_road(PX, PY, 0), ROAD)}
for key, name in NODES.items():
    ob = ALL.copy()
    ob.data = ALL.data.copy()
    ob.name = ob.data.name = name
    bpy.context.scene.collection.objects.link(ob)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    tag = bm.faces.layers.int["node"]
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[tag] != key], context="FACES")
    if key in FRAMES:
        at, turn = FRAMES[key]
        m = Matrix.Translation([float(x) for x in at])
        if turn is not None:
            m = m @ Matrix([[float(x) for x in row] for row in turn]).to_4x4()
        bm.transform(m.inverted())
        ob.matrix_world = m
    bm.to_mesh(ob.data)
    bm.free()
    for a_ in [a_.name for a_ in ob.data.attributes if a_.name in ("part", "node", "big")]:
        ob.data.attributes.remove(ob.data.attributes[a_])
bpy.data.objects.remove(ALL)
for name, at in (("SlateNow", SL + v3((0, 0.018, 0.13))), ("SlateLast", SL + v3((0, 0.018, -0.16))), ("Lamp", LIGHT), ("Stand", D + v3((0, -0.62, 0))), ("PlateMiddle", on_road(PX, PY, 0))):
    e = bpy.data.objects.new(name, None)
    e.location = [float(x) for x in at]
    e.rotation_euler.z = math.radians(-TURN) if name == "PlateMiddle" else 0.0
    bpy.context.scene.collection.objects.link(e)
body.export(OUT)
