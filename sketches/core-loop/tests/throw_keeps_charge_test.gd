extends "res://tests/throw_finds_test.gd"
# smoke: solo fixed-fps=60 timeout=180s
# guards: src/combat/machine_throw.gd quiet_the_gun _throw
# guards: src/movement/player_ball.gd hold_fire

# A throw and a gun that charges. A dash that throws leaves a charge under way alone. A press of the gun that throws fires
# nothing for a moment, and if it is still held after that, the charge begins. A tap that throws never fires.
# A second tap soon after it, let go at once, is meant for the gun and fires.
# PLANT --plant-any -> [a dash that throws lets no shot go and the charge grows on]: the gun is pressed with the dash, so the throw quiets it
# PLANT --plant-loud -> [a tap that throws fires nothing]: the dial beat.throw_alone stands at 0

@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast")
# The ball is this far from the machine when a charge starts, so that it is half full at the throw.
const AHEAD_M := 9.0
const QUIET_S := 0.3
const CHARGES_BY_S := 0.7
const TAP_WATCH_S := 0.6
# The second tap comes this long after the throw, well inside the quiet, and its shot no later than this after it.
const AGAIN_S := 0.1

var _shots := 0


func _suite() -> String:
	return "throw_keeps_charge_test"


func _all() -> void:
	_listen()
	_since_beat = BEAT_S * 0.5
	ChallengeDials.set_overrides({"beat.answer": 1.0, "beat.throw_alone": 0.0 if T.plant_active("--plant-loud") else 1.0}, true)
	_game.events.shot_fired.connect(func(_w: String, _f: Vector3, _to: Vector3) -> void: _shots += 1)
	_t.eq("the gun in hand charges", _gun().trigger, "tap_charge")
	for hz: int in _rates():
		Engine.physics_ticks_per_second = hz
		await _dash_throws(hz)
		await _held_press_throws(hz)
		await _tap_throws(hz)
		await _second_tap_fires(hz)
	_source.hold = {}
	ChallengeDials.set_overrides({"beat.answer": 1.0, "beat.throw_alone": 1.0}, true)
	# The engine aborts as it closes if this is still set.
	MusicBeat.heard = Callable()


func _gun() -> Dictionary:
	return _game.combat.weapon_driver.state_snapshot()


# The least and the most that the gun is charged while `seconds` go by.
func _watch(hz: int, seconds: float) -> Vector2:
	var span := Vector2(INF, 0.0)
	for i in roundi(seconds * hz):
		await physics_frame
		var charge: float = _gun().charge
		span = Vector2(minf(span.x, charge), maxf(span.y, charge))
	return span


# The gun is pressed before the ram, for a press after it would throw.
func _dash_throws(hz: int) -> void:
	_source.hold = {}
	_game.player.reset_to(_spot("open"))
	_clear_away()
	_game.combat.machine_throw.clear()
	await _watch(hz, 0.5)
	var spot := _spot("open")
	var first := _still(spot + Vector3(0.0, 0.0, AHEAD_M))
	first.max_hp = 1000.0
	first.hp = first.max_hp
	_game.player.reset_to(spot, Vector3(0.0, 0.0, BANK_MPS))
	_source.press = {"fire_pressed": true}
	_source.hold = {"fire_held": true}
	for i in hz:
		await physics_frame
		if _game.combat.machine_throw.ringing != null:
			break
	first.set_physics_process(true)
	_threw.clear()
	_shots = 0
	var before: float = _gun().charge
	_source.press = {"movement_pressed": true, "fire_pressed": T.plant_active("--plant-any")}
	var after := await _watch(hz, 0.2)
	_t.check("%d Hz, a charge is under way and a dash throws" % hz, before > 0.0 and before < 0.9 and _threw.size() == 1, "charge %.2f, %d thrown" % [before, _threw.size()])
	_t.check("%d Hz, a dash that throws lets no shot go and the charge grows on" % hz, _shots == 0 and after.x >= before and after.y > before,
		"%d shots, charge %.2f, then %.2f to %.2f" % [_shots, before, after.x, after.y])


func _held_press_throws(hz: int) -> void:
	await _rings_at(hz, false)
	await _watch(hz, 0.1)
	_shots = 0
	_source.press = {"fire_pressed": true}
	_source.hold = {"fire_held": true}
	var quiet := await _watch(hz, QUIET_S - 0.02)
	_t.check("%d Hz, a held press that throws neither fires nor charges at first" % hz, _threw.size() == 1 and _shots == 0 and quiet.y == 0.0,
		"%d thrown, %d shots, charge %.2f" % [_threw.size(), _shots, quiet.y])
	await _watch(hz, CHARGES_BY_S - QUIET_S + 0.02)
	var charge: float = _gun().charge
	_t.check("%d Hz, and then the charge builds" % hz, charge > 0.0, "charge %.2f, %d shots" % [charge, _shots])
	var sparks := _shots
	_source.hold = {}
	await _watch(hz, 0.2)
	_t.check("%d Hz, and goes off when it is let go" % hz, _shots > sparks, "%d shots, then %d" % [sparks, _shots])


func _tap_throws(hz: int) -> void:
	await _rings_at(hz, false)
	_shots = 0
	_source.press = {"fire_pressed": true, "fire_held": true}
	await _watch(hz, TAP_WATCH_S)
	_t.check("%d Hz, a tap that throws fires nothing" % hz, _threw.size() == 1 and _shots == 0, "%d thrown, %d shots" % [_threw.size(), _shots])


func _second_tap_fires(hz: int) -> void:
	await _rings_at(hz, false)
	_shots = 0
	_source.press = {"fire_pressed": true, "fire_held": true}
	await _watch(hz, AGAIN_S)
	var early := _shots
	var threw := _threw.size()
	_source.press = {"fire_pressed": true, "fire_held": true}
	await _watch(hz, AGAIN_S)
	_t.check("%d Hz, a second tap soon after a tap that throws fires at once" % hz, threw == 1 and _threw.size() == 1 and early == 0 and _shots > 0,
		"%d thrown, then %d, %d shots before it, %d after" % [threw, _threw.size(), early, _shots - early])
