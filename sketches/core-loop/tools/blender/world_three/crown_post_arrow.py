"""Crown Warden piece: crown_post_arrow.glb (7.0 x 4.0 x 0.65 m).

A blackened forged-iron downward arrow/bolt frame hung above the active goal post:
- Broad top shoulders tapering sharply to ONE unmistakable downward point at y = -2.0 m
  (no zigzag, no sailcloth, no candy stripe!).
- `Frame`: forged blackened iron (`worn_iron`) with riveted gussets, cross-bracing, top
  hanging shackles, and worn bright iron chamfers (keeps its glTF BaseMaterial3D).
- `Bulbs`: wide 0.34 m beveled luminous edge bands mounted on BOTH front (+Z) AND back (-Z)
  faces so the player reads "come here" from behind at 13+ m (Crown builder replaces its
  material with flat unshaded ice-blue / pale-yellow).
- Zero `Sail` node (dropped per Crown builder).

Pivot: centre (0, 0, 0), faces +Z, tip at y = -2.0 m exact.
Budget: <= 5,000 tris, <= 2 draws.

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


def _add_wedge_iron(part, z_mid=0.0, thick=0.28):
    """Heavy blackened forged-iron downward arrowhead core with worn chamfered shoulders."""
    hz = thick * 0.5
    # Outer broad downward wedge silhouette (7.0 m wide? leave 0.14 m for forged edge rims -> 6.72 m)
    pts = [
        (-3.28, 1.88),
        (3.28, 1.88),
        (1.62, 0.25),
        (0.0, -1.94),
        (-1.62, 0.25),
    ]
    # Inner cutout window so the iron reads as rigged forged metalwork, not a solid cartoon triangle
    in_pts = [
        (-1.72, 1.24),
        (1.72, 1.24),
        (0.88, 0.34),
        (0.0, -0.68),
        (-0.88, 0.34),
    ]
    ov_f = [part.bm.verts.new(Vector(g(x, y, z_mid + hz))) for x, y in pts]
    iv_f = [part.bm.verts.new(Vector(g(x, y, z_mid + hz))) for x, y in in_pts]
    ov_b = [part.bm.verts.new(Vector(g(x, y, z_mid - hz))) for x, y in pts]
    iv_b = [part.bm.verts.new(Vector(g(x, y, z_mid - hz))) for x, y in in_pts]
    n = len(pts)
    for i in range(n):
        j = (i + 1) % n
        ff = part.bm.faces.new((ov_f[i], ov_f[j], iv_f[j], iv_f[i]))
        fb = part.bm.faces.new((ov_b[j], ov_b[i], iv_b[i], iv_b[j]))
        fo = part.bm.faces.new((ov_b[i], ov_b[j], ov_f[j], ov_f[i]))
        fi = part.bm.faces.new((iv_f[i], iv_f[j], iv_b[j], iv_b[i]))
        # Blackened forged iron body with slightly lifted worn outer edges
        part.paint([ff, fb], "worn_iron", w3.C_HD_IRON_DK)
        part.paint([fo], "worn_iron", w3.C_HD_IRON_HI)
        part.paint([fi], "worn_iron", w3.C_HD_IRON)


def _add_edge_band(part, a_xy, b_xy, z_pos, half_w=0.17, depth=0.10):
    """Wide 0.34 m flat-faced glowing band following edge a_xy -> b_xy at z_pos."""
    ax, ay = a_xy
    bx, by = b_xy
    dx, dy = bx - ax, by - ay
    ln = max((dx * dx + dy * dy) ** 0.5, 1e-4)
    nx, ny = -dy / ln * half_w, dx / ln * half_w
    hz = depth * 0.5
    p_f = [
        (ax - nx, ay - ny, z_pos + hz),
        (bx - nx, by - ny, z_pos + hz),
        (bx + nx, by + ny, z_pos + hz),
        (ax + nx, ay + ny, z_pos + hz),
    ]
    p_b = [
        (ax - nx, ay - ny, z_pos - hz),
        (bx - nx, by - ny, z_pos - hz),
        (bx + nx, by + ny, z_pos - hz),
        (ax + nx, ay + ny, z_pos - hz),
    ]
    vf = [part.bm.verts.new(Vector(g(*pt))) for pt in p_f]
    vb = [part.bm.verts.new(Vector(g(*pt))) for pt in p_b]
    faces = [
        part.bm.faces.new((vf[0], vf[1], vf[2], vf[3])),
        part.bm.faces.new((vb[3], vb[2], vb[1], vb[0])),
        part.bm.faces.new((vb[0], vb[1], vf[1], vf[0])),
        part.bm.faces.new((vb[1], vb[2], vf[2], vf[1])),
        part.bm.faces.new((vb[2], vb[3], vf[3], vf[2])),
        part.bm.faces.new((vb[3], vb[0], vf[0], vf[3])),
    ]
    part.paint(faces, "lamp", (0.98, 0.96, 0.90))


def build():
    w3.setup_w3_slots()
    root = common.empty("crown_post_arrow")

    frame = Part("Frame")
    _add_wedge_iron(frame, z_mid=0.0, thick=0.28)
    # Heavy forged top beam, central spine rib & cross-ties (worn bright edges)
    cbox(frame, "worn_iron", (7.00, 0.24, 0.36), (0.0, 1.88, 0.0), w3.C_HD_IRON, ch=0.025)
    gbeam(frame, "worn_iron", (0.0, 1.88, 0.0), (0.0, -1.96, 0.0), 0.22, w3.C_HD_IRON_DK, h=0.34)
    gbeam(frame, "worn_iron", (-1.85, 0.65, 0.0), (1.85, 0.65, 0.0), 0.16, w3.C_HD_IRON, h=0.30)
    # Reinforced forged downward tip shoe touching exact y = -2.00 m
    cbox(frame, "worn_iron", (0.34, 0.28, 0.38), (0.0, -1.86, 0.0), w3.C_HD_IRON_HI, ch=0.02)
    # Hanging iron shoulder shackles & forged rivet bosses along upper rim
    for sx in (-2.45, 2.45):
        cbox(frame, "worn_iron", (0.30, 0.26, 0.38), (sx, 1.87, 0.0), w3.C_HD_IRON_HI, ch=0.02)
    for rx in (-2.9, -1.4, 0.0, 1.4, 2.9):
        cbox(frame, "worn_iron", (0.14, 0.14, 0.38), (rx, 1.88, 0.0), w3.C_HD_IRON_HI, ch=0.015)

    # Bulbs: wide 0.34 m luminous bands on BOTH front (+Z = +0.265) AND back (-Z = -0.265) -> exact 0.63 m depth!
    bulbs = Part("Bulbs")
    for z_s in (-0.24, 0.24):
        _add_edge_band(bulbs, (-3.16, 1.68), (-0.08, -1.78), z_s, half_w=0.17, depth=0.12)
        _add_edge_band(bulbs, (3.16, 1.68), (0.08, -1.78), z_s, half_w=0.17, depth=0.12)
        _add_edge_band(bulbs, (-3.12, 1.68), (3.12, 1.68), z_s, half_w=0.15, depth=0.12)

    w3.finish_pivot(frame, (0.0, 0.0, 0.0), parent=root, weather=True)
    w3.finish_pivot(bulbs, (0.0, 0.0, 0.0), parent=root, weather=False)
    return root


def main():
    w3.export_w3(build(), "crown_post_arrow", max_tris=5000, max_draws=2)


if __name__ == "__main__":
    main()
