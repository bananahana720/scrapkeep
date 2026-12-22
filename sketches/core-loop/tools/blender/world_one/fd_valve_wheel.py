"""Brindle's foundry: fd_valve_wheel.glb (5.0 m across, 1.4 m deep).

River quench valve wheel on the Slag Bowl rim:
  - `Wheel`: 5.0 m diameter spoked wheel (outer R=2.50 m) with four beefy 1.12 m ramming grips
             built for smashing with the ball, bolted hub, stolen bicycle bell & tag plate.
             Lies in horizontal XZ plane and turns about its own Y axis (matching brindle_works.gd
             `Basis.looking_at(-axis) * Basis(Vector3.RIGHT, PI / 2)`!).
  - `Stand`: stub of flanged cast-iron pipe behind the wheel (-Y) with ratchet pawl bracket.

Pivot at the wheel's centre (0, 0, 0).
Budget: <= 4,000 tris, <= 3 draws (Wheel: sluice_iron; Stand: penstock_iron -> 2 draws!).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/fd_valve_wheel.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _foundry_common as fc  # noqa: E402
from _foundry_common import Part, cbox, gbox_rot, gcyl, gcyl_rot, gbeam, g, gtorus, gpipe_shell, hex_bolt  # noqa: E402
import common  # noqa: E402

WHEEL_R = 2.18   # centerline of heavy rim (outer reaches 2.50 m with grips/beads!)


def _add_wheel(root):
    p = Part("Wheel")
    # Heavy cast-iron outer handwheel rim torus (outer radius ~2.36 m, inner ~2.00 m)
    gtorus(p, "sluice_iron", WHEEL_R, 0.19, segs_major=28, segs_minor=10,
           loc_g=(0.0, 0.0, 0.0), color=fc.C_TEAL)
    # Four paired heavy steel spokes + bolted flange gussets at 90 deg intervals
    for i in range(4):
        a = i * math.pi * 0.5
        ca, sa = math.cos(a), math.sin(a)
        # Main spoke beam from hub out to rim
        gbeam(p, "sluice_iron", (ca * 0.42, 0.0, sa * 0.42), (ca * (WHEEL_R + 0.04), 0.0, sa * (WHEEL_R + 0.04)),
              0.24, fc.C_TEAL_DK)
        # Diagonal secondary thinner spoke midway between main spokes
        a2 = a + math.pi * 0.25
        gbeam(p, "sluice_iron", (math.cos(a2) * 0.42, -0.02, math.sin(a2) * 0.42),
              (math.cos(a2) * WHEEL_R, -0.02, math.sin(a2) * WHEEL_R),
              0.14, fc.C_IRON_MID)
        # Rim collar clamp & BEEFY 1.12 m ramming grip handle cleanly separated past orange bumper pad!
        gx, gz = ca * 2.24, sa * 2.24
        gbox_rot(p, "sluice_iron", (0.44, 0.36, 0.34), (gx, 0.04, gz), (0.0, -a, 0.0), fc.C_IRON_DK)
        # 1.12 m upright brass push bar projecting cleanly above the collar for ball-ramming
        gcyl(p, "sluice_iron", 0.13, 0.13, 1.12, (ca * 2.18, 0.22, sa * 2.18), fc.C_BRASS, segs=10)
        # Outer hazard knock-bumper pad gripping outer rim right at exact R=2.50 m (5.0 m across!)
        gbox_rot(p, "sluice_iron", (0.24, 0.56, 0.38), (ca * 2.38, 0.02, sa * 2.38), (0.0, -a, 0.0), fc.C_HAZARD)
        hex_bolt(p, "sluice_iron", (ca * 2.50, 0.02, sa * 2.50), (ca, 0, sa), r=0.06, h=0.06, color=fc.C_IRON_BRIGHT)
    # Central bolted valve hub boss & brass stem cap
    gpipe_shell(p, "sluice_iron", [
        (0.05, -0.26), (0.64, -0.26), (0.64, -0.10), (0.56, 0.08),
        (0.56, 0.22), (0.42, 0.28), (0.05, 0.28),
    ], segs=16, color=fc.C_IRON_DK)
    gcyl(p, "sluice_iron", 0.26, 0.22, 0.18, (0.0, 0.32, 0.0), fc.C_BRASS, segs=8)
    for k in range(6):
        a = math.tau * k / 6.0
        hex_bolt(p, "sluice_iron", (math.cos(a) * 0.44, 0.24, math.sin(a) * 0.44), (0, 1, 0),
                 r=0.048, h=0.06, color=fc.C_IRON_BRIGHT)
    # Stolen green street-tag plate wired onto one main spoke
    cbox(p, "sluice_iron", (0.76, 0.08, 0.28), (1.28, 0.14, 0.0), fc.C_SIGN_YELLOW, ch=0.015)

    fc.finish_foundry(p, (0.0, 0.0, 0.0), parent=root, rust_amt=0.14)


def _add_stand(root):
    p = Part("Stand")
    # Flanged cast-iron stub pipe extending behind wheel along -Y (to y = -0.96, total depth ~1.4 m!)
    gpipe_shell(p, "penstock_iron", [
        (0.05, -0.96), (0.98, -0.96), (0.98, -0.78),
        (0.68, -0.74), (0.62, -0.28), (0.78, -0.22),
        (0.78, -0.06), (0.05, -0.06),
    ], segs=16, color=fc.C_IRON)
    # Heavy wall-bolting studs around back flange
    for k in range(8):
        a = math.tau * k / 8.0
        hex_bolt(p, "penstock_iron", (math.cos(a) * 0.84, -0.78, math.sin(a) * 0.84), (0, 1, 0),
                 r=0.065, h=0.09, color=fc.C_IRON_BRIGHT)
    # Forged ratchet pawl housing bolted alongside the stub neck
    cbox(p, "penstock_iron", (0.48, 0.44, 0.46), (0.76, -0.46, 0.0), fc.C_IRON_DK, ch=0.03)
    cbox(p, "penstock_iron", (0.34, 0.14, 0.18), (0.86, -0.20, 0.0), fc.C_BRASS, ch=0.015)

    fc.finish_foundry(p, (0.0, 0.0, 0.0), parent=root, rust_amt=0.22)


def build():
    fc.setup_foundry_slots()
    root = common.empty("fd_valve_wheel")
    _add_wheel(root)
    _add_stand(root)
    fc.export_foundry(root, "fd_valve_wheel", max_tris=4000, max_draws=3)


if __name__ == "__main__":
    build()
