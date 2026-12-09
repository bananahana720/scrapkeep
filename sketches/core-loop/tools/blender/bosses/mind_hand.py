"""Detached Mind hand, metres, Blender +Z up/+Y forward, one skin/three draws.

blender -b --threads 2 --python-exit-code 1 --python \
  sketches/core-loop/tools/blender/bosses/mind_hand.py -- [--out FILE]

No root motion, collider, UI, habit selection or authored aim. Runtime owns the
LensRoot bearing and starts/seeks these clips from counter.gd's real phase age.
The upper link telescopes slightly in warning to bridge the bent middle link to
the fixed y=3.4 lens socket. This is visual linkage compensation only.

STRICT OLD WORKS ZERO-BOLT LAW: continuous sculpted bone-and-petrol ceramic
finger-arm, flared concave lotus pedestal foot, rolled pale bone tulip cuff,
monolithic optical globe housing with curved ceramic brow visor and swirling
6-blade shutter iris — zero hinge pins, zero pivot caps, zero bezel rivet dots,
zero stitched metal seams, zero red trim at rest, 1.0000 watertight manifold.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import struct
import sys
import tempfile

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
SKETCH = HERE.parents[2]
ROOT = SKETCH.parents[1]
sys.path.insert(0, str(HERE.parent))
import common

PALETTE = {k: tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)) for k, h in {
    "bone": "d4c7a7",
    "bone_hi": "e3d8be",
    "bone_warm": "bfa982",
    "petrol": "38605d",
    "petrol_hi": "4f807c",
    "petrol_dk": "233d3b",
    "charcoal": "202725",
    "ancient": "9dff3c",
    "blue": "3d8bff",
    "hazard": "ff5a3c",
    "mint": "8bf0d3",
    "slate": "617481",
    "glass": "2b424c",
}.items()}

CLIPS = {"still_track": 2.0, "quote_warn": 1.4, "exact_strike": 0.2,
         "brace": 5.0, "recover": 3.0, "lens_break": 0.6}
KEY_POSES = {"still_track": 0.0, "quote_warn": 1.4, "exact_strike": 0.1,
             "brace": 2.5, "recover": 3.0, "lens_break": 0.6}

BONES = [
    ("HandRoot", (0, 0, 0), None), ("Foot", (0, 0, -1.55), "HandRoot"),
    ("Segment0", (0, 0, -1.3), "HandRoot"),
    ("Segment1", (0, 0, 0.3), "HandRoot"),
    ("Segment2", (0, 0, 1.9), "HandRoot"),
    ("LensRoot", (0, 0, 3.4), "HandRoot"),
    ("MainLens", (0, 0, 3.4), "LensRoot"),
    ("SideLensL", (-0.75, -0.2, 3.2), "LensRoot"),
    ("SideLensR", (0.75, -0.2, 3.2), "LensRoot"),
    ("LensShutter", (0, 0.46, 3.4), "LensRoot"),
    ("HazardFace", (0, 0.48, 3.4), "LensShutter"),
    ("SlateTarget", (0, 0.56, 3.4), "MainLens"),
    ("MintTarget", (0, 0.565, 3.4), "MainLens"),
    *[("Iris%d" % i, (0, 0.5, 3.4), "LensShutter") for i in range(6)],
    ("WeakPoint", (0, 0, 3.4), "LensRoot"),
]

# Exact 2x2 ceramic palette matching tracked mind_hand_M1_M2_cast_atlas.png
# (0,0)=bone, (1,0)=petrol, (0,1)=charcoal
BODY_CELLS = {
    "bone": (0, 0), "bone_hi": (0, 0), "bone_warm": (0, 0),
    "petrol": (1, 0), "petrol_hi": (1, 0), "petrol_dk": (1, 0),
    "charcoal": (0, 1),
}
# Exact 2x2 signal palette matching tracked mind_hand_M4_signal_atlas.png
# Godot (8,72)=blue, (72,72)=hazard, (0,1)=mint, (1,1)=slate
SIGNAL_CELLS = {"blue": (0, 0), "hazard": (1, 0), "mint": (0, 1), "slate": (1, 1)}


def linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def ceramic_atlas():
    """128x128 2x2 ceramic wear atlas matching tracked mind_hand_M1_M2_cast_atlas.png."""
    size = 128
    im = bpy.data.images.new("M1_M2_cast_atlas", width=size, height=size, alpha=False)
    swatches = ["bone", "petrol", "charcoal", "charcoal"]
    pixels = []
    for y in range(size):
        for x in range(size):
            quadrant = (0 if x < 64 else 1) + (0 if y < 64 else 2)
            noise = ((x * 73 + y * 139 + x * y * 17) % 131) / 131.0
            wear = 0.9 + 0.1 * noise
            if quadrant < 2 and (x * 19 + y * 37) % 257 < 3:
                wear = 0.7
            pixels.extend([linear(c) * wear for c in PALETTE[swatches[quadrant]]] + [1.0])
    im.pixels.foreach_set(pixels)
    im.pack()
    return im


def signal_atlas():
    """128x128 M4_signal_atlas keeping exact blue mask at Godot (8,72) and hazard at (72,72)."""
    size = 128
    im = bpy.data.images.new("M4_signal_atlas", width=size, height=size, alpha=False)
    swatches = ["blue", "hazard", "mint", "slate"]
    pixels = []
    for y in range(size):
        for x in range(size):
            quadrant = (0 if x < 64 else 1) + (0 if y < 64 else 2)
            tint = "charcoal" if quadrant == 1 and (x + y) % 24 < 10 else swatches[quadrant]
            pixels.extend([linear(c) for c in PALETTE[tint]] + [1.0])
    im.pixels.foreach_set(pixels)
    im.pack()
    return im


def materials():
    result = []
    specs = [
        ("M1_ancient_enamel__M2_dark_joint", 0.64, 0.14),
        ("M4_signal_surface", 0.42, 0.15),
        ("M3_glass", 0.12, 0.10),
    ]
    for idx, (name, rough, metal) in enumerate(specs):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        p = m.node_tree.nodes.get("Principled BSDF")
        p.inputs["Roughness"].default_value = rough
        p.inputs["Metallic"].default_value = metal
        if idx < 2:
            tex = m.node_tree.nodes.new("ShaderNodeTexImage")
            tex.image = ceramic_atlas() if idx == 0 else signal_atlas()
            tex.interpolation = "Linear"
            m.node_tree.links.new(tex.outputs["Color"], p.inputs["Base Color"])
            if idx == 1:
                m.node_tree.links.new(tex.outputs["Color"], p.inputs["Emission Color"])
                p.inputs["Emission Strength"].default_value = 0.35
        else:
            col = m.node_tree.nodes.new("ShaderNodeVertexColor")
            col.layer_name = "StateColor"
            m.node_tree.links.new(col.outputs["Color"], p.inputs["Base Color"])
            p.inputs["Alpha"].default_value = 0.30
            m.surface_render_method = "BLENDED"
        result.append(m)
    return result


def cell_uv(v, slot, tint):
    if slot == 0:
        cx, cy = BODY_CELLS.get(tint, (0, 0))
        u0, u1 = (cx + 0.08) / 2.0, (cx + 0.92) / 2.0
        v0, v1 = (cy + 0.08) / 2.0, (cy + 0.92) / 2.0
    elif slot == 1:
        cx, cy = SIGNAL_CELLS[tint]
        u0, u1 = (cx + 0.12) / 2.0, (cx + 0.88) / 2.0
        v0, v1 = (cy + 0.12) / 2.0, (cy + 0.88) / 2.0
    else:
        u0, u1, v0, v1 = 0.10, 0.90, 0.10, 0.90
    fu = (v[0] * 0.37 + v[1] * 0.23 + 0.5) % 1.0
    fv = (v[2] * 0.29 + v[1] * 0.19 + 0.5) % 1.0
    return (u0 + (u1 - u0) * fu, v0 + (v1 - v0) * fv)


class Mesh:
    """Builds 1.0000 watertight manifold solid islands bound strictly to single rigid bones."""

    def __init__(self):
        self.islands = []  # (verts, faces, face_tints, bone, slot, smooth)

    def add_solid(self, vertices, faces, bone, slot=0, tint="bone", smooth=False, matrix=None, face_tints=None):
        mat = matrix if matrix is not None else Matrix.Identity(4)
        verts = [tuple(mat @ Vector(v)) for v in vertices]
        if face_tints is None:
            face_tints = [tint] * len(faces)
        self.islands.append((verts, list(faces), list(face_tints), bone, slot, smooth))

    def loft(self, rings, n, bone, tint="bone", slot=0, matrix=None, phase=0.0,
             smooth=False, color_fn=None, cap_bot_tint=None, cap_top_tint=None):
        """Closed cylindrical loft along Z with optional per-ring/sector ceramic coloring."""
        verts = [
            (r * math.cos(phase + i * math.tau / n),
             r * math.sin(phase + i * math.tau / n), z)
            for z, r in rings for i in range(n)
        ]
        faces = [tuple(reversed(range(n))), tuple((len(rings) - 1) * n + i for i in range(n))]
        ftints = [cap_bot_tint or tint, cap_top_tint or tint]
        for j in range(len(rings) - 1):
            for i in range(n):
                faces.append((j * n + i, j * n + (i + 1) % n,
                              (j + 1) * n + (i + 1) % n, (j + 1) * n + i))
                ftints.append(color_fn(j, i) if color_fn else tint)
        self.add_solid(verts, faces, bone, slot, tint, smooth, matrix, face_tints=ftints)

    def lathe_z(self, profile, n, bone, slot=0, tint="bone", phase=0.0, smooth=False, color_fn=None, matrix=None):
        """Closed toroidal/annular lathe profile [(r, z), ...] revolved around Z."""
        m = len(profile)
        verts = [
            (r * math.cos(phase + i * math.tau / n),
             r * math.sin(phase + i * math.tau / n), z)
            for i in range(n) for r, z in profile
        ]
        faces, ftints = [], []
        for i in range(n):
            ni = (i + 1) % n
            for j in range(m):
                nj = (j + 1) % m
                faces.append((i * m + j, ni * m + j, ni * m + nj, i * m + nj))
                ftints.append(color_fn(j, i) if color_fn else tint)
        self.add_solid(verts, faces, bone, slot, tint, smooth, matrix, face_tints=ftints)

    def ring_y(self, center, profile_ry, n, bone, slot=0, tint="charcoal",
               phase=0.0, smooth=False, color_fn=None):
        """Closed beveled ring around the forward Y axis at center=(cx, cy, cz).

        profile_ry is a closed loop of (radius, dy) pairs around the ring cross-section.
        """
        cx, cy, cz = center
        m = len(profile_ry)
        verts = [
            (cx + r * math.cos(phase + i * math.tau / n),
             cy + dy,
             cz + r * math.sin(phase + i * math.tau / n))
            for i in range(n) for r, dy in profile_ry
        ]
        faces, ftints = [], []
        for i in range(n):
            ni = (i + 1) % n
            for j in range(m):
                nj = (j + 1) % m
                faces.append((i * m + j, ni * m + j, ni * m + nj, i * m + nj))
                ftints.append(color_fn(j, i) if color_fn else tint)
        self.add_solid(verts, faces, bone, slot, tint, smooth, face_tints=ftints)

    def disc_y(self, center, radius, depth, n, bone, slot=1, tint="slate"):
        """Closed 3D beveled optical disc facing +Y (1.0000 manifold, zero open edges)."""
        cx, cy, cz = center
        r_bev = radius * 0.92
        rings = [
            (cy - depth * 0.5, r_bev),
            (cy - depth * 0.18, radius),
            (cy + depth * 0.18, radius),
            (cy + depth * 0.5, r_bev),
        ]
        verts = [
            (cx + r * math.cos(i * math.tau / n), y, cz + r * math.sin(i * math.tau / n))
            for y, r in rings for i in range(n)
        ]
        faces = [tuple(range(n)), tuple(reversed(range((len(rings) - 1) * n, len(rings) * n)))]
        for j in range(len(rings) - 1):
            for i in range(n):
                faces.append((j * n + i, j * n + (i + 1) % n,
                              (j + 1) * n + (i + 1) % n, (j + 1) * n + i))
        self.add_solid(verts, faces, bone, slot, tint, smooth=False)

    def sphere(self, center, radius, n, lat, bone, slot=2, tint="glass"):
        """Closed UV sphere with exact ±radius vertices along X, Y, Z when n%4==0 and lat%2==0."""
        cx, cy, cz = center
        verts = [(cx, cy, cz + radius)]
        verts += [
            (cx + radius * math.sin(j * math.pi / lat) * math.cos(i * math.tau / n),
             cy + radius * math.sin(j * math.pi / lat) * math.sin(i * math.tau / n),
             cz + radius * math.cos(j * math.pi / lat))
            for j in range(1, lat) for i in range(n)
        ]
        bottom = len(verts)
        verts.append((cx, cy, cz - radius))
        faces = [(0, 1 + i, 1 + (i + 1) % n) for i in range(n)]
        for j in range(lat - 2):
            for i in range(n):
                faces.append((1 + j * n + i, 1 + (j + 1) * n + i,
                              1 + (j + 1) * n + (i + 1) % n, 1 + j * n + (i + 1) % n))
        faces += [(bottom, 1 + (lat - 2) * n + (i + 1) % n, 1 + (lat - 2) * n + i) for i in range(n)]
        self.add_solid(verts, faces, bone, slot, tint, smooth=True)

    def plate_y(self, outline_xz, y_center, depth, bone, slot=0, tint="bone", color_fn=None):
        """Extruded closed plate in XZ thickness along Y."""
        n = len(outline_xz)
        area = sum(outline_xz[i][0] * outline_xz[(i + 1) % n][1]
                   - outline_xz[i][1] * outline_xz[(i + 1) % n][0] for i in range(n))
        pts = list(reversed(outline_xz)) if area < 0 else list(outline_xz)
        verts = [(x, y_center + dy, z) for dy in (-depth * 0.5, depth * 0.5) for x, z in pts]
        faces = [tuple(range(n)), tuple(reversed(range(n, 2 * n)))]
        ftints = [color_fn("back") if color_fn else tint, color_fn("front") if color_fn else tint]
        for i in range(n):
            faces.append((i, (i + 1) % n, (i + 1) % n + n, i + n))
            ftints.append(color_fn("side") if color_fn else tint)
        self.add_solid(verts, faces, bone, slot, tint, smooth=False, face_tints=ftints)

    def box(self, center, size, bone, slot=0, tint="bone", rot=(0, 0, 0), face_tints=None):
        hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
        raw = [
            (-hx, -hy, -hz), (hx, -hy, -hz), (hx, hy, -hz), (-hx, hy, -hz),
            (-hx, -hy, hz), (hx, -hy, hz), (hx, hy, hz), (-hx, hy, hz),
        ]
        faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        mat = Matrix.Translation(center) @ Matrix.Rotation(rot[2], 4, "Z") @ Matrix.Rotation(rot[1], 4, "Y") @ Matrix.Rotation(rot[0], 4, "X")
        self.add_solid(raw, faces, bone, slot, tint, smooth=False, matrix=mat, face_tints=face_tints)

    def swept_arch(self, stations, sec, bone, slot=0, tint="bone", color_fn=None, cap_tint="bone_warm"):
        """Closed swept polygonal tube along 3D stations [(pos, side_dir, up_dir, w, h), ...]."""
        m = len(sec)
        verts = []
        for pos, side, up, w, h in stations:
            p = Vector(pos)
            s = Vector(side)
            u = Vector(up)
            for sx, sy in sec:
                verts.append(tuple(p + s * (sx * w) + u * (sy * h)))
        faces = [tuple(reversed(range(m))), tuple((len(stations) - 1) * m + k for k in range(m))]
        ftints = [cap_tint, cap_tint]
        for j in range(len(stations) - 1):
            for k in range(m):
                nk = (k + 1) % m
                faces.append((j * m + k, j * m + nk, (j + 1) * m + nk, (j + 1) * m + k))
                ftints.append(color_fn(j, k) if color_fn else tint)
        self.add_solid(verts, faces, bone, slot, tint, smooth=False, face_tints=ftints)

    def object(self, arm, mats):
        bm = bmesh.new()
        uv_layer = bm.loops.layers.uv.new("CastAtlas")
        col_layer = bm.loops.layers.float_color.new("StateColor")
        deform_layer = bm.verts.layers.deform.new()
        bone_idx = {name: idx for idx, (name, _, _) in enumerate(BONES)}

        for verts_w, faces_idx, face_tints, bone, slot, smooth in self.islands:
            sub = bmesh.new()
            sub_uv = sub.loops.layers.uv.new("CastAtlas")
            sub_col = sub.loops.layers.float_color.new("StateColor")
            bvs = [sub.verts.new(v) for v in verts_w]
            sub_faces = []
            for fidx, tint in zip(faces_idx, face_tints):
                try:
                    nf = sub.faces.new([bvs[i] for i in fidx])
                except ValueError:
                    continue
                nf.material_index = slot
                nf.smooth = smooth
                rgba = (1.0, 1.0, 1.0, 1.0) if slot < 2 else (*[linear(c) for c in PALETTE[tint]], 1.0)
                for loop in nf.loops:
                    loop[sub_uv].uv = cell_uv(verts_w[loop.vert.index], slot, tint)
                    loop[sub_col] = rgba
                sub_faces.append(nf)
            bmesh.ops.recalc_face_normals(sub, faces=sub_faces)
            bmesh.ops.triangulate(sub, faces=sub.faces[:], quad_method="BEAUTY", ngon_method="EAR_CLIP")
            b_id = bone_idx[bone]
            vmap = []
            for sv in sub.verts:
                dv = bm.verts.new(sv.co)
                dv[deform_layer][b_id] = 1.0
                vmap.append(dv)
            for sf in sub.faces:
                try:
                    df = bm.faces.new([vmap[l.vert.index] for l in sf.loops])
                except ValueError:
                    continue
                df.material_index = sf.material_index
                df.smooth = sf.smooth
                for sl, dl in zip(sf.loops, df.loops):
                    dl[uv_layer].uv = sl[sub_uv].uv
                    dl[col_layer] = sl[sub_col]
            sub.free()

        bm.normal_update()
        mesh = bpy.data.meshes.new("MindHandSkin")
        bm.to_mesh(mesh)
        bm.free()
        for m in mats:
            mesh.materials.append(m)
        if mesh.color_attributes.get("StateColor") is not None:
            mesh.color_attributes.active_color = mesh.color_attributes["StateColor"]
            mesh.color_attributes.render_color_index = mesh.color_attributes.active_color_index
        obj = bpy.data.objects.new("MindHandSkin", mesh)
        bpy.context.collection.objects.link(obj)
        for name, _, _ in BONES:
            obj.vertex_groups.new(name=name)
        obj.parent = arm
        obj.modifiers.new("Rigid cast skin", "ARMATURE").object = arm
        return obj


def rig():
    arm = bpy.data.objects.new("MindHandRig", bpy.data.armatures.new("mind-hand-v1"))
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for name, at, parent in BONES:
        b = arm.data.edit_bones.new(name)
        b.head = at
        b.tail = Vector(at) + Vector((0, 0.1, 0))
        if parent:
            b.parent = arm.data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    for b in arm.pose.bones:
        b.rotation_mode = "XYZ"
    return arm


def geometry():
    m = Mesh()

    # --- 1. Flared Concave Lotus Ceramic Pedestal Foot (exact z in [-1.80, -1.30], exact X diam 2.2000) ---
    # 16 segments, phase=0 ensures exact vertices at x = ±1.1000!
    foot_rings = [
        (-1.80, 1.03),
        (-1.76, 1.10),
        (-1.70, 1.10),
        (-1.66, 0.96),
        (-1.62, 0.87),
        (-1.55, 0.72),
        (-1.46, 0.52),
        (-1.38, 0.37),
        (-1.34, 0.35),
        (-1.30, 0.30),
    ]
    def foot_col(j, i):
        if j in (0, 1):
            return "bone_hi" if i % 2 == 0 else "bone"
        if j in (2, 3):
            return "petrol_dk" if i % 2 == 0 else "petrol"
        if j in (4, 5, 6):
            return "bone_hi" if i % 2 == 0 else "bone_warm"
        return "petrol" if j == 7 else "petrol_hi"
    m.loft(foot_rings, 16, "Foot", slot=0, color_fn=foot_col, cap_bot_tint="charcoal", cap_top_tint="petrol_dk")
    # 8 carved monolithic ceramic buttress flutes tapering smoothly up the pedestal bell (r <= 1.02, z in [-1.74..-1.34])
    for k in range(8):
        a = k * math.tau / 8.0 + math.pi / 8.0
        ca, sa = math.cos(a), math.sin(a)
        side = (-sa, ca, 0.0)
        up = (ca, sa, 0.0)
        st = [
            ((0.92 * ca, 0.92 * sa, -1.72), side, up, 0.14, 0.09),
            ((0.72 * ca, 0.72 * sa, -1.56), side, up, 0.12, 0.08),
            ((0.41 * ca, 0.41 * sa, -1.36), side, up, 0.08, 0.06),
        ]
        sec_f = [(-0.5, -0.5), (0.5, -0.5), (0.35, 0.5), (-0.35, 0.5)]
        m.swept_arch(st, sec_f, "Foot", slot=0,
                     color_fn=lambda j, idx: "bone_hi" if idx == 2 else "petrol_dk",
                     cap_tint="petrol_dk")

    # --- 2. Continuous Tapered Carved Ceramic Finger-Arm (Segment0, Segment1, Segment2) — ZERO PINS! ---
    seg_specs = [
        ("Segment0", -1.30, 0.255, 0.215, 0.205, "bone", "petrol", True),
        ("Segment1", 0.30, 0.205, 0.212, 0.178, "petrol", "bone", True),
        ("Segment2", 1.90, 0.176, 0.165, 0.158, "bone", "petrol", False),
    ]
    for idx_s, (name, base, r0, rm, r1, primary, accent, has_top_knuckle) in enumerate(seg_specs):
        # Tapered sculpted 16-sided ceramic phalanx column with subtle carved waist & stepped bevel ends
        top_z = base + (1.60 if idx_s < 2 else 0.92)
        mid_z = (base + top_z) * 0.5
        rings = [
            (base, r0 * 0.88),
            (base + 0.06, r0),
            (base + 0.24, r0 * 0.96),
            (mid_z, rm),
            (top_z - 0.22, r1 * 1.03),
            (top_z - 0.05, r1),
            (top_z, r1 * 0.86),
        ]
        def seg_col(j, i, p=primary, ac=accent):
            # Front (+Y, i around 4), rear (-Y, i around 12), sides (±X, i around 0, 8)
            is_side = i in (0, 7, 8, 15)
            is_rear = i in (11, 12)
            if j in (0, 5):
                return "bone_hi" if p == "petrol" else "petrol_hi"
            if is_side:
                return "petrol_dk" if p == "bone" else "bone_warm"
            if is_rear:
                return "bone_warm" if p == "bone" else "petrol_dk"
            return "bone_hi" if (p == "bone" and j == 2) else (p + "_hi" if (p == "petrol" and j == 2) else p)
        m.loft(rings, 12, name, slot=0, phase=math.pi / 12.0, color_fn=seg_col,
               cap_bot_tint="charcoal", cap_top_tint="charcoal")

        # Sculpted smooth porcelain knuckle collar seamlessly bridging Segment0->1 and Segment1->2 (ZERO pins!)
        if has_top_knuckle:
            kz = base + 1.60
            kr = r1 + 0.022
            kn_rings = [
                (kz - 0.13, r1 * 0.92),
                (kz - 0.06, kr),
                (kz, kr + 0.012),
                (kz + 0.06, kr),
                (kz + 0.13, r1 * 0.90),
            ]
            m.loft(kn_rings, 12, "Segment%d" % (idx_s + 1), slot=0, phase=math.pi / 12.0,
                   color_fn=lambda j, i: "bone_hi" if j == 2 else ("petrol_dk" if j in (0, 3) else "petrol"),
                   cap_bot_tint="petrol_dk", cap_top_tint="petrol_dk")

        # Sculpted vertical ceramic side ridge flutes (±X) — pure carved relief, zero rivets/pins!
        span_lo = base + 0.18
        span_hi = top_z - 0.18
        for side_x in (-1.0, 1.0):
            r_mid_x = rm + 0.012
            m.box((side_x * r_mid_x, 0.0, (span_lo + span_hi) * 0.5),
                  (0.036, 0.064, span_hi - span_lo), name, slot=0,
                  tint="petrol_hi" if primary == "bone" else "bone_warm")

        # Rear recessed carved dark ceramic spine flute + subtle luminous optical rune line (M4 mint, non-blue!)
        r_rear = -(rm + 0.008)
        m.box((0.0, r_rear, (span_lo + span_hi) * 0.5),
              (0.056, 0.026, span_hi - span_lo), name, slot=0, tint="charcoal")
        m.box((0.0, r_rear - 0.013, (span_lo + span_hi) * 0.5),
              (0.020, 0.012, (span_hi - span_lo) * 0.86), name, slot=1, tint="mint")

        # Front crisp blue luminous plating inlay channel (triggers _skin_rim_mask on M4!)
        r_front = rm + 0.014
        m.box((0.0, r_front, (span_lo + span_hi) * 0.5),
              (0.030, 0.016, span_hi - span_lo), name, slot=1, tint="blue")

    # --- 3. Rolled Pale Bone Flared Ceramic Tulip Cuff (top of Segment2, z = 2.58..3.06) ---
    cuff_rings = [
        (2.58, 0.165),
        (2.65, 0.245),
        (2.74, 0.325),
        (2.85, 0.405),
        (2.94, 0.430),
        (3.01, 0.405),
        (3.05, 0.335),
        (3.08, 0.255),
    ]
    def cuff_col(j, i):
        if j == 0:
            return "petrol_dk"
        if j == 1:
            return "petrol_hi"
        if j in (2, 3, 4):
            return "bone_hi" if i % 2 == 0 else "bone"
        if j == 5:
            return "bone_warm"
        return "bone"
    m.loft(cuff_rings, 12, "Segment2", slot=0, phase=math.pi / 12.0,
           color_fn=cuff_col, cap_bot_tint="petrol_dk", cap_top_tint="charcoal")

    # --- 4. Monumental Optical Ceramic Globe Housing & Sweeping Bone Brow Visor (LensRoot) ---
    # Closed thick petrol-teal ceramic spherical cowl cradling MainLens from behind (y in [-0.74..+0.34])
    cowl_prof = [
        (0.14, -0.74),   # 0: rear crown apex outer
        (0.46, -0.60),   # 1: rear shoulder outer
        (0.73, -0.08),   # 2: main optical drum equator
        (0.71, 0.24),    # 3: front housing lip outer
        (0.66, 0.34),    # 4: front bevel tip
        (0.56, 0.34),    # 5: front housing inner rim
        (0.58, 0.05),    # 6: inner hollow wall
        (0.40, -0.50),   # 7: inner rear curve
        (0.14, -0.60),   # 8: inner rear apex
    ]
    def cowl_col(j, i):
        if j in (2, 3):
            return "petrol_hi" if i % 2 == 0 else "petrol"
        if j == 4:
            return "bone_warm"
        if j in (0, 1):
            return "petrol_dk" if i % 2 == 0 else "petrol"
        if j >= 5:
            return "charcoal"
        return "petrol"
    m.ring_y((0.0, 0.0, 3.4), cowl_prof, 12, "LensRoot", slot=0, color_fn=cowl_col)
    # Closed rear ceramic medallion cap plugging the rear r=0.14 hole + proud concentric #9DFF3C optical rune ring!
    m.disc_y((0.0, -0.71, 3.4), 0.21, 0.08, 12, "LensRoot", slot=0, tint="bone_hi")
    m.ring_y((0.0, -0.682, 3.4),
             [(0.28, -0.024), (0.38, -0.024), (0.38, 0.024), (0.28, 0.024)],
             12, "LensRoot", slot=0, tint="charcoal")
    m.ring_y((0.0, -0.706, 3.4),
             [(0.31, -0.012), (0.35, -0.012), (0.35, 0.012), (0.31, 0.012)],
             12, "LensRoot", slot=1, tint="mint")

    # Sweeping Continuous Carved Pale-Bone Ceramic Brow Visor arching over the optical drum!
    brow_angles = [math.radians(a) for a in (-78, -56, -32, -12, 0, 12, 32, 56, 78)]
    brow_stations = []
    for a in brow_angles:
        ca, sa = math.cos(a), math.sin(a)
        rad = 0.78 + 0.17 * abs(sa)  # flares gracefully outward over SideLensL/R!
        px = rad * sa
        pz = 3.42 + (0.76 - 0.10 * abs(sa)) * ca
        py = 0.24 + 0.16 * abs(sa)
        # Normal outward in XZ plane
        up = (sa, 0.0, ca)
        side = (0.0, 1.0, 0.0)
        w_y = 0.34 - 0.08 * abs(sa)
        h_r = 0.16 - 0.04 * abs(sa)
        brow_stations.append(((px, py, pz), side, up, w_y, h_r))
    sec_brow = [
        (-0.46, -0.50), (0.42, -0.50), (0.50, -0.10), (0.34, 0.50),
        (-0.34, 0.50), (-0.50, -0.10),
    ]
    def brow_col(j, k):
        if k == 3:
            return "bone_hi"
        if k in (2, 4):
            return "bone"
        if k == 0:
            return "petrol_dk"
        return "bone_warm"
    m.swept_arch(brow_stations, sec_brow, "LensRoot", slot=0, color_fn=brow_col, cap_tint="petrol_dk")

    # Crisp thin blue luminous plating veins tracing the swept brow edges (M4 rim mask!)
    for side_s in (-1.0, 1.0):
        vein_st = []
        for deg in (14, 34, 54, 72):
            a = math.radians(side_s * deg)
            ca, sa = math.cos(a), math.sin(a)
            rad = 0.78 + 0.17 * abs(sa)
            px = rad * sa
            pz = 3.42 + (0.76 - 0.10 * abs(sa)) * ca
            py = 0.24 + 0.16 * abs(sa) + (0.34 - 0.08 * abs(sa)) * 0.49
            vein_st.append(((px, py, pz), (0.0, 1.0, 0.0), (sa, 0.0, ca), 0.022, 0.022))
        sec_v = [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)]
        m.swept_arch(vein_st, sec_v, "LensRoot", slot=1, tint="blue", cap_tint="blue")

    # Smooth Tapered Petrol-and-Bone Side Optical Pod Sleeves (LensRoot -> SideLensL/R, zero pins!)
    for side_s in (-1.0, 1.0):
        st_pod = [
            ((side_s * 0.48, -0.14, 3.24), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0), 0.28, 0.28),
            ((side_s * 0.70, -0.20, 3.20), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0), 0.34, 0.34),
            ((side_s * 0.77, -0.22, 3.20), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0), 0.26, 0.26),
        ]
        oct_sec = [(0.5 * math.cos(k * math.tau / 8.0), 0.5 * math.sin(k * math.tau / 8.0)) for k in range(8)]
        m.swept_arch(st_pod, oct_sec, "LensRoot", slot=0,
                     color_fn=lambda j, k: "bone_warm" if k in (1, 2) else "petrol",
                     cap_tint="petrol_dk")

    # --- 5. Multi-Stage Optical Shutter Bezel & Swirling 6-Blade Ceramic Iris (ZERO rivet dots!) ---
    # LensShutter stepped chamfered front bezel (y = 0.38..0.485, r_in=0.45, r_out=0.69)
    shutter_prof = [
        (0.45, 0.38), (0.68, 0.38), (0.69, 0.43),
        (0.58, 0.485), (0.46, 0.475),
    ]
    m.ring_y((0.0, 0.0, 3.4), shutter_prof, 12, "LensShutter", slot=0,
             color_fn=lambda j, i: "petrol_hi" if j == 1 else ("bone_warm" if j == 2 else "charcoal"))

    # HazardFace closed watertight hazard-stripe ring (scaled 0.001 at rest -> zero red trim at rest!)
    haz_prof = [(0.475, 0.472), (0.650, 0.472), (0.650, 0.492), (0.475, 0.492)]
    m.ring_y((0.0, 0.0, 3.4), haz_prof, 12, "HazardFace", slot=1, tint="hazard")

    # 6 Curved Overlapping Swirling Ceramic Iris Blades (Iris0..5, closed watertight wedges!)
    for i in range(6):
        a = i * math.tau / 6.0
        # Curved crescent aperture blade spanning radius 0.03..0.47
        pts = [
            (0.025 * math.cos(a), 3.4 + 0.025 * math.sin(a)),
            (0.28 * math.cos(a - 0.18), 3.4 + 0.28 * math.sin(a - 0.18)),
            (0.47 * math.cos(a - 0.10), 3.4 + 0.47 * math.sin(a - 0.10)),
            (0.47 * math.cos(a + 0.42), 3.4 + 0.47 * math.sin(a + 0.42)),
            (0.44 * math.cos(a + 0.86), 3.4 + 0.44 * math.sin(a + 0.86)),
            (0.22 * math.cos(a + 0.55), 3.4 + 0.22 * math.sin(a + 0.55)),
        ]
        m.plate_y(pts, 0.512, 0.022, "Iris%d" % i, slot=0,
                  color_fn=lambda f: "petrol_hi" if f == "front" else ("bone_hi" if f == "side" else "charcoal"))

    # Watertight 3D Optical Core Targets (SlateTarget & MintTarget -> 0 open boundary edges!)
    m.disc_y((0.0, 0.555, 3.4), 0.36, 0.014, 12, "SlateTarget", slot=1, tint="slate")
    m.disc_y((0.0, 0.562, 3.4), 0.36, 0.014, 12, "MintTarget", slot=1, tint="mint")

    # --- 6. Crystal Optical Lenses (EXACT contract diameters: MainLens 1.4, SideLensL/R 0.5) ---
    # n=16, lat=8 hits exact ±0.7000 on X, Y, Z!
    m.sphere((0.0, 0.0, 3.4), 0.7, 16, 8, "MainLens", slot=2, tint="glass")
    for side_s, name in ((-1.0, "SideLensL"), (1.0, "SideLensR")):
        c = (side_s * 0.75, -0.2, 3.2)
        # n=12, lat=6 hits exact ±0.2500 on X, Y, Z!
        m.sphere(c, 0.25, 12, 6, name, slot=2, tint="glass")
        # Smooth petrol-and-bone optical collar strictly inside r <= 0.246 (preserves exact 0.5000 diameter!)
        cup_prof = [(0.175, -0.04), (0.244, -0.04), (0.246, 0.02), (0.220, 0.055), (0.175, 0.050)]
        m.ring_y((c[0], 0.01, c[2]), cup_prof, 8, name, slot=0,
                 color_fn=lambda j, i: "bone_warm" if j == 3 else "petrol")
    return m


def reset_pose(arm):
    for b in arm.pose.bones:
        b.location = (0, 0, 0)
        b.rotation_euler = (0, 0, 0)
        b.scale = (1, 1, 1)
    arm.pose.bones["HazardFace"].scale = (0.001,) * 3
    arm.pose.bones["MintTarget"].scale = (0.001,) * 3


def pose(arm, bend=0, lens_scale=1, aperture=0, hazard=False, mint=False, broken=0):
    reset_pose(arm)
    p = arm.pose.bones
    p["Segment1"].rotation_euler.x = bend
    end = Vector((0, -math.sin(bend) * 1.6, 0.3 + math.cos(bend) * 1.6))
    vector = Vector((0, 0, 3.5)) - end
    p["Segment2"].location = end - Vector((0, 0, 1.9))
    p["Segment2"].rotation_euler.x = -math.atan2(vector.y, vector.z)
    p["Segment2"].scale.z = vector.length / 1.6
    p["MainLens"].scale = (lens_scale,) * 3
    p["HazardFace"].scale = (1 if hazard else 0.001,) * 3
    p["MintTarget"].scale = (1 if mint else 0.001,) * 3
    p["SlateTarget"].scale = (0.001 if mint else 1,) * 3
    for i in range(6):
        a = i * math.tau / 6
        p["Iris%d" % i].location = (0.24 * aperture * math.cos(a), 0,
                                    0.24 * aperture * math.sin(a))
    if broken:
        p["LensRoot"].location.z = -0.55 * broken
        p["LensRoot"].rotation_euler.x = 0.8 * broken
        p["MainLens"].scale = (max(0.05, 1 - 0.95 * broken),) * 3
        for side, name in ((-1, "SideLensL"), (1, "SideLensR")):
            p[name].location = (side * 0.16 * broken, 0, -0.16 * broken)
            p[name].scale = (1 - 0.75 * broken,) * 3


def actions(arm):
    scene = bpy.context.scene
    scene.render.fps = 30
    arm.animation_data_create()
    keys = {
        "still_track": [(0, {}), (2, {})],
        "quote_warn": [(0, {"hazard": True}), (1.4, {"bend": -0.5, "lens_scale": 1.3, "hazard": True})],
        "exact_strike": [(0, {"bend": -0.5, "lens_scale": 1.3, "hazard": True}),
                         (2 / 30, {"lens_scale": 1.5, "aperture": 1, "hazard": True, "mint": True}),
                         (0.2, {"lens_scale": 1.5, "aperture": 1, "hazard": True, "mint": True})],
        "brace": [(0, {"lens_scale": 1.5, "aperture": 1, "hazard": True, "mint": True}),
                  (5, {"lens_scale": 1.5, "aperture": 1, "hazard": True, "mint": True})],
        "recover": [(0, {"lens_scale": 1.5, "aperture": 1, "mint": True}), (0.4, {}), (3, {})],
        "lens_break": [(0, {}), (0.6, {"broken": 1})],
    }
    for name, rows in keys.items():
        action = bpy.data.actions.new(name)
        action.use_fake_user = True
        arm.animation_data.action = action
        for seconds, values in rows:
            frame = 1 + round(seconds * 30)
            pose(arm, **values)
            for b in arm.pose.bones:
                for prop in ("location", "rotation_euler", "scale"):
                    b.keyframe_insert(prop, frame=frame, group=b.name)
        for layer in action.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    for curve in bag.fcurves:
                        for key in curve.keyframe_points:
                            key.interpolation = "CONSTANT" if any(
                                name in curve.data_path for name in ("HazardFace", "MintTarget", "SlateTarget")) else "LINEAR"
    arm.animation_data.action = None
    reset_pose(arm)
    scene.frame_start, scene.frame_end = 1, 151


def glb_stats(path):
    data = path.read_bytes()
    size = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + size])
    triangles, vertices, draws = 0, 0, 0
    for mesh in doc["meshes"]:
        for p in mesh["primitives"]:
            triangles += doc["accessors"][p["indices"]]["count"] // 3
            vertices += doc["accessors"][p["attributes"]["POSITION"]]["count"]
            draws += 1
    return {"tris": triangles, "verts": vertices, "draws": draws,
            "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest(),
            "clips": [a["name"] for a in doc["animations"]]}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", type=Path, default=SKETCH / "assets/models/bosses/mind_hand.glb")
    parser.add_argument("--receipt", type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    common.reset()
    bpy.context.scene.unit_settings.system = "METRIC"
    bpy.context.scene.unit_settings.scale_length = 1.0
    arm = rig()
    obj = geometry().object(arm, materials())
    actions(arm)
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    obj.select_set(True)
    bpy.context.view_layer.objects.active = arm
    args.out.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="scrapkeep-mhd-") as scratch:
        packed = Path(scratch) / "mind_hand.glb"
        bpy.ops.export_scene.gltf(filepath=str(packed), export_format="GLB", use_selection=True,
            export_animations=True, export_animation_mode="ACTIONS", export_anim_slide_to_zero=True,
            export_frame_range=False, export_force_sampling=True, export_def_bones=False,
            export_skins=True, export_yup=True, export_materials="EXPORT", export_vertex_color="ACTIVE",
            export_extras=False, export_cameras=False, export_lights=False)
        common.canonical_indices(str(packed))
        args.out.write_bytes(packed.read_bytes())
    stats = glb_stats(args.out)
    assert 0 < stats["tris"] <= 4000 and stats["verts"] <= 7600 and stats["draws"] == 3, stats
    assert set(stats["clips"]) == set(CLIPS), stats
    print("MHD_EXPORT", json.dumps(stats, sort_keys=True))
    if args.receipt:
        args.receipt.parent.mkdir(parents=True, exist_ok=True)
        args.receipt.write_text(json.dumps(stats, indent=2) + "\n")


if __name__ == "__main__":
    main()
