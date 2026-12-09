"""Waking asset recipe. Blender 5.2.2+, metres, rigid parts, no combat logic.

blender -b --threads 2 --python-exit-code 1 --python sketches/core-loop/tools/blender/bosses/waking.py
Add -- --preview to reimport the delivered GLBs and render CPU Cycles evidence.
Add -- --out /tmp/waking-rebuild for an isolated byte-reproduction run.

Both exports have pit-centred identity roots. CombatSeat and CombatSeatAnchor are
actor anchors at pit floor + 1.6 m. The consumer must supply their transforms from
the real Warden; CoreSocket stays actor-local +5.2 m. Never animate these anchors.
KitMount aliases CoreSocket; WeakPoint aliases ReactorCore, radius 1.3 m.
IntakeVane controls rotate about their radial local X axes. Vent aliases sit on
PressureLip controls. floor_warn/drop are Spoil; *_seam and *_bedrock select the
other collars. Sample only the selected floor animation on actual floor events.
SpineInner's visual drop extends exactly 4 m with its top fixed. When wiring,
fit both spine skins to SeatTether from _seat_warden, and sample the drop against
that committed displacement. The clips do not move the actor or any floor.
core_open reveals CoreLive mint only on actual family_open(); idle is slate.
On closure reset the shutters and signal surfaces from the delivered rest pose.
pit_defeat collapses optics only. It never drops another collar or the seat.

Original geometry, continuous cast profiles and riveted industrial furnace armor,
1.0000 closed-manifold solids per material slot, vertex-painted wear and warm
furnace crucible gradient. No external textures or assets. Shared export contract
BUILD-SPEC.md 2026-10-06 wins over picture heights and omitted elevated combat seats.
"""

import argparse
import hashlib
import json
import math
from pathlib import Path
import struct
import sys

import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import common
import polish

polish.enable(detail=2, bevel=0.04, bevel_angle=52.0, sharp_angle=62.0, ao_reach=0.06)

ROOT = HERE.parents[4]
MODELS = ROOT / "sketches/core-loop/assets/models/bosses"
PREVIEW = ROOT / "artifacts/local/dress-preview/WAK"
M1, M2, M3, M4 = "ancient_enamel", "dark_joint", "glass", "signal_surface"
BONE, BONE_HI, BONE_WARM = "d2c5a5", "ded3b8", "bfa983"
RUST_STAIN, SOOT, BRONZE = "8a5e42", "3f352e", "6e553f"
PETROL, PETROL_HI, PETROL_DK = "3c6664", "4f7f7c", "294544"
DARK, IRON, IRON_HI = "242a28", "3a413e", "59605b"
AMBER_HOT, AMBER_MID, AMBER_DEEP, AMBER_RIM = "ffd266", "f0902c", "c4521c", "693218"
BLUE, HAZARD, SLATE, MINT = "3d8bff", "ff5a3c", "617481", "8bf0d3"
FPS = 60
CLIPS = {
    "sleeping": (3.0, 0.0), "wake": (1.6, 1.0),
    "pulse_warn": (2.0, 2.0), "pulse": (0.5, 0.08),
    "floor_warn": (1.0, 1.0), "floor_drop": (0.6, 0.6),
    "floor_warn_seam": (1.0, 1.0), "floor_drop_seam": (0.6, 0.6),
    "floor_warn_bedrock": (1.0, 1.0), "floor_drop_bedrock": (0.6, 0.6),
    "core_open": (0.4, 0.4), "pit_defeat": (1.2, 1.2),
}


def materials():
    common.SLOTS.update({
        M1: {"vc": True, "rough": 0.78, "metal": 0.08},
        M2: {"vc": True, "metal": 0.34, "rough": 0.58},
        M3: {"color": "ffffff", "alpha": 0.23, "rough": 0.12},
        M4: {"vc": True, "rough": 0.52},
    })


def cast_paint(part, preserve_warm=False):
    """Per-vertex directional weathering & mottle so smooth faces share vertices cleanly."""
    part.bm.normal_update()
    if M1 not in part.slots:
        return
    slot = part.slots.index(M1)
    for face in part.bm.faces:
        if face.material_index != slot:
            continue
        cur = face.loops[0][part.col]
        # Keep warm amber crucible glow and rich orange/rust tones intact when requested
        if preserve_warm and cur[0] > cur[2] * 2.2 and cur[0] > 0.30:
            continue
        for loop in face.loops:
            v = loop.vert
            co = v.co
            nz = v.normal.z
            phase = math.sin(co.x * 2.3 + co.y * 1.9 + co.z * 0.75)
            if nz > 0.55:
                gain = 1.06 + 0.02 * phase
            elif nz < -0.55:
                gain = 0.76 + 0.03 * phase
            else:
                gain = 0.94 + 0.05 * phase
            c0 = loop[part.col]
            loop[part.col] = (min(1.0, c0[0] * gain), min(1.0, c0[1] * gain), min(1.0, c0[2] * gain), c0[3])


def mesh(part, parent, at=(0, 0, 0), yaw=0.0, preserve_warm=False):
    cast_paint(part, preserve_warm=preserve_warm)
    obj = part.to_object()
    obj.parent = parent
    obj.location = at
    obj.rotation_euler.z = yaw
    return obj


def empty(name, parent=None, at=(0, 0, 0)):
    obj = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = parent
    obj.location = at
    return obj


def lathe(part, profile, segs=24, offset=0.0, slot=M1, color=BONE, color_fn=None):
    """Closed single-material cross-section swept continuously around Z (100% manifold)."""
    rows = []
    segs *= common.DETAIL
    for k in range(segs):
        a = offset + math.tau * k / segs
        ca, sa = math.cos(a), math.sin(a)
        rows.append([part.bm.verts.new((r * ca, r * sa, z)) for r, z in profile])
    for k in range(segs):
        nk = (k + 1) % segs
        a_mid = offset + math.tau * (k + 0.5) / segs
        for j in range(len(profile)):
            nj = (j + 1) % len(profile)
            face = part.bm.faces.new((rows[k][j], rows[nk][j], rows[nk][nj], rows[k][nj]))
            col = color_fn(j, k, a_mid, profile[j], profile[nj]) if color_fn else color
            part.paint([face], slot, col)


def solid_disc(part, profile_rz, segs=24, slot=M1, color_fn=None):
    """Closed solid of revolution from center axis (r=0) out to rim and back to center axis."""
    # profile_rz: list of (r, z) starting at (0, z_top), going outward to rim, returning to (0, z_bot)
    segs *= common.DETAIL
    top_v = part.bm.verts.new((0.0, 0.0, profile_rz[0][1]))
    bot_v = part.bm.verts.new((0.0, 0.0, profile_rz[-1][1]))
    mid = profile_rz[1:-1]
    rings = []
    for r, z in mid:
        rings.append([part.bm.verts.new((r * math.cos(math.tau * k / segs),
                                         r * math.sin(math.tau * k / segs), z)) for k in range(segs)])
    # Top cap fan
    for k in range(segs):
        nk = (k + 1) % segs
        f = part.bm.faces.new((top_v, rings[0][k], rings[0][nk]))
        part.paint([f], slot, color_fn(0, mid[0]) if color_fn else BONE)
    # Quads between rings
    for j in range(len(rings) - 1):
        for k in range(segs):
            nk = (k + 1) % segs
            f = part.bm.faces.new((rings[j][k], rings[j + 1][k], rings[j + 1][nk], rings[j][nk]))
            part.paint([f], slot, color_fn(j + 1, mid[j + 1]) if color_fn else BONE)
    # Bottom cap fan
    for k in range(segs):
        nk = (k + 1) % segs
        f = part.bm.faces.new((bot_v, rings[-1][nk], rings[-1][k]))
        part.paint([f], slot, color_fn(len(rings), mid[-1]) if color_fn else DARK)


def radial_rivet(part, radius, angle, z, r_head=0.08, depth=0.05, slot=M2, color=IRON_HI):
    ca, sa = math.cos(angle), math.sin(angle)
    p0 = Vector(((radius - depth * 0.3) * ca, (radius - depth * 0.3) * sa, z))
    p1 = Vector(((radius + depth * 0.7) * ca, (radius + depth * 0.7) * sa, z))
    part.rod(slot, p0, p1, r_head, segs=4, color=color)


def vane(parent, index):
    """Sculpted armored petrol-slate intake vane matching boss_waking_base_ref.png.
    Exact AABB preserved: x in [-0.32, +1.08] (dx=1.40), y in [-1.10, +1.10] (dy=2.20), z in [-7.0, 0.0].
    """
    pivot = empty("IntakeVane%d" % index, parent,
                  (2.2 * math.cos(index * math.tau / 3), 2.2 * math.sin(index * math.tau / 3), 24))
    pivot.rotation_euler.z = index * math.tau / 3
    p = common.Part("VaneCasting%d" % index)

    # 1. Main sculpted petrol-and-bone faceted armored shield loft (closed M1 solid)
    # Exact bounds: at z=-1.8, r=0.38, w=1.10, t=0.70 -> x in [-0.32, +1.08], y in [-1.10, +1.10]
    sections = [
        (0.00, 0.00, 0.34, 0.24),
        (-0.45, 0.16, 0.84, 0.48),
        (-1.80, 0.38, 1.10, 0.70),
        (-3.55, 0.45, 1.00, 0.61),
        (-5.45, 0.32, 0.64, 0.36),
        (-6.45, 0.16, 0.28, 0.18),
        (-7.00, 0.05, 0.03, 0.05),
    ]
    rows = []
    for z, r, w, t in sections:
        # 10-vertex faceted shield cross-section with crisp armored cheek planes & bone edge rails
        outline = [
            (r - t, -0.68 * w),
            (r - 0.62 * t, -w),
            (r + 0.18 * t, -w),
            (r + 0.72 * t, -0.86 * w),
            (r + t, -0.46 * w),
            (r + t, 0.46 * w),
            (r + 0.72 * t, 0.86 * w),
            (r + 0.18 * t, w),
            (r - 0.62 * t, w),
            (r - t, 0.68 * w),
        ]
        rows.append([p.bm.verts.new((x, y, z)) for x, y in outline])
    n = 10
    for k in range(len(rows) - 1):
        for j in range(n):
            nj = (j + 1) % n
            face = p.bm.faces.new((rows[k][j], rows[k + 1][j], rows[k + 1][nj], rows[k][nj]))
            # Petrol-slate armored center cheeks & front cowl; weathered bone edge flanges & top hood
            if j in (3, 4, 5) and k in (1, 2, 3, 4):
                color = PETROL_HI if j == 4 and k in (1, 2) else (PETROL_DK if k == 4 else PETROL)
            elif j in (2, 6) and k in (1, 2, 3):
                color = BONE_HI
            elif j == 9:
                color = BONE_WARM
            elif k >= 5:
                color = RUST_STAIN
            else:
                color = BONE if k < 3 else BONE_WARM
            p.paint([face], M1, color)
    p.paint([p.bm.faces.new(rows[0]), p.bm.faces.new(list(reversed(rows[-1])))], M1, BONE_WARM)

    # 2. Closed M2 dark-iron structural hardware (riveted cowl trim, armor straps, keel tip, bezel)
    with p.region(bevel=0, detail=1):
        # Upper collar mounting clamp
        p.box(M2, (0.58, 1.56, 0.24), loc=(0.18, 0.0, -0.52), color=IRON)
        # Rear mounting spine rail (inside x >= -0.31)
        p.beam(M2, (-0.22, 0.0, -0.45), (-0.18, 0.0, -5.60), 0.16, 0.30, color=DARK)
        # Horizontal bolted armor seam belt across mid vane (tucked inside x <= 1.07, |y| <= 1.06)
        p.box(M2, (0.14, 1.62, 0.16), loc=(0.94, 0.0, -3.52), color=IRON)
        # Center armored ridge rib down outer front face
        p.beam(M2, (1.03, 0.0, -1.75), (0.64, 0.0, -5.55), 0.10, 0.14, color=IRON_HI)
        # Armored dark-iron lower keel tip cap (stays inside z >= -6.99)
        p.beam(M2, (0.28, 0.0, -5.75), (0.06, 0.0, -6.94), 0.14, 0.24, color=DARK)
        # Rivet rows along the bone edge flanges (bold industrial studs, |y| <= 1.02, x <= 1.04)
        for side in (-1.0, 1.0):
            for z_r, x_r, y_r in ((-1.30, 0.70, 0.88), (-3.00, 0.90, 0.85), (-4.70, 0.66, 0.66)):
                p.box(M2, (0.08, 0.09, 0.09), loc=(x_r, side * y_r, z_r), color=IRON_HI)
        # Recessed dark-iron bezel housing for the vertical intake slit (closed box, x <= 1.068)
        p.box(M2, (0.08, 0.17, 1.52), loc=(1.028, -0.40, -2.70), color=DARK)
        # Closed M4 glowing intake indicator slit prism (protruding cleanly to x=1.080)
        p.box(M4, (0.036, 0.068, 1.38), loc=(1.062, -0.40, -2.70), color=BLUE)

    mesh(p, pivot)
    return pivot


def build_base():
    root = empty("WakingRoot")
    root["contract"] = "pit floor origin; fixed upper collar; CombatSeat is runtime actor anchor"

    # --- 1. CeilingCollar (at z=24.4, exact AABB 8.0 x 8.0 x 1.2 -> r_max=4.0, z in [-0.6, +0.6]) ---
    collar = common.Part("CeilingCollar")
    with collar.region(bevel=0, detail=1):
        # Outer stepped bone boiler flange ring (closed M1)
        def collar_col(j, k, a, p0, p1):
            if j in (1, 2):
                return BONE_HI
            if j in (4, 5):
                return BONE_WARM if k % 3 else RUST_STAIN
            if j == 6:
                return BONE_WARM
            return BONE
        lathe(collar, [
            (3.48, -0.60), (3.76, -0.60), (4.00, -0.44), (4.00, -0.26),
            (3.88, -0.22), (3.88, 0.22), (4.00, 0.26), (4.00, 0.44),
            (3.76, 0.60), (3.48, 0.60),
        ], segs=24, slot=M1, color_fn=collar_col)
        # Inner closed dark-iron boiler throat liner + top chamfered lip (M2)
        lathe(collar, [
            (3.35, -0.58), (3.46, -0.58), (3.46, 0.48), (3.62, 0.59),
            (3.35, 0.59),
        ], segs=18, slot=M2, color=DARK)
        # 12 bolted vertical boiler seam straps + bold rivet bolts around the recessed belt (r <= 3.995)
        for k in range(12):
            a = k * math.tau / 12.0 + math.pi / 12.0
            ca, sa = math.cos(a), math.sin(a)
            collar.box(M2, (0.14, 0.18, 0.52), loc=(3.91 * ca, 3.91 * sa, 0.0), rot=(0, 0, a), color=IRON)
            for dz in (-0.34, 0.34):
                radial_rivet(collar, 3.965, a + 0.09, dz, r_head=0.075, depth=0.04, slot=M2, color=IRON_HI)
    mesh(collar, root, (0, 0, 24.4))

    # --- 2. BellHousing (at z=22.0, exact AABB 7.0 x 7.0 x 4.0 -> r_max=3.5, z in [-2.0, +2.0]) ---
    bell_socket = empty("BellSocket", root, (0, 0, 24))
    bell = common.Part("BellHousing")
    with bell.region(bevel=0, detail=1):
        def bell_col(j, k, a, p0, p1):
            # Subtle scorched grime directly beneath the 3 exhaust louvers (60, 180, 300 deg)
            near_vent = any(abs((a - (i * math.tau / 3.0 + math.pi / 3.0) + math.pi) % math.tau - math.pi) < 0.34
                            for i in range(3))
            if j in (0, 1):
                return RUST_STAIN if near_vent else BONE_WARM
            if j == 2 and near_vent:
                return common.mix(BONE_WARM, RUST_STAIN, 0.45)
            if j in (4, 5):
                return BONE_HI
            return BONE
        # Outer flared furnace bell armor (closed M1, r_max=3.50 at top, z in [-1.62, +2.0])
        lathe(bell, [
            (1.18, -1.62), (1.42, -1.52), (2.48, -0.62), (3.22, 1.32),
            (3.50, 1.78), (3.50, 2.00), (3.08, 2.00), (2.92, 1.62),
            (2.14, -0.52), (1.06, -1.58),
        ], segs=24, slot=M1, color_fn=bell_col)
        # Inner dark-iron flue liner + heavy lower throat cuff (closed M2, z in [-2.0, +1.96])
        lathe(bell, [
            (0.80, -2.00), (1.04, -2.00), (1.36, -1.68), (1.36, -1.48),
            (1.04, -1.48), (1.04, 1.96), (0.80, 1.96),
        ], segs=18, slot=M2, color=DARK)
        # Heavy mid-waist dark-iron boiler band + 6 vertical seam ribs
        lathe(bell, [
            (2.44, -0.68), (2.56, -0.66), (2.66, -0.44), (2.54, -0.42),
        ], segs=18, slot=M2, color=IRON)
        for k in range(6):
            a = k * math.tau / 6.0 + math.pi / 6.0
            ca, sa = math.cos(a), math.sin(a)
            bell.beam(M2, (1.36 * ca, 1.36 * sa, -1.60), (3.28 * ca, 3.28 * sa, 1.55), 0.14, 0.14, color=IRON)
            # Lower throat bolted lug ribs
            bell.box(M2, (0.28, 0.16, 0.42), loc=(1.18 * ca, 1.18 * sa, -1.78), rot=(0, 0, a), color=IRON_HI)

        # Signature 3 recessed rectangular horizontal exhaust louver grilles between the 3 intake vanes!
        slope_angle = math.atan2(3.22 - 2.48, 1.32 - (-0.62))  # ~20.9 deg outward tilt
        for i in range(3):
            a = i * math.tau / 3.0 + math.pi / 3.0
            ca, sa = math.cos(a), math.sin(a)
            # Center on cone at z = 0.62 -> r_surf ~ 2.95
            z_c = 0.62
            r_c = 2.48 + (z_c - (-0.62)) * (3.22 - 2.48) / (1.32 - (-0.62))
            rot = (0.0, -slope_angle, a)
            # Outer iron bezel housing + recessed dark grille backing (proud of bell cone for crisp reads!)
            bell.box(M2, (0.26, 1.38, 1.02), loc=((r_c + 0.04) * ca, (r_c + 0.04) * sa, z_c), rot=rot, color=DARK)
            # 4 crisp horizontal angled exhaust louver slats protruding cleanly across the bezel!
            for s in range(4):
                dz = -0.30 + s * 0.20
                p_slat = Vector((r_c + 0.16 + dz * math.sin(slope_angle), 0.0, z_c + dz * math.cos(slope_angle)))
                bell.box(M2, (0.14, 1.18, 0.08),
                         loc=(p_slat.x * ca, p_slat.x * sa, p_slat.z),
                         rot=(0.0, -slope_angle + 0.35, a), color=BRONZE)

        # 3 glass viewport lenses framed in closed M2 bezels at z=-0.95
        for i in range(3):
            a = math.tau * i / 3.0 + math.pi / 2.0
            ca, sa = math.cos(a), math.sin(a)
            bell.uv(M3, 0.22, 8, 4, loc=(1.68 * ca, 1.68 * sa, -0.95))
            bell.ring(M2, 0.18, 0.28, 0.10, segs=8,
                      loc=(1.64 * ca, 1.64 * sa, -0.95), rot=(0.0, math.pi / 2.0 - 0.55, a), color=IRON_HI)
    mesh(bell, root, (0, 0, 22))

    # --- 3. Three Tapered Petrol-Slate Intake Vanes ---
    for i in range(3):
        vane(root, i)

    # --- 4. SpineOuter (under BellSocket, exact AABB 1.8 x 1.8 x 5.6 -> r_max=0.90, z in [-5.6, 0.0]) ---
    outer = common.Part("SpineOuter")
    with outer.region(bevel=0, detail=1):
        # Closed weathered bone-steel core barrel (M1, z in [-5.60, 0.00])
        lathe(outer, [
            (0.62, 0.00), (0.76, 0.00), (0.84, -0.18), (0.74, -0.34),
            (0.74, -5.26), (0.84, -5.42), (0.76, -5.60), (0.62, -5.60),
        ], segs=12, slot=M1, color=BONE_WARM)
        # 3 heavy bolted steel flange clamp collars (r_max=0.90 exact!)
        for z_c in (-0.28, -2.80, -5.32):
            lathe(outer, [
                (0.72, z_c - 0.18), (0.88, z_c - 0.18), (0.90, z_c - 0.10),
                (0.90, z_c + 0.10), (0.88, z_c + 0.18), (0.72, z_c + 0.18),
            ], segs=12, slot=M2, color=IRON)
        # 6 heavy vertical structural spine I-ribs / pressure pipes (r <= 0.88)
        for k in range(6):
            a = k * math.tau / 6.0
            ca, sa = math.cos(a), math.sin(a)
            if k % 2 == 0:
                outer.box(M2, (0.16, 0.18, 5.18), loc=(0.79 * ca, 0.79 * sa, -2.80), rot=(0, 0, a), color=DARK)
            else:
                outer.rod(M2, (0.79 * ca, 0.79 * sa, -0.25), (0.79 * ca, 0.79 * sa, -5.35), 0.075, segs=4, color=BRONZE)
    mesh(outer, bell_socket)

    # --- 5. SpineInner (under BellSocket, exact AABB 1.2 x 1.2 x 12.4 -> r_max=0.60, z in [-15.6, -3.2]) ---
    inner = common.Part("SpineInner")
    with inner.region(bevel=0, detail=1):
        # Closed fluted gunmetal-bone hydraulic column (M1, z in [-15.60, -3.20])
        lathe(inner, [
            (0.38, -3.20), (0.48, -3.20), (0.52, -3.38), (0.46, -3.54),
            (0.46, -15.26), (0.52, -15.42), (0.48, -15.60), (0.38, -15.60),
        ], segs=12, slot=M1, color=BONE_WARM)
        # 4 heavy bolted coupler clamp rings (r_max=0.60 exact!)
        for z_c in (-3.65, -7.45, -11.35, -15.20):
            lathe(inner, [
                (0.45, z_c - 0.16), (0.58, z_c - 0.16), (0.60, z_c - 0.08),
                (0.60, z_c + 0.08), (0.58, z_c + 0.16), (0.45, z_c + 0.16),
            ], segs=12, slot=M2, color=IRON)
        # 3 vertical structural guide-rail ribs + 3 pressure conduit tubes (r <= 0.58)
        for k in range(6):
            a = k * math.tau / 6.0
            ca, sa = math.cos(a), math.sin(a)
            if k % 2 == 0:
                inner.box(M2, (0.14, 0.14, 11.70), loc=(0.50 * ca, 0.50 * sa, -9.40), rot=(0, 0, a), color=DARK)
            else:
                inner.rod(M2, (0.51 * ca, 0.51 * sa, -3.60), (0.51 * ca, 0.51 * sa, -15.20), 0.055, segs=4, color=BRONZE)
    mesh(inner, bell_socket)

    # --- 6. CombatSeat & SeatCasting (at z=1.6; STRICT r <= 2.80 for z_local <= 1.60; low_height = 0.0) ---
    seat = empty("CombatSeat", root, (0, 0, 1.6))
    seat["runtime_owner"] = "Warden actor transform; scale one; no authored tracks"
    body = common.Part("SeatCasting")
    body.bevel = 0
    with body.region(bevel=0, detail=1):
        # 6A. Riveted Industrial Furnace Drum Base (closed M1 shell, z in [-1.36, +1.58], r <= 2.75)
        def drum_col(j, k, a, p0, p1):
            # Inner furnace drum wall catches warm amber furnace reflection!
            if j in (6, 7):
                return AMBER_RIM
            if j == 0:
                return RUST_STAIN if k % 2 else BONE_WARM
            if j == 3:
                return BONE_HI
            return BONE if k % 4 != 0 else BONE_WARM
        lathe(body, [
            (2.58, -1.36), (2.74, -1.24), (2.74, 1.24), (2.56, 1.58),
            (1.94, 1.58), (1.88, 1.44), (1.88, 0.25), (2.10, -1.20),
        ], segs=24, slot=M1, color_fn=drum_col)

        # 6B. Heavy Dark-Iron Base Plinth Foot Ring (closed M2, exact floor touch at z=-1.60, r_max=2.79)
        lathe(body, [
            (1.70, -1.60), (2.72, -1.60), (2.79, -1.48), (2.79, -1.28),
            (2.56, -1.28), (2.06, -1.22), (1.70, -1.32),
        ], segs=18, slot=M2, color=DARK)
        # Upper & lower bolted steel barrel hoop bands + inner crucible lip bezel (M2, r <= 2.795)
        for z_h, r_o in ((-1.18, 2.79), (1.26, 2.79)):
            lathe(body, [
                (2.70, z_h - 0.11), (r_o, z_h - 0.08), (r_o, z_h + 0.08), (2.70, z_h + 0.11),
            ], segs=18, slot=M2, color=IRON)
        # Dark-iron inner rim collar around open furnace mouth
        lathe(body, [
            (1.80, 1.38), (1.96, 1.59), (2.06, 1.59), (1.92, 1.32), (1.80, 1.32),
        ], segs=18, slot=M2, color=IRON_HI)
        # 6 vertical riveted boiler seam straps + 12 bold rivet bolts (r <= 2.795!)
        for k in range(6):
            a = k * math.tau / 6.0
            ca, sa = math.cos(a), math.sin(a)
            body.box(M2, (0.10, 0.22, 2.38), loc=(2.735 * ca, 2.735 * sa, 0.04), rot=(0, 0, a), color=IRON)
            body.box(M2, (0.16, 0.34, 0.30), loc=(2.70 * ca, 2.70 * sa, -1.44), rot=(0, 0, a), color=IRON_HI)
            for dz in (-0.72, 0.72):
                radial_rivet(body, 2.755, a + 0.10, dz, r_head=0.075, depth=0.04, slot=M2, color=IRON_HI)

        # 6C. Warm Amber Furnace Combustion Crucible Bed inside the open drum base!
        # Closed M1 solid disc with radiant multi-ring amber/gold vertex gradient (ZERO emission!)
        def crucible_col(ring_idx, rz):
            return [AMBER_HOT, AMBER_HOT, AMBER_MID, AMBER_DEEP, AMBER_RIM, DARK][min(ring_idx, 5)]
        solid_disc(body, [
            (0.00, 0.80), (0.64, 0.76), (1.20, 0.66), (1.64, 0.54), (1.90, 0.46),
            (1.90, -0.25), (0.00, -0.30),
        ], segs=16, slot=M1, color_fn=crucible_col)
        # Dark-iron furnace grate collar & 6 radial refractory ribs framing the glowing crucible
        lathe(body, [
            (1.60, 0.48), (1.89, 0.48), (1.89, 0.72), (1.64, 0.72),
        ], segs=16, slot=M2, color=DARK)
        for k in range(6):
            a = k * math.tau / 6.0 + math.pi / 6.0
            ca, sa = math.cos(a), math.sin(a)
            body.beam(M2, (1.16 * ca, 1.16 * sa, 0.68), (1.86 * ca, 1.86 * sa, 0.74), 0.11, 0.10, color=IRON)

        # 6D. Open Structural Steel Arch Cage rising from drum rim to SeatTether (z=6.8)
        for i in range(3):
            a = i * math.tau / 3.0 + math.pi / 6.0
            ca, sa = math.cos(a), math.sin(a)
            r_dir = Vector((ca, sa, 0.0))
            body.box(M2, (0.58, 0.56, 0.34), loc=(2.05 * ca, 2.05 * sa, 1.48), rot=(0, 0, a), color=IRON)
            p_base = r_dir * 2.02 + Vector((0.0, 0.0, 1.50))
            p_mid = r_dir * 1.78 + Vector((0.0, 0.0, 3.30))
            p_knee = r_dir * 1.66 + Vector((0.0, 0.0, 5.20))
            p_top = r_dir * 0.72 + Vector((0.0, 0.0, 6.68))
            body.beam(M1, p_base, p_knee, 0.29, 0.40, color=BONE_WARM)
            body.beam(M1, p_knee, p_top, 0.28, 0.34, color=BONE_WARM)
            body.beam(M2, p_base + r_dir * 0.14, p_knee + r_dir * 0.14, 0.14, 0.16, color=IRON)
            body.beam(M2, p_knee + Vector((0, 0, 0.10)), p_top + Vector((0, 0, 0.10)), 0.14, 0.16, color=IRON)
            body.box(M2, (0.44, 0.48, 0.46), loc=tuple(p_knee), rot=(0, 0, a), color=IRON_HI)
            body.box(M2, (0.44, 0.46, 0.32), loc=tuple(p_mid), rot=(0, 0, a), color=IRON)

        # Twin heavy bolted structural steel cage hoop rings (z=3.25 and z=5.20)
        for z_ring, r_in, r_out in ((3.25, 1.56, 1.84), (5.20, 1.38, 1.72)):
            lathe(body, [
                (r_in, z_ring - 0.16), (r_out - 0.08, z_ring - 0.20), (r_out, z_ring - 0.12),
                (r_out, z_ring + 0.12), (r_out - 0.08, z_ring + 0.20), (r_in, z_ring + 0.16),
            ], segs=18, slot=M1, color=BONE_WARM)
            lathe(body, [
                (r_out - 0.03, z_ring - 0.07), (r_out + 0.04, z_ring - 0.06),
                (r_out + 0.04, z_ring + 0.06), (r_out - 0.03, z_ring + 0.07),
            ], segs=18, slot=M2, color=IRON)

        # Upper bolted tether crown hub receiving SpineInner at z=6.80
        lathe(body, [
            (0.42, 6.38), (0.94, 6.38), (1.02, 6.54), (1.02, 6.72),
            (0.86, 6.85), (0.42, 6.85),
        ], segs=12, slot=M2, color=IRON)
    mesh(body, seat, preserve_warm=True)

    empty("SeatTether", seat, (0, 0, 6.8))
    empty("CoreSocket", seat, (0, 0, 5.2))
    for name, y in [("FloorSocket1", 12), ("FloorSocket2", 8), ("FloorSocket3", 4), ("PitSocket", 0)]:
        empty(name, root, (0, 0, y))
    return root


def pressure(parent, i):
    """Beveled industrial pressure relief lip with closed 3D hazard/charcoal chevrons.
    Exact AABB preserved: (0.40, 1.80, 0.35) -> x in [-0.20..0.20], y in [-0.90..0.90], z in [-0.175..0.175].
    """
    angle = i * math.tau / 3.0 + math.pi / 2.0
    lip = empty("PressureLip%d" % i, parent, (2.25 * math.cos(angle), 2.25 * math.sin(angle), 1.0))
    lip.rotation_euler.z = angle
    p = common.Part("PressureCasting%d" % i)
    with p.region(bevel=0, detail=1):
        # Main beveled pressure valve housing (closed M1, recessed slightly on front/top for closed M4 chevron bars)
        p.box(M1, (0.37, 1.80, 0.32), loc=(-0.015, 0.0, -0.015), color=BONE_WARM)
        # End reinforcement flanges (exact full AABB extent on Y & Z)
        for sy in (-0.85, 0.85):
            p.box(M1, (0.40, 0.10, 0.35), loc=(0.0, sy, 0.0), color=BONE)
        # Closed 3D hazard/charcoal warning bars along the outer front face (x in [0.165, 0.200])
        count = 8
        for j in range(count):
            y0 = -0.80 + j * 1.60 / count
            y1 = -0.80 + (j + 1) * 1.60 / count
            p.box(M4, (0.036, (y1 - y0) - 0.008, 0.28),
                  loc=(0.182, (y0 + y1) * 0.5, -0.01),
                  color=HAZARD if j % 2 == 0 else DARK)
        # Closed 3D hazard/charcoal bars along the top working face (z in [0.145, 0.175])
        for j in range(count):
            y0 = -0.80 + j * 1.60 / count
            y1 = -0.80 + (j + 1) * 1.60 / count
            p.box(M4, (0.32, (y1 - y0) - 0.008, 0.030),
                  loc=(0.0, (y0 + y1) * 0.5, 0.160),
                  color=HAZARD if j % 2 == 0 else DARK)
    mesh(p, lip)
    empty("Vent%d" % i, lip)


def build_kit():
    root = empty("WakingKit")
    seat = empty("CombatSeatAnchor", root, (0, 0, 1.6))
    socket = empty("CoreSocket", seat, (0, 0, 5.2))
    mount = empty("KitMount", socket)
    reactor = empty("ReactorCore", mount)
    empty("WeakPoint", reactor)

    # CoreGlass: exact 2.6 x 2.6 x 2.6 closed UV sphere (segments multiple of 4 so X = ±1.3000)
    glass = common.Part("CoreGlass")
    with glass.region(bevel=0, detail=1):
        glass.uv(M3, 1.3, 20, 10)
    mesh(glass, reactor)

    # CoreUnready & CoreLive: closed icospheres; CoreUnready iris is a closed 3D cap (1.0000 manifold!)
    for name, color, scale in [("CoreUnready", SLATE, 1), ("CoreLive", MINT, .001)]:
        signal = common.Part(name)
        with signal.region(bevel=0, detail=1):
            signal.ico(M4, 1.18, 2, color=color)
            if name == "CoreUnready":
                # Closed dark optical shutter cap (exact radius 0.34, sits cleanly at y=1.18..1.21)
                signal.cyl(M4, 0.34, 0.28, 0.04, segs=12, loc=(0.0, 1.18, 0.0), rot=(math.pi / 2.0, 0.0, 0.0), color=DARK)
        obj = mesh(signal, reactor)
        obj.scale = (scale,) * 3

    # 3 Sculpted Armored Core Shutters (exact AABB 0.25 x 0.80 x 1.40) + 3 Pressure Lips
    for i in range(3):
        angle = i * math.tau / 3.0 + math.pi / 2.0
        shutter = empty("CoreShutter%d" % i, mount, (1.3 * math.cos(angle), 1.3 * math.sin(angle), 0))
        shutter.rotation_euler.z = angle
        p = common.Part("ShutterCasting%d" % i)
        with p.region(bevel=0, detail=1):
            # Stepped beveled shutter armor plate (closed M1, exact bounds [-0.125..0.125] x [-0.40..0.40] x [-0.70..0.70])
            p.box(M1, (0.18, 0.78, 1.38), loc=(-0.025, 0.0, 0.0), color=BONE)
            # Outer petrol-slate armored panel inset
            p.box(M1, (0.06, 0.56, 0.96), loc=(0.075, 0.0, 0.0), color=PETROL)
            # Top & bottom heavy chamfered armor header flanges (exact full AABB)
            for sz in (-0.61, 0.61):
                p.box(M1, (0.25, 0.80, 0.18), loc=(0.0, 0.0, sz), color=IRON)
            # Vertical center stiffening rib + 4 rivet studs (all in M1 with iron vertex color -> 1 draw!)
            p.box(M1, (0.06, 0.12, 1.06), loc=(0.095, 0.0, 0.0), color=IRON_HI)
            for sy in (-0.28, 0.28):
                for sz in (-0.42, 0.42):
                    p.box(M1, (0.04, 0.06, 0.06), loc=(0.105, sy, sz), color=IRON_HI)
        mesh(p, shutter)
        pressure(seat, i)

    # 3 Stepped Floor Release Collars (exact AABB 3.0 x 3.0 x 0.65 -> r_max=1.50, z in [-0.325..0.325])
    for name, y in [("CollarSpoil", 12), ("CollarSeam", 8), ("CollarBedrock", 4)]:
        p = common.Part(name)
        with p.region(bevel=0, detail=1):
            # Outer stepped bone release collar (closed M1, exact r_max=1.50, z in [-0.325..0.325])
            lathe(p, [
                (1.12, -0.325), (1.36, -0.325), (1.50, -0.20), (1.50, 0.20),
                (1.36, 0.325), (1.12, 0.325),
            ], segs=16, slot=M1, color=BONE_WARM)
            # Inner dark-iron lock ring + 6 bolted release lugs (closed M2, r <= 1.49)
            lathe(p, [
                (0.96, -0.320), (1.10, -0.320), (1.10, 0.320), (0.96, 0.320),
            ], segs=16, slot=M2, color=DARK)
            for k in range(6):
                a = k * math.tau / 6.0
                ca, sa = math.cos(a), math.sin(a)
                p.box(M2, (0.18, 0.20, 0.42), loc=(1.39 * ca, 1.39 * sa, 0.0), rot=(0, 0, a), color=IRON)
        mesh(p, root, (0, 0, y))
    return root


def nodes(root):
    return {obj.name: obj for obj in common.tree(root)}


def poses(root, clip):
    """Sparse rigid-control tracks. No root, actor or floor socket is animated."""
    found = nodes(root)
    duration = CLIPS[clip][0]
    tracks = {}

    def track(name, path, keys):
        if name in found:
            tracks[(name, path)] = keys

    for i in range(3):
        vane_name = "IntakeVane%d" % i
        vane_rest = tuple(found[vane_name].rotation_euler) if vane_name in found else (0, 0, 0)
        def vr(x): return (x, 0, vane_rest[2])
        if clip == "sleeping":
            track(vane_name, "rotation_euler", [(0, vr(0)), (duration, vr(0))])
        elif clip == "wake":
            track(vane_name, "rotation_euler", [(0, vr(0)), (.65, vr(.08)), (1.15, vr(-.025)), (duration, vr(0))])
        elif clip == "pulse_warn":
            track(vane_name, "rotation_euler", [(0, vr(0)), (.35, vr(.07)), (1.7, vr(.30)), (duration, vr(.32))])
            track("PressureLip%d" % i, "location", [(0, tuple(found["PressureLip%d" % i].location))] if "PressureLip%d" % i in found else [])
        elif clip == "pulse":
            track(vane_name, "rotation_euler", [(0, vr(.32)), (.08, vr(-.05)), (.25, vr(.07)), (duration, vr(0))])
    for i in range(3):
        name = "PressureLip%d" % i
        if name in found and clip in ("pulse_warn", "pulse"):
            rest = tuple(found[name].location)
            def lifted(y): return (rest[0], rest[1], rest[2] + y)
            keys = [(0, lifted(0)), (.35, lifted(.12)), (1.7, lifted(.5)), (2, lifted(.55))] if clip == "pulse_warn" else [(0, lifted(.55)), (.08, lifted(-.1)), (.22, lifted(.12)), (.5, lifted(0))]
            track(name, "location", keys)
    collar = "CollarSeam" if clip.endswith("_seam") else "CollarBedrock" if clip.endswith("_bedrock") else "CollarSpoil"
    if clip.startswith("floor_warn"):
        if collar in found:
            rest = tuple(found[collar].location)
            track(collar, "location", [(0, rest), (.7, (rest[0], rest[1], rest[2] + .18)), (1, (rest[0], rest[1], rest[2] + .32))])
            track(collar, "rotation_euler", [(0, (0, 0, 0)), (1, (0, 0, .18))])
    if clip.startswith("floor_drop"):
        if collar in found:
            rest = tuple(found[collar].location)
            track(collar, "location", [(0, (0, 0, rest[2] + .32)), (.6, (2.0, 0, rest[2] - 4))])
            track(collar, "rotation_euler", [(0, (0, 0, .18)), (.6, (.5, .35, .4))])
            track(collar, "scale", [(0, (1, 1, 1)), (.55, (.9,) * 3), (.6, (.001,) * 3)])
        track("SpineInner", "scale", [(0, (1, 1, 11.6 / 15.6)), (.6, (1, 1, 1))])
    if clip in ("sleeping", "wake", "core_open", "pit_defeat"):
        for i in range(3):
            name = "CoreShutter%d" % i
            if name not in found: continue
            rest = tuple(found[name].location)
            factor = 1.65 if clip == "core_open" else .55 if clip == "pit_defeat" else 1
            track(name, "location", [(0, rest), (duration, (rest[0] * factor, rest[1] * factor, rest[2]))])
        if clip == "wake":
            track("ReactorCore", "rotation_euler", [(0, (0, 0, 0)), (.6, (.03, .06, .12)), (duration, (0, 0, 0))])
        if clip == "core_open":
            track("CoreUnready", "scale", [(0, (1,) * 3), (.1, (.001,) * 3), (duration, (.001,) * 3)])
            track("CoreLive", "scale", [(0, (.001,) * 3), (.1, (1,) * 3), (duration, (1,) * 3)])
        if clip == "pit_defeat":
            track("ReactorCore", "scale", [(0, (1,) * 3), (.25, (1.08,) * 3), (.55, (.5,) * 3), (duration, (.08,) * 3)])
            track("CoreUnready", "scale", [(0, (.001,) * 3), (duration, (.001,) * 3)])
            track("CoreLive", "scale", [(0, (1,) * 3), (.25, (1,) * 3), (duration, (.001,) * 3)])
            for i in range(3):
                track("IntakeVane%d" % i, "rotation_euler", [(0, (.05, 0, i * math.tau / 3)), (duration, (0, 0, i * math.tau / 3))])
    if not tracks:
        name = "SpineInner" if "SpineInner" in found else "CoreShutter0"
        rest = tuple(found[name].scale)
        track(name, "scale", [(0, rest), (duration, rest)])
    return tracks


def animate(root):
    found = nodes(root)
    rest = {name: (obj.location.copy(), obj.rotation_euler.copy(), obj.scale.copy()) for name, obj in found.items()}
    for clip in CLIPS:
        grouped = {}
        for (name, path), keys in poses(root, clip).items():
            grouped.setdefault(name, {})[path] = keys
        for name, channels in grouped.items():
            obj = found[name]
            obj.animation_data_create()
            action = bpy.data.actions.new(clip + "__" + name)
            obj.animation_data.action = action
            for path, keys in channels.items():
                for time, value in keys:
                    setattr(obj, path, value)
                    obj.keyframe_insert(data_path=path, frame=1 + time * FPS)
            for layer in action.layers:
                for strip in layer.strips:
                    for bag in strip.channelbags:
                        for curve in bag.fcurves:
                            for point in curve.keyframe_points:
                                point.interpolation = "BEZIER"
                                point.handle_left_type = point.handle_right_type = "AUTO_CLAMPED"
                            curve.update()
            obj.animation_data.action = None
            nla = obj.animation_data.nla_tracks.new()
            nla.name = clip
            nla.strips.new(clip, 1, action)
            nla.mute = True
            obj.location, obj.rotation_euler, obj.scale = rest[name]
    return rest


def export(root, path):
    wrapper = empty("WakingBaseAsset" if path.stem.endswith("base") else "WakingKitAsset")
    root.parent = wrapper
    bpy.context.scene.frame_set(0)
    if common.POLISH is not None:
        polish.bake(wrapper, common.POLISH)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in common.tree(wrapper): obj.select_set(True)
    bpy.context.view_layer.objects.active = wrapper
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True,
        export_yup=True, export_materials="EXPORT", export_vertex_color="ACTIVE",
        export_extras=False, export_animations=True, export_animation_mode="NLA_TRACKS",
        export_merge_animation="NLA_TRACK", export_frame_range=False,
        export_anim_slide_to_zero=True, export_force_sampling=True,
        export_optimize_animation_keep_anim_object=True,
        export_cameras=False, export_lights=False)
    blob = path.read_bytes()
    json_size = struct.unpack_from("<I", blob, 12)[0]
    gltf = json.loads(blob[20:20 + json_size])
    for row in gltf["nodes"]:
        name = row.get("name", "")
        stem, _, suffix = name.rpartition(".")
        if stem and suffix.isdecimal(): row["name"] = stem
    encoded = json.dumps(gltf, separators=(",", ":"), ensure_ascii=False).encode()
    encoded += b" " * ((-len(encoded)) % 4)
    binary_chunk = blob[20 + json_size:]
    blob = struct.pack("<III", 0x46546c67, 2, 20 + len(encoded) + len(binary_chunk)) + struct.pack("<II", len(encoded), 0x4e4f534a) + encoded + binary_chunk
    path.write_bytes(blob)
    common.canonical_indices(str(path), vertices=common.POLISH is not None)
    blob = path.read_bytes()
    anims = {row["name"] for row in gltf.get("animations", [])}
    assert anims == set(CLIPS), (path, anims)
    tris = verts = draws = 0
    for node in gltf["nodes"]:
        if "mesh" not in node: continue
        for primitive in gltf["meshes"][node["mesh"]]["primitives"]:
            draws += 1
            verts += gltf["accessors"][primitive["attributes"]["POSITION"]]["count"]
            tris += gltf["accessors"][primitive["indices"]]["count"] // 3
    caps = (10000, 9600, 32) if path.stem.endswith("base") else (4000, 4000, 18)
    assert 0 < tris <= caps[0] and verts <= caps[1] and draws <= caps[2], (path, tris, verts, draws, caps)
    result = {"file": path.name, "bytes": len(blob), "sha256": hashlib.sha256(blob).hexdigest(),
              "tris": tris, "verts": verts, "draws": draws, "clips": sorted(anims)}
    print("WAK_EXPORT", json.dumps(result, sort_keys=True))
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, default=MODELS)
    parser.add_argument("--preview", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    common.reset()
    materials()
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1
    scene.render.fps = FPS
    base, kit = build_base(), build_kit()
    for root in (base, kit): animate(root)
    args.out.mkdir(parents=True, exist_ok=True)
    results = [export(base, args.out / "boss_waking_base.glb"), export(kit, args.out / "boss_waking_kit.glb")]
    if args.preview:
        import waking_preview
        waking_preview.render(args.out, PREVIEW, results)


if __name__ == "__main__":
    main()
