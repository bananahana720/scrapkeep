#!/usr/bin/env python3
"""The two halves that stand beside the gap in the last fight at the Crown, and lie down as its road.

The same rock as tools/far_spire.py: blocks between joints, each a little out of line. One long side is torn open and
fresh, the other is old. The face to -z stays flat, a ball rolls on it. The fight bends the halves, so the points lie
evenly spread. Ladder, cable and bolts are the ones the models had, they sit flush in the flat face.

    python tools/far_spire_halves.py make
"""

import sys
from pathlib import Path

import fast_simplification
import numpy as np
from scipy import ndimage, sparse
from scipy.sparse import csgraph

sys.path.insert(0, str(Path(__file__).resolve().parent))
import far_pillar as rock
import far_spire as spire

OUT = Path(__file__).resolve().parent.parent / "assets" / "models" / "world_three"
BOX = np.array([4.0, 20.0, 7.5])
STEP = 0.2
FACES = 3700     # before the long edges are split
LONG = 1.7       # no edge is longer: the fight moves the points, and what lies between them stays straight
GROOVE = (0.60, 0.30)     # half the width of the crack at the foot and at the top, crown_vein.gdshader knows it too
SIDES = {"left": (1.0, 21), "right": (-1.0, 34)}     # where the torn side looks, and the dice


def blocks(rng):
    """Rows of normal and distance as in far_spire, with x counted towards the torn side."""
    out = []
    #        x from, to     cuts in z                   how far the torn side stands back
    for u0, u1, cuts in ((-4.0, 0.2, (-7.5, -3.6, 1.4, 7.5)), (-0.2, 4.0, (-7.5, -3.9, -0.5, 3.6, 7.5))):
        for z0, z1 in zip(cuts, cuts[1:]):
            low = -20.0 - rng.uniform(0, 5)
            while low < 19:
                high = low + (rng.choice([rng.uniform(5, 9), rng.uniform(11, 20)]) if u1 < 1 else rng.choice([rng.uniform(2.5, 5), rng.uniform(5, 11)]))
                high = 20.5 if high > 15 else high
                middle = np.array([(u0 + u1) / 2, (low + high) / 2, (z0 + z1) / 2])
                rows = []
                for axis, sign, at, outer in ((0, -1, u0, u0 < -1), (0, 1, u1, u1 > 1), (2, -1, z0, z0 < -7), (2, 1, z1, z1 > 7)):
                    n = np.zeros(3)
                    n[axis] = sign
                    # Only what faces outwards stands out of line; joints inside just overlap.
                    n = spire.unit(*(n + rng.normal(0, 0.012 if outer else 0.03, 3) * (0.0 if axis == 2 and z0 < -7 and sign < 0 else 1.0)))
                    back = 0.0
                    if outer and axis == 0:
                        back = rng.uniform(0.0, 0.7)
                        if u1 > 1:
                            # It broke here: every block split along a plane of its own. All of it stays inside the box.
                            n = spire.unit(1, rng.normal(0, 0.07), rng.normal(0, 0.08))
                            back = rng.uniform(0.0, 0.3) + 0.3 * (abs(n[1]) * (high - low) + abs(n[2]) * (z1 - z0))
                    elif outer and z1 > 7:
                        back = rng.uniform(0.0, 0.9)
                    foot = middle.copy()
                    foot[axis] = at
                    rows.append([*n, n @ foot - back + (0.0 if outer else 0.25)])
                top = spire.unit(rng.normal(0, 0.1), 1, rng.normal(0, 0.1)) if high > 20 else spire.unit(rng.normal(0, 0.35), 1, rng.normal(0, 0.45))
                rows.append([*top, top @ np.array([middle[0], high, middle[2]])])
                under = spire.unit(rng.normal(0, 0.1), -1, rng.normal(0, 0.1))
                rows.append([*under, under @ np.array([middle[0], low - 2.2, middle[2]])])
                if rng.random() < 0.6 and high < 20:
                    # An upper corner is off along a slanting break.
                    n = spire.unit(rng.uniform(0.4, 1) * np.sign(middle[0]), rng.uniform(0.2, 0.8), rng.normal(0, 0.7))
                    spot = middle + np.array([np.sign(middle[0]) * (u1 - u0) / 2, (high - low) / 2 - rng.uniform(0, 3), 0])
                    rows.append([*n, n @ spot - rng.uniform(0.1, 0.8)])
                out.append(np.array(rows))
                low = high
    return out


def carve(side, rng, seed):
    axes = [np.arange(-b - 1 + STEP / 2, b + 1, STEP, dtype=np.float32) for b in BOX]
    x, h, z = axes[0][:, None, None], axes[1][None, :, None], axes[2][None, None, :]
    u = x * side
    field = np.full((x.size, h.size, z.size), -3.0, np.float32)
    tone = np.zeros_like(field)
    for rows in blocks(rng):
        stones = spire.pieces(rows, rng)
        for piece in stones:
            here = np.minimum.reduce([far - a * u - b * h - d * z for a, b, d, far in piece.astype(np.float32)])
            age = rng.uniform(0.62, 0.95) if rng.random() < 0.11 else rng.uniform(0.0, 0.34)
            tone[here > field] = age
            np.maximum(field, here, out=field)
    n = lambda k, across, up: rock.noise(seed + k, axes[0], axes[1], axes[2], across, up)
    # What the collision fills is stone to within a hand's breadth or two, also between the blocks.
    field = np.maximum(field, np.minimum.reduce(np.broadcast_arrays(3.4 - u, u + 2.9, z + 7.5, 6.3 - z, 18.9 - h, h + 19.8)))
    field += 0.16 * (n(1, 2.2, 3.0) - 0.5)
    # The flat face: whole up to the torn side, where it meets the other half, chipped along the outer edge and at both ends.
    chip = np.clip(1.5 * n(2, 1.4, 2.4) - 0.35, 0, 0.6) + 0.2 * n(3, 1.0, 0.9)
    road = np.minimum.reduce(np.broadcast_arrays(4.8 - 1.4 * (z + 7.5) - u, u + 4.0 - chip, 1.3 - (z + 7.5), 20.0 - 0.3 * chip - h, h + 20.0 - 0.3 * chip))
    field = np.maximum(field, road)
    # One crack runs up the torn side, the bolt went through here.
    far, near = (np.cumsum(np.append(-24.0, rng.uniform(*gap, 40))) for gap in ((4, 12), (1.0, 2.8)))
    line = np.interp(axes[1], far, 0.6 + rng.uniform(-2.2, 2.2, 41)) + np.interp(axes[1], near, rng.uniform(-0.6, 0.6, 41))
    line = line.astype(np.float32)
    wide = np.interp(axes[1], (-20, 20), GROOVE).astype(np.float32)[None, :, None]
    cut = np.minimum.reduce(np.broadcast_arrays(wide - np.abs(z - line[None, :, None]), u - 2.9))
    field = np.minimum(field, -cut)
    field = np.minimum(field, np.minimum.reduce(np.broadcast_arrays(BOX[0] - np.abs(x), BOX[1] - np.abs(h), BOX[2] - np.abs(z))))
    spots, _ = ndimage.label(field > 0)
    size = np.bincount(spots.ravel())
    size[0] = 0
    field = np.where((field > 0) & (spots != size.argmax()), -0.3, field)
    return field.astype(np.float32), axes, tone, line


def split(pos, tri):
    """Halves every edge that is too long, the same way in both faces beside it, until none is left."""
    pos = [*map(tuple, pos.astype(np.float64))]
    while True:
        whole = np.array(pos)
        p = whole[:, :3]
        ends = np.sort(np.stack([tri, np.roll(tri, -1, 1)], 2).reshape(-1, 2), 1)
        far = np.linalg.norm(p[ends[:, 0]] - p[ends[:, 1]], axis=1) > LONG
        if not far.any():
            return whole.astype(np.float32), tri
        # Only the longest edge of a face is cut, so no slivers come of it.
        size = np.linalg.norm(p[ends[:, 0]] - p[ends[:, 1]], axis=1).reshape(-1, 3)
        longest = size.argmax(1)
        want = {tuple(ends[3 * t + longest[t]]) for t in np.flatnonzero(size.max(1) > LONG)}
        middle = {}
        for a, b in want:
            middle[(a, b)] = len(pos)
            pos.append(tuple((whole[a] + whole[b]) / 2))
        out = []
        for a, b, c in tri.tolist():
            mids = [middle.get((min(i, j), max(i, j))) for i, j in ((a, b), (b, c), (c, a))]
            count = sum(m is not None for m in mids)
            if count == 0:
                out.append((a, b, c))
            elif count == 3:
                out += [(a, mids[0], mids[2]), (mids[0], b, mids[1]), (mids[2], mids[1], c), (mids[0], mids[1], mids[2])]
            else:
                # Turn it until the first edge is a cut one and, with two, the last is whole.
                ring = [a, b, c]
                while mids[0] is None or (count == 2 and mids[1] is None):
                    ring, mids = ring[1:] + ring[:1], mids[1:] + mids[:1]
                a, b, c = ring
                if count == 1:
                    out += [(a, mids[0], c), (mids[0], b, c)]
                else:
                    out += [(mids[0], b, mids[1]), (a, mids[0], mids[1]), (a, mids[1], c)]
        tri = np.array(out, np.int64)


def rail(low, high):
    """One long rail as front and two flanks, with points every two metres. Plain metal: a bevel this small is never seen."""
    heights = np.linspace(low[1], high[1], int((high[1] - low[1]) / 2) + 2)
    pos, nor, tri = [], [], []
    front, back = low[2], high[2]
    for (x0, z0), (x1, z1), n in (((low[0], back), (low[0], front), (-1, 0, 0)), ((low[0], front), (high[0], front), (0, 0, -1)),
            ((high[0], front), (high[0], back), (1, 0, 0))):
        first = len(pos)
        for h in heights:
            pos += [(x0, h, z0), (x1, h, z1)]
            nor += [n, n]
        for i in range(first, len(pos) - 2, 2):
            tri += [(i, i + 2, i + 1), (i + 1, i + 2, i + 3)]
    return np.array(pos, np.float32), np.array(nor, np.float32), np.array(tri)


def ages(pos, tri, axes, tone):
    """Each face is as old as the block it belongs to."""
    a, b, c = (pos[tri[:, k]] for k in range(3))
    n = np.cross(b - a, c - a)
    at = (a + b + c) / 3 - 0.3 * n / np.linalg.norm(n, axis=1, keepdims=True)
    return tone[tuple(np.clip(np.round((at[:, i] - axes[i][0]) / STEP).astype(int), 0, len(axes[i]) - 1) for i in range(3))]


def look(pos, nor, axes, side, field, fresh):
    """What the shader reads: red how fresh the break, blue how deep in a hollow."""
    torn = np.clip((nor[:, 0] * side - 0.5) / 0.3, 0, 1) * np.clip((pos[:, 0] * side - 2.6) / 0.5, 0, 1)
    # The torn side is pale, but no two blocks of it alike.
    fresh = np.maximum(fresh, torn * np.clip(0.42 + 1.4 * fresh, 0, 0.95))
    # The face a ball rolls on is worn, neither fresh nor old.
    worn = np.clip((-nor[:, 2] - 0.8) / 0.15, 0, 1) * (pos[:, 2] < -7.3)
    # So is its rim: a pale one would lie in the middle of the road like a painted line.
    worn = np.maximum(worn, np.clip((-6.8 - pos[:, 2]) / 0.4, 0, 1))
    fresh = fresh * (1 - worn) + 0.27 * worn
    full = ndimage.gaussian_filter((field > 0).astype(np.float32), 1.0 / STEP)
    out = pos + nor * 0.1
    sunk = np.clip((ndimage.map_coordinates(full, [(out[:, i] - axes[i][0]) / STEP for i in range(3)], order=1, mode="nearest") - 0.42) / 0.4, 0, 1)
    return np.stack([fresh, 0 * fresh, sunk, 0 * fresh + 1], 1).astype(np.float32)


def glass(field, axes, side, line):
    """The strip on the ground of the crack. Its second texture axis counts its height down, like the one in the spire."""
    heights = np.arange(-19.6, 19.61, 0.7)
    at = np.interp(heights, axes[1], line)
    pos = []
    for h, z in zip(heights, at):
        k, j = int(np.abs(axes[1] - h).argmin()), int(np.abs(axes[2] - z).argmin())
        row = field[:, k, j] > 0
        i = np.flatnonzero(row)
        edge = axes[0][i.max() if side > 0 else i.min()] + side * (STEP / 2 + 0.05) if len(i) else side * 2.95
        half = np.interp(h, (-20, 20), GROOVE)
        pos += [(edge, h, z - half), (edge, h, z + half)]
    pos = np.array(pos, np.float32)
    pos[:, 0] = np.repeat(ndimage.median_filter(pos[::2, 0], 5), 2)
    tri = []
    for k in range(len(heights) - 1):
        i = 2 * k
        tri += [(i, i + 1, i + 2), (i + 1, i + 3, i + 2)] if side < 0 else [(i, i + 2, i + 1), (i + 1, i + 2, i + 3)]
    uv = np.stack([np.tile([0, 1], len(heights)), 0.5 - pos[:, 1] / 40], 1).astype(np.float32)
    return pos, np.tile(np.array([side, 0, 0], np.float32), (len(pos), 1)), uv, np.array(tri, np.uint32)


def kept(head, blob, row):
    """The metal the model already had. Its long rails are laid anew with points along them, or they would stay straight
    when the rock bends."""
    def numbers(i):
        at = head["accessors"][i]
        wide = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[at["type"]]
        kind, one = {5126: ("<f4", 1), 5125: ("<u4", 1), 5123: ("<u2", 65535), 5121: ("u1", 255)}[at["componentType"]]
        start = head["bufferViews"][at["bufferView"]].get("byteOffset", 0) + at.get("byteOffset", 0)
        return np.frombuffer(bytes(blob), kind, at["count"] * wide, start).reshape(-1, wide) / (one if at.get("normalized") else 1)
    pos, nor, uv, colour = (numbers(row["attributes"][k]) for k in ("POSITION", "NORMAL", "TEXCOORD_0", "COLOR_0"))
    tri = numbers(row["indices"]).reshape(-1, 3).astype(np.int64)
    # Corners that share a place belong to one piece.
    _, place = np.unique(np.round(pos, 4), axis=0, return_inverse=True)
    t = place.reshape(-1)[tri]
    links = sparse.coo_matrix((np.ones(2 * len(t)), (np.r_[t[:, 0], t[:, 1]], np.r_[t[:, 1], t[:, 2]])), shape=(t.max() + 1,) * 2)
    piece = csgraph.connected_components(links, False)[1][place.reshape(-1)]
    parts = []
    for k in np.unique(piece):
        mine = np.flatnonzero(piece == k)
        low, high = pos[mine].min(0), pos[mine].max(0)
        if high[1] - low[1] > 5:
            p, n, faces = rail(low, high)
            parts.append((p, n, np.repeat(uv[mine[:1]], len(p), 0), np.repeat(colour[mine[:1]], len(p), 0), faces))
        else:
            new = np.zeros(len(pos), np.int64)
            new[mine] = np.arange(len(mine))
            parts.append((pos[mine], nor[mine], uv[mine], colour[mine], new[tri[piece[tri[:, 0]] == k]]))
    first = np.cumsum([0] + [len(p[0]) for p in parts])
    pos, nor, uv, colour = (np.concatenate([p[i] for p in parts]).astype(np.float32) for i in range(4))
    return pos, nor, uv, np.concatenate([p[4] + at for p, at in zip(parts, first)]), colour


def make(out):
    from skimage import measure
    for name, (mirror, seed) in SIDES.items():
        # Both are cut with the torn side to -x and the left one is mirrored: turned round, the thinning loses its edges.
        side = -1.0
        rng = np.random.default_rng(seed)
        field, axes, tone, line = carve(side, rng, seed)
        pos, tri, _, _ = measure.marching_cubes(np.pad(field, 1, constant_values=-1), 0.0)
        pos = (pos * STEP + np.array([a[0] - STEP for a in axes])).astype(np.float32)
        tri = tri[:, ::-1].astype(np.int32)
        # Gently: in one long run, or a greedy one, the blocks melt into each other.
        for greed in (2, 3, 3, 4, 4, 5, 5, 6, 6):
            if len(tri) > FACES:
                pos, tri = fast_simplification.simplify(pos, tri, target_count=max(FACES, len(tri) // 3), agg=greed)
        pos = np.clip(pos, -BOX, BOX)
        # The grid rounds the edge of the flat face off, and the ball would feel it.
        flat = pos[:, 2] < -7.15
        pos[flat, 2] = -7.5
        # Along this edge the halves touch while the stone is whole: no light may come through.
        pos[(pos[:, 0] * side > 3.7) & (pos[:, 2] < -7.0), 0] = 4.0 * side
        pos, tri = split(pos, tri.astype(np.int64))
        a, b, c = (pos[tri[:, k]] for k in range(3))
        tri = tri[np.linalg.norm(np.cross(b - a, c - a), axis=1) > 1e-4]
        age = np.repeat(ages(pos, tri, axes, tone), 3)
        pos, nor, tri = spire.creased(pos, tri)
        # A corner between two blocks of different age is two points.
        rows, back = np.unique(np.c_[pos[tri.ravel()], nor[tri.ravel()], age], axis=0, return_inverse=True)
        pos, nor, age, tri = rows[:, :3].astype(np.float32), rows[:, 3:6].astype(np.float32), rows[:, 6], back.reshape(-1, 3)
        colour = look(pos, nor, axes, side, field, age)
        g = glass(field, axes, side, line)
        if mirror > 0:
            for p, n, t in ((pos, nor, tri), (g[0], g[1], g[3])):
                p[:, 0] *= -1
                n[:, 0] *= -1
                t[:] = t[:, ::-1].copy()
        path = out / ("crown_spire_%s.glb" % name)
        head, blob = spire.read(path)
        given = {"stone": (pos, nor, None, tri, colour), "strike_glass": None}
        given["strike_glass"] = (g[0], g[1], g[2], g[3], np.tile(np.array([0.06, 0.05, 0.10, 1.0], np.float32), (len(g[0]), 1)))
        blob = bytearray(blob)
        slots = [m["name"] for m in head["materials"]]
        for row in head["meshes"][0]["primitives"]:
            slot = slots[row["material"]]
            row.update(spire.surface(head, blob, *(given[slot] if slot in given else kept(head, blob, row))))
        spire.pack(path, head, blob)
        a, b, c = (pos[tri[:, k]] for k in range(3))
        edges = np.linalg.norm(np.stack([a - b, b - c, c - a], 1), axis=2)
        print(name, len(tri), "triangles", len(pos), "points", pos.min(0), pos.max(0), "longest edge %.2f" % edges.max(),
            "flat face %.0f m2" % (np.linalg.norm(np.cross(b - a, c - a), axis=1)[(a[:, 2] < -7.49) & (b[:, 2] < -7.49) & (c[:, 2] < -7.49)].sum() / 2))


if __name__ == "__main__":
    if sys.argv[1:] != ["make"]:
        sys.exit(__doc__)
    make(OUT)
