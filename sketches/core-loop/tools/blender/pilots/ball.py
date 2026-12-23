"""The ball a pilot drives: a glass dome over a steel hull, both level, carried between two running wheels.

blender -b -P ball.py -- <pilot> <out glb>

Pilot space: +X the pilot's right (the axle), +Y ahead, +Z up, ball radius 1 m. Nodes in the file:
  Rims, Keel        turn with the roll: the two wheels that stand on the ground, and a roller about its own axle
  Level, Hull       stay level; the cowl doors of the hull swing in the shader
  Glass             the dome
  Hook, HookDrum, HookArm, HookClaw, Gun   run round the weapon ring
  vent_1..3         flaps on the back of the crown: origin on the hinge, a positive turn about X closes, a negative one opens
  Door0..9          where each door hangs: origin on the hinge, X along it
  Lamp, Tin1, Tin2 and the names in MARKS   where the lamp burns, the tins stand and later parts bolt on
Vertex data for character_metal.gdshader: COLOR = coat colour (linear) and kind, UV = worn edge and open sky,
UV2 = door number and whether this point swings with it.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

import body
import clay
from clay import F, length, noise, only, points, srgb, v3

PAINT, STEEL, BRASS, GLAZE, HIDE, LAMP, TREAD, BAR = 0.0, 0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875
WIDE, TALL, ROUND = 0.975, 0.985, 2.15  # the ball is a little fuller at the shoulders than a sphere
BELT_Z = -0.12
RIM_X, RIM_W = 0.607, 0.112  # the wheels stand outside the bowl and just clear of the pilot's ears
# Middle and half length of each dark place on a wheel in degrees, from ahead over the top. The shader paints them, and has
# the same list. A pale wheel with a single dark stretch: that still shows which way it turns at full speed, where even
# marks would seem to stand still or run backwards.
DARKS = ((20, 1.8), (98, 1.8), (215, 34), (305, 1.8))
# Raised bars across each wheel, unevenly spaced for the same reason. The shader sinks them as the wheel speeds up.
BARS = (6, 34, 59, 85, 112, 141, 166, 195, 226, 254, 281, 318, 341)
RING_R, RING_Z = 1.018, -0.165  # tight against the belt: this is a ball, not a saucer
BUILT_R = 1.135  # the carriages below are drawn for a ring of this radius and moved in
LAMP_AT = (0.0, -0.02, 0.865)
FRONT_LAMP_AT = (0.0, 0.36, 0.765)  # a second, smaller one ahead of the face
# Where things bolt on later. The names are shared with everyone who builds a part; hook and gun need the ring's path free.
MARKS = {"Lamp": LAMP_AT, "Tin1": (0.57, -0.25, -0.345), "Tin2": (0.49, -0.03, -0.345), "lunch": (0.49, -0.03, -0.345),
         "turn_1": (-0.78, -0.42, 0.34), "turn_2": (0.78, -0.42, 0.34), "turn_3": (0.0, 0.0, 1.0),
         "turn_4_l": (-0.86, 0.10, -0.42), "turn_4_r": (0.86, 0.10, -0.42),
         "pair_a": (-0.20, -0.86, -0.57), "pair_b": (0.20, -0.86, -0.57), "guard_ring": (0.0, 0.0, 0.80),
         "carry": (-0.68, -0.68, -0.40), "lamp_front": (0.0, 0.88, -0.47),
         "digits_l": (-0.76, -0.54, -0.44), "digits_r": (0.76, -0.54, -0.44)}

LOOKS = {
    "sable": {"coat": "3f7a78", "plate": "c3d8c8", "trim": "ad8748", "hide": "6b3d22", "lining": "2f3534", "boom": "9fa8a3", "yoke": "insulators", "vents": False},
}


class Kit:
    """Parts of one node, each with its colour and kind."""

    def __init__(self, name):
        self.name, self.obs, self.dice = name, [], np.random.default_rng(len(name) * 7)

    def put(self, ob, colour, kind, petal=-1, bevel=0.0, flat=40):
        me = ob.data
        if bevel > 0:
            bm = bmesh.new()
            bm.from_mesh(me)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            sharp = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(32)]
            bmesh.ops.bevel(bm, geom=sharp, offset=bevel, segments=1, profile=0.5, affect="EDGES", clamp_overlap=True)
            bm.to_mesh(me)
            bm.free()
        n = len(me.vertices)
        # No two fittings are equally clean: some brass has gone brown, some steel dark.
        tone = srgb(colour) if isinstance(colour, str) else v3(colour)
        if kind == BRASS:
            age = self.dice.choice([0.0, 0.25, 0.65, 0.85])
            tone = tone * (1 - age) + srgb("4b3520") * age
        elif kind == STEEL:
            tone = tone * self.dice.uniform(0.72, 1.05)
        for key, value, size in (("tone", np.append(tone, kind), 4),
                                 ("petal", v3((petal, 1.0 if petal >= 0 else 0.0)), 2)):
            a = me.attributes.new(key, "FLOAT_COLOR" if size == 4 else "FLOAT2", "POINT")
            a.data.foreach_set("color" if size == 4 else "vector", np.tile(np.asarray(value, F), n))
        body.smooth(ob, flat)
        self.obs.append(ob)
        return ob


def ring(name, profile, sides=72, axis="x", at=(0, 0, 0)):
    """A closed profile of (radius, height) turned round an axis."""
    rows = []
    for k in range(sides):
        a = math.tau * k / sides
        for r, h in profile:
            rows.append({"x": (h, r * math.cos(a), r * math.sin(a)), "z": (r * math.cos(a), r * math.sin(a), h)}[axis])
    rows = np.array(rows, F) + v3(at)
    return body.outward(body.obj(name, rows, body.net((sides, len(profile)), close_u=True, close_v=True)))


def box(name, at, half, turn=None):
    p = np.array([(x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)], F) * v3(half)
    if turn is not None:
        p = p @ np.asarray(turn, F).T
    f = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    return body.outward(body.obj(name, p + v3(at), f))


def rivet(at, way, r=0.012, h=0.008):
    return body.lathe("rivet", at, way, [(r, -0.002), (r * 0.92, h * 0.55), (r * 0.5, h), (0.0, h * 1.08)], 7)


def hexbolt(at, way, r=0.018, h=0.014):
    return body.lathe("bolt", at, way, [(r, -0.002), (r, h * 0.8), (r * 0.82, h), (0.0, h)], 6)


def round_x(a, x, r):
    return v3((x, r * math.cos(a), r * math.sin(a)))


def sheet(name, spot, us, vs, thick):
    """A bent plate with a real thickness: spot(u, v) -> outer point, pushed in along the ball's radius."""
    outer = np.array([spot(u, v) for v in vs for u in us], F)
    inner = outer * (1 - thick / length(outer))[:, None]
    r, c = len(vs), len(us)
    f = body.net((r, c)) + [tuple(r * c + i for i in q[::-1]) for q in body.net((r, c))]
    rim = [(0, j) for j in range(c)] + [(i, c - 1) for i in range(1, r)] + [(r - 1, j) for j in range(c - 2, -1, -1)] + [(i, 0) for i in range(r - 2, 0, -1)]
    k = [i * c + j for i, j in rim]
    f += [(k[i], k[(i + 1) % len(k)], k[(i + 1) % len(k)] + r * c, k[i] + r * c) for i in range(len(k))]
    return body.outward(body.obj(name, np.concatenate([outer, inner]), f))


def reach(x, y, z):
    """How far the ball's skin lies from the middle along a direction."""
    f = (np.abs(x) / WIDE) ** ROUND + (np.hypot(y, z) / TALL) ** ROUND
    return f ** (-1 / ROUND)


def skin(p, lift=0.0):
    p = v3(p)
    k = reach(*p)
    return p * (k + lift / float(np.linalg.norm(p)))


def round_at(x):
    """Radius of the ball's round section at this place on the axle."""
    return TALL * max(0.0, 1 - (abs(x) / WIDE) ** ROUND) ** (1 / ROUND)


def level_line(z, sides, lift=0.0):
    """The ball's outline cut level at a height."""
    out = []
    for i in range(sides):
        a = math.tau * i / sides
        k = 1.0
        for _ in range(24):
            q = v3((k * math.cos(a), k * math.sin(a), z))
            k *= 1 + (reach(*q) - 1) * 0.7
        out.append(v3((k * math.cos(a), k * math.sin(a), z)) * (1 + lift))
    return np.array(out, F)


def rims(look):
    """Two wheels without hub or spokes. They run through forks on the hull and are what the ball stands on."""
    k, w = Kit("Rims"), RIM_W
    # The tread falls away outward, so that from behind the wheels round off the ball instead of squaring it.
    tread = lambda h: 0.984 - 0.13 * ((h + w) / (2 * w)) ** 2
    across = np.linspace(-w, w, 7)
    for s in (1, -1):
        prof = [(tread(h) - 0.012, h) for h in across] + [(tread(h) - 0.050, h) for h in across[::-1]]
        k.put(ring("wheel", [(r, s * (RIM_X + h)) for r, h in prof], 120), "3a342f", TREAD, flat=30)
        for (d0, h0), (d1, h1) in zip(DARKS, DARKS[1:] + ((DARKS[0][0] + 360, DARKS[0][1]),)):
            a, b = d0 + h0, d1 - h1
            spot = lambda u, v, s=s: round_x(math.radians(v), s * (RIM_X + w * 0.90 * u), tread(w * 0.90 * u))
            k.put(sheet("tread", spot, np.linspace(-1, 1, 6), np.linspace(a, b, int((b - a) / 4) + 2), 0.022), "efe4c8", TREAD, bevel=0.004)
        for deg in BARS:
            spot = lambda u, v, s=s, deg=deg: round_x(math.radians(deg + 1.7 * v), s * (RIM_X + (w + 0.014) * u), tread(np.clip(w * 1.1 * u, -w, w)) + 0.018)
            k.put(sheet("bar", spot, np.linspace(-1, 1, 6), (-1, 0, 1), 0.040), "efe4c8", BAR, bevel=0.005)
    return k


KEEL_AT = (0.0, 0.0, -0.868)


def keel(look):
    """The roller under the hull that carries the weight."""
    k = Kit("Keel")
    at = v3(KEEL_AT) - v3((0.30, 0, 0))
    prof = [(0.0, 0.0), (0.105, 0.0), (0.122, 0.012), (0.130, 0.040), (0.131, 0.300), (0.130, 0.560), (0.122, 0.588), (0.105, 0.600), (0.0, 0.600)]
    k.put(body.lathe("drum", at, (1, 0, 0), prof, 36), "4c4843", STEEL, flat=35)
    for i in range(14):
        a = math.tau * i / 14
        for x in (-0.15, 0.15):
            k.put(box("cleat", v3(KEEL_AT) + round_x(a, x, 0.130), (0.125, 0.007, 0.008), clay.rot(x=math.degrees(a) - 90)), "5e5a55", STEEL)
    return k


def door(k, look, n, spot, us, vs):
    """One cowl: a pressed plate with a frame, a spine and rivets, hung on two knuckles from its upper edge."""
    k.put(sheet("door", lambda u, v: spot(u, v), us, vs, 0.020), look["plate"], PAINT, n, 0.005)
    top, foot = 0.05, 0.94
    for u in (-0.90, 0.90):
        k.put(sheet("rail", lambda uu, v, u=u: spot(u + uu * 0.055, top + (foot - top) * v, 0.011), (-1, 1), np.linspace(0, 1, len(vs)), 0.015), "77736c", STEEL, n, 0.004)
    for v0 in (top, foot):
        k.put(sheet("cross", lambda u, v, v0=v0: spot(u * 0.92, v0 + v * 0.028, 0.012), us, (-1, 1), 0.016), "77736c", STEEL, n, 0.004)
    k.put(sheet("spine", lambda uu, v: spot(uu * 0.10, 0.14 + 0.72 * v, 0.020), (-1, 1), np.linspace(0, 1, len(vs)), 0.024), look["coat"], PAINT, n, 0.006)
    for u in (-0.90, 0.90):
        for v in np.linspace(0.12, 0.88, 5):
            at = spot(u, v, 0.010)
            k.put(rivet(at, at, 0.011, 0.008), "8d8a83", STEEL, n)
    a, b = spot(-1, 0.0, 0.008), spot(1, 0.0, 0.008)
    way = (b - a) / np.linalg.norm(b - a)
    pin = (a + b) * 0.5
    for t in (0.22, 0.78):
        at = a + (b - a) * t
        k.put(body.lathe("knuckle", at - way * 0.055, way, [(0.0, 0.0), (0.020, 0.0), (0.023, 0.004), (0.023, 0.106), (0.020, 0.110), (0.0, 0.110)], 10), look["trim"], BRASS, n, flat=50)
    return pin, way


def hull(look):
    """Below the belt: ten cowl doors in three rows, and a keel plate with the roller in its slot."""
    k, hinges = Kit("Hull"), {}
    top = BELT_Z - 0.085
    n = 0
    for fore in (1, -1):  # between the rims, ahead and behind: pairs of doors
        for s in (1, -1):
            def spot(u, v, lift=0.0, fore=fore, s=s):
                x = s * (0.245 + 0.210 * u)
                r = round_at(x)
                a0, a1 = math.asin(top / r), math.radians(-80)  # down to the roller, so the bowl closes its curve at the ground
                a = a0 + (a1 - a0) * v
                p = v3((x, fore * r * math.cos(a), r * math.sin(a)))
                return p * (1 + lift / float(np.linalg.norm(p)))
            hinges[n] = door(k, look, n, spot, np.linspace(-1, 1, 5), np.linspace(0, 1, 9))
            n += 1
    out = round_at(0.685)
    for s in (1, -1):  # outside the rims: three cowls a side
        for y0, y1 in ((0.250, 0.700), (-0.235, 0.235), (-0.700, -0.250)):
            def spot(u, v, lift=0.0, s=s, y0=y0, y1=y1):
                y = y0 + (y1 - y0) * (u + 1) / 2
                low = -math.sqrt(max(out ** 2 - y * y, 0.0))
                z = top + (min(low, top - 0.02) - top) * v
                r = min(math.hypot(y, z), out)
                x = WIDE * max(0.0, 1 - (r / TALL) ** ROUND) ** (1 / ROUND)
                p = v3((s * x, y, z))
                return p * (1 + lift / float(np.linalg.norm(p)))
            hinges[n] = door(k, look, n, spot, np.linspace(-1, 1, 7), np.linspace(0, 1, 7))
            n += 1
    # a dark inner skin, so no daylight shows between the doors
    turn, rows = 48, []
    for v in np.linspace(0, 1, 9):
        for i in range(turn):
            a, e = math.tau * i / turn, math.radians(-9 - 81 * v * 0.999)
            rows.append(skin((math.cos(a) * math.cos(e), math.sin(a) * math.cos(e), math.sin(e))) * 0.945)
    k.put(body.outward(body.obj("inner", rows, body.net((9, turn), close_u=True))), "2e2a26", PAINT, flat=180)
    # keel plates either side of the roller, and the dark frame seen when a door stands open
    for s in (1, -1):
        def spot(u, v, s=s):
            x = s * (0.385 + 0.055 * u)
            r = round_at(x)
            a = math.radians(-81 - 18 * v)
            return v3((x, r * math.cos(a), r * math.sin(a)))
        k.put(sheet("keel", spot, (-1, 1), np.linspace(0, 1, 6), 0.05), "5e5a55", STEEL, bevel=0.006)
        for a0 in (-50, -30, -150, -130):
            line = [v3((s * 0.44, 0.93 * round_at(0.44) * math.cos(math.radians(a)), 0.93 * round_at(0.44) * math.sin(math.radians(a)))) for a in np.linspace(a0 - 14, a0 + 14, 5)]
            k.put(body.tube("rib", line, [0.022] * 5, 6), "4c4843", STEEL)
    return k, hinges


def level(look):
    k = Kit("Level")
    # the belt the dome sits in and the doors hang from
    loop = level_line(BELT_Z, 96)
    out = loop * v3((1, 1, 0))
    out /= length(out)[:, None]
    prof = [(-0.034, 0.046), (-0.004, 0.048), (0.002, 0.042), (0.002, 0.026), (0.006, 0.020), (0.008, 0.014), (0.008, -0.034), (0.004, -0.042), (-0.006, -0.048), (-0.034, -0.048)]
    rows = np.array([p + o * a + v3((0, 0, b)) for p, o in zip(loop, out) for a, b in prof], F)
    k.put(body.outward(body.obj("belt", rows, body.net((96, len(prof)), close_u=True, close_v=True))), "77736c", STEEL, flat=30)
    for i in range(0, 96, 4):
        way = out[i]
        if abs(abs(loop[i][0]) - RIM_X) < RIM_W + 0.01:
            continue
        k.put(hexbolt(loop[i] + way * 0.007 + v3((0, 0, -0.010)), way, 0.017, 0.013), "8d8a83", STEEL)
        if i % 8 == 0:  # clamps on the edge of the glass
            t = clay.rot(z=math.degrees(math.atan2(way[1], way[0])))
            k.put(box("clamp", loop[i] - way * 0.006 + v3((0, 0, 0.054)), (0.014, 0.030, 0.020), t), look["trim"], BRASS, bevel=0.005)
    # the forks the wheels run through: under the weapon ring, so gun and hook pass above them
    for s in (1, -1):
        for deg in (-28, -152):
            a, t = math.radians(deg), clay.rot(x=deg)
            k.put(box("yoke", round_x(a, s * RIM_X, 0.715), (RIM_W + 0.030, 0.040, 0.050), t), "5e5a55", STEEL, bevel=0.010)
            for side, high in ((-s, 0.880), (s, 0.775)):  # the wheel is lower on its outer edge
                k.put(box("fork", round_x(a, s * RIM_X + side * (RIM_W + 0.028), high), (0.012, 0.095, 0.042), t), look["coat"], PAINT, bevel=0.008)
                k.put(hexbolt(round_x(a, s * RIM_X + side * (RIM_W + 0.040), high + 0.045), (side, 0, 0), 0.024, 0.013), look["trim"], BRASS)
    # the weapon ring on six brackets
    h, w = 0.022, 0.010
    k.put(ring("ring", [(RING_R - w, RING_Z - h), (RING_R + w * 0.4, RING_Z - h), (RING_R + w, RING_Z - h * 0.55), (RING_R + w, RING_Z + h * 0.55), (RING_R + w * 0.4, RING_Z + h),
                        (RING_R - w, RING_Z + h), (RING_R - w * 0.2, RING_Z + h * 0.45), (RING_R - w * 0.2, RING_Z - h * 0.45)], 96, "z"), "77736c", STEEL, flat=30)
    for i in range(48):
        a = math.tau * (i + 0.5) / 48
        k.put(box("tooth", (RING_R * math.cos(a), RING_R * math.sin(a), RING_Z + h + 0.005), (0.007, 0.013, 0.006), clay.rot(z=math.degrees(a))), look["trim"], BRASS)
    for deg in (0, 62, 118, 180, 242, 298):
        a = math.radians(deg)
        way = v3((math.cos(a), math.sin(a), 0))
        k.put(body.tube("bracket", [way * 0.955 + v3((0, 0, RING_Z - 0.055)), way * 0.990 + v3((0, 0, RING_Z - 0.045)), way * 1.014 + v3((0, 0, RING_Z - 0.018))], [0.016, 0.016, 0.014], 8), "5e5a55", STEEL)
    # inside: a dark canvas lining laced to the belt, a deck, the seat on its ring
    n_, m = 60, 10
    brim = level_line(BELT_Z + 0.030, n_) * v3((0.955, 0.955, 1.0))
    rows = []
    for j in range(m):
        t = j / (m - 1)
        for i in range(n_):
            q = brim[i] * v3((1, 1, 0))
            a = math.radians(90 * t)
            fold = 1 - 0.012 * (0.5 + 0.5 * math.cos(math.tau * i / 5)) * math.sin(math.pi * min(1, t * 1.4))
            p = q * (0.42 + 0.58 * math.cos(a) ** 0.62) * fold + v3((0, 0, brim[i][2] - 0.575 * math.sin(a) ** 0.9))
            rows.append(p * min(1.0, 0.925 * reach(*p)))
    lining = body.obj("lining", rows, [((j * n_ + i), (j * n_ + (i + 1) % n_), ((j + 1) * n_ + (i + 1) % n_), ((j + 1) * n_ + i)) for j in range(m - 1) for i in range(n_)])
    me = lining.data
    if np.dot(np.array(me.polygons[5].normal), rows[me.polygons[5].vertices[0]] * v3((1, 1, 0))) > 0:
        me.flip_normals()
    k.put(lining, look["lining"], PAINT, flat=180)
    k.put(body.tube("hem", list(brim) + [brim[0]], [0.016] * (n_ + 1), 6), look["hide"], HIDE)
    k.put(body.lathe("deck", (0, 0, -0.765), (0, 0, 1), [(0.0, 0.0), (0.46, 0.0), (0.46, 0.012), (0.0, 0.012)], 40), "77736c", STEEL)
    for x in np.linspace(-0.36, 0.36, 9):
        k.put(box("slat", (x, 0.0, -0.748), (0.014, math.sqrt(0.44 ** 2 - x * x), 0.006)), "8a6a48", HIDE)
    k.put(ring("gimbal", [(0.700, -0.355), (0.725, -0.355), (0.731, -0.349), (0.731, -0.325), (0.725, -0.319), (0.700, -0.319)], 60, "z"), look["trim"], BRASS, flat=30)
    for s in (1, -1):
        k.put(body.tube("hanger", body.curve([(s * 0.925, 0, -0.13), (s * 0.84, 0, -0.20), (s * 0.73, 0, -0.337)], 4), [0.022] * 9, 8), "5e5a55", STEEL)
        k.put(body.tube("cradle", body.curve([(s * 0.71, 0, -0.337), (s * 0.47, -0.03, -0.66), (s * 0.20, -0.04, -0.770)], 5), [0.024] * 11, 8), "5e5a55", STEEL)
    seat = clay.Clay().add(clay.block((0, 0.025, -0.722), (0.255, 0.265, 0.028), 0.026)).add(clay.block((0, -0.256, -0.625), (0.255, 0.050, 0.180), 0.045, clay.rot(x=12)), 0.05)
    seat.add(clay.limb((0.244, 0.20, -0.700), (0.250, -0.21, -0.640), 0.040, 0.046), 0.03)
    seat.relief(lambda p: -0.010 * np.exp(-((np.abs(np.mod(p[:, 0] + 0.0400, 0.080) - 0.0400) / 0.0090) ** 2)) * (np.abs(p[:, 0]) < 0.21) * clay.ramp(np.abs(p[:, 0]), 0.215, 0.185))
    k.put(seat.mesh("seat", (-0.34, -0.42, -0.83), (0.34, 0.33, -0.38), 0.007, 2600), look["hide"], HIDE, flat=180)
    shell = clay.Clay().add(clay.block((0, 0.012, -0.756), (0.268, 0.280, 0.016), 0.014)).add(clay.block((0, -0.326, -0.640), (0.268, 0.020, 0.195), 0.016, clay.rot(x=12)), 0.03)
    k.put(shell.mesh("bucket", (-0.34, -0.46, -0.88), (0.34, 0.34, -0.38), 0.008, 700), look["coat"], PAINT, flat=60)
    # the tray beside the seat that carries the tins
    k.put(box("tray", (0.53, -0.14, -0.361), (0.085, 0.190, 0.007), clay.rot(z=18)), look["trim"], BRASS, bevel=0.004)
    k.put(body.tube("stay", [(0.53, -0.14, -0.366), (0.62, -0.06, -0.385), (0.71, 0.0, -0.340)], [0.014] * 3, 8), "5e5a55", STEEL)
    # the desk in front: low, so the pilot is never hidden
    k.put(box("desk", (0, 0.60, -0.330), (0.215, 0.050, 0.085), clay.rot(x=-28)), look["coat"], PAINT, bevel=0.014)
    k.put(body.tube("post", [(0, 0.42, -0.745), (0, 0.60, -0.40)], [0.034, 0.028], 10), "5e5a55", STEEL)
    face = clay.rot(x=-28)
    away = face @ v3((0, -1, 0))
    for x, r in ((-0.120, 0.052), (0.0, 0.062), (0.120, 0.052)):
        at = v3((x, 0.60, -0.330)) + away * 0.050
        k.put(body.lathe("bezel", at, away, [(r, 0.0), (r, 0.012), (r * 0.94, 0.018), (r * 0.84, 0.018), (r * 0.82, 0.008), (0.0, 0.008)], 24), look["trim"], BRASS, flat=35)
        k.put(body.lathe("dial", at, away, [(r * 0.80, 0.0095), (0.0, 0.0095)], 20), "e6dcc3", GLAZE)
        k.put(box("needle", at + away * 0.0125, (0.0022, 0.0015, r * 0.52), face @ clay.rot(y=-35 + 250 * x)), "8e2a1c", PAINT)
    # a lever for each hand
    k.put(body.tube("crossbar", [(-0.30, 0.60, -0.40), (0.30, 0.60, -0.40)], [0.017, 0.017], 8), "77736c", STEEL)
    for s in (-1, 1):
        line = [(s * 0.30, 0.60, -0.40), (s * 0.375, 0.565, -0.31), (s * 0.4275, 0.530, -0.21), (s * 0.4275, 0.5275, -0.060)]
        k.put(body.tube("lever", line, [0.014, 0.013, 0.012, 0.012], 8), "8d8a83", STEEL)
        k.put(body.lathe("gate", (s * 0.30, 0.60, -0.415), (0, 0, 1), [(0.0, 0.0), (0.038, 0.0), (0.038, 0.024), (0.020, 0.034), (0.0, 0.034)], 14), look["trim"], BRASS, flat=35)
        k.put(body.lathe("knob", (s * 0.4275, 0.5275, -0.068), (0, 0, 1), [(0.0, 0.0), (0.016, 0.002), (0.029, 0.014), (0.033, 0.030), (0.028, 0.046), (0.014, 0.057), (0.0, 0.059)], 16), look["trim"], BRASS, flat=60)
    spanner(k, look)
    crown(k, look)
    return k


def spanner(k, look):
    """The lineman's spanner in two clips on the ring, behind the right shoulder."""
    spot = lambda deg, z: v3((1.045 * math.cos(math.radians(deg)), 1.045 * math.sin(math.radians(deg)), z))
    z = RING_Z + 0.062
    k.put(body.tube("shank", [spot(a, z) for a in np.linspace(-38, -18, 7)], [0.017, 0.016, 0.015, 0.015, 0.015, 0.016, 0.018], 10, flat=1.5), "a5a29a", STEEL)
    for deg, way in ((-40.5, -1), (-15.5, 1)):
        c, along = spot(deg, z), v3((-math.sin(math.radians(deg)), math.cos(math.radians(deg)), 0)) * way
        ring_ = [c + (along * math.cos(a) + v3((0, 0, 1)) * math.sin(a)) * 0.046 for a in np.linspace(math.radians(42), math.radians(318), 12)]
        k.put(body.tube("jaws", ring_, [0.013] + [0.018] * 10 + [0.013], 8), "a5a29a", STEEL)
    for deg in (-33, -23):
        k.put(box("clip", spot(deg, z - 0.024), (0.022, 0.012, 0.034), clay.rot(z=deg)), look["trim"], BRASS, bevel=0.004)


def crown(k, look):
    """What stands on the dome: a boss through the glass, the lamp under it, and the pilot's own sign on top."""
    k.put(body.lathe("boss", (0, 0, 0.955), (0, 0, 1), [(0.0, 0.0), (0.105, 0.0), (0.112, 0.012), (0.112, 0.040), (0.098, 0.050), (0.060, 0.056), (0.050, 0.080), (0.0, 0.080)], 28), look["trim"], BRASS, flat=35)
    for i in range(6):
        a = math.tau * i / 6
        k.put(hexbolt((0.086 * math.cos(a), 0.086 * math.sin(a), 1.002), (0, 0, 1), 0.014, 0.011), "8d8a83", STEEL)
    k.put(body.tube("rod", [(0, 0, 0.98), v3(LAMP_AT) + v3((0, 0, 0.075))], [0.012, 0.012], 8), "77736c", STEEL)
    k.put(body.tube("arm", body.curve([(0, 0.02, 0.945), (0, 0.17, 0.915), (0, 0.33, 0.835)], 4), [0.009] * 9, 7), "77736c", STEEL)
    for at, way, m in ((v3(LAMP_AT), v3((0, 0, -1)), 1.0), (v3(FRONT_LAMP_AT), v3((0, -0.30, -0.954)), 0.62)):
        shade = [(0.0, 0.0), (0.030, 0.0), (0.034, 0.022), (0.085, 0.055), (0.120, 0.078), (0.123, 0.084), (0.116, 0.083), (0.080, 0.062), (0.028, 0.032), (0.0, 0.032)]
        bulb = [(0.016, 0.0), (0.030, 0.018), (0.036, 0.040), (0.028, 0.062), (0.012, 0.072), (0.0, 0.074)]
        k.put(body.lathe("shade", at - way * 0.085 * m, way, [(r * m, h * m) for r, h in shade], 26), look["coat"], PAINT, flat=40)
        k.put(body.lathe("bulb", at - way * 0.054 * m, way, [(r * m, h * m) for r, h in bulb], 14), "ffe2b0", LAMP, flat=60)
    if look["vents"]:
        vent_seats(k, look)
    if look["yoke"] == "insulators":
        lantern(k, look)


VENT_Y = (-0.180, -0.370)  # hinge and free edge, on the back of the crown
VENT_X = (-0.235, 0.0, 0.235)


def vent_spot(x, y, lift):
    return skin((x, y, math.sqrt(max(0.05, 0.93 - x * x - y * y))), lift)


def vent_seats(k, look):
    """Three copper throats let into the glass behind the lamp, each with dark slats under its flap."""
    y0, y1 = VENT_Y
    for x in VENT_X:
        rim = [vent_spot(x + u * 0.108, y0 + (y1 - y0) * v, 0.010) for u, v in ((-1, -0.04), (1, -0.04), (1, 1.04), (-1, 1.04), (-1, -0.04))]
        k.put(body.tube("throat", rim, [0.013] * 5, 6), "b5673a", BRASS)
        k.put(sheet("dark", lambda u, v, x=x: vent_spot(x + u * 0.100, y0 + (y1 - y0) * v, 0.004), (-1, 0, 1), np.linspace(0, 1, 5), 0.030), "1b1815", PAINT)
        for v in (0.2, 0.4, 0.6, 0.8):
            k.put(sheet("slat", lambda u, w, x=x, v=v: vent_spot(x + u * 0.096, y0 + (y1 - y0) * (v + 0.030 * w), 0.012), (-1, 0, 1), (-1, 1), 0.008), "5e5a55", STEEL)


def vent(look, n):
    """One flap that lies shut on its throat. It turns about its front edge, so it opens toward whoever drives behind."""
    k, x, (y0, y1) = Kit("vent_%d" % (n + 1)), VENT_X[n], VENT_Y
    spot = lambda u, v, lift=0.0: vent_spot(x + u * 0.104, y0 + (y1 - y0) * v, 0.030 + lift)
    k.put(sheet("flap", spot, np.linspace(-1, 1, 5), np.linspace(0, 1, 6), 0.012), "b5673a", BRASS, bevel=0.003)
    for u in (-0.55, 0.0, 0.55):
        k.put(sheet("crease", lambda uu, v, u=u: spot(u + uu * 0.07, 0.14 + 0.72 * v, 0.010), (-1, 1), np.linspace(0, 1, 5), 0.012), "b5673a", BRASS)
    k.put(sheet("lip", lambda u, v: spot(u, 0.95 + 0.05 * v, 0.008), np.linspace(-1, 1, 5), (-1, 1), 0.020), look["trim"], BRASS)
    for t in (-0.6, 0.6):
        at = spot(t, 0.0, 0.004)
        k.put(body.lathe("knuckle", at - v3((0.030, 0, 0)), (1, 0, 0), [(0.0, 0.0), (0.012, 0.0), (0.014, 0.003), (0.014, 0.057), (0.012, 0.060), (0.0, 0.060)], 9), "77736c", STEEL, flat=50)
    return k, tuple(spot(0.0, 0.0, 0.004))


def lantern(k, look):
    """Sable's outline: a short yoke with three glazed insulators and a copper line between them."""
    arc = [(0.36 * u, 0.0, 1.052 - 0.075 * u * u) for u in np.linspace(-1, 1, 15)]
    k.put(body.tube("yoke", arc, [0.024] * 15, 10, flat=0.8), "77736c", STEEL)
    tops = []
    for u, tall in ((-0.86, 1.0), (0.0, 1.25), (0.86, 1.0)):
        at = v3((0.36 * u, 0, 1.052 - 0.075 * u * u))
        way = v3((0.42 * u, 0, 1))
        way /= np.linalg.norm(way)
        k.put(body.lathe("foot", at, way, [(0.044, -0.026), (0.044, 0.028), (0.034, 0.038), (0.0, 0.038)], 16), look["trim"], BRASS, flat=35)
        prof, z = [(0.024, 0.034)], 0.034
        for i in range(3):
            r = 0.066 - 0.007 * i
            prof += [(0.028, z), (r * 0.80, z + 0.004 * tall), (r, z + 0.012 * tall), (r * 0.96, z + 0.021 * tall), (0.034, z + 0.036 * tall)]
            z += 0.040 * tall
        prof += [(0.026, z), (0.030, z + 0.012), (0.022, z + 0.022), (0.0, z + 0.024)]
        k.put(body.lathe("insulator", at, way, prof, 22), "7a3018", GLAZE, flat=60)
        tops.append(at + way * (z + 0.006))
    for a, b in zip(tops[:-1], tops[1:]):
        sag = [a + (b - a) * t + v3((0, 0, -0.035 * math.sin(math.pi * t))) for t in np.linspace(0, 1, 8)]
        k.put(body.tube("line", sag, [0.0095] * 8, 7), "b5673a", BRASS)


ARM_AT = (0.0, 1.150, -0.085)


def carriage(k, look, up):
    """A block that clamps the ring with four rollers. up: +1 rides above it, -1 hangs below."""
    k.put(box("block", (0, BUILT_R + 0.002, up * 0.058), (0.085, 0.050, 0.022)), "77736c", STEEL, bevel=0.008)
    for x in (-0.055, 0.055):
        for y in (-0.046, 0.046):
            k.put(body.lathe("roller", (x, BUILT_R + y, up * 0.040), (0, 0, -up), [(0.0, 0.0), (0.021, 0.0), (0.023, 0.004), (0.017, 0.018), (0.017, 0.030), (0.023, 0.044), (0.021, 0.048), (0.0, 0.048)], 14), look["trim"], BRASS, flat=35)


def hook(look):
    """The harpoon's winch frame under the ring. The drum, the arm that aims and the claw are parts of their own."""
    k = Kit("Hook")
    carriage(k, look, -1)
    for x in (-0.078, 0.078):
        k.put(sheet_plate([(1.085, -0.075), (1.205, -0.075), (1.222, -0.105), (1.180, -0.205), (1.110, -0.205), (1.068, -0.150)], x, 0.008), look["coat"], PAINT, bevel=0.003)
        k.put(hexbolt((x + math.copysign(0.008, x), 1.150, -0.085), (math.copysign(1, x), 0, 0), 0.020, 0.014), "8d8a83", STEEL)
    return k


DRUM_AT = (0.0, 1.145, -0.155)


def hook_drum(look):
    k = Kit("HookDrum")
    drum = [(0.0, -0.066), (0.058, -0.066), (0.058, -0.056)]
    for i in range(7):
        z = -0.052 + i * 0.0150
        drum += [(0.040, z), (0.0475, z + 0.0037), (0.0475, z + 0.0112)]
    drum += [(0.040, 0.054), (0.058, 0.056), (0.058, 0.066), (0.0, 0.066)]
    k.put(body.lathe("drum", DRUM_AT, (1, 0, 0), drum, 22), "b5673a", BRASS, flat=35)
    k.put(body.tube("crank", [(0.088, 1.145, -0.155), (0.118, 1.145, -0.155), (0.122, 1.190, -0.170), (0.150, 1.190, -0.170)], [0.009] * 4, 8), "77736c", STEEL)
    return k


def sheet_plate(corners, x, half):
    n = len(corners)
    p = [(x + side * half, y, z) for side in (-1, 1) for y, z in corners]
    f = [tuple(range(n))[::-1], tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    return body.outward(body.obj("plate", p, f))


def hook_arm(look):
    """Points out along +Y when it holds a line. Two flat bars, a spring between them, a grooved wheel and the claw."""
    k = Kit("HookArm")
    a = v3(ARM_AT)
    for x in (-0.050, 0.050):
        k.put(box("bar", a + v3((x, 0.165, 0)), (0.007, 0.190, 0.020)), "77736c", STEEL, bevel=0.005)
        for y in (0.06, 0.15, 0.24):
            k.put(rivet(a + v3((x + math.copysign(0.006, x), y, 0)), (math.copysign(1, x), 0, 0), 0.009, 0.006), look["trim"], BRASS)
    coil = [a + v3((0.018 * math.cos(t), 0.045 + 0.150 * t / (math.tau * 8), 0.018 * math.sin(t))) for t in np.linspace(0, math.tau * 8, 97)]
    k.put(body.tube("spring", coil, [0.0048] * 97, 5), "8d8a83", STEEL)
    wheel = [(0.0, -0.036), (0.052, -0.036), (0.056, -0.030), (0.038, -0.006), (0.038, 0.006), (0.056, 0.030), (0.052, 0.036), (0.0, 0.036)]
    k.put(body.lathe("sheave", a + v3((0, 0.325, 0)), (1, 0, 0), wheel, 24), look["trim"], BRASS, flat=35)
    k.put(body.tube("axle", [a + v3((-0.066, 0.325, 0)), a + v3((0.066, 0.325, 0))], [0.013, 0.013], 10), "77736c", STEEL)
    k.put(sheet_plate([(a[1] + 0.02, a[2] + 0.020), (a[1] + 0.20, a[2] + 0.020), (a[1] + 0.185, a[2] + 0.030), (a[1] + 0.035, a[2] + 0.030)], 0.0, 0.046), "efe4c8", PAINT, bevel=0.003)
    return k


def claw(look):
    """The harpoon head. It sits on the arm while loaded and is gone while the line is out."""
    k = Kit("HookClaw")
    a = v3(ARM_AT) + v3((0, 0.385, 0.0))
    k.put(body.lathe("shank", a, (0, 1, 0), [(0.0, 0.0), (0.020, 0.0), (0.024, 0.010), (0.024, 0.050), (0.017, 0.062), (0.015, 0.150), (0.0, 0.215)], 14), "77736c", STEEL, flat=35)
    for i in range(3):
        t = math.tau * i / 3 + math.pi / 2
        d = v3((math.cos(t), 0, math.sin(t)))
        k.put(body.tube("tine", [a + d * 0.018 + v3((0, 0.105, 0)), a + d * 0.070 + v3((0, 0.120, 0)), a + d * 0.105 + v3((0, 0.070, 0)), a + d * 0.108 + v3((0, 0.010, 0))], [0.013, 0.013, 0.010, 0.002], 7), "8d8a83", STEEL)
    return k


BOOM = [(1.095, -0.130), (1.165, 0.100), (1.135, 0.460), (0.945, 0.860), (0.720, 1.160), (0.590, 1.345)]  # out and up, on the right side
SAIL_AT = 11  # the step of the arm's line that carries the glide sail


def sail_mounts(gun):
    """SailMountL and SailMountR sit just outside arm and cable and turn with the arms. Not mirrored: x is right on both."""
    at = body.curve([v3((x, 0.0, z)) for x, z in BOOM], 5)[SAIL_AT]
    at = at * (1 + 0.140 / float(np.linalg.norm(at))) - v3((0, 0, RING_Z))
    for name, s in (("SailMountL", -1), ("SailMountR", 1)):
        mark = bpy.data.objects.new(name, None)
        bpy.context.scene.collection.objects.link(mark)
        mark.parent = gun
        mark.location = (s * at[0], 0.0, at[2])
        print("MOUNT", name, [round(float(c), 3) for c in (s * at[0], at[2] + RING_Z)])


def booms(k, look):
    """Two arms that rise from the ring round the glass and hold the electrodes face to face over the crown.
    Drawn where they stand on the finished ball, then moved to where the rest of the carriage is drawn."""
    first = len(k.obs)
    for s in (1, -1):
        spot = lambda x, z, s=s: v3((s * x, 0.0, z))
        k.put(box("foot", spot(1.085, RING_Z), (0.066, 0.125, 0.072)), look["coat"], PAINT, bevel=0.014)
        for y in (-0.085, 0.085):
            for z in (-0.026, 0.026):
                k.put(hexbolt(spot(1.151, RING_Z + z) + v3((0, y, 0)), (s, 0, 0), 0.017, 0.013), "8d8a83", STEEL)
        line = body.curve([spot(x, z) for x, z in BOOM], 5)
        k.put(body.tube("boom", line, np.linspace(0.082, 0.068, len(line)), 14), look["boom"], PAINT, flat=50)
        ways = np.gradient(line, axis=0)
        ways /= length(ways)[:, None]
        for i in (1, 9, 17):
            r = 0.082 - 0.014 * i / (len(line) - 1)
            k.put(body.lathe("collar", line[i] - ways[i] * 0.026, ways[i], [(r * 0.9, 0.0), (r + 0.014, 0.0), (r + 0.018, 0.008), (r + 0.018, 0.044), (r + 0.014, 0.052), (r * 0.9, 0.052)], 16), look["trim"], BRASS, flat=35)
        cable = [q * (1 + 0.112 / float(np.linalg.norm(q))) for q in line[2:-2]]
        k.put(body.tube("cable", [line[1], *cable, line[-1]], [0.020] * (len(cable) + 2), 7), "2a2421", HIDE)
        # the head: a dark coil case, two glazed skirts, a copper ball
        way = v3((-s, 0, 0))
        k.put(body.lathe("case", spot(0.625, 1.360), way, [(0.0, -0.070), (0.090, -0.070), (0.122, -0.050), (0.122, 0.040), (0.106, 0.050), (0.106, 0.124), (0.122, 0.132), (0.122, 0.176), (0.086, 0.196), (0.0, 0.196)], 20), "4c4843", STEEL, flat=35)
        k.put(body.lathe("band", spot(0.565, 1.360), way, [(0.100, -0.006), (0.115, -0.003), (0.115, 0.061), (0.100, 0.064)], 20), "b5673a", BRASS, flat=35)
        k.put(body.lathe("skirts", spot(0.440, 1.360), way, [(0.044, 0.0), (0.084, 0.010), (0.096, 0.024), (0.091, 0.036), (0.048, 0.052), (0.072, 0.060), (0.082, 0.073), (0.077, 0.084), (0.040, 0.100), (0.0, 0.102)], 22), "efe4c8", GLAZE, flat=60)
        k.put(body.lathe("tip", spot(0.345, 1.360), way, [(0.022, 0.0), (0.022, 0.056), (0.044, 0.062), (0.059, 0.084), (0.062, 0.106), (0.052, 0.134), (0.028, 0.154), (0.0, 0.158)], 18), "c77a45", BRASS, flat=60)
    for ob in k.obs[first:]:
        ob.data.transform(Matrix.Translation((0, BUILT_R - RING_R, -RING_Z)))


def spark_gun(look):
    """Sable's arc caster: a wound coil behind three glazed skirts, a copper ball between two horns."""
    k = Kit("Gun")
    carriage(k, look, 1)
    k.put(body.lathe("turntable", (0, BUILT_R, 0.078), (0, 0, 1), [(0.0, 0.0), (0.066, 0.0), (0.066, 0.014), (0.050, 0.022), (0.0, 0.022)], 24), look["trim"], BRASS, flat=35)
    for x in (-0.084, 0.084):
        k.put(sheet_plate([(1.090, 0.090), (1.180, 0.090), (1.160, 0.200), (1.110, 0.200)], x, 0.008), look["coat"], PAINT, bevel=0.003)
        k.put(hexbolt((x + math.copysign(0.008, x), 1.135, 0.175), (math.copysign(1, x), 0, 0), 0.020, 0.012), "8d8a83", STEEL)
    k.put(body.lathe("cradle", (0, 1.05, 0.175), (0, 1, 0), [(0.0, 0.0), (0.074, 0.0), (0.074, 0.018), (0.050, 0.022), (0.050, 0.140), (0.074, 0.144), (0.074, 0.166), (0.040, 0.176), (0.0, 0.176)], 22), look["trim"], BRASS, flat=35)
    turns = [(0.0, 0.02)]
    for i in range(9):
        y = 0.022 + i * 0.0130
        turns += [(0.056, y), (0.0625, y + 0.0032), (0.0625, y + 0.0098)]
    turns += [(0.056, 0.140), (0.0, 0.142)]
    k.put(body.lathe("winding", (0, 1.05, 0.175), (0, 1, 0), turns, 22), "b5673a", BRASS, flat=35)
    prof, y = [(0.028, 0.170)], 0.176
    for i in range(3):
        rr = 0.066 - 0.007 * i
        prof += [(0.032, y), (rr * 0.8, y + 0.004), (rr, y + 0.013), (rr * 0.95, y + 0.022), (0.036, y + 0.038)]
        y += 0.042
    prof += [(0.026, y), (0.022, y + 0.020), (0.0, y + 0.020)]
    k.put(body.lathe("skirts", (0, 1.05, 0.175), (0, 1, 0), prof, 24), "6b2f1a", GLAZE, flat=60)
    tip = 1.05 + y + 0.034
    k.put(body.lathe("ball", (0, tip - 0.028, 0.175), (0, 1, 0), [(0.0, 0.0), (0.016, 0.004), (0.026, 0.016), (0.030, 0.030), (0.026, 0.044), (0.016, 0.056), (0.0, 0.060)], 16), "c77a45", BRASS, flat=60)
    for x in (-1, 1):
        k.put(body.tube("horn", [(x * 0.060, 1.215, 0.175), (x * 0.086, 1.30, 0.175), (x * 0.074, tip - 0.01, 0.175), (x * 0.044, tip + 0.055, 0.175)], [0.0095, 0.0095, 0.008, 0.004], 8), "77736c", STEEL)
    booms(k, look)
    return k


def glass():
    """The dome. UV.x runs round it, UV.y from the belt (0) to the crown (1)."""
    n, m = 84, 22
    foot = level_line(BELT_Z + 0.01, n)
    rows, uv = [], []
    for j in range(m):
        t = j / (m - 1)
        for i in range(n):
            low = math.asin(foot[i][2] / np.linalg.norm(foot[i]))
            e = low + (math.radians(89.9) - low) * t
            a = math.tau * i / n
            rows.append(skin((math.cos(a) * math.cos(e), math.sin(a) * math.cos(e), math.sin(e))))
            uv.append((i / n, t))
    ob = body.obj("Glass", rows, [(j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i) for j in range(m - 1) for i in range(n)], uv)
    me = ob.data
    if np.dot(np.array(me.polygons[3].normal), rows[me.polygons[3].vertices[0]]) < 0:
        me.flip_normals()
    me.shade_smooth()
    me.uv_layers[0].name = "UVMap"
    return ob


def finish(kit, others):
    ob = body.join(kit.obs, kit.name)
    me = ob.data
    p, n = points(me), clay.normals(me)
    ao = clay.shade([ob] + others, p, n, 24, 0.22)
    ed = np.empty(len(me.edges) * 2, np.int32)
    me.edges.foreach_get("vertices", ed)
    ed = ed.reshape(-1, 2)
    gap = p[ed[:, 1]] - p[ed[:, 0]]
    gap /= np.maximum(length(gap), 1e-5)[:, None]
    bend, cnt = np.zeros(len(p), F), np.zeros(len(p), F)
    np.add.at(bend, ed[:, 0], -np.einsum("ij,ij->i", gap, n[ed[:, 0]]))
    np.add.at(bend, ed[:, 1], np.einsum("ij,ij->i", gap, n[ed[:, 1]]))
    np.add.at(cnt, ed.ravel(), 1)
    edge = np.clip(bend / np.maximum(cnt, 1) * 2.4, 0, 1)
    tone, petal = np.empty(len(p) * 4, F), np.empty(len(p) * 2, F)
    me.attributes["tone"].data.foreach_get("color", tone)
    me.attributes["petal"].data.foreach_get("vector", petal)
    li = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", li)
    for name in ("tone", "petal"):
        me.attributes.remove(me.attributes[name])
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    uv, uv2 = me.uv_layers.new(name="UVMap"), me.uv_layers.new(name="UVPetal")
    uv.data.foreach_set("uv", np.stack([edge, 1 - ao], 1)[li].ravel())
    q = petal.reshape(-1, 2)[li]
    uv2.data.foreach_set("uv", np.stack([q[:, 0] + 1, 1 - q[:, 1]], 1).ravel())
    col = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    col.data.foreach_set("color", tone)
    me.color_attributes.active_color = col
    me.color_attributes.render_color_index = me.color_attributes.active_color_index
    body.slot(ob, "metal")
    return ob


def main():
    pilot, out = sys.argv[sys.argv.index("--") + 1:][:2]
    look = LOOKS[pilot]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    doors, hinges = hull(look)
    made = [finish(rims(look), []), finish(level(look), []), finish(doors, [])]
    for part, pivot, drop in ((keel(look), KEEL_AT, 0.0), (hook(look), (0, 0, 0), RING_Z), (spark_gun(look), (0, 0, 0), RING_Z), (hook_drum(look), DRUM_AT, RING_Z),
                              (hook_arm(look), ARM_AT, RING_Z), (claw(look), ARM_AT, RING_Z), *((*vent(look, n), 0.0) for n in range(3) if look["vents"])):
        ob = finish(part, [])
        inward = Vector((0, RING_R - BUILT_R if drop else 0.0, 0))
        on_axis = tuple(pivot) == (0, 0, 0)  # what runs round the ring turns about the ball's middle
        ob.data.transform(Matrix.Translation((inward if on_axis else Vector()) - Vector(pivot)))
        ob.location = Vector(pivot) + Vector((0, 0, drop)) + (Vector() if on_axis else inward)
        made.append(ob)
    sail_mounts(next(ob for ob in made if ob.name == "Gun"))
    for name, at in MARKS.items():
        mark = bpy.data.objects.new(name, None)
        mark.location = at
        bpy.context.scene.collection.objects.link(mark)
    for n, (pin, way) in hinges.items():
        mark = bpy.data.objects.new("Door%d" % n, None)
        side = np.cross(way, (0, 0, 1))
        mark.matrix_world = Matrix((tuple(way), tuple(side), tuple(np.cross(way, side)))).transposed().to_4x4()
        mark.location = tuple(pin)
        bpy.context.scene.collection.objects.link(mark)
    body.slot(glass(), "glass")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_animations=False, export_materials="EXPORT",
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_active_vertex_color_when_no_material=True, export_image_format="NONE")
    print("BALL", {o.name: sum(len(f.vertices) - 2 for f in o.data.polygons) for o in made}, os.path.getsize(out) // 1024, "kB")


main()
