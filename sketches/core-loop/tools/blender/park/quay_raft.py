"""Drifting Quay raft module (World 3 Islands): one repeatable piece, 12 m long x 14 m wide.

Convention: +Y up, ride along +Z, centred on (0, 0, 0) with the flat closed deck top at exact y = 0.0.
Repeats cleanly along Z at steps of 12.0 m (z = -6.0..+6.0) with no seam gap and no doubled cross-beam.
Collider `quay_raft-col` is a single box: (-7.0, -0.80, -6.0) to (+7.0, 0.0, +6.0).

Nodes (at most 3 draws near):
  quay_raft_deck       flat top deck with a packed 1024x1024 transverse-plank albedo texture (joints, nail heads, two pale new planks)
  quay_raft            beams (bleached wood with darker ends), lighter outer fascia edges, 1.5x twisted warm hemp ropes, tarred bands, dark iron ring, stitched raw-linen ballast bags
  quay_raft_torn_rope  optional torn loose corner rope node so only the loose raft shows it

  /Applications/Blender.app/Contents/MacOS/Blender --background --threads 2 --python-exit-code 1 \\
      --python sketches/core-loop/tools/blender/park/quay_raft.py -- [--out-dir DIR]
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import random
import struct
import sys
import zlib

import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import common

MODELS = Path(common.SKETCH) / "assets/models/park"

LENGTH_M = 12.0
WIDTH_M = 14.0
HX = WIDTH_M * 0.5   # 7.0
HZ = LENGTH_M * 0.5  # 6.0
DECK_THICK = 0.14
FASCIA_W = 0.24
BEAM_X = 5.10
BEAM_Y = -0.48
BEAM_R = 0.34
CROSS_ZS = (-4.2, -1.4, 1.4, 4.2)  # strictly inside +-6.0 so repeated rafts never double a beam
RING_Y = 9.6
RING_R = 0.72
RING_TUBE = 0.115
ROPE_R = 0.128  # 1.5x the grey-form 0.085 m thickness
MAX_TRIS = 3000

# Painted palette (no granite, no glow, no red, no orange, no teal).
FASCIA_T = ("e2dac9", "d4cbb7", "a99f8c")   # one tone lighter than the planks so deck edge pops
BEAM_T = ("b8ad98", "a39782", "756b5b")     # bleached grey-brown wood
BEAM_END_T = ("786b59", "665a49", "493f33") # darker weathered ends
HEMP_A = ("cbb68b", "b7a176", "857452")     # warm undyed hemp
HEMP_B = ("bba477", "a58f65", "756444")     # alternate strand shadow tone for rope twist
BAG_T = ("d8cfb8", "c6bca3", "968d78")      # raw linen canvas bags
SEAM_T = ("857963", "736754", "52493b")     # stitched canvas seam
TAR_T = ("2f2b27", "24211e", "171513")      # dark tarred bands
IRON_T = ("3e4245", "2e3235", "1d2022")     # dark forged iron hanging ring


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


def lerp3(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def norm3(v):
    ln = math.sqrt(dot(v, v))
    return tuple(c / ln for c in v) if ln > 1e-9 else (0.0, 1.0, 0.0)


def write_png(path, width, height, rgb_rows):
    """Pure-Python RGB PNG writer (zero external imaging dependencies)."""
    def chunk(tag, data):
        crc = zlib.crc32(tag + data) & 0xFFFFFFFF
        return struct.pack("!I", len(data)) + tag + data + struct.pack("!I", crc)

    raw = b"".join(b"\x00" + row for row in rgb_rows)
    ihdr = struct.pack("!IIBBBBB", width, height, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b"")
    Path(path).write_bytes(png)


def make_deck_texture(out_png):
    """1024x1024 transverse-plank albedo: 0.45-0.60 m planks across X, thin dark joints, wood grain, nail heads, two paler new planks."""
    W = H = 1024
    rng = random.Random(4211)
    # Partition 12.0 m (V=0..1) into varied 0.45..0.60 m planks summing exactly to 12.0 m.
    widths = []
    acc = 0.0
    while acc < LENGTH_M - 0.62:
        w = rng.uniform(0.46, 0.58)
        widths.append(w)
        acc += w
    rem = LENGTH_M - acc
    if rem > 0.62:
        widths.append(rem * 0.5)
        widths.append(rem * 0.5)
    else:
        widths.append(rem)

    # Exact integer pixel boundaries along Y (length Z).
    cuts = [0]
    pos = 0.0
    for w in widths:
        pos += w
        cuts.append(int(round(pos / LENGTH_M * H)))
    cuts[-1] = H

    # Two newer, noticeably paler planks (non-adjacent).
    new_planks = {4, min(len(widths) - 5, 16)}
    plank_meta = []
    for i in range(len(widths)):
        if i in new_planks:
            r0, g0, b0 = rng.uniform(216, 224), rng.uniform(206, 214), rng.uniform(182, 191)
        else:
            shade = rng.uniform(-16, 14)
            r0 = 186 + shade + rng.uniform(-4, 4)
            g0 = 175 + shade + rng.uniform(-3, 3)
            b0 = 152 + shade + rng.uniform(-4, 4)
        phase = rng.uniform(0.0, 50.0)
        freq = rng.uniform(0.09, 0.16)
        # Nail X positions over the two round beams (x = +-5.10) plus one mid-line row.
        nail_xs = [
            int(round((HX - BEAM_X) / WIDTH_M * W)),
            int(round(W * 0.5)),
            int(round((HX + BEAM_X) / WIDTH_M * W)),
        ]
        # Staggered vertical seam split near center on every third plank so it reads like real decking.
        butt_x = int(rng.uniform(0.28, 0.72) * W) if i % 3 == 1 else -1
        plank_meta.append((r0, g0, b0, phase, freq, nail_xs, butt_x, i in new_planks))

    rows = []
    plank_idx = 0
    for y in range(H):
        while plank_idx + 1 < len(cuts) and y >= cuts[plank_idx + 1]:
            plank_idx += 1
        y0, y1 = cuts[plank_idx], cuts[plank_idx + 1]
        r0, g0, b0, phase, freq, nail_xs, butt_x, is_new = plank_meta[plank_idx]
        dy_edge = min(y - y0, y1 - 1 - y)
        is_joint = dy_edge <= 1
        is_bevel = dy_edge == 2
        row = bytearray(W * 3)
        gy_wave = math.sin((y - y0) * 0.42 + phase) * 5.0 + math.sin((y - y0) * 1.15 + phase * 0.7) * 2.5
        mid_y = (y0 + y1) // 2
        near_nail_y = abs(y - (y0 + 7)) <= 2 or abs(y - (y1 - 8)) <= 2
        for x in range(W):
            if is_joint or (butt_x >= 0 and abs(x - butt_x) <= 1):
                cr, cg, cb = 62, 56, 48
            else:
                # Subtle horizontal wood grain running across the rolling direction.
                g1 = math.sin(x * freq * 0.08 + gy_wave * 0.25 + phase) * 4.5
                g2 = math.sin(x * 0.025 + y * 0.09 + phase) * 3.0
                # Gentle centre wear darker tint from rolling balls (less on the two newer planks).
                u_mid = abs(x / float(W) - 0.5) * 2.0
                wear = 0.0 if is_new else -9.0 * max(0.0, 1.0 - u_mid * 1.35)
                edge_darken = -16.0 if is_bevel else 0.0
                # Tiny dark iron nail heads over the beams and mid-line.
                nail = False
                if near_nail_y:
                    for nx in nail_xs:
                        if abs(x - nx) <= 2:
                            nail = True
                            break
                if butt_x >= 0 and abs(y - mid_y) <= 1 and (abs(x - (butt_x - 8)) <= 2 or abs(x - (butt_x + 8)) <= 2):
                    nail = True
                if nail:
                    cr, cg, cb = 48, 46, 44
                else:
                    cr = r0 + g1 + g2 + wear + edge_darken
                    cg = g0 + g1 * 0.92 + g2 * 0.9 + wear + edge_darken
                    cb = b0 + g1 * 0.80 + g2 * 0.82 + wear * 0.95 + edge_darken
            off = x * 3
            row[off] = max(0, min(255, int(cr)))
            row[off + 1] = max(0, min(255, int(cg)))
            row[off + 2] = max(0, min(255, int(cb)))
        rows.append(bytes(row))
    write_png(out_png, W, H, rows)
    return len(widths)


class Surface:
    def __init__(self, name, seed, colored=True):
        self.name = name
        self.colored = colored
        self.rng = random.Random(seed)
        self.verts, self.tris, self.colors = [], [], []

    def add(self, verts, faces, tone=BEAM_T, mottle=0.05):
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
                c = cross(sub(ring[k], ring[0]), sub(ring[k + 1], ring[0]))
                n = add3(n, c)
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
            c = mixf(base, hexf("201e1c") if t < 0 else hexf("e6dfd0"), abs(t))
            for k in range(1, len(idx) - 1):
                self.tris.append((idx[0], idx[k], idx[k + 1]))
                self.colors.append(c)

    def box(self, lo, hi, tone=BEAM_T, mottle=0.05, skip=()):
        xs, ys, zs = (lo[0], hi[0]), (lo[1], hi[1]), (lo[2], hi[2])
        pts = [(xs[i], ys[j], zs[k]) for i in (0, 1) for j in (0, 1) for k in (0, 1)]
        faces = {
            "-x": (0, 1, 3, 2), "+x": (4, 5, 7, 6),
            "-y": (0, 1, 5, 4), "+y": (2, 3, 7, 6),
            "-z": (0, 2, 6, 4), "+z": (1, 3, 7, 5),
        }
        self.add(pts, [f for name, f in faces.items() if name not in skip], tone, mottle)

    def rod(self, a, b, r, tone, sides=8, r_end=None, mottle=0.05):
        r1 = r if r_end is None else r_end
        d = norm3(sub(b, a))
        up = (0.0, 1.0, 0.0) if abs(d[1]) < 0.9 else (1.0, 0.0, 0.0)
        u = norm3(cross(d, up))
        v = cross(d, u)
        ring0 = [add3(scale3(u, math.cos(2.0 * math.pi * k / sides) * r), scale3(v, math.sin(2.0 * math.pi * k / sides) * r)) for k in range(sides)]
        ring1 = [add3(scale3(u, math.cos(2.0 * math.pi * k / sides) * r1), scale3(v, math.sin(2.0 * math.pi * k / sides) * r1)) for k in range(sides)]
        pts = [add3(a, q) for q in ring0] + [add3(b, q) for q in ring1]
        faces = [tuple(range(sides)), tuple(range(sides, 2 * sides))]
        faces += [(i, (i + 1) % sides, sides + (i + 1) % sides, sides + i) for i in range(sides)]
        self.add(pts, faces, tone, mottle)

    def twisted_rope(self, a, b, r, sides=6, segs=8, turns=3.2):
        """Undyed warm hemp rope with subtle helical 3-strand ripple and alternating strand tone."""
        for s in range(segs):
            t0 = s / float(segs)
            t1 = (s + 1) / float(segs)
            p0 = lerp3(a, b, t0)
            p1 = lerp3(a, b, t1)
            tone = HEMP_A if s % 2 == 0 else HEMP_B
            rm = r * (1.0 + 0.09 * math.sin(2.0 * math.pi * turns * t0))
            rm2 = r * (1.0 + 0.09 * math.sin(2.0 * math.pi * turns * t1))
            self.rod(p0, p1, rm, tone, sides=sides, r_end=rm2, mottle=0.05)

    def ballast_bag(self, center, rx, ry, rz):
        """Slumped raw-linen canvas sack with a crisp vertical stitched seam band."""
        segs = 8
        rings = [(-1.00, 0.28), (-0.65, 0.88), (-0.15, 1.04), (0.45, 0.90), (0.85, 0.48), (1.00, 0.16)]
        pts = []
        for yf, rf in rings:
            for k in range(segs):
                ang = 2.0 * math.pi * k / segs
                bulge = 1.0 + 0.05 * math.sin(ang * 2.0 + yf * 2.0)
                pts.append((center[0] + math.cos(ang) * rx * rf * bulge, center[1] + yf * ry, center[2] + math.sin(ang) * rz * rf * bulge))
        faces = [tuple(range(segs)), tuple(range((len(rings) - 1) * segs, len(rings) * segs))]
        for r_i in range(len(rings) - 1):
            base0 = r_i * segs
            base1 = (r_i + 1) * segs
            for k in range(segs):
                kn = (k + 1) % segs
                faces.append((base0 + k, base0 + kn, base1 + kn, base1 + k))
        self.add(pts, faces, BAG_T, mottle=0.06)
        # Raised stitched seam ridge wrapping around the sack in the x-y plane.
        for r_i in range(len(rings) - 1):
            for k in (0, 4):
                p0 = pts[r_i * segs + k]
                p1 = pts[(r_i + 1) * segs + k]
                self.rod(p0, p1, 0.045, SEAM_T, sides=4, mottle=0.03)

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


def make_matte_material(name):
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


def make_deck_material(tex_path):
    mat = bpy.data.materials.new("raft_deck")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 0.90
    bsdf.inputs["Metallic"].default_value = 0.0
    tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
    img = bpy.data.images.load(str(tex_path))
    img.pack()
    tex.image = img
    mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def build_deck_mesh(root, tex_path):
    """Flat closed transverse-planked deck top at exact y = 0.0 (2 tris top + underside/end caps)."""
    x0, x1 = -HX + FASCIA_W, HX - FASCIA_W
    z0, z1 = -HZ, HZ
    y_bot, y_top = -DECK_THICK, 0.0
    # Top face (+Y) uses exact UV 0..1 across x0..x1 (width) and z0..z1 (length).
    verts = [
        xyz((x0, y_top, z0)), xyz((x1, y_top, z0)), xyz((x1, y_top, z1)), xyz((x0, y_top, z1)),
        xyz((x0, y_bot, z0)), xyz((x1, y_bot, z0)), xyz((x1, y_bot, z1)), xyz((x0, y_bot, z1)),
    ]
    faces = [
        (0, 3, 2, 1),  # +Y flat top (facing up)
        (4, 5, 6, 7),  # -Y underside
        (0, 1, 5, 4),  # -Z end face
        (2, 3, 7, 6),  # +Z end face
    ]
    mesh = bpy.data.meshes.new("quay_raft_deck")
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    uv_layer = mesh.uv_layers.new(name="UVMap")
    top_uvs = [(0.0, 0.0), (0.0, 1.0), (1.0, 1.0), (1.0, 0.0)]
    for poly in mesh.polygons:
        poly.use_smooth = False
        if poly.index == 0:
            for k, li in enumerate(poly.loop_indices):
                uv_layer.data[li].uv = top_uvs[k]
        else:
            for li in poly.loop_indices:
                uv_layer.data[li].uv = (0.02, 0.02)
    mesh.materials.append(make_deck_material(tex_path))
    obj = bpy.data.objects.new("quay_raft_deck", mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = root
    return obj


def build_raft(base, torn, col):
    # Single simple box collider: exact 14 m wide x 12 m long, flat top at y = 0.0.
    col.box((-HX, -0.80, -HZ), (HX, 0.0, HZ))

    # Flush lighter long outer fascia edges so the deck edge stands out against cloud sea and rock.
    base.box((-HX, -0.44, -HZ), (-HX + FASCIA_W, 0.0, HZ), FASCIA_T, mottle=0.04)
    base.box((HX - FASCIA_W, -0.44, -HZ), (HX, 0.0, HZ), FASCIA_T, mottle=0.04)

    # Two long round beams underneath (bleached grey-brown wood with darker ends, exact z = -6.0..+6.0).
    for sx in (-1.0, 1.0):
        bx = sx * BEAM_X
        base.rod((bx, BEAM_Y, -HZ), (bx, BEAM_Y, -4.6), BEAM_R, BEAM_END_T, sides=10)
        base.rod((bx, BEAM_Y, -4.6), (bx, BEAM_Y, 4.6), BEAM_R, BEAM_T, sides=10)
        base.rod((bx, BEAM_Y, 4.6), (bx, BEAM_Y, HZ), BEAM_R, BEAM_END_T, sides=10)
        for bz in (-4.8, 4.8):
            base.rod((bx, BEAM_Y, bz - 0.14), (bx, BEAM_Y, bz + 0.14), BEAM_R + 0.045, TAR_T, sides=8)

    # Four interior cross-bearers (strictly inside +-6.0 so repeated rafts never double a seam beam).
    for cz in CROSS_ZS:
        base.box((-HX + 0.20, -0.46, cz - 0.22), (HX - 0.20, -DECK_THICK + 0.02, cz + 0.22), BEAM_T, mottle=0.05)

    # Four 1.5x thick twisted warm-hemp suspension ropes with dark tarred bands up to dark iron ring.
    knot_top = (0.0, RING_Y - RING_R - 0.04, 0.0)
    corners = [(-6.55, -0.04, -4.85), (6.55, -0.04, -4.85), (-6.55, -0.04, 4.85), (6.55, -0.04, 4.85)]
    for cx, cy, cz in corners:
        base.box((cx - 0.22, -0.44, cz - 0.24), (cx + 0.22, 0.04, cz + 0.24), TAR_T, mottle=0.04)
        base.twisted_rope((cx, cy, cz), knot_top, ROPE_R, sides=6, segs=6, turns=2.5)
        for bt in (0.09, 0.35, 0.61, 0.87):
            p0 = lerp3((cx, cy, cz), knot_top, max(0.0, bt - 0.018))
            p1 = lerp3((cx, cy, cz), knot_top, min(1.0, bt + 0.018))
            base.rod(p0, p1, ROPE_R + 0.032, TAR_T, sides=6)

    # Heavy tarred knot collar + dark forged iron hanging ring.
    base.rod((0.0, RING_Y - RING_R - 0.44, 0.0), (0.0, RING_Y - RING_R + 0.06, 0.0), 0.30, TAR_T, sides=8)
    segs = 12
    ring_pts = [(math.cos(2.0 * math.pi * k / segs) * RING_R, RING_Y + math.sin(2.0 * math.pi * k / segs) * RING_R, 0.0) for k in range(segs)]
    for k in range(segs):
        base.rod(ring_pts[k], ring_pts[(k + 1) % segs], RING_TUBE, IRON_T, sides=6)

    # Two raw-linen canvas ballast bags underneath with stitched seams and warm hemp rope cradles.
    for bx, bz in ((-2.2, -2.0), (2.2, 2.0)):
        by = -1.62
        base.ballast_bag((bx, by, bz), 1.35, 0.88, 1.48)
        base.rod((bx, by + 0.72, bz), (bx, by + 0.96, bz), 0.25, TAR_T, sides=6)
        anchor_z = -1.4 if bz < 0 else 1.4
        for sx in (-0.82, 0.82):
            for sz in (-0.85, 0.85):
                anchor_x = max(-HX + 0.5, min(HX - 0.5, bx + sx * 1.45))
                base.rod((bx + sx * 0.78, by - 0.25, bz + sz * 0.65), (bx + sx * 0.92, by + 0.48, bz + sz * 0.65), 0.075, HEMP_A, sides=5)
                base.rod((bx + sx * 0.92, by + 0.48, bz + sz * 0.65), (anchor_x, -0.34, anchor_z), 0.075, HEMP_B, sides=5)
        base.rod((bx - 0.75, by - 0.72, bz - 0.55), (bx + 0.75, by - 0.72, bz - 0.55), 0.07, TAR_T, sides=5)
        base.rod((bx - 0.75, by - 0.72, bz + 0.55), (bx + 0.75, by - 0.72, bz + 0.55), 0.07, TAR_T, sides=5)

    # Optional torn loose corner rope node (shown only on the loose edge raft).
    torn_pts = [
        (6.55, -0.20, -5.20),
        (6.88, -1.15, -5.36),
        (7.10, -2.30, -5.45),
        (6.95, -3.55, -5.32),
        (6.72, -4.65, -5.18),
        (6.58, -5.35, -5.10),
    ]
    torn.box((6.38, -0.44, -5.38), (6.72, -0.04, -5.02), TAR_T, mottle=0.04)
    for k in range(len(torn_pts) - 1):
        tone = HEMP_A if k % 2 == 0 else HEMP_B
        r0 = 0.145 if k < 3 else 0.130
        r1 = 0.130 if k < 3 else 0.115
        torn.rod(torn_pts[k], torn_pts[k + 1], r0, tone, sides=6, r_end=r1)
    torn.rod(lerp3(torn_pts[0], torn_pts[1], 0.15), lerp3(torn_pts[0], torn_pts[1], 0.45), 0.175, TAR_T, sides=6)
    torn.rod(lerp3(torn_pts[-2], torn_pts[-1], 0.55), torn_pts[-1], 0.15, TAR_T, sides=6)
    tail_top = torn_pts[-1]
    for dx, dy, dz in ((-0.20, -0.82, 0.12), (0.09, -0.96, -0.09), (0.24, -0.66, 0.16)):
        torn.rod(tail_top, add3(tail_top, (dx, dy, dz)), 0.056, HEMP_A, sides=5, r_end=0.022)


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


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", default=str(MODELS))
    args = parser.parse_args(argv)
    out = Path(args.out_dir)
    out.mkdir(parents=True, exist_ok=True)

    tex_path = Path("/tmp/quay_raft_deck.png")
    n_planks = make_deck_texture(tex_path)

    base = Surface("quay_raft", 3101)
    torn = Surface("quay_raft_torn_rope", 3102)
    col = Surface("quay_raft-col", 3101, colored=False)
    build_raft(base, torn, col)

    visual_tris = len(base.tris) + len(torn.tris) + 8
    assert visual_tris <= MAX_TRIS, ("visual tris", visual_tris, MAX_TRIS)
    assert len(col.tris) == 12, ("simple box collider expected 12 tris", len(col.tris))

    common.reset()
    root = common.empty("quay_raft_root")
    matte = make_matte_material("raft_matte")
    base.finish(root, matte)
    torn.finish(root, matte)
    build_deck_mesh(root, tex_path)
    col.finish(root, None)
    path = out / "quay_raft.glb"
    common.export(root, str(path))
    tex_path.unlink(missing_ok=True)

    m = gltf_metrics(path)
    m["visual_tris"] = visual_tris
    m["base_tris"] = len(base.tris)
    m["torn_tris"] = len(torn.tris)
    m["col_tris"] = len(col.tris)
    m["planks"] = n_planks
    m["sha256"] = hashlib.sha256(path.read_bytes()).hexdigest()
    print("QUAY_RAFT_EXPORT", json.dumps(m, sort_keys=True))


if __name__ == "__main__":
    main()
