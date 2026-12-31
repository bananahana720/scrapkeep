"""What a seated, furred pilot is made of apart from its own animal: eyes with lids and brows, legs, straps, fittings, paint and moves.

A recipe makes one `Figure` with the numbers of its head, keeps its parts in it and calls `dress`, `paint_gear`, `move` and
`finish` in that order. Pilot space: +X the pilot's right, +Y ahead, +Z up, metres. The right half is drawn, the left one mirrored.
"""
import math
import os
import time

import bmesh
import bpy
import numpy as np

import bake
import body
import clay
import cloth
from body import FACES
from clay import Clay, F, block, egg, lay, length, limb, near, noise, put, ramp, rot, srgb, v3

HEAD, JAW, EAR, TAIL, WOOL, LID, LOCK, BROW, ARM = range(1, 10)  # furred parts
CLOTH, SLACKS, STRAP, GLOVE, BOOT, SOLE, BRASS, STEEL, SKIN, NOSE, LINER, CLAW, TONGUE, TOOTH, DARK, FELT, PAPER, KNOT, IRON = range(1, 20)  # clothes and hard parts
METALS, LEATHERS, CLOTHS = (BRASS, STEEL, IRON), (STRAP, GLOVE, BOOT), (CLOTH, SLACKS, FELT, KNOT)
BELT_Z = -0.302
WRIST_A, WRIST_B = v3((0.352, 0.222, -0.128)), v3((0.330, 0.360, 0.008))  # elbow and wrist
SHIN_A, SHIN_B = v3((0.128, 0.335, -0.365)), v3((0.130, 0.430, -0.480))
TORSO = [("pelvis", (0, 0, -0.40), (0, 0, -0.29)), ("spine_01", (0, 0, -0.25), (0, 0, -0.15)), ("spine_02", (0, 0, -0.11), (0, 0, 0.0))]


def fold(p):
    return np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)


def along(p, a, b):
    return ((fold(p) - a) @ (b - a)) / float((b - a) @ (b - a))


def side_of(bone, side):
    return bone + (".R" if side > 0 else ".L")


def way(d):
    return v3(d) / float(np.linalg.norm(d))


def to_line(p, points, steps=4):
    """Distance from p to a curve, and where on it the nearest place lies, 0 to 1."""
    q = body.curve(points, steps) if len(points) > 2 else v3(points)
    best, where = np.full(len(p), 9.0, F), np.zeros(len(p), F)
    for i in range(len(q) - 1):
        ax = q[i + 1] - q[i]
        t = np.clip(((p - q[i]) @ ax) / max(float(ax @ ax), 1e-9), 0, 1)
        d = length(p - q[i] - np.outer(t, ax))
        k = d < best
        best[k], where[k] = d[k], (i + t[k]) / (len(q) - 1)
    return best, where


def bar(p, points, wide, ragged=0.0):
    """A stripe of fur along the points: widest in the middle, thin at both ends. 0 to 1."""
    d, t = to_line(p, points)
    half = wide * np.sqrt(np.clip(1 - np.abs(t * 2 - 1) ** 2.5, 0, 1))
    return ramp(d + ragged, half + 0.0022, half - 0.0022) * (half > 0.0012)


# ---------------------------------------------------------------- the seat of every pilot: legs, boots and how cloth is held


def trousers_clay(wide=1.0):
    c = Clay()
    c.add(egg((0, 0.01, -0.375), (0.170 * wide, 0.150, 0.095)))
    c.add(limb((0.085, 0.03, -0.375), (0.128, 0.330, -0.365), 0.088 * wide, 0.070 * wide), 0.03)
    c.add(limb((0.128, 0.335, -0.365), (0.130, 0.430, -0.480), 0.070 * wide, 0.060 * wide), 0.03)
    return c


def boots_clay():
    c = Clay()
    c.add(limb((0.130, 0.420, -0.462), (0.130, 0.458, -0.560), 0.068, 0.056))
    c.add(limb((0.130, 0.452, -0.590), (0.134, 0.575, -0.560), 0.050, 0.047), 0.035)
    c.add(egg((0.134, 0.580, -0.556), (0.053, 0.050, 0.043)), 0.02)
    return c.relief(lambda p: near(np.abs(p) * v3((1, 0, 0)) + p * v3((0, 1, 1)), (0.13, 0.49, -0.545), 0.07, 0.8)
                    * np.sin(p[:, 2] * 130 - p[:, 1] * 110) * 0.003)


def sew_trousers(out, trousers):
    cloth.sew(out, trousers, ((-0.25, -0.19, -0.57), (0.25, 0.52, -0.26)), 0.0055,
              lambda p: trousers.dist(p) + 0.014, ((-0.25, -0.19, -0.57), (0.25, 0.52, -0.26)),
              lambda p: ((p[:, 2] < -0.310) | (p[:, 1] > 0.12)) & (along(p, SHIN_A, SHIN_B) < 0.95),
              lambda p: np.maximum(ramp(p[:, 2], -0.335, -0.318) * ramp(p[:, 1], 0.17, 0.12), ramp(along(p, SHIN_A, SHIN_B), 0.62, 0.78)), 7000, -0.22, 1.6)


def sew_top(out, top, trousers, neck, straps, arms):
    """arms: (keep, pin) of the places where the arms come out. neck: (middle, radii) of the opening at the neck."""
    hole = lambda p: length((p - v3(neck[0])) / v3(neck[1]))

    def keep(p):
        return (p[:, 2] > -0.425 + 0.070 * ramp(p[:, 1], 0.02, 0.12)) & (hole(p) >= 1) & arms[0](p)

    def pin(p):
        held = np.maximum.reduce([ramp(np.abs(p[:, 2] - BELT_Z), 0.024, 0.012), ramp(hole(p), 1.16, 1.06), arms[1](p)])
        for line in straps:
            q = body.curve(line, 5)
            q = q - top.grad(q)[0] * top.dist(q)[:, None]
            held = np.maximum(held, ramp(np.sqrt(((p[:, None] - q[None]) ** 2).sum(-1).min(1)), 0.022, 0.012) * 0.9)
        return held

    cloth.sew(out, top, ((-0.49, -0.27, -0.53), (0.49, 0.46, 0.09)), 0.0055, lambda p: np.minimum(top.dist(p) + 0.015, trousers.dist(p) + 0.004),
              ((-0.47, -0.26, -0.55), (0.47, 0.48, 0.09)), keep, pin, 11000, -0.22, 2.0)


SLEEVES = (lambda p: ~((np.abs(p[:, 0]) > 0.25) & (along(p, WRIST_A, WRIST_B) > 0.80)),
           lambda p: (np.abs(p[:, 0]) > 0.25) * ramp(along(p, WRIST_A, WRIST_B), 0.66, 0.74))


# ---------------------------------------------------------------- the figure


class Figure:
    """head, jaw: Clay. eye: middle of the right eyeball, its radius and its turn. lids: (up, bow, slant) of the upper lid's edge open,
    shut and narrowed; low: the same of the lower one. brows: {face: (right, left)}, heights at the nose, over the eye and outside."""

    def __init__(self, name, old, out, size, head, jaw, eye, lids, low, brows, brow=(0.026, 0.092, 0.0095), worn=None, face=None, head_size=1.5, muzzle=0.7):
        self.t0, self.name, self.stem, self.out, self.size = time.time(), name, os.path.splitext(out)[0], out, size
        self.head, self.jaw, self.eye, self.eye_r, self.eye_turn = head, jaw, v3(eye[0]), eye[1], eye[2]
        self.lid_turn = eye[2] @ rot(y=-13)
        self.lid_rows = lids
        self.low_edge = lambda u: low[0] - low[1] * (1 - abs(u) ** 2.2) + low[2] * u
        self.brows, self.brow = brows, brow
        self.worn = worn or {}
        self.face, self.head_size, self.muzzle = face or {}, head_size, muzzle
        self.fur, self.gear, self.eyes, self.glass = [], [], [], []
        self.casts = {}
        self.rig = body.Rig(old)
        for action in list(bpy.data.actions):
            bpy.data.actions.remove(action)

    def say(self, *a):
        print("%s %5.1fs" % (self.name.upper(), time.time() - self.t0), *a, flush=True)

    def place_bone(self, bone, at):
        """The animal's own ears and tail turn about their own roots."""
        clay.only(self.rig.arm)
        bpy.ops.object.mode_set(mode="EDIT")
        b = self.rig.arm.data.edit_bones[bone]
        by = b.tail - b.head
        b.use_connect = False
        b.head = tuple(float(x) for x in at)
        b.tail = b.head + by
        bpy.ops.object.mode_set(mode="OBJECT")
        self.rig.at[bone] = v3(at)

    # ---- parts

    def keep(self, kind, ob, weights, part=0, moves=None, lid=0.0):
        self.rig.bind(ob, weights)
        if part:
            body.tag(ob, part)
        body.tag(ob, next((i + 1 for i, bone in enumerate(self.worn) if bone in weights), 0), "worn")
        p = clay.points(ob.data)
        for k in FACES:
            d = moves[k](p) if moves and k in moves else np.zeros_like(p)
            a = ob.data.attributes.new("m_" + k, "FLOAT_VECTOR", "POINT")
            a.data.foreach_set("vector", np.asarray(d, F).ravel())
        a = ob.data.attributes.new("lid", "FLOAT", "POINT")
        a.data.foreach_set("value", np.full(len(p), float(lid), F))
        kind.append(ob)
        return ob

    def head_weights(self, p):
        neck = ramp(p[:, 2], 0.10, 0.0)
        chest = ramp(p[:, 2], 0.02, -0.05)
        return {"head": 1 - neck, "neck": neck * (1 - chest), "spine_02": chest}

    def torso_weights(self, p, arms=False, soft=0.030):
        at, chain = self.rig.at, list(TORSO)
        if arms:
            for s in (".R", ".L"):
                chain += [(a + s, at[a + s], at[b + s]) for a, b in (("shoulder", "upper_arm"), ("upper_arm", "lower_arm"), ("lower_arm", "hand"))]
        w = self.rig.by_bones(p, chain, soft)
        if arms:
            for s, sg in ((".R", 1), (".L", -1)):
                off = ramp(-p[:, 0] * sg, -0.02, 0.05)
                for k in ("shoulder", "upper_arm", "lower_arm"):
                    w[k + s] = w[k + s] * (1 - off)
        return w

    def hand_weights(self, ob, curl):
        x = clay.points(ob.data)[:, 0]
        return {"hand.R": (1 - curl) * (x > 0), "curl.R": curl * (x > 0), "hand.L": (1 - curl) * (x < 0), "curl.L": curl * (x < 0)}

    def lock(self, root, way_, long_, wide, bend, weights, part=LOCK, flat=0.34):
        """A pointed lock of hair: a flat tapering body that carries short fur of its own."""
        w = way(way_)
        line = np.array([v3(root) + w * long_ * t + v3(bend) * long_ * t * t for t in (-0.12, 0.22, 0.60, 1.0)], F)
        ob = body.tube("lock", line, [wide * k for k in (0.70, 1.0, 0.66, 0.03)], 6, flat=flat)
        run = np.gradient(line, axis=0)
        a = ob.data.attributes.new("way", "FLOAT_VECTOR", "POINT")
        a.data.foreach_set("vector", np.repeat(run / length(run)[:, None], 6, 0).astype(F).ravel())
        return self.keep(self.fur, ob, weights, part, self.face)

    def on(self, solid, at, lift=0.0):
        """The nearest place on a solid, and the way out there."""
        q = v3(at)[None]
        for _ in range(10):
            n, slope = solid.grad(q)
            q = q - n * np.clip(solid.dist(q) / np.maximum(slope, 0.3), -0.05, 0.05)[:, None]
        n = solid.grad(q, 0.012 if isinstance(solid, clay.Cast) else 0.0015)[0][0]
        return q[0] + n * lift, n

    def round_ear(self, side, base, tip, look, wide, deep, rows=11, cols=11, square=0.62, base_wide=0.62):
        """A rounded, cupped ear. wide: its half width at the widest; deep: how hollow; square: how blunt its end is."""
        base, tip = v3(base), v3(tip)
        up, tall = way(tip - base), float(np.linalg.norm(tip - base))
        look = v3(look) - up * float(v3(look) @ up)
        look = way(look)
        out = np.cross(look, up)
        back, front = [], []
        for i in range(rows):
            v = 1 - (1 - i / (rows - 1)) ** 1.5  # rows close up towards the tip, so its edge is round
            k = max(0.0, 1 - max(0.0, (v - 0.42) / 0.58) ** 2) ** square
            half = wide * k * (base_wide + (1 - base_wide) * math.sin(min(1.0, v / 0.42) * math.pi / 2)) + 0.0012
            mid = base + up * tall * v - look * deep * 0.5 * math.sin(math.pi * v)
            for j in range(cols):
                u = j / (cols - 1) * 2 - 1
                a = u * math.radians(72)
                q = mid + out * math.sin(a) / math.sin(math.radians(72)) * half - look * (math.cos(a) - 0.31) * deep * (half / wide)
                rim = 1 - abs(u) ** 4
                back.append(q)
                front.append(q + look * 0.010 * rim * (1 - v ** 6))
        pts = np.array(back + front, F)
        pts[:, 0] *= side
        n = rows * cols
        f = body.net((rows, cols)) + [tuple(n + k for k in q[::-1]) for q in body.net((rows, cols))]
        for i in range(rows - 1):
            for j in (0, cols - 1):
                a, b = i * cols + j, (i + 1) * cols + j
                f.append((a, b, b + n, a + n))
        f += [((rows - 1) * cols + j, (rows - 1) * cols + j + 1, n + (rows - 1) * cols + j + 1, n + (rows - 1) * cols + j) for j in range(cols - 1)]
        ob = body.outward(body.obj("ear", pts, f))
        inside = ob.data.attributes.new("inside", "FLOAT", "POINT")
        inside.data.foreach_set("value", np.concatenate([np.zeros(n, F), [
            float((1 - ramp(np.array([abs(j / (cols - 1) * 2 - 1)]), 0.62, 0.90)[0]) * (1 - ramp(np.array([1 - (1 - i / (rows - 1)) ** 1.5]), 0.75, 0.92)[0])) for i in range(rows) for j in range(cols)]]))
        far = clay.points(ob.data) * v3((side, 1, 1)) - base
        self.keep(self.fur, ob, {"head": 1 - ramp(far @ up, 0.0, 0.035), side_of("ear", side): ramp(far @ up, 0.0, 0.035)}, EAR)
        return ob

    def tail(self, line, radii, sides=12, steps=4, joint=0.42):
        """A tail along the points, on two bones that part at `joint` of its length."""
        pts = body.curve(line, steps)
        t = np.linspace(0, len(radii) - 1, len(pts))
        ob = body.tube("tail", pts, np.interp(t, range(len(radii)), radii), sides)
        run = np.repeat(t / t.max(), sides).astype(F)
        ob.data.attributes.new("run", "FLOAT", "POINT").data.foreach_set("value", run)
        ways = np.gradient(pts, axis=0)
        self.tail_line, self.tail_way = pts, ways / length(ways)[:, None]
        self.keep(self.fur, ob, {"pelvis": ramp(run, 0.10, 0.0), "tail.01": ramp(run, 0.0, 0.10) * ramp(run, joint + 0.13, joint - 0.13), "tail.02": ramp(run, joint - 0.13, joint + 0.13)}, TAIL)
        return ob

    def legs(self, trousers_faces=1100, boot_faces=850):
        trousers, self.casts[SLACKS] = cloth.wear("trousers", self.stem + "_trousers.npz", trousers_faces)
        self.keep(self.gear, trousers, {"pelvis": 1.0}, SLACKS)
        boots_ = boots_clay()
        self.keep(self.gear, boots_.mesh("boots", (-0.22, 0.32, -0.67), (0.22, 0.66, -0.38), 0.0045, boot_faces), {"pelvis": 1.0}, BOOT)
        turn = [math.tau * k / 16 for k in range(16)]
        for s in (1, -1):
            pts = [((0.132 + 0.044 * math.cos(a) * w) * s, 0.515 + 0.112 * math.sin(a) * w, -0.628 + z + 0.10 * max(0, 0.112 * math.sin(a)))
                   for w, z in ((0.92, 0.0), (1.04, 0.006), (1.04, 0.026), (0.94, 0.034)) for a in turn]
            self.keep(self.gear, body.outward(body.obj("sole", pts, body.net((4, 16), close_u=True) + [tuple(range(16))[::-1], tuple(range(48, 64))])), {"pelvis": 1.0}, SOLE)
            for t in (0.0, 1.0):
                m, top = body.frame((0, 0.36, -0.93)), v3((0.130, 0.428 + 0.030 * t, -0.482 - 0.055 * t))
                ring = [(top + m @ v3((0.075 * math.cos(a), 0.075 * math.sin(a), 0))) * v3((s, 1, 1)) for a in turn[::2]]
                self.keep(self.gear, body.strap("bootstrap", boots_, ring, 0.020, 0.006, 2, loop=True), {"pelvis": 1.0}, STRAP)

    def top(self, quads, solid, arms=True):
        ob, self.casts[CLOTH] = cloth.wear("top", self.stem + "_top.npz", quads)
        self.solid_top = solid
        return self.keep(self.gear, ob, self.torso_weights(clay.points(ob.data), arms), CLOTH)

    def strap(self, line, wide, thick, part=STRAP, weights=None, steps=6, loop=False, solid=None):
        ob = body.strap("strap", solid or self.solid_top, line, wide, thick, steps, loop=loop)
        return self.keep(self.gear, ob, weights or self.torso_weights(clay.points(ob.data)), part)

    def belt(self, wide=0.056):
        self.strap([(0.21 * math.sin(a), 0.18 * math.cos(a), BELT_Z) for a in [math.tau * k / 12 for k in range(12)]], wide, 0.014, weights={"pelvis": 0.6, "spine_01": 0.4}, steps=3, loop=True)

    def buckle(self, at, out, w, h, bone, thick=0.0045, part=BRASS):
        m, c, pts = body.frame(out), v3(at), []
        for x, y in ((-1, -0.7), (-0.7, -1), (0.7, -1), (1, -0.7), (1, 0.7), (0.7, 1), (-0.7, 1), (-1, 0.7)):
            q = c + m @ v3((x * w / 2, y * h / 2, 0))
            o = way(q - c)
            pts += [q + (o * math.cos(t) + m[:, 2] * math.sin(t)) * thick for t in [math.tau * a / 5 for a in range(5)]]
        self.keep(self.gear, body.outward(body.obj("buckle", pts, body.net((8, 5), close_u=True, close_v=True))), bone, part)
        self.keep(self.gear, body.tube("tongue", [c - m[:, 0] * w * 0.5, c + m[:, 0] * w * 0.5], [thick * 0.8] * 2, 5), bone, part)

    def pouch(self, at, size=(0.028, 0.040, 0.036), faces=200):
        q, n = self.on(self.casts[CLOTH], at, 0.026)
        m = body.frame(n)[:, [2, 0, 1]]
        one = Clay(False).add(block(q, size, 0.012, m)).add(block(q + n * 0.010 + v3((0, 0, size[2] * 0.56)), (size[0] - 0.002, size[1] + 0.003, size[2] * 0.5), 0.008, m), 0.003)
        self.keep(self.gear, one.mesh("pouch", q - 0.08, q + 0.08, 0.004, faces), {"pelvis": 0.7, "spine_01": 0.3}, STRAP)

    # ---- eyes

    def lid_edges(self):
        return [lambda u, r=r: r[0] + r[1] * (1 - abs(u) ** 2.2) + r[2] * u for r in self.lid_rows]

    def lid_angles(self, q):
        """Where on the eyeball a point of the right half lies: from the nose (-1) outward (1), and degrees above the middle."""
        d = (q - self.eye) @ np.asarray(self.lid_turn, F)
        d = d / np.maximum(length(d), 1e-6)[:, None]
        return np.clip(np.degrees(np.arctan2(d[:, 0], d[:, 1])) / 82, -1, 1), np.degrees(np.arcsin(np.clip(d[:, 2], -1, 1)))

    def _lids(self, s):
        """Upper and lower lid: (mesh, shut offsets, squint offsets) of each."""
        open_, shut, half = self.lid_edges()
        out = []
        for edges, far in (((open_, shut, half), 84), ((self.low_edge, lambda u: shut(u) - 1.0, lambda u: -2 - 5 * (1 - abs(u) ** 2.2) + 6 * u), -72)):
            made = []
            for e in edges:
                v, f = body.ball_patch("lid", self.eye, self.eye_r + 0.0010, self.lid_turn, 82, e, lambda u: far, cols=13, rows=6)
                made.append(np.array(v, F) * v3((s, 1, 1)))
            ob = body.obj("lid", made[0], f)
            me = ob.data
            if np.dot(np.array(me.polygons[30].normal), made[0][me.polygons[30].vertices[0]] - self.eye * v3((s, 1, 1))) < 0:
                me.flip_normals()
            out.append((ob, made[1] - made[0], made[2] - made[0]))
        return out

    def _lash(self, s):
        """One clean dark edge on the upper lid, with the lid's own shut and squint offsets."""
        made, kept = [], None
        for edge in self.lid_edges():
            line = body.ball_patch("lash", self.eye, self.eye_r + 0.0020, self.lid_turn, 80, edge, edge, cols=15, rows=2)[0][:15]
            ob = body.tube("lash", line, [0.0011 + 0.0022 * (1 - abs(u) ** 2.2) ** 0.6 for u in np.linspace(-1, 1, 15)], 5)
            made.append(clay.points(ob.data) * v3((s, 1, 1)))
            if kept is None:
                kept = ob
            else:
                bpy.data.objects.remove(ob)
        put(kept.data, made[0])
        return body.outward(kept), made[1] - made[0], made[2] - made[0]

    def _brow(self, s, heights):
        """A tapering strip of hair flat on the forehead. Every face has its own places, all laid on the same skull."""
        x0, wide, thick = self.brow
        cols, t = 13, np.linspace(0, 1, 13)
        bend = np.polyfit((0.0, 0.55, 1.0), heights, 2)
        x, z, slope = x0 + wide * t, np.polyval(bend, t), np.polyval(np.polyder(bend), t) / wide
        half = thick * (1 - 0.80 * t ** 2.2) * np.sqrt(np.clip(t / 0.09 + 0.25, 0, 1))
        across = np.stack([-slope, np.ones(cols)], 1) / np.sqrt(1 + slope ** 2)[:, None]
        rows, deep = [], np.arange(0.24, -0.06, -0.001)
        for a, h in ((-1.0, -0.0030), (-0.72, 0.0036), (0.0, 0.0056), (0.72, 0.0036), (1.0, -0.0030)):
            px, pz = x + across[:, 0] * a * half, z + across[:, 1] * a * half
            ask = np.stack([np.repeat(px, len(deep)), np.tile(deep, cols), np.repeat(pz, len(deep))], 1).astype(F)
            solid = self.head.dist(ask).reshape(cols, -1) < 0
            y, met = deep[np.argmax(solid, 1)], solid.any(1)
            soft = np.polyval(np.polyfit(t[met], y[met], 3 if met.all() else 2), t)  # it bridges the hollow over the eye and never dips into it
            at = np.stack([px, np.maximum(np.where(met, y, soft), soft - 0.004), pz], 1).astype(F)
            rows.append(at + self.head.grad(at, 0.006)[0] * h)
        return np.stack(rows, 1).reshape(-1, 3) * v3((s, 1, 1))

    def _eyeball(self, s):
        at, flip = self.eye * v3((s, 1, 1)), np.diag(v3((s, 1, 1)))
        turn, rows, uv, rings, sides = flip @ self.eye_turn @ flip, [], [], 9, 22
        for i in range(rings):
            a = math.radians(82) * i / (rings - 1)
            for b in [math.tau * k / sides for k in range(sides)]:
                rows.append(at + turn @ (v3((math.sin(a) * math.cos(b), math.cos(a), math.sin(a) * math.sin(b))) * self.eye_r))
                uv.append((0.5 + a / math.pi * math.cos(b), 0.5 + a / math.pi * math.sin(b)))
        ob = body.obj("eye", rows, body.net((rings, sides), close_u=True), uv)
        me = ob.data
        if np.dot(np.array(me.polygons[60].normal), v3(rows[me.polygons[60].vertices[0]]) - at) < 0:
            me.flip_normals()
        return ob

    def sight(self, glad=0.5):
        """Eyeballs, lids, lashes and brows of both sides. glad: how far a grin narrows the eyes."""
        r = self.eye_r / 0.056
        for s in (1, -1):
            for kind, part, (ob, shut, sq) in (*((self.fur, LID, row) for row in self._lids(s)), (self.gear, LINER, self._lash(s))):
                self.keep(kind, ob, {"head": 1.0}, part, {"blink": lambda p, d=shut: d, "wince_squint": lambda p, d=sq: d, "cheer_grin": lambda p, d=sq: d * glad,
                                                          "brace_grimace": lambda p, d=sq: d * 0.6, "species_quirk": lambda p, d=sq, k=s: d * (-0.15 if k < 0 else 0.55)}, lid=1.0)
            # Halfway down a lid takes the straight way and would cut through the eyeball: the ball draws in under it.
            draw_in = lambda by, m=self.eye * v3((s, 1, 1)): lambda p: (m - p) * (by * r / self.eye_r)
            self.keep(self.eyes, self._eyeball(s), {"head": 1.0}, 0, {"blink": draw_in(0.0095), "wince_squint": draw_in(0.0020), "cheer_grin": draw_in(0.0010),
                                                                      "brace_grimace": draw_in(0.0012), "species_quirk": draw_in(0.0010)}, lid=1.0)
            k = 0 if s > 0 else 1
            at = self._brow(s, self.brows["rest"][k])
            ob = body.obj("brow", at, body.net((13, 5)))
            if np.mean([f.normal[1] for f in ob.data.polygons]) < 0:
                ob.data.flip_normals()
            self.keep(self.fur, ob, {"head": 1.0}, BROW, {f: (lambda p, d=self._brow(s, self.brows[f][k]) - at: d) for f in FACES}, lid=0.5)

    def whiskers(self, rows, thick=0.0012, steps=9):
        """rows: (root, way, length) of the right side. The smile bends skin; a whisker only moves with its root."""
        for s in (1, -1):
            for root, w, ln in rows:
                root, w = v3(root) * v3((s, 1, 1)), way(v3(w) * v3((s, 1, 1)))
                root = root + self.smile(root[None])[0]
                line = [root + w * ln * t + v3((0, -0.02, -0.022)) * t * t for t in np.linspace(0, 1, steps)]
                self.keep(self.gear, body.tube("whisker", line, np.linspace(thick, thick * 0.4, steps), 3, cap=False), {"snout": 1.0}, CLAW, lid=1.0)

    # ---- from many parts to one figure

    def dress(self):
        """Joins the parts, lays out the paper for the paint and measures how open every place is to the sky."""
        self.FUR, self.GEAR, self.EYES = body.join(self.fur, "FurBase"), body.join(self.gear, "Gear"), body.join(self.eyes, "Eyes")
        self.GLASS = body.join(self.glass, "Lenses") if self.glass else None
        for ob in (self.FUR, self.EYES, self.GLASS):
            if ob is not None:
                ob.data.shade_smooth()
        body.smooth(self.GEAR, 48)
        if not self.size:
            return
        for ob, small, margin, angle in ((self.GEAR, (SLACKS, BOOT, SOLE), 0.003, 66), (self.FUR, (), 0.004, 75)):
            part = np.empty(len(ob.data.polygons), np.int32)
            ob.data.attributes["part"].data.foreach_get("value", part)
            ob.data.attributes.new("big", "FLOAT", "FACE").data.foreach_set("value", np.where(np.isin(part, small), 0.7, 1.0).astype(F))
            body.unwrap(ob, margin, angle, "big")
        # The brows move, so they throw no baked shade.
        still = self.FUR.copy()
        still.data = self.FUR.data.copy()
        hairy = np.empty(len(still.data.polygons), np.int32)
        still.data.attributes["part"].data.foreach_get("value", hairy)
        bm = bmesh.new()
        bm.from_mesh(still.data)
        bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[bm.faces[i] for i in np.flatnonzero(hairy == BROW)], context="FACES")
        bm.to_mesh(still.data)
        bm.free()
        self.fur_ao, self.gear_ao = [clay.shade([still, self.GEAR], clay.points(ob.data), clay.normals(ob.data), 28, 0.20) for ob in (self.FUR, self.GEAR)]
        bpy.data.objects.remove(still)
        self.say("light")

    def vertex(self, sheet, name, wide=1):
        a = self.FUR.data.attributes.get(name)
        v = np.zeros(len(self.FUR.data.vertices) * wide, F)
        if a is not None:
            a.data.foreach_get("value" if wide == 1 else "vector", v)
        return sheet.vertex(v if wide == 1 else v.reshape(-1, wide))

    def paint_fur(self, coat, guides, lean=0.85, lock_long=0.030):
        """coat(sheet, q, soft): (linear colour, length of the hair in metres). guides: (place, way) the hair is combed, right half."""
        sheet = bake.Sheet(self.FUR, self.size, "part")
        p, n, tag = sheet.p, sheet.n, sheet.tag
        soft = (noise(p, 0.012) - 0.5) * 0.009 + (noise(p, 0.035) - 0.5) * 0.010
        sheet.inside, sheet.run, sheet.way = self.vertex(sheet, "inside"), self.vertex(sheet, "run"), self.vertex(sheet, "way", 3)
        ao = sheet.vertex(self.fur_ao)
        ao = np.where(tag == TAIL, 0.75 + 0.25 * ao, ao)
        ao = np.where(np.isin(tag, (HEAD, JAW)) & (p[:, 2] < 0.20), 0.45 + 0.55 * ao, ao)  # the cheeks hang in the shade of the head as it is
        col, ln = coat(sheet, fold(p), soft)
        all_guides = [(v3(at) * v3((s, 1, 1)), v3(w) * v3((s, 1, 1))) for at, w in guides for s in (1, -1)]
        comb = clay.flow(p, n, all_guides, 0.075)
        k = tag == TAIL
        if k.any():
            at = np.argmin(((p[k][:, None] - self.tail_line[None]) ** 2).sum(-1), 1)
            w = self.tail_way[at]
            comb[k] = w - n[k] * np.einsum("ij,ij->i", w, n[k])[:, None]
        k = tag == LOCK
        comb[k] = sheet.way[k]
        across = np.cross(n, comb)
        comb = comb + across * (noise(p, 0.030) - 0.5)[:, None] * 0.9
        k = tag == WOOL
        comb[k] = across[k] * (noise(p, 0.014)[k] * 4 - 2)[:, None] + comb[k] * (noise(p + 5, 0.014)[k] * 4 - 2)[:, None]
        comb = comb / np.maximum(length(comb), 1e-6)[:, None] * np.where(k, 0.55, lean)[:, None]
        # Streaks that run with the hair: fine noise averaged along the comb.
        streak, broad = np.zeros(len(p), F), np.zeros(len(p), F)
        for i in range(-5, 6):
            streak += noise(p + comb * i * 0.0035, 0.0045) / 11
            broad += noise(p + comb * i * 0.010, 0.013) / 11
        streak = np.where(k, 0.5 + (noise(p, 0.010) - 0.5) * 1.2, (streak - 0.5) * 2.6 + (broad - 0.5) * 1.5 + 0.5)
        col = col * np.clip(0.95 + 0.14 * streak, 0.86, 1.14)[:, None]
        hair = np.isin(tag, (HEAD, TAIL, ARM))
        ln = np.where(hair, ln * np.clip(1 + (broad - 0.5) * 1.8, 0.65, 1.30), ln)  # locks, not a lawn
        pale = ramp(col[:, 2], 0.22, 0.45) * np.isin(tag, (HEAD, JAW, LOCK, WOOL))
        ao = ao + (1 - ao) * 0.65 * pale  # pale fur under the head is in the shade already
        col = col * (0.80 + 0.20 * ao)[:, None]
        flow = np.stack([np.einsum("ij,ij->i", comb, sheet.t) * 0.5 + 0.5, np.einsum("ij,ij->i", comb, sheet.b) * 0.5 + 0.5, np.clip(ln / 0.064, 0, 1), ao], 1)
        bake.save(sheet.image(col), self.stem + "_fur_c.png", True)
        bake.save(sheet.image(flow, 0.5), self.stem + "_fur_f.png")
        self.say("fur painted")

    def lips(self, p, q, mix, soot, corner, at_mouth, front=0.200, thick=0.0058):
        """The mouth on the front of the muzzle: a short line under the nose and a curve to each corner, then the dark inside of the lip."""
        on = ramp(p[:, 1], front, front + 0.022)
        curve = np.interp(q[:, 0], *at_mouth)
        off = np.minimum(np.hypot(q[:, 2] - curve, np.maximum(q[:, 0] - corner, 0)), np.hypot(q[:, 0], np.maximum(np.maximum(at_mouth[1][0] - q[:, 2], q[:, 2] - at_mouth[1][0] - 0.018), 0)))
        thin = 0.0025 * ramp(q[:, 0], 0.03, 0.06)
        mix = lay(mix, soot, ramp(off, thick + 0.0030 - thin, thick - thin) * on * 0.95)
        gap = self.jaw.dist(p)
        mix = lay(mix, soot, ramp(np.abs(gap), 0.0075, 0.0040) * ramp(p[:, 1], front - 0.06, front - 0.03) * ramp(q[:, 0], corner + 0.002, corner - 0.008) * 0.95)
        return lay(mix, soot, ramp(gap, 0.0, -0.004) * on)

    def lid_paint(self, sheet, q, skin, soot, upper):
        """The lower lid wears the coat behind a narrow dark edge, the upper one is coat too: seen in a blink, not at rest."""
        u, high = self.lid_angles(q)
        low = self.low_edge(u)
        lower = (high < (low + self.lid_edges()[0](u)) / 2)[:, None]
        return np.where(lower, lay(skin, soot, ramp(high, low - 9, low - 6)), upper).astype(F), 0.0020 * ramp(length(q - self.eye) - self.eye_r, 0.0056, 0.0074)

    def paint_gear(self, looks, special=None):
        """looks: {part: (colour, worn colour, wear, gloss)}. special(sheet, q, col, rough, shine): what only this pilot wears."""
        sheet = bake.Sheet(self.GEAR, self.size * 2, "part")
        p, n, q, me = sheet.p, sheet.n, fold(sheet.p), self.GEAR.data
        ao = sheet.vertex(self.gear_ao)
        gp, gn = clay.points(me), clay.normals(me)
        # how sharp an edge sticks out: worn there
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
        sheet.edge, sheet.grime = edge, grime

        def grey(name, metres):
            g = bake.lay_scan(name, "Diffuse", p, n, metres).mean(1)
            return g / max(float(g.mean()), 1e-4)

        weave, hide, oil = np.clip(grey("denim_fabric", 0.16), 0.5, 1.6), np.clip(grey("brown_leather", 0.22), 0.45, 1.7), srgb("2f241b")
        col, rgh, met = np.zeros_like(p), np.full(len(p), 0.8, F), np.zeros(len(p), F)
        for part, (colour, worn, wear, gloss) in looks.items():
            k, c, w = sheet.tag == part, srgb(colour), srgb(worn)
            if not k.any():
                continue
            if part in CLOTHS:
                top = ramp(n[:, 2], 0.1, 0.9) * ramp(p[:, 2], -0.25, -0.05)
                c = lay(np.outer(weave, c), w, np.clip(top * 0.40 + edge * 0.55 * (0.4 + grime) + ramp(grime, 0.55, 0.8) * 0.18, 0, 0.75) * wear)
                cuffs = ramp(p[:, 1], 0.27, 0.36) * (q[:, 0] > 0.25)
                c = lay(c, oil, np.clip(cuffs * 0.55 + ramp(p[:, 2], -0.30, -0.40) * 0.5, 0, 1) * (0.35 + grime * 0.8))
                r = gloss - 0.10 * edge
            elif part in METALS:
                c = lay(np.outer(0.75 + 0.5 * grime, c), w, edge * wear)
                c = lay(c, srgb("4a3a22" if part == BRASS else "5a3a26"), ramp(ao, 0.75, 0.35) * 0.7 + ramp(grime, 0.55, 0.8) * 0.45)
                r, met[k] = np.clip(gloss + 0.33 * ramp(grime, 0.45, 0.8) - 0.12 * edge, 0.16, 1), 0.92
            elif part in LEATHERS:
                c = lay(np.outer(hide, c), w, np.clip(edge * wear + ramp(grime, 0.6, 0.85) * 0.22, 0, 0.85))
                c, r = lay(c, oil, ramp(ao, 0.55, 0.25) * 0.6), gloss + 0.18 * grime - 0.12 * edge
            else:
                c, r = lay(np.outer(0.80 + 0.4 * grime, c), w, np.clip(noise(p, 0.012) * wear, 0, 1)), np.full(len(p), gloss, F)
            col[k], rgh[k] = c[k], r[k]
        if special:
            special(sheet, q, col, rgh, met)
        ao[sheet.tag == TOOTH] = 1.0
        col *= (0.45 + 0.55 * ao)[:, None]
        true = n.copy()
        for part, cast in self.casts.items():
            k = sheet.tag == part
            t = cast.find(p[k])[1]
            true[k] = np.where((np.einsum("ij,ij->i", t, n[k]) < -0.2)[:, None], n[k], t)  # the turned-in side of a hem keeps its own

        def height(at, m):
            h, woven, skin = np.zeros(len(at), F), np.isin(sheet.tag, CLOTHS), np.isin(sheet.tag, LEATHERS)
            h[woven] += bake.lay_scan("denim_fabric", "Diffuse", at[woven], m[woven], 0.16).mean(1) * 0.0010
            h[skin] += bake.lay_scan("brown_leather", "Displacement", at[skin], m[skin], 0.11)[:, 0] * 0.0011 + noise(at[skin], 0.016) * 0.0011
            k = np.isin(sheet.tag, METALS)
            h[k] += noise(at[k], 0.010) * 0.0005
            k = np.isin(sheet.tag, (NOSE, SKIN))
            h[k] += noise(at[k], 0.0030) * 0.0007
            return h

        bake.save(sheet.image(col), self.stem + "_gear_c.png", True)
        bake.save(sheet.image(np.stack([ao, rgh, met], 1), 1.0), self.stem + "_gear_m.png")
        bake.save(sheet.image(sheet.bend(height, true_n=true), 0.5), self.stem + "_gear_n.png")
        self.say("gear painted")

    # ---- faces

    def set_faces(self, corner, cheek, smile=(0.012, 0.024, 0.008), grin=1.0, more=None):
        """corner: where a mouth's corner lies, cheek: the middle of the cheek. smile: how far back and up at rest, and the cheek's lift."""
        def lips(p, back, up):
            k = near(fold(p), corner, 0.075, 0.85)
            return np.stack([np.sign(p[:, 0]) * k * 0.35 * back, -k * back, k * up], 1)

        def cheeks(p, up):
            return np.stack([np.zeros(len(p), F), np.zeros(len(p), F), near(fold(p), cheek, 0.075, 0.85) * up], 1)

        self.smile = lambda p: lips(p, smile[0], smile[1]) + cheeks(p, smile[2])
        self.face.update({"blink": lambda p: np.zeros_like(p), "wince_squint": lambda p: cheeks(p, 0.012), "cheer_grin": lambda p: lips(p, 0.008, 0.016 * grin) + cheeks(p, 0.016),
                          "brace_grimace": lambda p: lips(p, 0.010, 0.012), "shout_open": lambda p: lips(p, 0.004, 0.008),
                          "species_quirk": lambda p: lips(p, 0.004, 0.012) * (p[:, 0] > 0)[:, None]})
        self.face.update(more or {})

    def jaws(self, shout=24, grin=4, grimace=3, pivot=(0, 0.045, 0.105)):
        return {k: (lambda p, a=a: body.turn_about(p, v3(pivot), (1, 0, 0), -a, ramp(p[:, 1], 0.03, 0.11))) for k, a in (("shout_open", shout), ("cheer_grin", grin), ("brace_grimace", grimace))}

    def finish(self, narrow=(0.0, -0.22)):
        """One mesh with four surfaces, its six faces, on its bones, with its moves. narrow: how far each eye is wider (below 0) at rest."""
        surfaces = [(self.GEAR, "gear"), (self.FUR, "fur"), (self.EYES, "eye")] + ([(self.GLASS, "lens")] if self.GLASS else [])
        for ob, name in surfaces:
            body.slot(ob, name)
            if ob.data.uv_layers.active is None:
                ob.data.uv_layers.new(name="UVMap")
            ob.data.uv_layers.active.name = "UVMap"
        pilot, *off = body.split(body.join([ob for ob, _name in surfaces], "Pilot"), "worn", self.worn.values())
        co = clay.points(pilot.data)
        lidded = np.zeros(len(co), F)
        pilot.data.attributes["lid"].data.foreach_get("value", lidded)
        co = co + self.smile(co) * (lidded == 0)[:, None]  # 1 is a part of the eye or a whisker, 0.5 the hair of a brow: both have their own places
        at_rest = np.empty(len(co) * 3, F)
        pilot.data.attributes["m_wince_squint"].data.foreach_get("vector", at_rest)
        at_rest = at_rest.reshape(-1, 3) * ((lidded == 1) * np.where(co[:, 0] > 0, *narrow))[:, None]
        co = co + at_rest
        # A cub's muzzle: everything ahead of the eyes stands closer. Hands are further out to the side.
        face = (np.abs(co[:, 0]) < 0.26) & (co[:, 2] > 0.02)
        co[:, 1] -= np.maximum(co[:, 1] - 0.150, 0) * (1 - self.muzzle) * ramp(co[:, 2], 0.285, 0.245) * face
        # Legs drawn up, so the boots stand on the deck and not in the hull.
        leg = ramp(co[:, 1], 0.18, 0.28) * (np.abs(co[:, 0]) < 0.24) * (co[:, 2] < -0.25)
        shin, boot = np.clip(-0.36 - co[:, 2], 0, 0.14), np.maximum(-0.50 - co[:, 2], 0)
        co[:, 2] += leg * (shin * 0.90 + boot * 0.30)
        co[:, 1] -= leg * np.maximum(co[:, 1] - 0.20, 0) * 0.45
        put(pilot.data, co)
        pilot.shape_key_add(name="Basis")
        for k in FACES:
            d = np.empty(len(co) * 3, F)
            pilot.data.attributes["m_" + k].data.foreach_get("vector", d)
            if k in ("blink", "wince_squint"):
                d -= at_rest.ravel()  # both close the lid all the way from where it rests
            key = pilot.shape_key_add(name=k)
            key.value = 0.0  # Blender starts a new one at 1 and the exporter writes that down
            key.data.foreach_set("co", (co + d.reshape(-1, 3)).ravel())
        for ob in (pilot, *off):
            for a in list(ob.data.attributes):
                if a.name.startswith("m_") or a.name in ("part", "worn", "big", "inside", "run", "lid", "way"):
                    ob.data.attributes.remove(a)
            self.rig.finish(ob)
        for ob in list(bpy.data.objects):
            if ob.type == "MESH" and ob not in (pilot, *off):
                bpy.data.objects.remove(ob)
        body.export(self.out)
        self.say("done")
