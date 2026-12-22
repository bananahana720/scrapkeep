extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const MindRest := preload("res://src/boss/mind_rest.gd")
const Mind := preload("res://src/boss/mind.gd")
const Harmony := preload("res://src/presentation/harmony.gd")
const T := preload("res://tests/support/t.gd")

# The Mind is heard only while it is there. It books its sounds ahead, and the sound system plays on while the game is
# paused: nothing booked is heard over a pause, in the fight or while the gloves come down, and the rest goes on
# afterwards. In the silence the ball's own rolling is all there is, no chime and no tick of the hook, as loud as it is fast. A player who dies to it hears no more of it on the summary. The wind of its end leaves with its room.
#
# Evidence limit: starts of booked sounds in the music engine, without a sound device.

const LISTEN_S := 3.0
const LISTEN_CAP := 60000
const RUN_PATH := "user://mind_quiet_run.json"

var _t := T.new("mind_quiet_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	await _dies()
	await _wins()
	quit(_t.verdict())


func _enter(run_path := "") -> Array:
	var game := Game.new()
	game.test_mode = true
	game.run_store_path = run_path
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	game.flow.victory_lap = false
	Harness.boot(game)
	Harness.enter_world(game, 3)
	game.run.set_max_hp(100000.0)
	var mod = Harness.module(game, 3)
	while not mod.beat.running:
		await physics_frame
	await _ticks(200)
	return [game, mod]


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


# The music engine keeps real time here, however fast the ticks run, so what is booked is waited for by its own clock.
func _listen(game) -> bool:
	var until: int = game.audio().engine.clock + roundi(LISTEN_S * Harmony.RATE)
	for i in LISTEN_CAP:
		if game.audio().engine.clock >= until:
			break
		await process_frame
	return game.audio().engine.clock >= until


# How many of the Mind's booked sounds have started so far.
func _heard(game, sounds: Array) -> int:
	return game.audio().engine.stinger_starts.filter(func(row): return row[0] in sounds).size()


func _paused(game, sounds: Array) -> int:
	var before := _heard(game, sounds)
	game.hold_notes(true)
	var played_on := await _listen(game)
	_t.check("the sound system plays on in the pause", paused and played_on)
	var out := _heard(game, sounds) - before
	game.hold_notes(false)
	return out


func _dies() -> void:
	var made: Array = await _enter(RUN_PATH)
	var game = made[0]
	var mod = made[1]
	_t.check("the clock ticks in the fight", _heard(game, Mind.SOUNDS) > 0)
	_t.eq("nothing of the fight is heard over a pause", await _paused(game, Mind.SOUNDS), 0)
	var before := _heard(game, Mind.SOUNDS)
	await _ticks(200)
	_t.check("the clock ticks on after the pause", _heard(game, Mind.SOUNDS) > before)
	game.run.damage(1000000.0, "mind_lane")
	before = _heard(game, Mind.SOUNDS)
	_t.check("the sound system plays on after a lost run", await _listen(game))
	_t.eq("a lost run goes to its summary", game.flow.state_name(), "summary")
	_t.check("the fight is over there", not mod.active() and not is_instance_valid(mod.warden))
	_t.eq("and nothing more of it is heard", _heard(game, Mind.SOUNDS) - before, 0)
	game.free()
	DirAccess.remove_absolute(RUN_PATH)


func _wins() -> void:
	var made: Array = await _enter()
	var game = made[0]
	var mod = made[1]
	mod.jump_to_phase(4)
	await _ticks(200)
	var before := _heard(game, Mind.REST_SOUNDS)
	await Harness.fight(game, mod, 2000)
	await _ticks(10)
	_t.check("the gloves have still to come down", mod.rest.on() and mod.rest.clock < mod.rest.lands[0] - 0.2)
	_t.eq("no glove is heard over a pause", await _paused(game, Mind.REST_SOUNDS), 0)
	var bed = game.audio().get_node("WeatherBed")
	game.player.source.hold = {"move": Vector2(0.0, 1.0)}
	while mod.rest.clock < MindRest.LATEST + MindRest.TAIL:
		await physics_frame
	var loudest := -100.0
	for i in 120:
		await physics_frame
		loudest = maxf(loudest, bed.volume_db)
	_t.eq("in the silence the ball is heard rolling", game.audio().weather_bed(), Mind.ROLL)
	var chimes: int = game.audio().cue_log.filter(func(cue): return cue[0] == "carved").size()
	game.events.carved.emit(game.player.ball_position(), 1.0, 16.0)
	var ticks: int = game.audio().cue_log.filter(func(cue): return cue[1] == "lock_tick").size()
	game.events.line_state_changed.emit("locked", null, game.player.ball_position(), "")
	_t.eq("the hook finding something has no tick there", game.audio().cue_log.filter(func(cue): return cue[1] == "lock_tick").size(), ticks)
	_t.eq("a finished curve has no chime there", game.audio().cue_log.filter(func(cue): return cue[0] == "carved").size(), chimes)
	_t.check("and no card comes up", not game.ctx.screen_busy.settled(0.0))
	_t.check("very quietly", loudest > -36.0 and loudest < -28.0, "%.1f dB" % loudest)
	game.player.source.hold = {}
	var hub: Vector3 = mod.pad.global_position
	game.player.reset_to(mod.drop_point(hub.x + 20.0, hub.z, game.tuning.RADIUS))
	await _ticks(60)
	_t.check("and not at all when it lies still", bed.volume_db < -70.0, "%.1f dB" % bed.volume_db)
	while mod.rest.clock < MindRest.OFFER_AT + 0.2:
		await physics_frame
	_t.eq("all four are heard after it", _heard(game, Mind.REST_SOUNDS) - before, MindRest.GLOVES)
	_t.eq("the wind is back", game.audio().weather_bed(), Mind.WIND)
	mod.exit_arena()
	_t.check("and leaves with the room", game.audio().weather_bed() != Mind.WIND, game.audio().weather_bed())
	game.free()
