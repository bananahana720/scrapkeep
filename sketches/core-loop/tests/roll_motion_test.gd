extends SceneTree

const T := preload("res://tests/support/t.gd")
const BallState := preload("res://src/movement/ball_state.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const RollTrack := preload("res://src/presentation/roll_track.gd")
const RollTrail := preload("res://src/presentation/roll_trail.gd")

var t := T.new("roll_motion_test")


class Ground extends RefCounted:
	var kind := "sand"
	var level := 0.0
	var points: Array[Vector3] = []

	func material_at(point: Vector3) -> Dictionary:
		points.append(point)
		return {"material": kind, "surface_y": level}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for hz in [60, 90, 120]:
		_pace(hz)
		_tread(hz)
	quit(t.verdict())


func _pace(hz: int) -> void:
	var label := "%d Hz " % hz
	var trail := RollTrail.new()
	var dt := 1.0 / hz
	var at := Vector3.ZERO
	var path: Array[Vector3] = []
	for i in hz:
		at += Vector3.FORWARD * (12.0 * dt)
		path = trail.sample(dt, at, 12.0, SpeedTier.CRUISE, 7.0)
	var climb := 0.0
	var broad := 0.0
	for i in hz:
		at += Vector3.FORWARD * (18.0 * dt)
		path = trail.sample(dt, at, 18.0, SpeedTier.FAST, 7.0)
		if i == roundi(0.10 * hz) - 1:
			climb = at.distance_to(path.back())
			broad = trail.width()
	var coast := at.distance_to(path.back())
	t.check(label + "boost stretches both ribbons before they settle", climb > coast + 0.64 and broad > trail.width() + 0.20)
	t.near(label + "ribbon length after a tenth of a second", climb, 2.79, 0.03)
	t.check(label + "a straight wake stays on the route", path.all(func(p): return is_zero_approx(p.x) and is_zero_approx(p.y) and p.z > at.z))
	at += Vector3.FORWARD * (10.0 * dt)
	path = trail.sample(dt, at, 10.0, SpeedTier.CRUISE, 7.0)
	t.check(label + "losing speed pulls in the tail", at.distance_to(path.back()) < coast * 0.5 and trail.width() < 0.75)
	for i in hz:
		at += Vector3.FORWARD * (21.0 * dt)
		path = trail.sample(dt, at, 21.0, SpeedTier.BLAZING, 3.0)
	t.check(label + "close chase still clears the lens", at.distance_to(path.back()) < 1.6)
	t.check(label + "a warp leaves no bridge", trail.sample(dt, at + Vector3.UP * 30.0, 21.0, SpeedTier.FAST, 7.0).is_empty())
	trail.clear()
	t.check(label + "a fresh take has no previous momentum", trail.sample(dt, at, 12.0, SpeedTier.CRUISE, 7.0).is_empty() and trail.width() < 1.0)


func _tread(hz: int) -> void:
	var label := "%d Hz " % hz
	var soil := Ground.new()
	var track := RollTrack.new(soil)
	root.add_child(track)
	var state := BallState.new()
	state.grounded = true
	var dt := 1.0 / hz
	var at := Vector3.UP * Tuning.RADIUS
	var stride := Vector3.FORWARD * (18.0 * dt)
	for i in hz:
		track.step(dt, at, state)
		at += stride
	var pool := track.multimesh
	var used := pool.visible_instance_count
	if not t.check(label + "a continuous roll presses sand", track.visible and used >= 25):
		track.free()
		return
	var spaced := soil.points.size() == used + 1
	for i in range(1, soil.points.size()):
		var span := soil.points[i - 1].distance_to(soil.points[i])
		spaced = spaced and span >= RollTrack.STEP and span < RollTrack.STEP + stride.length() + 0.001
	t.check(label + "the path samples the actual contact at metre intervals", spaced and soil.points[0].is_zero_approx()
		and soil.points.back().distance_to(at - Vector3.UP * Tuning.RADIUS) < 0.8)
	state.grounded = false
	for i in roundi(0.2 * hz):
		at += stride
		track.step(dt, at + Vector3.UP, state)
	t.eq(label + "a jump adds no tread", pool.visible_instance_count, used)
	state.grounded = true
	track.step(dt, at, state)
	t.eq(label + "landing never bridges the jump", pool.visible_instance_count, used)
	for i in hz:
		at += stride
		track.step(dt, at, state)
	t.eq(label + "long runs reuse the same pool", pool.visible_instance_count, pool.instance_count)
	soil.kind = "concrete"
	for i in roundi(0.6 * hz):
		at += stride
		track.step(dt, at, state)
	t.check(label + "the last print stays behind on leaving the sand", track.visible)
	for i in roundi(0.2 * hz):
		at += stride
		track.step(dt, at, state)
	t.check(label + "the tail fades on hard surfaces", not track.visible and pool.visible_instance_count == 0)
	soil.kind = "sand"
	soil.level = -2.0
	for i in hz:
		at += stride
		track.step(dt, at, state)
	t.check(label + "a raised deck leaves no marks on the sand below", not track.visible)
	soil.level = 0.0
	track.step(dt, at, state)
	track.step(dt, at + Vector3.RIGHT * 20.0, state)
	t.check(label + "a warp leaves no strip of ground ink", not track.visible)
	track.step(dt, at + Vector3.RIGHT * 21.0, state)
	t.check(label + "a new path restarts the tread", track.visible)
	track.clear()
	at = Vector3.UP * Tuning.RADIUS
	track.step(dt, at, state)
	soil.level = 0.9
	track.step(dt, at + Vector3.UP * soil.level, state)
	t.check(label + "vertical displacement alone never cuts a rut", not track.visible)
	track.clear()
	t.check(label + "clearing the run clears all tracks", not track.visible and pool.visible_instance_count == 0)
	track.free()
