"""Rivet, mole and machinist.

blender -b -P rivet.py -- sew jacket|trousers <out glb>           hangs the clothes, a minute or two each
blender -b -P rivet.py -- <old pilot glb> <out glb> [texture size]
Writes <out>.glb and beside it <out>_{fur_c,fur_f,gear_c,gear_n,gear_m}.png.
"""
import math
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bmesh
import bpy
import numpy as np

import bake
import body
import clay
import cloth
from body import FACES
from clay import Clay, F, block, egg, lay, length, limb, near, noise, path, put, ramp, rot, srgb, v3

ARGS = sys.argv[sys.argv.index("--") + 1:]
SEW = ARGS[1] if ARGS[0] == "sew" else ""
OLD, OUT = (None, ARGS[2]) if SEW else ARGS[:2]
SIZE = int(ARGS[2]) if len(ARGS) > 2 and not SEW else 1024
STEM = os.path.splitext(OUT)[0]
T0 = time.time()


def say(*a):
    print("RIVET %5.1fs" % (time.time() - T0), *a, flush=True)


# ---------------------------------------------------------------- the solid shapes

EYE, EYE_R = (0.070, 0.128, 0.238), 0.043
EYE_TURN = rot(z=-10, y=0) @ rot(x=-4)


def head_clay():
    """A wedge without a neck: broad behind, running out into the bare snout."""
    c = Clay()
    c.add(egg((0, -0.024, 0.218), (0.160, 0.176, 0.138)))
    c.add(egg((0.080, 0.040, 0.160), (0.092, 0.120, 0.088)), 0.08)
    c.add(path([(0, 0.08, 0.172), (0, 0.235, 0.146), (0, 0.345, 0.150)], [0.098, 0.056, 0.0255]), 0.09, "muzzle")
    c.add(egg((0.040, 0.215, 0.118), (0.042, 0.062, 0.034)), 0.03, "muzzle")
    c.add(path([(0.024, 0.160, 0.274), (0.070, 0.146, 0.284), (0.112, 0.112, 0.276)], [0.010, 0.010, 0.005]), 0.020)
    c.add(path([(0.028, 0.172, 0.204), (0.070, 0.166, 0.194), (0.114, 0.128, 0.204)], [0.010, 0.012, 0.010]), 0.016)
    c.add(limb((0, -0.050, 0.12), (0, -0.03, -0.05), 0.138, 0.140), 0.08, "neck")
    # Soft clumps of fur in the skull itself, so that its edge is not a smooth egg.
    for a, b, r_ in (((0.128, 0.030, 0.140), (0.208, -0.045, 0.108), 0.050), ((0.110, 0.040, 0.095), (0.168, -0.020, 0.044), 0.044),
                     ((0.010, -0.050, 0.318), (0.014, -0.165, 0.350), 0.046)):
        c.add(limb(a, b, r_, 0.013), 0.045)
    c.cut(egg(EYE, (0.0442, 0.0442, 0.0442)), 0.003)
    return c


def jaw_clay():
    return Clay().add(limb((0, 0.05, 0.088), (0, 0.232, 0.096), 0.056, 0.024, flat=0.72)).add(
        egg((0, 0.226, 0.090), (0.027, 0.028, 0.018)), 0.02)


def snout_clay():
    """The bare last third of a mole's snout: it runs on from the fur, narrow and soft, turned up a little, the nostrils on its sides."""
    c = Clay()
    c.add(path([(0, 0.325, 0.1500), (0, 0.362, 0.1535), (0, 0.392, 0.1620)], [0.0275, 0.0215, 0.0150]))
    c.add(egg((0, 0.399, 0.1650), (0.0175, 0.0120, 0.0135)), 0.010)
    c.relief(lambda p: np.sin(p[:, 1] * 520) * 0.0008 * ramp(p[:, 1], 0.336, 0.348) * ramp(p[:, 1], 0.390, 0.380))
    c.cut(egg((0.0165, 0.402, 0.1640), (0.0040, 0.0060, 0.0042), rot(z=-65)), 0.002)
    return c


def jacket_clay():
    """A wide work shirt over a barrel of a body."""
    c = Clay()
    c.add(limb((0, -0.012, -0.34), (0, -0.012, -0.12), 0.196, 0.186, flat=0.84, up=(0, 1, 0)))
    c.add(egg((0, 0.050, -0.27), (0.165, 0.150, 0.14)), 0.05)
    c.add(limb((0, -0.012, -0.075), (0.195, 0.0, -0.092), 0.118, 0.094), 0.07)
    c.add(limb((0.20, 0.008, -0.095), (0.352, 0.222, -0.128), 0.094, 0.076), 0.045, "arm")
    c.add(limb((0.352, 0.222, -0.128), (0.335, 0.325, -0.030), 0.076, 0.066), 0.03, "arm")
    c.add(egg((0, 0.005, -0.365), (0.206, 0.182, 0.110)), 0.05)
    return c


def trousers_clay():
    c = Clay()
    c.add(egg((0, 0.01, -0.375), (0.170, 0.150, 0.095)))
    c.add(limb((0.085, 0.03, -0.375), (0.128, 0.330, -0.365), 0.088, 0.070), 0.03)
    c.add(limb((0.128, 0.335, -0.365), (0.130, 0.430, -0.480), 0.070, 0.060), 0.03)
    return c


def boots_clay():
    c = Clay()
    c.add(limb((0.130, 0.420, -0.462), (0.130, 0.458, -0.560), 0.068, 0.056))
    c.add(limb((0.130, 0.452, -0.590), (0.134, 0.575, -0.560), 0.050, 0.047), 0.035)
    c.add(egg((0.134, 0.580, -0.556), (0.053, 0.050, 0.043)), 0.02)
    return c.relief(lambda p: near(np.abs(p) * v3((1, 0, 0)) + p * v3((0, 1, 1)), (0.13, 0.49, -0.545), 0.07, 0.8)
                    * np.sin(p[:, 2] * 130 - p[:, 1] * 110) * 0.003)


def gauntlet_clay():
    """Leather from the elbow to the wrist, wider at its open end."""
    return Clay().add(limb((0.342, 0.292, -0.062), (0.327, 0.376, 0.026), 0.071, 0.056)).cut(
        limb((0.352, 0.232, -0.120), (0.341, 0.300, -0.052), 0.064, 0.060), 0.004)


NAILS = []


def paw_clay():
    """A digging paw: a bare broad palm and four thick fingers in a row, each running out into a claw."""
    c = Clay()
    c.add(egg((0.326, 0.408, 0.062), (0.044, 0.040, 0.062)))
    c.add(limb((0.331, 0.350, 0.000), (0.327, 0.392, 0.044), 0.050, 0.046), 0.02)
    NAILS.clear()
    for i, z in enumerate((0.012, 0.043, 0.074, 0.104)):
        k = -abs(i - 1.6) * 0.007
        line = [(0.352, 0.420 + k, z), (0.350, 0.462 + k, z - 0.002), (0.318, 0.484 + k, z - 0.005)]
        c.add(path(line, [0.0190, 0.0185, 0.0165]), 0.006, "curl")
        NAILS.append([v3(line[1]) * 0.35 + v3(line[2]) * 0.65, v3((0.286, 0.496 + k, z - 0.006)), v3((0.262, 0.468 + k, z - 0.012))])
    c.add(path([(0.306, 0.396, 0.088), (0.286, 0.420, 0.112), (0.296, 0.452, 0.124)], [0.020, 0.018, 0.0155]), 0.012, "curl")
    return c


def collar_mesh():
    pts, rad = [], []
    for k in range(23):
        a = math.radians(-62 + k * (304 / 22))
        x, y = math.sin(a - math.pi) * 0.172, math.cos(a - math.pi) * 0.146
        back = 0.5 - 0.5 * y / 0.146
        pts.append((x, y - 0.012, -0.026 + back * 0.066))
        rad.append(0.036 + 0.012 * back if 0 < k < 22 else 0.020)
    return body.tube("collar", pts, rad, 10, flat=1.15), np.array(pts, F)


# ---------------------------------------------------------------- building

# The edge of the upper lid open, shut and squinting: degrees above the eye's middle, from the nose outward.
LID_EDGES = [lambda u, up=up, bow=bow, slant=slant: up + bow * (1 - abs(u) ** 2.2) + slant * u for up, bow, slant in ((8, 32, 0), (-5, -10, 4), (2, 14, 3))]


LOW_EDGE = lambda u: -6 - 27 * (1 - abs(u) ** 2.2) + 3 * u
LID_TURN = EYE_TURN @ rot(y=-13)


def lid_angles(q):
    """Where on the eyeball a point of the right half lies: u from the nose (-1) outward (1), and degrees above the middle."""
    d = (q - v3(EYE)) @ np.asarray(LID_TURN, F)
    d = d / np.maximum(length(d), 1e-6)[:, None]
    return np.clip(np.degrees(np.arctan2(d[:, 0], d[:, 1])) / 82, -1, 1), np.degrees(np.arcsin(np.clip(d[:, 2], -1, 1)))


def lids(side):
    """Upper and lower lid with their open and shut places: (mesh, shut offsets, squint offsets)."""
    s = side
    turn = LID_TURN
    at = v3(EYE)
    arch = lambda u: 1 - abs(u) ** 2.2
    open_up, shut, half_up = LID_EDGES
    half_low = lambda u: -2 - 5 * arch(u) + 6 * u
    grow = lambda t: EYE_R + 0.0010  # thinner than the socket, so that brow and cheek hide what is not the edge
    obs, shuts, squints = [], [], []
    for edge, closed, half, far in ((open_up, shut, half_up, 84), (LOW_EDGE, lambda u: shut(u) - 1.0, half_low, -72)):
        made = []
        for e in (edge, closed, half):
            v, f = body.ball_patch("lid", at, grow, turn, 82, e, lambda u: far, cols=15, rows=7)
            v = np.array(v, F)
            v[:, 0] *= s
            made.append(v)
        ob = body.obj("lid", made[0], f)
        n, _ = HEAD.grad(clay.points(ob.data))
        eye = v3((at[0] * s, at[1], at[2]))
        me = ob.data
        if np.dot(np.array(me.polygons[40].normal), made[0][me.polygons[40].vertices[0]] - eye) < 0:
            me.flip_normals()
        obs.append(ob)
        shuts.append(made[1] - made[0])
        squints.append(made[2] - made[0])
    return obs, shuts, squints


def lash(side):
    """One clean dark edge on the upper lid, with the lid's own shut and squint offsets."""
    s, at, turn = side, v3(EYE), LID_TURN
    arch = lambda u: 1 - abs(u) ** 2.2
    made = []
    for edge in LID_EDGES:
        line = body.ball_patch("lash", at, EYE_R + 0.0018, turn, 80, edge, edge, cols=19, rows=2)[0][:19]
        ob = body.tube("lash", line, [0.0010 + 0.0018 * arch(u) ** 0.6 for u in np.linspace(-1, 1, 19)], 7)
        made.append(clay.points(ob.data) * v3((s, 1, 1)))
        if len(made) == 1:
            kept = ob
        else:
            bpy.data.objects.remove(ob)
    put(kept.data, made[0])
    return body.outward(kept), made[1] - made[0], made[2] - made[0]


# The height of each brow at the nose, over the middle of the eye and outside, for every face: (right, left).
BROWS = {"rest": ((0.2840, 0.2930, 0.2760), (0.2900, 0.3050, 0.2880)),
         "blink": ((0.2820, 0.2900, 0.2730), (0.2880, 0.3020, 0.2850)),
         "wince_squint": ((0.2720, 0.2770, 0.2660), (0.2740, 0.2800, 0.2690)),
         "cheer_grin": ((0.2880, 0.3000, 0.2840), (0.3000, 0.3180, 0.2980)),
         "brace_grimace": ((0.2610, 0.2730, 0.2800), (0.2610, 0.2730, 0.2800)),
         "shout_open": ((0.2940, 0.3060, 0.2890), (0.2980, 0.3140, 0.2970)),
         "species_quirk": ((0.2810, 0.2890, 0.2720), (0.2940, 0.3110, 0.2950))}


def brow_strip(side, heights):
    """A tapering strip of dark hair flat on the forehead. Every face has its own places, all laid on the same skull."""
    cols, t = 17, 0.5 - 0.5 * np.cos(np.linspace(0, math.pi, 17))
    ends = np.sqrt(np.clip(1 - np.clip(1 - t / 0.10, 0, 1) ** 2, 0.004, 1) * np.clip(1 - np.clip((t - 0.84) / 0.16, 0, 1) ** 2, 0.004, 1))  # round and closed, never cut off
    bend = np.polyfit((0.0, 0.55, 1.0), heights, 2)
    x, z, slope = 0.022 + 0.090 * t, np.polyval(bend, t), np.polyval(np.polyder(bend), t) / 0.090
    half = 0.0105 * (1 - 0.60 * t ** 2.4) * ends
    across = np.stack([-slope, np.ones(cols)], 1) / np.sqrt(1 + slope ** 2)[:, None]
    rows, deep = [], np.arange(0.24, -0.06, -0.001)
    for a, h in ((-1.0, -0.0050), (-0.72, 0.0042), (0.0, 0.0062), (0.72, 0.0042), (1.0, -0.0050)):
        frayed = half * (1 + (0.05 + 0.20 * t ** 2) * np.sin(t * 31 + a * 2.2))
        px, pz = x + across[:, 0] * a * frayed, z + across[:, 1] * a * frayed
        ask = np.stack([np.repeat(px, len(deep)), np.tile(deep, cols), np.repeat(pz, len(deep))], 1).astype(F)
        solid = HEAD.dist(ask).reshape(cols, -1) < 0
        y, met = deep[np.argmax(solid, 1)], solid.any(1)  # a high brow may run past the edge of the skull: there it follows its own line
        soft = np.polyval(np.polyfit(t[met], y[met], 3 if met.all() else 2), t)  # it bridges the hollow over the eye and never dips into it
        y = np.where(met, y, soft)
        ball = (EYE_R + 0.0060) ** 2 - (px - EYE[0]) ** 2 - (pz - EYE[2]) ** 2
        over = np.where(ball > 0, EYE[1] + np.sqrt(np.maximum(ball, 0)), -1.0)  # nor under the lid when it comes down
        at = np.stack([px, np.maximum(np.maximum(y, soft - 0.004), over), pz], 1).astype(F)
        rows.append(at + HEAD.grad(at, 0.006)[0] * (h * ends - 0.002 * (1 - ends))[:, None])
    pts = np.stack(rows, 1).reshape(-1, 3)
    pts[:, 0] *= side
    return pts, body.net((cols, 5))


def brow_hair(side):
    k = 0 if side > 0 else 1
    pts, faces = brow_strip(side, BROWS["rest"][k])
    ob = body.obj("brow", pts, faces)
    if np.mean([f.normal[1] for f in ob.data.polygons]) < 0:
        ob.data.flip_normals()
    return ob, {face: brow_strip(side, BROWS[face][k])[0] - pts for face in FACES}


def eyeball(side):
    at = v3((EYE[0] * side, EYE[1], EYE[2]))
    turn = EYE_TURN if side > 0 else np.diag(v3((-1, 1, 1))) @ EYE_TURN @ np.diag(v3((-1, 1, 1)))
    rows, uv = [], []
    rings, sides = 11, 26
    for i in range(rings):
        a = math.radians(82) * i / (rings - 1)
        for k in range(sides):
            b = math.tau * k / sides
            d = v3((math.sin(a) * math.cos(b), math.cos(a), math.sin(a) * math.sin(b)))
            rows.append(at + turn @ (d * EYE_R))
            uv.append((0.5 + a / math.pi * math.cos(b), 0.5 + a / math.pi * math.sin(b)))
    ob = body.obj("eye", rows, body.net((rings, sides), close_u=True), uv)
    me = ob.data
    if np.dot(np.array(me.polygons[60].normal), v3(rows[me.polygons[60].vertices[0]]) - at) < 0:
        me.flip_normals()
    return ob


HEAD, JAW, SNOUT, JACKET, TROUSERS, BOOTS, GAUNTLETS, PAWS = head_clay(), jaw_clay(), snout_clay(), jacket_clay(), trousers_clay(), boots_clay(), gauntlet_clay(), paw_clay()

BELT_Z = -0.302
# The apron hangs from two straps that cross on the back.
STRAPS = [[(s * 0.088, 0.17, -0.150), (s * 0.108, 0.12, -0.070), (s * 0.120, 0.00, 0.020), (s * 0.075, -0.14, -0.050), (0.0, -0.185, -0.155),
           (s * -0.085, -0.17, -0.235), (s * -0.150, -0.10, -0.300)] for s in (1, -1)]
CUFF_A, CUFF_B = v3((0.352, 0.222, -0.128)), v3((0.330, 0.360, 0.008))


def fold(p):
    return np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)


def along(p, a, b):
    return ((fold(p) - a) @ (b - a)) / float((b - a) @ (b - a))


def jacket_keep(p):
    hem = -0.425 + 0.070 * ramp(p[:, 1], 0.02, 0.12)
    neck = length((p - v3((0, 0.0, 0.060))) / v3((0.140, 0.132, 0.10))) < 1
    return (p[:, 2] > hem) & ~neck & ~((np.abs(p[:, 0]) > 0.25) & (along(p, CUFF_A, CUFF_B) > 0.80))


def jacket_pin(p):
    neck = length((p - v3((0, 0.0, 0.060))) / v3((0.140, 0.132, 0.10)))
    cuff = (np.abs(p[:, 0]) > 0.25) * ramp(along(p, CUFF_A, CUFF_B), 0.66, 0.74)
    held = np.maximum.reduce([ramp(np.abs(p[:, 2] - BELT_Z), 0.024, 0.012), ramp(neck, 1.16, 1.06), cuff])
    for line in STRAPS:
        q = body.curve(line, 5)
        q = q - JACKET.grad(q)[0] * JACKET.dist(q)[:, None]
        held = np.maximum(held, ramp(np.sqrt(((p[:, None] - q[None]) ** 2).sum(-1).min(1)), 0.022, 0.012) * 0.9)
    return held


SHIN_A, SHIN_B = v3((0.128, 0.335, -0.365)), v3((0.130, 0.430, -0.480))
if SEW == "jacket":
    cloth.sew(STEM + "_jacket.npz", JACKET, ((-0.49, -0.26, -0.53), (0.49, 0.46, 0.09)), 0.0055,
              lambda p: np.minimum(JACKET.dist(p) + 0.015, TROUSERS.dist(p) + 0.004), ((-0.47, -0.25, -0.55), (0.47, 0.48, 0.09)),
              jacket_keep, jacket_pin, 11000, -0.22, 2.0)
    sys.exit(0)
if SEW == "trousers":
    cloth.sew(STEM + "_trousers.npz", TROUSERS, ((-0.24, -0.19, -0.57), (0.24, 0.52, -0.26)), 0.0055,
              lambda p: TROUSERS.dist(p) + 0.014, ((-0.24, -0.19, -0.57), (0.24, 0.52, -0.26)),
              lambda p: ((p[:, 2] < -0.310) | (p[:, 1] > 0.12)) & (along(p, SHIN_A, SHIN_B) < 0.95),
              lambda p: np.maximum(ramp(p[:, 2], -0.335, -0.318) * ramp(p[:, 1], 0.17, 0.12), ramp(along(p, SHIN_A, SHIN_B), 0.62, 0.78)), 7000, -0.22, 1.6)
    sys.exit(0)
RIG = body.Rig(OLD)
AT = RIG.at
WORN = {"goggles": "WornGoggles"}  # a part of its own on its own bone
J_PIVOT = v3((0, 0.045, 0.105))

LEFT_RIGHT = lambda k, side: k + (".R" if side > 0 else ".L")


def head_weights(p):
    # The bones turn the whole head, the ears and the jaw have their own.
    neck = ramp(p[:, 2], 0.10, 0.0)
    chest = ramp(p[:, 2], 0.02, -0.05)
    return {"head": 1 - neck, "neck": neck * (1 - chest), "spine_02": chest}


def arm_chain(p):
    out = []
    for s in ("R", "L"):
        out += [("shoulder." + s, AT["shoulder." + s], AT["upper_arm." + s]), ("upper_arm." + s, AT["upper_arm." + s], AT["lower_arm." + s]),
                ("lower_arm." + s, AT["lower_arm." + s], AT["hand." + s])]
    return out


def jacket_weights(p):
    w = RIG.by_bones(p, [("pelvis", (0, 0, -0.40), (0, 0, -0.29)), ("spine_01", (0, 0, -0.25), (0, 0, -0.15)),
                         ("spine_02", (0, 0, -0.11), (0, 0, 0.0))] + arm_chain(p), 0.030)
    for s, sg in (("R", 1), ("L", -1)):
        off = ramp(-p[:, 0] * sg, -0.02, 0.05)
        for k in ("shoulder.", "upper_arm.", "lower_arm."):
            w[k + s] = w[k + s] * (1 - off)
    return w


MUZZLE = 0.72
HEAD_SIZE = 1.50  # the face has to read from behind the ball at 12 m

# material numbers of the clothes and hard parts
CANVAS, WOOLSHOW, STRAP, GLOVE, TROUSER, BOOT, SOLE, BRASS, STEEL, SKIN, NOSE, LINER, PATCH, TONGUE, TOOTH, PIT, HEADBAND = range(1, 18)

LID, LOCK, BROW = 6, 7, 8  # among the furred parts: 1 head, 2 jaw, 3 ears, 4 tail, 5 wool
fur, gear, eyes, glass = [], [], [], []


def keep(kind, ob, weights, part=0, moves=None, lid=False):
    RIG.bind(ob, weights)
    if part:
        body.tag(ob, part)
    body.tag(ob, next((i + 1 for i, bone in enumerate(WORN) if bone in weights), 0), "worn")
    p = clay.points(ob.data)
    for k in FACES:
        d = moves[k](p) if moves and k in moves else np.zeros_like(p)
        a = ob.data.attributes.new("m_" + k, "FLOAT_VECTOR", "POINT")
        a.data.foreach_set("vector", np.asarray(d, F).ravel())
    a = ob.data.attributes.new("lid", "FLOAT", "POINT")
    a.data.foreach_set("value", np.full(len(p), float(lid), F))
    kind.append(ob)
    return ob


# Face moves on the skull: cheeks lift, lips curl. The brows move by themselves. All offsets in metres.
def lips(p, back, up):
    q = np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)
    k = near(q, (0.052, 0.190, 0.104), 0.070, 0.85)
    out = np.zeros_like(p)
    out[:, 0] = np.sign(p[:, 0]) * k * 0.35 * back
    out[:, 1] = -k * back
    out[:, 2] = k * up
    return out


def cheeks(p, up):
    q = np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)
    out = np.zeros_like(p)
    out[:, 2] = near(q, (0.100, 0.110, 0.165), 0.075, 0.85) * up
    return out


def smile_at(p):
    """At rest the mouth is shut and its corners are up, the right one a little more."""
    return (lips(p, 0.012, 0.027) + cheeks(p, 0.008)) * (0.70 + 0.35 * ramp(p[:, 0], -0.03, 0.03))[:, None] + smirk(p, 0.007)


def smirk(p, up):
    """The front of the right lip goes up and out."""
    k = near(p, (0.040, 0.240, 0.104), 0.070, 0.95) * ramp(p[:, 0], 0.000, 0.034)
    out = np.zeros_like(p)
    out[:, 0], out[:, 2] = k * up * 0.15, k * up
    return out


def whisk(p, up):
    """The moustache speaks for the hidden mouth: its tips swing up and out in a grin, down when he braces."""
    q = np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)
    k = near(q, (0.120, 0.215, 0.085), 0.110, 0.8) * (0.25 + 0.75 * ramp(q[:, 0], 0.045, 0.140))
    out = np.zeros_like(p)
    out[:, 0], out[:, 2] = np.sign(p[:, 0]) * k * max(up, 0) * 0.35, k * up
    return out


FACE = {
    "blink": lambda p: np.zeros_like(p),
    "wince_squint": lambda p: cheeks(p, 0.012),
    "cheer_grin": lambda p: lips(p, 0.008, 0.016) + smirk(p, 0.008) + cheeks(p, 0.018) + whisk(p, 0.055),
    "brace_grimace": lambda p: lips(p, 0.010, 0.012) + whisk(p, -0.032),
    "shout_open": lambda p: lips(p, 0.004, 0.008),
    "species_quirk": lambda p: smirk(p, 0.008),
}


def jaw_move(deg):
    return lambda p: body.turn_about(p, J_PIVOT, (1, 0, 0), -deg, ramp(p[:, 1], 0.03, 0.11))


JAWS = {"shout_open": jaw_move(24), "cheer_grin": jaw_move(4.5), "brace_grimace": jaw_move(3)}

say("solids")
head = HEAD.mesh("head", (-0.24, -0.23, -0.10), (0.24, 0.40, 0.42), 0.0045, 2700)
keep(fur, head, head_weights(clay.points(head.data)), 1, FACE)
jaw = JAW.mesh("jaw", (-0.09, -0.03, 0.03), (0.09, 0.33, 0.16), 0.004, 260)
keep(fur, jaw, {"head": 0.0, "jaw": 1.0}, 2, JAWS)


def lock(root, way, long_, wide, bend, weights):
    """A pointed lock of hair: a flat tapering body that carries short fur of its own."""
    way = v3(way) / np.linalg.norm(way)
    line = np.array([v3(root) + way * long_ * t + v3(bend) * long_ * t * t for t in (-0.12, 0.18, 0.48, 0.76, 1.0)], F)
    ob = body.tube("lock", line, [wide * k for k in (0.70, 1.0, 0.78, 0.42, 0.03)], 6, flat=0.34)
    run_ = np.gradient(line, axis=0)
    a = ob.data.attributes.new("way", "FLOAT_VECTOR", "POINT")
    a.data.foreach_set("vector", np.repeat(run_ / length(run_)[:, None], 6, 0).astype(F).ravel())
    keep(fur, ob, weights, LOCK, FACE)


dice = np.random.default_rng(5)


def on_head(at):
    want = v3(at)[None]
    for _ in range(10):
        n, slope = HEAD.grad(want)
        want = want - n * np.clip(HEAD.dist(want) / np.maximum(slope, 0.3), -0.05, 0.05)[:, None]
    return want[0], n[0]


# The moustache of an old machinist: pale tufts that sweep out from under the snout.
for s in (1, -1):
    for i, (x, y, z, long_, drop) in enumerate(((0.020, 0.276, 0.106, 0.070, -0.42), (0.036, 0.262, 0.108, 0.092, -0.34), (0.050, 0.240, 0.108, 0.104, -0.40), (0.056, 0.212, 0.106, 0.086, -0.62))):
        at, n = on_head((s * x, y, z))
        lock(at - n * 0.010, (s * 1.0, 0.05 - 0.12 * i, drop), long_, 0.036, (s * 0.06, -0.10, 0.22), {"head": 1.0})
# From behind, his edge: the pale crown stands up in tufts, and pale locks hang over the scarf at the nape.
# No two alike: an even row reads as petals or as teeth.
CROWN = 0.27
for x, y, long_, wide, out, up in ((-0.092, -0.070, 0.058, 0.022, -0.75, 0.50), (-0.066, -0.108, 0.092, 0.027, -0.52, 0.62), (-0.046, -0.050, 0.064, 0.021, -0.10, 0.80), (-0.012, -0.112, 0.104, 0.030, -0.30, 0.74),
                                   (0.022, -0.080, 0.070, 0.022, 0.26, 0.90), (0.040, -0.122, 0.090, 0.028, 0.12, 0.60), (0.082, -0.084, 0.068, 0.023, 0.82, 0.44)):
    at, n = on_head((x, y, 0.36))
    lock(at - n * 0.012, (out, -0.62, up), long_, wide, (0.28, -0.40, -0.30), {"head": 1.0})
for x, y, long_, wide, out in ((-0.136, -0.100, 0.074, 0.030, -0.60), (-0.108, -0.150, 0.052, 0.022, -0.10), (-0.058, -0.192, 0.080, 0.033, -0.34), (0.010, -0.205, 0.058, 0.024, 0.16),
                               (0.040, -0.200, 0.084, 0.030, -0.06), (0.104, -0.160, 0.066, 0.031, 0.50), (0.138, -0.096, 0.080, 0.026, 0.56)):
    at, n = on_head((x, y, 0.118))
    lock(at - n * 0.011, (out, -0.30, -0.92), long_, wide * 1.15, (0.18, -0.20, 0.16), {"head": 1.0})
collar, COLLAR_LINE = collar_mesh()
keep(fur, collar, {"spine_02": 1.0}, 5)
# One end of the scarf has come loose and flies behind him: seen from the chase view beside the head.
loose = body.curve([(0.075, -0.135, 0.030), (0.130, -0.225, 0.045), (0.205, -0.300, 0.020), (0.285, -0.350, 0.055), (0.365, -0.400, 0.030)], 5)
flag = body.tube("scarfend", loose, np.interp(np.linspace(0, 1, len(loose)), (0, 0.3, 0.95, 1), (0.030, 0.040, 0.050, 0.040)), 10, flat=0.30)
way = np.repeat(np.linspace(0, 1, len(loose)), 10)[: len(flag.data.vertices)]
keep(fur, flag, {"spine_02": 1 - 0.5 * way, "tail.01": 0.5 * way}, 5)
say("fur bodies")

jacket, JACKET_CAST = cloth.wear("jacket", STEM + "_jacket.npz", 3600)
keep(gear, jacket, jacket_weights(clay.points(jacket.data)), CANVAS)
trousers, TROUSER_CAST = cloth.wear("trousers", STEM + "_trousers.npz", 1500)
keep(gear, trousers, {"pelvis": 1.0}, TROUSER)
boots = BOOTS.mesh("boots", (-0.22, 0.32, -0.67), (0.22, 0.66, -0.38), 0.0045, 1000)
keep(gear, boots, {"pelvis": 1.0}, BOOT)
for s in (1, -1):
    sole = body.outward(body.obj("sole", *(lambda pts: (pts, body.net((4, 20), close_u=True) + [tuple(range(20))[::-1], tuple(range(60, 80))]))(
        [((0.132 + 0.044 * math.cos(a) * w) * s, 0.515 + 0.112 * math.sin(a) * w + 0.0, -0.628 + z + 0.10 * max(0, 0.112 * math.sin(a)))
         for w, z in ((0.92, 0.0), (1.04, 0.006), (1.04, 0.026), (0.94, 0.034)) for a in [math.tau * k / 20 for k in range(20)]])))
    keep(gear, sole, {"pelvis": 1.0}, SOLE)
    for t in (0.0, 1.0):
        top = v3((0.130, 0.428 + 0.030 * t, -0.482 - 0.055 * t))
        way = v3((0, 0.36, -0.93))
        m = body.frame(way)
        ring = [(top + m @ v3((0.075 * math.cos(a), 0.075 * math.sin(a), 0))) * v3((s, 1, 1)) for a in [math.tau * k / 9 for k in range(9)]]
        keep(gear, body.strap("bootstrap", BOOTS, ring, 0.020, 0.006, 3, loop=True), {"pelvis": 1.0}, STRAP)
for ob in (GAUNTLETS.mesh("gauntlets", (-0.44, 0.20, -0.16), (0.44, 0.46, 0.12), 0.0036, 1100),):
    x = clay.points(ob.data)[:, 0]
    keep(gear, ob, {"lower_arm.R": 0.75 * (x > 0), "hand.R": 0.25 * (x > 0), "lower_arm.L": 0.75 * (x < 0), "hand.L": 0.25 * (x < 0)}, GLOVE)
for s in (1, -1):
    for t, r_ in ((0.10, 0.0735), (0.86, 0.0600)):
        a_, b_ = v3((0.342, 0.292, -0.062)), v3((0.327, 0.376, 0.026))
        m, at = body.frame(b_ - a_), a_ + (b_ - a_) * t
        ring = [(at + m @ v3((r_ * math.cos(a), r_ * math.sin(a), 0))) * v3((s, 1, 1)) for a in [math.tau * k / 9 for k in range(9)]]
        keep(gear, body.strap("gauntletstrap", GAUNTLETS, ring, 0.018, 0.0055, 3, loop=True), {LEFT_RIGHT("lower_arm", s): 0.75, LEFT_RIGHT("hand", s): 0.25}, STRAP)
paws = PAWS.mesh("paws", (-0.42, 0.28, -0.07), (0.42, 0.53, 0.17), 0.0032, 2300)
p = clay.points(paws.data)
curl = PAWS.share(p, "curl", 0.010)
keep(gear, paws, {"hand.R": (1 - curl) * (p[:, 0] > 0), "curl.R": curl * (p[:, 0] > 0), "hand.L": (1 - curl) * (p[:, 0] < 0),
                  "curl.L": curl * (p[:, 0] < 0)}, SKIN)
for s in (1, -1):
    for nail in NAILS:
        keep(gear, body.tube("claw", body.curve([q * v3((s, 1, 1)) for q in nail], 4), np.interp(np.linspace(0, 1, 9), (0, 0.5, 1), (0.0165, 0.0140, 0.0016)), 8, flat=0.7), {LEFT_RIGHT("curl", s): 1.0}, PATCH)
say("clothes")

# harness: two shoulder straps, a chest strap, a wide tool belt, brass where they meet
SPINE = {"spine_02": 1.0}


def torso_weights(ob):
    q = clay.points(ob.data)
    return RIG.by_bones(q, [("pelvis", (0, 0, -0.40), (0, 0, -0.29)), ("spine_01", (0, 0, -0.25), (0, 0, -0.15)), ("spine_02", (0, 0, -0.11), (0, 0, 0.0))], 0.030)


for line in STRAPS:
    st = body.strap("strap", JACKET, line, 0.046, 0.0120)
    keep(gear, st, torso_weights(st), STRAP)


def panel(name, across, down, lift, thick):
    """A sheet of leather over the front of the shirt. across, down: rows of x and z; a row may be narrower than the next."""
    rows = []
    for z, half in zip(down, across):
        for x in np.linspace(-half, half, 13):
            q = v3((x, 0.30, z))[None]
            for _ in range(40):
                q = q - v3((0, 1, 0)) * np.clip(JACKET_CAST.dist(q), 0.0005, 0.02)[:, None]
            rows.append(q[0])
    rows, shape = np.array(rows, F).reshape(len(down), 13, 3), (len(down), 13)
    for _ in range(14):  # leather is stiff: it spans the folds of the shirt
        y = np.pad(rows[:, :, 1], 1, mode="edge")
        rows[:, :, 1] = np.maximum(rows[:, :, 1], (y[:-2, 1:-1] + y[2:, 1:-1] + y[1:-1, :-2] + y[1:-1, 2:]) / 4)
    out = rows + v3((0, lift + thick, 0))
    pts = np.concatenate([out.reshape(-1, 3), (rows + v3((0, lift - 0.002, 0))).reshape(-1, 3)])
    n, f = out.shape[0] * 13, body.net(shape)
    faces = list(f) + [tuple(n + k for k in q[::-1]) for q in f]
    edge_ = [k for k in range(13)] + [i * 13 + 12 for i in range(1, shape[0])] + [(shape[0] - 1) * 13 + k for k in range(11, -1, -1)] + [i * 13 for i in range(shape[0] - 2, 0, -1)]
    faces += [(a, b, b + n, a + n) for a, b in zip(edge_, edge_[1:] + edge_[:1])]
    return body.outward(body.obj(name, pts, faces))


bib = panel("bib", (0.098, 0.104, 0.112, 0.128, 0.150, 0.160, 0.164), (-0.128, -0.150, -0.180, -0.215, -0.250, -0.285, -0.330), 0.017, 0.008)
keep(gear, bib, torso_weights(bib), GLOVE)
pocket = panel("pocket", (0.052, 0.054, 0.054, 0.050), (-0.196, -0.206, -0.236, -0.258), 0.031, 0.007)
keep(gear, pocket, torso_weights(pocket), GLOVE)
belt = body.strap("belt", JACKET, [(0.21 * math.sin(a), 0.18 * math.cos(a), BELT_Z) for a in [math.tau * k / 12 for k in range(12)]], 0.056, 0.014, 4, loop=True)
keep(gear, belt, {"pelvis": 0.6, "spine_01": 0.4}, STRAP)


def buckle(at, way, w, h, bone, bar=0.0045):
    m = body.frame(way)
    ring = [v3(at) + m @ v3((x * w / 2, y * h / 2, 0)) for x, y in ((-1, -0.7), (-0.7, -1), (0.7, -1), (1, -0.7), (1, 0.7), (0.7, 1), (-0.7, 1), (-1, 0.7))]
    pts = []
    k = len(ring)
    c = v3(at)
    for q in ring:
        o = (q - c) / np.linalg.norm(q - c)
        for a in range(6):
            t = math.tau * a / 6
            pts.append(q + (o * math.cos(t) + m[:, 2] * math.sin(t)) * bar)
    ob = body.outward(body.obj("buckle", pts, body.net((k, 6), close_u=True, close_v=True)))
    keep(gear, ob, bone, BRASS)
    keep(gear, body.tube("tongue", [c - m[:, 0] * w * 0.5, c + m[:, 0] * w * 0.5], [bar * 0.8] * 2, 6), bone, BRASS)


def on_jacket(at, lift):
    q = v3(at)[None]
    for _ in range(6):
        n, _ = JACKET_CAST.grad(q)
        q = q - n * np.clip(JACKET_CAST.dist(q), -0.05, 0.05)[:, None]
    n, _ = JACKET_CAST.grad(q, 0.012)
    return q[0] + n[0] * lift, n[0]


for at, w, h, bone in [((0.0, 0.20, BELT_Z), 0.062, 0.060, {"pelvis": 0.6, "spine_01": 0.4}), ((0.090, 0.17, -0.146), 0.046, 0.038, SPINE), ((-0.090, 0.17, -0.146), 0.046, 0.038, SPINE)]:
    q, n = on_jacket(at, 0.018)
    buckle(q, n, w, h, bone)
# where the straps cross
q, n = on_jacket((0.0, -0.20, -0.155), 0.012)
keep(gear, body.lathe("stud", q, n, [(0.0, 0.0), (0.030, 0.0), (0.031, 0.004), (0.024, 0.008), (0.0, 0.009)], 20), SPINE, BRASS)
for s in (1, -1):
    q, n = on_jacket((s * 0.190, 0.045, -0.350), 0.026)
    pouch = Clay(False).add(block(q, (0.028, 0.040, 0.036), 0.012, body.frame(n)[:, [2, 0, 1]])).add(
        block(q + n * 0.010 + v3((0, 0, 0.020)), (0.026, 0.043, 0.018), 0.008, body.frame(n)[:, [2, 0, 1]]), 0.003)
    keep(gear, pouch.mesh("pouch", q - 0.07, q + 0.07, 0.004, 220), {"pelvis": 0.7, "spine_01": 0.3}, STRAP)

# small smoked lenses, low on the snout: he looks over them
GOG = {"goggles": 1.0}
G = 0.56
gway = v3((0.14, 0.93, 0.34))
LENS_AT = (0.046, 0.274, 0.172)
for s in (1, -1):
    w = v3((gway[0] * s, gway[1], gway[2]))
    w /= np.linalg.norm(w)
    c = v3((s * LENS_AT[0], *LENS_AT[1:]))
    keep(gear, body.lathe("cup", c - w * 0.030, w, [(r_ * G, h * G) for r_, h in ((0.036, 0.0), (0.055, 0.004), (0.058, 0.020), (0.055, 0.026))], 26), GOG, STRAP)
    keep(gear, body.lathe("rim", c - w * 0.006, w, [(r_ * G, h * G) for r_, h in ((0.050, 0.0), (0.0575, 0.001), (0.0600, 0.006), (0.0600, 0.018), (0.0570, 0.024), (0.0500, 0.024), (0.0465, 0.020), (0.0465, 0.004))], 28), GOG, BRASS)
    for k in range(6):
        a = math.tau * (k + 0.5) / 6
        m = body.frame(w)
        keep(gear, body.lathe("screw", c + w * 0.017 * G + m @ v3((0.0545 * G * math.cos(a), 0.0545 * G * math.sin(a), 0)), w, [(0.0, 0.0), (0.004, 0.0), (0.0038, 0.0035), (0.0, 0.0045)], 6), GOG, STEEL)
    lens = body.lathe("lens", c, w, [(r_ * G, h * G) for r_, h in ((0.0465, 0.010), (0.040, 0.0145), (0.026, 0.0185), (0.012, 0.0200), (0.0005, 0.0203))], 24)
    keep(glass, lens, GOG)
    pit = body.lathe("pit", c, w, [(r_ * G, h * G) for r_, h in ((0.0465, 0.006), (0.030, -0.004), (0.0005, -0.008))], 18)
    keep(gear, pit, GOG, PIT)
keep(gear, body.tube("bridge", [(-0.019, 0.288, 0.184), (0, 0.295, 0.193), (0.019, 0.288, 0.184)], [0.0046] * 3, 8), GOG, BRASS)
BAND = body.curve([(0.074, 0.232, 0.172), (0.132, 0.120, 0.186), (0.166, -0.05, 0.215), (0.100, -0.185, 0.228), (0.0, -0.215, 0.232),
                   (-0.100, -0.185, 0.228), (-0.166, -0.05, 0.215), (-0.132, 0.120, 0.186), (-0.074, 0.232, 0.172)], 5)
for _ in range(6):
    off, slope = HEAD.grad(BAND)
    BAND = BAND - off * np.clip(HEAD.dist(BAND) / np.maximum(slope, 0.3), -0.05, 0.05)[:, None]
off = HEAD.grad(BAND, 0.006)[0]
sides = []
for s in (1, -1):
    w = v3((gway[0] * s, gway[1], gway[2]))
    w /= np.linalg.norm(w)
    c = v3((s * LENS_AT[0], *LENS_AT[1:]))
    out = v3((s, 0, 0)) - w * float(w[0] * s)
    out = out / np.linalg.norm(out)
    sides.append((c + out * 0.031 - w * 0.008, out))
line = body.curve([sides[0][0], *(BAND + off * 0.007)[1::2], sides[1][0]], 3)
ways = np.gradient(line, axis=0)
ways /= length(ways)[:, None]
face_ = np.concatenate([[sides[0][1]], off[1::2], [sides[1][1]]])
face_ = np.stack([np.interp(np.linspace(0, len(face_) - 1, len(line)), range(len(face_)), face_[:, i]) for i in range(3)], 1)
face_ -= ways * np.einsum("ij,ij->i", face_, ways)[:, None]
face_ /= length(face_)[:, None]
wide = np.cross(face_, ways)
rows = np.stack([line + wide * a * np.interp(face_[:, 1:2], (-1.0, 0.2), (0.0230, 0.0110)) + face_ * h for a, h in ((-1, -0.007), (-1, 0.004), (-0.84, 0.007), (0.84, 0.007), (1, 0.004), (1, -0.007))], 1).reshape(-1, 3)
band = body.outward(body.obj("band", rows, body.net((len(line), 6), close_u=True) + [tuple(range(6))[::-1], tuple((len(line) - 1) * 6 + j for j in range(6))]))
keep(gear, band, GOG, HEADBAND)
BAND = line
buckle((0.0, -0.224, 0.235), (0, -1, 0.05), 0.056, 0.056, GOG, 0.0055)

# He finds his way by sound: a brass listening rod runs from the frame of the ball to his right ear, and an ear trumpet stands up
# from the left one, higher than his head. From behind it is what tells him from everybody else.
EARS = {1: v3((0.160, -0.030, 0.205)), -1: v3((-0.160, -0.030, 0.205))}
for s in (1, -1):
    at, n = on_head(EARS[s])
    keep(gear, body.lathe("pad", at - n * 0.004, n, [(0.0, 0.0), (0.040, 0.0), (0.043, 0.008), (0.038, 0.018), (0.026, 0.020), (0.0, 0.020)], 22), {"head": 1.0}, STRAP)
    if s > 0:
        keep(gear, body.lathe("cup", at + n * 0.012, n, [(0.0, 0.0), (0.030, 0.0), (0.032, 0.006), (0.022, 0.020), (0.012, 0.028), (0.0, 0.029)], 20), {"head": 1.0}, BRASS)
        # The foot stands on the round rail of the seat, 0.57 from the middle and 0.21 down, and stays there: no clip moves the root.
        # The upper end goes with the head. Between them the rod bends. `held` is the share of the head, which is drawn larger about
        # its bone, so every point is counted back from where it has to end up.
        neck_, grown = AT["head"], HEAD_SIZE - 1
        cup_at, rail_at = neck_ + (at + n * 0.036 - neck_) * HEAD_SIZE, v3((0.550, -0.150, -0.185))
        line = body.curve([cup_at, cup_at + v3((0.120, -0.015, 0.000)), rail_at + v3((-0.045, 0.018, 0.225)), rail_at + v3((-0.003, 0.000, 0.060)), rail_at], 7)
        held = ramp(np.linspace(0, 1, len(line)), 0.90, 0.06).astype(F)
        rod = (line + np.outer(held * grown, neck_)) / (1 + held * grown)[:, None]
        keep(gear, body.tube("rod", rod, 0.0092 / (1 + held * grown), 8), {"head": np.repeat(held, 8), "root": 1 - np.repeat(held, 8)}, BRASS)
        keep(gear, body.lathe("foot", rail_at, rail_at - line[-3], [(0.0, -0.050), (0.015, -0.048), (0.018, -0.018), (0.036, -0.003), (0.039, 0.009), (0.0, 0.010)], 16), {"root": 1.0}, STEEL)

    else:
        pipe = body.curve([at + n * 0.012, (-0.222, -0.042, 0.226), (-0.240, -0.056, 0.280), (-0.246, -0.068, 0.330)], 6)
        keep(gear, body.tube("pipe", pipe, np.linspace(0.0135, 0.0165, len(pipe)), 12), {"head": 1.0}, BRASS)
        keep(gear, body.lathe("sleeve", pipe[-1] - (pipe[-1] - pipe[-3]) * 0.8, pipe[-1] - pipe[-3], [(0.0, 0.0), (0.0215, 0.0), (0.0225, 0.004), (0.0225, 0.016), (0.0215, 0.020), (0.0, 0.020)], 16), {"head": 1.0}, STRAP)
        bell_at, bell_way = pipe[-1], v3((-0.33, -0.50, 0.80))
        bell = [(0.0, -0.004), (0.0165, 0.0), (0.0190, 0.022), (0.0265, 0.044), (0.0420, 0.064), (0.0640, 0.078), (0.0760, 0.083), (0.0785, 0.087), (0.0760, 0.091),
                (0.0630, 0.085), (0.0400, 0.071), (0.0240, 0.050), (0.0150, 0.030), (0.0, 0.028)]
        keep(gear, body.lathe("bell", bell_at, bell_way, bell, 28), {"head": 1.0}, BRASS)
        keep(gear, body.lathe("bell_dark", bell_at, bell_way, [(0.0415, 0.0735), (0.0250, 0.0525), (0.0150, 0.034), (0.0005, 0.033)], 22), {"head": 1.0}, PIT)

# nose, lids, mouth, whiskers
snout = SNOUT.mesh("snout", (-0.05, 0.28, 0.10), (0.05, 0.43, 0.20), 0.0018, 900)
keep(gear, snout, {"snout": 1.0}, NOSE, {k: FACE[k] for k in ("brace_grimace",)})
for s in (1, -1):
    obs, shuts, squints = lids(s)
    line, line_shut, line_squint = lash(s)
    for kind, part, ob, shut, sq in (*((fur, LID, *row) for row in zip(obs, shuts, squints)), (gear, LINER, line, line_shut, line_squint)):
        keep(kind, ob, {"head": 1.0}, part, {"blink": lambda p, d=shut: d, "wince_squint": lambda p, d=sq: d,
                                             "cheer_grin": lambda p, d=sq: d * 0.70, "brace_grimace": lambda p, d=sq: d * 0.6,
                                             "species_quirk": lambda p, d=sq, k=s: d * (-0.15 if k < 0 else 0.55)}, lid=True)
    # Halfway down a lid takes the straight way and would cut through the eyeball: the ball draws in under it.
    draw_in = lambda by, m=v3((EYE[0] * s, EYE[1], EYE[2])): lambda p: (m - p) * (by / EYE_R)
    keep(eyes, eyeball(s), {"head": 1.0}, 0, {"blink": draw_in(0.0068), "wince_squint": draw_in(0.0014), "cheer_grin": draw_in(0.0005),
                                              "brace_grimace": draw_in(0.0006), "species_quirk": draw_in(0.0006)}, lid=True)
    hair, moved = brow_hair(s)
    keep(fur, hair, {"head": 1.0}, BROW, {k: (lambda p, d=d: d) for k, d in moved.items()}, lid=0.5)
    for i in range(5):
        root = v3((s * (0.036 + 0.004 * (i % 2)), 0.276 - 0.012 * i, 0.128 + 0.007 * (i % 3)))
        way = v3((s * 1.0, 0.35 - 0.14 * i, 0.32 - 0.16 * (i % 3)))
        way /= np.linalg.norm(way)
        ln = 0.088 + 0.008 * i
        root = root + smile_at(root[None])[0]  # the smile below bends skin; a whisker only moves with its root
        keep(gear, body.tube("whisker", [root + way * ln * t + v3((0, -0.02, -0.022)) * t * t for t in np.linspace(0, 1, 12)], np.linspace(0.0014, 0.0008, 12), 3, cap=False),
             {"snout": 1.0}, PATCH, lid=True)
tongue = Clay().add(limb((0, 0.08, 0.108), (0, 0.215, 0.104), 0.030, 0.018, flat=0.35))
keep(gear, tongue.mesh("tongue", (-0.05, 0.03, 0.07), (0.05, 0.29, 0.14), 0.004, 120), {"jaw": 1.0}, TONGUE, JAWS)

say("hard parts")

# ---------------------------------------------------------------- joining, light, paint

FUR, GEAR = body.join(fur, "FurBase"), body.join(gear, "Gear")
EYES, GLASS = body.join(eyes, "Eyes"), body.join(glass, "Lenses")
for ob in (FUR, EYES, GLASS):
    ob.data.shade_smooth()
body.smooth(GEAR, 48)
size = GEAR.data.attributes.new("big", "FLOAT", "FACE")
part = np.empty(len(GEAR.data.polygons), np.int32)
GEAR.data.attributes["part"].data.foreach_get("value", part)
size.data.foreach_set("value", np.choose(np.isin(part, [TROUSER, BOOT, SOLE]).astype(int), [1.0, 0.7]).astype(F))
body.unwrap(GEAR, 0.003, 66, "big")
size = FUR.data.attributes.new("big", "FLOAT", "FACE")
size.data.foreach_set("value", np.ones(len(FUR.data.polygons), F))
body.unwrap(FUR, 0.004, 75, "big")
say("unwrapped")

fp, fn = clay.points(FUR.data), clay.normals(FUR.data)
gp, gn = clay.points(GEAR.data), clay.normals(GEAR.data)
# The brows move, so they throw no baked shade: it would stay on the forehead as a crumpled patch when they come down.
still = FUR.copy()
still.data = FUR.data.copy()
hairy = np.empty(len(still.data.polygons), np.int32)
still.data.attributes["part"].data.foreach_get("value", hairy)
bm = bmesh.new()
bm.from_mesh(still.data)
bm.faces.ensure_lookup_table()
bmesh.ops.delete(bm, geom=[bm.faces[i] for i in np.flatnonzero(hairy == BROW)], context="FACES")
bm.to_mesh(still.data)
bm.free()
fur_ao = clay.shade([still, GEAR], fp, fn, 28, 0.20)
gear_ao = clay.shade([still, GEAR], gp, gn, 28, 0.20)
bpy.data.objects.remove(still)
say("light")

# Velvet of a mole: dark and warm, silver where it turns away. From behind the coat hangs in the shade: BACK is a step lighter.
BACK = srgb("876d59")
COAT, DEEP, SOOT, SILVER, PALE, CREAM, OLD, EDGE = [srgb(h) for h in ("745c4b", "523f34", "1d1716", "a89684", "a58c78", "eadbbc", "e4d5b6", "d6c2a2")]
sheet = bake.Sheet(FUR, SIZE, "part")
p, n = sheet.p, sheet.n
ao = sheet.vertex(fur_ao)
ao = np.where(np.isin(sheet.tag, (1, 2)) & (sheet.p[:, 2] < 0.20), 0.45 + 0.55 * ao, ao)  # the cheeks hang in the shade of the head as it is
q = p.copy()
q[:, 0] = np.abs(q[:, 0])
rough_edge = (noise(p, 0.012) - 0.5) * 0.020 + (noise(p, 0.035) - 0.5) * 0.022
col = np.tile(COAT, (len(p), 1)).astype(F)
ln = np.full(len(p), 0.020, F)
is_head, is_jaw, is_wool, is_lid, is_lock, is_brow = [sheet.tag == k for k in (1, 2, 5, LID, LOCK, BROW)]
way_of = np.zeros(len(FUR.data.vertices) * 3, F)
FUR.data.attributes["way"].data.foreach_get("vector", way_of)
way_of = sheet.vertex(way_of.reshape(-1, 3))

# dark over the skull, paler towards the snout and round the mouth
mix = lay(col, DEEP, ramp(p[:, 2] + rough_edge, 0.24, 0.33) * ramp(p[:, 1], -0.06, 0.06) * 0.45)
mix = lay(mix, BACK, ramp(-p[:, 1] + rough_edge, -0.04, 0.10) * 0.90)
rough_edge = rough_edge * 0.45
white = np.maximum(ramp(p[:, 2] + rough_edge, 0.150, 0.115) * ramp(p[:, 1], 0.06, 0.14), near(q, (0, 0.320, 0.150), 0.080, 0.7) * 0.8)
mix = lay(mix, PALE, white * 0.85)
# Seen from behind, the coat is pale wherever it turns away from the eye, and the old fur of the crown ends in ragged tongues above the strap.
turned = ramp(n @ v3((0, -0.94, 0.34)).astype(F) + (noise(p, 0.018) - 0.5) * 0.35, 0.58, 0.26) * ramp(-p[:, 1] + (noise(p, 0.022) - 0.5) * 0.090, -0.070, 0.070)
mix = lay(mix, EDGE, turned * 0.90)
nape = ramp(p[:, 2] + (noise(p, 0.020) - 0.5) * 0.070 + rough_edge, 0.150, 0.118) * ramp(-p[:, 1], 0.030, 0.090)
mix = lay(mix, EDGE, nape * 0.92)  # the locks over the scarf grow out of this
tongue_ = np.abs(((p[:, 0] + (noise(p, 0.040) - 0.5) * 0.030) / 0.046) % 1.0 - 0.5) * 2
mix = lay(mix, OLD, ramp(p[:, 2] + rough_edge * 1.4 - 0.262 - 0.052 * tongue_, -0.004, 0.006) * ramp(-p[:, 1], -0.090, 0.000))
on_muzzle = ramp(p[:, 1], 0.150, 0.180)
skin = mix.copy()
rim = near(q, EYE, EYE_R + 0.006, 0.20)
mix = lay(mix, SOOT, rim * 0.45)
lip = np.abs(JAW.dist(p))
mix = lay(mix, SOOT, ramp(lip, 0.0065, 0.0035) * on_muzzle * 0.95)
mix = lay(mix, SOOT, ramp(JAW.dist(p), 0.0, -0.004) * on_muzzle)
throat = ramp(p[:, 2], 0.07, 0.03)
col[is_head] = mix[is_head]
moustache = is_lock & (p[:, 1] > 0.10)
col[is_lock & ~moustache] = np.where(p[:, 2:3] > CROWN, OLD, EDGE).astype(F)[is_lock & ~moustache]
col[moustache] = lay(np.tile(CREAM, (len(p), 1)).astype(F), SILVER, noise(p, 0.010) * 0.6)[moustache]
ln[is_lock] = 0.026
L = 0.024 + 0.006 * ramp(-p[:, 1], 0.02, 0.12)  # velvet: short, dense, the same all over
L *= 1 - 0.75 * near(q, EYE, EYE_R + 0.010, 0.35)
L *= 1 - 0.8 * near(q, (0, 0.345, 0.150), 0.060, 0.6)
L *= ramp(lip, 0.0015, 0.009) * 0.85 + 0.15
L *= 1 - ramp(JAW.dist(p), 0.0, -0.004)
from_band = np.full(len(p), 1.0, F)
for a in BAND:
    from_band = np.minimum(from_band, length(p - a))
L *= 0.15 + 0.85 * ramp(from_band, 0.018, 0.034)  # the strap presses the fur down
ln[is_head] = L[is_head]
col[is_brow] = lay(np.tile(CREAM, (len(p), 1)).astype(F), SILVER, noise(p, 0.008) * 0.6)[is_brow]
ln[is_brow] = 0.027

jawc = lay(np.tile(PALE, (len(p), 1)).astype(F), SOOT, ramp(HEAD.dist(p), 0.0045, 0.0015) * on_muzzle)
ln[is_jaw] = (0.012 * ramp(HEAD.dist(p), 0.0, 0.010) * (1 - 0.5 * ramp(p[:, 1], 0.12, 0.24)))[is_jaw]
col[is_jaw] = jawc[is_jaw]

off_eye = length(q - v3(EYE)) - EYE_R
# The lower lid wears the coat behind a narrow dark edge, or it looks like a black wedge. The upper one is coat too: seen when she blinks, not at rest.
along, high = lid_angles(q)
lower = (high < (LOW_EDGE(along) + LID_EDGES[0](along)) / 2)[:, None]
lid = np.where(lower, lay(skin, SOOT, ramp(high, LOW_EDGE(along) - 9, LOW_EDGE(along) - 6)), lay(skin, PALE, np.full(len(p), 0.45))).astype(F)
col[is_lid] = lid[is_lid]
ln[is_lid] = (0.0020 * ramp(off_eye, 0.0056, 0.0074))[is_lid]

wool = lay(np.tile(srgb("5f7a45"), (len(p), 1)).astype(F), srgb("3c5230"), noise(p, 0.022) * 0.8)
col[is_wool] = wool[is_wool]
ln[is_wool] = 0.016

# comb: from the nose over the skull and down the neck, along the tail, up the ears
guides = [((0, 0.34, 0.15), (0, -1, 0.35)), ((0, 0.20, 0.24), (0, -0.8, 0.6)), ((0, 0.05, 0.38), (0, -1, 0.1)), ((0, -0.15, 0.30), (0, -0.3, -1)),
          ((0, -0.18, 0.10), (0, -0.1, -1)), ((0.05, 0.28, 0.12), (0.35, -1, -0.1)), ((-0.05, 0.28, 0.12), (-0.35, -1, -0.1))]
for s in (1, -1):
    guides += [((s * 0.13, 0.08, 0.15), (s * 0.55, -0.8, -0.35)), ((s * 0.19, -0.02, 0.11), (s * 0.45, -0.75, -0.75)), ((s * 0.16, 0.0, 0.25), (s * 0.2, -1, -0.45)),
               ((s * 0.08, 0.12, 0.29), (s * 0.4, -0.6, 0.6)), ((s * 0.09, 0.0, 0.02), (s * 0.1, -0.2, -1))]
comb = clay.flow(p, n, guides, 0.075)
comb[is_lock] = way_of[is_lock]
twist = (noise(p, 0.030) - 0.5)[:, None] * 0.9
side = np.cross(n, comb)
comb = comb + side * twist
comb[is_wool] = side[is_wool] * (noise(p, 0.014)[is_wool] * 4 - 2)[:, None] + comb[is_wool] * (noise(p + 5, 0.014)[is_wool] * 4 - 2)[:, None]
lean = np.where(is_wool, 0.55, 0.80)
comb = comb / np.maximum(length(comb), 1e-6)[:, None] * lean[:, None]
# Streaks that run with the hair: fine noise averaged along the comb, then grizzled tips over the red.
streak, broad = np.zeros(len(p), F), np.zeros(len(p), F)
for k in range(-5, 6):
    streak += noise(p + comb * k * 0.0035, 0.0045) / 11
    broad += noise(p + comb * k * 0.010, 0.013) / 11
streak = np.where(is_wool, 0.5 + (noise(p, 0.010) - 0.5) * 1.2, (streak - 0.5) * 2.6 + (broad - 0.5) * 1.5 + 0.5)
col = col * np.clip(0.95 + 0.14 * streak, 0.86, 1.14)[:, None]
ln[is_head] *= np.clip(1 + (broad - 0.5) * 1.8, 0.65, 1.30)[is_head]  # locks, not a lawn
col = lay(col, SILVER, np.clip((streak - 0.55) * 0.5, 0, 0.13) * is_head)  # silver tips
ao[is_lid] = np.maximum(ao, 0.85)[is_lid]  # a lid moves: the shade of the open eye would stay on it
col *= (0.80 + 0.20 * ao)[:, None]
flow = np.stack([np.einsum("ij,ij->i", comb, sheet.t) * 0.5 + 0.5, np.einsum("ij,ij->i", comb, sheet.b) * 0.5 + 0.5, np.clip(ln / 0.064, 0, 1), ao], 1)
stem = STEM
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bake.save(sheet.image(col), stem + "_fur_c.png", True)
bake.save(sheet.image(flow, 0.5), stem + "_fur_f.png")
say("fur painted")

sheet = bake.Sheet(GEAR, SIZE * 2, "part")
p, n = sheet.p, sheet.n
ao = sheet.vertex(gear_ao)
me = GEAR.data
# how sharp an edge sticks out: worn there
bend = np.zeros(len(me.vertices), F)
cnt = np.zeros(len(me.vertices), F)
ed = np.empty(len(me.edges) * 2, np.int32)
me.edges.foreach_get("vertices", ed)
ed = ed.reshape(-1, 2)
gap = gp[ed[:, 1]] - gp[ed[:, 0]]
gl = np.maximum(length(gap), 1e-5)[:, None]
np.add.at(bend, ed[:, 0], -np.einsum("ij,ij->i", gap / gl, gn[ed[:, 0]]))
np.add.at(bend, ed[:, 1], np.einsum("ij,ij->i", gap / gl, gn[ed[:, 1]]))
np.add.at(cnt, ed.ravel(), 1)
edge = np.clip(sheet.vertex(bend / np.maximum(cnt, 1)) * 2.2, 0, 1)
grime = noise(p, 0.040) * 0.6 + noise(p, 0.013) * 0.4

col = np.zeros_like(p)
rgh = np.full(len(p), 0.8, F)
met = np.zeros(len(p), F)
S = lambda *ks: np.isin(sheet.tag, ks)


def grey(name, metres, turn=None):
    g = bake.lay_scan(name, "Diffuse", p, n, metres, turn=turn).mean(1)
    return g / max(float(g.mean()), 1e-4)


weave, hide, scratch = grey("denim_fabric", 0.16), grey("brown_leather", 0.22), grey("metal_plate_02", 0.5)
SHIRT, FADE, OIL = srgb("c9b58d"), srgb("e6d9b8"), srgb("3a2c20")
k = S(CANVAS)
c = np.outer(np.clip(weave, 0.5, 1.6), SHIRT)
top = ramp(n[:, 2], 0.1, 0.9) * ramp(p[:, 2], -0.25, -0.05)
c = lay(c, FADE, np.clip(top * 0.40 + edge * 0.55 * (0.4 + grime) + ramp(grime, 0.55, 0.8) * 0.18, 0, 0.75))
cuffs = ramp(p[:, 1], 0.27, 0.36) * (np.abs(p[:, 0]) > 0.25)
c = lay(c, OIL, np.clip(cuffs * 0.55 + ramp(p[:, 2], -0.30, -0.40) * 0.5, 0, 1) * (0.35 + grime * 0.8))
seam_x = np.minimum.reduce([np.abs(np.abs(p[:, 0]) - 0.020), np.abs(np.abs(p[:, 0]) - 0.027)])
stitch = ramp(seam_x, 0.0016, 0.0008) * (p[:, 1] > 0.05) * (np.abs(p[:, 0]) < 0.05) * (np.mod(p[:, 2], 0.009) < 0.006)
yoke = ramp(np.abs(p[:, 2] + 0.115 - 0.010 * np.cos(p[:, 0] * 18)), 0.0016, 0.0008) * (p[:, 1] < -0.04) * (np.mod(p[:, 0], 0.009) < 0.006) * (np.abs(p[:, 0]) < 0.19)
c = lay(c, srgb("7a6340"), np.clip(stitch + yoke, 0, 1) * 0.85)
col[k], rgh[k] = c[k], (0.86 - 0.10 * edge)[k]

k = S(TROUSER)
c = np.outer(np.clip(weave, 0.5, 1.6), srgb("3f5a5c"))
c = lay(c, srgb("7f9a94"), np.clip(edge * 0.5 + near(np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1), (0.128, 0.35, -0.30), 0.10, 0.8) * 0.5, 0, 0.7))
col[k], rgh[k] = lay(c, OIL, ramp(grime, 0.45, 0.75) * 0.5)[k], 0.9


def leather(colour, worn, wear, gloss):
    c = np.outer(np.clip(hide, 0.45, 1.7), srgb(colour))
    c = lay(c, srgb(worn), np.clip(edge * wear + ramp(grime, 0.6, 0.85) * 0.22, 0, 0.85))
    return lay(c, OIL, ramp(ao, 0.55, 0.25) * 0.6), gloss + 0.18 * grime - 0.12 * edge


for part_id, colour, worn, wear, gloss in ((HEADBAND, "b98a54", "dcb887", 0.8, 0.55), (STRAP, "4a2c19", "9c6f45", 0.9, 0.50), (GLOVE, "7d4a29", "bd8a58", 0.8, 0.56), (BOOT, "33241c", "7d5b3f", 0.9, 0.46)):
    k = S(part_id)
    c, r = leather(colour, worn, wear, gloss)
    col[k], rgh[k] = c[k], r[k]
k = S(SOLE, LINER)
col[k], rgh[k] = np.outer(0.6 + 0.6 * grime, srgb("1d1a18"))[k], 0.85
k = S(BRASS)
c = lay(np.outer(0.75 + 0.5 * grime, srgb("a9803a")), srgb("e0bf78"), edge * 0.8)
c = lay(c, srgb("4a3a22"), ramp(ao, 0.75, 0.35) * 0.8 + ramp(grime, 0.55, 0.8) * 0.45)
col[k], rgh[k], met[k] = c[k], np.clip(0.34 + 0.35 * ramp(grime, 0.45, 0.8) - 0.12 * edge, 0.16, 1)[k], 0.92
k = S(STEEL)
c = lay(np.outer(0.7 + 0.5 * grime, srgb("82807b")), srgb("6a4127"), ramp(grime, 0.55, 0.78) * 0.55 + ramp(ao, 0.6, 0.3) * 0.4)
col[k], rgh[k], met[k] = lay(c, srgb("c9c6be"), edge * 0.8)[k], np.clip(0.38 + 0.3 * grime - 0.15 * edge, 0.2, 1)[k], 0.9
k = S(NOSE, SKIN)
c = lay(np.tile(srgb("d98f82"), (len(p), 1)).astype(F), srgb("b0605a"), noise(p, 0.012) * 0.55 + ramp(ao, 0.75, 0.35) * 0.4)
nostril = length(np.stack([np.abs(p[:, 0]) - 0.0160, p[:, 1] - 0.401, p[:, 2] - 0.164], 1) / v3((1, 1.3, 1.1)))
c = lay(c, srgb("4a2426"), ramp(nostril, 0.0055, 0.0035) * S(NOSE))
c = lay(c, OIL, S(SKIN) * ramp(grime, 0.45, 0.80) * 0.45)
col[k], rgh[k] = c[k], (0.42 + 0.22 * noise(p, 0.006))[k]
k = S(PIT)
col[k], rgh[k] = srgb("241c18"), 0.30
k = S(PATCH)
col[k], rgh[k] = srgb("e8dcc0"), 0.25
k = S(TOOTH)
col[k], rgh[k], ao[k] = srgb("fffaf0"), 0.60, 1.0
k = S(TONGUE)
col[k], rgh[k] = srgb("a4524c"), 0.35
col *= (0.45 + 0.55 * ao)[:, None]


TRUE = n.copy()
for part_id, cast in ((CANVAS, JACKET_CAST), (TROUSER, TROUSER_CAST)):
    k = S(part_id)
    TRUE[k] = cast.find(p[k])[1]
    flip = np.einsum("ij,ij->i", TRUE[k], n[k]) < -0.2  # the turned-in side of a hem
    TRUE[k] = np.where(flip[:, None], n[k], TRUE[k])


def height(q, m):
    tag = sheet.tag
    h = np.zeros(len(q), F)
    cloth, skin = np.isin(tag, (CANVAS, TROUSER)), np.isin(tag, (STRAP, GLOVE, BOOT, HEADBAND))
    if cloth.any():
        h[cloth] += bake.lay_scan("denim_fabric", "Diffuse", q[cloth], m[cloth], 0.16).mean(1) * 0.0010
    if skin.any():
        h[skin] += bake.lay_scan("brown_leather", "Displacement", q[skin], m[skin], 0.11)[:, 0] * 0.0011 + noise(q[skin], 0.016) * 0.0011
    hard = np.isin(tag, (BRASS, STEEL))
    h[hard] += noise(q[hard], 0.010) * 0.0005
    k = np.isin(tag, (NOSE, SKIN))
    h[k] += noise(q[k], 0.0030) * 0.0007
    k = tag == CANVAS
    ax = np.abs(q[k, 0])
    front_ = q[k, 1] > 0.05
    h[k] += ramp(np.abs(ax - 0.0235), 0.0022, 0.0005) * front_ * -0.0008 + (ax < 0.028) * front_ * 0.0012
    h[k] += ramp(np.abs(q[k, 2] + 0.110 - 0.010 * np.cos(q[k, 0] * 18)), 0.0028, 0.0006) * (q[k, 1] < -0.04) * (ax < 0.19) * -0.0012
    return h


orm = np.stack([ao, rgh, met], 1)
bake.save(sheet.image(col), stem + "_gear_c.png", True)
bake.save(sheet.image(orm, 1.0), stem + "_gear_m.png")
bake.save(sheet.image(sheet.bend(height, true_n=TRUE), 0.5), stem + "_gear_n.png")
say("gear painted")

# ---------------------------------------------------------------- one pilot, four surfaces

for ob, name in ((FUR, "fur"), (GEAR, "gear"), (EYES, "eye"), (GLASS, "lens")):
    body.slot(ob, name)
    if name in ("eye", "lens"):
        lay_ = ob.data.uv_layers.active
        if lay_ is None:
            ob.data.uv_layers.new(name="UVMap")
        else:
            lay_.name = "UVMap"
PILOT, *OFF = body.split(body.join([GEAR, FUR, EYES, GLASS], "Pilot"), "worn", WORN.values())
co = clay.points(PILOT.data)
lidded = np.zeros(len(co), F)
PILOT.data.attributes["lid"].data.foreach_get("value", lidded)
REST = (lidded == 0).astype(F)  # 1 is a part of the eye, a tooth or a whisker, 0.5 the hair of a brow: both have their own places
# Lips and jaw move as one. Lids and eyeballs stay round.
co = co + smile_at(co) * REST[:, None]
# Both eyes are awake. One brow stays low over its eye, the other goes up: cocky, not angry.
narrow = np.empty(len(co) * 3, F)
PILOT.data.attributes["m_wince_squint"].data.foreach_get("vector", narrow)
narrow = narrow.reshape(-1, 3) * ((lidded == 1) * np.where(co[:, 0] > 0, 0.0, -0.22))[:, None]
co = co + narrow
# A cub's muzzle: everything ahead of the eyes stands closer. Hands and spanner are further out to the side.
face = (np.abs(co[:, 0]) < 0.26) & (co[:, 2] > 0.02)
co[:, 1] -= np.maximum(co[:, 1] - 0.150, 0) * (1 - MUZZLE) * ramp(co[:, 2], 0.275, 0.235) * face
# Legs drawn up, so the boots stand on the deck and not in the hull.
leg = ramp(co[:, 1], 0.18, 0.28) * (np.abs(co[:, 0]) < 0.24) * (co[:, 2] < -0.25)
shin, boot = np.clip(-0.36 - co[:, 2], 0, 0.14), np.maximum(-0.50 - co[:, 2], 0)
co[:, 2] += leg * (shin * 0.90 + boot * 0.30)
co[:, 1] -= leg * np.maximum(co[:, 1] - 0.20, 0) * 0.45
put(PILOT.data, co)
PILOT.shape_key_add(name="Basis")
for k in FACES:
    d = np.empty(len(co) * 3, F)
    PILOT.data.attributes["m_" + k].data.foreach_get("vector", d)
    if k in ("blink", "wince_squint"):
        d -= narrow.ravel()  # both close the lid all the way from where it rests
    key = PILOT.shape_key_add(name=k)
    key.value = 0.0  # Blender starts a new one at 1 and the exporter writes that down
    key.data.foreach_set("co", (co + d.reshape(-1, 3)).ravel())
for ob in (PILOT, *OFF):
    for a in list(ob.data.attributes):
        if a.name.startswith("m_") or a.name in ("part", "worn", "big", "inside", "run", "lid", "way"):
            ob.data.attributes.remove(a)
    RIG.finish(ob)
RIG.enlarge("head", HEAD_SIZE)
body.export(OUT)
say("done")
