"""Bake each elite's bolted real-world equipment as one multi-material mesh (<=3 slots).

Every attachment uses at most three materials from the worn iron, brass, stone, wood,
canvas, rope, porcelain and dull chipped-paint surfaces the machines already share.
Zero glow, zero signal red (#ff3420) or player orange.

Run:
  blender -b --factory-startup --python-exit-code 1 -P tools/blender/elite_crests.py
"""
from math import cos, pi, sin, sqrt
from pathlib import Path
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common
import pair_slots
from consumable_cartridges import ALONG_X, ALONG_Y

# Material slots (matched 1:1 in src/combat/elite_attachment_materials.gd).
IRON = "ea_iron"
IRON_DARK = "ea_iron_dark"
BRASS = "ea_brass"
STONE = "ea_stone"
WOOD = "ea_wood"
CANVAS = "ea_canvas"
ROPE = "ea_rope"
CERAMIC = "ea_ceramic"
TEAL = "ea_paint_teal"
PLATE = "ea_paint_plate"

SLOT_SPECS = {
    IRON: {"vc": True, "rough": 0.46, "metal": 0.42},
    IRON_DARK: {"vc": True, "rough": 0.68, "metal": 0.45},
    BRASS: {"vc": True, "rough": 0.44, "metal": 0.50},
    STONE: {"vc": True, "rough": 0.90, "metal": 0.02},
    WOOD: {"vc": True, "rough": 0.84, "metal": 0.0},
    CANVAS: {"vc": True, "rough": 0.90, "metal": 0.0},
    ROPE: {"vc": True, "rough": 0.94, "metal": 0.0},
    CERAMIC: {"vc": True, "rough": 0.38, "metal": 0.04},
    TEAL: {"vc": True, "rough": 0.70, "metal": 0.10},
    PLATE: {"vc": True, "rough": 0.74, "metal": 0.25},
}

# Subtle AO/grime tones (multiplied weakly in shader over real PBR textures).
HI = "f8f7f4"
MID = "e2e0dc"
DARK = "a4a19c"
SOOT = "6d6a66"

# Base colors strictly for Blender preview renders & glTF base-color fallback.
PREVIEW_TINT = {
    IRON: "b8c0c8",
    IRON_DARK: "42464c",
    BRASS: "d4c07a",
    STONE: "cfd2cc",
    WOOD: "c6bba4",
    CANVAS: "e0dcd0",
    ROPE: "cfc6ad",
    CERAMIC: "e4e6df",
    TEAL: "8eb3af",
    PLATE: "928a7f",
}

SIDES = (-1, 1)


def _register_slots():
    for name, spec in SLOT_SPECS.items():
        common.SLOTS[name] = dict(spec)


def _bolt(p, loc, rot=(0.0, 0.0, 0.0), r=0.045, h=0.055, slot=BRASS, color=HI):
    p.cyl(slot, r, r * 0.94, h, 6, loc, rot, color)


def _plate(p, z, w, d, h, cut, slot=IRON, color=MID):
    x, y = w * 0.5, d * 0.5
    c = min(cut, x * 0.4, y * 0.4)
    outline = [
        (-x + c, -y), (x - c, -y), (x, -y + c), (x, y - c),
        (x - c, y), (-x + c, y), (-x, y - c), (-x, -y + c),
    ]
    return p.prism(slot, outline, h, Matrix.Translation((0.0, 0.0, z)), color)


def _panel(p, points, depth, slot, color=MID, side_slot=None, side_color=None, y=0.0):
    m = Matrix.Translation((0.0, y, 0.0)) @ Matrix.Rotation(pi / 2.0, 4, "X")
    return p.prism(slot, points, depth, m, color, side_slot or slot, side_color or color)


def _axle(p, x, z, radius, depth, slot, color=MID, y=0.0, segs=12):
    return p.cyl(slot, radius, radius, depth, segs, (x, y, z), ALONG_Y, color)


def _saddle(p, w=0.82, d=0.72, drop=0.32, foot_spread=0.18, bolt_slot=BRASS, circular=False):
    """Heavy bolted mounting saddle whose feet bite down below z=0 into the machine hull."""
    if circular:
        r = max(w, d) * 0.5
        p.cyl(IRON, r * 1.12, r * 1.02, drop, 16, (0.0, 0.0, -drop * 0.5 + 0.02), color=DARK)
        p.cyl(IRON, r * 1.06, r * 1.06, 0.14, 16, (0.0, 0.0, 0.09), color=MID)
        p.ring(IRON, r * 0.82, r * 1.18, 0.09, 16, (0.0, 0.0, 0.18), color=DARK)
        for i in range(8):
            a = i * TAU_8
            bx, by = (r * 1.04) * cos(a), (r * 1.04) * sin(a)
            _bolt(p, (bx, by, 0.23), r=0.042, h=0.055, slot=bolt_slot)
        return
    # Rectangular beveled base plate seated flush across z=0
    _plate(p, 0.06, w, d, 0.12, 0.09, IRON, MID)
    _plate(p, 0.14, w * 0.86, d * 0.86, 0.07, 0.07, IRON, DARK)
    # Four splayed mounting straps dipping well below z=0 so nothing ever floats on curved roofs
    hw, hd = w * 0.44, d * 0.44
    for sx in SIDES:
        for sy in SIDES:
            top = Vector((sx * hw * 0.86, sy * hd * 0.86, 0.08))
            bot = Vector((sx * (hw + foot_spread), sy * (hd + foot_spread * 0.55), -drop))
            p.beam(IRON, top, bot, 0.15, 0.08, DARK)
            # Rivet/bolt plate right on the lip
            _bolt(p, (sx * (hw - 0.02), sy * (hd - 0.02), 0.13), r=0.048, h=0.065, slot=bolt_slot)
    # Side vertical gusset ribs
    for sx in SIDES:
        p.beam(IRON, (sx * hw * 0.72, 0.0, 0.0), (sx * hw * 0.55, 0.0, 0.28), 0.09, d * 0.55, DARK)


TAU_8 = pi / 4.0


# ---------------------------------------------------------------------------
# WORLD 2 (most urgent): rubble_shell, cave_tremor, burrow_ambush
# ---------------------------------------------------------------------------

def rubble_shell(p):
    """Uneven stacked courses of broken pale limestone bound in dark iron straps (3 mats)."""
    _saddle(p, w=1.42, d=0.66, drop=0.34, bolt_slot=IRON_DARK)
    # Dark iron mounting channel gripping the base course
    p.box(IRON_DARK, (1.84, 0.56, 0.16), (0.0, 0.0, 0.22), color=DARK)
    # Course 1: uneven quarry blocks (no equal castle spacing!)
    for cx, bw, bh, depth, y_off, rot_y, col in (
        (-0.66, 0.52, 0.42, 0.48, -0.02, -0.03, HI),
        (-0.08, 0.62, 0.48, 0.52, 0.02, 0.02, MID),
        (0.58, 0.64, 0.38, 0.46, -0.01, 0.04, HI),
    ):
        p.box(STONE, (bw, depth, bh), (cx, y_off, 0.28 + bh * 0.5), (0.0, rot_y, 0.0), color=col)
    # Course 2: broken staggered limestone slabs of differing heights & widths
    for cx, bw, bh, depth, y_off, rot_y, col in (
        (-0.74, 0.38, 0.36, 0.44, 0.02, 0.05, MID),
        (-0.24, 0.54, 0.44, 0.48, -0.02, -0.02, HI),
        (0.32, 0.46, 0.34, 0.45, 0.01, 0.06, MID),
        (0.76, 0.38, 0.28, 0.42, -0.01, -0.05, HI),
    ):
        p.box(STONE, (bw, depth, bh), (cx, y_off, 0.68 + bh * 0.5), (0.0, rot_y, 0.0), color=col)
    # Course 3: asymmetric broken limestone cap slabs (reads as piled armour stone, NOT castle towers!)
    for cx, bw, bh, depth, rot_y in (
        (-0.46, 0.50, 0.30, 0.44, -0.06),
        (0.16, 0.62, 0.38, 0.46, 0.04),
    ):
        p.box(STONE, (bw, depth, bh), (cx, 0.0, 1.08 + bh * 0.5), (0.0, rot_y, 0.0), color=HI)
    # Chipped dull quarry-slab wedge perched slightly off-center (breaks any symmetry!)
    p.box(STONE, (0.34, 0.38, 0.20), (-0.08, -0.02, 1.44), (0.0, -0.10, 0.0), color=HI)
    # Heavy dark iron binding straps wrapping the uneven stone pile
    for sx, x_bot, x_top in ((-1, -0.56, -0.48), (1, 0.48, 0.36)):
        p.beam(IRON_DARK, (x_bot, -0.29, 0.20), (x_top, -0.27, 1.24), 0.11, 0.06, DARK)
        p.beam(IRON_DARK, (x_bot, 0.29, 0.20), (x_top, 0.27, 1.24), 0.11, 0.06, DARK)
        p.beam(IRON_DARK, (x_top, -0.27, 1.24), (x_top, 0.27, 1.24), 0.11, 0.06, DARK)
        for z in (0.42, 0.78, 1.06):
            tx = x_bot + (x_top - x_bot) * ((z - 0.20) / 1.04)
            _bolt(p, (tx, -0.32, z), ALONG_Y, r=0.042, h=0.05, slot=IRON_DARK, color=HI)
            _bolt(p, (tx, 0.32, z), ALONG_Y, r=0.042, h=0.05, slot=IRON_DARK, color=HI)
    # Diagonal iron brace strap clamping the right shoulder down to the saddle
    p.beam(IRON_DARK, (0.86, -0.25, 0.24), (0.28, -0.25, 1.06), 0.09, 0.06, DARK)
    p.beam(IRON_DARK, (0.86, 0.25, 0.24), (0.28, 0.25, 1.06), 0.09, 0.06, DARK)
    # Horizontal iron clamping band across the waist
    p.box(IRON_DARK, (1.88, 0.56, 0.10), (0.0, 0.0, 0.68), color=DARK)
    # Subtle dull chipped teal painted stripe on one cap slab (accent only)
    p.box(TEAL, (0.44, 0.49, 0.08), (0.16, 0.0, 1.26), (0.0, 0.04, 0.0), color=MID)
    # Note: make saddle feet/plates match IRON_DARK so total slots stay exactly 3: stone, iron_dark, teal!
    for f in p.bm.faces:
        if p.slots[f.material_index] == IRON:
            f.material_index = p._slot(IRON_DARK)
    # Recompute clean slot list keeping only used slots (<= 3!)
    used = sorted({f.material_index for f in p.bm.faces})
    remap = {old: new for new, old in enumerate(used)}
    p.slots = [p.slots[i] for i in used]
    for f in p.bm.faces:
        f.material_index = remap[f.material_index]


def cave_tremor(p):
    """Stacked forged-iron seismic chevrons bolted to twin slim central stanchions (3 mats)."""
    _saddle(p, w=0.92, d=0.60, drop=0.34, bolt_slot=BRASS)
    # Slim twin inner stanchions so open sky shows clearly beneath the wide V-wings!
    for sx in SIDES:
        x = sx * 0.34
        p.box(IRON, (0.14, 0.28, 1.06), (x, 0.0, 0.66), color=DARK)
    # Central spine post rising from saddle into both chevron apexes
    p.box(IRON, (0.18, 0.32, 0.98), (0.0, 0.0, 0.60), color=DARK)
    # Two bold stacked downward-pointing V-chevrons separated by clear daylight
    for idx, (z_apex, thickness, width_x, arm_rise) in enumerate((
        (0.24, 0.22, 0.88, 0.54),
        (0.92, 0.24, 0.98, 0.64),
    )):
        pts = [
            (0.0, z_apex),
            (width_x, z_apex + arm_rise),
            (width_x - 0.14, z_apex + arm_rise + 0.24),
            (0.0, z_apex + thickness + 0.06),
            (-width_x + 0.14, z_apex + arm_rise + 0.24),
            (-width_x, z_apex + arm_rise),
        ]
        _panel(p, pts, 0.30, IRON, MID if idx == 1 else DARK)
        # Flanged raised iron rim plates along upper chevron edge
        for sx in SIDES:
            p.beam(IRON, (0.0, 0.0, z_apex + 0.04), (sx * (width_x - 0.06), 0.0, z_apex + arm_rise + 0.04),
                   0.10, 0.36, DARK)
        # Dull chipped teal stripe inset along upper chevron arms (accent only)
        if idx == 1:
            for sx in SIDES:
                p.beam(TEAL, (sx * 0.18, -0.17, z_apex + 0.20), (sx * 0.82, -0.17, z_apex + arm_rise + 0.15),
                       0.09, 0.05, MID)
                p.beam(TEAL, (sx * 0.18, 0.17, z_apex + 0.20), (sx * 0.82, 0.17, z_apex + arm_rise + 0.15),
                       0.09, 0.05, MID)
    # Chunky brass hex bolts fastening chevrons to stanchions and apex
    for z in (0.56, 1.24):
        for sx in SIDES:
            _bolt(p, (sx * 0.34, -0.19, z), ALONG_Y, r=0.068, h=0.08, slot=BRASS)
            _bolt(p, (sx * 0.34, 0.19, z), ALONG_Y, r=0.068, h=0.08, slot=BRASS)
    for z in (0.40, 1.08):
        _bolt(p, (0.0, -0.19, z), ALONG_Y, r=0.078, h=0.09, slot=BRASS)
        _bolt(p, (0.0, 0.19, z), ALONG_Y, r=0.078, h=0.09, slot=BRASS)


def burrow_ambush(p):
    """Worn cast-brass helical earth auger on a circular bolted iron gearbox collar (3 mats)."""
    # Circular flanged bearing saddle so slow rotation around Z (Godot Y) looks mechanically true
    _saddle(p, w=0.96, d=0.96, drop=0.34, bolt_slot=BRASS, circular=True)
    # Weathered riveted gearbox drum collar
    p.cyl(PLATE, 0.44, 0.39, 0.28, 16, (0.0, 0.0, 0.28), color=MID)
    p.ring(IRON, 0.36, 0.48, 0.09, 16, (0.0, 0.0, 0.44), color=DARK)
    for i in range(6):
        a = i * pi / 3.0
        _bolt(p, (0.42 * cos(a), 0.42 * sin(a), 0.45),
              (0.0, 0.0, a), r=0.038, h=0.06, slot=BRASS)
    # Heavy forged iron tapered inner auger core shaft (seated right into collar)
    p.cyl(IRON, 0.28, 0.04, 1.32, 14, (0.0, 0.0, 1.02), color=DARK)
    # Crisp wide helical worn-brass screw flighting (3 full turns, starting seated on collar!)
    steps = 36
    turns = 3.0
    z_start, z_end = 0.46, 1.58
    bm = p.bm
    slot_idx = p._slot(BRASS)
    col_hi = common.rgba(HI)
    col_mid = common.rgba(MID)
    prev_ring = None
    for i in range(steps + 1):
        t = i / steps
        ang = t * turns * 2.0 * pi
        z = z_start + t * (z_end - z_start)
        r_in = 0.24 * (1.0 - 0.80 * t)
        # Smooth ramp-in on the first 10% so the bottom blade starts flush out of the iron hub
        ramp = min(1.0, t / 0.10)
        r_out = r_in + (0.68 * (1.0 - 0.64 * t) - r_in) * (0.35 + 0.65 * ramp)
        half_th = 0.048 * (1.0 - 0.36 * t)
        ca, sa = cos(ang), sin(ang)
        v_ib = bm.verts.new((r_in * ca, r_in * sa, z - half_th))
        v_it = bm.verts.new((r_in * ca, r_in * sa, z + half_th))
        v_ob = bm.verts.new((r_out * ca, r_out * sa, z - half_th * 0.55))
        v_ot = bm.verts.new((r_out * ca, r_out * sa, z + half_th * 0.55))
        ring = (v_ib, v_ob, v_ot, v_it)
        if prev_ring is not None:
            for k in range(4):
                nk = (k + 1) % 4
                f = bm.faces.new((prev_ring[k], prev_ring[nk], ring[nk], ring[k]))
                f.material_index = slot_idx
                c = col_hi if k in (1, 2) else col_mid
                for loop in f.loops:
                    loop[p.col] = c
        else:
            f = bm.faces.new((v_ib, v_it, v_ot, v_ob))
            f.material_index = slot_idx
            for loop in f.loops:
                loop[p.col] = col_mid
        if i == steps:
            f = bm.faces.new((v_ib, v_ob, v_ot, v_it))
            f.material_index = slot_idx
            for loop in f.loops:
                loop[p.col] = col_hi
        prev_ring = ring
    # Sharp hardened brass pilot point at top
    p.cyl(BRASS, 0.14, 0.012, 0.36, 8, (0.0, 0.0, 1.66), color=HI)
    # Cross drive pin collar at base of shaft
    _axle(p, 0.0, 0.47, 0.065, 0.60, IRON, DARK)


# ---------------------------------------------------------------------------
# WORLD 1: stamp, rail, rearblast, arc_fence, slag_wake, pressure_surge
# ---------------------------------------------------------------------------

def stamp(p):
    """Heavy anvil block clamped beneath a bolted arched yoke clamp (3 mats)."""
    _saddle(p, w=0.96, d=0.72, drop=0.34, bolt_slot=BRASS)
    # Stubby forged iron pedestal waist
    p.box(IRON, (0.76, 0.48, 0.24), (0.0, 0.0, 0.28), color=DARK)
    # Classic broad blacksmith anvil projecting forward (-Y in Blender = +Z in Godot)
    # Wide flanged foot, concave waist, broad flat face + forward tapered horn + rear heel
    anvil_pts = [
        (-0.56, 0.36), (0.56, 0.36), (0.50, 0.50), (0.34, 0.56),
        (0.32, 0.72), (0.64, 0.80), (0.70, 0.96), (-0.70, 0.96),
        (-0.76, 0.80), (-0.34, 0.72), (-0.36, 0.56), (-0.50, 0.50),
    ]
    _panel(p, anvil_pts, 0.52, IRON, MID, y=-0.30)
    # Forward overhanging nose / horn (projects -Y so Godot +Z end > 0.7)
    p.box(IRON, (0.66, 0.42, 0.24), (0.0, -0.74, 0.83), color=MID)
    p.cyl(IRON, 0.14, 0.03, 0.28, 10, (0.0, -0.98, 0.84), ALONG_Y, HI)
    # Heavy vertical C-clamp yoke arch spanning over the anvil
    for sx in SIDES:
        p.box(IRON, (0.16, 0.34, 0.92), (sx * 0.52, -0.26, 0.72), color=DARK)
        _bolt(p, (sx * 0.52, -0.45, 0.52), ALONG_Y, r=0.048, h=0.06, slot=BRASS)
    p.box(TEAL, (1.22, 0.36, 0.18), (0.0, -0.26, 1.18), color=MID)
    # Central vertical brass screw stem + T-handle bar on top
    p.cyl(BRASS, 0.10, 0.10, 0.32, 10, (0.0, -0.26, 1.24), color=HI)
    p.cyl(BRASS, 0.14, 0.14, 0.10, 6, (0.0, -0.26, 1.07), color=MID)
    p.rod(IRON, (-0.34, -0.26, 1.38), (0.34, -0.26, 1.38), 0.048, 8, DARK)
    for sx in SIDES:
        _bolt(p, (sx * 0.34, -0.26, 1.38), ALONG_X, r=0.062, h=0.06, slot=BRASS)


def rail(p):
    """Two short parallel steel I-rails bolted across four timber sleepers (3 mats)."""
    _saddle(p, w=0.34, d=1.10, drop=0.34, foot_spread=0.05, bolt_slot=BRASS)
    # Sturdy longitudinal timber crib bed (narrow X < 0.56 for silhouette check, long Y)
    p.box(WOOD, (0.44, 1.84, 0.14), (0.0, -0.34, 0.24), color=DARK)
    # Four crosswise timber sleepers projecting cleanly
    for y in (-1.12, -0.60, -0.08, 0.44):
        p.box(WOOD, (0.50, 0.18, 0.16), (0.0, y, 0.36), color=MID)
    # Twin parallel iron I-rails running fore-to-aft (narrow <0.56 X, long >1.8 Y)
    for sx in SIDES:
        x = sx * 0.155
        # Rail foot flange
        p.box(IRON, (0.12, 2.02, 0.06), (x, -0.34, 0.47), color=DARK)
        # Rail web
        p.box(IRON, (0.06, 2.02, 0.22), (x, -0.34, 0.61), color=DARK)
        # Thick rail head
        p.box(IRON, (0.105, 2.04, 0.09), (x, -0.34, 0.76), color=HI)
        # Small angled end bumper stops at rear
        p.box(IRON, (0.12, 0.14, 0.24), (x, 0.56, 0.88), (-0.30, 0.0, 0.0), color=MID)
        # Brass rail clips & tie spikes at every sleeper
        for y in (-1.12, -0.60, -0.08, 0.44):
            _bolt(p, (x + sx * 0.05, y, 0.48), r=0.030, h=0.06, slot=BRASS)
            _bolt(p, (x - sx * 0.05, y, 0.48), r=0.030, h=0.06, slot=BRASS)
    # Twin cross tie-rods between the rails
    for y in (-0.86, 0.18):
        p.rod(BRASS, (-0.17, y, 0.58), (0.17, y, 0.58), 0.026, 8, MID)


def rearblast(p):
    """Fan of three thick-walled flared exhaust pipes angling upward & aft (3 mats)."""
    _saddle(p, w=0.96, d=0.68, drop=0.34, bolt_slot=BRASS)
    # Collector manifold box & weathered riveted heat-shield backing plate
    p.box(IRON, (0.94, 0.56, 0.34), (0.0, 0.02, 0.32), color=DARK)
    _panel(p, [(-0.56, 0.18), (0.56, 0.18), (0.48, 0.62), (-0.48, 0.62)], 0.08, PLATE, MID, y=-0.24)
    # Three fanned hollow flared exhaust pipes projecting aft (+Y in Blender = -Z in Godot)
    specs = (
        ((-0.30, 0.10, 0.38), Vector((-0.52, 0.86, 0.42)).normalized(), 0.96, 0.24),
        ((0.0, 0.12, 0.46), Vector((0.0, 0.92, 0.52)).normalized(), 1.06, 0.26),
        ((0.30, 0.10, 0.38), Vector((0.52, 0.86, 0.42)).normalized(), 0.96, 0.24),
    )
    for base, axis, length, r_end in specs:
        a = Vector(base)
        angle = Vector((0.0, 0.0, 1.0)).rotation_difference(axis).to_euler()
        p.rod(IRON, a, a + axis * length, 0.13, 12, DARK, r2=r_end)
        # Flared hollow trumpet mouth
        p.ring(IRON, r_end - 0.065, r_end + 0.045, 0.14, 12, a + axis * length, angle, MID)
        p.rod(IRON, a + axis * (length - 0.08), a + axis * (length - 0.02), r_end - 0.04, 12, SOOT)
        # Two brass heat-clamp bands around each pipe
        for t, br in ((0.30, 0.18), (0.68, 0.24)):
            p.ring(BRASS, br - 0.04, br + 0.035, 0.09, 12, a + axis * (length * t), angle, HI)


def arc_fence(p):
    """Two tall ribbed porcelain insulators on an iron crossbar mast (3 mats)."""
    _saddle(p, w=0.92, d=0.60, drop=0.34, bolt_slot=BRASS)
    # Central stout iron mast & riveted crossbar pole
    p.cyl(IRON, 0.15, 0.12, 0.48, 10, (0.0, 0.0, 0.36), color=DARK)
    p.box(IRON, (1.66, 0.18, 0.16), (0.0, 0.0, 0.56), color=DARK)
    # Angled diagonal iron struts supporting the crossbar
    for sx in SIDES:
        p.beam(IRON, (0.0, 0.0, 0.18), (sx * 0.58, 0.0, 0.52), 0.09, 0.11, DARK)
        # Mounting collar under each insulator
        p.cyl(IRON, 0.16, 0.14, 0.10, 12, (sx * 0.66, 0.0, 0.65), color=DARK)
        # Iconic stacked ribbed-skirt cream porcelain insulator bell tower
        for z, rb, rt, h in (
            (0.76, 0.25, 0.13, 0.13),
            (0.92, 0.24, 0.13, 0.13),
            (1.08, 0.23, 0.12, 0.13),
            (1.24, 0.21, 0.11, 0.13),
        ):
            p.cyl(CERAMIC, rb, rt, h, 14, (sx * 0.66, 0.0, z), color=HI)
        # Insulator inner ceramic core
        p.cyl(CERAMIC, 0.11, 0.10, 0.64, 10, (sx * 0.66, 0.0, 0.98), color=MID)
        # Brass top terminal cap & hex stud
        p.cyl(BRASS, 0.13, 0.12, 0.14, 12, (sx * 0.66, 0.0, 1.38), color=HI)
        p.cyl(BRASS, 0.055, 0.045, 0.18, 8, (sx * 0.66, 0.0, 1.52), color=MID)
        _bolt(p, (sx * 0.66, -0.10, 0.56), ALONG_Y, r=0.04, h=0.05, slot=BRASS)
    # Overhead brass conductor rod linking the two insulator caps
    p.rod(BRASS, (-0.66, 0.0, 1.38), (0.66, 0.0, 1.38), 0.042, 8, MID)


def slag_wake(p):
    """Heavy iron foundry crucible with a pouring lip in a trunnion yoke (3 mats)."""
    _saddle(p, w=1.08, d=0.68, drop=0.34, bolt_slot=BRASS)
    # Twin cast-iron trunnion A-frame uprights holding the crucible
    for sx in SIDES:
        x = sx * 0.60
        p.beam(IRON, (x, -0.18, 0.14), (x, 0.0, 0.88), 0.13, 0.13, DARK)
        p.beam(IRON, (x, 0.22, 0.14), (x, 0.0, 0.88), 0.13, 0.13, DARK)
        p.cyl(BRASS, 0.14, 0.14, 0.14, 10, (x, 0.0, 0.88), ALONG_X, HI)
    # Heavy open-topped foundry crucible pot tilted slightly aft (+Y in Blender = -Z in Godot)
    tilt = Matrix.Translation((0.0, 0.08, 0.84)) @ Matrix.Rotation(-0.34, 4, "X")
    # Outer vessel wall (thick hollow iron ring stacked + solid bottom)
    def place_cyl(rb, rt, h, z, slot, col):
        m = tilt @ Matrix.Translation((0.0, 0.0, z))
        r = common.bmesh.ops.create_cone(p.bm, cap_ends=True, cap_tris=False, segments=16,
                                         radius1=rb, radius2=rt, depth=h, matrix=m)
        p.paint(p._faces(r["verts"]), slot, col)

    place_cyl(0.38, 0.44, 0.16, -0.34, IRON, DARK)
    # Hollow bowl wall via thick rings so opening reads as a real pot
    for z, ri, ro, h, slot, col in (
        (-0.18, 0.30, 0.47, 0.22, IRON, DARK),
        (0.06, 0.36, 0.52, 0.26, PLATE, MID),
        (0.28, 0.40, 0.56, 0.18, IRON, MID),
        (0.38, 0.42, 0.60, 0.09, BRASS, HI),
    ):
        m = tilt @ Matrix.Translation((0.0, 0.0, z))
        p.ring(slot, ri, ro, h, 16, m.to_translation(), m.to_euler(), col)
    # Dark interior crust
    place_cyl(0.36, 0.38, 0.06, 0.10, IRON, SOOT)
    # Reinforcing brass hoops & trunnion strap ears
    p.ring(BRASS, 0.50, 0.57, 0.075, 16, tilt.to_translation(), tilt.to_euler(), HI)
    # Pronounced flared pouring lip projecting aft (+Y in Blender = -Z in Godot)
    spout_m = tilt @ Matrix.Translation((0.0, 0.62, 0.28)) @ Matrix.Rotation(-0.48, 4, "X")
    p.prism(IRON, [(-0.24, -0.22), (0.24, -0.22), (0.13, 0.54), (-0.13, 0.54)], 0.12, spout_m, MID)
    for sx in SIDES:
        side_m = tilt @ Matrix.Translation((sx * 0.19, 0.66, 0.36)) @ Matrix.Rotation(-0.48, 4, "X") @ Matrix.Rotation(pi / 2.0, 4, "Y")
        p.prism(IRON, [(-0.14, -0.26), (0.04, -0.26), (0.04, 0.52), (-0.08, 0.50)], 0.065, side_m, DARK)


def pressure_surge(p):
    """Classic 5-spoke industrial hand wheel atop a flanged iron pressure valve (3 mats)."""
    _saddle(p, w=0.84, d=0.72, drop=0.34, bolt_slot=BRASS)
    # Heavy cast-iron flanged pressure valve tee body
    p.cyl(IRON, 0.24, 0.24, 0.56, 12, (0.0, 0.0, 0.30), ALONG_X, DARK)
    for sx in SIDES:
        p.cyl(IRON, 0.30, 0.30, 0.09, 12, (sx * 0.26, 0.0, 0.30), ALONG_X, MID)
    # Tall valve bonnet neck + brass packing gland nut
    p.cyl(IRON, 0.16, 0.14, 0.42, 12, (0.0, 0.0, 0.58), color=DARK)
    p.cyl(BRASS, 0.18, 0.18, 0.10, 6, (0.0, 0.0, 0.72), color=HI)
    p.cyl(BRASS, 0.075, 0.075, 0.38, 10, (0.0, 0.0, 0.88), color=MID)
    # Rear brass bypass pipe elbow (gives strong silhouette from the side too)
    p.rod(IRON, (0.0, 0.22, 0.40), (0.0, 0.52, 0.40), 0.10, 10, DARK)
    p.rod(BRASS, (0.0, 0.52, 0.40), (0.0, 0.34, 0.92), 0.075, 10, MID)
    # Bold vertical 5-spoke dull-teal chipped-paint hand wheel centered high for 25 m clarity
    wheel_z = 1.06
    p.ring(TEAL, 0.44, 0.58, 0.13, 24, (0.0, -0.06, wheel_z), ALONG_Y, MID)
    p.ring(IRON, 0.48, 0.54, 0.15, 24, (0.0, -0.06, wheel_z), ALONG_Y, DARK)
    for i in range(5):
        a = i * 2.0 * pi / 5.0 + pi / 2.0
        p.rod(TEAL, (0.0, -0.06, wheel_z), (0.48 * cos(a), -0.06, wheel_z + 0.48 * sin(a)), 0.055, 8, MID)
        _bolt(p, (0.51 * cos(a), -0.14, wheel_z + 0.51 * sin(a)), ALONG_Y, r=0.036, h=0.04, slot=BRASS)
    # Brass hub nut in center of wheel
    p.cyl(BRASS, 0.14, 0.12, 0.24, 8, (0.0, -0.06, wheel_z), ALONG_Y, HI)


# ---------------------------------------------------------------------------
# WORLD 3: verb_brace, wind_shear, line_snare
# ---------------------------------------------------------------------------

def verb_brace(p):
    """Heavy X-crossed structural timber beams bolted with iron gusset plates (3 mats)."""
    _saddle(p, w=1.08, d=0.64, drop=0.34, bolt_slot=BRASS)
    # Two iron foot shoes gripping the lower ends of the crossed timbers
    for sx in SIDES:
        p.beam(IRON, (sx * 0.42, 0.0, 0.12), (sx * 0.72, 0.0, 0.36), 0.26, 0.30, DARK)
    # Bold X-cross of thick chamfered mine timbers (unmistakable X silhouette at 25 m!)
    for s in SIDES:
        a = Vector((-0.78, 0.0, 0.96 - s * 0.62))
        b = Vector((0.78, 0.0, 0.96 + s * 0.62))
        p.beam(WOOD, a, b, 0.26, 0.24, MID if s > 0 else HI)
        for end in (a, b):
            p.box(IRON, (0.28, 0.31, 0.28), end, (0.0, -s * 0.67, 0.0), color=DARK)
            _bolt(p, (end.x, -0.19, end.z), ALONG_Y, r=0.058, h=0.06, slot=BRASS)
            _bolt(p, (end.x, 0.19, end.z), ALONG_Y, r=0.058, h=0.06, slot=BRASS)
    # Central iron diamond gusset clamp plate & big brass through-bolt
    _panel(p, [(0.0, 0.62), (0.34, 0.96), (0.0, 1.30), (-0.34, 0.96)], 0.36, IRON, DARK)
    _bolt(p, (0.0, -0.22, 0.96), ALONG_Y, r=0.10, h=0.08, slot=BRASS)
    _bolt(p, (0.0, 0.22, 0.96), ALONG_Y, r=0.10, h=0.08, slot=BRASS)
    # Central vertical king-post connecting saddle to the X hub
    p.box(IRON, (0.18, 0.28, 0.62), (0.0, 0.0, 0.44), color=DARK)


def wind_shear(p):
    """Wide swept weathered canvas sail wing stretched on timber spars (3 mats)."""
    _saddle(p, w=0.92, d=0.68, drop=0.34, bolt_slot=IRON)
    # Heavy bolted central iron mast socket & taller vertical king post
    p.cyl(IRON, 0.17, 0.14, 0.72, 10, (0.0, 0.0, 0.48), color=DARK)
    # Wide twin swept weathered canvas wings stretched taut on timber spars
    for sx in SIDES:
        # Angled timber main leading spar rising boldly upward & outward
        root_pt = Vector((0.0, -0.02, 0.52))
        tip_pt = Vector((sx * 1.48, 0.04, 1.38))
        p.rod(WOOD, root_pt, tip_pt, 0.068, 8, MID, r2=0.036)
        # Lower timber trailing boom
        boom_end = Vector((sx * 1.04, 0.06, 0.62))
        p.rod(WOOD, Vector((0.0, 0.02, 0.42)), boom_end, 0.048, 8, DARK, r2=0.028)
        # Broad taut canvas sail panel spanning straight between spar & boom (zero gap!)
        wing_pts = [
            (0.0, 0.44),
            (sx * 0.0, 0.88),
            (sx * 0.56, 0.98),
            (sx * 1.46, 1.36),
            (sx * 1.24, 0.96),
            (sx * 1.02, 0.62),
            (sx * 0.46, 0.42),
        ]
        _panel(p, wing_pts, 0.08, CANVAS, HI if sx > 0 else MID, y=0.02)
        # Two stitched wood batten ribs visible on both sides of the wing
        for frac in (0.38, 0.70):
            p.rod(WOOD,
                  (sx * 1.00 * frac, 0.02, 0.43 + 0.19 * frac),
                  (sx * 1.46 * frac, 0.02, 0.54 + 0.82 * frac),
                  0.034, 6, DARK)
        # Iron ferrule collar clamping spar to central mast
        _bolt(p, (sx * 0.16, -0.08, 0.56), ALONG_Y, r=0.044, h=0.05, slot=IRON, color=HI)
    # Central iron dorsal spine strut aft for stability
    p.rod(IRON, (0.0, 0.10, 0.50), (0.0, 0.52, 0.22), 0.055, 8, DARK)
    p.cyl(IRON, 0.14, 0.12, 0.18, 10, (0.0, 0.0, 0.86), color=MID)


def line_snare(p):
    """Big forged iron crane hook with thick coiled mooring rope on a bollard reel (3 mats)."""
    _saddle(p, w=0.92, d=0.68, drop=0.34, bolt_slot=BRASS)
    # Side-mounted iron rope bollard / reel with flanged cheeks
    reel_x, reel_z = -0.22, 0.46
    _axle(p, reel_x, reel_z, 0.30, 0.36, IRON, DARK)
    for y in (-0.20, 0.20):
        _axle(p, reel_x, reel_z, 0.37, 0.08, IRON, MID, y)
    # Thick coiled braided hemp mooring rope wound around the reel drum
    for k in range(3):
        p.ring(ROPE, 0.22, 0.32, 0.085, 16, (reel_x, (k - 1) * 0.095, reel_z), ALONG_Y, HI if k == 1 else MID)
    _axle(p, reel_x, reel_z, 0.12, 0.50, BRASS, HI)
    # Angled heavy iron crane jib post rising up to the hook eye
    p.rod(IRON, (reel_x + 0.02, 0.0, 0.64), (-0.30, 0.0, 1.48), 0.10, 8, DARK, r2=0.09)
    # Big unmistakable forged J-shaped steel hook arching over a wide open throat!
    p.ring(IRON, 0.29, 0.50, 0.17, 20, (0.16, 0.0, 1.24), ALONG_Y, MID, arc=(-0.60, pi + 0.32))
    # Tapered sharp hook point & barb
    _panel(p, [(0.34, 1.24), (0.64, 1.06), (0.50, 0.78), (0.31, 0.88)], 0.15, IRON, HI)
    # Brass safety latch tongue inside the hook throat
    p.rod(BRASS, (-0.12, 0.0, 1.32), (0.24, 0.0, 1.08), 0.032, 8, HI)
    # Thick mooring rope paying out cleanly from drum up to the hook eye collar
    cord = [
        (-0.22, -0.18, 0.76),
        (-0.42, -0.24, 1.02),
        (-0.44, -0.16, 1.30),
        (-0.30, 0.0, 1.50),
    ]
    for a, b in zip(cord, cord[1:]):
        p.rod(ROPE, a, b, 0.058, 8, HI)
    for joint in cord[1:-1]:
        p.ico(ROPE, 0.068, 1, joint, color=MID)
    # Brass eye thimble at hook shackle
    p.ring(BRASS, 0.08, 0.16, 0.14, 12, (-0.30, 0.0, 1.50), ALONG_Y, HI)


BUILDERS = (
    stamp, rail, rearblast, arc_fence, slag_wake, pressure_surge,
    cave_tremor, burrow_ambush, rubble_shell,
    verb_brace, wind_shear, line_snare,
)


def _add_box_uv(obj, scale=0.8):
    me = obj.data
    uv = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        nx, ny, nz = abs(poly.normal.x), abs(poly.normal.y), abs(poly.normal.z)
        for li in poly.loop_indices:
            pt = me.vertices[me.loops[li].vertex_index].co
            if nz >= nx and nz >= ny:
                uv.data[li].uv = (pt.x * scale + 0.5, pt.y * scale + 0.5)
            elif ny >= nx:
                uv.data[li].uv = (pt.x * scale + 0.5, pt.z * scale + 0.5)
            else:
                uv.data[li].uv = (pt.y * scale + 0.5, pt.z * scale + 0.5)


def _apply_preview_colors():
    """Keep glTF fallback materials dull and realistic (Godot overrides them with shared PBR)."""
    for slot, hx in PREVIEW_TINT.items():
        mat = bpy.data.materials.get(slot)
        if mat is None or not mat.use_nodes:
            continue
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        if bsdf is None:
            continue
        nodes = mat.node_tree.nodes
        links = mat.node_tree.links
        # Multiply vertex AO lightly by the dull slot base tint for clean Blender renders
        tint = common.rgba(hx)
        attr = next((n for n in nodes if n.type == "VERTEX_COLOR"), None)
        if attr is not None:
            mix = nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 1.0
            mix.inputs["B"].default_value = tint
            links.new(attr.outputs["Color"], mix.inputs["A"])
            links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])


PAIRS = [("ea_iron", "ea_brass"), ("ea_iron_dark", "ea_paint_teal"), ("ea_wood", "ea_canvas")]


def _build_one(build, out_dir):
    common.reset()
    _register_slots()
    root = bpy.data.objects.new(build.__name__, None)
    bpy.context.scene.collection.objects.link(root)

    p = common.Part(build.__name__)
    build(p)

    # Hard rule: at most three materials per attachment.
    if len(p.slots) > 3:
        raise RuntimeError(f"{build.__name__} uses {len(p.slots)} materials (max 3): {p.slots}")

    me = bpy.data.meshes.new(build.__name__)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces)
    p.bm.to_mesh(me)
    p.bm.free()

    for slot in p.slots:
        me.materials.append(common.material(slot))
    _apply_preview_colors()

    obj = bpy.data.objects.new(build.__name__, me)
    obj.parent = root
    bpy.context.scene.collection.objects.link(obj)
    _add_box_uv(obj, scale=0.8)

    tris = sum(max(0, len(poly.vertices) - 2) for poly in me.polygons)
    print(f"CREST {build.__name__:16s} slots={p.slots} verts={len(me.vertices)} tris={tris}")
    path = str(out_dir / (build.__name__ + ".glb"))
    common.export(root, path)
    # The first pair a crest wears is drawn in one go, the third material by itself.
    for first, second in PAIRS:
        if first in p.slots and second in p.slots:
            pair_slots.join(path, first, second, first + "+" + second, False)
            break


def main():
    _register_slots()
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    only = None
    if "--only" in argv:
        i = argv.index("--only")
        only = set(argv[i + 1].split(","))
    out_dir = Path(common.args()["out"] or Path(common.MODELS) / "elite_crests")
    out_dir.mkdir(parents=True, exist_ok=True)
    for build in BUILDERS:
        if only is not None and build.__name__ not in only:
            continue
        _build_one(build, out_dir)


if __name__ == "__main__":
    main()
