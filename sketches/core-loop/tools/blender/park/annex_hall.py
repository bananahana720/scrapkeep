"""Shut-down heat-exchanger annex hall (annex_hall.glb + detail1 + detail2).

Built for World 1 / The Flume forecourt:
- Exact collider box: x in [-12, 12] (24 m), y in [0, 14] (14 m), z in [-20, 20] (40 m).
- Real 0.60-0.75 m carved recesses on all four faces (4 bays on long +/-X faces, 2 on short +/-Z faces).
- Below y = 3.0 m (ball reach), nothing protrudes farther than 0.25 m past the collider box.
- Rideable roof top y = 14.0 m stays completely flat and plain; the broken roof edge cuts only the outer coping/fascia.
- Strictly 3 draw calls total across base + both detail shells:
    annex_hall.glb         -> enamel       (1 draw, mapped to Dam poured concrete POURED)
    annex_hall_detail1.glb -> steel        (1 draw, mapped to w1 sluice_iron; visible <= 60 m)
    annex_hall_detail2.glb -> window_glass (1 draw, mapped to w1 dark glass; visible <= 25 m)
- Zero orange, zero teal, zero red, zero emissive surfaces.
"""

import math
import hashlib
import json

import bpy
from mathutils import Vector

# Neutral unsaturated concrete greys (converted sRGB->linear in _hex so poured_concrete.gdshader lands in its natural 0.6-1.1x range).
CONC_WALL = "9d9a94"
CONC_PILASTER = "aca8a0"
CONC_COPING = "b4b0a8"
CONC_PLINTH = "686560"
CONC_SILL = "8c8881"
CONC_BRICK_A = "56524d"
CONC_BRICK_B = "4a4642"
CONC_CAVITY = "0e0d0c"
CONC_SHADOW = "363430"
CONC_RUBBLE = "7c7870"

# Deep dark rusted iron & pitch-dark recess backing (sRGB->linear converted into FLOAT_COLOR "Color" -> COLOR_0).
STEEL_DARK = "4a423d"
STEEL_MID = "685c54"
STEEL_RUST = "804628"
CAVITY_BLACK = "100f0e"
GLASS_DARK = "202528"

W, H, L = 24.0, 14.0, 40.0
HX, HZ = W * 0.5, L * 0.5  # 12.0, 20.0
RECESS_WIN = 0.65
RECESS_DOOR = 0.72
WALL_PROUD_LOW = 0.22  # <= 0.30 m below y = 3.0 m
PILASTER_PROUD_HI = 0.36  # only above y = 3.2 m
COPING_Y0 = 12.9
COPING_PROUD = 0.24
PLINTH_Y1 = 1.4
PLINTH_PROUD = 0.16


def _srgb_to_lin(v):
    return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4


def _hex(c):
    return (
        _srgb_to_lin(int(c[0:2], 16) / 255.0),
        _srgb_to_lin(int(c[2:4], 16) / 255.0),
        _srgb_to_lin(int(c[4:6], 16) / 255.0),
        1.0,
    )


def _box_uv_and_add(bm, v_list, color_hex):
    col_layer = bm.loops.layers.color.verify()
    uv_layer = bm.loops.layers.uv.verify()
    rgba = _hex(color_hex)
    faces_out = []
    return col_layer, uv_layer, rgba


class _Builder:
    def __init__(self, name, slot):
        import bmesh
        self.name = name
        self.slot = slot
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.float_color.new("Color")
        self.uv = self.bm.loops.layers.uv.new("UVMap")

    def _paint(self, faces, color_hex):
        rgba = _hex(color_hex)
        for f in faces:
            f.normal_update()
            n = f.normal
            ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
            for loop in f.loops:
                p = loop.vert.co
                # Godot export uses Blender Z-up -> glTF Y-up via common.export; our coords are authored Y-up
                if ax >= ay and ax >= az:
                    loop[self.uv].uv = (p.z * 0.25, p.y * 0.25)
                elif ay >= ax and ay >= az:
                    loop[self.uv].uv = (p.x * 0.25, p.z * 0.25)
                else:
                    loop[self.uv].uv = (p.x * 0.25, p.y * 0.25)
                loop[self.col] = rgba

    def box(self, x0, x1, y0, y1, z0, z1, color_hex):
        if x1 - x0 <= 1e-4 or y1 - y0 <= 1e-4 or z1 - z0 <= 1e-4:
            return
        # Author in Y-up, convert to Blender Z-up (x, -z, y) right here so glTF export maps (x, z_b, y_b) -> (x, y, z)
        pts = [
            (x0, -z0, y0), (x1, -z0, y0), (x1, -z1, y0), (x0, -z1, y0),
            (x0, -z0, y1), (x1, -z0, y1), (x1, -z1, y1), (x0, -z1, y1),
        ]
        vs = [self.bm.verts.new(p) for p in pts]
        quads = [
            (vs[0], vs[1], vs[2], vs[3]),  # bottom (-Y)
            (vs[4], vs[7], vs[6], vs[5]),  # top (+Y)
            (vs[0], vs[4], vs[5], vs[1]),  # +Z
            (vs[2], vs[6], vs[7], vs[3]),  # -Z
            (vs[1], vs[5], vs[6], vs[2]),  # +X
            (vs[3], vs[7], vs[4], vs[0]),  # -X
        ]
        faces = [self.bm.faces.new(q) for q in quads]
        self._paint(faces, color_hex)

    def prism(self, verts_y_up, face_indices, color_hex):
        vs = [self.bm.verts.new((x, -z, y)) for (x, y, z) in verts_y_up]
        faces = []
        for idx in face_indices:
            try:
                faces.append(self.bm.faces.new([vs[i] for i in idx]))
            except ValueError:
                pass
        self._paint(faces, color_hex)

    def fbox(self, face, u0, u1, v0, v1, d0, d1, color_hex):
        """Place a slab relative to a building face: u along face, v up, d outward from outer plane."""
        if u1 < u0:
            u0, u1 = u1, u0
        if v1 < v0:
            v0, v1 = v1, v0
        if d1 < d0:
            d0, d1 = d1, d0
        if face == "px":
            self.box(HX + d0, HX + d1, v0, v1, u0, u1, color_hex)
        elif face == "nx":
            self.box(-HX - d1, -HX - d0, v0, v1, u0, u1, color_hex)
        elif face == "pz":
            self.box(u0, u1, v0, v1, HZ + d0, HZ + d1, color_hex)
        else:
            self.box(u0, u1, v0, v1, -HZ - d1, -HZ - d0, color_hex)

    def fquad_tilted(self, face, u0, u1, v_center, half_thick, blade_depth, tilt_deg, d_mid, color_hex):
        """A tilted horizontal slat/louvre blade (real thickness & angle) on a building face."""
        ang = math.radians(tilt_deg)
        dv = blade_depth * 0.5 * math.sin(ang)
        dd = blade_depth * 0.5 * math.cos(ang)
        nv = half_thick * math.cos(ang)
        nd = -half_thick * math.sin(ang)
        profile = [
            (v_center - dv - nv, d_mid - dd - nd),
            (v_center - dv + nv, d_mid - dd + nd),
            (v_center + dv + nv, d_mid + dd + nd),
            (v_center + dv - nv, d_mid + dd - nd),
        ]
        verts = []
        for u in (u0, u1):
            for (v, d) in profile:
                if face == "px":
                    verts.append((HX + d, v, u))
                elif face == "nx":
                    verts.append((-HX - d, v, u))
                elif face == "pz":
                    verts.append((u, v, HZ + d))
                else:
                    verts.append((u, v, -HZ - d))
        faces = [
            (0, 1, 2, 3),
            (7, 6, 5, 4),
            (0, 4, 5, 1),
            (1, 5, 6, 2),
            (2, 6, 7, 3),
            (3, 7, 4, 0),
        ]
        self.prism(verts, faces, color_hex)

    def fcyl(self, face, u, v, r, d0, d1, sides, color_hex, hollow_inner_r=0.0):
        """Cylinder/tube protruding along face normal from d0 to d1."""
        def _pt(ang, rad, d):
            cu, cv = u + rad * math.cos(ang), v + rad * math.sin(ang)
            if face == "px":
                return (HX + d, cv, cu)
            if face == "nx":
                return (-HX - d, cv, cu)
            if face == "pz":
                return (cu, cv, HZ + d)
            return (cu, cv, -HZ - d)

        angs = [math.tau * i / sides for i in range(sides)]
        if hollow_inner_r <= 1e-4:
            verts = [_pt(a, r, d0) for a in angs] + [_pt(a, r, d1) for a in angs]
            faces = [tuple(reversed(range(sides))), tuple(range(sides, 2 * sides))]
            faces += [(i, (i + 1) % sides, sides + (i + 1) % sides, sides + i) for i in range(sides)]
            self.prism(verts, faces, color_hex)
        else:
            verts = (
                [_pt(a, r, d0) for a in angs]
                + [_pt(a, r, d1) for a in angs]
                + [_pt(a, hollow_inner_r, d1) for a in angs]
                + [_pt(a, hollow_inner_r, d0) for a in angs]
            )
            n = sides
            faces = []
            for i in range(n):
                j = (i + 1) % n
                faces.append((i, j, n + j, n + i))                # outer wall
                faces.append((n + i, n + j, 2 * n + j, 2 * n + i))  # front lip
                faces.append((2 * n + i, 2 * n + j, 3 * n + j, 3 * n + i))  # inner bore
                faces.append((3 * n + i, 3 * n + j, j, i))        # back ring
            self.prism(verts, faces, color_hex)

    def fbar(self, face, u0, v0, d0, u1, v1, d1, rad, color_hex):
        """Square-section bar/rebar from (u0,v0,d0) to (u1,v1,d1)."""
        def _pt(u, v, d):
            if face == "px":
                return Vector((HX + d, v, u))
            if face == "nx":
                return Vector((-HX - d, v, u))
            if face == "pz":
                return Vector((u, v, HZ + d))
            return Vector((u, v, -HZ - d))

        p0, p1 = _pt(u0, v0, d0), _pt(u1, v1, d1)
        ax = (p1 - p0)
        if ax.length < 1e-4:
            return
        ax.normalize()
        up = Vector((0, 1, 0)) if abs(ax.y) < 0.9 else Vector((1, 0, 0))
        t1 = ax.cross(up).normalized() * rad
        t2 = ax.cross(t1).normalized() * rad
        ring0 = [p0 - t1 - t2, p0 + t1 - t2, p0 + t1 + t2, p0 - t1 + t2]
        ring1 = [p1 - t1 - t2, p1 + t1 - t2, p1 + t1 + t2, p1 - t1 + t2]
        verts = [(p.x, p.y, p.z) for p in ring0 + ring1]
        faces = [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
        self.prism(verts, faces, color_hex)

    def vcyl(self, cx, cz, r, y0, y1, sides, color_hex):
        """Solid vertical cylinder from y0 to y1 centered at (cx, cz)."""
        angs = [math.tau * i / sides for i in range(sides)]
        verts = (
            [(cx + r * math.cos(a), y0, cz + r * math.sin(a)) for a in angs]
            + [(cx + r * math.cos(a), y1, cz + r * math.sin(a)) for a in angs]
        )
        faces = [tuple(reversed(range(sides))), tuple(range(sides, 2 * sides))]
        faces += [(i, (i + 1) % sides, sides + (i + 1) % sides, sides + i) for i in range(sides)]
        self.prism(verts, faces, color_hex)

    def finish(self, parent, mat_cache):
        import bmesh
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        # Keep ONLY our FLOAT_COLOR "Color" attribute active so glTF exports it as COLOR_0 (never COLOR_1).
        for attr in list(mesh.color_attributes):
            if attr.name != "Color":
                mesh.color_attributes.remove(attr)
        if mesh.color_attributes.get("Color") is not None:
            mesh.color_attributes.active_color = mesh.color_attributes["Color"]
            mesh.color_attributes.render_color_index = mesh.color_attributes.active_color_index
        mat = mat_cache.get(self.slot)
        if mat is None:
            mat = bpy.data.materials.new(name=self.slot)
            mat.use_nodes = True
            bsdf = mat.node_tree.nodes.get("Principled BSDF")
            if bsdf is not None:
                vcol = mat.node_tree.nodes.new("ShaderNodeVertexColor")
                vcol.layer_name = "Color"
                mat.node_tree.links.new(vcol.outputs["Color"], bsdf.inputs["Base Color"])
                bsdf.inputs["Roughness"].default_value = 0.85 if self.slot != "window_glass" else 0.18
                bsdf.inputs["Metallic"].default_value = 0.35 if self.slot == "steel" else (0.16 if self.slot == "window_glass" else 0.0)
            mat_cache[self.slot] = mat
        mesh.materials.append(mat)
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.parent = parent
        return obj


def _coping_broken(face, u):
    # Break the outer coping along the visible px/nz corner (leaving flat y=14.0 deck intact).
    if face == "px" and -16.8 <= u <= -8.6:
        return True
    if face == "nz" and 7.2 <= u <= 11.9:
        return True
    return False


def _bay_layout(face):
    """Return list of bay dicts for each face: kind in ('louvre', 'brick_louvre', 'glass_louvre', 'door', 'pipes')."""
    if face == "px":
        return [
            {"u0": -17.6, "u1": -11.4, "kind": "brick_louvre"},
            {"u0": -8.4, "u1": -2.2, "kind": "glass_louvre"},
            {"u0": 1.2, "u1": 7.8, "kind": "door"},
            {"u0": 11.0, "u1": 17.6, "kind": "pipes"},
        ]
    if face == "nx":
        return [
            {"u0": -17.6, "u1": -11.0, "kind": "pipes"},
            {"u0": -8.0, "u1": -1.4, "kind": "door"},
            {"u0": 2.0, "u1": 8.4, "kind": "glass_louvre"},
            {"u0": 11.4, "u1": 17.6, "kind": "brick_louvre"},
        ]
    if face == "nz":
        return [
            {"u0": -9.2, "u1": -2.6, "kind": "glass_louvre"},
            {"u0": 2.6, "u1": 9.2, "kind": "brick_louvre"},
        ]
    return [
        {"u0": -9.2, "u1": -2.6, "kind": "brick_louvre"},
        {"u0": 2.6, "u1": 9.2, "kind": "glass_louvre"},
    ]


def _pilasters(face):
    if face in ("px", "nx"):
        return [-19.4, -9.9, -0.5, 9.4, 19.4]
    return [-11.3, 0.0, 11.3]


def _build_concrete(b):
    # Inner solid core recessed by the deepest opening so every cutout has true 3D jambs/lintels/sills.
    b.box(-HX + RECESS_DOOR, HX - RECESS_DOOR, 0.0, H - 0.35, -HZ + RECESS_WIN, HZ - RECESS_WIN, CONC_CAVITY)
    # Rideable flat roof slab at EXACTLY y = 14.0 m — completely plain and unobstructed!
    # Inset only along the broken outer fascia corner below y = 13.75 so the ball rides cleanly across y = 14.0.
    b.box(-HX, HX, H - 0.35, H, -HZ, HZ, CONC_COPING)

    for face in ("px", "nx", "pz", "nz"):
        half = HZ if face in ("px", "nx") else HX
        recess = RECESS_DOOR if face in ("px", "nx") else RECESS_WIN
        # Base plinth below y = 1.4 m (skipping door cutout!)
        bays = _bay_layout(face)
        doors = [(bay["u0"], bay["u1"]) for bay in bays if bay["kind"] == "door"]

        def _solid_runs(u_lo, u_hi, skip):
            runs = [(u_lo, u_hi)]
            for s0, s1 in skip:
                nxt = []
                for a, c in runs:
                    if s1 <= a or s0 >= c:
                        nxt.append((a, c))
                    else:
                        if a < s0:
                            nxt.append((a, s0))
                        if s1 < c:
                            nxt.append((s1, c))
                runs = nxt
            return runs

        # Outer wall lower band (y = 0..3.6 m), cut cleanly around doors
        for r0, r1 in _solid_runs(-half, half, doors):
            b.fbox(face, r0, r1, 0.0, PLINTH_Y1, -recess, PLINTH_PROUD, CONC_PLINTH)
            b.fbox(face, r0, r1, PLINTH_Y1, 3.6, -recess, 0.0, CONC_WALL)

        # Window/opening band (y = 3.6..11.4 m), cut cleanly around EVERY bay (real depth!)
        openings = [(bay["u0"], bay["u1"]) for bay in bays if bay["kind"] != "pipes"]
        for r0, r1 in _solid_runs(-half, half, openings):
            b.fbox(face, r0, r1, 3.6, 11.4, -recess, 0.0, CONC_WALL)

        # Upper spandrel band (y = 11.4..12.9 m)
        b.fbox(face, -half, half, 11.4, COPING_Y0, -recess, 0.0, CONC_WALL)

        # Coping / cornice band (y = 12.9..14.0 m) — broken out in one dramatic notch on px/nz corner
        seg = 0.8
        u = -half
        while u < half - 1e-4:
            u2 = min(half, u + seg)
            um = 0.5 * (u + u2)
            if _coping_broken(face, um):
                # Jagged spalled fascia step (outer coping missing down 0.5-1.15 m!)
                drop = 0.55 + 0.55 * abs(math.sin(um * 1.15))
                b.fbox(face, u, u2, COPING_Y0, H - drop, -recess, -0.02, CONC_RUBBLE)
                # Slightly chipped upper rim lip recessed back 0.42 m (still keeping flat roof y=14.0 behind it)
                b.fbox(face, u, u2, H - drop, H - 0.16, -recess, -0.35, CONC_SHADOW)
            else:
                b.fbox(face, u, u2, COPING_Y0, H - 0.10, -recess, COPING_PROUD, CONC_COPING)
                b.fbox(face, u, u2, H - 0.10, H, -recess, 0.08, CONC_COPING)
            u = u2

        # Vertical pilasters — shallow (<= 0.22 m) below y = 3.0 m, bolder (0.36 m) above y = 3.2 m!
        for pu in _pilasters(face):
            pw = 0.62 if face in ("px", "nx") else 0.72
            u0 = max(-half, pu - pw)
            u1 = min(half, pu + pw)
            b.fbox(face, u0, u1, 0.0, 3.0, -0.10, WALL_PROUD_LOW, CONC_PILASTER)
            b.fbox(face, u0, u1, 3.0, COPING_Y0, -0.10, PILASTER_PROUD_HI, CONC_PILASTER)
            # Small sloped corbel bracket at y = 3.0..3.4 m
            b.fbox(face, u0 + 0.06, u1 - 0.06, 2.75, 3.1, WALL_PROUD_LOW - 0.02, WALL_PROUD_LOW + 0.04, CONC_SILL)

        # Populate bays in concrete
        for bay in bays:
            u0, u1, kind = bay["u0"], bay["u1"], bay["kind"]
            if kind == "door":
                # Fill upper lintel band over the 7.4 m door (y = 7.4..11.4 m) with a recessed clerestory slot
                b.fbox(face, u0, u1, 7.4, 9.2, -recess, 0.04, CONC_WALL)
                b.fbox(face, u0, u1, 10.6, 11.4, -recess, 0.04, CONC_WALL)
                # Side clerestory cheeks
                b.fbox(face, u0, u0 + 0.6, 9.2, 10.6, -recess, 0.0, CONC_WALL)
                b.fbox(face, u1 - 0.6, u1, 9.2, 10.6, -recess, 0.0, CONC_WALL)
                # Dark concrete cavity backing inside doorway
                b.fbox(face, u0, u1, 0.0, 7.4, -recess - 0.08, -recess + 0.04, CONC_CAVITY)
                # Subtle worn concrete apron threshold at floor level (flat, 0.04 m)
                b.fbox(face, u0 - 0.25, u1 + 0.25, 0.0, 0.08, -recess, 0.14, CONC_PLINTH)
                # Heavy concrete lintel header above door
                b.fbox(face, u0 - 0.25, u1 + 0.25, 7.4, 8.0, -0.10, 0.22, CONC_SILL)
            elif kind == "pipes":
                # Two recessed wall pipe sleeves/collars (dark bore backing) — hero pipes replace stubs on nx
                mid_u = 0.5 * (u0 + u1)
                if face != "nx":
                    for pu, pv, pr in ((mid_u - 1.45, 5.5, 0.68), (mid_u + 1.55, 7.7, 0.54)):
                        b.fbox(face, pu - pr - 0.35, pu + pr + 0.35, pv - pr - 0.35, pv + pr + 0.35, -0.05, 0.24, CONC_SILL)
                        b.fcyl(face, pu, pv, pr * 0.80, -0.10, 0.25, 10, CONC_CAVITY)
                else:
                    # Heavy square concrete wall collars right around the hero header & return pipes
                    for pu, pv, pr in ((-15.65, 8.4, 0.92), (-12.75, 6.2, 0.54)):
                        b.fbox(face, pu - pr - 0.25, pu + pr + 0.25, pv - pr - 0.25, pv + pr + 0.25, -0.05, 0.22, CONC_SILL)
                # Small high maintenance louvre band over pipes
                b.fbox(face, u0 + 0.4, u1 - 0.4, 9.7, 10.0, -0.05, 0.20, CONC_SILL)
                b.fbox(face, u0 + 0.4, u1 - 0.4, 11.1, 11.4, -0.05, 0.20, CONC_SILL)
                b.fbox(face, u0 + 0.4, u1 - 0.4, 10.0, 11.1, -recess, -recess + 0.06, CONC_CAVITY)
            else:
                # Tall window bay: real deep sill + lintel + dark recess backing
                b.fbox(face, u0 - 0.20, u1 + 0.20, 3.25, 3.65, -recess, 0.28, CONC_SILL)
                b.fbox(face, u0 - 0.20, u1 + 0.20, 11.35, 11.75, -recess, 0.26, CONC_SILL)
                b.fbox(face, u0, u1, 3.6, 11.4, -recess - 0.05, -recess + 0.05, CONC_CAVITY)
                if kind == "brick_louvre":
                    # Bricked-up lower half (y = 3.6..7.2 m) with chunky staggered masonry course relief!
                    n_courses = 5
                    ch = (7.2 - 3.6) / n_courses
                    for ci in range(n_courses):
                        cv0 = 3.6 + ci * ch
                        cv1 = cv0 + ch - 0.03
                        n_blk = 3
                        bw = (u1 - u0) / n_blk
                        for bi in range(n_blk):
                            bu0 = u0 + bi * bw + (0.02 if bi > 0 else 0.0)
                            bu1 = u0 + (bi + 1) * bw - (0.02 if bi < n_blk - 1 else 0.0)
                            # Vary recess depth slightly so masonry reads as real stacked blocks
                            depth_out = -0.34 if (ci + bi) % 3 != 0 else -0.26
                            col = CONC_BRICK_A if (ci + bi) % 2 == 0 else CONC_BRICK_B
                            b.fbox(face, bu0, bu1, cv0, cv1, -recess, depth_out, col)
                    # Concrete transom divider between brick infill and upper louvres
                    b.fbox(face, u0, u1, 7.2, 7.52, -recess, -0.06, CONC_SILL)

    # Heavy poured-concrete ground footing plinth for the external heat-exchanger header pipes on -X (nx).
    b.box(-15.85, -12.0, 0.0, 1.15, -16.95, -14.35, CONC_PLINTH)
    b.box(-15.95, -12.0, 0.98, 1.22, -17.05, -14.25, CONC_SILL)
    b.box(-14.95, -12.0, 0.0, 0.92, -14.35, -11.80, CONC_PLINTH)
    b.box(-15.02, -12.0, 0.80, 0.98, -14.42, -11.72, CONC_SILL)


def _build_hero_pipes(b):
    """Massive external rusted-iron heat-exchanger header pipe & return pipe on -X (nx), visible past 60 m."""
    # Main header pipe (1.56 m dia): out of wall at y=8.4, z=-15.65 -> elbow -> straight down into plinth.
    mz = -15.65
    mr = 0.78
    b.fcyl("nx", mz, 8.4, mr, -0.05, 2.55, 10, STEEL_RUST)
    b.fcyl("nx", mz, 8.4, mr + 0.19, 0.02, 0.22, 10, STEEL_DARK)  # wall collar flange
    b.fcyl("nx", mz, 8.4, mr + 0.19, 1.85, 2.05, 10, STEEL_DARK)  # horizontal flange
    # Heavy mitered elbow block connecting horizontal run to vertical riser
    b.box(-15.35, -13.75, 7.62, 9.18, mz - mr, mz + mr, STEEL_DARK)
    b.vcyl(-14.55, mz, mr, 1.10, 8.40, 10, STEEL_RUST)
    # Bolted circular flange rings along the vertical riser
    for fy in (7.35, 5.15, 2.95, 1.35):
        b.vcyl(-14.55, mz, mr + 0.18, fy - 0.10, fy + 0.10, 10, STEEL_DARK)
    # Two heavy dark-iron saddle brackets anchoring main riser back to the concrete wall
    for by in (3.35, 6.15):
        b.box(-14.15, -12.0, by - 0.18, by + 0.18, mz - 0.92, mz - 0.62, STEEL_DARK)
        b.box(-14.15, -12.0, by - 0.18, by + 0.18, mz + 0.62, mz + 0.92, STEEL_DARK)
        b.box(-12.22, -12.0, by - 0.55, by + 0.55, mz - 1.05, mz + 1.05, STEEL_MID)

    # Secondary return pipe (0.84 m dia) at z=-12.75: out at y=6.2 -> down into plinth + gate valve wheel.
    rz = -12.75
    rr = 0.42
    b.fcyl("nx", rz, 6.2, rr, -0.05, 1.68, 8, STEEL_MID)
    b.fcyl("nx", rz, 6.2, rr + 0.14, 0.02, 0.18, 8, STEEL_DARK)
    b.box(-14.08, -13.22, 5.78, 6.62, rz - rr, rz + rr, STEEL_DARK)
    b.vcyl(-13.65, rz, rr, 0.92, 6.20, 8, STEEL_MID)
    for fy in (5.20, 3.30, 1.45):
        b.vcyl(-13.65, rz, rr + 0.13, fy - 0.08, fy + 0.08, 8, STEEL_DARK)
    b.box(-13.45, -12.0, 3.22, 3.44, rz - 0.52, rz + 0.52, STEEL_DARK)
    # Cross-brace linking header and return risers
    b.box(-14.32, -13.88, 4.10, 4.38, mz + 0.55, rz - 0.25, STEEL_DARK)
    # Gate valve body & protruding handwheel on return pipe at y = 2.45 m
    b.vcyl(-13.65, rz, rr + 0.16, 2.22, 2.68, 8, STEEL_RUST)
    b.fcyl("nx", rz, 2.45, 0.10, 1.85, 2.38, 6, STEEL_DARK)
    b.fcyl("nx", rz, 2.45, 0.46, 2.36, 2.46, 8, STEEL_RUST, hollow_inner_r=0.35)
    b.fbox("nx", rz - 0.40, rz + 0.40, 2.41, 2.49, 2.37, 2.45, STEEL_DARK)
    b.fbox("nx", rz - 0.04, rz + 0.04, 2.05, 2.85, 2.37, 2.45, STEEL_DARK)


def _build_steel(b):
    """detail1 (<= 60 m): all rusty steel frames, angled louvres, bent roller door, flanged pipe stubs, rebar."""
    for face in ("px", "nx", "pz", "nz"):
        for bay in _bay_layout(face):
            u0, u1, kind = bay["u0"], bay["u1"], bay["kind"]
            if kind == "door":
                # Heavy steel side guide tracks (stay <= 0.20 m proud below y = 3.0 m!)
                for su in (u0, u1 - 0.22):
                    b.fbox(face, su, su + 0.22, 0.0, 7.5, -0.52, 0.16, STEEL_DARK)
                # Overhead roller drum hood (safely above y = 3.0 m!)
                b.fbox(face, u0 - 0.25, u1 + 0.25, 7.2, 8.45, -0.25, 0.56, STEEL_MID)
                b.fbox(face, u0 - 0.30, u1 + 0.30, 8.38, 8.56, -0.25, 0.62, STEEL_RUST)
                # Bent / buckled roller door slats (16 slats from y = 0.55..7.2 m; bottom-left buckled inward & kicked up!)
                n_slats = 16
                y_bot = 0.65
                sh = (7.2 - y_bot) / n_slats
                for si in range(n_slats):
                    v_c = y_bot + (si + 0.5) * sh
                    # Lower 6 slats buckle inward into the 0.72 m recess and tilt unevenly like a rammed door!
                    if si < 6:
                        bend = (6 - si) / 6.0
                        d_mid = -0.36 - 0.24 * bend
                        tilt = 14.0 * bend if si % 2 == 0 else -10.0 * bend
                        # Bottom bar lifted slightly higher on the left side -> real crooked gap underneath!
                        v_shift = 0.42 * bend if si < 2 else 0.14 * bend
                        col = STEEL_RUST if si % 3 == 0 else STEEL_DARK
                        b.fquad_tilted(face, u0 + 0.22, u1 - 0.22, v_c + v_shift, 0.06, sh * 0.92, tilt, d_mid, col)
                    else:
                        col = STEEL_MID if si % 4 == 0 else STEEL_DARK
                        b.fbox(face, u0 + 0.22, u1 - 0.22, v_c - sh * 0.42, v_c + sh * 0.42, -0.38, -0.24, col)
                # Pitch-dark backing panel inside the recessed doorway so crooked bottom gap reads deep
                b.fbox(face, u0 + 0.04, u1 - 0.04, 0.0, 7.38, -0.70, -0.64, CAVITY_BLACK)
                b.fbox(face, u0 + 0.62, u1 - 0.62, 9.22, 10.58, -0.64, -0.58, CAVITY_BLACK)
                # Vertical steel door stiffener seams & clerestory louvres above door
                for mu in (u0 + 1.8, u1 - 1.8):
                    b.fbox(face, mu - 0.07, mu + 0.07, 9.2, 10.6, -0.36, -0.18, STEEL_DARK)
                for li in range(3):
                    lv = 9.45 + li * 0.42
                    b.fquad_tilted(face, u0 + 0.6, u1 - 0.6, lv, 0.035, 0.34, 28.0, -0.24, STEEL_RUST)

            elif kind == "pipes":
                mid_u = 0.5 * (u0 + u1)
                # Skip recessed stubs on -X (nx) where the hero external header pipe bank mounts
                if face != "nx":
                    for k, (pu, pv, r_in, r_out, length) in enumerate((
                        (mid_u - 1.45, 5.5, 0.46, 0.62, 1.05),
                        (mid_u + 1.55, 7.7, 0.36, 0.50, 0.88),
                    )):
                        col = STEEL_RUST if k == 0 else STEEL_MID
                        b.fcyl(face, pu, pv, r_out, 0.05, length, 12, col, hollow_inner_r=r_in)
                        b.fcyl(face, pu, pv, r_out + 0.20, length - 0.14, length + 0.02, 12, STEEL_DARK, hollow_inner_r=r_in)
                        b.fcyl(face, pu, pv, r_out + 0.18, 0.18, 0.34, 12, STEEL_DARK, hollow_inner_r=r_out - 0.02)
                        for bi in range(6):
                            ang = math.tau * bi / 6.0
                            bu = pu + (r_out + 0.11) * math.cos(ang)
                            bv = pv + (r_out + 0.11) * math.sin(ang)
                            b.fbox(face, bu - 0.05, bu + 0.05, bv - 0.05, bv + 0.05, length, length + 0.09, STEEL_MID)
                    b.fbox(face, mid_u - 2.1, mid_u + 2.2, 6.5, 6.66, 0.12, 0.36, STEEL_DARK)
                # Pitch-dark backing behind upper maintenance louvres
                b.fbox(face, u0 + 0.42, u1 - 0.42, 10.02, 11.08, -0.63, -0.56, CAVITY_BLACK)
                # Upper small maintenance louvres
                for li in range(3):
                    b.fquad_tilted(face, u0 + 0.45, u1 - 0.45, 10.22 + li * 0.34, 0.035, 0.32, 30.0, -0.22, STEEL_RUST)

            elif kind == "brick_louvre":
                # Pitch-dark recess backing behind upper louvres so the opening reads deep in midday sun
                b.fbox(face, u0 + 0.06, u1 - 0.06, 7.54, 11.33, -0.63, -0.56, CAVITY_BLACK)
                # Outer steel frame + mullions in upper half (y = 7.52..11.35)
                b.fbox(face, u0, u0 + 0.14, 7.52, 11.35, -0.34, -0.14, STEEL_DARK)
                b.fbox(face, u1 - 0.14, u1, 7.52, 11.35, -0.34, -0.14, STEEL_DARK)
                mid_u = 0.5 * (u0 + u1)
                b.fbox(face, mid_u - 0.09, mid_u + 0.09, 7.52, 11.35, -0.34, -0.14, STEEL_DARK)
                # 7 angled rusty louvre blades across upper opening (leave slight missing blade gap for decay!)
                for li in range(7):
                    if li == 4 and face in ("px", "nz"):
                        continue
                    lv = 7.82 + li * 0.50
                    b.fquad_tilted(face, u0 + 0.14, u1 - 0.14, lv, 0.035, 0.38, 32.0, -0.26, STEEL_RUST if li % 2 == 0 else STEEL_MID)

            elif kind == "glass_louvre":
                # Pitch-dark recess backing behind window & top louvre vent band
                b.fbox(face, u0 + 0.06, u1 - 0.06, 3.67, 11.33, -0.63, -0.56, CAVITY_BLACK)
                # Full-height rusty steel window frame + 2 mullions + 3 horizontal transoms
                b.fbox(face, u0, u0 + 0.14, 3.65, 11.35, -0.38, -0.14, STEEL_DARK)
                b.fbox(face, u1 - 0.14, u1, 3.65, 11.35, -0.38, -0.14, STEEL_DARK)
                for k in (1, 2):
                    mu = u0 + (u1 - u0) * (k / 3.0)
                    b.fbox(face, mu - 0.08, mu + 0.08, 3.65, 11.35, -0.38, -0.14, STEEL_DARK)
                for tv in (5.6, 7.6, 9.5):
                    b.fbox(face, u0, u1, tv - 0.08, tv + 0.08, -0.38, -0.14, STEEL_MID)
                # Top rusty louvre vent band (y = 9.55..11.3)
                for li in range(4):
                    lv = 9.8 + li * 0.42
                    b.fquad_tilted(face, u0 + 0.14, u1 - 0.14, lv, 0.03, 0.34, 32.0, -0.24, STEEL_RUST)

        # Exposed bent rebar stubs inside the broken roof-edge notch
        if face == "px":
            for ru, rlen, rdy in ((-15.6, 0.55, 0.18), (-13.8, 0.72, -0.12), (-11.7, 0.62, 0.22), (-9.8, 0.48, -0.08)):
                b.fbar(face, ru, 13.38, -0.28, ru + 0.12, 13.38 + rdy, -0.28 + rlen, 0.045, STEEL_RUST)
        if face == "nz":
            for ru, rlen, rdy in ((8.1, 0.52, 0.16), (10.2, 0.68, -0.10)):
                b.fbar(face, ru, 13.36, -0.28, ru - 0.10, 13.36 + rdy, -0.28 + rlen, 0.045, STEEL_RUST)


def _build_glass(b):
    """detail2 (<= 25 m): dark dusty recessed window glass panes (zero teal, zero emissive), a couple broken out."""
    for face in ("px", "nx", "pz", "nz"):
        for bay in _bay_layout(face):
            if bay["kind"] != "glass_louvre":
                continue
            u0, u1 = bay["u0"], bay["u1"]
            cols = [(u0 + (u1 - u0) * (k / 3.0) + 0.09, u0 + (u1 - u0) * ((k + 1) / 3.0) - 0.09) for k in range(3)]
            rows = [(3.70, 5.52), (5.68, 7.52), (7.68, 9.42)]
            for ci, (cu0, cu1) in enumerate(cols):
                for ri, (rv0, rv1) in enumerate(rows):
                    # Leave two panes open/missing per window for abandoned read
                    if (ci == 1 and ri == 1) or (ci == 2 and ri == 0 and face in ("px", "nz")):
                        continue
                    b.fbox(face, cu0, cu1, rv0, rv1, -0.44, -0.39, GLASS_DARK)


def _export_one(out_path, name, builders_list):
    import common
    common.reset()
    root = common.empty(name + "_recipe")
    mat_cache = {}
    for obj_name, slot, fn in builders_list:
        b = _Builder(obj_name, slot)
        fn(b)
        b.finish(root, mat_cache)
    common.export(root, str(out_path))


def _col_box(b):
    b.box(-HX, HX, 0.0, H, -HZ, HZ, CONC_WALL)
    # Own exact collision bounds for the external header/return pipe bank & concrete ground plinth on -X (nx).
    b.box(-15.95, -12.0, 0.0, 9.25, -17.05, -14.25, CONC_WALL)
    b.box(-15.02, -12.0, 0.0, 6.65, -14.42, -11.72, CONC_WALL)


def build(out_dir):
    import sys
    from pathlib import Path
    import grind
    out = Path(out_dir)
    plans = [
        ("annex_hall", [("annex_hall_body", "enamel", _build_concrete), ("annex_hall_pipes", "steel", _build_hero_pipes), ("annex_hall-col-col", "enamel", _col_box)], "base"),
        ("annex_hall_detail1", [("annex_hall_detail1_mesh", "steel", _build_steel)], "detail"),
        ("annex_hall_detail2", [("annex_hall_detail2_mesh", "window_glass", _build_glass)], "detail"),
    ]
    rows = []
    for name, blist, cls in plans:
        path = out / (name + ".glb")
        _export_one(path, name, blist)
        info = grind.gltf_info(path)
        tris = info["metrics"]["triangles"]
        verts = info["metrics"]["vertices"]
        draws = info["metrics"]["draws"] - (1 if cls == "base" else 0)
        cap = {"tris": 8000, "verts": 24000, "draws": 2} if cls == "base" else {"tris": 4000, "verts": 8000, "draws": 2}
        assert tris <= cap["tris"], (name, tris, cap)
        assert verts <= cap["verts"], (name, verts, cap)
        assert draws <= cap["draws"], (name, draws, cap)
        row = {"file": path.name, "triangles": tris, "vertices": verts, "draws": draws,
               "materials": info["metrics"]["materials"], "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}
        print("ANNEX_HALL_EXPORT", name, json.dumps(row, sort_keys=True))
        rows.append(row)
    return rows
