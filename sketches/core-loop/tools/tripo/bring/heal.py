"""Third step: what the rays missed, and the colour law.

In folds and where things touch a ray catches the wrong skin or none. There the nearest skin that faces the same way is taken.
On a body that moves, places nobody was meant to see are black in the bought picture; an arm that lifts would show them, so
they take skin from around them."""
import bpy
import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree

from common import JOINTS, NAME, RECIPE, main_bone, note, table, work
from paint import LAWS

FLAT = (128, 128, 255)


def _caught(kind, mode):
    return np.array(Image.open(work("caught_%s.png" % kind)).convert(mode))


def _dots(mesh, side):
    """For every dot of the picture: is there skin, where it lies, where it faces, and its face."""
    at, normal = table(mesh.vertices, "co"), table(mesh.vertices, "normal")
    of = table(mesh.polygons, "vertices", 3, np.int32)
    uv = table(mesh.uv_layers[0].data, "uv", 2).reshape(len(of), 3, 2) * side
    where = np.zeros((side, side, 3), np.float32)
    faces = np.zeros((side, side, 3), np.float32)
    whose = -np.ones((side, side), np.int32)
    for face, (a, b, c) in enumerate(uv):
        x0, y0 = np.maximum(np.floor(uv[face].min(0)).astype(int), 0)
        x1, y1 = np.minimum(np.ceil(uv[face].max(0)).astype(int), side)
        across = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if x1 <= x0 or y1 <= y0 or abs(across) < 1e-9:
            continue
        x, y = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
        s = ((x - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (y - a[1])) / across
        t = ((b[0] - a[0]) * (y - a[1]) - (x - a[0]) * (b[1] - a[1])) / across
        inside = (s >= -0.01) & (t >= -0.01) & (s + t <= 1.01)
        row, col = side - 1 - (y[inside] - 0.5).astype(int), (x[inside] - 0.5).astype(int)
        share = np.stack([1 - s[inside] - t[inside], s[inside], t[inside]], 1)
        where[row, col] = share @ at[of[face]]
        faces[row, col] = share @ normal[of[face]]
        whose[row, col] = face
    return whose >= 0, where, faces, whose


def _bought_colour(hi):
    """The bought picture's colour at every corner of the bought mesh, as 0..255."""
    mesh = hi.data
    of = table(mesh.loops, "vertex_index", 1, np.int32)
    uv = table(mesh.uv_layers[0].data, "uv", 2) % 1
    first = np.zeros(len(mesh.vertices), np.int64)
    first[of] = np.arange(len(of))
    tree = mesh.materials[0].node_tree
    paint = next(node for node in tree.nodes if node.type == "BSDF_PRINCIPLED")
    node = paint.inputs["Base Color"].links[0].from_node
    while node.type != "TEX_IMAGE":
        node = node.inputs[0].links[0].from_node
    wide, tall = node.image.size
    dots = np.empty(wide * tall * 4, np.float32)
    node.image.pixels.foreach_get(dots)
    dots = dots.reshape(tall, wide, 4)
    spot = uv[first]
    return dots[(spot[:, 1] * (tall - 1)).astype(int), (spot[:, 0] * (wide - 1)).astype(int), :3] * 255


def _nearest(hi, at, normal):
    """The corner of the bought mesh beside each dot that faces the same way, and how far off it is."""
    mesh = hi.data
    far, which = cKDTree(table(mesh.vertices, "co")).query(at, k=8, workers=-1)
    turned = 1 - np.einsum("ijk,ik->ij", table(mesh.vertices, "normal")[which], normal)
    best = (far + 0.02 * max(hi.dimensions) * turned).argmin(1)
    row = np.arange(len(at))
    return which[row, best], far[row, best]


def _unseen(maps, at, on, hidden, bone):
    """Hidden skin takes the look of seen skin of its own bone, a little scattered so no seam shows."""
    dice = np.random.default_rng(7)
    grown = np.zeros(on.shape, bool)
    grown[on] = hidden
    hidden = ndimage.binary_dilation(grown, iterations=3)[on]
    for part in np.unique(bone[hidden]):
        good, bad = np.nonzero((bone == part) & ~hidden)[0], np.nonzero((bone == part) & hidden)[0]
        if not len(good):
            continue
        tree = cKDTree(at[good])
        near = tree.query(at[bad], workers=-1)[1]
        near = tree.query(at[good[near]] + dice.normal(0, 0.006, (len(bad), 3)), workers=-1)[1]
        for name in ("color", "rm"):
            maps[name][bad] = maps[name][good[near]]
        maps["normal"][bad] = FLAT
    return hidden


bpy.ops.wm.open_mainfile(filepath=work("low.blend"))
low, hi = bpy.data.objects[NAME], bpy.data.objects["hi"]
raw = _caught("color", "RGBA")
on, where, faces, whose = _dots(low.data, raw.shape[0])
at = where[on]
near, off_by = _nearest(hi, at, faces[on])
true = _bought_colour(hi)[near]
maps = {"color": raw[on][:, :3].astype(float), "rm": _caught("rm", "RGB")[on].astype(float), "normal": _caught("normal", "RGB")[on].astype(float)}
shade = _caught("ao", "L")[on].astype(float)
soft = ndimage.uniform_filter(np.where(on[..., None], raw[..., :3], 0).astype(float), (5, 5, 1))[on]
soft /= np.maximum(ndimage.uniform_filter(on.astype(float), 5)[on], 0.05)[:, None]
missed = (np.abs(soft - true).max(1) > 90) | (raw[on][:, 3] < 128) | (maps["color"].max(1) < 3)
maps["color"][missed] = true[missed]
maps["normal"][missed] = FLAT
hidden = np.zeros(len(at), bool)
if JOINTS:
    fill = table(low.data.attributes["fill"].data, "value", 1, np.int32)
    dark = maps["color"].max(1) < 22
    hidden = (fill[whose[on]] > 0) | (off_by > 0.01 * max(hi.dimensions)) | (dark & (shade < 90))
    hidden = _unseen(maps, at, on, hidden, main_bone(low.data, [group.name for group in low.vertex_groups])[whose[on]])
fill_from = ndimage.distance_transform_edt(~on, return_distances=False, return_indices=True)


def _spread(values):
    """Beyond the edge of every piece its last colour goes on, so the small copies of the picture do not bleed."""
    full = np.zeros(on.shape + values.shape[1:])
    full[on] = values
    return np.clip(full[tuple(fill_from)], 0, 255).astype(np.uint8)


colour = LAWS[RECIPE.get("colours", "as bought")](_spread(maps["color"]))
rough = _spread(maps["rm"])
orm = np.dstack([_spread(np.maximum(shade, 100 if JOINTS else 60)), np.maximum(rough[..., 1], 95), (rough[..., 2] * 0.7).astype(np.uint8)])
Image.fromarray(colour).save(work("color.jpg"), quality=92, subsampling=0)
Image.fromarray(orm).save(work("orm.jpg"), quality=90)
Image.fromarray(_spread(maps["normal"])).save(work("normal.jpg"), quality=94, subsampling=0)
note(missed=round(float(missed.mean()), 4), hidden=round(float(hidden.mean()), 4), full=round(float(on.mean()), 3))
