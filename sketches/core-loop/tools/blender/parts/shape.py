"""What a part you can win is built from: the worn iron and paint of the crew machines (../machines/kit.py), at the
size it hangs on a hook, about 4.4 m across. On the ball the same mesh is worn small.

The page is the picture: x right, y up, z towards the one who looks. A part tells its name by its outline alone, the
same from the front and from behind.
"""
import math
import os
import sys

import bpy
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "machines"))
import kit

OUT = os.path.join(kit.SKETCH, "assets", "models", "part_shapes")
# So high above the dust line no part is dusty from below.
HIGH = Vector((0, 0, 40))
PAGE = Matrix.Translation(HIGH) @ Matrix.Rotation(math.radians(90), 4, "X")
FRONT = (0, 0, 1)


def turn(degrees):
    """Up, turned to the left by so much."""
    a = math.radians(degrees)
    return Vector((-math.sin(a), math.cos(a), 0))


def round_line(r, segs=28, at=(0, 0), start=0.0, squash=1.0):
    return [(at[0] + (p[0] - at[0]), at[1] + (p[1] - at[1]) * squash) for p in kit.circle(r, segs, at, start)]


class Shape(kit.Machine):
    def __init__(self, name):
        super().__init__(name)
        self.p = self.part("Part", HIGH)
        self.p.stack.append(PAGE)

    def at(self, x=0, y=0, z=0, roll=0, size=1.0, tilt=0, yaw=0):
        """Everything inside is moved, turned to the left by roll, and made larger or smaller."""
        m = Matrix.Translation((x, y, z)) @ Euler([math.radians(a) for a in (tilt, yaw, roll)]).to_matrix().to_4x4()
        return self.p.on(m @ Matrix.Scale(size, 4))

    def box(self, w, h, d, x=0, y=0, z=0, roll=0, mat="painted", paint=0, ch=0.09):
        thin = min(w, h, d) / 2
        self.p.box((w, h, d), (x, y, z), (0, 0, roll), mat, paint, min(ch, thin * 0.3), min(0.14, thin * 0.5))

    def beam(self, a, b, w, d=None, mat="painted", paint=0, ch=0.07):
        a, b = Vector((*a, 0)[:3]), Vector((*b, 0)[:3])
        m, length = kit.frame(a, b, FRONT)
        with self.p.on(m):
            thin = min(w, d or w, length) / 2
            self.p.box((w, d or w, length), mat=mat, paint=paint, ch=min(ch, thin * 0.3), inset=min(0.12, thin * 0.5))

    def slab(self, outline, d, x=0, y=0, z=0, roll=0, mat="painted", paint=0, holes=(), ch=0.08, edge=0.13):
        with self.at(x, y, z, roll):
            self.p.plate(outline, d, None, mat, paint, ch, holes, edge)

    def rod(self, a, b, r, r2=None, mat="steel", paint=0, segs=14, ch=0.07):
        self.p.rod((*a, 0)[:3], (*b, 0)[:3], r, segs, mat, paint, r2, ch)

    def tin(self, profile, x=0, y=0, z=0, mat="painted", paint=0, segs=22, smooth=35.0, wear=None):
        """Turned work that stands upright: [(height, radius)]. An open end turns in, so that a band sits on what it holds."""
        (low, at_low), (top, at_top) = profile[0], profile[-1]
        profile = ([(low, at_low * 0.8)] if at_low > 0 else []) + list(profile) + ([(top, at_top * 0.8)] if at_top > 0 else [])
        self.p.lathe(profile, (x, y, z), (x, y + 1, z), segs, mat, paint, smooth, wear=wear)

    def wheel(self, r, d, x=0, y=0, z=0, mat="cast", paint=0, bore=0.0, segs=26, ch=0.08):
        """A round plate that faces the one who looks."""
        self.p.disc((x, y, z), FRONT, r, d, segs, mat, paint, bore, ch)

    def dish(self, profile, x=0, y=0, z=0, mat="painted", paint=0, segs=26, smooth=35.0):
        """Turned work that faces the one who looks, and the same behind: [(towards you, radius)], the rim first."""
        for s in (1, -1):
            self.p.lathe(profile, (x, y, z), (x, y, z + s), segs, mat, paint, smooth)

    def ball(self, r, x=0, y=0, z=0, mat="cast", paint=0, squash=(1, 1, 1), segs=20, rings=10):
        prof = [(-math.cos(math.pi * i / rings) * r, math.sin(math.pi * i / rings) * r) for i in range(rings + 1)]
        prof[0], prof[-1] = (-r, 0), (r, 0)
        with self.p.on(Matrix.Translation((x, y, z)) @ Matrix.Diagonal((*squash, 1))):
            self.p.lathe(prof, (0, 0, 0), (0, 1, 0), segs, mat, paint, 50, wear=0.05)

    def tube(self, points, r, mat="steel", paint=0, steps=4, segs=9, close=False, wear=0.08, caps=True):
        self.p.tube([(*q, 0)[:3] for q in points], r, segs, mat, paint, steps, caps, wear, close)

    def ring(self, far, r, x=0, y=0, z=0, mat="steel", paint=0, tilt=0, yaw=0, segs=26, thick=9, squash=1.0):
        with self.at(x, y, z, 0, 1.0, tilt, yaw):
            self.p.tube([(math.cos(math.tau * i / segs) * far, math.sin(math.tau * i / segs) * far * squash, 0) for i in range(segs)], r, thick, mat, paint, 1, False, 0.08, True)

    def coil(self, wide, low, high, turns, r, x=0, z=0, mat="steel", paint=0, segs=7, lean=0.0, each=13):
        n = round(turns * each)
        self.tube([(x + math.cos(math.tau * turns * i / n) * wide + lean * (i / n) ** 2, low + (high - low) * i / n, z + math.sin(math.tau * turns * i / n) * wide) for i in range(n + 1)], r, mat, paint, 1, segs)

    def bolts(self, spots, r=0.17, deep=0.5, mat="brass"):
        """Bolt heads on both faces of a plate that is `deep` thick."""
        for x, y in spots:
            for s in (1, -1):
                self.p.lathe([(0, r * 1.1), (0.09, r), (0.15, r * 0.55), (0.16, 0)], (x, y, s * deep / 2), (x, y, s * (deep / 2 + 1)), 8, mat, 0, 35, wear=0.3)

    def spike(self, a, b, r, mat="steel", paint=0, segs=8):
        a, b = Vector((*a, 0)[:3]), Vector((*b, 0)[:3])
        self.p.lathe([(0, r), ((b - a).length, 0.0)], a, b, segs, mat, paint, wear=0.15)

    def round(self, x=0, y=0, size=1.0, roll=0, tip="brass", tip_paint=0, case="brass", band="cream"):
        """A cartridge, tip up, 3.6 tall at size 1."""
        with self.at(x, y, 0, roll, size):
            self.tin([(-1.8, 0), (-1.8, 0.92), (-1.55, 0.92), (-1.5, 0.76), (-1.38, 0.76), (-1.3, 0.88), (0.25, 0.88), (0.42, 0.74)], mat=case)
            self.tin([(0.2, 0.82), (0.24, 0.93), (0.5, 0.93), (0.54, 0.78)], paint=band)
            self.tin([(0.4, 0.7), (0.85, 0.72), (1.25, 0.56), (1.6, 0.32), (1.8, 0.0)], mat=tip, paint=tip_paint, smooth=50)

    def chain(self, a, b, links, size, mat="steel"):
        a, b = Vector((*a, 0)[:3]), Vector((*b, 0)[:3])
        way = (b - a) / links
        for i in range(links):
            m, length = kit.frame(a + way * i, a + way * (i + 1), FRONT)
            with self.p.on(m @ Matrix.Rotation(math.radians(90 * (i % 2)), 4, "Z")):
                k = length * 0.72
                pts = []
                for j in range(12):
                    g = math.tau * j / 12
                    pts.append((math.cos(g) * size * 0.62, 0, math.sin(g) * size * 0.5 + (k - size * 0.5) * (1 if math.sin(g) > 0.01 else -1 if math.sin(g) < -0.01 else 0)))
                self.p.tube(pts, size * 0.24, 6, mat, 0, 1, False, 0.1, True)

    def write(self):
        os.makedirs(OUT, exist_ok=True)
        self.build()
        thing = self.objects["Part"]
        thing.parent = None
        thing.location = (0, 0, 0)
        thing.name = thing.data.name = "Part"
        bpy.ops.object.select_all(action="DESELECT")
        thing.select_set(True)
        bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, self.kind + ".glb"), export_format="GLB", use_selection=True, export_animations=False,
            export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_materials="EXPORT", export_normals=True, export_yup=True)
        box = [max(abs(v.co[i]) for v in thing.data.vertices) for i in (0, 2, 1)]
        print("PART %-18s tris %5d  reach %.2f %.2f %.2f" % (self.kind, len(thing.data.polygons), *box))
