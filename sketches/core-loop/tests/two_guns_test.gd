# smoke: solo fixed-fps=360
# guards: src/combat/two_guns.gd, src/movement/sidestep.gd apply, src/core/trees/rivet.gd GUNNER
extends SceneTree

# Rivet as the near-miss gunner, while the dial kit.near_miss_gunner is on. A sidestep carries the ball to one side and
# leaves it as fast as before, at 60, 90 and 120 steps a second, on the ground and in the air. A blow left late loads both
# guns, one left early does not, and the load fades. The hook stays within reach. With the dial at 0 none of it is there.

@warning_ignore_start("unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_cast", "unsafe_call_argument")
const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const Intent := preload("res://src/movement/intent.gd")
const Augments := preload("res://src/movement/augments.gd")
const Sidestep := preload("res://src/movement/sidestep.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const AbilitySlots := preload("res://src/ui/ability_slots.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const TwoGuns := preload("res://src/combat/two_guns.gd")
const UpgradeTree := preload("res://src/core/upgrade_tree.gd")
const T := preload("res://tests/support/t.gd")

const MPS := 20.0
const SPEED_KEPT := 0.5
# The key that says which way is held for one step, and steers in it.
const KEY_DRIFT := 1.0
const ON := {"kit.near_miss_gunner": 1.0}


class YardGame extends Game:
	func _chosen_table() -> Script:
		return YardTable


var _t := T.new("two_guns_test")
var _game: Game
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var hz_before := Engine.physics_ticks_per_second
	_t.eq("today's Rivet has one gun and the blast", [ClassDef.by_id("runner_gunner").two_guns, ClassDef.by_id("runner_gunner").special_id], [false, "overdrive_blast"])
	ChallengeDials.set_overrides(ON)
	_t.eq("the cards of the gunner are sound", UpgradeTree.problems("runner_gunner") + UpgradeTree.problems("runner_gunner", true), [] as Array[String])
	_game = YardGame.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null or _game.camera == null or _game.presentation == null:
		await physics_frame
	var yard: Node = Yard.hook(_game, "one_rivet")
	while get_nodes_in_group("enemy").is_empty():
		await physics_frame
	yard.set_physics_process(false)
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	_game.player.source = _source
	_game.run.set_max_hp(99999.0)
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		for up: float in [0.0, 12.0]:
			await _steps_aside(hz, up)
	Engine.physics_ticks_per_second = hz_before
	await _loads()
	await _hook_in_reach()
	var shown: Array = AbilitySlots.new().slots(_game)
	_t.check("the tools show the sidestep and no empty place", shown.any(func(slot: Dictionary) -> bool: return slot["id"] == Augments.SIDESTEP) and shown.all(func(slot: Dictionary) -> bool: return slot["id"] != ""), str(shown.size()))
	ChallengeDials.set_overrides({})
	quit(_t.verdict())


func _place(up: float, way := Vector3(MPS, 0.0, 0.0)) -> void:
	_source.hold = {}
	_game.player.reset_to(_game.ctx.terrain.drop_point(-20.0, -30.0, up + 0.05), way)
	_game.player.kit.aside.wait = 0.0
	_game.camera.snap(Vector3.RIGHT)
	await physics_frame


# Where the ball is and how it rolls half a second on, with the sidestep or without.
func _rolls(up: float, steps_aside: bool) -> Dictionary:
	await _place(up)
	for i in 4:
		await physics_frame
	var from: Vector3 = _game.player.ball_position()
	if steps_aside:
		_source.press = {"harpoon_pressed": true, "move": Vector2(1.0, 0.0)}
	for i in roundi(0.35 * Engine.physics_ticks_per_second):
		await physics_frame
	return {"went": _game.player.ball_position() - from, "v": _game.player.state.velocity}


func _steps_aside(hz: int, up: float) -> void:
	var plain := await _rolls(up, false)
	var aside := await _rolls(up, true)
	var where := "%d Hz, %s" % [hz, "in the air" if up > 0.0 else "on the ground"]
	print("SIDESTEP %s: %.2f m/s before, %.2f m/s after, %.2f m aside" % [where, plain["v"].length(), aside["v"].length(), aside["went"].z - plain["went"].z])
	_t.near(where + ": the ball is as fast along its way as without it", aside["v"].x, plain["v"].x, SPEED_KEPT)
	_t.near(where + ": it drifts no further to the side", aside["v"].z, plain["v"].z, KEY_DRIFT)
	_t.near(where + ": it went to the side of the key", aside["went"].z - plain["went"].z, Sidestep.MPS * Sidestep.LASTS_S, 0.6)


# A mark round the ball, which leaves it `left_s` before the blow.
func _leaves(left_s: float) -> int:
	await _place(0.0, Vector3.ZERO)
	_game.combat.two_guns.reset()
	var hz := Engine.physics_ticks_per_second
	var at: Vector3 = _game.player.ball_position()
	var mark := Telegraph.ring(_game, _game.ctx.terrain, Threat.Type.INSTANT, at, 3.0)
	var ticks := roundi(1.2 * hz)
	for i in ticks:
		mark.set_progress(float(i) / ticks)
		if i == ticks - roundi(left_s * hz):
			_game.player.reset_to(at + Vector3(8.0, 0.0, 0.0))
		await physics_frame
	mark.set_progress(1.0)
	for i in 3:
		await physics_frame
	mark.queue_free()
	return _game.combat.two_guns.left_shots


func _loads() -> void:
	var late := await _leaves(0.12)
	var mid := await _leaves(0.35)
	_t.check("the later the ball leaves a blow, the more shots are loaded", late > mid and mid > 0, "%d late, %d earlier" % [late, mid])
	_t.eq("a blow left long before it strikes loads nothing", await _leaves(0.8), 0)
	await _leaves(0.12)
	for i in roundi((TwoGuns.FADES_S + 0.2) * Engine.physics_ticks_per_second):
		await physics_frame
	_t.eq("the load fades", _game.combat.two_guns.left_shots, 0)


func _hook_in_reach() -> void:
	await _place(0.0)
	_game.player.abilities.select(AbilityState.LINE)
	_source.press = {"harpoon_pressed": true}
	await physics_frame
	await physics_frame
	_t.check("with the third tool in hand right click throws the hook, and the ball stays on its way", _game.player.kit.aside.left <= 0.0, "aside %.2f s" % _game.player.kit.aside.left)
	_game.player.abilities.select(AbilityState.WEAPON)
	ChallengeDials.set_overrides(ON.merged({"kit.own_right_click": 0.0}))
	await _place(0.0)
	_source.press = {"harpoon_pressed": true}
	await physics_frame
	await physics_frame
	_t.check("with its own dial off right click is the hook again", _game.player.kit.aside.left <= 0.0)
	await _place(0.0)
	_source.press = {"shift_pressed": true}
	await physics_frame
	await physics_frame
	_t.check("and the sidestep is on Shift", _game.player.kit.aside.left > 0.0)
	ChallengeDials.set_overrides(ON)
