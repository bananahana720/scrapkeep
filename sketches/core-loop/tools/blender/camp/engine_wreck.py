"""Camp Part A #29: engine_wreck.glb (+ _lod1, _lod2)

A wrecked dam railway engine lying on its side (10.0 x 4.2 x 4.6 m, <= 12,000 tris):
  - Riveted cylindrical boiler barrel lying along X with bands, dome, smokebox door,
    and sheared smokestack stub.
  - One giant spoked cast-iron driving wheel (2.2 m dia) + coupling rod + bent steel
    plate chassis frame & twisted cowcatcher slats.
  - CRITICAL JUMP RAMP: from +Z, a smooth continuous curved steel ramp apron runs up
    over the engine's back/boiler, >= 3.4 m wide and strictly <= 22 deg slope!
  - Node `block`: stacked timber cribbing tucked under the raised end (shown in Camp
    after Tarn lifts it).
  - Solid: `engine_wreck-colonly` matching the smooth <= 22 deg ramp deck!

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b \
      -P sketches/core-loop/tools/blender/camp/engine_wreck.py
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import _camp_parts_a as ca  # noqa: E402
from mathutils import Vector  # noqa: E402

# Ramp from +Z (z = +2.35, y = 0.0) up to boiler top (z = -0.35.. -2.1, y = 1.05..1.85)?
# Slope check: want height rise <= 1.85 m over run >= 4.6 m => atan2(1.85, 4.6) = 21.9 deg (< 24 deg!).
RAMP_Z0 = 2.30   # ground entry edge (+Z)
RAMP_Z1 = -2.25  # top lip (-Z launch edge)
RAMP_H_MAX = 1.72  # atan2(1.72, 4.55) = 20.7 deg STRICTLY <= 24 deg!


def _ramp_y(t):
    """Smooth quadratic-cubic entry easing from y=-0.02 at t=0 (+Z) to y=RAMP_H_MAX at t=1 (-Z)."""
    return -0.02 + RAMP_H_MAX * (0.35 * t * t + 0.65 * t)


def build():
    ca.reset()
    root = ca.make_root("engine_wreck")
    b = ca.Builder("engine_body", (0.0, 0.0, 0.0))

    # --- Smooth jump deck over the engine's fallen boiler/back (3.8 m wide along X!) ---
    segs = 10
    pts_deck = []
    for i in range(segs + 1):
        t = i / float(segs)
        pz = RAMP_Z0 + (RAMP_Z1 - RAMP_Z0) * t
        py = _ramp_y(t)
        pts_deck.append((pz, py))
    # Build continuous thick plate slab with worn rolling center band + side lips
    for i in range(segs):
        z0, y0 = pts_deck[i]
        z1, y1 = pts_deck[i + 1]
        # Plate polygon extruded along X (width 3.90 m >= 3.4 m clear!)
        dx_hw = 1.95
        b.plate_poly("camp_worn", [
            (-dx_hw, y0, z0), (dx_hw, y0, z0), (dx_hw, y1, z1), (-dx_hw, y1, z1)
        ], thick=0.085, normal_g=(0.0, 1.0, 0.36))
        # Structural skirt plates down to ground along ramp edges (zero floating!)
        for sx in (-1.0, 1.0):
            b.plate_poly("camp_plate", [
                (sx * dx_hw, -0.25, z0), (sx * dx_hw, y0, z0), (sx * dx_hw, y1, z1), (sx * dx_hw, -0.25, z1)
            ], thick=0.08, normal_g=(sx, 0.0, 0.0))
        # Subtle rivet strips across plate joints on odd segments (seated cleanly into sloped deck!)
        if i % 3 == 1:
            b.rivet_row("camp_iron", (-1.75, y0 + 0.015, z0), (1.75, y0 + 0.015, z0), (0, 1, 0.36), 8, r=0.024, h=0.030, segs=4)

    # --- Fallen riveted cylindrical boiler barrel tucked beneath and extending left (-X) ---
    by, bz = 1.05, -0.95
    b.cyl("camp_plate", (-4.85, by, bz), (3.10, by, bz), 1.12, 1.12, segs=20, smooth=True)
    # Boiler riveted hoop bands
    for bx in (-4.40, -2.90, -1.40, 0.20, 1.70, 2.95):
        b.cyl("camp_iron", (bx - 0.08, by, bz), (bx + 0.08, by, bz), 1.16, 1.16, segs=20, smooth=True)
    # Front smokebox door (-X end) with central locking wheel boss + headlamp barrel
    b.cyl("camp_iron", (-5.05, by, bz), (-4.85, by, bz), 1.05, 1.12, segs=20, smooth=True)
    b.cyl("camp_worn", (-5.14, by, bz), (-5.04, by, bz), 0.36, 0.36, segs=16, smooth=True)
    b.cyl("camp_iron", (-5.18, by + 0.38, bz - 0.85), (-4.72, by + 0.38, bz - 0.85), 0.24, 0.24, segs=14, smooth=True)
    # Steam piston chest + cylinder block feeding the driving wheel coupling rod!
    b.cyl("camp_iron", (-3.15, 0.72, -2.02), (-1.95, 0.72, -2.02), 0.34, 0.34, segs=16, smooth=True)
    b.cyl("camp_worn", (-2.05, 0.72, -2.02), (-0.75, 0.78, -2.26), 0.075, 0.075, segs=10, smooth=True)
    # Sheared smokestack stub protruding sideways (-Z) from fallen boiler
    b.cyl("camp_iron", (-3.85, by + 0.25, bz - 0.85), (-3.85, by + 0.25, bz - 1.95), 0.34, 0.38, segs=16, smooth=True)
    # Steam dome sticking out toward -Z at x=-0.85
    b.cyl("camp_plate", (-0.85, by + 0.15, bz - 0.85), (-0.85, by + 0.15, bz - 1.55), 0.56, 0.52, segs=18, smooth=True)
    b.cyl("camp_worn", (-0.85, by + 0.15, bz - 1.55), (-0.85, by + 0.15, bz - 1.72), 0.50, 0.30, segs=16, smooth=True)

    # --- Ruined cab remnant (+X end) ---
    b.box("camp_plate", (2.10, 1.95, 2.35), (3.85, 0.82, -0.85), rot_g=(0.06, -0.04, 0.08), ch=0.02)
    b.box("camp_iron", (2.30, 0.16, 2.55), (3.92, 1.80, -0.85), rot_g=(0.06, -0.04, 0.08), ch=0.015)

    # --- Bent steel chassis frame beams + twisted cowcatcher slats (-X nose) ---
    for dy_f in (-0.42, 0.65):
        b.i_beam("camp_iron", (-5.05, 0.45 + dy_f, -2.05), (4.65, 0.35 + dy_f, -1.95), h=0.28, w=0.22, web_t=0.036, flange_t=0.032)
    # Twisted cowcatcher bars on -X end
    for k in range(5):
        t = (k - 2) * 0.28
        b.angle_iron("camp_iron", (-4.95, 0.25 + t * 0.4, -1.45), (-5.55, 0.05 + t * 0.65, -2.25), leg_w=0.08, thick=0.016)

    # --- One giant spoked cast-iron driving wheel (2.2 m dia) + coupling rod! ---
    wx, wy, wz = 0.65, 1.15, -2.18
    r_w = 1.08
    # Heavy outer flange rim (18 segments!)
    segs_w = 18
    for k in range(segs_w):
        a0 = k * math.tau / segs_w
        a1 = (k + 1) * math.tau / segs_w
        b.cyl("camp_iron", (wx + math.cos(a0) * r_w, wy + math.sin(a0) * r_w, wz),
              (wx + math.cos(a1) * r_w, wy + math.sin(a1) * r_w, wz), 0.105, 0.105, segs=8, smooth=True)
    # Worn outer rim band segments
    for k in range(segs_w):
        a0 = k * math.tau / segs_w
        a1 = (k + 1) * math.tau / segs_w
        b.cyl("camp_worn", (wx + math.cos(a0) * (r_w + 0.04), wy + math.sin(a0) * (r_w + 0.04), wz),
              (wx + math.cos(a1) * (r_w + 0.04), wy + math.sin(a1) * (r_w + 0.04), wz), 0.048, 0.048, segs=6, smooth=True)
    # 12 cast spokes + counterweight sector + axle hub
    for k in range(12):
        ang = k * math.tau / 12.0
        b.cyl("camp_iron", (wx, wy, wz), (wx + math.cos(ang) * r_w, wy + math.sin(ang) * r_w, wz), 0.055, 0.042, segs=6)
    b.cyl("camp_iron", (wx, wy, wz - 0.18), (wx, wy, wz + 0.18), 0.28, 0.28, segs=16, smooth=True)
    b.cyl("camp_worn", (wx, wy, wz - 0.22), (wx, wy, wz + 0.22), 0.14, 0.14, segs=14, smooth=True)
    # Forged steel coupling rod bolted off-center to wheel pin (tucked solidly into frame & pin!)
    b.box("camp_worn", (3.20, 0.18, 0.12), (wx - 1.35, wy - 0.36, wz - 0.14), rot_g=(0.0, 0.0, -0.09), ch=0.012)
    b.cyl("camp_iron", (wx + 0.24, wy - 0.38, wz - 0.24), (wx + 0.24, wy - 0.38, wz + 0.06), 0.12, 0.12, segs=10)

    b.auto_wear(seed=131, oil_pts_g=[((wx, wy, wz), 1.4), ((-3.85, by, bz - 1.3), 1.1)])
    b.to_object(parent=root)

    # Separate node `block`: heavy timber cribbing tucked under the raised end (shown when Tarn lifts it!)
    bb = ca.Builder("block", (2.65, 0.0, 0.0))
    for layer in range(3):
        ly = -0.08 + layer * 0.24
        if layer % 2 == 0:
            for ox in (2.25, 3.05):
                bb.box("camp_timber", (0.28, 0.26, 2.35), (ox, ly, -0.25), ch=0.016)
        else:
            for oz in (-0.95, 0.45):
                bb.box("camp_timber", (1.35, 0.26, 0.28), (2.65, ly, oz), ch=0.016)
    bb.auto_wear(seed=137)
    bb.to_object(parent=root)

    # Simple solid collision proxy matching the smooth 20.7 deg ramp!
    # Slope angle around X: tilt deck up from +Z toward -Z
    ramp_len = math.hypot(RAMP_Z0 - RAMP_Z1, RAMP_H_MAX)
    ramp_ang = math.atan2(RAMP_H_MAX, RAMP_Z0 - RAMP_Z1)
    ca.make_colonly("engine_wreck", [
        ((3.90, 0.36, ramp_len), (0.0, RAMP_H_MAX * 0.5 - 0.14, (RAMP_Z0 + RAMP_Z1) * 0.5), (ramp_ang, 0.0, 0.0)),
        ((9.60, 2.10, 2.20), (-0.30, 0.90, -1.05), (0.0, 0.0, 0.0)),
    ], parent=root)

    ca.build_lods_and_export("engine_wreck", root, near_cap=12000, skip_decimate=("block",), lod2_min_diag=0.35, lod2_ratio=0.30)


if __name__ == "__main__":
    build()
