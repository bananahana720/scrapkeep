"""Hard-surface mine leftover props replacing strut_tall/strut_bent/shell_crescent/shell_saddle in the Pit and Sinkhole.

Each asset exports near (lod0), mid (lod1), and far (lod2) GLBs with 1 draw, vertex color 0, and base seated at y = 0.
Uses runtime slot names (`steel` or `enamel`) so DigScenery batches them via existing PBR material slots.

Run:
  nice -n 10 blender --background --threads 2 --python-exit-code 1 --python \
    sketches/core-loop/tools/blender/park/mine_leftovers.py -- [--out DIR] [--only ID[,ID]]
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import random
import struct
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import common

SKETCH = HERE.parents[2]
OUT_DEFAULT = SKETCH / "assets/models/dig_mechanical"

HEX = {
    "timber": "78593d",
    "timber_dk": "523c2a",
    "timber_end": "9c7c57",
    "iron": "2f2b28",
    "iron_hi": "47423d",
    "rust": "74432f",
    "oxide": "8d4a36",
    "steel": "5e5a54",
    "cable": "34312e",
    "yellow": "c48c36",
}


def col(name):
    return common.srgb(HEX[name])


class Soup:
    def __init__(self):
        self.verts = []
        self.faces = []

    def add_vert(self, p):
        self.verts.append(Vector(p))
        return len(self.verts) - 1

    def face(self, idxs, color, smooth=False):
        if len(idxs) >= 3:
            self.faces.append((tuple(idxs), color, smooth))

    def box(self, size, center=(0, 0, 0), rot=(0, 0, 0), color=None, end_color=None):
        hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
        m = Matrix.Translation(Vector(center)) @ Euler(rot, "YXZ").to_matrix().to_4x4()
        pts = [m @ Vector((sx * hx, sy * hy, sz * hz))
               for sx, sy, sz in ((-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1),
                                  (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1))]
        v = [self.add_vert(p) for p in pts]
        c = color or col("steel")
        ec = end_color or c
        quads = [
            ((v[0], v[3], v[2], v[1]), ec),  # -Z
            ((v[4], v[5], v[6], v[7]), ec),  # +Z
            ((v[0], v[1], v[5], v[4]), c),   # -Y
            ((v[3], v[7], v[6], v[2]), c),   # +Y
            ((v[0], v[4], v[7], v[3]), c),   # -X
            ((v[1], v[2], v[6], v[5]), c),   # +X
        ]
        for q, qc in quads:
            self.face(q, qc, False)

    def beam(self, a, b, w, h, color, end_color=None):
        va, vb = Vector(a), Vector(b)
        d = vb - va
        ln = d.length
        if ln < 1e-4:
            return
        mid = (va + vb) * 0.5
        z_axis = d / ln
        up = Vector((0, 1, 0)) if abs(z_axis.y) < 0.92 else Vector((1, 0, 0))
        x_axis = up.cross(z_axis).normalized()
        y_axis = z_axis.cross(x_axis).normalized()
        hx, hy, hz = w * 0.5, h * 0.5, ln * 0.5
        corners = [mid + x_axis * (sx * hx) + y_axis * (sy * hy) + z_axis * (sz * hz)
                   for sx, sy, sz in ((-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1),
                                      (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1))]
        v = [self.add_vert(p) for p in corners]
        ec = end_color or color
        for q, qc in (
            ((v[0], v[3], v[2], v[1]), ec),
            ((v[4], v[5], v[6], v[7]), ec),
            ((v[0], v[1], v[5], v[4]), color),
            ((v[3], v[7], v[6], v[2]), color),
            ((v[0], v[4], v[7], v[3]), color),
            ((v[1], v[2], v[6], v[5]), color),
        ):
            self.face(q, qc, False)

    def cyl(self, a, b, r0, r1=None, segs=10, color=None, cap_color=None, caps=True, smooth=True):
        if r1 is None:
            r1 = r0
        va, vb = Vector(a), Vector(b)
        d = vb - va
        ln = d.length
        if ln < 1e-4:
            return
        z_axis = d / ln
        up = Vector((0, 1, 0)) if abs(z_axis.y) < 0.92 else Vector((1, 0, 0))
        x_axis = up.cross(z_axis).normalized()
        y_axis = z_axis.cross(x_axis).normalized()
        c = color or col("steel")
        cc = cap_color or c
        ring0, ring1 = [], []
        for k in range(segs):
            ang = k * math.tau / segs
            dir_r = x_axis * math.cos(ang) + y_axis * math.sin(ang)
            ring0.append(self.add_vert(va + dir_r * r0))
            ring1.append(self.add_vert(vb + dir_r * r1))
        for k in range(segs):
            k1 = (k + 1) % segs
            self.face((ring0[k], ring0[k1], ring1[k1], ring1[k]), c, smooth)
        if caps:
            self.face(tuple(reversed(ring0)), cc, False)
            self.face(tuple(ring1), cc, False)

    def ring_tube(self, center, axis, r_in, r_out, width, segs=14, color=None):
        vc = Vector(center)
        z_axis = Vector(axis).normalized()
        up = Vector((0, 1, 0)) if abs(z_axis.y) < 0.92 else Vector((1, 0, 0))
        x_axis = up.cross(z_axis).normalized()
        y_axis = z_axis.cross(x_axis).normalized()
        hw = width * 0.5
        c = color or col("steel")
        i0, i1, o0, o1 = [], [], [], []
        for k in range(segs):
            ang = k * math.tau / segs
            dr = x_axis * math.cos(ang) + y_axis * math.sin(ang)
            i0.append(self.add_vert(vc - z_axis * hw + dr * r_in))
            i1.append(self.add_vert(vc + z_axis * hw + dr * r_in))
            o0.append(self.add_vert(vc - z_axis * hw + dr * r_out))
            o1.append(self.add_vert(vc + z_axis * hw + dr * r_out))
        for k in range(segs):
            k1 = (k + 1) % segs
            self.face((o0[k], o0[k1], o1[k1], o1[k]), c, True)
            self.face((i1[k], i1[k1], i0[k1], i0[k]), c, True)
            self.face((i0[k], i0[k1], o0[k1], o0[k]), c, False)
            self.face((o1[k], o1[k1], i1[k1], i1[k]), c, False)

    def seat_y0(self):
        if not self.verts:
            return
        min_y = min(v.y for v in self.verts)
        for v in self.verts:
            v.y -= min_y


def build_timber_crib(lod):
    """Cross-stacked square mine timbers left beside a heading for shoring up weak ground."""
    s = Soup()
    rng = random.Random(101)
    layers = 4 if lod == 0 else (3 if lod == 1 else 2)
    beam_len = 2.05
    th = 0.24
    for li in range(layers):
        y = th * 0.5 + li * th
        along_x = (li % 2 == 0)
        xs = (-0.68, 0.0, 0.68) if (lod == 0 and li < 3) else (-0.68, 0.68)
        for off in xs:
            c = col("timber") if (li + int(off * 3)) % 2 == 0 else col("timber_dk")
            jit = rng.uniform(-0.04, 0.04) if lod == 0 else 0.0
            yaw = rng.uniform(-0.04, 0.04) if lod == 0 else 0.0
            if along_x:
                s.box((beam_len, th, th), (jit, y, off), (0, yaw, 0), c, col("timber_end"))
            else:
                s.box((th, th, beam_len), (off, y, jit), (0, yaw, 0), c, col("timber_end"))
    if lod == 0:
        # Loose spare wedge & diagonal pry timber leaning snugly against the stack.
        s.beam((-1.05, 0.08, 0.92), (-0.42, layers * th - 0.05, 0.72), 0.16, 0.12, col("timber_dk"), col("timber_end"))
        s.box((0.46, 0.14, 0.22), (0.85, 0.07, 1.05), (0, 0.42, 0), col("timber"), col("timber_end"))
    s.seat_y0()
    return s, "steel"


def build_drill_steels(lod):
    """Bundle of hexagonal steel drill rods strapped with iron bands, worn cruciform bits on the ends."""
    s = Soup()
    rng = random.Random(202)
    count = 9 if lod == 0 else (6 if lod == 1 else 4)
    segs = 6 if lod < 2 else 5
    # Stacked pyramid resting solidly on two wooden dunnage skids.
    skid_xs = (-0.75, 0.75)
    for sx in skid_xs:
        s.box((0.18, 0.11, 0.68), (sx, 0.055, 0.0), (0, 0, 0), col("timber_dk"), col("timber_end"))
    rows = [(0.155, (-0.18, -0.06, 0.06, 0.18)), (0.255, (-0.12, 0.0, 0.12)), (0.345, (-0.06, 0.06))]
    idx = 0
    for ry, zs in rows:
        for rz in zs:
            if idx >= count:
                break
            ln = 2.65 + (rng.uniform(-0.22, 0.18) if lod == 0 else 0.0)
            r = 0.044
            c = col("steel") if idx % 3 != 0 else col("rust")
            s.cyl((-ln * 0.5, ry, rz), (ln * 0.5, ry, rz), r, r, segs=segs, color=c, cap_color=col("iron_hi"), smooth=False)
            if lod < 2:
                # Forged flared cruciform drill bit at +X end.
                s.box((0.11, 0.12, 0.036), (ln * 0.5 + 0.04, ry, rz), (0, 0, 0), col("iron_hi"))
                s.box((0.11, 0.036, 0.12), (ln * 0.5 + 0.04, ry, rz), (0, 0, 0), col("iron_hi"))
                # Shank collar near -X end.
                s.cyl((-ln * 0.5 + 0.16, ry, rz), (-ln * 0.5 + 0.24, ry, rz), r * 1.38, r * 1.38, segs=segs, color=col("iron"), smooth=False)
            idx += 1
    # Two iron strapping bands binding the bundle together.
    if lod < 2:
        for sx in (-0.52, 0.52):
            s.ring_tube((sx, 0.24, 0.0), (1, 0, 0), 0.19, 0.23, 0.06, segs=10 if lod == 0 else 6, color=col("rust"))
    s.seat_y0()
    return s, "steel"


def build_bent_rail(lod):
    """Salvaged narrow-gauge steel I-rails twisted from a blast and stacked beside the haul road."""
    s = Soup()
    count = 5 if lod == 0 else (3 if lod == 1 else 2)
    # Crossed timber sleepers keeping the bottom rail clear of mud.
    for sx in (-1.05, 1.05):
        s.box((0.22, 0.12, 0.92), (sx, 0.06, 0.0), (0, 0, 0), col("timber_dk"), col("timber_end"))

    def add_i_rail(pts, color):
        segs_n = len(pts) - 1
        for k in range(segs_n):
            a, b = Vector(pts[k]), Vector(pts[k + 1])
            s.beam(a + Vector((0, 0.02, 0)), b + Vector((0, 0.02, 0)), 0.14, 0.035, color)   # foot
            s.beam(a + Vector((0, 0.095, 0)), b + Vector((0, 0.095, 0)), 0.038, 0.11, color) # web
            s.beam(a + Vector((0, 0.16, 0)), b + Vector((0, 0.16, 0)), 0.085, 0.045, col("steel")) # head

    configs = [
        ([(-1.7, 0.12, -0.24), (0.0, 0.12, -0.20), (1.7, 0.14, -0.28)], col("rust")),
        ([(-1.65, 0.12, 0.02), (-0.1, 0.15, 0.10), (1.6, 0.12, 0.00)], col("iron_hi")),
        ([(-1.6, 0.12, 0.26), (0.2, 0.12, 0.22), (1.65, 0.16, 0.34)], col("rust")),
        ([(-1.45, 0.29, -0.10), (0.15, 0.34, 0.05), (1.55, 0.28, 0.24)], col("oxide")),
        ([(-1.2, 0.29, 0.14), (0.0, 0.44, -0.12), (1.35, 0.32, -0.22)], col("iron_hi")),
    ]
    for cfg in configs[:count]:
        pts, c = cfg
        if lod == 2:
            s.beam(pts[0], pts[-1], 0.15, 0.16, c)
        else:
            add_i_rail(pts, c)
    if lod == 0:
        # Loose fishplate splice bar on top of the sleepers.
        s.box((0.46, 0.045, 0.10), (0.65, 0.145, -0.38), (0, 0.22, 0), col("iron"))
    s.seat_y0()
    return s, "steel"


def build_cable_reel(lod):
    """Heavy wooden spool with spoked cheeks and iron hub carrying leftover wire hoist rope."""
    s = Soup()
    r_flange = 0.88
    half_w = 0.46
    segs = 18 if lod == 0 else (12 if lod == 1 else 8)
    # Resting upright with wooden chocks tucked under both sides of the rim.
    for sx in (-1, 1):
        s.box((0.26, 0.18, half_w * 2.0 + 0.12), (sx * 0.44, 0.09, 0.0), (0, 0, 0), col("timber_dk"), col("timber_end"))
    cy = r_flange
    # Two outer timber cheeks with iron rim straps.
    for sz in (-half_w, half_w):
        s.ring_tube((0, cy, sz), (0, 0, 1), 0.15, r_flange, 0.11, segs=segs, color=col("timber"))
        if lod < 2:
            s.ring_tube((0, cy, sz), (0, 0, 1), r_flange - 0.04, r_flange + 0.02, 0.12, segs=segs, color=col("rust"))
            # Four cross-bolt cleats on each cheek.
            for k in range(4):
                ang = k * math.pi * 0.5 + 0.35
                px, py = math.cos(ang) * 0.52, cy + math.sin(ang) * 0.52
                s.box((0.10, 0.10, 0.14), (px, py, sz), (0, 0, ang), col("iron_hi"))
    # Central iron axle hub
    s.cyl((0, cy, -half_w - 0.10), (0, cy, half_w + 0.10), 0.14, 0.14, segs=max(6, segs // 2), color=col("iron"))
    # Wrapped dark wire-rope coil core between the cheeks.
    s.cyl((0, cy, -half_w + 0.05), (0, cy, half_w - 0.05), 0.60, 0.60, segs=segs, color=col("cable"))
    if lod == 0:
        for zi in (-0.28, -0.14, 0.0, 0.14, 0.28):
            s.ring_tube((0, cy, zi), (0, 0, 1), 0.58, 0.65, 0.11, segs=16, color=col("cable"))
        # Short loose tail of wire rope draped over the chock onto the ground.
        s.cyl((0.58, cy - 0.18, 0.22), (0.96, 0.32, 0.34), 0.036, 0.036, segs=6, color=col("cable"))
        s.cyl((0.96, 0.32, 0.34), (1.32, 0.04, 0.48), 0.036, 0.036, segs=6, color=col("cable"))
    s.seat_y0()
    return s, "steel"


def build_ore_bucket(lod):
    """Riveted dented steel kibble bucket with thick rim collar and forged bail handle."""
    s = Soup()
    segs = 16 if lod == 0 else (10 if lod == 1 else 7)
    r_bot, r_top, h = 0.50, 0.66, 1.32
    # Heavy flat base ring + tapered riveted shell wall (slight dent modeled directly in LOD0!).
    ring_b, ring_m, ring_t = [], [], []
    ring_bi, ring_ti = [], []
    for k in range(segs):
        ang = k * math.tau / segs
        dent = -0.09 if (lod == 0 and k in (2, 3)) else (-0.04 if (lod == 0 and k == 4) else 0.0)
        ca, sa = math.cos(ang), math.sin(ang)
        ring_b.append(s.add_vert((ca * r_bot, 0.0, sa * r_bot)))
        ring_m.append(s.add_vert((ca * (0.5 * (r_bot + r_top) + dent), h * 0.52, sa * (0.5 * (r_bot + r_top) + dent))))
        ring_t.append(s.add_vert((ca * (r_top + dent * 0.65), h, sa * (r_top + dent * 0.65))))
        if lod < 2:
            ring_bi.append(s.add_vert((ca * (r_bot - 0.06), 0.08, sa * (r_bot - 0.06))))
            ring_ti.append(s.add_vert((ca * (r_top - 0.06 + dent * 0.65), h, sa * (r_top - 0.06 + dent * 0.65))))
    for k in range(segs):
        k1 = (k + 1) % segs
        s.face((ring_b[k], ring_b[k1], ring_m[k1], ring_m[k]), col("rust") if k % 4 == 0 else col("iron_hi"), True)
        s.face((ring_m[k], ring_m[k1], ring_t[k1], ring_t[k]), col("iron_hi"), True)
        if lod < 2:
            s.face((ring_ti[k], ring_ti[k1], ring_bi[k1], ring_bi[k]), col("iron"), True)
            s.face((ring_t[k], ring_t[k1], ring_ti[k1], ring_ti[k]), col("steel"), False)
    s.face(tuple(reversed(ring_b)), col("iron"), False)
    if lod < 2:
        s.face(tuple(ring_bi), col("iron"), False)
        # Reinforcing riveted waist band + lip collar.
        s.ring_tube((0, h - 0.05, 0), (0, 1, 0), r_top - 0.02, r_top + 0.05, 0.11, segs=segs, color=col("rust"))
        s.ring_tube((0, h * 0.45, 0), (0, 1, 0), 0.56, 0.63, 0.10, segs=segs, color=col("iron"))
        # Side trunnion lugs + forged bail handle resting tilted over the rim.
        for sx in (-1, 1):
            s.box((0.14, 0.18, 0.16), (sx * (r_top + 0.04), h - 0.24, 0.0), (0, 0, 0), col("iron"))
        n_arc = 7 if lod == 0 else 4
        pts = [Vector((math.cos(t * math.pi) * (r_top + 0.06), h - 0.24 + math.sin(t * math.pi) * 0.72, math.sin(t * math.pi) * 0.58))
               for t in (i / n_arc for i in range(n_arc + 1))]
        for i in range(n_arc):
            s.cyl(pts[i], pts[i + 1], 0.042, 0.042, segs=6, color=col("steel"))
    s.seat_y0()
    return s, "steel"


def build_shovel_dipper(lod):
    """Cast-steel power shovel bucket with hinged rear door and four worn digging teeth."""
    s = Soup()
    w, h, d = 1.92, 1.56, 1.72
    t = 0.12
    # Bottom floor, left/right side cheeks, sloped front lip, hinged rear door.
    s.box((w, t, d), (0, t * 0.5, 0), (0, 0, 0), col("iron_hi"))
    s.box((t, h, d), (-w * 0.5 + t * 0.5, h * 0.5, 0), (0, 0, 0), col("yellow") if lod < 2 else col("rust"))
    s.box((t, h, d), (w * 0.5 - t * 0.5, h * 0.5, 0), (0, 0, 0), col("yellow") if lod < 2 else col("rust"))
    # Top rear collar arch
    s.box((w, t * 1.4, d * 0.42), (0, h - t * 0.7, -d * 0.29), (0, 0, 0), col("iron"))
    # Slightly ajar rear dump door
    s.box((w - t * 1.2, h - t * 1.2, t * 1.1), (0, h * 0.48, -d * 0.5 - 0.10), (-0.14, 0, 0), col("rust"))
    # Heavy forged cutting lip bar across the open front (+Z)
    s.box((w + 0.08, 0.17, 0.26), (0, 0.09, d * 0.5 + 0.05), (0, 0, 0), col("steel"))
    # Four worn cast-steel digging teeth projecting forward from the cutting lip.
    for tx in (-0.69, -0.23, 0.23, 0.69):
        if lod == 2:
            s.box((0.18, 0.14, 0.48), (tx, 0.09, d * 0.5 + 0.34), (0, 0, 0), col("steel"))
        else:
            s.box((0.20, 0.18, 0.24), (tx, 0.10, d * 0.5 + 0.24), (0, 0, 0), col("iron"))
            # Tapered chisel tip
            b0 = [s.add_vert((tx - 0.09, 0.02, d * 0.5 + 0.34)), s.add_vert((tx + 0.09, 0.02, d * 0.5 + 0.34)),
                  s.add_vert((tx + 0.09, 0.18, d * 0.5 + 0.34)), s.add_vert((tx - 0.09, 0.18, d * 0.5 + 0.34))]
            t0 = [s.add_vert((tx - 0.055, 0.05, d * 0.5 + 0.72)), s.add_vert((tx + 0.055, 0.05, d * 0.5 + 0.72)),
                  s.add_vert((tx + 0.055, 0.11, d * 0.5 + 0.72)), s.add_vert((tx - 0.055, 0.11, d * 0.5 + 0.72))]
            for k in range(4):
                k1 = (k + 1) % 4
                s.face((b0[k], b0[k1], t0[k1], t0[k]), col("steel"), False)
            s.face(tuple(t0), col("steel"), False)
    if lod < 2:
        # Rear dipper-stick bail ears and heavy pin.
        for sx in (-0.42, 0.42):
            s.box((0.14, 0.56, 0.46), (sx, h + 0.16, -d * 0.32), (0, 0, 0), col("iron_hi"))
        s.cyl((-0.58, h + 0.22, -d * 0.32), (0.58, h + 0.22, -d * 0.32), 0.10, 0.10, segs=8, color=col("steel"))
        # Side corner wear ribs.
        for sx in (-1, 1):
            s.box((0.18, 0.22, d * 0.75), (sx * (w * 0.5 + 0.02), h * 0.55, 0.08), (0, 0, 0), col("rust"))
    s.seat_y0()
    return s, "steel"


RECIPES = {
    "ml_timber_crib": build_timber_crib,
    "ml_drill_steels": build_drill_steels,
    "ml_bent_rail": build_bent_rail,
    "ml_cable_reel": build_cable_reel,
    "ml_ore_bucket": build_ore_bucket,
    "ml_shovel_dipper": build_shovel_dipper,
}


def export_soup(name, soup, mat_name, out_dir):
    common.reset()
    root = common.empty(name + "_root")
    mesh = bpy.data.meshes.new(name)
    # Godot (x, y, z) -> Blender (x, -z, y)
    mesh.from_pydata([(v.x, -v.z, v.y) for v in soup.verts], [], [f for f, _, _ in soup.faces])
    mesh.update()
    ca = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR", domain="CORNER")
    for poly, (_, rgb, sm) in zip(mesh.polygons, soup.faces):
        poly.use_smooth = sm
        for li in poly.loop_indices:
            ca.data[li].color = (rgb[0], rgb[1], rgb[2], 1.0)
    mesh.color_attributes.active_color = ca
    mat = bpy.data.materials.get(mat_name) or bpy.data.materials.new(mat_name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Roughness"].default_value = 0.72
        bsdf.inputs["Metallic"].default_value = 0.55
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = root
    path = Path(out_dir) / f"{name}.glb"
    common.export(root, str(path))
    data = path.read_bytes()
    doc = json.loads(data[20:20 + struct.unpack_from("<I", data, 12)[0]])
    prim = doc["meshes"][0]["primitives"][0]
    n_tris = doc["accessors"][prim["indices"]]["count"] // 3
    n_verts = doc["accessors"][prim["attributes"]["POSITION"]]["count"]
    print("MINE_LEFTOVER", json.dumps({"file": path.name, "tris": n_tris, "verts": n_verts, "bytes": len(data)}))


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=str(OUT_DEFAULT))
    ap.add_argument("--only", default="")
    args = ap.parse_args(argv)
    ids = [x for x in args.only.split(",") if x] or list(RECIPES)
    Path(args.out).mkdir(parents=True, exist_ok=True)
    for rid in ids:
        fn = RECIPES[rid]
        for lod, suffix in ((0, ""), (1, "_lod1"), (2, "_lod2")):
            soup, mat_name = fn(lod)
            export_soup(rid + suffix, soup, mat_name, args.out)


if __name__ == "__main__":
    main()
