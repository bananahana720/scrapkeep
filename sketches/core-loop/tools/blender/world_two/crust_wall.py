"""The thin wall of basalt that closes a short cut in the Sinkhole, and what it breaks into.

crust_wall         a closed curtain of slim columns, two or three deep. In the middle, a ball's width and a half wide, only
                   one row is left: thinner, broken into lengths, and through a few cracks the light behind shows.
crust_wall_plates  the same columns in the pieces that fly, Plate_1.., each with its node in its own middle.
crust_wall_ring    what stays: the columns at both ends, and low stubs along the foot. The way between is 8 m wide.
crust_jamb         the closed rock beside such a wall: the same columns without a thin place.

Local frame: +X along the wall, +Y up, both faces finished. y = 0 is the foot of the solid box; the columns go FOOT_M
deeper, for floors that are not flat.

The columns, what the shader reads and how the light is baked: ../park/basalt_cliff.py.

  nice -n 10 blender --background --threads 1 --python-exit-code 1 \\
    --python sketches/core-loop/tools/blender/world_two/crust_wall.py -- [--out DIR]
"""
import argparse
import json
import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
sys.path.insert(0, str(HERE.parent / "park"))
import common
from basalt_cliff import Column, Soup, draw_column, drop_unseen, open_sky, to_object, wave
from basalt_columns import voronoi_columns

MODELS = HERE.parents[2] / "assets/models/world_two"
# The solid box of all of them, width, height and depth.
WIDE, HIGH, DEEP = 10.0, 8.0, 1.0
FOOT_M = 1.0
# The columns of the closed rock are thick, those of the thin place about a third of that: thick says rock, thin says here.
STEP = 0.86
# Half the width of the thin place: a ball is 2 m wide.
THIN = 1.6
# So far the breaking wall runs on into the closed rock beside it, and the closed rock beyond its box. More of that would
# narrow the way.
ENDS, JAMB_ENDS = 0.8, 0.4
# So far the rock may stand out of the row's box.
PROUD = 0.28
# How far two columns of the thin place reach into each other where no crack is.
GRIP = 0.03
# Pieces a side breaks into, and how high the stubs are that stay. The game keeps 24 flying pieces at most.
SLICES = 6
STUB_M = 0.4
# Half the way that is free once the wall is broken.
WAY = 4.05
# Cracks of the thin place: between which columns (0 is the middle), from and to which height, how wide.
CRACKS = [(-1, 0.45, 1.75, 0.06), (0, 1.70, 3.10, 0.08), (1, 3.05, 4.00, 0.06), (3, 0.90, 2.35, 0.05), (-3, 1.90, 3.15, 0.045)]
# Where a crack jumps to the next gap it runs through the column between: which column, at which height.
JUMPS = [(-1, 1.725), (0, 3.075)]


class Wall:
    def __init__(self, seed, breaks):
        self.half, self.high, self.deep, self.seed, self.breaks = WIDE / 2, HIGH, DEEP, seed, breaks
        # From here outwards the wall is of full depth.
        self.full = THIN if breaks else -1.0
        self.ends = self.half + (ENDS if breaks else JAMB_ENDS)
        rng = random.Random(seed)
        self.columns = self.sides(rng) + (self.thin(rng) if breaks else [])
        top = max(col.high for col, *_ in self.columns)
        for col, *_ in self.columns:
            if col.high == top:
                col.high = col.drums[-1]["high"] = self.high

    def crest(self, x):
        """The broken top, as a share of the height: up at the ends, down over the thin place."""
        x += 40.0 * (not self.breaks)
        dip = math.exp(-((x + 0.5) / 2.0) ** 2)
        return self.high * (0.88 - 0.13 * dip + 0.12 * wave(x, 3.0, 5, 1.9) + 0.13 * wave(x, 7.0, 6, 0.7) + 0.04 * math.tanh(x))

    def sides(self, rng):
        """The columns on both sides of the thin place: [column, what its neighbours cover, piece]"""
        # The outermost rows and the places beyond the ends are never drawn: they give the columns beside them their corners.
        rows = (-2, -1, 0, 1, 2)
        gap = (self.deep / 2 + PROUD) / 1.5
        sites, real = [], {}
        for row in rows:
            shift = 0.5 * (row % 2)
            if self.breaks:
                # Counted from the thin place outwards, so that the first column always closes up to it.
                spots = [side * (self.full + (k - 0.45 + 0.6 * shift) * STEP) for side in (-1, 1) for k in range(int((self.ends - self.full) / STEP) + 3)]
            else:
                spots = [(k + shift) * STEP for k in range(-int(self.ends / STEP) - 2, int(self.ends / STEP) + 3)]
            for spot in spots:
                x, z = spot + rng.uniform(-0.17, 0.17), row * gap + rng.uniform(-0.08, 0.08)
                site = (x, z)
                sites.append(site)
                if self.full + 0.05 < abs(x) < self.ends - 0.2 or not self.breaks and abs(x) < self.ends - 0.2:
                    crest = self.crest(x)
                    # The outer rows are a broken stair: high at the rock, low beside the thin place.
                    stair = ((abs(x) - THIN) / (self.half - THIN) if self.breaks else 0.6) + 0.9 * wave(x, row + self.seed, 4, 1.1)
                    if row == 0:
                        real[site] = crest + rng.uniform(-0.45, 0.45)
                    elif abs(row) == 1:
                        real[site] = crest * max(0.1, min(1.0, 0.26 + 0.72 * stair + rng.uniform(-0.14, 0.14)))
        limit = self.deep / 2 + PROUD - 0.05
        out, self.at = [], {}
        for site, poly in voronoi_columns(sites, gap=0.012, clip_r=STEP * 0.95):
            if site not in real:
                continue
            poly = [(max(-self.ends, min(self.ends, x)), max(-limit, min(limit, z))) for x, z in poly]
            poly = [p for k, p in enumerate(poly) if math.dist(p, poly[k - 1]) > 0.02]
            if len(poly) < 3:
                continue
            heart = Vector((sum(p[0] for p in poly), sum(p[1] for p in poly))) / len(poly)
            col = Column(tuple(heart), poly, -FOOT_M, min(real[site], self.high), rng)
            beside = []
            for i in range(len(poly)):
                a, b = Vector(poly[i]), Vector(poly[(i + 1) % len(poly)])
                way = Vector((b.y - a.y, a.x - b.x))
                mid = (a + b) * 0.5
                if way.dot(mid - heart) < 0.0:
                    way = -way
                spot = mid + way.normalized() * 0.12
                other = min((s for s in sites if s != site), key=lambda s: (s[0] - spot.x) ** 2 + (s[1] - spot.y) ** 2)
                beside.append(other if other in real else None)
            out.append([col, beside])
            self.at[site] = col
        # A place whose column came out too thin to build covers nothing.
        for row in out:
            row[1] = [b if b in self.at else None for b in row[1]]
        self.tall = {site: col.high for site, col in self.at.items()}
        return out

    def thin(self, rng):
        """One row of slim columns, each in lengths that sit a little off each other."""
        count = 10
        lines = [-THIN + 2 * THIN * (k + (rng.uniform(-0.3, 0.3) if 0 < k < count else 0.0)) / count for k in range(count + 1)]
        middle = count // 2
        lines[0], lines[-1] = -THIN - 0.22, THIN + 0.22
        out = []
        for i in range(count):
            left, right = lines[i], lines[i + 1]
            top = self.crest((left + right) / 2) + rng.uniform(-0.6, 0.5)
            cracks = [(side, *crack[1:]) for crack in CRACKS for side, line in ((-1, i), (1, i + 1)) if crack[0] + middle == line]
            jumps = [y for n, y in JUMPS if n + middle == i]
            # A crack is as jagged as the lengths beside it are short.
            cuts = sorted({y for _, low, high, _ in cracks for y in (low, low + 0.45 * (high - low), high)} | set(jumps))
            y = 0.0
            while y < top - 1.6:
                y += rng.uniform(1.0, 2.4)
                if all(abs(y - c) > 0.5 for c in cuts) and y < top - 0.7:
                    cuts.append(y)
            cuts = [-FOOT_M] + sorted(c for c in cuts if c < top - 0.4) + [top]
            core = [(left + right) / 2, rng.uniform(-0.05, 0.05)]
            front, back = rng.uniform(0.17, 0.27), rng.uniform(0.17, 0.27)
            turn = [rng.uniform(0.18, 0.36) for _ in range(4)]
            for low, high in zip(cuts, cuts[1:]):
                a, b = left - GRIP, right + GRIP
                for side, start, end, open_m in cracks:
                    if start < (low + high) / 2 < end:
                        open_m *= rng.uniform(0.45, 1.35)
                        a, b = (left + open_m / 2, b) if side < 0 else (a, right - open_m / 2)
                wide, off = b - a, rng.uniform(-0.06, 0.06)
                poly = [(a, off - 0.06), (a + wide * turn[0], off - back), (b - wide * turn[1], off - back),
                        (b, off - 0.05), (b, off + 0.06), (b - wide * turn[2], off + front), (a + wide * turn[3], off + front), (a, off + 0.05)]
                # Lengths reach into each other, only where a crack jumps they stand apart.
                foot = low + 0.022 if low in jumps else low - 0.05 if low > 0.0 else low
                head = high - 0.022 if high in jumps else high
                col = Column((core[0], off), poly, foot, min(head, self.high), rng, joints=False)
                if high != top:
                    col.tips[-1] = (rng.uniform(-0.08, 0.08), rng.uniform(-0.08, 0.08))
                    col.drums[-1]["chips"][1] = [0.0] * len(poly)
                out.append([col, [None] * len(poly)])
        return out

    def bend(self, p):
        up = max(0.0, p.y / self.high)
        lean = 0.03 * p.x + 0.9 * wave(p.x, 1.0, 2, 2.6)
        return Vector((p.x + lean * up ** 1.3, p.y, p.z + 0.03 * math.sin(0.8 * p.x + 0.5 * p.y)))

    def curtain(self, soup):
        """Closes the seams of the sides from within: the middle row of columns has a sheet inside."""
        middle = sorted([(s[0], h) for s, h in self.tall.items() if abs(s[1]) < 0.15]
                        + [(x, self.crest(x) - 0.5) for x in (-THIN - 0.1, THIN + 0.1) if self.breaks]
                        + [(x, self.crest(x) - 0.6) for x in (0.05 - self.ends, self.ends - 0.05)])
        for (xa, ha), (xb, hb) in zip(middle, middle[1:]):
            if self.breaks and xa < 0.0 < xb:
                continue
            top = min(ha, hb) - 0.2
            for z, (p, q) in ((0.012, (xa, xb)), (-0.012, (xb, xa))):
                soup.quad(Vector((p, -FOOT_M, z)), Vector((q, -FOOT_M, z)), Vector((q, top, z)), Vector((p, top, z)), ((0.0, 1.0),) * 4, (4.0, 4.0), 0.3, 0.0)

    def whole(self):
        soup = Soup()
        for col, beside in self.columns:
            draw_column(soup, col, [(-9.0, self.tall[b]) if b else None for b in beside], 0.3)
        self.curtain(soup)
        soup.points = [self.bend(p) for p in soup.points]
        return soup


def stone():
    mat = bpy.data.materials.new("basalt_cliff")
    mat.use_backface_culling = True
    return mat


def report(name, soups, **more):
    points = [soup.points[k] for soup in soups for f in soup.faces for k in f[0]]
    box = [[round(end(p[i] for p in points), 2) for end in (min, max)] for i in range(3)]
    print("CRUST", name, json.dumps({"triangles": sum(soup.triangles() for soup in soups), "x": box[0], "y": box[1], "z": box[2], **more}))


def lit(name, soup, root):
    """Bakes the open sky into a soup that stands, and leaves out what no light reaches. The floor is taken at the
    deepest place: where it lies higher, nothing just above it may be missing."""
    raised = Soup()
    raised.points, raised.faces = [p + Vector((0.0, FOOT_M, 0.0)) for p in soup.points], soup.faces
    sky, = open_sky([raised], raised, -60)
    to_object(name, soup, drop_unseen(soup, sky, 0.03), root, stone())


def make_whole(name, wall):
    root = common.empty(name + "_root")
    soup = wall.whole()
    lit(name, soup, root)
    report(name, [soup], columns=len(wall.columns))
    return root


def sort_out(wall):
    """Which columns stay, which fly in slices of the sides, and which alone."""
    stays, thin, flying = [], {}, []
    for col, beside in wall.columns:
        inner = min(abs(wall.bend(Vector((x, y, z))).x) for x, z in col.poly for y in (0.0, col.high))
        if inner > WAY:
            stays.append((col, beside))
        elif len(beside) == 8 and not any(beside) and abs(col.site[0]) < THIN + 0.1:
            thin.setdefault(round(col.site[0], 3), []).append((col, beside))
        else:
            flying.append((col, beside))
    slices = []
    for left in (True, False):
        own = sorted((row for row in flying if (row[0].site[0] < 0.0) == left), key=lambda row: row[0].site[0])
        slices += [own[k * len(own) // SLICES:(k + 1) * len(own) // SLICES] for k in range(SLICES)]
    return stays, slices + [in_two(rows) for rows in thin.values()]


def in_two(rows):
    """A column of the thin place, its lengths joined to two: in flight nobody counts them."""
    rows = sorted(rows, key=lambda row: row[0].low)
    half = len(rows) // 2
    out = []
    for some in (rows[:half], rows[half:]):
        if some:
            col = Column(some[0][0].site, some[0][0].poly, some[0][0].low, some[-1][0].high, random.Random(1), joints=False)
            col.tone = some[0][0].tone
            out.append((col, some[0][1]))
    return out


def stub_of(col, seed):
    """What stays of a column is lower than a ball's hub, so nothing seems to hold the ball. Every other one breaks at the floor."""
    own = random.Random("%s %.3f %.3f" % (seed, *col.site))
    return own.uniform(0.12, STUB_M) if own.random() < 0.45 else 0.0


def make_plates(name, wall):
    """The columns in pieces. A piece of the sides is a slice through the wall, one of the thin place a single column."""
    root, mat, soups = common.empty(name + "_root"), stone(), []
    where = {id(col): site for site, col in wall.at.items()}
    for n, rows in enumerate(sort_out(wall)[1]):
        soup = Soup()
        mine = {where[id(col)] for col, _ in rows if id(col) in where}
        for col, beside in rows:
            low = max(col.low, stub_of(col, wall.seed))
            # A stump this short only leaves dust.
            if col.high - low < 1.2:
                continue
            part = Column(col.site, col.poly, low, col.high, random.Random(n), joints=False)
            part.tone = part.drums[0]["tone"] = col.tone
            draw_column(soup, part, [(0.0, wall.tall[b]) if b in mine else None for b in beside], 0.3)
            if low < 0.5 and rows[0][0].low < 0.0:
                rim = [part.corner(0, i, low, 0) for i in range(len(col.poly))]
                for i in range(1, len(rim) - 1):
                    soup.tri(rim[0], rim[i], rim[i + 1], ((0.0, 1.0), (0.5, 1.0), (0.5, 1.0)), (1.0, 2.0), col.tone, 0.3)
        soup.points = [wall.bend(p) for p in soup.points]
        heart = Vector([(min(p[i] for p in soup.points) + max(p[i] for p in soup.points)) / 2 for i in range(3)])
        soups.append(soup)
        shown = Soup()
        shown.points, shown.faces = [p - heart for p in soup.points], soup.faces
        plate = to_object("Plate_%d" % (n + 1), shown, [(0.7,) * len(f[0]) for f in soup.faces], root, mat, stands=False)
        plate.location = (heart.x, -heart.z, heart.y)
    report(name, soups, pieces=len(soups))
    return root


def make_ring(name, wall):
    root, soup = common.empty(name + "_root"), Soup()
    stays, pieces = sort_out(wall)
    left = {id(col) for col, _ in stays}
    height = {site: wall.tall[site] if id(col) in left else stub_of(col, wall.seed) for site, col in wall.at.items()}
    for col, beside in stays:
        draw_column(soup, col, [(-9.0, height[b]) if b in height else None for b in beside], 0.3)
    for rows in pieces:
        for col, beside in rows:
            if col.low < 0.0 and stub_of(col, wall.seed) > 0.0:
                stub = Column(col.site, col.poly, col.low, stub_of(col, wall.seed), random.Random(1), joints=False)
                stub.drums[0]["tone"] = col.tone
                draw_column(soup, stub, [None] * len(beside), 0.04)
    soup.points = [wall.bend(p) for p in soup.points]
    lit(name, soup, root)
    report(name, [soup], standing=len(stays))
    return root


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(MODELS))
    args = parser.parse_args(argv)
    wall, jamb = Wall(11, True), Wall(12, False)
    for name, make, of in (("crust_wall", make_whole, wall), ("crust_wall_plates", make_plates, wall),
                           ("crust_wall_ring", make_ring, wall), ("crust_jamb", make_whole, jamb)):
        common.reset()
        common.export(make(name, of), str(Path(args.out) / (name + ".glb")), recalc_closed=False)


if __name__ == "__main__":
    main()
