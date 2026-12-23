"""Crown breakable #3: crown_meter_cabinet (1.4 x 3.0 x 1.0 m).

A tall storm-clerk's glass-front meter cabinet with one big brass-rimmed dial that jumps
at each strike. `Needle` pivots on its dial pin (0, 2.02, 0.44), axis +Z; `Glass` is its own
separate glazed front pane. `_broken`: bent open door, skewed lean, ledger papers hanging out.

Outputs:
  assets/models/world_three/crown_meter_cabinet.glb
  assets/models/world_three/crown_meter_cabinet_broken.glb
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
    root = common.empty("crown_meter_cabinet")

    base = Part("Base")
    # Four cast-bronze corner feet lifting the ash cabinet cleanly off damp decks
    for sx in (-0.54, 0.54):
        for sz in (-0.36, 0.36):
            cbox(base, "cast_bronze", (0.20, 0.22, 0.20), (sx, 0.11, sz), w3.C_BRONZE_DK, ch=0.02)
    # Recessed wooden cabinet carcass (back, left, right, bottom, top — deep real interior!)
    cbox(base, "ash_planks", (1.34, 2.48, 0.14), (0.0, 1.46, -0.38), w3.C_DECK_DK, ch=0.02)
    for sx in (-0.61, 0.61):
        cbox(base, "ash_spar", (0.14, 2.48, 0.86), (sx, 1.46, -0.02), w3.C_DECK, ch=0.02)
    cbox(base, "ash_beam", (1.36, 0.16, 0.88), (0.0, 0.30, -0.02), w3.C_DECK_DK, ch=0.02)
    cbox(base, "ash_beam", (1.42, 0.20, 0.98), (0.0, 2.74, 0.01), w3.C_DECK_LT, ch=0.03)
    # Sloped weather hood cap & cast-bronze lightning fin
    cbox(base, "cast_bronze", (1.40, 0.10, 0.94), (0.0, 2.86, 0.0), w3.C_BRONZE_DK, ch=0.02, rot=(0.06, 0, 0))
    gcyl(base, "cast_bronze", 0.08, 0.04, 0.26, segs=6, at=(0.0, 2.90, -0.15), color=w3.C_BRONZE_LT)
    # Interior lower shelf & folded ledger stack
    cbox(base, "ash_beam", (1.08, 0.09, 0.66), (0.0, 1.18, -0.04), w3.C_DECK_DK, ch=0.01)
    cbox(base, "canvas", (0.72, 0.26, 0.44), (-0.12, 0.52, -0.06), w3.C_CANVAS, ch=0.02)
    cbox(base, "canvas", (0.58, 0.18, 0.40), (0.18, 0.72, -0.08), w3.C_CANVAS_DK, ch=0.02)
    # Big round recessed meter dial face + cast-bronze bezel & tick studs (clearly readable from 30 m!)
    gcyl(base, "canvas", 0.44, 0.44, 0.10, segs=18, at=(0.0, 2.02, 0.22), rot=(math.pi / 2, 0, 0), color=(0.94, 0.91, 0.84))
    ring_g(base, "cast_bronze", 0.40, 0.50, 0.16, segs=18, at=(0.0, 2.02, 0.27), rot=(math.pi / 2, 0, 0), color=w3.C_BRONZE)
    for k in range(9):
        a = math.radians(-120 + k * 30)
        tx = math.sin(a) * 0.34
        ty = 2.02 + math.cos(a) * 0.34
        cbox(base, "cast_bronze", (0.04, 0.08, 0.05), (tx, ty, 0.29), w3.C_BRONZE_DK if k < 6 else w3.C_HD_IRON, ch=0.004)
    # Right-side bronze lock hasp & hinges
    cbox(base, "cast_bronze", (0.09, 0.24, 0.08), (0.56, 1.44, 0.44), w3.C_BRONZE_LT, ch=0.01)
    for hy in (0.68, 2.28):
        cbox(base, "cast_bronze", (0.09, 0.16, 0.10), (-0.61, hy, 0.42), w3.C_BRONZE_DK, ch=0.01)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)

    # Needle: dial pointer pivoted cleanly at center pin (0.0, 2.02, 0.34), rotates around +Z!
    needle = Part("Needle")
    gbeam(needle, "cast_bronze", (0.0, 2.02, 0.34), (-0.18, 2.30, 0.34), 0.055, w3.C_HD_IRON_HI)
    gcyl(needle, "cast_bronze", 0.075, 0.075, 0.09, segs=10, at=(0.0, 2.02, 0.34), rot=(math.pi / 2, 0, 0), color=w3.C_BRONZE_DK)
    w3.finish_pivot(needle, (0.0, 2.02, 0.34), parent=root)

    # Glass: front glazed pane seated inside bezel frame
    glass = Part("Glass")
    cbox(glass, "glass", (1.06, 2.18, 0.05), (0.0, 1.48, 0.41), (0.80, 0.90, 0.96), ch=0.005)
    w3.finish_pivot(glass, (0.0, 1.48, 0.41), parent=root, weather=False)
    return root


def build_broken():
    w3.setup_w3_slots()
    root = common.empty("crown_meter_cabinet_broken")
    base = Part("Base")
    for sx in (-0.54, 0.54):
        for sz in (-0.36, 0.36):
            cbox(base, "cast_bronze", (0.20, 0.20, 0.20), (sx, 0.10, sz), w3.C_BRONZE_DK, ch=0.02)
    # Slightly skewed damaged cabinet carcass
    cbox(base, "ash_planks", (1.34, 2.38, 0.14), (0.0, 1.38, -0.36), w3.C_DECK_DK, ch=0.02, rot=(0.05, 0.0, -0.06))
    for sx in (-0.61, 0.61):
        cbox(base, "ash_spar", (0.14, 2.38, 0.84), (sx, 1.38, -0.02), w3.C_DECK_DK, ch=0.02, rot=(0.04, 0.0, -0.06))
    cbox(base, "ash_beam", (1.36, 0.16, 0.88), (0.0, 0.28, -0.02), w3.C_DECK_DK, ch=0.02)
    cbox(base, "ash_beam", (1.42, 0.20, 0.98), (0.08, 2.64, 0.01), w3.C_DECK, ch=0.03, rot=(0.04, 0.0, -0.09))
    # Cracked skewed dial face + limp downward bent needle
    gcyl(base, "canvas", 0.42, 0.42, 0.10, segs=16, at=(0.06, 1.96, 0.22), rot=(math.pi / 2, 0, -0.08), color=w3.C_CANVAS_DK)
    ring_g(base, "cast_bronze", 0.38, 0.48, 0.14, segs=16, at=(0.06, 1.96, 0.27), rot=(math.pi / 2, 0, -0.08), color=w3.C_BRONZE_DK)
    gbeam(base, "cast_bronze", (0.06, 1.96, 0.34), (0.14, 1.62, 0.36), 0.055, w3.C_HD_IRON_DK)
    # Bent open front wooden door swung outward (-X hinge anchored cleanly into cabinet frame!)
    gbeam(base, "ash_beam", (-0.61, 2.38, 0.36), (-1.18, 2.32, 0.85), 0.15, w3.C_DECK)
    gbeam(base, "ash_beam", (-0.61, 0.36, 0.36), (-1.18, 0.32, 0.85), 0.15, w3.C_DECK)
    gbeam(base, "ash_spar", (-1.18, 0.32, 0.85), (-1.18, 2.32, 0.85), 0.15, w3.C_DECK_LT)
    # Cream ledger sheets hanging & spilling out onto the deck floor
    w3.canvas_sheet(base, "canvas", (-0.36, 0.42, 0.28), (0.18, 0.36, 0.36), (0.28, 1.18, 0.14), (-0.28, 1.24, 0.12),
                    thick=0.04, sag=0.14, nx=4, nz=3, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE, sag_dir=(0, 0, 1))
    w3.canvas_sheet(base, "canvas", (0.05, 0.04, 0.56), (0.58, 0.04, 0.48), (0.48, 0.06, 0.92), (-0.06, 0.05, 0.88),
                    thick=0.03, sag=0.02, nx=3, nz=2, color=w3.C_CANVAS, sag_dir=(0, 1, 0))
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def main():
    w3.export_w3(build_whole(), "crown_meter_cabinet", max_tris=6000, max_draws=10)
    w3.export_w3(build_broken(), "crown_meter_cabinet_broken", is_remains=True, max_tris=3000, max_draws=8)


if __name__ == "__main__":
    main()
