"""Dam Warden piece #1: dw_eye_drum.glb (9.2 x 9.2 x 6.4 m) & dw_eye_drum_detail1.glb.

The eye is a clock: a heavy riveted iron drum carrying a big yellow enamelled dial on both
ends (-Z front toward player, +Z back into dam), thick convex lit glass lenses in the centre,
and one stubby stopped clock hand on each face. It hangs by side trunnions at X = +-4.6 m,
travels across the dam, and tumbles about X so both ends and the barrel are seen.

Pivot: axle centre (0, 0, 0).
Nodes: Drum, Dial_Front, Dial_Back, Lens_Front, Lens_Back, Hand_Front, Hand_Back.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/world_one/dw_eye_drum.py
"""
import math
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _dw_common as dw  # noqa: E402
from _dw_common import Part, cbox, gbeam, g, ring_z, cyl_z, cyl_x, domed_lens_z, hex_bolt_g  # noqa: E402
import common  # noqa: E402

BARREL_R = 4.46
BEZEL_R_OUT = 4.60
BEZEL_R_IN = 3.74
HALF_DEPTH = 2.66          # iron end bezel outer edge sits at z = +-2.66 m
DIAL_Z = 2.28              # flat dial face recessed cleanly behind outer iron rim
DIAL_R = 3.92              # tucks solidly inside bezel ring (r_in = 3.74 -> overlap 0.18 m!)
LENS_R = 1.62              # big glowing ocular lens in centre
LENS_APEX_Z = 3.20         # exact total depth = 6.40 m (z in [-3.20, +3.20])


def _build_dial_disc(p, z_face, sign_z, radius=DIAL_R, segs=36, thick=0.34):
    """Closed manifold dial cylinder with planar UVs mapped so 12 o'clock sits at +Y."""
    uv_layer = p.bm.loops.layers.uv.verify()
    z_out = z_face
    z_in = z_face - sign_z * thick
    ring_out = []
    ring_in = []
    for i in range(segs):
        a = i * math.tau / segs
        x = math.cos(a) * radius
        y = math.sin(a) * radius
        ring_out.append(p.bm.verts.new(Vector(g(x, y, z_out))))
        ring_in.append(p.bm.verts.new(Vector(g(x, y, z_in))))
    # Build dial faces as pure triangles (fan to centre) so common.py's n-gon splitter keeps all UVs!
    c_out = p.bm.verts.new(Vector(g(0.0, 0.0, z_out)))
    c_in = p.bm.verts.new(Vector(g(0.0, 0.0, z_in)))
    f_fronts = []
    f_backs = []
    sides = []
    for i in range(segs):
        jn = (i + 1) % segs
        if sign_z < 0:
            f_fronts.append(p.bm.faces.new((c_out, ring_out[jn], ring_out[i])))
            f_backs.append(p.bm.faces.new((c_in, ring_in[i], ring_in[jn])))
            sides.append(p.bm.faces.new((ring_out[i], ring_in[i], ring_in[jn], ring_out[jn])))
        else:
            f_fronts.append(p.bm.faces.new((c_out, ring_out[i], ring_out[jn])))
            f_backs.append(p.bm.faces.new((c_in, ring_in[jn], ring_in[i])))
            sides.append(p.bm.faces.new((ring_in[i], ring_out[i], ring_out[jn], ring_in[jn])))

    def _uv_of(v):
        # Recover Godot (x, y) from Blender (x, -z, y)
        gx, gy = v.co.x, v.co.z
        # Flip X on the -Z front dial so left/right clock hands & 3/9 stay clockwise to viewer
        u = 0.5 + (-gx if sign_z < 0 else gx) / (2.0 * radius)
        vv = 0.5 + gy / (2.0 * radius)
        return (max(0.0, min(1.0, u)), max(0.0, min(1.0, vv)))

    for f in f_fronts + f_backs:
        for lp in f.loops:
            lp[uv_layer].uv = _uv_of(lp.vert)
    for f in sides:
        for lp in f.loops:
            lp[uv_layer].uv = (0.04, 0.04)
    p.paint(f_fronts + f_backs + sides, "dw_enamel", dw.C_YELLOW)


def _build_hand(p, z_face, sign_z, angle_rad):
    """Stubby heavy clock hand stopped long ago, anchored around the lens collar (zero float)."""
    z_mid = z_face + sign_z * 0.24
    # Central hub collar overlapping both lens base and dial surface
    ring_z(p, "sluice_iron", 1.38, 1.78, 0.34, segs=24, at_g=(0.0, 0.0, z_face + sign_z * 0.14), color=dw.C_BRASS)
    ca, sa = math.cos(angle_rad), math.sin(angle_rad)
    # Perpendicular unit vector in XY
    px, py = -sa, ca
    # Pointer shaft & bold spade arrow tip extending from r = 1.56 to 3.48 m (clean silhouette from 30 m!)
    # Use a single closed prism extruded along Z so bevels stay sharp & watertight
    outline = [
        (ca * 1.48 + px * 0.36, sa * 1.48 + py * 0.36),
        (ca * 2.86 + px * 0.26, sa * 2.86 + py * 0.26),
        (ca * 2.74 + px * 0.52, sa * 2.74 + py * 0.52),
        (ca * 3.56, sa * 3.56),
        (ca * 2.74 - px * 0.52, sa * 2.74 - py * 0.52),
        (ca * 2.86 - px * 0.26, sa * 2.86 - py * 0.26),
        (ca * 1.48 - px * 0.36, sa * 1.48 - py * 0.36),
    ]
    # Convert XY outline into Blender matrix (local Z points along Godot Z)
    m = common.mtx(g(0.0, 0.0, z_mid), (math.pi * 0.5, 0.0, 0.0))
    p.prism("sluice_iron", outline, depth=0.34, matrix=m, color=dw.C_IRON_DK,
            side_slot="sluice_iron", side_color=dw.C_IRON_BRIGHT)
    # Counterweight stub across hub opposite the pointer (distinct clock silhouette!)
    tail = [
        (-ca * 1.48 + px * 0.32, -sa * 1.48 + py * 0.32),
        (-ca * 2.28 + px * 0.44, -sa * 2.28 + py * 0.44),
        (-ca * 2.52, -sa * 2.52),
        (-ca * 2.28 - px * 0.44, -sa * 2.28 - py * 0.44),
        (-ca * 1.48 - px * 0.32, -sa * 1.48 - py * 0.32),
    ]
    p.prism("sluice_iron", tail, depth=0.32, matrix=m, color=dw.C_IRON_DK,
            side_slot="sluice_iron", side_color=dw.C_RUST)


def build_base():
    dw.setup_dw_slots()
    dw.make_dial_material()
    root = common.empty("dw_eye_drum")

    drum = Part("Drum")
    # Main cylindrical iron barrel (r = 4.30 m, ends at z = +-2.06 m strictly BEHIND both dials at +-2.28 m!)
    cyl_z(drum, "sluice_iron", 4.30, 4.30, 4.12, segs=36, at_g=(0.0, 0.0, 0.0), color=dw.C_IRON)
    # Spillway teal painted waist band wrapped cleanly around the barrel middle
    ring_z(drum, "sluice_iron", 4.24, 4.38, 1.92, segs=36, at_g=(0.0, 0.0, 0.0), color=dw.C_TEAL)
    # Flanged hoop ribs bounding the teal waist band (bright worn edge where water/slings rub)
    for sz in (-1.04, 1.04):
        ring_z(drum, "sluice_iron", 4.26, 4.50, 0.30, segs=36, at_g=(0.0, 0.0, sz), color=dw.C_IRON_DK)
    # Twin massive stepped outer end bezels (r_out = 4.60 m -> exact 9.20 m outer diameter!)
    for sgn in (-1.0, 1.0):
        # Outer rolled bezel rim
        ring_z(drum, "sluice_iron", BEZEL_R_IN, BEZEL_R_OUT, 0.88, segs=36,
               at_g=(0.0, 0.0, sgn * (HALF_DEPTH - 0.44)), color=dw.C_IRON_DK)
        # Inner brass/yellow-painted trim ring flanking the enamelled dial
        ring_z(drum, "sluice_iron", 3.66, 3.88, 0.44, segs=32,
               at_g=(0.0, 0.0, sgn * (DIAL_Z + 0.08)), color=dw.C_BRASS)
        # Raised iron collar framing the central glass eye lens
        ring_z(drum, "sluice_iron", LENS_R - 0.08, LENS_R + 0.28, 0.48, segs=28,
               at_g=(0.0, 0.0, sgn * (DIAL_Z + 0.14)), color=dw.C_IRON_DK)
        # Heavy arched top spray eyebrow shroud (hinting it is a hooded eye even from 150 m)
        ring_z(drum, "sluice_iron", 4.10, 4.60, 0.56, segs=20,
               at_g=(0.0, 0.0, sgn * (HALF_DEPTH - 0.16)),
               arc=(math.pi * 0.22, math.pi * 0.78), color=dw.C_YELLOW_DK)

    # 8 radial longitudinal stiffener gusset ribs running along the barrel between end bezels
    for k in range(8):
        a = k * math.tau / 8.0 + math.tau / 16.0
        rx, ry = math.cos(a) * 4.38, math.sin(a) * 4.38
        cbox(drum, "sluice_iron", (0.34, 0.34, 4.16), (rx, ry, 0.0),
             dw.C_IRON_DK if k % 2 == 0 else dw.C_RUST, ch=0.02, rot=(0.0, a, 0.0))

    # Side trunnion axle bosses at X = +-4.35..4.60 m (where dw_hook_arm grabs the drum!)
    for sx in (-1.0, 1.0):
        cyl_x(drum, "sluice_iron", 0.96, 0.88, 0.58, segs=18, at_g=(sx * 4.24, 0.0, 0.0), color=dw.C_IRON_DK)
        cyl_x(drum, "sluice_iron", 0.58, 0.58, 0.34, segs=16, at_g=(sx * 4.43, 0.0, 0.0), color=dw.C_BRASS_LT)

    # Top lifting padeye lug & bottom drain plug (tucked inside 4.60 m bounding sphere/box!)
    cbox(drum, "sluice_iron", (0.64, 0.42, 0.92), (0.0, 4.39, 0.0), dw.C_IRON_DK, ch=0.03)
    cyl_x(drum, "sluice_iron", 0.18, 0.18, 0.72, segs=10, at_g=(0.0, 4.40, 0.0), color=dw.C_IRON_BRIGHT)
    cbox(drum, "sluice_iron", (0.52, 0.30, 0.52), (0.0, -4.40, 0.0), dw.C_RUST, ch=0.02)

    # Separate named nodes required by the Dam Warden fight
    dial_front = Part("Dial_Front")
    _build_dial_disc(dial_front, -DIAL_Z, sign_z=-1.0)

    dial_back = Part("Dial_Back")
    _build_dial_disc(dial_back, DIAL_Z, sign_z=1.0)

    lens_front = Part("Lens_Front")
    domed_lens_z(lens_front, "dw_eye_glass", LENS_R, -DIAL_Z - 0.04, -LENS_APEX_Z, segs=28, rings=4, sign_z=-1.0)

    lens_back = Part("Lens_Back")
    domed_lens_z(lens_back, "dw_eye_glass", LENS_R, DIAL_Z + 0.04, LENS_APEX_Z, segs=28, rings=4, sign_z=1.0)

    # Stopped clock hands: ~10:12 (tilted up-left from player perspective facing -Z)
    hand_front = Part("Hand_Front")
    _build_hand(hand_front, -DIAL_Z, sign_z=-1.0, angle_rad=math.radians(144.0))

    hand_back = Part("Hand_Back")
    _build_hand(hand_back, DIAL_Z, sign_z=1.0, angle_rad=math.radians(36.0))

    dw.finish_dw(drum, (0.0, 0.0, 0.0), parent=root, rust_strength=0.28)
    dw.finish_dw(dial_front, (0.0, 0.0, 0.0), parent=root, weather=False)
    dw.finish_dw(dial_back, (0.0, 0.0, 0.0), parent=root, weather=False)
    dw.finish_dw(lens_front, (0.0, 0.0, 0.0), parent=root, weather=False)
    dw.finish_dw(lens_back, (0.0, 0.0, 0.0), parent=root, weather=False)
    dw.finish_dw(hand_front, (0.0, 0.0, 0.0), parent=root, rust_strength=0.22)
    dw.finish_dw(hand_back, (0.0, 0.0, 0.0), parent=root, rust_strength=0.22)

    # 7 required named nodes -> minimum 7 surfaces (documented exception in registry.d/warden_parts.json).
    dw.export_dw(root, "dw_eye_drum", max_tris=9000, max_draws=7)


def build_detail1():
    """Close-up bolts, waist flange rivets, and trunnion collar fasteners (1 draw, culled at distance)."""
    dw.setup_dw_slots()
    root = common.empty("dw_eye_drum_detail1")
    det = Part("Detail")

    # 16 heavy hex bezel bolts on front (-Z) & back (+Z) outer bezel rings
    for sgn in (-1.0, 1.0):
        bz = sgn * (HALF_DEPTH + 0.01)
        for k in range(16):
            a = k * math.tau / 16.0
            bx, by = math.cos(a) * 4.18, math.sin(a) * 4.18
            hex_bolt_g(det, "sluice_iron", (bx, by, bz), (0.0, 0.0, sgn), r=0.11, h=0.09,
                       color=dw.C_IRON_DK if k % 3 else dw.C_RUST)
        # 12 waist hoop flange bolts on barrel
        wz = sgn * 1.04
        for k in range(12):
            a = k * math.tau / 12.0 + math.tau / 24.0
            nx, ny = math.cos(a), math.sin(a)
            hex_bolt_g(det, "sluice_iron", (nx * 4.49, ny * 4.49, wz), (nx, ny, 0.0), r=0.09, h=0.08,
                       color=dw.C_IRON_BRIGHT)
        # 6 lens collar cap bolts
        lz = sgn * (DIAL_Z + 0.37)
        for k in range(6):
            a = k * math.tau / 6.0
            hex_bolt_g(det, "sluice_iron", (math.cos(a) * 1.74, math.sin(a) * 1.74, lz),
                       (0.0, 0.0, sgn), r=0.07, h=0.06, color=dw.C_BRASS)

    dw.finish_dw(det, (0.0, 0.0, 0.0), parent=root, rust_strength=0.25)
    dw.export_dw(root, "dw_eye_drum_detail1", max_tris=4000, max_draws=1)


if __name__ == "__main__":
    build_base()
    build_detail1()
