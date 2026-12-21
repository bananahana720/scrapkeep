"""Powerhouse brick infill family: whole (8 x 8 x 0.6 m), loose (9 x 8 x 0.6 m), and 12 chunks.

- ph_brick_infill_whole.glb (park_large, 1 draw `brick`):
  Real 3D brick courses in running/English bond protruding 5 cm past a recessed mortar core
  on both faces. Several missing bricks reveal dark mortar pockets; damp brown flood tide
  line at y = 3.85 m darkening everything below it.
- ph_brick_infill_loose.glb (park_large, 1 draw `brick`):
  NO solid mortar core! Individual chamfered 3D bricks with wide see-through diagonal
  fault gaps (0.35..1.3 m wide) so light and moving turbine shadows shine straight through.
  Tilted/sagging loose bricks around the middle clearly telegraph a breakable 8 m/s wall.
- ph_brick_chunks.glb (chunk, 12 draws — one named node per chunk `BrickChunk_01..12`):
  Each chunk is 2 to 5 real chamfered bricks fused by jagged mortar bed joints, NOT cubes.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/ph_brick_infill.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _ph_common as ph  # noqa: E402
from _ph_common import Part, cbox, gbox, hn, mix3, mul3, tide_tint  # noqa: E402
import common  # noqa: E402

COURSE_H = 0.266
BRICK_H = 0.220
BRICK_GAP = 0.042
WALL_D = 0.60
MORTAR_D = 0.50  # recessed 5 cm behind brick faces on BOTH sides


def brick_color(seed_key, y, tide_strength=1.0, fresh=False):
    r1 = hn(seed_key, "c1")
    r2 = hn(seed_key, "c2")
    if fresh:
        base = mix3(ph.C_BRICK_FRESH, ph.C_BRICK_A, r1 * 0.65)
        if r2 > 0.88:
            base = mix3(base, ph.C_BRICK_CLINK, 0.35)
    else:
        base = mix3(ph.C_BRICK_A, ph.C_BRICK_B, r1)
        if r2 > 0.78:
            base = mix3(base, ph.C_BRICK_CLINK, 0.55)
    base = mul3(base, 0.90 + 0.16 * hn(seed_key, "v"))
    if tide_strength > 0.0:
        wob = (hn(seed_key, "w") - 0.5) * 0.14
        base = tide_tint(base, y, strength=tide_strength, wobble=wob)
    if y < 0.35:
        base = mul3(base, 0.82 + 0.18 * (y / 0.35))
    return base


def build_whole():
    ph.setup_slots()
    root = common.empty("BrickInfillWhole")
    p = Part("BrickInfillWholeMesh")
    W, H, D = 8.0, 8.0, WALL_D

    # Recessed solid mortar core (5 cm set back on front & back faces!)
    # Split vertically so vertex color picks up the 3.85 m flood tide line crisply.
    y0 = 0.0
    for band_lo, band_hi in ((0.0, 1.4), (1.4, 3.55), (3.55, 3.98), (3.98, 5.8), (5.8, H)):
        cy = 0.5 * (band_lo + band_hi)
        mc = tide_tint(ph.C_MORTAR, cy, strength=1.0)
        gbox(p, "brick", (W - 0.06, band_hi - band_lo, MORTAR_D), (0.0, cy, 0.0), mc)

    # Known missing brick coordinates (course, col) — real dark mortar pockets!
    missing = {
        (5, 3), (5, 4), (6, 3),
        (11, 10), (12, 10),
        (17, 6), (17, 7), (18, 6),
        (22, 1), (23, 2),
        (26, 11), (27, 11), (27, 12),
        (29, 4), (29, 5), (29, 8),
    }

    rows = int(H / COURSE_H)
    for r in range(rows):
        y = r * COURSE_H + BRICK_H * 0.5 + 0.02
        if y + BRICK_H * 0.5 > H:
            break
        # Header course every 6th row (authentic industrial powerhouse bond)
        is_header = (r % 6) == 3
        bw_nom = 0.28 if is_header else 0.54
        step = bw_nom + BRICK_GAP
        shift = (step * 0.5) if (r % 2 == 1 and not is_header) else 0.0
        x = -W * 0.5 - shift
        c_idx = 0
        while x < W * 0.5:
            x0 = max(-W * 0.5, x)
            x1 = min(W * 0.5, x + bw_nom)
            bw = x1 - x0
            if bw > 0.10:
                if (r, c_idx) not in missing:
                    cx = 0.5 * (x0 + x1)
                    # Subtle hand-laid protrusion/tilt jitter so sunlight catches brick edges!
                    dz_jit = (hn("wh", r, c_idx, "z") - 0.5) * 0.028
                    d_eff = D + dz_jit
                    rot_y = (hn("wh", r, c_idx, "ry") - 0.5) * 0.032
                    rot_x = (hn("wh", r, c_idx, "rx") - 0.5) * 0.022
                    col = brick_color(f"wh_{r}_{c_idx}", y, tide_strength=1.0)
                    # Chipped slightly shorter brick next to missing pockets
                    if (r, c_idx - 1) in missing or (r, c_idx + 1) in missing:
                        bw *= 0.90
                        d_eff *= 0.96
                    gbox(p, "brick", (bw, BRICK_H, d_eff), (cx, y, dz_jit * 0.4), col, rot=(rot_x, rot_y, 0.0))
                else:
                    # Leave a thin dark pocket shadow on mortar core so missing brick reads from 30 m
                    cx = 0.5 * (x0 + x1)
                    gbox(p, "brick", (bw * 0.92, BRICK_H * 0.92, MORTAR_D + 0.014), (cx, y, 0.0), mul3(ph.C_MORTAR, 0.42))
            x += step
            c_idx += 1

    ph.finish_part(p, parent=root)
    ph.check_and_export(root, "ph_brick_infill_whole", max_tris=16000, max_draws=3)


def _is_loose_gap(x, y, W, H):
    """Wide diagonal fracture slots and missing patches so light shines right through from 30 m."""
    # Keep outer 0.55 m jamb edges anchored so frame seats cleanly
    if abs(x) > W * 0.5 - 0.55:
        return hn("edge", round(x * 2), round(y * 3)) < 0.08
    if y < 0.28:
        return False
    # Three wide jagged see-through slots across the ball-impact zone (y = 1.4..6.4 m)
    d1 = abs((y - 2.4) - (x + 0.8) * 0.58)
    if d1 < 0.34 and -3.1 < x < 2.2:
        return True
    d2 = abs((y - 4.7) + (x - 0.6) * 0.50)
    if d2 < 0.32 and -2.4 < x < 3.4:
        return True
    # Central knock-out oval hole right at ball impact center (x=0, y=3.2) so turbine blades peek through!
    oval = ((x - 0.2) / 1.15) ** 2 + ((y - 3.35) / 0.82) ** 2
    if oval < 1.0:
        return True
    # Upper daylight slot near y = 6.2
    oval2 = ((x + 1.3) / 1.05) ** 2 + ((y - 5.95) / 0.58) ** 2
    if oval2 < 1.0:
        return True
    # Scattered single-brick daylight holes across middle face
    if 0.6 < y < H - 0.5 and abs(x) < W * 0.5 - 0.7:
        if hn("gap", round(x * 1.4), round(y * 3.0)) < 0.26:
            return True
    return False


def build_loose():
    ph.setup_slots()
    root = common.empty("BrickInfillLoose")
    p = Part("BrickInfillLooseMesh")
    W, H, D = 9.0, 8.0, WALL_D

    rows = int(H / COURSE_H)
    bw_nom = 0.58
    step = bw_nom + 0.075  # noticeably wider loose mortar-less joints!

    # First pass: collect candidate bricks per course so we can drop any floating mid-air islands.
    placed = {}
    for r in range(rows):
        y = r * COURSE_H + BRICK_H * 0.5 + 0.02
        if y + BRICK_H * 0.5 > H:
            break
        shift = (step * 0.5) if (r % 2 == 1) else 0.0
        x = -W * 0.5 - shift
        c_idx = 0
        while x < W * 0.5:
            x0 = max(-W * 0.5, x)
            x1 = min(W * 0.5, x + bw_nom)
            bw = x1 - x0
            cx = 0.5 * (x0 + x1)
            if bw > 0.14 and not _is_loose_gap(cx, y, W, H):
                placed[(r, c_idx)] = (x0, x1, cx, y, min(bw, 0.58))
            x += step
            c_idx += 1

    # Connected-support flood fill: seed from bottom course (r==0) and bricks touching either outer jamb.
    from collections import deque
    supported = set()
    q = deque()
    for key, (x0, x1, cx, y, bw) in placed.items():
        r, c_idx = key
        if r == 0 or x0 <= -W * 0.5 + 0.25 or x1 >= W * 0.5 - 0.25:
            supported.add(key)
            q.append(key)

    by_row = {}
    for key in placed:
        by_row.setdefault(key[0], []).append(key)

    while q:
        r, c_idx = q.popleft()
        x0, x1, _, _, _ = placed[(r, c_idx)]
        # Neighbors in same row (side contact / jamb arching) and rows +-1 (horizontal overlap)
        for nr in (r - 1, r, r + 1):
            for nk in by_row.get(nr, ()):
                if nk in supported:
                    continue
                nx0, nx1, _, _, _ = placed[nk]
                if nr == r:
                    if abs(nx0 - x1) < 0.14 or abs(x0 - nx1) < 0.14:
                        supported.add(nk)
                        q.append(nk)
                else:
                    if min(x1, nx1) - max(x0, nx0) > 0.08:
                        supported.add(nk)
                        q.append(nk)

    # Emit ONLY structurally supported bricks (ZERO floating mid-air bricks!)
    for (r, c_idx), (x0, x1, cx, y, bw_eff) in sorted(placed.items()):
        if (r, c_idx) not in supported:
            continue
        center_w = max(0.0, 1.0 - (cx / (W * 0.48)) ** 2) * max(0.0, 1.0 - ((y - 3.6) / 3.8) ** 2)
        bz = center_w * 0.14 + (hn("lo", r, c_idx, "z") - 0.5) * 0.07
        tilt_z = (hn("lo", r, c_idx, "rz") - 0.5) * (0.12 * center_w + 0.04)
        tilt_y = (hn("lo", r, c_idx, "ry") - 0.5) * (0.10 * center_w + 0.03)
        tilt_x = (hn("lo", r, c_idx, "rx") - 0.5) * (0.08 * center_w + 0.02)
        col = brick_color(f"lo_{r}_{c_idx}", y, tide_strength=1.0)
        cbox(p, "brick", (bw_eff, BRICK_H * 0.94, D * 0.84), (cx, y, bz), col, ch=0.022, rot=(tilt_x, tilt_y, tilt_z))

    ph.finish_part(p, parent=root)
    ph.check_and_export(root, "ph_brick_infill_loose", max_tris=16000, max_draws=3)


def build_chunks():
    """12 distinct brick-and-mortar lump chunks (2 to 5 real bricks each, NOT cubes!)."""
    ph.setup_slots()
    root = common.empty("BrickChunks")

    # Each pattern: list of (dx, dy, dz, sx, sy, sz, rot_z) bricks in local chunk metres
    # plus recessed mortar beds connecting them.
    bw, bh, bd = 0.24, 0.11, 0.12
    patterns = [
        # 2-brick L
        [(0, 0, 0, bw, bh, bd, 0.0), (0.13, 0.115, 0.01, bw * 0.85, bh, bd, 0.04)],
        # 2-brick staggered stack
        [(0, 0, 0, bw, bh, bd, 0.02), (0.08, 0.115, -0.01, bw * 0.72, bh, bd, -0.05)],
        # 3-brick corner step
        [(0, 0, 0, bw, bh, bd, 0.0), (0.26, 0, 0.0, bw * 0.65, bh, bd, 0.02), (0.10, 0.115, 0.01, bw * 0.9, bh, bd, -0.03)],
        # 3-brick jagged column
        [(0, 0, 0, bw, bh, bd, 0.0), (0.05, 0.115, 0.02, bw * 0.88, bh, bd, 0.04), (-0.04, 0.23, -0.01, bw * 0.62, bh, bd, -0.06)],
        # 3-brick header-stretcher T
        [(0, 0, 0, bw, bh, bd, 0.0), (0.12, 0.115, 0.08, bd, bh, bw * 0.8, 0.0), (-0.12, 0.115, 0.0, bw * 0.6, bh, bd, 0.03)],
        # 4-brick course slab
        [(-0.13, 0, 0, bw, bh, bd, 0.0), (0.13, 0, 0, bw * 0.9, bh, bd, 0.02),
         (-0.02, 0.115, 0, bw, bh, bd, -0.02), (0.22, 0.115, 0.01, bw * 0.58, bh, bd, 0.04)],
        # 4-brick stepped wedge
        [(0, 0, 0, bw, bh, bd, 0.0), (0.26, 0, 0, bw * 0.78, bh, bd, -0.03),
         (0.06, 0.115, 0.0, bw, bh, bd, 0.02), (0.12, 0.23, 0.01, bw * 0.55, bh, bd, -0.05)],
        # 4-brick thick double-wythe clump
        [(0, 0, -0.07, bw, bh, bd, 0.0), (0, 0, 0.07, bw * 0.75, bh, bd, 0.03),
         (0.09, 0.115, -0.07, bw * 0.85, bh, bd, -0.02), (0.04, 0.115, 0.07, bw * 0.9, bh, bd, 0.01)],
        # 5-brick heavy burst slab
        [(-0.14, 0, 0, bw, bh, bd, 0.0), (0.12, 0, 0, bw, bh, bd, 0.02),
         (-0.04, 0.115, 0.0, bw, bh, bd, -0.02), (0.20, 0.115, 0.01, bw * 0.7, bh, bd, 0.03),
         (-0.10, 0.23, 0.0, bw * 0.65, bh, bd, -0.04)],
        # 5-brick corner return
        [(0, 0, 0, bw, bh, bd, 0.0), (0.18, 0, 0.10, bd, bh, bw * 0.8, 0.0),
         (0.06, 0.115, 0.0, bw * 0.9, bh, bd, 0.02), (0.18, 0.115, 0.12, bd, bh, bw * 0.6, -0.03),
         (0.02, 0.23, 0.0, bw * 0.55, bh, bd, 0.05)],
        # 2-brick double-wythe stub
        [(0, 0, -0.07, bw, bh, bd, 0.03), (0.06, 0.02, 0.07, bw * 0.68, bh, bd, -0.06)],
        # 3-brick wide arch fragment
        [(-0.14, 0, 0, bw * 0.85, bh, bd, 0.05), (0.12, 0.01, 0, bw * 0.9, bh, bd, -0.04),
         (0.0, 0.115, 0.0, bw, bh, bd, 0.01)],
    ]

    for idx, bricks in enumerate(patterns):
        # Arrange neatly on a 4x3 grid so preview stills show every chunk clearly
        gx = (idx % 4 - 1.5) * 1.15
        gz = (idx // 4 - 1.0) * 1.15
        is_wet = idx % 2 == 0
        p = Part(f"BrickChunk_{idx + 1:02d}")
        for bi, (dx, dy, dz, sx, sy, sz, rz) in enumerate(bricks):
            col = brick_color(f"chk_{idx}_{bi}", 2.0 if is_wet else 5.5, tide_strength=1.0 if is_wet else 0.0)
            cbox(p, "brick", (sx, sy, sz), (dx, dy + sy * 0.5, dz), col, ch=0.012, rot=(0.0, 0.0, rz))
            # Jagged recessed mortar crust stuck to underside/side of every brick!
            mcol = tide_tint(ph.C_MORTAR, 2.0 if is_wet else 5.5, strength=1.0 if is_wet else 0.0)
            gbox(p, "brick", (sx * 0.82, 0.022, sz * 0.84), (dx + 0.015, dy + sy + 0.008, dz), mcol, rot=(0.0, 0.0, rz))
            if bi == 0:
                gbox(p, "brick", (sx * 0.72, 0.020, sz * 0.80), (dx - 0.01, dy + 0.01, dz), mcol, rot=(0.0, 0.0, rz))
        # Center node origin at (gx, 0, gz) so game can instantiate each chunk pivoted cleanly!
        bmesh_obj = ph.finish_part(p, origin_g=(0.0, 0.0, 0.0), parent=root)
        bmesh_obj.location = ph.g(gx, 0.0, gz)

    ph.check_and_export(root, "ph_brick_chunks", max_tris=6000, max_draws=23)


if __name__ == "__main__":
    build_whole()
    build_loose()
    build_chunks()
