"""A cliff of single basalt columns for the Sinkhole, after Reynisfjara.

The wall is never modelled. Every column is a body of its own: five to seven sides, built from drums that sit a
few centimetres off each other at the cross joints. `piece()` then sets each column with a height, a break and
a tone of its own. Where a neighbour is broken off lower, or stands further back, the sides that come into view are
drawn; a side pressed against a neighbour is left out. Towards the top the columns climb back to the rim, each ends
where it broke, and on some lies a thin piece of its next drum. Behind them the piece runs back into the cliff.

Local frame: +X along the cliff, +Y up from the floor, +Z out of the rock. Z = 0 is the bare cliff's face.

What the shader reads:
  COLOR_0  r dust and soil, g tone of the drum, b open sky (1 free, 0 deep in a cleft)
  UV0, UV1 (near mesh only) place on a column's side and that side's size, both in metres: edges and joints are drawn where they are

Nodes: <id> (near), <id>_far, <id>_hull0 (convex solid of the foot), <id>_hull1.. (of the wall above). No hull is drawn.

  nice -n 10 blender --background --threads 1 --python-exit-code 1 \
    --python sketches/core-loop/tools/blender/park/basalt_cliff.py -- [--out DIR]
"""
import argparse
import json
import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
sys.path.insert(0, str(HERE))
import common
from basalt_columns import _jittered_grid_points, voronoi_columns

MODELS = HERE.parents[2] / "assets/models/park"

# half: half its length. rim: height of the cliff behind at x = 0 and its rise per metre.
# crest_max: no column is taller. foot_m, foot_high: how far the stair of stumps runs out before the tall ones, and how high it climbs.
# ends: from which x on the foot falls back to the cliff, and by how much a metre.
# The solid lies this far inside the slant of the stumps, halfway between their corners and the notches.
FOOT_IN_M = 0.46
# Mark, in place of the dust, on what closes a cleft: it stays although no light reaches it.
BEHIND = -1.0

PIECES = {
    "basalt_cliff_a": {
        "seed": 48, "half": 10.6, "rim": (11.3, 0.5), "crest_max": 12.8, "spacing": 0.88,
        "front": 2.7, "bow": 0.006, "ends": ((-7.0, 0.8), (7.6, 1.0)), "foot_m": 2.5, "foot_high": 4.2,
    },
}
# A stand that is free on all sides: the same columns twice, back to back, without the sheet of rock behind them.
# twin: how far each half stands out from the middle. The file holds one half and shows it twice.
PIECES["basalt_stand_a"] = {**PIECES["basalt_cliff_a"], "twin": 1.2}


def wave(x, y, salt, size):
    return noise.noise(Vector((x / size, y / size, salt * 7.31)))


class Soup:
    def __init__(self):
        self.points, self.faces = [], []

    def face(self, corners, uv, size, tone, dust):
        n = len(self.points)
        self.points += corners
        self.faces.append((tuple(range(n, n + len(corners))), uv, size, tone, dust))

    def tri(self, a, b, c, uv, size, tone, dust):
        self.face([a, b, c], uv, size, tone, dust)

    def quad(self, a, b, c, d, uv, size, tone, dust):
        self.face([a, b, c, d], uv, size, tone, dust)

    def triangles(self):
        return sum(len(f[0]) - 2 for f in self.faces)


class Column:
    """One column from `low` to `high`, before the bundle's bend."""

    def __init__(self, site, poly, low, high, rng, joints=True):
        self.place, self.site, self.poly, self.low, self.high = site, site, poly, low, high
        self.tone = rng.uniform(0.18, 0.82)
        cuts = [low]
        if joints:
            y = low + rng.uniform(0.5, 3.4)
            while y < high - 0.45:
                cuts.append(y)
                y += rng.choice((rng.uniform(1.1, 2.0), rng.uniform(2.0, 3.6), rng.uniform(3.2, 5.2)))
        cuts.append(high)
        self.drums = []
        walk = Vector((0.0, 0.0))
        for k in range(len(cuts) - 1):
            walk = walk * 0.4 + Vector((rng.uniform(-0.018, 0.018), rng.uniform(-0.018, 0.018)))
            self.drums.append({
                "low": cuts[k], "high": cuts[k + 1], "off": walk.copy(), "wide": rng.uniform(0.975, 1.0),
                "turn": rng.uniform(-0.015, 0.015), "tone": self.tone + rng.uniform(-0.06, 0.06),
                "chips": [[rng.uniform(0.08, 0.2) if rng.random() < 0.07 else 0.0 for _ in poly] for _ in range(2)],
            })
        self.tips = [(rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05)) for _ in cuts]
        # The break on top is rougher than a joint.
        self.tips[-1] = (rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2))
        self.drums[-1]["chips"][1] = [rng.uniform(0.08, 0.3) if rng.random() < 0.4 else 0.0 for _ in poly]

    def move(self, by):
        self.site, self.poly = (self.site[0], self.site[1] + by), [(x, z + by) for x, z in self.poly]

    def corner(self, k, i, y, end):
        """Corner i of drum k at height y. `end` 0 or 1 when y is the drum's own lower or upper joint."""
        drum = self.drums[k]
        cx, cz = self.site
        x, z = self.poly[i][0] - cx, self.poly[i][1] - cz
        c, s = math.cos(drum["turn"]), math.sin(drum["turn"])
        wide = drum["wide"]
        if end is not None:
            wide *= 1.0 - drum["chips"][end][i]
            tip = self.tips[k + end]
            y += tip[0] * x + tip[1] * z
        return Vector((cx + drum["off"].x + (x * c - z * s) * wide, y, cz + drum["off"].y + (x * s + z * c) * wide))


def free_spans(low, high, taken, least):
    """What of low..high no neighbour covers. A neighbour's end hides 0.25 m more, so no slit opens."""
    if taken is None:
        return [(low, high)]
    out = []
    if taken[0] + 0.25 > low:
        out.append((low, min(high, taken[0] + 0.25)))
    if taken[1] - 0.25 < high:
        out.append((max(low, taken[1] - 0.25), high))
    if taken[0] + 0.25 >= high or taken[1] - 0.25 <= low:
        return [(low, high)]
    return [s for s in out if s[1] - s[0] > least]


def draw_column(soup, col, beside, least):
    n = len(col.poly)
    for i in range(n):
        j = (i + 1) % n
        wide = math.dist(col.poly[i], col.poly[j])
        for low, high in free_spans(col.low, col.high, beside[i], least):
            for k, drum in enumerate(col.drums):
                a, b = max(low, drum["low"]), min(high, drum["high"])
                if b - a < 0.03:
                    continue
                ea = 0 if a == drum["low"] else None
                eb = 1 if b == drum["high"] else None
                size = (wide, drum["high"] - drum["low"])
                va, vb, h = a - drum["low"], b - drum["low"], wide * 0.5
                soup.quad(col.corner(k, i, a, ea), col.corner(k, i, b, eb), col.corner(k, j, b, eb), col.corner(k, j, a, ea),
                          ((-h, va), (-h, vb), (h, vb), (h, va)), size, drum["tone"], 0.0)
                if eb is not None and k + 1 < len(col.drums) and b < high:
                    up = col.drums[k + 1]
                    soup.quad(col.corner(k, i, b, 1), col.corner(k + 1, i, b, 0), col.corner(k + 1, j, b, 0), col.corner(k, j, b, 1),
                              ((0.0, 0.03),) * 4, (1.0, 2.0), up["tone"], 0.25)
    if col.high < 90.0:
        k = len(col.drums) - 1
        rim = [col.corner(k, i, col.high, 1) for i in range(n)]
        mid = sum(rim, Vector()) / n - Vector((0.0, 0.05, 0.0))
        for i in range(n):
            soup.tri(mid, rim[(i + 1) % n], rim[i], ((0.0, 1.0), (0.5, 1.0), (0.5, 1.0)), (1.0, 2.0), col.drums[k]["tone"] + 0.1, 0.55)
    if col.low > 0.5:
        rim = [col.corner(0, i, col.low, 0) for i in range(n)]
        mid = sum(rim, Vector()) / n + Vector((0.0, 0.08, 0.0))
        for i in range(n):
            soup.tri(mid, rim[i], rim[(i + 1) % n], ((0.0, 1.0), (0.5, 1.0), (0.5, 1.0)), (1.0, 2.0), col.tone - 0.1, 0.0)


def ball_stop(tree, start, way):
    """Where a ball of 1 m that rolls from `start` along `way` touches the surface, or None."""
    at = Vector(start)
    for _ in range(60):
        gap = tree.find_nearest(at)[3] - 1.0
        if gap < 0.01:
            return at + way
        at += way * gap
        if (at - Vector(start)).length > 14.0:
            break
    return None


def hull_mesh(points):
    bm = bmesh.new()
    for p in points:
        bm.verts.new(p)
    got = bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.delete(bm, geom=list({v for v in got["geom_interior"] + got["geom_unused"] if isinstance(v, bmesh.types.BMVert)}), context="VERTS")
    return bm


def hull_tree(points):
    bm = hull_mesh(points)
    tree = BVHTree.FromBMesh(bm)
    bm.free()
    return tree


class Piece:
    def __init__(self, row):
        self.row = row
        # How far settle() has moved single stumps out of the rock, by the column's place.
        self.moved = {}
        # Behind this no column stands: the cliff's own rock, or a stand's other half.
        self.back = -row["twin"] - 0.35 if "twin" in row else -3.0

    def rim(self, x):
        return self.row["rim"][0] + self.row["rim"][1] * x

    def front(self, x):
        """How far out the tall columns stand at most. Bent one way only, so one convex solid fits before them."""
        (west, a), (east, b) = self.row["ends"]
        return self.row["front"] - self.row["bow"] * x * x - max(0.0, west - x) * a - max(0.0, x - east) * b

    def swell(self, x):
        """Bays of the tall columns, always behind front(). Stumps fill them up to the slant."""
        return -0.55 + min(0.55, 1.35 * wave(x, 9.0, 2, 3.0))

    def crest(self, x):
        # Towards both ends it comes down to the foot, so the last columns are low ones that lead into the cliff.
        return min(self.rim(x) - 1.3 + 1.1 * wave(x, 0.0, 3, 3.1), self.row["crest_max"] + 0.7 * wave(x, 4.0, 5, 2.4),
                   1.2 + 1.35 * (self.row["half"] + x), 1.0 + 2.3 * (self.row["half"] - x))

    def slope(self, x, z):
        """Height of the slant the stumps climb: a rolling ball meets this, so it is even along the cliff."""
        return self.row["foot_high"] * (self.front(x) + self.row["foot_m"] - z) / (self.row["foot_m"] - 0.3)

    def bend(self, p):
        """The bundle leans away from the opening on its +X side and back on the cliff, a little more with height."""
        y = max(0.0, p.y)
        return Vector((p.x - 0.03 * y - 0.003 * y * y, p.y, p.z - 0.03 * y - 0.0015 * y * y))

    def columns(self, joints):
        row, rng = self.row, random.Random(self.row["seed"])
        half, step = row["half"], row["spacing"]
        nx, nz = int(2 * half / step) + 6, int(11.0 / (step * 0.866)) + 2
        sites = [(x, z + 0.8) for x, z in _jittered_grid_points(nx, nz, step, step * 0.29, rng)]
        # Where a place stays empty its neighbours grow into it: so a few wide columns stand among the slim ones.
        sites = [s for s in sites if rng.random() > 0.11]
        out, sizes = [], {}
        for site, poly in voronoi_columns(sites, gap=0.012, clip_r=step * 1.45):
            own = random.Random("%d %.3f %.3f" % (row["seed"], *site))
            span = self.stand(site, max(p[1] for p in poly), own)
            if span is not None:
                sizes[site] = span
                out.append(Column(site, poly, *span, own, joints))
                out[-1].move(self.moved.get(site, 0.0))
        return sites, out, sizes

    def stand(self, site, lip, rng):
        """From where to where a column stands at this place, or None. `lip` is its outermost corner."""
        x, z = site
        row = self.row
        if z < self.back or abs(x) > row["half"]:
            return None
        crest = self.crest(x)
        swell = self.swell(x) + 0.25 * wave(x, 2.0, 8, 1.4)
        depth = self.front(x) + swell - z + rng.uniform(-0.45, 0.3)
        east = row["half"] - x
        west = row["half"] + x
        slope = self.slope(x, lip)
        if depth > 4.6 and east > 2.2 and west > 1.6:
            return None
        if depth <= 0.0:
            if slope < 0.3:
                return None
            # Now and then one is broken off far below its neighbours. A ball does not fit into such a hole.
            low = rng.random() < 0.28
            return -0.6, max(0.25, min(slope, 5.0 + rng.uniform(-1.5, 1.8), 0.9 + 0.95 * west) * (rng.uniform(0.5, 0.85) if low else rng.uniform(0.92, 1.04)))
        # Behind the front row they climb to the rim, each broken where it likes.
        climb = max(1.4, min(2.6, self.rim(x) + 0.7 - crest)) * max(0.0, min(depth - 0.8, 2.2)) / 2.2
        high = crest + rng.uniform(-0.6, 0.5) * (1.0 + 0.5 * (climb > 0.0)) + climb
        low = -0.6
        if depth < 0.95:
            roll = rng.random()
            if roll < 0.36:
                high = max(min(slope, 4.0), crest * rng.uniform(0.42, 0.95))
            elif roll < 0.42 and crest > 8.0 and east > 4.5:
                low = -0.6 if "twin" in row else rng.uniform(3.6, 6.4)
        elif depth < 1.9 and rng.random() < 0.2:
            high = crest * rng.uniform(0.7, 0.97)
        if east < 1.1 and rng.random() < 0.6:
            high *= rng.uniform(0.45, 0.9)
        if west < 2.6:
            high = min(high, max(0.4, crest * (0.22 + 0.3 * west) * rng.uniform(0.7, 1.1)))
        return low, high

    def cap(self, soup, fine):
        """Lumps of rock over the columns. Its front edge dives behind their tops, so no line shows."""
        step = 0.8 if fine else 3.1
        half, back = self.row["half"], -4.2
        nx = int(2 * half / step)
        nz = int((self.row["front"] - 0.4 - back) / step)

        def at(i, j):
            x = -half + 2 * half * i / nx + 0.45 * step * wave(i, j, 11, 1.3)
            t = j / nz
            z = back + (self.front(x) - 2.1 + self.swell(x) - back) * t + 0.45 * step * wave(i, j, 12, 1.3)
            lump = 1.1 * wave(x, z, 13, 2.1) + 0.8 * abs(wave(x, z, 14, 1.1))
            top = self.rim(x) + 0.45 + (lump if j else -0.9)
            # Never a long sheet: where the columns are low the cliff itself stands behind them.
            edge = max(self.crest(x) - 1.7, top - 2.4)
            y = top + (edge - top) * max(0.0, (t - 0.45) / 0.55) ** 1.3
            side = min(half - abs(x), 1.6) / 1.6
            # Beyond the cap's end the sheet dives into the cliff.
            y -= 2.0 * max(0.0, self.rim(x) - 2.6 - self.crest(x))
            return Vector((x, max(-0.6, y - 1.2 * (1.0 - side) ** 2), z - (3.0 * (1.0 - side) if x < 0.0 else 0.0) * t))

        grid = [[at(i, j) for j in range(nz + 1)] for i in range(nx + 1)]
        for i in range(nx):
            for j in range(nz):
                a, b, c, d = grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]
                tone = 0.35 + 0.3 * wave(i, j, 15, 1.7)
                uv, size, dust = ((0.0, 1.0),) * 4, (4.0, 4.0), 0.2
                if (i + j) % 2:
                    a, b, c, d = b, c, d, a
                soup.tri(a, b, c, uv[:3], size, tone, dust)
                soup.tri(a, c, d, uv[:3], size, tone + 0.06, dust)
        return grid

    def rubble(self, soup, cols, near):
        """What is left of the next drum on the high columns, and chips on the steps of the stair."""
        for k, col in enumerate(cols):
            rng = random.Random("slab %.3f %.3f" % col.place)
            if col.high > 4.0 and col.high > self.crest(col.site[0]) - 1.6 and rng.random() < 0.55 and (near or k % 3 == 0):
                self.slab(soup, rng, col)
        if not near:
            return
        for col in cols:
            rng = random.Random("chip %.3f %.3f" % col.place)
            if not 0.3 < col.high < 3.6 or rng.random() > 0.22:
                continue
            r = rng.uniform(0.1, 0.19)
            at = Vector((col.site[0] + rng.uniform(-0.2, 0.2), col.high + 0.02, col.site[1] + rng.uniform(-0.2, 0.2)))
            self.block(soup, rng, at, r, r * 1.7, 1.4, 0.3, sides=4)

    def slab(self, soup, rng, col):
        """A thin piece of the next drum, still lying flat on its column with the same lean."""
        n, (cx, cz) = len(col.poly), col.site
        k = len(col.drums) - 1
        rim = [col.corner(k, i, col.high, None) for i in range(n)]
        slope, wide, thick = col.tips[-1], rng.uniform(0.68, 0.94), rng.uniform(0.1, 0.34)
        by = Vector((rng.uniform(-0.09, 0.09), 0.0, rng.uniform(-0.12, 0.06)))
        lean = rng.uniform(-0.1, 0.1), rng.uniform(-0.1, 0.1)
        low, high = [], []
        for p in rim:
            x, z = (p.x - cx) * wide * rng.uniform(0.82, 1.0), (p.z - cz) * wide * rng.uniform(0.82, 1.0)
            flat = Vector((cx + x, col.high + slope[0] * x + slope[1] * z, cz + z)) + by
            low.append(flat - Vector((0.0, 0.06, 0.0)))
            high.append(flat + Vector((0.0, max(0.05, thick + lean[0] * x + lean[1] * z), 0.0)))
        self.prism(soup, low, high, Vector((0.0, 1.0, 0.0)), thick, col.tone + rng.uniform(-0.05, 0.1), 0.4)

    def block(self, soup, rng, at, r, long, tilt, dust, sides=0):
        n = sides or rng.choice((5, 5, 6))
        turn = rng.uniform(0.0, math.tau)
        axis = Vector((math.sin(turn) * math.sin(tilt), math.cos(tilt), math.cos(turn) * math.sin(tilt)))
        u = axis.cross(Vector((0.3, 0.2, 1.0))).normalized()
        v = axis.cross(u)
        ring = [(math.tau * (i + rng.uniform(-0.22, 0.22)) / n, r * rng.uniform(0.82, 1.15)) for i in range(n)]
        low = [at + (u * math.cos(a) + v * math.sin(a)) * q - axis * long * 0.5 for a, q in ring]
        high = [p + axis * long * rng.uniform(0.86, 1.05) for p in low]
        self.prism(soup, low, high, axis, long, rng.uniform(0.25, 0.8), dust)

    def prism(self, soup, low, high, axis, long, tone, dust):
        n = len(low)
        mid, at = sum(high, Vector()) / n, (sum(high, Vector()) + sum(low, Vector())) / (2 * n)
        for i in range(n):
            j = (i + 1) % n
            w = (low[i] - low[j]).length
            flat = [low[i], high[i], high[j], low[j]]
            uv = [(-w / 2, 0.0), (-w / 2, long), (w / 2, long), (w / 2, 0.0)]
            out = (flat[0] + flat[2]) * 0.5 - (at + axis * ((flat[0] + flat[2]) * 0.5 - at).dot(axis))
            if (flat[1] - flat[0]).cross(flat[2] - flat[0]).dot(out) < 0.0:
                flat, uv = flat[::-1], uv[::-1]
            soup.quad(*flat, uv, (w, long), tone, dust * 0.4)
            top = [mid, high[j], high[i]]
            if (top[1] - top[0]).cross(top[2] - top[0]).dot(axis) < 0.0:
                top = [top[0], top[2], top[1]]
            soup.tri(*top, ((0.0, 1.0), (0.5, 1.0), (0.5, 1.0)), (1.0, 2.0), tone, dust)

    def build(self, near):
        soup = Soup()
        sites, cols, spans = self.columns(near)
        for col in cols:
            beside, others = [], []
            n = len(col.poly)
            for i in range(n):
                a, b = Vector(col.poly[i]), Vector(col.poly[(i + 1) % n])
                way = Vector((b.y - a.y, a.x - b.x))
                mid = (a + b) * 0.5
                if way.dot(mid - Vector(col.site)) < 0.0:
                    way = -way
                spot = mid + way.normalized() * 0.12
                other = min((s for s in sites if s != col.place), key=lambda s: (s[0] - spot.x) ** 2 + (s[1] - spot.y) ** 2)
                others.append(other)
                # Sides that look into the rock are never seen.
                buried = "twin" not in self.row and way.normalized().y < -0.35 and col.site[1] < self.front(col.site[0]) + 0.6
                # Beside a stump that settle() moved nothing fits any more, so there every side is drawn.
                apart = col.place in self.moved or other in self.moved
                beside.append((-9.0, 99.0) if buried else None if apart else spans.get(other))
            draw_column(soup, col, beside, 0.3 if near else 0.6)
            if near:
                self.close_clefts(soup, col, beside, others, spans)
        # A stand has its other half behind it in place of the cave's wall and the rock above.
        if "twin" not in self.row:
            if near:
                self.curtain(soup, cols)
            self.cap(soup, near)
        self.rubble(soup, cols, near)
        soup.points = [self.bend(p) for p in soup.points]
        return soup, spans

    def settle(self):
        """Moves single stumps in or out until a ball meets the drawn stair where it meets the solid.

        Returns how many metres the two still lie apart at the worst place."""
        solid = hull_tree(self.foot_hull())
        half, best = self.row["half"], (99.0, {})
        for turn in range(36):
            soup, spans = self.build(True)
            tree = BVHTree.FromPolygons(soup.points, [f[0] for f in soup.faces])
            off, worst = {}, 0.0
            for y in (1.0, 1.5, 2.0, 2.5):
                for k in range(int(16 * half) + 1):
                    start = (0.125 * k - half, y, 9.0)
                    rock, hull = (ball_stop(t, start, Vector((0, 0, -1))) for t in (tree, solid))
                    if rock is None or hull is None:
                        continue
                    gap = hull.z - rock.z
                    worst = max(worst, abs(gap))
                    if abs(gap) < 0.25:
                        continue
                    spot = tree.find_nearest(rock + Vector((0, 0, 1)))[0]
                    site = min(spans, key=lambda s: (s[0] - spot.x) ** 2 + (s[1] + self.moved.get(s, 0.0) - spot.z + 0.3) ** 2)
                    off.setdefault(site, []).append(gap)
            if worst < best[0]:
                best = (worst, dict(self.moved))
            for site, gaps in off.items():
                self.moved[site] = max(-1.0, min(1.0, self.moved.get(site, 0.0) + (0.7 if turn < 10 else 0.3) * (max(gaps) + min(gaps)) / 2))
        self.moved = best[1]
        return round(best[0], 2)

    def close_clefts(self, soup, col, beside, others, spans):
        """Closes the finger-wide clefts between columns. Without it the cave's wall, which stands before the columns at
        the back, shines through as a bright line. A slanting glance ends on the column's hidden side, one straight
        into the cleft on an upright strip halfway in."""
        n = len(col.poly)

        def sheet(a, b, low, high):
            soup.quad(Vector((a.x, low, a.y)), Vector((a.x, high, a.y)), Vector((b.x, high, b.y)), Vector((b.x, low, b.y)),
                      ((0.0, 1.0),) * 4, (4.0, 4.0), col.tone, BEHIND)

        for i, other in enumerate(others):
            a, b = Vector(col.poly[i]), Vector(col.poly[(i + 1) % n])
            along, mid = (b - a).normalized(), (a + b) * 0.5
            out = Vector((along.y, -along.x))
            if out.dot(mid - Vector(col.site)) < 0.0:
                out = -out
            if mid.y < -0.6:
                continue
            if beside[i] is not None and out.y > -0.6:
                low, high = max(col.low, beside[i][0]), min(col.high, beside[i][1])
                if high - low > 0.05:
                    sheet(a - out * 0.02, b - out * 0.02, low, high)
            if other not in spans or other < col.place:
                continue
            low, high = max(col.low, spans[other][0]), min(col.high, spans[other][1]) - 0.12
            if high - low < 0.1:
                continue
            for way in (along, -along):
                if way.y > -0.5:
                    # Reaches into both columns, so their small offsets open nothing.
                    side, at = Vector((-way.y, way.x)) * 0.14, mid + way * 0.03
                    sheet(at - side, at + side, low, high)

    def curtain(self, soup, cols, step=0.4):
        """A dark sheet inside the second row of columns, for the wider gaps beside single stumps."""
        def post(x):
            z = max(self.front(x) + self.swell(x) - 1.2, 0.75)
            tops = sorted(c.high for c in cols if c.low < 0.0 and (c.site[0] - x) ** 2 + (c.site[1] - z) ** 2 < 0.65 ** 2)
            # Ends below the tops around it. A single short column does not count: over it the sheet is the shade behind.
            return x, z, tops[len(tops) > 2] - 0.35 if tops else 0.0

        half = self.row["half"]
        posts = [post(-half + step * k) for k in range(int(2 * half / step) + 1)]
        for (xa, za, ha), (xb, zb, hb) in zip(posts, posts[1:]):
            high = min(ha, hb)
            levels = [-0.6] + [high * 0.5, high]
            if high > 0.3:
                for low, top in zip(levels, levels[1:]):
                    soup.quad(Vector((xa, low, za)), Vector((xb, low, zb)), Vector((xb, top, zb)), Vector((xa, top, za)),
                              ((0.0, 1.0),) * 4, (4.0, 4.0), 0.4, BEHIND)

    def foot_hull(self):
        """The slant of the stumps as one smooth convex solid, without a seam for a ball to catch on."""
        half, out = self.row["half"], []
        for k in range(17):
            x = -half + 2 * half * k / 16
            f = self.front(x) - FOOT_IN_M
            out_m, full = self.row["foot_m"], self.row["foot_high"]
            # A stand has low stumps at both ends, a cliff piece only where it runs out into the hill.
            high = min(full, 1.25 + 0.9 * ((half - abs(x)) if "twin" in self.row else (half + x)))
            for y, z in ((-0.6, f + out_m + 0.2), (0.5, f + out_m), (high, f + 0.3 + (out_m - 0.3) * (1.0 - high / full)), (high, -4.0), (-0.6, -4.0)):
                out.append(self.bend(Vector((x, y, z))))
        if "twin" in self.row:
            # One foot all round, so a ball finds no gap between the backs.
            middle = Vector((0.0, 0.0, self.row["twin"]))
            out += [turned(p + middle) - middle for p in out]
        return out

    def upper_hulls(self, soup, bays=8):
        """Above the stumps one convex solid per bay, laid where a ball would touch the drawn columns."""
        tree = BVHTree.FromPolygons(soup.points, [f[0] for f in soup.faces])

        half, high = self.row["half"] - 0.3, self.row["foot_high"]
        marks = []
        for k in range(bays + 1):
            x = 1.6 - half + (2 * half - 1.6) * k / bays
            top = self.rim(x) + 0.2
            rows = [Vector((x, high - 0.4, -4.0)), Vector((x, top - 0.3, -4.0))]
            levels = [high - 0.4] + [y for y in (5.4, 7.0, 9.0, 11.0, 13.0) if y < top - 1.2]
            for y in levels:
                got = [p.z for p in (ball_stop(tree, (x + dx, max(y, 5.4), 9.0), Vector((0, 0, -1))) for dx in (-0.8, 0.0, 0.8)) if p]
                if got:
                    rows.append(Vector((x, y, sum(got) / len(got) - 0.15)))
            for z in (0.2, -2.0):
                p = ball_stop(tree, (x, top + 6.0, z), Vector((0, -1, 0)))
                if p and p.y > high:
                    rows.append(p)
            marks.append(rows)
        return [marks[k] + marks[k + 1] for k in range(bays)]


def turned(p):
    """A point of a stand's other half: turned half round its middle."""
    return Vector((-p.x, p.y, -p.z))


def both_halves(soup):
    n, whole = len(soup.points), Soup()
    whole.points = soup.points + [turned(p) for p in soup.points]
    whole.faces = soup.faces + [(tuple(i + n for i in idx), *rest) for idx, *rest in soup.faces]
    return whole


def open_sky(soups, base, floor_to, rays=40, reach=7.0):
    """For each corner the share of the open half sphere, from the drawn rock `base`, the floor and the rock behind."""
    pts = list(base.points)
    faces = [f[0] for f in base.faces]
    n = len(pts)
    pts += [Vector(p) for p in ((-60, 0, 60), (60, 0, 60), (60, 0, floor_to), (-60, 0, floor_to))]
    faces += [(n, n + 1, n + 2), (n, n + 2, n + 3)]
    tree = BVHTree.FromPolygons(pts, faces)
    rng = random.Random(9)
    ball = []
    while len(ball) < rays:
        v = Vector((rng.gauss(0, 1), rng.gauss(0, 1), rng.gauss(0, 1)))
        if v.length > 0.1:
            ball.append(v.normalized())
    out = []
    for soup in soups:
        got = []
        for idx, *_ in soup.faces:
            corners = [soup.points[i] for i in idx]
            nrm = (corners[2] - corners[0]).cross(corners[-1] - corners[1]) if len(idx) > 3 else (corners[1] - corners[0]).cross(corners[2] - corners[0])
            mid = sum(corners, Vector()) / len(idx)
            if nrm.length < 1e-9:
                got.append((1.0,) * len(idx))
                continue
            nrm.normalize()
            row = []
            for p in corners:
                start = p + (mid - p) * 0.12 + nrm * 0.03
                free = 0.0
                for v in ball:
                    d = (v + nrm * 1.02).normalized()
                    hit = tree.ray_cast(start, d, reach)[3]
                    free += 1.0 if hit is None else (hit / reach) ** 1.2
                row.append(free / rays)
            got.append(tuple(row))
        out.append(got)
    return out


def drop_unseen(soup, sky, dark):
    """Leaves out faces no light reaches: they lie inside the bundle."""
    keep = [i for i, free in enumerate(sky) if max(free) > dark or soup.faces[i][4] == BEHIND]
    soup.faces = [soup.faces[i] for i in keep]
    return [sky[i] for i in keep]


def to_object(name, soup, sky, root, mat):
    mesh = bpy.data.meshes.new(name)
    points, faces = [], []
    for idx, *_ in soup.faces:
        faces.append(tuple(range(len(points), len(points) + len(idx))))
        points += [(soup.points[i].x, -soup.points[i].z, soup.points[i].y) for i in idx]
    mesh.from_pydata(points, [], faces)
    # From far away nobody sees a joint, so the far mesh goes without.
    marked = not name.endswith("_far")
    if marked:
        uv0, uv1 = mesh.uv_layers.new(name="UVMap"), mesh.uv_layers.new(name="Size")
    paint = mesh.color_attributes.new(name="Color", type="BYTE_COLOR", domain="CORNER")
    for poly, (_, uv, size, tone, dust), free in zip(mesh.polygons, soup.faces, sky):
        for k, li in enumerate(poly.loop_indices):
            if marked:
                # glTF turns V over, so it is stored turned over here.
                uv0.data[li].uv = (uv[k][0], 1.0 - uv[k][1])
                uv1.data[li].uv = (size[0], 1.0 - size[1])
            paint.data[li].color = (min(0.98, max(0.0, dust)), min(0.98, max(0.02, tone)), min(0.98, free[k]), 1.0)
    mesh.color_attributes.active_color = paint
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = root
    return obj


def level(near, far, sky):
    """The far mesh has longer faces, so its corners lie deeper. Brings it to the near mesh's brightness."""
    def mean(soup, free):
        total = area = 0.0
        for (idx, *_), row in zip(soup.faces, free):
            a, b, c = (soup.points[i] for i in idx[:3])
            size = (b - a).cross(c - a).length * (len(idx) - 2)
            total, area = total + size * sum(row) / len(row), area + size
        return total / area
    gain = mean(near, sky[0]) / mean(far, sky[1])
    return [tuple(min(1.0, v * gain) for v in row) for row in sky[1]]


def to_solid(name, points, root):
    bm = hull_mesh([(p.x, -p.z, p.y) for p in points])
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    solid = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(solid)
    solid.parent = root
    return solid


def make(name):
    piece = Piece(PIECES[name])
    apart = piece.settle()
    near, spans = piece.build(True)
    far, _ = piece.build(False)
    foot, walls = piece.foot_hull(), piece.upper_hulls(near)
    stand = "twin" in piece.row
    if stand:
        out = Vector((0.0, 0.0, piece.row["twin"]))
        near.points, far.points = [p + out for p in near.points], [p + out for p in far.points]
        foot, walls = [p + out for p in foot], [[p + out for p in wall] for wall in walls]
        walls += [[turned(p) for p in wall] for wall in walls]
    sky = open_sky([near, far], both_halves(near) if stand else near, -60 if stand else -1)
    sky = [drop_unseen(near, sky[0], 0.03), drop_unseen(far, sky[1], 0.12)]
    sky[1] = level(near, far, sky)
    root = common.empty(name + "_root")
    mat = bpy.data.materials.new("basalt_cliff")
    mat.use_backface_culling = True
    drawn = [to_object(name, near, sky[0], root, mat), to_object(name + "_far", far, sky[1], root, mat)]
    if stand:
        for obj, other in zip(drawn, (name + "_turned", name + "_turned_far")):
            half = bpy.data.objects.new(other, obj.data)
            bpy.context.scene.collection.objects.link(half)
            half.parent = root
            half.rotation_euler.z = math.pi
    solids = [to_solid("%s_hull%d" % (name, k), points, root) for k, points in enumerate([foot] + walls)]
    print("BASALT_CLIFF", json.dumps({"piece": name, "columns": len(spans), "stumps moved": len(piece.moved), "solid off by": apart, "near": near.triangles(), "far": far.triangles(), "solids": len(solids)}))
    return root


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(MODELS))
    parser.add_argument("--seed", type=int, help="try another throw of the dice")
    parser.add_argument("--only", choices=PIECES, help="build one piece")
    args = parser.parse_args(argv)
    for name in [args.only] if args.only else PIECES:
        common.reset()
        if args.seed is not None:
            PIECES[name]["seed"] = args.seed
        root = make(name)
        path = Path(args.out) / (name + ".glb")
        common.export(root, str(path), recalc_closed=False)
        print("BASALT_CLIFF size", path.stat().st_size)


if __name__ == "__main__":
    main()
