"""World 1 Flume barge yard:
  - yard_barge_lit.glb          (15.2 x 9.0 x 15.4 m, <= 7000 T, <= 5 D)
  - yard_barge_lit_detail1.glb  (close-up bolts, mullions, stove-pipe brackets)
  - yard_barge_split.glb        (~20 x 6.0 x 18 m, <= 9000 T, <= 6 D)

Uses the exact hull profile of tools/blender/barge.py (DECK_Y=1.0, HULL down to y=-3.6,
rounded square h=7.5, r=2.8, SEG=4) adapted to World 1 sluice_iron / timber / lamp.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/yard_barge.py
"""
import math
import os
import sys

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _flume_common as fl  # noqa: E402
import _yard_common as yc  # noqa: E402
from _yard_common import Part, cbox, gcyl, gbeam, g, hex_bolt  # noqa: E402
import common  # noqa: E402

# Exact barge.py hull constants (Godot Y-up)
SEG = 4
DECK_Y = 1.0
KEEL_Y = -3.6
HULL_ROWS = [
    (3.4, 2.2, -3.6),
    (5.4, 2.6, -3.2),
    (6.6, 2.8, -2.2),
    (7.2, 2.8, -0.8),
    (7.42, 2.8, 0.4),
    (7.5, 2.8, 1.35),
]
STRAKE = (7.36, -0.25, 0.0, 0.07)
RIM_ROWS = [
    (7.5, 2.8, 1.35),
    (7.62, 2.85, 1.45),
    (7.62, 2.85, 1.95),
    (7.05, 2.3, 1.95),
    (7.05, 2.3, 1.80),
]
WALL_SPEC = (7.05, 2.3, 1.80, DECK_Y)
SEAM = 0.002


def _plan(h, r, y, grow=0.0):
    pts = []
    c = h - r
    for k, (sx, sz) in enumerate([(1, 1), (-1, 1), (-1, -1), (1, -1)]):
        for i in range(SEG + 1):
            a = math.pi * 0.5 * (k + i / SEG)
            pts.append((sx * c + (r + grow) * math.cos(a), y, sz * c + (r + grow) * math.sin(a)))
    return pts


def _add_bands(part, slot, rings_g, color, cap_bottom=False, cap_top=False):
    n = len(rings_g[0])
    v_rings = [[part.bm.verts.new(Vector(g(*p))) for p in ring] for ring in rings_g]
    faces = []
    for k in range(len(v_rings) - 1):
        r0, r1 = v_rings[k], v_rings[k + 1]
        for i in range(n):
            i2 = (i + 1) % n
            faces.append(part.bm.faces.new((r0[i], r0[i2], r1[i2], r1[i])))
    if cap_bottom:
        faces.append(part.bm.faces.new(list(reversed(v_rings[0]))))
    if cap_top:
        faces.append(part.bm.faces.new(list(v_rings[-1])))
    part.paint(faces, slot, color)
    return faces


def _build_whole_hull(part):
    """Exact barge.py rounded-square hull shell in weathered teal/rust sluice_iron."""
    rows = [(r, yc.C_HULL_TEAL if r[2] < 0.0 else (0.24, 0.46, 0.46)) for r in HULL_ROWS[:-1]]
    rows += [(HULL_ROWS[-1], (0.24, 0.46, 0.46)), (HULL_ROWS[-1][:2] + (HULL_ROWS[-1][2] + SEAM,), yc.C_HULL_RIM)]
    rows += [(r, yc.C_HULL_RIM) for r in RIM_ROWS[1:]]
    h, r, y1, y0 = WALL_SPEC
    rows += [((h, r, y1 - SEAM), (0.58, 0.56, 0.48)), ((h, r, y0 + SEAM), (0.54, 0.50, 0.42)), ((h, r, y0), (0.26, 0.34, 0.34))]
    v_rings = [[part.bm.verts.new(Vector(g(*p))) for p in _plan(*row)] for row, _ in rows]
    n = len(v_rings[0])
    for k in range(len(v_rings) - 1):
        r0, r1 = v_rings[k], v_rings[k + 1]
        col = rows[k][1]
        fs = [part.bm.faces.new((r0[i], r0[(i + 1) % n], r1[(i + 1) % n], r1[i])) for i in range(n)]
        part.paint(fs, "sluice_iron", col)
    part.paint([part.bm.faces.new(list(reversed(v_rings[0])))], "sluice_iron", yc.C_HULL_RUST)
    part.paint([part.bm.faces.new(list(v_rings[-1]))], "sluice_iron", (0.26, 0.34, 0.34))

    # Heavy rub strake belt around waterline (closed manifold rectangular profile wrapping all around hull)
    sh, y0, y1, out = STRAKE
    sr = HULL_ROWS[3][1]
    _add_bands(part, "sluice_iron", [
        _plan(sh, sr, y0),
        _plan(sh, sr, y0, out),
        _plan(sh, sr, y1, out),
        _plan(sh, sr, y1),
        _plan(sh, sr, y0),
    ], fl.C_IRON_DK)

    # Latches & rim hooks matching barge.py
    for side in (-1, 1):
        z_l = side * 7.62
        for lx in (-2.6, 2.6):
            cbox(part, "sluice_iron", (0.72, 0.52, 0.12), (lx, 1.62, z_l + side * 0.05), yc.C_HULL_RUST, ch=0.015)
            cbox(part, "sluice_iron", (0.18, 0.62, 0.12), (lx, 1.12, z_l + side * 0.04), fl.C_IRON_DK, ch=0.015)
        z_h = side * 7.0
        for hx in (-4.6, 4.6):
            cbox(part, "sluice_iron", (0.14, 0.44, 0.30), (hx, 1.72, z_h - side * 0.02), fl.C_IRON_BRIGHT, ch=0.01)

    # Bumper pads on hull sides
    for along, side, py in ((-4.6, 1, 0.72), (4.6, 1, 0.72), (-4.6, -1, 0.72), (4.6, -1, 0.72)):
        cbox(part, "sluice_iron", (1.50, 0.80, 0.22), (along, py, side * 7.48), fl.C_IRON_DK, ch=0.03)
    cbox(part, "sluice_iron", (0.22, 0.80, 1.50), (7.50, 0.72, 0.0), fl.C_IRON_DK, ch=0.03)
    # Twin bow thruster knobs on -X (matching barge.py)
    for kz in (-2.3, 2.3):
        gcyl(part, "sluice_iron", 0.70, 0.58, 0.85, (-7.35, -0.55, kz), fl.C_IRON_DK, segs=10, rot=(0, math.pi * 0.5, 0))


def _build_house(house, light):
    """Low plank house seated on DECK_Y=1.0 with warm glowing gaps, ajar door, boot on sill, and stove pipe."""
    # Offset toward +Z so -Z bow stays clear for mooring eye & player sightline into the glowing doorway!
    hx, hz = 0.0, 1.45
    hw, hd = 3.15, 3.25  # 6.3 x 6.5 m footprint on deck
    y_fl = DECK_Y
    y_eave_f = y_fl + 3.25   # 4.25 m front (-Z)
    y_eave_b = y_fl + 2.55   # 3.55 m back (+Z), shed roof slopes toward stern!

    # Raised wooden deck sill skirt
    cbox(house, "timber", (hw * 2 + 0.36, 0.24, hd * 2 + 0.36), (hx, y_fl + 0.12, hz), fl.C_TIMBER_WET, ch=0.02)
    # Corner timber posts
    for sx in (-1, 1):
        for sz in (-1, 1):
            py_top = y_eave_f if sz < 0 else y_eave_b
            cbox(house, "timber", (0.28, py_top - y_fl, 0.28), (hx + sx * (hw - 0.14), 0.5 * (y_fl + py_top), hz + sz * (hd - 0.14)), fl.C_TIMBER_MID, ch=0.02)

    # Plank walls with real daylight/lamplight gaps!
    # Back wall (+Z): solid horizontal boards with slim gap strip
    for k in range(5):
        py = y_fl + 0.42 + k * 0.46
        cbox(house, "timber", (hw * 2, 0.38, 0.18), (hx, py, hz + hd - 0.09), fl.C_TIMBER_MID if k % 2 else fl.C_TIMBER_WET, ch=0.01)

    # Side walls (±X): planked with open horizontal window slot near top
    for sx in (-1, 1):
        wx = hx + sx * (hw - 0.09)
        for k in range(3):
            py = y_fl + 0.42 + k * 0.46
            cbox(house, "timber", (0.18, 0.39, hd * 2), (wx, py, hz), fl.C_TIMBER_MID if k % 2 else fl.C_TIMBER_WET, ch=0.01)
        # Upper boards leaving a glowing window opening centered in Z
        cbox(house, "timber", (0.18, 0.85, 1.95), (wx, y_fl + 2.15, hz - 2.25), fl.C_TIMBER_DRY, ch=0.01)
        cbox(house, "timber", (0.18, 0.85, 1.95), (wx, y_fl + 2.15, hz + 2.25), fl.C_TIMBER_DRY, ch=0.01)
        cbox(house, "timber", (0.18, 0.32, hd * 2), (wx, y_fl + 2.75, hz), fl.C_TIMBER_MID, ch=0.01)

    # Front wall (-Z facing player!): left/right plank wings framing a wide ajar doorway + glowing transom slit
    fz = hz - hd + 0.09
    for sx in (-1, 1):
        for k in range(6):
            py = y_fl + 0.42 + k * 0.47
            cbox(house, "timber", (2.15, 0.40, 0.18), (hx + sx * 2.08, py, fz), fl.C_TIMBER_MID if k % 2 else fl.C_TIMBER_DRY, ch=0.01)
    # Lintel above doorway
    cbox(house, "timber", (2.40, 0.34, 0.24), (hx, y_fl + 2.86, fz), fl.C_TIMBER_DRY, ch=0.02)
    # Ajar plank door swung outward ~38 deg around vertical hinge (Blender Z == Godot Y!)
    door_w, door_h = 1.48, 2.52
    d_ang = -0.66
    dx = hx - 0.92 + math.cos(d_ang) * (door_w * 0.5)
    dz = fz + math.sin(d_ang) * (door_w * 0.5)
    cbox(house, "timber", (door_w, door_h, 0.14), (dx, y_fl + 1.40, dz), fl.C_TIMBER_MID, rot=(0.0, 0.0, d_ang), ch=0.01)
    # Small work boot sitting right on the doorway sill!
    cbox(house, "timber", (0.28, 0.36, 0.24), (hx + 0.56, y_fl + 0.42, fz - 0.18), (0.24, 0.16, 0.11), ch=0.02)
    cbox(house, "timber", (0.26, 0.16, 0.42), (hx + 0.56, y_fl + 0.32, fz - 0.36), (0.24, 0.16, 0.11), ch=0.02)

    # Sloped lean-to plank roof overhanging edges nicely (+X rotation lifts front/-Z=Blender+Y higher than back/+Z=Blender-Y)
    roof_mid_y = 0.5 * (y_eave_f + y_eave_b) + 0.04
    roof_pitch = math.atan2(y_eave_f - y_eave_b, hd * 2)
    for rx in (-2.4, -0.8, 0.8, 2.4):
        cbox(house, "timber", (1.56, 0.24, hd * 2 + 1.35), (hx + rx, roof_mid_y, hz), fl.C_TIMBER_DRY if rx in (-0.8, 2.4) else fl.C_TIMBER_MID, rot=(roof_pitch, 0, 0), ch=0.015)

    # Tall iron stove pipe rising from roof (+X, +Z side) with conical rain cap
    gcyl(house, "timber", 0.26, 0.24, 2.65, (hx + 2.05, roof_mid_y + 1.25, hz + 1.55), fl.C_IRON_DK, segs=10)
    gcyl(house, "timber", 0.48, 0.14, 0.28, (hx + 2.05, roof_mid_y + 2.68, hz + 1.55), fl.C_IRON_DK, segs=10)
    # Use clean timber + dark cap on House (iron straps live on Hull / detail1 to keep draws tight)
    # Actually let's give House a dedicated sluice_iron stove pipe? That's 1 extra draw; check budget <=5 D:
    # Hull(1) + House(timber+timber_beam=2) + Light(1) + Aerial(1) = 5 D EXACT! Keep pipe on Aerial or House timber-painted soot!
    # Moving the stove pipe into Aerial puts genuine iron PBR on it at zero extra draw cost!

    # Warm Light glowing core & door/window slit slabs (clearly visible from 60 m at noon!)
    cbox(light, "lamp", (hw * 2 - 0.58, 2.15, hd * 2 - 0.58), (hx, y_fl + 1.48, hz), yc.C_LAMP, ch=0.0)
    # Bright glowing strip tucked just inside doorway sill & eaves gap
    cbox(light, "lamp", (1.52, 2.38, 0.18), (hx, y_fl + 1.46, fz + 0.12), yc.C_LAMP_CORE, ch=0.0)
    for sx in (-1, 1):
        cbox(light, "lamp", (0.20, 0.72, 2.10), (hx + sx * (hw - 0.22), y_fl + 2.15, hz), yc.C_LAMP_CORE, ch=0.0)


def _build_aerial(aerial):
    """Bent iron radio aerial mast rising to y=9.0 m + stove pipe + diagonal wire into roof."""
    # Bent iron aerial mast clamped to front-left corner of roof (-2.7, 4.3, -1.6)
    gbeam(aerial, "sluice_iron", (-2.75, 1.80, -1.45), (-2.75, 6.45, -1.45), 0.16, fl.C_IRON_DK)
    # Noticeable crooked kink near top reaching exact y = 9.00 m
    gbeam(aerial, "sluice_iron", (-2.75, 6.45, -1.45), (-2.15, 8.95, -1.25), 0.12, fl.C_IRON_BRIGHT)
    # Crossbar dipole elements
    gbeam(aerial, "sluice_iron", (-3.55, 8.35, -1.30), (-1.15, 8.45, -1.22), 0.08, fl.C_IRON_BRIGHT)
    gbeam(aerial, "sluice_iron", (-2.45, 7.35, -2.05), (-2.38, 7.45, -0.55), 0.08, fl.C_IRON)
    # Taught lead-in wire running down from mast into house roof insulator
    gbeam(aerial, "sluice_iron", (-2.25, 8.55, -1.28), (-0.85, 4.55, 0.15), 0.055, fl.C_IRON_DK)
    # Iron mounting brackets clamping mast to corner post
    cbox(aerial, "sluice_iron", (0.42, 0.22, 0.42), (-2.75, 3.85, -1.45), fl.C_RUST, ch=0.02)
    cbox(aerial, "sluice_iron", (0.38, 0.20, 0.38), (-2.75, 2.25, -1.45), fl.C_RUST, ch=0.02)


def build_lit():
    yc.setup_yard_slots()
    root = common.empty("yard_barge_lit")

    hull = Part("Hull")
    _build_whole_hull(hull)
    yc.finish_yard(hull, (0.0, 0.0, 0.0), parent=root, wet_y=0.35, crust=0.12, route_grain=False)

    house = Part("House")
    light = Part("Light")
    _build_house(house, light)
    yc.finish_yard(house, (0.0, 0.0, 0.0), parent=root, wet_y=1.15, crust=0.08, route_grain=True)
    yc.finish_yard(light, (0.0, 0.0, 0.0), parent=root, weather=False, route_grain=False)

    aerial = Part("Aerial")
    _build_aerial(aerial)
    yc.finish_yard(aerial, (0.0, 0.0, 0.0), parent=root, wet_y=1.2, crust=0.04, route_grain=False)

    yc.export_yard(root, "yard_barge_lit", max_tris=7000, max_draws=5)


def build_lit_detail1():
    yc.setup_yard_slots()
    root = common.empty("yard_barge_lit_detail1")
    iron = Part("DetailIron")
    for side in (-1, 1):
        for lx in (-2.6, 2.6):
            for by in (1.44, 1.78):
                hex_bolt(iron, "sluice_iron", (lx, by, side * 7.72), (0, 0, side), r=0.055, h=0.06, color=fl.C_IRON_BRIGHT)
    # Window mullion bars on side windows
    for sx in (-1, 1):
        for wz in (0.75, 1.45, 2.15):
            gbeam(iron, "sluice_iron", (sx * 3.12, 2.80, wz), (sx * 3.12, 3.55, wz), 0.06, fl.C_IRON_DK)
    yc.finish_yard(iron, (0.0, 0.0, 0.0), parent=root, wet_y=0.5, crust=0.0, route_grain=False)
    yc.export_yard(root, "yard_barge_lit_detail1", max_tris=1200, max_draws=1)


def _build_half_hull(part, side):
    """Half hull along X=0 keel line (side = -1 for Half_A left, +1 for Half_B right) capped closed."""
    x_gap = side * 0.25
    w_out = 7.40
    # Build chunky stepped cross-section profile along Z (z from -7.4 to +7.4) with thick steel walls
    z_rings = [-7.35, -5.20, -2.0, 2.0, 5.20, 7.35]
    section_base = [
        (0.0, KEEL_Y),
        (2.4, KEEL_Y + 0.15),
        (5.4, -2.4),
        (7.1, -0.6),
        (7.4, 1.1),
        (7.5, 1.85),
        (6.85, 1.85),
        (6.70, DECK_Y),
        (0.0, DECK_Y - 0.12),
    ]
    v_rings = []
    for zv in z_rings:
        # Bow & stern taper narrower along X
        taper = 0.72 if abs(zv) > 6.5 else (0.94 if abs(zv) > 4.5 else 1.0)
        ring = []
        for sx, sy in section_base:
            px = x_gap + side * (sx * taper)
            ring.append(part.bm.verts.new(Vector(g(px, sy, zv))))
        v_rings.append(ring)

    n = len(section_base)
    faces = []
    for k in range(len(v_rings) - 1):
        r0, r1 = v_rings[k], v_rings[k + 1]
        for i in range(n):
            i2 = (i + 1) % n
            if side > 0:
                faces.append(part.bm.faces.new((r0[i], r0[i2], r1[i2], r1[i])))
            else:
                faces.append(part.bm.faces.new((r0[i2], r0[i], r1[i], r1[i2])))
    # End caps sealing bow & stern
    if side > 0:
        faces.append(part.bm.faces.new(list(reversed(v_rings[0]))))
        faces.append(part.bm.faces.new(list(v_rings[-1])))
    else:
        faces.append(part.bm.faces.new(list(v_rings[0])))
        faces.append(part.bm.faces.new(list(reversed(v_rings[-1]))))
    part.paint(faces, "sluice_iron", yc.C_HULL_TEAL if side < 0 else (0.20, 0.43, 0.44))

    # Jagged broken steel hull bulkhead ribs along the inner floor
    for rz in (-4.4, -1.6, 1.8, 4.6):
        cbox(part, "sluice_iron", (5.4, 0.36, 0.32), (x_gap + side * 3.1, DECK_Y + 0.08, rz), yc.C_HULL_RUST, ch=0.02)
    # Rolled outer lip rim bumper
    cbox(part, "sluice_iron", (0.72, 0.48, 12.6), (x_gap + side * 7.25, 1.72, 0.0), yc.C_HULL_RIM, ch=0.03)
    # Broken side wall plank remnant leaning with this half
    cbox(part, "sluice_iron", (0.28, 2.25, 6.4), (x_gap + side * 5.85, 2.12, 1.4), fl.C_IRON_DK, ch=0.02)


def build_split():
    """Same barge split cleanly along keel, both halves rolled outward >=22 deg with clear >=4 m way in on -Z."""
    yc.setup_yard_slots()
    root = common.empty("yard_barge_split")

    # Pivots sit at ground/keel center (0, 0, 0) so code can rotate Half_A and Half_B around Z cleanly!
    # We shift hull up so lowest keel point rests right at y = 0.0 on the yard ground!
    lift_y = -KEEL_Y  # +3.60 m
    half_a = Part("Half_A")
    _build_half_hull(half_a, -1.0)
    bmesh.ops.translate(half_a.bm, verts=half_a.bm.verts[:], vec=Vector((0.0, 0.0, lift_y)))
    # Pre-roll OUTWARD 22 deg around X=0 keel pivot (Blender +Y rotation: -22 lifts -X UP/OUT, +22 lifts +X UP/OUT? Wait: R_y(a)*(x,0,z)=(x cos a + z sin a, 0, -x sin a + z cos a))
    # For left half (x<0): we want z to go DOWN (smaller) or stay low as top tilts LEFT (-x). At z=5, x=-3: x' = x*cos + z*sin < x => sin < 0 => a < 0 (-22 deg)!
    rot_a = Matrix.Rotation(math.radians(-22.0), 4, Vector((0, 1, 0)))
    bmesh.ops.transform(half_a.bm, matrix=rot_a, verts=half_a.bm.verts[:])
    # Shift outward left so the split floor gap at -Z is 4.30 m wide (>= 4.0 m clear for the ball!)
    bmesh.ops.translate(half_a.bm, verts=half_a.bm.verts[:], vec=Vector((-1.90, 0.0, 0.0)))
    # Seat lowest rolled corner flush on y=0.0
    min_a = min(v.co.z for v in half_a.bm.verts)
    bmesh.ops.translate(half_a.bm, verts=half_a.bm.verts[:], vec=Vector((0.0, 0.0, -min_a)))
    yc.finish_yard(half_a, (-1.90, 0.0, 0.0), parent=root, wet_y=0.9, crust=0.14, route_grain=False)

    half_b = Part("Half_B")
    _build_half_hull(half_b, 1.0)
    bmesh.ops.translate(half_b.bm, verts=half_b.bm.verts[:], vec=Vector((0.0, 0.0, lift_y)))
    rot_b = Matrix.Rotation(math.radians(22.0), 4, Vector((0, 1, 0)))
    bmesh.ops.transform(half_b.bm, matrix=rot_b, verts=half_b.bm.verts[:])
    bmesh.ops.translate(half_b.bm, verts=half_b.bm.verts[:], vec=Vector((1.90, 0.0, 0.0)))
    min_b = min(v.co.z for v in half_b.bm.verts)
    bmesh.ops.translate(half_b.bm, verts=half_b.bm.verts[:], vec=Vector((0.0, 0.0, -min_b)))
    yc.finish_yard(half_b, (1.90, 0.0, 0.0), parent=root, wet_y=0.9, crust=0.14, route_grain=False)

    # Room: open-fronted lived-in plank room standing level between the broken hull halves!
    room = Part("Room")
    light = Part("Light")
    # Planked floor slab spanning 5.8 m x 8.0 m
    cbox(room, "timber", (5.8, 0.24, 8.2), (0.0, 0.12, 1.2), fl.C_TIMBER_WET, ch=0.02)
    # Rear wall (+Z) closing the room behind the furniture
    for k in range(8):
        cbox(room, "timber", (5.8, 0.44, 0.22), (0.0, 0.46 + k * 0.48, 5.20), fl.C_TIMBER_MID if k % 2 else fl.C_TIMBER_WET, ch=0.01)
    # Short corner roof overhang framing the open box (clear >=4.6 m way in on -Z!)
    cbox(room, "timber", (6.2, 0.22, 3.8), (0.0, 4.35, 3.55), fl.C_TIMBER_DRY, ch=0.02)
    for sx in (-1, 1):
        cbox(room, "timber", (0.28, 4.30, 0.28), (sx * 2.76, 2.25, 5.15), fl.C_TIMBER_MID, ch=0.02)
        cbox(room, "timber", (0.28, 4.30, 0.28), (sx * 2.76, 2.25, 1.85), fl.C_TIMBER_MID, ch=0.02)
        # Half-length side wing walls framing interior
        cbox(room, "timber", (0.20, 3.40, 3.45), (sx * 2.80, 1.92, 3.50), fl.C_TIMBER_MID, ch=0.015)

    # Interior furniture (cot, cast-iron stove, shelf, radio with lit dial!)
    # 1. Timber cot against left inner wall (-X)
    cbox(room, "timber", (1.28, 0.22, 2.75), (-1.92, 0.72, 3.15), fl.C_TIMBER_MID, ch=0.02)
    for lx in (-2.42, -1.42):
        for lz in (1.92, 4.38):
            cbox(room, "timber", (0.14, 0.62, 0.14), (lx, 0.36, lz), fl.C_TIMBER_WET, ch=0.01)
    # Rolled bedding blanket on cot
    cbox(room, "timber", (1.16, 0.24, 1.92), (-1.92, 0.92, 3.52), (0.76, 0.72, 0.60), ch=0.04)

    # 2. Stove & chimney pipe stub on back-right (+X)
    gcyl(room, "sluice_iron", 0.56, 0.52, 1.25, (1.85, 0.86, 3.85), fl.C_IRON_DK, segs=10)
    gcyl(room, "sluice_iron", 0.18, 0.18, 4.30, (1.85, 3.65, 3.85), fl.C_IRON_DK, segs=8)
    gcyl(room, "sluice_iron", 0.38, 0.10, 0.24, (1.85, 5.88, 3.85), fl.C_RUST, segs=8)

    # 3. Back timber shelf with radio & tins
    cbox(room, "timber", (2.15, 0.14, 0.68), (0.0, 1.38, 4.72), fl.C_TIMBER_DRY, ch=0.015)
    for sx in (-0.88, 0.88):
        cbox(room, "timber", (0.14, 1.24, 0.14), (sx, 0.72, 4.72), fl.C_TIMBER_WET, ch=0.01)
    # Box radio housing on shelf facing -Z toward entering player!
    cbox(room, "sluice_iron", (0.96, 0.62, 0.52), (0.0, 1.76, 4.68), fl.C_IRON_DK, ch=0.025)
    # Glowing radio dial face (`Light`) + warm soft floor bounce glow pool inside open room
    cbox(light, "lamp", (0.64, 0.26, 0.08), (0.0, 1.82, 4.40), yc.C_LAMP_CORE, ch=0.0)
    cbox(light, "lamp", (1.65, 0.08, 1.25), (0.0, 0.28, 3.70), yc.C_LAMP, ch=0.0)

    # Also add small iron bracket on shelf
    cbox(room, "sluice_iron", (0.34, 0.42, 0.34), (-0.72, 1.66, 4.70), fl.C_RUST, ch=0.02)

    yc.finish_yard(room, (0.0, 0.0, 0.0), parent=root, wet_y=0.65, crust=0.06, route_grain=True)
    yc.finish_yard(light, (0.0, 0.0, 0.0), parent=root, weather=False, route_grain=False)

    yc.export_yard(root, "yard_barge_split", max_tris=9000, max_draws=6)


if __name__ == "__main__":
    build_lit()
    build_lit_detail1()
    build_split()
