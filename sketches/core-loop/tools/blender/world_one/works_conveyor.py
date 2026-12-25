import math
import os
import random
import sys
import bmesh
import bpy
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common
from common import Part
common.reset()
common.SLOTS["works_paint"] = {"vc": True, "rough": 0.78, "metal": 0.15}
common.SLOTS["gravel"] = {"vc": True, "rough": 0.9, "metal": 0.0}

SLOT = "works_paint"
PETROL = common.mix("petrol", "bone", 0.12)
PETROL_DARK = common.mix("petrol", "charcoal", 0.35)
IRON = common.mix("charcoal", "petrol", 0.2)
RUST = common.mix("oxide", "charcoal", 0.25)
CONCRETE = common.mix("sandstone", "bone", 0.45)
CONCRETE_DARK = common.mix("sandstone", "charcoal", 0.3)
GRAVEL = common.mix("sandstone", "charcoal", 0.15)
GRAVEL_LIGHT = common.mix("sandstone", "bone", 0.25)

TAIL_TOP = (0.0, 3.0, 13.0)
HEAD_TOP = (0.0, 16.0, -11.0)
HALF_W = 1.1
DEPTH = 1.6


def g(x, y, z):
    return (x, -z, y)


def box(p, size, at, color, rot=(0, 0, 0)):
    return p.box(SLOT, (size[0], size[2], size[1]), loc=g(*at), rot=rot, color=color)


def beam(p, a, b, w, color, h=None):
    return p.beam(SLOT, g(*a), g(*b), w, h or w, color=color)


def lerp3(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def finish(p, origin=(0, 0, 0), parent=None):
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    return p.to_object(origin=g(*origin), parent=parent)


root = common.empty("WorksConveyorModel")

p = Part("Base")
n = 8
for side in (-1, 1):
    x = side * HALF_W
    top = [lerp3((x, TAIL_TOP[1] - 0.2, TAIL_TOP[2]), (x, HEAD_TOP[1] - 0.2, HEAD_TOP[2]), k / n) for k in range(n + 1)]
    bot = [(t[0], t[1] - DEPTH, t[2]) for t in top]
    for k in range(n):
        beam(p, top[k], top[k + 1], 0.22, PETROL)
        beam(p, bot[k], bot[k + 1], 0.22, PETROL)
        beam(p, top[k] if k % 2 else bot[k], bot[k + 1] if k % 2 else top[k + 1], 0.14, PETROL_DARK)
    for k in range(n + 1):
        beam(p, top[k], bot[k], 0.14, PETROL_DARK)
for k in range(n + 1):
    a = lerp3((-HALF_W, TAIL_TOP[1] - 0.2 - DEPTH, TAIL_TOP[2]), (-HALF_W, HEAD_TOP[1] - 0.2 - DEPTH, HEAD_TOP[2]), k / n)
    beam(p, a, (HALF_W, a[1], a[2]), 0.14, IRON)
for t in (0.3, 0.65):
    c = lerp3(TAIL_TOP, HEAD_TOP, t)
    yb = c[1] - 0.2 - DEPTH
    for side in (-1, 1):
        beam(p, (side * HALF_W, yb, c[2]), (side * (HALF_W + 2.2), 0.4, c[2]), 0.3, IRON)
        box(p, (1.2, 0.5, 1.2), (side * (HALF_W + 2.2), 0.25, c[2]), CONCRETE)
    beam(p, (-(HALF_W + 1.4), yb * 0.45, c[2]), (HALF_W + 1.4, yb * 0.45, c[2]), 0.16, IRON)
tz = TAIL_TOP[2]
box(p, (3.6, 1.4, 3.0), (0, 0.7, tz + 0.6), CONCRETE)
hop = [(-2.0, 0.0), (2.0, 0.0), (1.0, -1.6), (-1.0, -1.6)]
p.prism(SLOT, [(-2.2, 1.8), (2.2, 1.8), (1.1, 0.0), (-1.1, 0.0)], 2.6, matrix=common.mtx(g(0, 1.4, tz + 0.6), (math.pi / 2, 0, 0)), color=RUST)
box(p, (2.8, 0.25, 2.2), (0, 3.25, tz + 0.6), GRAVEL)
p.cyl(SLOT, 0.55, 0.55, 2.6, segs=10, loc=g(0, TAIL_TOP[1] - 0.6, tz), rot=(0, math.pi / 2, 0), color=IRON)
hz = HEAD_TOP[2]
for sx in (-1, 1):
    for sz in (-1, 1):
        beam(p, (sx * 1.8, 0.0, hz + sz * 1.6), (sx * 1.4, HEAD_TOP[1] - 1.2, hz + sz * 1.3), 0.3, PETROL_DARK)
        box(p, (1.0, 0.6, 1.0), (sx * 1.8, 0.3, hz + sz * 1.6), CONCRETE)
for y in (4.5, 9.0):
    for sz in (-1, 1):
        beam(p, (-1.7, y, hz + sz * 1.5), (1.7, y, hz + sz * 1.5), 0.16, IRON)
box(p, (3.6, 0.3, 3.4), (0, HEAD_TOP[1] - 1.1, hz), IRON)
box(p, (3.2, 2.4, 3.0), (0, HEAD_TOP[1] + 0.3, hz - 0.2), PETROL)
p.prism(SLOT, [(-1.9, 0.0), (1.9, 0.0), (0.0, 0.8)], 3.4, matrix=common.mtx(g(0, HEAD_TOP[1] + 1.5, hz - 0.2), (math.pi / 2, 0, 0)), color=RUST)
box(p, (1.0, 1.0, 1.6), (2.1, HEAD_TOP[1] - 0.3, hz), IRON)
p.cyl(SLOT, 0.3, 0.3, 0.6, segs=8, loc=g(2.1, HEAD_TOP[1] + 0.4, hz - 0.5), color=IRON)
chute = [(-0.9, 0.0), (0.9, 0.0), (0.6, -4.5), (-0.6, -4.5)]
p.prism(SLOT, chute, 1.2, matrix=common.mtx(g(0, HEAD_TOP[1] - 1.2, hz - 1.9), (math.pi / 2 - 0.35, 0, 0)), color=RUST)
finish(p, parent=root)

# The spoil heap: one rounded mound, no side steeper than 18 degrees, so a ball rolls over it and keeps its speed.
# HEAP is (x half-width, reach to the tower side, reach away from it, height). The toe stops 1.3 m
# short of the tower in the world, so a ball against the tower rests on the ground and is not
# wedged there by the slope. "HeapSolid" is the smooth hit shape work_machines.gd makes a convex hull of.
HEAP_Z = hz - 6.75
HEAP = (4.4, 4.15, 4.15, 1.15)
ROUND = 0.15
# The toe ring lies 0.2 under the floor, level with the cups parked below the belt.
TOE = 1.085


def heap_at(n, a, lift=0.0):
    ax, near, far, top = HEAP
    s, c = math.sin(a), math.cos(a)
    bz = near if c > 0.0 else far
    fall = (math.sqrt(n * n + ROUND * ROUND) - ROUND) / (math.sqrt(1.0 + ROUND * ROUND) - ROUND)
    return (ax * n * s, top * (1.0 - fall) + lift, HEAP_Z + bz * n * c)


def mound(p, slot, rings, segs, rise, tone):
    """Triangles over the heap; rise(n) is added to each point's height."""
    def vert(n, a):
        at = heap_at(n, a)
        return (p.bm.verts.new(g(at[0], at[1] + rise(n), at[2])), n)
    top = vert(0.0, 0.0)
    loops = [[vert(n, math.tau * (i + 0.5 * (k % 2)) / segs) for i in range(segs)] for k, n in enumerate(rings)]
    tris = [(top, loops[0][i], loops[0][(i + 1) % segs]) for i in range(segs)]
    for k in range(len(loops) - 1):
        lo, hi = loops[k], loops[k + 1]
        shift = k % 2
        for i in range(segs):
            j = (i + 1) % segs
            tris.append((lo[i], hi[(i + shift) % segs], lo[j]))
            tris.append((lo[j], hi[(i + shift) % segs], hi[(i + 1 + shift) % segs]))
    for tri in tris:
        face = p.bm.faces.new([v for v, _ in tri])
        face.normal_update()
        if face.normal.z < 0.0:
            face.normal_flip()
        height = max(0.0, 1.0 - sum(n for _, n in tri) / 3.0)
        p.paint([face], slot, tone(height))


rng = random.Random(23)
p = Part("Heap")
# The drawn lumps sit mostly under the hit shape, so a rolling ball does not sink into them.
mound(p, "gravel", [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1.0, TOE], 44,
      lambda n: rng.uniform(-0.11, 0.04) if n < TOE else rng.uniform(0.0, 0.04), lambda h: (rng.random(), h, 0.0, 1.0))
for i in range(70):
    # Coarse stones roll to the foot; a few lie on the flank, bedded nearly to their tops.
    n = rng.uniform(0.88, 1.05) if i < 52 else rng.uniform(0.3, 0.85)
    r = rng.uniform(0.13, 0.3) if i < 52 else rng.uniform(0.08, 0.15)
    at = heap_at(n, rng.uniform(0.0, math.tau))
    stone = p.ico("gravel", r, subdiv=1, loc=g(at[0], max(at[1] - r * 0.35, r * 0.84 - 0.19), at[2]),
                  scale=(1.0, rng.uniform(0.7, 1.1), 0.62), rot=(rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4), rng.uniform(0.0, math.tau)),
                  color=(rng.random(), max(0.0, 1.0 - n), 1.0, 1.0))
    p.jitter(stone, rng, r * 0.22)
# An open sheet: recalculating its normals could turn the whole mound inside out.
p.to_object(parent=root)

p = Part("HeapSolid")
mound(p, SLOT, [0.2, 0.4, 0.6, 0.8, 1.0, TOE], 24, lambda n: 0.0, lambda h: (1.0, 1.0, 1.0, 1.0))
p.to_object(parent=root)

for name, full in (("CupFull", True), ("CupEmpty", False)):
    p = Part(name)
    flip = 1.0 if full else -1.0
    box(p, (1.6, 0.12, 0.9), (0, -0.25 * flip, 0), RUST)
    for side in (-1, 1):
        box(p, (0.1, 0.55, 0.9), (side * 0.75, 0.0, 0), RUST)
    box(p, (1.6, 0.55, 0.1), (0, 0.0, 0.42), PETROL_DARK)
    box(p, (1.6, 0.4, 0.1), (0, -0.05 * flip, -0.42), PETROL_DARK)
    if full:
        p.cyl(SLOT, 0.62, 0.15, 0.45, segs=8, loc=g(0, 0.2, 0), color=GRAVEL_LIGHT)
    obj = finish(p, parent=root)
    # Seat parked cup mesh copies above the ground plane so they never hang below Base.
    # work_machines.gd hides CupFull/CupEmpty and copies only cup.mesh into its MultiMesh belt.
    obj.location = g(0.0, 0.11, 0.0)

bpy.context.view_layer.update()
tris = common.tri_total(root, skip=("HeapSolid",))
draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH" and o.name != "HeapSolid")
print("WORKS_CONVEYOR_BUDGET", tris, "T", draws, "D")
if tris > 6000 or draws > 4:
    raise SystemExit("works conveyor budget exceeded")
opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "works_conveyor.glb"))
