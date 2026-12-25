extends SceneTree
# smoke: timeout=300s fixed-fps=90
# No machine is sent for into something solid, and one that a walk by calculation left in it is taken out unseen before the
# ball is there. One that turns solid in the step in which it moved three metres is not read as fast. In a booted game.
# PLANT --plant-blind -> [form: a chaser sent for into it stands beside it]
# PLANT --plant-snap-turn -> [90 Hz a rogue_skip with the ball behind it turns no faster than its limit]
# PLANT --plant-fast -> [moved 3 m in the step in which it turned middle: read as standing]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Footing := preload("res://src/combat/footing.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const SolidGround := preload("res://src/combat/solid_ground.gd")
const Rogue := preload("res://src/combat/rogue.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 4
const BLOCK := Vector3(9.0, 12.0, 9.0)

var t: T
var game
var ground: Callable


func _initialize() -> void:
	_run.call_deferred()


func _on_ground(x: float, z: float, over: float) -> Vector3:
	return Vector3(x, float(ground.call(x, z)) + over, z)


func _space() -> PhysicsDirectSpaceState3D:
	return root.get_world_3d().direct_space_state


func _boot() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	game.ground_behind_menu = false
	root.add_child(game)
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.flow.force_warden = false
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(0)
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	var terrain = game.ctx.terrain
	for i in 3000:
		if terrain.rows_ready(STAGE) and terrain.is_ready(STAGE) and game.flow.state_name() == "stage":
			break
		await process_frame
	ground = game.combat.ground.height
	for i in 60:
		await physics_frame


# Level, dry and empty for `room` metres around.
func _open_ground(from: Vector3, near: float, far: float, room: float) -> Vector3:
	for ring: int in range(int(near / 6.0), int(far / 6.0)):
		for i in 24:
			var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 24.0)
			var at := _on_ground(from.x + way.x * ring * 6.0, from.z + way.z * ring * 6.0, 1.0)
			if _open(at, room):
				return at
	return Vector3.INF


func _open(at: Vector3, room: float) -> bool:
	for ring: float in [0.0, 0.5, 1.0]:
		for i in 8:
			var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 8.0) * ring * room
			var spot := _on_ground(at.x + way.x, at.z + way.z, 1.0)
			if absf(spot.y - at.y) > 2.0 or game.combat.ground.on_water(spot):
				return false
	var query := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(room * 2.0, 8.0, room * 2.0)
	query.shape = box
	query.transform.origin = at + Vector3.UP * 7.0
	query.collision_mask = 1
	return _space().intersect_shape(query, 1).is_empty()


func _block(at: Vector3, size: Vector3, meshed: bool) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	shape.shape = mesh.create_trimesh_shape()
	if not meshed:
		shape.shape = BoxShape3D.new()
		shape.shape.size = size
	body.add_child(shape)
	root.add_child(body)
	body.global_position = at
	return body


func _inside(at: Vector3) -> bool:
	return SolidGround.iron_round(_space(), at).is_valid()


func _tells_inside(at: Vector3) -> void:
	for meshed: bool in [false, true]:
		var what := "a mesh" if meshed else "a closed form"
		var body := _block(at, BLOCK, meshed)
		await physics_frame
		await physics_frame
		t.check("%s: its middle is in it" % what, _inside(at))
		t.check("%s: beside, above and under it is not" % what, not _inside(at + Vector3.RIGHT * 6.0) and not _inside(at + Vector3.UP * 7.0)
			and not _inside(at + Vector3.DOWN * 6.5))
		body.free()
		await physics_frame


func _spawns(at: Vector3) -> void:
	for meshed: bool in [false, true]:
		var body := _block(at, BLOCK, meshed)
		await physics_frame
		await physics_frame
		var what := "mesh" if meshed else "form"
		for kind: String in ["chaser", "lobber", "plated_brute"]:
			var unit: Node3D = game.combat.spawn_enemy(kind, at)
			var gap := Vector2(unit.global_position.x - at.x, unit.global_position.z - at.z).length()
			t.check("%s: a %s sent for into it stands beside it" % [what, kind], not _inside(unit.global_position) and gap > 4.0 and gap < 21.0,
				"%.1f m off" % gap)
			unit.withdraw()
		for row: Array in [["winch_drone"], ["burrower"], ["warden"], ["dispatcher", at]]:
			var unit: Node3D = game.combat.spawn_enemy(row[0], at, "", row[1] if row.size() > 1 else Vector3.INF)
			var ruled := unit.global_position
			unit.withdraw()
			var planted := SolidGround.test_blind
			SolidGround.test_blind = true
			unit = game.combat.spawn_enemy(row[0], at, "", row[1] if row.size() > 1 else Vector3.INF)
			SolidGround.test_blind = planted
			t.check("%s: left alone: %s" % [what, row[0]], ruled.distance_to(unit.global_position) < 0.05)
			unit.withdraw()
		body.free()
		await physics_frame


# A machine that stands in a block 60 m from the ball, in the tier that moves by calculation.
func _walks_in(at: Vector3, looked_at: bool) -> void:
	var eye := Camera3D.new()
	root.add_child(eye)
	# From overhead no place beside the block is hidden by it.
	eye.global_position = at + Vector3(0.0, 60.0, 1.0)
	eye.look_at(at if looked_at else at + Vector3(0.0, 60.0, 900.0))
	eye.make_current()
	var unit: Node3D = game.combat.spawn_enemy("lobber", at + Vector3.UP * 0.5)
	unit.hp -= 1.0
	var health: float = unit.hp
	unit.set_physics_process(false)
	# The game looks at the tiers once more after a spawn.
	for i in 5:
		await physics_frame
	unit.set_lod_tier(EnemyBase.LodTier.MID)
	unit.set_down(at + Vector3.UP * 0.5)
	var body := _block(at + Vector3.UP * 3.0, Vector3(3.0, 6.0, 3.0), false)
	await physics_frame
	await physics_frame
	var was: Vector3 = unit.global_position
	var fastest := 0.0
	var search := SolidGround.new(game.combat)
	for i in 40:
		search.step([unit])
		await physics_frame
		fastest = maxf(fastest, (PhysicsServer3D.body_get_state(unit.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY) as Vector3).length())
	t.check("it moves by calculation all the while", unit.lod_tier == EnemyBase.LodTier.MID)
	if looked_at:
		t.check("with every free place in the player's sight it is not moved", _inside(was) and unit.global_position.is_equal_approx(was), "%s" % unit.global_position)
	else:
		t.check("out of sight a machine in iron is set beside it", _inside(was) and not _inside(unit.global_position) and unit.global_position.distance_to(was) < 21.0,
			"%s to %s" % [was, unit.global_position])
		t.check("and keeps its health and reads as standing", is_equal_approx(unit.hp, health) and fastest < 10.0, "%.0f m/s" % fastest)
	unit.withdraw()
	body.free()
	eye.free()
	await physics_frame


# Read by the engine as it is left by the step in which a far machine has moved three metres and turned solid.
func _turns_solid(at: Vector3) -> void:
	for tier: int in [EnemyBase.LodTier.MID, EnemyBase.LodTier.NEAR]:
		var unit: Node3D = game.combat.spawn_enemy("lobber", at)
		unit.set_physics_process(false)
		for i in 5:
			await physics_frame
		unit.set_lod_tier(EnemyBase.LodTier.FAR)
		await physics_frame
		await physics_frame
		var far: bool = unit.lod_tier == EnemyBase.LodTier.FAR
		unit.global_position += Vector3.RIGHT * 3.0
		if "--plant-fast" in OS.get_cmdline_user_args():
			unit.lod_tier = EnemyBase.LodTier.MID if tier == EnemyBase.LodTier.NEAR else EnemyBase.LodTier.NEAR
		unit.set_lod_tier(tier)
		await physics_frame
		var speed: float = (PhysicsServer3D.body_get_state(unit.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY) as Vector3).length()
		t.check("moved 3 m in the step in which it turned %s: read as standing" % ["near", "middle"][tier], far and speed < 1.0, "was far: %s, %.0f m/s" % [far, speed])
		unit.withdraw()
		await physics_frame


# The engine reads a turn in one step as speed too, and the far end of a wide body is fast.
func _turns_round(at: Vector3) -> void:
	var original := Engine.physics_ticks_per_second
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		while not is_equal_approx(root.get_physics_process_delta_time(), 1.0 / hz):
			await physics_frame
		for kind: String in ["rogue_skip", "rogue_tender"]:
			var unit: Node3D = game.combat.spawn_enemy(kind, at)
			for i in 5:
				await physics_frame
			var to: Vector3 = game.player.ball_position() - unit.global_position
			var facing := atan2(-to.x, -to.z)
			unit.rotation.y = facing + deg_to_rad(179.0)
			var most := 0.0
			var last := unit.rotation.y
			for i in hz:
				await physics_frame
				if i == 3 and "--plant-snap-turn" in OS.get_cmdline_user_args():
					unit.rotation.y += deg_to_rad(22.34)
				most = maxf(most, absf(angle_difference(last, unit.rotation.y)) * hz)
				last = unit.rotation.y
			t.check("%d Hz a %s with the ball behind it turns no faster than its limit" % [hz, kind], most > 1.0 and most <= Rogue.FACING_TOP_RAD + 0.1, "%.1f rad/s" % most)
			t.check("%d Hz and the %s faces the ball within a second" % [hz, kind], absf(angle_difference(last, facing)) < 0.35, "%.0f deg off" % rad_to_deg(absf(angle_difference(last, facing))))
			unit.queue_free()
			await physics_frame
	Engine.physics_ticks_per_second = original


func _run() -> void:
	t = T.new("solid_ground_test")
	SolidGround.test_blind = "--plant-blind" in OS.get_cmdline_user_args()
	await _boot()
	var ball: Vector3 = game.player.ball_position()
	game.player.source.hold = {"brake_held": true}
	var at := _open_ground(ball, 50.0, 84.0, 14.0)
	t.check("the park has open ground 50 to 84 m from the ball", at.is_finite())
	if at.is_finite():
		await _tells_inside(at + Vector3.UP * 12.0)
		await _spawns(at)
		await _walks_in(at, false)
		await _walks_in(at, true)
		await _turns_solid(at)
		await _turns_round(at)
	SolidGround.test_blind = false
	quit(t.verdict())
