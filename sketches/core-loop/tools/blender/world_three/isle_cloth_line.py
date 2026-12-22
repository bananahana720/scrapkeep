"""Islands breakable #3: isle_cloth_line (14.0 x 4.0 x 0.4 m).

A drying line of five dyed woven cloth banners strung between two pale-ash poles.
Each banner is its own node `Cloth_1..Cloth_5` so it blows off one by one when hit.

Outputs:
  assets/models/world_three/isle_cloth_line.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl  # noqa: E402
import common  # noqa: E402


def build():
    w3.setup_w3_slots()
    root = common.empty("isle_cloth_line")

    base = Part("Base")
    # Two stout pale-ash drying poles spaced 13.6 m apart (center completely open!)
    for sx in (-6.75, 6.75):
        cbox(base, "ash_planks", (0.68, 0.24, 0.68), (sx, 0.12, 0.0), w3.C_DECK_DK, ch=0.025)
        gbeam(base, "ash_spar", (sx, 0.20, 0.0), (sx, 3.92, 0.0), 0.26, w3.C_DECK)
        gcyl(base, "cast_bronze", 0.16, 0.13, 0.22, segs=8, at=(sx, 3.92, 0.0), color=w3.C_BRONZE)
        w3.rope_coil(base, "tarred_rope", (sx, 3.55, 0.0), r_major=0.16, r_tube=0.036, turns=2, axis="y")
    # Sagging tarred drying line spanning both poles
    w3.rope_sag(base, "tarred_rope", (-6.75, 3.55, 0.0), (6.75, 3.55, 0.0), sag=0.45, r=0.048, segs=6, steps=12, color=w3.C_ROPE_DK)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)

    # Five weathered linen/ochre weaver's cloth pieces (`Cloth_1..Cloth_5`), no bright red/blue/teal!
    cloth_colors = [
        (w3.C_HD_CANVAS, w3.C_HD_CANVAS_DK),
        (w3.C_HD_CANVAS_OCHRE, w3.C_HD_CANVAS_DK),
        (w3.C_HD_CANVAS_WET, w3.C_HD_CANVAS_DK),
        (w3.C_HD_CANVAS, w3.C_HD_CANVAS_OCHRE),
        (w3.C_HD_CANVAS_OCHRE, w3.C_HD_CANVAS_WET),
    ]
    xs = [-4.6, -2.3, 0.0, 2.3, 4.6]
    # Per-cloth wind variation: (tilt_x_deg, twist_y_deg, sag_m, sag_dir_z) — two lifted high by wind!
    poses = [
        (8.0,  -10.0, 0.22, 1.0),
        (24.0,  14.0, 0.34, 1.0),   # wind-lifted
        (-6.0, -16.0, 0.18, -1.0),
        (22.0,  11.0, 0.32, 1.0),   # wind-lifted
        (11.0, -19.0, 0.24, -1.0),
    ]
    for i, cx in enumerate(xs):
        t = (cx + 6.75) / 13.5
        line_y = 3.55 - 4.0 * 0.45 * t * (1.0 - t)
        col_main, col_band = cloth_colors[i]
        tilt_d, twist_d, sag_m, sdz = poses[i]
        cp = Part(f"Cloth_{i + 1}")
        drop_h = 2.00 + (i % 2) * 0.32
        w3.canvas_sheet(cp, "canvas", (cx - 0.88, line_y - drop_h, 0.0), (cx + 0.88, line_y - drop_h, 0.0),
                        (cx + 0.88, line_y - 0.02, 0.0), (cx - 0.88, line_y - 0.02, 0.0),
                        thick=0.07, sag=sag_m, nx=4, nz=3, stripe_v=1, stripe_col=col_band, color=col_main, sag_dir=(0, 0, sdz))
        for px in (-0.62, 0.62):
            cbox(cp, "cast_bronze", (0.08, 0.14, 0.12), (cx + px, line_y, 0.0), w3.C_BRONZE_DK, ch=0.01)
        obj = w3.finish_pivot(cp, (cx, line_y, 0.0), parent=root)
        # Rotate around top rope line pivot (Blender X = Godot X tilt, Blender Z = Godot Y twist)
        obj.rotation_euler = (math.radians(tilt_d), 0.0, math.radians(twist_d))
    return root


def main():
    w3.export_w3(build(), "isle_cloth_line", max_tris=4000, max_draws=14)


if __name__ == "__main__":
    main()
