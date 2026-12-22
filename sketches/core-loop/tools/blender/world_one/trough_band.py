"""World 1 Flume iron barrel band: trough_band.glb.

Hugs the outside of the trough shell (r = 7.35 m, flat middle 2.0 m, 115 deg each side)
with forged tensioning lugs and threaded tie bolts on both sides.
Origin on floor line (0, 0, 0). Budget: <= 700 tris, 1 draw (`sluice_iron`).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/trough_band.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_common as fl  # noqa: E402
from _flume_common import Part, cbox, gcyl  # noqa: E402
import common  # noqa: E402


def build():
    fl.setup_flume_slots()
    root = common.empty("TroughBand")
    iron = Part("Band")
    # Closed curved iron strap hugging exact outer trough radius 7.35 m (thickness 0.12 m, width 0.28 m along Z)
    fl.add_arc_band(iron, "sluice_iron", fl.R_OUT, fl.R_OUT + 0.12, 0.28, z_center=0.0,
                    steps_side=12, max_deg=fl.ARC_DEG, color=fl.C_IRON_DK,
                    color_fn=lambda i, n: fl.C_IRON_BRIGHT if i in (2, n - 3) else (fl.C_RUST if i % 4 == 0 else fl.C_IRON_DK))
    # Forged tensioning lugs & threaded tie-bolt clamps on both upper sides (~98 deg)
    for sx in (-1.0, 1.0):
        px, py = fl.arc_pt(98.0, sx, fl.R_OUT + 0.20)
        cbox(iron, "sluice_iron", (0.34, 0.42, 0.56), (px, py, 0.0), fl.C_IRON, ch=0.025)
        gcyl(iron, "sluice_iron", 0.085, 0.085, 0.88, (px + sx * 0.08, py, 0.0), fl.C_IRON_BRIGHT, segs=6, rot=(math.pi * 0.5, 0.0, 0.0))
        # Second lower tensioning lug on each side (~52 deg)
        lx, ly = fl.arc_pt(52.0, sx, fl.R_OUT + 0.18)
        cbox(iron, "sluice_iron", (0.28, 0.34, 0.44), (lx, ly, 0.0), fl.C_RUST, ch=0.02)
    fl.finish_flume(iron, (0.0, 0.0, 0.0), parent=root, wet_y=2.2, crust=0.0)
    fl.export_flume(root, "trough_band", max_tris=700, max_draws=1)


if __name__ == "__main__":
    build()
