"""Admiral Brindle, a badger: built and vertex-painted like the pilots.

Points are written in Godot's frame (y up, -z forward), in the space of the rider the fight poses
(brindle_rider.gd): seat at the origin, shoulders at (+-0.82, 0.83, 0). Each moving part is its own
node, turning about its joint; the arms are exported in the rider's resting pose.

  Admiral
    Greatcoat                     coat, collar, legs, sash loop, buttons, medal
    Head                          face, cheek tufts, ears
      Jaw, Brows, Lids, Hat
    Port                          his left arm, a whole paw
      Clipboard
    Starboard                     his right arm, one claw out to point with
    Tails                         both coat tails
    Sash                          the rope's free end

The _detail1 file holds close-up pieces under nodes of the same names, at the same joints.

  blender -b --threads 2 --python-exit-code 1 -P sketches/core-loop/tools/blender/bosses/brindle_admiral.py
      [-- --out DIR]
"""
import os
import sys

import bpy
from mathutils import Matrix

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, ".."))
import common  # noqa: E402
import brindle_body  # noqa: E402
import brindle_head  # noqa: E402
from brindle_brush import g, parts  # noqa: E402

# Where each joint turns, in Godot's frame, and the node it hangs from. Parents come first.
JOINTS = {
    "Greatcoat": (None, (0.0, 0.0, 0.0)),
    "Head": (None, (0.0, 1.18, 0.12)),
    "Jaw": ("Head", (0.0, 1.45, -0.02)),
    "Brows": ("Head", (0.0, 2.07, -0.62)),
    "Lids": ("Head", (0.0, brindle_head.EYE.y, brindle_head.EYE.z)),
    "Hat": ("Head", (0.0, 2.18, 0.08)),
    "Port": (None, (-brindle_body.SHOULDER.x, brindle_body.SHOULDER.y, brindle_body.SHOULDER.z)),
    "Starboard": (None, tuple(brindle_body.SHOULDER)),
    "Clipboard": ("Port", tuple(brindle_body.grip())),
    "Tails": (None, tuple(brindle_body.TAIL_PIVOT)),
    "Sash": (None, tuple(brindle_body.SASH_KNOT)),
}
RESTING = {"Port": -1, "Starboard": 1}


def turned(side):
    """The arm's resting turn, carried from Godot's frame into Blender's."""
    x, z = brindle_body.REST
    return Matrix.Rotation(x, 4, "X") @ Matrix.Rotation(-z * side, 4, "Y")


def export(path):
    root = common.empty("Admiral")
    nodes = {}
    for name, (parent, pivot) in JOINTS.items():
        if name in parts:
            nodes[name] = parts[name].to_object(origin=g(pivot), parent=nodes.get(parent, root))
        else:
            nodes[name] = common.empty(name, g(pivot), nodes.get(parent, root))
        nodes[name].name = name
    # The clipboard is modelled where the resting paw holds it, so it keeps its place when the arm turns.
    held = nodes["Clipboard"]
    held.parent = None
    held.location = g(JOINTS["Clipboard"][1])
    for name, side in RESTING.items():
        nodes[name].rotation_euler = turned(side).to_euler()
    bpy.context.view_layer.update()
    world = held.matrix_world.copy()
    held.parent = nodes["Port"]
    held.matrix_parent_inverse = Matrix.Identity(4)
    held.matrix_world = world
    print("TRIS", os.path.basename(path), common.tri_total(root),
          {o.name: common.tris(o) for o in common.tree(root) if o.type == "MESH"})
    common.export(root, path)


def build(out):
    for suffix, makers in (("", (brindle_head.build, brindle_body.build)), ("_detail1", (brindle_body.build_detail,))):
        common.reset()
        parts.clear()
        for make in makers:
            make()
        export(os.path.join(out, "brindle_admiral%s.glb" % suffix))


if __name__ == "__main__":
    build(sys.argv[sys.argv.index("--out") + 1] if "--out" in sys.argv else os.path.join(common.MODELS, "bosses"))
