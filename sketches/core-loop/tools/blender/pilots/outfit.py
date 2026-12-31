"""What Kest and Patch have in common: how a seated figure is dressed, given eyes, painted and written down.

A recipe makes a Figure, hands it the clay of its animal and calls the steps in order. Rig space: +X the pilot's right, +Y ahead, +Z up.
Heads are drawn at 1 and leave at HEAD, about the head's own joint, so the skeleton in the file already has its true size.
"""
import math
import os
import sys
import time

import bmesh
import bpy
import numpy as np

import bake
import body
import clay
import cloth
from body import FACES
from clay import Clay, F, block, egg, lay, length, limb, near, noise, ramp, rot, srgb, v3

CANVAS, STRAP, GLOVE, TROUSER, BOOT, SOLE, BRASS, STEEL, SKIN, NOSE, LINER, HORN, TONGUE, PIT, VANE, CLAW, CORD, TRIM = range(1, 19)
CLOTH, LEATHER, METAL = (CANVAS, TROUSER, TRIM), (STRAP, GLOVE, BOOT), (BRASS, STEEL)
SKULL, JAW, EAR, TAIL, WOOL, LID, LOCK, BROW, BREAST = range(1, 10)
DECK = -0.546  # where the ball's deck lies for a figure that is drawn before the game grows it


def fold(p):
    return np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1)


def side_of(bone, side):
    return bone + (".R" if side > 0 else ".L")


def mirrored(points_, side):
    return [v3(q) * v3((side, 1, 1)) for q in points_]


def on(solid, at, lift=0.0, soft=0.0015):
    """The place on a solid nearest to `at`, and the way the solid faces there."""
    q = v3(at)[None]
    for _ in range(12):
        n, slope = solid.grad(q)
        q = q - n * np.clip(solid.dist(q) / np.maximum(slope, 0.3), -0.05, 0.05)[:, None]
    n = solid.grad(q, soft)[0]
    return q[0] + n[0] * lift, n[0]


class Eye:
    """One round eye with lids. edges: the upper lid open, shut and squinting as (height, bow, slant); low: the lower one."""

    def __init__(self, at, radius, turn, edges, low, tilt=-13, reach=82):
        self.at, self.r, self.turn, self.reach = v3(at), radius, turn, reach
        self.lid_turn = turn @ rot(y=tilt)
        arch = lambda u: 1 - abs(u) ** 2.2
        self.edges = [lambda u, e=e: e[0] + e[1] * arch(u) + e[2] * u for e in edges]
        self.low = lambda u: low[0] + low[1] * arch(u) + low[2] * u
        self.half_low = lambda u: -2 - 5 * arch(u) + 6 * u

    def angles(self, q):
        """Where on the ball a point of the right half lies: -1 at the nose to 1 outward, and degrees above the middle."""
        d = (q - self.at) @ np.asarray(self.lid_turn, F)
        d = d / np.maximum(length(d), 1e-6)[:, None]
        return np.clip(np.degrees(np.arctan2(d[:, 0], d[:, 1])) / self.reach, -1, 1), np.degrees(np.arcsin(np.clip(d[:, 2], -1, 1)))

    def lids(self, side):
        shut = self.edges[1]
        out = []
        for edge, closed, half, far in ((self.edges[0], shut, self.edges[2], 84), (self.low, lambda u: shut(u) - 1.0, self.half_low, -72)):
            made = []
            for e in (edge, closed, half):
                v, f = body.ball_patch("lid", self.at, self.r + 0.0012, self.lid_turn, self.reach, e, lambda u: far, cols=15, rows=6)
                made.append(np.array(v, F) * v3((side, 1, 1)))
            ob = body.obj("lid", made[0], f)
            face = ob.data.polygons[40]
            if np.dot(np.array(face.normal), made[0][face.vertices[0]] - self.at * v3((side, 1, 1))) < 0:
                ob.data.flip_normals()
            out.append((ob, made[1] - made[0], made[2] - made[0]))
        return out

    def lash(self, side, thick=0.0020):
        arch, made, kept = lambda u: 1 - abs(u) ** 2.2, [], None
        for edge in self.edges:
            line = body.ball_patch("lash", self.at, self.r + 0.0020, self.lid_turn, self.reach - 2, edge, edge, cols=17, rows=2)[0][:17]
            ob = body.tube("lash", line, [0.0010 + thick * arch(u) ** 0.6 for u in np.linspace(-1, 1, 17)], 6)
            made.append(clay.points(ob.data) * v3((side, 1, 1)))
            if kept is None:
                kept = ob
            else:
                bpy.data.objects.remove(ob)
        clay.put(kept.data, made[0])
        return body.outward(kept), made[1] - made[0], made[2] - made[0]

    def ball(self, side):
        at, flip = self.at * v3((side, 1, 1)), np.diag(v3((side, 1, 1)))
        turn, rows, uv, rings, sides = flip @ self.turn @ flip, [], [], 11, 26
        for i in range(rings):
            a = math.radians(82) * i / (rings - 1)
            for k in range(sides):
                b = math.tau * k / sides
                rows.append(at + turn @ (v3((math.sin(a) * math.cos(b), math.cos(a), math.sin(a) * math.sin(b))) * self.r))
                uv.append((0.5 + a / math.pi * math.cos(b), 0.5 + a / math.pi * math.sin(b)))
        ob = body.obj("eye", rows, body.net((rings, sides), close_u=True), uv)
        face = ob.data.polygons[60]
        if np.dot(np.array(face.normal), v3(rows[face.vertices[0]]) - at) < 0:
            ob.data.flip_normals()
        return ob


class Figure:
    def __init__(self, name, head_size, joints, extra=(), worn=None):
        args = sys.argv[sys.argv.index("--") + 1:]
        self.name, self.head_size, self.worn, self.t0 = name, head_size, worn or {}, time.time()
        self.sewing = args[1] if args[0] == "sew" else ""
        self.old, self.out = (None, args[2]) if self.sewing else args[:2]
        self.size = int(args[2]) if len(args) > 2 and not self.sewing else 1024
        self.grey = "grey" in args
        self.stem = os.path.splitext(self.out)[0]
        self.kinds = {"fur": [], "gear": [], "eye": [], "lens": []}
        self.joints, self.extra = joints, extra

    def say(self, *words):
        print("%s %5.1fs" % (self.name.upper(), time.time() - self.t0), *words, flush=True)

    # ------------------------------------------------------------ skeleton

    def seat(self):
        """The game's seated skeleton with this animal's own head and loose joints, and without the old clips."""
        self.rig = rig = body.Rig(self.old)
        rig.arm.animation_data_clear()
        for action in list(bpy.data.actions):
            bpy.data.actions.remove(action)
        for b in rig.arm.pose.bones:
            b.matrix_basis.identity()
        for bone, at in self.joints.items():
            rig.at[bone] = v3(at)
        for bone, parent, at in self.extra:
            rig.add(bone, parent, at)
        self.at = rig.at
        self.under_head = {b.name for b in rig.arm.data.bones["head"].children_recursive}
        self._place_joints(1.0)

    def _place_joints(self, size):
        clay.only(self.rig.arm)
        bpy.ops.object.mode_set(mode="EDIT")
        middle = self.at["head"]
        for b in self.rig.arm.data.edit_bones:
            at = v3(self.at[b.name])
            if b.name in self.under_head:
                at = middle + (at - middle) * size
            b.head, b.tail, b.roll = at.tolist(), (at + v3((0, 0.05, 0))).tolist(), 0.0
        bpy.ops.object.mode_set(mode="OBJECT")

    # ------------------------------------------------------------ parts

    @staticmethod
    def net(solid, name, lo, hi, cell, quads):
        """The solid as an even net. Small bodies fail at one count and pass at the next."""
        last = RuntimeError(f"{name}: no net tried")
        for grow in (1.0, 1.15, 1.35, 1.6, 0.85):
            before = set(bpy.data.objects)
            try:
                return solid.mesh(name, lo, hi, cell, round(quads * grow))
            except RuntimeError as why:
                for ob in set(bpy.data.objects) - before:
                    bpy.data.objects.remove(ob)
                last = why
        raise last

    def keep(self, kind, ob, weights, part=0, moves=None, lid=0.0):
        self.rig.bind(ob, weights)
        if part:
            body.tag(ob, part)
        body.tag(ob, next((i + 1 for i, bone in enumerate(self.worn) if bone in weights), 0), "worn")
        p = clay.points(ob.data)
        for k in FACES:
            d = moves[k](p) if moves and k in moves else np.zeros_like(p)
            ob.data.attributes.new("m_" + k, "FLOAT_VECTOR", "POINT").data.foreach_set("vector", np.asarray(d, F).ravel())
        ob.data.attributes.new("lid", "FLOAT", "POINT").data.foreach_set("value", np.full(len(p), float(lid), F))
        self.kinds[kind].append(ob)
        return ob

    def lock(self, root, way, long_, wide, bend, weights, moves=None, flat=0.34, part=LOCK):
        """A pointed lock: a flat tapering body that carries short fur of its own."""
        way = v3(way) / np.linalg.norm(way)
        line = np.array([v3(root) + way * long_ * t + v3(bend) * long_ * t * t for t in (-0.12, 0.18, 0.48, 0.76, 1.0)], F)
        ob = body.tube("lock", line, [wide * k for k in (0.70, 1.0, 0.78, 0.42, 0.03)], 6, flat=flat)
        run = np.gradient(line, axis=0)
        ob.data.attributes.new("way", "FLOAT_VECTOR", "POINT").data.foreach_set("vector", np.repeat(run / length(run)[:, None], 6, 0).astype(F).ravel())
        return self.keep("fur", ob, weights, part, moves)

    def vane(self, root, way, up, long_, wide, weights, look, droop=0.10, blunt=0.75, cup=0.16, rows=8, bow=0.0, thick=0.0035):
        """One feather: a thin cupped blade. `leaf` tells the paint where on it a texel lies: along, across, and which look."""
        way = v3(way) / np.linalg.norm(way)
        side = np.cross(way, v3(up))
        side /= np.linalg.norm(side)
        up, cols, pts, leaf = np.cross(side, way), 5, [], []
        for face in (1, -1):
            for t in np.linspace(0, 1, rows):
                half = wide * 0.5 * min(1.0, 0.32 + t * 2.6) * max(0.0, 1 - max(0.0, (t - blunt) / (1 - blunt)) ** 2.2) ** 0.5 + 0.0012
                mid = v3(root) + way * long_ * t - up * droop * long_ * t * t + side * bow * long_ * t * t
                for a in np.linspace(-1, 1, cols):
                    pts.append(mid + side * a * half + up * (-cup * half * a * a + face * thick * (1 - 0.75 * abs(a)) * (1 - 0.6 * t)))
                    leaf.append((t, a, look))
        n = rows * cols
        faces = body.net((rows, cols)) + [tuple(n + k for k in q[::-1]) for q in body.net((rows, cols))]
        rim = [i * cols for i in range(rows)] + [(rows - 1) * cols + j for j in range(1, cols)] + [i * cols + cols - 1 for i in range(rows - 2, -1, -1)] + list(range(cols - 2, 0, -1))
        faces += [(a, b, b + n, a + n) for a, b in zip(rim, rim[1:] + rim[:1])]
        ob = body.outward(body.obj("vane", pts, faces))
        ob.data.attributes.new("leaf", "FLOAT_VECTOR", "POINT").data.foreach_set("vector", np.array(leaf, F).ravel())
        if callable(weights):
            weights = weights(clay.points(ob.data), np.array(leaf, F))
        return self.keep("gear", ob, weights, VANE)

    # ------------------------------------------------------------ clothes

    def sew(self, jacket, trousers, keep, pin, box=((-0.48, -0.25, -0.53), (0.48, 0.45, 0.08))):
        """Hangs one piece when the recipe was started for that, and ends there."""
        if not self.sewing:
            return
        if self.sewing == "jacket":
            cloth.sew(self.stem + "_jacket.npz", jacket, box, 0.0055, lambda p: np.minimum(jacket.dist(p) + 0.015, trousers.dist(p) + 0.004), box, keep, pin, 11000, -0.22, 2.0)
        else:
            box = ((-0.26, -0.20, -0.58), (0.26, 0.42, -0.25))
            cuff = lambda p: ((fold(p) - KNEE) @ (ANKLE - KNEE)) / float((ANKLE - KNEE) @ (ANKLE - KNEE))
            cloth.sew(self.stem + "_trousers.npz", trousers, box, 0.0055, lambda p: trousers.dist(p) + 0.014, box,
                      lambda p: ((p[:, 2] < -0.315) | (p[:, 1] > 0.12)) & ((cuff(p) < 0.80) | (p[:, 1] < 0.20)),
                      lambda p: np.maximum(ramp(p[:, 2], -0.340, -0.322) * ramp(p[:, 1], 0.17, 0.12), ramp(cuff(p), 0.50, 0.68) * (p[:, 1] > 0.2)), 7000, -0.20, 1.6)
        sys.exit(0)

    def dress(self, quads=(3000, 1300)):
        self.jacket, self.jacket_cast = cloth.wear("jacket", self.stem + "_jacket.npz", quads[0])
        self.keep("gear", self.jacket, self.jacket_weights(clay.points(self.jacket.data)), CANVAS)
        self.trousers, self.trouser_cast = cloth.wear("trousers", self.stem + "_trousers.npz", quads[1])
        self.keep("gear", self.trousers, self.leg_weights(self.trousers), TROUSER)

    SPINE = [("pelvis", (0, 0, -0.40), (0, 0, -0.29)), ("spine_01", (0, 0, -0.25), (0, 0, -0.15)), ("spine_02", (0, 0, -0.11), (0, 0, 0.0))]

    def jacket_weights(self, p):
        arms = [(a + s, self.at[a + s], self.at[b + s]) for s in (".R", ".L") for a, b in (("shoulder", "upper_arm"), ("upper_arm", "lower_arm"), ("lower_arm", "hand"))]
        w = self.rig.by_bones(p, self.SPINE + arms, 0.030)
        for s, sign in ((".R", 1), (".L", -1)):
            off = ramp(-p[:, 0] * sign, -0.02, 0.05)
            for k in ("shoulder", "upper_arm", "lower_arm"):
                w[k + s] = w[k + s] * (1 - off)
        return w

    def torso_weights(self, ob):
        return self.rig.by_bones(clay.points(ob.data), self.SPINE, 0.030)

    def leg_weights(self, ob):
        """The feet stand on the deck and stay there while the hips move over them."""
        p = clay.points(ob.data)
        planted = np.maximum(ramp(p[:, 1], 0.12, 0.27), ramp(p[:, 2], -0.44, -0.48) * ramp(p[:, 1], 0.15, 0.22))
        return {"root": planted, "pelvis": 1 - planted}

    def head_weights(self, p, top=0.10, foot=0.0):
        neck = ramp(p[:, 2], top, foot)
        chest = ramp(p[:, 2], foot + 0.02, foot - 0.05)
        return {"head": 1 - neck, "neck": neck * (1 - chest), "spine_02": chest}

    def strap(self, line, wide, thick, part=STRAP, weights=None, loop=False, steps=6, solid=None):
        ob = body.strap("strap", solid or self.jacket_clay, line, wide, thick, steps, loop=loop)
        return self.keep("gear", ob, weights or self.torso_weights(ob), part)

    def on_jacket(self, at, lift):
        return on(self.jacket_cast, at, lift, 0.012)

    def buckle(self, at, way, w, h, weights, bar=0.0045, part=BRASS):
        m, c = body.frame(way), v3(at)
        ring, pts = [c + m @ v3((x * w / 2, y * h / 2, 0)) for x, y in ((-1, -0.7), (-0.7, -1), (0.7, -1), (1, -0.7), (1, 0.7), (0.7, 1), (-0.7, 1), (-1, 0.7))], []
        for q in ring:
            o = (q - c) / np.linalg.norm(q - c)
            pts += [q + (o * math.cos(t) + m[:, 2] * math.sin(t)) * bar for t in [math.tau * a / 6 for a in range(6)]]
        self.keep("gear", body.outward(body.obj("buckle", pts, body.net((8, 6), close_u=True, close_v=True))), weights, part)
        self.keep("gear", body.tube("tongue", [c - m[:, 0] * w * 0.5, c + m[:, 0] * w * 0.5], [bar * 0.8] * 2, 6), weights, part)

    def lathe(self, at, way, rows, weights, part, sides=20):
        return self.keep("gear", body.lathe("lathe", v3(at), way, rows, sides), weights, part)

    def pouch(self, at, weights, size=1.0, part=STRAP):
        q, n = self.on_jacket(at, 0.024 * size)
        m = body.frame(n)[:, [2, 0, 1]]
        bag = Clay(False).add(block(q, (0.028 * size, 0.040 * size, 0.036 * size), 0.012 * size, m)).add(
            block(q + n * 0.010 * size + v3((0, 0, 0.020 * size)), (0.026 * size, 0.043 * size, 0.018 * size), 0.008 * size, m), 0.003)
        self.keep("gear", self.net(bag, "pouch", q - 0.08 * size, q + 0.08 * size, 0.004, 200), weights, part)

    def boots(self):
        solid = Clay()
        solid.add(limb(ANKLE + v3((0, -0.002, 0.050)), ANKLE + v3((0, 0.004, -0.016)), 0.064, 0.054))
        solid.add(limb(ANKLE + v3((0, 0.008, -0.040)), ANKLE + v3((0.006, 0.108, -0.034)), 0.046, 0.045), 0.035)
        solid.add(egg(ANKLE + v3((0.006, 0.116, -0.030)), (0.053, 0.048, 0.043)), 0.02)
        solid.relief(lambda p: near(fold(p), ANKLE + v3((0, 0.04, 0)), 0.06, 0.8) * np.sin(p[:, 2] * 130 - p[:, 1] * 110) * 0.003)
        self.keep("gear", self.net(solid, "boots", (-0.24, 0.20, -0.56), (0.24, 0.52, -0.36), 0.0045, 900), {"root": 1.0}, BOOT)
        for s in (1, -1):
            c = ANKLE + v3((0.004, 0.052, 0))
            pts = [((c[0] + 0.046 * math.cos(a) * w) * s, c[1] + 0.112 * math.sin(a) * w, DECK + z)
                   for w, z in ((0.92, 0.0), (1.04, 0.005), (1.04, 0.020), (0.94, 0.028)) for a in [math.tau * k / 18 for k in range(18)]]
            self.keep("gear", body.outward(body.obj("sole", pts, body.net((4, 18), close_u=True) + [tuple(range(18))[::-1], tuple(range(54, 72))])), {"root": 1.0}, SOLE)
            m, top = body.frame((0, 0.05, -1)), ANKLE + v3((0, -0.002, 0.030))
            ring = mirrored([top + m @ v3((0.075 * math.cos(a), 0.075 * math.sin(a), 0)) for a in [math.tau * k / 9 for k in range(9)]], s)
            self.strap(ring, 0.020, 0.006, weights={"root": 1.0}, loop=True, steps=3, solid=solid)

    def eyes(self, eye, faces, lash=0.0020, lid_part=LID):
        """faces: for each face, how far the lid goes toward its squint, for the right and the left eye."""
        self.eye = eye
        for s in (1, -1):
            line, line_shut, line_half = eye.lash(s, lash)
            rows = [("fur", lid_part, *row) for row in eye.lids(s)] + [("gear", LINER, line, line_shut, line_half)]
            share = {k: v[0 if s > 0 else 1] for k, v in faces.items()}
            for kind, part, ob, shut, half in rows:
                moves = {k: (lambda p, d=half, by=by: d * by) for k, by in share.items()}
                self.keep(kind, ob, {"head": 1.0}, part, moves | {"blink": lambda p, d=shut: d, "wince_squint": lambda p, d=half: d}, lid=1.0)
            # Halfway down a lid takes the straight way and would cut through the eyeball: the ball draws in under it.
            draw = lambda by, m=eye.at * v3((s, 1, 1)): lambda p: (m - p) * (by / 0.056)
            self.keep("eye", eye.ball(s), {"head": 1.0}, 0, {"blink": draw(0.0090), "wince_squint": draw(0.0018)} | {k: draw(0.0012) for k in share}, lid=1.0)

    def brows(self, solid, heights, start, long_, thick, lift=0.0, taper=2.0):
        """A strip on the forehead. heights: {face: ((nose, middle, outside) right, left)}; every face lays it anew on the same skull."""
        t, cols = np.linspace(0, 1, 15), 15

        def strip(side, row):
            bend = np.polyfit((0.0, 0.55, 1.0), row, 2)
            x, z, slope = start + long_ * t, np.polyval(bend, t), np.polyval(np.polyder(bend), t) / long_
            half = thick * (1 - 0.86 * t ** taper) * np.sqrt(np.clip(t / 0.09 + 0.25, 0, 1))
            across = np.stack([-slope, np.ones(cols)], 1) / np.sqrt(1 + slope ** 2)[:, None]
            rows, deep = [], np.arange(0.24, -0.06, -0.001)
            for a, h in ((-1.0, -0.0030), (-0.72, 0.0040), (0.0, 0.0062), (0.72, 0.0040), (1.0, -0.0030)):
                px, pz = x + across[:, 0] * a * half, z + across[:, 1] * a * half
                ask = np.stack([np.repeat(px, len(deep)), np.tile(deep, cols), np.repeat(pz, len(deep))], 1).astype(F)
                inside = solid.dist(ask).reshape(cols, -1) < 0
                y, met = deep[np.argmax(inside, 1)], inside.any(1)
                soft = np.polyval(np.polyfit(t[met], y[met], 3 if met.all() else 2), t)
                at = np.stack([px, np.maximum(np.where(met, y, soft), soft - 0.010), pz], 1).astype(F)
                rows.append(at + solid.grad(at, 0.006)[0] * (h + lift))
            return np.stack(rows, 1).reshape(-1, 3) * v3((side, 1, 1))

        for s in (1, -1):
            k = 0 if s > 0 else 1
            rest = strip(s, heights["rest"][k])
            ob = body.obj("brow", rest, body.net((cols, 5)))
            if np.mean([f.normal[1] for f in ob.data.polygons]) < 0:
                ob.data.flip_normals()
            self.keep("fur", ob, {"head": 1.0}, BROW, {f: (lambda p, d=strip(s, heights[f][k]) - rest: d) for f in FACES}, lid=0.5)

    # ------------------------------------------------------------ joining, light and paint

    def join(self, small=(TROUSER, BOOT, SOLE), fine=()):
        """One furred and one hard body, unwrapped, each with the open sky at its points."""
        k = self.kinds
        if self.grey:
            count = {}
            for ob in k["fur"] + k["gear"] + k["eye"] + k["lens"]:
                key = ob.name.split(".")[0]
                count[key] = count.get(key, 0) + sum(len(f.vertices) - 2 for f in ob.data.polygons)
            self.say(sorted(count.items(), key=lambda row: -row[1]))
        self.fur, self.gear = body.join(k["fur"], "FurBase"), body.join(k["gear"], "Gear")
        self.soft = [body.join(k["eye"], "Eyes")] + ([body.join(k["lens"], "Lenses")] if k["lens"] else [])
        for ob in [self.fur] + self.soft:
            ob.data.shade_smooth()
        body.smooth(self.gear, 48)
        for ob, margin, angle in ((self.gear, 0.003, 66), (self.fur, 0.004, 75)):
            tag = self.tags(ob)
            size = np.ones(len(tag), F)
            if ob is self.gear:
                size = np.where(np.isin(tag, small), 0.7, np.where(np.isin(tag, fine), 1.4, 1.0)).astype(F)
            ob.data.attributes.new("big", "FLOAT", "FACE").data.foreach_set("value", size)
            body.unwrap(ob, margin, angle, "big")
        self.say("unwrapped", {o.name: sum(len(f.vertices) - 2 for f in o.data.polygons) for o in [self.fur, self.gear, *self.soft]})
        # What moves throws no baked shade: it would stay behind as a crumpled patch.
        still = self.fur.copy()
        still.data = self.fur.data.copy()
        moving = self.tags(still)
        bm = bmesh.new()
        bm.from_mesh(still.data)
        bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[bm.faces[i] for i in np.flatnonzero(moving == BROW)], context="FACES")
        bm.to_mesh(still.data)
        bm.free()
        self.sky = {ob.name: clay.shade([still, self.gear], clay.points(ob.data), clay.normals(ob.data), 24, 0.20) for ob in (self.fur, self.gear)}
        bpy.data.objects.remove(still)
        self.say("light")

    @staticmethod
    def tags(ob, name="part"):
        out = np.zeros(len(ob.data.polygons), np.int32)
        if ob.data.attributes.get(name):
            ob.data.attributes[name].data.foreach_get("value", out)
        return out

    @staticmethod
    def vectors(ob, name):
        out = np.zeros(len(ob.data.vertices) * 3, F)
        if ob.data.attributes.get(name):
            ob.data.attributes[name].data.foreach_get("vector", out)
        return out.reshape(-1, 3)

    def fur_sheet(self):
        sheet = bake.Sheet(self.fur, self.size, "part")
        sheet.sky, sheet.way = sheet.vertex(self.sky["FurBase"]), sheet.vertex(self.vectors(self.fur, "way"))
        return sheet

    def fur_done(self, sheet, col, long_, comb, lean=0.80, streaks=0.14, tips=None, curly=()):
        """Lays streaks along the comb and writes colour and flow. long_: metres of hair; 0.064 is the most the shader knows."""
        p, wool = sheet.p, np.isin(sheet.tag, curly)
        side = np.cross(sheet.n, comb)
        comb = comb + side * (noise(p, 0.030) - 0.5)[:, None] * 0.9
        comb[wool] = side[wool] * (noise(p, 0.014)[wool] * 4 - 2)[:, None] + comb[wool] * (noise(p + 5, 0.014)[wool] * 4 - 2)[:, None]
        comb = comb / np.maximum(length(comb), 1e-6)[:, None] * np.where(wool, 0.55, lean)[:, None]
        streak, broad = np.zeros(len(p), F), np.zeros(len(p), F)
        for k in range(-5, 6):
            streak += noise(p + comb * k * 0.0035, 0.0045) / 11
            broad += noise(p + comb * k * 0.010, 0.013) / 11
        streak = np.where(wool, 0.5 + (noise(p, 0.010) - 0.5) * 1.2, (streak - 0.5) * 2.6 + (broad - 0.5) * 1.5 + 0.5)
        col = col * np.clip(1 - streaks * 0.36 + streaks * streak, 0.80, 1.20)[:, None]
        if tips is not None:
            col = lay(col, tips[0], np.clip((streak - 0.55) * 0.5, 0, 0.16) * np.isin(sheet.tag, tips[1]))
        long_ = long_ * np.where(np.isin(sheet.tag, (SKULL, BREAST)), np.clip(1 + (broad - 0.5) * 1.8, 0.65, 1.30), 1.0)
        col = col * (0.80 + 0.20 * sheet.sky)[:, None]
        flow = np.stack([np.einsum("ij,ij->i", comb, sheet.t) * 0.5 + 0.5, np.einsum("ij,ij->i", comb, sheet.b) * 0.5 + 0.5, np.clip(long_ / 0.064, 0, 1), sheet.sky], 1)
        os.makedirs(os.path.dirname(self.out), exist_ok=True)
        bake.save(sheet.image(col), self.stem + "_fur_c.png", True)
        bake.save(sheet.image(flow, 0.5), self.stem + "_fur_f.png")
        self.say("fur painted")

    def paint_gear(self, hues, own=None):
        """hues: {part: how it is made}. own(s): the recipe's last word; it changes s.col, s.rough, s.metal and s.sky in place."""
        s = bake.Sheet(self.gear, self.size * 2, "part")
        p, n, me = s.p, s.n, self.gear.data
        s.sky, s.leaf = s.vertex(self.sky["Gear"]), s.vertex(self.vectors(self.gear, "leaf"))
        # how sharp an edge sticks out: worn there
        gp, gn, ed = clay.points(me), clay.normals(me), np.empty(len(me.edges) * 2, np.int32)
        me.edges.foreach_get("vertices", ed)
        ed = ed.reshape(-1, 2)
        gap = gp[ed[:, 1]] - gp[ed[:, 0]]
        gap /= np.maximum(length(gap), 1e-5)[:, None]
        bend, count = np.zeros(len(gp), F), np.zeros(len(gp), F)
        np.add.at(bend, ed[:, 0], -np.einsum("ij,ij->i", gap, gn[ed[:, 0]]))
        np.add.at(bend, ed[:, 1], np.einsum("ij,ij->i", gap, gn[ed[:, 1]]))
        np.add.at(count, ed.ravel(), 1)
        s.edge = np.clip(s.vertex(bend / np.maximum(count, 1)) * 2.2, 0, 1)
        s.grime = noise(p, 0.040) * 0.6 + noise(p, 0.013) * 0.4
        s.col, s.rough, s.metal = np.full_like(p, 0.4), np.full(len(p), 0.8, F), np.zeros(len(p), F)

        def scan(name, metres):
            g = bake.lay_scan(name, "Diffuse", p, n, metres).mean(1)
            return g / max(float(g.mean()), 1e-4)

        weave, hide = scan("denim_fabric", 0.16), scan("brown_leather", 0.22)
        s.weave, s.oil = weave, srgb("3a2c20")
        for part, how in hues.items():
            k = s.tag == part
            if not k.any():
                continue
            edge, grime, sky = s.edge, s.grime, s.sky
            if part in CLOTH:
                c = np.outer(np.clip(weave, 0.5, 1.6), srgb(how[0]))
                top = ramp(n[:, 2], 0.1, 0.9) * ramp(p[:, 2], -0.25, -0.05)
                c = lay(c, srgb(how[1]), np.clip(top * 0.35 + edge * 0.55 * (0.4 + grime) + ramp(grime, 0.55, 0.8) * 0.20, 0, 0.75))
                c = lay(c, s.oil, np.clip(ramp(p[:, 2], -0.30, -0.42) * 0.45 + 0.10, 0, 1) * (0.35 + grime * 0.8))
                rough = 0.88 - 0.10 * edge
            elif part in LEATHER:
                c = lay(np.outer(np.clip(hide, 0.45, 1.7), srgb(how[0])), srgb(how[1]), np.clip(edge * 0.85 + ramp(grime, 0.6, 0.85) * 0.22, 0, 0.85))
                c, rough = lay(c, s.oil, ramp(sky, 0.55, 0.25) * 0.6), 0.52 + 0.18 * grime - 0.12 * edge
            elif part in METAL:
                c = lay(np.outer(0.75 + 0.5 * grime, srgb(how[0])), srgb(how[1]), edge * 0.8)
                c = lay(c, srgb(how[2]), ramp(sky, 0.75, 0.35) * 0.8 + ramp(grime, 0.55, 0.8) * 0.45)
                rough, s.metal[k] = np.clip(0.34 + 0.35 * ramp(grime, 0.45, 0.8) - 0.12 * edge, 0.16, 1), 0.92
            else:
                c = lay(np.tile(srgb(how[0]), (len(p), 1)).astype(F), srgb(how[1]), noise(p, 0.012) * 0.55 + ramp(sky, 0.75, 0.35) * 0.4)
                rough = how[2] + 0.12 * noise(p, 0.006)
            s.col[k], s.rough[k] = c[k], np.broadcast_to(rough, len(p))[k]
        if own is not None:
            own(s)
        true = n.copy()
        for part, cast in ((CANVAS, self.jacket_cast), (TROUSER, self.trouser_cast)):
            k = s.tag == part
            true[k] = cast.find(p[k])[1]
            flip = np.einsum("ij,ij->i", true[k], n[k]) < -0.2  # the turned-in side of a hem
            true[k] = np.where(flip[:, None], n[k], true[k])

        def height(q, m):
            h = np.zeros(len(q), F)
            woven, tanned = np.isin(s.tag, CLOTH), np.isin(s.tag, LEATHER)
            h[woven] += bake.lay_scan("denim_fabric", "Diffuse", q[woven], m[woven], 0.16).mean(1) * 0.0010
            h[tanned] += bake.lay_scan("brown_leather", "Displacement", q[tanned], m[tanned], 0.11)[:, 0] * 0.0011 + noise(q[tanned], 0.016) * 0.0011
            for parts, grain, high in ((METAL, 0.010, 0.0005), ((NOSE, SKIN), 0.0030, 0.0007), ((HORN,), 0.0060, 0.0002)):
                k = np.isin(s.tag, parts)
                h[k] += noise(q[k], grain) * high
            return h + (self.relief(q, s) if self.relief else 0.0)

        s.col *= (0.45 + 0.55 * s.sky)[:, None]
        bake.save(s.image(s.col), self.stem + "_gear_c.png", True)
        bake.save(s.image(np.stack([s.sky, s.rough, s.metal], 1), 1.0), self.stem + "_gear_m.png")
        bake.save(s.image(s.bend(height, true_n=true), 0.5), self.stem + "_gear_n.png")
        self.say("gear painted")

    relief = None

    # ------------------------------------------------------------ one pilot

    def finish(self, rest=None, clips=None):
        """rest(p): how the face stands when nothing plays. clips: acting.Stage, which writes the movements."""
        names = ["gear", "fur", "eye", "lens"]
        for ob, name in zip([self.gear, self.fur, *self.soft], names):
            body.slot(ob, name)
            if name in ("eye", "lens"):
                own = ob.data.uv_layers.active or ob.data.uv_layers.new(name="UVMap")
                own.name = "UVMap"
        whole = body.join([self.gear, self.fur, *self.soft], "Pilot")
        co = clay.points(whole.data)
        lidded = np.zeros(len(co), F)
        whole.data.attributes["lid"].data.foreach_get("value", lidded)
        moves = {k: self.vectors(whole, "m_" + k) for k in FACES}
        if rest is not None:
            co = co + rest(co) * (lidded == 0)[:, None]
        # The head leaves at its true size, every point by its share of the head, just as the joints do.
        heads = [i for i, g in enumerate(whole.vertex_groups) if g.name == "head" or g.name in self.under_head]
        share = np.zeros(len(co), F)
        for v in whole.data.vertices:
            share[v.index] = sum(g.weight for g in v.groups if g.group in heads)
        grow = share[:, None] * (self.head_size - 1)
        co = co + grow * (co - self.at["head"])
        clay.put(whole.data, co)
        for k in FACES:
            whole.data.attributes["m_" + k].data.foreach_set("vector", (moves[k] * (1 + grow)).ravel())
        self._place_joints(self.head_size)
        whole, *off = body.split(whole, "worn", self.worn.values()) if self.worn else [whole]
        co = clay.points(whole.data)
        moves = {k: self.vectors(whole, "m_" + k) for k in FACES}
        whole.shape_key_add(name="Basis")
        for k in FACES:
            key = whole.shape_key_add(name=k)
            key.value = 0.0  # Blender starts a new one at 1 and the exporter writes that down
            key.data.foreach_set("co", (co + moves[k]).ravel())
        own = ("part", "worn", "big", "lid", "way", "leaf")
        for ob in (whole, *off):
            for name in [a.name for a in ob.data.attributes if a.name.startswith("m_") or a.name in own]:
                ob.data.attributes.remove(ob.data.attributes[name])
            self.rig.finish(ob)
        if clips is not None:
            clips.play(self.rig.arm)
        body.export(self.out)
        self.say("done")


# Hips, knees and ankles of a figure that sits low, its feet on the deck.
HIP, KNEE, ANKLE = v3((0.085, 0.010, -0.395)), v3((0.142, 0.245, -0.352)), v3((0.142, 0.272, -0.462))


def trousers_clay(wide=1.0):
    c = Clay()
    c.add(egg((0, 0.005, -0.385), (0.172 * wide, 0.150, 0.100)))
    c.add(limb(HIP, KNEE, 0.092 * wide, 0.072 * wide), 0.03)
    c.add(limb(KNEE, ANKLE, 0.072 * wide, 0.060 * wide), 0.03)
    return c


def jacket_clay(chest=1.0, sleeve=1.0, belly=0.0):
    c = Clay()
    c.add(limb((0, -0.012, -0.34), (0, -0.012, -0.12), 0.165 * chest, 0.156 * chest, flat=0.80, up=(0, 1, 0)))
    c.add(egg((0, 0.035 + belly, -0.26), (0.135 * chest, 0.125, 0.12)), 0.05)
    c.add(limb((0, -0.012, -0.085), (0.185, 0.0, -0.092), 0.105, 0.078 * sleeve), 0.06)
    c.add(limb((0.20, 0.008, -0.095), ELBOW, 0.076 * sleeve, 0.060 * sleeve), 0.045, "arm")
    c.add(limb(ELBOW, WRIST, 0.060 * sleeve, 0.047 * sleeve), 0.03, "arm")
    c.add(egg((0, 0.005, -0.365), (0.186 * chest, 0.162, 0.100)), 0.05)
    return c


ELBOW, WRIST = v3((0.352, 0.222, -0.128)), v3((0.330, 0.360, 0.008))


def sleeve_at(p):
    """How far along the forearm, 0 at the elbow and 1 at the wrist."""
    return ((fold(p) - ELBOW) @ (WRIST - ELBOW)) / float((WRIST - ELBOW) @ (WRIST - ELBOW))


def held_by(solid, lines):
    """1 where a strap presses the cloth down."""
    runs = []
    for line in lines:
        q = body.curve(line, 5)
        runs.append(q - solid.grad(q)[0] * solid.dist(q)[:, None])
    runs = np.concatenate(runs)
    return lambda p: ramp(np.sqrt(((p[:, None] - runs[None]) ** 2).sum(-1).min(1)), 0.022, 0.012) * 0.9
