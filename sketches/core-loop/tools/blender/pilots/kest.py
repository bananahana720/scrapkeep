"""Kest, kestrel and blaster.

blender -b -P kest.py -- sew jacket|trousers <out glb>           hangs the clothes, a minute or two each
blender -b -P kest.py -- <old pilot glb> <out glb> [texture size]
Writes <out>.glb and beside it <out>_{fur_c,fur_f,gear_c,gear_n,gear_m}.png.

Read at 20 m by three marks: a flat slate cap over white cheeks with two dark bars down from each eye; a short hooked beak, high in the
face; slate wings folded along the arms over a long rust tail with one black band. The movements are in kest_moves.py.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import numpy as np

import body
import clay
import kest_moves
import outfit
from clay import Clay, F, block, egg, lay, length, limb, near, noise, path, ramp, rot, srgb, v3
from outfit import ANKLE, BRASS, BREAST, BROW, CANVAS, CLAW, CORD, DECK, HORN, JAW, LID, LINER, LOCK, SKIN, SKULL, STEEL, STRAP, TONGUE, TRIM, TROUSER, VANE, WOOL, fold, on, side_of

HEAD_SIZE = 1.50
EYE = outfit.Eye((0.079, 0.094, 0.216), 0.047, rot(z=-19) @ rot(x=1), ((4, 27, 4), (-4, -8, 4), (0, 12, 4)), (-8, -24, 3))
JOINTS = {"crest": (0, -0.030, 0.300), "ear.R": (0.128, -0.050, 0.190), "ear.L": (-0.128, -0.050, 0.190), "jaw": (0, 0.070, 0.168), "snout": (0, 0.140, 0.205),
          "tail.01": (0, -0.165, -0.285), "tail.02": (0, -0.380, -0.345)}
EXTRA = [("neckwear", "spine_02", (0.0, 0.12, -0.05))]
for _s, _x in ((".R", 1), (".L", -1)):
    EXTRA += [("wing" + _s, "lower_arm" + _s, (_x * 0.345, 0.190, -0.105)), ("pinion" + _s, "wing" + _s, (_x * 0.365, 0.060, -0.115)), ("fan" + _s, "tail.01", (_x * 0.030, -0.190, -0.290))]


def head_clay():
    """A broad low skull: flat on top, a heavy edge over each eye, no neck."""
    c = Clay()
    c.add(egg((0, -0.018, 0.200), (0.150, 0.162, 0.126)))
    c.add(egg((0.080, 0.030, 0.138), (0.080, 0.104, 0.078)), 0.07)
    c.add(egg((0, 0.078, 0.186), (0.072, 0.072, 0.070)), 0.06)
    c.add(limb((0, -0.040, 0.10), (0, -0.018, -0.06), 0.118, 0.128), 0.08, "neck")
    c.cut(block((0, -0.02, 0.372), (0.30, 0.30, 0.054), 0.01, rot(x=-3)), 0.075)
    c.add(path([(0.030, 0.140, 0.250), (0.080, 0.130, 0.273), (0.130, 0.076, 0.260)], [0.011, 0.0165, 0.008]), 0.036)
    c.add(path([(0.044, 0.138, 0.170), (0.086, 0.132, 0.162), (0.126, 0.090, 0.176)], [0.010, 0.012, 0.010]), 0.020)
    c.cut(egg(EYE.at, (0.0482, 0.0482, 0.0482)), 0.003)
    return c


def beak_clay():
    c = Clay()
    c.add(path([(0, 0.112, 0.200), (0, 0.146, 0.203), (0, 0.176, 0.194), (0, 0.194, 0.174), (0, 0.197, 0.151), (0, 0.191, 0.135)], [0.036, 0.0325, 0.0250, 0.0165, 0.0088, 0.0034]))
    c.add(egg((0, 0.134, 0.209), (0.035, 0.024, 0.027)), 0.010, "cere")
    c.add(path([(0.032, 0.108, 0.176), (0.025, 0.148, 0.177), (0.011, 0.180, 0.170)], [0.010, 0.0078, 0.005]), 0.010)
    c.cut(egg((0.022, 0.151, 0.217), (0.0055, 0.0065, 0.0042), rot(z=-30)), 0.003)
    return c


def jaw_clay():
    return Clay().add(limb((0, 0.086, 0.160), (0, 0.168, 0.159), 0.031, 0.012, flat=0.55))


def breast_clay():
    """The spotted breast that shows where the jacket stands open."""
    return Clay().add(egg((0, 0.030, -0.170), (0.142, 0.126, 0.180))).add(egg((0, 0.060, -0.075), (0.112, 0.092, 0.080)), 0.05)


TOES = []


def hands_clay():
    """Bare scaled feet for hands: three long toes round the lever and one from behind."""
    c = Clay()
    c.add(egg((0.327, 0.404, 0.056), (0.032, 0.031, 0.042)))
    c.add(limb((0.331, 0.345, -0.008), (0.327, 0.392, 0.044), 0.033, 0.030), 0.02)
    TOES.clear()
    for i, z in enumerate((0.020, 0.054, 0.088)):
        k = (i - 1) * 0.005
        line = [(0.348, 0.418 + k, z), (0.348, 0.458 + k, z - 0.002), (0.314, 0.476 + k, z - 0.007), (0.290, 0.460, z - 0.010)]
        c.add(path(line, [0.0160, 0.0158, 0.0145, 0.0120]), 0.005, "curl")
        TOES.append([v3(line[2]) * 0.35 + v3(line[3]) * 0.65, v3((0.272, 0.444, z - 0.013)), v3((0.268, 0.422, z - 0.020))])
    line = [(0.306, 0.392, 0.080), (0.284, 0.410, 0.104), (0.286, 0.440, 0.118)]
    c.add(path(line, [0.0165, 0.0155, 0.0130]), 0.010, "curl")
    TOES.append([v3(line[1]) * 0.2 + v3(line[2]) * 0.8, v3((0.298, 0.458, 0.122)), v3((0.312, 0.462, 0.118))])
    return c.relief(lambda p: np.abs(np.sin(length(p - v3((0.327, 0.38, 0.0))) * 310)) * 0.0011)


CLAWS = []


def feet_clay():
    c = Clay()
    at = ANKLE + v3((0, 0.004, -0.050))
    c.add(limb(ANKLE + v3((0, 0, 0.050)), at, 0.030, 0.030))
    CLAWS.clear()
    for a in (-32, 0, 30):
        way = v3((math.sin(math.radians(a)), math.cos(math.radians(a)), 0))
        line = [at, at + way * 0.050 + v3((0, 0, 0.012)), at + way * 0.098 + v3((0, 0, -0.012))]
        c.add(path(line, [0.026, 0.0200, 0.0160]), 0.012)
        CLAWS.append([line[2] + way * 0.006, line[2] + way * 0.030 + v3((0, 0, 0.004)), line[2] + way * 0.046 + v3((0, 0, -0.013))])
    back = v3((0.2, -1, 0))
    c.add(path([at, at + back * 0.040 + v3((0, 0, -0.012))], [0.022, 0.015]), 0.010)
    CLAWS.append([at + back * 0.040 + v3((0, 0, -0.012)), at + back * 0.058 + v3((0, 0, -0.008)), at + back * 0.070 + v3((0, 0, -0.016))])
    return c.relief(lambda p: np.abs(np.sin(p[:, 1] * 330 + p[:, 2] * 210)) * 0.0011)


HEAD, BEAK, JAWBONE, BREASTS, HANDS, FEET = head_clay(), beak_clay(), jaw_clay(), breast_clay(), hands_clay(), feet_clay()
JACKET, TROUSERS = outfit.jacket_clay(1.02, 1.08, 0.012), outfit.trousers_clay()
JACKET.add(egg((0, 0.052, -0.165), (0.136, 0.110, 0.120)), 0.05)
BELT_Z = -0.305
STRAPS = [[(s * 0.108, 0.13, -0.30), (s * 0.122, 0.135, -0.20), (s * 0.130, 0.095, -0.08), (s * 0.128, -0.01, 0.012), (s * 0.100, -0.12, -0.05), (s * 0.055, -0.15, -0.17), (s * 0.030, -0.15, -0.30)] for s in (1, -1)]
PRESSED = outfit.held_by(JACKET, STRAPS)


def opening(p):
    """Over 0 inside the open front of the jacket: a deep V from the collar to the belt."""
    return np.where(p[:, 1] > 0.02, 0.018 + (p[:, 2] + 0.270) * 0.40 - np.abs(p[:, 0]), -1.0)


def neck_at(p):
    return length((p - v3((0, 0.0, 0.055))) / v3((0.112, 0.108, 0.10)))


def jacket_keep(p):
    hem = -0.415 + 0.060 * ramp(p[:, 1], 0.02, 0.12)
    return (p[:, 2] > hem) & (neck_at(p) >= 1) & ~((np.abs(p[:, 0]) > 0.25) & (outfit.sleeve_at(p) > 0.70)) & ~((opening(p) > 0) & (p[:, 2] > -0.262))


def jacket_pin(p):
    cuff = (np.abs(p[:, 0]) > 0.25) * ramp(outfit.sleeve_at(p), 0.55, 0.64)
    edge = ramp(np.abs(opening(p)), 0.024, 0.010) * (p[:, 2] > -0.285)
    return np.maximum.reduce([ramp(np.abs(p[:, 2] - BELT_Z), 0.024, 0.012), ramp(neck_at(p), 1.16, 1.06), cuff, edge, PRESSED(p)])


FIG = outfit.Figure("kest", HEAD_SIZE, JOINTS, EXTRA, {"neckwear": "WornKey"})
FIG.sew(JACKET, TROUSERS, jacket_keep, jacket_pin)
FIG.jacket_clay = JACKET
FIG.seat()
SKY, SPINE = {"head": 1.0}, {"spine_02": 1.0}
J_PIVOT = v3(JOINTS["jaw"])

# ---------------------------------------------------------------- the bird


def cheeks(p, up):
    out = np.zeros_like(p)
    out[:, 2] = near(fold(p), (0.092, 0.110, 0.150), 0.070, 0.85) * up
    return out


FACE = {"wince_squint": lambda p: cheeks(p, 0.012), "cheer_grin": lambda p: cheeks(p, 0.010), "brace_grimace": lambda p: cheeks(p, 0.005)}
gape = lambda deg: lambda p: body.turn_about(p, J_PIVOT, (1, 0, 0), -deg, ramp(p[:, 1], 0.070, 0.110))
GAPES = {"shout_open": gape(27), "cheer_grin": gape(11), "brace_grimace": gape(3), "species_quirk": gape(2)}

head = FIG.net(HEAD, "head", (-0.22, -0.23, -0.10), (0.22, 0.24, 0.37), 0.0045, 1800)
FIG.keep("fur", head, FIG.head_weights(clay.points(head.data)), SKULL, FACE)
breast = FIG.net(BREASTS, "breast", (-0.18, -0.02, -0.36), (0.18, 0.20, 0.04), 0.0055, 420)
FIG.keep("fur", breast, FIG.torso_weights(breast), BREAST)
beak = FIG.net(BEAK, "beak", (-0.06, 0.06, 0.10), (0.06, 0.25, 0.26), 0.0020, 460)
FIG.keep("gear", beak, {"snout": 1.0}, HORN)
jaw = FIG.net(JAWBONE, "jaw", (-0.06, 0.04, 0.12), (0.06, 0.21, 0.20), 0.0030, 150)
FIG.keep("gear", jaw, {"jaw": 1.0}, HORN, GAPES)
FIG.keep("gear", body.tube("tongue", [(0, 0.088, 0.170), (0, 0.120, 0.1715), (0, 0.158, 0.168)], [0.017, 0.015, 0.006], 8, flat=0.4), {"jaw": 1.0}, TONGUE, GAPES)
FIG.eyes(EYE, {"cheer_grin": (0.45, 0.45), "brace_grimace": (0.7, 0.7), "species_quirk": (0.45, -0.10)}, lash=0.0030)
FIG.brows(HEAD, {"rest": ((0.2390, 0.2690, 0.2680), (0.2410, 0.2740, 0.2740)), "blink": ((0.2370, 0.2660, 0.2650), (0.2390, 0.2710, 0.2710)),
                 "wince_squint": ((0.2310, 0.2590, 0.2610), (0.2310, 0.2600, 0.2620)), "cheer_grin": ((0.2460, 0.2780, 0.2750), (0.2480, 0.2830, 0.2810)),
                 "brace_grimace": ((0.2270, 0.2590, 0.2730), (0.2270, 0.2590, 0.2730)), "shout_open": ((0.2510, 0.2830, 0.2790), (0.2520, 0.2860, 0.2830)),
                 "species_quirk": ((0.2370, 0.2650, 0.2650), (0.2480, 0.2840, 0.2840))}, 0.032, 0.070, 0.0085, -0.0025, 1.8)

# Feathers of the crown lie flat and stand up when he is startled.
for x, y, long_, wide in ((-0.036, -0.030, 0.092, 0.026), (0.036, -0.030, 0.092, 0.026), (0.0, -0.010, 0.120, 0.030), (-0.070, -0.060, 0.074, 0.024), (0.070, -0.060, 0.074, 0.024)):
    at, n = on(HEAD, (x, y, 0.34))
    FIG.lock(at - n * 0.004, (x * 1.2, -1, 0.10), long_, wide, (0, 0.0, -0.10), {"crest": 1.0}, flat=0.22)

# ---------------------------------------------------------------- clothes

FIG.dress((2400, 1000))
collar = []
for k in range(21):
    a = math.radians(-52 + k * (284 / 20))
    x, y = math.sin(a - math.pi) * 0.156, math.cos(a - math.pi) * 0.134
    back = 0.5 - 0.5 * y / 0.134
    collar.append((x, y - 0.012 + 0.012 * (1 - back), -0.052 + back * 0.066))
FIG.keep("fur", body.tube("collar", collar, [0.022] + [0.037 + 0.010 * math.sin(math.pi * k / 20) for k in range(1, 20)] + [0.022], 10, flat=1.10), SPINE, WOOL)
# The wool turns down along the open front, as far as the belt.
for s in (1, -1):
    fall = [on(JACKET, (s * (0.020 + (z + 0.270) * 0.42), 0.22, z), 0.004)[0] for z in (-0.070, -0.130, -0.190, -0.246)]
    ob = body.tube("lapel", body.curve(fall, 4), np.interp(np.linspace(0, 1, 13), (0, 0.4, 1), (0.026, 0.021, 0.008)), 8, flat=0.62)
    FIG.keep("fur", ob, FIG.torso_weights(ob), WOOL)
    m, at = body.frame(outfit.WRIST - outfit.ELBOW), outfit.ELBOW + (outfit.WRIST - outfit.ELBOW) * 0.70
    ring = outfit.mirrored([at + m @ v3((0.053 * math.cos(a), 0.053 * math.sin(a), 0)) for a in [math.tau * k / 14 for k in range(15)]], s)
    FIG.keep("fur", body.tube("cuff", ring, [0.0175] * 15, 8, flat=1.2), {side_of("lower_arm", s): 1.0}, WOOL)

hands = FIG.net(HANDS, "hands", (-0.41, 0.28, -0.07), (0.41, 0.52, 0.16), 0.0032, 1500)
p = clay.points(hands.data)
curl = HANDS.share(p, "curl", 0.008)
FIG.keep("gear", hands, {b + s: k * (p[:, 0] * x > 0) for s, x in ((".R", 1), (".L", -1)) for b, k in (("hand", 1 - curl), ("curl", curl))}, SKIN)
feet = FIG.net(FEET, "feet", (-0.27, 0.16, -0.57), (0.27, 0.44, -0.38), 0.0040, 760)
FIG.keep("gear", feet, {"root": 1.0}, SKIN)
for s in (1, -1):
    for line in TOES:
        FIG.keep("gear", body.tube("claw", body.curve(outfit.mirrored(line, s), 3), np.interp(np.linspace(0, 1, 7), (0, 0.5, 1), (0.0105, 0.0078, 0.0008)), 7), {side_of("curl", s): 1.0}, CLAW)
    for line in CLAWS:
        FIG.keep("gear", body.tube("claw", body.curve(outfit.mirrored(line, s), 3), np.interp(np.linspace(0, 1, 7), (0, 0.5, 1), (0.0125, 0.0090, 0.0008)), 7), {"root": 1.0}, CLAW)
    m, at = body.frame((0, 0.05, -1)), ANKLE + v3((0, 0, 0.026))
    ring = outfit.mirrored([at + m @ v3((0.056 * math.cos(a), 0.056 * math.sin(a), 0)) for a in [math.tau * k / 14 for k in range(15)]], s)
    FIG.keep("gear", body.tube("gaiter", ring, [0.012] * 15, 7), {"root": 1.0}, STRAP)

for line in STRAPS:
    FIG.strap(line, 0.040, 0.0110)
belt = [(0.18 * math.sin(a), 0.16 * math.cos(a), BELT_Z) for a in [math.tau * k / 12 for k in range(12)]]
FIG.strap(belt, 0.052, 0.013, weights={"pelvis": 0.6, "spine_01": 0.4}, loop=True, steps=4)
HIPS = {"pelvis": 0.6, "spine_01": 0.4}
q, n = FIG.on_jacket((0.0, 0.20, BELT_Z), 0.013)
FIG.buckle(q, n, 0.064, 0.060, HIPS)
for s in (1, -1):
    q, n = FIG.on_jacket((s * 0.122, 0.15, -0.215), 0.011)
    FIG.buckle(q, n, 0.040, 0.034, {"spine_01": 1.0})
FIG.pouch((0.160, 0.040, -0.352), HIPS, 1.05)
# Three short blasting sticks in a loop at the left hip, each with its cord.
for i, (dx, dy) in enumerate(((0.0, -0.036), (0.012, 0.0), (0.0, 0.036))):
    q, n = FIG.on_jacket((-0.172 - dx, 0.020 + dy, -0.330), 0.020 + dx)
    low, high = q + v3((0, 0, -0.052)), q + v3((-0.004, 0, 0.058 + 0.008 * i))
    FIG.keep("gear", body.tube("stick", [low, low + (high - low) * 0.5, high], [0.0165] * 3, 12), HIPS, TRIM)
    for end, way in ((low, low - high), (high, high - low)):
        FIG.lathe(end - way / np.linalg.norm(way) * 0.002, way, [(0.0, 0.004), (0.0150, 0.004), (0.0178, 0.001), (0.0178, -0.008), (0.0150, -0.009)], HIPS, BRASS, 12)
    FIG.keep("gear", body.tube("cord", body.curve([high, high + v3((-0.010, 0.004 * i, 0.028)), high + v3((-0.030, 0.012 * i - 0.010, 0.036)), high + v3((-0.040, 0.016 * i - 0.014, 0.020))], 3), [0.0032] * 10, 6), HIPS, CORD)
q, _n = FIG.on_jacket((-0.172, 0.020, -0.330), 0.022)
FIG.keep("gear", body.tube("loop", [q + v3((0.034 * math.cos(a) - 0.006, 0.066 * math.sin(a), -0.006)) for a in [math.tau * k / 16 for k in range(17)]], [0.0085] * 17, 6), HIPS, STRAP)
# The firing key hangs on his breast.
KEY = {"neckwear": 1.0}
hang = [on(BREASTS, (x, 0.2, z), 0.010)[0] for x, z in ((0.072, -0.040), (0.040, -0.082), (0.010, -0.112))]
line = body.curve(hang + [q * v3((-1, 1, 1)) for q in hang[::-1]], 3)
FIG.keep("gear", body.tube("cord", line, [0.0032] * len(line), 6), KEY, CORD)
q, n = on(BREASTS, (0, 0.2, -0.126), 0.013)
m = body.frame(n)
FIG.keep("gear", body.tube("bow", [q + m @ v3((0.0165 * math.cos(a), 0.0165 * math.sin(a), 0)) for a in [math.tau * k / 14 for k in range(15)]], [0.0044] * 15, 7), KEY, BRASS)
FIG.keep("gear", body.tube("shank", [q + v3((0, 0, -0.014)), q + v3((0, 0, -0.058))], [0.0046, 0.0040], 8), KEY, BRASS)
for z, w in ((-0.046, 0.016), (-0.056, 0.012)):
    FIG.keep("gear", body.tube("bit", [q + v3((0, 0, z)), q + v3((w, 0, z))], [0.0036, 0.0036], 6), KEY, BRASS)

# ---------------------------------------------------------------- wings and tail

PRIMARY, COVERT, BAND = 1.0, 2.0, 3.0
for s in (1, -1):
    wing, pinion = side_of("wing", s), side_of("pinion", s)
    for i in range(8):
        t = i / 7
        root = v3((0.292 + 0.092 * t, 0.060 + 0.120 * t, -0.098 - 0.026 * t - 0.0035 * i))
        way = v3((-0.02 + 0.20 * t, -1.0, -0.16 - 0.16 * t))
        blend = lambda p, _leaf, t=t: {wing: 1 - t * ramp(p[:, 1], 0.10, -0.06), pinion: t * ramp(p[:, 1], 0.10, -0.06)}
        FIG.vane(*outfit.mirrored([root, way, (0.62, 0.10, 1.0)], s), 0.250 + 0.190 * t ** 0.8, 0.060, blend, PRIMARY, droop=0.10, blunt=0.62, rows=6, bow=-s * 0.05)
    for row, (count, long_, back, lift) in enumerate(((6, 0.150, 0.0, 0.016), (5, 0.105, 0.050, 0.030))):
        for i in range(count):
            t = i / (count - 1)
            root = v3((0.288 + 0.106 * t, 0.075 + back + 0.115 * t, -0.090 - 0.030 * t + lift - 0.003 * i))
            FIG.vane(*outfit.mirrored([root, (0.02 + 0.22 * t, -1.0, -0.22 - 0.10 * t), (0.62, 0.15, 1.0)], s), long_, 0.056, {wing: 1.0}, COVERT, droop=0.12, blunt=0.55, rows=5)
for i in range(11):
    t = i / 5 - 1
    side = "fan.R" if t > 0 else "fan.L"
    fan = lambda p, leaf, t=t, side=side: {"tail.01": (1 - abs(t)) * (1 - ramp(leaf[:, 0], 0.25, 0.75) * 0.6), side: np.full(len(p), abs(t), F), "tail.02": (1 - abs(t)) * ramp(leaf[:, 0], 0.25, 0.75) * 0.6}
    FIG.vane((0.034 * t, -0.150, -0.268 - 0.012 * abs(t) - 0.002 * (i % 2)), (0.42 * t, -1.0, -0.26), (0.30 * t, 0, 1.0), 0.500 - 0.040 * t * t, 0.078, fan, BAND, droop=0.10, blunt=0.84, rows=7, bow=0.06 * t)
for x in (-0.050, 0.0, 0.050):
    FIG.vane((x, -0.140, -0.238), (x * 2, -1.0, -0.34), (x, 0, 1.0), 0.165, 0.080, {"tail.01": 1.0}, COVERT, droop=0.10, blunt=0.6, rows=6)
FIG.say("hard parts")
FIG.join(small=(TROUSER,), fine=(VANE, HORN))

# ---------------------------------------------------------------- paint

if not FIG.grey:
    SLATE, INK, WHITE, BUFF, RUST, CREAM, GOLD = [srgb(h) for h in ("52657c", "1a181c", "f6eedd", "dca767", "b4562a", "ecd9b4", "eaa52c")]
    sheet = FIG.fur_sheet()
    p, n, tag = sheet.p, sheet.n, sheet.tag
    q, wobble = fold(p), (noise(p, 0.012) - 0.5) * 0.014 + (noise(p, 0.035) - 0.5) * 0.012
    col, long_ = np.tile(WHITE, (len(p), 1)).astype(F), np.full(len(p), 0.012, F)
    of = lambda *parts: np.isin(tag, parts)
    # the cap: slate from the brow back, a rust spot in it, a buff nape streaked with it
    cap = ramp(p[:, 2] + wobble * 1.6 + 0.052 * ramp(p[:, 1], 0.00, -0.12), 0.226, 0.242) * ramp(p[:, 2] + wobble * 0.5 - 0.9 * np.maximum(p[:, 1] - 0.13, 0), 0.195, 0.215)
    c = lay(col, BUFF, ramp(-p[:, 1] + wobble, 0.028, 0.060) * 0.9)
    c = lay(c, SLATE, cap)
    c = lay(c, RUST, near((p - v3((0, -0.050, 0.310))) / v3((1.0, 1.35, 1.0)), (0, 0, 0), 0.058 + 0.0, 0.25))
    c = lay(c, SLATE, ramp(noise(p * v3((1, 1, 0.25)), 0.007), 0.50, 0.66) * ramp(-p[:, 1], 0.05, 0.10) * 0.75)
    # two bars down from each eye: one from its front corner, one behind the cheek
    bar = lambda x0, x1, wide, top, foot: ramp(np.abs(turn_ - (x0 + (x1 - x0) * ramp(p[:, 2], top, foot))) + wobble * 1.2, wide * w_, wide * w_ * 0.72) * ramp(p[:, 2], top + 0.012, top) * ramp(p[:, 2] + wobble, foot - 0.008, foot + 0.010)
    turn_ = np.degrees(np.arctan2(q[:, 0], q[:, 1] + 0.02))
    w_ = 0.42 + 0.70 * ramp(p[:, 2], 0.075, 0.150)
    front = bar(35, 43, 9.0, 0.225, 0.070) * (p[:, 1] > 0.0)
    rear = bar(82, 92, 9.0, 0.236, 0.084)
    c = lay(c, INK, np.maximum(front, rear) * 0.97)
    c = lay(c, INK, near(q, EYE.at, EYE.r + 0.005, 0.20) * 0.8)
    c = lay(c, GOLD, near(q, (0.030, 0.130, 0.206), 0.030, 0.4) * 0.8)
    col[of(SKULL)] = c[of(SKULL)]
    long_[of(SKULL)] = ((0.013 + 0.006 * ramp(-p[:, 1], 0.02, 0.12)) * (1 - 0.8 * near(q, EYE.at, EYE.r + 0.010, 0.35)) * (1 - 0.85 * near(q, (0, 0.140, 0.200), 0.060, 0.5)))[of(SKULL)]
    crown = of(LOCK)
    c = lay(np.tile(SLATE, (len(p), 1)).astype(F), RUST, (np.abs(p[:, 0]) < 0.024) * 0.95)
    col[crown], long_[crown] = c[crown], 0.010
    col[of(BROW)], long_[of(BROW)] = srgb("232a35"), 0.007
    off = length(q - EYE.at) - EYE.r
    across, high = EYE.angles(q)
    ring = lay(np.tile(GOLD, (len(p), 1)).astype(F), INK, ramp(off, 0.0050, 0.0075) * 0.2)
    col[of(LID)], long_[of(LID)] = ring[of(LID)], 0.0
    # the breast: buff, with dark drops in rows
    grid = np.stack([p[:, 0] / 0.030 + 0.5 * (np.floor(p[:, 2] / 0.034) % 2), p[:, 2] / 0.034], 1)
    cell = np.floor(grid)
    shift = np.stack([np.sin(cell[:, 0] * 12.9 + cell[:, 1] * 78.2), np.sin(cell[:, 0] * 39.3 + cell[:, 1] * 11.1)], 1) * 0.12
    drop = np.sqrt((((grid - cell - 0.5 + shift) / v3((0.62, 1.0))) ** 2).sum(1))
    c = lay(np.tile(srgb("efcb96"), (len(p), 1)).astype(F), WHITE, ramp(p[:, 2], -0.12, -0.02) * 0.7)
    c = lay(c, INK, ramp(drop, 0.34, 0.24) * ramp(p[:, 2], -0.030, -0.060) * 0.92)
    col[of(BREAST)], long_[of(BREAST)] = c[of(BREAST)], 0.012
    c = lay(np.tile(CREAM, (len(p), 1)).astype(F), srgb("c79f6a"), noise(p, 0.022) * 0.7)
    col[of(WOOL)], long_[of(WOOL)] = c[of(WOOL)], 0.017
    guides = [((0, 0.13, 0.25), (0, -1, 0.7)), ((0, 0.02, 0.32), (0, -1, 0)), ((0, -0.15, 0.25), (0, -0.4, -1)), ((0, -0.17, 0.10), (0, -0.1, -1)), ((0, 0.10, -0.10), (0, 0.1, -1)), ((0, 0.12, -0.24), (0, 0, -1))]
    for s in (1, -1):
        guides += [((s * 0.12, 0.09, 0.14), (s * 0.5, -0.6, -0.8)), ((s * 0.15, 0.0, 0.20), (s * 0.1, -1, -0.4)), ((s * 0.09, 0.0, 0.02), (s * 0.1, -0.2, -1))]
    comb = clay.flow(p, n, guides, 0.075)
    comb[of(LOCK)] = sheet.way[of(LOCK)]
    FIG.fur_done(sheet, col, long_, comb, lean=0.90, streaks=0.10, curly=(WOOL,))

    def own(s):
        p, k = s.p, s.tag
        q, count = fold(p), len(p)
        plain = lambda h: np.tile(srgb(h), (count, 1)).astype(F)
        t, a, look = s.leaf.T
        a = np.clip(a, -1, 1)
        barb = 0.90 + 0.20 * (0.5 + 0.5 * np.sin((t * 1.0 - np.abs(a) * 0.09) * 420)) * (0.4 + 0.6 * noise(p, 0.012))
        edge_ = ramp(np.abs(a), 0.78, 1.0)
        flight = lay(plain("39434f"), srgb("5d6b7b"), noise(p, 0.05) * 0.5)
        flight = lay(flight, srgb("d6c2a0"), ramp(np.sin(t * 34.0), 0.55, 0.85) * ramp(a * np.where(p[:, 0] > 0, 1, -1), 0.10, -0.35) * ramp(t, 0.20, 0.35) * 0.65)
        flight = lay(flight, srgb("e8dcc4"), np.maximum(edge_ * 0.35, ramp(t, 0.955, 0.985)))
        cover = lay(plain("647b95"), srgb("8398ae"), noise(p, 0.03) * 0.6)
        cover = lay(cover, INK, ramp(length(np.stack([(t - 0.74) * 2.2, a, a * 0], 1)), 0.46, 0.34))
        cover = lay(cover, srgb("b9c4cc"), edge_ * 0.35)
        steer = lay(plain("bd6030"), srgb("d98849"), noise(p, 0.04) * 0.5)
        steer = lay(steer, INK, ramp(np.sin(t * 42.0), 0.82, 0.96) * ramp(np.abs(a), 0.15, 0.5) * (t < 0.70) * 0.55)
        steer = lay(steer, INK, ramp(t, 0.745, 0.765) * ramp(t, 0.945, 0.930))
        steer = lay(steer, WHITE, ramp(t, 0.935, 0.950))
        c = np.where((look < 1.5)[:, None], flight, np.where((look < 2.5)[:, None], cover, steer)) * barb[:, None]
        c = lay(c, srgb("cdb994"), ramp(np.abs(a), 0.075, 0.035) * ramp(t, 0.92, 0.4) * 0.6)
        on_ = k == VANE
        s.col[on_], s.rough[on_] = c[on_], 0.62
        # the beak: gold at its root, slate towards the hook
        horn = lay(plain("8d9fb0"), srgb("22252c"), ramp(p[:, 1] - 0.5 * (p[:, 2] - 0.20), 0.172, 0.226))
        horn = lay(horn, GOLD, np.maximum(ramp(p[:, 1] + 0.25 * (0.20 - p[:, 2]), 0.166, 0.158), ramp(p[:, 2], 0.182, 0.176) * ramp(p[:, 1], 0.180, 0.150)))
        horn = lay(horn, INK, near(q, (0.026, 0.168, 0.224), 0.010, 0.4) * 0.9)
        s.col[k == HORN], s.rough[k == HORN] = horn[k == HORN], 0.26
        s.col[k == CLAW], s.rough[k == CLAW] = INK, 0.24
        # the mantle: dark bars across the back and the shoulders of the jacket
        bars = ramp(np.sin((p[:, 2] + 0.25 * np.abs(np.abs(((p[:, 0] / 0.085) % 1.0) - 0.5)) * 0.085) / 0.058 * math.tau), 0.42, 0.62) * ramp(-p[:, 1], 0.00, 0.05) * ramp(p[:, 2], -0.27, -0.23)
        jacket = k == CANVAS
        s.col[jacket] = lay(s.col, srgb("40302a"), bars * 0.75)[jacket]
        stripe = ramp(np.sin(np.abs(p[:, 0]) / 0.026 * math.tau), 0.25, 0.45)
        # On the outer side of the thigh, where those would swirl, the stripes run along the leg by height.
        outer = ramp(np.abs(s.n[:, 0]), 0.62, 0.74)
        stripe = stripe * (1 - outer) + ramp(np.sin((p[:, 2] + 0.12 * p[:, 1]) / 0.026 * math.tau), 0.25, 0.45) * outer
        legs = k == TROUSER
        s.col[legs] = lay(s.col, srgb("7d8b98"), stripe * 0.75)[legs]
        paper = k == TRIM
        s.col[paper] = lay(s.col, srgb("6a4a2a"), ramp(np.sin(p[:, 2] * 190), 0.86, 0.95) * 0.8)[paper]

    FIG.paint_gear({CANVAS: ("a05a2e", "cf9560"), TROUSER: ("39485a", "7e8f9e"), TRIM: ("d9b36a", "f0dba8"), STRAP: ("46291a", "9c6f45"), BRASS: ("a9803a", "e0bf78", "4a3a22"),
                    STEEL: ("82807b", "c9c6be", "6a4127"), SKIN: ("e6a231", "a8641c", 0.44), LINER: ("141214", "141214", 0.5), TONGUE: ("b4606a", "8a3c48", 0.35), CORD: ("2b2320", "54443a", 0.8),
                    CLAW: ("1a181c", "1a181c", 0.24), HORN: ("8d9fb0", "8d9fb0", 0.26), VANE: ("555555", "555555", 0.6)}, own)

FIG.finish(None, None if "still" in sys.argv else kest_moves.stage(FIG.at))
