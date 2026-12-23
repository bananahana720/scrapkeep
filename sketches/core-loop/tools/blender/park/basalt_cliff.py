"""A cliff of single basalt columns for the Sinkhole, after Reynisfjara.

The wall is never modelled. Every column is a body of its own: five to seven sides, built from drums that sit a
few centimetres off each other at the cross joints. `piece()` then sets each column with a height, a break and
a tone of its own. Where a neighbour is broken off lower, or stands further back, the sides that come into view are
drawn; a side pressed against a neighbour is left out. Towards the top the columns climb back to the rim, each ends
where it broke, and on some lies a thin piece of its next drum. Behind them the piece runs back into the cliff.

Local frame: +X along the cliff, +Y up from the floor, +Z out of the rock. Z = 0 is the bare cliff's face.

What the shader reads:
  COLOR_0  r dust and soil, g tone of the drum, b open sky (1 free, 0 deep in a cleft), a 1 on what stands on the ground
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
        "front": 2.7, "bow": 0.006, "ends": ((-7.0, 0.8), (7.6, 1.0)), "foot_m": 2.5, "foot_high": 4.2, "closed": -6.9,
    },
}
# A stand that is free on all sides: the same columns twice, back to back, with their backs drawn.
# twin: how far each half stands out from the middle. The file holds one half and shows it twice, the second time turned
# round and only `low` as high, so that no two sides are alike.
PIECES["basalt_stand_a"] = {**PIECES["basalt_cliff_a"], "twin": 1.2, "low": 0.68, "closed": -99.0}
# The cut face of the same hill on the other side of the way out. Here the hill falls to the east, so the piece is built
# like the first and then `mirrored`. It is a third of the triangles: thicker columns, `drum` times as long between the joints.
# salt: another place in the noise. closed: west of it the hill's low end covers the back rows. spare: share of the high
# columns with a slab on top; the hidden sides in the clefts are left out. most: triangles kept for the standing rock,
# before what holds single faces up. litter: broken drums on the floor.
PIECES["basalt_cliff_b"] = {
    "seed": 142, "half": 11.8, "rim": (9.6, 0.5), "crest_max": 14.2, "spacing": 1.3, "drum": 2.0, "salt": 40.0,
    "front": 2.9, "bow": 0.012, "ends": ((-8.0, 0.45), (8.6, 0.9)), "foot_m": 2.7, "foot_high": 4.0,
    "mirrored": True, "spare": 0.3, "most": 1960, "litter": 6,
}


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

    def __init__(self, site, poly, low, high, rng, joints=True, drum=1.0):
        self.place, self.site, self.poly, self.low, self.high = site, site, poly, low, high
        self.tone = rng.uniform(0.18, 0.82)
        cuts = [low]
        if joints:
            y = low + rng.uniform(0.5, 3.4)
            while y < high - 0.45:
                cuts.append(y)
                y += drum * rng.choice((rng.uniform(1.1, 2.0), rng.uniform(2.0, 3.6), rng.uniform(3.2, 5.2)))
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

    def move(self, dx, dz):
        self.site, self.poly = (self.site[0] + dx, self.site[1] + dz), [(x + dx, z + dz) for x, z in self.poly]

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
        # Another place in the noise, so that no two pieces have the same bays and the same broken top.
        self.salt = row.get("salt", 0.0)

    def rim(self, x):
        return self.row["rim"][0] + self.row["rim"][1] * x

    def front(self, x):
        """How far out the tall columns stand at most. Bent one way only, so one convex solid fits before them."""
        (west, a), (east, b) = self.row["ends"]
        return self.row["front"] - self.row["bow"] * x * x - max(0.0, west - x) * a - max(0.0, x - east) * b

    def swell(self, x):
        """Bays of the tall columns, always behind front(). Stumps fill them up to the slant."""
        return -0.55 + min(0.55, 1.35 * wave(x + self.salt, 9.0, 2, 3.0))

    def crest(self, x):
        # Towards both ends it comes down to the foot, so the last columns are low ones that lead into the cliff.
        return min(self.rim(x) - 1.3 + 1.1 * wave(x + self.salt, 0.0, 3, 3.1), self.row["crest_max"] + 0.7 * wave(x + self.salt, 4.0, 5, 2.4),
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
                out.append(Column(site, poly, *span, own, joints, row.get("drum", 1.0)))
                out[-1].move(*self.moved.get(site, (0.0, 0.0)))
        return sites, out, sizes

    def stand(self, site, lip, rng):
        """From where to where a column stands at this place, or None. `lip` is its outermost corner."""
        x, z = site
        row = self.row
        if z < self.back or abs(x) > row["half"]:
            return None
        # The hill's low end closes over these: single tops came through it and seemed to hang there.
        if x < row.get("closed", -99.0) and z < -0.9:
            return None
        crest = self.crest(x)
        swell = self.swell(x) + 0.25 * wave(x + self.salt, 2.0, 8, 1.4)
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

    def rubble(self, soup, cols, near):
        """What is left of the next drum on the high columns, and chips on the steps of the stair."""
        for k, col in enumerate(cols):
            rng = random.Random("slab %.3f %.3f" % col.place)
            if col.high > 4.0 and col.high > self.crest(col.site[0]) - 1.6 and rng.random() < self.row.get("spare", 0.55) and (near or k % 5 == 0):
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

    def litter(self, rock):
        """Broken drums on the floor, each against a stump of `rock`. They lie lower than a ball's hub, so they need no solid."""
        soup, rng = Soup(), random.Random("litter %d" % self.row["seed"])
        tree = BVHTree.FromPolygons(rock.points, [f[0] for f in rock.faces])
        for k in range(self.row.get("litter", 0)):
            x = rng.uniform(-0.95, 0.75) * self.row["half"]
            r = rng.uniform(0.13, 0.24)
            at = Vector((x, r * 0.55, self.front(x) + self.row["foot_m"] + 1.5))
            drum = Soup()
            self.block(drum, rng, at, r, r * rng.uniform(1.6, 4.2), rng.uniform(1.42, 1.6), 0.5, sides=5)
            gaps = [hit[3] for hit in (tree.ray_cast(p, Vector((0, 0, -1))) for p in drum.points) if hit[0] is not None]
            if not gaps:
                continue
            n = len(soup.points)
            soup.points += [p - Vector((0.0, 0.0, min(gaps) + 0.02)) for p in drum.points]
            soup.faces += [(tuple(i + n for i in idx), *rest) for idx, *rest in drum.faces]
        return soup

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
                # Of a side that looks into the hill only what rises above it is seen.
                buried = "twin" not in self.row and way.normalized().y < -0.35 and col.site[1] < self.front(col.site[0]) + 0.6
                # Beside a stump that settle() moved nothing fits any more, so there every side is drawn.
                apart = col.place in self.moved or other in self.moved
                beside.append((-9.0, self.rim(col.site[0]) - 1.6) if buried else None if apart else spans.get(other))
            # Of a stand's far mesh seen_faces() takes what counts, so it gets the small faces to choose from too.
            stand = "twin" in self.row
            draw_column(soup, col, beside, 0.3 if near else 0.05 if stand else 0.6)
            if near or stand:
                self.close_clefts(soup, col, beside, others, spans)
        # A stand has its other half behind it in place of the cave's wall.
        if near and "twin" not in self.row:
            self.curtain(soup, cols)
        self.rubble(soup, cols, near)
        soup.points = [self.bend(p) for p in soup.points]
        return soup, spans

    def settle(self):
        """Moves single stumps in or out until a ball meets the drawn stair where it meets the solid.

        Returns how many metres the two still lie apart at the worst place."""
        solid = hull_tree(self.foot_hull())
        half, best = self.row["half"], (99.0, 0.0, {})
        for turn in range(36):
            soup, spans = self.build(True)
            off, worst, score = {}, 0.0, 0.0
            for gap, spot, way in (self.gaps_round(soup, solid) if "twin" in self.row else self.gaps_front(soup, solid)):
                worst = max(worst, abs(gap))
                if abs(gap) < 0.25:
                    continue
                score += (abs(gap) - 0.25) ** 2
                site = min(spans, key=lambda s: (s[0] + self.moved.get(s, (0.0, 0.0))[0] - spot.x) ** 2 + (s[1] + self.moved.get(s, (0.0, 0.0))[1] - spot.z + 0.3) ** 2)
                off.setdefault(site, []).append((gap, way))
            rank = score if "twin" in self.row else worst
            if rank < best[0]:
                best = (rank, worst, dict(self.moved))
            for site, gaps in off.items():
                by = (0.7 if turn < 10 else 0.3) * (max(g for g, _ in gaps) + min(g for g, _ in gaps)) / 2
                x, z = self.moved.get(site, (0.0, 0.0))
                way = sum((w for _, w in gaps), Vector()).normalized()
                self.moved[site] = (max(-1.0, min(1.0, x - by * way.x)), max(-1.0, min(1.0, z - by * way.z)))
        self.moved = best[2]
        return round(best[1], 2)

    def gaps_front(self, soup, solid):
        """How far the solid lies before the drawn rock, where on the rock, and which way the ball came."""
        tree, way = BVHTree.FromPolygons(soup.points, [f[0] for f in soup.faces]), Vector((0, 0, -1))
        for y in (1.0, 1.5, 2.0, 2.5):
            for k in range(int(16 * self.row["half"]) + 1):
                start = (0.125 * k - self.row["half"], y, 9.0)
                rock, hull = (ball_stop(t, start, way) for t in (tree, solid))
                if rock is not None and hull is not None:
                    yield hull.z - rock.z, tree.find_nearest(rock - way)[0], way

    def gaps_round(self, soup, solid):
        """The same for a stand, all round it. What the turned half shows counts for the stump it was made from."""
        low, middle = self.row["low"], Vector((0.0, 0.0, self.row["twin"]))
        n = len(soup.points)
        points = [p + middle for p in soup.points]
        points = [p - middle for p in points + [turned(p, low) for p in points]]
        tree = BVHTree.FromPolygons(points, [f[0] for f in soup.faces] + [tuple(i + n for i in f[0]) for f in soup.faces])
        own = len(soup.faces)
        for y in (1.0, 1.5, 2.0, 2.5):
            for k in range(180):
                out = Vector((math.sin(math.tau * k / 180), 0.0, math.cos(math.tau * k / 180)))
                start = Vector((8.0 * out.x, y, 0.0)) + out * 14.0 - middle
                rock, hull = (ball_stop(t, start, -out) for t in (tree, solid))
                if rock is None or hull is None:
                    continue
                # ball_stop gives the ball's foremost point; its middle lies 1 m behind.
                rock, hull = rock + out, hull + out
                if (hull - start).length < (rock - start).length:
                    spot, _, face, far = tree.find_nearest(hull)
                    gap = far - 1.0
                else:
                    spot, _, face, _ = tree.find_nearest(rock)
                    gap = 1.0 - solid.find_nearest(rock)[3]
                way = -out
                if face >= own:
                    spot, way = turned(spot + middle, 1.0) - middle, turned(way, 1.0)
                yield gap, spot, way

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
            if beside[i] is not None and out.y > -0.6 and "spare" not in self.row:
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
        # Towards the ends the columns are low and it would look out beside them.
        posts = [post(2.4 - half + step * k) for k in range(int((2 * half - 4.4) / step) + 1)]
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
            high = min(full, 1.1 + 0.5 * (half - abs(x)) if "twin" in self.row else 1.25 + 0.9 * (half + x))
            for y, z in ((-0.6, f + out_m + 0.2), (0.5, f + out_m), (high, f + 0.3 + (out_m - 0.3) * (1.0 - high / full)), (high, -4.0), (-0.6, -4.0)):
                out.append(self.bend(Vector((x, y, z))))
        if "twin" in self.row:
            # One foot all round, so a ball finds no gap between the backs.
            middle = Vector((0.0, 0.0, self.row["twin"]))
            out += [turned(p + middle, self.row["low"]) - middle for p in out]
        return out

    def upper_hulls(self, soup, bays=8):
        """Above the stumps one convex solid per bay, laid where a ball would touch the drawn columns."""
        tree = BVHTree.FromPolygons(soup.points, [f[0] for f in soup.faces])

        half, high = self.row["half"] - 0.3, self.row["foot_high"]
        # A cliff's solids run back into the hill and up to its rim. A stand's end at its middle, no higher than its columns.
        stand = "twin" in self.row
        back = -self.row["twin"] if stand else -4.0
        marks = []
        for k in range(bays + 1):
            x = 1.6 - half + (2 * half - 1.6) * k / bays
            top = self.rim(x) + 0.2
            if stand:
                ridge = ball_stop(tree, (x, 22.0, back), Vector((0, -1, 0)))
                top = min(top, ridge.y) if ridge else 0.0
                if top < high + 0.6:
                    # The low ends: a little solid that comes down with them.
                    rows = [Vector((x, 0.0, back)), Vector((x, max(0.4, top - 0.2), back))]
                    for y in (1.0, 1.8, 2.6, 3.4):
                        p = ball_stop(tree, (x, y, 9.0), Vector((0, 0, -1)))
                        if p and y < top - 0.4:
                            rows.append(Vector((x, y, p.z - 0.15)))
                    marks.append(rows)
                    continue
            rows = [Vector((x, high - 0.4, back)), Vector((x, top - 0.3, back))]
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
        return [a + b for a, b in zip(marks, marks[1:])]


def turned(p, low):
    """A point of a stand's other half: turned half round its middle, and lower."""
    return Vector((-p.x, p.y * low, -p.z))


def both_halves(soup, low):
    n, whole = len(soup.points), Soup()
    whole.points = soup.points + [turned(p, low) for p in soup.points]
    whole.faces = soup.faces + [(tuple(i + n for i in idx), *rest) for idx, *rest in soup.faces]
    return whole


def seen_faces(soup, low, rings, most=None, free=None):
    """The faces that show in at least one of the two halves from somewhere on the rings (radius, heights). With `most`
    triangles, those that show the largest area. A cliff has no other half (`low` None), and `free` says where an eye can be."""
    whole = soup if low is None else both_halves(soup, low)
    tree = BVHTree.FromPolygons(whole.points, [f[0] for f in whole.faces])
    eyes = [Vector((far * math.sin(math.tau * k / 24), y, far * math.cos(math.tau * k / 24))) for far, heights in rings for y in heights for k in range(24)]
    eyes = [eye for eye in eyes if free is None or free(eye)]
    half, shown = len(soup.faces), {}
    for n, (idx, *_) in enumerate(whole.faces):
        face = n % half
        if most is None and face in shown:
            continue
        corners = [whole.points[i] for i in idx]
        nrm = (corners[2] - corners[0]).cross(corners[-1] - corners[1]) if len(idx) > 3 else (corners[1] - corners[0]).cross(corners[2] - corners[0])
        area = nrm.length * 0.5
        if area < 1e-9:
            continue
        nrm.normalize()
        mid = sum(corners, Vector()) / len(idx)
        spots = [mid] + [p + (mid - p) * t for p in corners for t in (0.1, 0.5)]
        for eye in eyes:
            flat = (eye - mid).normalized().dot(nrm)
            if flat <= 0.0:
                continue
            free = 0
            for spot in spots:
                start = spot + nrm * 0.02
                way = eye - start
                free += tree.ray_cast(start, way.normalized(), way.length)[0] is None
                if free and most is None:
                    break
            if free:
                shown[face] = max(shown.get(face, 0.0), area * flat * free / len(spots))
                if most is None:
                    break
    if most is None:
        return set(shown)
    closing = set()
    for _ in range(8):
        kept, count = set(), 0
        for face in sorted(shown, key=lambda f: (f not in closing, -shown[f])):
            size = len(soup.faces[face][0]) - 2
            if count + size <= most:
                kept.add(face)
                count += size
        holes = see_through(whole, half, kept, eyes)
        print("BASALT_CLIFF far mesh: sky shows through", len(holes), "faces")
        if not holes - closing:
            break
        closing |= holes
        shown.update({face: shown.get(face, 0.0) for face in holes})
    return kept


def see_through(whole, half, kept, eyes, step=0.25):
    """The faces whose loss lets the sky shine through the rock, seen from `eyes`."""
    def front(tree, start, way):
        """The first face turned to the eye: the game draws no backs."""
        for _ in range(40):
            at, nrm, face, _ = tree.ray_cast(start, way)
            if at is None or nrm.dot(way) < 0.0:
                return face
            start = at + way * 0.005
        return None

    full = BVHTree.FromPolygons(whole.points, [f[0] for f in whole.faces])
    left = BVHTree.FromPolygons(whole.points, [f[0] for n, f in enumerate(whole.faces) if n % half in kept])
    holes = set()
    for eye in eyes[::2]:
        side = Vector((eye.z, 0.0, -eye.x)).normalized()
        for k in range(int(24 / step)):
            for y in range(int(15 / step)):
                way = (side * (k * step - 12.0) + Vector((0.0, (y + 0.5) * step, 0.0)) - eye).normalized()
                if front(left, eye, way) is None:
                    face = front(full, eye, way)
                    if face is not None:
                        holes.add(face % half)
    return holes


def held_up(soup, kept):
    """The kept faces, and one more beside each group of them that touches no other, so that nothing hangs in the air.
    A strip in a cleft that nothing touches goes: a stand has its other half behind it."""
    tree = BVHTree.FromPolygons(soup.points, [f[0] for f in soup.faces])

    def beside(face):
        corners = [soup.points[i] for i in soup.faces[face][0]]
        mid = sum(corners, Vector()) / len(corners)
        return {hit[2] for p in corners + [mid] for hit in tree.find_nearest_range(p, 0.025)} - {face}

    touching = {n: set() for n in range(len(soup.faces))}
    for n in touching:
        for other in beside(n):
            touching[n].add(other)
            touching[other].add(n)
    size = lambda n: soup.faces[n][2][0] * soup.faces[n][2][1]
    for _ in range(4):
        left, groups = set(kept), []
        while left:
            group, edge = set(), [left.pop()]
            while edge:
                n = edge.pop()
                group.add(n)
                edge += touching[n] & left
                left -= touching[n]
            groups.append(group)
        groups.sort(key=len)
        for group in groups[:-1]:
            more = set().union(*(touching[n] for n in group)) - kept
            if more:
                kept.add(max(more, key=lambda n: (len(touching[n] & kept), size(n))))
            elif all(soup.faces[n][4] == BEHIND for n in group):
                kept -= group
    return kept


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


def drop_unseen(soup, sky, dark, seen=None, whole=False):
    """Leaves out faces no light reaches: they lie inside the bundle. Of a stand also those that are not in `seen`,
    and with `whole` it leaves nothing hanging in the air."""
    keep = [i for i, free in enumerate(sky) if max(free) > dark or soup.faces[i][4] == BEHIND]
    if seen is not None:
        keep = seen.intersection(keep)
        keep = sorted(held_up(soup, keep) if whole else keep)
    soup.faces = [soup.faces[i] for i in keep]
    return [sky[i] for i in keep]


def to_object(name, soup, sky, root, mat, stands=True):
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
            paint.data[li].color = (min(0.98, max(0.0, dust)), min(0.98, max(0.02, tone)), min(0.98, free[k]), float(stands))
    mesh.color_attributes.active_color = paint
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = root
    return obj


def mirrored(soup, sky):
    """The same rock with left and right changed over. Its faces turn round too, so they still look outwards."""
    out = Soup()
    out.points = [Vector((-p.x, p.y, p.z)) for p in soup.points]
    out.faces = [(idx[::-1], tuple(uv)[::-1], *rest) for idx, uv, *rest in soup.faces]
    return out, [row[::-1] for row in sky]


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
    stand, seen = "twin" in piece.row, (None, None)
    if stand:
        out = Vector((0.0, 0.0, piece.row["twin"]))
        near.points, far.points = [p + out for p in near.points], [p + out for p in far.points]
        foot, walls = [p + out for p in foot], [[p + out for p in wall] for wall in walls]
        walls += [[turned(p, piece.row["low"]) for p in wall] for wall in walls]
        whole = both_halves(near, piece.row["low"])
        seen = [seen_faces(near, piece.row["low"], ((13.0, (1.5, 3.5, 9.0)), (26.0, (3.0, 14.0)))),
                seen_faces(far, piece.row["low"], ((95.0, (3.0, 14.0)),), 1240)]
    elif "most" in piece.row:
        # From the floor before it, and from the hill's top. The far mesh is the same rock with less of it.
        # What lies inside the hill behind it nobody sees. The hill's face ends at z = -1.4.
        near.faces = [f for f in near.faces if any(near.points[i].z > -1.4 or near.points[i].y > piece.rim(near.points[i].x) - 0.4 for i in f[0])]
        # Strips that touch nothing go first, so that what they covered is counted as seen.
        near.faces = [near.faces[i] for i in sorted(held_up(near, set(range(len(near.faces)))))]
        far.points, far.faces = near.points, near.faces
        def free(eye):
            return eye.z > 3.0 or eye.y > piece.rim(eye.x) + 1.5
        seen = [seen_faces(near, None, ((13.0, (1.5, 3.5, 9.0, 18.0)), (26.0, (3.0, 14.0)), (60.0, (3.0,))), piece.row["most"], free),
                seen_faces(far, None, ((95.0, (3.0, 14.0)),), 1240, free)]
    sky = open_sky([near, far], whole if stand else near, -60 if stand else -1)
    # A far mesh made of what is seen keeps its dark faces: they close it against what lies behind.
    sky = [drop_unseen(near, sky[0], 0.03, seen[0], True), drop_unseen(far, sky[1], 0.12 if seen[1] is None else -1.0, seen[1], "most" in piece.row)]
    sky[1] = level(near, far, sky)
    litter = piece.litter(near)
    if litter.faces:
        sky[0] += open_sky([litter], near, -1)[0]
        n = len(near.points)
        near.points += litter.points
        near.faces += [(tuple(i + n for i in idx), *rest) for idx, *rest in litter.faces]
    if piece.row.get("mirrored"):
        (near, near_sky), (far, far_sky) = mirrored(near, sky[0]), mirrored(far, sky[1])
        sky = [near_sky, far_sky]
        foot, *walls = [[Vector((-p.x, p.y, p.z)) for p in points] for points in [foot] + walls]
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
            half.scale.z = piece.row["low"]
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
