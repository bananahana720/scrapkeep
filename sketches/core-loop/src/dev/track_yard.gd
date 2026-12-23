extends "res://src/dev/ground_yard.gd"
# The great track as the park it is, not laid in the sky: `agent-play.mjs start --beyond --ground track`. Goes to its stage,
# puts the ball on its round and the fires and pools on the ground. Keys as in every yard, and 6 tries the next light in
# artifacts/local/lights.json: a list of rows laid over the park's own look, colours as hex, read again at every press.

const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")

const LIGHTS := "res://../../artifacts/local/lights.json"
const STAGE := 8
const PLAN := KEPT + "round.json"

var _tried := -1


func _open() -> void:
	if game.ctx.run.stage != STAGE:
		_ready_in = 120
		game.flow.enter_stage(STAGE, Vector3.ZERO, false)
		return
	super()


func height(x: float, z: float) -> float:
	return game.ctx.terrain.height(x, z)


func _open_ground() -> Dictionary:
	global_position = Vector3.ZERO
	print("[heat] ground ", game.ctx.terrain.map().title)
	return _plan_of(PLAN)


func _lay() -> Array:
	return _stand(_plan_of(PLAN))


func _next_ground() -> void:
	pass


# The park has its own hour and its own sky.
func _darken() -> void:
	_sky.visible = false


func _process(delta: float) -> void:
	super(delta)
	var down := Input.is_physical_key_pressed(KEY_6)
	if down and not _was.get(KEY_6, false):
		_next_light()
	_was[KEY_6] = down


func _next_light() -> void:
	var rows = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path(LIGHTS)))
	if not rows is Array or rows.is_empty():
		print("[heat] no lights in ", LIGHTS)
		return
	_tried = (_tried + 1) % rows.size()
	var park: Dictionary = game.ctx.terrain.map_for(STAGE).park
	var look: Dictionary = WorldLook.stage_look(STAGE, game.ctx.stages.world_of(STAGE), park.map, park)
	look.merge(_read(rows[_tried]), true)
	GraphicsPreset.enter_world(game.ctx.terrain.geometry_root(STAGE), game.ctx.terrain.environment, look)
	print("[heat] light %d" % _tried)


static func _read(row: Dictionary) -> Dictionary:
	var out := {}
	for key: String in row:
		var value = row[key]
		if value is Dictionary:
			value = _read(value)
		elif value is Array:
			value = Vector3(value[0], value[1], value[2])
		elif value is String and Color.html_is_valid(value):
			value = Color(value)
		out[key] = value
	return out
