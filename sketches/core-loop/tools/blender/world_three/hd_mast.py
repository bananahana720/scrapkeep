"""Highdraft kit piece: hd_mast (35.0 m high).

A made mast built like a tall ship's mast stepped on a deck:
- NO pale blue hexagon foot: mast steps into a forged dark-iron tabernacle shoe with
  twin cheek plates, heavy hinge pin along X, bolted oak/spruce cross-timbers, and
  driven wooden wedges.
- Built/made spar: central tapered spruce core bound with four cheek fishes and
  riveted iron hoops/woolding bands every ~3 m, slight natural rake (1.2 deg), and
  dark chafing leather collars where shrouds and crosstrees rub.
- Two rows of deadeyes with taut zigzag lanyards connecting four tarred shrouds/stays
  down to bolted chainplates on the deck outriggers.
- Human scale: octagonal timber belaying/fife rail at standing height (y = 1.65 m, ~1.25 m
  above the sunk deck), turned belaying pins with coiled ropes, climbing ladder rungs
  every 0.30 m on the lower mast face, and a working lantern beside the rail.
- Upper crosstrees at y = 24.5 m with angled hounds/cheeks, masthead iron cap at y = 33.8 m,
  weathered ochre/off-white burgee pennant (no candy stripes, no red), and caged Lamp node.

Outputs:
  assets/models/world_three/hd_mast.glb
  assets/models/world_three/hd_mast_lod1.glb
"""
import math
import os
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g, g  # noqa: E402
import common  # noqa: E402


def _iron_hoop(p, at_g, r, h=0.22, segs=12, bolts=4):
    ring_g(p, "cast_bronze", r * 0.88, r + 0.06, h, segs=segs, at=at_g, color=w3.C_HD_IRON)
    cx, cy, cz = at_g
    for bi in range(bolts):
        ang = bi * math.tau / bolts + 0.35
        nx, nz = math.cos(ang), math.sin(ang)
        # Sink bolt base deep into the iron hoop so it never floats on L35
        w3.hex_bolt(p, "cast_bronze", (cx + nx * (r + 0.02), cy, cz + nz * (r + 0.02)),
                    (nx, 0.0, nz), r=0.055, h=0.075, color=w3.C_HD_IRON_HI)


def _deadeye_pair(p, bot_g, top_g, rot_y=0.0, s=1.0):
    """Lower & upper deadeye blocks connected by taut zigzag hemp lanyards."""
    bx, by, bz = bot_g
    tx, ty, tz = top_g
    # Lower deadeye drum + iron strap (yaw around Blender Z = Godot Y)
    gcyl(p, "ash_beam", 0.24 * s, 0.24 * s, 0.16 * s, segs=8, at=bot_g, rot=(math.pi / 2, 0, -rot_y), color=w3.C_HD_WOOD_DK)
    ring_g(p, "cast_bronze", 0.21 * s, 0.27 * s, 0.14 * s, segs=8, at=bot_g, rot=(math.pi / 2, 0, -rot_y), color=w3.C_HD_IRON)
    # Upper deadeye drum + iron strap
    gcyl(p, "ash_beam", 0.24 * s, 0.24 * s, 0.16 * s, segs=8, at=top_g, rot=(math.pi / 2, 0, -rot_y), color=w3.C_HD_WOOD_DK)
    ring_g(p, "cast_bronze", 0.21 * s, 0.27 * s, 0.14 * s, segs=8, at=top_g, rot=(math.pi / 2, 0, -rot_y), color=w3.C_HD_IRON)
    # Three taut vertical hemp lanyard passes connecting the two deadeyes (no hairpin pinch!)
    rx, rz = math.cos(rot_y) * 0.12 * s, -math.sin(rot_y) * 0.12 * s
    for f_off in (-1.0, 0.0, 1.0):
        ox, oz = rx * f_off, rz * f_off
        w3.rope_poly(p, "tarred_rope", [
            (bx + ox, by + 0.06 * s, bz + oz),
            (tx + ox, ty - 0.06 * s, tz + oz),
        ], r=0.044 * s, segs=5, color=w3.C_HD_ROPE_LT)


def build():
    w3.setup_w3_slots()
    root = common.empty("hd_mast")
    base = Part("Mast")

    # Bolted timber cross-skids & bed timbers (replaces the old pale blue octagonal disc!)
    cbox(base, "ash_planks", (4.8, 0.36, 0.92), (0.0, 0.18, 0.0), w3.C_HD_WOOD_DK, ch=0.03)
    cbox(base, "ash_planks", (0.92, 0.36, 4.8), (0.0, 0.18, 0.0), w3.C_HD_WOOD_DK, ch=0.03)
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            # Diagonal outrigger sill beams out toward the chainplate stay anchors
            ang = math.atan2(sz, sx)
            gbeam(base, "ash_beam", (sx * 0.65, 0.24, sz * 0.65), (sx * 5.2, 0.22, sz * 5.2), 0.38, w3.C_HD_WOOD_DK)

    # Forged dark-iron tabernacle shoe with twin cheek plates, massive hinge pin, and oak wedges
    cbox(base, "cast_bronze", (2.15, 0.28, 2.15), (0.0, 0.42, 0.0), w3.C_HD_IRON_DK, ch=0.03)
    for sx in (-0.98, 0.98):
        cbox(base, "cast_bronze", (0.24, 1.85, 1.48), (sx, 1.38, 0.0), w3.C_HD_IRON, ch=0.025)
        w3.hex_bolt(base, "cast_bronze", (sx + (0.12 if sx > 0 else -0.12), 0.95, 0.48), (sx, 0, 0), r=0.06, color=w3.C_HD_IRON_HI)
        w3.hex_bolt(base, "cast_bronze", (sx + (0.12 if sx > 0 else -0.12), 0.95, -0.48), (sx, 0, 0), r=0.06, color=w3.C_HD_IRON_HI)
    # Massive horizontal tabernacle hinge pin along X
    gcyl(base, "cast_bronze", 0.18, 0.18, 2.52, segs=10, at=(0.0, 1.35, 0.0), rot=(0, math.pi / 2, 0), color=w3.C_HD_IRON_HI)
    # Driven wooden wedges locking mast foot inside the shoe
    for sx in (-0.72, 0.72):
        cbox(base, "ash_spar", (0.28, 0.78, 0.62), (sx, 0.95, 0.0), w3.C_HD_WOOD_NEW, ch=0.02)

    # Made mast core spar rising to y = 34.4 m (slight realistic 0.35 m rake!)
    # Built in 3 overlapping sections joined by heavy hounds & iron hoops
    w3.rod_g(base, "ash_spar", (0.0, 0.42, 0.0), (0.08, 12.8, 0.0), r=0.78, r2=0.64, segs=12, color=w3.C_HD_WOOD)
    w3.rod_g(base, "ash_spar", (0.08, 12.0, 0.0), (0.20, 25.0, 0.0), r=0.66, r2=0.46, segs=10, color=w3.C_HD_WOOD_LT)
    w3.rod_g(base, "ash_spar", (0.20, 24.0, 0.0), (0.30, 34.0, 0.0), r=0.48, r2=0.28, segs=10, color=w3.C_HD_WOOD)
    for f in base.bm.faces:
        if f.calc_area() < 12.0 and base.slots[f.material_index] == "ash_spar":
            f.smooth = True

    # Cheek fishes (4 laminated side timbers wrapping the lower made mast!)
    for k in range(4):
        ang = k * math.pi * 0.5
        ox, oz = math.cos(ang), math.sin(ang)
        w3.rod_g(base, "ash_spar", (ox * 0.64, 1.0, oz * 0.64), (ox * 0.52 + 0.08, 12.4, oz * 0.52),
                 r=0.24, r2=0.18, segs=6, color=w3.C_HD_WOOD_DK if k % 2 else w3.C_HD_WOOD)

    # Riveted iron hoops clamping the made mast + dark chafing leather collars at wear points
    for hy, rr, hx in ((2.6, 0.84, 0.02), (5.4, 0.80, 0.04), (8.4, 0.76, 0.06), (11.6, 0.72, 0.08),
                       (15.2, 0.62, 0.11), (19.0, 0.56, 0.14), (22.6, 0.51, 0.18), (27.8, 0.43, 0.24), (31.4, 0.36, 0.27)):
        _iron_hoop(base, (hx, hy, 0.0), rr, h=0.24 if hy < 12.5 else 0.18, segs=12, bolts=4)
    # Chafing leather/canvas wraps around mast where crosstrees and stays rub
    for hy, rr, hx in ((12.2, 0.76, 0.08), (24.0, 0.54, 0.20), (32.9, 0.36, 0.29)):
        gcyl(base, "canvas", rr, rr, 0.72, segs=10, at=(hx, hy, 0.0), color=w3.C_HD_LEATHER)

    # Standing-height belaying / fife rail (y = 1.65 m, ~1.25 m above deck!) with turned pins & coiled lines
    rail_r = 1.55
    for k in range(4):
        sx = (1.0 if k in (0, 3) else -1.0) * rail_r
        sz = (1.0 if k in (0, 1) else -1.0) * rail_r
        # Corner stanchion posts resting cleanly on the cross-skids/outriggers
        gbeam(base, "ash_spar", (sx, 0.25, sz), (sx, 1.72, sz), 0.16, w3.C_HD_WOOD_DK)
    for px, pz, sx_b, sz_b in ((0.0, rail_r, rail_r * 2.1, 0.22), (0.0, -rail_r, rail_r * 2.1, 0.22),
                               (rail_r, 0.0, 0.22, rail_r * 2.1), (-rail_r, 0.0, 0.22, rail_r * 2.1)):
        cbox(base, "ash_beam", (sx_b, 0.14, sz_b), (px, 1.68, pz), w3.C_HD_WOOD_LT, ch=0.02)
    # Belaying pins + hanging coiled ropes along front & side rails
    for bp_x, bp_z in ((-0.75, rail_r), (0.0, rail_r), (0.75, rail_r), (rail_r, -0.55), (rail_r, 0.55), (-rail_r, 0.0)):
        gcyl(base, "ash_spar", 0.04, 0.055, 0.48, segs=6, at=(bp_x, 1.74, bp_z), color=w3.C_HD_WOOD_NEW)
    for cx, cz, ax in ((-0.75, rail_r + 0.18, "z"), (0.75, rail_r + 0.18, "z"), (rail_r + 0.18, 0.55, "x")):
        w3.rope_coil(base, "tarred_rope", (cx, 1.38, cz), r_major=0.22, r_tube=0.045, turns=3, axis=ax, color=w3.C_HD_ROPE)

    # Mast climbing ladder rungs (every 0.30 m on +Z face from y = 1.9 m to y = 7.6 m!)
    for ri in range(19):
        ry = 1.90 + ri * 0.30
        rr = 0.88 - (ry / 12.8) * 0.14
        gbeam(base, "cast_bronze", (-0.28, ry, rr + 0.12), (0.28, ry, rr + 0.12), 0.042, w3.C_HD_IRON_HI)
        gbeam(base, "cast_bronze", (-0.28, ry, rr - 0.24), (-0.28, ry, rr + 0.12), 0.042, w3.C_HD_IRON)
        gbeam(base, "cast_bronze", (0.28, ry, rr - 0.24), (0.28, ry, rr + 0.12), 0.042, w3.C_HD_IRON)

    # Cross-tree spreader bars at y = 24.5 m braced with curved cheeks/hounds
    for sx in (-1.0, 1.0):
        gbeam(base, "ash_beam", (0.20 + sx * 0.52, 22.8, 0.0), (0.20 + sx * 2.1, 24.45, 0.0), 0.28, w3.C_HD_WOOD_DK)
        gbeam(base, "ash_beam", (0.20, 22.8, sx * 0.52), (0.20, 24.45, sx * 2.1), 0.28, w3.C_HD_WOOD_DK)
    cbox(base, "ash_beam", (7.6, 0.44, 0.48), (0.20, 24.5, 0.0), w3.C_HD_WOOD, ch=0.035)
    cbox(base, "ash_beam", (0.48, 0.44, 7.6), (0.20, 24.5, 0.0), w3.C_HD_WOOD, ch=0.035)
    # Cast iron/bronze mast cap crown at y = 33.8 m
    gcyl(base, "cast_bronze", 0.58, 0.40, 1.25, segs=10, at=(0.30, 33.6, 0.0), color=w3.C_HD_IRON_DK)
    gcyl(base, "cast_bronze", 0.16, 0.10, 1.15, segs=8, at=(0.30, 34.45, 0.0), color=w3.C_HD_IRON_HI)

    # Four taut tarred shrouds/backstays -> TWO rows of deadeyes with lanyards -> bolted chainplates!
    stay_r = 7.2
    for k in range(4):
        a = k * math.pi * 0.5 + math.pi * 0.25
        ca, sa = math.cos(a), math.sin(a)
        fx, fz = ca * stay_r, sa * stay_r
        sx, sz = ca * 3.2 + 0.20, sa * 3.2
        # Timber stay footing + iron chainplate strap (Blender Z-axis = Godot Y-up yaw!)
        cbox(base, "ash_beam", (1.45, 0.56, 1.15), (fx, 0.28, fz), w3.C_HD_WOOD_DK, ch=0.035, rot=(0, 0, -a))
        cbox(base, "cast_bronze", (0.22, 0.88, 0.44), (fx * 0.96, 0.58, fz * 0.96), w3.C_HD_IRON, ch=0.02, rot=(0, 0, -a))
        # Paired lower/upper deadeyes with zigzag hemp lanyards (2 rows per corner!)
        for row_off in (-0.36, 0.36):
            tx_off = -sa * row_off
            tz_off = ca * row_off
            bot_de = (fx * 0.94 + tx_off, 1.12, fz * 0.94 + tz_off)
            top_de = (fx * 0.90 + tx_off, 2.28, fz * 0.90 + tz_off)
            _deadeye_pair(base, bot_de, top_de, rot_y=a, s=1.08)
            w3.rope_poly(base, "tarred_rope", [
                (top_de[0], top_de[1] + 0.12, top_de[2]),
                (sx + tx_off * 0.5, 24.48, sz + tz_off * 0.5),
                (0.29 + ca * 0.34, 33.1, sa * 0.34),
            ], r=0.10 if row_off > 0 else 0.075, segs=6, color=w3.C_HD_ROPE_DK)
        # Ratline rungs between the paired shrouds at lower human height (0.35 m spacing)
        for rl in range(6):
            ty = 2.6 + rl * 0.42
            ft = (ty - 2.28) / (24.48 - 2.28)
            mx = (fx * 0.90) * (1.0 - ft) + sx * ft
            mz = (fz * 0.90) * (1.0 - ft) + sz * ft
            tx_off, tz_off = -sa * 0.36 * (1.0 - ft * 0.5), ca * 0.36 * (1.0 - ft * 0.5)
            w3.rope_poly(base, "tarred_rope", [(mx - tx_off, ty, mz - tz_off), (mx + tx_off, ty, mz + tz_off)],
                         r=0.032, segs=5, color=w3.C_HD_ROPE)

    # Weathered ochre/off-white masthead burgee/pennant (laced to yard, no candy stripes, no red!)
    w3.rope_poly(base, "tarred_rope", [(0.30, 33.3, 0.0), (0.30, 31.1, 0.0)], r=0.045, segs=5, color=w3.C_HD_ROPE_LT)
    w3.canvas_sheet(base, "canvas", (0.42, 31.3, 0.0), (5.2, 31.9, -0.48), (4.85, 32.95, -0.42), (0.42, 33.15, 0.0),
                    thick=0.10, sag=0.30, nx=6, nz=2, stripe_v=None, color=w3.C_HD_CANVAS_OCHRE, sag_dir=(0, 0, 1))

    # Caged amber masthead Lamp beacon (kept named Lamp for compatibility) + lower deck working lantern
    lamp_p = Part("Lamp")
    w3.add_caged_lamp_w3(base, lamp_p, (0.30, 33.75, 0.62), r=0.44, depth=0.32, facing_z=True, cage_slot="cast_bronze")
    # Small working bracket lamp at ~2.5 m above deck footing for instant human scale
    gbeam(base, "cast_bronze", (0.0, 2.55, 0.85), (0.0, 2.55, 1.38), 0.055, w3.C_HD_IRON)
    w3.add_caged_lamp_w3(base, lamp_p, (0.0, 2.38, 1.38), r=0.16, depth=0.28, facing_z=False, cage_slot="cast_bronze")

    w3.finish_pivot(base, (0.0, 0.0, 0.0), parent=root)
    w3.finish_pivot(lamp_p, (0.30, 33.75, 0.62), parent=root, weather=False)
    return root


def main():
    root = build()
    w3.export_w3(root, "hd_mast", max_tris=16000, max_draws=7)
    w3.make_lod1_copy(root, "hd_mast", ratio=0.52, max_tris=7500, max_draws=7)


if __name__ == "__main__":
    main()
