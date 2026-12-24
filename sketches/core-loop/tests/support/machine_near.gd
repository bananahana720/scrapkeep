extends Node3D

# A machine stood at a set distance from the ball, for a test that fakes a fight by emitting the crowd
# score: with no machine near the ball the score alone is no fight (screen_busy.gd).

var range_m := 40.0
# Read by whatever walks the machines (world.gd director_held, audio.gd).
var kind := ""
var _ball


static func stand(game, at_m := 40.0) -> Node3D:
	var machine = new()
	machine._ball = game.player
	machine.range_m = at_m
	game.add_child(machine)
	machine.add_to_group("enemy")
	machine._process(0.0)
	return machine


func is_dead() -> bool:
	return false


func _process(_delta: float) -> void:
	global_position = _ball.shown_position() + Vector3(range_m, 0.0, 0.0)
