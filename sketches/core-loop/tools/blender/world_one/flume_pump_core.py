"""Flume Warden Pump — Piece 1c: flume_pump_core.glb.

Exact measurements (Godot Y-up, centre pivot at (0, 0, 0) -> placed at (0, 2.4, 0) in world):
  - Core: Ø5.6 x 3.4 high (local Y = -1.70..+1.70, world Y = 0.70..4.10).
  - Three Ø6.1 hoops (R_out=3.05), 0.22 high, centres at local Y = -1.25, 0.0, +1.25.
  - Hot glass visible all round (unbaked translucent `CoreGlass` node so the fight drives glow).
  - The 2 m ball passes directly through. Detail tuned for 0-4 m close-up.

Two draw calls: Core (`hot_steel`), CoreGlass (`glass`, unbaked).
Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/flume_pump_core.py
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_pump_common as pc  # noqa: E402
from _flume_pump_common import (  # noqa: E402
    Part, g, gbox_rot, gcyl_rot, gpipe_shell, hex_bolt, hn, mix3,
)
import common  # noqa: E402


def _add_core_frame(root):
    p = Part("Core")

    # Three heavy Ø6.1 (R_out=3.05) x 0.22 high machined pressure hoops at Y = -1.25, 0, +1.25
    for hy in (-1.25, 0.0, 1.25):
        hp = gpipe_shell(p, "hot_steel", [
            (2.79, hy - 0.11),
            (3.05, hy - 0.11),
            (3.05, hy - 0.06),
            (2.99, hy - 0.04),
            (2.99, hy + 0.04),
            (3.05, hy + 0.06),
            (3.05, hy + 0.11),
            (2.79, hy + 0.11),
        ], segs=36, color=pc.C_PUMP_IRON)
        pc.paint_faces(p, hp, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f, h0=hy: (
            mix3(pc.C_BRASS_HOT, pc.C_HEAT_MID, 0.35) if abs(gy - h0) < 0.045 and math.hypot(gx, gz) < 3.01
            else (mix3(pc.C_HEAT_LOW, pc.C_BRASS_DK, 0.45) if math.hypot(gx, gz) < 2.86
                  else mix3(pc.C_PUMP_IRON, pc.C_RUST, 0.22 if ny < -0.2 else 0.04))
        ))
        # Three bolted splice lap-joints per hoop (breaks circular smoothness up close!)
        for k in range(3):
            deg = k * 120.0 + (20.0 if hy == 0.0 else 0.0)
            a = math.radians(deg)
            ca, sa = math.cos(a), math.sin(a)
            tx, tz = -sa, ca
            sp = gbox_rot(p, "hot_steel", (0.14, 0.26, 0.56),
                          (ca * 3.04, hy, sa * 3.04), (0.0, -a, 0.0), pc.C_PUMP_PATCH)
            p.paint(sp, "hot_steel", pc.C_PUMP_PATCH)
            for dt in (-0.17, 0.17):
                hex_bolt(p, "hot_steel", (ca * 3.11 + tx * dt, hy, sa * 3.11 + tz * dt),
                         (ca, 0.0, sa), r=0.045, h=0.06, color=pc.C_IRON_WORN)

    # Top and bottom heavy cast pressure seating rings gripping the Ø5.6 glass cylinder
    for sy, sign in ((-1.61, -1.0), (1.61, 1.0)):
        ring = gpipe_shell(p, "hot_steel", [
            (2.50, sy - 0.09),
            (2.96, sy - 0.09),
            (2.96, sy + 0.09),
            (2.50, sy + 0.09),
        ], segs=36, color=pc.C_PUMP_IRON_DK)
        pc.paint_faces(p, ring, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f:
                       mix3(pc.C_PUMP_IRON_DK, pc.C_SOOT, 0.25 if ny < 0 else 0.08))
        # Inner heat-blued brass gasket lip
        gask = gpipe_shell(p, "hot_steel", [
            (2.47, sy - 0.05),
            (2.60, sy - 0.05),
            (2.60, sy + 0.05),
            (2.47, sy + 0.05),
        ], segs=32, color=pc.C_BRASS_DK)
        p.paint(gask, "hot_steel", mix3(pc.C_BRASS_DK, pc.C_HEAT_MID, 0.45))
        # 16 flange bolts around each seating ring (skip 2 for weathered wear)
        for k in range(16):
            if k in (4, 11) and sign > 0:
                continue
            a = math.tau * k / 16.0
            hex_bolt(p, "hot_steel", (math.cos(a) * 2.86, sy + sign * 0.09, math.sin(a) * 2.86),
                     (0.0, sign, 0.0), r=0.05, h=0.06, color=pc.C_IRON_WORN if k % 2 else pc.C_RUST)

    # 8 slender vertical tension tie-rods at 22.5 deg offsets (leaves cardinal sightlines wide open!)
    for k in range(8):
        deg = k * 45.0 + 22.5
        a = math.radians(deg)
        ca, sa = math.cos(a), math.sin(a)
        rod = gcyl_rot(p, "hot_steel", 0.055, 0.055, 3.40, (ca * 2.91, 0.0, sa * 2.91), (0, 0, 0), pc.C_IRON_WORN, segs=8)
        pc.paint_faces(p, rod, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f:
                       mix3(pc.C_IRON_WORN, pc.C_RUST, 0.18 if abs(gy) > 1.0 else 0.04))
        # Mid-height forged turnbuckle nut & top/bottom clamp nuts
        for ny in (-1.52, 0.0, 1.52):
            nut = gcyl_rot(p, "hot_steel", 0.095, 0.095, 0.24 if ny == 0.0 else 0.16,
                           (ca * 2.91, ny, sa * 2.91), (0, 0, 0), pc.C_BRASS_DK, segs=6)
            p.paint(nut, "hot_steel", pc.C_BRASS_DK if ny == 0.0 else pc.C_IRON_WORN)

    # Fluted inner depth cylinder right behind the glass (R=2.30..2.48) with 16 vertical flutes &
    # 4 dark spine ribs so the glow has crisp shadowed structure behind it while leaving Ø4.60 clear!
    n_seg = 64  # 16 flutes x 4 steps per flute
    flute_ring_lo, flute_ring_hi = [], []
    in_ring_lo, in_ring_hi = [], []
    for k in range(n_seg):
        a = math.tau * k / n_seg
        ca, sa = math.cos(a), math.sin(a)
        # Concave vertical flutes oscillating between R=2.37 and R=2.49
        r_out = 2.43 + 0.06 * math.cos(16.0 * a)
        r_in = 2.30
        flute_ring_lo.append(p.bm.verts.new(Vector(g(r_out * ca, -1.56, r_out * sa))))
        flute_ring_hi.append(p.bm.verts.new(Vector(g(r_out * ca, 1.56, r_out * sa))))
        in_ring_lo.append(p.bm.verts.new(Vector(g(r_in * ca, -1.56, r_in * sa))))
        in_ring_hi.append(p.bm.verts.new(Vector(g(r_in * ca, 1.56, r_in * sa))))
    ffaces = []
    for k in range(n_seg):
        k2 = (k + 1) % n_seg
        ffaces.append(p.bm.faces.new((flute_ring_lo[k], flute_ring_lo[k2], flute_ring_hi[k2], flute_ring_hi[k])))
        ffaces.append(p.bm.faces.new((in_ring_lo[k2], in_ring_lo[k], in_ring_hi[k], in_ring_hi[k2])))
        ffaces.append(p.bm.faces.new((in_ring_lo[k], in_ring_lo[k2], flute_ring_lo[k2], flute_ring_lo[k])))
        ffaces.append(p.bm.faces.new((flute_ring_hi[k], flute_ring_hi[k2], in_ring_hi[k2], in_ring_hi[k])))
    pc.paint_verts(p, ffaces, "hot_steel", lambda gx, gy, gz, nx, ny, nz: (
        mix3(pc.C_SOOT, pc.C_PUMP_IRON_DK, 0.25) if math.hypot(gx, gz) < 2.40
        else mix3(pc.C_HEAT_LOW, pc.C_SOOT, 0.42 + 0.25 * (1.0 - abs(gy) / 1.6))
    ), smooth=True)
    # 4 heavy dark vertical spine ribs right behind the glass (break up flat glow cylinder!)
    for deg in (45.0, 135.0, 225.0, 315.0):
        a = math.radians(deg)
        ca, sa = math.cos(a), math.sin(a)
        spine = gbox_rot(p, "hot_steel", (0.14, 3.16, 0.26), (ca * 2.48, 0.0, sa * 2.48),
                         (0.0, -a, 0.0), pc.C_SOOT)
        p.paint(spine, "hot_steel", pc.C_SOOT)

    # 4 small brass pressure-bleed cocks nestled on lower seating ring (close-up 0-4 m craft)
    for deg in (45.0, 135.0, 225.0, 315.0):
        a = math.radians(deg)
        ca, sa = math.cos(a), math.sin(a)
        ck = gcyl_rot(p, "hot_steel", 0.08, 0.07, 0.28, (ca * 3.04, -1.52, sa * 3.04),
                      (0.0, -a, math.pi * 0.5), pc.C_BRASS, segs=8)
        p.paint(ck, "hot_steel", pc.C_BRASS)
        cap = gcyl_rot(p, "hot_steel", 0.045, 0.045, 0.16, (ca * 3.16, -1.46, sa * 3.16),
                       (0.0, 0.0, 0.0), pc.C_BRASS_HOT, segs=6)
        p.paint(cap, "hot_steel", pc.C_BRASS_HOT)

    pc.finish_pump(p, (0.0, 0.0, 0.0), parent=root)


def _add_core_glass(root):
    # Thick watertight hollow glass drum (unbaked `glass` slot; fight drives heat glow & shatter).
    # Slight inner ribbing/scratch variation via barrel wall facets so light catches inside at 0-4 m.
    p = Part("CoreGlass")
    glass = gpipe_shell(p, "glass", [
        (2.60, -1.58),
        (2.80, -1.58),   # exact Ø5.6 outer diameter!
        (2.80, -0.82),
        (2.83, 0.00),    # tiny pressure swell mid-height
        (2.80, 0.82),
        (2.80, 1.58),
        (2.60, 1.58),
        (2.62, 0.65),    # subtle interior scratch ring step
        (2.58, 0.00),
        (2.62, -0.65),
    ], segs=48, color=(1.0, 0.74, 0.42))
    for f in glass:
        f.smooth = True
    p.paint(glass, "glass", (1.0, 0.74, 0.42))
    pc.finish_pump(p, (0.0, 0.0, 0.0), parent=root)


def build():
    pc.setup_pump_slots()
    root = common.empty("flume_pump_core")
    _add_core_frame(root)
    _add_core_glass(root)
    pc.export_pump(root, "flume_pump_core", max_tris=12000, max_draws=3)


if __name__ == "__main__":
    build()
