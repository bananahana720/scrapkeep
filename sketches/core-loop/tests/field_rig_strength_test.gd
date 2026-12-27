extends SceneTree

# The parts every park fits by itself step back as the run goes on: full strength in the first park, less in each
# park after it, and never nothing.

const ClassDef := preload("res://src/core/class_def.gd")
const Game := preload("res://src/game.gd")
const T := preload("res://tests/support/t.gd")

const SHOTS := 3

var _t := T.new("field_rig_strength_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	game.ctx.calm = true
	game.flow.launch_from_title(ClassDef.by_id("runner_gunner"))
	for tick in 6:
		await physics_frame
	var home: int = game.run.stage
	var dealt := []
	for park in [1, 2, 3, 6]:
		game.run.stage = park
		dealt.append(_volley(game))
	game.run.stage = home
	_t.check("The fitted parts hit in the first park", dealt[0] > 10.0, "dealt %.1f" % dealt[0])
	_t.near("half as hard in the second park", dealt[1] / dealt[0], 0.5, 0.001)
	_t.near("a quarter as hard in the third park", dealt[2] / dealt[0], 0.25, 0.001)
	_t.near("and no weaker after that", dealt[3] / dealt[0], 0.25, 0.001)
	game.free()
	await process_frame
	quit(_t.verdict())


# The same dash and the same shots into the same machines, with the parts freshly fitted and cold.
func _volley(game) -> float:
	var rig = game.build.field_rig
	rig.select_recipe("standard_1")
	var at: Vector3 = game.player.shown_position()
	var foes := []
	for i in 3:
		var foe = game.combat.spawn_enemy("chaser", at + Vector3(6.0, 0.0, 2.0 * i - 2.0))
		foe.max_hp = 100000.0
		foe.hp = foe.max_hp
		foe.set_physics_process(false)
		foes.append(foe)
	game.combat.spatial_hash.rebuild(foes)
	game.events.dashed.emit(Vector3.RIGHT)
	for shot in SHOTS:
		game.events.shot_fired.emit("test", at, at + Vector3.RIGHT)
	var dealt := 0.0
	for foe in foes:
		dealt += foe.max_hp - foe.hp
		foe.free()
	return dealt
