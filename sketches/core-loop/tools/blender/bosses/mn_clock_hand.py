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
              (BRIDGE_R - ROOT_R, TOP_HALF * 2.0, BRIDGE_THICK), bevel=0.04)
    # Ornate pierced side guard rails along bridge edges (leaving top smooth and solid)
    for sgn in (-1.0, 1.0):
        for rx in (5.3, 6.9, 8.5):
            C.add_box(bm, (rx, sgn * (TOP_HALF + 0.08), b_top_0 - 0.14), (0.95, 0.14, 0.24), bevel=0.02)

    # Sloped solid body (r=9.5 .. 27.0 matching height_at & half_at within < 1 cm!)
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
            bm.faces.new((a[k], b[k], b[kn], a[kn]))
    bm.faces.new((rings[0][3], rings[0][2], rings[0][1], rings[0][0]))
    bm.faces.new((rings[-1][0], rings[-1][1], rings[-1][2], rings[-1][3]))
    # Pierced side ornament bosses along flanks (<= 0.3 hole rule honored — no holes on top!)
    for rx in (12.0, 15.5, 19.0, 22.5):
        rh = height_at(rx)
        rw = half_at(rx)
        if rh > 0.35:
            for sgn in (-1.0, 1.0):
                C.add_cyl(bm, (rx, sgn * (rw - 0.28), rh * 0.36), 0.18, 0.16, 0.28, 8, rot_euler=(math.pi * 0.5, 0, 0))
    C.make_obj("Blade", bm, "mn_brass")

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
