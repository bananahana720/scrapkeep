"""salt_pan.glb: what stands and lies round a salt pan. All of it lies under 10 cm where a ball rolls, but for the sluice, which stands
in the bank.

CrustA, CrustB, CrustC   plates of salt that dried in layers, about 2 m wide, their long side along x. The water is at +z.
Sluice                   a wooden plug in its frame, for the low end of a pan. The water is at +z.
Rake                     a wooden salt rake that lies on the crust, its handle along x.
Heap                     raked salt, in a low cone.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402,F401  (brings bmesh and mathutils)
import _kilns_common as kc  # noqa: E402
import _glass_common as gc  # noqa: E402


def layer(b, dice, at, wide, deep, low, high, sides=11):
    phase = dice.uniform(0.0, math.tau)
    rim = []
    for k in range(sides):
        a = -math.tau * k / sides + dice.uniform(-0.12, 0.12)
        r = 1.0 + 0.16 * math.sin(2.0 * a + phase) + dice.uniform(-0.12, 0.12)
        # Straight where it ran along the shore, not a round cake.
        x, z = math.cos(a), math.sin(a)
        box = 1.0 / max(abs(x), abs(z)) ** 0.55
        rim.append((at[0] + x * r * box * wide * 0.5, at[1] + z * r * box * deep * 0.5, dice.uniform(-0.012, 0.012)))
    def lay(share, y, lift):
        return [(at[0] + (x - at[0]) * share, y + e * lift, at[1] + (z - at[1]) * share) for x, z, e in rim]
    # Its edge curls up as it dries: highest a hand inside the rim.
    gc.skin(b, "salt", [lay(1.03, low, 0.0), lay(1.0, high - 0.012, 1.0), lay(0.93, high, 1.0), lay(0.66, high - 0.016, 0.5), [(at[0], high - 0.02, at[1])]], smooth=False)


def crust(seed):
    def build(b):
        dice = random.Random(seed)
        layer(b, dice, (0.0, -0.10), 2.5, 1.7, -0.25, 0.028)
        layer(b, dice, (dice.uniform(-0.3, 0.3), 0.18), 1.9, 1.05, 0.0, 0.052)
        layer(b, dice, (dice.uniform(-0.5, 0.5), 0.34), 1.1, 0.62, 0.02, 0.078, 9)
        for _ in range(4):
            x, z = dice.uniform(-1.0, 1.0), dice.uniform(-0.85, 0.6)
            layer(b, dice, (x, z), dice.uniform(0.25, 0.5), dice.uniform(0.2, 0.4), -0.05, dice.uniform(0.03, 0.06), 7)
    return build


def sluice(b):
    wood = "timber_old"
    for sx in (-1.0, 1.0):
        b.box(wood, (0.22, 1.5, 0.26), (sx * 0.72, 0.15, 0.0), (0.0, 0.0, sx * 0.02), ch=0.03)
        b.box(wood, (0.10, 0.9, 1.3), (sx * 0.84, -0.12, -0.55), ch=0.02)
        b.box("salt", (0.34, 0.16, 0.36), (sx * 0.76, 0.02, 0.10), ch=0.05)
    b.box(wood, (1.9, 0.20, 0.24), (0.0, 0.86, 0.0), (0.0, 0.0, 0.015), ch=0.03)
    # The plug: three boards on a stem with a peg through it, white up to where the brine stood.
    for k in range(3):
        b.box(wood, (0.40, 0.72, 0.09), (-0.42 + 0.42 * k, 0.12 + 0.01 * k, 0.05), ch=0.015)
    b.box("salt", (1.24, 0.22, 0.11), (0.0, -0.08, 0.055), ch=0.03)
    b.box(wood, (1.26, 0.12, 0.07), (0.0, 0.36, 0.11), ch=0.015)
    b.box(wood, (0.13, 1.05, 0.11), (0.0, 0.72, 0.03), ch=0.02)
    b.cyl("iron_belt", (0.0, 1.06, -0.16), (0.0, 1.06, 0.20), 0.03, segs=6)
    b.box(wood, (1.5, 0.08, 1.4), (0.0, -0.42, -0.65), ch=0.02)


def rake(b):
    b.cyl("timber_old", (-1.55, 0.06, 0.0), (1.20, 0.055, 0.05), 0.030, 0.034, segs=7)
    b.box("timber_old", (0.09, 0.09, 1.15), (1.22, 0.05, 0.05), ch=0.015)
    b.box("timber_old", (0.03, 0.07, 1.25), (1.27, 0.045, 0.05), ch=0.006)
    for sz in (-1.0, 1.0):
        b.cyl("timber_old", (0.72, 0.06, 0.04), (1.20, 0.06, 0.05 + sz * 0.38), 0.016, segs=5)


def heap(b):
    dice = random.Random(21)
    gc.turned(b, "salt", [(1.0, -0.12), (0.84, 0.07), (0.55, 0.26), (0.28, 0.43), (0.10, 0.52), (0.0, 0.53)], 14,
              rough=lambda a, s: 0.07 * math.sin(3.0 * a + 1.0) + 0.05 * math.sin(7.0 * a + s * 9.0), smooth=False)
    for _ in range(6):
        a = dice.uniform(0.0, math.tau)
        layer(b, dice, (math.cos(a) * 0.95, math.sin(a) * 0.95), 0.3, 0.24, -0.05, 0.06, 7)


kc.reset()
root = kc.make_root("SaltPan")
for name, seed in (("CrustA", 1), ("CrustB", 2), ("CrustC", 3)):
    gc.piece(name, crust(seed), root, seed=seed)
gc.piece("Sluice", sluice, root, seed=5)
gc.piece("Rake", rake, root, seed=6)
gc.piece("Heap", heap, root, seed=7)
gc.finish("salt_pan", root, 4000, "res://src/presentation/salt_pans.gd", "Salt pans: three plates of layered crust, a sluice plug in its frame, a wooden rake and a heap of raked salt.")
