extends SceneTree
# A bump throws the first boss's scooter into one full turn. The scooter is solid, so its corners sweep with the turn on top
# of its way. No solid point of it may come near the speed at which a touch counts as a fault, however it is caught, and
# it still comes all the way round before it can be caught again. On the fastest flights there is no room for the turn.
# PLANT --plant-old-turn -> [90 Hz no solid point of the scooter comes near 60 m/s]
# PLANT --plant-half-turn -> [90 Hz the bump throws him all the way round]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Works := preload("res://src/boss/brindle_works.gd")
const T := preload("res://tests/support/t.gd")

# Metres a second for his fastest corner: while there is room for the turn, and on the fastest flights.
const FASTEST := 50.0
const FASTEST_DRIVEN := 56.0
# The ball's speeds. He flees 3 m/s faster than it, and at 23 m/s at least.
const BALLS := [12.0, 20.0, 24.0, 28.0, 32.0, 36.0, 42.0]
const OLD_SPIN_S := 0.7

var _t := T.new("brindle_scooter_turn_test")
var _game
var _boss


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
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
		var worst := {"speed": 0.0, "over": 0.0, "turned": INF, "calm": 0.0, "rows": []}
		# From ahead at every speed, and from behind where the ball is quick enough to reach him.
		for ball_speed: float in BALLS:
			for side: float in [-1.0, 1.0] if ball_speed > 20.0 else [-1.0]:
				await _bump(hz, ball_speed, side, worst)
		MotionPrefs.reduced_motion = true
		await _bump(hz, 24.0, 1.0, worst)
		MotionPrefs.reduced_motion = false
		_t.check("%d Hz no solid point of the scooter comes near 60 m/s" % hz, worst.speed > 20.0 and worst.over <= 0.0,
			"%.1f m/s at most; flight, fastest corner, degrees: %s" % [worst.speed, worst.rows])
		_t.check("%d Hz the bump throws him all the way round" % hz, worst.turned > deg_to_rad(330.0) and worst.turned < INF, "%.0f degrees at least" % rad_to_deg(worst.turned))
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
	# With a stolen case on board a bump costs him the case, and not the fight.
	for crane_load in _boss.works.loads:
		crane_load.stolen = 2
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
	var flight: float = _boss.scooter_speed()
	var peak := 0.0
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
		peak = maxf(peak, _fastest(scooter, was, now) * hz)
		# Against his road, which bends round the ring as he flees: a full turn leaves him facing along it again.
		turned += angle_difference(was.basis.get_euler().y, now.basis.get_euler().y)
		turned += angle_difference(arena.angle_of(was.origin), arena.angle_of(now.origin))
		was = now
	if hz == 90 and T.plant_active("--plant-half-turn"):
		turned *= 0.5
	worst.speed = maxf(worst.speed, peak)
	worst.over = maxf(worst.over, peak - (FASTEST if flight <= Works.SPIN_BELOW else FASTEST_DRIVEN))
	worst.rows.append([snappedf(flight, 0.1), snappedf(peak, 0.1), roundi(rad_to_deg(turned))])
	if MotionPrefs.reduced_motion:
		worst.calm = maxf(worst.calm, absf(turned))
	elif flight <= Works.SPIN_BELOW:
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
