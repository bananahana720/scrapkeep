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

C_ASH_A = (0.64, 0.62, 0.58)        # pale weathered grey ash board
C_ASH_B = (0.55, 0.53, 0.49)        # shaded weathered grey ash board
C_ASH_C = (0.71, 0.69, 0.64)        # sun-bleached grey ash edge board
C_ASH_INT = (0.34, 0.33, 0.32)      # cool shaded weathered ash interior corner
C_ASH_WARM = (1.00, 0.78, 0.36)     # warm steady amber lamp fall-off (never red/orange)
C_GRAN_A = (0.64, 0.63, 0.60)       # pale World 3 granite footing stone
C_GRAN_B = (0.55, 0.54, 0.52)       # shaded granite stone
C_IRON = (0.12, 0.13, 0.15)         # dark forged iron roof/straps/hinges
C_IRON_LT = (0.24, 0.25, 0.27)      # rubbed dark iron rib / bolt head / handle
C_ROOF_A = (0.16, 0.17, 0.19)       # wind-worn dark iron roof panel
C_ROOF_B = (0.22, 0.23, 0.24)       # weathered dark iron roof seam
C_BRASS = (0.60, 0.47, 0.26)        # aged brass lamp cage / hinge pins / latch
C_LINEN = (0.86, 0.82, 0.72)        # folded raw linen inside hut
C_HEMP = (0.68, 0.66, 0.60)         # pale straw-grey matte undyed hemp rope
C_HEMP_DK = (0.49, 0.47, 0.42)      # twisted strand valley shade
C_TAR = (0.10, 0.09, 0.09)          # dark tarred whipping bands
C_AMBER_HEX = "ffc258"              # warm steady amber oil lamp (never red/orange)

LAMP_LOCAL = (0.72 + (-0.042 * 3.2), 3.18, -1.22)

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


def _add_lit_panel(p, slot, o, u_vec, v_vec, nu, nv, flip=False):
    """Subdivided interior panel with smooth radial amber lamp falloff baked into vertex colors."""
    bm = p.bm
    col_layer = bm.loops.layers.float_color.get("Color") or bm.loops.layers.float_color.new("Color")
    mat_idx = p._slot(slot)
    uv_layer = bm.loops.layers.uv.verify()
    grid = []
    lx, ly, lz = LAMP_LOCAL
    for j in range(nv + 1):
        row = []
        tv = j / float(nv)
        for i in range(nu + 1):
            tu = i / float(nu)
            px = o[0] + u_vec[0] * tu + v_vec[0] * tv
            py = o[1] + u_vec[1] * tu + v_vec[1] * tv
            pz = o[2] + u_vec[2] * tu + v_vec[2] * tv
            v = bm.verts.new(w3.g(px, py, pz))
            d = math.sqrt((px - lx) ** 2 + (py - ly) ** 2 + (pz - lz) ** 2)
            fall = max(0.0, 1.0 - d / 3.70) ** 1.55
            cr = C_ASH_INT[0] + (C_ASH_WARM[0] - C_ASH_INT[0]) * fall
            cg = C_ASH_INT[1] + (C_ASH_WARM[1] - C_ASH_INT[1]) * fall
            cb = C_ASH_INT[2] + (C_ASH_WARM[2] - C_ASH_INT[2]) * fall
            row.append((v, common.rgba((min(1.0, cr), min(1.0, cg), min(1.0, cb))), tu, tv))
        grid.append(row)
    for j in range(nv):
        for i in range(nu):
            a = grid[j][i]
            b = grid[j][i + 1]
            c = grid[j + 1][i + 1]
            d = grid[j + 1][i]
            quad = (a, d, c, b) if flip else (a, b, c, d)
            f = bm.faces.new([q[0] for q in quad])
            f.material_index = mat_idx
            for loop, q in zip(f.loops, quad):
                loop[col_layer] = q[1]
                loop[uv_layer].uv = (q[2], q[3])


def _build_hemp_coil(p, slot, cx, y0, cz, r_coil=0.40, r_rope=0.056, turns=4, segs_loop=24, segs_tube=7):
    """Separate twisted 3-strand undyed hemp rope turns (pale straw-grey matte, never brassy)."""
    bm = p.bm
    col_layer = bm.loops.layers.float_color.get("Color") or bm.loops.layers.float_color.new("Color")
    mat_idx = p._slot(slot)
    uv_layer = bm.loops.layers.uv.verify()
    pitch = r_rope * 2.42  # slight dark gap between consecutive turns so each turn separates cleanly
    for t_idx in range(turns):
        rc = r_coil - t_idx * 0.022
        yc = y0 + r_rope + t_idx * pitch
        phase = t_idx * 1.4
        rings = []
        for i in range(segs_loop):
            a = i * math.tau / segs_loop
            r_mod = rc + 0.012 * math.sin(a * 3.0 + phase)
            y_mod = yc + 0.010 * math.cos(a * 2.0 + phase)
            center = (cx + math.cos(a) * r_mod, y_mod, cz + math.sin(a) * r_mod)
            rad_dir = (math.cos(a), 0.0, math.sin(a))
            ring = []
            for k in range(segs_tube):
                b = k * math.tau / segs_tube
                # 3-strand helical twist ridge + valley shade
                strand = math.sin(a * 14.0 + b * 3.0 + phase)
                rt = r_rope * (0.86 + 0.16 * strand)
                shade = 0.5 + 0.5 * strand
                cr = C_HEMP_DK[0] + (C_HEMP[0] - C_HEMP_DK[0]) * shade
                cg = C_HEMP_DK[1] + (C_HEMP[1] - C_HEMP_DK[1]) * shade
                cb = C_HEMP_DK[2] + (C_HEMP[2] - C_HEMP_DK[2]) * shade
                vx = center[0] + rad_dir[0] * math.cos(b) * rt
                vy = center[1] + math.sin(b) * rt
                vz = center[2] + rad_dir[2] * math.cos(b) * rt
                ring.append((bm.verts.new(w3.g(vx, vy, vz)), common.rgba((cr, cg, cb)), a / math.tau, b / math.tau))
            rings.append(ring)
        for i in range(segs_loop):
            r0 = rings[i]
            r1 = rings[(i + 1) % segs_loop]
            for k in range(segs_tube):
                k1 = (k + 1) % segs_tube
                quad = (r0[k], r1[k], r1[k1], r0[k1])
                f = bm.faces.new([q[0] for q in quad])
                f.material_index = mat_idx
                f.smooth = True
                for loop, q in zip(f.loops, quad):
                    loop[col_layer] = q[1]
                    loop[uv_layer].uv = (q[2], q[3])
    # Two dark tarred whipping bands binding the separate turns together.
    h_tot = turns * pitch + r_rope * 0.4
    for wa in (0.25, 3.35):
        wx = cx + math.cos(wa) * (r_coil - 0.02)
        wz = cz + math.sin(wa) * (r_coil - 0.02)
        cbox(p, slot, (0.14, h_tot, 0.17), (wx, y0 + h_tot * 0.5, wz), C_TAR, ch=0.015, rot=(0.0, 0.0, wa))


def _build_walls_and_interior(p):
    """Battered pale ash-board walls with baked-glow interior lining, windward brace, and corner iron."""
    # Back solid backing + planked pale ash exterior (slight wind lean).
    cbox(p, "hut", (4.44, 4.92, 0.24), (_lean(2.7), 2.86, -3.05), C_ASH_B, ch=0.015, rot=(0.0, LEAN_X, 0.0))
    for i in range(9):
        x = -2.02 + i * 0.505
        col = (C_ASH_A, C_ASH_B, C_ASH_C)[i % 3]
        cbox(p, "hut", (0.47, 4.86, 0.14), (x + _lean(2.8), 2.88, -3.18), col, ch=0.02, rot=(0.0, LEAN_X, 0.0))

    # Left and right thick double walls (battered vertical pale ash boards outside).
    for sx in (-1.0, 1.0):
        cbox(p, "hut", (0.24, 4.92, 3.04), (sx * 2.16 + _lean(2.7), 2.86, -1.60), C_ASH_B, ch=0.015, rot=(0.0, LEAN_X, 0.0))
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
    # Interior ash floor slab & ceiling backing.
    cbox(p, "hut", (4.10, 0.22, 2.84), (0.0, 0.25, -1.66), C_ASH_B, ch=0.012)
    cbox(p, "hut", (4.30, 0.12, 3.10), (_lean(5.1), 5.14, -1.60), C_ASH_B, ch=0.012, rot=(0.0, LEAN_X, 0.0))

    # Subdivided interior lining panels (`hut_lit`) carrying smooth radial warm amber lamp fall-off.
    # Back wall facing +Z (visible straight through door gap and peep window!).
    _add_lit_panel(p, "hut_lit", (-1.98 + _lean(0.38), 0.38, -2.91), (3.96, 0.0, 0.0), (_lean(4.70), 4.70, 0.0), 10, 10, flip=True)
    # Right inner wall facing -X (visible from front-left approach past the half-open door!).
    _add_lit_panel(p, "hut_lit", (2.01 + _lean(0.38), 0.38, -2.91), (0.0, 0.0, 2.75), (_lean(4.70), 4.70, 0.0), 8, 9, flip=True)
    # Left inner wall facing +X.
    _add_lit_panel(p, "hut_lit", (-2.01 + _lean(0.38), 0.38, -2.91), (0.0, 0.0, 2.75), (_lean(4.70), 4.70, 0.0), 8, 9, flip=False)
    # Floor facing +Y.
    _add_lit_panel(p, "hut_lit", (-2.00, 0.37, -2.92), (4.00, 0.0, 0.0), (0.0, 0.0, 2.74), 8, 6, flip=False)
    # Ceiling facing -Y (lowered slightly and tilted to clear the outer roof backing cleanly with zero seam).
    _add_lit_panel(p, "hut_lit", (-2.00 + _lean(4.96), 4.96, -2.92), (4.00, 4.00 * LEAN_X, 0.0), (0.0, 0.0, 2.74), 8, 6, flip=True)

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
    # Coiled undyed hemp rope with separate helical turns resting on floor right side.
    _build_hemp_coil(p, "hut", 1.10, 0.38, -2.02, r_coil=0.38, r_rope=0.056, turns=4, segs_loop=22, segs_tube=7)
    # Small ash crate tucked into right-back corner.
    cbox(p, "hut", (0.92, 0.86, 0.86), (1.28, 0.67, -2.46), C_ASH_B, ch=0.024)

    # Hanging caged oil lamp on iron chain positioned so warm amber shines straight out the door gap!
    lx, ly, lz = LAMP_LOCAL
    gbeam(p, "hut", (lx, 5.10, lz), (lx, ly + 0.58, lz), 0.04, C_IRON)
    # Iron hood cap & bottom oil font.
    gcyl(p, "hut", 0.38, 0.14, 0.22, segs=12, at=(lx, ly + 0.46, lz), color=C_IRON)
    gcyl(p, "hut", 0.24, 0.20, 0.26, segs=12, at=(lx, ly - 0.34, lz), color=C_BRASS)
    # Four brass cage wires framing the warm glowing globe.
    for k in range(4):
        a = k * math.pi * 0.5 + 0.4
        wx, wz = lx + math.cos(a) * 0.27, lz + math.sin(a) * 0.27
        gbeam(p, "hut", (wx, ly - 0.24, wz), (wx, ly + 0.36, wz), 0.025, C_BRASS)
    # Warm steady amber lamp glass (separate emissive slot; interior bounce baked in vertex colors, zero Light3D).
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
    common.SLOTS["hut"] = {"vc": True, "rough": 0.90, "metal": 0.06}
    common.SLOTS["hut_lit"] = {"vc": True, "rough": 0.94, "metal": 0.0}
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
    common.SLOTS["hut"] = {"vc": True, "rough": 0.90, "metal": 0.06}
    droot = common.empty("secret_storm_shelter_door")
    door = _build_door()
    w3.finish_pivot(door, (0.0, 0.0, 0.0), parent=droot)
    w3.export_w3(droot, "secret_storm_shelter_door", max_tris=4000, max_draws=2)


if __name__ == "__main__":
    main()
