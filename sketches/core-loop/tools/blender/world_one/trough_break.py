"""World 1 Flume torn trough end: trough_break.glb.

Broken cross-section where a span has dropped away: uneven split staves extending along +Z
from the exact trough.gd profile (flat 2.0 m, radius 7.0..7.35 m, 115 deg each side),
a bent iron barrel band twisted off one side (still anchored to intact staves), and one
long floor/side plank hanging steeply down from the break.

Origin on floor line (0, 0, 0) at the last whole cross-section, pointing along +Z.
Budget: <= 2,500 tris, 2 draws (`trough_staves` + `sluice_iron`).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/trough_break.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_common as fl  # noqa: E402
from _flume_common import Part, cbox, gbeam, hn, g  # noqa: E402
import common  # noqa: E402
from mathutils import Vector  # noqa: E402


def _add_stave(part, slot, p0_in, p0_out, p1_in, p1_out, z0, z1, bevel_tip, color):
    """Closed manifold curved/flat stave prism starting flush at z0 with jagged tip at z1."""
    # 8-vertex closed hexahedron with slanted/splintered tip along Z
    x0i, y0i = p0_in
    x0o, y0o = p0_out
    x1i, y1i = p1_in
    x1o, y1o = p1_out
    zt0 = z1
    zt1 = max(z0 + 0.35, z1 + bevel_tip)
    zt_o0 = max(z0 + 0.30, z1 - abs(bevel_tip) * 0.45)
    zt_o1 = max(z0 + 0.30, zt1 - abs(bevel_tip) * 0.35)
    verts = [
        part.bm.verts.new(Vector(g(x0i, y0i, z0))),     # 0 back-in-0
        part.bm.verts.new(Vector(g(x0o, y0o, z0))),     # 1 back-out-0
        part.bm.verts.new(Vector(g(x1o, y1o, z0))),     # 2 back-out-1
        part.bm.verts.new(Vector(g(x1i, y1i, z0))),     # 3 back-in-1
        part.bm.verts.new(Vector(g(x0i, y0i, zt0))),    # 4 tip-in-0
        part.bm.verts.new(Vector(g(x0o, y0o, zt_o0))),  # 5 tip-out-0
        part.bm.verts.new(Vector(g(x1o, y1o, zt_o1))),  # 6 tip-out-1
        part.bm.verts.new(Vector(g(x1i, y1i, zt1))),    # 7 tip-in-1
    ]
    quads = (
        (0, 3, 2, 1),  # flush cross-section cap at z=0
        (4, 5, 6, 7),  # splintered break tip
        (0, 1, 5, 4),  # edge 0
        (2, 3, 7, 6),  # edge 1
        (1, 2, 6, 5),  # outer face
        (3, 0, 4, 7),  # inner face
    )
    faces = [part.bm.faces.new(tuple(verts[i] for i in q)) for q in quads]
    part.paint(faces, slot, color)
    return faces


def build():
    fl.setup_flume_slots()
    root = common.empty("TroughBreak")
    staves = Part("BreakStaves")
    iron = Part("BreakIron")

    # Flat bottom: 5 staves across x in [-1.0, +1.0] (tiny 0.016 m plank seam prevents coincident edges!)
    n_flat = 5
    for i in range(n_flat):
        x0 = -fl.HALF_FLAT + (fl.FLAT * i) / n_flat + 0.008
        x1 = -fl.HALF_FLAT + (fl.FLAT * (i + 1)) / n_flat - 0.008
        length = 1.15 + 1.85 * hn(i, 3, 17)
        bev = (hn(i, 9, 23) - 0.5) * 0.65
        col = fl.C_TIMBER_WET if i != 2 else fl.C_TIMBER_MID
        _add_stave(staves, "trough_staves",
                   (x0, 0.0), (x0, -fl.SHELL), (x1, 0.0), (x1, -fl.SHELL),
                   0.0, length, bev, col)

    # Left and right curved walls: 16 staves per side following exact r=7.0..7.35 profile (0.12 deg seam gap!)
    n_side = 16
    for sx in (-1.0, 1.0):
        for i in range(n_side):
            d0 = fl.ARC_DEG * i / n_side + 0.06
            d1 = fl.ARC_DEG * (i + 1) / n_side - 0.06
            p0_in = fl.arc_pt(d0, sx, fl.R_IN)
            p0_out = fl.arc_pt(d0, sx, fl.R_OUT)
            p1_in = fl.arc_pt(d1, sx, fl.R_IN)
            p1_out = fl.arc_pt(d1, sx, fl.R_OUT)
            # Longer jagged tongues on left/mid, shorter snapped break near right rim
            bias = 0.65 if sx < 0 else 0.15
            if 5 <= i <= 9 and sx < 0:
                bias += 0.95
            if 11 <= i <= 14 and sx > 0:
                bias += 0.70
            length = 0.65 + bias + 1.65 * hn(i, int(sx * 7), 41)
            length = min(3.75, length)
            bev = (hn(i, int(sx * 11), 59) - 0.5) * 0.72
            col = fl.C_TIMBER_WET if d0 < 40.0 else (fl.C_TIMBER_DRY if d0 > 78.0 else fl.C_TIMBER_MID)
            if (i == 6 and sx > 0) or (i == 12 and sx < 0):
                col = fl.C_TIMBER_MID  # newer replaced stave
            _add_stave(staves, "trough_staves",
                       p0_in, p0_out, p1_in, p1_out,
                       0.0, length, bev, col)

    # One long plank snapped and hanging downward from the left mid-wall (~48 deg, anchored at z=1.1 m)
    hx, hy = fl.arc_pt(48.0, -1.0, fl.R_OUT - 0.08)
    gbeam(staves, "trough_staves", (hx, hy, 1.05), (hx - 0.45, hy - 2.95, 2.35), 0.36, fl.C_TIMBER_WET)
    # Matching snapped sliver hanging under the floor lip
    gbeam(staves, "trough_staves", (0.55, -0.18, 1.35), (0.85, -1.95, 2.55), 0.28, fl.C_TIMBER_WET)

    # Intact collar band at z = 0.32 m locking the base edge cleanly (no floating!)
    fl.add_arc_band(iron, "sluice_iron", fl.R_OUT, fl.R_OUT + 0.12, 0.26, z_center=0.32,
                    steps_side=10, max_deg=fl.ARC_DEG, color=fl.C_IRON_DK)
    # Bent torn iron strap anchored on the right floor/lower arc and peeled outward into air along +Z
    pts = [
        (fl.arc_pt(10.0, 1.0, fl.R_OUT + 0.08)[0], fl.arc_pt(10.0, 1.0, fl.R_OUT + 0.08)[1], 0.36),
        (fl.arc_pt(28.0, 1.0, fl.R_OUT + 0.10)[0], fl.arc_pt(28.0, 1.0, fl.R_OUT + 0.10)[1], 0.92),
        (fl.arc_pt(42.0, 1.0, fl.R_OUT + 0.45)[0], fl.arc_pt(42.0, 1.0, fl.R_OUT + 0.45)[1], 1.78),
        (fl.arc_pt(54.0, 1.0, fl.R_OUT + 0.95)[0], fl.arc_pt(54.0, 1.0, fl.R_OUT + 0.95)[1], 2.52),
        (fl.arc_pt(62.0, 1.0, fl.R_OUT + 1.32)[0], fl.arc_pt(62.0, 1.0, fl.R_OUT + 1.32)[1], 2.95),
    ]
    for a, b in zip(pts[:-1], pts[1:]):
        gbeam(iron, "sluice_iron", a, b, 0.22, fl.C_IRON_BRIGHT if b[2] > 2.0 else fl.C_RUST)

    fl.finish_flume(staves, (0.0, 0.0, 0.0), parent=root, wet_y=2.8, crust=0.30)
    fl.finish_flume(iron, (0.0, 0.0, 0.0), parent=root, wet_y=2.2, crust=0.10)
    fl.export_flume(root, "trough_break", max_tris=2500, max_draws=2)


if __name__ == "__main__":
    build()
