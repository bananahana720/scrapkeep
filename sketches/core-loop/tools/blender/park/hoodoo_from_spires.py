"""The Crown's hook posts: the standing rock of the rubble kit (w1_spire_a/b/c), brought into the frame of an anchor post.

  blender -b --factory-startup --threads 2 --python-exit-code 1 -P tools/blender/park/hoodoo_from_spires.py -- [--out DIR]
                                                                                           (from sketches/core-loop)

Writes assets/models/park/anchor_hoodoo_a/b/c.glb. An anchor post is authored from y -1 (sunk) to 9 (its top, which stands
at the row's height) inside x, z [-4, 4], see anchor_gap.py. A spire is 8, 11 or 14 m high, so drawn as it is it would
stand up to 13 m over the height its row, its solids and whoever perches on it go by. Its height is stretched to the frame,
and its foot drawn in where it is wider. The apex of every spire already stands over the middle.
What is under the ground is pulled down to y -3: these posts stand on slopes, and the ground falls up to 2 m under a foot.
All 3,000 triangles stay, the fight at the summit is seen against these rocks. Paint and material (world_rock) stay, too.
Afterwards run anchor_fit.py, which fits the solids to these files.
"""
import os
import sys

import bpy
from mathutils import Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
MODELS = os.path.normpath(os.path.join(HERE, "..", "..", "..", "assets", "models"))
LOW, TOP, HALF, INSIDE = -1.0, 9.0, 4.0, 3.98
DEEP = 3.0  # how many times deeper what is under the ground goes


def build(variant, out):
    name = "anchor_hoodoo_" + variant
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(MODELS, "rubble", "w1_spire_%s.glb" % variant))
    rock = next(o for o in bpy.data.objects if o.type == "MESH")
    rock.data.transform(rock.matrix_world)
    rock.matrix_world = Matrix.Identity(4)
    # Blender's z is the height.
    z = [v.co.z for v in rock.data.vertices]
    wide = max(max(abs(v.co.x), abs(v.co.y)) for v in rock.data.vertices)
    tall = (TOP - LOW) / (max(z) - min(z))
    slim = min(1.0, INSIDE / wide)
    rock.data.transform(Matrix.Translation((0.0, 0.0, LOW - min(z) * tall)) @ Matrix.Diagonal((slim, slim, tall, 1.0)))
    for v in rock.data.vertices:
        if v.co.z < 0.0:
            v.co.z *= DEEP
    rock.name = rock.data.name = name
    block = bpy.data.meshes.new(name + "-col")
    corners = [(x, y, h) for h in (LOW, TOP) for y in (-HALF, HALF) for x in (-HALF, HALF)]
    block.from_pydata(corners, [], [(0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)])
    bpy.context.scene.collection.objects.link(bpy.data.objects.new(name + "-col", block))
    for o in list(bpy.data.objects):
        if o.type != "MESH":
            bpy.data.objects.remove(o)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, name + ".glb"), export_format="GLB", export_yup=True, export_apply=False,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_texcoords=False, export_animations=False)
    print("HOODOO %s: %d triangles, height x %.3f, width x %.3f" % (name, len(rock.data.polygons), tall, slim))


args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
target = os.path.abspath(args[1]) if args[:1] == ["--out"] else os.path.join(MODELS, "park")
os.makedirs(target, exist_ok=True)
for v in "abc":
    build(v, target)
