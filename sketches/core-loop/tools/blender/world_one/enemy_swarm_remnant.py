"""Old Works Swarm Remnant: monolithic zero-bolt angular carved petrol-teal stoneware delta slab.

STRICT OLD WORKS ZERO-BOLT LAW: zero bolts, zero rivets, zero welds, zero metal bands/collars, zero blue glow.
Crisp stepped stoneware plinth, angular 45-deg carved top bevel facets, subtle weathered ceramic edge
(never chalky cream), and a razor-sharp narrow recessed #9DFF3C ancient-green rune groove.
Local actor origin, metres, Blender -Y faces Godot +Z.
blender -b --factory-startup --python-exit-code 1 -P enemy_swarm_remnant.py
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


def _delta_outline(radius, cut=0.065):
    """Crisp angular architectural equilateral delta with tight mitered stoneware corner bevels."""
    corners = [
        (0.0, -radius),
        (math.sqrt(3.0) * 0.5 * radius, 0.5 * radius),
        (-math.sqrt(3.0) * 0.5 * radius, 0.5 * radius),
    ]
    outline = []
    for i, p in enumerate(corners):
        prev_p = corners[i - 1]
        next_p = corners[(i + 1) % 3]
        p_a = tuple(p[k] * (1.0 - cut) + prev_p[k] * cut for k in range(2))
        p_b = tuple(p[k] * (1.0 - cut) + next_p[k] * cut for k in range(2))
        outline.extend([p_a, p_b])
    return outline


def _loft_delta(part, slot, profiles, color=None):
    """Watertight monolithic stepped angular delta stoneware shell from stacked (radius, z, cut, col) profiles."""
    bm = part.bm
    rings = []
    for r, z, cut, _col in profiles:
        pts = _delta_outline(r, cut)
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


def _carved_delta_frame(part, slot, r_in, r_out, z_lo, z_hi, color=None, cut=0.065, top_inset=0.0):
    """Watertight closed angular triangular carved ceramic frame / recessed rune groove."""
    bm = part.bm
    in_lo = _delta_outline(r_in, cut)
    out_lo = _delta_outline(r_out, cut)
    in_hi = _delta_outline(r_in + top_inset, cut)
    out_hi = _delta_outline(r_out - top_inset, cut)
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
    common.SLOTS["ancient_enamel"] = {"color": "petrol", "rough": 0.52}
    # Crisp angular carved stoneware facets (sharp_angle=28 keeps every bevel plane razor-crisp, edge=0.0!)
    polish.enable(detail=1, subsurf=0, bevel=0.0, sharp_angle=28.0, edge=0.0, ao_strength=0.36)
    root = common.empty("SwarmRemnant")

    PLINTH_DARK = common.mix("petrol", "charcoal", 0.56)
    GROOVE_DARK = common.mix("petrol", "charcoal", 0.68)
    TEAL_CARVED = common.mix("petrol", "bone", 0.12)
    STONE_EDGE = common.mix("petrol", "bone", 0.28)  # subtle weathered ceramic edge — ZERO chalky cream halo!

    body = Part("RemnantBody")
    # 1. Monolithic angular stepped petrol-teal stoneware delta monolith (ancient_enamel -> flashes on hit)
    # color=None keeps vertex COLOR_0 = (1,1,1) so glTF/Cycles never squares petrol*petrol!
    _loft_delta(body, "ancient_enamel", [
        (0.71, -0.072, 0.065, None),  # crisp seated waist above stepped dark plinth
        (0.74, -0.056, 0.065, None),  # flared angular lower ceramic flange
        (0.74,  0.046, 0.065, None),  # planar vertical cast-ceramic slab wall
        (0.65,  0.098, 0.065, None),  # crisp 45-degree architectural carved upper bevel facet
        (0.58,  0.105, 0.065, None),  # planar recessed stoneware top deck
    ])

    # 2. Stepped monolithic dark stoneware plinth & crisp recessed rune trough (paint slot, ZERO bolts/metal!)
    # Stepped angular dark stoneware base plinth (matches NB3 dark recessed bottom plinth!)
    _loft_delta(body, "paint", [
        (0.695, -0.112, 0.065, PLINTH_DARK),
        (0.720, -0.095, 0.065, PLINTH_DARK),
        (0.715, -0.070, 0.065, PLINTH_DARK),
    ])
    # Subtle crisp weathered stoneware top-bevel ridge (toned-down teal-stone — never blows out in Vulkan!)
    _carved_delta_frame(body, "paint", 0.618, 0.648, 0.098, 0.111, color=STONE_EDGE, cut=0.065, top_inset=0.006)
    # Recessed dark carved stoneware groove framing the narrow #9DFF3C rune channel
    _carved_delta_frame(body, "paint", 0.318, 0.432, 0.098, 0.113, color=GROOVE_DARK, cut=0.070, top_inset=0.004)
    # Flat angular carved petrol stoneware inner triangular centerpiece flush with top deck
    _loft_delta(body, "paint", [
        (0.326, 0.096, 0.070, GROOVE_DARK),
        (0.314, 0.110, 0.070, TEAL_CARVED),
        (0.292, 0.115, 0.070, TEAL_CARVED),
    ])

    bmesh.ops.recalc_face_normals(body.bm, faces=body.bm.faces[:])
    body.to_object(parent=root)

    # 3. Razor-sharp narrow RECESSED #9DFF3C ancient-green triangular rune inlay (NOT a puffy raised ring!)
    seam = Part("RemnantSeam")
    _carved_delta_frame(seam, "ancient_light", 0.358, 0.392, 0.104, 0.118, color=None, cut=0.070, top_inset=0.005)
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
