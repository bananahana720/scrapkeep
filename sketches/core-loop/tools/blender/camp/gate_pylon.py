"""Camp Part A #1: gate_pylon.glb, gate_pylon_bent.glb, gate_gauge.glb (+ _lod1, _lod2)

- `gate_pylon` (3.4 x 11.5 x 3.4 m, <= 14,000 tris):
    Poured concrete foot (1.1 m tall, buried to -0.3 m), bolted anchor baseplates with
    stiffener fins, true L-section angle iron legs (0.14 m) and diagonal braces (0.08 m),
    riveted corner gusset plates, bolted splice plates, torch-cut top bay at 11.5 m,
    leftover bracket, work lamp bracket + own node `lamp_shade` at 7.6 m.
    Empties: `lamp`, `cable_a`, `cable_b`, `gauge` (2.6 m inner front leg), `steam`.
- `gate_pylon_bent` (<= 6,000 tris):
    Top bay leans 12 degrees and hangs by two strained/snapped diagonal braces.
- `gate_gauge` (1.1 m across x 0.3 m deep, <= 2,500 tris):
    Brass-rimmed pressure gauge from the dam, own node `needle` (origin on pin, points
    down-left at zero, rotates 270 deg clockwise), 1K face texture with plain ticks and
    red field in the last sixth (no words or numbers).

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b \
      -P sketches/core-loop/tools/blender/camp/gate_pylon.py -- [--render <dir>]
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import _camp_parts_a as ca  # noqa: E402
import bmesh  # noqa: E402
import bpy  # noqa: E402
from mathutils import Euler, Matrix, Vector  # noqa: E402

FOOT_TOP_Y = 1.10
BAY_YS = (1.10, 4.70, 8.20, 11.45)
BAY_HWS = (1.42, 1.18, 0.96, 0.78)
TEX_GAUGE = os.path.join(ca.SKETCH, "assets", "textures", "camp", "gate_gauge_face.png")
TEX_GAUGE_GLASS = os.path.join(ca.SKETCH, "assets", "textures", "camp", "gate_gauge_glass.png")


def _corner(bay_i, sx, sz):
    hw = BAY_HWS[bay_i]
    return Vector((sx * hw, BAY_YS[bay_i], sz * hw))


def _bend_pt(p, pivot_y=8.20, tilt_deg=12.0):
    if p.y <= pivot_y:
        return p.copy()
    ang = math.radians(tilt_deg)
    dy = p.y - pivot_y
    dx = p.x
    # Lean 12 deg toward +X (inward toward cradle)
    return Vector((dx * math.cos(ang) + dy * math.sin(ang), pivot_y - dx * math.sin(ang) + dy * math.cos(ang), p.z))


def _build_concrete_foot(b):
    # Main poured concrete plinth reaching -0.30 m below ground, top at y = 1.10 m.
    b.box("camp_concrete", (3.40, 1.24, 3.40), (0.0, 0.32, 0.0), ch=0.05)
    # Chamfered poured top collar
    b.box("camp_concrete", (3.16, 0.24, 3.16), (0.0, 1.02, 0.0), ch=0.06)
    # Molded rebar tie dimples / form-board horizontal seam ribs
    for sy in (0.18, 0.62):
        for sx in (-1.0, 1.0):
            b.box("camp_concrete", (0.03, 0.04, 3.36), (sx * 1.70, sy, 0.0))
        for sz in (-1.0, 1.0):
            b.box("camp_concrete", (3.36, 0.04, 0.03), (0.0, sy, sz * 1.70))
    # Corner anchor baseplates + stiffening fins + 4 heavy anchor bolts + washers + hex nuts!
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            cx, cz = sx * BAY_HWS[0], sz * BAY_HWS[0]
            b.box("camp_plate", (0.52, 0.055, 0.52), (cx, FOOT_TOP_Y + 0.025, cz), ch=0.008)
            for bx in (-0.18, 0.18):
                for bz in (-0.18, 0.18):
                    b.hex_bolt("camp_iron", (cx + bx, FOOT_TOP_Y + 0.05, cz + bz), (0, 1, 0), r=0.030, h=0.048, washer_r=0.050)
            # Pair of triangular stiffening gussets flanking leg base
            b.plate_poly("camp_iron", [
                (cx - sx * 0.22, FOOT_TOP_Y + 0.05, cz),
                (cx - sx * 0.05, FOOT_TOP_Y + 0.05, cz),
                (cx - sx * 0.05, FOOT_TOP_Y + 0.36, cz),
            ], thick=0.024, normal_g=(0, 0, 1))
            b.plate_poly("camp_iron", [
                (cx, FOOT_TOP_Y + 0.05, cz - sz * 0.22),
                (cx, FOOT_TOP_Y + 0.05, cz - sz * 0.05),
                (cx, FOOT_TOP_Y + 0.36, cz - sz * 0.05),
            ], thick=0.024, normal_g=(1, 0, 0))


def _build_bay(b, i, detail=True, bent=False):
    corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    tilt = 12.0 if bent else 0.0
    # 4 corner legs: real L-section angle iron (0.14 m legs, 0.024 m thick!)
    for sx, sz in corners:
        p0 = _bend_pt(_corner(i, sx, sz), 8.20, tilt)
        p1 = _bend_pt(_corner(i + 1, sx, sz), 8.20, tilt)
        # Rotate L-section so its spine faces cleanly outward at each corner!
        rot = {(1, 1): 135, (-1, 1): 225, (-1, -1): 315, (1, -1): 45}[(sx, sz)]
        # On bent top bay, leave a visible torn 0.14 m gap on the left two legs (hanging by right two braces!)
        if bent and i == 2 and sx < 0:
            p0 = p0 + Vector((0.0, 0.14, 0.0))
        b.angle_iron("camp_iron", p0, p1, leg_w=0.14, thick=0.024, rot_deg=rot)
        # Bolted splice plate at bay joints
        if detail and i > 0:
            mp = p0
            b.box("camp_plate", (0.20, 0.42, 0.032), (mp.x, mp.y, mp.z + sz * 0.085), ch=0.005)
            b.rivet_row("camp_iron", (mp.x, mp.y - 0.14, mp.z + sz * 0.105), (mp.x, mp.y + 0.14, mp.y * 0.0 + mp.z + sz * 0.105), (0, 0, sz), 4, r=0.018, h=0.016)

    # 4 horizontal girth angles + X-bracing (real L-section 0.08 m braces!) + riveted gussets
    for f_idx in range(4):
        c0 = corners[f_idx]
        c1 = corners[(f_idx + 1) % 4]
        a0 = _bend_pt(_corner(i, c0[0], c0[1]), 8.20, tilt)
        a1 = _bend_pt(_corner(i, c1[0], c1[1]), 8.20, tilt)
        b0 = _bend_pt(_corner(i + 1, c0[0], c0[1]), 8.20, tilt)
        b1 = _bend_pt(_corner(i + 1, c1[0], c1[1]), 8.20, tilt)
        n_face = Vector((0, 0, c0[1])) if c0[1] == c1[1] else Vector((c0[0], 0, 0))

        # Horizontal top girth of bay (skip bottom girth on bay 0 — concrete foot ties legs)
        if not (bent and i == 2 and f_idx == 2):
            b.angle_iron("camp_iron", b0, b1, leg_w=0.095, thick=0.018)

        # Diagonal X-bracing (bent top bay hangs by only TWO intact braces!)
        if bent and i == 2:
            if f_idx in (0, 1):
                b.angle_iron("camp_plate", a0, b1, leg_w=0.08, thick=0.016)
            elif f_idx == 3:
                # Snapped dangling brace
                mid = a0.lerp(b1, 0.45) + Vector((0.18, -0.35, 0.0))
                b.angle_iron("camp_plate", a0, mid, leg_w=0.08, thick=0.016)
            continue

        b.angle_iron("camp_plate" if (i == 1 and f_idx % 2 == 0) else "camp_iron", a0, b1, leg_w=0.08, thick=0.016)
        b.angle_iron("camp_iron", a1, b0, leg_w=0.08, thick=0.016)

        if detail:
            # Corner gusset plates with 3 dome rivets at every node
            for gp, gd_h, gd_v in ((b0, (b1 - b0).normalized(), (a0 - b0).normalized()),
                                   (b1, (b0 - b1).normalized(), (a1 - b1).normalized())):
                pts = [
                    gp,
                    gp + gd_h * 0.34,
                    gp + gd_h * 0.20 + gd_v * 0.22,
                    gp + gd_v * 0.36,
                ]
                b.plate_poly("camp_plate", pts, thick=0.022, normal_g=n_face)
                b.rivet("camp_iron", gp + gd_h * 0.14 + gd_v * 0.10 + n_face * 0.014, n_face, r=0.020, h=0.018)
                b.rivet("camp_iron", gp + gd_h * 0.26 + gd_v * 0.06 + n_face * 0.014, n_face, r=0.018, h=0.016)
                b.rivet("camp_iron", gp + gd_h * 0.06 + gd_v * 0.24 + n_face * 0.014, n_face, r=0.018, h=0.016)
            # Center X-brace bolted intersection plate
            xm = (a0 + a1 + b0 + b1) * 0.25
            b.box("camp_plate", (0.20, 0.20, 0.026) if abs(n_face.z) > 0.5 else (0.026, 0.20, 0.20), xm, ch=0.005)
            b.hex_bolt("camp_iron", xm + n_face * 0.016, n_face, r=0.022, h=0.024, washer_r=0.036)


def _build_top_cap_and_details(b, bent=False):
    tilt = 12.0 if bent else 0.0
    # Torch-cut jagged stub caps at y = 11.45 m + leftover reclaimed cross-arm stub!
    for sx in (-1, 1):
        for sz in (-1, 1):
            tp = _bend_pt(_corner(3, sx, sz), 8.20, tilt)
            b.box("camp_plate", (0.18, 0.12, 0.18), tp + Vector((0.0, 0.05, 0.0)),
                  rot_g=(0.12 * sx, 0.08 * sz, 0.0), ch=0.008)
    # Leftover cantilevered cable cross-arm beam on +X (inner) side near top (y=10.9 m)
    arm_a = _bend_pt(Vector((-0.82, 10.92, 0.0)), 8.20, tilt)
    arm_b = _bend_pt(Vector((+1.55, 10.92, 0.0)), 8.20, tilt)
    b.i_beam("camp_iron", arm_a, arm_b, h=0.22, w=0.14, web_t=0.024, flange_t=0.026)
    # Ceramic/iron insulator pin stubs hanging under top cross-arm
    for ix in (1.18, 1.46):
        ip = _bend_pt(Vector((ix, 10.80, 0.0)), 8.20, tilt)
        b.cyl("camp_plate", ip, ip - Vector((0, 0.28, 0)), 0.065, 0.050, segs=8)
        b.cyl("camp_iron", ip - Vector((0, 0.28, 0)), ip - Vector((0, 0.36, 0)), 0.095, 0.045, segs=8)

    # Flanged vertical steam/boiler pipe clinging to inner leg up to y = 5.4 m (with steel clamps!)
    px, pz = 1.02, -0.58
    pts = [(px, 0.20, pz), (px, 2.20, pz), (px, 4.10, pz), (px, 5.40, pz), (px + 0.42, 5.55, pz)]
    b.pipe_flanged("camp_plate", pts, radius=0.085, flange_r=0.155, bolts=6)
    for cy in (1.70, 3.25, 4.85):
        b.box("camp_iron", (0.28, 0.09, 0.24), (px + 0.08, cy, pz - 0.14), ch=0.008)
    # Reclaimed empty angle-bracket halfway up front face (+Z)
    b.box("camp_plate", (0.48, 0.14, 0.26), (-0.42, 3.85, 1.28), rot_g=(0, 0, 0.06), ch=0.008)

    # Work-lamp cantilevered bracket at y = 7.60 m pointing down & inward (+X, -Y)
    b.angle_iron("camp_iron", (0.98, 7.82, 0.35), (1.72, 7.82, 0.35), leg_w=0.08, thick=0.016)
    b.angle_iron("camp_iron", (0.98, 7.38, 0.35), (1.58, 7.80, 0.35), leg_w=0.06, thick=0.014)


def _build_lamp_shade(root, bent=False):
    pos = _bend_pt(Vector((1.72, 7.60, 0.35)), 8.20, 12.0 if bent else 0.0)
    lb = ca.Builder("lamp_shade", pos)
    # Short vertical pipe nipple anchoring hood straight to the bracket arm at y=7.82
    lb.cyl("camp_iron", pos + Vector((-0.08, 0.25, 0.0)), pos + Vector((0.0, -0.02, 0.0)), 0.045, 0.045, segs=8, smooth=True)
    # Enamel reflector hood tilted inward and downward
    aim = Vector((0.62, -0.78, 0.08)).normalized()
    lb.cyl("camp_iron", pos - aim * 0.12, pos + aim * 0.14, 0.12, 0.34, segs=12, smooth=True)
    lb.cyl("camp_lamp", pos + aim * 0.04, pos + aim * 0.12, 0.11, 0.14, segs=10, smooth=True)
    # Small wire guard ring bars across rim
    lb.cyl("camp_iron", pos + aim * 0.13, pos + aim * 0.16, 0.34, 0.34, segs=12, smooth=False)
    lb.auto_wear(seed=71, skip_slots=("camp_lamp",))
    lb.to_object(parent=root)


def build_pylon(bent=False, render_dir=None):
    ca.reset()
    name = "gate_pylon_bent" if bent else "gate_pylon"
    root = ca.make_root(name)
    b = ca.Builder("pylon_body", (0.0, 0.0, 0.0))
    _build_concrete_foot(b)
    for i in range(3):
        _build_bay(b, i, detail=not bent, bent=bent)
    _build_top_cap_and_details(b, bent=bent)
    b.auto_wear(seed=31 if not bent else 37, oil_pts_g=[((1.02, 1.25, -0.58), 0.7)])
    b.to_object(parent=root)
    _build_lamp_shade(root, bent=bent)

    # Empties (exact names from camp-parts-list.md)
    tilt = 12.0 if bent else 0.0
    ca.make_empty("lamp", _bend_pt(Vector((1.72, 7.52, 0.35)), 8.20, tilt), (0.62, -0.78, 0.08), parent=root)
    ca.make_empty("cable_a", _bend_pt(Vector((1.18, 10.65, 0.0)), 8.20, tilt), (1.0, 0.0, 0.0), parent=root)
    ca.make_empty("cable_b", _bend_pt(Vector((1.46, 10.65, 0.0)), 8.20, tilt), (1.0, 0.0, 0.0), parent=root)
    ca.make_empty("gauge", (1.28, 2.60, 1.28), (0.0, 0.0, 1.0), parent=root)
    ca.make_empty("steam", (1.02, 0.45, -0.58), (0.3, 0.9, -0.2), parent=root)

    # Simple solid collision proxy (thick >= 0.25 m)
    ca.make_colonly(name, [
        ((3.40, 1.40, 3.40), (0.0, 0.40, 0.0), (0, 0, 0)),
        ((2.20, 10.30, 2.20), (0.0, 6.25, 0.0), (0, 0, 0)),
    ], parent=root)

    cap = 6000 if bent else 14000
    ca.build_lods_and_export(name, root, near_cap=cap, skip_decimate=("lamp_shade",))
    if render_dir:
        ca.render_camp_views(name, (0.0, 5.8, 0.0), render_dir, distances=(12.0, 4.0, 1.0),
                             side_deg=20.0, close_target_g=(0.95, 4.75, 0.85), lens=20.0)


def build_gauge(render_dir=None):
    """gate_gauge: 1.1 m across x 0.3 m deep, <= 2,500 tris, brass rim, node `needle`
    with origin on pin (points down-left at zero, rotates 270 deg clockwise)."""
    ca.reset()
    root = ca.make_root("gate_gauge")
    b = ca.Builder("gauge_body", (0.0, 0.0, 0.0))

    # Heavy cast iron rear housing + back mounting ear bracket
    b.cyl("camp_iron", (0.0, 0.0, -0.15), (0.0, 0.0, 0.09), 0.50, 0.50, segs=24, smooth=True)
    b.box("camp_iron", (0.28, 0.22, 0.14), (0.0, -0.52, -0.06), ch=0.012)
    b.cyl("camp_brass", (0.0, -0.72, -0.06), (0.0, -0.46, -0.06), 0.075, 0.075, segs=8)

    # Heavy machined brass bezel rim with 8 hex retaining screws around front perimeter
    segs = 28
    r_in, r_out = 0.455, 0.550
    for k in range(segs):
        a0 = k * math.tau / segs
        a1 = (k + 1) * math.tau / segs
        pts = [
            (math.cos(a0) * r_in, math.sin(a0) * r_in, 0.11),
            (math.cos(a0) * r_out, math.sin(a0) * r_out, 0.11),
            (math.cos(a1) * r_out, math.sin(a1) * r_out, 0.11),
            (math.cos(a1) * r_in, math.sin(a1) * r_in, 0.11),
        ]
        b.plate_poly("camp_brass", pts, thick=0.085, normal_g=(0, 0, 1))
    for k in range(8):
        ang = k * math.tau / 8.0 + math.pi / 8.0
        b.hex_bolt("camp_iron", (math.cos(ang) * 0.502, math.sin(ang) * 0.502, 0.152), (0, 0, 1), r=0.018, h=0.016, washer_r=0.026)

    b.auto_wear(seed=83, skip_slots=())
    b.to_object(parent=root)

    # UV-mapped circular dial face disc using 1K gate_gauge_face.png (plain ticks + red last sixth, no text!)
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    col_layer = bm.loops.layers.float_color.new("Color")
    ring_v = []
    for k in range(32):
        ang = k * math.tau / 32.0
        ring_v.append(bm.verts.new(ca.g(math.cos(ang) * 0.46, math.sin(ang) * 0.46, 0.098)))
    fc = bm.faces.new(ring_v)
    for k, lp in enumerate(fc.loops):
        ang = k * math.tau / 32.0
        lp[uv_layer].uv = (0.5 + math.cos(ang) * 0.48, 0.5 + math.sin(ang) * 0.48)
        lp[col_layer] = (0.0, 0.0, 0.0, 1.0)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    fm = bpy.data.meshes.new("gauge_face")
    bm.to_mesh(fm)
    bm.free()
    fm.materials.append(ca.get_mat("gauge_face", TEX_GAUGE))
    fobj = bpy.data.objects.new("gauge_face", fm)
    bpy.context.scene.collection.objects.link(fobj)
    fobj.parent = root

    # Movable `needle` node: origin strictly on pin (0, 0, 0.125), points down-left (-135 deg from +Y)!
    # Thin tapered pointer + round counterweight disc + 24-segment round brass hub!
    nb = ca.Builder("needle", (0.0, 0.0, 0.125))
    dl = Vector((-math.sin(math.radians(45.0)), -math.cos(math.radians(45.0)), 0.0))
    perp = Vector((-dl.y, dl.x, 0.0))
    c_pin = Vector((0.0, 0.0, 0.125))
    tip = c_pin + dl * 0.405
    tail_end = c_pin - dl * 0.135
    # Thin pointer blade (zero fat wedge!)
    nb.plate_poly("camp_iron", [
        c_pin - dl * 0.095 - perp * 0.011,
        c_pin - dl * 0.095 + perp * 0.011,
        c_pin + dl * 0.030 + perp * 0.014,
        tip + perp * 0.003,
        tip + dl * 0.014,
        tip - perp * 0.003,
        c_pin + dl * 0.030 - perp * 0.014,
    ], thick=0.010, normal_g=(0, 0, 1))
    # Round counterweight disc on tail end
    nb.cyl("camp_iron", tail_end - Vector((0, 0, 0.007)), tail_end + Vector((0, 0, 0.007)), 0.044, 0.044, segs=20, smooth=True)
    # Round 24-segment brass center hub + tiny center pin cap
    nb.cyl("camp_brass", (0.0, 0.0, 0.100), (0.0, 0.0, 0.136), 0.058, 0.054, segs=24, smooth=True)
    nb.cyl("camp_brass", (0.0, 0.0, 0.136), (0.0, 0.0, 0.148), 0.030, 0.024, segs=24, smooth=True)
    nb.auto_wear(seed=89)
    nb.to_object(parent=root)

    # Front glass lens (`gauge_glass`) sitting flush in bezel with lower-edge dust texture (alpha blend!)
    gbm = bmesh.new()
    guv = gbm.loops.layers.uv.new("UVMap")
    gcol = gbm.loops.layers.float_color.new("Color")
    gring = []
    for k in range(32):
        ang = k * math.tau / 32.0
        gring.append(gbm.verts.new(ca.g(math.cos(ang) * 0.456, math.sin(ang) * 0.456, 0.152)))
    gfc = gbm.faces.new(gring)
    for k, lp in enumerate(gfc.loops):
        ang = k * math.tau / 32.0
        lp[guv].uv = (0.5 + math.cos(ang) * 0.495, 0.5 + math.sin(ang) * 0.495)
        lp[gcol] = (0.0, 0.0, 0.0, 1.0)
    bmesh.ops.recalc_face_normals(gbm, faces=gbm.faces[:])
    gm = bpy.data.meshes.new("gauge_glass")
    gbm.to_mesh(gm)
    gbm.free()
    gmat = bpy.data.materials.new("gauge_glass")
    gmat.use_nodes = True
    gmat.surface_render_method = "BLENDED"
    gnt = gmat.node_tree
    gbsdf = gnt.nodes.get("Principled BSDF")
    gbsdf.inputs["Roughness"].default_value = 0.20
    gbsdf.inputs["Metallic"].default_value = 0.0
    gtex = gnt.nodes.new("ShaderNodeTexImage")
    gtex.image = bpy.data.images.load(TEX_GAUGE_GLASS, check_existing=True)
    gnt.links.new(gtex.outputs["Color"], gbsdf.inputs["Base Color"])
    gnt.links.new(gtex.outputs["Alpha"], gbsdf.inputs["Alpha"])
    gm.materials.append(gmat)
    gobj = bpy.data.objects.new("gauge_glass", gm)
    bpy.context.scene.collection.objects.link(gobj)
    gobj.parent = root

    ca.build_lods_and_export("gate_gauge", root, near_cap=2500, skip_decimate=("needle", "gauge_face", "gauge_glass"))
    if render_dir:
        ca.render_camp_views("gate_gauge", (0.0, 0.0, 0.0), render_dir, distances=(4.0, 1.5, 1.0),
                             cam_y_bias=-0.05, side_deg=6.0, ground_y=-0.95)


if __name__ == "__main__":
    rdir = None
    if "--render" in sys.argv:
        rdir = sys.argv[sys.argv.index("--render") + 1]
    build_pylon(bent=False, render_dir=rdir)
    build_pylon(bent=True, render_dir=rdir)
    build_gauge(render_dir=rdir)
