"""Brindle's foundry: fd_bridge_end.glb (2.6 x 2.4 x 5.6 m).

End carriage riding the 60 m radius circular rail:
  - `Body`   : riveted steel end truck bolster, axle journals, rail sweepers, drive motor tucked
               under an upside-down clawfoot bathtub cover (chipped porcelain enamel + stubby
               brass feet pointing up!), and a caged amber warning lamp
  - `Wheel_1`: heavy double-flanged steel crane wheel at z=-1.70, y=-0.25 (axis along X!)
  - `Wheel_2`: heavy double-flanged steel crane wheel at z=+1.70, y=-0.25 (axis along X!)

Wheel radius = 0.50 m so wheel bottom touches rail top at y = -0.75 m.
Budget: <= 4,000 tris, <= 3 draws (sluice_iron + teal_paint + lamp).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/fd_bridge_end.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _foundry_common as fc  # noqa: E402
from _foundry_common import Part, cbox, gbox_rot, gcyl, gcyl_rot, gbeam, g, gpipe_shell, gtorus, hex_bolt  # noqa: E402
import common  # noqa: E402

WHEEL_R = 0.50
WHEEL_W = 1.44
WHEEL_Y = -0.25
WHEEL_Z = 1.70


def _add_wheel(root, name, wz):
    p = Part(name)
    # Double-flanged forged crane wheel revolving around local X axis (rot_g=(0,0,pi/2))
    # Flanges grip the rail head cleanly!
    gpipe_shell(p, "sluice_iron", [
        (0.10, -WHEEL_W * 0.50),
        (WHEEL_R + 0.08, -WHEEL_W * 0.50),
        (WHEEL_R + 0.08, -WHEEL_W * 0.36),
        (WHEEL_R, -WHEEL_W * 0.34),
        (WHEEL_R, WHEEL_W * 0.34),
        (WHEEL_R + 0.08, WHEEL_W * 0.36),
        (WHEEL_R + 0.08, WHEEL_W * 0.50),
        (0.10, WHEEL_W * 0.50),
    ], segs=18, loc_g=(0.0, WHEEL_Y, wz), rot_g=(0.0, 0.0, math.pi * 0.5), color=fc.C_IRON_BRIGHT)
    # Thick axle hub & inner dark web recess
    gcyl_rot(p, "sluice_iron", 0.24, 0.24, WHEEL_W + 0.16, (0.0, WHEEL_Y, wz), (0.0, 0.0, math.pi * 0.5), fc.C_IRON_DK, segs=10)
    gcyl_rot(p, "sluice_iron", 0.14, 0.14, WHEEL_W + 0.30, (0.0, WHEEL_Y, wz), (0.0, 0.0, math.pi * 0.5), fc.C_BRASS, segs=8)
    # 6 bolt heads around outer hub cap
    for sx in (-1.0, 1.0):
        for k in range(6):
            a = math.tau * k / 6.0
            hex_bolt(p, "sluice_iron", (sx * (WHEEL_W * 0.5 + 0.03), WHEEL_Y + math.cos(a) * 0.34, wz + math.sin(a) * 0.34),
                     (sx, 0, 0), r=0.04, h=0.06, color=fc.C_IRON_DK)
    fc.finish_foundry(p, (0.0, WHEEL_Y, wz), parent=root, rust_amt=0.14)


def _add_body(root):
    p = Part("Body")
    # Heavy riveted carriage bolster frame (width 2.58, length 5.60, riding just above wheel tops)
    cbox(p, "sluice_iron", (2.52, 0.42, 5.52), (0.0, 0.42, 0.0), fc.C_IRON_DK, ch=0.04)
    # Deep side cheek girders cradling wheel axles at z = ±1.70
    for sx in (-1.0, 1.0):
        cbox(p, "sluice_iron", (0.28, 0.88, 5.36), (sx * 1.12, 0.08, 0.0), fc.C_IRON, ch=0.03)
        # Axle journal bearing boxes projecting around z = ±1.70
        for sz in (-1.0, 1.0):
            cbox(p, "sluice_iron", (0.34, 0.56, 0.62), (sx * 1.13, WHEEL_Y, sz * WHEEL_Z), fc.C_IRON_DK, ch=0.03)
            gcyl_rot(p, "sluice_iron", 0.14, 0.14, 0.38, (sx * 1.13, WHEEL_Y, sz * WHEEL_Z), (0, 0, math.pi * 0.5), fc.C_BRASS, segs=8)
    # Corner rubber-iron rail bumpers + angled rail sweeper guards at z = ±2.72
    for sz in (-1.0, 1.0):
        cbox(p, "sluice_iron", (2.20, 0.36, 0.20), (0.0, 0.22, sz * 2.70), fc.C_RUST, ch=0.025)
        for sx in (-0.82, 0.82):
            gcyl_rot(p, "sluice_iron", 0.18, 0.22, 0.20, (sx, 0.22, sz * 2.70), (math.pi * 0.5, 0, 0), fc.C_IRON_DK, segs=8)
        # Sweeper plow descending near rail head with drop hanger brackets tied solidly to bumper
        gbox_rot(p, "sluice_iron", (1.68, 0.44, 0.14), (0.0, -0.44, sz * 2.48), (sz * 0.35, 0.0, 0.0), fc.C_IRON_BRIGHT)
        for sx in (-0.64, 0.64):
            gbeam(p, "sluice_iron", (sx, 0.18, sz * 2.58), (sx, -0.42, sz * 2.48), 0.12, fc.C_IRON_DK)
    # Center saddle gusset receiving the incoming bridge truss chords (z=±1.65)
    for sz in (-1.0, 1.0):
        cbox(p, "sluice_iron", (1.28, 0.30, 0.72), (-0.52, 0.72, sz * 1.65), fc.C_IRON, ch=0.025)
    # Drive motor cylinder peeking out beneath the bathtub hood
    gcyl_rot(p, "sluice_iron", 0.46, 0.46, 1.38, (0.0, 0.92, 0.0), (math.pi * 0.5, 0, 0), fc.C_IRON_MID, segs=10)

    # STOLEN UPSIDE-DOWN CLAWFOOT BATHTUB bolted over the drive motor (vertex-colored porcelain on sluice_iron -> 3 draws total!)
    # Rolled white/cream chipped porcelain rim resting flat on carriage deck (y=0.62)
    cbox(p, "sluice_iron", (1.76, 0.16, 2.76), (0.0, 0.70, 0.0), fc.C_PORCELAIN, ch=0.06)
    # Curved upturned tub body sloping gently narrower at the keel/top belly
    cbox(p, "sluice_iron", (1.56, 0.48, 2.46), (0.0, 0.98, 0.0), fc.C_PORCELAIN, ch=0.14)
    cbox(p, "sluice_iron", (1.30, 0.32, 2.04), (0.0, 1.32, 0.0), fc.C_PORCELAIN_CHIP, ch=0.12)
    # Molded porcelain tub drain bump + 4 stubby BRASS CLAW FEET sticking skyward!
    gcyl(p, "sluice_iron", 0.14, 0.14, 0.08, (0.0, 1.50, -0.78), fc.C_BRASS, segs=8)
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            gbeam(p, "sluice_iron", (sx * 0.54, 1.36, sz * 0.86), (sx * 0.68, 1.62, sz * 1.00), 0.11, fc.C_BRASS_DK)
            cbox(p, "sluice_iron", (0.16, 0.10, 0.16), (sx * 0.70, 1.62, sz * 1.02), fc.C_BRASS, ch=0.02)
    # Heavy bolted hold-down iron straps clamping the stolen bathtub to the carriage!
    for sz in (-0.65, 0.65):
        cbox(p, "sluice_iron", (1.84, 0.88, 0.14), (0.0, 1.04, sz), fc.C_IRON_DK, ch=0.015)

    # Caged amber WARNING LAMP on outboard corner (reaching y≈1.62 m!)
    lx, ly, lz = 0.88, 0.92, -2.18
    gcyl(p, "sluice_iron", 0.10, 0.12, 0.42, (lx, 0.72, lz), fc.C_IRON_DK, segs=8)
    gcyl(p, "sluice_iron", 0.22, 0.20, 0.10, (lx, ly, lz), fc.C_BRASS_DK, segs=10)
    gcyl(p, "sluice_iron", 0.16, 0.16, 0.28, (lx, ly + 0.19, lz), fc.C_LAMP, segs=10)
    gcyl(p, "sluice_iron", 0.21, 0.14, 0.10, (lx, ly + 0.36, lz), fc.C_IRON_DK, segs=10)
    for k in range(4):
        a = k * math.pi * 0.5 + math.pi * 0.25
        gbeam(p, "sluice_iron", (lx + math.cos(a) * 0.19, ly, lz + math.sin(a) * 0.19),
              (lx + math.cos(a) * 0.19, ly + 0.36, lz + math.sin(a) * 0.19), 0.028, fc.C_BRASS_DK)

    # Rivets along side girder faces
    for sx in (-1.0, 1.0):
        for rz in (-2.2, -1.0, 0.0, 1.0, 2.2):
            hex_bolt(p, "sluice_iron", (sx * 1.27, 0.42, rz), (sx, 0, 0), r=0.045, h=0.05, color=fc.C_IRON_BRIGHT)

    fc.finish_foundry(p, (0.0, 0.0, 0.0), parent=root, rust_amt=0.18)


def build():
    fc.setup_foundry_slots()
    root = common.empty("fd_bridge_end")
    _add_body(root)
    _add_wheel(root, "Wheel_1", -WHEEL_Z)
    _add_wheel(root, "Wheel_2", WHEEL_Z)
    fc.export_foundry(root, "fd_bridge_end", max_tris=4000, max_draws=3)


if __name__ == "__main__":
    build()
