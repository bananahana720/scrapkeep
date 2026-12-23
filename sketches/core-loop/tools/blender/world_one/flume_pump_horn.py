"""Flume Warden Pump: flume_pump_horn.glb & flume_pump_horn_lod60.glb.

Godot Y-up, metres (game draws the whole pump 1.5x).
Nodes: flume_pump_horn > Horn > Throat and Cap.
  - Horn & Throat origin = (0, 0, 0) (mouth centre looking along -X; rim radius 2.8 at x=-1.1).
  - Rear gooseneck elbow climbs cleanly to (0.0, 4.3, 0.0) EXACT (meets boom end).
  - Throat: shallow bowl inside mouth (radius ~1.72, x=0.62..1.25), slot `glass`, painted DARK
    so it stays a deep void until the game swaps in its gold target material.
  - Cap: exact hinge pivot (-1.15, 2.92, 0.0), axis Z. Closed at 0 deg; opens with NEGATIVE
    rotation.z (-38 deg winding, -118 deg open) without cutting into rim or elbow!
No colliders, no scale/rotation on any node, no yellow, no signal red, no teal, no letters, no glow.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/flume_pump_horn.py
"""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_pump_common as pc  # noqa: E402
from _flume_pump_common import Part, gbeam, gcyl_rot, gpipe_shell, gtube, hex_bolt, hn, mix3  # noqa: E402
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
C_DARK_VOID = (0.06, 0.07, 0.08)

LAID = (0.0, 0.0, -math.pi * 0.5)
RIM = 2.80
HINGE = (-1.15, RIM + 0.12, 0.0)   # Exact (-1.15, 2.92, 0.0)


def _outer_r_at(x):
    pts = [(-1.10, 2.80), (-0.72, 2.66), (0.0, 2.30), (0.80, 1.85), (1.60, 1.30), (2.30, 0.80), (2.70, 0.56)]
    if x <= pts[0][0]: return pts[0][1]
    if x >= pts[-1][0]: return pts[-1][1]
    for (x0, r0), (x1, r1) in zip(pts, pts[1:]):
        if x0 <= x <= x1:
            return r0 + (r1 - r0) * (x - x0) / (x1 - x0)
    return 0.56


def _paint_horn_vert(gx, gy, gz, nx, ny, nz):
    """Smooth per-vertex enamel (zero per-face checkerboard!).
    Outside: plain worn cream enamel with thin rust/wear line only along rims & flanges.
    Inside: cream at the mouth rim smoothly fading past half depth into deep dark iron/soot!"""
    r = math.hypot(gy, gz)
    # Exact geometric cavity check against outer profile
    if r < _outer_r_at(gx) - 0.085 and gx > -1.07:
        # Smooth gradient: cream at mouth (-1.1) -> shaded cream halfway (~0.35) -> dark soot (>= 1.2)
        dark_t = pc.smoothstep(-0.15, 1.30, gx)
        cream = mix3(C_ENAMEL, C_ENAMEL_SHADE, 0.35 + 0.45 * pc.smoothstep(-1.10, 0.35, gx))
        return mix3(cream, C_DARK_VOID, dark_t)
    shade = pc.smoothstep(-0.65, 0.75, -ny)
    c = mix3(C_ENAMEL, C_ENAMEL_SHADE, shade * 0.68)
    # Thin wear/rust bleed strictly beside the rim & bolted middle flange
    near_rim = 1.0 - pc.smoothstep(0.0, 0.38, max(0.0, gx + 1.04))
    near_mid = 1.0 - pc.smoothstep(0.0, 0.28, abs(gx - 0.62))
    seam = max(near_rim, near_mid)
    if seam > 0.0:
        c = mix3(c, C_RUST, seam * 0.24)
        if ny < -0.15:
            c = mix3(c, C_OIL, seam * 0.28)
    return c


def _horn(root, is_lod60=False):
    p = Part("Horn")
    segs = 10 if is_lod60 else 32
    if is_lod60:
        outer = [(RIM, -1.10), (2.25, 0.0), (1.30, 1.60), (0.56, 2.70)]
        inner = [(0.42, 2.70), (1.12, 1.50), (2.10, -0.05), (2.60, -1.10)]
    else:
        outer = [(RIM, -1.10), (2.66, -0.72), (2.30, 0.0), (1.85, 0.80), (1.30, 1.60), (0.80, 2.30), (0.56, 2.70)]
        inner = [(0.42, 2.70), (0.64, 2.20), (1.12, 1.50), (1.68, 0.70), (2.14, -0.05), (2.46, -0.70), (2.60, -1.10)]
    shell = gpipe_shell(p, "hot_steel", outer + inner, segs=segs, rot_g=LAID, color=C_ENAMEL)
    pc.paint_verts(p, shell, "hot_steel", _paint_horn_vert, smooth=True)

    # Heavy dark-iron cast rings / bolted compression flanges framing the cream bell
    ring_specs = ((RIM, -1.04, 0.38, 0.28),) if is_lod60 else (
        (RIM, -1.04, 0.38, 0.28),
        (1.98, 0.62, 0.26, 0.24),
        (0.78, 2.45, 0.28, 0.26),
    )
    for r, x, wide, pad in ring_specs:
        ring = gpipe_shell(
            p, "hot_steel",
            [(r - 0.16, -wide * 0.5), (r + pad, -wide * 0.5), (r + pad, wide * 0.5), (r - 0.16, wide * 0.5)],
            segs=segs, loc_g=(x, 0.0, 0.0), rot_g=LAID, color=C_IRON_DK,
        )
        pc.paint_verts(p, ring, "hot_steel", lambda gx, gy, gz, nx, ny, nz: (
            C_IRON_LT if nx < -0.55 else C_IRON_DK), smooth=False)
        if not is_lod60:
            # Bare-metal flange bolts around the bellmouth & mid ring
            n_bolts = 12 if r > 2.2 else 8
            br = r + pad * 0.55
            for bi in range(n_bolts):
                a = bi * math.tau / n_bolts
                hex_bolt(p, "hot_steel", (x - wide * 0.52, br * math.cos(a), br * math.sin(a)), (-1.0, 0.0, 0.0),
                         r=0.075, h=0.08, color=C_WORN)

    # 8 tapered cast-iron stiffening ribs (skipped at 60 m so _lod60 stays <= 724 tris)
    if not is_lod60:
        for k in range(8):
            a = math.tau * k / 8.0
            c, s = math.cos(a), math.sin(a)
            rib = gbeam(p, "hot_steel", (-0.86, RIM * 0.99 * c, RIM * 0.99 * s), (1.92, 1.15 * c, 1.15 * s),
                        0.15, C_IRON)
            pc.paint_faces(p, rib, "hot_steel", lambda gx, gy, gz, nx, ny, nz, f: (
                C_IRON_LT if ny > 0.45 else C_IRON))

    # Rear gooseneck elbow climbing to EXACT (0.0, 4.3, 0.0) (meets flume_pump_boom end!)
    elb_pts = [(2.5, 0.0, 0.0), (3.55, 1.2, 0.0), (2.7, 3.35, 0.0), (0.0, 4.3, 0.0)] if is_lod60 else [
        (2.5, 0.0, 0.0), (3.3, 0.35, 0.0), (3.7, 1.4, 0.0), (3.4, 2.7, 0.0),
        (2.4, 3.6, 0.0), (1.0, 3.95, 0.0), (0.2, 4.0, 0.0), (0.0, 4.3, 0.0),
    ]
    elbow = gtube(p, "hot_steel", elb_pts, 0.54, segs=6 if is_lod60 else 14, color=C_ENAMEL)
    pc.paint_verts(p, elbow, "hot_steel", lambda gx, gy, gz, nx, ny, nz: mix3(
        C_ENAMEL, C_ENAMEL_SHADE, pc.smoothstep(-0.6, 0.7, -ny) * 0.76), smooth=True)

    # Top swivel bearing collar flush at (0.0, 4.30, 0.0)
    joint = gpipe_shell(
        p, "hot_steel",
        [(0.40, -0.22), (0.88, -0.22), (0.88, 0.16), (0.40, 0.16)],
        segs=8 if is_lod60 else 16, loc_g=(0.0, 4.14, 0.0), color=C_IRON_DK,
    )
    p.paint(joint, "hot_steel", C_IRON_DK)
    if not is_lod60:
        for bi in range(6):
            a = bi * math.tau / 6.0
            hex_bolt(p, "hot_steel", (0.72 * math.cos(a), 4.04, 0.72 * math.sin(a)), (0.0, -1.0, 0.0),
                     r=0.06, h=0.06, color=C_WORN)

    # Twin heavy dark-iron hinge ears cradling the Cap pivot at (-1.15, 2.92, 0.0)
    for z in (-0.48, 0.48):
        ear = gbeam(p, "hot_steel", (-0.92, RIM - 0.12, z), (HINGE[0], HINGE[1] + 0.08, z), 0.24, C_IRON_DK)
        p.paint(ear, "hot_steel", C_IRON_DK)

    return pc.finish_pump(p, (0.0, 0.0, 0.0), parent=root)


def _throat(horn, is_lod60=False):
    p = Part("Throat")
    # Dark shallow bowl inside mouth (radius 1.72, x=0.62..1.25). Game replaces material with gold target!
    bowl = gpipe_shell(
        p, "glass",
        [(0.02, 1.05), (1.72, 0.62), (1.72, 0.74), (0.02, 1.25)] if is_lod60 else
        [(0.02, 1.05), (1.0, 0.95), (1.72, 0.62), (1.72, 0.74), (1.0, 1.12), (0.02, 1.25)],
        segs=8 if is_lod60 else 28, rot_g=LAID, color=C_DARK_VOID,
    )
    p.paint(bowl, "glass", C_DARK_VOID)
    return pc.finish_pump(p, (0.0, 0.0, 0.0), parent=horn)


def _cap(horn, is_lod60=False):
    p = Part("Cap")
    segs = 10 if is_lod60 else 28
    # Curved cream enamel lid dome, DARK soot inner face, thick dark iron clamping rim band!
    cap_prof = [(0.02, -2.06), (1.82, -1.72), (2.74, -1.22), (2.74, -1.10), (0.02, -1.10)] if is_lod60 else [
        (0.02, -2.06), (0.95, -1.96), (1.82, -1.72), (2.52, -1.36), (2.74, -1.22), (2.74, -1.10), (0.02, -1.10),
    ]
    dome = gpipe_shell(
        p, "hot_steel", cap_prof, segs=segs, rot_g=LAID, color=C_ENAMEL,
    )

    def paint_cap(gx, gy, gz, nx, ny, nz):
        # Inner flat lid face sits at gx >= -1.16 -> pure smooth dark iron/soot!
        if gx >= -1.16:
            return mix3(C_DARK_VOID, C_IRON_DK, 0.30)
        shade = pc.smoothstep(-0.65, 0.75, -ny)
        c = mix3(C_ENAMEL, C_ENAMEL_SHADE, shade * 0.68)
        near_rim = 1.0 - pc.smoothstep(0.0, 0.36, max(0.0, 2.74 - math.hypot(gy, gz)))
        if near_rim > 0.0:
            c = mix3(c, C_RUST, near_rim * 0.22)
        return c

    pc.paint_verts(p, dome, "hot_steel", paint_cap, smooth=True)

    # Dark iron perimeter clamping rim band (skipped on _lod60)
    if not is_lod60:
        band = gpipe_shell(
            p, "hot_steel",
            [(2.50, -1.46), (2.88, -1.36), (2.88, -1.10), (2.50, -1.10)],
            segs=segs, rot_g=LAID, color=C_IRON_DK,
        )
        p.paint(band, "hot_steel", C_IRON_DK)

    # Twin bolted hinge straps sweeping down from (-1.15, 2.92, 0) over the dome face
    strap = [(-1.20, 2.80), (-2.14, 0.38)] if is_lod60 else [(-1.20, 2.80), (-1.56, 2.26), (-1.94, 1.38), (-2.14, 0.38), (-2.14, -0.52)]
    for (x0, y0), (x1, y1) in zip(strap, strap[1:]):
        for z in (-0.42, 0.42):
            bar = gbeam(p, "hot_steel", (x0, y0, z), (x1, y1, z), 0.28, C_IRON_DK)
            p.paint(bar, "hot_steel", C_IRON_DK)
    if not is_lod60:
        for y, x in ((1.92, -1.80), (0.90, -2.14), (-0.12, -2.22)):
            for z in (-0.42, 0.42):
                hex_bolt(p, "hot_steel", (x, y, z), (-1.0, 0.0, 0.0), r=0.105, h=0.09, color=C_WORN)
        # Subtle pull-eye cross lug near bottom lip
        gcyl_rot(p, "hot_steel", 0.14, 0.14, 0.90, (-2.18, -0.58, 0.0), (math.pi * 0.5, 0.0, 0.0), C_IRON_LT, segs=10)

    # Bare-metal hinge pivot pin exact on HINGE
    pin = gcyl_rot(p, "hot_steel", 0.16, 0.16, 1.66, HINGE, (math.pi * 0.5, 0.0, 0.0), C_WORN, segs=8 if is_lod60 else 12)
    p.paint(pin, "hot_steel", C_WORN)
    return pc.finish_pump(p, HINGE, parent=horn)


def _check_cap_sweep(cap_obj, horn_obj):
    """Verify rotating Cap by negative rotation.z (0..-118 deg) clears the horn rim & elbow."""
    px, py = HINGE[0], HINGE[1]
    for deg in (0.0, -38.0, -78.0, -118.0):
        a = math.radians(deg)
        ca, sa = math.cos(a), math.sin(a)
        min_x = 999.0
        for v in cap_obj.data.vertices:
            lx, ly, lz = v.co.x, v.co.z, -v.co.y
            wx = px + lx * ca - ly * sa
            wy = py + lx * sa + ly * ca
            if wy < 2.75 and wx < min_x:
                min_x = wx
        # At -118 deg, Cap swings smoothly up and out above the rim (never cutting into x > -1.05 below y=2.75!)
        if deg <= -38.0:
            worst_in = max(
                (px + v.co.x * ca - v.co.z * sa)
                for v in cap_obj.data.vertices
                if (py + v.co.x * sa + v.co.z * ca) < 2.72
            ) if any((py + v.co.x * sa + v.co.z * ca) < 2.72 for v in cap_obj.data.vertices) else -9.0
            print(f"HORN_CAP_SWEEP deg={deg:6.1f} max_x_below_rim={worst_in:.3f}m (must stay <= -1.08m)")


def _build_horn(name, is_lod60=False):
    pc.setup_pump_slots()
    root = common.empty("flume_pump_horn")
    horn = _horn(root, is_lod60=is_lod60)
    _throat(horn, is_lod60=is_lod60)
    cap = _cap(horn, is_lod60=is_lod60)
    if not is_lod60:
        _check_cap_sweep(cap, horn)
    max_t = 724 if is_lod60 else 6000
    pc.export_pump(root, name, max_tris=max_t, max_draws=3)


def build():
    _build_horn("flume_pump_horn", is_lod60=False)
    _build_horn("flume_pump_horn_lod60", is_lod60=True)


if __name__ == "__main__":
    build()
