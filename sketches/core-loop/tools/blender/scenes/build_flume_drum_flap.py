"""Build Drum East Exit Fish-Belly Flap Gate (Fischbauchklappe) — TRUE 3.2 m size:
  1. drum_flap_leaf{,_lod1,_lod2}.glb       - 8.5 m wide x 3.2 m long curved steel fish-belly flap leaf
  2. drum_flap_leaf_torn{,_lod1,_lod2}.glb  - same leaf bent & torn open by water (end state, >=6.1 m clear)
  3. drum_flap_sill{,_lod1,_lod2}.glb       - 8.5 m concrete weir sill with recessed slot, 3 hinges,
                                              and articulated child node `Sill_hydraulic_arm`

Coordinate contract (Godot, metres, +Y up):
  - X: along the 51 m gate (6 bays x 8.5 m: -4.25..+4.25 per module). Zero posts anywhere in the 51 m.
  - Hinge line pivot = exact (0, 0, 0), axis X.
  - At rotation.x = 0 deg (open / flat):
      Leaf extends along Godot -Z (0 to -3.2 m; Blender +Y 0 to +3.2 m).
      Upper face profile exact (dist_from_hinge, height):
        (0.0, 0.016), (0.8, -0.05), (1.6, -0.064), (2.4, -0.05), (3.2, 0.016).
      Rubber edge seals span +-4.25 m (0 cm gap between adjacent leaves; steel-to-steel gap = 3.0 cm).
  - At rotation.x = 68 deg (closed, leaning away from drum):
      Upper edge rises to ~2.97 m above hinge line, seen cleanly against the sky with bold heavy lip & ribs.
  - Sill articulated arm node: `Sill_hydraulic_arm`, pivot at Godot (0.0, -0.82, -2.95), axis X.
    Tucked completely beneath y=0 when flat (retracted 1.61 m); extends to 2.62 m at 68 deg to meet
    the leaf's underside clevis at Godot (0.0, -0.62, -1.35) in leaf-local space.
  - Shared textures (zero embedded duplicate PNGs!):
      flap_steel & flap_concrete resolve via material_slots.gd -> assets/textures/scenes/drum_flap/*.webp.
      flap_rubber is plain matte dark rubber (0 textures). All _lod2 GLBs use plain average colours.
  - Colliders authored as `-col-col` so Godot strips one suffix and leaves `-col` for park_recipes.gd.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/scenes/build_flume_drum_flap.py
"""
import math
import os
import sys

import bmesh
import bpy

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import pair_slots

HERE = os.path.dirname(os.path.abspath(__file__))
SKETCH_ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
OUT_DIR = os.environ.get("DRUM_FLAP_OUT_DIR", os.path.join(SKETCH_ROOT, "assets", "models", "park"))

BAY_W = 8.50
STEEL_W = 8.44          # 6 cm total rubber-filled seam (3 cm each side), rubber fills exact +-4.25 m!
LEAF_LEN = 3.20         # Exact new length: hinge (y=0) to crest tip (y=+3.20 Blender == z=-3.20 Godot)
FACE_PTS = (
    (0.0, 0.016),
    (0.8, -0.050),
    (1.6, -0.064),
    (2.4, -0.050),
    (3.2, 0.016),
)
COLLIDER_THICK = 0.34   # Exact collision thickness matching flume_gate.gd
BELLY_DEPTH = 0.60      # Deep muscular fish-belly underside thickness below y=0 (heavy river gate!)
HINGE_XS = (-3.40, 0.0, 3.40)

# Exact hydraulic arm fixing points (Godot Y-up, -Z out of drum):
FOOT_G = (0.0, -0.82, -2.95)   # On sill (Blender: (0.0, 2.95, -0.82))
EYE_G = (0.0, -0.62, -1.35)    # On leaf underside (Blender: (0.0, 1.35, -0.62))

SLOT_DEFS = {
    "flap_steel": ((0.30, 0.30, 0.29, 1.0), 0.68, 0.42),
    "flap_rubber": ((0.065, 0.068, 0.072, 1.0), 0.94, 0.0),
    "flap_concrete": ((0.32, 0.30, 0.28, 1.0), 0.90, 0.0),
}


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_mat(slot, name_override=None):
    nm = name_override or slot
    m = bpy.data.materials.get(nm)
    if m is not None:
        return m
    rgba, rough, metal = SLOT_DEFS[slot]
    m = bpy.data.materials.new(nm)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = rgba
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
    return m


def top_z(y):
    """Exact piecewise-linear profile matching flume_gate.gd FACE points."""
    yc = max(0.0, min(LEAF_LEN, y))
    for i in range(len(FACE_PTS) - 1):
        y0, z0 = FACE_PTS[i]
        y1, z1 = FACE_PTS[i + 1]
        if yc <= y1 or i == len(FACE_PTS) - 2:
            t = (yc - y0) / max(y1 - y0, 1e-6)
            return z0 + (z1 - z0) * t
    return FACE_PTS[-1][1]


def bot_z(y):
    """Heavy convex fish-belly underside; thick upper lip (0.22 m) reads solid against the sky!"""
    t = max(0.0, min(1.0, y / LEAF_LEN))
    belly = math.sin(math.pi * (t ** 0.88)) ** 0.90
    edge_t = 0.28 * (1.0 - t) + 0.22 * t
    return top_z(y) - edge_t - (BELLY_DEPTH - edge_t + 0.02) * belly


def _box_uv(obj, scale=0.22):
    me = obj.data
    uv = me.uv_layers[0] if me.uv_layers else me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        n = p.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            if az >= ax and az >= ay:
                u, v = co.x * scale, co.y * scale
            elif ax >= ay:
                u, v = co.y * scale, co.z * scale
            else:
                u, v = co.x * scale, co.z * scale
            uv.data[li].uv = (u, v)


def _add_box(bm, cx, cy, cz, sx, sy, sz, mat_idx=0):
    res = bmesh.ops.create_cube(bm, size=1.0)
    verts = res["verts"]
    for v in verts:
        v.co.x = cx + v.co.x * sx
        v.co.y = cy + v.co.y * sy
        v.co.z = cz + v.co.z * sz
    for f in bm.faces:
        if all(v in verts for v in f.verts):
            f.material_index = mat_idx
    return verts


def _add_cyl(bm, cx, cy, cz, radius, length, segs=10, axis="X", mat_idx=0):
    res = bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs, radius1=radius, radius2=radius, depth=length
    )
    verts = res["verts"]
    for v in verts:
        x, y, z = v.co.x, v.co.y, v.co.z
        if axis == "X":
            v.co.x, v.co.y, v.co.z = cx + z, cy + y, cz - x
        elif axis == "Y":
            v.co.x, v.co.y, v.co.z = cx + x, cy + z, cz + y
        else:
            v.co.x, v.co.y, v.co.z = cx + x, cy + y, cz + z
    for f in bm.faces:
        if all(v in verts for v in f.verts):
            f.material_index = mat_idx
    return verts


def build_leaf_mesh(name, segs_x=16, segs_y=12):
    """Heavy true-scale 8.5 m x 3.2 m fish-belly steel leaf with rubber edge seals and real-size details."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    top_grid = []
    bot_grid = []
    for iy in range(segs_y + 1):
        ty = iy / segs_y
        y = ty * LEAF_LEN
        zt = top_z(y)
        zb = bot_z(y)
        row_t, row_b = [], []
        for ix in range(segs_x + 1):
            tx = ix / segs_x
            x = -STEEL_W * 0.5 + tx * STEEL_W
            row_t.append(bm.verts.new((x, y, zt)))
            row_b.append(bm.verts.new((x, y, zb)))
        top_grid.append(row_t)
        bot_grid.append(row_b)

    def assign_uv(face, uvs):
        for lp, uv in zip(face.loops, uvs):
            lp[uv_layer].uv = uv

    # Top rolling face (drum-facing when raised): v=1 at crest, v=0 at hinge
    for iy in range(segs_y):
        v0, v1 = iy / segs_y, (iy + 1) / segs_y
        for ix in range(segs_x):
            u0, u1 = ix / segs_x, (ix + 1) / segs_x
            f = bm.faces.new((top_grid[iy][ix], top_grid[iy][ix + 1], top_grid[iy + 1][ix + 1], top_grid[iy + 1][ix]))
            f.material_index = 0
            f.smooth = True
            assign_uv(f, ((u0, v0), (u1, v0), (u1, v1), (u0, v1)))

    # Bottom convex fish-belly face
    for iy in range(segs_y):
        v0, v1 = iy / segs_y, (iy + 1) / segs_y
        for ix in range(segs_x):
            u0, u1 = ix / segs_x, (ix + 1) / segs_x
            f = bm.faces.new((bot_grid[iy][ix + 1], bot_grid[iy][ix], bot_grid[iy + 1][ix], bot_grid[iy + 1][ix + 1]))
            f.material_index = 0
            f.smooth = True
            assign_uv(f, ((u1, v0), (u0, v0), (u0, v1), (u1, v1)))

    # Side, hinge, and thick upper crest caps
    for iy in range(segs_y):
        v0, v1 = iy / segs_y, (iy + 1) / segs_y
        fl = bm.faces.new((bot_grid[iy][0], top_grid[iy][0], top_grid[iy + 1][0], bot_grid[iy + 1][0]))
        fl.material_index = 0; assign_uv(fl, ((0.0, v0), (0.05, v0), (0.05, v1), (0.0, v1)))
        fr = bm.faces.new((top_grid[iy][segs_x], bot_grid[iy][segs_x], bot_grid[iy + 1][segs_x], top_grid[iy + 1][segs_x]))
        fr.material_index = 0; assign_uv(fr, ((0.95, v0), (1.0, v0), (1.0, v1), (0.95, v1)))
    for ix in range(segs_x):
        u0, u1 = ix / segs_x, (ix + 1) / segs_x
        fh = bm.faces.new((bot_grid[0][ix], bot_grid[0][ix + 1], top_grid[0][ix + 1], top_grid[0][ix]))
        fh.material_index = 0; assign_uv(fh, ((u0, 0.0), (u1, 0.0), (u1, 0.08), (u0, 0.08)))
        fc = bm.faces.new((top_grid[segs_y][ix], top_grid[segs_y][ix + 1], bot_grid[segs_y][ix + 1], bot_grid[segs_y][ix]))
        fc.material_index = 0; assign_uv(fc, ((u0, 0.96), (u1, 0.96), (u1, 1.0), (u0, 1.0)))

    # Real-size heavy crest bullnose flange tucked completely below top_z (zero seam cutting across rolling face!)
    # Plus heavy underside nappe-breaker ribs + proud outer-crest rivet bolts visible against the sky at 68 deg!
    _add_box(bm, 0.0, LEAF_LEN - 0.16, -0.19, STEEL_W - 0.04, 0.30, 0.24, mat_idx=0)
    for lx in (-3.40, -1.70, 0.0, 1.70, 3.40):
        _add_box(bm, lx, LEAF_LEN - 0.36, -0.24, 0.16, 0.62, 0.22, mat_idx=0)
    for rx_i in range(13):
        rx = -3.90 + rx_i * 0.65
        _add_cyl(bm, rx, LEAF_LEN + 0.025, -0.10, 0.052, 0.08, segs=6, axis="Y", mat_idx=0)
    # Continuous dark heavy rim flange right along the crest top lip edge (slightly thicker outline against sky!)
    _add_box(bm, 0.0, LEAF_LEN + 0.005, -0.09, STEEL_W - 0.02, 0.06, 0.20, mat_idx=0)

    # Three real-size steel hinge knuckles under the hinge line (0, 0, 0)
    for hx in HINGE_XS:
        _add_cyl(bm, hx, 0.0, -0.14, 0.14, 0.42, segs=10, axis="X", mat_idx=0)

    # Real-size hydraulic trunnion clevis lug on convex fish-belly underside at EYE_G -> Blender (0, 1.35, -0.62)
    ex, ey_g, ez_g = EYE_G
    ey_b, ez_b = -ez_g, ey_g
    hull_b = bot_z(ey_b)
    lug_cz = (hull_b + ez_b) * 0.5 + 0.04
    for dx in (-0.20, 0.20):
        _add_box(bm, ex + dx, ey_b, lug_cz, 0.09, 0.44, max(0.28, abs(hull_b - ez_b) + 0.28), mat_idx=0)
    _add_cyl(bm, ex, ey_b, ez_b, 0.085, 0.56, segs=8, axis="X", mat_idx=0)

    # DRAW 2 (flap_rubber): Smooth continuous dark matte rubber edge seals hugging the fish-belly curve (+-4.25 m!)
    for sx in (-1.0, 1.0):
        x_in = sx * (STEEL_W * 0.5 - 0.015)
        x_out = sx * (BAY_W * 0.5)
        tl_r, tr_r, bl_r, br_r = [], [], [], []
        for iy in range(segs_y + 1):
            y = (iy / segs_y) * LEAF_LEN
            zt = top_z(y) - 0.015
            zb = bot_z(y) + 0.025
            tl_r.append(bm.verts.new((x_in, y, zt)))
            tr_r.append(bm.verts.new((x_out, y, zt)))
            bl_r.append(bm.verts.new((x_in, y, zb)))
            br_r.append(bm.verts.new((x_out, y, zb)))
        for iy in range(segs_y):
            fs = [
                bm.faces.new((tl_r[iy], tr_r[iy], tr_r[iy + 1], tl_r[iy + 1])),
                bm.faces.new((br_r[iy], bl_r[iy], bl_r[iy + 1], br_r[iy + 1])),
                bm.faces.new((bl_r[iy], tl_r[iy], tl_r[iy + 1], bl_r[iy + 1])),
                bm.faces.new((tr_r[iy], br_r[iy], br_r[iy + 1], tr_r[iy + 1])),
            ]
            for f in fs:
                f.material_index = 1
        fc0 = bm.faces.new((bl_r[0], br_r[0], tr_r[0], tl_r[0]))
        fc1 = bm.faces.new((tl_r[-1], tr_r[-1], br_r[-1], bl_r[-1]))
        fc0.material_index = 1
        fc1.material_index = 1
    # Hinge wiper rubber lip tucked flush below y=0
    _add_box(bm, 0.0, 0.05, -0.06, STEEL_W, 0.10, 0.14, mat_idx=1)

    # Ensure every closed shell (hull, rubber ribbons, rivets, knuckles, lug) has outward normals!
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    seen = set()
    for f0 in bm.faces:
        if f0 in seen:
            continue
        stack = [f0]
        comp = []
        seen.add(f0)
        while stack:
            f = stack.pop()
            comp.append(f)
            for e in f.edges:
                for nf in e.link_faces:
                    if nf not in seen:
                        seen.add(nf)
                        stack.append(nf)
        vol = 0.0
        for f in comp:
            vs = f.verts
            v0 = vs[0].co
            for k in range(1, len(vs) - 1):
                vol += v0.dot(vs[k].co.cross(vs[k + 1].co)) / 6.0
        if vol < -1e-6:
            bmesh.ops.reverse_faces(bm, faces=comp)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(get_mat("flap_steel"))
    o.data.materials.append(get_mat("flap_rubber"))
    return o


def build_torn_leaf_and_colliders(name="drum_flap_leaf_torn"):
    """Completely blown-open 3.2 m drum flap leaf: torn ALL the way from crest (y=3.2) to hinge (y=0)!
    Center >= 6.1 m (x = -3.05 .. +3.05) is 100% OPEN for the ball.
    Two outer bent halves (x = -4.22..-3.12 and +3.12..+4.22) splay violently outward with heavy ripped lips."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    segs_y = 12
    segs_w = 5

    def assign_uv(face, uvs):
        for lp, uv in zip(face.loops, uvs):
            lp[uv_layer].uv = uv

    def make_wing(side, col_name):
        x_outer = side * (STEEL_W * 0.5)
        x_inner_base = side * 3.12  # >= 6.24 m base gap -> guaranteed >= 6.10 m clear!

        def wing_pt(ix, iy, is_top):
            ty = iy / segs_y
            tw = ix / segs_w
            rip_jag = 0.0
            if tw > 0.7:
                # Organic irregular torn steel profile (no regular sawtooth), staying strictly |x| >= 3.06 m!
                rip_jag = side * (
                    0.26 * (ty ** 0.75)
                    + 0.14 * math.sin(ty * 7.8 + 0.4)
                    + 0.08 * math.cos(ty * 17.3 - 0.8)
                )
            x = x_outer + (x_inner_base - x_outer) * tw + rip_jag * tw
            if side < 0:
                x = min(x, -3.06)
            else:
                x = max(x, 3.06)

            y = ty * LEAF_LEN
            bend = ty ** 1.35
            splay_x = side * (0.36 * bend * (0.35 + 0.65 * tw))
            push_y = 0.42 * bend * (0.3 + 0.7 * tw)
            drop_z = -0.62 * bend - 0.22 * bend * tw
            curl = (max(0.0, tw - 0.55) / 0.45) ** 1.5
            curl_y = 0.40 * curl * (0.25 + 0.75 * ty)
            curl_z = -0.32 * curl * (0.30 + 0.70 * ty)
            x += splay_x
            y += push_y + curl_y
            base_z = top_z(ty * LEAF_LEN) if is_top else (top_z(ty * LEAF_LEN) - (0.26 * (1.0 - ty) + 0.20 * ty))
            z = base_z + drop_z + curl_z
            return x, y, z

        tgrid, bgrid = [], []
        for iy in range(segs_y + 1):
            tr, br = [], []
            for ix in range(segs_w + 1):
                tr.append(bm.verts.new(wing_pt(ix, iy, True)))
                br.append(bm.verts.new(wing_pt(ix, iy, False)))
            tgrid.append(tr)
            bgrid.append(br)

        def u_of(ix):
            return ((ix / segs_w) * 0.15) if side < 0 else (1.0 - (ix / segs_w) * 0.15)

        for iy in range(segs_y):
            v0, v1 = iy / segs_y, (iy + 1) / segs_y
            for ix in range(segs_w):
                u0, u1 = u_of(ix), u_of(ix + 1)
                if side < 0:
                    ft = bm.faces.new((tgrid[iy][ix], tgrid[iy][ix + 1], tgrid[iy + 1][ix + 1], tgrid[iy + 1][ix]))
                    fb = bm.faces.new((bgrid[iy][ix + 1], bgrid[iy][ix], bgrid[iy + 1][ix], bgrid[iy + 1][ix + 1]))
                else:
                    ft = bm.faces.new((tgrid[iy][ix + 1], tgrid[iy][ix], tgrid[iy + 1][ix], tgrid[iy + 1][ix + 1]))
                    fb = bm.faces.new((bgrid[iy][ix], bgrid[iy][ix + 1], bgrid[iy + 1][ix + 1], bgrid[iy + 1][ix]))
                ft.material_index = 0; ft.smooth = True; assign_uv(ft, ((u0, v0), (u1, v0), (u1, v1), (u0, v1)))
                fb.material_index = 0; fb.smooth = True; assign_uv(fb, ((u1, v0), (u0, v0), (u0, v1), (u1, v1)))

        for iy in range(segs_y):
            v0, v1 = iy / segs_y, (iy + 1) / segs_y
            if side < 0:
                fo = bm.faces.new((bgrid[iy][0], tgrid[iy][0], tgrid[iy + 1][0], bgrid[iy + 1][0]))
                fi = bm.faces.new((tgrid[iy][segs_w], bgrid[iy][segs_w], bgrid[iy + 1][segs_w], tgrid[iy + 1][segs_w]))
            else:
                fo = bm.faces.new((tgrid[iy][0], bgrid[iy][0], bgrid[iy + 1][0], tgrid[iy + 1][0]))
                fi = bm.faces.new((bgrid[iy][segs_w], tgrid[iy][segs_w], tgrid[iy + 1][segs_w], bgrid[iy + 1][segs_w]))
            fo.material_index = 0; assign_uv(fo, ((0.0, v0), (0.04, v0), (0.04, v1), (0.0, v1)))
            fi.material_index = 0; assign_uv(fi, ((0.2, 0.96), (0.4, 0.96), (0.4, 1.0), (0.2, 1.0)))
        for ix in range(segs_w):
            u0, u1 = u_of(ix), u_of(ix + 1)
            fh = bm.faces.new((bgrid[0][ix], bgrid[0][ix + 1], tgrid[0][ix + 1], tgrid[0][ix])) if side < 0 else bm.faces.new((bgrid[0][ix + 1], bgrid[0][ix], tgrid[0][ix], tgrid[0][ix + 1]))
            fc = bm.faces.new((tgrid[segs_y][ix], tgrid[segs_y][ix + 1], bgrid[segs_y][ix + 1], bgrid[segs_y][ix])) if side < 0 else bm.faces.new((tgrid[segs_y][ix + 1], tgrid[segs_y][ix], bgrid[segs_y][ix], bgrid[segs_y][ix + 1]))
            fh.material_index = 0; assign_uv(fh, ((u0, 0.0), (u1, 0.0), (u1, 0.06), (u0, 0.06)))
            fc.material_index = 0; assign_uv(fc, ((u0, 0.96), (u1, 0.96), (u1, 1.0), (u0, 1.0)))

        # Real-size outer hinge knuckle firmly joined to the wing (NO center knuckle blocking gap!)
        _add_cyl(bm, side * 3.40, 0.0, -0.14, 0.14, 0.42, segs=10, axis="X", mat_idx=0)
        # Continuous matte rubber edge seal strip along outer +-4.25 m edge
        for iy in range(0, segs_y, 2):
            ym0 = wing_pt(0, iy, True)
            ym1 = wing_pt(0, min(segs_y, iy + 2), True)
            mb0 = wing_pt(0, iy, False)
            mx = (ym0[0] + ym1[0]) * 0.5 - side * 0.01
            my = (ym0[1] + ym1[1]) * 0.5
            mz = (ym0[2] + mb0[2]) * 0.5
            _add_box(bm, mx, my, mz, 0.065, abs(ym1[1] - ym0[1]) + 0.12, max(0.18, abs(ym0[2] - mb0[2]) + 0.06), mat_idx=1)

        # Matching solid collider strictly covering THIS bent wing half
        cbm = bmesh.new()
        ctl, ctr, cbl, cbr = [], [], [], []
        for iy in range(0, segs_y + 1, 2):
            ctl.append(cbm.verts.new(wing_pt(0, iy, True)))
            ctr.append(cbm.verts.new(wing_pt(segs_w, iy, True)))
            cbl.append(cbm.verts.new(wing_pt(0, iy, False)))
            cbr.append(cbm.verts.new(wing_pt(segs_w, iy, False)))
        n = len(ctl) - 1
        for k in range(n):
            if side < 0:
                cbm.faces.new((ctl[k], ctr[k], ctr[k + 1], ctl[k + 1]))
                cbm.faces.new((cbr[k], cbl[k], cbl[k + 1], cbr[k + 1]))
                cbm.faces.new((cbl[k], ctl[k], ctl[k + 1], cbl[k + 1]))
                cbm.faces.new((ctr[k], cbr[k], cbr[k + 1], ctr[k + 1]))
            else:
                cbm.faces.new((ctr[k], ctl[k], ctl[k + 1], ctr[k + 1]))
                cbm.faces.new((cbl[k], cbr[k], cbr[k + 1], cbl[k + 1]))
                cbm.faces.new((cbr[k], ctr[k], ctr[k + 1], cbr[k + 1]))
                cbm.faces.new((ctl[k], cbl[k], cbl[k + 1], ctl[k + 1]))
        cbm.faces.new((cbl[0], cbr[0], ctr[0], ctl[0]) if side < 0 else (cbr[0], cbl[0], ctl[0], ctr[0]))
        cbm.faces.new((ctl[-1], ctr[-1], cbr[-1], cbl[-1]) if side < 0 else (ctr[-1], ctl[-1], cbl[-1], cbr[-1]))
        bmesh.ops.recalc_face_normals(cbm, faces=cbm.faces)
        cme = bpy.data.meshes.new(col_name)
        cbm.to_mesh(cme); cbm.free()
        co = bpy.data.objects.new(col_name, cme)
        bpy.context.collection.objects.link(co)
        return co

    col_l = make_wing(-1, "drum_flap_leaf_torn_l-col-col")
    col_r = make_wing(+1, "drum_flap_leaf_torn_r-col-col")
    # Ensure every closed shell (left wing, right wing, knuckles, rubber strips) has outward normals!
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    seen = set()
    for f0 in bm.faces:
        if f0 in seen:
            continue
        stack = [f0]
        comp = []
        seen.add(f0)
        while stack:
            f = stack.pop()
            comp.append(f)
            for e in f.edges:
                for nf in e.link_faces:
                    if nf not in seen:
                        seen.add(nf)
                        stack.append(nf)
        # Signed volume of connected shell via fan from origin
        vol = 0.0
        for f in comp:
            vs = f.verts
            v0 = vs[0].co
            for k in range(1, len(vs) - 1):
                vol += v0.dot(vs[k].co.cross(vs[k + 1].co)) / 6.0
        if vol < -1e-6:
            bmesh.ops.reverse_faces(bm, faces=comp)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(get_mat("flap_steel"))
    o.data.materials.append(get_mat("flap_rubber"))
    return o, [col_l, col_r]


def build_leaf_collider(name):
    """Smooth slab collider (-col-col -> -col) hitting exact FACE_PTS and COLLIDER_THICK=0.34 m."""
    bm = bmesh.new()
    hw = BAY_W * 0.5
    top_l, top_r, bot_l, bot_r = [], [], [], []
    for y, zt in FACE_PTS:
        zb = zt - COLLIDER_THICK
        top_l.append(bm.verts.new((-hw, y, zt)))
        top_r.append(bm.verts.new((hw, y, zt)))
        bot_l.append(bm.verts.new((-hw, y, zb)))
        bot_r.append(bm.verts.new((hw, y, zb)))
    for iy in range(len(FACE_PTS) - 1):
        bm.faces.new((top_l[iy], top_r[iy], top_r[iy + 1], top_l[iy + 1]))
        bm.faces.new((bot_r[iy], bot_l[iy], bot_l[iy + 1], bot_r[iy + 1]))
        bm.faces.new((bot_l[iy], top_l[iy], top_l[iy + 1], bot_l[iy + 1]))
        bm.faces.new((top_r[iy], bot_r[iy], bot_r[iy + 1], top_r[iy + 1]))
    bm.faces.new((bot_l[0], bot_r[0], top_r[0], top_l[0]))
    bm.faces.new((top_l[-1], top_r[-1], bot_r[-1], bot_l[-1]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    return o


def build_sill_and_arm():
    """8.5 m concrete weir sill with recessed flat slot (y=0..+3.28 Blender), 3 real-size hinges,
    and articulated child node `Sill_hydraulic_arm` (pivot at Godot FOOT_G=(0, -0.82, -2.95))."""
    bm = bmesh.new()
    fx_g, fy_g, fz_g = FOOT_G
    fx_b, fy_b, fz_b = fx_g, -fz_g, fy_g  # (0.0, 2.95, -0.82)

    # Concrete base slab beneath the recessed slot (y_b = -1.60 .. +4.10, top at z = -0.96 m)
    _add_box(bm, 0.0, 1.25, -1.66, BAY_W, 5.70, 1.40, mat_idx=0)
    # Upstream drum-side apron lip flush at z=0.0 (Blender y=-1.60..0.0)
    _add_box(bm, 0.0, -0.80, -0.48, BAY_W, 1.60, 0.96, mat_idx=0)
    # Downstream outer apron lip flush at z=0.0 (Blender y=+3.26..+4.10)
    _add_box(bm, 0.0, 3.68, -0.48, BAY_W, 0.84, 0.96, mat_idx=0)
    # Raised drain curb block inside the pit floor anchoring the arm clevis
    _add_box(bm, 0.0, fy_b, -0.94, 1.15, 0.72, 0.14, mat_idx=0)

    # Three real-size bolted cast-steel hinge bearing blocks along hinge line y=0
    for hx in HINGE_XS:
        for dx in (-0.30, 0.30):
            _add_box(bm, hx + dx, -0.02, -0.22, 0.12, 0.44, 0.42, mat_idx=1)
        _add_cyl(bm, hx, 0.0, -0.14, 0.068, 0.80, segs=10, axis="X", mat_idx=1)

    # Real-size lower hydraulic arm anchor clevis bolted to pit floor
    for dx in (-0.22, 0.22):
        _add_box(bm, dx, fy_b, fz_b - 0.04, 0.09, 0.46, 0.34, mat_idx=1)
    _add_cyl(bm, 0.0, fy_b, fz_b, 0.078, 0.56, segs=8, axis="X", mat_idx=1)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("drum_flap_sill")
    bm.to_mesh(me); bm.free()
    sill = bpy.data.objects.new("drum_flap_sill", me)
    bpy.context.collection.objects.link(sill)
    _box_uv(sill, 0.16)
    sill.data.materials.append(get_mat("flap_concrete"))
    sill.data.materials.append(get_mat("flap_steel"))

    # Compute exact reach at 0 deg and 68 deg to size true full-scale hydraulic ram cleanly!
    ang = math.radians(68.0)
    eye_y_68 = EYE_G[1] * math.cos(ang) - EYE_G[2] * math.sin(ang)
    eye_z_68 = EYE_G[1] * math.sin(ang) + EYE_G[2] * math.cos(ang)
    reach_0 = math.hypot(EYE_G[1] - FOOT_G[1], EYE_G[2] - FOOT_G[2])
    reach_68 = math.hypot(eye_y_68 - FOOT_G[1], eye_z_68 - FOOT_G[2])
    print(f"DRUM_FLAP_ARM_CHECK FOOT={FOOT_G} EYE={EYE_G} reach_0={reach_0:.3f}m reach_68={reach_68:.3f}m ratio={reach_68/reach_0:.2f}x")
    assert reach_68 / reach_0 < 1.95, f"Arm extension ratio too large: {reach_68/reach_0:.2f}x"

    # Separate articulated child node: `Sill_hydraulic_arm` (pivot EXACT on lower clevis pin!)
    # Real-size heavy barrel (r=0.15), gland collar (r=0.19), chrome piston rod (r=0.088), clevis eye (r=0.14).
    barrel_len = round(reach_0 * 0.90, 2)
    rod_start = barrel_len - 0.12
    rod_len = reach_68 - rod_start
    arm_bm = bmesh.new()
    _add_cyl(arm_bm, 0.0, -barrel_len * 0.5, 0.0, 0.15, barrel_len, segs=12, axis="Y", mat_idx=0)
    _add_cyl(arm_bm, 0.0, -barrel_len, 0.0, 0.19, 0.16, segs=12, axis="Y", mat_idx=0)
    _add_cyl(arm_bm, 0.0, -(rod_start + rod_len * 0.5), 0.0, 0.088, rod_len, segs=10, axis="Y", mat_idx=0)
    _add_cyl(arm_bm, 0.0, -reach_68, 0.0, 0.14, 0.30, segs=10, axis="X", mat_idx=0)
    bmesh.ops.recalc_face_normals(arm_bm, faces=arm_bm.faces)
    arm_me = bpy.data.meshes.new("Sill_hydraulic_arm")
    arm_bm.to_mesh(arm_me); arm_bm.free()
    arm = bpy.data.objects.new("Sill_hydraulic_arm", arm_me)
    bpy.context.collection.objects.link(arm)
    _box_uv(arm, 0.35)
    arm.data.materials.append(get_mat("flap_steel"))
    arm.parent = sill
    arm.location = (fx_b, fy_b, fz_b)

    # Single simple box collider for the concrete sill slab (-col-col -> -col)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 1.25, -1.66))
    col = bpy.context.active_object
    col.name = "drum_flap_sill-col-col"
    col.scale = (BAY_W, 5.70, 1.40)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return sill, arm, col


def export_glb(objs, path):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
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


def tri_count(obj):
    return sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)


def apply_far_plain_mats(obj):
    for i, mat in enumerate(obj.data.materials):
        if mat is not None and mat.name in SLOT_DEFS:
            obj.data.materials[i] = get_mat(mat.name, name_override=f"{mat.name}_far")


def export_asset(base_name, main_obj, col_objs=None, extra_children=None, lod1_ratio=0.52, lod2_ratio=0.28):
    extra_children = extra_children or []
    col_list = col_objs if isinstance(col_objs, list) else ([col_objs] if col_objs else [])
    for suf, ratio in (("", 1.0), ("_lod1", lod1_ratio), ("_lod2", lod2_ratio)):
        if ratio >= 1.0:
            sel = [main_obj] + extra_children + col_list
            tris = tri_count(main_obj) + sum(tri_count(c) for c in extra_children)
        else:
            dup = main_obj.copy()
            dup.data = main_obj.data.copy()
            bpy.context.collection.objects.link(dup)
            mod = dup.modifiers.new("Dec", "DECIMATE")
            mod.ratio = ratio
            bpy.ops.object.select_all(action="DESELECT")
            dup.select_set(True)
            bpy.context.view_layer.objects.active = dup
            bpy.ops.object.modifier_apply(modifier=mod.name)
            if suf == "_lod2":
                apply_far_plain_mats(dup)
            sel = [dup]
            for ch in extra_children:
                cdup = ch.copy()
                cdup.data = ch.data.copy()
                bpy.context.collection.objects.link(cdup)
                cdup.parent = dup
                if suf == "_lod2":
                    apply_far_plain_mats(cdup)
                sel.append(cdup)
            tris = tri_count(dup) + sum(tri_count(c) for c in sel[1:])
        p = os.path.join(OUT_DIR, f"{base_name}{suf}.glb")
        export_glb(sel, p)
        if suf == "_lod2" and base_name == "drum_flap_sill":
            pair_slots.join(p, "flap_steel_far", "flap_concrete_far", "flap_far", True)
        slots = len({m.name for m in sel[0].data.materials if m is not None})
        print(f"DRUM_FLAP_EXPORT {base_name}{suf}: {tris} tris, draws={slots}, col={len(col_list) if ratio>=1.0 else 0}, {os.path.getsize(p)} B")
        if ratio < 1.0:
            for c in list(sel[1:]):
                bpy.data.objects.remove(c, do_unlink=True)
            bpy.data.objects.remove(sel[0], do_unlink=True)


def main():
    os.makedirs(OUT_DIR, exist_ok=True)

    # 1. drum_flap_leaf
    reset_scene()
    leaf = build_leaf_mesh("drum_flap_leaf", segs_x=16, segs_y=12)
    lcol = build_leaf_collider("drum_flap_leaf-col-col")
    max_z = max(v.co.z for v in leaf.data.vertices)
    print(f"DRUM_FLAP_CHECK leaf len={LEAF_LEN}m flat_max_y={max_z:.4f}m (limit <= 0.0200m) steel_w={STEEL_W}m rubber_w={BAY_W}m")
    assert max_z <= 0.020, f"Leaf rises {max_z:.4f}m > 0.020m when flat!"
    assert tri_count(leaf) <= 2500, f"Leaf tris {tri_count(leaf)} > 2500!"
    export_asset("drum_flap_leaf", leaf, lcol, lod1_ratio=0.50, lod2_ratio=0.28)

    # 2. drum_flap_leaf_torn (torn crest-to-hinge, >= 6.1 m opening, solids ONLY for bent left/right halves!)
    reset_scene()
    tleaf, tcols = build_torn_leaf_and_colliders("drum_flap_leaf_torn")
    mid_verts = [v.co for v in tleaf.data.vertices if abs(v.co.x) < 3.05]
    assert len(mid_verts) == 0, f"Torn leaf has {len(mid_verts)} verts inside |x|<3.05 m opening!"
    col_mid_verts = [v.co for c in tcols for v in c.data.vertices if abs(v.co.x) < 3.05]
    assert len(col_mid_verts) == 0, f"Torn colliders have {len(col_mid_verts)} verts inside |x|<3.05 m opening!"
    assert tri_count(tleaf) <= 2500, f"Torn leaf tris {tri_count(tleaf)} > 2500!"
    print(f"DRUM_FLAP_TORN_CHECK open_width>=6.10m mid_vis_verts={len(mid_verts)} mid_col_verts={len(col_mid_verts)} cols={[c.name for c in tcols]}")
    export_asset("drum_flap_leaf_torn", tleaf, tcols, lod1_ratio=0.55, lod2_ratio=0.32)

    # 3. drum_flap_sill + articulated Sill_hydraulic_arm
    reset_scene()
    sill, arm, scol = build_sill_and_arm()
    export_asset("drum_flap_sill", sill, scol, extra_children=[arm], lod1_ratio=0.60, lod2_ratio=0.35)


if __name__ == "__main__":
    main()
