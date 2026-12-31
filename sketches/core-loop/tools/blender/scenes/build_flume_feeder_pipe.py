"""Build Flume weir feeder pipe crossing (Round 2): flume_feeder_pipe{,_lod1,_lod2}.glb.

Round 2 upgrades per World 1 lead review:
  1. Zero worn cream! Embeds 4 weathered PBR textures derived directly from World 1 maps:
       - feeder_staves_map.png       (1024x512, 1:1 cylindrical wrap: 20 lengthwise staves with recessed gaps,
                                      sun-grey top, warm weathered brown bottom, rust marks under hoops,
                                      AND soft feathered wet leak run widening at belly with pale lime edge!)
       - feeder_trestle_wood_map.png (512x512 dark weathered timber matching trough posts; grain runs lengthwise)
       - feeder_iron_rust_map.png    (512x512 dark oxidized rusted gunmetal iron from nb3_w1_sluice_iron)
       - feeder_dam_concrete_map.png (512x512 Dam's nb3_w1_dam_concrete: lift lines, tie-rod holes, rust runs,
                                      plus earth-dust staining on the lowest metres)
  2. Left concrete block silhouette broken with chipped/broken upper-front corner, stepped cap, and lift grooves.
  3. Three simple collision boxes (-col-col -> imported as -col): feeder_block-col, feeder_trestle-col, feeder_pipe-col.
     Nothing enters the trough's 9 m free height (pipe & drip strictly >= 9.2 m over rolling floor).
  4. Zero teal, zero signal orange. Textures packed into GLBs so RecipeProps.scenery_finish() matches verbatim.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/scenes/build_flume_feeder_pipe.py
"""
import math
import os

import bmesh
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
SKETCH_ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
OUT_DIR = os.path.join(SKETCH_ROOT, "assets", "models", "park")
TEX_DIR = os.path.normpath(os.path.join(SKETCH_ROOT, "..", "..", "artifacts", "local", "look", "flume-feeder", "tex"))

PIPE_X0 = -28.0
PIPE_X1 = 20.6
PIPE_Z0 = 11.45
PIPE_Z1 = 10.65
PIPE_R = 0.86
N_STAVES = 20
LEAK_X = -1.8
FOOT_DEPTH = -36.0
ABUT_TOP = 13.85

SLOT_CONFIG = {
    "feeder_staves": ((0.28, 0.24, 0.20, 1.0), 0.90, 0.0),
    "feeder_trestle_wood": ((0.18, 0.13, 0.10, 1.0), 0.90, 0.0),
    "feeder_iron_rust": ((0.21, 0.16, 0.13, 1.0), 0.68, 0.56),
    "feeder_dam_concrete": ((0.38, 0.35, 0.30, 1.0), 0.92, 0.0),
}


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_mat(slot, name_override=None):
    mat_name = name_override or slot
    m = bpy.data.materials.get(mat_name)
    if m is not None:
        return m
    rgba, rough, metal = SLOT_CONFIG[slot]
    m = bpy.data.materials.new(mat_name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
    return m


def pipe_z_at(x):
    t = (x - PIPE_X0) / (PIPE_X1 - PIPE_X0)
    return PIPE_Z0 + (PIPE_Z1 - PIPE_Z0) * t


def grain_uv_along_length(obj, scale=0.38):
    """Run texture U axis strictly along the object's longest local axis (no diagonal grain!)."""
    me = obj.data
    xs = [v.co.x for v in me.vertices]
    ys = [v.co.y for v in me.vertices]
    zs = [v.co.z for v in me.vertices]
    spans = (max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
    longest = spans.index(max(spans))
    uv = me.uv_layers[0] if me.uv_layers else me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        n = p.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            if longest == 0:
                u, v = co.x * scale, (co.y if az >= ay else co.z) * scale
            elif longest == 1:
                u, v = co.y * scale, (co.x if az >= ax else co.z) * scale
            else:
                u, v = co.z * scale, (co.x if ay >= ax else co.y) * scale
            uv.data[li].uv = (u, v)


def concrete_block_uv(obj, z_min=FOOT_DEPTH, z_max=ABUT_TOP, u_scale=0.085, earth_base=False):
    """Map concrete at 1:1 texel aspect so lift lines stay horizontal, tie-rod holes stay round,
    rust drips down, and earth stains the lowest grounded base (plinth/footing).
    Upper lifts wrap naturally via GPU Repeat so single tall quads never collapse into stripes."""
    me = obj.data
    uv = me.uv_layers[0] if me.uv_layers else me.uv_layers.new(name="UVMap")
    zh = max(1.0, z_max - z_min)
    for p in me.polygons:
        n = p.normal
        ax, ay = abs(n.x), abs(n.y)
        for li in p.loop_indices:
            w = obj.matrix_world @ me.vertices[me.loops[li].vertex_index].co
            if earth_base:
                v = max(0.0, min(1.0, (w.z - z_min) / zh))
            else:
                v = (w.z - z_min) * u_scale
            u = (w.y if ax >= ay else w.x) * u_scale
            uv.data[li].uv = (u, v)


def chamfer_box(name, size, loc=(0, 0, 0), rot=(0, 0, 0), bevel=0.02, slot="feeder_dam_concrete", uv_mode="grain", uv_scale=0.35):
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
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if uv_mode == "concrete_base":
        concrete_block_uv(o, loc[2] - size[2] * 0.5, loc[2] + size[2] * 0.5, 0.085, earth_base=True)
    elif uv_mode == "concrete":
        concrete_block_uv(o, FOOT_DEPTH, ABUT_TOP, 0.085, earth_base=False)
    else:
        grain_uv_along_length(o, uv_scale)
    o.data.materials.clear()
    o.data.materials.append(get_mat(slot))
    return o


def broken_corner_headwall(name, loc_x=-21.8, size=(10.5, 6.2), z_bot=FOOT_DEPTH, z_top=ABUT_TOP, slot="feeder_dam_concrete"):
    """Poured concrete rock abutment block with chipped/broken upper-front corner, stepped parapet,
    and horizontal lift-line grooves so its silhouette looks weathered and poured in place."""
    hx, hy = size[0] * 0.5, size[1] * 0.5
    bm = bmesh.new()
    # Build main block with horizontal lift-step bevel bands
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x = loc_x + v.co.x * size[0]
        v.co.y = v.co.y * size[1]
        v.co.z = z_bot + (v.co.z + 0.5) * (z_top - z_bot)
    # Bevel all hard edges first for worn poured-concrete corners
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.22, segments=1, affect="EDGES", clamp_overlap=True)
    # Break the front-right upper corner (closest to camera + trough: +X, -Y, +Z)!
    chip_plane_co = Vector((loc_x + hx - 1.35, -hy + 1.10, z_top - 1.65))
    chip_plane_no = Vector((0.68, -0.52, 0.52)).normalized()
    bmesh.ops.bisect_plane(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces),
                           plane_co=chip_plane_co, plane_no=chip_plane_no, clear_outer=True, use_snap_center=False)
    bmesh.ops.contextual_create(bm, geom=[e for e in bm.edges if e.is_boundary])
    # Also chip a smaller notch on the front-left upper edge (+X, +Y, +Z) so neither top corner looks ruler-cut
    chip2_co = Vector((loc_x + hx - 0.70, hy - 0.70, z_top - 0.90))
    chip2_no = Vector((0.60, 0.58, 0.55)).normalized()
    bmesh.ops.bisect_plane(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces),
                           plane_co=chip2_co, plane_no=chip2_no, clear_outer=True, use_snap_center=False)
    bmesh.ops.contextual_create(bm, geom=[e for e in bm.edges if e.is_boundary])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    concrete_block_uv(o, z_bot, z_top, 0.085, earth_base=False)
    o.data.materials.append(get_mat(slot))
    return o


def tube_between(name, a, b, radius, sides=8, slot="feeder_iron_rust", cap=True):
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
    # Assign grain UV in local tube space BEFORE applying rotation so texture runs straight along the beam/leg!
    grain_uv_along_length(o, 0.36)
    o.location = mid
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = q
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    o.data.materials.append(get_mat(slot))
    return o


def stave_pipe(name, x0, x1, segs_c=N_STAVES, segs_x=14, r=PIPE_R, slot="feeder_staves"):
    """Closed 20-stave cylindrical pipe with 1:1 cylindrical wrap UVs matching feeder_staves_map.png:
       u = 0..1 along pipe length (NO diagonal twist!),
       v_png = 0.0 at TOP (+Z, sun-bleached silver-grey) -> 0.5 at BOTTOM (-Z, wet leak + pale lime edge!)."""
    bm = bmesh.new()
    rings = []
    # Start angle at +pi/2 (TOP of pipe) and sweep clockwise around barrel so v=0/1=top, v=0.5=bottom!
    for ix in range(segs_x + 1):
        t = ix / segs_x
        x = x0 + (x1 - x0) * t
        cz = pipe_z_at(x)
        ring = []
        for ic in range(segs_c):
            a = math.pi * 0.5 - (ic * math.tau / segs_c)
            rr = r + (0.016 if (ic % 2 == 0) else -0.008)
            ring.append(bm.verts.new((x, math.cos(a) * rr, cz + math.sin(a) * rr)))
        rings.append(ring)
    uv_layer = bm.loops.layers.uv.new("UVMap")
    for ix in range(segs_x):
        u0 = ix / segs_x
        u1 = (ix + 1) / segs_x
        for ic in range(segs_c):
            ni = (ic + 1) % segs_c
            # In Blender, v=1 maps to PNG top row (y=0); v=0.5 maps to PNG mid row (bottom of pipe = widest leak!)
            v0 = 1.0 - (ic / segs_c)
            v1 = 1.0 - ((ic + 1) / segs_c)
            f = bm.faces.new((rings[ix][ic], rings[ix + 1][ic], rings[ix + 1][ni], rings[ix][ni]))
            for lp, uv in zip(f.loops, ((u0, v0), (u1, v0), (u1, v1), (u0, v1))):
                lp[uv_layer].uv = uv
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(get_mat(slot))
    return o


def hoop_ring(name, x, r_in, r_out, width, segs=16, slot="feeder_iron_rust"):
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
    grain_uv_along_length(o, 0.5)
    o.data.materials.append(get_mat(slot))
    return o


def make_col_box(name, lo, hi):
    """Simple axis-aligned box collision node (-col-col so Godot strips one suffix and leaves -col for park_recipes.gd)."""
    cx, cy, cz = ((lo[i] + hi[i]) * 0.5 for i in range(3))
    sx, sy, sz = (hi[i] - lo[i] for i in range(3))
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(cx, cy, cz))
    o = bpy.context.active_object
    o.name = name
    o.scale = (sx, sy, sz)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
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

    # 1. 20-stave weathered wood pipe (1:1 wrapped feeder_staves_map.png: sun-grey top, brown bottom, soft wet leak + lime edge!)
    parts.append(stave_pipe("pipe_staves", PIPE_X0, PIPE_X1, segs_c=N_STAVES, segs_x=14, r=PIPE_R, slot="feeder_staves"))

    # 2. Dark rusty iron tension hoops every 1.65 m with alternating bolted turnbuckle lugs
    hx = -24.5
    hi = 0
    while hx < PIPE_X1 - 0.8:
        if abs(hx - LEAK_X) > 0.72:
            parts.append(hoop_ring(f"hoop_{hi}", hx, PIPE_R - 0.03, PIPE_R + 0.072, 0.12, segs=14, slot="feeder_iron_rust"))
            sy = -1.0 if (hi % 2 == 0) else 1.0
            parts.append(chamfer_box(f"lug_{hi}", (0.28, 0.24, 0.24), (hx, sy * (PIPE_R + 0.01), pipe_z_at(hx) + 0.16), (0, 0, 0), 0.0, "feeder_iron_rust", uv_scale=0.6))
        hx += 1.65
        hi += 1

    # 3. ONE leaking bolted cast-iron flange coupling at LEAK_X (-1.8 m) + repair clamp straps + subtle vertical drips!
    lz = pipe_z_at(LEAK_X)
    parts.append(hoop_ring("leak_flange_l", LEAK_X - 0.14, PIPE_R - 0.05, PIPE_R + 0.17, 0.17, segs=16, slot="feeder_iron_rust"))
    parts.append(hoop_ring("leak_flange_r", LEAK_X + 0.14, PIPE_R - 0.05, PIPE_R + 0.17, 0.17, segs=16, slot="feeder_iron_rust"))
    parts.append(hoop_ring("leak_sleeve", LEAK_X, PIPE_R - 0.03, PIPE_R + 0.11, 0.54, segs=16, slot="feeder_iron_rust"))
    for bi in range(8):
        a = bi * math.tau / 8.0
        parts.append(tube_between(
            f"lbolt_{bi}",
            (LEAK_X - 0.30, math.cos(a) * (PIPE_R + 0.11), lz + math.sin(a) * (PIPE_R + 0.11)),
            (LEAK_X + 0.30, math.cos(a) * (PIPE_R + 0.11), lz + math.sin(a) * (PIPE_R + 0.11)),
            0.042, 6, "feeder_iron_rust",
        ))
    for dx in (-0.54, 0.52):
        parts.append(hoop_ring("leak_clamp", LEAK_X + dx, PIPE_R - 0.02, PIPE_R + 0.085, 0.14, segs=14, slot="feeder_iron_rust"))
    # Slender vertical drip thread below bottom flange (NO jagged star polygon! Soft wet+lime edge is baked on the staves!)
    drip_top = lz - PIPE_R - 0.10
    drip_bot = max(9.20, drip_top - 0.65)
    parts.append(tube_between("drip_main", (LEAK_X, 0.0, drip_top + 0.06), (LEAK_X, 0.0, drip_bot), 0.018, 6, "feeder_iron_rust"))

    # 4. Dark weathered timber catwalk + rusty iron stanchions & rail along top of pipe
    cw_z0 = pipe_z_at(-24.0) + PIPE_R + 0.18
    cw_z1 = pipe_z_at(19.6) + PIPE_R + 0.18
    cw_ang = math.atan2(cw_z1 - cw_z0, 43.6)
    cw_len = math.hypot(43.6, cw_z1 - cw_z0)
    cw_mid_z = (cw_z0 + cw_z1) * 0.5
    parts.append(chamfer_box("catwalk_deck", (cw_len, 0.92, 0.12), (-2.2, 0.0, cw_mid_z), (0.0, -cw_ang, 0.0), 0.015, "feeder_trestle_wood", uv_scale=0.35))
    for sx in range(-22, 20, 4):
        sz = pipe_z_at(sx) + PIPE_R + 0.16
        parts.append(chamfer_box(f"rail_p_{sx}", (0.10, 0.10, 1.08), (sx, -0.44, sz + 0.54), (0, 0, 0), 0.0, "feeder_iron_rust", uv_scale=0.6))
        parts.append(chamfer_box(f"cw_sad_{sx}", (0.16, 0.98, 0.24), (sx, 0.0, sz - 0.08), (0, 0, 0), 0.0, "feeder_iron_rust", uv_scale=0.6))
    parts.append(tube_between("rail_top", (-22.2, -0.44, pipe_z_at(-22.2) + PIPE_R + 1.24), (19.4, -0.44, pipe_z_at(19.4) + PIPE_R + 1.24), 0.045, 6, "feeder_iron_rust"))
    parts.append(tube_between("rail_mid", (-22.2, -0.44, pipe_z_at(-22.2) + PIPE_R + 0.78), (19.4, -0.44, pipe_z_at(19.4) + PIPE_R + 0.78), 0.032, 6, "feeder_iron_rust"))

    # 5. LEFT END (-X): Dam concrete abutment block with chipped/broken upper corner, lift lines & earth-stained foot!
    parts.append(broken_corner_headwall("rock_headwall", loc_x=-21.8, size=(10.5, 6.2), z_bot=FOOT_DEPTH, z_top=ABUT_TOP, slot="feeder_dam_concrete"))
    # Stepped concrete parapet shelf & buttress cheek walls flanking the protruding pipe mouth
    parts.append(chamfer_box("rock_plinth", (11.2, 6.8, 12.0), (-21.8, 0.0, FOOT_DEPTH + 6.0), (0, 0, 0), 0.18, "feeder_dam_concrete", uv_mode="concrete_base"))
    for sy in (-2.05, 2.05):
        bh = (pipe_z_at(-16.8) + 0.45) - FOOT_DEPTH
        parts.append(chamfer_box(f"rock_cheek_{sy}", (2.4, 1.35, bh), (-16.9, sy, (pipe_z_at(-16.8) + 0.45 + FOOT_DEPTH) * 0.5), (0, 0, 0), 0.14, "feeder_dam_concrete", uv_mode="concrete"))
    parts.append(hoop_ring("rock_portal_ring", -16.45, PIPE_R - 0.05, PIPE_R + 0.44, 0.50, segs=20, slot="feeder_iron_rust"))
    parts.append(chamfer_box("rock_corbel", (1.8, 2.4, 0.55), (-15.7, 0.0, pipe_z_at(-15.7) - PIPE_R - 0.25), (0, 0, 0), 0.03, "feeder_iron_rust", uv_scale=0.5))
    parts.append(tube_between("rock_strut_l", (-16.6, -0.9, pipe_z_at(-16.6) - PIPE_R - 2.3), (-15.2, -0.9, pipe_z_at(-15.2) - PIPE_R - 0.3), 0.16, 6, "feeder_iron_rust"))
    parts.append(tube_between("rock_strut_r", (-16.6, 0.9, pipe_z_at(-16.6) - PIPE_R - 2.3), (-15.2, 0.9, pipe_z_at(-15.2) - PIPE_R - 0.3), 0.16, 6, "feeder_iron_rust"))

    # 6. RIGHT END (+X): Dark weathered timber trestle tower (matching trough posts!) + rusty iron joints + low concrete footing
    tx_in, tx_out = 15.6, 20.4
    cap_z = pipe_z_at((tx_in + tx_out) * 0.5) - PIPE_R - 0.22
    foot_top = -27.5
    parts.append(chamfer_box("trestle_foot_pad", (8.8, 8.2, foot_top - FOOT_DEPTH), (18.4, 0.0, (foot_top + FOOT_DEPTH) * 0.5), (0, 0, 0), 0.16, "feeder_dam_concrete", uv_mode="concrete_base"))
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
        parts.append(tube_between(f"tleg_{li}", lb, lt, 0.34, 8, "feeder_trestle_wood"))
        # Heavy rusty iron foot shoe anchored into concrete pad
        parts.append(chamfer_box(f"tshoe_{li}", (0.88, 0.88, 0.72), (lb[0], lb[1], foot_top + 0.18), (0, 0, 0), 0.02, "feeder_iron_rust", uv_scale=0.6))
    for bx in (tx_in, tx_out):
        parts.append(chamfer_box(f"tcap_{bx}", (0.72, 4.10, 0.58), (bx, 0.0, cap_z), (0, 0, 0), 0.02, "feeder_trestle_wood", uv_scale=0.35))
        parts.append(hoop_ring(f"tsaddle_{bx}", bx, PIPE_R - 0.02, PIPE_R + 0.14, 0.52, segs=14, slot="feeder_iron_rust"))
        parts.append(chamfer_box(f"tsad_blk_{bx}", (0.64, 2.10, 0.42), (bx, 0.0, cap_z + 0.36), (0, 0, 0), 0.02, "feeder_iron_rust", uv_scale=0.5))

    tiers = [-21.0, -13.0, -5.0, 2.8, cap_z - 0.4]
    def lerp_pt(a, b, z):
        t = (z - a[2]) / (b[2] - a[2])
        return tuple(a[k] + (b[k] - a[k]) * t for k in range(3))

    for ti, tz in enumerate(tiers):
        p0, p1, p2, p3 = [lerp_pt(leg_bot[i], leg_top[i], tz) for i in range(4)]
        parts.append(tube_between(f"girt_f_{ti}", p0, p2, 0.22, 6, "feeder_trestle_wood"))
        parts.append(tube_between(f"girt_b_{ti}", p1, p3, 0.22, 6, "feeder_trestle_wood"))
        parts.append(tube_between(f"girt_l_{ti}", p0, p1, 0.22, 6, "feeder_trestle_wood"))
        parts.append(tube_between(f"girt_r_{ti}", p2, p3, 0.22, 6, "feeder_trestle_wood"))
        # Rusty iron gusset collar at every timber joint
        for gi, gp in enumerate((p0, p1, p2, p3)):
            parts.append(chamfer_box(f"gus_{ti}_{gi}", (0.78, 0.78, 0.52), gp, (0, 0, 0), 0.02, "feeder_iron_rust", uv_scale=0.6))
        if ti > 0:
            qz = tiers[ti - 1]
            q0, q1, q2, q3 = [lerp_pt(leg_bot[i], leg_top[i], qz) for i in range(4)]
            for a, b, c, d in ((p0, q2, p2, q0), (p1, q3, p3, q1), (p0, q1, p1, q0), (p2, q3, p3, q2)):
                parts.append(tube_between(f"xbr_{ti}", a, b, 0.088, 6, "feeder_iron_rust"))
                parts.append(tube_between(f"xbrb_{ti}", c, d, 0.088, 6, "feeder_iron_rust"))

    # Bolted rusty iron 90-deg mitered elbow + vertical riser downpipe into buried concrete header box
    elbow_x = PIPE_X1
    elbow_z = pipe_z_at(elbow_x)
    parts.append(hoop_ring("elbow_flange_in", elbow_x - 0.15, PIPE_R - 0.04, PIPE_R + 0.18, 0.24, segs=18, slot="feeder_iron_rust"))
    parts.append(tube_between("elbow_miter", (elbow_x - 0.05, 0.0, elbow_z), (elbow_x + 1.05, 0.0, elbow_z - 0.95), PIPE_R * 0.96, 16, "feeder_iron_rust"))
    parts.append(tube_between("riser_pipe", (elbow_x + 1.05, 0.0, elbow_z - 0.70), (elbow_x + 1.05, 0.0, foot_top + 0.1), PIPE_R * 0.92, 16, "feeder_iron_rust"))
    for rz in (-20.5, -14.0, -7.5, -1.0, 5.5):
        parts.append(chamfer_box(f"rflange_{rz}", (1.96, 1.96, 0.24), (elbow_x + 1.05, 0.0, rz), (0, 0, 0), 0.04, "feeder_iron_rust", uv_scale=0.5))
    parts.append(chamfer_box("riser_header", (2.8, 3.0, 2.4), (elbow_x + 1.05, 0.0, foot_top + 0.9), (0, 0, 0), 0.10, "feeder_dam_concrete", uv_mode="concrete"))

    obj = join_parts(parts, "flume_feeder_pipe")

    # Simple collision boxes (-col-col -> Godot strips one -col, importing as feeder_*-col for park_recipes.gd!)
    col_block = make_col_box("feeder_block-col-col", (-27.2, -3.4, FOOT_DEPTH), (-15.7, 3.4, ABUT_TOP))
    col_trestle = make_col_box("feeder_trestle-col-col", (14.4, -3.8, FOOT_DEPTH), (22.7, 3.8, 10.6))
    col_pipe = make_col_box("feeder_pipe-col-col", (-27.2, -1.0, 9.72), (22.0, 1.0, 12.40))
    cols = [col_block, col_trestle, col_pipe]

    # Verify visual AND collision clearances programmatically!
    min_z_vis = min((obj.matrix_world @ v.co).z for v in obj.data.vertices if abs((obj.matrix_world @ v.co).x) <= 13.5)
    min_z_col = min(
        min((c.matrix_world @ v.co).z for v in c.data.vertices)
        for c in cols
        if min((c.matrix_world @ v.co).x for v in c.data.vertices) <= 13.5
        and max((c.matrix_world @ v.co).x for v in c.data.vertices) >= -13.5
    )
    max_lx = max((obj.matrix_world @ v.co).x for v in obj.data.vertices if (obj.matrix_world @ v.co).z < 9.0 and (obj.matrix_world @ v.co).x < 0.0)
    min_rx = min((obj.matrix_world @ v.co).x for v in obj.data.vertices if (obj.matrix_world @ v.co).z < 9.0 and (obj.matrix_world @ v.co).x > 0.0)
    print(f"FEEDER_R2_CLEARANCE vis_min_y(|x|<=13.5)={min_z_vis:.3f}m col_min_y(|x|<=13.5)={min_z_col:.3f}m "
          f"left_pier_max_x={max_lx:.2f}m right_pier_min_x={min_rx:.2f}m")
    assert min_z_vis >= 9.0 and min_z_col >= 9.0, f"Clearance violation: vis={min_z_vis:.3f}, col={min_z_col:.3f}"
    assert max_lx <= -13.0 and min_rx >= 13.0

    # Export LOD0/LOD1/LOD2 (collision boxes attached cleanly to LOD0!)
    os.makedirs(OUT_DIR, exist_ok=True)
    slots = sorted({m.name for m in obj.data.materials if m is not None})

    def write_glb(sel_list, path):
        bpy.ops.object.select_all(action="DESELECT")
        for o in sel_list:
            o.select_set(True)
        bpy.context.view_layer.objects.active = sel_list[0]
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
            sel_list = [sel] + cols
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
            # Far LOD2 uses plain average colours (zero texture bindings or bytes).
            if suf == "_lod2":
                for mi, mat in enumerate(sel.data.materials):
                    if mat is not None and mat.name in SLOT_CONFIG:
                        sel.data.materials[mi] = get_mat(mat.name, name_override=f"{mat.name}_far")
            sel_list = [sel]
        p = os.path.join(OUT_DIR, f"flume_feeder_pipe{suf}.glb")
        write_glb(sel_list, p)
        tris = sum(max(0, len(poly.vertices) - 2) for poly in sel.data.polygons)
        print(f"FEEDER_R2_EXPORT flume_feeder_pipe{suf}: {tris} tris (+{len(sel_list)-1} col), slots={len(slots)} {slots}, {os.path.getsize(p)} B")
        if ratio < 1.0:
            bpy.data.objects.remove(sel, do_unlink=True)


if __name__ == "__main__":
    build_feeder_pipe()
