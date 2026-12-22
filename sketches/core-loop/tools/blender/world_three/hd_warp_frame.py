"""Highdraft kit piece: hd_warp_frame (6.0 m wide x 9.0 m high).

A weavers' tall warp loom frame strung with coloured threads. `Threads` is its own
separate node so it snaps cleanly when the ball bowls through.

Nodes:
  Base (pale-ash posts, footings, bobbins, top & bottom crossbars)
  Threads (taut coloured warp threads stretched vertically inside the frame)

Outputs:
  assets/models/world_three/hd_warp_frame.glb
  assets/models/world_three/hd_warp_frame_lod1.glb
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
    root = common.empty("hd_warp_frame")

    base = Part("Base")
    # Two splayed ash-wood upright loom posts framing a 4.6 m clear opening
    for sx in (-1.0, 1.0):
        px = sx * 2.55
        cbox(base, "deck", (0.88, 0.42, 2.35), (px, 0.21, 0.0), w3.C_DECK_DK, ch=0.03)
        gbeam(base, "deck", (px, 0.38, -0.58), (px, 8.65, -0.18), 0.36, w3.C_DECK)
        gbeam(base, "deck", (px, 0.38, 0.58), (px, 8.65, 0.18), 0.36, w3.C_DECK_LT)
        # Cross tie block bridging the twin legs at bobbin height + bronze bobbin spindle
        cbox(base, "deck", (0.42, 0.38, 1.05), (px, 2.8, 0.0), w3.C_DECK_DK, ch=0.025)
        gcyl(base, "bronze", 0.20, 0.20, 0.65, segs=8, at=(px + sx * 0.22, 2.8, 0.0), rot=(0, math.pi / 2, 0), color=w3.C_BRONZE)
    # Heavy top header spar & flush low threshold roller
    cbox(base, "deck", (5.95, 0.56, 0.72), (0.0, 8.68, 0.0), w3.C_DECK_LT, ch=0.04)
    gcyl(base, "deck", 0.24, 0.24, 5.10, segs=10, at=(0.0, 0.42, 0.0), rot=(0, math.pi / 2, 0), color=w3.C_DECK_DK)
    # Diagonal top brace struts
    for sx in (-1.0, 1.0):
        gbeam(base, "deck", (sx * 2.45, 7.15, 0.0), (sx * 1.45, 8.55, 0.0), 0.20, w3.C_DECK_DK)
    # Small striped top loom cloth valance
    w3.canvas_sheet(base, "canvas", (-2.65, 7.75, 0.32), (2.65, 7.75, 0.32), (2.65, 8.95, 0.36), (-2.65, 8.95, 0.36),
                    thick=0.10, sag=0.12, nx=6, nz=2, stripe_v=0, stripe_col=w3.C_STRIPE, sag_dir=(0, 0, 1))

    # Threads: own separate node strung tightly with alternating weaver's colours (snaps when hit!)
    threads = Part("Threads")
    palette_cycle = [w3.C_STRIPE, w3.C_CANVAS, w3.C_BLUE_STRIPE, w3.C_CANVAS, w3.C_STRIPE_DK]
    for i in range(13):
        tx = -2.10 + i * 0.35
        col = palette_cycle[i % len(palette_cycle)]
        w3.rope_poly(threads, "canvas", [(tx, 0.55, 0.0), (tx, 4.5, 0.05 if i % 2 else -0.05), (tx, 8.45, 0.0)],
                     r=0.068, segs=5, color=col)
    # Two horizontal lease rods woven across the warp threads
    for hy, hz in ((3.2, 0.07), (5.8, -0.07)):
        gbeam(threads, "ash_beam", (-2.25, hy, hz), (2.25, hy, hz), 0.09, w3.C_DECK_LT)

    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    w3.finish_pivot(threads, (0.0, 4.5, 0.0), parent=root)
    return root


def main():
    root = build()
    w3.export_w3(root, "hd_warp_frame", max_tris=6000, max_draws=8)
    w3.make_lod1_copy(root, "hd_warp_frame", ratio=0.45, max_tris=3000, max_draws=8)


if __name__ == "__main__":
    main()
