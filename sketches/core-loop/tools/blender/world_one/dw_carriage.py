"""Dam Warden piece #2: dw_carriage.glb (15 x 5 x 4 m) & dw_carriage_detail1.glb.

The overhead winch trolley that rides the dam rail carrying the eye drum: heavy riveted
beam chassis, four flanged steel rail wheels riding on top, an operator's cab somebody once
stood in (cutout window frames, pitched rain hood, grab rails, weathered yellow door panel),
twin cable drum bearing mounts at x = +-5 m, and heavy band brake gear.

Pivot: centre (0, 0, 0).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/dw_carriage.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _dw_common as dw  # noqa: E402
from _dw_common import Part, cbox, gbeam, cyl_x, cyl_z, ring_z, hex_bolt_g  # noqa: E402
import common  # noqa: E402


def build_base():
    dw.setup_dw_slots()
    root = common.empty("dw_carriage")
    body = Part("Carriage")

    # Main heavy twin I-girder carriage bed spanning 15 m across X, depth 4 m along Z
    cbox(body, "sluice_iron", (15.0, 0.72, 3.60), (0.0, -0.36, 0.0), dw.C_IRON, ch=0.05)
    # Upper deck cheek plates (teal painted spillway livery)
    cbox(body, "sluice_iron", (14.4, 0.34, 3.88), (0.0, 0.14, 0.0), dw.C_TEAL, ch=0.04)
    # End bumper blocks & side cross-beams
    for sx in (-1.0, 1.0):
        cbox(body, "sluice_iron", (0.68, 1.38, 3.96), (sx * 7.16, -0.02, 0.0), dw.C_YELLOW_DK, ch=0.04)
        # Rear rail bogie cheek plates hugging both wheel hubs solidly (zero L35 gap!)
        cbox(body, "sluice_iron", (1.60, 1.32, 0.38), (sx * 5.0, 1.32, 1.50), dw.C_IRON_DK, ch=0.03)
        cbox(body, "sluice_iron", (1.60, 1.32, 0.38), (sx * 5.0, 1.32, -1.50), dw.C_IRON_DK, ch=0.03)
        # Heavy stanchion pedestals tying the rail wheels cleanly into the deck below
        for sz in (-1.15, 1.15):
            cbox(body, "sluice_iron", (0.72, 1.48, 0.42), (sx * 5.0, 0.92, sz), dw.C_IRON_DK, ch=0.03)
            cyl_z(body, "sluice_iron", 0.68, 0.68, 0.44, segs=18, at_g=(sx * 5.0, 1.68, sz), color=dw.C_IRON_BRIGHT)
            cyl_z(body, "sluice_iron", 0.82, 0.82, 0.14, segs=18, at_g=(sx * 5.0, 1.68, sz + (0.20 if sz > 0 else -0.20)), color=dw.C_IRON_DK)
            cyl_z(body, "sluice_iron", 0.22, 0.22, 1.02, segs=10, at_g=(sx * 5.0, 1.68, sz), color=dw.C_BRASS)
        # Heavy pillow-block bearing cradles for the two spinning cable drums at x = +-5 m
        for sz in (-1.12, 1.12):
            cbox(body, "sluice_iron", (1.35, 1.48, 0.46), (sx * 5.0, -1.04, sz), dw.C_IRON_DK, ch=0.03)
        # Band brake drum housing + hydraulic actuator cylinder beside each cable drum
        cyl_z(body, "sluice_iron", 0.68, 0.68, 0.50, segs=14, at_g=(sx * 3.15, 0.78, 0.35), color=dw.C_IRON_DK)
        cbox(body, "sluice_iron", (0.42, 0.88, 0.56), (sx * 2.55, 0.66, 0.35), dw.C_RUST, ch=0.025)
        # Top pin anchor clevises on outer sides where dw_hook_arm hangs!
        cbox(body, "sluice_iron", (0.96, 1.12, 1.72), (sx * 6.50, -1.18, 0.0), dw.C_IRON_DK, ch=0.04)
        cyl_z(body, "sluice_iron", 0.30, 0.30, 1.92, segs=12, at_g=(sx * 6.50, -1.32, 0.0), color=dw.C_IRON_BRIGHT)
    # Under-slung crossbeam tie braces beneath chassis (built once, not mirrored!)
    cbox(body, "sluice_iron", (11.2, 0.44, 0.58), (0.0, -1.12, 1.25), dw.C_IRON_DK, ch=0.03)
    cbox(body, "sluice_iron", (11.2, 0.44, 0.58), (0.0, -1.12, -1.25), dw.C_IRON_DK, ch=0.03)

    # Central operator's cab somebody once stood in (y from 0.25 to 2.50 m -> total height 5.0 m!)
    cbox(body, "sluice_iron", (3.85, 0.26, 2.76), (0.0, 0.38, 0.0), dw.C_IRON_DK, ch=0.03)
    # Four corner cab stanchions (slightly inset so faces never coincide with lower wall skins)
    for sx in (-1.70, 1.70):
        for sz in (-1.16, 1.16):
            cbox(body, "sluice_iron", (0.28, 1.98, 0.28), (sx, 1.40, sz), dw.C_IRON_DK, ch=0.02)
    # Lower half-waist walls (teal painted outside, worn yellow trim stripe)
    cbox(body, "sluice_iron", (3.24, 0.90, 0.16), (0.0, 0.90, -1.16), dw.C_TEAL, ch=0.02)
    cbox(body, "sluice_iron", (3.24, 0.90, 0.16), (0.0, 0.90, 1.16), dw.C_TEAL, ch=0.02)
    cbox(body, "sluice_iron", (0.16, 0.90, 2.16), (-1.70, 0.90, 0.0), dw.C_YELLOW_DK, ch=0.02)
    cbox(body, "sluice_iron", (0.16, 0.90, 2.16), (1.70, 0.90, 0.0), dw.C_TEAL, ch=0.02)
    # Sloped overhanging iron cab roof cap reaching y = +2.50 m (total Y in [-2.50, +2.50] = 5.0 m!)
    cbox(body, "sluice_iron", (4.30, 0.22, 3.20), (0.0, 2.39, 0.0), dw.C_IRON_DK, ch=0.04)
    # Exhaust pipe stub on roof corner
    cbox(body, "sluice_iron", (0.28, 0.36, 0.28), (-1.45, 2.18, 0.85), dw.C_RUST, ch=0.02)
    # Bottom brake-beam skid reaching y = -2.50 m (total height 5.0 m exact!)
    cbox(body, "sluice_iron", (4.20, 0.56, 2.40), (0.0, -2.22, 0.0), dw.C_IRON_DK, ch=0.04)
    cbox(body, "sluice_iron", (4.60, 0.88, 2.10), (0.0, -1.62, 0.0), dw.C_IRON, ch=0.04)
    # Control lever silhouettes inside the open cab window
    for lx in (-0.55, 0.0, 0.55):
        gbeam(body, "sluice_iron", (lx, 0.50, -0.55), (lx, 1.56, -0.82), 0.07, dw.C_YELLOW if lx == 0.0 else dw.C_RUST)

    # Diagonal catwalk handrails along the carriage deck
    for sx in (-1.0, 1.0):
        gbeam(body, "sluice_iron", (sx * 2.10, 1.24, -1.68), (sx * 6.90, 1.24, -1.68), 0.08, dw.C_YELLOW)
        for rx in (2.3, 4.6, 6.8):
            gbeam(body, "sluice_iron", (sx * rx, 0.26, -1.68), (sx * rx, 1.26, -1.68), 0.08, dw.C_IRON_DK)

    dw.finish_dw(body, (0.0, 0.0, 0.0), parent=root, rust_strength=0.28, stain_below_y=0.0)
    dw.export_dw(root, "dw_carriage", max_tris=5000, max_draws=1)


def build_detail1():
    """Close-up flange bolts & rivet strips on dw_carriage (1 draw)."""
    dw.setup_dw_slots()
    root = common.empty("dw_carriage_detail1")
    det = Part("Detail")
    for k in range(14):
        bx = -6.5 + k * 1.0
        hex_bolt_g(det, "sluice_iron", (bx, -0.36, -1.81), (0.0, 0.0, -1.0), r=0.075, h=0.06,
                   color=dw.C_RUST if k % 3 == 0 else dw.C_IRON_BRIGHT)
        hex_bolt_g(det, "sluice_iron", (bx, -0.36, 1.81), (0.0, 0.0, 1.0), r=0.075, h=0.06,
                   color=dw.C_IRON_DK)
    for sx in (-1.72, 1.72):
        for kz in (-0.8, 0.0, 0.8):
            hex_bolt_g(det, "sluice_iron", (sx + (0.10 if sx > 0 else -0.10), 0.88, kz),
                       (1.0 if sx > 0 else -1.0, 0.0, 0.0), r=0.06, h=0.05, color=dw.C_BRASS)
    dw.finish_dw(det, (0.0, 0.0, 0.0), parent=root, rust_strength=0.24)
    dw.export_dw(root, "dw_carriage_detail1", max_tris=4000, max_draws=1)


if __name__ == "__main__":
    build_base()
    build_detail1()
