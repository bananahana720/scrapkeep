"""Patch, possum and mender.

blender -b -P patch.py -- sew jacket|trousers <out glb>           hangs the clothes, a minute or two each
blender -b -P patch.py -- <old pilot glb> <out glb> [texture size]
Writes <out>.glb and beside it <out>_{fur_c,fur_f,gear_c,gear_n,gear_m}.png.

Read at 20 m by three marks: a white face that narrows to a pink nose, with a dark ring round each eye; two bare black ears;
a naked pink tail that stands beside the head with a tool in its grip. The movements are in patch_moves.py.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import numpy as np

import body
import clay
import outfit
import patch_moves
from clay import Clay, F, block, egg, lay, length, limb, near, noise, path, ramp, rot, srgb, v3
from outfit import BRASS, BROW, CANVAS, CLAW, CORD, EAR, ELBOW, HORN, JAW, LID, LINER, LOCK, NOSE, SKIN, SKULL, STEEL, STRAP, TAIL, TONGUE, TRIM, TROUSER, WOOL, WRIST, fold, on, side_of

HEAD_SIZE = 1.50
EYE = outfit.Eye((0.071, 0.112, 0.214), 0.046, rot(z=-15) @ rot(x=1), ((14, 27, 3), (-6, -10, 2), (3, 13, 0)), (-10, -26, -2))
# The tail comes round his left side and stands beside the head; its end lies round the grip of a tool.
GRIP, GRIP_WAY = v3((-0.492, -0.170, 0.170)), v3((-0.10, 0.10, 1.0)) / np.linalg.norm((-0.10, 0.10, 1.0))
LINE = [(-0.020, -0.130, -0.300), (-0.150, -0.225, -0.310), (-0.300, -0.275, -0.260), (-0.425, -0.260, -0.150), (-0.480, -0.225, -0.020)]
JOINTS = {"head": (0, 0.015, 0.170), "crest": (0, -0.030, 0.315), "ear.R": (0.112, -0.020, 0.285), "ear.L": (-0.112, -0.020, 0.285), "jaw": (0, 0.060, 0.120), "snout": (0, 0.264, 0.140),
          "goggles": (0, 0.036, 0.256), "tail.01": LINE[0], "tail.02": LINE[2]}
EXTRA = [("tail.03", "tail.02", LINE[4])]


def head_clay():
    """A heart from the front: broad between the ears and the cheeks, then one long cone to the nose."""
    c = Clay()
    c.add(egg((0, -0.018, 0.222), (0.138, 0.156, 0.122)))
    c.add(egg((0.084, 0.022, 0.158), (0.080, 0.100, 0.076)), 0.06)
    c.add(limb((0, 0.085, 0.176), (0, 0.296, 0.138), 0.084, 0.025), 0.075, "muzzle")
    c.add(limb((0, 0.080, 0.236), (0, 0.266, 0.156), 0.042, 0.017), 0.050, "muzzle")
    c.add(egg((0.020, 0.266, 0.127), (0.024, 0.042, 0.020)), 0.018, "muzzle")
    c.add(path([(0.030, 0.158, 0.250), (0.074, 0.150, 0.262), (0.118, 0.112, 0.254)], [0.010, 0.011, 0.005]), 0.024)
    c.add(path([(0.034, 0.160, 0.178), (0.076, 0.160, 0.166), (0.120, 0.120, 0.180)], [0.010, 0.014, 0.012]), 0.020)
    c.add(limb((0, -0.045, 0.10), (0, -0.03, -0.05), 0.104, 0.116), 0.06, "neck")
    c.cut(egg(EYE.at, (0.0472, 0.0472, 0.0472)), 0.004)
    return c


def jaw_clay():
    return Clay().add(limb((0, 0.050, 0.108), (0, 0.246, 0.111), 0.052, 0.018, flat=0.66))


def arms_clay():
    """Shaggy forearms: the sleeves are rolled up."""
    return Clay().add(limb(ELBOW - (WRIST - ELBOW) * 0.02, WRIST + (WRIST - ELBOW) * 0.02, 0.050, 0.036))


def hands_clay():
    """Bare hands: four thin fingers round the lever, and the thumb from the other side."""
    c = Clay()
    c.add(egg((0.327, 0.404, 0.058), (0.031, 0.030, 0.045)))
    c.add(limb((0.331, 0.345, -0.008), (0.327, 0.392, 0.044), 0.031, 0.030), 0.02)
    for i, z in enumerate((0.022, 0.046, 0.070, 0.094)):
        k = (i - 1.5) * 0.004 - 0.004 * (i == 3)
        c.add(path([(0.347, 0.414 + k, z), (0.349, 0.454 + k, z - 0.002), (0.318, 0.472 + k, z - 0.006), (0.290, 0.458, z - 0.009), (0.284, 0.438, z - 0.011)], [0.0135, 0.0130, 0.0122, 0.0118, 0.0128]), 0.0045, "curl")
    c.add(path([(0.306, 0.390, 0.076), (0.280, 0.408, 0.098), (0.282, 0.438, 0.115), (0.296, 0.456, 0.120)], [0.0165, 0.0145, 0.0128, 0.0135]), 0.010, "curl")
    return c


def ear(side):
    """A thin round bare leaf, cupped forward; the left one has lost a bite."""
    base, up, look = v3((0.104, -0.022, 0.276)), v3((0.52, -0.12, 0.85)), v3((0.42, 0.90, 0.06))
    up /= np.linalg.norm(up)
    look = look - up * float(look @ up)
    look /= np.linalg.norm(look)
    out, rows, cols, back, front = np.cross(look, up), 9, 13, [], []
    for i in range(rows):
        v = 0.5 - 0.5 * math.cos(math.pi * i / (rows - 1))
        tall = 0.142 * v
        half = 0.058 * math.sqrt(max(0.0, 1 - ((v - 0.52) / 0.49) ** 2)) ** 0.9 * (1 - 0.28 * (1 - v) ** 2) + 0.004
        for j in range(cols):
            a = j / (cols - 1) * 2 - 1
            reach = half
            if side < 0 and 0.60 < v < 0.95 and a > 0.4:
                reach -= 0.018 * math.sin((v - 0.60) / 0.35 * math.pi) * (a - 0.4) / 0.6
            q = base + up * tall + out * a * reach + look * (0.030 * a * a + 0.020 * (2 * v - 1) ** 2 - 0.018)
            back.append(q)
            front.append(q + look * 0.0065 * (1 - abs(a) ** 5) + look * 0.0016)
    pts = np.array(back + front, F)
    pts[:, 0] *= side
    n = rows * cols
    f = body.net((rows, cols)) + [tuple(n + k for k in q[::-1]) for q in body.net((rows, cols))]
    for i in range(rows - 1):
        for j in (0, cols - 1):
            a, b = i * cols + j, (i + 1) * cols + j
            f.append((a, b, b + n, a + n))
    for i in (0, rows - 1):
        f += [(i * cols + j, i * cols + j + 1, n + i * cols + j + 1, n + i * cols + j) for j in range(cols - 1)]
    return body.outward(body.obj("ear", pts, f))


HEAD, JAWBONE, ARMS, HANDS = head_clay(), jaw_clay(), arms_clay(), hands_clay()
JACKET, TROUSERS = outfit.jacket_clay(1.00, 1.05, 0.016), outfit.trousers_clay()
BELT_Z = -0.312
SLING = [(-0.120, 0.13, -0.30), (-0.080, 0.150, -0.22), (0.010, 0.150, -0.130), (0.098, 0.100, -0.045), (0.120, -0.010, 0.012), (0.075, -0.125, -0.070), (-0.020, -0.150, -0.180), (-0.110, -0.130, -0.290)]
PRESSED = outfit.held_by(JACKET, [SLING])


def neck_at(p):
    return length((p - v3((0, 0.0, 0.055))) / v3((0.112, 0.108, 0.10)))


def jacket_keep(p):
    hem = -0.415 + 0.060 * ramp(p[:, 1], 0.02, 0.12)
    return (p[:, 2] > hem) & (neck_at(p) >= 1) & ~((np.abs(p[:, 0]) > 0.25) & (outfit.sleeve_at(p) > 0.24))


def jacket_pin(p):
    cuff = (np.abs(p[:, 0]) > 0.25) * ramp(outfit.sleeve_at(p), 0.08, 0.18)
    return np.maximum.reduce([ramp(np.abs(p[:, 2] - BELT_Z), 0.024, 0.012), ramp(neck_at(p), 1.16, 1.06), cuff, PRESSED(p)])


FIG = outfit.Figure("patch", HEAD_SIZE, JOINTS, EXTRA, {"goggles": "WornGoggles"})
FIG.sew(JACKET, TROUSERS, jacket_keep, jacket_pin)
FIG.jacket_clay = JACKET
FIG.seat()
SKY, HIPS = {"head": 1.0}, {"pelvis": 0.6, "spine_01": 0.4}
J_PIVOT = v3(JOINTS["jaw"])

# ---------------------------------------------------------------- the animal


def smile(p, up, out=0.0):
    """The corners of the mouth, and the cheek above them."""
    move = np.zeros_like(p)
    k = near(fold(p), (0.052, 0.170, 0.122), 0.050, 0.9)
    move[:, 2] = k * up + near(fold(p), (0.084, 0.115, 0.158), 0.060, 0.85) * abs(up) * 0.6
    move[:, 0] = np.sign(p[:, 0]) * k * out
    return move


gape = lambda deg: lambda p: body.turn_about(p, J_PIVOT, (1, 0, 0), -deg, ramp(p[:, 1], 0.050, 0.115))
FACE = {"wince_squint": lambda p: smile(p, 0.007), "cheer_grin": lambda p: smile(p, 0.017, 0.007), "brace_grimace": lambda p: smile(p, -0.007, 0.004),
        "species_quirk": lambda p: smile(p, 0.012) * (p[:, 0] > 0)[:, None]}
GAPES = {"shout_open": gape(21), "cheer_grin": gape(11), "brace_grimace": gape(3), "species_quirk": gape(2)}

head = FIG.net(HEAD, "head", (-0.22, -0.23, -0.10), (0.22, 0.39, 0.37), 0.0045, 2150)
FIG.keep("fur", head, FIG.head_weights(clay.points(head.data)), SKULL, FACE)
jaw = FIG.net(JAWBONE, "jaw", (-0.08, -0.02, 0.04), (0.08, 0.32, 0.18), 0.0035, 260)
FIG.keep("fur", jaw, {"jaw": 1.0}, JAW, GAPES)
FIG.keep("gear", body.tube("tongue", [(0, 0.100, 0.128), (0, 0.180, 0.1275), (0, 0.240, 0.1235)], [0.026, 0.020, 0.009], 8, flat=0.32), {"jaw": 1.0}, TONGUE, GAPES)
nose = Clay().add(egg((0, 0.312, 0.143), (0.025, 0.020, 0.019))).add(egg((0, 0.316, 0.131), (0.012, 0.014, 0.014)), 0.010).cut(egg((0.0125, 0.329, 0.140), (0.0058, 0.010, 0.0056), rot(z=-25)), 0.004)
FIG.keep("gear", FIG.net(nose, "nose", (-0.05, 0.27, 0.10), (0.05, 0.36, 0.18), 0.0022, 300), {"snout": 1.0}, NOSE)
for s in (1, -1):
    FIG.keep("fur", ear(s), {side_of("ear", s): 1.0}, EAR)
    for k, (y, z, long_, way) in enumerate(((0.268, 0.134, 0.105, (1, 0.05, 0.20)), (0.256, 0.127, 0.125, (1, -0.15, 0.02)), (0.246, 0.134, 0.115, (1, -0.35, 0.32)), (0.238, 0.123, 0.105, (1, -0.40, -0.18)))):
        root, n = on(HEAD, (s * 0.05, y, z))
        w = v3(way) * v3((s, 1, 1))
        w = w / np.linalg.norm(w)
        FIG.keep("gear", body.tube("whisker", [root - n * 0.002 + w * long_ * t + v3((0, -0.030, -0.026)) * t * t for t in (0, 0.33, 0.66, 1.0)], [0.0015, 0.0013, 0.0010, 0.0004], 3, cap=False), SKY, CLAW)
FIG.eyes(EYE, {"cheer_grin": (0.50, 0.50), "brace_grimace": (0.65, 0.65), "species_quirk": (0.45, -0.10)}, lash=0.0024)
FIG.brows(HEAD, {"rest": ((0.2720, 0.2790, 0.2650), (0.2760, 0.2830, 0.2690)), "blink": ((0.2690, 0.2760, 0.2620), (0.2730, 0.2800, 0.2660)),
                 "wince_squint": ((0.2650, 0.2680, 0.2560), (0.2650, 0.2680, 0.2560)), "cheer_grin": ((0.2780, 0.2890, 0.2740), (0.2800, 0.2920, 0.2770)),
                 "brace_grimace": ((0.2800, 0.2740, 0.2560), (0.2800, 0.2740, 0.2560)), "shout_open": ((0.2870, 0.2940, 0.2780), (0.2890, 0.2960, 0.2800)),
                 "species_quirk": ((0.2680, 0.2710, 0.2590), (0.2870, 0.2960, 0.2810))}, 0.036, 0.060, 0.0058, -0.001, 2.0)

dice = np.random.default_rng(5)
for s in (1, -1):
    # A torn edge at the cheeks: long pale locks, back and down.
    for i, (y, z, long_, wide) in enumerate(((0.075, 0.108, 0.060, 0.040), (0.050, 0.132, 0.080, 0.046), (0.040, 0.168, 0.070, 0.042), (0.030, 0.096, 0.090, 0.050), (0.005, 0.136, 0.098, 0.052), (0.000, 0.182, 0.078, 0.044), (-0.025, 0.096, 0.094, 0.052),
                                             (-0.040, 0.150, 0.092, 0.050), (-0.070, 0.106, 0.084, 0.050), (0.055, 0.078, 0.066, 0.042))):
        at, n = on(HEAD, (s * 0.24, y, z))
        FIG.lock(at - n * 0.012, (s * 0.95, -0.48, -0.55 + 0.30 * dice.uniform(-1, 1)), long_, wide, (s * 0.012, 0, -0.020), SKY)
for x, y, long_, wide in ((0.0, 0.020, 0.074, 0.028), (-0.030, 0.000, 0.064, 0.026), (0.032, -0.004, 0.068, 0.026), (0.012, -0.040, 0.078, 0.030), (-0.040, -0.050, 0.066, 0.028), (0.048, -0.060, 0.062, 0.028)):
    at, n = on(HEAD, (x, y, 0.36))
    FIG.lock(at - n * 0.010, (x * 6, -0.75, 0.62), long_, wide, (0, -0.01, -0.03), {"crest": 1.0})

# ---------------------------------------------------------------- clothes

FIG.dress((2300, 1000))
ruff = []
for k in range(23):
    a = math.radians(-66 + k * (312 / 22))
    x, y = math.sin(a - math.pi) * 0.146, math.cos(a - math.pi) * 0.126
    back = 0.5 - 0.5 * y / 0.126
    ruff.append((x, y - 0.010, -0.036 + back * 0.048))
FIG.keep("fur", body.tube("ruff", ruff, [0.022] + [0.038 + 0.008 * math.sin(math.pi * k / 22) for k in range(1, 22)] + [0.022], 10, flat=1.1), {"spine_02": 1.0}, WOOL)
arms = FIG.net(ARMS, "arms", (-0.45, 0.14, -0.21), (0.45, 0.45, 0.08), 0.0050, 340)
p = clay.points(arms.data)
FIG.keep("fur", arms, {"lower_arm" + s: (p[:, 0] * x > 0).astype(F) for s, x in ((".R", 1), (".L", -1))}, WOOL)
for s in (1, -1):
    m = body.frame(WRIST - ELBOW)
    for t, r, thick in ((0.13, 0.066, 0.0165), (0.25, 0.064, 0.0130)):
        at = ELBOW + (WRIST - ELBOW) * t
        ring = outfit.mirrored([at + m @ v3((r * math.cos(a), r * math.sin(a), 0)) for a in [math.tau * k / 16 for k in range(17)]], s)
        FIG.keep("gear", body.tube("cuff", ring, [thick] * 17, 8, flat=1.35), {side_of("lower_arm", s): 1.0}, CANVAS)
hands = FIG.net(HANDS, "hands", (-0.41, 0.28, -0.07), (0.41, 0.52, 0.16), 0.0032, 1500)
p = clay.points(hands.data)
curl = HANDS.share(p, "curl", 0.008)
FIG.keep("gear", hands, {b + s: k * (p[:, 0] * x > 0) for s, x in ((".R", 1), (".L", -1)) for b, k in (("hand", 1 - curl), ("curl", curl))}, SKIN)
FIG.boots()

FIG.strap(SLING, 0.046, 0.0115)
q, n = FIG.on_jacket((0.030, 0.17, -0.112), 0.011)
FIG.buckle(q, n, 0.052, 0.044, {"spine_01": 0.5, "spine_02": 0.5})
belt = [(0.18 * math.sin(a), 0.16 * math.cos(a), BELT_Z) for a in [math.tau * k / 12 for k in range(12)]]
FIG.strap(belt, 0.060, 0.014, weights=HIPS, loop=True, steps=4)
q, n = FIG.on_jacket((0.0, 0.20, BELT_Z), 0.014)
FIG.buckle(q, n, 0.070, 0.066, HIPS)
FIG.pouch((0.150, 0.070, -0.350), HIPS, 1.15)
FIG.pouch((0.168, -0.030, -0.350), HIPS, 0.95)
# A coil of wire at his left hip, and pliers in the belt beside it.
q, n = FIG.on_jacket((-0.165, 0.045, -0.345), 0.022)
m = body.frame(n)
turns = [q + m @ v3((0.047 * (1 + 0.05 * math.sin(a * 0.37)) * math.cos(a), 0.047 * (1 + 0.05 * math.cos(a * 0.53)) * math.sin(a), 0.010 * math.sin(a * 0.29))) for a in np.linspace(0, math.tau * 4, 64)]
FIG.keep("gear", body.tube("wire", turns, [0.0062] * 64, 5), HIPS, CORD)
FIG.keep("gear", body.tube("loop", [q + m @ v3((0.047 + 0.014 * math.cos(a), 0, 0.014 * math.sin(a))) for a in [math.tau * k / 10 for k in range(11)]], [0.0055] * 11, 6), HIPS, STRAP)
for dx in (-0.011, 0.011):
    q, n = FIG.on_jacket((-0.092 + dx, 0.15, -0.330), 0.020)
    FIG.keep("gear", body.tube("handle", [q + v3((0, 0, 0.012)), q + v3((dx * 0.7, 0, 0.048)), q + v3((dx * 0.5, 0, 0.082))], [0.0065, 0.0082, 0.0070], 8), HIPS, TRIM)

# ---------------------------------------------------------------- the visor, flipped up over the brow
# Shaped where it is worn, before the eyes and with a notch for the muzzle, then turned up about the two knobs at the temples.
# patch_moves.VISOR_DOWN turns it back down by as much. The band stays on the head.

GOG, HINGE, LIFT = {"goggles": 1.0}, v3(JOINTS["goggles"]), rot(x=patch_moves.VISOR_DOWN)
EYES_Z, WIDE, TALL = 0.234, math.radians(78), 0.042


def worn(a, h, off):
    """Before the eyes: a is the turn to the side, h the height over its middle line, off the distance from the glass."""
    x, side = (0.155 + off) * math.sin(a), abs(math.sin(a))
    notch = 0.050 * math.exp(-(x / 0.045) ** 2) * max(0.0, -h / TALL)
    return v3((x, 0.010 + (0.202 + off) * math.cos(a), EYES_Z + 0.036 * side ** 4 + h * (1 - 0.5 * side ** 3) + notch))


arc = lambda a, h, off: HINGE + LIFT @ (worn(a, h, off) - HINGE)


def sheet_of(name, off, bulge, cols=19, rows=5):
    pts = [arc(WIDE * (j / (cols - 1) * 2 - 1), TALL * (i / (rows - 1) * 2 - 1), off + bulge * (1 - (i / (rows - 1) * 2 - 1) ** 2)) for i in range(rows) for j in range(cols)]
    ob = body.obj(name, pts, body.net((rows, cols)))
    if np.mean([f.normal[1] for f in ob.data.polygons]) < 0:
        ob.data.flip_normals()
    return ob


FIG.keep("gear", sheet_of("glass", 0.0, 0.007), GOG, HORN)
back = sheet_of("pit", -0.004, 0.0)
back.data.flip_normals()
FIG.keep("gear", back, GOG, LINER)
edge = [arc(WIDE * a, TALL * b, 0.0) for a, b in [(t, 1.0) for t in np.linspace(-0.97, 0.97, 13)] + [(1.03, 0.55), (1.05, 0.0), (1.03, -0.55)] + [(t, -1.0) for t in np.linspace(0.97, -0.97, 13)] + [(-1.03, -0.55), (-1.05, 0.0), (-1.03, 0.55)]]
FIG.keep("gear", body.tube("frame", edge + edge[:1], [0.0078] * (len(edge) + 1), 8), GOG, BRASS)
for s in (1, -1):
    c = arc(WIDE * 1.06 * s, 0, 0.002)
    way = c - arc(WIDE * 1.06 * s, 0, -0.05)
    FIG.lathe(c - way / np.linalg.norm(way) * 0.010, way, [(0.0, 0.0), (0.0200, 0.0), (0.0215, 0.004), (0.0215, 0.014), (0.0170, 0.018), (0.0, 0.019)], GOG, STEEL, 16)
ends = [worn(WIDE * 1.06 * s, 0, -0.004) for s in (1, -1)]
round_ = body.curve([ends[0], (0.150, -0.040, 0.258), (0.100, -0.145, 0.240), (0.0, -0.178, 0.232), (-0.100, -0.145, 0.240), (-0.150, -0.040, 0.258), ends[1]], 5)
inner = np.array(round_[3:-3], F)
for _ in range(6):
    off, slope = HEAD.grad(inner)
    inner = inner - off * np.clip(HEAD.dist(inner) / np.maximum(slope, 0.3), -0.05, 0.05)[:, None]
off = HEAD.grad(inner, 0.006)[0]
line = body.curve([ends[0], *(inner + off * 0.009)[::2], ends[1]], 3)
ways = np.gradient(line, axis=0)
ways /= length(ways)[:, None]
face_ = np.concatenate([off[:1], off[::2], off[-1:]])
face_ = np.stack([np.interp(np.linspace(0, len(face_) - 1, len(line)), range(len(face_)), face_[:, i]) for i in range(3)], 1)
face_ -= ways * np.einsum("ij,ij->i", face_, ways)[:, None]
face_ /= length(face_)[:, None]
wide = np.cross(face_, ways)
rows = np.stack([line + wide * a * 0.0155 + face_ * h for a, h in ((-1, -0.007), (-1, 0.004), (-0.84, 0.007), (0.84, 0.007), (1, 0.004), (1, -0.007))], 1).reshape(-1, 3)
FIG.keep("gear", body.outward(body.obj("band", rows, body.net((len(line), 6), close_u=True) + [tuple(range(6))[::-1], tuple((len(line) - 1) * 6 + j for j in range(6))])), {"head": 1.0, "goggles": 0.0}, STRAP)

# ---------------------------------------------------------------- the tail and what it holds

m = body.frame(GRIP_WAY)
start = math.atan2(*(m.T @ (v3(LINE[4]) - GRIP))[[1, 0]])
coil = [GRIP + m @ v3((0.040 * math.cos(start + a), 0.040 * math.sin(start + a), -0.060 + 0.128 * a / 9.6)) for a in np.linspace(0.35, 9.6, 17)]
line = np.concatenate([body.curve([*LINE, coil[0], coil[1]], 6)[:-6], np.array(body.curve(coil, 2))])
t = np.concatenate([[0], np.cumsum(length(np.diff(line, axis=0)))])
t /= t[-1]
radii = np.interp(t, (0, 0.10, 0.5, 1.0), (0.044, 0.038, 0.0265, 0.0105))
tail = body.tube("tail", line, radii, 10)
run = np.repeat(t, 10)[:len(tail.data.vertices)]
run = np.concatenate([run, np.ones(len(tail.data.vertices) - len(run))]).astype(F)
two, three = [float(t[np.argmin(length(line - v3(LINE[i])))]) for i in (2, 4)]
a, b = ramp(run, two - 0.10, two + 0.10), ramp(run, three - 0.09, three + 0.07)
FIG.keep("fur", tail, {"tail.01": 1 - a, "tail.02": a * (1 - b), "tail.03": a * b}, TAIL)
HELD = {"tail.03": 1.0}
FIG.lathe(GRIP - GRIP_WAY * 0.092, GRIP_WAY, [(0.0, 0.0), (0.020, 0.002), (0.0265, 0.012), (0.0255, 0.030), (0.0225, 0.060), (0.0245, 0.150), (0.0215, 0.170), (0.0, 0.171)], HELD, TRIM, 14)
FIG.lathe(GRIP + GRIP_WAY * 0.078, GRIP_WAY, [(0.0, 0.0), (0.0165, 0.0), (0.0165, 0.014), (0.0085, 0.018), (0.0080, 0.110), (0.0125, 0.114), (0.0125, 0.132), (0.0, 0.134)], HELD, STEEL, 12)
FIG.keep("gear", body.tube("hook", [GRIP + GRIP_WAY * 0.205, GRIP + GRIP_WAY * 0.236 + v3((0.004, 0, 0)), GRIP + GRIP_WAY * 0.250 + v3((0.026, 0.004, 0)), GRIP + GRIP_WAY * 0.238 + v3((0.046, 0.006, 0)), GRIP + GRIP_WAY * 0.216 + v3((0.044, 0.006, 0))], [0.0080, 0.0078, 0.0072, 0.0062, 0.0035], 8), HELD, BRASS)
FIG.say("hard parts")
FIG.join(small=(TROUSER, outfit.BOOT, outfit.SOLE), fine=(NOSE,))

# ---------------------------------------------------------------- paint

if not FIG.grey:
    WHITE, GREY, COAL, PINK, STRAW = [srgb(h) for h in ("f5f0e6", "77737a", "2a272c", "e59a9c", "e3cfa6")]
    sheet = FIG.fur_sheet()
    p, n, tag = sheet.p, sheet.n, sheet.tag
    q, wobble = fold(p), (noise(p, 0.012) - 0.5) * 0.016 + (noise(p, 0.035) - 0.5) * 0.016
    col, long_ = np.tile(WHITE, (len(p), 1)).astype(F), np.full(len(p), 0.016, F)
    of = lambda *parts: np.isin(tag, parts)
    streak = noise(p * v3((1.0, 0.30, 0.30)), 0.0055)
    grizzled = lay(lay(np.tile(GREY, (len(p), 1)).astype(F), COAL, ramp(streak, 0.30, 0.75) * 0.60), WHITE, ramp(noise(p * v3((1.0, 0.30, 0.30)) + 3, 0.0050), 0.55, 0.85) * 0.40)
    # white face, grizzled behind the ears, a dark stripe up the middle of the brow
    c = lay(col, grizzled, ramp(-p[:, 1] + wobble * 1.6, 0.030, 0.085))
    c = lay(c, STRAW, near(q, (0.110, 0.000, 0.120), 0.075, 0.9) * 0.45)
    middle = np.abs(p[:, 0]) + wobble * 0.8
    c = lay(c, COAL, ramp(middle, 0.030, 0.012) * ramp(p[:, 2], 0.232, 0.262) * ramp(p[:, 1], 0.215, 0.180) * 0.82)
    ring = length((q - EYE.at - v3((-0.004, 0, 0.002))) / v3((1.04, 1.0, 1.0)))
    c = lay(c, COAL, ramp(ring + wobble * 0.7, EYE.r + 0.0230, EYE.r + 0.0090) * 0.93)
    toward = near(q, EYE.at + v3((-0.030, 0.030, -0.018)), 0.032, 0.7)  # the ring runs a little toward the nose
    c = lay(c, COAL, toward * 0.55)
    c = lay(c, PINK, ramp(p[:, 1] + wobble * 0.5, 0.236, 0.292) * 0.80)
    mouth = lambda solid: ramp(np.abs(solid.dist(p)), 0.0042, 0.0014) * (p[:, 1] > 0.095)
    seam = np.where(of(SKULL), mouth(JAWBONE), np.where(of(JAW), mouth(HEAD), 0.0))
    c = lay(c, srgb("4a2c30"), seam * 0.95)
    face = of(SKULL, JAW)
    col[face] = c[face]
    long_[face] = ((0.020 + 0.016 * ramp(-p[:, 1], -0.02, 0.10)) * (1 - 0.82 * ramp(p[:, 1], 0.080, 0.200)) * (1 - 0.75 * near(q, EYE.at, EYE.r + 0.014, 0.35)) * (1 - 0.9 * ramp(p[:, 1], 0.258, 0.290)) * (1 - 0.9 * seam))[face]
    tuft = of(LOCK) & (p[:, 2] > 0.262)
    c = lay(grizzled, COAL, ramp(np.abs(p[:, 0]), 0.030, 0.012) * 0.6)
    col[tuft], long_[tuft] = c[tuft], 0.018
    cheek = of(LOCK) & ~tuft
    c = lay(lay(np.tile(WHITE, (len(p), 1)).astype(F), STRAW, noise(p, 0.02) * 0.6), GREY, ramp(-p[:, 1] + wobble, 0.050, 0.110) * 0.6)
    col[cheek], long_[cheek] = c[cheek], 0.020
    # ears: bare and black, pale at the torn upper edge
    top = v3((0.104, -0.022, 0.276)) + v3((0.52, -0.12, 0.85)) * 0.142
    c = lay(np.tile(srgb("2b262b"), (len(p), 1)).astype(F), srgb("574349"), near(q, (0.140, -0.02, 0.325), 0.045, 0.8) * 0.8)
    c = lay(c, srgb("e9c3bd"), near(q, top, 0.036, 0.45) * ramp(noise(p, 0.016), 0.30, 0.45) * 0.85)
    col[of(EAR)], long_[of(EAR)] = c[of(EAR)], 0.0
    col[of(BROW)], long_[of(BROW)] = COAL, 0.007
    col[of(LID)], long_[of(LID)] = srgb("4b3f45"), 0.0
    # the tail: bare, ringed with fine scales, dark at its root where the fur ends
    root = length(p - v3(LINE[0]))
    lines = sum(ramp(np.abs(length(p - v3(k)) * 210 % 2 - 1), 0.62, 0.95) * near(p, k, 0.13, 0.5) for k in (LINE[1], LINE[3], LINE[4]))
    c = lay(np.tile(srgb("e7a3a0"), (len(p), 1)).astype(F), srgb("c77c80"), np.clip(noise(p, 0.02) * 0.5 + np.clip(lines, 0, 1) * 0.35, 0, 1))
    c = lay(c, srgb("f3c6bd"), ramp(p[:, 2], 0.02, 0.20) * 0.45)
    c = lay(c, grizzled, ramp(root + wobble, 0.120, 0.060))
    col[of(TAIL)], long_[of(TAIL)] = c[of(TAIL)], (0.022 * ramp(root, 0.120, 0.070))[of(TAIL)]
    # neck and arms: the darkest fur, long and torn, pale at some tips
    c = lay(lay(np.tile(srgb("4a464d"), (len(p), 1)).astype(F), COAL, noise(p, 0.016)), srgb("a8a29f"), ramp(noise(p + 9, 0.0055), 0.58, 0.85) * 0.40)
    c = lay(c, COAL, ramp(np.abs(p[:, 0]), 0.25, 0.27) * 0.45)
    col[of(WOOL)], long_[of(WOOL)] = c[of(WOOL)], np.where(np.abs(p[:, 0]) > 0.25, 0.017, 0.030)[of(WOOL)]
    guides = [((0, 0.30, 0.16), (0, -1, 0.3)), ((0, 0.13, 0.26), (0, -0.8, 0.8)), ((0, 0.02, 0.34), (0, -1, 0.1)), ((0, -0.16, 0.22), (0, -0.3, -1)), ((0, 0.12, 0.09), (0, -1, -0.2)), ((0, -0.13, 0.02), (0, -0.3, -1)), ((0, 0.12, -0.04), (0, 0.4, -1))]
    for s in (1, -1):
        guides += [((s * 0.05, 0.24, 0.14), (s * 0.4, -1, 0.0)), ((s * 0.12, 0.09, 0.14), (s * 0.6, -0.8, -0.4)), ((s * 0.10, 0.10, 0.25), (s * 0.5, -0.6, 0.5)), ((s * 0.14, 0.0, 0.20), (s * 0.3, -1, -0.4)), ((s * 0.14, 0.0, -0.02), (s * 0.5, -0.1, -1)), ((s * 0.345, 0.26, -0.08), tuple((WRIST - ELBOW) * v3((s, 1, 1))))]
    comb = clay.flow(p, n, guides, 0.075)
    comb[of(LOCK)] = sheet.way[of(LOCK)]
    FIG.fur_done(sheet, col, long_, comb, lean=0.74, streaks=0.20)

    def own(s):
        p, k = s.p, s.tag
        plain = lambda h: np.tile(srgb(h), (len(p), 1)).astype(F)
        # sewn-on patches, each a square of other cloth with its stitches
        for at, turn, half, hue in (((0.088, 0.150, -0.205), 9, (0.036, 0.034), "d98a92"), ((-0.270, 0.060, -0.030), -14, (0.036, 0.034), "e3cd9c"), ((-0.070, -0.150, -0.130), 6, (0.048, 0.042), "d98a92"), ((0.060, -0.150, -0.240), -11, (0.036, 0.032), "4b6f86"),
                                    ((0.130, 0.190, -0.280), 12, (0.040, 0.042), "4e8f88"), ((-0.135, 0.215, -0.285), -8, (0.036, 0.038), "d98a92")):
            d = p - v3(at)
            face = v3((np.sign(at[0]) * 0.3, np.sign(at[1]), 0.35 if at[2] < -0.27 else 0.05))
            m = body.frame(face)
            u = d @ np.asarray(m @ rot(z=turn), F)
            inside = np.maximum(np.abs(u[:, 0]) / half[0], np.abs(u[:, 1]) / half[1])
            here = (np.abs(u[:, 2]) < 0.055) * np.isin(k, (CANVAS, TROUSER))
            cloth_ = lay(plain(hue), srgb("fff6e6"), noise(p, 0.010) * 0.18)
            s.col[:] = lay(s.col, cloth_, ramp(inside, 1.02, 0.98) * here)
            s.col[:] = lay(s.col, srgb("3a2c28"), ramp(np.abs(inside - 1.02), 0.05, 0.02) * here * 0.5)
            along = np.where(np.abs(u[:, 0]) / half[0] > np.abs(u[:, 1]) / half[1], u[:, 1], u[:, 0])
            s.col[:] = lay(s.col, srgb("f4e8d0"), ramp(np.abs(inside - 0.93), 0.13, 0.07) * ramp(np.abs(along * 105 % 1 - 0.5), 0.17, 0.10) * here)
        skin = k == SKIN
        s.col[skin] = lay(s.col, srgb("c96f78"), ramp(p[:, 1], 0.440, 0.470) * 0.45)[skin]
        # the visor: pink glass with the light of the sky in its upper half
        glass = k == HORN
        up = ((p - HINGE) @ np.asarray(LIFT, F)[:, 2] + HINGE[2] - EYES_Z) / TALL
        c = lay(lay(plain("c84a78"), srgb("ffa9bd"), ramp(up, -0.5, 0.9) * 0.75), srgb("fff0ee"), ramp(np.abs(p[:, 0] + 0.035 + up * 0.012), 0.015, 0.009) * 0.55 + ramp(np.abs(p[:, 0] + 0.008 + up * 0.012), 0.006, 0.002) * 0.45)
        s.col[glass], s.rough[glass] = c[glass], 0.10
        grip = (k == TRIM) & (length((p - GRIP) - (p - GRIP) @ GRIP_WAY[:, None] * GRIP_WAY) < 0.04)
        bands = ramp(np.sin((p - GRIP) @ GRIP_WAY * 150), 0.75, 0.95)
        s.col[grip] = lay(s.col, srgb("22504e"), bands * 0.7)[grip]

    FIG.paint_gear({CANVAS: ("6f9c92", "a9c8bd"), TROUSER: ("54464a", "8a7672"), TRIM: ("3f9a94", "8fd0c6"), STRAP: ("553322", "a5764a"), BRASS: ("a9803a", "e0bf78", "4a3a22"),
                    HORN: ("e06a92", "e06a92", 0.10), STEEL: ("82807b", "c9c6be", "6a4127"), SKIN: ("eba9a4", "c97a7e", 0.50), NOSE: ("e58a93", "c4606c", 0.30), LINER: ("141214", "141214", 0.5), TONGUE: ("d0727c", "a44e5a", 0.35), CORD: ("37b3a6", "8be0d2", 0.42),
                    CLAW: ("2a272c", "2a272c", 0.4), outfit.BOOT: ("4d3024", "8c6242"), outfit.SOLE: ("2a2220", "4a3d36", 0.8)}, own)

FIG.finish(None, None if "still" in sys.argv else patch_moves.stage(FIG.at))
