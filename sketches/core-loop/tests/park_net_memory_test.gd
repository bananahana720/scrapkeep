# smoke: solo timeout=900s
extends SceneTree

# The net's memory at the moment a Warden's fight opens, in all six parks. A bot rides in from the stage's start by the
# road with ordinary inputs. When the fight opens the park has kept places, and the nearest with room is close by, so a
# ball lost in the fight is never sent back to the start.
# `-- --stage=4` asks one park. Evidence limit: one seed and one pilot, who goes straight for the Warden.
# PLANT --plant-forget -> [the net remembers ground], the park is entered anew as the fight opens

const BotDriver := preload("res://tools/bot_driver.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")
const Game := preload("res://src/game.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")
const WholePark := preload("res://tests/support/whole_park.gd")

const SEED := 1
const STAGES := 6
const RIDE_S := 240.0
const NEAR_M := 50.0

var _t := T.new("park_net_memory_test")
var _stage := 0
var _game
var _driver
var _seconds := 0.0
var _opened := false
var _done := false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):
			_stage = int(arg.trim_prefix("--stage="))
		if arg.begins_with("--rate="):
			Engine.physics_ticks_per_second = int(arg.trim_prefix("--rate="))
	if _stage == 0:
		_all()
		return
	SimClock.ticks = true
	seed(SEED)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)


func _all() -> void:
	_done = true
	var jobs := range(1, STAGES + 1).map(func(stage: int) -> Dictionary:
		return {"script": "res://tests/park_net_memory_test.gd", "args": ["--stage=%d" % stage] + Array(OS.get_cmdline_user_args())})
	var stage := 0
	for result: Dictionary in ChildRuns.run(jobs, 600.0):
		stage += 1
		for line in String(result["log"]).split("\n"):
			if "[memory]" in line or "-> FAIL" in line or "SCRIPT ERROR" in line:
				print(line)
		_t.check("stage %d: the net remembers ground close by when the fight opens" % stage, result["code"] == 0 and not result["timed_out"])
	quit(_t.verdict())


func _physics_process(delta: float) -> bool:
	if _done or _game == null or _game.flow == null:
		return false
	if _driver == null:
		_driver = BotDriver.new(_game, "skipper", SEED)
		_driver.start()
		_game.flow.enter_stage(_stage, Vector3.ZERO, false)
		_game.events.warden_engaged.connect(func(_at_stage: int) -> void: _opened = true)
		return false
	_seconds += delta
	var over: bool = _driver.tick(delta)
	if _game.run != null and _game.run.hp > 0.0:
		_game.run.hp = _game.run.max_hp
	if _opened or over or _seconds >= RIDE_S:
		_finish()
	return false


func _finish() -> void:
	_done = true
	var terrain = _game.ctx.terrain
	if T.plant_active("--plant-forget"):
		terrain.use(_stage)
	var ball: Vector3 = _game.player.ball_position()
	var here := Vector2(ball.x, ball.z)
	var kept: Array = terrain.kept_places()
	var room := kept.filter(func(place: Vector2) -> bool: return terrain.has_room(place, true))
	var near := INF
	for place: Vector2 in room:
		near = minf(near, place.distance_to(here))
	var asked_before := WholePark.asked(terrain)
	var back: Vector3 = terrain.way_back(ball, Vector3.ZERO)["at"]
	var asks := WholePark.asked(terrain) - asked_before
	print("[memory] physics at %d a second" % Engine.physics_ticks_per_second)
	print("[memory] stage %d, %s: %s after %.0f s at %s, %d places kept, %d with room, the nearest %.1f m off, a lost ball goes %.1f m"
		% [_stage, terrain.map().park["map"], "the fight opened" if _opened else "NO FIGHT", _seconds, ball.round(), kept.size(), room.size(), near, Vector2(back.x, back.z).distance_to(here)])
	_t.eq("the ride was in that stage", _game.run.stage, _stage)
	_t.check("the bot rode in and the fight opened", _opened)
	_t.check("the net remembers ground with room", not room.is_empty())
	_t.check("the net asked for room, and looked", asks > 0, "%d times" % asks)
	_t.check("and it is close by", near <= NEAR_M, "%.1f m" % near)
	_game.free()
	quit(_t.verdict())
