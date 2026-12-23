"""What a pilot's round shell carries: the seat and its frame inside, ring, arms, gun and hook outside.
The shell itself is the game's own (ball_look_cutaway*.glb) in the coat of character_shell.gdshader.

blender -b -P ball.py -- <pilot> <out glb>

Pilot space: +X the pilot's right (the axle), +Y ahead, +Z up, ball radius 1 m. Nodes in the file:
  Seat              stays level inside the shell: deck, seat, desk, a lever for each hand
  Frame             what holds the seat: a hub at each end of the axle, a hoop close under the shell, two lamps on it
  Ring              the level ring outside, hung from the hubs
  Hook, HookDrum, HookArm, HookClaw, Gun   run round that ring
  Lamp, Tin1, Tin2 and the names in MARKS   where the lamp burns, the tins stand and later parts bolt on
Vertex data for character_metal.gdshader: COLOR = coat colour (linear) and kind, UV = worn edge and open sky.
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
from clay import F, length, points, srgb, v3

PAINT, STEEL, BRASS, GLAZE, HIDE, LAMP = 0.0, 0.125, 0.25, 0.375, 0.5, 0.625
CABIN = 0.832  # seat and pilot stand inside the shell with room for ears and tail
RING_R, RING_Z = 1.018, -0.165  # tight against the shell: this is a ball, not a saucer
BUILT_R = 1.135  # the carriages below are drawn for a ring of this radius and moved in
LAMP_AT = (0.0, -0.02, 0.800)
FRONT_LAMP_AT = (0.0, 0.30, 0.745)  # a second, smaller one ahead of the face
# Where things bolt on later. The names are shared with everyone who builds a part; hook and gun need the ring's path free.
MARKS = {"Lamp": LAMP_AT, "Tin1": (0.51, -0.225, -0.31), "Tin2": (0.44, -0.027, -0.31), "lunch": (0.44, -0.027, -0.31),
         "turn_1": (-0.78, -0.42, 0.34), "turn_2": (0.78, -0.42, 0.34), "turn_3": (0.0, 0.0, 1.0),
         "turn_4_l": (-0.86, 0.10, -0.42), "turn_4_r": (0.86, 0.10, -0.42),
         "pair_a": (-0.20, -0.86, -0.57), "pair_b": (0.20, -0.86, -0.57), "guard_ring": (0.0, 0.0, 0.80),
         "carry": (-0.68, -0.68, -0.40), "lamp_front": (0.0, 0.88, -0.47),
         "digits_l": (-0.76, -0.54, -0.44), "digits_r": (0.76, -0.54, -0.44)}

LOOKS = {
    "sable": {"coat": "3f7a78", "trim": "ad8748", "hide": "6b3d22", "boom": "a8623a"},
    "rivet": {"coat": "5f7a45", "trim": "ad8748", "hide": "7d4a29", "boom": "a8623a"},
    "cannon": {"coat": "2d6650", "trim": "a5a398", "hide": "4c3626", "boom": "a3aaa2"},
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
            tone = tone * v3((0.60, 0.46, 0.34)) * self.dice.uniform(0.80, 1.05)  # warm dark iron: grey steel turns violet under the sky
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


def seat(look):
    """Everything the pilot touches. Drawn for a pilot who fills the ball, then brought to size."""
    k = Kit("Seat")
    k.put(body.lathe("deck", (0, 0, -0.765), (0, 0, 1), [(0.0, 0.0), (0.46, 0.0), (0.46, 0.012), (0.0, 0.012)], 40), "77736c", STEEL)
    for x in np.linspace(-0.36, 0.36, 9):
        k.put(box("slat", (x, 0.0, -0.748), (0.014, math.sqrt(0.44 ** 2 - x * x), 0.006)), "8a6a48", HIDE)
    k.put(ring("gimbal", [(0.700, -0.355), (0.725, -0.355), (0.731, -0.349), (0.731, -0.325), (0.725, -0.319), (0.700, -0.319)], 60, "z"), look["trim"], BRASS, flat=30)
    for s in (1, -1):
        k.put(body.tube("cradle", body.curve([(s * 0.71, 0, -0.337), (s * 0.47, -0.03, -0.66), (s * 0.20, -0.04, -0.770)], 5), [0.024] * 11, 8), "5e5a55", STEEL)
    couch = clay.Clay().add(clay.block((0, 0.025, -0.722), (0.255, 0.265, 0.028), 0.026)).add(clay.block((0, -0.256, -0.625), (0.255, 0.050, 0.180), 0.045, clay.rot(x=12)), 0.05)
    couch.add(clay.limb((0.244, 0.20, -0.700), (0.250, -0.21, -0.640), 0.040, 0.046), 0.03)
    couch.relief(lambda p: -0.010 * np.exp(-((np.abs(np.mod(p[:, 0] + 0.0400, 0.080) - 0.0400) / 0.0090) ** 2)) * (np.abs(p[:, 0]) < 0.21) * clay.ramp(np.abs(p[:, 0]), 0.215, 0.185))
    k.put(couch.mesh("seat", (-0.34, -0.42, -0.83), (0.34, 0.33, -0.38), 0.007, 2600), look["hide"], HIDE, flat=180)
    shell = clay.Clay().add(clay.block((0, 0.012, -0.756), (0.268, 0.280, 0.016), 0.014)).add(clay.block((0, -0.326, -0.640), (0.268, 0.020, 0.195), 0.016, clay.rot(x=12)), 0.03)
    k.put(shell.mesh("bucket", (-0.34, -0.46, -0.88), (0.34, 0.34, -0.38), 0.008, 700), look["coat"], PAINT, flat=60)
    # the tray beside the seat that carries the tins
    k.put(box("tray", (0.53, -0.14, -0.361), (0.085, 0.190, 0.007), clay.rot(z=18)), look["trim"], BRASS, bevel=0.004)
    k.put(body.tube("stay", [(0.53, -0.14, -0.366), (0.62, -0.06, -0.385), (0.71, 0.0, -0.340)], [0.014] * 3, 8), "5e5a55", STEEL)
    # the desk in front: low, so the pilot is never hidden
    k.put(box("desk", (0, 0.60, -0.330), (0.215, 0.050, 0.085), clay.rot(x=-28)), "77736c", STEEL, bevel=0.014)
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
    for ob in k.obs:
        ob.data.transform(Matrix.Scale(CABIN, 4))
    return k


def frame(look):
    """Hubs, hangers and hoop. The hoop keeps close under the shell, so the opening in the shell never shows it across the pilot."""
    k = Kit("Frame")
    for s in (1, -1):
        k.put(body.lathe("hub", (s * 0.900, 0, 0), (s, 0, 0), [(0.0, 0.0), (0.060, 0.0), (0.060, 0.050), (0.098, 0.058), (0.104, 0.070), (0.104, 0.122), (0.094, 0.134), (0.050, 0.140), (0.044, 0.152), (0.0, 0.152)], 26), look["trim"], BRASS, flat=35)
        k.put(body.lathe("knuckle", (s * 0.840, 0, 0), (s, 0, 0), [(0.0, 0.0), (0.030, 0.0), (0.038, 0.008), (0.038, 0.062), (0.0, 0.062)], 18), "77736c", STEEL, flat=35)
        for i in range(6):
            a = math.tau * i / 6
            k.put(hexbolt((s * 1.032, 0.074 * math.cos(a), 0.074 * math.sin(a)), (s, 0, 0), 0.013, 0.010), "8d8a83", STEEL)
        line = body.curve([(s * 0.920, 0, 0), (s * 0.840, 0, -0.090), (s * 0.730 * CABIN, 0, -0.337 * CABIN)], 4)
        k.put(body.tube("hanger", line, [0.022] * len(line), 8), "77736c", STEEL)
    arc = [(0.872 * math.cos(a), 0.0, 0.872 * math.sin(a)) for a in np.linspace(0.0, math.pi, 31)]
    k.put(body.tube("hoop", arc, [0.017] * len(arc), 8), "77736c", STEEL)
    k.put(body.tube("arm", body.curve([(0, 0.0, 0.872), (0, 0.16, 0.850), (0, 0.29, 0.785)], 4), [0.009] * 9, 7), "77736c", STEEL)
    for at, way, m in ((v3(LAMP_AT), v3((0, 0, -1)), 0.72), (v3(FRONT_LAMP_AT), v3((0, -0.30, -0.954)), 0.62)):
        shade = [(0.0, 0.0), (0.030, 0.0), (0.034, 0.022), (0.085, 0.055), (0.120, 0.078), (0.123, 0.084), (0.116, 0.083), (0.080, 0.062), (0.028, 0.032), (0.0, 0.032)]
        bulb = [(0.016, 0.0), (0.030, 0.018), (0.036, 0.040), (0.028, 0.062), (0.012, 0.072), (0.0, 0.074)]
        k.put(body.lathe("shade", at - way * 0.085 * m, way, [(r * m, h * m) for r, h in shade], 26), look["coat"], PAINT, flat=40)
        k.put(body.lathe("bulb", at - way * 0.054 * m, way, [(r * m, h * m) for r, h in bulb], 14), "ffe2b0", LAMP, flat=60)
    return k


def rail(look):
    """The ring that gun, hook and arms run on, hung from both hubs, with the pilot's spanner clipped to it."""
    k, h, w = Kit("Ring"), 0.022, 0.010
    k.put(ring("ring", [(RING_R - w, RING_Z - h), (RING_R + w * 0.4, RING_Z - h), (RING_R + w, RING_Z - h * 0.55), (RING_R + w, RING_Z + h * 0.55), (RING_R + w * 0.4, RING_Z + h),
                        (RING_R - w, RING_Z + h), (RING_R - w * 0.2, RING_Z + h * 0.45), (RING_R - w * 0.2, RING_Z - h * 0.45)], 96, "z"), "77736c", STEEL, flat=30)
    for s in (1, -1):
        k.put(box("drop", (s * 1.036, 0, -0.085), (0.012, 0.042, 0.092)), "5e5a55", STEEL, bevel=0.006)
    spanner(k, look)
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


# The arms keep low and a thumb's width off the turning shell: what stands high or thick there hides the way ahead.
BOOM = [(1.095, -0.130), (1.112, 0.080), (1.040, 0.400), (0.865, 0.705), (0.665, 0.905), (0.495, 1.060)]  # out and up, on the right side
BOOM_R = (0.055, 0.045)  # at the foot and at the head
HEAD_X, HEAD_Z, HEAD = 0.298, 1.085, 0.70  # where the electrodes face each other, and their size
SAIL_AT = (1.234, 0.600)  # the glide sail hangs here, on a bracket: right and up from the middle of the ball


def sail_mounts(gun):
    """SailMountL and SailMountR sit just outside arm and cable and turn with the arms. Not mirrored: x is right on both."""
    for name, s in (("SailMountL", -1), ("SailMountR", 1)):
        mark = bpy.data.objects.new(name, None)
        bpy.context.scene.collection.objects.link(mark)
        mark.parent = gun
        mark.location = (s * SAIL_AT[0], 0.0, SAIL_AT[1] - RING_Z)
        print("MOUNT", name, (s * SAIL_AT[0], SAIL_AT[1]))


def booms(k, look):
    """Two arms that rise from the ring round the glass and hold the electrodes face to face over the crown.
    Drawn where they stand on the finished ball, then moved to where the rest of the carriage is drawn."""
    first = len(k.obs)
    for s in (1, -1):
        spot = lambda x, z, s=s: v3((s * x, 0.0, z))
        k.put(box("foot", spot(1.085, RING_Z), (0.066, 0.125, 0.072)), "77736c", STEEL, bevel=0.014)
        # The bearing: a race bolted against the shell, a brass hub that turns in it, and the arm grows out of the hub.
        k.put(body.lathe("race", spot(0.925, RING_Z), (s, 0, 0), [(0.0, 0.0), (0.158, 0.0), (0.168, 0.012), (0.168, 0.072), (0.156, 0.084), (0.122, 0.084), (0.114, 0.072), (0.0, 0.072)], 32), "77736c", STEEL, flat=35)
        k.put(body.lathe("hub", spot(0.990, RING_Z), (s, 0, 0), [(0.0, 0.0), (0.106, 0.0), (0.106, 0.040), (0.096, 0.052), (0.096, 0.100), (0.084, 0.112), (0.0, 0.112)], 28), look["trim"], BRASS, flat=35)
        for i in range(8):
            a = math.tau * (i + 0.5) / 8
            k.put(hexbolt(spot(1.007, RING_Z + 0.139 * math.sin(a)) + v3((0, 0.139 * math.cos(a), 0)), (s, 0, 0), 0.015, 0.012), "8d8a83", STEEL)
        for y in (-0.085, 0.085):
            for z in (-0.026, 0.026):
                k.put(hexbolt(spot(1.151, RING_Z + z) + v3((0, y, 0)), (s, 0, 0), 0.017, 0.013), "8d8a83", STEEL)
        line = body.curve([spot(x, z) for x, z in BOOM], 5)
        k.put(body.tube("boom", line, np.linspace(*BOOM_R, len(line)), 14), look["boom"], BRASS, flat=50)
        ways = np.gradient(line, axis=0)
        ways /= length(ways)[:, None]
        for i in (1, 9, 17):
            r = BOOM_R[0] + (BOOM_R[1] - BOOM_R[0]) * i / (len(line) - 1)
            k.put(body.lathe("collar", line[i] - ways[i] * 0.026, ways[i], [(r * 0.9, 0.0), (r + 0.010, 0.0), (r + 0.013, 0.008), (r + 0.013, 0.044), (r + 0.010, 0.052), (r * 0.9, 0.052)], 16), *(("e8dab6", PAINT) if i == 9 else (look["trim"], BRASS)), flat=35)
        # A spring round the foot of the arm takes the knocks.
        turns = np.linspace(0, 1, 97)
        middle, side_y = np.stack([np.interp(turns * 5.0 + 1.9, range(len(line)), np.array(line)[:, c]) for c in range(3)], 1), v3((0, 1, 0))
        across = np.cross(ways[4], side_y)
        coil = [m + (across * math.cos(t * math.tau * 6) + side_y * math.sin(t * math.tau * 6)) * 0.068 for m, t in zip(middle, turns)]
        k.put(body.tube("spring", coil, [0.0095] * len(coil), 7), "8f8b83", STEEL, flat=60)
        cable = [q * (1 + 0.074 / float(np.linalg.norm(q))) for q in line[8:-2]]
        k.put(body.tube("cable", [line[7], *cable, line[-1]], [0.013] * (len(cable) + 2), 7), "2a2421", HIDE)
        # The bracket for the glide sail: a short pin with an eye, from the arm out to where the sail hangs.
        k.put(body.tube("bracket", [line[12], spot(*SAIL_AT)], [0.020, 0.016], 8), "77736c", STEEL)
        k.put(body.lathe("eye", spot(*SAIL_AT) - v3((0, 0.022, 0)), (0, 1, 0), [(0.014, 0.0), (0.034, 0.0), (0.036, 0.006), (0.036, 0.038), (0.034, 0.044), (0.014, 0.044)], 16), look["trim"], BRASS, flat=35)
        # the head: a dark coil case, two glazed skirts, a copper ball
        way, small = v3((-s, 0, 0)), lambda rows: [(r * HEAD, h * HEAD) for r, h in rows]
        k.put(body.lathe("case", spot(HEAD_X + 0.280 * HEAD, HEAD_Z), way, small([(0.0, -0.070), (0.090, -0.070), (0.122, -0.050), (0.122, 0.040), (0.106, 0.050), (0.106, 0.124), (0.122, 0.132), (0.122, 0.176), (0.086, 0.196), (0.0, 0.196)]), 20), "4c4843", STEEL, flat=35)
        k.put(body.lathe("band", spot(HEAD_X + 0.220 * HEAD, HEAD_Z), way, small([(0.100, -0.006), (0.115, -0.003), (0.115, 0.061), (0.100, 0.064)]), 20), "b5673a", BRASS, flat=35)
        k.put(body.lathe("skirts", spot(HEAD_X + 0.095 * HEAD, HEAD_Z), way, small([(0.044, 0.0), (0.084, 0.010), (0.096, 0.024), (0.091, 0.036), (0.048, 0.052), (0.072, 0.060), (0.082, 0.073), (0.077, 0.084), (0.040, 0.100), (0.0, 0.102)]), 22), "efe4c8", GLAZE, flat=60)
        k.put(body.lathe("tip", spot(HEAD_X, HEAD_Z), way, small([(0.022, 0.0), (0.022, 0.056), (0.044, 0.062), (0.059, 0.084), (0.062, 0.106), (0.052, 0.134), (0.028, 0.154), (0.0, 0.158)]), 18), "c77a45", BRASS, flat=60)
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
    made = [finish(seat(look), []), finish(frame(look), []), finish(rail(look), [])]
    for part, pivot in ((hook(look), (0, 0, 0)), (spark_gun(look), (0, 0, 0)), (hook_drum(look), DRUM_AT), (hook_arm(look), ARM_AT), (claw(look), ARM_AT)):
        ob = finish(part, [])
        inward = Vector((0, RING_R - BUILT_R, 0))
        on_axis = tuple(pivot) == (0, 0, 0)  # what runs round the ring turns about the ball's middle
        ob.data.transform(Matrix.Translation((inward if on_axis else Vector()) - Vector(pivot)))
        ob.location = Vector(pivot) + Vector((0, 0, RING_Z)) + (Vector() if on_axis else inward)
        made.append(ob)
    sail_mounts(next(ob for ob in made if ob.name == "Gun"))
    for name, at in MARKS.items():
        mark = bpy.data.objects.new(name, None)
        mark.location = at
        bpy.context.scene.collection.objects.link(mark)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_animations=False, export_materials="EXPORT",
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_active_vertex_color_when_no_material=True, export_image_format="NONE")
    print("BALL", {o.name: sum(len(f.vertices) - 2 for f in o.data.polygons) for o in made}, os.path.getsize(out) // 1024, "kB")


main()
