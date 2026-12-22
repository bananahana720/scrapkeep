"""World 3 Enemy Camp #3: anchor_crew — Mooring Capstan (8.0 x 6.0 x 6.0 m).

A wide octagonal mooring capstan crowned with four long bronze-tipped brake levers
that haul an island into line by its braided anchor rope. Ramming the brake lets
the line run out and bends the levers flat.

Nodes (camp_anchor_crew.glb):
  Base (2 draws: deck + rope)
  Part_1 (left-front & right-rear capstan brake levers + lashings)
  Part_2 (right-front & left-rear capstan brake levers + bronze tips)
  Part_3 (top capstan crown cap & striped sailcloth dodger hood)
  Part_4 (port hawse bollard & bronze cleat block)
  Part_5 (starboard hawse roller guide & brake shoe)
  Door (front rope-locker hatch at +Z, pivot at left hinge (-1.1, 1.0, 2.2), axis +Y)
  Spin (waisted capstan drum wound with mooring cable, pivot at (0.0, 2.35, 0.0), axis +Y)
  Lamp (caged amber beacon atop capstan crown)
  Empties: Mouth (0.0, 0.2, 3.8), Smoke (0.0, 6.0, 0.0)

Remains (camp_anchor_crew_remains.glb, <= 2000 T, <= 2 D):
  Smoking low drum stump, four bent brake levers flat on the deck, slack mooring cable.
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
    root = common.empty("camp_anchor_crew")

    base = Part("Base")
    # Wide stepped octagonal pale-ash mooring platform (x in [-3.1, 3.1], z in [-2.8, 2.8])
    gcyl(base, "deck", 3.05, 2.88, 0.42, segs=8, at=(0.0, 0.21, 0.0), color=w3.C_DECK_DK)
    gcyl(base, "deck", 2.48, 2.36, 0.34, segs=8, at=(0.0, 0.56, 0.0), color=w3.C_DECK)
    # Four radial timber outrigger buttresses framing the drum socket
    for k in range(4):
        a = k * math.pi * 0.5 + math.pi * 0.25
        ox, oz = math.cos(a) * 2.15, math.sin(a) * 2.15
        gbeam(base, "deck", (ox * 0.55, 1.38, oz * 0.55), (ox, 0.42, oz), 0.28, w3.C_DECK_LT)
    # Fixed upper pawl ring collar & rear deck wind-screen posts
    ring_g(base, "deck", 1.35, 1.82, 0.28, segs=12, at=(0.0, 0.85, 0.0), color=w3.C_DECK_DK)
    # Heavy anchor rope spooling off front hawse fairlead
    w3.rope_poly(base, "rope", [(1.05, 1.85, 0.85), (1.35, 1.15, 1.85), (0.95, 0.52, 2.65), (-0.45, 0.45, 2.85)], r=0.12, segs=7, color=w3.C_ROPE_DK)
    # Mooring bollards at rear corners
    for sx in (-1.0, 1.0):
        gcyl(base, "deck", 0.26, 0.22, 1.25, segs=8, at=(sx * 2.15, 1.02, -1.65), color=w3.C_DECK_LT)
        w3.rope_coil(base, "rope", (sx * 2.15, 1.12, -1.65), r_major=0.30, r_tube=0.055, turns=3, axis="y")
    # Vertical post supporting the high amber beacon behind the crown
    gbeam(base, "ash_spar", (0.0, 0.72, -1.95), (0.0, 5.52, -1.35), 0.26, w3.C_DECK_DK)
    lamp_p = Part("Lamp")
    w3.add_caged_lamp_w3(base, lamp_p, (0.0, 5.55, -1.12), r=0.30, depth=0.22, facing_z=True, cage_slot="cast_bronze")
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    w3.finish_pivot(lamp_p, (0.0, 5.55, -1.12), parent=root, weather=False)

    # Part_1: Two long opposing capstan brake levers spanning X axis (-3.95 to +3.95!)
    p1 = Part("Part_1")
    for sx in (-1.0, 1.0):
        gbeam(p1, "ash_beam", (sx * 0.95, 3.68, 0.0), (sx * 3.88, 3.92, 0.0), 0.26, w3.C_DECK_LT)
        cbox(p1, "cast_bronze", (0.34, 0.34, 0.34), (sx * 3.85, 3.92, 0.0), w3.C_BRONZE, ch=0.03)
        w3.shackle(p1, (sx * 3.45, 3.68, 0.0), s=1.0, slot="cast_bronze")
    w3.finish_part_com(p1, parent=root)

    # Part_2: Cross pair of brake levers angled obliquely (+Z / -Z out to ±2.95 m)
    p2 = Part("Part_2")
    for sz in (-1.0, 1.0):
        gbeam(p2, "ash_beam", (0.0, 3.68, sz * 0.95), (0.0, 3.92, sz * 2.86), 0.26, w3.C_DECK)
        cbox(p2, "cast_bronze", (0.34, 0.34, 0.34), (0.0, 3.92, sz * 2.84), w3.C_BRONZE, ch=0.03)
    w3.finish_part_com(p2, parent=root)

    # Part_3: Capstan crown drum cap seated firmly on drum top + striped wind-dodger canvas hood over rear arc
    p3 = Part("Part_3")
    gcyl(p3, "cast_bronze", 1.32, 0.96, 0.62, segs=12, at=(0.0, 3.96, 0.0), color=w3.C_BRONZE_DK)
    w3.canvas_sheet(p3, "canvas", (-2.25, 4.10, -2.05), (2.25, 4.10, -2.05), (2.05, 5.25, -0.95), (-2.05, 5.25, -0.95),
                    thick=0.10, sag=-0.18, nx=6, nz=4, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE)
    gbeam(p3, "ash_beam", (0.0, 3.96, -0.35), (0.0, 4.65, -1.48), 0.18, w3.C_DECK_DK)
    w3.finish_part_com(p3, parent=root)

    # Part_4: Port mooring cleat & bronze hawse fairlead arch grounded straight onto the deck pad
    p4 = Part("Part_4")
    cbox(p4, "cast_bronze", (0.58, 1.05, 0.68), (-1.92, 0.88, 1.25), w3.C_BRONZE_DK, ch=0.04)
    gbeam(p4, "cast_bronze", (-2.22, 1.42, 0.92), (-1.62, 1.42, 1.58), 0.16, w3.C_BRONZE_LT)
    w3.finish_part_com(p4, parent=root)

    # Part_5: Starboard hawse guide roller & brake pawl shoe grounded straight onto the deck pad
    p5 = Part("Part_5")
    cbox(p5, "cast_bronze", (0.62, 0.98, 0.72), (1.92, 0.84, 1.18), w3.C_BRONZE_DK, ch=0.04)
    gcyl(p5, "cast_bronze", 0.24, 0.24, 1.08, segs=10, at=(1.92, 0.92, 1.65), color=w3.C_BRONZE_LT)
    w3.finish_part_com(p5, parent=root)

    # Spin: heavy waisted capstan drum wound with thick mooring cable (axle +Y)
    spin = Part("Spin")
    gcyl(spin, "ash_spar", 1.46, 0.98, 1.16, segs=14, at=(0.0, 1.56, 0.0), color=w3.C_DECK_LT)
    gcyl(spin, "ash_spar", 0.92, 0.92, 0.80, segs=14, at=(0.0, 2.48, 0.0), color=w3.C_DECK)
    gcyl(spin, "ash_spar", 0.98, 1.42, 0.96, segs=14, at=(0.0, 3.30, 0.0), color=w3.C_DECK_LT)
    for k in range(8):
        a = k * math.tau / 8
        rx, rz = math.cos(a) * 1.16, math.sin(a) * 1.16
        gbeam(spin, "cast_bronze", (rx * 1.12, 1.18, rz * 1.12), (rx * 0.92, 3.45, rz * 0.92), 0.11, w3.C_BRONZE)
    w3.rope_coil(spin, "tarred_rope", (0.0, 2.38, 0.0), r_major=1.10, r_tube=0.115, turns=6, axis="y", color=w3.C_ROPE)
    w3.finish_pivot(spin, (0.0, 2.35, 0.0), parent=root)

    # Door: hinged bronze-strapped rope locker hatch on +Z base apron (left hinge, axis +Y)
    door = Part("Door")
    cbox(door, "ash_planks", (1.92, 1.48, 0.16), (0.0, 1.16, 2.18), w3.C_DECK_LT, ch=0.025)
    for gy in (0.72, 1.62):
        cbox(door, "cast_bronze", (1.84, 0.14, 0.22), (0.0, gy, 2.22), w3.C_BRONZE_DK, ch=0.015)
    w3.finish_pivot(door, (-0.96, 1.16, 2.18), parent=root)

    w3.empty_g("Mouth", (0.0, 0.2, 3.85), parent=root)
    w3.empty_g("Smoke", (0.0, 5.95, -1.12), parent=root)
    return root


def build_remains():
    w3.setup_w3_slots()
    root = common.empty("camp_anchor_crew_remains")
    base = Part("Base")
    gcyl(base, "ash_planks", 2.95, 2.75, 0.36, segs=8, at=(0.0, 0.18, 0.0), color=w3.C_DECK_DK)
    # Shortened damaged drum stump
    gcyl(base, "ash_spar", 1.38, 0.98, 1.15, segs=12, at=(0.0, 0.90, 0.0), color=w3.C_DECK)
    w3.rope_coil(base, "tarred_rope", (0.0, 0.92, 0.0), r_major=1.18, r_tube=0.10, turns=3, axis="y", color=w3.C_ROPE_DK)
    # Three bent brake levers splayed flat on deck
    for k in range(3):
        a = k * math.pi * 0.5 + 0.18
        gbeam(base, "ash_beam", (math.cos(a) * 0.9, 1.08, math.sin(a) * 0.9),
              (math.cos(a) * 3.45, 0.34, math.sin(a) * 2.55), 0.22, w3.C_DECK_DK)
    # ONE tall bent brake lever jutting sharply upward against the sky (clear landmark from 30 m!)
    gbeam(base, "ash_spar", (-0.65, 1.05, -0.55), (-1.45, 2.48, -1.25), 0.24, w3.C_DECK_LT)
    cbox(base, "cast_bronze", (0.36, 0.36, 0.36), (-1.45, 2.48, -1.25), w3.C_BRONZE, ch=0.03)
    w3.canvas_sheet(base, "canvas", (-1.38, 2.15, -1.20), (-0.42, 1.95, -1.55), (-0.52, 2.42, -1.62), (-1.42, 2.45, -1.22),
                    thick=0.06, sag=0.10, nx=4, nz=2, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE, sag_dir=(0, -1, 0))
    # Slack unspooled hawser draped off front
    w3.rope_poly(base, "tarred_rope", [(1.0, 0.92, 0.4), (1.8, 0.32, 1.6), (0.6, 0.22, 2.65), (-1.4, 0.22, 2.15)], r=0.10, segs=6, color=w3.C_ROPE_LT)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    w3.empty_g("SmokeOut", (-0.55, 1.55, -0.35), parent=root)
    return root


def main():
    whole = build_whole()
    w3.export_w3(whole, "camp_anchor_crew", is_remains=False)
    rem = build_remains()
    w3.export_w3(rem, "camp_anchor_crew_remains", is_remains=True)


if __name__ == "__main__":
    main()
