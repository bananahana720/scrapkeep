"""Solid shapes that melt into each other, meshed as quads and painted per vertex.

A Clay is a list of rounded solids in metres (pilot rig space: +Y ahead, +Z up, +X the pilot's right).
`mesh()` samples the melted solid on a grid, lays an even quad net over it and pulls every vertex back
onto the true surface, so a recipe stays a page of numbers and still gives round, clean bodies.
"""
import math

import bmesh
import bpy
import numpy as np
import openvdb

F = np.float32


def v3(p):
    return np.asarray(p, F)


def rot(x=0.0, y=0.0, z=0.0):
    """Degrees, applied x then y then z."""
    cx, sx = math.cos(math.radians(x)), math.sin(math.radians(x))
    cy, sy = math.cos(math.radians(y)), math.sin(math.radians(y))
    cz, sz = math.cos(math.radians(z)), math.sin(math.radians(z))
    a = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]], F)
    b = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]], F)
    c = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]], F)
    return c @ b @ a


def length(p):
    return np.sqrt(np.einsum("ij,ij->i", p, p))


def egg(at, radii, turn=None):
    at, radii = v3(at), v3(radii)

    def f(p):
        q = p - at
        if turn is not None:
            q = q @ turn
        k0 = length(q / radii)
        k1 = np.maximum(length(q / (radii * radii)), 1e-6)
        return k0 * (k0 - 1.0) / k1

    return f


def limb(a, b, ra, rb=None, flat=1.0, up=(0, 0, 1)):
    """A tapered round bar. `flat` squeezes it along `up`."""
    a, b = v3(a), v3(b)
    rb = ra if rb is None else rb
    ax = b - a
    ln = float(np.linalg.norm(ax))
    ax = ax / ln
    side = v3(up) - ax * float(np.dot(v3(up), ax))
    side = side / max(float(np.linalg.norm(side)), 1e-6)

    def f(p):
        q = p - a
        if flat != 1.0:
            q = q + np.outer((q @ side) * (1.0 / flat - 1.0), side)
        t = np.clip((q @ ax) / ln, 0.0, 1.0)
        return (length(q - np.outer(t * ln, ax)) - (ra + (rb - ra) * t)) * min(flat, 1.0)

    return f


def path(points, radii):
    parts = [limb(points[i], points[i + 1], radii[i], radii[i + 1]) for i in range(len(points) - 1)]

    def f(p):
        d = parts[0](p)
        for g in parts[1:]:
            d = np.minimum(d, g(p))
        return d

    return f


def block(at, half, round_=0.01, turn=None):
    at, half = v3(at), v3(half) - round_

    def f(p):
        q = p - at
        if turn is not None:
            q = q @ turn
        q = np.abs(q) - half
        return length(np.maximum(q, 0.0)) + np.minimum(q.max(axis=1), 0.0) - round_

    return f


def smin(a, b, k):
    if k <= 0.0:
        return np.minimum(a, b)
    h = np.maximum(k - np.abs(a - b), 0.0) / k
    return np.minimum(a, b) - h * h * k * 0.25


class Clay:
    def __init__(self, mirror=True):
        self.mirror = mirror
        self.ops = []
        self.warps = []

    def add(self, shape, melt=0.03, tag=""):
        self.ops.append((1, shape, melt, tag))
        return self

    def cut(self, shape, melt=0.01, tag=""):
        self.ops.append((-1, shape, melt, tag))
        return self

    def relief(self, height):
        """height(p) in metres is added on top of the finished solid (folds, creases)."""
        self.warps.append(height)
        return self

    def _fold(self, p):
        if not self.mirror:
            return p
        q = p.copy()
        q[:, 0] = np.abs(q[:, 0])
        return q

    def dist(self, p):
        q = self._fold(p)
        d = None
        for sign, shape, melt, _tag in self.ops:
            e = shape(q)
            if d is None:
                d = e
            elif sign > 0:
                d = smin(d, e, melt)
            else:
                d = -smin(-d, e, melt)
        for height in self.warps:
            near = np.abs(d) < 0.03
            if near.any():
                d = d.copy()
                d[near] -= height(p[near])
        return d

    def share(self, p, tag, width=0.03):
        """How much of the surface at p belongs to shapes with this tag, 0..1."""
        q = self._fold(p)
        mine = np.full(len(p), 9.0, F)
        rest = np.full(len(p), 9.0, F)
        for sign, shape, _melt, t in self.ops:
            if sign < 0:
                continue
            e = shape(q)
            if t == tag:
                mine = np.minimum(mine, e)
            else:
                rest = np.minimum(rest, e)
        return np.clip(0.5 + (rest - mine) / (2.0 * width), 0.0, 1.0)

    def grad(self, p, e=0.0015):
        g = np.empty_like(p)
        for i in range(3):
            step = np.zeros(3, F)
            step[i] = e
            g[:, i] = self.dist(p + step) - self.dist(p - step)
        n = np.maximum(length(g), 1e-9)
        return g / n[:, None], n / (2.0 * e)

    def mesh(self, name, lo, hi, cell=0.004, quads=2000, snap=3, seed=0):
        lo, hi = v3(lo), v3(hi)
        size = np.ceil((hi - lo) / cell).astype(int) + 1
        ax = [lo[i] + np.arange(size[i], dtype=F) * cell for i in range(3)]
        yz = np.stack(np.meshgrid(ax[1], ax[2], indexing="ij"), -1).reshape(-1, 2)
        field = np.empty(size, F)
        slab = max(1, 400000 // len(yz))
        for i in range(0, size[0], slab):
            xs = ax[0][i:i + slab]
            p = np.empty((len(xs) * len(yz), 3), F)
            p[:, 0] = np.repeat(xs, len(yz))
            p[:, 1:] = np.tile(yz, (len(xs), 1))
            field[i:i + slab] = self.dist(p).reshape(len(xs), size[1], size[2])
        for i in range(3):  # a solid that reaches the edge of the box is closed there
            for end in (0, -1):
                np.moveaxis(field, i, 0)[end] = np.maximum(np.moveaxis(field, i, 0)[end], cell)
        grid = openvdb.FloatGrid(1.0)
        grid.copyFromArray(field)
        pts, _tris, net = grid.convertToPolygons(isovalue=0.0, adaptivity=0.0)
        me = bpy.data.meshes.new(name)
        me.from_pydata((pts * cell + lo).tolist(), [], net[:, ::-1].tolist())
        me.update()
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        only(ob)
        if quads and len(me.polygons) > quads:
            clean(me)
            bpy.ops.object.quadriflow_remesh(mode="FACES", target_faces=quads, seed=seed, use_mesh_symmetry=False)
            if len(ob.data.polygons) > quads * 3:
                raise RuntimeError(f"{name}: the quad net failed and left {len(ob.data.polygons)} faces")
        me = ob.data
        p = points(me)
        for _ in range(snap):
            n, slope = self.grad(p)
            p = p - n * np.clip(self.dist(p) / np.maximum(slope, 0.35), -0.01, 0.01)[:, None]
        put(me, p)
        n, _ = self.grad(p)
        if len(me.polygons):
            f = me.polygons[0]
            if np.dot(np.array(f.normal), n[f.vertices[0]]) < 0:
                me.flip_normals()
        return ob


def finer(ob, solid, where, snap=3):
    """Halves the faces around the points that `where` names and lays the new points on the solid again."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    named = where(points(ob.data))
    bm.verts.ensure_lookup_table()
    edges = [e for e in bm.edges if named[e.verts[0].index] and named[e.verts[1].index]]
    bmesh.ops.subdivide_edges(bm, edges=edges, cuts=1, use_grid_fill=True)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bm.to_mesh(ob.data)
    bm.free()
    p = points(ob.data)
    for _ in range(snap):
        n, slope = solid.grad(p)
        p = p - n * np.clip(solid.dist(p) / np.maximum(slope, 0.35), -0.01, 0.01)[:, None]
    put(ob.data, p)
    return ob


def edge_on(ob, solid, at, r, where):
    """Moves the nearest points of the net onto the line where a ball round `at` (on both sides) comes out of the solid: that line then runs along edges, not across faces."""
    p, at = points(ob.data), v3(at)
    ends = np.array([e.vertices[:] for e in ob.data.edges])
    side = np.where(p[:, :1] < 0, -1, 1) * np.array([1, 0, 0]) + np.array([0, 1, 1])
    middle = at * side
    off = length(p - middle) - r
    a, b = ends[:, 0], ends[:, 1]
    met = (off[a] * off[b] < 0) & where(p)[a] & where(p)[b]
    a, b = a[met], b[met]
    t = off[a] / (off[a] - off[b])
    spot, near_ = p[a] + (p[b] - p[a]) * t[:, None], np.where(t < 0.5, a, b)
    total, count = np.zeros_like(p), np.zeros(len(p))
    np.add.at(total, near_, spot)
    np.add.at(count, near_, 1)
    k = count > 0
    q = total[k] / count[k][:, None]
    for _ in range(6):
        n, slope = solid.grad(q.astype(F))
        q = q - n * np.clip(solid.dist(q.astype(F)) / np.maximum(slope, 0.35), -0.004, 0.004)[:, None]
        q = middle[k] + (q - middle[k]) * (r / length(q - middle[k]))[:, None]
    p[k] = q
    put(ob.data, p)
    return ob


def clean(me):
    """The quad net refuses a mesh with edges of almost no length; the grid leaves a few of those."""
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-4)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.update()


class Cast:
    """A dense mesh kept only to be asked: where is your surface near p, and which way does it face?"""

    def __init__(self, me):
        from mathutils.bvhtree import BVHTree

        me.calc_loop_triangles()
        self.p, self.n = points(me), normals(me)
        t = np.empty(len(me.loop_triangles) * 3, np.int32)
        me.loop_triangles.foreach_get("vertices", t)
        self.t = t.reshape(-1, 3)
        self.tree = BVHTree.FromPolygons(self.p.tolist(), self.t.tolist())

    def dist(self, q):
        at, n = self.find(q)
        way = q - at
        return np.where(np.einsum("ij,ij->i", way, n) < 0, -1.0, 1.0) * length(way)

    def grad(self, q, e=0.004):
        """Averaged over a few points around q, so a strap does not follow every small fold."""
        n = np.zeros_like(q)
        for d in ((0, 0, 0), (e, 0, 0), (-e, 0, 0), (0, e, 0), (0, -e, 0), (0, 0, e), (0, 0, -e)):
            n += self.find(q + v3(d))[1]
        return n / np.maximum(length(n), 1e-6)[:, None], np.ones(len(q), F)

    def find(self, q):
        at, tri = np.empty_like(q), np.zeros(len(q), np.int32)
        ask = self.tree.find_nearest
        for i, v in enumerate(q.tolist()):
            hit = ask(v)
            at[i], tri[i] = hit[0], hit[2]
        a, b, c = [self.p[self.t[tri, k]] for k in range(3)]
        ab, ac, ap = b - a, c - a, at - a
        dot = lambda u, v: np.einsum("ij,ij->i", u, v)
        d00, d01, d11, d20, d21 = dot(ab, ab), dot(ab, ac), dot(ac, ac), dot(ap, ab), dot(ap, ac)
        den = np.maximum(d00 * d11 - d01 * d01, 1e-14)
        v, w = (d11 * d20 - d01 * d21) / den, (d00 * d21 - d01 * d20) / den
        n = self.n[self.t[tri, 0]] * (1 - v - w)[:, None] + self.n[self.t[tri, 1]] * v[:, None] + self.n[self.t[tri, 2]] * w[:, None]
        return at, n / np.maximum(length(n), 1e-6)[:, None]


def only(ob):
    for o in bpy.context.selected_objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def points(me):
    p = np.empty(len(me.vertices) * 3, F)
    me.vertices.foreach_get("co", p)
    return p.reshape(-1, 3)


def put(me, p):
    me.vertices.foreach_set("co", np.asarray(p, F).ravel())
    me.update()


def normals(me):
    n = np.empty(len(me.vertices) * 3, F)
    me.vertex_normals.foreach_get("vector", n)
    return n.reshape(-1, 3)


def ramp(x, a, b):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def near(p, at, r, soft=0.5):
    """1 inside a ball of radius r, fading to 0 over the outer `soft` share of it."""
    d = length(p - v3(at))
    return 1.0 - ramp(d, r * (1.0 - soft), r)


def srgb(h):
    c = np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], F)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4).astype(F)


_lat = np.random.default_rng(7).random((32, 32, 32), dtype=F)


def noise(p, size):
    """Smooth value noise, 0..1, one blob every `size` metres."""
    q = p / size + 100.0
    i = np.floor(q).astype(int)
    f = (q - i).astype(F)
    f = f * f * (3.0 - 2.0 * f)
    out = np.zeros(len(p), F)
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (f[:, 0] if dx else 1 - f[:, 0]) * (f[:, 1] if dy else 1 - f[:, 1]) * (f[:, 2] if dz else 1 - f[:, 2])
                out += w * _lat[(i[:, 0] + dx) & 31, (i[:, 1] + dy) & 31, (i[:, 2] + dz) & 31]
    return out


def lay(base, colour, amount):
    """Paint a linear colour over base by amount (N,)."""
    return base + (np.asarray(colour, F) - base) * np.asarray(amount, F)[:, None]


def flow(p, n, guides, width=0.10):
    """Comb direction at p: a blend of (place, direction) guides, laid flat on the surface."""
    out = np.zeros_like(p)
    for at, way in guides:
        w = np.exp(-(length(p - v3(at)) / width) ** 2) + 1e-7
        out += w[:, None] * v3(way)
    out -= n * np.einsum("ij,ij->i", out, n)[:, None]
    return out / np.maximum(length(out), 1e-6)[:, None]


def shade(obs, p, n, rays=48, reach=0.25, lift=0.004):
    """Open sky at each vertex, 0 buried to 1 free, against all given objects."""
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree

    verts, polys = [], []
    for ob in obs:
        base = len(verts)
        verts += [v.co.copy() for v in ob.data.vertices]
        polys += [[base + i for i in f.vertices] for f in ob.data.polygons]
    tree = BVHTree.FromPolygons(verts, polys)
    ways = []
    for i in range(rays):
        z = 1 - (i + 0.5) / rays
        a = i * 2.399963
        r = math.sqrt(1 - z * z)
        ways.append((r * math.cos(a), r * math.sin(a), z))
    out = np.ones(len(p), F)
    for k in range(len(p)):
        nz = Vector(n[k])
        t = nz.orthogonal().normalized()
        b = nz.cross(t)
        at = Vector(p[k]) + nz * lift
        free = total = 0.0
        for x, y, z in ways:
            hit = tree.ray_cast(at, t * x + b * y + nz * z, reach)
            total += z
            free += z * (1.0 if hit[0] is None else min(1.0, hit[3] / reach) ** 0.7)
        out[k] = free / total
    return out
