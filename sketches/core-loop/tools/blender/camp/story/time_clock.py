"""Story prop #3: time_clock.glb (up to 4,000 tris)

Wall-mounted industrial oak-case time clock (~0.42 x 0.88 x 0.24 m + side card rack):
  - Beveled aged oak case, stepped crown molding, hinged brass bezel ring
  - Crisp 1K cream tick dial (`time_clock_dial.png`, zero words/numbers)
  - Card throat slot centered under dial for punching cards
  - Cast-iron dome bell & striker on top
  - Side timber card rack holding 12 manila time cards (one card clearly showing
    more clean round punch holes than the others!)
  - EXACT separate movable nodes (origin strictly on hinge/pivot!):
      * `Lever`      — side pull lever + turned oak handle grip
      * `HandHour`   — hour hand pivoted at dial center
      * `HandMinute` — minute hand pivoted at dial center
      * `Punch`      — throat punch head plunger that descends onto a card

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b \
      -P sketches/core-loop/tools/blender/camp/story/time_clock.py
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import _story_common as sc  # noqa: E402
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

DIAL_Y = 0.56
DIAL_Z = 0.125
DIAL_R = 0.155
TEX_DIAL = os.path.join(sc.TEX_DIR, "time_clock_dial.png")
TEX_CARD = os.path.join(sc.TEX_DIR, "punch_card.png")


def _build_dial_disc(root):
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    col = bm.loops.layers.float_color.new("Color")
    segs = 32
    verts = [bm.verts.new(sc.g(math.cos(k * math.tau / segs) * DIAL_R, DIAL_Y + math.sin(k * math.tau / segs) * DIAL_R, DIAL_Z))
             for k in range(segs)]
    fc = bm.faces.new(verts)
    for k, lp in enumerate(fc.loops):
        a = k * math.tau / segs
        lp[uv].uv = (0.5 + math.cos(a) * 0.49, 0.5 + math.sin(a) * 0.49)
        lp[col] = (0.0, 0.0, 0.0, 1.0)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    m = bpy.data.meshes.new("dial_face")
    bm.to_mesh(m)
    bm.free()
    m.materials.append(sc.get_mat("dial_face", TEX_DIAL))
    obj = bpy.data.objects.new("dial_face", m)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = root


def _build_hand(name, root, z_off, length, width, angle_deg):
    pivot = (0.0, DIAL_Y, DIAL_Z + z_off)
    hb = sc.Builder(name, pivot)
    # Point straight up (+Y) at 0 deg; rotate CW by angle_deg
    ang = math.radians(angle_deg)
    dx, dy = math.sin(ang), math.cos(ang)
    px, py = -dy, dx
    tip_x, tip_y = dx * length, DIAL_Y + dy * length
    tail_x, tail_y = -dx * (length * 0.24), DIAL_Y - dy * (length * 0.24)
    # Tapered clock hand blade + round hub
    pts = [
        (tail_x - px * width * 0.9, tail_y - py * width * 0.9, pivot[2]),
        (tail_x + px * width * 0.9, tail_y + py * width * 0.9, pivot[2]),
        (px * width * 1.1, DIAL_Y + py * width * 1.1, pivot[2]),
        (tip_x + px * width * 0.28, tip_y + py * width * 0.28, pivot[2]),
        (tip_x - px * width * 0.28, tip_y - py * width * 0.28, pivot[2]),
        (-px * width * 1.1, DIAL_Y - py * width * 1.1, pivot[2]),
    ]
    v0 = [hb.bm.verts.new(sc.g(x, y, z - 0.002) - sc.g(*pivot)) for x, y, z in pts]
    v1 = [hb.bm.verts.new(sc.g(x, y, z + 0.002) - sc.g(*pivot)) for x, y, z in pts]
    k = len(pts)
    faces = [hb.bm.faces.new(list(reversed(v0))), hb.bm.faces.new(v1)]
    for i in range(k):
        j = (i + 1) % k
        faces.append(hb.bm.faces.new((v0[i], v0[j], v1[j], v1[i])))
    hb._paint(faces, "cast_iron")
    hb.cyl("brass_aged", (0.0, DIAL_Y, pivot[2] - 0.006), (0.0, DIAL_Y, pivot[2] + 0.007), 0.013, 0.012, segs=16)
    hb.to_object(parent=root)


def build():
    sc.reset()
    root = sc.make_root("time_clock")
    b = sc.Builder("clock_case", (0.0, 0.0, 0.0))

    # Main beveled oak case (0.42 wide x 0.80 tall x 0.24 deep, resting cleanly from y=0.0!)
    b.box("oak_wood", (0.42, 0.72, 0.23), (0.0, 0.39, 0.0), ch=0.012)
    # Stepped crown molding & base plinth
    b.box("oak_dark", (0.48, 0.055, 0.28), (0.0, 0.77, 0.01), ch=0.008)
    b.box("oak_dark", (0.45, 0.045, 0.26), (0.0, 0.025, 0.01), ch=0.008)
    # Hinged brass front bezel framing the dial!
    bezel_segs = 28
    r_in, r_out = DIAL_R - 0.004, DIAL_R + 0.024
    for k in range(bezel_segs):
        a0, a1 = k * math.tau / bezel_segs, (k + 1) * math.tau / bezel_segs
        am = (a0 + a1) * 0.5
        seg_l = 2.0 * (r_in + r_out) * 0.5 * math.sin(math.pi / bezel_segs) + 0.004
        b.box("brass_aged", (seg_l, r_out - r_in, 0.022),
              (math.cos(am) * (r_in + r_out) * 0.5, DIAL_Y + math.sin(am) * (r_in + r_out) * 0.5, DIAL_Z + 0.010),
              rot_g=(0.0, 0.0, am - math.pi * 0.5))

    # Front card punch throat housing (lower center below dial!)
    b.box("cast_iron", (0.24, 0.14, 0.09), (0.0, 0.25, 0.135), ch=0.008)
    b.box("brass_aged", (0.14, 0.024, 0.032), (0.0, 0.315, 0.155), ch=0.003)  # card entry slot frame

    # Cast-iron dome bell & striker arm perched cleanly on top crown (y ~ 0.80..0.90)
    b.cyl("cast_iron", (0.0, 0.79, 0.02), (0.0, 0.835, 0.02), 0.016, 0.016, segs=10)
    b.lathe("brass_aged", [(0.068, 0.82), (0.064, 0.855), (0.046, 0.882), (0.014, 0.892), (0.001, 0.894)],
            center_g=(0.0, 0.0, 0.02), segs=20, smooth=True)
    b.cyl("cast_iron", (0.055, 0.80, 0.02), (0.095, 0.865, 0.02), 0.006, 0.006, segs=8)
    b.cyl("cast_iron", (0.095, 0.855, 0.02), (0.095, 0.875, 0.02), 0.016, 0.016, segs=10)

    # Side-mounted timber card rack (+X side, x in [0.24..0.44], holding 12 cards!)
    b.box("oak_dark", (0.17, 0.62, 0.06), (0.325, 0.38, 0.01), ch=0.005)
    for sx in (0.245, 0.405):
        b.box("oak_wood", (0.018, 0.62, 0.08), (sx, 0.38, 0.03), ch=0.003)
    # 12 tiered pocket dividers + 12 manila time cards (slot #4 stands proud with extra round holes!)
    for r in range(12):
        py = 0.11 + r * 0.048
        b.box("brass_aged", (0.145, 0.006, 0.042), (0.325, py - 0.018, 0.042))
        is_special = (r == 4)
        tilt = 0.08 if is_special else (sc.hn(17, r) - 0.5) * 0.04
        b.box("card_stock", (0.092, 0.068, 0.004), (0.325 + (0.008 if is_special else 0.0), py + 0.012, 0.046),
              rot_g=(0.0, 0.0, tilt))
        # Crisp dark round punch holes on cards (1..2 normal, 6 stacked cleanly on the worn card!)
        n_holes = 6 if is_special else (1 + (r % 2))
        for hi in range(n_holes):
            hx = 0.296 + (hi % 3) * 0.022
            hy = py + 0.002 + (hi // 3) * 0.020
            b.cyl("cast_iron", (hx, hy, 0.046), (hx, hy, 0.0495), 0.0048, 0.0048, segs=10)

    b.to_object(parent=root, image_map={"card_stock": TEX_CARD})
    _build_dial_disc(root)

    # Exact separate movable nodes required by contract!
    # 1. `HandHour` (origin at dial center)
    _build_hand("HandHour", root, z_off=0.006, length=0.086, width=0.010, angle_deg=178.0)
    # 2. `HandMinute` (origin at dial center)
    _build_hand("HandMinute", root, z_off=0.013, length=0.128, width=0.007, angle_deg=6.0)
    # 3. `Lever` (side pull handle mounted on -X wall, origin on pivot axle!)
    lp = (-0.215, 0.34, 0.02)
    lb = sc.Builder("Lever", lp)
    lb.cyl("cast_iron", (-0.20, 0.34, 0.02), (-0.255, 0.34, 0.02), 0.022, 0.022, segs=12)
    lb.box("cast_iron", (0.018, 0.24, 0.024), (-0.248, 0.45, 0.02), rot_g=(0.0, 0.0, 0.14), ch=0.003)
    lb.cyl("oak_dark", (-0.262, 0.56, 0.02), (-0.305, 0.56, 0.02), 0.016, 0.018, segs=12, smooth=True)
    lb.to_object(parent=root)
    # 4. `Punch` (internal plunger head sitting right above the card throat slot!)
    pp = (0.0, 0.355, 0.155)
    pb = sc.Builder("Punch", pp)
    pb.box("brass_aged", (0.068, 0.048, 0.028), (0.0, 0.355, 0.155), ch=0.004)
    pb.cyl("tin_bare", (0.0, 0.318, 0.155), (0.0, 0.335, 0.155), 0.012, 0.012, segs=12)
    pb.to_object(parent=root)

    print(f"BUDGET time_clock near={sc.tri_count(root)} (<= 4000)")
    sc.export_glb(root, os.path.join(sc.OUT_DIR, "time_clock.glb"))


if __name__ == "__main__":
    build()
