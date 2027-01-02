"""How a seated figure moves: a clip is a short list of (seconds, what changes there), and the order of the body comes by itself.

Hips lead, then chest, neck and head; the hands meet their moment exactly. Elbows follow the hands and bend one way only.
Whatever hangs loose (LOOSE) runs behind on a spring and settles late. All clips are written at 24 keys a second.
Angles are degrees: pitch bows forward, yaw turns to the pilot's right, roll tips to the right. Places are metres from the seat.
"""
import math

import bpy
import numpy as np
from mathutils import Matrix, Quaternion

from clay import F, rot, v3

FPS = 24
# Every seated figure has the same clips at the same lengths, in keys.
KEYS = {"big_cheer": 67, "brace": 14, "cast_line": 12, "cast_special": 14, "class_up": 24, "drop_land": 52, "heave": 19, "idle_loop": 100, "phew": 19,
        "slump": 36, "smash": 14, "ult_ready": 19, "ult_recover": 14, "ult_ride_loop": 33, "ult_strike": 16, "ult_windup": 8, "unlock": 57, "wince": 12}
LOOPS = {"idle_loop", "ult_ride_loop"}
# Seconds by which each part of the body is ahead of the hands.
AHEAD = {"hips": 0.085, "sit": 0.085, "low": 0.065, "chest": 0.045, "look": 0.012, "nod": 0.012, "r_turn": -0.02, "l_turn": -0.02, "r_curl": -0.03, "l_curl": -0.03}
REST = {"hips": (0, 0, 0), "sit": (0, 0, 0), "low": (0, 0, 0), "chest": (0, 0, 0), "look": (0, 0, 0), "nod": (0, 0, 0), "shrug": 0.0, "jaw": 0.0,
        "r_at": (0, 0, 0), "l_at": (0, 0, 0), "r_turn": (0, 0, 0), "l_turn": (0, 0, 0), "r_curl": 0.0, "l_curl": 0.0, "r_pole": (0, 0, 0), "l_pole": (0, 0, 0)}


def turned(e):
    return rot(z=-e[1]) @ rot(x=-e[0]) @ rot(y=e[2])


def unit(a):
    return a / max(float(np.linalg.norm(a)), 1e-9)


def quat(m):
    return Matrix(np.asarray(m, float).tolist()).to_quaternion()


def part_turn(m, share):
    """That share of a turn."""
    return np.array(Quaternion().slerp(quat(m), share).to_matrix(), F)


def three(d, n):
    d, n = unit(d), unit(n - unit(d) * float(n @ unit(d)))
    return np.stack([d, n, np.cross(d, n)], 1)


def arm_turns(top, end, pole, rest):
    """World turns of upper and lower arm for a wrist at `end`, and where the wrist gets to."""
    a0, b0, c0 = rest
    l1, l2 = float(np.linalg.norm(b0 - a0)), float(np.linalg.norm(c0 - b0))
    far = float(np.clip(np.linalg.norm(end - top), abs(l1 - l2) + 0.03, (l1 + l2) * 0.985))
    way = unit(end - top)
    p = unit(pole - way * float(pole @ way))
    a = (l1 * l1 - l2 * l2 + far * far) / (2 * far)
    mid, tip = top + way * a + p * math.sqrt(max(l1 * l1 - a * a, 0)), top + way * far
    n0, n = np.cross(b0 - a0, c0 - b0), np.cross(mid - top, tip - mid)
    return three(mid - top, n) @ three(b0 - a0, n0).T, three(tip - mid, n) @ three(c0 - b0, n0).T


class Stage:
    """clips: {name: keys}. loose: {channel: (bone, stiffness, damping, share of the body's swing it takes up, resting value)}.
    still: how far the head keeps its place while the body moves under it, 0 to 1.
    lengths: {clip: keys} of a figure whose clips are not as long as the others'."""

    def __init__(self, at, clips, loose=None, still=0.0, extra=None, follow=None, lengths=None):
        self.lengths = KEYS | (lengths or {})
        self.at, self.clips, self.loose, self.still = at, clips, loose or {}, still
        self.rest = REST | {k: row[4] for k, row in self.loose.items()} | (extra or {})
        self.follow = follow  # follow(channels, turns) -> {bone: own turn}: what a recipe's own bones do

    # ------------------------------------------------------------ channels in time

    def channel(self, keys, name, t):
        own = [(k, v[name]) for k, v in keys if name in v]
        if not own or own[0][0] > 0:
            own = [(0.0, self.rest[name])] + own
        i = max(j for j, (k, _v) in enumerate(own) if k <= t + 1e-6)
        k0, v0 = own[i]
        if i + 1 == len(own):
            return np.asarray(v0, F)
        k1, v1 = own[i + 1]
        u = (t - k0) / (k1 - k0)
        # A key that only passes through does not stop there: speeds run on, as in a drawn curve.
        slope = lambda j: np.zeros_like(np.asarray(v0, F)) if j <= 0 or j + 1 >= len(own) else self._slope(own, j)
        m0, m1, a, b = slope(i) * (k1 - k0), slope(i + 1) * (k1 - k0), np.asarray(v0, F), np.asarray(v1, F)
        return a * (2 * u ** 3 - 3 * u ** 2 + 1) + m0 * (u ** 3 - 2 * u ** 2 + u) + b * (3 * u ** 2 - 2 * u ** 3) + m1 * (u ** 3 - u ** 2)

    @staticmethod
    def _slope(own, j):
        (t0, a), (t1, b), (t2, c) = [(t, np.asarray(v, F)) for t, v in own[j - 1:j + 2]]
        left, right = (b - a) / (t1 - t0), (c - b) / (t2 - t1)
        return np.where(left * right > 0, 2 * left * right / np.where(np.abs(left + right) < 1e-6, 1, left + right), 0).astype(F)

    def frames(self, name):
        keys, count = self.clips[name], self.lengths[name]
        whole, loop, out = count / FPS, name in LOOPS, []
        for f in range(count + 1):
            t, row = f / FPS, {}
            for k in self.rest:
                ahead = AHEAD.get(k, 0.0)
                if name == "ult_ride_loop":
                    s = (t + ahead) % whole if f < count else ahead % whole
                else:
                    s = t + ahead * min(1.0, t / 0.14) * min(1.0, (whole - t) / 0.14)
                row[k] = self.channel(keys, k, float(np.clip(s, 0, whole)))
            out.append(row)
        self._settle(out, loop)
        return out

    def _settle(self, rows, loop):
        """Loose parts chase what the clip asks of them, and the swing of the chest shakes them."""
        n = len(rows)
        body_ = np.array([np.concatenate([r["low"] + r["chest"] + r["hips"], r["sit"] * 260]) for r in rows])
        for k, (_bone, stiff, damp, share, _rest) in self.loose.items():
            want = np.array([np.atleast_1d(r[k]) for r in rows], float)
            speed = np.gradient(body_, axis=0) * FPS
            shake = np.zeros_like(want)
            if want.shape[1] == 3:
                shake = np.stack([-(speed[:, 0] + speed[:, 5] * 1.2), -speed[:, 1], -speed[:, 2]], 1) * share * 0.09
            aim, sub = want + shake, 8
            x, v, got = want[0].copy(), np.zeros(want.shape[1]), np.zeros_like(want)
            for lap in range(4 if loop else 1):
                for f in range(n):
                    got[f] = x
                    if f + 1 < n:
                        for j in range(sub):
                            goal = aim[f] + (aim[f + 1] - aim[f]) * (j + 1) / sub
                            v += ((goal - x) * stiff - v * damp) / (FPS * sub)
                            x = x + v / (FPS * sub)
            if loop:
                # What is left between the last key and the first is spread over the whole clip.
                got += (got[0] - got[-1]) * (np.arange(n) / (n - 1))[:, None]
                # Every other clip hands over at rest, so a loop starts where its first key stands.
                got += want[0] - got[0]
            else:
                tail = np.clip((n - 1 - np.arange(n)) / 7, 0, 1)
                tail = (tail * tail * (3 - 2 * tail))[:, None]
                got = want * (1 - tail) + got * tail
            for f in range(n):
                rows[f][k] = got[f] if want.shape[1] > 1 else float(got[f, 0])

    # ------------------------------------------------------------ one moment

    def solve(self, c):
        """Channels to {bone: (own turn, own move)}."""
        at, turn, place, out = self.at, {"root": np.eye(3, dtype=F)}, {"root": v3(self.at["root"])}, {}
        up = {"pelvis": "root", "spine_01": "pelvis", "spine_02": "spine_01", "neck": "spine_02", "head": "neck"}

        def put(k, parent, world, move=None):
            move = np.zeros(3, F) if move is None else v3(move)
            turn[k] = v3(world)
            place[k] = place[parent] + turn[parent] @ (at[k] - at[parent] + move)
            out[k] = (turn[parent].T @ turn[k], move)

        put("pelvis", "root", turned(c["hips"]), c["sit"])
        put("spine_01", "pelvis", turn["pelvis"] @ turned(c["low"]))
        put("spine_02", "spine_01", turn["spine_01"] @ turned(c["chest"]))
        # The look is where the face points in the ball, whatever the body does: the eyes stay level.
        want = turned(c["look"]) @ turned(c["nod"])
        put("neck", "spine_02", turn["spine_02"] @ part_turn(turn["spine_02"].T @ want, 0.42))
        free = place["neck"] + turn["neck"] @ (at["head"] - at["neck"])
        off = (at["head"] - free) * self.still * c.get("keep", 1.0)
        off *= min(1.0, 0.060 / max(float(np.linalg.norm(off)), 1e-6))
        put("head", "neck", want, turn["neck"].T @ off)
        put("jaw", "head", turn["head"] @ turned((c["jaw"], 0, 0)))
        for s, x, side in ((".R", 1.0, "r"), (".L", -1.0, "l")):
            put("shoulder" + s, "spine_02", turn["spine_02"] @ turned((0, 0, -x * c["shrug"])))
            top = place["shoulder" + s] + turn["shoulder" + s] @ (at["upper_arm" + s] - at["shoulder" + s])
            rest = (at["upper_arm" + s], at["lower_arm" + s], at["hand" + s])
            pole = rest[1] - (rest[0] + rest[2]) / 2 + c[side + "_pole"] * v3((x, 1, 1))
            grip = at["hand" + s] + c[side + "_at"] * v3((x, 1, 1))
            high, low = arm_turns(top, grip, pole, rest)
            put("upper_arm" + s, "shoulder" + s, high)
            put("lower_arm" + s, "upper_arm" + s, low)
            # On the lever the hand keeps its hold; away from it the wrist goes along with the arm.
            away = float(np.clip(np.linalg.norm(c[side + "_at"]) / 0.14, 0, 1))
            own = c[side + "_turn"] * v3((1, x, x))
            put("hand" + s, "lower_arm" + s, part_turn(low, 0.85 * away) @ turned(own))
            put("curl" + s, "hand" + s, turn["hand" + s] @ turned((c[side + "_curl"], 0, 0)))
        for k, (bones, *_row) in self.loose.items():
            for bone, share in (bones.items() if isinstance(bones, dict) else ((bones, 1.0),) if bones else ()):
                own = turned(np.asarray(c[k]) * np.asarray(share)) if np.ndim(c[k]) else turned((c[k] * share, 0, 0))
                out[bone] = (own, np.zeros(3, F))
        if self.follow is not None:
            for bone, own in self.follow(c, turn).items():
                out[bone] = (own, np.zeros(3, F))
        self.place = place
        return out

    # ------------------------------------------------------------ writing

    def poses(self, name):
        """Every key of a clip, solved."""
        poses = [self.solve(row) for row in self.frames(name)]
        if name not in LOOPS:
            # The head would swing to the end of its play in the first key: half of that goes to the second.
            first, move = poses[1]["head"]
            poses[1]["head"] = (first, 0.4 * move + 0.6 * (poses[0]["head"][1] + poses[2]["head"][1]) / 2)
        return poses

    def play(self, arm):
        for b in arm.pose.bones:
            b.rotation_mode = "QUATERNION"
        bpy.context.scene.render.fps = FPS
        arm.animation_data_create()
        for name in KEYS:
            action = bpy.data.actions.new(name)
            action.use_fake_user = True
            arm.animation_data.action = action
            last = {}
            for f, pose in enumerate(self.poses(name)):
                for b in arm.pose.bones:
                    own, move = pose.get(b.name, (np.eye(3), np.zeros(3)))
                    q = quat(own)
                    if b.name in last and q.dot(last[b.name]) < 0:
                        q.negate()
                    last[b.name] = q
                    b.rotation_quaternion, b.location, b.scale = q, [float(x) for x in move], (1, 1, 1)
                    for path in ("rotation_quaternion", "location", "scale"):
                        b.keyframe_insert(path, frame=f)
        arm.animation_data.action = None
        for b in arm.pose.bones:
            b.matrix_basis.identity()
