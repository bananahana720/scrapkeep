"""Second step: the bought mesh's relief, shade, colour and roughness, caught on the light one. One after the other, as each uses all cores."""
import bpy

from common import NAME, fact, work

REACH = 0.02


def _shown(mat, kind):
    """The material gives out what is to be caught instead of light."""
    tree = mat.node_tree
    paint = next(node for node in tree.nodes if node.type == "BSDF_PRINCIPLED")
    out = next(node for node in tree.nodes if node.type == "OUTPUT_MATERIAL")
    glow = tree.nodes.new("ShaderNodeEmission")

    def give(source, target):
        links = paint.inputs[source].links
        if links:
            tree.links.new(links[0].from_socket, target)
        else:
            target.default_value = paint.inputs[source].default_value

    if kind == "color":
        give("Base Color", glow.inputs[0])
    else:
        both = tree.nodes.new("ShaderNodeCombineColor")
        give("Roughness", both.inputs["Green"])
        give("Metallic", both.inputs["Blue"])
        tree.links.new(both.outputs[0], glow.inputs[0])
    tree.links.new(glow.outputs[0], out.inputs[0])


def _catch(kind, hi, low, node):
    scene = bpy.context.scene
    scene.cycles.samples = 24 if kind == "ao" else 1
    if kind in ("color", "rm"):
        for mat in hi.data.materials:
            _shown(mat, kind)
    side = fact("picture")
    image = bpy.data.images.new("caught", side, side, alpha=True)
    image.generated_color = (0, 0, 0, 0)
    image.colorspace_settings.name = "sRGB" if kind == "color" else "Non-Color"
    node.image = image
    reach = REACH * max(hi.dimensions)
    how = {"color": "EMIT", "rm": "EMIT", "normal": "NORMAL", "ao": "AO"}[kind]
    bpy.ops.object.bake(type=how, use_selected_to_active=True, cage_extrusion=reach, max_ray_distance=reach * 2.3, margin=0)
    image.filepath_raw = work("caught_%s.png" % kind)
    image.file_format = "PNG"
    image.save()
    bpy.data.images.remove(image)


bpy.ops.wm.open_mainfile(filepath=work("low.blend"))
hi, low = bpy.data.objects["hi"], bpy.data.objects[NAME]
bpy.context.scene.render.engine = "CYCLES"
bpy.context.scene.cycles.use_denoising = False
mat = bpy.data.materials.new("low")
mat.use_nodes = True
node = mat.node_tree.nodes.new("ShaderNodeTexImage")
mat.node_tree.nodes.active = node
low.data.materials.clear()
low.data.materials.append(mat)
for ob in bpy.context.scene.objects:
    ob.select_set(ob in (hi, low))
    ob.hide_render = ob not in (hi, low)
bpy.context.view_layer.objects.active = low
for kind in ("normal", "ao", "color", "rm"):
    _catch(kind, hi, low, node)
