"""Highdraft kit piece: hd_canvas_end (20.0 m long x 11.0 m high, tiles along X).

The far end of a hanging terrace hauled up into a stop: thick bleached sailcloth pulled
over a horizontal pale-ash head spar at y = 10.6 m with a woven madder stripe, bronze
grommets, bracing stay posts, and taut tarred backstays behind it.

Outputs:
  assets/models/world_three/hd_canvas_end.glb
  assets/models/world_three/hd_canvas_end_lod1.glb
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
    root = common.empty("hd_canvas_end")
    base = Part("CanvasEnd")

    # Sweeping hauled-up canvas catch wall sloping gently from y=0, z=+1.8 up to y=10.6, z=-1.2
    w3.canvas_sheet(base, "canvas", (-10.0, 0.08, 1.85), (10.0, 0.08, 1.85), (10.0, 10.55, -1.15), (-10.0, 10.55, -1.15),
                    thick=0.26, sag=0.45, nx=12, nz=6, stripe_v=4, stripe_col=w3.C_STRIPE, sag_dir=(0, 0, -1))
    # Rear return flap hanging behind the head spar
    w3.canvas_sheet(base, "canvas", (-10.0, 7.2, -1.75), (10.0, 7.2, -1.75), (10.0, 10.55, -1.35), (-10.0, 10.55, -1.35),
                    thick=0.18, sag=0.18, nx=10, nz=3, stripe_v=0, stripe_col=w3.C_STRIPE_DK, color=w3.C_CANVAS_DK, sag_dir=(0, 0, -1))

    # Top horizontal pale-ash head spar (tiles end to end at x = +-10.0)
    gcyl(base, "deck", 0.36, 0.36, 20.0, segs=10, at=(0.0, 10.62, -1.25), rot=(0, math.pi / 2, 0), color=w3.C_DECK_LT)
    # Bottom anchor sill beam grounded cleanly at y = 0.0
    cbox(base, "deck", (20.0, 0.42, 0.68), (0.0, 0.21, 1.92), w3.C_DECK_DK, ch=0.04)

    # Diagonal stay posts & footing blocks behind the canvas wall
    for x in (-7.5, -2.5, 2.5, 7.5):
        gbeam(base, "deck", (x, 0.20, -4.4), (x, 10.45, -1.35), 0.38, w3.C_DECK)
        gbeam(base, "deck", (x, 0.20, 1.85), (x, 10.45, -1.25), 0.34, w3.C_DECK_DK)
        cbox(base, "deck", (0.85, 0.46, 0.95), (x, 0.23, -4.4), w3.C_DECK_DK, ch=0.03)
        w3.rope_coil(base, "rope", (x, 10.45, -1.30), r_major=0.40, r_tube=0.07, turns=2, axis="x")
        w3.shackle(base, (x, 0.56, -4.15), s=1.25, slot="bronze")
        w3.rope_poly(base, "rope", [(x, 10.35, -1.55), (x, 0.65, -4.15)], r=0.085, segs=6, color=w3.C_ROPE_DK)

    # Bronze grommet eyes along the upper canvas seam & zig-zag lashing rope
    for i in range(10):
        gx = -9.0 + i * 2.0
        w3.grommet(base, (gx, 10.25, -1.02), rot=(math.pi / 2, 0, 0), r_out=0.20, thick=0.09, slot="bronze")
    w3.rope_poly(base, "rope", [(-10.0, 10.32, -1.02), (0.0, 10.28, -0.96), (10.0, 10.32, -1.02)], r=0.07, segs=6)

    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def main():
    root = build()
    w3.export_w3(root, "hd_canvas_end", max_tris=12000, max_draws=8)
    w3.make_lod1_copy(root, "hd_canvas_end", ratio=0.42, max_tris=5000, max_draws=8)


if __name__ == "__main__":
    main()
