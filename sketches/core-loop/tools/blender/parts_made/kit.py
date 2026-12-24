"""Pieces a mechanic would bolt together: turned, cast, stamped, wound. One Body collects them for one part.

Lengths are drawing units; `finish` scales the whole part to metres. +Z points away from the ball, -Y toward the ground on the ring.
Every face knows its metal and whether it is a worn edge; `finish` turns that into vertex colour with baked shade.
"""
import colorsys
import math
import random

import bmesh
import bpy
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

# Base colour, and the colour an edge wears down to.
METALS = {
    "iron": ("665a50", "b4ada0"),
    "green": ("76835f", "b3ab95"),
    "steel": ("85888a", "c6c7c1"),
    "brass": ("b3954a", "e0c67c"),
    "copper": ("ab8660", "dcb890"),
    "rubber": ("262521", "403e38"),
    "rope": ("cdbb8f", "e6d9b6"),
    "ceramic": ("c9c3b3", "ece8dc"),
    "cream": ("ddd2b4", "f2ead4"),
    "dark": ("1b1a18", "2b2926"),
    "stamp": ("b3954a", "e0c67c"),
    "gunmetal": ("43474b", "80858a"),
    "blue": ("3f5d86", "9aa3a8"),
    "violet": ("776a8a", "aaa3a6"),
    "glass": ("a9c6cb", "e2efef"),
    "number": ("ddd2b4", "f2ead4"),
}
RUST = "7a4a2a"
# These rust where their edges are knocked bare.
RUSTY = ("iron", "green", "steel", "cream", "blue", "violet", "gunmetal")
# Enamel chips along its edges: the band next to one is drawn from a strip of its own in the atlas.
ENAMEL = ("green", "cream", "blue", "violet")
# How a face is worn: 1 is a broken edge, RIM the band beside it, GLARE a spark, CLEAN paint that nothing has touched.
RIM, GLARE, CLEAN = 2, 3, 4
RIM_WIDE = 1.5
SHADE_ANGLE = math.radians(38)


def _danger(colour):
    """Danger alone is orange red: the bounds are those of hook_rack_test."""
    h, s, v = colorsys.rgb_to_hsv(*(int(colour[i:i + 2], 16) / 255 for i in (0, 2, 4)))
    return (h < 0.115 or h > 0.94) and s > 0.45 and v > 0.5


hot = [name for name, pair in METALS.items() if any(map(_danger, pair))]
if hot:
    raise ValueError("these metals wear danger's orange red: %s" % hot)
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))


def later(node):
    """A piece that is not there while the part is new and at rest."""
    return node.startswith("Grow") or node == "Spark"


def linear(name):
    return [((c / 12.92) if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
            for c in (int(name[i:i + 2], 16) / 255 for i in (0, 2, 4))]


def at(x=0, y=0, z=0):
    return Matrix.Translation((x, y, z))


def turn(axis, degrees):
    return Matrix.Rotation(math.radians(degrees), 4, axis)


def along(a, b):
    """Local +Z runs from a to b, origin at a."""
    a, b = Vector(a), Vector(b)
    return Matrix.Translation(a) @ (b - a).to_track_quat("Z", "Y").to_matrix().to_4x4()


# Local XY becomes the part's XZ, extruded toward the back: how every plate that faces the viewer is drawn.
FACING = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


class Body:
    def __init__(self, fine):
        self.bm = bmesh.new()
        self.metal = self.bm.faces.layers.int.new("metal")
        self.worn = self.bm.faces.layers.int.new("worn")
        self.set_uv = self.bm.faces.layers.int.new("set_uv")
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.fine = fine
        self.edge = self.bm.verts.layers.int.new("edge")
        self.tint = self.bm.verts.layers.int.new("tint")
        self.marked = self.bm.faces.layers.int.new("marked")
        self.tints, self.marks = [None], []
        self.of_node = self.bm.faces.layers.int.new("node")
        self.nodes, self.current = {"Body": Vector((0, 0, 0))}, 0

    def node(self, name, origin=(0, 0, 0)):
        """What follows belongs to this piece, which turns or slides about `origin`."""
        self.nodes.setdefault(name, Vector(origin))
        self.current = list(self.nodes).index(name)

    def segs(self, ball, rack):
        return rack if self.fine else ball

    def _face(self, verts, metal, worn=False):
        verts = [v for i, v in enumerate(verts) if v is not verts[i - 1]]
        if len(verts) < 3:
            return
        face = self.bm.faces.new(verts)
        face[self.metal] = list(METALS).index(metal)
        face[self.worn] = int(worn)
        face[self.of_node] = self.current

    def _solid(self, start):
        faces = list(self.bm.faces)[start:]
        bmesh.ops.recalc_face_normals(self.bm, faces=faces)

    def lathe(self, m, profile, metal, segs, phase=0.0, tints=None):
        """profile: (radius, height[, metal[, worn]]) from the bottom up; the extras belong to the band above the point."""
        profile, rims = _rims(profile, metal)
        first = len(self.tints)
        assert not any(_danger(t) for t in tints or []), tints
        self.tints += tints or []
        self.bm.faces.ensure_lookup_table()
        start, rings = len(self.bm.faces), []
        for point in profile:
            r, h = point[0], point[1]
            if r < 1e-5:
                rings.append([self.bm.verts.new(m @ Vector((0, 0, h)))] * segs)
            else:
                rings.append([self.bm.verts.new(m @ Vector((r * math.cos(a), r * math.sin(a), h)))
                              for a in (math.tau * (i + phase) / segs for i in range(segs))])
        for low, high, point in zip(rings, rings[1:], profile):
            kind = point[2] if len(point) > 2 and point[2] else metal
            worn = len(point) > 3 and point[3]
            for i in range(segs):
                j = (i + 1) % segs
                self._face([low[i], low[j], high[j], high[i]], kind, worn)
        for k in rims:
            for v in rings[k]:
                if v.is_valid:
                    v[self.edge] = 1
        for k in range(len(tints or [])):
            for v in rings[k]:
                v[self.tint] = first + k
        for ring, point in ((rings[0], profile[0]), (rings[-1], profile[-1])):
            if point[0] >= 1e-5:
                self._cap(m, ring, point, point[2] if len(point) > 2 and point[2] else metal)
        self._solid(start)

    def stain(self, start, pick):
        """Paints the points made since `start`, which is a count of them, in the colour that `pick` names for each."""
        known = {}
        self.bm.verts.ensure_lookup_table()
        for v in list(self.bm.verts)[start:]:
            colour = pick(v.co)
            if colour not in known:
                assert not _danger(colour), colour
                known[colour] = len(self.tints)
                self.tints.append(colour)
            v[self.tint] = known[colour]

    def _cap(self, m, ring, point, metal):
        """The flat end of a turned piece. Paint wears round its rim, not in the middle of its face."""
        if metal not in ENAMEL or point[0] < 2.0:
            self._face(ring, metal)
            return
        r = point[0] - min(RIM_WIDE, point[0] * 0.4)
        inner = [self.bm.verts.new(m @ Vector((*((m.inverted() @ v.co).xy * (r / point[0])), point[1]))) for v in ring]
        for v in ring:
            v[self.edge] = 1
        for i in range(len(ring)):
            j = (i + 1) % len(ring)
            self._face([ring[i], ring[j], inner[j], inner[i]], metal, RIM)
        self._face(inner, metal, CLEAN)

    def turned(self, m, r, low, high, metal, segs, edge=0.15):
        """A plain turned disc or pin with both edges broken."""
        self.lathe(m, [(r - edge, low, None, True), (r, low + edge), (r, high - edge, None, True), (r - edge, high)], metal, segs)

    def plate(self, m, outline, low, high, metal, edge=0.15, hole=None):
        """An outline cut from plate, both edges broken. `hole` is an inner outline with as many points.
        On the ball only the edge that faces out or up is broken."""
        self.bm.faces.ensure_lookup_table()
        start = len(self.bm.faces)

        def ring(points, z):
            return [self.bm.verts.new(m @ Vector((p[0], p[1], z))) for p in points]

        def walls(points, inward):
            small = _inset(points, edge if not inward else -edge)
            n = len(points)
            if self.fine:
                rows, bands = [ring(small, low), ring(points, low + edge), ring(points, high - edge), ring(small, high)], (True, False, True)
            elif inward:
                rows, bands = [ring(points, low), ring(points, high)], (False,)
            elif (m.to_3x3() @ Vector((0, 0.5, 1))).dot(Vector((0, -1, 1))) < 0:
                rows, bands = [ring(small, low), ring(points, low + edge), ring(points, high)], (True, False)
            else:
                rows, bands = [ring(points, low), ring(points, high - edge), ring(small, high)], (False, True)
            for k, worn in enumerate(bands):
                for i in range(n):
                    j = (i + 1) % n
                    self._face([rows[k][i], rows[k][j], rows[k + 1][j], rows[k + 1][i]], metal, worn)
            return rows[0], rows[-1]

        ends = walls(outline, False)
        field = _field(outline, edge) if metal in RUSTY else None
        # The band beside the edge is drawn on the side that is seen.
        seen = 0 if (m.to_3x3() @ Vector((0, 0.5, 1))).dot(Vector((0, -1, 1))) < 0 else 1
        n = len(outline)
        if hole is None:
            for k, end in enumerate(ends):
                if field and k == seen:
                    inner = ring(field, (low, high)[k])
                    for v in end:
                        v[self.edge] = 1
                    for i in range(n):
                        j = (i + 1) % n
                        self._face([end[i], end[j], inner[j], inner[i]], metal, RIM)
                    end = inner
                self._face(end, metal)
        else:
            for end, inner in zip(ends, walls(hole, True)):
                for i in range(n):
                    j = (i + 1) % n
                    self._face([end[i], end[j], inner[j], inner[i]], metal)
        self._solid(start)

    def box(self, m, size, metal, edge=0.2, worn=None):
        x, y, z = (s * 0.5 for s in size)
        self.bm.faces.ensure_lookup_table()
        start = len(self.bm.faces)
        self.plate(m, [(-x, -y), (x, -y), (x, y), (-x, y)], -z, z, metal, edge)
        if worn is not None:
            for face in list(self.bm.faces)[start:]:
                face[self.worn] = worn

    def tube(self, points, r, metal, segs, closed=False, worn=False):
        """`r` is one radius, or one for every point. A closed tube runs on from its last point into its first."""
        self.bm.faces.ensure_lookup_table()
        start, points, rings = len(self.bm.faces), [Vector(p) for p in points], []
        side = None
        thick = r if isinstance(r, (list, tuple)) else [r] * len(points)
        for i, p in enumerate(points):
            after, before = ((i + 1) % len(points), i - 1) if closed else (min(i + 1, len(points) - 1), max(i - 1, 0))
            way = (points[after] - points[before]).normalized()
            side = way.orthogonal().normalized() if side is None else (side - way * side.dot(way)).normalized()
            other = way.cross(side)
            rings.append([self.bm.verts.new(p + (side * math.cos(a) + other * math.sin(a)) * thick[i])
                          for a in (math.tau * k / segs for k in range(segs))])
        for low, high in zip(rings, rings[1:] + (rings[:1] if closed else [])):
            for i in range(segs):
                j = (i + 1) % segs
                self._face([low[i], low[j], high[j], high[i]], metal, worn)
        if not closed:
            self._face(rings[0], metal, worn)
            self._face(rings[-1], metal, worn)
        self._solid(start)

    def stamp(self, m, wide):
        """The maker's plate: twice as wide as high, its relief drawn in the atlas."""
        x, y = wide * 0.5, wide * 0.25
        self.box(m @ at(0, 0, 0.1), (wide, wide * 0.5, 0.3), "brass", 0.08)
        self.bm.faces.ensure_lookup_table()
        start = len(self.bm.faces)
        corners = ((-x, -y), (x, -y), (x, y), (-x, y))
        self._face([self.bm.verts.new(m @ Vector((*c, 0.28))) for c in corners], "stamp")
        self.bm.faces.ensure_lookup_table()
        face = self.bm.faces[start]
        face[self.set_uv] = 1
        tile = list(METALS).index("stamp")
        for loop, c in zip(face.loops, corners):
            loop[self.uv].uv = ((tile % TILES + 0.5 + c[0] / wide * 0.98) / TILES, (tile // TILES + 0.5 + c[1] / wide * 0.98) / TILES)

    def number(self, m, wide, which):
        """A stencilled works number on an enamel plate, one of eight, twice as wide as high."""
        x, y = wide * 0.46, wide * 0.21
        corners = ((-x, -y), (x, -y), (x, y), (-x, y))

        def draw():
            self.box(m @ at(0, 0, 0.08), (wide, wide * 0.5, 0.24), "gunmetal", 0.06)
            self._face([self.bm.verts.new(m @ Vector((*c, 0.24))) for c in corners], "number")
            self.bm.faces.ensure_lookup_table()
            face = self.bm.faces[-1]
            face[self.set_uv] = 1
            tile = list(METALS).index("number")
            for loop, (u, v) in zip(face.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
                loop[self.uv].uv = ((tile % TILES + (which % 2 + 0.03 + 0.94 * u) / 2) / TILES, (tile // TILES + (which // 2 + 0.03 + 0.94 * v) / 4) / TILES)

        self.mark("number", m, corners, 0.24, draw)

    def mark(self, what, m, outline, height, draw):
        """Draws a number or a stripe that must lie whole on one face, its top `height` above the plane of `m`."""
        before = set(self.bm.faces)
        draw()
        for face in self.bm.faces:
            if face not in before:
                face[self.marked] = 1
        self.marks.append((what, m.copy(), outline, height))

    def broken_marks(self):
        """The marks that something hides or cuts through, or that reach past the face they lie on."""
        always = {i for i, n in enumerate(self.nodes) if not later(n)}
        tree, bad = _bvh(f for f in self.bm.faces if f[self.of_node] in always and not f[self.marked]), []
        for what, m, outline, height in self.marks:
            out = (m.to_3x3() @ Vector((0, 0, 1))).normalized()
            middle = sum((Vector(p) for p in outline), Vector((0, 0))) / len(outline)
            for spot in [Vector(p).lerp(middle, s) for p in outline for s in (0.02, 0.4, 0.7)] + [middle]:
                p = m @ Vector((*spot, height + 0.03))
                over, under = tree.ray_cast(p, out, 1.5), tree.ray_cast(p, -out, height + 0.35)
                if over[0] is not None:
                    bad.append(what + " cut")
                    break
                if under[0] is None or under[1].dot(out) < 0.9:
                    bad.append(what + " past its face")
                    break
        return bad

    def screw(self, m, inner, outer, high, turns, metal, segs, thick=0.7):
        """An auger's blade about local Z, from 0 to `high`."""
        self.bm.faces.ensure_lookup_table()
        start, rows = len(self.bm.faces), []
        for i in range(segs + 1):
            a, h = math.tau * turns * i / segs, high * i / segs
            rows.append([self.bm.verts.new(m @ Vector((r * math.cos(a), r * math.sin(a), h + d))) for r, d in ((inner, -thick), (outer, -thick * 0.4), (outer, thick * 0.4), (inner, thick))])
        for low, top in zip(rows, rows[1:]):
            for k in range(3):
                self._face([low[k], low[k + 1], top[k + 1], top[k]], metal, k == 1)
        self._face(rows[0], metal)
        self._face(rows[-1], metal)
        self._solid(start)

    def wound(self, m, core, r, wire, turns, metal, segs):
        """Cable or wire in turns side by side, centred on the origin along local Z."""
        first = -(turns - 1) * wire
        profile = [(core, first - wire * 1.2)]
        for k in range(turns):
            h = first + k * wire * 2
            if self.fine:
                profile += [(r - wire * 0.5, h - wire), (r + wire * 0.35, h - wire * 0.45), (r + wire * 0.35, h + wire * 0.45)]
            else:
                profile += [(r - wire * 0.5, h - wire), (r + wire * 0.4, h, None, True)]
        self.lathe(m, profile + [(r - wire * 0.5, -first + wire), (core, -first + wire * 1.2)], metal, segs)

    def ball(self, m, r, metal, segs, steps):
        self.lathe(m, [(r * math.sin(math.pi * i / steps), -r * math.cos(math.pi * i / steps)) for i in range(steps + 1)], metal, segs)

    def nut(self, m, r, h, metal="steel"):
        """A hex nut with the end of its bolt."""
        if not self.fine:
            self.lathe(m, [(r, 0), (r * 0.9, h, None, True)], metal, 6)
            return
        self.lathe(m, [(r, 0), (r, h * 0.8, None, True), (r * 0.82, h)], metal, 6)
        self.lathe(m, [(r * 0.45, h * 0.9), (r * 0.45, h * 1.3, None, True), (r * 0.3, h * 1.45)], metal, 8)

    def _tree(self, names):
        wanted = {i for i, n in enumerate(self.nodes) if n in names}
        return _bvh(f for f in self.bm.faces if f[self.of_node] in wanted)

    def finish(self, size, shaded=True, one_piece=False):
        """One object per node, in metres, with vertex colour and a UV per metal for the shared atlas.
        `one_piece` is the part at rest: nothing moves and nothing has grown."""
        bm = self.bm
        if one_piece:
            names = list(self.nodes)
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if later(names[f[self.of_node]])], context="FACES")
            for f in bm.faces:
                f[self.of_node] = 0
            self.nodes = {"Body": Vector((0, 0, 0))}
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4], ngon_method="EAR_CLIP")
        bm.normal_update()
        self.colour = bm.loops.layers.float_color.new("Color")
        if shaded:
            self._shade()
        return {name: self._object(i, name, origin, size) for i, (name, origin) in enumerate(self.nodes.items())}

    def _shade(self):
        # A growth step is not there at first, so it throws no shade on the rest.
        always = [n for n in self.nodes if not later(n)]
        first, whole = self._tree(always), self._tree(list(self.nodes))
        rng = random.Random(7)
        rays = []
        while len(rays) < 40:
            v = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(0, 1)))
            if 0.1 < v.length < 1.0:
                rays.append(v.normalized())
        metals, nodes = list(METALS), list(self.nodes)
        for face in self.bm.faces:
            kind = metals[face[self.metal]]
            tree = first if nodes[face[self.of_node]] in always else whole
            base, bare = (Vector(linear(c)) for c in METALS[kind])
            to_face = face.normal.to_track_quat("Z", "Y")
            axis = max(range(3), key=lambda i: abs(face.normal[i]))
            for loop in face.loops:
                p = loop.vert.co
                eye = p.lerp(face.calc_center_median(), 0.08) + face.normal * 0.03
                open_sky = sum(1.0 - max(0.0, 1.0 - hit[3] / 6.0) if hit[3] is not None else 1.0
                               for hit in (tree.ray_cast(eye, to_face @ r, 6.0) for r in rays)) / len(rays)
                patch = noise.noise(p * 0.35) * 0.10 + noise.noise(p * 1.3 + Vector((9, 3, 1))) * 0.06
                colour = base.lerp(bare, 0.8 if face[self.worn] == 1 and open_sky > 0.45 else 0.0) * (1.0 + patch)
                colour = colour * (0.42 + 0.58 * open_sky ** 0.7)
                if kind in ("brass", "stamp"):
                    # Brass is polished where hands reach and black in its corners.
                    colour = colour.lerp(Vector(linear("2a2114")), min(0.75, max(0.0, 0.85 - open_sky) * 1.3))
                if face[self.worn] == RIM and loop.vert[self.edge]:
                    some = noise.noise(p * 0.8 + Vector((3, 7, 5)))
                    if kind == "gunmetal":
                        colour = colour.lerp(Vector(linear("9a9c9a")), max(0.0, min(0.8, 0.35 + some * 1.4)))
                    elif kind not in ENAMEL:
                        colour = colour.lerp(Vector(linear(RUST)), max(0.0, min(0.85, 0.5 + some * 1.2)))
                rust = max(0.0, 0.7 - open_sky) * (0.45 if kind in ("iron", "green", "steel") else 0.15)
                colour = colour.lerp(Vector(linear("4a2a1a")) * 0.6, rust)
                if face[self.worn] == CLEAN and loop.vert[self.edge]:
                    some = noise.noise(p * 0.9 + Vector((2, 5, 8)))
                    colour = colour.lerp(Vector(linear("9aa3a8")), max(0.0, min(0.9, 0.78 + some * 0.6)))
                if loop.vert[self.tint]:
                    colour = Vector(linear(self.tints[loop.vert[self.tint]])) * (1.0 + noise.noise(p * 1.1) * 0.12)
                if face[self.worn] == GLARE:
                    colour = Vector(linear("dff6ff" if kind == "glass" else "ffeec8"))
                loop[self.colour] = (*(max(0.0, min(1.0, c)) for c in colour), 1.0)
                if face[self.worn] == RIM and kind in ENAMEL:
                    loop[self.uv].uv = self._along_edge(face, loop.vert)
                elif face[self.worn] == CLEAN and kind in ENAMEL:
                    # The part of the strip that no chip reaches.
                    u, v = (0.5 + max(-0.45, min(0.45, p[i] / TILE_UNITS)) for i in range(3) if i != axis)
                    loop[self.uv].uv = ((face[self.metal] % TILES + u) / TILES, (face[self.metal] // TILES + STRIP * (0.93 + 0.05 * v)) / TILES)
                elif not face[self.set_uv]:
                    loop[self.uv].uv = _tile(face[self.metal], [p[i] for i in range(3) if i != axis])

    def _along_edge(self, face, vert):
        """In the strip: across the band from its edge, and along the edge from a place that differs from face to face."""
        rim = [v.co for v in face.verts if v[self.edge]]
        way = (rim[1] - rim[0]) if len(rim) > 1 else Vector((1, 0, 0))
        long = max(way.length, 1e-4)
        start = (rim[0].x * 3.1 + rim[0].y * 5.3 + rim[0].z * 7.7) % max(0.1, TILE_UNITS - long - 3.0)
        u = (1.5 + start + (vert.co - rim[0]).dot(way) / long) / TILE_UNITS
        v = STRIP * (0.04 if vert[self.edge] else 0.96)
        metal = face[self.metal]
        return ((metal % TILES + min(0.99, max(0.01, u))) / TILES, (metal // TILES + v) / TILES)

    def _object(self, index, name, origin, size):
        bm = self.bm.copy()
        layer = bm.faces.layers.int["node"]
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[layer] != index], context="FACES")
        bmesh.ops.translate(bm, vec=-origin, verts=bm.verts)
        bmesh.ops.scale(bm, vec=(size, size, size), verts=bm.verts)
        mesh = bpy.data.meshes.new(name)
        bm.to_mesh(mesh)
        bm.free()
        mesh.shade_smooth()
        mesh.set_sharp_from_angle(angle=SHADE_ANGLE)
        mesh.color_attributes.active_color = mesh.color_attributes["Color"]
        mesh.color_attributes.render_color_index = 0
        obj = bpy.data.objects.new(name, mesh)
        obj.location = origin * size
        bpy.context.scene.collection.objects.link(obj)
        return obj


# The atlas is four by four tiles, one per metal; a tile shows 34 units, more than any part is long.
# Its lowest part is the strip for the band beside an edge.
TILES, TILE_UNITS, STRIP = 4, 34.0, 0.2


def _bvh(some):
    verts, faces = [], []
    for f in some:
        faces.append(range(len(verts), len(verts) + len(f.verts)))
        verts += [v.co.copy() for v in f.verts]
    return BVHTree.FromPolygons(verts, faces)


def _tile(metal, flat):
    u = 0.5 + max(-0.48, min(0.48, flat[0] / TILE_UNITS))
    v = STRIP + (1 - STRIP) * 0.5 + max(-0.38, min(0.38, (flat[1] - 10.0) / TILE_UNITS))
    return ((metal % TILES + u) / TILES, (metal // TILES + v) / TILES)


def _inset(points, d):
    area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(points, points[1:] + points[:1]))
    d = d if area > 0 else -d
    out = []
    for i, p in enumerate(points):
        p, a, b = Vector(p[:2]), Vector(points[i - 1][:2]), Vector(points[(i + 1) % len(points)][:2])
        n1, n2 = ((v.normalized().yx * Vector((-1, 1))) for v in (p - a, b - p))
        half = n1 + n2
        half = half.normalized() if half.length > 1e-4 else n1
        out.append(tuple(p + half * (d / max(0.5, half.dot(n1)))))
    return out


def _rims(profile, metal):
    """A turned piece of painted or black metal gets a band of its own beside each broken edge. Also returns the rings at an edge."""
    def kind(point):
        return point[2] if len(point) > 2 and point[2] else metal

    def worn(k):
        return 0 <= k < len(profile) and len(profile[k]) > 3 and profile[k][3] is True

    out, rims = [], []
    for k, point in enumerate(profile):
        out.append(point)
        if k + 1 == len(profile) or (len(point) > 3 and point[3]) or kind(point) not in RUSTY:
            continue
        a, b = Vector(point[:2]), Vector(profile[k + 1][:2])
        long, below, above = (b - a).length, worn(k - 1), worn(k + 1)
        if long < RIM_WIDE * (1 + below + above) or min(a.x, b.x) < 1.2:
            continue
        if below:
            out[-1] = (a.x, a.y, kind(point), RIM)
            rims.append(len(out) - 1)
            p = a.lerp(b, RIM_WIDE / long)
            out.append((p.x, p.y, kind(point)))
        if above:
            p = a.lerp(b, 1 - RIM_WIDE / long)
            out.append((p.x, p.y, kind(point), RIM))
            rims.append(len(out))
    return out, rims


def _field(points, edge):
    """The part of a plate its worn band does not reach, or None where the plate is too narrow for one."""
    small = _inset(points, edge)
    for wide in (RIM_WIDE, RIM_WIDE * 0.6, RIM_WIDE * 0.35):
        inner = _inset(points, edge + wide)
        sides = [(Vector(small[i]) - Vector(small[i - 1]), Vector(inner[i]) - Vector(inner[i - 1])) for i in range(len(points))]
        if all(a.length > 0.8 and a.dot(b) > 0.2 * a.dot(a) for a, b in sides):
            return inner
    return None


def circle(r, n, centre=(0, 0), start=0.0):
    return [(centre[0] + r * math.cos(math.tau * i / n + start), centre[1] + r * math.sin(math.tau * i / n + start)) for i in range(n)]


def cut_corners(x, y, c):
    return [(-x + c, -y), (x - c, -y), (x, -y + c), (x, y - c), (x - c, y), (-x + c, y), (-x, y - c), (-x, -y + c)]
