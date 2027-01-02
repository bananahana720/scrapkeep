"""The skin of the Dam Warden's drum: models plates, rivets, welds and dents on a detailed copy and bakes them
onto the game's own drum. Run dw_eye_drum_torn.py after it: the torn drum takes its unwrap from here.

  python dw_eye_drum_skin.py [--size 2048] [--out folder] [--high file.blend]

Reads dw_eye_drum.glb, gives Drum and both dials one unwrap in the first UV set and writes the model again, with
  dw_eye_drum_n.png      OpenGL normals
  dw_eye_drum_wear.png   R how deep a place lies (1 is the open), G how far its edge sticks out (0.5 is flat)
Needs bpy 5 and numpy. Runs on the processor in a few minutes.
"""
import argparse
import math
import os
import random
import sys
import time

import bpy
import numpy as np
from mathutils import Vector, noise

import bmesh

HERE = os.path.dirname(os.path.abspath(__file__))
MODELS = os.path.normpath(os.path.join(HERE, "../../../assets/models/world_one"))
BAKED = ["Drum", "Dial_Front", "Dial_Back"]
VOXEL = 0.015
MARGIN_PX = 8
REACH = 0.09
SHEET = 0.08
dice = random.Random(1907)


def only(*obs, active=None):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in obs:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = active or obs[0]


def polar(radius, turn, along):
    """A place on the drum: its axle runs along Blender's Y."""
    return Vector((math.cos(turn) * radius, along, math.sin(turn) * radius))


def rivet(at, way, r=0.085):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=14, ring_count=8, radius=r, location=at)
    ob = bpy.context.object
    ob.scale = (1, 1, 0.8)
    ob.rotation_euler = Vector(way).to_track_quat("Z", "Y").to_euler()
    return ob


def bead(radius, along, thick=0.032):
    """A weld laid by hand: a ring that swells and thins with every dab."""
    points = 900
    curve = bpy.data.curves.new("bead", "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = thick
    curve.bevel_resolution = 2
    line = curve.splines.new("POLY")
    line.use_cyclic_u = True
    line.points.add(points - 1)
    for i, p in enumerate(line.points):
        a = math.tau * i / points
        dab = abs(math.sin(i * 0.55))
        p.co = (*polar(radius + 0.008 * noise.noise(Vector((a * 9, along, 0))), a, along), 1)
        p.radius = 0.72 + 0.45 * dab + 0.2 * noise.noise(Vector((a * 22, along, 3)))
    ob = bpy.data.objects.new("bead", curve)
    bpy.context.collection.objects.link(ob)
    return ob


def plate(r, a0, a1, y0, y1, thick=0.045):
    """One curved plate laid over the barrel."""
    n = max(4, int((a1 - a0) * 24))
    verts, faces = [], []
    for i in range(n + 1):
        a = a0 + (a1 - a0) * i / n
        for rad, y in ((r - 0.05, y0), (r + thick, y0), (r + thick, y1), (r - 0.05, y1)):
            verts.append(polar(rad, a, y))
    for i in range(n):
        for k in range(4):
            faces.append((i * 4 + k, i * 4 + (k + 1) % 4, i * 4 + 4 + (k + 1) % 4, i * 4 + 4 + k))
    faces += [(3, 2, 1, 0), tuple(n * 4 + k for k in range(4))]
    me = bpy.data.meshes.new("plate")
    me.from_pydata(verts, [], faces)
    ob = bpy.data.objects.new("plate", me)
    bpy.context.collection.objects.link(ob)
    return ob


def thicken(ob):
    """A sheet with an open rim, such as the socket of the lamp, has no inside. The voxels would fill it at random."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0005)
    todo = {f for e in bm.edges if e.is_boundary for f in e.link_faces}
    sheet = set(todo)
    while todo:
        todo = {g for f in todo for e in f.edges for g in e.link_faces} - sheet
        sheet |= todo
    print("SHEETS", ob.name, len(sheet), "of", len(bm.faces))
    if sheet:
        back = bmesh.ops.duplicate(bm, geom=list({v for f in sheet for v in f.verts}) + list({e for f in sheet for e in f.edges}) + list(sheet))
        rims = [(e, back["edge_map"][e]) for e in {e for f in sheet for e in f.edges} if e.is_boundary]
        for v in {v for f in sheet for v in f.verts}:
            back["vert_map"][v].co = v.co - v.normal * SHEET
        bmesh.ops.reverse_faces(bm, faces=[g for g in back["geom"] if isinstance(g, bmesh.types.BMFace)])
        for near, far in rims:
            bm.faces.new((near.verts[0], near.verts[1], back["vert_map"][near.verts[1]], back["vert_map"][near.verts[0]]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(ob.data)
    bm.free()


def detail_of(low):
    parts = []
    if low.name == "Drum":
        for side in (-1, 1):
            # The iron between the painted waist and the ends: eight plates, each a little prouder than the next.
            for k in range(8):
                mid = math.tau * k / 8
                half = math.tau / 16 - 0.055
                parts.append(plate(4.30, mid - half, mid + half, side * 1.26, side * 1.72, 0.03 + 0.02 * (k % 2)))
                for t in np.linspace(-half + 0.045, half - 0.045, 7):
                    parts.append(rivet(polar(4.335 + 0.02 * (k % 2), mid + t, side * 1.49), polar(1, mid + t, 0), 0.072))
            for k in range(56):
                a = math.tau * (k + 0.5) / 56
                parts.append(rivet(polar(4.60, a, side * 2.18), polar(1, a, 0)))
                parts.append(rivet(polar(4.50, a, side * 1.04), polar(1, a, 0), 0.07))
            for k in range(40):
                a = math.tau * (k + 0.5) / 40
                parts.append(rivet(polar(4.40, a, side * 2.66), (0, side, 0), 0.08))
            parts += [bead(4.32, side * 1.20), bead(4.32, side * 1.77, 0.038), bead(4.39, side * 0.885)]
            parts += [bead(3.315, side * 2.30, 0.03), bead(3.73, side * 2.52, 0.026)]
        # The waist was rolled from four sheets.
        for k in range(4):
            a = math.tau * k / 4
            parts.append(plate(4.38, a - 0.045, a + 0.045, -0.86, 0.86, 0.035))
            for y in np.linspace(-0.74, 0.74, 9):
                for t in (-0.023, 0.023):
                    parts.append(rivet(polar(4.415, a + t, y), polar(1, a + t, 0), 0.05))
    else:
        side = -1 if sum(v.co.y for v in low.data.vertices) < 0 else 1
        for k in range(60):
            a = math.tau * k / 60
            hour = k % 5 == 0
            bpy.ops.mesh.primitive_cube_add(size=1, location=polar(3.50 if hour else 3.58, a, side * 2.28))
            ob = bpy.context.object
            ob.scale = (0.26 if hour else 0.10, 0.06, 0.085 if hour else 0.035)
            ob.rotation_euler = (0, -a, 0)
            parts.append(ob)
    bpy.ops.object.select_all(action="DESELECT")
    base = low.copy()
    base.data = low.data.copy()
    bpy.context.collection.objects.link(base)
    thicken(base)
    only(base, *parts, active=base)
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.join()
    high = bpy.context.object
    high.name = low.name + "_high"
    mod = high.modifiers.new("one", "REMESH")
    mod.mode, mod.voxel_size, mod.use_smooth_shade = "VOXEL", VOXEL if low.name == "Drum" else 0.014, True
    bpy.ops.object.modifier_apply(modifier="one")
    mod = high.modifiers.new("soft", "SMOOTH")
    mod.factor, mod.iterations = 0.5, 12
    bpy.ops.object.modifier_apply(modifier="soft")
    knock(high, low.name == "Drum")
    return high


def knock(high, iron):
    """Years of blows: broad dents, a hammered skin, and deep gouges that run where it scraped along the gates."""
    me = high.data
    co = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    n = np.empty(len(me.vertices) * 3, np.float32)
    me.vertex_normals.foreach_get("vector", n)
    n = n.reshape(-1, 3)
    push = np.zeros(len(co), np.float32)
    rng = np.random.default_rng(1907)
    for _ in range(90 if iron else 26):
        at = co[rng.integers(len(co))]
        size = rng.uniform(0.10, 0.34)
        d = np.linalg.norm(co - at, axis=1) / size
        push -= np.where(d < 1, (1 - d ** 2) ** 2, 0) * size * rng.uniform(0.05, 0.13)
        push += np.exp(-((d - 1.05) / 0.16) ** 2) * size * 0.012
    if iron:
        for _ in range(60):
            at = co[rng.integers(len(co))]
            way = np.cross(rng.normal(size=3), at / max(np.linalg.norm(at), 1e-3))
            way /= np.linalg.norm(way)
            rel = co - at
            along = rel @ way
            off = np.linalg.norm(rel - along[:, None] * way, axis=1)
            long = rng.uniform(0.15, 0.6)
            push -= np.exp(-(off / 0.016) ** 2) * np.clip(1 - (along / long) ** 2, 0, 1) * rng.uniform(0.008, 0.02)
    for wave, deep in ((0.9, 0.010), (0.21, 0.0035)):
        k = rng.normal(size=(14, 3)) / wave * 3
        push += (np.sin(co @ k.T.astype(np.float32) + rng.uniform(0, 6.3, 14)).sum(1) / 14 ** 0.5 * deep * 0.5).astype(np.float32)
    me.vertices.foreach_set("co", (co + n * push[:, None]).ravel())
    me.update()


def unwrap(lows):
    """The model's corners are split for its shading. The unwrap needs them whole, so a welded copy takes it."""
    whole = []
    for ob in lows:
        while ob.data.uv_layers:
            ob.data.uv_layers.remove(ob.data.uv_layers[0])
        ob.data.uv_layers.new(name="UVMap")
        copy = ob.copy()
        copy.data = ob.data.copy()
        bpy.context.collection.objects.link(copy)
        bm = bmesh.new()
        bm.from_mesh(copy.data)
        weld = {}
        for v in bm.verts:
            weld.setdefault(tuple(round(c, 4) for c in v.co), v)
        targets = {v: weld[tuple(round(c, 4) for c in v.co)] for v in bm.verts}
        bmesh.ops.weld_verts(bm, targetmap={v: t for v, t in targets.items() if v is not t})
        bm.to_mesh(copy.data)
        bm.free()
        if len(copy.data.loops) != len(ob.data.loops):
            raise SystemExit(f"{ob.name}: the weld lost faces, {len(ob.data.polygons)} -> {len(copy.data.polygons)}")
        whole.append(copy)
    only(*whole)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(58), island_margin=0.0, area_weight=0.6)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(rotate=True, margin_method="FRACTION", margin=MARGIN_PX / 2048, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")
    for ob, copy in zip(lows, whole):
        uv = np.empty(len(copy.data.loops) * 2, np.float32)
        copy.data.uv_layers.active.data.foreach_get("uv", uv)
        ob.data.uv_layers.active.data.foreach_set("uv", uv)
        bpy.data.objects.remove(copy)


def image_node(ob, image, name="bake"):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    node = mat.node_tree.nodes.new("ShaderNodeTexImage")
    node.image = image
    mat.node_tree.nodes.active = node
    ob.data.materials.clear()
    ob.data.materials.append(mat)


def pointed(ob):
    """Shows how far a place sticks out, for the bake of the edges."""
    mat = bpy.data.materials.new("pointed")
    mat.use_nodes = True
    t = mat.node_tree
    t.nodes.clear()
    geo, glow, out = (t.nodes.new(k) for k in ("ShaderNodeNewGeometry", "ShaderNodeEmission", "ShaderNodeOutputMaterial"))
    t.links.new(geo.outputs["Pointiness"], glow.inputs["Color"])
    t.links.new(glow.outputs[0], out.inputs[0])
    ob.data.materials.clear()
    ob.data.materials.append(mat)


def bake(pairs, kind, size, samples):
    image = bpy.data.images.new(kind, size, size, alpha=False, float_buffer=True)
    image.colorspace_settings.name = "Non-Color"
    bpy.context.scene.cycles.samples = samples
    for i, (low, high) in enumerate(pairs):
        image_node(low, image)
        for other_low, other_high in pairs:
            other_high.hide_render = kind != "AO" and other_high != high
            other_low.hide_render = other_low != low
        only(high, low, active=low)
        bpy.ops.object.bake(type=kind, use_selected_to_active=True, cage_extrusion=REACH, max_ray_distance=REACH * 2.4,
                            margin=MARGIN_PX, margin_type="EXTEND", use_clear=i == 0, normal_space="TANGENT",
                            normal_r="POS_X", normal_g="POS_Y", normal_b="POS_Z")
    px = np.empty(size * size * 4, np.float32)
    image.pixels.foreach_get(px)
    return px.reshape(size, size, 4)[::-1, :, :3]


def main():
    from PIL import Image

    ap = argparse.ArgumentParser()
    ap.add_argument("--size", type=int, default=2048)
    ap.add_argument("--out", default=MODELS)
    ap.add_argument("--high")
    a = ap.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:])
    os.makedirs(a.out, exist_ok=True)
    t0 = time.time()

    def told(what):
        print(f"[{time.time() - t0:5.0f} s] {what}", flush=True)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS, "dw_eye_drum.glb"), merge_vertices=False)
    lows = [bpy.data.objects[n] for n in BAKED]
    unwrap(lows)
    told("unwrapped")
    pairs = [(low, detail_of(low)) for low in lows]
    told("modelled " + ", ".join(f"{h.name} {len(h.data.polygons)}" for _, h in pairs))
    if a.high:
        bpy.ops.wm.save_as_mainfile(filepath=a.high)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.use_denoising = False
    scene.world = scene.world or bpy.data.worlds.new("w")
    scene.world.light_settings.distance = 0.9
    kept = {low.name: list(low.data.materials) for low in lows}
    normal = bake(pairs, "NORMAL", a.size, 4)
    told("normals")
    half = a.size // 2
    sky = bake(pairs, "AO", half, 48)[..., 0]
    told("occlusion")
    for _, high in pairs:
        pointed(high)
    edge = bake(pairs, "EMIT", half, 4)[..., 0]
    told("edges")
    known = edge > 0.01
    mid = np.median(edge[known])
    edge = np.where(known, np.clip(0.5 + (edge - mid) * 9.0, 0, 1), 0.5)
    # A ray that met the detailed copy from behind, deep in a dent or under a bolt, brings a normal that points into
    # the iron. Such a place is flat and half open, not black.
    missed = normal[..., 2] < 0.5
    normal[missed] = (0.5, 0.5, 1.0)
    missed = missed.reshape(half, 2, half, 2).any((1, 3))
    sky[missed] = np.maximum(sky[missed], 0.5)
    Image.fromarray((np.clip(normal, 0, 1) * 255).round().astype(np.uint8)).save(os.path.join(a.out, "dw_eye_drum_n.png"))
    wear = np.stack([np.clip(sky, 0, 1), edge, np.zeros_like(edge)], 2)
    Image.fromarray((wear * 255).round().astype(np.uint8)).save(os.path.join(a.out, "dw_eye_drum_wear.png"))
    for low in lows:
        low.data.materials.clear()
        for m in kept[low.name]:
            low.data.materials.append(m)
    for _, high in pairs:
        bpy.data.objects.remove(high)
    # The fight paints the dials itself, so their old pictures stay home.
    for m in bpy.data.materials:
        if m.use_nodes:
            for node in [n for n in m.node_tree.nodes if n.type in ("TEX_IMAGE", "NORMAL_MAP")]:
                m.node_tree.nodes.remove(node)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=os.path.join(a.out, "dw_eye_drum.glb"), use_selection=True, export_yup=True,
                              export_apply=False, export_vertex_color="ACTIVE", export_all_vertex_colors=True, export_tangents=False)
    told("written")


if __name__ == "__main__":
    main()
