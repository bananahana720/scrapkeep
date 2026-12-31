"""The great track's own pieces, built from first principles and written as GLBs.

    python3 tools/blender/track/build_track_parts.py -- <out folder> [part ...]

Lengths are metres, axes the game's: x right, y up, z ahead. Every surface has the one material track_finish
(assets/materials/track). The vertex colour tells it the rest: red is wear and the dark of corners, green the finish, by its place
in FINISHES.
"""
import math
import os
import random
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["/tmp/track_parts"]
OUT = ARGS[0]
# Half as wide as a gateway over a siding, and as high as where its round begins.
ARCH = 11.0
# In the order of the table in assets/shaders/track_finish.gdshader.
FINISHES = ("track_stone", "track_clay", "track_bronze", "track_timber", "track_glaze", "track_lamp", "track_dark")
AO_RAYS = 18
AO_M = 2.6


def material():
    return bpy.data.materials.get("track_finish") or bpy.data.materials.new("track_finish")


def g(x, y, z):
    """The game's axes to Blender's."""
    return Vector((x, -z, y))


class Piece:
    """One drawn mesh of several materials."""

    def __init__(self, name, smooth_deg=38.0):
        self.name = name
        self.bm = bmesh.new()
        self.tone = self.bm.verts.layers.float.new("tone")
        self.smooth_deg = smooth_deg

    def take(self, verts, faces, mat, tone=1.0):
        made = [self.bm.verts.new(v) for v in verts]
        for v in made:
            v[self.tone] = tone
        k = FINISHES.index(mat)
        for f in faces:
            if len(set(f)) < 3:
                continue
            try:
                face = self.bm.faces.new([made[i] for i in f])
                face.material_index = k
            except ValueError:
                pass
        return made

    def box(self, at, size, mat, yaw=0.0, pitch=0.0, roll=0.0, bevel=0.06, tone=1.0, taper=1.0):
        """`taper` is the top's share of the foot."""
        b = min(bevel, min(size) * 0.45)
        hx, hy, hz = (s * 0.5 for s in size)
        turn = Matrix.Rotation(yaw, 3, "Y") @ Matrix.Rotation(pitch, 3, "X") @ Matrix.Rotation(roll, 3, "Z")
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0)
        for v in tmp.verts:
            k = taper if v.co.y > 0 else 1.0
            v.co = Vector((v.co.x * 2 * hx * k, v.co.y * 2 * hy, v.co.z * 2 * hz * k))
        if b > 0.004:
            bmesh.ops.bevel(tmp, geom=list(tmp.edges), offset=b, segments=1, affect="EDGES")
        tmp.verts.ensure_lookup_table()
        where = Vector(at)
        verts = [g(*(turn @ v.co + where)) for v in tmp.verts]
        tmp.verts.index_update()
        faces = [[v.index for v in f.verts] for f in tmp.faces]
        tmp.free()
        return self.take(verts, faces, mat, tone)

    def lathe(self, profile, mat, at=(0, 0, 0), segs=32, turn=None, tone=1.0, part=1.0):
        """Rows of (radius, height), turned round the y axis."""
        turn = turn or Matrix.Identity(3)
        where = Vector(at)
        verts, faces = [], []
        count = segs if part >= 1.0 else segs + 1
        for r, y in profile:
            for i in range(count):
                a = math.tau * part * i / segs
                verts.append(g(*(turn @ Vector((r * math.sin(a), y, r * math.cos(a))) + where)))
        for k in range(len(profile) - 1):
            for i in range(segs):
                j = (i + 1) % count
                faces.append([k * count + i, k * count + j, (k + 1) * count + j, (k + 1) * count + i])
        made = self.take(verts, faces, mat, tone)
        return made

    def tube(self, points, radius, mat, segs=10, tone=1.0, flat=1.0, cap=True):
        pts = [Vector(p) for p in points]
        verts, faces = [], []
        side = None
        for i, p in enumerate(pts):
            way = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            if side is None:
                side = way.cross(Vector((0, 1, 0)) if abs(way.y) < 0.9 else Vector((1, 0, 0))).normalized()
            side = (side - way * side.dot(way)).normalized()
            up = side.cross(way)
            for k in range(segs):
                a = math.tau * k / segs
                verts.append(g(*(p + side * math.cos(a) * radius + up * math.sin(a) * radius * flat)))
        for i in range(len(pts) - 1):
            for k in range(segs):
                n = (k + 1) % segs
                faces.append([i * segs + k, i * segs + n, (i + 1) * segs + n, (i + 1) * segs + k])
        if cap:
            faces.append(list(range(segs)))
            faces.append(list(range((len(pts) - 1) * segs, len(pts) * segs)))
        return self.take(verts, faces, mat, tone)

    def rivet(self, at, out, size, mat="track_bronze"):
        n = Vector(out).normalized()
        a = n.orthogonal().normalized()
        b = n.cross(a)
        at = Vector(at)
        verts, faces = [], []
        for r, up in ((1.0, -0.2), (0.86, 0.38), (0.45, 0.66)):
            for i in range(6):
                t = math.tau * i / 6
                verts.append(g(*(at + (a * math.cos(t) + b * math.sin(t)) * r * size + n * up * size)))
        verts.append(g(*(at + n * 0.76 * size)))
        for k in range(2):
            for i in range(6):
                j = (i + 1) % 6
                faces.append([k * 6 + i, k * 6 + j, k * 6 + 6 + j, k * 6 + 6 + i])
        faces += [[12 + i, 12 + (i + 1) % 6, 18] for i in range(6)]
        self.take(verts, faces, mat, 1.08)

    def finish(self, ao=True, grain=0.10, outward=False, inward=False):
        """`outward`: a skin on a ball round the origin, where an open strip cannot tell its own outside. `inward`: one seen from within."""
        bmesh.ops.recalc_face_normals(self.bm, faces=list(self.bm.faces))
        if outward or inward:
            seen = set()
            for start in self.bm.faces:
                if start in seen:
                    continue
                island, todo = [], [start]
                seen.add(start)
                while todo:
                    f = todo.pop()
                    island.append(f)
                    for e in f.edges:
                        for o in e.link_faces:
                            if o not in seen:
                                seen.add(o)
                                todo.append(o)
                # A closed piece looks away from its own middle, an open one away from the ball's.
                shut = all(len(e.link_faces) == 2 for f in island for e in f.edges)
                if not shut and (sum((f.calc_center_median()).dot(f.normal) for f in island) < 0) != inward:
                    bmesh.ops.reverse_faces(self.bm, faces=island)
        self.bm.normal_update()
        shade = {}
        tree = BVHTree.FromBMesh(self.bm) if ao else None
        rng = random.Random(5)
        rays = [Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1))).normalized() for _ in range(AO_RAYS)]
        for v in self.bm.verts:
            k = v[self.tone] * (1.0 + grain * noise.noise(v.co * 0.35) + grain * 0.6 * noise.noise(v.co * 1.9))
            if tree is not None:
                shut = 0.0
                for r in rays:
                    way = r if r.dot(v.normal) > 0 else -r
                    hit = tree.ray_cast(v.co + v.normal * 0.03, way, AO_M)
                    if hit[0] is not None:
                        shut += 1.0 - hit[3] / AO_M
                k *= 1.0 - 0.62 * shut / AO_RAYS
            shade[v] = max(0.05, min(1.0, k * 0.9))
        colour = self.bm.loops.layers.float_color.new("Color")
        for f in self.bm.faces:
            for loop in f.loops:
                s = shade[loop.vert]
                loop[colour] = (s, (f.material_index + 0.5) / 8.0, 0.0, 1.0)
            f.material_index = 0
        bmesh.ops.triangulate(self.bm, faces=list(self.bm.faces))
        self.bm.verts.layers.float.remove(self.tone)
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        mesh.materials.append(material())
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
        mesh.set_sharp_from_angle(angle=math.radians(self.smooth_deg))
        mesh.color_attributes.active_color_index = 0
        mesh.color_attributes.render_color_index = 0
        ob = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def solid(name, boxes):
    """Upright and leaning boxes a ball can touch: (at, size, yaw, pitch, roll)."""
    p = Piece(name + "-col")
    for at, size, yaw, pitch, roll in boxes:
        p.box(at, size, "track_stone", yaw, pitch, roll, bevel=0.0)
    return p.finish(ao=False)


# --- the great ball ---

R = 8.0
FLAT_Y = -7.0
HOLE_R = 2.25
CRACK_HALF = 0.10
BANDS = (("Band1", 0.0, 1.1), ("Band2", 5.0, 0.5), ("Band3", -5.0, 0.5))


def crack_line():
    """Down one side between two bands, never straight. As (angle round the axle, x)."""
    out = []
    rng = random.Random(11)
    x = 1.75
    for i in range(40):
        a = math.radians(-20 + i * 3.4)
        x += rng.uniform(-0.20, 0.30) + (0.12 if i < 20 else -0.05)
        x = max(1.6, min(4.0, x))
        out.append((a, x))
    return out


def on_ball(a, x, up=0.0):
    """A spot on the skin by its angle round the axle, 0 at the top and forward from there."""
    r = math.sqrt(max(0.0, R * R - x * x))
    spot = Vector((x, r * math.cos(a), r * math.sin(a)))
    spot += spot.normalized() * up
    if spot.y < FLAT_Y:
        spot.y = FLAT_Y
    return spot


def great_ball():
    stone = Piece("Stone", smooth_deg=180)
    rows, segs = 74, 104
    crack = crack_line()

    def off_crack(x, a):
        best = 99.0
        for i in range(len(crack) - 1):
            (a0, x0), (a1, x1) = crack[i], crack[i + 1]
            if a0 <= a <= a1:
                k = (a - a0) / (a1 - a0)
                best = abs(x - (x0 + (x1 - x0) * k))
        return best

    verts, tones, faces = [], [], []
    for i in range(rows + 1):
        t = math.pi * i / rows
        for j in range(segs):
            a = math.tau * j / segs
            aa = a if a < math.pi else a - math.tau
            d = Vector((math.cos(t), math.sin(t) * math.cos(a), math.sin(t) * math.sin(a)))
            far = math.hypot(d.y, d.z) * R
            tone = 0.92
            low = noise.noise(d * 2.1) * 0.10 + noise.noise(d * 6.0) * 0.045
            # Spalls: shallow bites out of the skin, paler where they broke.
            bite = max(0.0, noise.noise(d * 3.3 + Vector((7, 1, 3))) - 0.32) * 0.75
            up = min(0.0, low - 0.06) - bite
            tone += 0.55 * min(0.35, bite) + 0.5 * low
            if far < HOLE_R + 0.9:
                # The chain has worn the hole wide, with a round smooth rim.
                k = min(1.0, max(0.0, (HOLE_R + 0.9 - far) / 1.1))
                up = up * (1 - k) - 1.9 * k * k * (3 - 2 * k)
                tone = 0.92 + 0.22 * math.sin(math.pi * min(1.0, k * 1.4)) - 0.72 * max(0.0, k - 0.45)
            gone = off_crack(d.x * R, aa)
            if gone < 0.55:
                up -= 0.16 * (1 - gone / 0.55) ** 2
                tone *= 0.45 + 0.55 * gone / 0.55
            p = d * (R + up)
            # Its tread is polished, and the flat side most.
            tread = max(0.0, 1.0 - abs(d.x) / 0.62)
            tone += 0.10 * tread
            if p.y < FLAT_Y:
                p.y = FLAT_Y
                tone = 1.18 + 0.10 * noise.noise(Vector((p.x * 0.5, 0, p.z * 2.4)))
            elif p.y < FLAT_Y + 0.5:
                tone += 0.22 * (FLAT_Y + 0.5 - p.y) / 0.5
            verts.append(g(*p))
            tones.append(tone)
    for i in range(rows):
        for j in range(segs):
            n = (j + 1) % segs
            faces.append([i * segs + j, i * segs + n, (i + 1) * segs + n, (i + 1) * segs + j])
    made = stone.take(verts, faces, "track_stone")
    for v, tone in zip(made, tones):
        v[stone.tone] = tone
    # The crack's own dark, and the staples that hold it.
    strip, dark = [], []
    for a, x in crack:
        for s in (-1, 1):
            strip.append(g(*on_ball(a, x + s * CRACK_HALF * (0.6 + 0.8 * noise.noise(Vector((a * 9, s, 0)))), -0.13)))
    for i in range(len(crack) - 1):
        dark.append([2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2])
    stone.take(strip, dark, "track_dark")
    for i in range(3, len(crack) - 2, 5):
        a, x = crack[i]
        lean = 0.25 * (-1) ** i / R
        ends = []
        for s in (-1.0, -0.78, 0.0, 0.78, 1.0):
            ends.append(on_ball(a + lean * s * 2.0, x + s * 0.85, 0.09 if abs(s) < 0.9 else -0.12))
        stone.tube(ends, 0.17, "track_bronze", segs=8, flat=0.62, tone=0.9)
    stone.finish(grain=0.10, ao=False, outward=True)

    for name, at, half in BANDS:
        band = Piece(name)
        n = 96
        verts, faces = [], []
        rows_of = ((-half, -0.05), (-half + 0.03, 0.055), (-half * 0.4, 0.075), (half * 0.4, 0.075), (half - 0.03, 0.055), (half, -0.05))
        for j in range(n):
            a = math.tau * j / n
            for dx, up in rows_of:
                spot = on_ball(a, at + dx, up)
                spot.y = max(spot.y, FLAT_Y - 0.03)
                verts.append(g(*spot))
        k = len(rows_of)
        for j in range(n):
            m = (j + 1) % n
            for i in range(k - 1):
                faces.append([j * k + i, j * k + i + 1, m * k + i + 1, m * k + i])
        band.take(verts, faces, "track_bronze")
        count = 30
        for j in range(count):
            a = math.tau * (j + 0.5) / count
            for dx in ((-half + 0.22, half - 0.22) if half > 0.8 else (0.0,)):
                spot = on_ball(a, at + dx, 0.06)
                if spot.y > FLAT_Y + 0.35:
                    band.rivet(spot, spot.normalized(), 0.13)
        # Where the two ends of the band meet: a doubled plate, riveted through.
        plate, sides = [], []
        for a in (0.98, 1.0, 1.24, 1.26):
            for dx, up in ((-half * 0.94, 0.03), (-half * 0.9, 0.13), (half * 0.9, 0.13), (half * 0.94, 0.03)):
                plate.append(g(*on_ball(a, at + dx, up if 0.99 < a < 1.25 else 0.03)))
        for j in range(3):
            for i in range(3):
                sides.append([j * 4 + i, j * 4 + i + 1, j * 4 + i + 5, j * 4 + i + 4])
        band.take(plate, sides, "track_bronze", 0.8)
        band.finish(ao=False, grain=0.16, outward=True)

    over = Piece("Band4")
    verts, faces = [], []
    n = 96
    for j in range(n + 1):
        t = math.radians(17.5) + (math.tau - math.radians(35)) * j / n
        if j > n:
            break
        for dz, up in ((-0.5, -0.05), (-0.47, 0.04), (0.47, 0.04), (0.5, -0.05)):
            # Over the poles it stops at the holes' rims.
            spot = Vector((math.cos(t) * R, math.sin(t) * R, dz)).normalized() * (R + up)
            spot.y = max(spot.y, FLAT_Y - 0.02)
            verts.append(g(*spot))
    for j in range(n):
        x = math.cos(math.radians(17.5) + (math.tau - math.radians(35)) * (j + 0.5) / n)
        if abs(x) > math.cos(math.radians(24.5)):
            continue
        for i in range(3):
            faces.append([j * 4 + i, j * 4 + i + 1, j * 4 + 5 + i, j * 4 + 4 + i])
    over.take(verts, faces, "track_bronze", 0.92)
    for j in range(56):
        t = math.tau * (j + 0.5) / 56
        d = Vector((math.cos(t), math.sin(t), 0))
        x = abs(d.x * R)
        if x > 7.2 or d.y * R < FLAT_Y + 0.35 or x < 1.3 or abs(x - 5.0) < 0.7:
            continue
        over.rivet(d * (R + 0.04), d, 0.12)
    over.finish(ao=False, grain=0.16, outward=True)


# --- a bell and its frame ---

def hang(ob, size):
    """In the file it hangs in its gate, as it will in the game at the size of each bell."""
    ob.location = g(0, 0.84, 0)
    ob.scale = (size, size, size)


def bell():
    """One metre from its middle to its lip, hung by its crown at the origin."""
    p = Piece("Bell", smooth_deg=50)
    drop = 1.62
    outer = [(0.0, 0.02), (0.30, 0.0), (0.50, -0.06), (0.60, -0.16), (0.635, -0.30), (0.66, -0.32), (0.665, -0.37), (0.645, -0.39),
             (0.67, -0.62), (0.71, -0.86), (0.735, -0.88), (0.74, -0.94), (0.725, -0.96), (0.77, -1.18), (0.86, -1.38), (0.95, -1.52), (1.0, -1.60), (0.985, -drop)]
    inner = [(0.90, -drop), (0.84, -1.48), (0.70, -1.18), (0.62, -0.80), (0.56, -0.36), (0.42, -0.18), (0.0, -0.13)]
    p.lathe(outer, "track_bronze", segs=40)
    p.lathe(inner, "track_bronze", segs=40, tone=0.32)
    # Where it is struck the bronze is bright. A row of studs, as many as it has notes below it.
    for i in range(16):
        a = math.tau * i / 16
        out = Vector((math.sin(a), 0.1, math.cos(a)))
        p.rivet(Vector((math.sin(a) * 0.655, -0.50, math.cos(a) * 0.655)), out, 0.038)
    for s in (-1, 1):
        p.tube([(s * 0.26, -0.03, 0), (s * 0.24, 0.12, 0), (s * 0.12, 0.21, 0), (0, 0.23, 0)], 0.055, "track_bronze", segs=8)
        p.tube([(0, -0.03, s * 0.26), (0, 0.12, s * 0.24), (0, 0.21, s * 0.12), (0, 0.23, 0)], 0.055, "track_bronze", segs=8)
    hang(p.finish(), 0.40)


def clapper():
    """Hangs from the origin, one metre down to the foot a ball rolls into."""
    p = Piece("Clapper", smooth_deg=50)
    p.tube([(0, 0, 0), (0, -0.72, 0)], 0.026, "track_bronze", segs=8, tone=0.8)
    p.lathe([(0.0, -0.66), (0.05, -0.68), (0.082, -0.74), (0.09, -0.80), (0.075, -0.87), (0.05, -0.92), (0.045, -0.97), (0.0, -1.0)], "track_lamp", segs=16, tone=1.1)
    hang(p.finish(ao=False), 0.55)


def bell_frame():
    """A gate of two leaning timbers and a head beam, for a bell of one metre. It is stood up in the game at the bell's size:
    its legs stand 1 m to each side of the middle and its head beam lies at 1 m."""
    p = Piece("Frame")
    for s in (-1, 1):
        for z in (-1, 1):
            p.tube([(s * 1.047, -0.25, z * 0.24), (s * 1.0, 0.93, z * 0.055)], 0.042, "track_timber", segs=10)
            p.lathe([(0.062, 0.0), (0.062, 0.10), (0.05, 0.115), (0.0, 0.115)], "track_bronze", at=(s * 1.04, 0, z * 0.20), segs=12)
        p.box((s * 1.02, 0.36, 0), (0.035, 0.05, 0.34), "track_timber", bevel=0.008)
        p.box((s * 1.0, 0.92, 0), (0.12, 0.075, 0.20), "track_bronze", bevel=0.012)
        p.box((s * 1.04, -0.10, 0), (0.24, 0.25, 0.62), "track_clay", bevel=0.02)
        p.box((s * 1.19, 0.985, 0), (0.05, 0.12, 0.12), "track_bronze", bevel=0.012)
    p.box((0, 0.985, 0), (2.5, 0.10, 0.09), "track_timber", bevel=0.012)
    p.box((0, 0.975, 0), (0.16, 0.13, 0.13), "track_bronze", bevel=0.014)
    for s in (-1, 1):
        p.box((s * 0.40, 0.985, 0), (0.04, 0.112, 0.105), "track_bronze", bevel=0.008)
        p.box((s * 0.66, 0.90, 0), (0.42, 0.045, 0.05), "track_timber", roll=s * 0.5, bevel=0.008)
    # Seven cups along the beam for the lamps.
    for i in range(7):
        p.lathe([(0.0, 1.035), (0.030, 1.035), (0.038, 1.06), (0.034, 1.062), (0.026, 1.045), (0.0, 1.045)], "track_clay", at=((i - 3) * 0.30, 0, 0), segs=10)
    p.finish()
    # Out: a low black wick in each cup. Burning: a flame a quarter as tall as the gate, so the two differ from afar by shape too.
    lamps = Piece("Lamps")
    for i in range(7):
        lamps.lathe([(0.0, 1.045), (0.026, 1.05), (0.024, 1.062), (0.0, 1.066)], "track_dark", at=((i - 3) * 0.30, 0, 0), segs=8)
    lamps.finish(ao=False, grain=0.0)
    flames = Piece("Flames", smooth_deg=70)
    for i in range(7):
        flame(flames, ((i - 3) * 0.30, 1.05, 0), 0.27 if i % 2 else 0.23)
    flames.finish(ao=False, grain=0.0)


def flame(p, foot, tall):
    """A steady flame, three times as tall as wide."""
    row = [(0.0, 0.0), (0.10, 0.04), (0.165, 0.16), (0.170, 0.28), (0.13, 0.46), (0.075, 0.68), (0.03, 0.88), (0.0, 1.0)]
    p.lathe([(r * tall, y * tall) for r, y in row], "track_lamp", at=foot, segs=10, tone=1.1)


# --- walled mouths ---

def glazed_wall(rng):
    """The bricks that shut a mouth, laid in bond: where, how big, of what and how dark each one is."""
    arch = spring = ARCH
    tall, long = 0.95, 2.7
    y, k = -1.9, 0
    while y < spring + arch:
        half = arch if y + tall < spring else math.sqrt(max(0.0, arch ** 2 - (y + tall - spring) ** 2))
        x = -half + (0.0 if k % 2 else -long * 0.5)
        while x < half:
            a, b = max(x, -half), min(x + long, half)
            if b - a > 0.25:
                out = 0.5 - 0.0016 * ((a + b) * 0.5) ** 2 * 1.4 + rng.uniform(-0.05, 0.05)
                # One brick in twelve was put back from another firing.
                other = rng.random()
                mat = "track_clay" if other < 0.05 else "track_glaze"
                tone = 0.45 if other > 0.94 else rng.uniform(0.72, 1.05)
                yield ((a + b) * 0.5, y + tall * 0.5, out), (b - a - 0.05, tall - 0.05, 0.9), mat, tone
            x += long
        y += tall
        k += 1


def mouth():
    """A gateway over a siding's bed, 22 m clear and 22 m high. The great ball comes at its front, the side of +z."""
    p = Piece("Mouth")
    arch, spring = ARCH, ARCH
    rng = random.Random(3)
    # The jambs: courses of big pale blocks, each a little further back than the one below.
    for s in (-1, 1):
        y = -2.0
        k = 0
        while y < 25.0:
            tall = rng.uniform(1.7, 2.2)
            wide = 8.6 - 0.16 * k
            inner = arch
            if y + tall * 0.5 > spring:
                inner = math.sqrt(max(0.0, arch ** 2 - (y + tall * 0.5 - spring) ** 2)) if y + tall * 0.5 - spring < arch else 0.0
            inner = max(inner + 1.9, 0.0) if y > spring - 1 else inner + 1.9
            outer = arch + 1.9 + wide
            cut = inner
            while cut < outer - 0.4:
                long = min(rng.uniform(2.4, 4.0), outer - cut)
                p.box((s * (cut + long * 0.5), y + tall * 0.5, -1.6 - 0.08 * k + rng.uniform(-0.06, 0.06)), (long - 0.07, tall - 0.07, 4.2), "track_clay", bevel=0.14, tone=rng.uniform(0.80, 1.05))
                cut += long
            y += tall
            k += 1
    # The ring of the arch, and a lip of bronze.
    n = 17
    for i in range(n):
        a = math.pi * (i + 0.5) / n
        r = arch + 0.95
        p.box((math.cos(a) * r, spring + math.sin(a) * r, -0.9), (math.pi * r / n - 0.08, 1.9, 5.0), "track_clay", roll=a - math.pi * 0.5, bevel=0.12, tone=rng.uniform(0.9, 1.1))
    for s in (-1, 1):
        for i in range(6):
            p.box((s * (arch + 0.95), -1.4 + (i + 0.5) * 2.07, -0.9), (1.9, 1.99, 5.0), "track_clay", bevel=0.12, tone=rng.uniform(0.9, 1.1))
    for z in (1.45, -3.35):
        line = [(-arch - 0.02, -2.0, z)] + [(math.cos(math.pi - math.pi * i / 28) * arch, spring + math.sin(math.pi * i / 28) * arch, z) for i in range(29)] + [(arch + 0.02, -2.0, z)]
        p.tube(line, 0.26, "track_bronze", segs=8, tone=0.95)
    # A flat coping with a gutter, so rain runs off to the sides.
    p.box((0, 25.6, -1.8), (45.0, 1.1, 5.4), "track_clay", bevel=0.2)
    p.box((0, 26.35, -2.2), (41.0, 0.5, 4.4), "track_bronze", bevel=0.1, tone=0.75)
    # A bronze stop on each side of the bed, worn by what rolled through.
    for s in (-1, 1):
        p.lathe([(1.25, -1.0), (1.25, 0.8), (1.05, 1.1), (0.95, 3.2), (0.5, 3.9), (0.0, 4.0)], "track_bronze", at=(s * (arch + 1.6), 0, 3.0), segs=20)
    p.finish()

    # Its two piers, the wall over the arch and, bit by bit, the shoulders of the arch itself.
    boxes = [((s * 16.0, 11.5, -1.6), (9.8, 27.0, 4.4), 0, 0, 0) for s in (-1, 1)] + [((0, 24.0, -1.6), (41.0, 2.4, 4.4), 0, 0, 0)]
    for s in (-1, 1):
        boxes.append(((s * 12.6, 0.75, 3.0), (2.3, 5.5, 2.3), 0.4, 0, 0))
        for deg in (22, 40, 58):
            a = math.radians(deg)
            r = arch + 1.3
            boxes.append(((s * math.cos(a) * r, spring + math.sin(a) * r, -1.6), (2.6, 4.6, 4.4), 0, 0, s * a))
    solid("mouth", boxes)


def brick_wall():
    """What shuts such a gateway: courses of glazed brick, and a dark sheet of clay in their middle that shuts the joints."""
    arch, spring = ARCH, ARCH
    rng = random.Random(3)
    wall = Piece("Brick", smooth_deg=30)
    for at, size, mat, tone in glazed_wall(rng):
        wall.box(at, size, mat, bevel=0.07, tone=tone)
    wall.box((0, 9.9, 0.4), (arch * 2 - 0.5, 23.5, 0.3), "track_dark", bevel=0.0)
    wall.finish()


def loose_brick():
    """One brick of such a wall by itself, one metre long for the game to lay at its length, and the sheet between them, as wide as
    the arch and round at the top. A brick is of glaze, and the game's own colour for each makes it another."""
    p = Piece("Loose", smooth_deg=30)
    p.box((0, 0, 0), (1.0, 0.90, 0.90), "track_glaze", bevel=0.06, tone=1.1)
    p.finish(ao=False, grain=0.0)
    p = Piece("Sheet")
    half = ARCH - 0.15
    rim = [(-half, -1.9)] + [(math.cos(math.pi - math.pi * i / 24) * half, ARCH + math.sin(math.pi * i / 24) * half) for i in range(25)] + [(half, -1.9)]
    n = len(rim)
    verts = [g(x, y, z) for z in (-0.12, 0.12) for x, y in rim]
    faces = [list(range(n)), list(range(n, 2 * n))] + [[i, (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)]
    p.take(verts, faces, "track_dark")
    p.finish(ao=False, grain=0.0)


# --- the points of a siding ---

def points_post():
    """What stands where the two ways part: a post of 9 m with a turning head, on a drum of clay."""
    p = Piece("Post")
    p.lathe([(1.45, -1.5), (1.40, 0.55), (1.25, 0.75), (0.75, 0.80), (0.70, 1.25), (0.42, 1.35)], "track_clay", segs=24)
    p.lathe([(0.42, 1.3), (0.40, 1.9), (0.30, 2.0), (0.24, 8.6), (0.34, 8.7), (0.34, 8.95), (0.55, 9.0), (0.55, 9.16), (0.0, 9.2)], "track_bronze", segs=20)
    for y in (4.2, 6.9):
        p.lathe([(0.27, y - 0.12), (0.36, y - 0.1), (0.36, y + 0.1), (0.27, y + 0.12)], "track_bronze", segs=20, tone=1.1)
    for i in range(8):
        a = math.tau * i / 8
        p.rivet((math.sin(a) * 1.0, 0.79, math.cos(a) * 1.0), (0, 1, 0), 0.09)
    p.finish()


def points_hand():
    """The pointer on top, long and flat, its head towards +z, with a weight behind. It turns about the origin."""
    p = Piece("Hand")

    def flat(rim, y0, y1, mat, tone=1.0):
        n = len(rim)
        verts = [g(x, y, z) for y in (y0, y1) for x, z in rim]
        p.take(verts, [list(range(n)), list(range(n, 2 * n))] + [[i, (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)], mat, tone)

    def arrow(k):
        return [(-0.42 - k, -1.6 - k), (0.42 + k, -1.6 - k), (0.42 + k, 3.4 - k), (1.9 + k * 2.2, 3.4 - k), (0.0, 7.2 + k * 1.8), (-1.9 - k * 2.2, 3.4 - k), (-0.42 - k, 3.4 - k)]

    # Pale faces above and below, and a pale fin on edge, so that it reads from the ground and from the side.
    flat(arrow(0.14), 0.26, 0.46, "track_bronze")
    flat(arrow(0.0), 0.20, 0.52, "track_lamp", 1.1)
    rim = [(-0.4, 0.5), (3.6, 0.5), (3.6, 1.55), (7.0, 0.42), (7.0, 0.30), (3.6, -0.85), (3.6, 0.2), (-0.4, 0.2)]
    n = len(rim)
    verts = [g(x, y, z) for x in (-0.09, 0.09) for z, y in rim]
    p.take(verts, [list(range(n)), list(range(n, 2 * n))] + [[i, (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)], "track_lamp", 1.05)
    p.lathe([(0.0, -0.04), (0.5, -0.02), (0.5, 0.62), (0.3, 0.8), (0.0, 0.84)], "track_bronze", segs=20)
    p.lathe([(0.0, -0.75), (0.45, -0.7), (0.62, -0.45), (0.62, 0.45), (0.45, 0.7), (0.0, 0.75)], "track_bronze", at=(0, 0.36, -2.1), segs=20, turn=Matrix.Rotation(math.pi * 0.5, 3, "Z"), tone=0.9)
    p.finish()


def points_plate():
    """One link of the tongue that lies on the bed. Its head goes into the next one's tail. Thin enough to roll over unfelt."""
    p = Piece("Plate")

    def link(k):
        return [(-1.7 + k, -1.75), (0.0, -0.75 + k * 1.6), (1.7 - k, -1.75), (1.7 - k, 0.75 - k), (0.0, 1.75 - k * 1.6), (-1.7 + k, 0.75 - k)]

    for k, y0, y1, mat in ((0.0, -0.10, 0.05, "track_bronze"), (0.22, 0.0, 0.08, "track_lamp")):
        rim = link(k)
        n = len(rim)
        verts = [g(x, y, z) for y in (y0, y1) for x, z in rim]
        p.take(verts, [list(range(n)), list(range(n, 2 * n))] + [[i, (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)], mat, 1.05)
    p.finish(ao=False)


def points_bar():
    """The mark of a siding: one, two or three of these."""
    p = Piece("Bar")
    p.box((0, 0, 0), (2.4, 0.42, 0.60), "track_lamp", bevel=0.06, tone=1.05)
    for s in (-1, 1):
        p.box((s * 1.2, 0, 0), (0.14, 0.52, 0.70), "track_bronze", bevel=0.03)
    p.finish(ao=False)


def siding_lamp():
    """A dish of oil on a thin rod, 5 m up, beside a siding. Its flame is a piece by itself."""
    p = Piece("Lamp")
    p.lathe([(0.55, -0.8), (0.50, 0.25), (0.22, 0.36), (0.13, 0.4), (0.09, 4.5), (0.2, 4.62), (0.62, 4.86), (0.80, 5.12), (0.76, 5.14), (0.5, 4.96), (0.0, 4.9)], "track_bronze", segs=14)
    p.finish()
    f = Piece("Flame", smooth_deg=70)
    flame(f, (0, 0, 0), 2.7)
    f.finish(ao=False, grain=0.0)


# --- the seesaw ---

SEESAW_M = 60.0
SEESAW_UP = 4.6


def seesaw():
    """A bronze beam of 60 m on a stone cradle, its near end lying on the ground. It climbs along +z."""
    p = Piece("Seesaw")
    lean = math.asin(2 * SEESAW_UP / SEESAW_M)
    up = SEESAW_UP
    half = SEESAW_M * 0.5
    turn = Matrix.Rotation(-lean, 3, "X")

    def at(x, y, z):
        return turn @ Vector((x, y, z)) + Vector((0, up, 0))

    # The deck is a shallow trough. Its cross-section, half by half, thins to nothing at the near end.
    n = 40
    shape = [(-3.9, 0.55), (-3.5, 0.62), (-2.9, 0.30), (-1.6, 0.05), (0.0, 0.0), (1.6, 0.05), (2.9, 0.30), (3.5, 0.62), (3.9, 0.55)]
    verts, faces = [], []
    for i in range(n + 1):
        z = -half + SEESAW_M * i / n
        k = min(1.0, (z + half) / 7.0)
        for x, y in shape:
            verts.append(g(*at(x, y * k, z)))
        depth = 0.12 + (1.7 * math.sin(math.pi * min(1.0, max(0.0, (z + half) / SEESAW_M))) + 0.15) * k
        for x, y in ((3.6, -0.1), (0.9, -depth), (-0.9, -depth), (-3.6, -0.1)):
            verts.append(g(*at(x, y * k, z)))
    m = len(shape) + 4
    for i in range(n):
        for j in range(m):
            q = (j + 1) % m
            faces.append([i * m + j, i * m + q, (i + 1) * m + q, (i + 1) * m + j])
    faces += [list(range(m)), list(range(n * m, n * m + m))]
    p.take(verts, faces, "track_bronze")
    for i in range(1, 13):
        z = -half + i * SEESAW_M / 13
        k = min(1.0, (z + half) / 7.0)
        for s in (-1, 1):
            p.box(at(s * 3.72, 0.22 * k, z), (0.36, 0.95 * max(k, 0.3), 0.5), "track_bronze", pitch=-lean, bevel=0.06, tone=0.75)
    # It is a road: a pale line on each edge from end to end, inside and out, so its slope shows from every side, and inlaid
    # arrows up its middle, as thin as a coat of paint. The raised end has a pale lip above and below.
    for s in (-1, 1):
        for i in range(24):
            z = -half + 3.0 + (SEESAW_M - 3.0) * (i + 0.5) / 24
            k = min(1.0, (z + half) / 7.0)
            long = (SEESAW_M - 3.0) / 24 + 0.02
            p.box(at(s * 3.72, 0.60 * k, z), (0.44, 0.16, long), "track_lamp", pitch=-lean, bevel=0.03, tone=1.08)
            p.box(at(s * 3.80, 0.10 * k - 0.05, z), (0.24, 0.30, long), "track_lamp", pitch=-lean, bevel=0.03, tone=1.0)
    for i in range(10):
        z = -half + 5.0 + i * 5.5
        rim = [(-2.3, -1.0), (0.0, 0.9), (2.3, -1.0), (2.3, 0.0), (0.0, 1.9), (-2.3, 0.0)]
        lift = lambda x: 0.025 + 0.05 * (abs(x) / 1.6 if abs(x) < 1.6 else 1.0) + (max(0.0, abs(x) - 1.6) * 0.193)
        verts = [g(*at(x, lift(x), z + dz)) for x, dz in rim]
        p.take(verts, [[0, 1, 4, 5], [1, 2, 3, 4]], "track_lamp", 1.1)
    # Whoever comes at the raised end sees its belly: arrows there point to the foot, where the way up begins.
    for i in range(7):
        z = half - 3.5 - i * 5.0

        def belly(x, z):
            k = min(1.0, (z + half) / 7.0)
            depth = 0.12 + (1.7 * math.sin(math.pi * min(1.0, max(0.0, (z + half) / SEESAW_M))) + 0.15) * k
            return -(depth + (0.1 - depth) * max(0.0, abs(x) - 0.9) / 2.7) * k - 0.02

        rim = [(-2.6, 1.1), (-0.9, -0.2), (0.0, -0.9), (0.9, -0.2), (2.6, 1.1), (2.6, 0.0), (0.9, -1.3), (0.0, -2.0), (-0.9, -1.3), (-2.6, 0.0)]
        verts = [g(*at(x, belly(x, z + dz), z + dz)) for x, dz in rim]
        p.take(verts, [[0, 1, 8, 9], [1, 2, 7, 8], [2, 3, 6, 7], [3, 4, 5, 6]], "track_lamp", 1.1)
    p.box(at(0, 0.0, half - 0.12), (7.2, 0.7, 0.3), "track_lamp", pitch=-lean, bevel=0.05, tone=1.1)
    # Before its foot the ground is laid with slabs as wide as a road, flush, and paler towards the beam.
    p.box((0, -0.55, -half - 3.2), (9.2, 1.0, 8.0), "track_dark", bevel=0.0)
    for i in range(3):
        for j in range(4):
            p.box(((j - 1.5) * 2.35, -0.46, -half - 1.2 - i * 2.35), (2.28, 1.0, 2.28), "track_clay", bevel=0.05, tone=1.08 - 0.10 * i)
    # The axle and its cradle, and a stop of clay under the raised end.
    p.lathe([(0.0, -5.2), (0.75, -5.2), (0.85, -5.1), (0.85, 5.1), (0.75, 5.2), (0.0, 5.2)], "track_bronze", at=(0, up - 1.9, 0), segs=24, turn=Matrix.Rotation(math.pi * 0.5, 3, "Z"))
    for s in (-1, 1):
        p.box((s * 4.9, 0.6, 0), (1.9, 3.6, 6.2), "track_clay", bevel=0.2, taper=0.72)
        p.box((s * 4.9, up - 1.75, 0), (1.5, 1.3, 2.6), "track_bronze", bevel=0.16, tone=0.85)
    p.box((0, -0.35, half - 4.0), (7.6, 1.7, 3.4), "track_clay", bevel=0.25)
    p.finish()
    boxes = []
    for i in range(12):
        z = -half + (i + 0.5) * SEESAW_M / 12
        boxes += [(at(s * 3.5, 0.10, z), (0.8, 0.9, SEESAW_M / 12), 0, -lean, 0) for s in (-1, 1) if i > 1]
    solid("seesaw", [(at(0, -0.62, 0.0), (7.6, 1.24, SEESAW_M), 0, -lean, 0), ((-4.9, 0.8, 0), (1.9, 3.9, 6.0), 0, 0, 0), ((4.9, 0.8, 0), (1.9, 3.9, 6.0), 0, 0, 0)] + boxes)


# --- the star hill ---

def gnomon():
    """A stair that points at the pole, and the two arcs its shadow falls on. The stair climbs along +z."""
    p = Piece("Gnomon")
    long, tall = 25.0, 15.5
    steps = 34
    for i in range(steps):
        z = -long * 0.5 + (i + 0.5) * long / steps
        y = tall * (i + 1) / steps
        p.box((0, y * 0.5 - 1.0, z), (1.7, y + 2.0, long / steps - 0.01), "track_clay", bevel=0.05, tone=0.95 if i % 2 else 1.0)
    # The two walls whose upper edges throw the shadow. Pierced, so the wind goes through.
    for s in (-1, 1):
        verts, faces = [], []
        for x in (s * 0.85, s * 1.55):
            verts += [g(x, -1.5, -long * 0.5 - 1.2), g(x, 1.0, -long * 0.5 - 1.2), g(x, tall + 1.6, long * 0.5 + 0.6), g(x, -1.5, long * 0.5 + 0.6)]
        faces = [[0, 1, 2, 3], [7, 6, 5, 4], [1, 5, 6, 2], [2, 6, 7, 3], [0, 4, 5, 1]]
        p.take(verts, faces, "track_clay")
        for k in range(4):
            z = -long * 0.5 + 9.5 + k * 4.2
            top = (tall + 1.0) * (z + long * 0.5 + 1.2) / (long + 1.8)
            high = max(1.6, top * 0.42)
            p.box((s * 1.45, 0.6 + high * 0.5, z), (0.30, high, 1.7), "track_dark", bevel=0.0)
            p.lathe([(0.0, 0.0), (0.85, 0.0), (0.85, 0.30), (0.0, 0.30)], "track_dark", at=(s * 1.30, 0.6 + high, z), segs=16, turn=Matrix.Rotation(-s * math.pi * 0.5, 3, "Z"))
        # The edge itself is bronze.
        a, b = Vector((s * 1.2, 1.08, -long * 0.5 - 1.2)), Vector((s * 1.2, tall + 1.68, long * 0.5 + 0.6))
        p.tube([a, b], 0.13, "track_bronze", segs=6)
        # The arc: a quarter of a ring in the plane square to the edge, its face marked in bronze.
        lean = math.atan2(tall + 0.6, long + 1.8)
        r = 9.0
        n = 26
        middle = Vector((s * 1.55, 9.4, 1.2))
        along = Vector((0, math.sin(lean), math.cos(lean)))
        down = Vector((0, -math.cos(lean), math.sin(lean)))
        out = Vector((s, 0, 0))
        verts, faces = [], []
        for i in range(n + 1):
            t = math.pi * 0.5 * i / n
            ray = down * math.cos(t) + out * math.sin(t)
            for rr, w in ((r, -1.5), (r, 1.5), (r + 0.9, 1.5), (r + 0.9, -1.5)):
                verts.append(g(*(middle + ray * rr + along * w)))
        for i in range(n):
            for j in range(4):
                q = (j + 1) % 4
                faces.append([i * 4 + j, i * 4 + q, i * 4 + 4 + q, i * 4 + 4 + j])
        faces += [[0, 1, 2, 3], [n * 4 + i for i in (3, 2, 1, 0)]]
        p.take(verts, faces, "track_clay", 1.05)
        for i in range(1, n):
            t = math.pi * 0.5 * i / n
            ray = down * math.cos(t) + out * math.sin(t)
            p.tube([middle + ray * (r - 0.015) + along * (0.2 if i % 4 else -1.3), middle + ray * (r - 0.015) + along * 1.4], 0.045, "track_bronze", segs=4)
        # A pier under the free end.
        tip = middle + out * (r + 0.45)
        p.box((tip.x, tip.y * 0.5 - 1.2, tip.z), (1.7, tip.y + 1.6, 2.6), "track_clay", bevel=0.12, taper=0.85)
    p.finish()
    tip_x = 1.55 + 9.45
    solid("gnomon", [((0, (tall * (i + 0.5) / 5) * 0.5 - 0.8, -long * 0.5 - 1.2 + (i + 0.5) * (long + 1.8) / 5), (3.1, tall * (i + 0.5) / 5 + 2.4, (long + 1.8) / 5), 0, 0, 0) for i in range(5)]
          + [((s * tip_x, 3.4, 1.2), (1.8, 10.0, 2.8), 0, 0, 0) for s in (-1, 1)] + [((s * 5.6, 0.9, 5.2), (7.0, 4.4, 2.8), 0, 0, 0) for s in (-1, 1)])


def star_rings():
    """Rings within rings on a round table, set to the pole."""
    p = Piece("Rings", smooth_deg=50)
    p.lathe([(0.0, 1.5), (3.0, 1.5), (3.15, 1.35), (2.7, 1.0), (2.5, 0.2), (3.4, -0.1), (3.6, -1.5)], "track_clay", segs=40)
    for i in range(24):
        a = math.tau * i / 24
        p.box((math.sin(a) * 2.72, 1.52, math.cos(a) * 2.72), (0.07, 0.05, 0.42 if i % 6 else 0.8), "track_bronze", yaw=a, bevel=0.0)
    middle = (0, 6.4, 0)
    for s in (-1, 1):
        p.tube([(s * 2.0, 1.4, 0), (s * 3.2, 3.0, 0), (s * 4.35, 5.0, 0), (s * 4.55, 6.4, 0)], 0.26, "track_bronze", segs=10, tone=0.85)
    for r, thick, turn in ((4.35, 0.30, Matrix.Rotation(math.pi * 0.5, 3, "X")), (3.95, 0.22, Matrix.Rotation(math.radians(38), 3, "X")),
                           (3.6, 0.20, Matrix.Rotation(math.radians(-32), 3, "X")), (3.2, 0.16, Matrix.Rotation(math.radians(74), 3, "X"))):
        p.lathe([(r, -thick), (r, thick), (r - 0.16, thick), (r - 0.16, -thick), (r, -thick)], "track_bronze", at=middle, segs=56, turn=turn)
    # They all turn on the two pins that the arms hold.
    for s in (-1, 1):
        p.tube([(s * 3.0, 6.4, 0), (s * 4.7, 6.4, 0)], 0.13, "track_bronze", segs=8)
    p.tube([(0, 6.4 - 3.5 * math.sin(math.radians(32)), -3.5 * math.cos(math.radians(32))), (0, 6.4 + 3.5 * math.sin(math.radians(32)), 3.5 * math.cos(math.radians(32)))], 0.09, "track_bronze", segs=8)
    p.lathe([(0.0, -0.7), (0.38, -0.6), (0.62, -0.3), (0.7, 0.0), (0.62, 0.3), (0.38, 0.6), (0.0, 0.7)], "track_glaze", at=middle, segs=24)
    p.finish()
    solid("rings", [((0, 0.2, 0), (5.2, 3.4, 5.2), 0, 0, 0), ((0, 0.2, 0), (5.2, 3.4, 5.2), math.pi * 0.25, 0, 0)])


# --- the casting floor ---

def ladle_crane():
    """A gantry over the pits, 34 m between its legs, with the ladle on its chains. The beam lies along x."""
    p = Piece("Crane")
    span, high = 17.0, 17.0
    for s in (-1, 1):
        for z in (-1, 1):
            p.tube([(s * span, -1.0, z * 5.0), (s * (span - 0.6), high, z * 1.0)], 0.62, "track_timber", segs=12)
            p.lathe([(1.35, -1.2), (1.35, 0.7), (1.1, 1.0), (0.75, 1.1)], "track_bronze", at=(s * span, 0, z * 4.85), segs=20)
            for y in (5.4, 11.2):
                k = y / high
                p.lathe([(0.66, -0.35), (0.76, -0.3), (0.76, 0.3), (0.66, 0.35)], "track_bronze", at=(s * (span - 0.6 * k), y, z * (5.0 - 4.0 * k) * 0.98), segs=14, tone=0.8)
        p.box((s * (span - 0.2), 5.4, 0), (0.7, 0.8, 7.6), "track_timber", bevel=0.08)
        p.box((s * (span - 0.4), 11.2, 0), (0.6, 0.7, 4.9), "track_timber", bevel=0.08)
        p.box((s * (span - 0.6), high + 0.2, 0), (2.2, 1.2, 3.6), "track_bronze", bevel=0.14)
    for z in (-1, 1):
        p.box((0, high + 1.4, z * 0.95), (span * 2 + 5, 1.5, 0.8), "track_timber", bevel=0.10)
        for i in range(9):
            p.box(((i - 4) * 4.2, high + 1.4, z * 0.95), (0.4, 1.68, 0.98), "track_bronze", bevel=0.05, tone=0.8)
    # The trolley on its rails and the sheave.
    x = 3.4
    p.box((x, high + 2.5, 0), (4.4, 0.7, 3.4), "track_bronze", bevel=0.12)
    for sx in (-1, 1):
        for z in (-1, 1):
            p.lathe([(0.0, -0.2), (0.62, -0.2), (0.62, 0.2), (0.0, 0.2)], "track_bronze", at=(x + sx * 1.5, high + 2.45, z * 0.95), segs=18, turn=Matrix.Rotation(math.pi * 0.5, 3, "X"), tone=0.85)
    p.lathe([(0.0, -0.35), (1.1, -0.35), (0.95, 0.0), (1.1, 0.35), (0.0, 0.35)], "track_bronze", at=(x, high + 1.0, 0), segs=24, turn=Matrix.Rotation(math.pi * 0.5, 3, "X"))
    p.box((x, high + 1.7, 0), (0.5, 1.5, 0.5), "track_bronze", bevel=0.05)
    # Chain: flat links, each turned against the last.
    y = high + 0.55
    k = 0
    while y > 10.3:
        for s in (-1, 1):
            turn = Matrix.Rotation(math.pi * 0.5 * (k % 2), 3, "Y")
            loop = [turn @ Vector((math.sin(math.tau * i / 10) * 0.17, math.cos(math.tau * i / 10) * 0.32, 0)) + Vector((x + s * 0.95, y, 0)) for i in range(11)]
            p.tube(loop, 0.06, "track_bronze", segs=5, cap=False, tone=0.75)
        y -= 0.5
        k += 1
    # The ladle: a clay-lined bronze bucket on two trunnions, with a pouring lip.
    p.box((x, 10.0, 0), (5.4, 0.5, 0.7), "track_bronze", bevel=0.10)
    for s in (-1, 1):
        p.tube([(x + s * 2.45, 9.76, 0), (x + s * 2.5, 7.81, 0)], 0.17, "track_bronze", segs=8)
        p.lathe([(0.0, -0.75), (0.42, -0.75), (0.42, 0.75), (0.0, 0.75)], "track_bronze", at=(x + s * 2.35, 7.4, 0), segs=16, turn=Matrix.Rotation(math.pi * 0.5, 3, "Z"))
    p.lathe([(0.0, 4.9), (1.35, 4.95), (1.62, 5.3), (1.95, 9.0), (2.06, 9.0), (2.06, 9.3), (1.72, 9.3)], "track_bronze", at=(x, 0, 0), segs=36, tone=0.9)
    p.lathe([(1.70, 9.28), (1.6, 8.4), (1.45, 7.9), (0.0, 7.85)], "track_clay", at=(x, 0, 0), segs=36, tone=0.55)
    for y in (6.0, 7.4):
        p.lathe([(1.58 + (y - 5.3) * 0.09, y - 0.22), (1.80 + (y - 5.3) * 0.09, y - 0.18), (1.80 + (y - 5.3) * 0.09, y + 0.18), (1.58 + (y - 5.3) * 0.09, y + 0.22)], "track_bronze", at=(x, 0, 0), segs=36, tone=1.1)
    p.box((x, 9.05, 2.25), (1.1, 0.35, 0.9), "track_bronze", pitch=-0.35, bevel=0.1)
    p.finish()
    solid("crane", [((s * (span - 0.15), 5.5, z * 3.85), (1.5, 13.5, 1.9), 0, z * 0.225, 0) for s in (-1, 1) for z in (-1, 1)])


def mould():
    """A bell's mould standing shut: two clay halves in bronze straps, its pouring cup on top, and the core of the next beside it."""
    p = Piece("Mould")
    body = [(0.0, 5.0), (0.75, 5.0), (0.9, 4.85), (1.2, 4.5), (1.75, 4.1), (1.95, 3.3), (2.15, 1.8), (2.55, 0.5), (2.6, -0.8)]
    p.lathe(body, "track_clay", segs=36, tone=0.92)
    p.lathe([(0.75, 5.0), (0.62, 5.55), (1.05, 6.0), (0.95, 6.02), (0.5, 5.5), (0.0, 5.4)], "track_clay", segs=20, tone=0.7)
    for y, r in ((0.9, 2.45), (2.3, 2.10), (3.6, 1.93)):
        p.lathe([(r - 0.05, y - 0.19), (r + 0.12, y - 0.16), (r + 0.10, y + 0.16), (r - 0.08, y + 0.19)], "track_bronze", segs=36)
        for s in (-1, 1):
            p.box((s * (r + 0.16), y, 0), (0.42, 0.46, 0.52), "track_bronze", bevel=0.06, tone=0.8)
    for s in (-1, 1):
        p.tube([(s * 1.98, 4.1, 0), (s * 2.18, 1.8, 0), (s * 2.58, 0.5, 0), (s * 2.62, -0.8, 0)], 0.055, "track_dark", segs=6)
    at = (5.6, 0, 0.9)
    p.lathe([(0.0, 3.1), (0.8, 3.05), (1.15, 2.75), (1.32, 2.2), (1.42, 1.4), (1.7, 0.55), (1.78, 0.35), (2.3, 0.35), (2.35, -0.8)], "track_clay", at=at, segs=32, tone=0.72)
    p.finish()
    solid("mould", [((0, 2.0, 0), (3.9, 5.8, 3.9), i * math.pi * 0.25, 0, 0) for i in range(2)] + [((5.6, 0.9, 0.9), (3.0, 3.6, 3.0), i * math.pi * 0.25, 0, 0) for i in range(2)])


PARTS = {
    "track_great_ball": [great_ball], "track_bell": [bell, clapper, bell_frame], "track_mouth": [mouth], "track_brick": [brick_wall, loose_brick],
    "track_points": [points_post, points_hand, points_plate, points_bar, siding_lamp], "track_seesaw": [seesaw],
    "track_gnomon": [gnomon], "track_star_rings": [star_rings], "track_ladle_crane": [ladle_crane], "track_mould": [mould],
}


def main(parts=PARTS):
    for name in ARGS[1:] or parts:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        for build in parts[name]:
            build()
        path = os.path.join(OUT, name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_apply=False, export_vertex_color="ACTIVE",
                                  export_all_vertex_colors=False, export_texcoords=False, export_animations=False, export_materials="EXPORT")
        tris = {o.name: len(o.data.polygons) for o in bpy.data.objects if o.type == "MESH"}
        print("built", name, tris, os.path.getsize(path) // 1024, "kB")


if __name__ == "__main__":
    main()
