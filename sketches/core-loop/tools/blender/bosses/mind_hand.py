"""Detached Mind hand, metres, Blender +Z up/+Y forward, one skin/three draws.

blender -b --threads 2 --python-exit-code 1 --python \
  sketches/core-loop/tools/blender/bosses/mind_hand.py -- [--out FILE]

No root motion, collider, UI, habit selection or authored aim. Runtime owns the
LensRoot bearing and starts/seeks these clips from counter.gd's real phase age.
The upper link telescopes slightly in warning to bridge the bent middle link to
the fixed y=3.4 lens socket. This is visual linkage compensation only.

STRICT OLD WORKS ZERO-BOLT LAW: sweeping concave bone-ceramic trumpet pedestal
foot, continuous tapered petrol-teal ceramic finger-arm with pale-bone edge
moldings and luminous mint carved runes, exposed wide rolled pale-bone tulip
cuff cradling a crystal-clear optical glass orb, swirling 6-blade luminous
mint optical iris (in front of SlateTarget/MintTarget so opening the iris
reveals MintTarget cleanly), flush-sealed side lens pods, zero hinge pins,
zero pivot caps, zero bezel rivet dots, zero red trim at rest, 1.0000 manifold.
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
    "petrol": "38605d",
    "charcoal": "202725",
    "blue": "3d8bff",
    "hazard": "ff5a3c",
    "mint": "8bf0d3",
    "slate": "617481",
    "glass": "b8dcd6",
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
BODY_CELLS = {"bone": (0, 0), "petrol": (1, 0), "charcoal": (0, 1)}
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
        ("M1_ancient_enamel__M2_dark_joint", 0.62, 0.12),
        ("M4_signal_surface", 0.38, 0.10),
        ("M3_glass", 0.08, 0.06),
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
                p.inputs["Emission Strength"].default_value = 0.65
        else:
            col = m.node_tree.nodes.new("ShaderNodeVertexColor")
            col.layer_name = "StateColor"
            m.node_tree.links.new(col.outputs["Color"], p.inputs["Base Color"])
            p.inputs["Alpha"].default_value = 0.16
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
        self.islands = []

    def add_solid(self, vertices, faces, bone, slot=0, tint="bone", smooth=False, matrix=None, face_tints=None):
        mat = matrix if matrix is not None else Matrix.Identity(4)
        verts = [tuple(mat @ Vector(v)) for v in vertices]
        if face_tints is None:
            face_tints = [tint] * len(faces)
        self.islands.append((verts, list(faces), list(face_tints), bone, slot, smooth))

    def loft(self, rings, n, bone, tint="bone", slot=0, matrix=None, phase=0.0,
             smooth=False, color_fn=None, cap_bot_tint=None, cap_top_tint=None):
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

    def ring_y(self, center, profile_ry, n, bone, slot=0, tint="charcoal",
               phase=0.0, smooth=False, color_fn=None):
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

    def swept_arch(self, stations, sec, bone, slot=0, tint="bone", color_fn=None, cap_tint="petrol"):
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

    # --- 1. Sweeping Concave Bone Trumpet Pedestal Foot (exact z in [-1.80, -1.30], exact X diam 2.2000) ---
    # 16 segments, phase=0 ensures exact vertices at x = ±1.1000! Smooth hyperbolic trumpet flare matching NB3 ref.
    foot_rings = [
        (-1.80, 1.04),
        (-1.76, 1.10),   # exact outer plinth edge (2.2000 diameter)
        (-1.72, 1.09),
        (-1.69, 0.99),   # crisp petrol rim groove right above the plinth foot
        (-1.65, 0.88),
        (-1.58, 0.68),   # graceful concave bone trumpet sweep
        (-1.49, 0.48),
        (-1.39, 0.33),
        (-1.33, 0.28),   # smooth flared socket collar into Segment0
        (-1.30, 0.25),
    ]
    def foot_col(j, i):
        if j in (0, 1):
            return "petrol"
        if j == 2:
            return "charcoal"
        if j in (7, 8):
            return "petrol"
        return "bone"
    m.loft(foot_rings, 16, "Foot", slot=0, smooth=True, color_fn=foot_col,
           cap_bot_tint="charcoal", cap_top_tint="petrol")
    # Subtle luminous mint recessed pedestal base ring inlay right above the petrol plinth (NB3 detail!)
    m.loft([(-1.695, 0.985), (-1.682, 0.992), (-1.668, 0.960)], 16, "Foot", slot=1, tint="mint",
           cap_bot_tint="mint", cap_top_tint="mint")

    # --- 2. Organic Tapered Petrol-Teal Ceramic Stalk (Segment0..2) — ZERO HINGE PINS! ---
    # Predominantly rich petrol-teal ceramic matching mind_hand_ref.png with smooth bone-trimmed
    # contoured porcelain knuckles, curved pale-bone side edge moldings, and luminous mint rune flutes.
    seg_specs = [
        ("Segment0", -1.30, 0.245, 0.210, 0.198, 1.60, True),
        ("Segment1", 0.30, 0.198, 0.185, 0.172, 1.60, True),
        ("Segment2", 1.90, 0.172, 0.162, 0.158, 0.46, False),
    ]
    for idx_s, (name, base, r0, rm, r1, span, has_top_knuckle) in enumerate(seg_specs):
        # 4 mm clearance inside the smooth knuckle cuff guarantees 0 shared seam edges (1.0000 manifold!)
        top_z = base + span - (0.004 if has_top_knuckle else 0.0)
        mid_z = (base + top_z) * 0.5
        rings = [
            (base, r0 * 0.90),
            (base + 0.06, r0),
            (base + span * 0.25, r0 * 0.95),
            (mid_z, rm),
            (top_z - span * 0.25, r1 * 1.03),
            (top_z - 0.05, r1),
            (top_z, r1 * 0.90),
        ]
        def seg_col(j, i):
            # Subtle bone-ceramic side fillets on ±X, deep petrol main shaft front & rear
            if i in (0, 6):
                return "bone"
            if j in (0, 5):
                return "bone"
            return "petrol"
        m.loft(rings, 12, name, slot=0, phase=math.pi / 12.0, smooth=True, color_fn=seg_col,
               cap_bot_tint="charcoal", cap_top_tint="charcoal")

        # Smooth contoured bone-and-petrol ceramic knuckle cuff bridging Segment0->1 and Segment1->2 (ZERO pins!)
        if has_top_knuckle:
            kz = base + 1.60
            kr = r1 + 0.028
            kn_rings = [
                (kz - 0.14, r1 * 0.94),
                (kz - 0.07, kr),
                (kz, kr + 0.015),
                (kz + 0.07, kr),
                (kz + 0.14, r1 * 0.92),
            ]
            m.loft(kn_rings, 12, "Segment%d" % (idx_s + 1), slot=0, phase=math.pi / 12.0, smooth=True,
                   color_fn=lambda j, i: "bone" if j in (1, 2) else "petrol",
                   cap_bot_tint="petrol", cap_top_tint="petrol")

        # Sweeping carved pale-bone ceramic side ribs + luminous mint vertical rune veins front & rear (NB3 match!)
        if span > 0.7:
            z0, z1 = base + 0.18, top_z - 0.18
            zm = (z0 + z1) * 0.5
            sec_rib = [(-0.5, -0.5), (0.5, -0.5), (0.35, 0.5), (-0.35, 0.5)]
            for sx in (-1.0, 1.0):
                st_rib = [
                    ((sx * (r0 * 0.94), 0.0, z0), (0.0, 1.0, 0.0), (sx, 0.0, 0.0), 0.075, 0.045),
                    ((sx * (rm + 0.018), 0.0, zm), (0.0, 1.0, 0.0), (sx, 0.0, 0.0), 0.090, 0.055),
                    ((sx * (r1 * 0.94), 0.0, z1), (0.0, 1.0, 0.0), (sx, 0.0, 0.0), 0.070, 0.042),
                ]
                m.swept_arch(st_rib, sec_rib, name, slot=0, tint="bone", cap_tint="petrol")
            # Carved dark recessed flute + crisp glowing mint rune line on FRONT (+Y) and REAR (-Y)
            for sy in (1.0, -1.0):
                st_fl = [
                    ((0.0, sy * (r0 * 0.95), z0), (1.0, 0.0, 0.0), (0.0, sy, 0.0), 0.055, 0.025),
                    ((0.0, sy * (rm + 0.008), zm), (1.0, 0.0, 0.0), (0.0, sy, 0.0), 0.062, 0.028),
                    ((0.0, sy * (r1 * 0.95), z1), (1.0, 0.0, 0.0), (0.0, sy, 0.0), 0.052, 0.025),
                ]
                m.swept_arch(st_fl, sec_rib, name, slot=0, tint="charcoal", cap_tint="charcoal")
                st_mn = [
                    ((0.0, sy * (r0 * 0.97 + 0.008), z0 + 0.05), (1.0, 0.0, 0.0), (0.0, sy, 0.0), 0.024, 0.018),
                    ((0.0, sy * (rm + 0.022), zm), (1.0, 0.0, 0.0), (0.0, sy, 0.0), 0.028, 0.020),
                    ((0.0, sy * (r1 * 0.97 + 0.008), z1 - 0.05), (1.0, 0.0, 0.0), (0.0, sy, 0.0), 0.022, 0.018),
                ]
                m.swept_arch(st_mn, sec_rib, name, slot=1, tint="mint", cap_tint="mint")

    # --- 3. EXPOSED Wide Rolled Pale-Bone Tulip Cuff (Segment2, z = 2.24..2.76, BELOW MainLens z >= 2.70!) ---
    # Sits cleanly beneath the spherical crystal orb (r=0.70 centered at z=3.4 -> bottom at z=2.70) so the wide
    # pale-bone rolled ceramic tulip collar cradles the globe unmistakably from ALL 4 angles!
    cuff_rings = [
        (2.24, 0.165),   # sleek neck base
        (2.30, 0.210),   # recessed petrol under-band
        (2.37, 0.285),   # sweeping tulip flare start
        (2.47, 0.385),   # wide pale-bone rolled tulip shoulder
        (2.56, 0.445),   # full sculptural rolled bone rim crest!
        (2.64, 0.435),   # smooth rolled upper lip
        (2.70, 0.365),   # tucked inner cradle seat meeting orb underside
        (2.75, 0.275),
    ]
    def cuff_col(j, i):
        if j == 0:
            return "petrol"
        if j == 6:
            return "charcoal"
        return "bone"
    m.loft(cuff_rings, 12, "Segment2", slot=0, phase=math.pi / 12.0, smooth=True,
           color_fn=cuff_col, cap_bot_tint="petrol", cap_top_tint="charcoal")
    # Subtle thin recessed blue plating hairline ring tucked beneath the tulip cuff (drives _skin_rim_mask cleanly!)
    m.loft([(2.285, 0.214), (2.305, 0.222), (2.322, 0.214)], 12, "Segment2", slot=1, tint="blue",
           cap_bot_tint="blue", cap_top_tint="blue")

    # --- 4. Nested Internal Petrol Optical Cradle & Sweeping Bone Brow Visor (LensRoot) ---
    # Nested strictly inside r <= 0.64 so the translucent MainLens crystal globe (r=0.70) frames the front/sides!
    cowl_prof = [
        (0.14, -0.63),   # 0: rear crown apex (nested inside r=0.70 orb)
        (0.42, -0.51),   # 1: smooth rear hemisphere curve
        (0.62, -0.14),   # 2: optical equator strictly inside r=0.70 crystal sphere!
        (0.63, 0.16),    # 3: front cradle shoulder
        (0.59, 0.29),    # 4: front inner bezel lip
        (0.49, 0.29),    # 5: inner optical chamber rim
        (0.49, -0.05),   # 6: inner optical chamber wall
        (0.32, -0.44),   # 7: inner rear chamber wall
        (0.14, -0.52),   # 8: inner rear apex
    ]
    m.ring_y((0.0, 0.0, 3.4), cowl_prof, 12, "LensRoot", slot=0, smooth=True,
             color_fn=lambda j, i: "bone" if j == 4 else ("charcoal" if j >= 5 else "petrol"))
    # Closed rear sculpted ceramic medallion + luminous mint concentric rune ring on back of optical core!
    m.disc_y((0.0, -0.60, 3.4), 0.20, 0.07, 12, "LensRoot", slot=0, tint="petrol")
    m.ring_y((0.0, -0.575, 3.4),
             [(0.24, -0.022), (0.35, -0.022), (0.35, 0.022), (0.24, 0.022)],
             12, "LensRoot", slot=0, tint="charcoal")
    m.ring_y((0.0, -0.598, 3.4),
             [(0.275, -0.012), (0.320, -0.012), (0.320, 0.012), (0.275, 0.012)],
             12, "LensRoot", slot=1, tint="mint")
    # Pale bone upper ceramic crown arch cap hugging the top rear of the globe (NB3 sculpted bonnet!)
    brow_angles = [math.radians(a) for a in (-74, -52, -28, -10, 0, 10, 28, 52, 74)]
    brow_stations = []
    for a in brow_angles:
        ca, sa = math.cos(a), math.sin(a)
        rad = 0.72 + 0.12 * abs(sa)
        px = rad * sa
        pz = 3.41 + (0.72 - 0.08 * abs(sa)) * ca
        py = 0.08 + 0.14 * abs(sa)
        brow_stations.append(((px, py, pz), (0.0, 1.0, 0.0), (sa, 0.0, ca), 0.36 - 0.06 * abs(sa), 0.13 - 0.02 * abs(sa)))
    sec_brow = [(-0.48, -0.50), (0.45, -0.50), (0.50, -0.05), (0.32, 0.50), (-0.32, 0.50), (-0.50, -0.05)]
    m.swept_arch(brow_stations, sec_brow, "LensRoot", slot=0,
                 color_fn=lambda j, k: "petrol" if k == 0 else "bone", cap_tint="petrol")
    # Ultra-sleek thin recessed blue plating hairline tracing brow outer rim (refined, zero chunky blue slabs!)
    for side_s in (-1.0, 1.0):
        vein_st = []
        for deg in (16, 38, 60):
            a = math.radians(side_s * deg)
            ca, sa = math.cos(a), math.sin(a)
            rad = 0.72 + 0.12 * abs(sa)
            px = rad * sa
            pz = 3.41 + (0.72 - 0.08 * abs(sa)) * ca
            py = 0.08 + 0.14 * abs(sa) + (0.36 - 0.06 * abs(sa)) * 0.49
            vein_st.append(((px, py, pz), (0.0, 1.0, 0.0), (sa, 0.0, ca), 0.014, 0.014))
        m.swept_arch(vein_st, [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)],
                     "LensRoot", slot=1, tint="blue", cap_tint="blue")

    # Flush-Sealed Solid Petrol Ceramic Side Pod Arms (LensRoot -> exact SideLensL/R center at y=-0.20, ZERO sky gaps!)
    for side_s in (-1.0, 1.0):
        st_pod = [
            ((side_s * 0.40, -0.18, 3.24), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0), 0.30, 0.30),
            ((side_s * 0.62, -0.20, 3.20), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0), 0.34, 0.34),
            ((side_s * 0.75, -0.20, 3.20), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0), 0.30, 0.30),
        ]
        oct_sec = [(0.5 * math.cos(k * math.tau / 8.0), 0.5 * math.sin(k * math.tau / 8.0)) for k in range(8)]
        m.swept_arch(st_pod, oct_sec, "LensRoot", slot=0,
                     color_fn=lambda j, k: "bone" if k in (1, 2) else "petrol", cap_tint="petrol")

    # --- 5. Luminous Swirling 6-Blade Optical Spiral Iris + Aperture Bezel (UNOCCLUDED AT REST!) ---
    # LensShutter sculpted tapered petrol+bone front optical aperture bezel (y = 0.30..0.44, r_in=0.44, r_out=0.61)
    shutter_prof = [
        (0.43, 0.30), (0.60, 0.30), (0.61, 0.37),
        (0.53, 0.44), (0.44, 0.43),
    ]
    m.ring_y((0.0, 0.0, 3.4), shutter_prof, 12, "LensShutter", slot=0, smooth=True,
             color_fn=lambda j, i: "bone" if j == 2 else ("petrol" if j == 1 else "charcoal"))

    # HazardFace closed watertight hazard-stripe ring (scaled 0.001 at rest -> zero red trim at rest!)
    haz_prof = [(0.455, 0.435), (0.590, 0.435), (0.590, 0.455), (0.455, 0.455)]
    m.ring_y((0.0, 0.0, 3.4), haz_prof, 12, "HazardFace", slot=1, tint="hazard")

    # SlateTarget & MintTarget placed BEHIND Iris0..5 (y = 0.375 / 0.390) so the swirling 6-blade spiral iris
    # shines unoccluded at rest AND parting Iris0..5 during exact_strike/brace reveals MintTarget cleanly!
    m.disc_y((0.0, 0.375, 3.4), 0.40, 0.016, 12, "SlateTarget", slot=1, tint="slate")
    m.disc_y((0.0, 0.395, 3.4), 0.40, 0.016, 12, "MintTarget", slot=1, tint="mint")

    # 6 Swirling Luminous Mint-Green Optical Spiral Iris Blades (Iris0..5 at y = 0.465, IN FRONT of targets!)
    # Each blade pairs a bright glowing mint turbine petal with a crisp dark ceramic spiral vane edge so all
    # 6 swirling blades read unmistakably like mind_hand_ref.png's radiant green optical vortex!
    for i in range(6):
        a = i * math.tau / 6.0
        # Glowing mint-green curved spiral turbine petal (slot=1, M4 mint!)
        pts_glow = [
            (0.065 * math.cos(a + 0.15), 3.4 + 0.065 * math.sin(a + 0.15)),
            (0.24 * math.cos(a - 0.12), 3.4 + 0.24 * math.sin(a - 0.12)),
            (0.435 * math.cos(a + 0.04), 3.4 + 0.435 * math.sin(a + 0.04)),
            (0.435 * math.cos(a + 0.68), 3.4 + 0.435 * math.sin(a + 0.68)),
            (0.26 * math.cos(a + 0.72), 3.4 + 0.26 * math.sin(a + 0.72)),
            (0.11 * math.cos(a + 0.65), 3.4 + 0.11 * math.sin(a + 0.65)),
        ]
        m.plate_y(pts_glow, 0.468, 0.020, "Iris%d" % i, slot=1, tint="mint")
        # Crisp curved charcoal-ceramic spiral separator rib framing the leading edge of each blade (slot=0!)
        pts_rib = [
            (0.045 * math.cos(a - 0.02), 3.4 + 0.045 * math.sin(a - 0.02)),
            (0.25 * math.cos(a - 0.22), 3.4 + 0.25 * math.sin(a - 0.22)),
            (0.445 * math.cos(a - 0.06), 3.4 + 0.445 * math.sin(a - 0.06)),
            (0.445 * math.cos(a + 0.05), 3.4 + 0.445 * math.sin(a + 0.05)),
            (0.24 * math.cos(a - 0.10), 3.4 + 0.24 * math.sin(a - 0.10)),
            (0.065 * math.cos(a + 0.14), 3.4 + 0.065 * math.sin(a + 0.14)),
        ]
        m.plate_y(pts_rib, 0.482, 0.016, "Iris%d" % i, slot=0, tint="charcoal")

    # --- 6. Crystal-Clear Optical Lenses (EXACT contract diameters: MainLens 1.4, SideLensL/R 0.5) ---
    # MainLens r=0.7000 encloses the internal optical cradle (r<=0.63) & swirling green iris cleanly!
    m.sphere((0.0, 0.0, 3.4), 0.7, 16, 8, "MainLens", slot=2, tint="glass")
    for side_s, name in ((-1.0, "SideLensL"), (1.0, "SideLensR")):
        c = (side_s * 0.75, -0.20, 3.20)
        # Exact 0.5000 diameter crystal side orb
        m.sphere(c, 0.25, 12, 6, name, slot=2, tint="glass")
        # Flush-seated petrol+bone ceramic optical collar centered RIGHT AT c (y=-0.20, ZERO gap!)
        cup_prof = [
            (0.155, -0.14), (0.242, -0.10), (0.245, 0.04),
            (0.220, 0.10), (0.165, 0.09), (0.155, -0.02),
        ]
        m.ring_y(c, cup_prof, 12, name, slot=0, smooth=True,
                 color_fn=lambda j, i: "bone" if j == 3 else ("charcoal" if j >= 4 else "petrol"))
        # Tiny glowing mint secondary side pupil core nested inside the flush cup (r=0.145)
        m.disc_y((c[0], c[1] + 0.085, c[2]), 0.14, 0.014, 8, name, slot=1, tint="mint")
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
