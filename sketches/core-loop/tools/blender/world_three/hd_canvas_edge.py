"""Highdraft kit piece: hd_canvas_edge (20.0 m long x 2.5 m deep, tiles along X).

The laced edge of a hung sailcloth sheet: pale-ash edge spar, rolled canvas hem with
real visible thickness, woven madder stripe, bronze grommet eyes every 2.0 m, and
braided tarred lacing rope zig-zagging seamlessly from x = -10.0 to +10.0.

Outputs:
  assets/models/world_three/hd_canvas_edge.glb
  assets/models/world_three/hd_canvas_edge_lod1.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g  # noqa: E402
import common  # noqa: E402


def build():
    w3.setup_w3_slots()
    root = common.empty("hd_canvas_edge")
    base = Part("Edge")

    # Main hung canvas apron strip (x in [-10.0, +10.0], z in [-1.15, +0.95], top at y = 0.0)
    w3.canvas_sheet(base, "canvas", (-10.0, -0.06, -1.15), (10.0, -0.06, -1.15), (10.0, -0.04, 0.72), (-10.0, -0.04, 0.72),
                    thick=0.22, sag=0.14, nx=12, nz=4, stripe_v=1, stripe_col=w3.C_STRIPE, sag_dir=(0, -1, 0))
    # Rolled outer canvas hem cylinder along the exposed +Z edge (x = -10..+10)
    gcyl(base, "canvas", 0.19, 0.19, 20.0, segs=10, at=(0.0, -0.04, 0.72), rot=(0, math.pi / 2, 0), color=w3.C_CANVAS_DK)

    # Outer pale-ash bolt-rope / lacing spar running continuously at z = +1.12
    gcyl(base, "deck", 0.15, 0.15, 20.0, segs=8, at=(0.0, -0.06, 1.12), rot=(0, math.pi / 2, 0), color=w3.C_DECK_LT)
    # Periodic deck outrigger spacer blocks bridging the spar to the hem (tile cleanly at +-10)
    for x in (-10.0, -5.0, 0.0, 5.0, 10.0):
        bx = x * 0.96 if abs(x) == 10.0 else x
        cbox(base, "deck", (0.34, 0.24, 0.56), (bx, -0.10, 0.90), w3.C_DECK_DK, ch=0.025)
    # Underside pale-ash stiffener batten strip so the sheet edge has depth from below too
    cbox(base, "deck", (20.0, 0.16, 0.30), (0.0, -0.24, -0.75), w3.C_DECK_DK, ch=0.02)

    # Bronze grommet eyes every 2.0 m (x = -9, -7, ..., +9) + zig-zag lacing rope to outer spar
    lace_pts = [(-10.0, 0.05, 1.12)]
    for i in range(10):
        gx = -9.0 + i * 2.0
        w3.grommet(base, (gx, 0.06, 0.58), rot=(0, 0, 0), r_out=0.18, thick=0.09, slot="bronze", color=w3.C_BRONZE)
        lace_pts.append((gx, 0.10, 0.62))
        lace_pts.append((gx + 1.0, 0.08, 1.12))
    w3.rope_poly(base, "rope", lace_pts, r=0.062, segs=6, color=w3.C_ROPE)
    # Continuous perimeter bolt-rope tucked cleanly beneath outer spar
    w3.rope_poly(base, "rope", [(-10.0, -0.20, 1.12), (0.0, -0.22, 1.12), (10.0, -0.20, 1.12)], r=0.072, segs=6, color=w3.C_ROPE_DK)

    # Vertical canvas drop valance skirt hanging beneath outer edge to give strong 2.5 m profile
    w3.canvas_sheet(base, "canvas", (-10.0, -2.35, 0.62), (10.0, -2.35, 0.62), (10.0, -0.10, 0.72), (-10.0, -0.10, 0.72),
                    thick=0.14, sag=0.22, nx=10, nz=3, stripe_v=0, stripe_col=w3.C_STRIPE_DK, color=w3.C_CANVAS_DK, sag_dir=(0, 0, -1))

    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def main():
    root = build()
    w3.export_w3(root, "hd_canvas_edge", max_tris=12000, max_draws=4)
    w3.make_lod1_copy(root, "hd_canvas_edge", ratio=0.40, max_tris=5000, max_draws=4)


if __name__ == "__main__":
    main()
