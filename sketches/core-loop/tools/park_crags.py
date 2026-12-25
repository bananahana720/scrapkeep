"""The stone under the decks of a park in the sky: `park_crags.py park_islands --work=DIR [--box=x0,z0,x1,z1]`.

Every deck stands on whole pillar bodies set side by side under its rim, 9 to 40 m wide, each turned, leaning, stepped
and worn in its own way, the rock of tools/far_pillar.py. Where two meet there is a cleft. In front of them others have
broken off lower and stand there as ledges and slim towers with air behind them.

What a ball rolls on stays as it is: the top is the baked ground, and outside the rim stone keeps to most_out(), the
curve of src/world/park/crag_shape.gd. tools/park_cliff_bake.gd starts this with DIR/cloth.bin, where canvas is slung
instead of stone, DIR/slopes.bin, the slopes behind a rim that the ground leaves out, and DIR/line.bin, where the way through the park runs, and makes cliffs.res of the DIR/decks.bin it leaves. --box carves only the decks that reach into that place.
Needs numpy, scipy, numba, scikit-image, zstandard and fast-simplification. PYTHON_SETUP in tools/park_cliff_bake.gd installs
them in the versions that carved the stone in the repository.
"""

import json
import struct
import sys
from pathlib import Path

import fast_simplification
import numba
import numpy as np
import zstandard
from scipy import ndimage
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree
from skimage import measure

HERE = Path(__file__).resolve().parent.parent
PARKS = HERE / "assets" / "park"
SIDE = 801
STEP = 2.0
HALF = 800.0
SKY_Y = 2.0  # ground below this stands for open sky
FOOT_Y = -70.0  # the stone ends here, in the cloud
VOXEL = 0.8
MARGIN = 20.0
KEEP_IN = 11.5  # how far in from the rim the drawn top reaches, a little past crag_shape.gd BEHIND_M
FACE_M2 = 2.2  # mean size of a triangle
SAIL_FACE_M2 = 5.5  # under a sail, where no ball comes near
BLOCK_M = 80.0  # one drawn piece
GREEN = ("ledge_grass", "ledge_bush", "pine", "pine_low")  # species of src/world/flora_rows.gd, in the order of park_cliff_bake.gd
NOTCH_M = 0.4  # how far into the rim a block may be missing at the top. The solid edge stays, a ball must not roll on air.
WAY_M = 14.0  # this near the way through the park the rim is whole
TONES = (0.66, 0.82, 1.0, 1.2)  # how bright a pillar is. crag_rock.gdshader knows the last one as TONE_MOST.
LEAST_M2 = 400.0  # smaller land is no deck
SAIL_M2 = 10000.0  # a sail this big lies on stone, a smaller one is slung over air
SAIL_BACK_M = 1.0  # the stone stands this far behind the edge of a sail and as far under it
SAIL_HEM_M = 4.6  # so far down the cloth hangs before the stone
FLOOR_M = 3.4  # rock less deep than this under a rim looks like floor
HELD_M = 0.1  # so far past the last ground at full height the edge still holds a ball
BALL_M = 1.0
LEAN = 0.4  # metres out for a metre down under a flush rim, too steep to look like floor
# Decks whose drawn rim ends where the ground holds a ball, each named by a place on it.
FLUSH = {
    "park_islands": (
        (0.0, 520.0),
        (0.0, -710.0),
        (0.0, -458.0),
        (-44.0, -318.0),
        (42.0, -318.0),
        (-48.0, -2.0),
        (-270.0, -14.0),
        (260.0, -20.0),
        (-136.0, 172.0),
    ),
    "park_crown": ((0.0, -700.0), (176.0, -410.0), (-238.0, -188.0), (190.0, 154.0), (0.0, 470.0)),
}
COARSER = (1, 2, 4, 8)  # further away the ground is drawn on every second, fourth, eighth sample and cuts across a fold of the cloth


def most_out(deep, under, flush=0.0):
    """How far stone may stand outside the rim, `deep` below it and `under` the net, where no ball flies. A `flush` rim
    has none outside it for that many metres down, and from there on no ledge that a ball could be meant to lie on."""
    down = np.maximum(deep - flush, 0.0)
    out = 1.9 * np.sqrt(down)
    near = np.minimum(9.0, 0.05 + np.minimum(out, LEAN * down) if flush else 0.3 + out)
    return near + np.clip(under * 0.5, 0.0, 9.0)


def net_of(park):
    return float(json.loads((HERE / "src" / "world" / "park" / f"{park}.json").read_text())["air"]["net_y"])


def unpacked(path):
    blob = path.read_bytes()
    _, _, size, total = struct.unpack("<4sIII", blob[:16])
    n = total // size + 1
    lengths = struct.unpack(f"<{n}I", blob[16 : 16 + 4 * n])
    at, out, d = 16 + 4 * n, [], zstandard.ZstdDecompressor()
    for length in lengths:
        out.append(d.decompress(blob[at : at + length], max_output_size=size))
        at += length
    return b"".join(out)[:total]


def ground_of(park):
    return np.frombuffer(unpacked(PARKS / park / "ground.bin"), "<f4", SIDE * SIDE).reshape(SIDE, SIDE)


def outline_of(heights):
    """For every point of the ground: metres to the nearest land, the height of the ground carried on over the open sky,
    and the height of the nearest rim as crag_shape.gd softens it, for the ball may fall from any deck."""
    away, near = ndimage.distance_transform_edt(heights <= SKY_Y, return_indices=True)
    level = heights[near[0], near[1]]
    inner, back = ndimage.distance_transform_edt(~((heights > SKY_Y) & (ndimage.minimum_filter(heights, 3) <= SKY_Y)), return_indices=True)
    rim = np.where(inner * STEP < 40.0, heights[back[0], back[1]], level)
    for _ in range(2):
        rim = ndimage.convolve(rim, np.outer((1, 2, 1), (1, 2, 1)) / 16.0)
    return away * STEP, level, rim


def edge_of(land, xs, zs):
    """Metres outside the ground that holds a ball, below zero on it. The solid ground is two triangles to a cell, which
    meet between its +x and its +z corner, so its edge is not the smooth line between the outermost samples."""
    fine = 0.2
    x, z = (np.arange(a[0], a[-1] + fine, fine) for a in (xs, zs))
    u, v = np.meshgrid((x + HALF) / STEP, (z + HALF) / STEP, indexing="ij")
    i, j = np.clip(u.astype(int), 0, SIDE - 2), np.clip(v.astype(int), 0, SIDE - 2)
    u, v, on = u - i, v - j, land.astype(np.float32)
    a, b, c, d = on[j, i], on[j, i + 1], on[j + 1, i], on[j + 1, i + 1]
    full = np.where(u + v <= 1, a + u * (b - a) + v * (c - a), d + (1 - u) * (c - d) + (1 - v) * (b - d))
    holds = full >= 1 - HELD_M / STEP
    # A corner too narrow for a ball is filled: the ball touches both sides of it before it could drop in.
    holds |= ndimage.distance_transform_edt(ndimage.distance_transform_edt(~holds) * fine < BALL_M) * fine > BALL_M
    off = (ndimage.distance_transform_edt(~holds) - ndimage.distance_transform_edt(holds)) * fine
    at = np.meshgrid((xs - x[0]) / fine, (zs - z[0]) / fine, indexing="ij")
    return ndimage.map_coordinates(off, at, order=1, mode="nearest").astype(np.float32)


@numba.njit(parallel=True, cache=True)
def _noise(table, xs, ys, zs, ax, ay, out):
    n = table.shape[0]
    for i in numba.prange(xs.size):
        for j in range(ys.size):
            for k in range(zs.size):
                p, q, r = xs[i] / ax + 211.0, ys[j] / ay + 211.0, zs[k] / ax + 211.0
                a, b, c = int(p), int(q), int(r)
                u, v, w = p - a, q - b, r - c
                u, v, w = u * u * (3 - 2 * u), v * v * (3 - 2 * v), w * w * (3 - 2 * w)
                e, f, g = (a + 1) % n, (b + 1) % n, (c + 1) % n
                a, b, c = a % n, b % n, c % n
                low = (table[a, b, c] * (1 - u) + table[e, b, c] * u) * (1 - v) + (table[a, f, c] * (1 - u) + table[e, f, c] * u) * v
                top = (table[a, b, g] * (1 - u) + table[e, b, g] * u) * (1 - v) + (table[a, f, g] * (1 - u) + table[e, f, g] * u) * v
                out[i, j, k] = low * (1 - w) + top * w


def noise(seed, xs, ys, zs, across, up):
    """Smooth random values from 0 to 1, lumps `across` metres wide and `up` high."""
    out = np.zeros((xs.size, ys.size, zs.size), np.float32)
    _noise(np.random.default_rng(seed).random((48, 48, 48)).astype(np.float32), xs, ys, zs, across, up, out)
    return out


@numba.njit(parallel=True, cache=True)
def _add(field, owner, mine, xs, ys, zs, top, off, net_y, b, wide, soft, cuts, flush):
    """One pillar body: a box with worn corners, broader further down, storey on storey. `cuts` are the flat scars
    where a slab fell off: which way it faces, how it leans, how much is gone, from how deep to how deep."""
    cx, cz, ca, sa, half_u, half_v, worn, lean_u, lean_v, grow_u, grow_v, head, tip_u, tip_v, cap, turn_cap, level, tilt = b
    below = net_y - 9.0 - 9.0 * np.sin(cx * 1.7 + cz)  # where its foot begins to grow wide
    most = abs(half_u) + abs(half_v) + 30.0
    for i in numba.prange(xs.size):
        x = xs[i] - cx
        if abs(x) > most:
            continue
        for k in range(zs.size):
            z = zs[k] - cz
            if abs(z) > most or off[i, k] > 19.0:
                continue
            for j in range(ys.size):
                deep = level - ys[j]
                if deep < head - 4.0 or ys[j] > top[i, k] + 1.0:
                    continue
                d = max(deep, 0.0)
                u = x * ca + z * sa - lean_u * d
                v = -x * sa + z * ca - lean_v * d
                s = min(max(int((d + tilt * u + 0.8 * np.sin(u * 0.45 + cx)) * 2), 0), wide.shape[0] - 1)
                # Its joints are not quite straight.
                a = half_u + grow_u * d + wide[s, 0 if u > 0 else 1] + 0.5 * np.sin(d * 0.11 + cx)
                c = half_v + grow_v * d + wide[s, 2] + 0.5 * np.sin(d * 0.13 + cz)
                p, q = abs(u) - a + worn, abs(v) - c + worn
                side = worn - np.sqrt(max(p, 0.0) ** 2 + max(q, 0.0) ** 2) - min(max(p, q), 0.0) - soft[s]
                for m in range(cuts.shape[0]):
                    nu, nv, tilt_m, gone, d0, d1 = cuts[m]
                    past = max(d0 - d, d - d1, 0.0)
                    if past < 5.0:
                        flat = abs(nu) * a + abs(nv) * c - gone - nu * u - nv * v + tilt_m * (d - 0.5 * (d0 + d1))
                        side = min(side, flat + 1.5 * past)
                net = max(below - ys[j] + 0.2 * u, 0.0)
                out = 1.9 * np.sqrt(max(d - flush, 0.0))
                out = 0.05 + min(out, LEAN * max(d - flush, 0.0)) if flush > 0.0 else 0.3 + out
                near = min(8.0, out) * cap + 7.0 * net * net / (net * net + 900.0) + u * turn_cap - off[i, k]
                h = max(1.6 - abs(side - near), 0.0) / 1.6
                side = min(side, near) - h * h * 0.4
                if head > 0.0:
                    lid = deep - head + tip_u * u + tip_v * v
                    h = max(3.2 - abs(side - lid), 0.0) / 3.2
                    side = min(side, lid) - h * h * 0.8
                if side > field[i, j, k]:
                    field[i, j, k] = side
                    owner[i, j, k] = mine


@numba.njit(parallel=True, cache=True)
def _split(field, xs, ys, zs, top, off, joints):
    """Upright joints that part one wall into pillars, and blocks missing from the rim. Each is a wedge open to the air:
    where it stands, which way it runs in, how wide and how far in it is, how it leans, from how deep to how deep, and
    how far it bites into the rim itself. Below the edge it goes in all the way."""
    for m in range(joints.shape[0]):
        x0, z0, inx, inz, half, far_in, lean, d0, d1, bite = joints[m]
        for i in numba.prange(xs.size):
            x = xs[i] - x0
            if abs(x) > 26.0:
                continue
            for k in range(zs.size):
                z = zs[k] - z0
                if abs(z) > 26.0:
                    continue
                inward = x * inx + z * inz
                if inward > far_in or inward < -20.0:
                    continue
                side = -x * inz + z * inx
                for j in range(ys.size):
                    d = top[i, k] - ys[j]
                    if d < -1.0:
                        continue
                    wander = lean * d + 1.1 * np.sin(d * 0.07 + x0) + 0.4 * np.sin(d * 0.31 + z0)
                    room = half * (1.0 - max(inward, -6.0) / far_in) * (0.75 + 0.35 * np.sin(d * 0.045 + z0))
                    # It closes slowly downwards, never on a flat floor.
                    room *= min(1.0, max(-0.5, (d1 - d) / min(0.6 * d1, 40.0)))
                    air = max(abs(side - wander) - room, d0 - d)
                    # Under the edge a ball leaves from, a roof stays.
                    air = max(air, min(-off[i, k] - bite, 2.0 + 0.5 * np.sin(side * 1.3 + x0) - d))
                    if air < field[i, j, k]:
                        field[i, j, k] = air


@numba.njit(parallel=True, cache=True)
def _level(field, ys, top, arc, breaks):
    """Long cracks that run nearly level across several pillars. Over part of each a block has fallen out, so the wall
    steps back there: where it begins along the rim, how long, how long the whole rim is, how deep, how it leans, how
    high the block was, how far back, and from where to where along the crack."""
    for m in range(breaks.shape[0]):
        first, length, run, d0, lean, high, back, b0, b1 = breaks[m]
        for i in numba.prange(arc.shape[0]):
            for k in range(arc.shape[1]):
                if arc[i, k] < 0.0:
                    continue
                a = arc[i, k] - first
                if a < 0.0:
                    a += run
                if a < 0.0 or a > length:
                    continue
                at = d0 + lean * a + 0.9 * np.sin(a * 0.21 + d0) + 0.35 * np.sin(a * 0.9)
                for j in range(ys.size):
                    d = top[i, k] - ys[j]
                    above = at - d
                    if d < 2.4 or above < -2.5 or above > high + 1.0:
                        continue
                    cut = 1.7 * np.exp(-((above / 0.7) ** 2)) * min(1.0, a / 4.0, (length - a) / 4.0)
                    if b0 < a < b1 and 0.0 < above < high:
                        cut += back * min(1.0, above / 0.8, (high - above) / 0.8, (a - b0) / 0.8, (b1 - a) / 0.8)
                    field[i, j, k] -= cut * min(1.0, d - 2.4)


def storeys(rng, calm):
    """How much broader a body is at every half metre down, to its two sides and out, and where softer rock lies."""
    deep = np.arange(440) / 2
    wide, soft = np.zeros((440, 3), np.float32), np.zeros(440, np.float32)
    at = rng.uniform(30, 60) if calm else rng.uniform(8, 38)
    while at < 200:
        # Most breaks step out on one side only. Few run round the body as a groove.
        step = rng.choice([0.0, 1.0, 2.4, -1.0], 3, p=[0.45, 0.25, 0.15, 0.15]) * rng.uniform(0.4, 1.2, 3)
        wide += step * np.clip((deep - at) / rng.uniform(0.5, 3.0) + 0.5, 0, 1)[:, None]
        if rng.random() < 0.22:
            soft += rng.uniform(0.4, 1.3) * np.exp(-(((deep - at) / rng.uniform(0.5, 1.4)) ** 2))
        at += rng.uniform(15, 48)
    return wide, soft.astype(np.float32)


def scars(rng, half, worn, calm):
    out = []
    for _ in range(rng.integers(1, 3) if calm else rng.integers(3, 8)):
        way = rng.uniform(0, 6.283)
        d0 = rng.uniform(-10, 100)
        # Off a corner more goes than off a face.
        gone = 0.41 * worn * abs(np.sin(2 * way)) + rng.uniform(0.6, 1.8) + half * 0.16 * rng.random() * abs(np.sin(2 * way))
        out.append((np.cos(way), np.sin(way), rng.uniform(-0.07, 0.07), gone, d0, d0 + rng.uniform(14, 60)))
    return np.array(out)


def standing(rng, xs, zs, off, top, way, flush=0.0):
    """The bodies of one deck: where each stands, how it is turned, how wide it is and where it has broken off.
    How far every place lies in a gully, 0 to 1. The joints between them, see _split(), and the breaks across them, see _level().
    And for every body how bright it is and its water streak: where it runs down, how wide, how far, how strong."""
    out, joints, breaks, looks = [], [], [], []
    arc = np.full(off.shape, -1.0)
    last = [0.0]
    smooth = ndimage.gaussian_filter(off, 3.0 / VOXEL)
    gx, gz = np.gradient(smooth)
    level = ndimage.gaussian_filter(top, 4.0 / VOXEL)
    gully = np.zeros_like(off)

    def put(x, z, half_u, half_v, back, head, cap, calm=False):
        """`back` is how far behind the rim its middle stands."""
        i, k = (np.clip(int((x - xs[0]) / VOXEL), 0, len(xs) - 1), np.clip(int((z - zs[0]) / VOXEL), 0, len(zs) - 1))
        nx, nz = gx[i, k], gz[i, k]
        size = max(np.hypot(nx, nz), 1e-6)
        nx, nz = nx / size, nz / size
        turn = np.arctan2(-nx, nz) + np.radians(rng.uniform(-6, 6) if calm else rng.uniform(-22, 22))
        lean = rng.uniform(-0.05, 0.05)
        worn = min(min(half_u, half_v) * rng.uniform(0.05, 0.2), 2.6)
        grow = rng.uniform(0.015, 0.07, 2)
        body = np.array([x - nx * back, z - nz * back, np.cos(turn), np.sin(turn), half_u, half_v, worn, lean, rng.uniform(-0.01, 0.03),
                         grow[0], grow[1], head, rng.uniform(-0.25, 0.25), rng.uniform(-0.3, 0.05), cap, rng.uniform(-0.05, 0.05) if calm else rng.uniform(-0.13, 0.13),
                         level[i, k], rng.uniform(-0.38, 0.38)])
        out.append((body, *storeys(rng, calm), scars(rng, min(half_u, half_v), worn, calm)))
        tone = rng.choice([t for t in TONES if not looks or t != looks[-1][0]])
        wet = rng.uniform(0.55, 1.0) if rng.random() < 0.3 else 0.0
        looks.append((tone, rng.uniform(-0.5, 0.5) * half_u, rng.uniform(1.0, 3.2), rng.uniform(18, 75), wet))

    def carrying(spot, s, half, calm=False):
        deep = min(half * rng.uniform(0.6, 1.0), 14) + 4
        # Never in one plane with its neighbour.
        face = rng.choice([v for v in (0.6, 2.6, 4.6, 6.6) if abs(v - last[0]) > 1.5]) + rng.uniform(-0.5, 0.5)
        if not calm and rng.random() < 0.15:
            face = rng.uniform(-6.0, -3.0)
        last[0] = face
        if face < 1.2:
            put(*spot(s + half), half, deep, deep - face, 0.0, 0.97, calm)
            return
        # What stands further out has broken off where a falling ball would meet it. The rest goes on up behind it.
        put(*spot(s + half), half * rng.uniform(0.85, 1.0), deep, deep - rng.uniform(0.3, 0.9), 0.0, 0.97, calm)
        broken = ((face + 0.4) / 1.9) ** 2 * rng.uniform(1.0, 1.5) + rng.uniform(0.0, 4.0) + flush
        put(*spot(s + half + rng.uniform(-0.15, 0.15) * half), half * rng.uniform(0.7, 1.0), deep, deep - face, broken, 0.97, calm)

    def joint(spot, s, half, far_in, d0, d1, bite):
        x, z = spot(s)
        i, k = (np.clip(int((x - xs[0]) / VOXEL), 0, len(xs) - 1), np.clip(int((z - zs[0]) / VOXEL), 0, len(zs) - 1))
        size = max(np.hypot(gx[i, k], gz[i, k]), 1e-6)
        turn = rng.uniform(-0.35, 0.35)
        a, b = -gx[i, k] / size, -gz[i, k] / size
        whole = len(way) and way_tree.query([x, z])[0] < WAY_M
        joints.append((x, z, a * np.cos(turn) - b * np.sin(turn), a * np.sin(turn) + b * np.cos(turn), half, far_in,
                       rng.uniform(-0.05, 0.05), d0, d1, -0.4 if whole else bite))

    way_tree = cKDTree(way) if len(way) else None

    def before(spot, s, end):
        """Those in front, broken off lower: broad ledges, and slim towers with air behind them."""
        while s < end - 8:
            if rng.random() < 0.55:
                half, face = rng.uniform(6, 14), rng.uniform(4.0, 7.5)
                deep = rng.uniform(6, 10)
            else:
                half, face = rng.uniform(3.2, 6.0), rng.uniform(6.5, 8.6)
                deep = rng.uniform(2.6, 3.6)
            head = ((face - 0.3) / 1.9) ** 2 * rng.uniform(0.6, 1.0) + rng.choice([rng.uniform(0, 5), rng.uniform(8, 38)]) + (rng.uniform(4, 9) if half > 6 else 0) + flush
            put(*spot(s + half), half, deep, deep - face, head, 0.97)
            s += 2 * half + rng.uniform(2, 22)

    lines = measure.find_contours(smooth, 0.0)
    near = np.nonzero(np.abs(off) < 19.0)
    pieces = np.concatenate([np.full(len(line), n) for n, line in enumerate(lines)])
    nearest = cKDTree(np.concatenate(lines)).query(np.column_stack(near))[1]
    for number, line in enumerate(lines):
        x, z = xs[0] + line[:, 0] * VOXEL, zs[0] + line[:, 1] * VOXEL
        run = np.concatenate([[0], np.cumsum(np.hypot(np.diff(x), np.diff(z)))])
        if run[-1] < 60:
            continue
        spot = lambda s: (np.interp(s % run[-1], run, x), np.interp(s % run[-1], run, z))
        begins = np.flatnonzero(pieces == number)[0]
        here = pieces[nearest] == number
        arc[near[0][here], near[1][here]] = number * 1e5 + run[nearest[here] - begins]
        # Two or three to a wall, no two at one height.
        s, deep = rng.uniform(0, 40), rng.uniform(8, 30)
        while s < run[-1]:
            length = min(rng.uniform(38, 80), run[-1] * 0.4)
            wide = rng.uniform(9, 24)
            b0 = rng.uniform(4, max(length - wide - 4, 5))
            breaks.append((number * 1e5 + s, length, run[-1], deep, rng.uniform(-0.06, 0.06), min(rng.uniform(5, 15), deep - 3.5), rng.uniform(1.4, 3.2), b0, b0 + wide))
            s += rng.uniform(28, 60)
            deep = 8 + (deep - 8 + rng.uniform(14, 34)) % 52
        # Along the rim great masses, broken rock, calm broad faces and gullies follow each other, none as long as the last.
        s = rng.uniform(0, 60)
        end, turn = s + run[-1], 0
        while s < end - 8:
            kind = ("mass", "broken", "gully", "mass", "calm", "broken")[turn % 6]
            turn += 1
            if kind == "mass":
                stop = s + rng.uniform(42, 78)
                before(spot, s + rng.uniform(4, 24), s + rng.uniform(34, 44))
                while s < stop:
                    half = rng.uniform(9, 19)
                    carrying(spot, s, half)
                    s += 2 * half * rng.uniform(0.72, 0.9)
                    if rng.random() < 0.7:
                        joint(spot, s, rng.choice([0.6, 1.1, 1.8, 2.8]), rng.uniform(5, 9), -2, rng.uniform(35, 170), NOTCH_M)
                s += 5
            elif kind == "broken":
                # A big one, a middle one and a small one stand side by side, never a row of equals.
                start = s
                for half in rng.permutation([rng.uniform(13, 20), rng.uniform(7, 10.5), rng.uniform(3.5, 5.5)])[: rng.integers(2, 4)]:
                    carrying(spot, s, half)
                    s += 2 * half * rng.uniform(0.8, 1.0)
                before(spot, start + rng.uniform(0, 8), s)
            elif kind == "calm":
                half = rng.uniform(15, 21)
                carrying(spot, s, half, calm=True)
                s += 2 * half * 0.93
                joint(spot, s, rng.uniform(1.4, 2.6), rng.uniform(6, 10), -2, 200, NOTCH_M)
            else:
                wide = rng.uniform(11, 19)
                mx, mz = spot(s + wide / 2)
                apart_m = np.hypot(xs[:, None] - mx, zs[None, :] - mz)
                gully = np.maximum(gully, np.clip((wide * 0.5 + 9 - apart_m) / 9, 0, 1))
                s += wide
        # Blocks have dropped out under the edge here and there.
        s = rng.uniform(0, 12)
        while s < run[-1]:
            joint(spot, s, rng.uniform(0.7, 3.0), rng.uniform(2, 4), -2, rng.uniform(3, 12), rng.uniform(0.1, NOTCH_M))
            s += rng.uniform(5, 26)
    return out, gully, np.array(joints), arc, np.array(breaks), np.array(looks)


def carve(heights, land, seed, net_y, way=(), outline=None, sail=False, flush=0.0):
    """Distances into the stone (above zero) under one deck, where its samples lie, which body each belongs to, and the
    bodies with their looks. Under a `sail` it keeps back so that the cloth hangs free before it. For `flush` see
    most_out()."""
    rng = np.random.default_rng(seed)
    z0, x0, z1, x1 = [f(axis) * STEP - HALF for f in (np.min, np.max) for axis in np.nonzero(land)]
    xs = np.arange(x0 - MARGIN + VOXEL / 2, x1 + MARGIN, VOXEL, dtype=np.float32)
    zs = np.arange(z0 - MARGIN + VOXEL / 2, z1 + MARGIN, VOXEL, dtype=np.float32)
    reach, _, low = outline or outline_of(heights)
    whole = land
    # Metres from the rim, below zero on the deck, exact along straight edges.
    rows = slice(max(int((z0 + HALF) / 2) - 16, 0), int((z1 + HALF) / 2) + 17)
    cols = slice(max(int((x0 + HALF) / 2) - 16, 0), int((x1 + HALF) / 2) + 17)
    land, part, reach, low = (a[rows, cols] for a in (land, heights, reach, low))
    away, near = ndimage.distance_transform_edt(~land, return_indices=True)
    off = np.where(land, 1 - ndimage.distance_transform_edt(land), away) * STEP
    # Where the rim itself climbs steeply, the stone beside it starts from the low side.
    rim = part[near[0], near[1]]
    rim = np.minimum(rim, ndimage.gaussian_filter(ndimage.minimum_filter(rim, 5), 1.0))
    rim = np.where(land, part, rim)
    grid = np.meshgrid((xs + HALF) / 2 - cols.start, (zs + HALF) / 2 - rows.start, indexing="ij")
    off = ndimage.map_coordinates(off, grid[::-1], order=1, mode="nearest").astype(np.float32) + SAIL_BACK_M * sail
    top = ndimage.map_coordinates(rim, grid[::-1], order=1, mode="nearest").astype(np.float32) - SAIL_BACK_M * sail
    reach, low = (ndimage.map_coordinates(a, grid[::-1], order=1, mode="nearest").astype(np.float32) for a in (reach, low))
    ys = np.arange(FOOT_Y + VOXEL / 2, float(top[off < 18].max()) + 2.0, VOXEL, dtype=np.float32)
    flat = np.zeros(1, np.float32)

    def lie(k, across):
        return noise(seed + k, xs, flat, zs, across, 1.0)[:, 0]

    field = np.full((len(xs), len(ys), len(zs)), -4.0, np.float32)
    owner = np.zeros(field.shape, np.int16)
    bodies, gully, joints, arc, breaks, looks = standing(rng, xs, zs, off, top, way, flush)
    if flush:
        off = edge_of(whole, xs, zs)
    for mine, (body, wide, soft, cuts) in enumerate(bodies):
        _add(field, owner, mine, xs, ys, zs, top, off, net_y, body, wide, soft, cuts, flush)

    # Weather. Walls bulge, water has cut flutes and a few cracks that lean and end, edges wear round.
    field += 1.3 * (noise(seed + 5, xs, ys, zs, 21, 34) - 0.5)
    field += 1.0 * (noise(seed + 6, xs, ys, zs, 4.6, 19) - 0.5)
    field += 0.8 * (noise(seed + 7, xs, ys, zs, 3.0, 4.6) - 0.5)
    field -= 1.8 * np.exp(-(((noise(seed + 3, xs, ys, zs, 11, 60) - 0.5) / 0.035) ** 2)) * np.clip(4 * noise(seed + 4, xs, ys, zs, 14, 22) - 1.6, 0, 1)
    field = 0.8 * field + 0.2 * ndimage.gaussian_filter(field, 1.2 / VOXEL)
    deep = top[:, None, :] - ys[None, :, None]
    inside = -off[:, None, :]
    # The heart carries the deck. Where no body stands under the rim it hangs over as a roof that thickens inward.
    field = np.maximum(field, np.minimum(inside - (8.0 + 3.0 * lie(9, 14) + 11.0 * gully)[:, None, :], deep))
    roof = (2.2 + 5.0 * lie(8, 11.0))[:, None, :] + 1.1 * np.maximum(inside, 0)
    field = np.maximum(field, np.minimum(np.minimum(inside, deep), (roof - deep) * 0.7))
    # The rim is where the ball leaves it. Here and there a block of it still stands out, it never sits back.
    lip = 0.2 + 2.4 * np.clip(lie(10, 6.0) * 3.0 - 1.75, 0, 1)
    if flush:
        lip = 0.05 - 0.6 * NOTCH_M * np.clip(lie(10, 6.0) * 4.0 - 1.8, 0, 1)
    shoulder = np.minimum(lip[:, None, :] * np.sqrt(np.clip(deep / 1.6, 0, 1)) + inside, (roof - deep) * 0.7)
    field = np.maximum(field, np.minimum(shoulder, deep))
    _level(field, ys, top, arc, breaks)
    _split(field, xs, ys, zs, top, off, joints)
    if flush:
        # The ground's edge runs in even steps. Under the lip whole blocks are gone, so that the rock does not repeat them.
        gone = 1.3 * np.clip(noise(seed + 11, xs, ys, zs, 8.0, 6.0) * 9.0 - 4.2, 0, 1)
        gone *= np.clip((deep - 1.0) / 0.5, 0, 1) * np.clip((flush + 3.0 - deep) / 2.0, 0, 1)
        field = np.where(deep < flush + 3.0, np.minimum(field, inside + most_out(deep, 0.0, flush) - gone), field)
    under = net_y - ys[None, :, None]
    field = np.minimum(field, np.minimum(most_out(deep, under, flush) + inside, deep))
    # A ball may also come from the deck next door.
    out = (off > 0.0)[:, None, :]
    field = np.where(out, np.minimum(field, most_out(low[:, None, :] - ys[None, :, None], under, flush) - reach[:, None, :]), field)
    if sail:
        field = np.minimum(field, np.maximum(inside, (deep - SAIL_HEM_M + SAIL_BACK_M) * 0.7))
    return field.astype(np.float32), xs, ys, zs, off, top, (owner, np.array([b[0] for b in bodies]), looks)


def largest(field):
    """Slivers and loose crumbs fall away, and hollows that nobody can look into close."""
    for sign, fill in ((1, -0.4), (-1, 0.4)):
        inside = field * sign > 0
        spots, _ = ndimage.label(inside)
        size = np.bincount(spots.ravel())
        size[0] = 0
        field = np.where(inside & (spots != size.argmax()), np.float32(fill), field)
    return field


def without_crumbs(pos, tri):
    """Thinning the faces can pinch a tip off the stone. Whatever is closed in itself besides the deck goes."""
    ends = np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]])
    count, piece = connected_components(coo_matrix((np.ones(len(ends)), ends.T), (len(pos),) * 2), False)
    edges, used = np.unique(np.sort(ends, 1), axis=0, return_counts=True)
    keep = np.zeros(count, bool)
    keep[piece[edges[used == 1][:, 0]]] = True
    keep[np.bincount(piece).argmax()] = True
    return tri[keep[piece[tri[:, 0]]]]


def sample(field, xs, ys, zs, pos):
    at = [(pos[:, 0] - xs[0]) / VOXEL, (pos[:, 1] - ys[0]) / VOXEL, (pos[:, 2] - zs[0]) / VOXEL]
    return ndimage.map_coordinates(field, at, order=1, mode="nearest")


def dress(field, xs, ys, zs, pos):
    """The lie of every point, from the solid and not from the faces, and how open the air before it is."""
    soft = ndimage.gaussian_filter(field, 0.6 / VOXEL)
    n = np.empty((len(pos), 3), np.float32)
    for axis in range(3):
        e = np.zeros(3)
        e[axis] = 0.7
        n[:, axis] = sample(soft, xs, ys, zs, pos - e) - sample(soft, xs, ys, zs, pos + e)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-6)
    crack = np.clip(-sample(soft, xs, ys, zs, pos + n * 1.6) / 1.5, 0, 1)
    corner = np.clip(-sample(soft, xs, ys, zs, pos + n * 6.0) / 5.4, 0, 1)
    return n, (0.4 + 0.6 * crack) * (0.45 + 0.55 * corner)


def apart(rng, spots, gap):
    """Spots taken in any order, each at least `gap` metres from those before it."""
    taken, out = {}, []
    for k in rng.permutation(len(spots)):
        cell = tuple((spots[k] / gap).astype(int))
        near = [taken[c] for c in ((cell[0] + a, cell[1] + b) for a in (-1, 0, 1) for b in (-1, 0, 1)) if c in taken]
        if all(np.hypot(*(spots[k] - spots[n])) >= gap for n in near):
            taken[cell] = k
            out.append(k)
    return np.array(out, int)


def green(rng, field, xs, ys, zs, off, top, pos, n, shade):
    """Rows of x, y, z, turn, size and one of GREEN: what grows on the ledges, in cracks and over the rim."""
    rows = []

    def plant(at, kind, small, large, turn=None):
        size = rng.uniform(small, large, len(at)) if np.isscalar(small) else small
        turn = rng.uniform(0, 6.283, len(at)) if turn is None else turn
        rows.append(np.column_stack([at, turn, size, np.full(len(at), kind)]))

    # The highest stone of every column is what grows green.
    solid = field > 0
    level = len(ys) - 1 - solid[:, ::-1].argmax(1)
    i, k = np.nonzero(solid.any(1) & (off > -0.6) & (off < 16))
    at = np.column_stack([xs[i], ys[level[i, k]] + VOXEL * 0.4, zs[k]]).astype(np.float32)
    lie, _ = dress(field, xs, ys, zs, at)
    deep, out = top[i, k] - at[:, 1], off[i, k]
    flat = (lie[:, 1] > 0.75) & (at[:, 1] > -30)
    lush = noise(int(rng.integers(1 << 30)), xs, np.zeros(1, np.float32), zs, 13, 1.0)[:, 0][i, k]
    ledge = flat & (deep > 1.8)
    for kind, gap, sizes, where in (
        (0, 2.6, (0.5, 0.95), ledge & (lush > 0.42)),
        (0, 1.7, (0.35, 0.8), (lie[:, 1] > 0.4) & (deep < 1.8) & (lush > 0.55)),
        (1, 3.4, (0.9, 2.1), ledge & (lush > 0.4)),
    ):
        spots = at[where]
        plant(spots[apart(rng, spots[:, [0, 2]], gap)], kind, *sizes)
    # A pine only as tall as fits under the way of a falling ball. It leans out from the wall.
    tall = np.minimum(10.0, deep - ((np.maximum(out, 0) + 2.5) / 1.9) ** 2)
    where = ledge & (tall > 2.4)
    if where.any():
        spots = at[where]
        chosen = apart(rng, spots[:, [0, 2]], 6.0)
        gx, gz = np.gradient(ndimage.gaussian_filter(off, 4.0))
        turn = np.arctan2(-gz[i, k][where][chosen], gx[i, k][where][chosen]) + rng.uniform(-0.6, 0.6, len(chosen))
        tall = tall[where][chosen] * rng.uniform(0.75, 1.0, len(chosen))
        high = tall > 4.0
        plant(spots[chosen][high], 2, tall[high] / 6.2, None, turn[high])
        plant(spots[chosen][~high], 3, tall[~high] / 2.4, None, turn[~high])
    # Cracks hold a little soil.
    where = (shade < 0.62) & (n[:, 1] > 0.12) & (pos[:, 1] > -20)
    spots = pos[where]
    if len(spots):
        chosen = apart(rng, np.column_stack([spots[:, 0] + spots[:, 2], spots[:, 1]]), 5.0)
        plant(spots[chosen], 1, 0.6, 1.5)
    return np.concatenate(rows).astype("<f4")


def deck(heights, land, seed, net_y, slopes, way, sail=False, flush=0.0):
    outline = outline_of(heights)
    field, xs, ys, zs, off, top, (owner, bodies, looks) = carve(heights, land, seed, net_y, way, outline, sail, flush)
    field = largest(field)
    pos, tri, _, _ = measure.marching_cubes(field, 0.0)
    pos = (pos * VOXEL + np.array([xs[0], ys[0], zs[0]])).astype(np.float32)
    tri = tri.astype(np.int32)

    def where(p, m):
        return ndimage.map_coordinates(m, [(p[:, 0] - xs[0]) / VOXEL, (p[:, 2] - zs[0]) / VOXEL], order=1, mode="nearest")

    # The top further in is drawn by the ground, a steep slope and the back of a gully are not.
    def slope(p, grid):
        return ndimage.map_coordinates(grid, [(p[:, 2] + HALF) / STEP, (p[:, 0] + HALF) / STEP], order=1, mode="nearest")

    reach = ndimage.maximum_filter(slopes, 5)
    seen = (where(pos, off) > -(3.0 if sail else KEEP_IN)) | (where(pos, top) - pos[:, 1] > 1.5)
    tri = tri[(seen if sail else seen | (slope(pos, reach) > 0.5))[tri].any(1)]
    if sail:
        # Where it meets the next deck nobody can look in.
        inland = ndimage.distance_transform_edt(heights > SKY_Y) * STEP
        tri = tri[(slope(pos, inland) < MARGIN)[tri].any(1)]
    before = len(tri)
    area = np.linalg.norm(np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]]), axis=1).sum() / 2
    goal = int(area / (SAIL_FACE_M2 if sail else FACE_M2))
    while len(tri) > goal * 1.05:
        now = len(tri)
        pos, tri = fast_simplification.simplify(pos, tri, target_count=max(goal, now // 2), agg=4)
        if len(tri) > 0.97 * now:
            break
    tri = without_crumbs(pos, tri)
    used, back = np.unique(tri, return_inverse=True)
    pos, tri = pos[used].astype(np.float32), back.reshape(-1, 3)
    # Under the ground's own skin where that is drawn too, and never through it.
    o, h = where(pos, off), where(pos, top)
    h = np.where(o < -0.2, slope(pos, outline[1]) - SAIL_BACK_M * sail, h)
    sink = 0.12 * np.clip((-o - 2.2) / 1.6, 0, 1) * (1 - slope(pos, slopes))
    # What is left of the flat top lies on the ground again, wherever thinning the faces has moved it.
    lies = (o < -0.8) & (pos[:, 1] > h - 1.2) & (dress(field, xs, ys, zs, pos)[0][:, 1] > 0.55)
    pos[:, 1] = np.where(o < -0.2, np.where(lies, h - sink, np.minimum(pos[:, 1], h - sink)), pos[:, 1])
    if sail:
        def cloth(p):
            low = np.full(len(p), np.inf)
            for k in COARSER:
                drawn = ndimage.map_coordinates(heights[::k, ::k], [(p[:, 2] + HALF) / STEP / k, (p[:, 0] + HALF) / STEP / k], order=1, mode="nearest")
                low = np.where(slope(p, inland) > STEP * k + STEP, np.minimum(low, drawn), low)
            return low - SAIL_BACK_M / 2

        pos = below(pos, tri, cloth)
    if flush:
        pos = pulled(pos, tri, lambda p: where(p, off) - most_out(where(p, top) - p[:, 1], net_y - p[:, 1], flush), off, xs, zs)

        def under_ground(p):
            return slope(p, outline[1]), 0.12 * np.clip((-where(p, off) - 2.2) / 1.6, 0, 1) * (1 - slope(p, slopes))

        pos, tri = laid(pos, tri, under_ground)
        h = np.where(where(pos, off) < -0.2, slope(pos, outline[1]), where(pos, top))
    n, shade = dress(field, xs, ys, zs, pos)
    # The engine draws the side from which a face runs clockwise.
    ways = np.cross(pos[tri[:, 2]] - pos[tri[:, 0]], pos[tri[:, 1]] - pos[tri[:, 0]])
    if (np.einsum("ij,ij->i", ways, n[tri].mean(1)) < 0).mean() > 0.05:
        sys.exit("the faces of the stone look inward")
    # What lies flat below the rim holds turf.
    at = pos - n * 0.7
    spot = [np.clip(((at[:, m] - a[0]) / VOXEL).round().astype(int), 0, len(a) - 1) for m, a in enumerate((xs, ys, zs))]
    mine = owner[tuple(spot)]
    body, look = bodies[mine], looks[mine]
    aside = (pos[:, 0] - body[:, 0]) * body[:, 2] + (pos[:, 2] - body[:, 1]) * body[:, 3] - look[:, 1]
    down = body[:, 16] - body[:, 11] - pos[:, 1]
    streak = look[:, 4] * np.exp(-((aside / look[:, 2]) ** 2)) * np.clip(1.15 - down / look[:, 3], 0, 1) * (n[:, 1] < 0.6)
    soil = np.clip((n[:, 1] - 0.45) / 0.3, 0, 1) * np.clip(h - pos[:, 1] - 1.0, 0, 1)
    print(f"deck at {xs.mean():.0f}, {zs.mean():.0f}: {area:.0f} m2 of rock, {len(tri)} of {before} faces kept, {len(pos)} points", flush=True)
    plants = green(np.random.default_rng(seed + 50), field, xs, ys, zs, off, top, pos, n, shade)
    if sail:
        plants = plants[where(plants[:, :3], top) - plants[:, 1] > SAIL_HEM_M]
    if flush:
        # The edge went back a little after the stone was carved, so none stands on its last hand's breadth.
        plants = plants[(where(plants[:, :3], off) < -0.4) | (where(plants[:, :3], top) - plants[:, 1] > flush + 0.5)]
    print("  " + ", ".join(f"{(plants[:, 5] == kind).sum()} {name}" for kind, name in enumerate(GREEN)), flush=True)
    return pos, *(a.astype(np.float32) for a in (n, shade, soil, look[:, 0] / TONES[-1], streak)), tri, plants


def below(pos, tri, roof):
    """Where cloth sags or folds between the corners of a big face, the face sinks until all of it hangs under the cloth."""
    parts = np.array([[a, b, 1 - a - b] for a in np.linspace(0, 1, 6) for b in np.linspace(0, 1 - a, 6)], np.float32)
    for _ in range(4):
        spots = np.einsum("kq,tqd->tkd", parts, pos[tri])
        over = (spots[..., 1] - roof(spots.reshape(-1, 3)).reshape(len(tri), -1)).max(1)
        if over.max() <= 0:
            break
        drop = np.zeros(len(pos), np.float32)
        np.maximum.at(drop, tri, np.maximum(over, 0)[:, None])
        pos = pos - drop[:, None] * np.array([0, 1, 0], np.float32)
    return pos


def pulled(pos, tri, over, off, xs, zs):
    """Thinning the faces lets big ones stand out over the curve of most_out(). Their corners go back toward the deck."""
    parts = np.array([[a, b, 1 - a - b] for a in np.linspace(0, 1, 6) for b in np.linspace(0, 1 - a, 6)], np.float32)
    gx, gz = np.gradient(ndimage.gaussian_filter(off, 1.0), VOXEL)
    for _ in range(8):
        far = np.maximum(over(np.einsum("kq,tqd->tkd", parts, pos[tri]).reshape(-1, 3)).reshape(len(tri), -1).max(1), 0)
        if far.max() <= 0.02:
            break
        back = np.zeros(len(pos), np.float32)
        np.maximum.at(back, tri, np.minimum(far, 1.0)[:, None])
        at = [(pos[:, 0] - xs[0]) / VOXEL, (pos[:, 2] - zs[0]) / VOXEL]
        x, z = (ndimage.map_coordinates(g, at, order=1, mode="nearest") for g in (gx, gz))
        size = np.maximum(np.hypot(x, z), 1e-3)
        pos = pos - np.column_stack([x / size * back, 0 * back, z / size * back]).astype(np.float32)
    return pos


def laid(pos, tri, ground):
    """Thinning the faces leaves big ones that reach across the deck from rim to rim, in one plane with the ground that is
    drawn there or through it. They are split until all of each lies as far under the ground as `ground` tells."""
    parts = np.array([[a, b, 1 - a - b] for a in np.linspace(0, 1, 6) for b in np.linspace(0, 1 - a, 6)], np.float32)

    def over(p):
        high, sink = ground(p)
        return np.where(sink > 0.03, p[:, 1] - high + 0.5 * sink, -1.0)

    pos = np.where(((up := over(pos)) > 0)[:, None], pos - np.outer(up, (0, 1, 0)), pos).astype(np.float32)
    for _ in range(14):
        sides = np.linalg.norm(pos[tri] - pos[np.roll(tri, -1, 1)], axis=2)
        bad = (over(np.einsum("kq,tqd->tkd", parts, pos[tri]).reshape(-1, 3)).reshape(len(tri), -1).max(1) > 0) & (sides.max(1) > 1.2)
        if not bad.any():
            break
        ends = np.sort(np.stack([tri, np.roll(tri, -1, 1)], 2), 2)
        keys = ends[..., 0].astype(np.int64) * len(pos) + ends[..., 1]
        cut = np.unique(keys[bad, sides[bad].argmax(1)])
        middle = (pos[cut // len(pos)] + pos[cut % len(pos)]) / 2
        high, sink = ground(middle)
        middle[:, 1] = np.where(sink > 0, np.minimum(middle[:, 1], high - sink), middle[:, 1])
        spot = np.searchsorted(cut, keys).clip(max=len(cut) - 1)
        new = np.where(cut[spot] == keys, len(pos) + spot, -1)
        # A face is cut at its first split side. What is left of its other sides follows in the same way.
        out = []
        for corners, mids in zip(tri[(new >= 0).any(1)].tolist(), new[(new >= 0).any(1)].tolist()):
            ring = [v for c, m in zip(corners, mids) for v in (c, m) if v >= 0]
            first = next(k for k, v in enumerate(ring) if v >= len(pos))
            ring = ring[first:] + ring[:first]
            out += [(ring[0], ring[k], ring[k + 1]) for k in range(1, len(ring) - 1)]
        tri = np.concatenate([tri[(new < 0).all(1)], np.array(out, tri.dtype)])
        pos = np.concatenate([pos, middle.astype(np.float32)])
    return pos, tri


def pieces_of(land, least_m2):
    spots, count = ndimage.label(land)
    return [spots == k for k in range(1, count + 1) if (spots == k).sum() * STEP * STEP > least_m2]


def decks_of(park, cloth=None):
    """Every piece of land that open sky or canvas parts from the others."""
    heights = ground_of(park)
    land = heights > SKY_Y
    if cloth is not None:
        land &= cloth == 0
    return heights, pieces_of(land, LEAST_M2)


def write(path, built):
    """Cut into blocks, so each is drawn only when it is in view."""
    blocks = {}
    for *points, tri, _ in built:
        pos = points[0]
        spot = np.floor((pos[tri].mean(1)[:, [0, 2]] + HALF) / BLOCK_M).astype(int)
        order = spot @ [1, 1000]
        for key in np.unique(spot, axis=0):
            own = order == key @ [1, 1000]
            # Two blocks are never drawn to the last bit alike, light would shine through between them. So of the faces
            # along a seam the block that comes later draws its neighbour's too.
            touched = np.zeros(len(pos), bool)
            touched[tri[own]] = True
            used, back = np.unique(tri[own | (order < key @ [1, 1000]) & touched[tri].any(1)], return_inverse=True)
            blocks.setdefault(tuple(key), []).append((*(a[used] for a in points), back.reshape(-1, 3)))
    with open(path, "wb") as f:
        f.write(struct.pack("<I", len(blocks)))
        for (x, z), parts in sorted(blocks.items()):
            starts = np.cumsum([0] + [len(p[0]) for p in parts])
            tri = np.concatenate([p[-1] + s for p, s in zip(parts, starts)]).astype("<u4")
            f.write(struct.pack("<IIII", x, z, starts[-1], tri.size))
            for k in range(6):
                f.write(np.concatenate([p[k] for p in parts]).astype("<f4").tobytes())
            f.write(tri.tobytes())
        plants = np.concatenate([b[-1] for b in built])
        f.write(struct.pack("<I", len(plants)) + plants.tobytes())


if __name__ == "__main__":
    flags = dict(a[2:].split("=", 1) for a in sys.argv[2:])
    work = Path(flags["work"])
    cloth = np.fromfile(work / "cloth.bin", np.uint8).reshape(SIDE, SIDE)
    heights, lands = decks_of(sys.argv[1], cloth)
    sails = pieces_of((heights > SKY_Y) & (cloth > 0), SAIL_M2)
    slopes = np.fromfile(work / "slopes.bin", np.uint8).reshape(SIDE, SIDE).astype(np.float32)
    x0, z0, x1, z1 = (int((float(v) + HALF) / STEP) for v in flags.get("box", f"{-HALF},{-HALF},{HALF},{HALF}").split(","))
    net_y = net_of(sys.argv[1])
    way = np.fromfile(work / "line.bin", "<f4").reshape(-1, 2)
    flush = [any(land[int((z + HALF) / STEP), int((x + HALF) / STEP)] for x, z in FLUSH.get(sys.argv[1], ())) for land in lands]
    built = [deck(heights, land, 5 + 100 * k, net_y, slopes, way, flush=FLOOR_M * flush[k]) for k, land in enumerate(lands) if land[z0:z1, x0:x1].any()]
    # They come last, so the stone of the decks stays as it is.
    built += [deck(heights, land, 2005 + 100 * k, net_y, slopes, way, sail=True) for k, land in enumerate(sails) if land[z0:z1, x0:x1].any()]
    write(work / "decks.bin", built)
