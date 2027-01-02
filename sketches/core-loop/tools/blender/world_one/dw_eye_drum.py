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
RING_R_IN = 2.86           # thick fixed dark-iron lamp bezel ring: wide lens (1.75*1.62=2.84) fills it!
RING_R_OUT = 3.30
RING_Z_OUT = 2.82          # proud of dial (2.28) and outer rim (2.66) for strong lamp silhouette!
CONE_BACK_R = 0.72         # dark recessed cone throat behind shut lens (0.6*1.62=0.97 sits deep inside!)
CONE_BACK_Z = 1.24
LENS_R = 1.62              # base lens radius (0.6=0.97 shut, 1.75=2.84 wide!)
LENS_BASE_Z = 2.30         # flush against fixed ring seat when XY-scaled
LENS_DOME_H = 0.38         # exact 0.38 m dome protrusion toward ball (inside 0.3..0.4 m spec!)
LENS_APEX_Z = LENS_BASE_Z + LENS_DOME_H
LENS_RIBS = 6              # 6 pressed concentric signal-lamp Fresnel ribs (inside 6..8 spec!)


def _build_dial_disc(p, z_face, sign_z, radius=DIAL_R, r_hole=RING_R_IN - 0.04, segs=36, thick=0.34):
    """Closed manifold annular dial ring (open centre aperture revealing dark lamp cone & shut lens!)."""
    uv_layer = p.bm.loops.layers.uv.verify()
    z_out = z_face
    z_in = z_face - sign_z * thick
    ro_out, ro_in, ri_out, ri_in = [], [], [], []
    for i in range(segs):
        a = i * math.tau / segs
        ca, sa = math.cos(a), math.sin(a)
        ro_out.append(p.bm.verts.new(Vector(g(ca * radius, sa * radius, z_out))))
        ro_in.append(p.bm.verts.new(Vector(g(ca * radius, sa * radius, z_in))))
        ri_out.append(p.bm.verts.new(Vector(g(ca * r_hole, sa * r_hole, z_out))))
        ri_in.append(p.bm.verts.new(Vector(g(ca * r_hole, sa * r_hole, z_in))))
    f_fronts, f_backs, sides = [], [], []
    for i in range(segs):
        jn = (i + 1) % segs
        if sign_z < 0:
            f_fronts.append(p.bm.faces.new((ri_out[i], ri_out[jn], ro_out[jn], ro_out[i])))
            f_backs.append(p.bm.faces.new((ri_in[jn], ri_in[i], ro_in[i], ro_in[jn])))
            sides.append(p.bm.faces.new((ro_out[i], ro_in[i], ro_in[jn], ro_out[jn])))
            sides.append(p.bm.faces.new((ri_in[i], ri_out[i], ri_out[jn], ri_in[jn])))
        else:
            f_fronts.append(p.bm.faces.new((ri_out[jn], ri_out[i], ro_out[i], ro_out[jn])))
            f_backs.append(p.bm.faces.new((ri_in[i], ri_in[jn], ro_in[jn], ro_in[i])))
            sides.append(p.bm.faces.new((ro_in[i], ro_out[i], ro_out[jn], ro_in[jn])))
            sides.append(p.bm.faces.new((ri_out[i], ri_in[i], ri_in[jn], ri_out[jn])))

    def _uv_of(v):
        gx, gy = v.co.x, v.co.z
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


def _build_fresnel_lens(p, slot, radius, z_base, dome_h, segs=24, n_ribs=LENS_RIBS, sign_z=-1.0):
    """Ship's lamp / railway signal Fresnel lens: convex dome with n_ribs concentric pressed sawtooth
    prism ridges so light and dark fall crisply across the glass (flat-shaded steps for strong bands)."""
    # Build radial profile: (r, z_offset) from outer rim (r=radius, 0) up to centre bullseye (0, dome_h)
    prof = [(radius, 0.0)]
    for k in range(n_ribs):
        t0 = k / n_ribs
        t1 = (k + 0.72) / n_ribs
        t2 = (k + 1.0) / n_ribs
        r0 = radius * (1.0 - t0)
        r1 = radius * (1.0 - t1)
        r2 = radius * (1.0 - t2)
        base0 = dome_h * (1.0 - (1.0 - t0) ** 1.75)
        crest = dome_h * (1.0 - (1.0 - t1) ** 1.75) + 0.058 * (1.0 - 0.25 * t0)
        trough = dome_h * (1.0 - (1.0 - t2) ** 1.75) - 0.018
        if k == n_ribs - 1:
            # Smooth raised bullseye lens cap at centre
            prof.append((max(0.06, r1), min(dome_h + 0.04, crest + 0.02)))
        else:
            prof.append((r1, crest))
            prof.append((r2, max(base0, trough)))
    # Build closed lens (front stepped dome + flat rear back-plate 0.14 m behind z_base)
    rings = []
    for r, dz in prof:
        z = z_base + sign_z * dz
        ring = []
        for i in range(segs):
            a = i * math.tau / segs
            ring.append(p.bm.verts.new(Vector(g(math.cos(a) * r, math.sin(a) * r, z))))
        rings.append(ring)
    c_apex = p.bm.verts.new(Vector(g(0.0, 0.0, z_base + sign_z * (dome_h + 0.05))))
    z_back = z_base - sign_z * 0.14
    back_ring = [p.bm.verts.new(Vector(g(math.cos(i * math.tau / segs) * radius,
                                            math.sin(i * math.tau / segs) * radius, z_back)))
                 for i in range(segs)]
    c_back = p.bm.verts.new(Vector(g(0.0, 0.0, z_back)))
    faces = []
    for ri in range(len(rings) - 1):
        a0, a1 = rings[ri], rings[ri + 1]
        for i in range(segs):
            j = (i + 1) % segs
            f = p.bm.faces.new((a0[i], a0[j], a1[j], a1[i]) if sign_z > 0 else (a0[j], a0[i], a1[i], a1[j]))
            f.smooth = False   # Crisp Fresnel prism step highlights & dark bands!
            faces.append(f)
    last = rings[-1]
    for i in range(segs):
        j = (i + 1) % segs
        f = p.bm.faces.new((last[i], last[j], c_apex) if sign_z > 0 else (last[j], last[i], c_apex))
        f.smooth = True
        faces.append(f)
        fb = p.bm.faces.new((back_ring[j], back_ring[i], c_back) if sign_z > 0 else (back_ring[i], back_ring[j], c_back))
        fs = p.bm.faces.new((rings[0][j], rings[0][i], back_ring[i], back_ring[j]) if sign_z > 0
                            else (rings[0][i], rings[0][j], back_ring[j], back_ring[i]))
        faces.extend((fb, fs))
    p.paint(faces, slot, (0.85, 0.98, 0.56))


def _build_dark_socket_cone(p, sgn):
    """Deep dark stepped conical lamp well fixed inside Drum behind the aperture:
    inner seating shelf at (r=1.62, z=2.16) holds the base lens with zero L35 float,
    while dropping down behind it to (r=0.72, z=1.24) so the shut lens (0.6) sits in a deep dark hole."""
    segs = 22
    stations = [
        (RING_R_IN + 0.04, sgn * (DIAL_Z + 0.16)),
        (LENS_R - 0.04, sgn * (LENS_BASE_Z - 0.14)),   # snug dark iron seat touching base lens backplate!
        (CONE_BACK_R, sgn * CONE_BACK_Z),
    ]
    rings = []
    for rad, zz in stations:
        rings.append([p.bm.verts.new(Vector(g(math.cos(i * math.tau / segs) * rad,
                                                math.sin(i * math.tau / segs) * rad, zz)))
                      for i in range(segs)])
    c_back = p.bm.verts.new(Vector(g(0.0, 0.0, sgn * CONE_BACK_Z)))
    faces = []
    for ri in range(len(rings) - 1):
        a0, a1 = rings[ri], rings[ri + 1]
        for i in range(segs):
            j = (i + 1) % segs
            faces.append(p.bm.faces.new((a0[i], a0[j], a1[j], a1[i]) if sgn < 0 else (a0[j], a0[i], a1[i], a1[j])))
    rb = rings[-1]
    for i in range(segs):
        j = (i + 1) % segs
        faces.append(p.bm.faces.new((rb[i], rb[j], c_back) if sgn < 0 else (rb[j], rb[i], c_back)))
    p.paint(faces, "sluice_iron", (0.045, 0.05, 0.055))


def _build_hand(p, z_face, sign_z, angle_rad):
    """Stubby heavy clock hand anchored cleanly to the OUTER lamp bezel shoulder (never crosses the lens well!)."""
    z_mid = z_face + sign_z * 0.24
    ca, sa = math.cos(angle_rad), math.sin(angle_rad)
    px, py = -sa, ca
    outline = [
        (ca * 3.06 + px * 0.26, sa * 3.06 + py * 0.26),
        (ca * 3.46 + px * 0.24, sa * 3.46 + py * 0.24),
        (ca * 3.40 + px * 0.46, sa * 3.40 + py * 0.46),
        (ca * 3.88, sa * 3.88),
        (ca * 3.40 - px * 0.46, sa * 3.40 - py * 0.46),
        (ca * 3.46 - px * 0.24, sa * 3.46 - py * 0.24),
        (ca * 3.06 - px * 0.26, sa * 3.06 - py * 0.26),
    ]
    m = common.mtx(g(0.0, 0.0, z_mid), (math.pi * 0.5, 0.0, 0.0))
    p.prism("sluice_iron", outline, depth=0.34, matrix=m, color=dw.C_IRON_DK,
            side_slot="sluice_iron", side_color=dw.C_IRON_BRIGHT)
    tail = [
        (-ca * 3.06 + px * 0.24, -sa * 3.06 + py * 0.24),
        (-ca * 3.44 + px * 0.34, -sa * 3.44 + py * 0.34),
        (-ca * 3.68, -sa * 3.68),
        (-ca * 3.44 - px * 0.34, -sa * 3.44 - py * 0.34),
        (-ca * 3.06 - px * 0.24, -sa * 3.06 - py * 0.24),
    ]
    p.prism("sluice_iron", tail, depth=0.32, matrix=m, color=dw.C_IRON_DK,
            side_slot="sluice_iron", side_color=dw.C_RUST)


def fill_drum(drum, hollow=False):
    """The iron body. `hollow` makes the barrel a shell, for a body that is torn open (dw_eye_drum_torn.py)."""
    # Main cylindrical iron barrel (r = 4.30 m, ends at z = +-2.06 m strictly BEHIND both dials at +-2.28 m!)
    if hollow:
        ring_z(drum, "sluice_iron", 4.10, 4.30, 4.12, segs=36, at_g=(0.0, 0.0, 0.0), color=dw.C_IRON)
    else:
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
        # Thick fixed dark-iron ship's lamp bezel ring carrying BOTH shut (0.6) & wide (1.75) lenses!
        ring_z(drum, "sluice_iron", RING_R_IN, RING_R_OUT, 0.68, segs=32,
               at_g=(0.0, 0.0, sgn * (RING_Z_OUT - 0.34)), color=dw.C_IRON_DK)
        # Inner stepped seating lip
        ring_z(drum, "sluice_iron", RING_R_IN - 0.08, RING_R_IN + 0.14, 0.24, segs=28,
               at_g=(0.0, 0.0, sgn * (DIAL_Z + 0.12)), color=dw.C_IRON_DK)
        # 8 bare-metal hex bolts around the fixed lamp bezel ring (built right inside Drum -> 0 extra draws!)
        for bk in range(8):
            ba = bk * math.tau / 8.0
            br = (RING_R_IN + RING_R_OUT) * 0.5
            hex_bolt_g(drum, "sluice_iron", (math.cos(ba) * br, math.sin(ba) * br, sgn * (RING_Z_OUT + 0.01)),
                       (0.0, 0.0, sgn), r=0.095, h=0.08, color=dw.C_IRON_BRIGHT if bk % 2 else dw.C_RUST)
        # Deep dark recessed conical lamp socket behind the shut glass
        _build_dark_socket_cone(drum, sgn)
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


def build_base():
    dw.setup_dw_slots()
    dw.make_dial_material()
    root = common.empty("dw_eye_drum")

    drum = Part("Drum")
    fill_drum(drum)

    # Separate named nodes required by the Dam Warden fight
    dial_front = Part("Dial_Front")
    _build_dial_disc(dial_front, -DIAL_Z, sign_z=-1.0)

    dial_back = Part("Dial_Back")
    _build_dial_disc(dial_back, DIAL_Z, sign_z=1.0)

    lens_front = Part("Lens_Front")
    _build_fresnel_lens(lens_front, "dw_eye_glass", LENS_R, -LENS_BASE_Z, LENS_DOME_H, segs=20, n_ribs=LENS_RIBS, sign_z=-1.0)

    lens_back = Part("Lens_Back")
    _build_fresnel_lens(lens_back, "dw_eye_glass", LENS_R, LENS_BASE_Z, LENS_DOME_H, segs=20, n_ribs=LENS_RIBS, sign_z=1.0)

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

    # 7 required named nodes -> minimum 7 surfaces (0 extra draws!).
    # Triangle budget: <= +1500 over original 4908 (= 6408 max).
    dw.export_dw(root, "dw_eye_drum", max_tris=6408, max_draws=7)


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
        # 6 outer shoulder cap bolts seated around the fixed lamp bezel ring (clear of aperture!)
        lz = sgn * (RING_Z_OUT + 0.01)
        for k in range(6):
            a = k * math.tau / 6.0 + math.tau / 12.0
            hex_bolt_g(det, "sluice_iron", (math.cos(a) * 3.12, math.sin(a) * 3.12, lz),
                       (0.0, 0.0, sgn), r=0.075, h=0.06, color=dw.C_BRASS)

    dw.finish_dw(det, (0.0, 0.0, 0.0), parent=root, rust_strength=0.25)
    dw.export_dw(root, "dw_eye_drum_detail1", max_tris=4000, max_draws=1)


if __name__ == "__main__":
    build_base()
    build_detail1()
