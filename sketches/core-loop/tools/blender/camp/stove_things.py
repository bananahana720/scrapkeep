"""stove_things.glb: what lies on the bench beside Moss's stove, in the stove's own metres.

A round loaf with one end cut off and a slice before it, the knife, brown paper with its creases, a ball
of string with its tail, a pencil, spectacles, an apple somebody stopped peeling and the peel. One mesh,
one atlas painted here with numpy, one draw call. The places of the two tins stay clear (people_moss.py).

  blender -b -P tools/blender/camp/stove_things.py -- --out-dir assets/models/camp/people
"""

import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "..", "assets", "models", "camp", "people"))
SIDE = 1024
TOP = 0.901
RNG = np.random.default_rng(7)

# x, y, wide, high in the atlas, y counted from the bottom.
CELLS = {
    "crust": (0, 0, 512, 384), "crumb": (512, 0, 192, 192), "flesh": (512, 192, 192, 192), "handle": (704, 0, 128, 192),
    "steel": (832, 0, 192, 192), "pencil": (704, 192, 128, 192), "brass": (832, 192, 96, 192), "lens": (928, 192, 96, 192),
    "apple": (0, 384, 512, 256), "string": (0, 640, 512, 256), "paper": (512, 384, 512, 512),
}
color = np.full((SIDE, SIDE, 3), 0.5, np.float32)
gloss = np.zeros((SIDE, SIDE, 3), np.float32)


def noise(w, h, cells, wrap=True):
    """Smooth noise from 0 to 1 that joins itself at the left and right edge."""
    cx, cy = max(1, int(cells)), max(1, int(round(cells * h / w)))
    grid = RNG.random((cy + 2, cx + 1))
    if wrap:
        grid[:, -1] = grid[:, 0]
    x = np.linspace(0, cx, w, endpoint=False)
    y = np.linspace(0, cy, h, endpoint=False)
    i, j = x.astype(int), y.astype(int)
    fx, fy = x - i, (y - j)[:, None]
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a = grid[j][:, i] * (1 - fx) + grid[j][:, i + 1] * fx
    b = grid[j + 1][:, i] * (1 - fx) + grid[j + 1][:, i + 1] * fx
    return a * (1 - fy) + b * fy


def grain(w, h, cells, rounds=5):
    out, share, total = np.zeros((h, w)), 1.0, 0.0
    for k in range(rounds):
        out += noise(w, h, cells * 2 ** k) * share
        total += share
        share *= 0.55
    return out / total


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    return np.asarray(a, float) * (1 - t[..., None]) + np.asarray(b, float) * t[..., None]


def lay(cell, rgb, rough, metal=0.0):
    x, y, w, h = CELLS[cell]
    color[y:y + h, x:x + w] = np.clip(rgb, 0, 1)
    gloss[y:y + h, x:x + w, 1] = np.clip(rough, 0, 1)
    gloss[y:y + h, x:x + w, 2] = metal


def slash(s, t):
    """How deep the baker's three cuts go at a place on the loaf: s along it, t round it (0.25 is the top)."""
    deep = 0.0
    for at in (-0.62, -0.18, 0.26):
        across = s - at - (t - 0.25) * 1.5
        deep = np.maximum(deep, np.exp(-(across / 0.075) ** 2) * (1 - smooth(0.10, 0.17, np.abs(t - 0.25))))
    return deep


def paint():
    x, y, w, h = CELLS["crust"]
    t = np.linspace(0, 1, w, endpoint=False)[None, :].repeat(h, 0)
    s = np.linspace(-1, 0.55, h)[:, None].repeat(w, 1)
    n, fine = grain(w, h, 6), grain(w, h, 40, 3)
    up = 0.5 + 0.5 * np.cos((t - 0.25) * 2 * math.pi)
    crust = mix((0.63, 0.36, 0.15), (0.36, 0.16, 0.06), smooth(0.25, 0.95, up * 0.75 + n * 0.45))
    crust = mix(crust, (0.86, 0.66, 0.40), smooth(0.35, 0.85, slash(s, t)))
    flour = smooth(0.52, 0.72, n * 0.55 + fine * 0.45 + up * 0.10) * (1 - slash(s, t))
    crust = mix(crust, (0.90, 0.82, 0.70), flour * 0.72)
    lay("crust", crust * (0.86 + 0.28 * fine[..., None]), 0.80 + 0.15 * flour)

    w, h = CELLS["crumb"][2:]
    n, holes = grain(w, h, 9), noise(w, h, 26) * 0.6 + noise(w, h, 44) * 0.4
    v, u = np.mgrid[0:h, 0:w]
    out = np.hypot((u / w - 0.5) * 2, (v / h - 0.5) * 2)
    crumb = mix((0.93, 0.84, 0.66), (0.70, 0.55, 0.34), smooth(0.60, 0.74, holes) * 0.8)
    crumb = mix(crumb, (0.50, 0.27, 0.11), smooth(0.90, 0.95, out + (n - 0.5) * 0.05))
    lay("crumb", crumb * (0.9 + 0.2 * n[..., None]), 0.95)

    w, h = CELLS["flesh"][2:]
    n = grain(w, h, 8)
    lay("flesh", mix((0.93, 0.87, 0.64), (0.82, 0.68, 0.40), smooth(0.45, 0.8, n)), 0.42)

    w, h = CELLS["handle"][2:]
    u = np.linspace(0, 1, w)[None, :].repeat(h, 0)
    n = noise(w, h, 3) * 0.10
    lines = 0.5 + 0.5 * np.sin((u + n) * 70.0)
    lay("handle", mix((0.34, 0.18, 0.09), (0.21, 0.10, 0.05), lines * 0.8) * (0.85 + 0.3 * grain(w, h, 12)[..., None]), 0.55)

    w, h = CELLS["steel"][2:]
    v = np.linspace(0, 1, h)[:, None].repeat(w, 1)
    scratch = noise(w, h, 90) * 0.6 + noise(w, h, 40) * 0.4
    steel = mix((0.42, 0.42, 0.43), (0.74, 0.75, 0.76), smooth(0.70, 0.86, v)) * (0.85 + 0.3 * scratch[..., None])
    lay("steel", mix(steel, (0.36, 0.24, 0.16), smooth(0.62, 0.80, grain(w, h, 6)) * 0.55), 0.34 + 0.25 * scratch, 0.75)

    w, h = CELLS["pencil"][2:]
    v = np.linspace(0, 1, h)[:, None].repeat(w, 1)
    n = grain(w, h, 14)
    coat = mix((0.80, 0.52, 0.10), (0.60, 0.36, 0.08), smooth(0.5, 0.8, n))
    coat = mix(coat, (0.80, 0.60, 0.38), smooth(0.60, 0.62, v))
    lay("pencil", mix(coat, (0.10, 0.10, 0.11), smooth(0.86, 0.88, v)), 0.5)
    w, h = CELLS["brass"][2:]
    lay("brass", mix((0.72, 0.52, 0.22), (0.42, 0.28, 0.12), smooth(0.45, 0.75, grain(w, h, 6))), 0.36, 0.8)
    w, h = CELLS["lens"][2:]
    v, u = np.mgrid[0:h, 0:w]
    lay("lens", mix((0.30, 0.34, 0.38), (0.62, 0.70, 0.74), smooth(0.2, 0.9, (u / w + v / h) * 0.5)), 0.06)

    w, h = CELLS["apple"][2:]
    u = np.linspace(0, 1, w, endpoint=False)[None, :].repeat(h, 0)
    v = np.linspace(0, 1, h)[:, None].repeat(w, 1)
    n, streak = grain(w, h, 5), noise(w, h, 70) * 0.6 + noise(w, h, 34) * 0.4
    skin = mix((0.66, 0.08, 0.05), (0.86, 0.52, 0.14), smooth(0.55, 0.85, n * 0.6 + streak * 0.25 + 0.35 * np.cos(u * 6.283) * 0.5))
    skin = mix(skin, (0.40, 0.03, 0.03), smooth(0.5, 0.8, streak) * 0.35)
    skin = mix(skin, (0.52, 0.42, 0.14), smooth(0.93, 1.0, v) * 0.8)
    dots = smooth(0.80, 0.88, noise(w, h, 60))
    skin = mix(skin, (0.90, 0.70, 0.45), dots * 0.35)
    # The knife went round one and a half times from the stem.
    left = v + u / 6.0
    bare = smooth(0.735, 0.745, left)
    flesh = mix((0.93, 0.87, 0.64), (0.78, 0.60, 0.32), smooth(0.45, 0.85, n))
    lay("apple", mix(skin, flesh, bare * (1 - smooth(0.965, 0.975, v))), 0.38 + 0.2 * bare)

    w, h = CELLS["string"][2:]
    v, u = np.mgrid[0:h, 0:w]
    u, v = u / w, v / h
    wound = np.zeros((h, w))
    for k, (turn, many) in enumerate([(5, 33), (-7, 29), (4, 37), (-3, 41)]):
        own = noise(w, h, 4)
        line = 0.5 + 0.5 * np.sin(2 * math.pi * (turn * u + many * v))
        over = smooth(0.42, 0.50, own) if k else np.ones((h, w))
        wound = wound * (1 - over) + line * over
    lay("string", mix((0.44, 0.33, 0.19), (0.76, 0.64, 0.43), smooth(0.02, 0.60, wound)) * (0.85 + 0.3 * noise(w, h, 90)[..., None]), 0.95)

    w, h = CELLS["paper"][2:]
    v, u = np.mgrid[0:h, 0:w]
    u, v = u / w, v / h
    n, fibre = grain(w, h, 5), noise(w, h, 120) * 0.5 + noise(w, h, 200) * 0.5
    sheet = mix((0.66, 0.49, 0.30), (0.56, 0.40, 0.24), smooth(0.3, 0.7, n)) * (0.92 + 0.16 * fibre[..., None])
    for at, along in ((1 / 3, u), (2 / 3, u), (0.5, v)):
        fold = along - at
        sheet = mix(sheet, (0.80, 0.64, 0.42), np.exp(-(fold / 0.004) ** 2) * 0.6)
        sheet = mix(sheet, (0.40, 0.27, 0.15), np.exp(-((fold - 0.010) / 0.007) ** 2) * 0.35)
    spot = np.exp(-(((u - 0.80) / 0.05) ** 2 + ((v - 0.22) / 0.04) ** 2) * 2)
    lay("paper", mix(sheet, (0.40, 0.26, 0.13), smooth(0.4, 0.6, spot) * 0.5), 0.88)


bm = bmesh.new()
UV = bm.loops.layers.uv.new("UVMap")


def sheet(cell, across, along, place, wrap=False, m=None, part=(0.0, 0.0, 1.0, 1.0), flip=False):
    """A skin of `across` x `along` steps through place(u, v), painted with that part of an atlas cell."""
    m = m or Matrix.Identity(4)
    x, y, w, h = CELLS[cell]
    rows = [[bm.verts.new(m @ Vector(place(i / across, j / along))) for i in range(across if wrap else across + 1)] for j in range(along + 1)]
    for j in range(along):
        for i in range(across):
            corners = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
            if flip:
                corners.reverse()
            face = bm.faces.new([rows[b][a % len(rows[b])] for a, b in corners])
            face.smooth = True
            for loop, (a, b) in zip(face.loops, corners):
                u = part[0] + (part[2] - part[0]) * a / across
                v = part[1] + (part[3] - part[1]) * b / along
                loop[UV].uv = ((x + 1.5 + u * (w - 3)) / SIDE, (y + 1.5 + v * (h - 3)) / SIDE)
    return rows


def fan(cell, ring, middle, m=None, flip=False, unit=None):
    """Closes a ring of points with a picture laid flat over it."""
    m = m or Matrix.Identity(4)
    x, y, w, h = CELLS[cell]
    hub = bm.verts.new(m @ Vector(middle))
    outer = [bm.verts.new(m @ Vector(p)) for p in ring]
    n = len(outer)
    for i in range(n):
        j = (i + 1) % n
        trio = [(hub, (0.5, 0.5)), (outer[i], unit[i] if unit else edge(i / n)), (outer[j], unit[j] if unit else edge(j / n))]
        if flip:
            trio.reverse()
        face = bm.faces.new([a for a, _ in trio])
        for loop, (_, at) in zip(face.loops, trio):
            loop[UV].uv = ((x + 1.5 + at[0] * (w - 3)) / SIDE, (y + 1.5 + at[1] * (h - 3)) / SIDE)


def edge(t):
    return 0.5 + 0.49 * math.cos(t * 2 * math.pi), 0.5 + 0.49 * math.sin(t * 2 * math.pi)


def tube(cell, points, radius, sides=8, ends=True, part=(0.0, 0.0, 1.0, 1.0)):
    points = [Vector(p) for p in points]
    ways = [(points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized() for i in range(len(points))]
    def place(u, v):
        k = min(int(round(v * (len(points) - 1))), len(points) - 1)
        side = ways[k].cross(Vector((0, 0, 1)))
        side = side.normalized() if side.length > 1e-4 else Vector((1, 0, 0))
        up = side.cross(ways[k])
        r = radius(v) if callable(radius) else radius
        a = u * 2 * math.pi
        return points[k] + (side * math.cos(a) + up * math.sin(a)) * r
    sheet(cell, sides, len(points) - 1, place, wrap=True, part=part, flip=True)


# How wide and high the loaf is there, and its skin.
LOAF = (0.155, 0.108, 0.092)


def loaf_at(s, t, lift=0.0):
    a = t * 2 * math.pi
    r = max(0.0, 1.0 - abs(s) ** 2.6) ** 0.5 * (1.0 - 0.085 * float(slash(np.float64(s), np.float64(t)))) + lift
    y, z = math.cos(a) * LOAF[1] * r, math.sin(a) * LOAF[2] * r
    wave = 0.003 * math.sin(s * 9 + a * 2) + 0.002 * math.sin(a * 5 - s * 4)
    return s * LOAF[0], y + wave, max(z, -0.026 * min(1.0, r * 1.6)) + 0.026 + (wave if z > 0 else 0)


def loaf():
    m = Matrix.Translation((-0.055, 0.135, TOP)) @ Euler((0, 0, -0.35)).to_matrix().to_4x4()
    cut = 0.55
    sheet("crust", 44, 34, lambda u, v: loaf_at(-1 + v * (1 + cut), u), wrap=True, m=m)
    ring = [loaf_at(cut, i / 44) for i in range(44)]
    # The crust runs round the edge whatever shape it has.
    unit = [Vector((p[1] / LOAF[1], (p[2] - 0.045) / LOAF[2])).normalized() * 0.49 for p in ring]
    unit = [(0.5 + p.x, 0.5 + p.y) for p in unit]
    fan("crumb", ring, (cut * LOAF[0], 0, 0.045), m=m, unit=unit)
    # The slice, flat before the cut end.
    lie = Matrix.Translation((0.165, -0.015, TOP + 0.001)) @ Euler((0, 0, 0.5)).to_matrix().to_4x4()
    flat = [(p[1], p[2] - 0.045) for p in ring]
    sheet("crust", 44, 1, lambda u, v: (*flat[int(round(u * 44)) % 44], 0.017 * v), wrap=True, m=lie, part=(0, 0.5, 1, 0.56))
    fan("crumb", [(*p, 0.017) for p in flat], (0, 0, 0.018), m=lie, unit=unit)


def knife():
    m = Matrix.Translation((0.045, -0.155, TOP)) @ Euler((0, 0, -0.16)).to_matrix().to_4x4()
    # Along x: 0.20 of blade, then the handle. The edge lies towards the player.
    def blade(u, v):
        belly = -0.021 * (1 - smooth(0.62, 1.0, np.float64(u)) * 0.98)
        back = 0.013 * (1 - smooth(0.80, 1.0, np.float64(u)) * 1.6)
        return u * 0.20, back + (belly - back) * v, 0.004 + 0.0026 * (1 - v)
    sheet("steel", 14, 3, blade, m=m, flip=True)
    def grip(u, v):
        a = u * 2 * math.pi
        x = -0.115 * v
        r = 1.0 + 0.22 * math.sin(v * math.pi * 1.7 - 0.4)
        r *= max(0.0, 1 - max(0.0, (v - 0.93) / 0.07) ** 2) ** 0.5 if v > 0.93 else 1.0
        return x, math.cos(a) * 0.0135 * r - 0.003, 0.0085 + math.sin(a) * 0.0085 * r
    sheet("handle", 12, 16, grip, wrap=True, m=m, flip=True)
    for x in (-0.03, -0.075):
        ring = [(x + 0.0042 * math.cos(k * math.pi / 4), -0.003 + 0.0042 * math.sin(k * math.pi / 4), 0.0178) for k in range(8)]
        fan("brass", ring, (x, -0.003, 0.0192), m=m)


def paper_height(u, v):
    """Folded in three and in half once, and flattened by hand: it still stands up a little along the folds."""
    lift = 0.0
    for at, along, high in ((1 / 3, u, 0.006), (2 / 3, u, 0.005), (0.5, v, 0.004)):
        lift += high * math.exp(-abs(along - at) / 0.05)
    out = max(abs(u - 0.5), abs(v - 0.5)) * 2
    lift += 0.030 * max(0.0, (u - 0.80) / 0.2) ** 2 * max(0.0, (0.30 - v) / 0.3) ** 1.2
    lift += 0.020 * max(0.0, (0.16 - u) / 0.16) ** 2 * max(0.0, (v - 0.72) / 0.28)
    return 0.0012 + lift * (0.45 + 0.55 * min(1.0, out)) + 0.0012 * math.sin(u * 11 + v * 7)


PAPER = Matrix.Translation((0.655, 0.02, TOP)) @ Euler((0, 0, 0.07)).to_matrix().to_4x4()


def on_paper(x, y):
    p = PAPER.inverted() @ Vector((x, y, TOP))
    u, v = p.x / 0.60 + 0.5, p.y / 0.52 + 0.5
    return TOP + (paper_height(u, v) if 0 <= u <= 1 and 0 <= v <= 1 else 0.0)


def paper():
    def place(u, v):
        torn = 0.004 * math.sin(u * 60) * math.sin(u * 23 + 1) if v in (0.0, 1.0) else 0.0
        return (u - 0.5) * 0.60, (v - 0.5) * 0.52 + torn, paper_height(u, v)
    sheet("paper", 36, 30, place, m=PAPER)


def string():
    at = Vector((1.035, 0.175, TOP + 0.052))
    turn = Euler((0.5, 0.3, 0.2)).to_matrix()
    def ball(u, v):
        a, b = u * 2 * math.pi, (v - 0.5) * math.pi
        p = Vector((math.cos(b) * math.cos(a), math.cos(b) * math.sin(a), math.sin(b)))
        r = 0.054 * (1 + 0.022 * math.sin(3 * a + 15 * b) + 0.02 * math.sin(4 * a - 13 * b))
        q = turn @ (p * r)
        return at + Vector((q.x, q.y, q.z * 0.95))
    sheet("string", 32, 20, ball, wrap=True)
    turns = [(1.02, 0.128), (0.985, 0.075), (0.93, 0.03), (0.885, 0.045), (0.87, 0.09), (0.895, 0.115), (0.925, 0.09), (0.905, 0.03),
             (0.85, -0.06), (0.77, -0.12), (0.68, -0.135), (0.60, -0.115), (0.54, -0.13), (0.50, -0.165)]
    line = []
    for i in range(len(turns) - 1):
        p = [Vector(turns[min(max(k, 0), len(turns) - 1)]) for k in (i - 1, i, i + 1, i + 2)]
        for k in range(5):
            t = k / 5
            q = 0.5 * (2 * p[1] + (p[2] - p[0]) * t + (2 * p[0] - 5 * p[1] + 4 * p[2] - p[3]) * t * t + (3 * p[1] - p[0] - 3 * p[2] + p[3]) * t ** 3)
            line.append((q.x, q.y, on_paper(q.x, q.y) + 0.0032))
    tube("string", line, 0.0030, 5, part=(0.10, 0.30, 0.14, 0.36))


def pencil():
    a, b = Vector((0.60, -0.205)), Vector((0.755, -0.185))
    way = (b - a).normalized()
    line = [a + way * d for d in (0.0, 0.12, 0.121, 0.150, 0.158)]
    share = (0.0, 0.60, 0.61, 0.87, 1.0)
    width = (0.0058, 0.0058, 0.0056, 0.0018, 0.0003)
    rows = [(p.x, p.y, on_paper(p.x, p.y) + 0.0068) for p in line]
    for k in range(4):
        tube("pencil", rows[k:k + 2], lambda v, k=k: width[k] + (width[k + 1] - width[k]) * v, 6, part=(0, share[k], 1, share[k + 1]))


def spectacles():
    m = Matrix.Translation((-0.165, -0.195, TOP)) @ Euler((0, 0, 0.35)).to_matrix().to_4x4()
    def hoop(cx):
        points = [m @ Vector((cx + 0.024 * math.cos(k * math.pi / 14), 0.024 * math.sin(k * math.pi / 14) * 0.94, 0.0045 + 0.010 * (0.5 + 0.5 * math.sin(k * math.pi / 14)))) for k in range(29)]
        tube("brass", points, 0.0017, 5)
        ring = [(cx + 0.0235 * math.cos(k * math.pi / 10), 0.0235 * math.sin(k * math.pi / 10) * 0.94, 0.0045 + 0.010 * (0.5 + 0.5 * math.sin(k * math.pi / 10))) for k in range(20)]
        fan("lens", ring, (cx, 0, 0.0115), m=m)
    hoop(-0.032)
    hoop(0.032)
    tube("brass", [m @ Vector((-0.008 + 0.016 * t, 0.006 + 0.006 * math.sin(t * math.pi), 0.012 + 0.004 * math.sin(t * math.pi))) for t in [k / 6 for k in range(7)]], 0.0015, 5)
    for x, lean in ((-0.056, 0.10), (0.056, -0.75)):
        way = Vector((math.sin(-lean), math.cos(lean), 0))
        points = [Vector((x, 0.004, 0.012)) + way * 0.10 * t + Vector((0, 0, -0.0095 * min(1, t * 1.3))) for t in [k / 8 for k in range(9)]]
        points.append(points[-1] + way * 0.012 + Vector((0.006 if lean > 0 else -0.006, 0, 0)))
        tube("brass", [m @ p for p in points], 0.0013, 5)


def apple():
    at = Vector((0.985, -0.135, TOP + 0.0385))
    lean = Euler((0.42, -0.25, 1.9)).to_matrix()
    def body(u, v):
        a, b = u * 2 * math.pi, v * math.pi
        # From the blossom end at the bottom to the hollow round the stem.
        r = math.sin(b) ** 0.86 * (0.0405 + 0.004 * v)
        z = -math.cos(b) * 0.037 - 0.013 * math.exp(-(r / 0.011) ** 2) * (1 if v > 0.5 else -0.55)
        r *= 1 + 0.03 * math.cos(5 * a) * (1 - v) ** 1.5
        return at + lean @ Vector((r * math.cos(a), r * math.sin(a), z))
    sheet("apple", 36, 24, body, wrap=True, flip=False)
    stem = [at + lean @ Vector((0.004 * t * t, 0.002 * t, 0.022 + 0.026 * t)) for t in [k / 4 for k in range(5)]]
    tube("handle", stem, lambda v: 0.0016 + 0.0009 * v, 5)
    # The peel, down on the wood in the curl it came off in.
    foot = Vector((0.875, -0.215))
    def peel(u, v):
        a = 0.4 + v * 7.4
        r = 0.036 - 0.019 * v
        stand = 0.0165 * (0.35 + 0.65 * math.sin(min(1.0, v * 1.4) * math.pi * 0.5))
        x, y = foot.x + r * math.cos(a) + 0.030 * v, foot.y + r * math.sin(a) * 0.9
        lay_out = (u - 0.5) * (0.0125 + 0.0035 * math.sin(v * 17) + 0.002 * math.sin(v * 41)) * min(1.0, (1.02 - v) * 6)
        tilt = 0.75 + 0.35 * math.sin(a)
        return Vector((x + math.cos(a) * lay_out * math.cos(tilt), y + math.sin(a) * lay_out * math.cos(tilt), on_paper(x, y) + 0.004 + stand * 0.5 + 0.012 * v + lay_out * math.sin(tilt)))
    sheet("apple", 3, 46, peel, part=(0.1, 0.15, 0.4, 0.55))
    sheet("flesh", 3, 46, lambda u, v: peel(u, v) - Vector((0, 0, 0.0011)), flip=True)


def picture(name, pixels, linear):
    made = bpy.data.images.new(name, SIDE, SIDE, alpha=False)
    if linear:
        made.colorspace_settings.name = "Non-Color"
    made.pixels.foreach_set(np.concatenate([pixels, np.ones((SIDE, SIDE, 1), np.float32)], 2).astype(np.float32).ravel())
    made.pack()
    return made


def main():
    out = OUT
    if "--out-dir" in sys.argv:
        out = sys.argv[sys.argv.index("--out-dir") + 1]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    paint()
    for build in (loaf, knife, paper, string, pencil, spectacles, apple):
        build()
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-7)
    mesh = bpy.data.meshes.new("stove_things")
    bm.to_mesh(mesh)
    thing = bpy.data.objects.new("stove_things", mesh)
    bpy.context.collection.objects.link(thing)
    skin = bpy.data.materials.new("stove_things")
    skin.use_nodes = True
    skin.use_backface_culling = False
    nodes, wires = skin.node_tree.nodes, skin.node_tree.links
    face = nodes["Principled BSDF"]
    tint = nodes.new("ShaderNodeTexImage")
    tint.image = picture("stove_things", color, False)
    wires.new(tint.outputs["Color"], face.inputs["Base Color"])
    shine = nodes.new("ShaderNodeTexImage")
    shine.image = picture("stove_things_orm", gloss, True)
    parts = nodes.new("ShaderNodeSeparateColor")
    wires.new(shine.outputs["Color"], parts.inputs["Color"])
    wires.new(parts.outputs["Green"], face.inputs["Roughness"])
    wires.new(parts.outputs["Blue"], face.inputs["Metallic"])
    mesh.materials.append(skin)
    os.makedirs(out, exist_ok=True)
    path = os.path.join(out, "stove_things.glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_image_format="JPEG", export_jpeg_quality=88)
    print("THINGS", path, sum(len(p.vertices) - 2 for p in mesh.polygons), "triangles", os.path.getsize(path), "bytes")


if __name__ == "__main__":
    main()
