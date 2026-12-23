"""Flume Warden Pump: flume_pump_boom.glb & flume_pump_boom_lod60.glb.

Godot Y-up, metres (game draws the whole pump 1.5x). Origin on column axis at collar height.
The pipe runs out along +X, radius 0.52, through the exact contract waypoints and ends at (16.0, -1.8, 0.0).
Lowest point strictly >= -1.80 m. Nodes: flume_pump_boom > Boom (1 mesh, 1 draw `hot_steel`).
No colliders, no scale/rotation on any node, no yellow, no signal red, no teal, no letters, no glow.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/flume_pump_boom.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_pump_common as pc  # noqa: E402
from _flume_pump_common import Part, gbeam, gbox_rot, gpipe_shell, gtube, hex_bolt, hn, mix3  # noqa: E402
import common  # noqa: E402

C_ENAMEL = (0.96, 0.91, 0.78)
C_ENAMEL_SHADE = (0.80, 0.72, 0.58)
C_IRON_DK = (0.12, 0.17, 0.18)
C_IRON = (0.19, 0.27, 0.28)
C_IRON_LT = (0.28, 0.36, 0.37)
C_WORN = (0.68, 0.70, 0.70)
C_OIL = (0.07, 0.08, 0.08)
C_SOOT = (0.09, 0.08, 0.08)
C_RUST = (0.46, 0.21, 0.12)

PATH = [
    (1.3, 0.0), (3.2, 0.7), (6.0, 1.35), (9.0, 1.6),
    (12.0, 1.35), (14.2, 0.7), (15.5, -0.3), (16.0, -1.8),
]
RADIUS = 0.52
FLANGE_TS = (0.42, 1.45, 2.55, 3.65, 4.75, 5.75)


def _along(t):
    i = min(int(t), len(PATH) - 2)
    (x0, y0), (x1, y1) = PATH[i], PATH[i + 1]
    k = t - i
    return x0 + (x1 - x0) * k, y0 + (y1 - y0) * k, math.atan2(y1 - y0, x1 - x0)


def _paint_enamel(gx, gy, gz, nx, ny, nz):
    """Smooth cream enamel readable from 40 m with soft oil/rust grime beside flanges (zero blocky squares!)."""
    shade = pc.smoothstep(-0.6, 0.7, -ny)
    c = mix3(C_ENAMEL, C_ENAMEL_SHADE, shade * 0.72)
    # Soft dark rust/oil bleed near bolted flanges
    near_fl = min(abs(gx - _along(t)[0]) for t in FLANGE_TS)
    fl_env = 1.0 - pc.smoothstep(0.10, 0.52, near_fl)
    if fl_env > 0.0:
        wob = 0.5 + 0.5 * math.sin(gx * 4.5 + gz * 6.0)
        drip = pc.smoothstep(0.05, 0.65, -ny)
        c = mix3(c, C_RUST, fl_env * (0.28 + 0.25 * wob))
        c = mix3(c, C_OIL, fl_env * drip * 0.48)
    # Soft subtle underside wear & rust edge along bottom belly
    wear = pc.smoothstep(0.72, 0.92, hn(gx * 0.95 + 1.3, gy * 1.4, gz * 1.7))
    c = mix3(c, mix3(C_IRON_DK, C_RUST, 0.40), wear * 0.42)
    # Gentle soot dusting near end drop-elbow
    if gx > 14.0:
        c = mix3(c, C_SOOT, pc.smoothstep(14.0, 16.0, gx) * 0.22)
    return c


def _build_boom(name, is_lod60=False):
    pc.setup_pump_slots()
    root = common.empty("flume_pump_boom")
    p = Part("Boom")

    segs = 8 if is_lod60 else 16
    # End pipe center at (16.0, -1.58) so the swivel flange bottom sits EXACT at y = -1.80 (never lower!).
    boom_pts = [(x, y, 0.0) for x, y in PATH[:-1]] + [(16.0, -1.58, 0.0)]
    pipe = gtube(p, "hot_steel", boom_pts, RADIUS, segs=segs, color=C_ENAMEL)
    pc.paint_verts(p, pipe, "hot_steel", _paint_enamel, smooth=True)

    # Turning 1/3 collar ring (inner r=1.30, outer r=1.78, height=0.84 -> 3 close into one!)
    third = math.pi / 3.0
    collar_segs = 4 if is_lod60 else 10
    collar = gpipe_shell(
        p, "hot_steel",
        [(1.30, -0.42), (1.78, -0.42), (1.78, 0.42), (1.30, 0.42)],
        segs=collar_segs, a0=-third + 0.03, a1=third - 0.03, color=C_IRON_DK,
    )
    pc.paint_verts(p, collar, "hot_steel", lambda gx, gy, gz, nx, ny, nz: (
        C_IRON_LT if abs(ny) > 0.75 else C_IRON_DK), smooth=False)

    # Collar rim ribs & bolts on LOD0 only (keeps _lod60 strictly <= 438 tris!)
    if not is_lod60:
        for y_rim in (-0.36, 0.36):
            rib = gpipe_shell(
                p, "hot_steel",
                [(1.74, y_rim - 0.055), (1.84, y_rim - 0.055), (1.84, y_rim + 0.055), (1.74, y_rim + 0.055)],
                segs=collar_segs, a0=-third + 0.05, a1=third - 0.05, color=C_IRON_LT,
            )
            p.paint(rib, "hot_steel", C_IRON_LT)
        # Collar flange bolts (bare metal)
        for ai in range(4):
            ang = (-third + 0.16) + ai * (2.0 * (third - 0.16) / 3.0)
            ca, sa = math.cos(ang), math.sin(ang)
            for yy in (-0.20, 0.20):
                hex_bolt(p, "hot_steel", (1.82 * ca, yy, 1.82 * sa), (ca, 0.0, sa), r=0.065, h=0.07, color=C_WORN)

    # Bolted cast-iron pipe flanges (dark iron rings contrasting starkly against cream enamel!)
    fl_segs = 6 if is_lod60 else 14
    fl_ts = (1.45, 3.65) if is_lod60 else FLANGE_TS
    for t in fl_ts:
        x, y, tilt = _along(t)
        rot = (0.0, 0.0, tilt - math.pi * 0.5)
        ring = gpipe_shell(
            p, "hot_steel",
            [(0.44, -0.14), (0.76, -0.14), (0.76, 0.14), (0.44, 0.14)],
            segs=fl_segs, loc_g=(x, y, 0.0), rot_g=rot, color=C_IRON_DK,
        )
        pc.paint_verts(p, ring, "hot_steel", lambda gx, gy, gz, nx, ny, nz: (
            C_IRON_LT if abs(nx) > 0.65 else C_IRON_DK), smooth=False)
        if not is_lod60:
            # Bare steel coupling bolts around top & flanks (stay well above y=-1.80)
            tx, ty = math.cos(tilt), math.sin(tilt)
            nx_p, ny_p = -ty, tx
            for bi in range(6):
                a = bi * math.tau / 6.0
                ca, sa = math.cos(a), math.sin(a)
                bx = x + nx_p * (0.66 * ca)
                by = y + ny_p * (0.66 * ca)
                bz = 0.66 * sa
                hex_bolt(p, "hot_steel", (bx - tx * 0.13, by - ty * 0.13, bz), (-tx, -ty, 0.0), r=0.052, h=0.06, color=C_WORN)

    # Exact end swivel flange at (16.0, -1.80, 0.0) — bottom flush at y = -1.80 (never lower!)
    end_fl = gpipe_shell(
        p, "hot_steel",
        [(0.40, 0.0), (0.80, 0.0), (0.80, 0.28), (0.40, 0.28)],
        segs=fl_segs, loc_g=(16.0, -1.80, 0.0), color=C_IRON_DK,
    )
    p.paint(end_fl, "hot_steel", C_IRON_DK)

    # Two slim iron stays carrying the pipe from collar shoulders out to saddle clamp (clear swing below!)
    for side in (-1.0, 1.0):
        stay = gbeam(p, "hot_steel", (1.68, 0.34, side * 0.76), (8.65, 1.98, side * 0.44), 0.13, C_IRON)
        pc.paint_faces(p, stay, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f: (
            C_IRON_LT if ny > 0.5 else C_IRON))
        if not is_lod60:
            # Small dark iron gusset bracket at saddle end
            gbox_rot(p, "hot_steel", (0.46, 0.26, 0.22), loc_g=(8.65, 1.98, side * 0.44), color=C_IRON_DK)

    pc.finish_pump(p, (0.0, 0.0, 0.0), parent=root)
    max_t = 438 if is_lod60 else 2400
    pc.export_pump(root, name, max_tris=max_t, max_draws=1)


def build():
    _build_boom("flume_pump_boom", is_lod60=False)
    _build_boom("flume_pump_boom_lod60", is_lod60=True)


if __name__ == "__main__":
    build()
