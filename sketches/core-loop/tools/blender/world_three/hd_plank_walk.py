"""World 3 built piece #4: modular cliff plank walk system on poles let into the cliff.

Measured from refs/cliffs3/cliff-plank-road-china-00.jpg, -01.jpg and hanging-temple-hengshan-00.jpg:
- Human-scale dimensions: rope rail 1.1 m high, step rise 0.18 m, walk width 2.4 m (cliff face at x = -1.2 m,
  drop side at x = +1.2 m), poles let deep back into rock (-X), raked diagonal brace poles down-and-in.
- Uses scan-based materials: ash_planks, ash_beam, ash_spar, tarred_rope, worn_iron (5 draws max).
- Whole and broken parts exported as separate nodes / GLBs, 3 LODs each, single vertex colour set.

Outputs (18 GLBs, 3 LODs each):
  hd_walk_straight[_lod1|_lod2].glb         (6.0 m straight run along Z)
  hd_walk_straight_broken[_lod1|_lod2].glb  (6.0 m damaged run, separate Intact & Broken nodes)
  hd_walk_corner[_lod1|_lod2].glb           (90 deg outside corner around a cliff pillar)
  hd_walk_steps[_lod1|_lod2].glb            (6.0 m stair flight, 16 steps x 0.18 m rise = 2.88 m)
  hd_walk_rail[_lod1|_lod2].glb             (6.0 m standalone 1.1 m rope rail bay)
  hd_walk_deck[_lod1|_lod2].glb             (8.0 x 8.0 m cantilevered timber deck landing)
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, rod_g  # noqa: E402
import common  # noqa: E402


WALK_W = 2.4
HW = WALK_W * 0.5  # cliff at -1.2, drop edge at +1.2
RAIL_H = 1.10
STEP_RISE = 0.18
STEP_RUN = 0.375  # 16 * 0.375 = 6.0 m exact!


def _cliff_bracket(p, z, y_top=0.0, width=WALK_W, pole_len=3.4, drop_y=3.2):
    """Horizontal cantilevered pole driven deep into cliff (-X) + brace angled down-and-back INTO the rock."""
    cx = -HW
    ox = -HW + width
    # Cantilever ledger pole reaching deep back into rock behind x = -1.2
    rod_g(p, "ash_spar", (cx - pole_len, y_top - 0.22, z), (ox + 0.14, y_top - 0.22, z), r=0.14, segs=7, color=w3.C_HD_WOOD_DK)
    # Raked diagonal brace pole anchored lower down AND deeper back INTO the cliff face
    rod_g(p, "ash_spar", (cx - pole_len * 0.92, y_top - drop_y, z), (ox - 0.16, y_top - 0.26, z), r=0.125, segs=7, color=w3.C_HD_WOOD)
    # Forged iron strap wrapping outer corner joint + inner rock-socket collar
    cbox(p, "worn_iron", (0.28, 0.34, 0.20), (ox - 0.12, y_top - 0.20, z), w3.C_HD_IRON, ch=0.015)
    w3.hex_bolt(p, "worn_iron", (ox - 0.12, y_top - 0.12, z + 0.10), (0, 0, 1), r=0.032, color=w3.C_HD_IRON_HI)


def _rope_rail_bay(p, p_list, height=RAIL_H, sagging=False):
    """Stanchions seated solidly onto stringer/ledger below each point + twin tarred rope rails."""
    for i, (x, y, z) in enumerate(p_list):
        cbox(p, "ash_spar", (0.14, height + 0.32, 0.14), (x, y + (height - 0.24) * 0.5, z), w3.C_HD_WOOD_DK, ch=0.015)
        w3.rope_coil(p, "tarred_rope", (x, y + height - 0.08, z), r_major=0.10, r_tube=0.028, turns=1, axis="y", color=w3.C_HD_ROPE_LT)
        if i + 1 < len(p_list):
            nx, ny, nz = p_list[i + 1]
            sag_top = 0.22 if sagging else 0.04
            sag_mid = 0.34 if sagging else 0.05
            w3.rope_sag(p, "tarred_rope", (x, y + height - 0.04, z), (nx, ny + height - 0.04, nz),
                        sag=sag_top, r=0.044, segs=4, steps=4, color=w3.C_HD_ROPE_LT)
            w3.rope_sag(p, "tarred_rope", (x, y + height * 0.52, z), (nx, ny + height * 0.52, nz),
                        sag=sag_mid, r=0.036, segs=4, steps=4, color=w3.C_HD_ROPE)


def build_straight():
    w3.setup_w3_slots()
    root = common.empty("hd_walk_straight")
    p = Part("WalkStraight")
    # Stringers running cleanly along Z (-3..+3 m)
    for sx in (-HW + 0.22, 0.0, HW - 0.22):
        cbox(p, "ash_beam", (0.20, 0.22, 6.0), (sx, -0.14, 0.0), w3.C_HD_WOOD_DK, ch=0.02)
    # Cantilevered cliff poles every 2.0 m
    for z in (-2.4, 0.0, 2.4):
        _cliff_bracket(p, z, y_top=0.0)
    # 18 individual bevelled weathered cross-planks (with 2 paler replaced boards!)
    for i in range(18):
        pz = -2.83 + i * (6.0 / 18.0)
        col = w3.C_HD_WOOD_NEW if i in (4, 13) else (w3.C_HD_WOOD_LT if i % 5 == 0 else (w3.C_HD_WOOD if i % 2 == 0 else w3.C_HD_WOOD_DK))
        w_jit = 0.06 * math.sin(i * 2.3)
        cbox(p, "ash_planks", (WALK_W + w_jit, 0.08, 0.29), (w_jit * 0.25, -0.02, pz), col, ch=0.015)
    # Rope rail at 1.1 m along drop edge (+X)
    _rope_rail_bay(p, [(HW - 0.08, 0.0, z) for z in (-3.0, -1.5, 0.0, 1.5, 3.0)])
    w3.finish_pivot(p, (0.0, 0.0, 0.0), parent=root)
    return root


def build_straight_broken():
    """Separate Intact and Broken nodes so gameplay/destruction can swap or drop the busted bay."""
    w3.setup_w3_slots()
    root = common.empty("hd_walk_straight_broken")
    intact = Part("Intact")
    broken = Part("Broken")

    # Intact end stringers & solid cliff brackets at z = -2.4, +2.4 (extend stringer under end posts!)
    for z in (-2.4, 2.4):
        _cliff_bracket(intact, z, y_top=0.0)
    for sx in (-HW + 0.22, HW - 0.22):
        cbox(intact, "ash_beam", (0.22, 0.24, 1.72), (sx, -0.14, -2.14), w3.C_HD_WOOD_DK, ch=0.02)
        cbox(intact, "ash_beam", (0.22, 0.24, 1.72), (sx, -0.14, 2.14), w3.C_HD_WOOD_DK, ch=0.02)
    # Intact planks on the two safe ends (cover every stanchion base solidly so zero posts float!)
    for i in range(18):
        pz = -2.83 + i * (6.0 / 18.0)
        if 5 <= i <= 12:
            continue
        col = w3.C_HD_WOOD if i % 2 == 0 else w3.C_HD_WOOD_DK
        cbox(intact, "ash_planks", (WALK_W, 0.08, 0.29), (0.0, -0.02, pz), col, ch=0.015)
    # Stanchions placed directly over the intact end cliff brackets & boards (z = +-2.80, +-1.65)
    _rope_rail_bay(intact, [(HW - 0.08, 0.0, -2.80), (HW - 0.08, 0.0, -1.65)])
    _rope_rail_bay(intact, [(HW - 0.08, 0.0, 1.65), (HW - 0.08, 0.0, 2.80)])

    # Broken node: snapped drooping middle pole & sagging cracked stringer carrying splintered planks!
    rod_g(broken, "ash_spar", (-HW - 3.2, -0.22, 0.0), (0.15, -0.78, 0.08), r=0.14, segs=7, color=w3.C_HD_WOOD_DK)
    rod_g(broken, "ash_spar", (-HW - 2.9, -3.2, 0.0), (-0.3, -0.92, 0.05), r=0.125, segs=7, color=w3.C_HD_WOOD)
    # Fractured outer stringer stub still hanging down from both intact ends
    gbeam(broken, "ash_beam", (-HW + 0.22, -0.14, -1.35), (-HW + 0.22, -0.58, 0.0), 0.16, w3.C_HD_WOOD_DK)
    gbeam(broken, "ash_beam", (-HW + 0.22, -0.58, 0.0), (-HW + 0.22, -0.14, 1.35), 0.16, w3.C_HD_WOOD_DK)
    # Splintered dangling planks resting solidly across the snapped ledger/stringer (zero float!)
    gbeam(broken, "ash_beam", (-0.32, -0.18, -1.35), (-0.32, -0.58, 0.0), 0.16, w3.C_HD_WOOD_DK)
    gbeam(broken, "ash_beam", (-0.32, -0.58, 0.0), (-0.32, -0.18, 1.35), 0.16, w3.C_HD_WOOD_DK)
    for i, pz, tilt_x, tilt_z, dy in ((0, -0.95, 0.06, -0.22, -0.32), (1, -0.45, -0.05, -0.30, -0.46),
                                      (2, 0.72, 0.05, -0.24, -0.34), (3, 1.15, -0.04, -0.16, -0.22)):
        cbox(broken, "ash_planks", (WALK_W * 0.72, 0.09, 0.28), (-0.32, dy, pz),
             w3.C_HD_WOOD_LT if i == 1 else w3.C_HD_WOOD, ch=0.012, rot=(tilt_x, tilt_z, 0.02))
    # Slack torn rope drooping across the gap between the intact stanchions at +-1.65
    w3.rope_sag(broken, "tarred_rope", (HW - 0.08, RAIL_H - 0.04, -1.65), (HW - 0.08, RAIL_H - 0.04, 1.65),
                sag=0.88, r=0.044, segs=5, steps=8, color=w3.C_HD_ROPE)
    w3.rope_sag(broken, "tarred_rope", (HW - 0.08, 0.56, -1.65), (HW - 0.18, -0.95, -0.35),
                sag=0.22, r=0.036, segs=5, steps=6, color=w3.C_HD_ROPE_DK)

    w3.finish_pivot(intact, (0.0, 0.0, 0.0), parent=root)
    w3.finish_pivot(broken, (0.0, 0.0, 0.0), parent=root)
    return root


def build_corner():
    """90-degree outside cliff corner (connects Z = -3.0 entry to X = +3.0 exit around a rock nose)."""
    w3.setup_w3_slots()
    root = common.empty("hd_walk_corner")
    p = Part("WalkCorner")
    # Pivot centered inside the cliff elbow at (-1.2, 0, -1.2)
    n_seg = 9
    r_in = 0.05
    r_out = WALK_W + 0.15
    cx, cz = -HW, -HW
    for i in range(n_seg):
        a = (i + 0.5) * (math.pi * 0.5) / n_seg
        ca, sa = math.cos(a), math.sin(a)
        rm = (r_in + r_out) * 0.5
        col = w3.C_HD_WOOD_NEW if i == 4 else (w3.C_HD_WOOD if i % 2 == 0 else w3.C_HD_WOOD_DK)
        cbox(p, "ash_planks", (WALK_W + 0.08, 0.09, 0.42),
             (cx + ca * rm, -0.02, cz + sa * rm), col, ch=0.015, rot=(0.0, 0.0, -a))
        if i in (0, 4, 8):
            rod_g(p, "ash_spar", (cx - ca * 1.8, -0.22, cz - sa * 1.8), (cx + ca * r_out, -0.22, cz + sa * r_out),
                  r=0.14, segs=7, color=w3.C_HD_WOOD_DK)
            rod_g(p, "ash_spar", (cx - ca * 1.6, -3.2, cz - sa * 1.6), (cx + ca * (r_out - 0.15), -0.26, cz + sa * (r_out - 0.15)),
                  r=0.12, segs=7, color=w3.C_HD_WOOD)
            cbox(p, "worn_iron", (0.26, 0.30, 0.22), (cx + ca * (r_out - 0.10), -0.20, cz + sa * (r_out - 0.10)),
                 w3.C_HD_IRON, ch=0.015, rot=(0, 0, -a))
    # Outer curved rope rail along the 90-degree drop edge
    pts = [(cx + math.cos(i * math.pi * 0.5 / 4) * (r_out - 0.10), 0.0,
            cz + math.sin(i * math.pi * 0.5 / 4) * (r_out - 0.10)) for i in range(5)]
    _rope_rail_bay(p, pts)
    w3.finish_pivot(p, (0.0, 0.0, 0.0), parent=root)
    return root


def build_steps():
    """6.0 m stair flight rising 2.88 m in 16 steps of 0.18 m rise."""
    w3.setup_w3_slots()
    root = common.empty("hd_walk_steps")
    p = Part("WalkSteps")
    n_steps = 16
    rise_tot = n_steps * STEP_RISE
    # Raked stringer beams along Z (-3 -> +3, y 0 -> 2.88)
    for sx in (-HW + 0.22, HW - 0.22):
        gbeam(p, "ash_beam", (sx, -0.18, -3.0), (sx, rise_tot - 0.18, 3.0), 0.22, w3.C_HD_WOOD_DK)
    # 3 cliff brackets rising with the flight
    for t in (0.12, 0.50, 0.88):
        _cliff_bracket(p, -3.0 + t * 6.0, y_top=t * rise_tot)
    # 16 wooden treads at exact 0.18 m rise
    for i in range(n_steps):
        pz = -3.0 + (i + 0.5) * STEP_RUN
        py = (i + 0.5) * STEP_RISE
        col = w3.C_HD_WOOD_NEW if i == 9 else (w3.C_HD_WOOD if i % 2 == 0 else w3.C_HD_WOOD_LT)
        cbox(p, "ash_planks", (WALK_W, 0.07, STEP_RUN + 0.04), (0.0, py, pz), col, ch=0.014)
    # Stepped rope rail at 1.1 m above local stair surface
    pts = [(HW - 0.08, t * rise_tot, -3.0 + t * 6.0) for t in (0.0, 0.25, 0.50, 0.75, 1.0)]
    _rope_rail_bay(p, pts)
    w3.finish_pivot(p, (0.0, 0.0, 0.0), parent=root)
    return root


def build_rail():
    """6.0 m standalone modular rope rail bay (1.1 m high)."""
    w3.setup_w3_slots()
    root = common.empty("hd_walk_rail")
    p = Part("WalkRail")
    cbox(p, "ash_beam", (0.18, 0.10, 6.0), (0.0, 0.05, 0.0), w3.C_HD_WOOD_DK, ch=0.015)
    _rope_rail_bay(p, [(0.0, 0.0, z) for z in (-3.0, -1.5, 0.0, 1.5, 3.0)])
    w3.finish_pivot(p, (0.0, 0.0, 0.0), parent=root)
    return root


def build_deck():
    """8.0 x 8.0 m cantilevered cliff landing deck with braced timber under-frame, rope rails & cleat."""
    w3.setup_w3_slots()
    root = common.empty("hd_walk_deck")
    p = Part("WalkDeck")
    # Heavy under-deck cross joists (running into cliff at x = -4.0 m)
    for z in (-3.6, -1.2, 1.2, 3.6):
        rod_g(p, "ash_spar", (-6.8, -0.34, z), (4.0, -0.34, z), r=0.19, segs=8, color=w3.C_HD_WOOD_DK)
        rod_g(p, "ash_spar", (-6.4, -5.8, z), (3.6, -0.40, z), r=0.16, segs=7, color=w3.C_HD_WOOD)
        cbox(p, "worn_iron", (0.36, 0.44, 0.28), (3.72, -0.32, z), w3.C_HD_IRON, ch=0.02)
    # Cross girders along Z
    for x in (-3.4, 0.0, 3.4):
        cbox(p, "ash_beam", (0.30, 0.36, 8.0), (x, -0.22, 0.0), w3.C_HD_WOOD_DK, ch=0.025)
    # 22 wide weathered planks spanning 8.0 x 8.0 m (a few paler repairs)
    for i in range(22):
        pz = -3.82 + i * (8.0 / 22.0)
        col = w3.C_HD_WOOD_NEW if i in (3, 14, 15) else (w3.C_HD_WOOD_LT if i % 6 == 0 else (w3.C_HD_WOOD if i % 2 == 0 else w3.C_HD_WOOD_DK))
        cbox(p, "ash_planks", (8.0, 0.09, 0.32), (0.0, -0.02, pz), col, ch=0.015)
    # Perimeter rope rails on front (+Z), back (-Z) leaving walk entry, and drop edge (+X)
    _rope_rail_bay(p, [(3.9, 0.0, z) for z in (-3.9, -1.95, 0.0, 1.95, 3.9)])
    _rope_rail_bay(p, [(x, 0.0, 3.9) for x in (-3.8, -1.9, 0.0, 1.9, 3.9)])
    _rope_rail_bay(p, [(x, 0.0, -3.9) for x in (-0.8, 1.55, 3.9)])
    # Small working deck coil & mooring cleat
    w3.rope_coil(p, "tarred_rope", (2.6, 0.14, 2.2), r_major=0.42, r_tube=0.06, turns=3, axis="y", color=w3.C_HD_ROPE)
    cbox(p, "worn_iron", (0.68, 0.10, 0.16), (3.1, 0.18, 2.9), w3.C_HD_IRON_HI, ch=0.015)
    cbox(p, "worn_iron", (0.24, 0.16, 0.12), (3.1, 0.07, 2.9), w3.C_HD_IRON_DK, ch=0.01)
    w3.finish_pivot(p, (0.0, 0.0, 0.0), parent=root)
    return root


PIECES = [
    ("hd_walk_straight", build_straight, 4000, 6),
    ("hd_walk_straight_broken", build_straight_broken, 4000, 9),
    ("hd_walk_corner", build_corner, 4000, 6),
    ("hd_walk_steps", build_steps, 4000, 6),
    ("hd_walk_rail", build_rail, 2500, 6),
    ("hd_walk_deck", build_deck, 8500, 6),
]


def main():
    for name, fn, cap, max_d in PIECES:
        root = fn()
        w3.export_w3(root, name, max_tris=cap, max_draws=max_d)
        w3.make_lod1_copy(root, name, ratio=0.55, max_tris=cap, max_draws=max_d)
        w3.make_lod1_copy(root, name, ratio=0.55, max_tris=cap, max_draws=max_d, suffix="_lod2")


if __name__ == "__main__":
    main()
