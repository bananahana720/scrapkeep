"""The ball a pilot drives: two forged rims, a glass band between them, hinged petals over each hub,
a seat hung level inside and a level ring round the outside that carries the weapon.

blender -b -P ball.py -- <pilot> <out glb>

Pilot space: +X the pilot's right (the axle), +Y ahead, +Z up, ball radius 1 m. Nodes in the file:
  Rims   turns with the roll    Level   stays level    Glass   the band, turns with the roll
  Hook, HookArm, Gun            carriages that run round the weapon ring, and the arm that swings out of the first
  Rims_c2..c5 and Level_c2..c5  what each turn of the craft adds
Vertex data for character_metal.gdshader: COLOR = coat colour (linear) and kind, UV = worn edge and open sky,
UV2 = petal number and how far this point swings with it.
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

PAINT, STEEL, BRASS, GLAZE, HIDE = 0.0, 0.25, 0.5, 0.75, 1.0
PETALS = 8
RIM_X, RIM_R, HUB_R = 0.455, 0.985, 0.30

LOOKS = {
    "sable": {"coat": "3f7a78", "trim": "ad8748", "hide": "6b3d22", "yoke": "insulators"},
}


class Kit:
    """Parts of one node, each with its colour and kind."""

    def __init__(self, name):
        self.name, self.obs = name, []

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
        for key, value, size in (("tone", np.append(srgb(colour) if isinstance(colour, str) else colour, kind), 4),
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


def dome(s, a, t, lift=0.0):
    """A point on the side of the ball: t 0 at the rim, 1 at the hub."""
    x = 0.475 + (0.925 - 0.475) * t
    r = math.sqrt(max(0.0, 0.985 ** 2 - x * x)) + 0.0
    d = v3((x, r * math.cos(a), r * math.sin(a)))
    d = d * (1 + lift / float(np.linalg.norm(d)))
    return d * v3((s, 1, 1))


def rims(look):
    k = Kit("Rims")
    for s in (1, -1):
        # a rail section: worn tread, two flanges, a deep web
        w = 0.046
        prof = [(0.985, -w), (0.992, -w + 0.008), (0.992, w - 0.008), (0.985, w), (0.955, w), (0.948, w * 0.45), (0.902, w * 0.45), (0.894, w), (0.872, w),
                (0.872, -w), (0.894, -w), (0.902, -w * 0.45), (0.948, -w * 0.45), (0.955, -w)]
        k.put(ring("rim", [(r, s * (RIM_X + h)) for r, h in prof], 84), "77736c", STEEL, flat=30)
        for i in range(28):
            a = math.tau * (i + 0.5) / 28
            for side in (1, -1):
                k.put(rivet(round_x(a, s * RIM_X + side * w * 0.45, 0.925), (side, 0, 0), 0.0125, 0.009), "8d8a83", STEEL)
        for i in range(14):  # clamps that hold the glass
            a = math.tau * i / 14
            m = clay.rot(x=math.degrees(a))
            k.put(box("clamp", round_x(a, s * (RIM_X - 0.066), 0.948), (0.030, 0.034, 0.010), m[:, [0, 2, 1]] * v3((1, 1, 1))), look["trim"], BRASS, bevel=0.004)
            k.put(hexbolt(round_x(a, s * (RIM_X - 0.066), 0.958), round_x(a, 0, 1), 0.0125, 0.010), "77736c", STEEL)
        # petals
        for i in range(PETALS):
            c = math.tau * (i + 0.5) / PETALS
            wide = math.tau / PETALS * 0.5 - 0.022
            n = i + (0 if s > 0 else PETALS)
            us, vs = np.linspace(-1, 1, 7), np.linspace(0.0, 1.0, 9)
            edge = lambda u, t: c + u * (wide - 0.012 * t)
            k.put(sheet("petal", lambda u, t: dome(s, edge(u, t), t * 0.93 + 0.02), us, vs, 0.018), look["coat"], PAINT, n, 0.005)
            # a pressed frame round each petal, a spine down the middle, the hinge and its knuckles
            rail = lambda u, t0, t1, w_, h: sheet("rail", lambda uu, t: dome(s, edge(u, t0 + (t1 - t0) * t) + uu * w_, (t0 + (t1 - t0) * t) * 0.93 + 0.02, h), (-1, 1), np.linspace(0, 1, 8), h + 0.004)
            for u in (-0.90, 0.90):
                k.put(rail(u, 0.03, 0.97, 0.026, 0.012), "77736c", STEEL, n, 0.004)
            k.put(rail(0.0, 0.10, 0.90, 0.030, 0.020), look["coat"], PAINT, n, 0.006)
            for t in (0.05, 0.95):
                k.put(sheet("cross", lambda u, v, t=t: dome(s, edge(u * 0.90, t), t * 0.93 + 0.02 + v * 0.030, 0.013), np.linspace(-1, 1, 6), (-1, 1), 0.017), "77736c", STEEL, n, 0.004)
            for u in (-0.90, 0.90):
                for t in np.linspace(0.10, 0.90, 6):
                    at = dome(s, edge(u, t), t * 0.93 + 0.02, 0.011)
                    k.put(rivet(at, at, 0.0095, 0.007), "8d8a83", STEEL, n)
            for u in (-0.55, 0.0, 0.55):
                a = c + u * wide
                way = v3((0, -math.sin(a), math.cos(a)))
                at = round_x(a, s * 0.500, 0.868)
                k.put(body.lathe("knuckle", at - way * 0.045, way, [(0.0, 0.0), (0.019, 0.0), (0.021, 0.004), (0.021, 0.086), (0.019, 0.090), (0.0, 0.090)], 10), look["trim"] if u else "77736c", BRASS if u else STEEL, n if u else -1, flat=50)
        # hub: bearing housing, bolt circle, grease cap
        hub = [(0.0, 0.86), (0.335, 0.86), (0.350, 0.872), (0.350, 0.900), (0.325, 0.918), (0.262, 0.924), (0.250, 0.940), (0.250, 0.962), (0.236, 0.974), (0.160, 0.978), (0.150, 0.966), (0.118, 0.966), (0.0, 0.966)]
        k.put(body.lathe("hub", (0, 0, 0), (s, 0, 0), hub, 40), "77736c", STEEL, flat=35)
        k.put(body.lathe("band", (0, 0, 0), (s, 0, 0), [(0.2515, 0.944), (0.258, 0.946), (0.258, 0.958), (0.2515, 0.960)], 40), look["trim"], BRASS)
        for i in range(16):
            a = math.tau * (i + 0.5) / 16
            k.put(hexbolt(round_x(a, s * 0.918, 0.292), (s, 0, 0), 0.017, 0.014), "8d8a83", STEEL)
        for i in range(PETALS):  # spokes behind the petals, seen when they open
            a = math.tau * i / PETALS
            k.put(body.tube("spoke", [round_x(a, s * 0.49, 0.875), round_x(a, s * 0.70, 0.62), round_x(a, s * 0.855, 0.27)], [0.024, 0.020, 0.026], 8), "5e5a55", STEEL)
    return k


def level(look):
    k = Kit("Level")
    # outside: the weapon ring on two arms from the hub pins
    R, h, w = 1.135, 0.030, 0.016
    k.put(ring("ring", [(R - w, -h), (R + w * 0.4, -h), (R + w, -h * 0.55), (R + w, h * 0.55), (R + w * 0.4, h), (R - w, h), (R - w, h * 0.6), (R - w * 0.2, h * 0.45), (R - w * 0.2, -h * 0.45), (R - w, -h * 0.6)], 96, "z"), "77736c", STEEL, flat=30)
    for i in range(48):
        a = math.tau * (i + 0.5) / 48
        k.put(box("tooth", (R * math.cos(a), R * math.sin(a), h + 0.006), (0.011, 0.016, 0.009), clay.rot(z=math.degrees(a))), look["trim"], BRASS)
    for s in (1, -1):
        pin = [(0.0, 0.94), (0.105, 0.94), (0.105, 0.995), (0.120, 1.002), (0.120, 1.040), (0.105, 1.050), (0.070, 1.054), (0.066, 1.110), (0.0, 1.110)]
        k.put(body.lathe("pin", (0, 0, 0), (s, 0, 0), pin, 28), look["trim"], BRASS, flat=35)
        k.put(box("shoe", (s * 1.125, 0, 0), (0.030, 0.090, 0.055)), "77736c", STEEL, bevel=0.012)
        for y in (-0.06, 0.06):
            k.put(hexbolt((s * 1.155, y, 0.0), (s, 0, 0), 0.017, 0.014), "8d8a83", STEEL)
    # inside: the seat frame hangs from the hubs
    for s in (1, -1):
        k.put(body.tube("hanger", body.curve([(s * 0.88, 0, 0), (s * 0.80, -0.02, -0.10), (s * 0.70, -0.04, -0.34), (s * 0.44, -0.04, -0.60), (s * 0.20, -0.04, -0.68)], 5), [0.030] * 21, 10), "5e5a55", STEEL)
    k.put(ring("gimbal", [(0.735, -0.355), (0.760, -0.355), (0.766, -0.349), (0.766, -0.325), (0.760, -0.319), (0.735, -0.319)], 60, "z"), look["trim"], BRASS, flat=30)
    k.put(box("deck", (0, 0.02, -0.665), (0.27, 0.40, 0.014)), "5e5a55", STEEL, bevel=0.006)
    for x in (-0.24, 0.24):
        k.put(body.tube("runner", [(x, -0.36, -0.635), (x, 0.44, -0.635)], [0.020, 0.020], 8), "77736c", STEEL)
    # a low bucket seat: shell, stuffed leather in channels, piping
    seat = clay.Clay().add(clay.block((0, 0.02, -0.535), (0.205, 0.215, 0.046), 0.040)).add(clay.block((0, -0.205, -0.375), (0.205, 0.045, 0.190), 0.040, clay.rot(x=12)), 0.05)
    seat.add(clay.limb((0.195, 0.16, -0.470), (0.200, -0.17, -0.400), 0.036, 0.042), 0.03)
    seat.relief(lambda p: -0.010 * np.exp(-((np.abs(np.mod(p[:, 0] + 0.0325, 0.065) - 0.0325) / 0.0075) ** 2)) * (np.abs(p[:, 0]) < 0.17) * clay.ramp(np.abs(p[:, 0]), 0.175, 0.150))
    k.put(seat.mesh("seat", (-0.27, -0.33, -0.62), (0.27, 0.27, -0.13), 0.006, 2600), look["hide"], HIDE, flat=180)
    shell = clay.Clay().add(clay.block((0, 0.01, -0.585), (0.215, 0.225, 0.030), 0.024)).add(clay.block((0, -0.262, -0.395), (0.215, 0.018, 0.205), 0.016, clay.rot(x=12)), 0.03)
    k.put(shell.mesh("bucket", (-0.27, -0.36, -0.65), (0.27, 0.28, -0.13), 0.007, 700), look["coat"], PAINT, flat=60)
    for x in (-0.16, 0.16):
        k.put(body.tube("leg", [(x, -0.05, -0.665), (x, -0.05, -0.60)], [0.026, 0.026], 10), "77736c", STEEL)
    # the desk in front: low, so the pilot is never hidden
    k.put(box("desk", (0, 0.60, -0.330), (0.215, 0.050, 0.085), clay.rot(x=-28)), look["coat"], PAINT, bevel=0.014)
    k.put(body.tube("post", [(0, 0.44, -0.655), (0, 0.60, -0.40)], [0.034, 0.028], 10), "5e5a55", STEEL)
    face = clay.rot(x=-28)
    out = face @ v3((0, -1, 0))
    for x, r in ((-0.120, 0.052), (0.0, 0.062), (0.120, 0.052)):
        at = v3((x, 0.60, -0.330)) + out * 0.050
        k.put(body.lathe("bezel", at, out, [(r, 0.0), (r, 0.012), (r * 0.94, 0.018), (r * 0.84, 0.018), (r * 0.82, 0.008), (0.0, 0.008)], 24), look["trim"], BRASS, flat=35)
        k.put(body.lathe("dial", at, out, [(r * 0.80, 0.0095), (0.0, 0.0095)], 20), "e6dcc3", GLAZE)
        k.put(box("needle", at + out * 0.0125, (0.0022, 0.0015, r * 0.52), face @ clay.rot(y=-35 + 250 * x)), "8e2a1c", PAINT)
    if look["yoke"] == "insulators":
        lantern(k, look)
    return k


def lantern(k, look):
    """Sable's outline: a carrying bail over the top with three glazed insulators and a copper line."""
    arc = [(1.105 * math.cos(a), 0.0, 1.105 * math.sin(a)) for a in np.linspace(math.radians(4), math.radians(176), 33)]
    k.put(body.tube("bail", arc, [0.026] * 33, 10, flat=0.7), "77736c", STEEL)
    tops = []
    for deg, tall in ((62, 1.0), (90, 1.18), (118, 1.0)):
        a = math.radians(deg)
        way = v3((math.cos(a), 0, math.sin(a)))
        at = way * 1.105
        k.put(body.lathe("foot", at, way, [(0.046, -0.026), (0.046, 0.030), (0.034, 0.040), (0.0, 0.040)], 16), look["trim"], BRASS, flat=35)
        prof, z = [(0.024, 0.036)], 0.036
        for i in range(3):
            r = 0.062 - 0.006 * i
            prof += [(0.028, z), (r * 0.80, z + 0.004 * tall), (r, z + 0.012 * tall), (r * 0.96, z + 0.021 * tall), (0.034, z + 0.036 * tall)]
            z += 0.040 * tall
        prof += [(0.026, z), (0.030, z + 0.012), (0.022, z + 0.022), (0.0, z + 0.024)]
        k.put(body.lathe("insulator", at, way, prof, 22), "6b2f1a", GLAZE, flat=60)
        tops.append(at + way * (z + 0.006))
    ends = [v3((1.105 * math.cos(math.radians(d)), 0.0, 1.105 * math.sin(math.radians(d)))) for d in (24, 156)]
    line = [ends[0], tops[0], tops[1], tops[2], ends[1]]
    for a, b in zip(line[:-1], line[1:]):
        sag = [a + (b - a) * t + v3((0, 0, -0.030 * math.sin(math.pi * t))) + (a + b) * 0.012 * math.sin(math.pi * t) for t in np.linspace(0, 1, 8)]
        k.put(body.tube("line", sag, [0.0095] * 8, 7), "b5673a", BRASS)
    for e in ends:
        way = e / np.linalg.norm(e)
        k.put(body.lathe("clip", e, way, [(0.036, -0.03), (0.036, 0.022), (0.020, 0.032), (0.0, 0.032)], 12), look["trim"], BRASS, flat=35)


RING_R = 1.135
ARM_AT = (0.0, 1.150, -0.085)


def carriage(k, look, up):
    """A block that clamps the ring with four rollers. up: +1 rides above it, -1 hangs below."""
    k.put(box("block", (0, RING_R + 0.002, up * 0.058), (0.085, 0.050, 0.022)), "77736c", STEEL, bevel=0.008)
    for x in (-0.055, 0.055):
        for y in (-0.046, 0.046):
            k.put(body.lathe("roller", (x, RING_R + y, up * 0.040), (0, 0, -up), [(0.0, 0.0), (0.021, 0.0), (0.023, 0.004), (0.017, 0.018), (0.017, 0.030), (0.023, 0.044), (0.021, 0.048), (0.0, 0.048)], 14), look["trim"], BRASS, flat=35)


def hook(look):
    """The harpoon's winch: a drum of copper line under the ring. The arm that aims it is a part of its own."""
    k = Kit("Hook")
    carriage(k, look, -1)
    for x in (-0.078, 0.078):
        k.put(sheet_plate([(1.085, -0.075), (1.205, -0.075), (1.222, -0.105), (1.180, -0.205), (1.110, -0.205), (1.068, -0.150)], x, 0.008), look["coat"], PAINT, bevel=0.003)
        k.put(hexbolt((x + math.copysign(0.008, x), 1.150, -0.085), (math.copysign(1, x), 0, 0), 0.020, 0.014), "8d8a83", STEEL)
    drum = [(0.0, -0.066), (0.058, -0.066), (0.058, -0.056)]
    for i in range(7):
        z = -0.052 + i * 0.0150
        drum += [(0.040, z), (0.0475, z + 0.0037), (0.0475, z + 0.0112)]
    drum += [(0.040, 0.054), (0.058, 0.056), (0.058, 0.066), (0.0, 0.066)]
    k.put(body.lathe("drum", (0, 1.145, -0.155), (1, 0, 0), drum, 22), "b5673a", BRASS, flat=35)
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


def spark_gun(look):
    """Sable's arc caster: a wound coil behind three glazed skirts, a copper ball between two horns."""
    k = Kit("Gun")
    carriage(k, look, 1)
    k.put(body.lathe("turntable", (0, RING_R, 0.078), (0, 0, 1), [(0.0, 0.0), (0.066, 0.0), (0.066, 0.014), (0.050, 0.022), (0.0, 0.022)], 24), look["trim"], BRASS, flat=35)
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
    return k


def glass():
    xs = np.linspace(-(RIM_X - 0.040), RIM_X - 0.040, 7)
    prof = [(0.952 - 0.022 * (x / 0.415) ** 2, x) for x in xs]
    rows = [round_x(math.tau * k / 84, x, r) for k in range(84) for r, x in prof]
    ob = body.obj("Glass", rows, body.net((84, 7), close_v=True), [(k / 84.0, j / 6.0) for k in range(84) for j in range(7)])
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
    made = [finish(rims(look), []), finish(level(look), []), finish(hook(look), []), finish(spark_gun(look), [])]
    for part, pivot in ((hook_arm(look), ARM_AT), (claw(look), ARM_AT)):
        ob = finish(part, [])
        ob.data.transform(Matrix.Translation(-Vector(pivot)))
        ob.location = pivot
        made.append(ob)
    body.slot(glass(), "glass")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_animations=False, export_materials="EXPORT",
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_active_vertex_color_when_no_material=True, export_image_format="NONE")
    print("BALL", {o.name: sum(len(f.vertices) - 2 for f in o.data.polygons) for o in made}, os.path.getsize(out) // 1024, "kB")


main()
