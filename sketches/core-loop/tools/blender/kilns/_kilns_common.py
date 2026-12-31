"""Shared Blender 5.3 helper for World 4 Kilns parts (Modeller A, branch t3/kilns-parts).

Conventions (w4-parts.md):
  - Godot coords: g(x, y, z) -> Blender (x, -z, y) so Y is up and +Z is uphill / ball travel.
  - Origin at bottom center of step floor (y = 0.0).
  - Exact material slot names (plain preview colours until world4 shaders bind):
      fired_brick, glazed_brick_green, glazed_brick_brown, soot_brick, clay,
      glaze_celadon, glaze_crackle, glass_thick, bronze_worn, bronze_green,
      iron_belt, salt, lava_old, timber_old, ash, ember_hole.
  - Exactly ONE vertex colour set ("Color" -> COLOR_0):
      R = ash / dust (upward faces + ledges), G = wet, B = soot (above arches/holes/crown).
  - Exact signed-volume winding fixer on closed islands (zero L33 findings).
"""
import math
import os

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

SLOT_COLORS = {
    "fired_brick":        ((0.46, 0.24, 0.16), 0.88, 0.00),
    "glazed_brick_green": ((0.18, 0.34, 0.26), 0.32, 0.04),
    "glazed_brick_brown": ((0.30, 0.18, 0.11), 0.36, 0.04),
    "soot_brick":         ((0.12, 0.10, 0.09), 0.94, 0.00),
    "clay":               ((0.52, 0.39, 0.28), 0.84, 0.00),
    "glaze_celadon":      ((0.48, 0.58, 0.50), 0.24, 0.05),
    "glaze_crackle":      ((0.68, 0.66, 0.58), 0.28, 0.05),
    "glass_thick":        ((0.62, 0.72, 0.68), 0.18, 0.00),
    "bronze_worn":        ((0.66, 0.49, 0.26), 0.34, 0.86),
    "bronze_green":       ((0.28, 0.42, 0.34), 0.64, 0.42),
    "iron_belt":          ((0.17, 0.17, 0.19), 0.58, 0.74),
    "salt":               ((0.86, 0.84, 0.80), 0.82, 0.00),
    "lava_old":           ((0.14, 0.14, 0.16), 0.90, 0.02),
    "timber_old":         ((0.24, 0.18, 0.13), 0.90, 0.00),
    "ash":                ((0.42, 0.39, 0.36), 0.96, 0.00),
    "ember_hole":         ((1.00, 0.58, 0.16), 0.40, 0.00),
}


def g(x, y, z):
    return Vector((float(x), float(-z), float(y)))


def hn(seed, i):
    v = math.sin(seed * 12.9898 + i * 78.233) * 43758.5453
    return v - math.floor(v)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_mat(slot):
    m = bpy.data.materials.get(slot)
    if m is not None:
        return m
    m = bpy.data.materials.new(slot)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    rgb, rough, metal = SLOT_COLORS.get(slot, ((0.45, 0.45, 0.45), 0.8, 0.0))
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if slot == "ember_hole":
        bsdf.inputs["Base Color"].default_value = (1.0, 0.72, 0.28, 1.0)
        bsdf.inputs["Emission Color"].default_value = (1.0, 0.56, 0.16, 1.0)
        bsdf.inputs["Emission Strength"].default_value = 9.0
    else:
        vc = nt.nodes.new("ShaderNodeVertexColor")
        vc.layer_name = "Color"
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(vc.outputs["Color"], sep.inputs["Color"])
        # Soot darkening (B)
        ms = nt.nodes.new("ShaderNodeMix")
        ms.data_type = "RGBA"
        ms.inputs["A"].default_value = (*rgb, 1.0)
        ms.inputs["B"].default_value = (0.06, 0.05, 0.05, 1.0)
        nt.links.new(sep.outputs["Blue"], ms.inputs["Factor"])
        # Ash dust lightening on upward faces (R)
        ma = nt.nodes.new("ShaderNodeMix")
        ma.data_type = "RGBA"
        ma.inputs["B"].default_value = (0.50, 0.47, 0.44, 1.0)
        nt.links.new(ms.outputs["Result"], ma.inputs["A"])
        mul = nt.nodes.new("ShaderNodeMath")
        mul.operation = "MULTIPLY"
        mul.inputs[1].default_value = 0.45
        nt.links.new(sep.outputs["Red"], mul.inputs[0])
        nt.links.new(mul.outputs["Value"], ma.inputs["Factor"])
        nt.links.new(ma.outputs["Result"], bsdf.inputs["Base Color"])
    return m


class Builder:
    def __init__(self, name, origin_g=(0.0, 0.0, 0.0)):
        self.name = name
        self.origin = Vector(origin_g)
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.float_color.new("Color")
        self.slots = []

    def _slot(self, slot):
        if slot not in self.slots:
            self.slots.append(slot)
        return self.slots.index(slot)

    def _paint(self, faces, slot, wear=None):
        si = self._slot(slot)
        for f in faces:
            f.material_index = si
            f.smooth = False
            if wear is not None:
                c = (wear[0], wear[1], wear[2], 1.0)
                for lp in f.loops:
                    lp[self.col] = c

    def _mtx(self, center_g, rot_g=(0.0, 0.0, 0.0), scale=(1.0, 1.0, 1.0)):
        cg = Vector(center_g) - self.origin
        cb = g(*cg)
        rg = Euler(rot_g, "XYZ").to_matrix()
        ex = g(rg[0][0], rg[1][0], rg[2][0])
        ey = g(rg[0][1], rg[1][1], rg[2][1])
        ez = g(rg[0][2], rg[1][2], rg[2][2])
        return Matrix((
            (ex.x * scale[0], ey.x * scale[1], ez.x * scale[2], cb.x),
            (ex.y * scale[0], ey.y * scale[1], ez.y * scale[2], cb.y),
            (ex.z * scale[0], ey.z * scale[1], ez.z * scale[2], cb.z),
            (0.0, 0.0, 0.0, 1.0),
        ))

    def _basis(self, a_g, b_g, up_hint_g=(0.0, 1.0, 0.0)):
        a = Vector(a_g) - self.origin
        b = Vector(b_g) - self.origin
        d = b - a
        ln = d.length
        if ln < 1e-5:
            return None, 0.0
        zd = d / ln
        uh = Vector(up_hint_g)
        if abs(zd.dot(uh.normalized())) > 0.96:
            uh = Vector((1.0, 0.0, 0.0))
        xd = uh.cross(zd).normalized()
        yd = zd.cross(xd).normalized()
        mid = (a + b) * 0.5
        cb = g(*mid)
        ex, ey, ez = g(*xd), g(*yd), g(*zd)
        return Matrix((
            (ex.x, ey.x, ez.x, cb.x),
            (ex.y, ey.y, ez.y, cb.y),
            (ex.z, ey.z, ez.z, cb.z),
            (0.0, 0.0, 0.0, 1.0),
        )), ln

    def box(self, slot, size_g, center_g, rot_g=(0.0, 0.0, 0.0), ch=0.0, wear=None):
        res = bmesh.ops.create_cube(self.bm, size=1.0, matrix=self._mtx(center_g, rot_g, size_g))
        faces = list({f for v in res["verts"] for f in v.link_faces})
        if ch > 0.0:
            edges = list({e for f in faces for e in f.edges})
            bev = bmesh.ops.bevel(self.bm, geom=edges, offset=ch, segments=1, affect="EDGES", clamp_overlap=True)
            faces = list({f for f in faces if f.is_valid} | set(bev.get("faces", [])))
        self._paint(faces, slot, wear)
        return faces

    def cyl(self, slot, a_g, b_g, r1, r2=None, segs=12, smooth=True, wear=None):
        if r2 is None:
            r2 = r1
        m, ln = self._basis(a_g, b_g)
        if m is None:
            return []
        res = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=ln, matrix=m)
        faces = list({f for v in res["verts"] for f in v.link_faces})
        self._paint(faces, slot, wear)
        if smooth:
            axis_b = (m.to_3x3() @ Vector((0, 0, 1))).normalized()
            for f in faces:
                if abs(f.normal.dot(axis_b)) < 0.85:
                    f.smooth = True
        return faces

    def plate_poly(self, slot, pts_g, thick=0.2, normal_g=(0.0, 0.0, 1.0), wear=None):
        n = Vector(normal_g).normalized()
        off = n * (thick * 0.5)
        v0 = [self.bm.verts.new(g(*(Vector(p) - self.origin - off))) for p in pts_g]
        v1 = [self.bm.verts.new(g(*(Vector(p) - self.origin + off))) for p in pts_g]
        k = len(pts_g)
        faces = [self.bm.faces.new(list(reversed(v0))), self.bm.faces.new(v1)]
        for i in range(k):
            j = (i + 1) % k
            faces.append(self.bm.faces.new((v0[i], v0[j], v1[j], v1[i])))
        self._paint(faces, slot, wear)
        return faces

    def auto_wear(self, seed=1, soot_pts_g=()):
        """Single COLOR_0 wear mask: R=ash/dust, G=wet, B=soot."""
        self.bm.normal_update()
        for f in self.bm.faces:
            slot = self.slots[f.material_index] if f.material_index < len(self.slots) else ""
            if slot == "ember_hole":
                for lp in f.loops:
                    lp[self.col] = (0.0, 0.0, 0.0, 1.0)
                continue
            up = f.normal.z
            for lp in f.loops:
                vb = lp.vert.co
                wg = Vector((vb.x + self.origin.x, vb.z + self.origin.y, -vb.y + self.origin.z))
                n1 = hn(seed + int(wg.x * 1.4), int(wg.z * 1.7) + int(wg.y * 2.1))
                ash_up = max(0.0, (up - 0.12) / 0.88) * (0.42 + 0.38 * n1)
                if slot == "ash":
                    ash_up = 0.85
                soot = 0.15 + 0.18 * n1
                if slot == "soot_brick":
                    soot = max(soot, 0.72)
                for sp, srad in soot_pts_g:
                    d = (wg - Vector(sp)).length
                    if d < srad and wg.y >= sp[1] - 0.8:
                        soot = max(soot, (1.0 - d / srad) * 0.88)
                wet = 0.18 if slot in ("glazed_brick_green", "glazed_brick_brown") else 0.0
                lp[self.col] = (min(1.0, ash_up), wet, min(1.0, soot), 1.0)

    def to_object(self, parent=None):
        _fix_winding_bm(self.bm)
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        for slot in self.slots:
            mesh.materials.append(get_mat(slot))
        while len(mesh.color_attributes) > 1:
            mesh.color_attributes.remove(mesh.color_attributes[-1])
        obj = bpy.data.objects.new(self.name, mesh)
        obj.location = g(*self.origin)
        bpy.context.scene.collection.objects.link(obj)
        if parent is not None:
            obj.parent = parent
        return obj


def _fix_winding_bm(bm):
    seen = set()
    flips = []
    for v in bm.verts:
        if v in seen:
            continue
        stack = [v]
        comp_f = set()
        seen.add(v)
        while stack:
            cur = stack.pop()
            for f in cur.link_faces:
                comp_f.add(f)
            for e in cur.link_edges:
                ov = e.other_vert(cur)
                if ov not in seen:
                    seen.add(ov)
                    stack.append(ov)
        edges = {e for f in comp_f for e in f.edges}
        if comp_f and all(len(e.link_faces) == 2 for e in edges):
            vol = 0.0
            for f in comp_f:
                vs = f.verts
                p0 = vs[0].co
                for i in range(1, len(vs) - 1):
                    vol += p0.dot(vs[i].co.cross(vs[i + 1].co))
            if vol < 0.0:
                flips.extend(comp_f)
    if flips:
        bmesh.ops.reverse_faces(bm, faces=flips)


def make_root(name):
    r = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(r)
    return r


def make_colonly(name, boxes_g, parent):
    b = Builder(f"{name}-colonly", (0.0, 0.0, 0.0))
    for size_g, center_g, rot_g in boxes_g:
        b.box("fired_brick", size_g, center_g, rot_g)
    obj = b.to_object(parent=parent)
    obj.hide_render = True
    return obj


def tri_count(root):
    total = 0
    for o in bpy.context.scene.objects:
        if o.type != "MESH" or o.name.endswith("-colonly"):
            continue
        p = o
        while p is not None:
            if p == root:
                total += sum(max(0, len(pl.vertices) - 2) for pl in o.data.polygons)
                break
            p = p.parent
    return total


def export_with_lods(name, root, out_dir, near_cap):
    os.makedirs(out_dir, exist_ok=True)
    print(f"BUDGET {name} near={tri_count(root)} (cap {near_cap})")
    _export_sel(root, os.path.join(out_dir, f"{name}.glb"))
    for tag, ratio in (("lod1", 0.38), ("lod2", 0.16)):
        saved = []
        for o in bpy.context.scene.objects:
            if o.type != "MESH" or o.name.endswith("-colonly"):
                continue
            p = o
            under = False
            while p is not None:
                if p == root:
                    under = True
                    break
                p = p.parent
            if not under:
                continue
            orig = o.data
            cpy = orig.copy()
            o.data = cpy
            mod = o.modifiers.new("lod", "DECIMATE")
            mod.ratio = ratio
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier=mod.name)
            bm = bmesh.new()
            bm.from_mesh(o.data)
            _fix_winding_bm(bm)
            bm.to_mesh(o.data)
            bm.free()
            while len(o.data.color_attributes) > 1:
                o.data.color_attributes.remove(o.data.color_attributes[-1])
            saved.append((o, orig, cpy))
        _export_sel(root, os.path.join(out_dir, f"{name}_{tag}.glb"))
        for o, orig, cpy in saved:
            o.data = orig
            bpy.data.meshes.remove(cpy)


def _export_sel(root, path):
    bpy.ops.object.select_all(action="DESELECT")
    for o in bpy.context.scene.objects:
        p = o
        while p is not None:
            if p == root:
                o.select_set(True)
                break
            p = p.parent
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True,
        export_yup=True, export_apply=False, export_materials="EXPORT",
        export_normals=True, export_vertex_color="ACTIVE",
        export_all_vertex_colors=False, export_extras=False,
        export_lights=False, export_cameras=False,
    )
    print(f"EXPORT {os.path.basename(path)} ({os.path.getsize(path)} B, {tri_count(root)} tris)")


def render_night_views(name, target_g, out_dir, distances=(60.0, 12.0, 3.0), side_deg=34.0, close_target_g=None, lens=32.0):
    """Render World 4 night look: deep night-blue sky, ONE warm lamp, and a white ball light!"""
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = 24
    scene.render.resolution_x = 960
    scene.render.resolution_y = 600
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.exposure = 0.65

    world = bpy.data.worlds.new("kilns_night")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    # Night blue, never pure black
    bg.inputs["Color"].default_value = (0.04, 0.07, 0.14, 1.0)
    bg.inputs["Strength"].default_value = 0.85

    # Swept dark ash/lava courtyard ground
    bpy.ops.mesh.primitive_plane_add(size=260.0, location=(0.0, 0.0, 0.0))
    g_obj = bpy.context.active_object
    gm = bpy.data.materials.new("_night_ground")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.14, 0.13, 0.12, 1.0)
    gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.92
    g_obj.data.materials.append(gm)

    # ONE warm kiln lamp from front-right side
    warm = bpy.data.lights.new("kiln_lamp", "POINT")
    warm.color = (1.0, 0.62, 0.24)
    warm.energy = 16000.0
    warm.shadow_soft_size = 1.4
    wo = bpy.data.objects.new("kiln_lamp", warm)
    wo.location = g(14.5, 4.8, 7.5)
    scene.collection.objects.link(wo)

    # The ball's OWN white glowing light rolling through inside the kiln (y = 1.8)!
    ball_l = bpy.data.lights.new("ball_white", "POINT")
    ball_l.color = (0.98, 0.98, 1.0)
    ball_l.energy = 28000.0
    ball_l.shadow_soft_size = 1.0
    bo = bpy.data.objects.new("ball_white", ball_l)
    bo.location = g(0.0, 2.0, 1.5)
    scene.collection.objects.link(bo)

    # Subtle glowing 2.0 m white ball sphere inside tunnel for scale & bounce!
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1.0, location=g(0.0, 1.0, 1.5))
    bs = bpy.context.active_object
    bm = bpy.data.materials.new("_ball_glow")
    bm.use_nodes = True
    b_bsdf = bm.node_tree.nodes["Principled BSDF"]
    b_bsdf.inputs["Base Color"].default_value = (1.0, 0.98, 0.95, 1.0)
    b_bsdf.inputs["Emission Color"].default_value = (1.0, 0.97, 0.92, 1.0)
    b_bsdf.inputs["Emission Strength"].default_value = 6.0
    bs.data.materials.append(bm)

    cam_d = bpy.data.cameras.new("cam")
    cam_d.lens = lens
    cam = bpy.data.objects.new("cam", cam_d)
    scene.collection.objects.link(cam)
    scene.camera = cam

    os.makedirs(out_dir, exist_ok=True)
    yaw = math.radians(side_deg)
    tf = Vector(target_g)
    tc = Vector(close_target_g) if close_target_g is not None else tf
    for d in distances:
        tgt = tc if d <= 14.0 else tf
        cx = tgt.x + math.sin(yaw) * d
        cz = tgt.z + math.cos(yaw) * d
        cy = max(1.9, tgt.y + d * 0.14)
        cam.location = g(cx, cy, cz)
        cam.rotation_euler = (g(*tgt) - cam.location).to_track_quat("-Z", "Y").to_euler()
        p = os.path.join(out_dir, f"{name}_{d:g}m.png")
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        print(f"RENDER {p}")

    for tmp in (g_obj, wo, bo, bs, cam):
        bpy.data.objects.remove(tmp, do_unlink=True)
