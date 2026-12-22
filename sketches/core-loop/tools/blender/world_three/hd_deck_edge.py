"""Highdraft kit piece: hd_deck_edge (20.0 m long x 3.0 m deep, tiles along X).

The structural edge of a weavers' sky deck: pale-ash planks, heavy fascia edge beam,
cantilever cross-joists, tarred rope festoon, and forged bronze suspension shackles
hanging beneath.

Outputs:
  assets/models/world_three/hd_deck_edge.glb
  assets/models/world_three/hd_deck_edge_lod1.glb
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
    root = common.empty("hd_deck_edge")
    base = Part("DeckEdge")

    # Top deck planks running along X (tiles cleanly from -10.0 to +10.0, top flush at y = 0.0)
    for i in range(6):
        pz = -1.15 + i * 0.44
        col = w3.C_DECK_LT if i % 2 == 0 else w3.C_DECK
        cbox(base, "deck", (20.0, 0.22, 0.40), (0.0, -0.11, pz), col, ch=0.02)
    # Chunky outer fascia curb & edge beam (y = 0 .. -1.15 m)
    cbox(base, "deck", (20.0, 0.72, 0.36), (0.0, -0.58, 1.30), w3.C_DECK_DK, ch=0.03)
    cbox(base, "deck", (20.0, 0.28, 0.42), (0.0, -1.04, 1.24), w3.C_DECK, ch=0.025)
    # Underside diagonal cross-joist brackets every 2.5 m
    for i in range(8):
        jx = -8.75 + i * 2.5
        cbox(base, "deck", (0.34, 0.65, 2.75), (jx, -0.52, -0.05), w3.C_DECK_DK, ch=0.025)
        gbeam(base, "deck", (jx, -2.10, -0.85), (jx, -0.95, 1.20), 0.26, w3.C_DECK)
        # Bronze shackle plate bolted to fascia outer face every 5 m
        if i % 2 == 0:
            cbox(base, "bronze", (0.48, 0.56, 0.14), (jx, -0.62, 1.48), w3.C_BRONZE_DK, ch=0.02)
            w3.shackle(base, (jx, -0.98, 1.46), rot=(0, 0, 0), s=1.35, slot="bronze")

    # Hanging tarred catenary rope festoons draping cleanly beneath the deck edge (down to y = -2.85 m)
    anchors = [-10.0, -8.75, -3.75, 1.25, 6.25, 10.0]
    for a_x, b_x in zip(anchors[:-1], anchors[1:]):
        sag = 0.85 if (b_x - a_x) > 3.0 else 0.35
        w3.rope_sag(base, "rope", (a_x, -1.12, 1.44), (b_x, -1.12, 1.44), sag=sag, r=0.095, segs=6, steps=8)
    # Continuous upper safety lifeline along outer fascia
    w3.rope_poly(base, "rope", [(-10.0, -0.25, 1.50), (0.0, -0.25, 1.50), (10.0, -0.25, 1.50)], r=0.068, segs=6, color=w3.C_ROPE_LT)
    # Striped edge pennant valance tab tucked flush below center
    w3.canvas_sheet(base, "canvas", (-3.5, -2.45, 1.16), (3.5, -2.45, 1.16), (3.5, -1.15, 1.20), (-3.5, -1.15, 1.20),
                    thick=0.10, sag=0.18, nx=6, nz=2, stripe_v=0, stripe_col=w3.C_STRIPE, sag_dir=(0, 0, -1))

    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def main():
    root = build()
    w3.export_w3(root, "hd_deck_edge", max_tris=12000, max_draws=8)
    w3.make_lod1_copy(root, "hd_deck_edge", ratio=0.42, max_tris=5000, max_draws=8)


if __name__ == "__main__":
    main()
