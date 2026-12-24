"""What the run has set going, far behind the Hanging Isle's first lip: `far_signs.py` writes assets/far/park_islands/signs_0.glb
(the mine) and signs_1.glb (the water).

A mine's headframe on a low table of rock of its own, whose wheel turns, and a thread of water off a shelf of a pillar
that stands there anyway. Both are found by looking, never pointed at: no glow and no sound. Run it after
tools/far_pillar.py and before tools/far_bundle.py, which hands on where frame and wheel stand.

"Frame" is in its own metres, x along the rope to the winding house, y up, z the axle. "Wheel" lies round its axle.
"Fall" is a line down the water's middle in the park's metres, twice, with UV x telling the side and UV y the metres
fallen: the shader spreads it across the view.
"""
import json
import struct
from pathlib import Path

import numpy as np

import far_stand
from far_land import write_glb

FAR = Path(__file__).resolve().parent.parent / "assets" / "far"
PARK = "park_islands"
OUT = FAR / PARK
LIP = (30.0, -612.0)  # where one stands and looks back
# The wheel shows its face to the lip, turned a little so that it has depth.
TURN = np.degrees(np.arctan2(LIP[0] - far_stand.MINE[1], LIP[1] - far_stand.MINE[3])) + 16.0
SHAFT = -13.0  # where on its table the shaft goes down, from the middle toward the winding house
HIGH = 33.0
WHEEL = 4.8


def mesh_of(path, name):
    """Points and triangles of one mesh of a plain model file."""
    b = path.read_bytes()
    long = struct.unpack_from("<I", b, 12)[0]
    head, body = json.loads(b[20:20 + long]), b[28 + long:]
    part = next(m for m in head["meshes"] if m["name"] == name)["primitives"][0]
    def read(i, kind, numbers):
        a = head["accessors"][i]
        return np.frombuffer(body, kind, a["count"] * numbers, head["bufferViews"][a["bufferView"]]["byteOffset"]).reshape(-1, 3)
    return read(part["attributes"]["POSITION"], "<f4", 3).astype(float), read(part["indices"], "<u4", 1)


def rock(row, level):
    """A pillar as it stands in the park: points and triangles."""
    kind, x, y, z, yaw, size, tall = row
    p, tri = mesh_of(FAR / "pillars" / f"{far_stand.KINDS[int(kind)]}_{level}.glb", "Pillar")
    t = np.radians(yaw)
    p = p * [size, size * tall, size]
    return np.stack([p[:, 0] * np.cos(t) + p[:, 2] * np.sin(t), p[:, 1], -p[:, 0] * np.sin(t) + p[:, 2] * np.cos(t)], 1) + [x, y, z], tri


def nearest(p, tri, u, v, to, at):
    """The largest `to` of the stone over each place `at`, looking along `to`. u, v and to are directions."""
    a, b, c = (np.stack([p[tri[:, i]] @ u, p[tri[:, i]] @ v], 1) for i in range(3))
    deep = np.stack([p[tri[:, i]] @ to for i in range(3)], 1)
    whole = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0])
    out = np.full(len(at), -np.inf)
    good = np.abs(whole) > 1e-9
    a, b, c, deep, whole = a[good], b[good], c[good], deep[good], whole[good]
    for i, q in enumerate(at):
        s = ((q[0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (q[1] - a[:, 1]) * (c[:, 0] - a[:, 0])) / whole
        t = ((b[:, 0] - a[:, 0]) * (q[1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (q[0] - a[:, 0])) / whole
        hit = (s >= 0) & (t >= 0) & (s + t <= 1)
        if hit.any():
            out[i] = (deep[hit, 0] * (1 - s - t)[hit] + deep[hit, 1] * s[hit] + deep[hit, 2] * t[hit]).max()
    return out


class Body:
    def __init__(self):
        self.pos, self.nor, self.uv, self.tri, self.n = [], [], [], [], 0

    def face(self, points, tone=0.0):
        p = np.array(points, float)
        n = np.cross(p[1] - p[0], p[2] - p[0])
        self.pos.append(p)
        self.nor.append(np.repeat(n[None] / np.linalg.norm(n), len(p), 0))
        self.uv.append(np.repeat([[tone, 0.0]], len(p), 0))
        self.tri.append(np.array([[0, i, i + 1] for i in range(1, len(p) - 1)]) + self.n)
        self.n += len(p)

    def beam(self, a, b, thick, deep=None, tone=0.0):
        a, b = np.array(a, float), np.array(b, float)
        way = (b - a) / np.linalg.norm(b - a)
        side = np.cross(way, (0, 0, 1) if abs(way[2]) < 0.9 else (0, 1, 0))
        side *= thick / 2 / np.linalg.norm(side)
        over = np.cross(way, side)
        over *= (deep or thick) / 2 / np.linalg.norm(over)
        ring = [side + over, side - over, -side - over, -side + over]
        for p, q in zip(ring, ring[1:] + ring[:1]):
            self.face([a + p, b + p, b + q, a + q], tone)
        self.face([a + r for r in ring], tone)
        self.face([b + r for r in ring[::-1]], tone)

    def house(self, x0, x1, z0, z1, low, eaves, ridge, tone):
        """Walls and a roof whose ridge runs along x."""
        mid = (z0 + z1) / 2
        self.face([(x0, low, z1), (x1, low, z1), (x1, eaves, z1), (x0, eaves, z1)], tone)
        self.face([(x1, low, z0), (x0, low, z0), (x0, eaves, z0), (x1, eaves, z0)], tone)
        self.face([(x1, low, z1), (x1, low, z0), (x1, eaves, z0), (x1, ridge, mid), (x1, eaves, z1)], tone)
        self.face([(x0, low, z0), (x0, low, z1), (x0, eaves, z1), (x0, ridge, mid), (x0, eaves, z0)], tone)
        o = 0.7
        self.face([(x0 - o, eaves - 0.4, z1 + o), (x1 + o, eaves - 0.4, z1 + o), (x1 + o, ridge + 0.3, mid), (x0 - o, ridge + 0.3, mid)], 0.5)
        self.face([(x1 + o, eaves - 0.4, z0 - o), (x0 - o, eaves - 0.4, z0 - o), (x0 - o, ridge + 0.3, mid), (x1 + o, ridge + 0.3, mid)], 0.5)

    def done(self):
        return [np.concatenate(self.pos).astype(np.float32), np.concatenate(self.nor).astype(np.float32),
                np.concatenate(self.tri).astype(np.uint32), np.concatenate(self.uv).astype(np.float32)]


def frame(ground):
    """`ground` gives the height of the rock at x, z."""
    b, s = Body(), SHAFT
    foot, head = np.array([5.6, 4.6]), np.array([2.5, 2.5])
    def leg(i, j, up):
        w = foot + (head - foot) * up
        return s + i * w[0], up * HIGH, j * w[1]
    for i in (-1, 1):
        for j in (-1, 1):
            x, _, z = leg(i, j, 0.0)
            b.beam((x + i * 0.3, ground(x, z) - 3.0, z + j * 0.2), leg(i, j, 1.0), 1.0)
    storeys = [0.0, 0.27, 0.51, 0.72, 0.89, 1.0]
    for k, (low, up) in enumerate(zip(storeys, storeys[1:])):
        for m in (-1, 1):
            t = m if k % 2 else -m
            b.beam(leg(-t, m, low), leg(t, m, up), 0.5)
            b.beam(leg(m, -t, low), leg(m, t, up), 0.5)
            b.beam(leg(-1, m, up), leg(1, m, up), 0.6)
            b.beam(leg(m, -1, up), leg(m, 1, up), 0.6)
    # The deck under the wheel, its bearings, and the two long legs that take the pull of the rope.
    b.beam((s - 5.0, HIGH + 0.3, 0), (s + 5.0, HIGH + 0.3, 0), 0.6, 7.0)
    axle = HIGH + 0.6 + WHEEL + 0.5
    for j in (-1, 1):
        for i in (-1, 1):
            b.beam((s + i * 3.4, HIGH + 0.4, j * 1.5), (s + i * 0.3, axle, j * 1.5), 0.6)
        x, z = s + 19.0, j * 4.6
        b.beam((x, ground(x, z) - 3.0, z), (s + 2.6, HIGH - 0.6, j * 2.5), 1.15)
    for up in (0.2, 0.42, 0.63, 0.82):
        x, y, z = s + 19.0 + (2.6 - 19.0) * up, up * (HIGH - 0.6), 4.6 + (2.5 - 4.6) * up
        b.beam((x, y, -z), (x, y, z), 0.55)
    b.beam((s - 0.6, axle, 0), (s + 0.6, axle, 0), 0.8, 3.4)
    # The rope runs over the wheel, down the shaft on one side and to the winding house on the other.
    b.beam((s - WHEEL, axle, 0), (s - WHEEL, ground(s, 0), 0), 0.42)
    b.beam((s + WHEEL * 0.62, axle + WHEEL * 0.78, 0), (s + 25.0, ground(s + 25, 0) + 4.0, 0), 0.42)
    low = min(ground(s + x, z) for x in (22, 33) for z in (-4, 4)) - 3.0
    top = ground(s + 27, 0)
    b.house(s + 22.5, s + 33.0, -4.4, 4.4, low, top + 6.0, top + 9.5, 1.0)
    b.beam((s + 30.5, low, -2.6), (s + 30.5, top + 16.0, -2.6), 1.7, 1.7, 1.0)
    b.house(s - 7.0, s + 6.5, -5.4, 5.4, min(ground(s - 6, 0), ground(s + 6, 0)) - 4.0, ground(s, 0) + 4.6, ground(s, 0) + 7.0, 1.0)
    return b.done(), (s, axle, 0.0)


def wheel():
    b, sides = Body(), 28
    around = lambda r, k, n: (r * np.cos(2 * np.pi * k / n), r * np.sin(2 * np.pi * k / n))
    for k in range(sides):
        for a, c in ((WHEEL, WHEEL - 0.75),):
            p, q, r, t = around(a, k, sides), around(a, k + 1, sides), around(c, k + 1, sides), around(c, k, sides)
            for z in (0.4, -0.4):
                ring = [(*p, z), (*q, z), (*r, z), (*t, z)]
                b.face(ring if z > 0 else ring[::-1])
            b.face([(*p, -0.4), (*q, -0.4), (*q, 0.4), (*p, 0.4)])
            b.face([(*r, -0.4), (*t, -0.4), (*t, 0.4), (*r, 0.4)])
    for k in range(6):
        b.beam((0.3 * np.cos(np.pi * k / 3), 0.3 * np.sin(np.pi * k / 3), 0), (*around(WHEEL - 0.5, k, 6), 0), 0.5, 0.45)
    b.beam((0, 0, -0.8), (0, 0, 0.8), 1.5)
    return b.done()


def poses():
    """How frame and wheel stand in the park, as Transform3D takes its numbers. The frame's y 0 is the park's own height at the shaft."""
    t = np.radians(TURN)
    c, s = np.cos(t), np.sin(t)
    _, x, _, z, *_ = far_stand.MINE
    turn = [c, 0, s, 0, 1, 0, -s, 0, c]
    y = float(level_at(SHAFT, 0.0))
    axle = HIGH + 0.6 + WHEEL + 0.5
    return [turn + [x, y, z], turn + [x + SHAFT * c, y + axle, z - SHAFT * s]]


_top = {}
_mine = rock(far_stand.MINE, 0)


def level_at(x, z):
    """Height of the mine's table in the park at the frame's x, z."""
    if (x, z) not in _top:
        t = np.radians(TURN)
        at = (far_stand.MINE[1] + x * np.cos(t) + z * np.sin(t), far_stand.MINE[3] - x * np.sin(t) + z * np.cos(t))
        _top[x, z] = nearest(*_mine, np.array([1.0, 0, 0]), np.array([0, 0, 1.0]), np.array([0, 1.0, 0]), [at])[0]
    return _top[x, z]


def fall():
    """From a shelf's edge down the face the lip sees, over a mossy step and into the cloud."""
    x, z, off = far_stand.FALL
    row = min(far_stand.stand(PARK, far_stand.PARKS[PARK]), key=lambda r: np.hypot(r[1] - x, r[3] - z))
    to = np.array([LIP[0] - row[1], 0, LIP[1] - row[3]])
    to /= np.linalg.norm(to)
    u, up = np.array([to[2], 0, -to[0]]), np.array([0, 1.0, 0])
    mid = np.array([row[1], 0, row[3]]) @ u
    levels = np.arange(-24.0, 120.0, 1.0)
    # Clear of the stone at both distances' shapes.
    face = np.maximum(*[nearest(*rock(row, level), u, up, to, [(mid + off, y) for y in levels]) for level in (0, 1)])
    brow = np.flatnonzero(np.isfinite(face)).max()
    out = np.maximum.accumulate(face[: brow + 1][::-1])
    drop = levels[brow] - levels[: brow + 1][::-1]
    deep = np.maximum(out[0] + 0.35 * np.sqrt(drop), out) + 0.8
    line = u * (mid + off) + np.outer(deep, to) + np.outer(levels[brow] + 0.6 - drop, up)
    n = len(line)
    print(f"water off {row[1]:.0f}, {row[3]:.0f} at {off:.0f} m from its middle, from {levels[brow]:.0f} m, {np.hypot(*(line[0, [0, 2]] - LIP)):.0f} m from the lip")
    pos = np.repeat(line, 2, 0).astype(np.float32)
    uv = np.stack([np.tile([-1.0, 1.0], n), np.repeat(drop, 2)], 1).astype(np.float32)
    tri = np.concatenate([[(2 * i, 2 * i + 1, 2 * i + 2), (2 * i + 1, 2 * i + 3, 2 * i + 2)] for i in range(n - 1)]).astype(np.uint32)
    return [pos, np.repeat(to[None], 2 * n, 0).astype(np.float32), tri, uv]


def main():
    y = level_at(SHAFT, 0.0)
    body, axle = frame(lambda x, z: level_at(x, z) - y)
    OUT.mkdir(exist_ok=True)
    for i, parts in enumerate(({"Frame": body, "Wheel": wheel()}, {"Fall": fall()})):
        write_glb(OUT / f"signs_{i}.glb", parts)
        print(f"signs_{i}.glb:", ", ".join(f"{k} {len(v[2])} triangles" for k, v in parts.items()))
    print(f"rock at {y:.0f} m, axle at {y + axle[1]:.0f} m")


if __name__ == "__main__":
    main()
