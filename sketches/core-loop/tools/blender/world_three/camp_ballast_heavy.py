"""World 3 Enemy Camp #4: ballast_heavy — Ballast Crane (7.0 x 9.0 x 5.0 m).

A tall braced jib crane holding two slatted stone ballast baskets hanging on braided
cables over the edges of a weavers' deck. Ramming its foot drops the jib forward as
a solid 3.4 m wide ramp flush with the ground at +Z.

Nodes (camp_ballast_heavy.glb):
  Base (2 draws: deck + rope)
  Part_1 (port hanging stone ballast basket + sling ropes)
  Part_2 (starboard hanging stone ballast basket + sling ropes)
  Part_3 (jib crown pulley head & tension stays)
  Part_4 (striped sailcloth counter-sail banner)
  Part_5 (bronze ratchet box & guide cleat)
  Door (front hoist-guard flap, pivot at top edge (0.0, 1.85, 1.85), axis +X)
  Spin (large spoked bronze hoist wheel at crane foot, pivot at (0.0, 1.65, 1.25), axis +X)
  Lamp (caged amber beacon atop crane kingpost)
  Empties: Mouth (0.0, 0.2, 3.2), Smoke (0.0, 9.0, 0.0)

Remains (camp_ballast_heavy_remains.glb, <= 2000 T, <= 2 D):
  Jib lies forward as a plain 3.4 m wide ash-plank ramp: y=0.0 at front +Z (+3.2) rising
  to y=1.55 at back -Z (-2.4), with one tipped stone basket off to the side (+X).
  Empties: RampLow (0.0, 0.0, 3.2), RampHigh (0.0, 1.55, -2.4).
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
    root = common.empty("camp_ballast_heavy")

    base = Part("Base")
    # Solid wide pale-ash ballast crane deck pad (x in [-2.6, 2.6], z in [-2.3, 2.3])
    cbox(base, "deck", (5.10, 0.42, 4.45), (0.0, 0.21, 0.0), w3.C_DECK_DK, ch=0.04)
    # Braced kingpost tower rising steeply to y = 8.4 m
    for sx in (-1.0, 1.0):
        gbeam(base, "deck", (sx * 1.45, 0.40, -0.85), (sx * 0.58, 8.25, -0.35), 0.34, w3.C_DECK)
        # Rear angled kick-legs & forward hoist-wheel cheeks
        gbeam(base, "deck", (sx * 1.85, 0.40, -2.05), (sx * 0.78, 5.40, -0.55), 0.26, w3.C_DECK_DK)
        gbeam(base, "deck", (sx * 1.45, 0.40, 1.85), (sx * 1.18, 2.25, 1.25), 0.26, w3.C_DECK_LT)
    # Horizontal diagonal ladder rungs across the kingpost tower
    for gy, hw in ((2.6, 1.18), (4.3, 0.96), (6.0, 0.76), (7.6, 0.60)):
        cbox(base, "deck", (hw * 2.0, 0.22, 0.32), (0.0, gy, -0.58 + (gy / 8.2) * 0.22), w3.C_DECK_LT, ch=0.02)
    # Wide tilted cross-jib spar spanning X (-3.40 to +3.40) at y = 7.6 m!
    gbeam(base, "deck", (-3.35, 7.30, -0.15), (3.35, 7.90, -0.15), 0.36, w3.C_DECK_LT)
    gbeam(base, "deck", (-2.65, 6.20, -0.22), (0.0, 7.62, -0.15), 0.22, w3.C_DECK_DK)
    gbeam(base, "deck", (2.65, 6.55, -0.22), (0.0, 7.62, -0.15), 0.22, w3.C_DECK_DK)
    # Tension stays up from jib arms to top mast cap
    w3.rope_sag(base, "rope", (-3.15, 7.42, -0.15), (0.0, 8.75, -0.35), sag=0.08, r=0.065)
    w3.rope_sag(base, "rope", (3.15, 7.98, -0.15), (0.0, 8.75, -0.35), sag=0.08, r=0.065)
    # Rear anchor rope tie-downs
    for sx in (-1.0, 1.0):
        w3.rope_sag(base, "rope", (sx * 0.58, 7.80, -0.35), (sx * 2.15, 0.50, -2.05), sag=0.14, r=0.055)
    # Kingpost mast finial post & caged amber beacon
    gcyl(base, "ash_spar", 0.28, 0.22, 0.90, segs=8, at=(0.0, 8.55, -0.35), color=w3.C_DECK_DK)
    lamp_p = Part("Lamp")
    w3.add_caged_lamp_w3(base, lamp_p, (0.0, 8.35, 0.08), r=0.28, depth=0.20, facing_z=True, cage_slot="cast_bronze")
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    w3.finish_pivot(lamp_p, (0.0, 8.35, 0.08), parent=root, weather=False)

    # Part_1: Port hanging stone ballast basket + taut sling cables (unmistakable silhouette!)
    p1 = Part("Part_1")
    w3.stone_basket(p1, (-2.62, 3.65, -0.15), r_top=0.84, r_bot=0.62, h=1.18, seed=11, slot="ash_spar", hoop_slot="cast_bronze")
    for k in range(4):
        a = k * math.pi * 0.5 + math.pi * 0.25
        w3.rope_poly(p1, "tarred_rope", [(-2.62 + math.cos(a) * 0.72, 4.78, -0.15 + math.sin(a) * 0.72),
                                  (-2.62 + math.cos(a) * 0.08, 7.18, -0.15 + math.sin(a) * 0.08)], r=0.048, segs=6)
    w3.finish_part_com(p1, parent=root)

    # Part_2: Starboard hanging stone ballast basket (higher offset for dynamic balance read!)
    p2 = Part("Part_2")
    w3.stone_basket(p2, (2.62, 4.45, -0.15), r_top=0.84, r_bot=0.62, h=1.18, seed=23, slot="ash_spar", hoop_slot="cast_bronze")
    for k in range(4):
        a = k * math.pi * 0.5 + math.pi * 0.25
        w3.rope_poly(p2, "tarred_rope", [(2.62 + math.cos(a) * 0.72, 5.58, -0.15 + math.sin(a) * 0.72),
                                  (2.62 + math.cos(a) * 0.08, 7.72, -0.15 + math.sin(a) * 0.08)], r=0.048, segs=6)
    w3.finish_part_com(p2, parent=root)

    # Part_3: Jib crown bronze pulley block & twin sheaves
    p3 = Part("Part_3")
    cbox(p3, "cast_bronze", (1.65, 0.52, 0.65), (0.0, 8.20, -0.25), w3.C_BRONZE_DK, ch=0.03)
    for sx in (-0.52, 0.52):
        w3.spoked_wheel(p3, "cast_bronze", (sx, 8.05, -0.15), axis="z", r_out=0.42, rim_w=0.09, rim_d=0.14, spokes=5, hub_r=0.12, color=w3.C_BRONZE, rim_col=w3.C_BRONZE_LT)
    w3.finish_part_com(p3, parent=root)

    # Part_4: Striped sailcloth stabilizer pennant streaming from upper mast
    p4 = Part("Part_4")
    w3.canvas_sheet(p4, "canvas", (-0.65, 6.20, -0.45), (0.65, 6.20, -0.45), (0.55, 7.55, -1.65), (-0.55, 7.55, -1.65),
                    thick=0.085, sag=0.16, nx=5, nz=4, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE, sag_dir=(0, 0, -1))
    w3.finish_part_com(p4, parent=root)

    # Part_5: Side bronze ratchet gear box & counterweight cleat grounded on deck pad
    p5 = Part("Part_5")
    cbox(p5, "cast_bronze", (0.85, 1.05, 1.15), (1.72, 0.88, 0.35), w3.C_BRONZE_DK, ch=0.03)
    gbeam(p5, "ash_beam", (1.85, 1.40, 0.65), (2.25, 2.25, 0.95), 0.12, w3.C_DECK_LT)
    w3.finish_part_com(p5, parent=root)

    # Spin: large spoked bronze hoist wheel at crane foot (axle +X)
    spin = Part("Spin")
    w3.spoked_wheel(spin, "cast_bronze", (-1.12, 1.65, 1.25), axis="x", r_out=1.22, rim_w=0.20, rim_d=0.18, spokes=6, hub_r=0.24, color=w3.C_BRONZE, rim_col=w3.C_BRONZE_LT)
    w3.spoked_wheel(spin, "cast_bronze", (1.12, 1.65, 1.25), axis="x", r_out=1.22, rim_w=0.20, rim_d=0.18, spokes=6, hub_r=0.24, color=w3.C_BRONZE, rim_col=w3.C_BRONZE_LT)
    w3.rope_cyl_uv(spin, "tarred_rope", 0.56, 2.15, 12, (0.0, 1.65, 1.25), rot=(0, math.pi / 2, 0), color=w3.C_ROPE)
    w3.rope_coil(spin, "tarred_rope", (0.0, 1.65, 1.25), r_major=0.66, r_tube=0.085, turns=6, axis="x", color=w3.C_ROPE_LT)
    w3.finish_pivot(spin, (0.0, 1.65, 1.25), parent=root)

    # Door: hinged front hoist guard flap (top hinge at (0.0, 1.85, 1.98), opens forward +Z)
    door = Part("Door")
    cbox(door, "ash_planks", (1.92, 1.45, 0.15), (0.0, 1.12, 1.98), w3.C_DECK_LT, ch=0.025)
    for sx in (-0.72, 0.72):
        cbox(door, "cast_bronze", (0.16, 1.38, 0.21), (sx, 1.12, 2.02), w3.C_BRONZE_DK, ch=0.015)
    w3.finish_pivot(door, (0.0, 1.85, 1.98), parent=root)

    w3.empty_g("Mouth", (0.0, 0.2, 3.3), parent=root)
    w3.empty_g("Smoke", (0.0, 9.0, -0.35), parent=root)
    return root


def build_remains():
    w3.setup_w3_slots()
    root = common.empty("camp_ballast_heavy_remains")
    base = Part("Base")
    # Plain solid ash-plank ramp sloping cleanly from y=0.0 at +Z (+3.2) to y=1.55 at -Z (-2.4), width 3.4 m!
    pts = [(3.20, 0.0), (3.20, 0.12), (-2.40, 1.55), (-2.40, 0.0)]
    from mathutils import Matrix
    m_r = common.mtx(g(0.0, 0.0, 0.0), (0, math.pi / 2, 0))
    # Build directly in Godot coordinates via slab_quad / prism for exact orientation:
    # Local x -> Godot +X, local y -> Godot +Z (len), local z -> Godot +Y (height)
    # Easiest exact ramp block: extruded profile in (z, y) extruded along X width 3.4 m
    outline = [(-2.40, 0.0), (3.20, 0.0), (3.20, 0.06), (-2.40, 1.55)]
    # Rotate outline (z_g, y_g) into Blender (x_b=x_g, y_b=-z_g, z_b=y_g)
    vs_l = [base.bm.verts.new((-1.70, -zg, yg)) for zg, yg in outline]
    vs_r = [base.bm.verts.new((1.70, -zg, yg)) for zg, yg in outline]
    f_l = base.bm.faces.new(list(reversed(vs_l)))
    f_r = base.bm.faces.new(vs_r)
    fs = [f_l, f_r]
    for i in range(4):
        j = (i + 1) % 4
        fs.append(base.bm.faces.new((vs_l[i], vs_l[j], vs_r[j], vs_r[i])))
    base.paint(fs, "ash_planks", w3.C_DECK)
    # Side curb trim bars outside the 3.4 m lane (at x = +-1.78) so slope stays unobstructed
    for sx in (-1.0, 1.0):
        gbeam(base, "ash_beam", (sx * 1.78, 0.08, 3.10), (sx * 1.78, 1.58, -2.35), 0.16, w3.C_DECK_DK)
    # Tipped stone ballast basket resting completely clear of the ramp (+X side!) grounded at y=0
    w3.stone_basket(base, (2.65, 0.0, 0.45), r_top=0.72, r_bot=0.55, h=0.95, seed=31, slot="ash_spar", hoop_slot="cast_bronze")
    # Slack hoist cable draped along the far edge
    w3.rope_poly(base, "tarred_rope", [(-1.82, 0.90, 0.15), (-2.25, 0.28, 1.35), (-2.15, 0.16, 2.55)], r=0.08, segs=6)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)

    w3.empty_g("RampLow", (0.0, 0.0, 3.20), parent=root)
    w3.empty_g("RampHigh", (0.0, 1.55, -2.40), parent=root)
    w3.empty_g("SmokeOut", (2.65, 1.15, 0.45), parent=root)
    return root


def main():
    whole = build_whole()
    w3.export_w3(whole, "camp_ballast_heavy", is_remains=False)
    rem = build_remains()
    w3.export_w3(rem, "camp_ballast_heavy_remains", is_remains=True)


if __name__ == "__main__":
    main()
