"""Dam Warden piece #8: dw_count_box.glb (14 x 4 x 1 m).

Three big signal lamps in a riveted iron housing with overhanging visor hoods so they read
against a bright dam in noon light and through spray. Lenses 3.4 m across at x = -4.2, 0, +4.2,
facing -Z toward the player.

Pivot: centre (0, 0, 0).
Nodes: Box, Lens_1, Lens_2, Lens_3.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/dw_count_box.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _dw_common as dw  # noqa: E402
from _dw_common import Part, cbox, ring_z, cyl_z, domed_lens_z, hex_bolt_g  # noqa: E402
import common  # noqa: E402

WIDTH = 14.0
HEIGHT = 4.0
DEPTH = 1.0
LENS_XS = (-4.2, 0.0, 4.2)
LENS_R = 1.70  # 3.4 m diameter exact


def build():
    dw.setup_dw_slots()
    root = common.empty("dw_count_box")
    box = Part("Box")

    # Main riveted iron housing body tucked toward +Z so hoods & convex lenses fit cleanly inside 1.0 m depth
    cbox(box, "sluice_iron", (WIDTH, 3.84, 0.56), (0.0, 0.0, 0.22), dw.C_IRON, ch=0.05)
    # Top & bottom structural lip flanges reaching exact Y = +-2.0 m (14.0 x 4.0 m silhouette!)
    cbox(box, "sluice_iron", (WIDTH - 0.12, 0.22, 0.72), (0.0, 1.89, 0.14), dw.C_IRON_DK, ch=0.03)
    cbox(box, "sluice_iron", (WIDTH - 0.12, 0.22, 0.68), (0.0, -1.89, 0.16), dw.C_IRON_DK, ch=0.03)
    # Spillway teal painted fascia trim bars flanking between lenses
    for sx in (-2.1, 2.1):
        cbox(box, "sluice_iron", (0.58, 3.56, 0.16), (sx, 0.0, -0.06), dw.C_TEAL, ch=0.02)
    # Heavy vertical end cheek gussets at x = +-6.86 m
    for sx in (-1.0, 1.0):
        cbox(box, "sluice_iron", (0.34, 3.92, 0.80), (sx * 6.83, 0.0, 0.10), dw.C_IRON_DK, ch=0.03)
        # Rear mounting ear brackets (+Z face)
        cbox(box, "sluice_iron", (0.60, 2.60, 0.14), (sx * 5.80, 0.0, 0.43), dw.C_IRON_DK, ch=0.02)

    # Three massive aperture bezels + yellow enamel inner collar + overhanging noon-sun visor hoods
    for lx in LENS_XS:
        # Outer dark iron bezel ring (high contrast border so lit glass pops against noon concrete!)
        ring_z(box, "sluice_iron", LENS_R - 0.06, LENS_R + 0.26, 0.36, segs=28,
               at_g=(lx, 0.0, -0.06), color=dw.C_IRON_DK)
        # Thin yellow enamel painted inner rim accent
        ring_z(box, "sluice_iron", LENS_R - 0.08, LENS_R + 0.08, 0.20, segs=28,
               at_g=(lx, 0.0, -0.14), color=dw.C_YELLOW)
        # Overhanging curved visor hood spanning upper 165 deg out to z = -0.50 m (exact 1.0 m total depth!)
        ring_z(box, "sluice_iron", LENS_R + 0.06, LENS_R + 0.24, 0.46, segs=18,
               at_g=(lx, 0.0, -0.27), arc=(math.pi * 0.08, math.pi * 0.92), color=dw.C_IRON_DK)
        # Top rivets along outer bezel frame
        for k in range(6):
            a = math.pi * 0.16 + k * math.pi * 0.68 / 5.0
            hex_bolt_g(box, "sluice_iron", (lx + math.cos(a) * 1.84, math.sin(a) * 1.84, -0.24),
                       (0.0, 0.0, -1.0), r=0.065, h=0.055, color=dw.C_RUST if k % 2 else dw.C_IRON_BRIGHT)
        # Side mounting studs on bottom corners
        for sx in (-1.0, 1.0):
            hex_bolt_g(box, "sluice_iron", (lx + sx * 1.66, -1.56, -0.08),
                       (0.0, 0.0, -1.0), r=0.07, h=0.05, color=dw.C_IRON_DK)

    # Separate lit signal lens nodes facing -Z (diameter 3.4 m exact!)
    lenses = []
    for idx, lx in enumerate(LENS_XS, start=1):
        lp = Part(f"Lens_{idx}")
        # Build centered at lx so node geometry stays cleanly around its own lens centre?
        # Keep pivot at root (0,0,0) matching brief "Pivot at the centre" of the count box.
        lens_tmp = Part(f"_tmp_{idx}")
        domed_lens_z(lens_tmp, "dw_count_glass", LENS_R, 0.02, -0.44, segs=28, rings=3, sign_z=-1.0)
        # Shift verts by +lx in Godot X (same in Blender X!)
        for v in lens_tmp.bm.verts:
            v.co.x += lx
        lp.bm = lens_tmp.bm
        lp.col = lens_tmp.col
        lp.slots = lens_tmp.slots
        lenses.append(lp)

    dw.finish_dw(box, (0.0, 0.0, 0.0), parent=root, rust_strength=0.26, stain_below_y=0.0)
    for lp in lenses:
        dw.finish_dw(lp, (0.0, 0.0, 0.0), parent=root, weather=False)

    # 4 required named nodes -> minimum 4 surfaces (documented exception in registry.d/warden_parts.json).
    dw.export_dw(root, "dw_count_box", max_tris=5000, max_draws=4)


if __name__ == "__main__":
    build()
