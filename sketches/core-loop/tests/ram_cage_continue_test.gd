extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

# A cage that was smashed is still smashed after Continue. On the launch table with a run store:
#   smashed   a ball bursts the Dam's cage, the game is left and continued: the wreck lies there,
#             nothing of the cage is solid, and the rescue is not told again;
#   old save  the same, with the park's record holding only what an older game wrote, that the
#             cage was opened: it stands whole with its door open, as before.
# Planted fault, which must fail: "plant_forget" drops the note of the wreck before leaving.
# Every wait is counted in physics frames; none reads the wall clock.

const DIR := "user://ram_cage_continue_test/"
const PATH := DIR + "run.json"
const HIT_MPS := 14.0
const BALL_Y := 1.05
const DOWN_M := 1.0

var _t := T.new("ram_cage_continue_test")
var _game
var _rescued: Array = []
var _ran: Array = []


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _boot() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	_game.run_store_path = PATH
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.events.rescue_completed.connect(func(quest: String): _rescued.append(quest))
	_game.ctx.calm = true


# A new run, the Dam's cage, and a ball into it.
func _smash() -> void:
	for name in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + name)
	await _boot()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.enter_stage(1, Vector3.ZERO, false)
	await _frames(Engine.physics_ticks_per_second)
	var cage = _game.world.rescue.cage("rivet")
	var face: Vector3 = cage.global_basis.z
	var into := Vector3(-face.x, 0.0, -face.z).normalized()
	var start: Vector3 = cage.global_position - into * 14.0
	start.y = _game.ctx.terrain.height(start.x, start.z) + BALL_Y
	_game.camera.snap(into)
	_game.player.reset_to(start, into * HIT_MPS)
	_game.player.body().global_position = start
	await _frames(int(Engine.physics_ticks_per_second * 2.0))
	_t.check("the ball bursts the cage", cage.spent and cage.find_child("Wreck", true, false) != null)


# Leaves the game as closing it does, and continues the run in a new one.
func _continue() -> Node:
	_game.flow.keep_now()
	_game.free()
	_rescued.clear()
	await _boot()
	var resumed: bool = _game.flow.resume_run()
	_t.check("the run is continued", resumed)
	await _frames(Engine.physics_ticks_per_second)
	return _game.world.rescue.cage("rivet")


func _highest(cage) -> float:
	var highest := -INF
	var wreck := cage.find_child("Wreck", true, false) as Node
	for piece: MeshInstance3D in wreck.find_children("*", "MeshInstance3D", true, false):
		var lift: float = piece.global_position.y - cage.global_position.y
		var hit: Dictionary = cage.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(piece.global_position + Vector3.UP * 0.3, piece.global_position + Vector3.DOWN * 30.0, 1))
		var over := 30.0 if hit.is_empty() else piece.global_position.y - (hit["position"] as Vector3).y
		highest = maxf(highest, minf(lift, over))
	return highest


func _run() -> void:
	await _smash()
	if T.plant_active("plant_forget"):
		_game.ctx.given.begin()
		_game.ctx.given.take("cage/rivet")
	var cage = await _continue()
	_t.check("after Continue the cage is still smashed", cage != null and cage.spent and cage.find_child("Wreck", true, false) != null)
	if cage != null and cage.find_child("Wreck", true, false) != null:
		_t.check("its pieces lie on the ground", _highest(cage) < DOWN_M, "highest %.2f m" % _highest(cage))
		_t.check("nothing of it is solid", cage.find_child("CageBars", true, false) == null)
		_t.eq("its story stays the one of a cage opened from outside", cage.story_way(), "rammed")
	_t.eq("and the rescue is not told again", _rescued, [])
	_game.free()
	_ran.append("smashed")

	await _smash()
	_game.ctx.given.begin()
	_game.ctx.given.take("cage/rivet")
	cage = await _continue()
	_t.check("an older save still loads with the cage opened", cage != null and cage.spent)
	if cage != null:
		var walls := cage.find_child("FreedWalls", true, false) as Node3D
		var frame := cage.find_child("CageFrame", true, false) as MeshInstance3D
		_t.check("and stands whole with its door open", cage.find_child("Wreck", true, false) == null
			and walls != null and walls.is_visible_in_tree() and frame != null and frame.is_visible_in_tree())
	_t.eq("without telling the rescue again", _rescued, [])
	_game.free()
	_ran.append("old save")

	_t.eq("every part ran to its end", _ran, ["smashed", "old save"])
	quit(_t.verdict())
