"""Three temporary radio workshops. One wall rack and one machine per discovery."""
import math
import os
import sys

import bmesh
import bpy

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import common
from common import Part

common.reset()
SLOT = "device_metal"
common.SLOTS[SLOT] = {"vc": True, "rough": 0.68, "metal": 0.28}
root = common.empty("WireRooms")
FRONT = (math.pi / 2, 0, 0)
IRON = "202525"
ENAMEL = "206469"
EDGE = "80948b"
WOOD = "965432"
GOLD = "ffc061"
CORD = "eb5529"


def pt(x, y, z):
    return x, -z, y


def block(size, xyz, paint):
    w, h, d = size
    p.box(SLOT, (w, d, h), loc=pt(*xyz), color=paint)


def tube(a, b, r, paint, r2=None, n=8):
    p.rod(SLOT, pt(*a), pt(*b), r, segs=n, r2=r2, color=paint)


def wire(points, r, paint):
    for a, b in zip(points, points[1:]):
        tube(a, b, r, paint, n=5)


def disk(x, y, z, r, d, paint, n=10):
    p.cyl(SLOT, r, r, d, segs=n, loc=pt(x, y, z), rot=FRONT, color=paint)


def finish():
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(parent=root)


# Set the top at elbow height above a rolling ball. The deep toe kick sinks into sloping ground.
p = Part("WireRack")
block((11.89, 4.3, 1.68), (0, -0.1, 0.88), IRON)
block((11.92, 3.68, 0.2), (0, 3.97, 0.23), "253c3e")
for i in range(6):
    x = -4.9 + 1.96 * i
    for y in (0.48, 1.44):
        block((1.88, 0.89, 0.2), (x, y, 1.77), ENAMEL if i != 1 or y < 1 else WOOD)
        block((0.8, 0.16, 0.12), (x, y + 0.15, 1.92), "brass")
        block((0.65, 0.12, 0.02), (x, y - 0.11, 1.88), "bone")
    block((0.09, 3.5, 0.08), (x - 0.96, 3.98, 0.36), EDGE)
block((11.97, 0.21, 2.05), (0, 2.015, 1.03), WOOD)
block((11.96, 0.06, 2.07), (0, 2.1, 1.04), "copper")
block((11.94, 0.24, 1.42), (0, 5.68, 0.84), ENAMEL)
for s in (-1, 1):
    x = s * 5.66
    block((0.35, 3.55, 0.45), (x, 3.93, 0.52), IRON)
    for y in (2.47, 5.3):
        block((0.44, 0.29, 0.54), (x, y, 0.57), "brass")
        disk(x, y, 0.86, 0.1, 0.05, IRON, 6)
    block((3.38, 0.16, 0.41), (s * 2.64, 5.49, 1.29), "ffe4a3")
    for k in (-1, 1):
        block((0.17, 0.25, 0.49), (s * 2.64 + k * 1.67, 5.52, 1.29), IRON)
    for i in range(3):
        block((0.28, 0.78, 0.12), (s * 5.14, 2.75 + i * 0.95, 0.45), "copper")
finish()

# Chip-pot kettle, bent spout, a spliced orange extension and a battered sticker laptop.
p = Part("Kettle")
x = -3.04
for y, a, b, h, color in [(2.13, 0.83, 0.96, 0.17, IRON), (2.3, 0.96, 1.01, 0.69, CORD),
                           (2.99, 1.01, 0.74, 0.43, "copper"), (3.42, 0.79, 0.7, 0.11, GOLD),
                           (3.53, 0.7, 0.25, 0.16, CORD), (3.69, 0.17, 0.19, 0.16, IRON)]:
    tube((x, y, 1.15), (x, y + h, 1.15), a, color, b, 14)
tube((-3.76, 2.67, 1.15), (-4.34, 3.01, 1.15), 0.42, CORD, 0.24)
tube((-4.34, 3.01, 1.15), (-4.76, 3.77, 1.15), 0.24, "copper", 0.16)
tube((-4.76, 3.77, 1.15), (-4.89, 3.94, 1.15), 0.16, GOLD, 0.24)
for sign in (-1, 1):
    wire([(x + sign * 0.95, 2.99, 1.18), (x + sign, 4.04, 1.18),
          (x + sign * 0.6, 4.54, 1.18), (x + sign * 0.32, 4.61, 1.18)], 0.10, IRON)
tube((x - 0.56, 4.58, 1.18), (x + 0.56, 4.58, 1.18), 0.17, WOOD)
disk(x, 2.71, 2.14, 0.26, 0.09, "bone")
disk(x, 2.71, 2.20, 0.14, 0.06, IRON)
block((2.26, 0.14, 1.46), (-0.23, 2.22, 1.28), IRON)
block((2.28, 1.59, 0.19), (-0.23, 3.07, 0.74), EDGE)
block((2.02, 1.32, 0.14), (-0.23, 3.08, 0.86), "112d38")
for i, width in enumerate([1.0, 0.59, 0.86, 1.27, 0.34]):
    block((width, 0.07, 0.035), (-1.06 + width / 2, 3.5 - 0.19 * i, 0.95), "mint")
for x, y, r, color in [(0.52, 3.51, 0.21, CORD), (-1.26, 2.64, 0.15, GOLD), (0.7, 2.61, 0.13, "ice")]:
    disk(x, y, 0.98, r, 0.06, color, 6)
wire([(0.85, 2.31, 1.41), (1.04, 2.19, 2.11), (1.39, 1.34, 2.19),
      (2.13, 1.03, 2.19), (2.96, 1.26, 2.19), (3.71, 2.19, 2.04)], 0.067, CORD)
tube((1.99, 1.09, 2.19), (2.28, 1.06, 2.19), 0.128, "bone")
finish()

# A salvaged plugboard drives the two brass flyweights on a governor.
p = Part("Switchboard")
block((4.98, 2.94, 0.52), (-2.4, 3.65, 0.86), "brass")
block((4.75, 2.68, 0.29), (-2.4, 3.65, 1.23), "12282c")
for j in range(4):
    x = -4.1 + 1.12 * j
    block((0.82, 0.28, 0.04), (x, 4.66, 1.41), "bone")
    for y in (2.86, 3.89):
        disk(x, y, 1.46, 0.29, 0.13, "copper", 8)
        disk(x, y, 1.55, 0.18, 0.09, IRON, 8)
for j, (a, b, color) in enumerate([(-4.1, -1.86, CORD), (-0.74, -2.98, "mint")]):
    z = 1.84 + j * 0.14
    wire([(a, 3.89, 1.49), (a, 3.89, z), (a, 2.59, z), (a + 0.49, 2.27, z),
          (b - 0.22, 2.31, z), (b, 2.86, z), (b, 2.86, 1.52)], 0.085, color)
tube((2.62, 2.13, 1.25), (2.62, 2.54, 1.25), 1.15, WOOD, 0.85)
tube((2.62, 2.54, 1.25), (2.62, 4.91, 1.25), 0.24, "brass")
for y in (2.75, 4.94):
    tube((2.62, y - 0.09, 1.25), (2.62, y + 0.09, 1.25), 0.44, GOLD)
for s in (-1, 1):
    x = 2.62 + s * 1.44
    wire([(2.62, 4.88, 1.25), (x, 3.48, 1.25), (2.62, 2.71, 1.25)], 0.12, "copper")
    p.uv(SLOT, 0.61, u=10, v=6, loc=pt(x, 3.48, 1.25), color=GOLD)
wire([(-1.86, 3.89, 1.53), (-1.86, 3.89, 2.12), (-1.02, 3.42, 2.18),
      (0.2, 3.09, 2.18), (1.54, 2.52, 1.42)], 0.069, GOLD)
finish()

# A wok turned skyward with a forked pickup feed, and two reels with uneven tape fill.
p = Part("Dish")
block((3.06, 0.51, 1.63), (-2.57, 2.4, 1.07), IRON)
tube((-2.57, 2.58, 1.12), (-2.57, 3.21, 1.12), 0.37, "brass")
axis = (-0.46, 0.74, 0.49)
def bowl(t):
    return (-2.48 + axis[0] * t, 2.81 + axis[1] * t, 0.86 + axis[2] * t)
tube(bowl(0), bowl(0.37), 0.38, "copper", 1.22, 16)
tube(bowl(0.37), bowl(0.94), 1.21, "bone", 1.92, 16)
tube(bowl(0.94), bowl(1.04), 1.98, GOLD, 2.0, 16)
tube(bowl(1.04), bowl(1.08), 1.83, "petrol", 1.73, 16)
for s in (-1, 1):
    tube((-2.99 + 1.41 * s, 3.57 + s * 0.85, 1.4), bowl(2.39), 0.065, "copper")
tube(bowl(2.24), bowl(2.6), 0.22, CORD)
block((4.92, 2.88, 0.56), (2.62, 3.57, 0.76), ENAMEL)
block((4.73, 0.45, 0.41), (2.62, 2.47, 1.12), IRON)
for x, r in [(1.41, 0.86), (3.79, 0.55)]:
    disk(x, 3.83, 1.16, 1.04, 0.22, IRON, 16)
    disk(x, 3.83, 1.31, r, 0.19, "copper", 16)
    p.ring(SLOT, 0.84, 1.02, 0.1, segs=16, loc=pt(x, 3.83, 1.47), rot=FRONT, color="bone")
    for a in range(3):
        theta = a * math.tau / 3 + 0.3
        tube((x, 3.83, 1.47), (x + math.sin(theta) * 0.94, 3.83 + math.cos(theta) * 0.94, 1.47), 0.125, "bone")
    disk(x, 3.83, 1.53, 0.35, 0.12, "brass")
    disk(x, 3.83, 1.62, 0.14, 0.08, IRON, 6)
    block((1.03, 0.22, 0.23), (x, 2.47, 1.43), GOLD)
finish()

bpy.context.view_layer.update()
parts = [o for o in common.tree(root) if o.type == "MESH"]
tris = common.tri_total(root)
verts = sum(len(o.data.vertices) for o in parts)
draws = sum(len(o.data.materials) for o in parts)
print("ROOM_BUDGET", tris, "T", verts, "V", draws, "D", [(o.name, common.tris(o)) for o in parts])
if tris > 4200 or verts > 4200 or draws != 4:
    raise SystemExit("wire room kit budget exceeded")
common.export(root, common.args()["out"] or os.path.join(common.MODELS, "world_one", "wire_rooms.glb"))
