"""Rebuild the selected crew member's mesh on its existing rig and eighteen clips.

From sketches/core-loop:
  blender -b --factory-startup --python-exit-code 1 -P tools/blender/crew/bake.py -- sable out.glb
  blender -b --factory-startup --python-exit-code 1 -P tools/blender/crew/bake.py -- tally out.glb unlock
"""

import argparse
import importlib
import sys
import tempfile
from pathlib import Path

import bpy

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent), str(HERE.parents[1] / "tripo")]
import common
import pilot_clips
import pilot_morphs
import polish
import sync_pilot_clips
from surface import Suit


def rig_from(path):
    common.reset()
    bpy.ops.import_scene.gltf(filepath=str(path), bone_heuristic="BLENDER")
    arm = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
    arm.animation_data_clear()
    for o in list(bpy.context.scene.objects):
        if o.type == "MESH":
            bpy.data.objects.remove(o, do_unlink=True)
    for mat in list(bpy.data.materials):
        bpy.data.materials.remove(mat)
    for data in list(bpy.data.meshes):
        if not data.users:
            bpy.data.meshes.remove(data)
    for b in arm.pose.bones:
        b.matrix_basis.identity()
    bpy.context.view_layer.update()
    return arm


def keep_bind_pose(donor, mesh):
    """Blender rounds joint rotations each time it reimports a skin. Keep the authored bind pose bit for bit."""
    src, rig = sync_pilot_clips.read_glb(donor)
    dst, geom = sync_pilot_clips.read_glb(mesh)

    def palette(doc):
        return [doc["nodes"][i]["name"] for i in doc["skins"][0]["joints"]]

    if palette(src) != palette(dst):
        raise ValueError("The rebuilt skin has a different joint order")
    for i, j in zip(src["skins"][0]["joints"], dst["skins"][0]["joints"]):
        origin, joint = src["nodes"][i], dst["nodes"][j]
        for attr in ("translation", "rotation", "scale"):
            joint.pop(attr, None)
            if attr in origin:
                joint[attr] = origin[attr]

    def matrices(doc):
        acc = doc["accessors"][doc["skins"][0]["inverseBindMatrices"]]
        view = doc["bufferViews"][acc["bufferView"]]
        start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
        return slice(start, start + acc["count"] * 64)

    binary = bytearray(geom)
    binary[matrices(dst)] = rig[matrices(src)]
    mesh.write_bytes(sync_pilot_clips.pack_glb(dst, bytes(binary)))


def key_actions(arm, pilot, clips, path):
    for action in list(bpy.data.actions):
        bpy.data.actions.remove(action)
    arm.animation_data_create()
    bpy.context.scene.render.fps = pilot_clips.FPS
    table = pilot_clips.verifier.pose_table(pilot)
    pilot_clips.bake_actions(arm, table, clips)
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.context.scene.frame_set(1)
    bpy.ops.export_scene.gltf(filepath=str(path), **pilot_clips.EXPORT_COMMON)
    actions = sync_pilot_clips.read_glb(path)[0]["animations"]
    if {a["name"] for a in actions} != set(clips):
        raise ValueError(f"Export changed the requested clip set for {pilot}")


def export(pilot, donor, out, clips=()):
    arm = rig_from(donor)
    model = Suit()
    pilot.sculpt(model)
    obj = model.build(arm)
    if hasattr(pilot, "accessories"):
        pilot.accessories(arm)
    polish.bake(arm, polish.enable(detail=1, bevel=0))
    obj.shape_key_add(name="Basis")
    pilot.expressions(model, obj)
    print("surface", len(obj.data.vertices), "tris", sum(len(f.vertices) - 2 for f in obj.data.polygons), flush=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(
        filepath=str(out),
        export_format="GLB",
        use_selection=True,
        export_animations=False,
        export_def_bones=False,
        export_skins=True,
        export_yup=True,
        export_vertex_color="ACTIVE",
        export_all_vertex_colors=True,
        export_cameras=False,
        export_lights=False,
        **pilot_morphs.export_morph_gltf_kwargs(sparse=False),
    )
    pilot_morphs.compact_glb_morphs(out)
    keep_bind_pose(donor, out)
    updates = None
    if clips:
        updates = out.with_suffix(".tracks.glb")
        key_actions(arm, pilot.__name__, clips, updates)
    return sync_pilot_clips.sync_glb(donor, out, updates)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pilot", choices=["sable", "rivet", "kest", "tarn", "tally", "cannon", "patch"])
    parser.add_argument("output", type=Path)
    parser.add_argument("clips", nargs="*", help="Actions to rebake. Other motion is preserved exactly.")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :])
    pilot = importlib.import_module(args.pilot)
    source = HERE.parents[2] / "assets" / "models" / f"pilot_{args.pilot}_anim.glb"
    out = args.output.resolve()
    if out.suffix != ".glb":
        parser.error("Expected a .glb output file")
    with tempfile.TemporaryDirectory(dir=out.parent) as temp:
        mesh = Path(temp) / out.name
        final, stats = export(pilot, source, mesh, args.clips)
        mesh.write_bytes(final)
        mesh.replace(out)
    print("built", out, stats)


if __name__ == "__main__":
    main()
