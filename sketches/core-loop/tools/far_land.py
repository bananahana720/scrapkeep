"""Make the land beyond a park's edge, once, offline.

  python far_land.py <world> [--quick]      worlds: plateau, mine, high
  python far_land.py high --close           only the hills across the near ring's edge

Beds of hard and soft rock are laid down, a river and its side streams cut into
them, and every slope fails back to the angle its bed can hold. Hard beds stand
as cliffs, soft ones and fallen rubble lie at 30 to 38 degrees. A coarse grid
24.6 km wide is worn first, then a fine one of 6.1 km around the park.
Triangles go where the height error seen from the park is largest.

Needs numpy, scipy, numba, pillow and zstandard. Writes a GLB for the world, one
collar per park that meets the park's own rim, and the maps the shader reads.
"""

import json
import struct
import re
import sys
import time
from pathlib import Path

import numpy as np
import zstandard
from PIL import Image
from scipy import ndimage

from far_import import settings
from far_land_kernels import fail, gather, horizon, incise, route, steepest, triangulate

HERE = Path(__file__).resolve().parent.parent
OUT = HERE / "assets" / "far"
PARK = 800.0      # half width of a park's ground
JOIN = 1400.0     # a collar reaches from the rim to here
NEAR = 3072.0     # half width of the fine grid
WIDE = 12288.0    # half width of the coarse grid
LEVEL = 2500.0    # beds dip less and less beyond this


# ---------------------------------------------------------------- noise

def value_noise(rng, x, y, cell):
    n = 256
    table = rng.standard_normal((n, n)).astype(np.float32)
    gx, gy = x / cell, y / cell
    ix, iy = np.floor(gx).astype(np.int64), np.floor(gy).astype(np.int64)
    fx, fy = gx - ix, gy - iy
    fx = fx * fx * fx * (fx * (fx * 6 - 15) + 10)
    fy = fy * fy * fy * (fy * (fy * 6 - 15) + 10)
    a = table[iy % n, ix % n]
    b = table[iy % n, (ix + 1) % n]
    c = table[(iy + 1) % n, ix % n]
    d = table[(iy + 1) % n, (ix + 1) % n]
    return (a + (b - a) * fx) * (1 - fy) + (c + (d - c) * fx) * fy


def fbm(seed, x, y, cell, octaves=5, gain=0.5):
    rng = np.random.default_rng(seed)
    total, amp, norm = np.zeros_like(x, dtype=np.float32), 1.0, 0.0
    for k in range(octaves):
        a = 0.6 * (k + 1)
        rx, ry = x * np.cos(a) - y * np.sin(a), x * np.sin(a) + y * np.cos(a)
        total += amp * value_noise(rng, rx + 137.3 * k, ry - 71.9 * k, cell / 2.03 ** k)
        norm += amp * amp
        amp *= gain
    return total / np.sqrt(norm)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------- wear

def country_beds():
    """The bed table the near cliffs use, from src/core/rock_beds.gd: tops, hardness, dip and period."""
    text = (HERE / "src/core/rock_beds.gd").read_text()
    rows = re.findall(r'"height": ([\d.]+), "thickness": ([\d.]+), "hardness": ([\d.]+)', text)
    dip = re.search(r"DIP := Vector2\(([-\d.]+), ([-\d.]+)\)", text)
    period = re.search(r"PERIOD := ([\d.]+)", text)
    return (np.array([float(r[0]) for r in rows]), np.array([float(r[2]) for r in rows], np.float32),
            (float(dip[1]), float(dip[2])), float(period[1]))


class Beds:
    """Hardness against height above datum. Thick formations bend slowly along the land. The
    thin beds inside them are the country's own table where a world has one."""

    def __init__(self, rows, seed, country=None):
        self.rows, self.seed, self.country, self.lean = rows, seed, country, None

    def lie(self, x, z, up=0.0):
        """Where this grid stands, in a park's own metres. The dip levels out far away, as far_land.gdshader has it."""
        if self.country:
            (a, b), flat = self.country[2], np.sqrt(1 + (x * x + z * z) / LEVEL ** 2)
            self.lean = ((x * a + z * b) / flat + up).astype(np.float32)

    def hard(self, h, bend):
        z = h + bend
        edges = np.array([r[0] for r in self.rows], np.float32)
        value = np.array([r[1] for r in self.rows], np.float32)
        k = np.clip(np.searchsorted(edges, z.ravel(), side="right") - 1, 0, len(value) - 1)
        base = value[k].reshape(h.shape)
        if self.country:
            tops, value, _, period = self.country
            own = value[np.searchsorted(tops, np.mod(h + self.lean, period).ravel(), side="right") - 1].reshape(h.shape)
            return np.clip(0.55 * base + 0.5 * own, 0, 1)
        # Every thick bed is made of thin ones.
        thin = 0.5 + 0.5 * np.sin(z * 0.62 + 2.1 * np.sin(z * 0.171) + 1.3 * np.sin(z * 0.047))
        return np.clip(base + (thin - 0.5) * 0.5 * (0.35 + 0.65 * (1 - np.abs(2 * base - 1))), 0, 1)


def wear(h, dx, beds, bend, base, fixed, steps, dt, k_soft, seed, power=0.45, tick=1, slides=14, spring=25000.0):
    rng = np.random.default_rng(seed)
    debris = np.zeros_like(h)
    area = np.zeros_like(h)
    ny, nx = h.shape
    grain = ndimage.gaussian_filter(rng.standard_normal(h.shape).astype(np.float32), 1.1)
    grain *= 1.0 / grain.std()
    for step in range(steps):
        if step % tick == 0:
            jitter = rng.random(h.shape, np.float32)
            to, order, filled = route(h, base, jitter * dx * 0.05)
            to = steepest(filled.reshape(h.shape), to, dx, jitter)
        hard = beds.hard(h, bend)
        cover = np.clip(debris / 6.0, 0, 1)
        eff = hard * (1 - cover)
        area = incise(h, to, order, eff.astype(np.float32), dx, dt, k_soft, fixed, power, spring)
        for _ in range(slides):
            hard = beds.hard(h, bend)
            cover = np.clip(debris / 5.0, 0, 1)
            stand = 0.60 + 0.09 * grain + (3.6 + 0.9 * grain) * smooth(0.45, 0.8, hard) * (1 - cover)
            a, b = np.empty_like(h), np.empty_like(h)
            a[:], b[:] = h, debris
            fail(h, debris, np.maximum(stand, 0.42).astype(np.float32), dx, 0.085, fixed, a, b)
            h, debris = a, b
    return h, debris, area


def upsample(a, half_from, half_to, n, wander=None):
    dx_from = 2 * half_from / (a.shape[0] - 1)
    c = (np.linspace(-half_to, half_to, n) + half_from) / dx_from
    gy, gx = np.meshgrid(c, c, indexing="ij")
    if wander is not None:
        gx, gy = gx + wander[0] / dx_from, gy + wander[1] / dx_from
    return ndimage.map_coordinates(a, [gy, gx], order=3 if a.dtype == np.float32 else 1, mode="nearest").astype(np.float32)


# ---------------------------------------------------------------- parks

def read_gcpf(path):
    blob = Path(path).read_bytes()
    _, _, size, total = struct.unpack("<4sIII", blob[:16])
    n = total // size + 1
    lengths = struct.unpack(f"<{n}I", blob[16:16 + 4 * n])
    at, out, d = 16 + 4 * n, [], zstandard.ZstdDecompressor()
    for length in lengths:
        out.append(d.decompress(blob[at:at + length], max_output_size=size))
        at += length
    return np.frombuffer(b"".join(out)[:total], np.float32)


def park_heights(name):
    """The park's own ground and the strip around it, one sample a metre, 2048 wide."""
    where = HERE / "assets" / "park" / name
    ground = read_gcpf(where / "ground.bin").reshape(801, 801)
    apron = read_gcpf(where / "apron.bin")
    full = np.zeros((2048, 2048), np.float32)
    at = 0
    side = 2048 - 1601
    for j in range(2048):
        z = j - 1024
        if abs(z) > 800:
            full[j] = apron[at:at + 2048]
            at += 2048
            continue
        row = apron[at:at + side]
        at += side
        full[j, :224], full[j, 1825:] = row[:224], row[224:]
        f = (z + 800) / 2
        a, b = ground[int(f)], ground[min(int(f) + 1, 800)]
        full[j, 224:1825] = np.interp(np.arange(1601) / 2, np.arange(801), a + (b - a) * (f - int(f)))
    return full



# ---------------------------------------------------------------- worlds
# Heights are in the park's own metres, x east, z south to north in rows.

def path_distance(x, y, points):
    """Distance to a bent line and how far along it the nearest point lies (0 to 1)."""
    p = np.array(points, np.float32)
    seg = np.hypot(*(p[1:] - p[:-1]).T)
    along = np.concatenate([[0], np.cumsum(seg)]) / seg.sum()
    best = np.full(x.shape, 1e9, np.float32)
    at = np.zeros(x.shape, np.float32)
    for k in range(len(p) - 1):
        d = p[k + 1] - p[k]
        t = np.clip(((x - p[k, 0]) * d[0] + (y - p[k, 1]) * d[1]) / (d @ d), 0, 1)
        dist = np.hypot(x - p[k, 0] - t * d[0], y - p[k, 1] - t * d[1])
        near = dist < best
        best = np.where(near, dist, best)
        at = np.where(near, along[k] + t * (along[k + 1] - along[k]), at)
    return best.astype(np.float32), at.astype(np.float32)


def curve(points, n=24):
    """Catmull-Rom through the given points."""
    p = np.array([points[0]] + list(points) + [points[-1]], np.float64)
    out = []
    for i in range(1, len(p) - 2):
        t = np.linspace(0, 1, n, endpoint=False)[:, None]
        out.append(0.5 * (2 * p[i] + (p[i + 1] - p[i - 1]) * t + (2 * p[i - 1] - 5 * p[i] + 4 * p[i + 1] - p[i + 2]) * t ** 2
                          + (3 * p[i] - p[i - 1] - 3 * p[i + 1] + p[i + 2]) * t ** 3))
    return np.vstack(out + [p[-2:-1]])


def grid(half, n):
    c = np.linspace(-half, half, n, dtype=np.float32)
    return np.meshgrid(c, c)


class Plateau:
    """Red tableland. The river comes out of the lake north of the dam, passes the park on
    the west and leaves through its own canyon to the south."""
    name = "plateau"
    parks = {"park_dam": {"sun": (-8.0, -100.0)}, "park_flume": {"sun": (-28.0, -70.0), "turn": 1, "y": -92.0}}
    # Bottom of each bed, hardness 0 to 1.
    beds = Beds([(-900, 0.9), (-70, 0.25), (-20, 0.95), (62, 0.1), (118, 0.9), (150, 0.35), (176, 0.05),
                 (262, 0.95), (338, 0.1), (372, 0.7), (392, 0.08), (498, 1.0), (596, 0.15), (640, 0.85), (668, 0.2), (720, 0.9)], 5, country_beds())
    # The drowned valley behind the dam, and the canyon the river has below it.
    river = curve([(400, 13500), (900, 10200), (-300, 7600), (1400, 5200), (300, 3300), (900, 1900), (60, 1080)])
    below = curve([(-1420, 420), (-1650, -300), (-1250, -1500), (-2300, -2700), (-1500, -4300), (-3100, -6000),
                   (-2300, -8300), (-4200, -10300), (-3900, -13500)])
    side = [curve([(9500, -13000), (7300, -9000), (6800, -6000), (3900, -4300), (2100, -3300), (-300, -3500), (-1900, -3100)]),
            curve([(13000, 1500), (9400, 700), (6700, 1700), (4200, 900), (2600, 1300)]),
            curve([(-13000, 5200), (-9100, 3600), (-6000, 3900), (-3900, 2100), (-2100, 900)])]

    def bend(self, x, z):
        return 26 * fbm(71, x, z, 5200, 2) + 0.0035 * x - 0.002 * z

    # Tables and buttes that broke off the main wall: x, z, half length, half width, turn, top.
    # No two end at one height, and one stands far above the rest.
    buttes = [(-1900, 2700, 520, 230, 25, 372), (1750, 3500, 330, 170, -30, 288), (2700, 2300, 190, 120, 60, 412),
              (3300, 2700, 90, 60, 10, 330), (3000, -1100, 620, 260, 75, 318), (2350, -2300, 170, 130, 0, 438),
              (-3300, 300, 420, 240, 100, 296), (-2900, -1900, 210, 150, 40, 402), (700, -3300, 480, 210, 15, 306),
              (1650, -3900, 150, 105, 20, 640), (-1050, 4700, 760, 420, -20, 566), (5200, 700, 760, 480, 50, 548),
              (4700, -3600, 330, 240, 15, 690), (-5600, -1300, 820, 500, 80, 575), (-600, -6000, 520, 380, 5, 655),
              (2750, 4600, 290, 215, 35, 850)]
    # Thin towers left of a fin by the lake, all worn to lean one way: x, z, radius, top.
    spires = [(1230, 2330, 34, 318), (1300, 2385, 42, 392), (1382, 2420, 30, 352), (1175, 2280, 26, 262), (1470, 2470, 48, 296), (1545, 2510, 26, 236)]
    # Dirt tracks over the plain, in the first park's metres.
    tracks = [curve([(800, -260), (1080, -330), (1500, -120), (2050, -360), (2600, -250), (3300, -620)]),
              curve([(-300, -800), (-420, -1150), (-150, -1650), (-520, -2300), (-200, -3300)]),
              curve([(1500, -120), (1720, 420), (2150, 900), (2300, 1500)])]

    def rough(self, x, z):
        wx, wz = x + 520 * fbm(11, x, z, 2600, 5, 0.55), z + 520 * fbm(12, x, z, 2600, 5, 0.55)
        r = np.hypot(x, z)
        land = fbm(13, wx, wz, 5200, 6, 0.56)
        # Higher tables stand farther out so each tier shows over the one before it.
        rise = land * 0.55 + 1.75 * smooth(2300, 10500, r) - 1.0 - 2.0 * smooth(2300, 1500, r)
        low = 146 + 8 * fbm(14, x, z, 1100, 3)
        top = 188 * smooth(-0.03, 0.03, rise) + 258 * smooth(0.40, 0.46, rise) + 125 * smooth(0.95, 1.0, rise)
        top = top * (1 + 0.30 * fbm(19, x, z, 3900, 3))
        sx, sz = x + 90 * fbm(16, x, z, 420, 4, 0.6), z + 90 * fbm(17, x, z, 420, 4, 0.6)
        for bx, bz, long, wide, turn, height in self.buttes:
            a = np.radians(turn)
            u = ((sx - bx) * np.cos(a) + (sz - bz) * np.sin(a)) / long
            v = ((sz - bz) * np.cos(a) - (sx - bx) * np.sin(a)) / wide
            inside = (np.abs(u) ** 3 + np.abs(v) ** 3) ** (1 / 3) / 1.35
            tilt = 1 + 0.07 * u * np.sin(bx) + 0.05 * v * np.cos(bz)
            top = np.maximum(top, (height - 150) * tilt * smooth(1.0 + 25 / wide, 1.0, inside))
        # A joint through the big table has worn open, so sky stands in it from the park.
        ax, az = -1053.0, 5050.0
        away = np.hypot(ax, az)
        across = (sx * az - (sz + 350) * ax) / away
        along = (sx * ax + (sz + 350) * az) / away
        slot = smooth(4200, 4500, along) * smooth(6200, 5800, along)
        top = np.minimum(top, np.where(slot > 0.01, 60 + np.maximum(np.abs(across) - 48, 0) * 5.0 + (1 - slot) * 700, 1e9))
        h = low + top + 5 * fbm(15, x, z, 420, 3) * smooth(0, 40, top) + 1.5 * fbm(18, x, z, 160, 3)
        bx, bz = wx * 0.35 + x * 0.65, wz * 0.35 + z * 0.65
        to_lake, at = path_distance(bx, bz, self.river)
        width = 330 - 120 * at
        h = 20 + (h - 20) * smooth(width * 0.45, width * 1.35, to_lake)
        # The canyon widens downstream and its rims step back.
        to_river, at = path_distance(bx, bz, self.below)
        width = 150 + 260 * at
        floor = 96 * smooth(0.05, 0.0, at) - 8 - 40 * at
        h = np.minimum(h, floor + (h - floor) * smooth(width * 0.45, width * 1.35, to_river))
        to_river = np.minimum(to_lake, to_river)
        self.creek = np.full(x.shape, 1e9, np.float32)
        for line in self.side:
            d, along = path_distance(wx * 0.6 + x * 0.4, wz * 0.6 + z * 0.4, line)
            floor = 210 - 200 * along
            width = 45 + 110 * along
            h = np.minimum(h, floor + (h - floor) * smooth(width * 0.5, width * 1.5, d))
            self.creek = np.minimum(self.creek, d)
        return h, to_river

    def stand(self, h, x, z):
        """The spires, set up after rain and rockfall have worn the rest."""
        for bx, bz, wide, height in self.spires:
            px, pz = x + 7 * fbm(22, x, z, 34, 3), z + 7 * fbm(23, x, z, 34, 3)
            foot = 172.0
            up = np.clip((h - foot) / (height - foot), 0, 1)
            # The higher a tower, the farther its head has moved over: one side sheer, one a ramp.
            off = np.hypot(px - bx, pz - bz) / wide
            side = ((px - bx) * 0.8 + (pz - bz) * 0.6) / wide
            body = smooth(1.12 + 0.30 * np.clip(-side, 0, 1), 0.62, off) * (0.80 + 0.20 * np.clip(0.5 + side, 0, 1))
            tower = foot + (height - foot) * body
            skirt = foot - 26 + 66 * np.clip(1 - (off - 0.8) / 2.6, 0, 1) ** 1.3
            h = np.maximum(h, np.maximum(np.where(body > 0.02, tower, -1e9), np.where(off < 3.4, skirt, -1e9)))
        return h.astype(np.float32)

    def base(self, h, to_river, x, z, dx):
        return to_river < max(60.0, dx * 1.6)

    lake = 124.0


def capsule(x, z, cx, cz, long, wide, turn):
    """How far outside a rounded bar a place lies. Negative inside."""
    a = np.radians(turn)
    u = (x - cx) * np.cos(a) + (z - cz) * np.sin(a)
    v = (z - cz) * np.cos(a) - (x - cx) * np.sin(a)
    return np.hypot(np.maximum(np.abs(u) - long, 0), v) - wide


def steps(h, rise, face):
    """Benches: level treads with steep faces, `face` is the share of each step that is wall."""
    k = np.floor(h / rise)
    f = h / rise - k
    return rise * (k + smooth(1 - face, 1.0, f))


class Mine:
    """High desert plain worked for a century. Grey dumps with flat tops, a mountain cut into
    benches, and beyond them a field of cinder cones with their black lava."""
    name = "mine"
    parks = {"park_pit": {"sun": (-48.0, 135.0), "headframe": (330, 1290), "poles": [(-760, 905), (-260, 872), (240, 930), (780, 890)]}}
    beds = Beds([(-900, 0.9), (-60, 0.4), (-14, 0.15), (30, 0.35), (90, 0.6), (150, 0.2), (235, 0.8), (300, 0.3),
                 (420, 0.7), (520, 0.35), (640, 0.8), (760, 0.4)], 9)
    # x, z, height, foot radius, crater share, side the crater broke out to
    cones = [(-2700, 1700, 210, 430, 0.30, 200), (-3900, 2900, 300, 620, 0.26, 90), (-2350, 3500, 140, 300, 0.34, 20),
             (-5200, 1200, 250, 540, 0.24, 300), (-4700, 4700, 360, 760, 0.24, 160), (-6700, 3300, 280, 600, 0.3, 60),
             (-1500, 5300, 190, 400, 0.3, 250), (-7900, 5900, 420, 900, 0.22, 10), (-3300, 7100, 330, 700, 0.27, 120),
             (300, 7600, 260, 560, 0.28, 330), (-9300, 1700, 390, 820, 0.25, 210)]
    flows = [curve([(-2650, 1450), (-2300, 1000), (-2100, 300), (-2350, -500)]), curve([(-3700, 2500), (-3300, 1500), (-3500, 500), (-4300, -300)]),
             curve([(-1500, 5000), (-900, 4200), (-1000, 3300), (-500, 2600)]), curve([(-4500, 4200), (-3900, 3700), (-3000, 4300), (-1900, 4200)])]
    # x, z, half length, half width at the foot, turn, height, bench
    # The parks lie deep, so only what stands well over their rims is ever seen from the road.
    dumps = [(1650, 1550, 430, 330, 25, 172, 43), (2350, 300, 560, 320, 95, 150, 50), (1650, -1750, 340, 300, 140, 124, 41),
             (2900, 2500, 420, 380, 50, 205, 51), (330, 1290, 60, 62, 0, 26, 26), (-420, 1900, 620, 270, 4, 148, 74), (-1800, -1500, 400, 320, 60, 138, 46), (400, -2350, 660, 300, 170, 156, 52)]
    # Mountains cut into benches: x, z, stretch, radius of the floor, way it lies open.
    cuts = [(4700, -900, 1.25, 330, 0.0, 0.0), (1150, 3950, 1.5, 260, -0.25, -0.97)]

    def bend(self, x, z):
        return 60 * fbm(71, x, z, 3600, 3) + 0.03 * x + 0.01 * z

    def rough(self, x, z):
        wx, wz = x + 620 * fbm(11, x, z, 3000, 5, 0.55), z + 620 * fbm(12, x, z, 3000, 5, 0.55)
        r = np.hypot(x, z)
        plain = 5 * fbm(14, x, z, 1500, 3) + 0.010 * np.maximum(r - 1800, 0)
        ridge = 1 - np.abs(fbm(13, wx, wz, 4600, 5, 0.5))
        east = smooth(1500, 6200, x + 0.25 * np.abs(z)) * smooth(2600, 4600, r)
        rim = smooth(6500, 10500, r)
        range_ = np.maximum(east * 1.0, rim * 0.72)
        h = plain + range_ * (190 + 520 * np.clip(ridge, 0, 1) ** 1.5 + 150 * fbm(15, x, z, 1500, 5))
        for cx, cz, _, floor, _, _ in self.cuts:
            d = np.hypot((x - cx - 0.2 * floor) / 1.5, z - cz - 0.6 * floor)
            h += 520 * np.exp(-(d / 1150) ** 2)
        # Round dry hills on every side, with low ground between them.
        swell = 0.5 + 0.5 * fbm(19, wx, wz, 1500, 5, 0.5)
        ragged = r + 620 * fbm(22, x, z, 1300, 4)
        # The dumps stand on open ground before the hills.
        clear = np.full(x.shape, 1e9)
        for cx, cz, long, wide, turn, _, _ in self.dumps:
            clear = np.minimum(clear, capsule(x, z, cx, cz, long, wide, turn))
        room = smooth(60, 620, clear)
        hills = smooth(0.34, 0.85, swell) * smooth(1500, 3000, ragged) * (1 - 0.6 * east) * room
        h += 360 * hills + 24 * fbm(21, x, z, 420, 4, 0.55) * smooth(1400, 2300, ragged) * (0.3 + 0.7 * room)
        self.creek = np.full(x.shape, 1e9, np.float32)
        return h.astype(np.float32), np.full(x.shape, 1e9, np.float32)

    def base(self, h, to_river, x, z, dx):
        # The plain drains to its lowest washes, so its level is where water ends.
        return (np.hypot(x, z) < 2100) & (h < 6)

    def works(self, h, x, z):
        """What fire and people laid on the worn land."""
        tone = np.zeros_like(h)
        wob = 26 * fbm(51, x, z, 210, 4, 0.55)
        for line in self.flows:
            d, at = path_distance(x + 1.6 * wob, z - 1.6 * wob, line)
            wide = 120 + 210 * smooth(0.1, 0.9, at)
            top = 15 + 5 * fbm(52, x, z, 60, 4, 0.6)
            up = smooth(wide, wide - 26, d)
            h = h + top * up
            tone = np.maximum(tone, up)
        for cx, cz, high, foot, crater, side in self.cones:
            dx, dz = x - cx, z - cz
            r = np.hypot(dx, dz) + 0.16 * wob
            way = np.arctan2(dx, dz)
            gully = 1 + 0.011 * np.sin(way * 31 + 5 * np.sin(way * 3 + cx) + 2 * np.sin(way * 7)) * smooth(0.2, 0.7, r / foot)
            broke = np.exp(-((np.angle(np.exp(1j * (way - np.radians(side))))) / 0.5) ** 2)
            lip = crater * foot * 0.62
            body = high * np.clip((foot * gully - r) / (foot - lip), 0, None)
            body = np.where(body > high * 0.12, body, high * 0.12 * (np.clip(body / (high * 0.12), 0, 1)) ** 1.6)
            body = np.minimum(body, high * (1 - 0.35 * broke) + 0.0 * r)
            bowl = high * (1 - 0.55 * np.clip(1 - r / lip, 0, 1) ** 0.8 - 0.3 * broke)
            body = np.where(r < lip, np.minimum(bowl, high * (1 - 0.35 * broke)), body)
            h = np.maximum(h, h * 0.4 + body) * (body > 0) + h * (body <= 0)
            tone = np.maximum(tone, smooth(0, 0.1 * high, body))
        for cx, cz, long, wide, turn, high, bench in self.dumps:
            # A dump grows as fans tipped side by side from its haul road, so its foot runs in and out.
            a = np.radians(turn)
            lobes = 0.17 * wide * fbm(int(abs(cx) + abs(cz)) % 1000 + 200, x, z, wide * 0.9, 3, 0.45)
            d = lobes - capsule(x + 0.3 * wob, z + 0.3 * wob, cx, cz, long * 0.85, wide * 0.78, turn)
            # Tipped rock lies at 37 degrees. Each lift is set back from the one below.
            lift = steps(np.clip(d * 0.86, 0, high), bench, 0.80)
            top = lift + 2.2 * fbm(53, x, z, 45, 3) * (lift > 1)
            # Rain cuts the loose sides into flutes from the edge down.
            run = (x - cx) * np.cos(a) + (z - cz) * np.sin(a) + 14 * fbm(54, x, z, 90, 3)
            out = (z - cz) * np.cos(a) - (x - cx) * np.sin(a) + 14 * fbm(55, x, z, 90, 3)
            side = np.clip(np.abs(np.gradient(lift, axis=0)) + np.abs(np.gradient(lift, axis=1)), 0, 2.0) / 2.0
            top = top - side * (4.5 * np.abs(np.sin(run / 9.5)) + 3.0 * np.abs(np.sin(out / 9.5)))
            up = d > 0
            h = np.where(up, np.maximum(h, h * 0.3 + top), h)
            tone = np.where(up, -1.0, tone)
        for cx, cz, stretch, floor, ox, oz in self.cuts:
            d = np.hypot((x - cx + 0.8 * wob) / stretch, z - cz + 0.8 * wob)
            # On its open side the walls run out, so the benches show from the park.
            open_ = np.clip(((x - cx) * ox + (z - cz) * oz) / np.maximum(np.hypot(x - cx, z - cz), 1), 0, 1) ** 2
            bowl = steps(np.clip((d - floor) * 0.62, 0, 900) * (1 - 0.8 * open_), 30, 0.52) + 40
            cut = (bowl < h) & (d < floor + 1100)
            h = np.where(cut, bowl, h)
            tone = np.where(cut, -0.6, tone)
        self.tone = tone.astype(np.float32)
        return h.astype(np.float32)


class High:
    """Seen from the top of the world: a worn-down tableland a kilometre below the decks. What is
    left stands as tables, fins and needles in a sea of cloud."""
    name = "high"
    under = -390.0  # 70 m below the calm top of the cloud
    share = 0.92  # the cloud sea needs the rest of the triangles
    parks = {"park_islands": {"sun": (-16.0, 20.0), "y": 0.0}, "park_crown": {"sun": (-6.0, 60.0), "turn": 1, "y": 0.0}}
    beds = Beds([(-2000, 0.9), (-560, 0.2), (-500, 0.85), (-430, 0.1), (-370, 0.95), (-255, 0.1), (-215, 0.9), (-120, 0.12),
                 (-84, 1.0), (30, 0.2), (55, 0.95), (150, 0.2), (190, 0.9)], 7)
    tables = [(-1900, 900, 420, 230, 30, -20), (1850, -700, 380, 210, 110, 20), (1500, 1900, 300, 180, 60, -60), (-600, 2500, 520, 200, 10, 60),
              (-2500, -900, 260, 190, 0, 40), (2900, 1200, 460, 280, 80, 70), (400, -2300, 420, 220, 160, 30), (-1500, -2600, 300, 200, 45, -30),
              (3600, -2500, 620, 340, 20, 110), (-4300, 1900, 700, 380, 70, 120), (1300, 4600, 760, 330, -10, 130), (-3400, -4300, 620, 330, 120, 90)]

    def bend(self, x, z):
        return 30 * fbm(71, x, z, 4200, 2) + 0.004 * x

    def rough(self, x, z):
        wx, wz = x + 460 * fbm(11, x, z, 2200, 5, 0.56), z + 460 * fbm(12, x, z, 2200, 5, 0.56)
        r = np.hypot(x, z)
        land = fbm(13, wx, wz, 3300, 6, 0.57)
        # Joints in the rock run one way, so walls wear back into rows of fins.
        a = np.radians(28)
        across = x * np.cos(a) - z * np.sin(a) + 60 * fbm(16, x, z, 700, 3)
        along = x * np.sin(a) + z * np.cos(a)
        fins = smooth(-0.1, 0.55, np.sin(across / 26.0) + 0.6 * fbm(17, across * 3, along, 900, 3))
        patch = smooth(0.35, 0.7, fbm(18, x, z, 1900, 3))
        low = -560 + 20 * fbm(14, x, z, 800, 4)
        rise = land * 0.75 + 0.5 * smooth(2500, 11000, r) - 0.42 - 2.0 * smooth(1700, 1350, r)
        top = 190 * smooth(-0.05, 0.0, rise) + 165 * smooth(0.18, 0.23, rise) + 170 * smooth(0.52, 0.57, rise) + 105 * smooth(1.0, 1.05, rise)
        top = np.maximum(top, 400 * patch * fins * smooth(1700, 2100, r))
        sx, sz = x + 80 * fbm(19, x, z, 380, 4, 0.6), z + 80 * fbm(20, x, z, 380, 4, 0.6)
        for bx, bz, long, wide, turn, height in self.tables:
            d = capsule(sx, sz, bx, bz, long * 0.7, wide, turn)
            top = np.maximum(top, (height + 560) * smooth(30, 0, d))
        # The rock the park itself stands on.
        own = np.maximum(np.abs(sx), np.abs(sz)) - 1130
        top = np.maximum(top, 545 * smooth(60, 0, own))
        self.creek = np.full(x.shape, 1e9, np.float32)
        return (low + top).astype(np.float32), np.full(x.shape, 1e9, np.float32)

    def base(self, h, to_river, x, z, dx):
        return h < -552

    def sink(self, wide, near):
        """Thin fins and cones that only just reach through the cloud look like tents. They go under it."""
        out = []
        for h, half in ((wide, WIDE), (near, NEAR)):
            dx = 2 * half / (h.shape[0] - 1)
            floor = ndimage.grey_opening(h, size=int(130 / dx) | 1)
            thin = ndimage.gaussian_filter((((h - floor) > 40) & (floor < -380) & (h < 40)).astype(np.float32), 14 / dx)
            thin = np.clip(ndimage.grey_dilation(thin, size=int(60 / dx) | 1) * 2, 0, 1)
            thin = ndimage.gaussian_filter(thin, 14 / dx) * smooth(-300, -380, floor)
            out.append(np.where(h > floor, h + thin * (floor - h), h).astype(np.float32))
        return out


def washes(h, x, z, dx, seed, lowest):
    """Shallow branching washes on gentle ground. Swells turn the water, then each pass lets
    it find its way again and cut a little wider and deeper where more of it runs."""
    rng = np.random.default_rng(seed)
    gz, gx = np.gradient(ndimage.gaussian_filter(h, 24 / dx), dx)
    gentle = smooth(0.34, 0.16, np.hypot(gx, gz))
    mark = np.zeros_like(h)
    out = h + gentle * (ndimage.gaussian_filter(h, 14 / dx) - h + 17 * fbm(seed, x, z, 760, 4, 0.5) + 3.0 * fbm(seed + 1, x, z, 150, 2))
    base = edge_mask(h.shape) | (h < lowest)
    for turn in range(4):
        jitter = rng.random(h.shape, np.float32)
        flow = ndimage.gaussian_filter(out, 5 / dx).astype(np.float32)
        to, order, filled = route(flow, base, jitter * 0.15)
        to = gather(filled.reshape(h.shape), to, order, dx, jitter)
        area = incise(flow.copy(), to, order, np.ones_like(flow), dx, 0.0, 0.0, base, 0.5, 0.0)
        size = np.clip(np.log10(area) - 3.6, 0, 2.6)
        cut = np.zeros_like(h)
        # A brook is a crease, a stream has banks, the largest run on a floor of their own.
        for least, reach, depth in ((0.0, 4.5, 2.2), (0.6, 10.0, 5.0), (1.3, 22.0, 10.0)):
            line = np.clip(size - least, 0, 1).astype(np.float32)
            wide = ndimage.gaussian_filter(line, reach / dx) * (reach / dx) * 2.0
            cut = np.maximum(cut, np.minimum(wide, 1.0) * depth)
        out = out - gentle * cut * 0.45
        bed = np.clip(size - 0.15, 0, 1).astype(np.float32)
        mark = np.maximum(mark * 0.6, np.minimum(ndimage.gaussian_filter(bed, 5.0 / dx) * 9.0 / dx, 1.0) * gentle)
    return (h + np.clip(out - h, -26, 26)).astype(np.float32), mark.astype(np.float32)


def drifts(h, x, z, dx, seed, lowest, count, inner=0.0):
    """Low dunes with one steep side, and bare rock that shows through the plain."""
    gz, gx = np.gradient(ndimage.gaussian_filter(h, 24 / dx), dx)
    gentle = smooth(0.22, 0.09, np.hypot(gx, gz)) * smooth(lowest + 8, lowest + 20, h)
    patch = smooth(0.02, 0.32, fbm(seed, x, z, 1100, 3))
    for size, high in ((96.0, 4.6), (37.0, 1.5)):
        if dx > size * 0.12:
            continue
        run = (x * 0.83 + z * 0.56 + 0.62 * size * fbm(seed + 1, x, z, size * 3.4, 3)) / size
        f = run - np.floor(run)
        crest = np.where(f < 0.76, f / 0.76, (1 - f) / 0.24)
        crest = ndimage.gaussian_filter(crest.astype(np.float32), 2.4 / dx)
        h = h + gentle * patch * high * crest * (0.45 + 0.9 * np.clip(0.5 + fbm(seed + 2, x, z, 240, 3), 0, 1))
    rng = np.random.default_rng(seed)
    half, n = float(x.max()), h.shape[0]
    group = rng.uniform(-half, half, (count // 9, 2))
    h = h.astype(np.float32).copy()
    for i in range(count):
        cx, cz = group[i % len(group)] + rng.normal(0, 120, 2)
        far = max(abs(cx), abs(cz))
        size = rng.uniform(16, 34) * (1 + 1.6 * rng.random() ** 3)
        if far > half - 3 * size or far < inner + size:
            continue
        reach = int(2.2 * size / dx) + 2
        i0, j0 = int((cz + half) / dx), int((cx + half) / dx)
        zs, xs = slice(max(i0 - reach, 0), i0 + reach), slice(max(j0 - reach, 0), j0 + reach)
        if gentle[min(i0, n - 1), min(j0, n - 1)] < 0.4:
            continue
        a = rng.uniform(0, np.pi)
        u = (x[zs, xs] - cx) * np.cos(a) + (z[zs, xs] - cz) * np.sin(a)
        v = (z[zs, xs] - cz) * np.cos(a) - (x[zs, xs] - cx) * np.sin(a)
        r = np.hypot(u / 1.7, v) / size + 0.22 * fbm(seed + 3, x[zs, xs], z[zs, xs], size * 1.1, 3)
        # Whale backs, steeper at the foot than on top.
        h[zs, xs] += size * rng.uniform(0.14, 0.30) * np.sqrt(np.clip(1 - r * r, 0, 1))
    return h


def slumps(h, x, z, d, dx, seed):
    """The edge of a park's ground breaks up: gullies eat back to it, blocks have slid from it
    and sand has blown against it, so no straight line is left."""
    rng = np.random.default_rng(seed)
    h = h.copy()
    along = np.where(np.abs(x) > np.abs(z), z + 7000 * np.sign(x), x + 20000 * np.sign(z)) + 26 * fbm(seed, x, z, 130, 3)
    for side in (-20000, -7000, 7000, 20000):
        at = -1000.0
        while at < 1000:
            at += rng.uniform(70, 230)
            deep, wide = rng.uniform(5, 15), rng.uniform(9, 24)
            long = rng.uniform(120, 330)
            swing = 26 * np.sin(d / rng.uniform(28, 60) + at) * smooth(10, 90, d)
            off = np.abs(along - side - at - swing)
            body = smooth(0, 45, d) * smooth(long, long * 0.45, d)
            h -= (deep * body * np.clip(1 - off / (wide * (0.5 + d / 110)), 0, 1)).astype(np.float32)
    half, n = float(x.max()), h.shape[0]
    for i in range(420):
        out = 4 + 120 * rng.random() ** 1.7
        place, turn = rng.uniform(-1, 1) * (PARK + out), rng.integers(4)
        cx, cz = [(place, PARK + out), (place, -PARK - out), (PARK + out, place), (-PARK - out, place)][turn]
        size = rng.uniform(4, 10) * (1 + 1.5 * rng.random() ** 4)
        reach = int(2 * size / dx) + 2
        i0, j0 = int((cz + half) / dx), int((cx + half) / dx)
        zs, xs = slice(max(i0 - reach, 0), i0 + reach), slice(max(j0 - reach, 0), j0 + reach)
        a = rng.uniform(0, np.pi)
        u = (x[zs, xs] - cx) * np.cos(a) + (z[zs, xs] - cz) * np.sin(a)
        v = (z[zs, xs] - cz) * np.cos(a) - (x[zs, xs] - cx) * np.sin(a)
        r = np.maximum(np.abs(u) / 1.4, np.abs(v)) / size + 0.12 * fbm(seed + 1, x[zs, xs], z[zs, xs], size, 2)
        top = size * rng.uniform(0.35, 0.7) * (1 + 0.35 * np.clip(u / size, -1, 1))
        h[zs, xs] += (top * smooth(1.0, 0.72, r) * smooth(1, 8, d[zs, xs])).astype(np.float32)
    return h


def ledges(h, lean, x, z, dx, seed):
    """Thin hard beds that gentle ground lays bare: level treads and short risers along the
    contours, here and there, as on slickrock."""
    out = h.copy()
    for rise, cell, at, salt in ((7.5, 620, 0.02, 0), (3.2, 260, 0.05, 1)):
        if dx > rise * 0.9:
            continue
        bed = (h + lean + 5 * fbm(seed + salt, x, z, 300, 3)) / rise
        whole = np.floor(bed)
        part = bed - whole
        worn = 0.18 + 0.16 * fbm(seed + 7 + salt, x, z, 90, 3)
        tread = smooth(0, 1, np.clip(part / np.maximum(worn, 0.06), 0, 1))
        bare = smooth(at + 0.08, at + 0.34, fbm(seed + 3 + salt, x, z, cell, 4, 0.55))
        out += bare * 0.60 * (tread - part) * rise
    return out.astype(np.float32)


def edge_mask(shape):
    e = np.zeros(shape, bool)
    e[0], e[-1], e[:, 0], e[:, -1] = True, True, True, True
    return e


def make_world(world, quick=False):
    t = time.time()
    n = 513 if quick else 1025
    x, z = grid(WIDE, n)
    dx = 2 * WIDE / (n - 1)
    h, to_river = world.rough(x, z)
    h = h.astype(np.float32)
    fixed = world.base(h, to_river, x, z, dx)
    base = fixed | edge_mask(h.shape)
    bend = world.bend(x, z).astype(np.float32)
    world.beds.lie(x, z)
    h, debris, area = wear(h, dx, world.beds, bend, base, fixed, 30, 1.0, 0.17, 1, tick=2)
    print(f"coarse {n}: {time.time() - t:.0f} s", flush=True)
    if not quick:
        n2 = 2049
        x, z = grid(WIDE, n2)
        # Water on a grid likes eight directions. Bend the land a little before the finer pass.
        wander = [48 * fbm(33 + i, x, z, 380, 3, 0.55) for i in (0, 1)]
        fine = upsample(h, WIDE, WIDE, n2, wander) + 2.2 * fbm(31, x, z, 60, 3)
        dx = 2 * WIDE / (n2 - 1)
        _, to_river = world.rough(x, z)
        fixed = world.base(fine, to_river, x, z, dx)
        base = fixed | edge_mask(fine.shape)
        bend = world.bend(x, z).astype(np.float32)
        world.beds.lie(x, z)
        h, debris, area = wear(fine, dx, world.beds, bend, base, fixed, 8, 0.6, 0.12, 2, spring=9000.0)
        print(f"wide {n2}: {time.time() - t:.0f} s", flush=True)
    wide = (h, debris, area)
    n3 = 769 if quick else 1537
    x, z = grid(NEAR, n3)
    dx = 2 * NEAR / (n3 - 1)
    near = upsample(h, WIDE, NEAR, n3) + 1.1 * fbm(32, x, z, 22, 3)
    _, to_river = world.rough(x, z)
    fixed = world.base(near, to_river, x, z, dx)
    base = fixed | edge_mask(near.shape)
    bend = world.bend(x, z).astype(np.float32)
    world.beds.lie(x, z)
    h3, d3, a3 = wear(near, dx, world.beds, bend, base, edge_mask(near.shape) | fixed, 8, 0.5, 0.10, 3, spring=3500.0)
    if hasattr(world, "lake") or world.name == "high":
        if hasattr(world, "stand"):
            h3 = world.stand(h3, x, z)
        h3 = drifts(h3, x, z, dx, 101, getattr(world, "lake", -300.0), 420, PARK)
        h3, mark = washes(h3, x, z, dx, 81, getattr(world, "lake", -600.0) - 6)
        for line in getattr(world, "tracks", []):
            off = path_distance(x + 9 * fbm(21, x, z, 140, 2), z, line)[0]
            mark = np.maximum(mark, 0.85 * smooth(6.5, 2.5, off))
        h3 = ledges(h3, world.beds.lean if world.beds.lean is not None else bend, x, z, dx, 61)
    # Both grids hold the same height where the fine one ends.
    keep = smooth(NEAR - 40, NEAR - 260, np.maximum(abs(x), abs(z)))
    gz, gx = np.gradient(ndimage.gaussian_filter(h, 2), 2 * WIDE / (h.shape[0] - 1))
    far_mark = np.clip(np.log10(np.maximum(area.reshape(h.shape), 1)) - 5.0, 0, 1) * smooth(0.3, 0.1, np.hypot(gx, gz))
    far_mark = np.minimum(ndimage.gaussian_filter(far_mark.astype(np.float32), 0.8) * 2.0, 1)
    h3 = h3 * keep + near * (1 - keep)
    if hasattr(world, "works"):
        h3 = world.works(h3, x, z)
        mark = 0.5 + 0.5 * world.tone
        h = world.works(h, *grid(WIDE, h.shape[0]))
        far_mark = 0.5 + 0.5 * world.tone
        # The rings share these points, so both must say the same there.
        edge = np.maximum(abs(x), abs(z)) > NEAR - 1
        h3[edge] = upsample(h, WIDE, NEAR, n3)[edge]
        wide = (h, debris, area)
    print(f"near {n3}: {time.time() - t:.0f} s", flush=True)
    return wide + (far_mark,), (h3, d3, a3, mark)


# ---------------------------------------------------------------- from heights to files

def outward(rim, n, half):
    """Carry the heights along a park's edge outward, softer the farther they go."""
    c = np.linspace(-half, half, n)
    x, z = np.meshgrid(c, c)
    far = np.maximum(np.abs(x), np.abs(z))
    k = PARK / np.maximum(far, PARK)
    px, pz = np.clip(x * k, -PARK, PARK) + 1024, np.clip(z * k, -PARK, PARK) + 1024
    soft = [ndimage.gaussian_filter(rim, s) if s else rim for s in (0, 12, 45, 100)]
    out = np.zeros_like(x, np.float32)
    d = np.maximum(far - PARK, 0)
    at = np.interp(d, [0, 24, 80, 240], [0, 1, 2, 3])
    for i, a in enumerate(soft):
        out += ndimage.map_coordinates(a, [pz, px], order=1) * np.clip(1 - np.abs(at - i), 0, 1)
    return out.astype(np.float32), d.astype(np.float32)


def make_collar(world, near, near_mark, spec, full, n=1401):
    """The strip from a park's rim to the shared land. `full` is the park's own ground, one sample a metre."""
    turn, drop = spec.get("turn", 0), spec.get("y", 0.0)
    land = np.rot90(near, -turn).copy() + drop
    c = np.linspace(-JOIN, JOIN, n)
    gz, gx = np.meshgrid((c + NEAR) / (2 * NEAR) * (near.shape[0] - 1), (c + NEAR) / (2 * NEAR) * (near.shape[0] - 1), indexing="ij")
    beyond = ndimage.map_coordinates(land, [gz, gx], order=1).astype(np.float32)
    rim, d = outward(full, n, JOIN)
    x, z = np.meshgrid(c.astype(np.float32), c.astype(np.float32))
    wander = 90 * fbm(41, x, z, 260, 4, 0.55)
    t = smooth(40, 590, d + wander * smooth(20, 150, d) * smooth(600, 420, d))
    h = rim * (1 - t) + beyond * t
    own = ndimage.map_coordinates(full, [z + 1024, x + 1024], order=1, mode="nearest")
    inside = d <= 0
    fixed = inside | (np.maximum(np.abs(x), np.abs(z)) > JOIN - 6)
    dx = 2 * JOIN / (n - 1)
    bend = np.zeros_like(h) + world.bend(x, z).astype(np.float32)
    world.beds.lie(x, z, drop)
    h = h.astype(np.float32) - drop
    h, debris, _ = wear(h, dx, world.beds, bend, edge_mask(h.shape) | inside, fixed, 5, 0.35, 0.05, 4, tick=5, slides=22)
    mark = ndimage.map_coordinates(np.rot90(near_mark, -turn), [gz, gx], order=1).astype(np.float32)
    h = h + (slumps(h, x, z, d, dx, 121) - h) * ~fixed
    if world.name != "mine":
        low = (-600.0 if getattr(world, "lake", None) is None else world.lake) - 6
        cut, own_mark = washes(h, x, z, dx, 81, low)
        near_rim = smooth(JOIN - 80, JOIN - 240, np.maximum(np.abs(x), np.abs(z)))
        # Water that gathers along the straight edge itself leaves no bed.
        mark = np.maximum(mark * (1 - 0.5 * near_rim), own_mark * near_rim * smooth(5, 34, d))
        cut = ledges(cut, world.beds.lean if world.beds.lean is not None else bend, x, z, dx, 61)
        h = h + (cut - h) * smooth(2, 60, d) * ~fixed
    h += drop
    if getattr(world, "lake", None) is not None and spec.get("dam", True):
        # The dam leans on a ridge at both ends, or the lake would run around it.
        east, south = (np.rot90(a, -turn) for a in np.meshgrid(c, c))
        ridge = smooth(PARK + 10, PARK + 130, np.abs(east)) * smooth(380, 640, south) * smooth(1180, 940, south)
        crest = world.lake + drop + 16 + 9 * fbm(43, x, z, 190, 4, 0.55)
        h = np.maximum(h, h + (crest - h) * ridge)
    # The park's old crumbled strip still lies there. The new land covers it.
    # Where that strip ends high in the air, a slope of rubble runs down from it.
    apart = np.maximum(np.abs(x), np.abs(z)) - 1016
    fall = np.maximum(apart, 0) * (0.62 + 0.16 * fbm(45, x, z, 90, 3))
    # On steep faces a few metres to the side count for more than three metres up.
    over = ndimage.maximum_filter(own, 7) + 3.0
    h = np.where(d > 0, np.maximum(h, own + (over - own) * smooth(0, 26, d) - fall), h)
    h = np.where(inside, own, h)
    keep = smooth(JOIN, JOIN - 70, np.maximum(np.abs(x), np.abs(z)))
    return (h * keep + beyond * (1 - keep)).astype(np.float32), land, mark


def net(h, half, hole, step, outer, budget, floor_m, error, eye=350.0, care=None):
    """Triangles for a square of land with a square hole. Points every `step` metres along the
    hole and every `outer` metres along the border are shared with the neighbour ring.
    `care` says for each point how much an error there counts."""
    n = h.shape[0]
    dx = 2 * half / (n - 1)
    c = np.linspace(-half, half, n)
    x, z = np.meshgrid(c, c)
    far = np.maximum(np.abs(x), np.abs(z))
    weight = (1.0 / np.maximum(np.hypot(x, z) - eye, 500.0)).astype(np.float32)
    if care is not None:
        weight *= care
    weight[far < hole - dx * 0.5] = 0.0
    a, b, s = int(round((half - hole) / dx)), int(round((half + hole) / dx)), int(round(step / dx))
    weight[a:b + 1, [a, b]] = 0
    weight[[a, b], a:b + 1] = 0
    weight[a:b + 1:s, [a, b]] = -1
    weight[[a, b], a:b + 1:s] = -1
    s = int(round(outer / dx))
    weight[[0, -1], :] = 0
    weight[:, [0, -1]] = 0
    weight[[0, -1], ::s] = -1
    weight[::s, [0, -1]] = -1
    px, pz, tri, worst = triangulate(h, weight, budget, error)
    tri = tri.reshape(-1, 3)
    mx, mz = c[px][tri].mean(1), c[pz][tri].mean(1)
    tri = tri[np.maximum(np.abs(mx), np.abs(mz)) > hole]
    used = np.unique(tri)
    back = np.full(px.size, -1, np.int64)
    back[used] = np.arange(used.size)
    pos = np.stack([c[px[used]], h[pz[used], px[used]], c[pz[used]]], 1).astype(np.float32)
    gz, gx = np.gradient(h, dx)
    nor = np.stack([-gx[pz[used], px[used]], np.ones(used.size), -gz[pz[used], px[used]]], 1)
    nor /= np.linalg.norm(nor, axis=1, keepdims=True)
    tri = back[tri]
    e1, e2 = pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]]
    up = np.cross(e1, e2)[:, 1] < 0
    tri[up] = tri[up][:, ::-1]
    print(f"  {len(tri)} triangles, {len(pos)} points, worst error {worst * 1000:.2f} m at 1 km", flush=True)
    return pos, nor.astype(np.float32), tri.astype(np.uint32)


def write_glb(path, meshes):
    blob, views, access, out, nodes = b"", [], [], [], []
    def add(data, kind, target, **more):
        nonlocal blob
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": data.nbytes, "target": target})
        access.append({"bufferView": len(views) - 1, "componentType": 5125 if target == 34963 else 5126, "count": data.size if kind == "SCALAR" else len(data), "type": kind, **more})
        blob += data.tobytes()
        return len(access) - 1
    for name, (pos, nor, tri, *more) in meshes.items():
        p = add(pos, "VEC3", 34962, min=pos.min(0).tolist(), max=pos.max(0).tolist())
        q = add(nor, "VEC3", 34962)
        given = {"POSITION": p, "NORMAL": q}
        if more:
            given["TEXCOORD_0"] = add(more[0], "VEC2", 34962)
        i = add(tri.ravel(), "SCALAR", 34963)
        out.append({"name": name, "primitives": [{"attributes": given, "indices": i, "material": 0}]})
        nodes.append({"name": name, "mesh": len(out) - 1})
    head = json.dumps({"asset": {"version": "2.0", "generator": "far_land.py"}, "scene": 0, "scenes": [{"nodes": list(range(len(nodes)))}],
                       "nodes": nodes, "meshes": out, "materials": [{"name": "FarLand"}], "bufferViews": views, "accessors": access,
                       "buffers": [{"byteLength": len(blob)}]}, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    body = struct.pack("<II", len(head), 0x4E4F534A) + head + struct.pack("<II", len(blob), 0x004E4942) + blob
    path.write_bytes(struct.pack("<4sII", b"glTF", 2, 12 + len(body)) + body)
    settings(path, "model")


def sampled(a, size):
    """0 to 1 values on the land's grid, read at the middle of each of `size` pixels."""
    n = a.shape[0]
    at = (np.arange(size) + 0.5) / size * (n - 1)
    if size < n:
        a = ndimage.gaussian_filter(a, 0.35 * n / size)
    z, x = np.meshgrid(at, at, indexing="ij")
    return np.clip(ndimage.map_coordinates(a, [z, x], order=1), 0, 1)


def shape_of(h, half):
    """Slope to the east, slope to the south (0.5 is level) and how much of the sky is open."""
    dx = 2 * half / (h.shape[0] - 1)
    gz, gx = np.gradient(h, dx)
    k = 1 / np.sqrt(1 + gx * gx + gz * gz)
    ao = np.ones_like(h)
    for s in (12, 40, 130, 400):
        dip = ndimage.gaussian_filter(h, max(1.0, s / dx)) - h
        ao -= 0.17 * np.clip(dip / (0.32 * s), -0.15, 1.0)
    return [-gx * k * 0.5 + 0.5, -gz * k * 0.5 + 0.5, ao]


def shore_of(h, half, lake):
    """The lake and the strip it wets: 0.3 is the water's edge, one step of 0.01 is 0.6 m of depth. 0 is dry country."""
    if lake is None:
        return np.zeros_like(h)
    c = np.linspace(-half, half, h.shape[0])
    x, z = np.meshgrid(c, c)
    wet = (h < lake + 14) & (z > PARK - 20) & (np.abs(x - 700) < 4500)
    return np.where(wet, 0.3 + (lake - h) / 60.0, 0.0)


def clearance(h, half, sun):
    """The sun's height over the land in its way: 0.5 is just hidden, the whole range is 12 degrees."""
    dx = 2 * half / (h.shape[0] - 1)
    tan = horizon(h, dx, sun[0], sun[1], 4200.0, dx * 1.5)
    return 0.5 + (sun[2] - np.arctan(np.maximum(tan, -1))) / np.radians(12)


def write_layers(folder, name, layers, size, across=1):
    """Grey pictures of 2048 at most. `across` 2 lays four tiles into one, row by row."""
    folder.mkdir(parents=True, exist_ok=True)
    tiles = [sampled(a, size) for a in layers]
    each = across * across
    for i in range(0, len(tiles), each):
        four = tiles[i:i + each]
        picture = np.vstack([np.hstack(four[j:j + across]) for j in range(0, each, across)])
        path = folder / f"{name}_{i // each}.webp"
        Image.fromarray((picture * 255 + 0.5).astype(np.uint8), "L").save(path, "WEBP", quality=82, method=4)
        settings(path, "raw")
    print(f"  {folder.name}/{name}: {sum(p.stat().st_size for p in folder.glob(name + '_*.webp')) / 1e6:.2f} MB", flush=True)


def write_wedges(folder, name, mesh, most=7600):
    """One ring as slices round the park, each small enough for one model file."""
    folder.mkdir(parents=True, exist_ok=True)
    pos, nor, tri = mesh
    middle = pos[tri].mean(1)
    order = np.argsort(np.arctan2(middle[:, 0], middle[:, 2]), kind="stable")
    parts = np.array_split(order, -(-len(tri) // most))
    for old in folder.glob(f"{name.lower()}_*.glb*"):
        if int(old.name.split("_")[-1].split(".")[0]) >= len(parts):
            old.unlink()
    for i, part in enumerate(parts):
        used, back = np.unique(tri[part], return_inverse=True)
        write_glb(folder / f"{name.lower()}_{i}.glb", {name: (pos[used], nor[used], back.reshape(-1, 3).astype(np.uint32))})
    print(f"  {folder.name}/{name}: {len(parts)} slices", flush=True)


def read_mesh(path):
    """Places, normals and triangles of a file write_glb wrote with one mesh in it."""
    blob = path.read_bytes()
    size = struct.unpack_from("<I", blob, 12)[0]
    head, at = json.loads(blob[20:20 + size]), 28 + size
    def part(i, kind, wide):
        view = head["bufferViews"][head["accessors"][i]["bufferView"]]
        return np.frombuffer(blob, kind, view["byteLength"] // 4, at + view["byteOffset"]).reshape(-1, wide)
    given = head["meshes"][0]["primitives"][0]
    return part(given["attributes"]["POSITION"], "<f4", 3), part(given["attributes"]["NORMAL"], "<f4", 3), part(given["indices"], "<u4", 3)


def close_hills(folder, under):
    """The parks in the cloud do without the near ring. A hill that stands across its edge would be open on that side,
    so the outer ring takes the hill's near half along, as far down as `under`."""
    def one(paths):
        parts, first = [read_mesh(p) for p in paths], 0
        tris = []
        for part in parts:
            tris.append(part[2].astype(np.int64) + first)
            first += len(part[0])
        return np.vstack([p[0] for p in parts]), np.vstack([p[1] for p in parts]), np.vstack(tris)
    def reach(at):
        return np.maximum(np.abs(at[..., 0]), np.abs(at[..., 2]))
    pos, nor, tri = one(sorted(folder.glob("near_*.glb")))
    _, same = np.unique(pos, axis=0, return_inverse=True)
    corners = same.reshape(-1)[tri]
    high = pos[tri][:, :, 1].max(1) > under
    known = np.zeros(corners.max() + 1, bool)
    known[corners[high & (reach(pos[tri]).max(1) > NEAR - 1)]] = True
    while True:
        take = high & known[corners].any(1)
        before = known.sum()
        known[corners[take]] = True
        if known.sum() == before:
            break
    outer = one(sorted(folder.glob("wide_*.glb"), key=lambda p: int(p.stem.split("_")[1])))
    keep = reach(outer[0][outer[2]].mean(1)) > NEAR
    print(f"  {take.sum()} triangles close the hills across the edge", flush=True)
    write_wedges(folder, "Wide", (np.vstack([outer[0], pos]), np.vstack([outer[1], nor]), np.vstack([outer[2][keep], tri[take] + len(outer[0])])))


def sun_of(row):
    pitch, yaw = np.radians(row[0]), np.radians(row[1])
    # The way the light comes from, as Godot turns a light whose rest direction is -z.
    return np.sin(yaw), np.cos(yaw), -pitch


def iron(spec, collar):
    """A headframe and a line of poles, as plain beams."""
    pos, nor, tri = [], [], []
    def beam(a, b, thick):
        a, b = np.array(a, float), np.array(b, float)
        way = (b - a) / np.linalg.norm(b - a)
        u = np.cross(way, (0, 0, 1) if abs(way[2]) < 0.9 else (1, 0, 0))
        u /= np.linalg.norm(u)
        v = np.cross(way, u)
        for p, q in ((u, v), (v, -u), (-u, -v), (-v, u)):
            k = len(pos)
            for end in (a, b):
                for s in (-1, 1):
                    pos.append(end + (p + q * s) * thick / 2)
                    nor.append(p)
            tri.extend([(k, k + 1, k + 2), (k + 1, k + 3, k + 2)])
    def ground(x, z):
        return float(collar[int(round(z + JOIN) / 2), int(round(x + JOIN) / 2)])
    x, z = spec["headframe"]
    y = ground(x, z)
    top = y + 46
    for sx in (-1, 1):
        for sz in (-1, 1):
            beam((x + 8 * sx, y - 4, z + 8 * sz), (x + 3 * sx, top, z + 3 * sz), 1.1)
        beam((x + 34, y - 4, z + 7 * sx), (x + 3, top - 3, z + 3 * sx), 1.3)
        for k in range(4):
            low, high = k / 4, (k + 1) / 4
            w = [8 - 5 * low, 8 - 5 * high]
            ys = [y + 46 * low, y + 46 * high]
            beam((x - w[0], ys[0], z + w[0] * sx), (x + w[1], ys[1], z + w[1] * sx), 0.6)
            beam((x + w[0] * sx, ys[0], z - w[0]), (x + w[1] * sx, ys[1], z + w[1]), 0.6)
            beam((x - w[1], ys[1], z + w[1] * sx), (x + w[1], ys[1], z + w[1] * sx), 0.7)
    for sz in (-2.2, 2.2):  # the sheave wheels
        ring = [(x + 5.2 * np.cos(t), top + 5 + 5.2 * np.sin(t), z + sz) for t in np.linspace(0, 2 * np.pi, 13)]
        for a, b in zip(ring, ring[1:]):
            beam(a, b, 0.8)
        beam(ring[0], ring[6], 0.5)
        beam(ring[3], ring[9], 0.5)
    line = curve(spec["poles"], 9)
    for px, pz in line:
        y = ground(px, pz)
        beam((px, y - 2, pz), (px, y + 13, pz), 0.5)
        beam((px - 0.3, y + 12, pz - 1.8), (px + 0.3, y + 12, pz + 1.8), 0.4)
    return np.array(pos, np.float32), np.array(nor, np.float32), np.array(tri, np.uint32)


def dress(world, wide, near, wide_mark, near_mark, quick=False):
    OUT.mkdir(parents=True, exist_ok=True)
    if hasattr(world, "sink"):
        wide, near = world.sink(wide, near)
    scale = (0.5 if quick else 1.0) * getattr(world, "share", 1.0)
    meshes = {"Wide": net(wide, WIDE, NEAR, 48, 384, int(27000 * scale), 0, 1e-4),
              "Near": net(near, NEAR, JOIN, 24 if not quick else 40, 48, int(29500 * scale), 0, 1e-4)}
    for name, mesh in meshes.items():
        write_wedges(OUT / world.name, name, mesh)
    if hasattr(world, "under"):
        close_hills(OUT / world.name, world.under)
    lake = getattr(world, "lake", None)
    for name, h, mark, half in (("wide", wide, wide_mark, WIDE), ("near", near, near_mark, NEAR)):
        write_layers(OUT / world.name, name, shape_of(h, half) + [shore_of(h, half, lake), mark], 1024 if quick else 2048)
    for park, spec in world.parks.items():
        dress_park(world, park, spec, wide, near, near_mark, park_heights(park), quick)


def dress_park(world, park, spec, wide, near, near_mark, full, quick=False):
    lake, scale = getattr(world, "lake", None), (0.5 if quick else 1.0) * getattr(world, "share", 1.0)
    collar, land, mark = make_collar(world, near, near_mark, spec, full)
    ring = net(collar, JOIN, PARK, 8, 24 if not quick else 40, int(17500 * scale), 0, 1e-4)
    write_wedges(OUT / park, "Collar", ring)
    if "headframe" in spec:
        write_glb(OUT / park / "works_0.glb", {"Works": iron(spec, collar)})
    sun = sun_of(spec["sun"])
    turn, up = spec.get("turn", 0), spec.get("y", 0.0)
    around = np.rot90(wide, -turn).copy()
    shore = shore_of(np.rot90(collar, turn) - up, JOIN, lake)
    if lake is not None:  # the sun falls on the water, not on the drowned floor
        around, land = np.maximum(around, lake), np.maximum(land, lake + up)
    write_layers(OUT / park, "own", [clearance(around, WIDE, sun), clearance(land, NEAR, sun)]
                 + shape_of(collar, JOIN) + [np.rot90(shore, -turn), clearance(collar, JOIN, sun), mark], 1024, 2)


WORLDS = {"plateau": Plateau, "mine": Mine, "high": High}


def main(args):
    world = WORLDS[args[0]]()
    quick = "--quick" in args
    if "--close" in args:
        close_hills(OUT / world.name, world.under)
        return
    cache = HERE.parent.parent / "artifacts" / "local" / "far"
    cache.mkdir(parents=True, exist_ok=True)
    store = cache / f"{world.name}.npz"
    if "--dress" not in args:
        wide, near = make_world(world, quick)
        np.savez(store, wide=wide[0], near=near[0], wide_m=wide[3], near_m=near[3])
    if "--shape" not in args:
        kept = np.load(store)
        dress(world, kept["wide"].astype(np.float32), kept["near"].astype(np.float32), kept["wide_m"], kept["near_m"], quick)


if __name__ == "__main__":
    main(sys.argv[1:])
