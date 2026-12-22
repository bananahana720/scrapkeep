"""Broken basalt crust for the Sinkhole's tubes: eight plates, four groups of columns and their rubble, each modelled twice
(a dense version with joints, chips and dust, and a light one that carries its shape), baked to one shared atlas, then laid
along the banks of a wash as the pieces lava_wash, lava_wash_short and gallery_wash.

How it is laid. Lava cooled into a crust over a tube, the tube emptied and the crust fell in. The road runs where it is
gone. Along both edges lie two broken rows: the inner one tipped down toward the road, plate leaning on plate, the outer one
tumbled any way, and between them stand the heads of the columns they broke from. Rubble fills the gaps.

What it keeps from sinkhole_tubes.py, whose wash profile and conventions it uses:
  - The ride is the baked terrain. Nothing is drawn on the floor or the bank: the bank carries the speed glaze, out to
    12.74 m from the middle (the tube_glaze row), and the crust begins behind it.
  - The -col mesh is the two blocks buried under the floor, for the seat fit. Nothing here can be hit.

Axes: the pieces are the park family's (+Y up, ride along +Z, entry lip at the origin). Plates and columns are modelled
lying on Blender's XY plane with +Z up.

Run:
  SCRAPKEEP_CYCLES=3060 blender -b --factory-startup --threads 8 --python-exit-code 1 --python \
    sketches/core-loop/tools/blender/park/basalt_crust.py -- [--bake] [--out DIR] [--work DIR]
--bake models and bakes the atlas again (about two minutes); without it the kept parts file is laid out anew.
"""
import argparse
import math
from pathlib import Path
import random
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector, noise
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent))
import common
import cycles_device
import sinkhole_tubes as tubes

SKETCH = HERE.parents[2]
MODELS = SKETCH / "assets/models"
TEXTURES = SKETCH / "assets/textures/pbr"
ATLAS = 2048
APART = 16.0

# half length, half width, thickness, corners broken off, seed
PLATES = {
    "plate_1": (3.1, 2.15, 0.75, 1, 11),
    "plate_2": (2.4, 2.05, 0.60, 2, 23),
    "plate_3": (3.7, 2.10, 0.85, 1, 37),
    "plate_4": (2.0, 2.15, 0.70, 1, 41),
    "plate_5": (2.8, 1.60, 0.55, 2, 59),
    "plate_6": (1.6, 1.85, 0.60, 1, 67),
    "plate_7": (3.9, 2.60, 0.90, 2, 79),
    "plate_8": (1.9, 1.10, 0.50, 1, 83),
}
# half length, half width, lowest and highest head, column radius, seed. The two stands are the tall ones.
COLUMNS = {
    "heads_1": (3.0, 1.7, 0.5, 2.3, 0.52, 101),
    "heads_2": (2.2, 1.9, 0.4, 1.9, 0.46, 113),
    "stand_1": (1.75, 1.7, 4.2, 11.0, 0.50, 127),
    "stand_2": (1.8, 1.65, 3.4, 10.4, 0.55, 139),
}
RUBBLE = {"rubble_1": (0.50, 0.38, 0.5, 2, 151), "rubble_2": (0.38, 0.36, 0.36, 1, 163), "rubble_3": (0.68, 0.34, 0.42, 1, 173)}
LOW_TRIS = {"plate": 170, "rubble": 26}
FOOT_M = 1.2

FRESH = np.array([0.215, 0.215, 0.232])
WORN = np.array([0.345, 0.325, 0.305])
DUST = np.array([0.335, 0.262, 0.196])
JOINT = np.array([0.105, 0.098, 0.096])

GLAZE_EDGE_M = 12.74
SIDE_TRIS = 3950
# Vertex colour cannot pass 1 in a GLB, so tones are kept at this share and basalt_crust.gdshader divides by it.
TONE_KEEP = 0.7
SPECS = {
    "lava_wash": {"length": 54.0, "depth": 4.0, "width": 26.0, "seed": 5, "tint": (1.0, 1.0, 1.0)},
    "lava_wash_short": {"length": 24.0, "depth": 4.0, "width": 26.0, "seed": 29, "tint": (1.0, 1.0, 1.0)},
    "gallery_wash": {"length": 54.0, "depth": 4.0, "width": 26.0, "seed": 43, "tint": (1.10, 1.16, 1.06)},
}


def mix(a, b, t):
    return a + (b - a) * t


def smooth(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def cell(x, y, size, seed):
    """The column joint nearest a point seen from above: metres to it, and a number that is the column's own."""
    dist, points = noise.voronoi(Vector((x / size + seed * 3.1, y / size - seed * 1.7, seed * 0.37)))
    own = points[0]
    return (dist[1] - dist[0]) * size * 0.5, (math.sin(own.x * 127.1 + own.y * 311.7 + own.z * 74.7) * 43758.5453) % 1.0


def fractal(p, scale, octaves=4):
    return noise.fractal(p * scale, 0.9, 2.1, octaves)


def new_object(name, bm):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def outline(half_x, half_y, broken, rng):
    """A four-sided piece of a sheet that cracked: long straight breaks, a kink in each, some corners gone."""
    square = [Vector((sx * half_x * rng.uniform(0.84, 1.04), sy * half_y * rng.uniform(0.86, 1.04), 0.0)) for sx, sy in ((1, 1), (-1, 1), (-1, -1), (1, -1))]
    gone = set(rng.sample(range(4), broken))
    out = []
    for k in range(4):
        here, before, after = square[k], square[k - 1], square[(k + 1) % 4]
        if k in gone:
            out += [here.lerp(before, rng.uniform(0.18, 0.40)), here.lerp(after, rng.uniform(0.18, 0.40))]
        else:
            out.append(here)
        middle = here.lerp(after, rng.uniform(0.42, 0.58))
        out.append(middle * rng.uniform(0.90, 1.03))
    return out


def remeshed(obj, voxel):
    mod = obj.modifiers.new("Remesh", "REMESH")
    mod.mode = "VOXEL"
    mod.voxel_size = voxel
    apply(obj, "Remesh")


def apply(obj, name):
    with bpy.context.temp_override(object=obj, active_object=obj, selected_objects=[obj]):
        bpy.ops.object.modifier_apply(modifier=name)


def paint(obj, colours):
    attr = obj.data.color_attributes.new(name="Paint", type="FLOAT_COLOR", domain="POINT")
    attr.data.foreach_set("color", np.column_stack([colours, np.ones(len(colours))]).astype(np.float32).ravel())


def broken_slab(name, spec, small=False):
    """A piece of crust: a dusty worn top, broken sides that follow the column joints, stubs of columns under it."""
    half_x, half_y, thick, broken, seed = spec
    rng = random.Random(seed)
    bm = bmesh.new()
    ring = outline(half_x, half_y, broken, rng)
    corners = len(ring)
    top = [bm.verts.new(v) for v in ring]
    foot = [bm.verts.new(Vector((v.x * 0.93, v.y * 0.93, -thick))) for v in ring]
    bm.faces.new(top)
    bm.faces.new(list(reversed(foot)))
    for k in range(corners):
        n = (k + 1) % corners
        bm.faces.new((top[n], top[k], foot[k], foot[n]))
    obj = new_object(name + "_high", bm)
    remeshed(obj, 0.022 if small else 0.045)
    mesh = obj.data
    joint = 0.30 if small else 0.95
    amount = 0.35 if small else 1.0
    normals = [v.normal.copy() for v in mesh.vertices]
    colours = np.zeros((len(mesh.vertices), 3))
    for i, vert in enumerate(mesh.vertices):
        p, n = vert.co.copy(), normals[i]
        border, own = cell(p.x, p.y, joint, seed)
        rough = fractal(p, 1.6 / amount) * 0.5
        open_m = 0.05 * amount + 0.012 if n.z < 0.35 else (0.030 + 0.075 * max(0.0, rough + 0.05)) * amount + 0.006
        crack = 1.0 - smooth(0.0, open_m, border)
        if n.z > 0.35:
            crack *= 0.25 + 0.75 * smooth(-0.22, 0.12, fractal(p + Vector((31.0, 5.0, 0.0)), 0.9) * 0.5)
        fine = fractal(p + Vector((9.0, 2.0, 4.0)), 7.0 / amount, 3) * 0.5
        side = 1.0 - smooth(0.35, 0.75, abs(n.z))
        flat = Vector((n.x, n.y, 0.0))
        moved = p.copy()
        # Each column broke at its own place, so the side steps in and out by whole columns.
        moved += flat * side * ((own - 0.70) * 0.42 * amount - crack * 0.10 * amount + rough * 0.16 * amount + fine * 0.04 * amount)
        layer = math.sin(p.z * 9.0 / amount + rough * 5.0)
        moved += flat * side * layer * 0.025 * amount
        if n.z > 0.35:
            rim = 1.0 - max(abs(p.x) / half_x, abs(p.y) / half_y)
            lip = 1.0 - smooth(0.02, 0.24, rim)
            moved.z += ((own - 0.5) * 0.055 - crack * 0.055 + rough * 0.07 - lip * (0.10 + 0.20 * own)) * amount + fine * 0.014 * amount
        elif n.z < -0.35:
            moved.z -= (own * 0.38 - crack * 0.12) * amount
        vert.co = moved
        up = smooth(0.45, 0.85, n.z)
        tone = mix(FRESH * (0.86 + 0.3 * own), WORN * (0.92 + 0.16 * own), up)
        tone = mix(tone, DUST * (0.95 + 0.4 * rough), up * smooth(-0.12, 0.30, rough + 0.14 + crack * 0.4) * 0.80)
        tone = mix(tone, JOINT, crack * (0.55 + 0.35 * side))
        colours[i] = tone * (1.0 + 0.45 * fine)
    paint(obj, np.clip(colours, 0.02, 1.0))
    mesh.update()
    low = obj.copy()
    low.data = obj.data.copy()
    low.name = name
    bpy.context.scene.collection.objects.link(low)
    low.data.color_attributes.remove(low.data.color_attributes["Paint"])
    decimate = low.modifiers.new("Decimate", "DECIMATE")
    decimate.ratio = LOW_TRIS["rubble" if small else "plate"] / (len(mesh.polygons) * 2.0)
    apply(low, "Decimate")
    return obj, low


def lattice(half_x, half_y, radius, rng):
    """Column cells: a honeycomb pushed out of true, cut into cells the way cooling rock cuts itself."""
    sites = []
    step = radius * math.sqrt(3.0)
    rows = int(half_y / (radius * 1.5)) + 3
    cols = int(half_x / step) + 3
    for j in range(-rows, rows + 1):
        for i in range(-cols, cols + 1):
            x = (i + 0.5 * (j % 2)) * step + rng.uniform(-0.22, 0.22) * radius
            y = j * radius * 1.5 + rng.uniform(-0.22, 0.22) * radius
            sites.append((x, y))
    cells = []
    for x, y in sites:
        if (x / half_x) ** 2 + (y / half_y) ** 2 > 0.72:
            continue
        poly = [Vector((x + math.cos(math.tau * k / 24) * radius * 1.6, y + math.sin(math.tau * k / 24) * radius * 1.6)) for k in range(24)]
        for ox, oy in sites:
            if (ox, oy) == (x, y) or math.hypot(ox - x, oy - y) > radius * 3.6:
                continue
            mid, away = Vector(((x + ox) / 2, (y + oy) / 2)), Vector((ox - x, oy - y)).normalized()
            cut = []
            for k in range(len(poly)):
                a, b = poly[k], poly[(k + 1) % len(poly)]
                da, db = (a - mid).dot(away), (b - mid).dot(away)
                if da <= 0:
                    cut.append(a)
                if da * db < 0:
                    cut.append(a.lerp(b, da / (da - db)))
            poly = cut
        slim = [p for k, p in enumerate(poly) if (p - poly[k - 1]).length > radius * 0.16]
        cells.append((Vector((x, y)), slim))
    return cells


def columns(name, spec):
    """A group of columns, each with its own height, joints across it where it snapped, and a broken head."""
    half_x, half_y, low_m, high_m, radius, seed = spec
    rng = random.Random(seed)
    high_bm, low_bm = bmesh.new(), bmesh.new()
    colours = []
    cells = lattice(half_x, half_y, radius, rng)
    tall = high_m > 4.0
    for centre, poly in cells:
        rim = math.sqrt((centre.x / half_x) ** 2 + (centre.y / half_y) ** 2)
        height = mix(high_m, low_m, min(1.0, rim * 1.15) ** 1.4) * rng.uniform(0.80, 1.0)
        tip = Vector((rng.uniform(-0.22, 0.22), rng.uniform(-0.22, 0.22)))
        own = rng.random()
        joints, z = [], -FOOT_M + rng.uniform(0.3, 1.0)
        while z < height - 0.25:
            joints.append((z, Vector((rng.uniform(-1, 1), rng.uniform(-1, 1))) * 0.035))
            z += rng.uniform(0.5, 1.5) * (1.5 if tall else 1.0)
        # The light version: one ring at the foot, one where the head broke, and the head.
        def rings(bm, points, levels):
            made = []
            for zz, shrink in levels:
                made.append([bm.verts.new((centre.x + (p.x - centre.x) * shrink, centre.y + (p.y - centre.y) * shrink,
                             zz + ((p - centre).dot(tip) if zz > height * 0.6 else 0.0))) for p in points])
            for a, b in zip(made, made[1:]):
                for k in range(len(points)):
                    n = (k + 1) % len(points)
                    bm.faces.new((a[k], a[n], b[n], b[k]))
            return made
        made = rings(low_bm, poly, [(-FOOT_M, 0.985), (height - 0.09, 0.985), (height, 0.86)])
        low_bm.faces.new(made[-1])
        # The dense one.
        fine_poly = []
        for k in range(len(poly)):
            a, b = poly[k], poly[(k + 1) % len(poly)]
            count = max(3, int((b - a).length / 0.05))
            for s in range(count):
                fine_poly.append(a.lerp(b, s / count))
        step = 0.07 if tall else 0.05
        levels = int((height + FOOT_M) / step)
        dense = []
        start = len(colours)
        for li in range(levels + 1):
            z = -FOOT_M + (height + FOOT_M) * li / levels
            shift = Vector((0.0, 0.0))
            near = 1.0
            for jz, jo in joints:
                if z > jz:
                    shift = jo
                near = min(near, abs(z - jz))
            groove = 1.0 - smooth(0.0, 0.05, near)
            lip = smooth(height - 0.16, height, z)
            ring = []
            for p in fine_poly:
                corner = min((p - q).length for q in poly)
                worn = 1.0 - smooth(0.0, 0.09, corner)
                at = Vector((p.x, p.y, z))
                rough = fractal(at, 1.9) * 0.5
                fine = fractal(at + Vector((3.0, 8.0, 1.0)), 8.0, 3) * 0.5
                inward = 0.022 + worn * 0.028 + groove * 0.035 - rough * 0.045 - fine * 0.018 + lip * (0.05 + max(0.0, rough) * 0.16)
                d = p - centre
                q = p + shift - d.normalized() * inward
                ring.append(high_bm.verts.new((q.x, q.y, z + (d.dot(tip) if z > height * 0.6 else 0.0))))
                tone = mix(FRESH * (0.82 + 0.34 * own), WORN, worn * 0.75 + lip * 0.45)
                tone = mix(tone, JOINT, groove * 0.75)
                tone = mix(tone, DUST, smooth(0.9, -0.3, z) * 0.55)
                colours.append(tone * (1.0 + 0.5 * fine + 0.35 * rough))
            dense.append(ring)
        for a, b in zip(dense, dense[1:]):
            for k in range(len(fine_poly)):
                n = (k + 1) % len(fine_poly)
                high_bm.faces.new((a[k], a[n], b[n], b[k]))
        last = dense[-1]
        for shrink in (0.82, 0.62, 0.42, 0.22, 0.06):
            ring = []
            for v0 in dense[-1]:
                x = centre.x + (v0.co.x - centre.x) * shrink
                y = centre.y + (v0.co.y - centre.y) * shrink
                at = Vector((x, y, height))
                rough = fractal(at, 2.6) * 0.5
                ring.append(high_bm.verts.new((x, y, height + (Vector((x, y)) - centre).dot(tip) + rough * 0.10 + (1.0 - shrink) * 0.03)))
                dusty = smooth(-0.1, 0.25, rough + 0.1)
                colours.append(mix(WORN * (0.9 + 0.2 * own), DUST, dusty * 0.75) * (1.0 + 0.4 * fractal(at, 9.0, 3) * 0.5))
            for k in range(len(ring)):
                n = (k + 1) % len(ring)
                high_bm.faces.new((last[k], last[n], ring[n], ring[k]))
            last = ring
        high_bm.faces.new(last)
        assert len(colours) - start == (levels + 1 + 5) * len(fine_poly)
    high_bm.verts.index_update()
    high = new_object(name + "_high", high_bm)
    paint(high, np.clip(np.array(colours), 0.02, 1.0))
    return high, new_object(name, low_bm)


def bake_atlas(work):
    common.reset()
    scene = bpy.context.scene
    pairs = {}
    for name, spec in PLATES.items():
        pairs[name] = broken_slab(name, spec)
    for name, spec in RUBBLE.items():
        pairs[name] = broken_slab(name, spec, True)
    for name, spec in COLUMNS.items():
        pairs[name] = columns(name, spec)
    names = list(pairs)
    material = bpy.data.materials.new("bake")
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    image_node = nodes.new("ShaderNodeTexImage")
    nodes.active = image_node
    source = bpy.data.materials.new("source")
    source.use_nodes = True
    sn, sl = source.node_tree.nodes, source.node_tree.links
    attribute = sn.new("ShaderNodeVertexColor")
    attribute.layer_name = "Paint"
    glow = sn.new("ShaderNodeEmission")
    out = next(n for n in sn if n.type == "OUTPUT_MATERIAL")
    sl.new(attribute.outputs[0], glow.inputs[0])
    lows, highs = [], []
    for i, name in enumerate(names):
        high, low = pairs[name]
        low["piece"] = i
        group = low.data.attributes.new("piece", "INT", "FACE")
        group.data.foreach_set("value", [i] * len(low.data.polygons))
        for obj in (high, low):
            obj.location = (APART * (i % 4), APART * (i // 4), 0.0)
        high.data.materials.clear()
        high.data.materials.append(source)
        high.data.shade_smooth()
        low.data.materials.clear()
        low.data.materials.append(material)
        lows.append(low)
        highs.append(high)
    bpy.ops.object.select_all(action="DESELECT")
    for low in lows:
        low.select_set(True)
    bpy.context.view_layer.objects.active = lows[0]
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    bpy.ops.object.join()
    atlas = bpy.context.view_layer.objects.active
    atlas.name = "crust_parts"
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(58), island_margin=0.0, area_weight=0.6, correct_aspect=True)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(margin=0.003, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    atlas.data.shade_smooth()
    atlas.data.set_sharp_from_angle(angle=math.radians(55))
    scene.render.engine = "CYCLES"
    cycles_device.use(scene)
    scene.cycles.use_denoising = False
    scene.render.bake.use_selected_to_active = True
    scene.render.bake.cage_extrusion = 0.40
    scene.render.bake.max_ray_distance = 0.95
    scene.render.bake.margin = 6
    bpy.ops.object.select_all(action="DESELECT")
    for high in highs:
        high.select_set(True)
    atlas.select_set(True)
    bpy.context.view_layer.objects.active = atlas

    def bake(kind, samples, colour):
        image = bpy.data.images.new("crust_" + kind.lower(), ATLAS, ATLAS, float_buffer=True)
        image.colorspace_settings.name = "Non-Color"
        image_node.image = image
        scene.cycles.samples = samples
        if colour:
            sl.new(glow.outputs[0], out.inputs[0])
        bpy.ops.object.bake(type=kind)
        pixels = np.empty(ATLAS * ATLAS * 4, dtype=np.float32)
        image.pixels.foreach_get(pixels)
        print("BASALT_BAKE", kind)
        return pixels.reshape(ATLAS, ATLAS, 4)

    normal = bake("NORMAL", 4, False)
    shade = bake("AO", 48, False)
    colour = bake("EMIT", 1, True)
    missed = colour[..., :3].sum(2) < 0.01
    for layer in (normal, shade, colour):
        fill(layer, missed)
    lit = colour[..., :3] * (0.6 + 0.4 * np.clip(shade[..., :1], 0, 1))
    save(np.clip(lit, 0, 1), TEXTURES / "basalt_crust_albedo.png")
    save(normal[..., :3], TEXTURES / "basalt_crust_normal.png")
    for high in highs:
        bpy.data.objects.remove(high)
    atlas["names"] = names
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(work / "basalt_crust_parts.blend"), compress=True)


def fill(layer, missed, steps=24):
    """On a jagged rim some rays pass the dense model by and leave black. Those texels take their neighbours' value."""
    holes = missed.copy()
    for _ in range(steps):
        total, count = np.zeros_like(layer), np.zeros(holes.shape, dtype=np.float32)
        for axis in (0, 1):
            for way in (-1, 1):
                known = np.roll(~holes, way, axis)
                total += np.roll(layer, way, axis) * known[..., None]
                count += known
        now = holes & (count > 0)
        layer[now] = total[now] / count[now][:, None]
        holes &= ~now


def save(rgb, path):
    """Writes the values as they are: the colours above are picked in sRGB."""
    image = bpy.data.images.new(path.stem, ATLAS, ATLAS)
    image.colorspace_settings.name = "Non-Color"
    image.pixels.foreach_set(np.concatenate([rgb, np.ones((ATLAS, ATLAS, 1))], 2).astype(np.float32).ravel())
    image.filepath_raw = str(path)
    image.file_format = "PNG"
    image.save()


def load_parts(work):
    common.reset()
    with bpy.data.libraries.load(str(work / "basalt_crust_parts.blend")) as (source, target):
        target.objects = ["crust_parts"]
    atlas = target.objects[0]
    parts = {}
    for i, name in enumerate(atlas["names"]):
        bm = bmesh.new()
        bm.from_mesh(atlas.data)
        layer = bm.faces.layers.int["piece"]
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[layer] != i], context="FACES")
        bmesh.ops.translate(bm, verts=bm.verts, vec=(-APART * (i % 4), -APART * (i // 4), 0.0))
        bmesh.ops.triangulate(bm, faces=bm.faces)
        mesh = bpy.data.meshes.new(name + "_part")
        bm.to_mesh(mesh)
        bm.free()
        parts[name] = mesh
    return parts


class Lay:
    """Collects placed copies of the parts into one mesh, in the park family's axes."""

    def __init__(self, parts):
        self.parts, self.bm, self.count = parts, bmesh.new(), 0
        self.colour = self.bm.loops.layers.float_color.new("Color")

    def tris(self):
        return len(self.bm.faces)

    def add(self, name, place, tone=1.0, tint=(1.0, 1.0, 1.0)):
        """`place` takes a point of the part (x, y flat, z up) to a point of the piece (y up)."""
        old_v, old_f = len(self.bm.verts), len(self.bm.faces)
        self.bm.from_mesh(self.parts[name])
        self.bm.verts.ensure_lookup_table()
        self.bm.faces.ensure_lookup_table()
        for vert in self.bm.verts[old_v:]:
            p = place(vert.co)
            vert.co = (p.x, -p.z, p.y)
        for face in self.bm.faces[old_f:]:
            for loop in face.loops:
                loop[self.colour] = (tone * tint[0] * TONE_KEEP, tone * tint[1] * TONE_KEEP, tone * tint[2] * TONE_KEEP, 1.0)

    def make(self, name, root):
        mesh = bpy.data.meshes.new(name)
        self.bm.normal_update()
        self.bm.to_mesh(mesh)
        self.bm.free()
        mesh.materials.clear()
        mesh.materials.append(tubes.tunnels.palette_material())
        mesh.color_attributes.active_color_index = 0
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        obj.parent = root
        return obj


def on_crest(spec, side, x, z, turn, height, size=1.0):
    basis = Euler(turn, "ZYX").to_matrix()

    def place(p):
        q = basis @ (p * size)
        return Vector((side * x + q.x, spec["depth"] + height + q.z, z - q.y))
    return place


def lay_out(parts, spec):
    rng = random.Random(spec["seed"])
    half, length, tint = spec["width"] / 2.0, spec["length"], spec["tint"]
    base, near, small = Lay(parts), Lay(parts), Lay(parts)
    for side in (-1, 1):
        limit = base.tris() + SIDE_TRIS
        # The heads of the columns the crust broke from.
        z = rng.uniform(2.0, 6.0)
        while z < length - 2.5:
            name = rng.choice(["heads_1", "heads_2"])
            turn = (math.radians(rng.uniform(-7, 7)), side * math.radians(rng.uniform(2, 13)), rng.uniform(0, math.tau))
            base.add(name, on_crest(spec, side, half + rng.uniform(4.2, 5.6), z, turn, rng.uniform(-0.6, -0.1), rng.uniform(0.85, 1.15)),
                     rng.uniform(0.9, 1.1), tint)
            z += rng.uniform(13.0, 21.0) * length / 54.0
        # The inner row, tipped down toward the road. No point of it reaches over the glaze.
        last = ""
        z = rng.uniform(-0.4, 0.6)
        while z < length - 1.6:
            name = rng.choice([p for p in PLATES if p != last])
            last = name
            half_x, half_y = PLATES[name][0], PLATES[name][1]
            tip = math.radians(rng.uniform(5, 15))
            turn = (math.radians(rng.uniform(-5, 5)), side * -tip, math.pi / 2 + rng.uniform(-0.16, 0.16))
            put = on_crest(spec, side, 0.0, z + half_x * 0.94, turn, math.sin(tip) * half_y * 0.5 + rng.uniform(-0.10, 0.14))
            inner = min(side * put(v.co).x for v in parts[name].vertices)
            out = Vector((side * (GLAZE_EDGE_M + rng.uniform(0.05, 0.45) - inner), 0.0, 0.0))
            base.add(name, lambda p: put(p) + out, rng.uniform(0.86, 1.12), tint)
            z += half_x * 1.88 + (rng.uniform(0.9, 2.4) if rng.random() < 0.18 else rng.uniform(-0.6, -0.1))
        # The outer row, fewer and tumbled.
        z = rng.uniform(0.5, 4.0)
        while z < length - 3.0 and base.tris() + LOW_TRIS["plate"] * 1.1 < limit:
            name = rng.choice([p for p in PLATES if p != last])
            last = name
            half_x = PLATES[name][0]
            tip = math.radians(rng.uniform(-13, 17))
            turn = (math.radians(rng.uniform(-9, 9)), side * -tip, rng.uniform(0, math.tau))
            base.add(name, on_crest(spec, side, half + rng.uniform(5.6, 8.6), z + half_x * 0.9, turn, rng.uniform(-0.15, 0.30)),
                     rng.uniform(0.86, 1.12), tint)
            z += half_x * 1.8 + rng.uniform(-0.4, 3.4)
        # Rubble: chunks round the tipped plates, then gravel in the gaps.
        for k in range(int(length * 0.9)):
            name = rng.choice(list(RUBBLE))
            x = half + rng.uniform(0.6, 7.5)
            turn = (rng.uniform(0, math.tau), rng.uniform(0, math.tau), rng.uniform(0, math.tau))
            near.add(name, on_crest(spec, side, x, rng.uniform(0.6, length - 0.6), turn, rng.uniform(0.0, 0.22), rng.uniform(0.7, 1.6)),
                     rng.uniform(0.85, 1.15), tint)
        for k in range(int(length * 1.1)):
            name = rng.choice(list(RUBBLE))
            size = rng.uniform(0.16, 0.42)
            zz = rng.uniform(0.4, length - 0.4)
            turn = (rng.uniform(0, math.tau), rng.uniform(0, math.tau), rng.uniform(0, math.tau))
            small.add(name, on_crest(spec, side, half + rng.uniform(0.2, 6.5), zz, turn, 0.06, size), rng.uniform(0.85, 1.15), tint)
    return base, near, small


def build(rid, parts_from, out_dir):
    spec = SPECS[rid]
    parts = load_parts(parts_from)
    base, near, small = lay_out(parts, spec)
    counts = {"render": base.tris(), "near": near.tris(), "small": small.tris()}
    assert counts["render"] <= 8000 and counts["near"] <= 4000 and counts["small"] <= 4000, (rid, counts)
    root = common.empty(rid + "_root")
    base.make(rid, root)
    tubes.make_object(rid + "-col", tubes.col_mesh(spec), root, False)
    common.empty("socket_exit", tubes.tunnels.bpy_xyz(Vector((0.0, 0.0, spec["length"]))), root)
    common.export(root, str(out_dir / (rid + ".glb")), recalc_closed=False)
    for k, lay in enumerate((near, small), 1):
        name = "%s_detail%d" % (rid, k)
        shell = common.empty(name + "_root")
        lay.make(name, shell)
        common.export(shell, str(out_dir / (name + ".glb")), recalc_closed=False)
    print("BASALT_CRUST", rid, counts)


def build_stands(parts_from, out_dir):
    """The two tall stands and the broken pieces round their feet, one file each, the ground at y 0."""
    for name in ("stand_1", "stand_2"):
        parts = load_parts(parts_from)
        lay = Lay(parts)
        lay.add(name, lambda p: Vector((p.x, p.z, -p.y)))
        root = common.empty("basalt_%s_root" % name)
        lay.make("basalt_" + name, root)
        common.export(root, str(out_dir / ("basalt_%s.glb" % name)), recalc_closed=False)


    rng = random.Random(191)
    lay = Lay(load_parts(parts_from))
    for k in range(15):
        out, away = math.tau * (k + rng.uniform(-0.4, 0.4)) / 15, rng.uniform(1.7, 2.9)
        size = rng.uniform(0.35, 1.15)
        basis = Euler([rng.uniform(0, math.tau) for _ in range(3)]).to_matrix()
        lay.add(rng.choice(list(RUBBLE)), lambda p: basis @ (p * size) + Vector((math.cos(out) * away, 0.12 * size, math.sin(out) * away)), rng.uniform(0.85, 1.1))
    root = common.empty("basalt_stand_rubble_root")
    lay.make("basalt_stand_rubble", root)
    common.export(root, str(out_dir / "basalt_stand_rubble.glb"), recalc_closed=False)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--bake", action="store_true")
    parser.add_argument("--out", default=str(MODELS / "park"))
    parser.add_argument("--stands", default=str(MODELS / "dig_stone"))
    parser.add_argument("--work", default=str(HERE / "basalt_crust"))
    parser.add_argument("--only", default="")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [])
    work = Path(args.work)
    work.mkdir(parents=True, exist_ok=True)
    if args.bake:
        bake_atlas(work)
    for rid in [r for r in args.only.split(",") if r] or SPECS:
        build(rid, work, Path(args.out))
    if not args.only:
        build_stands(work, Path(args.stands))


if __name__ == "__main__":
    main()
