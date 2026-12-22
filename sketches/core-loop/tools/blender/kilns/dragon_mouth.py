"""World 4 Kilns #2: dragon_mouth.glb & dragon_end.glb (+ _lod1, _lod2)

- `dragon_mouth` (fits dragon_step 18 x 9 m, <= 6,000 tris):
    Fire mouth at the foot of the climbing kiln: wide and low like a furnace jaw
    (plainly an industrial kiln furnace — zero skulls/spikes), massive riveted iron
    doors folded wide back on hinge buttresses, flat entry hearth at y = 0.0, glowing
    draft vents inside throat.
- `dragon_end` (fits dragon_step 18 x 9 m, <= 6,000 tris):
    Upper end wall closing the top step with a row of 5 short tapered brick chimneys,
    iron tie-bands, soot crowns, and warm draft slits.

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b -P dragon_mouth.py -- [--out <glb_dir>] [--render <img_dir>]
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import _kilns_common as kc  # noqa: E402

IN_HW = 9.0
WALL_T = 1.6
OUT_HW = IN_HW + WALL_T
CROWN_Y = 9.0


def build_mouth(out_dir=None, render_dir=None):
    kc.reset()
    root = kc.make_root("dragon_mouth")
    b = kc.Builder("dragon_mouth_body", (0.0, 0.0, 0.0))
    soot_pts = [((0.0, 5.5, -1.5), 7.5)]

    # Smooth ash/brick hearth apron reaching forward to z = -5.5 m (y top strictly = 0.0 m!)
    b.box("fired_brick", (OUT_HW * 2.0 + 1.6, 0.75, 11.5), (0.0, -0.375, -0.5))
    b.box("ash", (11.6, 0.02, 11.5), (0.0, -0.005, -0.5))
    # Deep foundation skirt (-5.0 m)
    b.box("fired_brick", (OUT_HW * 2.0, 5.0, 2.2), (0.0, -2.5, 4.1))

    # Flanking battered masonry furnace buttresses framing the wide low mouth!
    for sx in (-1.0, 1.0):
        b.box("fired_brick", (3.6, 7.6, 8.2), (sx * 9.6, 3.8, 1.2), ch=0.06)
        # Flaking glazed-brick band + iron tie-plate anchors
        b.box("glazed_brick_brown", (3.76, 0.55, 8.36), (sx * 9.6, 2.8, 1.2), ch=0.03)
        b.box("glazed_brick_green", (3.76, 0.45, 8.36), (sx * 9.6, 5.2, 1.2), ch=0.03)
        # Stepped wing cheek curving forward to funnel the ball smoothly in!
        b.box("fired_brick", (2.2, 4.2, 4.2), (sx * 8.6, 2.1, -3.6), rot_g=(0.0, sx * 0.24, 0.0), ch=0.05)

    # Wide, low vaulted furnace jaw arch (clear opening 15.6 m wide x 5.4 m high center — generous for 2.0 m ball!)
    n_arc = 14
    for i in range(n_arc):
        a0 = i * math.pi / float(n_arc)
        a1 = (i + 1) * math.pi / float(n_arc)
        x0, y0 = math.cos(a0) * 8.2, 2.2 + math.sin(a0) * 3.8
        x1, y1 = math.cos(a1) * 8.2, 2.2 + math.sin(a1) * 3.8
        xm, ym = (x0 + x1) * 0.5, (y0 + y1) * 0.5
        seg_w = math.hypot(x1 - x0, y1 - y0) + 0.24
        ang = math.atan2(y1 - y0, x1 - x0)
        nx, ny = math.cos((a0 + a1) * 0.5), math.sin((a0 + a1) * 0.5)
        slot = "soot_brick" if (4 <= i <= 9) else "fired_brick"
        b.box(slot, (seg_w, 1.85, 6.2), (xm + nx * 0.92, ym + ny * 0.92, 2.1), rot_g=(0.0, 0.0, ang), ch=0.03)
        # Bold outer voussoir ring framing the furnace jaw!
        vslot = "soot_brick" if (5 <= i <= 8) else ("glazed_brick_green" if i in (2, 11) else "fired_brick")
        b.box(vslot, (seg_w * 0.92, 0.92, 0.85), (xm + nx * 0.55, ym + ny * 0.55, -1.2), rot_g=(0.0, 0.0, ang), ch=0.02)

    # Heavy soot-blackened stepped lintel brow cap crowning the furnace mouth
    b.box("soot_brick", (21.6, 1.65, 6.8), (0.0, 8.25, 1.8), ch=0.05)
    b.box("iron_belt", (22.0, 0.36, 0.42), (0.0, 7.65, -1.55))
    b.box("iron_belt", (22.0, 0.36, 0.42), (0.0, 8.95, -1.55))

    # Massive riveted IRON FURNACE DOORS folded wide open ~122 deg outward on front buttress hinges!
    for sx in (-1.0, 1.0):
        hx, hz = sx * 7.80, -1.65
        for hy in (1.35, 3.85):
            b.cyl("iron_belt", (hx, hy - 0.35, hz), (hx, hy + 0.35, hz), 0.24, 0.24, segs=12)
        ang_d = sx * 0.42  # clearly angled outward past buttress wings, revealing full iron leaf!
        cx = hx + sx * math.cos(0.42) * 2.45
        cz = hz - math.sin(0.42) * 2.45
        b.box("iron_belt", (4.6, 4.9, 0.30), (cx, 2.55, cz), rot_g=(0.0, ang_d, 0.0), ch=0.03)
        for sy in (1.25, 2.55, 3.85):
            b.box("bronze_worn", (4.7, 0.26, 0.40), (cx, sy, cz), rot_g=(0.0, ang_d, 0.0))
        # Forged ring pull handle on outer edge of folded iron door
        rx_h = hx + sx * math.cos(0.42) * 4.1
        rz_h = hz - math.sin(0.42) * 4.1 - 0.28
        b.cyl("bronze_worn", (rx_h, 2.55, rz_h), (rx_h, 2.55, rz_h + 0.16), 0.24, 0.24, segs=10)

    # Glowing recessed side draft vents inside the furnace throat (`ember_hole`)
    for sx in (-1.0, 1.0):
        for vy in (1.4, 3.2):
            b.cyl("clay", (sx * 8.1, vy, 2.6), (sx * 7.7, vy, 2.6), 0.48, 0.42, segs=10)
            b.cyl("ember_hole", (sx * 7.9, vy, 2.6), (sx * 7.65, vy, 2.6), 0.28, 0.26, segs=10)

    b.auto_wear(seed=419, soot_pts_g=soot_pts)
    b.to_object(parent=root)
    kc.make_colonly("dragon_mouth", [
        ((OUT_HW * 2.0, 0.8, 11.5), (0.0, -0.4, -0.5), (0, 0, 0)),
        ((3.6, 7.6, 8.2), (-9.6, 3.8, 1.2), (0, 0, 0)),
        ((3.6, 7.6, 8.2), (9.6, 3.8, 1.2), (0, 0, 0)),
    ], parent=root)

    if out_dir:
        kc.export_with_lods("dragon_mouth", root, out_dir, near_cap=6000)
    else:
        print(f"BUDGET dragon_mouth near={kc.tri_count(root)} (cap 6000)")
    if render_dir:
        kc.render_night_views("dragon_mouth", (0.0, 3.6, 0.0), render_dir, distances=(60.0, 12.0, 3.0),
                              side_deg=202.0, close_target_g=(4.2, 2.6, -1.8), lens=24.0)


def build_end(out_dir=None, render_dir=None):
    kc.reset()
    root = kc.make_root("dragon_end")
    b = kc.Builder("dragon_end_body", (0.0, 0.0, 0.0))
    soot_pts = []

    # Vaulted masonry closing wall matching dragon_step barrel arch + -5 m skirt
    b.box("fired_brick", (OUT_HW * 2.0, 9.6, 2.6), (0.0, -0.2, 0.0), ch=0.05)
    b.box("fired_brick", (OUT_HW * 1.56, 2.6, 2.6), (0.0, 5.9, 0.0), ch=0.05)
    b.box("fired_brick", (OUT_HW * 1.12, 2.2, 2.6), (0.0, 8.2, 0.0), ch=0.05)
    b.box("glazed_brick_brown", (OUT_HW * 2.0 + 0.25, 0.65, 2.75), (0.0, 3.2, 0.0), ch=0.02)
    b.box("iron_belt", (OUT_HW * 1.56 + 0.35, 0.32, 2.85), (0.0, 5.8, 0.0))

    # Row of 5 short tapered brick chimneys crowning the upper end!
    for idx, cx in enumerate((-7.4, -3.7, 0.0, 3.7, 7.4)):
        h = 3.8 + (0.6 if idx == 2 else (0.25 if idx in (1, 3) else 0.0))
        y0 = CROWN_Y + 0.4
        b.box("fired_brick", (2.1, 1.4, 2.1), (cx, y0, 0.0), ch=0.04)
        b.cyl("fired_brick", (cx, y0 + 0.5, 0.0), (cx, y0 + h, 0.0), 0.92, 0.72, segs=12, smooth=False)
        b.cyl("iron_belt", (cx, y0 + h * 0.55, 0.0), (cx, y0 + h * 0.55 + 0.22, 0.0), 0.86, 0.84, segs=12)
        b.cyl("soot_brick", (cx, y0 + h - 0.15, 0.0), (cx, y0 + h + 0.35, 0.0), 0.78, 0.68, segs=12)
        b.cyl("ember_hole", (cx, y0 + h + 0.15, 0.0), (cx, y0 + h + 0.36, 0.0), 0.46, 0.42, segs=10)
        soot_pts.append(((cx, y0 + h, 0.0), 2.4))

    b.auto_wear(seed=431, soot_pts_g=soot_pts)
    b.to_object(parent=root)
    kc.make_colonly("dragon_end", [((OUT_HW * 2.0, CROWN_Y + 5.6, 2.6), (0.0, (CROWN_Y - 4.4) * 0.5, 0.0), (0, 0, 0))], parent=root)

    if out_dir:
        kc.export_with_lods("dragon_end", root, out_dir, near_cap=6000)
    else:
        print(f"BUDGET dragon_end near={kc.tri_count(root)} (cap 6000)")
    if render_dir:
        kc.render_night_views("dragon_end", (0.0, 7.5, 0.0), render_dir, distances=(60.0, 12.0, 3.0),
                              side_deg=26.0, close_target_g=(0.0, 10.2, 0.0), lens=26.0)


if __name__ == "__main__":
    odir = sys.argv[sys.argv.index("--out") + 1] if "--out" in sys.argv else None
    rdir = sys.argv[sys.argv.index("--render") + 1] if "--render" in sys.argv else None
    build_mouth(odir, rdir)
    build_end(odir, rdir)
