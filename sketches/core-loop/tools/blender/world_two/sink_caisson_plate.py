"""World 2 Sinkhole piece #7: sink_caisson_plate.glb, _dented.glb, _torn.glb.

6.0 m arc wide x 5.0 m tall riveted iron skin plate curved to radius 14.0 m of the drowned shaft.
Raised perimeter rivet flanges, horizontal stiffening ribs, forged lift eyes — reads like it rings!
Origin: plate center on arc (0, 0, 0) for whole & dented; ground (0, 0, 0) for torn dropped plate.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/sink_caisson_plate.py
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
HALF_ANG = (ARC_W * 0.5) / RADIUS  # ~0.2143 rad (~12.28 deg each side)


def _arc_xyz(ang, y, r_off=0.0):
    r = RADIUS + r_off
    return (math.sin(ang) * r, y, math.cos(ang) * r - RADIUS)


def _build_curved_skin(part, slot, dent=0.0, torn=False):
    nx = 10
    ny = 6
    thick = 0.24
    # Build solid closed grid of curved hexahedron cells or single closed shell!
    # Single closed manifold shell: outer verts + inner verts
    vs_out = []
    vs_in = []
    for iy in range(ny + 1):
        y = -HEIGHT * 0.5 + HEIGHT * iy / ny
        if torn:
            y += HEIGHT * 0.5  # lift bottom to y=0.0
        row_o = []
        row_i = []
        for ix in range(nx + 1):
            u = ix / nx
            v = iy / ny
            ang = -HALF_ANG + (2.0 * HALF_ANG) * u
            # Optional dent depression near center
            d = 0.0
            if dent > 0.0:
                du = (u - 0.5) * 2.0
                dv = (v - 0.5) * 2.0
                dist = math.hypot(du, dv)
                d = -dent * max(0.0, 1.0 - dist * 1.15) ** 2
            # Optional jagged peel on torn plate
            peel = 0.0
            y_mod = y
            if torn:
                if u > 0.52 and v > 0.35:
                    peel = (u - 0.52) * 2.4 * (v - 0.25)
                if v == 1.0:
                    y_mod -= 0.45 * hn(ix, 3, 17)
            row_o.append(part.bm.verts.new(Vector(g(*_arc_xyz(ang, y_mod, thick * 0.5 + d + peel)))))
            row_i.append(part.bm.verts.new(Vector(g(*_arc_xyz(ang, y_mod, -thick * 0.5 + d + peel)))))
        vs_out.append(row_o)
        vs_in.append(row_i)

    faces = []
    for iy in range(ny):
        for ix in range(nx):
            faces.append(part.bm.faces.new((vs_out[iy][ix], vs_out[iy][ix + 1], vs_out[iy + 1][ix + 1], vs_out[iy + 1][ix])))
            faces.append(part.bm.faces.new((vs_in[iy][ix + 1], vs_in[iy][ix], vs_in[iy + 1][ix], vs_in[iy + 1][ix + 1])))
    # Perimeter caps sealing all 4 edges closed
    for ix in range(nx):
        faces.append(part.bm.faces.new((vs_in[0][ix], vs_in[0][ix + 1], vs_out[0][ix + 1], vs_out[0][ix])))
        faces.append(part.bm.faces.new((vs_out[ny][ix], vs_out[ny][ix + 1], vs_in[ny][ix + 1], vs_in[ny][ix])))
    for iy in range(ny):
        faces.append(part.bm.faces.new((vs_out[iy][0], vs_out[iy + 1][0], vs_in[iy + 1][0], vs_in[iy][0])))
        faces.append(part.bm.faces.new((vs_in[iy][nx], vs_in[iy + 1][nx], vs_out[iy + 1][nx], vs_out[iy][nx])))
    part.paint(faces, slot, w2.C_IRON_DK if torn else w2.C_IRON)


def _add_flanges_and_ribs(part, dent=0.0, y_shift=0.0):
    # Horizontal curved raised stiffening ribs (lighter iron for ringing contrast!)
    for ry in (-2.25, -0.75, 0.75, 2.25):
        segs = 8
        for i in range(segs):
            a0 = -HALF_ANG + (2.0 * HALF_ANG) * i / segs
            a1 = -HALF_ANG + (2.0 * HALF_ANG) * (i + 1) / segs
            am = (a0 + a1) * 0.5
            d = 0.0
            if dent > 0.0:
                d = -dent * max(0.0, 1.0 - math.hypot(am / HALF_ANG, ry / 2.5) * 1.15) ** 2
            p0 = _arc_xyz(a0, ry + y_shift, 0.22 + d)
            p1 = _arc_xyz(a1, ry + y_shift, 0.22 + d)
            gbeam(part, "steel", p0, p1, 0.22, w2.C_IRON_LT if abs(ry) > 1.5 else w2.C_RUST)
    # Perimeter vertical bolted seam ribs + rivet heads
    for sx in (-1.0, 1.0):
        ang = sx * (HALF_ANG - 0.015)
        gbeam(part, "steel", _arc_xyz(ang, -2.45 + y_shift, 0.22), _arc_xyz(ang, 2.45 + y_shift, 0.22), 0.24, w2.C_IRON_LT)
        for ry in (-1.9, -0.95, 0.0, 0.95, 1.9):
            px, py, pz = _arc_xyz(ang, ry + y_shift, 0.30)
            w2.hex_bolt(part, "steel", (px, py, pz), (math.sin(ang), 0.0, math.cos(ang)), r=0.09, h=0.11, color=w2.C_IRON_LT)
    # Central bronze/yellow painted lift ring boss so players know to ram it
    cbox(part, "steel", (0.76, 0.76, 0.28), (0.0, y_shift, 0.16 - dent * 0.8), w2.C_SAFETY_YELLOW, ch=0.025)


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
    _build_curved_skin(steel, "steel", dent=0.58, torn=False)
    _add_flanges_and_ribs(steel, dent=0.58, y_shift=0.0)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=-1.2)
    w2.export_w2_camp(root, "sink_caisson_plate_dented", max_tris=2000, max_draws=1)


def build_torn():
    w2.setup_w2_slots()
    root = common.empty("SinkCaissonPlateTorn")
    steel = Part("PlateSteel")
    _build_curved_skin(steel, "steel", dent=0.40, torn=True)
    # Heavy broken lower rib seated cleanly near ground y=0.25
    segs = 6
    for i in range(segs):
        a0 = -HALF_ANG + (2.0 * HALF_ANG) * i / segs
        a1 = -HALF_ANG + (2.0 * HALF_ANG) * (i + 1) / segs
        gbeam(steel, "steel", _arc_xyz(a0, 0.35, 0.22), _arc_xyz(a1, 0.35, 0.22), 0.24, w2.C_IRON_LT)
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, verdigris_y=0.6)
    w2.export_w2_camp(root, "sink_caisson_plate_torn", max_tris=1500, max_draws=1)


if __name__ == "__main__":
    build_whole()
    build_dented()
    build_torn()
