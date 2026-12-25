# smoke: fixed-fps=60 timeout=120s (one gate on flat ground at three clocks; waits are counted in physics ticks)
extends SceneTree

# Three ways a gate could misread the ball. With a crowd alive the gates are stepped only every sixth tick: a fast
# slanting pass that crosses between the posts takes the gate even when the next step finds the ball past a post,
# and one that crosses outside the posts takes nothing even when the next step finds it between them. A bar that is
# still lifting stops the moment the gate changes again, so it shows only on a shut gate and always comes back to
# where it rests. A pause does not break a ball's slow wait in a gate's mouth: the wait goes on after the pause,
# while a gap in which the game ran on still breaks it.

const RewardGates := preload("res://src/build/reward_gates.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
# How often the gates are stepped while a crowd is alive.
const CROWD_STEP := 6
const PASS_SPEED := 40.0
const PASS_DEG := 50.0
# Metres beside the middle where the passes cross: inside the posts' margin, and just outside it.
const CROSS_IN_M := 4.5
const CROSS_OUT_M := 5.6
const BALL_Y := 1.0
const MOUTH_M := 3.0
const SLOW_BEFORE_S := 0.6
const GAP_S := 0.5
const AFTER_S := 0.5

var _t := T.new("gate_gaps_test")
var _holder: Node3D


class FlatGround:
	func height(_x: float, _z: float) -> float:
		return 0.0

	func drop_point(x: float, z: float, _lift: float) -> Vector3:
		return Vector3(x, 0.0, z)


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	MotionPrefs.reduced_motion = false
	_holder = Node3D.new()
	root.add_child(_holder)
	var eye := Camera3D.new()
	_holder.add_child(eye)
	eye.make_current()
	for rate in RATES:
		Engine.physics_ticks_per_second = rate
		_t.check("%dHz: a slanting pass that crosses between the posts takes the gate" % rate, await _crowd_pass(CROSS_IN_M, 1.0))
		_t.check("%dHz: a slanting pass that crosses outside the posts takes nothing" % rate, not await _crowd_pass(CROSS_OUT_M, -1.0))
		await _bar(rate)
		_t.check("%dHz: a pause does not break the slow wait in a mouth" % rate, await _slow_after_gap(true))
		_t.check("%dHz: a gap in which the game runs on still breaks it" % rate, not await _slow_after_gap(false))
	Engine.physics_ticks_per_second = RATES[0]
	_holder.queue_free()
	await process_frame
	quit(_t.verdict())


func _open_gate():
	var gates := RewardGates.new()
	_holder.add_child(gates)
	gates.setup(FlatGround.new())
	gates.open(["impact_driver"], Vector3(0.0, 0.0, 500.0), Vector3.FORWARD)
	return gates


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _seconds(s: float) -> int:
	return roundi(s * Engine.physics_ticks_per_second)


func _ready_wait() -> int:
	return ceili(RewardGates.READY_S * Engine.physics_ticks_per_second) + 2


# A ball at 40 m/s, 50 degrees off the gate's facing, crosses the gate's line `beside_m` from its middle one tick after
# a step; `outward` 1 runs it away from the middle, -1 towards it. Returns whether the gate was taken.
func _crowd_pass(beside_m: float, outward: float) -> bool:
	var gates = _open_gate()
	var taken := [false]
	gates.chosen.connect(func(_id: String) -> void: taken[0] = true)
	var offer: Dictionary = gates.offers[0]
	var facing: Vector3 = offer["facing"]
	var across: Vector3 = facing.cross(Vector3.UP).normalized()
	var cross: Vector3 = offer["at"] + across * beside_m + Vector3.UP * BALL_Y
	var way: Vector3 = facing * cos(deg_to_rad(PASS_DEG)) + across * sin(deg_to_rad(PASS_DEG)) * outward
	var hz: float = Engine.physics_ticks_per_second
	# Armed from out in front, then stepped along the pass every sixth tick: the crossing lies one tick past a step.
	await _ticks(_ready_wait())
	gates.step(cross - facing * 30.0)
	var crossing_tick := CROWD_STEP * 3 + 1
	for n in range(0, CROWD_STEP * 6, CROWD_STEP):
		await _ticks(CROWD_STEP)
		if not gates.is_open():
			break
		gates.step(cross + way * PASS_SPEED * float(n - crossing_tick) / hz)
	gates.close()
	gates.queue_free()
	return taken[0]


# The bar lifts as the gate arms. Shut again while it rises, the bar is back down at once and stays there; opened,
# shut and opened again while it rises, it lifts away and later comes down where it rested.
func _bar(rate: int) -> void:
	var gates = _open_gate()
	var bar: Node3D = gates.find_children("LockBar", "", true, false)[0]
	var rest: float = bar.position.y
	await _ticks(_ready_wait())
	var offer: Dictionary = gates.offers[0]
	gates.step(offer["at"] - offer["facing"] * 30.0)
	_t.check("%dHz: the gate arms from out in front" % rate, gates.armed(0))
	await _ticks(_seconds(RewardGates.BAR_LIFT_S * 0.4))
	_t.check("%dHz: the bar is lifting" % rate, bar.visible and bar.position.y > rest + 0.1, "at %.2f m, rests at %.2f m" % [bar.position.y, rest])
	gates.set_gate_state(0, "locked")
	_t.check("%dHz: shut while it lifts, the bar is down at once" % rate, bar.visible and is_equal_approx(bar.position.y, rest),
		"at %.2f m, rests at %.2f m" % [bar.position.y, rest])
	await _ticks(_seconds(RewardGates.BAR_LIFT_S * 1.5))
	_t.check("%dHz: shut while it lifted, the bar stays down" % rate, bar.visible and is_equal_approx(bar.position.y, rest),
		"at %.2f m, rests at %.2f m" % [bar.position.y, rest])
	gates.set_gate_state(0, "ready")
	await _ticks(_seconds(RewardGates.BAR_LIFT_S * 0.4))
	gates.set_gate_state(0, "locked")
	gates.set_gate_state(0, "ready")
	await _ticks(_seconds(RewardGates.BAR_LIFT_S * 1.5))
	_t.check("%dHz: opened again while it lifted, the bar is gone" % rate, not bar.visible)
	gates.set_gate_state(0, "locked")
	_t.check("%dHz: shut once more, the bar is down where it rests" % rate, bar.visible and is_equal_approx(bar.position.y, rest),
		"at %.2f m, rests at %.2f m" % [bar.position.y, rest])
	gates.close()
	gates.queue_free()


# The ball stands still in the gate's mouth from the moment it rises. After SLOW_BEFORE_S the gate is not stepped for
# GAP_S, with the game paused or running on; then it is stepped again. Returns whether the gate armed within AFTER_S.
func _slow_after_gap(paused_gap: bool) -> bool:
	var gates = _open_gate()
	var offer: Dictionary = gates.offers[0]
	var ball: Vector3 = offer["at"] - offer["facing"] * MOUTH_M + Vector3.UP * BALL_Y
	for i in _seconds(SLOW_BEFORE_S):
		await physics_frame
		gates.step(ball)
	paused = paused_gap
	await _ticks(_seconds(GAP_S))
	paused = false
	var armed := false
	for i in _seconds(AFTER_S):
		await physics_frame
		gates.step(ball)
		armed = armed or gates.armed(0)
	gates.close()
	gates.queue_free()
	return armed
