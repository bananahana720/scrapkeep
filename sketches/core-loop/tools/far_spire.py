#!/usr/bin/env python3
"""The rock of the Crown's spire: one needle of split granite, struck by lightning.

The needle is a bundle of upright columns. Each has its own cross breaks, its own height and its own broken
head, so nothing goes round it as a ring. It is carved as one volume and cut into the three parts that move
apart when it breaks: the foot, the half with the ladder (x < 0) and the half with the conductor (x > 0).

    python tools/far_spire.py make            puts the rock into assets/models/park/landmark_spire*.glb, and the
                                              flat stone round it into landmark_spire_detail1.glb
    python tools/far_spire.py outline         how far out the rock stands every 10 m, for whatever is fastened to it
    python tools/far_spire.py out.png 1.0 29  four quick views of a seed

The nodes, their pivots and the collision mesh come from tools/blender/park/landmarks.py; run that one first.
"""
import json
import struct
import sys
from pathlib import Path

import numba
import numpy as np
from scipy import ndimage, optimize, sparse, spatial
from scipy.sparse import csgraph
from skimage import measure

sys.path.insert(0, str(Path(__file__).resolve().parent))
import far_pillar as rock

MARK_IMPORT = """[remap]

importer="3d_texture"
type="CompressedTexture3D"

[params]

compress/mode=0
compress/high_quality=false
compress/lossy_quality=0.7
compress/hdr_compression=1
compress/channel_pack=0
mipmaps/generate=false
mipmaps/limit=-1
slices/horizontal=23
slices/vertical=2
"""
OUT = Path(__file__).resolve().parent.parent / "assets" / "models" / "park"
MARKS = OUT.parent.parent / "park" / "crown_spire_marks.webp"
LOW, TOP = -2.0, 330.0
CUT = 38.0        # the foot ends here, the halves turn on it
PIVOT = 15.0
DEEP = 1.3        # how deep the crack goes in, its light lies a little over the ground of it
LEDGE = 106.0     # over this the half with the ladder has broken away, all but one shard
SCAR = 1.6
HALF = 17.0       # half width of the volume
LOWER = 60.0      # up to here the fight runs round it
# Up to there a ball meets twelve upright walls whose corners are 15 m out. No rock stands outside them.
WALLS = [(15 + 30 * k, 15 * np.cos(np.radians(15))) for k in range(12)]
MARK_M = 0.75     # one step of the volume that tells the shader how old, wet and sunken the rock is
MARK_AT, MARK_N = (-17.25, -2.0, -17.25), (46, 444, 46)
BOWL = 0.000441    # the ground rises by this times the square of the way out
PLATES = 35.0     # flat broken stone lies out to here, on the side the big piece fell to
# Granite splits along joints: two upright sets that cross at a slant, and level ones that break the columns into blocks.
# Every slab between two joints of the first set has its own joints of the second; each column ends at its own height.
TURN, SKEW = 17.0, 8.0
SLABS = [
    ((-16.0, -7.2), (-16.0, -4.6, 4.4, 16.0), (133, 222, 104)),
    ((-7.2, 0.6), (-16.0, -6.0, 2.6, 16.0), (109, 118, 99)),
    ((0.6, 7.6), (-16.0, -8.4, -2.4, 5.6, 16.0), (196, 252, 330, 164)),
    ((7.6, 12.0), (-16.0, -5.4, 3.6, 16.0), (212, 274, 141)),
    ((12.0, 16.5), (-16.0, -4.0, 5.0, 16.0), (86, 232, 118)),
]
# The outside faces: which way each looks (0 = +z, 90 = +x) and how far from the axis it stands.
FACES_OUT = [(14, 13.9), (58, 13.5), (97, 14.2), (141, 13.4), (188, 14.1), (233, 13.6), (281, 14.2), (327, 13.5)]
SHARD = 222       # the head of the one that stayed when the half beside it fell
SEED = 17
FACES = {"left": 8000, "right": 10100}
# The coarser models: how many blocks of a column make one, and to how many metres their corners are rounded.
COARSE = [("mid", 1, 0.125), ("far", 6, 0.75)]


def unit(*v):
    return np.array(v) / np.linalg.norm(v)


def way(degrees, up=0.0):
    a = np.radians(degrees)
    v = np.array([np.cos(a), up, np.sin(a)])
    return v / np.linalg.norm(v)


def seam(y):
    """Where the bolt split it: x of the cut at each height. It jumps from joint to joint."""
    rng = np.random.default_rng(7)
    at = np.cumsum(np.append(-6.0, rng.uniform(7, 19, 40)))
    return np.interp(y, at, np.where(np.arange(41) % 2, 1, -1) * rng.uniform(0.3, 1.5, 41)) + jag(rng, y)


def jag(rng, y):
    at = np.cumsum(np.append(-6.0, rng.uniform(1.6, 4.5, 130)))
    return np.interp(y, at, rng.uniform(-0.3, 0.3, 131))


def blocks(seed):
    """Every block as the planes that bound it: rows of normal and distance, the rock is where n.p < d for all."""
    rng = np.random.default_rng(seed)
    out = []
    for (u0, u1), vs, heads in SLABS:
        for v0, v1, head in zip(vs, vs[1:], heads):
            mid_u, mid_v = (u0 + u1) / 2, (v0 + v1) / 2
            low, tip = LOW - 2, head > 320
            deep = [u0, u1, v0, v1]
            # The middle of the column, a step behind its faces, so that no joint can be seen through.
            core = [[*-way(TURN), -(u0 + 0.5)], [*way(TURN), u1 - 0.5], [*-way(90 + TURN + SKEW), -(v0 + 0.5)], [*way(90 + TURN + SKEW), v1 - 0.5],
                    [0, 1, 0, head - (24 if tip else 5)], [0, -1, 0, -low]]
            core += [[*way(90 - at), far - 3.4 - 0.012 * max(0, head - 60)] for at, far in FACES_OUT]
            column = len(out)
            out.append((np.array(core), low, head, column))
            back, before = np.clip(rng.normal(0.9, 0.9), 0, 2.2), np.full(4, -1.0)
            edge = np.full(4, -1.0)
            shelf = np.zeros(len(FACES_OUT))
            while low < head - 0.5:
                high = low + rng.choice([rng.uniform(7, 12), rng.uniform(15, 26), rng.uniform(28, 48)], p=[0.25, 0.4, 0.35])
                last = high > head - 12
                high = head if last else high
                # It shrinks as it climbs, and no block stands quite where the one below it does.
                thin = 1.6 * np.clip((high - 150) / 180, 0, 1)
                twist, middle = rng.normal(0, 4.0), (low + high) / 2
                rows = []
                for k, (side, at) in enumerate(((-1, u0), (1, u1), (-1, v0), (1, v1))):
                    turned = way((TURN if k < 2 else 90 + TURN + SKEW) + twist + rng.normal(0, 2.5), side * rng.normal(0.018, 0.03)) * side
                    inset = 0.6 * thin + np.clip(rng.normal(-0.35, 0.45), -1.0, 0.6)
                    # Hardly anything overhangs, and high up nothing stands on a narrower neck.
                    before[k] = inset = max(inset, before[k] + (rng.uniform(0, 0.25) if low > 200 or (head == SHARD and low > 90) else rng.uniform(-0.4, 0.1)))
                    if head == SHARD and low > 90:
                        # It stands alone against the sky: each block starts where the one below it ended, or behind that.
                        lean = turned[1] * side
                        before[k] = inset = max(inset, edge[k] + lean * (middle - low))
                        edge[k] = inset + lean * (high - middle)
                    foot = np.array([0, middle, 0]) + (way(TURN) * mid_u + way(90 + TURN + SKEW) * mid_v)
                    # Distance of the joint from the column's middle, measured along the turned normal.
                    rows.append([*turned, turned @ foot + (at - (mid_u if k < 2 else mid_v)) * side - inset])
                foot = way(TURN) * mid_u + way(90 + TURN + SKEW) * mid_v
                def cut(n, through):
                    n = np.array(n, float)
                    n /= np.linalg.norm(n)
                    rows.append([*n, n @ np.array(through, float)])
                ledge = last and 95 < head < 119
                flat = 0.05 if ledge else (0.45 if last else 0.16)
                top = (rng.normal(0, flat), 1, rng.normal(0, flat))
                if tip and last:
                    top = (-0.95, 1, 0.42)
                cut(top, (foot[0], high + (0.0 if last else 0.3), foot[2]) if not tip or not last else (foot[0], high - 1.0, foot[2]))
                cut((rng.normal(0, 0.12), -1, rng.normal(0, 0.12)), (foot[0], low - rng.uniform(0.6, 2.4), foot[2]))
                # Knocked off: upright edges, and now and then a whole upper corner along a slanting break.
                broken = rng.integers(0, 6)
                for su in (-1, 1):
                    for sv in (-1, 1):
                        corner = foot + way(TURN) * su * (u1 - u0) / 2 + way(90 + TURN + SKEW) * sv * (v1 - v0) / 2
                        inward = -(way(TURN) * su + way(90 + TURN + SKEW) * sv) / 1.41
                        if rng.random() < 0.6:
                            n = way(TURN) * su * rng.uniform(0.4, 2.2) + way(90 + TURN + SKEW) * sv
                            lean, off = rng.normal(0, 0.03), rng.uniform(0.8, 2.8)
                            if head != SHARD or low <= 90:
                                cut((n[0], lean, n[2]), corner + inward * (thin + off) + np.array([0, middle, 0]))
                        # Long shards at the heads, shorter breaks below.
                        if (rng.random() < 0.7 if last else broken == su + 1 + (sv + 1) // 2) and not ledge:
                            n = way(TURN) * su * rng.uniform(0.3, 1.4) + way(90 + TURN + SKEW) * sv * rng.uniform(0.3, 1.4)
                            cut((n[0], rng.uniform(0.16, 0.8), n[2]), corner + inward * (thin + rng.uniform(1.0, 3.0)) + np.array([0, high - rng.uniform(0, 6), 0]))
                for m, (at, far) in enumerate(FACES_OUT):
                    n = way(90 - at + rng.normal(0, 3.0), rng.normal(0.012, 0.025))
                    shelf[m] = 0 if low < 3 else max(back + np.clip(rng.normal(0.2, 0.8), -back, 1.4), shelf[m] - 0.3)
                    rows.append([*n, far + n[1] * middle - shelf[m] - 0.012 * max(0, middle - 60)])
                out.append((np.array(rows), low - 4, high + 6, -1 - column))
                low = high
    # Broken blocks lean against the foot all round, most and largest where the big piece came down.
    at = 0.0
    while at < 360:
        near = np.exp(-(((at - 262 + 180) % 360 - 180) / 60) ** 2)
        wide, tall = rng.uniform(2.2, 4.6), rng.uniform(1.5, 3.0) + near * rng.uniform(0, 4.6)
        spin = at + rng.normal(0, 9)
        out_, along = way(90 - spin, rng.uniform(0.02, 0.2)), way(-spin)
        mid = way(90 - at) * 13.0
        rows = [[*along, along @ mid + wide / 2], [*-along, -along @ mid + wide / 2], [*out_, out_ @ mid + rng.uniform(1.7, 2.4)], [*-way(90 - at), -8.0], [0, -1, 0, 3.0]]
        for _ in range(3):
            n = np.array([0, 1, 0]) + way(90 - at) * rng.uniform(0.0, 0.7) + along * rng.normal(0, 0.55)
            n /= np.linalg.norm(n)
            rows.append([*n, n @ (mid + np.array([0, tall * rng.uniform(0.85, 1.15), 0]))])
        rows += [[*way(90 - a), d - 0.03] for a, d in WALLS]
        out.append((np.array(rows), LOW - 2, tall + 5, -1 - len(out)))
        at += np.degrees(wide / 13.0) * rng.uniform(0.5, 0.7)
    return out


def pieces(rows, rng):
    """A block as weather leaves it: split again along lesser joints, every piece a little inside the block it came from."""
    corners = body(rows)
    if corners is None:
        return []
    low, high = corners[:, 1].min(), corners[:, 1].max()
    middle = corners.mean(0)
    out = [np.c_[rows[:, :3], rows[:, 3] - np.where(rows[:, 1] > 0.5, 0.2, 0.75)]]
    at = low
    while at < high - 1.5:
        top = at + rng.choice([rng.uniform(1.8, 3.5), rng.uniform(4, 9), rng.uniform(10, 22)], p=[0.2, 0.4, 0.4])
        top = high + 1 if top > high - 2 else top
        split = rng.random() < 0.45
        joint = way(rng.choice([TURN, 90 + TURN + SKEW]) + rng.normal(0, 7), rng.normal(0, 0.05))
        through = middle + joint * rng.uniform(-1.4, 1.4)
        for side in ((-1, 1) if split else (0,)):
            piece = rows.copy()
            for k in range(len(piece)):
                if abs(piece[k, 1]) < 0.5:
                    n = piece[k, :3] + rng.normal(0, 0.022, 3)
                    n /= np.linalg.norm(n)
                    # Turned about the point of the face nearest to the piece, then set back, so it stays in the block.
                    here = np.array([middle[0], (at + top) / 2, middle[2]])
                    face = here + piece[k, :3] * (piece[k, 3] - piece[k, :3] @ here)
                    piece[k] = [*n, n @ face - rng.choice([0.03, rng.uniform(0.05, 0.35), rng.uniform(0.35, 0.75)], p=[0.35, 0.45, 0.2])]
            more = [[*level, level @ np.array([middle[0], v, middle[2]])] for level, v in ((unit(rng.normal(0, 0.13), 1, rng.normal(0, 0.13)), top + 0.15), (unit(rng.normal(0, 0.1), -1, rng.normal(0, 0.1)), at - 0.3))]
            if side:
                more.append([*(joint * side), joint @ through * side + 0.12])
            if rng.random() < 0.5:
                # One of its corners is off.
                spot = corners[rng.integers(len(corners))]
                n = (spot - middle) * (1, 0, 1)
                n = unit(n[0], np.linalg.norm(n) * rng.uniform(0.0, 0.5), n[2])
                more.append([*n, n @ np.array([spot[0], top if n[1] > 0 else at, spot[2]]) - rng.uniform(0.5, 1.5)])
            out.append(np.concatenate([piece, more]))
        at = top
    return out


def carve(dx, seed=SEED, fine=True):
    """The rock as distances to its surface, in metres, more than 0 inside. `fine` adds what only shows close by."""
    c = np.arange(-HALF + dx / 2, HALF, dx, dtype=np.float32)
    y = np.arange(LOW - 2 + dx / 2, TOP + 8, dx, dtype=np.float32)
    n = lambda k, across, up: rock.noise(seed + k, c, y, c, across, up)
    x, h, z = c[:, None, None], y[None, :, None], c[None, None, :]
    field = np.full((len(c), len(y), len(c)), -4.0, np.float32)
    rng = np.random.default_rng(seed)
    stones = []
    for rows, low, high, core in blocks(seed):
        stones += [rows] if core >= 0 or not fine else pieces(rows, rng)
        if fine and core < 0 and low == LOW - 2:
            # A ball rolls against the blocks at the foot, so no split takes them far back from its walls.
            stones.append(np.c_[rows[:, :3], rows[:, 3] - 0.3])
    dice = np.random.default_rng(seed + 1)
    tone = np.zeros(field.shape, np.float32)
    for rows in stones:
        corners = body(rows)
        if corners is None:
            continue
        (i0, k0, j0), (i1, k1, j1) = [[np.clip(np.searchsorted(axis, v + d), 0, len(axis)) for axis, v in zip((c, y, c), corner)] for corner, d in ((corners.min(0), -2 * dx), (corners.max(0), 2 * dx))]
        to = [far - a * x[i0:i1] - b * h[:, k0:k1] - d * z[:, :, j0:j1] for a, b, d, far in rows.astype(np.float32)]
        spot = field[i0:i1, k0:k1, j0:j1]
        here = np.minimum.reduce(np.broadcast_arrays(*to))
        # Most faces are as old as the rock. One in nine broke of late.
        age = dice.uniform(0.62, 0.95) if dice.random() < 0.11 else dice.uniform(0.0, 0.34)
        tone[i0:i1, k0:k1, j0:j1][here > spot] = age
        np.maximum(spot, here, out=spot)
    if fine:
        field += 0.22 * (n(7, 2.0, 2.6) - 0.5)
    # No air is shut in.
    air, _ = ndimage.label(field <= 0)
    field = np.where((field <= 0) & (air != air[0, 0, 0]), 0.5, field)
    if fine:
        # A narrow slot that runs deep between two columns is stone from two steps in.
        full = np.pad(field > 0, 12)
        shut, inner = [ndimage.distance_transform_edt(ndimage.distance_transform_edt(~full) * dx < r) * dx - r for r in (1.0, 3.0)]
        fill = np.minimum(shut, inner - 1.4)[12:-12, 12:-12, 12:-12].astype(np.float32)
        field = np.where((field <= 0) & (fill > 0), 0.3, field)
        # A flake too thin to stand has long fallen.
        thick = ndimage.distance_transform_edt(np.pad(field > 0, 12)) * dx > 0.8
        far = (ndimage.distance_transform_edt(~thick) * dx)[12:-12, 12:-12, 12:-12]
        field = np.where((field > 0) & (far > 1.8), -0.3, field)
    room = np.min([d - 0.12 - x * np.sin(np.radians(a)) - z * np.cos(np.radians(a)) for a, d in WALLS], 0)
    if fine:
        # Between the blocks at the foot lies smaller stuff, uneven and knee high to a ball.
        field = np.maximum(field, np.minimum(room - 0.45, 1.0 + 0.9 * n(8, 3.0, 9.0) - h))
        # Its last half metre runs out flat to where the plates begin.
        field = np.maximum(field, np.minimum(room - 0.02, 0.1 + 0.8 * room + 0.5 * (n(9, 1.6, 9.0) - 0.4) - h))
    field = np.where(h < LOWER + 1, np.minimum(field, room), field)
    return field.astype(np.float32), c, y, tone


def body(rows):
    """The corners of a block."""
    # The middle of the largest ball that fits in it.
    ball = optimize.linprog([0, 0, 0, -1], np.c_[rows[:, :3], np.ones(len(rows))], rows[:, 3], bounds=[(None, None)] * 3 + [(0.05, 9)])
    if ball.status:
        return None
    pos = spatial.HalfspaceIntersection(np.c_[rows[:, :3], -rows[:, 3]], ball.x[:3]).intersections
    return pos


def hull(pos, step):
    return hull_of(np.unique(np.round(pos / step) * step, axis=0))


def hull_of(pos):
    shell = spatial.ConvexHull(pos)
    tri = shell.simplices.copy()
    out = np.einsum("ij,ij->i", np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]]), shell.equations[:, :3]) < 0
    tri[out] = tri[out][:, ::-1]
    return pos, tri, shell.equations


def coarse(seed, join, step):
    """The same blocks with nothing but their own faces, so the edges stay. `join` puts that many of a column into one."""
    columns = {}
    for rows, _, _, column in blocks(seed):
        if column < 0:
            corners = body(rows)
            if corners is not None:
                corners[:, 1] = np.maximum(corners[:, 1], LOW)
                columns.setdefault(-1 - column, []).append(corners)
    solids = []
    for stack in columns.values():
        # From the top down: the head keeps its shape.
        for k in range(len(stack), 0, -join):
            solids.append(hull(np.concatenate(stack[max(0, k - join):k]), step))
    pos, tri = [], []
    first = 0
    for i, (p, t, _) in enumerate(solids):
        # A face that lies wholly in the rock beside it is not drawn.
        a, b, c = p[t[:, 0]], p[t[:, 1]], p[t[:, 2]]
        spots = np.stack([a, b, c, (a + b + c) / 3, (a + b) / 2, (b + c) / 2, (c + a) / 2], 1)
        hid = np.zeros(len(t), bool)
        for j, (_, _, planes) in enumerate(solids):
            if i != j:
                hid |= (spots @ planes[:, :3].T + planes[:, 3] < 0.02).all((1, 2))
        pos.append(p)
        tri.append(t[~hid] + first)
        first += len(p)
    pos, tri = np.concatenate(pos).astype(np.float32), np.concatenate(tri)
    return creased(pos, tri, 1)


def whole(field, dx):
    """One piece: whatever does not hang on the shaft falls away."""
    spots, _ = ndimage.label(field > 0)
    size = np.bincount(spots.ravel())
    size[0] = 0
    return np.where((field > 0) & (spots != size.argmax()), -0.5, field)


def gape(h):
    """Half the width of the crack: a hand at the foot, a door at the top."""
    return 0.5 + 0.35 * np.clip((h - 20) / 250, 0, 1)


def scar(y):
    """Over the ledge one half is gone, and the crack climbs the torn face: its z at each height."""
    rng = np.random.default_rng(11)
    at = np.cumsum(np.append(LEDGE - 12, rng.uniform(5, 14, 40)))
    return SCAR + np.interp(y, at, np.where(np.arange(41) % 2, 1, -1) * rng.uniform(0.2, 1.2, 41)) + jag(rng, y)


def depth(field, dx):
    """How deep each spot lies in the rock. The field itself is shallow wherever two blocks meet."""
    deep = ndimage.distance_transform_edt(np.pad(field > 0, 1))[1:-1, 1:-1, 1:-1] * dx - dx / 2
    return np.where(field > 0, ndimage.gaussian_filter(deep.astype(np.float32), 0.6), field)


def torn(field, c, y):
    """How far in the torn face stands beside the crack at each height, the farther of its two lips. No number: no open face."""
    out = np.full(len(y), np.nan)
    last = None
    for k in np.flatnonzero((y > LEDGE + 16) & (y < TOP - 8)):
        z = float(scar(y[k]))
        near = np.flatnonzero(np.abs(c - z) < float(gape(y[k])) + 0.9)
        first = [np.flatnonzero((field[:, k, j] > 0) & (c > -1.5)) for j in near]
        if any(len(f) == 0 for f in first):
            continue
        face = c[[f[0] for f in first]]
        x = min(face.max(), np.median(face) + 1.6)
        middle = int(round((z - c[0]) / (c[1] - c[0])))
        # Over the last block of the ledge only, and at no spot where a piece is gone.
        if (field[(c > x - 5) & (c < face.min() - DEEP), k, middle] > 0).any() or (last is not None and abs(x - last) > 3):
            continue
        out[k] = last = x
    return out


def parts(field, deep, c, y):
    x, h, z = c[:, None, None], y[None, :, None], c[None, None, :]
    split = x - seam(y)[None, :, None]
    shut = np.maximum(np.abs(split) - gape(h), deep - DEEP)
    face = torn(field, c, y)
    face = np.where(np.isnan(face), -99, face)[None, :, None]
    climb = np.maximum(np.abs(z - scar(y)[None, :, None]) - gape(h), x - face - DEEP + 0.2)
    cut = np.minimum(np.minimum(field, h - LOW), shut)
    return {"left": np.minimum(cut, -split), "right": np.minimum(np.minimum(cut, split), climb)}


def sliced(pos, nor, tri, at):
    """The mesh below and above a level cut. Its outside runs on over the cut without a line."""
    under = pos[tri][:, :, 1] < at
    count = under.sum(1)
    low, high, extra = [tri[count == 3]], [tri[count == 0]], [np.concatenate([pos, nor], 1)]
    first = len(pos)
    for one in (1, 2):
        mixed = tri[count == one]
        lone = (under[count == one] == (one == 1)).argmax(1)
        a, b, d = [mixed[np.arange(len(mixed)), (lone + k) % 3] for k in range(3)]
        new = []
        for other in (b, d):
            t = ((at - pos[a, 1]) / (pos[other, 1] - pos[a, 1]))[:, None]
            both = np.concatenate([pos[a] + (pos[other] - pos[a]) * t, nor[a] + (nor[other] - nor[a]) * t], 1)
            both[:, 1] = at
            extra.append(both.astype(np.float32))
            new.append(np.arange(first, first + len(mixed)))
            first += len(mixed)
        p, q = new
        tip, rest = np.stack([a, p, q], 1), np.concatenate([np.stack([p, b, d], 1), np.stack([p, d, q], 1)])
        (low if one == 1 else high).append(tip)
        (high if one == 1 else low).append(rest)
    every = np.concatenate(extra)
    out = []
    for part in (low, high):
        part = np.concatenate(part)
        used, back = np.unique(part, return_inverse=True)
        rows = every[used]
        out.append((rows[:, :3], rows[:, 3:] / np.maximum(np.linalg.norm(rows[:, 3:], axis=1, keepdims=True), 1e-6), back.reshape(-1, 3)))
    return out


def lid(field, c, y, at, up):
    """A closed end for a part that was cut level."""
    dx = c[1] - c[0]
    level = np.pad(field[:, int((at - y[0]) / dx)], 1, constant_values=-1)
    pos, tri = [], []
    for ring in measure.find_contours(level, 0.0):
        ring = measure.approximate_polygon(ring, 0.5)[:-1] * dx + c[0] - dx
        area = 0.5 * np.sum(ring[:, 0] * np.roll(ring[:, 1], -1) - ring[:, 1] * np.roll(ring[:, 0], -1))
        if len(ring) < 3 or abs(area) < 4 or level[tuple(np.round((ring.mean(0) - c[0]) / dx + 1).astype(int))] < 0:
            continue
        left = list(range(len(ring))) if area > 0 else list(range(len(ring)))[::-1]
        first = len(pos)
        pos.extend((x, at, z) for x, z in ring)
        while len(left) > 2:
            for k in range(len(left)):
                i, j, l = left[k - 1], left[k], left[(k + 1) % len(left)]
                a, b, d = ring[i], ring[j], ring[l]
                turn = lambda p, q, r: (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0])
                if turn(a, b, d) <= 1e-9:
                    continue
                if any(turn(a, b, ring[m]) >= 0 and turn(b, d, ring[m]) >= 0 and turn(d, a, ring[m]) >= 0 for m in left if m not in (i, j, l)):
                    continue
                break
            tri.append((first + i, first + j, first + l))
            left.pop(k)
    pos, tri = np.array(pos, np.float32), np.array(tri, np.uint32)
    return pos, np.tile(np.array([[0, 1.0 if up else -1.0, 0]], np.float32), (len(pos), 1)), tri[:, ::-1] if up else tri


def together(meshes):
    first, rows = 0, []
    for pos, nor, tri in meshes:
        rows.append((pos, nor, tri + first))
        first += len(pos)
    return [np.concatenate(k) for k in zip(*rows)]


def peek(field, path, scale=2):
    """Parallel views from the four sides, lit from one."""
    from PIL import Image
    light = np.array([0.5, 0.55, 0.66])
    light /= np.linalg.norm(light)
    pictures = []
    for a in (np.transpose(field, (2, 1, 0))[:, :, ::-1], np.transpose(field, (0, 1, 2)), np.transpose(field, (2, 1, 0))[::-1], field[::-1][:, :, ::-1]):
        s = a > 0
        any_ = s.any(0)
        hit = np.where(any_, s.argmax(0), a.shape[0]).astype(np.float32)
        dy, dz = np.gradient(ndimage.gaussian_filter(hit, 0.5))
        n = np.stack([np.ones_like(hit), dy, dz])
        n /= np.linalg.norm(n, axis=0)
        lit = np.clip(n[0] * light[2] + n[1] * light[1] + n[2] * light[0], 0, 1) * 210 + 30
        lit[~any_] = 150
        pictures.append(lit[::-1])
    Image.fromarray(np.concatenate(pictures, 1).astype(np.uint8)).save(path)


def skin(field, c, y, dx, most):
    """The surface of one part, closed on all sides."""
    pos, tri, _, _ = measure.marching_cubes(np.pad(field, 1, constant_values=-1), 0.0)
    pos = (pos * dx + np.array([c[0] - dx, y[0] - dx, c[0] - dx])).astype(np.float32)
    pos, tri = rock.fewer(pos, tri[:, ::-1].astype(np.int32), most)
    # A thin sheet or crumb that lost its body goes too.
    a, b, d = pos[tri[:, 0]], pos[tri[:, 1]], pos[tri[:, 2]]
    flat = np.cross(b - a, d - a)
    tri = tri[np.linalg.norm(flat, axis=1) > 1e-4]
    joined = sparse.coo_matrix((np.ones(2 * len(tri)), (tri[:, :2].T.ravel(), tri[:, 1:].T.ravel())), (len(pos), len(pos)))
    _, piece = csgraph.connected_components(joined, directed=False)
    tri = tri[piece[tri[:, 0]] == np.bincount(piece[tri[:, 0]]).argmax()]
    return pos, tri


@numba.njit
def _lit(tri, flat, size, first, order, least):
    out = np.zeros((len(tri), 3, 3), np.float32)
    for t in range(len(tri)):
        for k in range(3):
            v = tri[t, k]
            for i in range(first[v], first[v + 1]):
                o = order[i]
                if (flat[o] * flat[t]).sum() > least:
                    out[t, k] += (flat[o] * size[o]).astype(np.float32)
    return out


def creased(pos, tri, most=24):
    """Each corner takes the slope of the faces round it that lie nearly level with its own, so broken edges stay sharp."""
    a, b, d = pos[tri[:, 0]].astype(np.float64), pos[tri[:, 1]], pos[tri[:, 2]]
    flat = np.cross(b - a, d - a)
    size = np.linalg.norm(flat, axis=1)
    flat /= np.maximum(size[:, None], 1e-9)
    order = np.argsort(tri.ravel(), kind="stable")
    first = np.append(0, np.cumsum(np.bincount(tri.ravel(), minlength=len(pos))))
    corner = _lit(tri.astype(np.int64), flat, size, first, order // 3, np.cos(np.radians(most)))
    corner /= np.maximum(np.linalg.norm(corner, axis=2, keepdims=True), 1e-9)
    every = np.concatenate([pos[tri].reshape(-1, 3), np.round(corner.reshape(-1, 3), 2)], 1).astype(np.float32)
    rows, back = np.unique(every, axis=0, return_inverse=True)
    n = rows[:, 3:] / np.maximum(np.linalg.norm(rows[:, 3:], axis=1, keepdims=True), 1e-9)
    return rows[:, :3].copy(), n.astype(np.float32), back.reshape(-1, 3).astype(np.uint32)


def straight(line, most):
    """The line with only the points it needs to stay within `most` of where it was."""
    a, b = line[0], line[-1]
    way_ = (b - a) / max(np.linalg.norm(b - a), 1e-6)
    off = np.linalg.norm(np.cross(line - a, way_), axis=1)
    k = int(off.argmax())
    if len(line) < 3 or off[k] <= most:
        return np.stack([a, b])
    return np.concatenate([straight(line[:k + 1], most)[:-1], straight(line[k:], most)])


def crack(field, deep, c, y, dx):
    """What glows: a strip on the ground of the crack, up one side, over the ledge and down the other, and one up the torn face."""
    pos, nor, uv, tri = [], [], [], []
    def strip(line, side, out):
        line = straight(line, 0.12)
        first = len(pos)
        for (*_, h), p, s, o in zip(line, line, side(line), out(line)):
            half = s * 0.72 * float(gape(p[1]))
            pos.extend([p - half, p + half])
            nor.extend([o, o])
            # Counted down from the tip: 1 on the ground, 0 at the top. What runs up it reads it so.
            uv.extend([(0, 1 - p[1] / TOP), (1, 1 - p[1] / TOP)])
        for k in range(len(line) - 1):
            i = first + 2 * k
            tri.extend([(i, i + 2, i + 1), (i + 1, i + 2, i + 3)])
    # Between the halves: walk round the rock as the cut shows it.
    sheet = np.stack([deep[int(np.clip(round((seam(h) - c[0]) / dx), 0, len(c) - 1)), k] for k, h in enumerate(y)])
    sheet = np.minimum(sheet, y[:, None] + 0.4)
    walk = max(measure.find_contours(np.pad(sheet, 1, constant_values=-1), DEEP - 0.25), key=len)[:-1]
    walk = np.stack([np.zeros(len(walk)), y[0] + (walk[:, 0] - 1) * dx, c[0] + (walk[:, 1] - 1) * dx], 1)
    walk[:, 0] = seam(walk[:, 1])
    walk = np.roll(walk, -int(np.argmin(walk[:, 1] + np.abs(walk[:, 2]) * 0.01)), 0)
    walk = walk[walk[:, 1] > 0.05 + walk[:, 1].min()]
    walk = np.roll(walk, -int(np.argmax(np.abs(np.diff(walk[:, 2], append=walk[0, 2])))) - 1, 0)
    def off(line):
        d = np.gradient(line, axis=0)
        o = np.stack([np.zeros(len(d)), d[:, 2], -d[:, 1]], 1)
        o /= np.maximum(np.linalg.norm(o, axis=1, keepdims=True), 1e-6)
        away = (o[:, 2] * line[:, 2] + o[:, 1] * 8).sum()
        return o if away > 0 else -o
    strip(walk, lambda line: np.tile([1.0, 0, 0], (len(line), 1)), off)
    # Up the torn face: the first rock behind the open side.
    line = [(x + DEEP - 0.4, h, float(scar(h))) for x, h in zip(torn(field, c, y), y) if x == x]
    strip(np.array(line), lambda line: np.tile([0, 0, 1.0], (len(line), 1)), lambda line: np.tile([-1.0, 0, 0], (len(line), 1)))
    return np.array(pos, np.float32), np.array(nor, np.float32), np.array(uv, np.float32), np.array(tri, np.uint32)


def marks(path, field, tone, c, y, dx):
    """How the rock looks, in space: red how fresh the break, green where water comes down under a ledge, blue how
    deep in a hollow. All three models read it, so none has a colour of its own."""
    from PIL import Image
    x, h, z = c[:, None, None], y[None, :, None], c[None, None, :]
    rock_ = field > 0
    fresh = tone.copy()
    # Where the other half tore away: the ledge, the face over it and the inner side of the shard. Only what looks
    # that way is torn, the old outside round the corner stays old.
    slope = np.gradient(ndimage.gaussian_filter(field, 0.6 / dx), dx)
    steep = np.sqrt(sum(s * s for s in slope)) + 1e-6
    way_x, way_y = -slope[0] / steep, -slope[1] / steep
    to_left, to_right, to_sky = (np.clip((w - 0.45) / 0.3, 0, 1) for w in (-way_x, way_x, way_y))
    over = np.clip((h - 97) / 6, 0, 1)
    fresh = np.maximum(fresh, to_left * over * np.clip((2.6 - np.abs(x - 0.6)) / 0.8, 0, 1) * 0.95)
    fresh = np.maximum(fresh, to_right * np.clip((h - 116) / 5, 0, 1) * np.clip(2.6 - np.abs(x + 6.6), 0, 1) * 0.8)
    fresh = np.maximum(fresh, to_sky * over * np.clip((124 - h) / 5, 0, 1) * np.clip((1 - x) / 1.5, 0, 1) * np.clip((x + 8) / 1.5, 0, 1) * 0.9)
    lips = np.maximum(to_left, to_right)
    fresh = np.maximum(fresh, 0.75 * lips * np.clip(1.9 - np.abs(x - seam(y)[None, :, None]), 0, 1) * (h < 120))
    # Water gathers on what lies flat and runs over its rim.
    top = rock_ & ~np.roll(rock_, -1, 1)
    catch = np.clip(ndimage.gaussian_filter(top.astype(np.float32), (1.4 / dx, 1.0 / dx, 1.4 / dx)) * (1.0 / dx) * 2.6 * 1.4, 0, 1)
    drop = int(2.0 / dx)
    open_ = ndimage.maximum_filter(np.roll(~rock_, drop, 1).astype(np.uint8), (int(2.4 / dx), 1, int(2.4 / dx)))
    rim = ndimage.maximum_filter(np.where(top & (open_ > 0), catch, 0), (int(2.0 / dx), int(1.2 / dx), int(2.0 / dx)))
    near = np.abs(field) < 2.2
    wet = np.zeros_like(field)
    for k in range(len(y) - 2, -1, -1):
        wet[:, k] = np.maximum(rim[:, k], wet[:, k + 1] * np.exp(-dx / 11.0) * near[:, k])
    # Under the rim, not on the ledge.
    wet = ndimage.gaussian_filter(np.where(rim > 0.02, 0.5 * wet, wet), 0.6)
    sunk = np.clip((ndimage.gaussian_filter(rock_.astype(np.float32), 2.0 / dx) - 0.42) / 0.4, 0, 1)
    sheets = []
    at = [(MARK_AT[a] + (np.arange(MARK_N[a]) + 0.5) * MARK_M - (c[0], y[0], c[0])[a]) / dx for a in range(3)]
    grid = np.stack(np.meshgrid(*at, indexing="ij"))
    # A mark reaches a little into the air and the rock, so the coarser models find it too.
    for mark in (fresh, wet, sunk):
        solid = ndimage.gaussian_filter((np.abs(field) < 1.0).astype(np.float32), 1.2)
        wide = ndimage.gaussian_filter(np.where(np.abs(field) < 1.0, mark, 0).astype(np.float32), 1.2) / np.maximum(solid, 1e-3)
        blend = np.where(solid > 0.02, wide, mark)
        sheets.append(ndimage.map_coordinates(blend, grid, order=1, mode="nearest"))
    grey = (np.clip(np.stack(sheets, -1), 0, 1) * 255 + 0.5).astype(np.uint8)
    # Slices of depth, 23 in a row and two rows, the foot of the rock up: the shader counts from there.
    n = MARK_N
    sheet = grey.transpose(2, 1, 0, 3).reshape(2, 23, n[1], n[0], 3).transpose(0, 2, 1, 3, 4).reshape(2 * n[1], 23 * n[0], 3)
    Image.fromarray(sheet).save(path, "WEBP", lossless=True, method=5)
    note = Path(str(path) + ".import")
    if not note.exists():
        note.write_text(MARK_IMPORT)
    print("marks: fresh %.2f, wet %.2f, sunk %.2f on the surface" % tuple(float(m[np.abs(field) < dx].mean()) for m in (fresh, wet, sunk)), path.stat().st_size // 1000, "kB")


def plates():
    """Flat broken stone in the ground round the foot, a hand high at most, thinner the farther out."""
    rng = np.random.default_rng(5)
    pos, tri, first = [], [], 0
    laid = []
    for k in range(316):
        far = (PLATES - 15.2) * rng.random() ** 1.7
        a = np.radians(262 + rng.normal(0, 38 + far))
        if k >= 230:
            # All round, close to the rock, so it does not stand on a line.
            far, a = 1.6 * rng.random() ** 2 - 0.9, rng.uniform(0, 2 * np.pi)
        wide = max(0.25, rng.uniform(0.5, 2.1) * (1 - 0.8 * far / (PLATES - 15.2)))
        if k % 3 == 0:
            wide = rng.uniform(0.16, 0.4)
        r = 15.2 + wide + far
        x, z = r * np.sin(a), r * np.cos(a)
        if r + wide > PLATES or any(np.hypot(x - p, z - q) < (wide + w) * 0.8 for p, q, w in laid):
            continue
        laid.append((x, z, wide))
        ways = np.sort(rng.uniform(0, 2 * np.pi, rng.integers(5, 8)))
        long, spin = rng.uniform(0.5, 1.0), rng.uniform(0, np.pi)
        ring = np.stack([np.cos(ways) * wide, np.sin(ways) * wide * long], 1) @ np.array([[np.cos(spin), -np.sin(spin)], [np.sin(spin), np.cos(spin)]])
        # Up to the walls and not into them.
        while min(max((px + x) * np.sin(np.radians(w)) + (pz + z) * np.cos(np.radians(w)) - d for w, d in WALLS) for px, pz in ring * 1.1) < 0:
            r += 0.05
            x, z = r * np.sin(a), r * np.cos(a)
        laid[-1] = (x, z, wide)
        high = min(0.19, rng.uniform(0.05, 0.19))
        # It lies a little askew, so one edge goes under the moss.
        tilt = rng.normal(0, 0.05, 2)
        ground = BOWL * r * r
        top = ground + high - np.abs(ring @ tilt).max() + ring @ tilt
        n = len(ring)
        shell = np.concatenate([np.c_[ring[:, 0] + x, top, ring[:, 1] + z], np.c_[ring[:, 0] * 1.1 + x, np.full(n, ground - 0.35), ring[:, 1] * 1.1 + z]])
        p, t, _ = hull_of(shell)
        pos.append(p)
        tri.append(t + first)
        first += len(p)
    pos = np.concatenate(pos).astype(np.float32)
    return creased(pos, np.concatenate(tri), 1)


# The colour tells the shader whose pivot a point is measured from: 0 the axis, 0.5 the left half, 1 the right.
PART = {"landmark_spire_left": 0.5, "landmark_spire_right": 1.0}


def read(path):
    blob = Path(path).read_bytes()
    n = struct.unpack("<I", blob[12:16])[0]
    return json.loads(blob[20:20 + n]), blob[28 + n:]


def surface(head, blob, pos, nor, uv, tri, colour):
    """Puts one surface at the end of the file and gives the row that names it."""
    def add(data, kind, target):
        blob.extend(b"\0" * (-len(blob) % 4))
        head["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": data.nbytes, "target": target})
        row = {"bufferView": len(head["bufferViews"]) - 1, "componentType": 5125 if target == 34963 else 5126, "count": data.size if kind == "SCALAR" else len(data), "type": kind}
        if kind == "VEC3":
            row.update(min=data.min(0).tolist(), max=data.max(0).tolist())
        head["accessors"].append(row)
        blob.extend(data.tobytes())
        return len(head["accessors"]) - 1
    at = {"POSITION": add(pos, "VEC3", 34962), "NORMAL": add(nor, "VEC3", 34962)}
    if uv is not None:
        at["TEXCOORD_0"] = add(uv, "VEC2", 34962)
    at["COLOR_0"] = add(colour, "VEC4", 34962)
    return {"attributes": at, "indices": add(tri.astype(np.uint32).ravel(), "SCALAR", 34963)}


def write(path, head, blob, given):
    """`path` again with other meshes in its nodes. Nodes, materials and the collision mesh stay as they are."""
    blob = bytearray(blob)
    slots = {m["name"]: i for i, m in enumerate(head["materials"])}
    # The crack is dark until something runs up it.
    for m in head["materials"]:
        if m["name"] == "strike_glass":
            m.pop("emissiveFactor", None)
    for node in head["nodes"]:
        if node.get("name") not in given:
            continue
        slot, pos, nor, tri, uv = given[node["name"]]
        pos = pos - np.array(node.get("translation", (0, 0, 0)), np.float32)
        colour = np.full((len(pos), 4), (PART.get(node["name"], 0.0), 0.0, 0.0, 1.0) if slot == "elastomer" else (0.06, 0.05, 0.10, 1.0), np.float32)
        head["meshes"][node["mesh"]]["primitives"] = [{**surface(head, blob, pos, nor, uv, tri, colour), "material": slots[slot]}]
    pack(path, head, blob)


def pack(path, head, blob):
    """Writes the file with only what is still used in it."""
    used = [a for m in head["meshes"] for p in m["primitives"] for a in [*p["attributes"].values(), p["indices"]]]
    access, views, out = [], [], bytearray()
    new = {}
    for i in used:
        if i in new:
            continue
        row = dict(head["accessors"][i])
        view = dict(head["bufferViews"][row["bufferView"]])
        start = view.get("byteOffset", 0)
        out.extend(b"\0" * (-len(out) % 4))
        data = blob[start:start + view["byteLength"]]
        view["byteOffset"] = len(out)
        out.extend(data)
        row["bufferView"] = len(views)
        views.append(view)
        new[i] = len(access)
        access.append(row)
    for m in head["meshes"]:
        for p in m["primitives"]:
            p["attributes"] = {k: new[v] for k, v in p["attributes"].items()}
            p["indices"] = new[p["indices"]]
    out.extend(b"\0" * (-len(out) % 4))
    head.update(accessors=access, bufferViews=views, buffers=[{"byteLength": len(out)}])
    text = json.dumps(head, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    body = struct.pack("<II", len(text), 0x4E4F534A) + text + struct.pack("<II", len(out), 0x004E4942) + bytes(out)
    Path(path).write_bytes(struct.pack("<4sII", b"glTF", 2, 12 + len(body)) + body)


def make(out, dx=0.4):
    field, c, y, tone = carve(dx)
    field = whole(field, dx)
    deep = depth(field, dx)
    marks(MARKS, field, tone, c, y, dx)
    given = {}
    low = []
    for name, part in parts(field, deep, c, y).items():
        # Crumbs that the cut left hanging fall away.
        spots, _ = ndimage.label(part > 0)
        size = np.bincount(spots.ravel())
        size[0] = 0
        part = np.where((part > 0) & (spots != size.argmax()), -0.5, part)
        under, over = sliced(*creased(*skin(part, c, y, dx, FACES[name])), CUT)
        low += [under, lid(part, c, y, CUT, True)]
        given["landmark_spire_" + name] = ("elastomer", *together([over, lid(part, c, y, CUT, False)]), None)
    given["landmark_spire_foot"] = ("elastomer", *together(low), None)
    for name, (_, pos, nor, tri, _) in given.items():
        print(name, len(tri), "triangles", len(pos), "points", pos.min(0).round(1), pos.max(0).round(1))
    pos, nor, uv, tri = crack(field, deep, c, y, dx)
    given["landmark_spire_crack"] = ("strike_glass", pos, nor, tri, uv)
    write(out / "landmark_spire.glb", *read(out / "landmark_spire.glb"), given)
    flat = plates()
    print("flat stone", len(flat[2]), "triangles", len(flat[0]), "points")
    write(out / "landmark_spire_detail1.glb", *read(out / "landmark_spire_detail1.glb"), {"landmark_spire_detail1": ("elastomer", *flat, None)})
    points = np.concatenate([g[1] for g in given.values() if g[0] == "elastomer"])
    low = points[(points[:, 1] > 0.8) & (points[:, 1] < LOWER)]
    print("outside the walls: %.2f m, above: %.2f m from the axis" % (max((low[:, 0] * np.sin(np.radians(a)) + low[:, 2] * np.cos(np.radians(a)) - d).max() for a, d in WALLS), np.hypot(points[:, 0], points[:, 2])[points[:, 1] > LOWER].max()))
    for name, join, step in COARSE:
        pos, nor, tri = coarse(SEED, join, step)
        write(out / ("landmark_spire_%s.glb" % name), *read(out / ("landmark_spire_%s.glb" % name)), {"landmark_spire_" + name: ("elastomer", pos, nor, tri, None)})
        print(name, len(tri), "triangles", len(pos), "points")
    return field


def outline(path, step=10.0, ways=12):
    """Every `step` metres: distance from the axis to the outermost rock, all round (0 = +z, 90 = +x). A dash: no rock."""
    head, blob = read(path)
    faces = []
    for node in head["nodes"]:
        if node.get("name") in ("landmark_spire_foot", "landmark_spire_left", "landmark_spire_right"):
            for row in head["meshes"][node["mesh"]]["primitives"]:
                at = [head["accessors"][row[k] if k == "indices" else row["attributes"][k]] for k in ("POSITION", "indices")]
                pos, tri = [np.frombuffer(blob, kind, a["count"] * wide, head["bufferViews"][a["bufferView"]]["byteOffset"]) for a, kind, wide in zip(at, ("<f4", "<u4"), (3, 1))]
                if head["materials"][row["material"]]["name"] == "elastomer":
                    faces.append((pos.reshape(-1, 3) + np.array(node.get("translation", (0, 0, 0))))[tri].reshape(-1, 3, 3))
    faces = np.concatenate(faces)
    print("height  least  most | " + " ".join("%5d" % (360 * k // ways) for k in range(ways)))
    for h in np.arange(step / 2, TOP, step):
        # Where the faces cross this height, as short lines seen from above.
        side = faces[:, :, 1] - h
        ends = []
        for i in range(3):
            j = (i + 1) % 3
            cross = side[:, i] * side[:, j] < 0
            t = np.where(cross, side[:, i] / np.where(cross, side[:, i] - side[:, j], 1), np.nan)[:, None]
            ends.append(faces[:, i] + (faces[:, j] - faces[:, i]) * t)
        ends = np.stack(ends, 1)
        has = ~np.isnan(ends[:, :, 0])
        lines = ends[has.sum(1) == 2][has[has.sum(1) == 2]].reshape(-1, 2, 3)[:, :, [0, 2]]
        a, d = lines[:, 0], lines[:, 1] - lines[:, 0]
        far = []
        for k in range(ways * 6):
            way = np.radians(360 * k / (ways * 6))
            u = np.array([np.sin(way), np.cos(way)])
            det = u[0] * d[:, 1] - u[1] * d[:, 0]
            det = np.where(np.abs(det) < 1e-9, np.nan, det)
            r, t = (a[:, 0] * d[:, 1] - a[:, 1] * d[:, 0]) / det, (a[:, 0] * u[1] - a[:, 1] * u[0]) / det
            r = r[(t >= 0) & (t <= 1) & (r > 0)]
            far.append(r.max() if len(r) else np.nan)
        far = np.array(far)
        print("%6d %6.1f %5.1f | %s" % (h, 0 if np.isnan(far).any() else far.min(), np.nanmax(far), " ".join("    -" if np.isnan(v) else "%5.1f" % v for v in far[::6])))


if __name__ == "__main__":
    dx = float(sys.argv[2]) if len(sys.argv) > 2 else 0.4
    if sys.argv[1] == "make":
        field = make(Path(sys.argv[3]) if len(sys.argv) > 3 else OUT, dx)
    elif sys.argv[1] == "outline":
        outline(OUT / "landmark_spire.glb")
    else:
        field = whole(carve(dx, int(sys.argv[3]) if len(sys.argv) > 3 else SEED)[0], dx)
        peek(field, sys.argv[1])
