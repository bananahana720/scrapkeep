"""Old Works Swarm Remnant: monolithic zero-bolt carved petrol-teal & bone cast-ceramic delta slab.

STRICT OLD WORKS ZERO-BOLT LAW: zero bolts, zero rivets, zero welds, zero metal bands/collars.
Local actor origin, metres, Blender -Y faces Godot +Z.
blender -b --factory-startup --python-exit-code 1 -P enemy_swarm_remnant.py
Procedural bmesh only; no external geometry or textures.
"""
import math
import os
import sys

import bmesh
from mathutils import Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import common
import polish
from common import Part


def _chamfer_tri(radius, cut=0.11):
    """Equilateral delta outline (apex toward Blender -Y = Godot +Z) with smooth carved corner bevels."""
    corners = [
        (0.0, -radius),
        (math.sqrt(3.0) * 0.5 * radius, 0.5 * radius),
        (-math.sqrt(3.0) * 0.5 * radius, 0.5 * radius),
    ]
    outline = []
    for i, p in enumerate(corners):
        prev_p = corners[i - 1]
        next_p = corners[(i + 1) % 3]
        # 3-point rounded ceramic corner chamfer per apex (zero sharp metal vertices!)
        p_a = tuple(p[k] * (1.0 - cut) + prev_p[k] * cut for k in range(2))
        p_m = tuple(p[k] * (1.0 - cut * 0.42) + 0.5 * (prev_p[k] + next_p[k]) * (cut * 0.42) for k in range(2))
        p_b = tuple(p[k] * (1.0 - cut) + next_p[k] * cut for k in range(2))
        outline.extend([p_a, p_m, p_b])
    return outline


def _loft_delta(part, slot, profiles, color=None):
    """Watertight monolithic lofted delta ceramic shell from stacked (radius, z, cut, col) profiles."""
    bm = part.bm
    rings = []
    for r, z, cut, _col in profiles:
        pts = _chamfer_tri(r, cut)
        rings.append([bm.verts.new(Vector((x, y, z))) for x, y in pts])
    n = len(rings[0])
    f_bot = bm.faces.new(list(reversed(rings[0])))
    part.paint([f_bot], slot, profiles[0][3] if color is None else color)
    f_top = bm.faces.new(rings[-1])
    part.paint([f_top], slot, profiles[-1][3] if color is None else color)
    for j in range(len(rings) - 1):
        ra, rb = rings[j], rings[j + 1]
        col = profiles[j + 1][3] if color is None else color
        for i in range(n):
            k = (i + 1) % n
            f = bm.faces.new((ra[i], ra[k], rb[k], rb[i]))
            part.paint([f], slot, col)


def _carved_delta_frame(part, slot, r_in, r_out, z_lo, z_hi, color=None, cut=0.11, top_inset=0.0):
    """Watertight closed hollow triangular carved frame ring (monolithic stoneware groove/inlay)."""
    bm = part.bm
    in_lo = _chamfer_tri(r_in, cut)
    out_lo = _chamfer_tri(r_out, cut)
    in_hi = _chamfer_tri(r_in + top_inset, cut)
    out_hi = _chamfer_tri(r_out - top_inset, cut)
    n = len(in_lo)
    v_il = [bm.verts.new(Vector((x, y, z_lo))) for x, y in in_lo]
    v_ol = [bm.verts.new(Vector((x, y, z_lo))) for x, y in out_lo]
    v_ih = [bm.verts.new(Vector((x, y, z_hi))) for x, y in in_hi]
    v_oh = [bm.verts.new(Vector((x, y, z_hi))) for x, y in out_hi]
    faces = []
    for i in range(n):
        k = (i + 1) % n
        faces.append(bm.faces.new((v_ol[i], v_ol[k], v_oh[k], v_oh[i])))
        faces.append(bm.faces.new((v_il[k], v_il[i], v_ih[i], v_ih[k])))
        faces.append(bm.faces.new((v_oh[i], v_oh[k], v_ih[k], v_ih[i])))
        faces.append(bm.faces.new((v_il[i], v_il[k], v_ol[k], v_ol[i])))
    part.paint(faces, slot, color)
    return faces


def build():
    common.reset()
    # Luminous glazed petrol-teal stoneware matching enemy_swarm_remnant_ref.png
    common.SLOTS["ancient_enamel"] = {"color": "petrol", "rough": 0.50}
    # Canonical Old Works casting: edge=0.0 (neutral UV2.y=0.5), smooth carved stoneware chamfers, gentle AO!
    polish.enable(detail=1, subsurf=0, bevel=0.0, sharp_angle=44.0, edge=0.0, ao_strength=0.32)
    root = common.empty("SwarmRemnant")

    TEAL_MID = common.mix("petrol", "bone", 0.16)
    TEAL_DARK = common.mix("petrol", "charcoal", 0.34)
    GROOVE = common.mix("petrol", "charcoal", 0.52)
    BONE_TRIM = common.mix("petrol", "bone", 0.58)

    body = Part("RemnantBody")
    # 1. Monolithic sculpted bright petrol-teal cast-ceramic delta slab (ancient_enamel -> flashes on hit)
    # Leave color=None so vertex COLOR_0 stays (1,1,1) and does NOT square petrol*petrol in glTF/Cycles!
    _loft_delta(body, "ancient_enamel", [
        (0.65, -0.105, 0.11, None),   # stepped underside ceramic foot
        (0.71, -0.082, 0.11, None),   # lower ceramic bevel
        (0.74, -0.050, 0.11, None),   # lower outer wall
        (0.74,  0.048, 0.11, None),   # luminous petrol-teal outer wall
        (0.67,  0.098, 0.11, None),   # broad carved upper stoneware chamfer
        (0.60,  0.112, 0.11, None),   # recessed petrol-teal top deck
    ])

    # 2. Delicate carved stoneware accents (paint slot keeps exact vertex colors in Cycles & live Vulkan!)
    # Subtle underside ceramic plinth base shadow
    _carved_delta_frame(body, "paint", 0.59, 0.65, -0.112, -0.096, color=TEAL_DARK, cut=0.11, top_inset=0.005)
    # Crisp pale bone-celadon carved bevel highlight ledge framing the top perimeter (iconic NB3 rim!)
    _carved_delta_frame(body, "paint", 0.595, 0.648, 0.104, 0.118, color=BONE_TRIM, cut=0.11, top_inset=0.010)
    # Tight dark carved stoneware channel hugging cleanly around the #9DFF3C rune triangle (leaves broad petrol deck!)
    _carved_delta_frame(body, "paint", 0.305, 0.455, 0.108, 0.123, color=GROOVE, cut=0.12, top_inset=0.008)
    # Raised monolithic carved petrol-celadon triangular center capstone inside the glowing rune triangle
    _loft_delta(body, "paint", [
        (0.315, 0.108, 0.12, TEAL_MID),
        (0.285, 0.126, 0.12, TEAL_MID),
        (0.245, 0.135, 0.12, BONE_TRIM),
    ])

    bmesh.ops.recalc_face_normals(body.bm, faces=body.bm.faces[:])
    body.to_object(parent=root)

    # 3. Monolithic recessed #9DFF3C ancient-green triangular rune light inlay (RemnantSeam, ancient_light)
    seam = Part("RemnantSeam")
    _carved_delta_frame(seam, "ancient_light", 0.335, 0.422, 0.120, 0.144, color=None, cut=0.12, top_inset=0.012)
    bmesh.ops.recalc_face_normals(seam.bm, faces=seam.bm.faces[:])
    seam.to_object(parent=root)

    tris = common.tri_total(root)
    verts = sum(len(o.data.vertices) for o in common.tree(root) if o.type == "MESH")
    print("REMNANT TRIS", tris, "VERTS", verts, "DRAWS", 3)
    if tris > 1100 or verts > 2100:
        raise SystemExit("remnant exceeds enemy triangle/vertex budget")
    return root


if __name__ == "__main__":
    root = build()
    path = common.args()["out"] or os.path.join(common.MODELS, "world_one", "enemy_swarm_remnant.glb")
    common.export(root, path)
