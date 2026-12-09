"""Gate Crane No. 14 (Spillway rogue): sculpted riveted dieselpunk gantry crane.

blender -b --factory-startup --python gate_crane.py -- [--out file.glb]
Origin is the 2.4 m / 7.2 m collider centre, forward Godot -Z (Blender +Y).
Brief: design-v3/rogues/BRIEFS.md section 1; approved NB3 turnaround: gate_crane_ref.png.
Strict contract: GateCraneHull (fleet_paint), GateCraneArmour (part_state), GateCraneCore
(core_state), 7 rigid bones, <= 8800 T / <= 4900 V / 3 D, 1.0000 manifold, UV2 baked.
"""
import math
import os
import sys

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import common
import kit
import polish
from common import Part

kit.setup()
# Explicit hero bevels + UV2 AO/edge bake (sharp_angle=72 shares 45-deg chamfers -> <=4900 V & 1.0000 manifold!)
polish.enable(detail=1, subsurf=0, bevel=0.0, sharp_angle=72.0, edge=0.16, ao_strength=0.45)

HALF = 3.6
root = common.empty("GateCrane")
SLOT = "fleet_paint"
PETROL = "petrol"
PETROL_DARK = common.mix("petrol", "charcoal", 0.38)
WEAR = common.mix("petrol", "sandstone", 0.34)
WORN = common.mix("charcoal", "oxide", 0.38)
LEAF_IRON = common.mix("charcoal", "oxide", 0.22)
SLATE = "8e9fae"
SLATE_MID = "748696"


def at(x, y, z):
    return (x, y, z - HALF)


bone_rows = [
    ("CraneBody", at(0, 0, 0)),
    ("CraneJib", at(0, 0, 6.76)),
    ("CraneHook", at(0, 6.9, 4.2)),
    ("CraneLeaf", at(0, 6.9, 2.54)),
    ("CranePlateLeft", at(-0.72, -2.40, 5.55)),
    ("CranePlateRight", at(0.72, -2.40, 5.55)),
    ("CraneGovernor", at(0, -0.62, 6.4)),
]


def mast_width(z):
    return 1.54 * (1.0 - 0.39 * (z - 1.0) / 5.3)


def chamfer_rect(cx, cy, z, wx, wy, ch):
    hx, hy = wx * 0.5, wy * 0.5
    c = min(ch, hx * 0.45, hy * 0.45)
    pts = [
        (hx - c, -hy), (hx, -hy + c),
        (hx, hy - c), (hx - c, hy),
        (-hx + c, hy), (-hx, hy - c),
        (-hx, -hy + c), (-hx + c, -hy),
    ]
    return [Vector(at(cx + x, cy + y, z)) for x, y in pts]


def closed_loft(part, rows, slot, colors, cap_colors=None):
    """Watertight quad loft between equal-length 3D rings with closed start/end caps."""
    vs = [[part.bm.verts.new(Vector(p)) for p in row] for row in rows]
    n = len(rows[0])
    faces = []
    for ri in range(len(rows) - 1):
        a, b = vs[ri], vs[ri + 1]
        col = colors[ri] if isinstance(colors, list) else colors
        band = []
        for k in range(n):
            j = (k + 1) % n
            band.append(part.bm.faces.new((a[k], a[j], b[j], b[k])))
        part.paint(band, slot, col)
        faces.extend(band)
    c0_col = cap_colors[0] if cap_colors else (colors[0] if isinstance(colors, list) else colors)
    c1_col = cap_colors[1] if cap_colors else (colors[-1] if isinstance(colors, list) else colors)
    f0 = part.bm.faces.new(list(reversed(vs[0])))
    f1 = part.bm.faces.new(list(vs[-1]))
    part.paint([f0], slot, c0_col)
    part.paint([f1], slot, c1_col)
    faces.extend([f0, f1])
    bmesh.ops.recalc_face_normals(part.bm, faces=faces)
    return faces


def swept_tube(part, pts, radius, slot, color, segs=6):
    """Closed watertight polygonal tube swept along polyline pts (0 non-manifold cap seams!)."""
    pvecs = [Vector(p) for p in pts]
    rows = []
    for i, pt in enumerate(pvecs):
        if i == 0:
            t = (pvecs[1] - pvecs[0]).normalized()
        elif i == len(pvecs) - 1:
            t = (pvecs[-1] - pvecs[-2]).normalized()
        else:
            t = ((pvecs[i + 1] - pvecs[i]).normalized() + (pvecs[i] - pvecs[i - 1]).normalized()).normalized()
        ref = Vector((1, 0, 0)) if abs(t.x) < 0.85 else Vector((0, 0, 1))
        u = t.cross(ref).normalized()
        v = t.cross(u).normalized()
        rows.append([
            pt + (u * math.cos(k * math.tau / segs) + v * math.sin(k * math.tau / segs)) * radius
            for k in range(segs)
        ])
    return closed_loft(part, rows, slot, color)


def lathe_y(part, cy_start, z_c, y_r_cols, slot, segs=16):
    """Closed watertight cylinder/drum revolved around Blender Y axis at (0, y, z_c)."""
    rows = []
    for y, r, _ in y_r_cols:
        rows.append([
            Vector(at(r * math.cos(k * math.tau / segs), cy_start + y, z_c + r * math.sin(k * math.tau / segs)))
            for k in range(segs)
        ])
    cols = [c for _, _, c in y_r_cols[:-1]]
    return closed_loft(part, rows, slot, cols, cap_colors=(y_r_cols[0][2], y_r_cols[-1][2]))


hull = Part("GateCraneHull")
bind = kit.weights(hull)

# === BONE 0: CRANE BODY (rail undercarriage, bogies, plinth, riveted mast, side cab, rear winch drum) ===
# 1. Track rails + 8 flanged rail wheels with brass hub caps
for x in (-1.5, 1.5):
    hull.box(SLOT, (0.18, 4.36, 0.09), loc=at(x, 0, 0.045), color="brass")
    for y in (-1.5, 1.5):
        # Twin flanged charcoal rail wheels per bogie corner
        for dy in (-0.30, 0.30):
            hull.cyl(SLOT, 0.22, 0.22, 0.14, segs=8, loc=at(x, y + dy, 0.24), rot=(0, math.pi / 2, 0), color="charcoal")
            hull.cyl(SLOT, 0.09, 0.09, 0.20, segs=5, loc=at(x, y + dy, 0.24), rot=(0, math.pi / 2, 0), color="brass")
        # Beveled heavy steel bogie truck housing
        closed_loft(hull, [
            chamfer_rect(x, y, 0.26, 0.80, 1.12, 0.08),
            chamfer_rect(x, y, 0.74, 0.80, 1.08, 0.08),
            chamfer_rect(x, y, 0.84, 0.70, 0.96, 0.08),
        ], SLOT, [PETROL_DARK, WEAR], cap_colors=("charcoal", WEAR))
        # Bogie side bumper end-caps
        hull.box(SLOT, (0.86, 0.10, 0.22), loc=at(x, y + (0.56 if y > 0 else -0.56), 0.44), color="charcoal")

# 2. Twin flanged I-beam transverse gantry cross-girders linking left & right bogies
for y in (-1.5, 1.5):
    hull.box(SLOT, (3.64, 0.48, 0.34), loc=at(0, y, 0.62), color=PETROL)
    hull.box(SLOT, (3.68, 0.60, 0.08), loc=at(0, y, 0.82), color=WEAR)
    hull.box(SLOT, (3.68, 0.58, 0.08), loc=at(0, y, 0.42), color="charcoal")

# Longitudinal side frame ties connecting front & rear bogies along x=±1.18
for x in (-1.18, 1.18):
    hull.box(SLOT, (0.28, 2.50, 0.30), loc=at(x, 0, 0.62), color=PETROL_DARK)

# 3. Chamfered heavy steel central plinth & deck
closed_loft(hull, [
    chamfer_rect(0, 0, 0.48, 2.08, 2.08, 0.22),
    chamfer_rect(0, 0, 0.62, 2.14, 2.14, 0.22),
    chamfer_rect(0, 0, 1.10, 2.04, 2.04, 0.22),
    chamfer_rect(0, 0, 1.24, 1.84, 1.84, 0.20),
], SLOT, ["charcoal", PETROL, WEAR], cap_colors=("charcoal", WEAR))

# 4. Tapered riveted dieselpunk gantry mast (chamfered 8-sided monolith + 4 corner angle-iron ribs)
z_mast = (1.15, 2.05, 4.55, 6.26)
mast_rows = [chamfer_rect(0, 0, z, mast_width(z), mast_width(z), 0.12) for z in z_mast]
closed_loft(hull, mast_rows, SLOT, [PETROL_DARK, PETROL, PETROL_DARK], cap_colors=("charcoal", WEAR))

# Four corner riveted angle-iron steel flanges running up the mast corners
for sx in (-1, 1):
    for sy in (-1, 1):
        w0 = mast_width(1.20) * 0.48
        w1 = mast_width(6.15) * 0.48
        hull.beam(SLOT, at(sx * w0, sy * w0, 1.20), at(sx * w1, sy * w1, 6.15), 0.13, 0.13, color="charcoal")

def bolt_stud(part, slot, loc, r=0.055, h=0.055, color="charcoal"):
    """Compact 6-vert watertight octahedral bolt/rivet stud (saves 18 V per bolt vs sharp box!)."""
    x, y, z = loc
    v_top = part.bm.verts.new(Vector((x, y, z + h)))
    v_bot = part.bm.verts.new(Vector((x, y, z - h)))
    ring = [
        part.bm.verts.new(Vector((x + r, y, z))),
        part.bm.verts.new(Vector((x, y + r, z))),
        part.bm.verts.new(Vector((x - r, y, z))),
        part.bm.verts.new(Vector((x, y - r, z))),
    ]
    faces = []
    for k in range(4):
        j = (k + 1) % 4
        faces.append(part.bm.faces.new((ring[k], ring[j], v_top)))
        faces.append(part.bm.faces.new((ring[j], ring[k], v_bot)))
    return part.paint(faces, slot, color)


# Two heavy bolted brass belt bands around the mast (with proud corner bolt studs)
for z in (2.05, 4.55):
    w = mast_width(z) + 0.08
    hull.box(SLOT, (w, w, 0.16), loc=at(0, 0, z), color="brass")
    for s in (-1, 1):
        bolt_stud(hull, SLOT, at(s * (w * 0.5 + 0.01), 0.0, z), r=0.055, h=0.055, color="charcoal")
        bolt_stud(hull, SLOT, at(0.0, s * (w * 0.5 + 0.01), z), r=0.055, h=0.055, color="charcoal")

# Crisp bone "14" stencil on both mast flanks (flush proud of tapered mast wall!)
w_34 = mast_width(3.40) * 0.5
for side in (-1, 1):
    kit.stencil(hull, SLOT, "14", at(side * (w_34 + 0.015), 0, 3.40), (side, 0, 0.04), 1.05, "bone", resolution=1)

# 5. Operator Side Cab / Gearbox + recessed ice-glazed window + "HIRED" + cut Mind command line
closed_loft(hull, [
    chamfer_rect(-0.92, 0.92, 1.16, 0.98, 0.90, 0.08),
    chamfer_rect(-0.92, 0.92, 2.20, 0.98, 0.90, 0.08),
    chamfer_rect(-0.92, 0.92, 2.30, 0.88, 0.82, 0.08),
], SLOT, [PETROL, WEAR], cap_colors=("charcoal", WEAR))
hull.box(SLOT, (1.06, 0.98, 0.07), loc=at(-0.92, 0.92, 2.24), color="charcoal")
hull.box(SLOT, (0.68, 0.06, 0.48), loc=at(-0.92, 1.36, 1.86), color="charcoal")
hull.box(SLOT, (0.58, 0.04, 0.38), loc=at(-0.92, 1.39, 1.86), color="ice")
kit.stencil(hull, SLOT, "HIRED", at(-0.92, 1.38, 1.46), (0, 1, 0), 0.15, "bone", resolution=1)
kit.cut_line(hull, SLOT, [
    at(-1.41, 0.95, 1.85), at(-1.53, 1.06, 1.44), at(-1.59, 1.22, 0.94), at(-1.55, 1.38, 0.62)
], radius=0.075)

# 6. Mast crown block, gusseted rear cantilever arm & hollow-bay bolted rear winch drum
closed_loft(hull, [
    chamfer_rect(0, -0.18, 5.72, 1.30, 1.48, 0.12),
    chamfer_rect(0, -0.18, 6.38, 1.36, 1.54, 0.12),
    chamfer_rect(0, -0.18, 6.46, 1.22, 1.40, 0.12),
], SLOT, [PETROL, WEAR], cap_colors=("charcoal", WEAR))
hull.box(SLOT, (0.86, 0.94, 0.60), loc=at(0, -0.92, 5.55), color=PETROL_DARK)
# Twin triangular diagonal steel brackets supporting the rear drum from the mast
for sx in (-0.34, 0.34):
    hull.beam(SLOT, at(sx, -0.52, 4.65), at(sx, -1.32, 5.38), 0.12, 0.18, color="charcoal")

# Cylindrical winch drum body (closed barrel + open-faced rear core pocket via closed hollow ring!)
lathe_y(hull, 0.0, 5.55, [
    (-0.98, 0.80, "charcoal"),
    (-1.08, 0.96, PETROL_DARK),
    (-1.22, 0.96, PETROL),
    (-1.30, 0.87, PETROL),
    (-2.14, 0.87, PETROL),
    (-2.22, 0.97, PETROL_DARK),
], SLOT, segs=12)
# Hollow rear bezel rim framing GateCraneCore cleanly (y = -2.20 .. -2.42, r_in = 0.74, r_out = 0.94)
hull.ring(SLOT, 0.74, 0.94, 0.22, segs=12, loc=at(0, -2.31, 5.55), rot=(math.pi / 2, 0, 0), color=PETROL_DARK)
# Twin prominent bolted brass drum flange rings + 6 radial bolt studs on rear flange
hull.ring(SLOT, 0.86, 1.00, 0.13, segs=12, loc=at(0, -1.165, 5.55), rot=(math.pi / 2, 0, 0), color="brass")
hull.ring(SLOT, 0.76, 0.98, 0.20, segs=12, loc=at(0, -2.30, 5.55), rot=(math.pi / 2, 0, 0), color="brass")
for k in range(6):
    a = k * math.tau / 6.0 + math.pi / 6.0
    bolt_stud(hull, SLOT, at(0.97 * math.cos(a), -2.30, 5.55 + 0.97 * math.sin(a)), r=0.060, h=0.060, color="charcoal")
hull.cyl(SLOT, 0.73, 0.73, 0.04, segs=10, loc=at(0, -2.23, 5.55), rot=(math.pi / 2, 0, 0), color="charcoal")
bind(0)

# === BONE 1: CRANE JIB (slewing collar, counterweight tail, riveted box-truss boom, top rail, sheave head) ===
hull.cyl(SLOT, 0.60, 0.54, 0.30, segs=12, loc=at(0, 0, 6.53), color="charcoal")
hull.ring(SLOT, 0.50, 0.64, 0.10, segs=12, loc=at(0, 0, 6.46), color="brass")

# Counterweight tail box behind the slewing pivot
closed_loft(hull, [
    chamfer_rect(0, -0.50, 6.34, 0.92, 1.04, 0.10),
    chamfer_rect(0, -0.50, 7.12, 0.92, 1.04, 0.10),
    chamfer_rect(0, -0.50, 7.20, 0.80, 0.92, 0.10),
], SLOT, [PETROL_DARK, WEAR], cap_colors=("charcoal", WEAR))
hull.box(SLOT, (0.96, 0.10, 0.72), loc=at(0, -1.04, 6.76), color="charcoal")
hull.box(SLOT, (0.98, 0.22, 0.12), loc=at(0, -0.60, 6.76), color="brass")

# Tapered box-truss gantry boom: upper & lower heavy chords + recessed dark inner web + Warren diagonal struts!
def jib_w(y):
    t = max(0.0, min(1.0, y / 7.0))
    return 0.74 * (1.0 - 0.38 * t)

def jib_h(y):
    t = max(0.0, min(1.0, y / 7.0))
    return 0.80 * (1.0 - 0.36 * t)

# Recessed dark core web along boom interior
closed_loft(hull, [
    [Vector(at(-0.22, 0.0, 6.46)), Vector(at(0.22, 0.0, 6.46)), Vector(at(0.22, 0.0, 7.06)), Vector(at(-0.22, 0.0, 7.06))],
    [Vector(at(-0.14, 6.96, 6.56)), Vector(at(0.14, 6.96, 6.56)), Vector(at(0.14, 6.96, 6.96)), Vector(at(-0.14, 6.96, 6.96))],
], SLOT, PETROL_DARK)

# Top & bottom flanged steel girder chords along full boom length
for sign_z, col_c in ((1.0, WEAR), (-1.0, PETROL)):
    y0, y1 = 0.0, 7.02
    z0 = 6.76 + sign_z * (jib_h(y0) * 0.5 - 0.08)
    z1 = 6.76 + sign_z * (jib_h(y1) * 0.5 - 0.07)
    w0, w1 = jib_w(y0), jib_w(y1)
    h0, h1 = 0.16, 0.13
    closed_loft(hull, [
        [Vector(at(-w0 * 0.5, y0, z0 - h0 * 0.5)), Vector(at(w0 * 0.5, y0, z0 - h0 * 0.5)),
         Vector(at(w0 * 0.5, y0, z0 + h0 * 0.5)), Vector(at(-w0 * 0.5, y0, z0 + h0 * 0.5))],
        [Vector(at(-w1 * 0.5, y1, z1 - h1 * 0.5)), Vector(at(w1 * 0.5, y1, z1 - h1 * 0.5)),
         Vector(at(w1 * 0.5, y1, z1 + h1 * 0.5)), Vector(at(-w1 * 0.5, y1, z1 + h1 * 0.5))],
    ], SLOT, col_c)

# 4-bay Warren-truss vertical & diagonal struts on both flanks (chunky bold industrial crane truss read!)
bays = [0.25 + k * 1.60 for k in range(5)]
for bi in range(len(bays)):
    yb = bays[bi]
    wb = jib_w(yb) * 0.46
    hb = jib_h(yb) * 0.44
    for sx in (-1, 1):
        hull.rod(SLOT, at(sx * wb, yb, 6.76 - hb), at(sx * wb, yb, 6.76 + hb), 0.062, segs=5, color=PETROL)
        if bi < len(bays) - 1:
            yn = bays[bi + 1]
            wn = jib_w(yn) * 0.46
            hn = jib_h(yn) * 0.44
            za = 6.76 - hb if bi % 2 == 0 else 6.76 + hb
            zb = 6.76 + hn if bi % 2 == 0 else 6.76 - hn
            hull.rod(SLOT, at(sx * wb, yb, za), at(sx * wn, yn, zb), 0.052, segs=5, color="charcoal")

# Top brass trolley rail + twin-cheek forward pulley sheave head
hull.beam(SLOT, at(0, 0.35, 7.20), at(0, 6.60, 7.06), 0.22, 0.08, color="brass")
for sx in (-0.24, 0.24):
    hull.box(SLOT, (0.10, 0.52, 0.72), loc=at(sx, 6.98, 6.52), color="charcoal")
hull.cyl(SLOT, 0.26, 0.26, 0.28, segs=10, loc=at(0, 6.98, 6.46), rot=(0, math.pi / 2, 0), color="brass")
hull.cyl(SLOT, 0.08, 0.08, 0.62, segs=6, loc=at(0, 6.98, 6.46), rot=(0, math.pi / 2, 0), color="charcoal")
bind(1)

# === BONE 2: CRANE HOOK (twin drop cables, riveted amber pulley block, forged curved J-hook) ===
for sx in (-0.08, 0.08):
    hull.rod(SLOT, at(sx, 6.90, 6.32), at(sx, 6.90, 4.02), 0.036, segs=6, color="charcoal")
# Beveled amber pulley hook block + upper recessed charcoal sheave + brass axle
closed_loft(hull, [
    chamfer_rect(0, 6.90, 3.04, 0.48, 0.38, 0.07),
    chamfer_rect(0, 6.90, 3.18, 0.58, 0.44, 0.08),
    chamfer_rect(0, 6.90, 3.88, 0.58, 0.44, 0.08),
    chamfer_rect(0, 6.90, 4.02, 0.46, 0.36, 0.07),
], SLOT, ["charcoal", "amber", "amber"], cap_colors=("charcoal", "charcoal"))
hull.box(SLOT, (0.62, 0.48, 0.12), loc=at(0, 6.90, 3.48), color="charcoal")
hull.cyl(SLOT, 0.28, 0.28, 0.22, segs=10, loc=at(0, 6.90, 3.98), rot=(0, math.pi / 2, 0), color="charcoal")
hull.cyl(SLOT, 0.09, 0.09, 0.54, segs=6, loc=at(0, 6.90, 3.98), rot=(0, math.pi / 2, 0), color="brass")
# Swivel shank & watertight swept forged iron J-hook
hull.cyl(SLOT, 0.11, 0.13, 0.28, segs=8, loc=at(0, 6.90, 2.90), color="charcoal")
swept_tube(hull, [
    at(0, 6.90, 2.78), at(0, 7.02, 2.62), at(0, 7.06, 2.45),
    at(0, 6.97, 2.33), at(0, 6.83, 2.33), at(0, 6.75, 2.45), at(0, 6.79, 2.57),
], 0.072, SLOT, "charcoal", segs=6)
bind(2)

# === BONE 3: CRANE LEAF (heavy banded weathered iron-oxide sluice gate slab + vertical flanges + forged lifting eye) ===
closed_loft(hull, [
    chamfer_rect(0, 6.90, 0.16, 2.42, 0.22, 0.05),
    chamfer_rect(0, 6.90, 2.34, 2.42, 0.22, 0.05),
], SLOT, LEAF_IRON, cap_colors=(WORN, WORN))
for rz in (0.38, 1.25, 2.10):
    hull.box(SLOT, (2.54, 0.34, 0.18), loc=at(0, 6.90, rz), color=WORN)
for sx in (-1.18, 1.18):
    hull.box(SLOT, (0.16, 0.30, 2.22), loc=at(sx, 6.90, 1.25), color=WORN)
# Forged lifting shackle eye engaging the hook
swept_tube(hull, [
    at(-0.15, 6.90, 2.32), at(-0.15, 6.90, 2.48), at(-0.07, 6.90, 2.57),
    at(0.07, 6.90, 2.57), at(0.15, 6.90, 2.48), at(0.15, 6.90, 2.32),
], 0.062, SLOT, WORN, segs=6)
bind(3)

# === BONE 6: BRASS FLYBALL GOVERNOR ===
kit.governor(hull, SLOT, at(0, -0.62, 6.4), height=0.82, scale=1.6)
bind(6)
hull_obj = kit.finish(hull, root)

# === ARMOUR (part_state): SPLIT RIVETED SLATE-STEEL CLAMSHELL DOORS (bones 4 & 5) ===
armour = Part("GateCraneArmour")
armour.bevel = 0.0
bind_plate = kit.weights(armour)
for side, index in [(-1, 4), (1, 5)]:
    outline = [(side * 0.015, 0.71)]
    for k in range(7):
        a = math.pi / 2 - math.pi * k / 6
        outline.append((side * (0.015 + 0.715 * math.cos(a)), 0.715 * math.sin(a)))
    outline.append((side * 0.015, -0.71))
    if side < 0:
        outline.reverse()
    m_main = Matrix.Translation(at(0, -2.40, 5.55)) @ Matrix.Rotation(math.pi / 2, 4, "X")
    armour.prism("part_state", outline, 0.08, matrix=m_main, color=SLATE_MID)
    # Bright proud brushed-slate steel face panel (reads crisp & light inside the brass drum ring like gate_crane_ref.png!)
    inner_out = [(side * 0.065, 0.58)]
    for k in range(6):
        a = math.pi / 2 - math.pi * k / 5
        inner_out.append((side * (0.065 + 0.57 * math.cos(a)), 0.57 * math.sin(a)))
    inner_out.append((side * 0.065, -0.58))
    if side < 0:
        inner_out.reverse()
    m_in = Matrix.Translation(at(0, -2.445, 5.55)) @ Matrix.Rotation(math.pi / 2, 4, "X")
    armour.prism("part_state", inner_out, 0.045, matrix=m_in, color=SLATE)
    # Heavy vertical brass hinge barrel & center charcoal latch bar + brass rivet studs
    armour.cyl("part_state", 0.060, 0.060, 0.98, segs=6, loc=at(side * 0.67, -2.445, 5.55), color="brass")
    armour.box("part_state", (0.08, 0.075, 0.34), loc=at(side * 0.12, -2.478, 5.55), color="charcoal")
    for ang in (-0.65, 0.65):
        bolt_stud(armour, "part_state",
                  at(side * (0.04 + 0.58 * math.cos(ang)), -2.475, 5.55 + 0.58 * math.sin(ang)),
                  r=0.050, h=0.050, color="brass")
    bind_plate(index)
armour_obj = kit.finish(armour, root)

# === CORE (core_state): SCULPTED PRESSURE CORE INSIDE REAR DRUM ===
core = Part("GateCraneCore")
core.subsurf = 0
core.bevel = 0.0
core.uv("core_state", 0.52, u=12, v=8, loc=at(0, -2.22, 5.55), scale=(1, 0.32, 1))
core_obj = core.to_object(origin=at(0, -2.22, 5.55), parent=root)

kit.rig(root, "GateCranePose", bone_rows, (hull_obj, armour_obj))
out = common.args()["out"] or os.path.join(common.MODELS, "rogues", "gate_crane.glb")
kit.export(root, out, (hull_obj, armour_obj, core_obj))
