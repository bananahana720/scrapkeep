"""Shared CC0-scan rubble builder for World 1, 2, and 3 (material `world_rock`, zero textures).

Conventions (Blender Z-up -> glTF/Godot Y-up via export_yup=True):
  - Ground contact sits at z = 0; buried foot extends to z = -0.35 .. -0.70 m.
  - Material name: `world_rock` (neutral grey, roughness 0.88, metallic 0.0, ZERO image textures).
  - Vertex colour `Color` (Byte Color / sRGB off or linear — exported as COLOR_0):
      R = dust & soil on upward faces (world normal Z > 0.15)
      G = wet foot near ground (z <= 0.65 m down to buried foot)
      B = dark desert varnish on old weathered faces (0.0 on fresh broken faces!)
      A = 1.0
  - Every mesh is closed, manifold, positive-volume, single material, single draw.
  - Exact deterministic builds: fixed seeds, same input -> same bytes.
"""
import glob
import math
import os
import random

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

RAW_DIR = "/home/andrew/Projects/scrapkeep/artifacts/local/quarry/raw/model"
OUT_DIR = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "assets", "models", "rubble"))


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_world_rock_material():
    """Single shared textureless material named `world_rock` driven by COLOR_0 vertex colors."""
    mat = bpy.data.materials.get("world_rock")
    if mat is not None:
        return mat
    mat = bpy.data.materials.new("world_rock")
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    out = nodes.new("ShaderNodeOutputMaterial")
    bsdf = nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Base Color"].default_value = (0.52, 0.50, 0.48, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.88
    bsdf.inputs["Metallic"].default_value = 0.0
    vcol = nodes.new("ShaderNodeVertexColor")
    vcol.layer_name = "Color"
    links.new(vcol.outputs["Color"], bsdf.inputs["Base Color"])
    links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def load_scan_meshes(scan_id):
    """Import all meshes from a Poly Haven CC0 glTF folder, strip textures/materials, return objects."""
    folder = os.path.join(RAW_DIR, scan_id)
    files = sorted(glob.glob(os.path.join(folder, "*.gltf")))
    if not files:
        raise FileNotFoundError(f"No .gltf found in {folder}")
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=files[0])
    objs = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    # Bake transforms into mesh data and unlink parents
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    if objs:
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # Remove imported texture images & materials immediately (zero rock textures!)
    # AND weld UV seam splits immediately so every scan is ONE solid continuous mesh!
    for o in objs:
        o.data.materials.clear()
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-3)
        bm.to_mesh(o.data)
        bm.free()
        o.data.update()
    for img in list(bpy.data.images):
        bpy.data.images.remove(img, do_unlink=True)
    for mat in list(bpy.data.materials):
        if mat.name != "world_rock":
            bpy.data.materials.remove(mat, do_unlink=True)
    return objs


def join_objects(objs, name):
    if len(objs) == 1:
        objs[0].name = name
        objs[0].data.name = name
        return objs[0]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = name
    obj.data.name = name
    return obj


def _noise3(x, y, z):
    return (
        math.sin(x * 1.7 + math.cos(y * 1.3 + z * 0.9) * 1.2) * 0.5
        + math.sin(y * 3.1 - z * 2.4 + x * 0.8) * 0.3
        + math.cos(z * 4.3 + x * 2.9 - y * 1.7) * 0.2
    )


def keep_largest_component(obj):
    """Drop tiny stray photogrammetry crumbs AFTER welding UV seams."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-3)
    bm.verts.ensure_lookup_table()
    visited = set()
    best_verts = []
    for v in bm.verts:
        if v.index in visited:
            continue
        comp = []
        stack = [v]
        visited.add(v.index)
        while stack:
            cur = stack.pop()
            comp.append(cur)
            for e in cur.link_edges:
                ov = e.other_vert(cur)
                if ov.index not in visited:
                    visited.add(ov.index)
                    stack.append(ov)
        if len(comp) > len(best_verts):
            best_verts = comp
    keep_set = set(best_verts)
    drop_verts = [v for v in bm.verts if v not in keep_set]
    if drop_verts:
        bmesh.ops.delete(bm, geom=drop_verts, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def solid_voxel_remesh(obj, target_res=32):
    """Turn any open/thin photogrammetry shell into ONE watertight, solid rock (zero starbursts, zero L33/L35)."""
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    me = obj.data
    xs = [v.co.x for v in me.vertices]
    ys = [v.co.y for v in me.vertices]
    zs = [v.co.z for v in me.vertices]
    span = max(0.05, max(max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)))
    mod = obj.modifiers.new("SolidVox", "REMESH")
    mod.mode = "VOXEL"
    mod.voxel_size = span / float(target_res)
    mod.use_smooth_shade = True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    keep_largest_component(obj)


def _fan_cap_loops(bm, boundary_edges):
    """O(n) linear-time fan cap for each connected boundary loop (zero hangs, zero non-manifold tangles)."""
    edge_set = set(boundary_edges)
    adj = {}
    for e in boundary_edges:
        for v in e.verts:
            adj.setdefault(v, []).append(e)
    visited = set()
    created = []
    for start_e in boundary_edges:
        if start_e in visited:
            continue
        # BFS component of boundary edges
        comp_edges = []
        comp_verts = set()
        stack = [start_e]
        visited.add(start_e)
        while stack:
            cur = stack.pop()
            comp_edges.append(cur)
            for v in cur.verts:
                comp_verts.add(v)
                for ne in adj.get(v, ()):
                    if ne not in visited:
                        visited.add(ne)
                        stack.append(ne)
        if len(comp_verts) < 3:
            continue
        c = sum((v.co for v in comp_verts), Vector((0.0, 0.0, 0.0))) / float(len(comp_verts))
        cv = bm.verts.new(c)
        for e in comp_edges:
            v0, v1 = e.verts[0], e.verts[1]
            try:
                created.append(bm.faces.new((v0, v1, cv)))
            except ValueError:
                pass
    return created


def decimate_to(obj, target_tris, keep_sharp=True):
    """Collapse-decimate mesh cleanly to target_tris (always selects active object, guaranteed fast)."""
    me = obj.data
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    for _pass in range(3):
        cur = sum(max(0, len(p.vertices) - 2) for p in me.polygons)
        if cur <= int(target_tris * 1.05):
            break
        mod = obj.modifiers.new("Dec", "DECIMATE")
        mod.decimate_type = "COLLAPSE"
        mod.ratio = max(0.0005, min(0.99, float(target_tris) / float(cur)))
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)
    # Remove any loose/non-manifold debris if collapse got stuck above 1.25x target
    cur = sum(max(0, len(p.vertices) - 2) for p in me.polygons)
    if cur > int(target_tris * 1.35):
        mod_r = obj.modifiers.new("Rem", "REMESH")
        mod_r.mode = "VOXEL"
        xs = [v.co.x for v in me.vertices]
        ys = [v.co.y for v in me.vertices]
        zs = [v.co.z for v in me.vertices]
        span = max(0.1, max(max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)))
        mod_r.voxel_size = max(0.02, span / max(8.0, math.sqrt(float(target_tris)) * 0.45))
        bpy.ops.object.modifier_apply(modifier=mod_r.name)
        cur2 = sum(max(0, len(p.vertices) - 2) for p in me.polygons)
        if cur2 > int(target_tris * 1.05):
            mod_d = obj.modifiers.new("DecR", "DECIMATE")
            mod_d.decimate_type = "COLLAPSE"
            mod_d.ratio = max(0.005, min(0.99, float(target_tris) / float(cur2)))
            mod_d.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=mod_d.name)


def ensure_closed_manifold(obj):
    """Close open undersides/holes cleanly (triangle_fill fallback to fan), ensure outward normals."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-3)
    open_edges = [e for e in bm.edges if e.is_boundary]
    if open_edges:
        try:
            bmesh.ops.triangle_fill(bm, use_beauty=True, use_dissolve=False, edges=open_edges)
        except Exception:
            _fan_cap_loops(bm, open_edges)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges[:], dist=1e-5)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    # Ensure positive signed volume
    vol = 0.0
    for f in bm.faces:
        v0, v1, v2 = f.verts[0].co, f.verts[1].co, f.verts[2].co
        vol += v0.dot(v1.cross(v2)) / 6.0
    if vol < 0.0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    bm.to_mesh(obj.data)
    bm.free()


def normalize_and_scale(obj, target_size_xyz, rot_euler=(0.0, 0.0, 0.0), sink=0.45):
    """Rotate, fit bbox cleanly to target_size_xyz (Blender X, Y, Z=height), center XY, sink below z=0."""
    me = obj.data
    rm = Euler(rot_euler).to_matrix().to_4x4()
    me.transform(rm)
    xs = [v.co.x for v in me.vertices]
    ys = [v.co.y for v in me.vertices]
    zs = [v.co.z for v in me.vertices]
    cx, cy = (min(xs) + max(xs)) * 0.5, (min(ys) + max(ys)) * 0.5
    sx = max(1e-4, max(xs) - min(xs))
    sy = max(1e-4, max(ys) - min(ys))
    sz = max(1e-4, max(zs) - min(zs))
    tx, ty, tz = target_size_xyz
    scale_m = Matrix.Diagonal((tx / sx, ty / sy, tz / sz, 1.0))
    me.transform(Matrix.Translation((-cx, -cy, -min(zs))))
    me.transform(scale_m)
    me.transform(Matrix.Translation((0.0, 0.0, -sink)))
    me.update()


def _subdivide_and_relief_cap(bm, new_faces, no, is_bed, undulate, rng_seed, idx):
    """Break up long skinny triangle_fill chords into isotropic facets with sandstone bedding steps."""
    if not new_faces:
        return
    # Iterative midpoint split of long interior edges (bounded passes so runtime stays tiny)
    fresh_layer = bm.faces.layers.int.get("fresh")
    face_set = set(new_faces)
    for _pass in range(4):
        long_edges = []
        seen = set()
        for f in face_set:
            if not f.is_valid:
                continue
            for e in f.edges:
                if e in seen or e.is_boundary:
                    continue
                # Only split edges fully inside the fracture cap (never alter outer boundary seam)
                if not all(lf in face_set for lf in e.link_faces):
                    continue
                seen.add(e)
                if e.calc_length() > 0.42:
                    long_edges.append(e)
        if not long_edges:
            break
        ret = bmesh.ops.subdivide_edges(bm, edges=long_edges, cuts=1, use_grid_fill=False)
        for g in ret["geom"]:
            if isinstance(g, bmesh.types.BMFace):
                face_set.add(g)
                if fresh_layer is not None:
                    g[fresh_layer] = 2 if is_bed else 1
    bmesh.ops.triangulate(bm, faces=[f for f in face_set if f.is_valid])
    # Collect interior-only vertices so the fracture rim stays watertight & flush with the rock body
    cap_verts = set()
    for f in face_set:
        if f.is_valid:
            for v in f.verts:
                if all(lf in face_set for lf in v.link_faces):
                    cap_verts.add(v)
    for v in cap_verts:
        p = v.co
        # Subtle stepped sandstone bedding ledges (zero spiky triangle noise!)
        bed = math.sin(p.z * 5.5 + rng_seed * 0.37 + _noise3(p.x * 0.7, p.y * 0.7, 0.0) * 1.1)
        step = math.copysign(abs(bed) ** 0.7, bed) * (0.022 if not is_bed else 0.012)
        chip = _noise3(p.x * 1.2 + rng_seed, p.y * 1.2 - idx, p.z * 1.4) * (undulate * 0.45)
        v.co -= no * (abs(chip) * 0.40 + (step if not is_bed else abs(step)))


def fracture_slab(obj, planes, undulate=0.06, rng_seed=1):
    """Slice a rock mesh with planar fracture cuts, tagging cut faces with fresh_face=1 (B=0 varnish!).

    planes: list of (plane_co_tuple, plane_no_tuple, is_bedding) — removes geometry on +normal side.
    """
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    fresh_layer = bm.faces.layers.int.get("fresh") or bm.faces.layers.int.new("fresh")
    for f in bm.faces:
        f[fresh_layer] = 0
    for idx, (pco, pno, is_bed) in enumerate(planes):
        co = Vector(pco)
        no = Vector(pno).normalized()
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        ret = bmesh.ops.bisect_plane(
            bm, geom=geom, dist=1e-4, plane_co=co, plane_no=no, clear_outer=True, clear_inner=False
        )
        cut_edges = [g for g in ret["geom_cut"] if isinstance(g, bmesh.types.BMEdge)]
        if cut_edges:
            before_f = set(bm.faces)
            try:
                bmesh.ops.triangle_fill(bm, use_beauty=True, use_dissolve=False, edges=cut_edges)
                new_faces = [f for f in bm.faces if f not in before_f]
            except Exception:
                new_faces = _fan_cap_loops(bm, cut_edges)
            for f in new_faces:
                f[fresh_layer] = 2 if is_bed else 1
            _subdivide_and_relief_cap(bm, new_faces, no, is_bed, undulate, rng_seed, idx)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(obj.data)
    bm.free()


def paint_world_rock_vc(obj, wet_height=0.65, old_dir=None, fresh_override=False):
    """Paint vertex colours for world_surface.gdshaderinc:
      R = dust & soil on upward faces
      G = wet foot (near/below ground z=0)
      B = dark desert varnish on old faces (0.0 on fresh breaks!)
    """
    me = obj.data
    # Remove any UV maps so rock meshes carry zero texture coords if unneeded? Keep minimal? Strip UV maps!
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])

    bm = bmesh.new()
    bm.from_mesh(me)
    fresh_layer = bm.faces.layers.int.get("fresh")
    v_fresh = {}
    for v in bm.verts:
        # Vertex is fresh if majority of adjacent faces are tagged fresh break (1)
        if fresh_override:
            v_fresh[v.index] = True
        elif fresh_layer is not None and v.link_faces:
            f_cnt = sum(1 for f in v.link_faces if f[fresh_layer] == 1)
            v_fresh[v.index] = f_cnt * 2 >= len(v.link_faces)
        else:
            v_fresh[v.index] = False
    bm.free()

    old_vec = Vector(old_dir).normalized() if old_dir is not None else None
    if me.color_attributes:
        for attr in list(me.color_attributes):
            me.color_attributes.remove(attr)
    ca = me.color_attributes.new(name="Color", type="BYTE_COLOR", domain="CORNER")
    me.color_attributes.active_color = ca
    me.color_attributes.render_color_index = 0
    # Compute smooth vertex positions/normals
    for poly in me.polygons:
        fn = poly.normal
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            v = me.vertices[vi]
            vn = v.normal if v.normal.length_squared > 1e-6 else fn
            p = v.co
            nval = _noise3(p.x * 0.85, p.y * 0.85, p.z * 0.85)
            # R = dust/soil on upward-facing planes
            r = max(0.0, min(1.0, (vn.z - 0.12) / 0.68 + nval * 0.14))
            # G = wet foot near/below z = 0
            g_ch = max(0.0, min(1.0, (wet_height - p.z) / max(0.25, wet_height + 0.35) + nval * 0.08))
            # B = dark varnish on old weathered vertical/rounded faces (ZERO on fresh breaks!)
            if v_fresh.get(vi, False):
                b = 0.0
            else:
                vert = max(0.0, 1.0 - max(0.0, vn.z) * 0.85)
                old_bias = 1.0
                if old_vec is not None:
                    old_bias = 0.25 + 0.75 * max(0.0, min(1.0, (vn.dot(old_vec) + 0.2) / 0.9))
                b = max(0.0, min(1.0, (0.55 + 0.40 * vert + nval * 0.15) * old_bias))
            ca.data[li].color = (r, g_ch, b, 1.0)
    # Assign single shared world_rock material with crease-aware shading:
    # fresh breaks stay crisply flat; natural weathered scan faces stay smooth except hard >62 deg ridges.
    mat = make_world_rock_material()
    me.materials.clear()
    me.materials.append(mat)
    v_polys = {}
    for p_idx, poly in enumerate(me.polygons):
        poly.material_index = 0
        for vi in poly.vertices:
            v_polys.setdefault(vi, []).append(p_idx)
    cos_thresh = math.cos(math.radians(62.0))
    for p_idx, poly in enumerate(me.polygons):
        f_fresh = sum(1 for vi in poly.vertices if v_fresh.get(vi, False))
        if f_fresh > 0:
            poly.use_smooth = False
            continue
        pn = poly.normal
        sharp = False
        for vi in poly.vertices:
            for ni in v_polys.get(vi, ()):
                if ni != p_idx and pn.dot(me.polygons[ni].normal) < cos_thresh:
                    sharp = True
                    break
            if sharp:
                break
        poly.use_smooth = not sharp


def set_flat_or_smooth(obj, smooth=False):
    for p in obj.data.polygons:
        p.use_smooth = smooth


def export_glb(obj, stem, out_dir=OUT_DIR):
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, f"{stem}.glb")
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_normals=True,
        export_texcoords=False,
        export_vertex_color="ACTIVE",
        export_extras=False,
        export_animations=False,
        export_cameras=False,
        export_lights=False,
    )
    tris = sum(max(0, len(p.vertices) - 2) for p in obj.data.polygons)
    print(f"RUBBLE_EXPORT {stem}: {tris} tris -> {path}")
    return tris


def make_solid_copy(obj, stem, target_tris=180, out_dir=OUT_DIR):
    """Create a tight closed simple solid `<id>_solid.glb` within 0.2 m of the visual mesh."""
    dup = obj.copy()
    dup.data = obj.data.copy()
    dup.name = f"{stem}_solid"
    bpy.context.collection.objects.link(dup)
    decimate_to(dup, target_tris)
    ensure_closed_manifold(dup)
    # Keep solid super simple & clean (single world_rock material, flat shaded)
    mat = make_world_rock_material()
    dup.data.materials.clear()
    dup.data.materials.append(mat)
    tris = export_glb(dup, f"{stem}_solid", out_dir=out_dir)
    bpy.data.objects.remove(dup, do_unlink=True)
    return tris


def export_lods(base_obj, stem, lod_tris=(3000, 900, 200), wet_height=0.65, old_dir=None, solid=False, out_dir=OUT_DIR):
    """Export LOD0, _lod1, _lod2 (and optional _solid) from the high-res cut scan."""
    # LOD0
    l0 = base_obj.copy()
    l0.data = base_obj.data.copy()
    l0.name = stem
    bpy.context.collection.objects.link(l0)
    decimate_to(l0, lod_tris[0])
    keep_largest_component(l0)
    ensure_closed_manifold(l0)
    paint_world_rock_vc(l0, wet_height=wet_height, old_dir=old_dir)
    t0 = export_glb(l0, stem, out_dir=out_dir)

    # Solid (derived from LOD0 for tight <0.2 m fit!)
    ts = make_solid_copy(l0, stem, target_tris=min(200, max(96, lod_tris[2])), out_dir=out_dir) if solid else 0

    # LOD1
    l1 = l0.copy()
    l1.data = l0.data.copy()
    l1.name = f"{stem}_lod1"
    bpy.context.collection.objects.link(l1)
    decimate_to(l1, lod_tris[1])
    keep_largest_component(l1)
    ensure_closed_manifold(l1)
    paint_world_rock_vc(l1, wet_height=wet_height, old_dir=old_dir)
    t1 = export_glb(l1, f"{stem}_lod1", out_dir=out_dir)

    # LOD2
    l2 = l1.copy()
    l2.data = l1.data.copy()
    l2.name = f"{stem}_lod2"
    bpy.context.collection.objects.link(l2)
    decimate_to(l2, lod_tris[2])
    keep_largest_component(l2)
    ensure_closed_manifold(l2)
    paint_world_rock_vc(l2, wet_height=wet_height, old_dir=old_dir)
    t2 = export_glb(l2, f"{stem}_lod2", out_dir=out_dir)

    for o in (l0, l1, l2):
        bpy.data.objects.remove(o, do_unlink=True)
    return (t0, t1, t2, ts)


def print_dims(obj, stem):
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    print(f"RUBBLE_DIMS {stem}: X=[{min(xs):.2f},{max(xs):.2f}] Y=[{min(ys):.2f},{max(ys):.2f}] Z=[{min(zs):.2f},{max(zs):.2f}] "
          f"size=({max(xs)-min(xs):.2f} x {max(ys)-min(ys):.2f} x {max(zs)-min(zs):.2f} m)")
