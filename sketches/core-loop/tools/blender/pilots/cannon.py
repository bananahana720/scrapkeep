"""Cannon, an old machine: a short gun barrel for a head, one eye behind six shutters in its muzzle, a knitted scarf.

blender -b -P cannon.py -- <old pilot glb> <out glb> [texture size]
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
from clay import Clay, F, block, egg, lay, length, limb, near, noise, path, put, ramp, rot, srgb, v3

ARGS = sys.argv[sys.argv.index("--") + 1:]
OLD, OUT = ARGS[:2]
SIZE = int(ARGS[2]) if len(ARGS) > 2 else 1024
STEM = os.path.splitext(OUT)[0]
T0 = time.time()
# The game asks this pilot for one face more. The last five are for craft_mood.gd, which moves ears and scarf.
FACES = body.FACES + ["aperture_iris", "ears_flat", "ear_tilt_l", "ear_tilt_r", "tails_fly", "tails_swing"]


def say(*a):
    print("CANNON %5.1fs" % (time.time() - T0), *a, flush=True)


RIG = body.Rig(OLD)
AT = RIG.at
HEAD_SIZE = 1.60
ENAMEL, GREEN, STEEL, DARK, BLADE, RUBBER, REPAIR, WELD, PIT, EDGE = range(1, 11)
gear, fur, eyes, glow = [], [], [], []

# ---------------------------------------------------------------- keeping parts

# The head is drawn at its finished size round the middle of its barrel, +Y ahead. The clips then enlarge its bone.
HEAD_AT, HEAD_TURN = v3((0, 0.015, 0.372)), rot(x=-3, y=3.5)


def on_head(p):
    return AT["head"] + (HEAD_AT + p @ HEAD_TURN.T - AT["head"]) / HEAD_SIZE


def keep(kind, ob, weights, part=0, moves=None):
    """moves: {face: offsets (N, 3) in the space the part was drawn in}."""
    RIG.bind(ob, weights)
    body.tag(ob, part)
    for k in FACES:
        d = moves.get(k) if moves else None
        a = ob.data.attributes.new("m_" + k, "FLOAT_VECTOR", "POINT")
        a.data.foreach_set("vector", np.asarray(np.zeros((len(ob.data.vertices), 3), F) if d is None else d, F).ravel())
    kind.append(ob)
    return ob


def keep_head(ob, part, moves=None, kind=None, weights=None):
    put(ob.data, on_head(clay.points(ob.data)))
    moves = {k: d @ HEAD_TURN.T / HEAD_SIZE for k, d in (moves or {}).items()}
    return keep(gear if kind is None else kind, ob, weights or {"head": 1.0}, part, moves)


def turned(p, hinge, axis, degrees):
    return body.turn_about(p, hinge, axis, degrees, np.ones(len(p), F))


def bolt(at, way, r=0.012, h=0.009, sides=6):
    return body.lathe("bolt", at, way, [(r, -0.003), (r, h * 0.75), (r * 0.8, h), (0.0, h)], sides)


def rows(profile, step):
    """More rings along a profile, so that dents and wear have something to bend."""
    out = [profile[0]]
    for a, b in zip(profile, profile[1:]):
        n = max(1, int(math.hypot(b[0] - a[0], b[1] - a[1]) / step))
        out += [(a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n) for i in range(1, n + 1)]
    return out


def slab(f, nu, nv, thick):
    """A bent plate: f(u, v) is its middle for u and v from 0 to 1. Its edges are chamfered."""
    us, vs = [np.concatenate([[0.0, 0.05], np.linspace(0, 1, n)[1:-1], [0.95, 1.0]]) for n in (nu, nv)]
    p = np.array([[f(u, v) for v in vs] for u in us], F)
    du, dv = np.gradient(p, axis=0), np.gradient(p, axis=1)
    n = np.cross(du, dv)
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    half = np.full(p.shape[:2], thick / 2, F)
    half[[0, -1], :] *= 0.45
    half[:, [0, -1]] *= 0.45
    a, b = p + n * half[..., None], p - n * half[..., None]
    ru, rv = p.shape[:2]
    k = ru * rv
    faces = body.net((ru, rv)) + [tuple(k + i for i in q[::-1]) for q in body.net((ru, rv))]
    rim = [i * rv for i in range(ru)] + [(ru - 1) * rv + j for j in range(1, rv)] + [i * rv + rv - 1 for i in range(ru - 2, -1, -1)] + [j for j in range(rv - 2, 0, -1)]
    faces += [(rim[i], rim[(i + 1) % len(rim)], k + rim[(i + 1) % len(rim)], k + rim[i]) for i in range(len(rim))]
    return body.outward(body.obj("slab", np.concatenate([a.reshape(-1, 3), b.reshape(-1, 3)]), faces))


# ---------------------------------------------------------------- the head: barrel, muzzle, shutters, flaps

DRUM_R, REAR, FRONT = 0.262, -0.255, 0.232
AHEAD = (0, 1, 0)


def drum_dents(p):
    d = np.zeros(len(p), F)
    for at, r, deep in (((-0.17, -0.10, 0.20), 0.11, 0.013), ((0.24, 0.02, 0.10), 0.075, 0.007), ((0.10, -0.23, -0.17), 0.09, 0.009)):
        d += near(p, at, r, 0.9) * deep
    way = p * v3((1, 0.25, 1))
    return p - way / np.maximum(length(way), 1e-5)[:, None] * d[:, None]


drum = body.lathe("drum", (0, 0, 0), AHEAD, rows([(0.105, REAR - 0.028), (0.180, REAR - 0.022), (0.222, REAR + 0.004), (0.250, REAR + 0.042), (DRUM_R, REAR + 0.090),
                                                  (DRUM_R, 0.095), (0.250, 0.110), (0.230, 0.112)], 0.030), 52)
put(drum.data, drum_dents(clay.points(drum.data)))
keep_head(drum, ENAMEL)
# the back: a square door in the same white, hinged on its left, with one upright steel louvre from edge to edge. Nothing
# round and nothing lit: from behind, a ring looks like a second eye and a light like a visor turned to the player.
# It bulges, so that its upper half catches the light and stays as white as the barrel.
def bulged(ob):
    p = clay.points(ob.data)
    p[:, 1] += 0.055 * (p[:, 2] / 0.146) ** 2 + 0.022 * (p[:, 0] / 0.142) ** 2 - 0.030
    put(ob.data, p)
    return ob


door = Clay(False).add(block((0.0, REAR - 0.008, 0.0), (0.142, 0.044, 0.146), 0.020))
keep_head(bulged(door.mesh("door", (-0.17, REAR - 0.07, -0.17), (0.17, REAR + 0.05, 0.17), 0.006, 900)), ENAMEL)
for z in (-0.082, 0.082):
    keep_head(bulged(body.tube("hinge", [(-0.150, REAR - 0.040, z - 0.030), (-0.150, REAR - 0.040, z + 0.030)], [0.015, 0.015], 12)), ENAMEL)
louvre = body.lathe("louvre", (0.0, REAR - 0.066, -0.150), (0, 0, 1), rows([(0.0, 0.0), (0.024, 0.0), (0.024, 0.300), (0.0, 0.300)], 0.02), 18)
keep_head(bulged(louvre), DARK)
for z in (-0.158, 0.158):
    clasp = Clay(False).add(block((0.0, REAR - 0.052, z), (0.042, 0.046, 0.020), 0.008))
    keep_head(bulged(clasp.mesh("clasp", (-0.05, REAR - 0.12, z - 0.03), (0.05, REAR + 0.01, z + 0.03), 0.005, 160)), GREEN)
# one hoop round the middle, bolted together on top
keep_head(body.lathe("hoop", (0, 0, 0), AHEAD, [(DRUM_R - 0.006, -0.062), (DRUM_R + 0.011, -0.060), (DRUM_R + 0.014, -0.054), (DRUM_R + 0.014, -0.016), (DRUM_R + 0.011, -0.010), (DRUM_R - 0.006, -0.008)], 52), STEEL)
# the muzzle: a thick steel lip, dark inside
keep_head(body.lathe("lip", (0, 0, 0), AHEAD, [(0.226, 0.100), (0.262, 0.112), (0.280, 0.132), (0.284, 0.150), (0.284, FRONT - 0.018), (0.276, FRONT - 0.004), (0.262, FRONT), (0.232, FRONT), (0.222, FRONT - 0.010), (0.216, FRONT - 0.050), (0.212, 0.090)], 52), STEEL)
keep_head(body.lathe("bore", (0, 0, 0), AHEAD, [(0.0, -0.02), (0.212, 0.0), (0.216, 0.125)], 32), PIT)
# the only lamp: a thin ring inside the lip, seen from the side when the head turns. It burns brighter when it is fast or
# glad, dim when hurt.
ring = [(0.217 * math.cos(math.tau * k / 40), FRONT - 0.030, 0.217 * math.sin(math.tau * k / 40)) for k in range(41)]
keep_head(body.tube("ring", ring, [0.008] * 41, 7), 0, kind=glow)
for k in range(10):
    a = math.tau * (k + 0.5) / 10
    keep_head(bolt((0.247 * math.cos(a), FRONT - 0.001, 0.247 * math.sin(a)), AHEAD, 0.0105, 0.008), STEEL)
# trunnions: the stub axles a gun barrel hangs on
for s in (1, -1):
    keep_head(body.lathe("trunnion", (s * 0.250, -0.115, -0.02), (s, 0, 0), [(0.074, 0.0), (0.074, 0.018), (0.066, 0.026), (0.050, 0.026), (0.048, 0.050), (0.040, 0.057), (0.0, 0.057)], 26), STEEL)

EYE_AT, EYE_R = v3((0, 0.030, 0)), 0.192


def eyeball():
    verts, uv = [], []
    rings, sides = 13, 36
    for i in range(rings):
        a = math.radians(96) * i / (rings - 1)
        for k in range(sides):
            b = math.tau * k / sides
            verts.append(EYE_AT + v3((math.sin(a) * math.cos(b), math.cos(a), math.sin(a) * math.sin(b))) * EYE_R)
            uv.append((0.5 + a / math.pi * math.cos(b), 0.5 + a / math.pi * math.sin(b)))
    return body.outward(body.obj("eye", verts, body.net((rings, sides), close_u=True), uv))


keep_head(eyeball(), 0, kind=eyes)

# Six shutters round the eye. `gape` is how far from its middle their edges stand, in degrees.
REST = 45.0
GAPE = {"blink": 0.8, "wince_squint": 24.0, "cheer_grin": 38.0, "brace_grimace": 34.0, "shout_open": 55.0, "species_quirk": 47.0, "aperture_iris": 35.0}


def shutter(i, gape):
    out = []
    for t in (-0.02, 0.0, 0.05, 0.25, 0.5, 0.75, 1.0):
        for u in np.linspace(0, 1, 9):
            a = math.radians(-30 + 66 * u)
            inner = math.atan(math.tan(math.radians(gape)) / math.cos(a))
            pol = inner + (math.radians(80) - inner) * max(t, 0)
            az = math.radians(60 * i + 12) + a + math.radians(34) * max(t, 0)
            r = EYE_R + (0.0035 + 0.0085 * u + 0.004 * (1 - max(t, 0)) if t >= 0 else 0.0005 + 0.0085 * u)
            out.append(EYE_AT + v3((math.sin(pol) * math.cos(az), math.cos(pol), math.sin(pol) * math.sin(az))) * r)
    return np.array(out, F)


for i in range(6):
    p = shutter(i, REST)
    ob = body.obj("shutter", p, body.net((7, 9)))
    mid = ob.data.polygons[30]
    if np.dot(np.array(mid.normal), p[mid.vertices[0]] - EYE_AT) < 0:
        ob.data.flip_normals()
    keep_head(ob, BLADE, {k: shutter(i, g) - p for k, g in GAPE.items()})

# Two flaps over the muzzle are its brows, one a little lower than the other.
for s in (1, -1):
    hinge = v3((s * 0.115, 0.205, 0.262))
    inner, outer = (0.010, 0.034) if s > 0 else (-0.022, 0.000)

    def flap(u, v, s=s, inner=inner, outer=outer):
        lift = inner + (outer - inner) * u
        return v3((s * (0.010 + 0.232 * u), 0.196 + 0.150 * v - 0.030 * u * u, 0.292 + lift - 0.052 * u * u - (0.070 + 0.030 * (1 - u)) * v))

    ob = slab(flap, 7, 5, 0.020)
    p = clay.points(ob.data)
    tilt = lambda roll, dip, s=s, p=p, hinge=hinge: turned(p, hinge, AHEAD, s * roll) + turned(p, hinge, (1, 0, 0), dip)
    keep_head(ob, GREEN, {"blink": tilt(0, -7), "wince_squint": tilt(9, -20), "cheer_grin": tilt(-9, 12), "brace_grimace": tilt(13, -14),
                          "shout_open": tilt(-6, 24), "species_quirk": tilt(-12, 14) if s > 0 else tilt(4, -7), "aperture_iris": tilt(3, -5)})
    for u in (0.24, 0.72):
        at = flap(u, 0.10) + v3((0, 0, 0.004))
        keep_head(body.tube("knuckle", [at - v3((0.032, 0, 0)), at + v3((0.032, 0, 0))], [0.013, 0.013], 10), DARK)
# Two more stand out at the sides like ears: green plates with a white frame in front and a white panel behind, so that
# their green edge shows from both sides. Each hangs half on its ear bone.
for s in (1, -1):
    def leaf(u, v, s=s):
        half = 0.128 - 0.030 * u
        return v3((s * (0.268 + 0.150 * u), 0.150 + 0.072 * u - 0.022 * math.sin(math.pi * u), 0.040 + 0.070 * u + (v * 2 - 1) * half))

    def sheet_on(inset, off, leaf=leaf, s=s):
        return lambda u, v: leaf(inset + (1 - 2 * inset) * u, inset + (1 - 2 * inset) * v) + v3((s * -0.4, 0.92, 0)) * off

    def folded(p, s=s):
        """Laid back along the barrel like the ears of a running dog: from behind nothing stands out beside the head."""
        out = np.abs(p[:, 0]) - 0.268
        off = p[:, 1] - (0.150 + 0.48 * out - 0.022 * np.sin(math.pi * np.clip(out / 0.150, 0, 1)))
        r = 0.299 - 0.017 * ramp(out, 0.0, 0.07) + np.clip(off, -0.014, 0.024)
        a = (p[:, 2] - 0.040) / 0.30
        return np.stack([s * r * np.cos(a), 0.146 - out, r * np.sin(a)], 1) - p

    # Seen from behind they are all of its face: up when it is glad, down when it is hurt, one alone when it wonders.
    mood = {"wince_squint": -52, "brace_grimace": -30, "cheer_grin": 24, "shout_open": 30, "blink": -5,
            "species_quirk": 26 if s > 0 else -8, "ear_tilt_r": -40 if s > 0 else 10, "ear_tilt_l": 10 if s > 0 else -40}
    on = {"head": 0.5, "ear.R" if s > 0 else "ear.L": 0.5}
    for f, n, thick, part in ((leaf, 6, 0.018, EDGE), (sheet_on(0.035, 0.009), 5, 0.008, ENAMEL), (sheet_on(0.13, 0.014), 5, 0.006, GREEN),
                              (sheet_on(0.20, -0.010), 5, 0.008, ENAMEL)):
        ob = slab(f, n, n, thick)
        p = clay.points(ob.data)
        keep_head(ob, part, {k: turned(p, v3((s * 0.276, 0.148, 0.025)), AHEAD, -s * up) for k, up in mood.items()} | {"ears_flat": folded(p)}, weights=on)
    for z in (-0.050, 0.100):
        keep_head(body.tube("knuckle", [(s * 0.276, 0.148, z - 0.030), (s * 0.276, 0.148, z + 0.030)], [0.014, 0.014], 10), STEEL)
# The fourth hangs below the muzzle: a chin that lifts when it is glad and drops when it calls out.
hinge = v3((0, 0.205, -0.268))
ob = slab(lambda u, v: v3(((u * 2 - 1) * (0.150 - 0.026 * v), 0.190 + 0.105 * v, -0.284 + 0.018 * (u * 2 - 1) ** 2 - 0.040 * v)), 7, 5, 0.018)
p = clay.points(ob.data)
drop = lambda deg, p=p, hinge=hinge: turned(p, hinge, (1, 0, 0), -deg)
keep_head(ob, ENAMEL, {"cheer_grin": drop(-34), "brace_grimace": drop(-22), "wince_squint": drop(-20), "shout_open": drop(38), "species_quirk": drop(-8)})
keep_head(body.tube("knuckle", [(-0.085, 0.196, -0.281), (0.085, 0.196, -0.281)], [0.013, 0.013], 10), STEEL)

# One repair: a plate brazed over a hole in the left side of the barrel, with a fat uneven seam.
PATCH_AT, PATCH_HALF = (math.radians(143), -0.150), (0.36, 0.070)


def on_drum(a, y, up=0.0):
    r = DRUM_R + up - 0.012 * float(ramp(np.array([-y]), 0.165, 0.215)[0])
    return v3((r * math.cos(a), y, r * math.sin(a)))


keep_head(slab(lambda u, v: on_drum(PATCH_AT[0] + (u * 2 - 1) * PATCH_HALF[0], PATCH_AT[1] + (v * 2 - 1) * PATCH_HALF[1], 0.003), 9, 5, 0.014), REPAIR)
bead = []
dice = np.random.default_rng(5)
for i in range(60):
    t = i / 60 * 4
    k, f = int(t), (t - int(t)) * 2 - 1
    u, v = [(f, -1), (1, f), (-f, 1), (-1, -f)][k]
    bead.append(on_drum(PATCH_AT[0] + u * (PATCH_HALF[0] + 0.012), PATCH_AT[1] + v * (PATCH_HALF[1] + 0.003), 0.003))
seam = body.tube("bead", bead + bead[:1], np.append(dice.uniform(0.0062, 0.0100, 60), 0.008), 7)
keep_head(seam, WELD)
say("head")

# ---------------------------------------------------------------- the neck and the body

NECK_R = 0.112
keep(gear, body.lathe("neck", (0, 0.0, -0.075), (0, 0, 1), rows([(NECK_R + 0.020, 0.0), (NECK_R, 0.022), (NECK_R, 0.190), (NECK_R - 0.012, 0.200), (0.050, 0.200)], 0.03), 40), {"neck": 1.0}, ENAMEL)
keep(gear, body.lathe("pivot", (0, 0.0, 0.105), (0, 0, 1), [(0.092, 0.0), (0.092, 0.050), (0.0, 0.050)], 28), {"neck": 1.0}, DARK)

CHEST = {"spine_02": 1.0}
CHEST_R = 0.196
chest = body.lathe("chest", (0, -0.005, 0), (0, 0, 1), rows([(0.090, -0.030), (0.135, -0.036), (0.172, -0.054), (CHEST_R - 0.004, -0.085), (CHEST_R, -0.112), (CHEST_R, -0.262), (CHEST_R - 0.012, -0.274), (0.120, -0.276)], 0.028), 48)
p = clay.points(chest.data)
way = p * v3((1, 1, 0))
p -= way / np.maximum(length(way), 1e-5)[:, None] * (near(p, (0.15, 0.12, -0.21), 0.075, 0.9) * 0.010 + near(p, (-0.13, -0.15, -0.20), 0.08, 0.9) * 0.009)[:, None]
put(chest.data, p)
keep(gear, chest, CHEST, ENAMEL)
keep(gear, body.lathe("belt", (0, -0.005, 0), (0, 0, 1), [(CHEST_R - 0.006, -0.262), (CHEST_R + 0.012, -0.259), (CHEST_R + 0.014, -0.253), (CHEST_R + 0.014, -0.224), (CHEST_R + 0.012, -0.218), (CHEST_R - 0.006, -0.215)], 48), CHEST, STEEL)
for k in range(12):
    a = math.tau * (k + 0.5) / 12
    keep(gear, bolt(((CHEST_R + 0.013) * math.cos(a), (CHEST_R + 0.013) * math.sin(a) - 0.005, -0.2385), (math.cos(a), math.sin(a), 0), 0.0105, 0.008), CHEST, STEEL)
# a round lid in front with one handle, a square hatch behind
front = lambda x, z, up=0.0: v3((x, math.sqrt((CHEST_R + up) ** 2 - x * x) - 0.005, z))
keep(gear, body.lathe("lid", (0, CHEST_R - 0.022, -0.148), AHEAD, [(0.066, 0.0), (0.066, 0.022), (0.060, 0.030), (0.046, 0.031), (0.042, 0.025), (0.0, 0.028)], 30), CHEST, GREEN)
keep(gear, body.tube("handle", [(-0.028, 0.196, -0.148), (-0.024, 0.216, -0.148), (0.024, 0.216, -0.148), (0.028, 0.196, -0.148)], [0.008] * 4, 8), CHEST, STEEL)
keep(gear, slab(lambda u, v: front((u * 2 - 1) * 0.082, -0.196 + 0.106 * v, 0.004) * v3((1, -1, 1)) + v3((0, -0.010, 0)), 7, 5, 0.014), CHEST, STEEL)
bellows = [(0.150, -0.268)]
for i in range(4):
    z = -0.276 - i * 0.021
    bellows += [(0.142, z), (0.166, z - 0.0105)]
bellows += [(0.142, -0.360)]
ob = body.lathe("bellows", (0, 0, 0), (0, 0, 1), bellows, 32)
t = ramp(clay.points(ob.data)[:, 2], -0.355, -0.270)
keep(gear, ob, {"pelvis": 1 - t, "spine_02": t}, RUBBER)
HIP = {"pelvis": 1.0}
keep(gear, body.lathe("hips", (0, 0.0, 0), (0, 0, 1), [(0.130, -0.348), (0.172, -0.352), (0.182, -0.362), (0.182, -0.420), (0.160, -0.446), (0.0, -0.452)], 40), HIP, STEEL)

for s, side in ((1, ".R"), (-1, ".L")):
    m = v3((s, 1, 1))
    upper, lower, hand = {"upper_arm" + side: 1.0}, {"lower_arm" + side: 1.0}, {"hand" + side: 1.0}
    a, b, c = AT["upper_arm.R"], AT["lower_arm.R"], AT["hand.R"]
    # the shoulder: a pale cap over a dark joint
    out = v3((0.86, 0.06, 0.34))
    keep(gear, body.lathe("cap", (a - out * 0.020) * m, out * m, rows([(0.082, -0.030), (0.084, 0.0), (0.078, 0.030), (0.058, 0.054), (0.030, 0.068), (0.0, 0.071)], 0.02), 30), upper, ENAMEL)
    keep(gear, body.tube("bone", [a * m, (a + (b - a) * 0.5) * m, b * m], [0.050, 0.044, 0.048], 16), upper, DARK)
    keep(gear, body.lathe("elbow", (b - v3((0.046, 0.0, 0.0))) * m, v3((1, -0.45, -0.2)) * m, [(0.0, -0.012), (0.054, -0.012), (0.060, -0.004), (0.060, 0.086), (0.054, 0.094), (0.0, 0.094)], 24), lower, STEEL)
    # the forearm widens to a gauntlet with one green band
    w = (c - b) / np.linalg.norm(c - b)
    ln = float(np.linalg.norm(c - b))
    keep(gear, body.lathe("forearm", b * m, w * m, rows([(0.0, 0.012), (0.052, 0.014), (0.056, 0.030), (0.074, ln * 0.80), (0.076, ln * 0.92), (0.070, ln * 0.96), (0.040, ln * 0.96)], 0.03), 30), lower, ENAMEL)
    keep(gear, body.lathe("band", b * m, w * m, [(0.068, ln * 0.60), (0.076, ln * 0.605), (0.080, ln * 0.735), (0.070, ln * 0.74)], 30), lower, GREEN)
    keep(gear, body.tube("wrist", [(c - w * 0.03) * m, (c + w * 0.028) * m], [0.040, 0.036], 16), hand, DARK)
    # thighs, shins and boots, drawn as they sit
    keep(gear, body.tube("thigh", [v3((0.095, 0.03, -0.392)) * m, v3((0.135, 0.235, -0.385)) * m], [0.062, 0.056], 16), HIP, DARK)
    keep(gear, body.lathe("knee", v3((0.072, 0.245, -0.385)) * m, v3((1, 0, 0)) * m, [(0.0, 0.0), (0.060, 0.0), (0.068, 0.008), (0.068, 0.118), (0.060, 0.126), (0.0, 0.126)], 26), HIP, STEEL)
    keep(gear, body.tube("shin", [v3((0.135, 0.250, -0.385)) * m, v3((0.135, 0.275, -0.495)) * m], [0.046, 0.050], 14), HIP, DARK)
    boot = Clay(False).add(block(v3((0.137, 0.315, -0.522)) * m, (0.064, 0.112, 0.034), 0.026)).add(block(v3((0.137, 0.262, -0.492)) * m, (0.058, 0.058, 0.040), 0.024), 0.02)
    keep(gear, boot.mesh("boot", v3((-0.24, 0.17, -0.58)), v3((0.24, 0.46, -0.42)), 0.005, 380), HIP, ENAMEL)

# Three thick jointed fingers and a thumb round each lever, a pale plate on the back of the hand.
hands = Clay().add(egg((0.330, 0.404, 0.052), (0.044, 0.040, 0.046)))
hands.add(limb((0.331, 0.366, 0.012), (0.328, 0.392, 0.044), 0.044, 0.042), 0.02)
for i, z in enumerate((0.022, 0.057, 0.092)):
    k = (i - 1) * 0.004
    for a, b in (((0.356, 0.418 + k, z), (0.351, 0.450 + k, z - 0.003)), ((0.343, 0.464 + k, z - 0.004), (0.318, 0.471 + k, z - 0.007)), ((0.302, 0.462 + k, z - 0.008), (0.291, 0.444, z - 0.009))):
        hands.add(limb(a, b, 0.0170, 0.0165), 0.003, "curl")
for a, b in (((0.306, 0.392, 0.084), (0.291, 0.412, 0.108)), ((0.291, 0.426, 0.118), (0.301, 0.450, 0.122))):
    hands.add(limb(a, b, 0.0185, 0.0165), 0.003, "curl")
ob = hands.mesh("hands", (-0.42, 0.29, -0.06), (0.42, 0.52, 0.17), 0.0030, 2600)
p = clay.points(ob.data)
curl = np.round(hands.share(p, "curl", 0.006))
keep(gear, ob, {"hand.R": (1 - curl) * (p[:, 0] > 0), "curl.R": curl * (p[:, 0] > 0), "hand.L": (1 - curl) * (p[:, 0] < 0), "curl.L": curl * (p[:, 0] < 0)}, STEEL)
for s, side in ((1, ".R"), (-1, ".L")):
    plate = Clay(False).add(block(v3((s * 0.372, 0.396, 0.058)), (0.013, 0.036, 0.046), 0.011, rot(z=s * 12)))
    keep(gear, plate.mesh("plate", v3((-0.42, 0.33, -0.01)), v3((0.42, 0.46, 0.13)), 0.0035, 160), {"hand" + side: 1.0}, ENAMEL)
say("body")

# ---------------------------------------------------------------- the scarf, knitted by hand


def knitted(line, radii, flat, weights, start=0.0, sides=18, moves=None):
    """A soft tube that knows how far along and how far round every point lies, for the stitches."""
    ob = body.tube("scarf", line, radii, sides, flat=flat)
    gaps = np.append(0.0, np.cumsum(np.linalg.norm(np.diff(np.array(line, F), axis=0), axis=1)))
    ways = np.gradient(np.array(line, F), axis=0)
    ways /= length(ways)[:, None]
    a = np.arange(sides) * math.tau / sides
    n = len(line)
    for key, value in (("run", np.repeat(gaps + start, sides)), ("round_c", np.tile(np.cos(a), n)), ("round_s", np.tile(np.sin(a), n))):
        ob.data.attributes.new(key, "FLOAT", "POINT").data.foreach_set("value", value.astype(F))
    ob.data.attributes.new("way", "FLOAT_VECTOR", "POINT").data.foreach_set("vector", np.repeat(ways, sides, 0).astype(F).ravel())
    return keep(fur, ob, weights, 1, moves(clay.points(ob.data)) if moves else None)


loop = []
for k in range(45):  # one and a quarter turns, the second lap riding on the first
    a = math.radians(-120 + 450 * k / 44)
    lap = k / 44
    loop.append((math.sin(a) * (0.146 + 0.016 * lap), math.cos(a) * (0.144 + 0.016 * lap) + 0.004, -0.026 + 0.034 * lap + 0.014 * math.sin(a * 1.0 + 0.6)))
r = 0.047 + 0.006 * np.sin(np.arange(45) * 0.9)
r[:2], r[-2:] = (0.030, 0.042), (0.044, 0.034)
knitted(loop, r, 1.05, {"spine_02": 0.7, "neck": 0.3})
ENDS = [([(-0.085, -0.145, 0.010), (-0.125, -0.215, -0.020), (-0.165, -0.262, -0.110), (-0.205, -0.285, -0.215), (-0.250, -0.290, -0.315)], (0.046, 0.056, 0.068, 0.076, 0.080)),
        ([(-0.030, -0.150, -0.005), (-0.035, -0.215, -0.040), (-0.048, -0.248, -0.120), (-0.066, -0.262, -0.200)], (0.042, 0.052, 0.062, 0.068))]


def blown(p, root):
    """When it is fast both tails lie up over the shoulders toward whoever rides behind; in a turn they swing to one side."""
    far = ramp(length(p - root), 0.02, 0.34)
    long = root[0] < -0.05
    up = body.turn_about(p, root, (1, 0, 0), -122 if long else -104, far ** 0.6)
    return {"tails_fly": up + body.turn_about(p + up, root, (0, 1, 0), -8 if long else 38, far), "tails_swing": body.turn_about(p, root, (0, 1, 0), 44, far)}


for spots, wide in ENDS:
    line = body.curve(spots, 6)
    t = np.linspace(0, 1, len(line))
    k = np.repeat(ramp(t, 0.15, 0.95), 18)
    knitted(line, np.interp(t, np.linspace(0, 1, len(wide)), wide), 0.30, {"spine_02": 1 - k, "tail.01": k * 0.6, "tail.02": k * 0.4}, start=1.5 - 0.013 * len(line), moves=lambda p, root=line[0]: blown(p, root))
    side = np.cross(line[-1] - line[-2], (0, -1, 0))
    side = side / np.linalg.norm(side)
    down = (line[-1] - line[-3]) / np.linalg.norm(line[-1] - line[-3])
    for j in np.linspace(-0.82, 0.82, 6):
        root = line[-1] + side * j * wide[-1] - down * 0.008
        fringe = [root + down * 0.055 * q + side * 0.010 * j * q for q in (0, 0.35, 0.7, 1.0)]
        knitted(fringe, [0.0085, 0.0105, 0.0110, 0.0060], 1.0, {"tail.01": 0.6, "tail.02": 0.4}, start=3.0, sides=6, moves=lambda p, root=line[0]: blown(p, root))
say("scarf")

# ---------------------------------------------------------------- joining, light, paint

FUR, GEAR, EYES, GLOW = body.join(fur, "FurBase"), body.join(gear, "Gear"), body.join(eyes, "Eyes"), body.join(glow, "Glow")
for ob in (FUR, EYES, GLOW):
    ob.data.shade_smooth()
body.smooth(GEAR, 34)
size = GEAR.data.attributes.new("big", "FLOAT", "FACE")
part = np.empty(len(GEAR.data.polygons), np.int32)
GEAR.data.attributes["part"].data.foreach_get("value", part)
size.data.foreach_set("value", np.where(np.isin(part, (RUBBER, PIT)), 0.5, 1.0).astype(F))
body.unwrap(GEAR, 0.002, 60, "big")
body.unwrap(FUR, 0.004, 75)
body.unwrap(GLOW, 0.004, 75)
say("unwrapped")

fp, fn = clay.points(FUR.data), clay.normals(FUR.data)
gp, gn = clay.points(GEAR.data), clay.normals(GEAR.data)
fur_ao, gear_ao = clay.shade([FUR, GEAR], fp, fn, 28, 0.16), clay.shade([FUR, GEAR], gp, gn, 28, 0.16)
say("light")


def read(ob, name, width=1):
    a = np.zeros(len(ob.data.vertices) * width, F)
    ob.data.attributes[name].data.foreach_get("vector" if width == 3 else "value", a)
    return a.reshape(-1, 3) if width == 3 else a


sheet = bake.Sheet(FUR, SIZE, "part")
p, n = sheet.p, sheet.n
run_, way_, ao = sheet.vertex(read(FUR, "run")), sheet.vertex(read(FUR, "way", 3)), sheet.vertex(fur_ao)
turn = np.arctan2(sheet.vertex(read(FUR, "round_s")), sheet.vertex(read(FUR, "round_c"))) / math.tau + 0.5
WALES, COURSE = 13, 0.0155
wale = np.mod(turn * WALES, 1.0) * 2 - 1  # -1..1 over one column of stitches
course = np.mod(run_ / COURSE + np.abs(wale) * 0.75, 1.0)  # each stitch is a V
loop_ = np.sqrt(np.clip(1 - np.abs(wale) ** 3, 0, 1)) * np.sin(course * math.pi) ** 0.6
fringe = run_ > 2.5
loop_ = np.where(fringe, 0.7, loop_)
MOSS, SHADE, PALE = srgb("587f42"), srgb("26401f"), srgb("e6dfc4")
col = lay(np.tile(SHADE, (len(p), 1)).astype(F), MOSS, 0.25 + 0.75 * loop_)
col = lay(col, srgb("86a562"), ramp(noise(p, 0.05), 0.55, 0.85) * 0.35 * loop_)
stripe = ((run_ > 1.395) & (run_ < 1.425)) | ((run_ > 1.442) & (run_ < 1.472))
col = np.where(stripe[:, None], lay(np.tile(PALE * 0.45, (len(p), 1)).astype(F), PALE, 0.2 + 0.8 * loop_), col)
col *= (0.92 + 0.16 * noise(p, 0.006))[:, None] * (0.70 + 0.30 * ao)[:, None]
hair = np.where(fringe, 0.0075, 0.0025 + 0.0085 * loop_)
side = np.cross(n, way_)
comb = way_ + side * (np.sign(wale) * 0.75)[:, None] + (noise(p, 0.007) - 0.5)[:, None] * side
comb -= n * np.einsum("ij,ij->i", comb, n)[:, None]
comb = comb / np.maximum(length(comb), 1e-6)[:, None] * 0.45
flow = np.stack([np.einsum("ij,ij->i", comb, sheet.t) * 0.5 + 0.5, np.einsum("ij,ij->i", comb, sheet.b) * 0.5 + 0.5, np.clip(hair / 0.064, 0, 1), ao], 1)
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bake.save(sheet.image(col), STEM + "_fur_c.png", True)
bake.save(sheet.image(flow, 0.5), STEM + "_fur_f.png")
say("scarf painted")

sheet = bake.Sheet(GEAR, SIZE * 2, "part")
p, n = sheet.p, sheet.n
ao = sheet.vertex(gear_ao)
me = GEAR.data
bend, cnt = np.zeros(len(me.vertices), F), np.zeros(len(me.vertices), F)
ed = np.empty(len(me.edges) * 2, np.int32)
me.edges.foreach_get("vertices", ed)
ed = ed.reshape(-1, 2)
gap = gp[ed[:, 1]] - gp[ed[:, 0]]
gap /= np.maximum(length(gap), 1e-5)[:, None]
np.add.at(bend, ed[:, 0], -np.einsum("ij,ij->i", gap, gn[ed[:, 0]]))
np.add.at(bend, ed[:, 1], np.einsum("ij,ij->i", gap, gn[ed[:, 1]]))
np.add.at(cnt, ed.ravel(), 1)
edge = np.clip(sheet.vertex(bend / np.maximum(cnt, 1)) * 2.2, 0, 1)
S = lambda *ks: np.isin(sheet.tag, ks)


def grey(name, metres):
    g = bake.lay_scan(name, "Diffuse", p, n, metres).mean(1)
    return g / max(float(g.mean()), 1e-4)


scratch = grey("metal_plate_02", 0.42)
grime = noise(p, 0.050) * 0.55 + noise(p, 0.016) * 0.45
fleck = noise(p, 0.011) * 0.50 + noise(p, 0.0045) * 0.32 + noise(p, 0.028) * 0.18
runs = noise(p * v3((1, 1, 0.10)), 0.0085) * 0.6 + noise(p * v3((1, 1, 0.16)), 0.022) * 0.4  # what rain and oil leave on an upright side

# Where the enamel is gone: along edges, in a few flakes on open sides, and round the dents.
q = (p - AT["head"]) * HEAD_SIZE + AT["head"] - HEAD_AT
q = q @ HEAD_TURN  # back in the space the head was drawn in
is_head = p[:, 2] > 0.155
hurt = np.maximum.reduce([near(q, at, r, 0.9) for at, r in (((-0.17, -0.10, 0.20), 0.11), ((0.24, 0.02, 0.10), 0.08), ((0.10, -0.23, -0.17), 0.09))]) * is_head
wear = edge * 0.62 + (fleck - 0.5) * 1.05 + hurt * 0.20 + (grime - 0.5) * 0.25
chip = ramp(wear, 0.46, 0.50)
primer = ramp(wear, 0.40, 0.44) * (1 - chip)
soot = np.clip(ramp(ao, 0.72, 0.30) * 0.75 + ramp(runs, 0.56, 0.76) * 0.30 * ramp(np.abs(n[:, 2]), 0.95, 0.6) + ramp(grime, 0.60, 0.85) * 0.20, 0, 0.88)
OIL, BARE, UNDER, RUST = srgb("2b2620"), srgb("8f8d86"), srgb("4a4038"), srgb("5a3a26")

col, rgh, met = np.zeros_like(p), np.full(len(p), 0.6, F), np.zeros(len(p), F)


def enamel(k, colour, faded):
    c = np.outer(0.94 + 0.12 * grime, srgb(colour))
    c = lay(c, srgb(faded), ramp(n[:, 2], 0.2, 0.95) * 0.25 + ramp(noise(p, 0.09), 0.5, 0.8) * 0.20)
    c = lay(c, OIL, soot * 0.62)
    c = lay(c, UNDER, primer)
    c = lay(c, lay(np.outer(np.clip(scratch, 0.6, 1.5), BARE), RUST, ramp(grime, 0.50, 0.70) * 0.65), chip)
    col[k] = c[k]
    rgh[k] = np.clip(0.30 + 0.25 * grime + 0.30 * soot + primer * 0.25 + chip * 0.10, 0.2, 1)[k]
    met[k] = (chip * 0.75)[k]


enamel(S(ENAMEL), "e4ece6", "f2f1e6")
enamel(S(GREEN), "1f5b45", "3f7a5e")
enamel(S(EDGE), "4fa874", "78c096")  # lighter: it has to show against the dark wall


def metal(k, colour, bright, tarnish, dark, base, shine):
    c = np.outer(np.clip(0.55 + 0.45 * scratch, 0.5, 1.5) * (0.80 + 0.40 * grime), srgb(colour))
    c = lay(c, srgb(tarnish), ramp(grime + (fleck - 0.5) * 0.5, 0.52, 0.80) * dark)
    c = lay(c, OIL, soot * 0.75)
    c = lay(c, srgb(bright), np.clip(edge * 1.1 + (fleck - 0.5) * 0.8, 0, 1) * edge ** 0.5 * 0.85)
    col[k] = c[k]
    rgh[k] = np.clip(base + 0.30 * grime + soot * 0.35 - edge * shine, 0.18, 1)[k]
    met[k] = np.clip(0.92 - soot * 0.55 - ramp(grime, 0.55, 0.8) * dark * 0.4, 0, 1)[k]


metal(S(STEEL), "77787a", "d5d4cf", "5b4433", 0.55, 0.34, 0.16)
metal(S(DARK), "3c3e42", "a5a6a6", "33291f", 0.50, 0.36, 0.14)
metal(S(BLADE), "9a9c9b", "e2e1dc", "6b5a4a", 0.45, 0.34, 0.12)
metal(S(REPAIR), "8d8c88", "d9d6cc", "6d4f38", 0.75, 0.42, 0.10)
metal(S(WELD), "84796a", "cfc6b2", "3e2f24", 0.70, 0.40, 0.15)
k = S(RUBBER)
col[k], rgh[k] = np.outer(0.7 + 0.6 * grime, srgb("2a2927"))[k], 0.82
k = S(PIT)
col[k], rgh[k] = srgb("0d0f10"), 0.8


def stencil(text, x, z, wide, tall):
    """Digits cut in seven bars with bridges between them, as from a tin plate. x runs to the reader's right."""
    BARS = {"0": "abcdef", "1": "bc", "2": "abged", "3": "abgcd", "4": "fgbc", "5": "afgcd", "6": "afgedc", "7": "abc", "8": "abcdefg", "9": "abcdfg"}
    ink, thick = np.zeros(len(x), F), wide * 0.27
    for i, ch in enumerate(text):
        u = x - (i - (len(text) - 1) / 2) * wide * 1.42
        for bar in BARS[ch]:
            if bar in "agd":
                cu, cz, hu, hz = 0, {"a": tall / 2 - thick / 2, "g": 0, "d": -tall / 2 + thick / 2}[bar], wide / 2 - thick * 1.12, thick / 2
            else:
                cu, cz, hu, hz = (wide / 2 - thick / 2) * (1 if bar in "bc" else -1), tall / 4 * (1 if bar in "bf" else -1), thick / 2, tall / 4 - thick * 0.22
            away = np.maximum(np.abs(u - cu) - hu, np.abs(z - cz) - hz)
            ink = np.maximum(ink, ramp(away, 0.0007, -0.0007))
    return ink


# The number on its neck. The scarf covers the lower part of it.
round_neck = (length(p * v3((1, 1, 0))) < NECK_R + 0.004) & (p[:, 2] > -0.06) & (p[:, 2] < 0.12) & S(ENAMEL)
if round_neck.any():
    ink = np.zeros(len(p), F)
    for middle in (-78.0, 62.0):  # degrees round the neck: 0 is its right side, 90 ahead
        a = np.degrees(np.arctan2(p[:, 1], p[:, 0])) - middle
        a = (a + 180) % 360 - 180
        ink = np.maximum(ink, stencil("317", np.radians(a) * NECK_R, p[:, 2] - 0.062, 0.040, 0.074))
    ink *= round_neck * (1 - chip) * np.clip(1.25 - ramp(fleck, 0.55, 0.75) * 0.7, 0, 1)
    col = lay(col, srgb("26292c"), ink * 0.92)
# The brows rest on the lip: without a shadow where they touch, the plates seem to float.
brow = is_head & (np.abs(q[:, 0]) < 0.27) & (q[:, 1] > 0.09)
under = np.where(S(STEEL), ramp(q[:, 2], 0.185, 0.250), 0) + np.where(S(GREEN), ramp((n @ HEAD_TURN)[:, 2], 0.1, -0.4) * ramp(q[:, 1], 0.330, 0.215), 0)
col *= (1 - 0.72 * brow * under)[:, None]
col *= np.where(brow & S(DARK), 0.40, 1.0)[:, None]  # their hinges: so small that the worn edge would make them all bright
# Slats across the louvre at the back.
slats = is_head & S(DARK) & (q[:, 1] < REAR + 0.03) & (np.abs(q[:, 0]) < 0.03)
col *= np.where(slats, 0.45 + 0.55 * ramp(np.abs(np.mod(q[:, 2] / 0.030, 1.0) - 0.5), 0.10, 0.22), 1.0)[:, None]
col *= (0.50 + 0.50 * ao)[:, None]


def height(at, m):
    tag = sheet.tag
    h = np.zeros(len(at), F)
    k = np.isin(tag, (ENAMEL, GREEN, EDGE))
    # enamel is a thick skin: where it broke off there is a step down
    fl = noise(at[k], 0.011) * 0.50 + noise(at[k], 0.0045) * 0.32 + noise(at[k], 0.028) * 0.18
    gr = noise(at[k], 0.050) * 0.55 + noise(at[k], 0.016) * 0.45
    h[k] += ramp(edge[k] * 0.62 + (fl - 0.5) * 1.05 + hurt[k] * 0.20 + (gr - 0.5) * 0.25, 0.52, 0.42) * 0.0009 + noise(at[k], 0.030) * 0.0009
    k = np.isin(tag, (STEEL, DARK, BLADE, REPAIR))
    h[k] += noise(at[k], 0.009) * 0.0005 + noise(at[k], 0.024) * 0.0008
    k = tag == WELD
    h[k] += noise(at[k], 0.0055) * 0.0022
    return h


bake.save(sheet.image(col), STEM + "_gear_c.png", True)
bake.save(sheet.image(np.stack([ao, rgh, met], 1), 1.0), STEM + "_gear_m.png")
bake.save(sheet.image(sheet.bend(height), 0.5), STEM + "_gear_n.png")
say("metal painted")

# ---------------------------------------------------------------- one pilot, four surfaces

for ob, name in ((FUR, "fur"), (GEAR, "gear"), (EYES, "eye"), (GLOW, "glow")):
    body.slot(ob, name)
    ob.data.uv_layers.active.name = "UVMap"
PILOT = body.join([GEAR, FUR, EYES, GLOW], "Pilot")
co = clay.points(PILOT.data)
PILOT.shape_key_add(name="Basis")
for k in FACES:
    d = read(PILOT, "m_" + k, 3)
    key = PILOT.shape_key_add(name=k)
    key.data.foreach_set("co", (co + d).ravel())
    key.value = 0.0  # Blender switches a new one on, and the file would keep that
for a in list(PILOT.data.attributes):
    if a.name.startswith("m_") or a.name in ("part", "big", "run", "round_c", "round_s", "way"):
        PILOT.data.attributes.remove(a)
RIG.finish(PILOT)
RIG.enlarge("head", HEAD_SIZE)
body.export(OUT)
say("done")
