"""World 3 Enemy Camp #5: gap_net — Gap-Net Loom (9.0 x 7.0 x 4.0 m).

Two tall braced ash-wood loom towers spanning a wide central archway with a heavy
moving comb bar between them and half a woven catch-net curtain hanging out of it.
Smash straight through the threads above 14 m/s to leave two posts and slack thread
you can roll cleanly between.

Nodes (camp_gap_net.glb):
  Base (2 draws: deck + rope)
  Part_1 (half-woven net curtain hanging between the loom towers)
  Part_2 (heavy toothed comb / beater bar suspended between towers)
  Part_3 (top cross-spar & woven cloth tension banner)
  Part_4 (port warp bobbin rack)
  Part_5 (starboard counterweight shuttle box)
  Door (hinged lower net-tension flap inside left-center, pivot at (-1.8, 1.05, 1.48), axis +Y)
  Spin (comb's spoked bronze crank wheel on right tower, pivot at (4.05, 2.35, 0.0), axis +X)
  Lamp (caged amber beacon atop right tower cap)
  Empties: Mouth (0.0, 0.2, 2.85), Smoke (3.65, 7.0, 0.0)

Remains (camp_gap_net_remains.glb, <= 2000 T, <= 2 D):
  Two battered loom posts standing wide apart with slack thread draped aside so the
  ball rolls straight through the middle.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbox, gcyl, gbeam, ring_g, rod_g, g  # noqa: E402
import common  # noqa: E402


def build_whole():
    w3.setup_w3_slots()
    root = common.empty("camp_gap_net")

    base = Part("Base")
    # Two separate footed tower pads spanning X in [-4.5, +4.5] leaving the middle open!
    for sx in (-1.0, 1.0):
        tx = sx * 3.45
        cbox(base, "deck", (2.05, 0.44, 3.85), (tx, 0.22, 0.0), w3.C_DECK_DK, ch=0.04)
        # Tall twin upright loom legs per tower rising to y = 6.65 m
        for sz in (-1.0, 1.0):
            gbeam(base, "deck", (tx, 0.40, sz * 1.45), (tx, 6.65, sz * 0.65), 0.34, w3.C_DECK)
        # Cross tie-beams up the tower legs
        for gy, hz in ((2.1, 1.15), (4.2, 0.90), (6.2, 0.68)):
            cbox(base, "deck", (0.48, 0.28, hz * 2.15), (tx, gy, 0.0), w3.C_DECK_LT, ch=0.025)
        # Rope anchor lashings at corners
        w3.rope_coil(base, "rope", (tx, 0.56, 1.45), r_major=0.22, r_tube=0.042, turns=2, axis="y")
    # Flush low threshold tie-plank buried at y = 0.08 so the ball rolls over effortlessly
    cbox(base, "deck", (5.2, 0.14, 0.95), (0.0, 0.07, 0.0), w3.C_DECK_DK, ch=0.02)
    # Upper spanning crosshead beam locking both towers into one huge portal silhouette
    cbox(base, "deck", (7.85, 0.42, 0.56), (0.0, 6.42, 0.0), w3.C_DECK_LT, ch=0.035)
    # Vertical guide warp threads near left & right tower edges
    for wx in (-2.45, -2.05, -1.65, 1.65, 2.05, 2.45):
        w3.rope_poly(base, "rope", [(wx, 0.20, -0.35), (wx, 3.60, -0.35), (wx, 6.32, -0.15)], r=0.045, segs=5, color=w3.C_ROPE_LT)
    # Caged amber beacon atop right tower
    lamp_p = Part("Lamp")
    w3.add_caged_lamp_w3(base, lamp_p, (3.45, 6.62, 0.72), r=0.28, depth=0.20, facing_z=True, cage_slot="cast_bronze")
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    w3.finish_pivot(lamp_p, (3.45, 6.62, 0.72), parent=root, weather=False)

    # Part_1: Half-woven net curtain hanging down asymmetrically between the towers! (keeps woven `net` texture!)
    p1 = Part("Part_1")
    for vx in (-1.35, -0.90, -0.45, 0.0, 0.45, 0.90, 1.35):
        drop_y = 2.05 if vx < 0.1 else (3.15 if vx < 1.0 else 3.85)
        w3.rope_poly(p1, "net", [(vx, 6.25, -0.10), (vx, (6.25 + drop_y) * 0.5, 0.08), (vx, drop_y, -0.05)], r=0.052, segs=5, color=w3.C_ROPE_LT)
    for hy in (5.65, 4.95, 4.25, 3.55):
        x_hi = 1.45 if hy > 3.9 else 0.95
        w3.rope_sag(p1, "net", (-1.55, hy, 0.02), (x_hi, hy, 0.02), sag=0.14, r=0.050, color=w3.C_ROPE)
    w3.finish_part_com(p1, parent=root)

    # Part_2: Heavy toothed pale-ash comb / beater bar suspended between the loom towers (bronze hangers!)
    p2 = Part("Part_2")
    cbox(p2, "ash_beam", (6.10, 0.48, 0.42), (0.0, 3.45, 0.25), w3.C_DECK_LT, ch=0.03)
    for tx in (-2.4, -1.9, -1.4, -0.9, -0.4, 0.1, 0.6, 1.1, 1.6, 2.1):
        cbox(p2, "ash_spar", (0.12, 0.72, 0.14), (tx, 2.98, 0.25), w3.C_DECK, ch=0.015)
    for sx in (-2.85, 2.85):
        gbeam(p2, "cast_bronze", (sx, 3.45, 0.25), (sx, 6.25, 0.15), 0.12, w3.C_BRONZE_DK)
    w3.finish_part_com(p2, parent=root)

    # Part_3: Top striped sailcloth tension banner spanning above the crosshead
    p3 = Part("Part_3")
    w3.canvas_sheet(p3, "canvas", (-3.15, 6.45, -0.45), (3.15, 6.45, -0.45), (3.05, 6.95, 0.65), (-3.05, 6.95, 0.65),
                    thick=0.095, sag=-0.16, nx=8, nz=3, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE)
    w3.finish_part_com(p3, parent=root)

    # Part_4: Port warp bobbin rack with wound spools
    p4 = Part("Part_4")
    cbox(p4, "ash_spar", (0.72, 2.25, 1.25), (-4.05, 2.45, 0.0), w3.C_DECK_DK, ch=0.03)
    for by in (1.75, 2.45, 3.15):
        w3.rope_cyl_uv(p4, "tarred_rope", 0.24, 0.92, 10, (-4.15, by, 0.0), rot=(math.pi / 2, 0, 0), color=w3.C_ROPE_LT)
    w3.finish_part_com(p4, parent=root)

    # Part_5: Starboard counterweight shuttle box
    p5 = Part("Part_5")
    cbox(p5, "cast_bronze", (0.78, 1.35, 1.05), (3.98, 4.35, -0.25), w3.C_BRONZE_DK, ch=0.03)
    w3.shackle(p5, (3.98, 5.15, -0.25), s=1.15, slot="cast_bronze")
    w3.finish_part_com(p5, parent=root)

    # Spin: spoked bronze crank wheel on outer right tower driving the comb (axle +X, seated into tower!)
    spin = Part("Spin")
    gcyl(spin, "cast_bronze", 0.16, 0.16, 1.05, segs=10, at=(3.75, 2.35, 0.0), rot=(0, math.pi / 2, 0), color=w3.C_BRONZE_DK)
    w3.spoked_wheel(spin, "cast_bronze", (4.05, 2.35, 0.0), axis="x", r_out=1.15, rim_w=0.18, rim_d=0.16, spokes=6, hub_r=0.22, color=w3.C_BRONZE, rim_col=w3.C_BRONZE_LT)
    gbeam(spin, "cast_bronze", (4.22, 2.35, 0.0), (4.22, 3.05, 0.55), 0.12, w3.C_BRONZE_DK)
    w3.finish_pivot(spin, (4.05, 2.35, 0.0), parent=root)

    # Door: hinged lower net-tension gate panel mounted on left tower inner post (hinge (-2.95, 1.08, 0.85), opens +Z)
    door = Part("Door")
    cbox(door, "ash_planks", (1.85, 1.45, 0.14), (-2.02, 1.08, 0.85), w3.C_DECK_LT, ch=0.02)
    for gy in (0.62, 1.54):
        cbox(door, "cast_bronze", (1.82, 0.13, 0.20), (-2.02, gy, 0.89), w3.C_BRONZE_DK, ch=0.015)
    w3.finish_pivot(door, (-2.95, 1.08, 0.85), parent=root)

    w3.empty_g("Mouth", (0.0, 0.2, 2.65), parent=root)
    w3.empty_g("Smoke", (3.45, 6.95, 0.0), parent=root)
    return root


def build_remains():
    w3.setup_w3_slots()
    root = common.empty("camp_gap_net_remains")
    base = Part("Base")
    # Two battered loom posts standing wide apart (middle completely clear to roll through!)
    for sx in (-1.0, 1.0):
        tx = sx * 3.45
        cbox(base, "ash_planks", (1.95, 0.36, 3.65), (tx, 0.18, 0.0), w3.C_DECK_DK, ch=0.03)
        gbeam(base, "ash_spar", (tx, 0.36, -1.05), (tx + sx * 0.18, 3.15, -0.82), 0.32, w3.C_DECK)
        gbeam(base, "ash_spar", (tx, 0.36, 1.05), (tx + sx * 0.10, 2.55, 0.92), 0.30, w3.C_DECK_DK)
        w3.rope_poly(base, "tarred_rope", [(tx, 2.55, -0.78), (tx - sx * 0.45, 1.05, 0.25), (tx - sx * 0.85, 0.08, 1.25)], r=0.085, segs=6, color=w3.C_ROPE_LT)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    w3.empty_g("SmokeOut", (3.45, 3.15, -0.82), parent=root)
    return root


def main():
    whole = build_whole()
    w3.export_w3(whole, "camp_gap_net", is_remains=False)
    rem = build_remains()
    w3.export_w3(rem, "camp_gap_net_remains", is_remains=True)


if __name__ == "__main__":
    main()
