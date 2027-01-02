extends SceneTree
# smoke: fixed-fps=30 timeout=200s
# slow: about 70 s, 40 of them the start of the game
# guards: src/world/vault_run.gd _stand_robbed _pay

const Continued := preload("res://tests/support/continued_run.gd")
const Flow := preload("res://src/core/flow.gd")
const Game := preload("res://src/game.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")
const T := preload("res://tests/support/t.gd")
const Worlds := preload("res://src/core/worlds.gd")
const VaultRun := preload("res://src/world/vault_run.gd")

# The strongroom of the pit pays once: a run that is closed and continued finds it open and empty, and one that was
# closed before it was robbed finds it shut. A retry fills it again.

const STAGE := 3
const SPEED := 20.0

var _t := T.new("vault_continue_test")
var _c: Continued


func _initialize() -> void:
	_c = Continued.new(self, "vault_continue_test")
	_run.call_deferred()


func _run() -> void:
	await _c.start(STAGE)
	var row: Dictionary = Worlds.SET_PIECES["park_pit"]["vault"]
	var bare: int = row["cogs"]
	var bolts: int = row["bolts"]
	var each: int = row["bolt_cogs"]
	_vault().strike(1)
	_keep()
	var _on := _t.check("Continue goes on before the robbery", await _back())
	var _new := _t.eq("the door is shut", [_vault().open, _vault().paid, _layer()], [false, false, 1])
	_vault().strike(bolts)
	var _full := _t.eq("without bolts it pays the full sum", _cogs_from_pass(), bare + bolts * each)
	_keep()
	for turn: String in ["Continue", "a second Continue"]:
		var _goes := _t.check("%s goes on" % turn, await _back())
		var _stands := _t.eq("%s: the door stands open" % turn, [_vault().open, _vault().paid, _layer()], [true, true, 0])
		var _none := _t.eq("%s: it pays nothing more" % turn, _cogs_from_pass(), 0)
	var game: Game = _c.game
	var flow: Flow = game.flow
	flow.retry_stage()
	await _c.built()
	var _shut := _t.eq("a retry shuts the door", [_vault().open, _vault().paid, _vault().bolts, _layer()], [false, false, bolts, 1])
	var _again := _t.eq("and a burst pays again", _cogs_from_pass(), bare)
	_c.close()
	quit(_t.verdict())


func _keep() -> void:
	var game: Game = _c.game
	var flow: Flow = game.flow
	flow.keep_now()


func _back() -> bool:
	var on: bool = await _c.again()
	await _c.built()
	return on


func _vault() -> VaultRun:
	var game: Game = _c.game
	return game.world.vault_run


func _layer() -> int:
	return (_vault().get_node("Door") as StaticBody3D).collision_layer


# Rolls through the bore in one go, and says how many cogs that brought.
func _cogs_from_pass() -> int:
	var before := _cogs()
	for z: float in [-7.0, -3.0, -1.0, 1.0, 3.0]:
		_vault().step(1.0 / Engine.physics_ticks_per_second, _vault().to_global(Vector3(0.0, 1.0, z)), _vault().global_basis.z * SPEED)
	return _cogs() - before


# What the run holds and what still lies in the park.
func _cogs() -> int:
	var game: Game = _c.game
	var out: int = game.run.cogs
	var scrap: ScrapField = game.build.scrap
	for row: Array in scrap.lying():
		if row[0] == "cogs":
			out += int(row[4])
	return out
