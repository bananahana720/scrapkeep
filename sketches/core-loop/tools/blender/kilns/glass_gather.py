"""glass_gather.glb: hot glass on a blowpipe, for the bubbles of heat_works.gd.

Gather    the glass itself, one metre across about its own middle, its neck drawn down to the pipe. The shader gives it its heat.
Cooled    what stays on the pipe when it has burst: a low cup with a broken, melted rim. Same place and scale as Gather.
Stand     an iron trestle with a fork, and the pipe that lies in it. Foot at 0, the glass rests 1.4 m up.
Shard     one thick rounded piece of a burst.
"""
import math
import sys
import os

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy  # noqa: E402,F401  (brings bmesh and mathutils)
import _kilns_common as kc  # noqa: E402
import _glass_common as gc  # noqa: E402
from mathutils import Vector  # noqa: E402

# From the pipe's foot to the glass.
FOOT = Vector((0.0, 0.10, 1.12))
NECK = Vector((0.0, 1.46, 0.0))
WAY = (NECK - FOOT).normalized()


def lumpy(a, s):
    # Gathered by turning, so its folds wind round it and none is quite round.
    return 0.022 * math.sin(2.0 * a + 5.0 * s) + 0.014 * math.sin(3.0 * a - 9.0 * s + 1.0)


def gather(b):
    shape = [(0.0, -0.60), (0.085, -0.60), (0.10, -0.55), (0.15, -0.50), (0.24, -0.445), (0.335, -0.37), (0.415, -0.27), (0.47, -0.15),
             (0.497, -0.02), (0.495, 0.10), (0.46, 0.22), (0.395, 0.32), (0.30, 0.40), (0.19, 0.455), (0.08, 0.485), (0.0, 0.49)]
    gc.turned(b, "glass_thick", shape, 28, axis=WAY, rough=lumpy)


def cooled(b):
    segs = 28
    up = WAY
    side = up.cross(Vector((0.0, 0.0, 1.0))).normalized()
    front = side.cross(up)

    def ring(r, s, torn=0.0):
        out = []
        for i in range(segs):
            a = math.tau * i / segs
            lip = torn * (0.5 + 0.5 * math.sin(3.0 * a + 0.6) + 0.45 * math.sin(7.0 * a) + 0.25 * math.sin(11.0 * a + 2.0))
            wide = r * (1.0 + 0.35 * lip * 0.4)
            out.append(up * (s + 0.16 * lip) + (side * math.cos(a) + front * math.sin(a)) * wide)
        return out
    # Out and up, over a rounded lip as thick as a hand, and down again inside.
    gc.skin(b, "glass_thick", [[up * -0.60], ring(0.085, -0.60), ring(0.10, -0.55), ring(0.15, -0.50), ring(0.24, -0.445), ring(0.325, -0.375, 0.3), ring(0.375, -0.31, 0.8),
                               ring(0.385, -0.275, 1.0), ring(0.365, -0.26, 1.0), ring(0.335, -0.285, 0.9), ring(0.28, -0.345, 0.4), ring(0.18, -0.41), [up * -0.44]])


def stand(b):
    iron = "iron_belt"
    # The pipe: worn bright where it is held, a wooden sleeve on its low end and a collar of glass at its nose.
    b.cyl(iron, FOOT, NECK, 0.052, 0.062, segs=10)
    b.cyl("timber_old", FOOT + WAY * 0.14, FOOT + WAY * 0.56, 0.085, 0.075, segs=10)
    b.cyl("bronze_worn", FOOT - WAY * 0.03, FOOT + WAY * 0.05, 0.075, segs=10)
    b.cyl(iron, NECK - WAY * 0.10, NECK + WAY * 0.02, 0.095, 0.11, segs=12)
    # Trestle: two bent legs each side that spread, a foot plate, and the fork that the pipe lies in.
    fork = FOOT.lerp(NECK, 0.66)
    for sx in (-1.0, 1.0):
        gc.bent(b, iron, [(sx * 0.62, 0.03, -0.52), (sx * 0.40, 0.52, -0.02), (sx * 0.19, fork.y - 0.17, fork.z), (sx * 0.17, fork.y + 0.03, fork.z), (sx * 0.21, fork.y + 0.17, fork.z)], 0.042)
        gc.bent(b, iron, [(sx * 0.62, 0.03, 0.92), (sx * 0.44, 0.40, 0.66), (sx * 0.24, fork.y - 0.24, fork.z + 0.03)], 0.038)
        for z in (-0.52, 0.92):
            b.box(iron, (0.24, 0.04, 0.24), (sx * 0.62, 0.02, z), ch=0.012)
            b.cyl(iron, (sx * 0.62, 0.03, z), (sx * 0.62, 0.075, z), 0.03, segs=6)
        gc.bent(b, iron, [(sx * 0.505, 0.29, -0.29), (sx * 0.52, 0.29, 0.30), (sx * 0.505, 0.29, 0.75)], 0.028)
    b.cyl(iron, (-0.21, fork.y - 0.17, fork.z), (0.21, fork.y - 0.17, fork.z), 0.045, segs=8)
    # A trough under the low end, so the pipe cannot slide out.
    b.box(iron, (0.34, 0.05, 0.30), (0.0, 0.04, FOOT.z), ch=0.012)
    b.box(iron, (0.34, 0.14, 0.05), (0.0, 0.10, FOOT.z + 0.13), ch=0.012)


def shard(b):
    # A bent piece, thick in the middle and rounded at its edge.
    rim = [(0.50, 0.02), (0.36, 0.31), (0.05, 0.42), (-0.28, 0.27), (-0.46, -0.04), (-0.24, -0.33), (0.16, -0.36), (0.40, -0.20)]
    def at(share, lift):
        return [(x * share, lift - 0.42 * (x * x + z * z) * share * share, z * share) for x, z in rim]
    gc.skin(b, "glass_thick", [[(0.0, 0.10, 0.0)], at(0.55, 0.105), at(0.9, 0.09), at(1.0, 0.02), at(0.9, -0.05), at(0.5, -0.045), [(0.0, -0.04, 0.0)]])


kc.reset()
root = kc.make_root("GlassGather")
gc.piece("Gather", gather, root, wear=False)
gc.piece("Cooled", cooled, root, wear=False)
gc.piece("Stand", stand, root, seed=4)
gc.piece("Shard", shard, root, wear=False)
gc.finish("glass_gather", root, 6000, "res://src/presentation/glass_works.gd",
          "Hot glass on a blowpipe in an iron trestle: the gather, the broken cup it leaves, the stand and one piece of a burst.")
