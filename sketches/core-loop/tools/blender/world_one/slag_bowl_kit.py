"""Slag Bowl crane & quench hydrant kit: riveted lattice column, truss jib with crab & hook, cast-iron hydrant.

blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/world_one/slag_bowl_kit.py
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
common.SLOTS["device_metal"] = {"vc": True, "rough": 0.62, "metal": 0.52}


def g(x, y, z):
    return (x, -z, y)


def box(p, size, at, color):
    return p.box("device_metal", (size[0], size[2], size[1]), loc=g(*at), color=color)


def cyl(p, r1, r2, h, y, color, segs=8):
    return p.cyl("device_metal", r1, r2, h, segs=segs, loc=g(0, y, 0), color=color)


def beam(p, a, b, w, color):
    return p.beam("device_metal", g(*a), g(*b), w, color=color)


def finish(p):
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    return p.to_object(parent=root)


root = common.empty("SlagBowlKit")
steel = "3a3e44"
steel_lt = "6c7278"
dark = "1f2226"
rust = "46423f"
warn = "c8ced2"
brass = "d2d6da"

# === CraneMast: riveted 4-leg foundry crane lattice column, cast baseplate, 2 m yellow warning band ===
H = 20.0
p = Part("CraneMast")
# Flanged cast-iron base casting + pedestal
cyl(p, 1.85, 1.75, 0.36, -H / 2 + 0.18, dark, segs=12)
cyl(p, 1.45, 1.32, 0.90, -H / 2 + 0.78, steel, segs=8)
for k in range(8):
    a = math.tau * k / 8
    p.cyl("device_metal", 0.11, 0.11, 0.22, segs=6, loc=g(1.62 * math.cos(a), -H / 2 + 0.44, 1.62 * math.sin(a)), color=steel_lt)

# 4 heavy corner angle legs (slightly tapered inward to top)
def leg_pt(corner, y):
    t = (y + H / 2) / H
    spread = 0.88 - 0.18 * t
    sx = -1 if corner in (0, 3) else 1
    sz = -1 if corner in (0, 1) else 1
    return (sx * spread, y, sz * spread)

for c in range(4):
    beam(p, leg_pt(c, -H / 2 + 1.0), leg_pt(c, H / 2 - 0.2), 0.26, steel)

# Cross battens & alternating diagonal X-bracing (clean low-poly silhouette)
levels = [-H / 2 + 2.0, -H / 2 + 5.2, -H / 2 + 8.4, -H / 2 + 11.6, -H / 2 + 14.8, -H / 2 + 18.0, H / 2 - 0.25]
for i in range(len(levels) - 1):
    y0, y1 = levels[i], levels[i + 1]
    band_col = warn if i == 0 else steel_lt
    for c in range(4):
        nc = (c + 1) % 4
        beam(p, leg_pt(c, y0), leg_pt(nc, y0), 0.18 if i != 0 else 0.34, band_col)
        beam(p, leg_pt(c, y0), leg_pt(nc, y1), 0.11, dark)
# Top cap plate + collar
box(p, (1.9, 0.34, 1.9), (0, H / 2 - 0.17, 0), dark)
# One worn LIGHT safety band right at ball height so players never miss a mast against the floor or wall!
cyl(p, 1.38, 1.36, 1.35, -H / 2 + 1.85, warn, segs=8)
# Minimal side rail ladder
for x in (-0.30, 0.30):
    beam(p, (x, -H / 2 + 1.2, 1.06), (x, H / 2 - 0.8, 0.84), 0.06, dark)
finish(p)

# === CraneBoom: riveted steel truss jib with crab trolley, hook, and ladle chain ===
L = 8.4
p = Part("CraneBoom")
box(p, (L, 0.16, 0.90), (0, 0.36, 0), steel)
box(p, (L, 0.16, 0.90), (0, -0.36, 0), steel)
for x in (-3.6, -1.8, 0.0, 1.8, 3.6):
    box(p, (0.20, 0.62, 0.86), (x, 0, 0), dark)
for x0, x1 in ((-3.6, -1.8), (-1.8, 0.0), (0.0, 1.8), (1.8, 3.6)):
    beam(p, (x0, -0.32, 0.42), (x1, 0.32, 0.42), 0.10, steel_lt)
    beam(p, (x0, -0.32, -0.42), (x1, 0.32, -0.42), 0.10, steel_lt)
# Travelling crab trolley + sheave wheel + hook + chain at +2.6 m (well above head height)
for side in (-1.0, 1.0):
    cx = side * 2.8
    box(p, (1.1, 0.46, 1.15), (cx, 0.08, 0), dark)
    p.cyl("device_metal", 0.34, 0.34, 0.16, segs=8, loc=g(cx, -0.52, 0), rot=(math.pi / 2, 0, 0), color=brass)
    beam(p, (cx, -0.65, 0), (cx, -2.6, 0), 0.07, steel_lt)
    # Forged hook block + J-curve
    box(p, (0.42, 0.48, 0.28), (cx, -2.7, 0), warn)
    beam(p, (cx, -2.92, 0), (cx + 0.22, -3.35, 0), 0.12, dark)
    beam(p, (cx + 0.22, -3.35, 0), (cx - 0.18, -3.45, 0), 0.12, dark)
finish(p)

# === VentNozzle: cast-iron foundry hydrant with bright light-catching handwheel & small dripping feed pipe ===
p = Part("VentNozzle")
# Base flange + bolts
cyl(p, 1.12, 1.12, 0.22, -1.39, dark, segs=10)
cyl(p, 0.72, 0.64, 2.0, -0.30, rust, segs=10)
# Bolted flange ring + side discharge elbow
cyl(p, 0.86, 0.86, 0.22, 0.55, dark, segs=10)
box(p, (0.72, 0.42, 0.52), (0.68, 0.12, 0), dark)
# Small gooseneck dripping pipe curving forward over the front edge of the grate
beam(p, (0.0, 0.62, -0.55), (0.0, 0.85, -1.35), 0.20, steel_lt)
beam(p, (0.0, 0.85, -1.35), (0.0, 0.25, -1.48), 0.18, steel_lt)
cyl(p, 0.24, 0.24, 0.62, 0.96, steel, segs=8)
# Larger bright-steel spoked handwheel on top that catches raking light instantly
p.ring("device_metal", 0.58, 0.72, 0.12, segs=12, loc=g(0, 1.22, 0), color=brass)
for k in range(4):
    a = k * math.pi / 2.0
    beam(p, (math.cos(a) * 0.62, 1.22, math.sin(a) * 0.62), (0, 1.22, 0), 0.09, brass)
finish(p)

bpy.context.view_layer.update()
tris = common.tri_total(root)
draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
print("SLAG_BOWL_KIT_BUDGET", tris, "T", draws, "D")
if tris > 4000 or draws > 3:
    raise SystemExit(f"slag bowl kit budget exceeded: {tris} T, {draws} D")
opts = common.args()
common.export(root, opts["out"] or os.path.join(common.MODELS, "world_one", "slag_bowl_kit.glb"))
