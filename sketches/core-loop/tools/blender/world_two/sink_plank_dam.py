"""World 2 Sinkhole piece #6: sink_plank_dam.glb.

12 x 4 m leaking timber stop-plank dam holding back the cenote pool.
Frame (`Base`: timber + steel) + four separate horizontal plank nodes (`Plank_1..Plank_4`)
with slight hairline leak gaps so water/light peeks between them and game code can knock each out!

Origin: ground center (0, 0, 0).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/sink_plank_dam.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gbeam  # noqa: E402
import common  # noqa: E402


def build():
    w2.setup_w2_slots()
    root = common.empty("SinkPlankDam")
    base = Part("Base")

    # Heavy sill beam seated flush at y = 0.0
    cbox(base, "timber", (12.6, 0.36, 1.15), (0.0, 0.18, 0.0), w2.C_TIMBER_DK, ch=0.025)
    # Four vertical guide stanchions with angled rear braces (outer ±5.85, inner ±2.92 — keeps 3 open bays?
    # Better: outer ±5.85 + middle pair ±0.0/none? Brief says 4 planks holding back a pool: full 12 m planks
    # slotted inside outer channel piers ±5.85 with rear bracing buttresses!)
    for sx in (-1.0, 1.0):
        cbox(base, "timber", (0.68, 4.18, 0.96), (sx * 5.88, 2.09, 0.0), w2.C_TIMBER_DK, ch=0.03)
        gbeam(base, "timber", (sx * 5.88, 3.25, -0.35), (sx * 5.88, 0.18, -2.05), 0.38, w2.C_TIMBER)
        # Lighter iron U-channel shoes holding plank ends
        cbox(base, "steel", (0.34, 4.02, 0.78), (sx * 5.48, 2.01, 0.0), w2.C_IRON_LT, ch=0.02)
        cbox(base, "steel", (0.90, 0.36, 1.14), (sx * 5.88, 0.18, 0.0), w2.C_IRON_LT, ch=0.02)
        cbox(base, "steel", (0.88, 0.28, 1.10), (sx * 5.88, 3.85, 0.0), w2.C_RUST, ch=0.02)
    # Central vertical steel stiffener bar on downstream front face (z=+0.34)
    cbox(base, "steel", (0.32, 3.96, 0.18), (0.0, 2.02, 0.34), w2.C_IRON_LT, ch=0.015)
    w2.finish_pivot(base, (0.0, 0.0, 0.0), parent=root, verdigris_y=1.8)

    # Four separate full-width timber dam planks (Plank_1 bottom .. Plank_4 top) with 0.08 m leak gaps!
    for i in range(4):
        py = 0.76 + i * 0.90
        p = Part(f"Plank_{i + 1}")
        col = w2.C_TIMBER_DK if i == 0 else (w2.C_TIMBER if i < 3 else w2.C_TIMBER_LT)
        cbox(p, "timber", (11.12, 0.80, 0.42), (0.0, py, 0.0), col, ch=0.02)
        # Lighter iron end cleat straps on each individual plank
        for sx in (-1.0, 1.0):
            cbox(p, "timber", (0.28, 0.72, 0.50), (sx * 4.95, py, 0.0), w2.C_TIMBER_END, ch=0.015)
        w2.finish_pivot(p, (0.0, py, 0.0), parent=root)

    w2.export_w2_camp(root, "sink_plank_dam", max_tris=2000, max_draws=6)


if __name__ == "__main__":
    build()
