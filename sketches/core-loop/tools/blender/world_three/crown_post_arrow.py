"""Crown Warden piece: crown_post_arrow.glb (7 x 4 x 0.65 m).

A maritime storm signal hoisted round the post the player must reach: a big V of canvas
on a lashed spar frame pointing DOWN (-Y), with a cord of lamp bulbs along its edge.

Pivot: centre (0, 0, 0), faces +Z.
Nodes: Frame, Sail, Bulbs.
Budget: <= 5,000 tris, <= 3 draws.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_three/crown_post_arrow.py
"""
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, g  # noqa: E402
import common  # noqa: E402


def _add_v_canvas(part, z_mid=0.0, thick=0.22):
    """Single closed manifold V-shaped sailcloth chevron pointing strictly DOWN (-Y)."""
    hz = thick * 0.5
    # Clean 10-vertex symmetric V using two parallel color bands (outer cream, inner rust)
    out_pts = [(-3.18, 1.72), (0.0, -1.72), (3.18, 1.72)]
    mid_pts = [(-2.53, 1.72), (0.0, -1.02), (2.53, 1.72)]
    in_pts = [(-1.88, 1.72), (0.0, -0.34), (1.88, 1.72)]
    ov_f = [part.bm.verts.new(Vector(g(x, y, z_mid + hz))) for x, y in out_pts]
    mv_f = [part.bm.verts.new(Vector(g(x, y, z_mid + hz))) for x, y in mid_pts]
    iv_f = [part.bm.verts.new(Vector(g(x, y, z_mid + hz))) for x, y in in_pts]
    ov_b = [part.bm.verts.new(Vector(g(x, y, z_mid - hz))) for x, y in out_pts]
    mv_b = [part.bm.verts.new(Vector(g(x, y, z_mid - hz))) for x, y in mid_pts]
    iv_b = [part.bm.verts.new(Vector(g(x, y, z_mid - hz))) for x, y in in_pts]
    for i in (0, 1):
        # Outer cream wing band
        fo = part.bm.faces.new((ov_f[i], ov_f[i + 1], mv_f[i + 1], mv_f[i]))
        bo = part.bm.faces.new((ov_b[i + 1], ov_b[i], mv_b[i], mv_b[i + 1]))
        part.paint([fo, bo], "canvas", w3.C_CANVAS)
        # Inner weathered ochre chevron band (no candy red stripe!)
        fi = part.bm.faces.new((mv_f[i], mv_f[i + 1], iv_f[i + 1], iv_f[i]))
        bi = part.bm.faces.new((mv_b[i + 1], mv_b[i], iv_b[i], iv_b[i + 1]))
        part.paint([fi, bi], "canvas", w3.C_HD_CANVAS_OCHRE)
    # Perimeter edge loop (8 segments closed watertight)
    ring_f = [ov_f[0], ov_f[1], ov_f[2], mv_f[2], iv_f[2], iv_f[1], iv_f[0], mv_f[0]]
    ring_b = [ov_b[0], ov_b[1], ov_b[2], mv_b[2], iv_b[2], iv_b[1], iv_b[0], mv_b[0]]
    n = len(ring_f)
    for i in range(n):
        j = (i + 1) % n
        fs = part.bm.faces.new((ring_b[i], ring_b[j], ring_f[j], ring_f[i]))
        part.paint([fs], "canvas", w3.C_CANVAS_DK)


def build():
    w3.setup_w3_slots()
    root = common.empty("crown_post_arrow")

    frame = Part("Frame")
    # Heavy outer V spars reaching exact 7.0 m width (x in [-3.5, +3.5]) and 4.0 m height (y in [-2.0, +2.0])!
    # Forged cast_bronze marine storm frame: 1 draw total, zero wood grain conflict (L36), crisp vs pale sky & sail.
    gbeam(frame, "cast_bronze", (-3.38, 1.84, 0.0), (0.0, -1.84, 0.0), 0.28, w3.C_BRONZE_DK, h=0.34)
    gbeam(frame, "cast_bronze", (3.38, 1.84, 0.0), (0.0, -1.84, 0.0), 0.28, w3.C_BRONZE_DK, h=0.34)
    # Upper inner cross-spar spreader holding the V rigid in gale winds
    gbeam(frame, "cast_bronze", (-2.42, 1.04, 0.0), (2.42, 1.04, 0.0), 0.22, w3.C_BRONZE, h=0.28)
    # Vertical king-post spine anchoring the notch to the spreader
    gbeam(frame, "cast_bronze", (0.0, 1.12, 0.0), (0.0, -1.84, 0.0), 0.24, w3.C_BRONZE_DK, h=0.30)
    # Sleek bronze wingtip ferrules reaching exact x = +-3.50 m, y = +2.00 m
    for sx in (-1.0, 1.0):
        cbox(frame, "cast_bronze", (0.28, 0.28, 0.38), (sx * 3.36, 1.86, 0.0), w3.C_VERDIGRIS, ch=0.025)
    # Bottom tip ferrule reaching y = -2.00 m exact
    cbox(frame, "cast_bronze", (0.34, 0.28, 0.38), (0.0, -1.86, 0.0), w3.C_VERDIGRIS, ch=0.025)

    sail = Part("Sail")
    _add_v_canvas(sail, z_mid=0.0, thick=0.22)

    bulbs = Part("Bulbs")
    # String of 11 glowing storm bulbs mounted along the +Z front edge of the V (total depth 0.65 m exact!)
    for sgn in (-1.0, 1.0):
        for i in range(1, 6):
            t = i / 5.5
            bx = sgn * 3.30 * (1.0 - t)
            by = 1.78 * (1.0 - t) + (-1.74) * t
            # Embedded cleanly into front face of outer spar (z in [+0.05, +0.325])
            bulbs.ico("lamp", 0.14, subdiv=1, loc=g(bx, by, 0.185), scale=(1.0, 1.0, 1.0))
    # Bright apex bulb right at bottom tip facing +Z
    bulbs.ico("lamp", 0.16, subdiv=1, loc=g(0.0, -1.78, 0.165), scale=(1.0, 1.0, 1.0))
    # Matching back bulb row (-Z) so arrow still reads when camera passes behind it
    for sgn in (-1.0, 1.0):
        for i in (2, 4):
            t = i / 5.5
            bx = sgn * 3.30 * (1.0 - t)
            by = 1.78 * (1.0 - t) + (-1.74) * t
            bulbs.ico("lamp", 0.13, subdiv=1, loc=g(bx, by, -0.195), scale=(1.0, 1.0, 1.0))

    w3.finish_pivot(frame, (0.0, 0.0, 0.0), parent=root, weather=True)
    w3.finish_pivot(sail, (0.0, 0.0, 0.0), parent=root, weather=True)
    w3.finish_pivot(bulbs, (0.0, 0.0, 0.0), parent=root, weather=False)

    w3.export_w3(root, "crown_post_arrow", max_tris=5000, max_draws=3)


if __name__ == "__main__":
    build()
