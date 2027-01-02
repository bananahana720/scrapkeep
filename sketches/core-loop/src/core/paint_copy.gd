# A copy of a paint made during play. `duplicate()` of a ShaderMaterial asks the drawing for the names and first values
# of everything its shader takes, each time, and the game waits for every answer. The names belong to the shader and
# never change, so they are asked for once.
extends RefCounted

static var _names: Dictionary[int, Array] = {}


static func reset_for_tests() -> void:
	_names.clear()


static func of(paint: Material) -> Material:
	var own := paint as ShaderMaterial
	if own == null or own.shader == null:
		return paint.duplicate()
	var out := ShaderMaterial.new()
	out.shader = own.shader
	out.resource_name = own.resource_name
	out.render_priority = own.render_priority
	out.next_pass = own.next_pass
	for called: StringName in names_of(own.shader):
		var value: Variant = own.get_shader_parameter(called)
		if value != null:
			out.set_shader_parameter(called, value)
	for key in own.get_meta_list():
		out.set_meta(key, own.get_meta(key))
	return out


static func names_of(shader: Shader) -> Array:
	var id := shader.get_instance_id()
	if not _names.has(id):
		_names[id] = shader.get_shader_uniform_list().map(func(row: Dictionary) -> StringName: return StringName(row["name"]))
	return _names[id]
