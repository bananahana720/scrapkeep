extends Node
# The coat a machine wears while the ball shows through it is its own paint with one thing more: the hole.
# For the engine's StandardMaterial3D that means the engine's own shader text, so relief, wear, rim light and whatever a
# paint uses next are all in it. A script may not read that text off the material, but the engine hands it over through
# inspect_native_shader_code(), in the exported game too. The answer comes at the end of the same picture, before
# it is drawn. Where there is none (headless there is no text), the caller mixes the nearest look itself.

const ModelKit := preload("res://src/combat/enemy_model_kit.gd")
const LISTENERS := &"_native_shader_source_visualizer"
# These change while a machine fights. The rest is looked over again every EVERY pictures.
const LIVE: Array[StringName] = [&"albedo", &"emission", &"emission_energy", &"roughness", &"metallic", &"rim"]
const EVERY := 16

static var _ear: Node
static var _asked: Array = []
# By the text itself: the engine frees its own shader with the last paint that uses it.
static var _shaders: Dictionary[String, Shader] = {}


# What one coat follows: which features its paint has switched on, and the values the shader takes.
class Text:
	var switches := -1
	var values: Array[StringName] = []
	var live: Array[StringName] = []
	var shader: Shader


# Paints the coat like its source is now. False while the engine has not given its text.
static func wear(coat: ShaderMaterial, source: Material, fresh: bool) -> bool:
	if source is ShaderMaterial:
		if fresh:
			_take(coat, ModelKit.opened_shader(source.shader))
			for value in source.shader.get_shader_uniform_list():
				coat.set_shader_parameter(value.name, source.get_shader_parameter(value.name))
		return true
	var text: Text = coat.get_meta(&"text") if coat.has_meta(&"text") else null
	if text == null:
		text = Text.new()
		coat.set_meta(&"text", text)
	var paint := source as BaseMaterial3D
	var switches := _switches(paint)
	if fresh or switches != text.switches:
		text.switches = switches
		_ask(coat, paint)
	elif text.shader != null:
		_copy(coat, paint, text.values if (Engine.get_process_frames() + coat.get_instance_id()) % EVERY == 0 else text.live)
	return text.shader != null


# Paints the engine has not answered for yet.
static func waiting() -> int:
	return _asked.size()


static func reset_for_tests() -> void:
	if is_instance_valid(_ear):
		_ear.queue_free()
	_ear = null
	_asked.clear()
	_shaders.clear()


# What picks another text for the same paint in the middle of a fight.
static func _switches(paint: BaseMaterial3D) -> int:
	return int(paint.emission_enabled) | int(paint.rim_enabled) << 1 | paint.emission_operator << 2 | paint.transparency << 3 \
			| paint.shading_mode << 6 | int(paint.vertex_color_use_as_albedo) << 8 | int(paint.detail_enabled) << 9 | int(paint.normal_enabled) << 10


static func _ask(coat: ShaderMaterial, paint: BaseMaterial3D) -> void:
	if not is_instance_valid(_ear):
		_ear = new()
		_ear.name = "OpenedPaint"
		_ear.add_to_group(LISTENERS)
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_ear)
	_asked.append([coat, paint])
	paint.inspect_native_shader_code.call_deferred()


# The engine answers in the order it was asked.
func _inspect_shader(own: RID) -> void:
	if _asked.is_empty():
		return
	var asked: Array = _asked.pop_front()
	var coat: ShaderMaterial = asked[0]
	var text: Text = coat.get_meta(&"text")
	var code := RenderingServer.shader_get_code(own)
	if code.is_empty():
		text.shader = null
		return
	if not _shaders.has(code):
		var shader := Shader.new()
		shader.code = ModelKit.opened_code(code)
		_shaders[code] = shader
	if text.shader != _shaders[code]:
		text.shader = _shaders[code]
		text.values.clear()
		for value in RenderingServer.get_shader_parameter_list(own):
			text.values.append(StringName(value.name))
		text.live = LIVE.filter(func(value): return value in text.values)
	_take(coat, text.shader)
	_copy(coat, asked[1], text.values)


static func _take(coat: ShaderMaterial, shader: Shader) -> void:
	coat.shader = shader
	coat.set_shader_parameter("lens_fade", ModelKit.LENS_FADE)
	# Glass has its own opacity in its own text. What the mixed look had set would take it twice.
	coat.set_shader_parameter("surface_opacity", 1.0)


static func _copy(coat: ShaderMaterial, paint: BaseMaterial3D, values: Array[StringName]) -> void:
	var from := paint.get_rid()
	var to := coat.get_rid()
	for value in values:
		RenderingServer.material_set_param(to, value, RenderingServer.material_get_param(from, value))
