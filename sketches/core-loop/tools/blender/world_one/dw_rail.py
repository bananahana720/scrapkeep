"""Dam Warden piece #5: dw_rail.glb (80 x 2 x 3 m).

The heavy riveted box/I-girder rail along the face of the dam on which the carriage runs:
worn bright steel running head on top, thick central web with vertical stiffener ribs,
bottom flange, and periodic cantilevered wall brackets embedding into the dam (+Z).

Pivot: centre (0, 0, 0).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/dw_rail.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _dw_common as dw  # noqa: E402
from _dw_common import Part, cbox, gbeam, hex_bolt_g  # noqa: E402
import common  # noqa: E402

LENGTH = 80.0
HEIGHT = 2.0
DEPTH = 3.0


def build():
    dw.setup_dw_slots()
    root = common.empty("dw_rail")
    rail = Part("Rail")

    # Continuous riveted I-girder centered slightly toward -Z so rear wall brackets fill +Z to +1.50 m
    # Running crown rail (bright worn steel where carriage wheels roll!)
    cbox(rail, "sluice_iron", (LENGTH, 0.34, 1.10), (0.0, 0.83, -0.82), dw.C_IRON_BRIGHT, ch=0.04)
    # Recessed teal-painted web running full 80 m
    cbox(rail, "sluice_iron", (LENGTH, 1.32, 0.42), (0.0, 0.0, -0.82), dw.C_TEAL_DK, ch=0.02)
    # Heavy bottom flange (reaches y = -1.00 m exact)
    cbox(rail, "sluice_iron", (LENGTH, 0.34, 1.36), (0.0, -0.83, -0.82), dw.C_IRON_DK, ch=0.04)
    # Front wear bumper rail lip reaching z = -1.50 m exact
    cbox(rail, "sluice_iron", (LENGTH, 0.28, 0.24), (0.0, 0.10, -1.38), dw.C_YELLOW_DK, ch=0.02)

    # Periodic heavy cantilevered wall brackets every 8 m (11 brackets from -40 to +40 m!)
    for i in range(11):
        bx = -38.0 + i * 7.6
        # Vertical wall mounting plate against dam face (z = +1.50 m exact!)
        cbox(rail, "sluice_iron", (1.28, 2.00, 0.36), (bx, 0.0, 1.32), dw.C_IRON_DK, ch=0.03)
        # Upper horizontal tie arm connecting plate to girder web
        cbox(rail, "sluice_iron", (0.58, 0.36, 2.38), (bx, 0.56, 0.16), dw.C_IRON, ch=0.025)
        # Lower angled knee gusset brace supporting girder flange
        gbeam(rail, "sluice_iron", (bx, -0.78, -0.82), (bx, -0.72, 1.30), 0.36, dw.C_IRON_DK)
        gbeam(rail, "sluice_iron", (bx, 0.52, -0.76), (bx, -0.68, 1.24), 0.28, dw.C_RUST if i % 3 == 0 else dw.C_IRON_DK)
        # Front vertical web stiffener plate
        cbox(rail, "sluice_iron", (0.34, 1.38, 0.44), (bx, 0.0, -1.10), dw.C_IRON_DK, ch=0.02)
        # Anchor bolts on front stiffener
        hex_bolt_g(rail, "sluice_iron", (bx, 0.36, -1.33), (0.0, 0.0, -1.0), r=0.06, h=0.05, color=dw.C_IRON_BRIGHT)
        hex_bolt_g(rail, "sluice_iron", (bx, -0.36, -1.33), (0.0, 0.0, -1.0), r=0.06, h=0.05, color=dw.C_RUST)

    # End rail stop blocks at x = +-39.55 m
    for sx in (-1.0, 1.0):
        cbox(rail, "sluice_iron", (0.90, 0.90, 1.20), (sx * 39.55, 0.55, -0.82), dw.C_RUST, ch=0.03)

    dw.finish_dw(rail, (0.0, 0.0, 0.0), parent=root, rust_strength=0.25)
    dw.export_dw(root, "dw_rail", max_tris=5000, max_draws=1)


if __name__ == "__main__":
    build()
