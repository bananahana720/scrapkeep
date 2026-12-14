extends RefCounted

const SignalLifetime := preload("res://src/core/signal_lifetime.gd")

# Additive poses for Sable's seated rig. A real jump earns the look back.
# A drop or a bounce can move her whole body without replaying the reward.
const LOOK_COOLDOWN := 3.5
const HARD_LANDING := 9.0
const LOOK_END := 1.30
const GRIN_AT := 0.21

var _state
var _face

var _flight_s := INF
var _ground_s := 0.0
var _landing_s := INF
var _impact := 0.0
var _cooldown_s := 0.0
var _celebrate := false
var _pace := 0.0
var _lift := 0.0
var _brace := 0.0
var _fold := 0.0
var _rebound := 0.0
var _turn := 0.0
var _brush := 0.0
var _tip := 0.0


func _init(owner: Node, state, events, face) -> void:
	_state = state
	_face = face
	SignalLifetime.listen(owner, events.jumped, _jumped)
	SignalLifetime.listen(owner, events.landed, _landed)


func reset() -> void:
	_flight_s = INF
	_ground_s = 0.0
	_landing_s = INF
	_impact = 0.0
	_cooldown_s = 0.0
	_celebrate = false
	_pace = 0.0
	_lift = 0.0
	_brace = 0.0
	_fold = 0.0
	_rebound = 0.0
	_turn = 0.0
	_brush = 0.0
	_tip = 0.0


func _jumped(_air: bool) -> void:
	_flight_s = 0.0
	_ground_s = 0.0
	_landing_s = INF
	_celebrate = false


func _landed(speed: float) -> void:
	if _landing_s < 0.30 or speed < 5.0 or (_celebrate and _landing_s < LOOK_END and speed < HARD_LANDING):
		return
	_celebrate = _flight_s < INF and _flight_s >= 0.28 and speed >= HARD_LANDING and _cooldown_s <= 0.0
	_flight_s = INF
	_landing_s = 0.0
	_impact = smoothstep(3.5, 10.5, speed)


static func _beat(t: float, start: float, peak: float, hold: float, end: float) -> float:
	return smoothstep(start, peak, t) * (1.0 - smoothstep(hold, end, t))


func step(dt: float, driving: bool) -> void:
	_cooldown_s = maxf(0.0, _cooldown_s - dt)
	_flight_s += dt
	_landing_s += dt
	var v: Vector3 = _state.velocity
	# Jolt can report support a tick before the impact impulse arrives.
	_ground_s = _ground_s + dt if _state.grounded else 0.0
	if _ground_s > 0.12:
		_flight_s = INF
	var speed := smoothstep(6.0, 16.0, Vector2(v.x, v.z).length())
	_pace = lerpf(_pace, speed, 1.0 - exp(-7.0 * dt))
	var launch := _beat(_flight_s, 0.0, 0.055, 0.115, 0.25)
	var aloft: bool = not _state.grounded and _landing_s > 0.35
	var hang := smoothstep(0.105, 0.26, _flight_s) if aloft else 0.0
	if _flight_s == INF:
		hang *= smoothstep(2.0, 8.0, absf(v.y))
	_lift = lerpf(_lift, hang * (1.0 - 0.55 * smoothstep(6.0, 14.0, -v.y)), 1.0 - exp(-18.0 * dt))
	_fold = _impact * _beat(_landing_s, 0.0, 0.055, 0.145, 0.32)
	_rebound = _impact * _beat(_landing_s, 0.17, 0.32, 0.36, 0.57)
	if not driving:
		_celebrate = false
	if _celebrate and _landing_s >= GRIN_AT and _landing_s - dt < GRIN_AT:
		_cooldown_s = LOOK_COOLDOWN
		_face.trigger("vault_grin")
	var look := _beat(_landing_s, 0.16, 0.51, 0.94, LOOK_END) if _celebrate else 0.0
	_turn = move_toward(_turn, look, dt * 6.0)
	_brace = maxf(launch, _pace * 0.31 * (1.0 - _lift)) * (1.0 - maxf(_turn, _fold))
	# The tail trails low on takeoff, floats up in the fall and catches up
	# after the shoulders stop. Its two joints settle at different rates.
	var trail := _lift * (-0.09 - 0.39 * smoothstep(1.0, 9.0, -v.y))
	var sweep := 0.20 * _pace + trail + 0.27 * launch + 0.44 * _fold - 0.35 * _rebound + 0.12 * _turn
	_brush = lerpf(_brush, sweep, 1.0 - exp(-14.0 * dt))
	_tip = lerpf(_tip, _brush, 1.0 - exp(-6.0 * dt))


func _ear(time: float, delay: float) -> float:
	var pin := _beat(time, 0.0, 0.05, 0.12 + delay, 0.235 + delay)
	var flick := _beat(time, 0.18 + delay, 0.26 + delay, 0.285 + delay, 0.42 + delay)
	return (pin - 0.24 * flick) * _impact


static func _pin_ear(skel: Skeleton3D, name: StringName, amount: float) -> void:
	var index := skel.find_bone(name)
	if index < 0:
		return
	# The ear hinge is local to the head, even as she drops her chin.
	var pin := Quaternion(Vector3.UP, -amount)
	skel.set_bone_pose_rotation(index, pin * skel.get_bone_pose_rotation(index))


# Pose in cockpit axes. All the bones in the imported rig point down -Z.
static func _rotate(skel: Skeleton3D, bone: StringName, angles: Vector3) -> void:
	if angles.length_squared() < 0.000001:
		return
	var index := skel.find_bone(bone)
	if index < 0:
		return
	var parent := skel.get_bone_global_pose(skel.get_bone_parent(index)).basis.get_rotation_quaternion()
	var q := parent.inverse() * Quaternion.from_euler(angles) * parent
	skel.set_bone_pose_rotation(index, q * skel.get_bone_pose_rotation(index))


static func _rise(skel: Skeleton3D, height: float) -> void:
	if height < 0.001:
		return
	var spine := skel.find_bone(&"spine_01")
	if spine < 0:
		return
	var up := skel.get_bone_global_pose(skel.get_bone_parent(spine)).basis.inverse().y
	skel.set_bone_pose_position(spine, skel.get_bone_pose_position(spine) + up * height)


# The returned left and right weights let the yoke take the paws back
# without snapping the elbows out of their airborne poses.
func pose(skel: Skeleton3D, weight: float, cheering: bool) -> Vector2:
	if weight <= 0.001 or (_landing_s > LOOK_END and _flight_s == INF and _pace + _lift + absf(_tip) < 0.001):
		return Vector2.ONE
	var duck := (0.65 * _fold + 0.52 * _brace - 0.23 * _rebound - 0.18 * _lift) * weight
	var turn := _turn * weight
	var lift := _lift * weight
	if not cheering:
		_rise(skel, 0.046 * lift + 0.030 * turn + 0.026 * _rebound * weight)
	_rotate(skel, &"spine_01", Vector3(-0.44 * duck, -0.41 * turn, -0.07 * lift))
	_rotate(skel, &"spine_02", Vector3(-0.41 * duck, -0.59 * turn, -0.13 * turn))
	_rotate(skel, &"neck", Vector3(-0.21 * duck, -0.74 * turn, 0.0))
	_rotate(skel, &"head", Vector3(-0.27 * duck, -1.15 * turn, 0.10 * lift + 0.15 * turn))
	var splay := (0.43 * _brace + 0.14 * _lift) * weight
	_pin_ear(skel, &"ear.L", splay + 1.05 * _ear(_landing_s, 0.0) * weight)
	_pin_ear(skel, &"ear.R", -splay - 1.05 * _ear(_landing_s, 0.095) * weight)
	_rotate(skel, &"tail.01", Vector3(0.0, 0.14 * _brush + 0.13 * _lift, 0.53 * _brush) * weight)
	_rotate(skel, &"tail.02", Vector3(0.0, 0.0, 0.85 * _tip * weight))

	var spread := lift * (0.42 if cheering else 1.0)
	var shrug := 0.20 * spread + 0.30 * _rebound * weight - 0.30 * duck
	_rotate(skel, &"shoulder.L", Vector3(0.0, 0.0, -shrug))
	_rotate(skel, &"shoulder.R", Vector3(0.0, 0.0, shrug))
	_rotate(skel, &"upper_arm.L", Vector3(0.43 * spread, 0.92 * spread, 0.0))
	_rotate(skel, &"upper_arm.R", Vector3(0.61 * spread + 0.65 * turn, -0.98 * spread, 0.0))
	_rotate(skel, &"lower_arm.L", Vector3(0.10 * spread, 0.0, 0.28 * spread))
	_rotate(skel, &"lower_arm.R", Vector3(0.18 * spread, 0.0, -0.36 * spread))
	_rotate(skel, &"hand.R", Vector3(-0.45 * spread, 0.0, -0.19 * turn))
	return Vector2(1.0 - lift, 1.0 - maxf(lift, turn))
