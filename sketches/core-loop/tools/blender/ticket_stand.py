"""The ticket stand in the Islands: a small desk with a lantern, a price board, and a great parasol set down behind
them on its edge like a shell, so that whoever comes sees its lit inside with the seller in the middle.

QUARRY=<folder of CC0 scans> blender -b -P ticket_stand.py -- <out glb> [texture size]
Writes <out>.glb and beside it <out>_{c,n,m}.png. One texture, one material `ticket_stand`.

Metres, on the ground under the middle of the desk: +Y toward the customer, +Z up, +X to the seller's right.
Nodes: Stand, Stamp (his bone moves it: tools/blender/pilots/brindle_moves.py), LampGlass, LampFlame, and the empty Lamp.
"""
import math
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "pilots"))

import bpy
import numpy as np

import bake
import body
import clay
import joinery
from clay import F, lay, length, noise, ramp, rot, srgb, v3

ARGS = sys.argv[sys.argv.index("--") + 1:]
OUT = ARGS[0]
SIZE = int(ARGS[1]) if len(ARGS) > 1 else 2048
STEM = os.path.splitext(OUT)[0]

# His clips are made for these: brindle_moves.py.
TOP, SEAT = 0.70, 0.36
STAMP_AT, PILE_AT, TIN_AT, INK_AT, STOOL_AT = (0.30, -0.08), (-0.24, -0.08), (-0.52, -0.04), (0.46, -0.06), (0.0, -0.74)
WIDE, DEEP = 1.50, 0.54

RADIUS, GORES, LEAN = 2.50, 12, 50.0  # the parasol: five metres across, tipped back until its edge is near the ground
HEART = v3((0.0, -0.68, 2.36))
DOME = 0.62

WOOD, DARKWOOD, PAINT, CLOTH, LINING, IRON, BRASS, BOARD, PAPER, TIN, FELT, GLASS, FLAME, ROPE = range(1, 15)
STAND, STAMP, LAMP, FIRE = range(4)
for o in list(bpy.data.objects):  # the start scene
    bpy.data.objects.remove(o)
b = joinery.Bench(STAND)
xy = lambda at, z: v3((at[0], at[1], z))

# ---------------------------------------------------------------- the desk

for i in range(3):  # three planed boards
    b.block((0, (i - 1) * DEEP / 3, TOP - 0.02), (WIDE, DEEP / 3 - 0.003, 0.04), WOOD, bevel=0.005, cell=0.25)
b.block((0, 0.215, 0.41), (1.30, 0.026, 0.50), PAINT, bevel=0.005, cell=0.3)
for sx in (1, -1):
    for sy in (1, -1):
        b.block((sx * 0.62, sy * 0.19, (TOP - 0.05) / 2), (0.06, 0.06, TOP - 0.03), DARKWOOD)
    b.block((sx * 0.62, 0, 0.16), (0.034, 0.36, 0.05), DARKWOOD)
b.block((0, -0.19, TOP - 0.07), (1.22, 0.024, 0.06), DARKWOOD)
b.lathe(xy(STOOL_AT, SEAT - 0.04), (0, 0, 1), [(0.0, 0.0), (0.19, 0.0), (0.20, 0.010), (0.20, 0.032), (0.19, 0.040), (0.0, 0.040)], 22, WOOD)
for a in (90, 210, 330):
    way = v3((math.cos(math.radians(a)), math.sin(math.radians(a)), 0))
    b.tube([xy(STOOL_AT, 0) + way * 0.18, xy(STOOL_AT, SEAT - 0.03) + way * 0.11], 0.021, 8, DARKWOOD)

# What lies on it: ink pad, a pile of tickets under a weight, the cash tin.
b.block(xy(INK_AT, TOP + 0.011), (0.12, 0.088, 0.022), IRON, bevel=0.003)
b.block(xy(INK_AT, TOP + 0.024), (0.102, 0.070, 0.006), FELT, bevel=0.0)
for i in range(6):
    b.block(xy(PILE_AT, TOP + 0.003 + i * 0.006), (0.085, 0.125, 0.0055), PAPER, turn=rot(z=(i * 37 % 7) - 3.0), bevel=0.0)
b.block(xy(PILE_AT, TOP + 0.040), (0.048, 0.032, 0.010), BRASS, bevel=0.002)
b.block(xy(TIN_AT, TOP + 0.046), (0.22, 0.14, 0.092), TIN, bevel=0.005)
b.block(xy(TIN_AT, TOP + 0.103), (0.228, 0.148, 0.022), TIN, bevel=0.005)
b.block(xy(TIN_AT, TOP + 0.085) + v3((0, -0.076, 0)), (0.036, 0.008, 0.030), BRASS, bevel=0.002)
st = xy(STAMP_AT, TOP)
b.block(st + v3((0, 0, 0.008)), (0.068, 0.044, 0.016), DARKWOOD, STAMP, bevel=0.002)
b.lathe(st, (0, 0, 1), [(0.0, 0.016), (0.013, 0.016), (0.011, 0.034), (0.021, 0.066), (0.023, 0.090), (0.016, 0.106), (0.0, 0.110)], 16, WOOD, STAMP)
# The lantern stands on the side the ball goes by, at the front edge: it lights his face from below and hides none of it.
LIGHT = v3((0.655, 0.12, TOP + 0.165))
b.lantern(LIGHT, IRON, GLASS, FLAME, LAMP, FIRE)

# ---------------------------------------------------------------- the price board, on the side away from the road

BD = v3((-1.42, 0.10, 0))
tip = rot(z=-6) @ rot(x=9)
bd = lambda x, y, z: BD + tip @ v3((x, y, z))
BW, BH, BZ = 0.80, 1.06, 0.92
b.block(bd(0, 0, BZ), (BW - 0.05, 0.022, BH - 0.05), BOARD, turn=tip, bevel=0.0, cell=0.3)
for s in (1, -1):
    b.block(bd(s * BW / 2, 0.0, 0.76), (0.055, 0.045, 1.56), DARKWOOD, turn=tip)
    b.block(bd(0, 0, BZ + s * BH / 2), (BW, 0.045, 0.055), DARKWOOD, turn=tip)
    b.tube([bd(s * 0.34, -0.02, 1.40), BD + v3((s * 0.34, -0.62, 0.0))], 0.021, 8, DARKWOOD)

# ---------------------------------------------------------------- the parasol

T = math.radians(LEAN)
axis = v3((0, -math.sin(T), math.cos(T)))
side, high = v3((1, 0, 0)), v3((0, math.cos(T), math.sin(T)))  # in the plane of its edge: to his right, and up the slope
STEP = math.tau / GORES


def shell(r, a, inside=0.0):
    """A point of the cloth: drawn straight from rib to rib, its hem cut in a bow between them."""
    k = (a / STEP + 0.5) % 1.0 - 0.5  # 0 in the middle of a gore, +-0.5 on its ribs; the lowest gore has its middle at the bottom
    flat = math.cos(STEP / 2) / math.cos(k * STEP)
    slack = (1 - (2 * k) ** 2)
    rr = r * RADIUS * (1 + (flat - 1) * r) * (1 - 0.035 * slack * r ** 6)
    h = DOME * (1 - r ** 2 * 0.72 - r ** 5 * 0.28) - 0.045 * slack * math.sin(math.pi * min(r, 1.0)) - inside
    return HEART + side * rr * math.sin(a) - high * rr * math.cos(a) + axis * h


RINGS = [0.03, 0.14, 0.28, 0.42, 0.56, 0.69, 0.81, 0.91, 1.0]
ACROSS = 6
for g in range(GORES):
    for inside, part in ((0.0, CLOTH), (0.010, LINING)):
        rows = [shell(r, (g - 0.5 + j / ACROSS) * STEP, inside) for r in RINGS for j in range(ACROSS + 1)]
        ob = body.obj("gore", rows, [f if inside else f[::-1] for f in body.net((len(RINGS), ACROSS + 1))])
        want = -axis if inside else axis
        if sum(float(np.dot(v3(f.normal), want)) for f in ob.data.polygons) < 0:
            ob.data.flip_normals()
        b.keep(ob, part)
    hem = [shell(1.0, (g - 0.5 + j / ACROSS) * STEP, 0.005) for j in range(ACROSS + 1)]
    b.tube(hem, 0.011, 6, PAINT, cap=False)
runner = HEART + axis * (DOME - 0.80)
for g in range(GORES):
    a = (g - 0.5) * STEP
    b.tube([shell(r, a, 0.026) for r in (0.03, 0.28, 0.56, 0.81, 0.985)], 0.013, 6, WOOD)
    b.tube([runner, shell(0.46, a, 0.030)], 0.009, 5, WOOD)
b.tube([runner - axis * 0.16, HEART + axis * (DOME + 0.10)], 0.030, 12, WOOD)
b.lathe(runner - axis * 0.05, axis, [(0.0, 0.0), (0.05, 0.0), (0.055, 0.02), (0.055, 0.08), (0.05, 0.10), (0.0, 0.10)], 14, BRASS)
b.lathe(HEART + axis * (DOME - 0.02), axis, [(0.0, 0.0), (0.10, 0.0), (0.06, 0.05), (0.035, 0.09), (0.035, 0.16), (0.0, 0.18)], 14, BRASS)
# Behind it a leaning post holds it by its point, and two ropes keep the wind from taking it.
peak = HEART + axis * (DOME + 0.09)
foot = v3((0.0, -3.05, 0.0))
b.tube([foot, peak + (peak - foot) * 0.05], 0.036, 10, DARKWOOD)
b.block(foot + v3((0, 0, 0.05)), (0.40, 0.40, 0.14), IRON, bevel=0.02)
for s in (1, -1):
    start = shell(0.985, math.pi - s * 2.5 * STEP, 0.0)
    peg = v3((s * 2.55, -3.10, 0.0))
    b.tube([start, (start + peg) / 2 + v3((0, 0, -0.05)), peg + v3((0, 0, 0.10))], 0.011, 5, ROPE)
    b.tube([peg + v3((-s * 0.05, 0.05, 0.18)), peg + v3((s * 0.02, -0.02, -0.05))], 0.020, 7, DARKWOOD)

# ---------------------------------------------------------------- light and paint

ALL = b.one()
part = joinery.faces(ALL, "part")
mid = np.empty(len(part) * 3, F)
ALL.data.polygons.foreach_get("center", mid)
mid = mid.reshape(-1, 3)
big = np.ones(len(part), F)
big[part == CLOTH] = 0.30
big[part == LINING] = 0.42
big[(part == BOARD) | (part == PAINT)] = 1.3
big[(np.abs(mid[:, 0]) < 0.8) & (np.abs(mid[:, 1]) < 0.3) & (mid[:, 2] > TOP - 0.03)] = 2.2  # what he works with
ALL.data.attributes.new("big", "FLOAT", "FACE").data.foreach_set("value", big)
body.unwrap(ALL, 0.002, 60, "big")
vp, vn = clay.points(ALL.data), clay.normals(ALL.data)
near_ao, far_ao = clay.shade([ALL], vp, vn, 24, 0.30), clay.shade([ALL], vp, vn, 24, 1.2)
print("STAND shaded", len(vp))

sheet = bake.Sheet(ALL, SIZE, "part")
p, n = sheet.p, sheet.n
S = lambda *ks: np.isin(sheet.tag, ks)
ao = sheet.vertex(near_ao * 0.6 + far_ao * 0.4)
ao = np.where(S(LINING, CLOTH), 0.55 + 0.45 * ao, ao)
flat = lambda h: np.tile(srgb(h), (len(p), 1)).astype(F)
grime = noise(p, 0.50) * 0.5 + noise(p, 0.16) * 0.3 + noise(p, 0.05) * 0.2
fine = noise(p, 0.022)
col, rgh, met = np.zeros_like(p), np.full(len(p), 0.85, F), np.zeros(len(p), F)


def paint(ks, colour, rough, metal=0.0):
    k_ = S(*ks)
    col[k_] = colour[k_]
    rgh[k_] = rough[k_] if isinstance(rough, np.ndarray) else rough
    met[k_] = metal[k_] if isinstance(metal, np.ndarray) else metal


# Planed wood: long quiet streaks along the board, hardly lighter or darker than the board itself.
streak = noise(p * v3((0.06, 1, 1)), 0.012) * 0.6 + noise(p * v3((0.10, 1, 1)), 0.035) * 0.4
worn = ramp(grime, 0.50, 0.75) * 0.35
paint((WOOD,), lay(flat("7a5636") * (0.92 + 0.16 * streak)[:, None], srgb("94704a"), worn), 0.66)
paint((DARKWOOD,), flat("4c3524") * (0.90 + 0.20 * noise(p * v3((1, 1, 0.08)), 0.02))[:, None], 0.74)
flakes = ramp(noise(p, 0.05) * 0.6 + fine * 0.4, 0.68, 0.74)
paint((IRON,), lay(flat("35322f"), srgb("6a4028"), ramp(grime + (fine - 0.5) * 0.4, 0.5, 0.7) * 0.6), 0.60 + 0.2 * grime, 0.45)
paint((BRASS,), lay(flat("a9803a"), srgb("4f4a2c"), ramp(fine * 0.6 + grime * 0.4, 0.5, 0.7) * 0.5), 0.34 + 0.2 * fine, 0.9)
paint((TIN,), lay(flat("3d6470") * (0.9 + 0.2 * grime)[:, None], srgb("8a7458"), flakes * 0.7), 0.42)
paint((FELT,), flat("16182a"), 0.95)
paint((GLASS,), flat("ffcf8a"), 0.15)
paint((FLAME,), lay(flat("ff8a2a"), srgb("ffd27a"), ramp(p[:, 2], LIGHT[2] + 0.02, LIGHT[2] - 0.045)), 0.9)
paint((ROPE,), flat("a08a62") * (0.8 + 0.4 * fine)[:, None], 0.95)
paint((PAPER,), flat("eadfc2") * (0.92 + 0.10 * fine)[:, None], 0.9)

# Sailcloth in two colours, gore by gore, with a sewn seam on every rib and a paler, cleaner inside.
q = p - HEART
around = np.arctan2(q @ side, -(q @ high))
out_ = np.hypot(q @ side, q @ high) / RADIUS
gore = np.round(around / STEP)
seam = ramp(np.abs(np.abs(around / STEP - gore) - 0.5) * STEP * out_ * RADIUS, 0.022, 0.014)
red = np.mod(gore, 2) > 0.5
weave = 0.94 + 0.12 * noise(p, 0.007)
stain = ramp(grime, 0.50, 0.80)
cloth = np.where(red[:, None], srgb("9c4231"), srgb("dccfb0")) * weave[:, None]
paint((CLOTH,), lay(lay(cloth, srgb("7d6a50"), stain * 0.35), cloth * 0.72, seam * 0.8), 0.93)
lining = np.where(red[:, None], srgb("b65a40"), srgb("f0e4c6")) * weave[:, None]
paint((LINING,), lay(lay(lining, srgb("a88c63"), stain * 0.22), lining * 0.78, seam * 0.7), 0.93)


def box(x, z, cx, cz, hx, hz, soft=0.002):
    return ramp(np.maximum(np.abs(x - cx) - hx, np.abs(z - cz) - hz), soft, -soft)


def disc(x, z, cx, cz, r, soft=0.002):
    return ramp(np.hypot(x - cx, z - cz) - r, soft, -soft)


def ticket(x, z, cx, cz, hx, hz):
    """A ticket: its ends bitten out, a torn line of holes across it, a round stamp on the bigger part."""
    paper = box(x, z, cx, cz, hx, hz) * (1 - disc(x, z, cx - hx, cz, hz * 0.36)) * (1 - disc(x, z, cx + hx, cz, hz * 0.36))
    holes = box(x, z, cx + hx * 0.42, cz, hz * 0.045, hz) * (np.mod((z - cz) / hz * 4 + 0.25, 1.0) < 0.55)
    mark = np.maximum(disc(x, z, cx - hx * 0.22, cz, hz * 0.60) - disc(x, z, cx - hx * 0.22, cz, hz * 0.48), disc(x, z, cx - hx * 0.22, cz, hz * 0.27))
    return paper, np.clip(holes + mark, 0, 1)


# The front of the desk: a ticket as long as an arm, for whoever cannot read at that speed.
base = lay(flat("28474c") * (0.88 + 0.24 * grime)[:, None], srgb("8a7458"), flakes * 0.6)
front = (n[:, 1] > 0.7) & (np.abs(p[:, 0]) < 0.66) & (p[:, 2] < 0.67) & (p[:, 1] > 0.2) & (p[:, 1] < 0.24)
paper, ink = ticket(p[:, 0], p[:, 2], 0.0, 0.42, 0.46, 0.185)
base = lay(lay(base, srgb("eadfc2"), paper * front), srgb("9c4231"), paper * ink * front)
paint((PAINT,), base, 0.62)
# The price board: four tickets, each with what it costs beside it in coins.
bp = (p - BD) @ tip
bx, bz = -bp[:, 0], bp[:, 2]  # as the customer reads it, left to right
face = (n @ tip)[:, 1] > 0.7
tone = flat("1d2a3a") * (0.9 + 0.2 * grime)[:, None]
edge = box(bx, bz, 0, BZ, BW / 2 - 0.055, BH / 2 - 0.055) - box(bx, bz, 0, BZ, BW / 2 - 0.067, BH / 2 - 0.067)
tone = lay(tone, srgb("cfc4a6"), edge * face)
for i, shade_ in enumerate(("eadfc2", "9fb7b0", "d9a441", "b65a40")):
    z_ = BZ + 0.33 - i * 0.22
    paper, ink = ticket(bx, bz, -0.17, z_, 0.135, 0.066)
    tone = lay(lay(tone, srgb(shade_), paper * face), srgb("1d2a3a"), paper * ink * face)
    for c in range(i + 1):
        tone = lay(tone, srgb("d9a441"), disc(bx, bz, 0.05 + c * 0.078, z_, 0.030) * face)
paint((BOARD,), tone, 0.8)
col *= np.where(S(FLAME, GLASS), 1.0, 0.45 + 0.55 * ao)[:, None]


def height(q_, m):
    tag, h = sheet.tag, np.zeros(len(q_), F)
    k_ = np.isin(tag, (WOOD, DARKWOOD))
    h[k_] = noise(q_[k_] * v3((0.08, 1, 1)), 0.014) * 0.0009
    k_ = np.isin(tag, (CLOTH, LINING))
    h[k_] = noise(q_[k_], 0.30) * 0.020 + noise(q_[k_], 0.007) * 0.0012
    k_ = np.isin(tag, (IRON, PAINT, TIN))
    h[k_] = noise(q_[k_], 0.035) * 0.0012 + noise(q_[k_], 0.012) * 0.0004
    return h


bake.save(sheet.image(col), STEM + "_c.png", True)
bake.save(sheet.image(np.stack([ao, rgh, met], 1), 0.0), STEM + "_m.png")
bake.save(sheet.image(sheet.bend(height, 0.0022), 0.5), STEM + "_n.png")
print("STAND painted")

body.slot(ALL, "ticket_stand")
joinery.split(ALL, {STAND: "Stand", STAMP: "Stamp", LAMP: "LampGlass", FIRE: "LampFlame"}, {STAMP: (st, None)})
joinery.empty("Lamp", LIGHT)
body.export(OUT)
