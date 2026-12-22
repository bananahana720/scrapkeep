"""Highdraft kit piece: hd_canvas_edge (20.0 m long x 2.5 m deep, tiles along X).

Weathered sailcloth sheet perimeter edge:
- Heavy sewn bolt-rope along the exposed +Z hem with visible whipping stitch wraps.
- Brass/bronze grommet eyes every 1.5 m (13 per 20 m tile) laced diagonally to a heavy
  load-bearing perimeter hawser/wire suspended by staggered timber outrigger blocks.
- Iron corner gusset plates with forged shackles at x = +-9.5 m.
- Scalloped rain-stained drop valance hanging beneath the edge (no red, no blue).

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

    # Main hung weathered canvas strip (x in [-10.0, +10.0], top flush around y = 0.0)
    w3.canvas_sheet(base, "canvas", (-10.0, -0.06, -1.15), (10.0, -0.06, -1.15), (10.0, -0.05, 0.72), (-10.0, -0.05, 0.72),
                    thick=0.20, sag=0.18, nx=12, nz=4, stripe_v=None, color=w3.C_HD_CANVAS, sag_dir=(0, -1, 0))
    # Heavy sewn bolt-rope along exposed hem + periodic whipping stitch wraps every 0.45 m
    w3.rope_poly(base, "tarred_rope", [(-10.0, -0.02, 0.76), (0.0, -0.05, 0.78), (10.0, -0.02, 0.76)],
                 r=0.115, segs=6, color=w3.C_HD_ROPE_DK)
    for si in range(36):
        sx = -9.6 + si * 0.55
        ring_g(base, "tarred_rope", 0.11, 0.15, 0.05, segs=6, at=(sx, -0.03, 0.77),
               rot=(0, math.pi / 2, 0), color=w3.C_HD_ROPE_LT)

    # Outer load-bearing perimeter wire/hawser running continuously at z = +1.18
    w3.rope_poly(base, "tarred_rope", [(-10.0, -0.08, 1.18), (0.0, -0.10, 1.18), (10.0, -0.08, 1.18)],
                 r=0.092, segs=6, color=w3.C_HD_ROPE_DK)
    # Staggered weathered timber outrigger blocks + underside stiffener batten
    cbox(base, "ash_beam", (20.0, 0.18, 0.32), (0.0, -0.24, -0.78), w3.C_HD_WOOD_DK, ch=0.025)
    for idx, x in enumerate((-9.5, -5.1, -0.2, 4.9, 9.5)):
        col = w3.C_HD_WOOD_NEW if idx == 2 else w3.C_HD_WOOD_DK
        cbox(base, "ash_beam", (0.36, 0.24, 0.62), (x, -0.11, 0.94), col, ch=0.025)

    # Corner iron gusset plates + forged shackles at both ends (x = +-9.5 m)
    for sx in (-1.0, 1.0):
        px = sx * 9.5
        cbox(base, "cast_bronze", (0.72, 0.14, 0.68), (px, 0.03, 0.88), w3.C_HD_IRON, ch=0.015)
        w3.shackle(base, (px, -0.10, 1.18), s=1.22, slot="cast_bronze", color=w3.C_HD_IRON_HI)
        w3.hex_bolt(base, "cast_bronze", (px - 0.20, 0.10, 0.72), (0, 1, 0), r=0.04, color=w3.C_HD_IRON_HI)
        w3.hex_bolt(base, "cast_bronze", (px + 0.20, 0.10, 0.72), (0, 1, 0), r=0.04, color=w3.C_HD_IRON_HI)

    # Brass/bronze grommets every 1.5 m (13 eyes!) + taut zigzag lacing to perimeter hawser
    lace_pts = [(-10.0, 0.03, 1.18)]
    for i in range(13):
        gx = -9.0 + i * 1.5
        w3.grommet(base, (gx, 0.04, 0.56), rot=(0, 0, 0), r_out=0.17, thick=0.075, slot="cast_bronze", color=w3.C_BRONZE_LT)
        lace_pts.append((gx, 0.07, 0.60))
        lace_pts.append((gx + 0.75, 0.04, 1.18))
    w3.rope_poly(base, "tarred_rope", lace_pts, r=0.052, segs=5, color=w3.C_HD_ROPE_LT)

    # Rain-darkened scalloped valance skirt hanging beneath the exposed edge
    w3.canvas_sheet(base, "canvas", (-10.0, -2.30, 0.62), (10.0, -2.30, 0.62), (10.0, -0.10, 0.70), (-10.0, -0.10, 0.70),
                    thick=0.13, sag=0.28, nx=10, nz=3, stripe_v=None, color=w3.C_HD_CANVAS_WET, sag_dir=(0, 0, -1))

    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def main():
    root = build()
    w3.export_w3(root, "hd_canvas_edge", max_tris=12000, max_draws=4)
    w3.make_lod1_copy(root, "hd_canvas_edge", ratio=0.55, max_tris=5500, max_draws=4)


if __name__ == "__main__":
    main()
