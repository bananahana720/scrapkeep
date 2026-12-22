"""World 3 built piece #2: capstans, twin bitts, and windlass posts.

Replaces the striped bollards and skittles around decks and moorings.
Measured from refs/rigging/ship-mast-base-00.jpg and refs/machines/winch-drum-00.jpg:
- Human-scale working height (~1.15 m drum / waist height, capstan bars at chest height y = 1.05 m).
- Worn pale timber barrel grooves where hemp rope ran, iron cap/heel bands, wound tarred rope turns.
- Strictly ash_beam, ash_spar, ash_planks, tarred_rope, worn_iron (<= 5 draws!).

Outputs (9 GLBs, 3 LODs each):
  hd_mooring_capstan[_lod1|_lod2].glb   (rotating-style wooden capstan with 4 bar pockets, pawl ring, rope turns)
  hd_mooring_bitts[_lod1|_lod2].glb     (twin timber bitt posts + horizontal cross-bar, figure-8 rope turns)
  hd_mooring_windlass[_lod1|_lod2].glb  (compact deck windlass post with ratchet wheel, rope drum & crank)
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g  # noqa: E402
import common  # noqa: E402


def build_capstan():
    w3.setup_w3_slots()
    root = common.empty("hd_mooring_capstan")
    p = Part("Capstan")
    # Bolted octagonal timber base & iron pawl rim
    gcyl(p, "ash_planks", 0.92, 0.88, 0.22, segs=8, at=(0.0, 0.11, 0.0), color=w3.C_HD_WOOD_DK)
    ring_g(p, "worn_iron", 0.56, 0.72, 0.14, segs=12, at=(0.0, 0.26, 0.0), color=w3.C_HD_IRON_DK)
    # Waisted wooden whelp barrel (narrower in middle where rope wore smooth!)
    gcyl(p, "ash_spar", 0.52, 0.38, 0.42, segs=12, at=(0.0, 0.48, 0.0), color=w3.C_HD_WOOD_DK)
    gcyl(p, "ash_spar", 0.38, 0.40, 0.34, segs=12, at=(0.0, 0.84, 0.0), color=w3.C_HD_WOOD_NEW)
    gcyl(p, "ash_spar", 0.40, 0.56, 0.26, segs=12, at=(0.0, 1.12, 0.0), color=w3.C_HD_WOOD)
    # Six vertical whelp ribs & forged iron cap drum head
    for k in range(6):
        a = k * math.tau / 6.0
        gbeam(p, "ash_beam", (math.cos(a) * 0.48, 0.32, math.sin(a) * 0.48),
              (math.cos(a) * 0.40, 0.98, math.sin(a) * 0.40), 0.075, w3.C_HD_WOOD_LT)
    gcyl(p, "worn_iron", 0.62, 0.60, 0.14, segs=18, at=(0.0, 1.28, 0.0), color=w3.C_HD_IRON_DK)
    ring_g(p, "worn_iron", 0.44, 0.64, 0.09, segs=18, at=(0.0, 1.36, 0.0), color=w3.C_HD_IRON)
    # Rounded domed capstan head (no flat 12-sided lid!) with stepped bevel & iron crown boss
    gcyl(p, "worn_iron", 0.60, 0.50, 0.10, segs=18, at=(0.0, 1.43, 0.0), color=w3.C_HD_IRON)
    gcyl(p, "worn_iron", 0.50, 0.30, 0.10, segs=18, at=(0.0, 1.52, 0.0), color=w3.C_HD_IRON_HI)
    gcyl(p, "worn_iron", 0.30, 0.12, 0.05, segs=16, at=(0.0, 1.59, 0.0), color=w3.C_HD_IRON_HI)
    # Four bar sockets with worn raised iron rims around the drum head (2 shipped bars, 2 open pockets)
    bar_angles = (0.35, 0.35 + math.pi * 0.5, 0.35 + math.pi, 0.35 + math.pi * 1.5)
    for idx, a in enumerate(bar_angles):
        ca, sa = math.cos(a), math.sin(a)
        rot_sock = (math.pi * 0.5, 0.0, -a + math.pi * 0.5)
        ring_g(p, "worn_iron", 0.068, 0.108, 0.10, segs=12,
               at=(ca * 0.59, 1.33, sa * 0.59), rot=rot_sock, color=w3.C_HD_IRON_HI)
        if idx % 2 == 0:
            # Shipped oak capstan bar exiting cleanly through its collared socket
            gbeam(p, "ash_beam", (ca * 0.52, 1.33, sa * 0.52),
                  (ca * 1.95, 1.35, sa * 1.95), 0.072, w3.C_HD_WOOD_LT)
        else:
            # Open socket dark interior recess
            gcyl(p, "ash_beam", 0.062, 0.062, 0.12, segs=10,
                 at=(ca * 0.57, 1.33, sa * 0.57), rot=rot_sock, color=w3.C_HD_WOOD_DK)
    # 5 tight turns of tarred hemp rope wrapped round the worn waist
    w3.rope_coil(p, "tarred_rope", (0.0, 0.72, 0.0), r_major=0.43, r_tube=0.052, turns=5, axis="y", color=w3.C_HD_ROPE_LT)
    # Trailing slack line coiled cleanly on base beside the pawl rim
    w3.rope_coil(p, "tarred_rope", (0.54, 0.30, 0.36), r_major=0.22, r_tube=0.042, turns=3, axis="y", color=w3.C_HD_ROPE)
    w3.finish_pivot(p, (0.0, 0.0, 0.0), parent=root)
    return root


def build_bitts():
    w3.setup_w3_slots()
    root = common.empty("hd_mooring_bitts")
    p = Part("Bitts")
    # Bolted timber deck bedplate
    cbox(p, "ash_planks", (2.35, 0.20, 0.92), (0.0, 0.10, 0.0), w3.C_HD_WOOD_DK, ch=0.025)
    for sx in (-0.68, 0.68):
        # Square mortised bitt post with forged iron collar & chafed waist
        cbox(p, "ash_spar", (0.38, 1.28, 0.38), (sx, 0.80, 0.0), w3.C_HD_WOOD, ch=0.03)
        cbox(p, "worn_iron", (0.43, 0.14, 0.43), (sx, 1.36, 0.0), w3.C_HD_IRON, ch=0.015)
        cbox(p, "worn_iron", (0.44, 0.18, 0.44), (sx, 0.24, 0.0), w3.C_HD_IRON_DK, ch=0.015)
    # Horizontal timber cross-piece bolted through both posts (worn top edge!)
    cbox(p, "ash_beam", (2.15, 0.24, 0.22), (0.0, 0.96, 0.22), w3.C_HD_WOOD_NEW, ch=0.025)
    # Figure-8 mooring rope wraps belayed firmly across both bitt posts
    for sx in (-0.68, 0.68):
        w3.rope_coil(p, "tarred_rope", (sx, 0.64, 0.0), r_major=0.26, r_tube=0.048, turns=3, axis="y", color=w3.C_HD_ROPE_LT)
    w3.rope_poly(p, "tarred_rope", [(-0.68, 0.56, 0.26), (0.0, 0.72, -0.18), (0.68, 0.84, 0.26)], r=0.048, segs=5, color=w3.C_HD_ROPE)
    w3.rope_poly(p, "tarred_rope", [(-0.68, 0.84, 0.26), (0.0, 0.68, 0.28), (0.68, 0.56, -0.24)], r=0.048, segs=5, color=w3.C_HD_ROPE_DK)
    w3.finish_pivot(p, (0.0, 0.0, 0.0), parent=root)
    return root


def build_windlass():
    w3.setup_w3_slots()
    root = common.empty("hd_mooring_windlass")
    p = Part("WindlassPost")
    cbox(p, "ash_planks", (2.15, 0.20, 1.12), (0.0, 0.10, 0.0), w3.C_HD_WOOD_DK, ch=0.025)
    for sx in (-0.82, 0.82):
        cbox(p, "ash_spar", (0.24, 1.38, 0.36), (sx, 0.84, 0.0), w3.C_HD_WOOD, ch=0.025)
        gbeam(p, "ash_beam", (sx, 0.20, -0.46), (sx, 0.96, -0.05), 0.12, w3.C_HD_WOOD_DK)
        cbox(p, "worn_iron", (0.30, 0.32, 0.42), (sx, 1.15, 0.0), w3.C_HD_IRON, ch=0.02)
    # Horizontal ribbed winding drum with rope wraps + iron ratchet wheel & pawl
    gcyl(p, "ash_beam", 0.22, 0.22, 1.48, segs=10, at=(0.0, 1.15, 0.0), rot=(0, math.pi / 2, 0), color=w3.C_HD_WOOD_NEW)
    w3.rope_coil(p, "tarred_rope", (0.0, 1.15, 0.0), r_major=0.25, r_tube=0.046, turns=8, axis="x", color=w3.C_HD_ROPE_LT)
    ring_g(p, "worn_iron", 0.24, 0.42, 0.10, segs=12, at=(-0.64, 1.15, 0.0), rot=(0, math.pi / 2, 0), color=w3.C_HD_IRON_DK)
    gbeam(p, "worn_iron", (-0.64, 1.56, -0.22), (-0.64, 1.44, 0.04), 0.05, w3.C_HD_IRON_HI)
    # Forged crank handle on right end (overlap handle pin deeply through crank arm)
    gbeam(p, "worn_iron", (0.88, 1.15, 0.0), (1.04, 1.15, 0.0), 0.06, w3.C_HD_IRON)
    gbeam(p, "worn_iron", (1.02, 1.15, 0.0), (1.02, 1.15, 0.42), 0.06, w3.C_HD_IRON)
    gcyl(p, "ash_spar", 0.055, 0.055, 0.46, segs=6, at=(1.18, 1.15, 0.42), rot=(0, math.pi / 2, 0), color=w3.C_HD_WOOD_NEW)
    w3.finish_pivot(p, (0.0, 0.0, 0.0), parent=root)
    return root


MOORINGS = [
    ("hd_mooring_capstan", build_capstan, 4000),
    ("hd_mooring_bitts", build_bitts, 3000),
    ("hd_mooring_windlass", build_windlass, 4000),
]


def main():
    for name, fn, cap in MOORINGS:
        root = fn()
        w3.export_w3(root, name, max_tris=cap, max_draws=5)
        w3.make_lod1_copy(root, name, ratio=0.55, max_tris=cap, max_draws=5)
        w3.make_lod1_copy(root, name, ratio=0.55, max_tris=cap, max_draws=5, suffix="_lod2")


if __name__ == "__main__":
    main()
