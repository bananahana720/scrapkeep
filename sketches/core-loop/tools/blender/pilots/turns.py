"""What a pilot's turns bolt onto the hand-built ball, one file for all three pilots.

blender -b -P turns.py -- <out glb>

Space and vertex data as in ball.py. The names are those of the "rig" column in craft_turns.gd:
  <part>              what always stands there
  <part>_1, _2, ...   pieces the game counts: poles, shells, rings on the drum
  <part>_brace        what carries it from the ring; a part on both flanks has _l and _r before that
A ram horn swings about its own root, so its node stands there; all other nodes stand in the middle of the ball.
The arms sweep everything within 1.19 m of the axle above the ring, and the crown but for a gap of 0.19 m. Only a brace crosses there.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy
import numpy as np
from mathutils import Matrix, Vector

import ball
import body
import clay
from ball import BRASS, GLAZE, HIDE, LAMP, LOOKS, PAINT, RING_Z, STEEL, Kit, box, hexbolt, rivet
from clay import length, v3

IRON, RAW, WOOD, CREAM, SOOT = "77736c", "8d8a83", "8a6a48", "e8dab6", "191512"
GUN_OUT = 0.050  # so far the short gun stands out from its bar: the arms pass close behind its breech
HORN, HORN_TIP = "cdbb93", "6b5a45"
# From behind a part stands against the dark arm that carries it, and metal mirrors the ground there. What must be found at a
# glance wears pale enamel instead.
PALE_BRASS, PALE_STEEL, PALE_TEAL, PALE_COPPER = "f8e9bd", "f4eee0", "9fdcd1", "ecc7a0"
ARC = "58cfc4"  # the glass of Sable's poles, as they glow in the ground
TILT = math.radians(20)  # what lies in a rack points outward and this much up
STANDS = (1.31, -0.30, 0.12)
MAST = math.radians(48)  # the crown's mast rises ahead of the right arm: from behind, the ball hides it


def tint(ob, colour, at, way, low, high):
    """Another colour for the points between two heights along a line: no edge and no triangle more."""
    p = clay.points(ob.data)
    h = (p - v3(at)) @ (v3(way) / np.linalg.norm(way))
    tone = np.empty(len(p) * 4, np.float32)
    ob.data.attributes["tone"].data.foreach_get("color", tone)
    tone = tone.reshape(-1, 4)
    tone[(h > low) & (h < high)] = np.append(clay.srgb(colour), PAINT)
    ob.data.attributes["tone"].data.foreach_set("color", tone.ravel())


def bent(points_, reach=0.05, steps=3):
    """A line with its corners rounded."""
    p = [v3(q) for q in points_]
    out = [p[0]]
    for a, b, c in zip(p, p[1:], p[2:]):
        r = min(reach, float(np.linalg.norm(a - b)) * 0.48, float(np.linalg.norm(c - b)) * 0.48)
        u, w = b + (a - b) / np.linalg.norm(a - b) * r, b + (c - b) / np.linalg.norm(c - b) * r
        out += [u * (1 - t) ** 2 + 2 * b * t * (1 - t) + w * t * t for t in np.linspace(0, 1, steps + 1)]
    return out + [p[-1]]


def collar(k, at, way, r, colour, wide=0.040, kind=BRASS, sides=14):
    """A closed band round a tube, its middle at `at`."""
    w, way = wide / 2, v3(way) / np.linalg.norm(way)
    k.put(body.lathe("collar", at, way, [(r * 0.6, -w), (r + 0.006, -w), (r + 0.012, -w + 0.007), (r + 0.012, w - 0.007), (r + 0.006, w), (r * 0.6, w)], sides), colour, kind, flat=35)


class Rack:
    """A place beside the shell: out is where things point, up is the way they stand one above the other."""

    def __init__(self, side, back=0.0):
        self.side, self.at = side, v3(STANDS) * v3((side, 1, 1))
        out = v3((side * math.cos(TILT) * math.cos(back), -math.sin(back), math.sin(TILT)))
        self.out = out / np.linalg.norm(out)
        self.along = np.cross(v3((0, 0, 1)), self.out)
        self.along /= np.linalg.norm(self.along)
        self.up = np.cross(self.out, self.along)

    def spot(self, out=0.0, along=0.0, up=0.0):
        return self.at + self.out * out + self.along * along + self.up * up

    def turn(self):
        return np.stack([self.out, self.along, self.up], 1)

    def slab(self, k, name, out, half, colour, kind, bevel=0.006, along=0.0, up=0.0):
        k.put(box(name, self.spot(out, along, up), half, self.turn()), colour, kind, bevel=bevel)


def clamp(k, look, at):
    """Holds a bar on the ring."""
    at, out = v3(at), v3((at[0], at[1], 0)) / math.hypot(at[0], at[1])
    yaw = math.degrees(math.atan2(out[1], out[0]))
    k.put(box("clamp", at, (0.026, 0.040, 0.036), clay.rot(z=yaw)), IRON, STEEL, bevel=0.007)
    for s in (-1, 1):
        k.put(hexbolt(at + out * 0.026 + v3((-out[1], out[0], 0)) * 0.022 * s, out, 0.010, 0.009), look["trim"], BRASS)


def brace(name, look, side):
    """From the ring down under the arms' path and up again to a rack."""
    k, s = Kit(name + "_brace"), side
    x, y, z = STANDS
    clamp(k, look, (s * 0.990, y, RING_Z - 0.012))
    line = bent([(s * 1.005, y, RING_Z - 0.03), (s * 1.050, y, -0.410), (s * (x + 0.02), y, -0.410), (s * (x + 0.02), y, z - 0.02)], 0.09)
    k.put(body.tube("bar", line, np.linspace(0.026, 0.030, len(line)), 8), IRON, STEEL, flat=50)
    collar(k, v3((s * (x + 0.02), y, -0.20)), (0, 0, 1), 0.029, look["trim"], sides=10)
    return k


def board(k, look, rack, tall, wood=True):
    """The holder itself: a plank between two iron ends, bolted on the brace."""
    rack.slab(k, "plank", -0.010, (0.017, 0.058, tall), WOOD if wood else look["coat"], HIDE if wood else PAINT)
    for s in (-1, 1):
        rack.slab(k, "end", -0.010, (0.022, 0.063, 0.016), IRON, STEEL, up=s * (tall - 0.012))
        k.put(hexbolt(rack.spot(0.012, 0.036, s * (tall - 0.012)), rack.out, 0.010, 0.008), look["trim"], BRASS)
        k.put(hexbolt(rack.spot(0.012, -0.036, s * (tall - 0.012)), rack.out, 0.010, 0.008), look["trim"], BRASS)


def pole_rack(look):
    rack, name = Rack(-1), "pole_rack"
    k, out = Kit(name), []
    board(k, look, rack, 0.205)
    for i, up in enumerate((-0.130, 0.0, 0.130)):
        k.put(body.lathe("cup", rack.spot(0.0, 0, up), rack.out, [(0.0, 0.0), (0.050, 0.0), (0.050, 0.038), (0.044, 0.044), (0.036, 0.044), (0.036, 0.010), (0.0, 0.010)], 14), IRON, STEEL, flat=35)
        # A pole folded up: shaft, brass cage, glass, point.
        p = Kit("%s_%d" % (name, i + 1))
        at = rack.spot(0.0, 0, up)
        p.put(body.lathe("shaft", at, rack.out, [(0.0, 0.012), (0.033, 0.012), (0.030, 0.120), (0.0, 0.120)], 10), RAW, STEEL, flat=35)
        p.put(body.lathe("ferrule", at, rack.out, [(0.030, 0.105), (0.050, 0.110), (0.054, 0.118), (0.054, 0.138), (0.046, 0.146), (0.0, 0.146)], 10), look["trim"], BRASS, flat=35)
        p.put(body.lathe("glass", at, rack.out, [(0.040, 0.144), (0.047, 0.165), (0.047, 0.215), (0.040, 0.236)], 10), ARC, LAMP, flat=60)
        p.put(body.lathe("cap", at, rack.out, [(0.0, 0.232), (0.046, 0.232), (0.053, 0.240), (0.053, 0.258), (0.022, 0.286), (0.018, 0.330), (0.0, 0.372)], 10), look["trim"], BRASS, flat=35)
        for j in range(3):
            d = rack.along * math.cos(math.tau * j / 3) + rack.up * math.sin(math.tau * j / 3)
            p.put(body.tube("cage", [at + rack.out * h + d * r for h, r in ((0.140, 0.051), (0.240, 0.051))], [0.0055] * 2, 4), look["trim"], BRASS)
        out.append(p)
    return [k, *out, brace(name, look, -1)]


def coil(look):
    rack = Rack(-1)
    k = Kit("coil")
    wound = [(0.0, 0.040), (0.125, 0.040)]
    for i in range(6):
        h = 0.052 + i * 0.043
        wound += [(0.180, h), (0.203, h + 0.010), (0.203, h + 0.030), (0.180, h + 0.040)]
    k.put(body.lathe("wound", rack.at, rack.out, wound + [(0.125, 0.322), (0.0, 0.322)], 18), PALE_COPPER, PAINT, flat=50)
    for h in (0.0, 0.312):
        k.put(body.lathe("cheek", rack.spot(h), rack.out, [(0.0, 0.0), (0.206, 0.0), (0.216, 0.007), (0.216, 0.033), (0.206, 0.040), (0.0, 0.040)], 18), PALE_TEAL, PAINT, flat=35)
    k.put(body.lathe("core", rack.spot(0.345), rack.out, [(0.0, 0.0), (0.082, 0.0), (0.082, 0.028), (0.070, 0.040), (0.030, 0.040), (0.026, 0.064), (0.0, 0.064)], 14), look["trim"], BRASS, flat=35)
    for i in range(6):
        a = math.tau * i / 6
        k.put(hexbolt(rack.spot(0.352, 0.140 * math.cos(a), 0.140 * math.sin(a)), rack.out, 0.015, 0.012), RAW, STEEL)
    return [k, brace("coil", look, -1)]


def fence_post(look):
    rack = Rack(1)
    k = Kit("fence_post")
    board(k, look, rack, 0.250)
    for up in (-0.185, 0.185):
        at = rack.spot(0.0, 0, up)
        k.put(body.lathe("socket", at, rack.out, [(0.0, 0.0), (0.050, 0.0), (0.050, 0.030), (0.042, 0.040), (0.0, 0.040)], 10), IRON, STEEL, flat=35)
        k.put(body.lathe("post", at, rack.out, [(0.0, 0.03), (0.030, 0.03), (0.026, 0.300), (0.0, 0.300)], 10), WOOD, HIDE, flat=35)
        k.put(body.lathe("glazed", at, rack.out, [(0.024, 0.285), (0.052, 0.292), (0.058, 0.304), (0.036, 0.322), (0.050, 0.332), (0.054, 0.344), (0.030, 0.364), (0.0, 0.368)], 10), CREAM, GLAZE, flat=60)
    for h in (0.150, 0.250):
        for up in (-0.185, 0.185):
            collar(k, rack.spot(h, 0, up), rack.out, 0.027, look["trim"], 0.026, sides=8)
        line = [rack.spot(h - 0.020 * math.sin(math.pi * t), 0.036, -0.185 + 0.370 * t) for t in np.linspace(0, 1, 5)]
        k.put(body.tube("wire", line, [0.009] * 5, 5), RAW, STEEL)
    return [k, brace("fence_post", look, 1)]


def storm_drum(look):
    rack, name = Rack(1), "storm_drum"
    rack.at = rack.spot(0.018)  # the arms pass close behind its lower edge
    k, out = Kit(name), []
    k.put(body.lathe("base", rack.at, rack.out, [(0.0, -0.02), (0.150, -0.02), (0.160, -0.012), (0.160, 0.018), (0.150, 0.026), (0.0, 0.026)], 18), PALE_TEAL, PAINT, flat=35)
    k.put(body.lathe("drum", rack.at, rack.out, [(0.0, 0.02), (0.108, 0.02), (0.108, 0.392), (0.0, 0.392)], 16), "4c4843", STEEL, flat=35)
    k.put(body.lathe("cap", rack.spot(0.385), rack.out, [(0.0, 0.0), (0.122, 0.0), (0.130, 0.008), (0.130, 0.024), (0.105, 0.040), (0.040, 0.046), (0.032, 0.072), (0.0, 0.080)], 16), look["trim"], BRASS, flat=35)
    for i in range(4):
        r = Kit("%s_%d" % (name, i + 1))
        r.put(body.lathe("ring", rack.spot(0.040 + 0.086 * i), rack.out, [(0.100, 0.0), (0.176, 0.0), (0.192, 0.012), (0.196, 0.034), (0.192, 0.056), (0.176, 0.068), (0.100, 0.068)], 20), PALE_COPPER, PAINT, flat=35)
        r.dice = np.random.default_rng(0)
        out.append(r)
    return [k, *out, brace(name, look, 1)]


def mast(name, look):
    """From the ring up round the arms and over to the crown, where it ends in a hub between their heads."""
    k = Kit(name + "_brace")
    spot = lambda r, z: v3((r * math.sin(MAST), r * math.cos(MAST), z))
    clamp(k, look, spot(1.035, RING_Z - 0.012))
    line = body.curve(bent([spot(1.045, RING_Z - 0.03), spot(1.090, -0.400), spot(1.340, -0.330)], 0.08, 2) + [spot(r, z) for r, z in ((1.385, -0.05), (1.350, 0.30), (1.200, 0.66), (0.930, 0.99), (0.560, 1.268), (0.270, 1.285), (0.095, 1.170), (0.020, 1.135))], 2)
    k.put(body.tube("mast", line, np.interp(np.linspace(0, 1, len(line)), (0, 0.45, 1), (0.034, 0.034, 0.024)), 6), IRON, STEEL, flat=50)
    ways = np.gradient(np.array(line), axis=0)
    for t in (0.30, 0.52, 0.74):
        i = int(t * len(line))
        collar(k, line[i], ways[i], 0.032, look["trim"], 0.036, sides=10)
    k.put(body.lathe("hub", (0, 0, 1.085), (0, 0, 1), [(0.0, 0.0), (0.050, 0.0), (0.070, 0.010), (0.076, 0.020), (0.076, 0.062), (0.066, 0.074), (0.0, 0.074)], 14), IRON, STEEL, flat=35)
    return k


def trolley(look):
    """A grooved wheel in a fork: what runs along a wire."""
    k, z = Kit("trolley"), 1.330
    for s in (-1, 1):
        k.put(ball.sheet_plate([(-0.044, 1.150), (0.044, 1.150), (0.030, z + 0.030), (0.0, z + 0.044), (-0.030, z + 0.030)], s * 0.068, 0.009), look["coat"], PAINT, bevel=0.004)
        k.put(hexbolt((s * 0.076, 0, z), (s, 0, 0), 0.024, 0.016), look["trim"], BRASS)
    k.put(box("yoke", (0, 0, 1.165), (0.078, 0.046, 0.014)), IRON, STEEL, bevel=0.005)
    rim = [(0.0, -0.040), (0.040, -0.044), (0.120, -0.034), (0.148, -0.044), (0.156, -0.036), (0.118, -0.008), (0.118, 0.008), (0.156, 0.036), (0.148, 0.044), (0.120, 0.034), (0.040, 0.044), (0.0, 0.040)]
    k.put(body.lathe("wheel", (0, 0, z), (1, 0, 0), rim, 26), look["trim"], BRASS, flat=35)
    return [k, mast("trolley", look)]


def crown_rod(look):
    """A rod that calls the lightning: glazed skirts, a bright tip, a bent prong on either side."""
    k = Kit("crown_rod")
    k.put(body.lathe("skirts", (0, 0, 1.150), (0, 0, 1), [(0.0, 0.0), (0.050, 0.0), (0.082, 0.010), (0.088, 0.022), (0.050, 0.044), (0.070, 0.054), (0.075, 0.066), (0.040, 0.088), (0.0, 0.090)], 14), CREAM, GLAZE, flat=60)
    k.put(body.lathe("rod", (0, 0, 1.225), (0, 0, 1), [(0.0, 0.0), (0.030, 0.0), (0.034, 0.010), (0.034, 0.034), (0.022, 0.044), (0.017, 0.160), (0.026, 0.168), (0.028, 0.182), (0.016, 0.196), (0.0, 0.262)], 12), look["trim"], BRASS, flat=40)
    for s in (-1, 1):
        line = body.curve([(s * 0.020, 0, 1.250), (s * 0.120, 0, 1.265), (s * 0.205, 0, 1.325), (s * 0.235, 0, 1.425)], 4)
        k.put(body.tube("prong", line, np.linspace(0.019, 0.014, len(line)), 6), RAW, STEEL, flat=50)
        k.put(body.lathe("ball", (s * 0.236, 0, 1.412), (0, 0, 1), [(0.0, 0.0), (0.020, 0.005), (0.031, 0.022), (0.031, 0.036), (0.020, 0.053), (0.0, 0.058)], 12), look["trim"], BRASS, flat=60)
    return [k, mast("crown_rod", look)]


def flank(name, look, s):
    """The short arm low on a flank, under the path of the big arms."""
    k = Kit(name + "_brace")
    clamp(k, look, (s * 1.020, 0.175, RING_Z - 0.012))
    line = bent([(s * 1.035, 0.18, RING_Z - 0.03), (s * 1.060, 0.19, -0.390), (s * 1.045, 0.20, -0.560)], 0.06)
    k.put(body.tube("bar", line, [0.030] * len(line), 8), IRON, STEEL, flat=50)
    return k


def yard_claws(look):
    out = []
    for s, half in ((-1, "_l"), (1, "_r")):
        k = Kit("yard_claws" + half)
        k.put(box("block", (s * 1.050, 0.20, -0.560), (0.050, 0.135, 0.068)), look["coat"], PAINT, bevel=0.014)
        for y in (0.10, 0.30):
            k.put(hexbolt((s * 1.100, y, -0.560), (s, 0, 0), 0.018, 0.012), RAW, STEEL)
        line = body.curve([(s * 1.09, 0.20, -0.560), (s * 1.24, 0.215, -0.525), (s * 1.375, 0.27, -0.575), (s * 1.430, 0.36, -0.690), (s * 1.375, 0.44, -0.800), (s * 1.260, 0.48, -0.830)], 3)
        t = np.linspace(0, 1, len(line))
        k.put(body.tube("claw", line, np.interp(t, (0, 0.30, 0.75, 1), (0.046, 0.050, 0.036, 0.004)), 8), RAW, STEEL, flat=50)
        collar(k, v3(line[2]), v3(line[3]) - v3(line[1]), 0.048, look["trim"], 0.050, sides=10)
        out += [k, flank(k.name, look, s)]
    return out


def storm_fins(look):
    out = []
    for s, half in ((-1, "_l"), (1, "_r")):
        k = Kit("storm_fins" + half)
        k.put(box("rail", (s * 1.050, 0.10, -0.560), (0.034, 0.330, 0.042)), IRON, STEEL, bevel=0.010)
        for i in range(3):
            y = 0.33 - 0.235 * i
            root, way = v3((s * 1.075, y, -0.560)), v3((s * 0.86, -0.42, 0.30))
            way /= np.linalg.norm(way)
            edge = v3((0, 1, 0)) - way * way[1]
            edge /= np.linalg.norm(edge)
            thick = np.cross(way, edge)
            rim = [root + way * a + edge * b for a, b in ((0.0, 0.075), (0.200, 0.045), (0.330, -0.060), (0.215, -0.075), (0.0, -0.075))]
            n = len(rim)
            points_ = [p + thick * t for t in (-0.009, 0.009) for p in rim]
            faces = [tuple(range(n))[::-1], tuple(range(n, 2 * n))] + [(j, (j + 1) % n, n + (j + 1) % n, n + j) for j in range(n)]
            k.put(body.outward(body.obj("fin", points_, faces)), look["coat"], PAINT, bevel=0.004)
            k.put(body.tube("rib", [root, root + way * 0.27 - edge * 0.030], [0.017, 0.008], 7), look["trim"], BRASS)
            k.put(hexbolt(root + v3((0, 0, 0.040)), (0, 0, 1), 0.014, 0.010), RAW, STEEL)
        out += [k, flank(k.name, look, s)]
    return out


HORN_ROOT = (1.120, -0.10, -0.500)


def ram_horn(look):
    """A ram's horn in a riveted sleeve. The sleeve closes round the horn and round the arm that carries it."""
    out = []
    for s, half in ((-1, "_l"), (1, "_r")):
        k, root = Kit("ram_horn" + half), v3(HORN_ROOT) * v3((s, 1, 1))
        line = body.curve([(0, 0, 0), (s * 0.20, 0.045, 0.0), (s * 0.385, 0.130, 0.070), (s * 0.535, 0.245, 0.210), (s * 0.610, 0.360, 0.400), (s * 0.620, 0.450, 0.610)], 5)
        t = np.linspace(0, 1, len(line))
        r = np.interp(t, (0, 0.25, 0.6, 0.9, 1), (0.108, 0.104, 0.070, 0.024, 0.003))
        r = r * (1 + 0.075 * (np.arange(len(line)) % 2) * (t > 0.20) * (t < 0.80))  # the years of a horn
        cut = int(len(line) * 0.74)
        k.put(body.tube("horn", line[2:cut + 1], r[2:cut + 1], 12), HORN, HIDE, flat=30)
        k.put(body.tube("tip", line[cut:], r[cut:], 10), HORN_TIP, HIDE, flat=60)
        way = v3(line[4]) - v3(line[1])
        way /= np.linalg.norm(way)
        k.put(body.lathe("sleeve", (0, 0, 0), way, [(0.0, -0.085), (0.052, -0.085), (0.088, -0.070), (0.114, -0.040), (0.120, -0.010), (0.120, 0.120), (0.0, 0.120)], 20), look["coat"], PAINT, flat=35)
        for h, w in ((0.0, 0.030), (0.112, 0.046)):
            collar(k, way * h, way, 0.119, look["trim"], w, sides=20)
        for i in range(8):
            d = body.frame(way) @ v3((math.cos(math.tau * i / 8), math.sin(math.tau * i / 8), 0))
            k.put(rivet(way * 0.058 + d * 0.119, d, 0.012, 0.009), RAW, STEEL)
        k.root = root
        b = Kit(k.name + "_brace")
        clamp(b, look, (s * 1.029, -0.12, RING_Z - 0.012))
        arm = bent([(s * 1.045, -0.12, RING_Z - 0.03), (s * 1.060, -0.115, -0.400), root - way * 0.075], 0.05)
        b.put(body.tube("bar", arm, [0.036] * len(arm), 10), IRON, STEEL, flat=50)
        b.put(clay.Clay(False).add(clay.egg(tuple(root - way * 0.070), (0.058, 0.058, 0.058))).mesh("ball", tuple(root - 0.17), tuple(root + 0.17), 0.012, 160), IRON, STEEL, flat=180)
        out += [k, b]
    return out


def barrel(k, look, at, way, r, long_, sides=18):
    """A gun barrel one can look into: thick at the breech, a ring at the mouth, dark inside."""
    outer = [(0.0, 0.0), (r * 0.80, 0.0), (r * 1.18, 0.012), (r * 1.22, 0.026), (r * 1.22, long_ * 0.22), (r * 1.12, long_ * 0.27), (r, long_ * 0.30), (r * 0.94, long_ - 0.075),
             (r * 1.10, long_ - 0.066), (r * 1.24, long_ - 0.052), (r * 1.26, long_ - 0.020), (r * 1.18, long_ - 0.005), (r * 1.04, long_), (r * 0.84, long_ - 0.004), (r * 0.74, long_ - 0.018), (r * 0.72, long_ - 0.040)]
    k.put(body.lathe("barrel", at, way, outer, sides), "8f8778", STEEL, flat=40)
    tint(k.obs[-1], PALE_STEEL, at, way, long_ - 0.070, long_ + 0.001)
    k.put(body.lathe("bore", at, way, [(r * 0.73, long_ - 0.032), (r * 0.70, long_ * 0.35), (0.0, long_ * 0.35)], sides), SOOT, HIDE, flat=40)
    # The bore is seen from inside.
    k.obs[-1].data.flip_normals()
    collar(k, v3(at) + v3(way) * long_ * 0.52, way, r * 0.96, PALE_BRASS, 0.034, PAINT, sides)


def barrels(look):
    rack = Rack(-1, math.radians(38))
    k = Kit("barrels")
    rack.slab(k, "breech", 0.030, (0.055, 0.082, 0.205), look["coat"], PAINT, bevel=0.016)
    rack.slab(k, "back", -0.030, (0.012, 0.064, 0.150), IRON, STEEL)
    for up in (-0.112, 0.112):
        barrel(k, look, rack.spot(0.075, 0, up), rack.out, 0.068, 0.345)
    rack.slab(k, "strap", 0.275, (0.020, 0.024, 0.090), look["trim"], BRASS)
    for a in (-0.052, 0.052):
        for up in (-0.170, 0.0, 0.170):
            k.put(hexbolt(rack.spot(0.084, a, up), rack.out, 0.014, 0.011), RAW, STEEL)
    return [k, brace("barrels", look, -1)]


def stub_gun(look):
    """Short and fat, hung by two trunnions in a fork, so that it reads as a mortar."""
    rack = Rack(-1, math.radians(38))
    k, way = Kit("stub_gun"), rack.out
    rack.at = rack.at + v3((-math.cos(math.radians(38)), -math.sin(math.radians(38)), 0)) * GUN_OUT
    middle = rack.spot(0.05, 0, 0.130)
    start = middle - way * 0.120
    k.put(body.lathe("turntable", rack.spot() + v3((0, 0, -0.060)), (0, 0, 1), [(0.0, 0.0), (0.110, 0.0), (0.122, 0.010), (0.122, 0.030), (0.108, 0.042), (0.0, 0.042)], 20), IRON, STEEL, flat=35)
    foot = rack.spot() + v3((0, 0, -0.030))
    flat_out = v3((way[0], way[1], 0)) / math.hypot(way[0], way[1])
    for s in (-1, 1):
        a = foot + rack.along * 0.138 * s
        top = middle + rack.along * 0.138 * s
        rim = [a - flat_out * 0.085, a + flat_out * 0.085, top + flat_out * 0.044 + v3((0, 0, 0.030)), top + v3((0, 0, 0.052)), top - flat_out * 0.044 + v3((0, 0, 0.030))]
        n = len(rim)
        points_ = [p + rack.along * t for t in (-0.012, 0.012) for p in rim]
        faces = [tuple(range(n))[::-1], tuple(range(n, 2 * n))] + [(j, (j + 1) % n, n + (j + 1) % n, n + j) for j in range(n)]
        k.put(body.outward(body.obj("cheek", points_, faces)), look["coat"], PAINT, bevel=0.005)
        k.put(body.lathe("trunnion", top + rack.along * 0.010 * s, rack.along * s, [(0.0, 0.0), (0.036, 0.0), (0.036, 0.014), (0.026, 0.022), (0.0, 0.022)], 14), look["trim"], BRASS, flat=35)
    k.put(body.lathe("knob", start, -way, [(0.090, 0.0), (0.080, 0.018), (0.030, 0.030), (0.026, 0.038), (0.034, 0.048), (0.028, 0.060), (0.0, 0.066)], 16), look["trim"], BRASS, flat=60)
    barrel(k, look, start, way, 0.098, 0.340, 22)
    return [k, brace("stub_gun", look, -1)]


def shell_rack(look):
    rack, name = Rack(-1), "shell_rack"
    k, out = Kit(name), []
    board(k, look, rack, 0.300)
    for i, up in enumerate((-0.222, -0.074, 0.074, 0.222)):
        at = rack.spot(0.0, 0, up)
        k.put(body.lathe("cup", at, rack.out, [(0.0, 0.0), (0.066, 0.0), (0.066, 0.040), (0.058, 0.048), (0.050, 0.048), (0.050, 0.010), (0.0, 0.010)], 16), IRON, STEEL, flat=35)
        p = Kit("%s_%d" % (name, i + 1))
        p.put(body.lathe("case", at, rack.out, [(0.0, 0.014), (0.048, 0.014), (0.047, 0.220), (0.040, 0.236), (0.0, 0.236)], 16), PALE_BRASS, PAINT, flat=35)
        p.put(body.lathe("band", at, rack.out, [(0.038, 0.232), (0.046, 0.238), (0.046, 0.254), (0.0, 0.254)], 16), look["coat"], PAINT, flat=35)
        p.put(body.lathe("nose", at, rack.out, [(0.043, 0.252), (0.042, 0.290), (0.034, 0.336), (0.020, 0.372), (0.008, 0.386), (0.0, 0.388)], 16), CREAM, PAINT, flat=60)
        out.append(p)
    return [k, *out, brace(name, look, -1)]


PILOTS = {"sable": (pole_rack, coil, fence_post, storm_drum, trolley, crown_rod, yard_claws, storm_fins),
          "rivet": (ram_horn, barrels), "cannon": (stub_gun, shell_rack)}


def main():
    out = sys.argv[sys.argv.index("--") + 1]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sides = {}
    for pilot, parts in PILOTS.items():
        for part in parts:
            for kit in part(LOOKS[pilot]):
                ob = ball.finish(kit, [])
                ob.location = Vector(getattr(kit, "root", (0, 0, 0)))
                sides[ob.name] = sum(len(f.vertices) - 2 for f in ob.data.polygons)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_animations=False, export_materials="EXPORT",
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_active_vertex_color_when_no_material=True, export_image_format="NONE")
    print("TURNS", sides, os.path.getsize(out) // 1024, "kB")


if __name__ == "__main__":
    main()
