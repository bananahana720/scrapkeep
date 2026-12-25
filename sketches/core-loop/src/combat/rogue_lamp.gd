extends MeshInstance3D

# The warning lamp of a rogue, the same for all of them: clear dark glass at rest, plain signal red from the first of the
# mark until the blow is over. It stands over everything else on its machine and is seen from every side.
const Palette := preload("res://src/core/palette.gd")
const WornPaint := preload("res://src/core/worn_paint.gd")
const HordeSkin := preload("res://src/combat/horde_skin.gd")
const GLASS := preload("res://assets/shaders/beacon_glass.gdshader")
# This fast it lights and dies down, in parts per second.
const RATE := Vector2(14.0, 5.0)
# What each face is made of (MATERIALS in tools/blender/machines/kit.py) as one colour, for the batch of a crowd. A rogue
# that warns is never drawn in one, so its glass is out there.
const FROM_AFAR := {1: Color(0.40, 0.36, 0.31), 2: Color(0.075, 0.072, 0.070), 4: Color(0.025, 0.024, 0.023), 7: Color(0.30, 0.20, 0.08), 8: Color(0.17, 0.20, 0.185)}

# How far its glass is lit: 0 is out, 1 is the full red of the warning.
var lit := 0.0


# `row` names its model, and where in it the bulb sits and its neck comes out of the foot.
static func fit(row: Dictionary) -> MeshInstance3D:
	var lamp: MeshInstance3D = new()
	lamp.name = "WarningLamp"
	var scene := (load(row.path) as PackedScene).instantiate()
	lamp.mesh = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	scene.free()
	var glass := ShaderMaterial.new()
	glass.shader = GLASS
	glass.set_shader_parameter("warning", WornPaint.LAMP_RED)
	glass.set_shader_parameter("bulb", row.bulb)
	glass.set_shader_parameter("foot", row.foot)
	for i in lamp.mesh.get_surface_count():
		# Nobody but the lamp holds its glass, so it has to last until the lamp is gone.
		Palette.override_surface(lamp, i, glass if lamp.mesh.surface_get_material(i).resource_name == "lamp_glass" else WornPaint.material())
	HordeSkin.set_rest_shape(lamp, _from_afar.bind(lamp.mesh))
	return lamp


# The same shape as one surface, with its colours in the vertices.
static func _from_afar(mesh: Mesh) -> ArrayMesh:
	var tool := SurfaceTool.new()
	for i in mesh.get_surface_count():
		tool.append_from(mesh, i, Transform3D.IDENTITY)
	var arrays := tool.commit_to_arrays()
	var made_of: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var colors := PackedColorArray()
	for face in made_of:
		colors.append(FROM_AFAR.get(int(face.x * 16.0), (WornPaint.PAINTS[int(face.y * 16.0)] as Color).srgb_to_linear()))
	arrays[Mesh.ARRAY_COLOR] = colors
	var whole := ArrayMesh.new()
	whole.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return whole


func burn(on: bool, delta: float) -> void:
	lit = move_toward(lit, 1.0 if on else 0.0, (RATE.x if on else RATE.y) * delta)
	set_instance_shader_parameter("inst_lamp", lit)
