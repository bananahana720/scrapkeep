# smoke: solo timeout=360s (one fixed-90-fps child; bots fight the Waking with its own attacks; two runs, 240 s simulated budget each)
extends SceneTree

const Game := preload("res://src/game.gd")
const BotDriver := preload("res://tools/bot_driver.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")
const WonRun := preload("res://tests/support/won_run.gd")
const ChildRuns := preload("res://tests/trees/child_runs.gd")

# The park's Warden has fallen; the bot takes a gate, rides the park's way out, then fights with ordinary pilot inputs.
# Floor work replaces the first-stagger band. Measure each descent and the ramp.
const BUDGET := 240.0
const RUNS := [["skipper", 0, 4], ["completionist", 1, 4]]
# WAKING_BOT_RUNS="skipper:0:3,completionist:1:4" measures other policy:class:seed runs.
var _runs: Array = RUNS

var _game
var _driver
var _t := T.new("waking_bot_fight_test")
var _run := -1
var _seconds := 0.0
var _boss_seconds := 0.0
var _phases := []
var _began := 0.0
var _damage := {}
var _entered := false
# What the boss told the crew: before the last bolt was struck, and after it.
var _cues := {}
var _late := 0
# What it said during the fight: the line and the second.
var _said: Array = []
var _said_late := 0
var _report: Array = []
# For the FIGHT line: one for each fight, with the seconds in all and on each floor, the lowest health, the
# leaves mended and slabs dropped on floor two, the slabs on the ramp, the ticks the ball spent inside the
# machine's picture on each floor, and what hurt it. It asks nothing that the fight's first version did not
# have, so this file can be laid into an older state for the other side of a table.
var _low := 1.0
var _mends := 0
var _slabs := {}
var _inside := {}


func _initialize() -> void:
	# The runs play in a fixed-90-fps child with hit-stop on the tick count and seed(1), as
	# bot_run.gd plays: on the wall clock the same seed's first stagger moved by up to 40 s.
	if not OS.get_cmdline_user_args().has("--child"):
		var results := ChildRuns.run([{"script": "res://tests/waking_bot_fight_test.gd", "args": ["--child"]}], 340.0)
		var result: Dictionary = results[0]
		print(result["log"])
		_t.check("child ran clean", result["code"] == 0 and not result["timed_out"] and ChildRuns.summary(result)["errors"].is_empty(),
			"exit %s, timed out %s" % [result["code"], result["timed_out"]])
		quit(_t.verdict())
		return
	SimClock.ticks = true
	seed(1)
	var spec := OS.get_environment("WAKING_BOT_RUNS")
	if spec != "":
		_runs = []
		for part in spec.split(","):
			var f := part.split(":")
			_runs.append([f[0], int(f[1]), int(f[2])])
	_next()


func _next() -> void:
	_run += 1
	if _game != null:
		_game.free()
	_game = null
	_driver = null
	if _run >= _runs.size():
		print("waking bots: %s" % str(_report))
		quit(_t.verdict())
		return
	_seconds = 0.0
	_boss_seconds = 0.0
	_phases.clear()
	_began = 0.0
	_damage = {}
	_cues = {}
	_late = 0
	_said = []
	_said_late = 0
	_entered = false
	_low = 1.0
	_mends = 0
	_slabs = {}
	_inside = {}
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)


func _physics_process(delta: float) -> bool:
	if _game == null or _game.flow == null:
		return false
	var flow = _game.flow
	var policy: String = _runs[_run][0]
	if _driver == null:
		_driver = BotDriver.new(_game, policy, _runs[_run][2])
		_driver.class_index = _runs[_run][1]
		_driver.start()
		flow.enter_stage(_game.ctx.stages.last_of(2), Vector3.ZERO, false)
		_game.events.boss_phase_changed.connect(func(phase: int, _name: String):
			if _entered and phase > 1:
				_phases.append(_boss_seconds - _began)
				_began = _boss_seconds)
		_game.events.moment_seen.connect(func(moment: String, detail: Dictionary):
			if moment == "boss_cue" and detail.who == "waking":
				_cues[detail.what] = int(_cues.get(detail.what, 0)) + 1
				_late += int(_game.ctx.boss.seating() > 0.0))
		_game.ctx.lines.director.picked.connect(func(id: String, _moment: String):
			if _entered and _game.ctx.boss.active() and id.begins_with("waking."):
				_said.append([id, snappedf(_boss_seconds, 0.1)])
				_said_late += int(_game.ctx.boss.seating() > 0.0))
		_game.events.player_hit.connect(func(amount: float, source: String):
			if _entered:
				_damage[source] = snappedf(float(_damage.get(source, 0.0)) + amount, 0.1))
		_game.events.boss_attack_telegraphed.connect(func(id: String, _s: float):
			if _entered and id == "waking_fall":
				_slabs[_game.ctx.boss.phase] = _slabs.get(_game.ctx.boss.phase, 0) + 1)
		return false
	_seconds += delta
	if flow.state_name() in ["stage", "beacon"] and is_instance_valid(flow.warden) and not flow.warden.is_queued_for_deletion():
		WonRun.fell(flow.warden)
	if flow.state_name() == "boss":
		if not _entered:
			_entered = true
		_boss_seconds += delta
		_note_fight(_game.ctx.boss)
	var over: bool = _driver.tick(delta)
	if flow.state_name() == "victory" or over or _seconds >= BUDGET:
		var label := "%s class %d" % [policy, _runs[_run][1]]
		_phases.append(_boss_seconds - _began)
		print("FIGHT %s:%d:%d %s total %.0f floors %s low %.0f%% mends %d slabs %s inside %s hurt %s" % [policy, _runs[_run][1], _runs[_run][2],
			flow.state_name(), _boss_seconds, _phases.map(func(s): return roundi(s)), _low * 100.0, _mends, _slabs, _inside, _damage])
		_report.append({"run": label, "state": flow.state_name(), "boss_s": _boss_seconds,
			"phases": _phases.duplicate(), "damage": _damage})
		_t.check("%s wins" % label, _entered and flow.state_name() == "victory", str(_report.back()))
		_t.check("%s hears of a blow that hit big and of one that missed, and of none after the last bolt" % label,
			_cues.get("hit_big", 0) > 0 and _cues.get("missed", 0) > 0 and _late == 0, "%s, %d late" % [_cues, _late])
		_t.check("%s hears it speak as the fight begins" % label, not _said.is_empty() and String(_said[0][0]).begins_with("waking.boss_beat.1") and _said[0][1] < 15.0, str(_said))
		_t.check("%s hears at most one remark in 20 s, no line twice and none in the last scene" % label,
			_said.size() <= int(_boss_seconds / 20.0) + 1 and _said.map(func(said): return said[0]).all(func(id): return _said.filter(func(other): return other[0] == id).size() == 1) and _said_late == 0,
			"%d in %.0f s, %d late: %s" % [_said.size(), _boss_seconds, _said_late, _said])
		_t.check("%s plays four phases under 50 s each" % label, _phases.size() == 4 and _phases.min() > 0 and _phases.max() < 50.0, str(_phases))
		_next()
	return false


func _note_fight(boss) -> void:
	if boss == null or boss.get("floors") == null or not boss.active():
		return
	_low = minf(_low, _game.run.hp / _game.run.max_hp)
	if boss.phase == 2:
		_mends = maxi(_mends, boss.floors.repaired)
	var face: Vector3 = boss.machine_at() if boss.has_method("machine_at") else boss.whereabouts()
	if _game.player.shown_position().distance_to(face) < 5.4:
		var where := "end" if boss.seating() > 0.0 else str(boss.phase)
		_inside[where] = _inside.get(where, 0) + 1
