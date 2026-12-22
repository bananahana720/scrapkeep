"""A small 2.5D painter for leaf, needle, blade and bark textures, and its PNG writer.

Everything is drawn as tapered capsules with a depth of their own, so a needle that
crosses another one hides it, each gets a round normal, and what lies deep in a sprig
comes out darker. Coordinates are pixels of the finished tile, y up.
"""
import math
import struct
import zlib

import numpy as np

SS = 3


class Sheet:
    def __init__(self, width, height, wrap=False):
        self.w, self.h, self.wrap = width, height, wrap
        shape = (height * SS, width * SS)
        self.depth = np.full(shape, -1e9, np.float32)
        self.color = np.zeros(shape + (3,), np.float32)
        self.normal = np.zeros(shape + (3,), np.float32)

    def capsule(self, p0, p1, r0, r1, c0, c1=None, flat=0.6):
        """p = (x, y, z); c = sRGB 0..255. flat squeezes the round profile's depth."""
        c1 = c0 if c1 is None else c1
        if self.wrap:
            for dx in (-self.w, 0, self.w):
                for dy in (-self.h, 0, self.h):
                    self._capsule((p0[0] + dx, p0[1] + dy, p0[2]), (p1[0] + dx, p1[1] + dy, p1[2]), r0, r1, c0, c1, flat)
        else:
            self._capsule(p0, p1, r0, r1, c0, c1, flat)

    def _capsule(self, p0, p1, r0, r1, c0, c1, flat):
        ax, ay, az = p0[0] * SS, p0[1] * SS, p0[2] * SS
        bx, by, bz = p1[0] * SS, p1[1] * SS, p1[2] * SS
        ra, rb = r0 * SS, r1 * SS
        rm = max(ra, rb) + 1
        x0, x1 = max(0, int(min(ax, bx) - rm)), min(self.w * SS, int(max(ax, bx) + rm) + 1)
        y0, y1 = max(0, int(min(ay, by) - rm)), min(self.h * SS, int(max(ay, by) + rm) + 1)
        if x0 >= x1 or y0 >= y1:
            return
        ys, xs = np.mgrid[y0:y1, x0:x1].astype(np.float32)
        xs += 0.5
        ys += 0.5
        dx, dy = bx - ax, by - ay
        t = np.clip(((xs - ax) * dx + (ys - ay) * dy) / max(dx * dx + dy * dy, 1e-6), 0.0, 1.0)
        ox, oy = xs - (ax + dx * t), ys - (ay + dy * t)
        r = ra + (rb - ra) * t
        q = np.sqrt(ox * ox + oy * oy) / np.maximum(r, 1e-3)
        inside = q < 1.0
        high = np.sqrt(np.clip(1.0 - q * q, 0.0, 1.0))
        z = az + (bz - az) * t + high * r * flat
        hit = inside & (z > self.depth[y0:y1, x0:x1])
        if not hit.any():
            return
        self.depth[y0:y1, x0:x1][hit] = z[hit]
        c = np.asarray(c0, np.float32) + (np.asarray(c1, np.float32) - np.asarray(c0, np.float32)) * t[..., None]
        self.color[y0:y1, x0:x1][hit] = c[hit]
        nx = ox / np.maximum(r, 1e-3) * flat
        ny = oy / np.maximum(r, 1e-3) * flat
        nz = high * 0.8 + 0.2
        n = np.stack([nx, ny, nz], -1)
        n /= np.linalg.norm(n, axis=-1, keepdims=True)
        self.normal[y0:y1, x0:x1][hit] = n[hit]

    def path(self, points, r0, r1, c0, c1=None, flat=0.6):
        c1 = c0 if c1 is None else c1
        n = len(points) - 1
        for i in range(n):
            a, b = i / n, (i + 1) / n
            self.capsule(points[i], points[i + 1], r0 + (r1 - r0) * a, r0 + (r1 - r0) * b,
                         _lerp(c0, c1, a), _lerp(c0, c1, b), flat)

    def resolve(self, shade=0.45, reach=10.0, grain=0.07, seed=1):
        """(rgb, alpha, normal) at tile size, top row first. shade darkens what lies below
        its surroundings."""
        mask = self.depth > -1e8
        depth = np.where(mask, self.depth, 0.0)
        cover = mask.astype(np.float32)
        r = max(1, int(reach * SS))
        around = _box(depth * cover, r, self.wrap) / np.maximum(_box(cover, r, self.wrap), 1e-4)
        ao = 1.0 - shade * np.clip((around - depth) / (reach * SS), 0.0, 1.0)
        rng = np.random.default_rng(seed)
        coarse = rng.random((self.h // 3 + 1, self.w // 3 + 1)).astype(np.float32)
        noise = np.kron(coarse, np.ones((3 * SS, 3 * SS), np.float32))[: self.h * SS, : self.w * SS]
        color = self.color * (ao * (1.0 + grain * (noise * 2.0 - 1.0)))[..., None]

        def down(a):
            s = a.reshape((self.h, SS, self.w, SS) + a.shape[2:])
            return s.sum(axis=(1, 3))

        count = down(cover)
        rgb = down(color * cover[..., None]) / np.maximum(count, 1e-4)[..., None]
        normal = down(self.normal * cover[..., None]) / np.maximum(count, 1e-4)[..., None]
        normal[count < 0.5] = (0.0, 0.0, 1.0)
        normal /= np.maximum(np.linalg.norm(normal, axis=-1, keepdims=True), 1e-4)
        alpha = count / (SS * SS)
        rgb = bleed(rgb, alpha > 0.0, self.wrap)
        return np.clip(rgb, 0, 255)[::-1], alpha[::-1], normal[::-1]


def bleed(rgb, known, wrap=False, steps=24):
    """Carry edge colours out into the empty pixels, so a mipmap never mixes in black."""
    rgb, known = rgb.copy(), known.copy()
    for _ in range(steps):
        if known.all():
            break
        total = np.zeros_like(rgb)
        hits = np.zeros(known.shape, np.float32)
        for axis, step in ((0, 1), (0, -1), (1, 1), (1, -1)):
            k = np.roll(known, step, axis)
            v = np.roll(rgb, step, axis)
            if not wrap:
                edge = [slice(None), slice(None)]
                edge[axis] = 0 if step == 1 else -1
                k[tuple(edge)] = False
            total += v * k[..., None]
            hits += k
        grow = (~known) & (hits > 0)
        rgb[grow] = total[grow] / hits[grow][:, None]
        known |= grow
    if not known.all() and known.any():
        rgb[~known] = rgb[known].mean(axis=0)
    return rgb


def _box(a, r, wrap):
    for axis in (0, 1):
        pad = [(0, 0), (0, 0)]
        pad[axis] = (r + 1, r)
        p = np.pad(a, pad, mode="wrap" if wrap else "edge")
        c = np.cumsum(p, axis=axis, dtype=np.float64)
        hi = [slice(None), slice(None)]
        lo = [slice(None), slice(None)]
        hi[axis] = slice(2 * r + 1, None)
        lo[axis] = slice(0, -(2 * r + 1))
        a = ((c[tuple(hi)] - c[tuple(lo)]) / (2 * r + 1)).astype(np.float32)
    return a


def _lerp(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def write_png(path, image):
    """image: (h, w, 3 or 4) uint8, top row first. The same pixels give the same bytes."""
    h, w, channels = image.shape
    kind = {3: 2, 4: 6}[channels]
    raw = b"".join(b"\x00" + image[y].tobytes() for y in range(h))

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, kind, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def turn(v, angle):
    c, s = math.cos(angle), math.sin(angle)
    return (v[0] * c - v[1] * s, v[0] * s + v[1] * c)
