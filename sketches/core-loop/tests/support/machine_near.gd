extends Node3D

# A machine stood at a set distance from the ball, for a test that needs a fight: while it winds up near the ball there
# is one (screen_busy.gd). fight() starts and ends it at once, without the lull after a last blow.

var range_m := 20.0
var winding := false
# Where a blow it strikes from afar will land.
var mark: Node3D
# Read by whatever walks the machines (world.gd director_held, audio.gd, warning_lamps.gd).
var kind := ""
var radius := 1.0
var half_height := 1.0
var _ball
var _game


static func stand(game, at_m := 20.0) -> Node3D:
	var machine = new()
	machine._ball = game.player
	machine._game = game
	machine.range_m = at_m
	game.add_child(machine)
	machine.add_to_group("enemy")
	machine._process(0.0)
	return machine


func fight(on: bool) -> void:
	winding = on
	var busy = _game.ctx.screen_busy
	if on:
		busy.step(0.0)
	else:
		busy.fight_over()


func winding_up() -> bool:
	return winding or mark != null


func telegraph() -> Node3D:
	return mark


func is_dead() -> bool:
	return false


func _process(_delta: float) -> void:
	global_position = _ball.shown_position() + Vector3(range_m, 0.0, 0.0)
