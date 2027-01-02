extends SceneTree
# What player_blow says a blow took: `hull` is health only, `armoured` is what the armour mass paid,
# both in health points. The hurt picture and the hurt sound are sized by them.
# PLANT --plant-hull-is-amount -> [armoured blow: hull is the health that went]

const RunState := preload("res://src/core/run_state.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("blow_fields_test")
var _blows: Array = []
var _ears: Array[GameEvents] = []


func _run(armor: bool) -> RunState:
	var run := RunState.new()
	run.run_seed_override = 101
	run.begin(null)
	run.events = GameEvents.new()
	_ears.append(run.events)
	run.events.player_blow.connect(func(blow: Dictionary): _blows.append(blow))
	run.armor_mode = armor
	run.set_max_hp(1000.0)
	run.hp = 1000.0
	return run


# Hits once and holds the two fields against what health and mass really did.
func _hit(name: String, run: RunState, amount: float) -> Dictionary:
	var hp := run.hp
	var mass := run.mass
	_blows.clear()
	run.damage(amount, "test")
	var blow: Dictionary = _blows[0] if _blows.size() == 1 else {}
	if "--plant-hull-is-amount" in OS.get_cmdline_user_args():
		blow = blow.merged({"hull": blow.get("amount", 0.0)}, true)
	_t.near(name + ": hull is the health that went", blow.get("hull", -1.0), hp - run.hp, 0.001)
	_t.near(name + ": armoured is the mass that went, in health", blow.get("armoured", -1.0), (mass - run.mass) / run.scrap_per_hp, 0.001)
	return blow


# What a blow shows and sounds like, asked while it is told: a lot starts at 0.45 of the stage's ordinary hit.
func _steps() -> void:
	var run := _run(false)
	var levels := []
	run.events.player_blow.connect(func(blow: Dictionary): levels.append(LandingBook.hurt_of(run, blow)))
	var told := func(amount: float) -> int:
		levels.clear()
		run.damage(amount, "test")
		return levels[0] if levels.size() == 1 else -1
	for stage in range(1, LandingBook.STAGES.size() + 1):
		run.stage = stage
		run.hp = 1000.0
		var ordinary := DamageRule.ordinary(LandingBook.hit_share(stage))
		_t.eq("stage %d: 0.44 of an ordinary hit is a little" % stage, told.call(ordinary * 0.44), DamageRule.Hurt.LITTLE)
		_t.eq("stage %d: 0.46 is a lot" % stage, told.call(ordinary * 0.46), DamageRule.Hurt.LOT)  # gone-name-ok
		run.armor_mode = true
		run.mass = 100.0 * run.scrap_per_hp
		run.armour_share = DamageRule.ARMOUR_SHARE
		_t.eq("stage %d: an ordinary hit behind armour is a lot" % stage, told.call(ordinary), DamageRule.Hurt.LOT)  # gone-name-ok
		run.armour_share = 1.0
		_t.eq("stage %d: one the armour pays alone is nothing" % stage, told.call(ordinary), DamageRule.Hurt.NONE)
		run.armor_mode = false
	var least := DamageRule.ordinary(LandingBook.hit_share(run.stage)) * 0.1
	run.hp = 500.0
	run.death_save_hook = func(): return 30.0
	run.hp = 2.0
	_t.eq("a blow a death save catches is a lot, though 2 health were left", told.call(least + 2.0), DamageRule.Hurt.LOT)  # gone-name-ok
	_t.eq("and the next little one is little again", told.call(least), DamageRule.Hurt.LITTLE)
	run.hp = 2.0
	_t.eq("the blow that ends the run is a lot, though 2 health were left", told.call(least + 2.0), DamageRule.Hurt.LOT)  # gone-name-ok


func _initialize() -> void:
	var sized := _run(false)
	sized.damage(10.0, "test")
	var _doubled := _t.near("a run's blow lands at twice its row", 1000.0 - sized.hp, 20.0, 0.001)

	var bare := _run(false)
	_hit("bare blow", bare, 20.0)

	var run := _run(true)
	run.mass = 6.0 * run.scrap_per_hp
	run.armour_share = 0.5
	var blow := _hit("armoured blow", run, 8.0)
	_t.check("armoured blow: both health and armour paid", blow.get("hull", 0.0) > 0.0 and blow.get("armoured", 0.0) > 0.0, str(blow))

	blow = _hit("blow through the last armour", run, 100.0)
	_t.check("blow through the last armour: the rest went to health", blow.get("hull", 0.0) > blow.get("armoured", 0.0), str(blow))

	run.deflect_hook = func(_source: String): return true
	_hit("deflected blow", run, 8.0)
	_steps()
	for ear in _ears:
		ear.free()
	quit(_t.verdict())
