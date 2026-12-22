"""Islands breakable #7: isle_deck_kite (5.0 x 1.0 x 3.5 m).

A brightly painted weavers' weather kite flown from the mast: crisp ash spars, bleached
sailcloth with woven blue & madder stripes, bronze tip ferrules, and tarred bridle line.
`_broken`: folded cleanly in two along the spine with slack bridle rope.

Outputs:
  assets/models/world_three/isle_deck_kite.glb
  assets/models/world_three/isle_deck_kite_broken.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, gbeam, gcyl  # noqa: E402
import common  # noqa: E402


def build_whole():
    w3.setup_w3_slots()
    root = common.empty("isle_deck_kite")
    base = Part("Base")

    w3.canvas_sheet(base, "canvas", (-2.42, 0.56, -0.25), (0.0, 0.96, -1.72), (0.0, 1.28, 1.72), (-2.42, 0.56, -0.25),
                    thick=0.09, sag=0.30, nx=5, nz=4, stripe_v=None, color=w3.C_HD_CANVAS, sag_dir=(0, 1, 0))
    w3.canvas_sheet(base, "canvas", (0.0, 0.96, -1.72), (2.42, 0.56, -0.25), (2.42, 0.56, -0.25), (0.0, 1.28, 1.72),
                    thick=0.09, sag=0.30, nx=5, nz=4, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE, sag_dir=(0, 1, 0))
    # Deep 0.8 m cloth keel fin underneath spine so kite reads clearly from below and side
    w3.canvas_sheet(base, "canvas", (0.0, 0.22, -1.42), (0.0, 0.06, 0.42), (0.0, 1.18, 1.52), (0.0, 0.94, -1.62),
                    thick=0.085, sag=0.06, nx=4, nz=3, stripe_v=None, color=w3.C_HD_CANVAS_DK, sag_dir=(1, 0, 0))
    gbeam(base, "ash_beam", (0.0, 0.96, -1.72), (0.0, 1.28, 1.72), 0.12, w3.C_DECK_LT)
    gbeam(base, "ash_beam", (-2.46, 0.56, -0.25), (0.0, 1.10, -0.25), 0.11, w3.C_DECK)
    gbeam(base, "ash_beam", (0.0, 1.10, -0.25), (2.46, 0.56, -0.25), 0.11, w3.C_DECK)
    for sx in (-1.0, 1.0):
        gcyl(base, "cast_bronze", 0.09, 0.09, 0.60, segs=8, at=(sx * 2.40, 0.30, -0.25), color=w3.C_BRONZE_DK)
    w3.rope_poly(base, "tarred_rope", [(0.0, 0.96, -1.72), (0.06, 0.42, -0.95), (0.0, 0.07, 0.0)], r=0.05, segs=6, color=w3.C_ROPE_DK)
    w3.shackle(base, (0.0, 1.32, 1.66), s=0.75, slot="cast_bronze")
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def build_broken():
    w3.setup_w3_slots()
    root = common.empty("isle_deck_kite_broken")
    base = Part("Base")
    w3.canvas_sheet(base, "canvas", (-0.98, 0.10, -0.25), (0.0, 0.78, -1.62), (0.0, 0.84, 1.62), (-0.98, 0.10, -0.25),
                    thick=0.08, sag=0.08, nx=4, nz=3, stripe_v=None, color=w3.C_HD_CANVAS, sag_dir=(0, -1, 0))
    w3.canvas_sheet(base, "canvas", (0.0, 0.78, -1.62), (0.86, 0.12, -0.35), (0.86, 0.12, -0.35), (0.0, 0.84, 1.62),
                    thick=0.08, sag=0.08, nx=4, nz=3, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE, sag_dir=(0, -1, 0))
    gbeam(base, "ash_beam", (0.0, 0.78, -1.62), (0.0, 0.84, 1.62), 0.11, w3.C_DECK_DK)
    gbeam(base, "ash_beam", (-0.98, 0.10, -0.25), (0.0, 0.78, -0.25), 0.10, w3.C_DECK)
    gbeam(base, "ash_beam", (0.0, 0.78, -0.25), (0.86, 0.12, -0.35), 0.10, w3.C_DECK_DK)
    w3.rope_poly(base, "tarred_rope", [(0.0, 0.84, 1.56), (0.38, 0.22, 0.55), (0.82, 0.06, -0.82)], r=0.045, segs=5, color=w3.C_ROPE_DK)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def main():
    w3.export_w3(build_whole(), "isle_deck_kite", max_tris=4000, max_draws=6)
    w3.export_w3(build_broken(), "isle_deck_kite_broken", is_remains=True, max_tris=2000, max_draws=6)


if __name__ == "__main__":
    main()
