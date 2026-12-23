"""World 3 secret prop: secret_under_edge_ledge (hanging listening post beneath the Yard rim).

Replaces the bare brown box, teal box, and teal pole inside SecretUnderEdgeLedge
with a weathered ash-plank cradle carried on twin under-beams and iron straps,
dressed as a quiet listening post:
- Worn silvery-ash planked deck (9.0 x 6.5 m footprint, top at y = 0.45 m) with
  twin longitudinal under-beams, cross bearers, forged iron strap corners, and
  two forged rope shackles aligned with the suspension ropes at (±3.8, 0.45, +2.8).
- Dented forged-iron field radio on the center-back with chamfered housing,
  recessed speaker grille bars, twin brass/iron tuning dials, toggle switches,
  carry handles, and side junction box.
- Braced forged-iron aerial mast rising from the radio's rear mount cleanly up
  to LedgeRadio at y = 9.15 m (with lower collar gussets, diagonal stay struts,
  and ceramic insulator collars).
- Folded raw-linen sheet with stitched dark hem resting softly on the left deck.
- Low 3-legged ash stool and coiled spare hemp rope with dark tarred whipping
  bands on the right deck.
- Two rim-mounted forged iron anchor bollards/eyebolts (exported as a second mesh
  so Godot places them flush on the Yard granite lip where the ropes terminate).

Origin at deck center (y = 0.0; plank deck spans y = 0.0..0.45 m).
No teal, no red/orange, no text signs. Single vertex-colored PBR draw call for
the main ledge mesh (plus separate iron rim eyes mesh or merged cleanly).

Outputs:
  assets/models/world_three/secret_under_edge_ledge.glb
"""
import math
import os
import sys

import bmesh
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w3_common as w3  # noqa: E402
from _camp_w3_common import Part, cbox, gbeam, gcyl, ring_g  # noqa: E402
import common  # noqa: E402

# Pale weathered grey ash contrasts clearly with dark forged iron; undyed hemp is pale straw-grey matte.
C_ASH_A = (0.64, 0.62, 0.57)        # pale weathered grey ash plank
C_ASH_B = (0.55, 0.53, 0.49)        # slightly shaded grey ash plank
C_ASH_C = (0.72, 0.70, 0.64)        # sun-bleached center plank
C_ASH_DK = (0.42, 0.40, 0.37)       # under-beams, pegs, stool legs (still lighter than iron)
C_IRON = (0.12, 0.13, 0.15)         # forged dark dented iron
C_IRON_DK = (0.08, 0.09, 0.10)      # soot/oil recesses, grille recess
C_IRON_EDGE = (0.25, 0.26, 0.28)    # rubbed bolt heads, dial bezels, dents
C_BRASS = (0.60, 0.47, 0.26)        # muted aged brass dial pointers / latches
C_LINEN = (0.86, 0.82, 0.72)        # raw unbleached folded linen sheet
C_LINEN_HEM = (0.60, 0.56, 0.48)    # weathered stitched fold / hem
C_HEMP = (0.68, 0.66, 0.60)         # pale straw-grey matte undyed hemp rope coil
C_HEMP_DK = (0.49, 0.47, 0.42)      # twisted strand valley shade
C_TAR = (0.10, 0.09, 0.09)          # dark tarred whipping bands
C_INSUL = (0.38, 0.27, 0.18)        # glazed brown ceramic insulator


def _build_deck(p):
    """9.0 x 6.5 m worn ash-plank cradle carried on twin beams with iron corner straps."""
    deck_w, deck_d = 9.0, 6.5
    plank_y = 0.34
    plank_h = 0.20
    # Twin longitudinal under-beams and four transverse joists beneath planks.
    for bx in (-3.55, 0.0, 3.55):
        cbox(p, "mat", (0.42, 0.40, deck_d - 0.18), (bx, 0.04, 0.0), C_ASH_DK, ch=0.025)
    for jz in (-2.75, -0.92, 0.92, 2.75):
        cbox(p, "mat", (deck_w - 0.24, 0.30, 0.34), (0.0, 0.08, jz), C_ASH_DK, ch=0.022)

    # Eleven individual weathered ash planks with subtle height/tilt/width variation.
    n_planks = 11
    gap = 0.045
    pw = (deck_d - gap * (n_planks - 1)) / n_planks
    for i in range(n_planks):
        pz = -deck_d * 0.5 + pw * 0.5 + i * (pw + gap)
        col = (C_ASH_A, C_ASH_B, C_ASH_C)[(i * 2 + (i // 3)) % 3]
        # Slight hand-laid wear & camber variation.
        dy = 0.012 * math.sin(i * 1.9 + 0.4)
        len_j = deck_w + 0.10 * math.sin(i * 2.7)
        cbox(p, "mat", (len_j, plank_h, pw), (0.0, plank_y + dy, pz), col, ch=0.024)
        # Small iron nail heads along outer beam lines.
        if i % 2 == 0:
            for nx in (-3.55, 3.55):
                cbox(p, "mat", (0.07, 0.03, 0.07), (nx, plank_y + dy + plank_h * 0.5 + 0.008, pz), C_IRON_EDGE)

    # Low ash curb rail along front/sides so items look kept off the edge.
    cbox(p, "mat", (deck_w - 0.2, 0.16, 0.20), (0.0, 0.52, -deck_d * 0.5 + 0.14), C_ASH_B, ch=0.018)
    for sx in (-1.0, 1.0):
        cbox(p, "mat", (0.20, 0.16, deck_d - 0.4), (sx * (deck_w * 0.5 - 0.14), 0.52, 0.0), C_ASH_B, ch=0.018)

    # Forged iron corner straps wrapping plank ends + twin suspension shackles at (±3.8, 0.4, +2.8).
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            cx, cz = sx * (deck_w * 0.5 - 0.12), sz * (deck_d * 0.5 - 0.12)
            cbox(p, "mat", (0.48, 0.52, 0.16), (cx - sx * 0.14, 0.20, cz), C_IRON, ch=0.014)
            cbox(p, "mat", (0.16, 0.52, 0.48), (cx, 0.20, cz - sz * 0.14), C_IRON, ch=0.014)
        # Heavy forged iron shackle pad where each suspension hemp rope attaches.
        rx, rz = sx * 3.8, 2.8
        cbox(p, "mat", (0.58, 0.14, 0.58), (rx, 0.49, rz), C_IRON, ch=0.016)
        ring_g(p, "mat", 0.14, 0.24, 0.08, segs=12, at=(rx, 0.66, rz), color=C_IRON_EDGE)
        # Tarred rope whipping collar wrapping the eye base (seated firmly into shackle pad & ring).
        gcyl(p, "mat", 0.15, 0.14, 0.34, segs=10, at=(rx, 0.68, rz), color=C_TAR)


def _build_field_radio(p):
    """Dented forged-iron field radio replacing the teal cube (footprint ~2.8 x 2.2 x 2.0 m)."""
    # Heavy bolted skid feet sitting flush on deck top (y = 0.44).
    for sx in (-1.0, 1.0):
        cbox(p, "mat", (0.34, 0.18, 1.88), (sx * 1.10, 0.53, -0.02), C_ASH_DK, ch=0.02)
        for sz in (-0.72, 0.72):
            cbox(p, "mat", (0.40, 0.08, 0.24), (sx * 1.10, 0.64, sz), C_IRON, ch=0.01)

    # Main dented forged-iron cabinet shell with slightly canted rain hood & corner bands.
    cbox(p, "mat", (2.68, 1.86, 1.72), (0.0, 1.56, 0.0), C_IRON, ch=0.06)
    # Subtle rain-shedding sloped visor cap over front controls (-Z faces player).
    cbox(p, "mat", (2.82, 0.18, 2.04), (0.0, 2.52, -0.10), C_IRON_EDGE, ch=0.03, rot=(0.06, 0.0, 0.0))
    # Riveted side dent plates & corner angle brackets.
    for sx in (-1.0, 1.0):
        cbox(p, "mat", (0.12, 1.72, 0.16), (sx * 1.32, 1.56, -0.82), C_IRON_EDGE, ch=0.012)
        cbox(p, "mat", (0.12, 1.72, 0.16), (sx * 1.32, 1.56, 0.82), C_IRON_EDGE, ch=0.012)
        # Side carry handles.
        gbeam(p, "mat", (sx * 1.38, 1.78, -0.34), (sx * 1.56, 1.78, -0.24), 0.045, C_IRON_EDGE)
        gbeam(p, "mat", (sx * 1.56, 1.78, -0.24), (sx * 1.56, 1.78, 0.24), 0.045, C_IRON_EDGE)
        gbeam(p, "mat", (sx * 1.56, 1.78, 0.24), (sx * 1.38, 1.78, 0.34), 0.045, C_IRON_EDGE)
    # Slight hammered bevel plate on front-right mimicking a field dent.
    cbox(p, "mat", (0.68, 0.52, 0.08), (0.86, 1.06, -0.87), C_IRON_DK, ch=0.012, rot=(0.05, -0.07, 0.06))

    # Front control face (-Z facing outward toward the first-seen camera).
    # Left: recessed dark speaker box with horizontal forged louver slats.
    cbox(p, "mat", (1.16, 1.18, 0.10), (-0.58, 1.66, -0.86), C_IRON_DK, ch=0.015)
    for k in range(6):
        ly = 1.24 + k * 0.17
        cbox(p, "mat", (1.06, 0.055, 0.08), (-0.58, ly, -0.92), C_IRON_EDGE, ch=0.008)

    # Right: twin circular brass-bezel tuning dials & toggle switches.
    for dy, dr in ((1.92, 0.28), (1.38, 0.22)):
        gcyl(p, "mat", dr, dr * 0.92, 0.10, segs=14, at=(0.66, dy, -0.89), color=C_IRON_EDGE, rot=(math.pi * 0.5, 0.0, 0.0))
        gcyl(p, "mat", dr * 0.72, dr * 0.72, 0.12, segs=14, at=(0.66, dy, -0.90), color=C_IRON_DK, rot=(math.pi * 0.5, 0.0, 0.0))
        # Pointer bar (pure shape, no text).
        cbox(p, "mat", (0.04, dr * 0.62, 0.06), (0.66, dy + dr * 0.18, -0.97), C_BRASS, rot=(0.0, 0.0, 0.45 if dy > 1.6 else -0.65))
    # Lower toggle switches & coiled cord lead stub.
    for kx in (0.34, 0.66, 0.98):
        gcyl(p, "mat", 0.055, 0.045, 0.14, segs=8, at=(kx, 0.96, -0.90), color=C_BRASS, rot=(math.pi * 0.5, 0.0, 0.0))
    # Small side junction box where the receiver wire leaves.
    cbox(p, "mat", (0.42, 0.56, 0.52), (-0.02, 2.02, 0.94), C_IRON_EDGE, ch=0.02)
    gcyl(p, "mat", 0.11, 0.09, 0.22, segs=8, at=(-0.02, 2.34, 0.96), color=C_INSUL)


def _build_aerial_mast(p):
    """Braced forged-iron aerial mast carrying LedgeRadio up to y = 9.15 m."""
    # Flanged base shoe bolted to radio roof (y = 2.52).
    gcyl(p, "mat", 0.42, 0.36, 0.22, segs=10, at=(0.0, 2.66, 0.0), color=C_IRON_EDGE)
    # Tapered wrought-iron main mast from y = 2.62 to 9.55 (sits cleanly inside LedgeRadio collar).
    gbeam(p, "mat", (0.0, 2.62, 0.0), (0.0, 9.55, 0.0), 0.15, C_IRON)
    # Diagonal iron knee braces grounding mast into radio corners.
    for sx in (-1.0, 1.0):
        gbeam(p, "mat", (sx * 1.02, 2.56, -0.58), (0.0, 4.35, 0.0), 0.06, C_IRON_EDGE)
        gbeam(p, "mat", (sx * 1.02, 2.56, 0.58), (0.0, 4.35, 0.0), 0.06, C_IRON_EDGE)
    # Glazed brown ceramic insulator collars & horizontal antenna cross-bar near upper mast.
    for iy in (5.2, 7.1, 8.3):
        gcyl(p, "mat", 0.24, 0.24, 0.20, segs=10, at=(0.0, iy, 0.0), color=C_INSUL)
        gcyl(p, "mat", 0.28, 0.28, 0.08, segs=10, at=(0.0, iy + 0.14, 0.0), color=C_IRON_EDGE)
    # Short iron cross-arm + twin whip rods so silhouette reads clearly as a field aerial.
    cbox(p, "mat", (2.25, 0.10, 0.12), (0.0, 7.65, 0.0), C_IRON, ch=0.01)
    for sx in (-1.0, 1.0):
        gbeam(p, "mat", (sx * 1.05, 7.70, 0.0), (sx * 1.05, 9.25, 0.0), 0.032, C_IRON_EDGE)
        gbeam(p, "mat", (sx * 1.05, 7.62, 0.0), (0.0, 6.95, 0.0), 0.028, C_IRON_EDGE)
    # Support bracket cradling LedgeRadio at (0, 9.15, -0.42).
    gbeam(p, "mat", (0.0, 8.70, 0.0), (0.0, 9.10, -0.42), 0.085, C_IRON_EDGE)


def _build_listening_props(p):
    """Folded raw-linen sheet, low ash stool, and coiled spare hemp rope on the deck."""
    # Left deck: folded raw-linen sheet with stitched hem resting flat at y = 0.45.
    lx, lz = -2.55, -0.65
    cbox(p, "mat", (1.68, 0.14, 1.24), (lx, 0.52, lz), C_LINEN, ch=0.045, rot=(0.0, 0.0, 0.18))
    cbox(p, "mat", (1.52, 0.12, 1.06), (lx + 0.04, 0.64, lz - 0.04), C_LINEN, ch=0.042, rot=(0.0, 0.0, 0.14))
    # Top draped flap slightly overhanging.
    cbox(p, "mat", (1.28, 0.10, 0.88), (lx - 0.08, 0.74, lz + 0.08), C_LINEN_HEM, ch=0.036, rot=(0.04, 0.0, 0.24))
    # Small canvas-bound log roll / leather strap tying a rolled edge.
    gcyl(p, "mat", 0.22, 0.21, 1.22, segs=12, at=(lx - 0.58, 0.66, lz + 0.12), color=C_LINEN, rot=(math.pi * 0.5, 0.0, 0.18))
    for tz in (-0.34, 0.34):
        ring_g(p, "mat", 0.18, 0.25, 0.07, segs=12, at=(lx - 0.58 - tz * 0.18, 0.66, lz + 0.12 + tz * 0.98), color=C_TAR, rot=(math.pi * 0.5, 0.0, 0.18))

    # Right deck: low sturdy 3-legged ash stool facing the radio dials.
    sx, sz = 2.45, -1.15
    gcyl(p, "mat", 0.54, 0.51, 0.14, segs=14, at=(sx, 1.26, sz), color=C_ASH_C)
    for k in range(3):
        a = k * math.tau / 3.0 + 0.55
        fx, fz = sx + math.cos(a) * 0.44, sz + math.sin(a) * 0.44
        tx, tz = sx + math.cos(a) * 0.28, sz + math.sin(a) * 0.28
        gbeam(p, "mat", (fx, 0.44, fz), (tx, 1.22, tz), 0.068, C_ASH_DK)
    # Coiled spare undyed hemp rope with separate twisted turns & dark tarred whipping bands beside the stool.
    cx, cz = 2.68, 0.95
    bm = p.bm
    col_layer = bm.loops.layers.float_color.get("Color") or bm.loops.layers.float_color.new("Color")
    mat_idx = p._slot("mat")
    uv_layer = bm.loops.layers.uv.verify()
    r_rope = 0.068
    pitch = r_rope * 2.40
    turns = 5
    segs_loop = 26
    segs_tube = 8
    for t_idx in range(turns):
        rc = 0.60 - t_idx * 0.032
        yc = 0.46 + r_rope + t_idx * pitch
        phase = t_idx * 1.3
        rings = []
        for i in range(segs_loop):
            a = i * math.tau / segs_loop
            r_mod = rc + 0.015 * math.sin(a * 3.0 + phase)
            y_mod = yc + 0.012 * math.cos(a * 2.0 + phase)
            center = (cx + math.cos(a) * r_mod, y_mod, cz + math.sin(a) * r_mod)
            rad_dir = (math.cos(a), 0.0, math.sin(a))
            ring = []
            for k in range(segs_tube):
                b = k * math.tau / segs_tube
                strand = math.sin(a * 16.0 + b * 3.0 + phase)
                rt = r_rope * (0.85 + 0.17 * strand)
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
    h_tot = turns * pitch + r_rope * 0.4
    for wa in (0.3, 3.45):
        wx, wz = cx + math.cos(wa) * 0.55, cz + math.sin(wa) * 0.55
        cbox(p, "mat", (0.19, h_tot, 0.21), (wx, 0.46 + h_tot * 0.5, wz), C_TAR, ch=0.018, rot=(0.0, 0.0, wa))


def _build_rim_eyebolt():
    """Single forged iron anchor plate & eyebolt seated flat on the Yard rim (origin y = 0.0)."""
    p = Part("Base")
    cbox(p, "mat", (0.95, 0.26, 0.95), (0.0, 0.13, 0.0), C_IRON, ch=0.02)
    for bx in (-0.32, 0.32):
        for bz in (-0.32, 0.32):
            cbox(p, "mat", (0.12, 0.16, 0.12), (bx, 0.28, bz), C_IRON_EDGE)
    ring_g(p, "mat", 0.20, 0.34, 0.10, segs=12, at=(0.0, 0.44, 0.0), color=C_IRON_EDGE, rot=(math.pi * 0.5, 0.0, 0.0))
    gcyl(p, "mat", 0.18, 0.16, 0.34, segs=10, at=(0.0, 0.08, -0.18), color=C_TAR)
    return p


def main():
    w3.setup_w3_slots()
    common.SLOTS["mat"] = {"vc": True, "rough": 0.90, "metal": 0.04}
    root = common.empty("secret_under_edge_ledge")
    p = Part("Base")
    _build_deck(p)
    _build_field_radio(p)
    _build_aerial_mast(p)
    _build_listening_props(p)
    w3.finish_pivot(p, (0.0, 0.0, 0.0), parent=root)
    w3.export_w3(root, "secret_under_edge_ledge", max_tris=12000, max_draws=2)

    w3.setup_w3_slots()
    common.SLOTS["mat"] = {"vc": True, "rough": 0.90, "metal": 0.04}
    eroot = common.empty("secret_under_edge_rim_eye")
    ep = _build_rim_eyebolt()
    w3.finish_pivot(ep, (0.0, 0.0, 0.0), parent=eroot)
    w3.export_w3(eroot, "secret_under_edge_rim_eye", max_tris=1200, max_draws=1)


if __name__ == "__main__":
    main()
