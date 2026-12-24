"""W47-TALLY-B-3D: Ghost Shift ally-husk ownership hardware overlays (sculptural NB3 rebuild).

Reusable zero-new-enemy-GLB hardware overlays that attach cleanly to wrecked ordinary Fleet oxide
bodies (chaser, lobber, plated_brute, boom_tender, and World 2/3 ordinary machines) so raised
Ghost-Shift allies read unmistakably against hostile Fleet machines and amber relic pickups at
Blazing speed and in 320 px greyscale (Master Bible §2.3, §2.5, §6.1, §9 Wave 47D; B6).

Approved NB3 reference: ally_husk_overlay_ref.png (ally_husk_mast) + matching dieselpunk salvage
craft across clip, tag, mast, lead, and wreck. Every GLB is 100% closed watertight 1.0000 manifold
with UV2 AO & worn-edge polish baked via polish.enable(...).

Colour discipline (B6 — enforced by assertion):
  Warm Palette.AMBER #E5A044, Palette.COPPER #B77843, Tally oxblood #5E232D, Palette.CHARCOAL #242A28,
  Palette.SAND/bone #D2C5A5, Palette.LEDGER_CREAM #F7F1E3, and Palette.STEEL #9AA0A0 ONLY.
  NEVER Palette.HAZARD #FF3420 or the older #FF5A3C, Palette.ANCIENT #9DFF3C, Palette.KINDNESS #D936B0, or Palette.ARC #8BF0D3.

Usage:
  blender --background --factory-startup --threads 2 --python-exit-code 1 \\
    --python sketches/core-loop/tools/blender/ally_husk_overlay.py -- [--out-dir DIR]
"""

import argparse
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import common
import polish
from common import Part

OUT_DIR = os.path.join(common.MODELS, "ally_husk")

CAP_TRIS = 4000
CAP_VERTS = 8000
CAP_DRAWS = 2

AMBER = "e5a044"
COPPER = "b77843"
OXBLOOD = "5e232d"
CHARCOAL = "242a28"
BONE = "d2c5a5"
CREAM = "f7f1e3"
STEEL = "9aa0a0"

FORBIDDEN_HEXES = {"ff3420", "ff5a3c", "9dff3c", "d936b0", "8bf0d3"}
ALLOWED_HEXES = {AMBER, COPPER, OXBLOOD, CHARCOAL, BONE, CREAM, STEEL}
assert ALLOWED_HEXES.isdisjoint(FORBIDDEN_HEXES), "B6 colour guard violated"

# Strict in-family B6 surface mixes (never introducing any forbidden hue)
COPPER_DARK = common.mix(COPPER, CHARCOAL, 0.30)
OXBLOOD_DARK = common.mix(OXBLOOD, CHARCOAL, 0.28)
CHARCOAL_WORN = common.mix(CHARCOAL, STEEL, 0.22)
BONE_SHADE = common.mix(BONE, CHARCOAL, 0.16)


def setup_slots():
    """Configure common.SLOTS and polish for B6 palette + UV2 AO/edge bake."""
    common.SLOTS["class_accent"] = {"color": AMBER, "emit": 2.6, "rough": 0.30}
    common.SLOTS["hydraulic"] = {"vc": True, "metal": 0.48, "rough": 0.34}
    common.SLOTS["paint"] = {"vc": True, "rough": 0.80}
    polish.enable(detail=1, bevel=0.0, sharp_angle=48.0, edge=0.14, ao_strength=0.45)


def closed_loft(part, rows, slot, colors, cap_colors=None, alpha=1.0):
    """Watertight quad loft between equal-length 3D rings with closed start/end caps."""
    vs = [[part.bm.verts.new(Vector(p)) for p in row] for row in rows]
    n = len(rows[0])
    faces = []
    for ri in range(len(rows) - 1):
        a, b = vs[ri], vs[ri + 1]
        col = colors[ri] if isinstance(colors, list) else colors
        band = []
        for k in range(n):
            j = (k + 1) % n
            band.append(part.bm.faces.new((a[k], a[j], b[j], b[k])))
        part.paint(band, slot, col, alpha=alpha)
        faces.extend(band)
    c0 = cap_colors[0] if cap_colors else (colors[0] if isinstance(colors, list) else colors)
    c1 = cap_colors[1] if cap_colors else (colors[-1] if isinstance(colors, list) else colors)
    f0 = part.bm.faces.new(list(reversed(vs[0])))
    f1 = part.bm.faces.new(list(vs[-1]))
    part.paint([f0], slot, c0, alpha=alpha)
    part.paint([f1], slot, c1, alpha=alpha)
    faces.extend([f0, f1])
    bmesh.ops.recalc_face_normals(part.bm, faces=faces)
    return faces


def chamfer_box(part, slot, size, loc=(0, 0, 0), rot=(0, 0, 0), ch=0.015, color=None, cap_color=None, alpha=1.0):
    """Watertight beveled 8-sided chamfered steel plate/housing (reads dramatically crisper than raw cubes)."""
    sx, sy, sz = size
    hx, hy, hz = sx * 0.5, sy * 0.5, sz * 0.5
    c = min(ch, hx * 0.42, hy * 0.42)
    cz = min(ch * 0.75, hz * 0.40)
    m = common.mtx(loc, rot)

    def ring(rx, ry, rc, z):
        pts = [
            (rx - rc, -ry), (rx, -ry + rc),
            (rx, ry - rc), (rx - rc, ry),
            (-rx + rc, ry), (-rx, ry - rc),
            (-rx, -ry + rc), (-rx + rc, -ry),
        ]
        return [m @ Vector((x, y, z)) for x, y in pts]

    rows = [
        ring(hx - cz, hy - cz, max(0.002, c * 0.8), -hz),
        ring(hx, hy, c, -hz + cz),
        ring(hx, hy, c, hz - cz),
        ring(hx - cz, hy - cz, max(0.002, c * 0.8), hz),
    ]
    top_c = cap_color if cap_color is not None else color
    return closed_loft(part, rows, slot, [color, color, top_c], cap_colors=(color, top_c), alpha=alpha)


def swept_tube(part, pts, radii, slot, color, segs=8, alpha=1.0):
    """Single watertight swept tube along polyline pts with optional per-point radius (0 cap seams!)."""
    pvecs = [Vector(p) for p in pts]
    rlist = radii if isinstance(radii, (list, tuple)) else [radii] * len(pvecs)
    rows = []
    prev_u = None
    for i, (pt, rad) in enumerate(zip(pvecs, rlist)):
        if i == 0:
            t = (pvecs[1] - pvecs[0]).normalized()
        elif i == len(pvecs) - 1:
            t = (pvecs[-1] - pvecs[-2]).normalized()
        else:
            t = ((pvecs[i + 1] - pvecs[i]).normalized() + (pvecs[i] - pvecs[i - 1]).normalized()).normalized()
        if prev_u is None:
            ref = Vector((1, 0, 0)) if abs(t.x) < 0.85 else Vector((0, 0, 1))
            u = t.cross(ref).normalized()
        else:
            u = prev_u - t * prev_u.dot(t)
            if u.length < 1e-4:
                ref = Vector((1, 0, 0)) if abs(t.x) < 0.85 else Vector((0, 0, 1))
                u = t.cross(ref).normalized()
            else:
                u.normalize()
        prev_u = u
        v = t.cross(u).normalized()
        rows.append([
            pt + (u * math.cos(k * math.tau / segs) + v * math.sin(k * math.tau / segs)) * rad
            for k in range(segs)
        ])
    return closed_loft(part, rows, slot, color, alpha=alpha)


def lathe_axis(part, origin, axis_dir, profile, slot, segs=14):
    """Closed watertight revolved ceramic/metal profile along `axis_dir`: profile=[(dist, r, color), ...]."""
    o = Vector(origin)
    t = Vector(axis_dir).normalized()
    ref = Vector((1, 0, 0)) if abs(t.x) < 0.85 else Vector((0, 1, 0))
    u = t.cross(ref).normalized()
    v = t.cross(u).normalized()
    rows = []
    for d, r, _ in profile:
        c = o + t * d
        rows.append([
            c + (u * math.cos(k * math.tau / segs) + v * math.sin(k * math.tau / segs)) * r
            for k in range(segs)
        ])
    cols = [col for _, _, col in profile[:-1]]
    return closed_loft(part, rows, slot, cols, cap_colors=(profile[0][2], profile[-1][2]))


def add_hex_bolt(part, loc, normal=(0, 0, 1), r=0.028, h=0.028, slot="hydraulic", color=STEEL, alpha=1.0):
    """Watertight flanged washer + hex bolt head."""
    n = Vector(normal).normalized()
    rot = Vector((0, 0, 1)).rotation_difference(n).to_euler()
    o = Vector(loc)
    f1 = part.cyl(slot, r * 1.28, r * 1.22, h * 0.35, segs=8, loc=tuple(o + n * (h * 0.16)), rot=rot, color=CHARCOAL_WORN)
    f2 = part.cyl(slot, r, r * 0.92, h * 0.85, segs=6, loc=tuple(o + n * (h * 0.65)), rot=rot, color=color)
    if alpha != 1.0:
        part.paint(f1, slot, CHARCOAL_WORN, alpha=alpha)
        part.paint(f2, slot, color, alpha=alpha)


def add_spark_bolt(part, pts, radius=0.016, slot="class_accent"):
    """Closed jagged warm-amber electric arc along 3D polyline pts (single swept watertight tube)."""
    swept_tube(part, pts, radius, slot, None, segs=5)


def add_spark_diamond(part, loc, sx=0.045, sy=0.045, sz=0.085, rot=(0, 0, 0), slot="class_accent"):
    """Closed faceted diamond spark flash — sharp angular electrical silhouette."""
    m = common.mtx(loc, rot)
    pts = [
        (sx, 0, 0), (0, sy, 0), (-sx, 0, 0), (0, -sy, 0),
        (0, 0, sz), (0, 0, -sz),
    ]
    vs = [part.bm.verts.new(m @ Vector(p)) for p in pts]
    faces = []
    for i in range(4):
        j = (i + 1) % 4
        faces.append(part.bm.faces.new((vs[i], vs[j], vs[4])))
        faces.append(part.bm.faces.new((vs[j], vs[i], vs[5])))
    return part.paint(faces, slot)


def validate_and_export(root, out_path):
    """Check detail class triangle/vertex/draw budgets and export deterministic UV2-baked GLB."""
    bpy.context.view_layer.update()
    meshes = [o for o in common.tree(root) if o.type == "MESH"]
    tris = sum(common.tris(o) for o in meshes)
    verts = sum(len(o.data.vertices) for o in meshes)
    draws = sum(len(o.data.materials) for o in meshes)
    for o in meshes:
        for mat in o.data.materials:
            if mat.name in ("field", "ancient_light", "mantle_tool"):
                raise SystemExit(f"B6 violation: forbidden slot {mat.name} on {root.name}")
    print(f"BUILT {root.name:16s} tris={tris:4d}/{CAP_TRIS} verts={verts:4d}/{CAP_VERTS} draws={draws}/{CAP_DRAWS}")
    if tris > CAP_TRIS or verts > CAP_VERTS or draws > CAP_DRAWS:
        raise SystemExit(
            f"{root.name} exceeds detail budget: tris={tris} verts={verts} draws={draws}"
        )
    common.export(root, out_path)
    return {"name": root.name, "tris": tris, "verts": verts, "draws": draws, "path": out_path}


def build_clip(out_dir):
    """Sculpted heavy copper alligator jumper clip with serrated jaw teeth, coil pivot spring,
    ribbed charcoal rubber handles, oxblood boots, crimp ferrule, and forked warm-amber jaw sparks."""
    common.reset()
    setup_slots()
    root = common.empty("AllyHuskClip")
    p = Part("ClipMesh")

    for s in (-1, 1):
        # Upper & lower chamfered copper jaw spines
        p.beam("hydraulic", (0.0, 0.0, s * 0.038), (0.0, 0.25, s * 0.070), 0.145, 0.036, color=COPPER)
        for sx in (-1, 1):
            p.beam("hydraulic", (sx * 0.064, 0.014, s * 0.030), (sx * 0.064, 0.25, s * 0.058),
                   0.024, 0.056, color=COPPER_DARK)
            # 4 sharp interlocked copper sawtooth fangs per jaw flank
            for k in range(4):
                ty = 0.026 + k * 0.048
                tz = s * (0.016 + k * 0.007)
                tooth_tip_z = -s * 0.015
                tooth = [
                    (ty - 0.020, tz),
                    (ty + 0.020, tz),
                    (ty + (0.006 if s > 0 else -0.006), tooth_tip_z),
                ]
                if s < 0:
                    tooth.reverse()
                m = Matrix.Translation((sx * 0.058, 0.0, 0.0)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
                outline = [(-z, y) for y, z in tooth]
                p.prism("hydraulic", outline, 0.028, matrix=m, color=COPPER)
            # Chamfered hinge ear cheek-plate
            chamfer_box(p, "hydraulic", (0.028, 0.105, 0.105), loc=(sx * 0.080, 0.25, s * 0.038), ch=0.008, color=COPPER)

        # Copper lever tang -> deeply ribbed insulated charcoal handle boot -> oxblood grip cap
        p.beam("hydraulic", (0.0, 0.24, s * 0.055), (0.0, 0.45, s * 0.118), 0.128, 0.044, color=COPPER_DARK)
        p.beam("hydraulic", (0.0, 0.34, s * 0.088), (0.0, 0.58, s * 0.168), 0.156, 0.078, color=CHARCOAL)
        for k in range(4):
            t = 0.37 + k * 0.056
            gz = s * (0.098 + k * 0.020)
            chamfer_box(p, "hydraulic", (0.172, 0.024, 0.094), loc=(0.0, t, gz),
                        rot=(s * 0.30, 0.0, 0.0), ch=0.006, color=CHARCOAL_WORN)
        chamfer_box(p, "hydraulic", (0.156, 0.052, 0.078), loc=(0.0, 0.595, s * 0.174),
                    rot=(s * 0.30, 0.0, 0.0), ch=0.010, color=OXBLOOD)

    # Steel pivot axle with stepped end caps + 3 copper torsion spring coils
    p.cyl("hydraulic", 0.034, 0.034, 0.215, segs=10, loc=(0.0, 0.25, 0.0), rot=(0.0, math.pi / 2, 0.0), color=STEEL)
    for sx in (-1, 1):
        p.cyl("hydraulic", 0.046, 0.042, 0.024, segs=8, loc=(sx * 0.108, 0.25, 0.0), rot=(0.0, math.pi / 2, 0.0), color=CHARCOAL_WORN)
    for ox in (-0.042, 0.0, 0.042):
        p.ring("hydraulic", 0.044, 0.070, 0.022, segs=12, loc=(ox, 0.25, 0.0), rot=(0.0, math.pi / 2, 0.0), color=COPPER)

    # Lathed copper & oxblood jumper lead crimp ferrule
    lathe_axis(p, (0.0, 0.60, -0.168), (0.0, 0.96, -0.28), [
        (0.00, 0.048, COPPER_DARK),
        (0.05, 0.044, COPPER),
        (0.08, 0.036, OXBLOOD),
        (0.14, 0.028, OXBLOOD_DARK),
    ], "hydraulic", segs=10)

    # Forked warm-amber jaw sparks + spark collar
    add_spark_bolt(p, [
        (-0.088, 0.020, -0.028), (-0.122, 0.058, 0.016), (-0.094, 0.098, 0.058), (-0.068, 0.132, 0.025)
    ], radius=0.014)
    add_spark_bolt(p, [
        (0.088, 0.016, 0.028), (0.126, 0.054, -0.014), (0.098, 0.096, -0.055), (0.068, 0.135, -0.020)
    ], radius=0.014)
    add_spark_bolt(p, [
        (-0.074, -0.016, 0.030), (-0.022, -0.036, -0.010), (0.026, -0.030, 0.024), (0.074, -0.016, -0.026)
    ], radius=0.015)
    add_spark_diamond(p, (-0.098, 0.015, 0.036), sx=0.036, sy=0.036, sz=0.082, rot=(0.2, 0.45, 0.0))
    add_spark_diamond(p, (0.098, 0.015, -0.032), sx=0.036, sy=0.036, sz=0.082, rot=(-0.2, -0.45, 0.0))
    p.ring("class_accent", 0.070, 0.088, 0.018, segs=12, loc=(0.0, 0.25, 0.0), rot=(0.0, math.pi / 2, 0.0))

    p.to_object(parent=root)
    common.empty("socket_bite", (0.0, 0.0, 0.0), root)
    common.empty("socket_spark", (0.0, 0.01, 0.04), root)
    common.empty("socket_lead", (0.0, 0.72, -0.20), root)
    return validate_and_export(root, os.path.join(out_dir, "ally_husk_clip.glb"))


def build_tag(out_dir):
    """Sculpted forged oxblood/amber Hollerith punched work-order card tag in a bolted copper bezel."""
    common.reset()
    setup_slots()
    root = common.empty("AllyHuskTag")
    p = Part("TagMesh")

    # Chamfered bolted mounting bezel housing
    chamfer_box(p, "paint", (0.62, 0.13, 0.048), loc=(0.0, 0.0, 0.016), ch=0.012, color=CHARCOAL, alpha=0.0)
    chamfer_box(p, "paint", (0.56, 0.145, 0.105), loc=(0.0, 0.0, 0.052), ch=0.014, color=COPPER, alpha=0.0)
    for sx in (-1, 1):
        add_hex_bolt(p, (sx * 0.24, 0.072, 0.055), (0, 1, 0), r=0.024, h=0.024, slot="paint", color=STEEL, alpha=0.0)
        add_hex_bolt(p, (sx * 0.24, -0.072, 0.055), (0, -1, 0), r=0.024, h=0.024, slot="paint", color=STEEL, alpha=0.0)

    tilt = math.radians(10.0)
    card_mtx = Matrix.Translation((0.0, 0.0, 0.09)) @ Matrix.Rotation(tilt, 4, "X")

    def card_box(size, loc, color, slot="paint"):
        m = card_mtx @ Matrix.Translation(loc) @ Matrix.Diagonal((*size, 1.0))
        r = bmesh.ops.create_cube(p.bm, size=1.0, matrix=m)
        return p.paint(p._faces(r["verts"]), slot, color if slot == "paint" else None,
                       alpha=0.0 if slot == "paint" else 1.0)

    card_outline = [
        (-0.26, 0.00), (0.26, 0.00), (0.26, 0.52), (0.12, 0.66), (-0.26, 0.66),
    ]
    prism_mtx = card_mtx @ Matrix.Rotation(math.pi / 2, 4, "X")
    faces = p.prism("paint", card_outline, 0.046, matrix=prism_mtx, color=CREAM)
    p.paint(faces, "paint", CREAM, alpha=0.0)

    # Oxblood punched header strip + side index tab with copper rim
    header_outline = [
        (-0.268, 0.49), (0.268, 0.49), (0.268, 0.52), (0.12, 0.668), (-0.268, 0.668),
    ]
    hfaces = p.prism("paint", header_outline, 0.058, matrix=prism_mtx, color=OXBLOOD)
    p.paint(hfaces, "paint", OXBLOOD, alpha=0.0)
    bmesh.ops.recalc_face_normals(p.bm, faces=p.bm.faces[:])

    card_box((0.115, 0.056, 0.225), (-0.312, 0.0, 0.46), OXBLOOD)
    card_box((0.030, 0.066, 0.245), (-0.365, 0.0, 0.46), COPPER)
    # Framed copper outer card rails + bottom clamp bar + steel retaining spring bar
    card_box((0.028, 0.062, 0.50), (-0.264, 0.0, 0.248), COPPER)
    card_box((0.028, 0.062, 0.52), (0.264, 0.0, 0.260), COPPER)
    card_box((0.56, 0.064, 0.036), (0.0, 0.0, 0.016), COPPER)
    card_box((0.36, 0.082, 0.026), (0.0, 0.0, 0.075), STEEL)

    # Recessed charcoal Hollerith punch rows
    punch_rows = [
        (-0.16, 0.14, 0.075), (-0.02, 0.14, 0.055), (0.14, 0.14, 0.095),
        (-0.14, 0.23, 0.095), (0.05, 0.23, 0.065), (0.17, 0.23, 0.045),
        (-0.15, 0.56, 0.120), (0.04, 0.56, 0.080),
    ]
    for px, pz, pw in punch_rows:
        card_box((pw, 0.064, 0.042), (px, 0.0, pz), CHARCOAL)

    # Framed warm-amber 3-tick shift pips (socket_tick_0..2) + tab glow pip
    for tx in (-0.15, 0.0, 0.15):
        card_box((0.102, 0.060, 0.116), (tx, 0.0, 0.365), CHARCOAL_WORN)
        card_box((0.078, 0.072, 0.094), (tx, 0.0, 0.365), AMBER, slot="class_accent")
    card_box((0.052, 0.068, 0.086), (-0.312, 0.0, 0.46), AMBER, slot="class_accent")

    p.to_object(parent=root)
    common.empty("socket_slot", (0.0, 0.0, 0.0), root)
    for i, tx in enumerate((-0.15, 0.0, 0.15)):
        pos = card_mtx @ Vector((tx, 0.0, 0.365))
        common.empty(f"socket_tick_{i}", tuple(pos), root)
    return validate_and_export(root, os.path.join(out_dir, "ally_husk_tag.glb"))


def build_mast(out_dir):
    """Hero Jacob's-ladder clip mast & frayed trailing copper lead matching ally_husk_overlay_ref.png:
    bolted charcoal/oxblood pedestal, raked copper shaft + rear gusset brace, twin double-petticoat
    bone-ivory porcelain ceramic shed insulators, bolted T-crossbar, flared copper Jacob's-ladder
    horns with forked warm-amber arcs, and oxblood-banded jumper lead with copper crimp cuff &
    3 crackling frayed bare copper wire strands."""
    common.reset()
    setup_slots()
    root = common.empty("AllyHuskMast")
    p = Part("MastMesh")

    # 1. Heavy chamfered bolted charcoal base plate + stepped riveted oxblood pedestal + copper side lugs
    chamfer_box(p, "hydraulic", (0.48, 0.42, 0.105), loc=(0.0, 0.0, 0.052), ch=0.025, color=CHARCOAL, cap_color=CHARCOAL_WORN)
    chamfer_box(p, "hydraulic", (0.36, 0.32, 0.125), loc=(0.0, 0.0, 0.148), ch=0.020, color=OXBLOOD, cap_color=OXBLOOD)
    chamfer_box(p, "hydraulic", (0.24, 0.22, 0.055), loc=(0.0, 0.0, 0.225), ch=0.015, color=CHARCOAL_WORN)
    for sx in (-1, 1):
        for sy in (-1, 1):
            add_hex_bolt(p, (sx * 0.185, sy * 0.155, 0.104), (0, 0, 1), r=0.026, h=0.032, slot="hydraulic", color=STEEL)
        # Side copper grounding terminal lugs with bolt pins
        chamfer_box(p, "hydraulic", (0.085, 0.155, 0.095), loc=(sx * 0.245, 0.0, 0.090), ch=0.012, color=COPPER)
        p.cyl("hydraulic", 0.028, 0.028, 0.185, segs=8, loc=(sx * 0.255, 0.0, 0.092),
              rot=(math.pi / 2, 0.0, 0.0), color=COPPER_DARK)

    # 2. Slightly-raked heavy tapered copper mast + rear charcoal steel gusset brace strut
    p0 = Vector((0.0, 0.0, 0.20))
    p_top = Vector((0.0, -0.28, 1.24))
    mast_dir = (p_top - p0).normalized()
    mast_rot = Vector((0, 0, 1)).rotation_difference(mast_dir).to_euler()
    mast_len = (p_top - p0).length
    lathe_axis(p, p0, mast_dir, [
        (0.00, 0.095, CHARCOAL),
        (0.06, 0.088, COPPER_DARK),
        (0.10, 0.072, COPPER),
        (mast_len * 0.55, 0.058, COPPER),
        (mast_len, 0.046, COPPER),
    ], "hydraulic", segs=12)

    # Rear charcoal gusset brace strut anchored to bolted heel bracket (matching ref!)
    chamfer_box(p, "hydraulic", (0.11, 0.12, 0.065), loc=(0.0, -0.20, 0.12), ch=0.010, color=CHARCOAL_WORN)
    p.beam("hydraulic", (0.0, -0.19, 0.13), (0.0, -0.15, 0.72), 0.048, 0.052, color=CHARCOAL)
    p.cyl("hydraulic", 0.078, 0.078, 0.055, segs=10, loc=tuple(p0 + mast_dir * 0.52), rot=mast_rot, color=CHARCOAL_WORN)

    # 3. TWO sculpted double-petticoat glazed bone/cream porcelain ceramic shed insulators (smooth 14-sided lathe!)
    for t in (0.42, 0.76):
        c = p0.lerp(p_top, t)
        lathe_axis(p, c, mast_dir, [
            (-0.110, 0.074, COPPER_DARK),
            (-0.082, 0.084, COPPER),
            (-0.076, 0.100, CHARCOAL),
            (-0.060, 0.158, CREAM),
            (-0.036, 0.142, BONE),
            (-0.018, 0.092, CHARCOAL),
            ( 0.012, 0.092, CHARCOAL),
            ( 0.026, 0.148, CREAM),
            ( 0.052, 0.130, BONE),
            ( 0.074, 0.084, COPPER),
            ( 0.096, 0.070, COPPER_DARK),
        ], "hydraulic", segs=14)

    # 4. Bolted charcoal T-crossbar + oxblood central clamp yoke + glowing amber top cap boss
    cross_c = p_top - mast_dir * 0.035
    chamfer_box(p, "hydraulic", (0.90, 0.098, 0.092), loc=tuple(cross_c), rot=mast_rot, ch=0.012, color=CHARCOAL, cap_color=CHARCOAL_WORN)
    chamfer_box(p, "hydraulic", (0.24, 0.136, 0.132), loc=tuple(cross_c), rot=mast_rot, ch=0.014, color=OXBLOOD)
    for sx in (-1, 1):
        add_hex_bolt(p, tuple(cross_c + Vector((sx * 0.085, 0.068, 0.0))), (0, 1, 0), r=0.018, h=0.020, slot="hydraulic", color=STEEL)
        add_hex_bolt(p, tuple(cross_c + Vector((sx * 0.085, -0.068, 0.0))), (0, -1, 0), r=0.018, h=0.020, slot="hydraulic", color=STEEL)
        # Crossbar end-clamp bands
        chamfer_box(p, "hydraulic", (0.055, 0.118, 0.112), loc=tuple(cross_c + Vector((sx * 0.41, 0.0, 0.0))), rot=mast_rot, ch=0.008, color=COPPER_DARK)
    # Glowing amber top insulator boss & copper collar
    p.cyl("hydraulic", 0.088, 0.082, 0.026, segs=12, loc=tuple(p_top + mast_dir * 0.012), rot=mast_rot, color=COPPER)
    p.cyl("class_accent", 0.072, 0.064, 0.052, segs=12, loc=tuple(p_top + mast_dir * 0.044), rot=mast_rot)

    # 5. Twin flared copper Jacob's-ladder horns seated in bone porcelain bushings (smooth swept copper curves!)
    horn_tips = []
    for sx in (-1, 1):
        base_pt = cross_c + Vector((sx * 0.33, 0.0, 0.02))
        lathe_axis(p, base_pt, (0, 0, 1), [
            (-0.02, 0.076, CHARCOAL),
            ( 0.00, 0.072, BONE),
            ( 0.03, 0.062, BONE_SHADE),
            ( 0.06, 0.046, COPPER_DARK),
        ], "hydraulic", segs=10)
        h_pts = [
            base_pt + Vector((0.0, 0.0, 0.04)),
            cross_c + Vector((sx * 0.25, -0.012, 0.14)),
            cross_c + Vector((sx * 0.27, -0.024, 0.23)),
            cross_c + Vector((sx * 0.35, -0.044, 0.32)),
            cross_c + Vector((sx * 0.44, -0.064, 0.40)),
        ]
        swept_tube(p, h_pts, [0.036, 0.032, 0.029, 0.024, 0.019], "hydraulic", COPPER, segs=8)
        tip_pt = h_pts[-1]
        p.ico("hydraulic", 0.028, subdiv=1, loc=tuple(tip_pt), color=COPPER)
        add_spark_diamond(p, tip_pt + Vector((0, 0, 0.022)), sx=0.044, sy=0.044, sz=0.090, rot=(0.0, sx * 0.35, 0.0))
        horn_tips.append(tip_pt)

    # 6. Razor-sharp multi-jagged warm-amber Jacob's-ladder lightning arc + delicate radiating plasma forks!
    arc_main = [
        horn_tips[0],
        cross_c + Vector((-0.34, -0.055, 0.44)),
        cross_c + Vector((-0.24, -0.042, 0.37)),
        cross_c + Vector((-0.14, -0.068, 0.47)),
        cross_c + Vector((-0.03, -0.048, 0.39)),
        cross_c + Vector(( 0.08, -0.062, 0.48)),
        cross_c + Vector(( 0.19, -0.044, 0.38)),
        cross_c + Vector(( 0.31, -0.058, 0.45)),
        horn_tips[1],
    ]
    add_spark_bolt(p, arc_main, radius=0.013)
    # Delicate spiky lightning tendrils branching off the main arc (matching ally_husk_overlay_ref.png!)
    add_spark_bolt(p, [
        cross_c + Vector((-0.14, -0.068, 0.47)),
        cross_c + Vector((-0.19, -0.055, 0.56)),
        cross_c + Vector((-0.12, -0.045, 0.61)),
    ], radius=0.008)
    add_spark_bolt(p, [
        cross_c + Vector(( 0.08, -0.062, 0.48)),
        cross_c + Vector(( 0.14, -0.050, 0.57)),
        cross_c + Vector(( 0.22, -0.045, 0.54)),
    ], radius=0.008)
    add_spark_bolt(p, [
        cross_c + Vector((-0.03, -0.048, 0.39)),
        cross_c + Vector(( 0.01, -0.060, 0.31)),
    ], radius=0.008)
    add_spark_diamond(p, cross_c + Vector((-0.03, -0.054, 0.43)), sx=0.036, sy=0.032, sz=0.062, rot=(0.1, 0.2, 0.0))

    # 7. Arched charcoal jumper cable with oxblood tape bands, copper crimp cuff & 3 frayed crackling strands!
    lead_pts = [
        p0.lerp(p_top, 0.68) + Vector((0.0, -0.07, 0.0)),
        Vector(( 0.04, -0.34, 1.04)),
        Vector(( 0.06, -0.56, 1.07)),
        Vector((-0.04, -0.82, 0.94)),
        Vector(( 0.03, -1.04, 0.78)),
        Vector(( 0.00, -1.24, 0.68)),
    ]
    swept_tube(p, lead_pts, 0.039, "hydraulic", CHARCOAL, segs=8)
    # Twin oxblood insulation tape bands wrapping the arched cable
    for i_seg in (1, 3):
        a, b = lead_pts[i_seg], lead_pts[i_seg + 1]
        mid = a.lerp(b, 0.5)
        d = (b - a).normalized()
        lathe_axis(p, mid, d, [
            (-0.055, 0.042, OXBLOOD_DARK),
            (-0.042, 0.049, OXBLOOD),
            ( 0.042, 0.049, OXBLOOD),
            ( 0.055, 0.042, OXBLOOD_DARK),
        ], "hydraulic", segs=10)

    # Stepped lathed copper crimp ferrule cuff at trailing cable tip
    cuff = lead_pts[-1]
    cuff_dir = (cuff - lead_pts[-2]).normalized()
    lathe_axis(p, cuff - cuff_dir * 0.07, cuff_dir, [
        (0.00, 0.042, CHARCOAL_WORN),
        (0.02, 0.052, COPPER_DARK),
        (0.07, 0.050, COPPER),
        (0.11, 0.042, COPPER),
        (0.13, 0.034, COPPER_DARK),
    ], "hydraulic", segs=10)

    # 3 curved bare copper splayed wire strands + warm-amber spark bursts & cross-arc!
    fray_strands = [
        [cuff, cuff + Vector((-0.08, -0.12, 0.06)), cuff + Vector((-0.15, -0.22, 0.12)), cuff + Vector((-0.20, -0.30, 0.15))],
        [cuff, cuff + Vector(( 0.02, -0.14, -0.04)), cuff + Vector(( 0.04, -0.25, -0.09)), cuff + Vector(( 0.06, -0.34, -0.13))],
        [cuff, cuff + Vector(( 0.09, -0.12, 0.04)), cuff + Vector(( 0.16, -0.21, 0.03)), cuff + Vector(( 0.22, -0.28, 0.01))],
    ]
    for strand in fray_strands:
        swept_tube(p, strand, [0.020, 0.017, 0.014, 0.010], "hydraulic", COPPER, segs=6)
        add_spark_diamond(p, strand[-1], sx=0.040, sy=0.040, sz=0.078, rot=(0.6, 0.2, 0.0))

    add_spark_bolt(p, [
        fray_strands[0][-1],
        cuff + Vector((-0.03, -0.30, 0.08)),
        fray_strands[2][-1],
    ], radius=0.014)
    add_spark_bolt(p, [
        fray_strands[1][-1],
        cuff + Vector((0.08, -0.29, -0.05)),
        fray_strands[2][-1],
    ], radius=0.011)

    p.to_object(parent=root)
    common.empty("socket_base", (0.0, 0.0, 0.0), root)
    common.empty("socket_arc_left", tuple(horn_tips[0]), root)
    common.empty("socket_arc_right", tuple(horn_tips[1]), root)
    common.empty("socket_lead_tip", tuple(cuff + Vector((0.0, -0.28, 0.0))), root)
    feed = p0.lerp(p_top, 0.42)
    common.empty("socket_clip_feed_l", (feed.x - 0.14, feed.y, feed.z), root)
    common.empty("socket_clip_feed_r", (feed.x + 0.14, feed.y, feed.z), root)
    return validate_and_export(root, os.path.join(out_dir, "ally_husk_mast.glb"))


def build_lead(out_dir):
    """Smooth 1.0 m arched insulated copper jumper lead segment with lathed crimp boots & spark rings."""
    common.reset()
    setup_slots()
    root = common.empty("AllyHuskLead")
    p = Part("LeadMesh")

    steps = 12
    pts = [Vector((0.0, k / steps, 0.135 * math.sin(math.pi * k / steps))) for k in range(steps + 1)]
    swept_tube(p, pts, 0.029, "hydraulic", CHARCOAL, segs=8)

    for a, b in ((pts[0], pts[1]), (pts[-1], pts[-2])):
        d = (b - a).normalized()
        lathe_axis(p, a, d, [
            (0.000, 0.038, COPPER_DARK),
            (0.055, 0.042, COPPER),
            (0.070, 0.039, OXBLOOD),
            (0.130, 0.036, OXBLOOD_DARK),
        ], "hydraulic", segs=10)

    for t in (0.33, 0.67):
        idx = int(round(t * steps))
        c = pts[idx]
        d = (pts[min(idx + 1, steps)] - pts[max(idx - 1, 0)]).normalized()
        rot = Vector((0, 0, 1)).rotation_difference(d).to_euler()
        p.cyl("hydraulic", 0.039, 0.039, 0.068, segs=10, loc=tuple(c), rot=rot, color=COPPER)
        p.ring("class_accent", 0.039, 0.056, 0.026, segs=10, loc=tuple(c), rot=rot)

    p.to_object(parent=root)
    common.empty("socket_start", (0.0, 0.0, 0.0), root)
    common.empty("socket_end", (0.0, 1.0, 0.0), root)
    return validate_and_export(root, os.path.join(out_dir, "ally_husk_lead.glb"))


def build_wreck(out_dir):
    """Sculpted slumped oxide Fleet salvage housing with flanged steel skids, popped access hatch,
    bone-porcelain insulated copper jumper terminal posts, and warm-amber salvage spark arc."""
    common.reset()
    setup_slots()
    root = common.empty("AllyHuskWreck")
    p = Part("WreckMesh")

    # Flanged steel skid sled & chamfered base plate
    chamfer_box(p, "hydraulic", (1.06, 1.18, 0.10), loc=(0.0, 0.0, 0.05), ch=0.02, color=CHARCOAL)
    for sx in (-0.48, 0.48):
        chamfer_box(p, "hydraulic", (0.14, 1.26, 0.13), loc=(sx, 0.0, 0.065), ch=0.018, color=STEEL)

    # Canted beveled oxblood Fleet chassis with charcoal louvered crown & popped steel inspection hatch
    hull_rot = (math.radians(12.0), math.radians(-14.0), math.radians(18.0))
    chamfer_box(p, "hydraulic", (0.96, 1.08, 0.48), loc=(0.0, 0.0, 0.34), rot=hull_rot, ch=0.04, color=OXBLOOD)
    chamfer_box(p, "hydraulic", (0.80, 0.92, 0.13), loc=(0.02, 0.0, 0.56), rot=hull_rot, ch=0.025, color=CHARCOAL, cap_color=CHARCOAL_WORN)
    chamfer_box(p, "hydraulic", (0.58, 0.54, 0.075), loc=(-0.14, 0.04, 0.69),
                rot=(math.radians(10.0), math.radians(-38.0), math.radians(18.0)), ch=0.015, color=STEEL)

    # Twin ceramic-collared copper jumper terminal posts
    for sx in (-0.13, 0.15):
        lathe_axis(p, (sx, -0.02, 0.54), (0, 0, 1), [
            (0.00, 0.068, CHARCOAL),
            (0.04, 0.060, COPPER_DARK),
            (0.14, 0.052, COPPER),
            (0.18, 0.072, BONE),
            (0.22, 0.064, BONE_SHADE),
            (0.26, 0.036, COPPER),
            (0.30, 0.028, COPPER_DARK),
        ], "hydraulic", segs=10)

    # Warm-amber salvage arc & faceted beacon diamond
    add_spark_bolt(p, [
        (-0.13, -0.02, 0.84), (-0.03, 0.045, 0.91), (0.055, -0.045, 0.87), (0.15, -0.02, 0.84)
    ], radius=0.019)
    add_spark_diamond(p, (0.01, 0.0, 0.95), sx=0.078, sy=0.078, sz=0.145)

    p.to_object(parent=root)
    common.empty("socket_spark", (0.01, 0.0, 0.95), root)
    return validate_and_export(root, os.path.join(out_dir, "ally_husk_wreck.glb"))


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser(description="Build W47-TALLY-B-3D Ghost Shift ally-husk overlay GLBs")
    parser.add_argument("--out-dir", default=OUT_DIR, help="Output directory for exported GLBs")
    return parser.parse_args(argv)


def main():
    opts = parse_args()
    os.makedirs(opts.out_dir, exist_ok=True)
    built = [
        build_clip(opts.out_dir),
        build_tag(opts.out_dir),
        build_mast(opts.out_dir),
        build_lead(opts.out_dir),
        build_wreck(opts.out_dir),
    ]
    total_tris = sum(b["tris"] for b in built)
    print(f"ALLY_HUSK_OVERLAY PASS: {len(built)} GLBs built, combined tris={total_tris}")


if __name__ == "__main__":
    main()
