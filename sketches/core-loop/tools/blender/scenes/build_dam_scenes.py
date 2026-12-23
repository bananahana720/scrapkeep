"""Build the Dam's four real-size storytelling scenes (Round 2).

Fixes from World 1 lead review:
  1. Joint-free, grain-aligned PBR material slots (no brick joints on boards/trousers,
     no bamboo rings on round posts, no plank walls on tubs).
  2. Real draped cloth laundry with folds from each peg, uneven lower hem, real hem
     thickness, one sleeve turned inside out, cream + washed-out blue.
  3. No danger signal orange-red: worn brass dial rim, pale sawn wood stoplog ends with
     painted number marks, dusty chalky red-lead hoist blocks.
  4. 25 m readability: patched awning on crew break (3.15 m peak), 7.4 m wide / 3.75 m tall
     wash line, 4.6 m mast with wind vane and caged lamp on gauge board.
  5. Lived-in micro-details: open book face-down, tipped cup with dried ring, coat on nail,
     lunch pail on stoplog ledge, leaning broom, washboard, tipped bucket, open logbook, oil can.

Each prop's still mesh and its Hit_ mesh export as one surface each, so a prop costs two draws. The kinds of
surface above are how the parts are modelled; at export their tiles go into one shared atlas (one band per kind,
repeating along U) and their tints into vertex colours. park_scenes.gd builds the one material that reads both.

The three levels are each built from the parts, not decimated: farther ones have fewer sides and leave the small
pieces out, and every level drops the faces that are buried in another part or face the ground.

Run:
  nice -n 10 blender -b --threads 2 --python-exit-code 1 \
      -P sketches/core-loop/tools/blender/scenes/build_dam_scenes.py
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
SKETCH_ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
OUT_DIR = os.path.join(SKETCH_ROOT, "assets", "models", "park", "scenes", "dam")

if os.path.join(SKETCH_ROOT, "tools", "blender", "rubble") not in sys.path:
    sys.path.insert(0, os.path.join(SKETCH_ROOT, "tools", "blender", "rubble"))
import build_rubble_common as rc  # noqa: E402


MAT_DEFS = {
    "scene_timber_long": (0.40, 0.28, 0.18, 1.0, 0.88, 0.0),
    "scene_wood_sawn": (0.72, 0.60, 0.44, 1.0, 0.90, 0.0),
    "scene_steel_pipe": (0.24, 0.23, 0.22, 1.0, 0.62, 0.78),
    "scene_paint_teal": (0.24, 0.41, 0.40, 1.0, 0.68, 0.14),
    "scene_red_lead": (0.48, 0.28, 0.22, 1.0, 0.82, 0.24),
    "scene_canvas_cream": (0.94, 0.91, 0.83, 1.0, 0.94, 0.0),
    "scene_canvas_blue": (0.44, 0.56, 0.70, 1.0, 0.94, 0.0),
    "scene_brass": (0.76, 0.58, 0.28, 1.0, 0.40, 0.86),
}


TILE_PX = 512  # one repeat of a source tile; the atlas is one tile wide and repeats along U
GUTTER_PX = 4
ATLAS_H = 2048
ALBEDO_SCALE = 1.5  # park_scenes.gd's albedo_color; a vertex colour holds its part's tint as a share of it
# Every band averages this much light, its tile's own colour moved into the vertex colours. A small or edge-on face
# far off blends neighbouring bands together, which then changes its grain and not its colour or brightness.
BAND_LIGHT = 0.5
BAND_HUE = {}  # band name -> its tile's mean linear colour, filled by build_atlas

# band: (albedo tile or None for plain white, normal and roughness tile, roughness, metallic, height in tiles)
BANDS = {
    "timber": ("w1_timber_beam", "w1_timber_beam", 0.89, 0.0, 0.5),
    "steel": ("nb3_w1_hot_steel", "nb3_w1_hot_steel", 0.62, 0.78, 0.75),
    "red_lead": ("nb3_w1_hot_steel", "nb3_w1_hot_steel", 0.82, 0.24, 0.5),
    "paint": (None, "nb3_w1_hot_steel", 0.68, 0.14, 0.5),
    "cloth": (None, "nb3_w3_sailcloth_canopy", 0.94, 0.0, 0.9),
    "brass": ("w3_cast_bronze", "w3_cast_bronze", 0.40, 0.86, 0.75),
}

# modelling slot: (band, UV repeats per unit, tint)
ATLAS_SLOTS = {
    "scene_timber_long": ("timber", 0.75, (0.95, 0.88, 0.78)),
    "scene_wood_sawn": ("timber", 1.1, (1.48, 1.34, 1.06)),
    "scene_steel_pipe": ("steel", 0.9, (0.46, 0.43, 0.41)),
    "scene_red_lead": ("red_lead", 1.1, (0.62, 0.36, 0.28)),
    "scene_paint_teal": ("paint", 0.8, (0.24, 0.41, 0.40)),
    "scene_canvas_cream": ("cloth", 0.65, (0.95, 0.92, 0.84)),
    "scene_canvas_blue": ("cloth", 0.65, (0.44, 0.56, 0.70)),
    "scene_brass": ("brass", 1.4, (1.15, 0.96, 0.62)),
}


# Each level is modelled for the distance it is seen from (park_scenes.gd: 48 m and 110 m), not decimated.
LEVEL = 0  # 0 near, 1 mid, 2 far
SUFFIX = ("", "_lod1", "_lod2")
ROUND = (  # per level: (least radius, most sides)
    ((0.4, 24), (0.2, 16), (0.1, 12), (0.05, 10), (0.0, 6)),
    ((0.4, 16), (0.2, 10), (0.1, 8), (0.05, 6), (0.0, 4)),
    ((0.4, 12), (0.2, 8), (0.1, 6), (0.05, 5), (0.0, 3)),
)
CHAMFER_FROM = 1.5  # the near level chamfers only boxes at least this long (posts, logs, girders)
DROP_UNDER = (0.0, 0.10, 0.22)  # a still part whose longest side is under this is left out of the level,
HOLDS_UP = {"leg", "sg_brkt", "lamp_drop"}  # unless something bigger hangs from it or stands on it
CLOTH_COLUMNS = (1.0, 0.55, 0.55)  # of the cloth grid each garment asks for; its columns carry the pleats
CLOTH_ROWS = (0.8, 0.55, 0.4)


def _sides(asked, radius):
    return next(min(asked, most) for least, most in ROUND[LEVEL] if radius >= least)


def _closed(bm):
    return all(len(e.link_faces) == 2 for e in bm.edges)


def _inside(tree, p):
    ray = Vector((0.5773, 0.5779, 0.5767)).normalized()
    hits, origin = 0, p
    while True:
        at = tree.ray_cast(origin, ray)[0]
        if at is None:
            return hits % 2 == 1
        hits, origin = hits + 1, at + ray * 1e-5


def _cull_unseen(parts):
    """Turns every part's normals outwards, then takes away the faces of solid parts that cannot be seen:
    those buried in another part of the same mesh, and those facing down into the ground. Only parts that
    move together hide each other, so a Hit_ part never leaves a hole behind it."""
    meshes, trees = [], {}
    for i, o in enumerate(parts):
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.to_mesh(o.data)
        meshes.append(bm)
        if _closed(bm):
            to_world = o.matrix_basis
            trees[i] = BVHTree.FromPolygons([to_world @ v.co for v in bm.verts],
                                            [[v.index for v in f.verts] for f in bm.faces])
    for i, (o, bm) in enumerate(zip(parts, meshes)):
        if i in trees:
            to_world = o.matrix_basis
            turn = to_world.to_3x3()
            unseen = []
            for f in bm.faces:
                n = (turn @ f.normal).normalized()
                middle = to_world @ f.calc_center_median()
                points = [middle] + [(to_world @ v.co).lerp(middle, 0.02) for v in f.verts]
                grounded = n.z < -0.7 and all(p.z < 0.025 for p in points)
                if grounded or all(any(_inside(t, p + n * 0.0015) for j, t in trees.items() if j != i)
                                   for p in points):
                    unseen.append(f)
            bmesh.ops.delete(bm, geom=unseen, context="FACES")
            bm.to_mesh(o.data)
        bm.free()


def _band_rows():
    """Band name -> (first row of its content, rows of content), counted from the top of the atlas."""
    out, y = {}, 0
    for name, band in BANDS.items():
        h = int(band[4] * TILE_PX)
        out[name] = (y + GUTTER_PX, h)
        y += h + 2 * GUTTER_PX
    assert y <= ATLAS_H, y
    return out


def _tile(stem, kind):
    """A source tile at TILE_PX, rows from the top, values as stored in the file."""
    img = bpy.data.images.load(os.path.join(SKETCH_ROOT, "assets", "textures", "pbr", f"{stem}_{kind}.png"))
    img.colorspace_settings.name = "Non-Color"
    img.scale(TILE_PX, TILE_PX)
    px = np.empty(TILE_PX * TILE_PX * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    bpy.data.images.remove(img)
    return px.reshape(TILE_PX, TILE_PX, 4)[::-1, :, :3].copy()


def _save_png(name, rgb):
    h, w = rgb.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=False)
    img.colorspace_settings.name = "Non-Color"
    rgba = np.ones((h, w, 4), dtype=np.float32)
    rgba[:, :, :3] = rgb[::-1]
    img.pixels.foreach_set(rgba.ravel())
    img.filepath_raw = os.path.join(OUT_DIR, name + ".png")
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def build_atlas():
    reset_scene()
    os.makedirs(OUT_DIR, exist_ok=True)
    albedo = np.full((ATLAS_H, TILE_PX, 3), _srgb(BAND_LIGHT), dtype=np.float32)
    normal = np.empty_like(albedo)
    normal[:] = (0.5, 0.5, 1.0)
    orm = np.ones((ATLAS_H, TILE_PX, 3), dtype=np.float32)
    for name, (top, h) in _band_rows().items():
        alb, nr, rough, metal, _ = BANDS[name]
        rows = np.arange(-GUTTER_PX, h + GUTTER_PX)
        span = slice(top - GUTTER_PX, top + h + GUTTER_PX)
        lit = np.ones((TILE_PX, TILE_PX, 3), dtype=np.float32)
        if alb is not None:
            tile = _tile(alb, "albedo")
            lit = np.where(tile <= 0.04045, tile / 12.92, ((tile + 0.055) / 1.055) ** 2.4)
        BAND_HUE[name] = lit.reshape(-1, 3).mean(axis=0)
        lit = lit / BAND_HUE[name] * BAND_LIGHT
        print(f"ATLAS_BAND {name}: mean {np.round(BAND_HUE[name], 3)}, {100.0 * (lit > 1.0).mean():.2f}% of texels clipped")
        lit = np.clip(lit, 0.0, 1.0)
        albedo[span] = np.where(lit <= 0.0031308, lit * 12.92, 1.055 * lit ** (1.0 / 2.4) - 0.055)[rows % TILE_PX]
        normal[span] = _tile(nr, "normal")[rows % TILE_PX]
        orm[span, :, 1] = _tile(nr, "roughness")[rows % TILE_PX, :, 0] * rough
        orm[span, :, 2] = metal
    _save_png("dam_scene_atlas_albedo", albedo)
    _save_png("dam_scene_atlas_normal", normal)
    _save_png("dam_scene_atlas_orm", orm)


def _linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def _srgb(c):
    return c * 12.92 if c <= 0.0031308 else 1.055 * c ** (1.0 / 2.4) - 0.055


def _islands(me, uv):
    """Polygons grouped by shared (vertex, UV) corners, so a whole piece of the grain moves together."""
    parent = list(range(len(me.polygons)))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    seen = {}
    for p in me.polygons:
        for li in p.loop_indices:
            u, v = uv.data[li].uv
            key = (p.material_index, me.loops[li].vertex_index, round(u, 4), round(v, 4))
            if key in seen:
                parent[find(p.index)] = find(seen[key])
            else:
                seen[key] = p.index
    groups = {}
    for p in me.polygons:
        groups.setdefault(find(p.index), []).append(p)
    return groups.values()


def to_atlas(obj):
    """Moves every island's UVs into its kind's band, writes its tint into the vertex colours, one material."""
    me = obj.data
    uv = me.uv_layers[0]
    rows = _band_rows()
    colours = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    uv = me.uv_layers[0]  # adding an attribute moves the layers
    scale_back = _linear(ALBEDO_SCALE)
    for island in _islands(me, uv):
        band, repeats, tint = ATLAS_SLOTS[me.materials[island[0].material_index].name]
        top, h = rows[band]
        room = h / TILE_PX
        loops = [li for p in island for li in p.loop_indices]
        # As the file will hold them: V down from the top, times the repeats the old material used.
        down = [(1.0 - uv.data[li].uv[1]) * repeats for li in loops]
        low, span = min(down), max(down) - min(down)
        squeeze = min(1.0, room / span) if span > 0.0 else 1.0
        margin = min(0.1, (room - span * squeeze) * 0.5)
        start = min(max(low % 1.0, margin), room - span * squeeze - margin)
        lit = [_linear(c) * float(hue) / BAND_LIGHT / scale_back for c, hue in zip(tint, BAND_HUE[band])]
        assert max(lit) <= 1.0, (band, tint, lit)  # a vertex colour stops at 1
        colour = [_srgb(c) for c in lit] + [1.0]
        for li, v in zip(loops, down):
            at = (top + (start + (v - low) * squeeze) * TILE_PX) / ATLAS_H
            uv.data[li].uv = (uv.data[li].uv[0] * repeats, 1.0 - at)
            colours.data[li].color = colour
    me.color_attributes.active_color_index = 0
    me.color_attributes.render_color_index = 0
    atlas = bpy.data.materials.get("scene_atlas") or bpy.data.materials.new("scene_atlas")
    me.materials.clear()
    me.materials.append(atlas)
    for p in me.polygons:
        p.material_index = 0


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(slot):
    m = bpy.data.materials.get(slot)
    if m is None:
        r, g, b, a, rough, metal = MAT_DEFS[slot]
        m = bpy.data.materials.new(slot)
        m.use_nodes = True
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (r, g, b, a)
            bsdf.inputs["Roughness"].default_value = rough
            bsdf.inputs["Metallic"].default_value = metal
    return m


def _grain_uv(obj, scale=0.85):
    """Align horizontal wood grain (U axis) along the object's longest local axis."""
    me = obj.data
    xs = [v.co.x for v in me.vertices]
    ys = [v.co.y for v in me.vertices]
    zs = [v.co.z for v in me.vertices]
    spans = (max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
    longest = spans.index(max(spans))
    uv = me.uv_layers[0] if me.uv_layers else me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        n = p.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            if longest == 0:  # length along X -> U = X
                u = co.x * scale
                v = (co.y if az >= ay else co.z) * scale
            elif longest == 1:  # length along Y -> U = Y
                u = co.y * scale
                v = (co.x if az >= ax else co.z) * scale
            else:  # vertical post/pole along Z -> U = Z so wood grain runs vertically!
                u = co.z * scale
                v = (co.x if ay >= ax else co.y) * scale
            uv.data[li].uv = (u, v)


def chamfer_box(name, size, loc=(0, 0, 0), rot=(0, 0, 0), bevel=0.005, slot="scene_timber_long"):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0.0 and LEVEL == 0 and max(size) >= CHAMFER_FROM:
        mod = o.modifiers.new("Bev", "BEVEL")
        mod.width = bevel
        mod.segments = 1
        bpy.ops.object.modifier_apply(modifier=mod.name)
    _grain_uv(o)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    o.data.materials.clear()
    o.data.materials.append(mat(slot))
    return o


def cyl(name, radius, depth, verts=16, loc=(0, 0, 0), rot=(0, 0, 0), slot="scene_steel_pipe"):
    bpy.ops.mesh.primitive_cylinder_add(vertices=_sides(verts, radius), radius=radius, depth=depth,
                                        location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    _grain_uv(o)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    o.data.materials.clear()
    o.data.materials.append(mat(slot))
    return o


def hollow_cyl(name, r_out, r_in, depth, segs=20, loc=(0, 0, 0), rot=(0, 0, 0), slot="scene_steel_pipe"):
    bm = bmesh.new()
    segs = _sides(segs, r_out)
    h = depth * 0.5
    to = [bm.verts.new((math.cos(i * math.tau / segs) * r_out, math.sin(i * math.tau / segs) * r_out, h)) for i in range(segs)]
    bo = [bm.verts.new((math.cos(i * math.tau / segs) * r_out, math.sin(i * math.tau / segs) * r_out, -h)) for i in range(segs)]
    ti = [bm.verts.new((math.cos(i * math.tau / segs) * r_in, math.sin(i * math.tau / segs) * r_in, h)) for i in range(segs)]
    bi = [bm.verts.new((math.cos(i * math.tau / segs) * r_in, math.sin(i * math.tau / segs) * r_in, -h)) for i in range(segs)]
    for i in range(segs):
        ni = (i + 1) % segs
        bm.faces.new((bo[i], bo[ni], to[ni], to[i]))
        bm.faces.new((bi[ni], bi[i], ti[i], ti[ni]))
        bm.faces.new((to[i], to[ni], ti[ni], ti[i]))
        bm.faces.new((bi[i], bi[ni], bo[ni], bo[i]))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = rot
    _grain_uv(o)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    o.data.materials.append(mat(slot))
    return o


def rope_tube(name, points, radius=0.015, sides=8, slot="scene_steel_pipe"):
    bm = bmesh.new()
    sides = min(sides, (5, 4, 3)[LEVEL])
    if LEVEL > 0 and len(points) > 8:
        points = points[::2] if len(points) % 2 else points[::2] + [points[-1]]
    rings = []
    for idx, pt in enumerate(points):
        p = Vector(pt)
        tan = (Vector(points[min(idx + 1, len(points) - 1)]) - Vector(points[max(idx - 1, 0)])).normalized()
        up = Vector((0, 0, 1)) if abs(tan.z) < 0.9 else Vector((1, 0, 0))
        side = tan.cross(up).normalized()
        up = side.cross(tan).normalized()
        rings.append([bm.verts.new(p + (side * math.cos(k * math.tau / sides) + up * math.sin(k * math.tau / sides)) * radius) for k in range(sides)])
    for i in range(len(rings) - 1):
        for k in range(sides):
            nk = (k + 1) % sides
            bm.faces.new((rings[i][k], rings[i][nk], rings[i + 1][nk], rings[i + 1][k]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    _grain_uv(o)
    o.data.materials.append(mat(slot))
    return o


def draped_cloth(name, x_center, y_offset, z_top_fn, width, height, pegs=2, fold_amp=0.055,
                 hem_wave=0.04, sway_y=0.04, slot="scene_canvas_cream", nx=13, nz=9, seed=1):
    """Build a solidified hanging cloth mesh pinned at peg points, with folds, sag, and uneven hem."""
    bm = bmesh.new()
    sheet = []
    nx = max(3, round(nx * CLOTH_COLUMNS[LEVEL]))
    nz = max(3, round(nz * CLOTH_ROWS[LEVEL]))
    for iz in range(nz):
        v = iz / (nz - 1)  # 0 = top at line, 1 = bottom hem
        row = []
        for ix in range(nx):
            u = ix / (nx - 1)  # 0..1 across width
            x = x_center + (u - 0.5) * width
            z_pin = z_top_fn(x)
            # Pin sag between pegs along the top edge
            pin_freq = max(1, pegs - 1) * math.pi
            top_sag = 0.03 * abs(math.sin(u * pin_freq)) if pegs >= 2 else 0.0
            # Uneven lower hem
            hem_drop = hem_wave * (math.sin(u * 5.2 + seed) * 0.6 + math.cos(u * 9.0 + seed * 1.7) * 0.4)
            z = z_pin - top_sag - v * (height + hem_drop)
            # Deep vertical pleats radiating down from the pegs (0 at top peg, full at bottom)
            pleat = math.sin(u * (3.5 + pegs * 1.4) * math.pi + seed * 0.8) * fold_amp * (v ** 0.85)
            ripple = math.sin(v * 4.5 + u * 3.0 + seed) * sway_y * (v ** 1.3)
            billow = math.sin(u * math.pi) * sway_y * 0.7 * v
            row.append(bm.verts.new((x, y_offset + pleat + ripple + billow, z)))
        sheet.append(row)
    for iz in range(nz - 1):
        for ix in range(nx - 1):
            bm.faces.new((sheet[iz][ix], sheet[iz][ix + 1], sheet[iz + 1][ix + 1], sheet[iz + 1][ix]))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    uv = me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            uv.data[li].uv = (co.x * 0.7, co.z * 0.7)
    o.data.materials.append(mat(slot))
    return o


def join_parts(parts, name, origin=None):
    bpy.context.view_layer.update()
    # A Hit_ part keeps every piece: it is small, and it moves as the shape it is.
    under = 0.0 if name.startswith("Hit_") else DROP_UNDER[LEVEL]
    for o in [o for o in parts if max(o.dimensions) < under and o.name.split(".")[0] not in HOLDS_UP]:
        parts.remove(o)
        bpy.data.objects.remove(o, do_unlink=True)
    _cull_unseen(parts)
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = name
    obj.data.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if origin is not None:
        ox, oy, oz = origin
        obj.data.transform(Matrix.Translation((-ox, -oy, -oz)))
        obj.location = (ox, oy, oz)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(obj.data)
    bm.free()
    for p in obj.data.polygons:
        p.use_smooth = name.startswith("Hit_laundry") or "cloth" in name
    obj.data.update()
    return obj


def export_scene(stem, static_obj, hit_obj):
    os.makedirs(OUT_DIR, exist_ok=True)
    root = bpy.data.objects.new(stem, None)
    bpy.context.collection.objects.link(root)
    bpy.ops.object.select_all(action="DESELECT")
    for o in (static_obj, hit_obj):
        to_atlas(o)
        o.parent = root
    for o in (root, static_obj, hit_obj):
        o.select_set(True)
    bpy.context.view_layer.objects.active = root
    path = os.path.join(OUT_DIR, f"{stem}{SUFFIX[LEVEL]}.glb")
    bpy.ops.export_scene.gltf(
        filepath=path, export_format="GLB", use_selection=True,
        export_yup=True, export_apply=True, export_materials="EXPORT",
        export_normals=True, export_texcoords=True, export_extras=False, export_vertex_color="ACTIVE",
        export_animations=False, export_cameras=False, export_lights=False,
    )
    static_tris, hit_tris = (len(o.data.polygons) for o in (static_obj, hit_obj))
    print(f"SCENE_EXPORT {stem}{SUFFIX[LEVEL]}: {static_tris + hit_tris} tris "
          f"(static={static_tris}, hit={hit_tris}), {os.path.getsize(path)} B")


# ---------- Scene 1: dam_gate_crew_break (Hit_bell, axis X) ----------

def build_gate_crew_break():
    reset_scene()
    s = []
    # 2 steel-hubbed timber cable drums supporting plank table (0.71 m total height).
    for dx in (-0.66, 0.66):
        s.append(cyl("d_bot", 0.34, 0.05, 18, (dx, 0.0, 0.025), slot="scene_timber_long"))
        s.append(cyl("d_core", 0.20, 0.56, 16, (dx, 0.0, 0.33), slot="scene_steel_pipe"))
        s.append(cyl("d_top", 0.34, 0.05, 18, (dx, 0.0, 0.635), slot="scene_timber_long"))
        for ang in (0.0, 1.57, 3.14, 4.71):
            s.append(cyl("bolt", 0.015, 0.06, 6, (dx + math.cos(ang) * 0.14, math.sin(ang) * 0.14, 0.64), slot="scene_steel_pipe"))
    s.append(chamfer_box("plank_a", (1.88, 0.26, 0.05), (0.0, -0.135, 0.685), (0, 0, 0.01), 0.005, "scene_timber_long"))
    s.append(chamfer_box("plank_b", (1.86, 0.26, 0.05), (0.02, 0.135, 0.685), (0, 0, -0.01), 0.005, "scene_timber_long"))

    # Two sitting crates (0.37 m high).
    for cx, cy, yaw in ((-0.54, -0.78, 0.12), (0.50, -0.72, -0.18)):
        s.append(chamfer_box("crate_body", (0.42, 0.36, 0.335), (cx, cy, 0.168), (0, 0, yaw), 0.005, "scene_timber_long"))
        s.append(chamfer_box("crate_lid", (0.44, 0.38, 0.035), (cx, cy, 0.352), (0, 0, yaw), 0.004, "scene_timber_long"))

    # Cut oil drum stove (0.58 m dia x 0.52 m tall) + pot.
    sx, sy = 1.50, 0.18
    s.append(hollow_cyl("stove_drum", 0.29, 0.272, 0.44, 20, (sx, sy, 0.32), slot="scene_steel_pipe"))
    s.append(cyl("stove_base", 0.28, 0.02, 18, (sx, sy, 0.11), slot="scene_steel_pipe"))
    for k in range(3):
        a = k * math.tau / 3.0 + 0.3
        s.append(chamfer_box("leg", (0.04, 0.025, 0.12), (sx + math.cos(a) * 0.27, sy + math.sin(a) * 0.27, 0.06), (0, 0, a), 0.003, "scene_steel_pipe"))
    for gy in (-0.12, 0.0, 0.12):
        s.append(cyl("grate", 0.012, 0.56, 6, (sx, sy + gy, 0.55), (0, math.pi * 0.5, 0.15), "scene_steel_pipe"))
    s.append(hollow_cyl("pot", 0.13, 0.118, 0.19, 16, (sx, sy, 0.65), slot="scene_steel_pipe"))
    s.append(cyl("pot_lid", 0.135, 0.02, 16, (sx, sy, 0.755), slot="scene_brass"))
    s.append(chamfer_box("pot_knob", (0.036, 0.036, 0.028), (sx, sy, 0.778), (0, 0, 0), 0.003, "scene_brass"))

    # Lived-in table details: upright cup, tipped cup w/ dried ring, open book face-down, lunch tin.
    s.append(hollow_cyl("cup_up", 0.045, 0.038, 0.09, 12, (-0.28, -0.06, 0.755), slot="scene_brass"))
    s.append(cyl("cup_up_b", 0.042, 0.012, 12, (-0.28, -0.06, 0.716), slot="scene_brass"))
    s.append(chamfer_box("cup_up_h", (0.028, 0.012, 0.052), (-0.228, -0.06, 0.755), (0, 0, 0), 0.002, "scene_brass"))
    # Tipped cup on its side + dried coffee ring on the plank
    s.append(hollow_cyl("cup_tip", 0.045, 0.038, 0.09, 12, (0.28, 0.12, 0.752), (math.pi * 0.5, 0.2, 0.9), slot="scene_canvas_cream"))
    s.append(hollow_cyl("ring", 0.052, 0.042, 0.006, 16, (0.20, 0.04, 0.713), slot="scene_steel_pipe"))
    # Open book lying face-down (spread spine tent + cream pages)
    s.append(chamfer_box("book_p1", (0.16, 0.21, 0.022), (-0.02, -0.10, 0.723), (0.10, 0.0, 0.22), 0.003, "scene_canvas_cream"))
    s.append(chamfer_box("book_p2", (0.16, 0.21, 0.022), (0.12, -0.07, 0.723), (-0.10, 0.0, 0.22), 0.003, "scene_canvas_cream"))
    s.append(chamfer_box("book_cov", (0.31, 0.22, 0.008), (0.05, -0.085, 0.738), (0, 0, 0.22), 0.002, "scene_steel_pipe"))
    # Lunch tin (0.26 m)
    s.append(chamfer_box("tin_base", (0.26, 0.15, 0.12), (-0.64, 0.06, 0.77), (0, 0, 0.24), 0.005, "scene_steel_pipe"))
    s.append(chamfer_box("tin_lid", (0.27, 0.16, 0.038), (-0.64, 0.06, 0.845), (0.08, 0, 0.24), 0.005, "scene_brass"))

    # Tall shift-bell post + front/back awning posts carrying a BRIGHT PATCHED CANVAS AWNING (3.18 m peak!).
    px, py = -1.36, 0.42
    rx, ry = 1.48, 0.92
    s.append(chamfer_box("post_foot", (0.32, 0.32, 0.10), (px, py, 0.05), (0, 0, 0), 0.006, "scene_steel_pipe"))
    s.append(chamfer_box("bell_post", (0.14, 0.14, 3.12), (px, py, 1.61), (0, 0, 0), 0.006, "scene_timber_long"))
    s.append(chamfer_box("aw_post_r", (0.09, 0.09, 2.55), (rx, ry, 1.28), (0, 0, 0), 0.005, "scene_timber_long"))
    s.append(chamfer_box("aw_post_l", (0.09, 0.09, 2.48), (-1.28, -0.78, 1.24), (0, 0, 0), 0.005, "scene_timber_long"))
    s.append(chamfer_box("aw_post_fr", (0.09, 0.09, 2.38), (rx, -0.68, 1.19), (0, 0, 0), 0.005, "scene_timber_long"))
    # Pipe ridge + eaves poles
    s.append(cyl("ridge_p", 0.03, 3.15, 10, (0.06, 0.72, 2.86), (0, math.pi * 0.5, 0.18), "scene_steel_pipe"))
    s.append(cyl("eave_p", 0.028, 3.15, 10, (0.08, -0.74, 2.42), (0, math.pi * 0.5, 0.05), "scene_steel_pipe"))
    # Draped patched cream canvas awning sloping down toward camera
    def aw_top(x): return 2.94
    bm = bmesh.new()
    nx, ny = ((14, 10), (9, 6), (6, 4))[LEVEL]
    rows = []
    for iy in range(ny):
        tv = iy / (ny - 1)
        row = []
        for ix in range(nx):
            tu = ix / (nx - 1)
            x = -1.48 + tu * 3.12
            y = 0.88 - tv * 1.72
            sag = -0.14 * math.sin(tv * math.pi) * (0.7 + 0.3 * math.sin(tu * math.pi * 3.0))
            z = 2.96 - tv * 0.56 + sag
            row.append(bm.verts.new((x, y, z + 0.014)))
        rows.append(row)
    for iy in range(ny - 1):
        for ix in range(nx - 1):
            bm.faces.new((rows[iy][ix], rows[iy][ix + 1], rows[iy + 1][ix + 1], rows[iy + 1][ix]))
    me = bpy.data.meshes.new("awning")
    bm.to_mesh(me); bm.free()
    aw = bpy.data.objects.new("awning", me)
    bpy.context.collection.objects.link(aw)
    _grain_uv(aw, 0.65)
    aw.data.materials.append(mat("scene_canvas_cream"))
    s.append(aw)
    # Visible dark canvas patch sewn onto the awning corner
    s.append(chamfer_box("aw_patch", (0.52, 0.42, 0.025), (0.68, -0.14, 2.53), (-0.32, 0.0, 0.14), 0.004, "scene_timber_long"))

    # Coat hanging on a nail on the bell post
    s.append(cyl("nail", 0.012, 0.08, 6, (px + 0.09, py - 0.05, 1.56), (0, math.pi * 0.5, 0), "scene_steel_pipe"))
    s.append(draped_cloth("coat", px + 0.12, py - 0.12, lambda x: 1.55, 0.34, 0.68, pegs=1, fold_amp=0.04, sway_y=0.03, slot="scene_steel_pipe", nx=8, nz=7, seed=4))

    # Bracket arm for the brass shift bell (clear of awning edge)
    s.append(chamfer_box("arm", (0.60, 0.075, 0.085), (px - 0.28, py - 0.06, 2.38), (0, 0, 0), 0.005, "scene_steel_pipe"))
    s.append(chamfer_box("brace", (0.48, 0.055, 0.055), (px - 0.20, py - 0.06, 2.18), (0, 0.78, 0), 0.004, "scene_steel_pipe"))

    static_obj = join_parts(s, "Static_dam_gate_crew_break")

    pivot = (px - 0.52, py - 0.06, 2.32)
    hb = [chamfer_box("yoke", (0.055, 0.04, 0.075), (pivot[0], pivot[1], pivot[2] - 0.03), (0, 0, 0), 0.003, "scene_steel_pipe")]
    z_cur = pivot[2] - 0.07
    for r_top, r_bot, h in ((0.06, 0.09, 0.06), (0.09, 0.115, 0.09), (0.115, 0.145, 0.09), (0.145, 0.185, 0.06)):
        bpy.ops.mesh.primitive_cone_add(vertices=_sides(18, r_bot), radius1=r_bot, radius2=r_top, depth=h, location=(pivot[0], pivot[1], z_cur - h * 0.5))
        seg = bpy.context.active_object
        seg.data.materials.append(mat("scene_brass"))
        hb.append(seg)
        z_cur -= h
    hb.append(cyl("clapper", 0.025, 0.06, 10, (pivot[0], pivot[1], z_cur - 0.02), slot="scene_steel_pipe"))
    hit_obj = join_parts(hb, "Hit_bell", origin=pivot)
    export_scene("dam_gate_crew_break", static_obj, hit_obj)


# ---------- Scene 2: dam_stoplog_rack (Hit_top_log, axis X) ----------

def build_stoplog_rack():
    reset_scene()
    s = []
    # Two sloped timber cradle bunks + iron stops
    for rx in (-1.12, 1.12):
        s.append(chamfer_box("bunk_pad", (0.28, 1.98, 0.14), (rx, 0.0, 0.07), (0, 0, 0), 0.006, "scene_steel_pipe"))
        s.append(chamfer_box("bunk_beam", (0.22, 1.88, 0.22), (rx, 0.0, 0.25), (0.03, 0, 0), 0.006, "scene_timber_long"))
        s.append(chamfer_box("stop_f", (0.22, 0.12, 0.24), (rx, -0.84, 0.42), (0, 0, 0), 0.005, "scene_red_lead"))
        s.append(chamfer_box("stop_b", (0.22, 0.12, 0.42), (rx, 0.84, 0.50), (0, 0, 0), 0.005, "scene_steel_pipe"))

    # Bottom tier: 3 heavy square stoplogs with PALE SAWN WOOD ends + dark painted number bar (zero danger orange!).
    for ly in (-0.42, 0.0, 0.42):
        s.append(chamfer_box("log", (3.28, 0.27, 0.25), (0.0, ly, 0.49), (0, 0, 0), 0.006, "scene_timber_long"))
        for ex in (-1.61, 1.61):
            s.append(chamfer_box("end_sawn", (0.08, 0.26, 0.24), (ex, ly, 0.49), (0, 0, 0), 0.004, "scene_wood_sawn"))
            s.append(chamfer_box("num_bar", (0.095, 0.11, 0.045), (ex, ly, 0.52), (0, 0, 0), 0.002, "scene_steel_pipe"))
            s.append(chamfer_box("strap", (0.055, 0.285, 0.265), (ex * 0.72, ly, 0.49), (0, 0, 0), 0.003, "scene_steel_pipe"))
    # Middle tier: 2 logs
    for ly in (-0.21, 0.21):
        s.append(chamfer_box("log2", (3.28, 0.27, 0.25), (0.0, ly, 0.76), (0, 0, 0), 0.006, "scene_timber_long"))
        for ex in (-1.61, 1.61):
            s.append(chamfer_box("end2", (0.08, 0.26, 0.24), (ex, ly, 0.76), (0, 0, 0), 0.004, "scene_wood_sawn"))
            s.append(chamfer_box("num2", (0.095, 0.045, 0.11), (ex, ly, 0.76), (0, 0, 0), 0.002, "scene_steel_pipe"))

    # Tall steel A-frame hoist gantry (3.9 m wide x 3.45 m tall)
    for gx in (-1.92, 1.92):
        s.append(chamfer_box("foot", (0.34, 1.65, 0.12), (gx, 0.0, 0.06), (0, 0, 0), 0.006, "scene_steel_pipe"))
        s.append(chamfer_box("leg_f", (0.14, 0.14, 3.45), (gx, -0.44, 1.72), (-0.22, 0, 0), 0.006, "scene_steel_pipe"))
        s.append(chamfer_box("leg_b", (0.14, 0.14, 3.45), (gx, 0.44, 1.72), (0.22, 0, 0), 0.006, "scene_steel_pipe"))
        s.append(chamfer_box("brace", (0.09, 0.92, 0.09), (gx, 0.0, 1.48), (0, 0, 0), 0.004, "scene_steel_pipe"))
    # Top girder + chalky faded red-lead trolley/hoist block + hanging chain
    s.append(chamfer_box("beam_web", (4.18, 0.06, 0.22), (0.0, 0.0, 3.30), (0, 0, 0), 0.005, "scene_steel_pipe"))
    s.append(chamfer_box("beam_top", (4.20, 0.20, 0.04), (0.0, 0.0, 3.42), (0, 0, 0), 0.004, "scene_steel_pipe"))
    s.append(chamfer_box("beam_bot", (4.20, 0.20, 0.04), (0.0, 0.0, 3.18), (0, 0, 0), 0.004, "scene_steel_pipe"))
    s.append(chamfer_box("trolley", (0.36, 0.28, 0.24), (0.36, 0.0, 3.08), (0, 0, 0), 0.005, "scene_red_lead"))
    s.append(cyl("chain_drop", 0.020, 1.54, 8, (0.36, 0.0, 2.22), slot="scene_steel_pipe"))
    s.append(chamfer_box("hook_blk", (0.14, 0.10, 0.18), (0.36, 0.0, 1.48), (0, 0, 0), 0.004, "scene_red_lead"))
    s.append(cyl("pull_chain", 0.014, 1.92, 6, (0.58, 0.10, 2.00), slot="scene_steel_pipe"))

    # Hanging caged work lamp at the gantry head (front of I-beam, illuminates logs & trolley; warm bulb attached in park_scenes.gd).
    lx, ly, lz = -0.68, -0.26, 2.90
    s.append(chamfer_box("lamp_arm", (0.055, 0.28, 0.055), (lx, -0.14, 3.16), (0, 0, 0), 0.003, "scene_steel_pipe"))
    s.append(cyl("lamp_drop", 0.022, 0.20, 8, (lx, ly, 3.06), slot="scene_steel_pipe"))
    s.append(cyl("lamp_shade", 0.21, 0.08, 14, (lx, ly, 2.95), slot="scene_red_lead"))
    s.append(cyl("lamp_rim", 0.12, 0.05, 12, (lx, ly, 2.89), slot="scene_steel_pipe"))
    s.append(cyl("lamp_bot", 0.085, 0.04, 10, (lx, ly, 2.66), slot="scene_steel_pipe"))
    for k in range(4):
        ang = k * math.pi * 0.5 + 0.39
        s.append(cyl("lamp_cage", 0.014, 0.24, 6, (lx + math.cos(ang) * 0.095, ly + math.sin(ang) * 0.095, 2.78), slot="scene_steel_pipe"))

    # Lived-in details: lunch pail on the bunk ledge, leaning broom against right A-frame leg, coiled line
    s.append(chamfer_box("lunch_b", (0.26, 0.15, 0.13), (1.12, -0.68, 0.42), (0, 0, 0.32), 0.004, "scene_red_lead"))
    s.append(chamfer_box("lunch_l", (0.27, 0.16, 0.04), (1.12, -0.68, 0.50), (0, 0, 0.32), 0.004, "scene_wood_sawn"))
    # Leaning push-broom (1.35 m handle)
    s.append(cyl("broom_h", 0.018, 1.35, 8, (1.68, -0.66, 0.68), (0.28, 0.14, 0.0), "scene_timber_long"))
    s.append(chamfer_box("broom_hd", (0.34, 0.07, 0.10), (1.56, -0.84, 0.07), (0.0, 0.0, 0.25), 0.004, "scene_wood_sawn"))

    static_obj = join_parts(s, "Static_dam_stoplog_rack")

    # Hit_top_log: top stoplog sitting loosely at z = 1.03, rolls off downhill around X axis.
    pivot = (0.0, -0.13, 0.90)
    hl = [chamfer_box("top_log", (3.28, 0.27, 0.25), (0.0, 0.0, 1.03), (0, 0, 0), 0.006, "scene_timber_long")]
    for ex in (-1.61, 1.61):
        hl.append(chamfer_box("tend", (0.08, 0.26, 0.24), (ex, 0.0, 1.03), (0, 0, 0), 0.004, "scene_wood_sawn"))
        hl.append(chamfer_box("tstrap", (0.055, 0.285, 0.265), (ex * 0.72, 0.0, 1.03), (0, 0, 0), 0.003, "scene_steel_pipe"))
        hl.append(cyl("eye", 0.036, 0.028, 10, (ex * 0.72, 0.0, 1.19), (math.pi * 0.5, 0, 0), "scene_steel_pipe"))
    hit_obj = join_parts(hl, "Hit_top_log", origin=pivot)
    export_scene("dam_stoplog_rack", static_obj, hit_obj)


# ---------- Scene 3: dam_gauge_board (Hit_needle, axis X) ----------

def build_gauge_board():
    reset_scene()
    s = []
    # Two upright steel posts (2.78 m tall) + rear rakers
    for px in (-1.04, 1.04):
        s.append(chamfer_box("pad", (0.34, 0.34, 0.14), (px, 0.0, 0.07), (0, 0, 0), 0.006, "scene_steel_pipe"))
        s.append(chamfer_box("post", (0.12, 0.12, 2.74), (px, 0.0, 1.44), (0, 0, 0), 0.005, "scene_steel_pipe"))
        s.append(chamfer_box("raker", (0.075, 1.25, 0.075), (px, 0.46, 0.56), (0.82, 0, 0), 0.004, "scene_steel_pipe"))

    # TALL 4.6 m steel mast rising from the right side with a wind vane + caged brass lantern (25 m silhouette!)
    mx = 1.04
    s.append(cyl("mast", 0.042, 2.05, 10, (mx, 0.0, 3.68), slot="scene_steel_pipe"))
    s.append(chamfer_box("vane_bar", (0.88, 0.025, 0.03), (mx, 0.0, 4.62), (0, 0, 0.38), 0.002, "scene_brass"))
    s.append(chamfer_box("vane_tail", (0.28, 0.018, 0.22), (mx + 0.32, 0.12, 4.62), (0, 0, 0.38), 0.002, "scene_brass"))
    s.append(chamfer_box("vane_head", (0.16, 0.018, 0.12), (mx - 0.36, -0.14, 4.62), (0, 0, 0.38), 0.002, "scene_brass"))
    # Caged brass lamp at z = 4.08 m (solid central core + thicker glass so LODs never split)
    s.append(chamfer_box("lamp_arm", (0.42, 0.055, 0.055), (mx - 0.19, 0.0, 4.08), (0, 0, 0), 0.003, "scene_steel_pipe"))
    s.append(cyl("lamp_cap", 0.135, 0.075, 12, (mx - 0.36, 0.0, 4.02), slot="scene_paint_teal"))
    s.append(cyl("lamp_glass", 0.075, 0.24, 10, (mx - 0.36, 0.0, 3.89), slot="scene_canvas_cream"))
    s.append(cyl("lamp_bot", 0.10, 0.065, 12, (mx - 0.36, 0.0, 3.77), slot="scene_brass"))

    # Jointless chalky teal painted board + overhanging steel hood
    s.append(chamfer_box("board", (2.28, 0.09, 1.88), (0.0, 0.06, 1.56), (0, 0, 0), 0.006, "scene_paint_teal"))
    s.append(chamfer_box("hood", (2.52, 0.62, 0.065), (0.0, -0.18, 2.58), (0.26, 0, 0), 0.005, "scene_paint_teal"))
    s.append(chamfer_box("trim", (2.52, 0.055, 0.065), (0.0, -0.46, 2.49), (0, 0, 0), 0.003, "scene_brass"))

    # Staff gauge strip (bright cream enamel, raised dark tick marks)
    s.append(chamfer_box("staff_plate", (0.36, 0.035, 1.62), (-0.74, -0.01, 1.48), (0, 0, 0), 0.003, "scene_canvas_cream"))
    for k in range(11):
        z = 0.78 + k * 0.14
        w = 0.24 if k % 2 == 0 else 0.14
        s.append(chamfer_box("tick", (w, 0.025, 0.024), (-0.74 - (0.24 - w) * 0.5, -0.028, z), (0, 0, 0), 0.002, "scene_steel_pipe"))

    # Two vertical sight-glass standpipes bolted firmly into the backing board
    for gx in (0.72, 0.92):
        s.append(cyl("sg_pipe", 0.030, 1.48, 12, (gx, -0.06, 1.37), slot="scene_canvas_cream"))
        for cz in (0.76, 1.42, 2.08):
            s.append(cyl("sg_col", 0.056, 0.065, 12, (gx, -0.06, cz), slot="scene_brass"))
            s.append(chamfer_box("sg_brkt", (0.06, 0.14, 0.05), (gx, -0.005, cz), (0, 0, 0), 0.002, "scene_steel_pipe"))
        s.append(cyl("sg_tap", 0.024, 0.22, 8, (gx, -0.06, 0.60), slot="scene_brass"))

    # Big circular pressure/head dial — cream face + WORN BRASS RIM (zero danger orange!)
    dx, dy, dz = 0.04, -0.04, 1.68
    s.append(cyl("dial_case", 0.48, 0.14, 24, (dx, dy, dz), (math.pi * 0.5, 0, 0), "scene_steel_pipe"))
    s.append(cyl("dial_face", 0.42, 0.04, 24, (dx, dy - 0.065, dz), (math.pi * 0.5, 0, 0), "scene_canvas_cream"))
    s.append(hollow_cyl("dial_rim", 0.485, 0.42, 0.065, 24, (dx, dy - 0.09, dz), (math.pi * 0.5, 0, 0), "scene_brass"))
    for k in range(12):
        ang = k * math.tau / 12.0
        s.append(chamfer_box("dtick", (0.026, 0.022, 0.082), (dx + math.sin(ang) * 0.34, dy - 0.09, dz + math.cos(ang) * 0.34), (0, ang, 0), 0.002, "scene_steel_pipe"))

    # Valve manifold + small shelf with open logbook & brass oil can (lived-in detail!)
    s.append(chamfer_box("manifold", (1.92, 0.18, 0.24), (0.0, -0.08, 0.24), (0, 0, 0), 0.005, "scene_steel_pipe"))
    s.append(chamfer_box("shelf", (0.68, 0.32, 0.04), (-0.42, -0.20, 0.72), (0, 0, 0), 0.004, "scene_paint_teal"))
    s.append(chamfer_box("sh_br", (0.06, 0.24, 0.22), (-0.64, -0.14, 0.60), (0, 0, 0), 0.003, "scene_steel_pipe"))
    s.append(chamfer_box("sh_br2", (0.06, 0.24, 0.22), (-0.20, -0.14, 0.60), (0, 0, 0), 0.003, "scene_steel_pipe"))
    s.append(chamfer_box("logbook", (0.28, 0.20, 0.025), (-0.52, -0.22, 0.753), (0, 0, 0.18), 0.002, "scene_canvas_cream"))
    s.append(cyl("oil_can", 0.062, 0.15, 12, (-0.22, -0.21, 0.81), slot="scene_brass"))
    s.append(cyl("oil_spout", 0.020, 0.16, 8, (-0.22, -0.21, 0.90), (0.08, 0, 0), "scene_brass"))

    static_obj = join_parts(s, "Static_dam_gauge_board")

    # Hit_needle: dark steel counterweighted pointer + brass hub (origin on spindle, axis X).
    pivot = (dx, dy - 0.115, dz)
    hn = [
        cyl("hub", 0.068, 0.048, 14, pivot, (math.pi * 0.5, 0, 0), "scene_brass"),
        chamfer_box("blade", (0.044, 0.024, 0.37), (pivot[0] + 0.12, pivot[1] - 0.015, pivot[2] + 0.12), (0, 0.78, 0), 0.003, "scene_steel_pipe"),
        cyl("tail", 0.054, 0.024, 12, (pivot[0] - 0.09, pivot[1] - 0.015, pivot[2] - 0.09), (math.pi * 0.5, 0, 0), "scene_steel_pipe"),
    ]
    hit_obj = join_parts(hn, "Hit_needle", origin=pivot)
    export_scene("dam_gauge_board", static_obj, hit_obj)


# ---------- Scene 4: dam_wash_line (Hit_laundry, axis X) ----------

def build_wash_line():
    reset_scene()
    s = []
    # LONGER 7.4 m span, TALLER 3.75 m steel gooseneck lamp posts (seamless steel pipe, zero bamboo rings!).
    for sx, side in ((-3.70, 1.0), (3.70, -1.0)):
        s.append(cyl("lbase", 0.24, 0.14, 10, (sx, 0.0, 0.07), slot="scene_steel_pipe"))
        s.append(cyl("lpost_lo", 0.072, 1.85, 12, (sx, 0.0, 1.00), slot="scene_steel_pipe"))
        s.append(cyl("lpost_hi", 0.052, 1.95, 12, (sx, 0.0, 2.86), slot="scene_steel_pipe"))
        pts = [(sx, 0.0, 3.78), (sx + side * 0.20, 0.0, 3.98), (sx + side * 0.46, 0.0, 3.98), (sx + side * 0.58, 0.0, 3.80)]
        s.append(rope_tube("goose", pts, radius=0.024, sides=8, slot="scene_steel_pipe"))
        s.append(cyl("shade", 0.22, 0.085, 14, (sx + side * 0.58, 0.0, 3.74), slot="scene_steel_pipe"))
        s.append(cyl("bulb_core", 0.06, 0.11, 10, (sx + side * 0.58, 0.0, 3.65), slot="scene_canvas_cream"))
        s.append(chamfer_box("cleat", (0.12, 0.06, 0.05), (sx + side * 0.10, 0.0, 3.12), (0, 0, 0), 0.003, "scene_steel_pipe"))

    # Steel wash tub (NOT plank wall!) + timber stool + leaning washboard + tipped bucket + soap bar!
    s.append(hollow_cyl("tub", 0.30, 0.28, 0.35, 20, (2.65, 0.35, 0.185), slot="scene_steel_pipe"))
    s.append(cyl("tub_bot", 0.29, 0.025, 18, (2.65, 0.35, 0.02), slot="scene_steel_pipe"))
    # Ribbed wooden washboard leaning inside the tub
    s.append(chamfer_box("wboard", (0.34, 0.035, 0.62), (2.78, 0.48, 0.34), (-0.42, 0.18, 0.35), 0.004, "scene_timber_long"))
    # Stool (0.37 m) + soap bar
    s.append(chamfer_box("stool_top", (0.44, 0.28, 0.04), (1.96, 0.48, 0.365), (0, 0, 0.22), 0.005, "scene_timber_long"))
    for lx in (-0.16, 0.16):
        s.append(chamfer_box("stool_leg", (0.05, 0.24, 0.35), (1.96 + lx, 0.48, 0.175), (0, 0, 0.22), 0.004, "scene_timber_long"))
    s.append(chamfer_box("soap", (0.11, 0.075, 0.04), (1.92, 0.46, 0.405), (0, 0, 0.55), 0.005, "scene_canvas_cream"))
    # Tipped steel bucket on its side
    s.append(hollow_cyl("bucket", 0.15, 0.135, 0.30, 14, (-2.68, 0.44, 0.15), (math.pi * 0.5, 0.0, 0.65), "scene_steel_pipe"))
    # Leaning broom against right post
    s.append(cyl("w_broom", 0.018, 1.38, 8, (3.42, 0.28, 0.68), (-0.22, 0.16, 0.0), "scene_timber_long"))
    s.append(chamfer_box("w_broom_hd", (0.34, 0.07, 0.10), (3.30, 0.44, 0.06), (0, 0, 0.4), 0.004, "scene_timber_long"))

    static_obj = join_parts(s, "Static_dam_wash_line")

    # Hit_laundry: sagging rope + REAL FOLDED CLOTH GARMENTS (bright cream + washed-out blue!).
    pivot = (-3.60, 0.0, 3.12)
    hl = []
    n_pts = 21
    rope_pts = []
    def line_z(x):
        t = max(0.0, min(1.0, (x + 3.60) / 7.20))
        return 3.12 - 0.56 * math.sin(t * math.pi)
    for i in range(n_pts):
        t = i / (n_pts - 1)
        x = -3.60 + t * 7.20
        rope_pts.append((x, 0.0, line_z(x)))
    hl.append(rope_tube("line", rope_pts, radius=0.016, sides=6, slot="scene_timber_long"))

    # 1. HUGE bright cream bedsheet (1.92 x 1.55 m — brightest hero landmark from 25 m!)
    hl.append(draped_cloth("sheet", -2.12, 0.01, line_z, 1.92, 1.55, pegs=3, fold_amp=0.085, sway_y=0.09, slot="scene_canvas_cream", nx=17, nz=10, seed=1))
    # 2. Washed-out blue dungaree overalls (bib + two separate pleated legs + straps!)
    hl.append(draped_cloth("ov_bib", -0.46, -0.01, line_z, 0.58, 0.64, pegs=2, fold_amp=0.045, sway_y=0.05, slot="scene_canvas_blue", nx=11, nz=7, seed=2))
    hl.append(draped_cloth("ov_l", -0.62, -0.02, lambda x: line_z(-0.46) - 0.58, 0.25, 0.78, pegs=1, fold_amp=0.038, sway_y=0.06, slot="scene_canvas_blue", nx=8, nz=8, seed=3))
    hl.append(draped_cloth("ov_r", -0.30, 0.02, lambda x: line_z(-0.46) - 0.58, 0.25, 0.75, pegs=1, fold_amp=0.038, sway_y=0.04, slot="scene_canvas_blue", nx=8, nz=8, seed=4))
    # 3. Cream work shirt with ONE sleeve turned inside-out (angled shorter cuff showing blue lining!)
    hl.append(draped_cloth("shirt", 0.78, 0.01, line_z, 0.74, 0.88, pegs=2, fold_amp=0.055, sway_y=0.06, slot="scene_canvas_cream", nx=12, nz=8, seed=5))
    hl.append(draped_cloth("sl_norm", 0.30, 0.03, lambda x: line_z(0.78) - 0.08, 0.26, 0.58, pegs=1, fold_amp=0.035, sway_y=0.05, slot="scene_canvas_cream", nx=7, nz=6, seed=6))
    # Inside-out sleeve (turned upward/shortened, showing washed-out blue cuff!)
    hl.append(draped_cloth("sl_in", 1.24, -0.03, lambda x: line_z(0.78) - 0.08, 0.24, 0.38, pegs=1, fold_amp=0.030, sway_y=0.07, slot="scene_canvas_blue", nx=7, nz=6, seed=7))
    # 4. Long cream towel (right) + pair of washed-out blue socks
    hl.append(draped_cloth("towel", 2.02, 0.0, line_z, 0.68, 1.05, pegs=2, fold_amp=0.050, sway_y=0.05, slot="scene_canvas_cream", nx=10, nz=8, seed=8))
    hl.append(draped_cloth("sock_a", 2.74, 0.02, line_z, 0.14, 0.42, pegs=1, fold_amp=0.022, sway_y=0.04, slot="scene_canvas_blue", nx=6, nz=6, seed=9))
    hl.append(draped_cloth("sock_b", 3.00, -0.02, line_z, 0.14, 0.39, pegs=1, fold_amp=0.022, sway_y=0.06, slot="scene_canvas_cream", nx=6, nz=6, seed=10))
    # Wooden clothespins
    for px in (-3.02, -2.12, -1.22, -0.72, -0.20, 0.48, 1.08, 1.72, 2.32, 2.74, 3.00):
        hl.append(chamfer_box("pin", (0.026, 0.034, 0.095), (px, 0.0, line_z(px) + 0.015), (0, 0, 0), 0.002, "scene_timber_long"))

    hit_obj = join_parts(hl, "Hit_laundry", origin=pivot)
    export_scene("dam_wash_line", static_obj, hit_obj)


def main():
    global LEVEL
    build_atlas()
    for LEVEL in (0, 1, 2):
        build_gate_crew_break()
        build_stoplog_rack()
        build_gauge_board()
        build_wash_line()
    print("DAM_SCENES_R2_DONE")


if __name__ == "__main__":
    main()
