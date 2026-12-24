# smoke: timeout=900s
# PLANT --plant-late-blow -> [the blow lands in the tick of the hit at 60 Hz, the blow lands in the tick of the hit at 90 Hz, the blow lands in the tick of the hit at 120 Hz]
# PLANT --plant-late-win -> [the word of the win stands within three seconds at 60 Hz, the word of the win stands within three seconds at 90 Hz, the word of the win stands within three seconds at 120 Hz, the trophy is up within four seconds at 60 Hz, the trophy is up within four seconds at 90 Hz, the trophy is up within four seconds at 120 Hz, the way out stands open with the word at 60 Hz, the way out stands open with the word at 90 Hz, the way out stands open with the word at 120 Hz]
extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const T := preload("res://tests/support/t.gd")

# The end of the Waking as a player meets it, at three clock rates. The ball rolls up the last of the
# climb into the bolt. The test itself says when that is, by where the ball is, and counts from there:
# the blow in the same tick, the word within three seconds, the trophy within four, the way out open
# with the word, the knock from below about seven seconds after the hit. The ball keeps its way and
# its speed, the view stays the player's, and a ball that rolls through the way out is gone at once.
#
# Evidence limit: headless. What the picture shows of it is for the film.

const WORD := 3.0
const TROPHY := 4.0
const KNOCK := 7.0

var t := T.new("waking_win_test")
var game
var boss
var ball
# How high the ram hung before the blow.
var _hung := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	var rate := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _whole(hz)
		await _leave(hz)
	Engine.physics_ticks_per_second = rate
	game.free()
	quit(t.verdict())


# Up the last of the climb. True once the ball stands where the bolt is.
func _climb() -> bool:
	Harness.boot(game)
	Harness.enter_world(game, 2)
	boss = Harness.module(game, 2)
	ball = game.player
	boss.jump_to_phase(4)
	for i in Engine.physics_ticks_per_second / 2:
		await physics_frame
	var f: Floors = boss.floors
	var ahead := (f.ramp_at(4.95) - f.ramp_at(4.9)).normalized()
	ball.reset_to(boss.arena_center() + f.ramp_at(4.9) + Vector3.UP, ahead * 20.0)
	f.riding = true
	f.built_angle = 4.9
	f.ride_angle = 4.9
	game.ctx.camera.snap((ahead * Vector3(1, 0, 1)).normalized())
	for i in Engine.physics_ticks_per_second * 2:
		var before: float = f.ramp_angle(ball.shown_position() - boss.arena_center())
		if before > Floors.RAMP_ARC - Floors.STRIKE_ARC - 0.06 and T.plant_active("--plant-late-blow"):
			boss.set_physics_process(false)
		_hung = boss.finale_props()[0].y
		await physics_frame
		if f.ramp_angle(ball.shown_position() - boss.arena_center()) > Floors.RAMP_ARC - Floors.STRIKE_ARC:
			# The next tick is the first that begins with the ball there. In that one the blow falls.
			await physics_frame
			return true
	return false


func _whole(hz: int) -> void:
	game.presentation.ceremony.crest_armed = true
	game.presentation.audio.reset_cue_log()
	var hit: bool = await _climb()
	var bar: int = boss.warden.chunks_left()
	var ram: float = boss.finale_props()[0].y
	var booms: Array = game.presentation.audio.cues_since(0).filter(func(cue): return cue[1] == "slam_boom")
	t.check("the blow lands in the tick of the hit at %d Hz" % hz, hit and boss.seating() > 0.0 and bar == 0 and boss.floor_light() > 0.0 and booms.size() == 1 and _hung - ram > 2.0,
		"hit %s, scene %.3f s, bar %d, light %.1f m, %d booms, ram down %.1f m" % [hit, boss.seating(), bar, boss.floor_light(), booms.size(), _hung - ram])
	if boss.seating() == 0.0:
		boss.set_physics_process(true)
		boss.seat_bolt()
	if T.plant_active("--plant-late-win"):
		boss.set_physics_process(false)
	var yaw: float = game.ctx.camera.yaw
	var last: Vector3 = ball.planar_velocity()
	var out := {"word": INF, "trophy": INF, "door": INF, "knock": INF, "line": INF, "gone": INF, "quiet": INF, "turned": 0.0, "braked": 0.0, "slow": 0.0}
	var clock := [0.0]
	var struck := func(which: int, _beat: Dictionary): out.knock = minf(out.knock, clock[0]) if which == 1 else out.knock
	var spoke := func(line: String): out.line = clock[0] if line == "waking.downstairs" else out.line
	var quiet := func(on: bool): out.quiet = clock[0] if on else out.quiet
	game.ctx.deep_beat.struck.connect(struck)
	game.events.boss_spoke.connect(spoke)
	game.events.quiet_scene.connect(quiet)
	while clock[0] < 25.0 and out.gone == INF:
		await physics_frame
		clock[0] += 1.0 / hz
		if T.plant_active("--plant-late-win") and clock[0] > 4.0:
			boss.set_physics_process(true)
		if game.flow.state_name() not in ["boss", "victory"]:
			out.gone = clock[0]
			break
		if out.word == INF and "stamp" in game.presentation.flourish.live_kinds():
			out.word = clock[0]
		if out.trophy == INF and game.presentation.ceremony.active():
			out.trophy = clock[0]
		if out.door == INF and boss.way_out_at().is_finite():
			out.door = clock[0]
		if clock[0] < 1.0:
			var now: Vector3 = ball.planar_velocity()
			out.braked = maxf(out.braked, last.length() - now.length())
			last = now
		out.slow = maxf(out.slow, 1.0 - Engine.time_scale)
		out.turned = maxf(out.turned, absf(angle_difference(yaw, game.ctx.camera.yaw)))
	game.ctx.deep_beat.struck.disconnect(struck)
	game.events.boss_spoke.disconnect(spoke)
	game.events.quiet_scene.disconnect(quiet)
	print("END at %d Hz: %s" % [hz, out])
	t.check("the word of the win stands within three seconds at %d Hz" % hz, out.word <= WORD, "%.2f s" % out.word)
	t.check("the trophy is up within four seconds at %d Hz" % hz, out.trophy <= TROPHY, "%.2f s" % out.trophy)
	t.check("the way out stands open with the word at %d Hz" % hz, out.door <= WORD and out.door <= out.word, "%.2f s" % out.door)
	t.check("the quiet scene comes after the win, whole and in order, at %d Hz" % hz,
		out.trophy < out.quiet and out.quiet < out.knock and out.knock < out.line and out.line < out.gone and out.gone < 20.0, str(out))
	if not T.plant_active("--plant-late-win"):
		t.check("the knock comes about seven seconds after the hit at %d Hz" % hz, absf(out.knock - KNOCK) < 1.3, "%.2f s" % out.knock)
	t.check("nothing slows ball or time and nothing turns the view at %d Hz" % hz, out.braked < 2.0 and out.slow == 0.0 and out.turned < 0.02, str(out))


# Whoever wants to go goes, in the middle of it all.
func _leave(hz: int) -> void:
	game.presentation.ceremony.crest_armed = false
	await _climb()
	if boss.seating() == 0.0:
		boss.set_physics_process(true)
		boss.seat_bolt()
	for i in hz * 2:
		await physics_frame
	var held: bool = game.flow.state_name() == "victory" and game.flow.roams()
	var out: Vector3 = (boss.way_out_at() - boss.arena_center()) * Vector3(1, 0, 1)
	var way := out.normalized()
	ball.reset_to(boss.arena_center() + way * 25.0 + Vector3.UP * 1.0, way * 24.0)
	var ticks := 0
	while game.flow.state_name() == "victory" and ticks < hz * 2:
		await physics_frame
		ticks += 1
	t.check("a ball that rolls out through the way out is on its way at %d Hz" % hz, held and ticks < hz, "%s, after %.2f s, %s" % [held, float(ticks) / hz, game.flow.state_name()])
	t.check("and it leaves no silence behind at %d Hz" % hz, not game.presentation.audio.stillness)
