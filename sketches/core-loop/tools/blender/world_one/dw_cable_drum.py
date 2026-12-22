"""Dam Warden piece #3: dw_cable_drum.glb (4.6 m across, 1.6 m deep).

Heavy winding drum with flanged iron cheeks, stiffening ribs, central axle boss, and coiled
steel wire rope wraps around the barrel. Two copies spin on the carriage at x = -5 and +5.

Pivot: centre (0, 0, 0), rotation axis Z.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/dw_cable_drum.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _dw_common as dw  # noqa: E402
from _dw_common import Part, cbox, cyl_z, ring_z, hex_bolt_g  # noqa: E402
import common  # noqa: E402

OUTER_R = 2.30   # 4.6 m diameter exact
DEPTH = 1.60     # 1.6 m deep exact


def build():
    dw.setup_dw_slots()
    root = common.empty("dw_cable_drum")
    drum = Part("CableDrum")

    # Inner steel core cylinder
    cyl_z(drum, "sluice_iron", 1.48, 1.48, 1.38, segs=24, at_g=(0.0, 0.0, 0.0), color=dw.C_IRON_DK)
    # Wound steel cable ribs stacked across Z (reads immediately as coiled wire rope!)
    n_wraps = 7
    for i in range(n_wraps):
        wz = -0.54 + i * (1.08 / (n_wraps - 1))
        col = dw.C_IRON_BRIGHT if i % 2 == 0 else dw.C_IRON
        ring_z(drum, "sluice_iron", 1.42, 1.68 + (0.04 if i % 3 == 1 else 0.0), 0.14, segs=24, at_g=(0.0, 0.0, wz), color=col)

    # Heavy flanged side cheeks (outer diameter 4.60 m exact, spanning z = +-0.80 m!)
    for sgn in (-1.0, 1.0):
        fz = sgn * 0.68
        ring_z(drum, "sluice_iron", 0.54, OUTER_R, 0.24, segs=28, at_g=(0.0, 0.0, fz), color=dw.C_IRON_DK)
        # Yellow worn safety band painted on outer cheek face so spinning motion reads from 30 m!
        ring_z(drum, "sluice_iron", 1.56, 2.08, 0.06, segs=24, at_g=(0.0, 0.0, fz + sgn * 0.10), color=dw.C_YELLOW)
        # 6 radial gusset spokes reinforcing cheek face (also gives clear rotational strobe!)
        for k in range(6):
            a = k * math.tau / 6.0
            rx, ry = math.cos(a) * 1.34, math.sin(a) * 1.34
            cbox(drum, "sluice_iron", (1.68, 0.24, 0.12), (rx, ry, fz + sgn * 0.08),
                 dw.C_IRON if k % 2 else dw.C_RUST, ch=0.015, rot=(0.0, a, 0.0))
            hex_bolt_g(drum, "sluice_iron", (math.cos(a) * 2.12, math.sin(a) * 2.12, fz + sgn * 0.12),
                       (0.0, 0.0, sgn), r=0.075, h=0.05, color=dw.C_IRON_BRIGHT)
        # Central brass bushing collar
        cyl_z(drum, "sluice_iron", 0.60, 0.56, 0.18, segs=16, at_g=(0.0, 0.0, fz + sgn * 0.07), color=dw.C_BRASS)

    # Through-shaft stub ends exactly inside z in [-0.80, +0.80]
    cyl_z(drum, "sluice_iron", 0.42, 0.42, DEPTH, segs=14, at_g=(0.0, 0.0, 0.0), color=dw.C_IRON_BRIGHT)

    dw.finish_dw(drum, (0.0, 0.0, 0.0), parent=root, rust_strength=0.22)
    dw.export_dw(root, "dw_cable_drum", max_tris=5000, max_draws=1)


if __name__ == "__main__":
    build()
