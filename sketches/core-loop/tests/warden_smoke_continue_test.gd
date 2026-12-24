extends SceneTree

# The smoke over a park says whether its Warden still stands, also after a run was left and continued. For the Dam and the
# Flume, on the launch table with a run store:
#   not beaten  the smoke stands as before, and the Dam's flare burns on its upright pipe;
#   beaten      the sky is clear, and the Dam's pipe hangs down without having moved.
# Planted fault, which must fail: "--plant-beaten" notes the Warden as beaten before the first leave.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const DIR := "user://warden_smoke_continue_test/"
const PATH := DIR + "run.json"

var _t := T.new("warden_smoke_continue_test")
var _game


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_run.call_deferred()


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	_game.run_store_path = PATH
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true


# Leaves the game as closing it does, continues the run in a new one and returns that park's smoke.
func _continue(stage: int) -> Node3D:
	_game.flow.keep_now()
	_game.free()
	await _boot()
	_t.check("park %d: the run is continued there" % stage, _game.flow.resume_run() and _game.run.stage == stage)
	await physics_frame
	return _game.ctx.terrain.geometry_root(stage).get_node("WardenSmoke")


func _run() -> void:
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + name)
	await _boot()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	for stage: int in [1, 2]:
		_game.flow.enter_stage(stage, Vector3.ZERO, false)
		await physics_frame
		if T.plant_active("--plant-beaten"):
			_game.ctx.given.take(_game.flow.WARDEN_BEATEN, {"beacon_hidden": false})
		var column := await _continue(stage)
		_t.check("park %d: the smoke still stands while its Warden does" % stage, column.view.is_visible_in_tree())
		if stage == 1:
			_t.check("the Dam's flare still burns", column.flare.flame.visible and column.flare.turned == 0.0)
		_game.flow.unseal()
		await physics_frame
		column = await _continue(stage)
		_t.check("park %d: the sky is clear once its Warden was beaten" % stage, not column.view.visible)
		if stage == 1:
			_t.check("the Dam's pipe hangs down", not column.flare.flame.visible and column.flare.turned == column.flare.HANG)
	_game.free()
	quit(_t.verdict())
