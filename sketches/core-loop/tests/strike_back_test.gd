# smoke: timeout=60s (a blow's open wound is won back by striking back, and never mends by itself in a big fight)
extends SceneTree

const RunState := preload("res://src/core/run_state.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const T := preload("res://tests/support/t.gd")

# A blow leaves part of the health it took open for a few seconds. The machine that dealt it or a heavy one pays it back,
# once, and never more than that one blow. `--plant-free` pays for any machine, `--plant-mend` mends in a big fight.

var _t := T.new("strike_back_test")
var _free := "--plant-free" in OS.get_cmdline_user_args()
var _mend := "--plant-mend" in OS.get_cmdline_user_args()


func _initialize() -> void:
	_run.call_deferred()


func _hurt(run: RunState, by: Node3D, amount := 30.0) -> float:
	run.hp = run.max_hp
	run.damage(run.max_hp * 0.2, "before")
	var before := run.hp
	run.damage(amount, "test", {"by": by})
	return before - run.hp


func _run() -> void:
	var striker := Node3D.new()
	var other := Node3D.new()
	root.add_child(striker)
	root.add_child(other)
	var run: RunState = RunState.new(preload("res://src/core/game_events.gd").new())
	var took := _hurt(run, striker)
	var ok := _t.near("01 a blow leaves its share open", run.wound(), took * DamageRule.WOUND_SHARE, 0.01)
	ok = _t.near("02 a light machine that did not strike pays nothing", run.strike_back(other, _free), 0.0, 0.01) and ok
	var low := run.hp
	ok = _t.near("03 the machine that struck pays the open part", run.strike_back(striker, false), took * DamageRule.WOUND_SHARE, 0.01) and ok
	ok = _t.near("04 the health is there", run.hp - low, took * DamageRule.WOUND_SHARE, 0.01) and ok
	ok = _t.near("05 it pays once", run.strike_back(striker, true), 0.0, 0.01) and ok
	took = _hurt(run, striker)
	ok = _t.check("06 a heavy machine pays too", run.strike_back(other, true) > 0.0) and ok
	took = _hurt(run, striker)
	run.damage(20.0, "again", {"by": other})
	ok = _t.near("07 a new blow closes the old wound", run.wound(), 20.0 * DamageRule.WOUND_SHARE, 0.01) and ok
	took = _hurt(run, striker)
	run.damage(1.0, "scratch")
	ok = _t.near("08 a scratch leaves it open", run.wound(), took * DamageRule.WOUND_SHARE, 0.01) and ok
	var hz := 60.0
	low = run.hp
	for i in int((DamageRule.WOUND_S + 5.0) * hz):
		run.advance(1.0 / hz, true, not _mend)
	ok = _t.near("09 too late, nothing is left to win", run.wound(), 0.0, 0.01) and ok
	ok = _t.near("10 nothing mends by itself in a big fight", run.hp, low, 0.01) and ok
	quit(_t.verdict())
