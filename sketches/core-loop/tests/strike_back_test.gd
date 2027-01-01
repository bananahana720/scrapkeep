# smoke: timeout=120s (a blow's open wound is won back by striking back, and never mends by itself in a big fight)
extends SceneTree
# guards: src/core/run_state.gd _open_wound wound wounded_by

const RunState := preload("res://src/core/run_state.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const Combat := preload("res://src/combat/combat.gd")
const Measurement := preload("res://tools/pattern_dps.gd")
const WeaponDriver := preload("res://src/combat/weapon_driver.gd")
const Flow := preload("res://src/core/flow.gd")
const T := preload("res://tests/support/t.gd")

# A blow leaves part of the health it took open for a few seconds. The machine that dealt it or a heavy one pays it back,
# once, and never more than that one blow. Then in the game: a fast ram and a timed bolt pay, plain fire and an item do not.
# `--plant-free` pays for any machine, `--plant-mend` mends in a big fight, `--plant-plain` times every bolt.


class StillMachine extends "res://src/combat/enemy.gd":
	func state_name() -> String:
		return "idle"


var _t := T.new("strike_back_test")
var _free := "--plant-free" in OS.get_cmdline_user_args()
var _game: Node
var _started := false
var _after := 0
var _ok := true
var _mend := "--plant-mend" in OS.get_cmdline_user_args()


func _initialize() -> void:
	_game = Measurement.MeasurementGame.new()
	_game.set("test_mode", true)
	root.add_child(_game)


func _physics_process(_delta: float) -> bool:
	if _started:
		_after += 1
		if _after == 20:
			_ok = _t.check("21 in the middle of a horde it does not", _mends_nothing()) and _ok
			_game.queue_free()
		# The machines' own bodies go in the ticks after the game.
		if _after < 30:
			return false
		quit(_t.verdict())
		return true
	if not _game.get("ticked"):
		return false
	_started = true
	_rule()
	Measurement.prepare(_game)
	_ok = _t.check("11 a ram wins the health back", _struck("ram", "", false, 30.0) > 0.0) and _ok
	_ok = _t.near("11b a slow ram wins nothing", _struck("ram", "", false, 10.0), 0.0, 0.01) and _ok
	_ok = _t.near("12 a plain bolt wins nothing", _struck("runner", "weapon", "--plant-plain" in OS.get_cmdline_user_args()), 0.0, 0.01) and _ok
	_ok = _t.check("13 a timed bolt wins it back", _struck("runner", "weapon", true) > 0.0) and _ok
	_ok = _t.near("14 an item that rams by itself wins nothing", _struck("ram", "item_proc", false), 0.0, 0.01) and _ok
	_ok = _t.check("15 a slam wins it back", _struck("slam", "", false) > 0.0) and _ok
	_ok = _t.near("16 a light machine that did not strike pays a ram nothing", _struck("ram", "", false, 30.0, false), 0.0, 0.01) and _ok
	_ok = _t.check("17 an elite that did not strike pays a ram", _struck("ram", "", false, 30.0, false, true) > 0.0) and _ok
	_ok = _t.near("18 a shell that falls on its own side wins nothing", _struck("shell", "", false, Combat.SHELL_RETURN_DAMAGE), 0.0, 0.01) and _ok
	_ok = _t.near("19 a body knocked into another wins nothing", _struck("pin", "", false, 40.0), 0.0, 0.01) and _ok
	_ok = _t.check("20 alone on the plain the ball mends", not _mends_nothing()) and _ok
	_crowd()
	return false


func _mends_nothing() -> bool:
	var flow: Flow = _game.get("flow")
	return flow.nothing_mends()


func _crowd() -> void:
	var combat: Combat = _game.get("combat")
	for i in Combat.HORDE_NEAR_CAP + 6:
		var _one := combat.spawn_enemy("chaser", Measurement.BALL + Vector3(12.0 + 2.0 * (i % 6), 0.0, 12.0 + 2.0 * floorf(i / 6.0)))


# What the ball wins back when `kind` lands on the machine that just hit it.
func _struck(kind: String, source: String, timed: bool, force := 30.0, dealt := true, elite := false) -> float:
	var combat: Combat = _game.get("combat")
	var run: RunState = _game.get("run")
	var machine := StillMachine.new()
	machine.hp = 1000000.0
	machine.max_hp = machine.hp
	machine.collision_layer = 0
	machine.collision_mask = 0
	if elite:
		machine.set_meta("elite_pack", true)
	_game.add_child(machine)
	machine.global_position = Measurement.BALL + Vector3.FORWARD * 5.0
	if timed:
		var _was := combat.note_shots([{"kind": WeaponDriver.SHOT_SNAP}])
	var _took := _hurt(run, machine if dealt else null)
	var low := run.hp
	combat.strike(machine, kind, force, "", source)
	machine.free()
	return run.hp - low


func _hurt(run: RunState, by: Node3D, amount := 30.0) -> float:
	run.hp = run.max_hp
	run.damage(run.max_hp * 0.2, "before")
	run.hp = run.max_hp * 0.8
	var before := run.hp
	run.damage(amount, "test", {"by": by})
	return before - run.hp


func _rule() -> void:
	var striker := Node3D.new()
	var other := Node3D.new()
	root.add_child(striker)
	root.add_child(other)
	var events := preload("res://src/core/game_events.gd").new()
	var run: RunState = RunState.new(events)
	var took := _hurt(run, striker)
	var ok := _t.near("01 a blow leaves its share open", run.wound(), took * DamageRule.WOUND_SHARE, 0.01)
	ok = _t.near("02 a light machine that did not strike pays nothing", run.strike_back(other, _free), 0.0, 0.01) and ok
	var low := run.hp
	ok = _t.near("03 the machine that struck pays the open part", run.strike_back(striker, false), took * DamageRule.WOUND_SHARE, 0.01) and ok
	ok = _t.near("04 the health is there", run.hp - low, took * DamageRule.WOUND_SHARE, 0.01) and ok
	ok = _t.near("05 it pays once", run.strike_back(striker, true), 0.0, 0.01) and ok
	took = _hurt(run, striker)
	ok = _t.check("06 a heavy machine pays too", run.strike_back(other, true) > 0.0) and ok
	ok = _t.near("06b seven tenths, for eight seconds", DamageRule.WOUND_SHARE * 10.0 + DamageRule.WOUND_S, 15.0, 0.001) and ok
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
	took = _hurt(run, striker)
	ok = _t.check("10a a wound is open", run.wound() > 0.0) and ok
	run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)
	ok = _t.near("10c the next park starts with no wound", run.wound(), 0.0, 0.01) and ok
	took = _hurt(run, striker)
	run.hp = run.max_hp * 0.5
	run.restore()
	run.hp = run.max_hp * 0.5
	ok = _t.near("10b a new try starts with no wound", run.wound(), 0.0, 0.01) and ok
	striker.free()
	other.free()
	events.free()
	_ok = ok
