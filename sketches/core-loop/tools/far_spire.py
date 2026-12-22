#!/usr/bin/env python3
"""The rock of the Crown's spire: one needle of split granite, struck by lightning.

The needle is a bundle of upright columns. Each has its own cross breaks, its own height and its own broken
head, so nothing goes round it as a ring. It is carved as one volume and cut into the three parts that move
apart when it breaks: the foot, the half with the ladder (x < 0) and the half with the conductor (x > 0).

    python tools/far_spire.py make            puts the rock into assets/models/park/landmark_spire*.glb
    python tools/far_spire.py outline         how far out the rock stands every 10 m, for whatever is fastened to it
    python tools/far_spire.py out.png 1.0 29  four quick views of a seed

The nodes, their pivots and the collision mesh come from tools/blender/park/landmarks.py; run that one first.
"""
import json
import struct
import sys
from pathlib import Path

import numpy as np
from scipy import ndimage, sparse
from scipy.sparse import csgraph
from skimage import measure

sys.path.insert(0, str(Path(__file__).resolve().parent))
import far_pillar as rock

OUT = Path(__file__).resolve().parent.parent / "assets" / "models" / "park"
LOW, TOP = -2.0, 330.0
CUT = 38.0        # the foot ends here, the halves turn on it
PIVOT = 15.0
HALF = 32.0       # half width of the volume
LOWER = 60.0      # up to here the fight runs round it
SHAFT = 14.9      # and no rock stands farther out than this
FOOT = 16.8
# Height, then how far the needle reaches to -x, +x, -z and +z. The player comes from -z and sees +x on the left.
REACH = np.array([
    (-2, 16, 16, 16, 16),
    (60, 16, 16.5, 16, 16),
    (90, 15.6, 19, 15.6, 16),
    (114, 15.4, 22, 16.5, 15.4),
    (118, 3.0, 22.5, 17, 15.2),
    (164, 2.2, 23, 18, 14.4),
    (168, 2.0, 23, 18, 8.6),
    (218, 1.4, 22.5, 17, 7.6),
    (223, 1.2, 22.5, 10.4, 7.4),
    (238, 1.0, 22.5, 10, 7.2),
    (243, 0.8, 17.6, 9.8, 7),
    (286, -0.2, 17.4, 8.8, 6.4),
    (290, -0.4, 17.4, 8.6, 1.4),
    (332, -1.0, 17.2, 7.6, 0.6),
], np.float64)
# The faces of the lower shaft: which way each looks (0 = +z, 90 = +x), how far out it stands, the height where
# rock above it still hangs over (a roof), and how steep that roof is.
FACES_LOW = [(8, 13.9, 176, 1.1), (47, 13.7, 128, 0.8), (83, 13.2, 84, 1.3), (121, 13.9, 104, 0.7), (160, 13.6, 71, 1.6),
             (199, 14.0, 150, 0.9), (236, 13.5, 92, 1.4), (274, 13.9, 118, 1.0), (312, 13.6, 66, 1.2), (342, 14.1, 97, 0.9)]
# A splinter that stayed when the piece beside it fell: middle, half width, head, and from where air shows behind it.
SPLINTER = (-10.2, 2.5, 6.6, 176.0, 116.0)
SEED = 29
FACES = {"left": 8000, "right": 10100}
MID, FAR = 5600, 1400


def reach(y):
    return [np.interp(y, REACH[:, 0], REACH[:, k]) for k in range(1, 5)]


def seam(y):
    """Where the bolt split it: x of the cut at each height."""
    return 1.1 * np.sin(y * 0.047 + 0.6) + 0.7 * np.sin(y * 0.113 + 2.0)


def carve(dx, seed=SEED):
    rng = np.random.default_rng(seed)
    c = np.arange(-HALF + dx / 2, HALF, dx, dtype=np.float32)
    y = np.arange(LOW - 2 + dx / 2, TOP + 8, dx, dtype=np.float32)
    n = lambda k, across, up: rock.noise(seed + k, c, y, c, across, up)
    x, h, z = c[:, None, None], y[None, :, None], c[None, None, :]

    # Two sets of joints. They run up the whole needle, lean a little, wander, and do not meet square.
    turn, skew = np.radians(17), np.radians(9)
    lean_u, lean_v = 0.016, -0.011
    u = x * np.cos(turn) + z * np.sin(turn) - lean_u * h + 2.4 * (n(1, 21, 70) - 0.5) + 1.1 * (n(10, 8, 17) - 0.5)
    v = z * np.cos(turn + skew) - x * np.sin(turn + skew) - lean_v * h + 2.4 * (n(2, 19, 80) - 0.5) + 1.1 * (n(11, 8, 15) - 0.5)
    u = np.broadcast_to(u, (len(c), len(y), len(c))).astype(np.float32)
    v = np.broadcast_to(v, u.shape).astype(np.float32)
    ju = rock.joints(rng, 40, (6.0, 11.0))
    cu = np.clip(np.searchsorted(ju, u) - 1, 0, len(ju) - 2).astype(np.int16)
    to_u = np.minimum(np.abs(u - ju[cu]), np.abs(ju[cu + 1] - u))
    cv = np.zeros_like(cu)
    to_v = np.zeros_like(to_u)
    mid_v = np.full((len(ju), 40), 999.0)
    for i in range(len(ju) - 1):
        jv = rock.joints(rng, 40, (6.0, 12.5))
        here = cu == i
        w = v[here]
        at = np.clip(np.searchsorted(jv, w) - 1, 0, len(jv) - 2)
        cv[here] = at
        to_v[here] = np.minimum(np.abs(w - jv[at]), np.abs(jv[at + 1] - w))
        mid_v[i, :len(jv) - 1] = (jv[:-1] + jv[1:]) / 2
    del u, v
    mid_u = np.append((ju[:-1] + ju[1:]) / 2, 999.0)

    # Column by column: from where to where it stands, and where it is broken across.
    solid = np.zeros(cu.shape, bool)
    push = np.zeros(cu.shape, np.float32)
    dip = np.zeros(cu.shape, np.float32) + 99
    s, t = np.sin(turn), np.cos(turn)
    s2, t2 = np.sin(turn + skew), np.cos(turn + skew)
    heights = np.arange(LOW - 2, TOP + 6, 1.0)
    slots = ndimage.find_objects((cu.astype(np.int32) * 64 + cv + 1))
    table = []
    for i in range(len(ju) - 1):
        for j in range(40):
            if mid_v[i, j] > 900 or i * 64 + j >= len(slots) or slots[i * 64 + j] is None:
                continue
            box = slots[i * 64 + j]
            here = (cu[box] == i) & (cv[box] == j)
            gu, gv = mid_u[i] + lean_u * heights, mid_v[i, j] + lean_v * heights
            det = t * t2 + s * s2
            gx, gz = (gu * t2 - gv * s) / det, (gv * t + gu * s2) / det
            left, right, front, back = reach(heights)
            cx, cz = (right - left) / 2, (back - front) / 2
            off = (np.abs((gx - cx) / ((right + left) / 2)) ** 2.6 + np.abs((gz - cz) / ((front + back) / 2)) ** 2.6) ** (1 / 2.6)
            loss = rng.uniform(-0.05, 0.13)
            inside = off + loss < 0.93
            if not inside.any():
                continue
            low, high = heights[inside.argmax()], heights[len(inside) - 1 - inside[::-1].argmax()]
            if high - low < 14:
                continue
            tip = high > TOP - 12
            high = rng.uniform(TOP - 7, TOP) if tip else high - rng.uniform(0, 9)
            # Its broken head falls outward, as a joint face that never meets the others level.
            ax, az = rng.normal(0, 0.45), rng.normal(0, 0.45)
            k = int(np.clip(high - heights[0], 0, len(heights) - 1))
            if tip:
                # The tip snapped off along one slant, right across the columns.
                ax, az = -1.0, 0.35
                high = 316.0 + (gx[k] - 8.0) * 1.0 - (gz[k] - 0.0) * 0.35
            px, pz = c[box[0]][:, None, None] - gx[k], c[box[2]][None, None, :] - gz[k]
            hh = y[box[1]][None, :, None]
            up = high - (px * ax + pz * az) - hh
            stands = here & (up > 0)
            if low > 20:
                ax, az = rng.normal(0, 0.5, 2)
                stands &= hh > low + px * ax + pz * az
            # Cross breaks at heights of its own, each block a hand out or back, some gone at the face.
            at, breaks, outs = LOW - rng.uniform(0, 20), [], []
            while at < TOP + 30:
                at += rng.choice([rng.uniform(5, 12), rng.uniform(14, 30), rng.uniform(30, 52)], p=[0.35, 0.45, 0.2])
                breaks.append(at)
                outs.append(np.clip(rng.normal(0, 0.55), -1.3, 0.9))
            breaks, outs = np.array(breaks), np.array(outs + [0.0])
            tilt = hh + px * rng.normal(0, 0.16) + pz * rng.normal(0, 0.16)
            which = np.searchsorted(breaks, tilt)
            near = np.abs(tilt - breaks[np.clip(which, 0, len(breaks) - 1)])
            near = np.minimum(near, np.abs(tilt - breaks[np.clip(which - 1, 0, None)]))
            solid[box] |= stands
            push[box][here] = outs[which][here]
            dip[box][here] = np.broadcast_to(near, here.shape)[here]
            table.append((round(float(gx[k]), 1), round(float(gz[k]), 1), round(float(low)), round(float(high))))
    # The torn face: shells of stone came off it, deeper here than there.
    scar = 11.0 * (n(12, 17, 42) - 0.5) + 3.0 * (n(13, 7, 12) - 0.5)
    # In shells, not in waves: most of it lies on one of three levels.
    scar = 2.4 + 2.2 * np.round(scar / 2.2) + 0.25 * scar - 4.0 * np.clip((h - 262) / 26, 0, 1) + 0.05 * (z * 6 + 9) * np.clip((h - 200) / 100, 0, 1)
    solid &= (h < 112 + 6 * (n(14, 9, 9) - 0.5) - 0.9 * z * 0.4) | (x > scar)
    del scar
    sx, sz, wide, head, gap = SPLINTER
    near = np.clip((h - gap) / (head - gap), 0, 1)
    splinter = (np.abs(x - sx - 0.02 * (h - gap)) < 4.9 * (1 - 0.42 * near)) & (np.abs(z - sz + 0.8 * near) < wide * (1 - 0.45 * near)) & (h < head - 1.6 * (x - sx) + 0.5 * (z - sz)) & (h > 60)
    solid |= splinter
    # It is one long splinter, not a pile of blocks.
    dip[splinter & (h > gap - 8)] = 99
    push[splinter & (h > gap - 8)] = 0
    solid &= np.broadcast_to(x * x + z * z < 26.6 ** 2, solid.shape)

    # The fight runs round it: flat faces low down, none of them ending level with the next.
    bend = 1.8 * (n(9, 13, 24) - 0.5) + push
    for at, out, roof, steep in FACES_LOW:
        a = np.radians(at)
        side = x * np.sin(a) + z * np.cos(a) + bend
        solid &= side < out - 0.35 + np.clip(h - roof - 0.5 * (x * np.cos(a) - z * np.sin(a)), 0, None) / steep
    del bend

    field = (ndimage.distance_transform_edt(solid) - ndimage.distance_transform_edt(~solid)).astype(np.float32) * dx
    field += push
    # Joints show as grooves, and here and there water has opened one into a deep cleft.
    open_m = np.clip((n(3, 15, 46) - 0.56) * 6, 0, 1)
    for to, wide, more in ((to_u, 0.5, 0.7), (to_v, 0.5, 0.7), (dip, 0.35, 0.0)):
        cleft = np.maximum((to - wide - more * open_m) * 0.9, field - 0.55 - 3.4 * open_m * (more > 0))
        field = np.minimum(field, cleft)
    del to_u, to_v, dip, cleft
    # Weather: walls bulge, corners are knocked off, faces are not flat.
    field += 1.5 * (n(5, 17, 30) - 0.5) + 1.0 * (n(6, 6.0, 9.0) - 0.5) + 0.5 * (n(7, 2.4, 3.4) - 0.5)
    field = 0.6 * field + 0.4 * ndimage.gaussian_filter(field, 0.5 / dx)

    # Broken blocks lie round the foot, most of them under the side that lost the big piece.
    across = np.hypot(x, z)
    for _ in range(46):
        a = np.radians(rng.normal(255, 70) if rng.random() < 0.7 else rng.uniform(0, 360))
        size = rng.uniform(0.8, 1.9) * np.array([rng.uniform(0.8, 1.7), rng.uniform(0.6, 1.2), rng.uniform(0.8, 1.7)])
        r = rng.uniform(13.4, 15.6)
        mid = np.array([r * np.sin(a), rng.uniform(-0.8, 1.6) + (15.6 - r) * 1.3, r * np.cos(a)])
        turn3, _ = np.linalg.qr(rng.normal(size=(3, 3)) * (1, 0.5, 1) + np.eye(3))
        i, k, j = [np.flatnonzero(np.abs(axis - m) < 4.6) for axis, m in zip((c, y, c), mid)]
        q = np.stack(np.meshgrid(c[i] - mid[0], y[k] - mid[1], c[j] - mid[2], indexing="ij"), -1) @ turn3
        block = (size - np.abs(q)).min(-1)
        block = np.minimum(block, 1.5 * size.mean() - np.abs(q).sum(-1) * 0.62)
        at = np.ix_(i, k, j)
        field[at] = np.maximum(field[at], block)
    # The fight runs round it.
    room = np.where(h < 6, FOOT - (FOOT - SHAFT) * np.clip(h - 1, 0, 5) / 5, SHAFT)
    field = np.where(h < LOWER + 1, np.minimum(field, room - across), field)
    return field.astype(np.float32), c, y, table


def whole(field, dx):
    """One piece: whatever does not hang on the shaft falls away."""
    spots, _ = ndimage.label(field > 0)
    k = int((6 - LOW + 2) / dx)
    mid = field.shape[0] // 2
    return np.where((field > 0) & (spots != spots[mid, k, mid]), -0.5, field)


def parts(field, c, y):
    x, h = c[:, None, None], y[None, :, None]
    split = x - seam(y)[None, :, None]
    # Lightning has opened the seam: wide at the top, a crack at the foot.
    gape = 0.35 + 0.55 * np.clip((h - 20) / 250, 0, 1)
    field = np.minimum(field, np.maximum(np.abs(split) - gape, field - 2.6))
    field = np.minimum(field, h - LOW)
    return {"left": np.minimum(field, -split), "right": np.minimum(field, split)}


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


def skin(field, c, y, dx, most, blur=0.4):
    """The surface of one part, closed on all sides, with normals that follow the carved rock."""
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
    return pos, rock.slopes(field, pos, c, y, dx, blur), tri


def creased(pos, nor, tri, most=27):
    """Broken edges stay sharp: where a face turns far from the rock's own slope, its corners take the face's."""
    a, b, d = pos[tri[:, 0]], pos[tri[:, 1]], pos[tri[:, 2]]
    flat = np.cross(b - a, d - a)
    flat /= np.maximum(np.linalg.norm(flat, axis=1, keepdims=True), 1e-9)
    corner = nor[tri]
    keep = (corner * flat[:, None]).sum(2) > np.cos(np.radians(most))
    corner = np.where(keep[..., None], corner, flat[:, None])
    every = np.concatenate([pos[tri].reshape(-1, 3), np.round(corner.reshape(-1, 3), 3)], 1).astype(np.float32)
    rows, back = np.unique(every, axis=0, return_inverse=True)
    n = rows[:, 3:] / np.linalg.norm(rows[:, 3:], axis=1, keepdims=True)
    return rows[:, :3].copy(), n.astype(np.float32), back.reshape(-1, 3).astype(np.uint32)


def crack(field, c, y, dx):
    """The dark seam: a strip down in the open cleft on both sides, and up the torn face where one half is gone."""
    pos, nor, uv, tri = [], [], [], []
    def strip(rows):
        first = len(pos)
        for a, b, n, h in rows:
            pos.extend([a, b])
            nor.extend([n, n])
            uv.extend([(0, h / TOP), (1, h / TOP)])
        for k in range(len(rows) - 1):
            i = first + 2 * k
            tri.extend([(i, i + 2, i + 1), (i + 1, i + 2, i + 3)])
    at = lambda v: int(np.clip(round((v - c[0]) / dx), 0, len(c) - 1))
    steps = np.append(np.arange(0.0, TOP - 14, 6.0), TOP - 14)
    rows = {-1: [], 1: [], 0: []}
    for h in steps:
        k = int((h - y[0]) / dx)
        x = float(seam(h))
        left, right = field[at(x - 1.6), k] > 0, field[at(x + 1.6), k] > 0
        wide = 0.45 + 0.6 * np.clip((h - 20) / 250, 0, 1)
        if left.any() and right.any() and h < 124:
            both = np.flatnonzero(left & right) if (left & right).any() else np.flatnonzero(right)
            for side, z in ((-1, c[both[0]]), (1, c[both[-1]])):
                z = z - side * 1.0
                rows[side].append(((x - wide * side, h, z), (x + wide * side, h, z), (0, 0, side), h))
        elif h > 130:
            # On the torn face, wandering as it climbs, always just clear of the stone beside it.
            z = 2.6 * np.sin(h * 0.031 + 0.4) + 1.2 * np.sin(h * 0.12)
            near = field[at(-4.2):, max(0, k - int(3 / dx)):k + int(3 / dx), at(z - wide):at(z + wide) + 1] > 0
            if near.any() and not near[0].any():
                x = float(c[at(-4.2) + np.where(near.any(0), near.argmax(0), 999).min()]) - 0.25
                rows[0].append(((x, h, z - wide), (x, h, z + wide), (-1, 0, 0), h))
    for side in rows.values():
        if len(side) > 1:
            strip(side)
    return np.array(pos, np.float32), np.array(nor, np.float32), np.array(uv, np.float32), np.array(tri, np.uint32)


def read(path):
    blob = Path(path).read_bytes()
    n = struct.unpack("<I", blob[12:16])[0]
    return json.loads(blob[20:20 + n]), blob[28 + n:]


def write(path, head, blob, given):
    """`path` again with other meshes in its nodes. Nodes, materials and the collision mesh stay as they are."""
    blob = bytearray(blob)
    def add(data, kind, target):
        blob.extend(b"\0" * (-len(blob) % 4))
        head["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": data.nbytes, "target": target})
        row = {"bufferView": len(head["bufferViews"]) - 1, "componentType": 5125 if target == 34963 else 5126, "count": data.size if kind == "SCALAR" else len(data), "type": kind}
        if kind == "VEC3":
            row.update(min=data.min(0).tolist(), max=data.max(0).tolist())
        head["accessors"].append(row)
        blob.extend(data.tobytes())
        return len(head["accessors"]) - 1
    slots = {m["name"]: i for i, m in enumerate(head["materials"])}
    for node in head["nodes"]:
        if node.get("name") not in given:
            continue
        slot, pos, nor, tri, uv = given[node["name"]]
        pos = pos - np.array(node.get("translation", (0, 0, 0)), np.float32)
        at = {"POSITION": add(pos, "VEC3", 34962), "NORMAL": add(nor, "VEC3", 34962)}
        if uv is not None:
            at["TEXCOORD_0"] = add(uv, "VEC2", 34962)
        at["COLOR_0"] = add(np.full((len(pos), 4), (0.9, 0.9, 0.9, 1.0) if slot == "elastomer" else (0.06, 0.05, 0.10, 1.0), np.float32), "VEC4", 34962)
        head["meshes"][node["mesh"]]["primitives"] = [{"attributes": at, "indices": add(tri.astype(np.uint32).ravel(), "SCALAR", 34963), "material": slots[slot]}]
    # Only what is still used is kept.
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


def make(out, dx=0.5):
    field, c, y, _ = carve(dx)
    field = whole(field, dx)
    given = {}
    low = []
    for name, part in parts(field, c, y).items():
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
    pos, nor, uv, tri = crack(field, c, y, dx)
    given["landmark_spire_crack"] = ("strike_glass", pos, nor, tri, uv)
    write(out / "landmark_spire.glb", *read(out / "landmark_spire.glb"), given)
    points = np.concatenate([g[1] for g in given.values() if g[0] == "elastomer"])
    out_m = np.hypot(points[:, 0], points[:, 2])
    low = points[:, 1] < 6
    print("farthest out: %.2f m at the foot, %.2f m up to %d m, %.2f m above" % (out_m[low].max(), out_m[~low & (points[:, 1] < LOWER)].max(), LOWER, out_m.max()))
    half = np.minimum(field, y[None, :, None] - LOW)[::2, ::2, ::2]
    for name, most in (("mid", MID), ("far", FAR)):
        pos, nor, tri = creased(*skin(half, c[::2], y[::2], dx * 2, most, 1.4), 60)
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
    dx = float(sys.argv[2]) if len(sys.argv) > 2 else 0.5
    if sys.argv[1] == "make":
        field = make(Path(sys.argv[3]) if len(sys.argv) > 3 else OUT, dx)
    elif sys.argv[1] == "outline":
        outline(OUT / "landmark_spire.glb")
    else:
        field = whole(carve(dx, int(sys.argv[3]) if len(sys.argv) > 3 else SEED)[0], dx)
        peek(field, sys.argv[1])
