extends "res://tests/slope_ram_test.gd"
# guards: src/movement/player_ball.gd _stomping _strike_body _meets_in_passing
# smoke: solo fixed-fps=60 timeout=300s

# A jump that comes down on a machine stomps it, though the machine is an upright box and the ball meets its side.
# - On a free floor the PLACES jumps would land from 1 m before the machine's middle to 8 m past it. At least FEWEST stomp.
# - A ball that rolls down a slope into the same machine rams it and never stomps.
# Seen red by hand: only `normal.y > STOMP_RISE` in _stomping() of player_ball.gd (too few jumps stomp), and no
# `not state.grounded` there (the balls that roll down).

const PLACES := 19
const FEWEST := {"chaser": 8, "lobber": 5}
const ROLL_MPS := 20.0

var _kinds: Array[String] = []


func _suite() -> String:
	return "jump_stomp_test"


func _all() -> void:
	_game.combat.heft_override = 1.0
	_game.player.struck.connect(func(_enemy: Node3D, kind: String, _force: float): _kinds.append(kind))
	for hz in rates:
		Engine.physics_ticks_per_second = hz
		for kind: String in FEWEST:
			await _comes_down(kind, hz)
			await _rolls_down(kind, hz)


func _comes_down(kind: String, hz: int) -> void:
	var slope := _slope(0.0)
	var flight: float = 2.0 * _game.player.tuning.f("jump_speed") / _game.player.tuning.f("gravity") * ROLL_MPS
	var stomps := 0
	var rams := 0
	for k in PLACES:
		_unhurt(kind, slope)
		await physics_frame
		await physics_frame
		_game.player.reset_to(_on(slope, 0.0, 10.0 - flight - 1.0 + k * 0.5, Tuning.RADIUS + 0.02), Vector3(0.0, 0.0, ROLL_MPS))
		_kinds.clear()
		for i in hz:
			_game.player.source.hold = {"jump_pressed": true, "jump_held": true} if i == 0 else {"jump_held": true}
			await physics_frame
			if not _kinds.is_empty():
				break
		stomps += int(_kinds.has("stomp"))
		rams += int(_kinds.has("ram"))
		_game.player.source.hold = {}
		_clear_away()
	_t.check("%d Hz, jumps that come down on a %s stomp it" % [hz, kind], stomps >= FEWEST[kind], "%d stomps, %d rams" % [stomps, rams])
	slope.free()


func _rolls_down(kind: String, hz: int) -> void:
	for degrees: float in [-22.0, -38.0]:
		var slope := _slope(degrees)
		_unhurt(kind, slope)
		await physics_frame
		await physics_frame
		_game.player.reset_to(_on(slope, 0.0, -4.0, Tuning.RADIUS + 0.02), slope.global_basis.z * ROLL_MPS)
		_kinds.clear()
		for i in hz:
			await physics_frame
			if not _kinds.is_empty():
				break
		_t.check("%d Hz, a ball that rolls down %.0f degrees into a %s rams it" % [hz, -degrees, kind], _kinds == ["ram"], str(_kinds))
		_clear_away()
		slope.free()

