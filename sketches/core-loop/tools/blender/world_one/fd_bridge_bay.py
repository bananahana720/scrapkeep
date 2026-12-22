"""Brindle's foundry: fd_bridge_bay.glb (10.0 x 3.4 x 4.2 m).

One modular bay of the 120 m diametral crane bridge (12x bays meet seamlessly at x=±5.0).
Pivot at the centre of the lower chord (x=0, y=0, z=0):
  - Twin riveted steel trusses 2.8 m tall (y=0..2.8), 3.3 m apart (z=±1.65)
  - Wide I-beam lower & upper chords with dark rivet gussets (crisp silhouette from 12 m below!)
  - Cross ties & diagonal underside wind bracing
  - Timber plank walkway (`timber_beam`, horizontal grain) with real shadow gaps
  - Stolen ship's rail along +Z side (curved stanchions, top wooden taffrail, mid pipes)
  - Stolen park-bench green slats welded into truss side knees so rotated/mirrored copies vary

Budget: <= 2,500 tris, <= 2 draws (sluice_iron + timber_beam).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/fd_bridge_bay.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _foundry_common as fc  # noqa: E402
from _foundry_common import Part, gbox, gbox_rot, gcyl, gcyl_rot, gbeam, g, gtube  # noqa: E402

def cbox(p, slot, size, loc, color):
    """Unchamfered structural box to keep repeated 12x sky bridge bays lean (<=2500 T)."""
    return gbox(p, slot, size, loc, color)
import common  # noqa: E402

BAY_L = 10.0
HALF_L = BAY_L * 0.5
TRUSS_Z = 1.65
TRUSS_H = 2.80


def build():
    fc.setup_foundry_slots()
    root = common.empty("fd_bridge_bay")
    p = Part("BridgeBay")

    # Twin I-beam trusses at z = ±1.65
    for sz in (-1.0, 1.0):
        tz = sz * TRUSS_Z
        # Lower & upper chords: wide flanges + recessed web for crisp shadow lines from below!
        for cy in (0.0, TRUSS_H):
            cbox(p, "sluice_iron", (BAY_L, 0.14, 0.56), (0.0, cy - 0.18, tz), fc.C_IRON_DK)
            cbox(p, "sluice_iron", (BAY_L, 0.14, 0.56), (0.0, cy + 0.18, tz), fc.C_IRON)
            cbox(p, "sluice_iron", (BAY_L, 0.24, 0.20), (0.0, cy, tz), fc.C_IRON_MID)
        # Matching bolted end-joint splice plates at x = ±5.0 (meeting next bay seamlessly!)
        for sx in (-1.0, 1.0):
            ex = sx * (HALF_L - 0.12)
            cbox(p, "sluice_iron", (0.24, TRUSS_H + 0.56, 0.52), (ex, TRUSS_H * 0.5, tz), fc.C_IRON_DK)
            # Small stolen brass/bright bolt heads showing at joint seam
            for by in (0.0, 1.40, TRUSS_H):
                cbox(p, "sluice_iron", (0.28, 0.14, 0.62), (ex, by, tz), fc.C_IRON_BRIGHT if by == 0.0 else fc.C_RUST)
        # Internal verticals splitting 10 m into 4x 2.5 m Warren/Pratt panels
        for vx in (-2.5, 0.0, 2.5):
            cbox(p, "sluice_iron", (0.22, TRUSS_H - 0.20, 0.24), (vx, TRUSS_H * 0.5, tz), fc.C_IRON)
            # Gusset corner knees
            cbox(p, "sluice_iron", (0.56, 0.34, 0.14), (vx, 0.26, tz - sz * 0.10), fc.C_IRON_DK)
        # Diagonal truss braces (alternating Warren pattern)
        diags = [(-4.88, 0.16, -2.5, TRUSS_H - 0.16), (-2.5, TRUSS_H - 0.16, 0.0, 0.16),
                 (0.0, 0.16, 2.5, TRUSS_H - 0.16), (2.5, TRUSS_H - 0.16, 4.88, 0.16)]
        for x0, y0, x1, y1 in diags:
            gbeam(p, "sluice_iron", (x0, y0, tz), (x1, y1, tz), 0.18, fc.C_IRON)

        # Asymmetric stolen park-bench green slats bolted onto truss bay with iron strap brackets
        if sz < 0:
            for bx0, y_off in ((-1.25, 0.0), (3.65, 0.90)):
                # Twin vertical steel mounting straps tying all 3 slats back into truss frame
                for sx_off in (-0.82, 0.82):
                    cbox(p, "sluice_iron", (0.12, 0.82, 0.24), (bx0 + sx_off, 0.81 + y_off, tz - 0.14), fc.C_IRON_DK)
                for k in range(3):
                    by = 0.55 + k * 0.26 + y_off
                    cbox(p, "timber_beam", (2.15, 0.16, 0.09), (bx0, by, tz - 0.22), fc.C_BENCH_GREEN)

    # Transverse floor cross-ties & overhead wind bracing between z = -1.65 and +1.65
    for cx in (-4.88, -2.5, 0.0, 2.5, 4.88):
        # Heavy bottom cross-tie girder visible from straight below (extends slightly past +Z for rail outrigger)
        ext = 0.22 if cx in (-2.5, 0.0, 2.5) else 0.0
        cbox(p, "sluice_iron", (0.28, 0.28, TRUSS_Z * 2.0 + 0.42 + ext), (cx, -0.14, ext * 0.5), fc.C_IRON_DK)
        # Upper tie beam
        cbox(p, "sluice_iron", (0.22, 0.22, TRUSS_Z * 2.0), (cx, TRUSS_H, 0.0), fc.C_IRON)
    # Underside horizontal X wind-bracing (dramatic industrial criss-cross from 12 m below!)
    for bx0, bx1 in ((-4.88, 0.0), (0.0, 4.88)):
        gbeam(p, "sluice_iron", (bx0, -0.14, -TRUSS_Z + 0.12), (bx1, -0.14, TRUSS_Z - 0.12), 0.12, fc.C_IRON_MID)
        gbeam(p, "sluice_iron", (bx0, -0.14, TRUSS_Z - 0.12), (bx1, -0.14, -TRUSS_Z + 0.12), 0.12, fc.C_IRON_MID)
    # Overhead diagonal wind tie
    gbeam(p, "sluice_iron", (-2.5, TRUSS_H, -TRUSS_Z + 0.12), (2.5, TRUSS_H, TRUSS_Z - 0.12), 0.11, fc.C_IRON_DK)

    # Timber plank walkway along lower deck (leaving clear center gap or flanking catwalk boards for trolley visibility!)
    # Narrow side-service planks (z in [0.55..1.48] and z in [-1.48..-0.55]) with crisp underside grain
    for side in (-1.0, 1.0):
        for k in range(3):
            pz = side * (0.72 + k * 0.30)
            cbox(p, "timber_beam", (BAY_L, 0.09, 0.24), (0.0, 0.06, pz),
                 fc.C_WOOD if (k % 2 == 0) else fc.C_WOOD_DK)

    # STOLEN SHIP'S RAIL on +Z side (outboard side reaching z = +2.10, exact 4.20 m total width!)
    rail_z = 2.04
    for rx in (-4.4, -2.2, 0.0, 2.2, 4.4):
        # Bracket tying stanchion foot cleanly back into cross-tie/truss chord
        cbox(p, "sluice_iron", (0.14, 0.18, 0.56), (rx, -0.02, 1.80), fc.C_IRON_DK)
        # Slightly curved forged ship's stanchion post rising above lower chord
        gtube(p, "sluice_iron", [
            (rx, 0.0, 1.98), (rx, 0.58, 2.04), (rx, 1.12, 1.98),
        ], 0.055, segs=6, color=fc.C_BRASS_DK if rx == 0.0 else fc.C_IRON_BRIGHT)
    # Top polished wooden ship's taffrail (`timber_beam`) + twin mid steel guard pipes
    cbox(p, "timber_beam", (BAY_L, 0.10, 0.16), (0.0, 1.16, 1.98), fc.C_WOOD)
    cbox(p, "sluice_iron", (BAY_L, 0.06, 0.06), (0.0, 0.72, 2.03), fc.C_IRON_BRIGHT)
    cbox(p, "sluice_iron", (BAY_L, 0.06, 0.06), (0.0, 0.38, 2.01), fc.C_IRON_BRIGHT)

    # Minor outer chord wear flange on -Z side to balance total width symmetric around Z=0 -> z=[-2.10, +2.10]!
    cbox(p, "sluice_iron", (BAY_L, 0.14, 0.24), (0.0, -0.08, -1.98), fc.C_IRON_DK)

    # Peak bracket clip on top chord to hit exact ~3.40 m total height (y in [-0.35, +3.05])
    cbox(p, "sluice_iron", (0.64, 0.18, 0.36), (0.0, TRUSS_H + 0.22, -TRUSS_Z), fc.C_RUST)

    fc.finish_foundry(p, (0.0, 0.0, 0.0), parent=root, rust_amt=0.16, route_grain=False)
    fc.export_foundry(root, "fd_bridge_bay", max_tris=2500, max_draws=2)


if __name__ == "__main__":
    build()
