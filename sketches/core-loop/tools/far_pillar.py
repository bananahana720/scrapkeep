"""World 3's granite pillars, carved out of solid blocks.

Two sets of upright joints split a block into columns, whole columns break off along them, soft beds weather back
under hard ones and rubble piles up round the foot. The far pillars also keep the solid as a small volume of
distances, where the shader finds slopes, hollows and shade.

    python tools/far_pillar.py [kind ...] [--quick]               the far pillars in assets/far/pillars
    python tools/far_pillar.py tower --scale 0.3 --out DIR        the same stone at 0.3 of its size, for the near rock
    python tools/far_pillar.py tower --set seed=9 wide=20,26 high=150 crown=0.05 --out DIR --name deck_a

All lengths are metres before --scale. y 0 is where the cloud lies, the foot reaches to y -70, the head to `high`.
  wide    half width and half depth at the head    high    height of the head
  crown   0 flat to 0.5 ragged: how unequal the columns' tops are
  broken  0 whole to 0.5: how much of the outer columns has fallen, which makes steps and buttresses
  joint   least and most width of a column         step    how far lower buttresses reach out from the wall
  split   0 to 1: a gap down through the middle    lean    metres it leans sideways to the top   seed  another stone
Kinds as they are, width by depth by height: tower 60x46x268, blade 92x30x236, table 104x80x172, needle 34x28x300,
twins 88x40x250, steps 90x60x214, stub 64x54x118, wall 124x38x188. A block is 153 m wide, 410 m high at most.
Levels 0, 1 and 2 have 5000, 1600 and 400 triangles (--faces to choose). They are carved on a grid of 0.8 m, so at
--scale 0.3 a body 18 m wide has edges true to 0.25 m. That holds from about 25 m on. Closer than that 5000 triangles look
soft: take the shape, cut it in parts with more faces and leave cracks to the surface shader (highdraft_surface.gdshaderinc).
Needs numpy, scipy, numba, scikit-image, pillow and fast-simplification 0.1.12.
"""

import argparse
from pathlib import Path

import numba
import numpy as np
from PIL import Image
from scipy import ndimage

import fast_simplification
from skimage import measure

from far_import import settings
from far_land import write_glb

HERE = Path(__file__).resolve().parent.parent
OUT = HERE / "assets" / "far" / "pillars"
VOXEL = 1.6      # metres between two samples of the kept volume
SIDE = 96        # samples across, so a pillar may be 150 m wide
TALL = 256       # samples up, 410 m
FOOT = -70.0     # where the volume starts, 0 is the mean top of the cloud
REACH = 8.0      # metres of distance the volume keeps on either side of the surface
LEVELS = (5000, 1600, 400)

# half width and half depth at the head, height over the cloud, how unlike each other the columns' tops are,
# how much of the skirt has broken away, joint spacing, how far the lower beds step out.
KINDS = {
    "tower": {"seed": 3, "wide": (30, 23), "high": 268, "crown": 0.16, "broken": 0.30, "joint": (9, 17), "step": 13},
    "blade": {"seed": 11, "wide": (46, 15), "high": 236, "crown": 0.26, "broken": 0.42, "joint": (8, 15), "step": 10},
    "table": {"seed": 23, "wide": (52, 40), "high": 172, "crown": 0.06, "broken": 0.24, "joint": (12, 24), "step": 13},
    "needle": {"seed": 31, "wide": (17, 14), "high": 300, "crown": 0.20, "broken": 0.34, "joint": (7, 12), "step": 14},
    "twins": {"seed": 43, "wide": (44, 20), "high": 250, "crown": 0.20, "broken": 0.34, "joint": (9, 16), "step": 11, "split": 0.62},
    "steps": {"seed": 57, "wide": (45, 30), "high": 214, "crown": 0.52, "broken": 0.40, "joint": (10, 19), "step": 9},
    "stub": {"seed": 67, "wide": (32, 27), "high": 118, "crown": 0.24, "broken": 0.42, "joint": (9, 18), "step": 16},
    "wall": {"seed": 79, "wide": (62, 19), "high": 188, "crown": 0.30, "broken": 0.36, "joint": (11, 21), "step": 10},
}


@numba.njit(parallel=True, cache=True)
def _noise(table, xs, ys, zs, ax, ay, az, out):
    n = table.shape[0]
    for i in numba.prange(xs.size):
        for j in range(ys.size):
            for k in range(zs.size):
                p, q, r = xs[i] / ax + 211.0, ys[j] / ay + 211.0, zs[k] / az + 211.0
                a, b, c = int(p), int(q), int(r)
                u, v, w = p - a, q - b, r - c
                u, v, w = u * u * (3 - 2 * u), v * v * (3 - 2 * v), w * w * (3 - 2 * w)
                e, f, g = (a + 1) % n, (b + 1) % n, (c + 1) % n
                a, b, c = a % n, b % n, c % n
                low = (table[a, b, c] * (1 - u) + table[e, b, c] * u) * (1 - v) + (table[a, f, c] * (1 - u) + table[e, f, c] * u) * v
                top = (table[a, b, g] * (1 - u) + table[e, b, g] * u) * (1 - v) + (table[a, f, g] * (1 - u) + table[e, f, g] * u) * v
                out[i, j, k] = low * (1 - w) + top * w


def noise(seed, xs, ys, zs, across, up):
    """Smooth random values from 0 to 1 over the whole block, lumps `across` metres wide and `up` high."""
    out = np.zeros((xs.size, ys.size, zs.size), np.float32)
    _noise(np.random.default_rng(seed).random((48, 48, 48)).astype(np.float32), xs, ys, zs, across, up, across, out)
    return out


def joints(rng, reach, spacing):
    at, out = -reach - rng.uniform(0, spacing[0]), []
    while at < reach + spacing[1]:
        out.append(at)
        at += rng.uniform(*spacing)
    return np.array(out)


def beds(rng, low, high):
    """Heights where beds change and how hard each one is. Soft and hard ones take turns."""
    at, rows, hard = low, [], True
    while at < high:
        thick = rng.uniform(13, 42) if hard else rng.uniform(2.0, 6.5)
        rows.append((at, at + thick, rng.uniform(0.72, 1.0) if hard else rng.uniform(0.0, 0.45)))
        at += thick
        hard = not hard
    return rows


def carve(spec, dx):
    seed = spec["seed"]
    rng = np.random.default_rng(seed)
    half = SIDE * VOXEL / 2
    c = np.arange(-half + dx / 2, half, dx, dtype=np.float32)
    y = np.arange(FOOT + dx / 2, FOOT + TALL * VOXEL, dx, dtype=np.float32)
    x, z = np.meshgrid(c, c, indexing="ij")
    flat = np.zeros(1, np.float32)
    lean = spec.get("lean", 0.0)
    def lie(k, across):
        return noise(seed + k, c, flat, c, across, 1.0)[:, 0]
    a, b = spec["wide"]
    top = spec["high"]

    # Two sets of joints. They wander, they do not meet square, and each slice breaks across at its own places.
    u = x + 5.0 * (lie(1, 34) - 0.5) + z * np.tan(np.radians(rng.uniform(-12, 12)))
    v = z + 5.0 * (lie(2, 29) - 0.5) - x * np.tan(np.radians(rng.uniform(-14, 14)))
    ju = joints(rng, half * 1.3, spec["joint"])
    cu = np.clip(np.searchsorted(ju, u) - 1, 0, len(ju) - 2)
    cv = np.zeros_like(cu)
    to_u = np.minimum(np.abs(u - ju[cu]), np.abs(ju[cu + 1] - u))
    to_v = np.zeros_like(to_u)
    middle_v = np.zeros((len(ju), 64))
    most = 0
    for i in range(len(ju) - 1):
        jv = joints(rng, half * 1.3, (spec["joint"][0] * 0.9, spec["joint"][1] * 1.2))
        at = np.clip(np.searchsorted(jv, v) - 1, 0, len(jv) - 2)
        here = cu == i
        cv[here] = at[here]
        to_v[here] = np.minimum(np.abs(v - jv[at]), np.abs(jv[at + 1] - v))[here]
        middle_v[i, :len(jv) - 1] = (jv[:-1] + jv[1:]) / 2
        middle_v[i, len(jv) - 1:] = 999
        most = max(most, len(jv))
    gu = np.repeat(((ju[:-1] + ju[1:]) / 2)[:, None], most, 1)
    gv = middle_v[:len(ju) - 1, :most]

    # Each column keeps its own height. The outer ones have lost more, mostly down to a change of beds.
    rows = beds(rng, FOOT, top + 60)
    edges = np.array([r[0] for r in rows])
    out_from = (np.abs(gu / a) ** 2.3 + np.abs(gv / b) ** 2.3) ** (1 / 2.3) + rng.uniform(-0.14, 0.14, gu.shape)
    # Bays and noses, so the plan is no box.
    out_from *= 1 + 0.5 * (ndimage.map_coordinates(lie(12, 48), [np.clip((gu + half) / dx, 0, len(c) - 1), np.clip((gv + half) / dx, 0, len(c) - 1)], order=1) - 0.5)
    high = top * (1 - spec["crown"] * np.clip(out_from, 0, 1.2) ** 1.6 * rng.uniform(0.25, 1.0, gu.shape))
    if "split" in spec:
        gap = np.abs(gu - a * 0.12) < spec["joint"][1] * 0.55
        high = np.where((gu > 0) & ~gap, high * 0.86, high)
        high = np.where(gap, top * (1 - spec["split"]) + rng.uniform(-14, 14, gu.shape), high)
    skirt = (out_from > 0.68) & (rng.random(gu.shape) < spec["broken"] * 1.4)
    high = np.where(skirt, top * rng.uniform(0.22, 0.86, gu.shape), high)
    beyond = np.clip((out_from - 1.0) * min(a, b), 0, None)
    high = np.where(out_from > 1.0, top * np.clip(0.62 - beyond / (2.2 * spec["step"]) + rng.uniform(-0.34, 0.16, gu.shape), -1, 0.8), high)
    # No column so far out that the block's own side would cut it.
    high = np.where(np.maximum(np.abs(gu), np.abs(gv)) > half - 17, FOOT, high)
    snapped = edges[np.clip(np.searchsorted(edges, high) - 1, 0, None)]
    high = np.where(rng.random(gu.shape) < 0.7, snapped, high) - rng.uniform(0, 5, gu.shape)
    column = high[cu, cv]
    # Here and there a block has dropped out of a wall and left a roof.
    fallen = {}
    for _ in range(26):
        s = rng.integers(1, len(rows))
        fallen.setdefault(s, []).append((rng.integers(0, gu.shape[0]), rng.integers(0, most)))

    # Storey by storey: what still stands, and how far each block stands out or sits back.
    field = np.zeros((len(c), len(y), len(c)), np.float32)
    soft = np.zeros(len(y), np.float32)
    storey = np.clip(np.searchsorted(edges, y) - 1, 0, None)
    reach = int(round(3.4 / dx))
    thin = np.hypot(*np.mgrid[-reach:reach + 1, -reach:reach + 1]) <= reach
    kept, last, push, now = None, None, None, -1
    for k, at in enumerate(y):
        s = storey[k]
        low, up, hard = rows[s]
        soft[k] = 1 - hard
        if s != now:
            now = s
            push = rng.normal(0, 1.5, gu.shape)[cu, cv].astype(np.float32)
            gone = np.zeros_like(column, bool)
            for i, j in fallen.get(s, []):
                gone |= (cu == i) & (cv == j)
        solid = (column > at) & ~gone
        key = (int(solid.sum()), s)
        if key != last:
            solid = ndimage.binary_opening(solid, thin)
            kept = ((ndimage.distance_transform_edt(solid) - ndimage.distance_transform_edt(~solid)) * dx).astype(np.float32)
            last = key
        field[:, k] = kept + push
    field = np.minimum(field, column[:, None, :] - y[None, :, None])

    # Joints that water found are open clefts, some deep enough to look through the rim.
    deep = (rng.random(len(ju)) ** 2 * 0.95 * b)[cu]
    wide = rng.uniform(0.5, 2.4, len(ju))[cu]
    ragged = noise(seed + 3, c, y, c, 26, 60)
    slot = np.maximum(to_u[:, None, :] - wide[:, None, :] * (0.4 + 1.5 * ragged), field - deep[:, None, :] * 1.5 * ragged)
    field = np.minimum(field, slot)
    slot = np.maximum(to_v[:, None, :] - 1.7 * ragged, field - 0.55 * b * (ragged - 0.32))
    field = np.minimum(field, slot)
    del slot
    # The heart of the block holds it together.
    heart = 0.66 - (np.abs(x / a) ** 2.3 + np.abs(z / b) ** 2.3) ** (1 / 2.3) + 0.3 * (lie(11, 19) - 0.5)
    if "split" in spec:
        heart = np.minimum(heart, np.abs(x - a * 0.12) / a - 0.10)
    field = np.maximum(field, np.minimum((heart * b)[:, None, :], (column - 8)[:, None, :] - y[None, :, None]))

    # Weather. Soft beds sit back, here a hand and there a cave, walls bulge, and a foot wears thin.
    back = noise(seed + 4, c, y, c, 21, 80)
    field -= soft[None, :, None] * (0.6 + 9.0 * np.clip(back - 0.35, 0, 1) ** 1.4)
    field += 8.0 * (noise(seed + 5, c, y, c, 37, 58) - 0.5)
    field += 2.6 * (noise(seed + 6, c, y, c, 10, 15) - 0.5)
    field += 1.5 * (noise(seed + 7, c, y, c, 4.2, 5.0) - 0.5)
    # Walls lean back: the foot stands wider than the head.
    field -= (11.0 * (np.clip(y, 0, None) / top - 0.45))[None, :, None] * min(1.0, b / 24)
    field = 0.6 * field + 0.4 * ndimage.gaussian_filter(field, 2.0 / dx)
    # Turf and soil round the heads off.
    head = np.clip(1 - (column[:, None, :] - y[None, :, None]) / 9, 0, 1) * 0.7
    field += head * (ndimage.gaussian_filter(field, (3.4 / dx, 2.0 / dx, 3.4 / dx)) - field)
    del head

    # Rubble lies at its own slope, highest under the walls that lost most, and is gone before the block ends.
    foot = ndimage.distance_transform_edt(ndimage.gaussian_filter((column > 12).astype(np.float32), 5 / dx) < 0.4) * dx
    round_m = np.sqrt(x * x + z * z)
    heap = 6 + 40 * lie(8, 36) - 0.85 * foot + 11 * (lie(9, 8.0) - 0.5) + 5 * (lie(10, 3.1) - 0.5) - 1.6 * np.clip(round_m - 46, 0, None)
    field = np.maximum(field, (heap[:, None, :] - y[None, :, None]) * 0.72)
    field = np.minimum(field, (half - 1.5 - np.maximum(np.abs(x), np.abs(z)))[:, None, :])
    field = np.minimum(field, (y[-1] - 2 - y)[None, :, None])
    if lean:
        for k, at in enumerate(y):
            field[:, k] = ndimage.shift(field[:, k], (lean * max(at, 0) / top / dx, 0), order=1, mode="nearest")
    return field.astype(np.float32), c, y


def largest(field, dx):
    """Slivers and loose crumbs fall away, and so does whatever nothing below holds up."""
    core = ndimage.binary_opening(field > 0, np.ones((3, 3, 3), bool), iterations=max(1, int(1.6 / dx)))
    spots, _ = ndimage.label(core)
    size = np.bincount(spots.ravel())
    size[0] = 0
    near = ndimage.binary_dilation(spots == size.argmax(), iterations=max(2, int(2.4 / dx)))
    kept = (field > 0) & near
    for k in range(1, field.shape[1]):
        kept[:, k] &= ndimage.binary_dilation(kept[:, k - 1], iterations=2)
    return np.where((field > 0) & ~kept, -0.8, field)


def skin(field, c, y, dx):
    # The foot stays open: it is always under the cloud.
    pos, tri, _, _ = measure.marching_cubes(np.pad(field, ((1, 1), (0, 0), (1, 1)), constant_values=-1), 0.0)
    pos = pos * dx + np.array([c[0] - dx, y[0], c[0] - dx])
    return pos.astype(np.float32), tri[:, ::-1].astype(np.int32)


def fewer(pos, tri, most):
    """In steps: one long run would stop early or tear the ledges."""
    while len(tri) > most:
        before = len(tri)
        pos, tri = fast_simplification.simplify(pos.astype(np.float32), tri.astype(np.int32), target_count=max(most, before // 3), agg=5)
        if most < len(tri) > 0.98 * before:
            pos, tri = fast_simplification.simplify(pos, tri, target_count=most, agg=8)
            break
    return pos, tri


def slopes(field, pos, c, y, dx, blur):
    soft = ndimage.gaussian_filter(field, blur / dx)
    at = [(pos[:, 0] - c[0]) / dx, (pos[:, 1] - y[0]) / dx, (pos[:, 2] - c[0]) / dx]
    n = -np.stack([ndimage.map_coordinates(g, at, order=1, mode="nearest") for g in np.gradient(soft, dx)], 1)
    return (n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-6)).astype(np.float32)


def volume(path, field, dx):
    """The kept distances as one grey picture, 16 by 16 layers of height."""
    keep = ndimage.zoom(ndimage.gaussian_filter(field, 0.35 * VOXEL / dx), (SIDE / field.shape[0], TALL / field.shape[1], SIDE / field.shape[2]), order=1, grid_mode=True, mode="nearest")
    grey = (np.clip(keep / (2 * REACH) + 0.5, 0, 1) * 255 + 0.5).astype(np.uint8)
    sheet = grey.transpose(1, 2, 0).reshape(16, 16, SIDE, SIDE).transpose(0, 2, 1, 3).reshape(16 * SIDE, 16 * SIDE)
    Image.fromarray(sheet).save(path, "WEBP", quality=88, method=5)
    settings(path, "raw")
    return path.stat().st_size


def pad(at, wide, rng, sides):
    """One flat layer of needles: a shallow cap with a torn rim, dark underneath."""
    turn = rng.uniform(0, 2 * np.pi)
    a = turn + 2 * np.pi * np.arange(sides) / sides
    r = wide * np.where(np.arange(sides) % 2 == 0, rng.uniform(0.8, 1.15, sides), rng.uniform(0.5, 0.78, sides))
    rim = np.stack([np.cos(a) * r, rng.uniform(-0.12, 0.06, sides) * wide, np.sin(a) * r], 1)
    pos = np.vstack([[0, 0.34 * wide, 0], rim, [0, -0.10 * wide, 0]]) + at
    nor = np.vstack([[0, 1, 0], rim / wide * 0.75 + [0, 0.55, 0], [0, -1, 0]])
    here, after = 1 + np.arange(sides), 1 + (np.arange(sides) + 1) % sides
    tri = np.vstack([np.stack([after, here, 0 * here], 1), np.stack([here, after, 0 * here + sides + 1], 1)])
    return pos, nor / np.linalg.norm(nor, axis=1, keepdims=True), tri, np.ones(len(pos))


def tuft(wide, high, rng, sides):
    """A bush, or a tree too far off to show its trunk: a rough cone that stands on the ground."""
    pos, nor, tri, leaf = pad(np.zeros(3), wide, rng, sides)
    pos[0, 1], pos[1:, 1] = high, -0.3 * wide
    return pos[:-1], nor[:-1], tri[:sides], leaf[:-1]


def rod(a, b, thick, thin):
    turn = 2 * np.pi * np.arange(3) / 3
    ring = np.stack([np.cos(turn), 0 * turn, np.sin(turn)], 1)
    pos = np.vstack([a + ring * thick, b + ring * thin])
    tri = np.array([[i, (i + 1) % 3, 3 + i] for i in range(3)] + [[(i + 1) % 3, 3 + (i + 1) % 3, 3 + i] for i in range(3)])
    return pos, np.vstack([ring, ring]), tri[:, ::-1], np.zeros(6)


def pine(rng, tall, level):
    """A cliff pine: a bare bent trunk under a few flat pads. The shader leans it with the wind."""
    if level == 2:
        # So far out only a dark tuft shows. It sits on the ground, or it would seem to fly.
        return [tuft(0.42 * tall, 0.85 * tall, rng, 4)]
    knee = np.array([rng.uniform(-0.10, 0.10), 0.42, rng.uniform(-0.10, 0.10)]) * tall
    out = []
    if level == 0:
        head = np.array([rng.uniform(-0.06, 0.06), 0.86, rng.uniform(-0.06, 0.06)]) * tall
        out = [rod(np.array([0, -0.12 * tall, 0]), knee, 0.045 * tall, 0.035 * tall), rod(knee, head, 0.035 * tall, 0.012 * tall)]
        for high, wide in ((0.52, 0.30), (0.71, 0.34), (0.90, 0.24)):
            a = rng.uniform(0, 2 * np.pi)
            out.append(pad(np.array([np.cos(a) * 0.14, high, np.sin(a) * 0.14]) * tall, wide * tall, rng, 6))
        return out
    return [rod(np.array([0, -0.12 * tall, 0]), knee * [1, 1.8, 1], 0.045 * tall, 0.02 * tall),
            pad(np.array([0.05 * tall, 0.55 * tall, 0]), 0.36 * tall, rng, 5), pad(np.array([-0.04 * tall, 0.84 * tall, 0]), 0.27 * tall, rng, 4)]


def grove(field, c, y, dx, seed, high):
    """Where trees hold: on heads and ledges, thickest up there, none where the cloud lies. x, y, z and size."""
    rng = np.random.default_rng(seed + 500)
    solid = field > 0
    top = solid[:, :-1] & ~solid[:, 1:]
    i, k, j = np.nonzero(top)
    at = np.stack([c[i], y[k] + field[i, k, j], c[j]], 1)
    n = np.stack([ndimage.gaussian_filter(field, 1.2 / dx)[np.clip(i + a, 0, len(c) - 1), np.clip(k + b, 0, len(y) - 1), np.clip(j + d, 0, len(c) - 1)] for a, b, d in
                  ((2, 0, 0), (-2, 0, 0), (0, 2, 0), (0, -2, 0), (0, 0, 2), (0, 0, -2))], 1)
    way = np.stack([n[:, 1] - n[:, 0], n[:, 3] - n[:, 2], n[:, 5] - n[:, 4]], 1)
    flat = way[:, 1] / np.maximum(np.linalg.norm(way, axis=1), 1e-6)
    holds = (flat > 0.72) & (at[:, 1] > 16)
    at = at[holds]
    chance = (0.25 + (at[:, 1] / high) ** 2) * (0.3 + noise(seed + 20, c, y, c, 14, 40)[i[holds], k[holds], j[holds]] ** 2 * 3)
    out = []
    for each in rng.choice(len(at), min(len(at), 6000), replace=False, p=chance / chance.sum()):
        p, size = at[each], rng.uniform(6.5, 14.0) * (1.0 if at[each, 1] > 0.7 * high else 0.75)
        if all(np.hypot(p[0] - q[0], p[2] - q[2]) > 0.34 * (size + q[3]) or abs(p[1] - q[1]) > 14 for q in out):
            out.append((*p, size))
        if len(out) == 48:
            break
    # Bushes fill in between them, down to the last ledge.
    low = [(*at[k], rng.uniform(2.6, 5.5)) for k in rng.choice(len(at), min(len(at), 150), replace=False)]
    return np.array(out), np.array(low)


def trees(spots, bushes, level, seed):
    parts, first = [], 0
    share, grown, low = ((1.0, 1.0, 1.0), (0.75, 1.0, 0.5), (0.7, 0.9, 0.0))[level]
    for n, (x, up, z, size) in enumerate(bushes[:int(len(bushes) * low)]):
        rng = np.random.default_rng(seed + 900 + n)
        pos, nor, tri, leaf = tuft(0.62 * size, 0.55 * size, rng, 4)
        parts.append((pos + [x, up, z], nor, tri + first, np.stack([leaf, 0 * leaf], 1)))
        first += len(pos)
    for n, (x, up, z, size) in enumerate(spots[:int(len(spots) * share)]):
        rng = np.random.default_rng(seed + n)
        for pos, nor, tri, leaf in pine(rng, size * grown, level):
            high = np.clip(pos[:, 1], 0, None)
            parts.append((pos + [x, up, z], nor, tri + first, np.stack([leaf, high / 20.0], 1)))
            first += len(pos)
    return [np.concatenate([p[i] for p in parts]).astype(t) for i, t in enumerate((np.float32, np.float32, np.uint32, np.float32))]


def make(name, spec, out, dx=0.8, scale=1.0, faces=LEVELS, solid=True):
    field, c, y = carve(spec, dx)
    field = largest(field, dx)
    pos, tri = skin(field, c, y, dx)
    size = volume(out / f"{name}.webp", field, dx) if solid else 0
    counts = []
    spots = grove(field, c, y, dx, spec["seed"], spec["high"]) if solid else ()
    for level, most in enumerate(faces):
        p, t = fewer(pos, tri, most)
        used, back = np.unique(t, return_inverse=True)
        p, t = p[used].astype(np.float32), back.reshape(-1, 3).astype(np.uint32)
        meshes = {"Pillar": (p * np.float32(scale), slopes(field, p, c, y, dx, 1.0 + 1.5 * level), t)}
        if solid:
            meshes["Trees"] = trees(*spots, level, spec["seed"] * 100)
            counts.append(len(meshes["Trees"][2]))
        write_glb(out / f"{name}_{level}.glb", meshes)
        counts.append(len(t))
    wide = pos[pos[:, 1] > 0.5 * spec["high"]]
    box = (wide.max(0) - wide.min(0)) * scale
    print(f"{name}: {counts} triangles of trees and stone, upper half {box[0]:.0f} x {box[2]:.0f} m, head at {pos[:, 1].max() * scale:.0f} m, volume {size / 1000:.0f} kB", flush=True)


def value(text):
    parts = [float(v) for v in text.split(",")]
    return tuple(parts) if len(parts) > 1 else parts[0]


if __name__ == "__main__":
    ask = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ask.add_argument("kinds", nargs="*", default=[])
    ask.add_argument("--quick", action="store_true", help="a grid of 1.6 m")
    ask.add_argument("--scale", type=float, default=1.0)
    ask.add_argument("--out", type=Path, default=OUT)
    ask.add_argument("--name", help="file name for one kind")
    ask.add_argument("--faces", type=int, nargs="+", default=LEVELS)
    ask.add_argument("--set", nargs="+", default=[], metavar="WHAT=VALUE")
    a = ask.parse_args()
    a.out.mkdir(parents=True, exist_ok=True)
    changes = {k: int(float(v)) if k == "seed" else value(v) for k, v in (each.split("=") for each in a.set)}
    for kind in a.kinds or KINDS:
        make(a.name or kind, {**KINDS[kind], **changes}, a.out, 1.6 if a.quick else 0.8, a.scale, a.faces, a.out == OUT)
