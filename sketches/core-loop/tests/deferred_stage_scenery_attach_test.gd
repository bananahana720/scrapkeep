# smoke: solo timeout=180s
extends SceneTree
# guards: src/presentation/highdraft_scenery.gd _valley _keepouts
# guards: src/presentation/highdraft_skyline.gd _banks

# Guards against stage_entered handlers assuming deferred scenery, contraptions,
# or ParkRows already exist when stage_entered fires under worker_builds().

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")
const Spillway := preload("res://src/presentation/spillway_scenery.gd")
const Highdraft := preload("res://src/presentation/highdraft_scenery.gd")
const GLAZE := preload("res://assets/park/spillway_glaze.tres")

var _t := T.new("deferred_stage_scenery_attach_test")


class DeferredRows extends Node3D:
	signal built
	var _ready_now := false

	func is_ready() -> bool:
		return _ready_now


class MockIsleRig extends Node3D:
	var carried: Array[Node] = []
	var landmark := Node3D.new()

	func _init() -> void:
		add_child(landmark)

	func carry_at_tip(view: Node) -> void:
		carried.append(view)
		add_child(view)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	await process_frame
	await process_frame
	game.ctx.calm = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	await physics_frame
	var terrain = game.ctx.terrain

	# 1. Stage 1 (park_dam): WorldFx attaches to deferred SurfaceWater built by SpillwayScenery.
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	var stage1_root: Node3D = terrain.geometry_root(1)
	await _wait_stage_build(game, stage1_root, 1)
	await process_frame
	await process_frame
	_t.check("WorldFx attaches to deferred Stage 1 SurfaceWater",
		stage1_root.get_node_or_null("SurfaceWater") != null and WorldFx.current != null and WorldFx.current.has_shallows(),
		"water=%s shallows=%s" % [stage1_root.get_node_or_null("SurfaceWater") != null, WorldFx.current.has_shallows() if WorldFx.current != null else false])

	# 2. Stage 2 (park_flume): WorldFx attaches to deferred SurfaceWater AND SpillwayRunoff dresses deferred siphon_glaze.
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await physics_frame
	var stage2_root: Node3D = terrain.geometry_root(2)
	await _wait_stage_build(game, stage2_root, 2)
	await process_frame
	await process_frame
	_t.check("WorldFx attaches to deferred Stage 2 SurfaceWater",
		stage2_root.get_node_or_null("SurfaceWater") != null and WorldFx.current != null and WorldFx.current.has_shallows(),
		"water=%s shallows=%s" % [stage2_root.get_node_or_null("SurfaceWater") != null, WorldFx.current.has_shallows() if WorldFx.current != null else false])
	var works2 = game.world.contraptions.get(2)
	var band: MeshInstance3D = works2.get_node_or_null("GlazeSheen") if works2 != null else null
	_t.check("SpillwayRunoff dresses deferred GlazeSheen once contraption builds",
		band != null and band.material_override == GLAZE and band.get_instance_shader_parameter(&"extent") is Vector3,
		"band=%s mat_ok=%s" % [band != null, band != null and band.material_override == GLAZE])

	# 3. SpillwayScenery: rows dressed by ensure_near() before SurfaceWater exists still receive water reflections.
	var mock_stage := Node3D.new()
	mock_stage.name = "MockSpillwayStage"
	root.add_child(mock_stage)
	var mock_rows := Node3D.new()
	mock_rows.name = "ParkRows"
	mock_stage.add_child(mock_rows)
	var deck_row := Node3D.new()
	deck_row.name = "Park_apron_kicker"
	deck_row.position = Vector3(-20.0, -1.0, 460.0)
	deck_row.set_meta("park_recipe", "dam_apron_kicker")
	var deck_view := MeshInstance3D.new()
	deck_view.name = "Deck"
	var box := BoxMesh.new()
	box.size = Vector3(12.0, 1.0, 16.0)
	var mat := StandardMaterial3D.new()
	mat.resource_name = "enamel"
	box.surface_set_material(0, mat)
	deck_view.mesh = box
	deck_row.add_child(deck_view)
	mock_rows.add_child(deck_row)
	var pass_ = Spillway.ParkPass.new(mock_stage, terrain.map_for(1), terrain.ground_callable(1), 1)
	pass_.ensure_near(Vector2(-20.0, 460.0), 180.0)
	pass_.step(false)
	var wb = deck_view.get_instance_shader_parameter(&"water_bounds")
	_t.check("SpillwayScenery reflects SurfaceWater onto rows dressed by ensure_near",
		mock_stage.get_node_or_null("SurfaceWater") != null and wb is Vector4,
		"water=%s water_bounds=%s" % [mock_stage.get_node_or_null("SurfaceWater") != null, str(wb)])
	pass_.drop_loads()
	mock_stage.free()

	# 4. HighdraftScenery: IsleCrown attaches to IsleRig when ParkRows finishes after stage_entered.
	var hd_stage := Node3D.new()
	hd_stage.name = "MockHighdraftStage"
	root.add_child(hd_stage)
	var hd_rows := DeferredRows.new()
	hd_rows.name = "ParkRows"
	hd_stage.add_child(hd_rows)
	var map5 = terrain.map_for(5)
	Highdraft.build_park(hd_stage, map5, null, terrain.ground_callable(5), null)
	var rig := MockIsleRig.new()
	rig.name = "IsleRig"
	hd_rows.add_child(rig)
	hd_rows._ready_now = true
	hd_rows.built.emit()
	_t.check("HighdraftScenery attaches IsleCrown when ParkRows builds IsleRig after stage_entered",
		rig.landmark.get_node_or_null("IsleCrown") != null,
		"crown=%s" % [rig.landmark.get_node_or_null("IsleCrown") != null])
	hd_stage.free()

	game.queue_free()
	await physics_frame
	quit(_t.verdict())


func _wait_stage_build(game, stage_root: Node3D, stage: int) -> void:
	for _i in 240:
		var scenery_done := Spillway.is_park_built(stage_root)
		var c = game.world.contraptions.get(stage)
		var contraptions_done: bool = c == null or c.is_built()
		if scenery_done and contraptions_done:
			return
		await process_frame
