"""Net that the ball mends (World 3 Islands, row `net_mended`): painted bow loom & diamond net.

No placement, no layout file, no motion, single `raft_matte` vertex-color material (zero new textures).
Frame: curved bent-bow arch (>= 11.4 m clear width at ball height, sagging head rope lowest point 6.80 m).
Limits: <= 7,000 tris for all four states together, <= 7,800 tris including frame (<= 3 materials; uses 1).

Parts exported:
  net_mended_frame.glb    bent weathered wood arch (grain along arc) on pale granite feet, tarred collars &
                          stays, sagging head rope, right-shoulder shuttle arm. Collider: leg/foot boxes only.
  net_mended_state0.glb   torn: sagging thin (7.2 cm) dark tarred diamond net, oval tear, drooping ends.
  net_mended_state1.glb   one thick (15 cm) warm cream slack rope with dark whipping every ~1.2 m.
  net_mended_state2.glb   second thick (15 cm) warm cream slack rope crossing off-center with dark whipping.
  net_mended_state3.glb   whole curtain: static dark outer net + upper cream diamond valance (>= 6.0 m) +
                          9 independent swinging cream diamond-zigzag strands (`curtain_strand_0..8`),
                          alternating phase so neighbor bends nearly kiss to form diamonds (unjoined below 6 m),
                          each pivoted exact at its head-rope tie (`rotation.x` swings along Z).
  net_mended_shuttle.glb  separate 2.2 m pale-wood needle shuttle wound with warm cream yarn (no collider).

  /Applications/Blender.app/Contents/MacOS/Blender --background --threads 2 --python-exit-code 1 \\
      --python sketches/core-loop/tools/blender/park/net_mended.py -- [--out-dir DIR]
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import random
import struct
import sys

import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import common

MODELS = Path(common.SKETCH) / "assets/models/park"

# Curved bent-bow arch dimensions (super-elliptical broad shoulder so clear lane >= 11.4 m wide at ball height).
ARCH_RX = 6.50
ARCH_RY = 8.15
ARCH_BASE_Y = 0.65
ARCH_POW = 0.86
ARCH_R = 0.34
HEAD_MID_Y = 6.80        # lowest point of the sagging head rope (>= 6.0 m clear)
HEAD_END_Y = 7.42        # where head rope ties into both bow haunches
HEAD_HALF_X = 4.65
NET_BOT_Y = 0.28         # dangling strand weights hover cleanly just above deck

# Strand radii: thick = new (14..16 cm), thin = old (7.2 cm).
R_OLD = 0.036            # 7.2 cm old dark tarred hemp
R_HEAD = 0.115           # 23 cm sagging main head rope
R_NEW = 0.073            # 14.6 cm new warm cream mend rope (stands out against cloud & rock)
R_TAIL = 0.032           # 6.4 cm drooping loose torn end

# Painted palette (single `raft_matte` vertex-color material; zero red, zero orange, zero glow).
G_STONE = ("cfc9bf", "bab4a9", "8c877d")      # pale granite feet
G_WOOD_A = ("b3a188", "9a8970", "6d604e")     # bent weathered wood grain tone A
G_WOOD_B = ("a18f76", "887860", "5f5443")     # bent weathered wood grain tone B
G_PALE_WOOD = ("e0d2b6", "cabaa0", "9b8d75")  # pale wood shuttle
G_HEMP_OLD = ("3a332b", "2a251f", "1b1713")   # dark tarred hemp (old net & stays)
G_DARK = ("44484c", "32363a", "212427")       # forged dark iron sinker weights
G_TAR = ("2e2924", "211d1a", "151210")        # dark tarred collars & whipping bands
G_CREAM = ("fff6dc", "f5e9c6", "d8c89e")      # warmer, clearly brighter cream than cloud


def hexf(h):
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def mixf(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def xyz(v):
    return (v[0], -v[2], v[1])


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def add3(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def scale3(v, s):
    return (v[0] * s, v[1] * s, v[2] * s)


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def norm3(v):
    ln = math.sqrt(dot(v, v))
    return tuple(c / ln for c in v) if ln > 1e-9 else (0.0, 1.0, 0.0)


def arch_pt(ang):
    c = math.cos(ang)
    s = max(0.0, math.sin(ang))
    x = -math.copysign(abs(c) ** ARCH_POW, c) * ARCH_RX
    y = ARCH_BASE_Y + (s ** ARCH_POW) * ARCH_RY
    return (x, y, 0.0)


def arch_inner_x(y):
    """Approximate inner horizontal radius inside the bow arch at height y."""
    t = max(0.0, min(0.995, (y - ARCH_BASE_Y) / ARCH_RY))
    s = t ** (1.0 / ARCH_POW)
    c = math.sqrt(max(0.0, 1.0 - s * s))
    return (c ** ARCH_POW) * ARCH_RX - ARCH_R - 0.06


def head_rope_y(x):
    """Gentle catenary height of the sagging head rope at horizontal position x."""
    u = max(-1.0, min(1.0, x / HEAD_HALF_X))
    return HEAD_MID_Y + (HEAD_END_Y - HEAD_MID_Y) * (u * u)


class Surface:
    def __init__(self, name, seed, colored=True, pivot=(0.0, 0.0, 0.0), smooth=False):
        self.name = name
        self.colored = colored
        self.pivot = pivot
        self.smooth = smooth
        self.rng = random.Random(seed)
        self.verts, self.tris, self.colors = [], [], []

    def add(self, verts, faces, tone=G_WOOD_A, mottle=0.05):
        used = sorted({i for f in faces for i in f})
        remap = {old: k for k, old in enumerate(used)}
        pts = [verts[i] for i in used]
        centre = tuple(sum(p[k] for p in pts) / len(pts) for k in range(3))
        off = len(self.verts)
        self.verts.extend(pts)
        for f in faces:
            ring = [pts[remap[i]] for i in f]
            n = (0.0, 0.0, 0.0)
            for k in range(1, len(ring) - 1):
                n = add3(n, cross(sub(ring[k], ring[0]), sub(ring[k + 1], ring[0])))
            mid = tuple(sum(p[k] for p in ring) / len(ring) for k in range(3))
            idx = [off + remap[i] for i in f]
            if dot(n, sub(mid, centre)) < 0:
                idx.reverse()
                n = scale3(n, -1.0)
            length = math.sqrt(dot(n, n))
            if length < 1e-9:
                continue
            ny = n[1] / length
            base = hexf(tone[0] if ny > 0.6 else tone[2] if ny < -0.6 else tone[1])
            t = self.rng.uniform(-1.0, 1.0) * mottle
            c = mixf(base, hexf("202223") if t < 0 else hexf("eceae4"), abs(t))
            for k in range(1, len(idx) - 1):
                self.tris.append((idx[0], idx[k], idx[k + 1]))
                self.colors.append(c)

    def box(self, lo, hi, tone=G_WOOD_A, mottle=0.05):
        xs, ys, zs = (lo[0], hi[0]), (lo[1], hi[1]), (lo[2], hi[2])
        pts = [(xs[i], ys[j], zs[k]) for i in (0, 1) for j in (0, 1) for k in (0, 1)]
        faces = [(0, 1, 3, 2), (4, 5, 7, 6), (0, 1, 5, 4), (2, 3, 7, 6), (0, 2, 6, 4), (1, 3, 7, 5)]
        self.add(pts, faces, tone, mottle)

    def tapered_box(self, cx, cz, y0, y1, wx0, wz0, wx1, wz1, tone=G_STONE, mottle=0.06):
        pts = [
            (cx - wx0, y0, cz - wz0), (cx + wx0, y0, cz - wz0),
            (cx + wx0, y0, cz + wz0), (cx - wx0, y0, cz + wz0),
            (cx - wx1, y1, cz - wz1), (cx + wx1, y1, cz - wz1),
            (cx + wx1, y1, cz + wz1), (cx - wx1, y1, cz + wz1),
        ]
        faces = [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        self.add(pts, faces, tone, mottle)

    def rod(self, a, b, r, tone=G_WOOD_A, sides=3, mottle=0.04, r_end=None, cap=True, grain_tones=None):
        rb = r if r_end is None else r_end
        if dot(sub(b, a), sub(b, a)) < 1e-8:
            return
        d = norm3(sub(b, a))
        up = (0.0, 1.0, 0.0) if abs(d[1]) < 0.9 else (1.0, 0.0, 0.0)
        u = norm3(cross(d, up))
        v = cross(d, u)
        ring_a = [add3(scale3(u, math.cos(2.0 * math.pi * k / sides) * r), scale3(v, math.sin(2.0 * math.pi * k / sides) * r)) for k in range(sides)]
        ring_b = [add3(scale3(u, math.cos(2.0 * math.pi * k / sides) * rb), scale3(v, math.sin(2.0 * math.pi * k / sides) * rb)) for k in range(sides)]
        pts = [add3(a, q) for q in ring_a] + [add3(b, q) for q in ring_b]
        if grain_tones is None:
            faces = [(i, (i + 1) % sides, sides + (i + 1) % sides, sides + i) for i in range(sides)]
            if cap:
                faces = [tuple(range(sides)), tuple(range(sides, 2 * sides))] + faces
            self.add(pts, faces, tone, mottle)
        else:
            # Longitudinal wood grain stripes running right along the bent arch segment.
            for i in range(sides):
                gt = grain_tones[i % len(grain_tones)]
                self.add(pts, [(i, (i + 1) % sides, sides + (i + 1) % sides, sides + i)], gt, mottle=0.07)
            if cap:
                self.add(pts, [tuple(range(sides)), tuple(range(sides, 2 * sides))], tone, mottle=0.05)

    def rope_curve(self, pts, r, tone=G_HEMP_OLD, sides=4, mottle=0.04):
        for i in range(len(pts) - 1):
            self.rod(pts[i], pts[i + 1], r, tone, sides=sides, mottle=mottle)

    def tube_curve(self, pts, r, tone=G_WOOD_A, sides=6, mottle=0.04, grain_tones=None, cap=True):
        """Continuous mitered tube along a polyline with shared rings at every joint (zero wedge gaps)."""
        n = len(pts)
        if n < 2:
            return
        # Planar curves in XY keep v = +Z constant so wood grain never twists.
        rings = []
        for k in range(n):
            if k == 0:
                t = norm3(sub(pts[1], pts[0]))
                miter = 1.0
            elif k == n - 1:
                t = norm3(sub(pts[-1], pts[-2]))
                miter = 1.0
            else:
                d0 = norm3(sub(pts[k], pts[k - 1]))
                d1 = norm3(sub(pts[k + 1], pts[k]))
                t = norm3(add3(d0, d1))
                # Scale radius along the bisector plane so the cross-section stays circular across bends.
                denom = max(0.5, dot(t, d0))
                miter = min(1.35, 1.0 / denom)
            u = norm3(cross(t, (0.0, 0.0, 1.0)))
            v = norm3(cross(t, u))
            ring = []
            for i in range(sides):
                ang = 2.0 * math.pi * i / sides
                off = add3(scale3(u, math.cos(ang) * r * miter), scale3(v, math.sin(ang) * r))
                ring.append(add3(pts[k], off))
            rings.append(ring)
        for k in range(n - 1):
            base_pts = rings[k] + rings[k + 1]
            for i in range(sides):
                inext = (i + 1) % sides
                gt = tone if grain_tones is None else grain_tones[i % len(grain_tones)]
                self.add(base_pts, [(i, inext, sides + inext, sides + i)], gt, mottle=mottle)
        if cap:
            self.add(rings[0], [tuple(range(sides))], tone, mottle=mottle)
            self.add(rings[-1], [tuple(range(sides - 1, -1, -1))], tone, mottle=mottle)

    def sinker(self, x, y, z, r=0.085, h=0.18, tone=G_DARK):
        self.rod((x, y, z), (x, y + h, z), r, tone, sides=4, r_end=r * 0.72)

    def finish(self, root, mat):
        mesh = bpy.data.meshes.new(self.name)
        px, py, pz = self.pivot
        local_verts = [xyz((v[0] - px, v[1] - py, v[2] - pz)) for v in self.verts]
        mesh.from_pydata(local_verts, [], [tuple(t) for t in self.tris])
        mesh.update()
        for poly in mesh.polygons:
            poly.use_smooth = self.smooth
        if self.colored:
            attr = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")
            for poly, c in zip(mesh.polygons, self.colors):
                for li in poly.loop_indices:
                    attr.data[li].color = common.rgba(c)
            mesh.color_attributes.active_color = attr
        if mat is not None:
            mesh.materials.append(mat)
        obj = bpy.data.objects.new(self.name, mesh)
        obj.location = xyz(self.pivot)
        bpy.context.scene.collection.objects.link(obj)
        obj.parent = root
        return obj


def make_matte_material(name="raft_matte"):
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 0.92
    bsdf.inputs["Metallic"].default_value = 0.0
    attr = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Color"
    mat.node_tree.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def build_frame(base, col):
    """Curved bent-bow weathered wood arch on pale granite feet, tarred collars/stays, sagging head rope."""
    for sx in (-1.0, 1.0):
        px = sx * ARCH_RX
        base.tapered_box(px, 0.0, -0.75, 0.85, 0.78, 0.78, 0.50, 0.50, G_STONE, mottle=0.09)
        # Side stay peg + angled dark tarred hemp guy rope resisting wind load.
        gx = sx * (ARCH_RX + 2.35)
        base.rod((gx, -0.75, 0.0), (gx, 0.70, 0.0), 0.19, G_WOOD_B, sides=5, mottle=0.07)
        anchor = arch_pt(0.32 * math.pi if sx < 0 else 0.68 * math.pi)
        base.rod((gx, 0.48, 0.0), (anchor[0] + sx * 0.16, anchor[1], 0.0), 0.075, G_HEMP_OLD, sides=4)
        # Simple box collider for arch foot/lower leg only (clear lane stays >= 11.4 m wide).
        col.box((px - 0.52, -0.75, -0.52), (px + 0.52, 6.20, 0.52))

    # Smooth 12-segment continuous mitered bent-bow arch rib (shared rings, zero joint gaps).
    segs = 12
    arch = [arch_pt(math.pi * k / segs) for k in range(segs + 1)]
    base.tube_curve(arch, ARCH_R, G_WOOD_A, sides=6, mottle=0.07, grain_tones=(G_WOOD_A, G_WOOD_B, G_WOOD_A))
    # Dark tarred rope collars wrapped cleanly tangent to the rib.
    for k in (2, 4, 6, 8, 10):
        tang = norm3(sub(arch[k + 1], arch[k - 1]))
        base.rod(add3(arch[k], scale3(tang, -0.14)), add3(arch[k], scale3(tang, 0.14)), ARCH_R + 0.07, G_TAR, sides=6)

    # Outward wooden peg on the right bow shoulder where `net_mended_shuttle` hangs clear outside the leg.
    peg_y = 6.20
    peg_x = arch_inner_x(peg_y) + ARCH_R + 0.25
    base.rod((peg_x - 0.20, peg_y, 0.0), (peg_x + 2.05, peg_y, 0.0), 0.12, G_WOOD_A, sides=5)
    base.rod((peg_x + 1.80, peg_y, 0.0), (peg_x + 1.96, peg_y, 0.0), 0.16, G_TAR, sides=5)

    # Sagging thick dark tarred head rope tying cleanly between both haunches (lowest mid y = 6.80 m).
    hpts = []
    for k in range(11):
        u = -1.0 + 2.0 * k / 10.0
        xx = u * (HEAD_HALF_X + 0.42)
        hpts.append((xx, head_rope_y(xx), 0.0))
    base.tube_curve(hpts, R_HEAD, G_HEMP_OLD, sides=5, mottle=0.04)


def _in_hole(x, y):
    """Organic rounded-oval tear opening centered at (0, 2.85), inviting straight down to deck."""
    dx = x / 3.18
    dy = (y - 2.75) / 2.85
    # Gently widened bottom so it opens smoothly to the ground like a parted curtain tear.
    wob = 0.07 * math.sin(y * 1.4 + x * 0.6)
    return (dx * dx + dy * dy + wob) < 1.0


def _diamond_nodes(seed):
    """Staggered vertical diamond lattice (cell ~1.18 m wide x 1.48 m tall) with slight organic unevenness."""
    rng = random.Random(seed)
    dx = 1.18
    dy = 0.74  # vertical half-diamond height -> full diamond height 1.48 m
    rows = []
    nx = 5     # columns -5..+5 cover x ~ -5.90..+5.90
    ny = 11    # rows 0..10 cover y ~ 0.38..7.78
    for j in range(ny):
        row = {}
        y_base = 0.38 + j * dy
        shift = 0.5 * dx if (j % 2 == 1) else 0.0
        for i in range(-nx, nx + 1):
            xx = i * dx + shift
            # Organic sag + gentle hand-tied unevenness (never ruler-straight!).
            jx = rng.uniform(-0.10, 0.10)
            jy = rng.uniform(-0.08, 0.08) - 0.24 * (1.0 - min(1.0, (xx / 5.4) ** 2))
            jz = rng.uniform(-0.04, 0.04)
            p = (xx + jx, y_base + jy, jz)
            max_x = arch_inner_x(max(0.4, p[1]))
            if abs(p[0]) <= max_x + 0.08 and p[1] <= head_rope_y(p[0]) + 0.08:
                row[i] = p
        rows.append(row)
    return rows


def _add_dark_torn_net(base, seed=6100, skip_bottom_hole=True):
    """Sagging dark tarred hemp diamond net with wide tear and downward-drooping broken strand tails."""
    rng = random.Random(seed)
    rows = _diamond_nodes(seed)

    # Top dark header rope clinging along the sagging head rope.
    hpts = [(-4.85 + 9.70 * k / 6.0, head_rope_y(-4.85 + 9.70 * k / 6.0) - 0.04, 0.0) for k in range(7)]
    base.rope_curve(hpts, R_OLD * 1.35, G_HEMP_OLD, sides=3, mottle=0.04)

    # Diamond diagonal edges connecting alternating staggered rows.
    for j in range(len(rows) - 1):
        r0 = rows[j]
        r1 = rows[j + 1]
        for i, p0 in r0.items():
            # Diagonal neighbors in row j+1:
            nbrs = (i - 1, i) if (j % 2 == 0) else (i, i + 1)
            for ni in nbrs:
                if ni not in r1:
                    continue
                p1 = r1[ni]
                in0 = skip_bottom_hole and _in_hole(p0[0], p0[1])
                in1 = skip_bottom_hole and _in_hole(p1[0], p1[1])
                if not in0 and not in1:
                    base.rod(p0, p1, R_OLD, G_HEMP_OLD, sides=3, mottle=0.05)
                elif in0 != in1:
                    # Torn edge! Instead of sticking sideways, droop a broken tail limp DOWNWARD!
                    rim = p1 if in0 else p0
                    drop_len = rng.uniform(0.50, 1.15)
                    end_y = max(NET_BOT_Y + 0.08, rim[1] - drop_len)
                    sway_x = rng.uniform(-0.15, 0.15)
                    sway_z = rng.uniform(-0.08, 0.08)
                    end = (rim[0] + sway_x, end_y, rim[2] + sway_z)
                    base.rod(rim, end, R_TAIL, G_HEMP_OLD, sides=3, mottle=0.05, r_end=R_TAIL * 0.7)

    # Bottom weighted dark border ends for the outer curtains so every side reaches NET_BOT_Y cleanly.
    for i, p in rows[0].items():
        if not (skip_bottom_hole and _in_hole(p[0], p[1])):
            base.rod(p, (p[0], NET_BOT_Y, p[2]), R_OLD, G_HEMP_OLD, sides=3, mottle=0.05)
            base.sinker(p[0], NET_BOT_Y - 0.02, p[2], r=0.075, h=0.15)


def _slack_curve(a, b, sag, segs=10, z_bow=0.04):
    pts = []
    for k in range(segs + 1):
        t = k / segs
        xx = a[0] + (b[0] - a[0]) * t
        yy = a[1] + (b[1] - a[1]) * t - sag * 4.0 * t * (1.0 - t)
        zz = a[2] + (b[2] - a[2]) * t + z_bow * math.sin(math.pi * t)
        pts.append((xx, yy, zz))
    return pts


def _add_whipped_rope(base, pts, r=R_NEW, every_m=1.25):
    """Draw a thick warm cream rope with thin dark tarred whipping bands every ~1.2 m."""
    base.rope_curve(pts, r, G_CREAM, sides=4, mottle=0.015)
    acc = 0.0
    nxt = every_m * 0.6
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        dv = sub(b, a)
        seg = math.sqrt(dot(dv, dv))
        if seg < 1e-5:
            continue
        tang = scale3(dv, 1.0 / seg)
        while acc + seg >= nxt:
            t = (nxt - acc) / seg
            mid = add3(a, scale3(dv, t))
            base.rod(add3(mid, scale3(tang, -0.055)), add3(mid, scale3(tang, 0.055)), r + 0.016, G_TAR, sides=4)
            nxt += every_m
        acc += seg


def _add_state1_line(base):
    """One thick (14.6 cm) slack warm cream rope woven left-to-right with dark whipping bands."""
    pts = _slack_curve((-3.45, 4.18, 0.03), (3.55, 3.35, -0.02), sag=1.35, segs=10, z_bow=0.06)
    _add_whipped_rope(base, pts, R_NEW, every_m=1.25)
    base.rod(pts[0], (pts[0][0] - 0.14, pts[0][1] + 0.24, pts[0][2]), R_NEW * 1.25, G_CREAM, sides=4)
    base.rod(pts[-1], (pts[-1][0] + 0.14, pts[-1][1] + 0.24, pts[-1][2]), R_NEW * 1.25, G_CREAM, sides=4)
    base.rod(pts[-1], (pts[-1][0] + 0.10, pts[-1][1] - 0.72, 0.06), R_TAIL * 1.4, G_CREAM, sides=3)


def _add_state2_line(base):
    """Second thick (14.6 cm) slack cream rope crossing off-center with dark whipping bands."""
    pts = _slack_curve((-3.15, 5.28, 0.0), (3.52, 1.85, 0.0), sag=1.08, segs=10, z_bow=-0.05)
    _add_whipped_rope(base, pts, R_NEW, every_m=1.25)
    base.rod(pts[0], (pts[0][0] - 0.16, pts[0][1] + 0.26, pts[0][2]), R_NEW * 1.25, G_CREAM, sides=4)
    base.rod(pts[-1], (pts[-1][0] + 0.16, pts[-1][1] - 0.56, 0.03), R_TAIL * 1.4, G_CREAM, sides=3)
    # Dark tarred seizing knot where both cream ropes cross off-center.
    base.sinker(-0.32, 2.38, 0.02, r=0.115, h=0.22, tone=G_TAR)


def build_state0(root, mat):
    s = Surface("net_mended_state0", 6101, smooth=True)
    _add_dark_torn_net(s, seed=6100)
    s.finish(root, mat)


def build_state1(root, mat):
    s = Surface("net_mended_state1", 6102, smooth=True)
    _add_dark_torn_net(s, seed=6100)
    _add_state1_line(s)
    s.finish(root, mat)


def build_state2(root, mat):
    s = Surface("net_mended_state2", 6103, smooth=True)
    _add_dark_torn_net(s, seed=6100)
    _add_state1_line(s)
    _add_state2_line(s)
    s.finish(root, mat)


def build_state3(root, mat):
    """Whole mended net: static dark border + upper static cream valance (>= 6 m) + 9 swinging diamond-zigzag strands."""
    static_s = Surface("net_mended_state3", 6104, smooth=True)
    _add_dark_torn_net(static_s, seed=6100)
    # Static upper cream diamond valance strictly above y = 6.0 m (keeps lower opening completely unlinked).
    top_xs = [-2.8, -2.1, -1.4, -0.7, 0.0, 0.7, 1.4, 2.1, 2.8]
    for k in range(len(top_xs) - 1):
        x0, x1 = top_xs[k], top_xs[k + 1]
        xm = 0.5 * (x0 + x1)
        static_s.rod((x0, head_rope_y(x0) - 0.02, 0.0), (xm, 6.06, 0.0), R_NEW * 0.85, G_CREAM, sides=3, mottle=0.015)
        static_s.rod((x1, head_rope_y(x1) - 0.02, 0.0), (xm, 6.06, 0.0), R_NEW * 0.85, G_CREAM, sides=3, mottle=0.015)
    static_s.finish(root, mat)

    # 9 independent swinging curtain strands, alternating bend sign so neighboring bends nearly kiss to form diamonds!
    # Spacing = 0.70 m, bend amp = 0.275 m, rope r = 0.070 m -> ~6 mm real air gap at rest, zero cross-links below 6.0 m.
    bend_amp = 0.275
    r_strand = 0.070  # 14.0 cm thick warm cream strand
    n_seg = 6
    for idx, xx in enumerate(top_xs):
        y_top = head_rope_y(xx) - 0.04
        strand = Surface(f"curtain_strand_{idx}", 6110 + idx, pivot=(xx, y_top, 0.0), smooth=True)
        phase = 1.0 if (idx % 2 == 0) else -1.0
        pts = [(xx, y_top, 0.0)]
        for s in range(1, n_seg):
            t = s / n_seg
            yy = y_top + (NET_BOT_Y - y_top) * t
            sign = phase if (s % 2 == 1) else -phase
            pts.append((xx + sign * bend_amp, yy, 0.0))
        pts.append((xx, NET_BOT_Y + 0.06, 0.0))
        # Whipping collar every ~1.25 m (near alternating bends) so diamonds pop against bright AND dark rock!
        _add_whipped_rope(strand, pts, r_strand, every_m=1.25)
        # Forged dark iron sinker weight just above the ground.
        strand.sinker(xx, NET_BOT_Y - 0.02, 0.0, r=0.095, h=0.22, tone=G_DARK)
        strand.finish(root, mat)


def build_shuttle(root, mat):
    """Separate thick pale-wood needle shuttle (~2.2 m long) wound with warm cream yarn (base at y = 0)."""
    s = Surface("net_mended_shuttle", 6106, smooth=True)
    s.rod((0.0, 0.0, 0.0), (0.0, 0.65, 0.0), 0.045, G_PALE_WOOD, sides=6, r_end=0.21)
    s.rod((0.0, 0.65, 0.0), (0.0, 1.55, 0.0), 0.21, G_PALE_WOOD, sides=6, r_end=0.21)
    s.rod((0.0, 1.55, 0.0), (0.0, 2.20, 0.0), 0.21, G_PALE_WOOD, sides=6, r_end=0.045)
    s.rod((0.0, 0.78, 0.0), (0.0, 1.44, 0.0), 0.270, G_CREAM, sides=6, mottle=0.015)
    s.rod((0.0, 1.08, 0.0), (0.0, 1.16, 0.0), 0.285, G_TAR, sides=6)
    s.rod((0.0, 2.15, 0.0), (0.0, 3.85, 0.0), 0.072, G_CREAM, sides=4, mottle=0.015)
    s.box((-0.13, 3.70, -0.13), (0.13, 3.92, 0.13), G_CREAM, mottle=0.015)
    s.finish(root, mat)


def gltf_metrics(path):
    data = Path(path).read_bytes()
    length = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + length])
    tris = verts = draws = 0
    lo, hi = [float("inf")] * 3, [-float("inf")] * 3
    for mesh in doc["meshes"]:
        for prim in mesh["primitives"]:
            p = doc["accessors"][prim["attributes"]["POSITION"]]
            verts += p["count"]
            tris += doc["accessors"][prim["indices"]]["count"] // 3
            draws += 1
            for k in range(3):
                lo[k], hi[k] = min(lo[k], p["min"][k]), max(hi[k], p["max"][k])
    return {"triangles": tris, "vertices": verts, "primitives": draws, "materials": [m["name"] for m in doc.get("materials", [])],
            "nodes": [n["name"] for n in doc["nodes"]], "bounds": {"min": lo, "max": hi}}


def export_fn(out, fname, build_cb):
    common.reset()
    root = common.empty(fname + "_root")
    mat = make_matte_material("raft_matte")
    build_cb(root, mat)
    path = out / (fname + ".glb")
    common.export(root, str(path))
    m = gltf_metrics(path)
    m["sha256"] = hashlib.sha256(path.read_bytes()).hexdigest()
    print("NET_MENDED_V2_EXPORT", fname, json.dumps(m, sort_keys=True))
    return m


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", default=str(MODELS))
    args = parser.parse_args(argv)
    out = Path(args.out_dir)
    out.mkdir(parents=True, exist_ok=True)

    # Log exact arch clear widths to confirm >= 11.4 m at ball height.
    for h in (0.65, 2.0, 4.0, 6.2):
        print(f"ARCH_CLEAR_WIDTH y={h:.2f} width={arch_inner_x(h) * 2.0:.2f} m")
    print(f"HEAD_ROPE_MID_Y={HEAD_MID_Y:.2f} m, HEAD_ROPE_END_Y={HEAD_END_Y:.2f} m")

    def _build_frame_wrap(root, mat):
        s = Surface("net_mended_frame", 6099, smooth=False)
        c = Surface("net_mended_frame-col", 6099, colored=False)
        build_frame(s, c)
        s.finish(root, mat)
        c.finish(root, None)

    m_frame = export_fn(out, "net_mended_frame", _build_frame_wrap)
    states_tris = 0
    for name, fn in (
        ("net_mended_state0", build_state0),
        ("net_mended_state1", build_state1),
        ("net_mended_state2", build_state2),
        ("net_mended_state3", build_state3),
    ):
        m = export_fn(out, name, fn)
        states_tris += m["triangles"]
    m_shuttle = export_fn(out, "net_mended_shuttle", build_shuttle)
    total_with_frame = states_tris + m_frame["triangles"]
    print("NET_MENDED_V2_STATES_TRIS", states_tris)
    print("NET_MENDED_V2_WITH_FRAME_TRIS", total_with_frame)
    print("NET_MENDED_V2_ALL_TRIS", total_with_frame + m_shuttle["triangles"])
    assert states_tris <= 7000, f"All four states exceeded 7000 tris: {states_tris}"
    assert total_with_frame <= 7800, f"States + frame exceeded 7800 tris: {total_with_frame}"


if __name__ == "__main__":
    main()
