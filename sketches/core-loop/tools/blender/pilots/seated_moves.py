"""How a seated pilot moves: keys of what matters, and the body that follows from them.

A move is (seconds, [(moment, {channel: value})]). Turns are (bow, turn to his right, tip to his right) in degrees. The hips lead, then
back, chest and head, then the arms; ears, tail and what sits on the head swing after them on springs. The head's turn is told
against the world, so the eyes stay level while the body bends. A hand is led by where its wrist is (metres) and how it is
turned; shoulder and elbow follow. GRIP is a hand on its lever. A free hand turns and opens a little after its arm.
"""
import math

import bpy
import numpy as np

from brindle_moves import limb_turns, turned
from clay import F, ramp, v3

FPS, FINE = 24, 4
GRIP = (0.32, 0.40, 0.05)
REST = {
    "sit": (0, 0, 0), "hips": (0, 0, 0), "spine": (0, 0, 0), "chest": (0, 0, 0), "head": (0, 0, 0), "jaw": 0, "shrug": (0, 0),
    "r_at": GRIP, "l_at": GRIP, "r_turn": (0, 0, 0), "l_turn": (0, 0, 0), "r_pole": (0, 0, 0), "l_pole": (0, 0, 0), "r_open": 0, "l_open": 0,
    "ears": 0, "tail": (0, 0, 0), "tip": (0, 0, 0), "hat": 0,
}
HELD_R, HELD_L = ({k: REST[k] for k in REST if k.startswith(s)} for s in ("r_", "l_"))
LEAD = {"sit": 1.0, "hips": 1.0, "spine": 0.8, "chest": 0.6, "shrug": 0.4, "head": 0.25, "r_turn": -0.2, "l_turn": -0.2, "r_open": -0.35, "l_open": -0.35, "ears": -0.2}
SPRINGS = {  # what swings: (what shakes it, how much of the shake it takes, swings a second, how soon it calms)
    "ears": ("head", 0.55, 3.4, 0.38), "hat": ("head", 0.10, 3.0, 0.45), "tail": ("chest", 1.1, 1.5, 0.42), "tip": ("chest", 1.7, 1.2, 0.36),
}


def through(times, values, t, loop=0.0):
    """A smooth line through the keys that never swings past them and stands still where two keys are equal."""
    x, y = np.asarray(times, float), np.asarray(values, float).reshape(len(times), -1)
    if loop:
        x = np.concatenate([x[:-1] - loop, x, x[1:] + loop])
        y = np.concatenate([y[:-1], y, y[1:]])
    if len(x) == 1:
        return np.repeat(y, len(t), 0)
    h, d = np.diff(x)[:, None], np.diff(y, axis=0) / np.diff(x)[:, None]
    m = np.zeros_like(y)
    a, b = d[:-1], d[1:]
    w1, w2 = 2 * h[1:] + h[:-1], h[1:] + 2 * h[:-1]
    same = a * b > 1e-12
    m[1:-1][same] = (np.broadcast_to(w1 + w2, a.shape)[same] / (np.broadcast_to(w1, a.shape)[same] / a[same] + np.broadcast_to(w2, a.shape)[same] / b[same]))
    t = np.clip(t, x[0], x[-1])
    i = np.clip(np.searchsorted(x, t, "right") - 1, 0, len(x) - 2)
    u, k = ((t - x[i]) / h[i, 0])[:, None], h[i]
    return (y[i] * (1 + 2 * u) * (1 - u) ** 2 + m[i] * k * u * (1 - u) ** 2 + y[i + 1] * u * u * (3 - 2 * u) + m[i + 1] * k * u * u * (u - 1))


def channels(seconds, keys, loop, lead, springs):
    """Every channel at every fine step."""
    n = round(seconds * FPS) * FINE
    t = np.arange(n + 1) / (FPS * FINE)
    out = {}
    for name in REST:
        own = [(k, v[name]) for k, v in keys if name in v] or [(0.0, REST[name])]
        by = lead * LEAD.get(name, 0.0)
        at = t if loop else t + by * np.clip(t / max(2.5 * abs(by), 1e-6), 0, 1)
        out[name] = through([k for k, _v in own], [v for _k, v in own], at, seconds if loop and len(own) > 1 else 0.0)
    step, fade = 1.0 / (FPS * FINE), np.ones(n + 1) if loop else 1 - ramp(t, max(seconds - 0.25, seconds * 0.6), seconds - 0.02)
    for name, (by, share, pace, calm) in (SPRINGS | springs).items():
        goal = out[name]
        shake = out[by][:, :goal.shape[1]]
        turns = 3 if loop else 1
        speed = np.gradient(np.concatenate([shake[:-1]] * turns + [shake[-1:]]), step, axis=0)
        push = np.gradient(speed, step, axis=0) * share
        aim = np.concatenate([goal[:-1]] * turns + [goal[-1:]])
        x, v, w, row = aim[0] * 1.0, np.zeros(goal.shape[1]), math.tau * pace, []
        for g, a in zip(aim, push):
            v = v + (w * w * (g - x) - 2 * calm * w * v - np.clip(a, -6000, 6000)) * step
            x = x + v * step
            row.append(x)
        row = np.array(row)[-(n + 1):]
        off = np.clip(row - goal, -32, 32) * fade[:, None]
        if loop:  # other moves start and end in the first pose of a loop, so it is exact there
            off = off - off[:1] * (ramp(t, seconds * 0.2, 0) + ramp(t, seconds * 0.8, seconds))[:, None]
        out[name] = goal + off
    return t, out


def solve(at, c):
    """One moment: {bone: (own turn, own move)}. at: where the bones lie at rest."""
    turn, place, out = {"root": np.eye(3, dtype=F)}, {"root": at["root"]}, {}

    def put(k, parent, world, move=(0, 0, 0)):
        up = turn[parent]
        turn[k], place[k] = world, place[parent] + up @ (at[k] - at[parent] + v3(move))
        out[k] = (up.T @ world, v3(move))

    put("pelvis", "root", turned(c["hips"]), c["sit"])
    put("spine_01", "pelvis", turn["pelvis"] @ turned(c["spine"]))
    put("spine_02", "spine_01", turn["spine_01"] @ turned(c["chest"]))
    head = turned(c["head"])
    lean = turn["spine_02"].T @ head  # the neck takes four tenths of the way from the chest to the head
    put("neck", "spine_02", turn["spine_02"] @ part_of(lean, 0.4))
    put("head", "neck", head)
    put("jaw", "head", head @ turned((c["jaw"][0], 0, 0)))
    for i, (s, x) in enumerate(((".R", 1.0), (".L", -1.0))):
        side = "r_" if x > 0 else "l_"
        put("ear" + s, "head", head @ turned((-c["ears"][0], 0, -x * c["ears"][0] * 0.35)))
        put("shoulder" + s, "spine_02", turn["spine_02"], (0, 0, c["shrug"][i]))
        top = place["shoulder" + s] + turn["shoulder" + s] @ (at["upper_arm" + s] - at["shoulder" + s])
        rest = (at["upper_arm" + s], at["lower_arm" + s], at["hand" + s])
        goal, flip = v3(c[side + "at"]) * v3((x, 1, 1)), v3((x, 1, 1))
        a = rest[2] - rest[0]
        bent = rest[1] - rest[0] - a * float((rest[1] - rest[0]) @ a) / float(a @ a)
        up, low, _mid, _tip = limb_turns(top, goal, bent / float(np.linalg.norm(bent)) + v3(c[side + "pole"]) * flip, rest)
        put("upper_arm" + s, "shoulder" + s, up)
        put("lower_arm" + s, "upper_arm" + s, low)
        e = c[side + "turn"]
        hand = turned((e[0], x * e[1], x * e[2]))
        put("hand" + s, "lower_arm" + s, hand)
        put("curl" + s, "hand" + s, hand @ turned((0, x * 78 * c[side + "open"][0], 0)))
    if "goggles" in at:
        put("goggles", "head", head @ turned((c["hat"][0], 0, 0)))
    put("tail.01", "pelvis", turn["pelvis"] @ turned(c["tail"]))
    put("tail.02", "tail.01", turn["tail.01"] @ turned(c["tip"]))
    return out


def part_of(m, share):
    """That share of a turn."""
    c = float(np.clip((np.trace(m) - 1) / 2, -1, 1))
    a = math.acos(c)
    if a < 1e-4:
        return np.eye(3, dtype=F)
    k = np.array([m[2, 1] - m[1, 2], m[0, 2] - m[2, 0], m[1, 0] - m[0, 1]]) / (2 * math.sin(a))
    s, u = math.sin(a * share), 1 - math.cos(a * share)
    x = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
    return (np.eye(3) + s * x + u * (x @ x)).astype(F)


MOVED = ("pelvis", "shoulder.R", "shoulder.L")


def record(rig, moves, head_size, lead=0.09, springs=None):
    """Writes every move as an action of the rig, one key for each picture at 24 a second. The head keeps its size in all of them."""
    from mathutils import Matrix

    scene, arm = bpy.context.scene, rig.arm
    scene.render.fps = FPS
    arm.animation_data_create()
    for b in arm.pose.bones:
        b.rotation_mode = "QUATERNION"
    for name, (seconds, keys) in moves.items():
        action = bpy.data.actions.new(name)
        action.use_fake_user = True
        arm.animation_data.action = action
        _t, all_ = channels(seconds, keys, name.endswith("_loop"), lead, springs or {})
        last = {}
        for frame in range(round(seconds * FPS) + 1):
            for k, (turn, move) in solve(rig.at, {c: v[frame * FINE] for c, v in all_.items()}).items():
                b, q = arm.pose.bones[k], Matrix(turn.tolist()).to_quaternion()
                if k in last and q.dot(last[k]) < 0:
                    q.negate()
                last[k] = b.rotation_quaternion = q
                b.keyframe_insert("rotation_quaternion", frame=frame)
                if k in MOVED:
                    b.location = move.tolist()
                    b.keyframe_insert("location", frame=frame)
                if k == "head":
                    b.scale = (head_size,) * 3
                    b.keyframe_insert("scale", frame=frame)
        for bag in [bag for layer in action.layers for strip in layer.strips for bag in strip.channelbags]:
            for curve in bag.fcurves:
                for key in curve.keyframe_points:
                    key.interpolation = "LINEAR"
    scene.frame_start, scene.frame_end = 0, round(max(s for s, _k in moves.values()) * FPS)
