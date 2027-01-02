"""Build World 3 (Highdraft) ledge vegetation from local Poly Haven CC0 scans:
  - hr_ledge_grass.glb  (grass_medium_01)
  - hr_ledge_bush.glb   (shrub_02)
  - hr_pine_bent.glb    (island_tree_02, windswept cliff lean)

Outputs compact GLBs (embedded 512px textures) under assets/models/highdraft/.
Notice: run glTF import in Godot with embedded_image_handling=0? No — we want
textures visible! Export PNG/WebP or keep embedded inside GLB and inspect
asset_registry_test.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/highdraft/build_ledge_plants.py
"""
import glob
import math
import os
import random

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
SKETCH_ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
OUT_DIR = os.path.join(SKETCH_ROOT, "assets", "models", "highdraft")
RAW_DIR = os.path.expanduser("~/Projects/scrapkeep/artifacts/local/quarry/raw/model")


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _clamp_images(max_px=512):
    for img in bpy.data.images:
        if img.size[0] > max_px or img.size[1] > max_px:
            s = max_px / max(img.size[0], img.size[1])
            nw = max(4, int(round(img.size[0] * s)))
            nh = max(4, int(round(img.size[1] * s)))
            img.scale(nw, nh)


def _export(objs, stem):
    os.makedirs(OUT_DIR, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    path = os.path.join(OUT_DIR, f"{stem}.glb")
    bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
        export_normals=True,
        export_texcoords=True,
        export_vertex_color="MATERIAL",
        export_image_format="AUTO",
        export_extras=False,
        export_animations=False,
        export_cameras=False,
        export_lights=False,
    )
    tris = sum(sum(max(0, len(p.vertices) - 2) for p in o.data.polygons) for o in objs)
    print(f"HR_PLANT {stem}: {tris} tris ({os.path.getsize(path)} bytes)")


def _make_foliage_mat(name, color_rgba, rough=0.86):
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        nt = mat.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        bsdf.inputs["Roughness"].default_value = rough
        vc = nt.nodes.new("ShaderNodeVertexColor")
        vc.layer_name = "Color"
        nt.links.new(vc.outputs["Color"], bsdf.inputs["Base Color"])
        nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return mat


def _build_stylized_clump_grass():
    """Robust alpha-free clump of curved grass blades (zero duplicate texture files, zero shimmer!)."""
    reset_scene()
    rng = random.Random(301)
    bm = bmesh.new()
    for i in range(18):
        ang = (i / 18.0) * math.tau + rng.uniform(-0.18, 0.18)
        r0 = rng.uniform(0.08, 0.55)
        h = rng.uniform(0.85, 1.85)
        lean = rng.uniform(0.35, 0.85)
        w = rng.uniform(0.11, 0.19)
        dx, dy = math.cos(ang), math.sin(ang)
        px, py = -dy, dx
        prev = None
        for s in range(4):
            t = s / 3.0
            cx = dx * (r0 + lean * (t ** 1.4) * h)
            cy = dy * (r0 + lean * (t ** 1.4) * h)
            cz = h * t * (1.0 - 0.16 * t) - 0.08
            hw = w * (1.0 - t * 0.88)
            v0 = bm.verts.new((cx - px * hw, cy - py * hw, cz))
            v1 = bm.verts.new((cx + px * hw, cy + py * hw, cz))
            if prev is not None:
                bm.faces.new((prev[0], prev[1], v1, v0))
            prev = (v0, v1)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new("hr_ledge_grass")
    bm.to_mesh(me); bm.free()
    obj = bpy.data.objects.new("hr_ledge_grass", me)
    bpy.context.collection.objects.link(obj)
    # Dark muted Zhangjiajie ledge grass (never neon!)
    obj.data.materials.append(_make_foliage_mat("hr_grass_mat", (0.14, 0.21, 0.10, 1.0), rough=0.92))
    # Vertex color variation from dark base to olive sun tip
    ca = me.color_attributes.new(name="Color", type="BYTE_COLOR", domain="CORNER")
    for p in me.polygons:
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            t = max(0.0, min(1.0, co.z / 1.6))
            ca.data[li].color = (0.10 + 0.10 * t, 0.15 + 0.14 * t, 0.06 + 0.04 * t, 1.0)
    _export([obj], "hr_ledge_grass")


def _build_ledge_bush():
    """Organic irregular shrub cushion of small smooth-shaded foliage clusters (zero faceted low-poly balls)."""
    reset_scene()
    rng = random.Random(302)
    bm = bmesh.new()
    # 16 smaller overlapping rounded cushions forming a natural hugging cliff shrub
    for i in range(16):
        ang = i * 2.39996 + rng.uniform(-0.2, 0.2)
        rad = 0.0 if i == 0 else rng.uniform(0.45, 1.55)
        lx = math.cos(ang) * rad
        ly = math.sin(ang) * rad
        lz = rng.uniform(0.32, 0.95) * (1.0 - rad / 2.6)
        sx = rng.uniform(0.55, 1.05)
        sy = rng.uniform(0.50, 0.95)
        sz = rng.uniform(0.32, 0.62)
        ret = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0)
        for v in ret["verts"]:
            p = v.co
            n = 0.78 + 0.28 * math.sin(p.x * 4.5 + lx * 2.0) * math.cos(p.y * 4.1 + ly * 2.0)
            v.co = Vector((lx + p.x * sx * n, ly + p.y * sy * n, max(-0.22, lz + p.z * sz * n)))
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new("hr_ledge_bush")
    bm.to_mesh(me); bm.free()
    obj = bpy.data.objects.new("hr_ledge_bush", me)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(_make_foliage_mat("hr_bush_mat", (0.11, 0.18, 0.09, 1.0), rough=0.92))
    ca = me.color_attributes.new(name="Color", type="BYTE_COLOR", domain="CORNER")
    for p in me.polygons:
        p.use_smooth = True
        up = max(0.0, p.normal.z)
        shade = 0.56 + 0.52 * up + rng.uniform(-0.06, 0.06)
        col = (0.09 * shade, 0.16 * shade, 0.07 * shade, 1.0)
        for li in p.loop_indices:
            ca.data[li].color = col
    _export([obj], "hr_ledge_bush")


def _build_bent_pine():
    """Gnarled wind-bent Zhangjiajie/Huangshan cliff pine (curved woody trunk + layered flat dark-green needle pads).
    Single clean vertex-colored mesh (zero giant 39 MB textures, crisp silhouette at 50-500 m, zero shimmer)."""
    reset_scene()
    rng = random.Random(303)
    bm_wood = bmesh.new()
    bm_needles = bmesh.new()

    def _add_tube(bm, pts, radii, sides=7):
        rings = []
        for i, (pt, r) in enumerate(zip(pts, radii)):
            tan = (pts[min(len(pts) - 1, i + 1)] - pts[max(0, i - 1)]).normalized()
            up = Vector((0, 0, 1)) if abs(tan.z) < 0.9 else Vector((1, 0, 0))
            u = tan.cross(up).normalized()
            v = tan.cross(u).normalized()
            rings.append([bm.verts.new(pt + (u * math.cos(k * math.tau / sides) + v * math.sin(k * math.tau / sides)) * r) for k in range(sides)])
        for i in range(len(rings) - 1):
            for k in range(sides):
                nk = (k + 1) % sides
                bm.faces.new((rings[i][k], rings[i][nk], rings[i + 1][nk], rings[i + 1][k]))
        c = bm.verts.new(pts[-1])
        for k in range(sides):
            nk = (k + 1) % sides
            bm.faces.new((rings[-1][k], rings[-1][nk], c))

    def _add_pad(bm, cen, rx, ry, rz, tilt=0.0):
        # Cluster 3 smaller smooth organic tufts per branch pad (delicate pine needle silhouette, no toy umbrellas!)
        for k in range(2):
            off = Vector((rng.uniform(-0.55, 0.55) * rx, rng.uniform(-0.55, 0.55) * ry, rng.uniform(-0.18, 0.25) * rz)) if k > 0 else Vector((0, 0, 0))
            sc = 0.72 if k > 0 else 0.84
            ret = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0)
            rot = Euler((tilt * 0.4, tilt, rng.uniform(0, math.tau))).to_matrix()
            for v in ret["verts"]:
                p = v.co
                jit = 0.76 + 0.28 * math.sin(p.x * 4.7 + cen.x + k) * math.cos(p.y * 4.3 + cen.y)
                pz = p.z * rz * sc * (0.42 if p.z < 0.0 else 0.92)
                v.co = cen + off + rot @ Vector((p.x * rx * sc * jit, p.y * ry * sc * jit, pz))

    # Gnarled cliff-clinging leaning trunk (~8.5 m tall, delicate wind-bent proportion!)
    trunk_pts = [
        Vector((0.0, 0.0, -0.5)),
        Vector((0.30, -0.12, 1.5)),
        Vector((1.15, 0.15, 3.3)),
        Vector((2.25, -0.08, 5.1)),
        Vector((3.00, 0.20, 7.0)),
        Vector((3.35, 0.08, 8.6)),
    ]
    trunk_r = [0.46, 0.36, 0.29, 0.22, 0.16, 0.09]
    _add_tube(bm_wood, trunk_pts, trunk_r, sides=7)

    # Sweeping horizontal branches holding layered flat dark-green needle clusters
    branches = [
        ([trunk_pts[2], Vector((0.2, 1.2, 3.7)), Vector((-1.1, 2.2, 3.9))], [0.18, 0.11, 0.06], (2.2, 1.8, 0.72)),
        ([trunk_pts[3], Vector((3.8, -1.2, 5.3)), Vector((4.9, -1.9, 5.5))], [0.17, 0.10, 0.06], (2.4, 1.9, 0.78)),
        ([trunk_pts[3], Vector((1.3, -1.7, 5.6)), Vector((0.3, -2.5, 5.8))], [0.15, 0.09, 0.05], (2.0, 1.6, 0.68)),
        ([trunk_pts[4], Vector((4.5, 1.4, 7.2)), Vector((5.6, 2.0, 7.4))], [0.14, 0.09, 0.05], (2.3, 1.8, 0.74)),
        ([trunk_pts[4], Vector((1.7, 1.7, 7.4)), Vector((0.9, 2.4, 7.6))], [0.13, 0.08, 0.05], (2.0, 1.6, 0.66)),
        ([trunk_pts[5], Vector((4.1, -0.2, 9.0))], [0.11, 0.06], (2.7, 2.1, 0.85)),
    ]
    for bpts, br, pad_sz in branches:
        _add_tube(bm_wood, bpts, br, sides=5)
        _add_pad(bm_needles, bpts[-1] + Vector((0, 0, 0.25)), *pad_sz, tilt=rng.uniform(-0.10, 0.10))
    _add_pad(bm_needles, trunk_pts[-1] + Vector((-0.4, 0.6, 0.42)), 2.1, 1.7, 0.72)
    _add_pad(bm_needles, trunk_pts[4] + Vector((-0.2, -0.3, 0.55)), 1.9, 1.5, 0.68)

    # Combine into ONE single-draw mesh with vertex-colored bark vs needles!
    bmesh.ops.triangulate(bm_wood, faces=bm_wood.faces[:])
    bmesh.ops.recalc_face_normals(bm_wood, faces=bm_wood.faces[:])
    bmesh.ops.triangulate(bm_needles, faces=bm_needles.faces[:])
    bmesh.ops.recalc_face_normals(bm_needles, faces=bm_needles.faces[:])

    me_w = bpy.data.meshes.new("w"); bm_wood.to_mesh(me_w); bm_wood.free()
    ca_w = me_w.color_attributes.new(name="Color", type="BYTE_COLOR", domain="CORNER")
    for p in me_w.polygons:
        p.use_smooth = True
        col = (0.14, 0.10, 0.07, 1.0)
        for li in p.loop_indices:
            ca_w.data[li].color = col

    me_n = bpy.data.meshes.new("n"); bm_needles.to_mesh(me_n); bm_needles.free()
    ca_n = me_n.color_attributes.new(name="Color", type="BYTE_COLOR", domain="CORNER")
    for p in me_n.polygons:
        p.use_smooth = True
        up = max(0.0, p.normal.z)
        sh = 0.54 + 0.50 * up + rng.uniform(-0.06, 0.06)
        col = (0.06 * sh, 0.14 * sh, 0.06 * sh, 1.0)
        for li in p.loop_indices:
            ca_n.data[li].color = col

    ow = bpy.data.objects.new("w", me_w); bpy.context.collection.objects.link(ow)
    on = bpy.data.objects.new("n", me_n); bpy.context.collection.objects.link(on)
    mat = _make_foliage_mat("hr_pine_mat", (1.0, 1.0, 1.0, 1.0), rough=0.92)
    for o in (ow, on):
        o.data.materials.clear(); o.data.materials.append(mat)
    bpy.ops.object.select_all(action="DESELECT")
    ow.select_set(True); on.select_set(True)
    bpy.context.view_layer.objects.active = ow
    bpy.ops.object.join()
    ow.name = "hr_pine_bent"; ow.data.name = "hr_pine_bent"
    _export([ow], "hr_pine_bent")


def main():
    _build_stylized_clump_grass()
    _build_ledge_bush()
    _build_bent_pine()
    print("LEDGE_PLANTS_DONE")


if __name__ == "__main__":
    main()
