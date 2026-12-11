extends SceneTree

const ClassDef := preload("res://src/core/class_def.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Shifts := preload("res://src/core/shift_variants.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("monsoon_runoff_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	game.bot_driven = false
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.ctx.profile.earn("waking_stilled", 1.0)
	_t.check("A veteran can order the Monsoon Haul", game.sign_shift_contract("monsoon_haul").ok)
	_t.check("Dispatch launches", game.flow.launch_from_title(ClassDef.by_id("pylon_engineer")))
	game.flow.take_start_pick(0)
	var field = game.build.field
	var previous := Vector3.INF
	for stage in [3, 4]:
		game.flow.enter_stage(stage, Vector3.ZERO, false)
		for frame in 4:
			await physics_frame
		var caches: Array = game.world.activities.sites.filter(func(site): return site.row_id.begins_with("monsoon_"))
		_t.eq("Dig stage %d has one storm vault" % stage, caches.size(), 1)
		if caches.size() != 1:
			continue
		var site: Node3D = caches[0]
		var approach: Vector3 = site.to_global(Vector3.BACK * 5.0)
		var at: Vector3 = game.ctx.terrain.drop_point(approach.x, approach.z, 0.2)
		var side: Vector3 = site.to_global(Vector3.RIGHT * 12.0)
		var dry: Vector3 = game.ctx.terrain.drop_point(side.x, side.z, 0.2)
		_t.eq("Runoff is water on the approach", field.material_at(at).get("material"), "water")
		_t.check("The adjacent bank stays dry", field.material_at(dry).get("material") != "water")
		_t.check("Underground routes stay dry", field.material_at(at - Vector3.UP * 8.0).get("material") != "water")
		if previous.is_finite():
			_t.check("The previous park leaves no runoff", field.material_at(previous).get("material") != "water")
		previous = at
		var water := site.find_child("MonsoonRunoff", true, false) as MeshInstance3D
		_t.check("The physical water has a visible surface", water != null and water.is_visible_in_tree() and water.mesh != null)
		game.build.apply_element("arc", at, "test")
		_t.eq("The wet line conducts", field.zone_count(), 1)
		game.build.apply_element("heat", at, "test")
		_t.eq("Heat turns runoff into a lift", field.steam_cloud_count(), 1)
	Shifts.force([])
	game.flow.enter_stage(3, Vector3.ZERO, false)
	for frame in 4:
		await physics_frame
	_t.check("A dry shift has no wet vault", not game.world.activities.sites.any(func(site): return site.row_id.begins_with("monsoon_")))
	_t.check("There is no invisible channel from the previous shift", field.material_at(previous).get("material") != "water")
	Shifts.clear_force()
	game.free()
	await process_frame
	quit(_t.verdict())
