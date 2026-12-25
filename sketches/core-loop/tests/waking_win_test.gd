# smoke: timeout=900s
# PLANT --plant-late-blow -> [the blow lands in the tick of the hit at 60 Hz, the blow lands in the tick of the hit at 90 Hz, the blow lands in the tick of the hit at 120 Hz]
# PLANT --plant-hasty -> [a ball thrown out at once is taken on once the blow has been seen at 60 Hz, a ball thrown out at once is taken on once the blow has been seen at 90 Hz, a ball thrown out at once is taken on once the blow has been seen at 120 Hz]
# PLANT --plant-dark-trophy -> [the trophy never darkens the next stage and shows its name at the edge there at 60 Hz, the trophy never darkens the next stage and shows its name at the edge there at 90 Hz, the trophy never darkens the next stage and shows its name at the edge there at 120 Hz]
# PLANT --plant-last-in-line -> [the trophy never darkens the next stage and shows its name at the edge there at 60 Hz, the trophy never darkens the next stage and shows its name at the edge there at 90 Hz, the trophy never darkens the next stage and shows its name at the edge there at 120 Hz, trophy, lesson and stamp are each seen once after a fight that comes first, the trophy before any find, a trophy that comes late goes by itself, and keeps no arch shut, waiting or up]
# PLANT --plant-kept -> [whoever does nothing is out within eleven seconds of the way out opening at 60 Hz, whoever does nothing is out within eleven seconds of the way out opening at 90 Hz, whoever does nothing is out within eleven seconds of the way out opening at 120 Hz]
# PLANT --plant-late-win -> [the word of the win stands within three seconds at 60 Hz, the word of the win stands within three seconds at 90 Hz, the word of the win stands within three seconds at 120 Hz, the trophy is up within four seconds at 60 Hz, the trophy is up within four seconds at 90 Hz, the trophy is up within four seconds at 120 Hz, the way out stands open with the word at 60 Hz, the way out stands open with the word at 90 Hz, the way out stands open with the word at 120 Hz]
extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const Achievements := preload("res://src/core/achievements.gd")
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
# Eleven on purpose: the scene became up to 0.7 s longer when the small bolt moved behind the knock.
const KEPT := 11.0
const LINE := 1.98
const SEEN := 3.0

var t := T.new("waking_win_test")
var game
var boss
var ball
# How high the ram hung before the blow.
var _hung := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rate := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _boot(hz)
		await _whole(hz)
		await _leave(hz)
		await _boot(hz)
		await _miss(hz)
		await _boot(hz)
		await _early(hz)
	Engine.physics_ticks_per_second = 60
	await _boot(60)
	await _fought(60)
	game.free()
	Engine.physics_ticks_per_second = rate
	quit(t.verdict())


# A game of its own: a trophy that has been shown is not shown again. The trophy keeps the time of the
# simulation, not of the wall.
func _boot(hz: int) -> void:
	if is_instance_valid(game):
		game.free()
		await process_frame
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.presentation.ceremony.now_ms = func(): return Engine.get_physics_frames() * 1000 / hz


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
		if T.plant_active("--plant-kept") and clock[0] > 9.0:
			boss.set_physics_process(clock[0] > 13.0)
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
	if not T.plant_active("--plant-late-win"):
		t.check("the last line stands its full time at %d Hz" % hz, out.gone - out.line >= LINE, "%.2f s" % (out.gone - out.line))
		t.check("whoever does nothing is out within eleven seconds of the way out opening at %d Hz" % hz, out.gone - out.door < KEPT, "%.2f s" % (out.gone - out.door))
	t.check("the quiet scene comes after the win, whole and in order, at %d Hz" % hz,
		out.trophy < out.quiet and out.quiet < out.knock and out.knock < out.line and out.line < out.gone and out.gone < 20.0, str(out))
	if not T.plant_active("--plant-late-win"):
		t.check("the knock comes about seven seconds after the hit at %d Hz" % hz, absf(out.knock - KNOCK) < 1.3, "%.2f s" % out.knock)
	t.check("nothing slows ball or time and nothing turns the view at %d Hz" % hz, out.braked < 2.0 and out.slow == 0.0 and out.turned < 0.02, str(out))


# The last blow itself may throw the ball out. It rolls on behind the arch, and the hall lets go when what the
# blow did has been seen. The trophy comes after it as a small card, and the medal waits for the end of the run.
func _early(hz: int) -> void:
	game.presentation.ceremony.crest_armed = true
	var show = game.presentation.ceremony
	var read := 0
	var dark := 0
	await _climb()
	if boss.seating() == 0.0:
		boss.set_physics_process(true)
		boss.seat_bolt()
	var center: Vector3 = boss.arena_center()
	var ticks := 0
	var gone := INF
	var far := 0.0
	var find := {}
	var named := 0
	var hasty := 0
	while ticks < hz * 12 and not (gone < INF and read > hz * 2):
		if ticks == hz / 2:
			var way: Vector3 = ((boss.way_out_at() - center) * Vector3(1, 0, 1)).normalized()
			ball.reset_to(center + way * 29.0 + Vector3.UP * 1.2, way * 28.0)
		if ticks == hz and T.plant_active("--plant-hasty"):
			game.flow.end_play_out(true)
		await physics_frame
		ticks += 1
		if gone == INF and game.flow.state_name() in ["boss", "victory"]:
			far = maxf(far, ((ball.shown_position() - center) * Vector3(1, 0, 1)).length())
		elif gone == INF:
			gone = float(ticks) / hz
			if T.plant_active("--plant-last-in-line"):
				find.erase("aside")
			if T.plant_active("--plant-dark-trophy"):
				show.present(show.find_of("admirals_crest", "boss"))
		find = show.view.card.get("find", find)
		if gone < INF:
			var names: bool = game.hud.launch_card.showing()
			named += int(names)
			hasty += int(not show.view.card.is_empty() and (names or named == 0))
			dark += int(show.active() or not show.view.ceremony.is_empty())
			read += int(show.view.card.get("part", "") == "drill_crown" and not show.view.card.get("ceremony", false) and show.view.card_alpha() > 0.9)
	t.check("a ball thrown out at once is taken on once the blow has been seen at %d Hz" % hz,
		gone >= SEEN - 0.02 and gone < SEEN + 0.5 and far < boss.bound_r() and game.flow.state_name() == "stage", "%.2f s, %.1f m out, %s" % [gone, far, game.flow.state_name()])
	t.check("the trophy never darkens the next stage and shows its name at the edge there at %d Hz" % hz, dark == 0 and hasty == 0 and read > hz * 2,
		"dark for %.2f s, before the place's name for %.2f s, read for %.2f s, %.1f s after the blow" % [float(dark) / hz, float(hasty) / hz, float(read) / hz, float(ticks) / hz])
	var medal := Achievements.toast_text("waking_stilled")
	t.check("the medal is earned and its note is kept for the end of the run at %d Hz" % hz,
		game.ctx.profile.earned("waking_stilled") and medal in game.hud.ach_waiting(), str(game.hud.ach_waiting()))


# The next stage may begin with a fight. The trophy, the lesson and the stamp of the place before wait for its
# end and lose nothing by it. A find of another kind keeps its place behind them.
func _fought(hz: int) -> void:
	var show = game.presentation.ceremony
	show.crest_armed = true
	await _climb()
	if boss.seating() == 0.0:
		boss.set_physics_process(true)
		boss.seat_bolt()
	var center: Vector3 = boss.arena_center()
	var seen := []
	var stamps := [0]
	var lessons := [0]
	var stamped := func(id: String): stamps[0] += int(id == "dig_clear")
	var taught := func(id: String): lessons[0] += int(id == "roll")
	game.presentation.flourish.started.connect(stamped)
	game.events.prompt_shown.connect(taught)
	var find := {}
	var fought := 0
	var leads := 0
	var up := 0
	var shut := 0
	var since := -1
	for tick in hz * 26:
		if tick == hz / 2:
			var way: Vector3 = ((boss.way_out_at() - center) * Vector3(1, 0, 1)).normalized()
			ball.reset_to(center + way * 29.0 + Vector3.UP * 1.2, way * 28.0)
		await physics_frame
		if since < 0:
			find = show.view.card.get("find", find)
			if game.flow.state_name() in ["boss", "victory"]:
				continue
			game.events.fight_phase_changed.emit("planted", 1, 1)
			show.present(show.find_of("load_dividend", "vault"))
			if T.plant_active("--plant-last-in-line"):
				find.erase("aside")
		since += 1
		if since == hz * 6:
			game.events.enemy_killed.emit("planted", Vector3.ZERO, 0)
		var part: String = show.view.card.get("part", "")
		up += int(part == "drill_crown")
		# While a trophy has the whole screen no arch counts its second.
		shut += int(game.ctx.screen_busy.trophy_up())
		fought += int(part != "" and since < hz * 6)
		leads += int(part not in ["", "drill_crown"] and game.hud.first_steps.drive_leads())
		if part != "" and (seen.is_empty() or seen.back() != part):
			seen.append(part)
		if stamps[0] > 0 and lessons[0] > 0 and not seen.is_empty() and since > hz * 14:
			break
	game.presentation.flourish.started.disconnect(stamped)
	game.events.prompt_shown.disconnect(taught)
	t.check("trophy, lesson and stamp are each seen once after a fight that comes first, the trophy before any find",
		fought == 0 and leads == 0 and seen.count("drill_crown") == 1 and seen[0] == "drill_crown" and stamps[0] == 1 and lessons[0] == 1,
		"cards %s, %d ticks in the fight, %d over the lesson, %d stamps, %d lessons" % [seen, fought, leads, stamps[0], lessons[0]])
	t.check("a trophy that comes late goes by itself, and keeps no arch shut, waiting or up", up > hz * 2 and up < hz * 4 and shut == 0 and show.view.card.get("part", "") != "drill_crown",
		"up for %.2f s, arches shut for %.2f s" % [float(up) / hz, float(shut) / hz])


# Whoever rolls at the wall beside the way out again and again is held by the bank and goes with the hall.
# A steering key pressed while the trophy can be read closes nothing.
func _miss(hz: int) -> void:
	var show = game.presentation.ceremony
	show.crest_armed = true
	var read := 0
	var after := ""
	var light := false
	await _climb()
	if boss.seating() == 0.0:
		boss.set_physics_process(true)
		boss.seat_bolt()
	var center: Vector3 = boss.arena_center()
	var opened := INF
	var ticks := 0
	var far := 0.0
	while game.flow.state_name() in ["boss", "victory"] and ticks < hz * 20:
		if opened == INF and boss.way_out_at().is_finite():
			opened = ticks
		if opened < INF and ticks % hz == 0:
			var beside: Vector3 = ((boss.way_out_at() - center) * Vector3(1, 0, 1)).normalized().rotated(Vector3.UP, 0.4)
			ball.reset_to(center + beside * 24.0 + Vector3.UP * 1.0, beside * 26.0)
		await physics_frame
		ticks += 1
		read += int(show.phase() == "reveal")
		if read == roundi(hz * 1.55) and after == "":
			light = show.view.card.get("rolls", false)
			for down in [true, false]:
				var press := InputEventKey.new()
				press.keycode = KEY_W
				press.physical_keycode = KEY_W
				press.pressed = down
				Input.parse_input_event(press)
			for i in 3:
				await physics_frame
				ticks += 1
			after = show.phase()
		if game.flow.state_name() == "victory":
			far = maxf(far, ((ball.shown_position() - center) * Vector3(1, 0, 1)).length())
	t.check("a ball that misses the way out stays in the hall and is taken on all the same at %d Hz" % hz,
		(ticks - opened) / hz < KEPT and ticks > hz * 5 and far < boss.bound_r(), "%.2f s, %.1f m out" % [(ticks - opened) / hz, far])
	t.check("a steering key closes no trophy while the ball rolls, and the hall stays light at %d Hz" % hz, after == "reveal" and light, "phase '%s', light %s" % [after, light])


# Whoever wants to go goes, in the middle of it all.
func _leave(hz: int) -> void:
	game.presentation.ceremony.crest_armed = false
	await _climb()
	if boss.seating() == 0.0:
		boss.set_physics_process(true)
		boss.seat_bolt()
	for i in roundi(hz * (SEEN + 0.2)):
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
