"""World 3 built piece #6: ropeway baskets, sacks, and cloth bale slung from cables.

Replaces the toy gliders/sky_cradle/sky_blades/sky_loom silhouettes with real mountain ropeway loads.
Origin at cable contact (y = 0.0): trolley sheave rides straight on the wire, hanger arm drops to the load.
Strictly ash_beam, ash_spar, ash_planks, canvas, tarred_rope, worn_iron (<= 6 draws!).

Outputs (9 GLBs, 3 LODs each):
  hd_ropeway_basket[_lod1|_lod2].glb  (open timber-slat cargo basket packed with wool/linen rolls)
  hd_ropeway_sacks[_lod1|_lod2].glb   (roped net sling carrying 3 heavy burlap/linen sacks)
  hd_ropeway_bale[_lod1|_lod2].glb    (pressed woven sailcloth bale bound with hemp straps & iron hooks)
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g  # noqa: E402
import common  # noqa: E402


def _trolley_hanger(p, drop_y=2.2, far=False):
    """Twin-sheave iron cable carriage at y = 0.0 + bent forged hanger arm dropping to load yoke."""
    hk = 2.0 if far else 1.0
    for oz in (-0.42, 0.42):
        ring_g(p, "worn_iron", 0.14, 0.34 * (1.18 if far else 1.0), 0.12 * hk, segs=10, at=(0.0, 0.0, oz), rot=(0, math.pi / 2, 0), color=w3.C_HD_IRON)
        gcyl(p, "worn_iron", 0.08 * hk, 0.08 * hk, 0.32 * (1.35 if far else 1.0), segs=6, at=(0.0, 0.0, oz), rot=(0, math.pi / 2, 0), color=w3.C_HD_IRON_HI)
    # Continuous side cheek plates spanning both axles into the yoke bar
    for ox in (-0.11 * (1.45 if far else 1.0), 0.11 * (1.45 if far else 1.0)):
        cbox(p, "worn_iron", (0.07 * hk, 0.38 * (1.2 if far else 1.0), 1.24), (ox, -0.10, 0.0), w3.C_HD_IRON_DK, ch=0.012)
    cbox(p, "worn_iron", (0.28 * hk, 0.24 * (1.3 if far else 1.0), 1.24), (0.0, -0.26, 0.0), w3.C_HD_IRON_DK, ch=0.02)
    # Bowed forged iron hanger clearing the side haul cable (2x thick in far LOD2 so it reads against sky!)
    gbeam(p, "worn_iron", (0.0, -0.32, 0.0), (0.58, -drop_y * 0.48, 0.0), 0.12 * hk, w3.C_HD_IRON)
    gbeam(p, "worn_iron", (0.58, -drop_y * 0.48, 0.0), (0.0, -drop_y, 0.0), 0.12 * hk, w3.C_HD_IRON)
    ring_g(p, "worn_iron", 0.08, 0.22 * (1.35 if far else 1.0), 0.12 * hk, segs=8, at=(0.0, -drop_y, 0.0), rot=(math.pi / 2, 0, 0), color=w3.C_HD_IRON_HI)


def build_basket(far=False):
    w3.setup_w3_slots()
    root = common.empty("hd_ropeway_basket")
    p = Part("RopewayBasket")
    _trolley_hanger(p, drop_y=2.1, far=far)
    # Four diagonal hemp sling ropes running from yoke down to timber basket corners
    by_top, by_bot = -3.3, -4.65
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            w3.rope_poly(p, "tarred_rope", [(0.0, -2.18, 0.0), (sx * 0.92, by_top, sz * 1.15)], r=0.048, segs=5, color=w3.C_HD_ROPE_LT)
            cbox(p, "ash_spar", (0.14, 1.45, 0.14), (sx * 0.88, (by_top + by_bot) * 0.5, sz * 1.10), w3.C_HD_WOOD_DK, ch=0.015)
    # Planked floor + horizontal slatted timber sides with iron corner straps
    cbox(p, "ash_planks", (1.92, 0.14, 2.38), (0.0, by_bot, 0.0), w3.C_HD_WOOD_DK, ch=0.02)
    for hy in (-3.45, -3.90, -4.35):
        cbox(p, "ash_beam", (1.94, 0.16, 0.10), (0.0, hy, 1.12), w3.C_HD_WOOD, ch=0.012)
        cbox(p, "ash_beam", (1.94, 0.16, 0.10), (0.0, hy, -1.12), w3.C_HD_WOOD, ch=0.012)
        cbox(p, "ash_beam", (0.10, 0.16, 2.32), (0.92, hy, 0.0), w3.C_HD_WOOD_LT, ch=0.012)
        cbox(p, "ash_beam", (0.10, 0.16, 2.32), (-0.92, hy, 0.0), w3.C_HD_WOOD_LT, ch=0.012)
    # Cargo: 3 rolled linen/ochre sailcloth bolts resting inside
    for ox, oz, col in ((-0.36, 0.0, w3.C_HD_CANVAS), (0.28, -0.15, w3.C_HD_CANVAS_OCHRE), (0.0, 0.30, w3.C_HD_CANVAS)):
        gcyl(p, "canvas", 0.34, 0.32, 1.78, segs=8, at=(ox, -4.08 + (0.35 if oz > 0.1 else 0.0), oz),
             rot=(math.pi / 2, 0.0, 0.12), color=col)
    w3.finish_pivot(p, (0.0, 0.0, 0.0), parent=root)
    return root


def build_sacks(far=False):
    w3.setup_w3_slots()
    root = common.empty("hd_ropeway_sacks")
    p = Part("RopewaySacks")
    _trolley_hanger(p, drop_y=1.9, far=far)
    # Gathered hemp sling ring hugging the bulging sack necks tightly
    w3.rope_coil(p, "tarred_rope", (0.0, -2.92, 0.0), r_major=0.45, r_tube=0.056, turns=2, axis="y", color=w3.C_HD_ROPE_DK)
    sacks = [
        ((-0.42, -3.45, -0.18), (0.95, 1.45, 0.88), (0.08, 0.0, 0.12), w3.C_HD_CANVAS_OCHRE),
        ((0.46, -3.55, 0.12), (0.92, 1.38, 0.90), (-0.10, 0.0, -0.15), w3.C_HD_CANVAS),
        ((0.02, -3.72, 0.35), (0.86, 1.25, 0.82), (0.14, 0.0, 0.06), w3.C_HD_CANVAS_DK),
    ]
    for at, sz, rot, col in sacks:
        cbox(p, "canvas", sz, at, col, ch=0.18, rot=rot)
        w3.rope_poly(p, "tarred_rope", [(0.0, -1.98, 0.0), (at[0], at[1] + 0.55, at[2])], r=0.042, segs=5, color=w3.C_HD_ROPE_LT)
    w3.rope_coil(p, "tarred_rope", (0.02, -3.45, 0.06), r_major=0.86, r_tube=0.046, turns=2, axis="y", color=w3.C_HD_ROPE)
    w3.finish_pivot(p, (0.0, 0.0, 0.0), parent=root)
    return root


def build_bale(far=False):
    w3.setup_w3_slots()
    root = common.empty("hd_ropeway_bale")
    p = Part("RopewayBale")
    _trolley_hanger(p, drop_y=2.0, far=far)
    # Large pressed cloth bale lashed tight on wooden pallet battens
    cbox(p, "canvas", (1.65, 1.42, 2.35), (0.0, -3.55, 0.0), w3.C_HD_CANVAS_OCHRE, ch=0.16)
    cbox(p, "ash_planks", (1.76, 0.14, 2.48), (0.0, -4.32, 0.0), w3.C_HD_WOOD_DK, ch=0.02)
    for oz in (-0.75, 0.0, 0.75):
        w3.rope_coil(p, "tarred_rope", (0.0, -3.55, oz), r_major=0.88, r_tube=0.052, turns=1, axis="z", color=w3.C_HD_ROPE_DK)
    for sx in (-0.65, 0.65):
        w3.rope_poly(p, "tarred_rope", [(0.0, -2.08, 0.0), (sx, -2.85, -0.75)], r=0.048, segs=5, color=w3.C_HD_ROPE_LT)
        w3.rope_poly(p, "tarred_rope", [(0.0, -2.08, 0.0), (sx, -2.85, 0.75)], r=0.048, segs=5, color=w3.C_HD_ROPE_LT)
    w3.finish_pivot(p, (0.0, 0.0, 0.0), parent=root)
    return root


LOADS = [
    ("hd_ropeway_basket", build_basket, 4000),
    ("hd_ropeway_sacks", build_sacks, 3000),
    ("hd_ropeway_bale", build_bale, 3000),
]


def main():
    for name, fn, cap in LOADS:
        root = fn(far=False)
        w3.export_w3(root, name, max_tris=cap, max_draws=6)
        w3.make_lod1_copy(root, name, ratio=0.55, max_tris=cap, max_draws=6)
        far_root = fn(far=True)
        w3.make_lod1_copy(far_root, name, ratio=0.55, max_tris=cap, max_draws=6, suffix="_lod2")


if __name__ == "__main__":
    main()
