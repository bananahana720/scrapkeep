"""Powerhouse tall steel industrial window family (6 x 12 x 0.3 m).

- ph_steel_window.glb (park_large, 2 draws: teal_paint + window_glass):
  Deep steel channel outer frame with sloped sill & drip lip, central vertical T-mullion,
  3 horizontal transoms forming a 2x4 grid (8 panes), thin recessed glazing muntins,
  olive-grey putty fillets & rust streaks at every corner.
  6 panes present (several with jagged crack cutouts / missing corner shards), 2 missing.
- ph_steel_window_broken.glb (park_large, 2 draws: teal_paint + window_glass):
  Outer jambs remain anchored in concrete while the central mullion and inner transoms
  are bent violently OUTWARD (+Z, the way the ball went), with jagged glass stubs clinging
  to the corner putty beads.
- ph_steel_window_panes.glb (chunk, 8 draws: Pane_0..Pane_7):
  8 distinct jagged thick wired-glass pane fragment clusters with putty edges.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/ph_steel_window.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _ph_common as ph  # noqa: E402
from _ph_common import Part, cbox, gbox, gbeam, hn, mix3, mul3  # noqa: E402
import common  # noqa: E402

W = 6.0
H = 12.0
D = 0.30
FRAME_T = 0.24
PANE_COLS = 2
PANE_ROWS = 4
PANE_W = (W - FRAME_T * 2 - 0.14) / PANE_COLS  # ~2.69 m
PANE_H = (H - FRAME_T * 2 - 0.14 * 3) / PANE_ROWS  # ~2.775 m
GLASS_T = 0.032


def corner_rust_stain(col, gx, gy, gz, nx, ny, nz):
    # Subtle rust bleeding outward from transom/mullion intersections & sill corners
    for ry in (0.24, 3.0, 6.0, 9.0, 11.76):
        for rx in (-2.85, 0.0, 2.85):
            d = math.sqrt((gx - rx) ** 2 + (gy - ry) ** 2)
            if d < 0.65:
                t = (1.0 - d / 0.65) ** 1.5
                col = mix3(col, ph.C_RUST, 0.58 * t)
            # Short drip tail right below corner joint
            if abs(gx - rx) < 0.18 and ry - 0.85 < gy < ry:
                t = (gy - (ry - 0.85)) / 0.85
                col = mix3(col, ph.C_RUST_DK, 0.35 * t)
    return col


def _pane_rect(col_i, row_i):
    x0 = -W * 0.5 + FRAME_T + col_i * (PANE_W + 0.14)
    y0 = FRAME_T + row_i * (PANE_H + 0.14)
    return x0, x0 + PANE_W, y0, y0 + PANE_H


def _putty_corners(frame, x0, x1, y0, y1, z_off=0.0):
    """Olive-grey putty glazing beads packed inside each pane's four corners."""
    for px, sx in ((x0 + 0.055, 1), (x1 - 0.055, -1)):
        for py, sy in ((y0 + 0.055, 1), (y1 - 0.055, -1)):
            gbox(frame, "teal_paint", (0.14, 0.055, 0.085), (px + sx * 0.03, py, z_off), ph.C_PUTTY)
            gbox(frame, "teal_paint", (0.055, 0.14, 0.085), (px, py + sy * 0.03, z_off), ph.C_PUTTY)


def _glass_poly(glass, pts_xy, z_center=0.0, col=ph.C_GLASS, thick=GLASS_T, rot_mtx=None):
    """Extrude a 2D (x, y) Godot-plane glass polygon with thickness along local Z."""
    m = rot_mtx if rot_mtx is not None else common.mtx(ph.g(0, 0, z_center), (math.pi / 2, 0, 0))
    glass.prism("window_glass", pts_xy, thick, matrix=m, color=col, side_slot="window_glass", side_color=ph.C_GLASS_EDGE)


def build_whole():
    ph.setup_slots()
    root = common.empty("SteelWindow")
    frame = Part("WindowFrame")
    glass = Part("WindowGlass")

    # Outer deep steel channel frame (anchored at +-3.0, y=0..12, depth 0.30 m)
    for sx in (-1.0, 1.0):
        cbox(frame, "teal_paint", (FRAME_T, H, D), (sx * (W * 0.5 - FRAME_T * 0.5), H * 0.5, 0.0), ph.C_TEAL, ch=0.018)
    # Head header channel
    cbox(frame, "teal_paint", (W, FRAME_T, D), (0.0, H - FRAME_T * 0.5, 0.0), ph.C_TEAL, ch=0.018)
    # Sloped weathered sill with projecting drip nose
    cbox(frame, "teal_paint", (W, FRAME_T, D + 0.04), (0.0, FRAME_T * 0.5, 0.01), ph.C_TEAL_DK, ch=0.02)

    # Central vertical T-mullion (full height, deep flange)
    cbox(frame, "teal_paint", (0.14, H - FRAME_T * 2, D * 0.82), (0.0, H * 0.5, 0.0), ph.C_TEAL, ch=0.014)
    cbox(frame, "teal_paint", (0.22, H - FRAME_T * 2, 0.06), (0.0, H * 0.5, D * 0.36), ph.C_TEAL_DK, ch=0.008)

    # Three horizontal transoms dividing into 4 rows (8 panes total!)
    for r in range(1, PANE_ROWS):
        ty = FRAME_T + r * PANE_H + (r - 0.5) * 0.14
        cbox(frame, "teal_paint", (W - FRAME_T * 2, 0.14, D * 0.78), (0.0, ty, 0.0), ph.C_TEAL, ch=0.014)
        cbox(frame, "teal_paint", (W - FRAME_T * 2, 0.07, D * 0.90), (0.0, ty - 0.04, 0.01), ph.C_TEAL_DK, ch=0.008)

    # Secondary thin muntin glazing bars (2x2 sub-panes inside each main pane) + putty corners + glass
    # Pane states: (0,0) missing, (1,2) missing, (1,0) cracked corner, (0,2) cracked corner, others intact!
    missing = {(0, 0), (1, 2)}
    cracked = {(1, 0), (0, 2), (0, 3)}
    for ci in range(PANE_COLS):
        for ri in range(PANE_ROWS):
            x0, x1, y0, y1 = _pane_rect(ci, ri)
            cx, cy = 0.5 * (x0 + x1), 0.5 * (y0 + y1)
            # Thin interior muntin crossbars with real depth (0.09 m)
            gbox(frame, "teal_paint", (0.045, y1 - y0, 0.095), (cx, cy, -0.01), ph.C_TEAL_DK)
            gbox(frame, "teal_paint", (x1 - x0, 0.045, 0.095), (cx, cy, -0.01), ph.C_TEAL_DK)
            _putty_corners(frame, x0, x1, y0, y1, z_off=-0.015)

            if (ci, ri) in missing:
                # Tiny jagged leftover glass shards stuck inside two corners of the missing pane
                _glass_poly(glass, [(x0, y0), (x0 + 0.42, y0), (x0, y0 + 0.55)], z_center=-0.01)
                _glass_poly(glass, [(x1, y1), (x1 - 0.35, y1), (x1, y1 - 0.48)], z_center=-0.01)
            elif (ci, ri) in cracked:
                # Cracked pane with missing wedge corner AND subtle frost tint along edge
                _glass_poly(glass, [(x0, y0), (x1, y0), (x1, y1 - 0.65), (x1 - 0.55, y1), (x0, y1)], z_center=-0.01, col=ph.C_GLASS)
                _glass_poly(glass, [(x1 - 0.85, y1), (x1 - 0.48, y1 - 0.42), (x1, y1 - 0.62), (x1, y1 - 0.72), (x1 - 0.58, y1 - 0.48), (x1 - 0.92, y1)], z_center=0.002, col=ph.C_GLASS_EDGE, thick=0.018)
            else:
                _glass_poly(glass, [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], z_center=-0.01, col=mix3(ph.C_GLASS, ph.C_GLASS_DIRT, 0.14 if ri == 0 else 0.06))

    ph.paint_height_weather(frame, tide=0.75, stain_fn=corner_rust_stain)
    ph.finish_part(frame, parent=root)
    ph.finish_part(glass, parent=root)
    ph.check_and_export(root, "ph_steel_window", max_tris=16000, max_draws=3)


def build_broken():
    """Same frame left behind in the opening, violently bent OUTWARD (+Z, the way the ball went)."""
    ph.setup_slots()
    root = common.empty("SteelWindowBroken")
    frame = Part("WindowBrokenFrame")
    glass = Part("WindowBrokenGlass")

    # Outer jambs, head & sill remain anchored cleanly in concrete!
    for sx in (-1.0, 1.0):
        cbox(frame, "teal_paint", (FRAME_T, H, D), (sx * (W * 0.5 - FRAME_T * 0.5), H * 0.5, 0.0), ph.C_TEAL, ch=0.018)
    cbox(frame, "teal_paint", (W, FRAME_T, D), (0.0, H - FRAME_T * 0.5, 0.0), ph.C_TEAL, ch=0.018)
    cbox(frame, "teal_paint", (W, FRAME_T, D + 0.04), (0.0, FRAME_T * 0.5, 0.01), ph.C_TEAL_DK, ch=0.02)

    # Central mullion bowed OUTWARD (+Z) peaking at +1.28 m near ball impact height (y=4.8 m),
    # split with a violent kink in the middle!
    def bow_z(x, y):
        fx = max(0.0, 1.0 - (abs(x) / (W * 0.5 - FRAME_T)) ** 1.4)
        fy = max(0.0, 1.0 - ((y - 5.2) / 5.8) ** 2)
        return fx * fy * 1.32

    segs = 8
    y_pts = [FRAME_T + (H - FRAME_T * 2) * i / segs for i in range(segs + 1)]
    for i in range(segs):
        ya, yb = y_pts[i], y_pts[i + 1]
        za, zb = bow_z(0.0, ya), bow_z(0.0, yb)
        # Continuous bowed mullion with smooth impact bend outward (+Z), zero floating disconnection!
        gbeam(frame, "teal_paint", (0.0, ya, za), (0.0, yb, zb), 0.14, ph.C_TEAL, h=0.22)

    # Horizontal transoms peeled violently outward (+Z) — middle one snapped open with two bent ends!
    for r in range(1, PANE_ROWS):
        ty = FRAME_T + r * PANE_H + (r - 0.5) * 0.14
        if r == 2:
            # Middle transom snapped near x = 0, both halves anchored to outer jambs and flapping outward!
            gbeam(frame, "teal_paint", (-W * 0.5 + FRAME_T, ty, 0.0), (-0.52, ty + 0.16, 1.38), 0.14, ph.C_TEAL, h=0.20)
            gbeam(frame, "teal_paint", (W * 0.5 - FRAME_T, ty, 0.0), (0.48, ty - 0.14, 1.32), 0.14, ph.C_TEAL, h=0.20)
        else:
            x_pts = [-W * 0.5 + FRAME_T + (W - FRAME_T * 2) * k / 6.0 for k in range(7)]
            for k in range(6):
                xa, xb = x_pts[k], x_pts[k + 1]
                gbeam(frame, "teal_paint", (xa, ty, bow_z(xa, ty)), (xb, ty, bow_z(xb, ty)), 0.13, ph.C_TEAL, h=0.18)

    # Surviving bent muntin stub fragments anchored firmly INTO the outer jambs (overlap 0.06 m inside jamb face!)
    for sx in (-1.0, 1.0):
        jx = sx * (W * 0.5 - FRAME_T * 0.72)
        for ry, dz in ((1.6, 0.30), (4.5, 0.68), (7.6, 0.52), (10.3, 0.16)):
            gbeam(frame, "teal_paint", (jx, ry, 0.0), (jx - sx * 1.18, ry - 0.16, dz), 0.045, ph.C_TEAL_DK, h=0.085)

    # Putty & jagged triangular glass stubs clinging to the outer unbroken jambs/head/sill!
    for ci in range(PANE_COLS):
        for ri in range(PANE_ROWS):
            x0, x1, y0, y1 = _pane_rect(ci, ri)
            if ci == 0:
                _putty_corners(frame, x0, x0 + 0.4, y0, y1, z_off=0.0)
                _glass_poly(glass, [(x0, y0 + 0.1), (x0 + 0.48, y0 + 0.35), (x0, y0 + 0.92)], z_center=0.0, col=ph.C_GLASS_EDGE)
                if ri in (0, 3):
                    _glass_poly(glass, [(x0, y1 - 0.1), (x0 + 0.62, y1 - 0.25), (x0, y1 - 0.85)], z_center=0.01, col=ph.C_GLASS)
            else:
                _putty_corners(frame, x1 - 0.4, x1, y0, y1, z_off=0.0)
                _glass_poly(glass, [(x1, y0 + 0.15), (x1 - 0.52, y0 + 0.42), (x1, y0 + 0.95)], z_center=0.0, col=ph.C_GLASS_EDGE)
                if ri in (0, 3):
                    _glass_poly(glass, [(x1, y1 - 0.08), (x1 - 0.56, y1 - 0.38), (x1, y1 - 0.88)], z_center=0.01, col=ph.C_GLASS)

    ph.paint_height_weather(frame, tide=0.75, stain_fn=corner_rust_stain)
    ph.finish_part(frame, parent=root)
    ph.finish_part(glass, parent=root)
    ph.check_and_export(root, "ph_steel_window_broken", max_tris=16000, max_draws=3)


def build_panes():
    """8 distinct jagged breakaway pane shard clusters (one named node per pane)."""
    ph.setup_slots()
    root = common.empty("SteelWindowPanes")
    shapes = [
        [(-0.7, -0.5), (0.6, -0.6), (0.8, 0.2), (-0.1, 0.7), (-0.8, 0.3)],
        [(-0.6, -0.6), (0.7, -0.4), (0.5, 0.6), (-0.5, 0.4)],
        [(-0.8, -0.3), (0.4, -0.7), (0.9, 0.3), (0.0, 0.8)],
        [(-0.5, -0.7), (0.6, -0.5), (0.7, 0.5), (-0.3, 0.7), (-0.8, 0.1)],
        [(-0.7, -0.4), (0.5, -0.6), (0.6, 0.4), (-0.6, 0.6)],
        [(-0.6, -0.5), (0.8, -0.3), (0.4, 0.7), (-0.7, 0.2)],
        [(-0.8, -0.4), (0.3, -0.6), (0.7, 0.3), (-0.2, 0.8)],
        [(-0.5, -0.6), (0.7, -0.5), (0.8, 0.4), (-0.4, 0.6)],
    ]
    for i, pts in enumerate(shapes):
        p = Part(f"Pane_{i}")
        _glass_poly(p, pts, z_center=0.0, col=ph.C_GLASS, thick=GLASS_T,
                    rot_mtx=common.mtx(ph.g(0, 0, 0), (0, 0, 0)))
        obj = ph.finish_part(p, origin_g=(0, 0, 0), parent=root)
        gx = (i % 4 - 1.5) * 2.0
        gz = (i // 4 - 0.5) * 2.0
        obj.location = ph.g(gx, 0.05, gz)
    ph.check_and_export(root, "ph_steel_window_panes", max_tris=6000, max_draws=23)


if __name__ == "__main__":
    build_whole()
    build_broken()
    build_panes()
