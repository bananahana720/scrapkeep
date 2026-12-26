extends SceneTree
# smoke: solo timeout=240s

# Both counters of a trade stall stand on the ground, in all six parks. A stall is drawn by its middle, so the test plays
# runs whose first draw has a cliff, open sky or a steep slope under a counter. --plant-anywhere takes that first draw as it comes.

const Game := preload("res://src/game.gd")
const TradePockets := preload("res://src/world/trade_pockets.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const RunState := preload("res://src/core/run_state.gd")
const T := preload("res://tests/support/t.gd")

const RUNS := 300
const PLAYED := 2
const REACH_M := 0.3

var _t := T.new("trade_counters_stand_test")
var _game


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for stage in range(1, ParkDefs.COUNT + 1):
		await _enter(stage)
		await _park(stage)
	quit(_t.verdict())


func _enter(stage: int) -> void:
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 1800:
		if _game.world.activities.is_built():
			break
		await physics_frame


func _park(stage: int) -> void:
	var terrain = _game.ctx.terrain
	var map = terrain.map()
	var graph = _game.world.activities.shared_graph("res://assets/park/%s/graph.bin" % map.park["map"])
	var pool := TradePockets.candidates(graph, map)
	var stands := TradePockets.counters_stand.bind(terrain.height)
	var run := RunState.new()
	run.stage = stage
	var bad: Array[int] = []
	var offered := 0
	var stood := 0
	for number in RUNS:
		run.run_seed = number
		var first := _site(graph, map, run, pool, Callable())
		if first.is_empty():
			continue
		offered += 1
		if not stands.call(first["at"]):
			bad.append(number)
		var site := _site(graph, map, run, pool, stands)
		if not site.is_empty() and stands.call(site["at"]):
			stood += 1
	_t.check("park %d has runs whose first draw leaves a counter without ground" % stage, bad.size() > 0, "%d of %d" % [bad.size(), offered])
	_t.eq("park %d: every run that offers a stall has a place for it" % stage, stood, offered)
	for number in bad.slice(0, PLAYED):
		_game.run.run_seed = number
		_game.run.trade_memory = TradePockets.memory()
		if T.plant_active("--plant-anywhere"):
			_game.run.trade_memory["offers"][str(stage)] = _site(graph, map, _game.run, pool, Callable())
		await _enter(stage)
		var stalls: Array = _game.world.activities.sites.filter(func(site): return not site.trade.is_empty())
		if not _t.eq("park %d, run %d has its stall" % [stage, number], stalls.size(), 1):
			continue
		for device: Node3D in stalls[0].trade_devices:
			var at := device.global_position
			var over: float = at.y - terrain.height(at.x, at.z)
			_t.check("park %d, run %d: %s stands on the ground" % [stage, number, device.name], absf(over) <= REACH_M, "%.1f m over it" % over)
			var tilt := TradePockets.tilt(Vector2(at.x, at.z), terrain.height)
			_t.check("park %d, run %d: %s has ground at all four corners" % [stage, number, device.name], tilt <= TradePockets.CORNER_M, "%.1f m off" % tilt)


func _site(graph, map, run, pool: PackedInt32Array, stands: Callable) -> Dictionary:
	run.trade_memory = TradePockets.memory()
	return TradePockets.stage_site(graph, map, run, _game.ctx.rng.seed, pool, stands)
