"""Shared Blender 5.3 helpers for The Mind's clockwork parts (mn_*.glb).

Coordinate convention:
  Blender (+X right, +Y forward, +Z up) exports via glTF export_yup=True to
  Godot   (+X right, -Z forward, +Y up).

So:
  - Godot -Z (facing the clock / facing the ball) is Blender +Y.
  - Godot +Z (clock head front face) is Blender -Y.
  - Godot +Y (up) is Blender +Z.
  - Godot X axis (hinge axis) is Blender X axis.

Material slots (all dimmable/clear, zero baked light, zero text except numerals):
  mn_iron       — blue-grey cast iron (sRGB 88,101,112), worn at edges via vertex colour R
  mn_brass      — yellow brass (sRGB 186,148,82), polished 0.28 / aged corner 0.60
  mn_enamel     — cream enamel (sRGB 226,217,196), roughness 0.18, chipped edges
  mn_oiled_iron — dark oiled steel (shafts, teeth flanks, chain, hinge pins, frame ribs)
  mn_leather    — thick worn split leather (gloves, palm darker/shinier via vertex colour)
  mn_cuff_band  — cuff identification band (4 gloves vary this slot)
  mn_guide      — bright brass/cream wayfinding chevron / hook ring material
  mn_sign_plate — heavy cast enamel stop plate on the glove's palm (game lights on block)
  mn_sign_bar   — horizontal bar across the glove's stop plate
  mn_glass      — dial / gauge glass cover
  mn_lamp_lit   — dimmable warm dial/window/lamp glow (fight dims one notch on victory)
  lamp_glass    — warning lamp round glass (dull dark red off; #ff3420 only when attacking)
"""
import math
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

HERE = Path(__file__).resolve().parent
SKETCH = HERE.parents[2]
OUT_DIR = SKETCH / "assets/models/world_three"

SLOT_LOOKS = {
    # name: (sRGB hex, metallic, roughness, emission_hex_or_None)
    "mn_iron":       ("586570", 0.52, 0.56, None),
    "mn_brass":      ("c8ae58", 0.86, 0.30, None),
    "mn_enamel":     ("e8e0cc", 0.06, 0.24, None),
    "mn_oiled_iron": ("232c3b", 0.82, 0.36, None),
    "mn_leather":    ("5a3c28", 0.04, 0.68, None),
    "mn_cuff_band":  ("3a4f5e", 0.12, 0.62, None),
    "mn_guide":      ("e6d47a", 0.65, 0.32, "d8c858"),
    "mn_sign_plate": ("1d2224", 0.38, 0.62, None),
    "mn_sign_bar":   ("a3b3c3", 0.28, 0.42, "6c8296"),
    "mn_glass":      ("d8e6ea", 0.10, 0.08, None),
    "mn_lamp_lit":   ("f5deb0", 0.05, 0.25, "f2c97a"),
    "mn_weak_green": ("34b858", 0.08, 0.24, "34d864"),
    "lamp_glass":    ("3c1412", 0.08, 0.20, None),
}

_mat_cache = {}


def srgb_to_lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_rgba(h, a=1.0):
    return tuple(srgb_to_lin(int(h[i:i + 2], 16) / 255.0) for i in (0, 2, 4)) + (a,)


def clear_scene():
    _mat_cache.clear()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = 30
    scene.frame_start = 0
    return scene


def mat(slot_name):
    if slot_name in _mat_cache:
        return _mat_cache[slot_name]
    col_hex, metal, rough, em_hex = SLOT_LOOKS[slot_name]
    m = bpy.data.materials.new(name=slot_name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = hex_rgba(col_hex)
    bsdf.inputs["Metallic"].default_value = metal
    bsdf.inputs["Roughness"].default_value = rough
    if em_hex:
        bsdf.inputs["Emission Color"].default_value = hex_rgba(em_hex)
        bsdf.inputs["Emission Strength"].default_value = 0.65
    if slot_name == "mn_glass":
        bsdf.inputs["Alpha"].default_value = 0.12
        m.blend_method = "BLEND" if hasattr(m, "blend_method") else "HASHED"
    _mat_cache[slot_name] = m
    return m


def make_obj(name, bm, slot_name=None, parent=None, loc=(0, 0, 0), rot=(0, 0, 0)):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    uv_layer = bm.loops.layers.uv.verify()
    col_layer = bm.loops.layers.color.get("Color") or bm.loops.layers.color.new("Color")
    # Compute edge wear from sharp bmesh edges into vertex colour R, clamped down on small beveled boxes
    # by measuring deviation of face normal from the vertex's average normal so flat enamel faces stay clean!
    bm.verts.ensure_lookup_table()
    bm.normal_update()
    edge_score = {}
    for e in bm.edges:
        if len(e.link_faces) == 2:
            ang = e.calc_face_angle(0.0)
            w = min(1.0, max(0.0, (ang - 0.65) / 1.05))
            if w > 0.0:
                for v in e.verts:
                    prev = edge_score.get(v, 0.0)
                    if w > prev:
                        edge_score[v] = w
    # Default triplanar box UV in metres so surface scans tile cleanly without stretching.
    for f in bm.faces:
        n = f.normal
        an = (abs(n.x), abs(n.y), abs(n.z))
        for loop in f.loops:
            v = loop.vert.co
            if an[2] >= an[0] and an[2] >= an[1]:
                loop[uv_layer].uv = (v.x * 0.5, v.y * 0.5)
            elif an[0] >= an[1]:
                loop[uv_layer].uv = (v.y * 0.5, v.z * 0.5)
            else:
                loop[uv_layer].uv = (v.x * 0.5, v.z * 0.5)
            vn = loop.vert.normal
            curv = max(0.0, min(1.0, (1.0 - max(0.0, n.dot(vn))) * 2.2))
            e_val = edge_score.get(loop.vert, 0.0) * curv
            loop[col_layer] = (e_val, 0.0, 0.0, 1.0)
    mesh = bpy.data.meshes.new(name + "_mesh")
    bm.to_mesh(mesh)
    bm.free()
    # Explicitly activate the vertex Color attribute so Blender 5.3 glTF exports real edge-wear values (not 1,1,1,1!)
    if len(mesh.color_attributes) > 0:
        mesh.color_attributes.active_color_index = 0
        mesh.color_attributes.render_color_index = 0
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    if slot_name:
        obj.data.materials.append(mat(slot_name))
    obj.location = loc
    obj.rotation_euler = rot
    if parent:
        obj.parent = parent
    return obj


def add_box(bm, center, size, bevel=0.0, segs=1, rot_euler=(0, 0, 0), mat_idx=0):
    xform = Matrix.Translation(center) @ Euler(rot_euler).to_matrix().to_4x4() @ Matrix.Diagonal((*size, 1.0))
    res = bmesh.ops.create_cube(bm, size=1.0, matrix=xform)
    verts = res["verts"]
    edges = list({e for v in verts for e in v.link_edges})
    faces = list({f for v in verts for f in v.link_faces})
    for f in faces:
        f.material_index = mat_idx
    if bevel > 0.0:
        b = bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=segs, affect="EDGES", clamp_overlap=True)
        for f in b.get("faces", []):
            f.material_index = mat_idx
    return verts


def add_cyl(bm, center, r1, r2, depth, segs=16, rot_euler=(0, 0, 0), cap=True, mat_idx=0):
    xform = Matrix.Translation(center) @ Euler(rot_euler).to_matrix().to_4x4()
    res = bmesh.ops.create_cone(bm, cap_ends=cap, cap_tris=False, segments=segs,
                                radius1=r1, radius2=r2, depth=depth, matrix=xform)
    for v in res["verts"]:
        for f in v.link_faces:
            f.material_index = mat_idx
            if len(f.verts) == 4:
                f.smooth = True
    return res["verts"]


def add_rivet_row(bm, p0, p1, normal, count, radius=0.032, height=0.022, mat_idx=0):
    p0 = Vector(p0)
    p1 = Vector(p1)
    n = Vector(normal).normalized()
    q = Vector((0, 0, 1)).rotation_difference(n).to_matrix().to_4x4()
    for i in range(count):
        t = 0.0 if count == 1 else i / (count - 1)
        pos = p0.lerp(p1, t) + n * (height * 0.4)
        res = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=6,
                                    radius1=radius, radius2=radius * 0.72, depth=height,
                                    matrix=Matrix.Translation(pos) @ q)
        for v in res["verts"]:
            for f in v.link_faces:
                f.material_index = mat_idx


def add_toothed_arc(bm, center, r_inner, r_outer, width, a_start, a_end, num_teeth,
                    tooth_h=0.14, axis="X", mat_idx=0):
    """Build a solid curved toothed quadrant/gear arc (for bascule bridge ramp & turret clockworks)."""
    cx, cy, cz = center
    segs = max(8, num_teeth * 2)
    rings = []
    for i in range(segs + 1):
        a = a_start + (a_end - a_start) * (i / segs)
        ca, sa = math.cos(a), math.sin(a)
        if axis == "X":
            p_in = Vector((cx, cy + ca * r_inner, cz + sa * r_inner))
            p_out = Vector((cx, cy + ca * r_outer, cz + sa * r_outer))
            off = Vector((width * 0.5, 0, 0))
        else:
            p_in = Vector((cx + ca * r_inner, cy + sa * r_inner, cz))
            p_out = Vector((cx + ca * r_outer, cy + sa * r_outer, cz))
            off = Vector((0, 0, width * 0.5))
        rings.append((
            bm.verts.new(p_in - off), bm.verts.new(p_out - off),
            bm.verts.new(p_out + off), bm.verts.new(p_in + off),
        ))
    for i in range(segs):
        a0, a1, a2, a3 = rings[i]
        b0, b1, b2, b3 = rings[i + 1]
        for quad in ((a0, b0, b1, a1), (a1, b1, b2, a2), (a2, b2, b3, a3), (a3, b3, b0, a0)):
            f = bm.faces.new(quad)
            f.material_index = mat_idx
    for cap in ((rings[0][3], rings[0][2], rings[0][1], rings[0][0]),
                (rings[-1][0], rings[-1][1], rings[-1][2], rings[-1][3])):
        f = bm.faces.new(cap)
        f.material_index = mat_idx
    # Add beveled involute-like teeth along the outer perimeter
    if tooth_h > 0.0 and num_teeth > 0:
        da = (a_end - a_start) / num_teeth
        for t_i in range(num_teeth):
            at = a_start + (t_i + 0.5) * da
            ca, sa = math.cos(at), math.sin(at)
            rm = r_outer + tooth_h * 0.45
            chord = max(0.04, r_outer * abs(da) * 0.46)
            if axis == "X":
                pos = (cx, cy + ca * rm, cz + sa * rm)
                add_box(bm, pos, (width * 0.94, chord, tooth_h), bevel=min(0.012, chord * 0.14),
                        rot_euler=(at - math.pi * 0.5, 0, 0), mat_idx=mat_idx)
            else:
                pos = (cx + ca * rm, cy + sa * rm, cz)
                add_box(bm, pos, (chord, tooth_h, width * 0.94), bevel=min(0.012, chord * 0.14),
                        rot_euler=(0, 0, at - math.pi * 0.5), mat_idx=mat_idx)


def new_empty(name, parent=None, loc=(0, 0, 0), rot=(0, 0, 0)):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = 0.25
    e.location = loc
    e.rotation_euler = rot
    bpy.context.scene.collection.objects.link(e)
    if parent:
        e.parent = parent
    return e


def add_warning_lamp(parent, loc, name="WarningLamp", diameter=1.2, facing_godot_neg_z=True):
    """Caged boss work lamp (warning-lamp.md): dark steel hood + cage, thin cream band, round lamp_glass.
    Empty `name` sits at the middle of the glass with -Z pointing toward the blow in Godot (+Y in Blender)."""
    r = diameter * 0.5
    depth = diameter * 0.48
    root = new_empty(name + "_Housing", parent=parent, loc=loc)
    bm_body = bmesh.new()
    # Cylindrical hood pointing along Blender +Y (= Godot -Z) when facing_godot_neg_z else -Y
    sgn = 1.0 if facing_godot_neg_z else -1.0
    add_cyl(bm_body, (0, -sgn * depth * 0.42, 0), r * 0.92, r * 1.04, depth, 20, rot_euler=(math.pi * 0.5 * sgn, 0, 0))
    # Rear flange & protective front rim
    add_cyl(bm_body, (0, -sgn * depth * 0.85, 0), r * 0.72, r * 0.92, depth * 0.22, 16, rot_euler=(math.pi * 0.5 * sgn, 0, 0))
    # 6 wire cage ribs across the lens face
    for k in range(3):
        ang = math.pi * k / 3.0
        add_box(bm_body, (0, sgn * depth * 0.14, 0), (diameter * 0.98, 0.045, 0.045), rot_euler=(0, ang, 0))
    make_obj(name + "_Steel", bm_body, "mn_oiled_iron", parent=root)

    bm_band = bmesh.new()
    add_cyl(bm_band, (0, -sgn * depth * 0.18, 0), r * 1.055, r * 1.055, diameter * 0.10, 20, rot_euler=(math.pi * 0.5, 0, 0))
    make_obj(name + "_Band", bm_band, "mn_enamel", parent=root)

    bm_glass = bmesh.new()
    add_cyl(bm_glass, (0, sgn * depth * 0.02, 0), r * 0.88, r * 0.88, 0.08, 20, rot_euler=(math.pi * 0.5, 0, 0))
    make_obj(name + "_Glass", bm_glass, "lamp_glass", parent=root)

    # Empty at the exact middle of the glass; Godot -Z = Blender +Y (identity rotation when facing_godot_neg_z).
    rot_e = (0, 0, 0) if facing_godot_neg_z else (0, 0, math.pi)
    lamp_empty = new_empty(name, parent=root, loc=(0, sgn * depth * 0.04, 0), rot=rot_e)
    return lamp_empty


def export_glb(filename, out_dir=OUT_DIR, export_anims=True):
    out_dir = Path(out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    path = out_dir / filename
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(
        filepath=str(path),
        export_format="GLB",
        export_yup=True,
        export_apply=False,
        export_animations=export_anims,
        export_animation_mode="NLA_TRACKS" if export_anims else "ACTIONS",
        export_nla_strips_merged_animation_name="Animation",
        export_force_sampling=True,
        export_frame_range=False,
        export_attributes=True,
        export_vertex_color="ACTIVE",
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
    )
    print(f"EXPORTED {path} ({path.stat().st_size} bytes)")
    return path
