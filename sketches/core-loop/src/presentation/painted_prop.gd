extends RefCounted

# The surface of a prop with one baked sheet: colour, bend, and occlusion, roughness and metal in one picture.

const KINDS := ["c", "n", "m"]


static func files(model: String, art: String) -> Array[String]:
	var out: Array[String] = [model]
	for kind in KINDS:
		out.append(art % kind)
	return out


static func surface(art: Dictionary) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = art.c
	mat.normal_enabled = true
	mat.normal_texture = art.n
	mat.roughness_texture = art.m
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	mat.metallic = 1.0
	mat.metallic_texture = art.m
	mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	mat.ao_enabled = true
	mat.ao_texture = art.m
	mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	return mat


# Paints every mesh of the model. LampFlame, if it has one, burns in its own painted colour and LampGlass is seen through.
static func dress(model: Node3D, art: Dictionary, view_end_m: float) -> void:
	var mat := surface(art)
	for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		view.material_override = mat
		view.visibility_range_end = view_end_m
		view.set_meta("no_ink", true)
	_light_up(model.find_child("LampFlame", true, false), _flame(art))
	_light_up(model.find_child("LampGlass", true, false), _glass(art))


static func _light_up(view: MeshInstance3D, mat: Material) -> void:
	if view == null:
		return
	view.material_override = mat
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# Only its own light: daylight on top of it would turn it white.
static func _flame(art: Dictionary) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.BLACK
	mat.emission_enabled = true
	mat.emission_texture = art.c
	return mat


static func _glass(art: Dictionary) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = art.c
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.22)
	mat.roughness = 0.15
	return mat
