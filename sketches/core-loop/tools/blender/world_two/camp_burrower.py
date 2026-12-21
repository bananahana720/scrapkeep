"""World 2 Enemy Camp #1: burrower — Spoil Auger (5.6 x 6.8 x 7.4 m).

Wound loose rock up out of the cut; now winds burrowers down.
Silhouette: massive steel helical screw lying in a tilted open steel trough,
low front end (+Z) buried in a heap of loose quarry rock, high back end (-Z)
on a heavy square-timber A-frame trestle topped by a small gabled engine house.

Nodes (camp_burrower.glb):
  Base (2 draws: rock + timber)
  Part_1..Part_5 (1 draw each, steel, pivot at own CoM)
  Door (steel discharge flap at low end, pivot at top hinge (0.0, 2.02, 2.75), axis Godot +X)
  Spin (steel helical screw, pivot at mid-axle (0.0, 2.75, 0.05), axis Godot (0.0, 0.5473, -0.8369))
  Lamp (caged amber work beacon + front status dome)
  Empties: Mouth (0.0, 0.2, 4.1), Smoke (0.65, 6.76, -2.55)

Remains (camp_burrower_remains.glb, <= 2000 tris, 2 draws: steel + timber):
  Trough lies on the ground as a plain 3.4 m wide slope (y=0.0 at z=+3.5 to y=1.5 at z=-3.1).
  Snapped screw lies beside it (+X side), never on the slope.
  Empties: RampLow (0.0, 0.0, 3.5), RampHigh (0.0, 1.5, -3.1).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_two/camp_burrower.py
"""
import math
import os
import sys

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _camp_w2_common as w2  # noqa: E402
from _camp_w2_common import Part, cbox, gbox, gcyl, gbeam, ring_g, rod_g, g  # noqa: E402
import common  # noqa: E402

# Screw axle in Godot coords: low end (+Z front) to high end (-Z back)
A_LO = Vector((0.0, 1.05, 2.55))
A_HI = Vector((0.0, 4.45, -2.55))
A_MID = (A_LO + A_HI) * 0.5
A_DIR = (A_HI - A_LO).normalized()
A_LEN = (A_HI - A_LO).length  # ~6.129 m
# Tilt angle around Blender X so local Blender +Z (Godot +Y) aligns with A_DIR:
# R_x(ang) * (0,0,1) = (0, -sin(ang), cos(ang)) -> Godot (0, cos(ang), sin(ang))
# Here A_DIR.z < 0, so ang is negative!
TILT_X = math.atan2(A_DIR.z, A_DIR.y)  # ~ -56.31 deg from +Y (33.69 deg above horizontal)


def _axis_pt(s, right=0.0, up_perp=0.0):
    """Point along the tilted screw axis at offset s from A_MID, in Godot coords."""
    perp_u = Vector((1.0, 0.0, 0.0))
    perp_n = A_DIR.cross(perp_u).normalized()
    if perp_n.y < 0.0:
        perp_n = -perp_n
    p = A_MID + A_DIR * s + perp_u * right + perp_n * up_perp
    return (p.x, p.y, p.z)


def _add_helical_screw(part, slot, center_g, dir_g, length=5.65, r_shaft=0.28, r_out=1.02, turns=4.5, steps=76, thick=0.095, color=w2.C_IRON):
    """Closed manifold helical auger flighting around a solid central steel shaft."""
    c_b = Vector(g(*center_g))
    d_b = Vector((dir_g[0], -dir_g[2], dir_g[1])).normalized()
    u_b = Vector((1.0, 0.0, 0.0))
    v_b = d_b.cross(u_b).normalized()

    # Central solid shaft
    p_a = c_b - d_b * (length * 0.52)
    p_b = c_b + d_b * (length * 0.54)
    part.rod(slot, p_a, p_b, r_shaft, segs=12, color=w2.C_IRON_DK)

    # Helical blade ribbon with real thickness (4 vertices per cross-section step)
    ht = thick * 0.5
    rings = []
    half_len = length * 0.45
    for i in range(steps + 1):
        t = i / float(steps)
        s = -half_len + t * (2.0 * half_len)
        ang = t * turns * math.tau
        rad = u_b * math.cos(ang) + v_b * math.sin(ang)
        # Taper ends slightly so the lead flight looks forged, not clipped
        r_hi = r_out
        if t < 0.06:
            r_hi = r_shaft + (r_out - r_shaft) * (0.45 + 0.55 * (t / 0.06))
        elif t > 0.94:
            r_hi = r_shaft + (r_out - r_shaft) * (0.45 + 0.55 * ((1.0 - t) / 0.06))
        base = c_b + d_b * s
        in_lo = base + rad * (r_shaft * 0.90) - d_b * ht
        out_lo = base + rad * r_hi - d_b * ht
        out_hi = base + rad * r_hi + d_b * ht
        in_hi = base + rad * (r_shaft * 0.90) + d_b * ht
        rings.append([part.bm.verts.new(pt) for pt in (in_lo, out_lo, out_hi, in_hi)])

    faces = []
    for i in range(steps):
        ra, rb = rings[i], rings[i + 1]
        col = w2.C_IRON_LT if i % 4 == 0 else color
        # Outer rim edge worn brighter steel!
        f_bot = part.bm.faces.new((ra[0], rb[0], rb[1], ra[1]))
        f_rim = part.bm.faces.new((ra[1], rb[1], rb[2], ra[2]))
        f_top = part.bm.faces.new((ra[2], rb[2], rb[3], ra[3]))
        f_in = part.bm.faces.new((ra[3], rb[3], rb[0], ra[0]))
        part.paint([f_bot, f_top, f_in], slot, col)
        part.paint([f_rim], slot, w2.C_IRON_LT)
        faces.extend([f_bot, f_rim, f_top, f_in])
    # Cap both ends of helix so it is 100% closed manifold
    f_start = part.bm.faces.new((rings[0][3], rings[0][2], rings[0][1], rings[0][0]))
    f_end = part.bm.faces.new((rings[-1][0], rings[-1][1], rings[-1][2], rings[-1][3]))
    part.paint([f_start, f_end], slot, w2.C_RUST)
    return faces


def _add_trough_u(part, slot, center_g, tilt_x, length=5.6, inner_w=2.30, side_h=1.22, wall=0.14, color=w2.C_IRON_DK):
    """Closed manifold thick U-channel trough aligned along tilted auger axle, opening UP & FRONT."""
    hw = inner_w * 0.5
    ow = hw + wall
    # With rot=(TILT_X, 0, 0) where TILT_X < 0, local -Y maps to Godot (+0.832 up, +0.555 front),
    # so define the U opening along local -Y (negated y, reversed winding so normals stay outward).
    outline = [
        (-ow, 0.58 + wall),
        (ow, 0.58 + wall),
        (ow, -(side_h - 0.58)),
        (ow + 0.16, -(side_h - 0.58)),
        (ow + 0.16, -(side_h - 0.42)),
        (hw, -(side_h - 0.42)),
        (hw, 0.58),
        (-hw, 0.58),
        (-hw, -(side_h - 0.42)),
        (-ow - 0.16, -(side_h - 0.42)),
        (-ow - 0.16, -(side_h - 0.58)),
        (-ow, -(side_h - 0.58)),
    ]
    outline.reverse()
    m = common.mtx(g(*center_g), (tilt_x, 0.0, 0.0))
    return part.prism(slot, outline, length, matrix=m, color=color)


def build_whole():
    w2.setup_w2_slots()
    root = common.empty("CampBurrower")

    # ------------------------------------------------------------------ Base (rock + timber = 2 draws)
    base = Part("Base")

    # Front heap of loose rock around the low intake end (+Z)
    boulders = [
        ((-1.85, 0.48, 2.75), 0.92, 0.68, 0.85, 11, w2.C_ROCK),
        ((1.88, 0.52, 2.68), 0.90, 0.72, 0.88, 12, w2.C_ROCK_DK),
        ((-2.05, 0.34, 1.85), 0.72, 0.52, 0.68, 13, w2.C_ROCK_ORE),
        ((2.02, 0.36, 1.92), 0.75, 0.54, 0.70, 14, w2.C_ROCK),
        ((-1.25, 0.32, 3.22), 0.78, 0.48, 0.62, 15, w2.C_ROCK_DK),
        ((1.28, 0.30, 3.20), 0.76, 0.46, 0.60, 16, w2.C_ROCK),
        ((-0.65, 0.18, 3.35), 0.58, 0.28, 0.44, 17, w2.C_ROCK_ORE),
        ((0.68, 0.18, 3.35), 0.56, 0.26, 0.44, 18, w2.C_ROCK_DK),
        ((0.0, 0.14, 2.95), 0.85, 0.22, 0.65, 19, w2.C_ROCK_DK),
        ((-1.65, 0.85, 2.25), 0.55, 0.45, 0.52, 20, w2.C_ROCK),
        ((1.62, 0.88, 2.28), 0.58, 0.46, 0.54, 21, w2.C_ROCK_ORE),
        ((0.0, 0.24, 1.55), 1.35, 0.34, 0.75, 22, w2.C_ROCK_DK),
    ]
    for pos, rx, ry, rz, sd, col in boulders:
        w2.rock_chunk(base, "rock", pos, rx, ry, rz, seed=sd, color=col)

    # Heavy square-timber mudsills running front-to-back on both sides
    for sx in (-1.0, 1.0):
        cbox(base, "timber", (0.42, 0.32, 6.20), (sx * 1.82, 0.16, -0.45), w2.C_TIMBER_DK, ch=0.03)
        # Rear A-frame trestle posts (seated solidly on mudsills, reaching platform at y = 4.60)
        gbeam(base, "timber", (sx * 1.85, 0.28, -3.28), (sx * 1.52, 4.62, -2.95), 0.34, w2.C_TIMBER)
        gbeam(base, "timber", (sx * 1.85, 0.28, -1.25), (sx * 1.52, 4.62, -1.60), 0.34, w2.C_TIMBER)
        # Mid-height horizontal side girt
        gbeam(base, "timber", (sx * 1.72, 2.25, -3.12), (sx * 1.72, 2.25, -1.42), 0.24, w2.C_TIMBER_DK)
        # Diagonal side X-brace
        gbeam(base, "timber", (sx * 1.75, 0.42, -3.18), (sx * 1.58, 4.45, -1.66), 0.18, w2.C_TIMBER_LT)
        gbeam(base, "timber", (sx * 1.75, 0.42, -1.36), (sx * 1.58, 4.45, -2.88), 0.18, w2.C_TIMBER_DK)
        # Forward knee prop supporting the mid trough belly!
        gbeam(base, "timber", (sx * 1.78, 0.28, 0.35), (sx * 1.48, 2.55, -0.45), 0.28, w2.C_TIMBER)
        # Timber wedge under forward knee prop seat
        w2.wedge(base, "timber", (0.34, 0.22, 0.42), (sx * 1.52, 2.40, -0.35), rot=(0.0, 0.0, 0.0), color=w2.C_TIMBER_DK)
        # Low front cribbing timber pad seated into the rock heap
        cbox(base, "timber", (0.58, 0.36, 1.35), (sx * 1.32, 0.34, 1.95), w2.C_TIMBER_DK, ch=0.025)

    # Transverse cross-beams & X-bracing on trestle
    for y_lev, z_back, z_front in ((1.85, -3.16, -1.38), (3.35, -3.05, -1.48)):
        gbeam(base, "timber", (-1.70, y_lev, z_back), (1.70, y_lev, z_back), 0.26, w2.C_TIMBER_DK)
        gbeam(base, "timber", (-1.70, y_lev, z_front), (1.70, y_lev, z_front), 0.26, w2.C_TIMBER_DK)
    gbeam(base, "timber", (-1.66, 0.45, -3.16), (1.66, 3.28, -3.04), 0.18, w2.C_TIMBER_LT)
    gbeam(base, "timber", (1.66, 0.45, -3.16), (-1.66, 3.28, -3.04), 0.18, w2.C_TIMBER_DK)
    # Trough cradle saddle beam under mid-trough
    cbox(base, "timber", (3.25, 0.34, 0.44), (0.0, 2.22, -0.38), w2.C_TIMBER_DK, ch=0.025)

    # Upper engine-house timber deck platform (y = 4.60..4.88, spanning x=-2.1..+2.1, z=-3.5..-1.25)
    cbox(base, "timber", (4.10, 0.28, 2.28), (0.0, 4.72, -2.35), w2.C_TIMBER, ch=0.03)
    for sx in (-1.0, 1.0):
        # Corner wedges sitting under deck joists
        w2.wedge(base, "timber", (0.36, 0.26, 0.50), (sx * 1.52, 4.48, -2.92), color=w2.C_TIMBER_DK)
        w2.wedge(base, "timber", (0.36, 0.26, 0.50), (sx * 1.52, 4.48, -1.62), color=w2.C_TIMBER_DK)

    w2.finish_pivot(base, (0.0, 0.0, 0.0), parent=root, verdigris_y=2.2)

    # ------------------------------------------------------------------ Part_1: Tilted open steel trough (steel)
    p1 = Part("Part_1")
    _add_trough_u(p1, "steel", (A_MID.x, A_MID.y, A_MID.z), TILT_X, length=5.65, inner_w=2.34, side_h=0.86, wall=0.14, color=w2.C_IRON_DK)
    # Outer stiffening U-ribs bolted along the trough (bolts deeply seated into rib plate!)
    for s in (-2.05, -0.95, 0.15, 1.25, 2.25):
        for sx in (-1.0, 1.0):
            p_side = _axis_pt(s, sx * 1.32, -0.08)
            cbox(p1, "steel", (0.14, 0.96, 0.22), p_side, w2.C_RUST, ch=0.02, rot=(TILT_X, 0.0, 0.0))
            w2.hex_bolt(p1, "steel", _axis_pt(s, sx * 1.34, 0.18), (sx, 0.0, 0.0), r=0.048, h=0.085)
            w2.hex_bolt(p1, "steel", _axis_pt(s, sx * 1.34, -0.32), (sx, 0.0, 0.0), r=0.048, h=0.085)
        cbox(p1, "steel", (2.72, 0.18, 0.24), _axis_pt(s, 0.0, -0.78), w2.C_IRON, ch=0.02, rot=(TILT_X, 0.0, 0.0))
    # Rear steel bulkhead plate sealing UPPER (+s) end of trough behind bearing
    cbox(p1, "steel", (2.68, 1.35, 0.20), _axis_pt(2.82, 0.0, 0.0), w2.C_IRON_DK, ch=0.03, rot=(TILT_X, 0.0, 0.0))
    # Upper bearing pillow-block journal housing (where Spin shaft enters at high end +s)
    gcyl(p1, "steel", 0.44, 0.44, 0.36, _axis_pt(2.62, 0.0, 0.0), w2.C_RUST_DK, segs=12, rot=(TILT_X, 0.0, 0.0))
    w2.finish_part_com(p1, parent=root, verdigris_y=2.8)

    # ------------------------------------------------------------------ Part_2: Small engine house + stack on top (steel)
    p2 = Part("Part_2")
    # Box enclosure sitting flush on timber deck at y = 4.86
    cbox(p2, "steel", (2.76, 1.18, 1.78), (0.0, 5.45, -2.42), w2.C_IRON, ch=0.03)
    # Solid front & back gable triangle infill plates closing the roof peak cleanly (no sky-hole!)
    for gz in (-3.25, -1.59):
        m_g = Matrix.Translation(Vector(g(0.0, 6.00, gz))) @ Matrix.Rotation(math.pi * 0.5, 4, "X")
        p2.prism("steel", [(-1.38, 0.0), (1.38, 0.0), (0.0, 0.56)], 0.14, matrix=m_g, color=w2.C_IRON_DK)
    # Pitched thick corrugated roof slopes (reaching ridge at y = 6.50)
    w2.corrugated_panel(p2, "steel", (-0.82, 6.20, -2.42), (0.85, 0.36, 0.0), (0.0, 0.0, 1.0), 1.88, 2.08, waves=5, amp=0.045, thick=0.075, color=w2.C_RUST, color_alt=w2.C_IRON_DK)
    w2.corrugated_panel(p2, "steel", (0.82, 6.20, -2.42), (0.85, -0.36, 0.0), (0.0, 0.0, 1.0), 1.88, 2.08, waves=5, amp=0.045, thick=0.075, color=w2.C_RUST, color_alt=w2.C_IRON_DK)
    # Rolled ridge cap sealing roof peak
    cbox(p2, "steel", (0.28, 0.18, 2.12), (0.0, 6.52, -2.42), w2.C_IRON_DK, ch=0.025)
    # Vertical drive belt guard linking engine house front down to upper screw shaft
    cbox(p2, "steel", (0.58, 1.18, 0.50), (0.0, 4.92, -1.60), w2.C_RUST_DK, ch=0.025, rot=(math.radians(16.0), 0.0, 0.0))
    # Exhaust stack rising cleanly to y = 6.76 (top matches Smoke empty!)
    gcyl(p2, "steel", 0.22, 0.18, 0.96, (0.65, 6.28, -2.55), w2.C_IRON_DK, segs=10)
    ring_g(p2, "steel", 0.18, 0.28, 0.10, segs=10, at=(0.65, 6.71, -2.55), color=w2.C_RUST)
    # Front iron louvered vent + yellow number plate band
    for lv in range(3):
        cbox(p2, "steel", (0.95, 0.08, 0.10), (-0.52, 5.22 + lv * 0.22, -1.49), w2.C_IRON_DK, ch=0.01)
    cbox(p2, "steel", (0.58, 0.42, 0.08), (0.68, 5.42, -1.49), w2.C_SAFETY_YELLOW, ch=0.012)
    w2.bolt_row(p2, "steel", (-1.20, 4.98, -1.52), (1.20, 4.98, -1.52), (0, 0, 1), 5, r=0.036, h=0.024)
    w2.finish_part_com(p2, parent=root, verdigris_y=5.4)

    # ------------------------------------------------------------------ Part_3: Upper discharge hood & yellow safety rail (steel)
    p3 = Part("Part_3")
    # Smooth thick-walled curved half-cylinder discharge hood strictly concentric with the tilted screw axis!
    # In local Blender coords rotated by (TILT_X, 0, 0), local +Z = A_DIR and local -Y = Godot UP/FRONT.
    # So arc from pi to 2*pi arches smoothly across the TOP half of the screw!
    ring_g(p3, "steel", 1.18, 1.32, 1.18, segs=16, at=_axis_pt(2.05, 0.0, 0.0), rot=(TILT_X, 0.0, 0.0),
           color=w2.C_RUST, arc=(math.pi - 0.12, math.tau + 0.12))
    # Bolted stiffening rim collar at the open front mouth of the curved hood
    ring_g(p3, "steel", 1.31, 1.40, 0.16, segs=16, at=_axis_pt(1.54, 0.0, 0.0), rot=(TILT_X, 0.0, 0.0),
           color=w2.C_IRON_DK, arc=(math.pi - 0.12, math.tau + 0.12))
    # Cap-lamp yellow handrail along the engine-house deck front edge
    for sx in (-1.95, 1.95):
        rod_g(p3, "steel", (sx, 4.86, -1.26), (sx, 5.65, -1.26), 0.055, segs=6, color=w2.C_SAFETY_YELLOW)
    rod_g(p3, "steel", (-1.98, 5.65, -1.26), (1.98, 5.65, -1.26), 0.06, segs=8, color=w2.C_SAFETY_YELLOW)
    rod_g(p3, "steel", (-1.98, 5.26, -1.26), (1.98, 5.26, -1.26), 0.042, segs=6, color=w2.C_YELLOW_DK)
    # Lamp cage bezel mounted on engine-house brow (frames Lamp)
    w2.add_caged_lamp_box(p3, (0.0, 5.56, -1.46), 0.72, 0.38, 0.16)
    w2.finish_part_com(p3, parent=root, verdigris_y=4.8)

    # ------------------------------------------------------------------ Part_4: Gusset straps, tie rods & hoist chains (steel)
    p4 = Part("Part_4")
    for sx in (-1.0, 1.0):
        # Heavy iron strap gussets clamping trestle joints
        cbox(p4, "steel", (0.42, 0.42, 0.48), (sx * 1.56, 4.55, -2.92), w2.C_IRON_DK, ch=0.018)
        cbox(p4, "steel", (0.42, 0.42, 0.48), (sx * 1.56, 4.55, -1.62), w2.C_IRON_DK, ch=0.018)
        # Diagonal forged steel tie rod with turnbuckle linking trestle head to mid trough flange
        rod_g(p4, "steel", (sx * 1.58, 4.45, -1.55), (sx * 1.38, 2.38, 0.55), 0.052, segs=6, color=w2.C_IRON_LT)
        gcyl(p4, "steel", 0.095, 0.095, 0.42, (sx * 1.48, 3.42, -0.50), w2.C_RUST, segs=6, rot=(math.radians(44.0), 0.0, 0.0))
        # Hanging forged chain from deck corner down to trough cheek
        w2.chain_sag(p4, "steel", (sx * 1.88, 4.65, -1.32), (sx * 1.42, 3.25, -0.82), sag=0.35, links=7, r=0.052)
    w2.finish_part_com(p4, parent=root, verdigris_y=3.5)

    # ------------------------------------------------------------------ Part_5: Low-end rock-bite shroud & cheek deflectors (steel)
    p5 = Part("Part_5")
    for sx in (-1.0, 1.0):
        # Flared cheek plates flanking the discharge flap at low front end (+Z)
        cbox(p5, "steel", (0.16, 1.42, 1.18), (sx * 1.24, 1.38, 2.68), w2.C_IRON, ch=0.025, rot=(0.0, 0.0, sx * math.radians(-10.0)))
        w2.hex_bolt(p5, "steel", (sx * 1.32, 1.72, 2.82), (sx, 0.0, 0.0), r=0.048, h=0.032)
        w2.hex_bolt(p5, "steel", (sx * 1.32, 1.08, 2.82), (sx, 0.0, 0.0), r=0.048, h=0.032)
    # Top lintel beam above discharge flap with hinge knuckles
    cbox(p5, "steel", (2.68, 0.24, 0.34), (0.0, 2.08, 2.75), w2.C_IRON_DK, ch=0.025)
    for hx in (-0.75, 0.0, 0.75):
        gcyl(p5, "steel", 0.11, 0.11, 0.28, (hx, 2.02, 2.78), w2.C_RUST_DK, segs=8, rot=(0.0, math.pi * 0.5, 0.0))
    # Cap-lamp yellow painted stripe along lintel front
    cbox(p5, "steel", (2.25, 0.10, 0.06), (0.0, 2.08, 2.94), w2.C_SAFETY_YELLOW, ch=0.01)
    # Low-end lamp bezel housing above flap
    w2.add_caged_lamp_round(p5, (0.0, 2.38, 2.86), 0.19, 0.14, facing_z=True)
    w2.finish_part_com(p5, parent=root, verdigris_y=2.0)

    # ------------------------------------------------------------------ Spin: Huge helical steel screw (steel)
    spin = Part("Spin")
    _add_helical_screw(spin, "steel", (A_MID.x, A_MID.y, A_MID.z), (A_DIR.x, A_DIR.y, A_DIR.z),
                       length=5.55, r_shaft=0.28, r_out=1.12, turns=4.5, steps=76, thick=0.105, color=w2.C_IRON)
    # Upper collar (+s) & lower nose cone tip (-s)
    gcyl(spin, "steel", 0.42, 0.42, 0.26, _axis_pt(2.60, 0.0, 0.0), w2.C_RUST, segs=12, rot=(TILT_X, 0.0, 0.0))
    gcyl(spin, "steel", 0.30, 0.08, 0.48, _axis_pt(-2.85, 0.0, 0.0), w2.C_IRON_LT, segs=10, rot=(TILT_X, 0.0, 0.0))
    w2.finish_pivot(spin, (A_MID.x, A_MID.y, A_MID.z), parent=root, verdigris_y=2.8)

    # ------------------------------------------------------------------ Door: Low-end discharge flap (steel)
    door = Part("Door")
    cbox(door, "steel", (2.18, 1.18, 0.14), (0.0, 1.40, 2.84), w2.C_IRON, ch=0.025)
    # Vertical reinforcing ribs on outer flap face
    for rx in (-0.75, 0.0, 0.75):
        cbox(door, "steel", (0.14, 1.10, 0.20), (rx, 1.40, 2.90), w2.C_RUST, ch=0.015)
    # Heavy hazard-yellow bottom lip bar
    cbox(door, "steel", (2.12, 0.16, 0.22), (0.0, 0.88, 2.90), w2.C_SAFETY_YELLOW, ch=0.018)
    w2.bolt_row(door, "steel", (-0.90, 1.88, 2.92), (0.90, 1.88, 2.92), (0, 0, 1), 4, r=0.042, h=0.028)
    w2.finish_pivot(door, (0.0, 2.02, 2.75), parent=root, weather=True, verdigris_y=1.6)

    # ------------------------------------------------------------------ Lamp: Crowned amber beacons (lamp)
    lamp = Part("Lamp")
    w2.add_crowned_lamp(lamp, (0.0, 5.56, -1.46), shape="box", w=0.68, h=0.34, depth=0.14)
    w2.add_crowned_lamp(lamp, (0.0, 2.38, 2.86), shape="cyl", r=0.17, depth=0.12)
    w2.finish_pivot(lamp, (0.0, 3.97, 0.70), parent=root, weather=False)

    w2.empty_g("Mouth", (0.0, 0.2, 4.10), parent=root)
    w2.empty_g("Smoke", (0.65, 6.76, -2.55), parent=root)

    print(f"AXIS camp_burrower Door hinge=(0.0, 2.02, 2.75) axis_godot=(1.0, 0.0, 0.0)")
    print(f"AXIS camp_burrower Spin pivot=({A_MID.x:.3f}, {A_MID.y:.3f}, {A_MID.z:.3f}) axis_godot=({A_DIR.x:.4f}, {A_DIR.y:.4f}, {A_DIR.z:.4f})")
    w2.export_w2_camp(root, "camp_burrower", is_remains=False)


def build_remains():
    """Trough lies on the ground as a plain 3.4 m wide slope: y=0 at z=+3.5 -> y=1.5 at z=-3.1.

    Snapped screw lies beside it on +X side, never touching the riding slope.
    <= 2000 tris, 2 draws (steel + timber).
    """
    w2.setup_w2_slots()
    root = common.empty("CampBurrowerRemains")

    # Ramp geometry: straight plain slope from z=+3.5 (y=0.0) to z=-3.1 (y=1.5)
    z_lo, y_lo = 3.50, 0.0
    z_hi, y_hi = -3.10, 1.50
    half_w = 1.70  # exact 3.4 m clear riding surface!
    deck_len = math.hypot(z_lo - z_hi, y_hi - y_lo)
    ramp_ang = math.atan2(y_hi - y_lo, z_lo - z_hi)  # ~12.8 deg slope

    steel = Part("RemainsSteel")
    # Solid wedge-profile ramp slab so underside sits flush on ground with zero floating gap!
    # Build side-extruded closed wedge in Godot (Z, Y) mapped along X from -half_w to +half_w
    profile = [(z_hi, 0.0), (z_lo, 0.0), (z_hi, y_hi)]
    m_x = Matrix.Translation(Vector((0.0, 0.0, 0.0))) @ Matrix.Rotation(math.pi / 2, 4, "Y")
    # Map (z, y) -> prism local (x_p, y_p): Blender X = -z, Y = y when rotated? Build directly with verts for exact coords!
    vl = [steel.bm.verts.new(Vector(g(-half_w, y, z))) for (z, y) in profile]
    vr = [steel.bm.verts.new(Vector(g(half_w, y, z))) for (z, y) in profile]
    f_l = steel.bm.faces.new((vl[0], vl[2], vl[1]))
    f_r = steel.bm.faces.new((vr[0], vr[1], vr[2]))
    f_bot = steel.bm.faces.new((vl[0], vl[1], vr[1], vr[0]))
    f_back = steel.bm.faces.new((vl[2], vl[0], vr[0], vr[2]))
    f_slope = steel.bm.faces.new((vl[1], vl[2], vr[2], vr[1]))
    steel.paint([f_l, f_r, f_bot, f_back], "steel", w2.C_IRON_DK)
    steel.paint([f_slope], "steel", w2.C_IRON_LT)

    # Low flared side curbs OUTSIDE the 3.4 m clear riding surface (|x| = 1.72..2.02)
    for sx in (-1.0, 1.0):
        # Tapered curb rail rising smoothly along slope
        mid_z = (z_lo + z_hi) * 0.5
        mid_y = (y_lo + y_hi) * 0.5 + 0.16
        cbox(steel, "steel", (0.28, 0.34, deck_len * 0.94), (sx * 1.86, mid_y, mid_z), w2.C_RUST, ch=0.025, rot=(ramp_ang, 0.0, 0.0))

    # Snapped screw lying completely clear on the +X side (x = 2.85..3.55, never on the slope!)
    _add_helical_screw(steel, "steel", (2.95, 0.78, 0.15), (0.18, 0.03, -0.98),
                       length=4.10, r_shaft=0.24, r_out=0.72, turns=3.0, steps=34, thick=0.085, color=w2.C_IRON)
    # Torn jagged collar stub at the snapped end
    gcyl(steel, "steel", 0.36, 0.32, 0.28, (2.68, 0.72, 1.68), w2.C_RUST_DK, segs=8, rot=(math.radians(88.0), 0.0, math.radians(-12.0)))
    w2.finish_pivot(steel, (0.0, 0.0, 0.0), parent=root, weather=True, verdigris_y=0.6)

    timber = Part("RemainsTimber")
    # Collapsed splintered trestle stubs under the high back end (y = 0..1.5)
    for sx in (-1.0, 1.0):
        cbox(timber, "timber", (0.34, 1.48, 0.34), (sx * 1.68, 0.74, -2.92), w2.C_TIMBER_DK, ch=0.02, rot=(0.06, 0.0, sx * 0.08))
        cbox(timber, "timber", (0.36, 0.26, 2.25), (sx * 1.85, 0.13, -1.95), w2.C_TIMBER, ch=0.02, rot=(0.0, sx * 0.12, 0.0))
    # Crossbeam tie at rear edge
    cbox(timber, "timber", (3.65, 0.28, 0.30), (0.0, 1.32, -2.96), w2.C_TIMBER_DK, ch=0.02)
    w2.finish_pivot(timber, (0.0, 0.0, 0.0), parent=root, weather=True)

    w2.empty_g("RampLow", (0.0, 0.0, z_lo), parent=root)
    w2.empty_g("RampHigh", (0.0, y_hi, z_hi), parent=root)

    w2.export_w2_camp(root, "camp_burrower_remains", is_remains=True)


if __name__ == "__main__":
    build_whole()
    build_remains()
