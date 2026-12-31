extends SceneTree

const RunState := preload("res://src/core/run_state.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("wear_fraction_debt_test")


func _check(ok: bool, what: String) -> void:
	_t.check(what, ok)


func _initialize() -> void:
	var events := GameEvents.new()
	var run := RunState.new(events)
	run.begin(load("res://src/core/class_def.gd").new())
	run.armor_mode = true
	run.wear_on = true
	run.grant_start_mass(100.0)
	run.mitigation = 0.005
	# The armour takes its share of a hit: enough of one for that share to cost all but half a unit.
	run.damage(10.0 / DamageRule.ARMOUR_SHARE / ChallengeDials.blow_size(), "probe")
	_check(is_equal_approx(run.mass, 0.5), "a mitigated hit leaves mass 0.5, got %s" % run.mass)
	for i in 3600:
		run.wear_step(1.0 / 60.0, 14.0, 14.0, true)
	_check(is_equal_approx(run.mass, 0.5), "mass below one does not drain")
	run.snapshot(Vector3.ZERO, Vector3.ZERO, 0.0)
	var snap_accum: float = run.snapshot_value("wear_accum")
	_check(snap_accum < 1.0, "debt while 0 < mass < 1 stays below one unit, got %s" % snap_accum)
	run.add_scrap(20, Vector3.ZERO)
	var before: float = run.mass
	run.wear_step(1.0 / 60.0, 14.0, 14.0, true)
	var lost: float = before - run.mass
	_check(lost <= 1.0, "one tick after a pickup took %s mass" % lost)
	events.free()
	quit(_t.verdict())
