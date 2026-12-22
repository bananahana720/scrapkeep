"""Shared builder for the Dam powerhouse machine pieces (ph_boiler, ph_steam_main, ph_water_pipe,
ph_magnet_frame, ph_control_room).

Everything here speaks Godot axes: x right, y up, z towards the back of the piece, metres. A
material's name picks its surface in game (spillway_scenery.gd W1_PBR_SETS): hot_steel, soot,
teal_paint and sluice_iron are textured in world space over the vertex colour painted here; flat_paint
is that colour with no texture and `fire_glow` is emissive. A name with no set keeps the imported
material, which ignores the vertex colour of a plain `paint` slot: do not use it.

Recipes run under Blender, one process each:

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/world_one/<recipe>.py
"""
import math
import os
import sys

from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common

common.reset()
common.SLOTS.update({
    "hot_steel": {"vc": True, "rough": 0.62, "metal": 0.45},
    "soot": {"vc": True, "rough": 0.98},
    "flat_paint": {"vc": True, "rough": 0.8},
    "teal_paint": {"vc": True, "rough": 0.55, "metal": 0.1},
    "sluice_iron": {"vc": True, "rough": 0.75, "metal": 0.35},
    "fire_glow": {"color": "ff7a1e", "emit": 3.0, "rough": 0.4},
    "ember": {"color": "d8430c", "emit": 1.6, "rough": 0.6},
    "ember_dim": {"color": "7a1c06", "emit": 0.7, "rough": 0.8},
})

TAU = math.tau
OUT = os.path.join(common.MODELS, "world_one")

STEEL = "8f827a"
STEEL_DARK = "665a53"
STEEL_PALE = "ada298"
STEEL_BLUE = "797d92"
RUST = "a85c3a"
RUST_DARK = "74432e"
PRIMER = "9a5440"
SOOT = "1d1a19"
# teal_paint's albedo is the colour; the vertex colour over it only shades (ph building kit C_TEAL).
TEAL = (0.88, 0.92, 0.90)
TEAL_DARK = (0.56, 0.64, 0.62)
BONE = "d9d0b4"
BRASS = "c89a46"
COPPER = "a96d3c"
HAZARD = "d8462c"
CLOTH = "a99f88"
CLOTH_DIRTY = "776b58"
CLOTH_BURNT = "4e4337"
ROPE = "8f7a57"
WOOD = "7a5636"
WOOD_DARK = "553b26"
CHARCOAL = "2a2b2b"
ENAMEL = "e6dfca"


# Below 1.0, round things get fewer sides and nuts lose their washers: wrecks, seen only as they fly.
LOD = 1.0


def sides_of(n):
    return n if LOD >= 1.0 else max(4, int(round(n * LOD)))


def g(v):
    """Godot (x, y, z) to Blender."""
    return Vector((v[0], -v[2], v[1]))


def V(x, y=None, z=None):
    return Vector(x) if y is None else Vector((x, y, z))


def noise(*key):
    """A deterministic number in [0, 1) from its arguments."""
    h = 2166136261
    for ch in "|".join(str(k) for k in key).encode():
        h = ((h ^ ch) * 16777619) & 0xffffffff
    h ^= h >> 13
    h = (h * 0x5bd1e995) & 0xffffffff
    h ^= h >> 15
    return (h & 0xffffff) / float(0x1000000)


def shade(color, k):
    c = common.srgb(color) if isinstance(color, str) else color
    return tuple(max(0.0, min(1.0, x * k)) for x in c)


def mix(a, b, t):
    ca = common.srgb(a) if isinstance(a, str) else a
    cb = common.srgb(b) if isinstance(b, str) else b
    return tuple(x + (y - x) * t for x, y in zip(ca, cb))


# (gain, greying) on linear vertex colour per metal slot, applied after all weathering: the Dam's low
# sun leaves most faces in cool shade, where saturated rust has no blue to reflect and reads as black.
GAIN = {"hot_steel": (1.45, 0.0), "sluice_iron": (1.9, 0.3)}


def lifted(c, gain, greying):
    grey = 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
    return tuple(min(1.0, (x + (grey - x) * greying) * gain) for x in c)


class Build:
    """One mesh object under construction, in Godot coordinates."""

    def __init__(self, name):
        self.p = common.Part(name)

    @property
    def bm(self):
        return self.p.bm

    def face(self, mat, points, color, smooth=False):
        """One polygon, wound counter-clockwise as seen from its front."""
        verts = [self.bm.verts.new(g(q)) for q in points]
        f = self.bm.faces.new(verts)
        f.smooth = smooth
        self.p.paint([f], mat, color)
        return f

    def poly_solid(self, mat, loops_front, loops_back, color, cap_front=True, cap_back=True):
        """A closed solid between two matching outlines; `loops_front` is wound counter-clockwise
        seen from outside the front."""
        n = len(loops_front)
        a = [self.bm.verts.new(g(q)) for q in loops_front]
        b = [self.bm.verts.new(g(q)) for q in loops_back]
        faces = []
        if cap_front:
            faces.append(self.bm.faces.new(a))
        if cap_back:
            faces.append(self.bm.faces.new(list(reversed(b))))
        for i in range(n):
            j = (i + 1) % n
            faces.append(self.bm.faces.new((a[j], a[i], b[i], b[j])))
        self.p.paint(faces, mat, color)
        return faces

    def box(self, mat, size, at, color, rot=(0.0, 0.0, 0.0)):
        """size is (width x, height y, depth z); rot is degrees about Godot x, y, z, applied
        in that order."""
        m = basis(rot)
        at = V(at)
        hx, hy, hz = (s / 2.0 for s in size)
        c = [at + m @ V(x, y, z) for x in (-hx, hx) for y in (-hy, hy) for z in (-hz, hz)]
        verts = [self.bm.verts.new(g(q)) for q in c]
        idx = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
        faces = [self.bm.faces.new([verts[i] for i in q]) for q in idx]
        self.p.paint(faces, mat, color)
        return faces

    def beam(self, mat, a, b, w, h=None, color=None):
        """A square-section beam from a to b."""
        a, b = V(a), V(b)
        d = b - a
        axis = d.normalized()
        side = axis.orthogonal().normalized() if abs(axis.y) > 0.999 else axis.cross(V(0, 1, 0)).normalized()
        up = side.cross(axis).normalized()
        h = w if h is None else h
        ring = [side * (-w / 2) + up * (-h / 2), side * (w / 2) + up * (-h / 2),
                side * (w / 2) + up * (h / 2), side * (-w / 2) + up * (h / 2)]
        return self.poly_solid(mat, [a + r for r in ring], [b + r for r in ring], color)

    def tube(self, mat, path, radius, segs, color, caps=True, smooth=True, color_at=None, inward=False):
        """A round sweep along a polyline. radius is a number or one per point. inward turns every face to
        the axis, for the liner of a pipe you can see into; reversing the path does not do that."""
        segs = sides_of(segs)
        pts = [V(q) for q in path]
        n = len(pts)
        radii = radius if isinstance(radius, (list, tuple)) else [radius] * n
        tangents = []
        for i in range(n):
            t = pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]
            tangents.append(t.normalized())
        side = tangents[0].orthogonal().normalized()
        rings = []
        for i in range(n):
            if i:
                side = tangents[i - 1].rotation_difference(tangents[i]) @ side
            up = tangents[i].cross(side).normalized()
            rings.append([pts[i] + (side * math.cos(TAU * k / segs) + up * math.sin(TAU * k / segs)) * radii[i]
                          for k in range(segs)])
        rows = [[self.bm.verts.new(g(q)) for q in ring] for ring in rings]
        faces = []
        for i in range(n - 1):
            col = color_at(i) if color_at else color
            for k in range(segs):
                j = (k + 1) % segs
                quad = (rows[i][k], rows[i][j], rows[i + 1][j], rows[i + 1][k])
                f = self.bm.faces.new(quad[::-1] if inward else quad)
                f.smooth = smooth
                self.p.paint([f], mat, col)
                faces.append(f)
        if caps:
            first, last = list(reversed(rows[0])), rows[-1]
            if inward:
                first, last = rows[0], list(reversed(rows[-1]))
            ends = [self.bm.faces.new(first), self.bm.faces.new(last)]
            self.p.paint([ends[0]], mat, color_at(0) if color_at else color)
            self.p.paint([ends[1]], mat, color_at(n - 2) if color_at else color)
            faces += ends
        return faces

    def cyl(self, mat, a, b, r, segs, color, r2=None, caps=True, smooth=True):
        return self.tube(mat, [a, b], [r, r if r2 is None else r2], segs, color, caps=caps, smooth=smooth)

    def lathe(self, mat, centre, profile, segs, color, smooth=True, color_at=None, arc=(0.0, TAU), rot=(0, 0, 0)):
        """Revolves (radius, height) points, listed bottom to top, about the local +y axis."""
        segs = sides_of(segs)
        m = basis(rot)
        c = V(centre)
        closed = abs(arc[1] - arc[0] - TAU) < 1e-6
        cols = segs if closed else segs + 1
        rows = []
        for r, y in profile:
            rows.append([self.bm.verts.new(g(c + m @ V(r * math.cos(arc[0] + (arc[1] - arc[0]) * k / segs), y,
                                                       r * math.sin(arc[0] + (arc[1] - arc[0]) * k / segs))))
                         for k in range(cols)])
        faces = []
        for i in range(len(rows) - 1):
            col = color_at(i) if color_at else color
            for k in range(segs):
                j = (k + 1) % cols
                f = self.bm.faces.new((rows[i][k], rows[i + 1][k], rows[i + 1][j], rows[i][j]))
                f.smooth = smooth
                self.p.paint([f], mat, col)
                faces.append(f)
        return faces

    def sheet(self, mat, outer, inner, color, inner_color=None, inner_mat=None, edge_color=None, smooth=True,
              edge_mat=None):
        """A curved plate from a grid of points. outer[i][j] runs up with i and, seen from the
        front, to the right with j. inner (same shape) gives it thickness and closes it; without
        inner it is a single skin."""
        a = [[self.bm.verts.new(g(q)) for q in row] for row in outer]
        faces = []
        rows, cols = len(a), len(a[0])
        for i in range(rows - 1):
            for j in range(cols - 1):
                f = self.bm.faces.new((a[i][j], a[i][j + 1], a[i + 1][j + 1], a[i + 1][j]))
                f.smooth = smooth
                self.p.paint([f], mat, color)
                faces.append(f)
        if inner is None:
            return faces
        b = [[self.bm.verts.new(g(q)) for q in row] for row in inner]
        for i in range(rows - 1):
            for j in range(cols - 1):
                f = self.bm.faces.new((b[i][j], b[i + 1][j], b[i + 1][j + 1], b[i][j + 1]))
                f.smooth = smooth
                self.p.paint([f], inner_mat or mat, inner_color if inner_color is not None else color)
        rim = [(0, j) for j in range(cols)] + [(i, cols - 1) for i in range(1, rows)]
        rim += [(rows - 1, j) for j in range(cols - 2, -1, -1)] + [(i, 0) for i in range(rows - 2, 0, -1)]
        for k, (i, j) in enumerate(rim):
            x, y = rim[(k + 1) % len(rim)]
            f = self.bm.faces.new((a[x][y], a[i][j], b[i][j], b[x][y]))
            self.p.paint([f], edge_mat or mat, edge_color if edge_color is not None else color)
        return faces

    def bolt(self, mat, at, normal, r, color, h=None, drip=None, drip_color=None, drip_mat=None, sides=6):
        """A low six-sided head with a flat top standing on a surface. drip lists points on that
        surface, from just under the head downwards, for the rust running off it: pairs of
        (centre, half width); the last one is the point of the run."""
        at, n = V(at), V(normal).normalized()
        u = V(0, 1, 0).cross(n)
        u = u.normalized() if u.length > 1e-4 else V(1, 0, 0)
        v = n.cross(u)
        h = r * 0.5 if h is None else h

        def ring(rad, out):
            return [self.bm.verts.new(g(at + n * out + (u * math.cos(TAU * (k + 0.5) / sides)
                                                        + v * math.sin(TAU * (k + 0.5) / sides)) * rad))
                    for k in range(sides)]

        base, top = ring(r, -0.02), ring(r * 0.8, h)
        walls = [self.bm.faces.new((base[k], base[(k + 1) % sides], top[(k + 1) % sides], top[k])) for k in range(sides)]
        cap = self.bm.faces.new(top)
        self.p.paint(walls, mat, shade(color, 0.82))
        self.p.paint([cap], mat, shade(color, 1.08))
        faces = walls + [cap]
        if drip:
            faces += self.drip(drip_mat or mat, drip, n, drip_color or mix(color, RUST_DARK, 0.65))
        return faces

    def skin(self, faces):
        """For standing things on a faceted surface: on(point, normal, lift) is where the line
        through point along normal meets faces, lifted off it, or None where it misses."""
        points, polys = [], []
        for f in faces:
            polys.append(list(range(len(points), len(points) + len(f.verts))))
            points.extend(v.co.copy() for v in f.verts)
        tree = BVHTree.FromPolygons(points, polys)

        def on(at, normal, lift=0.0):
            at, n = V(at), V(normal).normalized()
            hit = tree.ray_cast(g(at + n * 0.5), -g(n), 1.1)[0]
            return None if hit is None else V(hit.x, hit.z, -hit.y) + n * lift

        return on

    def drip(self, mat, path, normal, color):
        """A thin run down a surface: (centre, half width) pairs, top first, ending in a point."""
        n = V(normal).normalized()
        across = V(0, 1, 0).cross(n)
        across = across.normalized() if across.length > 1e-4 else V(1, 0, 0)
        faces = []
        for (c0, w0), (c1, w1) in zip(path, path[1:]):
            c0, c1 = V(c0), V(c1)
            pts = [c0 - across * w0, c1 - across * w1, c1 + across * w1, c0 + across * w0]
            if w1 <= 0.0:
                pts = [c0 - across * w0, c1, c0 + across * w0]
            faces.append(self.face(mat, pts, color))
        return faces

    def lump(self, mat, at, size, key, color, under=None):
        """A broken chunk, roughly blocky: coal, ash, clinker. under names the material of its
        lower face, for a lump lit from below."""
        at = V(at)
        sx, sy, sz = size
        turn = (Matrix.Rotation(TAU * noise(key, "turn"), 3, "Y")
                @ Matrix.Rotation((noise(key, "rx") - 0.5) * 1.1, 3, "X")
                @ Matrix.Rotation((noise(key, "rz") - 0.5) * 1.1, 3, "Z"))
        verts = []
        for i, (x, y, z) in enumerate((x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)):
            k = 0.5 + 0.55 * noise(key, i)
            q = turn @ (V(x, y, z) * 0.4 * k
                        + V(noise(key, i, "x") - 0.5, noise(key, i, "y") - 0.5, noise(key, i, "z") - 0.5) * 0.22)
            verts.append(self.bm.verts.new(g(at + V(q.x * sx, q.y * sy, q.z * sz))))
        idx = [(2, 3, 7, 6), (0, 4, 5, 1), (0, 1, 3, 2), (4, 6, 7, 5), (0, 2, 6, 4), (1, 5, 7, 3)]
        faces = [self.bm.faces.new([verts[i] for i in q]) for q in idx]
        # Uneven tones give the lump its facets even in shade.
        for n, (face, tone) in enumerate(zip(faces, (2.2, 1.0, 1.0, 1.5, 1.2, 0.8))):
            self.p.paint([face], under if under and n == 1 else mat, shade(color, tone))
        return faces

    def nut(self, mat, at, normal, r, color, washer_color=None, mat_washer=None):
        """A hex bolt head on a washer."""
        at, n = V(at), V(normal).normalized()
        if LOD >= 1.0:
            self.cyl(mat_washer or mat, at - n * r * 0.3, at + n * r * 0.25, r * 1.55, 8, washer_color or color, smooth=False)
        self.cyl(mat, at, at + n * r * 1.05, r, 6, color, smooth=False)

    def tint(self, faces, fn):
        """Recolours corner by corner: fn(godot position, current linear rgb) -> linear rgb."""
        layer = self.p.col
        for f in faces:
            for loop in f.loops:
                if not loop.is_valid:
                    continue
                co = loop.vert.co
                pos = V(co.x, co.z, -co.y)
                c = loop[layer]
                out = fn(pos, (c[0], c[1], c[2]))
                loop[layer] = (out[0], out[1], out[2], c[3])

    def all_faces(self):
        return list(self.bm.faces)

    def done(self, origin=(0, 0, 0), parent=None):
        for slot, (gain, greying) in GAIN.items():
            if slot in self.p.slots:
                i = self.p.slots.index(slot)
                self.tint([f for f in self.bm.faces if f.material_index == i],
                          lambda _pos, c, gain=gain, greying=greying: lifted(c, gain, greying))
        return self.p.to_object(origin=g(origin), parent=parent)


def basis(rot):
    rx, ry, rz = (math.radians(a) for a in rot)
    return (Matrix.Rotation(rz, 3, "Z") @ Matrix.Rotation(ry, 3, "Y") @ Matrix.Rotation(rx, 3, "X"))


def lin(color):
    return common.to_linear(common.srgb(color) if isinstance(color, str) else color)


def toward(current, color, t):
    """Mix a linear colour towards a named or sRGB one."""
    c = lin(color)
    t = max(0.0, min(1.0, t))
    return tuple(a + (b - a) * t for a, b in zip(current, c))


def node(name, at=(0, 0, 0), parent=None):
    return common.empty(name, loc=g(at), parent=parent)


def inside_out(mesh):
    """How many closed pieces of a mesh (welded by position) enclose negative volume. The textured
    slots cull back faces in game, so such a piece draws only its far side."""
    ids, faces = {}, []
    for poly in mesh.polygons:
        faces.append([ids.setdefault(tuple(round(x, 4) for x in mesh.vertices[i].co), len(ids))
                      for i in poly.vertices])
    at = {i: V(k) for k, i in ids.items()}
    root = list(range(len(ids)))

    def find(a):
        while root[a] != a:
            root[a] = root[root[a]]
            a = root[a]
        return a

    for f in faces:
        for i in f[1:]:
            root[find(f[0])] = find(i)
    pieces = {}
    for f in faces:
        pieces.setdefault(find(f[0]), []).append(f)
    bad = 0
    for piece in pieces.values():
        edges = {}
        for f in piece:
            for e in zip(f, f[1:] + f[:1]):
                edges[e] = edges.get(e, 0) + 1
        if any(edges.get((b, a), 0) != count for (a, b), count in edges.items()):
            continue
        centre = at[piece[0][0]]
        volume = sum((at[f[0]] - centre).dot((at[f[i]] - centre).cross(at[f[i + 1]] - centre))
                     for f in piece for i in range(1, len(f) - 1))
        bad += volume < -1e-6
    return bad


def finish(root, filename, max_tris, max_draws):
    """Prints the counts, fails over budget, and writes assets/models/world_one/<filename>."""
    import bpy
    bpy.context.view_layer.update()
    tris = common.tri_total(root)
    draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
    lo, hi = V(1e9, 1e9, 1e9), V(-1e9, -1e9, -1e9)
    for o in common.tree(root):
        if o.type != "MESH":
            continue
        for v in o.data.vertices:
            w = o.matrix_world @ v.co
            q = V(w.x, w.z, -w.y)
            lo = V(*(min(a, b) for a, b in zip(lo, q)))
            hi = V(*(max(a, b) for a, b in zip(hi, q)))
    size = hi - lo
    for o in common.tree(root):
        if o.type == "MESH" and inside_out(o.data):
            raise SystemExit("%s: %s holds %d closed shell(s) wound inside out" % (filename, o.name,
                                                                                  inside_out(o.data)))
    print("PH_BUDGET %s tris=%d/%d draws=%d/%d size=%.2fx%.2fx%.2f lo=(%.2f,%.2f,%.2f) hi=(%.2f,%.2f,%.2f)"
          % (filename, tris, max_tris, draws, max_draws, size.x, size.y, size.z, *lo, *hi))
    if tris > max_tris or draws > max_draws:
        raise SystemExit("%s is over budget" % filename)
    common.export(root, os.path.join(OUT, filename))
    for o in common.tree(root):
        if o.type == "MESH":
            mesh = o.data
            bpy.data.objects.remove(o)
            bpy.data.meshes.remove(mesh)
        else:
            bpy.data.objects.remove(o)
