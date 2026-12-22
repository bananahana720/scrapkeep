"""Highdraft kit piece: hd_canvas_apron (34.0 m long x 20.0 m wide).

Heavy sagging sailcloth landing apron sloping down from a deck lip (y=0.0 to -8.2 m):
- Thick unbleached/ochre rain-darkened canvas (no red candy stripes!).
- Twin heavy bolt-ropes running full 34 m slope from corner iron shackles at the head
  spar down to weighted foot-spar shackles.
- Grommets every 1.5 m along the upper edge with spiral lacing to the head spar.
- Transverse batten/reef ropes stitched across the sagging belly.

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

    # 34 m long along Z (-17 .. +17), 20 m wide along X (-10 .. +10), sagging steeply down
    w3.canvas_sheet(base, "canvas", (-10.0, -0.15, -17.0), (10.0, -0.15, -17.0), (10.0, -8.15, 17.0), (-10.0, -8.15, 17.0),
                    thick=0.32, sag=1.25, nx=12, nz=10, stripe_v=None, color=w3.C_HD_CANVAS, sag_dir=(0, -1, 0))
    # Rolled side bolt-ropes + forged corner shackles anchoring to head & foot spars
    for sx in (-1.0, 1.0):
        w3.rope_poly(base, "tarred_rope", [(sx * 10.0, -0.05, -17.0), (sx * 10.0, -4.45, 0.0), (sx * 10.0, -8.05, 17.0)],
                     r=0.19, segs=6, color=w3.C_HD_ROPE_DK)
        w3.shackle(base, (sx * 9.8, -0.02, -16.85), s=1.45, slot="cast_bronze", color=w3.C_HD_IRON_HI)
        w3.shackle(base, (sx * 9.8, -8.08, 16.85), s=1.45, slot="cast_bronze", color=w3.C_HD_IRON_HI)

    # Transverse stitched reinforcement reef ropes across belly slope
    for tz in (-6.0, 4.5):
        ft = (tz + 17.0) / 34.0
        ty = -0.15 + (-8.0) * ft - 0.55 * math.sin(ft * math.pi)
        w3.rope_sag(base, "tarred_rope", (-9.8, ty, tz), (9.8, ty, tz), sag=0.72, r=0.10, segs=5, steps=8, color=w3.C_HD_ROPE_DK)

    # Weathered timber head spar (z=-17.0, y=0.0) & foot spar (z=+17.0, y=-8.2)
    gcyl(base, "ash_beam", 0.36, 0.36, 20.6, segs=10, at=(0.0, -0.05, -17.0), rot=(0, math.pi / 2, 0), color=w3.C_HD_WOOD)
    gcyl(base, "ash_beam", 0.34, 0.34, 20.6, segs=10, at=(0.0, -8.15, 17.0), rot=(0, math.pi / 2, 0), color=w3.C_HD_WOOD_DK)

    # Grommet eyes every 1.5 m & lacing rope tying upper hem to head spar
    lace_pts = [(-9.5, 0.0, -17.0)]
    for i in range(13):
        gx = -9.0 + i * 1.5
        w3.grommet(base, (gx, -0.16, -16.15), rot=(0, 0, 0), r_out=0.21, thick=0.18, slot="cast_bronze", color=w3.C_BRONZE_LT)
        lace_pts.append((gx, -0.04, -16.15))
        lace_pts.append((gx + 0.75, 0.10, -17.0))
    w3.rope_poly(base, "tarred_rope", lace_pts, r=0.075, segs=5, color=w3.C_HD_ROPE_LT)

    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def main():
    root = build()
    w3.export_w3(root, "hd_canvas_apron", max_tris=12000, max_draws=4)
    w3.make_lod1_copy(root, "hd_canvas_apron", ratio=0.42, max_tris=5000, max_draws=4)


if __name__ == "__main__":
    main()
