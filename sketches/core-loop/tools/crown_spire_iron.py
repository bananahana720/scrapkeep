#!/usr/bin/env python3
"""Forged blackened ironwork for the Crown's spire and its split 40 m halves.

Reads the live granite triangles of landmark_spire.glb so every band, clamp,
rod bracket, anchor shoe, and ladder rung hugs the actual rock surface.
Reuses the existing ``steel`` slot on landmark_spire.glb (no new material,
no new collider, no changes to nodes or rock meshes) and the existing
``cast_bronze`` slot on crown_spire_left.glb / crown_spire_right.glb (keeping
node names, material names, and surface indices intact).

    python3 tools/crown_spire_iron.py make
"""

import json
import math
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PARK_DIR = ROOT / "assets" / "models" / "park"
W3_DIR = ROOT / "assets" / "models" / "world_three"

CUT_Y = 38.0
WALL_M = 15.0
WALLS = [(15.0 + 30.0 * k, WALL_M * math.cos(math.radians(15.0))) for k in range(12)]

# Matte blackened forged iron, dark umber rust, scorched char (linear RGB).
# Strictly zero bright metal, red, orange, or emission.
IRON_BLK = (0.11, 0.11, 0.12)
IRON_RUST = (0.20, 0.135, 0.105)
IRON_CHAR = (0.045, 0.042, 0.044)


# ---------------------------------------------------------------------------
# Vector & color helpers (stdlib only)
# ---------------------------------------------------------------------------

def vadd(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def vsub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def vmul(a, s):
    return (a[0] * s, a[1] * s, a[2] * s)


def vdot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def vcross(a, b):
    return (
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    )


def vlen(a):
    return math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])


def vnorm(a):
    ln = vlen(a)
    return (a[0] / ln, a[1] / ln, a[2] / ln) if ln > 1e-8 else (0.0, 1.0, 0.0)


def vlerp(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


def clerp(a, b, t):
    t = max(0.0, min(1.0, t))
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


def iron_tone(seed_val):
    """Smooth forged-iron blend between matte blackened iron and dark umber rust."""
    w = 0.5 + 0.5 * math.sin(seed_val * 1.73 + math.cos(seed_val * 0.87) * 1.4)
    return clerp(IRON_BLK, IRON_RUST, w * 0.62)


def wall_dist(x, z):
    return max(x * math.sin(math.radians(a)) + z * math.cos(math.radians(a)) - d for a, d in WALLS)


def clamp_inside_wall(p, margin=0.04):
    """Push (x, y, z) inside the 12-gon collider wall when y < 60 m."""
    if p[1] >= 60.0 or p[1] <= 0.25:
        return p
    wd = wall_dist(p[0], p[2])
    if wd <= -margin:
        return p
    r = math.hypot(p[0], p[2])
    if r < 1e-6:
        return p
    scale = max(0.1, (r - (wd + margin)) / r)
    return (p[0] * scale, p[1], p[2] * scale)


# ---------------------------------------------------------------------------
# glTF binary read / write helpers
# ---------------------------------------------------------------------------

def read_glb(path):
    blob = Path(path).read_bytes()
    clen = struct.unpack_from("<I", blob, 12)[0]
    head = json.loads(blob[20:20 + clen].decode("utf-8"))
    bin_data = bytearray(blob[28 + clen:])
    return head, bin_data


def get_accessor(head, bin_data, idx):
    acc = head["accessors"][idx]
    bv = head["bufferViews"][acc["bufferView"]]
    ctype = acc["componentType"]
    fmt_map = {5126: ("f", 4), 5125: ("I", 4), 5123: ("H", 2), 5121: ("B", 1)}
    fmt, _ = fmt_map[ctype]
    width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[acc["type"]]
    off = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    vals = struct.unpack_from(f"<{acc['count'] * width}{fmt}", bin_data, off)
    norm = 1.0
    if acc.get("normalized"):
        norm = 255.0 if ctype == 5121 else (65535.0 if ctype == 5123 else 1.0)
    if width == 1:
        return list(vals)
    return [tuple(v / norm for v in vals[k * width:(k + 1) * width]) for k in range(acc["count"])]


def add_accessor(head, bin_data, data, kind, target):
    while len(bin_data) % 4:
        bin_data.append(0)
    offset = len(bin_data)
    if kind == "SCALAR":
        payload = struct.pack(f"<{len(data)}I", *data)
        ctype = 5125
        count = len(data)
        acc = {"componentType": ctype, "count": count, "type": kind}
    else:
        flat = [c for row in data for c in row]
        payload = struct.pack(f"<{len(flat)}f", *flat)
        ctype = 5126
        count = len(data)
        acc = {"componentType": ctype, "count": count, "type": kind}
        if kind == "VEC3" and count > 0:
            acc["min"] = [min(r[i] for r in data) for i in range(3)]
            acc["max"] = [max(r[i] for r in data) for i in range(3)]
    bin_data.extend(payload)
    head["bufferViews"].append({
        "buffer": 0,
        "byteOffset": offset,
        "byteLength": len(payload),
        "target": target,
    })
    acc["bufferView"] = len(head["bufferViews"]) - 1
    head["accessors"].append(acc)
    return len(head["accessors"]) - 1


def make_primitive(head, bin_data, mesh, mat_idx, with_uv=True):
    attrs = {
        "POSITION": add_accessor(head, bin_data, mesh.pos, "VEC3", 34962),
        "NORMAL": add_accessor(head, bin_data, mesh.nor, "VEC3", 34962),
        "COLOR_0": add_accessor(head, bin_data, mesh.col, "VEC4", 34962),
    }
    if with_uv:
        attrs["TEXCOORD_0"] = add_accessor(head, bin_data, mesh.uv, "VEC2", 34962)
    return {
        "attributes": attrs,
        "indices": add_accessor(head, bin_data, mesh.idx, "SCALAR", 34963),
        "material": mat_idx,
    }


def pack_glb(path, head, bin_data):
    used = []
    seen = set()
    for m in head["meshes"]:
        for p in m["primitives"]:
            for a in list(p["attributes"].values()) + [p["indices"]]:
                if a not in seen:
                    seen.add(a)
                    used.append(a)
    new_acc, new_bv, out = [], [], bytearray()
    remap = {}
    for old_idx in used:
        acc = dict(head["accessors"][old_idx])
        bv = dict(head["bufferViews"][acc["bufferView"]])
        start = bv.get("byteOffset", 0)
        while len(out) % 4:
            out.append(0)
        bv["byteOffset"] = len(out)
        out.extend(bin_data[start:start + bv["byteLength"]])
        acc["bufferView"] = len(new_bv)
        new_bv.append(bv)
        remap[old_idx] = len(new_acc)
        new_acc.append(acc)
    for m in head["meshes"]:
        for p in m["primitives"]:
            p["attributes"] = {k: remap[v] for k, v in p["attributes"].items()}
            p["indices"] = remap[p["indices"]]
    while len(out) % 4:
        out.append(0)
    head["accessors"] = new_acc
    head["bufferViews"] = new_bv
    head["buffers"] = [{"byteLength": len(out)}]
    js = json.dumps(head, separators=(",", ":")).encode("utf-8")
    while len(js) % 4:
        js += b" "
    body = struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(out), 0x004E4942) + bytes(out)
    Path(path).write_bytes(struct.pack("<4sII", b"glTF", 2, 12 + len(body)) + body)


# ---------------------------------------------------------------------------
# Closed manifold ironwork mesh builder (strict outward winding, smooth VC)
# ---------------------------------------------------------------------------

class IronMesh:
    def __init__(self, clamp_wall=False):
        self.pos = []
        self.nor = []
        self.uv = []
        self.col = []
        self.idx = []
        self.clamp_wall = clamp_wall

    def _p(self, p):
        return clamp_inside_wall(p) if self.clamp_wall else p

    def add_quad_vc(self, a, b, c, d, ca, cb, cc, cd, uv_scale=1.0):
        a, b, c, d = self._p(a), self._p(b), self._p(c), self._p(d)
        n = vnorm(vcross(vsub(b, a), vsub(c, a)))
        base = len(self.pos)
        u_len = vlen(vsub(b, a)) * uv_scale
        v_len = vlen(vsub(d, a)) * uv_scale
        self.pos.extend([a, b, c, d])
        self.nor.extend([n, n, n, n])
        self.uv.extend([(0.0, 0.0), (u_len, 0.0), (u_len, v_len), (0.0, v_len)])
        self.col.extend([
            (ca[0], ca[1], ca[2], 1.0),
            (cb[0], cb[1], cb[2], 1.0),
            (cc[0], cc[1], cc[2], 1.0),
            (cd[0], cd[1], cd[2], 1.0),
        ])
        self.idx.extend([base, base + 1, base + 2, base, base + 2, base + 3])

    def add_ring_prism(self, rings, colors, closed_ends=True):
        """Closed manifold tube with smooth vertex-color interpolation across rings."""
        m = len(rings)
        n = len(rings[0])

        def r_center(r):
            return (
                sum(p[0] for p in r) / n,
                sum(p[1] for p in r) / n,
                sum(p[2] for p in r) / n,
            )

        centers = [r_center(r) for r in rings]
        a0, b0, c0, d0 = rings[0][0], rings[0][1], rings[1][1], rings[1][0]
        n0 = vcross(vsub(b0, a0), vsub(c0, a0))
        mid0 = vmul(vadd(vadd(a0, b0), vadd(c0, d0)), 0.25)
        out0 = vsub(mid0, vlerp(centers[0], centers[1], 0.5))
        flip = vdot(n0, out0) < 0.0

        def ring_col(i):
            return colors[i] if isinstance(colors, list) else colors

        for i in range(m - 1):
            c_a = ring_col(i)
            c_b = ring_col(i + 1)
            r0, r1 = rings[i], rings[i + 1]
            for j in range(n):
                jn = (j + 1) % n
                if flip:
                    self.add_quad_vc(r0[jn], r0[j], r1[j], r1[jn], c_a, c_a, c_b, c_b)
                else:
                    self.add_quad_vc(r0[j], r0[jn], r1[jn], r1[j], c_a, c_a, c_b, c_b)

        if closed_ends:
            self._add_cap(rings[0], centers[0], vsub(centers[0], centers[1]), ring_col(0))
            self._add_cap(rings[-1], centers[-1], vsub(centers[-1], centers[-2]), ring_col(m - 1))

    def _add_cap(self, ring, center, outward, color):
        n = len(ring)
        pc = self._p(center)
        pts = [self._p(p) for p in ring]
        out_n = vnorm(outward)
        rgba = (color[0], color[1], color[2], 1.0)
        t_n = vcross(vsub(pts[0], pc), vsub(pts[1], pc))
        flip = vdot(t_n, out_n) < 0.0
        for j in range(n):
            jn = (j + 1) % n
            a, b = (pts[jn], pts[j]) if flip else (pts[j], pts[jn])
            base = len(self.pos)
            self.pos.extend([pc, a, b])
            self.nor.extend([out_n, out_n, out_n])
            self.uv.extend([(0.5, 0.5), (0.0, 0.0), (1.0, 0.0)])
            self.col.extend([rgba, rgba, rgba])
            self.idx.extend([base, base + 1, base + 2])

    def add_box(self, center, axis_x, axis_y, axis_z, hx, hy, hz, color):
        ax = vmul(vnorm(axis_x), hx)
        ay = vmul(vnorm(axis_y), hy)
        az = vmul(vnorm(axis_z), hz)
        r0 = [
            vadd(vsub(vsub(center, ax), ay), vmul(az, -1.0)),
            vadd(vsub(vadd(center, ax), ay), vmul(az, -1.0)),
            vadd(vadd(vadd(center, ax), ay), vmul(az, -1.0)),
            vadd(vadd(vsub(center, ax), ay), vmul(az, -1.0)),
        ]
        r1 = [vadd(p, vmul(az, 2.0)) for p in r0]
        self.add_ring_prism([r0, r1], color, closed_ends=True)

    def add_axis_box(self, center, sx, sy, sz, color):
        self.add_box(center, (1, 0, 0), (0, 1, 0), (0, 0, 1), sx * 0.5, sy * 0.5, sz * 0.5, color)

    def add_beam(self, p0, p1, r0, r1=None, sides=6, color=IRON_BLK):
        if r1 is None:
            r1 = r0
        d = vsub(p1, p0)
        if vlen(d) < 1e-4:
            return
        t = vnorm(d)
        up = (0.0, 1.0, 0.0) if abs(t[1]) < 0.9 else (1.0, 0.0, 0.0)
        u = vnorm(vcross(t, up))
        v = vcross(t, u)
        rings = []
        for p, r in ((p0, r0), (p1, r1)):
            ring = []
            for k in range(sides):
                a = 2.0 * math.pi * k / sides
                ring.append(vadd(p, vadd(vmul(u, math.cos(a) * r), vmul(v, math.sin(a) * r))))
            rings.append(ring)
        self.add_ring_prism(rings, color, closed_ends=True)

    def add_polyline_beam(self, pts, radii, sides=6, colors=IRON_BLK):
        rings = []
        for i, p in enumerate(pts):
            if i == 0:
                t = vnorm(vsub(pts[1], pts[0]))
            elif i == len(pts) - 1:
                t = vnorm(vsub(pts[-1], pts[-2]))
            else:
                t = vnorm(vadd(vsub(pts[i], pts[i - 1]), vsub(pts[i + 1], pts[i])))
            up = (0.0, 1.0, 0.0) if abs(t[1]) < 0.9 else (1.0, 0.0, 0.0)
            u = vnorm(vcross(t, up))
            v = vcross(t, u)
            r = radii[i] if isinstance(radii, list) else radii
            ring = []
            for k in range(sides):
                a = 2.0 * math.pi * k / sides
                ring.append(vadd(p, vadd(vmul(u, math.cos(a) * r), vmul(v, math.sin(a) * r))))
            rings.append(ring)
        self.add_ring_prism(rings, colors, closed_ends=True)

    def add_strap(self, pts, height, thickness, colors, normals=None, embed=0.28):
        """Extrude a rectangular forged strap along a 3D polyline with outward normals."""
        rings = []
        for i, p in enumerate(pts):
            if i == 0:
                t = vnorm(vsub(pts[1], pts[0]))
            elif i == len(pts) - 1:
                t = vnorm(vsub(pts[-1], pts[-2]))
            else:
                t = vnorm(vadd(vsub(pts[i], pts[i - 1]), vsub(pts[i + 1], pts[i])))
            n_hint = (p[0], 0.0, p[2]) if normals is None else normals[i]
            n = vnorm(n_hint)
            b = vnorm(vcross(n, t))
            if b[1] < 0.0:
                b = vmul(b, -1.0)
            n = vnorm(vcross(t, b))
            if vdot(n, n_hint) < 0.0:
                n = vmul(n, -1.0)
            hh = height * 0.5
            ring = [
                vadd(vadd(p, vmul(n, -embed)), vmul(b, -hh)),
                vadd(vadd(p, vmul(n, thickness)), vmul(b, -hh)),
                vadd(vadd(p, vmul(n, thickness)), vmul(b, hh)),
                vadd(vadd(p, vmul(n, -embed)), vmul(b, hh)),
            ]
            rings.append(ring)
        self.add_ring_prism(rings, colors, closed_ends=True)

    def shift(self, offset):
        m = IronMesh(clamp_wall=False)
        m.pos = [vsub(p, offset) for p in self.pos]
        m.nor = list(self.nor)
        m.uv = list(self.uv)
        m.col = list(self.col)
        m.idx = list(self.idx)
        return m

    def tri_count(self):
        return len(self.idx) // 3


# ---------------------------------------------------------------------------
# Granite surface sampler (exact rays against landmark_spire.glb)
# ---------------------------------------------------------------------------

def extract_rock_tris(head, bin_data, node_names):
    tris = []
    for node in head["nodes"]:
        nm = node.get("name", "")
        if nm not in node_names:
            continue
        tx, ty, tz = node.get("translation", (0.0, 0.0, 0.0))
        mesh = head["meshes"][node["mesh"]]
        for row in mesh["primitives"]:
            if head["materials"][row["material"]]["name"] != "elastomer":
                continue
            pos = [(p[0] + tx, p[1] + ty, p[2] + tz) for p in get_accessor(head, bin_data, row["attributes"]["POSITION"])]
            idx = get_accessor(head, bin_data, row["indices"])
            for k in range(0, len(idx), 3):
                a, b, c = pos[idx[k]], pos[idx[k + 1]], pos[idx[k + 2]]
                tris.append((min(a[1], b[1], c[1]), max(a[1], b[1], c[1]), a, b, c))
    return tris


def slice_segments_at_y(tris, y0):
    segs = []
    for ymin, ymax, a, b, c in tris:
        if y0 < ymin or y0 > ymax or ymin == ymax:
            continue
        hits = []
        for p, q in ((a, b), (b, c), (c, a)):
            dp, dq = p[1] - y0, q[1] - y0
            if (dp < 0.0) != (dq < 0.0):
                t = dp / (dp - dq)
                hits.append((p[0] + (q[0] - p[0]) * t, p[2] + (q[2] - p[2]) * t))
        if len(hits) == 2:
            segs.append((hits[0], hits[1]))
    return segs


def ray_hit_2d(segs, ox, oz, dx, dz, nearest=False):
    """Hit along (dx, dz) from (ox, oz): farthest for outward rays, nearest for exterior rays."""
    best = None
    best_p = None
    for (ax, az), (bx, bz) in segs:
        sx, sz = bx - ax, bz - az
        det = dx * sz - dz * sx
        if abs(det) < 1e-8:
            continue
        rx, rz = ax - ox, az - oz
        t = (rx * sz - rz * sx) / det
        u = (rx * dz - rz * dx) / det
        if 0.0 <= u <= 1.0 and t > 0.0:
            if best is None or (t < best if nearest else t > best):
                best = t
                best_p = (ox + dx * t, oz + dz * t)
    return best_p


def surface_point_band(segs, origin_xz, angle_rad):
    """Take the max rock radius over a tiny fan so straps never dip behind protruding corners."""
    ox, oz = origin_xz
    best = None
    best_r = -1.0
    for ddeg in (-2.0, 0.0, 2.0):
        a = angle_rad + math.radians(ddeg)
        h = ray_hit_2d(segs, ox, oz, math.cos(a), math.sin(a), nearest=False)
        if h is not None:
            r = math.hypot(h[0] - ox, h[1] - oz)
            if r > best_r:
                best_r = r
                best = (ox + math.cos(angle_rad) * r, oz + math.sin(angle_rad) * r)
    return best


def max_segs_in_band(tris, y_mid, band_half_h):
    """Merge horizontal slices across the strap's vertical band so rock ledges never swallow it."""
    segs = []
    for dy in (-band_half_h, 0.0, band_half_h):
        segs.extend(slice_segments_at_y(tris, y_mid + dy))
    return segs


# ---------------------------------------------------------------------------
# Build the 6 approved ironwork forms on landmark_spire.glb
# ---------------------------------------------------------------------------

def _front_face_band_pts(tris, y_mid, height, is_left, x_end, x_step=0.75, outer_wrap_steps=10):
    """Trace the exact -Z front rock face from x_end (near the crack) outward around the flank.

    Follows protruding rock corners tightly using nearest -Z rays across the band height,
    then continues around the outer flank using radial rays.
    """
    segs = max_segs_in_band(tris, y_mid, height * 0.44)
    if not segs:
        return [], [], 0.0, 0.0
    ox = sum(0.5 * (s[0][0] + s[1][0]) for s in segs) / len(segs)
    oz = sum(0.5 * (s[0][1] + s[1][1]) for s in segs) / len(segs)

    # Outer edge X of this half
    xs_all = [p[0] for s in segs for p in s]
    x_outer = min(xs_all) if is_left else max(xs_all)
    # Front -Z points from near-crack (index 0) outward toward flank
    front_pts = []
    front_norms = []
    direction = -1.0 if is_left else 1.0
    x = x_end
    limit = x_outer - direction * 0.45
    broke_at_gap = False
    while (x >= limit if is_left else x <= limit):
        # Take the frontmost (min z) rock face in a tiny x window so the strap presses
        # snugly onto protruding blocks instead of slicing inside them.
        best_z = None
        for dx in (-0.28, 0.0, 0.28):
            h = ray_hit_2d(segs, x + dx, -26.0, 0.0, 1.0, nearest=True)
            if h is not None:
                if best_z is None or h[1] < best_z:
                    best_z = h[1]
        if best_z is not None:
            # Stop at open sky gaps between separate shard columns (never bridge thin air).
            if front_pts and abs(best_z - front_pts[-1][1]) > 4.2:
                broke_at_gap = True
                break
            front_pts.append((x, best_z))
            front_norms.append((0.0, 0.0, -1.0))
        elif front_pts:
            broke_at_gap = True
            break
        x += direction * x_step

    if not front_pts:
        return [], [], ox, oz

    # Wrap smoothly around the outer flank from the last front point (unless we stopped at an air gap).
    last_x, last_z = front_pts[-1]
    pts_2d = list(front_pts)
    norms = list(front_norms)
    if broke_at_gap:
        # Fold cleanly into the column's own side face without crossing open air.
        pts_2d.append((last_x + direction * 0.22, last_z + 1.15))
        norms.append((direction, 0.0, -0.3))
        pts_2d.append((last_x + direction * 0.15, last_z + 2.40))
        norms.append((direction, 0.0, 0.0))
    else:
        start_ang = math.atan2(last_z - oz, last_x - ox)
        sweep_rad = math.radians(-118.0 if is_left else 118.0)
        for k in range(1, outer_wrap_steps + 1):
            a = start_ang + sweep_rad * (k / float(outer_wrap_steps))
            h = surface_point_band(segs, (ox, oz), a)
            if h is not None:
                pts_2d.append(h)
                norms.append(vnorm((h[0] - ox, 0.0, h[1] - oz)))

    # Smooth interior normals gently so the strap turns corners cleanly without twisting
    out_norms = []
    n = len(pts_2d)
    for i in range(n):
        acc = [0.0, 0.0, 0.0]
        for j in range(max(0, i - 1), min(n, i + 2)):
            acc[0] += norms[j][0]
            acc[2] += norms[j][2]
        out_norms.append(vnorm((acc[0], 0.0, acc[2])))
    return pts_2d, out_norms, ox, oz


def _add_torn_frayed_tip(mesh, p_tip, n_out, tang_to_crack, height, thick, is_left, rough=False):
    """Frayed, bent-outward torn band end with a ripped-open rivet hole notch between jaws."""
    # Upper and lower torn jaws split apart at slightly different lengths leaving an open ripped hole
    u_len = 0.78 if is_left else 0.92
    l_len = 1.05 if is_left else 0.64
    if rough:
        u_len *= 0.85
        l_len *= 0.75
    jaw_h = height * 0.34
    for sign_y, jlen, flare, twist in (
        (+1.0, u_len, 0.42 if is_left else 0.34, 0.14 if is_left else -0.10),
        (-1.0, l_len, 0.28 if is_left else 0.48, -0.18 if is_left else 0.16),
    ):
        base_p = (p_tip[0], p_tip[1] + sign_y * (height * 0.31), p_tip[2])
        mid_p = vadd(vadd(base_p, vmul(tang_to_crack, jlen * 0.55)), vmul(n_out, flare * 0.45))
        end_p = vadd(vadd(base_p, vmul(tang_to_crack, jlen)), vmul(n_out, flare))
        end_p = (end_p[0], end_p[1] + twist, end_p[2])
        cols = [clerp(IRON_BLK, IRON_RUST, 0.45), clerp(IRON_BLK, IRON_RUST, 0.70), IRON_CHAR]
        mesh.add_strap([base_p, mid_p, end_p], jaw_h, thick * 0.86, cols, normals=[n_out] * 3, embed=0.14)
    # Ripped rivet pin still clinging to the upper jaw rim beside the open hole
    pin_c = vadd(vadd(p_tip, vmul(tang_to_crack, 0.22)), vadd((0.0, height * 0.24, 0.0), vmul(n_out, thick + 0.12)))
    mesh.add_axis_box(pin_c, 0.28, 0.28, 0.28, IRON_RUST)


def build_front_torn_band(mesh, tris, y_mid, height, thick, is_left, x_crack, hero_lowest=False):
    """Wrap one half tightly across the -Z front face right up to the crack edge at y_mid.

    Left stops ~0.5 m from the crack, right stops ~1.0 m from the crack, forming clearly
    matching halves of ONE torn band at the same height.
    """
    gap = 0.50 if is_left else 1.00
    # Wait: keep frayed jaw tips clearly separated across the crack (never touching/overlapping).
    if hero_lowest and is_left:
        gap = 0.68
    elif hero_lowest:
        gap = 1.12
    x_end = x_crack - gap if is_left else x_crack + gap
    raw_2d, norms, ox, oz = _front_face_band_pts(
        tris, y_mid, height, is_left, x_end,
        x_step=0.65 if hero_lowest else 0.90,
        outer_wrap_steps=12 if hero_lowest else 8,
    )
    if len(raw_2d) < 4:
        return

    pts = []
    cols = []
    n = len(raw_2d)
    base_seed = y_mid * 0.13 + (3.7 if is_left else 9.1)
    for i, (px, pz) in enumerate(raw_2d):
        out_n = norms[i]
        # Press closely on the granite across the face; only curl gently outward near the tear.
        proud = 0.08 if hero_lowest else 0.10
        curl = 0.0
        dy = 0.0
        if i <= 3:
            t = (3 - i) / 3.0
            curl = (0.72 if hero_lowest else 0.55) * (t * t)
            dy = (0.08 if is_left else -0.06) * t * t
        elif i >= n - 3:
            t = (i - (n - 3)) / 2.0
            curl = 0.45 * t * t
            dy = (-0.18 if is_left else 0.16) * t
        pts.append((px + out_n[0] * (proud + curl), y_mid + dy, pz + out_n[2] * (proud + curl)))
        c = iron_tone(base_seed + i * 0.48)
        if i <= 1 or i >= n - 2:
            c = clerp(c, IRON_RUST, 0.55)
        cols.append(c)

    # Start main strap just back from the split jaws so the open ripped rivet hole reads clearly.
    mesh.add_strap(pts, height, thick, cols, normals=norms, embed=0.38)

    # Frayed jaws + ripped-open rivet hole facing directly across the crack
    tang_crack = vnorm(vsub(pts[0], pts[1]))
    # Keep tear mostly horizontal across the crack
    tang_crack = vnorm((1.0 if is_left else -1.0, 0.0, tang_crack[2] * 0.35))
    _add_torn_frayed_tip(mesh, pts[0], norms[0], tang_crack, height, thick, is_left, rough=(not hero_lowest))

    # Rivets hugging the pressed strap (dense double row on lowest 72 m hero band)
    rivet_step = 3 if hero_lowest else 4
    for i in range(2, len(pts) - 1, rivet_step):
        p = pts[i]
        out_n = norms[i]
        rows = (-height * 0.30, height * 0.30) if hero_lowest else (0.0,)
        for ry in rows:
            rc = (p[0] + out_n[0] * (thick + 0.09), p[1] + ry, p[2] + out_n[2] * (thick + 0.09))
            mesh.add_axis_box(rc, 0.30, 0.30, 0.30, iron_tone(base_seed + i * 1.1 + ry))

    # Bolted splice flange on lowest 72 m left front face (not near the crack tear)
    if hero_lowest and is_left:
        idx_f = min(8, len(pts) - 3)
        p = pts[idx_f]
        n_f = norms[idx_f]
        t_f = vnorm(vsub(pts[idx_f + 1], pts[idx_f - 1]))
        b_f = (0.0, 1.0, 0.0)
        fc = vadd(p, vmul(n_f, thick + 0.20))
        mesh.add_box(fc, t_f, b_f, n_f, 0.58, height * 0.60, 0.30, IRON_BLK)
        for dy in (-0.86, 0.0, 0.86):
            bc = vadd(fc, vadd(vmul(b_f, dy), vmul(n_f, 0.30)))
            mesh.add_axis_box(bc, 0.28, 0.28, 0.28, IRON_RUST)


def build_torn_band(mesh, tris, y_mid, height, thick, is_left, hero_lowest=False, drop_deg=0.0):
    """Wrap one half's rock silhouette with a proud, continuous torn iron band + curled ends."""
    segs = max_segs_in_band(tris, y_mid, height * 0.42)
    if not segs:
        return
    ox = sum(0.5 * (s[0][0] + s[1][0]) for s in segs) / len(segs)
    oz = sum(0.5 * (s[0][1] + s[1][1]) for s in segs) / len(segs)

    # Dense sampling so the strap follows granite corners without cutting inside rock.
    steps = 30 if hero_lowest else 24
    if is_left:
        deg_start = -93.0
        total_deg = 192.0 if hero_lowest else 178.0
        angles = [math.radians(deg_start - (total_deg * i / steps)) for i in range(steps + 1)]
    else:
        deg_start = -87.0
        total_deg = 186.0 if hero_lowest else 174.0
        angles = [math.radians(deg_start + (total_deg * i / steps)) for i in range(steps + 1)]

    raw = []
    for a in angles:
        h = surface_point_band(segs, (ox, oz), a)
        if h is not None:
            raw.append((a, h))
    if len(raw) < 6:
        return

    # Slight proud push (+0.20 m) off the outermost sampled granite across the whole band height.
    pts = []
    norms = []
    cols = []
    n = len(raw)
    base_seed = y_mid * 0.13 + (3.7 if is_left else 9.1)
    for i, (ang, (px, pz)) in enumerate(raw):
        out_n = vnorm((px - ox, 0.0, pz - oz))
        proud = 0.22 if hero_lowest else 0.20
        dy = 0.0
        curl = 0.0
        # Front torn crack end (i = 0..4): peel boldly outward, asymmetric L vs R
        if i <= 4:
            t = (4 - i) / 4.0
            curl = (1.85 if hero_lowest else 1.40) * (t * t) * (1.22 if is_left else 0.90)
            dy = (0.38 if is_left else -0.28) * t * t
        elif i >= n - 4:
            t = (i - (n - 4)) / 3.0
            curl = 0.95 * t * t
            dy = (-0.28 if is_left else 0.24) * t
        # Highest 238 m band hangs loose downward at its broken west edge against the sky
        if drop_deg < 0.0 and i <= 7:
            t = (7 - i) / 7.0
            dy -= math.tan(math.radians(abs(drop_deg))) * t * 4.4
            curl += 2.15 * t * t

        pts.append((px + out_n[0] * (proud + curl), y_mid + dy, pz + out_n[2] * (proud + curl)))
        norms.append(out_n)
        c = iron_tone(base_seed + i * 0.55)
        if i <= 1 or i >= n - 2:
            c = clerp(c, IRON_RUST, 0.55)
        if drop_deg < 0.0 and i <= 3:
            c = clerp(c, IRON_CHAR, 0.45)
        cols.append(c)

    # Extra jagged broken tongue on lowest left band
    if hero_lowest and is_left:
        p0, n0 = pts[0], norms[0]
        tang = vnorm(vsub(pts[0], pts[1]))
        tip = vadd(vadd(p0, vmul(tang, 1.05)), vmul(n0, 0.95))
        pts.insert(0, (tip[0], tip[1] + 0.16, tip[2]))
        norms.insert(0, n0)
        cols.insert(0, IRON_RUST)

    mesh.add_strap(pts, height, thick, cols, normals=norms, embed=0.35)

    # Rivets along the band (dense double row on lowest 72 m hero band)
    rivet_step = 3 if hero_lowest else 4
    for i in range(1, len(pts) - 1, rivet_step):
        p = pts[i]
        out_n = norms[i]
        rows = (-height * 0.30, height * 0.30) if hero_lowest else (0.0,)
        for ry in rows:
            rc = (p[0] + out_n[0] * (thick + 0.10), p[1] + ry, p[2] + out_n[2] * (thick + 0.10))
            mesh.add_axis_box(rc, 0.32, 0.32, 0.32, iron_tone(base_seed + i * 1.1 + ry))

    # Bolted splice flange on lowest 72 m left front flank
    if hero_lowest and is_left:
        idx_f = min(7, len(pts) - 2)
        p = pts[idx_f]
        n_f = norms[idx_f]
        t_f = vnorm(vsub(pts[idx_f + 1], pts[idx_f - 1]))
        b_f = (0.0, 1.0, 0.0)
        fc = vadd(p, vmul(n_f, thick + 0.24))
        mesh.add_box(fc, t_f, b_f, n_f, 0.62, height * 0.64, 0.34, IRON_BLK)
        for dy in (-0.90, 0.0, 0.90):
            bc = vadd(fc, vadd(vmul(b_f, dy), vmul(n_f, 0.34)))
            mesh.add_axis_box(bc, 0.30, 0.30, 0.30, IRON_RUST)

    # Loose hanging iron strap tail on highest 238 m band peeling westward into open sky
    if drop_deg < 0.0 and not is_left:
        p0 = pts[0]
        hang_pts = [
            p0,
            (p0[0] - 1.35, p0[1] - 1.85, p0[2] - 0.55),
            (p0[0] - 2.35, p0[1] - 4.40, p0[2] - 0.85),
            (p0[0] - 2.45, p0[1] - 6.80, p0[2] - 0.72),
        ]
        hang_norms = [vnorm((-0.85, 0.0, -0.52)) for _ in hang_pts]
        hang_cols = [clerp(IRON_BLK, IRON_RUST, 0.55), IRON_BLK, clerp(IRON_BLK, IRON_RUST, 0.7), IRON_CHAR]
        mesh.add_strap(hang_pts, height * 0.78, thick * 0.90, hang_cols, normals=hang_norms, embed=0.22)
        mesh.add_axis_box((hang_pts[2][0] - 0.30, hang_pts[2][1], hang_pts[2][2] - 0.24), 0.36, 0.36, 0.36, IRON_RUST)


def build_crack_clamp(mesh, tris, y_mid, is_left):
    """One sheared half of a heavy crack-clamp staple bolted onto the FRONT (-Z) road face."""
    segs = max_segs_in_band(tris, y_mid, 0.9)
    if not segs:
        return
    # Use nearest=True so exterior rays hit the -Z front face (NOT the +Z back!).
    x_samples = [-1.0, -2.1, -3.4] if is_left else [1.0, 2.1, 3.4]
    pts = []
    for xs in x_samples:
        hit = ray_hit_2d(segs, xs, -24.0, 0.0, 1.0, nearest=True)
        if hit is not None:
            pts.append(hit)
    if len(pts) < 2:
        # Fallback: take the frontmost points closest to the crack edge on -Z
        cand = [(s[0][0], s[0][1]) for s in segs] + [(s[1][0], s[1][1]) for s in segs]
        if not cand:
            return
        front_z = min(q[1] for q in cand)
        front = [q for q in cand if q[1] <= front_z + 2.8]
        anchor = min(front, key=lambda q: abs(q[0]))
        step_x = -2.0 if is_left else 2.0
        pts = [anchor, (anchor[0] + step_x, anchor[1])]

    p_in, p_out = pts[0], pts[-1]
    z_face = min(p_in[1], p_out[1]) - 0.25
    # Heavy bolted anchor pad on front -Z face
    pad = (p_out[0], y_mid, z_face - 0.14)
    mesh.add_axis_box(pad, 1.25, 2.05, 0.65, IRON_BLK)
    for dy in (-0.64, 0.64):
        mesh.add_axis_box((pad[0], y_mid + dy, pad[2] - 0.36), 0.38, 0.38, 0.32, IRON_RUST)

    # Sheared staple arm bending outward away from the crack
    shear_dx = 0.72 if is_left else -0.72
    arm_pts = [
        (p_out[0], y_mid, z_face - 0.22),
        (p_in[0], y_mid, z_face - 0.56),
        (p_in[0] + shear_dx, y_mid + (0.20 if is_left else -0.24), z_face - 1.38),
    ]
    mesh.add_strap(arm_pts, 0.98, 0.46, [IRON_BLK, clerp(IRON_BLK, IRON_RUST, 0.6), IRON_CHAR],
                   normals=[(0.0, 0.0, -1.0)] * 3, embed=0.25)


def build_ladder(mesh, tris):
    """Climbable iron rung run y = 7..24 m, ending broken at 7 m (no box, two thick bolts)."""
    y_top = 24.0
    xs = (-5.2, -3.7)
    z_front = 0.0
    for y in (7.0, 10.5, 14.0, 17.5, 21.0, 24.0):
        segs = slice_segments_at_y(tris, y)
        for x in xs:
            hit = ray_hit_2d(segs, x, -22.0, 0.0, 1.0, nearest=True)
            if hit is not None:
                z_front = min(z_front, hit[1])
    z_rail = z_front - 0.34
    for x in xs:
        wd = wall_dist(x, z_rail)
        if wd > -0.10:
            z_rail += (wd + 0.10)

    # Uneven broken rail bottoms: left longer (7.05 m), right snapped shorter (8.25 m)
    p0_l, p1_l = (xs[0], 7.05, z_rail), (xs[0], y_top, z_rail)
    p0_r, p1_r = (xs[1], 8.25, z_rail), (xs[1], y_top, z_rail)
    mesh.add_beam(p0_l, p1_l, 0.115, 0.115, sides=6, color=IRON_BLK)
    mesh.add_beam(p0_r, p1_r, 0.115, 0.115, sides=6, color=IRON_BLK)

    # 13 intact rungs evenly spaced y = 8.45..24.0 m
    for i in range(13):
        t = i / 12.0
        y_r = 8.45 + (y_top - 8.45) * t
        pl = (xs[0], y_r, z_rail)
        pr = (xs[1], y_r, z_rail)
        mesh.add_beam(pl, pr, 0.088, 0.088, sides=6, color=iron_tone(i * 0.9))

    # 14th (lowest) rung hangs broken from the left rail, pulled slightly outward
    mesh.add_beam((xs[0], 7.65, z_rail), (xs[1] - 0.14, 6.72, z_rail - 0.16), 0.088, 0.082, sides=6, color=clerp(IRON_BLK, IRON_RUST, 0.65))

    # Two thick forged anchor bolts into the rock at the broken lower end (NO box)
    for bx, by in ((xs[0], 8.65), (xs[1], 8.65)):
        segs_b = slice_segments_at_y(tris, by)
        hit_b = ray_hit_2d(segs_b, bx, -22.0, 0.0, 1.0, nearest=True)
        z_rock = hit_b[1] if hit_b is not None else z_front
        mesh.add_beam((bx, by, z_rail - 0.18), (bx, by, z_rock + 0.65), 0.14, 0.15, sides=6, color=IRON_RUST)
        mesh.add_axis_box((bx, by, z_rail - 0.16), 0.36, 0.36, 0.24, IRON_BLK)

    # Upper two mounting brackets bolted back into rock
    for y_br in (15.5, 22.2):
        for bx in xs:
            mesh.add_beam((bx, y_br, z_rail), (bx, y_br, z_rail + 3.2), 0.10, 0.12, sides=6, color=IRON_RUST)
            mesh.add_axis_box((bx, y_br, z_rail + 0.55), 0.32, 0.32, 0.24, IRON_BLK)


def build_lightning_rod_and_brackets(mesh_foot, mesh_right, tris_foot, tris_right):
    """Blackened rod line y = 6.2..334 m (right half + right side of foot) + 6 brackets + finial."""
    ang = math.radians(-58.0)
    sample_ys = [6.2, 8.2, 18.0, 32.0, 37.9, 38.1, 48.0, 62.0, 88.0, 118.0, 148.0, 178.0, 210.0, 244.0, 274.0, 304.0, 326.0]
    bracket_ys = {18.0, 62.0, 118.0, 178.0, 244.0, 304.0}

    pts_foot, pts_right, bracket_data = [], [], []
    base_clamp = None
    for y in sample_ys:
        is_foot = y < CUT_Y
        segs = slice_segments_at_y(tris_foot if is_foot else tris_right, min(y, 325.0))
        if not segs:
            continue
        ox = sum(0.5 * (s[0][0] + s[1][0]) for s in segs) / len(segs)
        oz = sum(0.5 * (s[0][1] + s[1][1]) for s in segs) / len(segs)
        h = surface_point_band(segs, (ox, oz), ang)
        if h is None:
            continue
        out_n = vnorm((h[0] - ox, 0.0, h[1] - oz))
        p_rock = (h[0], y, h[1])
        p_rod = (h[0] + out_n[0] * 0.62, y, h[1] + out_n[2] * 0.62)
        if is_foot:
            p_rod = clamp_inside_wall(p_rod, margin=0.22)
            pts_foot.append(p_rod)
            if y == 8.2:
                base_clamp = (p_rock, p_rod, out_n)
        else:
            if y < 60.0:
                p_rod = clamp_inside_wall(p_rod, margin=0.22)
            pts_right.append(p_rod)
        if y in bracket_ys:
            bracket_data.append((is_foot, p_rock, p_rod, out_n))

    if len(pts_foot) >= 2:
        # Burnt scorched end of the rod line itself (NO box/cabinet)
        radii_f = [0.16 if p[1] < 7.0 else (0.24 if p[1] < 9.5 else 0.20) for p in pts_foot]
        cols_f = [IRON_CHAR if p[1] < 12.0 else iron_tone(i * 0.7) for i, p in enumerate(pts_foot)]
        mesh_foot.add_polyline_beam(pts_foot, radii_f, sides=6, colors=cols_f)

    # Single forged lower clamp gripping the rod directly into the granite (NO box)
    if base_clamp is not None:
        p_rock, p_rod, out_n = base_clamp
        tang = (-out_n[2], 0.0, out_n[0])
        mesh_foot.add_beam(vsub(p_rock, vmul(out_n, 0.45)), p_rod, 0.16, 0.13, sides=6, color=IRON_RUST)
        mesh_foot.add_box(vadd(p_rod, vmul(out_n, -0.02)), tang, (0.0, 1.0, 0.0), out_n, 0.46, 0.48, 0.28, IRON_CHAR)
        for sx in (-0.34, 0.34):
            bc = vadd(p_rock, vadd(vmul(tang, sx), vmul(out_n, 0.16)))
            mesh_foot.add_axis_box(bc, 0.28, 0.28, 0.26, IRON_RUST)

    if len(pts_right) >= 2:
        peak_x, peak_z = 3.28, 1.75
        pts_right.append((peak_x, 329.2, peak_z))
        pts_right.append((peak_x, 334.0, peak_z))
        radii_r = [0.21 if p[1] < 220.0 else (0.18 if p[1] < 328.0 else (0.15 if p[1] < 331.0 else 0.055)) for p in pts_right]
        cols_r = [iron_tone(i * 0.65) for i in range(len(pts_right))]
        mesh_right.add_polyline_beam(pts_right, radii_r, sides=6, colors=cols_r)
        mesh_right.add_axis_box((peak_x, 331.2, peak_z), 0.62, 0.44, 0.62, IRON_RUST)
        mesh_right.add_beam((peak_x - 1.25, 331.4, peak_z), (peak_x + 1.25, 331.4, peak_z), 0.11, 0.11, sides=6, color=IRON_BLK)

    for is_foot, p_rock, p_rod, out_n in bracket_data:
        m = mesh_foot if is_foot else mesh_right
        tang = (-out_n[2], 0.0, out_n[0])
        m.add_beam(vsub(p_rock, vmul(out_n, 0.40)), p_rod, 0.14, 0.11, sides=6, color=IRON_RUST)
        m.add_box(vadd(p_rock, vmul(out_n, 0.05)), tang, (0.0, 1.0, 0.0), out_n, 0.46, 0.54, 0.26, IRON_BLK)
        m.add_axis_box(p_rod, 0.48, 0.44, 0.48, IRON_RUST)


def update_landmark_spire():
    path = PARK_DIR / "landmark_spire.glb"
    head, bin_data = read_glb(path)
    slots = {m["name"]: i for i, m in enumerate(head["materials"])}
    steel_idx = slots["steel"]

    steel_mat = head["materials"][steel_idx]
    steel_mat["doubleSided"] = False
    steel_mat["pbrMetallicRoughness"] = {
        "metallicFactor": 0.22,
        "roughnessFactor": 0.88,
    }

    tris_foot = extract_rock_tris(head, bin_data, {"landmark_spire_foot"})
    tris_left = extract_rock_tris(head, bin_data, {"landmark_spire_left"})
    tris_right = extract_rock_tris(head, bin_data, {"landmark_spire_right"})

    m_foot = IronMesh(clamp_wall=True)
    m_left = IronMesh(clamp_wall=True)
    m_right = IronMesh(clamp_wall=True)

    # 1. Three torn iron bands:
    #    72 m hero pressed flush right to the crack (L ~0.5 m, R ~1.0 m) w/ frayed jaws & ripped rivet hole;
    #    148 m matching more roughly right to the crack;
    #    238 m unchanged (hanging loose west on right half).
    build_front_torn_band(m_left, tris_left, 72.0, height=2.65, thick=0.46, is_left=True, x_crack=-0.28, hero_lowest=True)
    build_front_torn_band(m_right, tris_right, 72.0, height=2.65, thick=0.46, is_left=False, x_crack=-0.28, hero_lowest=True)
    build_front_torn_band(m_left, tris_left, 148.0, height=2.15, thick=0.42, is_left=True, x_crack=-0.19, hero_lowest=False)
    build_front_torn_band(m_right, tris_right, 148.0, height=2.15, thick=0.42, is_left=False, x_crack=-0.19, hero_lowest=False)
    build_torn_band(m_right, tris_right, 238.0, height=2.10, thick=0.44, is_left=False, drop_deg=-26.0)

    # 2. Three heavy crack-clamp staples (48, 112, 196 m, -Z FRONT road face, sheared at crack)
    build_crack_clamp(m_left, tris_left, 48.0, is_left=True)
    build_crack_clamp(m_right, tris_right, 48.0, is_left=False)
    build_crack_clamp(m_left, tris_left, 112.0, is_left=True)
    build_crack_clamp(m_right, tris_right, 112.0, is_left=False)
    build_crack_clamp(m_right, tris_right, 196.0, is_left=False)

    # 3 & 4. Blackened lightning rod line y = 6.2..334 m + clamp + burnt end + 6 stand-off brackets + finial
    build_lightning_rod_and_brackets(m_foot, m_right, tris_foot, tris_right)

    # 5. Climbable iron rung run y = 7..24 m, broken bottom with hanging rung + 2 thick bolts
    build_ladder(m_foot, tris_foot)

    built = {
        "landmark_spire_foot": m_foot,
        "landmark_spire_left": m_left,
        "landmark_spire_right": m_right,
    }
    total_tris = 0
    for node in head["nodes"]:
        nm = node.get("name", "")
        if nm not in built:
            continue
        tx, ty, tz = node.get("translation", (0.0, 0.0, 0.0))
        local_mesh = built[nm].shift((tx, ty, tz))
        mesh_obj = head["meshes"][node["mesh"]]
        mesh_obj["primitives"] = [p for p in mesh_obj["primitives"] if p["material"] != steel_idx]
        mesh_obj["primitives"].append(make_primitive(head, bin_data, local_mesh, steel_idx, with_uv=True))
        total_tris += local_mesh.tri_count()
        print(f"  {nm} steel: {local_mesh.tri_count()} tris")

    assert total_tris <= 6000, f"spire ironwork tri budget exceeded: {total_tris} > 6000"
    pack_glb(path, head, bin_data)
    print(f"WROTE {path.name}: total ironwork = {total_tris} tris (budget <= 6000)")


# ---------------------------------------------------------------------------
# Torn band stub on outer flank of crown_spire_left/right.glb
# ---------------------------------------------------------------------------

def update_spire_half(name, is_left):
    path = W3_DIR / f"{name}.glb"
    head, bin_data = read_glb(path)
    slots = [m["name"] for m in head["materials"]]
    assert slots == ["stone", "strike_glass", "cast_bronze"], f"unexpected slots {slots}"
    cb_idx = slots.index("cast_bronze")

    prims = head["meshes"][0]["primitives"]
    cb_prim = prims[cb_idx]
    assert cb_prim["material"] == cb_idx

    orig_pos = get_accessor(head, bin_data, cb_prim["attributes"]["POSITION"])
    orig_nor = get_accessor(head, bin_data, cb_prim["attributes"]["NORMAL"])
    orig_uv = get_accessor(head, bin_data, cb_prim["attributes"]["TEXCOORD_0"])
    orig_col = get_accessor(head, bin_data, cb_prim["attributes"]["COLOR_0"])
    orig_idx = get_accessor(head, bin_data, cb_prim["indices"])

    keep_mask = [abs(p[0]) < 2.6 and p[2] < -7.2 for p in orig_pos]
    kept_tris = []
    for k in range(0, len(orig_idx), 3):
        a, b, c = orig_idx[k], orig_idx[k + 1], orig_idx[k + 2]
        if keep_mask[a] and keep_mask[b] and keep_mask[c]:
            kept_tris.append((a, b, c))
    used = sorted({i for t in kept_tris for i in t})
    vmap = {old: new for new, old in enumerate(used)}

    combined = IronMesh(clamp_wall=False)
    combined.pos = [orig_pos[i] for i in used]
    combined.nor = [orig_nor[i] for i in used]
    combined.uv = [orig_uv[i] for i in used]
    combined.col = [orig_col[i] for i in used]
    combined.idx = [vmap[i] for t in kept_tris for i in t]
    base_tris = len(kept_tris)

    out_sign = -1.0 if is_left else 1.0
    by = -5.5 if is_left else -4.8
    pts = [
        (out_sign * 3.15, by + (0.28 if is_left else -0.22), -7.72),
        (out_sign * 4.02, by + 0.08, -7.25),
        (out_sign * 4.22, by, -4.40),
        (out_sign * 4.18, by - 0.06, -0.60),
        (out_sign * 4.24, by, 3.10),
        (out_sign * 3.92, by - 0.14, 6.20),
        (out_sign * 4.35, by - 0.34, 7.65),
    ]
    norms = [
        (0.0, 0.0, -1.0),
        (out_sign * 0.72, 0.0, -0.69),
        (out_sign, 0.0, 0.0),
        (out_sign, 0.0, 0.0),
        (out_sign, 0.0, 0.0),
        (out_sign * 0.85, 0.0, 0.52),
        (out_sign * 0.65, 0.0, 0.76),
    ]
    # Smooth vertex-color blending along the stub (no hard stripe jumps!)
    cols = [clerp(IRON_BLK, IRON_RUST, 0.55 if i in (0, 6) else (0.35 if i == 3 else 0.12)) for i in range(len(pts))]
    cols[-1] = clerp(cols[-1], IRON_CHAR, 0.45)
    combined.add_strap(pts, height=1.55, thickness=0.34, colors=cols, normals=norms, embed=0.25)

    for k in (1, 3, 5):
        p = pts[k]
        n = norms[k]
        rc = (p[0] + n[0] * 0.40, p[1] + (0.36 if k == 3 else -0.32), p[2] + n[2] * 0.40)
        combined.add_axis_box(rc, 0.28, 0.28, 0.28, IRON_RUST)

    added_tris = combined.tri_count() - base_tris
    assert added_tris <= 400, f"{name} stub tri budget exceeded: {added_tris} > 400"

    prims[cb_idx] = make_primitive(head, bin_data, combined, cb_idx, with_uv=True)
    pack_glb(path, head, bin_data)
    print(f"WROTE {path.name}: cast_bronze {base_tris} -> {combined.tri_count()} tris (+{added_tris} stub, budget <= 400)")


def main():
    if sys.argv[1:] != ["make"]:
        sys.exit(__doc__)
    update_landmark_spire()
    update_spire_half("crown_spire_left", is_left=True)
    update_spire_half("crown_spire_right", is_left=False)


if __name__ == "__main__":
    main()
