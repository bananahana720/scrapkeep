extends SceneTree
# What player_blow says a blow took: `hull` is health only, `armoured` is what the armour mass paid,
# both in health points. The hurt picture and the hurt sound are sized by them.
# PLANT --plant-hull-is-amount -> [armoured blow: hull is the health that went]

const RunState := preload("res://src/core/run_state.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("blow_fields_test")
var _blows: Array = []


func _run(armor: bool) -> RunState:
	var run := RunState.new()
	run.run_seed_override = 101
	run.begin(null)
	run.events = GameEvents.new()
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


func _initialize() -> void:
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
	quit(_t.verdict())
