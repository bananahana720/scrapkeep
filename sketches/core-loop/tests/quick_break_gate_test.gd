extends SceneTree
# smoke: timeout=120s

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const RunClock := preload("res://src/build/run_clock.gd")
const T := preload("res://tests/support/t.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")

# W1-62, a quick Warden break pays: a Warden broken within RunClock.QUICK_BREAK_SECONDS of its
# engagement adds one part roll to its gate. The clock counts the fight from the attempt's
# engagement to the first break, and a stage with no limit (0) never pays. In a booted run the
# gates open with the pair after a fight over the limit, and with the pair and one more arch
# after a fight under it. With the hot-wired arch beside them, four arches stand on the dam's
# three-slot row, centred and at the slots' spacing, never off the row. The quick break says so once,
# at its own arch (events.quick_break, the presentation's cue), and a slow break says nothing.

var _game
var _build
var _ticks := 0
var _cues: Array = []
var _t := T.new("quick_break_gate_test")


func _initialize() -> void:
	_clock_rules()
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)


func _on_quick_break(_stage: int, seconds: float, at: Vector3) -> void:
	_cues.append({"seconds": seconds, "at": at})


func _clock_rules() -> void:
	var clock := RunClock.new()
	clock.enter_stage(1)
	_t.eq("no fight before an engagement", clock.fight_seconds(), -1.0)
	clock.stage_seconds = 40.0
	clock.warden_engaged()
	clock.stage_seconds = 40.0 + RunClock.QUICK_BREAK_SECONDS[0]
	clock.warden_broken()
	_t.near("the fight runs from engagement to break", clock.fight_seconds(), RunClock.QUICK_BREAK_SECONDS[0])
	_t.check("a break at the limit is quick", clock.quick_break(), str(clock.fight_seconds()))
	clock.stage_seconds = 200.0
	clock.warden_engaged()
	_t.near("an engagement after the break does not move the fight", clock.fight_seconds(), RunClock.QUICK_BREAK_SECONDS[0])
	clock.enter_stage(1)
	clock.stage_seconds = 10.0
	clock.warden_engaged()
	clock.stage_seconds = 50.0
	clock.warden_engaged()
	clock.stage_seconds = 50.0 + RunClock.QUICK_BREAK_SECONDS[0] - 1.0
	clock.warden_broken()
	_t.check("a retried attempt counts from its own engagement", clock.quick_break(), str(clock.fight_seconds()))
	clock.enter_stage(2)
	clock.warden_engaged()
	clock.stage_seconds = RunClock.QUICK_BREAK_SECONDS[1] + 0.5
	clock.warden_broken()
	_t.check("a break over the limit is not quick", not clock.quick_break(), str(clock.fight_seconds()))
	for stage_idx in range(3, RunClock.QUICK_BREAK_SECONDS.size() + 1):
		var limit: float = RunClock.QUICK_BREAK_SECONDS[stage_idx - 1]
		clock.enter_stage(stage_idx)
		clock.warden_engaged()
		clock.stage_seconds = limit - 0.5
		clock.warden_broken()
		_t.check("stage %d pays within its %.0f s limit" % [stage_idx, limit], clock.quick_break(), str(clock.fight_seconds()))
		clock.enter_stage(stage_idx)
		clock.warden_engaged()
		clock.stage_seconds = limit + 0.5
		clock.warden_broken()
		_t.check("stage %d refuses over its %.0f s limit" % [stage_idx, limit], not clock.quick_break(), str(clock.fight_seconds()))
	var last: float = RunClock.QUICK_BREAK_SECONDS[-1]
	for beyond: int in [7, 8]:
		for over: float in [-0.5, 0.5]:
			clock.enter_stage(beyond)
			clock.warden_engaged()
			clock.stage_seconds = last + over
			clock.warden_broken()
			_t.check("stage %d has the last limit that is named, %.1f s from it" % [beyond, over], clock.quick_break() == (over < 0.0), str(clock.fight_seconds()))
	clock.enter_stage(0)
	clock.warden_engaged()
	clock.warden_broken()
	_t.check("no stage never pays", not clock.quick_break())
	clock.enter_stage(1)
	clock.warden_broken()
	_t.check("a break with no engagement is not quick", not clock.quick_break(), str(clock.fight_seconds()))


func _physics_process(_delta: float) -> bool:
	if _game.flow == null:
		return false
	_ticks += 1
	if _ticks == 1:
		_game.ctx.calm = true
		_game.player.source = Intent.Scripted.new()
		_build = _game.ctx.build
		_game.events.quick_break.connect(_on_quick_break)
		_game.flow.press_start()
		_game.flow.choose_class(0)
		return false
	if _ticks < 12:
		return false
	var slow := _arches(RunClock.QUICK_BREAK_SECONDS[0] + 5.0)
	var slow_cues := _cues.size()
	var quick := _arches(RunClock.QUICK_BREAK_SECONDS[0] - 5.0)
	_t.check("a slow break opens the pair", slow >= 2, "%d arches" % slow)
	_t.eq("a quick break opens one more arch", quick, slow + 1)
	_t.eq("a slow break says nothing", slow_cues, 0)
	_t.check("a quick break says so once, at its own arch, with the fight's seconds", _cues.size() == 1
		and _cues[0]["at_arch"] and is_equal_approx(float(_cues[0]["seconds"]), RunClock.QUICK_BREAK_SECONDS[0] - 5.0), str(_cues))
	_t.eq("its cue is a row: amber star, the find chime", [EventKinds.row("quick_break")["shape"], EventKinds.row("quick_break")["sound"]],
		["star", "found_chime"])
	_four_on_slots()
	quit(_t.verdict())
	return true


# The arches the gates open with after a stage-1 Warden fight of these seconds.
func _arches(fight: float) -> int:
	_build.gates.close()
	var clock = _build.clock
	clock.enter_stage(1)
	clock.warden_engaged()
	clock.stage_seconds += fight
	clock.warden_broken()
	_game.events.flow_changed.emit("gates")
	var count: int = _build.gates.offers.size()
	for cue in _cues:
		if not cue.has("at_arch"):
			cue["at_arch"] = _build.gates.offers.slice(2).any(func(o): return (o["at"] as Vector3).is_equal_approx(cue["at"]))
	_build.gates.close()
	return count


# The dam's three slots (park_dam.json), on flat ground or on an island whose ground falls away
# past the row.
class SlotMap:
	var gate_slots: Array = [{"at": Vector2(-16, 528), "facing": Vector3.FORWARD},
		{"at": Vector2(0, 528), "facing": Vector3.FORWARD}, {"at": Vector2(16, 528), "facing": Vector3.FORWARD}]


class SlotGround:
	var edge := INF
	var _map := SlotMap.new()

	func map():
		return _map

	func height(x: float, _z: float) -> float:
		return 0.0 if absf(x) <= edge else -20.0

	func drop_point(x: float, z: float, _lift: float) -> Vector3:
		return Vector3(x, height(x, z), z)


func _four_on_slots() -> void:
	var Gates := load("res://src/build/reward_gates.gd")
	var gates = Gates.new()
	var ground := SlotGround.new()
	gates.setup(ground)
	gates._ids = ["a", "b", "c", "d"]
	var plan: Dictionary = gates.choose_placement(Vector3.ZERO, Vector3.FORWARD)
	var xs: Array = plan.get("spots", []).map(func(p: Vector3): return p.x)
	var zs: Array = plan.get("spots", []).map(func(p: Vector3): return p.z)
	_t.eq("four arches stand on the dam's three-slot row, centred at its spacing", xs, [-24.0, -8.0, 8.0, 24.0])
	_t.check("on the row", zs.all(func(z): return z == 528.0) and plan.get("fixed", false), str(zs))
	ground.edge = 17.0
	var _r1 := _t.check("a row past an island's edge takes the ordinary placement", not gates._slot_plan(4).get("fixed", false),
		str(gates._slot_plan(4)))
	gates.free()
