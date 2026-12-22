"""Dam Warden pieces #10 & #11: dw_timber.glb & dw_timber_broken.glb (15 x 1.8 x 1.8 m).

dw_timber: squared heavy dam stop-log beam (15 m along X) with two iron lifting dogs
wrapped cleanly around it at x = -5.4 and +5.4 m. Pivot: centre (0, 0, 0).
Budget: <= 800 tris, <= 2 draws.

dw_timber_broken: same squared log split into three 5 m nodes (`Third_1`, `Third_2`,
`Third_3`), each with its OWN centre pivot (at x = -5, 0, +5), jagged long wooden splinters
at the breaks, and iron dogs retained on Third_1 and Third_3.
3 nodes -> 3 draws (documented exception in registry.d/warden_parts.json).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/dw_timber.py
"""
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _dw_common as dw  # noqa: E402
from _dw_common import Part, cbox, g, gbeam  # noqa: E402
import common  # noqa: E402


def _add_iron_dog(part, cx, color=dw.C_IRON_DK):
    """Heavy iron binding strap collar + top lifting loop dog wrapped around the beam at x=cx."""
    # Wrap band around 1.64 m beam so outer reaches 1.80 m height/depth!
    cbox(part, "sluice_iron", (0.42, 1.72, 1.72), (cx, 0.0, 0.0), color, ch=0.025)
    # Raised dog staple ear on top edge (reaching y = +0.90 -> total height 1.80 m!)
    cbox(part, "sluice_iron", (0.28, 0.14, 0.48), (cx, 0.83, 0.0), dw.C_IRON_BRIGHT, ch=0.015)


def _add_splinters(part, x_face, sign_x, seed_offset=0):
    """Three jagged tapered wooden splinters jutting outward along sign_x * X from a broken log face."""
    specs = [
        (0.0, 0.28, 0.34, 0.82, 0.48),
        (0.36, -0.34, 0.28, 0.62, 0.36),
        (-0.34, -0.22, 0.30, 0.56, 0.42),
    ]
    for i, (oy, oz, sy, length, sz) in enumerate(specs):
        p0 = (x_face - sign_x * 0.25, oy, oz)
        p1 = (x_face + sign_x * length, oy * 1.15, oz * 0.92)
        gbeam(part, "timber_beam", p0, p1, sz, dw.C_TIMBER_DRY if i == 0 else dw.C_TIMBER_MID, h=sy)


def build_whole():
    dw.setup_dw_slots()
    root = common.empty("dw_timber")
    p = Part("Timber")

    # Main squared redwood timber beam (15.0 x 1.60 x 1.60 m; dogs reach full 1.80 m!)
    cbox(p, "timber_beam", (15.0, 1.60, 1.60), (0.0, 0.0, 0.0), dw.C_TIMBER_MID, ch=0.05)
    # Slight iron end ferrules so the log looks like a working dam stop-log
    for sx in (-1.0, 1.0):
        cbox(p, "sluice_iron", (0.28, 1.68, 1.68), (sx * 7.36, 0.0, 0.0), dw.C_IRON_DK, ch=0.025)
    # Two required iron dogs at x = -5.4 and +5.4 m!
    for dx in (-5.4, 5.4):
        _add_iron_dog(p, dx)

    dw.finish_dw(p, (0.0, 0.0, 0.0), parent=root, rust_strength=0.22)
    dw.export_dw(root, "dw_timber", max_tris=800, max_draws=2)


def build_broken():
    dw.setup_dw_slots()
    root = common.empty("dw_timber_broken")

    # Third_1: left 5 m chunk (x in [-7.5, -2.5], pivot at its own centre (-5.0, 0, 0))
    t1 = Part("Third_1")
    cbox(t1, "timber_beam", (4.70, 1.60, 1.60), (-5.15, 0.0, 0.0), dw.C_TIMBER_MID, ch=0.04)
    _add_splinters(t1, -2.85, +1.0)
    # Iron dog collar represented on Third_1 in darker timber/iron-stained band? Wait: keeping
    # 1 draw per node keeps dw_timber_broken at 3 draws total (exact 1 per node)!
    cbox(t1, "timber_beam", (0.42, 1.78, 1.78), (-5.4, 0.0, 0.0), dw.C_IRON_DK, ch=0.02)
    cbox(t1, "timber_beam", (0.26, 1.66, 1.66), (-7.37, 0.0, 0.0), dw.C_IRON_DK, ch=0.02)

    # Third_2: centre 5 m chunk (x in [-2.5, +2.5], pivot at (0.0, 0, 0))
    t2 = Part("Third_2")
    cbox(t2, "timber_beam", (4.20, 1.60, 1.60), (0.0, 0.0, 0.0), dw.C_TIMBER_WET, ch=0.04)
    _add_splinters(t2, -2.05, -1.0)
    _add_splinters(t2, 2.05, +1.0)

    # Third_3: right 5 m chunk (x in [+2.5, +7.5], pivot at (+5.0, 0, 0))
    t3 = Part("Third_3")
    cbox(t3, "timber_beam", (4.70, 1.60, 1.60), (5.15, 0.0, 0.0), dw.C_TIMBER_MID, ch=0.04)
    _add_splinters(t3, 2.85, -1.0)
    cbox(t3, "timber_beam", (0.42, 1.78, 1.78), (5.4, 0.0, 0.0), dw.C_IRON_DK, ch=0.02)
    cbox(t3, "timber_beam", (0.26, 1.66, 1.66), (7.37, 0.0, 0.0), dw.C_IRON_DK, ch=0.02)

    # Each Third_* gets its own centre pivot!
    dw.finish_dw(t1, (-5.0, 0.0, 0.0), parent=root, rust_strength=0.22)
    dw.finish_dw(t2, (0.0, 0.0, 0.0), parent=root, rust_strength=0.22)
    dw.finish_dw(t3, (5.0, 0.0, 0.0), parent=root, rust_strength=0.22)
    dw.export_dw(root, "dw_timber_broken", max_tris=800, max_draws=3)


if __name__ == "__main__":
    build_whole()
    build_broken()
