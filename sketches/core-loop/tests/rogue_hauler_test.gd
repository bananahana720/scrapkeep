extends SceneTree

const Game := preload("res://src/game.gd")
const Rival := preload("res://src/combat/rival.gd")
const Hauler := preload("res://src/combat/rogue_hauler.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")

# The haul skip's first meeting (combat/rogue_hauler.gd on combat/rival.gd), stepped by hand at
# 60, 90 and 120 Hz: full it is slower than the ball and empty faster, a good ram makes it spill,
# it goes back for what it lost along a marked lane that never begins under the ball, lies open
# while it loads, pushes the ball once and to the side, gives a ball that stands no peace and
# whoever moves a way out, and what lies there hops aside when it is rolled through.
# `-- 60`, `-- 90` or `-- 120` runs one rate.

const Tuning := preload("res://src/movement/tuning.gd")
const WindupRows := preload("res://src/presentation/windup_rows.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")

const LEAST_WARNING := 0.9
# Open, even floor down the canal: nothing stands on it for 60 m.
const CANAL := Vector3(128.0, 0.0, 34.0)

var failures := 0
var game
var at := Vector3.ZERO


func _initialize() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


func _run() -> void:
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(1)
	await physics_frame
	at = game.ctx.terrain.drop_point(0.0, 0.0, 3.0)
	var usual := Engine.physics_ticks_per_second
	var asked := OS.get_cmdline_user_args()
	for hz in [60, 90, 120]:
		if not asked.is_empty() and str(hz) not in asked:
			continue
		Engine.physics_ticks_per_second = hz
		for _i in 600:
			await physics_frame
			if is_equal_approx(root.get_physics_process_delta_time(), 1.0 / hz):
				break
		_check(is_equal_approx(root.get_physics_process_delta_time(), 1.0 / hz), "%d Hz: bodies move at the rate the test steps" % hz)
		_paces(hz)
		_bolts(hz)
		_caught_on_the_way(hz)
		_spills(hz)
		_goes_back(hz)
		_waits_for_what_rolls(hz)
		_never_starts_under(hz)
		_pushes_aside(hz)
		_tips(hz)
		_tips_nothing_after_it(hz)
		_no_peace_for_a_standing_ball(hz)
		_lets_out_who_moves(hz)
		_things_hop(hz)
		_leaves(hz)
	_is_heard()
	Engine.physics_ticks_per_second = usual
	print("rogue_hauler_test: %s" % ("PASS" if failures == 0 else "FAIL"))
	game.free()
	quit(0 if failures == 0 else 1)


func _hauler(place := {}) -> Node3D:
	var rogue = game.ctx.spawner.spawn_enemy("rogue_skip", at)
	rogue.set_physics_process(false)
	rogue.live = func(): return true
	rogue.meet(1)
	rogue.take_place(place)
	rogue.started = true
	return rogue


func _ball_to(spot: Vector3, velocity := Vector3.ZERO) -> void:
	game.player.reset_to(game.ctx.terrain.drop_point(spot.x, spot.z, 1.05), velocity)


func _ram(rogue: Node3D, speed: float) -> void:
	_ball_to(rogue.global_position + Vector3(0.0, 0.0, 5.0), Vector3(0.0, 0.0, -speed))
	rogue.judge_afresh()
	game.ctx.spawner.strike(rogue, "ram", speed)


func _forget(rogue: Node3D) -> void:
	for thing in rogue.things():
		thing.free()
	rogue.free()


func _step(rogue: Node3D, hz: int) -> void:
	rogue.step_sim(1.0 / hz)
	for thing in rogue.things():
		thing.step_sim(1.0 / hz)


func _paces(hz: int) -> void:
	var rogue := _hauler()
	var full: float = rogue.pace(20.0)
	while rogue.carries() > 0:
		rogue.spill(Vector3.UP)
	var empty: float = rogue.pace(20.0)
	_check(full < 19.0 and empty > 20.0, "%d Hz: for a ball at 20 m/s it goes %.1f laden and %.1f empty" % [hz, full, empty])
	_forget(rogue)


# Its place has a floor: it runs ahead to it when the ball comes, and is found loading there.
func _bolts(hz: int) -> void:
	var rogue := _hauler({"runs_to": [at.x, at.z + 30.0], "starts_past_z": at.z + 500.0})
	rogue.started = false
	var had: int = rogue.carries()
	_ball_to(at + Vector3(0.0, 0.0, -90.0), Vector3(0.0, 0.0, 10.0))
	for _i in hz:
		_step(rogue, hz)
	_check(rogue.global_position.distance_to(at) < 6.0, "%d Hz: with the ball 90 m off it stands and shows its pile" % hz)
	_ball_to(at + Vector3(0.0, 0.0, -60.0), Vector3(0.0, 0.0, 10.0))
	for _i in hz * 6:
		_step(rogue, hz)
	var gap := Vector2(rogue.global_position.x - at.x, rogue.global_position.z - at.z - 30.0).length()
	_check(gap < 6.0 and rogue.carries() == had - 1, "%d Hz: with the ball 60 m off it runs to its floor, %.0f m from the middle, and loses one thing" % [hz, gap])
	rogue.started = true
	_step(rogue, hz)
	_check(rogue.act == Hauler.Act.LOAD and rogue.is_weak(), "%d Hz: when the fight begins it lies open and loads" % hz)
	_forget(rogue)


# Rammed before it got to its floor: that starts the fight, and it goes on to the floor instead of standing there.
func _caught_on_the_way(hz: int) -> void:
	var rogue := _hauler({"runs_to": [at.x, at.z + 60.0], "starts_past_z": at.z + 30.0})
	rogue.started = false
	_ram(rogue, 22.0)
	_check(rogue.started, "%d Hz: a good ram before its floor starts the fight" % hz)
	_ball_to(at + Vector3(0.0, 0.0, -14.0), Vector3(0.0, 0.0, 10.0))
	var seconds := 0.0
	while rogue.global_position.z < at.z + 28.0 and seconds < 12.0:
		_step(rogue, hz)
		seconds += 1.0 / hz
	_check(seconds < 9.0, "%d Hz: and it makes for its floor, %.0f m of the 30 on after %.1f s" % [hz, rogue.global_position.z - at.z, seconds])
	_forget(rogue)


# What it lost still rolls: it waits until that lies before it marks its lane.
func _waits_for_what_rolls(hz: int) -> void:
	var rogue := _hauler()
	rogue.begin_act(Hauler.Act.RUN)
	var thing: Node3D = rogue.spill(Vector3(0.0, 6.0, 16.0))
	var rolls := true
	var seconds := 0.0
	while rogue.act != Hauler.Act.SEES and seconds < 8.0:
		_ball_to(rogue.global_position + Vector3(22.0, 0.0, 0.0), Vector3(0.0, 0.0, -6.0))
		rolls = not thing.lies()
		_step(rogue, hz)
		seconds += 1.0 / hz
	_check(rogue.act == Hauler.Act.SEES and not rolls, "%d Hz: after %.1f s its lane goes to where a thing lies, not to where it still rolls" % [hz, seconds])
	var began: Vector3 = rogue.global_position
	for _i in hz:
		_step(rogue, hz)
	_check(rogue.act == Hauler.Act.SEES and rogue.global_position.distance_to(began) < 0.6, "%d Hz: and it stands where that lane begins, %.1f m off" % [hz, rogue.global_position.distance_to(began)])
	_forget(rogue)


func _spills(hz: int) -> void:
	var rogue := _hauler()
	rogue.begin_act(Hauler.Act.RUN)
	var had: int = rogue.carries()
	_ram(rogue, 10.0)
	_check(rogue.carries() == had, "%d Hz: a soft ram spills nothing" % hz)
	_ram(rogue, 22.0)
	_check(rogue.carries() == had - 1 and rogue.lying() == 1, "%d Hz: a good ram spills one thing, and it lies there" % hz)
	rogue.begin_act(Hauler.Act.LOAD)
	_ram(rogue, 22.0)
	_check(rogue.carries() == had - 3, "%d Hz: while it loads a good ram spills two" % hz)
	_forget(rogue)


func _goes_back(hz: int) -> void:
	var rogue := _hauler()
	rogue.begin_act(Hauler.Act.RUN)
	rogue.spill(Vector3(0.0, 4.0, 12.0))
	var had: int = rogue.carries()
	var warned := 0.0
	var open := 0.0
	var seconds := 0.0
	while rogue.fetched == 0 and seconds < 20.0:
		_ball_to(rogue.global_position + Vector3(22.0, 0.0, 0.0), Vector3(0.0, 0.0, -6.0))
		_step(rogue, hz)
		seconds += 1.0 / hz
		warned += 1.0 / hz if rogue.act == Hauler.Act.SEES else 0.0
		open += 1.0 / hz if rogue.is_weak() else 0.0
	_check(rogue.fetched == 1 and rogue.carries() == had + 1, "%d Hz: it fetches what it lost after %.1f s" % [hz, seconds])
	_check(warned >= LEAST_WARNING, "%d Hz: its lane is shown for %.2f s first" % [hz, warned])
	_check(open >= Rival.RUN_UP_S - 0.05, "%d Hz: and it lies open for %.2f s, one run-up" % [hz, open])
	_forget(rogue)


func _never_starts_under(hz: int) -> void:
	var rogue := _hauler()
	rogue.begin_act(Hauler.Act.RUN)
	rogue.spill(Vector3(0.0, 4.0, 12.0))
	var began := false
	for _i in hz * 3:
		_ball_to(rogue.global_position + Vector3(6.0, 0.0, 0.0), Vector3(0.0, 0.0, -8.0))
		_step(rogue, hz)
		began = began or rogue.act == Hauler.Act.SEES
	_check(not began, "%d Hz: with the ball 6 m off its lane does not begin" % hz)
	_forget(rogue)


# A ball in the lane, whether it rolls down it at the machine, stands there or rolls on before it.
func _pushes_aside(hz: int) -> void:
	for speed in [-5.0, 0.0, 2.0]:
		_pushes_one_aside(hz, speed)


func _pushes_one_aside(hz: int, speed: float) -> void:
	var rogue := _hauler()
	rogue.begin_act(Hauler.Act.RUN)
	rogue.spill(Vector3(0.0, 4.0, 14.0))
	for _i in hz * 2:
		rogue.things()[0].step_sim(1.0 / hz)
	var pushes := []
	rogue.hit_player.connect(func(_amount: float, shove: Vector3): pushes.append(shove))
	_ball_to(rogue.global_position + Vector3(30.0, 0.0, 0.0))
	rogue.look_for(rogue.things()[0])
	rogue.begin_act(Hauler.Act.SEES)
	var lane: Vector3 = rogue.telegraph().dir
	var rolls := lane * speed
	var seconds := 0.0
	while rogue.act in [Hauler.Act.SEES, Hauler.Act.RUSH] and seconds < 8.0:
		_ball_to(rogue.global_position + lane * 3.5, rolls)
		_step(rogue, hz)
		seconds += 1.0 / hz
	var after: Vector3 = rolls + DamageRule.shove(rolls, pushes[0] if pushes.size() > 0 else -rolls)
	_check(pushes.size() == 1 and absf(Vector3(pushes[0].x, 0.0, pushes[0].z).normalized().dot(lane)) < 0.05,
		"%d Hz: its rush pushes a ball that goes %.0f m/s along the lane %d time, and to the side" % [hz, speed, pushes.size()])
	_check(Vector2(after.x, after.z).length() >= absf(speed) - 0.01 and absf(after.dot(lane) - speed) < 0.3, "%d Hz: a ball at %.0f m/s rolls on at %.1f, no faster and no slower along the lane" % [hz, absf(speed), Vector2(after.x, after.z).length()])
	_forget(rogue)


func _tips(hz: int) -> void:
	var rogue := _hauler()
	rogue.begin_act(Hauler.Act.RUN)
	var had: int = rogue.carries()
	var warned := 0.0
	var seconds := 0.0
	while rogue.lying() == 0 or rogue.act in [Hauler.Act.TIP, Hauler.Act.FALL]:
		_ball_to(rogue.global_position + Vector3(0.0, 0.0, 18.0), Vector3(0.0, 0.0, -16.0))
		_step(rogue, hz)
		seconds += 1.0 / hz
		warned += 1.0 / hz if rogue.act in [Hauler.Act.TIP, Hauler.Act.FALL] else 0.0
		if seconds > 15.0:
			break
	_check(rogue.carries() == had - 1 and rogue.lying() == 1 and warned >= 1.2, "%d Hz: chased, it tips one thing off after %.1f s with %.2f s of warning" % [hz, seconds, warned])
	_forget(rogue)


# The ball is past it and drives away: it tips nothing after it, and what it was tipping just slides off.
func _tips_nothing_after_it(hz: int) -> void:
	var rogue := _hauler()
	rogue.begin_act(Hauler.Act.RUN)
	var hits := []
	rogue.hit_player.connect(func(_amount: float, _shove: Vector3): hits.append(true))
	var began := false
	for _i in hz * 6:
		_ball_to(rogue.global_position + Vector3(0.0, 0.0, 24.0), Vector3(0.0, 0.0, 26.0))
		_step(rogue, hz)
		began = began or rogue.act == Hauler.Act.TIP
	_check(not began, "%d Hz: it tips nothing after a ball that drives away" % hz)
	_ball_to(rogue.global_position + Vector3(0.0, 0.0, 12.0))
	_step(rogue, hz)
	rogue.begin_act(Hauler.Act.TIP)
	_step(rogue, hz)
	_ball_to(rogue.global_position + Vector3(0.0, 0.0, 24.0), Vector3(0.0, 0.0, 26.0))
	_step(rogue, hz)
	_check(rogue.act == Hauler.Act.RUN and rogue.telegraph() == null and hits.is_empty() and rogue.lying() == 1,
		"%d Hz: and what it was tipping slides off where it is" % hz)
	_forget(rogue)


# A ball that stands still, for 45 s: hit again and again, each time with a mark it stood in, and never
# a second piece let go while the first is still to be had. Between the blows it lies open.
func _no_peace_for_a_standing_ball(hz: int) -> void:
	for laden in [true, false]:
		var rogue := _hauler()
		rogue.begin_act(Hauler.Act.RUN)
		while not laden and rogue.carries() > 0:
			rogue.spill(Vector3.UP).free()
		var here: Vector3 = CANAL
		_ball_to(here)
		rogue.global_position = game.ctx.terrain.drop_point(here.x, here.z + 24.0, rogue.half_height + 0.1)
		game.camera.snap(Vector3(0.0, 0.0, 1.0))
		var blows := []
		rogue.hit_player.connect(func(_amount: float, _shove: Vector3): blows.append(true))
		var counted := 0
		var last := 0.0
		var longest := 0.0
		var shown := 0.0
		var least := INF
		var opened := 0.0
		var greedy := 0
		var acts := {}
		var told := ""
		var had: int = rogue.lying()
		for i in hz * 45:
			var seconds := float(i) / hz
			var out_before: bool = rogue.has_one_out()
			_ball_to(here)
			var was: int = rogue.act
			_step(rogue, hz)
			if rogue.act != was:
				told += " %.1f %s" % [seconds, String(Hauler.Act.keys()[rogue.act]).to_lower()]
			if rogue.act == Hauler.Act.SHOW and i % (2 * hz) == 0:
				var to: Vector3 = here - rogue.global_position
				told += " (%.0f m off, %.1f up, way %s)" % [Vector2(to.x, to.z).length(), -to.y, rogue.ball_can_come(game.player.ball_position(), rogue.global_position)]
			var mark = rogue.telegraph()
			if rogue.lying() > had and out_before:
				greedy += 1
			had = rogue.lying()
			opened += 1.0 / hz if rogue.is_weak() else 0.0
			if blows.size() > counted:
				counted = blows.size()
				longest = maxf(longest, seconds - last)
				last = seconds
				least = minf(least, shown)
				acts[rogue.attack] = true
			shown = shown + 1.0 / hz if mark != null and mark.contains(game.player.ball_position()) else 0.0
		longest = maxf(longest, 45.0 - last)
		print("     %d Hz:%s" % [hz, told])
		var name := "laden" if laden else "empty"
		_check(longest <= 8.0, "%d Hz: %s, it hits a ball that stands %d times in 45 s, never more than %.1f s apart (%s)" % [hz, name, counted, longest, acts.keys()])
		_check(least >= 1.2, "%d Hz: %s, each time the ball stood in the mark for %.2f s at least" % [hz, name, least])
		_check(opened >= 9.0, "%d Hz: %s, and it lay open for %.0f s of that" % [hz, name, opened])
		_check(greedy == 0, "%d Hz: %s, it let go of %d more while one was still to be had" % [hz, name, greedy])
		if laden:
			_check(acts.size() == 2 and rogue.fetched > 0, "%d Hz: it tips on it, comes through it, and gets %d of its things back" % [hz, rogue.fetched])
		_forget(rogue)


# The way out: the ball stands until it has seen the mark for half a second, then rolls off as it does from rest.
func _lets_out_who_moves(hz: int) -> void:
	for act in [Hauler.Act.TIP, Hauler.Act.SEES]:
		var rogue := _hauler()
		rogue.begin_act(Hauler.Act.RUN)
		_ball_to(CANAL)
		rogue.global_position = game.ctx.terrain.drop_point(CANAL.x, CANAL.z + 16.0, rogue.half_height + 0.1)
		game.camera.snap(Vector3(0.0, 0.0, 1.0))
		if act == Hauler.Act.SEES:
			while rogue.carries() > 0:
				rogue.spill(Vector3.UP).free()
		var hits := []
		rogue.hit_player.connect(func(_amount: float, _shove: Vector3): hits.append(true))
		var seconds := 0.0
		while rogue.act != act and seconds < 8.0:
			_ball_to(CANAL)
			_step(rogue, hz)
			seconds += 1.0 / hz
		var began: bool = rogue.act == act
		var gone := 0.0
		var seen := 0.0
		var side: Vector3 = Vector3.RIGHT
		if began and act == Hauler.Act.SEES:
			side = rogue.telegraph().dir.cross(Vector3.UP).normalized()
		while rogue.act in [Hauler.Act.TIP, Hauler.Act.FALL, Hauler.Act.SEES, Hauler.Act.RUSH] and seen < 8.0:
			seen += 1.0 / hz
			var speed := minf(maxf(0.0, seen - 0.5) * Tuning.STICK_ACCEL * 0.5, 10.0)
			gone += speed / hz
			_ball_to(CANAL + side * gone, side * speed)
			_step(rogue, hz)
		_check(began and hits.is_empty(), "%d Hz: who rolls off half a second after the mark is out of its %s" % [hz, "ring" if act == Hauler.Act.TIP else "lane"])
		_forget(rogue)


# Each of its blows has a sound of its own, heard from where it is.
func _is_heard() -> void:
	var rogue := _hauler()
	var haul := WindupRows.row("rogue_skip", rogue, "E36")
	var tip := WindupRows.row("rogue_skip", rogue, "E37")
	_check(haul.sound != tip.sound and SfxBank.has_recipe(haul.sound) and SfxBank.has_recipe(tip.sound), "its rush sounds like %s, its tipping like %s" % [haul.sound, tip.sound])
	_check(haul.heard_from_body and tip.heard_from_body, "and both come from where it is")
	_forget(rogue)


func _things_hop(hz: int) -> void:
	var rogue := _hauler()
	rogue.begin_act(Hauler.Act.RUN)
	rogue.spill(Vector3(0.0, 4.0, 8.0))
	var thing: Node3D = rogue.things()[0]
	for _i in hz * 4:
		thing.step_sim(1.0 / hz)
	var lay := thing.global_position
	var clanks := []
	rogue.clanked.connect(func(spot: Vector3): clanks.append(spot))
	_ball_to(lay + Vector3(0.3, 0.0, 0.0), Vector3(0.0, 0.0, -12.0))
	_step(rogue, hz)
	_ball_to(lay + Vector3(0.0, 0.0, -40.0), Vector3(0.0, 0.0, -12.0))
	for _i in hz:
		thing.step_sim(1.0 / hz)
	_check(clanks.size() == 1 and thing.global_position.distance_to(lay) > 0.8, "%d Hz: rolled through, a thing clanks %d time and hops %.1f m aside" % [hz, clanks.size(), thing.global_position.distance_to(lay)])
	_forget(rogue)


func _leaves(hz: int) -> void:
	var rogue := _hauler()
	rogue.begin_act(Hauler.Act.RUN)
	var rams := 0
	while not rogue.leaving and rams < 30:
		_ram(rogue, 22.0)
		rams += 1
	_check(rogue.leaving and rogue.hp >= rogue.max_hp * Rival.LEAVE_AT - 0.01, "%d Hz: at half health it leaves after %d good rams, never beaten" % [hz, rams])
	_forget(rogue)
