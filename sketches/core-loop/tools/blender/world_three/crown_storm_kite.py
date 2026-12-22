"""Crown breakable #7: crown_storm_kite (6.0 x 1.2 x 4.0 m).

A flat canvas storm kite on pale-ash cross-spars with a cast-bronze collector wire
running straight down the spine and a scorched dark tip. `_broken`: folded cleanly in
two along the spine with the wire trailing slack behind it.

Outputs:
  assets/models/world_three/crown_storm_kite.glb
  assets/models/world_three/crown_storm_kite_broken.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g  # noqa: E402
import common  # noqa: E402


def build_whole():
    w3.setup_w3_slots()
    root = common.empty("crown_storm_kite")
    base = Part("Base")

    # Wide diamond sailcloth kite lifted on a 0.8 m deep keel fin & curved belly (reads from below and side!)
    w3.canvas_sheet(base, "canvas", (-2.92, 0.62, -0.35), (0.0, 1.05, -1.95), (0.0, 1.45, 1.95), (-2.92, 0.62, -0.35),
                    thick=0.10, sag=0.34, nx=5, nz=4, stripe_v=None, color=w3.C_HD_CANVAS, sag_dir=(0, 1, 0))
    w3.canvas_sheet(base, "canvas", (0.0, 1.05, -1.95), (2.92, 0.62, -0.35), (2.92, 0.62, -0.35), (0.0, 1.45, 1.95),
                    thick=0.10, sag=0.34, nx=5, nz=4, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE, sag_dir=(0, 1, 0))
    # Deep 0.8 m triangular cloth keel fin hanging along the centerline spine down to ground
    w3.canvas_sheet(base, "canvas", (0.0, 0.26, -1.65), (0.0, 0.06, 0.45), (0.0, 1.32, 1.72), (0.0, 1.02, -1.85),
                    thick=0.09, sag=0.06, nx=4, nz=3, stripe_v=None, color=w3.C_HD_CANVAS_DK, sag_dir=(1, 0, 0))
    # Scorched charred patch wrapping the lightning-struck nose tip (+Z)
    cbox(base, "scorch", (1.25, 0.14, 0.85), (0.0, 1.36, 1.55), w3.C_SOOT, ch=0.03, rot=(-0.10, 0, 0))
    # Pale-ash spine spar & cross-spar frame
    gbeam(base, "ash_beam", (0.0, 1.05, -1.95), (0.0, 1.45, 1.95), 0.14, w3.C_DECK_LT)
    gbeam(base, "ash_beam", (-2.95, 0.62, -0.35), (0.0, 1.22, -0.35), 0.13, w3.C_DECK)
    gbeam(base, "ash_beam", (0.0, 1.22, -0.35), (2.95, 0.62, -0.35), 0.13, w3.C_DECK)
    # Wingtip drop legs & bronze ferrules seated cleanly on y = 0.0
    for sx in (-1.0, 1.0):
        gcyl(base, "cast_bronze", 0.10, 0.10, 0.66, segs=8, at=(sx * 2.90, 0.33, -0.35), color=w3.C_BRONZE_DK)
    # Gleaming copper/bronze lightning collector wire down the spine & trailing behind
    w3.rope_poly(base, "cast_bronze", [(0.0, 1.52, 1.92), (0.0, 1.28, -0.35), (0.0, 1.08, -1.95)], r=0.048, segs=6, color=w3.C_BRONZE_LT)
    w3.rope_poly(base, "tarred_rope", [(0.0, 1.08, -1.95), (0.08, 0.45, -1.15), (0.0, 0.08, 0.0)], r=0.055, segs=6, color=w3.C_ROPE_DK)
    w3.shackle(base, (0.0, 1.52, 1.90), s=0.85, slot="cast_bronze")
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def build_broken():
    w3.setup_w3_slots()
    root = common.empty("crown_storm_kite_broken")
    base = Part("Base")
    # Folded cleanly in two along spine (narrow V shape resting flat on deck, <= 1.15 m!)
    w3.canvas_sheet(base, "canvas", (-1.15, 0.10, -0.25), (0.0, 0.92, -1.85), (0.0, 0.98, 1.85), (-1.15, 0.10, -0.25),
                    thick=0.09, sag=0.10, nx=4, nz=3, stripe_v=None, color=w3.C_HD_CANVAS, sag_dir=(0, -1, 0))
    w3.canvas_sheet(base, "canvas", (0.0, 0.92, -1.85), (0.95, 0.14, -0.45), (0.95, 0.14, -0.45), (0.0, 0.98, 1.85),
                    thick=0.09, sag=0.10, nx=4, nz=3, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE, sag_dir=(0, -1, 0))
    # Snapped cross-spar ribs
    gbeam(base, "ash_beam", (0.0, 0.92, -1.85), (0.0, 0.98, 1.85), 0.13, w3.C_DECK_DK)
    gbeam(base, "ash_beam", (-1.15, 0.10, -0.25), (0.0, 0.92, -0.35), 0.12, w3.C_DECK)
    gbeam(base, "ash_beam", (0.0, 0.92, -0.35), (0.95, 0.14, -0.45), 0.12, w3.C_DECK_DK)
    cbox(base, "scorch", (0.85, 0.16, 0.72), (0.0, 0.96, 1.52), w3.C_SOOT, ch=0.03)
    # Trailing slack copper wire slumped onto ground
    w3.rope_poly(base, "cast_bronze", [(0.0, 0.98, 1.82), (0.45, 0.25, 0.65), (0.95, 0.06, -0.85), (0.42, 0.06, -1.95)], r=0.045, segs=5, color=w3.C_BRONZE_LT)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def main():
    w3.export_w3(build_whole(), "crown_storm_kite", max_tris=4000, max_draws=8)
    w3.export_w3(build_broken(), "crown_storm_kite_broken", is_remains=True, max_tris=2000, max_draws=6)


if __name__ == "__main__":
    main()
