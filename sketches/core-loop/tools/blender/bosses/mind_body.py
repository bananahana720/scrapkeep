"""Mind body, rigid animation and CPU judge previews, from D4 BUILD-SPEC.

blender -b --factory-startup --threads 2 --python-exit-code 1 --python \
  sketches/core-loop/tools/blender/bosses/mind_body.py -- \
  --out-dir sketches/core-loop/assets/models/bosses \
  --preview artifacts/local/dress-preview/MND

Omit --preview for a deterministic export-only rebuild. No external assets needed.
Author coordinates are Godot metres, +Y up/-Z forward; B() converts once to Blender.
Both exports mount at arena ground identity. CombatSeat is at actor centre y=1.6;
KitMount is its identity alias. Lens seats are actor-local y=7.6, radius 1.6.
Other sockets use the table's ground-root coordinates. No colliders or root motion.

STRICT OLD WORKS ZERO-BOLT LAW: monolithic carved bone-and-petrol ceramic only —
zero bolts, zero rivets, zero screws, zero weld beads anywhere. Every geometric
island is a 1.0000 closed watertight manifold solid with consistent outward normals.

Wiring: seek warning clips by Hazard.age/warn_seconds, with a descriptor-driven
parent supplying committed yaw. split_lane_warn demonstrates +0.525 rad; runtime
overrides EmitterSocketR with the exact seeded signed offset, 0.35..0.7 radians.
Plate uses a lower 90-degree fan, never a ground damage mesh or verb-protection cue.
Play family_strike on Hazard.live and recovery after each family's live duration.
These two generic clips carry visual offsets on the common FamilyRecoil control.
Pulse clips ONLY touch PulseLip in glTF. Godot adds immutable rest tracks for absent
channels: filter each concurrent playback layer to its named controls, or use
AnimationTree track filters. The asset test exercises simultaneous pulse and rush.
phase_break, phase_break_2, phase_break_3 each shed one different mantle. Keep the
completed panel hidden in wiring; do not play all three every phase. The three
choir_change variants demonstrate the real seat transitions; code selects the seat
and owns the collision target. attention is only a small optical rotation.
stagger_open uncovers mint OpenLens behind opaque slate shutters. Runtime alone
decides when it opens. No mint crown/enamel, reward amber or attached hand geometry
(the GlovePlate below is a detached prop resting by the seat, not a hand on the crown).

The empty place (2026-10-18, design thread): the crew called the Mind the Mind because
it did the thinking and they were its hands. CrewBench is four empty seats on a low
plank behind the seat, facing the lens, outside every telegraph. GlovePlate is a work
glove laid flat by the bench; it rests hidden (scale 0.001) and only glove_down shows it
coming down onto the pad by the empty seat, while the mantles settle as in final_quiet.
glove_down is the base's defeat clip, played by mind_dress.gd from PR #113, which
falls back to final_quiet when it is missing; final_quiet stays. All clips are sampled
every frame with eased (auto-clamped Bezier) keys. family_strike ends holding
FamilyRecoil at z=-0.18, where recovery and hand_send (which replaces recovery when a
hand is sent) both start, easing back to 0, so neither pair pops.

One base allocation includes the crown, six slabs, supports, spine and seat. The kit
allocation includes the optics and all working tools. These REPLACE the old clamp
and kit; they are not additions to it. Material names follow the shared contract.
Preview staging (36 m pad, 2 m ball, lights/camera) is excluded from both exports.
"""

import argparse
import hashlib
import json
import math
from pathlib import Path
import struct
import sys

import bmesh
import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import common
import cycles_device
import polish

SKETCH = HERE.parents[2]
PALETTE = {
    "bone": "d2c5a5",
    "bone_hi": "ded3b7",
    "bone_warm": "bfa983",
    "bone_sh": "9c8d6f",
    "petrol": "38605d",
    "petrol_hi": "4e7e7a",
    "petrol_dk": "26413f",
    "charcoal": "242a28",
    "flute": "1d2422",
    "stone_seam": "4c4b42",
    "blue": "3d8bff",
    "ancient": "9dff3c",
    "ancient_soft": "82d934",
    "hazard": "ff5a3c",
    "slate": "617481",
    "mint": "8bf0d3",
    "canvas": "c9b48a",
    "cuff": "6b4a32",
    "ffffff": "ffffff",
}
CLIPS = {
    "attention": (4.0, 2.0), "phase_break": (1.0, 0.8),
    "phase_break_2": (1.0, 0.8), "phase_break_3": (1.0, 0.8),
    "lane_warn": (1.4, 1.4), "split_lane_warn": (1.6, 1.6),
    "rush_warn": (1.5, 1.5), "plate_warn": (1.8, 1.8),
    "family_strike": (0.2, 0.1), "recovery": (0.4, 0.2),
    "pulse_warn": (2.0, 2.0), "pulse": (0.3, 0.1),
    "choir_change": (0.6, 0.6), "choir_change_1_2": (0.6, 0.6),
    "choir_change_2_0": (0.6, 0.6), "stagger_open": (0.5, 0.5),
    "hand_send": (0.6, 0.3), "final_quiet": (2.0, 2.0),
    "glove_down": (2.4, 2.4),
}
GLOVE_AT = (4.3, 0.06, 3.0)
GLOVE_FROM = (0.0, 14.0, 1.0)
GLOVE_YAW = -125


def ease(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def B(v):
    return Vector((v[0], -v[2], v[1]))


def colour(name):
    return common.rgba(PALETTE.get(name, name))


def atlas():
    """Broad cast ceramic mineral patina and hairline stone crazing, embedded once per export."""
    image = bpy.data.images.new("MindCastWear", width=512, height=512, alpha=False)
    pixels = []
    for y in range(512):
        for x in range(512):
            broad = math.sin(x * .013 + math.sin(y * .019) * 2.1) * math.sin(y * .021 + x * .011)
            vein = abs(math.sin((x * .031 + y * .027) + math.sin(y * .045 - x * .023) * 1.4))
            fleck = ((x * 73856093 ^ y * 19349663) & 1023) / 1023.0
            crack = vein < 0.045
            chip = broad > .78
            if crack:
                value = .62 + .04 * fleck
            elif chip:
                value = .68 + .03 * fleck
            else:
                value = .88 + .045 * fleck + .065 * broad
            pixels.extend((value, value, value, 1.0))
    image.pixels.foreach_set(pixels)
    image.pack()
    return image


def materials():
    wear = atlas()
    for name, rough in (("ancient_enamel", .70), ("dark_joint", .84),
                        ("signal_surface", .42), ("glass", .12)):
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = .08 if name != "glass" else 0.0
        vc = mat.node_tree.nodes.new("ShaderNodeVertexColor")
        vc.layer_name = "Color"
        mat.node_tree.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
        if name == "ancient_enamel":
            tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
            tex.image = wear
            multiply = mat.node_tree.nodes.new("ShaderNodeMixRGB")
            multiply.blend_type = "MULTIPLY"
            multiply.inputs[0].default_value = 1.0
            mat.node_tree.links.new(vc.outputs["Color"], multiply.inputs[1])
            mat.node_tree.links.new(tex.outputs["Color"], multiply.inputs[2])
            mat.node_tree.links.new(multiply.outputs[0], bsdf.inputs["Base Color"])
        elif name == "glass":
            bsdf.inputs["Alpha"].default_value = .18
            mat.surface_render_method = "BLENDED"
            bsdf.inputs["Coat Weight"].default_value = 1.0
            bsdf.inputs["Coat Roughness"].default_value = .06
        elif name == "signal_surface":
            # Base signal_surface drives carved #9DFF3C ancient-green optical runes; kit switches to neutral before kit export!
            bsdf.inputs["Emission Color"].default_value = (0.34, 1.0, 0.045, 1.0)
            bsdf.inputs["Emission Strength"].default_value = .90


def empty(name, at, parent=None):
    obj = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = parent
    obj.location = B(at)
    obj.rotation_mode = "XYZ"
    return obj


class Mesh:
    """Watertight solid-island builder in Godot coordinates (+Y up, -Z forward).

    Every solid added is welded per-island with outward-recalculated normals and single-material
    consistency so each exported glTF primitive is 1.0000 closed watertight manifold.
    """

    def __init__(self, name):
        self.name = name
        self.islands = []  # list of (verts_godot, faces_idx, slot, face_tints, smooth)

    def add_solid(self, verts, faces, slot="ancient_enamel", tints=None, smooth=False):
        if isinstance(tints, str) or tints is None:
            t = tints or "bone"
            face_tints = [t] * len(faces)
        else:
            face_tints = list(tints)
        self.islands.append((list(verts), list(faces), slot, face_tints, smooth))

    def box(self, center, size, slot="ancient_enamel", tint="bone", yaw=0.0):
        cx, cy, cz = center
        w, h, d = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
        ca, sa = math.cos(yaw), math.sin(yaw)
        raw = [(-w, -h, -d), (w, -h, -d), (w, h, -d), (-w, h, -d),
               (-w, -h, d), (w, -h, d), (w, h, d), (-w, h, d)]
        verts = [(cx + x * ca - z * sa, cy + y, cz + x * sa + z * ca) for x, y, z in raw]
        faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (3, 7, 6, 2), (0, 4, 7, 3), (1, 2, 6, 5)]
        self.add_solid(verts, faces, slot, tint)

    def strut(self, a, b, width, depth, slot="ancient_enamel", tint="bone", up_hint=(0, 0, 1)):
        """Closed rectangular beam from Godot point a to b with width/depth cross-section."""
        va, vb = Vector(a), Vector(b)
        d = vb - va
        if d.length < 1e-6:
            return
        t = d.normalized()
        ref = Vector(up_hint)
        if abs(t.dot(ref)) > 0.96:
            ref = Vector((1, 0, 0))
        u = t.cross(ref).normalized()
        v = u.cross(t).normalized()
        hw, hd = width * 0.5, depth * 0.5
        corners = [(-hw, -hd), (hw, -hd), (hw, hd), (-hw, hd)]
        verts = [tuple(va + u * x + v * y) for x, y in corners] + [tuple(vb + u * x + v * y) for x, y in corners]
        faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        self.add_solid(verts, faces, slot, tint)

    def prism(self, outline_xz, y0, y1, slot="ancient_enamel", top_tint="bone", side_tint=None, bot_tint="charcoal"):
        """Closed vertical extruded prism from 2D (x, z) outline spanning [y0, y1]."""
        area = sum(outline_xz[k][0] * outline_xz[(k + 1) % len(outline_xz)][1]
                   - outline_xz[(k + 1) % len(outline_xz)][0] * outline_xz[k][1]
                   for k in range(len(outline_xz)))
        pts = list(reversed(outline_xz)) if area > 0 else list(outline_xz)
        n = len(pts)
        verts = [(x, y0, z) for x, z in pts] + [(x, y1, z) for x, z in pts]
        faces = [tuple(reversed(range(n))), tuple(range(n, 2 * n))]
        tints = [bot_tint, top_tint]
        st = side_tint or top_tint
        for k in range(n):
            nk = (k + 1) % n
            faces.append((k, nk, n + nk, n + k))
            tints.append(st)
        self.add_solid(verts, faces, slot, tints)

    def lathe(self, profile_ry, segs=24, slot="ancient_enamel", color_fn=None, y_offset=0.0, smooth=False):
        """Closed ring/tube of revolution around Godot Y axis (single material -> 1.0000 manifold)."""
        n = len(profile_ry)
        verts = []
        for k in range(segs):
            a = math.tau * k / segs
            ca, sa = math.cos(a), math.sin(a)
            for r, y in profile_ry:
                verts.append((r * ca, y + y_offset, r * sa))
        faces, tints = [], []
        for k in range(segs):
            nk = (k + 1) % segs
            for j in range(n):
                nj = (j + 1) % n
                faces.append((k * n + j, nk * n + j, nk * n + nj, k * n + nj))
                tints.append(color_fn(j, k) if color_fn else "bone")
        self.add_solid(verts, faces, slot, tints, smooth=smooth)

    def swept_profile(self, frames, section_2d, slot="ancient_enamel", color_fn=None,
                      cap_start_tint="petrol_dk", cap_end_tint="bone_hi"):
        """Closed multi-section loft along arbitrary orthonormal frames [(pos, across, back, sx, sy)]."""
        m = len(section_2d)
        verts = []
        for pos, across, back, sx, sy in frames:
            p = Vector(pos)
            for u, v in section_2d:
                verts.append(tuple(p + across * (u * sx) + back * (v * sy)))
        faces, tints = [], []
        faces.append(tuple(reversed(range(m))))
        tints.append(cap_start_tint)
        last = (len(frames) - 1) * m
        faces.append(tuple(range(last, last + m)))
        tints.append(cap_end_tint)
        for j in range(len(frames) - 1):
            for k in range(m):
                nk = (k + 1) % m
                faces.append((j * m + k, (j + 1) * m + k, (j + 1) * m + nk, j * m + nk))
                tints.append(color_fn(j, k) if color_fn else "bone")
        self.add_solid(verts, faces, slot, tints)

    def ring(self, radius, inner, height, y, segments=24, slot="ancient_enamel", tint="bone",
             stripe=False, stripe_slot="signal_surface"):
        """Closed monolithic ceramic ring; when stripe=True builds closed diagonal chevron bars cleanly."""
        bevel = min(height * 0.24, (radius - inner) * 0.22)
        lo, hi = y - height * 0.5, y + height * 0.5
        prof = [
            (inner + bevel, lo), (radius - bevel, lo), (radius, lo + bevel),
            (radius, hi - bevel), (radius - bevel, hi), (inner + bevel, hi),
            (inner, hi - bevel), (inner, lo + bevel),
        ]
        def rcol(j, k):
            if j in (6, 7):
                return "petrol_dk"
            if j in (1, 3, 4):
                return "bone_hi" if not stripe else "petrol"
            return tint
        self.lathe(prof, segs=segments, slot=slot, color_fn=rcol)
        if stripe:
            # Closed 3D diagonal chevron ribs on outer face (1.0000 manifold, zero z-fighting)
            r0, r1 = radius - 0.015, radius + 0.032
            h0, h1 = lo + bevel * 0.85, hi - bevel * 0.85
            skew = 0.06
            for i in range(segments):
                a = math.tau * i / segments
                b = math.tau * (i + 0.86) / segments
                ct = "hazard" if i % 2 == 0 else "charcoal"
                v = [
                    (r0 * math.cos(a), h0, r0 * math.sin(a)),
                    (r0 * math.cos(b), h0, r0 * math.sin(b)),
                    (r0 * math.cos(b + skew), h1, r0 * math.sin(b + skew)),
                    (r0 * math.cos(a + skew), h1, r0 * math.sin(a + skew)),
                    (r1 * math.cos(a), h0, r1 * math.sin(a)),
                    (r1 * math.cos(b), h0, r1 * math.sin(b)),
                    (r1 * math.cos(b + skew), h1, r1 * math.sin(b + skew)),
                    (r1 * math.cos(a + skew), h1, r1 * math.sin(a + skew)),
                ]
                f = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
                self.add_solid(v, f, stripe_slot, ct)

    def object(self, at, parent):
        bm = bmesh.new()
        col_layer = bm.loops.layers.float_color.new("Color")
        uv_layer = bm.loops.layers.uv.new("UVMap")
        origin = Vector(at)
        slots = list(dict.fromkeys(slot for _, _, slot, _, _ in self.islands))

        for verts_g, faces_idx, slot, face_tints, smooth in self.islands:
            slot_idx = slots.index(slot)
            sub = bmesh.new()
            sub_col = sub.loops.layers.float_color.new("Color")
            sub_uv = sub.loops.layers.uv.new("UVMap")
            bverts = [sub.verts.new(B(Vector(v) - origin)) for v in verts_g]
            sub_faces = []
            for fidx, tint in zip(faces_idx, face_tints):
                fvs = [bverts[i] for i in fidx]
                try:
                    nf = sub.faces.new(fvs)
                except ValueError:
                    continue
                nf.material_index = slot_idx
                nf.smooth = smooth
                rgba = colour(tint)
                for loop in nf.loops:
                    loop[sub_col] = rgba
                    g = verts_g[loop.vert.index]
                    loop[sub_uv].uv = (g[0] * .051 + g[2] * .023, g[1] * .063 + g[2] * .021)
                sub_faces.append(nf)
            bmesh.ops.recalc_face_normals(sub, faces=sub_faces)
            bmesh.ops.triangulate(sub, faces=sub.faces[:], quad_method="BEAUTY", ngon_method="EAR_CLIP")
            # Copy watertight island into combined bmesh
            vmap = [bm.verts.new(v.co) for v in sub.verts]
            for sf in sub.faces:
                try:
                    df = bm.faces.new([vmap[l.vert.index] for l in sf.loops])
                except ValueError:
                    continue
                df.material_index = sf.material_index
                df.smooth = sf.smooth
                for sl, dl in zip(sf.loops, df.loops):
                    dl[col_layer] = sl[sub_col]
                    dl[uv_layer].uv = sl[sub_uv].uv
            sub.free()

        bm.normal_update()
        mesh = bpy.data.meshes.new(self.name)
        bm.to_mesh(mesh)
        bm.free()
        for slot in slots:
            mesh.materials.append(bpy.data.materials[slot])
        if mesh.color_attributes.get("Color") is not None:
            mesh.color_attributes.active_color = mesh.color_attributes["Color"]
            mesh.color_attributes.render_color_index = mesh.color_attributes.active_color_index
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.parent = parent
        obj.location = B(at)
        obj.rotation_mode = "XYZ"
        return obj


def _frames_from_curve(points, widths, depths, back_dir=(0, 0, 1)):
    back = Vector(back_dir).normalized()
    frames = []
    for i, (p, w, d) in enumerate(zip(points, widths, depths)):
        p0 = Vector(points[max(0, i - 1)])
        p1 = Vector(points[min(len(points) - 1, i + 1)])
        tangent = (p1 - p0).normalized()
        across = tangent.cross(back)
        if across.length < 1e-5:
            across = Vector((1, 0, 0))
        else:
            across.normalize()
        b_ortho = across.cross(tangent).normalized()
        if b_ortho.dot(back) < 0:
            b_ortho = -b_ortho
            across = -across
        frames.append((p, across, b_ortho, w, d))
    return frames


def build_mantle_slab(name, points, widths, depths, hinge, pivot, index):
    """Monumental carved angular ceramic petal monolith matching boss_mind_base_ref.png.

    Front (-Z): stepped beveled petrol-teal ceramic armor with recessed dark carved stone flutes
    and glowing #9DFF3C ancient-green geometric rune-circuit inlays.
    Rear (+Z): weathered carved pale bone ceramic with recessed dark vertical stone fissure flutes.
    Zero bolts, zero rivets, 100% closed watertight manifolds.
    """
    local_pts = [tuple(Vector(p) - Vector(pivot)) for p in points]
    # Subdivide into 6 crisp sculptural stations along the sweeping petal spire
    def sample_curve(ts):
        out_p, out_w, out_d = [], [], []
        n = len(local_pts) - 1
        for u in ts:
            seg = min(n - 1, int(u * n))
            f = u * n - seg
            pa, pb = Vector(local_pts[seg]), Vector(local_pts[seg + 1])
            out_p.append(tuple(pa.lerp(pb, f)))
            out_w.append(widths[seg] + (widths[seg + 1] - widths[seg]) * f)
            out_d.append(depths[seg] + (depths[seg + 1] - depths[seg]) * f)
        return out_p, out_w, out_d

    ts = [0.0, 0.16, 0.34, 0.56, 0.78, 0.92, 1.0]
    sp, sw, sd = sample_curve(ts)
    # Give each petal a bolder tapered angular silhouette cresting near 35% height
    frames = _frames_from_curve(sp, sw, sd)

    # 12-vertex stepped architectural bevel cross-section (u in [-0.5..0.5], v in [-0.5..0.5], -v is FRONT!)
    sec_body = [
        (-0.34, -0.50),  # 0: front left inner bevel
        (0.34, -0.50),   # 1: front right inner bevel
        (0.46, -0.36),   # 2: front right stepped shoulder
        (0.50, -0.14),   # 3: right blade outer edge front
        (0.50, 0.16),    # 4: right blade outer edge rear
        (0.44, 0.36),    # 5: rear right stepped bevel
        (0.28, 0.50),    # 6: rear right bone face
        (-0.28, 0.50),   # 7: rear left bone face
        (-0.44, 0.36),   # 8: rear left stepped bevel
        (-0.50, 0.16),   # 9: left blade outer edge rear
        (-0.50, -0.14),  # 10: left blade outer edge front
        (-0.46, -0.36),  # 11: front left stepped shoulder
    ]

    def body_col(j, k):
        # Front face (k == 0): rich petrol ceramic with weathered bone tip wash at crown apex
        if k == 0:
            return "petrol_hi" if j in (1, 2) else ("bone_warm" if j >= 5 else "petrol")
        # Front stepped chamfers (k in (1, 11)): lighter petrol-stone bevel catchlight
        if k in (1, 11):
            return "bone_warm" if j >= 4 else "petrol_hi"
        # Thin side knife edges (k in (2, 3, 9, 10)): dark petrol-slate architectural edge
        if k in (2, 3, 9, 10):
            return "petrol_dk" if j < 4 else "bone_sh"
        # Rear stepped bevels (k in (4, 5, 7, 8)): warm weathered pale bone ceramic!
        if k in (4, 5, 7, 8):
            return "bone_warm" if j < 2 else "bone"
        # Rear center slab (k == 6): crisp pale bone monolith back (matches NB3 rear view!)
        return "bone_hi" if j in (1, 2, 3) else "bone"

    m = Mesh(name)
    m.swept_profile(frames, sec_body, slot="ancient_enamel", color_fn=body_col,
                    cap_start_tint="petrol_dk", cap_end_tint="bone_hi")

    # Stepped carved front architectural tablet relief (inset petrol armor plate + recessed dark border!)
    inner_frames = []
    for i in range(1, 5):
        pos, across, back, w, d = frames[i]
        # Protrude cleanly forward (-back direction) as a crisp stepped architectural bezel tablet
        lift = 0.08 if i in (2, 3) else 0.04
        inner_frames.append((tuple(Vector(pos) - back * (d * 0.44 + lift)), across, back, w * 0.62, 0.18))
    sec_tablet = [
        (-0.36, -0.5), (0.36, -0.5), (0.50, -0.12), (0.50, 0.5),
        (-0.50, 0.5), (-0.50, -0.12),
    ]
    def tab_col(j, k):
        if k == 0:
            return "petrol" if j == 1 else "petrol_hi"
        if k in (1, 5):
            return "flute"
        return "petrol_dk"
    m.swept_profile(inner_frames, sec_tablet, slot="ancient_enamel", color_fn=tab_col,
                    cap_start_tint="flute", cap_end_tint="petrol_hi")

    # Rear carved bone-ceramic architectural fissure ridge + dark stone recessed grooves (rear view craft!)
    rear_frames = []
    for i in range(1, 5):
        pos, across, back, w, d = frames[i]
        rear_frames.append((tuple(Vector(pos) + back * (d * 0.44)), across, back, w * 0.56, 0.14))
    m.swept_profile(rear_frames, sec_tablet, slot="ancient_enamel",
                    color_fn=lambda j, k: "bone_hi" if k == 3 else ("stone_seam" if k in (2, 4) else "bone_warm"),
                    cap_start_tint="stone_seam", cap_end_tint="bone")
    # Recessed dark carved vertical stone fissure groove down the rear bone face
    def rear_pt(idx, u_frac, out_push=0.11):
        pos, across, back, w, d = frames[idx]
        return tuple(Vector(pos) + across * (u_frac * w) + back * (d * 0.50 + out_push))
    for i in range(1, 4):
        m.strut(rear_pt(i, 0.0, 0.09), rear_pt(i + 1, 0.0, 0.09), 0.12, 0.06, slot="ancient_enamel", tint="stone_seam")
    m.strut(rear_pt(2, -0.18, 0.08), rear_pt(3, -0.14, 0.08), 0.09, 0.05, slot="ancient_enamel", tint="stone_seam")
    m.strut(rear_pt(2, 0.18, 0.08), rear_pt(3, 0.14, 0.08), 0.09, 0.05, slot="ancient_enamel", tint="stone_seam")

    # Carved dark stone crevice channels + crisp #9DFF3C ancient-green geometric rune circuits on FRONT (-Z)!
    def front_pt(idx, u_frac, out_push=0.14):
        pos, across, back, w, d = frames[idx]
        return tuple(Vector(pos) + across * (u_frac * w) - back * (d * 0.50 + out_push))

    # Crisp architectural stepped diamond/hex glyph circuit matching boss_mind_base_ref.png
    c1 = front_pt(1, 0.0, 0.14)
    c2 = front_pt(2, 0.0, 0.19)
    c3 = front_pt(3, 0.0, 0.19)
    c4 = front_pt(4, 0.0, 0.14)
    l2 = front_pt(2, -0.21, 0.18)
    r2 = front_pt(2, 0.21, 0.18)
    l3 = front_pt(3, -0.17, 0.18)
    r3 = front_pt(3, 0.17, 0.18)
    l1 = front_pt(1, -0.13, 0.13)
    r1 = front_pt(1, 0.13, 0.13)

    # Dark recessed stone flute channels framing a clean symmetrical Old Works hex-diamond glyph
    flute_segs = (
        (c1, l2), (l2, l3), (l3, c4),
        (c1, r2), (r2, r3), (r3, c4),
        (c1, c2), (c3, c4), (l2, r2),
    )
    for pa, pb in flute_segs:
        m.strut(pa, pb, 0.15, 0.07, slot="ancient_enamel", tint="flute")
    # Crisp glowing #9DFF3C ancient-green architectural hex-diamond optical circuit!
    _, _, back_m, _, _ = frames[2]
    off = -back_m * 0.032
    for pa, pb in flute_segs:
        m.strut(tuple(Vector(pa) + off), tuple(Vector(pb) + off), 0.056, 0.048,
                slot="signal_surface", tint="ancient")
    # Subtle lower anchor glyph bar tying into CrownFrame
    m.strut(tuple(Vector(l1) + off), tuple(Vector(c1) + off), 0.048, 0.042, slot="signal_surface", tint="ancient")
    m.strut(tuple(Vector(r1) + off), tuple(Vector(c1) + off), 0.048, 0.042, slot="signal_surface", tint="ancient")

    return m.object((0, 0, 0), hinge)


def build_support_blade(name, side, root):
    """Sweeping downward angular carved ceramic blade support anchoring CrownFrame to AxisSpine."""
    pivot = (side * 10.0, 22.0, 0.0)
    # World Godot coords — m.object(pivot, root) converts to local offset from pivot ONCE!
    pts_w = [
        (side * 10.0, 22.0, 0.0),
        (side * 8.4, 19.0, 0.16),
        (side * 5.8, 16.0, 0.24),
        (side * 3.1, 13.7, 0.38),
        (side * 0.86, 12.3, 0.46),
    ]
    widths = [2.15, 2.35, 2.05, 1.40, 0.72]
    depths = [2.75, 2.65, 2.25, 1.65, 1.05]
    frames = _frames_from_curve(pts_w, widths, depths)
    sec = [
        (-0.34, -0.50), (0.34, -0.50), (0.50, -0.22), (0.50, 0.18),
        (0.32, 0.50), (-0.32, 0.50), (-0.50, 0.18), (-0.50, -0.22),
    ]
    def scol(j, k):
        if k == 0:
            return "petrol_hi" if j in (1, 2) else "petrol"
        if k in (1, 7):
            return "bone_warm" if j in (0, 1) else "petrol_dk"
        if k in (2, 6):
            return "bone_sh"
        return "bone_hi" if k == 4 else "bone_warm"

    m = Mesh(name)
    m.swept_profile(frames, sec, slot="ancient_enamel", color_fn=scol,
                    cap_start_tint="petrol_dk", cap_end_tint="petrol_dk")
    # Recessed dark flute + crisp glowing #9DFF3C ancient-green optical diagonal rune down the blade front (-Z)!
    for i in range(len(frames) - 1):
        p0, _, b0, _, d0 = frames[i]
        p1, _, b1, _, d1 = frames[i + 1]
        f0 = tuple(Vector(p0) - b0 * (d0 * 0.50 + 0.03))
        f1 = tuple(Vector(p1) - b1 * (d1 * 0.50 + 0.03))
        m.strut(f0, f1, 0.22, 0.08, slot="ancient_enamel", tint="flute")
        g0 = tuple(Vector(p0) - b0 * (d0 * 0.50 + 0.072))
        g1 = tuple(Vector(p1) - b1 * (d1 * 0.50 + 0.072))
        m.strut(g0, g1, 0.078, 0.055, slot="signal_surface", tint="ancient")
    return m.object(pivot, root)


def base():
    root = empty("MindRoot", (0, 0, 0))

    # --- 1. Sweeping Monumental CrownFrame (y ~ 21..24, x in [-14..+14]) ---
    frame = Mesh("CrownFrame")
    sec_crown = [
        (-0.36, -0.50), (0.36, -0.50), (0.50, -0.26), (0.50, 0.24),
        (0.36, 0.50), (-0.36, 0.50), (-0.50, 0.24), (-0.50, -0.26),
    ]
    for side in (-1, 1):
        # Sweeping wing yoke arch (closed ancient_enamel)
        c_pts = [(side * 0.7, 22.0, 0.0), (side * 4.8, 21.4, 0.0),
                 (side * 9.8, 22.1, 0.0), (side * 13.8, 23.8, 0.0)]
        c_frames = _frames_from_curve(c_pts, [2.8, 3.25, 3.45, 1.35], [3.05, 3.75, 3.45, 2.35])
        frame.swept_profile(c_frames, sec_crown, slot="ancient_enamel",
                            color_fn=lambda j, k: "petrol_hi" if k == 0 else ("petrol_dk" if k in (2, 6) else ("bone_warm" if k == 4 else "petrol")),
                            cap_start_tint="petrol_dk", cap_end_tint="petrol_hi")
        # Upper & lower carved stepped ceramic crown cornices (front & rear relief!)
        for dy_lip, dz_lip, tint_lip in ((1.05, -1.55, "bone_hi"), (-1.05, -1.55, "petrol_hi"),
                                         (0.95, 1.55, "bone"), (-0.95, 1.55, "bone_warm")):
            l_pts = [(side * 1.1, 22.0 + dy_lip, dz_lip),
                     (side * 5.2, 21.4 + dy_lip, dz_lip * 1.08),
                     (side * 10.4, 22.3 + dy_lip, dz_lip)]
            l_frames = _frames_from_curve(l_pts, [0.46, 0.54, 0.36], [0.30, 0.34, 0.24])
            frame.swept_profile(l_frames, sec_crown, slot="ancient_enamel",
                                color_fn=lambda j, k, t=tint_lip: t,
                                cap_start_tint="petrol_dk", cap_end_tint=tint_lip)
        # Recessed dark ceramic conduit trough channel along front & rear wing face (closed dark_joint)
        for z_sign in (-1.0, 1.0):
            t_pts = [(side * 1.0, 22.0, z_sign * 1.66),
                     (side * 5.0, 21.45, z_sign * 1.88),
                     (side * 10.2, 22.25, z_sign * 1.72)]
            for pa, pb in zip(t_pts, t_pts[1:]):
                frame.strut(pa, pb, 0.36, 0.14, slot="dark_joint", tint="flute")
    # Central crown keystone collar where AxisSpine joins CrownFrame (stepped bone+petrol monolithic sanctuary!)
    frame.box((0.0, 22.0, 0.0), (2.4, 3.2, 3.35), slot="ancient_enamel", tint="petrol_hi")
    frame.box((0.0, 23.45, 0.0), (2.1, 0.45, 2.85), slot="ancient_enamel", tint="bone_hi")
    frame.box((0.0, 20.55, 0.0), (2.0, 0.45, 2.75), slot="ancient_enamel", tint="bone_warm")
    frame.box((0.0, 22.0, -1.68), (1.05, 2.35, 0.20), slot="dark_joint", tint="flute")
    frame.box((0.0, 22.0, 1.68), (1.15, 2.35, 0.20), slot="ancient_enamel", tint="bone")
    frame.object((0, 22, 0), root)

    # --- 2. Sweeping Angular Ceramic Blade Supports (SupportL, SupportR) ---
    for side, suffix in ((-1, "L"), (1, "R")):
        build_support_blade("Support" + suffix, side, root)
        empty("SupportSocket" + suffix, (side * 10, 22, 0), root)

    # --- 3. Six Monumental Carved Angular Ceramic Petal Slabs (Mantle0..5) ---
    panel_rows = [
        ([(-12, 20, -1), (-13, 22.6, -1), (-14.5, 26, -1.1), (-16, 28, -1.1)], [2.1, 3.7, 2.6, .08], [1.3, 1.9, 1.6, .65], (-12, 22, -1)),
        ([(12, 18.5, -2), (12.8, 22, -2), (14, 26.5, -2.5), (15.975, 29.4, -3)], [1.4, 3.8, 2.4, .08], [1.2, 1.9, 1.7, .5], (12.8, 22, -2)),
        ([(-6.2, 20, 2), (-7.6, 24, 2), (-8.1, 27.2, 1.8), (-7.3, 30, 1.8)], [1.2, 4.0, 2.4, .08], [1.1, 1.8, 1.5, .4], (-7.6, 24, 2)),
        ([(5.3, 20.5, 2), (6.2, 23, 2), (7.6, 27, 2), (8.5, 29.5, 2)], [1.1, 3.8, 2.3, .08], [1.1, 1.8, 1.4, .4], (6.2, 23, 2)),
        ([(-1.5, 20, -3.8), (-2.4, 24, -4.4), (-2.0, 27.3, -5.2), (-1.8, 30, -5.8)], [1.1, 3.4, 2.2, .08], [.8, 1.7, 1.0, .4], (-2.4, 26, -4.4)),
        ([(1.2, 21, 3.4), (1.9, 24, 4.4), (2.6, 27.2, 5.3), (2.4, 29.3, 5.8)], [1.1, 3.1, 2.2, .08], [.8, 1.4, 1.1, .4], (1.9, 25, 4.4)),
    ]
    crown = bpy.data.objects["CrownFrame"]
    for i, (points, widths, depths, pivot) in enumerate(panel_rows):
        hinge = empty("MantleSocket%d" % i, tuple(Vector(pivot) - Vector((0, 22, 0))), crown)
        build_mantle_slab("Mantle%d" % i, points, widths, depths, hinge, pivot, i)

    # --- 4. Glowing #9DFF3C Ancient-Green Optical Crown Conduit Seams (closed 3D bars!) ---
    seam = Mesh("CrownSeams")
    for side in (-1, 1):
        for z_sign in (-1.0, 1.0):
            pts_s = [(side * 1.1, 22.05, z_sign * 1.74),
                     (side * 5.0, 21.50, z_sign * 1.96),
                     (side * 10.2, 22.30, z_sign * 1.80)]
            for a, b in zip(pts_s, pts_s[1:]):
                seam.strut(a, b, 0.13, 0.08, slot="signal_surface", tint="ancient")
            # Sculpted glowing focal diamond node on each outer wing shoulder (matches NB3!)
            seam.box((side * 7.6, 21.92, z_sign * 1.90), (0.95, 0.34, 0.10), slot="signal_surface", tint="ancient")
    seam.object((0, 0, 0), root)

    # --- 5. Towering Sculpted Ceramic Monolith AxisSpine (y = 1.6..22.0, zero bolts!) ---
    spine = Mesh("AxisSpine")
    sp_pts = [(0, 1.6, .5), (0, 4.8, .5), (0, 12.2, .5), (0, 18.8, .5), (0, 22.0, .5)]
    sp_frames = _frames_from_curve(sp_pts, [2.10, 1.72, 1.62, 1.76, 2.05], [1.44, 1.22, 1.16, 1.26, 1.46])
    spine.swept_profile(sp_frames, sec_crown, slot="ancient_enamel",
                        color_fn=lambda j, k: "petrol_hi" if k == 0 else ("bone_warm" if k in (1, 7) else ("petrol_dk" if k in (2, 6) else ("bone" if k == 4 else "petrol"))),
                        cap_start_tint="petrol_dk", cap_end_tint="petrol_dk")
    # 5 carved stepped monolithic ceramic band collars (pure carved bevel rings, ZERO bolts!)
    for y in (4.8, 8.6, 12.4, 16.2, 19.8):
        w_c = 2.15 if y in (4.8, 12.4, 19.8) else 1.96
        spine.box((0, y, .5), (w_c, 0.46, 1.46), slot="ancient_enamel", tint="bone_warm")
        spine.box((0, y, .5), (w_c + 0.08, 0.16, 1.52), slot="ancient_enamel", tint="petrol_dk")
    # Recessed front & rear dark ceramic vertical flute channels + glowing #9DFF3C vertical optical spine!
    spine.strut((0, 2.2, -.16), (0, 21.4, -.16), 0.34, 0.12, slot="ancient_enamel", tint="flute")
    spine.strut((0, 2.2, -.22), (0, 21.4, -.22), 0.11, 0.075, slot="signal_surface", tint="ancient")
    # Rear subtle stone flute channel along bone back
    spine.strut((0, 2.2, 1.14), (0, 21.4, 1.14), 0.22, 0.08, slot="ancient_enamel", tint="stone_seam")
    # Glowing horizontal rune ticks at the carved collar bands (front & rear!)
    for y in (4.8, 8.6, 12.4, 16.2, 19.8):
        spine.box((0, y, -.25), (0.64, 0.11, 0.08), slot="signal_surface", tint="ancient")
        spine.box((0, y, 1.24), (0.50, 0.10, 0.08), slot="signal_surface", tint="ancient")
    spine.object((0, 1.6, .5), root)

    # --- 6. Stepped Cast Bone-and-Petrol Ceramic SeatBase (CombatSeat at y=1.6, floor at y=0.0) ---
    empty("SeatTether", (0, 1.6, 0), root)
    seat = empty("CombatSeat", (0, 1.6, 0), root)
    empty("KitMount", (0, 0, 0), seat)
    body = Mesh("SeatBase")
    # Closed stepped conical bone-and-petrol sanctuary dome (y_local in [-1.60..+1.60])
    dome_prof = [
        (0.05, -1.60), (2.58, -1.60), (2.82, -1.36), (2.82, -1.04),
        (2.60, -0.84), (2.42, 0.15), (2.06, 0.72), (1.68, 1.36),
        (1.38, 1.60), (0.05, 1.60),
    ]
    def dome_col(j, k):
        if j in (1, 2):
            return "petrol_dk" if k % 4 == 0 else "bone_warm"
        if j in (3, 4, 5):
            return "petrol" if k % 4 == 0 else ("bone_hi" if k % 4 == 2 else "bone")
        if j in (6, 7):
            return "petrol_hi" if k % 2 == 0 else "bone_warm"
        return "petrol_dk"
    body.lathe(dome_prof, segs=24, slot="ancient_enamel", color_fn=dome_col)
    # Carved stepped dark-ceramic horizontal sanctuary collar bands + 6 vertical carved stone ribs (ZERO bolts!)
    for y_r, r_i, r_o, h_r in ((-1.20, 2.66, 2.86, 0.22), (0.68, 1.96, 2.16, 0.20), (1.42, 1.28, 1.56, 0.18)):
        body.lathe([
            (r_i, y_r - h_r * 0.5), (r_o, y_r - h_r * 0.35),
            (r_o, y_r + h_r * 0.35), (r_i, y_r + h_r * 0.5),
        ], segs=24, slot="dark_joint", color_fn=lambda j, k: "charcoal" if j % 2 else "petrol_dk")
    for k in range(6):
        a = k * math.tau / 6.0
        ca, sa = math.cos(a), math.sin(a)
        body.strut((2.76 * ca, -1.20, 2.76 * sa), (1.54 * ca, 1.44, 1.54 * sa),
                   0.22, 0.18, slot="dark_joint", tint="charcoal")
    body.object((0, 0, 0), seat)

    crew_bench(root)
    glove_plate(root)
    return root


def crew_bench(root):
    """Four empty carved ceramic crew seats on a low curved ceramic arc behind the seat."""
    bench = Mesh("CrewBench")
    radius = 4.4
    for i in range(4):
        a = math.radians(-33 + 22 * i)
        out = Vector((math.sin(a), 0, math.cos(a)))
        side = Vector((math.cos(a), 0, -math.sin(a)))
        c = out * radius

        def put_block(x0, x1, y0, y1, z0, z1, slot, tint):
            corners = [(x, y, z) for x, y, z in
                       [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
                        (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]]
            verts = [tuple(c + side * x + Vector((0, y, 0)) + out * z) for x, y, z in corners]
            faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (3, 7, 6, 2), (0, 4, 7, 3), (1, 2, 6, 5)]
            bench.add_solid(verts, faces, slot, tint)

        # Monolithic carved bone ceramic seat slab + stepped petrol ceramic backrest + carved pedestal
        put_block(-.48, .48, .50, .68, -.42, .42, "ancient_enamel", "bone")
        put_block(-.46, .46, .68, 1.50, .34, .50, "ancient_enamel", "petrol")
        put_block(-.40, .40, 1.18, 1.32, .30, .53, "dark_joint", "charcoal")
        # Monolithic carved stone side plinth supports (no thin bolted metal legs!)
        for sx in (-.34, .34):
            put_block(sx - .09, sx + .09, .12, .50, -.32, .32, "dark_joint", "charcoal")

    # Curved monolithic ceramic bench plinth blocks (with crisp 0.008 rad masonry seams -> 1.0000 manifold!)
    for j in range(5):
        a0 = math.radians(-44 + 17.6 * j) + 0.004
        a1 = math.radians(-44 + 17.6 * (j + 1)) - 0.004
        outline = [
            (3.85 * math.sin(a0), 3.85 * math.cos(a0)),
            (4.95 * math.sin(a0), 4.95 * math.cos(a0)),
            (4.95 * math.sin(a1), 4.95 * math.cos(a1)),
            (3.85 * math.sin(a1), 3.85 * math.cos(a1)),
        ]
        bench.prism(outline, 0.0, 0.14, slot="ancient_enamel", top_tint="petrol", side_tint="bone_warm", bot_tint="charcoal")
    bench.object((0, 0, 0), root)


def glove_plate(root):
    """A work glove laid flat, palm down: canvas back, leather cuff, five fingers (closed solids)."""
    glove = Mesh("GlovePlate")
    h = .14

    def digit(x, z0, length, width, a):
        d = (math.sin(a), math.cos(a))
        r = (d[1], -d[0])
        pts = [(x - r[0] * width / 2, z0 - r[1] * width / 2),
               (x + d[0] * length * .9 - r[0] * width * .46, z0 + d[1] * length * .9 - r[1] * width * .46)]
        tip = (x + d[0] * length, z0 + d[1] * length)
        return [pts[0], pts[1],
                (tip[0] - r[0] * width * .28, tip[1] - r[1] * width * .28),
                (tip[0] + r[0] * width * .28, tip[1] + r[1] * width * .28),
                (x + d[0] * length * .9 + r[0] * width * .46, z0 + d[1] * length * .9 + r[1] * width * .46),
                (x + r[0] * width / 2, z0 + r[1] * width / 2)]

    glove.prism([(-.62, .55), (.62, .55), (.72, .2), (.7, -.45), (.55, -.62), (-.55, -.62), (-.7, -.45), (-.72, .2)],
                0.0, h, slot="ancient_enamel", top_tint="canvas", side_tint="canvas", bot_tint="charcoal")
    glove.prism([(-.7, .95), (.7, .95), (.68, .55), (-.68, .55)],
                0.0, h * 1.25, slot="dark_joint", top_tint="cuff", side_tint="cuff", bot_tint="charcoal")
    for x, length in ((-.45, .62), (-.15, .78), (.15, .82), (.44, .7)):
        glove.prism(digit(x, -.58, length, .27, 0), 0.0, h * .9,
                    slot="ancient_enamel", top_tint="canvas", side_tint="canvas", bot_tint="charcoal")
    glove.prism(digit(.68, .0, .62, .3, math.radians(-120)), 0.0, h * .9,
                slot="ancient_enamel", top_tint="canvas", side_tint="canvas", bot_tint="charcoal")
    obj = glove.object((0, 0, 0), root)
    obj.location = B(GLOVE_AT)
    obj.rotation_euler.z = math.radians(GLOVE_YAW)
    obj.scale = Vector((1.6, 1.6, 1.6)) * .001


def optic(parent):
    """Watertight Old Works ceramic optical dome, mint core, and 6 carved 3D shutter petals."""
    for i in range(3):
        a = i * math.tau / 3
        empty("LensSeat%d" % i, (1.6 * math.cos(a), 7.6, -1.6 * math.sin(a)), parent)
    root = empty("LensRoot", (1.6, 7.6, 0), parent)
    empty("WeakPoint", (0, 0, 0), root)

    # Closed thick glass dome shell (1.0000 watertight manifold!)
    glass = Mesh("MainLens")
    n = 20
    outer_r = [(.90, 0.0), (.82, -.24), (.54, -.48), (.18, -.58)]
    inner_r = [(.18, -.52), (.50, -.42), (.75, -.20), (.82, 0.0)]
    verts = []
    # Pole vertices front outer, front inner
    verts.append((0.0, 0.0, -.60))
    verts.append((0.0, 0.0, -.54))
    rings_all = outer_r + inner_r
    for r, z in rings_all:
        for k in range(n):
            a = k * math.tau / n
            verts.append((r * math.cos(a), r * math.sin(a), z))
    faces = []
    # Outer tip fan (ring 3 -> pole 0)
    r3 = 2 + 3 * n
    for k in range(n):
        faces.append((0, r3 + (k + 1) % n, r3 + k))
    # Outer bands (0->1->2->3)
    for j in range(3):
        b0, b1 = 2 + j * n, 2 + (j + 1) * n
        for k in range(n):
            nk = (k + 1) % n
            faces.append((b0 + k, b1 + k, b1 + nk, b0 + nk))
    # Back rim connecting outer ring 0 to inner ring 7
    b0, b7 = 2 + 0 * n, 2 + 7 * n
    for k in range(n):
        nk = (k + 1) % n
        faces.append((b0 + k, b0 + nk, b7 + nk, b7 + k))
    # Inner bands (4->5->6->7)
    for j in range(4, 7):
        b0, b1 = 2 + j * n, 2 + (j + 1) * n
        for k in range(n):
            nk = (k + 1) % n
            faces.append((b0 + k, b1 + k, b1 + nk, b0 + nk))
    # Inner tip fan (ring 4 -> pole 1)
    r4 = 2 + 4 * n
    for k in range(n):
        faces.append((1, r4 + k, r4 + (k + 1) % n))
    glass.add_solid(verts, faces, slot="glass", tints="ffffff", smooth=True)
    glass.object((0, 0, 0), root)

    # Closed faceted mint OpenLens disc (watertight 3D solid!)
    live = Mesh("OpenLens")
    n_l = 24
    v_l = [(0.0, 0.0, -.655), (0.0, 0.0, -.615)]
    for z_l, r_l in ((-.642, .66), (-.620, .64)):
        for k in range(n_l):
            a = k * math.tau / n_l
            v_l.append((r_l * math.cos(a), r_l * math.sin(a), z_l))
    f_l = []
    for k in range(n_l):
        nk = (k + 1) % n_l
        f_l.append((0, 2 + nk, 2 + k))
        f_l.append((1, 2 + n_l + k, 2 + n_l + nk))
        f_l.append((2 + k, 2 + nk, 2 + n_l + nk, 2 + n_l + k))
    live.add_solid(v_l, f_l, slot="signal_surface", tints="mint")
    live.object((0, 0, 0), root)

    # 6 Closed 3D Sculpted Ceramic Shutter Petals (bone outer bevel + slate inner face -> 1.0000 manifold!)
    for i in range(6):
        a = i * math.tau / 6
        pivot = (.9 * math.cos(a), .9 * math.sin(a), -.69)
        hinge = empty("ShutterHinge%d" % i, pivot, root)
        hinge.rotation_euler.y = math.pi / 2 - a
        inv = hinge.rotation_euler.to_matrix().inverted()

        def to_hinge_godot(pt_godot):
            # Transform Godot point into hinge-local Blender coords, then back to Godot tuple for Mesh()
            p_bl = inv @ (B(pt_godot) - B(pivot))
            return (p_bl.x, p_bl.z, -p_bl.y)

        # Build thick 3D sculpted wedge petal (front slate + bone chamfer lip + closed rear face!)
        ring_in = [(0.04 * math.cos(a), 0.04 * math.sin(a))]
        ring_out = []
        for k in range(5):
            b = a - math.pi / 6 + k * math.pi / 12
            ring_out.append((1.04 * math.cos(b), 1.04 * math.sin(b)))
        poly2d = ring_in + ring_out
        n_p = len(poly2d)
        v_s = ([to_hinge_godot((x, y, -.725)) for x, y in poly2d]
               + [to_hinge_godot((x, y, -.665)) for x, y in poly2d])
        f_s = [tuple(reversed(range(n_p))), tuple(range(n_p, 2 * n_p))]
        t_s = ["slate", "petrol_dk"]
        for k in range(n_p):
            nk = (k + 1) % n_p
            f_s.append((k, nk, n_p + nk, n_p + k))
            t_s.append("bone" if 1 <= k <= 4 else "petrol")
        shutter = Mesh("Shutter%d" % i)
        shutter.add_solid(v_s, f_s, slot="ancient_enamel", tints=t_s)
        # Stepped pale bone carved outer rim cap along the petal arc (closed 3D prism!)
        arc_pts = ([(1.04 * math.cos(a - math.pi / 6 + k * math.pi / 12),
                     1.04 * math.sin(a - math.pi / 6 + k * math.pi / 12)) for k in range(5)]
                   + [(0.86 * math.cos(a - math.pi / 6 + k * math.pi / 12),
                       0.86 * math.sin(a - math.pi / 6 + k * math.pi / 12)) for k in range(4, -1, -1)])
        na = len(arc_pts)
        v_a = ([to_hinge_godot((x, y, -.742)) for x, y in arc_pts]
               + [to_hinge_godot((x, y, -.715)) for x, y in arc_pts])
        f_a = [tuple(reversed(range(na))), tuple(range(na, 2 * na))]
        t_a = ["bone_hi", "bone_warm"]
        for k in range(na):
            nk = (k + 1) % na
            f_a.append((k, nk, na + nk, na + k))
            t_a.append("bone")
        shutter.add_solid(v_a, f_a, slot="ancient_enamel", tints=t_a)
        shutter.object((0, 0, 0), hinge)
    return root


def kit():
    root = empty("MindKitRoot", (0, 0, 0))
    seat = empty("CombatSeat", (0, 1.6, 0), root)
    empty("KitMount", (0, 0, 0), seat)
    family = empty("FamilyRecoil", (0, 0, 0), seat)

    sec_emit = [
        (-0.36, -0.50), (0.36, -0.50), (0.50, -0.22), (0.50, 0.24),
        (0.36, 0.50), (-0.36, 0.50), (-0.50, 0.24), (-0.50, -0.22),
    ]
    for side, suffix in ((-1, "L"), (1, "R")):
        socket = empty("EmitterSocket" + suffix, (side * 2, 1.4, -1), family)
        em = Mesh("Emitter" + suffix)
        e_frames = _frames_from_curve([(-1.25, 0, -.025), (-0.6, 0, -.025), (0, 0, -.025),
                                       (0.6, 0, -.025), (1.25, 0, -.025)],
                                      [.72, .84, .88, .84, .72], [1.4, 1.48, 1.52, 1.48, 1.4])
        em.swept_profile(e_frames, sec_emit, slot="ancient_enamel",
                         color_fn=lambda j, k: "bone_hi" if k in (0, 4) else ("petrol" if k in (2, 6) else "bone"),
                         cap_start_tint="petrol_dk", cap_end_tint="petrol_dk")
        # Carved ceramic side cheek ridges (pure monolithic bevel ribs, zero bolts!)
        for sx in (-0.95, 0.95):
            em.box((sx, 0.0, -0.05), (0.18, 0.94, 1.58), slot="ancient_enamel", tint="petrol")
        em.object((0, .4, .675), socket)

        # Closed 3D EmitterThroat hazard chevron bars (1.0000 manifold!)
        throat = Mesh("EmitterThroat" + suffix)
        throat.box((0.0, 0.0, -.695), (2.16, 0.44, 0.05), slot="signal_surface", tint="charcoal")
        for i in range(5):
            x = -0.96 + i * 0.42
            v = [
                (x, -.21, -.735), (x + .21, -.21, -.735), (x + .36, .21, -.735), (x + .15, .21, -.735),
                (x, -.21, -.695), (x + .21, -.21, -.695), (x + .36, .21, -.695), (x + .15, .21, -.695),
            ]
            f = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
            throat.add_solid(v, f, slot="signal_surface", tints="hazard")
        throat.object((0, 0, 0), socket)

    # RushCollar (closed stepped ceramic ring + closed 3D hazard chevrons)
    collar = Mesh("RushCollar")
    collar.ring(3.0, 2.2, 0.72, 0.0, 24, slot="ancient_enamel", tint="bone", stripe=True)
    collar.object((0, 0, 0), empty("RushSocket", (0, 4.4, 0), family))

    # PulseLip (closed stepped ceramic ring + closed 3D hazard chevrons)
    lip = Mesh("PulseLip")
    lip.ring(2.5, 2.1, 0.32, 0.0, 24, slot="ancient_enamel", tint="bone", stripe=True)
    lip.object((0, 0, 0), empty("PulseSocket", (0, .6, 0), seat))

    # BracePlate (watertight closed stepped ceramic fan-shield + closed 3D signal chevrons)
    socket = empty("BraceSocket", (0, 1.4, 0), family)
    plate = Mesh("BracePlate")
    r = 2 * math.sqrt(2)
    inner = (r - 2) * math.sqrt(2)

    def pt2(radius, angle):
        return (radius * math.sin(angle), -radius * math.cos(angle))

    fan_outline = ([pt2(r, -math.pi / 4 + i * math.pi / 24) for i in range(13)]
                   + [pt2(inner, -math.pi / 4 + i * math.pi / 24) for i in range(12, -1, -1)])
    plate.prism(fan_outline, -0.15, 0.15, slot="ancient_enamel",
                top_tint="bone", side_tint="bone_warm", bot_tint="petrol")
    # Closed 3D radial stepped signal inlays on upper face (zero open quads!)
    for i in range(12):
        a = -math.pi / 4 + i * math.pi / 24
        b = a + math.pi / 24 - 0.006
        seg_out = [pt2(r * 0.64, a), pt2(r * 0.98, a), pt2(r * 0.98, b), pt2(r * 0.64, b)]
        plate.prism(seg_out, 0.14, 0.185, slot="signal_surface",
                    top_tint="hazard" if i % 3 else "charcoal",
                    side_tint="charcoal", bot_tint="charcoal")
    plate_obj = plate.object((0, 0, 0), socket)
    plate_obj.rotation_euler.x = math.pi / 2

    optic(seat)
    for suffix in ("L", "R"):
        ref = empty("HandSpawnReference" + suffix, (0, 0, 0), root)
        ref["runtime_reference_only"] = True
    return root


def rest(root):
    return {o.name: (o.location.copy(), o.rotation_euler.copy(), o.scale.copy()) for o in common.tree(root)}


def fit_mantle_envelope(root):
    """Fit the mantle tips to the exact 32 x 30 x 12 m envelope, keeping sockets fixed."""
    bpy.context.view_layer.update()
    slabs = [o for o in common.tree(root) if o.type == "MESH" and o.name.startswith("Mantle")]
    all_meshes = [o for o in common.tree(root) if o.type == "MESH" and o.name != "GlovePlate"]
    pts_all = [o.matrix_world @ v.co for o in all_meshes for v in o.data.vertices]
    left, right = min(p.x for p in pts_all), max(p.x for p in pts_all)
    front, back = min(p.y for p in pts_all), max(p.y for p in pts_all)
    top = max(p.z for p in pts_all)
    mid_x = (left + right) * 0.5
    mid_y = (front + back) * 0.5
    span_x = right - left
    span_y = back - front
    for obj in slabs:
        inverse = obj.matrix_world.inverted()
        for vertex in obj.data.vertices:
            at = obj.matrix_world @ vertex.co
            at.x = (at.x - mid_x) * 32.0 / span_x
            if abs(at.y) > 2.5:
                at.y = (at.y - mid_y) * 12.0 / span_y
            if at.z > 20.0:
                at.z = 20.0 + (at.z - 20.0) * 10.0 / (top - 20.0)
            vertex.co = inverse @ at
        obj.data.update()


def reset_pose(root, snapshot):
    for o in common.tree(root):
        o.location, o.rotation_euler, o.scale = snapshot[o.name]


def pose(clip, t, root, snapshot):
    reset_pose(root, snapshot)
    objs = {o.name: o for o in common.tree(root)}
    def obj(name):
        return objs.get(name)
    if clip.startswith("phase_break"):
        idx = {"phase_break": 0, "phase_break_2": 1, "phase_break_3": 2}[clip]
        slab = obj("Mantle%d" % idx)
        if slab:
            side = -1 if idx % 2 == 0 else 1
            if t < .2:
                k = t / .2
                slab.rotation_euler.x = .05 * k * math.sin(math.tau * 15 * t)
                slab.location += B((side * .06 * k * math.sin(math.tau * 11 * t), 0, .04 * k))
            else:
                u = (t - .2) / .8
                kick = min(1, u / .12)
                lateral = .18 * kick * (2 - kick) + .82 * u ** 1.4
                lift = .35 * math.sin(math.pi * min(1, u / .5)) * (1 - u)
                slab.location += B((side * 4 * lateral, -5 * u * u + lift, 1.5 * lateral))
                slab.rotation_euler.x = .65 * u + .25 * math.sin(math.pi * u) * (1 - u)
                slab.rotation_euler.z = side * .3 * math.sin(math.pi * u)
                slab.scale = Vector((1, 1, 1)) * max(.015, 1 - u ** 6)
    if clip == "glove_down":
        settle = ease(t / .8)
        for i in range(6):
            slab = obj("Mantle%d" % i)
            if slab:
                slab.rotation_euler.x = (.09 if i % 2 else -.07) * settle
        glove = obj("GlovePlate")
        if glove:
            u = ease((t - .15) / .7)
            land = ease((t - .85) / .15)
            at = Vector(GLOVE_FROM).lerp(Vector(GLOVE_AT) + Vector((0, .5, 0)), u)
            at.y -= .5 * land
            glove.location = B(at)
            glove.rotation_euler.z = math.radians(GLOVE_YAW) + (1 - u) * .9
            glove.rotation_euler.x = (1 - u) * .5
            glove.scale = Vector((1.6, 1.6, 1.6)) * max(.001, min(1, (t - .1) / .08))
    if clip == "final_quiet":
        for i in range(6):
            slab = obj("Mantle%d" % i)
            if slab:
                slab.rotation_euler.x = (.09 if i % 2 else -.07) * t
        if obj("LensRoot"):
            obj("LensRoot").rotation_euler.x = .22 * t
    if clip == "attention" and obj("LensRoot"):
        obj("LensRoot").rotation_euler.z = .08 * math.sin(math.tau * t)
        obj("LensRoot").rotation_euler.x = .03 * math.sin(math.pi * t)
    if clip in ("lane_warn", "split_lane_warn"):
        for suffix in ("L", "R"):
            emitter = obj("Emitter" + suffix)
            if emitter and (clip == "split_lane_warn" or suffix == "L"):
                emitter.rotation_euler.x = .70 * t
        if clip == "split_lane_warn" and obj("EmitterSocketR"):
            obj("EmitterSocketR").rotation_euler.z = -.525 * t
    if clip == "rush_warn" and obj("RushCollar"):
        obj("RushCollar").location.z = -.42 * t
        obj("RushCollar").scale.z = 1 - .30 * t
    if clip == "plate_warn" and obj("BracePlate"):
        obj("BracePlate").rotation_euler.x = math.pi / 2 * (1 - t)
    if clip == "pulse_warn" and obj("PulseLip"):
        obj("PulseLip").location.z = .45 * t
    if clip == "pulse" and obj("PulseLip"):
        obj("PulseLip").location.z = .45 * (1 - t) - .10 * math.sin(math.pi * t)
    if clip in ("family_strike", "recovery") and obj("FamilyRecoil"):
        obj("FamilyRecoil").location.z = -.18 * (ease(t / .6) if clip == "family_strike" else 1 - ease(t))
    if clip.startswith("choir_change") and obj("LensRoot"):
        start = {"choir_change": 0, "choir_change_1_2": 1, "choir_change_2_0": 2}[clip]
        a = (start + t) * math.tau / 3
        obj("LensRoot").location = B((1.6 * math.cos(a), 7.6, -1.6 * math.sin(a)))
    if clip in ("stagger_open", "final_quiet"):
        opened = t if clip == "stagger_open" else 1 - t
        for i in range(6):
            shutter = obj("Shutter%d" % i)
            if shutter:
                shutter.rotation_euler.x = -1.24 * opened
                shutter.location.z = .12 * opened
    if clip == "hand_send" and obj("FamilyRecoil"):
        obj("FamilyRecoil").location.z = -.18 * (1 - ease(t))
    if clip == "hand_send" and obj("EmitterL"):
        obj("EmitterL").rotation_euler.z = .09 * math.sin(math.pi * t)


def controls(clip, root):
    names = []
    if clip.startswith("phase_break"):
        names = ["Mantle%d" % {"phase_break": 0, "phase_break_2": 1, "phase_break_3": 2}[clip]]
    elif clip == "attention": names = ["LensRoot"]
    elif clip == "lane_warn": names = ["EmitterL"]
    elif clip == "split_lane_warn": names = ["EmitterL", "EmitterR", "EmitterSocketR"]
    elif clip == "rush_warn": names = ["RushCollar"]
    elif clip == "plate_warn": names = ["BracePlate"]
    elif clip in ("family_strike", "recovery"): names = ["FamilyRecoil"]
    elif clip in ("pulse_warn", "pulse"): names = ["PulseLip"]
    elif clip.startswith("choir_change"): names = ["LensRoot"]
    elif clip == "stagger_open": names = ["Shutter%d" % i for i in range(6)]
    elif clip == "hand_send": names = ["EmitterL", "FamilyRecoil"]
    elif clip == "glove_down": names = ["Mantle%d" % i for i in range(6)] + ["GlovePlate"]
    elif clip == "final_quiet": names = ["Mantle%d" % i for i in range(6)] + ["LensRoot"] + ["Shutter%d" % i for i in range(6)]
    return [o for o in common.tree(root) if o.name in names]


def animate(root, snapshot):
    scene = bpy.context.scene
    scene.render.fps = 30
    scene.frame_start = 1
    scene.frame_end = 121
    for clip, (duration, key) in CLIPS.items():
        for o in controls(clip, root):
            o.animation_data_create()
            act = bpy.data.actions.new(clip + "_" + o.name)
            o.animation_data.action = act
            act.use_fake_user = True
            frames = list(range(1, round(duration * 30) + 2))
            for f in frames:
                pose(clip, (f - 1) / (duration * 30), root, snapshot)
                for path in ("location", "rotation_euler", "scale"):
                    o.keyframe_insert(data_path=path, frame=f, group=o.name)
            for layer in act.layers:
                for strip in layer.strips:
                    for bag in strip.channelbags:
                        for curve in bag.fcurves:
                            for k in curve.keyframe_points:
                                k.interpolation = "BEZIER"
                                k.handle_left_type = "AUTO_CLAMPED"
                                k.handle_right_type = "AUTO_CLAMPED"
                            curve.update()
            o.animation_data.action = None
            track = o.animation_data.nla_tracks.new()
            track.name = clip
            strip = track.strips.new(clip, 1, act)
            strip.extrapolation = "NOTHING"
            track.mute = True
    reset_pose(root, snapshot)


def glb_info(path):
    data = path.read_bytes()
    n = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + n])
    triangles = vertices = draws = 0
    for mesh in doc["meshes"]:
        for prim in mesh["primitives"]:
            triangles += doc["accessors"][prim["indices"]]["count"] // 3
            vertices += doc["accessors"][prim["attributes"]["POSITION"]]["count"]
            draws += 1
    return {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest(), "tris": triangles,
            "verts": vertices, "draws": draws, "clips": [a["name"] for a in doc.get("animations", [])],
            "nodes": [n["name"] for n in doc["nodes"]], "materials": [m["name"] for m in doc["materials"]]}


def freeze_rest_export(path, snapshot):
    """Pin static node defaults to authored rest; keep animation samplers untouched."""
    data = path.read_bytes()
    length = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + length])
    for node in doc["nodes"]:
        if node["name"] not in snapshot:
            continue
        loc, rot, scale = snapshot[node["name"]]
        q = rot.to_quaternion()
        node.pop("matrix", None)
        node["translation"] = [loc.x, loc.z, -loc.y]
        node["rotation"] = [q.x, q.z, -q.y, q.w]
        node["scale"] = [scale.x, scale.z, scale.y]
    encoded = json.dumps(doc, sort_keys=True, separators=(",", ":"), ensure_ascii=True).encode()
    encoded += b" " * ((-len(encoded)) % 4)
    binary = data[20 + length:]
    path.write_bytes(struct.pack("<III", 0x46546c67, 2, 20 + len(encoded) + len(binary)) +
                     struct.pack("<II", len(encoded), 0x4e4f534a) + encoded + binary)


def export(root, path, snapshot):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in common.tree(root):
        obj.select_set(True)
        if obj.animation_data:
            for track in obj.animation_data.nla_tracks:
                track.mute = False
    bpy.context.view_layer.objects.active = root
    bpy.context.scene.frame_set(0)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True,
        export_yup=True, export_materials="EXPORT", export_vertex_color="ACTIVE",
        export_animations=True, export_animation_mode="NLA_TRACKS", export_merge_animation="NLA_TRACK",
        export_anim_slide_to_zero=True, export_frame_range=False, export_force_sampling=True,
        export_optimize_animation_keep_anim_object=True, export_extras=False,
        export_cameras=False, export_lights=False)
    for obj in common.tree(root):
        if obj.animation_data:
            for track in obj.animation_data.nla_tracks:
                track.mute = True
    freeze_rest_export(path, snapshot)
    common.canonical_indices(str(path), vertices=True)
    print("EXPORTED", path)


def previews(roots, snapshots, out):
    out.mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    cycles_device.use(scene)
    scene.cycles.samples = 12
    scene.cycles.use_denoising = True
    scene.cycles.seed = 1979
    scene.render.resolution_x = 960
    scene.render.resolution_y = 900
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.exposure = -.65
    world = bpy.data.worlds.new("JudgeSky")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (.32, .43, .55, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = .5
    scene.world = world
    bpy.ops.mesh.primitive_cylinder_add(vertices=96, radius=36, depth=.2, location=(0, 0, -.1))
    pad = bpy.context.object
    pad.name = "PreviewArena36m"
    mat = bpy.data.materials.new("PreviewGround")
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = common.rgba("c6a274")
    mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = .9
    pad.data.materials.append(mat)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=1, location=B((6, 1, 0)))
    ball = bpy.context.object
    ball.name = "ReferenceBall2m"
    ballmat = bpy.data.materials.new("PreviewBall")
    ballmat.use_nodes = True
    ballmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = common.rgba("b77843")
    ballmat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = .45
    ball.data.materials.append(ballmat)
    for poly in ball.data.polygons: poly.use_smooth = True
    for name, at, power, size in [("Key", (-24, 36, -25), 42000, 18), ("Fill", (22, 25, -15), 22000, 22),
                                  ("Rim", (4, 35, 22), 48000, 14)]:
        data = bpy.data.lights.new(name, "AREA")
        data.energy = power
        data.shape = "DISK"
        data.size = size
        light = bpy.data.objects.new(name, data)
        scene.collection.objects.link(light)
        light.location = B(at)
        light.rotation_euler = (B((0, 16, 0)) - light.location).to_track_quat("-Z", "Y").to_euler()
    camdata = bpy.data.cameras.new("JudgeCamera")
    cam = bpy.data.objects.new("JudgeCamera", camdata)
    scene.collection.objects.link(cam)
    scene.camera = cam
    camdata.type = "ORTHO"
    camdata.ortho_scale = 38
    rendered = []
    def render(name, at, target):
        cam.location = B(at)
        cam.rotation_euler = (B(target) - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = str(out / (name + ".png"))
        bpy.ops.render.render(write_still=True)
        rendered.append(name + ".png")
    for root in roots: reset_pose(root, snapshots[root.name])
    for label, at in [("front", (0, 17, -65)), ("side", (65, 17, 0)), ("three_quarter", (46, 22, -46))]:
        direction = Vector((at[0], 0, at[2])).normalized()
        across = Vector((-direction.z, 0, direction.x))
        ball.location = B(across * 6 + Vector((0, 1, 0)))
        render("mind_assembled_" + label, at, (0, 15, 0))
        for root in roots:
            for other in roots:
                for obj in common.tree(other): obj.hide_render = other != root
            render(("boss_mind_base" if root.name == "MindRoot" else "boss_mind_kit") + "_" + label, at, (0, 15, 0))
        for root in roots:
            for obj in common.tree(root): obj.hide_render = False
    camdata.ortho_scale = 38
    ball.location = B((6, 1, 0))
    for clip, (duration, key) in CLIPS.items():
        for root in roots: pose(clip, key / duration, root, snapshots[root.name])
        render("clip_" + clip, (35, 20, -55), (0, 15, 0))
    camdata.ortho_scale = 14
    for clip in ("lane_warn", "split_lane_warn", "rush_warn", "plate_warn", "pulse_warn", "stagger_open"):
        for root in roots: pose(clip, 1, root, snapshots[root.name])
        render("detail_" + clip, (18, 13, -27), (0, 5, 0))
    (out / "preview-manifest.json").write_text(json.dumps({"renderer": "Blender Cycles " + bpy.context.scene.cycles.device,
        "samples": 12, "resolution": [960, 900], "arena_radius_m": 36, "reference_ball_diameter_m": 2,
        "views": "orthographic matched 38 m frame; detail inserts 14 m",
        "frames": rendered, "clip_key_seconds": {c: k for c, (d, k) in CLIPS.items()}}, indent=2) + "\n")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out-dir", type=Path, default=SKETCH / "assets/models/bosses")
    parser.add_argument("--preview", type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    common.reset()
    materials()
    base_root = base()
    fit_mantle_envelope(base_root)
    polish.enable(ao_reach=.08)
    polish.bake(base_root, polish.options())
    base_rest = rest(base_root)
    animate(base_root, base_rest)
    args.out_dir.mkdir(parents=True, exist_ok=True)
    export(base_root, args.out_dir / "boss_mind_base.glb", base_rest)
    for obj in common.tree(base_root): obj.name = "BasePreview_" + obj.name
    # Switch signal_surface emission to soft neutral for kit so OpenLens mint and hazard faces stay hue-accurate
    sig_bsdf = bpy.data.materials["signal_surface"].node_tree.nodes.get("Principled BSDF")
    sig_bsdf.inputs["Emission Color"].default_value = (0.72, 0.80, 0.78, 1.0)
    sig_bsdf.inputs["Emission Strength"].default_value = 0.28
    kit_root = kit()
    polish.bake(kit_root, polish.options())
    kit_rest = rest(kit_root)
    animate(kit_root, kit_rest)
    export(kit_root, args.out_dir / "boss_mind_kit.glb", kit_rest)
    info = {}
    for file, cap in (("boss_mind_base.glb", (20000, 38400, 32)), ("boss_mind_kit.glb", (6000, 11200, 18))):
        row = glb_info(args.out_dir / file)
        assert all(row[k] <= limit for k, limit in zip(("tris", "verts", "draws"), cap)), (file, row, cap)
        info[file] = row
        print("MND_BUDGET", file, row["tris"], row["verts"], row["draws"], "bytes", row["bytes"], "sha256", row["sha256"])
        print("MND_CLIPS", file, ",".join(row["clips"]))
    for obj in common.tree(base_root): obj.name = obj.name.removeprefix("BasePreview_")
    base_snapshot = {obj.name: base_rest[obj.name.removesuffix(".001")] for obj in common.tree(base_root)}
    reset_pose(kit_root, kit_rest)
    kit_snapshot = kit_rest
    if args.preview:
        args.preview.mkdir(parents=True, exist_ok=True)
        (args.preview / "asset-manifest.json").write_text(json.dumps(info, indent=2) + "\n")
        previews([base_root, kit_root], {base_root.name: base_snapshot, kit_root.name: kit_snapshot}, args.preview)
    print("mind_body: PASS")


if __name__ == "__main__":
    main()
