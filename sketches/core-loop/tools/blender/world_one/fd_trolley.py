"""Brindle's foundry: fd_trolley.glb (4.5 x 2.2 x 4.1 m).

The hoist trolley riding inside the 120 m crane bridge:
  - `Body`  : riveted steel frame, 4 small double-flanged wheels, fairlead cable sheaves at
              x=±1.6, y=-0.58, z=0.0 (where 0.115 m cables drop to Brindle's chair!),
              underside stolen yellow road-sign patch, hanging centre hook block & ship's rail
  - `Drum_1`: grooved hoist cable drum at x=-1.15, y=0.52, z=0.0 (rotates around local X)
  - `Drum_2`: grooved hoist cable drum at x=+1.15, y=0.52, z=0.0 (rotates around local X)

Pivot at the centre of the frame (0, 0, 0).
Budget: <= 4,000 tris, <= 3 draws (sluice_iron + signal_orange + teal_paint).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/fd_trolley.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _foundry_common as fc  # noqa: E402
from _foundry_common import Part, cbox, gbox_rot, gcyl, gcyl_rot, gbeam, g, gpipe_shell, gtorus, gtube, hex_bolt  # noqa: E402
import common  # noqa: E402


def _add_drum(root, name, dx):
    dy, dz = 0.48, 0.0
    p = Part(name)
    # Grooved hoist cable drum revolving around local Z (rot_g=(pi/2, 0, 0))
    prof = [(0.10, -0.82), (0.58, -0.82), (0.58, -0.68)]
    # 7 cable groove ridges along the barrel
    n_g = 7
    for i in range(n_g):
        z0 = -0.64 + i * 0.185
        prof.append((0.40, z0))
        prof.append((0.46, z0 + 0.09))
    prof.extend([(0.40, 0.66), (0.58, 0.68), (0.58, 0.82), (0.10, 0.82)])
    gpipe_shell(p, "sluice_iron", prof, segs=16, loc_g=(dx, dy, dz), rot_g=(math.pi * 0.5, 0.0, 0.0), color=fc.C_IRON_BRIGHT)
    # Brass drive gear ring on rear cheek
    gcyl_rot(p, "sluice_iron", 0.62, 0.62, 0.14, (dx, dy, 0.88), (math.pi * 0.5, 0.0, 0.0), fc.C_BRASS, segs=12)
    # Steel shaft stubs engaging Body bearings
    gcyl_rot(p, "sluice_iron", 0.14, 0.14, 2.04, (dx, dy, 0.0), (math.pi * 0.5, 0.0, 0.0), fc.C_IRON_DK, segs=8)
    fc.finish_foundry(p, (dx, dy, dz), parent=root, rust_amt=0.10)


def _add_body(root):
    p = Part("Body")
    # Heavy riveted steel perimeter frame (width 4.46, depth 4.06; wheels sit cleanly outboard at z=±1.72!)
    for sz in (-1.0, 1.0):
        cbox(p, "sluice_iron", (4.44, 0.38, 0.28), (0.0, 0.16, sz * 1.44), fc.C_IRON_DK, ch=0.03)
    for sx in (-1.0, 1.0):
        cbox(p, "sluice_iron", (0.34, 0.44, 3.24), (sx * 2.05, 0.08, 0.0), fc.C_IRON, ch=0.03)
    # Center longitudinal saddle spine supporting drums and underside hook block
    cbox(p, "sluice_iron", (3.88, 0.28, 1.88), (0.0, -0.06, 0.0), fc.C_IRON_DK, ch=0.03)
    # Drum pedestal bearing cheeks at z = ±1.02
    for dx in (-1.15, 1.15):
        for sz in (-1.0, 1.0):
            cbox(p, "sluice_iron", (0.48, 0.72, 0.28), (dx, 0.32, sz * 1.04), fc.C_IRON, ch=0.025)
    # Four small double-flanged bogie wheels gripping the inner bridge rails (z = ±1.65)
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            wx, wy, wz = sx * 1.62, -0.04, sz * 1.65
            gpipe_shell(p, "sluice_iron", [
                (0.08, -0.34), (0.40, -0.34), (0.40, -0.24),
                (0.32, -0.22), (0.32, 0.22), (0.40, 0.24),
                (0.40, 0.34), (0.08, 0.34),
            ], segs=12, loc_g=(wx, wy, wz), rot_g=(math.pi * 0.5, 0.0, 0.0), color=fc.C_IRON_BRIGHT)
            gcyl_rot(p, "sluice_iron", 0.10, 0.10, 0.78, (wx, wy, wz), (math.pi * 0.5, 0.0, 0.0), fc.C_BRASS_DK, segs=8)
            # Axle drop bracket tying wheel into frame rail
            cbox(p, "sluice_iron", (0.32, 0.36, 0.80), (wx, 0.18, wz), fc.C_IRON_DK, ch=0.02)

    # Exact CABLE FAIRLEAD SHEAVE BLOCKS at x = ±1.6, y = -0.58, z = 0.0 (where 0.115 m cables leave!)
    for sx in (-1.0, 1.0):
        fx = sx * 1.60
        # Twin cheek straps dropping down from under-deck spine
        cbox(p, "sluice_iron", (0.56, 0.48, 0.64), (fx, -0.34, 0.0), fc.C_IRON_DK, ch=0.025)
        # Grooved brass cable fairlead collar right at y=-0.58
        gcyl(p, "sluice_iron", 0.24, 0.28, 0.18, (fx, -0.58, 0.0), fc.C_BRASS, segs=10)
        gcyl(p, "sluice_iron", 0.12, 0.12, 0.24, (fx, -0.58, 0.0), fc.C_IRON_DK, segs=8)

    # Hanging CENTRE HOOK BLOCK beneath the belly (dramatic silhouette against the sky from 10 m below!)
    cbox(p, "sluice_iron", (0.86, 0.54, 0.72), (0.0, -0.44, 0.0), fc.C_TEAL, ch=0.04)
    # Brass pulley cheek ring & forged steel crane hook reaching y=-1.10
    gcyl_rot(p, "sluice_iron", 0.26, 0.26, 0.16, (0.0, -0.44, 0.0), (math.pi * 0.5, 0.0, 0.0), fc.C_BRASS, segs=10)
    gtube(p, "sluice_iron", [
        (0.0, -0.68, 0.0), (0.0, -0.84, 0.0), (0.16, -0.98, 0.0),
        (0.06, -1.10, 0.0), (-0.16, -1.04, 0.0), (-0.22, -0.88, 0.0),
    ], 0.075, segs=6, color=fc.C_IRON_BRIGHT)

    # STOLEN YELLOW DIAMOND/SQUARE ROAD SIGN bolted flat to the underside plate (seen by player below!)
    gbox_rot(p, "sluice_iron", (1.28, 0.08, 1.28), (0.0, -0.22, 0.0), (0.0, math.pi * 0.25, 0.0), fc.C_SIGN_YELLOW)
    gbox_rot(p, "sluice_iron", (1.06, 0.09, 1.06), (0.0, -0.23, 0.0), (0.0, math.pi * 0.25, 0.0), fc.C_IRON_DK)
    gbox_rot(p, "sluice_iron", (0.94, 0.10, 0.94), (0.0, -0.24, 0.0), (0.0, math.pi * 0.25, 0.0), fc.C_SIGN_YELLOW)
    # Painted red hazard bumper bars across front & back of trolley skirt
    for sz in (-1.0, 1.0):
        cbox(p, "sluice_iron", (3.60, 0.20, 0.12), (0.0, 0.02, sz * 1.88), fc.C_HAZARD, ch=0.015)

    # Stolen curved ship's pipe guard rail mounted along side deck (z=+1.94, y reaching ~1.08 m -> total H≈2.2 m)
    for rx in (-1.65, -0.55, 0.55, 1.65):
        gbeam(p, "sluice_iron", (rx, 0.22, 1.76), (rx, 1.04, 1.96), 0.055, fc.C_BRASS_DK)
    cbox(p, "sluice_iron", (3.60, 0.09, 0.09), (0.0, 1.04, 1.96), fc.C_BRASS)
    cbox(p, "sluice_iron", (3.60, 0.06, 0.06), (0.0, 0.64, 1.86), fc.C_IRON_BRIGHT)
    # Small operator toolbox bolted opposite the rail (z=-1.68)
    cbox(p, "sluice_iron", (0.96, 0.52, 0.52), (0.0, 0.46, -1.65), fc.C_TEAL_DK, ch=0.03)

    fc.finish_foundry(p, (0.0, 0.0, 0.0), parent=root, rust_amt=0.16)


def build():
    fc.setup_foundry_slots()
    root = common.empty("fd_trolley")
    _add_body(root)
    _add_drum(root, "Drum_1", -1.15)
    _add_drum(root, "Drum_2", 1.15)
    fc.export_foundry(root, "fd_trolley", max_tris=4000, max_draws=3)


if __name__ == "__main__":
    build()
