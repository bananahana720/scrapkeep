"""Highdraft kit piece: hd_canvas_apron (34.0 m long x 20.0 m wide).

The forgiving landing apron sloping away below a deck lip: thick sagging bleached
sailcloth with woven madder stripes, pale-ash head and tail spars, bronze grommet
eyes, and tarred lacing rope fastening the upper lip to the deck.

Outputs:
  assets/models/world_three/hd_canvas_apron.glb
  assets/models/world_three/hd_canvas_apron_lod1.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gcyl  # noqa: E402
import common  # noqa: E402


def build():
    w3.setup_w3_slots()
    root = common.empty("hd_canvas_apron")
    base = Part("CanvasApron")

    # 34 m long along Z (-17 .. +17), 20 m wide along X (-10 .. +10), sloping down from y=0.0 to y=-8.2
    w3.canvas_sheet(base, "canvas", (-10.0, -0.15, -17.0), (10.0, -0.15, -17.0), (10.0, -8.15, 17.0), (-10.0, -8.15, 17.0),
                    thick=0.34, sag=1.15, nx=12, nz=10, stripe_v=4, stripe_col=w3.C_STRIPE, sag_dir=(0, -1, 0))
    # Rolled outer side hems running full 34 m slope
    for sx in (-1.0, 1.0):
        w3.rope_poly(base, "rope", [(sx * 10.0, -0.05, -17.0), (sx * 10.0, -4.15, 0.0), (sx * 10.0, -8.05, 17.0)],
                     r=0.20, segs=7, color=w3.C_ROPE_DK)
    # Pale-ash head spar (upper landing edge at z = -17.0, y = 0.0) & foot spar (z = +17.0, y = -8.2)
    gcyl(base, "deck", 0.36, 0.36, 20.4, segs=10, at=(0.0, -0.05, -17.0), rot=(0, math.pi / 2, 0), color=w3.C_DECK_LT)
    gcyl(base, "deck", 0.34, 0.34, 20.4, segs=10, at=(0.0, -8.15, 17.0), rot=(0, math.pi / 2, 0), color=w3.C_DECK_DK)
    # Bronze grommet eyes & lacing rope embedded cleanly into the upper canvas seam and head spar
    lace_pts = [(-9.5, -0.02, -17.0)]
    for i in range(9):
        gx = -8.0 + i * 2.0
        w3.grommet(base, (gx, -0.18, -16.15), rot=(0, 0, 0), r_out=0.24, thick=0.26, slot="bronze")
        lace_pts.append((gx, -0.04, -16.15))
        lace_pts.append((gx + 1.0, 0.08, -17.0))
    w3.rope_poly(base, "rope", lace_pts, r=0.09, segs=6, color=w3.C_ROPE)

    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def main():
    root = build()
    w3.export_w3(root, "hd_canvas_apron", max_tris=12000, max_draws=8)
    w3.make_lod1_copy(root, "hd_canvas_apron", ratio=0.42, max_tris=5000, max_draws=8)


if __name__ == "__main__":
    main()
