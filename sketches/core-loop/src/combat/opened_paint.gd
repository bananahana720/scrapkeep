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

# An ask that got no answer is made again, but not for ever.
const TRIES := 3

static var _ear: Node
static var _asked: Array = []
# The coat and the paint whose answer can come now.
static var _asking: Array = []
# By the text itself: the engine frees its own shader with the last paint that uses it.
static var _shaders: Dictionary[String, Shader] = {}


# What one coat follows: which features its paint has switched on, and the values the shader takes.
class Text:
	var switches := -1
	var values: Array[StringName] = []
	var live: Array[StringName] = []
	var shader: Shader
	# The engine's own shader that this text was read from.
	var from: RID
	var answered := false
	var tries := 0


# Paints the coat like its source is now. False while the engine has not given its text.
static func wear(coat: ShaderMaterial, source: Material, fresh: bool) -> bool:
	if source is ShaderMaterial:
		# Once is enough: nothing changes the values of worn metal in a fight. A part that changes gets another paint.
		if fresh:
			# A coat that another paint wore before must not keep its text.
			coat.remove_meta(&"text")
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
	if fresh:
		# A coat that another paint wore before must not keep its text.
		text.shader = null
		text.from = RID()
	if fresh or switches != text.switches:
		text.switches = switches
		text.tries = 0
		_ask(coat, paint)
	elif not text.answered and text.tries < TRIES and not coat.has_meta(&"asked"):
		_ask(coat, paint)
	elif text.shader != null:
		_copy(coat, paint, text.values if (Engine.get_process_frames() + coat.get_instance_id()) % EVERY == 0 else text.live)
	return text.shader != null


# Paints the engine has not answered for yet.
static func waiting() -> int:
	return _asked.size()


# The engine's shader whose text this coat wears.
static func text_from(coat: ShaderMaterial) -> RID:
	return (coat.get_meta(&"text") as Text).from if coat.has_meta(&"text") else RID()


static func reset_for_tests() -> void:
	_asking = []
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
	var text: Text = coat.get_meta(&"text")
	text.answered = false
	text.tries += 1
	coat.set_meta(&"asked", true)
	var ask := [coat, paint]
	_asked.append(ask)
	_put.call_deferred(ask)


# The answer names the engine's shader but not the paint it was asked for, and it can fail to come. So each ask stands
# between two marks of its own: what comes between them is its answer, and a lost one leaves the others alone.
static func _put(ask: Array) -> void:
	_open.call_deferred(ask)
	(ask[1] as BaseMaterial3D).inspect_native_shader_code()
	_close.call_deferred(ask)


static func _open(ask: Array) -> void:
	_asking = ask


static func _close(ask: Array) -> void:
	_asking = []
	_asked.erase(ask)
	if (ask[0] as ShaderMaterial).has_meta(&"asked"):
		(ask[0] as ShaderMaterial).remove_meta(&"asked")


func _inspect_shader(own: RID) -> void:
	# Somebody else may ask the engine too.
	if _asking.is_empty():
		return
	var coat: ShaderMaterial = _asking[0]
	var paint: BaseMaterial3D = _asking[1]
	if not coat.has_meta(&"text"):
		return
	var text: Text = coat.get_meta(&"text")
	text.answered = true
	text.from = own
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
	_copy(coat, paint, text.values)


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
