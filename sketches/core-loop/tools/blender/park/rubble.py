"""Rubble for the feet of rock walls, cut down from free scans (Poly Haven, CC0).

    blender -b --factory-startup --python-exit-code 1 -P sketches/core-loop/tools/blender/park/rubble.py -- \
        --scans <folder with one folder per scan id> --out sketches/core-loop/assets/models/park

Writes rubble.glb, every stone twice (<stone>_big and <stone>_small, by faces), each one metre long and
standing on its own middle, and rubble_normal.webp, the fine shape of all stones side by side.
The rock shader gives them the colour of the wall they fell from.
"""

import argparse
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector

STONES = [
    "namaqualand_boulder_03",
    "namaqualand_boulder_04",
    "namaqualand_boulder_05",
    "namaqualand_boulder_06",
    "rock_07",
    "rock_09",
]
LEVELS = {"big": 700, "small": 110}
COLUMNS, ROWS, TILE_PX = 3, 2, 1024


def load(folder: Path, name: str):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(folder / name / f"{name}_2k.gltf"))
    fresh = [o for o in bpy.data.objects if o not in before]
    stone = next(o for o in fresh if o.type == "MESH")
    mesh = stone.data
    mesh.transform(stone.matrix_world)
    points = np.empty(len(mesh.vertices) * 3, dtype=np.float32)
    mesh.vertices.foreach_get("co", points)
    points = points.reshape(-1, 3)
    low, high = points.min(axis=0), points.max(axis=0)
    size = float(max(high - low))
    mesh.transform(Matrix.Scale(1.0 / size, 4) @ Matrix.Translation(-Vector((low + high) / 2.0)))
    for other in fresh:
        if other is not stone:
            bpy.data.objects.remove(other)
    stone.parent = None
    stone.matrix_world = Matrix.Identity(4)
    return stone


def cut(stone, name: str, level: str, faces: int, slot: int):
    copy = stone.copy()
    copy.data = stone.data.copy()
    copy.name = copy.data.name = f"{name}_{level}"
    bpy.context.scene.collection.objects.link(copy)
    thin = copy.modifiers.new("thin", "DECIMATE")
    thin.ratio = min(1.0, faces / max(1, sum(len(p.vertices) - 2 for p in copy.data.polygons)))
    graph = bpy.context.evaluated_depsgraph_get()
    done = bpy.data.meshes.new_from_object(copy.evaluated_get(graph))
    copy.modifiers.clear()
    copy.data = done
    done.name = copy.name
    layer = done.uv_layers.active.data
    uv = np.empty(len(layer) * 2, dtype=np.float32)
    layer.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    column, row = slot % COLUMNS, slot // COLUMNS
    uv[:, 0] = (uv[:, 0] % 1.000001 + column) / COLUMNS
    uv[:, 1] = (uv[:, 1] % 1.000001 + (ROWS - 1 - row)) / ROWS
    layer.foreach_set("uv", uv.ravel())
    done.materials.clear()
    done.polygons.foreach_set("use_smooth", np.ones(len(done.polygons), dtype=bool))
    return copy


def pack_normals(folder: Path, out: Path):
    sheet = np.zeros((ROWS * TILE_PX, COLUMNS * TILE_PX, 4), dtype=np.float32)
    for slot, name in enumerate(STONES):
        image = bpy.data.images.load(str(folder / name / "textures" / f"{name}_nor_gl_2k.jpg"))
        image.colorspace_settings.name = "Non-Color"
        image.scale(TILE_PX, TILE_PX)
        pixels = np.empty(TILE_PX * TILE_PX * 4, dtype=np.float32)
        image.pixels.foreach_get(pixels)
        column, row = slot % COLUMNS, ROWS - 1 - slot // COLUMNS
        sheet[row * TILE_PX : (row + 1) * TILE_PX, column * TILE_PX : (column + 1) * TILE_PX] = pixels.reshape(
            TILE_PX, TILE_PX, 4
        )
    packed = bpy.data.images.new("rubble_normal", COLUMNS * TILE_PX, ROWS * TILE_PX, alpha=False)
    packed.colorspace_settings.name = "Non-Color"
    packed.pixels.foreach_set(sheet.ravel())
    packed.file_format = "WEBP"
    packed.save(filepath=str(out / "rubble_normal.webp"), quality=88)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--scans", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    pieces = []
    for slot, name in enumerate(STONES):
        stone = load(args.scans, name)
        short = f"stone{slot}"
        for level, faces in LEVELS.items():
            pieces.append(cut(stone, short, level, faces, slot))
        bpy.data.objects.remove(stone)
    bpy.ops.object.select_all(action="DESELECT")
    for piece in pieces:
        piece.select_set(True)
        print(piece.name, len(piece.data.polygons), "faces", len(piece.data.vertices), "points")
    bpy.ops.export_scene.gltf(
        filepath=str(args.out / "rubble.glb"),
        export_format="GLB",
        use_selection=True,
        export_tangents=True,
        export_materials="NONE",
        export_yup=True,
    )
    pack_normals(args.scans, args.out)


main()
