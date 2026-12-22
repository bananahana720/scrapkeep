"""Build the Flume weir feeder pipe crossing (flume_feeder_pipe + _lod1/_lod2).

Replaces the floating-looking anchor_timber posts (weir_trestles) visually over weir_trough
near (-330, -548.5) with a grounded, weathered wood-stave hydraulic feeder pipe crossing
from the north-east rock cliff bank (-X) to a tall braced timber-and-iron trestle pier (+X).

Contract (Godot frame: +Y up, +X across trough from rock bank to trestle, +Z along trough):
  Blender (x, y, z) -> Godot (x, z, -y)
  - Origin = trough rolling floor centerline (at [-330.0, -548.5], y = 100.9 in park_flume.json).
  - Clearance OVER trough (|X| <= 13.5 m): EVERY vertex (including leaking flange & drip tip)
    stays >= +9.0 m above the rolling floor (target belly >= +9.7 m, drip tip >= +9.1 m).
  - Side clearance: trough inner R=7 m + 1 m flat = ±8 m rim. Rock abutment inner face at
    X = -16.5 m (8.5 m clear of rim). Trestle innermost leg at X = +15.0 m (7.0 m clear of rim).
  - Both ends visibly carried & grounded: rock portal headwall + concrete thrust block (-X)
    extending down to -36 m into the cliff; 4-leg battered timber-and-iron trestle tower (+X)
    with concrete footings extending down to -36 m into the canyon slope, plus bolted 45° elbow
    & vertical riser downpipe into a buried header box.
  - Zero teal (player colour), zero signal orange/red. 4 standard World 1 PBR slots:
    trough_staves, sluice_iron, concrete, flat_paint (dark glossy wet seepage & drip streak).

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/scenes/build_flume_feeder_pipe.py
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
SKETCH_ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
OUT_DIR = os.path.join(SKETCH_ROOT, "assets", "models", "park")

MAT_DEFS = {
    "feeder_staves": (0.40, 0.33, 0.26, 1.0, 0.88, 0.0),    # weathered grey-brown wood staves
    "feeder_iron": (0.21, 0.14, 0.11, 1.0, 0.64, 0.60),      # dark oxidized rusted iron (no pale cream!)
    "feeder_concrete": (0.47, 0.41, 0.35, 1.0, 0.92, 0.0),   # weathered canyon sandstone-concrete
    "feeder_wet_leak": (0.05, 0.06, 0.06, 1.0, 0.08, 0.08),  # dark glossy wet seepage & drips (zero teal!)
}

# Crossing geometry (Blender Z = Godot Y height above rolling floor)
PIPE_X0 = -28.0   # buried inside rock cliff headwall (-X)
PIPE_X1 = 20.6    # reaches trestle saddle elbow (+X)
PIPE_Z0 = 11.45   # centerline at rock bank
PIPE_Z1 = 10.65   # centerline at trestle elbow (~0.95 deg downhill grade)
PIPE_R = 0.86     # 1.72 m outer diameter stave conduit
LEAK_X = -1.8     # slightly off-center right in front of the ball's camera!
FOOT_DEPTH = -36.0  # deep grounding into cliff wall & canyon slope (floor=100.9 -> 64.9 m)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_mat(slot):
    m = bpy.data.materials.get(slot)
    if m is None:
        r, g, b, a, rough, metal = MAT_DEFS[slot]
        m = bpy.data.materials.new(slot)
        m.use_nodes = True
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (r, g, b, a)
            bsdf.inputs["Roughness"].default_value = rough
            bsdf.inputs["Metallic"].default_value = metal
    return m


def pipe_z_at(x):
    t = (x - PIPE_X0) / (PIPE_X1 - PIPE_X0)
    return PIPE_Z0 + (PIPE_Z1 - PIPE_Z0) * t


def box_uv(obj, scale=0.45):
    me = obj.data
    uv = me.uv_layers[0] if me.uv_layers else me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        n = p.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            if ax >= ay and ax >= az:
                uv.data[li].uv = (co.y * scale, co.z * scale)
            elif ay >= az:
                uv.data[li].uv = (co.x * scale, co.z * scale)
            else:
                uv.data[li].uv = (co.x * scale, co.y * scale)


def chamfer_box(name, size, loc=(0, 0, 0), rot=(0, 0, 0), bevel=0.02, slot="feeder_concrete", uv_scale=0.35):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0.0:
        mod = o.modifiers.new("Bev", "BEVEL")
        mod.width = bevel
        mod.segments = 1
        bpy.ops.object.modifier_apply(modifier=mod.name)
    box_uv(o, uv_scale)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    o.data.materials.clear()
    o.data.materials.append(get_mat(slot))
    return o


def tube_between(name, a, b, radius, sides=8, slot="feeder_iron", cap=True):
    va, vb = Vector(a), Vector(b)
    d = vb - va
    length = d.length
    if length < 1e-4:
        return None
    mid = (va + vb) * 0.5
    q = Vector((0, 0, 1)).rotation_difference(d.normalized())
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=cap, cap_tris=False, segments=sides, radius1=radius, radius2=radius, depth=length)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.location = mid
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = q
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    box_uv(o, 0.5)
    o.data.materials.append(get_mat(slot))
    return o


def stave_pipe(name, x0, x1, segs_c=18, segs_x=10, r=PIPE_R, slot="feeder_staves"):
    """Closed cylindrical wood-stave pipe aligned along X with straight axial staves (zero diagonal twist!)
    and subtle per-stave weathered plank tone + underside weathering via vertex color."""
    bm = bmesh.new()
    rings = []
    for ix in range(segs_x + 1):
        t = ix / segs_x
        x = x0 + (x1 - x0) * t
        cz = pipe_z_at(x)
        ring = []
        for ic in range(segs_c):
            a = ic * math.tau / segs_c
            rr = r + (0.014 if (ic % 2 == 0) else -0.008)
            ring.append(bm.verts.new((x, math.cos(a) * rr, cz + math.sin(a) * rr)))
        rings.append(ring)
    uv_layer = bm.loops.layers.uv.new("UVMap")
    col_layer = bm.loops.layers.color.new("Color")
    for ix in range(segs_x):
        v0 = (ix / segs_x) * 8.0
        v1 = ((ix + 1) / segs_x) * 8.0
        for ic in range(segs_c):
            ni = (ic + 1) % segs_c
            u0 = (ic / segs_c) * 3.0
            u1 = ((ic + 1) / segs_c) * 3.0
            a = (ic + 0.5) * math.tau / segs_c
            # Straight plank-to-plank tone variation + darker weathered belly underneath
            plank = 0.80 + 0.24 * (((ic * 7 + 3) % 5) / 4.0)
            belly = 0.72 + 0.28 * (0.5 + 0.5 * math.sin(a))
            k = plank * belly
            f = bm.faces.new((rings[ix][ic], rings[ix + 1][ic], rings[ix + 1][ni], rings[ix][ni]))
            for lp, uv in zip(f.loops, ((u0, v0), (u0, v1), (u1, v1), (u1, v0))):
                lp[uv_layer].uv = uv
                lp[col_layer] = (k, k * 0.96, k * 0.90, 1.0)
    f0 = bm.faces.new(list(reversed(rings[0])))
    f1 = bm.faces.new(rings[-1])
    for f in (f0, f1):
        for lp in f.loops:
            lp[col_layer] = (0.72, 0.68, 0.62, 1.0)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(get_mat(slot))
    return o


def hoop_ring(name, x, r_in, r_out, width, segs=16, slot="feeder_iron"):
    bm = bmesh.new()
    cz = pipe_z_at(x)
    hx = width * 0.5
    ro_l, ro_r, ri_l, ri_r = [], [], [], []
    for i in range(segs):
        a = i * math.tau / segs
        ca, sa = math.cos(a), math.sin(a)
        ro_l.append(bm.verts.new((x - hx, ca * r_out, cz + sa * r_out)))
        ro_r.append(bm.verts.new((x + hx, ca * r_out, cz + sa * r_out)))
        ri_l.append(bm.verts.new((x - hx, ca * r_in, cz + sa * r_in)))
        ri_r.append(bm.verts.new((x + hx, ca * r_in, cz + sa * r_in)))
    for i in range(segs):
        ni = (i + 1) % segs
        bm.faces.new((ro_l[i], ro_r[i], ro_r[ni], ro_l[ni]))
        bm.faces.new((ri_r[i], ri_l[i], ri_l[ni], ri_r[ni]))
        bm.faces.new((ro_l[ni], ri_l[ni], ri_l[i], ro_l[i]))
        bm.faces.new((ro_r[i], ri_r[i], ri_r[ni], ro_r[ni]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    box_uv(o, 0.8)
    o.data.materials.append(get_mat(slot))
    return o


def wet_leak_streak(name, x_center):
    """Organic scalloped wet seepage streak wrapping beneath the leaking flange (zero hard box edges!)
    with vertical drip tongues tapering along the belly."""
    bm = bmesh.new()
    cz = pipe_z_at(x_center)
    segs_a = 16
    nx = 9
    rings_o, rings_i = [], []
    # Scalloped multi-finger organic profile along X relative to leaking flange
    for ix in range(nx):
        u = (ix / (nx - 1)) * 2.0 - 1.0  # -1..+1
        x = x_center + u * 1.45
        env = math.exp(-(u / 0.58) ** 2)
        finger = 0.72 + 0.28 * math.sin(u * 9.5 + 0.6)
        half_deg = max(8.0, 92.0 * env * finger)
        ro, ri = [], []
        for ia in range(segs_a + 1):
            t_a = (ia / segs_a - 0.5) * 2.0
            a = math.radians(-90.0 + t_a * half_deg)
            # Taper thickness softly into stave surface at edges
            edge_t = max(0.0, 1.0 - abs(t_a) ** 2) * max(0.0, 1.0 - u * u)
            rr_o = PIPE_R + 0.012 + 0.022 * edge_t
            rr_i = PIPE_R - 0.018
            ca, sa = math.cos(a), math.sin(a)
            ro.append(bm.verts.new((x, ca * rr_o, cz + sa * rr_o)))
            ri.append(bm.verts.new((x, ca * rr_i, cz + sa * rr_i)))
        rings_o.append(ro)
        rings_i.append(ri)
    for ix in range(nx - 1):
        for ia in range(segs_a):
            bm.faces.new((rings_o[ix][ia], rings_o[ix + 1][ia], rings_o[ix + 1][ia + 1], rings_o[ix][ia + 1]))
            bm.faces.new((rings_i[ix][ia + 1], rings_i[ix + 1][ia + 1], rings_i[ix + 1][ia], rings_i[ix][ia]))
        bm.faces.new((rings_o[ix][0], rings_i[ix][0], rings_i[ix + 1][0], rings_o[ix + 1][0]))
        bm.faces.new((rings_i[ix][-1], rings_o[ix][-1], rings_o[ix + 1][-1], rings_i[ix + 1][-1]))
    for ia in range(segs_a):
        bm.faces.new((rings_i[0][ia], rings_o[0][ia], rings_o[0][ia + 1], rings_i[0][ia + 1]))
        bm.faces.new((rings_o[-1][ia], rings_i[-1][ia], rings_i[-1][ia + 1], rings_o[-1][ia + 1]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    box_uv(o, 1.0)
    o.data.materials.append(get_mat("feeder_wet_leak"))
    return o


def join_parts(objs, name):
    objs = [o for o in objs if o is not None]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    res = bpy.context.active_object
    res.name = name
    return res


def build_feeder_pipe():
    reset_scene()
    parts = []

    # 1. Main wood-stave conduit spanning continuously from rock headwall (-28 m) to trestle elbow (+20.6 m).
    parts.append(stave_pipe("pipe_staves", PIPE_X0, PIPE_X1, segs_c=16, segs_x=10, r=PIPE_R, slot="feeder_staves"))

    # 2. Dark iron tension hoops every 1.65 m with bolted turnbuckle lugs alternating side!
    hx = -24.5
    hi = 0
    while hx < PIPE_X1 - 0.8:
        if abs(hx - LEAK_X) > 0.72:
            parts.append(hoop_ring(f"hoop_{hi}", hx, PIPE_R - 0.03, PIPE_R + 0.072, 0.12, segs=14, slot="feeder_iron"))
            # Turnbuckle saddle lug seated firmly into the hoop so LOD2 never detaches it
            sy = -1.0 if (hi % 2 == 0) else 1.0
            parts.append(chamfer_box(f"lug_{hi}", (0.28, 0.24, 0.24), (hx, sy * (PIPE_R + 0.01), pipe_z_at(hx) + 0.16), (0, 0, 0), 0.0, "feeder_iron"))
        hx += 1.65
        hi += 1

    # 3. ONE leaking bolted cast-iron flange coupling at LEAK_X (-1.8 m) + weathered clamp repair bands + wet streak!
    lz = pipe_z_at(LEAK_X)
    parts.append(hoop_ring("leak_flange_l", LEAK_X - 0.14, PIPE_R - 0.05, PIPE_R + 0.17, 0.17, segs=16, slot="feeder_iron"))
    parts.append(hoop_ring("leak_flange_r", LEAK_X + 0.14, PIPE_R - 0.05, PIPE_R + 0.17, 0.17, segs=16, slot="feeder_iron"))
    parts.append(hoop_ring("leak_sleeve", LEAK_X, PIPE_R - 0.03, PIPE_R + 0.11, 0.56, segs=16, slot="feeder_iron"))
    # 8 hex bolts around the leaking flange collar
    for bi in range(8):
        a = bi * math.tau / 8.0
        parts.append(tube_between(
            f"lbolt_{bi}",
            (LEAK_X - 0.30, math.cos(a) * (PIPE_R + 0.11), lz + math.sin(a) * (PIPE_R + 0.11)),
            (LEAK_X + 0.30, math.cos(a) * (PIPE_R + 0.11), lz + math.sin(a) * (PIPE_R + 0.11)),
            0.042, 6, "feeder_iron",
        ))
    # Two emergency crew clamp straps flanking the leaking seam
    for dx in (-0.54, 0.52):
        parts.append(hoop_ring("leak_clamp", LEAK_X + dx, PIPE_R - 0.02, PIPE_R + 0.085, 0.14, segs=14, slot="feeder_iron"))
    # Organic scalloped wet seepage band + slender vertical drip streams (strictly >= +9.10 m above rolling floor!)
    parts.append(wet_leak_streak("leak_wet_band", LEAK_X))
    drip_top = lz - PIPE_R - 0.05
    drip_bot = max(9.14, drip_top - 0.85)  # strictly >= 9.0 m!
    for dx, dy, db in ((0.0, 0.0, drip_bot), (-0.12, 0.06, drip_bot + 0.34), (0.14, -0.05, drip_bot + 0.48)):
        parts.append(tube_between(f"drip_{dx:.2f}", (LEAK_X + dx, dy, drip_top + 0.04), (LEAK_X + dx, dy, db), 0.022 if dx == 0.0 else 0.015, 6, "feeder_wet_leak"))
    # Glossy teardrop bead at the tip of the main drip stream
    parts.append(tube_between("drip_tip", (LEAK_X, 0.0, drip_bot + 0.09), (LEAK_X, 0.0, drip_bot - 0.02), 0.036, 6, "feeder_wet_leak"))

    # 4. Timber maintenance catwalk + iron stanchions + single top rail along the feeder pipe!
    cw_z0 = pipe_z_at(-24.0) + PIPE_R + 0.18
    cw_z1 = pipe_z_at(19.6) + PIPE_R + 0.18
    cw_ang = math.atan2(cw_z1 - cw_z0, 43.6)
    cw_len = math.hypot(43.6, cw_z1 - cw_z0)
    cw_mid_z = (cw_z0 + cw_z1) * 0.5
    parts.append(chamfer_box("catwalk_deck", (cw_len, 0.92, 0.12), (-2.2, 0.0, cw_mid_z), (0.0, -cw_ang, 0.0), 0.015, "feeder_staves"))
    # Iron handrail posts & top rail on front (-Y Blender / +Z Godot) edge
    for sx in range(-22, 20, 4):
        sz = pipe_z_at(sx) + PIPE_R + 0.16
        parts.append(chamfer_box(f"rail_p_{sx}", (0.10, 0.10, 1.08), (sx, -0.44, sz + 0.54), (0, 0, 0), 0.0, "feeder_iron"))
        # Saddle bracket tying catwalk down onto pipe
        parts.append(chamfer_box(f"cw_sad_{sx}", (0.16, 0.98, 0.24), (sx, 0.0, sz - 0.08), (0, 0, 0), 0.0, "feeder_iron"))
    parts.append(tube_between("rail_top", (-22.2, -0.44, pipe_z_at(-22.2) + PIPE_R + 1.24), (19.4, -0.44, pipe_z_at(19.4) + PIPE_R + 1.24), 0.045, 6, "feeder_iron"))
    parts.append(tube_between("rail_mid", (-22.2, -0.44, pipe_z_at(-22.2) + PIPE_R + 0.78), (19.4, -0.44, pipe_z_at(19.4) + PIPE_R + 0.78), 0.032, 6, "feeder_iron"))

    # 5. LEFT END (-X): Massive concrete rock abutment, portal collar & thrust block (inner face at -16.5 m -> 8.5 m clear of rim!)
    abut_top = pipe_z_at(-19.5) + 2.65
    abut_h = abut_top - FOOT_DEPTH
    abut_cz = (abut_top + FOOT_DEPTH) * 0.5
    parts.append(chamfer_box("rock_headwall", (10.5, 6.2, abut_h), (-21.8, 0.0, abut_cz), (0, 0, 0), 0.12, "feeder_concrete", uv_scale=0.18))
    # Stepped front buttress cheek walls flanking the protruding pipe mouth (-16.6 m)
    for sy in (-2.0, 2.0):
        bh = (pipe_z_at(-16.8) + 0.35) - FOOT_DEPTH
        parts.append(chamfer_box(f"rock_cheek_{sy}", (2.4, 1.35, bh), (-16.9, sy, (pipe_z_at(-16.8) + 0.35 + FOOT_DEPTH) * 0.5), (0, 0, 0), 0.08, "feeder_concrete", uv_scale=0.22))
    # Heavy cast-iron rock portal wall flange ring where the pipe emerges from concrete!
    parts.append(hoop_ring("rock_portal_ring", -16.45, PIPE_R - 0.05, PIPE_R + 0.42, 0.48, segs=24, slot="feeder_iron"))
    # Cantilevered iron saddle bracket just outside the headwall (at X=-15.6, still 7.6 m clear of rim!)
    parts.append(chamfer_box("rock_corbel", (1.8, 2.4, 0.55), (-15.7, 0.0, pipe_z_at(-15.7) - PIPE_R - 0.25), (0, 0, 0), 0.03, "feeder_iron"))
    parts.append(tube_between("rock_strut_l", (-16.6, -0.9, pipe_z_at(-16.6) - PIPE_R - 2.3), (-15.2, -0.9, pipe_z_at(-15.2) - PIPE_R - 0.3), 0.16, 6, "feeder_iron"))
    parts.append(tube_between("rock_strut_r", (-16.6, 0.9, pipe_z_at(-16.6) - PIPE_R - 2.3), (-15.2, 0.9, pipe_z_at(-15.2) - PIPE_R - 0.3), 0.16, 6, "feeder_iron"))

    # 6. RIGHT END (+X): Tall braced timber-and-iron trestle tower + 45° elbow + vertical riser downpipe!
    # Innermost leg top face at X >= +15.2 m (7.2 m clear of trough rim!).
    tx_in, tx_out = 15.6, 20.4
    cap_z = pipe_z_at((tx_in + tx_out) * 0.5) - PIPE_R - 0.22
    # Concrete footing block sinking deep into canyon slope (y = 68 m -> local Z = -32.9 m, goes to -36 m!)
    foot_top = -18.0
    foot_h = foot_top - FOOT_DEPTH
    parts.append(chamfer_box("trestle_foot_pad", (8.2, 7.6, foot_h), (18.4, 0.0, (foot_top + FOOT_DEPTH) * 0.5), (0, 0, 0), 0.12, "feeder_concrete", uv_scale=0.18))
    # 4 heavy battered timber tower legs rising from footing up to cradle cap beams
    leg_bot = (
        (tx_in + 0.0, -2.65, foot_top - 0.5),
        (tx_in + 0.0, 2.65, foot_top - 0.5),
        (tx_out + 1.4, -2.65, foot_top - 0.5),
        (tx_out + 1.4, 2.65, foot_top - 0.5),
    )
    leg_top = (
        (tx_in, -1.65, cap_z),
        (tx_in, 1.65, cap_z),
        (tx_out, -1.65, cap_z),
        (tx_out, 1.65, cap_z),
    )
    for li, (lb, lt) in enumerate(zip(leg_bot, leg_top)):
        parts.append(tube_between(f"tleg_{li}", lb, lt, 0.34, 8, "feeder_staves"))
    # 6. Trestle timber cap beams + iron pipe cradle saddles supporting the stave barrel
    for bx in (tx_in, tx_out):
        parts.append(chamfer_box(f"tcap_{bx}", (0.72, 4.10, 0.58), (bx, 0.0, cap_z), (0, 0, 0), 0.02, "feeder_staves"))
        parts.append(hoop_ring(f"tsaddle_{bx}", bx, PIPE_R - 0.02, PIPE_R + 0.14, 0.52, segs=14, slot="feeder_iron"))
        parts.append(chamfer_box(f"tsad_blk_{bx}", (0.64, 2.10, 0.42), (bx, 0.0, cap_z + 0.36), (0, 0, 0), 0.02, "feeder_iron"))
    # Horizontal timber girts + bolted iron X-bracing rods every tier from footing up to cap!
    tiers = [-12.0, -4.5, 2.8, cap_z - 0.4]
    def lerp_pt(a, b, z):
        t = (z - a[2]) / (b[2] - a[2])
        return tuple(a[k] + (b[k] - a[k]) * t for k in range(3))

    for ti, tz in enumerate(tiers):
        p0, p1, p2, p3 = [lerp_pt(leg_bot[i], leg_top[i], tz) for i in range(4)]
        parts.append(tube_between(f"girt_f_{ti}", p0, p2, 0.22, 6, "feeder_staves"))
        parts.append(tube_between(f"girt_b_{ti}", p1, p3, 0.22, 6, "feeder_staves"))
        parts.append(tube_between(f"girt_l_{ti}", p0, p1, 0.22, 6, "feeder_staves"))
        parts.append(tube_between(f"girt_r_{ti}", p2, p3, 0.22, 6, "feeder_staves"))
        if ti > 0:
            qz = tiers[ti - 1]
            q0, q1, q2, q3 = [lerp_pt(leg_bot[i], leg_top[i], qz) for i in range(4)]
            # X-bracing tie rods on all 4 tower faces
            for a, b, c, d in ((p0, q2, p2, q0), (p1, q3, p3, q1), (p0, q1, p1, q0), (p2, q3, p3, q2)):
                parts.append(tube_between(f"xbr_{ti}", a, b, 0.085, 6, "feeder_iron"))
                parts.append(tube_between(f"xbrb_{ti}", c, d, 0.085, 6, "feeder_iron"))

    # Bolted cast-iron 90-deg mitered elbow + vertical riser downpipe into the trestle footing header!
    elbow_x = PIPE_X1
    elbow_z = pipe_z_at(elbow_x)
    parts.append(hoop_ring("elbow_flange_in", elbow_x - 0.15, PIPE_R - 0.04, PIPE_R + 0.18, 0.24, segs=22, slot="feeder_iron"))
    parts.append(tube_between("elbow_miter", (elbow_x - 0.05, 0.0, elbow_z), (elbow_x + 1.05, 0.0, elbow_z - 0.95), PIPE_R * 0.96, 18, "feeder_iron"))
    parts.append(tube_between("riser_pipe", (elbow_x + 1.05, 0.0, elbow_z - 0.70), (elbow_x + 1.05, 0.0, foot_top + 0.1), PIPE_R * 0.92, 18, "feeder_iron"))
    # Flanged collars down the vertical iron riser pipe
    for rz in (-14.0, -7.5, -1.0, 5.5):
        parts.append(chamfer_box(f"rflange_{rz}", (1.96, 1.96, 0.24), (elbow_x + 1.05, 0.0, rz), (0, 0, 0), 0.04, "feeder_iron"))
    # Buried concrete elbow saddle box at top of riser footing
    parts.append(chamfer_box("riser_header", (2.8, 3.0, 2.4), (elbow_x + 1.05, 0.0, foot_top + 0.9), (0, 0, 0), 0.08, "feeder_concrete", uv_scale=0.22))

    obj = join_parts(parts, "flume_feeder_pipe")

    # Verify clearance contract programmatically!
    min_z_over_trough = 999.0
    max_inner_x_low = -999.0
    min_outer_x_low = 999.0
    for v in obj.data.vertices:
        w = obj.matrix_world @ v.co
        if abs(w.x) <= 13.5:
            min_z_over_trough = min(min_z_over_trough, w.z)
        if w.z < 9.0:
            if w.x < 0.0:
                max_inner_x_low = max(max_inner_x_low, w.x)
            else:
                min_outer_x_low = min(min_outer_x_low, w.x)
    print(f"FEEDER_CLEARANCE min_y_over_trough(|x|<=13.5)={min_z_over_trough:.3f}m (req >= 9.000m) "
          f"left_pier_max_x={max_inner_x_low:.2f}m (rim=-8.0m) right_pier_min_x={min_outer_x_low:.2f}m (rim=+8.0m)")
    assert min_z_over_trough >= 9.0, f"Clearance violation: {min_z_over_trough:.3f} < 9.0 m"
    assert max_inner_x_low <= -13.0, f"Left pier too close: {max_inner_x_low:.2f}"
    assert min_outer_x_low >= 13.0, f"Right pier too close: {min_outer_x_low:.2f}"

    # Export LOD0/LOD1/LOD2 into assets/models/park/
    os.makedirs(OUT_DIR, exist_ok=True)
    slots = sorted({m.name for m in obj.data.materials if m is not None})

    def write_glb(sel, path):
        bpy.ops.object.select_all(action="DESELECT")
        sel.select_set(True)
        bpy.context.view_layer.objects.active = sel
        bpy.ops.export_scene.gltf(
            filepath=path,
            export_format="GLB",
            use_selection=True,
            export_apply=False,
            export_texcoords=True,
            export_normals=True,
            export_materials="EXPORT",
            export_yup=True,
        )

    for suf, ratio in (("", 1.0), ("_lod1", 0.50), ("_lod2", 0.28)):
        if ratio >= 1.0:
            sel = obj
        else:
            sel = obj.copy()
            sel.data = obj.data.copy()
            bpy.context.collection.objects.link(sel)
            mod = sel.modifiers.new("Dec", "DECIMATE")
            mod.ratio = ratio
            bpy.ops.object.select_all(action="DESELECT")
            sel.select_set(True)
            bpy.context.view_layer.objects.active = sel
            bpy.ops.object.modifier_apply(modifier=mod.name)
        p = os.path.join(OUT_DIR, f"flume_feeder_pipe{suf}.glb")
        write_glb(sel, p)
        tris = sum(max(0, len(poly.vertices) - 2) for poly in sel.data.polygons)
        print(f"FEEDER_EXPORT flume_feeder_pipe{suf}: {tris} tris, slots={len(slots)} {slots}, {os.path.getsize(p)} B")
        if ratio < 1.0:
            bpy.data.objects.remove(sel, do_unlink=True)


if __name__ == "__main__":
    build_feeder_pipe()
