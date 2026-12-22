"""World 2 Sinkhole piece #7: sink_caisson_plate.glb, _dented.glb, _torn.glb.

6.0 m arc wide x 5.0 m tall riveted iron skin plate curved to radius 14.0 m of the drowned shaft.
  - Whole  : raised bolted perimeter flanges, 4 horizontal stiffening ribs, yellow lift boss.
  - Dented : crisp 0.65 m deep concave hollow with raised bright-metal scuffed rim so light catches
             one side and casts clear shadow across the bowl.
  - Torn   : peeled jagged top/right flap, ribs bent outward along the curl, bright torn-steel edge
             strip, and crooked popped rivets along the perimeter flange.

Origin: plate center on arc (0, 0, 0) for whole & dented; ground (0, 0, 0) for torn dropped plate.
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gbeam, hn, g  # noqa: E402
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
    dist = math.hypot(du * 1.15, dv * 1.05)
    # Steep concave bowl with subtle raised impact lip at dist ~ 0.65..0.85
    bowl = -dent * max(0.0, 1.0 - dist * 1.28) ** 1.65
    lip = dent * 0.14 * math.exp(-((dist - 0.78) / 0.14) ** 2)
    return bowl + lip


def _peel_offset(u, v, torn):
    if not torn:
        return 0.0
    # Dramatic outward curl starting past u=0.38, v=0.22
    tu = max(0.0, u - 0.38) / 0.62
    tv = max(0.0, v - 0.22) / 0.78
    return 1.85 * (tu ** 1.55) * (tv ** 1.35)


def _build_curved_skin(part, slot, dent=0.0, torn=False):
    nx = 14
    ny = 10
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
                y_mod -= (0.28 + 0.72 * hn(ix, 3, 17)) * (0.4 + 0.6 * u)
            row_o.append(part.bm.verts.new(Vector(g(*_arc_xyz(ang, y_mod, thick * 0.5 + d + peel)))))
            row_i.append(part.bm.verts.new(Vector(g(*_arc_xyz(ang, y_mod, -thick * 0.5 + d + peel)))))
        vs_out.append(row_o)
        vs_in.append(row_i)

    for iy in range(ny):
        for ix in range(nx):
            u = (ix + 0.5) / nx
            v = (iy + 0.5) / ny
            d = _dent_offset(u, v, dent)
            col = w2.C_IRON
            if dent > 0.0:
                if d < -dent * 0.35:
                    col = w2.C_SCORCH
                elif d > dent * 0.04:
                    col = w2.C_IRON_LT
            elif torn:
                col = w2.C_IRON_DK if (u > 0.45 and v > 0.35) else w2.C_IRON
            f_o = part.bm.faces.new((vs_out[iy][ix], vs_out[iy][ix + 1], vs_out[iy + 1][ix + 1], vs_out[iy + 1][ix]))
            f_i = part.bm.faces.new((vs_in[iy][ix + 1], vs_in[iy][ix], vs_in[iy + 1][ix], vs_in[iy + 1][ix + 1]))
            part.paint([f_o, f_i], slot, col)

    # Perimeter edge caps — bright fresh torn steel along ripped top/right edges!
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


def _add_flanges_and_ribs(part, dent=0.0, y_shift=0.0):
    for ry in (-2.25, -0.75, 0.75, 2.25):
        v = (ry + HEIGHT * 0.5) / HEIGHT
        segs = 10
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
    cbox(part, "steel", (0.76, 0.76, 0.28), (0.0, y_shift, 0.16 - dent * 0.92), w2.C_SAFETY_YELLOW, ch=0.025)


def build_whole():
    w2.setup_w2_slots()
    root = common.empty("SinkCaissonPlate")
    steel = Part("PlateSteel")
    _build_curved_skin(steel, "steel", dent=0.0, torn=False)
    _add_flanges_and_ribs(steel, dent=0.0, y_shift=0.0)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=-1.2)
    w2.export_w2_camp(root, "sink_caisson_plate", max_tris=2000, max_draws=1)


def build_dented():
    w2.setup_w2_slots()
    root = common.empty("SinkCaissonPlateDented")
    steel = Part("PlateSteel")
    _build_curved_skin(steel, "steel", dent=0.68, torn=False)
    _add_flanges_and_ribs(steel, dent=0.68, y_shift=0.0)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=-1.2)
    w2.export_w2_camp(root, "sink_caisson_plate_dented", max_tris=2000, max_draws=1)


def build_torn():
    w2.setup_w2_slots()
    root = common.empty("SinkCaissonPlateTorn")
    steel = Part("PlateSteel")
    _build_curved_skin(steel, "steel", dent=0.25, torn=True)
    # Ribs BENT OUTWARD along the peel curl!
    for ry in (0.35, 1.85, 3.35):
        v = ry / HEIGHT
        segs = 10
        for i in range(segs):
            u0 = i / segs
            u1 = (i + 1) / segs
            # Break off the top rib past u=0.80
            if ry > 3.0 and u1 > 0.82:
                continue
            a0 = -HALF_ANG + (2.0 * HALF_ANG) * u0
            a1 = -HALF_ANG + (2.0 * HALF_ANG) * u1
            p0 = _arc_xyz(a0, ry, 0.20 + _dent_offset(u0, v, 0.25) + _peel_offset(u0, v, True))
            p1 = _arc_xyz(a1, ry, 0.20 + _dent_offset(u1, v, 0.25) + _peel_offset(u1, v, True))
            gbeam(steel, "steel", p0, p1, 0.22, w2.C_IRON_LT if i > 5 else w2.C_RUST)
    # Popped crooked bright rivets protruding along left flange & ripped curl edge!
    ang_l = -(HALF_ANG - 0.015)
    gbeam(steel, "steel", _arc_xyz(ang_l, 0.15, 0.22), _arc_xyz(ang_l, 4.45, 0.22), 0.24, w2.C_IRON_LT)
    for k, ry in enumerate((0.6, 1.5, 2.4, 3.3, 4.1)):
        px, py, pz = _arc_xyz(ang_l, ry, 0.30)
        w2.hex_bolt(steel, "steel", (px, py, pz), (math.sin(ang_l) + 0.15, (k % 2 - 0.5) * 0.35, math.cos(ang_l)), r=0.10, h=0.22, color=(0.92, 0.90, 0.86))
    # Bright freshly torn jagged steel edge teeth sticking along top/right rip!
    for i in range(6):
        u = 0.25 + i * 0.13
        ang = -HALF_ANG + (2.0 * HALF_ANG) * u
        v_top = 0.92 - (0.04 if i % 2 == 0 else 0.09)
        y_t = HEIGHT * v_top
        off = _dent_offset(u, v_top, 0.25) + _peel_offset(u, v_top, True)
        p0 = _arc_xyz(ang, y_t - 0.25, off)
        p1 = _arc_xyz(ang + 0.01, y_t + 0.32, off + 0.22)
        gbeam(steel, "steel", p0, p1, 0.16, (0.95, 0.93, 0.88))
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=0.6)
    w2.export_w2_camp(root, "sink_caisson_plate_torn", max_tris=2000, max_draws=1)


if __name__ == "__main__":
    build_whole()
    build_dented()
    build_torn()
