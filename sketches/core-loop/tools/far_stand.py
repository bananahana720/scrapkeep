"""Where the pillars of World 3 stand: `far_stand.py` counts them, far_bundle.py writes them into the parks' far land.

Five rows into the depth. Pillars stand in groups that share a foot, tallest in the middle, with open air between
the groups. None comes closer than 300 m to a road, and no two of a kind stand side by side.
"""
import struct
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent.parent
KINDS = ["tower", "blade", "table", "needle", "twins", "steps", "stub", "wall"]
ROAD_M = 300.0
CLOUD = -34.0  # the calm top of the cloud under the parks
# from, to, groups, in a group, scale from, to
ROWS = [(560, 900, 8, (1, 3), 0.62, 0.95), (1050, 1500, 8, (2, 4), 0.85, 1.25), (1800, 2500, 8, (2, 5), 1.1, 1.55),
        (2900, 3800, 7, (2, 5), 1.4, 1.9), (4500, 6200, 7, (2, 5), 1.9, 2.6)]
PARKS = {"park_islands": 41, "park_crown": 87}
# Seen from a place, a stretch of sky stays empty: x, z, heading as the game counts it (0 looks to +z), degrees to either side.
CALM = {"park_crown": (0, -650, 0, 18.5)}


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


def roads(park):
    b = unpacked(HERE / "assets/park" / park / "graph.bin")
    _, n, _, k, _, _ = struct.unpack_from("<4I2i", b, 4)
    at = 28
    for _ in range(k):
        at += 4 + struct.unpack_from("<I", b, at)[0]
    x, _, z, kind = [np.frombuffer(b, t, n, at + 4 * n * i) for i, t in enumerate(("<f4", "<f4", "<f4", "<i4"))]
    line = (kind & 2) > 0
    return np.stack([x[line], z[line]], 1)[::4]


def stand(park, seed):
    rng = np.random.default_rng(seed)
    road = roads(park)
    out = []
    def free(x, z, scale):
        if np.hypot(road[:, 0] - x, road[:, 1] - z).min() < ROAD_M + 45 * scale:
            return False
        return calm(x, z) and all(np.hypot(x - o[1], z - o[3]) > 46 * (scale + o[5]) for o in out)
    def calm(x, z):
        if park not in CALM:
            return True
        x0, z0, way, side = CALM[park]
        off = np.degrees(np.arctan2(x - x0, z - z0)) - way
        return abs((off + 180) % 360 - 180) > side
    def kind_for(x, z, scale, choice):
        near = {o[0] for o in out if np.hypot(x - o[1], z - o[3]) < 420 * scale}
        left = [k for k in choice if k not in near] or choice
        return int(rng.choice(left))
    for first, last, groups, count, small, large in ROWS:
        turn = rng.uniform(0, 360)
        for g in range(groups):
            for _ in range(60):
                way = np.radians(turn + (g + rng.uniform(-0.38, 0.38)) * 360 / groups)
                far = rng.uniform(first, last)
                cx, cz = np.sin(way) * far, -np.cos(way) * far
                scale = rng.uniform(small, large)
                if free(cx, cz, scale):
                    break
            else:
                continue
            many = rng.integers(count[0], count[1] + 1)
            for i in range(many):
                for _ in range(30):
                    s = scale * (1.0 if i == 0 else rng.uniform(0.62, 0.95))
                    a, r = rng.uniform(0, 2 * np.pi), 0 if i == 0 else rng.uniform(75, 150) * scale
                    x, z = cx + np.sin(a) * r, cz + np.cos(a) * r
                    if free(x, z, s):
                        kind = kind_for(x, z, s, [0, 1, 2, 4, 5, 7, 2, 5, 7] if i == 0 else [0, 3, 5, 6, 6, 7])
                        out.append((kind, x, CLOUD - rng.uniform(0, 26) * s, z, rng.uniform(0, 360), s, rng.uniform(0.72, 1.04)))
                        break
    return np.array(out, np.float32)


if __name__ == "__main__":
    for name, start in PARKS.items():
        rows = stand(name, start)
        far = np.hypot(rows[:, 1], rows[:, 3])
        print(name, len(rows), "pillars, nearest", round(float(far.min())), [int(((far >= a - 150) & (far < b + 250)).sum()) for a, b, *_ in ROWS])
