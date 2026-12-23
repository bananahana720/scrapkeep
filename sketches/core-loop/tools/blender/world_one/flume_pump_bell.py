"""Flume Warden Pump — Piece 1b: flume_pump_bell.glb.

Exact measurements (Godot Y-up, pivot at centre of bottom lip):
  - Bell: Ø10.4 at skirt (R_out=5.20), Ø5.4 at crown (R_out=2.70), 5.2 m high (Y=0..5.2).
  - Hollow, with Ø3.0 bore (R_in=1.50) to slide up the Ø2.4 racked column.
  - Twelve separate brass teeth on the lip: 1.3 x 0.75 x 0.75, at radius 4.85.
    They project slightly below Y=0 (-0.58..+0.17) so at shut height Y=0.65 they seat cleanly
    into the 9.0 m floor foot's perimeter lock pockets.
  - NO hooks on the crown.
  - Storytelling: thick lip, bulging belly (asymmetric hot-side bulge), concave waist, cast rings,
    8 skirt stiffening ribs, curved bolted repair patch, one old crack stitched with 7 iron
    staples, one unlettered bronze foundry plate, bright rack rub marks inside the bore, and a
    finished ribbed heat-bright interior that reads from 10 m below and when lying on its rim
    as the spent bell.

Single draw call (hot_steel).
Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/flume_pump_bell.py
"""
import math
import os
import sys

import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_pump_common as pc  # noqa: E402
from _flume_pump_common import (  # noqa: E402
    Part, g, gbox_rot, gbeam, hex_bolt, hn, mix3, smoothstep, wrap_deg_dist,
)
import common  # noqa: E402

# Classic pressure-bell wall profile: (r, y), traced outer bottom -> crown -> bore -> inner bottom.
# Outer skirt R=5.20 (Ø10.4), outer crown R=2.70 (Ø5.4), bore R=1.50 (Ø3.0), height 5.20 m.
# Clear of column arch legs when shut (Y_world = Y_local + 0.65).
OUTER_PTS = [
    (5.20, 0.00),
    (5.20, 0.34),
    (4.98, 0.56),   # lip shoulder
    (5.16, 0.72),   # proud lower cast bead ring
    (5.06, 0.90),
    (4.86, 1.38),   # deep belly swell
    (4.56, 1.88),
    (4.70, 2.02),   # prominent belly cast ring
    (4.46, 2.22),
    (3.96, 2.78),   # strong S-curve into concave waist
    (3.38, 3.32),
    (3.16, 3.60),   # deep waist pinch
    (3.34, 3.74),   # waist cast ring
    (3.04, 3.96),
    (2.74, 4.38),   # slim concave waist neck
    (2.68, 4.68),   # flared crown collar neck
    (2.88, 4.86),   # bold crown cast rim
    (2.72, 5.10),
    (2.70, 5.20),   # exact Ø5.4 crown top
]

INNER_PTS = [
    (1.50, 5.20),   # exact Ø3.0 bore top
    (1.50, 4.42),   # thick bore throat collar
    (1.88, 4.18),   # curved dome vault shoulder
    (2.38, 3.82),
    (2.84, 3.34),
    (3.32, 2.74),
    (3.84, 2.12),
    (4.24, 1.48),
    (4.52, 0.86),
    (4.64, 0.38),
    (4.64, 0.00),   # 0.56 m thick solid cast lip!
]

PROFILE = OUTER_PTS + INNER_PTS
N_OUT = len(OUTER_PTS)
N_ALL = len(PROFILE)

CRACK_DEG = 126.0   # SSW — faces approaching player & spent bell viewer
PLATE_DEG = 64.0    # SSE — visible beside the crack on 3/4 view
PATCH_DEG = 218.0   # NW — bolted repair patch


def _hot_deform(deg, y):
    """Subtle asymmetric foundry sag & heat bulge toward the hot river/front side (~32 deg)."""
    if y < 0.48 or y > 4.65:
        return 0.0
    env_y = smoothstep(0.45, 1.35, y) * (1.0 - smoothstep(3.25, 4.55, y))
    # Main hot-side belly bulge (+0.18 m toward +X / +Z)
    bulge = 0.18 * math.cos(math.radians(deg - 38.0)) * env_y
    # Tiny oval cast imperfection (2% out-of-round)
    oval = 0.06 * math.cos(math.radians(2.0 * (deg - 15.0))) * env_y
    return bulge + oval


def _outer_r(deg, y):
    """Interpolate outer bell radius (including hot deform) for seating plates/staples."""
    for (r0, y0), (r1, y1) in zip(OUTER_PTS, OUTER_PTS[1:]):
        if y0 <= y <= y1:
            t = (y - y0) / max(1e-5, y1 - y0)
            return r0 + (r1 - r0) * t + _hot_deform(deg, y)
    return OUTER_PTS[0][0]


def _crack_offset(y):
    """Jagged crack centre angle in degrees as a function of height."""
    return CRACK_DEG + 3.2 * math.sin(y * 3.1) + 1.8 * math.sin(y * 7.7)


def _bell_color(gx, gy, gz, nx, ny, nz, is_inner, is_bore, deg):
    # Smooth low-frequency cast-iron patina (no checkerboard mosaic!)
    n = (math.sin(gx * 0.95 + gz * 0.72) * math.cos(gy * 1.45 - gx * 0.45)) * 0.032
    n2 = 0.5 + 0.5 * math.sin(deg * 0.14 + gy * 0.85) * math.cos(deg * 0.07 - gy * 1.2)

    if is_bore:
        # Four cardinal guide zones scraped bright where bell slides on rack rails
        d_card = min(wrap_deg_dist(deg, c) for c in (0.0, 90.0, 180.0, 270.0))
        if d_card < 15.0:
            return mix3(pc.C_IRON_WORN, pc.C_BRASS_HOT, 0.35 * (1.0 - d_card / 15.0))
        return mix3(pc.C_OIL, pc.C_BRASS_DK, 0.25)

    if is_inner:
        # Finished heat-bright vaulted interior with heavy soot around both vault openings!
        if gy < 0.28:
            # Bare metal rubbed lip edge darkening slightly toward soot rim
            return mix3(pc.C_IRON_WORN, pc.C_SOOT, 0.28)
        t_hi = smoothstep(0.5, 4.1, gy)
        c = mix3(pc.C_HEAT_LOW, pc.C_HEAT_MID, smoothstep(0.3, 2.1, gy))
        c = mix3(c, pc.C_HEAT_CROWN, smoothstep(1.9, 4.2, gy))
        # Soot ring at lower vault mouth (Y=0.28..1.15) and upper bore throat opening (Y=3.85..4.42)
        soot_low = (1.0 - smoothstep(0.28, 1.15, gy)) * (0.55 + 0.35 * n2)
        soot_top = smoothstep(3.85, 4.42, gy) * (0.50 + 0.30 * n2)
        c = mix3(c, pc.C_SOOT, max(soot_low, soot_top))
        c = mix3(c, pc.C_SOOT, 0.14 * (1.0 - t_hi) * n2)
        c = tuple(max(0.06, min(0.99, ch + n * 0.5)) for ch in c)
        return c

    # Outer bell: cream enamel between dark cast rings, so the lid reads as bands from across the drum
    ring_lift = 0.0
    for ry in (0.72, 2.02, 3.74, 4.86):
        ring_lift = max(ring_lift, 1.0 - smoothstep(0.06, 0.22, abs(gy - ry)))
    c = mix3(pc.C_ENAMEL, pc.C_ENAMEL_SHADE, 0.55 * n2 * (1.0 - smoothstep(0.6, 2.4, gy)))
    c = tuple(max(0.05, min(0.98, ch + n)) for ch in c)
    if ring_lift > 0.35:
        c = mix3(pc.C_PUMP_IRON, pc.C_PUMP_IRON_LT, 0.65 * ring_lift)

    # Bottom lip rubbed to bright bare metal from repeated seating on the foot ring!
    if gy < 0.34:
        c = mix3(c, pc.C_IRON_WORN, 0.72 * (1.0 - gy / 0.34))

    # Subtle heat-temper blush on bulged hot belly side (deg ~ 38)
    d_hot = wrap_deg_dist(deg, 38.0)
    if d_hot < 62.0 and 0.60 < gy < 2.85:
        heat_t = (1.0 - d_hot / 62.0) * smoothstep(0.6, 1.4, gy) * (1.0 - smoothstep(2.0, 2.9, gy))
        c = mix3(c, (0.36, 0.22, 0.18), 0.36 * heat_t)

    # Soft rust bleeding under cast rings
    for ring_y in (0.72, 2.02, 3.74, 4.86):
        drop = ring_y - gy
        if 0.0 < drop < 0.45:
            c = mix3(c, pc.C_RUST, 0.32 * (1.0 - drop / 0.45) * (0.45 + 0.55 * n2))

    # Heavy oil & vertical rack-rail rub smears running down from the crown collar
    d_card = min(wrap_deg_dist(deg, a) for a in (0.0, 90.0, 180.0, 270.0))
    if d_card < 10.0 and gy > 3.25:
        c = mix3(c, pc.C_OIL, 0.40 * (1.0 - d_card / 10.0) * smoothstep(3.25, 4.85, gy))

    # Deep dark inside the carved V-groove crack!
    if 0.55 < gy < 3.45:
        dc = wrap_deg_dist(deg, _crack_offset(gy))
        if dc < 1.25:
            c = mix3(c, (0.03, 0.03, 0.03), 0.96)
        elif dc < 2.8:
            c = mix3(c, pc.C_SOOT, 0.78 * (1.0 - (dc - 1.25) / 1.55))
        elif dc < 5.2:
            c = mix3(c, pc.C_RUST, 0.38 * (1.0 - dc / 5.2))

    if ny > 0.65 and gy > 4.95:
        c = mix3(c, pc.C_SOOT, 0.36)
    return c


def _crack_groove_depth(deg, y):
    """Real carved V-groove: ~0.085 m deep, ~0.12 m wide (~1.6 deg full width at R=4.3 m)."""
    if y < 0.62 or y > 3.36:
        return 0.0
    env_y = smoothstep(0.62, 0.78, y) * (1.0 - smoothstep(3.20, 3.36, y))
    dc = wrap_deg_dist(deg, _crack_offset(y))
    half_deg = 0.92  # ~0.13 m wide at mid-belly, ~0.12 m average!
    if dc >= half_deg:
        return 0.0
    return 0.088 * (1.0 - dc / half_deg) * env_y


def _add_bell_shell(p, segs=56):
    # Insert dense angular columns right around CRACK_DEG so the carved V-groove reads razor-sharp!
    base_degs = [k * 360.0 / segs for k in range(segs)]
    crack_zone = [CRACK_DEG + d for d in (
        -6.0, -4.5, -3.2, -2.0, -1.0, -0.4, 0.0, 0.4, 1.0, 2.0, 3.2, 4.5, 6.0
    )]
    degs = sorted({round(d % 360.0, 4) for d in base_degs if wrap_deg_dist(d, CRACK_DEG) > 6.5} | {round(d % 360.0, 4) for d in crack_zone})

    rings = []
    for deg in degs:
        a = math.radians(deg)
        ca, sa = math.cos(a), math.sin(a)
        verts = []
        for idx, (r, y) in enumerate(PROFILE):
            rr = r
            if idx < N_OUT:
                rr += _hot_deform(deg, y) - _crack_groove_depth(deg, y)
            elif idx > N_OUT and y < 4.1:
                rr += _hot_deform(deg, y) * 0.55
            verts.append(p.bm.verts.new(Vector(g(rr * ca, y, rr * sa))))
        rings.append((deg, verts))

    n_rings = len(rings)
    faces = []
    slot_idx = p._slot("hot_steel")
    for k in range(n_rings):
        deg0, r0 = rings[k]
        _, r1 = rings[(k + 1) % n_rings]
        for j in range(N_ALL):
            j2 = (j + 1) % N_ALL
            f = p.bm.faces.new((r0[j], r1[j], r1[j2], r0[j2]))
            is_inner = j >= N_OUT
            is_bore = is_inner and PROFILE[j][1] >= 4.22
            f.material_index = slot_idx
            in_crack = (not is_inner) and (0.60 < PROFILE[j][1] < 3.40) and (wrap_deg_dist(deg0, _crack_offset(PROFILE[j][1])) < 1.8)
            # Crisp edge inside the carved V-groove so shadows bite hard!
            f.smooth = not (j == N_ALL - 1 or j == 0 or j == N_OUT - 1 or in_crack)
            for loop in f.loops:
                v = loop.vert
                gx, gy, gz = v.co.x, v.co.z, -v.co.y
                v_deg = (math.degrees(math.atan2(gz, gx)) + 360.0) % 360.0
                nx, ny, nz = f.normal.x, f.normal.z, -f.normal.y
                loop[p.col] = common.rgba(_bell_color(gx, gy, gz, nx, ny, nz, is_inner, is_bore, v_deg))
            faces.append(f)
    return faces


def _add_outer_ribs_and_details(p):
    # 8 cast vertical strengthening ribs curving up lower skirt between teeth (Y=0.52..2.02)
    rib_ys = [0.56, 0.90, 1.38, 1.88, 2.02]
    for k in range(8):
        deg = k * 45.0
        # Skip rib that collides directly with crack seam
        if wrap_deg_dist(deg, CRACK_DEG) < 12.0:
            continue
        a = math.radians(deg)
        ca, sa = math.cos(a), math.sin(a)
        for i in range(len(rib_ys) - 1):
            y0, y1 = rib_ys[i], rib_ys[i + 1]
            r0, r1 = _outer_r(deg, y0) + 0.04, _outer_r(deg, y1) + 0.04
            rb = gbeam(p, "hot_steel", (r0 * ca, y0, r0 * sa), (r1 * ca, y1, r1 * sa), 0.20, pc.C_PUMP_IRON_LT)
            pc.paint_faces(p, rb, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f:
                           mix3(pc.C_PUMP_IRON_LT, pc.C_RUST, 0.16 if ny < 0.0 else 0.0))

    # Crown gland bolts (NO hooks on the crown — strictly flat bolted flange!)
    for k in range(12):
        if k in (2, 7):
            continue  # two missing bolts for age
        a = math.tau * k / 12.0
        bx, bz = math.cos(a) * 2.15, math.sin(a) * 2.15
        hex_bolt(p, "hot_steel", (bx, 5.20, bz), (0, 1, 0),
                 r=0.09, h=0.09, color=pc.C_IRON_WORN if k % 2 else pc.C_RUST)

    # Four bronze guide shoes inside the Ø3.0 bore reaching inward to ride the cardinal rack rails
    for deg in (0.0, 90.0, 180.0, 270.0):
        a = math.radians(deg)
        ca, sa = math.cos(a), math.sin(a)
        shoe = gbox_rot(p, "hot_steel", (0.28, 0.78, 0.36), (ca * 1.40, 4.78, sa * 1.40),
                        (0.0, -a, 0.0), pc.C_BRASS_HOT)
        pc.paint_faces(p, shoe, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f:
                       mix3(pc.C_BRASS_HOT, pc.C_OIL, 0.22 if gy > 4.95 else 0.05))


def _add_inner_ribs(p):
    # 12 curved radial cast ribs inside the bell vault (big visual depth from 10 m below!)
    inner_pts = [
        (4.58, 0.44), (4.42, 0.96), (4.14, 1.62), (3.72, 2.34), (3.12, 3.08), (2.40, 3.74), (1.76, 4.18),
    ]
    for k in range(12):
        deg = k * 30.0
        a = math.radians(deg)
        ca, sa = math.cos(a), math.sin(a)
        for i in range(len(inner_pts) - 1):
            r0, y0 = inner_pts[i]
            r1, y1 = inner_pts[i + 1]
            r0 += _hot_deform(deg, y0) * 0.55 - 0.09
            r1 += _hot_deform(deg, y1) * 0.55 - 0.09
            rb = gbeam(p, "hot_steel", (r0 * ca, y0, r0 * sa), (r1 * ca, y1, r1 * sa), 0.16, pc.C_HEAT_MID)
            pc.paint_faces(p, rb, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f:
                           mix3(pc.C_HEAT_LOW, pc.C_HEAT_CROWN, smoothstep(0.4, 4.0, gy)))

    # 2 concentric inner cast baffle rings inside the dome vault
    for r_ring, y_ring in ((4.08, 1.68), (3.08, 3.08)):
        segs = 28
        for k in range(segs):
            a0 = math.tau * k / segs
            a1 = math.tau * (k + 1) / segs
            am = 0.5 * (a0 + a1)
            d_m = math.degrees(am)
            rr = r_ring + _hot_deform(d_m, y_ring) * 0.55 - 0.08
            p0 = (rr * math.cos(a0), y_ring, rr * math.sin(a0))
            p1 = (rr * math.cos(a1), y_ring, rr * math.sin(a1))
            seg_f = gbeam(p, "hot_steel", p0, p1, 0.14, pc.C_HEAT_CROWN)
            pc.paint_faces(p, seg_f, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f:
                           mix3(pc.C_HEAT_MID, pc.C_HEAT_CROWN, smoothstep(1.2, 3.4, gy)))


def _add_stitched_crack(p):
    # 7 forged iron butterfly staples bridging straight across the carved 0.08 m deep V-groove!
    # No solid filler beam inside the groove so the player looks right into the dark cast crack.
    for i in range(7):
        sy = 0.86 + i * 0.36
        sd = _crack_offset(sy)
        sa_rad = math.radians(sd)
        ca, sa = math.cos(sa_rad), math.sin(sa_rad)
        sr = _outer_r(sd, sy)
        # Slope of bell wall for staple tilt + crooked angle on staple #4
        slope = math.atan2(_outer_r(sd, sy + 0.12) - _outer_r(sd, sy - 0.12), 0.24)
        crooked = 0.22 if i == 4 else (0.06 if i % 2 == 0 else -0.04)
        # Main staple bar embedded cleanly across crack groove
        bar = gbox_rot(p, "hot_steel", (0.20, 0.16, 0.96),
                       (ca * (sr + 0.055), sy, sa * (sr + 0.055)),
                       (crooked, -sa_rad, slope), pc.C_PUMP_PATCH)
        pc.paint_faces(p, bar, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f:
                       mix3(pc.C_PUMP_PATCH, pc.C_IRON_WORN, 0.35 if (abs(nx) + abs(nz)) > 0.7 else 0.0))
        # Twin rivet studs deeply pinned through bar into solid cast iron on both sides of the groove
        tx, tz = -sa, ca
        for side in (-0.36, 0.36):
            bx = ca * (sr + 0.08) + tx * side
            bz = sa * (sr + 0.08) + tz * side
            hex_bolt(p, "hot_steel", (bx, sy + math.sin(crooked) * side * 0.92, bz),
                     (ca, 0.15, sa), r=0.068, h=0.14, color=pc.C_IRON_WORN)


def _add_foundry_plate(p):
    # Curved unlettered DARK tarnished bronze foundry plaque (never reads yellow — handle owns yellow!)
    y0, y1 = 1.18, 1.90
    d0, d1 = PLATE_DEG - 10.5, PLATE_DEG + 10.5
    pc.add_curved_patch(
        p, "hot_steel", _outer_r, d0, d1, y0, y1, thick=0.075, cols=6, rows=3,
        color_fn=lambda gx, gy, gz, nx, ny, nz, f: (
            pc.C_VERDIGRIS if (gy < y0 + 0.10 or gy > y1 - 0.10)
            else mix3((0.36, 0.24, 0.14), pc.C_BRASS_DK, 0.35)
        ),
    )
    # Raised inner blank horizontal bronze boss bars (zero text/writing)
    for by in (1.36, 1.72):
        pc.add_curved_patch(
            p, "hot_steel", _outer_r, d0 + 2.0, d1 - 2.0, by - 0.035, by + 0.035, thick=0.105,
            cols=5, rows=1, color=pc.C_BRASS_DK,
        )
    # 4 corner bronze rivets
    for rd in (d0 + 2.2, d1 - 2.2):
        for ry in (y0 + 0.12, y1 - 0.12):
            ar = math.radians(rd)
            rr = _outer_r(rd, ry) + 0.07
            hex_bolt(p, "hot_steel", (rr * math.cos(ar), ry, rr * math.sin(ar)),
                     (math.cos(ar), 0.15, math.sin(ar)), r=0.055, h=0.08, color=pc.C_BRASS)


def _add_repair_patch(p):
    # Bolted curved iron repair patch plate on the NW waist
    y0, y1 = 2.40, 3.35
    d0, d1 = PATCH_DEG - 12.0, PATCH_DEG + 12.0
    pc.add_curved_patch(
        p, "hot_steel", _outer_r, d0, d1, y0, y1, thick=0.085, cols=6, rows=4,
        color_fn=lambda gx, gy, gz, nx, ny, nz, f: (
            mix3(pc.C_PUMP_PATCH, pc.C_RUST, 0.25 if ny < 0.0 else 0.08)
        ),
    )
    for rd in (d0 + 2.5, d0 + 8.5, d1 - 8.5, d1 - 2.5):
        for ry in (y0 + 0.14, y1 - 0.14):
            if rd == d0 + 8.5 and ry == y0 + 0.14:
                continue  # missing bolt
            ar = math.radians(rd)
            rr = _outer_r(rd, ry) + 0.08
            hex_bolt(p, "hot_steel", (rr * math.cos(ar), ry, rr * math.sin(ar)),
                     (math.cos(ar), 0.25, math.sin(ar)), r=0.06, h=0.08, color=pc.C_IRON_WORN)


def _add_brass_teeth(p):
    # Twelve separate chamfered cast-brass dog teeth on the lip: 1.3 (tang) x 0.75 (height) x 0.75 (radial) at R=4.85!
    # Offset by 15 deg so they drop right between the foot's 12 lock stops (at 0, 30, 60...).
    for k in range(12):
        deg = k * 30.0 + 15.0
        a = math.radians(deg)
        ca, sa = math.cos(a), math.sin(a)
        tx, tz = -sa, ca
        chipped = (k == 5)
        pc.add_beveled_tooth(
            p, "hot_steel", (ca * 4.85, -0.185, sa * 4.85), -a,
            w_rad=0.75, h_y=0.75, w_tan=1.30, taper_bot=0.84, bevel_bot=0.18,
            color_fn=lambda gx, gy, gz, nx, ny, nz, ch=chipped, caa=ca, saa=sa: (
                mix3(pc.C_BRASS_DK, pc.C_OIL, 0.38) if gy > 0.06
                else (pc.C_IRON_WORN if (ny < -0.55 or (ch and nx > 0.0))
                      else (mix3(pc.C_BRASS, pc.C_IRON_WORN, 0.55) if (nx * caa + nz * saa) > 0.50 else pc.C_BRASS))
            ),
        )
        # Twin heavy cast-iron clamping cheek ears bolting tooth up onto the bell's thick lip
        for side in (-0.42, 0.42):
            cx = ca * 5.02 + tx * side
            cz = sa * 5.02 + tz * side
            ear = gbox_rot(p, "hot_steel", (0.48, 0.40, 0.24), (cx, 0.22, cz),
                           (0.0, -a, 0.0), pc.C_PUMP_IRON_DK)
            p.paint(ear, "hot_steel", pc.C_PUMP_IRON_DK)
            hex_bolt(p, "hot_steel", (ca * 5.26 + tx * side, 0.22, sa * 5.26 + tz * side),
                     (ca, 0.0, sa), r=0.06, h=0.08, color=pc.C_IRON_WORN)


def build():
    pc.setup_pump_slots()
    root = common.empty("flume_pump_bell")
    p = Part("Bell")
    _add_bell_shell(p, segs=56)
    _add_outer_ribs_and_details(p)
    _add_inner_ribs(p)
    _add_stitched_crack(p)
    _add_foundry_plate(p)
    _add_repair_patch(p)
    _add_brass_teeth(p)
    pc.finish_pump(p, (0.0, 0.0, 0.0), parent=root)
    pc.export_pump(root, "flume_pump_bell", max_tris=16000, max_draws=2)


if __name__ == "__main__":
    build()
