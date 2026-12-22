"""Camp people piece 3: seat_tarn.glb — Tarn's corner (tiger: small stool mended with brass + stapled teacup).

Contains:
  - A heavy wooden workshop stool, much too small for a tiger, slightly bowed,
    with brass mending straps/cuffs riveted around a cracked leg and seat rim.
  - A riveted brass cup-ring bracket right beside the seat ("never spills").
  - A small ceramic teacup resting inside the ring, showing a crack stitched with shiny brass staples!
Target: 300 to 2,000 triangles.
"""

import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import people_kit as pk  # noqa: E402


def build_seat_tarn():
    pk.reset_scene()
    p = pk.CampPart("seat_tarn")

    # Small heavy round-topped stool (~0.48 m across, 0.52 m high — visibly too small for a huge tiger!).
    seat_z = 0.52
    seat_r = 0.24
    p.cyl("camp_timber", seat_r, seat_r - 0.012, 0.088, segs=14, loc=(0.0, 0.0, seat_z - 0.044), rgb=(0.14, 0.0, 0.14))
    # Brass rim band hammered around the cracked stool edge!
    p.ring("camp_brass", seat_r - 0.012, seat_r + 0.010, 0.056, segs=14, loc=(0.0, 0.0, seat_z - 0.044), rgb=(0.0, 0.0, 0.06))

    # Four splayed chunky legs slightly compressed/bowed outward under heavy weight.
    for i in range(4):
        ang = math.radians(45.0 + i * 90.0)
        ca, sa = math.cos(ang), math.sin(ang)
        top = (ca * 0.14, sa * 0.14, seat_z - 0.08)
        mid = (ca * 0.19, sa * 0.19, seat_z * 0.48)
        bot = (ca * 0.22, sa * 0.22, -0.02)
        p.beam("camp_timber", bot, mid, 0.072, 0.072, rgb=(0.45, 0.0, 0.18))
        p.beam("camp_timber", mid, top, 0.072, 0.072, rgb=(0.20, 0.0, 0.16))
        # Cross rung joining adjacent legs
        ang2 = math.radians(45.0 + ((i + 1) % 4) * 90.0)
        p.beam("camp_timber", (ca * 0.20, sa * 0.20, 0.20),
               (math.cos(ang2) * 0.20, math.sin(ang2) * 0.20, 0.20), 0.046, 0.046, rgb=(0.30, 0.0, 0.16))

        # Front-right leg (i == 3) is cracked & mended with a riveted brass collar cuff!
        if i == 3:
            p.box("camp_brass", (0.092, 0.092, 0.14), loc=mid, rot=(0.0, 0.0, ang), rgb=(0.0, 0.0, 0.05))
            for dz in (-0.045, 0.045):
                p.rivet("camp_brass", (ca * 0.238, sa * 0.238, mid[2] + dz), (ca, sa, 0.0), r=0.011, h=0.008, segs=5, rgb=(0.0, 0.0, 0.04))

    # Diagonal brass mending strap bolted from underside of seat to leg i == 1.
    p.beam("camp_brass", (-0.15, 0.15, seat_z - 0.18), (-0.06, 0.06, seat_z - 0.08), 0.036, 0.014, rgb=(0.0, 0.0, 0.06))

    # Riveted iron & brass cup-holder arm projecting off the right side of the stool ("never spills").
    cup_x, cup_y, cup_z = 0.36, -0.06, seat_z - 0.02
    p.box("camp_iron", (0.20, 0.052, 0.028), loc=(0.24, -0.04, seat_z - 0.075), rot=(0.0, 0.0, -0.15), rgb=(0.06, 0.0, 0.42))
    # Brass cradle ring holding the teacup snugly
    p.ring("camp_brass", 0.082, 0.098, 0.026, segs=12, loc=(cup_x, cup_y, cup_z + 0.022), rgb=(0.0, 0.0, 0.05))
    p.cyl("camp_iron", 0.072, 0.072, 0.016, segs=10, loc=(cup_x, cup_y, cup_z - 0.046), rgb=(0.08, 0.0, 0.48))

    # Small ceramic teacup sitting inside the brass ring!
    p.cyl("prop_ceramic", 0.058, 0.076, 0.125, segs=12, loc=(cup_x, cup_y, cup_z + 0.018), rgb=(0.0, 0.0, 0.0))
    # Dark tea surface recessed right below the rim
    p.cyl("prop_tea", 0.066, 0.066, 0.012, segs=10, loc=(cup_x, cup_y, cup_z + 0.076), rgb=(0.0, 0.0, 0.0))
    # Teacup handle on the +X outer edge
    p.rod("prop_ceramic", (cup_x + 0.070, cup_y, cup_z + 0.058), (cup_x + 0.112, cup_y, cup_z + 0.042), 0.011, segs=5, rgb=(0.0, 0.0, 0.0))
    p.rod("prop_ceramic", (cup_x + 0.112, cup_y, cup_z + 0.042), (cup_x + 0.108, cup_y, cup_z - 0.008), 0.011, segs=5, rgb=(0.0, 0.0, 0.0))
    p.rod("prop_ceramic", (cup_x + 0.108, cup_y, cup_z - 0.008), (cup_x + 0.060, cup_y, cup_z - 0.022), 0.011, segs=5, rgb=(0.0, 0.0, 0.0))

    # Four shiny brass mending staples stitched across a hairline crack on the front (-Y) face of the cup!
    for sz in (-0.012, 0.018, 0.046, 0.068):
        p.box("camp_brass", (0.032, 0.010, 0.008),
              loc=(cup_x + (sz - 0.02) * 0.25, cup_y - 0.070 - sz * 0.12, cup_z + sz),
              rot=(0.0, 0.0, 0.15), rgb=(0.0, 0.0, 0.02))

    root = p.to_object(origin=(0.0, 0.0, 0.0))
    pk.add_colonly_box("seat_tarn-colonly", (0.72, 0.56, seat_z + 0.10), loc=(0.10, 0.0, (seat_z + 0.10) * 0.5), parent=root)
    return root


def main():
    out_dir = pk.out_dir_from_argv(sys.argv)
    os.makedirs(out_dir, exist_ok=True)
    root = build_seat_tarn()
    path = os.path.join(out_dir, "seat_tarn.glb")
    vis_tris, _ = pk.export_camp_glb(root, path)
    pk.check_glb_color_attrs(path)
    pk.assert_tri_band(path, vis_tris, 300, 2000)


if __name__ == "__main__":
    main()
