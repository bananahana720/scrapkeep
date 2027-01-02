"""The plants: junipers, cottonwood, brush and grass for world one, dead brush for the Pit,
fern, moss and hanging roots for the Sinkhole, wind-bent pines and cushion plants
for the high ledges.

  blender -b --python-exit-code 1 -P tools/blender/plants/models.py [-- name ...]

Built from nothing, y up, metres, foot at the origin. Each glb holds one node per step
of detail (lod0, lod1, ...) with up to two materials, "bark" and "leaf", that the game
swaps for its plant shader. Vertex data the shader reads:
  uv    place in the bark tile or in the leaf atlas
  uv2   x how far the wind carries the vertex (0 rooted .. 1 free tip), y the phase of
        its limb
  color rgb tint times 0.8, a how much sky reaches it
"""
import functools
import json
import math
import os
import random
import struct
import sys

from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import saguaro_form  # noqa: E402
import tiles  # noqa: E402

OUT = os.path.normpath(os.path.join(HERE, "..", "..", "..", "assets", "plants"))
UP = Vector((0.0, 1.0, 0.0))


class Surface:
    def __init__(self):
        self.pos, self.nor, self.uv, self.uv2, self.col, self.idx = [], [], [], [], [], []

    def vert(self, p, n, uv, wind, phase, tint, ao):
        self.pos.append(tuple(p))
        self.nor.append(tuple(n.normalized()))
        self.uv.append(uv)
        self.uv2.append((wind, phase))
        self.col.append(tuple(max(0, min(255, round(c * 204))) for c in tint) + (max(0, min(255, round(ao * 255))),))
        return len(self.pos) - 1

    def quad(self, a, b, c, d):
        self.idx += [a, b, c, a, c, d]


class Step:
    def __init__(self):
        self.bark, self.leaf = Surface(), Surface()

    def triangles(self):
        return (len(self.bark.idx) + len(self.leaf.idx)) // 3


def jitter(rng, k):
    return Vector((rng.uniform(-k, k), rng.uniform(-k, k), rng.uniform(-k, k)))


def limb(rng, start, direction, length, parts, wander, lift):
    """A crooked path: every part turns a little at random and toward (or from) the sky."""
    pts = [start.copy()]
    d = direction.normalized()
    step = length / parts
    for _ in range(parts):
        d = (d + jitter(rng, wander) + UP * lift).normalized()
        pts.append(pts[-1] + d * step)
    return pts


def along(pts, t):
    f = max(0.0, min(0.999, t)) * (len(pts) - 1)
    i = int(f)
    return pts[i].lerp(pts[i + 1], f - i), (pts[i + 1] - pts[i]).normalized()


def tube(surface, pts, radii, sides, wind=(0.0, 0.0), phase=0.0, tint=(1, 1, 1), ao=(1.0, 1.0),
         flute=0.0, lobes=5, twist=1.6, flare=0.0, bark_m=0.55):
    """A limb with a ridged, spiralling cross-section."""
    frame = None
    rings = []
    run = 0.0
    turns = max(1, round(math.tau * radii[0] / bark_m))
    for i, p in enumerate(pts):
        ahead = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        if frame is None:
            side = ahead.cross(Vector((0.0, 0.0, 1.0)) if abs(ahead.z) < 0.9 else Vector((1.0, 0.0, 0.0))).normalized()
        else:
            side = frame - ahead * frame.dot(ahead)
            side.normalize()
        frame = side
        other = ahead.cross(side).normalized()
        if i:
            run += (p - pts[i - 1]).length
        t = i / (len(pts) - 1)
        ring = []
        for j in range(sides + 1):
            a = math.tau * (j % sides) / sides
            wave = math.sin(lobes * a + twist * run * 2.0) * 0.65 + math.sin((lobes * 2 + 1) * a - twist * run * 3.1 + 1.3) * 0.35
            root = max(0.0, 1.0 - run / 0.34) ** 2 * flare * max(0.0, math.sin(lobes * a + 0.6)) ** 2
            r = radii[i] * (1.0 + flute * wave + root)
            out = side * math.cos(a) + other * math.sin(a)
            # Lean the normal with the ridge so the furrows catch the light.
            slope = flute * lobes * math.cos(lobes * a + twist * run * 2.0) * 0.65
            tangent = other * math.cos(a) - side * math.sin(a)
            n = out - tangent * slope
            ring.append(surface.vert(p + out * r, n, (turns * j / sides, run / 1.1), wind[0] + (wind[1] - wind[0]) * t,
                                     phase, tint, ao[0] + (ao[1] - ao[0]) * t))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for j in range(sides):
            surface.quad(a[j], a[j + 1], b[j + 1], b[j])


def card(surface, slot, base, up, face, size, crown, wind, phase, tint, ao, rows=2, curl=0.16, soft=0.7,
         uv_box=(0.0, 1.0), sheet=tiles.uv):
    """One picture from the atlas, standing on base, growing along up and bellied toward
    face. Its normals lean away from crown, so a clump takes the light as one soft mass."""
    up = up.normalized()
    face = (face - up * face.dot(up)).normalized()
    side = up.cross(face).normalized()
    ids = []
    for r in range(rows + 1):
        v = r / rows
        lift = face * (math.sin(v * math.pi) * curl * size[1])
        row = []
        for c, u in enumerate((0.0, 1.0)):
            p = base + up * (v * size[1]) + side * ((u - 0.5) * size[0]) + lift
            n = face * (1.0 - soft) + (p - crown).normalized() * soft
            row.append(surface.vert(p, n, sheet(slot, uv_box[0] + (uv_box[1] - uv_box[0]) * u, v),
                                    wind * (0.45 + 0.55 * v), phase, tint, ao))
        ids.append(row)
    for a, b in zip(ids, ids[1:]):
        surface.quad(a[0], a[1], b[1], b[0])


def tint_of(rng, spread=0.1, warm=0.05):
    k = 1.0 + rng.uniform(-spread, spread)
    w = rng.uniform(-warm, warm)
    return (k * (1.0 + w), k, k * (1.0 - w))


# --- pinyon-juniper -------------------------------------------------------

# A juniper's living limbs, (azimuth, rise, length, thickness), and its deadwood,
# (azimuth, rise, where up the trunk it leaves, length).
UPRIGHT = {"lean": (0.0, 0.0), "stump": 0.0,
           "leaders": [(0.5, 0.74, 2.5, 0.14), (2.55, 0.46, 2.6, 0.125), (4.35, 0.56, 2.4, 0.115), (5.5, 0.18, 2.0, 0.085),
                       (1.55, 0.95, 1.8, 0.09)],
           "snags": [(1.4, 1.2, 1.5, 2.3), (3.5, 0.2, 1.0, 1.2), (0.0, 0.1, 0.7, 0.8)]}
# Pushed over by years of one wind: everything grows off to the same side.
LEANING = {"lean": (0.85, 0.2), "stump": 0.0,
           "leaders": [(0.15, 0.3, 2.7, 0.15), (5.6, 0.5, 2.2, 0.12), (0.95, 0.62, 2.0, 0.11), (0.5, 0.05, 1.7, 0.08)],
           "snags": [(3.3, 0.55, 1.0, 1.7), (2.6, 0.1, 0.8, 1.0), (4.0, 0.3, 0.9, 0.7)]}
# Its top snapped off long ago; what still lives hangs mostly to one side.
BROKEN = {"lean": (-0.18, 0.1), "stump": 1.9,
          "leaders": [(3.3, 0.34, 2.5, 0.13), (2.5, 0.06, 1.6, 0.1), (4.1, 0.55, 1.4, 0.085)],
          "snags": [(0.3, 0.45, 1.0, 1.5), (2.3, 0.05, 0.7, 1.1), (4.6, 1.1, 0.9, 0.9)]}


def juniper(seed, detail, form=UPRIGHT):
    rng = random.Random(seed)
    step = Step()
    sides = 22 if detail == 0 else 8
    trunk = [Vector((0.0, -0.22, 0.0))]
    for i in range(1, 8):
        y = i * 0.135
        lean_x, lean_z = form["lean"]
        trunk.append(Vector((math.sin(y * 4.2) * 0.11 + (0.1 + lean_x * y) * y, y - 0.05,
                             math.cos(y * 3.3) * 0.08 - 0.08 + lean_z * y * y)))
    radii = [0.3, 0.27, 0.235, 0.21, 0.19, 0.18, 0.172, 0.165]
    tube(step.bark, trunk, radii, sides, flute=0.2, lobes=5, twist=2.4, flare=0.75, ao=(0.55, 0.85))
    split = trunk[-2]
    wood = []  # (points, phase) of everything that carries needles
    for k, (azimuth, rise, length, thick) in enumerate(form["leaders"]):
        d = Vector((math.cos(azimuth) * (1.0 - rise * 0.5), rise, math.sin(azimuth) * (1.0 - rise * 0.5)))
        pts = limb(rng, split + Vector((0, 0.02 * k, 0)), d, length, 9, 0.3, 0.06 if rise < 0.7 else 0.0)
        phase = rng.random()
        tube(step.bark, pts, [thick * (1.0 - 0.75 * i / 9) for i in range(9)] + [0.003], max(6, sides - 8), wind=(0.0, 0.12), phase=phase,
             flute=0.16, lobes=4, twist=3.0, ao=(0.8, 0.8))
        wood.append((pts, phase, 0.42))
        for b in range(8):
            t = 0.22 + 0.76 * b / 7 + rng.uniform(-0.04, 0.04)
            at, ahead = along(pts, t)
            a = azimuth + (1 if b % 2 else -1) * rng.uniform(0.7, 1.7)
            d2 = Vector((math.cos(a), rng.uniform(-0.12, 0.55), math.sin(a))).normalized() * 0.8 + ahead * 0.35
            sub = limb(rng, at, d2, rng.uniform(0.55, 1.15) * (1.0 - 0.35 * t), 6, 0.3, 0.09)
            sub_phase = rng.random()
            thin = thick * (1.0 - 0.75 * t) * 0.55
            tube(step.bark, sub, [thin * (1.0 - 0.7 * i / 6) + 0.006 for i in range(7)], 6 if detail == 0 else 4,
                 wind=(0.05, 0.4), phase=sub_phase, ao=(0.62, 0.7))
            wood.append((sub, sub_phase, 0.3))
    # Deadwood: a bleached snag above the crown and two bare arms low down.
    for azimuth, rise, up_trunk, length in form["snags"]:
        start = split * min(1.0, up_trunk) + Vector((0, max(0.0, up_trunk - 1.0), 0))
        d = Vector((math.cos(azimuth), rise, math.sin(azimuth)))
        pts = limb(rng, start, d, length, 7, 0.6, 0.13)
        grey = (1.25, 1.23, 1.19)
        tube(step.bark, pts, [0.06 * (1.0 - 0.9 * i / 7) ** 1.3 + 0.003 for i in range(8)], 8 if detail == 0 else 4,
             tint=grey, flute=0.25, lobes=3, twist=5.0, wind=(0.0, 0.08))
        for t in (0.45, 0.62, 0.8):
            at, ahead = along(pts, t)
            twig = limb(rng, at, ahead + jitter(rng, 0.9), rng.uniform(0.25, 0.5), 4, 0.4, 0.03)
            tube(step.bark, twig, [0.016, 0.012, 0.009, 0.006, 0.003], 5 if detail == 0 else 3, tint=grey, wind=(0.02, 0.1))

    if form["stump"] > 0.0:
        # The snapped trunk: still thick where it ends, bleached, torn into splinters.
        pts = limb(rng, split, Vector((0.12, 1.0, -0.08)), form["stump"], 6, 0.2, 0.0)
        tube(step.bark, pts, [0.2, 0.19, 0.175, 0.165, 0.155, 0.14, 0.12], sides, tint=(1.18, 1.14, 1.08), flute=0.3, lobes=5,
             twist=2.0, ao=(0.75, 0.95))
        for k in range(5):
            around = Vector((math.cos(k * 1.4), 0.0, math.sin(k * 1.4))) * 0.06
            splinter = limb(rng, pts[-1] + around, around * 2.0 + UP, rng.uniform(0.14, 0.5), 3, 0.3, 0.0)
            tube(step.bark, splinter, [0.05, 0.03, 0.015, 0.003], 4, tint=(1.3, 1.25, 1.16))
    crown = Vector((0.15 + form["lean"][0] * 1.3, 1.75, form["lean"][1] * 1.3))
    reach = Vector((2.7, 1.6, 2.6))
    clumps = []
    for pts, phase, start in wood:
        for k, t in enumerate((start, (start + 1.0) * 0.5, 1.0, 1.0)):
            at, ahead = along(pts, t)
            if k == 3:
                at = at + jitter(rng, 0.28) + Vector((0, 0.1, 0))
            elif k < 2:
                at = at + jitter(rng, 0.16) + Vector((0, 0.08, 0))
            clumps.append((at, ahead, phase))
    for index, (centre, ahead, phase) in enumerate(clumps):
        # Every fourth clump of a limb sits past its tip; the third hides the tip itself.
        if rng.random() < 0.12 and index % 4 < 2:
            continue
        clump_tint = tint_of(rng, 0.14, 0.07)
        if rng.random() < 0.05:
            clump_tint = (1.25, 1.02, 0.66)  # a dying tuft
        radius = rng.uniform(0.2, 0.32)
        for n in range(22):
            out = jitter(rng, 1.0)
            while out.length_squared > 1.0:
                out = jitter(rng, 1.0)
            at = centre + Vector((out.x * radius, out.y * radius * 0.62, out.z * radius))
            up = (at - centre).normalized() * 0.9 + UP * 0.55 + ahead * 0.35 + jitter(rng, 0.45)
            face = jitter(rng, 1.0) + UP * 0.3
            e = (at - crown)
            shell = min(1.0, math.sqrt((e.x / reach.x) ** 2 + (e.y / reach.y) ** 2 + (e.z / reach.z) ** 2))
            height = max(0.0, min(1.0, (at.y - 0.8) / 2.6))
            ao = min(1.0, (0.3 + 0.8 * shell ** 1.6) * (0.72 + 0.34 * height) * (1.0 + 0.3 * out.y))
            size = rng.uniform(0.25, 0.36)
            slot = tiles.TILES["needles"][(index + n) % 4]
            wind = 0.35 + 0.55 * min(1.0, e.length / 2.6)
            # Draw every number first, so every step of detail shows the same tree.
            if detail == 1 and n % 3:
                continue
            grow = 1.0 if detail == 0 else 1.55
            card(step.leaf, slot, at - up.normalized() * size * grow * 0.35, up, face, (size * grow, size * grow),
                 centre.lerp(crown, 0.45), wind, phase, clump_tint, ao, rows=2 if detail == 0 else 1, curl=0.18, soft=0.72)
    return step


# --- sagebrush -------------------------------------------------------------

def sagebrush(seed, detail, alive=True):
    """A sagebrush; one that is not alive holds only bare twigs."""
    rng = random.Random(seed)
    step = Step()
    crown = Vector((0.0, 0.22, 0.0))
    ends = []
    for s in range(14):
        azimuth = s * 2.39996 + rng.uniform(-0.3, 0.3)
        rise = rng.uniform(0.35, 1.5)
        start = Vector((math.cos(azimuth) * rng.uniform(0.0, 0.07), -0.04, math.sin(azimuth) * rng.uniform(0.0, 0.07)))
        d = Vector((math.cos(azimuth), rise, math.sin(azimuth)))
        length = rng.uniform(0.34, 0.6)
        pts = limb(rng, start, d, length, 5, 0.34, 0.12)
        phase = rng.random()
        tube(step.bark, pts, [0.022 * (1.0 - 0.7 * i / 5) for i in range(6)], 7 if detail == 0 else 3,
             wind=(0.0, 0.3), phase=phase, tint=(1.08, 1.02, 0.92), ao=(0.45, 0.8), flute=0.2, lobes=3, twist=9.0, bark_m=0.3)
        ends.append((pts[-1], (pts[-1] - pts[-2]).normalized(), phase, not alive or s % 7 == 3))
        for k in range(2):
            at, ahead = along(pts, rng.uniform(0.3, 0.75))
            twig = limb(rng, at, ahead + jitter(rng, 0.9) + UP * 0.3, rng.uniform(0.14, 0.3), 3, 0.3, 0.14)
            tube(step.bark, twig, [0.009, 0.007, 0.005, 0.003], 5 if detail == 0 else 3, wind=(0.15, 0.45), phase=phase,
                 tint=(1.1, 1.04, 0.95), ao=(0.55, 0.85), bark_m=0.2)
            ends.append((twig[-1], (twig[-1] - twig[-2]).normalized(), phase, not alive or s % 7 == 3))
    for index, (end, ahead, phase, dead) in enumerate(ends):
        tint = tint_of(rng, 0.12, 0.05)
        for n in range(3 if dead else 9):
            at = end + jitter(rng, 0.075) - ahead * rng.uniform(0.02, 0.13)
            up = ahead * 0.6 + (at - crown).normalized() * 0.55 + UP * 0.55 + jitter(rng, 0.6)
            face = jitter(rng, 1.0)
            size = rng.uniform(0.14, 0.23)
            ao = min(1.0, (0.35 + 1.25 * max(0.0, (at - crown).length - 0.12)) * (0.6 + 0.7 * min(1.0, max(0.0, at.y) / 0.6)))
            slot = tiles.TILES["dead"][n % 2] if dead else tiles.TILES["sage"][(index + n) % 4]
            if detail == 1 and n % 3:
                continue
            grow = 1.0 if detail == 0 else 1.5
            card(step.leaf, slot, at - up.normalized() * size * grow * 0.4, up, face, (size * grow, size * grow),
                 crown, 0.75, phase, (1.0, 0.98, 0.95) if dead else tint, ao, rows=2 if detail == 0 else 1, curl=0.14, soft=0.6)
    # Bare grey sticks poke out of the skirt.
    for s in range(9):
        azimuth = s * 2.1 + 0.7
        at = Vector((math.cos(azimuth) * 0.1, rng.uniform(0.05, 0.22), math.sin(azimuth) * 0.1))
        up = Vector((math.cos(azimuth), rng.uniform(0.0, 0.7), math.sin(azimuth)))
        size = rng.uniform(0.3, 0.46)
        face = jitter(rng, 1.0) + UP
        card(step.leaf, tiles.TILES["dead"][s % 2], at, up, face, (size, size), crown, 0.25, rng.random(), (1.0, 0.98, 0.94),
             0.7, rows=1, curl=0.1, soft=0.4)
    return step


# --- bunch grass ----------------------------------------------------------

def blade(surface, rng, base, azimuth, lean, length, width, strip, droop, parts, wind, phase, tint, ao, taper=1.0):
    out = Vector((math.cos(azimuth), 0.0, math.sin(azimuth)))
    d = (UP * math.cos(lean) + out * math.sin(lean)).normalized()
    side = out.cross(UP).normalized()
    side = (Matrix.Rotation(rng.uniform(-1.2, 1.2), 3, d) @ side).normalized()
    p = base.copy()
    u0, u1 = strip / 8.0 + 0.012, (strip + 1) / 8.0 - 0.012
    rows = []
    bend = rng.uniform(-0.12, 0.12)
    for i in range(parts + 1):
        t = i / parts
        flat = side - d * side.dot(d)
        flat.normalize()
        face = flat.cross(d).normalized()
        if face.y < 0:
            face = -face
        # Blades light like the ground they grow from, not like little mirrors.
        n = face * 0.45 + UP * 0.75 + out * 0.2
        w = width * (1.0 - taper * t ** 1.7) + width * 0.08
        shade = ao[0] + (ao[1] - ao[0]) * min(1.0, t * 1.6)
        row = (surface.vert(p - flat * w * 0.5, n, tiles.uv(tiles.TILES["blades"][0], u0, t * 0.995 + 0.002), wind * t, phase, tint, shade),
               surface.vert(p + flat * w * 0.5, n, tiles.uv(tiles.TILES["blades"][0], u1, t * 0.995 + 0.002), wind * t, phase, tint, shade))
        rows.append(row)
        tip = p.copy()
        p = p + d * (length / parts)
        d = (d - UP * droop * (0.4 + 1.2 * t) / parts * 2.6 + side * bend / parts + jitter(rng, 0.05)).normalized()
    for a, b in zip(rows, rows[1:]):
        surface.quad(a[0], a[1], b[1], b[0])
    return tip, d


def bunchgrass(seed, detail):
    rng = random.Random(seed)
    step = Step()
    if detail == 2:
        # A few pointed blades, each as wide as the many it stands for: the tuft's open top is its outline.
        for i in range(12):
            a = i * 2.4
            lean = 0.08 + 0.7 * (i / 11) ** 0.8
            out = Vector((math.cos(a), 0.0, math.sin(a)))
            side = out.cross(UP)
            strip = (2, 6, 1, 6, 3, 2)[i % 6]
            length = 0.86 - 0.14 * (i % 3)
            foot = out * 0.05 - UP * 0.02
            for p, u, v in ((foot - side * 0.085, 0.1, 0.0), (foot + side * 0.085, 0.9, 0.0),
                            (foot + (UP * math.cos(lean) + out * math.sin(lean)) * length, 0.5, 0.99)):
                step.leaf.vert(p, UP * 0.75 + out * 0.4, tiles.uv(tiles.TILES["blades"][0], (strip + u) / 8.0, v), 0.9 * v, 0.3,
                               (1.0, 1.0, 1.0), 0.6 + 0.4 * v)
            step.leaf.idx += [i * 3, i * 3 + 1, i * 3 + 2]
        return step
    keep = 1 if detail == 0 else 4
    wide = 1.0 if detail == 0 else 2.6
    parts = 5 if detail == 0 else 3
    for i in range(620):
        r = abs(rng.gauss(0.0, 0.065))
        a = rng.uniform(0, math.tau)
        base = Vector((math.cos(a) * r, -0.015 + max(0.0, 0.05 - r * 0.3), math.sin(a) * r))
        azimuth = a + rng.uniform(-0.6, 0.6)
        lean = min(1.35, abs(rng.gauss(0.12 + r * 3.2, 0.24)))
        length = rng.uniform(0.2, 0.62) * (1.0 - min(0.4, r * 1.6))
        strip = rng.choice((0, 1, 2, 2, 3, 4, 5, 6, 6))
        droop = rng.uniform(0.05, 0.5) * (0.4 + lean)
        phase = rng.random()
        tint = tint_of(rng, 0.14, 0.04)
        width = rng.uniform(0.0042, 0.007)
        local = random.Random(seed * 7919 + i)
        if i % keep:
            continue
        blade(step.leaf, local, base, azimuth, lean, length, width * wide, strip, droop, parts, min(1.0, length * 1.7), phase,
              tint, (0.3, 1.0))
    # Last year's blades lie flat and grey around the foot.
    for i in range(150):
        a = rng.uniform(0, math.tau)
        r = rng.uniform(0.02, 0.14)
        base = Vector((math.cos(a) * r, rng.uniform(0.0, 0.035), math.sin(a) * r))
        lean = rng.uniform(1.42, 1.62)
        length = rng.uniform(0.14, 0.34)
        local = random.Random(seed * 104729 + i)
        heading = a + rng.uniform(-0.8, 0.8)
        if i % keep:
            continue
        blade(step.leaf, local, base, heading, lean, length, 0.006 * wide, 7 if i % 3 else 3, 0.08, 3, 0.05, rng.random(),
              (0.95, 0.93, 0.9), (0.5, 0.75))
    for i in range(22):
        a = rng.uniform(0, math.tau)
        base = Vector((math.cos(a) * 0.04, 0.02, math.sin(a) * 0.04))
        lean = rng.uniform(0.08, 0.6)
        length = rng.uniform(0.48, 0.74)
        phase = rng.random()
        local = random.Random(seed * 31 + i)
        tip, d = blade(step.leaf, local, base, a, lean, length, 0.0085 * wide, 6, 0.1, parts + 1, 0.85, phase, (1.05, 1.0, 0.92), (0.45, 1.0),
                       taper=0.45)
        size = rng.uniform(0.11, 0.16)
        face = jitter(rng, 1.0)
        card(step.leaf, tiles.TILES["seed_head"][0], tip - d * 0.012, d, face, (size, size), base, 1.0, phase, (1.0, 1.0, 1.0), 1.0,
             rows=2, curl=0.08, soft=0.3)
    return step


# --- reeds ----------------------------------------------------------------

def reeds(seed, detail):
    """A stand of rushes about 1.8 m tall for a water's edge: upright blades, last year's
    broken ones leaning through them, and a few brown cattail heads."""
    rng = random.Random(seed)
    step = Step()
    if detail == 2:
        for k in range(3):
            a = k * math.pi / 3
            face = Vector((math.cos(a), 0.0, math.sin(a)))
            card(step.leaf, tiles.TILES["clump"][0], Vector((0, -0.05, 0)), UP.copy(), face, (0.9, 1.6), Vector((0, -0.4, 0)), 0.6, 0.3,
                 (1.0, 1.0, 1.0), 0.95, rows=1, curl=0.0, soft=0.9)
        return step
    keep = 1 if detail == 0 else 3
    wide = 1.0 if detail == 0 else 1.5
    parts = 5 if detail == 0 else 3
    for i in range(260):
        r = abs(rng.gauss(0.0, 0.2))
        a = rng.uniform(0, math.tau)
        base = Vector((math.cos(a) * r, -0.06, math.sin(a) * r))
        broken = rng.random() < 0.12
        lean = rng.uniform(0.6, 1.2) if broken else min(0.55, abs(rng.gauss(0.04 + r * 0.45, 0.1)))
        length = rng.uniform(0.6, 1.3) if broken else rng.uniform(0.9, 1.95) * (1.0 - min(0.35, r * 0.6))
        strip = rng.choice((1, 4, 6)) if broken else rng.choice((0, 0, 2, 5, 5, 6))
        droop = rng.uniform(0.02, 0.2)
        phase = rng.random()
        tint = tint_of(rng, 0.14, 0.04)
        width = rng.uniform(0.012, 0.022)
        local = random.Random(seed * 7919 + i)
        if i % keep:
            continue
        blade(step.leaf, local, base, a + local.uniform(-0.5, 0.5), lean, length, width * wide, strip, droop, parts, min(1.0, length * 0.7),
              phase, tint, (0.35, 1.0), taper=0.85)
    for i in range(9):
        a = rng.uniform(0, math.tau)
        base = Vector((math.cos(a) * rng.uniform(0.02, 0.22), -0.05, math.sin(a) * rng.uniform(0.02, 0.22)))
        lean = rng.uniform(0.03, 0.2)
        length = rng.uniform(1.25, 1.85)
        phase = rng.random()
        local = random.Random(seed * 31 + i)
        tip, d = blade(step.leaf, local, base, a, lean, length, 0.011 * wide, 6, 0.02, parts, 0.8, phase, (1.0, 0.98, 0.9), (0.45, 1.0),
                       taper=0.3)
        head = [tip - d * 0.01, tip + d * 0.02, tip + d * 0.17, tip + d * 0.2]
        tube(step.bark, head, [0.006, 0.019, 0.018, 0.004], 6 if detail == 0 else 4, flute=0.0, bark_m=0.3, tint=(1.0, 0.72, 0.5), ao=(0.75, 0.9))
    return step


# --- cottonwood -----------------------------------------------------------

def cottonwood(seed, detail):
    """Two old trunks from one root, leaning apart, bare to 5 m, with an open crown about
    18 m across that still holds some of its yellow leaves."""
    rng = random.Random(seed)
    step = Step()
    near = detail == 0
    wood = []  # (points, thickness) that carry leaves
    for side, height, thick in ((1.0, 15.0, 0.6), (-1.0, 12.0, 0.46)):
        split = 5.4 if side > 0 else 5.0
        trunk = [Vector((side * 0.34, -0.7, 0.0))]
        for i in range(1, 10):
            y = split * i / 9
            trunk.append(Vector((side * (0.36 + 0.19 * y) + math.sin(y * 1.3 + side) * 0.14, y, math.cos(y * 0.9 + side) * 0.18 - 0.1)))
        tube(step.bark, trunk, [thick * (1.35, 1.12, 1.0, 0.95, 0.91, 0.87, 0.84, 0.81, 0.77, 0.68)[i] for i in range(10)],
             30 if near else 9, flute=0.11, lobes=7, twist=0.5, flare=0.55, bark_m=1.3, ao=(0.55, 0.9))
        top = trunk[-1] - Vector((0, 0.45, 0))
        rise_to = height - split
        leads = 4 if side > 0 else 3
        for k in range(leads):
            # Every trunk spreads away from the other.
            azimuth = (0.0 if side > 0 else math.pi) + (k - (leads - 1) / 2) * 1.35 + rng.uniform(-0.25, 0.25)
            rise = (1.9, 0.6, 1.0, 0.4)[k] + rng.uniform(-0.1, 0.1)
            d = Vector((math.cos(azimuth), rise, math.sin(azimuth)))
            length = rise_to * (1.05, 1.05, 1.05, 0.95)[k]
            pts = limb(rng, top, d, length, 9, 0.2, 0.05)
            girth = thick * (0.74, 0.5, 0.55, 0.44)[k]
            tube(step.bark, pts, [girth * (1.0 - 0.86 * i / 9) + 0.015 for i in range(10)], 16 if near else 6,
                 wind=(0.0, 0.14), phase=rng.random(), flute=0.1, lobes=5, twist=0.8, bark_m=1.0, ao=(0.75, 0.9))
            wood.append((pts, girth, 0.6))
            for b in range(7):
                t = 0.3 + 0.66 * b / 6 + rng.uniform(-0.04, 0.04)
                at, ahead = along(pts, t)
                a = azimuth + (1 if b % 2 else -1) * rng.uniform(0.8, 1.6)
                d2 = Vector((math.cos(a), rng.uniform(0.05, 0.8), math.sin(a))).normalized() * 0.85 + ahead * 0.35
                branch = limb(rng, at, d2, rng.uniform(1.7, 3.1) * (1.0 - 0.3 * t), 6, 0.26, 0.04)
                thin = girth * (1.0 - 0.86 * t) * 0.6 + 0.012
                tube(step.bark, branch, [thin * (1.0 - 0.75 * i / 6) + 0.01 for i in range(7)], 8 if near else 4,
                     wind=(0.05, 0.4), phase=rng.random(), bark_m=0.7, ao=(0.75, 0.9))
                wood.append((branch, thin, 0.35))
    # The low limb the camp ties its lights to: nearly level, out toward -z.
    low = [Vector((1.1, 4.7, -0.3))]
    for i, (dx, y, dz) in enumerate(((0.25, 5.15, -1.1), (0.45, 5.35, -2.2), (0.55, 5.42, -3.3), (0.75, 5.5, -4.4),
                                     (1.0, 5.72, -5.4), (1.2, 6.05, -6.3))):
        low.append(Vector((low[0].x + dx, y, low[0].z + dz)))
    tube(step.bark, low, [0.24, 0.2, 0.17, 0.14, 0.11, 0.075, 0.03], 16 if near else 6, wind=(0.0, 0.1), flute=0.1, lobes=5,
         twist=0.8, bark_m=0.8, ao=(0.7, 0.85))
    wood.append((low, 0.12, 0.72))

    crown = Vector((0.0, 8.6, 0.0))
    for index, (pts, thick, start) in enumerate(wood):
        ends = [(pts[-1], (pts[-1] - pts[-2]).normalized())]
        for b in range(4):
            t = start + (1.0 - start) * (b + 0.5) / 4 + rng.uniform(-0.05, 0.05)
            at, ahead = along(pts, t)
            d = ahead * 0.5 + jitter(rng, 1.0) + Vector((0, 0.15, 0))
            twig = limb(rng, at, d, rng.uniform(0.6, 1.3), 3, 0.35, 0.0)
            phase = rng.random()
            if near:
                tube(step.bark, twig, [0.03, 0.022, 0.015, 0.008], 5, wind=(0.15, 0.6), phase=phase, bark_m=0.3, ao=(0.8, 0.9))
            ends.append((twig[-1], (twig[-1] - twig[-2]).normalized()))
        for end, ahead in ends:
            bare = rng.random() < 0.3  # a twig the wind has stripped
            tint = tint_of(rng, 0.13, 0.06)
            phase = rng.random()
            for n in range(6):
                at = end + jitter(rng, 0.42) - ahead * rng.uniform(0.0, 0.3)
                up = ahead * 0.35 + jitter(rng, 0.8) - UP * rng.uniform(0.2, 0.9)  # the sprays hang
                face = jitter(rng, 1.0)
                size = rng.uniform(0.6, 0.95)
                slot = rng.randrange(tiles.RABBIT)
                out = min(1.0, math.hypot(at.x, at.z) / 8.0)
                ao = min(1.0, 0.42 + 0.45 * out + 0.3 * max(0.0, min(1.0, (at.y - 5.0) / 8.0)))
                if (bare and n > 1) or (not near and n % 3):
                    continue
                grow = 1.0 if near else 1.65
                card(step.leaf, slot, at, up, face, (size * grow, size * grow), crown, 0.8, phase, tint, ao,
                     rows=2 if near else 1, curl=0.12, soft=0.55, sheet=tiles.broad_uv)
    return step


# --- rabbitbrush ----------------------------------------------------------

def rabbitbrush(seed, detail):
    """A round dome of thin grey-green stems with pale fluff at every tip."""
    rng = random.Random(seed)
    step = Step()
    if detail == 2:
        for k in range(3):
            a = k * math.pi / 3
            card(step.leaf, tiles.RABBIT, Vector((0, -0.02, 0)), UP, Vector((math.cos(a), 0.0, math.sin(a))), (1.35, 1.05),
                 Vector((0, -0.4, 0)), 0.6, 0.3, (1.0, 1.0, 1.0), 0.95, rows=1, curl=0.0, soft=0.9, sheet=tiles.broad_uv)
        return step
    count = 150
    keep = 1 if detail == 0 else 3
    for i in range(count):
        # Evenly over the upper half of a ball, so the dome has no bald side.
        rise = 1.0 - 0.86 * (i + 0.5) / count
        a = i * 2.39996 + rng.uniform(-0.25, 0.25)
        flat = math.sqrt(1.0 - rise * rise)
        d = Vector((math.cos(a) * flat, rise + 0.12, math.sin(a) * flat)).normalized()
        base = Vector((math.cos(a) * 0.07, rng.uniform(-0.03, 0.12), math.sin(a) * 0.07))
        long = rng.uniform(0.5, 0.74) * (0.86 + 0.14 * rise)
        face = d.cross(jitter(rng, 1.0))
        tint = tint_of(rng, 0.1, 0.05)
        phase = rng.random()
        if i % keep:
            continue
        grow = 1.0 if detail == 0 else 1.55
        card(step.leaf, tiles.RABBIT, base, d, face if face.length > 0.1 else UP, (long * 0.6 * grow, long),
             Vector((0, -0.1, 0)), 0.9, phase, tint, 0.5 + 0.5 * rise, rows=2 if detail == 0 else 1, curl=0.1, soft=0.8,
             sheet=tiles.broad_uv)
    return step


# --- the Sinkhole -----------------------------------------------------------

def frond(surface, rng, base, azimuth, lean, length, slot, parts, phase, tint, ao):
    """A frond arching out from the crown: a strip along a drooping path."""
    out = Vector((math.cos(azimuth), 0.0, math.sin(azimuth)))
    d = (UP * math.cos(lean) + out * math.sin(lean)).normalized()
    side = out.cross(UP).normalized()
    roll = rng.uniform(-0.5, 0.5)
    p = base.copy()
    rows = []
    for i in range(parts + 1):
        t = i / parts
        flat = Matrix.Rotation(roll, 3, d) @ (side - d * side.dot(d)).normalized()
        face = flat.cross(d).normalized()
        if face.y < 0:
            face = -face
        n = face * 0.4 + UP * 0.6 + out * 0.3
        w = length * 0.62
        rows.append([surface.vert(p + flat * w * (u - 0.5) - face * abs(u - 0.5) * w * 0.16, n, tiles.broad_uv(slot, u, t * 0.995 + 0.002),
                                  t * 0.8, phase, tint, ao[0] + (ao[1] - ao[0]) * min(1.0, t * 1.5)) for u in (0.0, 0.5, 1.0)])
        p = p + d * (length / parts)
        d = (d - UP * (0.35 + 1.3 * t) / parts + jitter(rng, 0.04)).normalized()
    for a, b in zip(rows, rows[1:]):
        for c in (0, 1):
            surface.quad(a[c], a[c + 1], b[c + 1], b[c])


def fern(seed, detail):
    """A maidenhair rosette, a few of its fronds gone dry."""
    rng = random.Random(seed)
    step = Step()
    keep = 1 if detail == 0 else 3
    for i in range(34):
        a = i * 2.39996 + rng.uniform(-0.3, 0.3)
        inner = i / 34
        base = Vector((math.cos(a) * 0.05 * (1.0 - inner), 0.01 + inner * 0.03, math.sin(a) * 0.05 * (1.0 - inner)))
        lean = 1.15 - 0.9 * inner + rng.uniform(-0.18, 0.18)
        length = rng.uniform(0.36, 0.6) * (1.0 - 0.25 * inner)
        slot = tiles.FRONDS[1 if i % 5 == 1 else 0]
        tint = tint_of(rng, 0.14, 0.05)
        local = random.Random(seed * 613 + i)
        phase = rng.random()
        if i % keep:
            continue
        frond(step.leaf, local, base, a, lean, length * (1.0 if detail == 0 else 1.25), slot, 5 if detail == 0 else 2, phase, tint,
              (0.35, 1.0))
    return step


def cushion(surface, rng, at, radius, height, around, rings):
    """A low dome of moss, its picture laid on from above."""
    spot = (0.5 + rng.uniform(-0.18, 0.18), 0.5 + rng.uniform(-0.18, 0.18))
    wobble = rng.uniform(0, math.tau)
    tint = tint_of(rng, 0.16, 0.06)
    loops = []
    for k in range(rings + 1):
        t = k / rings
        ring = []
        for j in range(around):
            a = math.tau * j / around
            reach = radius * t * (1.0 + 0.24 * math.sin(3 * a + wobble) * t)
            p = at + Vector((math.cos(a) * reach, height * (1.0 - t * t) - 0.015 * t, math.sin(a) * reach))
            n = Vector((math.cos(a) * t * 1.2, 1.0, math.sin(a) * t * 1.2))
            uv = tiles.broad_uv(tiles.MOSS, spot[0] + math.cos(a) * t * 0.22, spot[1] + math.sin(a) * t * 0.22)
            ring.append(surface.vert(p, n, uv, 0.0, 0.0, tint, 0.95 - 0.4 * t))
        loops.append(ring)
    for a, b in zip(loops, loops[1:]):
        for j in range(around):
            surface.quad(a[j], a[(j + 1) % around], b[(j + 1) % around], b[j])


def carpet(surface, rng, at, size, lift, turn):
    """A ragged sheet of moss lying on the rock."""
    cells = 3
    tint = tint_of(rng, 0.14, 0.05)
    ids = []
    for j in range(cells + 1):
        for i in range(cells + 1):
            u, v = i / cells, j / cells
            off = Matrix.Rotation(turn, 3, UP) @ Vector(((u - 0.5) * size, 0.0, (v - 0.5) * size))
            high = lift * math.sin(math.pi * u) * math.sin(math.pi * v) + rng.uniform(0.0, 0.008)
            ids.append(surface.vert(at + off + UP * (0.012 + high), UP, tiles.broad_uv(tiles.MOSS, u, v), 0.0, 0.0, tint, 0.8))
    for j in range(cells):
        for i in range(cells):
            a = j * (cells + 1) + i
            surface.quad(ids[a], ids[a + cells + 1], ids[a + cells + 2], ids[a + 1])


def mossbed(seed, detail):
    rng = random.Random(seed)
    step = Step()
    carpet(step.leaf, rng, Vector((0, 0, 0)), 1.9, 0.03, rng.uniform(0, math.tau))
    for i in range(4):
        a, r = rng.uniform(0, math.tau), rng.uniform(0.45, 1.0)
        carpet(step.leaf, rng, Vector((math.cos(a) * r, 0.004 * (i + 1), math.sin(a) * r)), rng.uniform(0.6, 1.1), 0.02,
               rng.uniform(0, math.tau))
    for i in range(11):
        a, r = rng.uniform(0, math.tau), abs(rng.gauss(0.0, 0.42))
        radius = rng.uniform(0.09, 0.28)
        local = random.Random(seed * 271 + i)
        if detail and i % 3:
            continue
        cushion(step.leaf, local, Vector((math.cos(a) * r, 0.0, math.sin(a) * r)), radius, radius * rng.uniform(0.3, 0.55),
                10 if detail == 0 else 6, 3 if detail == 0 else 2)
    return step


def roots(seed, detail):
    """Pale roots let down from a crack in the roof; the foot of the model is its top."""
    rng = random.Random(seed)
    step = Step()
    # Warm, against the blue of the cave's own light: the roof's stone has its lamps
    # baked in and these do not.
    pale = (1.25, 0.84, 0.62)
    hair = (0.85, 0.8, 0.72)
    for i in range(7):
        a = i * 2.39996 + rng.uniform(-0.4, 0.4)
        start = Vector((math.cos(a) * rng.uniform(0.1, 0.9), rng.uniform(0.2, 0.9), math.sin(a) * rng.uniform(0.1, 0.9)))
        long = rng.uniform(7.0, 17.0) if i else 21.0
        thick = 0.2 if i == 0 else rng.uniform(0.07, 0.14)
        parts = 14 if detail == 0 else 7
        phase = rng.random()
        local = random.Random(seed * 97 + i)
        pts = limb(local, start, Vector((math.cos(a) * 0.14, -1.0, math.sin(a) * 0.14)), long, 14, 0.13, -0.22)
        pts = pts[::14 // parts] if parts < 14 else pts
        radii = [thick * (1.0 - 0.85 * k / (len(pts) - 1)) for k in range(len(pts))]
        tube(step.bark, pts, radii, 5 if detail == 0 else 3, wind=(0.05, 0.6), phase=phase, tint=pale, ao=(1.0, 1.0))
        for k in range(5):
            t = local.uniform(0.15, 0.95)
            at, ahead = along(pts, t)
            face = jitter(local, 1.0)
            size = local.uniform(0.9, 2.2)
            if detail and k % 3:
                continue
            card(step.leaf, tiles.HAIR, at + Vector((0.0, -size, 0.0)), UP, Vector((face.x, 0.0, face.z)) + Vector((0.01, 0, 0)),
                 (size * 0.45, size), at, 0.6 * t + 0.2, phase, hair, 0.9, rows=2, curl=0.04, soft=0.3, sheet=tiles.broad_uv)
    return step


# --- writing ---------------------------------------------------------------

# --- wind-bent pine and cushion plants (the high ledges) --------------------

# A trunk as (x, y, z) points, then its limbs: (how far up the trunk, azimuth, rise,
# length). The wind comes from -x, so nearly everything grows toward +x.
FLAG = {"trunk": [(0.0, -0.3, 0.0), (0.05, 0.55, 0.02), (0.22, 1.35, 0.08), (0.62, 2.1, 0.02), (1.2, 2.7, -0.08),
                  (1.75, 3.35, -0.02), (2.0, 4.15, 0.1), (2.3, 4.85, 0.04)],
        "thick": 0.27,
        "limbs": [(0.36, 0.35, 0.02, 2.3), (0.48, -0.7, -0.04, 2.0), (0.6, 0.9, 0.06, 1.8), (0.7, -0.1, 0.1, 2.5),
                  (0.8, 2.8, 0.12, 0.9), (0.86, -1.1, 0.14, 1.4), (0.92, 0.45, 0.2, 1.8), (1.0, -0.15, 0.42, 1.1)]}
CROUCH = {"trunk": [(0.0, -0.25, 0.0), (0.1, 0.3, 0.0), (0.42, 0.6, 0.06), (0.9, 0.82, 0.02), (1.35, 1.15, -0.08),
                    (1.55, 1.65, -0.04)],
          "thick": 0.17,
          "limbs": [(0.35, 0.8, 0.05, 1.3), (0.5, -0.6, 0.08, 1.4), (0.68, 2.6, 0.2, 0.7), (0.8, 0.2, 0.1, 1.5),
                    (1.0, -0.3, 0.5, 0.8)]}


def pine(seed, detail, form=FLAG):
    """A small pine that one wind has shaped: flat shelves of needles with sky between."""
    rng = random.Random(seed)
    step = Step()
    trunk = [Vector(p) for p in form["trunk"]]
    n = len(trunk) - 1
    radii = [form["thick"] * (1.0 - 0.8 * i / n) for i in range(n + 1)]
    tube(step.bark, trunk, radii, (18, 7, 5)[detail], flute=0.16, lobes=5, twist=2.2, flare=0.6,
         tint=(1.24, 1.18, 1.1), ao=(0.75, 1.0))
    pads = []  # (centre, reach, phase)
    for t, azimuth, rise, length in form["limbs"]:
        root, _ = along(trunk, t)
        thick = max(0.035, form["thick"] * (1.0 - 0.8 * t) * 0.7)
        d = Vector((math.cos(azimuth), rise, math.sin(azimuth)))
        pts = limb(rng, root, d, length, 6, 0.3, 0.02)
        phase = rng.random()
        tube(step.bark, pts, [thick * (1.0 - 0.8 * i / 6) + 0.006 for i in range(7)], (9, 5, 3)[detail],
             wind=(0.0, 0.16), phase=phase, flute=0.12, lobes=3, twist=4.0, tint=(1.2, 1.14, 1.06), ao=(0.85, 0.95))
        pads.append((pts[-1], min(0.78, 0.28 + 0.2 * length), phase))
        for k, u in enumerate((0.42, 0.68, 0.86)):
            at, ahead = along(pts, u + rng.uniform(-0.05, 0.05))
            a = azimuth + (1 if k % 2 else -1) * rng.uniform(0.7, 1.4)
            d2 = Vector((math.cos(a), rng.uniform(0.0, 0.35), math.sin(a)))
            sub = limb(rng, at, d2, length * rng.uniform(0.18, 0.34), 4, 0.35, 0.05)
            sub_phase = rng.random()
            if detail < 2:
                tube(step.bark, sub, [thick * 0.35 * (1.0 - 0.7 * i / 4) + 0.005 for i in range(5)], (5, 3)[detail],
                     wind=(0.08, 0.4), phase=sub_phase, ao=(0.65, 0.75))
            pads.append((sub[-1], min(0.55, 0.2 + 0.13 * length), sub_phase))
    # Dead wood on the weather side.
    grey = (1.24, 1.22, 1.18)
    for t, a, rise, length in ((0.3, 3.3, 0.15, 0.7), (0.55, 3.7, 0.3, 0.55), (0.78, 2.5, 0.05, 0.45)):
        root, _ = along(trunk, t)
        pts = limb(rng, root, Vector((math.cos(a), rise, math.sin(a))), length * form["thick"] / 0.27, 5, 0.55, 0.08)
        if detail < 2:
            tube(step.bark, pts, [0.035 * (1.0 - 0.9 * i / 5) + 0.003 for i in range(6)], (6, 3)[detail],
                 tint=grey, wind=(0.0, 0.08))
    top = max(c.y for c, _, _ in pads)
    for index, (centre, radius, phase) in enumerate(pads):
        tint = tint_of(rng, 0.12, 0.05)
        tint = (tint[0] * 1.04, tint[1], tint[2] * 0.9)
        if rng.random() < 0.06:
            tint = (1.3, 1.06, 0.66)  # a tuft gone brown
        count = int(24 + 48 * radius)
        for k in range(count):
            out = jitter(rng, 1.0)
            while out.length_squared > 1.0:
                out = jitter(rng, 1.0)
            at = centre + Vector((out.x * radius, out.y * radius * 0.26 + 0.05, out.z * radius))
            flat = Vector((out.x, 0.0, out.z))
            up = (flat.normalized() if flat.length > 0.05 else Vector((1.0, 0.0, 0.0))) + UP * 0.35 + jitter(rng, 0.4) + Vector((0.25, 0, 0))
            face = (UP + jitter(rng, 0.55)) if k % 4 else (jitter(rng, 1.0) + UP * 0.15)
            size = rng.uniform(0.24, 0.36)
            slot = tiles.TILES["needles"][(index + k) % 4]
            ao = max(0.3, min(1.0, 0.62 + 0.55 * out.y + 0.22 * centre.y / max(top, 0.1) + 0.15 * flat.length))
            wind = 0.35 + 0.45 * min(1.0, (at - Vector((0.0, 1.0, 0.0))).length / 3.0)
            # Draw every number first, so every step of detail shows the same tree.
            keep, grow = ((1, 1.0), (3, 1.6), (9, 2.6))[detail]
            if k % keep:
                continue
            card(step.leaf, slot, at - up.normalized() * size * grow * 0.45, up, face, (size * grow, size * grow),
                 centre - Vector((0.0, radius, 0.0)), wind, phase, tint, ao, rows=1 if detail else 2, curl=0.12, soft=0.65)
    return step


def cushionplant(seed, detail):
    """A low, ragged mat of tiny grey-green leaves, dark between its sprigs, part of it dead."""
    rng = random.Random(seed)
    step = Step()
    domes = [(Vector((0.0, 0.0, 0.0)), 0.34), (Vector((0.36, -0.02, 0.14)), 0.23), (Vector((-0.2, -0.03, 0.31)), 0.19)]
    for d, (centre, radius) in enumerate(domes):
        count = int(230 * radius * radius / 0.1156)
        dead_side = rng.uniform(0.0, math.tau)
        for k in range(count):
            y = (k + 0.5) / count
            a = k * 2.39996 + rng.uniform(-0.2, 0.2)
            flat = math.sqrt(1.0 - y * y)
            out = Vector((math.cos(a) * flat, y * 0.52, math.sin(a) * flat))
            at = centre + out * radius * rng.uniform(0.66, 1.14)
            # Most sprigs lie along the mat; one in five stands out of it.
            up = out.cross(jitter(rng, 1.0)).normalized() + out * (1.6 if k % 5 == 0 else 0.3)
            face = out + jitter(rng, 0.7)
            size = rng.uniform(0.09, 0.15) * (0.75 + radius)
            dead = math.cos(a - dead_side) > 0.82 and y < 0.7
            slot = tiles.TILES["dead"][k % 2] if dead else tiles.TILES["sage"][k % 4]
            tint = tint_of(rng, 0.1, 0.05)
            tint = (1.05, 1.0, 0.92) if dead else (tint[0] * 1.02, tint[1], tint[2] * 0.82)
            ao = min(1.0, 0.18 + 0.7 * y + rng.uniform(0.0, 0.3))
            if detail and k % 4:
                continue
            grow = 1.0 if detail == 0 else 2.0
            card(step.leaf, slot, at - up.normalized() * size * grow * 0.5, up, face, (size * grow, size * grow),
                 centre - Vector((0.0, 0.1, 0.0)), 0.12, d * 0.3, tint, ao, rows=1, curl=0.1, soft=0.55)
    # Bare twigs from the dead years stick out round the rim.
    for k in range(11):
        a = k * 2.39996 + 0.4
        at = Vector((math.cos(a) * rng.uniform(0.14, 0.34), 0.02, math.sin(a) * rng.uniform(0.14, 0.34)))
        up = Vector((math.cos(a), rng.uniform(0.2, 0.9), math.sin(a)))
        size = rng.uniform(0.16, 0.28)
        card(step.leaf, tiles.TILES["dead"][k % 2], at, up, jitter(rng, 1.0) + UP, (size, size), Vector((0.0, -0.1, 0.0)),
             0.15, rng.random(), (1.1, 1.06, 1.0), 0.75, rows=1, curl=0.08, soft=0.4)
    return step


# --- saguaro ----------------------------------------------------------------

def rib_profile(f, fork):
    """How far out the skin stands between one furrow (f 0) and the next (f 1). A rib
    that forks has two crests with a shallow dip between them."""
    one = 1.0 - abs(2.0 * f - 1.0) ** 1.6
    if fork <= 0.0:
        return one
    keys = (0.0, 1.0, 0.45, 1.0, 0.0)
    i = min(3, int(f * 4.0))
    two = keys[i] + (keys[i + 1] - keys[i]) * (f * 4.0 - i)
    return one + (two - one) * fork


def frames(pts):
    """A side and an other direction square to the path at every point, not twisting."""
    out, side = [], None
    for i in range(len(pts)):
        ahead = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        if side is None:
            side = ahead.cross(Vector((0.0, 0.0, 1.0)) if abs(ahead.z) < 0.9 else Vector((1.0, 0.0, 0.0))).normalized()
        else:
            side = (side - ahead * side.dot(ahead)).normalized()
        out.append((ahead, side, ahead.cross(side).normalized()))
    return out


def ribbed(surface, pts, radii, ribs, cols, depth, u0, tint, ao=(0.85, 1.0), forks=(), fork_at=0.0, first=None, last=None, warp=0.0):
    """A fluted column. Each rib takes half the skin sheet from u0 across and repeats it
    up its length. first and last shift the end rings along the path by angle, for a
    ragged edge. warp knots the column, and slides the sheet so its ribs do not match."""
    base = frames(pts)
    rings = []
    run = 0.0
    for i, p in enumerate(pts):
        if i:
            run += (p - pts[i - 1]).length
        ahead, side, other = base[i]
        t = i / (len(pts) - 1)
        ring = []
        for k in range(ribs):
            fork = min(1.0, max(0.0, (run - fork_at) / 0.8)) if k in forks else 0.0
            column = []
            for c in range(cols + 1):
                f = c / cols
                a = math.tau * (k + f) / ribs
                out = side * math.cos(a) + other * math.sin(a)
                tangent = other * math.cos(a) - side * math.sin(a)
                stand = rib_profile(f, fork)
                slope = (rib_profile(min(1.0, f + 0.06), fork) - rib_profile(max(0.0, f - 0.06), fork)) / 0.12
                shift = 0.0
                if i == 0 and first:
                    shift = first(a % math.tau)
                elif i == len(pts) - 1 and last:
                    shift = last(a % math.tau)
                knot = warp * math.sin(k * 2.4 + c * 1.9 + i * 2.2) * math.sin(k * 1.3 + run * 9.0) if 0 < c < cols else 0.0
                r = radii[i] * (1.0 - depth * (1.0 - stand) + knot)
                shade = ao[0] + (ao[1] - ao[0]) * t
                column.append(surface.vert(p + ahead * shift + out * r, out - tangent * (slope * depth * ribs / math.tau),
                                           (u0 + f * 0.5, (run + shift) / 0.55 + (k * 0.37 if warp else 0.0)), 0.0, 0.0, tint,
                                           shade * (1.0 - depth * 2.2 * (1.0 - stand))))
            ring.append(column)
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for low, high in zip(a, b):
            for c in range(cols):
                surface.quad(low[c], low[c + 1], high[c + 1], high[c])


def spines(step, rng, pts, radii, ribs, depth, spacing, forks=(), fork_at=0.0, lo=-9.0, bare=-9.0):
    """A small fan of pale spines at every cushion along every crest. Each card stands
    edge on to the skin, so they show at the silhouette and against the light. Below `bare` they are left
    out without moving any other."""
    base = frames(pts)
    runs = [0.0]
    for a, b in zip(pts, pts[1:]):
        runs.append(runs[-1] + (b - a).length)
    for k in range(ribs):
        for f in (0.5,) if k not in forks else (0.25, 0.75):
            d = rng.uniform(0.0, spacing)
            i = 0
            while d < runs[-1]:
                while i < len(runs) - 2 and runs[i + 1] < d:
                    i += 1
                g = (d - runs[i]) / max(1e-6, runs[i + 1] - runs[i])
                at = pts[i].lerp(pts[i + 1], g)
                ahead, side, other = base[i]
                a = math.tau * (k + (f if d > fork_at or f == 0.5 else 0.5)) / ribs
                out = side * math.cos(a) + other * math.sin(a)
                r = (radii[i] + (radii[i + 1] - radii[i]) * g) * (1.0 - depth * (1.0 - rib_profile(f, 1.0 if k in forks else 0.0)))
                if at.y > lo:
                    pale = rng.uniform(0.75, 0.95)
                    hang = rng.uniform(0.05, 0.45)
                    d += spacing * rng.uniform(0.85, 1.15)
                    if at.y <= bare:
                        continue
                    card(step.leaf, tiles.TILES["clump"][0], at + out * (r - 0.006), out - UP * hang,
                         other * math.cos(a) - side * math.sin(a), (0.065, 0.042), at, 0.0, 0.0,
                         (pale * 0.86, pale, pale * 1.25), 0.8, rows=1, curl=0.0, soft=1.0)
                else:
                    d += spacing * rng.uniform(0.85, 1.15)


def hole(surface, at, out, r):
    """A woodpecker's hole: a lip of corky scar round a dark mouth."""
    side = UP.cross(out).normalized()
    up = out.cross(side).normalized()
    rings = []
    for wide, proud, tint, ao in ((1.3, 0.001, (0.8, 0.8, 0.62), 0.9), (1.0, 0.014, (0.7, 0.64, 0.5), 0.85),
                                  (0.82, 0.006, (0.12, 0.1, 0.08), 0.35), (0.02, -0.004, (0.05, 0.04, 0.04), 0.2)):
        ring = []
        for j in range(9):
            a = math.tau * j / 8
            worn = 1.0 + 0.22 * math.sin(j % 8 * 2.3 + at.y * 7.0)
            off = side * (math.cos(a) * r * wide * worn) + up * (math.sin(a) * r * wide * worn * 1.45)
            ring.append(surface.vert(at + off + out * proud, out + off.normalized() * 0.5 * (1.0 if wide > 1.1 else -1.0),
                                     (0.55 + 0.4 * j / 8, wide * 0.2), 0.0, 0.0, tint, ao))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for j in range(8):
            surface.quad(a[j], a[j + 1], b[j + 1], b[j])


def saguaro(seed, detail, which="a", limb_only=False):
    """Arizona's tall cactus: a fluted green column on a woody grey foot, with arms
    that leave it at different heights and turn up. One arm is a model of its own, so a
    ball can knock it off; limb_only builds that one."""
    rng = random.Random(seed)
    step = Step()
    form = saguaro_form.FORMS[which]
    young = which == "young"
    near, far = detail == 0, detail == 2
    spacing = (0.24, 0.6, 1.4)[detail]
    cols = 4 if near else 2
    depth = 0.17 if not far else 0.2
    ribs = 5 if far else (15 if young else 19)
    forks = () if far else ((3, 11) if young else (2, 9, 14))
    fork_at = form["top"] * 0.4
    green = (0.72, 0.96, 1.3)		# the grey-green of a live one, against a warm sun
    wood = (1.04, 1.02, 0.98)

    pts, radii = saguaro_form.trunk(form, spacing, bottom=-0.3 if young else -1.0)
    foot = 0.35 if young else 1.15
    skin_to = form.get("skin_to", 99.0)
    ragged = [rng.uniform(-1.0, 1.0) for _ in range(9)]

    def torn(amount):
        def at(a):
            x = a / math.tau * 9
            i = int(x) % 9
            return amount * (ragged[i] + (ragged[(i + 1) % 9] - ragged[i]) * (x - int(x)))
        return at

    loose = ("dead", 0) if "dead" in form else (("arms", 0) if form["arms"] else None)
    if not limb_only:
        lower = [(p, r) for p, r in zip(pts, radii) if p.y < foot]
        upper = [(p, r) for p, r in zip(pts, radii) if foot <= p.y <= skin_to]
        seam = (lower[-1][0].lerp(upper[0][0], 0.5), (lower[-1][1] + upper[0][1]) * 0.5)
        lower = lower + [seam]
        upper = [seam] + upper
        if skin_to > 90.0:
            saguaro_form.domed(*(pair := ([p for p, _r in upper], [r for _p, r in upper])))
        else:
            pair = ([p for p, _r in upper], [r for _p, r in upper])
        flare = [1.035 + 0.3 * max(0.0, 1.0 - max(0.0, p.y) / 0.45) ** 2 for p, _r in lower]
        ribbed(step.bark, [p for p, _r in lower], [r * k for (_p, r), k in zip(lower, flare)], ribs, cols, depth * 0.55, 0.5, wood,
               (0.55, 0.9), last=lambda a, edge=torn(0.48): edge(a) + 0.09, warp=0.0 if far else 0.09)
        ribbed(step.bark, pair[0], pair[1], ribs, cols, depth, 0.0, green, forks=forks, fork_at=fork_at, first=torn(0.48),
               last=torn(0.5) if skin_to < 90.0 else None)
        if near:
            spines(step, rng, pair[0], pair[1], ribs, depth, 0.1, forks, fork_at, foot + 0.2, form.get("bare", -9.0))

        if skin_to < 90.0:
            # The wooden ribs left standing where the flesh has rotted away, round a dark heart.
            core = [saguaro_form.axis(form, skin_to + y) for y in (-0.6, -0.15, 0.2)]
            ribbed(step.bark, core, [form["girth"] * k for k in (0.6, 0.55, 0.1)], 1, 8, 0.0, 0.5, (0.32, 0.27, 0.22), (0.4, 0.4))
            rods = 5 if far else 11
            for k in range(rods):
                a = math.tau * k / rods + rng.uniform(-0.15, 0.15)
                out = Vector((math.cos(a), 0.0, math.sin(a)))
                high = form["top"] if k == 2 else rng.uniform(skin_to + 1.0, form["top"] - 0.15)
                splay = rng.uniform(-0.06, 0.2)
                path = []
                count = 3 if far else 7
                for i in range(count + 1):
                    t = i / count
                    y = skin_to - 0.7 + (high - skin_to + 0.7) * t
                    path.append(saguaro_form.axis(form, y) + out * (form["girth"] * (0.72 + splay * t * t) + rng.uniform(-0.012, 0.012)))
                thick = rng.uniform(0.045, 0.07)
                pale = rng.uniform(1.2, 1.55)
                ribbed(step.bark, path, [thick * (1.0 - 0.6 * (i / count) ** 2) for i in range(count + 1)], 1, 4 if far else 6,
                       0.0, 0.5, (pale * 1.02, pale, pale * 0.94), (0.6, 1.0), warp=0.12)

    arm_ribs = 4 if far else (13 if near else 11)
    for n, spec in enumerate(form["arms"]):
        if (loose == ("arms", n)) != limb_only:
            continue
        a_pts, a_rad = saguaro_form.domed(*saguaro_form.arm(form, spec, spacing * 0.85))
        a_forks = () if far else (4,)
        ribbed(step.bark, a_pts, a_rad, arm_ribs, cols, depth * 0.95, 0.0, green, (0.7, 1.0), a_forks, 1.6)
        if near:
            spines(step, rng, a_pts, a_rad, arm_ribs, depth * 0.95, 0.1, a_forks, 1.6)
    for n, spec in enumerate(form.get("dead", [])):
        if (loose == ("dead", n)) != limb_only:
            continue
        d_pts, d_rad = saguaro_form.domed(*saguaro_form.dead_arm(form, spec, spacing * 0.85))
        ribbed(step.bark, d_pts, d_rad, arm_ribs if not far else 5, 2, 0.3, 0.5, (0.68, 0.58, 0.48), (0.6, 0.85))

    if near and not young and not limb_only:
        for k in range(4 if "skin_to" in form else 2):
            y = rng.uniform(3.2, min(skin_to - 0.7, form["top"] - 1.6))
            rib = rng.randrange(ribs)
            i = min(range(len(pts)), key=lambda n: abs(pts[n].y - y))
            ahead, side, other = frames(pts)[i]
            a = math.tau * (rib + 0.5) / ribs
            out = side * math.cos(a) + other * math.sin(a)
            hole(step.bark, pts[i] + out * (radii[i] * 0.985), out, rng.uniform(0.055, 0.075))
    return step


def write_glb(path, steps):
    """A minimal glTF 2.0: the same numbers always give the same bytes."""
    blob = bytearray()
    views, accessors, meshes, nodes = [], [], [], []

    def add(data, component, kind, count, target, extra=None):
        while len(blob) % 4:
            blob.append(0)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(data), "target": target})
        blob.extend(data)
        acc = {"bufferView": len(views) - 1, "componentType": component, "count": count, "type": kind}
        acc.update(extra or {})
        accessors.append(acc)
        return len(accessors) - 1

    def floats(rows, kind, bounds=False):
        flat = [c for row in rows for c in row]
        extra = None
        if bounds:
            extra = {"min": [min(r[i] for r in rows) for i in range(3)], "max": [max(r[i] for r in rows) for i in range(3)]}
        return add(struct.pack("<%df" % len(flat), *flat), 5126, kind, len(rows), 34962, extra)

    for name, step in steps:
        primitives = []
        for material, s in enumerate((step.bark, step.leaf)):
            if not s.idx:
                continue
            pos = [tuple(struct.unpack("<f", struct.pack("<f", c))[0] for c in p) for p in s.pos]
            attributes = {
                "POSITION": floats(pos, "VEC3", True),
                "NORMAL": floats(s.nor, "VEC3"),
                "TEXCOORD_0": floats(s.uv, "VEC2"),
                "TEXCOORD_1": floats(s.uv2, "VEC2"),
                "COLOR_0": add(bytes(c for row in s.col for c in row), 5121, "VEC4", len(s.col), 34962, {"normalized": True}),
            }
            indices = add(struct.pack("<%dI" % len(s.idx), *s.idx), 5125, "SCALAR", len(s.idx), 34963)
            primitives.append({"attributes": attributes, "indices": indices, "material": material})
        meshes.append({"name": name, "primitives": primitives})
        nodes.append({"name": name, "mesh": len(meshes) - 1})
    while len(blob) % 4:
        blob.append(0)
    doc = {"asset": {"version": "2.0", "generator": "scrapkeep plants"}, "scene": 0, "scenes": [{"nodes": list(range(len(nodes)))}],
           "nodes": nodes, "meshes": meshes, "materials": [{"name": "bark"}, {"name": "leaf"}], "accessors": accessors,
           "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    total = 12 + 8 + len(text) + 8 + len(blob)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total) + struct.pack("<II", len(text), 0x4E4F534A) + text
                + struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))


PLANTS = {
    "w1_juniper_a": (juniper, 11, 2),
    "w1_juniper_b": (functools.partial(juniper, form=LEANING), 31, 2),
    "w1_juniper_c": (functools.partial(juniper, form=BROKEN), 47, 2),
    "w1_sagebrush_a": (sagebrush, 23, 2),
    "w1_bunchgrass_a": (bunchgrass, 37, 3),
    "w1_cottonwood_a": (cottonwood, 53, 2),
    "w1_rabbitbrush_a": (rabbitbrush, 61, 3),
    "w2_deadbrush_a": (functools.partial(sagebrush, alive=False), 67, 2),
    "w2_fern_a": (fern, 71, 2),
    "w2_fern_b": (fern, 83, 2),
    "w2_moss_a": (mossbed, 89, 2),
    "w2_roots_a": (roots, 101, 2),
    "w3_pine_a": (pine, 103, 3),
    "w3_pine_b": (functools.partial(pine, form=CROUCH), 107, 3),
    "w3_cushion_a": (cushionplant, 109, 2),
    "w1_reeds_a": (reeds, 113, 3),
    "w1_saguaro_a": (saguaro, 127, 3),
    "w1_saguaro_b": (functools.partial(saguaro, which="b"), 131, 3),
    "w1_saguaro_c": (functools.partial(saguaro, which="c"), 137, 3),
    "w1_saguaro_young": (functools.partial(saguaro, which="young"), 139, 3),
    "w1_saguaro_a_arm": (functools.partial(saguaro, limb_only=True), 127, 3),
    "w1_saguaro_b_arm": (functools.partial(saguaro, which="b", limb_only=True), 131, 3),
    "w1_saguaro_c_arm": (functools.partial(saguaro, which="c", limb_only=True), 137, 3),
}


def main(names):
    os.makedirs(OUT, exist_ok=True)
    for name in names or PLANTS:
        make, seed, count = PLANTS[name]
        steps = [("lod%d" % i, make(seed, i)) for i in range(count)]
        write_glb(os.path.join(OUT, name + ".glb"), steps)
        print(name, "triangles", [s.triangles() for _n, s in steps])


if __name__ == "__main__":
    main(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
