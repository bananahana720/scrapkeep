"""Brindle's skeleton and what he does with it.

Every bone lies along +Y at rest, so a turn is a turn about the world's own axes: pitch bows him forward, yaw turns
him to his right, roll tips him to his right, all in degrees. Paws are led by where the wrist is, where the fingers
point and where the palm looks; elbows and knees follow. A move is a list of (seconds, what changes there).
"""
import math

import bpy
import numpy as np

import body
import clay
from clay import F, rot, v3

TABLE, EDGE = 0.70, 0.89  # the desk's upper face and its front edge
W = (0.46, 0.33, 0.80)
JOINTS = {
    "root": ((0, 0, 0), None),
    "pelvis": ((0, 0, 0.62), "root"),
    "spine": ((0, -0.01, 0.74), "pelvis"),
    "chest": ((0, -0.01, 0.90), "spine"),
    "neck": ((0, -0.01, 1.09), "chest"),
    "head": ((0, 0, 1.20), "neck"),
    "jaw": ((0, 0.06, 1.225), "head"),
    "brow": ((0, 0.17, 1.41), "head"),
    "cap": ((0, -0.01, 1.50), "head"),
    "specs": ((0, 0.32, 1.32), "head"),
    "bill": ((0, EDGE, TABLE), "root"),
    "bill_roll": ((0, EDGE + 0.030, TABLE + 0.010), "root"),
    "stamp": ((0.30, 0.54, TABLE), "root"),
    "slip": ((0.09, 0.53, TABLE + 0.002), "root"),
    # The small scale on the weighing desk, where tools/blender/weigh_hut.py stands it: its beam, the sliding weight, a pebble.
    "counter": ((-0.20, 0.68, 1.24), "root"),
    "rider": ((-0.10, 0.68, 1.24), "counter"),
    "pebble": ((-0.33, 0.68, 0.982), "root"),
    # The ink pot at the front edge of the weighing desk.
    "ink": ((0.46, 0.815, 0.88), "root"),
    # His bucket of coal, where he puts it down: tools/blender/coal_bucket.py.
    "bucket": ((0, 0.56, 0), "root"),
}
for _s, _x in ((".R", 1), (".L", -1)):
    _at = lambda x, y, z, k=_x: (x * k, y, z)
    JOINTS |= {
        "ear" + _s: (_at(0.160, -0.02, 1.445), "head"),
        "shoulder" + _s: (_at(0.06, 0, 1.07), "chest"),
        "upper_arm" + _s: (_at(0.265, 0, 1.05), "shoulder" + _s),
        "lower_arm" + _s: (_at(0.46, 0.05, 0.80), "upper_arm" + _s),
        "hand" + _s: (_at(*W), "lower_arm" + _s),
        "curl" + _s: (_at(W[0], W[1] + 0.090, W[2]), "hand" + _s),
        "hold" + _s: (_at(W[0] - 0.030, W[1] + 0.140, W[2] - 0.028), "hand" + _s),
        "thigh" + _s: (_at(0.13, 0, 0.58), "pelvis"),
        "shin" + _s: (_at(0.14, 0.04, 0.33), "thigh" + _s),
        "foot" + _s: (_at(0.14, 0.01, 0.10), "shin" + _s),
    }
JOINTS["pen"] = (JOINTS["hold.R"][0], "hold.R")
for _i in (1, 2, 3):
    JOINTS["strip.%d" % _i] = (tuple(v3(JOINTS["hold.R"][0]) + v3((0, 0.120 * (_i - 1) - 0.010 * (_i > 1), 0))), "hold.R" if _i == 1 else "strip.%d" % (_i - 1))


class Own(body.Rig):
    def __init__(self):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        data = bpy.data.armatures.new("Rig")
        self.arm = bpy.data.objects.new("Rig", data)
        bpy.context.scene.collection.objects.link(self.arm)
        clay.only(self.arm)
        bpy.ops.object.mode_set(mode="EDIT")
        for name, (at, parent) in JOINTS.items():
            b = data.edit_bones.new(name)
            b.head, b.tail, b.roll = at, (at[0], at[1] + 0.05, at[2]), 0.0
            if parent:
                b.parent = data.edit_bones[parent]
        bpy.ops.object.mode_set(mode="OBJECT")
        self.at = {k: v3(at) for k, (at, _p) in JOINTS.items()}

    def act(self):
        for b in self.arm.pose.bones:
            b.rotation_mode = "QUATERNION"
        bpy.context.scene.render.fps = 30
        self.arm.animation_data_create()
        for name, (seconds, keys) in CLIPS.items():
            self._record(name, seconds, keys)

    def _record(self, name, seconds, keys):
        from mathutils import Matrix

        action = bpy.data.actions.new(name)
        self.arm.animation_data.action = action
        action.use_fake_user = True
        last = {}
        frames = round(seconds * 30)
        for f in sorted(set(range(0, frames, 2)) | {frames}):
            for k, (turn, move, size) in solve(pose_at(keys, f / 30)).items():
                b = self.arm.pose.bones[k]
                q = Matrix(turn.tolist()).to_quaternion()
                if k in last and q.dot(last[k]) < 0:
                    q.negate()
                last[k] = q
                b.rotation_quaternion, b.location, b.scale = q, move.tolist(), (size if hasattr(size, "__len__") else (size,) * 3)
                b.keyframe_insert("rotation_quaternion", frame=f)
                if k in MOVED:
                    b.keyframe_insert("location", frame=f)
                if k in SIZED:
                    b.keyframe_insert("scale", frame=f)


MOVED = {"root", "pelvis", "bucket", "bill_roll", "stamp", "slip", "specs", "brow", "rider", "pebble", "ink"}
SIZED = {"bill", "bill_roll", "slip", "strip.1", "hold.L", "pen"}


def turned(e):
    return rot(z=-e[1]) @ rot(x=-e[0]) @ rot(y=e[2])


def unit(a):
    return a / max(float(np.linalg.norm(a)), 1e-9)


def three(d, n):
    d, n = unit(d), unit(n - unit(d) * float(n @ unit(d)))
    return np.stack([d, n, np.cross(d, n)], 1)


def limb_turns(top, end, pole, rest):
    """World turns of the two bones of a limb whose top is at `top` and whose end wants to be at `end`."""
    a0, b0, c0 = rest
    l1, l2 = float(np.linalg.norm(b0 - a0)), float(np.linalg.norm(c0 - b0))
    way = end - top
    far = float(np.clip(np.linalg.norm(way), abs(l1 - l2) + 0.02, (l1 + l2) * 0.995))
    way = unit(way)
    p = unit(pole - way * float(pole @ way))
    a = (l1 * l1 - l2 * l2 + far * far) / (2 * far)
    mid = top + way * a + p * math.sqrt(max(l1 * l1 - a * a, 0))
    tip = top + way * far
    n0, n = np.cross(b0 - a0, c0 - b0), np.cross(p, way)
    return three(mid - top, n) @ three(b0 - a0, n0).T, three(tip - mid, n) @ three(c0 - b0, n0).T, mid, tip


def solve(c, place=None):
    """Channels to {bone: (own turn, own move, size)}. place: filled with where every bone ends up."""
    at = {k: v3(j[0]) for k, j in JOINTS.items()}
    turn, out = {}, {}
    place = {} if place is None else place

    def put(k, world=None, own=None, move=None, size=1.0):
        parent = JOINTS[k][1]
        up = turn[parent] if parent else np.eye(3, dtype=F)
        own = (up.T @ world) if own is None else own
        move = np.zeros(3, F) if move is None else v3(move)
        turn[k] = up @ own
        place[k] = (place[parent] + up @ (at[k] - at[parent] + move)) if parent else at[k] + move
        out[k] = (own, move, size)

    put("root", own=np.eye(3, dtype=F))
    put("pelvis", own=turned(c["hips"]), move=c["sit"])
    for k in ("spine", "chest", "neck", "head"):
        put(k, own=turned(c[k]))
    put("jaw", own=turned((c["jaw"], 0, 0)))
    put("brow", own=np.eye(3, dtype=F), move=(0, 0, c["brow"]))
    put("cap", own=turned(c["cap"]))
    put("specs", own=turned((c["specs"] * 900, 0, 0)), move=(0, c["specs"] * 0.5, -c["specs"]))
    for s, x in ((".R", 1.0), (".L", -1.0)):
        put("ear" + s, own=turned((-c["ears"], 0, x * c["ears"] * 0.3)))
        put("shoulder" + s, own=turned((0, 0, -x * c["shrug"])))
        side = "r" if x > 0 else "l"
        shoulder = place["shoulder" + s] + turn["shoulder" + s] @ (at["upper_arm" + s] - at["shoulder" + s])
        rest = (at["upper_arm" + s], at["lower_arm" + s], at["hand" + s])
        up, low, _m, _t = limb_turns(shoulder, v3(c[side + "_at"]), v3(c[side + "_pole"]) * v3((x, 1, 1)), rest)
        put("upper_arm" + s, up)
        put("lower_arm" + s, low)
        put("hand" + s, three(v3(c[side + "_point"]), v3(c[side + "_palm"])) @ three(v3((0, 1, 0)), v3((0, 0, -1))).T)
        put("curl" + s, own=turned((c[side + "_curl"], 0, 0)))
        put("hold" + s, own=np.eye(3, dtype=F), size=c["roll"] if x < 0 else 1.0)
        hip = place["pelvis"] + turn["pelvis"] @ (at["thigh" + s] - at["pelvis"])
        rest = (at["thigh" + s], at["shin" + s], at["foot" + s])
        up, low, _m, _t = limb_turns(hip, at["foot" + s] + v3((x * 0.02, c[side + "_step"][0], c["toes"] + c[side + "_step"][1])), v3((x * 0.25, 1, 0.1)), rest)
        put("thigh" + s, up)
        put("shin" + s, low)
        put("foot" + s, rot(x=-c["toes"] * 500 - c[side + "_step"][1] * 220))
    put("pen", own=np.eye(3, dtype=F), size=c["pen"])
    # The strip hangs from his claws: every joint falls a bit further, and swings after the paw.
    for i in (1, 2, 3):
        put("strip.%d" % i, own=turned((c["droop"] + c["sway"] * (i - 1), 0, 0)), size=c["strip"] if i == 1 else 1.0)
    put("bill", own=np.eye(3, dtype=F), size=(1.0 if c["bill"] > 0.01 else 0.01, 1.0 if c["bill"] > 0.01 else 0.01, max(c["bill"], 0.01)))
    down = min(c["bill"], 1.0) * (TABLE - 0.02)
    put("bill_roll", own=rot(x=-c["bill"] * 700 - c["bill_out"] * 900), move=(0, c["bill_out"], -down), size=1.0 if c["bill"] > 0.0 else 0.01)
    if c["stamp_held"] > 0.5:
        hand = turn["hand.R"]
        put("stamp", hand, move=place["hand.R"] + hand @ v3((-0.005, 0.105, -0.115)) - at["stamp"])
    else:
        put("stamp", own=np.eye(3, dtype=F))
    # The bucket hangs upright from both paws by its handle, or stands where he put it down.
    grip = sum(place["hand" + s] + turn["hand" + s] @ v3((0, 0.105, -0.045)) for s in (".R", ".L")) / 2
    place["grip"] = grip
    hang = rot(x=c["bucket_swing"])
    put("bucket", hang if c["bucket_held"] > 0.5 else np.eye(3, dtype=F), move=(grip - hang @ v3((0, 0, HANDLE)) - at["bucket"]) if c["bucket_held"] > 0.5 else None)
    put("counter", own=turned((0, 0, c["tilt"])))
    put("rider", own=np.eye(3, dtype=F), move=(c["rider"], 0, 0))
    pan = place["counter"] + turn["counter"] @ (at["pebble"] - at["counter"])
    palm = turn["hand.L"]
    held = place["hand.L"] + palm @ v3((0.012, 0.150, -0.048))
    put("pebble", rot(x=c["pebble_turn"]) if c["pebble"] < 0.01 else palm @ rot(x=c["pebble_turn"]), move=pan * (1 - c["pebble"]) + held * c["pebble"] - at["pebble"])
    put("ink", own=np.eye(3, dtype=F), move=(*c["ink"], 0))
    put("slip", own=turned((0, c["slip_yaw"], 0)), move=v3(c["slip_at"]) - at["slip"], size=max(c["slip"], 0.01))
    return out


def pose_at(keys, t):
    """Every channel eases between the keys that name it."""
    out = {}
    for name in keys[0][1]:
        own = [(k, v[name]) for k, v in keys if name in v]
        i = max(j for j, (k, _v) in enumerate(own) if k <= t + 1e-6)
        k0, v0 = own[i]
        if i + 1 == len(own):
            out[name] = v0
            continue
        k1, v1 = own[i + 1]
        if name in STEPS:
            out[name] = v0
            continue
        u = (t - k0) / (k1 - k0)
        u = u * u * (3 - 2 * u)
        out[name] = (np.asarray(v0, F) * (1 - u) + np.asarray(v1, F) * u) if hasattr(v0, "__len__") else v0 * (1 - u) + v1 * u
    return out


STEPS = {"stamp_held", "bucket_held"}
HANDLE = 0.44  # how high the bucket's handle stands over its foot
DOWN, AHEAD = (0, 0, -1), (0, 1, 0)
SEATED = {
    "sit": (0, -0.12, -0.135), "hips": (4, 0, 0), "spine": (8, 0, 0), "chest": (6, 0, 0), "neck": (0, 0, 0), "head": (4, 4, 0),
    "jaw": 0, "brow": 0, "cap": (0, 0, 0), "specs": 0.012, "ears": 0, "shrug": 0, "toes": 0,
    "r_at": (0.30, 0.435, TABLE + 0.118), "r_point": (-0.05, 1, -0.10), "r_palm": DOWN, "r_pole": (1, -0.5, -0.4), "r_curl": 38,
    "l_at": (-0.10, 0.400, TABLE + 0.052), "l_point": (0.45, 1, -0.05), "l_palm": DOWN, "l_pole": (1, -0.5, -0.4), "l_curl": 4,
    "roll": 0.01, "strip": 0.01, "pen": 0.01, "droop": 14, "sway": 0, "bill": 0, "bill_out": 0,
    "tilt": 0, "rider": 0, "pebble": 0, "pebble_turn": 0, "ink": (0, 0),
    "r_step": (0, 0), "l_step": (0, 0), "bucket_held": 0, "bucket_swing": 0,
    "stamp_held": 1, "slip": 1, "slip_at": (0.09, 0.53, TABLE + 0.002), "slip_yaw": 3,
}
PILE = (-0.24, 0.54, TABLE + 0.040)
STAND = {"sit": (0, 0.02, 0.0), "hips": (0, 0, 0), "spine": (6, 0, 0), "chest": (4, 0, 0), "neck": (0, 0, 0), "head": (-2, 0, 0), "stamp_held": 0, "specs": 0.0}
OFFER = {"r_at": (0.41, 0.56, 1.02), "r_point": (0.10, 1, 0.24), "r_palm": (-0.25, 0.35, -1), "r_curl": 34}
ROLL = {"l_at": (-0.20, 0.36, 1.00), "l_point": (0.55, 0.9, 0.05), "l_palm": (0.35, -0.1, -1), "l_curl": 46}

# At the weighing desk he stands, his left paw on the wood, one claw of the right on the sliding weight.
TOP = 0.88
SLIDE = lambda x: {"r_at": (-0.037 + x, 0.50, 1.165), "rider": x}
WEIGH = SEATED | {
    "sit": (0, 0.02, 0.0), "hips": (0, 0, 0), "spine": (9, -3, 0), "chest": (7, -5, 0), "head": (5, -10, 3), "stamp_held": 0, "specs": 0.012, "tilt": 0,
    "r_point": (-0.33, 0.94, 0.12), "r_palm": (-0.35, 0, -1), "r_curl": 18,
    "l_at": (-0.42, 0.42, TOP + 0.056), "l_point": (0.15, 1, -0.05), "l_curl": 4,
} | SLIDE(0.0)
BOOK = {"r_at": (0.27, 0.42, TOP + 0.112), "r_point": (-0.05, 1, -0.45), "r_palm": (-0.7, 0, -0.7), "r_curl": 40, "pen": 1.0}
TO_ARM = {"spine": (2, 19, 0), "chest": (-2, 26, 0), "neck": (-4, 15, 0), "head": (-12, 36, 0)}  # the tall arm, far to his right and above him

# In the Kilns he walks with one bucket of coal before his belly, leaning back against its weight.
CARRY = STAND | {
    "r_pole": (1, 0.35, 0.1), "l_pole": (1, 0.35, 0.1),
    "sit": (0, 0.0, -0.035), "spine": (-3, 0, 0), "chest": (-5, 0, 0), "neck": (4, 0, 0), "head": (4, 0, 0), "slip": 0.01, "bucket_held": 1,
    "r_at": (0.075, 0.450, 0.735), "r_point": (-0.30, 1, -0.25), "r_palm": DOWN, "r_curl": 52,
    "l_at": (-0.075, 0.450, 0.735), "l_point": (0.30, 1, -0.25), "l_palm": DOWN, "l_curl": 52,
}
# Bent down until the bucket touches the ground: _put_down() moves his paws so that it does.
LOW = {"sit": (0, -0.10, -0.265), "hips": (8, 0, 0), "spine": (17, 0, 0), "chest": (12, 0, 0), "neck": (-4, 0, 0), "head": (-10, 0, 0),
       "r_at": (0.075, 0.46, 0.49), "l_at": (-0.075, 0.46, 0.49), "r_step": (0, 0), "l_step": (0, 0), "bucket_swing": 0}
CYCLE, STRIDE, STANCE = 1.2, 0.36, 0.6  # seconds for two steps, metres a foot travels under him, share of the time it is down
WALK_MPS = STRIDE / (STANCE * CYCLE)  # src/core/brindle_jobs.gd moves him as fast

CLIPS = {
    # Nobody comes. He stamps, squares the pile, looks up and down an empty queue, sighs, takes the next one.
    "desk_work": (8.0, [
        (0.0, SEATED),
        (0.35, {"r_at": (0.33, 0.42, 0.93), "head": (14, 12, 0)}),
        (0.62, {"r_at": (0.46, 0.455, 0.822)}),
        (0.72, {"r_at": (0.46, 0.455, 0.822)}),
        (1.05, {"r_at": (0.17, 0.40, 1.06), "chest": (5, 4, 0), "head": (16, 2, 0), "brow": 0.010}),
        (1.22, {"r_at": (0.09, 0.425, 1.08)}),
        (1.33, {"r_at": (0.09, 0.425, 0.815), "chest": (17, -2, 0), "head": (20, 0, 0), "brow": -0.008}),
        (1.62, {"r_at": (0.09, 0.425, 0.815), "chest": (15, -2, 0)}),
        (1.95, {"r_at": (0.20, 0.42, 0.93), "chest": (12, 0, 0), "brow": 0.004}),
        (2.30, {"r_at": SEATED["r_at"], "slip_at": (0.09, 0.53, TABLE + 0.002), "slip_yaw": 3, "l_at": (-0.02, 0.40, 0.757)}),
        (2.45, {"stamp_held": 0, "head": (16, -6, 0)}),
        (2.95, {"slip_at": PILE, "slip_yaw": -4, "l_at": (-0.33, 0.41, 0.790), "head": (17, -18, 0), "chest": (12, -5, 0), "r_curl": 4}),
        (3.25, {"r_at": (-0.06, 0.44, 0.790), "r_point": (-0.35, 1, -0.05), "r_palm": (-1, 0, -0.1), "l_at": (-0.42, 0.44, 0.790), "l_point": (0.35, 1, -0.05), "l_palm": (1, 0, -0.1)}),
        (3.45, {"r_at": (-0.145, 0.44, 0.785), "l_at": (-0.335, 0.44, 0.785)}),
        (3.60, {"r_at": (-0.09, 0.44, 0.790), "l_at": (-0.39, 0.44, 0.790)}),
        (3.75, {"r_at": (-0.145, 0.44, 0.785), "l_at": (-0.335, 0.44, 0.785), "slip_yaw": 0}),
        (4.10, {"r_at": (-0.145, 0.44, 0.785), "l_at": (-0.335, 0.44, 0.785), "head": (17, -16, 0), "ears": 0, "brow": 0.0, "spine": (13, 0, 0)}),
        (4.55, {"head": (-6, -34, 3), "chest": (4, -8, 0), "ears": 14, "brow": 0.014, "spine": (9, 0, 0), "r_at": (0.10, 0.40, 0.765), "r_point": (-0.45, 1, -0.05),
                "r_palm": DOWN, "l_at": (-0.16, 0.40, 0.765), "l_point": (0.45, 1, -0.05), "l_palm": DOWN, "l_curl": 4}),
        (5.10, {"head": (-7, -36, 3)}),
        (5.70, {"head": (-6, 34, -3), "chest": (4, 8, 0)}),
        (6.20, {"head": (-7, 36, -3), "ears": 14, "brow": 0.014, "slip": 1}),
        (6.21, {"slip": 0.01, "slip_at": (-0.10, 0.44, 0.704)}),
        (6.55, {"head": (2, 2, 0), "chest": (0, 0, 0), "shrug": 7, "ears": 4}),
        (6.95, {"head": (24, 2, 0), "chest": (17, 0, 0), "spine": (16, 0, 0), "shrug": -4, "ears": -16, "brow": -0.006, "slip": 0.01, "stamp_held": 0}),
        (7.30, {"slip": 1, "slip_yaw": -30, "l_at": (-0.16, 0.38, 0.757), "r_at": (0.26, 0.40, 0.90), "r_point": SEATED["r_point"]}),
        (7.65, {"r_at": SEATED["r_at"], "r_curl": 38, "stamp_held": 1}),
        (8.0, SEATED),
    ]),
    # Somebody comes: up like a spring, roll out, a strip torn off, held out at arm's length.
    "desk_rise": (1.2, [
        (0.0, SEATED),
        (0.12, {"head": (-10, 0, 0), "ears": 18, "brow": 0.022, "r_at": SEATED["r_at"], "stamp_held": 0}),
        (0.22, {"sit": (0, -0.08, -0.155), "r_at": (0.26, 0.36, 0.90), "l_at": (-0.16, 0.34, 0.84), "chest": (16, 0, 0), "spine": (14, 0, 0), "roll": 0.01}),
        (0.50, {"sit": (0, 0.03, 0.035), "toes": 0.035, "spine": (2, 0, 0), "chest": (-2, 0, 0), "hips": (0, 0, 0), "roll": 1.0, "neck": (0, 0, 0), "specs": 0.0} | ROLL
         | {"r_at": (-0.02, 0.40, 1.04), "r_point": (-0.45, 1, 0.1), "r_palm": (-0.4, -0.2, -1), "r_curl": 34, "strip": 0.01}),
        (0.60, {"strip": 1.0, "droop": 20, "sway": -14}),
        (0.78, {"r_at": (0.45, 0.34, 0.98), "r_point": (0.7, 0.7, 0.2), "chest": (0, 14, 0), "sit": (0, 0.02, 0.01), "toes": 0.0}),
        (1.02, {"r_at": (0.41, 0.59, 1.05), "r_point": OFFER["r_point"], "r_palm": OFFER["r_palm"], "chest": (8, -4, 0), "spine": (9, 0, 0), "head": (-9, 0, 5), "sway": 12, "sit": (0, 0.05, 0.03), "toes": 0.03}),
        (1.2, {"r_at": OFFER["r_at"], "chest": (6, -2, 0), "head": (-7, 0, 4), "sway": 0, "droop": 17, "ears": 10, "brow": 0.016, "slip": 1, "slip_at": SEATED["slip_at"], "slip_yaw": 3}),
    ]),
    "desk_offer": (2.0, []),
    # The salute with the roll still in his paw. It knocks the cap askew.
    "desk_salute": (1.3, []),
    # Nobody took the strip. He looks at it, stamps nothing, puts it on his own pile and sits.
    "desk_after_free": (4.0, []),
    # The other version: he writes, he gives the roll a push, and the bill runs over the edge and down the road.
    "desk_bill": (1.4, [
        (0.0, SEATED),
        (0.12, {"head": (-10, 0, 0), "ears": 12, "brow": 0.004, "stamp_held": 0, "r_at": SEATED["r_at"]}),
        (0.20, {"sit": (0, -0.08, -0.150), "pen": 0.01}),
        (0.42, {"sit": (0, 0.03, 0.02), "hips": (0, 0, 0), "spine": (12, 0, 0), "chest": (12, 0, 0), "head": (20, 4, 0), "brow": -0.012, "specs": 0.014, "pen": 1.0, "slip": 0.01,
                "r_at": (0.02, 0.36, 0.80), "r_point": (-0.10, 1, -0.45), "r_palm": (-0.7, 0, -0.7), "r_curl": 40, "l_at": (-0.13, 0.42, 0.756), "bill": 0.0}),
        (0.50, {"r_at": (0.08, 0.38, 0.795), "bill": 0.02}),
        (0.58, {"r_at": (0.01, 0.39, 0.795)}),
        (0.66, {"r_at": (0.09, 0.42, 0.795)}),
        (0.74, {"r_at": (0.02, 0.43, 0.80), "bill": 0.05, "l_at": (-0.12, 0.44, 0.76)}),
        (0.90, {"l_at": (-0.05, 0.62, 0.80), "l_point": (0.2, 1, 0), "chest": (18, 6, 0), "bill": 0.30, "bill_out": 0.0}),
        (1.14, {"bill": 1.0, "bill_out": 0.02, "head": (6, 0, 0), "l_at": (-0.20, 0.46, 0.80), "chest": (4, 0, 0), "spine": (4, 0, 0)}),
        (1.4, {"bill_out": 0.42, "r_at": (0.02, 0.34, 1.02), "r_point": (-0.75, 0.10, 0.25), "r_palm": (0.1, -1, 0), "l_at": (-0.24, 0.40, 0.757), "head": (-4, 0, -7), "brow": -0.004, "ears": -8}),
    ]),
    "desk_bill_hold": (2.0, []),
    # He sniffs at the burnt sleeve, fans it, winds the bill up again and sits down to it.
    "desk_after_bill": (4.0, []),
    # No lorries. He weighs a pebble: the slider a hair out, a hair back, level; writes it down; holds the pebble to his nose.
    "scale_work": (9.0, [
        (0.0, WEIGH | {"tilt": 3.5}),
        (0.45, SLIDE(0.055) | {"tilt": 3.5}), (0.80, SLIDE(0.055) | {"tilt": -2.8, "ears": 0}), (1.25, SLIDE(0.030)), (1.55, {"tilt": 1.6}), (1.80, SLIDE(0.030) | {"brow": 0.0}),
        (2.10, SLIDE(0.038) | {"sit": (0, -0.05, 0.0), "r_pole": (1, -0.3, -1.2), "tilt": -0.6, "head": (4, -12, 7), "brow": -0.008}), (2.45, {"tilt": 0.0, "head": (4, -12, 7), "brow": -0.008}),
        (2.75, SLIDE(0.038) | {"sit": (0, -0.05, 0.0), "r_pole": (1, -0.3, -1.2), "head": (-3, -4, 0), "brow": 0.010, "chest": (3, 0, 0), "r_curl": 18, "pen": 0.01, "r_point": WEIGH["r_point"], "r_palm": WEIGH["r_palm"]}),
        (3.00, {"r_at": (0.20, 0.42, 1.06), "pen": 0.01}), (3.05, {"pen": 1.0}),
        (3.30, BOOK | {"sit": WEIGH["sit"], "r_pole": WEIGH["r_pole"], "head": (8, 12, 0), "chest": (9, 5, 0), "spine": (10, 3, 0)}),
        (3.50, {"r_at": (0.31, 0.42, TOP + 0.112)}), (3.65, {"r_at": (0.26, 0.42, TOP + 0.112)}), (3.80, {"r_at": (0.33, 0.42, TOP + 0.112)}), (3.95, {"r_at": (0.28, 0.41, TOP + 0.112)}),
        (4.15, {"r_at": (0.36, 0.41, TOP + 0.112)}), (4.30, {"r_at": (0.36, 0.41, TOP + 0.112), "l_at": WEIGH["l_at"], "l_point": WEIGH["l_point"], "l_palm": DOWN, "l_curl": 4}),
        (4.75, {"r_at": (0.30, 0.36, TOP + 0.18), "l_at": (-0.32, 0.525, 1.035), "l_point": (-0.05, 1, -0.35), "l_curl": 14, "head": (7, -14, 0), "chest": (8, -6, 0), "spine": (9, -4, 0), "pebble": 0, "tilt": 0}),
        (4.95, {"l_curl": 36, "l_at": (-0.32, 0.530, 1.030)}), (4.96, {"pebble": 1}),
        (5.15, {"tilt": 9, "l_at": (-0.30, 0.46, 1.10)}), (5.35, {"tilt": 6}), (5.55, {"tilt": 8}),
        (5.70, {"l_at": (-0.19, 0.45, 1.08), "l_point": (0.45, 0.55, 0.70), "l_palm": (0.35, -0.75, 0.45), "head": (12, -10, 8), "brow": 0.004, "chest": (4, -4, 0), "ears": 0}),
        (6.10, {"head": (14, -8, 10), "brow": 0.018, "ears": 10}), (6.90, {"head": (12, -10, 8), "brow": 0.018, "l_at": (-0.19, 0.45, 1.09)}),
        (7.20, {"head": (4, -6, 0), "brow": 0.0, "shrug": 0, "ears": 0, "l_at": (-0.19, 0.45, 1.08)}), (7.35, {"shrug": 6}), (7.60, {"shrug": 0}),
        (7.90, {"l_at": (-0.32, 0.500, 1.080), "l_point": (-0.05, 1, -0.35), "l_palm": DOWN, "head": (8, -13, 0), "pebble": 1, "tilt": 8, "pen": 1.0, "r_at": (0.30, 0.36, TOP + 0.18)}),
        (8.10, {"l_at": (-0.32, 0.530, 1.030), "pebble": 1, "l_curl": 36}), (8.11, {"pebble": 0}), (8.25, {"l_curl": 10, "tilt": 2, "pen": 0.01}),
        (8.60, {"tilt": 5}), (9.0, WEIGH | {"tilt": 3.5})]),
    # He hears you: claw off the slider, up on his toes, pen in his paw.
    "scale_rise": (0.7, [
        (0.0, WEIGH), (0.12, {"head": (-8, 0, 0), "ears": 18, "brow": 0.022, "tilt": 0, "pen": 0.01, "l_at": WEIGH["l_at"]}),
        (0.40, {"r_at": (0.24, 0.40, 1.10), "r_point": (0.05, 1, 0.35), "r_palm": (-0.8, 0, -0.5), "r_curl": 40, "pen": 1.0, "sit": (0, 0.04, 0.03), "toes": 0.03, "spine": (4, 0, 0), "chest": (2, 0, 0), "specs": 0.0, "tilt": -3}),
        (0.7, {"head": (-5, 0, 3), "ears": 12, "brow": 0.014, "tilt": 0, "sit": (0, 0.04, 0.0), "toes": 0.0})]),
    "scale_watch": (2.0, []),
    # The arm jumps: he looks at it, at you, at it again. The gaze takes his head in the middle of this.
    "scale_look": (2.2, []),
    # Written down, stamped with a nod, and back to the pebble.
    "scale_write": (3.4, []),
    # Much heavier than last time. The pen stops in the air, his mouth stays open, the cap comes up, and he never asks for the money.
    "scale_impressed": (3.8, []),
    # You went past beside the plate. All that wood polished for nothing.
    "scale_missed": (2.4, []),
    # A fight comes near: the ink pot away from the edge, a paw on the book, and on with it, bent low. Once in a while he peers at them.
    "scale_shield": (1.6, []),
    "scale_guard": (4.0, []),
    "scale_ease": (2.0, []),
}


def _end(name):
    seconds, keys = CLIPS[name]
    return {k: (v.tolist() if isinstance(v, np.ndarray) else v) for k, v in pose_at(keys, seconds).items()}


def _upright(keys):
    """He works with his chin up: from the road his cap would hide his face."""
    for _t, k in keys:
        if k is SEATED:
            continue
        for name, share in (("spine", 0.6), ("chest", 0.5), ("head", 0.4)):
            if name in k and k[name][0] > 0:
                k[name] = (k[name][0] * share, *k[name][1:])


def _put_down():
    """LOW with the bucket's foot exactly at its place on the ground."""
    pose = SEATED | CARRY | LOW
    for _ in range(4):
        place = {}
        solve(pose, place)
        off = v3(JOINTS["bucket"][0]) + v3((0, 0, HANDLE)) - place["grip"]
        for side in ("r_at", "l_at"):
            pose[side] = tuple(float(x) for x in v3(pose[side]) + off)
    print("BRINDLE bucket misses the ground by %.4f" % float(np.linalg.norm(off)))
    return LOW | {"r_at": pose["r_at"], "l_at": pose["l_at"]}


def _step(u):
    u %= 1.0
    if u < STANCE:
        return (STRIDE / 2 - STRIDE * u / STANCE, 0.0)
    w = (u - STANCE) / (1 - STANCE)
    return (-STRIDE / 2 + STRIDE * w * w * (3 - 2 * w), 0.075 * math.sin(math.pi * w))


def _walk(rounds):
    """The walk on the spot, a key for every frame that is written: a foot on the ground moves evenly or it would slide."""
    keys = [(0.0, SEATED | CARRY)]
    frames = round(CYCLE * 30)
    for f in range(0, frames * rounds + 1, 2):
        u = f / frames
        sway, bob = math.sin(math.tau * (u - 0.05)), math.cos(2 * math.tau * (u - 0.05))
        x, y, z = CARRY["r_at"]
        lift = 0.012 * bob
        keys.append((f / 30, {
            "r_step": _step(u), "l_step": _step(u + 0.5), "sit": (0.030 * sway, 0.0, -0.040 - 0.014 * bob), "hips": (0, 5 * math.cos(math.tau * u), 3.5 * sway),
            "chest": (-5, -4 * math.cos(math.tau * u), -3.5 * sway), "bucket_swing": 5 * math.sin(2 * math.tau * u + 0.8),
            "r_at": (x + 0.022 * sway, y, z + lift), "l_at": (-x + 0.022 * sway, y, z + lift)}))
    # Every now and then a fond look down at it: it is warm.
    look = [(0.0, (4, 0, 0), 0, 0.0), (2.2, (4, 0, 0), 0, 0.0), (2.7, (24, 0, 6), 10, 0.014), (3.9, (24, 0, -4), 10, 0.014), (4.4, (4, 0, 0), 0, 0.0), (rounds * CYCLE, (4, 0, 0), 0, 0.0)]
    keys += [(t, {"head": head, "ears": ears, "brow": brow}) for t, head, ears, brow in look]
    return sorted(keys, key=lambda k: k[0])


def _guard():
    """The ink pot goes round the book, from the front edge to between book and scale, always before the same paw."""
    beside, behind = {"r_at": (0.575, 0.665, TOP + 0.075), "r_point": (-0.20, 1, -0.22), "r_palm": (-1, -0.1, -0.1), "r_curl": 14}, {"r_point": (-0.55, 1, -0.30), "r_palm": (-0.75, -0.65, 0), "r_curl": 40}
    front, safe = {"r_at": (0.125, 0.670, TOP + 0.085), "ink": (-0.45, 0.005)}, {"r_at": (0.130, 0.500, TOP + 0.085), "ink": (-0.48, -0.175)}
    low = {"spine": (17, 3, 0), "chest": (17, 5, 0), "neck": (0, 0, 0), "head": (-7, 8, 0), "ears": -14, "shrug": 7, "brow": -0.008, "sit": (0, 0.0, -0.045), "specs": 0.012,
           "l_at": (0.075, 0.455, TOP + 0.075), "l_point": (0.42, 1, -0.12), "l_palm": DOWN, "l_curl": 6}
    line = lambda t0, t1, x0, x1: [(t0 + (t1 - t0) * i / 6, {"r_at": (x0 + (x1 - x0) * i / 6 + (0.018 if i % 2 else -0.018), 0.42 - 0.012 * (i % 2), TOP + 0.112)}) for i in range(7)]
    CLIPS["scale_shield"] = (1.6, [
        (0.0, WEIGH), (0.12, {"head": (-8, 0, 0), "ears": 18, "brow": 0.022, "tilt": 0, "rider": 0, "l_at": WEIGH["l_at"], "chest": (4, 0, 0), "ink": (0, 0)}),
        (0.40, beside | {"spine": (18, 6, 0), "chest": (15, 8, 0), "head": (-2, 14, 0), "ears": 4, "brow": 0.010, "sit": (0, 0.05, 0.0), "ink": (0, 0)}),
        (0.78, behind | front | {"chest": (17, -4, 0), "head": (0, 0, 0)}), (1.02, safe | {"spine": (14, 2, 0), "chest": (12, 0, 0), "l_at": (-0.30, 0.42, TOP + 0.09), "l_point": WEIGH["l_point"]}),
        (1.22, {"r_at": (0.20, 0.40, TOP + 0.22), "pen": 1.0}), (1.36, low), (1.6, BOOK)])
    at_book = _end("scale_shield")
    CLIPS["scale_guard"] = (4.0, [
        (0.0, at_book), *line(0.10, 0.90, 0.26, 0.38), *line(1.05, 1.60, 0.26, 0.36),
        (1.62, {k: low[k] for k in ("head", "ears", "brow", "sit", "shrug", "specs")}), (1.74, {"r_at": (0.36, 0.41, TOP + 0.16)}),
        (1.80, {"sit": (0, -0.06, -0.105), "head": (6, 6, 0), "ears": -22, "shrug": 11, "l_at": (0.03, 0.56, TOP + 0.075)}), (2.05, {"sit": (0, -0.06, -0.105), "head": (6, 6, 0), "ears": -20, "l_at": (0.03, 0.56, TOP + 0.075), "spine": low["spine"], "chest": low["chest"]}),
        (2.35, {"sit": (0, 0.0, -0.01), "spine": (9, 2, 0), "chest": (9, 3, 0), "head": (-8, 0, 0), "l_at": low["l_at"], "ears": 14, "shrug": 0, "brow": 0.022, "specs": 0.020}), (2.95, {"sit": (0, 0.0, -0.01), "spine": (9, 2, 0), "chest": (9, 3, 0), "head": (-8, 0, 0), "ears": 12, "brow": 0.006, "r_at": (0.36, 0.41, TOP + 0.16)}),
        *line(3.15, 3.85, 0.26, 0.34), (3.25, {k: low[k] for k in ("spine", "chest", "head", "ears", "brow", "sit", "shrug", "specs")}), (4.0, at_book)])
    CLIPS["scale_ease"] = (2.0, [
        (0.0, at_book), (0.35, {"head": (-6, 0, 0), "ears": 10, "brow": 0.016, "sit": (0, 0.0, 0.0), "shrug": 0, "spine": (8, 0, 0), "chest": (6, 0, 0), "r_at": (0.24, 0.40, TOP + 0.20), "pen": 1.0}),
        (0.60, {"head": (-4, 0, 0), "pen": 0.01, "l_at": low["l_at"], "l_point": low["l_point"], "ink": at_book["ink"]}), (0.85, safe | behind | {"spine": (14, 2, 0), "chest": (12, 0, 0), "head": (2, 2, 0), "l_at": WEIGH["l_at"], "l_point": WEIGH["l_point"], "ears": 0, "brow": 0.0}),
        (1.08, front | {"chest": (16, -2, 0)}), (1.45, beside | {"spine": (17, 6, 0), "chest": (15, 8, 0), "head": (-2, 14, 0), "ink": (0, 0)}), (1.60, beside | {"ink": (0, 0)}), (2.0, WEIGH | {"tilt": 3.5})])


def _coal():
    low = _put_down()
    start = SEATED | CARRY
    CLIPS["coal_walk"] = (4 * CYCLE, _walk(4))
    hello = {"r_at": (0.40, 0.16, 1.46), "r_point": (0.10, 0.10, 1), "r_palm": (0.05, 1, 0.10), "r_pole": (1, -0.2, -0.5), "r_curl": 4}
    rest = {"l_at": (-0.40, 0.18, 0.76), "l_point": (0.25, 0.8, -0.55), "l_palm": (0.8, 0, -0.5), "l_curl": 14}
    # Somebody comes: down with it first, one does not drop coal, then up with the paw.
    # The first half second he turns to whoever comes, the bucket still in his paws: src/core/brindle_jobs.gd.
    CLIPS["coal_down"] = (1.5, [
        (0.0, start), (0.12, {"head": (-8, 0, 0), "ears": 18, "brow": 0.022, "bucket_swing": -14}), (0.42, {"r_step": (0, 0), "l_step": (0, 0), "bucket_swing": 8, "sit": CARRY["sit"]}),
        (0.78, low), (0.82, {"bucket_held": 0}), (0.86, {"r_at": low["r_at"], "l_at": low["l_at"], "sit": low["sit"], "head": low["head"]}),
        (1.30, hello | rest | {"sit": (0, 0.03, 0.03), "toes": 0.03, "hips": (0, 0, 0), "spine": (0, 0, 0), "chest": (-3, 0, -3), "neck": (0, 0, 0), "head": (-6, 0, 5)}),
        (1.5, hello | rest | {"sit": (0, 0.02, 0.0), "toes": 0.0, "ears": 14, "brow": 0.018, "jaw": 5})])
    up = _end("coal_down")
    x, y, z = hello["r_at"]
    side = lambda way: {"r_at": (x + 0.03 + 0.12 * way, y, z - 0.02 * abs(way)), "r_point": (0.12 + 0.75 * way, 0.10, 1), "chest": (-3, 0, -3 - 4 * way), "head": (-6, 0, 5 + 5 * way)}
    CLIPS["coal_wave"] = (1.6, [
        (0.0, up), (0.20, side(1)), (0.60, side(-1)), (1.00, side(1)), (1.40, side(-1)), (1.6, up)])
    # Nobody there any more: the paw sinks, a look into the bucket, and off he goes with it.
    CLIPS["coal_up"] = (2.6, [
        (0.0, up), (0.45, {"r_at": (0.40, 0.18, 0.80), "r_point": (-0.25, 0.8, -0.55), "r_palm": (-0.8, 0, -0.5), "r_curl": 14, "head": (-2, 0, 0), "ears": 6, "brow": 0.006, "jaw": 0, "chest": (0, 0, 0)}),
        (0.80, {"head": (22, 0, 5), "brow": 0.014, "neck": (6, 0, 0), "ears": 10, "r_at": (0.40, 0.18, 0.80), "l_at": rest["l_at"], "sit": (0, 0.0, 0.0), "hips": (0, 0, 0), "spine": (4, 0, 0)}),
        (1.15, {"head": (20, 0, 5), "sit": (0, 0.0, 0.0), "spine": (4, 0, 0), "chest": (2, 0, 0)}),
        (1.60, low | {k: CARRY[k] for k in ("r_point", "r_palm", "l_point", "l_palm")} | {"r_curl": 10, "l_curl": 10, "r_pole": CARRY["r_pole"]}),
        (1.75, {k: low[k] for k in ("sit", "hips", "spine", "chest", "neck", "head", "r_at", "l_at")} | {"bucket_held": 1, "r_curl": 52, "l_curl": 52}),
        (2.25, {"sit": (0, 0.02, 0.02), "head": (-2, 0, 0), "brow": 0.004, "ears": 4}), (2.6, start)])


def _write():
    _upright(CLIPS["desk_work"][1])
    up = _end("desk_rise")
    x, y, z = up["r_at"]
    CLIPS["desk_offer"] = (2.0, [
        (0.0, up), (0.5, {"r_at": (x, y + 0.03, z + 0.025), "sway": 7, "sit": (0, 0.06, 0.03), "toes": 0.03}), (1.0, {"r_at": (x, y, z), "sway": -5, "sit": up["sit"], "toes": up["toes"]}),
        (1.5, {"r_at": (x, y + 0.03, z + 0.025), "sway": 6, "sit": (0, 0.06, 0.03), "toes": 0.03}), (2.0, up)])
    CLIPS["desk_salute"] = (1.3, [
        (0.0, up), (0.10, {"l_at": (-0.26, 0.32, 0.96), "cap": (0, 0, 0)}),
        (0.30, {"l_at": (-0.30, 0.22, 1.42), "l_point": (0.55, 0.25, 0.55), "l_palm": (0.35, 0.55, -0.7), "l_pole": (1, 0.0, -0.1), "chest": (-3, -2, 0), "spine": (0, 0, 0), "head": (-9, 0, -4), "brow": 0.022,
                "sit": (0, 0.0, 0.03), "toes": 0.03, "cap": (0, 0, 13), "sway": -8, "jaw": 8}),
        (0.40, {"cap": (0, 0, 9)}), (0.52, {"cap": (0, 0, 12), "sway": 6}),
        (1.05, {"l_at": (-0.30, 0.22, 1.42), "l_point": (0.55, 0.25, 0.55), "l_palm": (0.35, 0.55, -0.7), "chest": (-3, -2, 0), "spine": (0, 0, 0), "sit": (0, 0.0, 0.01), "toes": 0.0, "sway": 0, "jaw": 2}),
        (1.3, {"l_at": (-0.24, 0.32, 1.05), "l_point": ROLL["l_point"], "l_palm": ROLL["l_palm"], "chest": (3, 0, 0), "spine": (4, 0, 0), "l_pole": SEATED["l_pole"]})])
    done = _end("desk_salute")
    CLIPS["desk_after_free"] = (4.0, [
        (0.0, done), (0.45, {"r_at": (0.40, 0.50, 1.00), "ears": 2, "brow": 0.006, "head": (-4, 0, 0), "jaw": 0}),
        (0.95, {"r_at": (0.15, 0.48, 1.02), "r_point": (-0.25, 1, 0.45), "head": (14, 8, 6), "chest": (6, 2, 0), "sway": 6, "roll": 1.0}),
        (1.45, {"r_at": (0.15, 0.48, 1.02), "head": (14, 8, 6), "shrug": 0, "brow": 0.004, "cap": (0, 0, 12), "l_at": (-0.24, 0.32, 1.05), "sit": (0, 0.0, 0.0)}),
        (1.62, {"shrug": 10, "head": (6, 0, 0), "brow": 0.018}), (1.90, {"l_at": (-0.42, 0.30, 1.22)}), (1.95, {"shrug": 0, "roll": 0.01, "head": (10, -6, 0)}),
        (2.25, {"r_at": (-0.16, 0.36, 0.86), "r_point": (-0.35, 1, -0.1), "r_palm": DOWN, "chest": (14, -8, 0), "spine": (12, 0, 0), "head": (16, -14, 0), "strip": 1.0, "droop": 4, "sway": 0,
                "l_at": (-0.29, 0.22, 1.40), "l_point": (0.45, 0.10, 0.75), "l_palm": (0.6, 0.6, -0.3), "sit": (0, -0.02, -0.04)}),
        (2.42, {"strip": 0.01}), (2.55, {"cap": (0, 0, 0), "l_at": (-0.29, 0.22, 1.42)}), (2.78, {"l_at": (-0.40, 0.34, 1.16)}),
        (3.05, {"sit": SEATED["sit"], "hips": SEATED["hips"], "r_at": (0.24, 0.38, 0.90), "l_at": (-0.20, 0.42, 0.86), "ears": 0, "stamp_held": 0, "slip": 1, "specs": 0.0}),
        (3.6, {"r_at": SEATED["r_at"], "l_at": SEATED["l_at"], "l_point": SEATED["l_point"], "l_palm": DOWN, "stamp_held": 1, "r_point": SEATED["r_point"], "chest": (8, 0, 0)}),
        (4.0, SEATED)])
    billed = _end("desk_bill")
    CLIPS["desk_bill_hold"] = (2.0, [
        (0.0, billed), (0.25, {"r_at": (0.03, 0.40, 1.00)}), (0.40, {"r_at": (0.01, 0.33, 1.02), "head": (-4, 6, -7)}), (0.60, {"r_at": (0.03, 0.40, 1.00)}), (0.75, {"r_at": (0.01, 0.33, 1.02), "head": (-4, -6, -7)}),
        (1.1, {"head": (-4, 5, -7)}), (1.5, {"head": (-4, -3, -7)}), (2.0, billed)])
    CLIPS["desk_after_bill"] = (4.0, [
        (0.0, billed), (0.55, {"l_at": (-0.19, 0.54, 1.08), "l_point": (0.95, 0.15, 0.25), "l_palm": (0, -0.4, -1), "l_pole": (1, 0.2, -0.3), "head": (12, -10, -8), "r_at": (0.22, 0.38, 0.92), "brow": -0.010, "pen": 1.0}),
        (0.80, {"head": (14, -12, -8)}), (0.95, {"head": (10, -10, -8), "brow": 0.018, "ears": -16}), (1.10, {"r_at": (0.20, 0.52, 1.18), "r_point": (-0.5, 0.5, 0.7), "r_palm": (-0.8, 0.5, 0)}),
        (1.25, {"r_at": (0.28, 0.52, 1.20)}), (1.40, {"r_at": (0.18, 0.52, 1.18)}), (1.55, {"r_at": (0.28, 0.52, 1.20)}), (1.70, {"r_at": (0.19, 0.52, 1.18), "pen": 1.0}),
        (1.75, {"head": (8, -10, -8), "pen": 0.01, "bill": 1.0, "bill_out": 0.42, "l_at": (-0.19, 0.54, 1.07)}),
        (2.10, {"r_at": (0.08, 0.52, 0.82), "r_point": (-0.1, 1, -0.1), "r_palm": DOWN, "l_at": (-0.12, 0.50, 0.82), "l_point": (0.2, 1, -0.1), "l_palm": DOWN, "l_pole": SEATED["l_pole"], "head": (18, 0, 0), "chest": (18, 0, 0), "spine": (14, 0, 0), "brow": -0.004}),
        (2.35, {"bill_out": 0.0, "r_at": (0.08, 0.40, 0.84)}), (2.60, {"bill": 0.45, "r_at": (0.08, 0.52, 0.82), "l_at": (-0.12, 0.40, 0.84)}), (2.85, {"bill": 0.02, "r_at": (0.08, 0.40, 0.84), "l_at": (-0.12, 0.50, 0.82), "stamp_held": 0, "sit": billed["sit"], "slip": 0.01}),
        (2.95, {"bill": 0.0}), (3.4, {"sit": SEATED["sit"], "hips": SEATED["hips"], "ears": 0, "r_at": (0.26, 0.40, 0.90), "slip": 1}),
        (3.75, {"r_at": SEATED["r_at"], "stamp_held": 1}), (4.0, SEATED)])

    ready = _end("scale_rise")
    CLIPS["scale_watch"] = (2.0, [
        (0.0, ready), (0.5, {"sit": (0, 0.05, 0.02), "toes": 0.02, "r_at": (0.24, 0.41, 1.12)}), (1.0, {"sit": ready["sit"], "toes": 0.0, "r_at": ready["r_at"], "ears": 16}),
        (1.5, {"sit": (0, 0.05, 0.02), "toes": 0.02, "r_at": (0.24, 0.41, 1.12)}), (2.0, ready)])
    CLIPS["scale_look"] = (2.2, [
        (0.0, ready), (0.10, {"head": (-4, 0, 0), "neck": (0, 0, 0), "spine": ready["spine"], "chest": ready["chest"], "brow": 0.014, "jaw": 0}),
        (0.32, TO_ARM | {"brow": 0.024, "ears": 20, "jaw": 9}), (0.75, TO_ARM),
        (1.00, {"spine": (3, 4, 0), "chest": (1, 6, 0), "neck": (0, 0, 0), "head": (-4, 4, 0)}), (1.35, {"spine": (3, 4, 0), "chest": (1, 6, 0), "neck": (0, 0, 0), "head": (-4, 4, 0), "jaw": 4}),
        (1.60, TO_ARM | {"brow": 0.018}), (2.0, TO_ARM | {"jaw": 2, "ears": 12}), (2.2, {"head": (-8, 32, 0)})])
    seen = _end("scale_look")
    CLIPS["scale_write"] = (3.4, [
        (0.0, seen), (0.40, BOOK | {"spine": (11, 3, 0), "chest": (10, 5, 0), "neck": (0, 0, 0), "head": (8, 12, 0), "brow": -0.006, "jaw": 0, "ears": 4, "specs": 0.012}),
        (0.58, {"r_at": (0.33, 0.42, TOP + 0.112)}), (0.72, {"r_at": (0.27, 0.42, TOP + 0.112)}), (0.88, {"r_at": (0.35, 0.42, TOP + 0.112)}), (1.02, {"r_at": (0.29, 0.41, TOP + 0.112)}),
        (1.20, {"r_at": (0.40, 0.41, TOP + 0.112)}), (1.36, {"r_at": (0.40, 0.36, TOP + 0.24), "head": (8, 12, 0), "brow": -0.006}),
        (1.55, {"r_at": (0.37, 0.41, TOP + 0.108)}), (1.75, {"r_at": (0.37, 0.41, TOP + 0.108), "head": (-4, 4, 0), "brow": 0.012, "chest": (4, 0, 0), "spine": (6, 0, 0)}),
        (1.95, {"head": (10, 4, 0)}), (2.15, {"head": (0, 2, 0), "pen": 1.0, "r_point": BOOK["r_point"], "r_palm": BOOK["r_palm"], "r_curl": 40}),
        (2.60, {"r_at": (0.14, 0.38, 1.10), "pen": 0.01, "tilt": 0, "head": (5, -6, 0), "ears": 0, "brow": 0.0}),
        (3.4, WEIGH | {"tilt": 3.5})])
    CLIPS["scale_impressed"] = (3.8, [
        (0.0, seen), (0.25, {"jaw": 17, "brow": 0.028, "ears": 20, "pen": 1.0, "r_at": (0.24, 0.40, 1.08), "sit": (0, 0.0, 0.0), "cap": (0, 0, 0), "l_at": WEIGH["l_at"]}),
        (0.45, {"pen": 0.01}), (0.90, {"jaw": 14, "l_at": (-0.30, 0.30, 1.10), "spine": (0, 6, 0), "chest": (-4, 8, 0), "neck": (0, 4, 0), "head": (-6, 10, 0)}),
        (1.25, {"l_at": (-0.265, 0.235, 1.40), "l_point": (0.62, 0.05, 0.60), "l_palm": (0.55, 0.45, -0.6), "l_pole": (1, 0.0, -0.1), "l_curl": 30, "jaw": 12}),
        (1.50, {"cap": (-14, 0, 0), "l_at": (-0.265, 0.235, 1.46), "head": (4, 4, 0)}), (2.05, {"cap": (-14, 0, 0), "l_at": (-0.265, 0.235, 1.46), "head": (6, 2, 0), "jaw": 3, "r_at": (0.24, 0.40, 1.08)}),
        (2.35, {"cap": (0, 0, 5), "l_at": (-0.265, 0.235, 1.40), "l_point": (0.62, 0.05, 0.60), "l_palm": (0.55, 0.45, -0.6), "l_pole": (1, 0.0, -0.1), "l_curl": 30, "head": (0, 6, 0)}),
        (2.90, {"l_at": WEIGH["l_at"], "l_point": WEIGH["l_point"], "l_palm": DOWN, "l_pole": WEIGH["l_pole"], "l_curl": 4, "head": (3, 4, 0), "brow": 0.008, "r_at": (0.14, 0.38, 1.10), "r_point": ready["r_point"], "r_palm": ready["r_palm"], "ears": 8, "jaw": 0, "tilt": 0}),
        (3.8, WEIGH | {"tilt": 3.5})])
    CLIPS["scale_missed"] = (2.4, [
        (0.0, ready), (0.35, {"ears": 0, "brow": 0.004, "shrug": 0, "pen": 1.0, "r_at": ready["r_at"]}), (0.60, {"shrug": 7, "head": (-2, 0, 0)}),
        (0.95, {"shrug": -4, "ears": -16, "brow": -0.006, "head": (14, 0, 0), "spine": (12, 0, 0), "chest": (10, 0, 0), "pen": 0.01, "tilt": 0}),
        (1.5, {"r_at": (0.14, 0.47, 0.99), "head": (14, 0, 0)}), (2.4, WEIGH | {"tilt": 3.5})])
    _guard()
    _coal()


_write()
