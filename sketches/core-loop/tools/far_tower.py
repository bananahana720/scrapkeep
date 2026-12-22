"""The dead clock towers behind the last boss: `far_tower.py` writes assets/far/towers_0.glb.

Three square towers of cut stone that stand in the cloud, 250 m high. Their clocks stopped at different hours, one has
lost its roof and one a whole corner. UV x tells the shader what still shines: 1 a lit window, 0.5 a clock's face.
"""
from pathlib import Path

import numpy as np

from far_land import write_glb

OUT = Path(__file__).resolve().parent.parent / "assets" / "far" / "towers_0.glb"
FOOT = -90.0


class Body:
    def __init__(self):
        self.pos, self.nor, self.tri, self.uv, self.n = [], [], [], [], 0

    def face(self, points, glow=0.0):
        """A flat fan, its points anticlockwise seen from outside."""
        p = np.array(points, np.float64)
        n = np.cross(p[1] - p[0], p[2] - p[0])
        n /= max(np.linalg.norm(n), 1e-9)
        self.pos.append(p)
        self.nor.append(np.repeat(n[None], len(p), 0))
        self.uv.append(np.repeat([[glow, 0.0]], len(p), 0))
        self.tri.append(np.array([[0, i, i + 1] for i in range(1, len(p) - 1)]) + self.n)
        self.n += len(p)

    def block(self, x, z, low, high, a, b, c=None, d=None):
        """A square body, half widths a, b at its foot and c, d at its head."""
        c, d = a if c is None else c, b if d is None else d
        q = [(x - a, low, z - b), (x + a, low, z - b), (x + a, low, z + b), (x - a, low, z + b),
             (x - c, high, z - d), (x + c, high, z - d), (x + c, high, z + d), (x - c, high, z + d)]
        for i in range(4):
            j = (i + 1) % 4
            self.face([q[i], q[i + 4], q[j + 4], q[j]])
        self.face([q[7], q[6], q[5], q[4]])

    def on_wall(self, side, away, points, glow=0.0):
        """Points across and up on one of the four walls, `away` metres from the middle."""
        s, c = np.sin(side * np.pi / 2), np.cos(side * np.pi / 2)
        self.face([(u * c + away * s, v, away * c - u * s) for u, v in points], glow)

    def done(self, x, z, turn, lean):
        p = np.concatenate(self.pos)
        n = np.concatenate(self.nor)
        t, k = np.radians(turn), np.radians(lean)
        m = np.array([[np.cos(t), 0, np.sin(t)], [0, 1, 0], [-np.sin(t), 0, np.cos(t)]]) @ np.array([[np.cos(k), -np.sin(k), 0], [np.sin(k), np.cos(k), 0], [0, 0, 1]])
        return p @ m.T + [x, 0, z], n @ m.T, np.concatenate(self.tri), np.concatenate(self.uv)


def disc(r, sides=20):
    a = 2 * np.pi * np.arange(sides) / sides
    return [(r * np.cos(t), r * np.sin(t)) for t in a]


def tower(seed, high, wide, hour, lost):
    rng = np.random.default_rng(seed)
    b = Body()
    b.block(0, 0, FOOT, 26, wide * 1.36, wide * 1.36, wide * 1.22, wide * 1.22)
    storeys = np.linspace(26, high * 0.70, 5)
    for i, (low, up) in enumerate(zip(storeys, storeys[1:])):
        w = wide * (1.10 - 0.035 * i)
        b.block(0, 0, low, up - 3, w, w, w * 0.98, w * 0.98)
        b.block(0, 0, up - 3, up, w * 1.07, w * 1.07)
    # Buttresses climb the corners and end at different heights.
    for i, (x, z) in enumerate(((-1, -1), (1, -1), (1, 1), (-1, 1))):
        up = high * rng.uniform(0.52, 0.72) if not (lost == "corner" and i == 1) else high * 0.33
        b.block(x * wide * 1.06, z * wide * 1.06, FOOT, up, wide * 0.24, wide * 0.24, wide * 0.17, wide * 0.17)
        b.block(x * wide * 1.06, z * wide * 1.06, up, up + 16, wide * 0.17, wide * 0.17, 0.4, 0.4)
    clock, w = high * 0.70, wide * 1.0
    room = clock + wide * 2.3
    b.block(0, 0, clock, room, w, w)
    b.block(0, 0, room, room + 5, w * 1.12, w * 1.12)
    for side in range(4):
        dead = lost == "corner" and side == 1
        ring, face = disc(wide * 0.84), disc(wide * 0.70)
        mid = clock + wide * 1.15
        b.on_wall(side, w + 1.2, [(u, v + mid) for u, v in ring])
        b.on_wall(side, w + 1.5, [(u, v + mid) for u, v in face], 0.0 if dead else 0.5)
        for turn, long, thick in ((hour * 30, 0.36, 1.7), (hour * 360, 0.58, 1.1)):
            t = np.radians(90 - turn)
            along, over = np.array([np.cos(t), np.sin(t)]), np.array([-np.sin(t), np.cos(t)])
            p = [-over * thick - along * 3, along * wide * long - over * thick * 0.5, along * wide * long + over * thick * 0.5, over * thick - along * 3]
            b.on_wall(side, w + 1.9, [(u, v + mid) for u, v in p])
        for i, (low, up) in enumerate(zip(storeys, storeys[1:])):
            for u in (-0.42, 0.0, 0.42):
                here = wide * (1.10 - 0.035 * i) + 0.35
                lit = 1.0 if rng.random() < 0.22 else 0.0
                x, tall, mid_y = u * wide, (up - low) * 0.42, (low + up) / 2
                b.on_wall(side, here, [(x - 1.7, mid_y - tall / 2), (x + 1.7, mid_y - tall / 2), (x + 1.7, mid_y + tall / 2 - 2), (x, mid_y + tall / 2), (x - 1.7, mid_y + tall / 2 - 2)], lit)
    # The belfry's piers and roof, as far as they still stand.
    for i, (x, z) in enumerate(((-1, -1), (1, -1), (1, 1), (-1, 1))):
        whole = not (lost == "roof" and i != 3 or lost == "corner" and i == 1)
        b.block(x * w * 0.80, z * w * 0.80, room + 5, room + (30 if whole else rng.uniform(8, 19)), w * 0.17, w * 0.17)
    if lost != "roof":
        b.block(0, 0, room + 30, room + 35, w * 1.06, w * 1.06)
        b.block(0, 0, room + 35, high * 1.22, w * 0.98, w * 0.98, 0.6, 0.6)
    return b


def main():
    # Seen from the arena they stand to either side of the low sun and one far behind: x, z, turn, lean.
    rows = [(tower(4, 250, 21, 10.4, "none"), 964, 1619, 24, 0.8), (tower(9, 215, 19, 4.75, "roof"), 2287, 229, -12, -1.6),
            (tower(15, 235, 20, 7.1, "corner"), -1842, 631, 38, 1.2)]
    parts, first = [], 0
    for body, x, z, turn, lean in rows:
        p, n, t, uv = body.done(x, z, turn, lean)
        parts.append((p, n, t + first, uv))
        first += len(p)
    mesh = [np.concatenate([q[i] for q in parts]).astype(k) for i, k in enumerate((np.float32, np.float32, np.uint32, np.float32))]
    write_glb(OUT, {"Towers": mesh})
    print(f"{OUT.name}: {len(mesh[2])} triangles")


if __name__ == "__main__":
    main()
