"""Tarn, tiger and wrecker.

QUARRY=<folder of CC0 scans> blender -b -P tarn.py -- sew top|trousers <out glb>      hangs the clothes, a minute or two each
QUARRY=<folder of CC0 scans> blender -b -P tarn.py -- <old pilot glb> <out glb> [texture size, 0 for grey clay]

What makes him a tiger at 20 metres: a ruff that is widest below the ears, white over the eyes and on the deep square muzzle,
black bars across orange on brow, cheeks, arms and tail. The ears are small and round and stand low and far apart.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import numpy as np

import body
import clay
import seated as kit
import seated_moves as moves
import tarn_moves
from clay import Clay, F, egg, lay, length, limb, near, noise, path, ramp, rot, srgb, v3

ARGS = sys.argv[sys.argv.index("--") + 1:]

EYE, EYE_R = (0.083, 0.126, 0.232), 0.0445
EYE_TURN = rot(z=-9) @ rot(x=-2)
# Where the ruff leaves the face, from under the ear down to the throat.
RUFF = [(0.148, -0.030, 0.258), (0.190, -0.030, 0.205), (0.204, -0.018, 0.146), (0.192, 0.000, 0.090), (0.150, 0.026, 0.048), (0.090, 0.050, 0.020)]


def head_clay():
    """Broad and flat above, a long straight nose, a muzzle as deep as it is wide with the chin under the nose, no neck to be seen."""
    c = Clay()
    c.add(egg((0, -0.026, 0.226), (0.172, 0.168, 0.126)))
    c.add(egg((0.106, 0.010, 0.156), (0.100, 0.114, 0.104)), 0.07)
    c.add(path(RUFF, [0.034, 0.044, 0.050, 0.050, 0.044, 0.036]), 0.06)
    c.add(limb((0, 0.10, 0.176), (0, 0.230, 0.166), 0.092, 0.076), 0.06, "muzzle")
    c.add(egg((0.043, 0.262, 0.153), (0.056, 0.058, 0.047)), 0.016, "muzzle")
    c.add(limb((0, 0.090, 0.266), (0, 0.296, 0.226), 0.056, 0.034), 0.045, "muzzle")
    c.add(path([(0.030, 0.158, 0.272), (0.082, 0.150, 0.285), (0.128, 0.110, 0.276)], [0.012, 0.013, 0.007]), 0.022)
    c.add(path([(0.044, 0.160, 0.202), (0.086, 0.166, 0.191), (0.132, 0.122, 0.200)], [0.010, 0.014, 0.012]), 0.018)
    c.add(limb((0, -0.050, 0.12), (0, -0.03, -0.05), 0.142, 0.146), 0.08, "neck")
    c.cut(egg(EYE, (EYE_R + 0.0012,) * 3), 0.003)
    return c


def jaw_clay():
    return Clay().add(limb((0, 0.05, 0.096), (0, 0.232, 0.100), 0.074, 0.048, flat=0.72)).add(egg((0, 0.256, 0.088), (0.046, 0.036, 0.033)), 0.02)


def vest_clay():
    c = Clay()
    c.add(limb((0, -0.012, -0.34), (0, -0.012, -0.12), 0.206, 0.204, flat=0.86, up=(0, 1, 0)))
    c.add(egg((0, 0.056, -0.235), (0.178, 0.150, 0.150)), 0.05)
    c.add(limb((0, -0.012, -0.072), (0.190, -0.004, -0.092), 0.124, 0.112), 0.07)
    c.add(limb((0.19, 0.004, -0.095), (0.330, 0.170, -0.118), 0.112, 0.094), 0.03, "arm")
    c.add(egg((0, 0.005, -0.365), (0.206, 0.182, 0.110)), 0.05)
    return c


def arms_clay():
    """Bare arms, thickest below the elbow."""
    c = Clay()
    c.add(limb((0.185, 0.000, -0.092), (0.352, 0.216, -0.124), 0.092, 0.080))
    c.add(limb((0.352, 0.216, -0.124), (0.333, 0.350, -0.006), 0.084, 0.058), 0.05)
    c.add(egg((0.356, 0.262, -0.090), (0.078, 0.084, 0.078)), 0.04)
    c.add(limb((0.333, 0.350, -0.006), (0.328, 0.388, 0.040), 0.057, 0.052), 0.03)
    return c


CLAWS = []


def paws_clay():
    """A heavy paw round the lever: a broad palm and four thick toes, each with a short claw."""
    c = Clay()
    c.add(egg((0.326, 0.402, 0.060), (0.056, 0.044, 0.068)))
    CLAWS.clear()
    for i, z in enumerate((0.004, 0.041, 0.078, 0.112)):
        k = -abs(i - 1.5) * 0.008
        line = [(0.360, 0.420 + k, z), (0.360, 0.470 + k, z - 0.002), (0.322, 0.494 + k, z - 0.005)]
        c.add(path(line, [0.0225, 0.0235, 0.0225]), 0.006, "curl")
        CLAWS.append([v3(line[1]) * 0.15 + v3(line[2]) * 0.85 + v3((0, 0, 0.004)), v3((0.290, 0.500 + k, z - 0.004)), v3((0.274, 0.478 + k, z - 0.012))])
    c.add(path([(0.304, 0.392, 0.094), (0.280, 0.418, 0.120), (0.290, 0.452, 0.132)], [0.026, 0.023, 0.020]), 0.012, "curl")
    return c


HEAD, JAW, VEST, TROUSERS, ARMS, PAWS = head_clay(), jaw_clay(), vest_clay(), kit.trousers_clay(1.10), arms_clay(), paws_clay()
SASH = [(-0.150, 0.080, -0.030), (-0.090, 0.17, -0.105), (0.020, 0.20, -0.180), (0.120, 0.17, -0.262), (0.190, 0.06, -0.300)]
SASH_BACK = [(-0.150, 0.080, -0.030), (-0.150, -0.03, 0.020), (-0.095, -0.15, -0.060), (0.010, -0.20, -0.165), (0.130, -0.15, -0.262), (0.190, -0.04, -0.300)]
SHOULDER = v3((0.190, 0.000, -0.095)), v3((0.352, 0.216, -0.124))

if ARGS[0] == "sew":
    stem = os.path.splitext(ARGS[2])[0]
    if ARGS[1] == "trousers":
        kit.sew_trousers(stem + "_trousers.npz", TROUSERS)
    else:
        out_of = lambda p: (np.abs(p[:, 0]) > 0.15) * kit.along(p, *SHOULDER) + (np.abs(p[:, 0]) <= 0.15) * -1.0
        kit.sew_top(stem + "_top.npz", VEST, TROUSERS, ((0, 0.035, 0.050), (0.150, 0.165, 0.110)), [SASH, SASH_BACK],
                    (lambda p: out_of(p) < 0.38, lambda p: ramp(out_of(p), 0.16, 0.30)))
    sys.exit(0)

BROWS = {"rest": ((0.2960, 0.3060, 0.2980), (0.2990, 0.3110, 0.3040)),
         "blink": ((0.2870, 0.2960, 0.2920), (0.2870, 0.2980, 0.2950)),
         "wince_squint": ((0.2760, 0.2830, 0.2850), (0.2760, 0.2840, 0.2860)),
         "cheer_grin": ((0.2960, 0.3080, 0.3030), (0.2980, 0.3110, 0.3060)),
         "brace_grimace": ((0.2680, 0.2850, 0.2980), (0.2680, 0.2850, 0.2980)),
         "shout_open": ((0.2780, 0.2960, 0.3060), (0.2780, 0.2970, 0.3070)),
         "species_quirk": ((0.2800, 0.2890, 0.2880), (0.2960, 0.3110, 0.3070))}
me = kit.Figure("tarn", *ARGS[:2], int(ARGS[2]) if len(ARGS) > 2 else 1024, HEAD, JAW, (EYE, EYE_R, EYE_TURN),
                ((8, 24, 6), (-6, -9, 5), (2, 10, 7)), (-10, 24, 4), BROWS, brow=(0.030, 0.088, 0.0105), worn={"goggles": "WornCap"}, head_size=1.52, muzzle=0.74)
me.set_faces((0.074, 0.200, 0.124), (0.108, 0.110, 0.168), smile=(0.006, 0.012, 0.006))
for s in (1, -1):
    me.place_bone(kit.side_of("ear", s), (s * 0.128, -0.036, 0.300))
TAIL = [(0.02, -0.15, -0.300), (0.17, -0.27, -0.290), (0.34, -0.34, -0.215), (0.465, -0.335, -0.075), (0.505, -0.300, 0.085), (0.490, -0.270, 0.225), (0.520, -0.245, 0.335), (0.575, -0.225, 0.392)]
me.place_bone("tail.01", TAIL[0])
me.place_bone("tail.02", TAIL[3])

# ---------------------------------------------------------------- fur
head = HEAD.mesh("head", (-0.28, -0.23, -0.12), (0.28, 0.36, 0.40), 0.0045, 2100)
me.keep(me.fur, head, me.head_weights(clay.points(head.data)), kit.HEAD, me.face)
me.keep(me.fur, JAW.mesh("jaw", (-0.10, -0.04, 0.02), (0.10, 0.32, 0.18), 0.004, 260), {"jaw": 1.0}, kit.JAW, me.jaws(26, 3, 5))
for s in (1, -1):
    me.round_ear(s, (0.120, -0.036, 0.276), (0.222, -0.054, 0.366), (0.42, 0.90, 0.10), 0.056, 0.030)
me.tail(TAIL, [0.052, 0.054, 0.053, 0.052, 0.051, 0.052, 0.050, 0.020], 12, 4)
arms = ARMS.mesh("arms", (-0.47, -0.12, -0.23), (0.47, 0.46, 0.12), 0.005, 1500)
me.keep(me.fur, arms, me.torso_weights(clay.points(arms.data), True, 0.024), kit.ARM)
paws = PAWS.mesh("paws", (-0.42, 0.28, -0.07), (0.42, 0.54, 0.18), 0.0034, 1500)
me.keep(me.fur, paws, me.hand_weights(paws, PAWS.share(clay.points(paws.data), "curl", 0.010)), kit.ARM)
dice = np.random.default_rng(23)
row = body.curve(RUFF, 8)
for s in (1, -1):
    for count, back_, long_, wide in ((7, 0.0, 0.080, 0.056), (6, -0.062, 0.076, 0.060)):  # the edge of the face, and a second row behind it
        for i in range(count):
            t = (i + 0.35 + 0.35 * (back_ < 0)) / count
            at, n = me.on(HEAD, row[int(t * (len(row) - 1))] * v3((s * 1.2, 1, 1)) + v3((0, back_, 0)))
            j = dice.uniform(-1, 1, 3)
            me.lock(at - n * 0.030, (s * (0.80 - 0.45 * t + 0.10 * j[0]), -0.62 + 0.30 * t + 0.08 * j[1], -0.10 - 0.95 * t + 0.10 * j[2]), long_ * (0.85 + 0.40 * math.sin(math.pi * min(1, t * 1.15)) + 0.12 * j[0]),
                    wide * (1 + 0.10 * j[1]), (s * -0.16, -0.10, -0.30), {"head": 1.0})
for x, y, z, ln, wide, out in ((-0.150, 0.060, 0.050, 0.070, 0.050, -0.45), (-0.098, 0.095, 0.050, 0.104, 0.046, -0.25), (-0.040, 0.125, 0.052, 0.086, 0.050, -0.30), (0.022, 0.132, 0.048, 0.128, 0.050, 0.08), (0.080, 0.110, 0.050, 0.080, 0.050, 0.10), (0.128, 0.080, 0.050, 0.100, 0.044, 0.35), (0.168, 0.052, 0.050, 0.066, 0.048, 0.50),
                               (-0.070, 0.135, 0.062, 0.070, 0.044, 0.15), (-0.008, 0.150, 0.060, 0.084, 0.042, -0.20), (0.052, 0.140, 0.062, 0.076, 0.044, 0.30), (0.108, 0.115, 0.062, 0.062, 0.040, -0.10), (-0.128, 0.095, 0.062, 0.064, 0.042, -0.15)):  # white hair in two rows that hangs into the open collar
    at, n = me.on(HEAD, (x, y, z))
    me.lock(at - n * 0.006, (x + out * 0.6, 0.80, -1.0), ln, wide, (-out * 0.12, -0.16, -0.12), {"head": 1.0}, flat=0.42)
for x, z, ln, out in ((-0.128, 0.085, 0.078, -0.5), (-0.066, 0.070, 0.100, -0.1), (-0.010, 0.088, 0.070, 0.3), (0.052, 0.066, 0.104, -0.1), (0.122, 0.084, 0.082, 0.4), (-0.095, 0.135, 0.070, -0.2), (0.028, 0.140, 0.074, 0.1), (0.092, 0.150, 0.066, 0.3)):  # the nape
    at, n = me.on(HEAD, (x, -0.20, z))
    me.lock(at - n * 0.018, (out, -0.24, -1.0), ln, 0.056, (0.05, 0.04, 0), {"head": 1.0})
me.sight(0.35)
me.say("fur bodies")

# ---------------------------------------------------------------- clothes and tools
me.top(2000, VEST)
me.legs(1000, 800)
for line in (SASH, SASH_BACK):
    me.strap(line, 0.062, 0.014, kit.STRAP, steps=4)
me.belt(0.066)
q, n = me.on(me.casts[kit.CLOTH], (0.0, 0.22, kit.BELT_Z), 0.016)
me.buckle(q, n, 0.084, 0.070, {"pelvis": 0.6, "spine_01": 0.4}, 0.0060)
q, n = me.on(me.casts[kit.CLOTH], (0.020, 0.20, -0.180), 0.018)
me.buckle(q, n, 0.060, 0.074, {"spine_01": 0.5, "spine_02": 0.5}, 0.0055)
for x in (1, -1):
    me.pouch((x * 0.200, 0.030, -0.352), (0.030, 0.044, 0.040))
WRIST = Clay().add(limb((0.342, 0.300, -0.050), (0.330, 0.372, 0.022), 0.0665, 0.0590))
for s in (1, -1):  # a leather cuff, riveted
    ends, m = (v3((0.341, 0.306, -0.046)), v3((0.330, 0.372, 0.020))), body.frame((-0.011, 0.066, 0.066))
    rows = [(ends[0] + (ends[1] - ends[0]) * t + m @ v3((r * math.cos(a), r * math.sin(a), 0))) * v3((s, 1, 1))
            for t, r in ((0.02, 0.060), (0.0, 0.0705), (0.10, 0.0745), (0.90, 0.0685), (1.0, 0.0650), (0.98, 0.052)) for a in [math.tau * k / 18 for k in range(18)]]
    me.keep(me.gear, body.outward(body.obj("cuff", rows, body.net((6, 18), close_u=True))), {kit.side_of("lower_arm", s): 0.8, kit.side_of("hand", s): 0.2}, kit.GLOVE)
    for k in range(5):
        a = math.tau * (k + 0.3) / 9
        out = m @ v3((math.cos(a), math.sin(a), 0))
        me.keep(me.gear, body.lathe("stud", ((ends[0] + ends[1]) / 2 + out * 0.069) * v3((s, 1, 1)), out * v3((s, 1, 1)), [(0.0085, 0.0), (0.0075, 0.005), (0.0, 0.0075)], 6), {kit.side_of("lower_arm", s): 0.8, kit.side_of("hand", s): 0.2}, kit.STEEL)
    for nail in CLAWS:
        me.keep(me.gear, body.tube("claw", body.curve([q * v3((s, 1, 1)) for q in nail], 2), (0.0125, 0.0120, 0.0100, 0.0060, 0.0010), 6, flat=0.75), {kit.side_of("curl", s): 1.0}, kit.CLAW)

# his old wrecker's cap: a soft crown with a strap, pushed back between the ears, the peak turned up
CAP = {"goggles": 1.0}
cap_at, cap_up = v3((0, -0.066, 0.318)), kit.way((0, -0.36, 1.0))
m = body.frame(cap_up)
rows, sides = [], 24
for r, h, drop in ((0.094, -0.012, 0), (0.105, -0.010, 0), (0.106, 0.018, 0), (0.117, 0.030, 0.004), (0.119, 0.046, 0.008), (0.098, 0.064, 0.010), (0.050, 0.070, 0.006), (0.004, 0.071, 0)):
    for k in range(sides):
        a = math.tau * k / sides
        puff = drop * (math.sin(a * 6 + 0.6) * 0.6 - 0.8 * (math.cos(a - 2.2) > 0.4))
        rows.append(cap_at + m @ v3((r * 1.04 * math.cos(a), r * 0.96 * math.sin(a), h + puff)))
me.keep(me.gear, body.outward(body.obj("cap", rows, body.net((8, sides), close_u=True) + [tuple(range(7 * sides, 8 * sides))])), CAP, kit.FELT)
band = [cap_at + m @ v3((0.1085 * 1.04 * math.cos(a), 0.1085 * 0.96 * math.sin(a), 0.006)) for a in [math.tau * k / 24 for k in range(25)]]
rows = [q + (q - cap_at - m[:, 2] * 0.006) / 0.108 * d + m[:, 2] * h for q in band for d, h in ((-0.004, -0.013), (0.003, -0.012), (0.003, 0.012), (-0.004, 0.013))]
me.keep(me.gear, body.outward(body.obj("capband", rows, body.net((25, 4), close_u=True))), CAP, kit.STRAP)
peak = []
for inner, lift in ((0.100, -0.006), (0.128, 0.014), (0.150, 0.040), (0.150, 0.046), (0.126, 0.021), (0.100, 0.002)):
    for k in range(13):
        a = math.radians(90 + (k / 12 * 2 - 1) * 62)
        reach = 0.104 + (inner - 0.104) * (1 - abs(k / 12 * 2 - 1) ** 2.6)
        peak.append(cap_at + m @ v3((reach * 1.04 * math.cos(a), reach * math.sin(a), lift * (1 - 0.6 * abs(k / 12 * 2 - 1) ** 2))))
flat = m[:, 1]  # the peak points ahead
if flat[1] < 0:
    peak = [q - 2 * m[:, 1] * float((q - cap_at) @ m[:, 1]) for q in peak]
me.keep(me.gear, body.outward(body.obj("peak", peak, body.net((6, 13), close_v=True))), CAP, kit.GLOVE)
for s in (1, -1):
    q = cap_at + m @ v3((s * 0.114, 0.0, 0.006))
    me.keep(me.gear, body.lathe("capstud", q, m @ v3((s, 0, 0)), [(0.011, -0.004), (0.011, 0.002), (0.0, 0.006)], 8), CAP, kit.BRASS)

# nose, tongue, fangs, whiskers
nose = Clay().add(egg((0.016, 0.316, 0.216), (0.028, 0.020, 0.0165))).add(egg((0, 0.322, 0.198), (0.014, 0.017, 0.020)), 0.014).cut(egg((0.0200, 0.336, 0.208), (0.0080, 0.011, 0.0058), rot(z=-30)), 0.003)
me.keep(me.gear, nose.mesh("nose", (-0.06, 0.28, 0.16), (0.06, 0.36, 0.25), 0.0022, 380), {"snout": 1.0}, kit.NOSE)
for s in (1, -1):
    me.keep(me.gear, body.tube("fang", [(s * 0.036, 0.270, 0.136), (s * 0.037, 0.274, 0.114), (s * 0.036, 0.270, 0.094)], [0.0080, 0.0062, 0.0008], 7), {"head": 1.0}, kit.TOOTH)
    me.keep(me.gear, body.tube("fang", [(s * 0.026, 0.262, 0.104), (s * 0.0265, 0.264, 0.118), (s * 0.026, 0.262, 0.130)], [0.0060, 0.0048, 0.0006], 6), {"jaw": 1.0}, kit.TOOTH, me.jaws(26, 3, 5))
me.whiskers([((0.074 + 0.004 * (i % 2), 0.282 - 0.013 * i, 0.148 + 0.010 * (i % 3)), (1.0, 0.10 - 0.12 * i, 0.12 - 0.14 * (i % 3)), 0.120 + 0.012 * i) for i in range(5)], 0.0016)
tongue = Clay().add(limb((0, 0.08, 0.120), (0, 0.232, 0.116), 0.040, 0.028, flat=0.35))
me.keep(me.gear, tongue.mesh("tongue", (-0.06, 0.03, 0.06), (0.06, 0.27, 0.16), 0.004, 120), {"jaw": 1.0}, kit.TONGUE, me.jaws(26, 3, 5))
me.say("hard parts")
me.dress()

# ---------------------------------------------------------------- paint
ORANGE, DEEP, PALE, WHITE, CREAM, BLACK, PINK = [srgb(h) for h in ("cf5c10", "a03f0a", "e07c26", "fff2dc", "ecd2a4", "1c1512", "c9796b")]
# Bars on the right half of the head, along the skin: (points, half the width). The left half has the same, shaken by other noise.
FACE_BARS = [
    ([(-0.02, 0.12, 0.345), (0.030, 0.125, 0.340), (0.070, 0.105, 0.335)], 0.0075), ([(-0.02, 0.150, 0.325), (0.018, 0.150, 0.322), (0.040, 0.142, 0.326)], 0.0060),
    ([(0.110, 0.110, 0.310), (0.132, 0.075, 0.312), (0.146, 0.035, 0.308)], 0.0070), ([(0.132, 0.112, 0.272), (0.158, 0.070, 0.278), (0.176, 0.020, 0.272)], 0.0085),
    ([(0.136, 0.110, 0.232), (0.170, 0.066, 0.236), (0.196, 0.010, 0.222)], 0.0095), ([(0.124, 0.130, 0.196), (0.164, 0.085, 0.188), (0.204, 0.024, 0.164)], 0.0095),
    ([(0.118, 0.128, 0.158), (0.160, 0.092, 0.140), (0.206, 0.030, 0.108)], 0.0100), ([(0.106, 0.126, 0.116), (0.140, 0.095, 0.092), (0.186, 0.040, 0.056)], 0.0090),
    ([(0.070, 0.118, 0.070), (0.100, 0.100, 0.048), (0.140, 0.060, 0.022)], 0.0070),
]
BACK_BARS = [([(x0, -0.17, z), (0.085, -0.17, z - 0.012 - 0.004 * i), (0.165, -0.10, z - 0.045)], w) for i, (x0, z, w) in enumerate(((-0.03, 0.262, 0.0110), (0.022, 0.222, 0.0100), (-0.03, 0.180, 0.0115), (0.030, 0.138, 0.0100)))]
FACE_BARS, BACK_BARS = [[([me.on(HEAD, q)[0] for q in body.curve(points, 3)], wide * 1.22) for points, wide in rows] for rows in (FACE_BARS, BACK_BARS)]


def coat(sheet, q, soft):
    p, n, tag = sheet.p, sheet.n, sheet.tag
    col, ln = np.tile(ORANGE, (len(p), 1)).astype(F), np.full(len(p), 0.020, F)
    shake = (noise(p + 3, 0.030) - 0.5) * 0.010 + (noise(p, 0.009) - 0.5) * 0.004
    moved = q + np.stack([noise(p, 0.05) - 0.5, noise(p + 9, 0.05) - 0.5, noise(p + 17, 0.05) - 0.5], 1) * 0.022
    head_ = tag == kit.HEAD
    mix = lay(col, DEEP, near(q, (0, 0.20, 0.25), 0.070, 0.9) * 0.30 + ramp(p[:, 2], 0.26, 0.34) * ramp(p[:, 1], -0.06, 0.06) * 0.25)
    mix = lay(mix, PALE, ramp(-p[:, 1], -0.02, 0.10) * 0.55)
    white = near(q, (0.082, 0.140, 0.300), 0.046, 0.35)  # over the eye
    white = np.maximum(white, ramp(p[:, 2] + soft, 0.188 + 0.020 * ramp(q[:, 0], 0.10, 0.17), 0.168 + 0.020 * ramp(q[:, 0], 0.10, 0.17)))  # muzzle, cheeks, chin, throat
    white = np.maximum(white, near(q, (0.098, 0.150, 0.180), 0.044, 0.5))
    white *= 1 - ramp(-p[:, 1] + soft, 0.035, 0.065)
    white *= 1 - near(q, (0, 0.265, 0.235), 0.044, 0.5) * 0.8
    mix = lay(mix, WHITE, white)
    skin = mix.copy()
    for points, wide in FACE_BARS + BACK_BARS:
        mix = lay(mix, BLACK, kit.bar(moved, points, wide, shake * 0.5) * 0.96)
    for i in range(4):  # rows of dark dots where the whiskers stand
        mix = lay(mix, BLACK, near(q, (0.062 + 0.006 * (i % 2), 0.300 - 0.018 * i, 0.150 + 0.012 * (i % 2)), 0.0050, 0.5) * 0.7)
    mix = lay(mix, BLACK, near(q, EYE, EYE_R + 0.011, 0.35) * 0.85)
    mix = lay(mix, BLACK, kit.bar(q, [(0.050, 0.164, 0.216), (0.040, 0.196, 0.202), (0.036, 0.214, 0.182)], 0.0052) * 0.9)  # the tear line
    mix = me.lips(p, q, mix, BLACK, 0.062, ((0.0, 0.018, 0.038, 0.058, 0.076, 0.100), (0.142, 0.128, 0.119, 0.124, 0.136, 0.152)), 0.200, 0.0050)
    col[head_] = mix[head_]
    long_ = 0.016 + 0.014 * near(q, (0.190, -0.020, 0.130), 0.120, 0.8) + 0.010 * ramp(p[:, 2], 0.07, 0.03) + 0.006 * ramp(-p[:, 1], 0.02, 0.12)
    long_ *= 1 - 0.45 * ramp(p[:, 1], 0.10, 0.22)
    long_ *= 1 - 0.75 * near(q, EYE, EYE_R + 0.010, 0.35)
    long_ *= 1 - near(q, (0, 0.322, 0.206), 0.044, 0.45)
    lip = np.abs(JAW.dist(p))
    long_ *= (ramp(lip, 0.0015, 0.009) * 0.85 + 0.15) * (1 - ramp(JAW.dist(p), 0.0, -0.004))
    ln[head_] = long_[head_]
    k = tag == kit.JAW
    col[k] = lay(np.tile(WHITE, (len(p), 1)).astype(F), BLACK, ramp(HEAD.dist(p), 0.0045, 0.0015) * ramp(p[:, 1], 0.200, 0.222))[k]
    ln[k] = (0.013 * ramp(HEAD.dist(p), 0.0, 0.010))[k]
    k = tag == kit.EAR
    r = length((p - v3((0.168, -0.060, 0.345)) * np.stack([np.sign(p[:, 0]), np.ones(len(p)), np.ones(len(p))], 1)))
    back_ = lay(np.tile(BLACK, (len(p), 1)).astype(F), WHITE, ramp(r + soft, 0.030, 0.022))  # the white spot on a black ear
    back_ = lay(back_, ORANGE, ramp(p[:, 2] + soft, 0.312, 0.298))
    front = lay(np.tile(CREAM, (len(p), 1)).astype(F), srgb("6b4030"), near(q, (0.150, -0.04, 0.325), 0.034, 0.8) * 0.7)
    col[k] = (back_ + (front - back_) * sheet.inside[:, None])[k]
    ln[k] = (0.010 + sheet.inside * 0.014)[k]
    k = tag == kit.LOCK
    ruff = lay(np.tile(ORANGE, (len(p), 1)).astype(F), PALE, ramp(-p[:, 1], 0.02, 0.12) * 0.6)
    ruff = lay(ruff, WHITE, ramp(p[:, 1] + soft * 2, -0.085, -0.060) * ramp(p[:, 2], 0.262, 0.236))
    ruff = lay(ruff, WHITE, ramp(p[:, 1], 0.03, 0.07))
    for i, z in enumerate((0.226, 0.172, 0.112, 0.052)):  # the bars of the cheek run on into the ruff
        ruff = lay(ruff, BLACK, ramp(np.abs(p[:, 2] + 0.35 * (q[:, 0] - 0.20) - z + shake * 1.5) - 0.0100, 0.003, -0.003) * ramp(q[:, 0], 0.150, 0.172) * ramp(q[:, 0], 0.292 - 0.01 * i, 0.262 - 0.01 * i))
    ruff = np.where(((p[:, 1] < -0.18) & (q[:, 0] < 0.17))[:, None], lay(np.tile(PALE, (len(p), 1)).astype(F), BLACK, ramp(p[:, 2], 0.062, 0.046) * 0.0), ruff)
    col[k], ln[k] = ruff[k], 0.028
    k = tag == kit.BROW
    col[k], ln[k] = lay(np.tile(BLACK, (len(p), 1)).astype(F), DEEP, np.full(len(p), 0.10))[k], 0.010
    k = tag == kit.TAIL
    rings = np.abs(((sheet.run * 7.2 + 0.25 + shake * 8) % 1.0) - 0.5) * 2
    tail_ = lay(np.tile(ORANGE, (len(p), 1)).astype(F), CREAM, ramp(n[:, 2], -0.1, -0.8) * 0.6)
    tail_ = lay(tail_, BLACK, np.maximum(ramp(rings, 0.60, 0.72), ramp(sheet.run + soft, 0.885, 0.900)))
    col[k], ln[k] = tail_[k], 0.017
    k = tag == kit.ARM
    down = kit.along(p, *SHOULDER) * (p[:, 1] < 0.20) + (1 + kit.along(p, kit.WRIST_A, kit.WRIST_B)) * (p[:, 1] >= 0.20)
    arm = lay(np.tile(ORANGE, (len(p), 1)).astype(F), WHITE, ramp(-(q[:, 0] - 0.335) - 0.25 * (p[:, 2] + 0.09) + soft, 0.010, 0.045) * 0.9)
    arm = lay(arm, WHITE, ramp(p[:, 1] + soft, 0.446, 0.466))
    bars = np.abs(((down * 4.6 + shake * 26 + 0.55 * noise(p, 0.09)) % 1.0) - 0.5) * 2
    arm = lay(arm, BLACK, ramp(bars, 0.70, 0.82) * ramp(q[:, 0] - 0.16 * n[:, 0] * np.sign(p[:, 0]) * -1, 0.300, 0.350) * ramp(p[:, 1], 0.395, 0.375))
    toes = ramp(PAWS.share(p, "curl", 0.004), 0.45, 0.0) * 0
    col[k], ln[k] = lay(arm, BLACK, toes)[k], (0.015 - 0.009 * ramp(p[:, 1], 0.37, 0.40))[k]
    k = tag == kit.LID
    lid, short = me.lid_paint(sheet, q, skin, BLACK, lay(skin, DEEP, np.full(len(p), 0.35)))
    col[k], ln[k] = lid[k], short[k]
    return col, ln


GUIDES = [((0, 0.30, 0.20), (0, -1, 0.35)), ((0, 0.20, 0.25), (0, -0.8, 0.5)), ((0, 0.05, 0.36), (0, -1, 0.1)), ((0, -0.15, 0.29), (0, -0.3, -1)), ((0, -0.18, 0.10), (0, -0.1, -1)),
          ((0.05, 0.27, 0.13), (0.6, -1, -0.15)), ((0.14, 0.08, 0.16), (0.65, -0.75, -0.25)), ((0.20, -0.02, 0.12), (0.55, -0.6, -0.65)), ((0.17, 0.0, 0.25), (0.35, -1, -0.35)),
          ((0.08, 0.13, 0.30), (0.4, -0.6, 0.6)), ((0.09, 0.0, 0.02), (0.1, -0.1, -1)), ((0.25, 0.05, -0.05), (0.55, 0.75, -0.1)), ((0.39, 0.25, -0.12), (0.0, 0.7, 0.45)), ((0.33, 0.42, 0.06), (0.1, 0.9, 0.3))]


def own(sheet, q, col, rough, shine):
    p = sheet.p
    k = sheet.tag == kit.CLOTH
    seam = ramp(np.abs(np.abs(p[:, 0]) - 0.012), 0.0018, 0.0009) * (p[:, 1] > 0.05) * (np.mod(p[:, 2], 0.010) < 0.0065)
    yoke = ramp(np.abs(p[:, 2] + 0.120 - 0.012 * np.cos(p[:, 0] * 15)), 0.0018, 0.0009) * (p[:, 1] < -0.04) * (np.mod(p[:, 0], 0.010) < 0.0065)
    col[k] = lay(col, srgb("c9b27a"), np.clip(seam + yoke, 0, 1) * 0.8)[k]
    k = sheet.tag == kit.NOSE
    hole = length((q - v3((0.0200, 0.334, 0.208))) / v3((1.2, 1.6, 1.0)))
    col[k] = lay(col, srgb("3a1a18"), np.maximum(ramp(hole, 0.0075, 0.0045), ramp(p[:, 2], 0.190, 0.182) * 0.7))[k]


if me.size:
    me.paint_fur(coat, GUIDES)
    me.paint_gear({kit.CLOTH: ("55613a", "98a070", 1.0, 0.88), kit.SLACKS: ("4a4038", "8d7d68", 1.0, 0.90), kit.FELT: ("4c6348", "8fa07c", 1.2, 0.90), kit.STRAP: ("5a2f1c", "a8714a", 0.9, 0.50),
                   kit.GLOVE: ("7a4024", "bd8258", 0.8, 0.55), kit.BOOT: ("33241c", "7d5b3f", 0.9, 0.46), kit.SOLE: ("1d1a18", "3a3430", 0.4, 0.85), kit.LINER: ("16110f", "2a201c", 0.2, 0.60),
                   kit.BRASS: ("a9803a", "e0bf78", 0.8, 0.34), kit.STEEL: ("82807b", "c9c6be", 0.8, 0.40), kit.NOSE: ("cf8175", "a85a52", 0.6, 0.42), kit.CLAW: ("efe6d2", "cbbd9c", 0.5, 0.35),
                   kit.TONGUE: ("b4605a", "a4524c", 0.5, 0.40), kit.TOOTH: ("fffaf0", "fff2dc", 0.3, 0.55)}, own)
moves.record(me.rig, tarn_moves.CLIPS, me.head_size, lead=0.12)
me.finish()
