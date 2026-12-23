"""Build mn_clock_hand.glb — The Mind's giant pierced brass clock hand (exact height_at() ramp).

Contract (mind-parts-list.md + mind_clock_hand.gd):
  - Length 22.6 m (from r=4.4 to r=27.0 along +X), 3.2 high at root, 0.06 at tip.
  - 2.3 wide on top (TOP_HALF=1.15), 5.5 wide at foot (half_at = TOP_HALF + height*0.5 for r>=9.5).
  - From r=4.4 to r=9.5 it is a bridge 0.5 thick so the ball rolls under it!
  - Pivot at clock's middle (0,0,0), points along +X.
  - Nodes: Blade, Root, Guide (5 brass/cream chevrons in mn_guide).
"""
import math
import sys
from pathlib import Path

import bmesh
import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import mind_parts_common as C

ROOT_R = 4.4
BRIDGE_R = 9.5
TIP_R = 27.0
ROOT_UP = 3.2
BRIDGE_THICK = 0.5
TIP_UP = 0.06
TOP_HALF = 1.15
FLANK = 0.5
RISE = 1.25
STEPS = 16


def height_at(r):
    if r < ROOT_R or r > TIP_R:
        return 0.0
    return TIP_UP + (ROOT_UP - TIP_UP) * math.pow((TIP_R - max(r, BRIDGE_R)) / (TIP_R - BRIDGE_R), RISE)


def half_at(r):
    return TOP_HALF + (height_at(r) * FLANK if r >= BRIDGE_R else 0.0)


def build_hand():
    C.clear_scene()
    bm = bmesh.new()
    # Bridge section (r=4.4 .. 9.5, exact 0.5 m thick so the ball clears beneath!)
    b_top_0 = ROOT_UP
    C.add_box(bm, ((ROOT_R + BRIDGE_R) * 0.5, 0, b_top_0 - BRIDGE_THICK * 0.5),
              (BRIDGE_R - ROOT_R, TOP_HALF * 2.0, BRIDGE_THICK), bevel=0.04, mat_idx=0)
    # Ornate pierced side guard rails & worn yellow-brass top shoulder trim along bridge edges
    for sgn in (-1.0, 1.0):
        for rx in (5.3, 6.9, 8.5):
            C.add_box(bm, (rx, sgn * (TOP_HALF + 0.08), b_top_0 - 0.14), (0.95, 0.14, 0.24), bevel=0.02, mat_idx=0)
            C.add_rivet_row(bm, (rx - 0.32, sgn * (TOP_HALF + 0.16), b_top_0 - 0.14),
                            (rx + 0.32, sgn * (TOP_HALF + 0.16), b_top_0 - 0.14), (0, sgn, 0), 3,
                            radius=0.032, height=0.024, mat_idx=1)
        C.add_box(bm, ((ROOT_R + BRIDGE_R) * 0.5, sgn * (TOP_HALF - 0.08), b_top_0 + 0.005),
                  (BRIDGE_R - ROOT_R - 0.1, 0.14, 0.03), mat_idx=1)

    # Sloped solid dark blued-iron girder body (r=9.5 .. 27.0 matching height_at & half_at within < 1 cm!)
    rings = []
    for i in range(STEPS + 1):
        r = BRIDGE_R + (TIP_R - BRIDGE_R) * (i / STEPS)
        h = height_at(r)
        hw = half_at(r)
        rings.append((
            bm.verts.new((r, -hw, 0.0)),
            bm.verts.new((r, -TOP_HALF, h)),
            bm.verts.new((r,  TOP_HALF, h)),
            bm.verts.new((r,  hw, 0.0)),
        ))
    for i in range(STEPS):
        a = rings[i]
        b = rings[i + 1]
        for k in range(4):
            kn = (k + 1) % 4
            f = bm.faces.new((a[k], b[k], b[kn], a[kn]))
            f.material_index = 0
    for cap in ((rings[0][3], rings[0][2], rings[0][1], rings[0][0]),
                (rings[-1][0], rings[-1][1], rings[-1][2], rings[-1][3])):
        f = bm.faces.new(cap)
        f.material_index = 0

    # Girder flange ribs, gussets, rivet rows & worn yellow brass edge strips along both sloped flanks!
    for i in range(STEPS):
        r0 = BRIDGE_R + (TIP_R - BRIDGE_R) * (i / STEPS)
        r1 = BRIDGE_R + (TIP_R - BRIDGE_R) * ((i + 1) / STEPS)
        rm = 0.5 * (r0 + r1)
        h0, h1 = height_at(r0), height_at(r1)
        hm = height_at(rm)
        w0, w1 = half_at(r0), half_at(r1)
        seg_len = math.hypot(r1 - r0, h1 - h0)
        pitch = math.atan2(h0 - h1, r1 - r0)
        for sgn in (-1.0, 1.0):
            # Worn yellow brass top-shoulder strip matching the dial hands' brass trim
            C.add_box(bm, (rm, sgn * (TOP_HALF - 0.07), hm + 0.012),
                      (seg_len + 0.02, 0.14, 0.03), rot_euler=(0, pitch, 0), mat_idx=1)
            # Lower foot brass wear strip on outer flank edge
            if i < STEPS - 1:
                hwm = 0.5 * (w0 + w1)
                yaw = math.atan2(sgn * (w1 - w0), r1 - r0)
                C.add_box(bm, (rm, sgn * (hwm + 0.01), 0.06), (seg_len + 0.02, 0.06, 0.11),
                          rot_euler=(0, 0, yaw), mat_idx=1)
    # Transverse riveted stiffener ribs and bolt bosses along both flanks
    for rx in (11.2, 13.5, 16.0, 18.8, 21.8, 24.5):
        rh = height_at(rx)
        rw = half_at(rx)
        if rh > 0.24:
            for sgn in (-1.0, 1.0):
                # Sloped vertical flange rib lying right on the 45° girder web
                dy = rw - TOP_HALF
                rib_len = math.hypot(dy, rh)
                tilt = math.atan2(sgn * dy, rh)
                C.add_box(bm, (rx, sgn * (TOP_HALF + dy * 0.5 + 0.03), rh * 0.5),
                          (0.24, 0.12, rib_len * 0.92), bevel=0.015, rot_euler=(-tilt, 0, 0), mat_idx=0)
                if rh > 0.48:
                    # Rivet row seated solidly inside the rib web + brass boss pin embedded in sloped flank!
                    y_bot = TOP_HALF + (rh - 0.18) * FLANK + 0.02
                    y_top = TOP_HALF + 0.14 * FLANK + 0.02
                    C.add_rivet_row(bm, (rx, sgn * y_bot, 0.18),
                                    (rx, sgn * y_top, rh - 0.14),
                                    (0, sgn * 0.89, 0.45), 4 if rh > 1.2 else 2,
                                    radius=0.042, height=0.075, mat_idx=1)
                    b_r = rx + 0.9
                    b_h = height_at(b_r)
                    b_z = b_h * 0.34
                    b_y = TOP_HALF + (b_h - b_z) * FLANK
                    C.add_cyl(bm, (b_r, sgn * (b_y - 0.04), b_z), 0.14, 0.12, 0.24, 8,
                              rot_euler=(math.pi * 0.5, 0, 0), mat_idx=1)
    blade_obj = C.make_obj("Blade", bm)
    blade_obj.data.materials.append(C.mat("mn_iron"))
    blade_obj.data.materials.append(C.mat("mn_brass"))

    # Root collar & pivot flange near r=4.4..6.0 (bridge underside stays clear!)
    bm_r = bmesh.new()
    C.add_cyl(bm_r, (4.85, 0, ROOT_UP - 0.28), 0.92, 0.92, 0.52, 16)
    C.add_box(bm_r, (5.2, 0, ROOT_UP - 0.12), (1.8, 2.55, 0.32), bevel=0.04)
    C.make_obj("Root", bm_r, "mn_iron")

    # 5 flush brass/cream Guide chevrons pointing toward the clock (-X) along the ramp
    bm_g = bmesh.new()
    for k in range(5):
        rc = 24.0 - k * 3.1
        hc0 = height_at(rc - 1.1) + 0.025
        hc1 = height_at(rc + 0.5) + 0.025
        for sgn in (-1.0, 1.0):
            pts = [
                (rc - 1.1, 0.0, hc0),
                (rc + 0.5, sgn * 0.92, hc1),
                (rc + 0.9, sgn * 0.92, height_at(rc + 0.9) + 0.025),
                (rc - 0.7, 0.0, height_at(rc - 0.7) + 0.025),
            ]
            top = [bm_g.verts.new((x, y, z + 0.025)) for x, y, z in pts]
            bot = [bm_g.verts.new((x, y, z - 0.005)) for x, y, z in pts]
            bm_g.faces.new(top if sgn > 0 else list(reversed(top)))
            bm_g.faces.new(list(reversed(bot)) if sgn > 0 else bot)
            for i in range(4):
                j = (i + 1) % 4
                bm_g.faces.new((bot[i], bot[j], top[j], top[i]))
    C.make_obj("Guide", bm_g, "mn_guide")

    C.export_glb("mn_clock_hand.glb", export_anims=False)


def main():
    build_hand()


if __name__ == "__main__":
    main()
