"""Camp Part A #3: wagon.glb (+ _lod1, _lod2)

A reclaimed railway machine wagon of the dam (9.5 x 4.8 x 3.6 m, <= 18,000 tris):
  - Riveted steel I-beam underframe with cross-bolsters, end buffer beams, twin buffers,
    coupler hook, and brake reservoir cylinder underneath.
  - Rear (-X) bogie keeps two flanged railway wheelsets on a short rail bed; front (+X)
    axle is GONE and that end rests on stacked crossed railway sleepers (buried -0.3 m).
  - Timber body built from individual weathered planks with slight bow/skew, corner angle
    iron straps, subtle sag, arched corrugated tin roof with overlapping sheets, nail
    batten strips, patch plate, and tall stove pipe chimney with guy wires & rain cap.
  - Front (+Z) side:
      * Doorway (x = +0.85 m, 1.65 m wide x 2.65 m high for 1.6x people) with two sleeper
        steps in front. Node `door` has origin strictly on LEFT hinge edge (opens 95 deg out).
      * First 1 m behind the door visible: plank floor, back partition wall, shelf with tin,
        hanging saw & wrench, rolled canvas blanket bunk edge.
      * Lit 4-pane window left of door (x = -1.75 m) with node `window_glass` (`camp_window`).
      * Second window right of door (x = +3.10 m) boarded over with crooked planks.
      * Galvanized pipe awning frame along the +Z side.
  - Empties: `window_light`, `door_light`, `chimney`, `bench`.
  - Solid: `wagon-colonly` (simple body + sleeper blocks, >= 0.25 m thick).

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b \
      -P sketches/core-loop/tools/blender/camp/wagon.py
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import _camp_parts_a as ca  # noqa: E402
from mathutils import Vector  # noqa: E402

# Footprint: X in [-4.75, +4.75] (9.5 m), Z in [-1.80, +1.80] (3.6 m), height ~4.8 m at chimney.
FLOOR_Y = 0.88
WALL_H = 2.86
EAVE_Y = FLOOR_Y + WALL_H  # 3.74
RIDGE_Y = EAVE_Y + 0.48    # 4.22
HALF_L = 4.65
HALF_W = 1.68

# Doorway opening on +Z wall (x in [0.05, 1.65], y in [FLOOR_Y+0.04, FLOOR_Y+2.58])
DOOR_X0 = 0.05
DOOR_X1 = 1.65
DOOR_Y0 = FLOOR_Y + 0.04
DOOR_Y1 = FLOOR_Y + 2.58

# Lit 4-pane window left of door (x in [-2.65, -0.95], y in [FLOOR_Y+0.95, FLOOR_Y+2.20])
WIN1_X0 = -2.65
WIN1_X1 = -0.95
WIN1_Y0 = FLOOR_Y + 0.95
WIN1_Y1 = FLOOR_Y + 2.20

# Boarded window right of door (x in [2.35, 3.85], y in [FLOOR_Y+0.95, FLOOR_Y+2.20])
WIN2_X0 = 2.35
WIN2_X1 = 3.85
WIN2_Y0 = FLOOR_Y + 0.95
WIN2_Y1 = FLOOR_Y + 2.20

OIL_PTS = [
    ((-2.85, 0.55, 0.0), 1.4),
    ((0.85, 1.0, 1.75), 0.7),
    ((-3.15, EAVE_Y + 0.65, -0.85), 0.65),
]


def _wheel_y(x):
    """Subtle 0.14 m sag toward +X end where axle is missing (rests on sleepers!)."""
    t = max(0.0, min(1.0, (x + HALF_L) / (2.0 * HALF_L)))
    return -0.11 * (t * t)


def _add_wheelset(b, x):
    wy = 0.44
    # Steel axle + twin flanged railway wheels (z = +-1.10)
    b.cyl("camp_iron", (x, wy, -1.24), (x, wy, 1.24), 0.10, 0.10, segs=12, smooth=True)
    for sz in (-1.0, 1.0):
        wz = sz * 1.06
        # Wheel tread + flange (worn bright rim!)
        b.cyl("camp_iron", (x, wy, wz - 0.09), (x, wy, wz + 0.09), 0.42, 0.42, segs=20, smooth=True)
        b.cyl("camp_worn", (x, wy, wz - 0.075), (x, wy, wz + 0.075), 0.44, 0.44, segs=20, smooth=True)
        b.cyl("camp_worn", (x, wy, wz - sz * 0.07), (x, wy, wz - sz * 0.11), 0.49, 0.47, segs=20, smooth=True)
        # Cast hub boss + outer axle box
        b.cyl("camp_iron", (x, wy, wz - 0.13), (x, wy, wz + 0.13), 0.17, 0.17, segs=14, smooth=True)
        b.box("camp_iron", (0.34, 0.34, 0.24), (x, wy + 0.02, sz * 1.32), ch=0.02)
        b.cyl("camp_worn", (x, wy, sz * 1.44), (x, wy, sz * 1.48), 0.11, 0.08, segs=12, smooth=True)


def _build_underframe(b):
    # Two heavy riveted steel longitudinal I-beams (with slight sag toward +X end!)
    for sz in (-1.0, 1.0):
        bz = sz * 1.26
        pts_x = (-HALF_L - 0.12, -1.5, 1.5, HALF_L + 0.12)
        for i in range(len(pts_x) - 1):
            x0, x1 = pts_x[i], pts_x[i + 1]
            y0, y1 = FLOOR_Y - 0.18 + _wheel_y(x0), FLOOR_Y - 0.18 + _wheel_y(x1)
            b.i_beam("camp_iron", (x0, y0, bz), (x1, y1, bz), h=0.28, w=0.22, web_t=0.036, flange_t=0.034)
        # Side outer sill rivet line along upper I-beam flange face (seated cleanly in flange!)
        b.rivet_row("camp_plate", (-HALF_L + 0.3, FLOOR_Y - 0.06, bz + sz * 0.105), (HALF_L - 0.3, FLOOR_Y - 0.15, bz + sz * 0.105), (0, 0, sz), 10, r=0.022, h=0.024, segs=4)

    # Cross bolsters + steel end buffer beams
    for cx in (-4.68, -3.10, -1.35, 0.65, 2.55, 4.68):
        cy = FLOOR_Y - 0.18 + _wheel_y(cx)
        b.i_beam("camp_iron", (cx, cy, -1.68), (cx, cy, 1.68), h=0.26, w=0.22, web_t=0.035, flange_t=0.032)

    # End buffer plates + twin buffers + forged coupler hook at -X and +X ends
    for sx in (-1.0, 1.0):
        ex = sx * 4.74
        ey = FLOOR_Y - 0.18 + _wheel_y(ex)
        b.box("camp_plate", (0.14, 0.42, 3.24), (ex, ey, 0.0), ch=0.015)
        for sz in (-0.95, 0.95):
            b.cyl("camp_iron", (ex, ey, sz), (ex + sx * 0.32, ey, sz), 0.11, 0.09, segs=12, smooth=True)
            b.cyl("camp_worn", (ex + sx * 0.32, ey, sz), (ex + sx * 0.38, ey, sz), 0.21, 0.21, segs=16, smooth=True)
        # Central draft hook bar
        b.box("camp_iron", (0.28, 0.14, 0.16), (ex + sx * 0.14, ey - 0.04, 0.0), ch=0.01)
        b.cyl("camp_worn", (ex + sx * 0.26, ey - 0.04, -0.10), (ex + sx * 0.26, ey - 0.04, 0.10), 0.07, 0.07, segs=8)

    # Under-slung air brake tank cylinder
    b.cyl("camp_plate", (-0.85, FLOOR_Y - 0.42, -0.55), (0.55, FLOOR_Y - 0.42, -0.55), 0.22, 0.22, segs=14, smooth=True)
    b.cyl("camp_iron", (-0.88, FLOOR_Y - 0.42, -0.55), (-0.85, FLOOR_Y - 0.42, -0.55), 0.22, 0.12, segs=14, smooth=True)
    b.cyl("camp_iron", (0.55, FLOOR_Y - 0.42, -0.55), (0.58, FLOOR_Y - 0.42, -0.55), 0.12, 0.22, segs=14, smooth=True)

    # Rear (-X) bogie: two intact flanged wheelsets + short side frame bars
    _add_wheelset(b, -3.55)
    _add_wheelset(b, -2.05)
    for sz in (-1.32, 1.32):
        b.box("camp_iron", (2.05, 0.24, 0.14), (-2.80, 0.56, sz), ch=0.015)

    # Front (+X) missing axle end: propped on crossed stacked railway sleepers (buried -0.30 m)!
    sy_top = FLOOR_Y - 0.30 + _wheel_y(3.15)  # ~0.48 m
    for layer_i in range(3):
        ly = -0.14 + layer_i * 0.26
        if layer_i % 2 == 0:
            for sx_off in (2.55, 3.65):
                b.box("camp_timber", (0.34, 0.28, 3.20), (sx_off, ly, 0.0), rot_g=(0.0, 0.018 * (layer_i - 1), 0.0), ch=0.018)
        else:
            for sz_off in (-1.15, 1.15):
                b.box("camp_timber", (1.95, 0.28, 0.34), (3.10, ly, sz_off), rot_g=(0.0, -0.02, 0.0), ch=0.018)
    # Leftover empty axle hanger bracket hanging beneath the propped +X end (reclaimed history!)
    b.box("camp_plate", (0.28, 0.34, 0.08), (3.10, sy_top - 0.12, 1.32), rot_g=(0.0, 0.0, 0.08), ch=0.008)

    # Torch-cut leftover ladder rung stub at front-left corner
    b.box("camp_plate", (0.08, 0.52, 0.08), (-4.72, 0.65, 1.52), rot_g=(0.1, 0.0, 0.08))

    # Two steps made of cut railway sleepers in front of +Z doorway (lower buried to -0.30 m, upper tied to lower & sill)!
    b.box("camp_timber", (1.92, 0.56, 0.38), (0.85, -0.02, 2.34), rot_g=(0.0, -0.01, 0.0), ch=0.018)
    b.box("camp_timber", (1.80, 0.26, 0.38), (0.85, 0.42, 2.02), rot_g=(0.0, 0.01, 0.0), ch=0.018)
    for sx_off in (0.14, 1.56):
        b.box("camp_iron", (0.08, 0.82, 0.30), (sx_off, 0.36, 1.98))
        b.box("camp_iron", (0.08, 0.36, 0.36), (sx_off, 0.22, 2.18))


def _board_wall_panel(b, axis, fixed_val, u0, u1, y0, y1, holes=(), seed=1, thick=0.075):
    """Build horizontal weathered timber boards skipping rectangular hole cutouts [(hu0,hu1,hy0,hy1)]."""
    board_h = 0.26
    n_rows = max(1, int(round((y1 - y0) / board_h)))
    actual_h = (y1 - y0) / float(n_rows)
    for r in range(n_rows):
        ry0 = y0 + r * actual_h
        ry1 = ry0 + actual_h - 0.012
        rmid = (ry0 + ry1) * 0.5
        # Split horizontal span around any hole overlapping this row
        spans = [(u0, u1)]
        for hu0, hu1, hy0, hy1 in holes:
            if ry1 <= hy0 or ry0 >= hy1:
                continue
            new_spans = []
            for sa, sb in spans:
                if hu1 <= sa or hu0 >= sb:
                    new_spans.append((sa, sb))
                else:
                    if sa < hu0:
                        new_spans.append((sa, hu0))
                    if hu1 < sb:
                        new_spans.append((hu1, sb))
            spans = new_spans
        for si, (sa, sb) in enumerate(spans):
            if sb - sa < 0.08:
                continue
            um = (sa + sb) * 0.5
            ul = sb - sa
            jit_n = (ca.hn(seed + r * 7, si * 13) - 0.5) * 0.022
            slot = "camp_new_plank" if (ca.hn(seed + r, si + 3) > 0.90) else "camp_plank"
            # Subtle skew/sag along X length!
            if axis == "z":
                ym = rmid + _wheel_y(um)
                b.box(slot, (ul, ry1 - ry0, thick), (um, ym, fixed_val + jit_n), rot_g=(0.0, 0.0, -0.008 if um > 0 else 0.0), ch=0.006)
            else:
                ym = rmid + _wheel_y(fixed_val)
                b.box(slot, (thick, ry1 - ry0, ul), (fixed_val + jit_n, ym, um), ch=0.006)


def _build_body(b):
    # Timber floor deck (sagging gently toward +X end)
    for i in range(11):
        z0 = -HALF_W + 0.08 + i * ((2.0 * HALF_W - 0.16) / 11.0)
        b.box("camp_plank", (HALF_L * 2.0, 0.08, 0.28), (0.0, FLOOR_Y + _wheel_y(0.0) * 0.5, z0 + 0.14), rot_g=(0.0, 0.0, -0.011), ch=0.006)

    # Front (+Z) wall with real cutouts for door, lit window, and boarded window!
    _board_wall_panel(b, "z", HALF_W, -HALF_L, HALF_L, FLOOR_Y, EAVE_Y,
                      holes=[(DOOR_X0, DOOR_X1, DOOR_Y0, DOOR_Y1),
                             (WIN1_X0, WIN1_X1, WIN1_Y0, WIN1_Y1),
                             (WIN2_X0, WIN2_X1, WIN2_Y0, WIN2_Y1)],
                      seed=101)
    # Rear (-Z) wall (solid weathered planks + one small vent louver patch)
    _board_wall_panel(b, "z", -HALF_W, -HALF_L, HALF_L, FLOOR_Y, EAVE_Y, seed=202)
    b.box("camp_plate", (1.20, 0.72, 0.06), (-2.15, FLOOR_Y + 1.85, -HALF_W - 0.05), ch=0.008)

    # End walls (-X and +X) + triangular gable infill below arched roof!
    for sx in (-1.0, 1.0):
        ex = sx * HALF_L
        _board_wall_panel(b, "x", ex, -HALF_W, HALF_W, FLOOR_Y, EAVE_Y, seed=303 if sx < 0 else 404)
        ym_off = _wheel_y(ex)
        for gi in range(3):
            gy = EAVE_Y + ym_off + 0.08 + gi * 0.14
            gw = HALF_W * 2.0 * (1.0 - gi * 0.28)
            b.box("camp_plank", (0.075, 0.15, gw), (ex, gy, 0.0), ch=0.005)

    # Vertical heavy corner iron angle posts + timber wall framing posts
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            ex, ez = sx * HALF_L, sz * HALF_W
            yo = _wheel_y(ex)
            b.angle_iron("camp_iron", (ex + sx * 0.03, FLOOR_Y + yo, ez + sz * 0.03),
                         (ex + sx * 0.03, EAVE_Y + yo + 0.06, ez + sz * 0.03),
                         leg_w=0.14, thick=0.022,
                         rot_deg={(1, 1): 135, (-1, 1): 225, (-1, -1): 315, (1, -1): 45}[(sx, sz)])

    # Heavy door jambs + header lintel (around doorway x=[0.05, 1.65])
    dyo = _wheel_y(0.85)
    b.box("camp_timber", (0.14, DOOR_Y1 - DOOR_Y0 + 0.14, 0.22), (DOOR_X0 - 0.05, (DOOR_Y0 + DOOR_Y1) * 0.5 + dyo, HALF_W + 0.02), ch=0.01)
    b.box("camp_timber", (0.14, DOOR_Y1 - DOOR_Y0 + 0.14, 0.22), (DOOR_X1 + 0.05, (DOOR_Y0 + DOOR_Y1) * 0.5 + dyo, HALF_W + 0.02), ch=0.01)
    b.box("camp_timber", (DOOR_X1 - DOOR_X0 + 0.28, 0.16, 0.24), (0.85, DOOR_Y1 + 0.06 + dyo, HALF_W + 0.02), ch=0.01)

    # Lit 4-pane window frame + real mullions + sill (left of door)
    w1yo = _wheel_y(-1.80)
    wxm, wym = (WIN1_X0 + WIN1_X1) * 0.5, (WIN1_Y0 + WIN1_Y1) * 0.5 + w1yo
    ww, wh = WIN1_X1 - WIN1_X0, WIN1_Y1 - WIN1_Y0
    b.box("camp_timber", (ww + 0.20, 0.10, 0.20), (wxm, WIN1_Y0 - 0.03 + w1yo, HALF_W + 0.04), ch=0.01)
    b.box("camp_timber", (ww + 0.18, 0.10, 0.16), (wxm, WIN1_Y1 + 0.03 + w1yo, HALF_W + 0.02), ch=0.01)
    b.box("camp_timber", (0.10, wh + 0.08, 0.16), (WIN1_X0 - 0.03, wym, HALF_W + 0.02), ch=0.01)
    b.box("camp_timber", (0.10, wh + 0.08, 0.16), (WIN1_X1 + 0.03, wym, HALF_W + 0.02), ch=0.01)
    # Mullion cross dividing window into 4 panes!
    b.box("camp_timber", (0.06, wh, 0.09), (wxm, wym, HALF_W + 0.01), ch=0.004)
    b.box("camp_timber", (ww, 0.06, 0.09), (wxm, wym, HALF_W + 0.01), ch=0.004)

    # Second window right of door: frame + crooked nailed repair boards over it!
    w2yo = _wheel_y(3.10)
    w2xm, w2ym = (WIN2_X0 + WIN2_X1) * 0.5, (WIN2_Y0 + WIN2_Y1) * 0.5 + w2yo
    w2w, w2h = WIN2_X1 - WIN2_X0, WIN2_Y1 - WIN2_Y0
    b.box("camp_timber", (w2w + 0.18, 0.10, 0.18), (w2xm, WIN2_Y0 - 0.03 + w2yo, HALF_W + 0.04), ch=0.01)
    b.box("camp_timber", (w2w + 0.18, 0.10, 0.14), (w2xm, WIN2_Y1 + 0.03 + w2yo, HALF_W + 0.02), ch=0.01)
    b.box("camp_plank", (w2w + 0.02, w2h + 0.02, 0.06), (w2xm, w2ym, HALF_W - 0.04))
    for bi, (dy, ang, slot) in enumerate(((-0.34, 0.04, "camp_new_plank"), (0.02, -0.06, "camp_plank"), (0.36, 0.03, "camp_new_plank"))):
        b.box(slot, (w2w + 0.42, 0.24, 0.09), (w2xm + (bi - 1) * 0.05, w2ym + dy, HALF_W + 0.045 + bi * 0.004), rot_g=(0.0, 0.0, ang), ch=0.005)

    # Visible first metre behind door: interior partition back wall, side jamb liners, shelf, tools, rolled blanket!
    b.box("camp_plank", (3.60, WALL_H - 0.12, 0.08), (0.85, FLOOR_Y + WALL_H * 0.5 + dyo, 0.48), ch=0.005)
    # Interior wall shelf with oil tin + hanging saw & wrench on partition wall
    b.box("camp_new_plank", (1.65, 0.06, 0.34), (0.85, FLOOR_Y + 1.55 + dyo, 0.68), ch=0.006)
    b.cyl("camp_plate", (0.38, FLOOR_Y + 1.58 + dyo, 0.68), (0.38, FLOOR_Y + 1.92 + dyo, 0.68), 0.11, 0.11, segs=10)
    b.box("camp_iron", (0.14, 0.56, 0.04), (1.32, FLOOR_Y + 1.92 + dyo, 0.54))  # hanging wrench
    b.box("camp_worn", (0.58, 0.12, 0.03), (0.68, FLOOR_Y + 2.02 + dyo, 0.54), rot_g=(0.0, 0.0, 0.12))  # hand saw
    # Rolled canvas blanket bunk edge tucked right inside left side of door opening
    b.box("camp_timber", (1.10, 0.10, 0.65), (-0.15, FLOOR_Y + 0.68 + dyo, 0.85), ch=0.008)
    b.cyl("camp_canvas", (-0.65, FLOOR_Y + 0.84 + dyo, 0.85), (0.32, FLOOR_Y + 0.84 + dyo, 0.85), 0.14, 0.14, segs=12, smooth=True)

    # Galvanized pipe awning frame along front (+Z) side!
    # Awning runs full width above door & lit window (x in [-3.15, +2.10], z from +1.70 to +3.05)
    for px in (-3.05, -0.35, 2.00):
        yo = _wheel_y(px)
        b.cyl("camp_iron", (px, EAVE_Y - 0.18 + yo, HALF_W + 0.04), (px, EAVE_Y - 0.56 + yo, HALF_W + 1.32), 0.042, 0.042, segs=8, smooth=True)
        # Diagonal knee brace back to wall
        b.cyl("camp_iron", (px, EAVE_Y - 0.86 + yo, HALF_W + 0.04), (px, EAVE_Y - 0.44 + yo, HALF_W + 0.90), 0.032, 0.032, segs=8, smooth=True)
        # Flange foot bolted to wagon wall
        b.box("camp_plate", (0.14, 0.18, 0.05), (px, EAVE_Y - 0.18 + yo, HALF_W + 0.05))
    # Front awning header pipe
    b.cyl("camp_iron", (-3.15, EAVE_Y - 0.56 + _wheel_y(-3.15), HALF_W + 1.32),
          (2.10, EAVE_Y - 0.56 + _wheel_y(2.10), HALF_W + 1.32), 0.046, 0.046, segs=10, smooth=True)

    # Arched CORRUGATED tin roof (real ribbed waves running along Z!) + overhanging eaves + patch sheet!
    n_ribs = 36
    x_min, x_max = -HALF_L - 0.24, HALF_L + 0.24
    z_min, z_max = -HALF_W - 0.26, HALF_W + 0.26
    for i in range(n_ribs):
        t0 = i / float(n_ribs)
        t1 = (i + 1) / float(n_ribs)
        xa = x_min + t0 * (x_max - x_min)
        xb = x_min + t1 * (x_max - x_min)
        xm = (xa + xb) * 0.5
        wave = 0.038 if (i % 2 == 0) else -0.022
        yo = _wheel_y(xm)
        slot = "camp_iron" if (i in (11, 12, 13)) else "camp_plate"
        # Two arched half-slopes meeting at ridge z=0
        for sz in (-1.0, 1.0):
            zm = sz * (HALF_W + 0.26) * 0.5
            pts = [
                (xa, RIDGE_Y + yo + wave, 0.0),
                (xb, RIDGE_Y + yo + wave, 0.0),
                (xb, EAVE_Y + yo + wave - 0.04, sz * (HALF_W + 0.26)),
                (xa, EAVE_Y + yo + wave - 0.04, sz * (HALF_W + 0.26)),
            ]
            b.plate_poly(slot, pts, thick=0.048, normal_g=(0.0, 1.0, sz * 0.24))
    # Ridge cap flashing angle
    b.box("camp_iron", (x_max - x_min + 0.04, 0.12, 0.26), (0.0, RIDGE_Y + _wheel_y(0.0) + 0.04, 0.0), rot_g=(0.0, 0.0, -0.011), ch=0.01)

    # Tall stove pipe chimney rising on -X roof side with rain cap & 2 guy wires!
    chx, chz = -3.15, -0.82
    ch_base = EAVE_Y + 0.24 + _wheel_y(chx)
    b.cyl("camp_iron", (chx, ch_base - 0.10, chz), (chx, ch_base + 1.08, chz), 0.135, 0.125, segs=12, smooth=True)
    b.cyl("camp_plate", (chx, ch_base + 0.02, chz), (chx, ch_base + 0.14, chz), 0.26, 0.20, segs=12, smooth=True)  # flashing collar
    b.cyl("camp_iron", (chx, ch_base + 1.08, chz), (chx, ch_base + 1.24, chz), 0.27, 0.04, segs=12, smooth=True)  # rain cap (seated close for LOD2)
    for ga in (0.4, 2.5, 4.6):
        b.cyl("camp_iron", (chx + math.cos(ga) * 0.12, ch_base + 0.94, chz + math.sin(ga) * 0.12),
              (chx + math.cos(ga) * 0.12, ch_base + 1.15, chz + math.sin(ga) * 0.12), 0.018, 0.018, segs=5)
    # Guy wires anchoring chimney to roof corners
    for gx, gz in ((-4.35, -1.52), (-2.15, -1.52)):
        b.cyl("camp_iron", (chx, ch_base + 0.72, chz), (gx, EAVE_Y + 0.12 + _wheel_y(gx), gz), 0.014, 0.014, segs=5)


def _build_door(root):
    """Separate node `door` with origin strictly on LEFT hinge edge (DOOR_X0, DOOR_Y0, HALF_W+0.03)."""
    yo = _wheel_y(DOOR_X0)
    origin = (DOOR_X0, DOOR_Y0 + yo, HALF_W + 0.03)
    db = ca.Builder("door", origin)
    dw = DOOR_X1 - DOOR_X0 - 0.06
    dh = DOOR_Y1 - DOOR_Y0 - 0.04
    # Vertical plank door with Z-brace and wrought iron strap hinges + handle!
    for i in range(5):
        px = DOOR_X0 + 0.04 + (i + 0.5) * (dw / 5.0)
        db.box("camp_plank", (dw / 5.0 - 0.014, dh, 0.068), (px, DOOR_Y0 + yo + dh * 0.5, HALF_W + 0.03), ch=0.005)
    # Horizontal top/bottom rails + diagonal Z-brace
    db.box("camp_timber", (dw - 0.06, 0.16, 0.09), (DOOR_X0 + 0.04 + dw * 0.5, DOOR_Y0 + yo + 0.24, HALF_W + 0.05), ch=0.006)
    db.box("camp_timber", (dw - 0.06, 0.16, 0.09), (DOOR_X0 + 0.04 + dw * 0.5, DOOR_Y0 + yo + dh - 0.24, HALF_W + 0.05), ch=0.006)
    db.angle_iron("camp_iron", (DOOR_X0 + 0.14, DOOR_Y0 + yo + 0.28, HALF_W + 0.06),
                  (DOOR_X0 + dw - 0.10, DOOR_Y0 + yo + dh - 0.28, HALF_W + 0.06), leg_w=0.08, thick=0.016)
    # Forged strap hinges on left hinge edge
    for hy in (DOOR_Y0 + yo + 0.36, DOOR_Y0 + yo + dh - 0.36):
        db.box("camp_iron", (0.62, 0.09, 0.04), (DOOR_X0 + 0.30, hy, HALF_W + 0.08), ch=0.004)
        db.cyl("camp_worn", (DOOR_X0 + 0.02, hy - 0.08, HALF_W + 0.08), (DOOR_X0 + 0.02, hy + 0.08, HALF_W + 0.08), 0.032, 0.032, segs=8)
    # Worn latch handle on right side
    db.box("camp_iron", (0.10, 0.34, 0.05), (DOOR_X0 + dw - 0.14, DOOR_Y0 + yo + dh * 0.44, HALF_W + 0.08), ch=0.004)
    db.cyl("camp_worn", (DOOR_X0 + dw - 0.14, DOOR_Y0 + yo + dh * 0.44, HALF_W + 0.09),
           (DOOR_X0 + dw - 0.14, DOOR_Y0 + yo + dh * 0.44, HALF_W + 0.18), 0.026, 0.026, segs=8)
    db.auto_wear(seed=51, oil_pts_g=[((DOOR_X0 + dw - 0.14, DOOR_Y0 + yo + dh * 0.44, HALF_W + 0.14), 0.35)])
    db.to_object(parent=root)


def _build_window_glass(root):
    w1yo = _wheel_y(-1.80)
    wxm, wym = (WIN1_X0 + WIN1_X1) * 0.5, (WIN1_Y0 + WIN1_Y1) * 0.5 + w1yo
    ww, wh = WIN1_X1 - WIN1_X0 - 0.06, WIN1_Y1 - WIN1_Y0 - 0.06
    gb = ca.Builder("window_glass", (wxm, wym, HALF_W - 0.02))
    gb.box("camp_window", (ww, wh, 0.03), (wxm, wym, HALF_W - 0.02))
    gb.to_object(parent=root)


def build():
    ca.reset()
    root = ca.make_root("wagon")
    b = ca.Builder("wagon_body", (0.0, 0.0, 0.0))
    _build_underframe(b)
    _build_body(b)
    b.auto_wear(seed=17, oil_pts_g=OIL_PTS)
    b.to_object(parent=root)
    _build_door(root)
    _build_window_glass(root)

    # Empties (exact names from camp-parts-list.md)
    w1yo = _wheel_y(-1.80)
    ch_y = EAVE_Y + 0.24 + _wheel_y(-3.15) + 1.18
    ca.make_empty("window_light", (-1.80, (WIN1_Y0 + WIN1_Y1) * 0.5 + w1yo, HALF_W + 0.18), (0.0, -0.15, 1.0), parent=root)
    ca.make_empty("door_light", (0.85, DOOR_Y1 - 0.22 + _wheel_y(0.85), HALF_W - 0.30), (0.0, -0.85, 0.50), parent=root)
    ca.make_empty("chimney", (-3.15, ch_y, -0.82), (0.0, 1.0, 0.0), parent=root)
    ca.make_empty("bench", (-1.45, 0.72, HALF_W + 0.78), (0.0, 0.0, 1.0), parent=root)

    # Simple solid collision proxy (thick >= 0.25 m)
    ca.make_colonly("wagon", [
        ((9.50, 3.60, 3.40), (0.0, 2.38, 0.0), (0.0, 0.0, -0.01)),
        ((2.20, 0.90, 3.20), (3.10, 0.30, 0.0), (0.0, 0.0, 0.0)),
    ], parent=root)

    ca.build_lods_and_export("wagon", root, near_cap=18000, skip_decimate=("door", "window_glass"), lod2_min_diag=0.35)


if __name__ == "__main__":
    build()
