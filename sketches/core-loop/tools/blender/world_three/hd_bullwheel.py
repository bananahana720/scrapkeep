"""Highdraft kit piece: hd_bullwheel (14.0 m across x 9.0 m high).

Ropeway turning bullwheel built like real mining/lift machinery:
- Braced heavy timber-and-iron pedestal pyramid with bolted base ring.
- Massive central axle shaft with dark grease sheen around upper/lower bearing collars.
- `Spin` node (pivot (0, 5.2, 0), axis +Y): cast spoked wheel with deep leather-lined
  sheave groove flanges, hub ribs, and bolt ring.
- Steel brake band hugging the wheel skirt with a counterweight brake lever at ~1.2 m height.
- Heavy haul rope seated cleanly inside the wheel groove exiting through outer fairleads.
- Human scale: pedestal maintenance ladder (rungs every 0.30 m), hand brake lever, grease pot.
- Preserves exact nodes (`Base`, `Spin`, `Part_1..Part_4`) and 13-draw budget!

Outputs:
  assets/models/world_three/hd_bullwheel.glb
  assets/models/world_three/hd_bullwheel_lod1.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g  # noqa: E402
import common  # noqa: E402


def build():
    w3.setup_w3_slots()
    root = common.empty("hd_bullwheel")

    base = Part("Base")
    # Heavy bolted timber & iron pedestal base (deepened below y=0 to seat solidly on sloped canopies)
    cbox(base, "ash_planks", (7.6, 1.16, 7.6), (0.0, -0.02, 0.0), w3.C_HD_WOOD_DK, ch=0.05)
    gcyl(base, "cast_bronze", 1.38, 1.08, 5.4, segs=12, at=(0.0, 3.25, 0.0), color=w3.C_HD_IRON_DK)
    # Dark oily grease band around lower & upper axle bearing collars
    gcyl(base, "cast_bronze", 1.48, 1.48, 0.52, segs=12, at=(0.0, 4.65, 0.0), color=w3.C_HD_GREASE)
    gcyl(base, "cast_bronze", 1.32, 0.96, 1.42, segs=12, at=(0.0, 6.25, 0.0), color=w3.C_HD_GREASE)
    gcyl(base, "cast_bronze", 0.44, 0.26, 2.25, segs=8, at=(0.0, 7.85, 0.0), color=w3.C_HD_IRON)

    # Four splayed timber buttresses seated inside a forged iron upper collar ring (zero protruding tips!)
    ring_g(base, "cast_bronze", 0.92, 1.54, 0.68, segs=12, at=(0.0, 4.30, 0.0), color=w3.C_HD_IRON)
    for k in range(4):
        a = k * math.pi * 0.5 + math.pi * 0.25
        ca, sa = math.cos(a), math.sin(a)
        gbeam(base, "ash_beam", (ca * 3.45, 0.55, sa * 3.45), (ca * 1.06, 4.22, sa * 1.06), 0.46, w3.C_HD_WOOD)
        cbox(base, "cast_bronze", (0.64, 0.48, 0.64), (ca * 3.45, 0.60, sa * 3.45), w3.C_HD_IRON, ch=0.025)

    # Outer rope fairlead guide frames + heavy tensioned haul rope lying IN the wheel groove!
    for sx in (-1.0, 1.0):
        cbox(base, "ash_beam", (0.76, 1.65, 2.35), (sx * 6.55, 5.2, 0.0), w3.C_HD_WOOD_DK, ch=0.04)
        cbox(base, "cast_bronze", (0.86, 0.24, 2.45), (sx * 6.55, 5.92, 0.0), w3.C_HD_IRON, ch=0.02)
        w3.rope_poly(base, "tarred_rope", [(sx * 5.52, 5.2, 0.0), (sx * 6.42, 5.2, -5.2)], r=0.14, segs=6, color=w3.C_HD_ROPE_DK)
    # Rope arc wrapped tightly inside the forward half of the leather-lined sheave groove
    arc_pts = []
    for ai in range(13):
        ang = math.pi * ai / 12.0
        arc_pts.append((math.cos(ang) * 5.52, 5.2, math.sin(ang) * 5.52))
    w3.rope_poly(base, "tarred_rope", arc_pts, r=0.15, segs=6, color=w3.C_HD_ROPE_DK)

    # Steel brake band clamping the rear pedestal skirt + counterweight hand lever (~1.2 m height!)
    ring_g(base, "cast_bronze", 1.32, 1.56, 0.42, segs=14, at=(0.0, 3.85, 0.0), color=w3.C_HD_IRON_HI, arc=(-0.4, math.pi * 1.15))
    gbeam(base, "cast_bronze", (1.42, 3.85, -0.4), (2.45, 1.25, -1.35), 0.12, w3.C_HD_IRON)
    gbeam(base, "ash_beam", (2.45, 1.25, -1.35), (3.45, 1.38, -1.35), 0.10, w3.C_HD_WOOD_NEW)
    cbox(base, "cast_bronze", (0.48, 0.36, 0.48), (3.35, 1.18, -1.35), w3.C_HD_IRON_DK, ch=0.02)

    # Human-scale forged iron maintenance ladder up front pedestal face (rungs every 0.30 m!) + grease pot
    for sx in (-0.28, 0.28):
        gbeam(base, "cast_bronze", (sx, 0.52, 2.35), (sx, 4.35, 1.28), 0.085, w3.C_HD_IRON)
    for ri in range(12):
        ft = (ri * 0.30) / 3.79
        if ft > 0.96:
            break
        ry = 0.72 + 3.55 * ft
        rz = 2.35 * (1.0 - ft) + 1.28 * ft
        gbeam(base, "ash_beam", (-0.28, ry, rz), (0.28, ry, rz), 0.048, w3.C_HD_WOOD_NEW)
    gcyl(base, "cast_bronze", 0.22, 0.18, 0.34, segs=8, at=(-1.85, 0.73, 1.85), color=w3.C_HD_GREASE)

    # Spin: giant 12.0 m cast spoked bullwheel with deep leather-lined groove (pivot (0, 5.2, 0), axis +Y)
    spin = Part("Spin")
    w3.spoked_wheel(spin, "cast_bronze", (0.0, 5.2, 0.0), axis="y", r_out=6.0, rim_w=0.68, rim_d=0.62,
                    spokes=8, hub_r=1.08, color=w3.C_HD_IRON, rim_col=w3.C_HD_IRON_HI)
    # Upper/lower cast groove flanges + recessed dark leather groove liner!
    ring_g(spin, "cast_bronze", 5.22, 5.96, 0.24, segs=24, at=(0.0, 5.56, 0.0), color=w3.C_HD_IRON_DK)
    ring_g(spin, "cast_bronze", 5.22, 5.96, 0.24, segs=24, at=(0.0, 4.84, 0.0), color=w3.C_HD_IRON_DK)
    ring_g(spin, "cast_bronze", 5.36, 5.58, 0.44, segs=24, at=(0.0, 5.20, 0.0), color=w3.C_HD_LEATHER)

    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    w3.finish_pivot(spin, (0.0, 5.2, 0.0), parent=root)

    # Four breakable curved weathered canvas-and-iron housing quadrant guards (no red candy stripes!)
    for idx in range(4):
        q_part = Part(f"Part_{idx + 1}")
        a0 = idx * math.pi * 0.5 + 0.14
        a1 = (idx + 1) * math.pi * 0.5 - 0.14
        ring_g(q_part, "canvas", 6.18, 6.95, 1.55, segs=8, at=(0.0, 5.2, 0.0),
               color=w3.C_HD_CANVAS_OCHRE if idx % 2 == 0 else w3.C_HD_CANVAS_DK, arc=(a0, a1))
        ring_g(q_part, "canvas", 5.65, 6.95, 0.32, segs=8, at=(0.0, 6.02, 0.0),
               color=w3.C_HD_CANVAS_WET, arc=(a0, a1))
        amid = (a0 + a1) * 0.5
        gbeam(q_part, "cast_bronze", (math.cos(amid) * 6.50, 5.2, math.sin(amid) * 6.50),
              (math.cos(amid) * 6.50, 6.02, math.sin(amid) * 6.50), 0.30, w3.C_HD_IRON_DK)
        w3.finish_part_com(q_part, parent=root)

    return root


def main():
    root = build()
    w3.export_w3(root, "hd_bullwheel", max_tris=14000, max_draws=13)
    w3.make_lod1_copy(root, "hd_bullwheel", ratio=0.58, max_tris=6500, max_draws=13)


if __name__ == "__main__":
    main()
