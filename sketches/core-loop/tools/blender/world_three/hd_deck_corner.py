"""Highdraft kit piece: hd_deck_corner. The corner between two hd_deck_edge pieces round a hole.

The solid deck cuts each corner of a hole at a slant. These boards lie on it: they run along the slant, start exactly
at the lip and end mitred against the ends and in line with the backs of the two edges beside them.
x runs along the slant, +z points over the hole, the lip is at z = 0 and the top of the boards at y = 0.

Outputs:
  assets/models/world_three/hd_deck_corner.glb
"""
import math
import os
import sys

import bmesh

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam  # noqa: E402
import common  # noqa: E402

# Metres from the middle of the hole, along either side: where the slant leaves the lip, where the edge pieces end,
# and how far the boards reach back.
LIP = (14.0, 10.0)
ENDS = 10.03
BACK = 16.4
BOARD = 0.39
PITCH = 0.44
THICK = 0.22


def _clip(poly, nx, nz, most):
    """Keeps the part of a convex outline where nx * x + nz * z <= most."""
    out = []
    for i, a in enumerate(poly):
        b = poly[(i + 1) % len(poly)]
        da, db = nx * a[0] + nz * a[1] - most, nx * b[0] + nz * b[1] - most
        if da <= 0.0:
            out.append(a)
        if da * db < 0.0:
            t = da / (da - db)
            out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    return out


def _outline(front, back):
    s = math.sqrt(0.5)
    lip = (LIP[0] + LIP[1]) * s
    poly = [(-9.0, front), (9.0, front), (9.0, back), (-9.0, back)]
    for side in (-1.0, 1.0):
        # One side of the hole lies at (lip - z) * s + side * x * s from its middle, the other at the mirror of it.
        poly = _clip(poly, side * s, -s, BACK - lip * s)
        poly = _clip(poly, side * s, s, lip * s - ENDS)
    return poly


def _board(p, poly, color):
    sub = bmesh.new()
    low = [sub.verts.new(w3.g(x, -THICK, z)) for x, z in poly]
    top = [sub.verts.new(w3.g(x, 0.0, z)) for x, z in poly]
    sub.faces.new(low)
    sub.faces.new(list(reversed(top)))
    for i in range(len(poly)):
        j = (i + 1) % len(poly)
        sub.faces.new((low[i], top[i], top[j], low[j]))
    bmesh.ops.recalc_face_normals(sub, faces=sub.faces[:])
    bmesh.ops.bevel(sub, geom=list(sub.edges), offset=0.022, segments=1, affect="EDGES", clamp_overlap=True)
    kept = {v: p.bm.verts.new(v.co) for v in sub.verts}
    faces = [p.bm.faces.new([kept[v] for v in f.verts]) for f in sub.faces]
    sub.free()
    p.paint(faces, "ash_planks", color)


def build():
    w3.setup_w3_slots()
    root = common.empty("hd_deck_corner")
    base = Part("DeckCorner")
    tones = [w3.C_HD_WOOD, w3.C_HD_WOOD_DK, w3.C_HD_WOOD_LT, w3.C_HD_WOOD_DK, w3.C_HD_WOOD, w3.C_HD_WOOD_NEW]
    front, i = 0.0, 0
    while True:
        poly = _outline(front - BOARD, front)
        if len(poly) < 3 or max(x for x, _ in poly) < 0.35:
            break
        _board(base, poly, tones[i % len(tones)])
        front -= PITCH
        i += 1
    # The beam under the lip. It is hardly seen, so it shares the finish of the boards.
    cbox(base, "ash_planks", (5.3, 0.46, 0.34), (0.0, -0.45, -0.17), w3.C_HD_WOOD_DK, ch=0.03)
    # Bearers across all of the boards, sunk into the deck.
    for x, long in ((-2.45, 3.1), (0.0, 5.7), (2.45, 3.1)):
        cbox(base, "ash_planks", (0.24, 0.26, long), (x, -THICK - 0.12, -0.2 - long * 0.5), w3.C_HD_WOOD_DK, ch=0.02)
    # Two straps that hold the boards together.
    for x in (-1.75, 1.75):
        cbox(base, "cast_bronze", (0.17, 0.05, 3.0), (x, 0.008, -1.56), w3.C_HD_IRON, ch=0.012)
        cbox(base, "cast_bronze", (0.17, 0.62, 0.05), (x, -0.29, 0.012), w3.C_HD_IRON, ch=0.012)
        for k in range(4):
            w3.hex_bolt(base, "cast_bronze", (x, 0.033, -0.2 - k * 2 * PITCH), (0, 1, 0), r=0.045, color=w3.C_HD_IRON_HI)
    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    return root


def main():
    w3.export_w3(build(), "hd_deck_corner", max_tris=3000, max_draws=2)


if __name__ == "__main__":
    main()
