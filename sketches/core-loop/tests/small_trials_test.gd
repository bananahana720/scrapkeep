extends SceneTree

const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")
const SmallTrials := preload("res://src/core/small_trials.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Junk := preload("res://src/build/junk.gd")
const Thunder := preload("res://src/core/thunder.gd")
const Parts := preload("res://src/build/parts.gd")
const Ceremony := preload("res://src/presentation/reward_ceremony.gd")
const DamRide := preload("res://src/world/park/dam_ride.gd")
const WeatherAudio := preload("res://src/presentation/weather_audio.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

# Four small rules on trial (src/core/small_trials.gd):
#   a  all off at the start, only what is named goes on, and F2's swap turns what was named off and on
#   j  jump: early in a push it takes the push back when off and keeps it when on; the next one gives it back, however the
#      ball is made to hop, so hopping holds no speed for ever; a jump late in the push is as it was
#   r  roll: silent when off, in the air, at a standstill and when paused; louder and higher with speed; lower for a warning
#   p  part: a chosen part is armed only when on, and flashes once; a found part is as it was
#   s  ride: gauge, tools, cogs, goal line and messages go only when on and only while the ball flies out; the marks of
#      danger, the arches and the names of prizes stay

@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_call_argument", "untyped_declaration")

const START := Vector3(0.0, 1.03, 0.0)
const GONE := ["_health", "ability_bar", "instrument_display", "_cogs", "_objective", "_toast_row", "nixie_rail", "consumable_slot", "carried_note"]
const STAY := ["danger_mark", "hurt_mark", "_strike_ring", "stop_ring", "edge_markers", "part_name", "pickup_lines"]

var t := T.new("small_trials_test")
var _game
var _world: Node3D
var _ball
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	t.check("a all off at the start", not SmallTrials.any_on())
	_names()
	await _jumps()
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	t.check("a off in a start that names none", not SmallTrials.any_on())
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for i in 40:
		await physics_frame
	SimClock.movie_input = true
	_swaps()
	_game.player.process_mode = Node.PROCESS_MODE_DISABLED
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		_rolls(hz)
	_parts()
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _rides(hz)
	Engine.physics_ticks_per_second = 90
	SmallTrials.reset_for_tests()
	Junk.reset_for_tests()
	Thunder.reset_for_tests()
	SimClock.reset_for_tests()
	_game.free()
	quit(t.verdict())


func _on() -> Array:
	return [SmallTrials.roll, SmallTrials.part, SmallTrials.ride, SmallTrials.jump]


func _names() -> void:
	t.eq("a two names", [SmallTrials.ask("roll,jump"), _on()], [[], [true, false, false, true]])
	t.eq("a all", [SmallTrials.ask("all"), _on()], [[], [true, true, true, true]])
	t.eq("a a name nobody knows", [SmallTrials.ask("part,moon"), _on()], [["moon"], [false, true, false, false]])
	t.eq("a none", [SmallTrials.ask(""), _on()], [[], [false, false, false, false]])


func _swaps() -> void:
	SmallTrials.ask("part,ride")
	_game.dev = true
	_f2()
	t.eq("a F2 turns what was named off", [_on(), Thunder.on], [[false, false, false, false], false])
	_f2()
	t.eq("a and on again, and nothing else", [_on(), Thunder.on, Junk.any_on()], [[false, true, true, false], false, false])
	SmallTrials.reset_for_tests()


func _f2() -> void:
	var press := InputEventKey.new()
	press.keycode = KEY_F2
	press.physical_keycode = KEY_F2
	press.pressed = true
	# In test mode the game hears no keys.
	_game.test_mode = false
	root.push_input(press)
	_game.test_mode = true


# --- jump ---

func _jumps() -> void:
	_world = Node3D.new()
	root.add_child(_world)
	var ground := StaticBody3D.new()
	ground.position = Vector3(0.0, -1.0, 0.0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4000.0, 2.0, 4000.0)
	shape.shape = box
	ground.add_child(shape)
	_world.add_child(ground)
	var events = GameEvents.new()
	_world.add_child(events)
	_ball = PlayerBall.new()
	_world.add_child(_ball)
	_ball.setup(Tuning.new(), events, START)
	_ball.source = _source
	_ball.fit_class(ClassDef.by_id("pylon_engineer"))
	var cruise: float = _ball.tuning.f("cruise")
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		SmallTrials.jump = false
		var off: Dictionary = await _hops(0.3, false)
		SmallTrials.jump = true
		var on: Dictionary = await _hops(0.3, false)
		t.check("j %d off, the first jump takes the push back" % hz, off.flights[0] < 1.08 * cruise, _say(off, cruise))
		t.check("j %d on, it keeps it" % hz, on.flights[0] > 1.15 * cruise, _say(on, cruise))
		t.check("j %d on, the next one gives it back" % hz, on.flights[1] < 1.08 * cruise, _say(on, cruise))
		t.check("j %d on, never faster than a push makes it" % hz, on.most < 1.3 * cruise, _say(on, cruise))
		# A jump on the very tick of the landing: the ball never counts as landed.
		var held: Dictionary = await _hops(0.3, true)
		t.check("j %d on, a jump out of the landing itself gives it back" % hz, held.flights[1] < 1.08 * cruise and held.flights[2] < 1.08 * cruise, _say(held, cruise))
		var late_on: Dictionary = await _hops(0.875, false)
		SmallTrials.jump = false
		var late_off: Dictionary = await _hops(0.875, false)
		t.near("j %d a late jump is as it was" % hz, late_on.flights[0], late_off.flights[0], 0.01)
	SmallTrials.reset_for_tests()
	Engine.physics_ticks_per_second = 90
	_world.free()


func _say(run: Dictionary, cruise: float) -> String:
	return "flights %s, most %.2f, cruise %.1f" % [run.flights, run.most, cruise]


func _speed() -> float:
	return _ball.planar_velocity().length()


# A jump that starts a push on landing, then three more, each `u` of the way through its push, or with `at_once` the
# later ones out of the landing itself. The speed in each of the three flights, and the most there was.
func _hops(u: float, at_once: bool) -> Dictionary:
	var cruise: float = _ball.tuning.f("cruise")
	var decay := float(Tuning.bank_row("pylon_engineer")["decay_s"])
	_ball.reset_to(START, Vector3(0.0, 0.0, -cruise))
	_source.hold = {"move": Vector2(0.0, 1.0)}
	_source.press = {}
	await _seconds(0.2)
	var out := {"flights": [], "most": 0.0}
	await _jump(out)
	for i in 3:
		if at_once and i > 0:
			await _until_low()
		else:
			await _until_ground(true, out)
			await _seconds(u * decay)
		await _jump(out)
		out.flights.append(snappedf(_speed(), 0.01))
	return out


func _seconds(seconds: float) -> void:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _jump(out: Dictionary) -> void:
	_source.press = {"jump_pressed": true}
	await _until_ground(false, out)
	await _seconds(0.1)


func _until_ground(there: bool, out: Dictionary) -> void:
	for i in 4 * Engine.physics_ticks_per_second:
		await physics_frame
		out.most = maxf(out.most, _speed())
		if _ball.state.grounded == there:
			return


# Just over the ground on the way down with the spare jump used up, so the press waits in the buffer for the landing.
func _until_low() -> void:
	_source.press = {"jump_pressed": true}
	await _seconds(0.1)
	for i in 4 * Engine.physics_ticks_per_second:
		await physics_frame
		if _ball.state.velocity.y < -1.0 and _ball.ball_position().y < START.y + 0.6:
			return


# --- roll ---

# What is heard after `seconds` at this speed: [share, dB, pitch].
func _heard(speed: float, grounded := true, seconds := 0.5) -> Array:
	var audio = _game.presentation.audio
	_game.player.state.velocity = Vector3(0.0, 0.0, -speed)
	_game.player.state.grounded = grounded
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		audio.tend_roll(1.0 / Engine.physics_ticks_per_second)
	var voice = audio.get_node_or_null("RollBed")
	if voice == null:
		return [0.0, -80.0, 1.0]
	return [audio.roll_heard, voice.volume_db, voice.pitch_scale]


func _rolls(hz: int) -> void:
	var audio = _game.presentation.audio
	audio.reset_room_for_tests()
	SmallTrials.roll = false
	var before := AudioServer.bus_count
	t.eq("r %d off, nothing rolls" % hz, _heard(28.0)[0], 0.0)
	if hz == 60:
		t.check("r off, no player is made", audio.get_node_or_null("RollBed") == null)
	SmallTrials.roll = true
	_heard(28.0)
	# The bed is made on another thread, the first time only. This does not wait for it.
	WeatherAudio.store_baked(SmallTrials.ROLL_BED, WeatherAudio.bake_bundle(SmallTrials.ROLL_BED))
	var full := _heard(28.0)
	var slow := _heard(10.0)
	t.near("r %d full at full speed" % hz, full[0], 1.0)
	t.check("r %d slower is quieter and lower" % hz, slow[0] > 0.1 and slow[1] < full[1] - 3.0 and slow[2] < full[2] - 0.1, "%s %s" % [slow, full])
	t.eq("r %d nothing near standstill" % hz, _heard(1.5)[0], 0.0)
	_heard(28.0)
	t.near("r %d half gone 0.06 s after it leaves the ground" % hz, _heard(28.0, false, 0.06)[0], 0.5, 0.15)
	t.eq("r %d and then silent" % hz, _heard(28.0, false)[0], 0.0)
	_heard(28.0)
	audio.sound_ready = true
	audio.play("enemy_windup", 0.0, 1.0, "SFX", "threat_window")
	t.near("r %d it steps back for a warning" % hz, _heard(28.0)[1], full[1] - 6.0)
	audio.reset_room_for_tests()
	paused = true
	t.eq("r %d silent when paused" % hz, _heard(28.0)[0], 0.0)
	paused = false
	audio.set_weather(SmallTrials.ROLL_BED)
	t.eq("r %d a room that plays the bed itself keeps it" % hz, _heard(28.0)[0], 0.0)
	audio.set_weather("")
	t.eq("r %d in the lane that steps back, on no new bus" % hz, [String(audio.get_node_or_null("RollBed").bus), AudioServer.bus_count], ["SfxRest", before])
	SmallTrials.roll = false
	t.eq("r %d switched off it goes" % hz, _heard(28.0)[0], 0.0)


# --- part ---

# Parts that first work when the ball boosts, dashes or shoots: a fact this test can send.
func _workable() -> Array:
	return Parts.CATALOGUE.keys().filter(func(id: String) -> bool: return Ceremony.payoff_fact(id) == "shot_fired")


func _parts() -> void:
	var ceremony = _game.presentation.ceremony
	var ids := _workable()
	if not t.check("p there are parts to choose", ids.size() >= 4, str(ids)):
		return
	var flashes := func(id: String) -> int: return ceremony.payoffs.filter(func(row): return row[0] == id).size()
	var sources := ["gate", "shop", "start_pick"]
	for i in sources.size():
		var id: String = ids[i]
		SmallTrials.part = false
		ceremony.present(ceremony.find_of(id, sources[i]))
		t.check("p off, a part from %s waits for nothing" % sources[i], not id in ceremony.armed(), str(ceremony.armed()))
		SmallTrials.part = true
		ceremony.present(ceremony.find_of(id, sources[i]))
		t.check("p on, it waits for its first work", id in ceremony.armed(), str(ceremony.armed()))
		_shoots()
		_shoots()
		ceremony.present(ceremony.find_of(id, sources[i]))
		_shoots()
		t.eq("p on, it flashes once, also when it is taken again", flashes.call(id), 1)
	ceremony.present(ceremony.find_of(ids[3], "crate").merged({"tier": "common"}, true))
	t.check("p on, a found part without a card is as it was", not ids[3] in ceremony.armed(), str(ceremony.armed()))
	SmallTrials.part = false


func _shoots() -> void:
	var from: Vector3 = _game.player.shown_position()
	_game.events.shot_fired.emit("arc_gun", from, from + Vector3.FORWARD * 9.0)


# --- ride ---

func _layers(names: Array) -> Array:
	return names.filter(func(piece): return _game.hud.get(piece).visibility_layer == 0)


func _drawn() -> void:
	await process_frame
	await process_frame


# The way out of the first park as it is played: the gates open, a prize is taken, the water lifts the ball over the dam,
# and the next park begins.
func _rides(hz: int) -> void:
	var player = _game.player
	player.process_mode = Node.PROCESS_MODE_INHERIT
	player.source = Intent.Scripted.new()
	for on: bool in [false, true]:
		SmallTrials.ride = on
		var say := "s %d %s, " % [hz, "on" if on else "off"]
		if _game.run.stage != 1:
			_game.flow.enter_stage(1, Vector3.ZERO, false)
		await _seconds(0.05)
		var at: Vector3 = _game.ctx.terrain.drop_point(-16.0, 581.0, player.tuning.RADIUS + 0.05)
		_game.flow.unseal()
		for i in floori(DamRide.STILL * hz) - 2:
			player.reset_to(at)
			await physics_frame
		_game.build.gates.close()
		_game.events.reward_chosen.emit("")
		t.eq(say + "the prize is taken and all is there", [_game.flow.state_name(), _game.flow.leaving(), _layers(GONE)], ["launch", false, []])
		player.reset_to(at, Vector3.BACK * 30.0)
		await _until_leaving(true)
		await _drawn()
		t.check(say + "the ball is leaving", _game.flow.leaving() and _game.flow.in_play())
		t.eq(say + "the readouts", _layers(GONE), GONE if on else [])
		t.eq(say + "danger, arches and names stay", _layers(STAY), [])
		await _until_leaving(false)
		await _drawn()
		t.eq(say + "back in the next park", [_game.run.stage, _layers(GONE)], [2, []])
	SmallTrials.ride = false


func _until_leaving(on: bool) -> void:
	for i in 15 * Engine.physics_ticks_per_second:
		if _game.flow.leaving() == on:
			return
		await physics_frame
