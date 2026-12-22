"""World 3 Enemy Camp #1: line_cutter — Rope Shears (5.0 x 7.0 x 6.0 m).

Gallows frame with one long angled cutting blade poised over a timber chopping block
and a thick tarred rope hanging straight through it. At its foot sits the spoked Spin
rope spool; ramming the spool jams the blade and drops the side-lying reel.

Nodes (camp_line_cutter.glb):
  Base (2 draws: deck + rope)
  Part_1 (rope reel on its own carriage — rolls where hit)
  Part_2 (long angled shear blade + yoke)
  Part_3 (striped sailcloth gallows weather hood)
  Part_4 (side diagonal stay & bronze shackle brace)
  Part_5 (spare coiled rope rack)
  Door (hinged chopping-block hatch at +Z front, pivot at left hinge (-0.95, 1.0, 2.2), axis +Y)
  Spin (spoked rope spool at foot, pivot at (0.0, 1.15, 1.35), axis +X)
  Lamp (caged amber beacon on top crosshead)
  Empties: Mouth (0.0, 0.2, 3.8), Smoke (0.0, 7.0, -0.6)

Remains (camp_line_cutter_remains.glb, <= 2000 T, <= 2 D):
  Chopping block, snapped gallows stumps, dropped jammed blade, reel lying on its side.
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
    root = common.empty("camp_line_cutter")

    base = Part("Base")
    # Decked timber sled frame (footprint 5.0 x 6.0 m, z in [-3.0, +3.0])
    for x in (-2.0, -0.8, 0.8, 2.0):
        cbox(base, "deck", (0.48, 0.34, 5.75), (x, 0.17, 0.0), w3.C_DECK_DK, ch=0.03)
    for z in (-2.4, -0.8, 0.8, 2.4):
        cbox(base, "deck", (4.85, 0.22, 0.42), (0.0, 0.40, z), w3.C_DECK, ch=0.025)
    # Corner lash cleats & rope bindings
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            cbox(base, "deck", (0.34, 0.32, 0.34), (sx * 2.15, 0.56, sz * 2.45), w3.C_DECK_LT, ch=0.02)
            w3.rope_coil(base, "rope", (sx * 2.15, 0.56, sz * 2.45), r_major=0.22, r_tube=0.04, turns=2, axis="y")

    # Tall pale-ash gallows uprights rising to y = 6.6 m
    for sx in (-1.0, 1.0):
        gbeam(base, "deck", (sx * 1.65, 0.38, -0.55), (sx * 1.48, 6.55, -0.55), 0.36, w3.C_DECK)
        # Rear angled kick-struts for unmistakable gallows silhouette
        gbeam(base, "deck", (sx * 1.65, 0.42, -2.55), (sx * 1.52, 5.20, -0.55), 0.26, w3.C_DECK_DK)
        # Side forward cradle leg for spool bearing
        gbeam(base, "deck", (sx * 1.45, 0.42, 2.10), (sx * 1.45, 1.40, 1.35), 0.24, w3.C_DECK)
        gbeam(base, "deck", (sx * 1.45, 0.42, 0.45), (sx * 1.45, 1.40, 1.35), 0.24, w3.C_DECK_DK)
        # Lash collar near top
        w3.rope_coil(base, "rope", (sx * 1.52, 5.20, -0.55), r_major=0.26, r_tube=0.048, turns=3, axis="y")
    # Heavy top crosshead beam & guide groove cheeks
    cbox(base, "deck", (4.55, 0.48, 0.62), (0.0, 6.45, -0.55), w3.C_DECK_LT, ch=0.04)
    cbox(base, "deck", (4.95, 0.24, 0.38), (0.0, 6.78, -0.55), w3.C_DECK_DK, ch=0.03)
    # Lower timber chopping block directly beneath the shear path
    cbox(base, "deck", (2.65, 1.65, 1.55), (0.0, 1.25, -0.55), w3.C_DECK_DK, ch=0.05)
    cbox(base, "deck", (2.85, 0.24, 1.72), (0.0, 2.12, -0.55), w3.C_DECK_LT, ch=0.03)
    # Rear portal apron inside the frame
    cbox(base, "deck", (2.25, 1.95, 0.26), (0.0, 1.38, -1.25), w3.C_DECK_DK, ch=0.02)

    # Thick vertical tarred rope running from overhead pulley straight through the shears to chopping block
    w3.rope_poly(base, "rope", [(0.0, 6.40, -0.15), (0.0, 4.40, -0.15), (0.0, 2.20, -0.15), (0.0, 1.20, 1.20)], r=0.11, segs=8, color=w3.C_ROPE_DK)
    # Tensioned backstay ropes anchoring gallows to rear corners
    for sx in (-1.0, 1.0):
        w3.rope_sag(base, "rope", (sx * 1.48, 6.30, -0.65), (sx * 2.15, 0.60, -2.55), sag=0.12, r=0.055)
        w3.rope_sag(base, "rope", (sx * 1.62, 3.80, -0.55), (sx * 2.20, 0.60, 0.45), sag=0.10, r=0.048)

    # Caged beacon bezel on crosshead front
    lamp_p = Part("Lamp")
    w3.add_caged_lamp_w3(base, lamp_p, (0.0, 6.45, -0.18), r=0.28, depth=0.20, facing_z=True, cage_slot="cast_bronze")
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    w3.finish_pivot(lamp_p, (0.0, 6.45, -0.18), parent=root, weather=False)

    # Part_1: Side-lying/detachable rope reel (rolls where hit!) — rests in cradle at foot-left (-X)
    p1 = Part("Part_1")
    for sy in (-0.38, 0.38):
        w3.spoked_wheel(p1, "deck", (-1.82 + sy * 0.0, 1.15, -1.55 + sy), axis="z", r_out=0.68, rim_w=0.14, rim_d=0.11, spokes=6, hub_r=0.18, color=w3.C_DECK_LT, rim_col=w3.C_DECK_DK, rim_slot="cast_bronze")
    w3.rope_coil(p1, "tarred_rope", (-1.82, 1.15, -1.55), r_major=0.44, r_tube=0.085, turns=4, axis="z", color=w3.C_ROPE_LT)
    w3.finish_part_com(p1, parent=root)

    # Part_2: Long angled bronze guillotine cutting blade suspended inside the gallows!
    p2 = Part("Part_2")
    blade_pts = [(-1.35, -0.45), (1.35, -0.05), (1.35, 0.72), (-1.35, 0.58)]
    from mathutils import Matrix
    m_bl = common.mtx(g(0.0, 4.45, -0.12), (0, 0, 0)) @ Matrix.Rotation(math.pi / 2, 4, "X")
    p2.prism("cast_bronze", blade_pts, 0.16, matrix=m_bl, color=w3.C_BRONZE)
    # Brighter sharpened bevel bar along cutting edge
    gbeam(p2, "cast_bronze", (-1.34, 4.02, -0.12), (1.34, 4.42, -0.12), 0.09, w3.C_BRONZE_LT)
    # Heavy bronze counterweight block bolted to blade top
    cbox(p2, "cast_bronze", (2.82, 0.36, 0.28), (0.0, 5.10, -0.12), w3.C_BRONZE_DK, ch=0.025)
    for bx in (-1.1, -0.4, 0.4, 1.1):
        w3.hex_bolt(p2, "cast_bronze", (bx, 5.10, 0.04), (0, 0, 1), r=0.055, h=0.04)
    w3.shackle(p2, (0.0, 5.45, -0.12), rot=(0, 0, 0), s=1.2, slot="cast_bronze")
    w3.finish_part_com(p2, parent=root)

    # Part_3: Striped sailcloth weather hood sloped off the crosshead
    p3 = Part("Part_3")
    w3.canvas_sheet(p3, "canvas", (-2.25, 6.55, -2.05), (2.25, 6.55, -2.05), (2.15, 6.92, 0.55), (-2.15, 6.92, 0.55),
                    thick=0.10, sag=-0.16, nx=6, nz=4, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE)
    w3.grommet(p3, (-1.95, 6.62, -1.85), rot=(0, 0, 0), slot="cast_bronze", color=w3.C_BRONZE)
    w3.grommet(p3, (1.95, 6.62, -1.85), rot=(0, 0, 0), slot="cast_bronze", color=w3.C_BRONZE)
    w3.finish_part_com(p3, parent=root)

    # Part_4: Right bronze diagonal shear brace & hoist pulley block
    p4 = Part("Part_4")
    gbeam(p4, "cast_bronze", (1.60, 2.25, -0.55), (1.42, 6.10, -0.15), 0.14, w3.C_BRONZE_DK)
    ring_g(p4, "cast_bronze", 0.18, 0.34, 0.16, segs=12, at=(0.0, 5.95, -0.12), rot=(0, math.pi / 2, 0), color=w3.C_BRONZE)
    w3.shackle(p4, (0.0, 6.28, -0.12), s=1.1, slot="cast_bronze")
    w3.finish_part_com(p4, parent=root)

    # Part_5: Spare lashed rope rack on starboard side
    p5 = Part("Part_5")
    cbox(p5, "ash_beam", (0.85, 0.20, 2.40), (1.98, 1.35, -1.55), w3.C_DECK, ch=0.02)
    gbeam(p5, "ash_spar", (1.88, 0.45, -2.45), (1.88, 1.35, -2.45), 0.14, w3.C_DECK_DK)
    gbeam(p5, "ash_spar", (1.88, 0.45, -0.65), (1.88, 1.35, -0.65), 0.14, w3.C_DECK_DK)
    w3.rope_coil(p5, "tarred_rope", (1.98, 1.65, -1.85), r_major=0.38, r_tube=0.07, turns=3, axis="y", color=w3.C_ROPE_LT)
    w3.finish_part_com(p5, parent=root)

    # Spin: spoked rope spool turning at the machine's foot (axle along +X)
    spin = Part("Spin")
    for sx in (-1.20, 1.20):
        w3.spoked_wheel(spin, "ash_beam", (sx, 1.15, 1.35), axis="x", r_out=1.08, rim_w=0.18, rim_d=0.14, spokes=6, hub_r=0.22, color=w3.C_DECK_LT, rim_col=w3.C_BRONZE, rim_slot="cast_bronze")
    w3.rope_cyl_uv(spin, "tarred_rope", 0.64, 2.25, 14, (0.0, 1.15, 1.35), rot=(0, math.pi / 2, 0), color=w3.C_ROPE)
    w3.rope_coil(spin, "tarred_rope", (0.0, 1.15, 1.35), r_major=0.72, r_tube=0.085, turns=7, axis="x", color=w3.C_ROPE_LT)
    w3.finish_pivot(spin, (0.0, 1.15, 1.35), parent=root)

    # Door: hinged hatch in front of chopping block (left vertical hinge at (-0.95, 1.20, 2.42), opens outward +Z)
    door = Part("Door")
    cbox(door, "ash_planks", (1.85, 1.75, 0.16), (0.0, 1.20, 2.42), w3.C_DECK_LT, ch=0.025)
    for gy in (0.65, 1.75):
        cbox(door, "cast_bronze", (1.76, 0.16, 0.22), (0.0, gy, 2.46), w3.C_BRONZE_DK, ch=0.015)
    w3.finish_pivot(door, (-0.95, 1.20, 2.42), parent=root)

    # Empties: Mouth & Smoke
    w3.empty_g("Mouth", (0.0, 0.2, 3.8), parent=root)
    w3.empty_g("Smoke", (0.0, 7.0, -0.55), parent=root)
    return root


def build_remains():
    w3.setup_w3_slots()
    root = common.empty("camp_line_cutter_remains")
    base = Part("Base")
    # Damaged sled frame + chopping block
    for x in (-1.9, 0.0, 1.9):
        cbox(base, "ash_planks", (0.50, 0.28, 5.4), (x, 0.14, 0.0), w3.C_DECK_DK, ch=0.02)
    cbox(base, "ash_planks", (2.6, 1.20, 1.45), (0.0, 0.80, -0.55), w3.C_DECK_DK, ch=0.04)
    # Snapped gallows stumps
    gbeam(base, "ash_spar", (-1.65, 0.28, -0.55), (-1.58, 2.35, -0.50), 0.34, w3.C_DECK)
    gbeam(base, "ash_spar", (1.65, 0.28, -0.55), (1.72, 1.95, -0.68), 0.34, w3.C_DECK)
    # Dropped bronze shear blade jammed UPRIGHT deep into the chopping block (reads sharply at 30 m!)
    from mathutils import Matrix
    blade_pts = [(-0.42, -0.85), (0.38, -0.95), (0.48, 0.95), (-0.30, 1.15)]
    m_bl = common.mtx(g(-0.08, 1.85, -0.52), (0.0, 0.14, -0.18)) @ Matrix.Rotation(math.pi / 2, 4, "X")
    base.prism("cast_bronze", blade_pts, 0.14, matrix=m_bl, color=w3.C_BRONZE)
    gbeam(base, "cast_bronze", (-0.50, 1.05, -0.52), (-0.28, 2.90, -0.52), 0.075, w3.C_BRONZE_LT)
    # Torn rag of striped canvas snagged across the top of the upright blade so it catches the eye at 30 m!
    w3.canvas_sheet(base, "canvas", (-0.38, 2.48, -0.46), (1.35, 2.15, -0.95), (1.18, 2.72, -1.05), (-0.36, 2.92, -0.48),
                    thick=0.07, sag=0.18, nx=5, nz=3, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE, sag_dir=(0, -1, 0))
    # Reel fallen flat on its side seated cleanly on the sled deck (+X)
    w3.spoked_wheel(base, "ash_beam", (1.65, 0.34, 1.35), axis="y", r_out=0.72, rim_w=0.14, rim_d=0.12, spokes=5, hub_r=0.18, color=w3.C_DECK_LT, rim_col=w3.C_BRONZE, rim_slot="cast_bronze")
    w3.rope_coil(base, "tarred_rope", (1.65, 0.44, 1.35), r_major=0.45, r_tube=0.075, turns=2, axis="y", color=w3.C_ROPE)
    # Slack cut rope trailing off the block
    w3.rope_poly(base, "tarred_rope", [(0.0, 1.45, -0.15), (-0.4, 0.70, 0.85), (-1.2, 0.26, 2.15)], r=0.09, segs=6, color=w3.C_ROPE_DK)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    w3.empty_g("SmokeOut", (-0.15, 2.45, -0.55), parent=root)
    return root


def main():
    whole = build_whole()
    w3.export_w3(whole, "camp_line_cutter", is_remains=False)
    rem = build_remains()
    w3.export_w3(rem, "camp_line_cutter_remains", is_remains=True)


if __name__ == "__main__":
    main()
