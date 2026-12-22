"""Crown breakable #4: crown_meter_house (14.0 x 10.0 x 8.0 m).

The storm clerk's tall hut on the terrace: heavy pale-ash frame, planked terrace floor,
three lashed striped canvas walls, ONE long +Z side completely open so the 2 m ball rolls
cleanly straight through (headroom >= 5.2 m), a cast-bronze storm bell (`Bell`) hung under
the gable, and one caged amber beacon (`Lamp`). Stays standing.

Outputs:
  assets/models/world_three/crown_meter_house.glb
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
    root = common.empty("crown_meter_house")

    base = Part("Base")
    # Planked terrace deck pad (14.0 x 8.0 m, flush roll-in threshold y = 0.22 m; lifted brightness for storm light)
    cbox(base, "ash_planks", (13.8, 0.22, 7.8), (0.0, 0.11, 0.0), (1.0, 1.0, 0.98), ch=0.04)
    # 6 stout pale-ash main posts (back wall at z=-3.5, open front portal at z=+3.5!)
    for px in (-6.4, 0.0, 6.4):
        gbeam(base, "ash_spar", (px, 0.22, -3.5), (px, 6.25, -3.5), 0.44, w3.C_DECK)
    for px in (-6.4, 6.4):
        gbeam(base, "ash_spar", (px, 0.22, 3.5), (px, 6.25, 3.5), 0.44, w3.C_DECK_LT)
        # Side diagonal knee braces
        gbeam(base, "ash_beam", (px, 4.45, -3.5), (px, 6.10, -1.85), 0.28, w3.C_DECK_DK)
        gbeam(base, "ash_beam", (px, 4.45, 3.5), (px, 6.10, 1.85), 0.28, w3.C_DECK_DK)
        # Corner tarred rope anchor lashings at wall plates
        w3.rope_coil(base, "tarred_rope", (px, 6.08, 3.5), r_major=0.30, r_tube=0.055, turns=2, axis="y")
        w3.rope_coil(base, "tarred_rope", (px, 6.08, -3.5), r_major=0.30, r_tube=0.055, turns=2, axis="y")

    # Eaves wall plates, front portal header (y = 6.25 m -> clear 6 m opening for ball!), gable rafters & ridge beam
    cbox(base, "ash_beam", (13.9, 0.44, 0.48), (0.0, 6.18, -3.5), w3.C_DECK_LT, ch=0.03)
    cbox(base, "ash_beam", (13.9, 0.48, 0.52), (0.0, 6.18, 3.5), w3.C_DECK_LT, ch=0.03)
    for px in (-6.4, 6.4):
        cbox(base, "ash_beam", (0.44, 0.42, 7.6), (px, 6.18, 0.0), w3.C_DECK, ch=0.03)
    # Tall gable ridge beam (y = 9.45 m) & 4 pairs of sloped rafters
    cbox(base, "ash_beam", (14.0, 0.46, 0.46), (0.0, 9.45, 0.0), w3.C_DECK_LT, ch=0.03)
    for rx in (-6.4, -2.15, 2.15, 6.4):
        gbeam(base, "ash_beam", (rx, 6.22, -3.85), (rx, 9.45, 0.0), 0.30, w3.C_DECK)
        gbeam(base, "ash_beam", (rx, 6.22, 3.85), (rx, 9.45, 0.0), 0.30, w3.C_DECK)
    # Projecting gable bell beam & diagonal brace standing 0.6 m out past front eave (z = +3.5 -> +4.25!)
    cbox(base, "ash_beam", (0.42, 0.38, 1.85), (0.0, 7.12, 3.62), w3.C_DECK_LT, ch=0.025)
    gbeam(base, "ash_beam", (0.0, 6.22, 3.50), (0.0, 7.10, 4.18), 0.24, w3.C_DECK)
    cbox(base, "cast_bronze", (0.62, 0.24, 0.48), (0.0, 6.94, 4.22), w3.C_BRONZE_DK, ch=0.02)

    # Three lashed weathered linen/ochre sailcloth walls (back -Z, left -X, right +X); +Z LONG SIDE COMPLETELY OPEN!
    w3.canvas_sheet(base, "canvas", (-6.2, 0.32, -3.35), (6.2, 0.32, -3.35), (6.2, 6.08, -3.35), (-6.2, 6.08, -3.35),
                    thick=0.16, sag=0.18, nx=8, nz=4, stripe_v=None, color=w3.C_HD_CANVAS, sag_dir=(0, 0, -1))
    w3.canvas_sheet(base, "canvas", (-6.25, 0.32, -3.35), (-6.25, 0.32, 3.35), (-6.25, 6.08, 3.35), (-6.25, 6.08, -3.35),
                    thick=0.16, sag=0.16, nx=6, nz=4, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE, sag_dir=(-1, 0, 0))
    w3.canvas_sheet(base, "canvas", (6.25, 0.32, 3.35), (6.25, 0.32, -3.35), (6.25, 6.08, -3.35), (6.25, 6.08, 3.35),
                    thick=0.16, sag=0.16, nx=6, nz=4, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE, sag_dir=(1, 0, 0))
    # Pitched sailcloth roof planes with real overhanging thickness
    w3.canvas_sheet(base, "canvas", (-6.95, 6.32, -3.95), (6.95, 6.32, -3.95), (6.95, 9.62, 0.0), (-6.95, 9.62, 0.0),
                    thick=0.22, sag=0.14, nx=8, nz=4, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE, sag_dir=(0, -1, 0))
    w3.canvas_sheet(base, "canvas", (6.95, 6.32, 3.95), (-6.95, 6.32, 3.95), (-6.95, 9.62, 0.0), (6.95, 9.62, 0.0),
                    thick=0.22, sag=0.14, nx=8, nz=4, stripe_v=None, color=w3.C_HD_CANVAS, sag_dir=(0, -1, 0))
    # Bronze lightning ridge cap running full length along roof peak
    cbox(base, "cast_bronze", (13.8, 0.24, 0.42), (0.0, 9.78, 0.0), w3.C_BRONZE_DK, ch=0.03)
    # Bronze corner shackles + clerk's narrow ledger desk tucked flush against back wall (-Z)
    for sx in (-6.4, 6.4):
        w3.shackle(base, (sx, 0.56, 3.5), s=1.35, slot="cast_bronze")
    cbox(base, "ash_beam", (3.8, 0.16, 0.95), (-3.4, 1.32, -2.75), w3.C_DECK, ch=0.02)
    for dx in (-4.9, -1.9):
        cbox(base, "ash_spar", (0.22, 1.10, 0.72), (dx, 0.77, -2.75), w3.C_DECK_DK, ch=0.02)

    # Lamp: warm amber caged beacon hung centered inside the open portal header
    lamp_p = Part("Lamp")
    w3.add_caged_lamp_w3(base, lamp_p, (0.0, 5.65, 3.45), r=0.40, depth=0.28, facing_z=True, cage_slot="cast_bronze")

    # Bell: forged cast-bronze storm bell hung cleanly under projecting gable yoke (0.0, 6.84, 4.22), axis +X!
    bell = Part("Bell")
    gcyl(bell, "cast_bronze", 0.72, 0.36, 1.02, segs=16, at=(0.0, 6.18, 4.22), color=w3.C_BRONZE)
    ring_g(bell, "cast_bronze", 0.58, 0.80, 0.16, segs=16, at=(0.0, 5.68, 4.22), color=w3.C_BRONZE_LT)
    gcyl(bell, "cast_bronze", 0.22, 0.18, 0.32, segs=10, at=(0.0, 6.74, 4.22), color=w3.C_BRONZE_DK)
    gcyl(bell, "cast_bronze", 0.06, 0.06, 1.15, segs=8, at=(0.0, 6.06, 4.22), color=w3.C_BRONZE_DK)
    gcyl(bell, "cast_bronze", 0.14, 0.14, 0.26, segs=8, at=(0.0, 5.50, 4.22), color=w3.C_BRONZE_DK)

    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    w3.finish_pivot(bell, (0.0, 6.84, 4.22), parent=root)
    w3.finish_pivot(lamp_p, (0.0, 5.65, 3.45), parent=root, weather=False)
    return root


def main():
    w3.export_w3(build(), "crown_meter_house", max_tris=12000, max_draws=12)


if __name__ == "__main__":
    main()
