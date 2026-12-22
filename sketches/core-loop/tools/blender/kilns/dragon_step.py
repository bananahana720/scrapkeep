"""World 4 Kilns #1: dragon_step.glb (+ _lod1, _lod2)

One step of the great climbing kiln (inside 18 m wide x 9 m high x 12 m long, <= 5,000 tris):
  - Level inside rolling floor (y = 0.0, smooth fired brick/ash, zero kerb > 10 cm)
  - Foundation skirts reach y = -5.0 m below floor so uphill stacked steps sit solidly on slope
  - Left side (-X): closed brick flank with deep dark arched stoking door & voussoir ring
  - Right side (+X): open 4 m wide arched windows between stout brick piers so you see the
    glowing ball from outside!
  - Vaulted barrel brick roof with rows of small circular stoke holes (`ember_hole`) framed
    in raised clay collars, iron tie-bands across ribs, glazed-brick flaking accents, timber eaves
  - Origin at bottom center of floor (0, 0, 0); +Z is uphill ball travel.

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b -P dragon_step.py -- [--out <glb_dir>] [--render <img_dir>]
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import _kilns_common as kc  # noqa: E402

IN_HW = 9.0    # 18 m clear inside width!
WALL_T = 1.6   # heavy masonry wall thickness
OUT_HW = IN_HW + WALL_T  # 10.6 m
HALF_L = 6.0   # 12 m length along Z
SPRING_Y = 4.6
CROWN_Y = 9.0  # 9 m clear inside height!
SKIRT_Y = -5.0 # skirts reach 5 m below floor!


def _vault_pt(ang):
    """Smooth elliptical barrel vault profile spanning x in [-IN_HW..+IN_HW], y from SPRING_Y to CROWN_Y."""
    return (math.cos(ang) * IN_HW, SPRING_Y + math.sin(ang) * (CROWN_Y - SPRING_Y))


def build(out_dir=None, render_dir=None):
    kc.reset()
    root = kc.make_root("dragon_step")
    b = kc.Builder("dragon_step_body", (0.0, 0.0, 0.0))
    soot_pts = []

    # 1. Level smooth rolling floor slab (y top strictly = 0.0 m!) + deep -5.0 m skirts!
    b.box("fired_brick", (OUT_HW * 2.0, 0.65, HALF_L * 2.0), (0.0, -0.325, 0.0))
    # Subtle worn ash center lane flush at y=0.002 (no kerb!)
    b.box("ash", (9.2, 0.02, HALF_L * 2.0), (0.0, -0.006, 0.0))
    # Deep masonry skirts reaching y = -5.0 m along flanks + stepped ends
    for sx in (-1.0, 1.0):
        b.box("fired_brick", (WALL_T, abs(SKIRT_Y), HALF_L * 2.0), (sx * (IN_HW + WALL_T * 0.5), SKIRT_Y * 0.5, 0.0))
    for sz in (-1.0, 1.0):
        b.box("fired_brick", (OUT_HW * 2.0, abs(SKIRT_Y), 1.4), (0.0, SKIRT_Y * 0.5, sz * (HALF_L - 0.7)))

    # 2. Left (-X) CLOSED masonry flank with deep dark arched stoking door (centered at z=0)!
    lx = -(IN_HW + WALL_T * 0.5)
    for sz in (-1.0, 1.0):
        b.box("fired_brick", (WALL_T, SPRING_Y + 0.3, 4.1), (lx, SPRING_Y * 0.5, sz * 3.95), ch=0.04)
    # Recessed door lintel spandrel & dark soot backing door recess (real depth!)
    b.box("fired_brick", (WALL_T, 1.55, 3.9), (lx, SPRING_Y - 0.62, 0.0), ch=0.03)
    b.box("soot_brick", (0.45, 3.4, 2.9), (-IN_HW - 1.38, 1.70, 0.0))
    # Radial voussoir arch ring framing stoking door on outer -X face!
    for k in range(9):
        a = math.pi * (0.06 + 0.88 * k / 8.0)
        vz = math.cos(a) * 1.48
        vy = 2.05 + math.sin(a) * 1.42
        slot = "glazed_brick_green" if (k % 4 == 1) else "fired_brick"
        b.box(slot, (WALL_T + 0.28, 0.56, 0.44), (lx, vy, vz), rot_g=(-(a - math.pi * 0.5), 0.0, 0.0), ch=0.02)
    soot_pts.append(((-OUT_HW, 3.8, 0.0), 3.6))

    # 3. Right (+X) OPEN arched flank: two 4.0 m wide viewing windows between stout brick piers!
    rx = +(IN_HW + WALL_T * 0.5)
    # Three stout masonry piers (z = -5.0, 0.0, +5.0; gaps strictly = 4.0 m clear!)
    for pz in (-5.0, 0.0, 5.0):
        b.box("fired_brick", (WALL_T + 0.42, SPRING_Y + 0.5, 2.0 if pz == 0.0 else 1.8), (rx, SPRING_Y * 0.5 + 0.1, pz), ch=0.05)
        # Flaking celadon glazed brick course belt around mid-height of each pier
        b.box("glazed_brick_green", (WALL_T + 0.50, 0.38, 2.08 if pz == 0.0 else 1.88), (rx, 2.15, pz), ch=0.02)
    # Low sloped sill under the 4 m windows (only 0.45 m outer curb, interior stays smooth flush!) + upper arch lintel
    for wz in (-2.5, 2.5):
        b.box("fired_brick", (WALL_T + 0.16, 0.42, 3.2), (rx, 0.21, wz), ch=0.03)
        # Smooth radial voussoir arch bridging each 4 m open bay!
        for k in range(9):
            a = math.pi * (0.06 + 0.88 * k / 8.0)
            vz = wz + math.cos(a) * 1.62
            vy = 3.25 + math.sin(a) * 1.15
            slot = "glazed_brick_brown" if (k == 4) else ("soot_brick" if k in (3, 5) else "fired_brick")
            b.box(slot, (WALL_T + 0.26, 0.62, 0.52), (rx, vy, vz), rot_g=(-(a - math.pi * 0.5), 0.0, 0.0), ch=0.02)
        soot_pts.append(((OUT_HW, 4.3, wz), 2.8))

    # 4. Heavy curved brick barrel vault spanning x = -IN_HW..+IN_HW!
    n_arc = 14
    thick_v = 1.05
    for i in range(n_arc):
        a0 = i * math.pi / float(n_arc)
        a1 = (i + 1) * math.pi / float(n_arc)
        x0, y0 = _vault_pt(a0)
        x1, y1 = _vault_pt(a1)
        xm, ym = (x0 + x1) * 0.5, (y0 + y1) * 0.5
        seg_w = math.hypot(x1 - x0, y1 - y0) + 0.18
        ang = math.atan2(y1 - y0, x1 - x0)
        nx, ny = math.cos((a0 + a1) * 0.5), math.sin((a0 + a1) * 0.5)
        slot = "soot_brick" if (5 <= i <= 8) else ("glazed_brick_green" if i in (2, 11) else "fired_brick")
        b.box(slot, (seg_w, thick_v, HALF_L * 2.0), (xm + nx * (thick_v * 0.5), ym + ny * (thick_v * 0.5), 0.0),
              rot_g=(0.0, 0.0, ang), ch=0.02)

    # Transverse structural brick strengthening ribs + iron tension straps across vault exterior (z = -5.4, 0.0, +5.4)
    for rz in (-5.4, 0.0, 5.4):
        for i in range(n_arc):
            a0 = i * math.pi / float(n_arc)
            a1 = (i + 1) * math.pi / float(n_arc)
            x0, y0 = _vault_pt(a0)
            x1, y1 = _vault_pt(a1)
            xm, ym = (x0 + x1) * 0.5, (y0 + y1) * 0.5
            seg_w = math.hypot(x1 - x0, y1 - y0) + 0.16
            ang = math.atan2(y1 - y0, x1 - x0)
            nx, ny = math.cos((a0 + a1) * 0.5), math.sin((a0 + a1) * 0.5)
            b.box("iron_belt" if rz == 0.0 else "fired_brick",
                  (seg_w, 0.24 if rz == 0.0 else 0.48, 0.42 if rz == 0.0 else 0.82),
                  (xm + nx * (thick_v + (0.10 if rz == 0.0 else 0.22)), ym + ny * (thick_v + (0.10 if rz == 0.0 else 0.22)), rz),
                  rot_g=(0.0, 0.0, ang))

    # 5. Climbing rows of small glowing stoke holes (`ember_hole`) with raised clay collars on vault back!
    for sz in (-3.2, 0.0, 3.2):
        for ang_deg in (38.0, 62.0, 82.0, 108.0, 134.0):
            a = math.radians(ang_deg)
            vx, vy = _vault_pt(a)
            nx, ny = math.cos(a), math.sin(a)
            ox, oy = vx + nx * (thick_v - 0.02), vy + ny * (thick_v - 0.02)
            b.cyl("clay", (ox, oy, sz), (ox + nx * 0.34, oy + ny * 0.34, sz), 0.36, 0.32, segs=10)
            b.cyl("ember_hole", (ox + nx * 0.18, oy + ny * 0.18, sz), (ox + nx * 0.35, oy + ny * 0.35, sz), 0.21, 0.19, segs=10)
            soot_pts.append(((ox + nx * 0.35, oy + ny * 0.35, sz), 1.8))

    # 6. Authentic overhanging sloped timber roof eaves along right viewing flank (dragon-kiln-02.jpg!)
    b.box("timber_old", (0.36, 0.36, HALF_L * 2.0 + 0.2), (OUT_HW + 1.55, 5.05, 0.0), ch=0.02)
    b.box("timber_old", (2.65, 0.16, HALF_L * 2.0 + 0.3), (OUT_HW + 0.65, 5.55, 0.0), rot_g=(0.0, 0.0, -0.32), ch=0.02)
    for pz in (-5.0, 0.0, 5.0):
        b.box("timber_old", (2.25, 0.26, 0.26), (OUT_HW + 0.65, 5.00, pz), rot_g=(0.0, 0.0, -0.22))
        b.box("timber_old", (0.30, 5.10, 0.30), (OUT_HW + 1.55, 2.50, pz))

    b.auto_wear(seed=401, soot_pts_g=soot_pts)
    b.to_object(parent=root)

    # Simple solid collision proxy leaving clear 18 m x 9 m tunnel!
    kc.make_colonly("dragon_step", [
        ((OUT_HW * 2.0, 0.8, HALF_L * 2.0), (0.0, -0.4, 0.0), (0, 0, 0)),
        ((WALL_T, 6.2, HALF_L * 2.0), (-IN_HW - WALL_T * 0.5, 3.1, 0.0), (0, 0, 0)),
        ((WALL_T, 6.2, 2.0), (IN_HW + WALL_T * 0.5, 3.1, -5.0), (0, 0, 0)),
        ((WALL_T, 6.2, 2.0), (IN_HW + WALL_T * 0.5, 3.1, 0.0), (0, 0, 0)),
        ((WALL_T, 6.2, 2.0), (IN_HW + WALL_T * 0.5, 3.1, 5.0), (0, 0, 0)),
    ], parent=root)

    if out_dir:
        kc.export_with_lods("dragon_step", root, out_dir, near_cap=5000)
    else:
        print(f"BUDGET dragon_step near={kc.tri_count(root)} (cap 5000)")
    if render_dir:
        kc.render_night_views("dragon_step", (0.0, 4.2, 0.0), render_dir, distances=(60.0, 12.0, 3.0),
                              side_deg=56.0, close_target_g=(8.5, 3.2, 1.5), lens=26.0)


if __name__ == "__main__":
    odir = sys.argv[sys.argv.index("--out") + 1] if "--out" in sys.argv else None
    rdir = sys.argv[sys.argv.index("--render") + 1] if "--render" in sys.argv else None
    build(odir, rdir)
