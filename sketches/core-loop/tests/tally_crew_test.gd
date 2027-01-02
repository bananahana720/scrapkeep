extends "res://tests/throw_finds_test.gd"
# smoke: solo fixed-fps=60 timeout=120s
# guards: src/combat/tally_crew.gd on raise hears moves _tap _whistle _runs_on _strikes _comes_home _spares
# guards: src/combat/ally_husk.gd raise_from facts_of
# guards: src/movement/player_ball.gd owns_right_click

# With the dial crew on, what Tally throws gets up where it ends and waits. A whistle brings it home: on the beat through all that
# stand between, off the beat to the first. One under way hears no second call. No call changes how the ball rolls.
# PLANT --plant-no-crew -> [what Tally threw gets up]: the dial stays off
@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument")
const ClassDef := preload("res://src/core/class_def.gd")
const AWAY_M := 24.0
const BETWEEN: Array[float] = [9.0, 15.0]
const ROLLS_MPS := 14.0


func _suite() -> String:
	return "tally_crew_test"


func _all() -> void:
	_listen()
	_game.run.class_def = ClassDef.by_id("tally")
	_game.ctx.tuning.set_value("crew", 0.0)
	_t.check("with the dial off nobody gets up", await _throws_one() == 0)
	_game.ctx.tuning.set_value("crew", 0.0 if T.plant_active("--plant-no-crew") else 1.0)
	_t.check("what Tally threw gets up", await _throws_one() == 1)
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var label := "%d Hz: " % hz
		var beat := await _whistles(hz, 0.0, 1)
		_t.check(label + "on the beat it goes through both", beat.struck == 2, str(beat))
		_t.check(label + "and is home, in the ball's hands", beat.home == 1, str(beat))
		var off := await _whistles(hz, BEAT_S * 0.5, 1)
		_t.check(label + "off the beat it stops at the first", off.struck == 1 and off.home == 0, str(off))
		var twice := await _whistles(hz, BEAT_S * 0.5, 6)
		_t.check(label + "calling again while it runs gains nothing", twice.calls == 1 and twice.struck == 1, str(twice))
		var silent := await _whistles(hz, 0.0, 0)
		_t.check(label + "by itself it does nothing", silent.struck == 0 and silent.home == 0, str(silent))
		_t.check(label + "the ball rolls as without a call", beat.going.distance_to(silent.going) < 0.05 and off.going.distance_to(silent.going) < 0.05, "%s %s %s" % [beat.going, off.going, silent.going])
	Engine.physics_ticks_per_second = 60
	_game.ctx.tuning.set_value("crew", 0.0)
	MusicBeat.heard = Callable()


func _helpers() -> Array:
	return _game.combat.ally_husks.husks


func _empties() -> void:
	_game.combat.ally_husks.reset()
	_game.combat.crew.clear()


func _throws_one() -> int:
	_empties()
	_since_beat = 0.0
	await _rings_at(60, true)
	await _press(Vector3.BACK)
	for i in 150:
		await physics_frame
		if not _helpers().is_empty():
			break
	return _helpers().size()


# A helper waits behind two machines. Returns what so many whistles do, and how the ball rolls a third of a second later.
func _whistles(hz: int, since: float, times: int) -> Dictionary:
	_source.hold = {}
	_clear_away()
	_empties()
	_game.combat.machine_throw.clear()
	var spot := _spot("open")
	_game.player.reset_to(spot)
	for along in BETWEEN:
		var stands := _still(spot + Vector3(0.0, 0.0, along))
		stands.max_hp = 1000.0
		stands.hp = 1000.0
	var crew: RefCounted = _game.combat.crew
	crew.raise({"kind": "chaser", "elite": false, "radius": 1.0, "half_height": 1.2}, spot + Vector3(0.0, 0.0, AWAY_M))
	for i in roundi(hz * 0.5):
		await physics_frame
	var before := [crew.struck, crew.homes, crew.calls]
	_game.player.reset_to(spot, Vector3(ROLLS_MPS, 0.0, 0.0))
	_game.camera.snap(Vector3.RIGHT)
	var going := Vector3.INF
	# The ball stays where the two stand between it and the helper.
	for i in hz * 2:
		_since_beat = since
		if i < times * 3 and i % 3 == 0:
			_source.press = {"harpoon_pressed": true}
		await physics_frame
		if i == roundi(hz * 0.083):
			going = _game.player.state.velocity
			_game.player.reset_to(spot)
	return {"struck": crew.struck - before[0], "home": crew.homes - before[1], "calls": crew.calls - before[2], "going": going}
