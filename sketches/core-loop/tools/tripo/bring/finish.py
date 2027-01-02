"""Fourth step: the light mesh in its pictures as one GLB, with its bones if it has any, and a picture of it beside the bought one."""
import bpy

from common import JOINTS, NAME, work


def _picture(tree, kind, space):
    node = tree.nodes.new("ShaderNodeTexImage")
    node.image = bpy.data.images.load(work(kind + ".jpg"))
    node.image.colorspace_settings.name = space
    node.image.name = "t_" + kind
    return node.outputs[0]


def _paint():
    mat = bpy.data.materials.new(NAME)
    mat.use_nodes = True
    tree = mat.node_tree
    paint = tree.nodes["Principled BSDF"]
    tree.links.new(_picture(tree, "color", "sRGB"), paint.inputs["Base Color"])
    relief = tree.nodes.new("ShaderNodeNormalMap")
    tree.links.new(_picture(tree, "normal", "Non-Color"), relief.inputs["Color"])
    tree.links.new(relief.outputs[0], paint.inputs["Normal"])
    split = tree.nodes.new("ShaderNodeSeparateColor")
    tree.links.new(_picture(tree, "orm", "Non-Color"), split.inputs[0])
    tree.links.new(split.outputs[1], paint.inputs["Roughness"])
    tree.links.new(split.outputs[2], paint.inputs["Metallic"])
    group = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
    group.interface.new_socket("Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    node = tree.nodes.new("ShaderNodeGroup")
    node.node_tree = group
    tree.links.new(split.outputs[0], node.inputs[0])
    return mat


bpy.ops.wm.open_mainfile(filepath=work("low.blend"))
low = bpy.data.objects[NAME]
bpy.data.objects.remove(bpy.data.objects["hi"], do_unlink=True)
if "fill" in low.data.attributes:
    low.data.attributes.remove(low.data.attributes["fill"])
low.data.materials.clear()
low.data.materials.append(_paint())
bpy.ops.export_scene.gltf(filepath=work("out.glb"), export_format="GLB", export_animations=False, export_yup=True, export_image_format="AUTO", export_tangents=False, export_skins=bool(JOINTS))
