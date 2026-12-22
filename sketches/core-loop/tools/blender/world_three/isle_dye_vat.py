"""Islands breakable #4: isle_dye_vat (3.0 x 2.2 x 3.0 m).

An ash-stave dye vat hooped in cast bronze and brim-full of dye (`Dye` surface takes
the player's colour). `_broken`: staves collapsed flat outward like a flower petals with
a broad slick puddle of dye on the deck.

Outputs:
  assets/models/world_three/isle_dye_vat.glb
  assets/models/world_three/isle_dye_vat_broken.glb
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
    root = common.empty("isle_dye_vat")

    base = Part("Base")
    # Heavy circular planked vat floor seated flush at y=0
    gcyl(base, "ash_planks", 1.38, 1.40, 0.24, segs=16, at=(0.0, 0.12, 0.0), color=w3.C_DECK_DK)
    # 16 vertical pale-ash staves forming a stout flared tub up to y = 2.18 m
    for k in range(16):
        a = k * math.tau / 16
        r0, r1 = 1.30, 1.44
        p0 = (math.cos(a) * r0, 0.18, math.sin(a) * r0)
        p1 = (math.cos(a) * r1, 2.16, math.sin(a) * r1)
        gbeam(base, "ash_spar", p0, p1, 0.50, w3.C_DECK if k % 2 == 0 else w3.C_DECK_LT)
    # Three cast-bronze binding hoops
    for hy, rr in ((0.46, 1.42), (1.18, 1.48), (1.92, 1.54)):
        ring_g(base, "cast_bronze", rr - 0.08, rr + 0.04, 0.14, segs=20, at=(0.0, hy, 0.0), color=w3.C_BRONZE_DK)
    # Stirring paddle hook clip on rim
    gbeam(base, "ash_spar", (0.95, 1.65, -0.55), (1.15, 2.48, -0.68), 0.10, w3.C_DECK_LT)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)

    # Dye: brim-full liquid surface raised to 15 cm under rim (rim y=2.18 -> dye y=2.03!)
    dye = Part("Dye")
    gcyl(dye, "dye", 1.35, 1.35, 0.12, segs=18, at=(0.0, 2.03, 0.0), color=(0.95, 0.94, 0.92))
    w3.finish_pivot(dye, (0.0, 2.03, 0.0), parent=root, weather=False)
    return root


def build_broken():
    w3.setup_w3_slots()
    root = common.empty("isle_dye_vat_broken")
    base = Part("Base")
    gcyl(base, "ash_planks", 1.34, 1.36, 0.18, segs=16, at=(0.0, 0.09, 0.0), color=w3.C_DECK_DK)
    # 10 staves fallen outward around the floor like open flower petals!
    for k in range(10):
        a = k * math.tau / 10 + 0.18
        ca, sa = math.cos(a), math.sin(a)
        tip_h = 0.34 + (k % 3) * 0.14
        gbeam(base, "ash_spar", (ca * 1.15, 0.38, sa * 1.15), (ca * 2.55, tip_h, sa * 2.55), 0.44,
              w3.C_DECK if k % 2 == 0 else w3.C_DECK_LT)
    # Bent popped bronze hoop slumped across one side (seated above y=0)
    ring_g(base, "cast_bronze", 1.35, 1.48, 0.12, segs=18, at=(0.35, 0.38, 0.18), rot=(0.14, 0.0, -0.10), color=w3.C_BRONZE_DK)
    min_z = min(v.co.z for v in base.bm.verts)
    if min_z < 0.0:
        for v in base.bm.verts:
            v.co.z -= min_z
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)

    # Spilled slick dye puddle (`Dye`) pooling across deck floor
    dye = Part("Dye")
    gcyl(dye, "dye", 2.05, 1.95, 0.05, segs=16, at=(0.0, 0.03, 0.0), color=(0.95, 0.94, 0.92))
    w3.finish_pivot(dye, (0.0, 0.03, 0.0), parent=root, weather=False)
    return root


def main():
    w3.export_w3(build_whole(), "isle_dye_vat", max_tris=4000, max_draws=6)
    w3.export_w3(build_broken(), "isle_dye_vat_broken", is_remains=True, max_tris=2000, max_draws=6)


if __name__ == "__main__":
    main()
