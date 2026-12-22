"""Camp Part A #2: gate_cradle.glb (+ _lod1, _lod2)

The launch cradle salvaged from a dam penstock saddle (9.0 x 6.4 x 7.0 m, <= 24,000 tris):
  - `bed`:       fixed rail bed (two rails 2.6 m apart at x = +-1.3, shallow worn trough,
                 7 cast-iron cross-sleepers buried -0.3 m, four pillow-block axles, two side
                 pressure cylinders with bolted flanges & braided supply hoses, torch-cut
                 reclaimed bracket with empty bolt holes, rear hinge sill)
  - `arm_left`:  origin strictly on axle (-3.1, 0.5, 0.0); 3 curved riveted penstock ribs
                 joined by 2 overlapping curved plates (inner face bright `camp_worn`),
                 massive hinge eyes, clevis lugs, stiffening gussets; turns 0..62 deg inward
  - `arm_right`: exact mirror, origin strictly on axle (+3.1, 0.5, 0.0)
  - `piston_left`, `rod_left`, `piston_right`, `rod_right`: origins on their pins
  - `breech`:    heavy ribbed rear stop plate (origin on its lower hinge edge)
  - `gate_cradle-colonly`: simple side/sill boxes leaving >= 5.2 m wide clear lane
  - Empties: `launch`, `steam_a`, `steam_b`, `steam_c`, `light`

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b \
      -P sketches/core-loop/tools/blender/camp/gate_cradle.py -- [--render <dir>]
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import _camp_parts_a as ca  # noqa: E402
from mathutils import Vector  # noqa: E402

AXLE_X = 3.10
AXLE_Y = 0.50
RIB_ZS = (-2.15, 0.0, 2.15)
RAIL_X = 1.30
CYL_X = 3.92
CYL_Y = 0.72
OIL_PTS = [
    ((-AXLE_X, AXLE_Y, -2.15), 0.75), ((-AXLE_X, AXLE_Y, 0.0), 0.75), ((-AXLE_X, AXLE_Y, 2.15), 0.75),
    ((+AXLE_X, AXLE_Y, -2.15), 0.75), ((+AXLE_X, AXLE_Y, 0.0), 0.75), ((+AXLE_X, AXLE_Y, 2.15), 0.75),
    ((-CYL_X, CYL_Y, -1.6), 0.85), ((+CYL_X, CYL_Y, -1.6), 0.85),
    ((0.0, 0.35, -2.55), 0.90),
]


def _build_rail_profile(b, x, z0, z1):
    """Authentic rail cross-section (broad base flange, web, worn round-ish rail head, top y=0.08m)."""
    pts = [
        (-0.11, 0.00), (0.11, 0.00), (0.11, 0.022), (0.042, 0.032),
        (0.028, 0.056), (0.068, 0.064), (0.068, 0.082), (0.050, 0.090),
        (-0.050, 0.090), (-0.068, 0.082), (-0.068, 0.064), (-0.028, 0.056),
        (-0.042, 0.032), (-0.11, 0.022),
    ]
    b.prism_profile("camp_worn", pts, (x, 0.0, z0), (x, 0.0, z1), up_hint_g=(0, 1, 0))


def _build_bed(root):
    b = ca.Builder("bed", (0.0, 0.0, 0.0))
    b.flat_washer = True

    # 7 heavy salvaged steel sleepers / cross-ties buried -0.30 m below ground (top strictly <= 0.00 m).
    for i in range(7):
        sz = -2.85 + i * 0.95
        jit = (ca.hn(3, i) - 0.5) * 0.03
        b.i_beam("camp_iron", (-3.95, -0.14, sz + jit), (+3.95, -0.14, sz + jit), h=0.28, w=0.26, web_t=0.04, flange_t=0.04)
        # Anchor tie plates + hex rail bolts at each rail crossing
        for sx in (-1.0, 1.0):
            rx = sx * RAIL_X
            # No chamfer: 8 mm on a 2 cm lip, and the cradle's 16,000 triangles are spent.
            b.box("camp_plate", (0.38, 0.04, 0.34), (rx, 0.00, sz + jit))
            for bx in (-0.14, 0.14):
                for bz in (-0.11, 0.11):
                    b.hex_bolt("camp_iron", (rx + bx, 0.02, sz + jit + bz), (0, 1, 0), r=0.024, h=0.026, washer_r=0.04)

    # Side foundation rails tying sleepers into heavy longitudinal skids (buried to -0.30 m).
    for sx in (-1.0, 1.0):
        b.i_beam("camp_iron", (sx * 3.10, -0.02, -3.35), (sx * 3.10, -0.02, 3.35), h=0.38, w=0.42, web_t=0.055, flange_t=0.05)
        b.i_beam("camp_plate", (sx * 4.08, -0.06, -3.15), (sx * 4.08, -0.06, 3.15), h=0.32, w=0.30, web_t=0.045, flange_t=0.04)
        # Outer gusset webs bracing skid to axle bed
        for kz in (-2.55, -0.95, 0.95, 2.55):
            pts = [
                (sx * 3.30, 0.00, kz),
                (sx * 4.00, 0.00, kz),
                (sx * 4.00, 0.36, kz),
                (sx * 3.36, 0.50, kz),
            ]
            b.plate_poly("camp_plate", pts, thick=0.036, normal_g=(0, 0, 1))
            b.rivet_row("camp_iron", (sx * 3.45, 0.10, kz + 0.022), (sx * 3.88, 0.10, kz + 0.022), (0, 0, 1), 3, r=0.022, h=0.02)

    # Two launch rails 2.6 m apart (x = +-1.30 m), worn bright steel heads, height 0.09 m (< 0.10 m lip).
    for sx in (-1.0, 1.0):
        _build_rail_profile(b, sx * RAIL_X, -3.35, 3.42)
        # Small chamfered entry shoe ramps on +Z end so rolling in feels effortless
        b.box("camp_worn", (0.24, 0.04, 0.28), (sx * RAIL_X, 0.015, 3.46), rot_g=(0.18, 0, 0), ch=0.008)

    # Shallow worn steel launch trough between rails (-1.05..+1.05 m), depressed slightly in center.
    segs = 8
    z0, z1 = -2.65, 3.25
    pts_trough = []
    for k in range(segs + 1):
        t = k / float(segs)
        px = -1.06 + t * 2.12
        py = 0.055 * (px * px) - 0.045
        pts_trough.append((px, py))
    for k in range(segs, -1, -1):
        px, py = pts_trough[k]
        pts_trough.append((px, py - 0.048))
    b.prism_profile("camp_worn", pts_trough, (0, 0, z0), (0, 0, z1), up_hint_g=(0, 1, 0))
    # Rivet strips flanking the trough deck
    for sx in (-1.0, 1.0):
        b.box("camp_plate", (0.18, 0.036, 5.90), (sx * 1.06, 0.02, 0.30), ch=0.008)
        b.rivet_row("camp_iron", (sx * 1.06, 0.038, -2.50), (sx * 1.06, 0.038, 3.10), (0, 1, 0), 9, r=0.020, h=0.018, segs=5)

    # Six massive cast pillow-block bearing pedestals + axle pins at x=+-3.10, y=0.50.
    for sx in (-1.0, 1.0):
        ax = sx * AXLE_X
        for rz in RIB_ZS:
            # Base plinth + stepped cheek
            b.box("camp_iron", (0.78, 0.24, 0.56), (ax, 0.14, rz), ch=0.02)
            b.box("camp_iron", (0.56, 0.34, 0.42), (ax, 0.33, rz), ch=0.02)
            # Four big anchor bolts on base plinth corners
            for bx in (-0.28, 0.28):
                for bz in (-0.20, 0.20):
                    b.hex_bolt("camp_plate", (ax + bx, 0.26, rz + bz), (0, 1, 0), r=0.032, h=0.038, washer_r=0.055)
            # Cast bearing barrel + bronze/worn end bushing around axle
            b.cyl("camp_iron", (ax, AXLE_Y, rz - 0.22), (ax, AXLE_Y, rz + 0.22), 0.24, 0.24, segs=12, smooth=True)
            b.cyl("camp_worn", (ax, AXLE_Y, rz - 0.28), (ax, AXLE_Y, rz + 0.28), 0.135, 0.135, segs=10, smooth=True)
            # Grease cup perched on top of bearing cap (keep <= 3 materials: camp_iron/plate/worn)
            b.cyl("camp_worn", (ax, AXLE_Y + 0.24, rz), (ax, AXLE_Y + 0.34, rz), 0.042, 0.035, segs=6)
        # Continuous forged main shaft running full length of cradle bed!
        b.cyl("camp_worn", (ax, AXLE_Y, -2.56), (ax, AXLE_Y, 2.56), 0.115, 0.115, segs=12, smooth=True)
        for ez in (-2.58, 2.58):
            b.cyl("camp_iron", (ax, AXLE_Y, ez - 0.04), (ax, AXLE_Y, ez + 0.04), 0.175, 0.175, segs=6, smooth=False)

    # Two heavy side pressure cylinders (lying along outer sides x=+-3.92, y=0.72) + flanges + hoses.
    for sx in (-1.0, 1.0):
        cx = sx * CYL_X
        # Main cylinder barrel with stiffening bands
        b.cyl("camp_plate", (cx, CYL_Y, -1.85), (cx, CYL_Y, 1.85), 0.38, 0.38, segs=16, smooth=True)
        for fz in (-1.85, -0.62, 0.62, 1.85):
            b.cyl("camp_iron", (cx, CYL_Y, fz - 0.08), (cx, CYL_Y, fz + 0.08), 0.49, 0.49, segs=16, smooth=True)
            # Bolt ring on end flanges
            if abs(fz) > 1.0:
                dir_z = 1.0 if fz > 0 else -1.0
                for k in range(10):
                    ang = k * (math.tau / 10.0)
                    b.hex_bolt(
                        "camp_worn",
                        (cx + math.cos(ang) * 0.43, CYL_Y + math.sin(ang) * 0.43, fz + dir_z * 0.08),
                        (0, 0, dir_z), r=0.024, h=0.032, washer_r=0.038
                    )
        # Bolted steel end caps + manifold relief valves
        b.cyl("camp_iron", (cx, CYL_Y, -2.06), (cx, CYL_Y, -1.85), 0.32, 0.38, segs=14, smooth=True)
        b.cyl("camp_iron", (cx, CYL_Y, 1.85), (cx, CYL_Y, 2.06), 0.38, 0.32, segs=14, smooth=True)
        b.box("camp_iron", (0.28, 0.24, 0.34), (cx, CYL_Y + 0.42, -1.48), ch=0.015)
        b.cyl("camp_worn", (cx + sx * 0.14, CYL_Y + 0.46, -1.48), (cx + sx * 0.28, CYL_Y + 0.46, -1.48), 0.065, 0.065, segs=8)
        # Cradle saddles holding pressure cylinder to outer skid
        for sz in (-1.20, 1.20):
            b.box("camp_iron", (0.72, 0.48, 0.26), (cx, 0.26, sz), ch=0.018)
            # Clamp strap over top of barrel
            pts_strap = [
                (cx - 0.42, CYL_Y - 0.12, sz),
                (cx - 0.40, CYL_Y + 0.24, sz),
                (cx - 0.20, CYL_Y + 0.42, sz),
                (cx + 0.20, CYL_Y + 0.42, sz),
                (cx + 0.40, CYL_Y + 0.24, sz),
                (cx + 0.42, CYL_Y - 0.12, sz),
            ]
            b.swept_tube("camp_iron", pts_strap, radius=0.032, segs=6)

        # Curved high-pressure braided supply hose running from valve block to rear manifold
        hose_pts = [
            (cx, CYL_Y + 0.54, -1.48),
            (cx, CYL_Y + 0.68, -2.05),
            (cx - sx * 0.55, CYL_Y + 0.35, -2.65),
            (sx * 1.45, 0.52, -2.85),
            (sx * 0.55, 0.42, -2.92),
        ]
        b.swept_tube("camp_iron", hose_pts, radius=0.052, segs=8)

        # Trunnion clevis bracket mounting the arm hydraulic piston at x=+-3.75, y=1.18, z=0.0
        b.box("camp_iron", (0.46, 0.28, 0.38), (sx * 3.80, 1.12, 0.0), ch=0.015)
        for tz in (-0.16, 0.16):
            b.box("camp_iron", (0.36, 0.24, 0.06), (sx * 3.80, 1.24, tz), ch=0.008)
        b.cyl("camp_worn", (sx * 3.80, 1.28, -0.22), (sx * 3.80, 1.28, 0.22), 0.062, 0.062, segs=8)

    # Rear pressure manifold box + heavy flanged feed pipe stub + breech hinge barrels
    b.box("camp_iron", (1.65, 0.44, 0.48), (0.0, 0.22, -2.92), ch=0.02)
    b.pipe_flanged("camp_plate", [(0.0, 0.42, -3.12), (0.0, 0.62, -3.42), (0.0, 0.90, -3.42)], radius=0.11, flange_r=0.19, bolts=6)
    for bx in (-1.05, 0.0, 1.05):
        b.cyl("camp_iron", (bx - 0.18, 0.26, -2.55), (bx + 0.18, 0.26, -2.55), 0.16, 0.16, segs=10)
    b.cyl("camp_worn", (-1.35, 0.26, -2.55), (1.35, 0.26, -2.55), 0.085, 0.085, segs=10)

    # Reclaimed history: torch-cut leftover hoist lug with 2 empty bolt holes on front-left outer skid
    b.box("camp_plate", (0.16, 0.46, 0.48), (-4.18, 0.22, 2.38), rot_g=(0.0, 0.0, 0.09), ch=0.012)
    b.cyl("camp_iron", (-4.28, 0.34, 2.38), (-4.10, 0.34, 2.38), 0.072, 0.072, segs=8)

    b.auto_wear(seed=11, oil_pts_g=OIL_PTS)
    b.to_object(parent=root)


def _arm_curve_pt(t, side):
    """Quarter-round penstock cradle rib centerline relative to axle (0, 0, 0) in Godot space.
    When open (0 deg), inner face stays strictly >= 2.65 m from center (>= 5.3 m clear width!)
    and reaches y = 5.15 m above ground (>= 4.5 m clear height!)."""
    # Gentle S-free arc curving slightly inward at top so closing 62 deg wraps the 2.1 m ball cleanly.
    ang = t * math.radians(38.0)
    r = 6.95
    # Outward normal of side arm
    local_y = math.sin(ang) * r
    # At t=0 -> dx=0.0; at t=1 -> dx = side * -0.44 (world |x| = 3.10 - 0.44 = 2.66 m -> 5.32 m clear!)
    dx = -side * (1.0 - math.cos(ang)) * r * 0.295
    return (dx, local_y)


def _build_arm(name, side, root):
    """side = -1 for arm_left (-3.10, 0.50, 0), +1 for arm_right (+3.10, 0.50, 0)."""
    origin = (side * AXLE_X, AXLE_Y, 0.0)
    b = ca.Builder(name, origin)
    ox, oy, _ = origin

    arc_segs = 14
    rib_pts = [_arm_curve_pt(i / float(arc_segs), side) for i in range(arc_segs + 1)]
    rib_depth = 0.56  # radial rib thickness (outward!)

    # Three massive curved riveted penstock ribs at z = -2.15, 0.0, +2.15.
    for rz in RIB_ZS:
        # Hinge eye boss wrapping the main axle at local (0, 0, rz)
        b.cyl("camp_iron", (ox, oy, rz - 0.14), (ox, oy, rz + 0.14), 0.34, 0.34, segs=14, smooth=True)
        b.cyl("camp_worn", (ox, oy, rz - 0.16), (ox, oy, rz + 0.16), 0.145, 0.145, segs=10, smooth=True)
        # Rib web polygon (inner edge + stepped outer edge)
        inner = [(ox + p[0], oy + p[1]) for p in rib_pts]
        outer = []
        for i, (px, py) in enumerate(rib_pts):
            # Taper rib slightly near tip
            t = i / float(arc_segs)
            th = rib_depth * (1.0 - 0.28 * t)
            outer.append((ox + px + side * th, oy + py + 0.04))
        for i in range(arc_segs):
            ix0, iy0 = inner[i]
            ix1, iy1 = inner[i + 1]
            ox0, oy0 = outer[i]
            ox1, oy1 = outer[i + 1]
            # Web plate
            b.plate_poly("camp_plate", [(ix0, iy0, rz), (ox0, oy0, rz), (ox1, oy1, rz), (ix1, iy1, rz)], thick=0.055, normal_g=(0, 0, 1))
            # Outer flange bar (angle/flat edge thickness)
            b.prism_profile("camp_iron", [(-0.09, -0.026), (0.09, -0.026), (0.09, 0.026), (-0.09, 0.026)],
                            (ox0, oy0, rz), (ox1, oy1, rz), up_hint_g=(0, 0, 1))
            # Inner flange worn bright!
            b.prism_profile("camp_worn", [(-0.085, -0.024), (0.085, -0.024), (0.085, 0.024), (-0.085, 0.024)],
                            (ix0, iy0, rz), (ix1, iy1, rz), up_hint_g=(0, 0, 1))
            # Rivets along outer web seam every segment!
            mx = (ix0 + ix1 + ox0 + ox1) * 0.25
            my = (iy0 + iy1 + oy0 + oy1) * 0.25
            for sz_n in (-1.0, 1.0):
                b.rivet("camp_iron", (mx, my, rz + sz_n * 0.032), (0, 0, sz_n), r=0.026, h=0.022, segs=5)

        # Cross-stiffener rib plates along each curved rib
        for idx in (3, 7, 11):
            px, py = inner[idx]
            qx, qy = outer[idx]
            b.plate_poly("camp_iron", [(px, py, rz - 0.11), (qx, qy, rz - 0.11), (qx, qy, rz + 0.11), (px, py, rz + 0.11)],
                         thick=0.032, normal_g=(0, 1, 0))

    # Two long overlapping curved saddle plates joining the 3 ribs (inner face bright camp_worn!).
    # Lower bay (z in [-2.15, 0.0]) and upper bay (z in [0.0, +2.15]) stepped subtly so they overlap visibly!
    for plate_i, (za, zb, dr) in enumerate(((-2.22, 0.06, 0.02), (-0.06, 2.22, -0.015))):
        for band_a, band_b in ((0, 5), (5, 10), (10, 14)):
            for i in range(band_a, band_b):
                x0, y0 = rib_pts[i]
                x1, y1 = rib_pts[i + 1]
                # Inner worn skin plate
                p_in = (ox + x0 - side * (0.04 + dr), oy + y0)
                q_in = (ox + x1 - side * (0.04 + dr), oy + y1)
                seg_dx = q_in[0] - p_in[0]
                seg_dy = q_in[1] - p_in[1]
                seg_len = max(1e-4, math.hypot(seg_dx, seg_dy))
                # True inward normal facing cradle center (side=-1 -> +X, side=+1 -> -X)
                nx = -side * (seg_dy / seg_len)
                ny = side * (seg_dx / seg_len)
                b.plate_poly("camp_worn", [(p_in[0], p_in[1], za), (q_in[0], q_in[1], za), (q_in[0], q_in[1], zb), (p_in[0], p_in[1], zb)],
                             thick=0.042, normal_g=(nx, ny, 0.0))
                # Rivet rows strictly flush on the inner face of seam bands (skip i=0 on top of the axle!).
                if (i == band_a and i > 0) or i == band_b - 1:
                    xm = (p_in[0] + q_in[0]) * 0.5 + nx * 0.021
                    ym = (p_in[1] + q_in[1]) * 0.5 + ny * 0.021
                    b.rivet_row("camp_iron", (xm, ym, za + 0.14), (xm, ym, zb - 0.14), (nx, ny, 0.0), 5, r=0.022, h=0.020, segs=5)
        # Longitudinal top/bottom connecting tie angles between ribs
        for k_idx in (2, 7, 13):
            px, py = rib_pts[k_idx]
            tx = ox + px + side * 0.34
            ty = oy + py
            b.angle_iron("camp_iron", (tx, ty, za), (tx, ty, zb), leg_w=0.14, thick=0.024)

    # Diagonal X-bracing bars on the outer back of the arm between ribs (pure crane DNA!)
    for za, zb in ((-2.15, 0.0), (0.0, 2.15)):
        p_lo = rib_pts[2]
        p_hi = rib_pts[11]
        b.angle_iron("camp_iron", (ox + p_lo[0] + side * 0.48, oy + p_lo[1], za),
                     (ox + p_hi[0] + side * 0.42, oy + p_hi[1], zb), leg_w=0.09, thick=0.018)
        b.angle_iron("camp_iron", (ox + p_lo[0] + side * 0.48, oy + p_lo[1], zb),
                     (ox + p_hi[0] + side * 0.42, oy + p_hi[1], za), leg_w=0.09, thick=0.018)

    # Heavy forged tip cap across the top of all 3 ribs
    tx, ty = rib_pts[-1]
    b.i_beam("camp_iron", (ox + tx + side * 0.18, oy + ty + 0.08, -2.35), (ox + tx + side * 0.18, oy + ty + 0.08, 2.35),
             h=0.22, w=0.24, web_t=0.036, flange_t=0.032)

    # Clevis ear lugs on center rib (z=0) at y_local ~ 1.85 where the hydraulic rod pins in!
    px, py = rib_pts[5]
    cx, cy = ox + px + side * 0.56, oy + py
    for cz in (-0.14, 0.14):
        b.plate_poly("camp_iron", [
            (cx - side * 0.18, cy - 0.18, cz),
            (cx + side * 0.18, cy - 0.10, cz),
            (cx + side * 0.18, cy + 0.14, cz),
            (cx - side * 0.18, cy + 0.18, cz),
        ], thick=0.052, normal_g=(0, 0, 1))
    b.cyl("camp_worn", (cx + side * 0.05, cy, -0.22), (cx + side * 0.05, cy, 0.22), 0.068, 0.068, segs=8)

    b.auto_wear(seed=23 if side < 0 else 29, oil_pts_g=OIL_PTS)
    b.to_object(parent=root)
    return (cx + side * 0.05, cy, 0.0)


def _build_piston_and_rod(side, arm_pin_g, root):
    sfx = "left" if side < 0 else "right"
    base_pin = (side * 3.80, 1.28, 0.0)
    bp = Vector(base_pin)
    ap = Vector(arm_pin_g)
    d = (ap - bp).normalized()

    # Piston barrel: origin strictly on base trunnion pin!
    pb = ca.Builder(f"piston_{sfx}", base_pin)
    pb.cyl("camp_iron", bp - d * 0.10, bp + d * 0.92, 0.135, 0.135, segs=12, smooth=True)
    pb.cyl("camp_plate", bp + d * 0.86, bp + d * 0.98, 0.168, 0.168, segs=12, smooth=True)
    pb.cyl("camp_worn", bp, bp + Vector((0, 0, 0.01)), 0.095, 0.095, segs=10)
    pb.box("camp_iron", (0.24, 0.22, 0.24), bp, ch=0.015)
    pb.auto_wear(seed=41 if side < 0 else 43, oil_pts_g=[(base_pin, 0.65)])
    pb.to_object(parent=root)

    # Rod: origin strictly on arm clevis pin!
    rb = ca.Builder(f"rod_{sfx}", arm_pin_g)
    rb.cyl("camp_worn", ap, bp + d * 0.55, 0.068, 0.068, segs=10, smooth=True)
    rb.cyl("camp_iron", ap - Vector((0, 0, 0.11)), ap + Vector((0, 0, 0.11)), 0.115, 0.115, segs=10, smooth=True)
    rb.auto_wear(seed=47 if side < 0 else 53, oil_pts_g=[(arm_pin_g, 0.55)])
    rb.to_object(parent=root)


def _build_breech(root):
    """Heavy ribbed rear breech plate at z=-2.55, origin on lower hinge edge (0, 0.26, -2.55)."""
    origin = (0.0, 0.26, -2.55)
    b = ca.Builder("breech", origin)
    # Main curved/slanted plate (1.6 m tall above hinge, 2.3 m wide)
    b.box("camp_plate", (2.34, 1.62, 0.14), (0.0, 1.07, -2.55), ch=0.02)
    # Bright worn impact pad stepped cleanly proud on +Z face so zero coplanar seam (deeply seated for LOD2).
    b.box("camp_worn", (1.68, 1.18, 0.14), (0.0, 1.06, -2.495), ch=0.0)
    b.rivet_row("camp_iron", (-0.76, 1.56, -2.412), (0.76, 1.56, -2.412), (0, 0, 1), 6, r=0.024, h=0.02, segs=5)
    b.rivet_row("camp_iron", (-0.76, 0.54, -2.412), (0.76, 0.54, -2.412), (0, 0, 1), 6, r=0.024, h=0.02, segs=5)
    # Heavy vertical I-beam stiffener ribs behind plate (-Z)
    for rx in (-0.98, -0.34, 0.34, 0.98):
        b.i_beam("camp_iron", (rx, 0.26, -2.68), (rx, 1.88, -2.68), h=0.22, w=0.18, web_t=0.032, flange_t=0.028, up_hint_g=(0, 0, -1))
    # Horizontal top cap & mid strap
    b.i_beam("camp_iron", (-1.18, 1.88, -2.62), (1.18, 1.88, -2.62), h=0.18, w=0.26, web_t=0.032, flange_t=0.028)
    b.box("camp_iron", (2.36, 0.16, 0.22), (0.0, 1.02, -2.68), ch=0.012)
    # Bottom hinge barrels matching bed hinge pin
    for bx in (-0.65, 0.65):
        b.cyl("camp_iron", (bx - 0.18, 0.26, -2.55), (bx + 0.18, 0.26, -2.55), 0.175, 0.175, segs=10)
    # Reclaimed detail: leftover crooked flange stub & empty bolt holes on top-right
    b.box("camp_plate", (0.34, 0.28, 0.08), (1.02, 1.98, -2.64), rot_g=(0.0, 0.0, -0.14), ch=0.01)
    b.auto_wear(seed=59, oil_pts_g=[((0.0, 0.26, -2.55), 0.85)])
    b.to_object(parent=root)


def build(render_dir=None):
    ca.reset()
    root = ca.make_root("gate_cradle")
    _build_bed(root)
    pin_l = _build_arm("arm_left", -1.0, root)
    pin_r = _build_arm("arm_right", +1.0, root)
    _build_piston_and_rod(-1.0, pin_l, root)
    _build_piston_and_rod(+1.0, pin_r, root)
    _build_breech(root)

    # Empties (local +Z points along aim_dir_g!)
    ca.make_empty("launch", (0.0, 1.05, 0.0), (0.0, 0.0, 1.0), parent=root)
    ca.make_empty("steam_a", (-3.92, 1.24, -1.48), (-0.4, 0.9, -0.1), parent=root)
    ca.make_empty("steam_b", (+3.92, 1.24, -1.48), (+0.4, 0.9, -0.1), parent=root)
    ca.make_empty("steam_c", (0.0, 0.95, -3.42), (0.0, 0.9, -0.4), parent=root)
    ca.make_empty("light", (0.0, 2.10, 2.60), (0.0, -0.5, -0.85), parent=root)

    # Simple solid boxes (all >= 0.25 m thick, leaving >= 5.2 m clear lane open!)
    ca.make_colonly("gate_cradle", [
        ((1.35, 1.20, 6.20), (-3.78, 0.45, 0.0), (0, 0, 0)),
        ((1.35, 1.20, 6.20), (+3.78, 0.45, 0.0), (0, 0, 0)),
        ((2.50, 1.80, 0.45), (0.0, 0.90, -2.75), (0, 0, 0)),
    ], parent=root)

    ca.build_lods_and_export("gate_cradle", root, near_cap=24000, skip_decimate=("piston_left", "piston_right", "rod_left", "rod_right"))
    if render_dir:
        ca.render_camp_views("gate_cradle", (0.0, 2.1, 0.0), render_dir, distances=(12.0, 4.0, 1.0),
                             side_deg=18.0, close_target_g=(-3.10, 1.05, 1.65))


if __name__ == "__main__":
    rdir = None
    if "--render" in sys.argv:
        rdir = sys.argv[sys.argv.index("--render") + 1]
    build(rdir)
