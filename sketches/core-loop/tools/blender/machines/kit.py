"""What every crew machine is built from.

A machine is a tree of rigid parts. Each part turns about its own pivot, so a pose is a short list
of moves and turns, and a breakup is the same parts let go. Blender axes: +Y is the way the machine
faces, +Z is up, metres, feet at z 0.

A vertex says what it is made of, never what colour it is:
  UV1      metres along the face, so a scan lies on it at its real size
  UV2      x = row in MATERIALS, and across the row how near the ground; y = row in PAINTS
  Color R  edge exposure: 1 where hands, loads and stones reach, 0 in the middle of a plate
        G  open sky: 1 in the open, 0 in a corner
        B  grease and oil
        A  always 1
On a "number" face Color R and G run from 0 to 1 across the two digits instead.
The glass of the warning lamp is a surface of its own, lamp_glass. Petrol is the Fleet's paint: it lies
over the crew's old cream, and the game can chip it off.
"""
import json
import math
import os
import random

import bmesh
import bpy
from mathutils import Euler, Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import tessellate_polygon

HERE = os.path.dirname(os.path.abspath(__file__))
SKETCH = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
MATERIALS = ["painted", "steel", "cast", "rust", "rubber", "canvas", "timber", "brass", "glass", "rope", "enamel", "number", "stone", "silver", "linen", "granite"]
PAINTS = ["petrol", "red_lead", "graphite", "cream", "ochre", "slate", "indigo"]
POSES = ["rest", "notice", "windup", "strike", "spent", "work", "off", "crouch", "stumble", "wave", "brace", "hang", "gather", "release", "lean", "hop", "open", "dragged", "charge", "rush", "hurl", "hurled", "haul", "hauling"]
# Dust reaches this high, in metres.
LOW = 1.3
# Close-up only.
FINE = 1
# The far mesh is the same recipe with fewer sides and no rolled edges.
COARSE = False


def mat4(loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
    return Matrix.LocRotScale(Vector(loc), Euler([math.radians(a) for a in rot]), Vector(scale))


def frame(a, b, up=(0, 0, 1)):
    """Matrix whose Z runs from a to b, centred between them, X square to up."""
    a, b, up = Vector(a), Vector(b), Vector(up)
    z = (b - a).normalized()
    if abs(z.dot(up.normalized())) > 0.98:
        up = Vector((0, 1, 0)) if abs(z.y) < 0.9 else Vector((1, 0, 0))
    x = up.cross(z).normalized()
    y = z.cross(x)
    m = Matrix((x, y, z)).transposed().to_4x4()
    m.translation = (a + b) / 2
    return m, (b - a).length


class Part:
    def __init__(self, machine, name, pivot, parent):
        self.machine, self.name, self.pivot, self.parent = machine, name, Vector(pivot), parent
        self.verts, self.normals, self.uvs, self.wear, self.kind, self.heart, self.spots = [], [], [], [], [], [], []
        self.tris = []
        self.stack = [Matrix.Identity(4)]
        self.level = 0
        self.lens = False
        self.spot = None

    # -- placing -------------------------------------------------------------------------------
    def at(self, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
        return _Pushed(self, mat4(loc, rot, scale))

    def on(self, matrix):
        return _Pushed(self, matrix)

    def detail(self):
        """What is built inside is seen from up close only."""
        return _Detail(self)

    # -- raw -----------------------------------------------------------------------------------
    def face(self, points, mat, paint=0, wear=None, normals=None, uv=None):
        """One flat convex face. Points in order, counter-clockwise seen from outside."""
        m = self.stack[-1]
        pts = [m @ Vector(p) for p in points]
        flip = m.determinant() < 0
        n = Vector((0, 0, 0))
        for i in range(len(pts)):
            a, b = pts[i], pts[(i + 1) % len(pts)]
            n += Vector(((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y)))
        if n.length < 1e-12:
            return
        n.normalize()
        if flip:
            n = -n
        nm = m.to_3x3().inverted().transposed()
        ns = [(nm @ Vector(v)).normalized() for v in normals] if normals else [n] * len(pts)
        if uv is None:
            axis = max(range(3), key=lambda i: abs(n[i]))
            u, v = [(1, 2), (0, 2), (0, 1)][axis]
            shift = (self.pivot.x * 0.37 + axis * 0.31, self.pivot.y * 0.53)
            uv = [(p[u] + shift[0], p[v] + shift[1]) for p in pts]
        base = len(self.verts)
        self.verts += pts
        self.heart += [sum(pts, Vector()) / len(pts)] * len(pts)
        self.normals += ns
        self.uvs += uv
        self.wear += wear if wear is not None else [0.0] * len(pts)
        self.spots += self.spot or [None] * len(pts)
        self.kind += [(MATERIALS.index(mat), PAINTS.index(paint) if isinstance(paint, str) else paint, self.lens)] * len(pts)
        for i in range(1, len(pts) - 1):
            t = (base, base + i, base + i + 1)
            self.tris.append((t if not flip else (t[0], t[2], t[1]), self.level))

    def _skirt(self, ring, centre_normal, mat, paint, inset):
        """A flat cap whose rim is worn and whose middle is not."""
        c = sum((Vector(p) for p in ring), Vector()) / len(ring)
        inner = []
        for p in ring:
            d = Vector(p) - c
            k = max(0.0, 1.0 - inset / max(d.length, 1e-6))
            inner.append(c + d * max(k, 0.25))
        nn = [centre_normal] * 4
        for i in range(len(ring)):
            j = (i + 1) % len(ring)
            self.face([ring[i], ring[j], inner[j], inner[i]], mat, paint, [0.8, 0.8, 0.0, 0.0], nn)
        self.face(inner, mat, paint, [0.0] * len(inner), [centre_normal] * len(inner))

    # -- shapes --------------------------------------------------------------------------------
    def box(self, size, loc=(0, 0, 0), rot=(0, 0, 0), mat="painted", paint=0, ch=0.025, inset=0.05):
        """A plate or block with a rolled edge."""
        with self.at(loc, rot):
            h = [s / 2 for s in size]
            c = 0.0 if COARSE else min(ch, min(h) * 0.6)
            for axis in range(3):
                u, v = (axis + 1) % 3, (axis + 2) % 3
                for s in (-1, 1):
                    n = [0, 0, 0]
                    n[axis] = s
                    ring = []
                    for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                        p = [0, 0, 0]
                        p[axis], p[u], p[v] = s * h[axis], a * (h[u] - c), b * (h[v] - c)
                        ring.append(p)
                    if s < 0:
                        ring.reverse()
                    if COARSE:
                        self.face(ring, mat, paint, [0.35] * 4)
                    elif min(h[u], h[v]) > inset * 1.6:
                        self._skirt(ring, Vector(n), mat, paint, inset)
                    else:
                        self.face(ring, mat, paint, [0.7] * 4)
                if COARSE:
                    continue
                # The four long chamfers along this axis.
                for a, b in ((1, 1), (-1, 1), (-1, -1), (1, -1)):
                    pts, nrm = [], []
                    for t, first in ((-1, True), (1, True), (1, False), (-1, False)):
                        p, q = [0, 0, 0], [0, 0, 0]
                        p[axis] = t * (h[axis] - c)
                        if first:
                            p[u], p[v] = a * h[u], b * (h[v] - c)
                            q[u] = a
                        else:
                            p[u], p[v] = a * (h[u] - c), b * h[v]
                            q[v] = b
                        pts.append(p)
                        nrm.append(q)
                    if a * b > 0:
                        pts.reverse()
                        nrm.reverse()
                    self.face(pts, mat, paint, [1.0] * 4, nrm)
            for sx in () if COARSE else (-1, 1):
                for sy in (-1, 1):
                    for sz in (-1, 1):
                        pts = [(sx * h[0], sy * (h[1] - c), sz * (h[2] - c)),
                               (sx * (h[0] - c), sy * h[1], sz * (h[2] - c)),
                               (sx * (h[0] - c), sy * (h[1] - c), sz * h[2])]
                        nrm = [(sx, 0, 0), (0, sy, 0), (0, 0, sz)]
                        if sx * sy * sz < 0:
                            pts.reverse()
                            nrm.reverse()
                        self.face(pts, mat, paint, [1.0] * 3, nrm)

    def beam(self, a, b, w, h=None, mat="painted", paint=0, ch=0.02, up=(0, 0, 1)):
        m, length = frame(a, b, up)
        with self.on(m):
            self.box((w, h or w, length), mat=mat, paint=paint, ch=ch, inset=0.04)

    def plate(self, outline, depth, matrix=None, mat="painted", paint=0, ch=0.02, holes=(), edge=0.05):
        """A cut plate: outline in the local XY plane, thickness along Z, rolled rim, open holes."""
        with self.on(matrix if matrix is not None else Matrix.Identity(4)):
            loops = [_wind(outline, True)] + [_wind(h, False) for h in holes]
            c = min(ch, depth * 0.4)
            if COARSE:
                ring, t = loops[0], depth / 2
                for z in (-1, 1):
                    for tri in tessellate_polygon([[Vector((*p, 0)) for p in ring]]):
                        tri = [(*ring[i], z * t) for i in tri]
                        area = (tri[1][0] - tri[0][0]) * (tri[2][1] - tri[0][1]) - (tri[2][0] - tri[0][0]) * (tri[1][1] - tri[0][1])
                        self.face(tri if area * z > 0 else tri[::-1], mat, paint, [0.25] * 3)
                for i in range(len(ring)):
                    p, q = ring[i], ring[(i + 1) % len(ring)]
                    self.face([(*p, -t), (*q, -t), (*q, t), (*p, t)], mat, paint, [0.6] * 4)
                return
            for z in (-1, 1):
                n = Vector((0, 0, z))
                flat = []
                for loop in loops:
                    flat.append(_offset(loop, c))
                inner = [_offset(loop, c + edge) for loop in loops]
                worn = []
                for loop, deep in zip(flat, inner):
                    for i in range(len(loop)):
                        j = (i + 1) % len(loop)
                        q = [(*loop[i], z * depth / 2), (*loop[j], z * depth / 2), (*deep[j], z * depth / 2), (*deep[i], z * depth / 2)]
                        if z < 0:
                            q.reverse()
                            worn = [0.0, 0.0, 0.9, 0.9]
                        else:
                            worn = [0.9, 0.9, 0.0, 0.0]
                        self.face(q, mat, paint, worn, [n] * 4)
                pts = [Vector((*p, 0)) for loop in inner for p in loop]
                for t in tessellate_polygon([[Vector((*p, 0)) for p in loop] for loop in inner]):
                    tri = [(pts[i].x, pts[i].y, z * depth / 2) for i in t]
                    area = (tri[1][0] - tri[0][0]) * (tri[2][1] - tri[0][1]) - (tri[2][0] - tri[0][0]) * (tri[1][1] - tri[0][1])
                    if area * z < 0:
                        tri.reverse()
                    self.face(tri, mat, paint, [0.0] * 3, [n] * 3)
                for loop, lip in zip(loops, flat):
                    for i in range(len(loop)):
                        j = (i + 1) % len(loop)
                        side = _side(loop, i)
                        zz = z * (depth / 2 - c)
                        q = [(*loop[i], zz), (*loop[j], zz), (*lip[j], z * depth / 2), (*lip[i], z * depth / 2)]
                        nn = [side, side, n, n]
                        if z < 0:
                            q.reverse()
                            nn = [n, n, side, side]
                        self.face(q, mat, paint, [1.0] * 4, nn)
            for loop in loops:
                for i in range(len(loop)):
                    j = (i + 1) % len(loop)
                    t = depth / 2 - c
                    side = [_side(loop, i)] * 4
                    if t < edge * 2.5:
                        self.face([(*loop[i], -t), (*loop[j], -t), (*loop[j], t), (*loop[i], t)], mat, paint, [0.8] * 4, side)
                        continue
                    # A thick block: its wall is a face like any other, worn at the rims.
                    k = t - edge
                    self.face([(*loop[i], -t), (*loop[j], -t), (*loop[j], -k), (*loop[i], -k)], mat, paint, [0.9, 0.9, 0.0, 0.0], side)
                    self.face([(*loop[i], -k), (*loop[j], -k), (*loop[j], k), (*loop[i], k)], mat, paint, [0.0] * 4, side)
                    self.face([(*loop[i], k), (*loop[j], k), (*loop[j], t), (*loop[i], t)], mat, paint, [0.0, 0.0, 0.9, 0.9], side)

    def lathe(self, profile, a, b=None, segs=20, mat="steel", paint=0, smooth=35.0, arc=360.0, start=0.0, wear=None):
        """Turned work. profile = [(along, radius)] in metres from a towards b."""
        a = Vector(a)
        b = Vector(b) if b is not None else a + Vector((0, 0, 1))
        if COARSE:
            profile, segs = _plain(profile, 0.03), max(5, round(segs * 0.4))
            wear = 0.3 if wear is None else wear
        m, _ = frame(a, b)
        m.translation = a
        with self.on(m):
            n = len(profile)
            dirs = []
            for i in range(n - 1):
                d = Vector((profile[i + 1][0] - profile[i][0], profile[i + 1][1] - profile[i][1]))
                dirs.append(d.normalized() if d.length > 1e-9 else Vector((1, 0)))
            limit = math.cos(math.radians(smooth))
            run = 0.0
            for i in range(n - 1):
                (t0, r0), (t1, r1) = profile[i], profile[i + 1]
                d = dirs[i]
                n0 = n1 = Vector((-d.y, d.x))
                w0 = w1 = 0.0
                if i > 0:
                    turn = dirs[i - 1].x * d.y - dirs[i - 1].y * d.x
                    if dirs[i - 1].dot(d) > limit:
                        n0 = (n0 + Vector((-dirs[i - 1].y, dirs[i - 1].x))).normalized()
                    elif turn < 0:
                        w0 = 1.0
                if i < n - 2:
                    turn = d.x * dirs[i + 1].y - d.y * dirs[i + 1].x
                    if dirs[i + 1].dot(d) > limit:
                        n1 = (n1 + Vector((-dirs[i + 1].y, dirs[i + 1].x))).normalized()
                    elif turn < 0:
                        w1 = 1.0
                length = math.hypot(t1 - t0, r1 - r0)
                if wear is not None:
                    w0 = w1 = wear
                stops = [(0.0, w0)]
                if length > 0.16 and wear is None:
                    if w0:
                        stops.append((0.05 / length, 0.0))
                    if w1:
                        stops.append((1.0 - 0.05 / length, 0.0))
                stops.append((1.0, w1))
                around = max(r0, r1)
                for (k0, e0), (k1, e1) in zip(stops, stops[1:]):
                    ta, ra, tb, rb = t0 + (t1 - t0) * k0, r0 + (r1 - r0) * k0, t0 + (t1 - t0) * k1, r0 + (r1 - r0) * k1
                    na, nb = n0.lerp(n1, k0), n0.lerp(n1, k1)
                    for s in range(segs):
                        g0 = math.radians(start + arc * s / segs)
                        g1 = math.radians(start + arc * (s + 1) / segs)
                        c0, s0, c1, s1 = math.cos(g0), math.sin(g0), math.cos(g1), math.sin(g1)
                        pts = [(ra * c0, ra * s0, ta), (ra * c1, ra * s1, ta), (rb * c1, rb * s1, tb), (rb * c0, rb * s0, tb)]
                        nrm = [(na.y * c0, na.y * s0, na.x), (na.y * c1, na.y * s1, na.x), (nb.y * c1, nb.y * s1, nb.x), (nb.y * c0, nb.y * s0, nb.x)]
                        uv = [(g0 * around, run + length * k0), (g1 * around, run + length * k0), (g1 * around, run + length * k1), (g0 * around, run + length * k1)]
                        w = [e0, e0, e1, e1]
                        if ra < 1e-5:
                            pts, nrm, uv, w = pts[1:], nrm[1:], uv[1:], w[1:]
                        elif rb < 1e-5:
                            pts, nrm, uv, w = pts[:3], nrm[:3], uv[:3], w[:3]
                        self.face(pts, mat, paint, w, nrm, uv)
                run += length

    def rod(self, a, b, r, segs=10, mat="steel", paint=0, r2=None, ch=0.012):
        length = (Vector(b) - Vector(a)).length
        r2 = r if r2 is None else r2
        c = min(ch, r * 0.4, r2 * 0.4)
        self.lathe([(0, 0), (0, r - c), (c, r), (length - c, r2), (length, r2 - c), (length, 0)], a, b, segs, mat, paint)

    def disc(self, centre, axis, r, depth, segs=24, mat="cast", paint=0, bore=0.0, ch=0.02):
        c, d = Vector(centre), Vector(axis).normalized()
        a = c - d * depth / 2
        if bore:
            prof = [(0, bore), (0, r - ch), (ch, r), (depth - ch, r), (depth, r - ch), (depth, bore), (0, bore)]
        else:
            prof = [(0, 0), (0, r - ch), (ch, r), (depth - ch, r), (depth, r - ch), (depth, 0)]
        self.lathe(prof, a, a + d, segs, mat, paint)

    def tube(self, points, r, segs=8, mat="steel", paint=0, steps=1, caps=True, wear=0.15, close=False):
        """A bent pipe, hose or rope through points; steps > 1 rounds the corners. r may be one radius for each point."""
        pts = [Vector(p) for p in points]
        if COARSE:
            segs, steps = 4, (steps + 1) // 3
            if not isinstance(r, (list, tuple)) and r < 0.03:
                return
        if steps > 1:
            pts = _curve(pts, steps, close)
        n = len(pts)
        thick = list(r) if isinstance(r, (list, tuple)) else [r] * n
        tangents = []
        for i in range(n):
            if close:
                tangents.append((pts[(i + 1) % n] - pts[i - 1]).normalized())
            else:
                tangents.append((pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized())
        ref = Vector((0, 0, 1)) if abs(tangents[0].z) < 0.9 else Vector((1, 0, 0))
        side = tangents[0].cross(ref).normalized()
        rings, run = [], 0.0
        for i in range(n):
            t = tangents[i]
            side = (side - t * side.dot(t)).normalized()
            up = t.cross(side)
            if i:
                run += (pts[i] - pts[i - 1]).length
            row = []
            for s in range(segs + 1):
                g = math.tau * s / segs
                d = side * math.cos(g) + up * math.sin(g)
                row.append((pts[i] + d * thick[i], d, (g * thick[i], run)))
            rings.append(row)
        pairs = list(zip(rings, rings[1:]))
        if close:
            pairs.append((rings[-1], rings[0]))
        for ra, rb in pairs:
            for s in range(segs):
                q = [ra[s], ra[s + 1], rb[s + 1], rb[s]]
                self.face([p[0] for p in q], mat, paint, [wear] * 4, [p[1] for p in q], [p[2] for p in q])
        if caps and not close:
            self.face([p[0] for p in reversed(rings[0][:-1])], mat, paint, [0.6] * segs)
            self.face([p[0] for p in rings[-1][:-1]], mat, paint, [0.6] * segs)

    def spring(self, a, b, r, wire, turns, segs=5, per=10, mat="steel", paint=0):
        if COARSE:
            self.rod(a, b, r * 0.8, 5, mat, paint)
            return
        m, length = frame(a, b)
        m.translation = Vector(a)
        pts = []
        for i in range(int(turns * per) + 1):
            g = math.tau * i / per
            pts.append(m @ Vector((r * math.cos(g), r * math.sin(g), length * i / (turns * per))))
        self.tube(pts, wire, segs, mat, paint)

    def rivets(self, points, normal, r=0.022, mat="painted", paint=0, segs=6):
        n = Vector(normal).normalized()
        with self.detail():
            for p in points:
                self.lathe([(-0.002, r), (r * 0.45, r * 0.8), (r * 0.75, 0)], p, Vector(p) + n, segs, mat, paint, wear=0.85)

    def nut(self, p, normal, r=0.04, h=0.035, mat="steel"):
        n = Vector(normal).normalized()
        with self.detail():
            self.lathe([(0, r), (h * 0.8, r), (h, r * 0.8), (h, 0)], p, Vector(p) + n, 6, mat, smooth=1)

    def spoked(self, centre, axis, r, width, spokes=6, mat="cast", paint=0, hub=0.12, tyre=None, segs=24, rim=0.09):
        """A cast wheel: rim, spokes, hub, and a rubber or steel tyre."""
        c, d = Vector(centre), Vector(axis).normalized()
        a = c - d * width / 2
        ri = r - rim
        self.lathe([(0, ri), (0, r - 0.015), (0.015, r), (width - 0.015, r), (width, r - 0.015), (width, ri), (0, ri)], a, a + d, segs, tyre or mat, paint)
        self.rod(c - d * width * 0.65, c + d * width * 0.65, hub, 12, mat, paint)
        m, _ = frame(a, a + d)
        m.translation = c
        for i in range(spokes):
            g = math.tau * i / spokes
            u = m.to_3x3() @ Vector((math.cos(g), math.sin(g), 0))
            self.beam(c + u * hub * 0.8, c + u * (ri + 0.01), min(0.11, r * 0.22), width * 0.4, mat, paint, 0.012, up=d)

    def stone(self, centre, r, seed):
        """A broken stone out of this ground."""
        roll = random.Random(seed)
        bm = bmesh.new()
        for _ in range(9 if COARSE else 15):
            v = Vector((roll.gauss(0, 1), roll.gauss(0, 1), roll.gauss(0, 1))).normalized()
            bm.verts.new(Vector(centre) + Vector((v.x * 1.15, v.y, v.z * 0.85)) * r * roll.uniform(0.85, 1.05))
        bmesh.ops.convex_hull(bm, input=bm.verts)
        bm.normal_update()
        middle = sum((v.co for v in bm.verts), Vector()) / len(bm.verts)
        for f in bm.faces:
            ring = [v.co.copy() for v in f.verts]
            if f.normal.dot(f.calc_center_median() - middle) < 0:
                ring.reverse()
            self.face(ring, "stone", 0, [0.5] * len(ring))
        bm.free()

    def number(self, centre, normal, height, up=(0, 0, 1)):
        """The crew number, two digits. The Fleet wrote it in cream on its own paint, over the old plate."""
        c, n, u = Vector(centre), Vector(normal).normalized(), Vector(up)
        side = u.cross(n).normalized()
        u = n.cross(side)
        w, h = side * height * 0.62, u * height * 0.5
        pts = [c - w - h, c + w - h, c + w + h, c - w + h]
        self.spot = [(0, 0), (1, 0), (1, 1), (0, 1)]
        self.face(pts, "number", "petrol", [0.0] * 4, [n] * 4)
        self.spot = None

    def grease(self, centre, r):
        self.machine.greased.append((self.name, Vector(centre), r))


class _Pushed:
    def __init__(self, part, m):
        self.part, self.m = part, m

    def __enter__(self):
        self.part.stack.append(self.part.stack[-1] @ self.m)

    def __exit__(self, *_):
        self.part.stack.pop()


class _Detail:
    def __init__(self, part):
        self.part = part

    def __enter__(self):
        self.was = self.part.level
        self.part.level = FINE

    def __exit__(self, *_):
        self.part.level = self.was


def _plain(profile, slack):
    """The same outline without its small steps."""
    if len(profile) < 3:
        return profile
    a, b = Vector(profile[0]), Vector(profile[-1])
    d = b - a
    far, at = 0.0, 0
    for i in range(1, len(profile) - 1):
        p = Vector(profile[i]) - a
        off = abs(p.x * d.y - p.y * d.x) / d.length if d.length > 1e-6 else p.length
        if off > far:
            far, at = off, i
    if far < slack:
        return [profile[0], profile[-1]]
    return _plain(profile[:at + 1], slack)[:-1] + _plain(profile[at:], slack)


def _wind(loop, ccw):
    area = sum(loop[i][0] * loop[(i + 1) % len(loop)][1] - loop[(i + 1) % len(loop)][0] * loop[i][1] for i in range(len(loop)))
    return list(loop) if (area > 0) == ccw else list(reversed(loop))


def _side(loop, i):
    a, b = loop[i], loop[(i + 1) % len(loop)]
    return Vector((b[1] - a[1], a[0] - b[0], 0)).normalized()


def _offset(loop, d):
    """The loop moved into the solid by d."""
    out = []
    for i in range(len(loop)):
        n0, n1 = _side(loop, i - 1), _side(loop, i)
        k = max(0.35, 1.0 + n0.dot(n1))
        out.append((loop[i][0] - (n0.x + n1.x) * d / k, loop[i][1] - (n0.y + n1.y) * d / k))
    return out


def _curve(pts, steps, close=False):
    n = len(pts)
    out = []
    for i in range(n if close else n - 1):
        p0 = pts[i - 1] if close or i > 0 else pts[0] * 2 - pts[1]
        p1, p2 = pts[i], pts[(i + 1) % n]
        p3 = pts[(i + 2) % n] if close or i < n - 2 else pts[-1] * 2 - pts[-2]
        for s in range(steps):
            t = s / steps
            out.append(0.5 * ((2 * p1) + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    if not close:
        out.append(pts[-1])
    return out


def circle(r, segs=24, centre=(0, 0), start=0.0):
    return [(centre[0] + r * math.cos(math.radians(start) + math.tau * i / segs), centre[1] + r * math.sin(math.radians(start) + math.tau * i / segs)) for i in range(segs)]


class Machine:
    def __init__(self, kind):
        self.kind = kind
        self.parts, self.poses, self.greased, self.sockets, self.rolls = {}, {}, [], {}, {}
        # The part that holds what it throws. Empty once it has thrown.
        self.load = ""
        # Pieces that come off, biggest first: name, part, weight. The rest of the parts go with their parent.
        # rolling and tools are names of pieces: the round ones, and the ones it hits with.
        self.rolling, self.tools = (), ()
        self.breaks = []
        self.look = []
        # The part that stands on springs, if it has one.
        self.sprung = ""
        # How far it rocks on them, and how many seconds it stays spent after a blow.
        self.sway, self.spent = 1.0, 0.6
        # Where an elite wears its crest, and the iron that carries it there.
        self.seat, self.bracket = None, None

    def part(self, name, pivot=(0, 0, 0), parent=None):
        self.parts[name] = Part(self, name, pivot, parent)
        return self.parts[name]

    def pose(self, name, **moves):
        """moves: part = ((x, y, z) metres, (x, y, z) degrees), both in the parent's axes."""
        assert name in POSES, name
        self.poses[name] = moves

    def socket(self, name, loc, part, aim=(0, 1, 0)):
        """An empty node in the game. Its -Z looks along aim."""
        self.sockets[name] = (part, Vector(loc), Vector(aim).normalized())

    def crest(self, part, loc, struts=()):
        """Where the crest of an elite stands: its foot plate comes down on loc and goes where part goes.
        struts: the way each iron goes from the machine up to the plate. Without any the crest is bolted straight onto the machine."""
        loc = Vector(loc)
        self.seat = (part, loc)
        if not struts:
            return
        p = self.bracket = Part(self, self.kind, loc, None)
        p.box((0.50, 0.56, 0.05), loc - Vector((0, 0, 0.025)), mat="steel", ch=0.012)
        for x in (-0.20, 0.20):
            p.rod(loc + Vector((x, -0.27, -0.06)), loc + Vector((x, 0.27, -0.06)), 0.03, 6, "cast")
        for way in struts:
            way = [Vector(v) for v in way]
            p.tube(way, 0.042, 8, "cast")
            first = (way[1] - way[0]).normalized()
            p.disc(way[0] + first * 0.03, first, 0.095, 0.07, 10, "steel")
            for bend in way[1:-1]:
                p.disc(bend, (way[-1] - way[0]).normalized(), 0.062, 0.09, 8, "steel")

    def fit(self, size, ahead=0.0):
        """Everything so far at another size, on the same ground, and moved ahead by so many metres."""
        def moved(v):
            return Vector(v) * size + Vector((0, ahead, 0))
        for p in self.parts.values():
            p.pivot = moved(p.pivot)
            p.verts, p.heart = [moved(v) for v in p.verts], [moved(v) for v in p.heart]
            p.uvs = [(u * size, v * size) for u, v in p.uvs]
        self.poses = {name: {part: (Vector(loc) * size, rot) for part, (loc, rot) in moves.items()} for name, moves in self.poses.items()}
        self.greased = [(name, moved(c), r * size) for name, c, r in self.greased]
        self.sockets = {name: (part, moved(loc), aim) for name, (part, loc, aim) in self.sockets.items()}
        self.rolls = {part: r * size for part, r in self.rolls.items()}
        assert self.bracket is None, self.kind
        if self.seat:
            self.seat = (self.seat[0], moved(self.seat[1]))

    def roll(self, part, radius):
        """This part is a wheel: it turns with the ground it covers."""
        self.rolls[part] = radius

    def lamp(self, part, loc, aim, size=1.0, stalk=None, bends=False):
        """The head: the one warning lamp on a joint, so that it can look at things. A cream barrel with
        a tail vane behind, a hood in front. The game burns it: warm, and red for a blow. bends: its stalk turns at the foot, as part Mast."""
        if bends:
            self.part("Mast", stalk, part)
            part = "Mast"
        base = self.parts[part]
        loc, aim = Vector(loc), Vector(aim).normalized()
        foot = loc - Vector((0, 0, 0.24 * size))
        base.tube([stalk if stalk is not None else foot - Vector((0, 0, 0.2)), (Vector(stalk or foot) + foot) / 2, foot], 0.04 * size, 8, "cast", steps=2)
        base.disc(foot, (0, 0, 1), 0.10 * size, 0.06 * size, 12, "cast")
        p = self.part("Look", loc, part)
        for s in (-1, 1):
            p.beam(foot + Vector((s * 0.05 * size, 0, 0.03 * size)), loc + Vector((s * 0.19 * size, 0, -0.02 * size)), 0.05 * size, 0.03 * size, "steel", up=(0, 1, 0))
        p.rod(loc + Vector((-0.21 * size, 0, 0)), loc + Vector((0.21 * size, 0, 0)), 0.035 * size, 8, "steel")
        m, _ = frame(loc, loc + aim)
        m.translation = loc
        with p.on(m @ Matrix.Scale(size, 4)):
            p.lathe([(-0.40, 0), (-0.40, 0.07), (-0.33, 0.115), (-0.06, 0.150), (0.0, 0.150)], (0, 0, 0), None, 18, "painted", "cream", smooth=50)
            # A light ring, then a dark dish round the lamp: this is what finds the machine from far away.
            p.lathe([(-0.03, 0.150), (0.02, 0.245), (0.07, 0.258), (0.075, 0.226)], (0, 0, 0), None, 18, "painted", "cream", wear=0.3)
            p.lathe([(0.075, 0.226), (0.03, 0.13)], (0, 0, 0), None, 18, "cast")
            p.lens = True
            p.lathe([(0.03, 0.13), (0.075, 0.115), (0.115, 0.07), (0.13, 0)], (0, 0, 0), None, 18, "glass", smooth=80)
            p.lens = False
            # The hood is a bent half sleeve above the glass. frame() puts up along +Y here.
            p.lathe([(0.03, 0.262), (0.25, 0.270), (0.25, 0.250), (0.03, 0.238)], (0, 0, 0), None, 12, "painted", "cream", arc=200, start=-10)
            # The vane shows from behind and from the side which way it points.
            p.plate([(0.0, -0.36), (0.19, -0.44), (0.19, -0.66), (0.0, -0.56), (-0.09, -0.60), (-0.09, -0.42)], 0.03,
                    Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1))), "painted", "cream", 0.006, edge=0.012)
            with p.detail():
                for g in (0, 90):
                    c, s = math.cos(math.radians(g)), math.sin(math.radians(g))
                    p.tube([(c * 0.228, s * 0.228, 0.072), (c * 0.13, s * 0.13, 0.15), (0, 0, 0.19), (-c * 0.13, -s * 0.13, 0.15), (-c * 0.228, -s * 0.228, 0.072)], 0.008, 5, "steel", steps=2)
        self.look = [["look", "Look", 0.3]]
        self.socket("WarningLamp", loc + aim * 0.1 * size, "Look", aim)

    # -- writing -------------------------------------------------------------------------------
    def _shade(self):
        """Open sky per vertex, against the whole machine at rest."""
        verts, tris = [], []
        for p in self.parts.values():
            base = len(verts)
            verts += p.verts
            tris += [tuple(base + i for i in t) for t, _ in p.tris]
        tree = BVHTree.FromPolygons(verts, tris)
        rays = []
        for i in range(20):
            z = 1 - (i + 0.5) / 20
            g = i * 2.39996
            r = math.sqrt(1 - z * z)
            rays.append(Vector((r * math.cos(g), r * math.sin(g), z)))
        # Look from a little way in from the corner: a bolt over one corner must not darken a whole plate.
        seen = {}
        for p in self.parts.values():
            keys = []
            for v, n, heart in zip(p.verts, p.normals, p.heart):
                key = tuple(round(c, 3) for c in (*v, *n))
                keys.append(key)
                row = seen.setdefault(key, {})
                inward = heart - v
                eye = v + inward * min(0.4, 0.22 / max(inward.length, 1e-6))
                spot = tuple(round(c, 2) for c in eye)
                if spot in row:
                    continue
                q = Vector((0, 0, 1)).rotation_difference(n)
                hit = 0.0
                for ray in rays:
                    d = q @ ray
                    got = tree.ray_cast(eye + n * 0.006 + d * 0.004, d, 0.8)
                    if got[0] is not None:
                        hit += 1.0 - 0.6 * got[3] / 0.8
                row[spot] = 1.0 - hit / len(rays)
            p.sky = [sum(seen[k].values()) / len(seen[k]) for k in keys]

    def build(self, level=1, shade=True):
        """Blender objects, one per part. level 0 leaves the close-up work out."""
        if shade and not hasattr(next(iter(self.parts.values())), "sky"):
            self._shade()
        root = bpy.data.objects.new(self.kind, None)
        bpy.context.scene.collection.objects.link(root)
        mat, glass = (bpy.data.materials.get(n) or bpy.data.materials.new(n) for n in ("worn", "lamp_glass"))
        objects = {}
        for p in self.parts.values():
            keep = [t for t, fine in p.tris if fine <= level]
            used = sorted({i for t in keep for i in t})
            # Weld what is the same in every respect.
            spots, order, table = {}, [], {}
            grease = [(c, r) for name, c, r in self.greased if name == p.name]
            for i in used:
                key = (*(round(c, 4) for c in p.verts[i]), *(round(c, 2) for c in p.normals[i]), *(round(c, 3) for c in p.uvs[i]), round(p.wear[i], 2), p.kind[i], p.spots[i])
                if key not in spots:
                    spots[key] = len(order)
                    order.append(i)
                table[i] = spots[key]
            mesh = bpy.data.meshes.new(p.name)
            faces = [tuple(table[i] for i in t) for t in keep]
            faces = [t for t in faces if len(set(t)) == 3]
            mesh.from_pydata([p.verts[i] - p.pivot for i in order], [], faces)
            mesh.materials.append(mat)
            if any(k[2] for k in p.kind):
                mesh.materials.append(glass)
            uv1, uv2 = mesh.uv_layers.new(name="UVMap"), mesh.uv_layers.new(name="Kind")
            col = mesh.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
            for k, i in enumerate(order):
                oil = 0.0
                for c, r in grease:
                    oil = max(oil, 1.0 - (p.verts[i] - c).length / r)
                edge = p.spots[i] or (p.wear[i], p.sky[i] if shade else 1.0)
                col.data[k].color = (*edge, max(0.0, oil), 1.0)
            for loop in mesh.loops:
                i = order[loop.vertex_index]
                uv1.data[loop.index].uv = p.uvs[i]
                # Centre of the row, so no filter or rounding can reach the next one. glTF turns v over.
                # Across the row runs how near the ground the spot stands: dust gathers there.
                low = max(0.0, min(1.0, 1.0 - p.verts[i].z / LOW))
                uv2.data[loop.index].uv = ((p.kind[i][0] + 0.1 + 0.8 * low) / 16, 1.0 - (p.kind[i][1] + 0.5) / 16)
            for poly in mesh.polygons:
                poly.use_smooth = True
                poly.material_index = int(p.kind[order[poly.vertices[0]]][2])
            mesh.normals_split_custom_set_from_vertices([p.normals[i] for i in order])
            obj = bpy.data.objects.new(p.name, mesh)
            bpy.context.scene.collection.objects.link(obj)
            objects[p.name] = obj
        for p in self.parts.values():
            up = self.parts.get(p.parent)
            objects[p.name].parent = objects[p.parent] if up else root
            objects[p.name].location = p.pivot - (up.pivot if up else Vector())
        for name, (part, loc, _) in self.sockets.items():
            o = bpy.data.objects.new(name, None)
            bpy.context.scene.collection.objects.link(o)
            o.parent = objects[part]
            o.location = loc - self.parts[part].pivot
        self.objects, self.root = objects, root
        return root

    def strike_pose(self, name, amount=1.0):
        rest = self.poses.get("rest", {})
        moves = self.poses.get(name, {})
        for part, obj in self.objects.items():
            p = self.parts[part]
            up = self.parts.get(p.parent)
            loc, rot = moves.get(part, rest.get(part, ((0, 0, 0), (0, 0, 0))))
            obj.location = p.pivot - (up.pivot if up else Vector()) + Vector(loc) * amount
            obj.rotation_mode = "QUATERNION"
            obj.rotation_quaternion = Quaternion().slerp(Euler([math.radians(a) for a in rot]).to_quaternion(), amount)

    def tri_count(self, level=1):
        return sum(1 for p in self.parts.values() for _, fine in p.tris if fine <= level)

    def table(self):
        """Poses in the game's axes: right, up, back."""
        def turn(v):
            return [round(v[0], 4), round(v[2], 4), round(-v[1], 4)]
        poses = {}
        for name, moves in self.poses.items():
            rows = {}
            for part, (loc, rot) in moves.items():
                assert part in self.parts, (self.kind, part)
                q = Euler([math.radians(a) for a in rot]).to_quaternion()
                rows[part] = turn(loc) + [round(q.x, 5), round(q.z, 5), round(-q.y, 5), round(q.w, 5)]
            poses[name] = rows
        sockets = {name: [part, *turn(loc - self.parts[part].pivot), *turn(aim)] for name, (part, loc, aim) in self.sockets.items()}
        crest = {"crest": [self.seat[0], *turn(self.seat[1] - self.parts[self.seat[0]].pivot)]} if self.seat else {}
        return {"parts": {p.name: [p.parent or "", *turn(p.pivot)] for p in self.parts.values()},
                "poses": poses, "rolls": self.rolls, "load": self.load, "sprung": self.sprung, "sway": self.sway, "spent": self.spent, "breaks": self.pieces(), "sockets": sockets, **crest}

    def joined(self, pose=None):
        """All parts in one mesh, with a vertex group for each."""
        root = self.build()
        if pose:
            self.strike_pose(pose)
        objs = [self.objects[p] for p in self.parts]
        bpy.context.view_layer.update()
        for o in [c for c in root.children_recursive if c.type == "EMPTY"]:
            bpy.data.objects.remove(o)
        for o in objs:
            at = o.matrix_world.copy()
            o.parent = None
            o.matrix_world = at
        bpy.context.view_layer.update()
        for name, o in zip(self.parts, objs):
            if pose is None:
                o.vertex_groups.new(name=name).add(list(range(len(o.data.vertices))), 1.0, "REPLACE")
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        body = objs[0]
        bpy.context.view_layer.objects.active = body
        bpy.ops.object.join()
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=False)
        bpy.data.objects.remove(root)
        body.name = body.data.name = "Machine"
        return body

    def rigged(self):
        """One mesh on one armature: a bone for each part, so a machine is one draw and its lamp glass another."""
        body = self.joined()
        rig = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig"))
        bpy.context.scene.collection.objects.link(rig)
        bpy.ops.object.select_all(action="DESELECT")
        bpy.context.view_layer.objects.active = rig
        rig.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        for p in self.parts.values():
            bone = rig.data.edit_bones.new(p.name)
            bone.head = p.pivot
            bone.tail = p.pivot + Vector((0, 0.2, 0))
            bone.roll = 0.0
            if p.parent:
                bone.parent = rig.data.edit_bones[p.parent]
        bpy.ops.object.mode_set(mode="OBJECT")
        body.parent = rig
        body.modifiers.new("Rig", "ARMATURE").object = rig
        return rig, body

    def _claims(self):
        """The parts that go with each piece."""
        head = {part: name for name, part, _ in self.breaks + self.look}
        out = {name: [] for name, _, _ in self.breaks + self.look}
        for part in self.parts:
            up = part
            while up and up not in head:
                up = self.parts[up].parent
            if up:
                out[head[up]].append(part)
        return out

    def pieces(self):
        claims, rows = self._claims(), []
        assert set(self.rolling) | set(self.tools) <= set(claims), self.kind
        for name, part, weight in self.breaks + self.look:
            h = self._heart(claims[name]) - self.parts[part].pivot
            rows.append({"name": name, "bone": part, "weight": weight, "rolls": name in self.rolling, "tool": name in self.tools,
                "heart": [round(h.x, 4), round(h.z, 4), round(-h.y, 4)]})
        return rows

    def _heart(self, parts):
        """The middle of these parts: a loose piece turns about it."""
        v = [c for p in parts for c in self.parts[p].verts]
        return Vector([(min(c[i] for c in v) + max(c[i] for c in v)) / 2 for i in range(3)])

    def export_parts(self):
        root = self.build()
        bpy.context.view_layer.update()
        for o in [c for c in root.children_recursive if c.type == "EMPTY"]:
            bpy.data.objects.remove(o)
        for o in self.objects.values():
            at = o.matrix_world.copy()
            o.parent = None
            o.matrix_world = at
        bpy.context.view_layer.update()
        done = []
        for name, parts in self._claims().items():
            bpy.ops.object.select_all(action="DESELECT")
            for part in parts:
                self.objects[part].select_set(True)
            whole = self.objects[parts[0]]
            bpy.context.view_layer.objects.active = whole
            if len(parts) > 1:
                bpy.ops.object.join()
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=False)
            heart = self._heart(parts)
            whole.data.transform(Matrix.Translation(-heart))
            whole.location = heart
            whole.name = whole.data.name = name
            done.append(whole)
        bpy.data.objects.remove(root)
        self._write(done, "_parts")

    def export_near(self):
        rig, body = self.rigged()
        self._write([body, rig], "")
        self.export_table()

    def export_table(self):
        with open(self._path("") + ".json", "w") as f:
            json.dump(self.table(), f, indent=1)
            f.write("\n")

    def export_far(self):
        """For the crowd's batch. It has no bones: it stands at rest."""
        body = self.joined("rest")
        self._write([body], "_far")

    def _path(self, tail):
        folder = os.path.join(SKETCH, "assets", "models", "machines")
        os.makedirs(folder, exist_ok=True)
        return os.path.join(folder, self.kind + tail)

    def _write(self, objects, tail):
        bpy.ops.object.select_all(action="DESELECT")
        for o in objects:
            o.select_set(True)
        bpy.ops.export_scene.gltf(filepath=self._path(tail) + ".glb", export_format="GLB", use_selection=True, export_apply=False,
            export_animations=False, export_skins=True, export_influence_nb=4, export_vertex_color="ACTIVE", export_all_vertex_colors=False,
            export_materials="EXPORT", export_normals=True, export_yup=True, export_extras=False)
        print("MACHINE", self.kind + tail, "verts", sum(len(o.data.vertices) for o in objects if o.type == "MESH"), "tris", sum(len(o.data.polygons) for o in objects if o.type == "MESH"))


def export_loose(name, parts):
    """Things that are no machine of their own, side by side in one file: a mesh for each, about its pivot."""
    done = []
    for p in parts:
        alone = Machine(name)
        alone.parts = {p.name: p}
        root = alone.build()
        o = alone.objects[p.name]
        o.parent = None
        o.location = (0, 0, 0)
        bpy.data.objects.remove(root)
        done.append(o)
    alone._write(done, "")
