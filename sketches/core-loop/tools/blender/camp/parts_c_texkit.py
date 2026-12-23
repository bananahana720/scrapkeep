"""Shared textured-prop helpers for Camp's evolving hero props (boot, bean, jar).

Embeds crisp PIL-generated PNG textures straight into self-contained GLBs (packed images),
writes clean UV coordinates + single white COLOR_0 layer, and enables smooth shading
so curved silhouettes show zero facets at 3 m.
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, "..", "..", "..", "..", ".."))
TEX_DIR = os.path.join(REPO, "artifacts", "local", "partc_tex")


def ensure_uv(bm):
    uv = bm.loops.layers.uv.get("UVMap")
    if uv is None:
        uv = bm.loops.layers.uv.new("UVMap")
    return uv


def uv_cyl_height(bm, faces, z_min, z_max, center=(0.0, 0.0), rot_offset=0.0, v_flip=False):
    uv = ensure_uv(bm)
    cx, cy = center
    dz = max(1e-5, z_max - z_min)
    for f in faces:
        # Handle seam wrap cleanly per face.
        angs = [math.atan2(l.vert.co.y - cy, l.vert.co.x - cx) + rot_offset for l in f.loops]
        us = [(a / (2.0 * math.pi)) % 1.0 for a in angs]
        if max(us) - min(us) > 0.5:
            us = [u + 1.0 if u < 0.5 else u for u in us]
        for l, u in zip(f.loops, us):
            v = max(0.0, min(1.0, (l.vert.co.z - z_min) / dz))
            if v_flip:
                v = 1.0 - v
            l[uv].uv = (u, v)


def uv_sphere(bm, faces, center=(0.0, 0.0, 0.0)):
    uv = ensure_uv(bm)
    c = Vector(center)
    for f in faces:
        us = []
        vs = []
        for l in f.loops:
            d = (l.vert.co - c)
            ln = max(1e-5, d.length)
            u = (math.atan2(d.y, d.x) / (2.0 * math.pi)) % 1.0
            v = 0.5 + math.asin(max(-1.0, min(1.0, d.z / ln))) / math.pi
            us.append(u)
            vs.append(v)
        if max(us) - min(us) > 0.5:
            us = [u + 1.0 if u < 0.5 else u for u in us]
        for l, u, v in zip(f.loops, us, vs):
            l[uv].uv = (u, v)


def smooth_faces(faces):
    for f in faces:
        f.smooth = True


def make_textured_material(name, tex_file=None, rgb=(1.0, 1.0, 1.0), rough=0.65, metal=0.0, alpha=1.0):
    """Creates a clean Principled BSDF material with optional packed PNG texture & alpha blend."""
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    if tex_file:
        path = os.path.join(TEX_DIR, tex_file)
        if not os.path.exists(path):
            raise FileNotFoundError(f"Missing texture {path}")
        img = bpy.data.images.load(path, check_existing=True)
        img.pack()
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    if alpha < 0.999:
        bsdf.inputs["Alpha"].default_value = alpha
        if hasattr(mat, "blend_method"):
            mat.blend_method = "BLEND"
        if hasattr(mat, "surface_render_method"):
            mat.surface_render_method = "BLENDED"
        mat.use_backface_culling = False
    return mat


def bind_obj_material(obj, slot_name, mat_maker):
    """Assigns a custom textured/glass material onto an exported object matching slot_name."""
    mat = mat_maker()
    for i, m in enumerate(obj.data.materials):
        if m and m.name == slot_name:
            obj.data.materials[i] = mat
            return
    # Also scan children recursively
    for ch in obj.children:
        bind_obj_material(ch, slot_name, mat_maker)
