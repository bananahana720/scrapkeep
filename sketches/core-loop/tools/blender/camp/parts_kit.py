"""Shared Blender helpers for Camp salvage parts (Modeller B).

Axis convention:
  Build in Blender Z-up, front (player approach) facing -Y, right facing +X.
  glTF export (export_yup=True) maps Blender (x, y, z) -> glTF (x, z, -y):
    +Y up, front facing +Z, right facing +X.

Material convention:
  Slot names pick Camp's world-space tiled surfaces in camp_kit.gd:
    camp_iron, camp_plate, camp_worn, camp_timber, camp_plank, camp_new_plank,
    camp_concrete, camp_canvas, camp_leather, camp_denim, camp_copper, camp_brass,
    camp_bulb, camp_lamp, camp_window, camp_ember.
  Exactly one vertex colour layer ("Color", exported as COLOR_0):
    R = red canyon dust, G = wet / oil, B = rust / soot (linear 0..1).
    For cloth parts, R = wind freedom (0 at pinned corners/lines).
"""

import json
import math
import os
import random
import struct
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
BLENDER_ROOT = os.path.normpath(os.path.join(HERE, ".."))
SKETCH = os.path.normpath(os.path.join(BLENDER_ROOT, "..", ".."))
CAMP_MODELS = os.path.join(SKETCH, "assets", "models", "camp")

if BLENDER_ROOT not in sys.path:
    sys.path.insert(0, BLENDER_ROOT)
import common  # noqa: E402

# Preview base linear-ish sRGB colours, roughness, and metallic per Camp slot.
# Used both as clean glTF fallback values and as preview bases under Camp's light.
CAMP_SLOTS = {
    "camp_iron":      {"rgb": (0.28, 0.28, 0.30), "rough": 0.56, "metal": 0.85},
    "camp_plate":     {"rgb": (0.44, 0.25, 0.16), "rough": 0.74, "metal": 0.45},
    "camp_worn":      {"rgb": (0.64, 0.62, 0.59), "rough": 0.28, "metal": 0.94},
    "camp_timber":    {"rgb": (0.33, 0.25, 0.18), "rough": 0.88, "metal": 0.00},
    "camp_plank":     {"rgb": (0.43, 0.39, 0.33), "rough": 0.90, "metal": 0.00},
    "camp_new_plank": {"rgb": (0.57, 0.45, 0.30), "rough": 0.82, "metal": 0.00},
    "camp_concrete":  {"rgb": (0.48, 0.45, 0.40), "rough": 0.93, "metal": 0.00},
    "camp_canvas":    {"rgb": (0.58, 0.52, 0.41), "rough": 0.92, "metal": 0.00},
    "camp_leather":   {"rgb": (0.32, 0.19, 0.11), "rough": 0.72, "metal": 0.00},
    "camp_denim":     {"rgb": (0.21, 0.27, 0.36), "rough": 0.90, "metal": 0.00},
    "camp_copper":    {"rgb": (0.78, 0.43, 0.26), "rough": 0.36, "metal": 0.90},
    "camp_brass":     {"rgb": (0.68, 0.52, 0.24), "rough": 0.34, "metal": 0.90},
    "camp_bulb":      {"rgb": (1.00, 0.84, 0.54), "rough": 0.18, "metal": 0.00, "emit": 2.4},
    "camp_lamp":      {"rgb": (1.00, 0.76, 0.42), "rough": 0.22, "metal": 0.00, "emit": 2.0},
    "camp_window":    {"rgb": (1.00, 0.72, 0.36), "rough": 0.16, "metal": 0.00, "emit": 1.6},
    "camp_ember":     {"rgb": (0.95, 0.28, 0.06), "rough": 0.85, "metal": 0.00, "emit": 1.8},
    "world_rock_loose": {"rgb": (0.42, 0.30, 0.22), "rough": 0.94, "metal": 0.00},
}


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_material(slot, preview=False, mat=None):
    if mat is None:
        name = slot
        mat = bpy.data.materials.get(name)
        if mat is not None and not preview:
            return mat
        if mat is None:
            mat = bpy.data.materials.new(name)
    spec = CAMP_SLOTS[slot]
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])

    r, g, b = spec["rgb"]
    lin = (*common.to_linear((r, g, b)), 1.0)
    bsdf.inputs["Base Color"].default_value = lin
    bsdf.inputs["Roughness"].default_value = spec["rough"]
    bsdf.inputs["Metallic"].default_value = spec["metal"]
    if spec.get("emit"):
        bsdf.inputs["Emission Color"].default_value = lin
        bsdf.inputs["Emission Strength"].default_value = spec["emit"]

    if preview:
        # Visualize the R=dust, G=wet/oil, B=rust/soot mask directly in Camp-light previews.
        vcol = nt.nodes.new("ShaderNodeVertexColor")
        vcol.layer_name = "Color"
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(vcol.outputs["Color"], sep.inputs["Color"])

        # Add subtle world-space grain so metal/wood/concrete read naturally at 1 m.
        tc = nt.nodes.new("ShaderNodeTexCoord")
        noise = nt.nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = 9.0 if "iron" in slot or "plate" in slot else 14.0
        noise.inputs["Detail"].default_value = 6.0
        noise.inputs["Roughness"].default_value = 0.65
        nt.links.new(tc.outputs["Object"], noise.inputs["Vector"])

        base_var = nt.nodes.new("ShaderNodeMix")
        base_var.data_type = "RGBA"
        base_var.blend_type = "MULTIPLY"
        base_var.inputs["Factor"].default_value = 0.24
        base_var.inputs["A"].default_value = lin
        nt.links.new(noise.outputs["Fac"], base_var.inputs["B"])

        # B = rust/soot darkening & warm oxide shift (subtle enough to show bevels and rivets).
        rust_col = (*common.to_linear((0.36, 0.16, 0.08)), 1.0) if "iron" in slot or "plate" in slot else (*common.to_linear((0.15, 0.11, 0.09)), 1.0)
        mix_b = nt.nodes.new("ShaderNodeMix")
        mix_b.data_type = "RGBA"
        mul_b = nt.nodes.new("ShaderNodeMath")
        mul_b.operation = "MULTIPLY"
        mul_b.inputs[1].default_value = 0.72
        nt.links.new(sep.outputs["Blue"], mul_b.inputs[0])
        mix_b.inputs["B"].default_value = rust_col
        nt.links.new(mul_b.outputs["Value"], mix_b.inputs["Factor"])
        nt.links.new(base_var.outputs["Result"], mix_b.inputs["A"])

        # G = wet/oil darkening (stronger contrast on back of flume staves and oil spots).
        wet_mul = nt.nodes.new("ShaderNodeMix")
        wet_mul.data_type = "RGBA"
        wet_mul.blend_type = "MULTIPLY"
        wet_mul.inputs["B"].default_value = (*common.to_linear((0.28, 0.24, 0.20)), 1.0)
        nt.links.new(sep.outputs["Green"], wet_mul.inputs["Factor"])
        nt.links.new(mix_b.outputs["Result"], wet_mul.inputs["A"])

        # R = red canyon dust on upward corners and lowest 0.4 m.
        dust_col = (*common.to_linear((0.52, 0.29, 0.17)), 1.0)
        mix_r = nt.nodes.new("ShaderNodeMix")
        mix_r.data_type = "RGBA"
        mix_r.inputs["B"].default_value = dust_col
        mul_r = nt.nodes.new("ShaderNodeMath")
        mul_r.operation = "MULTIPLY"
        mul_r.inputs[1].default_value = 0.72
        nt.links.new(sep.outputs["Red"], mul_r.inputs[0])
        nt.links.new(mul_r.outputs["Value"], mix_r.inputs["Factor"])
        nt.links.new(wet_mul.outputs["Result"], mix_r.inputs["A"])
        nt.links.new(mix_r.outputs["Result"], bsdf.inputs["Base Color"])

        # Dust raises roughness, wet/oil lowers it slightly.
        rough_add = nt.nodes.new("ShaderNodeMath")
        rough_add.operation = "ADD"
        rough_add.use_clamp = True
        rough_add.inputs[0].default_value = spec["rough"]
        r_dust = nt.nodes.new("ShaderNodeMath")
        r_dust.operation = "MULTIPLY"
        r_dust.inputs[1].default_value = 0.22
        nt.links.new(sep.outputs["Red"], r_dust.inputs[0])
        nt.links.new(r_dust.outputs["Value"], rough_add.inputs[1])

        rough_sub = nt.nodes.new("ShaderNodeMath")
        rough_sub.operation = "SUBTRACT"
        rough_sub.use_clamp = True
        r_wet = nt.nodes.new("ShaderNodeMath")
        r_wet.operation = "MULTIPLY"
        r_wet.inputs[1].default_value = 0.30
        nt.links.new(sep.outputs["Green"], r_wet.inputs[0])
        nt.links.new(rough_add.outputs["Value"], rough_sub.inputs[0])
        nt.links.new(r_wet.outputs["Value"], rough_sub.inputs[1])
        nt.links.new(rough_sub.outputs["Value"], bsdf.inputs["Roughness"])

        # Reduce metallic under dust/rust so dust reads chalky matte.
        if spec["metal"] > 0.0:
            m_mask = nt.nodes.new("ShaderNodeMath")
            m_mask.operation = "MAXIMUM"
            nt.links.new(sep.outputs["Red"], m_mask.inputs[0])
            nt.links.new(sep.outputs["Blue"], m_mask.inputs[1])
            m_inv = nt.nodes.new("ShaderNodeMath")
            m_inv.operation = "SUBTRACT"
            m_inv.use_clamp = True
            m_inv.inputs[0].default_value = 1.0
            nt.links.new(m_mask.outputs["Value"], m_inv.inputs[1])
            m_out = nt.nodes.new("ShaderNodeMath")
            m_out.operation = "MULTIPLY"
            m_out.inputs[1].default_value = spec["metal"]
            nt.links.new(m_inv.outputs["Value"], m_out.inputs[0])
            nt.links.new(m_out.outputs["Value"], bsdf.inputs["Metallic"])

        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = 0.14
        bump.inputs["Distance"].default_value = 0.015
        nt.links.new(noise.outputs["Fac"], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])

    return mat


class CampPart:
    """Bmesh builder emitting clean named Camp slots and one linear COLOR_0 mask."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.float_color.new("Color")
        self.slots = []

    def _slot_idx(self, slot):
        if slot not in CAMP_SLOTS:
            raise ValueError(f"Unknown Camp material slot: {slot}")
        if slot not in self.slots:
            self.slots.append(slot)
        return self.slots.index(slot)

    def _new_faces(self, verts):
        self.bm.faces.index_update()
        return sorted({f for v in verts for f in v.link_faces}, key=lambda f: f.index)

    def paint(self, faces, slot, rgb=(0.0, 0.0, 0.0)):
        idx = self._slot_idx(slot)
        c = (float(rgb[0]), float(rgb[1]), float(rgb[2]), 1.0)
        for f in faces:
            f.material_index = idx
            for loop in f.loops:
                loop[self.col] = c
        return faces

    def box(self, slot, size, loc=(0, 0, 0), rot=(0, 0, 0), rgb=(0, 0, 0), bevel=0.0):
        before = set(self.bm.faces) if bevel > 0.0 else None
        res = bmesh.ops.create_cube(self.bm, size=1.0, matrix=common.mtx(loc, rot, size))
        faces = self._new_faces(res["verts"])
        if bevel > 0.0:
            edges = sorted({e for f in faces for e in f.edges}, key=lambda e: e.index)
            bmesh.ops.bevel(
                self.bm, geom=edges, offset=bevel, offset_type="OFFSET",
                segments=1, profile=0.5, affect="EDGES", clamp_overlap=True,
            )
            self.bm.faces.index_update()
            faces = sorted((f for f in self.bm.faces if f not in before), key=lambda f: f.index)
        return self.paint(faces, slot, rgb)

    def cyl(self, slot, r1, r2, depth, segs=12, loc=(0, 0, 0), rot=(0, 0, 0), rgb=(0, 0, 0), caps=True):
        res = bmesh.ops.create_cone(
            self.bm, cap_ends=caps, cap_tris=False, segments=segs,
            radius1=r1, radius2=r2, depth=depth, matrix=common.mtx(loc, rot),
        )
        return self.paint(self._new_faces(res["verts"]), slot, rgb)

    def rod(self, slot, a, b, r, segs=8, r2=None, rgb=(0, 0, 0)):
        m, length = common.aim(a, b)
        res = bmesh.ops.create_cone(
            self.bm, cap_ends=True, cap_tris=False, segments=segs,
            radius1=r, radius2=r if r2 is None else r2, depth=length, matrix=m,
        )
        return self.paint(self._new_faces(res["verts"]), slot, rgb)

    def beam(self, slot, a, b, w, h=None, roll=0.0, rgb=(0, 0, 0), bevel=0.0):
        before = set(self.bm.faces) if bevel > 0.0 else None
        m, length = common.aim(a, b)
        s = common.mtx((0, 0, 0), (0, 0, roll), (w, h if h is not None else w, length))
        res = bmesh.ops.create_cube(self.bm, size=1.0, matrix=m @ s)
        faces = self._new_faces(res["verts"])
        if bevel > 0.0:
            edges = sorted({e for f in faces for e in f.edges}, key=lambda e: e.index)
            bmesh.ops.bevel(
                self.bm, geom=edges, offset=bevel, offset_type="OFFSET",
                segments=1, profile=0.5, affect="EDGES", clamp_overlap=True,
            )
            self.bm.faces.index_update()
            faces = sorted((f for f in self.bm.faces if f not in before), key=lambda f: f.index)
        return self.paint(faces, slot, rgb)

    def l_angle(self, slot, a, b, leg, thick, roll=0.0, rgb=(0, 0, 0)):
        """Real L-section angle iron with visible wall thickness from a to b."""
        m, length = common.aim(a, b)
        m_roll = m @ Euler((0.0, 0.0, roll)).to_matrix().to_4x4()
        outline = [
            (0.0, 0.0),
            (leg, 0.0),
            (leg, thick),
            (thick, thick),
            (thick, leg),
            (0.0, leg),
        ]
        # Shift centroid near corner so it nests cleanly on frames.
        lo = [self.bm.verts.new(m_roll @ Vector((x, y, -length * 0.5))) for x, y in outline]
        hi = [self.bm.verts.new(m_roll @ Vector((x, y, length * 0.5))) for x, y in outline]
        faces = [self.bm.faces.new(list(reversed(lo))), self.bm.faces.new(hi)]
        n = len(outline)
        for i in range(n):
            j = (i + 1) % n
            faces.append(self.bm.faces.new((lo[i], lo[j], hi[j], hi[i])))
        return self.paint(faces, slot, rgb)

    def prism(self, slot, outline, depth, matrix=None, rgb=(0, 0, 0)):
        m = matrix if matrix is not None else Matrix.Identity(4)
        lo = [self.bm.verts.new(m @ Vector((x, y, -depth * 0.5))) for x, y in outline]
        hi = [self.bm.verts.new(m @ Vector((x, y, depth * 0.5))) for x, y in outline]
        faces = [self.bm.faces.new(list(reversed(lo))), self.bm.faces.new(hi)]
        n = len(outline)
        for i in range(n):
            j = (i + 1) % n
            faces.append(self.bm.faces.new((lo[i], lo[j], hi[j], hi[i])))
        return self.paint(faces, slot, rgb)

    def ring(self, slot, r_in, r_out, depth, segs=16, loc=(0, 0, 0), rot=(0, 0, 0),
             rgb=(0, 0, 0), arc=(0.0, 2.0 * math.pi)):
        m = common.mtx(loc, rot)
        closed = abs(arc[1] - arc[0] - 2.0 * math.pi) < 1e-6
        steps = segs if closed else segs + 1
        rows = []
        for k in range(steps):
            a = arc[0] + (arc[1] - arc[0]) * k / segs
            ca, sa = math.cos(a), math.sin(a)
            quad = [(r_in, -depth * 0.5), (r_out, -depth * 0.5),
                    (r_out, depth * 0.5), (r_in, depth * 0.5)]
            rows.append([self.bm.verts.new(m @ Vector((r * ca, r * sa, z))) for r, z in quad])
        faces = []
        count = steps if closed else steps - 1
        for k in range(count):
            a, b = rows[k], rows[(k + 1) % steps]
            for i in range(4):
                j = (i + 1) % 4
                faces.append(self.bm.faces.new((a[i], b[i], b[j], a[j])))
        if not closed:
            faces.append(self.bm.faces.new(list(reversed(rows[0]))))
            faces.append(self.bm.faces.new(rows[-1]))
        return self.paint(faces, slot, rgb)

    def rivet(self, slot, loc, normal, r=0.018, h=0.014, segs=6, rgb=(0, 0, 0)):
        """Domed rivet head sitting flush on a surface normal."""
        n = Vector(normal).normalized()
        p = Vector(loc)
        m, _ = common.aim(p - n * 0.006, p + n * h)
        # Base cylinder + slightly narrower dome cap
        res = bmesh.ops.create_cone(
            self.bm, cap_ends=True, cap_tris=False, segments=segs,
            radius1=r, radius2=r * 0.62, depth=h + 0.006, matrix=m,
        )
        return self.paint(self._new_faces(res["verts"]), slot, rgb)

    def hex_bolt(self, slot, loc, normal, r=0.022, h=0.018, rgb=(0, 0, 0)):
        n = Vector(normal).normalized()
        p = Vector(loc)
        faces = self.rod(slot, p - n * 0.004, p + n * h, r, segs=6, rgb=rgb)
        faces += self.rod(slot, p - n * 0.004, p + n * (h * 0.25), r * 1.28, segs=6, rgb=rgb)
        return faces

    def import_scan(self, slot, gltf_path, center, target_size, rot=(0, 0, 0), target_tris=120,
                    rgb_fn=None, sink_z=None, scale_xyz=None):
        """Import a CC0 glTF/GLB scan, decimate to target_tris, normalize scale & position,
        strip extra attributes, paint single Color layer via rgb_fn(world_co, normal), and merge."""
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=gltf_path)
        imported = [o for o in set(bpy.data.objects) - before if o.type == "MESH" and o.data is not None]
        if not imported:
            raise RuntimeError(f"No mesh found in scan: {gltf_path}")
        # Join multiple submeshes if present.
        bpy.ops.object.select_all(action="DESELECT")
        for o in imported:
            o.select_set(True)
        bpy.context.view_layer.objects.active = imported[0]
        if len(imported) > 1:
            bpy.ops.object.join()
        obj = bpy.context.view_layer.objects.active
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

        # Weld UV/normal split vertices from glTF import so decimation actually collapses cleanly.
        tmp_w = bmesh.new()
        tmp_w.from_mesh(obj.data)
        bmesh.ops.remove_doubles(tmp_w, verts=tmp_w.verts, dist=1e-3)
        tmp_w.to_mesh(obj.data)
        tmp_w.free()
        obj.data.update()

        # Decimate cleanly using Blender's collapse modifier (support high-poly 100k+ scans).
        cur_tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
        if cur_tris > target_tris and target_tris > 8:
            mod = obj.modifiers.new("dec", "DECIMATE")
            mod.decimate_type = "COLLAPSE"
            mod.ratio = max(0.0002, min(1.0, float(target_tris) / float(cur_tris)))
            mod.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=mod.name)
            # Second light collapse if topology stalled slightly above target.
            rem_tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
            if rem_tris > int(target_tris * 1.4):
                mod2 = obj.modifiers.new("dec2", "DECIMATE")
                mod2.decimate_type = "COLLAPSE"
                mod2.ratio = max(0.02, float(target_tris) / float(rem_tris))
                mod2.use_collapse_triangulate = True
                bpy.ops.object.modifier_apply(modifier=mod2.name)

        # Normalize to target bounding extent & rotate.
        tmp = bmesh.new()
        tmp.from_mesh(obj.data)
        bpy.data.objects.remove(obj, do_unlink=True)
        # Clean stray imported orphan meshes
        for o in list(set(bpy.data.objects) - before):
            bpy.data.objects.remove(o, do_unlink=True)

        if not tmp.verts:
            tmp.free()
            return []
        xs = [v.co.x for v in tmp.verts]
        ys = [v.co.y for v in tmp.verts]
        zs = [v.co.z for v in tmp.verts]
        lo = Vector((min(xs), min(ys), min(zs)))
        hi = Vector((max(xs), max(ys), max(zs)))
        mid = (lo + hi) * 0.5
        ext = hi - lo
        max_dim = max(ext.x, ext.y, ext.z, 1e-4)
        base_scale = float(target_size) / max_dim
        s_vec = Vector((base_scale, base_scale, base_scale)) if scale_xyz is None else Vector(scale_xyz) * base_scale
        rot_m = Euler(rot).to_matrix().to_4x4()
        c_vec = Vector(center)
        for v in tmp.verts:
            p = v.co - mid
            p = Vector((p.x * s_vec.x, p.y * s_vec.y, p.z * s_vec.z))
            v.co = (rot_m @ p) + c_vec
        if sink_z is not None:
            min_z = min(v.co.z for v in tmp.verts)
            dz = sink_z - min_z
            for v in tmp.verts:
                v.co.z += dz

        bmesh.ops.triangulate(tmp, faces=tmp.faces[:], quad_method="FIXED", ngon_method="EAR_CLIP")
        tmp.normal_update()

        # Copy geometry into self.bm cleanly with slot and Color layer.
        idx = self._slot_idx(slot)
        vmap = {}
        new_faces = []
        for v in tmp.verts:
            vmap[v.index] = self.bm.verts.new(v.co)
        for f in tmp.faces:
            try:
                nf = self.bm.faces.new([vmap[v.index] for v in f.verts])
            except ValueError:
                continue
            nf.material_index = idx
            new_faces.append(nf)
        tmp.free()

        self.bm.normal_update()
        for f in new_faces:
            fn = f.normal.copy()
            for loop in f.loops:
                if rgb_fn is not None:
                    r, g, b = rgb_fn(loop.vert.co, fn)
                else:
                    r, g, b = (0.35, 0.0, 0.15)
                loop[self.col] = (
                    max(0.0, min(1.0, r)),
                    max(0.0, min(1.0, g)),
                    max(0.0, min(1.0, b)),
                    1.0,
                )
        return new_faces

    def rock(self, slot, center, radii, rng, segs_u=6, segs_v=4, flat_top=0.0, rgb=(0, 0, 0)):
        """Angular faceted canyon/bedding stone with optional flat-cut top."""
        res = bmesh.ops.create_icosphere(
            self.bm, subdivisions=1 if segs_u <= 6 else 2, radius=1.0,
        )
        c = Vector(center)
        rx, ry, rz = radii
        for v in res["verts"]:
            p = v.co.copy()
            # Deterministic angular facets via low-frequency harmonics + rng.
            w = 1.0 + 0.14 * math.sin(p.x * 3.1 + p.y * 2.3) + rng.uniform(-0.11, 0.11)
            x = p.x * rx * w
            y = p.y * ry * w
            z = p.z * rz * (0.94 + rng.uniform(-0.08, 0.08))
            if flat_top > 0.0 and z > rz * (1.0 - flat_top):
                z = rz * (1.0 - flat_top) + (z - rz * (1.0 - flat_top)) * 0.22
            if z < -rz * 0.72:
                z = -rz * 0.72
            v.co = c + Vector((x, y, z))
        return self.paint(self._new_faces(res["verts"]), slot, rgb)

    def paint_fn(self, fn, faces=None):
        """Apply fn(world_pos, normal, slot_name, current_rgba) -> (r, g, b) per loop."""
        self.bm.normal_update()
        target = faces if faces is not None else self.bm.faces
        for f in target:
            slot_name = self.slots[f.material_index] if f.material_index < len(self.slots) else ""
            fn_normal = f.normal.copy()
            for loop in f.loops:
                cur = loop[self.col]
                r, g, b = fn(loop.vert.co, fn_normal, slot_name, (cur[0], cur[1], cur[2]))
                loop[self.col] = (
                    max(0.0, min(1.0, r)),
                    max(0.0, min(1.0, g)),
                    max(0.0, min(1.0, b)),
                    1.0,
                )

    def to_object(self, origin=(0, 0, 0), parent=None, smooth_angle_deg=None):
        o = Vector(origin)
        bmesh.ops.translate(self.bm, vec=-o, verts=self.bm.verts)
        self.bm.normal_update()
        bmesh.ops.triangulate(
            self.bm, faces=self.bm.faces[:], quad_method="FIXED", ngon_method="EAR_CLIP"
        )
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()

        for slot in self.slots:
            mesh.materials.append(make_material(slot, preview=False))

        if mesh.color_attributes.get("Color") is not None:
            mesh.color_attributes.active_color = mesh.color_attributes["Color"]
            mesh.color_attributes.render_color_index = mesh.color_attributes.active_color_index

        if smooth_angle_deg is not None and len(mesh.polygons) > 0:
            mesh.polygons.foreach_set("use_smooth", [False] * len(mesh.polygons))

        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        common.place(obj, o, parent)
        return obj


def add_empty(name, loc=(0, 0, 0), rot=(0, 0, 0), parent=None):
    obj = bpy.data.objects.new(name, None)
    obj.empty_display_size = 0.25
    obj.rotation_euler = Euler(rot)
    bpy.context.scene.collection.objects.link(obj)
    common.place(obj, loc, parent)
    return obj


def add_colonly_box(name, size, loc=(0, 0, 0), rot=(0, 0, 0), parent=None):
    """Add a simple convex <name>-colonly mesh (Godot turns it into StaticBody3D)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0, matrix=common.mtx(loc, rot, size))
    bmesh.ops.triangulate(bm, faces=bm.faces[:], quad_method="FIXED", ngon_method="EAR_CLIP")
    o = Vector(parent["world_origin"]) if parent is not None else Vector((0, 0, 0))
    bmesh.ops.translate(bm, vec=-o, verts=bm.verts)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def add_colonly_cyl(name, r, height, loc=(0, 0, 0), segs=10, parent=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=r, radius2=r, depth=height, matrix=common.mtx(loc),
    )
    bmesh.ops.triangulate(bm, faces=bm.faces[:], quad_method="FIXED", ngon_method="EAR_CLIP")
    o = Vector(parent["world_origin"]) if parent is not None else Vector((0, 0, 0))
    bmesh.ops.translate(bm, vec=-o, verts=bm.verts)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def export_camp_glb(root, path):
    """Export clean GLB with exactly one COLOR_0 layer and canonical triangle order."""
    # Ensure no empty material slots or duplicate color attributes exist.
    for o in common.tree(root):
        if o.type == "MESH" and o.data is not None and not o.name.endswith("-colonly"):
            attrs = list(o.data.color_attributes)
            if len(attrs) > 1:
                raise RuntimeError(f"{o.name} has {len(attrs)} color attributes (expected 1)")
    common.export(root, path, recalc_closed=True)
    # Strip any duplicate attributes? Verified above; print summary for registry.
    vis_tris = sum(
        common.tris(o) for o in common.tree(root)
        if o.type == "MESH" and not o.name.endswith("-colonly")
    )
    col_tris = sum(
        common.tris(o) for o in common.tree(root)
        if o.type == "MESH" and o.name.endswith("-colonly")
    )
    mats = sorted({
        m.name for o in common.tree(root)
        if o.type == "MESH" and not o.name.endswith("-colonly")
        for m in o.data.materials if m is not None
    })
    print(f"CAMP_PART {os.path.basename(path)} tris={vis_tris} col_tris={col_tris} mats={mats}")
    return vis_tris, mats


def enable_preview_materials():
    """Upgrade existing camp_* materials (including .001 duplicates from multi-GLB import)
    with vertex-colour dust/oil/rust preview shaders."""
    for mat in list(bpy.data.materials):
        base = mat.name.split(".")[0]
        if base in CAMP_SLOTS:
            make_material(base, preview=True, mat=mat)


def setup_camp_light(scene, target=(0, 0, 0.8), size=3.0):
    """Exact Camp lighting from camp-parts.md:
    sky blue-grey (0.28, 0.36, 0.50) low ambient + one warm lamp (1.0, 0.72, 0.42) from the side."""
    # Remove any previous lights/ground.
    for name in ("camp_ground", "camp_warm_lamp", "camp_sky_fill", "camp_cam"):
        old = bpy.data.objects.get(name)
        if old is not None:
            bpy.data.objects.remove(old, do_unlink=True)

    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = 32
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.exposure = 0.25

    world = bpy.data.worlds.get("camp_world") or bpy.data.worlds.new("camp_world")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.28, 0.36, 0.50, 1.0)
    bg.inputs["Strength"].default_value = 0.72

    # Ground plane matching dusty canyon floor.
    bpy.ops.mesh.primitive_plane_add(size=120, location=(0, 0, 0))
    ground = bpy.context.active_object
    ground.name = "camp_ground"
    gm = bpy.data.materials.get("camp_floor_preview") or bpy.data.materials.new("camp_floor_preview")
    gm.use_nodes = True
    nt = gm.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    tc = nt.nodes.new("ShaderNodeTexCoord")
    ns = nt.nodes.new("ShaderNodeTexNoise")
    ns.inputs["Scale"].default_value = 2.6
    ns.inputs["Detail"].default_value = 6.0
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.inputs["A"].default_value = (*common.to_linear((0.35, 0.21, 0.14)), 1.0)
    mix.inputs["B"].default_value = (*common.to_linear((0.23, 0.15, 0.11)), 1.0)
    nt.links.new(tc.outputs["Object"], ns.inputs["Vector"])
    nt.links.new(ns.outputs["Fac"], mix.inputs["Factor"])
    nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.96
    ground.data.materials.append(gm)

    # One warm lamp from the right-front side (Camp's warm lantern/fire feel).
    lamp_data = bpy.data.lights.new("camp_warm_lamp", "POINT")
    lamp_data.color = (1.0, 0.72, 0.42)
    lamp_data.energy = 260.0 * max(1.0, (size / 2.2) ** 1.5)
    lamp_data.shadow_soft_size = 0.45
    lamp_obj = bpy.data.objects.new("camp_warm_lamp", lamp_data)
    lamp_obj.location = (size * 0.95, -size * 1.15, max(1.75, target[2] + size * 0.55))
    scene.collection.objects.link(lamp_obj)

    # Subtle cool sky key from above-left (mirrors dusk canyon sky dome).
    sky_data = bpy.data.lights.new("camp_sky_fill", "SUN")
    sky_data.color = (0.28, 0.36, 0.50)
    sky_data.energy = 1.45
    sky_data.angle = math.radians(32)
    sky_obj = bpy.data.objects.new("camp_sky_fill", sky_data)
    sky_obj.rotation_euler = (math.radians(34), math.radians(-24), math.radians(-28))
    scene.collection.objects.link(sky_obj)

    cam_data = bpy.data.cameras.new("camp_cam")
    cam_data.lens = 38.0
    cam_data.sensor_width = 36.0
    cam_obj = bpy.data.objects.new("camp_cam", cam_data)
    scene.collection.objects.link(cam_obj)
    scene.camera = cam_obj
    return cam_obj


def render_distances(glb_path, out_dir, prefix, target=(0, 0, 0.8), size=3.0,
                     distances=(12.0, 4.0, 1.0), res=(768, 576), hide_colonly=True,
                     extra_angle=None, cam_height_bias=0.35, front_offset=0.0):
    """Import a GLB, apply Camp preview shaders + Camp lighting, render front at given distances.
    front_offset pulls the camera back by the object's front half-depth so '1 m' is 1 m from
    the front surface rather than inside the mesh."""
    reset_scene()
    bpy.ops.import_scene.gltf(filepath=glb_path)
    for o in list(bpy.data.objects):
        if hide_colonly and o.name.endswith("-colonly"):
            o.hide_render = True
    enable_preview_materials()
    scene = bpy.context.scene
    scene.render.resolution_x, scene.render.resolution_y = res
    cam = setup_camp_light(scene, target=target, size=size)
    t = Vector(target)
    os.makedirs(out_dir, exist_ok=True)
    paths = []
    for d in distances:
        # Front in Blender is -Y (glTF +Z). Slight elevation at longer distance.
        elev = max(0.32, cam_height_bias * (d / 4.0))
        cam.location = Vector((t.x, t.y - front_offset - d, max(0.55, t.z + elev)))
        common._look(cam, t)
        p = os.path.join(out_dir, f"{prefix}_{int(d)}m.png")
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        paths.append(p)
    if extra_angle is not None:
        dx, dy, dz = extra_angle
        cam.location = t + Vector((dx, dy, dz))
        common._look(cam, t)
        p = os.path.join(out_dir, f"{prefix}_3q.png")
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        paths.append(p)
    return paths


def parse_out_dir(argv):
    if "--" in argv:
        argv = argv[argv.index("--") + 1:]
    else:
        argv = []
    out_dir = CAMP_MODELS
    render_dir = None
    i = 0
    while i < len(argv):
        if argv[i] == "--out-dir" and i + 1 < len(argv):
            out_dir = argv[i + 1]
            i += 2
        elif argv[i] == "--render" and i + 1 < len(argv):
            render_dir = argv[i + 1]
            i += 2
        else:
            i += 1
    return out_dir, render_dir


def add_dust_rust_pass(part, rng, dust_height=0.40, dust_base=0.80, rust_base=0.22,
                       wet_base=0.0, soot_fn=None):
    """Apply grounded red dust (upward faces + lowest 0.4 m) and subtle rust/oil variation."""
    def paint(co, n, slot, cur):
        r, g, b = cur
        # Preserve intentional strong overrides already painted.
        up = max(0.0, n.z)
        low_t = max(0.0, min(1.0, (dust_height - co.z) / max(0.05, dust_height)))
        auto_dust = max(low_t * dust_base, (up ** 2.2) * 0.28)
        auto_dust += (math.sin(co.x * 7.3 + co.y * 5.1) * 0.06)
        r = max(r, auto_dust)
        b = max(b, rust_base + 0.14 * (0.5 + 0.5 * math.sin(co.x * 4.7 + co.z * 6.3)))
        g = max(g, wet_base)
        if soot_fn is not None:
            sr, sg, sb = soot_fn(co, n, slot)
            r = max(0.0, min(1.0, max(r, sr)))
            g = max(0.0, min(1.0, max(g, sg)))
            b = max(0.0, min(1.0, max(b, sb)))
        return r, g, b
    part.paint_fn(paint)


def check_glb_color_attrs(path):
    """Verify the exported GLB has at most one COLOR_0 attribute per primitive."""
    with open(path, "rb") as f:
        data = f.read()
    jlen = struct.unpack_from("<I", data, 12)[0]
    gltf = json.loads(data[20:20 + jlen])
    for m in gltf.get("meshes", []):
        for prim in m.get("primitives", []):
            colors = [k for k in prim.get("attributes", {}) if k.startswith("COLOR_")]
            if len(colors) > 1:
                raise RuntimeError(f"{path} mesh {m.get('name')} has multiple color sets: {colors}")
    return True
