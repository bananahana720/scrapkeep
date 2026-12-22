"""Camp Part A #4: table_kit (ending's 2.4x scale exception!)

EXACT sizes from camp-parts-list.md (ending's 2.4x scale — Camp scales down to 2/3):
  - `table_top.glb`     12.4 x 0.26 x 1.65 m: old sluice gate frame, steel ribs downward,
                        three worn planks 0.52 m wide with 0.03 m gaps, cast spoked guide
                        wheel still mounted on +X end!
  - `table_trestle.glb` 0.50 x 1.24 x 1.90 m: heavy square timber trestle with angled
                        braces and forged iron dogs (top at 1.24 m -> 1.24 + 0.26 = 1.50 m!).
  - `seat_rail.glb`     4.60 x 1.14 x 0.60 m (<= 900 tris): railway rail head-up on two cut
                        sleepers with a sitting plank on top.
  - `seat_drum.glb`     0.90 x 1.14 x 0.90 m (<= 700 tris): flanged timber cable reel on end.
  - `table_ware.glb`    (<= 3,500 tris, 2.4x size, cup ~0.28 m high): ONE GLB with separate
                        nodes `kettle` (spout +X, empty `steam`), `pan`, `cup_a`,
                        `cup_b` (upside down), `bowl`, `lantern`, `bread_board`, `tin`.

Run:
  nice -n 10 /Applications/Blender.app/Contents/MacOS/Blender -b \
      -P sketches/core-loop/tools/blender/camp/table_kit.py
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import _camp_parts_a as ca  # noqa: E402
from mathutils import Vector  # noqa: E402


def build_table_top():
    ca.reset()
    root = ca.make_root("table_top")
    b = ca.Builder("table_top_body", (0.0, 0.0, 0.0))

    # Origin at ground/bottom of sluice gate deck (y in [0.0, 0.26]).
    # Length 12.4 m along X, width 1.65 m along Z.
    # Riveted steel perimeter angle frame + downward ribs!
    for sz in (-0.80, 0.80):
        b.angle_iron("camp_iron", (-6.20, 0.14, sz), (6.20, 0.14, sz), leg_w=0.14, thick=0.024, rot_deg=90 if sz > 0 else 0)
        b.rivet_row("camp_plate", (-5.95, 0.08, sz + (0.04 if sz > 0 else -0.04)), (5.95, 0.08, sz + (0.04 if sz > 0 else -0.04)),
                    (0, 0, 1 if sz > 0 else -1), 16, r=0.020, h=0.016, segs=4)
    # End steel caps
    for sx in (-6.20, 6.20):
        b.box("camp_iron", (0.10, 0.18, 1.64), (sx, 0.09, 0.0), ch=0.01)
    # Downward riveted steel sluice gate plate + 7 cross ribs underneath!
    b.box("camp_plate", (12.30, 0.06, 1.56), (0.0, 0.14, 0.0))
    for rx in (-5.40, -3.60, -1.80, 0.0, 1.80, 3.60, 5.40):
        b.i_beam("camp_iron", (rx, 0.06, -0.78), (rx, 0.06, 0.78), h=0.12, w=0.12, web_t=0.022, flange_t=0.020)

    # Three worn planks: EXACTLY 0.52 m wide with 0.03 m gaps (0.52*3 + 0.03*2 = 1.62 m -> top at y=0.26 m!)
    for p_idx, pz in enumerate((-0.55, 0.0, 0.55)):
        # Subtle worn seam/bow split per plank
        tilt = (p_idx - 1) * 0.002
        b.box("camp_plank", (12.38, 0.09, 0.52), (0.0, 0.215, pz), rot_g=(tilt, 0.0, 0.0), ch=0.012)
        # Flush carriage bolts securing planks down through sluice plate at each trestle bay
        for bx in (-4.8, -1.6, 1.6, 4.8):
            b.hex_bolt("camp_worn", (bx, 0.258, pz - 0.18), (0, 1, 0), r=0.020, h=0.014, washer_r=0.034)
            b.hex_bolt("camp_worn", (bx, 0.258, pz + 0.18), (0, 1, 0), r=0.020, h=0.014, washer_r=0.034)

    # One cast spoked sluice guide wheel still mounted on the +X end!
    b.box("camp_iron", (0.28, 0.14, 0.34), (6.30, 0.11, 0.0), ch=0.012)
    b.cyl("camp_worn", (6.20, 0.11, 0.0), (6.52, 0.11, 0.0), 0.055, 0.055, segs=12, smooth=True)
    # 16-segment rim + 4 spokes + cast hub
    segs = 16
    r_w = 0.26
    for k in range(segs):
        a0 = k * math.tau / segs
        a1 = (k + 1) * math.tau / segs
        b.cyl("camp_iron", (6.50, 0.11 + math.cos(a0) * r_w, math.sin(a0) * r_w),
              (6.50, 0.11 + math.cos(a1) * r_w, math.sin(a1) * r_w), 0.034, 0.034, segs=8, smooth=True)
    for k in range(4):
        ang = k * math.tau / 4.0 + 0.3
        b.cyl("camp_iron", (6.50, 0.11, 0.0), (6.50, 0.11 + math.cos(ang) * r_w, math.sin(ang) * r_w), 0.026, 0.022, segs=6)
    b.cyl("camp_iron", (6.44, 0.11, 0.0), (6.56, 0.11, 0.0), 0.085, 0.085, segs=14, smooth=True)

    b.auto_wear(seed=61, oil_pts_g=[((6.48, 0.11, 0.0), 0.45)])
    b.to_object(parent=root)
    ca.make_colonly("table_top", [((12.40, 0.28, 1.65), (0.0, 0.13, 0.0), (0, 0, 0))], parent=root)
    ca.build_lods_and_export("table_top", root, near_cap=4500, lod2_min_diag=0.35)


def build_table_trestle():
    ca.reset()
    root = ca.make_root("table_trestle")
    b = ca.Builder("trestle_body", (0.0, 0.0, 0.0))

    # 0.50 x 1.24 x 1.90 m (buried -0.30 m feet! Top strictly at y = 1.24 m!)
    b.box("camp_timber", (0.34, 0.22, 1.72), (0.0, 1.13, 0.0), ch=0.016)  # top beam (top=1.24)
    b.box("camp_timber", (0.30, 0.20, 1.90), (0.0, -0.05, 0.0), ch=0.016)  # ground sill (reaches -0.15..-0.30)
    for sz in (-1.0, 1.0):
        # Slightly battered square legs + iron dog staples at top and sill!
        b.box("camp_timber", (0.24, 1.48, 0.24), (0.0, 0.44, sz * 0.62), rot_g=(sz * 0.08, 0.0, 0.0), ch=0.014)
        # Iron dogs / corner strap brackets gripping leg to beam
        b.box("camp_iron", (0.38, 0.14, 0.30), (0.0, 1.10, sz * 0.58), ch=0.008)
        b.box("camp_iron", (0.34, 0.14, 0.30), (0.0, 0.06, sz * 0.66), ch=0.008)
        for sx in (-0.195, 0.195):
            b.hex_bolt("camp_worn", (sx, 1.10, sz * 0.58), (1 if sx > 0 else -1, 0, 0), r=0.022, h=0.022, washer_r=0.036)
        # Diagonal knee brace
        b.box("camp_timber", (0.14, 0.62, 0.14), (0.0, 0.86, sz * 0.36), rot_g=(-sz * 0.68, 0.0, 0.0), ch=0.01)
    # Cross tie bar
    b.box("camp_timber", (0.18, 0.16, 1.24), (0.0, 0.48, 0.0), ch=0.01)

    b.auto_wear(seed=67)
    b.to_object(parent=root)
    ca.make_colonly("table_trestle", [((0.46, 1.30, 1.88), (0.0, 0.60, 0.0), (0, 0, 0))], parent=root)
    ca.build_lods_and_export("table_trestle", root, near_cap=1600, lod2_min_diag=0.30)


def build_seat_rail():
    ca.reset()
    root = ca.make_root("seat_rail")
    b = ca.Builder("seat_rail_body", (0.0, 0.0, 0.0))

    # 4.60 x 1.14 x 0.60 m (<= 900 tris): rail laid head-up on two cut sleeper stacks + top sitting plank!
    for sx in (-1.55, 1.55):
        # Two stacked cut sleeper blocks buried to -0.25 m
        b.box("camp_timber", (0.48, 0.62, 0.60), (sx, 0.08, 0.0), rot_g=(0.0, 0.02 * sx, 0.0), ch=0.018)
        b.box("camp_timber", (0.44, 0.56, 0.56), (sx, 0.62, 0.0), rot_g=(0.0, -0.015 * sx, 0.0), ch=0.016)
        # Iron dog clamping rail base onto sleeper
        b.box("camp_iron", (0.50, 0.06, 0.40), (sx, 0.90, 0.0), ch=0.006)
    # Length of railway rail head-up spanning sleepers (y in [0.90..1.05])
    pts_rail = [
        (-0.10, 0.00), (0.10, 0.00), (0.10, 0.028), (0.036, 0.042),
        (0.028, 0.11), (0.066, 0.125), (0.066, 0.158), (-0.066, 0.158),
        (-0.066, 0.125), (-0.028, 0.11), (-0.036, 0.042), (-0.10, 0.028),
    ]
    b.prism_profile("camp_worn", pts_rail, (-2.28, 0.90, 0.0), (2.28, 0.90, 0.0), up_hint_g=(0, 1, 0))
    # Wide weathered sitting plank on top (top strictly at y = 1.14 m!)
    b.box("camp_plank", (4.60, 0.085, 0.54), (0.0, 1.097, 0.0), ch=0.012)
    for sx in (-1.55, 1.55):
        for sz in (-0.16, 0.16):
            b.hex_bolt("camp_iron", (sx, 1.14, sz), (0, 1, 0), r=0.020, h=0.014, washer_r=0.032)

    b.auto_wear(seed=73)
    b.to_object(parent=root)
    ca.make_colonly("seat_rail", [((4.60, 1.16, 0.58), (0.0, 0.56, 0.0), (0, 0, 0))], parent=root)
    ca.build_lods_and_export("seat_rail", root, near_cap=900, lod2_min_diag=0.30)


def build_seat_drum():
    ca.reset()
    root = ca.make_root("seat_drum")
    b = ca.Builder("seat_drum_body", (0.0, 0.0, 0.0))

    # 0.90 x 1.14 x 0.90 m (<= 700 tris): flanged timber cable reel standing on end!
    # Bottom flange (buried slightly to -0.10 m)
    b.cyl("camp_timber", (0.0, -0.08, 0.0), (0.0, 0.14, 0.0), 0.45, 0.45, segs=18, smooth=False)
    # Central barrel drum wrapped in old iron band
    b.cyl("camp_plank", (0.0, 0.14, 0.0), (0.0, 1.00, 0.0), 0.28, 0.28, segs=16, smooth=True)
    b.cyl("camp_iron", (0.0, 0.48, 0.0), (0.0, 0.62, 0.0), 0.295, 0.295, segs=16, smooth=True)
    # Top seating flange (top strictly at y = 1.14 m!)
    b.cyl("camp_timber", (0.0, 1.00, 0.0), (0.0, 1.14, 0.0), 0.45, 0.44, segs=18, smooth=False)
    # Center iron bore sleeve + 4 through-bolt nuts recessed slightly on top
    b.cyl("camp_iron", (0.0, 1.12, 0.0), (0.0, 1.15, 0.0), 0.095, 0.095, segs=12, smooth=True)
    for k in range(4):
        ang = k * math.tau / 4.0 + 0.4
        b.hex_bolt("camp_worn", (math.cos(ang) * 0.21, 1.14, math.sin(ang) * 0.21), (0, 1, 0), r=0.022, h=0.014, washer_r=0.036)
    # Rim iron strap hoop around top flange edge
    b.cyl("camp_plate", (0.0, 1.03, 0.0), (0.0, 1.11, 0.0), 0.458, 0.458, segs=18, smooth=True)

    b.auto_wear(seed=79)
    b.to_object(parent=root)
    ca.make_colonly("seat_drum", [((0.88, 1.16, 0.88), (0.0, 0.56, 0.0), (0, 0, 0))], parent=root)
    ca.build_lods_and_export("seat_drum", root, near_cap=700, lod2_min_diag=0.25)


def build_table_ware():
    """ONE GLB with separate nodes at ending's 2.4x size (cup = 0.28 m high), <= 3,500 tris."""
    ca.reset()
    root = ca.make_root("table_ware")

    # 1. `kettle`: spout pointing +X, empty `steam` at spout tip!
    kpos = (-1.10, 0.0, 0.0)
    kb = ca.Builder("kettle", kpos)
    kx, _, kz = kpos
    kb.cyl("camp_worn", (kx, 0.0, kz), (kx, 0.14, kz), 0.24, 0.26, segs=14, smooth=True)
    kb.cyl("camp_plate", (kx, 0.14, kz), (kx, 0.34, kz), 0.26, 0.19, segs=14, smooth=True)
    kb.cyl("camp_worn", (kx, 0.34, kz), (kx, 0.39, kz), 0.16, 0.15, segs=14, smooth=True)
    kb.cyl("camp_iron", (kx, 0.39, kz), (kx, 0.45, kz), 0.045, 0.055, segs=10)  # lid knob
    # Spout angled cleanly to +X!
    kb.cyl("camp_worn", (kx + 0.20, 0.16, kz), (kx + 0.42, 0.34, kz), 0.055, 0.032, segs=10, smooth=True)
    # Bail handle arch over top
    kb.swept_tube("camp_iron", [
        (kx, 0.32, kz - 0.19), (kx, 0.56, kz - 0.13), (kx, 0.62, kz), (kx, 0.56, kz + 0.13), (kx, 0.32, kz + 0.19)
    ], radius=0.018, segs=6)
    kb.auto_wear(seed=11)
    kobj = kb.to_object(parent=root)
    ca.make_empty("steam", (kx + 0.44, 0.37, kz), (0.55, 0.84, 0.0), parent=kobj)

    # 2. `pan`: cast iron skillet with long handle
    ppos = (-0.42, 0.0, 0.12)
    pb = ca.Builder("pan", ppos)
    px, _, pz = ppos
    pb.cyl("camp_iron", (px, 0.0, pz), (px, 0.11, pz), 0.28, 0.32, segs=16, smooth=True)
    pb.cyl("camp_worn", (px, 0.03, pz), (px, 0.095, pz), 0.24, 0.27, segs=16, smooth=True)
    pb.box("camp_iron", (0.44, 0.032, 0.068), (px + 0.48, 0.115, pz), rot_g=(0.0, 0.0, 0.12), ch=0.008)
    pb.auto_wear(seed=13)
    pb.to_object(parent=root)

    # 3. `cup_a`: enamel mug upright (0.28 m high!)
    cpos = (0.26, 0.0, -0.10)
    cb = ca.Builder("cup_a", cpos)
    cx, _, cz = cpos
    cb.cyl("camp_worn", (cx, 0.0, cz), (cx, 0.26, cz), 0.115, 0.122, segs=14, smooth=True)
    cb.cyl("camp_iron", (cx, 0.255, cz), (cx, 0.28, cz), 0.130, 0.130, segs=14, smooth=True)
    cb.swept_tube("camp_iron", [
        (cx + 0.11, 0.21, cz), (cx + 0.19, 0.19, cz), (cx + 0.20, 0.10, cz), (cx + 0.11, 0.07, cz)
    ], radius=0.018, segs=6)
    cb.auto_wear(seed=19)
    cb.to_object(parent=root)

    # 4. `cup_b`: enamel mug UPSIDE DOWN (0.28 m high!)
    c2pos = (0.64, 0.0, 0.14)
    c2b = ca.Builder("cup_b", c2pos)
    c2x, _, c2z = c2pos
    c2b.cyl("camp_plate", (c2x, 0.02, c2z), (c2x, 0.28, c2z), 0.122, 0.115, segs=14, smooth=True)
    c2b.cyl("camp_iron", (c2x, 0.0, c2z), (c2x, 0.025, c2z), 0.130, 0.130, segs=14, smooth=True)
    c2b.swept_tube("camp_iron", [
        (c2x - 0.11, 0.07, c2z), (c2x - 0.19, 0.09, c2z), (c2x - 0.20, 0.18, c2z), (c2x - 0.11, 0.21, c2z)
    ], radius=0.018, segs=6)
    c2b.auto_wear(seed=23)
    c2b.to_object(parent=root)

    # 5. `bowl`: enamel soup bowl
    bpos = (1.08, 0.0, -0.06)
    bb = ca.Builder("bowl", bpos)
    bx, _, bz = bpos
    bb.cyl("camp_worn", (bx, 0.0, bz), (bx, 0.16, bz), 0.14, 0.25, segs=14, smooth=True)
    bb.cyl("camp_iron", (bx, 0.155, bz), (bx, 0.18, bz), 0.26, 0.26, segs=14, smooth=True)
    bb.auto_wear(seed=29)
    bb.to_object(parent=root)

    # 6. `lantern`: storm hurricane lantern with visible flame core + warm sooty glass globe!
    lpos = (1.58, 0.0, 0.08)
    lb = ca.Builder("lantern", lpos)
    lx, _, lz = lpos
    lb.cyl("camp_iron", (lx, 0.0, lz), (lx, 0.14, lz), 0.17, 0.15, segs=14, smooth=True)  # fuel font
    # Brass wick burner cone + warm glowing teardrop flame right inside the glass!
    lb.cyl("camp_iron", (lx, 0.14, lz), (lx, 0.185, lz), 0.062, 0.042, segs=10, smooth=True)
    lb.cyl("camp_ember", (lx, 0.185, lz), (lx, 0.255, lz), 0.032, 0.044, segs=10, smooth=True)
    lb.cyl("camp_ember", (lx, 0.255, lz), (lx, 0.315, lz), 0.044, 0.010, segs=10, smooth=True)
    lb.cyl("camp_iron", (lx, 0.42, lz), (lx, 0.56, lz), 0.145, 0.09, segs=14, smooth=True)  # hood
    for sa in (0.0, math.pi):
        lb.cyl("camp_iron", (lx + math.cos(sa) * 0.15, 0.12, lz + math.sin(sa) * 0.15),
               (lx + math.cos(sa) * 0.13, 0.48, lz + math.sin(sa) * 0.13), 0.018, 0.018, segs=6)
    lb.swept_tube("camp_iron", [
        (lx - 0.13, 0.46, lz), (lx - 0.11, 0.66, lz), (lx, 0.72, lz), (lx + 0.11, 0.66, lz), (lx + 0.13, 0.46, lz)
    ], radius=0.014, segs=5)
    lb.auto_wear(seed=31, skip_slots=("camp_ember",))
    lobj = lb.to_object(parent=root)

    # Separate translucent bulged glass chimney (`lantern_glass`) so flame reads behind warm sooty glass!
    import bmesh as _bm, bpy as _bpy
    gbm = _bm.new()
    guv = gbm.loops.layers.uv.new("UVMap")
    gcol = gbm.loops.layers.float_color.new("Color")
    prof = [(0.145, 0.088), (0.20, 0.112), (0.28, 0.124), (0.36, 0.112), (0.425, 0.094)]
    nsegs = 16
    rings = []
    for py, pr in prof:
        ring = []
        for k in range(nsegs):
            a = k * math.tau / nsegs
            ring.append(gbm.verts.new(ca.g(math.cos(a) * pr, py, math.sin(a) * pr)))
        rings.append(ring)
    for j in range(len(rings) - 1):
        v0 = j / float(len(rings) - 1)
        v1 = (j + 1) / float(len(rings) - 1)
        for k in range(nsegs):
            kn = (k + 1) % nsegs
            fc = gbm.faces.new((rings[j][k], rings[j][kn], rings[j + 1][kn], rings[j + 1][k]))
            fc.smooth = True
            u0 = k / float(nsegs)
            u1 = (k + 1) / float(nsegs)
            uvs = ((u0, v0), (u1, v0), (u1, v1), (u0, v1))
            for lp, uv in zip(fc.loops, uvs):
                lp[guv].uv = uv
                lp[gcol] = (0.0, 0.0, 0.0, 1.0)
    _bm.ops.recalc_face_normals(gbm, faces=gbm.faces[:])
    gm = _bpy.data.meshes.new("lantern_glass")
    gbm.to_mesh(gm)
    gbm.free()
    gmat = _bpy.data.materials.new("lantern_glass")
    gmat.use_nodes = True
    gmat.surface_render_method = "BLENDED"
    gnt = gmat.node_tree
    gbsdf = gnt.nodes.get("Principled BSDF")
    gbsdf.inputs["Roughness"].default_value = 0.25
    gbsdf.inputs["Metallic"].default_value = 0.0
    gtex = gnt.nodes.new("ShaderNodeTexImage")
    gtex.image = _bpy.data.images.load(os.path.join(ca.SKETCH, "assets", "textures", "camp", "lantern_glass.png"), check_existing=True)
    gnt.links.new(gtex.outputs["Color"], gbsdf.inputs["Base Color"])
    gnt.links.new(gtex.outputs["Alpha"], gbsdf.inputs["Alpha"])
    gm.materials.append(gmat)
    gobj = _bpy.data.objects.new("lantern_glass", gm)
    gobj.location = (0.0, 0.0, 0.0)
    _bpy.context.scene.collection.objects.link(gobj)
    gobj.parent = lobj

    # 7. `bread_board`: thick bevelled plank cutting board with handle hole end
    bbpos = (-1.75, 0.0, 0.06)
    brb = ca.Builder("bread_board", bbpos)
    brb.box("camp_new_plank", (0.56, 0.055, 0.36), (bbpos[0], 0.028, bbpos[2]), ch=0.012)
    brb.box("camp_new_plank", (0.18, 0.048, 0.12), (bbpos[0] - 0.34, 0.025, bbpos[2]), ch=0.010)
    brb.auto_wear(seed=37)
    brb.to_object(parent=root)

    # 8. `tin`: crimped cylindrical food tin with ridge rings
    tpos = (-2.20, 0.0, -0.06)
    tb = ca.Builder("tin", tpos)
    tx, _, tz = tpos
    tb.cyl("camp_plate", (tx, 0.0, tz), (tx, 0.24, tz), 0.11, 0.11, segs=14, smooth=True)
    for ry in (0.04, 0.12, 0.20):
        tb.cyl("camp_worn", (tx, ry, tz), (tx, ry + 0.018, tz), 0.116, 0.116, segs=14, smooth=True)
    tb.auto_wear(seed=41)
    tb.to_object(parent=root)

    ca.build_lods_and_export("table_ware", root, near_cap=3500, lod2_min_diag=0.14)


if __name__ == "__main__":
    build_table_top()
    build_table_trestle()
    build_seat_rail()
    build_seat_drum()
    build_table_ware()
