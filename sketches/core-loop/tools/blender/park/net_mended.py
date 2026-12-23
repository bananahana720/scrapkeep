"""Net that the ball mends (World 3 Islands, row `net_mended`): grey-form modular parts.

No placement, no layout file, no motion, neutral matte `raft_matte` material only.
Primary gate opening: 11.1 m clear width (x in [-5.55, +5.55], >= 10 m) x 6.8 m clear head rope height (>= 6 m).

Parts exported:
  net_mended_frame.glb    two weathered mooring posts on stone feet, angled tension stays, head rope at y = 6.80 m.
                          Collider `net_mended_frame-col`: two simple boxes for the posts ONLY.
  net_mended_state0.glb   torn net (dark tarred hemp border + wide jagged open center tear).
  net_mended_state1.glb   one line in (same torn border + one bold cream vertical stitch line through the hole).
  net_mended_state2.glb   two lines in (same torn border + bold cream X cross-lash with central knot).
  net_mended_state3.glb   whole curtain (dark tarred border + full cream weighted hanging strands, unlashed at foot).
  net_mended_shuttle.glb  separate thick needle-shaped weaving shuttle hanging on a cord (no collider).
  net_mended_alt_arch.glb optional simpler comparison sketch: bent-bow wishbone loom arch with fan curtain (no collider).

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

POST_CX = 6.10           # post centers; inner faces at +-5.58 m -> 11.16 m clear opening (>= 10 m)
HEAD_Y = 6.80            # clear head rope underside (>= 6 m)
TOP_Y = 8.45             # post tops above head rope
NET_HALF_X = 5.45        # net border spans exact [-5.45, +5.45] across all four states
NET_BOT_Y = 0.28         # net curtain foot clears the deck cleanly

# Neutral grey-form palette (dark tarred hemp vs bright pale cream new mend lines; no glow/red/orange/teal).
G_STONE = ("989792", "85847f", "61605c")
G_TIMBER = ("b6b4ae", "a09e98", "76746f")
G_HEMP_OLD = ("423f3a", "33302c", "24221f")
G_DARK = ("4e5052", "3d3f41", "2b2d2f")
G_CREAM = ("f2ecdc", "e3dcc9", "bcb6a4")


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


class Surface:
    def __init__(self, name, seed, colored=True):
        self.name = name
        self.colored = colored
        self.rng = random.Random(seed)
        self.verts, self.tris, self.colors = [], [], []

    def add(self, verts, faces, tone=G_TIMBER, mottle=0.05):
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

    def box(self, lo, hi, tone=G_TIMBER, mottle=0.05):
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

    def rod(self, a, b, r, tone=G_TIMBER, sides=6, mottle=0.04, r_end=None):
        rb = r if r_end is None else r_end
        d = norm3(sub(b, a))
        up = (0.0, 1.0, 0.0) if abs(d[1]) < 0.9 else (1.0, 0.0, 0.0)
        u = norm3(cross(d, up))
        v = cross(d, u)
        ring_a = [add3(scale3(u, math.cos(2.0 * math.pi * k / sides) * r), scale3(v, math.sin(2.0 * math.pi * k / sides) * r)) for k in range(sides)]
        ring_b = [add3(scale3(u, math.cos(2.0 * math.pi * k / sides) * rb), scale3(v, math.sin(2.0 * math.pi * k / sides) * rb)) for k in range(sides)]
        pts = [add3(a, q) for q in ring_a] + [add3(b, q) for q in ring_b]
        faces = [tuple(range(sides)), tuple(range(sides, 2 * sides))]
        faces += [(i, (i + 1) % sides, sides + (i + 1) % sides, sides + i) for i in range(sides)]
        self.add(pts, faces, tone, mottle)

    def rope_catenary(self, a, b, sag, r, tone=G_HEMP_OLD, segs=8, sides=6):
        pts = []
        for i in range(segs + 1):
            t = i / segs
            p = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t - sag * 4.0 * t * (1.0 - t), a[2] + (b[2] - a[2]) * t)
            pts.append(p)
        for i in range(segs):
            self.rod(pts[i], pts[i + 1], r, tone, sides=sides, mottle=0.04)

    def finish(self, root, mat):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata([xyz(v) for v in self.verts], [], [tuple(t) for t in self.tris])
        mesh.update()
        for poly in mesh.polygons:
            poly.use_smooth = False
        if self.colored:
            attr = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")
            for poly, c in zip(mesh.polygons, self.colors):
                for li in poly.loop_indices:
                    attr.data[li].color = common.rgba(c)
            mesh.color_attributes.active_color = attr
        if mat is not None:
            mesh.materials.append(mat)
        obj = bpy.data.objects.new(self.name, mesh)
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
    """Two weathered mooring posts on stone feet, tension stays, and head rope at y = 6.80 m."""
    for sx in (-1.0, 1.0):
        px = sx * POST_CX
        # Battered stone collar footing (sunk down to y = -0.80).
        base.tapered_box(px, 0.0, -0.80, 0.95, 0.82, 0.82, 0.56, 0.56, G_STONE)
        # Main weathered round mooring post (slight taper from bottom to top).
        base.rod((px, 0.85, 0.0), (px, TOP_Y, 0.0), 0.46, G_TIMBER, sides=8, r_end=0.38)
        # Dark tarred rope wraps & carved bollard head collar.
        base.rod((px, HEAD_Y - 0.14, 0.0), (px, HEAD_Y + 0.34, 0.0), 0.47, G_HEMP_OLD, sides=8)
        base.rod((px, 1.05, 0.0), (px, 1.38, 0.0), 0.51, G_DARK, sides=8)
        base.rod((px, TOP_Y - 0.36, 0.0), (px, TOP_Y + 0.10, 0.0), 0.43, G_DARK, sides=8)
        # Outward mooring cleat/horn (plus outward X peg on right post carrying the hanging shuttle cord).
        base.rod((px, HEAD_Y + 0.65, -0.78), (px, HEAD_Y + 0.65, 0.78), 0.16, G_TIMBER, sides=6)
        if sx > 0:
            base.rod((px, HEAD_Y + 0.65, 0.0), (px + 1.05, HEAD_Y + 0.65, 0.0), 0.14, G_TIMBER, sides=6)
            base.rod((px + 0.85, HEAD_Y + 0.65, 0.0), (px + 0.96, HEAD_Y + 0.65, 0.0), 0.19, G_HEMP_OLD, sides=6)
        # Angled rear guy-rope stay down to a timber ground peg outside the lane.
        gx = sx * (POST_CX + 2.35)
        base.rod((gx, -0.80, 0.0), (gx, 0.75, 0.0), 0.22, G_TIMBER, sides=6)
        base.rod((gx, 0.45, 0.0), (px + sx * 0.22, HEAD_Y + 0.55, 0.0), 0.10, G_HEMP_OLD, sides=6)
        # Simple post-only box collider (two boxes total, zero rope/net colliders).
        col.box((px - 0.48, -0.80, -0.48), (px + 0.48, TOP_Y, 0.48))

    # Heavy thick head rope stretched cleanly between both posts (lowest point at y = 6.80 m >= 6.0 m).
    base.rope_catenary((-POST_CX + 0.25, HEAD_Y + 0.22, 0.0), (POST_CX - 0.25, HEAD_Y + 0.22, 0.0), 0.22, 0.18, G_HEMP_OLD, segs=8, sides=7)
    base.rope_catenary((-POST_CX + 0.25, HEAD_Y + 0.44, 0.0), (POST_CX - 0.25, HEAD_Y + 0.44, 0.0), 0.16, 0.10, G_HEMP_OLD, segs=8, sides=6)


def _add_torn_border(base):
    """Dark tarred hemp outer border net framing the giant central tear (~6.0 m wide x 5.2 m high)."""
    # Heavy side anchor ropes running down to NET_BOT_Y so every state shares exact bounds and base contact.
    for sx in (-1.0, 1.0):
        ox = sx * NET_HALF_X
        base.rod((ox, NET_BOT_Y, 0.0), (ox, HEAD_Y + 0.08, 0.0), 0.11, G_HEMP_OLD, sides=6)
        # Torn dark side curtain columns (4 thick vertical strands framing left/right edge, opening starts at |x|=3.1).
        for dx, h_top in ((0.65, 6.72), (1.38, 6.66), (2.18, 6.58)):
            xx = sx * (NET_HALF_X - dx)
            base.rod((xx, NET_BOT_Y, 0.0), (xx, h_top, 0.0), 0.09, G_HEMP_OLD, sides=5)
            # Sinker weight bead at the bottom of each vertical strand.
            base.box((xx - 0.12, NET_BOT_Y - 0.02, -0.12), (xx + 0.12, NET_BOT_Y + 0.20, 0.12), G_DARK)
        # Cross cords tying the dark outer curtains horizontally (leaving central tear wide open).
        for yy in (1.25, 2.55, 3.85, 5.15, 6.15):
            base.rod((sx * NET_HALF_X, yy, 0.0), (sx * 3.15, yy, 0.0), 0.085, G_HEMP_OLD, sides=5)
        # Ragged broken rope tails curling slightly into the tear edge.
        for ty, tz_len in ((1.65, 0.55), (3.10, 0.72), (4.65, 0.60)):
            base.rod((sx * 3.25, ty, 0.0), (sx * (3.25 - tz_len), ty - 0.42, 0.16 * sx), 0.075, G_HEMP_OLD, sides=5)

    # Top dark header valance across the whole opening (sagging slightly in the middle).
    base.rope_catenary((-NET_HALF_X, HEAD_Y + 0.08, 0.0), (NET_HALF_X, HEAD_Y + 0.08, 0.0), 0.18, 0.12, G_HEMP_OLD, segs=6, sides=6)
    base.rope_catenary((-NET_HALF_X, HEAD_Y - 0.65, 0.0), (NET_HALF_X, HEAD_Y - 0.65, 0.0), 0.22, 0.085, G_HEMP_OLD, segs=6, sides=5)
    for xx in (-2.0, -1.0, 0.0, 1.0, 2.0):
        base.rod((xx, HEAD_Y - 1.15, 0.0), (xx, HEAD_Y + 0.02, 0.0), 0.075, G_HEMP_OLD, sides=5)


def build_state0(base):
    """State 0 — Torn: wide open jagged central tear with dangling broken dark cords."""
    _add_torn_border(base)


def build_state1(base):
    """State 1 — One line in: ONE bold thick cream vertical stitch line splitting the hole."""
    _add_torn_border(base)
    # Bold vertical cream mend rope (r = 0.16 m) running cleanly from base weight knot up to head rope.
    base.rod((0.0, NET_BOT_Y, 0.0), (0.0, HEAD_Y + 0.02, 0.0), 0.16, G_CREAM, sides=7, mottle=0.02)
    # Big chunky cream tie-knots top, center, and bottom weight (reads unmistakably as '|' from 40 m).
    base.box((-0.28, NET_BOT_Y - 0.02, -0.22), (0.28, NET_BOT_Y + 0.42, 0.22), G_CREAM, mottle=0.02)
    base.box((-0.34, 5.75, -0.22), (0.34, 6.28, 0.22), G_CREAM, mottle=0.02)
    base.box((-0.30, 3.05, -0.20), (0.30, 3.55, 0.20), G_CREAM, mottle=0.02)


def build_state2(base):
    """State 2 — Two lines in: TWO bold thick cream criss-cross lines forming a giant 'X'."""
    _add_torn_border(base)
    # Giant cream X connecting opposite upper tear corners down to outer bottom anchor weights (at NET_BOT_Y).
    base.rod((-3.25, 6.08, 0.0), (3.25, NET_BOT_Y + 0.04, 0.0), 0.165, G_CREAM, sides=7, mottle=0.02)
    base.rod((3.25, 6.08, 0.0), (-3.25, NET_BOT_Y + 0.04, 0.0), 0.165, G_CREAM, sides=7, mottle=0.02)
    # Huge central cream lash knot where both lines cross + corner tie blocks.
    base.box((-0.44, 2.86, -0.28), (0.44, 3.68, 0.28), G_CREAM, mottle=0.02)
    for sx in (-1.0, 1.0):
        base.box((sx * 3.25 - 0.22, NET_BOT_Y - 0.02, -0.22), (sx * 3.25 + 0.22, NET_BOT_Y + 0.36, 0.22), G_CREAM, mottle=0.02)
        base.box((sx * 3.25 - 0.24, 5.82, -0.20), (sx * 3.25 + 0.24, 6.28, 0.20), G_CREAM, mottle=0.02)


def build_state3(base):
    """State 3 — Whole curtain: dark outer border + full cream weighted strands, unlashed at foot."""
    _add_torn_border(base)
    # Nine full-height cream hanging curtain strands spanning the entire former hole (no hole left!).
    for xx in (-2.6, -1.95, -1.3, -0.65, 0.0, 0.65, 1.3, 1.95, 2.6):
        base.rod((xx, NET_BOT_Y, 0.0), (xx, HEAD_Y - 0.02, 0.0), 0.115, G_CREAM, sides=6, mottle=0.02)
        # Small dark sinker weight at bottom of each free-hanging strand (bottom stays unlashed!).
        base.box((xx - 0.13, NET_BOT_Y - 0.02, -0.13), (xx + 0.13, NET_BOT_Y + 0.26, 0.13), G_DARK, mottle=0.03)
    # Upper-half horizontal cream mesh bands binding the curtain smoothly to the head rope (lower half parts freely!).
    for yy in (6.15, 5.30, 4.45, 3.60):
        base.rod((-3.30, yy, 0.0), (3.30, yy, 0.0), 0.095, G_CREAM, sides=6, mottle=0.02)
    # Central cream cross-brace diamond patch over the former tear center.
    base.rod((-2.6, 5.30, 0.0), (0.0, 3.60, 0.0), 0.105, G_CREAM, sides=6, mottle=0.02)
    base.rod((2.6, 5.30, 0.0), (0.0, 3.60, 0.0), 0.105, G_CREAM, sides=6, mottle=0.02)


def build_shuttle(base):
    """Separate thick needle-shaped weaving shuttle (~2.2 m long) hanging on a cream cord (base at y = 0)."""
    # Tapered pointed boat-needle silhouette (readable from 40 m beside the right post).
    base.rod((0.0, 0.0, 0.0), (0.0, 0.65, 0.0), 0.05, G_TIMBER, sides=6, r_end=0.22)
    base.rod((0.0, 0.65, 0.0), (0.0, 1.55, 0.0), 0.22, G_TIMBER, sides=6, r_end=0.22)
    base.rod((0.0, 1.55, 0.0), (0.0, 2.20, 0.0), 0.22, G_TIMBER, sides=6, r_end=0.05)
    # Wound cream mend-cord spool bulged around the middle of the needle body.
    base.rod((0.0, 0.78, 0.0), (0.0, 1.44, 0.0), 0.275, G_CREAM, sides=7, mottle=0.02)
    # Vertical cream hanging line rising up to the mooring post cleat (3.85 m total height).
    base.rod((0.0, 2.15, 0.0), (0.0, 3.85, 0.0), 0.075, G_CREAM, sides=5, mottle=0.02)
    base.box((-0.14, 3.70, -0.14), (0.14, 3.92, 0.14), G_CREAM, mottle=0.02)


def build_alt_arch(base):
    """Simpler comparison sketch: bent-bow wishbone loom arch with soft fan warp strands and side needle."""
    # Two battered stone feet at x = +-6.0 m.
    for sx in (-1.0, 1.0):
        base.tapered_box(sx * 6.0, 0.0, -0.60, 0.75, 0.72, 0.72, 0.48, 0.48, G_STONE)
    # Smooth 12-segment curved laminated timber hoop arching up to y = 7.95 m (clear height > 7.4 m, width > 11 m).
    segs = 12
    arch = []
    for k in range(segs + 1):
        ang = math.pi * k / segs
        ax = -math.cos(ang) * 6.0
        ay = 0.65 + math.sin(ang) * 7.25
        arch.append((ax, ay, 0.0))
    for k in range(segs):
        base.rod(arch[k], arch[k + 1], 0.34, G_TIMBER, sides=7)
    # Dark tarred lashing bands wrapped cleanly tangent to the curved rib at crown and haunches.
    for k in (2, 6, 10):
        tang = norm3(sub(arch[k + 1], arch[k - 1]))
        p0 = add3(arch[k], scale3(tang, -0.14))
        p1 = add3(arch[k], scale3(tang, 0.14))
        base.rod(p0, p1, 0.41, G_HEMP_OLD, sides=7)
    # Soft vertical curtain of dark outer strands + 3 bold cream central warp bands (no bulky horizontal frame!).
    for xx, is_cream in ((-4.2, False), (-3.3, False), (-2.4, False), (-1.1, True), (0.0, True), (1.1, True), (2.4, False), (3.3, False), (4.2, False)):
        u = max(-0.98, min(0.98, xx / 6.0))
        top_y = 0.65 + math.sqrt(1.0 - u * u) * 7.25 - 0.15
        tone = G_CREAM if is_cream else G_HEMP_OLD
        r = 0.135 if is_cream else 0.09
        base.rod((xx, NET_BOT_Y, 0.0), (xx, top_y, 0.0), r, tone, sides=6, mottle=0.02 if is_cream else 0.04)
        base.box((xx - 0.13, NET_BOT_Y - 0.02, -0.13), (xx + 0.13, NET_BOT_Y + 0.24, 0.13), G_DARK)
    # Oversized carved needle shuttle lashed cleanly across the front (+Z) face of the right bow leg.
    base.rod((5.22, 1.85, 0.48), (5.58, 4.10, 0.48), 0.18, G_TIMBER, sides=6, r_end=0.06)
    base.rod((5.32, 2.52, 0.48), (5.48, 3.45, 0.48), 0.24, G_CREAM, sides=6, mottle=0.02)
    base.rod((5.38, 2.98, 0.0), (5.38, 2.98, 0.48), 0.10, G_HEMP_OLD, sides=5)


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


def export_part(out, fname, surfaces, col_surf=None):
    common.reset()
    root = common.empty(fname + "_root")
    mat = make_matte_material("raft_matte")
    for s in surfaces:
        s.finish(root, mat)
    if col_surf is not None:
        col_surf.finish(root, None)
    path = out / (fname + ".glb")
    common.export(root, str(path))
    m = gltf_metrics(path)
    m["sha256"] = hashlib.sha256(path.read_bytes()).hexdigest()
    print("NET_MENDED_EXPORT", fname, json.dumps(m, sort_keys=True))
    return m


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", default=str(MODELS))
    args = parser.parse_args(argv)
    out = Path(args.out_dir)
    out.mkdir(parents=True, exist_ok=True)

    total = 0
    parts = [
        ("net_mended_frame", build_frame, True, 5101),
        ("net_mended_state0", build_state0, False, 5102),
        ("net_mended_state1", build_state1, False, 5103),
        ("net_mended_state2", build_state2, False, 5104),
        ("net_mended_state3", build_state3, False, 5105),
        ("net_mended_shuttle", build_shuttle, False, 5106),
    ]
    for fname, fn, has_col, seed in parts:
        s = Surface(fname, seed)
        if has_col:
            c = Surface(fname + "-col", seed, colored=False)
            fn(s, c)
            m = export_part(out, fname, [s], c)
        else:
            fn(s)
            m = export_part(out, fname, [s])
        total += m["triangles"]
    print("NET_MENDED_PRIMARY_TOTAL_TRIS", total)
    assert total <= 6000, f"Primary kit exceeded 6000 tris: {total}"

    alt = Surface("net_mended_alt_arch", 5107)
    build_alt_arch(alt)
    export_part(out, "net_mended_alt_arch", [alt])


if __name__ == "__main__":
    main()
