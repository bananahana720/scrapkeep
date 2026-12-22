extends "res://src/dev/ground_yard.gd"
# The great track as the park it is, not laid in the sky: `agent-play.mjs start --beyond --yard track`. Goes to its stage,
# puts the ball on its round and the fires and pools on the ground. Keys as in every yard.

const STAGE := 8
const PLAN := KEPT + "round.json"


func _open() -> void:
	if game.ctx.run.stage != STAGE:
		_ready_in = 120
		game.flow.enter_stage(STAGE, Vector3.ZERO, false)
		return
	super()


func height(x: float, z: float) -> float:
	return game.ctx.terrain.height(x, z)


func _lay() -> Array:
	global_position = Vector3.ZERO
	print("[heat] ground ", game.ctx.terrain.map().title)
	return _stand(JSON.parse_string(FileAccess.get_file_as_string(PLAN)))


func _next_ground() -> void:
	pass


# The park has its own hour and its own sky.
func _darken() -> void:
	_sky.visible = false
