"""World 1 Flume trestle cradle: trough_cradle.glb + trough_cradle_detail1.glb.

Holds the wooden river trough from below like two hands: curved redwood saddle touching
the exact outer shell (r_out = 7.35 m, flat 2.0 m at y = -0.35 m), twin side cheek posts,
angled knee braces, heavy cap beam (12 m wide where trough_legs attach below), and an
outrigger inspection walkway on the +X side with a timber & iron safety rail.

Size: ~20 x 12 x 1.6 m. Origin on floor line of trough (0, 0, 0). Ride direction -Z.
Budget: <= 3,000 tris, 2 draws (timber + sluice_iron).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/trough_cradle.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_common as fl  # noqa: E402
from _flume_common import Part, cbox, gbox, gcyl, gbeam, g  # noqa: E402
import common  # noqa: E402


def build_base():
    fl.setup_flume_slots()
    root = common.empty("TroughCradle")

    timber = Part("CradleTimber")
    # Heavy horizontal cap beam right under the trough (top at y = -0.95, 12.6 m wide -> mates trough_legs!)
    cbox(timber, "timber", (12.8, 0.72, 1.35), (0.0, -1.26, 0.0), fl.C_TIMBER_WET, ch=0.04)
    # Curved redwood saddle cradle hugging EXACT outside shell (r = 7.35..7.95 m!) up to 96 deg each side
    fl.add_arc_band(timber, "timber", fl.R_OUT, fl.R_OUT + 0.62, 1.12, z_center=0.0,
                    steps_side=12, max_deg=96.0, color=fl.C_TIMBER_MID)
    # Solid lower cradling bolster blocks between saddle bottom and horizontal cap beam
    for sx in (-1.0, 1.0):
        for bx in (1.5, 3.2, 4.8):
            x = sx * bx
            # Height on outer arc at x: approximate y from curve so block touches saddle cleanly
            dx = max(0.0, abs(x) - fl.HALF_FLAT)
            y_arc = fl.R_IN - math.sqrt(max(0.1, fl.R_OUT * fl.R_OUT - dx * dx))
            y_top = y_arc + 0.12
            y_bot = -1.05
            if y_top > y_bot + 0.15:
                cbox(timber, "timber", (0.68, y_top - y_bot, 1.05), (x, (y_top + y_bot) * 0.5, 0.0), fl.C_TIMBER_WET, ch=0.03)
        # Two short vertical cheek posts standing outside the trough wall up to top lip (y = 10.1 m)
        cbox(timber, "timber", (0.64, 11.45, 0.92), (sx * 8.68, 4.45, 0.0), fl.C_TIMBER_MID, ch=0.035)
        # Horizontal strut tying cheek post solidly into outer saddle wall (outside inner rim x=7.344!)
        cbox(timber, "timber", (0.95, 0.46, 0.86), (sx * 8.28, 7.05, 0.0), fl.C_TIMBER_DRY, ch=0.025)
        cbox(timber, "timber", (1.12, 0.46, 0.86), (sx * 8.22, 9.75, 0.0), fl.C_TIMBER_DRY, ch=0.025)
        # Angled knee braces supporting cheek posts down onto cap beam outer shoulders
        gbeam(timber, "timber", (sx * 6.10, -1.15, 0.0), (sx * 8.62, 3.85, 0.0), 0.48, fl.C_TIMBER_MID)
        gbeam(timber, "timber", (sx * 5.70, -1.15, 0.0), (sx * 7.85, 1.85, 0.0), 0.42, fl.C_TIMBER_WET)

    # Outrigger inspection walkway on +X side (extends to x = +11.2 m, total width ~20.2 m!)
    gbeam(timber, "timber", (8.65, 6.85, 0.0), (11.15, 6.85, 0.0), 0.42, fl.C_TIMBER_MID)
    gbeam(timber, "timber", (8.65, 4.55, 0.0), (11.05, 6.80, 0.0), 0.34, fl.C_TIMBER_WET)
    for pz in (-0.52, 0.0, 0.52):
        cbox(timber, "timber", (2.38, 0.16, 0.42), (9.95, 7.12, pz), fl.C_TIMBER_DRY, ch=0.02)
    # Walkway guardrail posts & top/mid timber rails
    for sz in (-0.58, 0.58):
        cbox(timber, "timber", (0.18, 1.25, 0.18), (11.02, 7.72, sz), fl.C_TIMBER_MID, ch=0.015)
    cbox(timber, "timber", (0.16, 0.14, 1.48), (11.02, 8.32, 0.0), fl.C_TIMBER_DRY, ch=0.015)
    cbox(timber, "timber", (0.14, 0.12, 1.44), (11.02, 7.76, 0.0), fl.C_TIMBER_MID, ch=0.012)
    fl.finish_flume(timber, (0.0, 0.0, 0.0), parent=root, wet_y=2.8, crust=0.32)

    iron = Part("CradleIron")
    # Heavy bolted iron gusset straps clamping cheek posts & cap beam corners
    for sx in (-1.0, 1.0):
        cbox(iron, "sluice_iron", (0.78, 0.86, 1.18), (sx * 6.08, -1.22, 0.0), fl.C_IRON_DK, ch=0.02)
        cbox(iron, "sluice_iron", (0.74, 0.34, 1.04), (sx * 8.68, 7.05, 0.0), fl.C_IRON, ch=0.02)
        cbox(iron, "sluice_iron", (0.74, 0.34, 1.04), (sx * 8.68, 9.75, 0.0), fl.C_IRON_DK, ch=0.02)
        cbox(iron, "sluice_iron", (0.74, 0.32, 1.04), (sx * 8.68, 1.85, 0.0), fl.C_RUST, ch=0.02)
    # Center iron saddle spine strap plate at bottom
    cbox(iron, "sluice_iron", (2.8, 0.22, 1.42), (0.0, -1.60, 0.0), fl.C_IRON_DK, ch=0.02)
    fl.finish_flume(iron, (0.0, 0.0, 0.0), parent=root, wet_y=2.4, crust=0.1)

    fl.export_flume(root, "trough_cradle", max_tris=3000, max_draws=2)


def build_detail1():
    """Close-up bolts, iron knee cleats, and walkway tie plates (culled past 150 m)."""
    fl.setup_flume_slots()
    root = common.empty("TroughCradleDetail1")
    iron = Part("DetailIron")
    for sx in (-1.0, 1.0):
        for py in (1.85, 7.05, 9.75):
            for sz in (-0.42, 0.42):
                fl.hex_bolt(iron, "sluice_iron", (sx * 8.68, py, sz * 1.15), (0, 0, 1 if sz > 0 else -1), r=0.065, h=0.08, color=fl.C_IRON_DK)
        for bx in (5.92, 6.26):
            fl.hex_bolt(iron, "sluice_iron", (sx * bx, -1.22, 0.56), (0, 0, 1), r=0.065, h=0.08, color=fl.C_IRON_BRIGHT)
            fl.hex_bolt(iron, "sluice_iron", (sx * bx, -1.22, -0.56), (0, 0, -1), r=0.065, h=0.08, color=fl.C_IRON_BRIGHT)
    fl.finish_flume(iron, (0.0, 0.0, 0.0), parent=root, wet_y=2.0, crust=0.0)
    fl.export_flume(root, "trough_cradle_detail1", max_tris=1200, max_draws=1)


if __name__ == "__main__":
    build_base()
    build_detail1()
