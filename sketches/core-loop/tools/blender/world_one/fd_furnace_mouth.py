"""Brindle's foundry: fd_furnace_mouth.glb (6.5 x 6.8 x 3.8 m).

The furnace mouth on its 3.56 m swivel base:
  - `Swivel`  : riveted slewing ring (width 3.56 m), brass bull-gear teeth, yoke cradles
  - `Throat`  : flared cast-iron cupola shell, brick-lined 3.9 m throat, ash-shelf park-bench
                scroll brackets, hinge barrels, exhaust eyebrow hood, heat-blued lip
  - `Door_L`  : pivot at left hinge (-2.04, 3.85, -1.42). Somebody's stolen red wooden front
                door with recessed panels, brass doorknob, 3D letter slot, and raised number "47"
  - `Door_R`  : pivot at right hinge (+2.04, 3.85, -1.42). Heavy iron furnace door patched
                with a stolen octagonal red stop/yield road sign and bolted latch bar
  - `Plate_1`..`Plate_4`: four knock-off curved rim shields around the opening, each patched
                with stolen scrap (street-name sign, manhole lid, corrugated bumper plate,
                wheel-rim guard rib).

No baked light, no smoke, no molten metal — the fight draws those.
Budget: <= 9,000 tris, per-node draws.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/fd_furnace_mouth.py
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _foundry_common as fc  # noqa: E402
from _foundry_common import Part, cbox, gbox_rot, gcyl, gcyl_rot, gbeam, g, hex_bolt, gpipe_shell, gprism_z, gtorus  # noqa: E402
import common  # noqa: E402

CY = 3.85           # centre height of round furnace mouth
OPEN_R = 1.95       # exact 3.9 m clear opening diameter
RIM_Z = -1.42       # front face of mouth collar (opening faces -Z)
BACK_Z = 1.55       # back of furnace shell
DOOR_W = 1.98
DOOR_H = 3.92


def _add_swivel(root):
    p = Part("Swivel")
    # Exact 3.56 m outer diameter (R=1.78 m) riveted slewing turntable base
    gpipe_shell(p, "sluice_iron", [
        (0.05, 0.00), (1.78, 0.00), (1.78, 0.24),
        (1.62, 0.30), (1.62, 0.42), (1.50, 0.46),
        (1.50, 0.90), (1.68, 0.96), (1.68, 1.18),
        (0.05, 1.18),
    ], segs=24, color=fc.C_IRON_DK)
    # Brass bull-gear ring teeth around waist (y=0.48..0.88)
    for k in range(20):
        a = math.tau * k / 20.0
        tx, tz = math.cos(a) * 1.56, math.sin(a) * 1.56
        gbox_rot(p, "sluice_iron", (0.20, 0.36, 0.22), (tx, 0.68, tz), (0.0, -a, 0.0),
                 fc.C_BRASS if k % 2 == 0 else fc.C_BRASS_DK)
    # Heavy bolted deck-clamp lugs around lower flange
    for k in range(12):
        a = math.tau * k / 12.0 + math.pi / 12.0
        bx, bz = math.cos(a) * 1.66, math.sin(a) * 1.66
        hex_bolt(p, "sluice_iron", (bx, 0.24, bz), (0, 1, 0), r=0.075, h=0.09, color=fc.C_IRON_BRIGHT)
    # Twin cast-iron cradle yoke arms rising from swivel top into the lower cupola shell (below brick throat!)
    for sx in (-1.0, 1.0):
        gbox_rot(p, "sluice_iron", (0.68, 0.84, 1.85), (sx * 1.24, 1.50, 0.12), (0.0, 0.0, -sx * 0.16), fc.C_IRON_MID)
        # Gusset stiffening ribs on front/back of each yoke arm
        for sz in (-1.0, 1.0):
            gbeam(p, "sluice_iron", (sx * 1.44, 1.16, sz * 0.92), (sx * 1.48, 1.82, sz * 0.68), 0.18, fc.C_IRON_DK)
        # Stolen forged manhole cap bolted as bearing cover on yoke side
        gcyl_rot(p, "sluice_iron", 0.34, 0.34, 0.14, (sx * 1.60, 1.56, 0.12), (0, 0, math.pi * 0.5), fc.C_BRASS_DK, segs=12)
    # Central saddle bolster cleanly supporting lower cupola belly
    cbox(p, "sluice_iron", (2.65, 0.72, 2.15), (0.0, 1.38, 0.15), fc.C_IRON_DK, ch=0.05)
    # Grease fitting / brass inspection plate on front of swivel
    cbox(p, "sluice_iron", (0.86, 0.32, 0.12), (0.0, 0.68, -1.62), fc.C_BRASS, ch=0.02)
    for bx in (-0.32, 0.32):
        hex_bolt(p, "sluice_iron", (bx, 0.68, -1.68), (0, 0, -1), r=0.04, h=0.05, color=fc.C_IRON_DK)

    fc.finish_foundry(p, (0.0, 0.0, 0.0), parent=root, rust_amt=0.20)


def _add_throat(root):
    p = Part("Throat")
    # Main cylindrical/flared cast-iron cupola shell revolving around Godot Z axis (rot_g=(pi/2,0,0) maps +Y -> +Z)
    # So profile y runs from z_front = RIM_Z (-1.42) to z_back = BACK_Z (+1.55)
    gpipe_shell(p, "penstock_iron", [
        (OPEN_R + 0.18, -1.42),   # inner lip front
        (OPEN_R + 0.88, -1.42),   # outer collar front face
        (OPEN_R + 0.96, -1.24),   # rolled nose bead
        (OPEN_R + 0.82, -1.04),
        (OPEN_R + 0.72, -0.82),
        (OPEN_R + 0.78, 0.15),
        (OPEN_R + 0.64, 1.30),
        (OPEN_R + 0.42, 1.62),
        (0.08, 1.62),             # solid steel back cap (no open holes!)
        (0.08, 1.28),
        (OPEN_R + 0.04, 1.24),    # inside back wall behind bricks
        (OPEN_R + 0.04, -1.36),
    ], segs=24, loc_g=(0.0, CY, 0.0), rot_g=(math.pi * 0.5, 0.0, 0.0), color=fc.C_IRON_MID)

    # Thick refractory BRICK lining inside the 3.9 m throat (brick_infill slot!)
    # Ring of staggered arch brick voussoirs inside opening radius OPEN_R (1.95..2.16)
    gpipe_shell(p, "brick_infill", [
        (OPEN_R, -1.36),
        (OPEN_R + 0.22, -1.36),
        (OPEN_R + 0.22, 1.26),
        (OPEN_R, 1.26),
    ], segs=24, loc_g=(0.0, CY, 0.0), rot_g=(math.pi * 0.5, 0.0, 0.0), color=fc.C_BRICK)
    # Recessed scorched firebrick back wall so glowing interior reads with real brick texture
    gcyl_rot(p, "brick_infill", OPEN_R + 0.05, OPEN_R + 0.05, 0.18,
             (0.0, CY, 1.18), (math.pi * 0.5, 0.0, 0.0), fc.C_BRICK_SCORCH, segs=20)
    # Individual protruding arch keystone / voussoir bricks around the very front lip (breaks circular silhouette!)
    n_arch = 20
    for k in range(n_arch):
        a = math.tau * k / n_arch
        r_b = OPEN_R + 0.07 + (0.04 if k % 2 == 0 else 0.0)
        bx, by = math.cos(a) * r_b, CY + math.sin(a) * r_b
        col = fc.C_BRICK_SCORCH if math.sin(a) > 0.3 else fc.C_BRICK
        gbox_rot(p, "brick_infill", (0.28, 0.44, 0.34), (bx, by, -1.32), (0.0, 0.0, a), col)

    # Riveted circumferential boiler bands around outer cupola shell
    for bz in (-0.82, -0.05, 0.72):
        gpipe_shell(p, "sluice_iron", [
            (OPEN_R + 0.68, bz - 0.14),
            (OPEN_R + 0.88, bz - 0.14),
            (OPEN_R + 0.88, bz + 0.14),
            (OPEN_R + 0.68, bz + 0.14),
        ], segs=24, loc_g=(0.0, CY, 0.0), rot_g=(math.pi * 0.5, 0.0, 0.0), color=fc.C_IRON_MID if bz == -0.82 else fc.C_IRON_DK)
        for k in range(12):
            a = math.tau * k / 12.0 + (0.12 if bz == -0.05 else 0.0)
            rx, ry = math.cos(a) * (OPEN_R + 0.88), CY + math.sin(a) * (OPEN_R + 0.88)
            hex_bolt(p, "sluice_iron", (rx, ry, bz), (math.cos(a), math.sin(a), 0),
                     r=0.055, h=0.07, color=fc.C_IRON_BRIGHT)

    # Heavy cast-iron mouth bezel with worn bare-metal rim edge so silhouette reads cleanly at 40 m
    gpipe_shell(p, "sluice_iron", [
        (OPEN_R + 0.16, -1.52),
        (OPEN_R + 0.54, -1.52),
        (OPEN_R + 0.62, -1.36),
        (OPEN_R + 0.16, -1.36),
    ], segs=24, loc_g=(0.0, CY, 0.0), rot_g=(math.pi * 0.5, 0.0, 0.0), color=fc.C_IRON_BRIGHT)
    # Soot eyebrow hood projecting slightly forward over upper arc (reaches z=-1.86)
    gpipe_shell(p, "penstock_iron", [
        (OPEN_R + 0.42, -1.86),
        (OPEN_R + 0.72, -1.86),
        (OPEN_R + 0.86, -1.36),
        (OPEN_R + 0.52, -1.36),
    ], segs=12, a0=math.radians(28.0), a1=math.radians(152.0),
        loc_g=(0.0, CY, 0.0), rot_g=(math.pi * 0.5, 0.0, 0.0), color=fc.C_IRON_MID)

    # Top forged lifting/flue crown reaching exact height y=6.80 m
    gbox_rot(p, "sluice_iron", (2.10, 0.56, 1.45), (0.0, 6.52, 0.35), (0, 0, 0), fc.C_IRON_DK)
    cbox(p, "sluice_iron", (1.68, 0.24, 1.12), (0.0, 6.68, 0.35), fc.C_SOOT, ch=0.03)
    # Twin stubby side exhaust/damper ears bringing max width to exact 6.50 m (±3.25)
    for sx in (-1.0, 1.0):
        cbox(p, "sluice_iron", (0.48, 1.45, 0.72), (sx * 2.84, CY, -0.35), fc.C_IRON_DK, ch=0.04)
        gcyl_rot(p, "sluice_iron", 0.22, 0.22, 0.42, (sx * 3.04, CY + 0.48, -0.35), (0, 0, math.pi * 0.5), fc.C_BRASS, segs=10)
        # Cast hinge barrels on left & right of front collar (holding Door_L and Door_R cleanly!)
        for hy in (CY - 1.12, CY + 1.12):
            gcyl(p, "sluice_iron", 0.16, 0.16, 0.42, (sx * 2.08, hy, -1.52), fc.C_IRON_DK, segs=10)
            gcyl(p, "sluice_iron", 0.10, 0.10, 0.54, (sx * 2.08, hy, -1.52), fc.C_BRASS, segs=8)
            cbox(p, "sluice_iron", (0.48, 0.22, 0.24), (sx * 2.26, hy, -1.42), fc.C_IRON, ch=0.02)

    # Stolen park-bench cast-iron side scrolls welded under the mouth as an ash-catching sill!
    cbox(p, "timber_beam", (3.20, 0.16, 0.48), (0.0, CY - 2.28, -1.60), fc.C_BENCH_GREEN, ch=0.02)
    for sx in (-1.22, 1.22):
        gbeam(p, "sluice_iron", (sx, CY - 2.28, -1.78), (sx, CY - 2.66, -1.18), 0.14, fc.C_IRON_DK)
        gbeam(p, "sluice_iron", (sx, CY - 2.24, -1.40), (sx, CY - 2.52, -0.96), 0.14, fc.C_IRON_DK)

    # Back boiler tie-flange extending to z=+1.88 (total depth ~3.76 m <= 3.80 m!)
    gcyl_rot(p, "penstock_iron", 1.56, 1.48, 0.34, (0.0, CY, 1.72), (math.pi * 0.5, 0.0, 0.0), fc.C_IRON_DK, segs=16)
    # Crossed cast-iron stiffening ribs + brass inspection hatch on back so 360 views aren't bare
    for ang in (0.0, math.pi * 0.5):
        gbox_rot(p, "sluice_iron", (2.68, 0.22, 0.14), (0.0, CY, 1.84), (0.0, 0.0, ang), fc.C_IRON)
    gcyl_rot(p, "sluice_iron", 0.52, 0.48, 0.18, (0.0, CY - 0.18, 1.86), (math.pi * 0.5, 0.0, 0.0), fc.C_BRASS_DK, segs=12)
    gcyl_rot(p, "sluice_iron", 0.34, 0.34, 0.22, (0.0, CY - 0.18, 1.87), (math.pi * 0.5, 0.0, 0.0), fc.C_IRON_DK, segs=10)
    for k in range(8):
        a = math.tau * k / 8.0
        hex_bolt(p, "sluice_iron", (math.cos(a) * 1.38, CY + math.sin(a) * 1.38, 1.88), (0, 0, 1),
                 r=0.05, h=0.06, color=fc.C_IRON_BRIGHT)

    fc.finish_foundry(p, (0.0, 0.0, 0.0), parent=root, soot_top_y=5.4, rust_amt=0.16, route_grain=False)


def _add_digit_4(p, cx, cy, zf, scale=0.42, color=fc.C_BRASS):
    """Crisp 3D raised brass numeral '4' read correctly when viewed from -Z (+X is viewer's LEFT)."""
    s = scale
    t = s * 0.18
    d = 0.06
    cbox(p, "sluice_iron", (t, s, d), (cx - s * 0.22, cy, zf), color)                  # vertical stem (viewer right)
    cbox(p, "sluice_iron", (s * 0.80, t, d), (cx, cy - s * 0.10, zf), color)          # crossbar
    gbeam(p, "sluice_iron", (cx + s * 0.32, cy - s * 0.08, zf), (cx - s * 0.20, cy + s * 0.44, zf), t * 0.9, color)


def _add_digit_7(p, cx, cy, zf, scale=0.42, color=fc.C_BRASS):
    """Crisp 3D raised brass numeral '7' read correctly when viewed from -Z (+X is viewer's LEFT)."""
    s = scale
    t = s * 0.18
    d = 0.06
    cbox(p, "sluice_iron", (s * 0.72, t, d), (cx, cy + s * 0.41, zf), color)          # top bar
    gbeam(p, "sluice_iron", (cx - s * 0.28, cy + s * 0.40, zf), (cx + s * 0.14, cy - s * 0.44, zf), t * 0.92, color)


def _add_door_left(root):
    """Somebody's stolen red wooden front door with panels, brass knob, letter slot, and number '47'.
    Pivot right at the left hinge axis (-2.08, CY, -1.52)."""
    hx, hy, hz = -2.08, CY, -1.52
    p = Part("Door_L")
    # Build in world coords then set object origin at hinge (hx, hy, hz)
    # Main door slab (x from -2.02 to -0.05, y from CY-1.88 to CY+1.88, z around -1.52)
    dx = -1.04
    dw = 1.94
    dh = 3.74
    # Solid inner wooden core (brighter weathered vermilion so Door_L reads red even in bowl shadow!)
    door_red = (0.95, 0.28, 0.18)
    cbox(p, "timber", (dw - 0.16, dh - 0.16, 0.16), (dx, hy, hz), door_red, ch=0.015)
    # Outer perimeter stiles & rails (proud 3D relief; rails tucked cleanly between stiles so no bevels overlap)
    for sx in (-1, 1):
        cbox(p, "timber", (0.24, dh, 0.24), (dx + sx * (dw * 0.5 - 0.12), hy, hz), door_red, ch=0.02)
    for ry, rh in ((hy + dh * 0.5 - 0.14, 0.28), (hy + 0.08, 0.26), (hy - dh * 0.5 + 0.16, 0.32)):
        cbox(p, "timber_beam", (dw - 0.48, rh, 0.22), (dx, ry, hz), door_red, ch=0.018)
    # Recessed cream-trimmed Victorian door panels (upper + lower pairs!)
    for py, ph in ((hy + 0.96, 1.18), (hy - 0.96, 1.24)):
        for px in (dx - 0.38, dx + 0.38):
            cbox(p, "timber", (0.58, ph, 0.20), (px, py, hz - 0.015), fc.C_DOOR_TRIM, ch=0.012)
            cbox(p, "timber", (0.40, ph - 0.22, 0.22), (px, py, hz - 0.028), door_red, ch=0.014)
    # Scorched iron drip kick-plate riveted across bottom edge against furnace heat
    cbox(p, "sluice_iron", (dw + 0.02, 0.44, 0.26), (dx, hy - dh * 0.5 + 0.22, hz - 0.01), fc.C_SOOT, ch=0.015)
    # Forged iron strap hinges connecting directly to Throat hinge barrels at x=-2.08
    for shy in (CY - 1.12, CY + 1.12):
        cbox(p, "sluice_iron", (1.42, 0.20, 0.08), (-1.42, shy, hz - 0.14), fc.C_IRON_DK, ch=0.01)
        gcyl(p, "sluice_iron", 0.12, 0.12, 0.32, (-2.08, shy, hz), fc.C_IRON_DK, segs=8)
        for rx in (-1.70, -1.25, -0.84):
            hex_bolt(p, "sluice_iron", (rx, shy, hz - 0.19), (0, 0, -1), r=0.04, h=0.05, color=fc.C_IRON_BRIGHT)
    # Real 3D BRASS LETTER SLOT across middle rail!
    cbox(p, "sluice_iron", (0.94, 0.28, 0.07), (dx, hy + 0.08, hz - 0.15), fc.C_BRASS, ch=0.012)
    cbox(p, "sluice_iron", (0.76, 0.12, 0.09), (dx, hy + 0.08, hz - 0.18), fc.C_SOOT, ch=0.008)        # slot recess
    cbox(p, "sluice_iron", (0.80, 0.14, 0.05), (dx, hy + 0.11, hz - 0.22), fc.C_BRASS_DK, ch=0.006)    # angled flap
    # Raised 3D brass house number "47" centered BELOW upper hinge, readable from -Z (+X is left!)
    _add_digit_4(p, dx + 0.24, hy + 0.78, hz - 0.155, scale=0.42, color=fc.C_BRASS)
    _add_digit_7(p, dx - 0.24, hy + 0.78, hz - 0.155, scale=0.42, color=fc.C_BRASS)
    # Ornate brass doorknob + lock escutcheon near inner seam
    cbox(p, "sluice_iron", (0.20, 0.56, 0.06), (-0.28, hy - 0.08, hz - 0.15), fc.C_BRASS_DK, ch=0.01)
    gcyl_rot(p, "sluice_iron", 0.06, 0.06, 0.14, (-0.28, hy - 0.06, hz - 0.22), (math.pi * 0.5, 0, 0), fc.C_BRASS, segs=8)
    gcyl_rot(p, "sluice_iron", 0.12, 0.09, 0.10, (-0.28, hy - 0.06, hz - 0.30), (math.pi * 0.5, 0, 0), fc.C_BRASS, segs=10)
    # Stolen brass door knocker above letter slot
    gtorus(p, "sluice_iron", 0.14, 0.032, segs_major=12, segs_minor=6,
           loc_g=(dx, hy + 0.42, hz - 0.18), rot_g=(math.pi * 0.5, 0, 0), color=fc.C_BRASS)

    fc.finish_foundry(p, (hx, hy, hz), parent=root, soot_top_y=5.4, rust_amt=0.10, route_grain=False)


def _add_door_right(root):
    """Heavy riveted furnace plate door patched with a stolen octagonal red road sign.
    Pivot right at the right hinge axis (+2.08, CY, -1.52)."""
    hx, hy, hz = 2.08, CY, -1.52
    p = Part("Door_R")
    dx = 1.04
    dw = 1.94
    dh = 3.74
    # Thick cast-iron plate backing
    cbox(p, "penstock_iron", (dw, dh, 0.20), (dx, hy, hz), fc.C_IRON, ch=0.025)
    # Crossed welded angle-iron stiffener frame
    for ry in (hy - 1.56, hy, hy + 1.56):
        cbox(p, "sluice_iron", (dw - 0.06, 0.22, 0.28), (dx, ry, hz - 0.03), fc.C_IRON_DK, ch=0.018)
    for rx in (dx - 0.78, dx + 0.78):
        cbox(p, "sluice_iron", (0.20, dh - 0.08, 0.28), (rx, hy, hz - 0.03), fc.C_IRON_DK, ch=0.018)
    # Diagonal X-brace bars riveted across lower bay
    gbeam(p, "sluice_iron", (dx - 0.70, hy - 1.44, hz - 0.13), (dx + 0.70, hy - 0.12, hz - 0.13), 0.14, fc.C_HEAT_BLUE)
    gbeam(p, "sluice_iron", (dx + 0.70, hy - 1.44, hz - 0.13), (dx - 0.70, hy - 0.12, hz - 0.13), 0.14, fc.C_HEAT_BLUE)
    # Heavy forged strap hinges connecting directly to Throat hinge barrels at x=+2.08
    for shy in (CY - 1.12, CY + 1.12):
        cbox(p, "sluice_iron", (1.42, 0.22, 0.09), (1.42, shy, hz - 0.14), fc.C_IRON_DK, ch=0.01)
        gcyl(p, "sluice_iron", 0.12, 0.12, 0.32, (2.08, shy, hz), fc.C_IRON_DK, segs=8)
    # STOLEN OCTAGONAL STOP SIGN riveted crookedly over a patched blow-hole in upper bay!
    oct_pts = []
    for k in range(8):
        a = math.tau * k / 8.0 + math.pi / 8.0 + 0.14
        oct_pts.append((dx + math.cos(a) * 0.62, hy + 0.72 + math.sin(a) * 0.62))
    gprism_z(p, "signal_orange", oct_pts, hz - 0.17, hz - 0.09, color=fc.C_SIGN_WHITE)
    oct_in = []
    for k in range(8):
        a = math.tau * k / 8.0 + math.pi / 8.0 + 0.14
        oct_in.append((dx + math.cos(a) * 0.54, hy + 0.72 + math.sin(a) * 0.54))
    gprism_z(p, "signal_orange", oct_in, hz - 0.195, hz - 0.15, color=fc.C_SIGN_RED)
    # Horizontal painted bar mark across center of stop sign + 4 corner rivets
    cbox(p, "signal_orange", (0.72, 0.18, 0.04), (dx, hy + 0.72, hz - 0.20), fc.C_SIGN_WHITE)
    for k in range(4):
        a = math.pi * 0.5 * k + 0.35
        hex_bolt(p, "sluice_iron", (dx + math.cos(a) * 0.44, hy + 0.72 + math.sin(a) * 0.44, hz - 0.21),
                 (0, 0, -1), r=0.04, h=0.05, color=fc.C_IRON_BRIGHT)
    # Heavy forged latch lever handle near center seam
    cbox(p, "sluice_iron", (0.24, 0.74, 0.12), (0.28, hy - 0.06, hz - 0.16), fc.C_IRON_DK, ch=0.015)
    gbeam(p, "sluice_iron", (0.26, hy - 0.04, hz - 0.24), (0.86, hy + 0.10, hz - 0.28), 0.09, fc.C_BRASS)
    # Heat-blued peephole shutter slot
    gcyl_rot(p, "sluice_iron", 0.19, 0.19, 0.12, (dx - 0.25, hy - 0.80, hz - 0.14), (math.pi * 0.5, 0, 0), fc.C_IRON_DK, segs=10)
    gcyl_rot(p, "sluice_iron", 0.12, 0.12, 0.15, (dx - 0.25, hy - 0.80, hz - 0.15), (math.pi * 0.5, 0, 0), fc.C_HEAT_ORANGE, segs=10)

    fc.finish_foundry(p, (hx, hy, hz), parent=root, soot_top_y=5.4, rust_amt=0.18)


def _add_plate(root, index, deg_start, deg_span):
    """One of 4 curved knock-off armour plates hugging the outer collar (Plate_1..Plate_4)."""
    p = Part(f"Plate_{index}")
    a0 = math.radians(deg_start)
    a1 = math.radians(deg_start + deg_span)
    amid = 0.5 * (a0 + a1)
    r_in = OPEN_R + 0.62
    r_out = OPEN_R + 0.90
    gpipe_shell(p, "teal_paint", [
        (r_in, -1.28), (r_out, -1.28), (r_out, -0.22), (r_in, -0.22),
    ], segs=8, a0=a0, a1=a1, loc_g=(0.0, CY, 0.0), rot_g=(math.pi * 0.5, 0.0, 0.0), color=fc.C_TEAL)
    # Three vertical iron stiffener ribs bolted across curved plate
    for frac in (0.18, 0.50, 0.82):
        aa = a0 + (a1 - a0) * frac
        rx, ry = math.cos(aa) * (r_out + 0.04), CY + math.sin(aa) * (r_out + 0.04)
        gbox_rot(p, "sluice_iron", (0.20, 0.22, 1.08), (rx, ry, -0.75), (0.0, 0.0, aa), fc.C_IRON_DK)
    # Shear bolts at corners
    for frac in (0.12, 0.88):
        for bz in (-1.12, -0.38):
            aa = a0 + (a1 - a0) * frac
            rx, ry = math.cos(aa) * (r_out + 0.02), CY + math.sin(aa) * (r_out + 0.02)
            hex_bolt(p, "sluice_iron", (rx, ry, bz), (math.cos(aa), math.sin(aa), 0),
                     r=0.06, h=0.09, color=fc.C_BRASS)
    # Distinct stolen-thing patch on each plate!
    mx, my = math.cos(amid) * (r_out + 0.09), CY + math.sin(amid) * (r_out + 0.09)
    if index == 1:
        # Stolen green street-name sign bolted crooked across the shield
        gbox_rot(p, "signal_orange", (0.08, 1.18, 0.34), (mx, my, -0.76), (0.18, 0.0, amid), fc.C_SIGN_GREEN)
        gbox_rot(p, "signal_orange", (0.10, 0.92, 0.14), (mx + math.cos(amid) * 0.02, my + math.sin(amid) * 0.02, -0.76),
                 (0.18, 0.0, amid), fc.C_SIGN_WHITE)
    elif index == 2:
        # Stolen forged round manhole lid riveted on
        gcyl_rot(p, "sluice_iron", 0.42, 0.42, 0.14, (mx, my, -0.76),
                 (0.0, 0.0, amid + math.pi * 0.5), fc.C_IRON_MID, segs=12)
        gcyl_rot(p, "sluice_iron", 0.28, 0.28, 0.17, (mx, my, -0.76),
                 (0.0, 0.0, amid + math.pi * 0.5), fc.C_IRON_DK, segs=10)
    elif index == 3:
        # Stolen yellow yield/hazard bumper strip
        gbox_rot(p, "signal_orange", (0.10, 1.12, 0.44), (mx, my, -0.76), (-0.12, 0.0, amid), fc.C_SIGN_YELLOW)
        gbox_rot(p, "sluice_iron", (0.12, 0.26, 0.42), (mx + math.cos(amid) * 0.02, my + math.sin(amid) * 0.02, -0.76),
                 (-0.12, 0.0, amid), fc.C_IRON_DK)
    else:
        # Stolen curved wheel-rim guard rib welded across front
        gtorus(p, "sluice_iron", 0.42, 0.075, segs_major=14, segs_minor=6,
               loc_g=(mx, my, -0.76), rot_g=(0.0, 0.0, amid + math.pi * 0.5), color=fc.C_IRON_BRIGHT)
        # Hub bracket anchoring torus solidly onto plate
        gbox_rot(p, "sluice_iron", (0.16, 0.82, 0.18), (mx - math.cos(amid) * 0.03, my - math.sin(amid) * 0.03, -0.76),
                 (0.0, 0.0, amid), fc.C_IRON_DK)

    origin_g = (math.cos(amid) * (r_in + 0.14), CY + math.sin(amid) * (r_in + 0.14), -0.75)
    fc.finish_foundry(p, origin_g, parent=root, rust_amt=0.18)


def build():
    fc.setup_foundry_slots()
    root = common.empty("fd_furnace_mouth")
    _add_swivel(root)
    _add_throat(root)
    _add_door_left(root)
    _add_door_right(root)
    # Four quadrant plates round the collar (leaving top hood & bottom yoke clear!)
    quads = [(1, 14, 62), (2, 104, 62), (3, 194, 54), (4, 292, 54)]
    for idx, d0, dspan in quads:
        _add_plate(root, idx, d0, dspan)
    fc.export_foundry(root, "fd_furnace_mouth", max_tris=9000, max_draws=21)


if __name__ == "__main__":
    build()
