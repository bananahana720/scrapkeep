"""Crown breakable #2: crown_charge_jar (2.0 x 4.0 x 2.0 m).

A storm Leyden jar: fat glass belly cradled inside a woven hemp rope net (`net`),
heavy cast-bronze pedestal foot and discharge cap, and separate `Glow` node (white-violet
storm charge inside the glass). `_broken`: bronze foot + ragged glass collar (<= 0.6 m).

Outputs:
  assets/models/world_three/crown_charge_jar.glb
  assets/models/world_three/crown_charge_jar_broken.glb
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g  # noqa: E402
import common  # noqa: E402


def build_whole():
    w3.setup_w3_slots()
    root = common.empty("crown_charge_jar")

    base = Part("Base")
    # Heavy cast-bronze octagonal foot & cradle collar
    gcyl(base, "cast_bronze", 0.98, 0.86, 0.42, segs=8, at=(0.0, 0.21, 0.0), color=w3.C_BRONZE_DK)
    ring_g(base, "cast_bronze", 0.66, 0.88, 0.24, segs=12, at=(0.0, 0.50, 0.0), color=w3.C_BRONZE)
    # Four bronze lug struts cradling the lower belly
    for k in range(4):
        a = k * math.pi * 0.5 + math.pi * 0.25
        gbeam(base, "cast_bronze", (math.cos(a) * 0.82, 0.38, math.sin(a) * 0.82),
              (math.cos(a) * 0.90, 1.45, math.sin(a) * 0.90), 0.12, w3.C_BRONZE_DK)

    # Thick glass storm jar belly (slightly translucent blue-white glass)
    gcyl(base, "glass", 0.72, 0.92, 1.05, segs=16, at=(0.0, 1.02, 0.0), color=(0.78, 0.88, 0.94))
    gcyl(base, "glass", 0.92, 0.88, 1.15, segs=16, at=(0.0, 2.08, 0.0), color=(0.82, 0.90, 0.96))
    gcyl(base, "glass", 0.88, 0.48, 0.58, segs=16, at=(0.0, 2.90, 0.0), color=(0.78, 0.88, 0.94))

    # Woven hemp rope net sling hugging the glass belly (uses nb3_w3_braided_net!)
    for hy, rr in ((1.08, 0.88), (1.72, 0.97), (2.34, 0.95), (2.82, 0.72)):
        ring_g(base, "net", rr - 0.04, rr + 0.055, 0.10, segs=14, at=(0.0, hy, 0.0), color=w3.C_ROPE_LT)
    for k in range(6):
        a = k * math.tau / 6
        ca, sa = math.cos(a), math.sin(a)
        w3.rope_poly(base, "net", [
            (ca * 0.76, 0.52, sa * 0.76),
            (ca * 0.98, 1.68, sa * 0.98),
            (ca * 0.95, 2.38, sa * 0.95),
            (ca * 0.54, 3.12, sa * 0.54),
        ], r=0.052, segs=5, color=w3.C_ROPE)

    # Top cast-bronze discharge cap, insulator ring & lightning finial tip (connected solidly to y = 4.0 m)
    gcyl(base, "cast_bronze", 0.54, 0.58, 0.34, segs=12, at=(0.0, 3.24, 0.0), color=w3.C_BRONZE_DK)
    gcyl(base, "cast_bronze", 0.44, 0.40, 0.28, segs=12, at=(0.0, 3.44, 0.0), color=w3.C_BRONZE_DK)
    ring_g(base, "cast_bronze", 0.36, 0.68, 0.14, segs=14, at=(0.0, 3.52, 0.0), color=w3.C_BRONZE_LT)
    gcyl(base, "cast_bronze", 0.14, 0.06, 0.58, segs=8, at=(0.0, 3.71, 0.0), color=w3.C_BRONZE)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)

    # Glow: slimmed inner charge core (halved belly radius so translucent glass & rope net read clearly in front!)
    glow = Part("Glow")
    glow.cyl("lightning", 0.24, 0.32, 0.78, segs=12, loc=w3.g(0.0, 1.44, 0.0))
    glow.cyl("lightning", 0.32, 0.22, 0.80, segs=12, loc=w3.g(0.0, 2.20, 0.0))
    w3.finish_pivot(glow, (0.0, 1.85, 0.0), parent=root, weather=False)
    return root


def build_broken():
    w3.setup_w3_slots()
    root = common.empty("crown_charge_jar_broken")
    base = Part("Base")
    # Heavy bronze foot remains planted (<= 0.58 m total!)
    gcyl(base, "cast_bronze", 0.96, 0.84, 0.32, segs=8, at=(0.0, 0.16, 0.0), color=w3.C_BRONZE_DK)
    ring_g(base, "cast_bronze", 0.64, 0.84, 0.16, segs=12, at=(0.0, 0.36, 0.0), color=w3.C_BRONZE)
    # Ragged broken glass tooth shards rising slightly around the foot rim (<= 0.56 m!)
    for k in range(7):
        a = k * math.tau / 7 + 0.15
        h_tooth = 0.14 + (k % 3) * 0.06
        gbeam(base, "glass", (math.cos(a) * 0.68, 0.32, math.sin(a) * 0.68),
              (math.cos(a) * 0.72, 0.32 + h_tooth, math.sin(a) * 0.72), 0.16, (0.80, 0.90, 0.96))
    # Slumped frayed rope net ends draped onto the rim
    w3.rope_poly(base, "net", [(0.78, 0.38, 0.15), (0.94, 0.18, 0.35), (0.86, 0.06, 0.68)], r=0.052, segs=5, color=w3.C_ROPE_DK)
    w3.rope_poly(base, "net", [(-0.76, 0.36, -0.22), (-0.96, 0.16, -0.35), (-0.82, 0.06, -0.62)], r=0.052, segs=5, color=w3.C_ROPE)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def main():
    w3.export_w3(build_whole(), "crown_charge_jar", max_tris=6000, max_draws=8)
    w3.export_w3(build_broken(), "crown_charge_jar_broken", is_remains=True, max_tris=2000, max_draws=6)


if __name__ == "__main__":
    main()
