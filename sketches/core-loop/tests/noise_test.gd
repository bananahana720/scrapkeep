extends SceneTree

# The noise call: how far it carries, how long it is remembered, who made it, and
# what the ball itself says, the same at 60, 90 and 120 ticks.
# PLANT --plant-old-run -> [60 Hz: a new run starts in silence]

const NoiseCall := preload("res://src/combat/noise.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")


class FakeState:
	var grounded := true


class FakeBall:
	extends RefCounted
	var state := FakeState.new()
	var at := Vector3(5, 1, 0)
	var v := Vector3.ZERO

	func ball_position() -> Vector3:
		return at

	func planar_velocity() -> Vector3:
		return Vector3(v.x, 0.0, v.z)


var _t := T.new("noise_test")
var _said: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var before := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		NoiseCall.reset_for_tests()
		_said.clear()
		NoiseCall.bus.made.connect(func(at: Vector3, metres: float, who: String, _machine: Node3D): _said.append([at, metres, who]))
		await physics_frame
		await _call(hz)
		await _ball(hz)
	Engine.physics_ticks_per_second = before
	NoiseCall.reset_for_tests()
	quit(_t.verdict())


func _wait(seconds: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		await physics_frame


func _call(hz: int) -> void:
	var me := Node3D.new()
	root.add_child(me)
	NoiseCall.make(Vector3.ZERO, 30.0, "pipe")
	_t.eq("%d Hz: listeners are told once" % hz, _said, [[Vector3.ZERO, 30.0, "pipe"]])
	_t.eq("%d Hz: heard inside its metres" % hz, NoiseCall.heard(Vector3(29, 0, 0), 1.0).get("who"), "pipe")
	_t.eq("%d Hz: not heard beyond them" % hz, NoiseCall.heard(Vector3(31, 0, 0), 1.0), {})
	NoiseCall.make(Vector3(20, 0, 0), 15.0, "tin", me)
	_t.eq("%d Hz: the loudest where I stand" % hz, NoiseCall.heard(Vector3(20, 0, 0), 1.0).get("who"), "tin")
	_t.eq("%d Hz: the other one is louder over there" % hz, NoiseCall.heard(Vector3(2, 0, 0), 1.0).get("who"), "pipe")
	_t.eq("%d Hz: nobody hears itself" % hz, NoiseCall.heard(Vector3(20, 0, 0), 1.0, me).get("who"), "pipe")
	await _wait(0.4)
	_t.check("%d Hz: still remembered after 0.4 s" % hz, not NoiseCall.heard(Vector3.ZERO, 0.5).is_empty())
	await _wait(0.2)
	_t.eq("%d Hz: over after 0.6 s when asked for 0.5" % hz, NoiseCall.heard(Vector3.ZERO, 0.5), {})
	_t.near("%d Hz: and says how long ago" % hz, float(NoiseCall.heard(Vector3.ZERO, 5.0).get("seconds", 0.0)), 0.6, 0.02)
	me.free()
	_t.eq("%d Hz: a noise outlives its maker" % hz, NoiseCall.heard(Vector3(20, 0, 0), 5.0).get("who"), "tin")
	for i in NoiseCall.KEPT * 2:
		NoiseCall.make(Vector3(500, 0, 0), 5.0, "splash")
	_t.eq("%d Hz: the oldest make room" % hz, NoiseCall.heard(Vector3.ZERO, 5.0), {})


func _ball(hz: int) -> void:
	var events := GameEvents.new()
	var ball := FakeBall.new()
	NoiseCall.follow_ball(events, ball)
	if not T.plant_active("--plant-old-run"):
		events.run_started.emit("any")
	_t.eq("%d Hz: a new run starts in silence" % hz, NoiseCall.heard(Vector3(500, 0, 0), 5.0), {})
	NoiseCall.forget()
	_said.clear()
	events.landed.emit(10.0)
	events.slammed.emit(Vector3(1, 0, 0), 1.0, 1.0)
	events.harpoon_smashed.emit(null, Vector3(2, 0, 0), 24.0)
	_t.eq("%d Hz: landing, slam and hook smash are noises" % hz, _said.map(func(n: Array): return [n[0], n[2]]),
		[[ball.at, "ball"], [Vector3(1, 0, 0), "ball"], [Vector3(2, 0, 0), "hook"]])
	_said.clear()
	ball.v = Vector3(Tuning.ROLL_NOISE_SPEED - 0.1, 0, 0)
	await _roll(ball)
	_t.eq("%d Hz: slower rolling is silent" % hz, _said.size(), 0)
	ball.v = Vector3(Tuning.ROLL_NOISE_SPEED + 0.1, 0, 0)
	await _roll(ball)
	_t.eq("%d Hz: fast rolling is heard four times a second" % hz, _said.size(), 4)
	ball.state.grounded = false
	_said.clear()
	await _roll(ball)
	_t.eq("%d Hz: a flying ball does not roll" % hz, _said.size(), 0)
	events.free()


func _roll(ball: FakeBall) -> void:
	for i in Engine.physics_ticks_per_second - 2:
		NoiseCall.roll(ball)
		await physics_frame
