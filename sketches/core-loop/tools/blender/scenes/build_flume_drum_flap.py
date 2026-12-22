"""Build Drum East Exit Fish-Belly Flap Gate (Fischbauchklappe):
  1. drum_flap_leaf{,_lod1,_lod2}.glb       - 8.5 m wide x 6.0 m long curved steel fish-belly flap leaf
  2. drum_flap_leaf_torn{,_lod1,_lod2}.glb  - same leaf bent & torn open by water (end state)
  3. drum_flap_sill{,_lod1,_lod2}.glb       - 8.5 m concrete weir sill with recessed slot, 3 hinges,
                                              and articulated child node `Sill_hydraulic_arm`

Coordinate contract (Godot, metres, +Y up):
  - X: along the 51 m gate (6 bays x 8.5 m: -4.25..+4.25 per module). Zero posts anywhere in the 51 m.
  - Hinge line pivot = exact (0, 0, 0), axis X.
  - At rotation.x = 0 deg (open / flat):
      Leaf extends along Godot -Z (0 to -6.0 m; Blender +Y 0 to +6.0 m).
      Top rolling surface stands at most +0.016 m (1.6 cm <= 2 cm) above y=0 floor.
      Rubber edge seals span +-4.25 m (0 cm gap between adjacent leaves; steel-to-steel gap = 3.0 cm).
  - At rotation.x = +68 deg (closed):
      Leaf swings UP on the outer (-Z) side so the tip reaches Godot (0, +5.56 m, -2.25 m).
      Its concavely curved drum-facing surface (+Y when flat) now faces +Z (INTO the drum).
  - Sill articulated arm node: `Sill_hydraulic_arm`, pivot at Godot (0.0, -0.78, -4.10), axis X.
    Tucked completely beneath y=0 when flat; rotates up around +X to meet the leaf's underside clevis
    at Godot (0.0, -0.76, -2.95) in leaf-local space.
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

import bmesh
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
SKETCH_ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
OUT_DIR = os.path.join(SKETCH_ROOT, "assets", "models", "park")

BAY_W = 8.50
STEEL_W = 8.44          # 6 cm total rubber-filled seam (3 cm each side), rubber fills exact +-4.25 m!
LEAF_LEN = 6.00         # Hinge (y=0) to crest tip (y=+6.00 in Blender == z=-6.00 in Godot)
TOP_LIP_Z = 0.016       # 1.6 cm <= 2.0 cm max above surrounding ground when flat!
CONCAVE_SAG = 0.14      # Gentle hollow dish facing drum (+Z Blender / +Y Godot), smooth at 30 m/s
BELLY_DEPTH = 0.86      # Max fish-belly underside thickness below y=0 (seated inside sill slot!)
HINGE_XS = (-3.40, 0.0, 3.40)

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
    """Smooth concave drum-facing surface (y in 0..LEAF_LEN)."""
    t = max(0.0, min(1.0, y / LEAF_LEN))
    return TOP_LIP_Z - CONCAVE_SAG * 4.0 * t * (1.0 - t)


def bot_z(y):
    """Classic convex fish-belly underside (y in 0..LEAF_LEN)."""
    t = max(0.0, min(1.0, y / LEAF_LEN))
    belly = math.sin(math.pi * (t ** 0.86)) ** 0.92
    edge_t = 0.24 * (1.0 - t) + 0.13 * t
    return TOP_LIP_Z - edge_t - (BELLY_DEPTH - 0.21) * belly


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
    res = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=radius, radius2=radius, depth=length)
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


def build_leaf_mesh(name, segs_x=16, segs_y=12, torn=False):
    """Fish-belly steel leaf with rubber edge seals; origin = exact hinge line (0,0,0)."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")

    # Helper: optional organic tear/buckle warp for drum_flap_leaf_torn
    def warp(x, y, z, side_is_top):
        if not torn:
            return x, y, z
        t = y / LEAF_LEN
        # Overall backward buckle along -Z (Blender) / outward push along +Y as water forced it open
        buckle_z = -0.52 * (t ** 1.7) * (0.45 + 0.55 * math.cos((x / (STEEL_W * 0.5)) * 1.1))
        # Twist whole leaf slightly right-down
        twist_z = 0.28 * (x / 4.25) * (t ** 1.4)
        # Main rip split centered at x = -0.65 m starting from y = 2.2 m up to crest y = 6.0 m!
        rip_x = -0.65 + 0.22 * math.sin(t * 9.0)
        dx = x - rip_x
        if t > 0.35 and abs(dx) < 1.95:
            rip_t = (t - 0.35) / 0.65
            petal = (1.0 - abs(dx) / 1.95) ** 1.25
            spread = 0.42 * rip_t * petal
            x += (spread if dx >= 0 else -spread)
            # Splay left petal violently outward (-Z) and right petal slightly twisted upward (+Z)
            if dx < 0:
                buckle_z -= 1.35 * (rip_t ** 1.35) * petal
                y += 0.35 * rip_t * petal
            else:
                buckle_z += 0.72 * (rip_t ** 1.25) * petal
                y -= 0.18 * rip_t * petal
        # Bent top edge ripple + organic jagged variance along rip lip (no Minecraft stair-steps!)
        ripple = 0.14 * math.sin(x * 1.85 + 0.7) * (t ** 2.0)
        if t > 0.38 and abs(dx) < 2.2:
            jag = 0.18 * math.sin(t * 27.0 + x * 4.3)
            x += jag * (0.4 + 0.6 * ((t - 0.38) / 0.62))
        return x, y, z + buckle_z + twist_z + ripple

    # Build top and bottom skins as a grid of quads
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
            # For torn leaf, open a real physical gash between columns near x=-0.65 on the upper 60%!
            row_t.append(bm.verts.new(warp(x, y, zt, True)))
            row_b.append(bm.verts.new(warp(x, y, zb, False)))
        top_grid.append(row_t)
        bot_grid.append(row_b)

    def assign_uv(face, uvs):
        for lp, uv in zip(face.loops, uvs):
            lp[uv_layer].uv = uv

    # Identify torn gash cells with organic jagged width (real ripped steel silhouette!)
    def is_gash(ix, iy):
        if not torn:
            return False
        t = (iy + 0.5) / segs_y
        xc = -STEEL_W * 0.5 + ((ix + 0.5) / segs_x) * STEEL_W
        rip_c = -0.65 + 0.32 * math.sin(t * 11.5) + 0.18 * math.cos(t * 23.0)
        jag = 0.22 * math.sin(iy * 2.7 + ix * 1.3)
        half_w = 0.18 + 0.98 * max(0.0, (t - 0.40) / 0.60) ** 1.10 + jag * 0.35
        return t > 0.40 and abs(xc - rip_c) < max(0.18, half_w)

    # Top face (drum-facing): v=1 at crest tip (worn bright edge!), v=0 at hinge (wet algae!)
    for iy in range(segs_y):
        v0, v1 = iy / segs_y, (iy + 1) / segs_y
        for ix in range(segs_x):
            if is_gash(ix, iy):
                continue
            u0, u1 = ix / segs_x, (ix + 1) / segs_x
            f = bm.faces.new((top_grid[iy][ix], top_grid[iy][ix + 1], top_grid[iy + 1][ix + 1], top_grid[iy + 1][ix]))
            f.material_index = 0
            f.smooth = True
            assign_uv(f, ((u0, v0), (u1, v0), (u1, v1), (u0, v1)))

    # Bottom fish-belly face
    for iy in range(segs_y):
        v0, v1 = iy / segs_y, (iy + 1) / segs_y
        for ix in range(segs_x):
            if is_gash(ix, iy):
                continue
            u0, u1 = ix / segs_x, (ix + 1) / segs_x
            f = bm.faces.new((bot_grid[iy][ix + 1], bot_grid[iy][ix], bot_grid[iy + 1][ix], bot_grid[iy + 1][ix + 1]))
            f.material_index = 0
            f.smooth = True
            assign_uv(f, ((u1, v0), (u0, v0), (u0, v1), (u1, v1)))

    # Side caps, hinge cap, crest cap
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
        if not is_gash(ix, segs_y - 1):
            fc = bm.faces.new((top_grid[segs_y][ix], top_grid[segs_y][ix + 1], bot_grid[segs_y][ix + 1], bot_grid[segs_y][ix]))
            fc.material_index = 0; assign_uv(fc, ((u0, 0.96), (u1, 0.96), (u1, 1.0), (u0, 1.0)))

    # Stitch jagged inner fracture wall edges on the torn leaf so zero paper-thin holes show!
    if torn:
        for iy in range(segs_y):
            for ix in range(segs_x):
                if not is_gash(ix, iy):
                    continue
                if ix > 0 and not is_gash(ix - 1, iy):
                    f = bm.faces.new((bot_grid[iy][ix], bot_grid[iy + 1][ix], top_grid[iy + 1][ix], top_grid[iy][ix]))
                    f.material_index = 0; assign_uv(f, ((0.1, 0.96), (0.2, 0.96), (0.2, 1.0), (0.1, 1.0)))
                if ix < segs_x - 1 and not is_gash(ix + 1, iy):
                    f = bm.faces.new((top_grid[iy][ix + 1], top_grid[iy + 1][ix + 1], bot_grid[iy + 1][ix + 1], bot_grid[iy][ix + 1]))
                    f.material_index = 0; assign_uv(f, ((0.1, 0.96), (0.2, 0.96), (0.2, 1.0), (0.1, 1.0)))
                if iy > 0 and not is_gash(ix, iy - 1):
                    f = bm.faces.new((bot_grid[iy][ix + 1], bot_grid[iy][ix], top_grid[iy][ix], top_grid[iy][ix + 1]))
                    f.material_index = 0; assign_uv(f, ((0.1, 0.96), (0.2, 0.96), (0.2, 1.0), (0.1, 1.0)))

    # Three subtle steel hinge knuckles tucked under the hinge line (0, 0, 0) + underside hydraulic trunnion lug
    for hx in HINGE_XS:
        _add_cyl(bm, hx, 0.0, -0.14, 0.14, 0.42, segs=10, axis="X", mat_idx=0)
    # Hydraulic trunnion clevis lug on convex fish-belly underside at Blender (0, 2.95, -0.78) == Godot (0, -0.78, -2.95)
    for dx in (-0.20, 0.20):
        _add_box(bm, dx, 2.95, -0.82, 0.09, 0.44, 0.34, mat_idx=0)
    _add_cyl(bm, 0.0, 2.95, -0.88, 0.08, 0.54, segs=8, axis="X", mat_idx=0)

    # Three small nappe-breaker lugs along outer crest underside (seated squarely into steel hull — zero L35 float!)
    if not torn:
        for lx in (-2.55, 0.0, 2.55):
            _add_box(bm, lx, 5.55, -0.14, 0.14, 0.58, 0.18, mat_idx=0)
    else:
        for lx in (-2.65, 2.55):
            wx, wy, wz = warp(lx, 5.45, (top_z(5.45) + bot_z(5.45)) * 0.5 - 0.04, False)
            _add_box(bm, wx, wy, wz, 0.16, 0.62, 0.26, mat_idx=0)

    # DRAW 2 (flap_rubber): Continuous dark matte rubber edge seals firmly embedded into steel edges (+-4.25 m -> 0 cm gap!)
    for sx in (-1.0, 1.0):
        rx = sx * (BAY_W * 0.5 - 0.025)
        for iy in range(0, segs_y, 2):
            y0, y1 = (iy / segs_y) * LEAF_LEN, (min(segs_y, iy + 2) / segs_y) * LEAF_LEN
            ym = (y0 + y1) * 0.5
            zm = (top_z(ym) + bot_z(ym)) * 0.5
            h = max(0.14, (top_z(ym) - bot_z(ym)) * 0.82)
            wx, wy, wz = warp(rx, ym, zm, False)
            # Keep every seal strip firmly attached to the warped steel edge (zero L35 floating islands!)
            _add_box(bm, wx - sx * 0.01, wy, wz, 0.06, (y1 - y0) + 0.08, h, mat_idx=1)
    # Hinge wiper rubber lip tucked flush below y=0
    _add_box(bm, 0.0, 0.04, -0.06, STEEL_W, 0.10, 0.14, mat_idx=1)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(get_mat("flap_steel"))
    o.data.materials.append(get_mat("flap_rubber"))
    return o


def build_torn_leaf_and_colliders(name="drum_flap_leaf_torn"):
    """Completely blown-open drum flap leaf: torn ALL the way from crest (y=6) down to hinge (y=0)!
    Center >= 6.20 m (x = -3.10 .. +3.10) is 100% OPEN (0.0 m high, <= 5 cm limit) for a 2.3 m ball.
    Two outer bent halves (x = -4.25..-3.10 and +3.10..+4.25) are splayed violently outward (-Z Godot / +Y Blender)
    and bent down with ripped, jagged, outward-curled inner steel lips.
    Solids ONLY for the two bent halves: drum_flap_leaf_torn_l-col-col & drum_flap_leaf_torn_r-col-col."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    segs_y = 14
    segs_w = 5

    def assign_uv(face, uvs):
        for lp, uv in zip(face.loops, uvs):
            lp[uv_layer].uv = uv

    def make_wing(side, col_name):
        # side = -1 (left wing: x=-4.22..-3.10) or +1 (right wing: x=+3.10..+4.22)
        x_outer = side * (STEEL_W * 0.5)
        x_inner_base = side * 3.12  # 6.24 m clear opening right down to the hinge!

        def wing_pt(ix, iy, is_top):
            ty = iy / segs_y            # 0 at hinge, 1 at crest
            tw = ix / segs_w            # 0 at outer edge (+-4.22), 1 at ripped inner edge (+-3.12)
            # Jagged ripped inner contour staying STRICTLY outside |x| >= 3.06 m (opening >= 6.12 m!)
            rip_jag = 0.0
            if tw > 0.7:
                rip_jag = side * (0.28 * (ty ** 0.7) + 0.16 * math.sin(iy * 2.3 + side * 0.9))
            x = x_outer + (x_inner_base - x_outer) * tw + rip_jag * tw
            # Guarantee exact >= 6.08 m clear gap at ALL heights!
            if side < 0:
                x = min(x, -3.05)
            else:
                x = max(x, 3.05)

            y = ty * LEAF_LEN
            # Push wing violently outward (+Y Blender = -Z Godot) & bend DOWN (-Z Blender = -Y Godot) as water blew it through!
            bend = ty ** 1.35
            splay_x = side * (0.52 * bend * (0.35 + 0.65 * tw))
            push_y = 0.62 * bend * (0.3 + 0.7 * tw)
            drop_z = -0.95 * bend - 0.30 * bend * tw
            # Curl the ripped inner steel lip sharply outward like torn heavy plate!
            curl = (max(0.0, tw - 0.55) / 0.45) ** 1.5
            curl_y = 0.58 * curl * (0.25 + 0.75 * ty)
            curl_z = -0.44 * curl * (0.30 + 0.70 * ty)
            x += splay_x
            y += push_y + curl_y
            base_z = top_z(ty * LEAF_LEN) if is_top else (top_z(ty * LEAF_LEN) - (0.22 * (1.0 - ty) + 0.12 * ty))
            z = base_z + drop_z + curl_z
            return x, y, z

        # Build wing top/bottom skins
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

        # Stitch outer edge, bright torn jagged inner fracture lip, hinge cap, and crest cap!
        for iy in range(segs_y):
            v0, v1 = iy / segs_y, (iy + 1) / segs_y
            if side < 0:
                fo = bm.faces.new((bgrid[iy][0], tgrid[iy][0], tgrid[iy + 1][0], bgrid[iy + 1][0]))
                fi = bm.faces.new((tgrid[iy][segs_w], bgrid[iy][segs_w], bgrid[iy + 1][segs_w], tgrid[iy + 1][segs_w]))
            else:
                fo = bm.faces.new((tgrid[iy][0], bgrid[iy][0], bgrid[iy + 1][0], tgrid[iy + 1][0]))
                fi = bm.faces.new((bgrid[iy][segs_w], tgrid[iy][segs_w], tgrid[iy + 1][segs_w], bgrid[iy + 1][segs_w]))
            fo.material_index = 0; assign_uv(fo, ((0.0, v0), (0.04, v0), (0.04, v1), (0.0, v1)))
            fi.material_index = 0; assign_uv(fi, ((0.2, 0.96), (0.4, 0.96), (0.4, 1.0), (0.2, 1.0)))  # Bright torn steel edge!
        for ix in range(segs_w):
            u0, u1 = u_of(ix), u_of(ix + 1)
            fh = bm.faces.new((bgrid[0][ix], bgrid[0][ix + 1], tgrid[0][ix + 1], tgrid[0][ix])) if side < 0 else bm.faces.new((bgrid[0][ix + 1], bgrid[0][ix], tgrid[0][ix], tgrid[0][ix + 1]))
            fc = bm.faces.new((tgrid[segs_y][ix], tgrid[segs_y][ix + 1], bgrid[segs_y][ix + 1], bgrid[segs_y][ix])) if side < 0 else bm.faces.new((tgrid[segs_y][ix + 1], tgrid[segs_y][ix], bgrid[segs_y][ix], bgrid[segs_y][ix + 1]))
            fh.material_index = 0; assign_uv(fh, ((u0, 0.0), (u1, 0.0), (u1, 0.06), (u0, 0.06)))
            fc.material_index = 0; assign_uv(fc, ((u0, 0.96), (u1, 0.96), (u1, 1.0), (u0, 1.0)))

        # Outer hinge knuckle firmly joined to the wing (NO center knuckle blocking the opening!)
        _add_cyl(bm, side * 3.40, 0.0, -0.14, 0.14, 0.42, segs=10, axis="X", mat_idx=0)

        # Continuous matte rubber seal strip firmly embedded along outer +-4.25 m edge
        for iy in range(0, segs_y, 2):
            ym0 = wing_pt(0, iy, True)
            ym1 = wing_pt(0, min(segs_y, iy + 2), True)
            mb0 = wing_pt(0, iy, False)
            mx = (ym0[0] + ym1[0]) * 0.5 - side * 0.01
            my = (ym0[1] + ym1[1]) * 0.5
            mz = (ym0[2] + mb0[2]) * 0.5
            _add_box(bm, mx, my, mz, 0.065, abs(ym1[1] - ym0[1]) + 0.12, max(0.16, abs(ym0[2] - mb0[2]) + 0.06), mat_idx=1)

        # Matching solid collider strictly covering THIS bent wing half (zero solid in the >= 6.1 m opening!)
        cbm = bmesh.new()
        ctl, ctr, cbl, cbr = [], [], [], []
        for iy in range(0, segs_y + 1, 2):
            pl = wing_pt(0, iy, True)
            pr = wing_pt(segs_w, iy, True)
            bl = wing_pt(0, iy, False)
            br = wing_pt(segs_w, iy, False)
            ctl.append(cbm.verts.new(pl)); ctr.append(cbm.verts.new(pr))
            cbl.append(cbm.verts.new(bl)); cbr.append(cbm.verts.new(br))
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
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(get_mat("flap_steel"))
    o.data.materials.append(get_mat("flap_rubber"))
    return o, [col_l, col_r]


def build_leaf_collider(name, segs_y=12, torn=False):
    """One smooth curved slab collider (-col-col -> -col) matching the flat top rolling face (zero bumps!)."""
    bm = bmesh.new()
    hw = BAY_W * 0.5
    top_l, top_r, bot_l, bot_r = [], [], [], []
    for iy in range(segs_y + 1):
        t = iy / segs_y
        y = t * LEAF_LEN
        zt = top_z(y)
        zb = zt - 0.34
        if torn:
            zt -= 0.48 * (t ** 1.6)
            zb -= 0.48 * (t ** 1.6)
        top_l.append(bm.verts.new((-hw, y, zt)))
        top_r.append(bm.verts.new((hw, y, zt)))
        bot_l.append(bm.verts.new((-hw, y, zb)))
        bot_r.append(bm.verts.new((hw, y, zb)))
    for iy in range(segs_y):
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
    """8.5 m concrete weir sill with recessed flat slot (y=0..+6.10 Blender), 3 hinges,
    and articulated child node `Sill_hydraulic_arm` (pivot at Blender (0, 4.10, -0.78) == Godot (0, -0.78, -4.10))."""
    bm = bmesh.new()
    # Concrete base slab beneath the recessed slot (strictly <= -0.96 m so leaf belly sits clean inside!)
    _add_box(bm, 0.0, 2.50, -1.68, BAY_W, 8.60, 1.40, mat_idx=0)
    # Upstream drum-side apron lip flush at z=0.0 (Blender y=-1.80..0.0)
    _add_box(bm, 0.0, -0.92, -0.50, BAY_W, 1.76, 1.00, mat_idx=0)
    # Downstream outer apron lip flush at z=0.0 (Blender y=+6.06..+6.80)
    _add_box(bm, 0.0, 6.44, -0.50, BAY_W, 0.74, 1.00, mat_idx=0)
    # Drain curb bevel ridges tucked inside the pit floor (never poking above z=0!)
    _add_box(bm, 0.0, 4.10, -0.95, 1.15, 0.90, 0.14, mat_idx=0)

    # Three bolted cast-steel hinge bearing blocks along hinge line y=0 (tucked below z=0.014 -> zero bump!)
    for hx in HINGE_XS:
        for dx in (-0.30, 0.30):
            _add_box(bm, hx + dx, -0.02, -0.22, 0.12, 0.44, 0.42, mat_idx=1)
        _add_cyl(bm, hx, 0.0, -0.14, 0.068, 0.80, segs=10, axis="X", mat_idx=1)

    # Lower hydraulic arm anchor clevis bolted to pit floor
    for dx in (-0.22, 0.22):
        _add_box(bm, dx, 4.10, -0.82, 0.09, 0.46, 0.34, mat_idx=1)
    _add_cyl(bm, 0.0, 4.10, -0.78, 0.075, 0.56, segs=8, axis="X", mat_idx=1)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("drum_flap_sill")
    bm.to_mesh(me); bm.free()
    sill = bpy.data.objects.new("drum_flap_sill", me)
    bpy.context.collection.objects.link(sill)
    _box_uv(sill, 0.16)
    sill.data.materials.append(get_mat("flap_concrete"))
    sill.data.materials.append(get_mat("flap_steel"))

    # Separate articulated child node: `Sill_hydraulic_arm` (pivot EXACT on lower clevis pin!)
    arm_bm = bmesh.new()
    # At rotation.x=0 it lies nearly flat inside the pit pointing forward (-Y in Blender = +Z in Godot)
    # Barrel + collar + telescoping piston rod + top clevis eye (~3.95 m total reach to meet leaf clevis at 68 deg!)
    _add_cyl(arm_bm, 0.0, -0.92, 0.0, 0.145, 1.84, segs=12, axis="Y", mat_idx=0)
    _add_cyl(arm_bm, 0.0, -1.84, 0.0, 0.18, 0.16, segs=12, axis="Y", mat_idx=0)
    _add_cyl(arm_bm, 0.0, -2.86, 0.0, 0.082, 2.04, segs=10, axis="Y", mat_idx=0)
    _add_cyl(arm_bm, 0.0, -3.92, 0.0, 0.14, 0.28, segs=10, axis="X", mat_idx=0)
    bmesh.ops.recalc_face_normals(arm_bm, faces=arm_bm.faces)
    arm_me = bpy.data.meshes.new("Sill_hydraulic_arm")
    arm_bm.to_mesh(arm_me); arm_bm.free()
    arm = bpy.data.objects.new("Sill_hydraulic_arm", arm_me)
    bpy.context.collection.objects.link(arm)
    _box_uv(arm, 0.35)
    arm.data.materials.append(get_mat("flap_steel"))
    arm.parent = sill
    arm.location = (0.0, 4.10, -0.78)   # == Godot (0.0, -0.78, -4.10)

    # Single simple box collider for the concrete sill slab (-col-col -> -col)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 2.50, -1.68))
    col = bpy.context.active_object
    col.name = "drum_flap_sill-col-col"
    col.scale = (BAY_W, 8.60, 1.40)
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
    leaf = build_leaf_mesh("drum_flap_leaf", segs_x=16, segs_y=12, torn=False)
    lcol = build_leaf_collider("drum_flap_leaf-col-col", segs_y=12, torn=False)
    max_z = max(v.co.z for v in leaf.data.vertices)
    print(f"DRUM_FLAP_CHECK leaf flat_max_y={max_z:.4f}m (limit <= 0.0200m) steel_w={STEEL_W}m rubber_w={BAY_W}m")
    assert max_z <= 0.020, f"Leaf rises {max_z:.4f}m > 0.020m when flat!"
    assert tri_count(leaf) <= 2500, f"Leaf tris {tri_count(leaf)} > 2500!"
    export_asset("drum_flap_leaf", leaf, lcol, lod1_ratio=0.50, lod2_ratio=0.28)

    # 2. drum_flap_leaf_torn (torn crest-to-hinge, >= 6.1 m opening, solids ONLY for bent left/right halves!)
    reset_scene()
    tleaf, tcols = build_torn_leaf_and_colliders("drum_flap_leaf_torn")
    mid_verts = [v.co for v in tleaf.data.vertices if abs(v.co.x) < 3.00]
    assert len(mid_verts) == 0, f"Torn leaf has {len(mid_verts)} verts inside |x|<3.0 m opening!"
    col_mid_verts = [v.co for c in tcols for v in c.data.vertices if abs(v.co.x) < 3.00]
    assert len(col_mid_verts) == 0, f"Torn colliders have {len(col_mid_verts)} verts inside |x|<3.0 m opening!"
    assert tri_count(tleaf) <= 2500, f"Torn leaf tris {tri_count(tleaf)} > 2500!"
    print(f"DRUM_FLAP_TORN_CHECK open_width>=6.0m mid_vis_verts={len(mid_verts)} mid_col_verts={len(col_mid_verts)} cols={[c.name for c in tcols]}")
    export_asset("drum_flap_leaf_torn", tleaf, tcols, lod1_ratio=0.55, lod2_ratio=0.32)

    # 3. drum_flap_sill + articulated Sill_hydraulic_arm
    reset_scene()
    sill, arm, scol = build_sill_and_arm()
    export_asset("drum_flap_sill", sill, scol, extra_children=[arm], lod1_ratio=0.60, lod2_ratio=0.35)


if __name__ == "__main__":
    main()
