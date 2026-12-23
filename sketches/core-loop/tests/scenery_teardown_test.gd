extends SceneTree

# Rule (scrapkeep#494, run_save_interrupt exit leak): the scenery hooks' build-ahead handlers on the
# terrain's stage_built do not keep the game's context alive. The context owns the terrain, a
# RefCounted, so a handler bound to the context made a cycle that outlived every freed game and kept
# the scenery scripts' statics (thousands of graphics-preset WeakRefs) to exit. A run restart and a
# return to the title keep one handler a hook; a park pass begun ahead stops when its stage is freed
# and is gone with the game; a freed game frees its context and terrain. A mesh hidden by its layers is on
# a layer while its stage is hidden or it is thrown away, or the lamps that lit it are never told it is gone.
# Fixture: a live game on the park table; no check here is timed.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Terrain := preload("res://src/world/terrain.gd")
const StageReaper := preload("res://src/core/stage_reaper.gd")
const Scenery := preload("res://src/presentation/spillway_scenery.gd")

var _t := T.new("scenery_teardown_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	game.ground_behind_menu = false
	root.add_child(game)
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	for i in 5:
		await physics_frame
	var terrain = game.ctx.terrain
	var handlers: int = terrain.stage_built.get_connections().size()
	game.flow.new_run()
	for i in 5:
		await physics_frame
	game.flow.show_title()
	game.flow.press_start()
	game.flow.choose_class(0)
	for i in 5:
		await physics_frame
	_t.check("a restart and a return to the title keep the terrain's handlers", terrain.stage_built.get_connections().size() == handlers,
		"%d then %d" % [handlers, terrain.stage_built.get_connections().size()])

	# Two passes begun ahead step; the Reaper then takes one's stage, and only the other steps on.
	var reaped := _begin_pass(game, terrain)
	var kept := _begin_pass(game, terrain)
	for i in 2:
		await process_frame
	var phase: int = reaped.pass_._phase
	var kept_phase: int = kept.pass_._phase
	# The layers each mesh is on in the moment it leaves sight: that is when its lamps are told.
	var left := {}
	var hidden := MeshInstance3D.new()
	hidden.layers = 0
	reaped.root.add_child(hidden)
	hidden.visibility_changed.connect(func() -> void: left["freed stage"] = hidden.layers)
	Terrain.Reaper.take(reaped.root)
	var parked := Terrain.StageRoot.new()
	var waiting := MeshInstance3D.new()
	waiting.layers = 0
	parked.add_child(waiting)
	game.add_child(parked)
	waiting.visibility_changed.connect(func() -> void:
		if not waiting.is_visible_in_tree():
			left["parked stage"] = waiting.layers)
	parked.park(true)
	var while_parked := waiting.layers
	parked.park(false)
	var pile := Node3D.new()
	var buried := MeshInstance3D.new()
	buried.layers = 0
	pile.add_child(buried)
	game.add_child(pile)
	buried.tree_exiting.connect(func() -> void: left["thrown away"] = buried.layers)
	StageReaper.take(game, [pile])
	_t.check("a mesh on no layer is on one as its stage is hidden to be freed", left.get("freed stage", 0) != 0, str(left))
	_t.check("and as its stage is parked", left.get("parked stage", 0) != 0, str(left))
	_t.check("and as it is thrown away on its own", left.get("thrown away", 0) != 0, str(left))
	_t.check("a parked stage's mesh is off its layers again, parked and back", while_parked == 0 and waiting.layers == 0,
		"%d, then %d" % [while_parked, waiting.layers])
	parked.free()
	for i in 3:
		await process_frame
	_t.check("a pass begun ahead stops when its stage is freed", phase > 0 and reaped.pass_._phase == phase and kept.pass_._phase > kept_phase,
		"taken: phase %d then %d; kept: phase %d then %d" % [phase, reaped.pass_._phase, kept_phase, kept.pass_._phase])
	for i in 120:
		if not is_instance_valid(reaped.root):
			break
		await process_frame
	_t.check("the stage owner finishes freeing the retired scenery", not is_instance_valid(reaped.root))
	kept.root.free()

	var running := _begin_pass(game, terrain)
	var pass_ref: WeakRef = weakref(running.pass_)
	running.clear()
	var ctx_ref: WeakRef = weakref(game.ctx)
	var terrain_ref: WeakRef = weakref(terrain)
	terrain = null
	game.free()
	await process_frame
	_t.check("a pass begun ahead is gone with the game", pass_ref.get_ref() == null)
	_t.check("a freed game frees its context", ctx_ref.get_ref() == null)
	_t.check("a freed game frees its terrain", terrain_ref.get_ref() == null)
	quit(_t.verdict())


# A park pass begun ahead (ParkBuild) on a stage root of the game's stage-1 map, left running.
func _begin_pass(game, terrain) -> Dictionary:
	var stage_root := Node3D.new()
	game.add_child(stage_root)
	var pass_ = Scenery.ParkPass.new(stage_root, terrain.map_for(1), terrain.ground_callable(1), 1)
	var step := Scenery.ParkBuild.new()
	step.name = "ParkBuild"
	step.pass_ = pass_
	pass_.scenery.add_child(step)
	return {"root": stage_root, "pass_": pass_}
