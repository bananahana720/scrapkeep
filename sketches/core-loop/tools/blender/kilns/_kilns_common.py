"""What the kiln recipes share: axes, the slots kiln_bodies.gd paints, a mesh with UVs in metres, and the export.

Points are in Godot's axes, y up. Vertex colour: R ash, G wet, B soot. The colours of the slots only serve previews here.
"""
import math
import os

import bpy
import bmesh
from mathutils import Vector

SLOT_COLORS = {
    "fired_brick":        ((0.46, 0.24, 0.16), 0.88, 0.00),
    "glazed_brick_green": ((0.18, 0.34, 0.26), 0.32, 0.04),
    "glazed_brick_brown": ((0.30, 0.18, 0.11), 0.36, 0.04),
    "soot_brick":         ((0.12, 0.10, 0.09), 0.94, 0.00),
    "iron_belt":          ((0.17, 0.17, 0.19), 0.58, 0.74),
    "iron_frame":         ((0.17, 0.17, 0.19), 0.58, 0.74),
    "clay":               ((0.52, 0.39, 0.28), 0.84, 0.00),
    "ash":                ((0.42, 0.39, 0.36), 0.96, 0.00),
    "fire_bar":           ((0.15, 0.14, 0.15), 0.70, 0.60),
    "coal":               ((0.03, 0.03, 0.03), 0.55, 0.00),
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
    if m is None:
        rgb, rough, metal = SLOT_COLORS[slot]
        m = bpy.data.materials.new(slot)
        m.use_nodes = True
        bsdf = m.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
    return m


def make_root(name):
    r = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(r)
    return r


class Part:
    def __init__(self, name, drop=0.0):
        # The model's origin lies this far over the height 0 of the points.
        self.name, self.drop = name, drop
        self.points, self.faces, self.uvs, self.cols, self.slots, self.mats = [], [], [], [], [], []

    def face(self, slot, pts, out, uv=None, col=None):
        """One face that looks toward `out`."""
        a, b, c = pts[0], pts[1], pts[2]
        u = [b[i] - a[i] for i in range(3)]
        v = [c[i] - a[i] for i in range(3)]
        if len(pts) == 4:
            v = [pts[3][i] - a[i] for i in range(3)] if sum(abs(x) for x in u) < 1e-9 else v
        n = (u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0])
        area = math.sqrt(sum(x * x for x in n))
        if area < 1e-7:
            return
        pts, uv, col = list(pts), list(uv) if uv else None, list(col) if isinstance(col, list) else [col or (0.0, 0.0, 0.15)] * len(pts)
        if sum(n[i] * out[i] for i in range(3)) < 0.0:
            pts.reverse()
            col.reverse()
            if uv:
                uv.reverse()
        if uv is None:
            k = max(range(3), key=lambda i: abs(n[i]))
            uv = [((p[2], p[1]) if k == 0 else (p[0], p[2]) if k == 1 else (p[0], p[1])) for p in pts]
        if slot not in self.mats:
            self.mats.append(slot)
        first = len(self.points)
        self.points += pts
        self.faces.append(tuple(range(first, first + len(pts))))
        self.uvs += uv
        self.cols += col
        self.slots.append(self.mats.index(slot))

    def block(self, slot, mid, size, a=0.0, tilt=0.0, col=None, skip_in=False):
        """A box turned by `a` about y (its z looks outward there) and by `tilt` about that way out."""
        ca, sa, ct, st = math.cos(a), math.sin(a), math.cos(tilt), math.sin(tilt)
        ax = ((ct * ca, st, -ct * sa), (-st * ca, ct, st * sa), (sa, 0.0, ca))
        h = [s * 0.5 for s in size]

        def p(x, y, z):
            return tuple(mid[i] + ax[0][i] * x * h[0] + ax[1][i] * y * h[1] + ax[2][i] * z * h[2] for i in range(3))
        for k in range(3):
            for s in (-1.0, 1.0):
                if skip_in and k == 2 and s < 0:
                    continue
                i, j = (k + 1) % 3, (k + 2) % 3
                q, uv = [], []
                for d, e in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    c = [0.0] * 3
                    c[k], c[i], c[j] = s, d, e
                    q.append(p(*c))
                    lay = (c[0] * h[0], c[1] * h[1]) if k == 2 else (c[2] * h[2], c[1] * h[1]) if k == 0 else (c[0] * h[0], c[2] * h[2])
                    uv.append((lay[0] + mid[0] + mid[2], lay[1] + mid[1]))
                self.face(slot, q, tuple(ax[k][i2] * s for i2 in range(3)), uv, col)

    def build(self, root):
        mesh = bpy.data.meshes.new(self.name)
        seat = [g(p[0], p[1] - self.drop, p[2]) for p in self.points]
        mesh.from_pydata(seat, [], self.faces)
        for slot in self.mats:
            mesh.materials.append(get_mat(slot))
        lay = mesh.uv_layers.new(name="UVMap")
        paint = mesh.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
        for i in range(len(self.points)):
            lay.data[i].uv = (self.uvs[i][0], self.uvs[i][1])
            paint.data[i].color = (*self.cols[i], 1.0)
        for f, s in zip(mesh.polygons, self.slots):
            f.material_index = s
            f.use_smooth = True
        weld = bmesh.new()
        weld.from_mesh(mesh)
        bmesh.ops.remove_doubles(weld, verts=weld.verts, dist=0.0005)
        weld.to_mesh(mesh)
        weld.free()
        mesh.set_sharp_from_angle(angle=math.radians(32.0))
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.parent = root
        return obj


def save(root, name, out_dir):
    tris = sum(len(p.vertices) - 2 for o in root.children for p in o.data.polygons)
    print(f"TRIS {name} {tris}")
    if not out_dir:
        return
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.join(out_dir, name + ".glb"), export_format="GLB", use_selection=True, export_yup=True,
                              export_materials="EXPORT", export_normals=True, export_vertex_color="ACTIVE", export_all_vertex_colors=False)
