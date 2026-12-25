"""Shared Blender 5.3 helper for close-up Camp story props (branch t3/story-things).

Conventions:
  - Godot coordinate helper: g(x, y, z) -> Blender (x, -z, y) so glTF export (+Y up)
    lands with Y up and front (+Z) facing the viewer verbatim.
  - Real-world metre scale (seen from 1 to 3 m).
  - Exactly ONE vertex colour set ("Color" -> COLOR_0):
      R = dust, G = wet/oil, B = rust/soot
  - Exact signed-volume winding check on closed islands to guarantee zero L33 findings.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
SKETCH = os.path.normpath(os.path.join(HERE, "..", "..", "..", ".."))
OUT_DIR = os.path.join(SKETCH, "assets", "models", "camp", "story")
TEX_DIR = os.path.join(SKETCH, "assets", "textures", "camp", "story")
sys.path.insert(0, os.path.join(SKETCH, "tools"))

import story_sheet  # noqa: E402

WOOD_SLOTS = ("oak_wood", "oak_dark", "wood_board")
DEFAULT_TEX = {
    "oak_wood":   os.path.join(TEX_DIR, "oak_wood.png"),
    "oak_dark":   os.path.join(TEX_DIR, "pine_wood.png"),
    "wood_board": os.path.join(TEX_DIR, "oak_wood.png"),
    "oak_end":    os.path.join(TEX_DIR, "oak_end_grain.png"),
}

# Quiet film-prop PBR preview colours (solid values with roughness/metallic tuned for close-ups).
MAT_DEF = {
    "tin_enamel":     ((0.40, 0.45, 0.42), 0.38, 0.35),
    "tin_bare":       ((0.68, 0.67, 0.64), 0.30, 0.88),
    "tin_rust":       ((0.36, 0.19, 0.12), 0.82, 0.25),
    "tin_inner":      ((0.74, 0.72, 0.68), 0.36, 0.72),
    "enamel_cream":   ((0.82, 0.77, 0.66), 0.26, 0.08),
    "enamel_rim":     ((0.14, 0.15, 0.17), 0.34, 0.55),
    "tea_liquid":     ((0.24, 0.10, 0.04), 0.08, 0.00),
    "butcher_paper":  ((0.68, 0.56, 0.40), 0.90, 0.00),
    "note_paper":     ((0.80, 0.75, 0.62), 0.92, 0.00),
    "twine_string":   ((0.50, 0.38, 0.22), 0.94, 0.00),
    "grip_wood":      ((0.22, 0.14, 0.09), 0.68, 0.00),
    "bread_crust":    ((0.54, 0.34, 0.17), 0.88, 0.00),
    "bread_crumb":    ((0.82, 0.71, 0.50), 0.92, 0.00),
    "flower_gold":    ((0.92, 0.72, 0.12), 0.72, 0.00),
    "leaf_green":     ((0.24, 0.38, 0.16), 0.78, 0.00),
    "oak_wood":       ((0.46, 0.34, 0.22), 0.78, 0.00),
    "oak_dark":       ((0.36, 0.30, 0.24), 0.82, 0.00),
    "oak_end":        ((0.44, 0.33, 0.22), 0.86, 0.00),
    "brass_aged":     ((0.74, 0.56, 0.26), 0.32, 0.88),
    "cast_iron":      ((0.16, 0.16, 0.18), 0.52, 0.74),
    "clock_glass":    ((0.86, 0.88, 0.86), 0.10, 0.00),
    "card_stock":     ((0.80, 0.72, 0.56), 0.90, 0.00),
    "card_face":      ((0.80, 0.72, 0.56), 0.90, 0.00),
    "wood_board":     ((0.42, 0.35, 0.28), 0.86, 0.00),
    "canvas_cloth":   ((0.64, 0.56, 0.43), 0.94, 0.00),
    "clay_brick":     ((0.52, 0.25, 0.17), 0.88, 0.00),
}


def g(x, y, z):
    return Vector((float(x), float(-z), float(y)))


def hn(seed, i):
    v = math.sin(seed * 12.9898 + i * 78.233) * 43758.5453
    return v - math.floor(v)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def get_mat(name, image_path=None, alpha=1.0):
    m = bpy.data.materials.get(name)
    if m is not None:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    rgb, rough, metal = MAT_DEF.get(name, ((0.5, 0.5, 0.5), 0.75, 0.0))
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if image_path and os.path.exists(image_path):
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(image_path, check_existing=True)
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    if alpha < 0.99:
        m.surface_render_method = "BLENDED"
        bsdf.inputs["Alpha"].default_value = alpha
    return m


class Builder:
    def __init__(self, name, origin_g=(0.0, 0.0, 0.0)):
        self.name = name
        self.origin = Vector(origin_g)
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.float_color.new("Color")
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.slots = []
        self._uv_counter = 0

    def _slot(self, name):
        if name not in self.slots:
            self.slots.append(name)
        return self.slots.index(name)

    def _paint(self, faces, slot, wear=(0.12, 0.0, 0.14)):
        si = self._slot(slot)
        c = (wear[0], wear[1], wear[2], 1.0)
        for f in faces:
            f.material_index = si
            for lp in f.loops:
                lp[self.col] = c

    def _mtx(self, center_g, rot_g=(0.0, 0.0, 0.0), scale=(1.0, 1.0, 1.0)):
        cg = Vector(center_g) - self.origin
        cb = g(cg.x, cg.y, cg.z)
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
        if ln < 1e-6:
            return None, 0.0
        zd = d / ln
        uh = Vector(up_hint_g)
        if abs(zd.dot(uh.normalized())) > 0.96:
            uh = Vector((1.0, 0.0, 0.0))
        xd = uh.cross(zd).normalized()
        yd = zd.cross(xd).normalized()
        mid = (a + b) * 0.5
        cb = g(mid.x, mid.y, mid.z)
        ex, ey, ez = g(*xd), g(*yd), g(*zd)
        return Matrix((
            (ex.x, ey.x, ez.x, cb.x),
            (ex.y, ey.y, ez.y, cb.y),
            (ex.z, ey.z, ez.z, cb.z),
            (0.0, 0.0, 0.0, 1.0),
        )), ln

    def box(self, slot, size_g, center_g, rot_g=(0.0, 0.0, 0.0), ch=0.0, wear=(0.12, 0.0, 0.14), without=(), tint=None):
        """`without` leaves out sides nobody sees, `tint` gives sides another slot. Sides: "+x", "-x" to "-z", as the box lies unturned."""
        before = set(self.bm.faces)
        mtx_unit = self._mtx(center_g, rot_g, (1.0, 1.0, 1.0))
        mtx_full = self._mtx(center_g, rot_g, size_g)
        bmesh.ops.create_cube(self.bm, size=1.0, matrix=mtx_full)
        faces = [f for f in self.bm.faces if f not in before]
        if ch > 0.0:
            edges = list({e for f in faces for e in f.edges})
            bmesh.ops.bevel(self.bm, geom=edges, offset=ch, segments=1, affect="EDGES", clamp_overlap=True)
            faces = [f for f in self.bm.faces if f not in before]
        self._paint(faces, slot, wear)
        if slot in WOOD_SLOTS:
            self._uv_wood_box(faces, mtx_unit, size_g)
        if without or tint:
            self.bm.normal_update()
            back = mtx_unit.inverted().to_3x3()
            sides = {side: [f for f in faces if (back @ f.normal)["xyz".index(side[1])] * (1.0 if side[0] == "+" else -1.0) > 0.99]
                     for side in (*without, *(tint or {}))}
            for side, other in (tint or {}).items():
                self._paint(sides[side], other, wear)
            gone = [f for side in without for f in sides[side]]
            faces = [f for f in faces if f not in gone]
            bmesh.ops.delete(self.bm, geom=gone, context="FACES")
        return faces

    def _uv_wood_box(self, faces, mtx_unit, size_g):
        """Lay straight wood grain along the box's longest local axis; ring end-grain on cut ends."""
        self.bm.normal_update()
        inv = mtx_unit.inverted()
        inv_rot = inv.to_3x3()
        # inv_rot transforms Blender face normals BACK into un-swapped Godot local axes (X, Y, Z)!
        dims = (max(1e-4, float(size_g[0])), max(1e-4, float(size_g[1])), max(1e-4, float(size_g[2])))
        long_ax = max(range(3), key=lambda i: dims[i])
        other_ax = [i for i in range(3) if i != long_ax]
        self._uv_counter += 1
        uo = hn(19, self._uv_counter)
        vo = hn(37, self._uv_counter)
        end_si = self._slot("oak_end")
        uv_scale = 0.85 if dims[long_ax] >= 0.8 else 1.45
        for f in faces:
            ln = inv_rot @ f.normal
            if abs(ln[long_ax]) > 0.72:
                # Cut end face -> concentric growth rings centered on face!
                f.material_index = end_si
                du, dv = max(1e-3, dims[other_ax[0]]), max(1e-3, dims[other_ax[1]])
                for lp in f.loops:
                    lp_loc = inv @ lp.vert.co
                    lp[self.uv].uv = (0.5 + lp_loc[other_ax[0]] / du * 0.82,
                                      0.5 + lp_loc[other_ax[1]] / dv * 0.82)
            else:
                # Long side/bevel face -> straight grain strictly along long_ax!
                an = (abs(ln[0]), abs(ln[1]), abs(ln[2]))
                v_ax = other_ax[1] if an[other_ax[0]] >= an[other_ax[1]] else other_ax[0]
                for lp in f.loops:
                    lp_loc = inv @ lp.vert.co
                    lp[self.uv].uv = (lp_loc[long_ax] * uv_scale + uo,
                                      lp_loc[v_ax] * (uv_scale * 1.15) + vo)

    def cyl(self, slot, a_g, b_g, r1, r2=None, segs=16, smooth=True, wear=(0.10, 0.0, 0.12), caps=True):
        if r2 is None:
            r2 = r1
        m, ln = self._basis(a_g, b_g)
        if m is None:
            return []
        before = set(self.bm.faces)
        bmesh.ops.create_cone(self.bm, cap_ends=caps, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=ln, matrix=m)
        faces = [f for f in self.bm.faces if f not in before]
        self._paint(faces, slot, wear)
        axis_b = (m.to_3x3() @ Vector((0, 0, 1))).normalized()
        if smooth:
            for f in faces:
                if abs(f.normal.dot(axis_b)) < 0.85:
                    f.smooth = True
        if slot in WOOD_SLOTS:
            self.bm.normal_update()
            inv = m.inverted()
            self._uv_counter += 1
            uo = hn(29, self._uv_counter)
            vo = hn(53, self._uv_counter)
            end_si = self._slot("oak_end")
            rm = max(1e-3, max(r1, r2))
            for f in faces:
                if abs(f.normal.dot(axis_b)) >= 0.85:
                    f.material_index = end_si
                    for lp in f.loops:
                        lp_loc = inv @ lp.vert.co
                        lp[self.uv].uv = (0.5 + lp_loc.x / (rm * 2.4), 0.5 + lp_loc.y / (rm * 2.4))
                else:
                    for lp in f.loops:
                        lp_loc = inv @ lp.vert.co
                        ang = math.atan2(lp_loc.y, lp_loc.x) / math.tau
                        lp[self.uv].uv = (lp_loc.z * 0.95 + uo, ang * 1.2 + vo)
        return faces

    def lathe(self, slot, profile_ry, center_g=(0.0, 0.0, 0.0), segs=24, smooth=True, close_caps=True, wear=(0.10, 0.0, 0.10)):
        """Revolve [(radius, y_local), ...] around Y axis."""
        cx, cy, cz = center_g
        rings = []
        for r, py in profile_ry:
            ring = []
            for k in range(segs):
                a = k * math.tau / segs
                wp = Vector((cx + math.cos(a) * r, cy + py, cz + math.sin(a) * r)) - self.origin
                ring.append(self.bm.verts.new(g(*wp)))
            rings.append(ring)
        faces = []
        for j in range(len(rings) - 1):
            r0, r1 = rings[j], rings[j + 1]
            for k in range(segs):
                kn = (k + 1) % segs
                f = self.bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
                f.smooth = smooth
                faces.append(f)
        if close_caps:
            if profile_ry[0][0] > 1e-4:
                faces.append(self.bm.faces.new(list(reversed(rings[0]))))
            if profile_ry[-1][0] > 1e-4:
                faces.append(self.bm.faces.new(rings[-1]))
        self._paint(faces, slot, wear)
        return faces

    def swept_tube(self, slot, pts_g, radius=0.004, segs=8, closed=False, wear=(0.08, 0.0, 0.10)):
        """Sweep circular cross-section along pts_g with parallel-transported frame (zero twist/pinch!)."""
        rings = []
        n = len(pts_g)
        tangents = []
        for i in range(n):
            if closed:
                t = (Vector(pts_g[(i + 1) % n]) - Vector(pts_g[(i - 1) % n]))
            elif i == 0:
                t = Vector(pts_g[1]) - Vector(pts_g[0])
            elif i == n - 1:
                t = Vector(pts_g[-1]) - Vector(pts_g[-2])
            else:
                t = Vector(pts_g[i + 1]) - Vector(pts_g[i - 1])
            tangents.append(t.normalized() if t.length > 1e-6 else Vector((0, 1, 0)))

        t0 = tangents[0]
        uh = Vector((0, 0, 1)) if abs(t0.z) < 0.90 else Vector((1, 0, 0))
        u = t0.cross(uh).normalized()
        v = t0.cross(u).normalized()
        for i, pg in enumerate(pts_g):
            p = Vector(pg) - self.origin
            ti = tangents[i]
            if i > 0:
                tp = tangents[i - 1]
                q = tp.rotation_difference(ti)
                u = (q @ u).normalized()
                v = ti.cross(u).normalized()
            ring = [self.bm.verts.new(g(*(p + (u * math.cos(k * math.tau / segs) + v * math.sin(k * math.tau / segs)) * radius)))
                    for k in range(segs)]
            rings.append(ring)
        faces = []
        limit = n if closed else n - 1
        for i in range(limit):
            r0, r1 = rings[i], rings[(i + 1) % n]
            for k in range(segs):
                kn = (k + 1) % segs
                f = self.bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
                f.smooth = True
                faces.append(f)
        if not closed:
            faces.append(self.bm.faces.new(list(reversed(rings[0]))))
            faces.append(self.bm.faces.new(rings[-1]))
        self._paint(faces, slot, wear)
        return faces

    def slab(self, slot, outline_g, depth_g, wear=(0.12, 0.0, 0.14)):
        """A flat piece with this outline, as thick as `depth_g` is long."""
        near = [self.bm.verts.new(g(*(Vector(p) - self.origin))) for p in outline_g]
        far = [self.bm.verts.new(g(*(Vector(p) - self.origin + Vector(depth_g)))) for p in outline_g]
        faces = [self.bm.faces.new(near), self.bm.faces.new(far[::-1])]
        for a, c in zip(range(len(near)), [*range(1, len(near)), 0]):
            faces.append(self.bm.faces.new((near[c], near[a], far[a], far[c])))
        self._paint(faces, slot, wear)
        return faces

    def sheet(self, slot, rows_g, thick, wear=(0.06, 0.0, 0.05), back=True):
        """A thin sheet through rows of points, its back `thick` behind them along -Z. Without `back` only its edge is as thick."""
        fronts, backs = ([[self.bm.verts.new(g(*(Vector(p) - self.origin - Vector((0.0, 0.0, off))))) for p in row] for row in rows_g]
                         for off in (0.0, thick))
        nj, ni = len(rows_g) - 1, len(rows_g[0]) - 1
        faces = []
        for j in range(nj):
            for i in range(ni):
                faces.append(self.bm.faces.new((fronts[j][i], fronts[j][i + 1], fronts[j + 1][i + 1], fronts[j + 1][i])))
                if back:
                    faces.append(self.bm.faces.new((backs[j + 1][i], backs[j + 1][i + 1], backs[j][i + 1], backs[j][i])))
        for f in faces:
            f.smooth = True
        rim = [(0, i) for i in range(ni)] + [(j, ni) for j in range(nj)] + [(nj, i) for i in range(ni, 0, -1)] + [(j, 0) for j in range(nj, 0, -1)]
        for a, c in zip(rim, rim[1:] + rim[:1]):
            faces.append(self.bm.faces.new((backs[a[0]][a[1]], backs[c[0]][c[1]], fronts[c[0]][c[1]], fronts[a[0]][a[1]])))
        if not back:
            bmesh.ops.delete(self.bm, geom=[v for row in backs for v in row if not v.link_faces], context="VERTS")
        self._paint(faces, slot, wear)
        return faces

    def corrugated_sheet_with_hole(self, slot, width, height, thick, hole_r=0.030, hole_xy=(0.0, 0.0),
                                   amp=0.008, freq=52.0, nx=26, ny=18, rim_slot=None, uv_scale=2.6):
        """True regular-grid corrugated sheet along X with ONE clean cylindrical through-hole (zero starburst!)."""
        hw, hh = width * 0.5, height * 0.5
        hx, hy = hole_xy
        ht = thick * 0.5

        def zw(x):
            return amp * math.sin(x * freq)

        # Build front & back regular grid vertices, snapping vertices inside hole_r outward onto the circle!
        fgrid = [[None] * (ny + 1) for _ in range(nx + 1)]
        bgrid = [[None] * (ny + 1) for _ in range(nx + 1)]
        skip = set()
        for i in range(nx):
            for j in range(ny):
                cx = -hw + (i + 0.5) * width / nx
                cy = -hh + (j + 0.5) * height / ny
                if math.hypot(cx - hx, cy - hy) < hole_r * 1.15:
                    skip.add((i, j))

        # Collect cell boundary loop around skipped hole cells
        used_verts = {}
        def get_fb(i, j):
            if (i, j) in used_verts:
                return used_verts[(i, j)]
            px = -hw + i * width / nx
            py = -hh + j * height / ny
            # Check if vertex sits on boundary between skipped & kept cells
            in_skip = sum(1 for di in (-1, 0) for dj in (-1, 0)
                          if 0 <= i + di < nx and 0 <= j + dj < ny and (i + di, j + dj) in skip)
            in_kept = sum(1 for di in (-1, 0) for dj in (-1, 0)
                          if 0 <= i + di < nx and 0 <= j + dj < ny and (i + di, j + dj) not in skip)
            if in_skip > 0 and in_kept > 0:
                dx, dy = px - hx, py - hy
                dl = max(1e-6, math.hypot(dx, dy))
                px, py = hx + (dx / dl) * hole_r, hy + (dy / dl) * hole_r
            wv = zw(px)
            vf = self.bm.verts.new(g(*(Vector((px, py, ht + wv)) - self.origin)))
            vb = self.bm.verts.new(g(*(Vector((px, py, -ht + wv)) - self.origin)))
            used_verts[(i, j)] = (vf, vb)
            fgrid[i][j] = vf
            bgrid[i][j] = vb
            return (vf, vb)

        faces_main, faces_rim = [], []
        edge_count = {}
        def add_edge(a, b):
            key = (min(a, b), max(a, b))
            edge_count[key] = edge_count.get(key, []) + [(a, b)]

        for i in range(nx):
            for j in range(ny):
                if (i, j) in skip:
                    continue
                vf00, vb00 = get_fb(i, j)
                vf10, vb10 = get_fb(i + 1, j)
                vf11, vb11 = get_fb(i + 1, j + 1)
                vf01, vb01 = get_fb(i, j + 1)
                ff = self.bm.faces.new((vf00, vf10, vf11, vf01))
                fb = self.bm.faces.new((vb01, vb11, vb10, vb00))
                ff.smooth = True
                fb.smooth = True
                faces_main.append(ff)
                faces_main.append(fb)
                for a, b in (((i, j), (i + 1, j)), ((i + 1, j), (i + 1, j + 1)),
                             ((i + 1, j + 1), (i, j + 1)), ((i, j + 1), (i, j))):
                    add_edge(a, b)

        for key, uses in edge_count.items():
            if len(uses) != 1:
                continue
            a, b = uses[0]
            fa, ba = used_verts[a]
            fb, bb = used_verts[b]
            is_outer = (a[0] in (0, nx) and b[0] in (0, nx)) or (a[1] in (0, ny) and b[1] in (0, ny))
            fr = self.bm.faces.new((fb, fa, ba, bb))
            if is_outer:
                faces_main.append(fr)
            else:
                fr.smooth = True
                faces_rim.append(fr)

        for f in faces_main + faces_rim:
            for lp in f.loops:
                vb = lp.vert.co
                lp[self.uv].uv = (vb.x * uv_scale + 0.5, vb.z * uv_scale + 0.5)
        self._paint(faces_main, slot, (0.10, 0.0, 0.12))
        self._paint(faces_rim, rim_slot or slot, (0.06, 0.0, 0.04))
        return faces_main + faces_rim

    def plate_with_round_hole(self, slot, width, height, thick, hole_r=0.030, hole_xy=(0.0, 0.0),
                              segs=24, wave_fn=None, center_g=(0.0, 0.0, 0.0), wear=(0.14, 0.0, 0.16), rim_slot=None,
                              flat_wave_normals=False, rings=1, uv_scale=3.0):
        """True watertight rectangular slab in XY plane with ONE clean cylindrical through-hole!"""
        hw, hh = width * 0.5, height * 0.5
        hx, hy = hole_xy
        cx, cy, cz = center_g
        ht = thick * 0.5

        def outer_pt(ang):
            dx, dy = math.cos(ang), math.sin(ang)
            sx = ((hw - hx) / dx) if dx > 1e-6 else ((-hw - hx) / dx if dx < -1e-6 else 1e9)
            sy = ((hh - hy) / dy) if dy > 1e-6 else ((-hh - hy) / dy if dy < -1e-6 else 1e9)
            s = min(sx, sy)
            return (hx + dx * s, hy + dy * s)

        def dz(x, y):
            return wave_fn(x, y) if wave_fn is not None else 0.0

        # Pin all 4 exact rectangular corners so silhouette corners are never clipped!
        base_angles = [k * math.tau / segs for k in range(segs)]
        corner_angles = [
            math.atan2(hh - hy, hw - hx) % math.tau,
            math.atan2(hh - hy, -hw - hx) % math.tau,
            math.atan2(-hh - hy, -hw - hx) % math.tau,
            math.atan2(-hh - hy, hw - hx) % math.tau,
        ]
        angles = []
        for a in sorted(base_angles + corner_angles):
            if not angles or (a - angles[-1]) > 1e-3:
                angles.append(a)
        if len(angles) > 1 and (math.tau - (angles[-1] - angles[0])) < 1e-3:
            angles.pop()
        n_ang = len(angles)
        n_rings = max(1, int(rings))

        front_rings, back_rings = [], []
        for r_idx in range(n_rings + 1):
            t = r_idx / float(n_rings)
            fr, br = [], []
            for a in angles:
                ix, iy = hx + math.cos(a) * hole_r, hy + math.sin(a) * hole_r
                ox, oy = outer_pt(a)
                px = ix + (ox - ix) * t
                py = iy + (oy - iy) * t
                wp = dz(px, py)
                fr.append(self.bm.verts.new(g(*(Vector((cx + px, cy + py, cz + ht + wp)) - self.origin))))
                br.append(self.bm.verts.new(g(*(Vector((cx + px, cy + py, cz - ht + wp)) - self.origin))))
            front_rings.append(fr)
            back_rings.append(br)

        f_in, b_in = front_rings[0], back_rings[0]
        f_out, b_out = front_rings[-1], back_rings[-1]

        faces_main, faces_rim = [], []
        for k in range(n_ang):
            kn = (k + 1) % n_ang
            for r_idx in range(n_rings):
                fi0, fi1 = front_rings[r_idx], front_rings[r_idx + 1]
                bi0, bi1 = back_rings[r_idx], back_rings[r_idx + 1]
                ff = self.bm.faces.new((fi0[k], fi1[k], fi1[kn], fi0[kn]))
                fb = self.bm.faces.new((bi0[kn], bi1[kn], bi1[k], bi0[k]))
                ff.smooth = not flat_wave_normals
                fb.smooth = not flat_wave_normals
                faces_main.append(ff)
                faces_main.append(fb)
            faces_main.append(self.bm.faces.new((f_out[k], b_out[k], b_out[kn], f_out[kn])))
            # Clean inner cylindrical bore
            fr = self.bm.faces.new((f_in[kn], b_in[kn], b_in[k], f_in[k]))
            fr.smooth = True
            faces_rim.append(fr)
        # Clean planar UVs so wood/brick/canvas/enamel textures map crisply without stretching!
        for f in faces_main + faces_rim:
            for lp in f.loops:
                vb = lp.vert.co
                lp[self.uv].uv = (vb.x * uv_scale + 0.5, vb.z * uv_scale + 0.5)
        self._paint(faces_main, slot, wear)
        self._paint(faces_rim, rim_slot or slot, (0.06, 0.0, 0.04))
        return faces_main + faces_rim

    def uv_quad(self, slot, width, height, center_g, rot_g=(0.0, 0.0, 0.0)):
        """Flat +Z-facing textured quad with clean [0..1] UV map."""
        m = self._mtx(center_g, rot_g, (1.0, 1.0, 1.0))
        hw, hh = width * 0.5, height * 0.5
        v0 = self.bm.verts.new(m @ Vector((-hw, -hh, 0.0)))
        v1 = self.bm.verts.new(m @ Vector((+hw, -hh, 0.0)))
        v2 = self.bm.verts.new(m @ Vector((+hw, +hh, 0.0)))
        v3 = self.bm.verts.new(m @ Vector((-hw, +hh, 0.0)))
        fc = self.bm.faces.new((v0, v1, v2, v3))
        for lp, uv in zip(fc.loops, ((0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0))):
            lp[self.uv].uv = uv
            lp[self.col] = (0.0, 0.0, 0.0, 1.0)
        fc.material_index = self._slot(slot)
        return fc

    def box_uv(self, faces, scale=2.5):
        """Simple clean triplanar UV projection on created faces so wood/enamel textures map crisply."""
        self.bm.normal_update()
        for f in faces:
            n = f.normal
            ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
            for lp in f.loops:
                p = lp.vert.co
                if ax >= ay and ax >= az:
                    lp[self.uv].uv = (p.y * scale + 0.5, p.z * scale + 0.5)
                elif ay >= ax and ay >= az:
                    lp[self.uv].uv = (p.x * scale + 0.5, p.z * scale + 0.5)
                else:
                    lp[self.uv].uv = (p.x * scale + 0.5, p.y * scale + 0.5)

    def to_object(self, parent=None, image_map=None, alpha_map=None, uv_scale=2.5):
        _fix_winding_bm(self.bm)
        # Auto-attach real straight-grain wood & end-grain textures whenever wood slots appear!
        eff_map = dict(image_map) if image_map else {}
        for ws, wp in DEFAULT_TEX.items():
            if ws in self.slots and ws not in eff_map and os.path.exists(wp):
                eff_map[ws] = wp
        # Preserve explicit UVs from box/cyl wood grain & uv_quad; only auto-project zeroed faces!
        if eff_map:
            self.bm.normal_update()
            for f in self.bm.faces:
                slot = self.slots[f.material_index] if f.material_index < len(self.slots) else ""
                if slot in eff_map and all(lp[self.uv].uv.length < 1e-5 for lp in f.loops):
                    n = f.normal
                    ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
                    for lp in f.loops:
                        p = lp.vert.co
                        if ax >= ay and ax >= az:
                            lp[self.uv].uv = (p.y * uv_scale + 0.5, p.z * uv_scale + 0.5)
                        elif ay >= ax and ay >= az:
                            lp[self.uv].uv = (p.x * uv_scale + 0.5, p.z * uv_scale + 0.5)
                        else:
                            lp[self.uv].uv = (p.x * uv_scale + 0.5, p.y * uv_scale + 0.5)
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        for slot in self.slots:
            img = eff_map.get(slot)
            alp = alpha_map.get(slot, 1.0) if alpha_map else 1.0
            mesh.materials.append(get_mat(slot, img, alp))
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


def export_glb(root, path, moving=(), on_sheet=True):
    """`moving` names the nodes the game turns or shifts by themselves; all others become one."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in bpy.context.scene.objects:
        p = o
        while p is not None:
            if p == root:
                o.select_set(True)
                break
            p = p.parent
    os.makedirs(os.path.dirname(path), exist_ok=True)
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
    if on_sheet:
        story_sheet.fold(path, moving)


def export_with_lods(name, root, lod1_ratio=0.45, lod2_ratio=0.22):
    export_glb(root, os.path.join(OUT_DIR, f"{name}.glb"))
    for tag, ratio in (("lod1", lod1_ratio), ("lod2", lod2_ratio)):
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
        export_glb(root, os.path.join(OUT_DIR, f"{name}_{tag}.glb"))
        for o, orig, cpy in saved:
            o.data = orig
            bpy.data.meshes.remove(cpy)
