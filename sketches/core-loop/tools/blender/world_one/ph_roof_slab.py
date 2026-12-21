"""Powerhouse coffered concrete roof slab (8 x 1 x 8 m).

World 1 reusable poured-concrete roof module:
- Solid 8.0 x 1.0 x 8.0 m slab (origin at bottom center, top flush at y = 1.0 m).
- Deep 2x2 coffered underside ribs so looking up inside the turbine hall at 50 m/s shows
  monumental structural depth instead of a flat slab.
- Chamfered perimeter coping with recessed drainage scupper notch & wet mineral stain
  running from the scupper lip toward the low corner.
- Four cast-in steel lifting lugs on the top corners and bolted edge angle plates.

Outputs:
  assets/models/world_one/ph_roof_slab.glb (park_large, 2 draws: concrete + steel)

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/ph_roof_slab.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _ph_common as ph  # noqa: E402
from _ph_common import Part, cbox, gbox, gcyl, gbolt, mix3, mul3  # noqa: E402
import common  # noqa: E402

W = 8.0
H = 1.0
D = 8.0


def slab_stain(col, gx, gy, gz, nx, ny, nz):
    # Subtle ponding stain collecting near the drainage scupper corner (+X, +Z) on top surface
    if ny > 0.6:
        dx = gx - 2.6
        dz = gz - 2.6
        d = math.sqrt(dx * dx + dz * dz)
        if d < 2.8:
            t = (1.0 - d / 2.8) ** 1.4
            col = mix3(col, ph.C_CONCRETE_STAIN, 0.36 * t)
    # Darken recessed coffer pockets underneath
    if gy < 0.58 and ny < -0.5:
        col = mul3(col, 0.72)
    # Runoff lip stain under the scupper mouth
    if gz > 3.6 and abs(gx - 2.6) < 0.6 and gy < 0.9:
        col = mix3(col, ph.C_CONCRETE_STAIN, 0.48)
    return col


def build():
    ph.setup_slots()
    root = common.empty("RoofSlab")
    conc = Part("RoofSlabConcrete")
    steel = Part("RoofSlabSteel")

    # Upper deck slab (y = 0.58..1.0 m, chamfered outer edges)
    cbox(conc, "concrete", (W, 0.42, D), (0.0, 0.79, 0.0), ph.C_CONCRETE_LT, ch=0.045)
    # Outer perimeter edge beam (y = 0.0..0.60 m, leaves recessed 2x2 coffer ceiling!)
    bw = 0.68
    for sx in (-1.0, 1.0):
        cbox(conc, "concrete", (bw, 0.60, D), (sx * (W * 0.5 - bw * 0.5), 0.30, 0.0), ph.C_CONCRETE, ch=0.04)
    for sz in (-1.0, 1.0):
        cbox(conc, "concrete", (W - 2 * bw, 0.60, bw), (0.0, 0.30, sz * (D * 0.5 - bw * 0.5)), ph.C_CONCRETE, ch=0.04)
    # Central cross ribs forming the 2x2 coffer bays
    cbox(conc, "concrete", (0.48, 0.56, D - 2 * bw), (0.0, 0.32, 0.0), ph.C_CONCRETE_DK, ch=0.035)
    cbox(conc, "concrete", (W - 2 * bw, 0.56, 0.48), (0.0, 0.32, 0.0), ph.C_CONCRETE_DK, ch=0.035)
    # Haunched coffer fillet corner pads inside each of the 4 pockets
    for cx in (-1.75, 1.75):
        for cz in (-1.75, 1.75):
            cbox(conc, "concrete", (2.82, 0.10, 2.82), (cx, 0.55, cz), ph.C_CONCRETE_DK, ch=0.025)

    # Subtle weathered gravel-stop curb rim along +X / -X edges & scupper spout on +Z edge
    for sx in (-1.0, 1.0):
        cbox(conc, "concrete", (0.24, 0.08, D - 0.4), (sx * (W * 0.5 - 0.14), 1.02, 0.0), ph.C_CONCRETE_DK, ch=0.015)
    # Cast-in steel drainage scupper chute at (2.6, 0.90, +4.0)
    cbox(steel, "steel", (0.46, 0.16, 0.28), (2.6, 0.90, D * 0.5 - 0.02), ph.C_RUST, ch=0.015)
    cbox(steel, "steel", (0.34, 0.10, 0.14), (2.6, 0.87, D * 0.5 + 0.10), ph.C_STEEL_DK, ch=0.01)

    # Four cast-in steel lifting lugs on top corners + corner edge tie plates
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            lx, lz = sx * (W * 0.5 - 0.55), sz * (D * 0.5 - 0.55)
            cbox(steel, "steel", (0.38, 0.04, 0.38), (lx, 1.02, lz), ph.C_STEEL_DK, ch=0.008)
            steel.ring("steel", 0.06, 0.12, 0.05, segs=10, loc=ph.g(lx, 1.09, lz), rot=(math.pi / 2, 0, math.pi / 4), color=ph.C_RUST)
            for bx in (-0.12, 0.12):
                gbolt(steel, "steel", (lx + bx, 1.04, lz), (0, 1, 0), r=0.025, h=0.025)
        # Side edge bolted tie plate for bay-to-bay joining
        cbox(steel, "steel", (0.64, 0.34, 0.06), (sx * 2.0, 0.32, D * 0.5 + 0.01), ph.C_STEEL, ch=0.01)
        cbox(steel, "steel", (0.64, 0.34, 0.06), (sx * 2.0, 0.32, -D * 0.5 - 0.01), ph.C_STEEL, ch=0.01)
        for bx in (-0.20, 0.20):
            gbolt(steel, "steel", (sx * 2.0 + bx, 0.32, D * 0.5 + 0.04), (0, 0, 1), r=0.028, h=0.025)
            gbolt(steel, "steel", (sx * 2.0 + bx, 0.32, -D * 0.5 - 0.04), (0, 0, -1), r=0.028, h=0.025)

    # Keep top flat inside exact 8 x 1 x 8 envelope (lugs/scupper protrude <=0.14 m)
    ph.paint_height_weather(conc, tide=0.0, stain_fn=slab_stain)
    ph.paint_height_weather(steel, tide=0.0)
    ph.finish_part(conc, parent=root)
    ph.finish_part(steel, parent=root)
    ph.check_and_export(root, "ph_roof_slab", max_tris=16000, max_draws=3)


if __name__ == "__main__":
    build()
