"""Sable, fox and pylon engineer.

blender -b -P sable.py -- sew jacket|trousers <out glb>           hangs the clothes, a minute or two each
blender -b -P sable.py -- <old pilot glb> <out glb> [texture size]
Writes <out>.glb and beside it <out>_{fur_c,fur_f,gear_c,gear_n,gear_m}.png.
"""
import math
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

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
    print("SABLE %5.1fs" % (time.time() - T0), *a, flush=True)


# ---------------------------------------------------------------- the solid shapes

EYE, EYE_R = (0.084, 0.099, 0.214), 0.056
EYE_TURN = rot(z=-14, y=0) @ rot(x=2)


def head_clay():
    c = Clay()
    c.add(egg((0, -0.01, 0.222), (0.146, 0.168, 0.136)))
    c.add(egg((0.095, 0.030, 0.150), (0.080, 0.112, 0.080)), 0.06)
    c.add(egg((0.126, -0.010, 0.124), (0.054, 0.076, 0.084), rot(y=-16)), 0.05)
    c.add(limb((0, 0.10, 0.158), (0, 0.325, 0.122), 0.074, 0.033), 0.07, "muzzle")
    c.add(limb((0, 0.09, 0.235), (0, 0.310, 0.148), 0.036, 0.019), 0.045, "muzzle")
    c.add(egg((0.025, 0.290, 0.112), (0.027, 0.050, 0.026)), 0.02, "muzzle")
    c.add(limb((0.034, 0.142, 0.280), (0.132, 0.080, 0.306), 0.018, 0.014), 0.03)
    c.add(limb((0, -0.045, 0.10), (0, -0.03, -0.05), 0.105, 0.115), 0.06, "neck")
    c.cut(egg(EYE, (0.058, 0.058, 0.053)), 0.014)
    return c


def jaw_clay():
    return Clay().add(limb((0, 0.05, 0.090), (0, 0.272, 0.090), 0.052, 0.020, flat=0.72)).add(
        egg((0, 0.262, 0.086), (0.022, 0.026, 0.017)), 0.02)


def jacket_clay():
    c = Clay()
    c.add(limb((0, -0.012, -0.34), (0, -0.012, -0.12), 0.165, 0.158, flat=0.80, up=(0, 1, 0)))
    c.add(egg((0, 0.035, -0.26), (0.135, 0.125, 0.12)), 0.05)
    c.add(limb((0, -0.012, -0.085), (0.185, 0.0, -0.092), 0.105, 0.078), 0.06)
    c.add(limb((0.20, 0.008, -0.095), (0.352, 0.222, -0.128), 0.076, 0.060), 0.045, "arm")
    c.add(limb((0.352, 0.222, -0.128), (0.330, 0.360, 0.008), 0.060, 0.047), 0.03, "arm")
    c.add(egg((0, 0.005, -0.365), (0.186, 0.166, 0.110)), 0.05)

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


def glove_clay():
    c = Clay()
    c.add(egg((0.326, 0.408, 0.060), (0.036, 0.034, 0.044)))
    c.add(limb((0.331, 0.352, 0.000), (0.327, 0.392, 0.044), 0.058, 0.040), 0.02)
    for i, z in enumerate((0.030, 0.057, 0.084)):
        k = (i - 1) * 0.004
        c.add(path([(0.350, 0.418 + k, z), (0.346, 0.452 + k, z - 0.003), (0.314, 0.466 + k, z - 0.007), (0.292, 0.444, z - 0.009)],
                   [0.0165, 0.0165, 0.0155, 0.0135]), 0.007, "curl")
    c.add(path([(0.306, 0.396, 0.078), (0.289, 0.418, 0.100), (0.300, 0.448, 0.112)], [0.018, 0.017, 0.0145]), 0.012, "curl")
    return c


def ear(side):
    """A cupped leaf: a black back, a pale inside, a rolled rim."""
    s = side
    base, tip = v3((0.088, -0.018, 0.292)), v3((0.203, -0.050, 0.518))
    up = tip - base
    up = up / np.linalg.norm(up)
    look = v3((0.40, 0.90, 0.10))
    look = look - up * float(look @ up)
    look = look / np.linalg.norm(look)
    out = np.cross(look, up)
    rows, cols = 13, 13
    back, front = [], []
    for i in range(rows):
        v = i / (rows - 1)
        half = 0.064 * (1 - v) ** 0.72 * (1 + 0.42 * math.sin(math.pi * min(1, v * 1.4))) + 0.0015
        bow = 0.018 * math.sin(math.pi * v)
        mid = base + (tip - base) * v - look * bow
        for j in range(cols):
            a = (j / (cols - 1) * 2 - 1) * math.radians(80)
            ring = out * math.sin(a) * half - look * (math.cos(a) - 0.45) * half * 0.85
            q = mid + ring
            rim = 1 - abs(j / (cols - 1) * 2 - 1) ** 4
            back.append(q)
            front.append(q + (look * 0.8 - out * math.sin(a) * 0.5) * 0.013 * rim * (1 - v ** 6))
    if s > 0:  # an old bite out of the right ear
        for arr in (back, front):
            for i in range(rows):
                q = arr[i * cols + cols - 1]
                if 0.55 < i / (rows - 1) < 0.72:
                    for j in (cols - 1, cols - 2):
                        arr[i * cols + j] = arr[i * cols + j] - out * (0.016 if j == cols - 1 else 0.008)
    pts = np.array(back + front, F)
    pts[:, 0] *= s
    n = rows * cols
    f = body.net((rows, cols)) + [tuple(n + k for k in q[::-1]) for q in body.net((rows, cols))]
    for i in range(rows - 1):
        for j in (0, cols - 1):
            a, b = i * cols + j, (i + 1) * cols + j
            f.append((a, b, b + n, a + n))
    f += [((rows - 1) * cols + j, (rows - 1) * cols + j + 1, n + (rows - 1) * cols + j + 1, n + (rows - 1) * cols + j) for j in range(cols - 1)]
    ob = body.obj("ear", pts, f)
    body.outward(ob)
    inside = ob.data.attributes.new("inside", "FLOAT", "POINT")
    inside.data.foreach_set("value", np.concatenate([np.zeros(n, F), [
        float((1 - ramp(np.array([abs(j / (cols - 1) * 2 - 1)]), 0.45, 0.75)[0]) * (1 - ramp(np.array([i / (rows - 1)]), 0.58, 0.70)[0])) for i in range(rows) for j in range(cols)]]))
    return ob


TAIL = [(-0.02, -0.14, -0.290), (-0.18, -0.25, -0.265), (-0.34, -0.315, -0.175), (-0.490, -0.300, -0.050), (-0.550, -0.260, 0.095),
        (-0.570, -0.225, 0.225), (-0.580, -0.190, 0.335), (-0.600, -0.160, 0.430)]
TAIL_R = [0.050, 0.078, 0.108, 0.124, 0.122, 0.107, 0.082, 0.010]


def tail_mesh():
    line = body.curve(TAIL, 5)
    t = np.linspace(0, len(TAIL_R) - 1, len(line))
    r = np.interp(t, range(len(TAIL_R)), TAIL_R)
    ob = body.tube("tail", line, r, 14)
    g = ob.data.attributes.new("run", "FLOAT", "POINT")
    g.data.foreach_set("value", np.repeat(t / t.max(), 14).astype(F))
    ways = np.gradient(line, axis=0)
    ways /= length(ways)[:, None]
    return ob, line, ways


def collar_mesh():
    pts, rad = [], []
    for k in range(23):
        a = math.radians(-62 + k * (304 / 22))
        x, y = math.sin(a - math.pi) * 0.150, math.cos(a - math.pi) * 0.128
        back = 0.5 - 0.5 * y / 0.128
        pts.append((x, y - 0.012, -0.030 + back * 0.045))
        rad.append(0.036 + 0.012 * back if 0 < k < 22 else 0.020)
    return body.tube("collar", pts, rad, 10, flat=1.15), np.array(pts, F)


# ---------------------------------------------------------------- building

# The edge of the upper lid open, shut and squinting: degrees above the eye's middle, from the nose outward.
LID_EDGES = [lambda u, up=up, bow=bow, slant=slant: up + bow * (1 - abs(u) ** 2.2) + slant * u for up, bow, slant in ((2, 26, 8), (-4, -12, 5), (-2, 12, 5))]


def lids(side):
    """Upper and lower lid with their open and shut places: (mesh, shut offsets, squint offsets)."""
    s = side
    turn = EYE_TURN @ rot(y=-13)
    at = v3(EYE)
    arch = lambda u: 1 - abs(u) ** 2.2
    open_low = lambda u: -3 - 13 * arch(u) + 7 * u
    open_up, shut, half_up = LID_EDGES
    half_low = lambda u: -4 - 8 * arch(u) + 5 * u
    grow = lambda t: EYE_R + 0.0022 + 0.0035 * math.sin(min(t * 3, 1) * math.pi * 0.5) + 0.004 * t
    obs, shuts, squints = [], [], []
    for edge, closed, half, far in ((open_up, shut, half_up, 84), (open_low, lambda u: shut(u) - 1.0, half_low, -72)):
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
    s, at, turn = side, v3(EYE), EYE_TURN @ rot(y=-13)
    arch = lambda u: 1 - abs(u) ** 2.2
    made = []
    for edge in LID_EDGES:
        line = body.ball_patch("lash", at, EYE_R + 0.0042, turn, 80, edge, edge, cols=19, rows=2)[0][:19]
        ob = body.tube("lash", line, [0.0012 + 0.0030 * arch(u) ** 0.6 for u in np.linspace(-1, 1, 19)], 7)
        made.append(clay.points(ob.data) * v3((s, 1, 1)))
        if len(made) == 1:
            kept = ob
        else:
            bpy.data.objects.remove(ob)
    put(kept.data, made[0])
    return body.outward(kept), made[1] - made[0], made[2] - made[0]


def eyeball(side):
    at = v3((EYE[0] * side, EYE[1], EYE[2]))
    turn = EYE_TURN if side > 0 else np.diag(v3((-1, 1, 1))) @ EYE_TURN @ np.diag(v3((-1, 1, 1)))
    rows, uv = [], []
    rings, sides = 11, 26
    for i in range(rings):
        a = math.radians(100) * i / (rings - 1)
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


HEAD, JAW, JACKET, TROUSERS, BOOTS, GLOVES = head_clay(), jaw_clay(), jacket_clay(), trousers_clay(), boots_clay(), glove_clay()

BELT_Z = -0.302
STRAPS = [[(s * 0.075, 0.16, -0.30), (s * 0.095, 0.15, -0.20), (s * 0.115, 0.10, -0.08), (s * 0.125, -0.01, 0.015),
           (s * 0.100, -0.12, -0.05), (s * 0.055, -0.15, -0.17), (s * 0.030, -0.15, -0.30)] for s in (1, -1)]
CUFF_A, CUFF_B = v3((0.352, 0.222, -0.128)), v3((0.330, 0.360, 0.008))


def fold(p):
    return np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)


def along(p, a, b):
    return ((fold(p) - a) @ (b - a)) / float((b - a) @ (b - a))


def jacket_keep(p):
    hem = -0.425 + 0.070 * ramp(p[:, 1], 0.02, 0.12)
    neck = length((p - v3((0, 0.0, 0.055))) / v3((0.108, 0.104, 0.10))) < 1
    return (p[:, 2] > hem) & ~neck & ~((np.abs(p[:, 0]) > 0.25) & (along(p, CUFF_A, CUFF_B) > 0.80))


def jacket_pin(p):
    neck = length((p - v3((0, 0.0, 0.055))) / v3((0.108, 0.104, 0.10)))
    cuff = (np.abs(p[:, 0]) > 0.25) * ramp(along(p, CUFF_A, CUFF_B), 0.66, 0.74)
    held = np.maximum.reduce([ramp(np.abs(p[:, 2] - BELT_Z), 0.024, 0.012), ramp(neck, 1.16, 1.06), cuff])
    for line in STRAPS:
        q = body.curve(line, 5)
        q = q - JACKET.grad(q)[0] * JACKET.dist(q)[:, None]
        held = np.maximum(held, ramp(np.sqrt(((p[:, None] - q[None]) ** 2).sum(-1).min(1)), 0.022, 0.012) * 0.9)
    return held


SHIN_A, SHIN_B = v3((0.128, 0.335, -0.365)), v3((0.130, 0.430, -0.480))
if SEW == "jacket":
    cloth.sew(STEM + "_jacket.npz", JACKET, ((-0.47, -0.24, -0.53), (0.47, 0.44, 0.07)), 0.0055,
              lambda p: np.minimum(JACKET.dist(p) + 0.015, TROUSERS.dist(p) + 0.004), ((-0.45, -0.24, -0.55), (0.45, 0.46, 0.07)),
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
RIG.add("neckwear", "spine_02", (0.0, 0.12, -0.05))
WORN = {"goggles": "WornGoggles", "neckwear": "WornTags"}  # parts of their own, each on its own bone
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


MUZZLE = 0.62
HEAD_SIZE = 1.60  # the face has to read from behind the ball at 12 m

# material numbers of the clothes and hard parts
CANVAS, WOOLSHOW, STRAP, GLOVE, TROUSER, BOOT, SOLE, BRASS, STEEL, SKIN, NOSE, LINER, PATCH, TONGUE = range(1, 15)

LID, LOCK = 6, 7  # among the furred parts: 1 head, 2 jaw, 3 ears, 4 tail, 5 wool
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


# Face moves on the skull: cheeks lift, brows drop, lips curl. All offsets in metres.
def brow(p, lift, inner):
    s = np.sign(p[:, 0]) * 1.0
    q = np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)
    out = np.zeros_like(p)
    out[:, 2] = near(q, (0.095, 0.115, 0.290), 0.075, 0.8) * lift + near(q, (0.040, 0.145, 0.262), 0.055, 0.8) * inner
    return out


def lips(p, back, up):
    q = np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)
    k = near(q, (0.052, 0.200, 0.100), 0.075, 0.85)
    out = np.zeros_like(p)
    out[:, 0] = np.sign(p[:, 0]) * k * 0.35 * back
    out[:, 1] = -k * back
    out[:, 2] = k * up
    return out


def cheeks(p, up):
    q = np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)
    out = np.zeros_like(p)
    out[:, 2] = near(q, (0.100, 0.115, 0.160), 0.075, 0.85) * up
    return out


def one_brow(p):
    out = np.zeros_like(p)
    out[:, 2] = near(p, (0.095, 0.115, 0.290), 0.080, 0.8) * 0.016 - near(p, (-0.085, 0.120, 0.285), 0.075, 0.8) * 0.006
    return out + lips(p, 0.006, 0.010) * (p[:, 0] > 0)[:, None]


FACE = {
    "blink": lambda p: brow(p, -0.004, -0.003),
    "wince_squint": lambda p: brow(p, -0.012, -0.012) + cheeks(p, 0.012),
    "cheer_grin": lambda p: lips(p, 0.014, 0.026) + cheeks(p, 0.010) + brow(p, 0.008, 0.004),
    "brace_grimace": lambda p: lips(p, 0.010, 0.012) + brow(p, -0.010, -0.014),
    "shout_open": lambda p: brow(p, 0.012, 0.006) + lips(p, 0.004, 0.008),
    "species_quirk": one_brow,
}


def jaw_move(deg):
    return lambda p: body.turn_about(p, J_PIVOT, (1, 0, 0), -deg, ramp(p[:, 1], 0.03, 0.11))


JAWS = {"shout_open": jaw_move(24), "cheer_grin": jaw_move(6), "brace_grimace": jaw_move(3)}

say("solids")
head = HEAD.mesh("head", (-0.24, -0.23, -0.10), (0.24, 0.40, 0.42), 0.0045, 2300)
keep(fur, head, head_weights(clay.points(head.data)), 1, FACE)
jaw = JAW.mesh("jaw", (-0.09, -0.03, 0.03), (0.09, 0.33, 0.16), 0.004, 260)
keep(fur, jaw, {"head": 0.0, "jaw": 1.0}, 2, JAWS)
for s in (1, -1):
    e = ear(s)
    k = ramp(clay.points(e.data)[:, 2], 0.315, 0.355)
    keep(fur, e, {"head": 1 - k, LEFT_RIGHT("ear", s): k}, 3)
tail, TAIL_LINE, TAIL_WAY = tail_mesh()
run = np.empty(len(tail.data.vertices), F)
tail.data.attributes["run"].data.foreach_get("value", run)
keep(fur, tail, {"pelvis": ramp(run, 0.14, 0.0), "tail.01": ramp(run, 0.0, 0.14) * ramp(run, 0.60, 0.36), "tail.02": ramp(run, 0.36, 0.60)}, 4)


def lock(root, way, long_, wide, bend, weights):
    """A pointed lock of hair: a flat tapering body that carries short fur of its own."""
    way = v3(way) / np.linalg.norm(way)
    line = np.array([v3(root) + way * long_ * t + v3(bend) * long_ * t * t for t in (-0.12, 0.18, 0.48, 0.76, 1.0)], F)
    ob = body.tube("lock", line, [wide * k for k in (0.70, 1.0, 0.78, 0.42, 0.03)], 6, flat=0.34)
    run_ = np.gradient(line, axis=0)
    a = ob.data.attributes.new("way", "FLOAT_VECTOR", "POINT")
    a.data.foreach_set("vector", np.repeat(run_ / length(run_)[:, None], 6, 0).astype(F).ravel())
    keep(fur, ob, weights, LOCK, FACE)


dice = np.random.default_rng(11)
for s in (1, -1):
    # the ruff: a few broad points a side, so the cheek has one clear jagged edge
    for reach, y, top, count in ((0.080, 0.020, 0.196, 4),):
        for i in range(count):
            t = (i + 0.35) / count
            want = v3((s * 0.24, y - 0.020 * t, top - 0.165 * t))[None]
            for _ in range(10):
                n, slope = HEAD.grad(want)
                want = want - n * np.clip(HEAD.dist(want) / np.maximum(slope, 0.3), -0.05, 0.05)[:, None]
            j = dice.uniform(-1, 1, 3)
            lock(want[0] - n[0] * 0.022, v3((s * (0.80 + 0.22 * j[0]), -0.62 + 0.18 * j[2], 0.10 - 0.95 * t + 0.16 * j[1])),
                 reach * (1 + 0.22 * j[2]) * (1.0 - 0.45 * abs(t - 0.45)), 0.050 + 0.004 * j[0], (s * -0.16, -0.18, -0.30), {"head": 1.0})
# the nape: tufts that fall over the collar, so the back of the head ends in hair
for x in (-0.115, -0.045, 0.030, 0.105):
    want = v3((x, -0.24, 0.105))[None]
    for _ in range(10):
        n, slope = HEAD.grad(want)
        want = want - n * np.clip(HEAD.dist(want) / np.maximum(slope, 0.3), -0.05, 0.05)[:, None]
    j = dice.uniform(-1, 1, 2)
    lock(want[0] - n[0] * 0.018, v3((x * 1.6, -0.42, -1.0)), 0.075 * (1 + 0.2 * j[0]), 0.044, (0.1 * j[1], 0.10, 0.0), {"head": 1.0})
# a cowlick that will not lie down
for x, y, tall, tip_ in ((-0.030, -0.045, 0.085, (-0.35, -0.55)), (0.004, -0.030, 0.115, (0.10, -0.60)), (0.034, -0.050, 0.080, (0.55, -0.50))):
    lock((x, y, 0.340), (tip_[0] * 0.5, tip_[1] * 0.4, 1.0), tall, 0.034, (tip_[0] * 0.4, tip_[1] * 0.5, -0.10), {"head": 1.0})
collar, COLLAR_LINE = collar_mesh()
keep(fur, collar, {"spine_02": 1.0}, 5)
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
    line = []
    m = body.frame(CUFF_B - CUFF_A)
    at = CUFF_A + (CUFF_B - CUFF_A) * 0.80
    ring = [(at + m @ v3((0.047 * math.cos(a), 0.047 * math.sin(a), 0))) * v3((s, 1, 1)) for a in [math.tau * k / 14 for k in range(15)]]
    keep(fur, body.tube("cuff", ring, [0.017] * 15, 8, flat=1.2), {LEFT_RIGHT("lower_arm", s): 0.5, LEFT_RIGHT("hand", s): 0.5}, 5)
gloves = GLOVES.mesh("gloves", (-0.41, 0.28, -0.07), (0.41, 0.50, 0.15), 0.0032, 1900)
p = clay.points(gloves.data)
curl = GLOVES.share(p, "curl", 0.010)
keep(gear, gloves, {"hand.R": (1 - curl) * (p[:, 0] > 0), "curl.R": curl * (p[:, 0] > 0), "hand.L": (1 - curl) * (p[:, 0] < 0),
                    "curl.L": curl * (p[:, 0] < 0)}, GLOVE)
say("clothes")

# harness: two shoulder straps, a chest strap, a wide tool belt, brass where they meet
SPINE = {"spine_02": 1.0}


def torso_weights(ob):
    q = clay.points(ob.data)
    return RIG.by_bones(q, [("pelvis", (0, 0, -0.40), (0, 0, -0.29)), ("spine_01", (0, 0, -0.25), (0, 0, -0.15)), ("spine_02", (0, 0, -0.11), (0, 0, 0.0))], 0.030)


for line in STRAPS:
    st = body.strap("strap", JACKET, line, 0.046, 0.0120)
    keep(gear, st, torso_weights(st), STRAP)
chest = body.strap("chest", JACKET, [(-0.108, 0.13, -0.145), (-0.05, 0.16, -0.155), (0.05, 0.16, -0.155), (0.108, 0.13, -0.145)], 0.026, 0.006)
keep(gear, chest, torso_weights(chest), STRAP)
belt = body.strap("belt", JACKET, [(0.18 * math.sin(a), 0.16 * math.cos(a), BELT_Z) for a in [math.tau * k / 12 for k in range(12)]], 0.056, 0.014, 4, loop=True)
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


for at, w, h, bone in [((0.0, 0.17, -0.155), 0.044, 0.036, SPINE), ((0.0, 0.18, BELT_Z), 0.066, 0.066, {"pelvis": 0.6, "spine_01": 0.4}),
                       ((0.092, 0.15, -0.215), 0.044, 0.036, {"spine_01": 1.0}), ((-0.092, 0.15, -0.215), 0.044, 0.036, {"spine_01": 1.0})]:
    q, n = on_jacket(at, 0.011)
    buckle(q, n, w, h, bone)
q, n = on_jacket((0.0, -0.16, -0.135), 0.008)
m = body.frame(n)
ring = body.outward(body.obj("dring", [q + m @ v3(((0.030 + 0.0055 * math.cos(b)) * math.cos(a), (0.030 + 0.0055 * math.cos(b)) * math.sin(a), 0.0055 * math.sin(b)))
                                       for a in [math.tau * k / 18 for k in range(18)] for b in [math.tau * k / 8 for k in range(8)]],
                              body.net((18, 8), close_u=True, close_v=True)))
keep(gear, ring, SPINE, STEEL)
for s in (1, -1):
    q, n = on_jacket((s * 0.155, 0.045, -0.350), 0.026)
    pouch = Clay(False).add(block(q, (0.028, 0.040, 0.036), 0.012, body.frame(n)[:, [2, 0, 1]])).add(
        block(q + n * 0.010 + v3((0, 0, 0.020)), (0.026, 0.043, 0.018), 0.008, body.frame(n)[:, [2, 0, 1]]), 0.003)
    keep(gear, pouch.mesh("pouch", q - 0.07, q + 0.07, 0.004, 220), {"pelvis": 0.7, "spine_01": 0.3}, STRAP)

TAGS = {"neckwear": 1.0}
# Two shift tags on one cord. Hers is square-cut and bright; the older one behind it is worn smooth.
cord = [on_jacket((s * x, y, z), 0.004)[0] for s, x, y, z in ((1, 0.085, 0.12, -0.045), (1, 0.050, 0.15, -0.090), (1, 0.018, 0.16, -0.118))]
cord += [q * v3((-1, 1, 1)) for q in cord[::-1]]
keep(gear, body.tube("cord", body.curve(cord, 3), [0.0028] * (3 * (len(cord) - 1) + 1), 6), TAGS, LINER)
for x, z, r_, thick, part, lean in ((-0.013, -0.142, 0.0200, 0.0030, STEEL, -9), (0.011, -0.138, 0.0215, 0.0036, BRASS, 7)):
    q, n = on_jacket((x, 0.17, z), 0.007 if part == STEEL else 0.0115)
    keep(gear, body.lathe("tag", q, n, [(0.0, 0.0), (r_ * 0.93, 0.0), (r_, thick * 0.3), (r_, thick * 0.7), (r_ * 0.93, thick), (r_ * 0.80, thick), (r_ * 0.76, thick * 0.72), (0.0, thick * 0.72)],
                          26 if part == STEEL else 8), TAGS, part)

# goggles, pushed up on the brow
GOG = {"goggles": 1.0}
G = 0.84
gway = v3((0.10, 0.80, 0.62))
for s in (1, -1):
    w = v3((gway[0] * s, gway[1], gway[2]))
    w /= np.linalg.norm(w)
    c = v3((s * 0.068, 0.098, 0.350))
    keep(gear, body.lathe("cup", c - w * 0.030, w, [(r_ * G, h * G) for r_, h in ((0.036, 0.0), (0.055, 0.004), (0.058, 0.020), (0.055, 0.026))], 26), GOG, STRAP)
    keep(gear, body.lathe("rim", c - w * 0.006, w, [(r_ * G, h * G) for r_, h in ((0.050, 0.0), (0.0575, 0.001), (0.0600, 0.006), (0.0600, 0.018), (0.0570, 0.024), (0.0500, 0.024), (0.0465, 0.020), (0.0465, 0.004))], 28), GOG, BRASS)
    for k in range(6):
        a = math.tau * (k + 0.5) / 6
        m = body.frame(w)
        keep(gear, body.lathe("screw", c + w * 0.017 * G + m @ v3((0.0545 * G * math.cos(a), 0.0545 * G * math.sin(a), 0)), w, [(0.0, 0.0), (0.004, 0.0), (0.0038, 0.0035), (0.0, 0.0045)], 6), GOG, STEEL)
    lens = body.lathe("lens", c, w, [(r_ * G, h * G) for r_, h in ((0.0465, 0.010), (0.040, 0.0145), (0.026, 0.0185), (0.012, 0.0200), (0.0005, 0.0203))], 24)
    keep(glass, lens, GOG)
    pit = body.lathe("pit", c, w, [(r_ * G, h * G) for r_, h in ((0.0465, 0.006), (0.030, -0.004), (0.0005, -0.008))], 18)
    keep(gear, pit, GOG, SKIN)
keep(gear, body.tube("bridge", [(-0.026, 0.132, 0.357), (0, 0.141, 0.361), (0.026, 0.132, 0.357)], [0.0065] * 3, 8), GOG, BRASS)
band = body.strap("band", HEAD, [(0.118, 0.085, 0.330), (0.158, 0.02, 0.290), (0.150, -0.08, 0.262), (0.085, -0.165, 0.245), (0.0, -0.185, 0.240),
                                 (-0.085, -0.165, 0.245), (-0.150, -0.08, 0.262), (-0.158, 0.02, 0.290), (-0.118, 0.085, 0.330)], 0.034, 0.016, 5)
keep(gear, band, GOG, STRAP)
buckle((0.0, -0.193, 0.240), (0, -1, 0.15), 0.060, 0.056, GOG, 0.0058)

# nose, lids, mouth, whiskers
nose = Clay().add(egg((0, 0.348, 0.136), (0.026, 0.022, 0.019))).add(egg((0, 0.352, 0.124), (0.013, 0.015, 0.016)), 0.012).cut(
    egg((0.0135, 0.367, 0.133), (0.0065, 0.011, 0.0060), rot(z=-25)), 0.004)
keep(gear, nose.mesh("nose", (-0.05, 0.30, 0.09), (0.05, 0.39, 0.17), 0.0022, 420), {"snout": 1.0}, NOSE, {k: FACE[k] for k in ("brace_grimace",)})
for s in (1, -1):
    obs, shuts, squints = lids(s)
    line, line_shut, line_squint = lash(s)
    for kind, part, ob, shut, sq in (*((fur, LID, *row) for row in zip(obs, shuts, squints)), (gear, LINER, line, line_shut, line_squint)):
        keep(kind, ob, {"head": 1.0}, part, {"blink": lambda p, d=shut: d, "wince_squint": lambda p, d=sq: d,
                                             "cheer_grin": lambda p, d=sq: d * 0.45, "brace_grimace": lambda p, d=sq: d * 0.6,
                                             "species_quirk": lambda p, d=sq, k=s: d * (-0.15 if k > 0 else 0.55)}, lid=True)
    keep(eyes, eyeball(s), {"head": 1.0})
    for i in range(5):
        root = v3((s * (0.036 + 0.004 * (i % 2)), 0.300 - 0.012 * i, 0.112 + 0.007 * (i % 3)))
        way = v3((s * 1.0, -0.10 - 0.10 * i, 0.10 - 0.10 * (i % 3)))
        way /= np.linalg.norm(way)
        ln = 0.115 + 0.012 * i
        keep(gear, body.tube("whisker", [root + way * ln * t + v3((0, -0.02, -0.022)) * t * t for t in np.linspace(0, 1, 8)], np.linspace(0.0010, 0.0003, 8), 3, cap=False),
             {"snout": 1.0}, PATCH)
    fang = body.tube("fang", [(s * 0.021, 0.288, 0.118), (s * 0.0215, 0.290, 0.108), (s * 0.021, 0.288, 0.099)], [0.0042, 0.0032, 0.0006], 6)
    keep(gear, fang, {"head": 1.0}, PATCH)
# one tooth stands out over the lip on the side that grins
keep(gear, body.tube("tooth", [(0.043, 0.316, 0.110), (0.045, 0.325, 0.101), (0.0455, 0.326, 0.090)], [0.0085, 0.0066, 0.0010], 8), {"head": 1.0}, PATCH)
tongue = Clay().add(limb((0, 0.08, 0.108), (0, 0.255, 0.100), 0.030, 0.017, flat=0.35))
keep(gear, tongue.mesh("tongue", (-0.05, 0.03, 0.07), (0.05, 0.29, 0.14), 0.004, 120), {"jaw": 1.0}, TONGUE, JAWS)

say("hard parts")

# ---------------------------------------------------------------- joining, light, paint

BODY = [head, jacket, trousers, gloves, collar, tail]
FUR, GEAR = body.join(fur, "FurBase"), body.join(gear, "Gear")
EYES, GLASS = body.join(eyes, "Eyes"), body.join(glass, "Lenses")
for ob in (FUR, EYES, GLASS):
    ob.data.shade_smooth()
body.smooth(GEAR, 48)
size = GEAR.data.attributes.new("big", "FLOAT", "FACE")
part = np.empty(len(GEAR.data.polygons), np.int32)
GEAR.data.attributes["part"].data.foreach_get("value", part)
size.data.foreach_set("value", np.choose(np.isin(part, [NOSE]) * 2 + np.isin(part, [TROUSER, BOOT, SOLE]), [1.0, 0.7, 2.0, 1.0]).astype(F))
body.unwrap(GEAR, 0.003, 66, "big")
size = FUR.data.attributes.new("big", "FLOAT", "FACE")
size.data.foreach_set("value", np.ones(len(FUR.data.polygons), F))
body.unwrap(FUR, 0.004, 75, "big")
say("unwrapped")

fp, fn = clay.points(FUR.data), clay.normals(FUR.data)
gp, gn = clay.points(GEAR.data), clay.normals(GEAR.data)
fur_ao = clay.shade([FUR, GEAR], fp, fn, 28, 0.20)
gear_ao = clay.shade([FUR, GEAR], gp, gn, 28, 0.20)
say("light")

RED, DEEP, SOOT, WHITE, CREAM, GREY = [srgb(h) for h in ("fa841e", "dd6614", "2a1d18", "fffcf4", "dcc09a", "a08b76")]
sheet = bake.Sheet(FUR, SIZE, "part")
p, n = sheet.p, sheet.n
inside = np.zeros(len(FUR.data.vertices), F)
FUR.data.attributes["inside"].data.foreach_get("value", inside)
run = np.zeros(len(FUR.data.vertices), F)
FUR.data.attributes["run"].data.foreach_get("value", run)
inside, run, ao = sheet.vertex(inside), sheet.vertex(run), sheet.vertex(fur_ao)
ao = np.where(sheet.tag == 4, 0.75 + 0.25 * ao, ao)
q = p.copy()
q[:, 0] = np.abs(q[:, 0])
rough_edge = (noise(p, 0.012) - 0.5) * 0.020 + (noise(p, 0.035) - 0.5) * 0.022
col = np.tile(RED, (len(p), 1)).astype(F)
ln = np.full(len(p), 0.020, F)
is_head, is_jaw, is_ear, is_tail, is_wool, is_lid, is_lock = [sheet.tag == k for k in (1, 2, 3, 4, 5, LID, LOCK)]
way_of = np.zeros(len(FUR.data.vertices) * 3, F)
FUR.data.attributes["way"].data.foreach_get("vector", way_of)
way_of = sheet.vertex(way_of.reshape(-1, 3))

# the mask of a red fox: rust brow and nose bridge, white cheeks and lips, a dark tear line
mix = lay(col, DEEP, ramp(p[:, 2] + rough_edge, 0.24, 0.34) * 0.45 + near(q, (0, 0.23, 0.20), 0.085, 0.8) * 0.45)
rough_edge = rough_edge * 0.45  # clean borders: the mask has to read at forty pixels
low = 0.158 + ramp(p[:, 1], 0.12, 0.30) * -0.018 + ramp(q[:, 0], 0.05, 0.13) * 0.026
white = ramp(p[:, 2] + rough_edge, low + 0.012, low - 0.012)
white = np.maximum(white, near(q, (0.125, 0.085, 0.140), 0.072, 0.4))
white *= 1 - ramp(-p[:, 1] + rough_edge, 0.055, 0.085)
mix = lay(mix, WHITE, white)
# a dark brow over each eye, low at the nose and high outside
across = np.clip((q[:, 0] - 0.034) / 0.106, 0, 1)
lifted = p[:, 0] > 0
brow_z = np.where(lifted, 0.299 + 0.018 * np.sin(across * 2.6), 0.290 - 0.006 * across + 0.007 * np.sin(across * 3.1))
off_brow = np.hypot(q[:, 2] - brow_z, np.maximum(np.maximum(0.034 - q[:, 0], q[:, 0] - 0.140), 0))
mix = lay(mix, SOOT, ramp(off_brow, 0.0125 - 0.004 * across, 0.0085 - 0.004 * across) * ramp(p[:, 1], 0.0, 0.03))
# the mouth on the front of the muzzle: a short line under the nose and a curve to each corner. It ends on the muzzle: on the cheek a dark line looks like a crack
ends = np.where(lifted, 0.058, 0.050)
at_mouth = np.interp(q[:, 0], (0.0, 0.016, 0.034, 0.052, 0.068, 0.084, 0.102, 0.118), (0.104, 0.097, 0.101, 0.112, 0.124, 0.137, 0.156, 0.180))
off_mouth = np.minimum(np.hypot(q[:, 2] - at_mouth, np.maximum(q[:, 0] - ends, 0)), np.hypot(q[:, 0], np.maximum(np.maximum(0.104 - q[:, 2], q[:, 2] - 0.120), 0)))
thin = 0.0025 * ramp(q[:, 0], 0.03, 0.06)
mix = lay(mix, SOOT, ramp(off_mouth, 0.0088 - thin, 0.0058 - thin) * ramp(p[:, 1], 0.05, 0.08) * 0.95)
mix = lay(mix, SOOT, ramp(p[:, 2], 0.095, 0.088) * ramp(p[:, 1], 0.17, 0.20) * 0.5)  # the shadow line under the muzzle
rim = near(q, EYE, EYE_R + 0.012, 0.15)
mix = lay(mix, SOOT, rim * 0.9 * ramp(p[:, 2], EYE[2] - 0.012, EYE[2] + 0.012))  # a dark rim below the eye looks like a sleepless night
lip = np.abs(JAW.dist(p))
mix = lay(mix, SOOT, ramp(lip, 0.0075, 0.0040) * ramp(p[:, 1], 0.14, 0.17) * 0.95)
mix = lay(mix, SOOT, ramp(JAW.dist(p), 0.0, -0.004))
throat = ramp(p[:, 2], 0.07, 0.03)
mix = lay(mix, WHITE, throat * ramp(p[:, 1], -0.05, 0.02))
col[is_head] = mix[is_head]
in_ear = is_lock & (p[:, 2] > 0.325) & (p[:, 1] > -0.02) & (q[:, 0] > 0.07) & (way_of[:, 2] > 0.8)
ruff = np.tile(RED, (len(p), 1)).astype(F)
ruff = lay(ruff, WHITE, ramp(p[:, 2] + rough_edge * 0.5, 0.245, 0.220) * ramp(p[:, 1], -0.15, -0.12) * ramp(q[:, 0], 0.11, 0.14))
col[is_lock] = ruff[is_lock]
col[in_ear] = lay(np.tile(WHITE, (len(p), 1)).astype(F), CREAM, noise(p, 0.012) * 0.6)[in_ear]
ln[is_lock] = 0.034
L = 0.017 + 0.036 * near(q, (0.155, -0.040, 0.105), 0.120, 0.8) + 0.012 * throat + 0.006 * ramp(-p[:, 1], 0.02, 0.12)
L *= 1 - 0.80 * ramp(p[:, 1], 0.00, 0.09) * ramp(p[:, 2], 0.06, 0.11)
L *= 1 - near(q, EYE, EYE_R + 0.020, 0.40)
L *= 1 - near(q, (0, 0.350, 0.135), 0.045, 0.45)
L *= ramp(lip, 0.0015, 0.009) * 0.85 + 0.15
L *= 1 - ramp(JAW.dist(p), 0.0, -0.004)
ln[is_head] = L[is_head]

jawc = lay(np.tile(WHITE, (len(p), 1)).astype(F), SOOT, ramp(HEAD.dist(p), 0.0045, 0.0015))
ln[is_jaw] = (0.012 * ramp(HEAD.dist(p), 0.0, 0.010) * (1 - 0.5 * ramp(p[:, 1], 0.12, 0.24)))[is_jaw]
col[is_jaw] = jawc[is_jaw]

up = ramp(p[:, 2] + rough_edge * 0.6, 0.440, 0.454)
back = lay(np.tile(RED, (len(p), 1)).astype(F), SOOT, up)
front = lay(np.tile(CREAM, (len(p), 1)).astype(F), WHITE, noise(p, 0.02) * 0.7)
front = lay(front, srgb("4a261c"), ramp(p[:, 2], 0.335, 0.385))
col[is_ear] = (back + (front - back) * inside[:, None])[is_ear]
ln[is_ear] = ((0.010 + 0.004 * ramp(p[:, 2], 0.40, 0.33)) * (1 - inside) + inside * (0.022 + 0.034 * ramp(p[:, 2], 0.50, 0.37)))[is_ear]

t = lay(np.tile(RED, (len(p), 1)).astype(F), DEEP, noise(p, 0.05) * 0.6)
t = lay(t, WHITE, ramp(run + rough_edge * 1.6, 0.600, 0.630))
col[is_tail] = t[is_tail]
ln[is_tail] = (0.018 + 0.028 * ramp(run, 0.05, 0.45))[is_tail]

off_eye = length(q - v3(EYE)) - EYE_R
# the upper lid takes the colour of the brow, the lower one the white of the cheek
lid = np.where((p[:, 2] < EYE[2])[:, None], WHITE * 0.92, np.tile(RED, (len(p), 1))).astype(F)
col[is_lid] = lid[is_lid]
ln[is_lid] = (0.0020 * ramp(off_eye, 0.0056, 0.0074))[is_lid]

wool = lay(np.tile(srgb("efe2c6"), (len(p), 1)).astype(F), srgb("bda67e"), noise(p, 0.022) * 0.8)
col[is_wool] = wool[is_wool]
ln[is_wool] = 0.016

# comb: from the nose over the skull and down the neck, along the tail, up the ears
guides = [((0, 0.34, 0.15), (0, -1, 0.35)), ((0, 0.20, 0.24), (0, -0.8, 0.6)), ((0, 0.05, 0.38), (0, -1, 0.1)), ((0, -0.15, 0.30), (0, -0.3, -1)),
          ((0, -0.18, 0.10), (0, -0.1, -1)), ((0.05, 0.28, 0.12), (0.35, -1, -0.1)), ((-0.05, 0.28, 0.12), (-0.35, -1, -0.1))]
for s in (1, -1):
    guides += [((s * 0.13, 0.08, 0.15), (s * 0.55, -0.8, -0.35)), ((s * 0.19, -0.02, 0.11), (s * 0.45, -0.75, -0.75)), ((s * 0.16, 0.0, 0.25), (s * 0.2, -1, -0.45)),
               ((s * 0.08, 0.12, 0.29), (s * 0.4, -0.6, 0.6)), ((s * 0.09, 0.0, 0.02), (s * 0.1, -0.2, -1))]
comb = clay.flow(p, n, guides, 0.075)
near_line = np.argmin(((p[:, None, ::1][is_tail] - TAIL_LINE[None]) ** 2).sum(-1), 1) if is_tail.any() else []
way = TAIL_WAY[near_line]
way = way - n[is_tail] * np.einsum("ij,ij->i", way, n[is_tail])[:, None]
comb[is_tail] = way
for s in (1, -1):
    k = is_ear & (p[:, 0] * s > 0)
    lift = np.tile(v3((s * 0.27, -0.10, 1.0)), (int(k.sum()), 1)) + (np.outer(inside[k], v3((-s * 1.1, 0.35, -0.3))))
    lift -= n[k] * np.einsum("ij,ij->i", lift, n[k])[:, None]
    comb[k] = lift / np.maximum(length(lift), 1e-6)[:, None]
comb[is_lock] = way_of[is_lock]
twist = (noise(p, 0.030) - 0.5)[:, None] * 0.9
side = np.cross(n, comb)
comb = comb + side * twist
comb[is_wool] = side[is_wool] * (noise(p, 0.014)[is_wool] * 4 - 2)[:, None] + comb[is_wool] * (noise(p + 5, 0.014)[is_wool] * 4 - 2)[:, None]
lean = np.where(is_wool, 0.55, np.where(is_ear & (inside > 0.5), 0.55, 0.85))
comb = comb / np.maximum(length(comb), 1e-6)[:, None] * lean[:, None]
# Streaks that run with the hair: fine noise averaged along the comb, then grizzled tips over the red.
streak, broad = np.zeros(len(p), F), np.zeros(len(p), F)
for k in range(-5, 6):
    streak += noise(p + comb * k * 0.0035, 0.0045) / 11
    broad += noise(p + comb * k * 0.010, 0.013) / 11
streak = np.where(is_wool, 0.5 + (noise(p, 0.010) - 0.5) * 1.2, (streak - 0.5) * 2.6 + (broad - 0.5) * 1.5 + 0.5)
col = col * np.clip(0.95 + 0.14 * streak, 0.86, 1.14)[:, None]
red = is_head | is_tail
col = lay(col, col.mean(1)[:, None] * v3((1.30, 1.02, 0.72)), np.clip((streak - 0.60) * 0.4, 0, 0.10) * red)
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
TEAL, FADE, OIL = srgb("2f6a6b"), srgb("7d9c93"), srgb("2a211b")
k = S(CANVAS)
c = np.outer(np.clip(weave, 0.5, 1.6), TEAL)
top = ramp(n[:, 2], 0.1, 0.9) * ramp(p[:, 2], -0.25, -0.05)
c = lay(c, FADE, np.clip(top * 0.40 + edge * 0.55 * (0.4 + grime) + ramp(grime, 0.55, 0.8) * 0.18, 0, 0.75))
elbow = near(np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1), (0.385, 0.205, -0.160), 0.065, 0.12)
c = lay(c, srgb("6b4a2c") * 1.0, elbow)
cuffs = ramp(p[:, 1], 0.27, 0.36) * (np.abs(p[:, 0]) > 0.25)
c = lay(c, OIL, np.clip(cuffs * 0.55 + ramp(p[:, 2], -0.30, -0.40) * 0.5, 0, 1) * (0.35 + grime * 0.8))
seam_x = np.minimum.reduce([np.abs(np.abs(p[:, 0]) - 0.020), np.abs(np.abs(p[:, 0]) - 0.027)])
stitch = ramp(seam_x, 0.0016, 0.0008) * (p[:, 1] > 0.05) * (np.abs(p[:, 0]) < 0.05) * (np.mod(p[:, 2], 0.009) < 0.006)
yoke = ramp(np.abs(p[:, 2] + 0.115 - 0.010 * np.cos(p[:, 0] * 18)), 0.0016, 0.0008) * (p[:, 1] < -0.04) * (np.mod(p[:, 0], 0.009) < 0.006) * (np.abs(p[:, 0]) < 0.19)
c = lay(c, srgb("d3b273"), np.clip(stitch + yoke, 0, 1) * 0.85)
col[k], rgh[k] = c[k], (0.86 - 0.10 * edge)[k]

k = S(TROUSER)
c = np.outer(np.clip(weave, 0.5, 1.6), srgb("5d4a35"))
c = lay(c, srgb("9b8564"), np.clip(edge * 0.5 + near(np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1), (0.128, 0.35, -0.30), 0.10, 0.8) * 0.5, 0, 0.7))
col[k], rgh[k] = lay(c, OIL, ramp(grime, 0.45, 0.75) * 0.5)[k], 0.9


def leather(colour, worn, wear, gloss):
    c = np.outer(np.clip(hide, 0.45, 1.7), srgb(colour))
    c = lay(c, srgb(worn), np.clip(edge * wear + ramp(grime, 0.6, 0.85) * 0.22, 0, 0.85))
    return lay(c, OIL, ramp(ao, 0.55, 0.25) * 0.6), gloss + 0.18 * grime - 0.12 * edge


for part_id, colour, worn, wear, gloss in ((STRAP, "4a2c19", "9c6f45", 0.9, 0.50), (GLOVE, "8a5a30", "c79a63", 0.8, 0.56), (BOOT, "33241c", "7d5b3f", 0.9, 0.46)):
    k = S(part_id)
    c, r = leather(colour, worn, wear, gloss)
    col[k], rgh[k] = c[k], r[k]
k = S(SOLE, LINER)
col[k], rgh[k] = np.outer(0.6 + 0.6 * grime, srgb("1d1a18"))[k], 0.85
k = S(SKIN)  # what shows behind the goggles' glass
col[k], rgh[k] = srgb("58b7a4"), 0.30
k = S(BRASS)
c = lay(np.outer(0.75 + 0.5 * grime, srgb("a9803a")), srgb("e0bf78"), edge * 0.8)
c = lay(c, srgb("4a3a22"), ramp(ao, 0.75, 0.35) * 0.8 + ramp(grime, 0.55, 0.8) * 0.45)
col[k], rgh[k], met[k] = c[k], np.clip(0.34 + 0.35 * ramp(grime, 0.45, 0.8) - 0.12 * edge, 0.16, 1)[k], 0.92
k = S(STEEL)
c = lay(np.outer(0.7 + 0.5 * grime, srgb("82807b")), srgb("6a4127"), ramp(grime, 0.55, 0.78) * 0.55 + ramp(ao, 0.6, 0.3) * 0.4)
col[k], rgh[k], met[k] = lay(c, srgb("c9c6be"), edge * 0.8)[k], np.clip(0.38 + 0.3 * grime - 0.15 * edge, 0.2, 1)[k], 0.9
k = S(NOSE)
col[k], rgh[k] = np.outer(0.7 + 0.6 * noise(p, 0.004), srgb("1b1516"))[k], (0.30 + 0.22 * noise(p, 0.006))[k]
k = S(PATCH)
col[k], rgh[k] = srgb("e8dcc0"), 0.25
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
    cloth, skin = np.isin(tag, (CANVAS, TROUSER)), np.isin(tag, (STRAP, GLOVE, BOOT))
    if cloth.any():
        h[cloth] += bake.lay_scan("denim_fabric", "Diffuse", q[cloth], m[cloth], 0.16).mean(1) * 0.0010
    if skin.any():
        h[skin] += bake.lay_scan("brown_leather", "Displacement", q[skin], m[skin], 0.11)[:, 0] * 0.0011 + noise(q[skin], 0.016) * 0.0011
    hard = np.isin(tag, (BRASS, STEEL))
    h[hard] += noise(q[hard], 0.010) * 0.0005
    k = tag == NOSE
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
REST = 1 - lidded
# At rest the mouth is shut and its corners are up, the right one a little more. Lips and jaw move as one.
smile = lips(co, 0.012, 0.027) + cheeks(co, 0.008)
co = co + smile * (0.70 + 1.10 * ramp(co[:, 0], -0.03, 0.03))[:, None] * REST[:, None]
# Both eyes are awake. One brow sits lower, one corner of the mouth higher: somebody who knows something.
narrow = np.empty(len(co) * 3, F)
PILOT.data.attributes["m_wince_squint"].data.foreach_get("vector", narrow)
narrow = narrow.reshape(-1, 3) * 0.08 * (lidded * (co[:, 0] < 0))[:, None]
low_brow = np.zeros_like(co)
low_brow[:, 2] = near(co, (-0.088, 0.115, 0.290), 0.070, 0.8) * -0.003 * REST
co = co + narrow + low_brow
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
    key.data.foreach_set("co", (co + d.reshape(-1, 3)).ravel())
for ob in (PILOT, *OFF):
    for a in list(ob.data.attributes):
        if a.name.startswith("m_") or a.name in ("part", "worn", "big", "inside", "run", "lid", "way"):
            ob.data.attributes.remove(a)
    RIG.finish(ob)
RIG.enlarge("head", HEAD_SIZE)
body.export(OUT)
say("done")
