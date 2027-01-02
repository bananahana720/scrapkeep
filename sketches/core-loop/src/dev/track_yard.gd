extends "res://src/dev/ground_yard.gd"
# The great track as the park it is, not laid in the sky: `agent-play.mjs start --beyond --ground track`. Goes to its stage,
# puts the ball on its round and the fires and pools on the ground. Keys as in every yard, and 6 tries the next light in
# artifacts/local/lights.json: a list of rows laid over the park's own look, colours as hex, read again at every press.
# Key 4 keeps the great ball on its circle at the top, and once it is there sends its next turn over the short one. 3 lets it go.

const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const GreatRound := preload("res://src/world/great_round.gd")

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
	if _fresh(KEY_6):
		_next_light()
	if _fresh(KEY_4):
		_circle()
	if _fresh(KEY_3):
		var ball: GreatRound = game.world.great_ball
		ball.stop_circling()


func _fresh(key: Key) -> bool:
	var down := Input.is_physical_key_pressed(key)
	var fresh: bool = down and not _was.get(key, false)
	_was[key] = down
	return fresh


func _circle() -> void:
	var ball: GreatRound = game.world.great_ball
	var short := ball.turn_short()
	if not short:
		var _in_s := ball.keep_circling(height)
	print("[track] ", "a short turn next, " if short else "it circles, ", ball.next_turn())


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
