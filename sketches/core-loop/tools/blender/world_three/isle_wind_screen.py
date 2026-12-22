"""Islands breakable #1: isle_wind_screen (5.0 x 4.0 x 0.6 m).

A bleached sailcloth wind screen stretched between two pale-ash spars with one woven
madder stripe. Pivots cleanly at `Foot` (0, 0, 0) so it hinges flat away from the ball.

Outputs:
  assets/models/world_three/isle_wind_screen.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl  # noqa: E402
import common  # noqa: E402


def build():
    w3.setup_w3_slots()
    root = common.empty("isle_wind_screen")

    # Small bronze hinge base shoes stay fixed (`Base`)
    base = Part("Base")
    for sx in (-2.25, 2.25):
        cbox(base, "cast_bronze", (0.48, 0.20, 0.56), (sx, 0.10, 0.0), w3.C_BRONZE_DK, ch=0.025)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)

    # Foot: whole hinged screen frame (pivots on ground line (0, 0.14, 0) axis +X!)
    foot = Part("Foot")
    for sx in (-2.25, 2.25):
        gbeam(foot, "ash_spar", (sx, 0.14, 0.0), (sx, 3.92, 0.0), 0.22, w3.C_DECK)
        gcyl(foot, "cast_bronze", 0.14, 0.12, 0.22, segs=8, at=(sx, 3.92, 0.0), color=w3.C_BRONZE)
        w3.rope_coil(foot, "tarred_rope", (sx, 3.55, 0.0), r_major=0.14, r_tube=0.036, turns=2, axis="y")
    cbox(foot, "ash_beam", (4.76, 0.18, 0.22), (0.0, 3.68, 0.0), w3.C_DECK_LT, ch=0.02)
    cbox(foot, "ash_beam", (4.76, 0.18, 0.22), (0.0, 0.55, 0.0), w3.C_DECK_DK, ch=0.02)
    # Weathered unbleached sailcloth wind screen (zero red/white candy stripe!)
    w3.canvas_sheet(foot, "canvas", (-2.12, 0.62, 0.0), (2.12, 0.62, 0.0), (2.12, 3.60, 0.0), (-2.12, 3.60, 0.0),
                    thick=0.09, sag=0.16, nx=6, nz=4, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE, sag_dir=(0, 0, -1))
    # Bronze grommets along top & bottom edges
    for gx in (-1.6, -0.8, 0.0, 0.8, 1.6):
        w3.grommet(foot, (gx, 3.52, 0.06), rot=(math.pi / 2, 0, 0), r_out=0.10, thick=0.08, slot="cast_bronze")
    w3.finish_pivot(foot, (0.0, 0.14, 0.0), parent=root)
    return root


def main():
    w3.export_w3(build(), "isle_wind_screen", max_tris=4000, max_draws=8)


if __name__ == "__main__":
    main()
