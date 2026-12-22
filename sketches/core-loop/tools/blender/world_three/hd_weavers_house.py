"""World 3 built piece #5: three hanging weavers' houses on cliff poles.

Measured from refs/cliffs3/hanging-temple-hengshan-00.jpg and refs/tepui/mountain-hut-02.jpg:
- Human-scale dimensions: door = 2.0 m tall x 0.95 m wide, balcony rail = 1.1 m high, board walls & timber poles.
- Cliff sits behind -X (poles let deep into rock back to x = -3.8 m and down to y = -5.5 m).
- Each variant has a canvas/cloth roof over timber rafters, balcony with hoist or dye vats, shutters,
  washing/cloth lines with draped linen/ochre sheets, wrought iron straps, and one small warm lantern.
- Strictly weathered larch/spruce, unbleached linen/ochre canvas, hemp rope, worn iron (<= 7 draws!).

Outputs (9 GLBs, 3 LODs each):
  hd_weaver_house_a[_lod1|_lod2].glb  (Dye-house: 2 hooped dye vats, drying sheets, gable cloth roof)
  hd_weaver_house_b[_lod1|_lod2].glb  (Loom loft: 2-tier stacked deck, balcony hoist boom + bale, cloth line)
  hd_weaver_house_c[_lod1|_lod2].glb  (Sailmaker's shed: lean-to cloth roof, stacked fabric rolls, side line)
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g, rod_g  # noqa: E402
import common  # noqa: E402


DOOR_H = 2.00
DOOR_W = 0.96
RAIL_H = 1.10


def _under_poles(p, xs, z_vals, depth_back=3.2, drop_y=5.4):
    """Cantilever beams let into the cliff (-X) plus inward-raked cliff poles that seat into battered rock."""
    for z in z_vals:
        rod_g(p, "ash_spar", (-depth_back, -0.26, z), (xs[1], -0.26, z), r=0.17, segs=7, color=w3.C_HD_WOOD_DK)
        rod_g(p, "ash_spar", (-depth_back * 0.90, -drop_y, z), (xs[1] - 0.35, -0.32, z), r=0.14, segs=7, color=w3.C_HD_WOOD)
        rod_g(p, "ash_spar", (-0.85, -drop_y * 1.08, z), (xs[1] - 0.45, -0.26, z), r=0.15, segs=7, color=w3.C_HD_WOOD_DK)
        cbox(p, "worn_iron", (0.30, 0.36, 0.24), (xs[1] - 0.35, -0.26, z), w3.C_HD_IRON, ch=0.02)


def _deck(p, x0, x1, z0, z1, y=0.0):
    w = x1 - x0
    l = z1 - z0
    n = max(4, int(round(l / 0.42)))
    for i in range(n):
        pz = z0 + (i + 0.5) * (l / n)
        col = w3.C_HD_WOOD_NEW if i == n // 3 else (w3.C_HD_WOOD if i % 2 == 0 else w3.C_HD_WOOD_DK)
        cbox(p, "ash_planks", (w, 0.10, (l / n) - 0.04), ((x0 + x1) * 0.5, y - 0.05, pz), col, ch=0.015)


def _door_and_shutters(p, x_face, z_door, z_win, y_base=0.0):
    """2.0 m plank door with frame & iron hinges + shuttered timber window."""
    # Door recessed frame + vertical planks + forged strap hinges
    cbox(p, "ash_beam", (0.14, DOOR_H + 0.16, DOOR_W + 0.24), (x_face + 0.04, y_base + DOOR_H * 0.5 + 0.04, z_door), w3.C_HD_WOOD_DK, ch=0.02)
    cbox(p, "ash_planks", (0.10, DOOR_H, DOOR_W), (x_face + 0.08, y_base + DOOR_H * 0.5, z_door), w3.C_HD_WOOD, ch=0.015)
    for hy in (0.45, 1.55):
        cbox(p, "worn_iron", (0.04, 0.08, 0.56), (x_face + 0.14, y_base + hy, z_door - 0.16), w3.C_HD_IRON_DK, ch=0.008)
    # Shuttered window at chest height (1.15..2.05 m)
    if z_win is not None:
        wy = y_base + 1.55
        cbox(p, "ash_beam", (0.12, 1.05, 1.18), (x_face + 0.04, wy, z_win), w3.C_HD_WOOD_DK, ch=0.015)
        cbox(p, "worn_iron", (0.08, 0.85, 0.96), (x_face + 0.06, wy, z_win), w3.C_HD_IRON_DK, ch=0.01)
        # Twin open hinged weathered shutters flanking window
        for sz in (-1.0, 1.0):
            cbox(p, "ash_planks", (0.07, 0.92, 0.46), (x_face + 0.12, wy, z_win + sz * 0.72),
                 w3.C_HD_WOOD_LT if sz > 0 else w3.C_HD_WOOD, ch=0.012, rot=(0.0, 0.0, sz * 0.18))


def _balcony_rail(p, pts, y=0.0):
    for i, (x, z) in enumerate(pts):
        cbox(p, "ash_spar", (0.12, RAIL_H + 0.16, 0.12), (x, y + RAIL_H * 0.5, z), w3.C_HD_WOOD_DK, ch=0.015)
        if i + 1 < len(pts):
            nx, nz = pts[i + 1]
            gbeam(p, "ash_beam", (x, y + RAIL_H - 0.05, z), (nx, y + RAIL_H - 0.05, nz), 0.085, w3.C_HD_WOOD_LT)
            w3.rope_sag(p, "tarred_rope", (x, y + 0.56, z), (nx, y + 0.56, nz), sag=0.04, r=0.036, segs=5, steps=5, color=w3.C_HD_ROPE)


def _dye_vat(p, at_g, r=0.46, h=0.82, tint=w3.C_HD_CANVAS_OCHRE):
    """Coopered timber stave dye vat bound with iron hoops."""
    x, y, z = at_g
    gcyl(p, "ash_spar", r * 0.92, r, h, segs=10, at=(x, y + h * 0.5, z), color=w3.C_HD_WOOD_DK)
    for hy in (0.16, 0.62):
        ring_g(p, "worn_iron", r * 0.94, r * 1.03, 0.07, segs=10, at=(x, y + hy, z), color=w3.C_HD_IRON)
    # Recessed cloth/dye liquid surface disc inside rim
    gcyl(p, "canvas", r * 0.84, r * 0.84, 0.06, segs=8, at=(x, y + h - 0.08, z), color=tint)


def _cloth_line(p, a_g, b_g, count=3, sag=0.22):
    """Sagging rope line strung between two real support posts, with pegged linen/ochre drying cloths."""
    ax, ay, az = a_g
    bx, by, bz = b_g
    # Support posts running down into the balcony rail/deck (y = 0.0) so the line always carries load!
    for px_e, py_e, pz_e in (a_g, b_g):
        cbox(p, "ash_spar", (0.12, py_e + 0.14, 0.12), (px_e, (py_e + 0.06) * 0.5, pz_e), w3.C_HD_WOOD_DK, ch=0.015)
    w3.rope_sag(p, "tarred_rope", a_g, b_g, sag=sag, r=0.052, segs=6, steps=8, color=w3.C_HD_ROPE_LT)
    # Center timber drying prop reaching down to the deck rail so middle cloths stay anchored in all LODs
    mid_x = 0.5 * (ax + bx)
    mid_z = 0.5 * (az + bz)
    mid_y = 0.5 * (ay + by) - sag
    cbox(p, "ash_spar", (0.12, mid_y + 0.14, 0.12), (mid_x, (mid_y + 0.06) * 0.5, mid_z), w3.C_HD_WOOD_DK, ch=0.015)
    for i in range(count):
        t = (i + 0.65) / (count + 0.3)
        px = ax + (bx - ax) * t
        py = ay + (by - ay) * t - 4.0 * sag * t * (1.0 - t)
        pz = az + (bz - az) * t
        dx = (bx - ax) * 0.14
        dz = (bz - az) * 0.14
        drop = 0.95 + 0.28 * (i % 2)
        col = w3.C_HD_CANVAS if i % 2 == 0 else w3.C_HD_CANVAS_OCHRE
        cbox(p, "ash_beam", (0.20, 0.22, 0.20), (px, py, pz), w3.C_HD_WOOD_DK, ch=0.015)
        gbeam(p, "ash_beam", (px - dx, py + 0.02, pz - dz), (px + dx, py + 0.02, pz + dz), 0.075, w3.C_HD_WOOD_DK)
        w3.canvas_sheet(p, "canvas",
                        (px - dx, py - drop, pz - dz),
                        (px + dx, py - drop, pz + dz),
                        (px + dx, py + 0.08, pz + dz),
                        (px - dx, py + 0.08, pz - dz),
                        thick=0.08, sag=0.06, nx=3, nz=3, stripe_v=None, color=col, sag_dir=(1, 0, 0))


def _box_walls(p, x0, x1, y0, y1, z0, z1):
    cx = (x0 + x1) * 0.5
    cy = (y0 + y1) * 0.5
    cz = (z0 + z1) * 0.5
    sx = x1 - x0
    sy = y1 - y0
    sz = z1 - z0
    cbox(p, "ash_spar", (sx, sy, sz), (cx, cy, cz), w3.C_HD_WOOD, ch=0.03)
    # Corner timber posts & horizontal girdle rails
    for px in (x0, x1):
        for pz in (z0, z1):
            cbox(p, "ash_beam", (0.20, sy + 0.12, 0.20), (px, cy, pz), w3.C_HD_WOOD_DK, ch=0.02)
    cbox(p, "ash_beam", (sx + 0.16, 0.16, sz + 0.16), (cx, y1 - 0.06, cz), w3.C_HD_WOOD_DK, ch=0.02)


def _gable_cloth_roof(p, x0, x1, y_eave, y_peak, z0, z1, col=w3.C_HD_CANVAS_OCHRE):
    """Stretched canvas gable roof lashed over projecting ridge pole, rafters, and board gable triangles."""
    zc = (z0 + z1) * 0.5
    # Closed wooden gable triangles on -Z and +Z ends (and front/back overhang backing) so sky never shows through!
    for gx in (x0 + 0.15, x1 - 1.55):
        cbox(p, "ash_spar", (0.14, (y_peak - y_eave) * 0.72, (z1 - z0) * 0.58),
             (gx, y_eave + (y_peak - y_eave) * 0.34, zc), w3.C_HD_WOOD_DK, ch=0.015)
        cbox(p, "ash_spar", (0.14, (y_peak - y_eave) * 0.38, (z1 - z0) * 0.28),
             (gx, y_eave + (y_peak - y_eave) * 0.72, zc), w3.C_HD_WOOD, ch=0.015)
    gbeam(p, "ash_beam", (x0 - 0.35, y_peak, zc), (x1 + 0.55, y_peak, zc), 0.18, w3.C_HD_WOOD_DK)
    for rx in (x0, (x0 + x1) * 0.5, x1):
        gbeam(p, "ash_beam", (rx, y_peak, zc), (rx, y_eave - 0.12, z0 - 0.35), 0.11, w3.C_HD_WOOD)
        gbeam(p, "ash_beam", (rx, y_peak, zc), (rx, y_eave - 0.12, z1 + 0.35), 0.11, w3.C_HD_WOOD)
    w3.canvas_sheet(p, "canvas", (x0 - 0.3, y_eave, z0 - 0.45), (x1 + 0.5, y_eave, z0 - 0.45),
                    (x1 + 0.5, y_peak + 0.08, zc), (x0 - 0.3, y_peak + 0.08, zc),
                    thick=0.08, sag=0.14, nx=5, nz=3, stripe_v=None, color=col, sag_dir=(0, 1, 0))
    w3.canvas_sheet(p, "canvas", (x0 - 0.3, y_peak + 0.08, zc), (x1 + 0.5, y_peak + 0.08, zc),
                    (x1 + 0.5, y_eave, z1 + 0.45), (x0 - 0.3, y_eave, z1 + 0.45),
                    thick=0.08, sag=0.14, nx=5, nz=3, stripe_v=None, color=w3.C_HD_CANVAS, sag_dir=(0, 1, 0))


def build_house_a():
    """Dye-house: perched timber cabin, front balcony with 2 dye vats & drying cloth line."""
    w3.setup_w3_slots()
    root = common.empty("hd_weaver_house_a")
    p = Part("WeaverHouseA")
    lamp_p = Part("Lamp")
    _under_poles(p, (-2.6, 2.35), (-3.0, 0.0, 3.0))
    _deck(p, -2.6, 2.35, -3.4, 3.4, y=0.0)
    _box_walls(p, -2.6, 0.65, 0.0, 3.0, -3.0, 3.0)
    _door_and_shutters(p, 0.65, z_door=-1.0, z_win=1.35, y_base=0.0)
    _gable_cloth_roof(p, -2.8, 2.25, 2.95, 4.35, -3.2, 3.2, col=w3.C_HD_CANVAS_OCHRE)
    _balcony_rail(p, [(2.25, -3.25), (2.25, -1.0), (2.25, 1.0), (2.25, 3.25)])
    _balcony_rail(p, [(0.65, 3.25), (2.25, 3.25)])
    _balcony_rail(p, [(0.65, -3.25), (2.25, -3.25)])
    # Two coopered dye vats on the balcony
    _dye_vat(p, (1.45, 0.0, 1.95), r=0.44, h=0.80, tint=w3.C_HD_CANVAS_OCHRE)
    _dye_vat(p, (1.52, 0.0, 0.85), r=0.40, h=0.76, tint=(0.38, 0.44, 0.50))
    # Drying cloth line strung from eave corner out to balcony pole
    _cloth_line(p, (2.25, 2.65, -3.1), (2.25, 2.55, 3.1), count=3, sag=0.22)
    # Single caged lantern beside door
    gbeam(p, "worn_iron", (0.65, 2.35, -0.22), (1.08, 2.35, -0.22), 0.045, w3.C_HD_IRON)
    w3.add_caged_lamp_w3(p, lamp_p, (1.08, 2.18, -0.22), r=0.14, depth=0.24, facing_z=False, cage_slot="worn_iron")
    w3.finish_pivot(p, (0.0, 0.0, 0.0), parent=root)
    w3.finish_pivot(lamp_p, (1.08, 2.18, -0.22), parent=root, weather=False)
    return root


def build_house_b():
    """Loom loft: two-tier hanging house with balcony hoist boom, hanging bale & cloth line."""
    w3.setup_w3_slots()
    root = common.empty("hd_weaver_house_b")
    p = Part("WeaverHouseB")
    lamp_p = Part("Lamp")
    _under_poles(p, (-2.8, 2.45), (-3.4, 0.0, 3.4), drop_y=6.2)
    # Lower tier
    _deck(p, -2.8, 2.45, -3.7, 3.7, y=0.0)
    _box_walls(p, -2.8, 0.55, 0.0, 2.85, -3.3, 3.3)
    _door_and_shutters(p, 0.55, z_door=0.0, z_win=2.0, y_base=0.0)
    _balcony_rail(p, [(2.35, -3.55), (2.35, -1.2), (2.35, 1.2), (2.35, 3.55)])
    # Upper cantilevered loom loft
    _deck(p, -2.8, 2.05, -2.9, 2.9, y=2.9)
    _box_walls(p, -2.8, 0.95, 2.9, 5.6, -2.6, 2.6)
    _door_and_shutters(p, 0.95, z_door=-0.8, z_win=1.25, y_base=2.9)
    _gable_cloth_roof(p, -2.9, 2.25, 5.55, 7.05, -2.9, 2.9, col=w3.C_HD_CANVAS)
    _balcony_rail(p, [(1.95, -2.75), (1.95, 0.0), (1.95, 2.75)], y=2.9)
    # Outstretched balcony hoist boom with hanging rope & tied cloth bale!
    gbeam(p, "ash_beam", (-0.5, 6.25, 0.0), (3.45, 6.05, 0.0), 0.16, w3.C_HD_WOOD_DK)
    gbeam(p, "ash_beam", (0.95, 4.9, 0.0), (2.55, 6.10, 0.0), 0.12, w3.C_HD_WOOD)
    cbox(p, "worn_iron", (0.28, 0.34, 0.24), (3.35, 5.95, 0.0), w3.C_HD_IRON, ch=0.02)
    w3.rope_poly(p, "tarred_rope", [(3.35, 5.82, 0.0), (3.35, 2.55, 0.0)], r=0.046, segs=5, color=w3.C_HD_ROPE_LT)
    # Suspended wrapped canvas bale
    cbox(p, "canvas", (0.95, 0.78, 1.35), (3.35, 2.15, 0.0), w3.C_HD_CANVAS_OCHRE, ch=0.10)
    for oz in (-0.42, 0.42):
        w3.rope_coil(p, "tarred_rope", (3.35, 2.15, oz), r_major=0.46, r_tube=0.036, turns=2, axis="z", color=w3.C_HD_ROPE_DK)
    _cloth_line(p, (2.35, 2.45, -3.4), (2.35, 2.35, 3.4), count=4, sag=0.28)
    gbeam(p, "worn_iron", (0.95, 5.05, 0.05), (1.35, 5.05, 0.05), 0.045, w3.C_HD_IRON)
    w3.add_caged_lamp_w3(p, lamp_p, (1.35, 4.88, 0.05), r=0.15, depth=0.26, facing_z=False, cage_slot="worn_iron")
    w3.finish_pivot(p, (0.0, 0.0, 0.0), parent=root)
    w3.finish_pivot(lamp_p, (1.35, 4.88, 0.05), parent=root, weather=False)
    return root


def build_house_c():
    """Sailmaker's shed: low lean-to canvas roof, bench balcony with cloth rolls & side line."""
    w3.setup_w3_slots()
    root = common.empty("hd_weaver_house_c")
    p = Part("WeaverHouseC")
    lamp_p = Part("Lamp")
    _under_poles(p, (-2.2, 2.15), (-2.6, 0.0, 2.6), drop_y=4.8)
    _deck(p, -2.2, 2.15, -3.0, 3.0, y=0.0)
    _box_walls(p, -2.2, 0.65, 0.0, 2.75, -2.55, 2.55)
    _door_and_shutters(p, 0.65, z_door=0.75, z_win=-1.15, y_base=0.0)
    # Single sloped lean-to cloth roof slung over sloping larch poles
    for rz in (-2.6, 0.0, 2.6):
        gbeam(p, "ash_beam", (-2.4, 3.85, rz), (2.35, 2.35, rz), 0.13, w3.C_HD_WOOD_DK)
    w3.canvas_sheet(p, "canvas", (-2.45, 3.92, -2.95), (2.45, 2.42, -2.95),
                    (2.45, 2.42, 2.95), (-2.45, 3.92, 2.95),
                    thick=0.08, sag=0.18, nx=5, nz=4, stripe_v=None, color=w3.C_HD_CANVAS, sag_dir=(0, 1, 0))
    _balcony_rail(p, [(2.05, -2.85), (2.05, 0.0), (2.05, 2.85)])
    # Stacked rolled linen bolts on balcony + one coopered vat
    for i, oy in enumerate((0.20, 0.50)):
        gcyl(p, "canvas", 0.18, 0.18, 1.35, segs=8, at=(1.38, oy, -1.65),
             rot=(math.pi * 0.5, 0.0, 0.0), color=w3.C_HD_CANVAS_OCHRE if i == 0 else w3.C_HD_CANVAS)
    _dye_vat(p, (1.42, 0.0, 1.85), r=0.40, h=0.74, tint=w3.C_HD_CANVAS_DK)
    _cloth_line(p, (2.05, 2.15, -2.7), (2.05, 2.05, 2.7), count=3, sag=0.20)
    gbeam(p, "worn_iron", (0.65, 2.25, 0.05), (1.05, 2.25, 0.05), 0.045, w3.C_HD_IRON)
    w3.add_caged_lamp_w3(p, lamp_p, (1.05, 2.08, 0.05), r=0.14, depth=0.24, facing_z=False, cage_slot="worn_iron")
    w3.finish_pivot(p, (0.0, 0.0, 0.0), parent=root)
    w3.finish_pivot(lamp_p, (1.05, 2.08, 0.05), parent=root, weather=False)
    return root


HOUSES = [
    ("hd_weaver_house_a", build_house_a, 8000),
    ("hd_weaver_house_b", build_house_b, 12000),
    ("hd_weaver_house_c", build_house_c, 7000),
]


def main():
    for name, fn, cap in HOUSES:
        root = fn()
        w3.export_w3(root, name, max_tris=cap, max_draws=8)
        w3.make_lod1_copy(root, name, ratio=0.55, max_tris=cap, max_draws=8)
        w3.make_lod1_copy(root, name, ratio=0.55, max_tris=cap, max_draws=8, suffix="_lod2")


if __name__ == "__main__":
    main()
