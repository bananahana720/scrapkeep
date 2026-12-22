"""World 2 Sinkhole piece #7: sink_caisson_plate.glb, _dented.glb, _torn.glb.

6.0 m arc wide x 5.0 m tall riveted iron skin plate curved to radius 14.0 m of the drowned shaft.
  - Whole  : raised bolted perimeter flanges, 4 horizontal stiffening ribs, yellow lift boss.
  - Dented : smooth 0.68 m deep concave bowl (high-res smooth-shaded grid, soft scorch falloff, NO yellow boss).
  - Torn   : peeled jagged top/right flap, ribs bent outward, bright torn-steel edge, crooked popped rivets, NO yellow boss.

Origin: plate center on arc (0, 0, 0) for whole & dented; ground (0, 0, 0) for torn dropped plate.
"""
import math
import os
import sys

import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gbeam, hn, mix3, g  # noqa: E402
import common  # noqa: E402

RADIUS = 14.0
ARC_W = 6.0
HEIGHT = 5.0
HALF_ANG = (ARC_W * 0.5) / RADIUS


def _arc_xyz(ang, y, r_off=0.0):
    r = RADIUS + r_off
    return (math.sin(ang) * r, y, math.cos(ang) * r - RADIUS)


def _dent_offset(u, v, dent):
    if dent <= 0.0:
        return 0.0
    du = (u - 0.5) * 2.0
    dv = (v - 0.5) * 2.0
    dist = math.hypot(du * 1.12, dv * 1.04)
    bowl = -dent * max(0.0, 1.0 - dist * 1.24) ** 1.85
    lip = dent * 0.16 * math.exp(-((dist - 0.76) / 0.16) ** 2)
    return bowl + lip


def _peel_offset(u, v, torn):
    if not torn:
        return 0.0
    tu = max(0.0, u - 0.36) / 0.64
    tv = max(0.0, v - 0.20) / 0.80
    return 1.90 * (tu ** 1.55) * (tv ** 1.35)


def _soft_scorch_color(u, v, dent, torn):
    if dent > 0.0 and not torn:
        du = (u - 0.5) * 2.0
        dv = (v - 0.5) * 2.0
        dist = math.hypot(du * 1.12, dv * 1.04)
        # Soft smooth radial darkening inside bowl + bright scuffed impact rim
        s = math.exp(-(dist / 0.52) ** 2) * 0.52
        rim = math.exp(-((dist - 0.74) / 0.18) ** 2) * 0.38
        base = mix3(w2.C_IRON, (0.30, 0.28, 0.27), s)
        return mix3(base, (0.86, 0.84, 0.80), rim)
    if torn:
        du = max(0.0, u - 0.40) / 0.60
        dv = max(0.0, v - 0.30) / 0.70
        t = min(1.0, (du * dv) ** 0.7) * 0.35
        edge = max(0.0, 1.0 - min(1.0 - v, 1.0 - u) * 7.5)
        base = mix3(w2.C_IRON, (0.36, 0.33, 0.31), t)
        return mix3(base, (0.90, 0.89, 0.86), edge * 0.55)
    return w2.C_IRON


def _build_curved_skin(part, slot, dent=0.0, torn=False):
    nx = 20
    ny = 14
    thick = 0.24
    vs_out = []
    vs_in = []
    for iy in range(ny + 1):
        v = iy / ny
        y_base = (-HEIGHT * 0.5 + HEIGHT * v) + (HEIGHT * 0.5 if torn else 0.0)
        row_o = []
        row_i = []
        for ix in range(nx + 1):
            u = ix / nx
            ang = -HALF_ANG + (2.0 * HALF_ANG) * u
            d = _dent_offset(u, v, dent)
            peel = _peel_offset(u, v, torn)
            y_mod = y_base
            if torn and iy == ny:
                y_mod -= (0.24 + 0.68 * hn(ix, 3, 17)) * (0.35 + 0.65 * u)
            row_o.append(part.bm.verts.new(Vector(g(*_arc_xyz(ang, y_mod, thick * 0.5 + d + peel)))))
            row_i.append(part.bm.verts.new(Vector(g(*_arc_xyz(ang, y_mod, -thick * 0.5 + d + peel)))))
        vs_out.append(row_o)
        vs_in.append(row_i)

    # Smooth-shade curved outer & inner sheet faces so dent reads as bent steel, not diagonal triangles!
    for iy in range(ny):
        for ix in range(nx):
            u = (ix + 0.5) / nx
            v = (iy + 0.5) / ny
            col = _soft_scorch_color(u, v, dent, torn)
            f_o = part.bm.faces.new((vs_out[iy][ix], vs_out[iy][ix + 1], vs_out[iy + 1][ix + 1], vs_out[iy + 1][ix]))
            f_i = part.bm.faces.new((vs_in[iy][ix + 1], vs_in[iy][ix], vs_in[iy + 1][ix], vs_in[iy + 1][ix + 1]))
            f_o.smooth = True
            f_i.smooth = True
            part.paint([f_o, f_i], slot, col)

    # Flat-shaded perimeter edge caps (bright torn steel along ripped top/right edges)
    for ix in range(nx):
        f_b = part.bm.faces.new((vs_in[0][ix], vs_in[0][ix + 1], vs_out[0][ix + 1], vs_out[0][ix]))
        f_t = part.bm.faces.new((vs_out[ny][ix], vs_out[ny][ix + 1], vs_in[ny][ix + 1], vs_in[ny][ix]))
        part.paint([f_b], slot, w2.C_IRON_DK)
        part.paint([f_t], slot, (0.94, 0.92, 0.88) if torn else w2.C_IRON_LT)
    for iy in range(ny):
        f_l = part.bm.faces.new((vs_out[iy][0], vs_out[iy + 1][0], vs_in[iy + 1][0], vs_in[iy][0]))
        f_r = part.bm.faces.new((vs_in[iy][nx], vs_in[iy + 1][nx], vs_out[iy + 1][nx], vs_out[iy][nx]))
        part.paint([f_l], slot, w2.C_IRON_LT)
        part.paint([f_r], slot, (0.94, 0.92, 0.88) if torn else w2.C_IRON_LT)


def _add_flanges_and_ribs(part, dent=0.0, y_shift=0.0, include_boss=True):
    for ry in (-2.25, -0.75, 0.75, 2.25):
        v = (ry + HEIGHT * 0.5) / HEIGHT
        segs = 14
        for i in range(segs):
            u0 = i / segs
            u1 = (i + 1) / segs
            a0 = -HALF_ANG + (2.0 * HALF_ANG) * u0
            a1 = -HALF_ANG + (2.0 * HALF_ANG) * u1
            d0 = _dent_offset(u0, v, dent)
            d1 = _dent_offset(u1, v, dent)
            p0 = _arc_xyz(a0, ry + y_shift, 0.22 + d0)
            p1 = _arc_xyz(a1, ry + y_shift, 0.22 + d1)
            gbeam(part, "steel", p0, p1, 0.22, w2.C_IRON_LT if abs(ry) > 1.5 else w2.C_RUST)
    for sx in (-1.0, 1.0):
        ang = sx * (HALF_ANG - 0.015)
        gbeam(part, "steel", _arc_xyz(ang, -2.45 + y_shift, 0.22), _arc_xyz(ang, 2.45 + y_shift, 0.22), 0.24, w2.C_IRON_LT)
        for ry in (-1.9, -0.95, 0.0, 0.95, 1.9):
            px, py, pz = _arc_xyz(ang, ry + y_shift, 0.30)
            w2.hex_bolt(part, "steel", (px, py, pz), (math.sin(ang), 0.0, math.cos(ang)), r=0.09, h=0.11, color=w2.C_IRON_LT)
    if include_boss:
        cbox(part, "steel", (0.76, 0.76, 0.28), (0.0, y_shift, 0.16), w2.C_SAFETY_YELLOW, ch=0.025)


def _ensure_positive_volume(bm):
    """Guarantee every closed face island has outward (positive signed volume) winding."""
    bm.faces.ensure_lookup_table()
    visited = set()
    for start in bm.faces:
        if start in visited:
            continue
        stack = [start]
        island = []
        visited.add(start)
        while stack:
            f = stack.pop()
            island.append(f)
            for e in f.edges:
                for nf in e.link_faces:
                    if nf not in visited:
                        visited.add(nf)
                        stack.append(nf)
        vol = 0.0
        for f in island:
            vs = [v.co for v in f.verts]
            for i in range(1, len(vs) - 1):
                vol += vs[0].dot(vs[i].cross(vs[i + 1])) / 6.0
        if vol < 0.0:
            bmesh.ops.reverse_faces(bm, faces=island)


def _export_plate(part, root, name, verdigris_y=-1.2):
    w2.paint_w2_weather(part, verdigris_y=verdigris_y)
    bmesh.ops.recalc_face_normals(part.bm, faces=part.bm.faces[:])
    _ensure_positive_volume(part.bm)
    part.to_object(origin=g(0.0, 0.0, 0.0), parent=root)
    import os
    dst = os.path.join(common.MODELS, "world_two", name + ".glb")
    common.export(root, dst, recalc_closed=False)


def build_whole():
    w2.setup_w2_slots()
    root = common.empty("SinkCaissonPlate")
    steel = Part("PlateSteel")
    _build_curved_skin(steel, "steel", dent=0.0, torn=False)
    _add_flanges_and_ribs(steel, dent=0.0, y_shift=0.0, include_boss=True)
    _export_plate(steel, root, "sink_caisson_plate", verdigris_y=-1.2)


def build_dented():
    w2.setup_w2_slots()
    root = common.empty("SinkCaissonPlateDented")
    steel = Part("PlateSteel")
    _build_curved_skin(steel, "steel", dent=0.68, torn=False)
    _add_flanges_and_ribs(steel, dent=0.68, y_shift=0.0, include_boss=False)
    _export_plate(steel, root, "sink_caisson_plate_dented", verdigris_y=-1.2)


def build_torn():
    w2.setup_w2_slots()
    root = common.empty("SinkCaissonPlateTorn")
    steel = Part("PlateSteel")
    _build_curved_skin(steel, "steel", dent=0.18, torn=True)
    for ry in (0.35, 1.85, 3.35):
        v = ry / HEIGHT
        segs = 14
        for i in range(segs):
            u0 = i / segs
            u1 = (i + 1) / segs
            if ry > 3.0 and u1 > 0.82:
                continue
            a0 = -HALF_ANG + (2.0 * HALF_ANG) * u0
            a1 = -HALF_ANG + (2.0 * HALF_ANG) * u1
            p0 = _arc_xyz(a0, ry, 0.20 + _dent_offset(u0, v, 0.18) + _peel_offset(u0, v, True))
            p1 = _arc_xyz(a1, ry, 0.20 + _dent_offset(u1, v, 0.18) + _peel_offset(u1, v, True))
            gbeam(steel, "steel", p0, p1, 0.22, w2.C_IRON_LT if i > 7 else w2.C_RUST)
    ang_l = -(HALF_ANG - 0.015)
    gbeam(steel, "steel", _arc_xyz(ang_l, 0.15, 0.22), _arc_xyz(ang_l, 4.45, 0.22), 0.24, w2.C_IRON_LT)
    for k, ry in enumerate((0.6, 1.5, 2.4, 3.3, 4.1)):
        px, py, pz = _arc_xyz(ang_l, ry, 0.30)
        w2.hex_bolt(steel, "steel", (px, py, pz), (math.sin(ang_l) + 0.15, (k % 2 - 0.5) * 0.35, math.cos(ang_l)), r=0.10, h=0.22, color=(0.92, 0.90, 0.86))
    for i in range(6):
        u = 0.25 + i * 0.13
        ang = -HALF_ANG + (2.0 * HALF_ANG) * u
        v_top = 0.92 - (0.04 if i % 2 == 0 else 0.09)
        y_t = HEIGHT * v_top
        off = _dent_offset(u, v_top, 0.18) + _peel_offset(u, v_top, True)
        p0 = _arc_xyz(ang, y_t - 0.25, off)
        p1 = _arc_xyz(ang + 0.01, y_t + 0.32, off + 0.22)
        gbeam(steel, "steel", p0, p1, 0.16, (0.95, 0.93, 0.88))
    _export_plate(steel, root, "sink_caisson_plate_torn", verdigris_y=0.6)


if __name__ == "__main__":
    build_whole()
    build_dented()
    build_torn()
