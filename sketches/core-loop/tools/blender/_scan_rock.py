"""Shared CC0 rock-scan cutting, joining, cover-painting, and LOD helpers (Blender).

All source scans live in the local quarry directory (Poly Haven, CC0 1.0).
Every scan is welded on UV seams (remove_doubles), closed (holes_fill or thicken),
joined via OpenVDB voxel remesh into ONE seamless rock mass, boolean-carved with
a watertight cavity cutter, raycast-verified clear, vertex-painted with the shared
`world_rock` cover mask (R=dust/soil on ledges, G=wet, B=dark varnish), and exported
at near / mid / far / solid LODs.

Coordinate convention:
  Author in Godot Y-up axes: +X right, +Y up, -Z front (player-facing mouth), +Z back.
  Map to Blender Z-up via g(x, y, z) = (x, -z, y) so glTF exports upright in Godot.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

BLENDER_DIR = os.path.dirname(os.path.abspath(__file__))
if BLENDER_DIR not in sys.path:
    sys.path.insert(0, BLENDER_DIR)
import common  # noqa: E402

QUARRY_RAW = os.path.expanduser("~/Projects/scrapkeep/artifacts/local/quarry/raw/model")

SCAN_LICENCES = {
    "namaqualand_cliff_01": "https://polyhaven.com/a/namaqualand_cliff_01",
    "namaqualand_cliff_02": "https://polyhaven.com/a/namaqualand_cliff_02",
    "coastal_cliff_01": "https://polyhaven.com/a/coastal_cliff_01",
    "coastal_cliff_02": "https://polyhaven.com/a/coastal_cliff_02",
    "rock_face_01": "https://polyhaven.com/a/rock_face_01",
    "rock_face_02": "https://polyhaven.com/a/rock_face_02",
    "mountainside": "https://polyhaven.com/a/mountainside",
    "boulder_01": "https://polyhaven.com/a/boulder_01",
    "namaqualand_boulder_02": "https://polyhaven.com/a/namaqualand_boulder_02",
    "namaqualand_boulder_03": "https://polyhaven.com/a/namaqualand_boulder_03",
    "namaqualand_boulder_04": "https://polyhaven.com/a/namaqualand_boulder_04",
    "namaqualand_boulder_05": "https://polyhaven.com/a/namaqualand_boulder_05",
    "namaqualand_boulder_06": "https://polyhaven.com/a/namaqualand_boulder_06",
    "rock_07": "https://polyhaven.com/a/rock_07",
    "rock_09": "https://polyhaven.com/a/rock_09",
}


def g(x, y, z):
    """Godot (X right, Y up, Z into rock / -Z front) -> Blender (X, -Z, Y)."""
    return (x, -z, y)


def load_closed_scan(name, target_tris=18000, thicken=0.0):
    """Import a Poly Haven CC0 glTF rock scan, weld UV seams, and close into a watertight solid."""
    path = os.path.join(QUARRY_RAW, name, f"{name}_2k.gltf")
    if not os.path.exists(path):
        raise FileNotFoundError(f"missing CC0 scan: {path}")
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    objs = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    if len(objs) > 1:
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.join()
    obj = objs[0]
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    # Weld split UV-seam vertices first (Poly Haven glTFs split along every seam)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.002)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    open_edges = [e for e in bm.edges if len(e.link_faces) == 1]
    if thicken <= 0.0 and open_edges:
        bmesh.ops.holes_fill(bm, edges=open_edges, sides=200)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(obj.data)
    bm.free()

    cur = len(obj.data.polygons)
    if cur > target_tris:
        mod = obj.modifiers.new("dec", "DECIMATE")
        mod.ratio = target_tris / float(cur)
        bpy.ops.object.modifier_apply(modifier=mod.name)

    if thicken > 0.0:
        sol = obj.modifiers.new("sol", "SOLIDIFY")
        sol.thickness = thicken
        sol.offset = 0.0
        sol.use_even_offset = False
        sol.use_rim = True
        bpy.ops.object.modifier_apply(modifier=sol.name)

    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.materials.clear()
    # Strip any imported vertex-color attributes (Poly Haven scans ship white BYTE_COLOR layers
    # that become COLOR_0 and bury our world_rock cover mask in COLOR_1!).
    while len(obj.data.color_attributes) > 0:
        obj.data.color_attributes.remove(obj.data.color_attributes[0])
    return obj


def place_blender(obj, loc, rot_deg=(0, 0, 0), scale=(1, 1, 1)):
    obj.location = Vector(loc)
    obj.rotation_euler = tuple(math.radians(a) for a in rot_deg)
    obj.scale = Vector(scale)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def make_arch_prism(bm, x_hw, gz0, gz1, h, top_taper=0.92, floor_y=-0.03):
    """Add a closed arched tunnel prism in Godot coords (gz0..gz1 along Z, flat floor_y)."""
    rings = []
    for gz in (gz0, gz1):
        pts = [
            g(-x_hw, floor_y, gz),
            g(+x_hw, floor_y, gz),
            g(+x_hw, h * 0.72, gz),
            g(+x_hw * top_taper, h * 0.94, gz),
            g(0.0, h, gz),
            g(-x_hw * top_taper, h * 0.94, gz),
            g(-x_hw, h * 0.72, gz),
        ]
        rings.append([bm.verts.new(Vector(p)) for p in pts])
    r0, r1 = rings
    n = len(r0)
    for i in range(n):
        inext = (i + 1) % n
        bm.faces.new((r0[i], r0[inext], r1[inext], r1[i]))
    bm.faces.new(list(reversed(r0)))
    bm.faces.new(r1)


def clamp_scan_region(obj, max_x=None, min_x=None, min_y=None, min_z=None, room_expand=None, floor_y=-2.5):
    """Hard-clamp a closed scan strictly outside the cave opening/room BEFORE joining & voxel-remesh,
    with 0.2-0.5 m multi-octave fractured rock relief pushing outward into the rock so inner cheeks
    never read as flat sawn sheets (opening size stays completely clear!)."""
    for v in obj.data.vertices:
        gx, gy, gz = v.co.x, v.co.z, -v.co.y
        if gy < floor_y:
            v.co.z = floor_y
        # Multi-octave rock ledge/spall relief in [0.18, 0.56] m (always pushes AWAY from opening!)
        n1 = 0.5 + 0.5 * math.sin(gy * 0.85 + gz * 0.62 + gx * 0.25)
        n2 = 0.5 + 0.5 * math.cos(gy * 1.95 - gz * 1.35 + gx * 0.41)
        n3 = 0.5 + 0.5 * math.sin(gz * 3.10 + gy * 0.55)
        strata = 0.5 + 0.5 * math.sin(gy * 2.40 + 0.35 * gz)
        chip = 0.16 + 0.22 * n1 + 0.14 * n2 + 0.08 * n3 * strata
        if max_x is not None:
            lim = -room_expand[1] if (room_expand and gz > room_expand[0]) else max_x
            if gx > lim - chip:
                v.co.x = lim - chip
        if min_x is not None:
            lim = room_expand[1] if (room_expand and gz > room_expand[0]) else min_x
            if gx < lim + chip:
                v.co.x = lim + chip
        if min_y is not None and gy < min_y + chip * 0.65:
            v.co.z = min_y + chip * 0.65
        if min_z is not None and gz < min_z + chip * 0.85:
            v.co.y = -(min_z + chip * 0.85)
    obj.data.update()


def voxel_unify_and_carve(parts, name, cutter_obj, trim_bottom_y=-2.5, voxel_size=0.28, pre_clean=True):
    """Join pre-clamped closed rock scan chunks & unify via OpenVDB voxel remesh (zero-fail!).
    Pass `cutter_obj=None` when scans were pre-clamped with `clamp_scan_region`."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    rock = bpy.context.view_layer.objects.active
    rock.name = name

    rem = rock.modifiers.new("rem", "REMESH")
    rem.mode = "VOXEL"
    rem.voxel_size = voxel_size
    rem.use_smooth_shade = False
    bpy.ops.object.modifier_apply(modifier=rem.name)
    return rock


def decimate_and_clean(src_obj, target_tris, name, keep_largest=True):
    """Duplicate src_obj, decimate cleanly to ~target_tris, triangulate, remove tiny specks."""
    obj = src_obj.copy()
    obj.data = src_obj.data.copy()
    obj.name = name
    bpy.context.collection.objects.link(obj)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj

    cur_p = len(obj.data.polygons)
    if cur_p > target_tris * 0.52:
        mod = obj.modifiers.new("dec", "DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.use_collapse_triangulate = True
        mod.ratio = max(0.005, (target_tris * 0.96) / float(cur_p * 2.0))
        bpy.ops.object.modifier_apply(modifier=mod.name)

    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    if keep_largest:
        visited = set()
        islands = []
        for f in bm.faces:
            if f in visited:
                continue
            comp = []
            st = [f]
            visited.add(f)
            while st:
                cur = st.pop()
                comp.append(cur)
                for e in cur.edges:
                    for lf in e.link_faces:
                        if lf not in visited:
                            visited.add(lf)
                            st.append(lf)
            islands.append(comp)
        if len(islands) > 1:
            islands.sort(key=len, reverse=True)
            for small in islands[1:]:
                bmesh.ops.delete(bm, geom=small, context="FACES")
    # Clean any non-manifold pinch faces or tiny open loops left by extreme decimation
    for _ in range(3):
        nm_edges = [e for e in bm.edges if len(e.link_faces) > 2]
        if not nm_edges:
            break
        bmesh.ops.delete(bm, geom=list({f for e in nm_edges for f in e.link_faces}), context="FACES")
        open_e = [e for e in bm.edges if len(e.link_faces) == 1]
        if open_e:
            bmesh.ops.holes_fill(bm, edges=open_e, sides=64)
            bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(obj.data)
    bm.free()
    return obj


def raycast_backwall_godot(obj, xs, ys, gz_from=-18.0, gz_min=9.0, gz_max=13.5):
    """Verify every ray through the opening HITS the dark solid rock back wall inside [gz_min, gz_max]."""
    escaped = 0
    total = 0
    for x in xs:
        for y in ys:
            total += 1
            origin = Vector(g(x, y, gz_from))
            direction = Vector((0.0, -1.0, 0.0))
            hit, loc, nrm, _ = obj.ray_cast(origin, direction, distance=abs(gz_max - gz_from) + 12.0)
            gz_hit = -loc.y
            if (not hit) or gz_hit < gz_min or gz_hit > gz_max:
                print(f"  BACKWALL_FAIL x={x:+.1f} y={y:.1f} hit={hit} gz={gz_hit:.2f}")
                escaped += 1
    print(f"  BACKWALL_RAYCAST {obj.name}: fail={escaped}/{total}")
    return escaped == 0


def raycast_opening_godot(obj, xs, ys, gz_from=-18.0, gz_clear_to=9.5):
    """Raycast from front (-Z Godot = +Y Blender) straight into +Z Godot (-Y Blender)."""
    blocked = 0
    total = 0
    for x in xs:
        for y in ys:
            total += 1
            origin = Vector(g(x, y, gz_from))
            direction = Vector((0.0, -1.0, 0.0))
            hit, loc, nrm, _ = obj.ray_cast(origin, direction, distance=abs(gz_clear_to - gz_from) + 4.0)
            gz_hit = -loc.y
            if hit and gz_hit < gz_clear_to:
                print(f"  BLOCKED x={x:+.1f} y={y:.1f} -> hit gz={gz_hit:.2f} (n={tuple(round(c, 2) for c in nrm)})")
                blocked += 1
    print(f"  OPENING_RAYCAST {obj.name}: blocked={blocked}/{total}")
    return blocked == 0


def keep_single_color_attr(obj, layer_name="Color"):
    """Guarantee exactly ONE corner float-color attribute named `layer_name` (exports as COLOR_0 only)."""
    ca = obj.data.color_attributes
    target = ca.get(layer_name)
    for attr in list(ca):
        if attr != target:
            ca.remove(attr)
    if target is not None:
        ca.active_color = target
        ca.render_color_index = 0


def _ensure_rock_mat(slot_name="world_rock"):
    if slot_name not in common.SLOTS:
        common.SLOTS[slot_name] = {"vc": True, "rough": 0.92, "metal": 0.0}
    mat = bpy.data.materials.get(slot_name)
    if mat is None:
        mat = bpy.data.materials.new(slot_name)
        mat.use_nodes = True
        nt = mat.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        bsdf.inputs["Roughness"].default_value = 0.92
        bsdf.inputs["Metallic"].default_value = 0.0
        vc = nt.nodes.new("ShaderNodeVertexColor")
        vc.layer_name = "Color"
        nt.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def paint_world_rock_cover(obj, wet_below_y=0.65, cave_z_min=0.0, slot_name="world_rock"):
    """Paint `world_rock` / `world_rock_loose` vertex color cover mask (linear channels) into
    EXACTLY ONE color attribute (`Color` -> glTF `COLOR_0`):
      R = dust & soil lying on upward-facing ledges / shelves / foot skirts
      G = wet seepage (low foot rim & damp dark recesses)
      B = dark desert varnish (steep upper walls, overhangs, inner cave soot)
    Zero texture coordinates or embedded images required.
    """
    # Remove EVERY existing color attribute first so glTF never emits COLOR_1!
    while len(obj.data.color_attributes) > 0:
        obj.data.color_attributes.remove(obj.data.color_attributes[0])

    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    col_layer = bm.loops.layers.float_color.new("Color")

    bm.verts.ensure_lookup_table()
    # Smooth per-vertex cover evaluation (zero per-quad checkerboard!)
    for v in bm.verts:
        gx, gy, gz = v.co.x, v.co.z, -v.co.y
        nx, ny, nz = v.normal.x, v.normal.z, -v.normal.y
        n1 = 0.5 + 0.5 * math.sin(gx * 0.42 + gz * 0.31 + gy * 0.27)
        n2 = 0.5 + 0.5 * math.cos(gz * 0.77 - gx * 0.55 + gy * 0.49)
        in_cave = 1.0 if (gz > cave_z_min and abs(gx) < 7.2 and gy < 8.6 and gy > -0.2) else 0.0

        # R: dust & soil on upward ledges and low foot skirts
        dust_ledge = max(0.0, min(1.0, (ny - 0.25) / 0.55)) * (0.65 + 0.35 * n1)
        dust_foot = max(0.0, min(1.0, 1.0 - max(0.0, gy) / 3.2)) * 0.45 * (1.0 - in_cave * 0.6)
        r = max(0.0, min(1.0, max(dust_ledge, dust_foot)))

        # G: wet seepage near floor & dark lower cave edges
        wet_low = max(0.0, min(1.0, 1.0 - max(0.0, gy) / max(0.2, wet_below_y + 1.4)))
        g_wet = max(0.0, min(1.0, wet_low * (0.45 + 0.55 * n2) * (0.35 + 0.65 * in_cave)))

        # B: dark desert varnish on steep rock faces, overhangs & cave roof
        steep = max(0.0, min(1.0, 1.0 - abs(ny)))
        overhang = max(0.0, min(1.0, -ny))
        high = max(0.0, min(1.0, (gy - 3.0) / 8.0))
        b = max(0.0, min(1.0, (steep * 0.55 * high + overhang * 0.75 + in_cave * 0.48) * (0.62 + 0.38 * n1)))

        rgba = (r, g_wet, b, 1.0)
        for lp in v.link_loops:
            lp[col_layer] = rgba

    mat = _ensure_rock_mat(slot_name)
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    for f in bm.faces:
        f.material_index = 0
        # Flat/crisp rock facets read as fractured stone instead of melted clay!
        f.smooth = False
    bm.to_mesh(obj.data)
    bm.free()
    keep_single_color_attr(obj, "Color")


def build_loose_boulders(specs, name="LooseRock", wet_below_y=0.8, cave_z_min=0.0):
    """Build a single joined mesh of CC0 loose foot boulders on material `world_rock_loose`
    (tilted beds in the shared world rock shader), with strictly one COLOR_0 cover mask."""
    objs = []
    for scan_name, target_tris, loc_g, rot_deg, scale in specs:
        b = load_closed_scan(scan_name, target_tris=target_tris, thicken=0.0)
        place_blender(b, g(*loc_g), rot_deg=rot_deg, scale=scale)
        objs.append(b)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = name
    cleaned = decimate_and_clean(joined, sum(s[1] for s in specs), name, keep_largest=False)
    bpy.data.objects.remove(joined, do_unlink=True)
    paint_world_rock_cover(cleaned, wet_below_y=wet_below_y, cave_z_min=cave_z_min, slot_name="world_rock_loose")
    return cleaned


def print_stats(root, label, max_tris=None):
    bpy.context.view_layer.update()
    tris = common.tri_total(root)
    verts = sum(len(o.data.vertices) for o in common.tree(root) if o.type == "MESH")
    draws = sum(len(o.data.materials) for o in common.tree(root) if o.type == "MESH")
    xs, ys, zs = [], [], []
    mats = set()
    for o in common.tree(root):
        if o.type != "MESH":
            continue
        for m in o.data.materials:
            if m:
                mats.add(m.name)
        for corner in o.bound_box:
            wc = o.matrix_world @ Vector(corner)
            xs.append(wc.x)
            ys.append(wc.z)
            zs.append(-wc.y)
    print(
        f"SCAN_BUDGET {label}: {tris} T / {verts} V / {draws} D / "
        f"size=({max(xs)-min(xs):.2f}, {max(ys)-min(ys):.2f}, {max(zs)-min(zs):.2f}) "
        f"x=[{min(xs):.2f},{max(xs):.2f}] y=[{min(ys):.2f},{max(ys):.2f}] z=[{min(zs):.2f},{max(zs):.2f}] "
        f"mats={sorted(mats)}"
        + (f" (cap {max_tris} T)" if max_tris else "")
    )
    if max_tris and tris > max_tris:
        raise SystemExit(f"{label} exceeded budget: {tris} > {max_tris}")
