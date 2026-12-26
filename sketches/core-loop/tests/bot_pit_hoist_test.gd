# smoke: solo timeout=300s --table=park (one fixed-90-fps child, its own 280 s wall budget)
extends SceneTree

# The Pit's hoist, slammed by the test player itself with the fast and heavy Cannon it brings there late in a run.
# On 25 December 2026 (seed 2, heft 11.5, 45 m/s) it took one of the Warden's four pieces in 600 s: it circled the start
# of the ramp for about 20 s before each run, and at that speed it hopped so late that it flew over the skip. The machine
# itself is fair to it: pit_fight_test's own rolls win with that ball in five runs.
# - every piece comes off and the timber breaks inside WIN_S, from a start beside the ramp's line;
# - no two pieces lie further apart than a lap or two.
# The driver of d9d6d61f5e has one piece off when its time is up.

const BotDriver := preload("res://tools/bot_driver.gd")
const Game := preload("res://src/game.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")
const RunState := preload("res://src/core/run_state.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")
const T := preload("res://tests/support/t.gd")

const PILOT := "remembered_cannon"
const HEFT := 11.5
const START := Vector3(40.0, 0.0, -90.0)
const SETTLE_TICKS := 60
const WIN_S := 150.0
const APART_S := 60.0

var _t := T.new("bot_pit_hoist_test")
var _game
var _driver
var _pit
var _warden
var _ticks := 0
var _seconds := 0.0
var _left := 4
var _off: Array[float] = []
var _done := false


func _initialize() -> void:
	if not OS.get_cmdline_user_args().has("--child"):
		var home_base := OS.get_user_data_dir().path_join("bot-pit-hoist-%d" % OS.get_process_id())
		var result: Dictionary = ChildRuns.run([{"script": "res://tests/bot_pit_hoist_test.gd", "home": home_base.path_join("child"), "args": ["--child"]}], 280.0)[0]
		print(result["log"])
		_t.check("child ran clean", result["code"] == 0 and not result["timed_out"] and ChildRuns.summary(result)["errors"].is_empty(),
			"exit %s, timed out %s" % [result["code"], result["timed_out"]])
		ChildRuns.remove_tree(home_base)
		quit(_t.verdict())
		return
	SimClock.ticks = true
	seed(1)
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)


func _physics_process(delta: float) -> bool:
	if _done or _game == null or _game.flow == null:
		return false
	if _driver == null:
		_game.flow.force_warden = true
		_driver = BotDriver.new(_game, "skipper", 1)
		_driver.class_index = BotDriver.class_index_for(1, PILOT)
		_driver.start()
		_game.flow.enter_stage(3, Vector3.ZERO, false)
		return false
	if not _game.ctx.terrain.is_ready(3) or not is_instance_valid(_game.flow.warden):
		return false
	_ticks += 1
	if _ticks < SETTLE_TICKS:
		return false
	if _ticks == SETTLE_TICKS:
		_game.ctx.calm = true
		_game.run.set_max_hp(99999.0)
		_game.run.mass = (HEFT - 1.0) / RunState.HEFT_PER_MASS
		_warden = _game.flow.warden
		_pit = _warden.mount_driver.pit
		_left = _warden.chunks_left()
		_t.eq("the Warden has its four pieces", _left, 4)
		var from: Vector3 = _pit.rig.global_position + START
		_game.player.reset_to(_game.ctx.terrain.drop_point(from.x, from.z, 1.05))
		print("heft %.1f" % _game.run.heft())
		return false
	_seconds += delta
	_driver.tick(delta)
	var stands: bool = is_instance_valid(_warden) and not _warden.is_dead() and _pit.hoist.phase < Hoist.Phase.FALLING
	if stands:
		while _left > _warden.chunks_left():
			_left -= 1
			_off.append(_seconds)
			print("a piece off at %.1f s, %d left" % [_seconds, _left])
	if stands and _seconds < WIN_S:
		return false
	_t.check("the heavy Cannon beats the hoist inside %.0f s" % WIN_S, not stands, "%.1f s, pieces off at %s" % [_seconds, _off])
	var longest := 0.0
	var before := 0.0
	for at in _off + [_seconds]:
		longest = maxf(longest, at - before)
		before = at
	_t.check("no piece takes longer than %.0f s" % APART_S, longest < APART_S, "%.1f s" % longest)
	_done = true
	_game.free()
	quit(_t.verdict())
	return false
