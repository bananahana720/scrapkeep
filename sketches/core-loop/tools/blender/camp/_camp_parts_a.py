"""Shared Blender 5.3 helper toolkit for Camp Parts A (branch t3/camp-parts-a).

Conventions (camp-parts-list.md):
  - Godot coordinate helper: g(x, y, z) -> Blender (x, -z, y) so glTF export (+Y up)
    lands with Y up and the front (+Z) facing the player verbatim.
  - Exactly ONE vertex colour attribute per mesh ("Color" -> COLOR_0):
      R = red canyon dust (upward faces + lowest 0.4 m)
      G = oil / wet / grease (fittings, axles, valves, rails)
      B = rust / soot (under bolts, seams, cut edges, recesses)
  - Material slots use exact Camp names (camp_iron, camp_plate, camp_worn, etc.).
  - Renders previews in Camp's real light: low blue-grey sky (0.28, 0.36, 0.50) +
    warm side lamp (1.0, 0.72, 0.42), at 12 m, 4 m, and 1 m from +Z.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
SKETCH = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
OUT_DIR = os.path.join(SKETCH, "assets", "models", "camp")

# Exact Camp material slot preview colours (Blender preview only; Camp replaces slots in game).
SLOT_PREVIEW = {
    "camp_iron":     ((0.18, 0.19, 0.21), 0.62, 0.68),
    "camp_gate":     ((0.18, 0.19, 0.21), 0.62, 0.68),
    "camp_plate":    ((0.40, 0.23, 0.16), 0.80, 0.28),
    "camp_worn":     ((0.68, 0.67, 0.63), 0.34, 0.88),
    "camp_timber":   ((0.30, 0.22, 0.15), 0.88, 0.02),
    "camp_plank":    ((0.44, 0.39, 0.34), 0.90, 0.00),
    "camp_new_plank":((0.58, 0.44, 0.28), 0.82, 0.00),
    "camp_concrete": ((0.46, 0.44, 0.41), 0.92, 0.00),
    "camp_canvas":   ((0.66, 0.59, 0.46), 0.94, 0.00),
    "camp_leather":  ((0.34, 0.20, 0.12), 0.74, 0.00),
    "camp_denim":    ((0.20, 0.28, 0.38), 0.92, 0.00),
    "camp_brass":    ((0.76, 0.58, 0.28), 0.36, 0.88),
    "camp_bulb":     ((1.00, 0.82, 0.48), 0.15, 0.00),
    "camp_lamp":     ((1.00, 0.76, 0.36), 0.18, 0.00),
    "camp_window":   ((1.00, 0.74, 0.34), 0.22, 0.00),
    "camp_ember":    ((1.00, 0.42, 0.12), 0.60, 0.00),
}


def g(x, y, z):
    """Godot (x, y up, z front) -> Blender (x, -z, y)."""
    return Vector((float(x), float(-z), float(y)))


def g_dir(x, y, z):
    return g(x, y, z).normalized()


def hn(seed, i):
    v = math.sin(seed * 12.9898 + i * 78.233) * 43758.5453
    return v - math.floor(v)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_mat(slot, image_path=None):
    mat = bpy.data.materials.get(slot)
    if mat is not None:
        return mat
    mat = bpy.data.materials.new(slot)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    rgb, rough, metal = SLOT_PREVIEW.get(slot, ((0.5, 0.5, 0.5), 0.8, 0.0))
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if image_path and os.path.exists(image_path):
        tex = nt.nodes.new("ShaderNodeTexImage")
        img = bpy.data.images.load(image_path, check_existing=True)
        tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        # Preview tint combining slot colour with COLOR_0 wear mask (exported clean by slot name).
        vc = nt.nodes.new("ShaderNodeVertexColor")
        vc.layer_name = "Color"
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(vc.outputs["Color"], sep.inputs["Color"])
        # Base colour modulated subtly by dust (R), oil darkening (G), and rust (B).
        m_rust = nt.nodes.new("ShaderNodeMix")
        m_rust.data_type = "RGBA"
        m_rust.inputs["A"].default_value = (*rgb, 1.0)
        m_rust.inputs["B"].default_value = (0.34, 0.14, 0.08, 1.0)
        nt.links.new(sep.outputs["Blue"], m_rust.inputs["Factor"])

        m_dust = nt.nodes.new("ShaderNodeMix")
        m_dust.data_type = "RGBA"
        m_dust.inputs["B"].default_value = (0.58, 0.34, 0.22, 1.0)
        nt.links.new(m_rust.outputs["Result"], m_dust.inputs["A"])
        mul_d = nt.nodes.new("ShaderNodeMath")
        mul_d.operation = "MULTIPLY"
        mul_d.inputs[1].default_value = 0.55
        nt.links.new(sep.outputs["Red"], mul_d.inputs[0])
        nt.links.new(mul_d.outputs["Value"], m_dust.inputs["Factor"])

        m_oil = nt.nodes.new("ShaderNodeMix")
        m_oil.data_type = "RGBA"
        m_oil.inputs["B"].default_value = (0.05, 0.05, 0.05, 1.0)
        nt.links.new(m_dust.outputs["Result"], m_oil.inputs["A"])
        mul_o = nt.nodes.new("ShaderNodeMath")
        mul_o.operation = "MULTIPLY"
        mul_o.inputs[1].default_value = 0.45
        nt.links.new(sep.outputs["Green"], mul_o.inputs[0])
        nt.links.new(mul_o.outputs["Value"], m_oil.inputs["Factor"])

        nt.links.new(m_oil.outputs["Result"], bsdf.inputs["Base Color"])
        if slot in ("camp_bulb", "camp_lamp", "camp_window", "camp_ember"):
            bsdf.inputs["Emission Color"].default_value = (*rgb, 1.0)
            bsdf.inputs["Emission Strength"].default_value = 4.0
    return mat


class Builder:
    """Author geometry in Godot coordinates (x, y up, z front) with one COLOR_0 layer."""

    # A hex bolt's washer as a flat disc on the plate: 4 triangles where the ring takes 28.
    flat_washer = False

    def __init__(self, name, origin_g=(0.0, 0.0, 0.0)):
        self.name = name
        self.origin = Vector(origin_g)
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.float_color.new("Color")
        self.slots = []

    def _slot_idx(self, slot):
        if slot not in self.slots:
            self.slots.append(slot)
        return self.slots.index(slot)

    def _paint(self, faces, slot, wear=None):
        si = self._slot_idx(slot)
        for f in faces:
            f.material_index = si
            f.smooth = False
            if wear is not None:
                c = (wear[0], wear[1], wear[2], 1.0)
                for lp in f.loops:
                    lp[self.col] = c

    def _local_mtx(self, center_g, rot_euler_g=(0.0, 0.0, 0.0), scale=(1.0, 1.0, 1.0)):
        # Transform from local box space (Godot axes) -> Blender object-local space.
        cg = Vector(center_g) - self.origin
        cb = g(cg.x, cg.y, cg.z)
        # Convert Godot Euler XYZ to basis vectors in Blender
        rg = Euler(rot_euler_g, "XYZ").to_matrix()
        ex = g(rg[0][0], rg[1][0], rg[2][0])
        ey = g(rg[0][1], rg[1][1], rg[2][1])
        ez = g(rg[0][2], rg[1][2], rg[2][2])
        m = Matrix((
            (ex.x * scale[0], ey.x * scale[1], ez.x * scale[2], cb.x),
            (ex.y * scale[0], ey.y * scale[1], ez.y * scale[2], cb.y),
            (ex.z * scale[0], ey.z * scale[1], ez.z * scale[2], cb.z),
            (0.0, 0.0, 0.0, 1.0),
        ))
        return m

    def _basis_from_dir(self, a_g, b_g, up_hint_g=(0.0, 1.0, 0.0)):
        a = Vector(a_g) - self.origin
        b = Vector(b_g) - self.origin
        d = b - a
        length = d.length
        if length < 1e-5:
            return None, 0.0
        zd = d / length
        uh = Vector(up_hint_g)
        if abs(zd.dot(uh.normalized())) > 0.96:
            uh = Vector((1.0, 0.0, 0.0))
        xd = uh.cross(zd).normalized()
        yd = zd.cross(xd).normalized()
        mid = (a + b) * 0.5
        cb = g(mid.x, mid.y, mid.z)
        ex = g(xd.x, xd.y, xd.z)
        ey = g(yd.x, yd.y, yd.z)
        ez = g(zd.x, zd.y, zd.z)
        m = Matrix((
            (ex.x, ey.x, ez.x, cb.x),
            (ex.y, ey.y, ez.y, cb.y),
            (ex.z, ey.z, ez.z, cb.z),
            (0.0, 0.0, 0.0, 1.0),
        ))
        return m, length

    def box(self, slot, size_g, center_g, rot_g=(0.0, 0.0, 0.0), ch=0.0, wear=None):
        m = self._local_mtx(center_g, rot_g, size_g)
        res = bmesh.ops.create_cube(self.bm, size=1.0, matrix=m)
        verts = res["verts"]
        faces = list({f for v in verts for f in v.link_faces})
        if ch > 0.0:
            edges = list({e for f in faces for e in f.edges})
            bev = bmesh.ops.bevel(self.bm, geom=edges, offset=ch, segments=1, affect="EDGES", clamp_overlap=True)
            faces = list({f for f in faces if f.is_valid} | set(bev.get("faces", [])))
        self._paint(faces, slot, wear)
        return faces

    def prism_profile(self, slot, pts_2d, a_g, b_g, up_hint_g=(0.0, 1.0, 0.0), wear=None):
        """Extrude a 2D cross-section [(x,y), ...] straight from Godot a_g to b_g."""
        m, length = self._basis_from_dir(a_g, b_g, up_hint_g)
        if m is None:
            return []
        hl = length * 0.5
        v0 = [self.bm.verts.new(m @ Vector((px, py, -hl))) for px, py in pts_2d]
        v1 = [self.bm.verts.new(m @ Vector((px, py, +hl))) for px, py in pts_2d]
        n = len(pts_2d)
        faces = []
        for i in range(n):
            j = (i + 1) % n
            faces.append(self.bm.faces.new((v0[i], v0[j], v1[j], v1[i])))
        faces.append(self.bm.faces.new(list(reversed(v0))))
        faces.append(self.bm.faces.new(v1))
        self._paint(faces, slot, wear)
        return faces

    def angle_iron(self, slot, a_g, b_g, leg_w=0.14, thick=0.022, rot_deg=0.0, wear=None):
        """True structural L-section steel bar (zero flat boxes!)."""
        hw = leg_w * 0.5
        pts = [
            (-hw, -hw),
            (+hw, -hw),
            (+hw, -hw + thick),
            (-hw + thick, -hw + thick),
            (-hw + thick, +hw),
            (-hw, +hw),
        ]
        if abs(rot_deg) > 1e-3:
            ang = math.radians(rot_deg)
            ca, sa = math.cos(ang), math.sin(ang)
            pts = [(x * ca - y * sa, x * sa + y * ca) for x, y in pts]
        return self.prism_profile(slot, pts, a_g, b_g, wear=wear)

    def i_beam(self, slot, a_g, b_g, h=0.28, w=0.18, web_t=0.024, flange_t=0.028, up_hint_g=(0.0, 1.0, 0.0), wear=None):
        hw, hh = w * 0.5, h * 0.5
        hwt = web_t * 0.5
        pts = [
            (-hw, -hh), (hw, -hh), (hw, -hh + flange_t), (hwt, -hh + flange_t),
            (hwt, hh - flange_t), (hw, hh - flange_t), (hw, hh), (-hw, hh),
            (-hw, hh - flange_t), (-hwt, hh - flange_t), (-hwt, -hh + flange_t), (-hw, -hh + flange_t),
        ]
        return self.prism_profile(slot, pts, a_g, b_g, up_hint_g=up_hint_g, wear=wear)

    def cyl(self, slot, a_g, b_g, r1, r2=None, segs=12, smooth=True, wear=None):
        if r2 is None:
            r2 = r1
        m, length = self._basis_from_dir(a_g, b_g)
        if m is None:
            return []
        res = bmesh.ops.create_cone(
            self.bm, cap_ends=True, cap_tris=False, segments=segs,
            radius1=r1, radius2=r2, depth=length, matrix=m
        )
        verts = res["verts"]
        faces = list({f for v in verts for f in v.link_faces})
        self._paint(faces, slot, wear)
        if smooth:
            for f in faces:
                if abs(f.normal.dot((m.to_3x3() @ Vector((0, 0, 1))).normalized())) < 0.85:
                    f.smooth = True
        return faces

    def plate_poly(self, slot, pts_g, thick=0.028, normal_g=(0.0, 0.0, 1.0), wear=None):
        """Extrude an arbitrary 3D polygon (for gusset plates, cheek webs, etc.)."""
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

    def rivet(self, slot, pos_g, normal_g, r=0.028, h=0.024, segs=6, wear=None):
        p = Vector(pos_g)
        n = Vector(normal_g).normalized()
        return self.cyl(slot, p - n * 0.004, p + n * h, r, r * 0.58, segs=segs, smooth=False, wear=wear)

    def rivet_row(self, slot, a_g, b_g, normal_g, count, r=0.028, h=0.024, segs=6, wear=None):
        a, b = Vector(a_g), Vector(b_g)
        for i in range(count):
            t = 0.5 if count == 1 else i / float(count - 1)
            self.rivet(slot, a.lerp(b, t), normal_g, r=r, h=h, segs=segs, wear=wear)

    def hex_bolt(self, slot, pos_g, normal_g, r=0.042, h=0.045, washer_r=0.068, wear=None):
        p = Vector(pos_g)
        n = Vector(normal_g).normalized()
        if washer_r > r:
            if self.flat_washer:
                m, _ = self._basis_from_dir(p + n * 0.001, p + n * 0.003)
                res = bmesh.ops.create_circle(self.bm, cap_ends=True, segments=6, radius=washer_r, matrix=m)
                self._paint(list({f for v in res["verts"] for f in v.link_faces}), slot, wear)
            else:
                self.cyl(slot, p - n * 0.003, p + n * 0.012, washer_r, washer_r, segs=8, smooth=False, wear=wear)
        self.cyl(slot, p + n * 0.010, p + n * (0.010 + h), r, r * 0.96, segs=6, smooth=False, wear=wear)

    def pipe_flanged(self, slot, pts_g, radius=0.08, segs=10, flange_r=0.145, flange_t=0.045, bolts=6, wear=None):
        for i in range(len(pts_g) - 1):
            a, b = Vector(pts_g[i]), Vector(pts_g[i + 1])
            self.cyl(slot, a, b, radius, radius, segs=segs, smooth=True, wear=wear)
            if i > 0:
                d = (b - a).normalized()
                self.cyl(slot, a - d * flange_t, a + d * flange_t, flange_r, flange_r, segs=max(segs, 10), smooth=True, wear=wear)
                # Bolt ring around flange face
                uh = Vector((0, 1, 0)) if abs(d.y) < 0.9 else Vector((1, 0, 0))
                u = d.cross(uh).normalized()
                v = d.cross(u).normalized()
                br = (radius + flange_r) * 0.54
                for k in range(bolts):
                    ang = k * (math.tau / bolts)
                    off = (u * math.cos(ang) + v * math.sin(ang)) * br
                    self.hex_bolt(slot, a + d * flange_t + off, d, r=0.018, h=0.022, washer_r=0.0, wear=wear)

    def swept_tube(self, slot, pts_g, radius=0.045, segs=8, wear=None):
        """Smooth swept hose / cable along polyline of Godot points."""
        rings = []
        for i, pg in enumerate(pts_g):
            p = Vector(pg) - self.origin
            if i == 0:
                t = (Vector(pts_g[1]) - Vector(pts_g[0])).normalized()
            elif i == len(pts_g) - 1:
                t = (Vector(pts_g[-1]) - Vector(pts_g[-2])).normalized()
            else:
                t = (Vector(pts_g[i + 1]) - Vector(pts_g[i - 1])).normalized()
            uh = Vector((0, 1, 0)) if abs(t.y) < 0.92 else Vector((1, 0, 0))
            u = t.cross(uh).normalized()
            v = t.cross(u).normalized()
            ring = []
            for k in range(segs):
                a = k * (math.tau / segs)
                wp = p + (u * math.cos(a) + v * math.sin(a)) * radius
                ring.append(self.bm.verts.new(g(wp.x, wp.y, wp.z)))
            rings.append(ring)
        faces = []
        for i in range(len(rings) - 1):
            r0, r1 = rings[i], rings[i + 1]
            for k in range(segs):
                kn = (k + 1) % segs
                f = self.bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
                f.smooth = True
                faces.append(f)
        self._paint(faces, slot, wear)
        return faces

    def auto_wear(self, seed=1, oil_pts_g=(), extra_rust_g=(), skip_slots=()):
        """Compute physical single-channel COLOR_0 wear mask (R=dust, G=oil, B=rust)."""
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces[:])
        self.bm.normal_update()
        for f in self.bm.faces:
            slot = self.slots[f.material_index] if f.material_index < len(self.slots) else ""
            if slot in skip_slots:
                continue
            # Blender normal -> Godot up = n.z
            up = f.normal.z
            for lp in f.loops:
                vb = lp.vert.co
                # Convert object-local Blender coords back to Godot world-space relative to origin.
                wg = Vector((vb.x + self.origin.x, vb.z + self.origin.y, -vb.y + self.origin.z))
                n1 = hn(seed + int(wg.x * 3.1), int(wg.z * 3.7) + int(wg.y * 5.3))
                # R: red canyon dust on upward faces + lowest 0.45 m splash
                dust_up = max(0.0, (up - 0.18) / 0.82) * (0.45 + 0.35 * n1)
                dust_low = max(0.0, 1.0 - max(0.0, wg.y) / 0.55) * 0.72
                dust = min(1.0, max(dust_up, dust_low) + (0.08 if up > 0.0 else 0.0))
                # G: oil/grease near axle/valve/cylinder points
                oil = 0.0
                for op, rad in oil_pts_g:
                    d = (wg - Vector(op)).length
                    if d < rad:
                        oil = max(oil, (1.0 - d / rad) * 0.85)
                # B: rust streaks (stronger on plate/iron, minimal on bright worn steel)
                if slot == "camp_worn":
                    rust = min(0.10, n1 * 0.08)
                    dust *= 0.18
                elif slot == "camp_plate":
                    rust = min(0.88, 0.42 + 0.30 * n1 + (0.14 if wg.y < 0.8 else 0.0))
                else:
                    rust = min(0.55, 0.14 + 0.22 * n1 + max(0.0, 1.0 - wg.y / 0.7) * 0.18)
                for rp, rrad in extra_rust_g:
                    d = (wg - Vector(rp)).length
                    if d < rrad:
                        rust = min(1.0, rust + (1.0 - d / rrad) * 0.45)
                lp[self.col] = (dust, oil, rust, 1.0)

    def to_object(self, parent=None, image_map=None):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces[:])
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        for slot in self.slots:
            img = image_map.get(slot) if image_map else None
            mesh.materials.append(get_mat(slot, img))
        # Ensure strictly ONE colour attribute named Color.
        while len(mesh.color_attributes) > 1:
            mesh.color_attributes.remove(mesh.color_attributes[-1])
        obj = bpy.data.objects.new(self.name, mesh)
        obj.location = g(self.origin.x, self.origin.y, self.origin.z)
        bpy.context.scene.collection.objects.link(obj)
        if parent is not None:
            obj.parent = parent
        return obj


def make_empty(name, pos_g, aim_dir_g=(0.0, 0.0, 1.0), parent=None):
    emp = bpy.data.objects.new(name, None)
    emp.empty_display_type = "ARROWS"
    emp.empty_display_size = 0.45
    emp.location = g(*pos_g)
    # Orient empty's local +Z along aim_dir_g (after glTF Y-up export!).
    d = g_dir(*aim_dir_g)
    emp.rotation_euler = Vector((0.0, 0.0, 1.0)).rotation_difference(d).to_euler()
    bpy.context.scene.collection.objects.link(emp)
    if parent is not None:
        emp.parent = parent
    return emp


def make_root(name):
    r = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(r)
    return r


def make_colonly(name, boxes_g, parent):
    """Build simple convex/box <name>-colonly mesh (all >= 0.25 m thick)."""
    b = Builder(f"{name}-colonly", (0.0, 0.0, 0.0))
    for size_g, center_g, rot_g in boxes_g:
        b.box("camp_iron", size_g, center_g, rot_g)
    obj = b.to_object(parent=parent)
    obj.hide_render = True
    return obj


def tri_count(root):
    total = 0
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
        if under:
            total += sum(max(0, len(pl.vertices) - 2) for pl in o.data.polygons)
    return total


# Each part of the gate draws once: its finishes share the material "camp_gate", and a point's finish is
# its place along UV x, (index in FINISHES + 0.5) / len(FINISHES).
FINISHES = ("camp_iron", "camp_plate", "camp_worn", "camp_concrete", "camp_brass")
ONE_DRAW = ("gate_cradle", "gate_pylon", "gate_pylon_bent", "gate_gauge")
# The gauge's body and dial are one draw. The body reads a white block the round dial never covers,
# one corner of the dial's picture per finish (Blender UV, 32 px blocks of 1024).
DIAL_CORNERS = {"camp_iron": (1 / 64, 63 / 64), "camp_brass": (1 / 64, 1 / 64)}
# Directions a face is looked at from when asking whether anything can see it.
_EYES = []
for _i in range(96):
    _z = 1 - (2 * _i + 1) / 96
    _r = math.sqrt(1 - _z * _z)
    _EYES.append(Vector((_r * math.cos(_i * 2.399963), _r * math.sin(_i * 2.399963), _z)))


def _share_finishes(mesh):
    names = [m.name for m in mesh.materials]
    others = [m for m in mesh.materials if m.name not in FINISHES]
    if len(others) == len(names):
        return
    shared = [get_mat("camp_gate")] + others
    uv = mesh.uv_layers.active or mesh.uv_layers.new(name="UVMap")
    index = []
    for p in mesh.polygons:
        name = names[p.material_index]
        if name in FINISHES:
            u = (FINISHES.index(name) + 0.5) / len(FINISHES)
            for li in p.loop_indices:
                uv.uv[li].vector = (u, 0.5)
            index.append(0)
        else:
            index.append(1 + [m.name for m in others].index(name))
    mesh.materials.clear()
    for m in shared:
        mesh.materials.append(m)
    mesh.polygons.foreach_set("material_index", index)


def _join_dial(body, dial):
    """The body and the dial as one mesh in the dial's material."""
    mesh = body.data.copy()
    names = [m.name for m in mesh.materials]
    uv = mesh.uv_layers.active or mesh.uv_layers.new(name=dial.data.uv_layers.active.name)
    for p in mesh.polygons:
        for li in p.loop_indices:
            uv.uv[li].vector = DIAL_CORNERS[names[p.material_index]]
    face = dial.data.copy()
    face.transform(body.matrix_world.inverted() @ dial.matrix_world)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.from_mesh(face)
    for f in bm.faces:
        f.material_index = 0
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.clear()
    mesh.materials.append(dial.data.materials[0])
    bpy.data.meshes.remove(face)
    return mesh


def _cull_unseen(mesh):
    """Drop the faces no eye can reach, every ray off them meeting their own part: bolt and rivet backs,
    and what lies inside another piece. A face is asked at points 3 cm apart. Nothing is assumed about the
    ground, as the cradle's sleepers and trough lie flush with it."""
    verts = [v.co.copy() for v in mesh.vertices]
    tree = BVHTree.FromPolygons(verts, [list(p.vertices) for p in mesh.polygons])

    def points(p):
        yield p.center
        a = verts[p.vertices[0]]
        for k in range(1, len(p.vertices) - 1):
            b, c = verts[p.vertices[k]], verts[p.vertices[k + 1]]
            steps = max(2, min(30, int(max((b - a).length, (c - a).length, (c - b).length) / 0.03)))
            for u in range(steps + 1):
                for w in range(steps + 1 - u):
                    yield p.center.lerp(a + (b - a) * (u / steps) + (c - a) * (w / steps), 0.97)

    def seen(p):
        for q in points(p):
            start = q + p.normal * 0.0006
            for d in _EYES:
                if d.dot(p.normal) > 0.02 and tree.ray_cast(start, d)[0] is None:
                    return True
        return False

    unseen = [p.index for p in mesh.polygons if p.area <= 0.5 and not seen(p)]
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.faces[i] for i in unseen], context="FACES")
    # Flat neighbours become one face: the same surface in fewer triangles.
    bmesh.ops.dissolve_limit(bm, angle_limit=0.002, verts=bm.verts[:], edges=bm.edges[:], delimit={"MATERIAL"})
    bm.to_mesh(mesh)
    bm.free()


def _as_drawn(root, cull):
    """Swap in the meshes the game should draw; returns what puts the authored ones back. cull: drop the
    cradle's unseen faces, for the near model only (the far ones are inside their budget without it)."""
    saved = []
    if root.name not in ONE_DRAW:
        return saved
    parts = {o.name: o for o in root.children_recursive if o.type == "MESH" and not o.name.endswith("-colonly")}
    bpy.context.view_layer.update()
    dial = parts.pop("gauge_face", None)
    if dial is not None:
        body = parts.pop("gauge_body")
        saved.append((body, body.data))
        body.data = _join_dial(body, dial)
        dial.select_set(False)
    for o in parts.values():
        saved.append((o, o.data))
        o.data = o.data.copy()
        if cull and root.name == "gate_cradle":
            _cull_unseen(o.data)
        _share_finishes(o.data)
    return saved


def export_glb(root, path, cull=False):
    bpy.ops.object.select_all(action="DESELECT")
    for o in bpy.context.scene.objects:
        p = o
        while p is not None:
            if p == root:
                o.select_set(True)
                break
            p = p.parent
    os.makedirs(os.path.dirname(path), exist_ok=True)
    authored = _as_drawn(root, cull)
    tris = tri_count(root)
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=False,
        export_materials="EXPORT",
        export_normals=True,
        export_vertex_color="ACTIVE",
        export_all_vertex_colors=False,
        export_extras=False,
        export_lights=False,
        export_cameras=False,
    )
    for o, mesh in authored:
        drawn, o.data = o.data, mesh
        bpy.data.meshes.remove(drawn)
    print(f"EXPORT {path} ({os.path.getsize(path)} B, {tris} tris)")


def _fix_winding_and_strip(mesh, min_diag=0.0):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    if len(bm.verts) == 0:
        bm.free()
        return
    seen = set()
    drop_verts = []
    flip_faces = []
    for v in bm.verts:
        if v in seen:
            continue
        stack = [v]
        comp_v = []
        comp_f = set()
        seen.add(v)
        min_x = max_x = v.co.x
        min_y = max_y = v.co.y
        min_z = max_z = v.co.z
        while stack:
            cur = stack.pop()
            comp_v.append(cur)
            cx, cy, cz = cur.co.x, cur.co.y, cur.co.z
            if cx < min_x: min_x = cx
            if cx > max_x: max_x = cx
            if cy < min_y: min_y = cy
            if cy > max_y: max_y = cy
            if cz < min_z: min_z = cz
            if cz > max_z: max_z = cz
            for f in cur.link_faces:
                comp_f.add(f)
            for e in cur.link_edges:
                ov = e.other_vert(cur)
                if ov not in seen:
                    seen.add(ov)
                    stack.append(ov)
        dx, dy, dz = max_x - min_x, max_y - min_y, max_z - min_z
        diag = math.sqrt(dx * dx + dy * dy + dz * dz)
        if min_diag > 0.0 and diag < min_diag:
            drop_verts.extend(comp_v)
            continue
        # Signed volume check on closed connected islands (exact match for model-check L33!)
        edges = {e for f in comp_f for e in f.edges}
        if all(len(e.link_faces) == 2 for e in edges) and comp_f:
            vol = 0.0
            for f in comp_f:
                vs = f.verts
                p0 = vs[0].co
                for i in range(1, len(vs) - 1):
                    vol += p0.dot(vs[i].co.cross(vs[i + 1].co))
            if vol < 0.0:
                flip_faces.extend(comp_f)
    if flip_faces:
        bmesh.ops.reverse_faces(bm, faces=flip_faces)
    if drop_verts and len(drop_verts) < len(bm.verts):
        bmesh.ops.delete(bm, geom=drop_verts, context="VERTS")
    bm.to_mesh(mesh)
    bm.free()


def build_lods_and_export(name, root, near_cap, skip_decimate=(), lod2_min_diag=0.30, lod2_ratio=0.22):
    """Export near + _lod1 (~35%) + _lod2 (~22% after stripping tiny detail islands)."""
    near_tris = tri_count(root)
    print(f"BUDGET {name} near={near_tris} (cap {near_cap})")
    export_glb(root, os.path.join(OUT_DIR, f"{name}.glb"), cull=True)

    for tag, ratio, min_d in (("lod1", 0.35, 0.0), ("lod2", lod2_ratio, lod2_min_diag)):
        saved = []
        for o in bpy.context.scene.objects:
            if o.type != "MESH" or o.name.endswith("-colonly") or o.name in skip_decimate:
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
            orig_mesh = o.data
            copy_mesh = orig_mesh.copy()
            o.data = copy_mesh
            if min_d > 0.0:
                _fix_winding_and_strip(o.data, min_diag=min_d)
            mod = o.modifiers.new("lod_dec", "DECIMATE")
            mod.decimate_type = "COLLAPSE"
            mod.ratio = ratio
            mod.use_collapse_triangulate = False
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier=mod.name)
            _fix_winding_and_strip(o.data, min_diag=0.0)
            while len(o.data.color_attributes) > 1:
                o.data.color_attributes.remove(o.data.color_attributes[-1])
            saved.append((o, orig_mesh, copy_mesh))
        export_glb(root, os.path.join(OUT_DIR, f"{name}_{tag}.glb"))
        for o, orig_mesh, copy_mesh in saved:
            o.data = orig_mesh
            bpy.data.meshes.remove(copy_mesh)


def render_camp_views(name, target_g, out_dir, distances=(12.0, 4.0, 1.0), cam_y_bias=0.0, side_deg=14.0, close_target_g=None, lens=35.0, ground_y=0.0):
    """Render 12 m, 4 m, and 1 m from front (+Z) in Camp's light (blue sky + warm side lamp)."""
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.eevee.taa_render_samples = 24
    scene.render.resolution_x = 960
    scene.render.resolution_y = 640
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.exposure = 0.25

    world = bpy.data.worlds.new("camp_world")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.28, 0.36, 0.50, 1.0)
    bg.inputs["Strength"].default_value = 0.65

    # Ground plane in dry canyon soil colour
    bpy.ops.mesh.primitive_plane_add(size=120.0, location=(0.0, 0.0, ground_y))
    g_obj = bpy.context.active_object
    g_mat = bpy.data.materials.new("_preview_ground")
    g_mat.use_nodes = True
    bsdf = g_mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.28, 0.19, 0.13, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.96
    g_obj.data.materials.append(g_mat)

    # Warm camp lamp from the front-left side (1.0, 0.72, 0.42)
    key = bpy.data.lights.new("camp_lamp_key", "AREA")
    key.color = (1.0, 0.72, 0.42)
    key.energy = 2600.0
    key.size = 2.4
    ko = bpy.data.objects.new("camp_lamp_key", key)
    ko.location = g(-7.5, 6.2, 6.5)
    ko.rotation_euler = (g(*target_g) - ko.location).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(ko)

    # Subtle cool sky rim from behind-right to separate silhouette
    rim = bpy.data.lights.new("camp_sky_rim", "SUN")
    rim.color = (0.48, 0.62, 0.88)
    rim.energy = 0.55
    ro = bpy.data.objects.new("camp_sky_rim", rim)
    ro.rotation_euler = (math.radians(52), math.radians(-12), math.radians(150))
    scene.collection.objects.link(ro)

    cam_d = bpy.data.cameras.new("cam")
    cam_d.lens = lens
    cam = bpy.data.objects.new("cam", cam_d)
    scene.collection.objects.link(cam)
    scene.camera = cam

    os.makedirs(out_dir, exist_ok=True)
    paths = []
    yaw = math.radians(side_deg)
    tgt_far = Vector(target_g)
    tgt_close = Vector(close_target_g) if close_target_g is not None else tgt_far
    for d in distances:
        tgt = tgt_close if d <= 4.5 else tgt_far
        cx = tgt.x + math.sin(yaw) * d
        cz = tgt.z + math.cos(yaw) * d
        cy = max(ground_y + 0.55, tgt.y + cam_y_bias + d * 0.12)
        cam.location = g(cx, cy, cz)
        look_t = g(tgt.x, tgt.y, tgt.z)
        cam.rotation_euler = (look_t - cam.location).to_track_quat("-Z", "Y").to_euler()
        p = os.path.join(out_dir, f"{name}_{d:g}m.png")
        scene.render.filepath = p
        bpy.ops.render.render(write_still=True)
        paths.append(p)
        print(f"RENDER {p}")

    # Clean up temporary preview scene objects
    for tmp in (g_obj, ko, ro, cam):
        bpy.data.objects.remove(tmp, do_unlink=True)
    return paths
