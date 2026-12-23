"""Admiral Brindle, badger, in the small jobs he takes after his fight.

blender -b -P brindle.py -- sew coat <out glb>          hangs the greatcoat, a minute or two
blender -b -P brindle.py -- <out glb> [texture size]
Writes <out>.glb and beside it <out>_{fur_c,fur_f,gear_c,gear_n,gear_m}.png.

Metres, standing on the ground between his feet: +Y ahead, +Z up, +X his right. The alpha of gear_m says how far
each spot of the coat burns in a scorched coat. Everything he can put down or change is a mesh of its own.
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
import brindle_moves
import clay
import cloth
from body import FACES
from clay import Clay, F, block, egg, lay, length, limb, near, noise, path, put, ramp, rot, srgb, v3

ARGS = sys.argv[sys.argv.index("--") + 1:]
SEW = ARGS[1] if ARGS[0] == "sew" else ""
OUT = ARGS[2] if SEW else ARGS[0]
SIZE = int(ARGS[1]) if len(ARGS) > 1 and not SEW else 1024
STEM = os.path.splitext(OUT)[0]
T0 = time.time()


def say(*a):
    print("BRINDLE %5.1fs" % (time.time() - T0), *a, flush=True)


def fold(p):
    return np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)


SHOULDER, ELBOW, WRIST = [v3(brindle_moves.JOINTS[k][0]) for k in ("upper_arm.R", "lower_arm.R", "hand.R")]
EYE, EYE_R = (0.099, 0.176, 1.352), 0.036
EYE_TURN = rot(z=-20) @ rot(x=4)


# ---------------------------------------------------------------- the solid shapes

def head_clay():
    c = Clay()
    c.add(egg((0, -0.01, 1.355), (0.188, 0.200, 0.172)))
    c.add(egg((0.105, 0.040, 1.285), (0.100, 0.130, 0.100)), 0.07)
    c.add(limb((0, 0.12, 1.300), (0, 0.375, 1.240), 0.112, 0.056), 0.08, "muzzle")
    c.add(limb((0, 0.10, 1.375), (0, 0.380, 1.272), 0.050, 0.030), 0.05, "muzzle")
    c.add(egg((0.036, 0.350, 1.228), (0.038, 0.062, 0.036)), 0.025, "muzzle")
    c.add(limb((0.040, 0.205, 1.398), (0.142, 0.135, 1.408), 0.026, 0.024), 0.035)
    c.add(limb((0, -0.03, 1.26), (0, -0.02, 1.02), 0.150, 0.185), 0.08, "neck")
    c.cut(egg(EYE, (0.038, 0.038, 0.035)), 0.014)
    return c


def jaw_clay():
    return Clay().add(limb((0, 0.07, 1.205), (0, 0.335, 1.192), 0.074, 0.032, flat=0.70)).add(egg((0, 0.330, 1.188), (0.033, 0.036, 0.024)), 0.02)


def coat_clay():
    c = Clay()
    c.add(egg((0, 0.035, 0.760), (0.292, 0.272, 0.240)))
    c.add(egg((0, 0.000, 0.965), (0.272, 0.206, 0.180)), 0.10)
    c.add(limb((0, 0.000, 0.720), (0, -0.015, 0.250), 0.276, 0.335, flat=0.90, up=(0, 1, 0)), 0.10)
    c.add(limb((0.10, 0.0, 1.050), SHOULDER + v3((0.01, 0, -0.012)), 0.112, 0.108), 0.08)
    c.add(limb(SHOULDER, ELBOW, 0.106, 0.092), 0.06, "arm")
    c.add(limb(ELBOW, WRIST + v3((0, 0.03, 0)), 0.092, 0.088), 0.03, "arm")
    return c


def trousers_clay():
    c = Clay()
    c.add(egg((0, 0.0, 0.600), (0.215, 0.180, 0.140)))
    c.add(limb((0.125, 0.0, 0.580), (0.140, 0.040, 0.330), 0.115, 0.094), 0.05)
    c.add(limb((0.140, 0.040, 0.330), (0.140, 0.010, 0.140), 0.094, 0.082), 0.03)
    return c


def boots_clay():
    c = Clay()
    c.add(limb((0.140, 0.005, 0.230), (0.140, 0.010, 0.080), 0.083, 0.072))
    c.add(limb((0.140, 0.010, 0.062), (0.150, 0.165, 0.052), 0.060, 0.058), 0.04)
    c.add(egg((0.151, 0.175, 0.055), (0.066, 0.064, 0.054)), 0.03)
    c.cut(block((0.14, 0.05, -0.20), (0.3, 0.5, 0.205), 0.002), 0.004)
    return c.relief(lambda p: near(fold(p), (0.14, 0.06, 0.09), 0.08, 0.8) * np.sin(p[:, 2] * 120 - p[:, 1] * 90) * 0.003)


FINGERS = (-0.042, -0.014, 0.014, 0.042)


def paw_clay():
    c = Clay()
    w = WRIST
    c.add(limb(w + v3((0, -0.06, 0)), w + v3((0, 0.02, 0)), 0.050, 0.052))
    c.add(egg(w + v3((0, 0.058, 0.0)), (0.064, 0.062, 0.042)), 0.03)
    for i, x in enumerate(FINGERS):
        k = 0.010 * (1 - abs(i - 1.5) / 1.5)
        c.add(path([w + v3((x, 0.090 + k, 0.004)), w + v3((x * 1.10, 0.128 + k, 0.002)), w + v3((x * 1.12, 0.152 + k, -0.016))], [0.0205, 0.0200, 0.0175]), 0.006, "curl")
    c.add(path([w + v3((-0.050, 0.045, -0.008)), w + v3((-0.078, 0.080, -0.022)), w + v3((-0.074, 0.112, -0.034))], [0.022, 0.020, 0.0165]), 0.014, "thumb")
    return c


def mitt_clay():
    w = WRIST
    c = Clay()
    c.add(limb(w + v3((0, -0.09, 0)), w + v3((0, 0.015, 0)), 0.060, 0.061))
    c.add(egg(w + v3((0, 0.050, 0.0)), (0.074, 0.074, 0.051)), 0.03)
    c.add(limb(w + v3((-0.045, 0.040, -0.008)), w + v3((-0.074, 0.074, -0.020)), 0.029, 0.027), 0.015)
    c.cut(block(w + v3((0, 0.186, 0)), (0.2, 0.1, 0.2), 0.002), 0.006)  # no fingers: the claws need room
    return c


HEAD, JAW, COAT, TROUSERS, BOOTS, PAWS, MITTS = head_clay(), jaw_clay(), coat_clay(), trousers_clay(), boots_clay(), paw_clay(), mitt_clay()
HEM, SLIT_Z = 0.285, 0.640
NECK_AT, NECK_R = v3((0, 0.015, 1.165)), v3((0.170, 0.165, 0.105))


def along(p, a, b):
    return ((fold(p) - a) @ (b - a)) / float((b - a) @ (b - a))


def coat_keep(p):
    slit = (p[:, 1] > 0) & (p[:, 2] < SLIT_Z) & (np.abs(p[:, 0] + 0.02) < 0.010 + 0.10 * (SLIT_Z - p[:, 2]))
    cuff = (np.abs(p[:, 0]) > 0.30) & (p[:, 1] > WRIST[1] + 0.004)
    return (p[:, 2] > HEM) & ~slit & (length((p - NECK_AT) / NECK_R) > 1) & ~cuff


def coat_pin(p):
    neck = ramp(length((p - NECK_AT) / NECK_R), 1.22, 1.08)
    cuff = (np.abs(p[:, 0]) > 0.30) * ramp(p[:, 1], WRIST[1] - 0.09, WRIST[1] - 0.05)
    yoke = ramp(p[:, 2], 1.075, 1.110)
    front = ramp(np.abs(p[:, 0] - 0.0), 0.12, 0.09) * (p[:, 1] > 0.05) * ramp(p[:, 2], 0.66, 0.72) * 0.7
    half_belt = ramp(np.abs(p[:, 2] - 0.800), 0.030, 0.018) * (p[:, 1] < 0) * (np.abs(p[:, 0]) < 0.22) * 0.9
    return np.maximum.reduce([neck, cuff, yoke, front, half_belt])


if SEW == "coat":
    cloth.sew(STEM + "_coat.npz", COAT, ((-0.62, -0.42, 0.24), (0.62, 0.44, 1.22)), 0.0085,
              lambda p: np.minimum(COAT.dist(p) + 0.022, TROUSERS.dist(p) + 0.002), ((-0.62, -0.42, 0.20), (0.62, 0.44, 1.22)),
              coat_keep, coat_pin, 13000, -0.13, 6.0)
    sys.exit(0)

RIG = brindle_moves.Own()
AT = RIG.at
SIDE = lambda k, s: k + (".R" if s > 0 else ".L")
J_PIVOT = AT["jaw"]

# material numbers of the clothes and hard parts, and of the furred parts
(WOOL, LINING, BRAID, BRASS, LEATHER, SCARF, MITT, BOOT, TROUSER, HORN, NOSE, TONGUE, PAPER, INK, CAP, STEEL, VISOR) = range(1, 18)
SKULL, CHIN, EARS, PAW, LID, LOCK, BROW = range(1, 8)
# what can be put down or changed is a mesh of its own
BODY, CAP_N, SPECS, BAG, ROLL, TICKETS, BILL, BILL_ROLL, PEN, SLIP = range(10)
NODES = {CAP_N: "Cap", BAG: "TramBag", ROLL: "TicketRoll", TICKETS: "Tickets", BILL: "Bill", BILL_ROLL: "BillRoll", PEN: "Pen", SPECS: "Specs",
         SLIP: "Slip"}
fur, gear, eyes, glass = [], [], [], []


def keep(kind, ob, weights, part=0, moves=None, node=BODY):
    RIG.bind(ob, weights)
    if part:
        body.tag(ob, part)
    body.tag(ob, node, "node")
    p = clay.points(ob.data)
    for k in FACES:
        d = moves[k](p) if moves and k in moves else np.zeros_like(p)
        a = ob.data.attributes.new("m_" + k, "FLOAT_VECTOR", "POINT")
        a.data.foreach_set("vector", np.asarray(d, F).ravel())
    kind.append(ob)
    return ob


# ---------------------------------------------------------------- the face

def brow(p, lift, inner):
    q, out = fold(p), np.zeros_like(p)
    out[:, 2] = near(q, (0.105, 0.150, 1.412), 0.080, 0.8) * lift + near(q, (0.050, 0.200, 1.395), 0.060, 0.8) * inner
    return out


def lips(p, back, up):
    q, out = fold(p), np.zeros_like(p)
    k = near(q, (0.072, 0.235, 1.222), 0.090, 0.85)
    out[:, 0], out[:, 1], out[:, 2] = np.sign(p[:, 0]) * k * 0.4 * back, -k * back, k * up
    return out


def cheeks(p, up):
    out = np.zeros_like(p)
    out[:, 2] = near(fold(p), (0.125, 0.140, 1.290), 0.085, 0.85) * up
    return out


def one_brow(p):
    out = np.zeros_like(p)
    out[:, 2] = near(p, (0.105, 0.150, 1.412), 0.085, 0.8) * 0.024 - near(p, (-0.105, 0.150, 1.408), 0.085, 0.8) * 0.010
    return out


FACE = {
    "blink": lambda p: brow(p, -0.005, -0.004),
    "wince_squint": lambda p: brow(p, -0.014, -0.014) + cheeks(p, 0.012),
    "cheer_grin": lambda p: lips(p, 0.016, 0.018) + cheeks(p, 0.012) + brow(p, 0.010, 0.002),
    "brace_grimace": lambda p: lips(p, 0.010, 0.010) + brow(p, -0.012, -0.018),
    "shout_open": lambda p: brow(p, 0.018, 0.012) + lips(p, 0.004, 0.008),
    "species_quirk": one_brow,
}


def jaw_move(deg):
    return lambda p: body.turn_about(p, J_PIVOT, (1, 0, 0), -deg, ramp(p[:, 1], 0.04, 0.13))


JAWS = {"shout_open": jaw_move(20), "cheer_grin": jaw_move(6), "brace_grimace": jaw_move(3)}


def lids(s):
    turn, at = EYE_TURN @ rot(y=-10), v3(EYE)
    arch = lambda u: 1 - abs(u) ** 2.2
    # He looks from under heavy upper lids, tired and kind.
    open_up, open_low = (lambda u: 2 + 17 * arch(u) - 5 * u), (lambda u: -6 - 21 * arch(u) - 5 * u)
    shut = lambda u: -8 - 12 * arch(u) - 4 * u
    half_up, half_low = (lambda u: -4 + 6 * arch(u) - 4 * u), (lambda u: -6 - 11 * arch(u) - 4 * u)
    grow = lambda t: EYE_R + 0.0020 + 0.0035 * math.sin(min(t * 3, 1) * math.pi * 0.5) + 0.004 * t
    for edge, closed, half, far in ((open_up, shut, half_up, 84), (open_low, lambda u: shut(u) - 1.0, half_low, -72)):
        made = []
        for e in (edge, closed, half):
            v, f = body.ball_patch("lid", at, grow, turn, 82, e, lambda u: far, cols=13, rows=6)
            made.append(np.array(v, F) * v3((s, 1, 1)))
        ob = body.obj("lid", made[0], f)
        me = ob.data
        mid = me.polygons[30]
        if np.dot(np.array(mid.normal), made[0][mid.vertices[0]] - at * v3((s, 1, 1))) < 0:
            me.flip_normals()
        shut_, sq = made[1] - made[0], made[2] - made[0]
        keep(fur, ob, {"head": 1.0}, LID, {"blink": lambda p, d=shut_: d, "wince_squint": lambda p, d=sq: d, "cheer_grin": lambda p, d=sq: d * 0.6,
                                          "brace_grimace": lambda p, d=sq: d * 0.7, "shout_open": lambda p, d=sq: d * -0.35,
                                          "species_quirk": lambda p, d=sq, k=s: d * (-0.3 if k > 0 else 0.7)})


def eyeball(s):
    flip = np.diag(v3((s, 1, 1)))
    at, turn = v3(EYE) * v3((s, 1, 1)), flip @ EYE_TURN @ flip
    rows, uv = [], []
    rings, sides = 9, 22
    for i in range(rings):
        a = math.radians(100) * i / (rings - 1)
        for k in range(sides):
            b = math.tau * k / sides
            rows.append(at + turn @ (v3((math.sin(a) * math.cos(b), math.cos(a), math.sin(a) * math.sin(b))) * EYE_R))
            uv.append((0.5 + a / math.pi * math.cos(b), 0.5 + a / math.pi * math.sin(b)))
    ob = body.obj("eye", rows, body.net((rings, sides), close_u=True), uv)
    f = ob.data.polygons[60]
    if np.dot(np.array(f.normal), v3(rows[f.vertices[0]]) - at) < 0:
        ob.data.flip_normals()
    return ob


def ear(s):
    """Small, round and thick, with a white rim."""
    base, tip = v3((0.146, -0.020, 1.424)), v3((0.212, -0.035, 1.535))
    up = (tip - base) / np.linalg.norm(tip - base)
    look = v3((0.35, 0.92, 0.05))
    look = look - up * float(look @ up)
    look /= np.linalg.norm(look)
    out = np.cross(look, up)
    rows, cols = 9, 11
    back, front = [], []
    for i in range(rows):
        v = i / (rows - 1)
        half = 0.056 * math.sqrt(max(0.0, 1 - max((v - 0.40) / 0.60, (0.40 - v) / 0.52) ** 2)) + 0.002
        for j in range(cols):
            u = j / (cols - 1) * 2 - 1
            a = u * math.radians(75)
            q = base + (tip - base) * v + out * math.sin(a) * half - look * (math.cos(a) - 0.4) * half * 0.8
            back.append(q - look * 0.006)
            front.append(q + look * 0.010 * (1 - abs(u) ** 4) * (1 - v ** 6))
    n = rows * cols
    f = body.net((rows, cols)) + [tuple(n + k for k in q[::-1]) for q in body.net((rows, cols))]
    for i in range(rows - 1):
        for j in (0, cols - 1):
            a, b = i * cols + j, (i + 1) * cols + j
            f.append((a, b, b + n, a + n))
    top = (rows - 1) * cols
    f += [(top + j, top + j + 1, n + top + j + 1, n + top + j) for j in range(cols - 1)]
    ob = body.outward(body.obj("ear", np.array(back + front, F) * v3((s, 1, 1)), f))
    inside = ob.data.attributes.new("inside", "FLOAT", "POINT")
    inside.data.foreach_set("value", np.array([0.0] * n + [1.0] * n, F))
    return ob


def on(solid, p, times=10):
    p = np.atleast_2d(np.asarray(p, F)).copy()
    for _ in range(times):
        n, slope = solid.grad(p)
        p = p - n * np.clip(solid.dist(p) / np.maximum(slope, 0.3), -0.05, 0.05)[:, None]
    return p, solid.grad(p)[0]


def lock(root, way, long_, wide, bend, weights, part=LOCK):
    """A pointed lock of hair: a flat tapering body that carries short fur of its own."""
    way = v3(way) / np.linalg.norm(way)
    line = np.array([v3(root) + way * long_ * t + v3(bend) * long_ * t * t for t in (-0.12, 0.18, 0.48, 0.76, 1.0)], F)
    ob = body.tube("lock", line, [wide * k for k in (0.70, 1.0, 0.92, 0.62, 0.05)], 6, flat=0.34)
    run_ = np.gradient(line, axis=0)
    a = ob.data.attributes.new("way", "FLOAT_VECTOR", "POINT")
    a.data.foreach_set("vector", np.repeat(run_ / length(run_)[:, None], 6, 0).astype(F).ravel())
    keep(fur, ob, weights, part, FACE)


say("solids")
head = HEAD.mesh("head", (-0.26, -0.25, 1.04), (0.26, 0.46, 1.56), 0.0055, 2300)
hp = clay.points(head.data)
k = ramp(hp[:, 2], 1.22, 1.12) * ramp(hp[:, 1], 0.16, 0.08)
keep(fur, head, {"head": 1 - k, "neck": k}, SKULL, FACE)
jaw = JAW.mesh("jaw", (-0.12, -0.03, 1.10), (0.12, 0.40, 1.29), 0.005, 280)
keep(fur, jaw, {"jaw": 1.0}, CHIN, JAWS)
for s in (1, -1):
    keep(fur, ear(s), {SIDE("ear", s): 1.0}, EARS)
    lids(s)
    keep(eyes, eyeball(s), {"head": 1.0})
paws = PAWS.mesh("paws", (-0.62, 0.20, 0.70), (0.62, 0.54, 0.90), 0.0040, 1700)
p = clay.points(paws.data)
curl = PAWS.share(p, "curl", 0.010)
w = {}
for s in (1, -1):
    mine = p[:, 0] * s > 0
    w[SIDE("curl", s)], w[SIDE("hand", s)] = curl * mine, (1 - curl) * mine
keep(fur, paws, w, PAW)

dice = np.random.default_rng(5)
for s in (1, -1):
    # side whiskers an admiral would be proud of: four rows from under the ear to the jaw
    for row, (reach, y) in enumerate(((0.062, 0.090), (0.082, 0.045), (0.098, -0.005), (0.100, -0.060))):
        for i in range(8):
            t = (i + 0.5 * (row % 2)) / 7.5
            at, n = on(HEAD, (s * 0.30, y - 0.010 * t, 1.375 - 0.185 * t))
            j = dice.uniform(-1, 1, 3)
            lock(at[0] - n[0] * 0.006, (s * (0.80 + 0.12 * j[0]), -0.52, -0.05 - 0.75 * t + 0.10 * j[1]), reach * (1 + 0.16 * j[2]) * (1.0 - 0.30 * abs(t - 0.6)), 0.032,
                 (s * -0.10, -0.10, -0.26), {"head": 1.0})
    # brows like two worn brushes, so a face behind glasses still speaks
    for i in range(7):
        t = i / 6
        j = dice.uniform(-1, 1, 3)
        at, n = on(HEAD, (s * (0.058 + 0.086 * t), 0.24 - 0.07 * t, 1.418 + 0.012 * math.sin(math.pi * t)))
        lock(at[0] - n[0] * 0.004, (s * (0.35 + 0.75 * t) + 0.1 * j[0], 0.62 - 0.35 * t, 0.42 + 0.2 * j[1]), 0.052 + 0.016 * t + 0.006 * j[2], 0.0125,
             (s * 0.15, -0.10, -0.42), {"brow": 1.0}, BROW)
say("fur bodies")

# ---------------------------------------------------------------- clothes

coat, COAT_CAST = cloth.wear("coat", STEM + "_coat.npz", 4600, 0.014)
CHAINS = [("pelvis", (0, 0, 0.45), (0, 0, 0.66)), ("spine", AT["spine"], AT["chest"]), ("chest", AT["chest"], AT["neck"])]
for s in ("R", "L"):
    CHAINS += [("shoulder." + s, AT["shoulder." + s], AT["upper_arm." + s]), ("upper_arm." + s, AT["upper_arm." + s], AT["lower_arm." + s]),
               ("lower_arm." + s, AT["lower_arm." + s], AT["hand." + s])]


def cloth_weights(p):
    w = RIG.by_bones(p, CHAINS, 0.045)
    skirt = ramp(p[:, 2], 0.66, 0.50)
    sleeve = ramp(COAT.share(p, "arm", 0.035), 0.35, 0.65)  # sharp, or the coat's side is pulled out like a sail by a lifted arm
    for s, sg in (("R", 1), ("L", -1)):
        off = np.maximum(ramp(p[:, 0] * sg, 0.17, 0.09), 1 - sleeve)
        for k_ in ("upper_arm.", "lower_arm."):
            w[k_ + s] = w[k_ + s] * (1 - off) * (1 - skirt)
        w["shoulder." + s] = w["shoulder." + s] * (1 - ramp(p[:, 0] * sg, 0.05, -0.02)) * (1 - skirt)
    lap = skirt * ramp(p[:, 1], -0.10, 0.12) * 0.92
    right = ramp(p[:, 0], -0.05, 0.05)
    for k_ in ("pelvis", "spine", "chest"):
        w[k_] = w[k_] * (1 - skirt)
    w["thigh.R"], w["thigh.L"], w["pelvis"] = lap * right, lap * (1 - right), w["pelvis"] + (skirt - lap)
    return w


keep(gear, coat, cloth_weights(clay.points(coat.data)), WOOL)


def on_coat(p, lift=0.0):
    q = np.atleast_2d(np.asarray(p, F)).copy()
    for _ in range(6):
        n, _ = COAT_CAST.grad(q)
        q = q - n * np.clip(COAT_CAST.dist(q), -0.05, 0.05)[:, None]
    n, _ = COAT_CAST.grad(q, 0.012)
    return q + n * lift, n


def panel(name, corners, rows, cols, thick, part, weights=None, lift=0.002, round_=0.0, node=BODY):
    """A sheet of cloth lying on the coat. corners: four places in order; its edges are turned down to the coat."""
    a, b, c, d = [v3(k_) for k_ in corners]
    grid = np.array([(a * (1 - u) + b * u) * (1 - v) + (d * (1 - u) + c * u) * v for v in np.linspace(0, 1, rows) for u in np.linspace(0, 1, cols)], F)
    if round_:
        mid = grid.mean(0)
        v, u = np.repeat(np.linspace(-1, 1, rows), cols), np.tile(np.linspace(-1, 1, cols), rows)
        grid = mid + (grid - mid) * (1 - round_ * (np.abs(u) * np.abs(v)) ** 3)[:, None]
    low, n = on_coat(grid, -0.004)
    high = (low + n * (thick + lift + 0.004)).reshape(rows, cols, 3)
    for _ in range(4):
        soft = high.copy()
        soft[1:-1] = (high[:-2] + 2 * high[1:-1] + high[2:]) / 4
        high = soft.copy()
        high[:, 1:-1] = (soft[:, :-2] + 2 * soft[:, 1:-1] + soft[:, 2:]) / 4
    high = high.reshape(-1, 3)
    high = high + n * np.clip(thick + lift - COAT_CAST.dist(high), 0, 0.03)[:, None]
    pts = np.concatenate([high, low])
    faces, k_ = body.net((rows, cols)), rows * cols
    rim = [i for i in range(cols)] + [r * cols + cols - 1 for r in range(1, rows)] + [(rows - 1) * cols + i for i in range(cols - 2, -1, -1)] + [r * cols for r in range(rows - 2, 0, -1)]
    faces += [(rim[i], rim[(i + 1) % len(rim)], rim[(i + 1) % len(rim)] + k_, rim[i] + k_) for i in range(len(rim))]
    faces += [tuple(k_ + i for i in f[::-1]) for f in body.net((rows, cols))]
    ob = body.outward(body.obj(name, pts, faces))
    return keep(gear, ob, weights or cloth_weights(pts), part, node=node)


CHEST, WAIST = {"chest": 1.0}, {"spine": 0.6, "chest": 0.4}
trousers = TROUSERS.mesh("trousers", (-0.27, -0.21, 0.10), (0.27, 0.20, 0.76), 0.007, 700)
tp = clay.points(trousers.data)
legs = [("pelvis", (0, 0, 0.60), (0, 0, 0.72))] + [(a + s, AT[a + s], AT[b + s]) for s in (".R", ".L") for a, b in (("thigh", "shin"), ("shin", "foot"))]
keep(gear, trousers, RIG.by_bones(tp, legs, 0.035), TROUSER)
boots = BOOTS.mesh("boots", (-0.26, -0.11, -0.01), (0.26, 0.27, 0.27), 0.006, 700)
bp = clay.points(boots.data)
keep(gear, boots, {SIDE("foot", s): (bp[:, 0] * s > 0).astype(F) for s in (1, -1)}, BOOT)

mitts = MITTS.mesh("mitts", (-0.62, 0.20, 0.70), (0.62, 0.46, 0.90), 0.0042, 900)
mp = clay.points(mitts.data)
keep(gear, mitts, {SIDE("hand", s): (mp[:, 0] * s > 0) * (0.35 + 0.65 * ramp(mp[:, 1], WRIST[1] - 0.05, WRIST[1])) for s in (1, -1)}
     | {SIDE("lower_arm", s): (mp[:, 0] * s > 0) * 0.65 * ramp(mp[:, 1], WRIST[1], WRIST[1] - 0.05) for s in (1, -1)}, MITT)
for s in (1, -1):
    for i, x in enumerate(FINGERS):
        kx = 0.010 * (1 - abs(i - 1.5) / 1.5)
        at = (WRIST + v3((x * 1.12, 0.158 + kx, -0.014))) * v3((s, 1, 1))
        keep(gear, body.tube("claw", [at, at + v3((0, 0.022, -0.006)), at + v3((0, 0.042, -0.022)), at + v3((0, 0.052, -0.040))], [0.0105, 0.0095, 0.0065, 0.0012], 6), {SIDE("curl", s): 1.0}, HORN)
    at = (WRIST + v3((-0.074, 0.118, -0.036))) * v3((s, 1, 1))
    keep(gear, body.tube("claw", [at, at + v3((0, 0.020, -0.008)), at + v3((0, 0.034, -0.026))], [0.0095, 0.0080, 0.0012], 6), {SIDE("hand", s): 1.0}, HORN)

# cuffs turned back, with three rings of braid
for s in (1, -1):
    fore = {SIDE("lower_arm", s): 1.0}
    prof = [(0.088, -0.110), (0.106, -0.108), (0.112, -0.020), (0.111, 0.004), (0.098, 0.006), (0.092, -0.010)]
    c = WRIST * v3((s, 1, 1))
    keep(gear, body.lathe("cuff", c, (0, 1, 0), prof, 22), fore, WOOL)
    for i in range(3):
        y = -0.090 + 0.026 * i
        r_ = 0.108 + 0.004 * (i / 2)
        keep(gear, body.lathe("ring", c, (0, 1, 0), [(r_ - 0.004, y), (r_ + 0.003, y + 0.001), (r_ + 0.004, y + 0.006), (r_ + 0.003, y + 0.011), (r_ - 0.004, y + 0.012)], 22), fore, BRAID)
say("clothes")

# what shows between scarf and shoulders when he bends down
band = body.lathe("neckband", (0, 0, 0.985), (0, 0, 1), [(0.232, 0.0), (0.238, 0.0), (0.206, 0.125), (0.200, 0.125), (0.232, 0.0)], 26)
put(band.data, clay.points(band.data) * v3((1, 0.82, 1)))
keep(gear, band, {"chest": 1.0}, WOOL)

# collar turned up against the draught
rows, cols = 6, 26
sheet_ = []
for lay_ in (0, 1):
    for i in range(rows):
        v = i / (rows - 1)
        for j in range(cols):
            a = math.radians(-112 + 224 * j / (cols - 1))
            open_ = max(0.0, abs(a) - 1.0) / 0.955
            r_ = 0.176 + 0.060 * v ** 1.4 * (1 - 0.8 * open_) - 0.010 * lay_
            high = 0.150 * (1 - 0.62 * open_ ** 1.5)
            sheet_.append((math.sin(a) * r_ * 1.06, -math.cos(a) * r_ + 0.012, 1.075 + high * v + (0.030 * v * math.cos(a) ** 2 if abs(a) < 1.57 else 0)))
n = rows * cols
f = body.net((rows, cols)) + [tuple(n + k for k in q[::-1]) for q in body.net((rows, cols))]
rim = [i for i in range(cols)] + [r * cols + cols - 1 for r in range(1, rows)] + [(rows - 1) * cols + i for i in range(cols - 2, -1, -1)] + [r * cols for r in range(rows - 2, 0, -1)]
f += [(rim[i], rim[(i + 1) % len(rim)], rim[(i + 1) % len(rim)] + n, rim[i] + n) for i in range(len(rim))]
keep(gear, body.outward(body.obj("collar", sheet_, f)), CHEST, WOOL)
for s in (1, -1):
    panel("lapel", [(s * 0.055, 0.24, 1.085), (s * 0.178, 0.20, 1.075), (s * 0.150, 0.24, 0.955), (s * 0.040, 0.27, 0.905)], 7, 5, 0.010, WOOL, CHEST)
    panel("pocket", [(s * 0.100, 0.30, 0.700), (s * 0.225, 0.20, 0.690), (s * 0.228, 0.20, 0.640), (s * 0.102, 0.30, 0.650)], 4, 6, 0.007, WOOL)
    # shoulder boards with a worn fringe
    board = [(s * 0.140, 0.050, 1.17), (s * 0.140, -0.050, 1.17), (s * 0.350, -0.052, 1.06), (s * 0.350, 0.052, 1.06)]
    panel("board", board, 13, 9, 0.013, BRAID, {SIDE("shoulder", s): 0.8, "chest": 0.2}, 0.002, 0.10)
    for i in range(13):
        a = math.pi * (i / 12)
        root, _n = on_coat((s * (0.352 + 0.020 * math.sin(a)), 0.056 * math.cos(a), 1.055), 0.012)
        r_ = root[0]
        keep(gear, body.tube("fringe", [r_, r_ + v3((s * 0.016, 0.004 * math.cos(a), -0.012)), r_ + v3((s * 0.020, 0.006 * math.cos(a), -0.052))], [0.0068, 0.0072, 0.0060], 5),
             {SIDE("shoulder", s): 0.55, SIDE("upper_arm", s): 0.45}, BRAID)
# where the coat closes: one long edge, two rows of buttons, one of them lost
panel("edge", [(-0.060, 0.27, 0.955), (-0.082, 0.27, 0.955), (-0.082, 0.33, 0.655), (-0.060, 0.33, 0.655)], 10, 3, 0.006, WOOL)
for i, z in enumerate((0.925, 0.850, 0.770, 0.690)):
    for x in (0.105, -0.105):
        if (i, x) == (2, 0.105):
            q, n_ = on_coat((x, 0.31, z), 0.002)
            keep(gear, body.tube("thread", [q[0], q[0] + n_[0] * 0.012 + v3((0.004, 0, -0.012)), q[0] + n_[0] * 0.010 + v3((0.000, 0, -0.026))], [0.0016] * 3, 4), cloth_weights(q), BRAID)
            continue
        q, n_ = on_coat((x, 0.30, z), 0.003)
        keep(gear, body.lathe("button", q[0], n_[0], [(0.0, 0.0), (0.019, 0.0), (0.0225, 0.003), (0.021, 0.007), (0.014, 0.0095), (0.0, 0.0115)], 14), {k_: float(v[0]) for k_, v in cloth_weights(q).items()}, BRASS)
panel("halfbelt", [(-0.17, -0.25, 0.825), (0.17, -0.25, 0.825), (0.17, -0.25, 0.775), (-0.17, -0.25, 0.775)], 3, 10, 0.009, WOOL)

# the scarf goes round twice and one end hangs out
for r_, z, th, tilt in ((0.196, 1.128, 0.044, 0.030), (0.186, 1.186, 0.041, -0.018)):
    ring = [(math.sin(a) * r_ * 1.02, math.cos(a) * r_ * 0.98 + 0.020, z + tilt * math.sin(a) - 0.020 * math.cos(a)) for a in [math.tau * k / 24 for k in range(25)]]
    keep(gear, body.tube("scarf", ring, [th] * 25, 9, flat=0.92, cap=False), {"chest": 0.55, "neck": 0.45}, SCARF)
panel("scarfend", [(-0.055, 0.25, 1.095), (0.045, 0.25, 1.110), (0.020, 0.31, 0.800), (-0.082, 0.31, 0.795)], 12, 6, 0.020, SCARF, None, 0.010)
for i in range(7):
    q, n_ = on_coat((-0.076 + 0.0155 * i, 0.31, 0.798), 0.018)
    keep(gear, body.tube("tassel", [q[0], q[0] + v3((0, 0.004, -0.030)), q[0] + v3((0.003 * (i - 3), 0.002, -0.062))], [0.0062, 0.0070, 0.0050], 5), WAIST, SCARF)
say("trimmings")

# nose, mouth, whiskers
nose = Clay().add(egg((0, 0.412, 1.262), (0.041, 0.030, 0.029))).add(egg((0, 0.418, 1.240), (0.020, 0.020, 0.022)), 0.016).cut(egg((0.021, 0.440, 1.257), (0.0100, 0.014, 0.0085), rot(z=-25)), 0.005)
keep(gear, nose.mesh("nose", (-0.06, 0.36, 1.20), (0.06, 0.46, 1.31), 0.003, 420), {"head": 1.0}, NOSE)
tongue = Clay().add(limb((0, 0.10, 1.222), (0, 0.310, 1.212), 0.042, 0.024, flat=0.35))
keep(gear, tongue.mesh("tongue", (-0.07, 0.04, 1.18), (0.07, 0.35, 1.26), 0.005, 120), {"jaw": 1.0}, TONGUE, JAWS)
for s in (1, -1):
    for i in range(5):
        root = v3((s * (0.054 + 0.004 * (i % 2)), 0.352 - 0.014 * i, 1.226 + 0.008 * (i % 3)))
        way = v3((s, 0.05 - 0.10 * i, 0.06 - 0.12 * (i % 3)))
        way /= np.linalg.norm(way)
        ln = 0.115 + 0.012 * i
        keep(gear, body.tube("whisker", [root + way * ln * t + v3((0, -0.02, -0.030)) * t * t for t in (0, 0.33, 0.66, 1.0)], [0.0015, 0.0013, 0.0010, 0.0004], 3, cap=False), {"head": 1.0}, INK)

# ---------------------------------------------------------------- what the job gives him

HAT = {"cap": 1.0}
CAT, CAX = v3((0, -0.012, 1.486)), v3((0.02, -0.09, 1.0))
oval = lambda ob: put(ob.data, (clay.points(ob.data) - CAT) * v3((0.95, 1.08, 1.0)) + CAT)
for prof, part, sides in (([(0.0, 0.020), (0.120, 0.018), (0.160, -0.006), (0.164, 0.000), (0.161, 0.050), (0.164, 0.056), (0.0, 0.056)], CAP, 30),
                          ([(0.0, 0.052), (0.161, 0.054), (0.170, 0.062), (0.184, 0.104), (0.185, 0.114), (0.176, 0.124), (0.110, 0.130), (0.0, 0.124)], CAP, 30),
                          ([(0.160, 0.004), (0.1665, 0.006), (0.1665, 0.022), (0.160, 0.024)], BRAID, 30), ([(0.160, 0.032), (0.1665, 0.034), (0.1665, 0.050), (0.160, 0.052)], BRAID, 30),
                          ([(0.181, 0.104), (0.1875, 0.106), (0.1885, 0.113), (0.183, 0.119)], BRAID, 30)):
    ob = body.lathe("cap", CAT, CAX, prof, sides)
    oval(ob)
    keep(gear, ob, HAT, part, node=CAP_N)
visor = []
for lay_ in (0, 1):
    for i in range(4):
        v = i / 3
        for j in range(15):
            a = math.radians(-66 + 132 * j / 14)
            r_ = 0.162 + 0.082 * v * math.cos(a * 0.98) ** 0.55
            visor.append(CAT + v3((math.sin(a) * r_ * 0.95, math.cos(a) * r_ * 1.08, 0.004 - 0.046 * v ** 1.25 - 0.007 * lay_ - 0.016 * math.sin(a) ** 2 * v + 0.09 * math.cos(a) * 0.16)))
f = body.net((4, 15)) + [tuple(60 + k for k in q[::-1]) for q in body.net((4, 15))]
rim = list(range(15)) + [15 * r + 14 for r in range(1, 4)] + [45 + i for i in range(13, -1, -1)] + [15 * r for r in (2, 1)]
f += [(rim[i], rim[(i + 1) % len(rim)], rim[(i + 1) % len(rim)] + 60, rim[i] + 60) for i in range(len(rim))]
keep(gear, body.outward(body.obj("visor", visor, f)), HAT, VISOR, node=CAP_N)
plate = Clay(False).add(block((0, 0.178, 1.586), (0.040, 0.007, 0.022), 0.005, rot(x=14)))
keep(gear, plate.mesh("plate", (-0.07, 0.14, 1.54), (0.07, 0.22, 1.64), 0.003, 160), HAT, BRASS, node=CAP_N)

GL = {"specs": 1.0}
for s in (1, -1):
    c, ax = v3((s * 0.066, 0.312, 1.318)), v3((s * 0.16, 0.95, 0.26))
    m = body.frame(ax)
    ring = [c + m @ v3((0.0405 * math.cos(a), 0.0405 * math.sin(a), 0)) for a in [math.tau * k / 20 for k in range(21)]]
    keep(gear, body.tube("wire", ring, [0.0036] * 21, 6, cap=False), GL, BRASS, node=SPECS)
    keep(glass, body.lathe("lens", c, ax, [(0.040, 0.0), (0.028, 0.003), (0.012, 0.0045), (0.0005, 0.005)], 20), GL, node=SPECS)
    hinge, tail = c + m @ v3((s * 0.040, 0, 0)), v3((s * 0.176, 0.045, 1.405))
    arm = body.curve([hinge, v3((s * 0.112, 0.235, 1.308)), v3((s * 0.146, 0.150, 1.318)), tail], 4)  # below the eye, then up to the ear
    q, n_ = on(HEAD, arm)
    arm = [hinge] + [q[i] + n_[i] * 0.027 for i in range(1, 13)]
    keep(gear, body.tube("arm", arm, [0.0032] * 13, 5), GL, BRASS, node=SPECS)
keep(gear, body.tube("bridge", [(-0.027, 0.322, 1.322), (0, 0.334, 1.334), (0.027, 0.322, 1.322)], [0.0036] * 3, 6), GL, BRASS, node=SPECS)

sling = [(0.150, 0.06, 1.150), (0.120, 0.20, 1.060), (0.0, 0.27, 0.920), (-0.160, 0.24, 0.740), (-0.290, 0.06, 0.640), (-0.20, -0.22, 0.720), (0.0, -0.24, 0.900), (0.120, -0.14, 1.080)]
st = body.strap("sling", COAT_CAST, sling, 0.046, 0.019, 4, 0.014, loop=True)
# It runs close under his arm but hangs from his trunk: no part of it goes along when he lifts a paw.
keep(gear, st, RIG.by_bones(clay.points(st.data), [c for c in CHAINS if "_arm." not in c[0]]), LEATHER, node=BAG)
bag = Clay(False).add(block((-0.345, 0.075, 0.560), (0.046, 0.115, 0.082), 0.022)).add(block((-0.362, 0.075, 0.602), (0.038, 0.119, 0.045), 0.014), 0.004)
keep(gear, bag.mesh("bag", (-0.43, -0.07, 0.45), (-0.27, 0.22, 0.68), 0.006, 320), {"pelvis": 1.0}, LEATHER, node=BAG)
keep(gear, body.lathe("lockplate", (-0.398, 0.075, 0.560), (-1, 0, 0), [(0, 0), (0.017, 0), (0.017, 0.006), (0.0, 0.009)], 12), {"pelvis": 1.0}, BRASS, node=BAG)


def paper(name, at, wide, long_, bone, node, steps=1, tick=0.0):
    """A strip along +Y lying on z, two sided, with teeth cut between the tickets."""
    pts = []
    n_ = steps * 6 + 1
    for z in (0.0006, -0.0006):
        for i in range(n_):
            y = long_ * i / (n_ - 1)
            half = wide / 2 - (tick if i % 6 == 0 and 0 < i < n_ - 1 else 0)
            for x in (-half, 0, half):
                pts.append(v3(at) + v3((x, y, z)))
    k_ = n_ * 3
    f_ = body.net((n_, 3)) + [tuple(k_ + i for i in q[::-1]) for q in body.net((n_, 3))]
    return keep(gear, body.outward(body.obj(name, pts, f_)), bone, PAPER, node=node)


# Held things stand at the hold bones: between finger and thumb, palm down.
R, L = AT["hold.R"], AT["hold.L"]
for i in range(3):  # He rounds up: one ball, call it three tickets.
    paper("ticket", R + v3((0, 0.120 * i - 0.010, 0)), 0.082, 0.118, {"strip.%d" % (i + 1): 1.0}, TICKETS, 1)
roll_at = L + v3((0, 0.010, -0.040))
keep(gear, body.lathe("roll", roll_at - v3((0.041, 0, 0)), (1, 0, 0), [(0.012, 0.0), (0.058, 0.0), (0.060, 0.002), (0.060, 0.080), (0.058, 0.082), (0.012, 0.082)], 24), {"hold.L": 1.0}, PAPER, node=ROLL)
keep(gear, body.lathe("spool", roll_at - v3((0.050, 0, 0)), (1, 0, 0), [(0.0, 0.0), (0.030, 0.0), (0.030, 0.006), (0.012, 0.008), (0.012, 0.092), (0.030, 0.094), (0.030, 0.100), (0.0, 0.100)], 14), {"hold.L": 1.0}, BRASS, node=ROLL)
keep(gear, body.tube("pen", [R + v3((0.0, 0.050, -0.045)), R + v3((0, 0.040, -0.030)), R + v3((0, -0.030, 0.050)), R + v3((0, -0.065, 0.090))], [0.0010, 0.0075, 0.0085, 0.0065], 8), {"pen": 1.0}, INK, node=PEN)
T, EDGE = brindle_moves.TABLE, brindle_moves.EDGE
paper("slip", AT["slip"] - v3((0, 0.059, 0)), 0.082, 0.118, {"slip": 1.0}, SLIP, 1)
paper("billtop", (0, 0.46, T + 0.004), 0.16, EDGE - 0.46 + 0.006, {"root": 1.0}, BILL, 2)
hang = paper("billhang", (0, 0, 0), 0.16, 1.0, {"bill": 1.0}, BILL, 5)
hp_ = clay.points(hang.data)
put(hang.data, np.stack([hp_[:, 0], EDGE + 0.006 + hp_[:, 2], T + 0.004 - hp_[:, 1] * (T - 0.03)], 1))
keep(gear, body.lathe("billroll", AT["bill_roll"] - v3((0.080, 0, 0)), (1, 0, 0), [(0.006, 0.0), (0.026, 0.0), (0.027, 0.002), (0.027, 0.158), (0.026, 0.160), (0.006, 0.160)], 18), {"bill_roll": 1.0}, PAPER, node=BILL_ROLL)
say("hard parts")

# ---------------------------------------------------------------- joining, light, paint

FUR, GEAR = body.join(fur, "FurBase"), body.join(gear, "Gear")
EYES, GLASS = body.join(eyes, "Eyes"), body.join(glass, "Lenses")
for ob in (FUR, EYES, GLASS):
    ob.data.shade_smooth()
body.smooth(GEAR, 48)
faces = lambda ob, name: (lambda a: (ob.data.attributes[name].data.foreach_get("value", a), a)[1])(np.empty(len(ob.data.polygons), np.int32))
part = faces(GEAR, "part")
size = GEAR.data.attributes.new("big", "FLOAT", "FACE")
size.data.foreach_set("value", np.select([part == NOSE, np.isin(part, [TROUSER, BOOT]), part == PAPER], [2.0, 0.45, 0.8], 1.0).astype(F))
body.unwrap(GEAR, 0.003, 66, "big")
fpart = faces(FUR, "part")
size = FUR.data.attributes.new("big", "FLOAT", "FACE")
size.data.foreach_set("value", np.where(np.isin(fpart, (SKULL, CHIN, LID)), 1.0, 0.75).astype(F))
body.unwrap(FUR, 0.004, 75, "big")
say("unwrapped")
shown = [ob for ob in (FUR, GEAR)]
fp, fn, gp, gn = clay.points(FUR.data), clay.normals(FUR.data), clay.points(GEAR.data), clay.normals(GEAR.data)
fur_ao, gear_ao = clay.shade(shown, fp, fn, 28, 0.22), clay.shade(shown, gp, gn, 28, 0.22)
say("light")

BLACK, SMOKE, WHITE, CREAM, GRIZZLE = [srgb(h) for h in ("2a2625", "4b4644", "f8f4ea", "ddd3be", "a39d91")]


def points_of(ob, name, width=1):
    out = np.zeros(len(ob.data.vertices) * width, F)
    if name in ob.data.attributes:
        ob.data.attributes[name].data.foreach_get("value" if width == 1 else "vector", out)
    return out if width == 1 else out.reshape(-1, width)


sheet = bake.Sheet(FUR, SIZE, "part")
p, n = sheet.p, sheet.n
inside, way_of, ao = sheet.vertex(points_of(FUR, "inside")), sheet.vertex(points_of(FUR, "way", 3)), sheet.vertex(fur_ao)
q = fold(p)
rough_edge = (noise(p, 0.012) - 0.5) * 0.9 + (noise(p, 0.035) - 0.5) * 1.0
P = lambda *ks: np.isin(sheet.tag, ks)
col = np.tile(WHITE, (len(p), 1)).astype(F)
ln = np.full(len(p), 0.018, F)


def stripe(q_):
    """Black through the eye: an angle around the line from nape to nose, wide at the ear, narrow at the nose."""
    axis = 1.330 - 0.200 * np.clip(q_[:, 1], -0.1, 0.42)
    a = np.degrees(np.arctan2(q_[:, 0], q_[:, 2] - axis))
    eye = math.degrees(math.atan2(EYE[0], EYE[2] - (1.330 - 0.200 * EYE[1])))
    t = ramp(q_[:, 1], EYE[1], 0.38)
    point = ramp(q_[:, 1], 0.285, 0.392) ** 1.4
    lo, hi = eye - 30 + 8 * t + 20 * point, eye + 17 - 4 * t - 15 * point
    soft = 3.5
    return ramp(a + rough_edge * 5, lo - soft, lo + soft) * ramp(a + rough_edge * 5, hi + soft, hi - soft) * ramp(q_[:, 1], 0.402, 0.375)


black = stripe(q)
nape = ramp(-p[:, 1] + rough_edge * 0.03, 0.09, 0.16)
mix = lay(col, BLACK, black)
mix = lay(mix, GRIZZLE, nape * 0.8)
mix = lay(mix, SMOKE, ramp(p[:, 2] + rough_edge * 0.02, 1.215, 1.185) * ramp(p[:, 1], 0.12, 0.05))
lip = np.abs(JAW.dist(p))
mix = lay(mix, BLACK, ramp(lip, 0.0055, 0.0025) * (p[:, 1] > 0.10) * 0.95)
mix = lay(mix, BLACK, ramp(JAW.dist(p), 0.0, -0.004))
k = P(SKULL)
col[k] = mix[k]
L_ = 0.015 + 0.020 * near(q, (0.17, 0.0, 1.28), 0.13, 0.8) + 0.012 * nape
L_ *= 1 - 0.62 * ramp(p[:, 1], 0.14, 0.26)
L_ *= 1 - near(q, EYE, EYE_R + 0.018, 0.40)
L_ *= 1 - near(q, (0, 0.412, 1.258), 0.060, 0.45)
L_ *= ramp(lip, 0.0015, 0.010) * 0.85 + 0.15
L_ *= 1 - ramp(JAW.dist(p), 0.0, -0.004)
ln[k] = L_[k]
k = P(CHIN)
col[k] = lay(lay(col, SMOKE, ramp(p[:, 1], 0.16, 0.08)), BLACK, ramp(HEAD.dist(p), 0.0045, 0.0015))[k]
ln[k] = (0.013 * ramp(HEAD.dist(p), 0.0, 0.010) * (1 - 0.5 * ramp(p[:, 1], 0.16, 0.30)))[k]
k = P(EARS)
rimmed = ramp(p[:, 2] + rough_edge * 0.008, 1.500, 1.512)
col[k] = lay(lay(np.tile(BLACK, (len(p), 1)), SMOKE, inside * 0.8), WHITE, rimmed)[k]
ln[k] = (0.012 + 0.008 * rimmed + 0.008 * inside)[k]
k = P(PAW)
col[k] = lay(np.tile(BLACK, (len(p), 1)), SMOKE, noise(p, 0.02) * 0.5)[k]
ln[k] = 0.009
off_eye = length(q - v3(EYE)) - EYE_R
k = P(LID)
col[k] = lay(np.tile(SMOKE, (len(p), 1)), srgb("a08a78"), ramp(off_eye, 0.0062, 0.0050) * 0.8)[k]
ln[k] = (0.005 * ramp(off_eye, 0.0052, 0.0078))[k]
k = P(LOCK)
col[k] = lay(lay(np.tile(WHITE, (len(p), 1)), CREAM, noise(p, 0.02) * 0.5), GRIZZLE, ramp(-p[:, 1], 0.06, 0.13) * 0.5)[k]
ln[k] = 0.021
k = P(BROW)
col[k] = lay(np.tile(WHITE, (len(p), 1)), GRIZZLE, noise(p, 0.010) * 0.4)[k]
ln[k] = 0.009

guides = [((0, 0.40, 1.27), (0, -1, 0.35)), ((0, 0.25, 1.36), (0, -0.8, 0.5)), ((0, 0.08, 1.52), (0, -1, 0.1)), ((0, -0.18, 1.42), (0, -0.3, -1)), ((0, -0.20, 1.20), (0, -0.1, -1))]
for s in (1, -1):
    guides += [((s * 0.06, 0.34, 1.22), (s * 0.35, -1, -0.1)), ((s * 0.16, 0.11, 1.29), (s * 0.6, -0.8, -0.35)), ((s * 0.20, 0.0, 1.27), (s * 0.45, -0.7, -0.75)),
               ((s * 0.10, 0.17, 1.41), (s * 0.4, -0.6, 0.6)), ((s * 0.13, 0.0, 1.15), (s * 0.1, -0.2, -1)), ((s * ELBOW[0], 0.40, 0.84), (0, 1, 0)), ((s * ELBOW[0], 0.46, 0.76), (0, 1, 0))]
comb = clay.flow(p, n, guides, 0.085)
for s in (1, -1):
    k = P(EARS) & (p[:, 0] * s > 0)
    up = np.tile(v3((s * 0.5, -0.1, 1.0)), (int(k.sum()), 1))
    up -= n[k] * np.einsum("ij,ij->i", up, n[k])[:, None]
    comb[k] = up / np.maximum(length(up), 1e-6)[:, None]
k = P(LOCK, BROW)
comb[k] = way_of[k]
comb = comb + np.cross(n, comb) * (noise(p, 0.030) - 0.5)[:, None] * 0.8
comb = comb / np.maximum(length(comb), 1e-6)[:, None] * 0.84
streak = np.zeros(len(p), F)
for i in range(-5, 6):
    streak += (noise(p + comb * i * 0.0035, 0.0045) * 0.7 + noise(p + comb * i * 0.010, 0.013) * 0.3) / 11
streak = (streak - 0.5) * 2.8 + 0.5
col *= np.clip(0.80 + 0.45 * streak, 0.5, 1.35)[:, None]
col *= (0.76 + 0.24 * ao)[:, None]
flow = np.stack([np.einsum("ij,ij->i", comb, sheet.t) * 0.5 + 0.5, np.einsum("ij,ij->i", comb, sheet.b) * 0.5 + 0.5, np.clip(ln / 0.064, 0, 1), ao], 1)
bake.save(sheet.image(col), STEM + "_fur_c.png", True)
bake.save(sheet.image(flow, 0.5), STEM + "_fur_f.png")
say("fur painted")

sheet = bake.Sheet(GEAR, SIZE * 2, "part")
p, n, ao, me = sheet.p, sheet.n, sheet.vertex(gear_ao), GEAR.data
ed = np.empty(len(me.edges) * 2, np.int32)
me.edges.foreach_get("vertices", ed)
ed = ed.reshape(-1, 2)
gap = gp[ed[:, 1]] - gp[ed[:, 0]]
gap /= np.maximum(length(gap), 1e-5)[:, None]
bend, cnt = np.zeros(len(gp), F), np.zeros(len(gp), F)
np.add.at(bend, ed[:, 0], -np.einsum("ij,ij->i", gap, gn[ed[:, 0]]))
np.add.at(bend, ed[:, 1], np.einsum("ij,ij->i", gap, gn[ed[:, 1]]))
np.add.at(cnt, ed.ravel(), 1)
edge = np.clip(sheet.vertex(bend / np.maximum(cnt, 1)) * 2.2, 0, 1)
grime = noise(p, 0.040) * 0.6 + noise(p, 0.013) * 0.4
col, rgh, met = np.zeros_like(p), np.full(len(p), 0.8, F), np.zeros(len(p), F)
S = lambda *ks: np.isin(sheet.tag, ks)


def grey(name, metres):
    g = bake.lay_scan(name, "Diffuse", p, n, metres).mean(1)
    return g / max(float(g.mean()), 1e-4)


def paint(ks, colour, rough=None, metal=None):
    k_ = S(*ks)
    col[k_] = colour[k_]
    if rough is not None:
        rgh[k_] = rough[k_] if isinstance(rough, np.ndarray) else rough
    if metal is not None:
        met[k_] = metal


flat = lambda h: np.tile(srgb(h), (len(p), 1)).astype(F)
weave, hide = grey("denim_fabric", 0.12), grey("brown_leather", 0.24)
felt = np.clip(0.65 + 0.35 * weave, 0.6, 1.5) * (0.86 + 0.28 * noise(p, 0.006))
wool = flat("24475a") * felt[:, None]
wool = lay(wool, srgb("6f8791"), np.clip(edge * 0.55 * (0.4 + grime) + ramp(n[:, 2], 0.5, 1.0) * ramp(p[:, 2], 0.9, 1.1) * 0.30, 0, 0.6))
wool = lay(wool, srgb("6b5a45"), ramp(p[:, 2] + (grime - 0.5) * 0.12, 0.46, 0.30) * 0.50 * (sheet.tag == WOOL))
paint((WOOL,), wool, 0.92)
paint((CAP,), flat("1f3d4e") * felt[:, None], 0.90)
tarnish = ramp(grime, 0.42, 0.72)
twist = 0.75 + 0.5 * (0.5 + 0.5 * np.sin((p[:, 0] + p[:, 1] + p[:, 2] * 1.7) * 480))
paint((BRAID,), lay(flat("b08a3e") * twist[:, None], srgb("4f4a30"), tarnish * 0.42 + ramp(ao, 0.7, 0.35) * 0.25), 0.52, 0.55)
brass = lay(flat("a9803a") * (0.75 + 0.5 * grime)[:, None], srgb("e0bf78"), edge * 0.8)
paint((BRASS,), lay(brass, srgb("474428"), ramp(ao, 0.75, 0.35) * 0.7 + tarnish * 0.45), np.clip(0.34 + 0.35 * tarnish - 0.12 * edge, 0.18, 1), 0.92)
for part_id, colour, worn, gloss in ((LEATHER, "5a3520", "a8794c", 0.50), (BOOT, "2b211c", "75573f", 0.46)):
    c = lay(flat(colour) * np.clip(hide, 0.45, 1.7)[:, None], srgb(worn), np.clip(edge * 0.85 + ramp(grime, 0.6, 0.85) * 0.22, 0, 0.85))
    paint((part_id,), c, gloss + 0.18 * grime - 0.12 * edge)
paint((VISOR,), lay(flat("15130f"), srgb("5d5348"), edge * 0.6 + ramp(grime, 0.6, 0.9) * 0.2), 0.26 + 0.25 * grime)
band = np.where(np.sin(p[:, 2] * 62 + 1.2) > 0.72, 1.0, 0.0) * (p[:, 2] < 0.96) * (p[:, 1] > 0.2)
wool_y = lay(flat("c08a2c"), srgb("e9dcc0"), band * 0.85)
fuzz = (0.82 + 0.36 * noise(p, 0.005)) * (0.90 + 0.2 * grime)
paint((SCARF,), wool_y * fuzz[:, None], 0.95)
paint((MITT,), lay(flat("8c4a34"), srgb("c08a2c"), ramp(np.abs(p[:, 1] - (WRIST[1] - 0.045)), 0.010, 0.008)) * fuzz[:, None], 0.95)
paint((TROUSER,), flat("4a463e") * np.clip(weave, 0.5, 1.6)[:, None], 0.9)
paint((HORN,), lay(flat("cdbb98"), srgb("6d5a44"), ramp(noise(p, 0.012), 0.45, 0.8) * 0.6), 0.36)
paint((NOSE,), flat("1b1516") * (0.7 + 0.6 * noise(p, 0.004))[:, None], 0.28 + 0.2 * noise(p, 0.006))
paint((TONGUE,), flat("a4524c"), 0.35)
paint((INK,), flat("1a1816"), 0.45)
paper_ = flat("efe3c4") * (0.92 + 0.12 * noise(p, 0.02))[:, None]
# Print: a border and two heavy bars on every ticket; ruled entries, all long, down the bill.
hr = AT["hold.R"]
tx, ty = p[:, 0] - hr[0], np.mod(p[:, 1] - hr[1] + 0.010, 0.120)
near_t = length((p - hr - v3((0, 0.17, 0))) * v3((1, 0.5, 1))) < 0.13
bars = near_t & (((np.abs(ty - 0.040) < 0.008) & (np.abs(tx) < 0.026)) | ((np.abs(ty - 0.066) < 0.014) & (np.abs(tx) < 0.018)) | ((np.abs(tx) > 0.032) & (np.abs(tx) < 0.036)))
line_at = np.where(np.abs(p[:, 1] - EDGE) < 0.03, p[:, 2], p[:, 1])
ruled = (np.abs(p[:, 0]) < 0.062) & (np.mod(line_at, 0.036) < 0.010) & (p[:, 1] > 0.45) & (noise(np.stack([p[:, 0], line_at * 0 + np.floor(line_at / 0.036) * 0.1, line_at * 0], 1), 0.018) > 0.34)
paper_ = lay(paper_, srgb("7c2f2a"), bars * 0.9)
paper_ = lay(paper_, srgb("2b2f3d"), (ruled & (np.abs(p[:, 0]) < 0.08)) * 0.85)
paint((PAPER,), paper_, 0.88)
col *= (0.45 + 0.55 * ao)[:, None]

# How early each spot of the coat burns: his left side took it, from the hem up, with the cuff and the lapel.
heat = np.maximum.reduce([
    ramp(p[:, 2] + (grime - 0.5) * 0.20, 0.62, 0.30) * ramp(p[:, 0], 0.06, -0.14),
    near(p, (-0.150, 0.22, 1.03), 0.095, 0.9) * 0.88,
    near(p, tuple(WRIST * v3((-1, 1, 1)) + v3((-0.05, -0.05, 0.03))), 0.115, 0.9) * 0.92,
    near(p, (-0.27, -0.12, 0.72), 0.13, 0.9) * 0.80])
heat = np.clip(heat + (noise(p, 0.022) - 0.5) * 0.34 * (heat > 0.05), 0, 1) * S(WOOL)
TRUE = n.copy()
k = np.nonzero(S(WOOL))[0]
hung_at, hung_n = COAT_CAST.find(p[k])
on_it = length(p[k] - hung_at) < 0.003  # the coat itself, not the collar or a flap that lies on it
TRUE[k[on_it]] = hung_n[on_it]
flip = np.einsum("ij,ij->i", TRUE, n) < -0.2
TRUE[flip] = n[flip]


def height(q_, m):
    tag, h = sheet.tag, np.zeros(len(q_), F)
    k_ = np.isin(tag, (WOOL, CAP, TROUSER))
    h[k_] = bake.lay_scan("denim_fabric", "Diffuse", q_[k_], m[k_], 0.12).mean(1) * 0.0008 + noise(q_[k_], 0.005) * 0.0006
    k_ = np.isin(tag, (LEATHER, BOOT))
    h[k_] = bake.lay_scan("brown_leather", "Displacement", q_[k_], m[k_], 0.11)[:, 0] * 0.0011
    k_ = np.isin(tag, (BRASS, HORN))
    h[k_] = noise(q_[k_], 0.010) * 0.0005
    k_ = tag == BRAID
    h[k_] = np.sin((q_[k_, 0] + q_[k_, 1] + q_[k_, 2] * 1.7) * 480) * 0.0010
    k_ = tag == NOSE
    h[k_] = noise(q_[k_], 0.004) * 0.0008
    # Knitting: ribs that run round the neck and the wrist, stitches across them.
    k_ = np.isin(tag, (SCARF, MITT))
    g_ = q_[k_]
    turn_ = np.where(np.abs(g_[:, 0]) > 0.35, np.arctan2(np.abs(g_[:, 0]) - WRIST[0], g_[:, 2] - WRIST[2]) * 0.065, np.arctan2(g_[:, 0], g_[:, 1]) * 0.20)
    down = np.where(np.abs(g_[:, 0]) > 0.35, g_[:, 1], g_[:, 2])
    h[k_] = np.abs(np.sin(turn_ * 330)) * 0.0026 + np.sin(down * 700 + np.abs(np.sin(turn_ * 330)) * 2.0) * 0.0007
    return h


bake.save(sheet.image(col), STEM + "_gear_c.png", True)
bake.save(sheet.image(np.stack([ao, rgh, met, heat], 1), 0.0), STEM + "_gear_m.png")
bake.save(sheet.image(sheet.bend(height, true_n=TRUE), 0.5), STEM + "_gear_n.png")
say("gear painted")

# ---------------------------------------------------------------- one body, and what he can put down

for ob, name in ((FUR, "fur"), (GEAR, "gear"), (EYES, "eye"), (GLASS, "lens")):
    body.slot(ob, name)
    if ob.data.uv_layers.active is None:
        ob.data.uv_layers.new(name="UVMap")
    ob.data.uv_layers.active.name = "UVMap"


def part_off(ob, node, name):
    """The faces of one node as an object of its own."""
    import bmesh

    new = ob.copy()
    new.data = ob.data.copy()
    new.name = new.data.name = name
    bpy.context.scene.collection.objects.link(new)
    bm = bmesh.new()
    bm.from_mesh(new.data)
    tag_ = bm.faces.layers.int["node"]
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[tag_] != node], context="FACES")
    bm.to_mesh(new.data)
    bm.free()
    return new


things = [part_off(GEAR, node, name) for node, name in NODES.items() if node != SPECS]
things.append(body.join([part_off(GEAR, SPECS, "Specs"), GLASS], "Specs"))
main = part_off(GEAR, BODY, "Brindle")
bpy.data.objects.remove(GEAR)
MAIN = body.join([main, FUR, EYES], "Brindle")
co = clay.points(MAIN.data)
MAIN.shape_key_add(name="Basis")
for k in FACES:
    key = MAIN.shape_key_add(name=k)
    key.data.foreach_set("co", (co + points_of(MAIN, "m_" + k, 3)).ravel())
for ob in things + [MAIN]:
    for a in list(ob.data.attributes):
        if a.name.startswith("m_") or a.name in ("part", "node", "big", "inside", "way"):
            ob.data.attributes.remove(a)
    RIG.finish(ob)
RIG.act()
body.export(OUT)
say("done")
