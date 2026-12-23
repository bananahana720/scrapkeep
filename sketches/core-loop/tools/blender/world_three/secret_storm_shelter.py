"""World 3 secret prop: secret_storm_shelter (wind-beaten ash-and-iron hut + hinged door).

Replaces the bare black box and glowing yellow plate inside SecretStormShelter
with a crafted wind-beaten storm hut on the exact same footprint & hinge pivot:
- Collider footprint: x in [-2.3, +2.3], y in [0.0, 5.4], z in [-3.2, 0.0].
- Roof overhang strictly <= 0.36 m past the collider (well under 0.40 m limit).
- Dry-laid pale granite stone footing sill sitting flat on the rock (y = -0.35..0.52),
  stepped low across the doorway (y = 0.14) so the door clears cleanly.
- Slight ~2.4 deg wind-beaten lean away from the front-right storm wind on walls
  and pitched gable roof so the silhouette clearly reads as a battered hut.
- Recessed dark ash-lined interior containing real crew items: low ash bench,
  coiled hemp rope with tarred bands, folded raw linen sheet, and iron thermos/tin.
- Single hanging caged oil lamp on an iron chain inside the ceiling emitting warm
  steady amber light (separate `LampGlass` surface so it never turns the whole
  wall into a glowing plate, still spilling a clear warm strip through the door gap).
- Hinged planked ash-and-iron door (`secret_storm_shelter_door.glb`) pivoted at
  ShelterDoorHinge (-1.95, 0.0, 0.14), leaf y in [0.24, 4.86] so it swings free of
  both the stone sill and pitched eave lintel over the entire arc (-0.05..1.05 rad).

No red/orange glow, no teal, no text signs.
Draw calls: 2 on hut (body + amber lamp glass) + 1 on door = 3 total (was 13!).

Outputs:
  assets/models/world_three/secret_storm_shelter.glb
  assets/models/world_three/secret_storm_shelter_door.glb
"""
import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g  # noqa: E402
import common  # noqa: E402

C_ASH_A = (0.46, 0.42, 0.36)        # weathered warm-grey ash board
C_ASH_B = (0.38, 0.35, 0.30)        # damp shaded ash board
C_ASH_C = (0.52, 0.47, 0.40)        # sun-bleached edge board
C_ASH_INT = (0.14, 0.12, 0.10)      # dark soot-smoked interior lining
C_ASH_WARM = (0.34, 0.24, 0.13)     # warm lamp-kissed patch directly behind oil lamp
C_GRAN_A = (0.58, 0.57, 0.54)       # pale World 3 granite footing stone
C_GRAN_B = (0.50, 0.49, 0.47)       # shaded granite stone
C_IRON = (0.14, 0.15, 0.17)         # dark forged iron roof/straps/hinges
C_IRON_LT = (0.26, 0.26, 0.25)      # rubbed iron rib / bolt head / handle
C_ROOF_A = (0.19, 0.20, 0.21)       # wind-worn iron roof panel
C_ROOF_B = (0.24, 0.23, 0.21)       # weathered iron roof seam
C_BRASS = (0.64, 0.50, 0.26)        # aged brass lamp cage / hinge pins / latch
C_LINEN = (0.86, 0.80, 0.67)        # folded raw linen inside hut
C_HEMP = (0.68, 0.58, 0.40)         # coiled hemp rope
C_TAR = (0.10, 0.09, 0.08)          # tarred whipping bands
C_AMBER_HEX = "ffc258"              # warm steady amber oil lamp (never red/orange)

LEAN_X = -0.042  # ~2.4 deg lean away from the storm wind (top leans ~0.22 m)


def _lean(y):
    return y * LEAN_X


def _build_stone_sill(p):
    """Flat dry-laid granite stone footing sill wrapping base (-0.35..0.52 m)."""
    # Solid buried base course so sloped rock never shows a gap beneath the hut.
    cbox(p, "hut", (4.68, 0.48, 3.30), (0.0, -0.10, -1.62), C_GRAN_B, ch=0.04)
    # Side & back dry-laid rough granite blocks framing the lower wall.
    for i in range(6):
        z = -3.02 + i * 0.54
        h = 0.44 + 0.08 * math.sin(i * 2.1)
        for sx in (-1.0, 1.0):
            col = C_GRAN_A if (i + (0 if sx < 0 else 1)) % 2 == 0 else C_GRAN_B
            cbox(p, "hut", (0.34, h, 0.50), (sx * 2.22, h * 0.5, z), col, ch=0.05)
    for i in range(7):
        x = -1.96 + i * 0.65
        h = 0.46 + 0.07 * math.cos(i * 1.7)
        col = C_GRAN_A if i % 2 == 0 else C_GRAN_B
        cbox(p, "hut", (0.60, h, 0.34), (x, h * 0.5, -3.14), col, ch=0.05)
    # Low flat granite threshold stone right at doorway (top at y = 0.14, door starts at y = 0.24).
    cbox(p, "hut", (4.16, 0.24, 0.48), (0.0, 0.02, -0.02), C_GRAN_A, ch=0.03)
    # Front corner plinth piers flanking the doorway.
    for sx in (-1.0, 1.0):
        cbox(p, "hut", (0.42, 0.64, 0.44), (sx * 2.15, 0.30, -0.08), C_GRAN_A, ch=0.04)


def _build_walls_and_interior(p):
    """Battered ash-board walls with recessed dark interior, lean-to windward brace, and corner iron."""
    # Back solid interior + planked exterior (slight wind lean).
    cbox(p, "hut", (4.44, 4.92, 0.26), (_lean(2.7), 2.86, -3.02), C_ASH_INT, ch=0.015, rot=(0.0, LEAN_X, 0.0))
    # Subtle warm lamp-lit backing patch directly around the interior lamp (low subtle bounce, not a plate!).
    cbox(p, "hut", (1.65, 2.05, 0.08), (_lean(2.8) + 0.45, 2.95, -2.86), C_ASH_WARM, ch=0.01, rot=(0.0, LEAN_X, 0.0))
    for i in range(9):
        x = -2.02 + i * 0.505
        col = (C_ASH_A, C_ASH_B, C_ASH_C)[i % 3]
        cbox(p, "hut", (0.47, 4.86, 0.14), (x + _lean(2.8), 2.88, -3.18), col, ch=0.02, rot=(0.0, LEAN_X, 0.0))

    # Left and right thick double walls (dark ash inside, battered vertical boards outside).
    for sx in (-1.0, 1.0):
        cbox(p, "hut", (0.28, 4.92, 3.04), (sx * 2.14 + _lean(2.7), 2.86, -1.60), C_ASH_INT, ch=0.015, rot=(0.0, LEAN_X, 0.0))
        for k in range(6):
            z = -2.92 + k * 0.53
            col = (C_ASH_A, C_ASH_B, C_ASH_C)[(k + (1 if sx > 0 else 0)) % 3]
            cbox(p, "hut", (0.14, 4.86, 0.49), (sx * 2.28 + _lean(2.8), 2.88, z), col, ch=0.02, rot=(0.0, LEAN_X, 0.0))
        # Forged horizontal iron tie straps across side walls.
        for sy in (1.35, 3.75):
            cbox(p, "hut", (0.08, 0.16, 3.12), (sx * 2.34 + _lean(sy), sy, -1.60), C_IRON, ch=0.01, rot=(0.0, LEAN_X, 0.0))
        # Front upright jamb posts framing doorway cleanly (x = ±2.08, clears hinge at -1.95).
        cbox(p, "hut", (0.34, 5.02, 0.34), (sx * 2.12 + _lean(2.6), 2.86, -0.06), C_ASH_B, ch=0.022, rot=(0.0, LEAN_X, 0.0))
        # Iron corner strap guards gripping front and rear corners.
        for cz in (-0.06, -3.14):
            cbox(p, "hut", (0.22, 4.88, 0.10), (sx * 2.26 + _lean(2.7), 2.86, cz + (0.12 if cz > -1 else -0.12)), C_IRON, ch=0.012, rot=(0.0, LEAN_X, 0.0))

    # Front header lintel spanning cleanly above the doorway (bottom >= 4.98 m, door top = 4.86 m).
    cbox(p, "hut", (4.58, 0.44, 0.36), (_lean(5.16), 5.20, -0.06), C_ASH_B, ch=0.022, rot=(0.0, LEAN_X, 0.0))
    # Interior ash floor planks behind doorway raised slightly so sloped rock never pokes through.
    cbox(p, "hut", (4.10, 0.22, 2.84), (0.0, 0.25, -1.66), C_ASH_INT, ch=0.012)
    # Dark interior ceiling boards beneath the pitched roof.
    cbox(p, "hut", (4.30, 0.12, 3.10), (_lean(5.1), 5.14, -1.60), C_ASH_INT, ch=0.012, rot=(0.0, LEAN_X, 0.0))

    # Windward timber knee strut bracing the leaning right wall against the stone base (<= 0.36 m past collider).
    gbeam(p, "hut", (2.49, 0.06, -1.55), (2.28 + _lean(2.4), 2.40, -1.55), 0.10, C_ASH_C)
    cbox(p, "hut", (0.30, 0.22, 0.32), (2.48, 0.08, -1.55), C_GRAN_A, ch=0.03)


def _build_pitched_roof(p):
    """Pitched corrugated-iron & ash gable roof sticking out <= 0.38 m past collider."""
    # Collider x in [-2.3, 2.3], z in [-3.2, 0.0] -> clamp roof strictly inside x in [-2.68, 2.68], z in [-3.58, 0.38].
    rx = _lean(5.55) * 0.45  # keep roof ridge subtly leaning while both eaves stay <= 0.38 m past collider
    ridge_y = 6.32
    # Front and rear triangular gable infill boards closing the ridge gap cleanly.
    for gz in (-0.12, -3.08):
        for step in range(4):
            w = 4.30 - step * 1.00
            cbox(p, "hut", (w, 0.28, 0.18), (rx, 5.42 + step * 0.22, gz), C_ASH_B if step % 2 else C_ASH_A, ch=0.018)
    # Ridge beam running front-to-back strictly inside z in [-3.52, +0.32].
    cbox(p, "hut", (0.26, 0.28, 3.84), (rx, ridge_y - 0.12, -1.60), C_ASH_C, ch=0.02)
    # Two pitched roof slopes with standing-seam iron ribs (x span strictly inside [-2.68, +2.68]).
    for sx in (-1.0, 1.0):
        cbox(p, "hut", (2.68, 0.14, 3.86), (rx + sx * 1.24, 5.76, -1.60), C_ROOF_A, ch=0.02, rot=(0.0, sx * 0.38, 0.0))
        # Exposed iron standing seam battens catching sky light.
        for kz in (-3.32, -2.46, -1.60, -0.74, 0.12):
            cbox(p, "hut", (2.70, 0.10, 0.10), (rx + sx * 1.24, 5.84, kz), C_ROOF_B, ch=0.012, rot=(0.0, sx * 0.38, 0.0))
        # Iron eave flashing strip along outer rim (strictly <= 0.38 m past collider!).
        cbox(p, "hut", (0.10, 0.22, 3.86), (rx + sx * 2.50, 5.20, -1.60), C_IRON_LT, ch=0.012)


def _build_interior_props_and_lamp(p):
    """Real crew things inside the recessed hut + one hanging caged warm amber oil lamp."""
    # Low weathered ash bench along left-back wall.
    cbox(p, "hut", (2.25, 0.14, 0.72), (-0.72, 1.04, -2.42), C_ASH_C, ch=0.02)
    for bx in (-1.65, 0.20):
        cbox(p, "hut", (0.16, 0.84, 0.62), (bx, 0.58, -2.42), C_ASH_A, ch=0.018)
    # Folded raw-linen sheet on the bench.
    cbox(p, "hut", (0.94, 0.18, 0.56), (-1.12, 1.20, -2.40), C_LINEN, ch=0.038, rot=(0.0, 0.0, 0.10))
    cbox(p, "hut", (0.80, 0.14, 0.46), (-1.08, 1.33, -2.38), C_LINEN, ch=0.034, rot=(0.0, 0.0, -0.08))
    # Iron thermos / tin sitting on the bench beside the linen (matches log!).
    gcyl(p, "hut", 0.14, 0.14, 0.52, segs=12, at=(-0.12, 1.37, -2.36), color=C_IRON_LT)
    gcyl(p, "hut", 0.11, 0.10, 0.14, segs=12, at=(-0.12, 1.68, -2.36), color=C_BRASS)
    # Coiled hemp rope resting on floor right side.
    for k in range(3):
        ring_g(p, "hut", 0.34 - k * 0.04, 0.50 - k * 0.04, 0.13, segs=14, at=(1.12, 0.31 + k * 0.13, -2.18), color=C_HEMP)
    cbox(p, "hut", (0.20, 0.42, 0.16), (1.52, 0.44, -2.18), C_TAR, ch=0.018)
    # Small ash crate tucked into right-back corner.
    cbox(p, "hut", (0.92, 0.86, 0.86), (1.28, 0.67, -2.46), C_ASH_B, ch=0.024)

    # Hanging caged oil lamp on iron chain positioned so warm amber shines straight out the door gap!
    lx, ly, lz = 0.72 + _lean(3.2), 3.18, -1.22
    gbeam(p, "hut", (lx, 5.10, lz), (lx, ly + 0.58, lz), 0.04, C_IRON)
    # Iron hood cap & bottom oil font.
    gcyl(p, "hut", 0.38, 0.14, 0.22, segs=12, at=(lx, ly + 0.46, lz), color=C_IRON)
    gcyl(p, "hut", 0.24, 0.20, 0.26, segs=12, at=(lx, ly - 0.34, lz), color=C_BRASS)
    # Four brass cage wires framing the warm glowing globe.
    for k in range(4):
        a = k * math.pi * 0.5 + 0.4
        wx, wz = lx + math.cos(a) * 0.27, lz + math.sin(a) * 0.27
        gbeam(p, "hut", (wx, ly - 0.24, wz), (wx, ly + 0.36, wz), 0.025, C_BRASS)
    # Warm steady amber lamp glass (separate emissive slot; real OmniLight3D lights the interior & door gap).
    gcyl(p, "lamp", 0.23, 0.23, 0.56, segs=12, at=(lx, ly + 0.06, lz), color=(1.0, 0.80, 0.40))


def _build_door():
    """Hinged planked ash-and-iron door pivoted at hinge origin (0,0,0), spanning x in [0, 3.88]."""
    p = Part("SecretStormShelterDoor")
    # Door leaf sits in y in [0.24, 4.86] so it clears stone threshold (0.14) and lintel (4.98)!
    leaf_w = 3.86
    n_planks = 8
    pw = leaf_w / n_planks
    for i in range(n_planks):
        px = pw * 0.5 + i * pw
        col = (C_ASH_A, C_ASH_B, C_ASH_C)[i % 3]
        # Skip middle window opening on planks 2..5 between y = 3.10 and y = 4.08!
        if 2 <= i <= 5:
            cbox(p, "hut", (pw - 0.025, 2.86, 0.18), (px, 1.67, 0.0), col, ch=0.016)
            cbox(p, "hut", (pw - 0.025, 0.78, 0.18), (px, 4.47, 0.0), col, ch=0.016)
        else:
            cbox(p, "hut", (pw - 0.025, 4.62, 0.18), (px, 2.55, 0.0), col, ch=0.016)

    # Rear diagonal Z-brace & top/bottom horizontal ash ledges.
    for ry in (0.72, 2.68, 4.42):
        cbox(p, "hut", (leaf_w - 0.14, 0.28, 0.14), (leaf_w * 0.5, ry, -0.10), C_ASH_B, ch=0.016)
    gbeam(p, "hut", (0.28, 0.86, -0.10), (leaf_w - 0.28, 2.58, -0.10), 0.095, C_ASH_C)

    # Forged iron peep window frame & three vertical iron bars (open to lamp light inside!).
    wx = leaf_w * 0.5
    cbox(p, "hut", (2.10, 0.12, 0.24), (wx, 3.10, 0.02), C_IRON, ch=0.012)
    cbox(p, "hut", (2.10, 0.12, 0.24), (wx, 4.08, 0.02), C_IRON, ch=0.012)
    for sx in (-1.0, 1.0):
        cbox(p, "hut", (0.12, 1.08, 0.24), (wx + sx * 0.99, 3.59, 0.02), C_IRON, ch=0.012)
    for bx in (-0.48, 0.0, 0.48):
        cbox(p, "hut", (0.08, 0.96, 0.08), (wx + bx, 3.59, 0.04), C_IRON_LT, ch=0.008)

    # Twin forged iron strap hinges wrapping around x = 0 hinge pin axis + aged brass pins.
    for hy in (0.98, 4.08):
        gcyl(p, "hut", 0.13, 0.13, 0.68, segs=10, at=(0.0, hy, 0.02), color=C_BRASS)
        cbox(p, "hut", (1.38, 0.24, 0.09), (0.69, hy, 0.11), C_IRON, ch=0.012)
        for rx in (0.34, 0.82, 1.24):
            cbox(p, "hut", (0.09, 0.09, 0.06), (rx, hy, 0.17), C_IRON_LT)

    # Right-side forged iron latch plate & brass handle bar.
    cbox(p, "hut", (0.38, 0.92, 0.09), (3.42, 2.24, 0.11), C_IRON, ch=0.012)
    gbeam(p, "hut", (3.42, 2.52, 0.16), (3.42, 1.96, 0.16), 0.055, C_BRASS)
    gbeam(p, "hut", (3.42, 2.24, 0.16), (2.78, 2.24, 0.24), 0.055, C_BRASS)
    return p


def main():
    w3.setup_w3_slots()
    common.SLOTS["hut"] = {"vc": True, "rough": 0.82, "metal": 0.18}
    common.SLOTS["lamp"] = {"color": C_AMBER_HEX, "emit": 2.4, "rough": 0.22}

    root = common.empty("secret_storm_shelter")
    hut = Part("Base")
    _build_stone_sill(hut)
    _build_walls_and_interior(hut)
    _build_pitched_roof(hut)
    _build_interior_props_and_lamp(hut)
    w3.finish_pivot(hut, (0.0, 0.0, 0.0), parent=root)
    w3.export_w3(root, "secret_storm_shelter", max_tris=12000, max_draws=3)

    w3.setup_w3_slots()
    common.SLOTS["hut"] = {"vc": True, "rough": 0.82, "metal": 0.18}
    droot = common.empty("secret_storm_shelter_door")
    door = _build_door()
    w3.finish_pivot(door, (0.0, 0.0, 0.0), parent=droot)
    w3.export_w3(droot, "secret_storm_shelter_door", max_tris=4000, max_draws=2)


if __name__ == "__main__":
    main()
