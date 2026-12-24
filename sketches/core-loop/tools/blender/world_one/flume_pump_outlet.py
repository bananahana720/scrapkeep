"""Flume Warden Pump — Piece 4: flume_pump_outlet.glb.

Exact measurements (Godot Y-up, flange pivot at (0, 0, 0) -> placed at (0, 5, 0) toward west trough):
  - Ø2.1 pipe (R_out=1.05, R_in=0.88 hollow), 7.0 m long along local +Z.
  - Two separate pieces meeting at a jagged split/bolted join at Z = 3.0 m:
      * OutletShort (pivot (0, 0, 0), Z = 0..3 m): heavy bolted flange at Z = 0, ragged torn open end at Z = 3 m.
      * OutletLong  (pivot (0, 0, 3.0), local Z = 0..4 m -> world Z = 3..7 m): exact matching split face at
        local Z = 0 so the outer piece swings down about local X into the water on the second break.

Two draw calls sharing one material (`hot_steel`).
Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/flume_pump_outlet.py
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_pump_common as pc  # noqa: E402
from _flume_pump_common import (  # noqa: E402
    Part, g, gbox_rot, hex_bolt, mix3, smoothstep,
)
import common  # noqa: E402

R_OUT = 1.05  # exact Ø2.1 pipe
R_IN = 0.88   # thick 0.17 m cast iron pipe wall
JOIN_Z = 3.0
TOTAL_Z = 7.0


def _split_z(deg):
    """Matching jagged torn seam around Z = 3.0 m (offset ±0.26 m)."""
    a = math.radians(deg)
    return (
        0.16 * math.sin(3.0 * a + 0.4)
        + 0.10 * math.cos(5.0 * a - 1.1)
        + 0.06 * math.sin(9.0 * a + 2.0)
    )


def _add_jagged_pipe(p, z0_fn, z1_fn, segs=36, rings_z=6, color_fn=None):
    """Watertight hollow thick-walled pipe along Godot +Z with custom start/end Z curves."""
    outer_rows, inner_rows = [], []
    for iz in range(rings_z + 1):
        t = iz / rings_z
        row_o, row_i = [], []
        for k in range(segs):
            deg = k * 360.0 / segs
            a = math.radians(deg)
            ca, sa = math.cos(a), math.sin(a)
            zz = z0_fn(deg) + (z1_fn(deg) - z0_fn(deg)) * t
            # Slight cast stiffening rib flare near ends / mid-barrel
            rib = 0.0
            row_o.append(p.bm.verts.new(Vector(g((R_OUT + rib) * ca, (R_OUT + rib) * sa, zz))))
            row_i.append(p.bm.verts.new(Vector(g(R_IN * ca, R_IN * sa, zz))))
        outer_rows.append(row_o)
        inner_rows.append(row_i)

    faces = []
    for iz in range(rings_z):
        o0, o1 = outer_rows[iz], outer_rows[iz + 1]
        i0, i1 = inner_rows[iz], inner_rows[iz + 1]
        for k in range(segs):
            k2 = (k + 1) % segs
            faces.append(p.bm.faces.new((o0[k], o1[k], o1[k2], o0[k2])))
            faces.append(p.bm.faces.new((i0[k2], i1[k2], i1[k], i0[k])))
    # End caps sealing wall thickness cleanly
    for k in range(segs):
        k2 = (k + 1) % segs
        faces.append(p.bm.faces.new((inner_rows[0][k], outer_rows[0][k], outer_rows[0][k2], inner_rows[0][k2])))
        faces.append(p.bm.faces.new((outer_rows[-1][k], inner_rows[-1][k], inner_rows[-1][k2], outer_rows[-1][k2])))

    if color_fn:
        pc.paint_verts(p, faces, "hot_steel", color_fn, smooth=False)
    else:
        p.paint(faces, "hot_steel", pc.C_PUMP_IRON)
    return faces


def _add_flange_ring(p, z_center, r_outer=1.30, width=0.22, bolts=12, skip_idx=()):
    """Heavy bolted cast-iron pipe flange collar along +Z."""
    from _flume_pump_common import gpipe_shell
    fl = gpipe_shell(p, "hot_steel", [
        (R_OUT - 0.02, -width * 0.5),
        (r_outer, -width * 0.5),
        (r_outer, width * 0.5),
        (R_OUT - 0.02, width * 0.5),
    ], segs=32, loc_g=(0.0, 0.0, z_center), rot_g=(math.pi * 0.5, 0.0, 0.0), color=pc.C_PUMP_IRON_DK)
    pc.paint_verts(p, fl, "hot_steel", lambda gx, gy, gz, nx, ny, nz: (
        mix3(pc.C_PUMP_IRON_DK, pc.C_RUST, 0.25 if ny < -0.2 else 0.04)
    ), smooth=True)
    for k in range(bolts):
        if k in skip_idx:
            continue
        a = math.tau * k / bolts
        hex_bolt(p, "hot_steel", (math.cos(a) * (r_outer - 0.12), math.sin(a) * (r_outer - 0.12), z_center + width * 0.5),
                 (0, 0, 1), r=0.055, h=0.07, color=pc.C_IRON_WORN if k % 2 else pc.C_RUST)


def _add_outlet_short(root):
    p = Part("OutletShort")

    def col_fn(gx, gy, gz, nx, ny, nz):
        r = math.hypot(gx, gy)
        deg = (math.degrees(math.atan2(gy, gx)) + 360.0) % 360.0
        seam_d = abs(gz - (JOIN_Z + _split_z(deg)))
        # Bright torn bare metal right on the jagged break face!
        if seam_d < 0.09:
            return pc.C_IRON_WORN
        if r < R_IN + 0.04:
            return mix3(pc.C_SOOT, pc.C_OIL, 0.45)
        c = mix3(pc.C_PUMP_IRON, pc.C_RUST, 0.28 * smoothstep(0.0, -0.8, gy))
        if seam_d < 0.28:
            c = mix3(c, pc.C_SOOT, 0.40 * (1.0 - seam_d / 0.28))
        return c

    _add_jagged_pipe(p, lambda d: 0.0, lambda d: JOIN_Z + _split_z(d), segs=40, rings_z=6, color_fn=col_fn)
    _add_flange_ring(p, 0.12, r_outer=1.34, width=0.24, bolts=12, skip_idx=(4,))
    _add_flange_ring(p, 1.50, r_outer=1.18, width=0.18, bolts=10, skip_idx=(7,))
    # Two torn bolt-lug ears on the rim just behind the split
    for deg in (25.0, 205.0):
        a = math.radians(deg)
        z_ear = JOIN_Z + _split_z(deg) - 0.18
        ear = gbox_rot(p, "hot_steel", (0.28, 0.22, 0.20),
                       (math.cos(a) * 1.12, math.sin(a) * 1.12, z_ear),
                       (0.0, 0.0, a), pc.C_PUMP_IRON_DK)
        p.paint(ear, "hot_steel", pc.C_PUMP_IRON_DK)

    return pc.finish_pump(p, (0.0, 0.0, 0.0), parent=root)


def _add_outlet_long(root):
    # Pivot at join (0, 0, 3.0) so swinging about local X drops outer piece straight into the water!
    p = Part("OutletLong")

    def col_fn(gx, gy, gz, nx, ny, nz):
        r = math.hypot(gx, gy)
        deg = (math.degrees(math.atan2(gy, gx)) + 360.0) % 360.0
        seam_d = abs(gz - (JOIN_Z + _split_z(deg)))
        if seam_d < 0.09:
            return pc.C_IRON_WORN
        if r < R_IN + 0.04:
            return mix3(pc.C_SOOT, pc.C_OIL, 0.45)
        c = mix3(pc.C_PUMP_IRON, pc.C_RUST, 0.34 * smoothstep(0.0, -0.8, gy))
        # Wet dark patina on outer discharge end dipping into water
        c = mix3(c, pc.C_OIL, 0.32 * smoothstep(5.5, 7.0, gz))
        if seam_d < 0.28:
            c = mix3(c, pc.C_SOOT, 0.40 * (1.0 - seam_d / 0.28))
        return c

    _add_jagged_pipe(p, lambda d: JOIN_Z + _split_z(d) + 0.015, lambda d: TOTAL_Z, segs=40, rings_z=7, color_fn=col_fn)
    _add_flange_ring(p, 5.10, r_outer=1.18, width=0.18, bolts=10, skip_idx=(2,))
    _add_flange_ring(p, 6.86, r_outer=1.28, width=0.24, bolts=12, skip_idx=(1, 9))
    # Matching split bolt-lug ears on outer side of break
    for deg in (25.0, 205.0):
        a = math.radians(deg)
        z_ear = JOIN_Z + _split_z(deg) + 0.20
        ear = gbox_rot(p, "hot_steel", (0.28, 0.22, 0.20),
                       (math.cos(a) * 1.12, math.sin(a) * 1.12, z_ear),
                       (0.0, 0.0, a), pc.C_PUMP_IRON_DK)
        p.paint(ear, "hot_steel", pc.C_PUMP_IRON_DK)

    return pc.finish_pump(p, (0.0, 0.0, JOIN_Z), parent=root)


def build():
    pc.setup_pump_slots()
    root = common.empty("flume_pump_outlet")
    _add_outlet_short(root)
    _add_outlet_long(root)
    pc.export_pump(root, "flume_pump_outlet", max_tris=8000, max_draws=2)


if __name__ == "__main__":
    build()
