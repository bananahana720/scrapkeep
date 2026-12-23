"""World 3 Enemy Camp #2: kite_drone — Kite Winch (5.0 x 5.0 x 5.0 m).

A wide open A-frame drum winch with a braided line rising through an angled fairlead
boom into the sky, topped with a taut pennant vane so it reads instantly from 30 m.

Nodes (camp_kite_drone.glb):
  Base (2 draws: deck + rope)
  Part_1 (upper fairlead boom & sheave wheel)
  Part_2 (high striped cloth wind vane / kite tail pennant)
  Part_3 (curved striped sailcloth drum weather hood)
  Part_4 (port brake cheek & bronze cleat)
  Part_5 (starboard guide roller arm)
  Door (front access hatch below drum, pivot at top edge (0.0, 1.65, 2.02), axis +X)
  Spin (wide grooved winch drum wound with rope, pivot at (0.0, 1.45, 0.15), axis +X)
  Lamp (caged amber beacon atop rear fairlead post)
  Empties: Mouth (0.0, 0.2, 3.2), Smoke (0.0, 5.0, -0.35)

Remains (camp_kite_drone_remains.glb, <= 2000 T, <= 2 D):
  Bare drum on low skids, snapped fairlead stub, loose coils of rope draped across it.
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
    root = common.empty("camp_kite_drone")

    base = Part("Base")
    # Wide low deck skid frame (5.0 x 5.0 m)
    for x in (-2.05, 0.0, 2.05):
        cbox(base, "deck", (0.50, 0.34, 4.70), (x, 0.17, 0.0), w3.C_DECK_DK, ch=0.03)
    for z in (-2.0, -0.7, 0.7, 2.0):
        cbox(base, "deck", (4.70, 0.22, 0.44), (0.0, 0.38, z), w3.C_DECK, ch=0.025)
    # Four splayed A-frame legs supporting the wide winch axle at y = 1.45
    for sx in (-1.0, 1.0):
        gbeam(base, "deck", (sx * 1.95, 0.40, -1.55), (sx * 1.65, 1.55, 0.15), 0.28, w3.C_DECK)
        gbeam(base, "deck", (sx * 1.95, 0.40, 1.65), (sx * 1.65, 1.55, 0.15), 0.28, w3.C_DECK_LT)
        cbox(base, "deck", (0.42, 0.46, 0.54), (sx * 1.65, 1.45, 0.15), w3.C_DECK_DK, ch=0.03)
        # Rope anchor lashings at corners
        w3.rope_coil(base, "rope", (sx * 1.95, 0.58, -1.55), r_major=0.20, r_tube=0.038, turns=2, axis="y")
    # Taut diagonal tie-down lines from fairlead base to skids
    for sx in (-1.0, 1.0):
        w3.rope_sag(base, "rope", (sx * 1.65, 1.60, 0.15), (sx * 2.10, 0.55, -2.05), sag=0.06, r=0.048)
    # Vertical kite tether line rising up to top of silhouette (y = 5.0)
    w3.rope_poly(base, "rope", [(0.0, 2.35, 0.25), (0.0, 3.65, -0.35), (0.0, 4.98, -0.60)], r=0.068, segs=6, color=w3.C_ROPE_LT)

    # Caged amber beacon seated at rear crossbeam
    lamp_p = Part("Lamp")
    w3.add_caged_lamp_w3(base, lamp_p, (0.0, 2.55, -1.10), r=0.25, depth=0.18, facing_z=True, cage_slot="cast_bronze")
    cbox(base, "ash_beam", (3.65, 0.28, 0.34), (0.0, 2.32, -1.10), w3.C_DECK_DK, ch=0.025)
    for sx in (-1.0, 1.0):
        gbeam(base, "ash_spar", (sx * 1.65, 1.45, 0.15), (sx * 1.65, 2.32, -1.10), 0.22, w3.C_DECK)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    w3.finish_pivot(lamp_p, (0.0, 2.55, -1.10), parent=root, weather=False)

    # Part_1: Angled fairlead boom & overhead kite sheave wheel
    p1 = Part("Part_1")
    for sx in (-0.36, 0.36):
        gbeam(p1, "ash_spar", (sx, 2.28, -1.08), (sx * 0.45, 4.32, -0.45), 0.18, w3.C_DECK_LT)
    w3.spoked_wheel(p1, "cast_bronze", (0.0, 4.32, -0.42), axis="x", r_out=0.52, rim_w=0.11, rim_d=0.14, spokes=5, hub_r=0.14, color=w3.C_BRONZE, rim_col=w3.C_BRONZE_LT)
    w3.shackle(p1, (0.0, 4.78, -0.45), s=1.0, slot="cast_bronze")
    w3.finish_part_com(p1, parent=root)

    # Part_2: High fluttering wind-kite pennant / diamond sail vane at boom tip (iconic kite-winch silhouette!)
    p2 = Part("Part_2")
    gbeam(p2, "ash_spar", (0.0, 4.18, -0.45), (0.0, 4.92, -0.45), 0.09, w3.C_DECK_DK)
    w3.canvas_sheet(p2, "canvas", (0.0, 4.25, -0.45), (1.75, 4.48, -1.15), (1.65, 4.88, -1.05), (0.0, 4.90, -0.45),
                    thick=0.075, sag=0.14, nx=5, nz=3, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE, sag_dir=(0, 0, 1))
    w3.finish_part_com(p2, parent=root)

    # Part_3: Curved striped sailcloth weather canopy protecting the drum back half
    p3 = Part("Part_3")
    w3.canvas_sheet(p3, "canvas", (-1.95, 2.65, -1.55), (1.95, 2.65, -1.55), (1.95, 3.05, 0.55), (-1.95, 3.05, 0.55),
                    thick=0.09, sag=-0.22, nx=6, nz=4, stripe_v=None, color=w3.C_HD_CANVAS)
    for sx in (-1.0, 1.0):
        gbeam(p3, "ash_spar", (sx * 1.80, 1.65, 0.15), (sx * 1.80, 2.98, 0.50), 0.12, w3.C_DECK_DK)
    w3.finish_part_com(p3, parent=root)

    # Part_4: Port bronze brake cheek & cleat lever
    p4 = Part("Part_4")
    ring_g(p4, "cast_bronze", 0.92, 1.24, 0.18, segs=16, at=(-1.50, 1.45, 0.15), rot=(0, math.pi / 2, 0), color=w3.C_BRONZE_DK)
    gbeam(p4, "ash_beam", (-1.62, 1.45, 0.95), (-1.92, 2.55, 1.55), 0.11, w3.C_DECK_LT)
    cbox(p4, "cast_bronze", (0.28, 0.18, 0.85), (-1.85, 0.65, 1.25), w3.C_BRONZE, ch=0.02)
    w3.finish_part_com(p4, parent=root)

    # Part_5: Starboard guide roller frame
    p5 = Part("Part_5")
    gbeam(p5, "ash_beam", (1.65, 1.45, 0.15), (2.25, 1.95, 0.95), 0.16, w3.C_DECK)
    gcyl(p5, "cast_bronze", 0.22, 0.22, 0.95, segs=10, at=(2.18, 1.95, 0.95), rot=(0, 0, math.pi / 2), color=w3.C_BRONZE_LT)
    w3.finish_part_com(p5, parent=root)

    # Spin: wide grooved drum wound with braided kite line (axle +X)
    spin = Part("Spin")
    for sx in (-1.30, 1.30):
        w3.spoked_wheel(spin, "ash_beam", (sx, 1.45, 0.15), axis="x", r_out=1.18, rim_w=0.18, rim_d=0.15, spokes=6, hub_r=0.25, color=w3.C_DECK_LT, rim_col=w3.C_BRONZE, rim_slot="cast_bronze")
    w3.rope_cyl_uv(spin, "tarred_rope", 0.72, 2.45, 14, (0.0, 1.45, 0.15), rot=(0, math.pi / 2, 0), color=w3.C_ROPE_DK)
    w3.rope_coil(spin, "tarred_rope", (0.0, 1.45, 0.15), r_major=0.82, r_tube=0.095, turns=8, axis="x", color=w3.C_ROPE_LT)
    w3.finish_pivot(spin, (0.0, 1.45, 0.15), parent=root)

    # Door: front hinged protective panel on drum front (top hinge at (0.0, 1.65, 1.95), opens forward +Z)
    door = Part("Door")
    cbox(door, "ash_planks", (2.15, 1.25, 0.14), (0.0, 1.02, 1.95), w3.C_DECK_LT, ch=0.02)
    for sx in (-0.82, 0.82):
        cbox(door, "cast_bronze", (0.18, 1.16, 0.20), (sx, 1.02, 1.99), w3.C_BRONZE_DK, ch=0.015)
    w3.finish_pivot(door, (0.0, 1.65, 1.95), parent=root)

    w3.empty_g("Mouth", (0.0, 0.2, 3.2), parent=root)
    w3.empty_g("Smoke", (0.0, 4.95, -0.45), parent=root)
    return root


def build_remains():
    w3.setup_w3_slots()
    root = common.empty("camp_kite_drone_remains")
    base = Part("Base")
    for x in (-1.9, 0.0, 1.9):
        cbox(base, "ash_planks", (0.48, 0.30, 4.5), (x, 0.15, 0.0), w3.C_DECK_DK, ch=0.02)
    # Bare wooden drum on low cradle stubs
    for sx in (-1.35, 1.35):
        cbox(base, "ash_spar", (0.34, 1.35, 0.45), (sx, 0.78, 0.15), w3.C_DECK_DK, ch=0.02)
        w3.spoked_wheel(base, "ash_beam", (sx * 0.9, 0.92, 0.15), axis="x", r_out=0.92, rim_w=0.14, rim_d=0.14, spokes=5, hub_r=0.20, color=w3.C_DECK_LT, rim_col=w3.C_BRONZE, rim_slot="cast_bronze")
    gcyl(base, "ash_beam", 0.56, 0.56, 2.25, segs=12, at=(0.0, 0.92, 0.15), rot=(0, math.pi / 2, 0), color=w3.C_DECK)
    # Snapped fairlead stub
    gbeam(base, "ash_spar", (-0.32, 0.32, -1.05), (-0.18, 1.78, -0.78), 0.22, w3.C_DECK_DK)
    # Loose unspooled kite line draped across drum and deck
    w3.rope_poly(base, "tarred_rope", [(-0.8, 1.50, 0.15), (-0.2, 1.55, 0.65), (0.4, 0.45, 1.45), (1.35, 0.22, 1.75), (1.85, 0.22, 0.45)], r=0.08, segs=6, color=w3.C_ROPE_LT)
    w3.rope_coil(base, "tarred_rope", (-0.85, 0.36, 1.38), r_major=0.45, r_tube=0.075, turns=2, axis="y", color=w3.C_ROPE)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)

    # LineWave: loose kite line waving up into the sky with a torn pennant rag so players spot the wreck at 30 m!
    wave = Part("LineWave")
    w3.rope_poly(wave, "tarred_rope", [(-0.18, 1.72, -0.78), (-0.05, 2.65, -0.92), (0.35, 3.45, -1.25), (0.85, 4.10, -1.55)], r=0.068, segs=6, color=w3.C_ROPE_DK)
    w3.canvas_sheet(wave, "canvas", (0.42, 3.35, -1.28), (1.68, 3.68, -1.78), (1.42, 4.12, -1.82), (0.58, 3.92, -1.42),
                    thick=0.065, sag=0.14, nx=4, nz=2, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE, sag_dir=(0, 0, 1))
    w3.finish_pivot(wave, (-0.18, 1.72, -0.78), parent=root)

    w3.empty_g("SmokeOut", (-0.18, 1.85, -0.78), parent=root)
    return root


def main():
    whole = build_whole()
    w3.export_w3(whole, "camp_kite_drone", is_remains=False)
    rem = build_remains()
    w3.export_w3(rem, "camp_kite_drone_remains", is_remains=True)


if __name__ == "__main__":
    main()
