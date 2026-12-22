"""The Waking boss — Dedicated Built Eye Housing & Pincers: waking_eye_head.glb.

The mine's 100-year-old ore sorter head (+Z toward the ball, ~11 m across, front lens apex at z=+6.62 m).
World 2 surfaces ONLY (plus a dedicated 512x512 thick-glass lens map with dirt, water lines, and scratch).

Existing fight nodes & pivots preserved:
  - HeadBody    : origin (0, 0, 0) — cast bell housing, rear hatch, hoses, cover plates, deep bolted eye barrel & reflector dish
  - HeadLamp    : origin (0, 0, 3.85) — deep recessed glowing filament coil & amber halo ring (NOT a flat white disc!)
  - Jaw_L       : origin (-4.2, -0.3, 2.9), pivot axis +Z — 5 m curved sorting pincer (+ Jaw_LLamp caged bulkhead lamp)
  - Jaw_R       : origin (+4.2, -0.3, 2.9), pivot axis +Z — 5 m curved sorting pincer (+ Jaw_RLamp caged bulkhead lamp)
  - Rotor       : origin (0.0, -1.1, 0.0), pivot axis +Y — underside sorting vane ring

New articulated eye nodes & pivots (for blink, narrow, and look-away in fight code):
  - EyePupil        : origin (0, 0, 4.75) — dark oiled optical shutter boss with 3-vane spider struts (translate XY to look away)
  - EyeIrisOuter    : origin (0, 0, 5.15) — parent of IrisOuter_0..7 (each blade pivoted at rim on axis +Z; +rot closes)
  - EyeIrisInner    : origin (0, 0, 5.42) — parent of IrisInner_0..7 (each blade pivoted at rim on axis +Z; -rot closes)
  - EyeLens         : origin (0, 0, 5.80) — thick convex glass dome with bevelled edge, grime, water lines & scratch
  - EyeLid          : origin (0, 0, 4.95), pivot axis +X — heavy riveted steel plate eyelid concentric with lens
                      (rotation.x: -0.82 awake open, -0.05 half-down asleep, +0.55 fully shut blink)

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/bosses/waking_eye_head.py
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
W2_DIR = os.path.normpath(os.path.join(HERE, "..", "world_two"))
for _d in (W2_DIR, os.path.dirname(HERE)):
    if _d not in sys.path:
        sys.path.insert(0, _d)
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gbeam, g  # noqa: E402
import common  # noqa: E402

TEX_DIR = os.path.normpath(os.path.join(HERE, "..", "..", "..", "assets", "textures", "bosses"))

# Sorter machine vertex-color palette (multiplied over nb3_w2_quarry_iron)
C_MINT = (0.50, 0.72, 0.65)
C_MINT_DK = (0.34, 0.50, 0.45)
C_CAST = (0.46, 0.48, 0.50)
C_OIL = (0.18, 0.17, 0.16)
C_BARE = (0.86, 0.88, 0.90)
C_RUST = (0.58, 0.30, 0.18)
C_BRASS_WARM = (0.76, 0.55, 0.30)
C_COPPER_DARK = (0.42, 0.25, 0.16)


def mcyl(p, slot, r1, r2, depth, segs, at, rot=(0.0, 0.0, 0.0), color=None):
    return p.cyl(slot, r1, r2, depth, segs=segs, loc=g(*at), rot=rot, color=color)


def mbox(p, slot, size, at, g_rot=(0.0, 0.0, 0.0), color=None):
    b_rot = (g_rot[0], -g_rot[2], g_rot[1])
    return p.box(slot, (size[0], size[2], size[1]), loc=g(*at), rot=b_rot, color=color)


def setup_waking_slots():
    common.reset()
    common.SLOTS["steel"] = {"vc": True, "rough": 0.62, "metal": 0.56}
    common.SLOTS["lamp"] = {"color": "ffaa36", "emit": 2.6, "rough": 0.16}
    common.SLOTS["glass"] = {"color": "a8be9a", "rough": 0.10, "metal": 0.08}


def _fbm(x, y):
    """Deterministic multi-octave irregular noise (no regular sine stripes!)."""
    acc = np.zeros_like(x, dtype=np.float32)
    amp = 0.5
    freq = 1.0
    for phase_x, phase_y, ang in ((0.3, 1.1, 0.0), (2.7, 0.4, 0.9), (1.3, 3.8, 1.8), (4.1, 2.2, 2.5), (0.9, 5.1, 0.4)):
        ca, sa = math.cos(ang), math.sin(ang)
        rx = (x * ca - y * sa) * freq + phase_x
        ry = (x * sa + y * ca) * freq + phase_y
        wave = np.sin(rx * 5.2 + np.cos(ry * 4.7) * 1.3) * np.cos(ry * 5.8 - np.sin(rx * 3.9) * 1.1)
        acc += (wave * 0.5 + 0.5) * amp
        amp *= 0.52
        freq *= 2.08
    return np.clip(acc / 1.02, 0.0, 1.0)


def _generate_glass_textures():
    """Paint 512x512 thick lamp-glass albedo (with alpha) & roughness: natural grime, tide lines, sharp scratch."""
    os.makedirs(TEX_DIR, exist_ok=True)
    n = 512
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    nx = (xx / (n - 1)) * 2.0 - 1.0
    ny = (yy / (n - 1)) * 2.0 - 1.0
    rr = np.sqrt(nx * nx + ny * ny)

    grime = _fbm(nx * 1.4, ny * 1.4)
    fine = _fbm(nx * 4.8 + 3.1, ny * 4.8 - 1.7)
    blotch = np.clip((grime * 0.65 + fine * 0.35 - 0.32) / 0.55, 0.0, 1.0)

    # Clear slightly greenish-amber thick lamp glass across upper interior
    rgb_r = np.full((n, n), 0.52, dtype=np.float32)
    rgb_g = np.full((n, n), 0.63, dtype=np.float32)
    rgb_b = np.full((n, n), 0.52, dtype=np.float32)
    alpha = np.full((n, n), 0.16, dtype=np.float32)
    rough = np.full((n, n), 0.06, dtype=np.float32)

    # Thick bevelled rim tint & oil seepage near edge (r > 0.72)
    edge = np.clip((rr - 0.70) / 0.28, 0.0, 1.0)
    oil_edge = edge * (0.65 + 0.35 * grime)
    rgb_r = rgb_r * (1.0 - oil_edge * 0.62) + 0.20 * oil_edge * 0.62
    rgb_g = rgb_g * (1.0 - oil_edge * 0.52) + 0.26 * oil_edge * 0.52
    rgb_b = rgb_b * (1.0 - oil_edge * 0.66) + 0.17 * oil_edge * 0.66
    alpha = np.maximum(alpha, 0.16 + oil_edge * 0.58)
    rough = np.maximum(rough, 0.06 + oil_edge * 0.44)

    # Lower-half settled silt, soot & mineral haze (irregular top boundary)
    dirt_band = np.clip((-ny - 0.08 + (grime - 0.5) * 0.34) / 0.56, 0.0, 1.0)
    dirt_amt = dirt_band * (0.35 + 0.65 * blotch)
    rgb_r = rgb_r * (1.0 - dirt_amt * 0.78) + 0.30 * dirt_amt * 0.78
    rgb_g = rgb_g * (1.0 - dirt_amt * 0.78) + 0.23 * dirt_amt * 0.78
    rgb_b = rgb_b * (1.0 - dirt_amt * 0.78) + 0.15 * dirt_amt * 0.78
    alpha = np.clip(alpha + dirt_amt * 0.46, 0.0, 0.88)
    rough = np.clip(rough + dirt_amt * 0.74, 0.06, 0.94)

    # Three faint, nearly-level irregular old water tide lines with broken mineral crusts on lower half
    for level, strength, width in ((-0.20, 0.58, 0.011), (-0.44, 0.76, 0.015), (-0.67, 0.62, 0.012)):
        drift = (grime - 0.5) * 0.022 + (fine - 0.5) * 0.010
        d = ny - (level + drift)
        crust = 0.35 + 0.65 * np.clip(fine * 1.25 - 0.15, 0.0, 1.0)
        line = np.exp(-(d * d) / (width * width)) * strength * crust
        # Faint soft wash settling just beneath each tide line
        wash = np.clip(-d / 0.085, 0.0, 1.0) * np.exp(-np.maximum(0.0, -d) / 0.055) * (d < 0.0) * 0.32 * crust * strength
        mark = np.clip(line + wash, 0.0, 1.0)
        rgb_r = rgb_r * (1.0 - mark * 0.72) + 0.56 * mark * 0.72
        rgb_g = rgb_g * (1.0 - mark * 0.72) + 0.46 * mark * 0.72
        rgb_b = rgb_b * (1.0 - mark * 0.72) + 0.31 * mark * 0.72
        alpha = np.clip(alpha + mark * 0.36, 0.0, 0.90)
        rough = np.clip(rough + mark * 0.70, 0.06, 0.96)

    # Sparse irregular oil drips running down from top bezel
    for dx, dlen, dw, da in ((-0.54, 0.38, 0.018, 0.30), (-0.18, 0.28, 0.013, 0.24), (0.29, 0.44, 0.021, 0.34), (0.61, 0.25, 0.015, 0.22)):
        dy = 0.98 - ny
        mask_y = np.clip(dy / 0.04, 0.0, 1.0) * np.clip((dlen - dy) / 0.18, 0.0, 1.0)
        wob = (fine - 0.5) * 0.009
        drip = np.exp(-((nx - dx - wob) ** 2) / (dw * dw)) * mask_y * da
        rgb_r = rgb_r * (1.0 - drip * 0.6) + 0.16 * drip * 0.6
        rgb_g = rgb_g * (1.0 - drip * 0.6) + 0.12 * drip * 0.6
        rgb_b = rgb_b * (1.0 - drip * 0.6) + 0.08 * drip * 0.6
        alpha = np.clip(alpha + drip * 0.65, 0.0, 0.90)
        rough = np.clip(rough + drip * 0.55, 0.06, 0.95)

    # ONE sharp brittle diagonal scratch across the front lens (nearly straight!)
    ax, ay = -0.66, 0.54
    bx, by = 0.54, -0.50
    abx, aby = bx - ax, by - ay
    t = np.clip(((nx - ax) * abx + (ny - ay) * aby) / (abx * abx + aby * aby), 0.0, 1.0)
    px = ax + abx * t + (fine - 0.5) * 0.006
    py = ay + aby * t + (grime - 0.5) * 0.005
    ds = np.sqrt((nx - px) ** 2 + (ny - py) ** 2)
    taper = np.clip(np.sin(t * math.pi) * 2.2, 0.0, 1.0)
    scratch = np.exp(-(ds * ds) / (0.0055 * 0.0055)) * taper
    scratch_hi = np.exp(-(ds * ds) / (0.0022 * 0.0022)) * taper
    rgb_r = np.clip(rgb_r * (1.0 - scratch * 0.72) + 0.95 * scratch * 0.72 + scratch_hi * 0.25, 0.0, 1.0)
    rgb_g = np.clip(rgb_g * (1.0 - scratch * 0.72) + 0.97 * scratch * 0.72 + scratch_hi * 0.25, 0.0, 1.0)
    rgb_b = np.clip(rgb_b * (1.0 - scratch * 0.72) + 0.92 * scratch * 0.72 + scratch_hi * 0.25, 0.0, 1.0)
    alpha = np.clip(alpha + scratch * 0.80, 0.0, 0.96)
    rough = np.clip(rough + scratch * 0.86, 0.06, 0.98)

    # Save albedo RGBA PNG
    rgba = np.stack([rgb_r, rgb_g, rgb_b, alpha], axis=-1).reshape(-1)
    albedo_path = os.path.join(TEX_DIR, "waking_eye_glass_albedo.png")
    img_a = bpy.data.images.new("waking_eye_glass_albedo", width=n, height=n, alpha=True)
    img_a.pixels.foreach_set(rgba)
    img_a.filepath_raw = albedo_path
    img_a.file_format = "PNG"
    img_a.save()

    # Save roughness PNG
    r_rgba = np.stack([rough, rough, rough, np.ones_like(rough)], axis=-1).reshape(-1)
    rough_path = os.path.join(TEX_DIR, "waking_eye_glass_rough.png")
    img_r = bpy.data.images.new("waking_eye_glass_rough", width=n, height=n, alpha=False)
    img_r.pixels.foreach_set(r_rgba)
    img_r.filepath_raw = rough_path
    img_r.file_format = "PNG"
    img_r.save()
    return albedo_path, rough_path


def _add_hex_ring_bolts(part, cx, cy, cz, r, count, normal_axis="z", bolt_r=0.11, bolt_h=0.12, color=C_BARE):
    for i in range(count):
        a = math.tau * i / count
        if normal_axis == "z":
            w2.hex_bolt(part, "steel", (cx + math.cos(a) * r, cy + math.sin(a) * r, cz), (0, 0, 1), r=bolt_r, h=bolt_h, color=color)
        else:
            w2.hex_bolt(part, "steel", (cx + math.cos(a) * r, cy, cz + math.sin(a) * r), (0, 1, 0), r=bolt_r, h=bolt_h, color=color)


def _build_head_body(root):
    p = Part("HeadBody")

    # 1. Main cast-iron bell housing (~10.8 m across at equator, shifted back to bz=-1.75
    #    so the front wall stops at z~+3.63 m, leaving the ENTIRE 3 m eye barrel wide open!)
    bz = -1.75
    mcyl(p, "steel", 4.65, 5.25, 1.80, 16, (0.0, -1.05, bz), color=C_CAST)
    mcyl(p, "steel", 5.25, 5.38, 1.50, 16, (0.0, 0.55, bz), color=C_MINT)
    mcyl(p, "steel", 5.38, 4.72, 1.35, 16, (0.0, 1.92, bz), color=C_MINT_DK)
    mcyl(p, "steel", 4.72, 3.65, 0.95, 16, (0.0, 3.02, bz), color=C_RUST)
    mcyl(p, "steel", 3.65, 2.95, 0.65, 16, (0.0, 3.72, bz), color=C_OIL)
    w2.ring_g(p, "steel", 4.85, 5.56, 0.54, segs=20, at=(0.0, 0.10, bz), color=C_BRASS_WARM)
    _add_hex_ring_bolts(p, 0.0, 0.38, bz, 5.28, 16, normal_axis="y", bolt_r=0.14, bolt_h=0.14, color=C_BARE)
    # Recessed dark iron upper collar band (zero protruding glowing ears)
    w2.ring_g(p, "steel", 4.65, 5.02, 0.24, segs=24, at=(0.0, 1.98, bz), color=C_OIL)

    # 8 radial vertical cast stiffening ribs around the bell back & flanks
    for i in range(8):
        a = math.tau * i / 8.0 + math.pi / 8.0
        if math.cos(a) > 0.62:
            continue
        sx, sz = math.sin(a), math.cos(a)
        gbeam(p, "steel", (sx * 4.95, -1.65, bz + sz * 4.95), (sx * 4.55, 2.85, bz + sz * 4.55), 0.52, C_RUST if i % 2 else C_CAST)

    # Rear counterweight / maintenance hatch on -Z back face
    cbox(p, "steel", (4.6, 3.2, 1.25), (0.0, 0.35, bz - 4.95), C_MINT_DK, ch=0.06)
    cbox(p, "steel", (3.8, 2.4, 0.36), (0.0, 0.35, bz - 5.58), C_OIL, ch=0.04)
    for bx in (-1.55, 0.0, 1.55):
        for by in (-0.65, 1.35):
            w2.hex_bolt(p, "steel", (bx, by, bz - 5.75), (0, 0, -1), r=0.13, h=0.12, color=C_BARE)

    # 2. Shoulder cheeks joining bell housing flanks solidly to jaw hinge bosses at (+-4.2, -0.3, 2.9)
    for sx in (-1.0, 1.0):
        gbeam(p, "steel", (sx * 3.55, 0.0, bz + 2.4), (sx * 4.2, -0.3, 2.9), 1.48, C_CAST)
        mcyl(p, "steel", 1.18, 1.18, 1.35, 14, (sx * 4.2, -0.3, 2.9), rot=(math.pi / 2, 0, 0), color=C_OIL)
        w2.ring_g(p, "steel", 0.96, 1.42, 0.42, segs=14, at=(sx * 4.2, -0.3, 2.9), rot=(math.pi / 2, 0, 0), color=C_BRASS_WARM)

    # 3. Forward cast-iron eye turret box, bent cover plates, repair patches, and hydraulic hoses
    #    Box sits cleanly at z=1.90..3.60 m (rear of barrel, ZERO occlusion inside bore!)
    cbox(p, "steel", (6.3, 5.0, 1.70), (0.0, 0.05, 2.75), C_MINT, ch=0.08)
    for sx in (-1.0, 1.0):
        mbox(p, "steel", (0.28, 2.35, 1.75), (sx * 3.20, 0.52, 2.75), (0.0, 0.0, sx * 0.08), color=C_CAST)
        for rz in (2.15, 3.30):
            for ry in (-0.32, 1.32):
                w2.hex_bolt(p, "steel", (sx * 3.32, ry, rz), (sx, 0, 0), r=0.08, h=0.16, color=C_BARE)
        cbox(p, "steel", (0.22, 1.12, 1.48), (sx * 3.18, -1.25, 2.85), C_RUST if sx < 0 else C_OIL, ch=0.025)
        for rz in (2.35, 3.35):
            w2.hex_bolt(p, "steel", (sx * 3.28, -1.25, rz), (sx, 0, 0), r=0.07, h=0.14, color=C_BARE)
        # Side mounting trunnions for EyeLid pivot at (sx*2.78, 0.0, 4.95)
        gbeam(p, "steel", (sx * 2.85, 0.0, 3.35), (sx * 2.85, 0.0, 4.95), 0.72, C_CAST)
        mcyl(p, "steel", 0.52, 0.52, 0.58, 12, (sx * 2.88, 0.0, 4.95), rot=(0, math.pi / 2, 0), color=C_OIL)
        w2.hex_bolt(p, "steel", (sx * 3.16, 0.0, 4.95), (sx, 0, 0), r=0.18, h=0.16, color=C_BARE)
        # Curved hydraulic hoses bridging turret side -> jaw hinge boss
        w2.cable_tube(p, "steel", [
            (sx * 3.10, 1.85, 2.40),
            (sx * 4.15, 1.70, 2.55),
            (sx * 4.70, 0.85, 2.75),
            (sx * 4.55, 0.15, 2.85),
        ], r=0.16, segs=8, color=C_OIL)
        w2.cable_tube(p, "steel", [
            (sx * 3.10, 1.35, 2.00),
            (sx * 4.35, 1.15, 2.15),
            (sx * 4.95, 0.45, 2.45),
            (sx * 4.60, -0.15, 2.75),
        ], r=0.11, segs=6, color=C_RUST)

    # 4. DEEP HOLLOW IRON EYE BARREL (wide open from z=3.70 -> 6.08, ZERO boolean needed!)
    # Dark copper-iron reflector backplate closing the rear of the barrel at z=3.60..3.84
    mcyl(p, "steel", 2.28, 2.28, 0.30, 24, (0.0, 0.0, 3.68), rot=(math.pi / 2, 0, 0), color=C_COPPER_DARK)
    w2.ring_g(p, "steel", 1.76, 2.24, 0.24, segs=24, at=(0.0, 0.0, 3.86), rot=(math.pi / 2, 0, 0), color=C_OIL)
    # Stepped hollow barrel walls (r_in=2.14..2.22, r_out=2.66..2.88)
    w2.ring_g(p, "steel", 2.18, 2.88, 1.25, segs=24, at=(0.0, 0.0, 4.32), rot=(math.pi / 2, 0, 0), color=C_CAST)
    w2.ring_g(p, "steel", 2.14, 2.74, 1.05, segs=24, at=(0.0, 0.0, 5.26), rot=(math.pi / 2, 0, 0), color=C_MINT_DK)
    # Internal dark oiled baffle steps inside barrel
    w2.ring_g(p, "steel", 1.98, 2.26, 0.24, segs=24, at=(0.0, 0.0, 4.58), rot=(math.pi / 2, 0, 0), color=C_OIL)
    w2.ring_g(p, "steel", 2.02, 2.24, 0.20, segs=24, at=(0.0, 0.0, 5.04), rot=(math.pi / 2, 0, 0), color=C_OIL)
    # Heavy outer aged-brass flanged bezel collar framing the bulging glass lens + 16 bare-steel hex bolts
    w2.ring_g(p, "steel", 2.04, 2.76, 0.56, segs=24, at=(0.0, 0.0, 5.84), rot=(math.pi / 2, 0, 0), color=C_BRASS_WARM)
    w2.ring_g(p, "steel", 2.02, 2.28, 0.22, segs=24, at=(0.0, 0.0, 6.06), rot=(math.pi / 2, 0, 0), color=C_OIL)
    _add_hex_ring_bolts(p, 0.0, 0.0, 6.12, 2.44, 16, normal_axis="z", bolt_r=0.12, bolt_h=0.15, color=C_BARE)

    # 5. Heavy sloping riveted brow visor plates above the barrel (clears EyeLid travel!)
    for sx in (-1.0, 1.0):
        mbox(p, "steel", (4.7, 0.78, 1.65), (sx * 2.15, 2.68, 4.45), (0.08, 0.0, -sx * 0.14), color=C_BRASS_WARM)
        mbox(p, "steel", (4.2, 0.28, 1.25), (sx * 2.10, 3.12, 4.35), (0.08, 0.0, -sx * 0.14), color=C_MINT)
        for bx in (0.6, 1.9, 3.2):
            by = 2.68 - (bx - 2.15) * 0.14
            w2.hex_bolt(p, "steel", (sx * bx, by, 5.26), (0, 0, 1), r=0.10, h=0.22, color=C_BARE)

    # Vertical oil-drip streaks under lower bezel rim
    for ox in (-1.15, -0.42, 0.52, 1.28):
        cbox(p, "steel", (0.24, 0.52, 0.16), (ox, -2.35, 5.72), C_OIL, ch=0.01)

    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=g(0.0, 0.0, 0.0), parent=root)


def _build_head_lamp(root):
    """Deep recessed tungsten filament lamp & glowing amber halo ring (far back at z=4.12)."""
    lamp = Part("HeadLamp")
    # Mounting stems & glowing filament coils anchored into reflector dish (z=3.48)
    for sx in (-1.0, 1.0):
        w2.cable_tube(lamp, "lamp", [
            (sx * 0.42, -0.95, 3.50),
            (sx * 0.52, -0.25, 4.02),
            (sx * 0.68, 0.68, 4.24),
            (sx * 0.34, 1.12, 4.18),
            (0.0, 1.18, 4.14),
        ], r=0.13, segs=8, color=(1.0, 0.72, 0.24))
    # Secondary inner glowing horseshoe filament thread visible around the pupil
    w2.cable_tube(lamp, "lamp", [
        (-1.18, -0.62, 4.16),
        (-1.32, 0.28, 4.28),
        (-0.86, 1.22, 4.30),
        (0.0, 1.46, 4.30),
        (0.86, 1.22, 4.30),
        (1.32, 0.28, 4.28),
        (1.18, -0.62, 4.16),
    ], r=0.11, segs=8, color=(1.0, 0.84, 0.38))
    # Bright recessed circular amber halo reflector ring framing the dark pupil at 60 m!
    w2.ring_g(lamp, "lamp", 1.12, 1.88, 0.28, segs=28, at=(0.0, 0.0, 4.10), rot=(math.pi / 2, 0, 0),
              color=(1.0, 0.68, 0.20))
    # Inner hot glowing collar thread directly behind pupil silhouette
    w2.ring_g(lamp, "lamp", 0.90, 1.16, 0.16, segs=24, at=(0.0, 0.0, 4.24), rot=(math.pi / 2, 0, 0),
              color=(1.0, 0.90, 0.44))
    # Two vertical anchoring stems seating coil back into reflector dish (L35 clean!)
    for sx in (-1.0, 1.0):
        gbeam(lamp, "lamp", (sx * 0.42, -0.95, 3.45), (sx * 0.42, -0.95, 4.10), 0.15, (1.0, 0.56, 0.14))

    bmesh.ops.recalc_face_normals(lamp.bm, faces=lamp.bm.faces[:])
    lamp.to_object(origin=g(0.0, 0.0, 4.12), parent=root)


def _build_pupil(root):
    """Dark oiled optical pupil/baffle mounted on 3-vane iron spider struts (translate XY to look away)."""
    p = Part("EyePupil")
    # Crisp dark oiled central disc + beveled brass collar rim so pupil reads sharply from 60 m!
    mcyl(p, "steel", 0.84, 0.76, 0.38, 20, (0.0, 0.0, 4.78), rot=(math.pi / 2, 0, 0), color=C_OIL)
    w2.ring_g(p, "steel", 0.72, 0.90, 0.14, segs=20, at=(0.0, 0.0, 4.90), rot=(math.pi / 2, 0, 0), color=C_BRASS_WARM)
    mcyl(p, "steel", 0.62, 0.62, 0.16, 16, (0.0, 0.0, 4.95), rot=(math.pi / 2, 0, 0), color=(0.05, 0.05, 0.06))
    # Three iron spider vanes connecting pupil solidly back into the barrel wall ring
    for i in range(3):
        a = math.tau * i / 3.0 + math.pi / 6.0
        sx, sy = math.cos(a), math.sin(a)
        gbeam(p, "steel", (sx * 0.70, sy * 0.70, 4.72), (sx * 2.04, sy * 2.04, 4.56), 0.10, C_OIL)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=g(0.0, 0.0, 4.82), parent=root)


def _build_iris_rings(root):
    """Two counter-wound articulated rings of 8 overlapping shutter blades."""
    outer_grp = common.empty("EyeIrisOuter", loc=g(0.0, 0.0, 5.15), parent=root)
    inner_grp = common.empty("EyeIrisInner", loc=g(0.0, 0.0, 5.42), parent=root)

    for grp, prefix, count, cz, r_piv, r_in, r_out, ang_step, col_a, col_b, edge_col in (
        (outer_grp, "IrisOuter", 8, 5.15, 2.02, 1.44, 2.16, 0.44, C_OIL, C_CAST, C_RUST),
        (inner_grp, "IrisInner", 8, 5.42, 1.98, 1.32, 2.10, -0.44, C_CAST, C_MINT_DK, C_BARE),
    ):
        phase = 0.0 if ang_step > 0 else math.pi / count
        for i in range(count):
            a = math.tau * i / count + phase
            px, py = math.cos(a) * r_piv, math.sin(a) * r_piv
            blade = Part(f"{prefix}_{i}")
            a0 = a - 0.14 if ang_step > 0 else a + 0.14
            a1 = a + ang_step
            p0 = (math.cos(a0) * r_in, math.sin(a0) * r_in, cz + 0.02)
            p1 = (math.cos(a1) * r_in, math.sin(a1) * r_in, cz + 0.02)
            p2 = (math.cos(a1) * r_out, math.sin(a1) * r_out, cz + 0.02)
            p3 = (math.cos(a0) * r_out, math.sin(a0) * r_out, cz + 0.05)
            col = col_a if i % 2 == 0 else col_b
            w2.slab_quad(blade, "steel", p0, p1, p2, p3, 0.11, color=col)
            # Pivot boss seated cleanly into barrel wall
            mcyl(blade, "steel", 0.16, 0.16, 0.18, 8, (px, py, cz + 0.02), rot=(math.pi / 2, 0, 0), color=C_OIL)
            # Bright inner leading edge lip catching filament glow
            gbeam(blade, "steel", (p0[0], p0[1], cz + 0.055), (p1[0], p1[1], cz + 0.055), 0.04, edge_col)
            bmesh.ops.recalc_face_normals(blade.bm, faces=blade.bm.faces[:])
            blade.to_object(origin=g(px, py, cz), parent=grp)


def _build_lens(root, albedo_path, rough_path):
    """Thick convex bulging glass dome with real 0.30 m bevelled rim edge & custom dirt/water/scratch UVs."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    segs = 32
    rings = 8
    r_max = 2.10
    z_rim_back = 5.66
    z_rim_front = 5.96
    bulge = 0.66

    # Build front convex dome (z = z_rim_front -> z_rim_front + bulge)
    center_front = bm.verts.new(g(0.0, 0.0, z_rim_front + bulge))
    ring_verts_f = []
    for ri in range(1, rings + 1):
        t = ri / rings
        r = math.sin(t * math.pi * 0.5) * r_max
        z = z_rim_front + math.cos(t * math.pi * 0.5) * bulge
        rv = []
        for si in range(segs):
            a = math.tau * si / segs
            rv.append(bm.verts.new(g(math.cos(a) * r, math.sin(a) * r, z)))
        ring_verts_f.append(rv)

    # Thick stepped rim edge cylinder + flat back face seated into iron bezel
    ring_verts_b = []
    for si in range(segs):
        a = math.tau * si / segs
        ring_verts_b.append(bm.verts.new(g(math.cos(a) * r_max, math.sin(a) * r_max, z_rim_back)))
    center_back = bm.verts.new(g(0.0, 0.0, z_rim_back))

    def _assign_uv(face):
        for loop in face.loops:
            # Blender loc g(x, y, z) = (x, -z, y) -> Godot x = v.x, Godot y = v.z
            gx = loop.vert.co.x
            gy = loop.vert.co.z
            u = 0.5 + (gx / r_max) * 0.49
            v = 0.5 + (gy / r_max) * 0.49
            loop[uv_layer].uv = (u, v)

    for si in range(segs):
        sn = (si + 1) % segs
        f = bm.faces.new((center_front, ring_verts_f[0][si], ring_verts_f[0][sn]))
        _assign_uv(f)
    for ri in range(rings - 1):
        for si in range(segs):
            sn = (si + 1) % segs
            f = bm.faces.new((ring_verts_f[ri][si], ring_verts_f[ri + 1][si], ring_verts_f[ri + 1][sn], ring_verts_f[ri][sn]))
            _assign_uv(f)
    # Thick outer bevelled rim edge (catches crisp glass rim light!)
    for si in range(segs):
        sn = (si + 1) % segs
        f = bm.faces.new((ring_verts_f[-1][si], ring_verts_b[si], ring_verts_b[sn], ring_verts_f[-1][sn]))
        _assign_uv(f)
    # Back cap (so glass is a closed manifold lens with zero flipped normals)
    for si in range(segs):
        sn = (si + 1) % segs
        f = bm.faces.new((center_back, ring_verts_b[sn], ring_verts_b[si]))
        _assign_uv(f)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    mesh = bpy.data.meshes.new("EyeLens")
    bm.to_mesh(mesh)
    bm.free()
    for poly in mesh.polygons:
        poly.use_smooth = True

    mat = bpy.data.materials.new("glass")
    mat.use_nodes = True
    mat.blend_method = "BLEND" if hasattr(mat, "blend_method") else "OPAQUE"
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    tex_a = nodes.new("ShaderNodeTexImage")
    tex_a.image = bpy.data.images.load(albedo_path, check_existing=True)
    tex_r = nodes.new("ShaderNodeTexImage")
    tex_r.image = bpy.data.images.load(rough_path, check_existing=True)
    tex_r.image.colorspace_settings.name = "Non-Color"
    links.new(tex_a.outputs["Color"], bsdf.inputs["Base Color"])
    links.new(tex_a.outputs["Alpha"], bsdf.inputs["Alpha"])
    links.new(tex_r.outputs["Color"], bsdf.inputs["Roughness"])
    bsdf.inputs["IOR"].default_value = 1.52
    mesh.materials.append(mat)

    obj = bpy.data.objects.new("EyeLens", mesh)
    bpy.context.collection.objects.link(obj)
    obj.matrix_world = Matrix.Translation(g(0.0, 0.0, 0.0))
    # Shift pivot cleanly to (0, 0, 5.80) in Godot space
    pivot = Vector(g(0.0, 0.0, 5.80))
    for v in mesh.vertices:
        v.co -= pivot
    obj.parent = root
    obj.matrix_local = Matrix.Translation(pivot)


def _build_eyelid(root):
    """Heavy curved riveted steel eyelid concentric with lens (pivot (0, 0, 4.95), axis +X).

    rotation.x (Godot):
      -0.82 rad = awake wide open (tucked under brow!)
      -0.05 rad = half-down asleep (covers upper half of glass!)
      +0.55 rad = fully shut blink
    """
    p = Part("EyeLid")
    cz = 4.95
    r_lid = 2.18  # clears lens apex z=6.62 by ~0.51 m at constant radius!
    segs = 12
    a_start = 0.02    # lower edge right above midline when rotation.x = 0
    a_end = 1.18      # upper edge tucked under brow visor
    half_w = 2.38

    # Three overlapping riveted steel armour plates along the eyelid arc
    for plate_i, (pa0, pa1, dr, col) in enumerate((
        (a_start, a_start + 0.44, 0.00, C_MINT_DK),
        (a_start + 0.36, a_start + 0.82, 0.08, C_CAST),
        (a_start + 0.74, a_end, 0.14, C_MINT),
    )):
        r_p = r_lid + dr
        for si in range(4):
            u0 = pa0 + (pa1 - pa0) * (si / 4.0)
            u1 = pa0 + (pa1 - pa0) * ((si + 1) / 4.0)
            y0, z0 = math.sin(u0) * r_p, cz + math.cos(u0) * r_p
            y1, z1 = math.sin(u1) * r_p, cz + math.cos(u1) * r_p
            ym, zm = (y0 + y1) * 0.5, (z0 + z1) * 0.5
            seg_len = math.hypot(y1 - y0, z1 - z0) + 0.06
            pitch = math.atan2(y1 - y0, z1 - z0)
            mbox(p, "steel", (half_w * 2.0, seg_len, 0.22), (0.0, ym, zm), (pitch, 0.0, 0.0), color=col)
        # Rivet strip across front of each plate
        um = (pa0 + pa1) * 0.5
        ry, rz = math.sin(um) * (r_p + 0.11), cz + math.cos(um) * (r_p + 0.11)
        nx_dir, ny_dir, nz_dir = 0.0, math.sin(um), math.cos(um)
        for rx in (-1.85, -0.92, 0.0, 0.92, 1.85):
            w2.hex_bolt(p, "steel", (rx, ry, rz), (nx_dir, ny_dir, nz_dir), r=0.09, h=0.14, color=C_BARE)

    # Thick oiled dark-iron bottom blink lip
    ly, lz = math.sin(a_start) * r_lid, cz + math.cos(a_start) * r_lid
    cbox(p, "steel", (half_w * 2.06, 0.28, 0.34), (0.0, ly, lz), C_OIL, ch=0.03)

    # Twin side swing arms connecting curved eyelid back to bearing trunnions at (sx*2.65, 0.0, 4.95)!
    for sx in (-1.0, 1.0):
        gbeam(p, "steel", (sx * half_w, ly + 0.30, lz - 0.12), (sx * 2.66, 0.0, cz), 0.34, C_OIL)
        gbeam(p, "steel", (sx * half_w, math.sin(0.85) * r_lid, cz + math.cos(0.85) * r_lid - 0.12), (sx * 2.66, 0.0, cz), 0.30, C_RUST)
        mcyl(p, "steel", 0.42, 0.42, 0.42, 10, (sx * 2.66, 0.0, cz), rot=(0, math.pi / 2, 0), color=C_CAST)

    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=g(0.0, 0.0, cz), parent=root)


def _build_jaw(root, side, name):
    """5 m hinged sorting pincer jaw pivoted at (side*4.2, -0.3, 2.9), axis +Z."""
    px, py, pz = side * 4.2, -0.3, 2.9
    p = Part(name)
    lamp = Part(name + "Lamp")

    mcyl(p, "steel", 1.30, 1.30, 1.60, 16, (px, py, pz), rot=(math.pi / 2, 0, 0), color=C_BRASS_WARM)
    mcyl(p, "steel", 0.84, 0.84, 1.88, 12, (px, py, pz), rot=(math.pi / 2, 0, 0), color=C_OIL)
    w2.hex_bolt(p, "steel", (px, py, pz + 0.94), (0, 0, 1), r=0.34, h=0.20, color=C_BARE)
    w2.hex_bolt(p, "steel", (px, py, pz - 0.94), (0, 0, -1), r=0.34, h=0.20, color=C_BARE)

    gbeam(p, "steel", (px, py - 0.65, pz), (px + side * 0.12, py - 2.95, pz), 1.28, C_MINT_DK)
    gbeam(p, "steel", (px + side * 0.12, py - 2.85, pz), (px - side * 0.72, py - 4.72, pz), 1.12, C_CAST)
    mbox(p, "steel", (2.60, 0.82, 1.72), (px - side * 0.82, py - 4.78, pz), (0.0, 0.0, side * 0.44), color=C_BRASS_WARM)
    mbox(p, "steel", (2.25, 0.34, 1.48), (px - side * 0.92, py - 4.38, pz), (0.0, 0.0, side * 0.44), color=C_BARE)
    for ry in (-1.55, -2.45):
        w2.hex_bolt(p, "steel", (px + side * 0.62, py + ry, pz + 0.35), (side, 0, 0), r=0.11, h=0.14, color=C_BARE)
    # Recessed iron bulkhead cage + cross-bars over dirty-amber glass leg lamp
    cbox(p, "steel", (0.58, 2.38, 0.24), (px, py - 2.75, pz + 0.62), C_OIL, ch=0.02)
    cbox(lamp, "lamp", (0.34, 2.06, 0.18), (px, py - 2.75, pz + 0.72), (0.72, 0.46, 0.18), ch=0.015)
    for by in (-1.82, -2.28, -2.75, -3.22, -3.68):
        cbox(p, "steel", (0.56, 0.09, 0.12), (px, py + by, pz + 0.82), C_OIL, ch=0.01)
    for ox in (-0.22, 0.22):
        cbox(p, "steel", (0.09, 2.26, 0.12), (px + ox, py - 2.75, pz + 0.81), C_RUST, ch=0.01)

    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    jaw_obj = p.to_object(origin=g(px, py, pz), parent=root)
    bmesh.ops.recalc_face_normals(lamp.bm, faces=lamp.bm.faces[:])
    lamp.to_object(origin=g(px, py, pz), parent=jaw_obj)


def _build_rotor(root):
    """Underside sorting vane rotor ring at (0, -1.1, 0), spins around +Y."""
    p = Part("Rotor")
    w2.ring_g(p, "steel", 2.85, 3.68, 0.62, segs=18, at=(0.0, -1.1, 0.0), color=C_OIL)
    w2.ring_g(p, "steel", 2.55, 3.05, 0.34, segs=18, at=(0.0, -1.35, 0.0), color=C_BARE)
    for i in range(8):
        a = math.tau * i / 8.0
        sx, sz = math.sin(a), math.cos(a)
        gbeam(p, "steel", (sx * 2.2, -1.15, sz * 2.2), (sx * 4.35, -1.45, sz * 4.35), 0.38, C_BARE if i % 2 else C_CAST)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])
    p.to_object(origin=g(0.0, -1.1, 0.0), parent=root)


def main():
    setup_waking_slots()
    albedo_path, rough_path = _generate_glass_textures()
    root = common.empty("WakingEyeHead")
    _build_head_body(root)
    _build_head_lamp(root)
    _build_pupil(root)
    _build_iris_rings(root)
    _build_lens(root, albedo_path, rough_path)
    _build_eyelid(root)
    _build_jaw(root, -1.0, "Jaw_L")
    _build_jaw(root, 1.0, "Jaw_R")
    _build_rotor(root)

    dst = os.path.join(common.MODELS, "bosses", "waking_eye_head.glb")
    common.export(root, dst)
    print(f"WAKING_BUDGET waking_eye_head: {common.tri_total(root)} tris")


if __name__ == "__main__":
    main()
