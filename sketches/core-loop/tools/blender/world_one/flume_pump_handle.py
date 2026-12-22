"""Flume Warden Pump — Piece 2b: flume_pump_handle.glb.

Exact measurements (Godot Y-up, centre pivot at (0, 0, 0)):
  - One thick yellow oval ring: 4.72 x 4.72 x 0.81 overall, clear opening Ø3.10.
    Major radius = 1.955 m, minor radius = 0.405 m -> outer = 4.72 m, inner = 3.10 m, depth = 0.81 m.
  - Lies in XY plane, face +Z. Turns about Y with the arm.
  - Thick golden safety-yellow enamel, worn clean to bare metal & brass where hands and hooks held it.
  - THE ONLY yellow thing on the machine. Readable from 40 m over the top of the player's ball.

Single draw call (hot_steel).
Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/flume_pump_handle.py
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_pump_common as pc  # noqa: E402
from _flume_pump_common import (  # noqa: E402
    Part, g, gbox_rot, hex_bolt, hn, mix3, smoothstep, wrap_deg_dist,
)
import common  # noqa: E402

MAJOR_R = 1.955   # (4.72 + 3.10) / 4
MINOR_R = 0.405   # (4.72 - 3.10) / 4 -> depth = 0.810 exact!


def _enamel_color(gx, gy, gz, nx, ny, nz):
    # Smooth vertex-interpolated golden enamel worn to bare steel along hand/hook zones (NO pixel blocks!)
    deg = (math.degrees(math.atan2(gy, gx)) + 360.0) % 360.0
    n = math.sin(gx * 2.8 + gz * 3.1) * math.cos(gy * 2.4 - gx * 1.9) * 0.12
    n2 = math.sin(gx * 5.2 - gy * 4.7) * math.cos(gz * 6.0 + gx * 2.1) * 0.08

    rad = math.hypot(gx, gy)
    inner_face = smoothstep(MAJOR_R + 0.12, MAJOR_R - 0.32, rad)

    c = pc.C_HANDLE_YELLOW
    if abs(gz) > 0.28:
        c = mix3(pc.C_HANDLE_YELLOW, pc.C_HANDLE_YELLOW_DK, 0.18 * smoothstep(0.28, 0.40, abs(gz)))

    wear_bot = (1.0 - smoothstep(16.0, 54.0, wrap_deg_dist(deg, 270.0))) * (0.45 + 0.55 * inner_face)
    wear_l = (1.0 - smoothstep(10.0, 30.0, wrap_deg_dist(deg, 180.0))) * inner_face * 0.72
    wear_r = (1.0 - smoothstep(10.0, 30.0, wrap_deg_dist(deg, 0.0))) * inner_face * 0.72
    wear_top = (1.0 - smoothstep(8.0, 24.0, wrap_deg_dist(deg, 90.0))) * 0.70

    wear = max(wear_bot, wear_l, wear_r) + n + n2
    # Smooth feathered primer -> bare steel transition (zero hard stair-step blocks!)
    t_primer = smoothstep(0.42, 0.50, wear)
    t_steel = smoothstep(0.50, 0.62, wear)
    c = mix3(c, pc.C_HANDLE_PRIMER, t_primer)
    c = mix3(c, mix3(pc.C_HANDLE_STEEL, pc.C_BRASS_HOT, 0.18 * wear_bot), t_steel)

    if wear_top > 0.18:
        c = mix3(c, pc.C_OIL, 0.55 * wear_top)
    return c


def _add_handle_ring(p, segs_maj=56, segs_min=20):
    # Smooth sculpted oval-grip torus lying in XY plane (face +Z), exact 4.72 x 4.72 x 0.81!
    rings = []
    for i in range(segs_maj):
        a = math.tau * i / segs_maj
        ca, sa = math.cos(a), math.sin(a)
        deg = (math.degrees(a) + 360.0) % 360.0
        rib = 0.0
        for q in (0.0, 180.0, 270.0):
            dq = wrap_deg_dist(deg, q)
            if dq < 5.5:
                rib = 0.015 * math.cos(dq / 5.5 * math.pi * 0.5)
        ring = []
        for j in range(segs_min):
            b = math.tau * j / segs_min
            cb, sb = math.cos(b), math.sin(b)
            shape = 1.0 + 0.04 * (abs(cb) * abs(sb))
            rr = MAJOR_R + (MINOR_R * 0.962 + rib) * cb * shape
            zz = (MINOR_R * 0.962 + rib) * sb * shape
            ring.append(p.bm.verts.new(Vector(g(rr * ca, rr * sa, zz))))
        rings.append(ring)

    faces = []
    for i in range(segs_maj):
        r0 = rings[i]
        r1 = rings[(i + 1) % segs_maj]
        for j in range(segs_min):
            j2 = (j + 1) % segs_min
            faces.append(p.bm.faces.new((r0[j], r1[j], r1[j2], r0[j2])))

    pc.paint_verts(p, faces, "hot_steel", _enamel_color, smooth=True)

    # Forged top mounting clamp saddle (around 90 deg, compact inside overall 4.72 m envelope!)
    sad = gbox_rot(p, "hot_steel", (0.76, 0.44, 0.805), (0.0, 1.98, 0.0), (0, 0, 0), pc.C_PUMP_IRON_DK)
    pc.paint_faces(p, sad, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f:
                   mix3(pc.C_PUMP_IRON_DK, pc.C_OIL, 0.28))
    for sx in (-0.26, 0.26):
        hex_bolt(p, "hot_steel", (sx, 2.02, 0.39), (0, 0, 1), r=0.055, h=0.04, color=pc.C_IRON_WORN)
        hex_bolt(p, "hot_steel", (sx, 2.02, -0.39), (0, 0, -1), r=0.055, h=0.04, color=pc.C_IRON_WORN)

    # Rounded iron grip-collar sleeves hugging the bottom grab arc seamlessly (no boxy tabs!)
    for deg in (228.0, 312.0):
        a = math.radians(deg)
        ca, sa = math.cos(a), math.sin(a)
        n_s = 16
        ring_lo, ring_hi = [], []
        for j in range(n_s):
            b = math.tau * j / n_s
            cb, sb = math.cos(b), math.sin(b)
            rr = MAJOR_R + (MINOR_R * 0.995) * cb
            zz = (MINOR_R * 0.995) * sb
            ta = math.radians(deg - 2.2)
            tb = math.radians(deg + 2.2)
            ring_lo.append(p.bm.verts.new(Vector(g(rr * math.cos(ta), rr * math.sin(ta), zz))))
            ring_hi.append(p.bm.verts.new(Vector(g(rr * math.cos(tb), rr * math.sin(tb), zz))))
        bfaces = []
        for j in range(n_s):
            j2 = (j + 1) % n_s
            bfaces.append(p.bm.faces.new((ring_lo[j], ring_hi[j], ring_hi[j2], ring_lo[j2])))
        bfaces.append(p.bm.faces.new(list(reversed(ring_lo))))
        bfaces.append(p.bm.faces.new(ring_hi))
        pc.paint_verts(p, bfaces, "hot_steel", lambda gx, gy, gz, nx, ny, nz:
                       mix3(pc.C_PUMP_IRON_DK, pc.C_HANDLE_PRIMER, 0.35), smooth=True)


def build():
    pc.setup_pump_slots()
    root = common.empty("flume_pump_handle")
    p = Part("Handle")
    _add_handle_ring(p)
    pc.finish_pump(p, (0.0, 0.0, 0.0), parent=root)
    pc.export_pump(root, "flume_pump_handle", max_tris=8000, max_draws=2)


if __name__ == "__main__":
    build()
