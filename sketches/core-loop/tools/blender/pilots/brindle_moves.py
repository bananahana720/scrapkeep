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
from clay import F, length, rot, v3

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


MOVED = {"root", "pelvis", "bill_roll", "stamp", "slip", "specs", "brow"}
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


def solve(c):
    """Channels to {bone: (own turn, own move, size)}."""
    at = {k: v3(j[0]) for k, j in JOINTS.items()}
    turn, place, out = {}, {}, {}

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
        up, low, _m, _t = limb_turns(hip, at["foot" + s] + v3((x * 0.02, 0.0, c["toes"])), v3((x * 0.25, 1, 0.1)), rest)
        put("thigh" + s, up)
        put("shin" + s, low)
        put("foot" + s, rot(x=-c["toes"] * 500))
    put("pen", own=np.eye(3, dtype=F), size=c["pen"])
    # The strip hangs from his claws: every joint falls a bit further, and swings after the paw.
    for i in (1, 2, 3):
        ahead = turn[JOINTS["strip.%d" % i][1]]
        put("strip.%d" % i, own=turned((c["droop"] + c["sway"] * (i - 1), 0, 0)), size=c["strip"] if i == 1 else 1.0)
    put("bill", own=np.eye(3, dtype=F), size=(1.0 if c["bill"] > 0.01 else 0.01, 1.0 if c["bill"] > 0.01 else 0.01, max(c["bill"], 0.01)))
    down = min(c["bill"], 1.0) * (TABLE - 0.02)
    put("bill_roll", own=rot(x=-c["bill"] * 700 - c["bill_out"] * 900), move=(0, c["bill_out"], -down), size=1.0 if c["bill"] > 0.0 else 0.01)
    if c["stamp_held"] > 0.5:
        hand = turn["hand.R"]
        put("stamp", hand, move=place["hand.R"] + hand @ v3((-0.005, 0.105, -0.115)) - at["stamp"])
    else:
        put("stamp", own=np.eye(3, dtype=F))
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


STEPS = {"stamp_held"}
DOWN, AHEAD = (0, 0, -1), (0, 1, 0)
SEATED = {
    "sit": (0, -0.12, -0.135), "hips": (4, 0, 0), "spine": (13, 0, 0), "chest": (12, 0, 0), "neck": (2, 0, 0), "head": (14, 4, 0),
    "jaw": 0, "brow": 0, "cap": (0, 0, 0), "specs": 0.012, "ears": 0, "shrug": 0, "toes": 0,
    "r_at": (0.30, 0.435, TABLE + 0.118), "r_point": (-0.05, 1, -0.10), "r_palm": DOWN, "r_pole": (1, -0.5, -0.4), "r_curl": 38,
    "l_at": (-0.10, 0.400, TABLE + 0.052), "l_point": (0.45, 1, -0.05), "l_palm": DOWN, "l_pole": (1, -0.5, -0.4), "l_curl": 4,
    "roll": 0.01, "strip": 0.01, "pen": 0.01, "droop": 14, "sway": 0, "bill": 0, "bill_out": 0,
    "stamp_held": 1, "slip": 1, "slip_at": (0.09, 0.53, TABLE + 0.002), "slip_yaw": 3,
}
PILE = (-0.24, 0.54, TABLE + 0.040)
STAND = {"sit": (0, 0.02, 0.0), "hips": (0, 0, 0), "spine": (6, 0, 0), "chest": (4, 0, 0), "neck": (0, 0, 0), "head": (-2, 0, 0), "stamp_held": 0, "specs": 0.0}
OFFER = {"r_at": (0.34, 0.56, 1.17), "r_point": (0.16, 1, 0.42), "r_palm": (-0.25, 0.35, -1), "r_curl": 34}
ROLL = {"l_at": (-0.20, 0.36, 1.00), "l_point": (0.55, 0.9, 0.05), "l_palm": (0.35, -0.1, -1), "l_curl": 46}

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
        (0.78, {"r_at": (0.40, 0.34, 1.10), "r_point": (0.7, 0.7, 0.2), "chest": (0, 14, 0), "sit": (0, 0.02, 0.01), "toes": 0.0}),
        (1.02, {"r_at": (0.35, 0.58, 1.20), "r_point": OFFER["r_point"], "r_palm": OFFER["r_palm"], "chest": (8, -4, 0), "spine": (9, 0, 0), "head": (-9, 0, 5), "sway": 12, "sit": (0, 0.05, 0.03), "toes": 0.03}),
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
}


def _end(name):
    seconds, keys = CLIPS[name]
    return {k: (v.tolist() if isinstance(v, np.ndarray) else v) for k, v in pose_at(keys, seconds).items()}


def _write():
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
        (0.0, done), (0.45, {"r_at": (0.34, 0.50, 1.12), "ears": 2, "brow": 0.006, "head": (-4, 0, 0), "jaw": 0}),
        (0.95, {"r_at": (0.14, 0.38, 1.08), "r_point": (-0.25, 1, 0.45), "head": (14, 8, 6), "chest": (6, 2, 0), "sway": 6, "roll": 1.0}),
        (1.45, {"r_at": (0.14, 0.38, 1.08), "head": (14, 8, 6), "shrug": 0, "brow": 0.004, "cap": (0, 0, 12), "l_at": (-0.24, 0.32, 1.05), "sit": (0, 0.0, 0.0)}),
        (1.62, {"shrug": 10, "head": (6, 0, 0), "brow": 0.018}), (1.95, {"shrug": 0, "roll": 0.01, "head": (10, -6, 0)}),
        (2.25, {"r_at": (-0.16, 0.36, 0.86), "r_point": (-0.35, 1, -0.1), "r_palm": DOWN, "chest": (14, -8, 0), "spine": (12, 0, 0), "head": (16, -14, 0), "strip": 1.0, "droop": 4, "sway": 0,
                "l_at": (-0.24, 0.24, 1.38), "l_point": (0.45, 0.10, 0.75), "l_palm": (0.6, 0.6, -0.3), "sit": (0, -0.02, -0.04)}),
        (2.42, {"strip": 0.01}), (2.55, {"cap": (0, 0, 0), "l_at": (-0.24, 0.24, 1.40)}),
        (3.05, {"sit": SEATED["sit"], "hips": SEATED["hips"], "r_at": (0.24, 0.38, 0.90), "l_at": (-0.18, 0.36, 0.86), "ears": 0, "stamp_held": 0, "slip": 1, "specs": 0.0}),
        (3.6, {"r_at": SEATED["r_at"], "l_at": SEATED["l_at"], "l_point": SEATED["l_point"], "l_palm": DOWN, "stamp_held": 1, "r_point": SEATED["r_point"], "chest": (8, 0, 0)}),
        (4.0, SEATED)])
    billed = _end("desk_bill")
    CLIPS["desk_bill_hold"] = (2.0, [
        (0.0, billed), (0.25, {"r_at": (0.03, 0.40, 1.00)}), (0.40, {"r_at": (0.01, 0.33, 1.02), "head": (-4, 6, -7)}), (0.60, {"r_at": (0.03, 0.40, 1.00)}), (0.75, {"r_at": (0.01, 0.33, 1.02), "head": (-4, -6, -7)}),
        (1.1, {"head": (-4, 5, -7)}), (1.5, {"head": (-4, -3, -7)}), (2.0, billed)])
    CLIPS["desk_after_bill"] = (4.0, [
        (0.0, billed), (0.55, {"l_at": (-0.10, 0.34, 1.20), "l_point": (0.95, 0.15, 0.25), "l_palm": (0, -0.4, -1), "l_pole": (1, 0.2, -0.3), "head": (16, -10, -8), "r_at": (0.22, 0.38, 0.92), "brow": -0.010, "pen": 1.0}),
        (0.80, {"head": (18, -12, -8)}), (0.95, {"head": (10, -10, -8), "brow": 0.018, "ears": -16}), (1.10, {"r_at": (0.14, 0.42, 1.22), "r_point": (-0.5, 0.5, 0.7), "r_palm": (-0.8, 0.5, 0)}),
        (1.25, {"r_at": (0.22, 0.42, 1.24)}), (1.40, {"r_at": (0.12, 0.42, 1.22)}), (1.55, {"r_at": (0.22, 0.42, 1.24)}), (1.70, {"r_at": (0.13, 0.42, 1.22), "pen": 1.0}),
        (1.75, {"pen": 0.01, "bill": 1.0, "bill_out": 0.42, "l_at": (-0.10, 0.34, 1.18)}),
        (2.10, {"r_at": (0.08, 0.52, 0.82), "r_point": (-0.1, 1, -0.1), "r_palm": DOWN, "l_at": (-0.12, 0.50, 0.82), "l_point": (0.2, 1, -0.1), "l_palm": DOWN, "l_pole": SEATED["l_pole"], "head": (18, 0, 0), "chest": (18, 0, 0), "spine": (14, 0, 0), "brow": -0.004}),
        (2.35, {"bill_out": 0.0, "r_at": (0.08, 0.40, 0.84)}), (2.60, {"bill": 0.45, "r_at": (0.08, 0.52, 0.82), "l_at": (-0.12, 0.40, 0.84)}), (2.85, {"bill": 0.02, "r_at": (0.08, 0.40, 0.84), "l_at": (-0.12, 0.50, 0.82), "stamp_held": 0, "sit": billed["sit"], "slip": 0.01}),
        (2.95, {"bill": 0.0}), (3.4, {"sit": SEATED["sit"], "hips": SEATED["hips"], "ears": 0, "r_at": (0.26, 0.40, 0.90), "slip": 1}),
        (3.75, {"r_at": SEATED["r_at"], "stamp_held": 1}), (4.0, SEATED)])


_write()
