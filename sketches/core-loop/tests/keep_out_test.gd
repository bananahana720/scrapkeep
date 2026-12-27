extends SceneTree

# PLANT --plant-open -> [90 Hz: whoever walks in stops at the edge]
# PLANT --plant-follows -> [the packs of the Kilns stay out of the foot of a bottle, with the ball in it]

# Round places no pack walks into (world/keep_out.gd), first with stand-ins, then with real chasers after a ball in a kiln.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const KeepOut := preload("res://src/world/keep_out.gd")
const T := preload("res://tests/support/t.gd")
const PLACE := {"id": "a", "at": Vector2(10, 0), "radius_m": 13.0}
const STAGE := 7
const FOOT := Vector3(58, 0, 40)
const SECONDS := 6
var t := T.new("keep_out_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for rate: int in [60, 90, 120]:
		_edge(rate)
	_empty_and_boundary()
	await _kilns()
	quit(t.verdict())


func _empty_and_boundary() -> void:
	var keeper := KeepOut.new()
	root.add_child(keeper)
	keeper.set_physics_process(false)
	keeper.setup([PLACE])
	t.check("setup preserves disabled physics_process", not keeper.is_physics_processing())
	keeper.setup([])
	t.check("empty setup preserves disabled physics_process", not keeper.is_physics_processing())
	var at_center := _unit(Vector3(10.0, 0.0, 0.0))
	var at_edge := _unit(Vector3(23.0, 0.0, 0.0))
	var dt := 1.0 / Engine.physics_ticks_per_second
	keeper._physics_process(dt)
	t.check("empty rows leave units inside alone", at_center.global_position == Vector3(10.0, 0.0, 0.0))
	keeper.setup([PLACE])
	keeper._physics_process(dt)
	t.check("a unit right on the radius boundary is left alone", at_edge.global_position == Vector3(23.0, 0.0, 0.0))
	t.check("a unit at the centre is pushed out along +Z",
		is_equal_approx(at_center.global_position.x, 10.0) and is_equal_approx(at_center.global_position.z, KeepOut.OUT_MPS * dt),
		str(at_center.global_position))
	for node in [at_center, at_edge, keeper]:
		node.free()


func _unit(at: Vector3) -> Node3D:
	var unit := Node3D.new()
	root.add_child(unit)
	unit.global_position = at
	unit.add_to_group("enemy")
	return unit


func _edge(rate: int) -> void:
	var keeper := KeepOut.new()
	root.add_child(keeper)
	keeper.set_physics_process(false)
	keeper.setup([] if T.plant_active("--plant-open") else [PLACE])
	var walker := _unit(Vector3(-10, 3, 0))
	var outside := _unit(Vector3(10, 0, 14))
	var thrown := _unit(Vector3(12, 0, 0))
	var nearest := INF
	var fastest := 0.0
	for i in 3 * rate:
		walker.global_position.x += 12.0 / rate
		var before := thrown.global_position
		keeper._physics_process(1.0 / rate)
		nearest = minf(nearest, 10.0 - walker.global_position.x)
		fastest = maxf(fastest, before.distance_to(thrown.global_position) * rate)
	t.check("%d Hz: whoever walks in stops at the edge" % rate, nearest > 12.9, "%.1f m from the middle" % nearest)
	t.check("%d Hz: whoever was thrown in is brought out, not faster than a pack runs" % rate,
		thrown.global_position.distance_to(Vector3(10, 0, 0)) > 12.9 and fastest < 21.0, "%.1f m/s" % fastest)
	t.check("%d Hz: whoever stands outside is left alone" % rate, outside.global_position == Vector3(10, 0, 14))
	for node in [walker, outside, thrown, keeper]:
		node.free()


func _kilns() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "beyond"
	root.add_child(game)
	await process_frame
	Harness.boot(game)
	await physics_frame
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	await physics_frame
	var foot := Vector3(FOOT.x, game.world.terrain.height(FOOT.x, FOOT.z) + 1.5, FOOT.z)
	var keepers: Array = game.world.heat_works.get_children().filter(func(n: Node) -> bool: return n is KeepOut)
	t.check("the Kilns have three such places", keepers.size() == 1 and keepers[0].rows.size() == 3)
	if T.plant_active("--plant-follows"):
		keepers[0].setup([])
	game.player.set_frozen(false)
	var pack: Array[Node3D] = []
	for i in 4:
		pack.append(game.combat.spawn_enemy("chaser", foot + Vector3(-6.0 + 4.0 * i, 0.5, -24.0)))
	var nearest := INF
	for i in SECONDS * Engine.physics_ticks_per_second:
		game.player.reset_to(foot, Vector3.ZERO)
		game.run.hp = game.run.max_hp
		await physics_frame
		for unit in pack:
			if is_instance_valid(unit):
				var off := Vector2(unit.global_position.x - foot.x, unit.global_position.z - foot.z).length()
				nearest = minf(nearest, off)
	t.check("they do come for the ball", nearest < 22.0, "%.1f m" % nearest)
	t.check("the packs of the Kilns stay out of the foot of a bottle, with the ball in it", nearest > 12.5, "%.1f m" % nearest)
	game.free()
