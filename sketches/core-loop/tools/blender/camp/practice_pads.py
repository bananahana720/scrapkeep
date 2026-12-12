"""Flush treadles for the training yard. Wheels, enamel and inset cast-metal marks."""
from math import cos, sin, tau
import os
import sys

import bmesh
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import common
from common import Part, mtx

common.reset()
SLOT = "device_metal"
common.SLOTS[SLOT] = {"vc": True, "rough": 0.7, "metal": 0.28}
root = common.empty("Treadles")
IRON = "222d31"
RUBBER = "352f29"
PAINT = "29484a"
TRIM = "c4854a"
GOLD = "ffc263"
IVORY = "ffe7b8"
BLUE = "43d7da"
RED = "ec5c36"


def finish(p):
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(parent=root)


def arc(p, lo, hi, z, paint, n=32, angles=(0, tau), depth=0.05):
    p.ring(SLOT, lo, hi, depth, segs=n, loc=(0, 0, z), arc=angles, color=paint)


def stamp(p, points, z, paint, height=0.05):
    p.prism(SLOT, points, height, matrix=mtx((0, 0, z)), color=paint, side_color=IRON, side_slot=SLOT)


def studs(p, count, radius, y, paint, r=0.11):
    for i in range(count):
        t = tau * (i + 0.5) / count
        p.cyl(SLOT, r, r * 0.8, 0.085, segs=6, loc=(radius * cos(t), radius * sin(t), y), color=paint)


rim = Part("Rim")
rim.cyl(SLOT, 4.09, 3.97, 0.15, segs=32, loc=(0, 0, -0.055), color=RUBBER)
rim.cyl(SLOT, 3.88, 3.8, 0.082, segs=32, loc=(0, 0, 0.015), color=IRON)
arc(rim, 3.35, 3.85, 0.046, TRIM)
arc(rim, 3.14, 3.23, 0.056, "b2b19a")
for i in range(8):
    t = tau * i / 8
    arc(rim, 3.38, 3.8, 0.075, PAINT if i % 2 else RUBBER, n=4, angles=(t + 0.023, t + tau / 8 - 0.023))
    for shift in (-0.08, 0.08):
        t1 = t + shift
        rim.box(SLOT, (0.28, 0.12, 0.07), loc=(3.58 * cos(t1), 3.58 * sin(t1), 0.083),
                rot=(0, 0, t1 + 0.25), color=GOLD)
studs(rim, 8, 3.6, 0.115, IVORY)
finish(rim)

# The moving disk carries one mark. Clay and paint are separate heights, never coplanar.
water = Part("Water")
arc(water, 2.85, 3.02, 0.093, BLUE)
for y in (-1.72, -0.46, 0.8):
    stamp(water, [(-1.66, y), (0, y + 0.75), (1.66, y), (1.66, y + 0.67),
                  (0, y + 1.44), (-1.66, y + 0.67)], 0.1, BLUE if y < 0 else IVORY)
for side in (-1, 1):
    for y in (-0.98, -0.22, 0.54):
        water.box(SLOT, (0.26, 0.46, 0.046), loc=(side * 2.11, y, 0.1), color=IVORY)
finish(water)

vault = Part("Lip")
for i in range(4):
    t = tau * i / 4
    arc(vault, 2.7, 3.02, 0.08, GOLD, 8, (t + 0.075, t + tau / 4 - 0.075))
for i in range(3):
    y = -2.06 + i * 0.63
    vault.box(SLOT, (1.4 + i * 0.46, 0.4, 0.06 + i * 0.042), loc=(0, y, 0.097 + i * 0.019), color=TRIM if i == 0 else GOLD)
stamp(vault, [(-2.12, -0.24), (0, 2.35), (2.12, -0.24), (0, 0.4)], 0.16, IVORY, 0.16)
finish(vault)

# Cast the half-shell once. Its mirror slides off the bull's eye when the latch opens.
jaw = Part("Jaw")
arc(jaw, 2.62, 2.99, 0.085, RED, 16, (-1.51, 1.51))
stamp(jaw, [(0.12, -2.24), (1.75, -0.58), (1.75, 1.52), (0.12, 1.96),
            (0.12, 0.79), (0.82, 0.3), (0.82, -0.34), (0.12, -0.97)], 0.13, IVORY, 0.11)
stamp(jaw, [(0.66, 0.86), (1.55, 0.33), (1.55, 1.27), (0.66, 1.48)], 0.205, RED)
finish(jaw)
core = Part("Core")
core.cyl(SLOT, 0.93, 0.84, 0.04, segs=12, loc=(0, 0, 0.082), color=RED)
arc(core, 0.4, 0.56, 0.112, IVORY, 12)
finish(core)

hot = Part("Heat")
arc(hot, 2.86, 3.02, 0.093, RED)
stamp(hot, [(0.04, 2.5), (1.53, 0.45), (1.8, -0.52), (1.35, -1.61), (0.4, -2.2),
            (-0.61, -2.15), (-1.63, -1.26), (-1.8, 0.21), (-1.13, 1.53),
            (-0.99, 0.18), (-0.46, 0.61)], 0.11, RED)
stamp(hot, [(0.18, 0.69), (0.92, -0.59), (0.61, -1.59), (-0.56, -1.56), (-0.86, -0.6)], 0.16, IVORY)
finish(hot)
cold = Part("Frost")
arc(cold, 2.85, 3.02, 0.093, BLUE)
for i in range(6):
    t = tau * i / 6
    cold.box(SLOT, (1.7, 0.31, 0.077), loc=(1.42 * cos(t), 1.42 * sin(t), 0.108), rot=(0, 0, t), color=IVORY)
    for side in (-1, 1):
        a = t + side * 0.242
        cold.box(SLOT, (0.87, 0.28, 0.068), loc=(1.71 * cos(a), 1.71 * sin(a), 0.106),
                 rot=(0, 0, t + side * 0.87), color=BLUE)
cold.cyl(SLOT, 0.83, 0.7, 0.13, segs=6, loc=(0, 0, 0.108), color=BLUE)
finish(cold)
parts = [o for o in common.tree(root) if o.type == "MESH"]
print("PAD_BUDGET", common.tri_total(root), sum(len(o.data.vertices) for o in parts),
      [(o.name, common.tris(o)) for o in parts])
assert len(parts) == 7 and all(len(o.data.materials) == 1 for o in parts)
common.export(root, common.args()["out"] or os.path.join(common.MODELS, "camp", "camp_treadles.glb"))
