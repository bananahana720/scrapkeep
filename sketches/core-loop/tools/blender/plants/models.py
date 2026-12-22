"""World one's plants: a gnarled pinyon-juniper, a sagebrush and a straw bunch grass.

  blender -b --python-exit-code 1 -P tools/blender/plants/models.py [-- name ...]

Built from nothing, y up, metres, foot at the origin. Each glb holds one node per step
of detail (lod0, lod1, ...) with up to two materials, "bark" and "leaf", that the game
swaps for its plant shader. Vertex data the shader reads:
  uv    place in the bark tile or in the leaf atlas
  uv2   x how far the wind carries the vertex (0 rooted .. 1 free tip), y the phase of
        its limb
  color rgb tint times 0.8, a how much sky reaches it
"""
import json
import math
import os
import random
import struct
import sys

from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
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
         uv_box=(0.0, 1.0)):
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
            row.append(surface.vert(p, n, tiles.uv(slot, uv_box[0] + (uv_box[1] - uv_box[0]) * u, v),
                                    wind * (0.45 + 0.55 * v), phase, tint, ao))
        ids.append(row)
    for a, b in zip(ids, ids[1:]):
        surface.quad(a[0], a[1], b[1], b[0])


def tint_of(rng, spread=0.1, warm=0.05):
    k = 1.0 + rng.uniform(-spread, spread)
    w = rng.uniform(-warm, warm)
    return (k * (1.0 + w), k, k * (1.0 - w))


# --- pinyon-juniper -------------------------------------------------------

def juniper(seed, detail):
    rng = random.Random(seed)
    step = Step()
    sides = 22 if detail == 0 else 8
    trunk = [Vector((0.0, -0.22, 0.0))]
    for i in range(1, 8):
        y = i * 0.135
        trunk.append(Vector((math.sin(y * 4.2) * 0.11 + 0.1 * y, y - 0.05, math.cos(y * 3.3) * 0.08 - 0.08)))
    radii = [0.3, 0.27, 0.235, 0.21, 0.19, 0.18, 0.172, 0.165]
    tube(step.bark, trunk, radii, sides, flute=0.2, lobes=5, twist=2.4, flare=0.75, ao=(0.55, 0.85))
    split = trunk[-2]
    wood = []  # (points, phase) of everything that carries needles
    leaders = [(0.5, 0.74, 2.5, 0.14), (2.55, 0.46, 2.6, 0.125), (4.35, 0.56, 2.4, 0.115), (5.5, 0.18, 2.0, 0.085), (1.55, 0.95, 1.8, 0.09)]
    for k, (azimuth, rise, length, thick) in enumerate(leaders):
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
    for azimuth, rise, start, length in ((1.4, 1.2, split + Vector((0, 0.5, 0)), 2.3), (3.5, 0.2, split, 1.2), (0.0, 0.1, split * 0.7, 0.8)):
        d = Vector((math.cos(azimuth), rise, math.sin(azimuth)))
        pts = limb(rng, start, d, length, 7, 0.6, 0.13)
        grey = (1.25, 1.23, 1.19)
        tube(step.bark, pts, [0.06 * (1.0 - 0.9 * i / 7) ** 1.3 + 0.003 for i in range(8)], 8 if detail == 0 else 4,
             tint=grey, flute=0.25, lobes=3, twist=5.0, wind=(0.0, 0.08))
        for t in (0.45, 0.62, 0.8):
            at, ahead = along(pts, t)
            twig = limb(rng, at, ahead + jitter(rng, 0.9), rng.uniform(0.25, 0.5), 4, 0.4, 0.03)
            tube(step.bark, twig, [0.016, 0.012, 0.009, 0.006, 0.003], 5 if detail == 0 else 3, tint=grey, wind=(0.02, 0.1))

    crown = Vector((0.15, 1.75, 0.0))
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

def sagebrush(seed, detail):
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
        ends.append((pts[-1], (pts[-1] - pts[-2]).normalized(), phase, s % 7 == 3))
        for k in range(2):
            at, ahead = along(pts, rng.uniform(0.3, 0.75))
            twig = limb(rng, at, ahead + jitter(rng, 0.9) + UP * 0.3, rng.uniform(0.14, 0.3), 3, 0.3, 0.14)
            tube(step.bark, twig, [0.009, 0.007, 0.005, 0.003], 5 if detail == 0 else 3, wind=(0.15, 0.45), phase=phase,
                 tint=(1.1, 1.04, 0.95), ao=(0.55, 0.85), bark_m=0.2)
            ends.append((twig[-1], (twig[-1] - twig[-2]).normalized(), phase, s % 7 == 3))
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
        for k in range(3):
            a = k * math.pi / 3
            up = UP.copy()
            face = Vector((math.cos(a), 0.0, math.sin(a)))
            card(step.leaf, tiles.TILES["clump"][0], Vector((0, -0.02, 0)), up, face, (0.95, 0.66), Vector((0, -0.4, 0)), 0.6, 0.3,
                 (1.0, 1.0, 1.0), 0.95, rows=1, curl=0.0, soft=0.9)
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


# --- writing ---------------------------------------------------------------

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
    "w1_sagebrush_a": (sagebrush, 23, 2),
    "w1_bunchgrass_a": (bunchgrass, 37, 3),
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
