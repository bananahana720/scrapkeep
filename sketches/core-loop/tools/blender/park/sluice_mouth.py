"""The mouth behind the Dam Warden's middle gate: spillway_sluice_mouth.glb.

The ball rides up this slope, so every piece lies on the ground it rolls on: a wet concrete floor, two side frames with
lamps, a lintel let into the wall, and the ends of three cross bars that were forced open and lie flat. Nothing here has a
body. assets/park/spillway_sluice_mouth.gdshader lays the pieces over the ground (UV.x is the layer) and paints them
(UV.y is the KIND).

  nice -n 10 blender -b --factory-startup --threads 2 --python-exit-code 1 -P tools/blender/park/sluice_mouth.py
"""
from pathlib import Path
import math

import bpy

OUT = Path(__file__).resolve().parents[3] / "assets/models/park/spillway_sluice_mouth.glb"
FLOOR, STEEL, PAINT, LAMP, RUST, TORN, WINDOW = range(7)
ORIGIN = (0.0, 0.0, 614.0)
SILL_Z, FOOT_Z, SLOPE_Z, TOP_Z = 610.0, 614.0, 616.0, 632.0
SLOPE_M = 1.2


def height(z):
    # The baked ground in front of the dam: level, one softer 2 m cell, then the poured slope.
    if z <= FOOT_Z:
        return 0.0
    if z <= SLOPE_Z:
        return 0.6 * (z - FOOT_Z)
    return SLOPE_M * (z - 615.0)


def half(z):
    """Half the width of the floor. The shader's glow follows the same line."""
    return 16.2 + (9.8 - 16.2) * min(max((z - FOOT_Z) / (TOP_Z - FOOT_Z), 0.0), 1.0)


verts, faces, tags = [], [], []


def piece(outline, layer, kind):
    """A flat polygon of (x, z) points, turned to face up."""
    area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(outline, outline[1:] + outline[:1]))
    if area > 0:
        outline = outline[::-1]
    base = len(verts)
    for x, z in outline:
        # Godot (x, y, z) is Blender (x, -z, y).
        verts.append((x - ORIGIN[0], -(z - ORIGIN[2]), height(z) - ORIGIN[1]))
    faces.append(tuple(range(base, base + len(outline))))
    tags.append((layer, kind))


def strip(near, far, z0, z1, layer, kind):
    """Along both sides, from `near` to `far` metres outside the floor's edge."""
    for side in (-1, 1):
        piece([(side * (half(z0) + near), z0), (side * (half(z0) + far), z0),
               (side * (half(z1) + far), z1), (side * (half(z1) + near), z1)], layer, kind)


def bar(side, z, length, droop, thick):
    """What is left of a cross bar: it lies on the floor, bent down the slope, with a torn end."""
    steps = 7
    upper, lower = [], []
    for i in range(steps + 1):
        t = i / steps
        x = side * (half(z) + 0.3 - (length + 0.3) * t)
        down = droop * t ** 2.4
        wide = thick * (1.0 - 0.25 * t)
        upper.append((x, z - down + wide / 2))
        lower.append((x, z - down - wide / 2))
    for i in range(steps):
        piece([upper[i], upper[i + 1], lower[i + 1], lower[i]], 3, TORN if i == steps - 1 else RUST)
    a, b = upper[-1], lower[-1]
    in_ = -side
    for k, reach in enumerate((0.42, 0.16, 0.30)):
        p = [(a[0], a[1] + (b[1] - a[1]) * q / 3) for q in (k, k + 1)]
        piece([p[0], (p[0][0] + in_ * reach, (p[0][1] + p[1][1]) / 2 - 0.12), p[1]], 3, TORN)


def build():
    rows = [SILL_Z, 612.0, FOOT_Z, SLOPE_Z] + [SLOPE_Z + 2.0 * i for i in range(1, 9)]
    for z0, z1 in zip(rows, rows[1:]):
        piece([(-half(z0), z0), (half(z0), z0), (half(z1), z1), (-half(z1), z1)], 0, FLOOR)
    for z0, z1 in zip(rows[3:], rows[4:]):
        strip(-0.35, 3.3, z0, z1, 1, STEEL)
        strip(1.25, 2.75, z0, z1, 2, PAINT)
        # One lamp of 1.5 m in every 2 m.
        strip(0.3, 0.85, z0 + 0.25, z1 - 0.25, 2, LAMP)
        strip(1.6, 2.4, z0 + 0.86, z0 + 1.14, 3, WINDOW)
    wide = half(TOP_Z) + 3.3
    piece([(-wide, TOP_Z), (wide, TOP_Z), (wide - 0.9, 634.7), (-wide + 0.9, 634.7)], 1, STEEL)
    for i in range(9):
        x = -9.6 + 2.4 * i
        piece([(x - 0.95, 632.2), (x + 0.95, 632.2), (x + 0.95, 632.55), (x - 0.95, 632.55)], 2, LAMP)
    piece([(-11.4, 632.85), (11.4, 632.85), (11.0, 634.35), (-11.0, 634.35)], 2, PAINT)
    for x, w in ((-8.2, 1.3), (-5.6, 1.3), (-3.3, 1.8), (-1.1, 1.8), (1.1, 1.8), (3.3, 1.8), (5.6, 1.3), (8.2, 1.3)):
        piece([(x - w / 2, 633.15), (x + w / 2, 633.15), (x + w / 2, 634.05), (x - w / 2, 634.05)], 3, WINDOW)
    for z, left, right in ((626.8, (2.9, 1.5), (2.2, 0.8)), (628.4, (2.1, 0.7), (3.1, 1.7)), (630.0, (2.6, 1.2), (1.9, 0.9))):
        bar(-1, z, left[0], left[1], 0.42)
        bar(1, z, right[0], right[1], 0.42)
    # What tore them out scored the floor.
    for x, z0, long, lean in ((-3.4, 629.6, 5.2, 0.5), (-2.9, 628.2, 3.1, 0.3), (1.7, 629.9, 6.4, -0.7), (4.6, 628.6, 3.8, 0.4)):
        piece([(x, z0), (x + 0.1, z0), (x + lean + 0.05, z0 - long), (x + lean, z0 - long)], 1, RUST)


def main():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete()
    build()
    mesh = bpy.data.meshes.new("spillway_sluice_mouth")
    mesh.from_pydata(verts, [], faces)
    uv = mesh.uv_layers.new(name="UVMap")
    for poly, (layer, kind) in zip(mesh.polygons, tags):
        for loop in poly.loop_indices:
            # The exporter turns v over.
            uv.data[loop].uv = (float(layer), 1.0 - float(kind))
    material = bpy.data.materials.new("SluiceMouth")
    mesh.materials.append(material)
    mesh.update()
    assert all(p.normal.z > 0.5 for p in mesh.polygons), "a piece faces down"
    obj = bpy.data.objects.new("spillway_sluice_mouth", mesh)
    obj.location = (ORIGIN[0], -ORIGIN[2], ORIGIN[1])
    bpy.context.scene.collection.objects.link(obj)
    bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", export_apply=True, export_yup=True, export_materials="EXPORT")
    print("SLUICE_MOUTH", len(faces), "pieces", sum(len(f) - 2 for f in faces), "triangles")


main()
