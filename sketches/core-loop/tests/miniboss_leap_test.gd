extends SceneTree

# The Drop Hammer's slam always takes SLAM_LEAP, so a ball far away used to make it a solid at 86 m/s
# (pocket_entry_test). However far the ball is, and up or down a step, its body stays under SolidWatch.LIMIT_MPS at 60,
# 90 and 120 Hz, it comes down in the middle of the ring it drew, and it still goes toward the ball. A near ball is
# leapt at in full.
# PLANT --plant-long-leap -> [90 Hz, ball 70 m away, step 0 m: the body stays under the limit]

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
