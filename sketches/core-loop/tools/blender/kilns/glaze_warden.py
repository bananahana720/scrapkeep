"""The glazed four-legged Warden: body, four plates that come off whole, flue lid.

  python3 tools/blender/kilns/glaze_warden.py [--out DIR]        (needs the bpy 5.2.2 module)

Written in the game's axes: +Y up, metres, the body looks along +Z, the origin is on the ground
under the middle. Every bone rests without a turn, so a pose in code is a plain transform.

The shells are drawn as the wheel they make when the body curls: a wheel of radius WHEEL whose
spine line has the radius SPINE. A shell is placed by its arc along that wheel, so the wheel is
round however the pieces are cut, and standing the bands open like a fan down the flank.

What the finish reads (glaze_warden.gdshader): COLOR = the glaze's colour, alpha 1 glazed and 0
bare clay; UV = x and y of the resting body, UV2.x = its z, UV2.y = what it is (PART_*).
Provenance: made here from sums, no outside meshes or textures.
"""
import argparse
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import bpy
import bmesh  # after bpy: the module only exists then
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

import common

SPINE = 2.42
WHEEL = 3.0
PART_BODY, PART_SEAM, PART_MOUTH, PART_EYE = 0.0, 0.25, 0.5, 1.0

BONES = [  # name, parent, x, y, z at rest
    ("Hips", None, 0, 3.10, -3.0), ("S1", "Hips", 0, 3.32, -1.72), ("S2", "S1", 0, 3.42, -0.86),
    ("S3", "S2", 0, 3.45, 0.0), ("S4", "S3", 0, 3.42, 0.86), ("S5", "S4", 0, 3.36, 1.72),
    ("Chest", "S5", 0, 3.25, 3.0), ("Neck", "Chest", 0, 3.65, 4.3), ("Head", "Neck", 0, 4.15, 5.45),
    ("Jaw", "Head", 0, 3.65, 5.57),
    ("Tail1", "Hips", 0, 2.90, -4.45), ("Tail2", "Tail1", 0, 2.72, -5.2), ("Tail3", "Tail2", 0, 2.60, -5.92),
    ("Tail4", "Tail3", 0, 2.52, -6.6), ("Tail5", "Tail4", 0, 2.50, -7.22),
    ("Flue", "S4", 0, 3.95, 0.86),
]
for i, turn in enumerate((0, 52, -52, 104, -104)):
    a = math.radians(turn)
    BONES.append(("Mane%d" % (i + 1), "Neck", 1.02 * math.sin(a), 3.70 + 0.62 * math.cos(a), 4.42))
for side, n in ((1, "L"), (-1, "R")):
    BONES += [("Front%s" % n, "Chest", 1.42 * side, 2.65, 2.75), ("FrontLow%s" % n, "Front%s" % n, 1.55 * side, 1.45, 2.35),
              ("FrontFoot%s" % n, "FrontLow%s" % n, 1.55 * side, 0.45, 2.8),
              ("Hind%s" % n, "Hips", 1.40 * side, 2.55, -2.9), ("HindLow%s" % n, "Hind%s" % n, 1.62 * side, 1.55, -2.2),
              ("HindFoot%s" % n, "HindLow%s" % n, 1.55 * side, 0.45, -3.05)]
AT = {b[0]: Vector(b[2:5]) for b in BONES}

JADE = (0.16, 0.34, 0.20)
MOSS = (0.24, 0.38, 0.17)
OXBLOOD = (0.26, 0.10, 0.07)
COBALT = (0.12, 0.17, 0.40)
STRAW = (0.62, 0.50, 0.30)
CLAY = (0.50, 0.33, 0.22)
DARK = (0.17, 0.13, 0.12)
TOOTH = (0.80, 0.74, 0.60)


def smooth(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


class Shape:
    def __init__(self):
        self.v, self.f, self.c, self.p, self.w = [], [], [], [], []

    def point(self, at, colour, glaze, part, weights):
        self.v.append(Vector(at))
        self.c.append((*colour, glaze))
        self.p.append(part)
        self.w.append(weights)
        return len(self.v) - 1

    def grid(self, rows, close=False, flip=False):
        for a, b in zip(rows, rows[1:]):
            n = len(a)
            for i in range(n if close else n - 1):
                q = (a[i], a[(i + 1) % n], b[(i + 1) % n], b[i])
                q = tuple(dict.fromkeys(q))
                if len(q) > 2:
                    self.f.append(q[::-1] if flip else q)


def arch(t, wide, low):
    """A point of the shell's cross-section, t from -1 (right foot of the arch) over 0 (back) to 1."""
    a = abs(t) * math.radians(104)
    x = wide * math.sin(min(a, math.pi / 2)) ** 0.78 if a > 0 else 0.0
    if a > math.pi / 2:
        x = wide * (1.0 - 0.10 * (a - math.pi / 2) ** 2 * 10)
    c = math.cos(a)
    mid = (WHEEL - SPINE + low) / 2 + (-0.18)
    top = WHEEL - SPINE - mid
    y = mid + top * abs(c) ** 0.78 * (1 if c > 0 else -1) * (1.0 if c > 0 else 2.6)
    return math.copysign(x, t), y


def on_shell(s, t, wide, low, out, flare=0.0):
    """Local point: s = arc along the wheel from the bone, out = metres off the shell.
    flare lets a big shield stay long down the flank, over its neighbours when it curls."""
    x, y = arch(t, wide, low)
    x2, y2 = arch(t + 0.01, wide, low)
    x1, y1 = arch(t - 0.01, wide, low)
    n = Vector((-(y2 - y1), x2 - x1)).normalized()
    x += n.x * out
    r = SPINE + y + n.y * out
    a = s / SPINE * (1 + flare * abs(t) ** 1.5)
    return Vector((x, r * math.cos(a) - SPINE, r * math.sin(a)))


def rib(k, radius):
    return math.sqrt(max(0.0, radius * radius - k * k))


def band(sh, bone, pitch, wide, low, colour, radius=0.25, steps=8, s_mid=0.0, thin=1.0):
    """One tile row: a round tile down each side of the back, a flat edge before and behind it."""
    ks = [-0.56 * pitch, -0.55 * pitch, -radius * 1.12] + [-radius * math.cos(math.pi * i / 5) for i in range(6)] + [radius * 1.12, 0.55 * pitch, 0.56 * pitch]
    offs = [-0.12, 0.0, 0.02] + [0.02 + rib(k, radius) * 0.95 for k in ks[3:9]] + [0.02, 0.05, -0.10]
    at = AT[bone]
    rows = []
    for j in range(-steps, steps + 1):
        t = j / steps
        row = []
        for k, off in zip(ks, offs):
            ridge = 0.05 * (1 - smooth(0.03, 0.10, abs(t)))
            p = at + on_shell(s_mid + k * (thin if abs(t) > 0.5 else 1.0), t, wide, low, off * thin + ridge)
            seam = PART_SEAM if off < -0.05 else PART_BODY
            row.append(sh.point(p, colour if abs(k) < radius * 1.1 else MOSS, 1.0, seam, {bone: 1.0}))
        rows.append(row)
    sh.grid(rows)
    for side in (1, -1):  # the round end tile
        end = on_shell(s_mid, side, wide, low, 0.10 * thin)
        near = on_shell(s_mid, side * 0.97, wide, low, 0.10 * thin)
        disc(sh, at + end, (end - near).normalized(), radius * 1.18, 0.12, STRAW, {bone: 1.0})


def disc(sh, at, way, radius, thick, colour, weights, n=10):
    u = way.cross(Vector((0, 0, 1))).normalized() if abs(way.z) < 0.9 else Vector((1, 0, 0))
    v = way.cross(u).normalized()
    rows = []
    for r, h in ((radius, -thick), (radius, thick * 0.5), (radius * 0.82, thick), (radius * 0.64, thick * 0.5)):
        rows.append([sh.point(at + way * h + (u * math.cos(i * math.tau / n) + v * math.sin(i * math.tau / n)) * r, colour, 1.0, PART_BODY, weights) for i in range(n)])
    sh.grid(rows, close=True)
    sh.f.append(tuple(rows[-1]))


def shell(sh, bone, s0, s1, wide, low, colour, under, ribs, flare, ns=8, nt=11):
    """A big shield: smooth where a plate lies on it (bare clay there), a tile row at each rib."""
    at = AT[bone]
    rows = []
    marks = sorted(set([s0 + (s1 - s0) * i / ns for i in range(ns + 1)] + [r + d for r in ribs for d in (-0.24, -0.23, -0.13, 0, 0.13, 0.23, 0.24)]))
    marks = [m for i, m in enumerate(marks) if s0 <= m <= s1 and (i == 0 or m - marks[i - 1] > 0.02)]
    for j in range(-nt, nt + 1):
        t = j / nt
        row = []
        for i, s in enumerate(marks):
            near = min(ribs + (99.0,), key=lambda r: abs(r - s))
            off = 0.02 + 0.09 * smooth(0.3, 0.7, abs(t)) + rib(s - near, 0.23) * 0.9 + 0.05 * (1 - smooth(0.03, 0.10, abs(t)))
            if i in (0, len(marks) - 1):
                off = -0.12
            covered = under(s, t)
            p = at + on_shell(s, t, wide(s), low(s), off, flare)
            row.append(sh.point(p, CLAY if covered else colour, 0.0 if covered else 1.0, PART_SEAM if off < -0.05 else PART_BODY, {bone: 1.0}))
        rows.append(row)
    sh.grid(rows)
    for r in ribs:
        for side in (1, -1):
            end = on_shell(r, side, wide(r), low(r), 0.19, flare)
            near = on_shell(r, side * 0.97, wide(r), low(r), 0.19, flare)
            disc(sh, at + end, (end - near).normalized(), 0.27, 0.12, STRAW, {bone: 1.0})


def cuts(half):
    """Where a plate is cut, in metres from its middle: close together at the rim and its raised edge."""
    near = [0.0, 0.07, 0.14, 0.18, 0.27, 0.33]
    row = [-half + d for d in near]
    inner = half - near[-1]
    n = max(3, round(2 * inner / 0.6))
    return row + [-inner + 2 * inner * i / n for i in range(1, n)] + [half - d for d in reversed(near)]


def slab(bone, s0, s1, t0, t1, wide, low, colour, gap, thick, boss=0.36, flare=0.0):
    """A plate of glaze lying on a shell: a rounded slab with a raised edge and a round mark."""
    sh = Shape()
    at = AT[bone]
    put = lambda s, t, out: at + on_shell(s, t, wide(s), low(s), out, flare)
    half = (abs(s1 - s0) / 2, sum((put(0, t0 + (t1 - t0) * (i + 1) / 20, 0) - put(0, t0 + (t1 - t0) * i / 20, 0)).length for i in range(20)) / 2)
    tops, unders = [], []
    for du in cuts(half[0]):
        a, b = [], []
        for dv in cuts(half[1]):
            u, v = du / half[0], dv / half[1]
            k = 1 - 0.13 * (abs(u) * abs(v)) ** 2.2  # round corners, and no quad folds
            s, t = (s0 + s1) / 2 + u * k * (s1 - s0) / 2, (t0 + t1) / 2 + v * k * (t1 - t0) / 2
            edge = min(half[0] - abs(du), half[1] - abs(dv))
            lift = thick * (0.30 + 0.70 * smooth(0, 0.09, edge)) + 0.07 * smooth(0.12, 0.17, edge) * (1 - smooth(0.27, 0.32, edge))
            a.append(sh.point(put(s, t, gap + lift), STRAW if 0.12 < edge < 0.32 else colour, 1.0, PART_BODY, {bone: 1.0}))
            b.append(sh.point(put(s, t, gap), CLAY, 0.0, PART_BODY, {bone: 1.0}))
        tops.append(a)
        unders.append(b)
    sh.grid(tops, flip=t1 > t0)
    sh.grid(unders, flip=t1 < t0)
    ring = lambda g: [r[0] for r in g[:-1]] + g[-1][:-1] + [r[-1] for r in g[:0:-1]] + g[0][:0:-1]
    sh.grid([ring(tops), ring(unders)], close=True, flip=t1 < t0)
    mid = ((s0 + s1) / 2, (t0 + t1) / 2)
    foot, tip = put(*mid, gap + thick), put(*mid, gap + thick + 0.1)
    disc(sh, foot, (tip - foot).normalized(), boss, 0.09, STRAW, {bone: 1.0}, 14)
    return sh


# --- clay: solids joined, melted together and thinned ------------------------------------------

def loft(spots, n=16):
    """spots: (centre, half width, half height, [square 2..6]) along a path; closed at both ends."""
    bm = bmesh.new()
    rings = []
    for i, spot in enumerate(spots):
        c, wx, hy = Vector(spot[0]), spot[1], spot[2]
        sq = spot[3] if len(spot) > 3 else 2.0
        way = (Vector(spots[min(i + 1, len(spots) - 1)][0]) - Vector(spots[max(i - 1, 0)][0])).normalized()
        side = Vector((1, 0, 0)) if abs(way.x) < 0.8 else Vector((0, 0, 1))
        side = (side - way * side.dot(way)).normalized()
        up = way.cross(side)
        ring = []
        for k in range(n):
            a = k * math.tau / n
            ca, sa = math.cos(a), math.sin(a)
            m = (abs(ca) ** sq + abs(sa) ** sq) ** (-1 / sq)
            ring.append(bm.verts.new(c + side * ca * m * wx + up * sa * m * hy))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for k in range(n):
            bm.faces.new((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]))
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def ball(c, r, turn=(0, 0, 0)):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=18, v_segments=12, radius=1.0)
    from mathutils import Euler
    r = (r, r, r) if isinstance(r, (int, float)) else r
    bm.transform(Matrix.Translation(Vector(c)) @ Euler(turn).to_matrix().to_4x4() @ Matrix.Diagonal((*r, 1)))
    return bm


def melt(solids, voxel, soften, faces, cut=()):
    """Joins solids into one skin. Returns points and triangles."""
    whole = bmesh.new()
    for s in solids:
        me = bpy.data.meshes.new("s")
        s.to_mesh(me)
        whole.from_mesh(me)
        bpy.data.meshes.remove(me)
        s.free()
    me = bpy.data.meshes.new("melt")
    whole.to_mesh(me)
    whole.free()
    ob = bpy.data.objects.new("melt", me)
    bpy.context.scene.collection.objects.link(ob)
    r = ob.modifiers.new("r", "REMESH")
    r.mode, r.voxel_size = "VOXEL", voxel
    s = ob.modifiers.new("s", "SMOOTH")
    s.factor, s.iterations = 0.5, soften
    for k, solid in enumerate(cut):
        cm = bpy.data.meshes.new("cut")
        solid.to_mesh(cm)
        co = bpy.data.objects.new("cut", cm)
        bpy.context.scene.collection.objects.link(co)
        co.hide_render = True
        b = ob.modifiers.new("b", "BOOLEAN")
        b.operation, b.object, b.solver = "DIFFERENCE", co, "EXACT"
    d = ob.modifiers.new("d", "DECIMATE")
    dg = bpy.context.evaluated_depsgraph_get()
    count = sum(len(p.vertices) - 2 for p in ob.evaluated_get(dg).data.polygons)
    d.ratio = min(1.0, faces / max(1, count)) if faces else 1.0
    dg = bpy.context.evaluated_depsgraph_get()
    out = ob.evaluated_get(dg).to_mesh()
    out.calc_loop_triangles()
    pts = [v.co.copy() for v in out.vertices]
    tris = [tuple(t.vertices) for t in out.loop_triangles]
    for o in list(bpy.context.scene.collection.objects):
        bpy.data.objects.remove(o)
    return pts, tris


def pour(sh, skin, paint, weigh):
    pts, tris = skin
    base = len(sh.v)
    for p in pts:
        colour, glaze, part = paint(p)
        sh.point(p, colour, glaze, part, weigh(p))
    sh.f += [tuple(base + i for i in t) for t in tris]


SPINE_ROW = ["Tail5", "Tail4", "Tail3", "Tail2", "Tail1", "Hips", "S1", "S2", "S3", "S4", "S5", "Chest", "Neck", "Head"]


def along_spine(p):
    z = p.z
    for a, b in zip(SPINE_ROW, SPINE_ROW[1:]):
        za, zb = AT[a].z, AT[b].z
        if z <= za:
            return {a: 1.0}
        if z < zb:
            k = smooth(0.0, 1.0, (z - za) / (zb - za))
            return {a: 1 - k, b: k} if 0.01 < k < 0.99 else {(b if k > 0.5 else a): 1.0}
    return {"Head": 1.0}


def sleeve(sh):
    """The clay under the tile rows: a barrel chest, a waist a little higher, a neck and a root of tail."""
    rows = []
    for z, wide, top, bottom in ((-6.8, .22, 2.72, 2.30), (-6.0, .42, 2.95, 2.18), (-5.2, .66, 3.12, 2.02), (-4.4, 1.05, 3.28, 1.75), (-3.4, 1.42, 3.45, 1.45),
                                 (-2.2, 1.60, 3.62, 1.42), (-0.9, 1.62, 3.78, 1.50), (0.4, 1.66, 3.80, 1.42), (1.6, 1.70, 3.74, 1.24),
                                 (2.8, 1.62, 3.62, 1.12), (3.7, 1.36, 3.72, 1.38), (4.4, 1.04, 4.10, 1.95), (5.1, 0.86, 4.50, 2.75), (5.6, 0.70, 4.60, 3.30)):
        rows.append(((0, (top + bottom) / 2, z), wide, (top - bottom) / 2, 2.5))
    chest = ball((0, 2.1, 3.35), (1.18, 1.0, 0.95))
    skin = melt([loft(rows, 24), chest], 0.11, 6, 900)

    def paint(p):
        belly = smooth(2.3, 1.7, p.y)
        return (tuple(DARK[i] * (1 - belly) + CLAY[i] * belly for i in range(3)), 0.0, PART_SEAM if belly < 0.4 and p.z < 4.2 else PART_BODY)
    pour(sh, skin, paint, along_spine)
    # Tiles laid across the throat and the chest, each lapped over the one below it.
    tree = BVHTree.FromPolygons(skin[0], skin[1])
    for i, (y, z, fall) in enumerate(((3.95, 5.25, 48), (3.62, 4.95, 47), (3.28, 4.66, 44), (2.95, 4.4, 38), (2.6, 4.1, 28), (2.25, 3.8, 24), (2.0, 3.5, 38), (1.9, 3.1, 60))):
        way = Vector((0, -math.sin(math.radians(fall)), math.cos(math.radians(fall))))
        core = Vector((0, y, z))
        rows = []
        for j in range(-6, 7):
            a = math.radians(j * 11.4)
            aim = Vector((math.sin(a), 0, 0)) + way * math.cos(a)
            hit = tree.ray_cast(core + aim * 4.0, -aim)[0] or core + aim
            down = Vector((0, -way.z, way.y)) * (1 - 0.25 * abs(j) / 6)
            thin = 1 - 0.55 * (abs(j) / 6) ** 3
            rows.append([sh.point(hit + down * d + aim * h * thin, STRAW if i % 2 else MOSS, 1.0, PART_BODY, along_spine(hit)) for d, h in ((-.20, -.05), (-.15, .07), (.08, .17), (.22, .16), (.24, -.04))])
        sh.grid(rows)


def leg(sh, front, side):
    n = "L" if side > 0 else "R"
    kind = "Front" if front else "Hind"
    hip, knee, foot = AT[kind + n], AT[kind + "Low" + n], AT[kind + "Foot" + n]
    s = side
    solids = []
    if front:
        solids += [loft([(hip + Vector((0.02 * s, 0.35, 0.05)), .42, .50), (hip + Vector((0.1 * s, -0.15, -0.02)), .56, .66), (knee + Vector((0, 0.35, 0.05)), .50, .54),
                         (knee + Vector((0, 0, 0)), .46, .46), (knee.lerp(foot, 0.5), .42, .42), (foot + Vector((0, 0.05, -0.02)), .40, .40), (foot + Vector((0, -0.2, 0.08)), .44, .46)], 16)]
        solids.append(ball(knee + Vector((0.02 * s, 0.05, -0.22)), (.28, .30, .26)))
    else:
        solids += [ball(hip + Vector((0.12 * s, -0.25, 0.15)), (.62, .92, .98), (0.45, 0, 0)),
                   loft([(hip + Vector((0.1 * s, -0.3, 0.2)), .5, .7), (knee + Vector((0, 0.1, 0.02)), .50, .52), (knee.lerp(foot, 0.35), .40, .42),
                         (knee.lerp(foot, 0.75), .33, .34), (foot + Vector((0, 0, -0.02)), .38, .38), (foot + Vector((0, -0.2, 0.06)), .42, .44)], 16)]
        solids.append(ball(foot + Vector((0, 0.12, -0.26)), (.22, .26, .22)))
    pad = foot + Vector((0, -0.24, 0.22))
    solids.append(ball(pad, (.55, .24, .56)))
    for k in range(4):
        x = (k - 1.5) * 0.27
        solids.append(ball(foot + Vector((x, -0.20, 0.62 - 0.10 * abs(k - 1.5) ** 1.5)), (.17, .25, .30)))
    floor = bmesh.new()
    bmesh.ops.create_cube(floor, size=1.0, matrix=Matrix.Translation((foot.x, -0.5, foot.z)) @ Matrix.Diagonal((4, 1, 4, 1)))
    skin = melt(solids, 0.052, 3, 620, [floor])

    def paint(p):
        # The glaze runs down the leg and stops short of the foot, in tongues.
        a = math.atan2(p.x - foot.x, p.z - foot.z)
        stop = 0.95 + 0.16 * math.sin(a * 3 + 1) + 0.10 * math.sin(a * 7)
        glaze = smooth(stop - 0.05, stop + 0.05, p.y)
        c = JADE if front else MOSS
        return (tuple(CLAY[i] * (1 - glaze) + c[i] * glaze for i in range(3)), glaze, PART_BODY)

    def weigh(p):
        low = 1 - smooth(knee.y - 0.30, knee.y + 0.30, p.y + (0.25 * (p.z - knee.z) if front else 0.0))
        end = 1 - smooth(foot.y - 0.06, foot.y + 0.22, p.y)
        w = {kind + n: 1 - low, kind + "Low" + n: low * (1 - end), kind + "Foot" + n: low * end}
        return {k: v for k, v in w.items() if v > 0.01}
    pour(sh, skin, paint, weigh)


HEAD_GROWN = 1.17


def grown(sh, first):
    """The head is cut small and grown round its bone, so its parts keep their fit."""
    c = AT["Head"]
    for i in range(first, len(sh.v)):
        sh.v[i] = c + (sh.v[i] - c) * HEAD_GROWN


def head(sh):
    first = len(sh.v)
    h = AT["Head"]
    o = lambda x, y, z: h + Vector((x, y, z))
    solids = [loft([(o(0, -.02, -.55), .62, .50), (o(0, .02, -.1), .88, .62, 3), (o(0, .0, .45), .90, .56, 3.2), (o(0, -.06, .95), .74, .42, 3.4),
                    (o(0, -.09, 1.45), .70, .36, 3.6), (o(0, -.10, 1.80), .62, .30, 3.2)], 20),
              ball(o(0, .20, 1.72), (.40, .24, .28)),                      # nose
              ball(o(.27, .12, 1.80), (.18, .17, .20)), ball(o(-.27, .12, 1.80), (.18, .17, .20)),
              ball(o(.50, -.26, 1.42), (.28, .24, .46)), ball(o(-.50, -.26, 1.42), (.28, .24, .46)),  # lips
              ball(o(.74, -.22, .30), (.26, .36, .46)), ball(o(-.74, -.22, .30), (.26, .36, .46))]     # cheeks
    for s in (1, -1):
        solids.append(loft([(o(.16 * s, .26, 1.20), .14, .13), (o(.46 * s, .44, 1.10), .24, .19), (o(.80 * s, .58, .78), .22, .17), (o(1.00 * s, .74, .40), .15, .12), (o(1.08 * s, .88, .12), .05, .05)], 12))
        solids.append(ball(o(.60 * s, .22, .86), (.36, .30, .30)))
        solids.append(loft([(o(.80 * s, .30, -.12), .20, .16), (o(1.06 * s, .48, -.34), .20, .12), (o(1.16 * s, .78, -.62), .07, .05)], 10))  # ears
    skin = melt(solids, 0.045, 3, 1600)

    def paint(p):
        q = p - h
        inside = q.y < -.34 and abs(q.x) < .60 and q.z > -0.1
        if inside:
            return (DARK, 0.0, PART_MOUTH)
        lip = smooth(-.16, -.26, q.y) * smooth(.8, 1.0, q.z)
        nose = smooth(1.40, 1.50, q.z) * smooth(.02, .10, q.y)
        k = max(lip, nose)
        brow = smooth(.40, .46, q.y) * smooth(.45, .6, abs(q.x))
        base = tuple(JADE[i] * (1 - brow) + STRAW[i] * brow for i in range(3))
        return (tuple(base[i] * (1 - k) + OXBLOOD[i] * k for i in range(3)), 1.0, PART_BODY)
    pour(sh, skin, paint, lambda p: {"Head": 1.0})
    for s in (1, -1):
        eye(sh, o(.62 * s, .20, 1.03), .22, Vector((.50 * s, -.10, 1)).normalized())
    teeth(sh, h, -.43, 1.66, .56, -1, {"Head": 1.0})
    grown(sh, first)


def eye(sh, at, r, look):
    n = 14
    u = look.cross(Vector((0, 1, 0))).normalized()
    v = u.cross(look)
    rows = []
    for i in range(9):
        a = math.radians(4 + i * 13)
        pupil = i < 2
        rows.append([sh.point(at + (look * math.cos(a) + (u * math.cos(k * math.tau / n) + v * math.sin(k * math.tau / n)) * math.sin(a)) * r,
                              DARK if pupil else TOOTH, 1.0, PART_BODY if pupil else PART_EYE, {"Head": 1.0}) for k in range(n)])
    sh.grid(rows, close=True, flip=True)
    sh.f.append(tuple(rows[0][::-1])[::-1])


def teeth(sh, h, y, z, wide, way, weights):
    """Broad flat teeth round the front of the mouth, one blunt long one at each corner."""
    row = [(-.52, .95), (-.54, 1.22), (-.47, 1.52), (-.25, 1.70), (0, 1.74), (.25, 1.70), (.47, 1.52), (.54, 1.22), (.52, .95)]
    for k, (x, dz) in enumerate(row):
        long = 0.30 if k in (2, 6) else 0.17
        c = h + Vector((x, y, dz - 1.66 + z))
        turn = math.atan2(x, max(0.05, dz - 0.95))
        side, out = Vector((math.cos(turn), 0, -math.sin(turn))), Vector((math.sin(turn), 0, math.cos(turn)))
        rows = []
        for q, sx, sz in ((-0.06, .125, .06), (long * .55, .12, .055), (long * .92, .095, .04), (long, .05, .02)):
            rows.append([sh.point(c + Vector((0, way * q, 0)) + side * a * sx + out * b * sz, TOOTH, 1.0, PART_BODY, weights) for a, b in ((-1, -.7), (1, -.7), (1, .4), (.6, 1), (-.6, 1), (-1, .4))])
        sh.grid(rows, close=True, flip=way > 0)
        sh.f.append(tuple(rows[-1])[::(-1 if way > 0 else 1)])


def jaw(sh):
    first = len(sh.v)
    j = AT["Head"] + (AT["Jaw"] - AT["Head"]) / HEAD_GROWN
    o = lambda x, y, z: j + Vector((x, y, z))
    solids = [loft([(o(0, -.10, -.25), .60, .20, 3), (o(0, -.16, .3), .66, .22, 3.2), (o(0, -.18, .9), .58, .20, 3.2), (o(0, -.16, 1.35), .54, .19, 3.2), (o(0, -.13, 1.56), .42, .15, 3)], 18),
              ball(o(0, -.34, 1.36), (.34, .18, .24))]
    solids += [ball(o(x, -.40 - .07 * (1 - abs(x)), z), (.17, .22, .17)) for x, z in ((.5, .25), (-.5, .25), (.46, .65), (-.46, .65), (.32, 1.0), (-.32, 1.0))]
    skin = melt(solids, 0.045, 3, 620)

    def paint(p):
        q = p - j
        if q.y > -.06 and abs(q.x) < .46 and q.z < 1.42:
            return (DARK, 0.0, PART_MOUTH)
        beard = smooth(-.30, -.40, q.y)
        return (tuple(OXBLOOD[i] * (1 - beard) + STRAW[i] * beard for i in range(3)), 1.0, PART_BODY)
    pour(sh, skin, paint, lambda p: {"Jaw": 1.0})
    teeth(sh, Vector((j.x, j.y, j.z - 0.10)), .0, 1.52, .5, 1, {"Jaw": 1.0})
    tongue = melt([loft([(o(0, .0, -.2), .28, .08), (o(0, .06, .4), .30, .08), (o(0, .05, .9), .26, .07), (o(0, .02, 1.15), .15, .05)], 12)], 0.05, 2, 160)
    pour(sh, tongue, lambda p: (OXBLOOD, 0.6, PART_MOUTH), lambda p: {"Jaw": 1.0})
    grown(sh, first)


def mane(sh):
    """Two rows of flame-shaped blades. They rest half up; the code lays them back or stands them up."""
    n_at = Vector((0, AT["Neck"].y + 0.05, 4.42))
    order = [(0, "Mane1"), (52, "Mane2"), (-52, "Mane3"), (104, "Mane4"), (-104, "Mane5")]
    for turn, bone in order:
        for k in (-1, 0, 1):
            for row in (0, 1):
                a = math.radians(turn + k * 17 + (8 if row else 0))
                out = Vector((math.sin(a), math.cos(a), 0))
                low = abs(turn + k * 17) / 121
                root = n_at + Vector((out.x * 0.86, out.y * 0.74, 0.14 - 0.30 * row))
                long = (1.95 if row == 0 else 2.45) * (1 - 0.34 * low) * (1.0 if k == 0 else 0.86)
                blade(sh, root, out, long, 0.34 if row == 0 else 0.40, (STRAW if row == 0 else OXBLOOD), bone, k)


def blade(sh, root, out, long, wide, colour, bone, lean):
    back = Vector((0, 0, -1))
    side = out.cross(back).normalized()
    rows = []
    for i in range(7):
        u = i / 6
        # Rises off the neck, sweeps back, and its tip turns up again.
        way = out * (0.25 + long * (0.75 * u)) + back * (long * (0.18 * u + 0.36 * math.sin(u * math.pi) * 0.75)) + side * (0.10 * lean * u + 0.10 * math.sin(u * math.pi * 1.6))
        w = wide * (math.sin((0.22 + 0.78 * (1 - u)) * math.pi * 0.78 + 0.0) ** 1.0) * (1 - u) ** 0.42 if u < 1 else 0.0
        w = max(w, 0.012)
        thick = max(0.10 * (1 - u) ** 0.6, 0.012)
        c = root - out * 0.30 + way
        nrm = (back * 0.8 + out * -0.3).normalized()
        rows.append([sh.point(c + side * (a * w) + nrm * (b * thick), colour if u > 0.18 else JADE, 1.0, PART_BODY, {bone: 1.0}) for a, b in ((-1, 0), (0, -1.25), (1, 0), (0, 1.0))])
    sh.grid(rows, close=True, flip=True)
    sh.f.append(tuple(rows[-1]))


def tail(sh):
    widths = [(1.10, -1.05), (0.88, -0.86), (0.68, -0.68), (0.50, -0.50)]
    for k, (wide, low) in enumerate(widths):
        band(sh, "Tail%d" % (k + 1), 0.76 - 0.03 * k, wide, low, JADE if k % 2 else MOSS, 0.24 - 0.02 * k, 6, -0.02, 0.9)
    t = AT["Tail5"]
    solids = [loft([(t + Vector((0, .10, .45)), .30, .28), (t + Vector((0, .10, .1)), .36, .34), (t + Vector((0, .14, -.25)), .24, .24)], 14)]
    skin = melt(solids, 0.05, 2, 260)
    pour(sh, skin, lambda p: (JADE, 1.0, PART_BODY), lambda p: {"Tail5": 1.0})
    for turn, long in ((0, 1.15), (70, .8), (-70, .8), (140, .7), (-140, .7)):  # a flame at the end
        a = math.radians(turn)
        root = t + Vector((math.sin(a) * .10, .12 + math.cos(a) * .10, -.12))
        out = (Vector((math.sin(a), math.cos(a), 0)) * 0.55 + Vector((0, 0, -1))).normalized()
        rows = []
        side = Vector((math.cos(a), -math.sin(a), 0))
        nrm = side.cross(out)
        for i in range(8):
            u = i / 7
            c = root + out * long * u + Vector((0, 0.30 * long * math.sin(u * 2.6) * u, 0))
            w = max(0.26 * math.sin((0.2 + 0.8 * (1 - u)) * math.pi * 0.8) * (1 - u) ** 0.4 if u < 1 else 0, 0.01)
            rows.append([sh.point(c + side * p * w + nrm * q * max(0.10 * (1 - u), 0.01), STRAW if turn == 0 else OXBLOOD, 1.0, PART_BODY, {"Tail5": 1.0}) for p, q in ((-1, 0), (-.5, -.8), (.5, -.8), (1, 0), (.5, .8), (-.5, .8))])
        sh.grid(rows, close=True)


def flue(sh):
    """The short chimney on the back: a round tile stood on end, with a lid that lifts."""
    f = AT["Flue"]
    n = 16
    rows = []
    for r, y in ((.50, -.35), (.50, .10), (.42, .18), (.40, .70), (.40, 1.00), (.52, 1.06), (.52, 1.22), (.44, 1.28), (.34, 1.26), (.32, 1.0), (.30, .4)):
        rows.append([sh.point(f + Vector((math.cos(k * math.tau / n) * r, y, math.sin(k * math.tau / n) * r)), STRAW if y > 1.02 else OXBLOOD, 1.0 if r > .33 else 0.0, PART_BODY if r > .33 else PART_MOUTH, {"Flue": 1.0}) for k in range(n)])
    sh.grid(rows, close=True, flip=True)
    sh.f.append(tuple(rows[-1]))


def lid():
    sh = Shape()
    f = AT["Flue"] + Vector((0, 1.30, 0))
    n = 16
    rows = []
    for r, y in ((.02, -.04), (.40, -.04), (.56, -.02), (.58, .05), (.48, .12), (.28, .22), (.12, .26), (.13, .34), (.09, .42), (.02, .44)):
        rows.append([sh.point(f + Vector((math.cos(k * math.tau / n) * r, y, math.sin(k * math.tau / n) * r)), COBALT if r > .2 else STRAW, 1.0, PART_BODY, {"Flue": 1.0}) for k in range(n)])
    sh.grid(rows, close=True, flip=True)
    return sh


# --- the shields' sizes ------------------------------------------------------------------------
CHEST_W = lambda s: 1.98 - 0.42 * smooth(0.3, 1.3, s)
CHEST_L = lambda s: -1.20 + 0.10 * smooth(0.2, 1.2, s)
HIP_W = lambda s: 1.98 - 0.70 * smooth(0.2, -1.3, s)
HIP_L = lambda s: -1.22
HEAD_W = lambda s: 0.92 - 0.24 * smooth(0.1, 1.0, s)
HEAD_L = lambda s: -0.10


def build():
    sh = Shape()
    sleeve(sh)
    for bone, colour in (("S1", JADE), ("S2", MOSS), ("S3", JADE), ("S4", MOSS), ("S5", JADE)):
        band(sh, bone, 0.86, 1.92 if bone != "S3" else 1.95, -1.22, colour)
    shell(sh, "Chest", -0.88, 1.24, CHEST_W, CHEST_L, JADE, lambda s, t: abs(t) < 0.66 and s < 0.76, (1.0,), 0.25)
    shell(sh, "Hips", -1.10, 0.88, HIP_W, HIP_L, JADE, lambda s, t: abs(t) > 0.17, (), 0.55)
    band(sh, "Neck", 1.0, 1.16, -0.80, JADE, 0.27, 6, 0.52)
    tail(sh)
    for front in (True, False):
        for side in (1, -1):
            leg(sh, front, side)
    head(sh)
    jaw(sh)
    mane(sh)
    flue(sh)
    plates = {
        "PlateBack": slab("Chest", -0.80, 0.70, -0.62, 0.62, CHEST_W, CHEST_L, COBALT, 0.05, 0.13, 0.40, 0.25),
        "PlateLeft": slab("Hips", -1.02, 0.80, 0.15, 1.0, HIP_W, HIP_L, COBALT, 0.13, 0.13, 0.40, 0.55),
        "PlateRight": slab("Hips", -1.02, 0.80, -0.15, -1.0, HIP_W, HIP_L, COBALT, 0.13, 0.13, 0.40, 0.55),
        "PlateBrow": slab("Head", -0.42, 0.92, -0.50, 0.50, HEAD_W, HEAD_L, COBALT, 0.0, 0.12, 0.22),
        "FlueLid": lid(),
    }
    grown(plates["PlateBrow"], 0)
    return sh, plates


def blender(p):
    return Vector((p.x, -p.z, p.y))


def to_mesh(name, sh, origin=Vector((0, 0, 0))):
    me = bpy.data.meshes.new(name)
    me.from_pydata([blender(v - origin) for v in sh.v], [], sh.f)
    col = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    for i, c in enumerate(sh.c):
        col.data[i].color = c
    me.color_attributes.active_color = col
    uv, uv2 = me.uv_layers.new(name="UVMap"), me.uv_layers.new(name="UV2")
    for loop in me.loops:
        v = sh.v[loop.vertex_index]
        uv.data[loop.index].uv = (v.x, 1.0 - v.y)
        uv2.data[loop.index].uv = (v.z, 1.0 - sh.p[loop.vertex_index])
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    loose = [f for f in bm.faces if f.calc_area() < 1e-9]
    bmesh.ops.delete(bm, geom=loose, context="FACES")
    # Every closed piece looks outwards.
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    me.set_sharp_from_angle(angle=math.radians(52))
    mat = bpy.data.materials.get("Glaze") or bpy.data.materials.new("Glaze")
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(HERE, "../../../assets/models/world_four"))
    args = ap.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.threads_mode, bpy.context.scene.render.threads = "FIXED", 2
    sh, plates = build()
    root = bpy.data.objects.new("GlazeWarden", None)
    bpy.context.scene.collection.objects.link(root)
    arm = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig"))
    bpy.context.scene.collection.objects.link(arm)
    arm.parent = root
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    made = {}
    for name, parent, *_ in BONES:
        b = arm.data.edit_bones.new(name)
        b.head = blender(AT[name])
        b.tail = b.head + Vector((0, 0, 0.4))
        b.align_roll(Vector((0, -1, 0)))
        if parent:
            b.parent = made[parent]
        made[name] = b
    bpy.ops.object.mode_set(mode="OBJECT")
    body = to_mesh("Body", sh)
    for name, *_ in BONES:
        body.vertex_groups.new(name=name)
    for i, w in enumerate(sh.w):
        total = sum(w.values())
        for bone, k in w.items():
            body.vertex_groups[bone].add([i], k / total, "REPLACE")
    body.parent = arm
    m = body.modifiers.new("Rig", "ARMATURE")
    m.object = arm
    tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
    for name, plate in plates.items():
        mid = sum(plate.v, Vector()) / len(plate.v)
        if name == "FlueLid":
            mid = AT["Flue"] + Vector((0, 1.28, -0.5))  # its hinge, behind
        ob = to_mesh(name, plate, mid)
        ob.location = blender(mid)
        ob.parent = root
        tris += sum(len(p.vertices) - 2 for p in ob.data.polygons)
    print("TRIS", tris, "VERTS", len(sh.v) + sum(len(p.v) for p in plates.values()))
    path = os.path.join(args.out, "w4_warden_glaze.glb")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    for o in bpy.context.scene.objects:
        o.select_set(o.name in ("GlazeWarden", "Rig", "Body") or o.name in plates)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=False, export_yup=True,
                              export_try_sparse_sk=False, export_materials="EXPORT", export_vertex_color="ACTIVE",
                              export_extras=False, export_animations=False, export_cameras=False, export_lights=False)
    common.canonical_indices(path)
    print("EXPORTED", path, os.path.getsize(path))


if __name__ == "__main__":
    main()
