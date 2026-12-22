"""The rock a park over the cloud sea stands on: from under its rims down into the cloud, carved in one piece.

Columns split off along upright joints and break down in steps, the lower the farther out, as in tools/far_pillar.py.
Above the park's net they keep so close to the wall that a ball rolling off clears them. Nothing here has collision.

    python tools/far_flank.py [park ...]       writes assets/far/<park>/flank_<n>.glb

Every file holds one piece twice, "Flank" for near and "Far" for a long way off. The first half of each mesh's UV is how open the place is to the sky, the second how damp it lies.
Needs numpy, scipy, numba, scikit-image, zstandard and fast-simplification 0.1.12.
"""

import struct
import sys
from pathlib import Path

import numpy as np
import zstandard
from scipy import ndimage
from skimage import measure

from far_land import write_glb
from far_pillar import beds, fewer, joints, noise

HERE = Path(__file__).resolve().parent.parent
PARKS = {"park_crown": {"net": 18.0, "seed": 5}}
CELL = 1.5          # metres between two samples
FOOT = -72.0        # always under the cloud
ROOM = 78.0         # metres of rock and air kept round the decks
STEEP = 0.21        # metres out for each metre down, above the net
SPREAD = 0.40       # the same below it, on top of the other
LONE_FROM = -52.0    # above this no column stands alone
UNDER_RIM = 1.6     # no rock of ours comes closer to a rim's height
FACES = 120000
FAR_FACES = 14000     # the whole rock again, for pieces a long way off
FILE_FACES = 6400


def ground(park):
    """The park's own heights every 2 m, z by x, from the engine's compressed file."""
    data = (HERE / "assets/park" / park / "ground.bin").read_bytes()
    _, _, block, total = struct.unpack("<4sIII", data[:16])
    count = total // block + 1
    sizes = struct.unpack(f"<{count}I", data[16:16 + 4 * count])
    at, out = 16 + 4 * count, b""
    for size in sizes:
        out += zstandard.ZstdDecompressor().decompress(data[at:at + size], max_output_size=block)
        at += size
    side = int(round((total // 4) ** 0.5))
    return np.frombuffer(out[:total], "<f4").reshape(side, side)


def smooth(low, high, v):
    v = np.clip((v - low) / (high - low), 0, 1)
    return v * v * (3 - 2 * v)


def carve(park, net, seed):
    rng = np.random.default_rng(seed)
    land = ground(park)
    half = land.shape[0] - 1.0
    k, i = np.nonzero(land >= net)
    xs = np.arange(i.min() * 2 - half - ROOM, i.max() * 2 - half + ROOM, CELL, dtype=np.float32)
    zs = np.arange(k.min() * 2 - half - ROOM, k.max() * 2 - half + ROOM, CELL, dtype=np.float32)
    x, z = np.meshgrid(xs, zs, indexing="ij")
    at = [np.clip(np.rint((z + half) / 2), 0, half).astype(int), np.clip(np.rint((x + half) / 2), 0, half).astype(int)]
    own = np.where((np.abs(x) < half) & (np.abs(z) < half), land[at[0], at[1]], 0.0)
    deck = own >= net
    away, near = ndimage.distance_transform_edt(~deck, return_indices=True)
    out = np.where(deck, -ndimage.distance_transform_edt(deck), away) * CELL
    rim = own[near[0], near[1]]
    rim = np.where(deck, own, ndimage.gaussian_filter(rim, 5 / CELL)).astype(np.float32)
    ys = np.arange(FOOT, rim.max() + 2, CELL, dtype=np.float32)
    flat = np.zeros(1, np.float32)
    def lie(n, across):
        return noise(seed + n, xs, flat, zs, across, 1.0)[:, 0]

    # Joints run through the whole mountain, wander a little and do not meet square.
    u = x + 9 * (lie(1, 47) - 0.5) + 14 * (lie(21, 190) - 0.5) + 0.17 * z
    v = z + 9 * (lie(2, 41) - 0.5) + 14 * (lie(22, 170) - 0.5) - 0.11 * x
    reach = float(max(np.abs(u).max(), np.abs(v).max())) + 20
    ju = joints(rng, reach, (7, 17))
    cu = np.clip(np.searchsorted(ju, u) - 1, 0, len(ju) - 2)
    cv, to_v = np.zeros_like(cu), np.zeros_like(u)
    for row in range(len(ju) - 1):
        here = cu == row
        if not here.any():
            continue
        jv = joints(rng, reach, (6, 19))
        w = v[here]
        spot = np.clip(np.searchsorted(jv, w) - 1, 0, len(jv) - 2)
        cv[here], to_v[here] = spot, np.minimum(np.abs(w - jv[spot]), np.abs(jv[spot + 1] - w))
    to_u = np.minimum(np.abs(u - ju[cu]), np.abs(ju[cu + 1] - u))
    _, block = np.unique(cu.astype(np.int64) * 100000 + cv, return_inverse=True)
    block = block.reshape(cu.shape)
    blocks = block.max() + 1
    size = np.bincount(block.ravel(), minlength=blocks)
    mean = lambda a: np.bincount(block.ravel(), a.ravel(), blocks) / size

    # How high each column still stands: the farther from its wall the lower, by chance, mostly down to a change of beds.
    rows = beds(rng, FOOT, rim.max() + 80)
    edges = np.array([r[0] for r in rows])
    far, top = np.maximum(mean(out), 0), mean(rim)
    bay = np.bincount(block.ravel(), lie(12, 75).ravel(), blocks) / size
    far = far * rng.uniform(0.55, 1.5, blocks) * (0.35 + 1.2 * bay)
    # One in three kept its height and stands before the wall as a pillar.
    far = np.where((rng.random(blocks) < 0.40) & (far < 15), far * rng.uniform(0.05, 0.45, blocks), far)
    drop = far / STEEP
    over_net = np.maximum(top - net, 0)
    low = net - (far - STEEP * over_net) / (STEEP + SPREAD)
    high = np.where(drop < over_net, top - drop, low) - rng.uniform(0, 7, blocks)
    snapped = edges[np.clip(np.searchsorted(edges, high) - 1, 0, None)]
    high = np.where(rng.random(blocks) < 0.65, snapped, high) - rng.uniform(0, 3, blocks)
    column = high[block]
    # A ball that rolls off a rim falls clear of all this.
    clear = rim - UNDER_RIM - 2.5 * lie(13, 9) - np.maximum(out - 1.5, 0) / 0.36
    column = np.minimum(column, np.where(column > net, np.maximum(clear, net), column))
    hug = 1.6 + 1.6 * lie(14, 13)
    ragged_top = rim - UNDER_RIM - 1.6 * lie(13, 9) - 9 * np.clip(rng.random(blocks) - 0.72, 0, 1)[block]
    column = np.where(out < hug, np.maximum(column, ragged_top), column)
    column = np.where(deck, own - UNDER_RIM, column).astype(np.float32)

    storey = np.clip(np.searchsorted(edges, ys) - 1, 0, None)
    field = np.zeros((xs.size, ys.size, zs.size), np.float32)
    soft = np.zeros(ys.size, np.float32)
    now, push, kept, last = -1, None, None, None
    push_far = (0.45 + 0.55 * smooth(2, 8, out)).astype(np.float32)
    reach = int(round(3.0 / CELL))
    thin = np.hypot(*np.mgrid[-reach:reach + 1, -reach:reach + 1]) <= reach
    for n, y in enumerate(ys):
        s = storey[n]
        soft[n] = 1 - rows[s][2]
        if s != now:
            now, push = s, np.maximum(rng.normal(0, 1.1, blocks), -0.4)[block].astype(np.float32)
            gone = (rng.random(blocks) < 0.035)[block] & (out > 3)
        solid = (column > y) & ~gone
        solid = ndimage.binary_opening(solid, thin) | (solid & (out < 3))
        if last is None or (solid != last).any():
            last = solid
            kept = ((ndimage.distance_transform_edt(solid) - ndimage.distance_transform_edt(~solid)) * CELL).astype(np.float32)
        # The drawn wall inside leans out by a cell of the park's grid on its way down. Stay before it.
        field[:, n] = kept + push * push_far + 3.4 * np.clip((rim - y) / (rim + 140), 0, 1)
    field = np.minimum(field, column[:, None, :] - ys[None, :, None])

    # Joints that water found are open clefts. None reaches the walls of the decks themselves.
    ragged = noise(seed + 3, xs, ys, zs, 26, 60)
    deep = np.clip(out - 0.5, 0, 9)[:, None, :]
    wide = rng.uniform(0.3, 2.2, len(ju))[cu]
    for slot in (to_u[:, None, :] - wide[:, None, :] * (0.4 + 1.5 * ragged), to_v[:, None, :] - 1.7 * ragged):
        field = np.minimum(field, np.maximum(slot, field - deep * 1.4 * ragged))
    # Weather. Soft beds sit back, walls bulge.
    calm = (0.35 + 0.65 * smooth(1.0, 7.0, out)).astype(np.float32)[:, None, :]
    back = noise(seed + 4, xs, ys, zs, 24, 80)
    field -= calm * soft[None, :, None] * (0.6 + 9.0 * np.clip(back - 0.35, 0, 1) ** 1.4)
    field += calm * 8.0 * (noise(seed + 5, xs, ys, zs, 37, 58) - 0.5)
    field += calm * 3.0 * (noise(seed + 6, xs, ys, zs, 10, 15) - 0.5)
    field += calm * 1.6 * (noise(seed + 7, xs, ys, zs, 4.4, 5.2) - 0.5)
    field = 0.65 * field + 0.35 * ndimage.gaussian_filter(field, 2.2 / CELL)
    # Rubble leans on the lowest steps.
    heap = net - 55 + 44 * lie(8, 40) - 0.45 * np.maximum(out, 0) + 9 * (lie(9, 9) - 0.5) + 4 * (lie(10, 4.2) - 0.5)
    field = np.maximum(field, (heap[:, None, :] - ys[None, :, None]) * 0.72)
    side = np.minimum(np.minimum(x - xs[0], xs[-1] - x), np.minimum(z - zs[0], zs[-1] - z)) - 3
    field = np.minimum(field, side[:, None, :])
    # At every height the rock hangs together with its deck. A column that stands alone is broken off where it joins.
    # Low in the cloud nobody can tell.
    for n in range(int((LONE_FROM - FOOT) / CELL), ys.size):
        spots, _ = ndimage.label(field[:, n] > 0.4)
        held = np.unique(spots[(out < 2) & (spots > 0)])
        loose = (field[:, n] > 0) & ~ndimage.binary_dilation(np.isin(spots, held) & (spots > 0), iterations=2)
        field[:, n][loose] = -0.8
    return field, (xs, ys, zs), out, rim


def largest(solid):
    spots, _ = ndimage.label(solid)
    sizes = np.bincount(spots.ravel())
    sizes[0] = 0
    return spots == sizes.argmax()


def at_of(pos, axes):
    return [(pos[:, n] - axes[n][0]) / CELL for n in range(3)]


def read(field, pos, axes):
    return ndimage.map_coordinates(field, at_of(pos, axes), order=1, mode="nearest")


def pieces(meshes, most):
    """Halves, across the longer way, until the finest mesh fits a file. The coarser ones are cut at the same places."""
    pos, tri = meshes[0]
    if len(tri) <= most:
        return [[t for _, t in meshes]]
    middle = [p[t].mean(1) for p, t in meshes]
    way = 0 if np.ptp(middle[0][:, 0]) > np.ptp(middle[0][:, 2]) else 2
    parts = -(-len(tri) // most)
    cut = np.quantile(middle[0][:, way], (parts // 2) / parts)
    low = [(p, t[m[:, way] < cut]) for (p, t), m in zip(meshes, middle)]
    high = [(p, t[m[:, way] >= cut]) for (p, t), m in zip(meshes, middle)]
    return pieces(low, most) + pieces(high, most)


def make(park):
    spec = PARKS[park]
    field, axes, out, rim = carve(park, spec["net"], spec["seed"])
    whole = largest(field > 0)
    field = np.where((field > 0) & ~whole, -0.8, field)
    pos, tri, _, _ = measure.marching_cubes(field, 0.0)
    pos = (pos * CELL + [axes[0][0], axes[1][0], axes[2][0]]).astype(np.float32)
    tri = tri[:, ::-1]
    # What lies inside a deck nobody can see.
    spot = [(pos[:, 0] - axes[0][0]) / CELL, (pos[:, 2] - axes[2][0]) / CELL]
    inside = ndimage.map_coordinates(out, spot, order=1) < -2.5
    tri = tri[~inside[tri].all(1)]
    used, back = np.unique(tri, return_inverse=True)
    carved = len(tri)
    fine = fewer(pos[used], back.reshape(-1, 3), FACES)
    air = ndimage.distance_transform_edt(field[::2, ::2, ::2] <= 0) * CELL * 2
    round_off = ndimage.gaussian_filter(np.clip(field, -30, 30), 1.5 / CELL)
    slope = np.gradient(round_off, CELL)
    def paint(pos):
        """Which way each point faces, how open it lies and how far back in a corner."""
        n = -np.stack([ndimage.map_coordinates(g, at_of(pos, axes), order=1, mode="nearest") for g in slope], 1)
        n = (n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-6)).astype(np.float32)
        corner, bay = [np.clip(ndimage.map_coordinates(air, [a / 2 for a in at_of(pos + n * step, axes)], order=1, mode="nearest") / step, 0, 1) for step in (6.0, 18.0)]
        return n, np.stack([(0.40 + 0.60 * corner) * (0.55 + 0.45 * bay), 1 - corner], 1).astype(np.float32)
    meshes = [fine, fewer(*fine, FAR_FACES)]
    looks = [paint(p) for p, _ in meshes]
    folder = HERE / "assets/far" / park
    folder.mkdir(parents=True, exist_ok=True)
    for old in folder.glob("flank_*.glb"):
        old.unlink()
    sizes = []
    for k, parts in enumerate(pieces(meshes, FILE_FACES)):
        out = {}
        for name, (pos, _), (n, given), part in zip(("Flank", "Far"), meshes, looks, parts):
            used, back = np.unique(part, return_inverse=True)
            out[name] = (pos[used].astype(np.float32), n[used], back.reshape(-1, 3).astype(np.uint32), given[used])
        write_glb(folder / f"flank_{k}.glb", out)
        sizes.append([len(t) for t in parts])
    print(f"{park}: {carved} faces carved, kept near and far {np.sum(sizes, 0)} in {len(sizes)} files, most {np.sum(sizes, 1).max()}, block {field.shape}", flush=True)


if __name__ == "__main__":
    for each in sys.argv[1:] or PARKS:
        make(each)
