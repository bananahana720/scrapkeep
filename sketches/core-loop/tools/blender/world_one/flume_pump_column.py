"""Flume Warden Pump — Piece 1a: flume_pump_column.glb.

Exact measurements (Godot Y-up, origin at centre of drum floor):
  - Round foot: 9.0 x 0.7 x 9.0 (R=4.5, Y=0.0..0.7), stays in the floor.
    12 cast dog-clutch sockets on the perimeter catch the bell's 12 brass teeth when shut.
  - Bottom 4.5 m clear through the eye on all four cardinal directions (N/S/E/W) so a 2 m ball
    rolls directly through the core. Four arched cast-iron diagonal legs (45/135/225/315 deg)
    carry the 20 m column cleanly outside the Ø6.1 core hoops AND inside the hollow bell when shut.
  - Column shaft: Ø2.4 x 20 high overall (shaft Y=4.5..20.0), pivot at (0, 0, 0).
  - Four toothed rack rails on cardinal faces (+X, -X, +Z, -Z), oil tracks, bolted collars,
    and heavy arm slew collar around Y=8.5. Top whistle flange at Y=20.0.

Single draw call (hot_steel).
Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/flume_pump_column.py
"""
import math
import os
import sys

import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_pump_common as pc  # noqa: E402
from _flume_pump_common import (  # noqa: E402
    Part, g, gbox_rot, gcyl_rot, gpipe_shell, gbeam, hex_bolt, hn, mix3, mul3, smoothstep,
)
import common  # noqa: E402


def _weather_iron(gx, gy, gz, nx, ny, nz, base, oil_bias=0.0):
    n = (hn(gx * 1.9, gy * 1.7, gz * 1.9) - 0.5) * 0.08
    n2 = hn(gx * 0.65 + 4.1, gy * 0.9, gz * 0.65 - 2.3)
    c = tuple(max(0.05, min(0.95, ch + n)) for ch in base)
    # Upper soot toward whistle crown (Y=14..20)
    soot_t = smoothstep(13.5, 19.8, gy) * (0.28 + 0.18 * n2)
    c = mix3(c, pc.C_SOOT, soot_t)
    # Rust streaks on undersides & lower floor splash
    if ny < -0.25:
        c = mix3(c, pc.C_RUST, 0.24 * min(1.0, (-ny - 0.2) * 1.5))
    if gy < 1.0:
        c = mix3(c, pc.C_SOOT, 0.22 * (1.0 - max(0.0, gy)))
    if oil_bias > 0.0:
        c = mix3(c, pc.C_OIL, oil_bias)
    # Subtle sun-worn top edges
    if ny > 0.65 and gy > 1.0:
        c = mix3(c, pc.C_PUMP_IRON_LT, 0.14)
    return c


def _add_foot(p):
    # Main Ø9.0 x 0.70 stepped round foundation plinth (exact 9.0 diameter body)
    profile = [
        (0.05, 0.00),
        (4.50, 0.00),
        (4.50, 0.26),
        (4.42, 0.34),
        (4.42, 0.56),
        (4.28, 0.70),
        (2.42, 0.70),
        (2.32, 0.52),
        (2.32, 0.16),
        (0.05, 0.16),
    ]
    faces = gpipe_shell(p, "hot_steel", profile, segs=36, color=pc.C_PUMP_IRON_DK)
    pc.paint_faces(p, faces, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f: (
        _weather_iron(gx, gy, gz, nx, ny, nz,
                      pc.C_PUMP_IRON_LT if gy > 0.66 else pc.C_PUMP_IRON_DK,
                      oil_bias=0.18 if math.hypot(gx, gz) < 2.9 else 0.0)
    ))

    # Recessed machined core-seat curb ring (catches oil/heat from core)
    seat = gpipe_shell(p, "hot_steel", [
        (2.55, 0.64), (3.08, 0.64), (3.08, 0.74), (2.55, 0.74),
    ], segs=32, color=pc.C_SOOT)
    pc.paint_faces(p, seat, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f:
                   mix3(pc.C_PUMP_IRON_DK, pc.C_BRASS_DK, 0.22 if ny > 0.5 else 0.08))

    # 12 cast bayoneted tooth socket blocks/divider lugs around perimeter (offset 0 deg so teeth at 15+30k slot right between)
    for k in range(12):
        a = math.radians(k * 30.0)
        ca, sa = math.cos(a), math.sin(a)
        # Compact low dog-stop lug staying tight to foot rim R=4.35..4.68
        lug = gbox_rot(p, "hot_steel", (0.46, 0.52, 0.36), (ca * 4.44, 0.28, sa * 4.44),
                       (0.0, -a, 0.0), pc.C_PUMP_IRON_DK)
        pc.paint_faces(p, lug, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f:
                       mix3(pc.C_PUMP_IRON, pc.C_OIL, 0.30) if ny < 0.6 else pc.C_IRON_WORN)
        # Anchor bolts in pairs (skip two bolts intentionally for age)
        if k not in (3, 9):
            a2 = math.radians(k * 30.0 + 15.0)
            bx, bz = math.cos(a2) * 3.85, math.sin(a2) * 3.85
            b = hex_bolt(p, "hot_steel", (bx, 0.70, bz), (0, 1, 0),
                         r=0.095, h=0.09, color=pc.C_IRON_WORN if k % 2 == 0 else pc.C_RUST)
            p.paint(b, "hot_steel", pc.C_IRON_WORN if k % 3 != 0 else pc.C_RUST)


def _add_arch_leg(p, ang_deg):
    """Curved forged cast-iron arch leg at diagonal angle.
    Clears Ø6.1 core hoops (R<=3.05) AND stays inside hollow bell when shut (Y_world 0.65..5.85)."""
    a = math.radians(ang_deg)
    ca, sa = math.cos(a), math.sin(a)
    tx, tz = -sa, ca
    # Stations: (r_center, y, half_radial, half_tang)
    stations = [
        (3.86, 0.62, 0.28, 0.34),
        (3.74, 1.30, 0.24, 0.28),
        (3.62, 2.15, 0.22, 0.24),
        (3.48, 2.95, 0.22, 0.24),
        (3.26, 3.65, 0.23, 0.25),
        (2.86, 4.18, 0.26, 0.28),
        (2.14, 4.58, 0.30, 0.32),
        (1.30, 4.86, 0.34, 0.36),
    ]
    rings = []
    for rc, y, hr, ht in stations:
        # Chamfered octagonal cross section for cast-iron edge highlight
        pts = [
            (-hr * 0.65, -ht), (hr * 0.65, -ht), (hr, -ht * 0.60), (hr, ht * 0.60),
            (hr * 0.65, ht), (-hr * 0.65, ht), (-hr, ht * 0.60), (-hr, -ht * 0.60),
        ]
        ring = []
        for dr, dt in pts:
            r = rc + dr
            wx = r * ca + dt * tx
            wz = r * sa + dt * tz
            ring.append(p.bm.verts.new(Vector(g(wx, y, wz))))
        rings.append(ring)

    faces = []
    n_s = len(rings[0])
    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(n_s):
            s2 = (s + 1) % n_s
            faces.append(p.bm.faces.new((r0[s], r0[s2], r1[s2], r1[s])))
    faces.append(p.bm.faces.new(list(reversed(rings[0]))))
    faces.append(p.bm.faces.new(rings[-1]))

    pc.paint_faces(p, faces, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f: (
        _weather_iron(gx, gy, gz, nx, ny, nz,
                      pc.C_PUMP_IRON_LT if (nx * ca + nz * sa) > 0.4 else pc.C_PUMP_IRON,
                      oil_bias=0.14 * smoothstep(3.8, 4.9, gy))
    ))

    # Foot anchor gusset flange & rivets
    fl = gbox_rot(p, "hot_steel", (0.86, 0.22, 0.92), (ca * 3.84, 0.78, sa * 3.84),
                  (0.0, -a, 0.0), pc.C_PUMP_IRON_DK)
    pc.paint_faces(p, fl, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f:
                   _weather_iron(gx, gy, gz, nx, ny, nz, pc.C_PUMP_IRON_DK))
    for dr in (-0.28, 0.28):
        for dt in (-0.30, 0.30):
            bx = (3.84 + dr) * ca + dt * tx
            bz = (3.84 + dr) * sa + dt * tz
            hex_bolt(p, "hot_steel", (bx, 0.89, bz), (0, 1, 0), r=0.055, h=0.07, color=pc.C_IRON_WORN)

    # Raised central stiffening web along outer spine of arch leg
    for i in range(len(stations) - 1):
        r0, y0, hr0, _ = stations[i]
        r1, y1, hr1, _ = stations[i + 1]
        a_pt = ((r0 + hr0 + 0.01) * ca, y0, (r0 + hr0 + 0.01) * sa)
        b_pt = ((r1 + hr1 + 0.01) * ca, y1, (r1 + hr1 + 0.01) * sa)
        wb = gbeam(p, "hot_steel", a_pt, b_pt, 0.14, pc.C_PUMP_IRON_LT)
        pc.paint_faces(p, wb, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f:
                       _weather_iron(gx, gy, gz, nx, ny, nz, pc.C_PUMP_IRON_LT))


def _add_shaft_and_racks(p):
    # Main cast-iron column barrel from Y=4.35 (eye collar) to Y=20.0 (whistle seat).
    # Stepped slightly wider at collars; barrel body R=1.08 (Ø2.16) so 4 rack rails reach exact Ø2.4 (R=1.22).
    profile = [
        (0.05, 4.35),
        (1.52, 4.35),
        (1.62, 4.55),
        (1.62, 4.92),
        (1.36, 5.20),
        (1.08, 5.45),
        (1.08, 7.90),
        (1.24, 8.02),   # arm slew bearing seat flange
        (1.24, 8.98),
        (1.06, 9.10),
        (1.06, 12.15),
        (1.18, 12.22),  # mid bolted flange
        (1.18, 12.50),
        (1.04, 12.58),
        (1.04, 15.85),
        (1.16, 15.92),  # upper bolted flange
        (1.16, 16.20),
        (1.02, 16.28),
        (1.02, 19.38),
        (1.30, 19.55),  # heavy top whistle mounting flange
        (1.34, 19.72),
        (1.34, 20.00),
        (0.05, 20.00),
    ]
    shaft = gpipe_shell(p, "hot_steel", profile, segs=32, color=pc.C_PUMP_IRON)
    pc.paint_verts(p, shaft, "hot_steel", lambda gx, gy, gz, nx, ny, nz: (
        _weather_iron(
            gx, gy, gz, nx, ny, nz,
            pc.C_PUMP_IRON_DK if (7.95 < gy < 9.05 or 12.2 < gy < 12.52 or 15.9 < gy < 16.22 or gy > 19.5)
            else pc.C_PUMP_IRON,
            # Heavy oil streaks running down from all 4 cardinal rack rails
            oil_bias=(0.62 * smoothstep(19.0, 5.2, gy) * (0.45 + 0.55 * max(0.0, math.sin(gy * 1.15 + gx * 2.0))))
            if (abs(gx) < 0.46 or abs(gz) < 0.46) else 0.0,
        )
    ), smooth=True)

    # Subtle oil-drip collar catch cup below bottom flange (Y=4.4..4.6)
    for k in range(12):
        a = math.tau * k / 12.0
        if k == 5:
            continue  # one missing bolt
        hex_bolt(p, "hot_steel", (math.cos(a) * 1.48, 4.92, math.sin(a) * 1.48), (0, 1, 0),
                 r=0.07, h=0.08, color=pc.C_IRON_WORN if k % 3 else pc.C_RUST)
        hex_bolt(p, "hot_steel", (math.cos(a) * 1.20, 20.00, math.sin(a) * 1.20), (0, 1, 0),
                 r=0.06, h=0.07, color=pc.C_IRON_WORN if k % 2 else pc.C_SOOT)

    # Four toothed rack rails on cardinal faces (+X, -X, +Z, -Z), Y=5.15..19.35.
    # Backing bar R=1.00..1.14, machined rack teeth projecting to R=1.28 (inside bell bore R=1.50!).
    for deg in (0.0, 90.0, 180.0, 270.0):
        a = math.radians(deg)
        ca, sa = math.cos(a), math.sin(a)
        # Backing channel rail
        rail = gbox_rot(p, "hot_steel", (0.20, 14.20, 0.40), (ca * 1.07, 12.25, sa * 1.07),
                        (0.0, -a, 0.0), pc.C_OIL)
        pc.paint_faces(p, rail, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f:
                       mix3(pc.C_PUMP_IRON_DK, pc.C_OIL, 0.55))
        # Side guide cheek strips scraped bright where the bell bore rides
        for side in (-1.0, 1.0):
            tx, tz = -sa * side * 0.23, ca * side * 0.23
            strip = gbox_rot(p, "hot_steel", (0.10, 14.00, 0.07),
                             (ca * 1.12 + tx, 12.25, sa * 1.12 + tz),
                             (0.0, -a, 0.0), pc.C_IRON_WORN)
            pc.paint_faces(p, strip, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f:
                           mix3(pc.C_IRON_WORN, pc.C_OIL, 0.35 if gy < 7.2 else 0.12))
        # Individual gear rack teeth (22 bold teeth per face -> crisp silhouette & readable at 10-32 m!)
        n_teeth = 22
        y_lo, y_hi = 5.45, 19.05
        step = (y_hi - y_lo) / (n_teeth - 1)
        for i in range(n_teeth):
            ty = y_lo + i * step
            # Rubbed bright steel/brass on active travel range (Y=5.5..15.7), oil-dark higher up
            worn = ty < 15.8
            tooth = gbox_rot(p, "hot_steel", (0.28, 0.26, 0.28),
                             (ca * 1.16, ty, sa * 1.16),
                             (0.0, -a, 0.0), pc.C_IRON_WORN)
            col_t = mix3(pc.C_BRASS_DK, pc.C_IRON_WORN, 0.62) if worn else mix3(pc.C_PUMP_IRON_DK, pc.C_OIL, 0.45)
            pc.paint_faces(p, tooth, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f, c=col_t:
                           mix3(c, pc.C_BRASS_HOT, 0.25) if (nx * ca + nz * sa) > 0.5 and worn else c)

    # Diagonal structural corner oil/grease pipes tucked near flange waist (breaks cylinder silhouette)
    for deg in (45.0, 225.0):
        a = math.radians(deg)
        ca, sa = math.cos(a), math.sin(a)
        pp = gcyl_rot(p, "hot_steel", 0.09, 0.09, 14.3, (ca * 1.07, 12.40, sa * 1.07), (0, 0, 0), pc.C_BRASS_DK, segs=8)
        pc.paint_faces(p, pp, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f:
                       mix3(pc.C_BRASS_DK, pc.C_OIL, 0.40 * smoothstep(13.0, 19.0, gy)))
        # Pipe clamp bands
        for cy in (6.8, 10.6, 14.2, 17.8):
            cl = gbox_rot(p, "hot_steel", (0.24, 0.16, 0.24), (ca * 1.07, cy, sa * 1.07),
                          (0.0, -a, 0.0), pc.C_PUMP_IRON_DK)
            p.paint(cl, "hot_steel", pc.C_PUMP_IRON_DK)


def _add_heat_ring(root):
    # Unbaked emissive ring inside the R=4.85 tooth circle (Y=0.25..0.55), proud of R=4.50 foot wall.
    # Fight builder drives its brightness so a thin red line glows between the locked teeth when shut.
    p = Part("HeatRing")
    ring = gpipe_shell(p, "lamp", [
        (4.53, 0.25),
        (4.65, 0.25),
        (4.65, 0.55),
        (4.53, 0.55),
    ], segs=48, color=(1.0, 0.22, 0.06))
    for f in ring:
        f.smooth = True
    p.paint(ring, "lamp", (1.0, 0.22, 0.06))
    return pc.finish_pump(p, (0.0, 0.0, 0.0), parent=root)


def build():
    pc.setup_pump_slots()
    root = common.empty("flume_pump_column")
    p = Part("Column")
    _add_foot(p)
    for ang in (45.0, 135.0, 225.0, 315.0):
        _add_arch_leg(p, ang)
    _add_shaft_and_racks(p)
    pc.finish_pump(p, (0.0, 0.0, 0.0), parent=root)
    _add_heat_ring(root)
    pc.export_pump(root, "flume_pump_column", max_tris=16000, max_draws=3)


if __name__ == "__main__":
    build()
