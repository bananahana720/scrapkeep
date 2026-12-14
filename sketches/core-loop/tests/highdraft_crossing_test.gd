extends SceneTree
# smoke: timeout=360s

# Drive the lookout with ordinary forward input. Detect a filled gap, a ball
# slipping below a landing, and a collision that kills forward speed.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("highdraft_crossing_test")
var game
var source := Intent.Scripted.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	game.ground_behind_menu = false
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = source
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(5, Vector3.ZERO, false)
	var terrain = game.ctx.terrain
	for i in 3000:
		if terrain.rows_ready(5) and terrain.is_ready(5) and game.flow.state_name() == "stage":
			break
		await process_frame
	for i in 30:
		await physics_frame
	t.eq("stage 5 rides the islands", terrain.map().title, "park_islands")
	for z in [-591, -533, -478]:
		t.check("open gap at %d with a lower run" % z, _open_gap(z))
	for approach in [Vector2(-1.5, 9), Vector2(0, 14), Vector2(1.5, 21)]:
		var ride := await _roll(approach.x, approach.y, true)
		t.check("all jumps and landings at %.0f m/s" % approach.y, ride.gaps == 7 and ride.landings == 7, str(ride))
		t.check("the bank turns the ball back toward the chute", ride.returning, str(ride))
		t.check("carries speed beyond the bank", ride.clear and ride.slowest > 15.0, str(ride))
	var under := await _roll(0, 14, false)
	t.check("a missed jump rolls out under the islands", under.clear and under.slowest > 10.0, str(under))
	var low := Vector3(10, game.ctx.terrain.floor_height(10, -460) + 1.1, -460)
	var keel := await _drive(low, Vector3.BACK * 14.0, -374.0)
	t.check("the recovery path passes under the deepest part of the bend", keel.clear and keel.slowest > 10.0, str(keel))
	# Short arcs that meet the leading edge at ball height. The ball may glance
	# sideways into the lower line but must never be thrown back at the launch.
	for lip in [Vector3(0, 236.3, -599.45), Vector3(0, 225, -540.47), Vector3(-3, 215.1, -483.8)]:
		var speed := 16.5 if lip.z < -580 else 16.0
		var glance := await _drive(lip, Vector3(0, speed * 0.235, speed), lip.z + 35.0)
		t.check("short jump from %s keeps moving forward" % lip, glance.clear and glance.slowest > 5.0, str(glance))
	var wall := StaticBody3D.new()
	wall.collision_layer = 0
	wall.set_collision_layer_value(ParkRecipes.WORLD_LAYER, true)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(12, 30, 2)
	wall.add_child(shape)
	root.add_child(wall)
	wall.global_position = Vector3(0, 230, -591)
	await physics_frame
	t.check("a planted wall closes the gap", not _open_gap(-591))
	var blocked := await _roll(0, 14, true)
	t.check("the speed check catches the wall", not blocked.clear and blocked.slowest < 10.0, str(blocked))
	wall.free()
	game.free()
	quit(t.verdict())


func _open_gap(z: float) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(0, 255, z), Vector3(0, 180, z), 1 << (ParkRecipes.WORLD_LAYER - 1))
	var space: PhysicsDirectSpaceState3D = game.player.body().get_world_3d().direct_space_state
	var hit := space.intersect_ray(ray)
	return not hit.is_empty() and hit.position.y < (204.0 if z > -500.0 else 212.0)


func _roll(x: float, speed: float, upper: bool) -> Dictionary:
	var start := -642.0 if upper else -595.0
	var y: float = game.ctx.terrain.floor_height(x, start)
	return await _drive(Vector3(x, y + 1.1, start), Vector3.BACK * speed, -332.0)


func _drive(at: Vector3, velocity: Vector3, finish_z: float) -> Dictionary:
	var player = game.player
	player.reset_to(at, velocity)
	source.hold = {"move": Vector2(0, 0.8)}
	var ride := {"clear": false, "slowest": INF, "gaps": 0, "landings": 0, "returning": false}
	for tick in Engine.physics_ticks_per_second * 24:
		game.camera.yaw = PI
		player.grant_immunity(1.0)
		await physics_frame
		var p: Vector3 = player.shown_position()
		if p.z < -605.0 or tick < 3:
			continue
		ride.slowest = minf(ride.slowest, player.planar_velocity().z)
		if ride.slowest < 5.0:
			break
		if not player.state.grounded:
			if absf(p.z + 591.0) < 1.0 and p.y > 230.0:
				ride.gaps |= 1
			if absf(p.z + 533.0) < 1.0 and p.y > 220.0:
				ride.gaps |= 2
			if absf(p.z + 478.0) < 1.0 and p.y > 211.0:
				ride.gaps |= 4
		elif absf(p.z + 562.0) < 4.0 and p.y > 223.0:
			ride.landings |= 1
		elif absf(p.z + 505.0) < 4.0 and p.y > 213.0:
			ride.landings |= 2
		elif absf(p.z + 414.0) < 5.0 and p.y > 200.0 and p.x > 4.0:
			ride.landings |= 4
		if absf(p.z + 381.0) < 5.0 and p.x > 3.0 and player.planar_velocity().x < 0.0:
			ride.returning = true
		if p.z >= finish_z:
			ride.clear = true
			break
	source.hold = {}
	return ride
