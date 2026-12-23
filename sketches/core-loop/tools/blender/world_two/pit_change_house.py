"""The Pit's change house: a long open shed, clothes drawn up under the roof on chains, boots on the bench below.

One file, read by src/world/scene_set.gd. "whole" is everything that stands, as one mesh, for as long as nothing has
touched it. The same parts follow one by one ("post_0", "roof_1", "rail_0", "boot_07_a"), each with its origin in its own
middle; "bit_wall_3_5" is one board of wall_3, for when that wall is hit. What hangs has its origin at the beam, so it can
swing: "cloth_04" or "hook_12", and "chain_04", the end of the same chain that comes down behind and is tied to the rail.
Meshes wear the shared surfaces: canal_timber, canal_beam, sluice_iron, and flat_paint for cloth and leather.
Godot's axes in every number: x along the shed, y up, +z the open side.

  blender -b --threads 2 --python-exit-code 1 -P tools/blender/world_two/pit_change_house.py -- [--out FOLDER] [--render FOLDER]
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common
import cycles_device
from common import Part

for _slot, _metal in {"canal_timber": 0.0, "canal_beam": 0.0, "sluice_iron": 0.35, "flat_paint": 0.0}.items():
    common.SLOTS[_slot] = {"vc": True, "rough": 0.85, "metal": _metal}

NAME = "pit_change_house"
FRAMES_X = (-7.0, -2.333, 2.333, 7.0)
DEEP = 2.1
EAVES = 4.55
BEAM_Y = 4.62
SIZE = 1.3
STEP = 0.914
HUNG = 10
PLACES = 15

WOOD = (0.80, 0.82, 0.84)
OLD_WOOD = (0.62, 0.64, 0.66)
IRON = (0.34, 0.29, 0.26)
RUSTED = (0.55, 0.30, 0.17)
BRASS = (0.55, 0.42, 0.18)
DUST = (0.60, 0.54, 0.45)
CLOTH_DUST = (0.74, 0.67, 0.56)
LINEN = (0.80, 0.76, 0.66)


def at(x, y, z):
    return Vector((x, -z, y))


def shade(rgb, f):
    return tuple(min(max(c * f, 0.0), 1.0) for c in rgb)


def blend(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


# --- cloth ---------------------------------------------------------------------------------------------------

def table(rows, v):
    """A row between two rows of numbers, v from 0 to 1, eased."""
    k = min(int(v * (len(rows) - 1)), len(rows) - 2)
    t = v * (len(rows) - 1) - k
    return [a + (b - a) * t for a, b in zip(rows[k], rows[k + 1])]


class Tube:
    """A sewn tube of cloth hung from its first rows. rows: x, y (depth), z, half width, half depth."""

    def __init__(self, rows, around, down, rng, folds=0.10, pinch=1.0):
        self.around, self.down = around, down
        self.sewn, self.columns, self.rings = around, range(around), range(down)
        phase = [rng.uniform(0, math.tau) for _ in range(4)]
        self.points = []
        for j in range(down):
            v = j / (down - 1)
            x, y, z, wide, deep = table(rows, v)
            for i in range(around):
                a = math.tau * i / around
                wave = sum(math.sin(a * n + phase[k]) / (k + 1.5) for k, n in enumerate((3, 5, 7, 11)))
                r = 1.0 + folds * v * wave
                c, s = math.cos(a), math.sin(a)
                self.points.append(Vector((x + wide * r * math.copysign(abs(c) ** pinch, c), y + deep * r * s, z)))
        self.faces = [(j * around + i, (j + 1) * around + i, (j + 1) * around + (i + 1) % around, j * around + (i + 1) % around)
                      for j in range(down - 1) for i in range(around)]

    def crease(self, rng, deep, across=2.0, along=11.0):
        """Cloth that has been worn keeps the creases of the knee and the elbow."""
        seed = Vector((rng.uniform(0, 90), rng.uniform(0, 90), 0))
        for j in range(3, self.down):
            ring = [self.points[j * self.around + i] for i in range(self.around)]
            mid = sum(ring, Vector()) / self.around
            for i, p in enumerate(ring):
                a = math.tau * i / self.around
                n = noise.noise(Vector((math.cos(a) * across * 0.5, math.sin(a) * across * 0.5, p.z * along + math.sin(a * 2 + seed.x) * 0.7)) + seed)
                sharp = (1.0 - abs(n) * 2.6)
                self.points[j * self.around + i] = p + (p - mid).normalized() * deep * max(sharp, -0.6) * min(1.0, (j - 2) / 5)
        return self

    def thin(self, columns, rings):
        """Drops points once the cloth hangs. What stays keeps the direction it had among all of them, so the small folds
        are still in the light. columns, rings: how many, or which."""
        def pick(want, of, ends):
            return sorted({round(k * (of - ends) / (want - ends)) for k in range(want)}) if isinstance(want, int) else sorted(want)
        columns, rings = pick(columns, self.around, 0), pick(rings, self.down, 1)
        out = self.outward()
        keep = [j * self.around + i for j in rings for i in columns]
        self.points, self.normals = [self.points[k] for k in keep], [out[k] for k in keep]
        self.columns, self.rings = columns, rings
        n, m = self.around, self.down = len(columns), len(rings)
        self.faces = [(j * n + i, (j + 1) * n + i, (j + 1) * n + (i + 1) % n, j * n + (i + 1) % n) for j in range(m - 1) for i in range(n)]
        return self

    def outward(self):
        out = [Vector() for _ in self.points]
        for f in self.faces:
            a, b, c, d = (self.points[k] for k in f)
            n = (c - a).cross(d - b)
            for k in f:
                out[k] += n
        return [n.normalized() for n in out]

    def cell(self, k):
        """Which of the cells it was sewn from a face begins in."""
        return self.rings[k // self.around] * self.sewn + self.columns[k % self.around]

    def drape(self, pinned, over=(), frames=42, stiff=0.6, grow=0.05):
        mesh = bpy.data.meshes.new("drape")
        mesh.from_pydata(self.points, [], self.faces)
        obj = bpy.data.objects.new("drape", mesh)
        bpy.context.scene.collection.objects.link(obj)
        group = obj.vertex_groups.new(name="pin")
        for j in range(self.down):
            hold = pinned(j)
            if hold > 0.0:
                group.add(range(j * self.around, (j + 1) * self.around), hold, "REPLACE")
        solids = []
        for other in over:
            m = bpy.data.meshes.new("under")
            m.from_pydata(other.points, [], other.faces)
            o = bpy.data.objects.new("under", m)
            bpy.context.scene.collection.objects.link(o)
            o.modifiers.new("solid", "COLLISION")
            o.collision.thickness_outer = 0.008
            solids.append(o)
        cloth = obj.modifiers.new("cloth", "CLOTH")
        s = cloth.settings
        s.quality, s.mass, s.air_damping = 7, 0.35, 2.0
        s.tension_stiffness = s.compression_stiffness = 18.0
        s.shear_stiffness, s.bending_stiffness = 6.0, stiff
        s.shrink_min = -grow
        s.vertex_group_mass = "pin"
        cloth.collision_settings.use_collision = bool(solids)
        cloth.collision_settings.distance_min = 0.006
        cloth.collision_settings.use_self_collision = True
        cloth.collision_settings.self_distance_min = 0.006
        cloth.point_cache.frame_end = frames
        scene = bpy.context.scene
        for f in range(1, frames + 1):
            scene.frame_set(f)
        seen = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
        self.points = [v.co.copy() for v in seen.data.vertices]
        for o in [obj] + solids:
            bpy.data.objects.remove(o, do_unlink=True)
        scene.frame_set(1)
        return self


class Cloths:
    """Collects the draped pieces of one bundle, then writes them into a Part with dust and shade in the colour."""

    def __init__(self):
        self.sheets = []

    def add(self, points, faces, colour, dusty=1.0, normals=None):
        """colour: a triple, or a call (face index) -> triple. normals: where the points face, if not as their faces do."""
        self.sheets.append((points, faces, colour if callable(colour) else (lambda _k, c=colour: c), dusty, normals))

    def tube(self, t, colour, lined=0.2, dusty=1.0):
        """colour: a triple, or a call (cell as sewn) -> triple."""
        self.add(t.points, t.faces, (lambda k: colour(t.cell(k))) if callable(colour) else colour, dusty, t.normals)
        first = int((t.down - 1) * (1.0 - lined)) * t.around
        inside = [p - n * 0.0045 for p, n in zip(t.points, t.outward())]
        # Turned over, but split along the same corner as the cloth, or the two would cross where a cell is bent.
        self.add(inside, [(a, d, c, b) for a, b, c, d in t.faces[first:]],
                 shade(colour(0) if callable(colour) else colour, 0.42), 0.0, [-n for n in t.normals])

    def dots(self, t, cells, colour, out=0.004):
        """Single cells of the cloth as it was sewn, laid on what is left of it."""
        points = []
        for j, i in cells:
            for dj, di in ((0, 0), (1, 0), (1, 1), (0, 1)):
                a, b = max(k for k, v in enumerate(t.rings[:-1]) if v <= j), max(k for k, v in enumerate(t.columns) if v <= i)
                far = t.columns[b + 1] if b + 1 < t.around else t.sewn
                u, v = (j + dj - t.rings[a]) / (t.rings[a + 1] - t.rings[a]), (i + di - t.columns[b]) / (far - t.columns[b])
                around = [(a * t.around + b, (1 - u) * (1 - v)), ((a + 1) * t.around + b, u * (1 - v)),
                          (a * t.around + (b + 1) % t.around, (1 - u) * v), ((a + 1) * t.around + (b + 1) % t.around, u * v)]
                way = sum((t.normals[k] * w for k, w in around), Vector()).normalized()
                points.append((sum((t.points[k] * w for k, w in around), Vector()) + way * out, way))
        self.add([p for p, _w in points], [tuple(range(k, k + 4)) for k in range(0, len(points), 4)], colour, 1.0, [w for _p, w in points])

    def band(self, t, top, bottom, colour, out=0.008):
        """A strip round a tube: a belt, a hem, a cuff."""
        rows = []
        for j in range(top, bottom + 1):
            ring = [t.points[j * t.around + i] for i in range(t.around)]
            mid = sum(ring, Vector()) / t.around
            rows += [p + (Vector((p.x - mid.x, p.y - mid.y, 0)).normalized() * out) for p in ring]
        n = t.around
        self.add(rows, [(j * n + i, (j + 1) * n + i, (j + 1) * n + (i + 1) % n, j * n + (i + 1) % n)
                        for j in range(bottom - top) for i in range(n)], colour, 1.0, t.normals[top * n:(bottom + 1) * n])

    def patch(self, t, outline, colour, out=0.010, fine=0.07):
        """A flat shape (x, z) laid on the front of a tube: a lapel, a pocket, a shirt front."""
        tree = BVHTree.FromPolygons(t.points, t.faces)
        bm = bmesh.new()
        bm.faces.new([bm.verts.new((x, 0.0, z)) for x, z in outline])
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        for _ in range(3):
            long = [e for e in bm.edges if e.calc_length() > fine]
            if not long:
                break
            bmesh.ops.subdivide_edges(bm, edges=long, cuts=1)
            bmesh.ops.triangulate(bm, faces=bm.faces[:])
        depth = min(p.y for p in t.points)
        for v in bm.verts:
            hit = tree.ray_cast(Vector((v.co.x, depth - 1.0, v.co.z)), Vector((0, 1, 0)))[0]
            v.co.y = (hit.y if hit is not None else depth * 0.6) - out
        bm.normal_update()
        bm.verts.index_update()
        out = sum(f.normal.y * f.calc_area() for f in bm.faces) < 0
        faces = [tuple(v.index for v in (f.verts if out else reversed(f.verts))) for f in bm.faces]
        self.add([v.co.copy() for v in bm.verts], faces, colour)
        bm.free()

    def write(self, part, lift, rng):
        points, faces = [], []
        for pts, fcs, _c, _d, _n in self.sheets:
            base = len(points)
            points += pts
            faces += [tuple(k + base for k in f) for f in fcs]
        tree = BVHTree.FromPolygons(points, faces)
        rays = []
        for k in range(18):
            u, a = (k + 0.5) / 18, k * 2.39996
            rays.append((math.sqrt(1 - u * u) * math.cos(a), math.sqrt(1 - u * u) * math.sin(a), u))
        seed = Vector((rng.uniform(0, 90), rng.uniform(0, 90), rng.uniform(0, 90)))
        idx = part._slot("flat_paint")
        faces_to = part.bm.verts.layers.float_vector.new("faces_to")
        top = max(p.z for p in points)
        for pts, fcs, colour, dusty, normals in self.sheets:
            bm = bmesh.new()
            vs = [bm.verts.new(p) for p in pts]
            made = [bm.faces.new([vs[k] for k in f]) for f in fcs]
            bm.normal_update()
            way = {v: normals[k] if normals else v.normal.copy() for k, v in enumerate(vs)}
            open_to = {}
            for v in vs:
                if not v.link_faces:
                    continue
                turn = way[v].to_track_quat("Z", "Y")
                start = v.co + way[v] * 0.006
                hits = sum(1 for r in rays if tree.ray_cast(start, turn @ Vector(r), 0.22)[0] is not None)
                open_to[v] = 1.0 - 0.50 * hits / len(rays)
            news = {v: part.bm.verts.new(v.co + lift) for v in open_to}
            if normals:
                for v, new in news.items():
                    new[faces_to] = way[v]
            for k, f in enumerate(made):
                nf = part.bm.faces.new([news[v] for v in f.verts])
                nf.material_index, nf.smooth = idx, True
                base = colour(k)
                for loop, v in zip(nf.loops, f.verts):
                    grit = noise.noise(v.co * 9.0 + seed) * 0.5 + 0.5
                    lies = max(way[v].z, 0.0) ** 0.55 + 0.45 * max(0.0, 1.0 - (top - v.co.z) / 0.30)
                    dust = min(0.88, dusty * (0.07 + lies * (0.55 + 0.75 * grit)))
                    worn = 1.25 + 0.20 * noise.noise(v.co * 3.1 + seed)
                    loop[part.col] = common.rgba(shade(blend(shade(base, worn), CLOTH_DUST, dust), open_to[v]))
            bm.free()


def coat_rows(wide, long, hem):
    return [(0, 0, 0, 0.070, 0.060), (0, 0, -0.045, 0.150 * wide, 0.070), (0, 0, -0.095, 0.222 * wide, 0.072),
            (0, 0, -0.20, 0.232 * wide, 0.092), (0, 0, -0.20 - (long - 0.2) * 0.45, 0.215 * wide, 0.098),
            (0, 0, -long, 0.235 * wide * hem, 0.118 * hem)]


def sleeves(c, body, rng, colour, wide=1.0, long=0.60, cuff=None):
    for side in (-1, 1):
        x = side * 0.172 * wide
        swing, out = rng.uniform(-0.05, 0.03), rng.uniform(0.0, 0.04)
        rows = [(x, 0.0, -0.066, 0.030, 0.040), (x + side * 0.030, 0.0, -0.10, 0.050, 0.062), (x + side * 0.046, 0.0, -0.17, 0.055, 0.070),
                (x + side * (0.058 + out * 0.5), swing * 0.4, -0.085 - long * 0.55, 0.052, 0.064),
                (x + side * (0.062 + out), swing, -0.085 - long, 0.048, 0.056)]
        t = Tube(rows, 20, 30, rng, folds=0.10)
        t.drape(lambda j: 1.0 if j < 8 else (0.3 if j < 13 else 0.0), frames=20, grow=0.06)
        t.crease(rng, 0.007)
        t.thin(10, (0, 2, 4, 7, 10, 13, 16, 19, 22, 25, 27, 29))
        c.tube(t, colour, lined=0.12)
        if cuff:
            c.band(t, t.down - 2, t.down - 1, cuff, 0.005)


def legs(c, rng, colour, top, long, wide=1.0):
    """Two legs, creased down the front. Hung first, so that the coat falls over them."""
    out = []
    for side in (-1, 1):
        x = side * 0.078 * wide
        drift = rng.uniform(-0.03, 0.03)
        rows = [(x, 0.012, top, 0.080 * wide, 0.085), (x + drift * 0.4, 0.012, top - long * 0.4, 0.078 * wide, 0.090),
                (x + drift, 0.012 + rng.uniform(-0.02, 0.03), top - long, 0.074 * wide, 0.092)]
        t = Tube(rows, 22, 38, rng, folds=0.17, pinch=1.35)
        t.drape(lambda j: 1.0 if j < 2 else 0.0, frames=20, grow=0.08)
        t.crease(rng, 0.010)
        out.append(t)
    return out


def wear_legs(c, tubes, colour):
    for t in tubes:
        c.tube(t.thin(11, 20), colour, lined=0.1, dusty=0.45)


def both(points):
    return [points, [(-x, z) for x, z in reversed(points)]]


def striped(t, colour, line, every):
    return lambda k: line if (k % t.sewn) % every == 0 else colour


def checked(t, colour, line, every):
    return lambda k: blend(colour, line, 0.5 * ((k % t.sewn) % every == 0) + 0.5 * ((k // t.sewn) % every == 0))


def bundle(spec, rng):
    """One person's street clothes, its neck at the origin, in metres of a real body."""
    c = Cloths()
    kind, cloth = spec["kind"], spec["cloth"]
    if kind == "dress":
        rows = [(0, 0, 0, 0.085, 0.055), (0, 0, -0.06, 0.165, 0.066), (0, 0, -0.16, 0.185, 0.085), (0, 0, -0.38, 0.135, 0.090),
                (0, 0, -0.62, 0.215, 0.165), (0, 0, -0.90, 0.265, 0.215), (0, 0, -1.18, 0.310, 0.250)]
        body = Tube(rows, 60, 58, rng, folds=0.13)
        waist = round(0.5 * 57)
        body.drape(lambda j: 1.0 if j < 6 else (0.85 if abs(j - waist) < 2 else 0.0), frames=30, stiff=0.8, grow=0.03)
        body.thin(30, sorted({*range(0, 58, 3), 57, waist - 1, waist + 1}))
        c.tube(body, cloth)
        c.dots(body, [(k // 60, k % 60) for k in range(60 * 57) if (k * 7 + (k // 60) * 3) % 23 == 0], spec["line"])
        c.band(body, body.rings.index(waist - 1), body.rings.index(waist + 1), spec["trim"])
        sleeves(c, body, rng, cloth, 0.80, 0.20, spec["trim"])
        c.patch(body, [(-0.07, -0.02), (0.0, -0.10), (0.07, -0.02), (0.045, 0.0), (-0.045, 0.0)], spec["trim"])
        return c
    long = {"jacket": 0.74, "overcoat": 1.05, "shirt": 0.78, "waistcoat": 0.60}[kind]
    wide = spec.get("wide", 1.0)
    body = Tube(coat_rows(wide * (0.86 if kind == "waistcoat" else 1.0), long, 1.12 if kind == "overcoat" else 1.0), 52, 40, rng,
                folds=0.16 if kind == "shirt" else 0.11)
    under = legs(c, rng, spec["trousers"], -long + 0.22, spec.get("leg", 0.80))
    body.drape(lambda j: 1.0 if j < 15 else (0.4 if j < 18 else 0.0), over=under, frames=34, stiff=0.15 if kind == "shirt" else 1.2)
    body.crease(rng, 0.007 if kind == "shirt" else 0.004, 3.0, 7.0)
    wear_legs(c, under, spec["trousers"])
    # A stripe is one sewn cell wide, so both its edges stay.
    paint, columns, rings = cloth, 26, 17
    if spec.get("pattern") == "stripe":
        paint = striped(body, cloth, spec["line"], 4)
        columns = [k for k in range(52) if k % 4 < 2]
    elif spec.get("pattern") == "check":
        paint = checked(body, cloth, spec["line"], 5)
        columns, rings = [k for k in range(52) if k % 5 in (0, 1, 3)], [k for k in range(40) if k % 5 < 2 or k == 39]
    c.tube(body.thin(columns, rings), paint)
    if kind == "shirt":
        for side in both([(0.0, -0.045), (0.055, -0.085), (0.075, -0.030), (0.045, 0.004)]):
            c.patch(body, side, shade(cloth, 1.12), 0.012)
        c.patch(body, [(-0.013, -0.05), (-0.013, -long + 0.05), (0.013, -long + 0.05), (0.013, -0.05)], shade(cloth, 1.05), 0.006)
    else:
        deep = 0.34 if kind != "overcoat" else 0.40
        c.patch(body, [(0.0, -deep), (0.052, -0.02), (0.0, -0.035), (-0.052, -0.02)], spec.get("under", LINEN), 0.005)
        if "tie" in spec:
            c.patch(body, [(-0.012, -0.05), (-0.022, -deep + 0.05), (0.0, -deep + 0.02), (0.022, -deep + 0.05), (0.012, -0.05)], spec["tie"], 0.010)
        if kind != "waistcoat":
            for side in both([(0.004, -deep - 0.01), (0.088, -0.17), (0.066, -0.135), (0.096, -0.095), (0.062, 0.002), (0.040, -0.02)]):
                c.patch(body, side, shade(cloth, 1.16), 0.014)
            for side in both([(0.075, -long * 0.68), (0.165, -long * 0.66), (0.165, -long * 0.72), (0.075, -long * 0.74)]):
                c.patch(body, side, shade(cloth, 0.86), 0.010)
        c.patch(body, [(0.004, -deep), (0.004, -long + 0.02), (0.011, -long + 0.02), (0.011, -deep)], shade(cloth, 0.55), 0.004)
    for k in range(3):
        z = -0.40 - k * (long - 0.46) * 0.36
        c.patch(body, [(0.026 + 0.009 * math.cos(a), z + 0.009 * math.sin(a)) for a in (0, 1.257, 2.513, 3.77, 5.027)],
                spec.get("button", (0.16, 0.12, 0.09)), 0.016)
    if kind != "waistcoat":
        sleeves(c, body, rng, paint if not callable(paint) else cloth, wide, 0.60, shade(cloth, 1.05) if kind == "shirt" else None)
    if "scarf" in spec:
        for side, low in ((-1, 0.52), (1, 0.38)):
            c.patch(body, [(side * 0.035, 0.0), (side * 0.085, -0.02), (side * 0.10, -low), (side * 0.035, -low - 0.01)][::-side],
                    spec["scarf"], 0.030)
    return c


NAVY, BROWN, TWEED, SLATE = (0.13, 0.17, 0.25), (0.30, 0.20, 0.13), (0.42, 0.35, 0.25), (0.27, 0.29, 0.30)
CREAM, SKY, OLIVE, OCHRE = (0.80, 0.74, 0.60), (0.42, 0.52, 0.60), (0.29, 0.30, 0.19), (0.66, 0.47, 0.18)
WARDROBE = [
    {"kind": "jacket", "cloth": NAVY, "trousers": (0.20, 0.21, 0.24), "tie": (0.36, 0.30, 0.16), "hat": "felt", "felt": (0.22, 0.19, 0.16)},
    {"kind": "shirt", "cloth": CREAM, "trousers": BROWN, "leg": 0.74},
    {"kind": "jacket", "cloth": TWEED, "line": (0.25, 0.21, 0.16), "pattern": "check", "trousers": (0.33, 0.30, 0.25), "hat": "cap", "felt": (0.35, 0.31, 0.24), "wide": 1.06},
    {"kind": "dress", "cloth": SKY, "line": CREAM, "trim": CREAM},
    {"kind": "overcoat", "cloth": (0.17, 0.15, 0.14), "scarf": OCHRE, "trousers": SLATE, "leg": 0.62, "wide": 1.08},
    {"kind": "shirt", "cloth": (0.72, 0.72, 0.68), "line": (0.32, 0.38, 0.46), "pattern": "stripe", "trousers": (0.16, 0.17, 0.19)},
    {"kind": "waistcoat", "cloth": OLIVE, "trousers": (0.24, 0.20, 0.15), "leg": 0.92, "under": CREAM},
    {"kind": "jacket", "cloth": (0.44, 0.41, 0.36), "trousers": (0.40, 0.37, 0.32), "wide": 0.90, "leg": 0.70, "under": SKY},
    {"kind": "shirt", "cloth": OCHRE, "trousers": NAVY, "wide": 1.05, "leg": 0.84},
    {"kind": "jacket", "cloth": BROWN, "trousers": (0.45, 0.40, 0.30), "hat": "felt", "felt": (0.38, 0.33, 0.27), "tie": (0.20, 0.26, 0.30)},
]


# --- iron ----------------------------------------------------------------------------------------------------

def chain(p, a, b, colour, link=0.085, wire=0.0085):
    """Links turned a quarter from one to the next."""
    way = b - a
    count = max(2, round(way.length / (link * 0.78)))
    turn = way.to_track_quat("Z", "Y")
    for k in range(count):
        mid = a + way * ((k + 0.5) / count)
        spin = turn @ Matrix.Rotation(math.pi / 2 * (k % 2), 3, "Z").to_quaternion()
        ring = [mid + spin @ Vector((math.cos(t) * link * 0.29, 0, math.sin(t) * link * 0.55)) for t in (math.tau * q / 6 for q in range(6))]
        centre, idx, paint = mid, p._slot("sluice_iron"), common.rgba(colour)
        side = spin @ Vector((0, 1, 0))
        wires = []
        for v in ring:
            out = (v - centre).normalized()
            wires.append([p.bm.verts.new(v + (out * math.cos(t) + side * math.sin(t)) * wire) for t in (0.0, math.tau / 3, math.tau * 2 / 3)])
        for q in range(6):
            a3, b3 = wires[q], wires[(q + 1) % 6]
            for e in range(3):
                f = p.bm.faces.new((a3[e], b3[e], b3[(e + 1) % 3], a3[(e + 1) % 3]))
                f.material_index, f.smooth = idx, True
                for loop in f.loops:
                    loop[p.col] = paint


def bent(p, points, r, colour, segs=6):
    for a, b in zip(points, points[1:]):
        p.rod("sluice_iron", a, b, r, segs, colour)


def felt_hat(p, colour, lift, rng):
    n, rings = 24, [(0.0, 0.118, 0.10), (0.045, 0.118, 0.105), (0.055, 0.108, 0.095), (0.095, 0.095, 0.082), (0.075, 0.03, 0.05), (0.066, 0.004, 0.006)]
    brim = [(-0.018, 0.19, 0.165), (0.004, 0.155, 0.135)] + rings
    spin = Matrix.Rotation(rng.uniform(-0.5, 0.5), 4, "Z") @ Matrix.Rotation(rng.uniform(0.70, 0.90), 4, "X")
    idx = p._slot("flat_paint")
    grid = [[p.bm.verts.new(lift + 1.32 * (spin @ Vector((math.cos(a) * w, math.sin(a) * d, z + 0.018 * math.cos(2 * a) * (k < 2)))))
             for a in (math.tau * i / n for i in range(n))] for k, (z, w, d) in enumerate(brim)]
    for k in range(len(grid) - 1):
        for i in range(n):
            quad = [grid[k][i], grid[k][(i + 1) % n], grid[k + 1][(i + 1) % n], grid[k + 1][i]]
            for vs, dark in ((quad, 1.0), (quad[::-1], 0.5)) if k < 2 else ((quad, 1.0),):
                if vs is not quad:
                    vs = [p.bm.verts.new(v.co) for v in vs]
                f = p.bm.faces.new(vs)
                f.material_index, f.smooth = idx, True
                c = shade(colour, 0.35 if k == 2 else dark)
                c = blend(c, DUST, 0.42 if k in (0, 4) and dark == 1.0 else 0.16)
                for loop in f.loops:
                    loop[p.col] = common.rgba(c)


def flat_cap(p, colour, lift, rng):
    turn = (rng.uniform(0.6, 0.8), 0.08, rng.uniform(-0.4, 0.4))
    for faces in (p.uv("flat_paint", 0.175, 18, 10, loc=lift + Vector((0, 0, 0.03)), scale=(0.95, 1.05, 0.40), rot=turn, color=blend(colour, DUST, 0.3)),
                  p.uv("flat_paint", 0.13, 14, 6, loc=lift + Vector((0, -0.13, -0.10)), scale=(0.95, 0.72, 0.12), rot=turn, color=shade(colour, 0.7))):
        for f in faces:
            f.smooth = True


def hung(k, rng):
    spec, x = WARDROBE[k], place_x(k)
    p = Part("cloth_%02d" % k)
    neck = BEAM_Y - 0.46 - rng.uniform(0.0, 0.08)
    top = at(x, BEAM_Y, 0)
    lift = Vector((0, 0, 0))
    bundle(spec, rng).write(p, lift, rng)
    turn = Matrix.Rotation(rng.uniform(-0.22, 0.22), 4, "Z")
    faces_to = p.bm.verts.layers.float_vector["faces_to"]
    for v in p.bm.verts:
        v.co *= SIZE
        v[faces_to] = turn.to_3x3() @ v[faces_to]
    bmesh.ops.transform(p.bm, matrix=Matrix.Translation(at(x, neck, 0)) @ turn, verts=p.bm.verts[:])
    base = at(x, neck, 0)
    p.rod("canal_timber", base + turn @ Vector((-0.23, 0, -0.06)), base + turn @ Vector((0, 0, 0.0)), 0.013, 6, WOOD)
    p.rod("canal_timber", base + turn @ Vector((0.23, 0, -0.06)), base + turn @ Vector((0, 0, 0.0)), 0.013, 6, WOOD)
    bent(p, [base, base + Vector((0, 0, 0.09)), base + Vector((0.035, 0, 0.13)), base + Vector((0.02, 0, 0.175)), base + Vector((-0.02, 0, 0.17))], 0.008, IRON)
    if "hat" in spec:
        (felt_hat if spec["hat"] == "felt" else flat_cap)(p, spec["felt"], base + Vector((0, -0.07, 0.12)), rng)
    chain(p, base + Vector((0, 0, 0.17)), top, shade(RUSTED, 0.8))
    return p, top


def light(mesh):
    """The directions the fine cloth had. Wood, iron and hats have none and keep their own."""
    kept = mesh.attributes["faces_to"]
    mesh.normals_split_custom_set_from_vertices([tuple(d.vector) for d in kept.data])
    mesh.attributes.remove(mesh.attributes["faces_to"])


def empty_hook(k, rng):
    x = place_x(HUNG + k)
    p = Part("hook_%02d" % (HUNG + k))
    top, low = at(x, BEAM_Y, 0), at(x, 2.35 + (0.0, 0.06, -0.04, 0.03, -0.02)[k], 0)
    chain(p, low, top, shade(RUSTED, 0.9))
    # A miner's hook: a ring, and three prongs bent up round it.
    p.rod("sluice_iron", low + Vector((0, 0, -0.02)), low + Vector((0, 0, -0.24)), 0.017, 8, IRON)
    spin = rng.uniform(0, 2)
    for q in range(3):
        a = spin + math.tau * q / 3
        out = Vector((math.cos(a), math.sin(a), 0))
        foot = low + Vector((0, 0, -0.22))
        bent(p, [foot, foot + out * 0.07 + Vector((0, 0, -0.055)), foot + out * 0.145 + Vector((0, 0, -0.03)),
                 foot + out * 0.175 + Vector((0, 0, 0.05))], 0.015, shade(IRON, 1.25))
    return p, top


# --- boots ---------------------------------------------------------------------------------------------------

def loft(p, rings, colours, close=True):
    idx = p._slot("flat_paint")
    grid = [[p.bm.verts.new(v) for v in ring] for ring in rings]
    n = len(rings[0])
    for k in range(len(grid) - 1):
        for i in range(n):
            f = p.bm.faces.new((grid[k][i], grid[k][(i + 1) % n], grid[k + 1][(i + 1) % n], grid[k + 1][i]))
            f.material_index, f.smooth = idx, True
            for loop in f.loops:
                loop[p.col] = common.rgba(colours[k])
    if close:
        for ring, c in ((grid[0][::-1], colours[0]), (grid[-1], colours[-1])):
            f = p.bm.faces.new(ring)
            f.material_index = idx
            for loop in f.loops:
                loop[p.col] = common.rgba(c)


def boot(p, spec, side, m, rng):
    """One boot, toe to -y, its sole on z = 0, laid out by m."""
    n, leather = 14, spec["leather"]
    high, slump = spec["high"], rng.uniform(-0.02, 0.02)
    foot = []
    for y, w, h, low in ((0.075, 0.026, 0.055, 0.03), (0.062, 0.036, 0.085, 0.022), (0.02, 0.040, 0.118, 0.022), (-0.04, 0.041, 0.112, 0.022),
                         (-0.10, 0.046, 0.082, 0.022), (-0.155, 0.049, 0.066, 0.022), (-0.20, 0.042, 0.058, 0.022), (-0.222, 0.024, 0.045, 0.026)):
        mid = (h + low) / 2
        foot.append([m @ Vector((math.cos(a) * w + side * 0.012 * (y < -0.08), y, mid + math.sin(a) * (h - low) / 2)) for a in (math.tau * i / n for i in range(n))])
    loft(p, foot, [blend(shade(leather, 0.9), DUST, d) for d in (0.35, 0.3, 0.22, 0.25, 0.4, 0.5, 0.55, 0.55)])
    shaft = []
    steps = 7
    for k in range(steps):
        v = k / (steps - 1)
        z, r = 0.075 + (high - 0.075) * v, 0.041 + 0.008 * v + 0.004 * math.sin(k * 2.4)
        lean = Vector((slump * v * v, 0.022 + 0.012 * v, z))
        shaft.append([m @ (lean + Vector((math.cos(a) * r, math.sin(a) * r * 1.12, 0.010 * math.sin(a) * v))) for a in (math.tau * i / n for i in range(n))])
    inner = [[m @ (Vector((slump, 0.034, high - 0.004 - q * 0.05)) + Vector((math.cos(a) * 0.041, math.sin(a) * 0.046, 0))) for a in (math.tau * i / n for i in range(n))] for q in range(2)]
    loft(p, shaft + inner, [blend(leather, DUST, 0.30 - 0.2 * k / steps) for k in range(steps)] + [shade(leather, 0.35), (0.03, 0.025, 0.02)], close=False)
    f = p.bm.faces.new([p.bm.verts.new(v) for v in inner[1]])
    f.material_index = p._slot("flat_paint")
    for loop in f.loops:
        loop[p.col] = common.rgba((0.03, 0.025, 0.02))
    sole = [(-0.030, 0.078), (0.030, 0.078), (0.042, 0.03), (0.040, -0.04), (0.052, -0.12), (0.050, -0.18), (0.028, -0.226), (-0.018, -0.226), (-0.044, -0.18), (-0.046, -0.12), (-0.038, -0.04), (-0.040, 0.03)]
    rings = [[m @ Vector((x * grow, y * grow, z)) for x, y in sole] for z, grow in ((0.0, 1.0), (0.026, 1.03))]
    loft(p, rings, [(0.09, 0.075, 0.06)] * 2)
    lace = spec.get("lace", (0.12, 0.09, 0.07))
    for k in range(4 if high > 0.14 else 2):
        z, y = 0.112 + k * 0.026, -0.036 + k * 0.010
        p.rod("flat_paint", m @ Vector((-0.026, y, z)), m @ Vector((0.026, y, z + 0.008)), 0.0036, 4, lace)
    if spec.get("sock"):
        cuff = [[m @ (Vector((slump, 0.034, high - 0.02 + q)) + Vector((math.cos(a) * w, math.sin(a) * w * 1.1, 0.012 * math.sin(3 * a)))) for a in (math.tau * i / n for i in range(n))]
                for q, w in ((0.0, 0.043), (0.035, 0.050), (0.028, 0.060), (-0.035, 0.060))]
        loft(p, cuff, [spec["sock"], shade(spec["sock"], 1.1), spec["sock"], shade(spec["sock"], 0.7)], close=False)


BLACK, TAN, OXBLOOD = (0.10, 0.09, 0.085), (0.42, 0.27, 0.15), (0.24, 0.11, 0.08)
SHOES = [
    {"leather": BLACK, "high": 0.12, "gap": 0.055}, {"leather": TAN, "high": 0.21}, {"leather": BROWN, "high": 0.17, "sock": (0.55, 0.52, 0.46)},
    {"leather": OXBLOOD, "high": 0.13, "size": 0.82, "gap": 0.05}, {"leather": BLACK, "high": 0.24}, {"leather": (0.32, 0.24, 0.17), "high": 0.19, "lying": True},
    {"leather": BROWN, "high": 0.22}, {"leather": TAN, "high": 0.12, "size": 0.9}, {"leather": BLACK, "high": 0.18, "sock": (0.36, 0.30, 0.22)},
    {"leather": (0.36, 0.22, 0.14), "high": 0.14, "gap": 0.05}, {"leather": BROWN, "high": 0.25, "size": 1.06}, {"leather": BLACK, "high": 0.16},
    {"leather": TAN, "high": 0.18, "size": 0.94}, {"leather": (0.20, 0.17, 0.14), "high": 0.23}, {"leather": OXBLOOD, "high": 0.17, "lying": True},
]
BENCH_Y, BENCH_Z = 0.62, 0.95


def pair(k, rng):
    spec, x = SHOES[k], place_x(k)
    out = []
    size = 1.28 * spec.get("size", 1.0)
    for side in (-1, 1):
        p = Part("boot_%02d_%s" % (k, "ab"[side > 0]))
        yaw = side * rng.uniform(0.02, 0.16) + rng.uniform(-0.06, 0.06)
        spot = at(x + side * spec.get("gap", 0.062) * size, BENCH_Y, BENCH_Z - 0.09 + rng.uniform(-0.015, 0.02))
        m = Matrix.Translation(spot) @ Matrix.Rotation(yaw, 4, "Z")
        if spec.get("lying") and side > 0:
            m = Matrix.Translation(spot + Vector((0.13, 0, 0.052 * size))) @ Matrix.Rotation(0.7, 4, "Z") @ Matrix.Rotation(math.pi / 2, 4, "Y")
        boot(p, spec, side, m @ Matrix.Scale(size, 4), rng)
        out.append(p)
    return out


# --- the shed ------------------------------------------------------------------------------------------------

def place_x(k):
    return -6.4 + k * STEP


def tone(rng, base=WOOD, spread=0.13):
    return shade(base, rng.uniform(1 - spread, 1 + spread))


def beam(p, a, b, w, h, rng, base=WOOD):
    """w is its width seen from above, h its height, for a beam that lies along the shed."""
    if abs(b[0] - a[0]) > abs(b[1] - a[1]) + abs(b[2] - a[2]):
        w, h = h, w
    stands = abs(b[1] - a[1]) > abs(b[0] - a[0]) + abs(b[2] - a[2])
    p.beam("canal_timber" if stands else "canal_beam", at(*a), at(*b), w, h, color=tone(rng, base), roll=0.0)


def posts(rng):
    out = []
    for z in (DEEP, -DEEP):
        for x in FRAMES_X:
            p = Part("post_%d" % len(out))
            lean = rng.uniform(-0.03, 0.03)
            beam(p, (x, 0.10, z), (x + lean, EAVES, z), 0.25, 0.25, rng)
            for side in (-1, 1):
                if abs(x + side * 0.7) < 7.1:
                    beam(p, (x + side * 0.06, EAVES - 0.85, z), (x + side * 0.72, EAVES - 0.10, z), 0.13, 0.11, rng, OLD_WOOD)
            for y in (0.35, EAVES - 0.62):
                p.rod("sluice_iron", at(x, y, z + 0.115), at(x, y, z + 0.15), 0.035, 6, shade(RUSTED, 0.8))
            out.append(p)
    return out


class Bits(Part):
    """A Part made of loose things: split() is called where one ends and the next begins."""

    def __init__(self, name):
        super().__init__(name)
        self.ends = []

    def split(self):
        self.ends.append(len(self.bm.verts))

    def bits(self):
        self.bm.verts.ensure_lookup_table()
        edges = sorted({0, len(self.bm.verts), *self.ends})
        idx = {v: k for k, v in enumerate(self.bm.verts)}
        out = []
        for n, (lo, hi) in enumerate(zip(edges, edges[1:])):
            part = Part("bit_%s_%d" % (self.name, n))
            new = {}
            for f in self.bm.faces:
                if lo <= idx[f.verts[0]] < hi:
                    for v in f.verts:
                        if v not in new:
                            new[v] = part.bm.verts.new(v.co)
                    g = part.bm.faces.new([new[v] for v in f.verts])
                    g.material_index, g.smooth = part._slot(self.slots[f.material_index]), f.smooth
                    for a, b in zip(g.loops, f.loops):
                        a[part.col] = b[self.col]
            out.append(part)
        return out


def boards(p, a, b, height, rng, missing=()):
    """Upright boards on two rails from a to b, each point (x, z)."""
    run = Vector((b[0] - a[0], b[1] - a[1]))
    count = round(run.length / 0.235)
    way = run.normalized()
    for y in (0.42, height - 0.30):
        beam(p, (a[0], y, a[1]), (b[0], y, b[1]), 0.07, 0.10, rng, OLD_WOOD)
    for k in range(count):
        if k in missing:
            continue
        p.split()
        mid = Vector(a) + way * ((k + 0.5) * run.length / count)
        off = Vector((-way.y, way.x)) * 0.055
        low, high = rng.uniform(0.02, 0.10), height + rng.uniform(-0.05, 0.05)
        tip = way * rng.uniform(-0.018, 0.018)
        foot, head = at(mid.x + off.x, low, mid.y + off.y), at(mid.x + off.x + tip.x, high, mid.y + off.y + tip.y)
        m, length = common.aim(foot, head)
        flat = common.mtx((0, 0, 0), (0, 0, 0), (0.21, 0.032, length) if abs(way.x) > 0.5 else (0.032, 0.21, length))
        flat = Matrix.Translation((foot + head) / 2) @ Matrix.Rotation(rng.uniform(-0.03, 0.03), 4, "Z") @ flat
        r = bmesh.ops.create_cube(p.bm, size=1.0, matrix=flat)
        p.paint(p._faces(r["verts"]), "canal_timber", tone(rng, WOOD if rng.random() < 0.7 else OLD_WOOD, 0.2))


def walls(rng):
    out = []
    for b in range(3):
        for half in range(2):
            x0 = FRAMES_X[b] + (FRAMES_X[b + 1] - FRAMES_X[b]) * half / 2
            x1 = FRAMES_X[b] + (FRAMES_X[b + 1] - FRAMES_X[b]) * (half + 1) / 2
            p = Bits("wall_%d" % len(out))
            boards(p, (x0, -DEEP), (x1, -DEEP), 1.80, rng, missing=(4,) if len(out) in (1, 4) else ())
            out.append(p)
    for x in (-7.0, 7.0):
        for z0, z1 in ((-DEEP, 0.0), (0.0, DEEP)):
            p = Bits("wall_%d" % len(out))
            boards(p, (x, z0), (x, z1), 1.80, rng, missing=(6,) if len(out) == 9 else ())
            out.append(p)
    return out


def roof_y(z):
    return EAVES + 0.34 - 0.075 * (z + DEEP)


def sheet(p, x, wide, z0, z1, lift, colour, slip):
    waves, idx = 9, p._slot("sluice_iron")
    n = waves * 4
    for flip in (False, True):
        rows = []
        for z in (z0 + slip, (z0 + z1) / 2 + slip, z1 + slip):
            rows.append([p.bm.verts.new(at(x - wide / 2 + wide * i / n, roof_y(z) + lift + 0.017 * math.sin(math.tau * i / 4) - (0.004 if flip else 0), z)) for i in range(n + 1)])
        for a, b in zip(rows, rows[1:]):
            for i in range(n):
                quad = (a[i], b[i], b[i + 1], a[i + 1])
                f = p.bm.faces.new(quad if not flip else quad[::-1])
                f.material_index, f.smooth = idx, True
                worn = shade(colour, 0.92 + 0.1 * math.sin(i * 1.7 + x * 5))
                for loop in f.loops:
                    loop[p.col] = common.rgba(worn if not flip else shade(worn, 0.8))


def roofs(rng):
    out = []
    for b in range(3):
        p = Part("roof_%d" % b)
        x0, x1 = FRAMES_X[b], FRAMES_X[b + 1]
        for z in (DEEP, -DEEP):
            beam(p, (x0, EAVES + 0.11, z), (x1, EAVES + 0.11, z), 0.20, 0.22, rng)
        for x in ((x0, x1) if b == 2 else (x0,)):
            beam(p, (x, roof_y(-2.5) - 0.13, -2.5), (x, roof_y(2.6) - 0.13, 2.6), 0.13, 0.20, rng)
        for x in (x0 + (x1 - x0) / 3, x0 + (x1 - x0) * 2 / 3):
            beam(p, (x, roof_y(-2.5) - 0.13, -2.5), (x, roof_y(2.6) - 0.13, 2.6), 0.10, 0.16, rng, OLD_WOOD)
        for z in (-2.35, -1.1, 0.9, 2.45):
            beam(p, (x0 - 0.2 * (b == 0), roof_y(z) - 0.03, z), (x1 + 0.2 * (b == 2), roof_y(z) - 0.03, z), 0.09, 0.07, rng, OLD_WOOD)
        beam(p, (x0, BEAM_Y + 0.09, 0), (x1, BEAM_Y + 0.09, 0), 0.17, 0.19, rng)
        cover = 6
        wide = (x1 - x0) / cover
        for k in range(cover):
            if (b, k) in ((0, 2), (1, 2), (1, 5)):
                continue
            rust = blend(RUSTED, (0.62, 0.58, 0.53), rng.uniform(0.15, 0.85))
            slip = 0.34 if (b, k) == (2, 1) else rng.uniform(-0.03, 0.04)
            sheet(p, x0 + (k + 0.5) * wide, wide + 0.09, -2.55, 2.65, 0.028 + 0.008 * (k % 2), rust, slip)
        out.append(p)
    for k in range(PLACES):
        p = out[min(2, int((place_x(k) + 7.0) / 4.667))]
        x = place_x(k)
        p.rod("sluice_iron", at(x, BEAM_Y - 0.02, -0.11), at(x, BEAM_Y - 0.02, 0.11), 0.022, 8, IRON)
        p.rod("sluice_iron", at(x + 0.05, BEAM_Y + 0.06, -0.12), at(x + 0.05, BEAM_Y + 0.06, -0.17), 0.075, 12, shade(IRON, 1.2))
    return out


def rails(rng):
    """Where each chain comes down behind the clothes and is tied, every pin with its blank tag: rails, then chains."""
    out, ends = [], []
    for b in range(3):
        p = Part("rail_%d" % b)
        x0, x1 = FRAMES_X[b], FRAMES_X[b + 1]
        beam(p, (x0 + 0.1, 1.42, -DEEP + 0.18), (x1 - 0.1, 1.42, -DEEP + 0.18), 0.07, 0.17, rng)
        for k in range(PLACES):
            x = place_x(k)
            if not x0 <= x < x1:
                continue
            z = -DEEP + 0.23
            p.rod("sluice_iron", at(x, 1.42, z - 0.02), at(x, 1.45, z + 0.09), 0.014, 6, IRON)
            p.rod("sluice_iron", at(x + 0.10, 1.43, z - 0.01), at(x + 0.10, 1.43, z + 0.012), 0.036, 12, BRASS)
            c = Part("chain_%02d" % k)
            ends.append((c, at(x + 0.05, BEAM_Y + 0.02, -0.16)))
            chain(c, at(x, 1.44, z + 0.06), at(x + 0.05, BEAM_Y + 0.02, -0.16), shade(RUSTED, 0.75), 0.095, 0.0085)
            slack = 0.55 if k < HUNG else 0.18
            chain(c, at(x - 0.02, 1.42, z + 0.07), at(x - 0.03, 1.42 - slack, z + 0.05), shade(RUSTED, 0.75), 0.095, 0.0085)
        out.append(p)
    return out, ends


def benches(rng):
    out = []
    for b in range(3):
        p = Bits("bench_%d" % b)
        x0, x1 = (-6.75, -2.25, 2.25)[b], (-2.30, 2.20, 6.75)[b]
        for off in (-0.125, 0.125):
            p.split()
            beam(p, (x0, BENCH_Y - 0.03, BENCH_Z + off), (x1, BENCH_Y - 0.03 + rng.uniform(-0.008, 0.008), BENCH_Z + off), 0.24, 0.058, rng, shade(WOOD, 1.12))
        for x in (x0 + 0.35, (x0 + x1) / 2, x1 - 0.35):
            p.split()
            for side in (-1, 1):
                beam(p, (x, 0.0, BENCH_Z + side * 0.21), (x, BENCH_Y - 0.06, BENCH_Z + side * 0.11), 0.09, 0.06, rng, OLD_WOOD)
            beam(p, (x, 0.26, BENCH_Z - 0.17), (x, 0.26, BENCH_Z + 0.17), 0.05, 0.08, rng, OLD_WOOD)
        out.append(p)
    return out


def footing(rng):
    p = Part("footing")
    for z in (DEEP, -DEEP):
        for x in FRAMES_X:
            p.box("canal_timber", (0.46, 0.46, 0.16), at(x, 0.05, z), (0, 0, rng.uniform(-0.1, 0.1)), tone(rng, OLD_WOOD))
    for b in range(5):
        x = -6.0 + b * 3.0
        for k in range(4):
            beam(p, (x - 1.42, 0.045, 1.72 + k * 0.17), (x + 1.42, 0.045 + rng.uniform(0, 0.01), 1.72 + k * 0.17), 0.14, 0.035, rng)
        for e in (-1.1, 0, 1.1):
            beam(p, (x + e, 0.012, 1.62), (x + e, 0.012, 2.33), 0.08, 0.03, rng, OLD_WOOD)
    return p


# --- writing -------------------------------------------------------------------------------------------------

def stand(part, root, origin=None):
    """Into the scene with its origin in its own middle, unless told where."""
    if origin is None:
        lo = [min(v.co[k] for v in part.bm.verts) for k in range(3)]
        hi = [max(v.co[k] for v in part.bm.verts) for k in range(3)]
        origin = [(a + b) / 2 for a, b in zip(lo, hi)]
    smooth = [f.smooth for f in part.bm.faces]
    obj = part.to_object(origin=origin, parent=root)
    del smooth
    return obj


def join(name, objs, root):
    copies = []
    for o in objs:
        c = o.copy()
        c.data = o.data.copy()
        c.parent = None
        c.matrix_world = Matrix.Translation(Vector(o["world_origin"]))
        bpy.context.scene.collection.objects.link(c)
        copies.append(c)
    bpy.context.view_layer.update()
    for o in bpy.context.scene.objects:
        o.select_set(False)
    for c in copies:
        c.select_set(True)
    bpy.context.view_layer.objects.active = copies[0]
    bpy.ops.object.join()
    whole = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    whole.name = whole.data.name = name
    whole["world_origin"] = [0.0, 0.0, 0.0]
    whole.parent = root
    return whole


def build():
    common.reset()
    root = common.empty("PitChangeHouse")
    rng = random.Random(1912)
    loose = walls(rng) + benches(rng)
    ties, ends = rails(rng)
    bits = [stand(b, root) for p in loose for b in p.bits()]
    still = [stand(p, root) for p in posts(rng) + roofs(rng) + loose + ties] + [stand(p, root, top) for p, top in ends]
    still += [stand(p, root) for k in range(PLACES) for p in pair(k, random.Random(300 + k))]
    still.append(stand(footing(rng), root, (0, 0, 0)))
    pick = os.environ.get("PICK")
    for k in range(HUNG) if not pick else map(int, pick.split(",")):
        part, top = hung(k, random.Random(40 + k))
        light(stand(part, root, top).data)
    for k in range(PLACES - HUNG):
        part, top = empty_hook(k, random.Random(80 + k))
        stand(part, root, top)
    whole = join("whole", still, root)
    return root, still + bits, whole


def render(folder, root, still):
    """Three looks for the eye of whoever builds it; nothing the game uses."""
    for o in still:
        o.hide_render = True
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples, scene.cycles.use_denoising = 32, True
    scene.render.resolution_x, scene.render.resolution_y = 1600, 900
    scene.view_settings.exposure = 1.1
    cycles_device.use(scene)
    world = bpy.data.worlds.new("sky")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.50, 0.62, 0.80, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.8
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.data.angle = 4.0, 0.01
    sun.rotation_euler = (math.radians(-38), math.radians(25), 0)
    scene.collection.objects.link(sun)
    for size, loc in (((80, 80), (0, 0, 0)),):
        bpy.ops.mesh.primitive_plane_add(size=size[0], location=loc)
        bpy.context.object.data.materials.append(common._flat("ground", "b9b0a0"))
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 24, 10), scale=(80, 1, 24))
    bpy.context.object.data.materials.append(common._flat("cliff", "8f8a80"))
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    os.makedirs(folder, exist_ok=True)
    for name, eye, aim_at, lens in (("front", (0, 1.6, 11.5), (0, 2.4, 0), 27), ("clothes", (-3.4, 2.2, 5.6), (-3.0, 3.2, 0), 32),
                                    ("clothes_right", (1.2, 2.2, 5.6), (1.6, 3.1, 0), 32), ("boots", (-4.2, 1.35, 3.2), (-4.4, 0.7, 0.9), 34)):
        cam.location, cam.data.lens = at(*eye), lens
        cam.rotation_euler = (at(*aim_at) - at(*eye)).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(folder, name + ".png")
        bpy.ops.render.render(write_still=True)


def main():
    opts = common.args()
    root, still, whole = build()
    folder = opts["out"] or os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../assets/models/world_two")
    common.export(root, os.path.join(folder, NAME + ".glb"))
    print("whole", common.tris(whole), "all", common.tri_total(root))
    if opts["render"]:
        render(opts["render"], root, still)


main()
