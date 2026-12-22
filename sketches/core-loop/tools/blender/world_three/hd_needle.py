"""Highdraft kit piece: hd_needle (3.0 m wide x 26.0 m high).

Real lightning-collector needle:
- Heavy timber-and-iron octagonal footing (`Base`) with clevis hinge pin (`y = 0.95 m`).
- Tapered copper-sheathed timber mast (`Bend`, pivot at (0, 0.95, 0)): green verdigris
  copper patina banded with rivets and bright fresh orange-copper scars where lightning struck!
- Three stacks of ribbed brown glass insulators along the mid/upper shaft.
- Three taut guy wires running from an upper guy-collar down to anchor eyes inside the
  footing skirt (hinges cleanly with `Bend` when rammed flat).
- Melted/slag-blunted copper tip, corona ring, and collector tines (`Collar`, parented to `Bend`).
- Switchable `Lamp` lightning conductor bulb cage (exact node names & 5-draw budget!).

Outputs:
  assets/models/world_three/hd_needle.glb
  assets/models/world_three/hd_needle_lod1.glb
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
    root = common.empty("hd_needle")

    # Base: bolted timber & dark-iron footing + clevis hinge ears (never moves!)
    base = Part("Base")
    gcyl(base, "ash_beam", 1.54, 1.32, 0.56, segs=8, at=(0.0, 0.28, 0.0), color=w3.C_HD_WOOD_DK)
    gcyl(base, "cast_bronze", 1.06, 0.92, 0.34, segs=8, at=(0.0, 0.70, 0.0), color=w3.C_HD_IRON_DK)
    for sx in (-0.42, 0.42):
        cbox(base, "cast_bronze", (0.20, 0.78, 0.65), (sx, 0.98, 0.0), w3.C_HD_IRON, ch=0.03)
    # Massive hinge pin bolt along X
    gcyl(base, "cast_bronze", 0.14, 0.14, 1.18, segs=8, at=(0.0, 0.95, 0.0), rot=(0, math.pi / 2, 0), color=w3.C_HD_IRON_HI)

    # Bend: copper-sheathed tapered timber shaft above hinge (green verdigris + bright bolt scars!)
    bend = Part("Bend")
    gcyl(bend, "cast_bronze", 0.64, 0.46, 8.5, segs=8, at=(0.0, 5.20, 0.0), color=w3.C_HD_COPPER_GRN)
    gcyl(bend, "cast_bronze", 0.46, 0.30, 9.0, segs=8, at=(0.0, 13.85, 0.0), color=w3.C_HD_COPPER_GRN)
    gcyl(bend, "cast_bronze", 0.30, 0.20, 3.8, segs=8, at=(0.0, 20.25, 0.0), color=w3.C_HD_COPPER_SCAR)

    # Bright fresh copper lightning-scar seam strips & riveted bands where bolts struck
    for sy, rr, ang in ((6.4, 0.56, 0.4), (11.2, 0.48, 2.2), (16.4, 0.38, 4.1)):
        cbox(bend, "cast_bronze", (0.14, 1.85, 0.14), (math.cos(ang) * rr, sy, math.sin(ang) * rr),
             w3.C_HD_COPPER_SCAR, ch=0.02, rot=(0, 0, ang))
    # Riveted iron/copper strap hoops
    for hy, rr in ((2.8, 0.64), (7.6, 0.54), (12.2, 0.46), (17.2, 0.36)):
        ring_g(bend, "cast_bronze", rr * 0.88, rr + 0.06, 0.22, segs=8, at=(0.0, hy, 0.0), color=w3.C_HD_IRON)

    # Stacks of ribbed brown glass insulators along the mid/upper shaft
    for hy, rr in ((4.8, 0.82), (9.4, 0.72), (14.2, 0.62), (18.4, 0.52)):
        for off in (-0.18, 0.0, 0.18):
            ring_g(bend, "cast_bronze", rr * 0.52, rr * (1.0 - abs(off) * 0.45), 0.11, segs=10,
                   at=(0.0, hy + off, 0.0), color=w3.C_HD_GLASS_BRN)

    # Three guy wires from upper guy-collar down to anchor brackets (parented to Bend so hinge works cleanly!)
    ring_g(bend, "cast_bronze", 0.34, 0.52, 0.22, segs=9, at=(0.0, 15.8, 0.0), color=w3.C_HD_IRON_DK)
    for k in range(3):
        a = k * math.tau / 3.0 + 0.35
        ca, sa = math.cos(a), math.sin(a)
        gbeam(bend, "cast_bronze", (ca * 0.48, 1.35, sa * 0.48), (ca * 1.42, 1.35, sa * 1.42), 0.11, w3.C_HD_IRON)
        gbeam(bend, "cast_bronze", (ca * 1.38, 1.35, sa * 1.38), (ca * 0.46, 15.75, sa * 0.46), 0.048, w3.C_HD_IRON_HI)

    # Collar: upper corona ring, tines & melted/slag-blunted copper lightning tip
    collar = Part("Collar")
    gcyl(collar, "cast_bronze", 0.20, 0.13, 3.65, segs=8, at=(0.0, 23.85, 0.0), color=w3.C_HD_COPPER_SCAR)
    # Melted blunted slag bulb at very tip
    gcyl(collar, "cast_bronze", 0.16, 0.24, 0.36, segs=8, at=(0.0, 25.72, 0.0), color=w3.C_HD_GREASE)
    gcyl(collar, "cast_bronze", 0.22, 0.10, 0.28, segs=8, at=(0.0, 25.98, 0.0), color=w3.C_HD_COPPER_SCAR)
    ring_g(collar, "cast_bronze", 0.85, 1.12, 0.22, segs=12, at=(0.0, 22.6, 0.0), color=w3.C_HD_COPPER_GRN)
    for k in range(4):
        a = k * math.pi * 0.5 + math.pi * 0.25
        gbeam(collar, "cast_bronze", (0.0, 22.6, 0.0), (math.cos(a) * 1.0, 22.6, math.sin(a) * 1.0), 0.12, w3.C_HD_IRON)
        gbeam(collar, "cast_bronze", (math.cos(a) * 0.16, 21.8, math.sin(a) * 0.16),
              (math.cos(a) * 1.48, 24.4, math.sin(a) * 1.48), 0.12, w3.C_HD_COPPER_SCAR)

    # Lamp: live/dead switchable lightning conductor bulb cage near crown (parented under Bend!)
    lamp_p = Part("Lamp")
    lamp_p.cyl("lightning", 0.36, 0.28, 1.25, segs=10, loc=w3.g(0.0, 23.85, 0.0))
    lamp_p.cyl("lightning", 0.54, 0.46, 0.45, segs=10, loc=w3.g(0.0, 22.6, 0.0))

    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    bend_obj = w3.finish_pivot(bend, (0.0, 0.95, 0.0), parent=root)
    w3.finish_pivot(collar, (0.0, 0.95, 0.0), parent=bend_obj)
    w3.finish_pivot(lamp_p, (0.0, 0.95, 0.0), parent=bend_obj, weather=False)
    return root


def main():
    root = build()
    w3.export_w3(root, "hd_needle", max_tris=8000, max_draws=5)
    w3.make_lod1_copy(root, "hd_needle", ratio=0.45, max_tris=4000, max_draws=5)


if __name__ == "__main__":
    main()
