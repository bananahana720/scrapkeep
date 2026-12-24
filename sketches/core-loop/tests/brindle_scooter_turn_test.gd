extends SceneTree
# A bump throws the admiral's scooter into one full turn. The scooter is solid, so its corners sweep with the turn on top
# of its way. No solid point of it may come near the speed at which a touch counts as a fault, however it is caught, and
# it still comes all the way round before it can be caught again.
# PLANT --plant-old-turn -> [90 Hz no solid point of the scooter is faster than 50 m/s]
# PLANT --plant-half-turn -> [90 Hz the bump throws him all the way round]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Works := preload("res://src/boss/brindle_works.gd")
const T := preload("res://tests/support/t.gd")

const FASTEST := 50.0
const OLD_SPIN_S := 0.7

var _t := T.new("brindle_scooter_turn_test")
var _game
var _boss


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	Harness.start_run(_game)
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		var worst := {"speed": 0.0, "turned": INF, "calm": 0.0}
		# A quick roll and the fastest a ball may come, from behind and from ahead.
		for ball_speed in [24.0, 40.0]:
			for side in [1.0, -1.0]:
				await _bump(hz, ball_speed, side, worst)
		MotionPrefs.reduced_motion = true
		await _bump(hz, 24.0, 1.0, worst)
		MotionPrefs.reduced_motion = false
		_t.check("%d Hz no solid point of the scooter is faster than 50 m/s" % hz, worst.speed > 20.0 and worst.speed < FASTEST, "%.1f m/s at most" % worst.speed)
		_t.check("%d Hz the bump throws him all the way round" % hz, worst.turned > deg_to_rad(330.0), "%.0f degrees at least" % rad_to_deg(worst.turned))
		_t.check("%d Hz with reduced motion he does not spin" % hz, worst.calm < deg_to_rad(90.0), "%.0f degrees" % rad_to_deg(worst.calm))
	Engine.physics_ticks_per_second = original
	MotionPrefs.reset_for_tests()
	_game.free()
	quit(_t.verdict())


# The ball comes at him along his ring, from behind or from ahead, until he is hit and flees.
func _bump(hz: int, ball_speed: float, side: float, worst: Dictionary) -> void:
	var dt := 1.0 / hz
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	_boss = _game.boss
	_boss.set_physics_process(false)
	var arena = _boss.arena
	Harness.put_ball(_game, arena.point_at(0.5, 20.0, 1.05))
	_boss.jump_to_phase(4)
	for i in 4 * hz:
		_boss.advance(dt)
		if _boss.scooter_landed():
			break
	var scooter = _boss.scooter
	var before: Vector3 = scooter.global_position
	for i in 5:
		_boss.advance(dt)
	var at: Vector3 = scooter.global_position
	var way := signf(arena.tangent(arena.angle_of(at)).dot(at - before))
	var there: float = arena.angle_of(at) - way * side * 0.13
	Harness.put_ball(_game, arena.point_at(there, Rules.SCOOTER_RING, 1.05), arena.tangent(there) * way * side * ball_speed)
	var fled := false
	for i in 2 * hz:
		_boss.advance(dt)
		await physics_frame
		fled = _boss.scooter_landed() and _boss.scooter_speed() > Works.FLEE_SPEED * 0.9
		if fled:
			break
	_t.check("%d Hz (premise) a bump at %.0f m/s from %s makes him flee" % [hz, ball_speed, "behind" if side > 0.0 else "ahead"], fled)
	if not fled:
		return
	# The ball is taken out of the way, so that he flees and is not caught again.
	Harness.put_ball(_game, arena.point_at(arena.angle_of(scooter.global_position) + PI, 20.0, 1.05), arena.dir(0.0) * 10.0)
	var turned := 0.0
	var was: Transform3D = scooter.global_transform
	var yaw: float = was.basis.get_euler().y
	for i in roundi(Works.FLEE_S * hz):
		_boss.advance(dt)
		if _boss.rushing():
			break
		if hz == 90 and T.plant_active("--plant-old-turn"):
			var since := minf((i + 1) * dt / OLD_SPIN_S, 1.0)
			scooter.move_to(scooter.global_position, Basis(Vector3.UP, yaw + TAU * (1.0 - pow(1.0 - since, 2.0))))
		var now: Transform3D = scooter.global_transform
		worst.speed = maxf(worst.speed, _fastest(scooter, was, now) * hz)
		turned += angle_difference(was.basis.get_euler().y, now.basis.get_euler().y)
		was = now
	if hz == 90 and T.plant_active("--plant-half-turn"):
		turned *= 0.5
	if MotionPrefs.reduced_motion:
		worst.calm = maxf(worst.calm, absf(turned))
	elif ball_speed <= Works.SPIN_BELOW - 5.0:
		worst.turned = minf(worst.turned, absf(turned))


# How far the fastest solid corner of him went in this step.
func _fastest(scooter: Node3D, was: Transform3D, now: Transform3D) -> float:
	var far := 0.0
	for shape: CollisionShape3D in scooter.find_children("*", "CollisionShape3D", false, false):
		if shape.disabled or shape.shape == null:
			continue
		var box := shape.shape.get_debug_mesh().get_aabb()
		for corner in 8:
			var at: Vector3 = shape.transform * box.get_endpoint(corner)
			far = maxf(far, (now * at).distance_to(was * at))
	return far
