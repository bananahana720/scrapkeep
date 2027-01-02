"""Where the pillars of World 3 stand: `far_stand.py` counts them, far_bundle.py writes them into the parks' far land.

Five rows into the depth. Pillars stand in groups that share a foot, tallest in the middle, with open air between
the groups. None comes near a deck or a way a ball can fly, and no two of a kind stand side by side.
"""
import struct
from pathlib import Path

import numpy as np
from scipy.spatial import ConvexHull

HERE = Path(__file__).resolve().parent.parent
KINDS = ["tower", "blade", "table", "needle", "twins", "steps", "stub", "wall"]
OPEN_M = 160.0  # between a pillar and all decks with the straight lines between them
HALF_M = 50.0  # half a pillar of scale 1
CLOUD = -34.0  # the calm top of the cloud under the parks
# from, to, groups, in a group, scale from, to
ROWS = [(560, 900, 8, (1, 3), 0.62, 0.95), (1050, 1500, 8, (2, 4), 0.85, 1.25), (1800, 2500, 8, (2, 5), 1.1, 1.55),
        (2900, 3800, 7, (2, 5), 1.4, 1.9), (4500, 6200, 7, (2, 5), 1.9, 2.6)]
PARKS = {"park_islands": 41, "park_crown": 87}
# Seen from a place, a stretch of sky stays empty: x, z, heading as the game counts it (0 looks to +z), degrees to either side.
CALM = {"park_crown": (0, -650, 0, 18.5), "park_islands": (0, -704, 0, 14.5)}
# What the first look of a run finds: from the same place, groups to the left (+) and right (-) that lead inward, one side
# closer than the other. Heading, metres, scale of the tallest, how many. Up to LOOK_SIDE nothing nearer than LOOK_M mixes in.
LOOK = {"park_islands": [(43, 1180, 1.55, 4), (29, 2000, 1.6, 3), (20.5, 3100, 1.7, 4),
                         (-38, 1750, 1.6, 3), (-26, 2750, 1.75, 4), (-19, 4000, 1.8, 3)]}
LOOK_SIDE, LOOK_M = 53, 4400
# The low table that carries the mine far behind the Hanging Isle's first lip, as a row of stand(), and near which pillar
# and how far beside its middle water falls (tools/far_signs.py).
MINE = (2, 352.0, -72.0, -1066.0, 20.7, 0.9, 0.8)
FALL = (533.0, -660.0, 16.0)
# What stands straight ahead at the far end of the Hanging Isle's bowl: a peak, its shoulder and a needle behind them. From
# the first lip the fins and the landmark hide them, so CALM holds. They are three of a far group that stands behind others,
# by their place in stand(), and two others are a little smaller, so the view from the bowl costs what it did.
PEAK = {73: (0, -12.0, -40.0, 1196.0, 200.0, 1.1, 1.04), 74: (7, -98.0, -42.0, 1228.0, 15.0, 1.1, 1.0),
        71: (3, -84.0, -44.0, 1700.0, 40.0, 0.9, 1.0)}
SMALLER = {7: (5, 1.53), 17: (7, 1.13)}


def unpacked(path):
    import zstandard
    blob = path.read_bytes()
    _, _, size, total = struct.unpack("<4sIII", blob[:16])
    n = total // size + 1
    lengths = struct.unpack(f"<{n}I", blob[16:16 + 4 * n])
    at, out, d = 16 + 4 * n, [], zstandard.ZstdDecompressor()
    for length in lengths:
        out.append(d.decompress(blob[at:at + length], max_output_size=size))
        at += length
    return b"".join(out)[:total]


def flown(park):
    """The outline round all decks as edges: no straight way from deck to deck leaves it. Nodes on the ground under them do not count."""
    b = unpacked(HERE / "assets/park" / park / "graph.bin")
    _, n, _, k, _, _ = struct.unpack_from("<4I2i", b, 4)
    at = 28
    for _ in range(k):
        at += 4 + struct.unpack_from("<I", b, at)[0]
    x, y, z = [np.frombuffer(b, "<f4", n, at + 4 * n * i) for i in range(3)]
    return ConvexHull(np.stack([x, z], 1)[y > 12]).equations


def clearance(edges, x, z, scale):
    """Metres of open air between a pillar's side and the nearest deck or way between decks."""
    return (edges[:, :2] @ (x, z) + edges[:, 2]).max() - HALF_M * scale


def stand(park, seed):
    rng = np.random.default_rng(seed)
    edges = flown(park)
    out = []
    def free(x, z, scale):
        return clearance(edges, x, z, scale) > OPEN_M and calm(x, z) and all(np.hypot(x - o[1], z - o[3]) > 46 * (scale + o[5]) for o in out)
    def calm(x, z):
        if park not in CALM:
            return True
        x0, z0, way, side = CALM[park]
        off = abs((np.degrees(np.arctan2(x - x0, z - z0)) - way + 180) % 360 - 180)
        return off > side and (looked or off > LOOK_SIDE or np.hypot(x - x0, z - z0) > LOOK_M)
    def kind_for(x, z, scale, choice):
        near = {o[0] for o in out if np.hypot(x - o[1], z - o[3]) < 420 * scale}
        left = [k for k in choice if k not in near] or choice
        return int(rng.choice(left))
    def group(cx, cz, scale, many, wide=(75, 150)):
        for i in range(many):
            for _ in range(30):
                s = scale * (1.0 if i == 0 else rng.uniform(0.62, 0.95))
                a, r = rng.uniform(0, 2 * np.pi), 0 if i == 0 else rng.uniform(*wide) * scale
                x, z = cx + np.sin(a) * r, cz + np.cos(a) * r
                if free(x, z, s):
                    kind = kind_for(x, z, s, [0, 1, 2, 4, 5, 7, 2, 5, 7] if i == 0 else [0, 3, 5, 6, 6, 7])
                    out.append((kind, x, CLOUD - rng.uniform(0, 26) * s, z, rng.uniform(0, 360), s, rng.uniform(0.72, 1.04)))
                    break
    looked = True
    for way, far, scale, many in LOOK.get(park, []):
        x0, z0 = CALM[park][:2]
        group(x0 + np.sin(np.radians(way)) * far, z0 + np.cos(np.radians(way)) * far, scale, many)
    looked = park not in LOOK
    for first, last, groups, count, small, large in ROWS:
        turn = rng.uniform(0, 360)
        for g in range(groups):
            for _ in range(60):
                way = np.radians(turn + (g + rng.uniform(-0.38, 0.38)) * 360 / groups)
                far = rng.uniform(first, last)
                cx, cz = np.sin(way) * far, -np.cos(way) * far
                scale = rng.uniform(small, large)
                if free(cx, cz, scale):
                    group(cx, cz, scale, rng.integers(count[0], count[1] + 1))
                    break
    if park == "park_islands":
        out.append(MINE)
        for i, row in PEAK.items():
            assert out[i][0] == row[0], "the groups moved: pick three hidden ones again"
            out[i] = row
        for i, (kind, scale) in SMALLER.items():
            assert out[i][0] == kind, "the groups moved: pick two near ones again"
            out[i] = (*out[i][:5], scale, out[i][6])
    return np.array(out, np.float32)


if __name__ == "__main__":
    for name, start in PARKS.items():
        rows = stand(name, start)
        far = np.hypot(rows[:, 1], rows[:, 3])
        air = min(clearance(flown(name), r[1], r[3], r[5]) for r in rows)
        print(name, len(rows), "pillars, nearest", round(float(far.min())), "open air to the decks", round(float(air)), [int(((far >= a - 150) & (far < b + 250)).sum()) for a, b, *_ in ROWS])
