"""The Dig pit burro (ambient life record, ambient_kinds.gd "pit_burro").

The miners left, their burros stayed. A small donkey: a level back and a round belly, a deep neck with a short upright
mane, a long head with a pale muzzle and pale rings round the eyes, ears nearly as long as the head, the dark cross every
donkey wears on its back and shoulders, slim legs with thick knees and small dark hooves, a thin tail with a brush. 1.30 m
to the ear tips, facing Godot -Z, origin on the ground.

Bones: root, body, neck, head, ear_l / ear_r, tail, brush, and for each leg three (leg_fl, shin_fl, hoof_fl, ...).
Clips: idle (3 s: rests one hind hoof on its tip, ears turn one by one, tail swishes), move (1 s, one stride of 0.9 m: a walk
on four beats, every hoof lands by itself and stays where it landed), react (2 s: ears back, rump up with the hind
legs folded, kicks out behind, comes down and stands braced; the hold from 0.8 s only breathes).

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/ambient/pit_burro.py -- [--out FILE] [--stills DIR]
"""
from pathlib import Path
import math
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bmesh
from mathutils import Matrix, Vector
from _life import Critter, _B, tracks

life = Critter("pit_burro")

# The barrel with its hanging belly, the shoulder, the round rump.
life.tube("body", "body", [(0, 0.735, -0.300), (0, 0.720, -0.190), (0, 0.700, -0.020), (0, 0.705, 0.150), (0, 0.735, 0.290), (0, 0.735, 0.360)],
          [0.120, 0.165, 0.187, 0.186, 0.162, 0.110], sides=12, subsurf=1, cap=0.6)
life.ellipsoid("body", "cream", (0, 0.590, 0.020), (0.130, 0.090, 0.220), subsurf=0, u=12, v=8)
for s in (-1, 1):
    life.ellipsoid("body", "body", (0.085 * s, 0.655, -0.215), (0.082, 0.150, 0.105), rot=(12, 0, 0), subsurf=0, u=12, v=8)
    life.ellipsoid("body", "body", (0.085 * s, 0.680, 0.265), (0.092, 0.160, 0.130), rot=(-12, 0, 0), subsurf=0, u=12, v=8)
    life.tube("body", "mane", [(0.010 * s, 0.888, -0.205), (0.085 * s, 0.862, -0.208), (0.146 * s, 0.790, -0.212), (0.166 * s, 0.690, -0.216)],
              [0.020, 0.021, 0.019, 0.008], sides=6, subsurf=0)
life.tube("body", "mane", [(0, 0.878, -0.270), (0, 0.880, -0.150), (0, 0.880, 0.000), (0, 0.884, 0.150), (0, 0.880, 0.290), (0, 0.835, 0.385)],
          [0.018, 0.019, 0.018, 0.018, 0.018, 0.012], sides=6, subsurf=0)

life.tube("neck", "body", [(0, 0.735, -0.230), (0, 0.800, -0.310), (0, 0.905, -0.385), (0, 1.000, -0.435)], [0.130, 0.122, 0.092, 0.078], sides=14, subsurf=0, cap=0.6)
life.ellipsoid("neck", "body_light", (0, 0.800, -0.390), (0.062, 0.110, 0.045), rot=(-32, 0, 0), subsurf=0, u=12, v=8)
for i in range(8):
    f = i / 7.0
    life.ellipsoid("neck", "mane", (0, 0.905 + 0.165 * f, -0.245 - 0.150 * f), (0.019, 0.050, 0.030), rot=(28, 0, 0), subsurf=0, u=6, v=5)

# The long head: skull, cheek, bridge, muzzle.
life.ellipsoid("head", "body", (0, 1.000, -0.468), (0.080, 0.078, 0.090), subsurf=0, u=14, v=10)
life.tube("head", "body", [(0, 1.000, -0.480), (0, 0.945, -0.560), (0, 0.885, -0.645)], [0.076, 0.066, 0.053], sides=12, subsurf=0, cap=0.5)
life.ellipsoid("head", "cream", (0, 0.862, -0.672), (0.057, 0.052, 0.062), rot=(35, 0, 0), subsurf=0, u=14, v=10)
life.ellipsoid("head", "mane", (0, 1.080, -0.465), (0.030, 0.026, 0.046), rot=(25, 0, 0), subsurf=0, u=8, v=6)
for s in (-1, 1):
    life.ellipsoid("head", "cream", (0.057 * s, 0.988, -0.524), (0.020, 0.030, 0.032), rot=(35, 0, 0), subsurf=0, u=10, v=8)
    life.ellipsoid("head", "eye", (0.067 * s, 0.987, -0.528), (0.014, 0.019, 0.021), subsurf=0, u=10, v=8)
    life.ellipsoid("head", "eye", (0.026 * s, 0.868, -0.727), (0.009, 0.013, 0.008), subsurf=0)

# Hero hook: single-mesh sculpted rabbit-long cupped donkey ears with flush recessed cream hollows & clean dark tips
# (zero ear-tip clipping blotches and zero protruding white inner-ear fins!)
for s, bone in ((-1, "ear_l"), (1, "ear_r")):
    ep = life.part(bone)
    a = Vector((0.052 * s, 1.030, -0.440))
    b = Vector((0.128 * s, 1.245, -0.405))
    d = b - a
    half = d.length * 0.5
    aim = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
    xf = _B @ Matrix.Translation((a + b) * 0.5) @ aim
    with ep.region(bevel=0, subsurf=0, detail=1):
        r = bmesh.ops.create_uvsphere(ep.bm, u_segments=12, v_segments=8, radius=1.0, matrix=Matrix.Identity(4))
        local_pos = {}
        for v in r["verts"]:
            lx, ly, lz = v.co.x, v.co.y, v.co.z
            local_pos[v] = (lx, ly, lz)
            t = 0.5 * (lz + 1.0)  # 0 at base, 1 at tip
            rad = 0.058 * (0.72 + 1.5 * t * (1.0 - t)) * (1.0 - 0.25 * t)
            # Local +Y maps near Godot -Z (front of ear); gently recess the front cupped face inward!
            cup = 0.0
            if ly > 0.0 and -0.65 < lz < 0.55:
                cup = -0.012 * (1.0 - lx * lx) * (1.0 - ((lz + 0.05) / 0.65) ** 2)
            v.co = Vector((lx * rad * 0.88, ly * rad * 0.44 + cup, lz * (half + 0.052)))
        ep.bm.verts.index_update()
        ep.bm.faces.index_update()
        faces = sorted({f for v in r["verts"] for f in v.link_faces}, key=lambda f: f.index)
        bmesh.ops.transform(ep.bm, matrix=xf, verts=r["verts"])
        bmesh.ops.recalc_face_normals(ep.bm, faces=faces)
        body_f, cream_f, tip_f = [], [], []
        for f in faces:
            lz_avg = sum(local_pos[v][2] for v in f.verts) / len(f.verts)
            n = f.normal
            # In Blender coords, Godot -Z (front) is +Y!
            if lz_avg > 0.62:
                tip_f.append(f)
            elif n.y > 0.45 and -0.62 < lz_avg <= 0.58:
                cream_f.append(f)
            else:
                body_f.append(f)
        ep.paint(body_f, "critter", life.col("body"))
        ep.paint(cream_f, "critter", life.col("cream"))
        ep.paint(tip_f, "critter", life.col("hoof"))

life.tube("tail", "body_shade", [(0, 0.800, 0.380), (0, 0.720, 0.432), (0, 0.610, 0.440)], [0.026, 0.020, 0.015], sides=8, subsurf=0)
life.tube("brush", "mane", [(0, 0.620, 0.440), (0, 0.530, 0.444), (0, 0.450, 0.440), (0, 0.385, 0.436)], [0.016, 0.034, 0.030, 0.010], sides=8, subsurf=0)

# (height, z) of hip or shoulder, knee or hock, ankle
FRONT = [(0.620, -0.215), (0.350, -0.235), (0.085, -0.215)]
HIND = [(0.640, 0.250), (0.380, 0.335), (0.085, 0.290)]
LEGS = {"fl": (-0.092, FRONT), "fr": (0.092, FRONT), "bl": (-0.095, HIND), "br": (0.095, HIND)}
bones = []
for leg, (x, (hip, knee, ankle)) in LEGS.items():
    fore = leg[0] == "f"
    life.capsule("leg_" + leg, "body", (x, *hip), (x, *knee), 0.066 if fore else 0.080, 0.036, subsurf=0, u=8, v=4)
    life.ellipsoid("leg_" + leg, "body_shade", (x, *knee), (0.040, 0.047, 0.043), subsurf=0, u=10, v=6)
    life.capsule("shin_" + leg, "body_light", (x, *knee), (x, *ankle), 0.032, 0.026, subsurf=0, u=8, v=4)
    life.ellipsoid("shin_" + leg, "body_shade", (x, *ankle), (0.031, 0.032, 0.033), subsurf=0, u=8, v=5)
    life.lathe("hoof_" + leg, "hoof", (x, 0.0, ankle[1] - 0.014), [(0.047, 0.001), (0.048, 0.012), (0.036, 0.062), (0.026, 0.080)], sides=10)
    bones += [("leg_" + leg, (x, *hip), "body"), ("shin_" + leg, (x, *knee), "leg_" + leg), ("hoof_" + leg, (x, *ankle), "shin_" + leg)]

PIVOT = (0.70, 0.02)
life.rig([
    ("root", (0, 0, 0), None),
    ("body", (0, *PIVOT), "root"),
    ("neck", (0, 0.780, -0.270), "body"),
    ("head", (0, 1.005, -0.440), "neck"),
    ("ear_l", (-0.050, 1.040, -0.438), "head"),
    ("ear_r", (0.050, 1.040, -0.438), "head"),
    ("tail", (0, 0.800, 0.380), "body"),
    ("brush", (0, 0.615, 0.440), "tail"),
] + bones)


def turned(v, deg):
    a = math.radians(deg)
    return (v[0] * math.cos(a) - v[1] * math.sin(a), v[0] * math.sin(a) + v[1] * math.cos(a))


def turn_of(rest, now):
    return (math.degrees(math.atan2(now[1], now[0]) - math.atan2(rest[1], rest[0])) + 180) % 360 - 180


def reach(leg, y, z, pitch, ankle, toe):
    """The three turns that put the ankle at (height, z) in the world while the body stands at y, z and pitch. toe: how far
    the hoof points down."""
    hip, knee, end = LEGS[leg][1]
    at = turned((hip[0] - PIVOT[0], hip[1] - PIVOT[1]), pitch)
    at = (at[0] + PIVOT[0] + y, at[1] + PIVOT[1] + z)
    upper, lower = (knee[0] - hip[0], knee[1] - hip[1]), (end[0] - knee[0], end[1] - knee[1])
    a, b = math.hypot(*upper), math.hypot(*lower)
    to = (ankle[0] - at[0], ankle[1] - at[1])
    far = math.hypot(*to)
    d = min(max(far, abs(a - b) + 1e-4), (a + b) * 0.9995)
    dir_ = (to[0] / far, to[1] / far)
    along = (a * a - b * b + d * d) / (2 * d)
    off = math.sqrt(max(a * a - along * along, 0.0)) * (-1 if leg[0] == "f" else 1)  # a knee bends forward, a hock back
    joint = (dir_[0] * along + dir_[1] * off, dir_[1] * along - dir_[0] * off)
    first = turn_of(upper, joint)
    second = turn_of(lower, (dir_[0] * d - joint[0], dir_[1] * d - joint[1]))
    return {"leg_" + leg: {"rot": (first - pitch, 0, 0)}, "shin_" + leg: {"rot": (second - first, 0, 0)},
            "hoof_" + leg: {"rot": (-second - toe, 0, 0)}}


def pose(y=0.0, z=0.0, pitch=0.0, neck=0.0, head=0.0, look=0.0, ears=(0.0, 0.0), out=(0.0, 0.0), tail=0.0, swish=0.0, breath=0.0, feet=None):
    """neck and head: plus lifts the nose. ears: plus lays them back; out: plus turns them outward. feet: leg -> (height
    over its own standing height, z from its own standing place, toe down); a leg not named stands."""
    pose_ = {
        "body": {"loc": (0, y, z), "rot": (pitch, 0, 0), "scale": (1 + breath, 1, 1)},
        "neck": {"rot": (neck - pitch * 0.5, look * 0.4, 0)},
        "head": {"rot": (head - pitch * 0.3, look * 0.6, 0)},
        "ear_l": {"rot": (ears[0], out[0], out[0] * 0.25)},
        "ear_r": {"rot": (ears[1], -out[1], -out[1] * 0.25)},
        "tail": {"rot": (tail, 0, swish)},
        "brush": {"rot": (tail * 0.6, 0, swish * 1.3)},
    }
    for leg, (_x, (_hip, _knee, end)) in LEGS.items():
        up, along, toe = (feet or {}).get(leg, (0.0, 0.0, 0.0))
        pose_.update(reach(leg, y, z, pitch, (end[0] + up, end[1] + along), toe))
    return pose_


REST_HOOF = {"br": (0.034, -0.045, 42)}
life.cycle("idle", 3.0, tracks([
    (0, pose(feet=REST_HOOF)), (12, pose(neck=-5, head=-3, ears=(0, 8), out=(0, 30), swish=12, breath=0.012, feet=REST_HOOF)),
    (18, pose(neck=-7, head=-4, ears=(0, 4), out=(0, 38), swish=-16, breath=0.02, feet=REST_HOOF)),
    (24, pose(neck=-7, head=-5, look=6, ears=(0, -4), out=(10, 6), swish=14, breath=0.014, feet=REST_HOOF)),
    (34, pose(neck=-3, head=2, look=16, ears=(-8, -8), swish=-6, feet=REST_HOOF)),
    (46, pose(neck=2, head=3, look=18, ears=(-10, 2), out=(24, 0), breath=0.014, feet=REST_HOOF)),
    (56, pose(neck=1, head=2, look=10, ears=(14, 0), out=(40, 0), swish=8, breath=0.02, feet=REST_HOOF)),
    (62, pose(neck=0, look=4, ears=(-4, 0), out=(6, 0), swish=-14, breath=0.012, feet=REST_HOOF)),
    (76, pose(neck=-2, head=-2, look=-6, swish=5, feet=REST_HOOF)),
]))

# One stride: the hoof stands for DUTY of it and goes back as fast as the burro goes forward.
STRIDE, DUTY, FRAMES = 0.90, 0.62, 30
BEAT = {"bl": 0.0, "fl": 0.25, "br": 0.5, "fr": 0.75}


def step(leg, f):
    p = (f - BEAT[leg]) % 1.0
    half = STRIDE * DUTY / 2
    back = 0.04 if leg[0] == "b" else 0.0
    if p < DUTY:
        off = max(0.0, (p / DUTY - 0.72) / 0.28)
        return (0.040 * off * off, -half + STRIDE * p + back, 40 * off * off)
    q = (p - DUTY) / (1 - DUTY)
    ease = q * q * (3 - 2 * q)
    lift = 0.040 * (1 - q) ** 2 + 0.095 * math.sin(math.pi * q ** 0.8)
    return (lift, half - STRIDE * DUTY * ease + back, 40 * (1 - ease) + 36 * math.sin(math.pi * q) * (1 - q))


frames = []
for i in range(FRAMES):
    f = i / FRAMES
    nod = math.cos(math.tau * 2 * (f - 0.30))
    side = math.sin(math.tau * f)
    p = pose(y=-0.036 + 0.008 * math.cos(math.tau * 2 * (f - 0.05)), pitch=0.8 * math.sin(math.tau * 2 * f), neck=-7 - 3.5 * nod, head=1 + 2.5 * nod,
             ears=(3 + 5 * math.cos(math.tau * 2 * (f - 0.40)), 3 + 5 * math.cos(math.tau * 2 * (f - 0.43))),
             swish=9 * math.sin(math.tau * (f - 0.2)), feet={leg: step(leg, f) for leg in LEGS})
    frames.append((i, p))
life.cycle("move", 1.0, tracks(frames))


def hind(up, along, toe, split=0.0):
    return {"bl": (up, along, toe), "br": (up - split, along - split * 0.6, toe)}


BRACE = dict(y=-0.060, z=0.010, pitch=-2, neck=-16, head=-10, ears=(62, 62), out=(-8, -8), tail=14, feet={"fl": (0, -0.070, 0), "fr": (0, -0.050, 0), "bl": (0, 0.045, 0), "br": (0, 0.020, 0)})
life.oneshot("react", 2.0, tracks([
    (0, pose()),
    (3, pose(y=-0.020, z=-0.030, pitch=-3, neck=6, head=4, ears=(52, 52), tail=-35)),
    (6, pose(y=0.080, z=-0.050, pitch=-21, neck=-8, head=-6, ears=(66, 66), tail=-75, feet=hind(0.300, -0.010, 60, 0.03))),
    (8, pose(y=0.105, z=-0.045, pitch=-29, neck=-12, head=-8, ears=(68, 68), tail=-85, feet=hind(0.560, 0.120, 95, 0.05))),
    (10, pose(y=0.113, z=-0.020, pitch=-33, neck=-18, head=-12, ears=(68, 68), tail=-70, feet=hind(0.860, 0.580, 115, 0.06))),
    (12, pose(y=0.104, z=-0.030, pitch=-29, neck=-10, head=-6, ears=(66, 66), tail=-60, feet=hind(0.620, 0.330, 100, 0.05))),
    (15, pose(y=0.052, z=-0.030, pitch=-16, neck=-4, head=-2, ears=(60, 60), tail=-45, feet=hind(0.220, 0.080, 45, 0.04))),
    (18, pose(**{**BRACE, "y": -0.085, "neck": -10, "tail": -5})), (24, pose(**BRACE)),
    (42, pose(**{**BRACE, "breath": 0.03, "neck": -14})), (57, pose(**BRACE)), (60, pose(**BRACE)),
]), loop_from=0.8)

life.finish()
