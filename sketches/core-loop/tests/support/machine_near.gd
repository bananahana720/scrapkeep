extends Node3D

# A machine stood at a set distance from the ball, for a test that fakes a fight by emitting the crowd score:
# while the score is a fight's it has a blow booked on the ball, and as it drops the fight is over at once.
# With no machine attacking the score alone is no fight (screen_busy.gd).

const LandingBook := preload("res://src/combat/landing_book.gd")
const MixRows := preload("res://src/presentation/mix_rows.gd")

var range_m := 40.0
# Read by whatever walks the machines (world.gd director_held, audio.gd).
var kind := ""
var _ball
var _busy
var _attacks := false


static func stand(game, at_m := 40.0) -> Node3D:
	var machine = new()
	machine._ball = game.player
	machine._busy = game.ctx.screen_busy
	machine.range_m = at_m
	game.add_child(machine)
	machine.add_to_group("enemy")
	game.events.pressure_changed.connect(machine._on_pressure)
	machine._process(0.0)
	return machine


func is_dead() -> bool:
	return false


func attack(on: bool) -> void:
	_attacks = on
	if on:
		LandingBook.claim(self, 1.0)
		_busy.step(0.0)
	else:
		LandingBook.cancel(self)


func _on_pressure(pressure: float) -> void:
	var on := MixRows.combat_after(_attacks, pressure)
	if on == _attacks:
		return
	attack(on)
	if not on:
		_busy.fight_over()


func _process(_delta: float) -> void:
	global_position = _ball.shown_position() + Vector3(range_m, 0.0, 0.0)
	if _attacks:
		LandingBook.claim(self, 1.0)
