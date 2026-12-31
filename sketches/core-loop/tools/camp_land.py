"""Shape Camp's side canyon, once, offline.

  python camp_land.py                    Camp's own ground
  python camp_land.py --far plateau.npz  only the collar and light of its far land, from the kept World 1 rings;
                                         then tools/far_bundle.py
  python camp_land.py --rim              only the solid beyond the rim, from the drawn ground as it stands

One height function gives every file: the two-metre grid the drawn rock is cut from
(tools/camp_cliff_bake.gd), the one-metre grid the ball rolls on, the half-metre net
the floor is drawn with, the marks people and the ball left on it, and the collar that
joins the World 1 far land. Metres are Camp's own: x east, z south, the gate is north.

Needs numpy, scipy, numba, pillow and zstandard, like far_land.py.
"""

import struct
import sys
from pathlib import Path

import numba as nb
import numpy as np
import zstandard
from PIL import Image
from scipy import ndimage

import far_land
from far_land import fbm, net, smooth, write_glb

HERE = Path(__file__).resolve().parent.parent
OUT = HERE / "assets" / "park" / "camp"
MODELS = HERE / "assets" / "models" / "camp"
HALF = 800.0      # half width of the two-metre grid
FLOOR = 128.0     # half width of what is drawn and rolled on finely
SOLID = 192       # half width of the ground the ball can touch
SLIT_M, SLIT_EDGE_M = 2.5, 0.4      # as in tools/park_bake.gd
SUN = (-4.0, 110.0)

# The canyon floor, clockwise from the closed south end. Everything outside is rock.
VALLEY = [(4, 161), (-14, 158), (-30, 146), (-48, 131), (-70, 108), (-87, 62), (-91, 10), (-95, -38), (-85, -84),
          (-61, -117), (-36, -136), (-31, -158), (-62, -222), (-190, -420), (-560, -1100), (1100, -1100), (1100, -560),
          (420, -290), (212, -178), (130, -126), (100, -86), (93, -40), (97, 10), (91, 60), (68, 106), (43, 133), (22, 154)]
WASH = [(12, 330), (4, 250), (12, 200), (4, 152), (42, 112), (70, 66), (76, 22), (69, -20), (75, -62), (98, -104), (160, -190), (380, -400), (900, -760)]
# Where the ball rolls: how many ruts lie side by side, how far they stray, how deep, then the line.
TRACKS = [
    (4, 1.7, 1.0, [(-7, 146), (-7, 126), (2, 104), (0, 70), (0, 34), (0.4, 0), (0, -30), (0, -71), (0, -112), (22, -220), (60, -420), (40, -900)]),
    (2, 0.7, 1.0, [(0, 18), (-10, 13), (-26, 9), (-38, 3)]),
    (2, 0.7, 0.9, [(-38, 3), (-32, -10), (-35, -24)]),
    (2, 0.8, 1.0, [(-35, -24), (-22, -40), (-7, -53), (0, -64)]),
    (2, 0.9, 1.0, [(0, 42), (13, 37), (27, 30), (41, 27)]),
    (2, 0.7, 0.8, [(41, 24), (37, 4), (32, -14), (37, -25)]),
    (2, 0.7, 0.9, [(37, -25), (21, -43), (7, -55), (0, -66)]),
    (2, 0.8, 0.9, [(0, 38), (-13, 35), (-29, 27), (-43, 25), (-55, 20), (-54, 6), (-40, 1)]),
    (1, 0.5, 0.7, [(-35, -26), (-47, -37), (-59, -46)]),
    (1, 0.9, 0.6, [(-59, -46), (-52, -66), (-28, -84), (0, -88), (26, -84), (52, -62), (60, -30), (62, 10), (55, 44), (30, 60), (2, 66)]),
]
# Where the crew's handcart went: two narrow wheels, a gauge apart, straight across everything else.
CARTS = [
    [(1, -61), (-11, -51), (-23, -37), (-33, -28)],
    [(29, -18), (15, -13), (3, -5), (-5, 5), (-14, 15), (-34, 25)],
    [(37, 23), (21, 18), (5, 15), (-9, 21), (-28, 29)],
    [(-7, 60), (3, 45), (13, 22), (25, -4), (33, -19)],
    [(-20, 36), (-9, 26), (-6, 12), (-9, 3)],
]
GAUGE = 1.5
# What the last rain left in the ruts: x, z, half length, half width, way it lies in degrees, and whether it still holds water.
POOLS = [(1.6, 15, 3.4, 0.95, 8, 1), (-2.2, 3.4, 1.5, 0.7, -20, 1), (-1.4, -21, 2.9, 0.8, -6, 1), (1.2, -47, 3.8, 1.25, 4, 1), (-3.0, -52, 1.7, 0.7, 24, 1),
         (-9.2, 11.6, 2.5, 0.85, 66, 1), (12.5, -50, 2.1, 0.8, 48, 1), (7.5, 26.5, 4.2, 2.6, 30, 0), (-21, 20, 4.6, 3.0, 10, 0), (17, -30, 3.8, 2.4, -30, 0)]
STRAYS = 24       # single ruts somebody left while playing about
FIRE = (-19.5, -13.5)
# Places that stand level: x, z, radius, edge.
PADS = [(-13, -4, 11, 7), (-40, -28, 11, 6), (-40, 1, 7, 5), (39, -28, 9, 6), (42, 24, 8, 6), (0, -71, 13, 9), (-33, 29, 4, 4)]


@nb.njit(cache=True, parallel=True)
def _nearest(x, z, p):
    """Distance to a bent line, and whether a level ray crosses it an odd number of times."""
    out, odd = np.empty(x.size, np.float32), np.zeros(x.size, nb.boolean)
    for k in nb.prange(x.size):
        px, pz, best, inside = x[k], z[k], 1e18, False
        for i in range(len(p) - 1):
            ax, az, ex, ez = p[i, 0], p[i, 1], p[i + 1, 0] - p[i, 0], p[i + 1, 1] - p[i, 1]
            t = min(1.0, max(0.0, ((px - ax) * ex + (pz - az) * ez) / max(ex * ex + ez * ez, 1e-9)))
            best = min(best, (px - ax - t * ex) ** 2 + (pz - az - t * ez) ** 2)
            if (az > pz) != (az + ez > pz) and px < ex * (pz - az) / ez + ax:
                inside = not inside
        out[k], odd[k] = best ** 0.5, inside
    return out, odd


def outside(x, z):
    """Metres into the rock, negative over the valley floor."""
    far, inside = _nearest(x.ravel().astype(np.float64), z.ravel().astype(np.float64), np.array(VALLEY + VALLEY[:1], np.float64))
    return np.where(inside, -far, far).reshape(x.shape)


def away(x, z, line):
    return _nearest(x.ravel().astype(np.float64), z.ravel().astype(np.float64), np.asarray(line, np.float64))[0].reshape(x.shape)


def basic(x, z):
    fall = 2.7 * smooth(-48, 48, z) + 13.0 * smooth(112, 250, z)
    return fall - 13.0 * smooth(-112, -460, z)


def height(x, z):
    """The solid ground, without what is finer than the two-metre grid."""
    x, z = x.astype(np.float32), z.astype(np.float32)
    d = outside(x, z).astype(np.float32)
    near = smooth(-60, -20, d)
    # Buttresses and alcoves, and narrower ribs on them.
    wall = d + near * (5.5 * fbm(401, x, z, 44, 3, 0.5) + 1.7 * fbm(402, x, z, 13, 2, 0.5))
    skirt = d + near * 3.0 * fbm(403, x, z, 27, 3, 0.5)
    rim = 29 + 17 * smooth(45, -60, x) - 8 * smooth(-95, -165, z) + 12 * smooth(80, 190, z) + 2.6 * fbm(404, x, z, 33, 3)
    cone = np.clip(0.19 + 0.085 * fbm(405, x, z, 31, 2), 0.07, 0.36)
    talus = cone * np.interp(skirt, [-25, -12, -2, 6], [0, 0.18, 0.86, 1.15])
    tread = 0.56 + 0.05 * fbm(406, x, z, 60, 2)
    cliff = np.interp(wall, [0, 3.4], [0, 1]) * (tread - 0.1) + np.interp(wall, [3.4, 9.0], [0, 0.07]) \
        + np.interp(wall, [9.0, 12.6], [0, 1]) * (1 - tread + 0.02) + np.interp(wall, [12.6, 60, 300], [0, 0.05, 0.14])
    up = rim * np.maximum(talus, cliff + 0.1 * smooth(-1, 2, wall))
    up *= smooth(440, 250, d)
    # Whoever gets up over the rim finds the ground climbing ever steeper before the solid ends, except in the north.
    edge = np.maximum(np.abs(x), z)
    up += 0.03 * np.clip(edge - (SOLID - 27), 0, 27) ** 2 * smooth(SOLID + 60, SOLID + 2, edge) * smooth(-118, -98, z)
    # Floor: a wash along the east side, swells between the places, a bank where no wall stands.
    floor = basic(x, z)
    open_floor = smooth(-10, -24, d)
    r = np.hypot(x, z)
    swell = 0.75 * fbm(407, x, z, 37, 3, 0.45) * open_floor
    for px, pz, wide, edge in PADS:
        swell *= smooth(wide, wide + edge, np.hypot(x - px, z - pz))
    swell *= smooth(1.5, 8, away(x, z, far_land.curve(TRACKS[0][3], 12)))
    bed = away(x + 3.0 * fbm(408, x, z, 30, 2), z, far_land.curve(WASH, 12))
    cut = -1.9 * smooth(10.5, 3.2, bed) + 0.35 * np.exp(-((bed - 12.5) / 3.0) ** 2)
    rim_line = r + 2.2 * fbm(409, x, z, 24, 2)
    bank = 2.7 * np.exp(-((rim_line - 100) / 6.5) ** 2) * smooth(-5, -26, d) * smooth(6, 14, np.abs(x)) * smooth(7, 15, bed)
    bank *= smooth(60, 40, z)
    lip = 0.9 * smooth(-84, -97, z) * smooth(-108, -99, z) * smooth(8, 5, np.abs(x))
    return (floor + swell * 1.0 + cut * smooth(6, -8, d) + bank + lip + up).astype(np.float32)


def two_metre(field, x, z):
    """The two triangles of each cell, split from b to c, as the solid ground and the drawn rock have them."""
    u, v = np.clip((x + HALF) / 2, 0, 799.999), np.clip((z + HALF) / 2, 0, 799.999)
    i, j = u.astype(int), v.astype(int)
    u, v = u - i, v - j
    a, b, c, d = field[j, i], field[j, i + 1], field[j + 1, i], field[j + 1, i + 1]
    return np.where(u + v <= 1, a + (b - a) * u + (c - a) * v, d + (c - d) * (1 - u) + (b - d) * (1 - v)).astype(np.float32)


def ruts():
    """Every single rut: how deep, and its line."""
    rng, out = np.random.default_rng(417), []
    for count, stray, faint, line in TRACKS:
        path = far_land.curve(line, 12)
        run = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(path, axis=0).T))])
        way = np.gradient(path, run, axis=0)
        left = np.stack([-way[:, 1], way[:, 0]], 1) / np.hypot(*way.T)[:, None]
        for k in range(count):
            waves = sum(np.sin(run / rng.uniform(5, 17) + rng.uniform(0, 6.3)) * a for a in (0.55, 0.45))
            aside = stray * (waves + (2 * (k + 0.5) / count - 1)) * 0.7
            out.append((faint * rng.uniform(0.6, 1.0), path + left * aside[:, None]))
    for line in CARTS:
        path = far_land.curve(line, 12)
        run = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(path, axis=0).T))])
        way = np.gradient(path, run, axis=0)
        left = np.stack([-way[:, 1], way[:, 0]], 1) / np.hypot(*way.T)[:, None]
        for side in (-0.5, 0.5):
            out.append((-rng.uniform(0.7, 0.95), path + left * GAUGE * side))
    for _ in range(STRAYS):
        at, way, bend = rng.uniform(-62, 62, 2), rng.uniform(0, 6.3), rng.uniform(-0.09, 0.09)
        line = [at]
        for _ in range(int(rng.uniform(14, 40))):
            bend = np.clip(bend + rng.normal(0, 0.02), -0.12, 0.12)
            way += bend * 1.5
            at = at + 1.5 * np.array([np.cos(way), np.sin(way)])
            line.append(at)
        out.append((rng.uniform(0.3, 0.55), np.array(line)))
    return out


def worn(x, z):
    """What rolling did: how deep in metres (a rim of pushed soil is negative), and how packed the ground is."""
    deep, rim, packed = (np.zeros(x.shape, np.float32) for _ in range(3))
    open_floor = smooth(-7, -13, outside(x, z))
    for faint, line in ruts():
        d = away(x, z, line)
        if faint < 0:
            deep = np.maximum(deep, -faint * 0.055 * np.exp(-(d / 0.17) ** 2))
            rim = np.maximum(rim, -faint * 0.016 * np.exp(-((d - 0.36) / 0.13) ** 2))
            packed = np.maximum(packed, -faint * 0.45 * smooth(0.42, 0.10, d))
            continue
        deep = np.maximum(deep, faint * 0.075 * np.exp(-(d / 0.5) ** 2))
        rim = np.maximum(rim, faint * 0.022 * np.exp(-((d - 0.95) / 0.27) ** 2))
        packed = np.maximum(packed, faint * smooth(1.35, 0.25, d))
    trodden = np.zeros(x.shape, np.float32)
    for px, pz, wide, edge in PADS:
        trodden = np.maximum(trodden, 0.62 * smooth(wide + edge * 0.5, wide * 0.4, np.hypot(x - px, z - pz)))
    trodden = np.maximum(trodden, 0.5 * smooth(5.5, 1.5, away(x, z, far_land.curve(TRACKS[0][3], 12))))
    packed = np.maximum(packed, trodden + 0.12 * fbm(421, x, z, 4.0, 3) * (trodden > 0))
    return (np.where(deep > 0.02, deep, deep - rim) * open_floor).astype(np.float32), packed * open_floor


def pools(x, z, deep):
    """Above 0.8 water stands, below that the ground is wet, and at 0.42 it dried and cracked."""
    out = np.zeros(x.shape, np.float32)
    ragged = fbm(451, x, z, 2.3, 4)
    for px, pz, long, wide, turn, full in POOLS:
        c, s = np.cos(np.radians(turn)), np.sin(np.radians(turn))
        u, v = (x - px) * s + (z - pz) * c, (x - px) * c - (z - pz) * s
        d = np.hypot(u / long, v / wide) - 0.34 * ragged - 3.0 * np.clip(deep, 0, 0.075)
        out = np.maximum(out, smooth(1.55, 0.72, d) if full else 0.46 * smooth(1.25, 0.95, d))
    return out


def save_gcpf(path, array, mode=2, block=4096):
    """The compressed file FileAccess.open_compressed() reads."""
    data, press = array.tobytes(), zstandard.ZstdCompressor(level=19)
    parts = [press.compress(data[k:k + block]) for k in range(0, len(data), block)]
    if len(data) % block == 0:
        parts.append(press.compress(b""))
    path.write_bytes(struct.pack("<4sIII", b"GCPF", mode, block, len(data)) + struct.pack(f"<{len(parts)}I", *map(len, parts)) + b"".join(parts))
    print(f"  {path.name} {path.stat().st_size / 1e6:.2f} MB")


def under_rock(x, z):
    """How surely the drawn rock covers the ground, 0 to 1, as far as tools/camp_cliff_bake.gd has said."""
    path = OUT / "cliff_mask.bin"
    if not path.exists():
        return np.zeros(x.shape, np.float32)
    raw = path.read_bytes()
    _, block, size = struct.unpack_from("<III", raw, 4)
    count = size // block + 1
    at, out = 16 + 4 * count, b""
    for length in struct.unpack_from(f"<{count}I", raw, 16):
        out += zstandard.ZstdDecompressor().decompress(raw[at:at + length], max_output_size=block)
        at += length
    mask = np.frombuffer(out[:size], np.uint8).reshape(801, 801).astype(np.float32)
    mask = ndimage.minimum_filter(mask, 3)
    return smooth(236, 250, ndimage.map_coordinates(mask, [(z + HALF) / 2, (x + HALF) / 2], order=1))


def care(x, z, rolled=1.0, rim=0.25):
    """How much an error in the drawn ground counts: most where the ball rolls, less over the rim, least behind the rock."""
    into, solid = outside(x, z), np.maximum(np.abs(x), np.abs(z)) <= SOLID
    out = np.where(solid & (into < 25), rolled, np.where(into > 20, rim, 1.0))
    return (out * (1 - 0.9 * under_rock(x, z))).astype(np.float32)


def close_slits(ground):
    """Fills every gap one or two grid points wide and deeper than SLIT_M, in place, as close_slits in
    tools/park_bake.gd does for a park: a ball of 1 m radius falls into one."""
    plus = np.array([[0, 1, 0], [1, 1, 1], [0, 1, 0]], bool)
    deep = ndimage.grey_erosion(ndimage.grey_dilation(ground, footprint=plus), footprint=plus) - ground
    seen, _ = ndimage.label(deep > SLIT_EDGE_M, np.ones((3, 3)))
    slit = np.isin(seen, np.setdiff1d(np.unique(seen[deep > SLIT_M]), 0))
    ground[slit] += deep[slit]
    print(f"  {slit.sum()} points in slits filled")
    return ground


def joined(a, b):
    """Two pieces of land in one draw."""
    return np.concatenate([a[0], b[0]]), np.concatenate([a[1], b[1]]), np.concatenate([a[2], b[2] + len(a[0])]).astype(np.uint32)


def rim(ground):
    """The solid beyond the rim, for a ball that got over it: the drawn net itself, on the two-metre grid.
    Behind the drawn rock nobody sees the net, so there it stays the ground the rock is cut from."""
    pos, _, tri = far_land.read_mesh(MODELS / "camp_ground.glb")
    drawn = ground.copy()
    for a, b, c in pos[tri].astype(np.float64):
        lo, hi = np.minimum(np.minimum(a, b), c), np.maximum(np.maximum(a, b), c)
        i = np.arange(int(np.ceil((lo[0] + HALF) / 2)), int((hi[0] + HALF) // 2) + 1)
        j = np.arange(int(np.ceil((lo[2] + HALF) / 2)), int((hi[2] + HALF) // 2) + 1)[:, None]
        turn = (b[2] - c[2]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[2] - c[2])
        if not i.size or not j.size or abs(turn) < 1e-9:
            continue
        x, z = i * 2 - HALF - c[0], j * 2 - HALF - c[2]
        u, v = ((b[2] - c[2]) * x + (c[0] - b[0]) * z) / turn, ((c[2] - a[2]) * x + (a[0] - c[0]) * z) / turn
        under = (u > -1e-6) & (v > -1e-6) & (u + v < 1 + 1e-6)
        piece = drawn[j[0, 0]:j[-1, 0] + 1, i[0]:i[-1] + 1]
        piece[under] = (u * a[1] + v * b[1] + (1 - u - v) * c[1])[under]
    x, z = np.meshgrid(np.arange(801) * 2.0 - HALF, np.arange(801) * 2.0 - HALF)
    out = drawn + (ground - drawn) * under_rock(x, z)
    inner = np.maximum(np.abs(x), np.abs(z)) <= SOLID
    solid = np.frombuffer(far_land.read_gcpf(OUT / "solid.bin"), np.float32).reshape(2 * SOLID + 1, 2 * SOLID + 1)
    out[inner] = solid[::2, ::2].ravel()
    save_gcpf(OUT / "rim.bin", out.astype(np.float32))


def dress_far(ground, path):
    world, kept = far_land.Plateau(), np.load(path)
    s = np.arange(2048) - 1024.0
    full = height(*np.meshgrid(s, s))
    inner = np.arange(1601) - HALF
    full[224:1825, 224:1825] = two_metre(ground, *np.meshgrid(inner, inner))
    far_land.dress_park(world, "camp", {"sun": SUN, "y": -150.0, "dam": False}, kept["wide"].astype(np.float32),
                        kept["near"].astype(np.float32), kept["near_m"], full)


def main(args):
    OUT.mkdir(parents=True, exist_ok=True)
    c = np.arange(801) * 2.0 - HALF
    x, z = np.meshgrid(c, c)
    ground = close_slits(height(x, z))
    if "--rim" in args:
        return rim(ground)
    if "--far" in args:
        return dress_far(ground, args[args.index("--far") + 1])
    save_gcpf(OUT / "ground.bin", ground)
    gz, gx = np.gradient(ground, 2.0)
    steep = np.hypot(gx, gz)
    foot = ndimage.distance_transform_edt(steep < 1.0) * 2.0
    deposits = np.zeros((801, 801, 4), np.uint8)
    deposits[..., 0] = 255
    deposits[..., 1] = np.clip(foot / 24, 0, 1) * 255
    deposits[..., 2] = np.clip(steep, 0, 1) * 255
    deposits[..., 3] = np.clip(away(x, z, far_land.curve(WASH, 12)) / 24, 0, 1) * 255
    save_gcpf(OUT / "deposits.bin", deposits)

    # The floor in half metres. By a wall it is the coarse grid, so rock and ground agree.
    held = ndimage.gaussian_filter(ndimage.binary_dilation(steep > 0.95, iterations=3).astype(np.float32), 1.0)
    n = int(4 * SOLID + 1)
    f = np.linspace(-SOLID, SOLID, n)
    fx, fz = np.meshgrid(f, f)
    hold = np.clip(ndimage.map_coordinates(held, [(fz + HALF) / 2, (fx + HALF) / 2], order=1) * 1.6, 0, 1)
    deep, packed = worn(fx, fz)
    free = 1 - hold
    grit = 0.028 * fbm(422, fx, fz, 2.6, 2) * (1 - packed)
    fine = two_metre(ground, fx, fz) * hold + (height(fx, fz) - deep + grit) * free
    solid = fine[::2, ::2]
    save_gcpf(OUT / "solid.bin", solid.astype(np.float32))
    k = int(2 * (SOLID - FLOOR))
    inner = fine[k:-k, k:-k].astype(np.float32)
    near = net(inner, FLOOR, -1.0, 1, 2, 70500, 0, 1.2e-5, eye=0.0, care=care(fx[k:-k, k:-k], fz[k:-k, k:-k]))
    outer = ground.copy()
    # As far as the ball can roll, the coarse ground is drawn where it is solid.
    rolled = np.abs(c) <= SOLID
    outer[np.ix_(rolled, rolled)] = solid[::2, ::2]
    at = np.abs(c) <= FLOOR
    outer[np.ix_(at, at)] = inner[::4, ::4]
    rest = net(outer, HALF, FLOOR, 2, 8, 20000, 0, 1e-9, eye=0.0, care=care(x, z, 6.0, 1.2))
    write_glb(MODELS / "camp_ground.glb", {"Ground": joined(near, rest)})
    rim(ground)

    # Marks at an eighth of a metre: packed by rolling, gravel, damp, and the ruts' own relief.
    m = (np.arange(2048) + 0.5) / 2048 * 2 * FLOOR - FLOOR
    mx, mz = np.meshgrid(m.astype(np.float32), m.astype(np.float32))
    deep, packed = worn(mx, mz)
    d, bed = outside(mx, mz), away(mx, mz, far_land.curve(WASH, 12))
    rough = 0.5 + 0.22 * fbm(441, mx, mz, 7, 4)
    gravel = smooth(9, 4, bed + 3 * (rough - 0.5)) * (0.3 + 0.6 * rough)
    fire = np.hypot(mx - FIRE[0], mz - FIRE[1])
    gravel = np.maximum(gravel, 0.95 * smooth(5.6, 3.4, fire + 2.2 * (rough - 0.5)))
    gravel = np.maximum(gravel, 0.55 * smooth(0.70, 0.92, 0.5 + 0.25 * fbm(442, mx, mz, 13, 3)))
    damp = 0.7 * smooth(5.0, 2.0, bed + 5 * (0.5 + 0.3 * fbm(443, mx, mz, 14, 3)))
    damp = np.maximum(damp, smooth(2.4, 0.5, bed) * smooth(0.52, 0.75, 0.5 + 0.4 * fbm(444, mx, mz, 11, 3)))
    damp = np.maximum(damp, pools(mx, mz, deep))
    gravel *= 1 - smooth(0.3, 0.6, damp)
    marks = np.stack([packed, np.clip(gravel, 0, 1) * (1 - 0.8 * np.clip(packed, 0, 1)), damp, 0.25 + deep * 9.0], -1)
    path = OUT / "marks.png"
    Image.fromarray((np.clip(marks, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(path, optimize=True)
    far_land.settings(path, "exact")
    note = Path(str(path) + ".import")
    note.write_text(note.read_text().replace("mipmaps/generate=false", "mipmaps/generate=true"))


if __name__ == "__main__":
    main(sys.argv[1:])
