extends SceneTree

# The Drop Hammer's slam always takes SLAM_LEAP, so a ball far away used to make it a solid at 86 m/s
# (pocket_entry_test). However far the ball is, and up or down a step, its body stays under SolidWatch.LIMIT_MPS at 60,
# 90 and 120 Hz, it comes down in the middle of the ring it drew, and it still goes toward the ball. A near ball is
# leapt at in full.
# When it comes down on the ball itself, with the ball rolling on behind it, it climbs off and turns round under the
# limit too, and still gets clear of it.
# PLANT --plant-long-leap -> [90 Hz, ball 70 m away, step 0 m: the body stays under the limit]
# PLANT --plant-free-slide -> [90 Hz, landed on a ball: its rim stays under the limit]

const T := preload("res://tests/support/t.gd")
const Miniboss := preload("res://src/combat/miniboss.gd")
const SolidWatch := preload("res://src/movement/solid_watch.gd")
const FLOOR_Y := 200.0

var t := T.new("miniboss_leap_test")
var leaps := 0


class Step:
	var rise := 0.0

	func height(_x: float, z: float) -> float:
		return FLOOR_Y + (rise if z > 6.0 else 0.0)


class Ball:
	extends Node3D

	func ball_position() -> Vector3:
		return global_position

	func planar_velocity() -> Vector3:
		return Vector3.ZERO


# The real machine, told to slam at once.
class Hammer:
	extends "res://src/combat/miniboss.gd"

	func slam(at: Vector3) -> void:
		_next_attack = 0
		_begin_attack(at - global_position)
		_enter(State.SLAM_LEAP)
		_leap_from = global_position

	func _within_leap(at: Vector3) -> Vector3:
		return at if T.plant_active("--plant-long-leap") else super._within_leap(at)

	func _slide_body() -> void:
		if T.plant_active("--plant-free-slide"):
			move_and_slide()
		else:
			super._slide_body()

	func done() -> void:
		_clear_telegraph()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		for away in [12.0, 45.0, 70.0]:
			for rise in [0.0, 8.0, -14.0]:
				await _leap(hz, away, rise)
	t.eq("every leap was measured", leaps, 27)
	var original := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		# The new rate reaches the steps already queued for this frame one frame late.
		while not is_equal_approx(root.get_physics_process_delta_time(), 1.0 / hz):
			await physics_frame
		await _land_on_ball(hz)
	Engine.physics_ticks_per_second = original
	quit(t.verdict())


func _leap(hz: int, away: float, rise: float) -> void:
	var ground := Step.new()
	ground.rise = rise
	var stage := Node3D.new()
	root.add_child(stage)
	var ball := Ball.new()
	stage.add_child(ball)
	ball.position = Vector3(0, FLOOR_Y + rise + 1.0, away)
	var boss := Hammer.new()
	stage.add_child(boss)
	boss.setup(ball, ground, stage, func(): return true, 1.0)
	boss.set_physics_process(false)
	boss.global_position = Vector3(0, FLOOR_Y + Miniboss.HALF_HEIGHT, 0)
	boss.slam(ball.position)
	var ring: Vector3 = boss.telegraph().center
	var peak := 0.0
	while boss.state == Miniboss.State.SLAM_LEAP:
		var before: Vector3 = boss.global_position
		boss._physics_process(1.0 / hz)
		peak = maxf(peak, before.distance_to(boss.global_position) * hz)
	var where := "%d Hz, ball %.0f m away, step %.0f m" % [hz, away, rise]
	t.check(where + ": the body stays under the limit", peak <= SolidWatch.LIMIT_MPS, "%.1f m/s" % peak)
	var landed: Vector3 = boss.global_position
	t.check(where + ": it lands in the middle of its ring", Vector2(landed.x - ring.x, landed.z - ring.z).length() < 0.1,
		"%.1f m along, ring at %.1f m" % [landed.z, ring.z])
	if rise == 0.0:
		t.check(where + ": it leaps at the ball as far as it can", landed.z >= minf(away, Miniboss.leap_reach(0.0) * 0.8) - 0.1, "%.1f m" % landed.z)
	boss.done()
	leaps += 1
	stage.free()
	await physics_frame


func _land_on_ball(hz: int) -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	_solid(stage, Vector3(0, FLOOR_Y - 0.5, 0), BoxShape3D.new(), Vector3(80, 1, 80))
	_solid(stage, Vector3(0.4, FLOOR_Y + 1.0, 0.3), SphereShape3D.new(), Vector3.ONE)
	var ball := Ball.new()
	stage.add_child(ball)
	ball.position = Vector3(0, FLOOR_Y + 1.0, 9)
	var boss := Hammer.new()
	stage.add_child(boss)
	boss.setup(ball, Step.new(), stage, func(): return true, 1.0)
	boss.global_position = Vector3(0, FLOOR_Y + Miniboss.HALF_HEIGHT, 0)
	boss.rotation.y = 0.0
	boss.state = Miniboss.State.WEAK
	var peak := 0.0
	for tick in hz:
		var before: Transform3D = boss.global_transform
		await physics_frame
		var turn := absf(angle_difference(before.basis.get_euler().y, boss.rotation.y))
		peak = maxf(peak, Vector2(before.origin.distance_to(boss.global_position), turn * Miniboss.RADIUS).length() * hz)
	var where := "%d Hz, landed on a ball" % hz
	t.check(where + ": it is pushed off it (control)", boss.global_position.distance_to(Vector3(0, FLOOR_Y + Miniboss.HALF_HEIGHT, 0)) > 0.3, str(boss.global_position))
	t.check(where + ": it turns to the ball (control)", absf(angle_difference(boss.rotation.y, PI)) < 0.2, "%.2f rad" % boss.rotation.y)
	t.check(where + ": its rim stays under the limit", peak <= SolidWatch.LIMIT_MPS, "%.1f m/s" % peak)
	boss.done()
	stage.free()
	await physics_frame


func _solid(stage: Node3D, at: Vector3, shape: Shape3D, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var hull := CollisionShape3D.new()
	if shape is BoxShape3D:
		(shape as BoxShape3D).size = size
	else:
		(shape as SphereShape3D).radius = size.x
	hull.shape = shape
	body.add_child(hull)
	body.position = at
	stage.add_child(body)
