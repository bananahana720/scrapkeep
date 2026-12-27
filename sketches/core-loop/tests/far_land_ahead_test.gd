extends SceneTree
# smoke: fixed-fps=60 timeout=300s
# The far land of the next park stands up behind the fight in this one.
# - It comes piece by piece and in no one's way: no picture gets more than one piece past its share.
# - It takes its sun and air only from the park it belongs to, when the ball comes there, and there is one of it.
# - The picture that covers the way waits until it stands.
# PLANT --plant-no-land-ahead -> [the next park's far land stands before the ball comes]
# PLANT --plant-nobody-waits -> [the picture waits for land that is not up]

const Game := preload("res://src/game.gd")
const FarLand := preload("res://src/presentation/far_land.gd")
const BuildBudget := preload("res://src/core/build_budget.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("far_land_ahead_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if _t.refused:
		return
	var g := Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	while g.flow == null:
		await process_frame
	g.ctx.calm = true
	g.player.source = Intent.Scripted.new()
	g.launch_straight()
	await process_frame
	g.ctx.terrain.prepare(2)
	while not g.ctx.terrain.is_ready(2):
		await process_frame
	var stage: Node3D = g.ctx.terrain.geometry_root(2)
	if T.plant_active("--plant-no-land-ahead"):
		stage.get_node(FarLand.NAME).free()
	var land := stage.get_node_or_null(FarLand.NAME)
	var grew := 0
	# Others have used up nearly all of the share in every picture, so that a fast computer has no time for a second piece.
	for i in 1200:
		if land == null or land.is_ready():
			break
		BuildBudget.record(FarLand.EARLY_USEC - 1 - BuildBudget.spent_usec())
		var before: int = land.get_child_count()
		await process_frame
		grew = maxi(grew, land.get_child_count() - before)
	_t.check("the next park's far land stands before the ball comes", g.run.stage == 1 and land != null and land.is_ready() and not stage.visible)
	if land == null or not land.is_ready():
		g.free()
		quit(_t.verdict())
		return
	_t.check("it came piece by piece", grew > 0 and grew < land.get_child_count(), "%d of %d at once" % [grew, land.get_child_count()])
	var sky := (land.get_node("Sky") as MeshInstance3D).material_override as ShaderMaterial
	_t.check("it has no sun yet", sky.get_shader_parameter("sun_way") == null)
	g.flow.enter_stage(2, Vector3.ZERO, false)
	await process_frame
	_t.check("the same land is there when the ball comes, and only one", stage.visible and stage.find_children("%s*" % FarLand.NAME, "", false, false) == [land])
	_t.check("now it has this park's sun", sky.get_shader_parameter("sun_way") != null)
	_t.check("nothing is left to wait for", g.far_land_stands())
	land.free()
	FarLand.stand(stage, "park_flume", g.ctx.terrain.environment)
	var here := func() -> bool: return true if T.plant_active("--plant-nobody-waits") else g.far_land_stands()
	_t.check("the picture waits for land that is not up", not here.call())
	stage.get_node(FarLand.NAME).finish()
	_t.check("and opens when it is", g.far_land_stands())
	g.free()
	quit(_t.verdict())
