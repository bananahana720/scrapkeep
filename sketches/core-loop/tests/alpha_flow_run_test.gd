# smoke: solo timeout=300s (walks every park, gate, way out and boss at wall pace)
extends SceneTree
# guards: src/ui/screen_busy.gd setup

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const ModuleHarness := preload("res://tests/doubles/module_harness.gd")
const WonRun := preload("res://tests/support/won_run.gd")
const RunStore := preload("res://src/core/run_store.gd")
const T := preload("res://tests/support/t.gd")

# The six parks walked the way a human launches them, unsplit: the title, Space to class
# select, key 1 to the first stage, then for every world in the table and every stage in it
# the stage's Warden down, a gate rolled through, and the park's own way out
# landing on the next stage; each world's last way out lands in that world's arena, whose
# module is the one flow names for the world. Brindle falls through the harness defeat seam
# (boss.gd _defeat), a boss that is beaten on its floors by its body's death, and any other
# module's Warden through its TARGET surface, struck every
# frame by the way its guard leaves open (module_harness.gd hit), with health enough to stand
# through the fight. Victory follows each boss; a win that offers a choice of gates waits for
# one, and the first is rolled through before the win goes on; after the last one the
# summary, run_won, one run_ended, and a run store left as a tombstone that refuses a stale
# write. Everything is read from ctx.stages, so it holds on any stage count.
#
# Evidence limit: a stage's Warden is put down by word of its death, not fought: each park's
# Warden has a fight of its own, with tests of its own. A stub boss's strikes are TARGET calls,
# not ball contacts; the gate is rolled through from a placed approach, not steered to.

const STORE_DIR := "user://alpha_flow_run_test"
const STORE_PATH := STORE_DIR + "/run.json"
# The 180 s cap, counted in physics frames at the project's 90 ticks per second.
const FRAME_CAP := 180 * 90
const STATE_FRAMES := 90 * 20
const FIGHT_FRAMES := 90 * 100
const FIGHT_HP := 100000.0
# From outside a gate's mouth: a ball put down in it passes without taking.
const GATE_APPROACH := 12.0
const GATE_SPEED := 20.0
const GATE_RETRY := 120

var _t := T.new("alpha_flow_run_test")
var _game
var _source := Intent.Scripted.new()
var _began := 0
var _states: Array[String] = []
var _entered: Array[int] = []
var _worlds: Array[int] = []
var _arenas := 0
var _ended := 0
var _won := false
var _deaths := 0


func _initialize() -> void:
	# The flow is pinned with a smash-per-frame fight, not the fight's length: the PHASE_MIN_SECONDS hold
	# (waking.gd, mind.gd; tests/boss_phase_hold_test.gd) is multiplied out so each Warden falls inside the cap.
	ChallengeDials.set_overrides({"waking.phase_min_by_phase": [0.0, 0.0, 0.0, 0.0], "mind.phase_min_by_phase": [0.0, 0.0, 0.0, 0.0]})
	_began = Engine.get_physics_frames()
	_clean_store()
	DirAccess.make_dir_recursive_absolute(STORE_DIR)
	_game = _make_game()
	_game.test_mode = true
	_game.table = "park"
	_game.run_store_path = STORE_PATH
	root.add_child(_game)
	_run()


func _make_game():
	return Game.new()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	# The Mind's win opens the Q16 ending (fly-over, victory lap, credits); victory_lap_test owns it. This walk ends on the summary.
	_game.flow.victory_lap = false
	await _walk()
	var frames: int = Engine.get_physics_frames() - _began
	_t.check("within the cap", frames < FRAME_CAP, "%d physics frames, %.1f s simulated" % [frames, frames / 90.0])
	_game.free()
	_clean_store()
	quit(_t.verdict())


func _walk() -> void:
	var game = _game
	var flow = game.flow
	var stages = game.ctx.stages
	var ev = game.events
	ev.flow_changed.connect(func(s: String): _states.append(s))
	ev.stage_entered.connect(func(s: int, _retry: bool): _entered.append(s))
	ev.world_entered.connect(func(w: int): _worlds.append(w))
	ev.boss_arena_entered.connect(func(): _arenas += 1)
	ev.run_ended.connect(func(won: bool):
		_ended += 1
		_won = won)
	ev.player_died.connect(func(): _deaths += 1)
	game.player.source = _source
	_t.check("bot driven", game.bot_driven and flow.store != null, "bot_driven %s, store on %s" % [game.bot_driven, flow.store != null])
	_t.eq("boots on the title", flow.state_name(), "title")
	game.screen_key(KEY_P)
	_t.eq("P opens class select", flow.state_name(), "class_select")
	game.screen_key(KEY_1)
	_t.eq("key 1 starts the run", flow.state_name(), "stage")
	_t.eq("state order", _states.slice(0, 2), ["class_select", "stage"])
	# A second store on the same file, loaded at the first entrance: after the run ends it
	# holds a generation the tombstone has passed, so its write is a stale one.
	var stale := RunStore.new(STORE_PATH)
	var stale_doc: Dictionary = stale.load()
	var worlds: Array = stages.worlds()
	print("table: %d stages in worlds %s" % [stages.DEFS.size(), worlds])
	for w in worlds:
		for s in range(stages.first_of(w), stages.last_of(w) + 1):
			if not await _clear_stage(s):
				return
		if not await _beat_boss(w):
			return
	await _settle_summary(stale, stale_doc)


func _clear_stage(s: int) -> bool:
	var game = _game
	var flow = game.flow
	if not _t.check("stage %d entered" % s, game.run.stage == s and flow.state_name() == "stage" and _entered.has(s),
			"run.stage %d in %s, entered %s" % [game.run.stage, flow.state_name(), _entered]):
		return false
	var warden = flow.warden
	if not _t.check("stage %d sealed by a spawned Warden" % s, flow.sealed and is_instance_valid(warden),
			"sealed %s, Warden %s" % [flow.sealed, warden]):
		return false
	WonRun.fell(warden)
	await _until(func(): return flow.state_name() not in ["stage", "beacon"])
	var vanished: bool = game.run.anomalies.any(func(seen): return seen["stage"] == s and seen["kind"] == "warden_vanished")
	if not _t.check("stage %d Warden broken, and its fall is counted" % s, flow.state_name() == "gates" and not flow.sealed and not vanished,
			"state %s, vanished %s" % [flow.state_name(), vanished]):
		return false
	var placed := -GATE_RETRY
	var frames := 0
	while flow.state_name() == "gates" and frames < STATE_FRAMES:
		if frames - placed >= GATE_RETRY and game.build.gates.is_open():
			placed = frames
			_approach(game.build.gates.offers[0], game.ctx.terrain)
		frames += 1
		await physics_frame
	_source.hold = {}
	if not _t.check("stage %d gate taken" % s, flow.state_name() == "launch", "state %s after %d frames" % [flow.state_name(), frames]):
		return false
	var last_of_world: bool = game.ctx.stages.is_world_last(s)
	var want := "boss" if last_of_world else "stage"
	await _until(func(): return flow.state_name() == want or flow.state_name() == "dead")
	if last_of_world:
		if not _t.check("stage %d launch lands in the arena" % s, flow.state_name() == "boss", "state %s" % flow.state_name()):
			return false
		# The launch was a ride; cards and lines wait for a ride's end.
		var waited := 0.0
		while waited < game.ctx.screen_busy.RIDE_TAIL + 0.5:
			await process_frame
			waited += root.get_process_delta_time()
		return _t.check("stage %d: a second after the launch the screen is free" % s, not game.ctx.screen_busy.riding(),
			"state %s, still riding" % flow.state_name())
	return _t.check("stage %d launch lands on stage %d" % [s, s + 1], flow.state_name() == "stage" and game.run.stage == s + 1,
		"state %s on stage %d" % [flow.state_name(), game.run.stage])


func _approach(offer: Dictionary, ground) -> void:
	var facing: Vector3 = offer["facing"]
	var start: Vector3 = offer["at"] - facing * GATE_APPROACH
	var at: Vector3 = ground.drop_point(start.x, start.z, 1.05)
	_game.player.reset_to(at, facing * GATE_SPEED)
	_game.player.body().global_position = at
	_game.camera.snap(facing)
	_source.hold = {"move": Vector2(0.0, 1.0)}


# The first of the win's gates, once it has armed, rolled through the way a stage's gate is.
func _take_choice_gate(label: String) -> bool:
	var boss = _game.ctx.boss
	await _until(func():
		var waiting = boss.arena.get_node_or_null("BrindleCobaltGates")
		return waiting != null and waiting.armed(0))
	var gates = boss.arena.get_node_or_null("BrindleCobaltGates")
	if not _t.check("%s: the first of the win's gates arms" % label, gates != null and gates.armed(0),
			"gates %s" % ("open" if gates != null and gates.is_open() else "not open")):
		return false
	var offer: Dictionary = gates.offers[0]
	var placed := -GATE_RETRY
	var frames := 0
	while boss.brindle_cobalt_picked == "" and frames < STATE_FRAMES:
		if frames - placed >= GATE_RETRY:
			placed = frames
			_approach(offer, boss.arena.ground_query())
		frames += 1
		await physics_frame
	_source.hold = {}
	var rel: Vector3 = _game.player.shown_position() - offer["at"]
	return _t.check("%s: rolled through, the first gate gives its part" % label, boss.brindle_cobalt_picked == offer["part_id"],
		"took '%s' of %s after %d frames; ball %.1f m along the gate, %.1f m up" % [boss.brindle_cobalt_picked, offer["part_id"], frames,
		rel.dot(offer["facing"]), rel.y])


func _beat_boss(w: int) -> bool:
	var game = _game
	var flow = game.flow
	var module = flow._module_for(w)
	var path: String = module.get_script().resource_path if module != null else "none"
	if not _t.check("world %d arena" % w, flow.state_name() == "boss" and flow.in_arena and module != null and game.ctx.boss == module,
			"state %s, in_arena %s, ctx.boss is the world's module %s (%s)" % [flow.state_name(), flow.in_arena, game.ctx.boss == module, path]):
		return false
	var hits := 0
	if path == flow.SCENE_BOSS:
		Harness.defeat(game)
		hits = 1
	elif module.get("floors") != null:
		# Its floors are opened by the ball's own work, which waking_bot_fight_test plays; here its body falls.
		var body = ModuleHarness.target(module)
		await _until(func(): return not game.ctx.screen_busy.riding())
		WonRun.fell(body)
		hits = 1
	else:
		game.run.set_max_hp(FIGHT_HP)
		hits = (await ModuleHarness.fight(game, module, FIGHT_FRAMES))["hits"]
		_t.check("world %d boss falls to its own guard's rules" % w, not is_instance_valid(module.warden) or module.warden.is_dead(),
			"stands after %d frames, state %s, %d deaths" % [hits, flow.state_name(), _deaths])
	print("world %d boss %s: %d hit(s) to defeat" % [w, path.get_file(), hits])
	await _until(func(): return flow.state_name() != "boss")
	if not _t.eq("world %d victory" % w, flow.state_name(), "victory"):
		return false
	if flow.choice_open() and not await _take_choice_gate("world %d" % w):
		return false
	var run_last: bool = game.ctx.stages.is_run_last(game.run.stage)
	var want := "summary" if run_last else "stage"
	await _until(func(): return flow.state_name() == want)
	if run_last:
		return _t.eq("world %d victory leads to the summary" % w, flow.state_name(), "summary")
	var next: int = game.ctx.stages.first_of(w + 1)
	return _t.check("world %d victory lands on world %d's first stage %d" % [w, w + 1, next],
		flow.state_name() == "stage" and game.run.stage == next and _worlds.has(w + 1),
		"state %s on stage %d, worlds entered %s" % [flow.state_name(), game.run.stage, _worlds])


func _settle_summary(stale, stale_doc: Dictionary) -> void:
	var game = _game
	var flow = game.flow
	var stages = game.ctx.stages
	for _i in 30:
		await physics_frame
	var count: int = stages.DEFS.size()
	var all: Array[int] = []
	for i in range(1, count + 1):
		all.append(i)
	_t.eq("every stage entered once, in order", _entered, all)
	_t.eq("every world entered", _worlds, stages.worlds())
	_t.eq("one arena per world", _arenas, stages.worlds().size())
	_t.check("run won on the summary", flow.state_name() == "summary" and flow.run_won and _won,
		"state %s, run_won %s, run_ended(won) %s" % [flow.state_name(), flow.run_won, _won])
	_t.eq("run_ended emitted once", _ended, 1)
	_t.eq("no death on the walk", _deaths, 0)
	var tombstone := RunStore.new(STORE_PATH)
	var loaded: Dictionary = tombstone.load()
	var late: String = stale.save(stale_doc)
	_t.check("run store is a tombstone", FileAccess.file_exists(STORE_PATH) and loaded.is_empty() and tombstone.refusal == RunStore.REFUSED_ENDED
			and late == RunStore.REFUSED_ENDED and RunStore.new(STORE_PATH).load().is_empty(),
		"file %s, load empty %s, stale write refused as '%s' (%s)" % [FileAccess.file_exists(STORE_PATH), loaded.is_empty(), late, stale.last_error])


func _until(done: Callable) -> void:
	var frames := 0
	while not done.call() and frames < STATE_FRAMES and Engine.get_physics_frames() - _began < FRAME_CAP:
		frames += 1
		await physics_frame


func _clean_store() -> void:
	var dir := DirAccess.open(STORE_DIR)
	if dir == null:
		return
	for f in dir.get_files():
		dir.remove(f)
	DirAccess.remove_absolute(STORE_DIR)
