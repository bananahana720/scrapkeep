"""Paints a finished low mesh: every texel asks the recipe what the surface is at its place in the rig.

`Sheet` walks the triangles of an unwrapped mesh and knows, per texel, the place, the normal and the
tangent frame. A recipe answers with colour, height, roughness and metal; height becomes the normal map.
Scans are CC0 surfaces from the quarry folder, laid on by three axes in rig metres.
"""
import os

import bpy
import numpy as np

import clay

F = np.float32
QUARRY = os.environ.get("QUARRY", "/quarry")
_scans = {}


def scan(name, kind="Diffuse", size=1024):
    key = (name, kind, size)
    if key not in _scans:
        im = bpy.data.images.load(f"{QUARRY}/{name}/{name}_{kind}.jpg")
        im.colorspace_settings.name = "Non-Color"
        im.scale(size, size)
        px = np.empty(size * size * 4, F)
        im.pixels.foreach_get(px)
        px = px.reshape(size, size, 4)[..., :3]
        if kind == "Diffuse":
            px = np.where(px <= 0.04045, px / 12.92, ((px + 0.055) / 1.055) ** 2.4)
        _scans[key] = px.astype(F)
        bpy.data.images.remove(im)
    return _scans[key]


def _tap(px, u, v):
    s = px.shape[0]
    x, y = u * s - 0.5, v * s - 0.5
    i, j = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = (x - i)[:, None].astype(F), (y - j)[:, None].astype(F)
    a, b, c, d = px[j % s, i % s], px[j % s, (i + 1) % s], px[(j + 1) % s, i % s], px[(j + 1) % s, (i + 1) % s]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def lay_scan(name, kind, p, n, metres, size=1024, turn=None):
    """The scan at p, `metres` of rig space per tile, blended over the three axes."""
    px = scan(name, kind, size)
    if turn is not None:
        p, n = p @ turn, n @ turn
    w = np.abs(n) ** 6
    w /= np.maximum(w.sum(1), 1e-6)[:, None]
    q = p / metres
    return _tap(px, q[:, 1], q[:, 2]) * w[:, :1] + _tap(px, q[:, 0], q[:, 2]) * w[:, 1:2] + _tap(px, q[:, 0], q[:, 1]) * w[:, 2:3]


class Sheet:
    def __init__(self, ob, size, face_tag=None):
        me = ob.data
        me.calc_loop_triangles()
        me.calc_tangents(uvmap=me.uv_layers.active.name)
        nl = len(me.loops)
        uv = np.empty(nl * 2, F)
        me.uv_layers.active.data.foreach_get("uv", uv)
        uv = uv.reshape(-1, 2) * size
        co = clay.points(me)
        li = np.empty(nl, np.int32)
        me.loops.foreach_get("vertex_index", li)
        nor, tan, sign = np.empty(nl * 3, F), np.empty(nl * 3, F), np.empty(nl, F)
        me.loops.foreach_get("normal", nor)
        me.loops.foreach_get("tangent", tan)
        me.loops.foreach_get("bitangent_sign", sign)
        nor, tan = nor.reshape(-1, 3), tan.reshape(-1, 3)
        tris = np.empty(len(me.loop_triangles) * 3, np.int32)
        me.loop_triangles.foreach_get("loops", tris)
        tris = tris.reshape(-1, 3)
        poly = np.empty(len(me.loop_triangles), np.int32)
        me.loop_triangles.foreach_get("polygon_index", poly)
        tags = np.zeros(len(me.polygons), np.int32)
        if face_tag is not None:
            me.attributes[face_tag].data.foreach_get("value", tags)
        ys, xs, bs, ts = [], [], [], []
        for k, t in enumerate(tris):
            a, b, c = uv[t]
            lo = np.maximum(np.floor(np.minimum(np.minimum(a, b), c)).astype(int) - 1, 0)
            hi = np.minimum(np.ceil(np.maximum(np.maximum(a, b), c)).astype(int) + 1, size)
            den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
            if abs(den) < 1e-9:
                continue
            gx, gy = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]))
            gx, gy = gx.ravel(), gy.ravel()
            px, py = gx + 0.5 - c[0], gy + 0.5 - c[1]
            w0 = ((b[1] - c[1]) * px + (c[0] - b[0]) * py) / den
            w1 = ((c[1] - a[1]) * px + (a[0] - c[0]) * py) / den
            w2 = 1 - w0 - w1
            grow = 0.75 / max(np.sqrt(abs(den)), 1.0)
            ok = (w0 > -grow) & (w1 > -grow) & (w2 > -grow)
            if ok.any():
                ys.append(gy[ok]); xs.append(gx[ok])
                bs.append(np.stack([w0[ok], w1[ok], w2[ok]], 1)); ts.append(np.full(int(ok.sum()), k))
        self.size = size
        self.y, self.x = np.concatenate(ys), np.concatenate(xs)
        b, k = np.concatenate(bs).astype(F), np.concatenate(ts)
        lo = tris[k]
        mix = lambda arr: sum(arr[lo[:, i]] * b[:, i:i + 1] for i in range(3))
        self.p = mix(co[li])
        self.n = mix(nor)
        self.n /= np.maximum(clay.length(self.n), 1e-6)[:, None]
        self.t = mix(tan)
        self.t -= self.n * np.einsum("ij,ij->i", self.t, self.n)[:, None]
        self.t /= np.maximum(clay.length(self.t), 1e-6)[:, None]
        self.b = np.cross(self.n, self.t) * sign[lo[:, 0]][:, None]
        self.tag = tags[poly[k]]
        self.loops, self.bary, self.li = lo, b, li

    def vertex(self, values):
        """A per-vertex array carried to the texels."""
        values = np.asarray(values, F)
        flat = values.ndim == 1
        v = values[:, None] if flat else values
        out = sum(v[self.li[self.loops[:, i]]] * self.bary[:, i:i + 1] for i in range(3))
        return out[:, 0] if flat else out

    def image(self, values, fill=0.0, pad=8):
        v = np.asarray(values, F)
        v = v[:, None] if v.ndim == 1 else v
        px = np.full((self.size, self.size, v.shape[1]), fill, F)
        have = np.zeros((self.size, self.size), bool)
        px[self.y, self.x] = v
        have[self.y, self.x] = True
        for _ in range(pad):
            for ax, st in ((0, 1), (0, -1), (1, 1), (1, -1)):
                p2, h2 = np.roll(px, st, ax), np.roll(have, st, ax)
                take = h2 & ~have
                px[take] = p2[take]
                have |= take
        return px

    def bend(self, height, e=0.0007, true_n=None):
        """Tangent-space normal of the height function (metres) around each texel, as a colour.
        true_n: the way a denser surface faces there, when there is one."""
        du = (height(self.p + self.t * e, self.n) - height(self.p - self.t * e, self.n)) / (2 * e)
        dv = (height(self.p + self.b * e, self.n) - height(self.p - self.b * e, self.n)) / (2 * e)
        m = np.stack([-du, -dv, np.ones_like(du)], 1)
        if true_n is not None:
            w = true_n - self.t * du[:, None] - self.b * dv[:, None]
            m = np.stack([np.einsum("ij,ij->i", w, a) for a in (self.t, self.b, self.n)], 1)
            m[:, 2] = np.maximum(m[:, 2], 0.15)
        m /= clay.length(m)[:, None]
        return m * 0.5 + 0.5


def save(px, path, colour=False, quality=90):
    """px is linear (H, W, 1..4)."""
    h, w, c = px.shape
    out = np.ones((h, w, 4), F)
    out[..., :c] = np.clip(px, 0, 1)
    if c == 1:
        out[..., 1] = out[..., 2] = out[..., 0]
    if colour:
        a = out[..., :3]
        out[..., :3] = np.where(a <= 0.0031308, a * 12.92, 1.055 * np.maximum(a, 1e-8) ** (1 / 2.4) - 0.055)
    im = bpy.data.images.new(os.path.basename(path), w, h, alpha=c == 4, float_buffer=False)
    im.colorspace_settings.name = "Non-Color"
    im.alpha_mode = "CHANNEL_PACKED"
    im.pixels.foreach_set(out.ravel())
    im.filepath_raw = path
    im.file_format = "PNG"
    im.save()
    bpy.data.images.remove(im)
