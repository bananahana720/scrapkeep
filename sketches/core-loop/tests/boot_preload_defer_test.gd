extends SceneTree

# Verifies Deliverable 1 (boot preload deferral): off-world sceneries, BakeWarm, and CampHub
# stay off the title path until needed, hook lazily on world entry without duplicate handlers,
# and tear down cleanly without keeping ctx or terrain alive.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

var _t := T.new("boot_preload_defer_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var src := FileAccess.get_file_as_string("res://src/game.gd")
	for deferred_path in [
		"res://src/presentation/spillway_scenery.gd",
		"res://src/presentation/dig_scenery.gd",
		"res://src/presentation/highdraft_scenery.gd",
		"res://src/presentation/bake_warm.gd",
		"res://src/core/sitting_notes.gd",
		"res://src/core/frame_log.gd",
	]:
		_t.check("game.gd does not statically preload %s" % deferred_path.get_file(),
			not src.contains('preload("%s")' % deferred_path))

	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	game.ground_behind_menu = false
	root.add_child(game)
	await process_frame
	game.player.source = Intent.Scripted.new()

	var terrain = game.ctx.terrain
	var stage_built_w1: int = terrain.stage_built.get_connections().size()
	var w1_scripts := _connection_scripts(terrain.stage_built)
	_t.check("SpillwayScenery hooks for initial World 1", w1_scripts.has("res://src/presentation/spillway_scenery.gd"), str(w1_scripts))
	_t.check("DigScenery stays off World 1 boot", not w1_scripts.has("res://src/presentation/dig_scenery.gd"), str(w1_scripts))
	var stage_entered_w1 := _connection_scripts(game.events.stage_entered)
	_t.check("HighdraftScenery stays off World 1 boot", not stage_entered_w1.has("res://src/presentation/highdraft_scenery.gd"), str(stage_entered_w1))
	_t.check("CampHub stays off run boot path", game.get_node_or_null("CampHub") == null)
	_t.check("Workshop loads for run path", game.get_node_or_null("Workshop") != null)
	_t.check("BakeWarm stays off title path", game.get_node_or_null("BakeWarm") == null)

	game.flow.press_start()
	game.flow.choose_class(0)
	for _i in 4:
		await physics_frame
	_t.check("CampHub stays unloaded during a stage-1 run", game.get_node_or_null("CampHub") == null)

	game.events.world_entered.emit(2)
	var w2_scripts := _connection_scripts(terrain.stage_built)
	_t.check("DigScenery hooks lazily on World 2 entry", w2_scripts.has("res://src/presentation/dig_scenery.gd"), str(w2_scripts))
	var stage_entered_w2 := _connection_scripts(game.events.stage_entered)
	_t.check("HighdraftScenery still stays off on World 2", not stage_entered_w2.has("res://src/presentation/highdraft_scenery.gd"), str(stage_entered_w2))
	var after_w2: int = terrain.stage_built.get_connections().size()
	game.events.world_entered.emit(2)
	_t.eq("repeated World 2 entry does not duplicate handlers", terrain.stage_built.get_connections().size(), after_w2)
	_t.check("DigScenery adds a stage_built handler", after_w2 > stage_built_w1, "%d -> %d" % [stage_built_w1, after_w2])

	var stage_entered_before_w3: int = game.events.stage_entered.get_connections().size()
	game.events.world_entered.emit(3)
	var stage_entered_w3 := _connection_scripts(game.events.stage_entered)
	_t.check("HighdraftScenery hooks lazily on World 3 entry", stage_entered_w3.has("res://src/presentation/highdraft_scenery.gd"), str(stage_entered_w3))
	var stage_entered_after_w3: int = game.events.stage_entered.get_connections().size()
	_t.check("HighdraftScenery adds a stage_entered handler", stage_entered_after_w3 > stage_entered_before_w3,
		"%d -> %d" % [stage_entered_before_w3, stage_entered_after_w3])
	game.events.world_entered.emit(3)
	_t.eq("repeated World 3 entry does not duplicate handlers", game.events.stage_entered.get_connections().size(), stage_entered_after_w3)

	var hub = game.camp_hub
	_t.check("CampHub loads on demand when accessed", hub != null and game.get_node_or_null("CampHub") != null)

	var spillway := load("res://src/presentation/spillway_scenery.gd") as Script
	game.set_motion_statics(true)
	_t.near("set_motion_statics(true) calms water flow", float(spillway.get("flow_scale")), 0.35, 0.01)
	game.set_motion_statics(false)
	_t.near("set_motion_statics(false) restores water flow", float(spillway.get("flow_scale")), 1.0, 0.01)
	var highdraft := load("res://src/presentation/highdraft_scenery.gd") as Script
	highdraft.call("reset_for_tests")

	var ctx_ref: WeakRef = weakref(game.ctx)
	var terrain_ref: WeakRef = weakref(terrain)
	terrain = null
	hub = null
	game.free()
	await process_frame
	_t.check("freed game releases context", ctx_ref.get_ref() == null)
	_t.check("freed game releases terrain", terrain_ref.get_ref() == null)
	quit(_t.verdict())


func _connection_scripts(sig: Signal) -> Array[String]:
	var out: Array[String] = []
	for conn in sig.get_connections():
		var target = conn["callable"].get_object()
		if target is Script:
			out.append((target as Script).resource_path)
		elif target is Object and target.get_script() is Script:
			out.append((target.get_script() as Script).resource_path)
	return out
