# smoke: solo fixed-fps=90 timeout=180s
extends SceneTree

const Game := preload("res://src/game.gd")
const Ground := preload("res://src/presentation/dam_ground.gd")
const Intent := preload("res://src/movement/intent.gd")
const Winch := preload("res://src/presentation/dam_winch.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("dam_water_height_test")


func _initialize() -> void:
	_run.call_deferred()


# The rig answers how high the drawn water stands, for a lens that must stay above it: the still water while it lies
# in the yard, the river only where it has already come.
func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await physics_frame
	await physics_frame
	var hz := Engine.physics_ticks_per_second
	var rig = game.ctx.terrain.park_rows(1).landmark.get_node("DamRig")
	var w = game.flow.warden
	var d = w.mount_driver
	if not w.has_node("GateWinch"):
		var winch := Winch.new()
		w.add_child(winch)
		d.bind_winch(winch)
		winch.build(w)
	var hollow := Vector3(0, 0, 540)
	var upstream := Vector3(0, 0, 600)
	game.player.reset_to(game.ctx.terrain.drop_point(0, 500, 1.05))
	game.ctx.spawner.strike(w, "ram", 1.0)
	for tick in hz:
		await physics_frame
	t.eq("no water before the first piece falls", rig.water_height(hollow), -INF)
	d.count.lose_chunk()
	for tick in 3:
		await physics_frame
	t.eq("the still water has one height", [rig.water_height(hollow), rig.water_height(Vector3(12, 5, 536))], [Ground.LEVEL, Ground.LEVEL])
	t.eq("none on the ground beside it", [rig.water_height(Vector3(0, 0, 572)), rig.water_height(Vector3(38, 0, 540))], [-INF, -INF])
	var low := 0
	for x in range(-40, 42, 4):
		for z in range(478, 602, 4):
			var stands: float = rig.water_height(Vector3(x, 0, z))
			low += int(stands > -INF and stands <= game.ctx.terrain.height(x, z))
	t.eq("it stands above the ground wherever it is", low, 0)
	game.flow.unseal()
	await physics_frame
	t.eq("no river before the gates swing", rig.water_height(upstream), -INF)
	for tick in hz * 3:
		await physics_frame
	t.check("the river runs through the open gates", absf(rig.water_height(Vector3(0, 0, 581)) - 0.1) < 0.05, str(rig.water_height(Vector3(0, 0, 581))))
	t.check("and climbs the face", rig.water_height(upstream) > 8.0, str(rig.water_height(upstream)))
	t.eq("none beside its banks", rig.water_height(Vector3(60, 0, 590)), -INF)
	rig.reset_gates()
	t.eq("none once it has run off", rig.water_height(upstream), -INF)
	game.free()
	quit(t.verdict())
