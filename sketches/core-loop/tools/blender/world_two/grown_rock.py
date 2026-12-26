"""The rock of the Sinkhole that does not give way, where it closes in a wall that does.

crust_jamb  one grown mass of stone in low beds, rough and closed, with no columns and no upright joints: those say "ram me"
            on the wall beside it (crust_wall.py).

Local frame: +X along the rock, +Y up, both faces finished. y = 0 is the foot of the solid box; the stone goes FOOT_M
deeper, for floors that are not flat. It stands at most PROUD out of its solid box and BACK behind it.

  nice -n 10 blender --background --threads 1 --python-exit-code 1 \\
    --python sketches/core-loop/tools/blender/world_two/grown_rock.py -- [--out DIR]
"""
import argparse
import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Vector, noise

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import common

MODELS = HERE.parents[2] / "assets/models/world_two"
# The solid box, width, height and depth.
WIDE, HIGH, DEEP = 10.0, 8.0, 1.0
FOOT_M = 1.0
PROUD, BACK = 0.34, 0.06
# How far the drawn stone reaches past the box at both ends, so that neighbours close up.
ENDS = 0.4
STEP = 0.42
# A bed is this high, and its upper edge is worn off over this much.
BED = (0.7, 1.7)
WORN_M = 0.3


def rough(p, size, salt):
    return noise.noise(Vector((p.x / size + salt * 7.3, p.y / size, p.z / size - salt * 3.1)))


def outline():
    """Points round the box and the way out at each, with round corners."""
    x, z, r = WIDE / 2 + ENDS - 0.15, DEEP / 2, 0.3
    out = []
    for cx, cz, start in ((x - r, z - r, 0.0), (r - x, z - r, 90.0), (r - x, r - z, 180.0), (x - r, r - z, 270.0)):
        for k in range(4):
            a = math.radians(start + 30.0 * k)
            way = Vector((math.cos(a), 0.0, math.sin(a)))
            out.append((Vector((cx, 0.0, cz)) + way * r, way))
    full = []
    for (a, wa), (b, wb) in zip(out, out[1:] + out[:1]):
        n = max(1, round((b - a).length / STEP))
        full += [(a.lerp(b, k / n), wa.lerp(wb, k / n).normalized()) for k in range(n)]
    return full


def beds(rng):
    lines = [-FOOT_M]
    while lines[-1] < HIGH + 1.0:
        lines.append(lines[-1] + rng.uniform(*BED))
    return [(low, high, rng.uniform(0.05, 0.95)) for low, high in zip(lines, lines[1:])]


def stand_out(p, layers):
    """How far the stone stands out of the box here. Beds run a little uphill and wander, so no line is ruled."""
    y = p.y + 0.08 * p.x + 0.55 * rough(p, 4.0, 1)
    low, high, own = next((b for b in layers if b[0] <= y < b[1]), layers[-1] if y > 0.0 else layers[0])
    worn = min(1.0, (high - y) / WORN_M) * min(1.0, 0.55 + (y - low) / WORN_M)
    share = own * worn + 0.42 * rough(p, 2.3, 2) + 0.3 * rough(p, 0.9, 3)
    return -BACK + (PROUD + BACK) * max(0.0, min(1.0, share))


def crest(p):
    return HIGH + 0.05 + 0.75 * rough(Vector((p.x, 0.0, p.z * 0.5)), 3.4, 4) + 0.35 * rough(Vector((p.x, 0.0, p.z)), 1.1, 5)


def jamb(layers):
    ring = outline()
    rows = round((HIGH + FOOT_M) / STEP)
    points, faces = [], []
    for j in range(rows + 1):
        for spot, way in ring:
            top = max(HIGH - 0.35, min(HIGH + 0.4, crest(spot)))
            p = Vector((spot.x, -FOOT_M + (top + FOOT_M) * j / rows, spot.z))
            p.y += 0.12 * rough(p, 1.3, 6) * (0 < j < rows)
            lean = 1.0 if j < rows else 0.0
            points.append(p + way * (stand_out(p, layers) * lean - 0.12 * (1.0 - lean)))
    n = len(ring)
    for j in range(rows):
        for i in range(n):
            a, b = j * n + i, j * n + (i + 1) % n
            faces += [(a, a + n, b + n), (a, b + n, b)] if (i + j) % 2 else [(a, a + n, b), (b, a + n, b + n)]
    # The top is a strip between the two faces of the rock, both walked from left to right.
    last = rows * n
    turn = next(i for i in range(n) if ring[i - 1][0].z >= 0.0 > ring[i][0].z)
    order = [(turn + k) % n for k in range(n)]
    behind = [last + i for i in order if ring[i][0].z < 0.0]
    front = [last + i for i in reversed(order) if ring[i][0].z >= 0.0]
    a = b = 0
    while a < len(front) - 1 or b < len(behind) - 1:
        if b == len(behind) - 1 or a < len(front) - 1 and points[front[a + 1]].x < points[behind[b + 1]].x:
            faces.append((front[a], front[a + 1], behind[b]))
            a += 1
        else:
            faces.append((front[a], behind[b + 1], behind[b]))
            b += 1
    return points, faces


def build(name, seed):
    root = common.empty(name + "_root")
    layers = beds(random.Random(seed))
    points, faces = jamb(layers)
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([(p.x, -p.z, p.y) for p in points], [], faces)
    # basalt_cliff.gdshader draws a joint only where the second map says how large a side is. Here it says nothing.
    mesh.uv_layers.new(name="UVMap")
    size = mesh.uv_layers.new(name="Size")
    # And from the colour it reads: r dust and soil, g tone, b open sky, a stands on the ground.
    paint = mesh.color_attributes.new(name="Color", type="BYTE_COLOR", domain="CORNER")
    for poly in mesh.polygons:
        for li in poly.loop_indices:
            size.data[li].uv = (0.0, 1.0)
            p = points[mesh.loops[li].vertex_index]
            # A bed that lies back is in the shade of the one above it.
            open_sky = max(0.25, min(0.98, 0.35 + 0.9 * (stand_out(p, layers) + BACK) / (PROUD + BACK)))
            paint.data[li].color = (0.2, max(0.28, min(0.72, 0.5 + 0.3 * rough(p, 2.8, 8))), open_sky, 1.0)
    mesh.color_attributes.active_color = paint
    mat = bpy.data.materials.new("basalt_cliff")
    mat.use_backface_culling = True
    mesh.materials.append(mat)
    mesh.shade_smooth()
    mesh.set_sharp_from_angle(angle=math.radians(38.0))
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = root
    box = [[round(end(p[i] for p in points), 2) for end in (min, max)] for i in range(3)]
    # Six times the volume: above nothing when every face looks outwards.
    space = sum(points[a].dot(points[b].cross(points[c])) for a, b, c in faces)
    print("GROWN", name, len(faces), "triangles", box, "volume %.1f" % (space / 6.0))
    return root


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(MODELS))
    args = parser.parse_args(argv)
    common.reset()
    common.export(build("crust_jamb", 12), str(Path(args.out) / "crust_jamb.glb"), recalc_closed=False)


if __name__ == "__main__":
    main()
