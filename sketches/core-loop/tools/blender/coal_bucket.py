"""Brindle's bucket of coal in the Kilns, a few of the coals alive, and the heap he fills it from with the shovel in it.

QUARRY=<folder of CC0 scans> blender -b -P coal_bucket.py -- <out glb> [texture size]
Writes <out>.glb and beside it <out>_{c,n,m}.png. One texture, one material `coal_bucket`.

Metres, +Z up. The bucket stands on the origin, its handle across him (X). The heap stands on an origin of its own.
Nodes: Bucket (his bone moves it: tools/blender/pilots/brindle_moves.py) with LampFlame and the empty Lamp in it, and Heap.
"""
import math
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "pilots"))

import bmesh
import bpy
import numpy as np

import bake
import body
import clay
import joinery
from clay import F, lay, noise, ramp, rot, srgb, v3

ARGS = sys.argv[sys.argv.index("--") + 1:]
OUT = ARGS[0]
SIZE = int(ARGS[1]) if len(ARGS) > 1 else 1024
STEM = os.path.splitext(OUT)[0]

HANDLE = 0.44  # brindle_moves.HANDLE: where his paws close round the bail
RIM, FOOT, TALL = 0.165, 0.120, 0.285
AWAY = v3((2.0, 0, 0))  # the heap, clear of the bucket while the shade is baked
ZINC, BAND, WOOD, COAL, EMBER, IRON = range(1, 7)
BUCKET, FIRE, HEAP = range(3)
for o in list(bpy.data.objects):  # the start scene
    bpy.data.objects.remove(o)
b = joinery.Bench(BUCKET)
chance = np.random.default_rng(7)


def lump(at, size, part, node, corners=13):
    """A broken piece of coal: flat faces, sharp edges."""
    p = chance.normal(size=(corners, 3))
    p *= (chance.uniform(0.8, 1.05, corners) / np.linalg.norm(p, axis=1))[:, None]
    p = p * chance.uniform(0.75, 1.15, 3) * size + v3(at)
    bm = bmesh.new()
    for q in p:
        bm.verts.new([float(x) for x in q])
    inside = bmesh.ops.convex_hull(bm, input=bm.verts[:])["geom_interior"]
    bmesh.ops.delete(bm, geom=[v for v in inside if isinstance(v, bmesh.types.BMVert)], context="VERTS")
    me = bpy.data.meshes.new("lump")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("lump", me)
    bpy.context.scene.collection.objects.link(ob)
    b.keep(ob, part, node)


# ---------------------------------------------------------------- the bucket

up = (0, 0, 1)
b.lathe((0, 0, 0), up, [(0.0, 0.012), (FOOT - 0.008, 0.012), (FOOT, 0.0), (FOOT + 0.004, 0.010), ((FOOT + RIM) / 2, TALL / 2), (RIM, TALL - 0.012), (RIM + 0.008, TALL - 0.006),
                        (RIM + 0.006, TALL), (RIM - 0.004, TALL - 0.004), ((FOOT + RIM) / 2 + 0.004, 0.15), (0.0, 0.15)], 28, ZINC)
for z in (0.050, 0.205):
    r = FOOT + (RIM - FOOT) * z / TALL
    b.lathe((0, 0, z), up, [(r + 0.001, -0.012), (r + 0.007, -0.010), (r + 0.009, 0.010), (r + 0.003, 0.012)], 28, BAND)
for s in (1, -1):
    b.block((s * (RIM + 0.006), 0, TALL - 0.030), (0.010, 0.046, 0.056), BAND, bevel=0.003)
bail = [((RIM + 0.012) * math.cos(a), 0, TALL - 0.022 + (HANDLE - TALL + 0.022) * math.sin(a) ** 0.7) for a in np.linspace(0.0, math.pi, 21)]
b.tube(bail, 0.0055, 7, IRON)
b.tube([(x, 0, HANDLE) for x in (-0.115, -0.04, 0.04, 0.115)], 0.013, 12, WOOD)  # both paws have room on the grip

# Coal to over the brim. Every third piece in the middle is alive.
for ring, (r, n) in enumerate(((0.0, 1), (0.062, 6), (0.115, 10))):
    for i in range(n):
        a = math.tau * (i / n + 0.13 * ring)
        alive = (ring < 2 and i % 2 == 0) or (ring == 2 and i % 5 == 0)
        lump((r * math.cos(a), r * math.sin(a), 0.318 - 0.052 * (r / 0.115) ** 2 + chance.uniform(-0.006, 0.006)), chance.uniform(0.036, 0.046), EMBER if alive else COAL, FIRE if alive else BUCKET)
b.lathe((0, 0, 0), up, [(0.0, 0.285), (0.10, 0.262), (0.150, 0.225)], 16, COAL)

# ---------------------------------------------------------------- the heap

WIDE, HIGH = 0.78, 0.46
mound = lambda r: HIGH * (1 - (r / WIDE) ** 1.4)
rows = [AWAY + v3((r * math.cos(a), r * math.sin(a), max(mound(r) - 0.05, -0.02))) for r in (0.02, 0.2, 0.4, 0.6, WIDE) for a in np.linspace(0, math.tau, 17)]
ground = body.obj("mound", rows, body.net((5, 17)))
if sum(f.normal[2] for f in ground.data.polygons) < 0:
    ground.data.flip_normals()
b.keep(ground, COAL, HEAP)
for i in range(140):
    r = WIDE * 1.04 * math.sqrt((i + 0.5) / 140)
    a = i * 2.39996
    size = chance.uniform(0.058, 0.102) * (1.0 - 0.25 * r / WIDE)
    lump(AWAY + v3((r * math.cos(a), r * math.sin(a), max(mound(min(r, WIDE)), 0.0) + size * 0.15)), size, COAL, HEAP, 9)
for x, y, size in ((0.98, 0.20, 0.050), (0.90, -0.38, 0.060), (-0.95, 0.30, 0.045), (0.30, 0.98, 0.055)):  # rolled away
    lump(AWAY + v3((x, y, size * 0.7)), size, COAL, HEAP, 9)
stuck, top = AWAY + v3((0.10, -0.12, 0.34)), AWAY + v3((0.44, -0.34, 1.22))
way = (top - stuck) / np.linalg.norm(top - stuck)
b.tube([stuck, top], 0.017, 10, WOOD, HEAP)
b.tube([top + v3((-0.05, -0.08, 0)), top + v3((0.05, 0.08, 0))], 0.017, 10, WOOD, HEAP)
b.lathe(stuck - way * 0.02, way, [(0.0, 0.0), (0.024, 0.0), (0.021, 0.16), (0.0, 0.16)], 12, IRON, HEAP)
level = np.cross(way, v3((0, 0, 1)))
level /= np.linalg.norm(level)
b.block(stuck - way * 0.10, (0.23, 0.012, 0.28), IRON, HEAP, turn=np.stack([level, np.cross(way, level), way], 1), bevel=0.004)

# ---------------------------------------------------------------- light and paint

ALL = b.one()
part, node = joinery.faces(ALL, "part"), joinery.faces(ALL, "node")
big = np.where(node == HEAP, 0.8, 2.4).astype(F)
big[(node == HEAP) & (part != COAL)] = 1.2
ALL.data.attributes.new("big", "FLOAT", "FACE").data.foreach_set("value", big)
body.unwrap(ALL, 0.003, 60, "big")
vp, vn = clay.points(ALL.data), clay.normals(ALL.data)
near_ao = clay.shade([ALL], vp, vn, 24, 0.14)

sheet = bake.Sheet(ALL, SIZE, "part")
p, n = sheet.p, sheet.n
S = lambda *ks: np.isin(sheet.tag, ks)
ao = sheet.vertex(near_ao)
flat = lambda h: np.tile(srgb(h), (len(p), 1)).astype(F)
grime = noise(p, 0.30) * 0.5 + noise(p, 0.10) * 0.3 + noise(p, 0.03) * 0.2
fine = noise(p, 0.012)
col, rgh, met = np.zeros_like(p), np.full(len(p), 0.85, F), np.zeros(len(p), F)


def paint(ks, colour, rough, metal=0.0):
    k_ = S(*ks)
    col[k_] = colour[k_]
    rgh[k_] = rough[k_] if isinstance(rough, np.ndarray) else rough
    met[k_] = metal


soot = ramp(grime, 0.45, 0.70)
paint((ZINC,), lay(flat("8d9695") * (0.86 + 0.28 * noise(p, 0.035))[:, None], srgb("3a3734"), soot * 0.55), 0.46 + 0.25 * grime, 0.55)
paint((BAND,), lay(flat("5f6462"), srgb("6a4028"), ramp(grime + (fine - 0.5) * 0.4, 0.5, 0.7) * 0.6), 0.55, 0.5)
paint((IRON,), lay(flat("3b3937"), srgb("6a4028"), ramp(grime + (fine - 0.5) * 0.4, 0.5, 0.7) * 0.6), 0.55, 0.5)
paint((WOOD,), flat("8a6540") * (0.85 + 0.30 * noise(p * v3((0.10, 1, 1)), 0.010))[:, None], 0.62)
# Coal is hardly ever black: its broken faces catch the sky, some brown, some blue.
face = noise(p, 0.075)
paint((COAL,), lay(flat("24252a"), srgb("4a4d57"), ramp(face, 0.50, 0.68) * 0.7) * (0.85 + 0.3 * fine)[:, None], 0.34 + 0.35 * noise(p, 0.05), 0.0)
crust = ramp(noise(p, 0.022) * 0.7 + fine * 0.3, 0.50, 0.62)
paint((EMBER,), lay(lay(flat("e85c10"), srgb("ff9a30"), ramp(noise(p, 0.05), 0.55, 0.70)), srgb("3a1408"), crust * 0.9), 0.9)
col *= np.where(S(EMBER), 1.0, 0.40 + 0.60 * ao)[:, None]


def height(q, m):
    tag, h = sheet.tag, np.zeros(len(q), F)
    k_ = np.isin(tag, (COAL, EMBER))
    h[k_] = noise(q[k_], 0.030) * 0.0030 + noise(q[k_], 0.009) * 0.0010
    k_ = np.isin(tag, (ZINC, BAND, IRON))
    h[k_] = noise(q[k_], 0.035) * 0.0010 + noise(q[k_], 0.012) * 0.0004
    k_ = tag == WOOD
    h[k_] = noise(q[k_] * v3((0.08, 1, 1)), 0.012) * 0.0008
    return h


bake.save(sheet.image(col), STEM + "_c.png", True)
bake.save(sheet.image(np.stack([ao, rgh, met], 1), 0.0), STEM + "_m.png")
bake.save(sheet.image(sheet.bend(height, 0.0014), 0.5), STEM + "_n.png")

body.slot(ALL, "coal_bucket")
joinery.split(ALL, {BUCKET: "Bucket", FIRE: "LampFlame", HEAP: "Heap"}, {HEAP: (AWAY, None)})
lamp = joinery.empty("Lamp", (0, 0, HANDLE - 0.02))
bucket = bpy.data.objects["Bucket"]
for ob in (lamp, bpy.data.objects["LampFlame"]):
    ob.parent = bucket
body.export(OUT)
print("COAL done")
