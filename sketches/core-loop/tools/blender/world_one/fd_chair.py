"""Brindle's foundry: fd_chair.glb (3.6 x 3.2 x 2.75 m).

The Admiral's suspended chair: a tufted oxblood dentist's/barber's chair bolted to a
ship's brass binnacle pedestal/back housing, armrests with two brass-caged order lamps
that light when he gives an order, a flared brass megaphone horn, and a stolen pedal-car
footrest hanging below.

Coordinate contract (matches src/presentation/brindle_perch.gd EXACTLY):
  - Brindle (4 m tall) sits at (0, -0.2, 0), facing -Z.
  - Cables attach at (-1.56, 1.45, 0.97) and (+1.56, 1.45, 0.97).
  - Nodes: `Frame`, `Lamp_L`, `Lamp_R`, `Horn`.

Budget: <= 9,000 tris, per-node draws.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/fd_chair.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _foundry_common as fc  # noqa: E402
from _foundry_common import Part, cbox, gbox_rot, gcyl, gcyl_rot, gbeam, g, hex_bolt, gtube, gtorus, gpipe_shell  # noqa: E402
import common  # noqa: E402


def _add_frame(root):
    p = Part("Frame")
    # Heavy riveted under-seat iron frame cradle (y=-0.62..-0.34, width 3.30, depth 2.38)
    cbox(p, "sluice_iron", (3.26, 0.28, 2.24), (0.0, -0.48, 0.06), fc.C_IRON_DK, ch=0.04)
    # Bolted perimeter brass trim rail wrapping seat pan
    for sx in (-1, 1):
        cbox(p, "sluice_iron", (0.18, 0.20, 2.40), (sx * 1.66, -0.34, 0.06), fc.C_BRASS_DK, ch=0.03)
    cbox(p, "sluice_iron", (3.50, 0.20, 0.18), (0.0, -0.34, -1.14), fc.C_BRASS, ch=0.03)
    cbox(p, "sluice_iron", (3.50, 0.20, 0.18), (0.0, -0.34, 1.24), fc.C_BRASS_DK, ch=0.03)

    # Tufted oxblood barber/dentist chair seat cushion (top right at y=-0.20 for Brindle!)
    # Use 3x2 slightly pillowed cushion cells with dark recessed tuft lines
    for ix in (-1, 0, 1):
        for iz in (-1, 1):
            cbox(p, "teal_paint", (0.98, 0.20, 1.02), (ix * 1.00, -0.30, iz * 0.52 - 0.02),
                 fc.C_LEATHER if (ix + iz) % 2 == 0 else fc.mix3(fc.C_LEATHER, fc.C_LEATHER_DK, 0.18), ch=0.05)
            # Brass tuft button dimple
            gcyl(p, "sluice_iron", 0.055, 0.055, 0.05, (ix * 1.00, -0.195, iz * 0.52 - 0.02), fc.C_BRASS, segs=6)
    # Rolled front knee bolster lip (z=-1.08, y=-0.25)
    gcyl_rot(p, "teal_paint", 0.14, 0.14, 3.06, (0.0, -0.28, -1.04), (0, 0, math.pi * 0.5), fc.C_LEATHER, segs=10)

    # Ornate cast-iron hydraulic dentist-chair pedestal underneath seat (y=-1.26..-0.58)
    gpipe_shell(p, "sluice_iron", [
        (0.05, -1.24), (0.56, -1.24), (0.64, -1.14), (0.52, -0.96),
        (0.46, -0.60), (0.05, -0.60),
    ], segs=14, loc_g=(0.0, 0.0, 0.10), color=fc.C_IRON_DK)
    # Brass pump collar + lever stub protruding left side of pedestal
    gcyl(p, "sluice_iron", 0.54, 0.54, 0.14, (0.0, -0.82, 0.10), fc.C_BRASS_DK, segs=14)
    gbeam(p, "sluice_iron", (-0.42, -0.94, 0.10), (-1.18, -0.88, -0.12), 0.10, fc.C_BRASS)

    # STOLEN PEDAL-CAR FOOTREST hanging below the front of the chair (z=-1.36..-0.28, y=-1.30..-0.50)!
    # Twin curved iron hanger struts from under-seat frame down to footrest deck
    for sx in (-1.0, 1.0):
        gtube(p, "sluice_iron", [
            (sx * 0.86, -0.56, -0.82),
            (sx * 0.86, -0.94, -1.02),
            (sx * 0.78, -1.22, -1.10),
        ], 0.085, segs=8, color=fc.C_IRON)
    # Cross-axle connecting pedestal bottom to footrest rear
    gbeam(p, "sluice_iron", (0.0, -1.16, 0.05), (0.0, -1.22, -0.98), 0.16, fc.C_IRON_DK)
    # Stamped red pedal-car nose shell & rolled brass bumper rim
    cbox(p, "signal_orange", (1.88, 0.12, 0.62), (0.0, -1.24, -1.06), fc.C_DOOR_RUST, ch=0.03)
    gtube(p, "sluice_iron", [
        (-0.96, -1.20, -1.32), (-0.64, -1.20, -1.375), (0.0, -1.20, -1.375),
        (0.64, -1.20, -1.375), (0.96, -1.20, -1.32),
    ], 0.065, segs=8, color=fc.C_BRASS)
    # Anti-slip tread bars + twin miniature bicycle pedals sticking up!
    for tx in (-0.72, -0.36, 0.0, 0.36, 0.72):
        cbox(p, "sluice_iron", (0.08, 0.06, 0.46), (tx, -1.16, -1.04), fc.C_IRON_BRIGHT)
    for sx in (-0.52, 0.52):
        cbox(p, "sluice_iron", (0.28, 0.09, 0.14), (sx, -1.04, -0.90), fc.C_IRON_DK, ch=0.015)
        gbeam(p, "sluice_iron", (sx, -1.06, -0.90), (sx, -1.18, -0.78), 0.055, fc.C_IRON_BRIGHT)

    # Riveted corner gusset bands + rivets across the iron backrest plate
    for ry in (0.18, 0.86):
        cbox(p, "sluice_iron", (2.48, 0.12, 0.26), (0.0, ry, 1.15), fc.C_IRON, ch=0.015)
        for bx in (-1.05, -0.72, 0.72, 1.05):
            hex_bolt(p, "sluice_iron", (bx, ry, 1.28), (0, 0, 1), r=0.036, h=0.04, color=fc.C_IRON_BRIGHT)
    # Reclined upholstered backrest with brass frame tubing (z≈0.96..1.20)
    cbox(p, "sluice_iron", (2.52, 1.66, 0.22), (0.0, 0.56, 1.12), fc.C_IRON_DK, ch=0.04)
    # Tufted leather backrest cushion panels
    for ix in (-0.62, 0.62):
        for iy in (0.14, 0.90):
            cbox(p, "teal_paint", (1.06, 0.68, 0.20), (ix, iy, 0.98), fc.C_LEATHER, ch=0.045)
            gcyl_rot(p, "sluice_iron", 0.05, 0.05, 0.05, (ix, iy, 0.88), (math.pi * 0.5, 0, 0), fc.C_BRASS, segs=6)
    # Curved tubular brass backrest arch reaching y=+1.82
    gtube(p, "sluice_iron", [
        (-1.32, -0.28, 1.10), (-1.32, 1.24, 1.12), (-0.82, 1.64, 1.12),
        (0.0, 1.76, 1.12), (0.82, 1.64, 1.12), (1.32, 1.24, 1.12), (1.32, -0.28, 1.10),
    ], 0.09, segs=8, color=fc.C_BRASS)
    # Upholstered barber headrest roll (peaking near y=1.88 m)
    gcyl_rot(p, "teal_paint", 0.16, 0.16, 1.18, (0.0, 1.68, 1.00), (0, 0, math.pi * 0.5), fc.C_LEATHER, segs=10)

    # SHIP'S BRASS BINNACLE bolted cleanly onto the REAR face of the backrest (z=+1.32, clear of seat/rider!)
    gpipe_shell(p, "sluice_iron", [
        (0.04, 0.0), (0.38, 0.0), (0.34, 0.18), (0.30, 0.92),
        (0.36, 1.08), (0.36, 1.38), (0.30, 1.56), (0.04, 1.56),
    ], segs=14, loc_g=(0.0, 0.16, 1.32), color=fc.C_BRASS)
    # Domed binnacle hood & brass bezel rim at top back
    gcyl_rot(p, "sluice_iron", 0.28, 0.28, 0.18, (0.0, 1.48, 1.36), (math.pi * 0.5, 0, 0), fc.C_IRON_DK, segs=12)
    # Twin ship's binnacle compensator spheres ("Kelvin balls") bolted on REAR face (clear of front!)
    for sx in (-1.0, 1.0):
        gbeam(p, "sluice_iron", (sx * 0.30, 1.08, 1.32), (sx * 0.80, 1.08, 1.32), 0.10, fc.C_BRASS_DK)
        p.uv("signal_orange", 0.20, u=10, v=8, loc=g(sx * 0.84, 1.12, 1.32),
             color=fc.C_SIGN_RUST if sx < 0 else fc.C_SIGN_GREEN)

    # Twin sweeping armrests rising to exact lamp & cable anchor points (±1.56, 1.45, 0.97)!
    for sx in (-1.0, 1.0):
        ax = sx * 1.56
        # Heavy curved side bracket stanchion connecting seat pan -> armrest -> rear cable pillar
        cbox(p, "sluice_iron", (0.34, 1.58, 0.42), (ax, 0.44, 0.97), fc.C_IRON_DK, ch=0.03)
        # Forward sloping brass armrest bar (sits cleanly BELOW leather armrest pad!)
        gtube(p, "sluice_iron", [
            (ax, 0.56, 0.95), (ax, 0.57, -0.05), (ax, 0.50, -0.68), (sx * 1.48, -0.26, -0.78),
        ], 0.135, segs=8, color=fc.C_BRASS)
        # Armrest leather grip pad
        cbox(p, "teal_paint", (0.32, 0.14, 1.18), (ax, 0.74, 0.10), fc.C_LEATHER, ch=0.03)
        # Rear corner gusset tying armrest tower solidly to backrest brass arch
        gbeam(p, "sluice_iron", (ax, 1.08, 0.97), (sx * 1.24, 1.12, 1.12), 0.16, fc.C_BRASS_DK)
        # Forged iron post cap & protective steel arch bail clearing the lamp cleanly above (±1.56, 1.45, 0.97)
        cbox(p, "sluice_iron", (0.48, 0.16, 0.48), (ax, 1.20, 0.97), fc.C_IRON_DK, ch=0.02)
        gtube(p, "sluice_iron", [
            (ax - 0.24, 1.24, 0.97),
            (ax - 0.27, 1.56, 0.97),
            (ax - 0.16, 1.78, 0.97),
            (ax + 0.00, 1.83, 0.97),
            (ax + 0.16, 1.78, 0.97),
            (ax + 0.27, 1.56, 0.97),
            (ax + 0.24, 1.24, 0.97),
        ], 0.038, segs=6, color=fc.C_IRON_BRIGHT)

    # Side engine-order telegraph lever on LEFT armrest (for barking orders!)
    gcyl_rot(p, "sluice_iron", 0.20, 0.20, 0.14, (-1.72, 0.64, -0.35), (0, 0, math.pi * 0.5), fc.C_BRASS, segs=10)
    gbeam(p, "sluice_iron", (-1.74, 0.64, -0.35), (-1.74, 1.06, -0.58), 0.055, fc.C_IRON_DK)
    gcyl_rot(p, "signal_orange", 0.065, 0.065, 0.24, (-1.74, 1.10, -0.60), (0, 0, math.pi * 0.5), fc.C_SIGN_RUST, segs=8)

    # Corner hex rivets tying cradle together
    for sx in (-1.45, 0.0, 1.45):
        hex_bolt(p, "sluice_iron", (sx, -0.34, -1.23), (0, 0, -1), r=0.045, h=0.05, color=fc.C_IRON_BRIGHT)

    fc.finish_foundry(p, (0.0, 0.0, 0.0), parent=root, rust_amt=0.14)


def _add_lamp(root, name, sx):
    """Brass-caged marine order lamp right on top of armrest post at (±1.56, 1.40, 0.97)."""
    lx, ly, lz = sx * 1.56, 1.40, 0.97
    p = Part(name)
    # Cast brass bulkhead base ring
    gcyl(p, "sluice_iron", 0.24, 0.22, 0.12, (lx, ly - 0.14, lz), fc.C_BRASS_DK, segs=12)
    # Thick amber glass cylinder (`lamp` slot — fight swaps colour/lights when ordering!)
    gcyl(p, "lamp", 0.18, 0.18, 0.28, (lx, ly + 0.04, lz), fc.C_LAMP, segs=12)
    # Domed brass cap hood on top
    gcyl(p, "sluice_iron", 0.23, 0.16, 0.10, (lx, ly + 0.20, lz), fc.C_BRASS, segs=12)
    # 4 vertical protective brass cage ribs wrapping the glass
    for k in range(4):
        a = k * math.pi * 0.5 + math.pi * 0.25
        cx, cz = lx + math.cos(a) * 0.205, lz + math.sin(a) * 0.205
        gbeam(p, "sluice_iron", (cx, ly - 0.12, cz), (cx, ly + 0.20, cz), 0.032, fc.C_BRASS_DK)
    # Middle hoop wire on cage
    gtorus(p, "sluice_iron", 0.205, 0.02, segs_major=12, segs_minor=6, loc_g=(lx, ly + 0.04, lz), color=fc.C_BRASS_DK)

    fc.finish_foundry(p, (lx, ly, lz), parent=root, weather=False)


def _add_horn(root):
    """Big spun-brass megaphone horn mounted on gimbal yoke on the right armrest/shoulder."""
    hx, hy, hz = 1.32, 1.18, -0.34
    p = Part("Horn")
    # Gimbal stanchion bracket bolted solidly into right armrest body
    cbox(p, "sluice_iron", (0.34, 0.36, 0.20), (1.42, 0.84, -0.34), fc.C_IRON_DK, ch=0.02)
    gbeam(p, "sluice_iron", (1.36, 0.98, -0.34), (1.32, 1.26, -0.34), 0.08, fc.C_BRASS_DK)
    # Flared spun megaphone horn pointing forward (-Z) slightly upward/outward
    gpipe_shell(p, "signal_orange", [
        (0.07, -0.36),
        (0.14, -0.14),
        (0.24, 0.14),
        (0.41, 0.50),
        (0.43, 0.56),   # rolled flared rim bead
        (0.37, 0.56),
        (0.19, 0.16),
        (0.10, -0.14),
        (0.04, -0.36),
    ], segs=16, loc_g=(hx, hy + 0.16, hz - 0.12), rot_g=(-math.pi * 0.5 - 0.10, 0.08, 0.0), color=fc.C_BRASS)
    # Internal acoustic cone bullet inside bell mouth + 3 radial spider struts anchoring it solidly
    gcyl_rot(p, "sluice_iron", 0.03, 0.10, 0.30,
             (hx - 0.02, hy + 0.19, hz - 0.38), (-math.pi * 0.5 - 0.10, 0.08, 0.0), fc.C_IRON_DK, segs=8)
    for k in range(3):
        sa = math.tau * k / 3.0
        gbeam(p, "sluice_iron", (hx - 0.02, hy + 0.19, hz - 0.34),
              (hx - 0.02 + math.cos(sa) * 0.30, hy + 0.19 + math.sin(sa) * 0.30, hz - 0.34),
              0.032, fc.C_IRON_DK)
    # Painted red hazard stripe collar around mouth bell
    gpipe_shell(p, "signal_orange", [
        (0.34, 0.39), (0.40, 0.49), (0.37, 0.49), (0.32, 0.39),
    ], segs=16, loc_g=(hx, hy + 0.16, hz - 0.12), rot_g=(-math.pi * 0.5 - 0.10, 0.08, 0.0), color=fc.C_SIGN_RUST)
    # Brass driver compression cap at back of horn
    gcyl_rot(p, "sluice_iron", 0.12, 0.10, 0.16,
             (hx + 0.03, hy + 0.12, hz + 0.24), (-math.pi * 0.5 - 0.10, 0.08, 0.0), fc.C_BRASS_DK, segs=8)

    fc.finish_foundry(p, (hx, hy, hz), parent=root, rust_amt=0.08)


def build():
    fc.setup_foundry_slots()
    root = common.empty("fd_chair")
    _add_frame(root)
    _add_lamp(root, "Lamp_L", -1.0)
    _add_lamp(root, "Lamp_R", 1.0)
    _add_horn(root)
    fc.export_foundry(root, "fd_chair", max_tris=9000, max_draws=20)


if __name__ == "__main__":
    build()
