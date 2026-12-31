# smoke: fixed-fps=15
extends SceneTree
# guards: src/boss/mind_below.gd _bare

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const MindGuard := preload("res://src/boss/mind_guard.gd")
const Roster := preload("res://src/combat/roster.gd")
const T := preload("res://tests/support/t.gd")

# The Mind's rules on the default table, world three, for a player who mostly rams. It is hit on every frame: only an
# open guard counts, at most once to a turn of the clock, and in the glove phase only by the way the gloves leave clear.
# The room changes with each phase. A mark lands no sooner than it said. The last phase has no count and opens from
# behind. Victory reaches the summary with one run_ended(true).
#
# Evidence limit: hits are TARGET calls, not ball contacts, and the ball is put where a phase needs it.
# mind_rounds_test drives the real ball.

const BESIDE_R := 12.0
const FIGHT_CAP := 90 * 150
const STATE_FRAMES := 90 * 18
const TICKS := 90.0
const CLOSED := 90 * 6

var _t
var _game
var _telegraphs: Array = []


func _initialize() -> void:
	_t = T.new("mind_fight_test")
	if _t.refused:
		return
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await _walk()
	_game.free()
	quit(_t.verdict())


func _hit(mod, kind: String) -> void:
	var body = Harness.target(mod)
	var result: Dictionary = body.judge_hit(kind, 9999.0, kind != "ram", 3)
	body.on_struck(kind, String(result.get("part", "")), result)
	if bool(result.get("shatter", false)):
		body.take_damage(float(result.get("dealt", 0.0)))


func _room(mod) -> Dictionary:
	return {"kickers": mod.room.kickers_up(), "weight": mod.weight_ready() != null, "counting": mod.beat.running}


func _walk() -> void:
	var game = _game
	var flow = game.flow
	# victory_lap_test owns the ending; this test stops on the summary.
	flow.victory_lap = false
	var seen = Harness.counter(game)
	game.ctx.events.boss_attack_telegraphed.connect(func(id: String, warn: float):
		_telegraphs.append({"id": id, "warn": warn, "frame": Engine.get_physics_frames()}))
	Harness.boot(game)
	var fleet = game.ctx.spawner.fleet
	fleet.habits.add("ram", 5.0)
	var memory_before: int = fleet.mind_memory.size()
	Harness.enter_world(game, 3)
	game.run.set_max_hp(100000.0)
	var mod = Harness.module(game, 3)
	var path: String = mod.get_script().resource_path if mod != null else "none"
	if not _t.check("world 3 module is mind.gd and ctx.boss", path.ends_with("mind.gd") and game.ctx.boss == mod,
			"module %s, ctx.boss is it %s" % [path, game.ctx.boss == mod]):
		return
	var shape: Dictionary = Harness.conforms(mod)
	_t.eq("module conforms to MODULE", shape["module"], [])
	_t.eq("target conforms to TARGET", shape["target"], [])
	var warden = Harness.target(mod)
	_t.check("the machine is a MIND Warden with the fleet", warden.family == Roster.MIND and warden.fleet == fleet,
		"family %s, fleet %s" % [warden.family, warden.fleet == fleet])

	var defeated_before: int = seen.defeated
	var lower := mod.find_child("EscapeWheel0", true, false) as Node3D
	var upper := mod.find_child("EscapeWheel1", true, false) as Node3D
	var lower_first := false
	var upper_followed := false
	var rooms := {}
	var covers := []
	var blows := []
	var shut_blows := 0
	var covered_blows := 0
	var covered_tries := 0
	var front_blows := 0
	var closed := 0
	var held_slap := false
	var slaps := {2: [], 3: [], 4: []}
	var frames := 0
	var unsigned := {}
	while Harness._alive(Harness.target(mod)) and frames < FIGHT_CAP:
		var phase: int = mod.phase
		if mod.clock > 3.0:
			rooms[phase] = _room(mod)
		if phase == 4:
			# In front of the last glove first, then behind it.
			var out: Vector3 = mod.gloves.facing * (6.0 if closed < CLOSED else -6.0)
			closed += 1
			var hub: Vector3 = mod.warden.global_position
			game.player.reset_to(mod.drop_point(hub.x + out.x, hub.z + out.z, game.tuning.RADIUS))
		elif phase > 1:
			# Beside the hand: after one that hits, the glove holds back.
			for attack in mod.attacks:
				if attack["family"] == "lane":
					var hand = attack["hazards"].front()
					var at: Vector3 = hand.centre + hand.side() * BESIDE_R
					game.player.reset_to(mod.drop_point(at.x, at.z, game.tuning.RADIUS))
		elif mod.landings.is_empty():
			for attack in mod.attacks:
				var lane = attack["hazards"].front()
				var at: Vector3 = lane.centre + lane.heading * lane.length * 0.5
				game.player.reset_to(mod.drop_point(at.x, at.z, game.tuning.RADIUS))
				break
		if phase == 2 and slaps[2].is_empty():
			# The clock helps a player who finds no way in: it holds the guard open, and the slap still lands.
			mod.guard.idle_cycles = MindGuard.STUCK_CYCLES
		elif not mod.guard_open():
			var before: int = mod.guard.blows
			_hit(mod, "ram")
			_hit(mod, "slam")
			if mod.guard.blows != before:
				shut_blows += 1
				front_blows += 1 if phase == 4 else 0
		else:
			var cover: String = mod.guard.cover
			var clear := "ram" if cover == MindGuard.TOP else "slam"
			var before: int = mod.guard.blows
			if cover != "":
				var wrong := "slam" if clear == "ram" else "ram"
				if MindGuard.way_of(wrong, _game.ctx.player.ball_position().y - mod.room.global_position.y) == cover:
					covered_tries += 1
					_hit(mod, wrong)
				if mod.guard.blows != before:
					covered_blows += 1
				if covers.is_empty() or covers.back() != cover:
					covers.append(cover)
			var chunks: int = mod.warden.chunks_left()
			_hit(mod, clear)
			if not is_instance_valid(mod.warden) or mod.guard.blows != before or mod.warden.chunks_left() != chunks:
				blows.append({"phase": phase, "cycle": mod._cycle})
		if mod.phase >= 2 and is_instance_valid(lower) and is_instance_valid(upper):
			lower_first = lower_first or (lower.position.y < 1.0 and upper.position.y < 4.0)
			upper_followed = upper_followed or (lower_first and upper.position.y > 5.0)
		for attack in mod.attacks:
			var mark = attack["hazards"].front()
			if not Roster.is_warden_or_boss(mark.struck_by):
				unsigned[attack["family"]] = mark.struck_by
			if attack["family"] == "plate" and mark.is_live():
				held_slap = held_slap or mod.beat.held()
				slaps[mod.phase].append(_glove_on(mod.gloves, mark))
		frames += 1
		await physics_frame
	var defeated: bool = seen.defeated > defeated_before and not Harness._alive(Harness.target(mod))
	_t.check("every mark of the fight says that a boss strikes it", mod.attack_count > 0 and unsigned.is_empty(), str(unsigned))
	print("mind fight: %d frame(s), %d attack(s), %d landing(s), phase %d, blows %s" % [frames, mod.attack_count,
		mod.landings.size(), mod.phase, blows])
	_t.check("defeated within the cap", defeated, "%d of %d frames" % [frames, FIGHT_CAP])
	for phase in slaps:
		_t.check("phase %d: a glove is down on every mark it strikes" % phase, not slaps[phase].is_empty() and not false in slaps[phase], "%d frame(s)" % slaps[phase].size())
	_t.check("a clock that is held open does not hold up the slap", held_slap)
	_t.eq("a shut guard takes no blow", shut_blows, 0)
	_t.eq("the last glove takes no blow from the front", front_blows, 0)
	_t.eq("a blow by the covered way does not count", covered_blows, 0)
	_t.check("and it was tried", covered_tries > 0, "%d tries" % covered_tries)
	_t.check("the gloves cover the ram a rammer uses first, then the other way", covers.slice(0, 2) == [MindGuard.SIDES, MindGuard.TOP], "%s" % [covers])
	for phase in [1, 2, 3]:
		var cycles: Array = blows.filter(func(b): return b["phase"] == phase).map(func(b): return b["cycle"])
		var once := {}
		for cycle in cycles:
			once[cycle] = true
		_t.check("phase %d takes at most one blow to a turn of the clock" % phase, cycles.size() == once.size() and cycles.size() >= 2, "%s" % [cycles])
	_t.eq("the last phase takes two blows", blows.filter(func(b): return b["phase"] == 4).size(), 2)
	_t.eq("only the glove phase raises the ramps", rooms.keys().map(func(p): return rooms[p]["kickers"]), [false, true, false, false])
	_t.eq("only the weight phase lets a weight down", rooms.keys().map(func(p): return rooms[p]["weight"]), [false, false, true, false])
	_t.eq("the count stops in the last phase", rooms.keys().map(func(p): return rooms[p]["counting"]), [true, true, true, false])
	_t.check("the lower wheel kicks first and the upper wheel lifts after the break", upper_followed)
	_landings(mod.landings)
	_t.check("the Mind remembered the habit", fleet.mind_memory.size() > memory_before,
		"mind_memory %d -> %d" % [memory_before, fleet.mind_memory.size()])

	_t.eq("boss_defeated once", seen.defeated - defeated_before, 1)
	await _until(func(): return flow.state_name() == "summary")
	for _i in 30:
		await physics_frame
	_t.check("victory leads to the summary", flow.state_name() == "summary" and flow.run_won,
		"state %s, run_won %s" % [flow.state_name(), flow.run_won])
	_t.eq("run_ended(true) once", seen.won, [true])
	_t.check("leaving the arena freed the marks", mod.attacks.is_empty(), "%d attack(s) held" % mod.attacks.size())


func _glove_on(gloves: Node3D, mark) -> bool:
	for glove in gloves.get_children():
		var up: float = glove.global_position.y - gloves.ground.call(glove.global_position.x, glove.global_position.z)
		var along: float = mark.lane_along(glove.global_position)
		if glove.visible and up < 2.0 and along > 4.0 and along < mark.length and absf(mark.lane_lateral(glove.global_position)) < 0.5:
			return true
	return false


func _landings(landings: Array) -> void:
	_t.check("at least one attack landed", landings.size() >= 1, "%d landing(s)" % landings.size())
	var late: Array = []
	for landing in landings:
		var told = null
		for tel in _telegraphs:
			if tel["id"] == landing["id"] and int(tel["frame"]) <= int(landing["frame"]):
				told = tel
		if told == null or int(landing["frame"]) - int(told["frame"]) < float(told["warn"]) * TICKS * 0.9:
			late.append(landing)
	_t.check("every landing was telegraphed at least 90% of its warn earlier", late.is_empty(),
		"%d of %d landing(s) untold or early: %s" % [late.size(), landings.size(), late])


func _until(done: Callable) -> void:
	var frames := 0
	while not done.call() and frames < STATE_FRAMES:
		frames += 1
		await physics_frame
