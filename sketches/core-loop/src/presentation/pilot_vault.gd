extends RefCounted

const SignalLifetime := preload("res://src/core/signal_lifetime.gd")
const Streak := preload("res://src/presentation/streak.gd")

# A deliberate jump or vault earns the look back. A drop or a bounce
# still moves the whole body without replaying the reward.
const LOOK_COOLDOWN := 3.5
const HARD_LANDING := 9.0
const LOOK_END := 1.30
const GRIN_AT := 0.21
const SALUTE_COOLDOWN := 7.0

var _seat: Dictionary
var _state
var _face
var _heading: Callable
var _scrap := Streak.for_kind("scrap_collected")
var _clock_s := 0.0
var _salute_s := INF
var _salute := 0.0
var _salute_ready_s := 0.0
var _gaze := 0.0
var _bank := 0.0
var _push := 0.0

var _kick_s := INF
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


func _init(owner: Node, state, events, face, heading: Callable, seat: Dictionary) -> void:
	_seat = seat
	_state = state
	_face = face
	_heading = heading
	SignalLifetime.listen(owner, events.scrap_collected, _collected)
	SignalLifetime.listen(owner, events.jumped, _jumped)
	SignalLifetime.listen(owner, events.landed, _landed)
	SignalLifetime.listen(owner, events.vault_kicked, _vaulted)
	SignalLifetime.listen(owner, events.rocket_jumped, _vaulted)
	SignalLifetime.listen(owner, events.shield_vaulted, _vaulted)


func reset() -> void:
	_scrap.reset()
	_clock_s = 0.0
	_salute_s = INF
	_salute = 0.0
	_salute_ready_s = 0.0
	_gaze = 0.0
	_bank = 0.0
	_push = 0.0
	_kick_s = INF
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


func _vaulted(_at: Vector3, _speed: float) -> void:
	_jumped(true)
	_kick_s = 0.0


func _jumped(air: bool) -> void:
	# A wall kick can also emit jumped in this same tick.
	if not air:
		_kick_s = INF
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


# Keep one hand on the controls when a scrap streak earns a salute.
func _collected(_amount: int, _at: Vector3, _total: int) -> void:
	_scrap.bump(roundi(_clock_s * 1000.0))
	if _scrap.length != 3 or _clock_s < _salute_ready_s or _ground_s < 0.16:
		return
	_salute_s = 0.0


func yoke_roll() -> float:
	return -0.43 * _bank * _seat.bank


func _drive(dt: float, driving: bool, v: Vector3, speed: float) -> void:
	_clock_s += dt
	var seated: bool = driving and _state.grounded and _flight_s == INF and _turn < 0.01 and _landing_s >= 0.32
	if not seated:
		_salute_s = INF
	elif _salute_s == 0.0:
		if _face.trigger("salvage"):
			_salute_ready_s = _clock_s + SALUTE_COOLDOWN
		else:
			_salute_s = INF
	_salute_s += dt * float(_seat.tempo)
	_salute = move_toward(_salute, _beat(_salute_s, 0.0, 0.20, 0.49, 0.82), dt * 8.0)

	# Look into the intended turn before the weight of the chest follows.
	# The signed angle is measured against travel, independent of camera yaw.
	var wish: Vector3 = _heading.call() if seated and _heading.is_valid() else Vector3.ZERO
	var side := (v.x * wish.z - v.z * wish.x) / maxf(3.0, speed)
	var steer := signf(side) * smoothstep(0.025, 0.32, absf(side))
	steer *= smoothstep(0.5, 4.5, speed) * (1.0 - _salute)
	var effort := _pace * (1.0 - _salute) if wish != Vector3.ZERO else 0.0
	_gaze = lerpf(_gaze, steer, 1.0 - exp(-15.0 * float(_seat.head_snap) / 1.10 * dt))
	_bank = lerpf(_bank, _gaze if seated else 0.0, 1.0 - exp((-5.5 if seated else -24.0) * dt))
	_push = lerpf(_push, effort, 1.0 - exp((-6.0 if seated else -24.0) * dt))


func step(dt: float, driving: bool) -> void:
	_cooldown_s = maxf(0.0, _cooldown_s - dt)
	if driving and _flight_s == 0.0:
		_face.trigger("launch")
	if driving and _landing_s == 0.0 and _impact > 0.55:
		_face.trigger("touchdown")
	_kick_s += dt
	_flight_s += dt
	var recovery := dt * float(_seat.tempo)
	_landing_s += recovery
	var v: Vector3 = _state.velocity
	# Jolt can report support a tick before the impact impulse arrives.
	_ground_s = _ground_s + dt if _state.grounded else 0.0
	if _ground_s > 0.12:
		_flight_s = INF
	var speed := Vector2(v.x, v.z).length()
	_pace = lerpf(_pace, smoothstep(6.0, 16.0, speed), 1.0 - exp(-7.0 * dt))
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
	if _celebrate and _landing_s >= GRIN_AT and _landing_s - recovery < GRIN_AT:
		_celebrate = _face.trigger("vault_grin")
		_cooldown_s = LOOK_COOLDOWN
	var window: Vector2 = _seat.get("look_window", Vector2(0.16, 0.51))
	var look := _beat(_landing_s, window.x, window.y, 0.94, LOOK_END) if _celebrate else 0.0
	_turn = move_toward(_turn, look, dt * 6.0)
	_drive(dt, driving, v, speed)
	_brace = maxf(launch, _pace * 0.31 * (1.0 - _lift)) * (1.0 - maxf(_turn, _fold))
	# The tail trails low on takeoff, floats up in the fall and catches up
	# after the shoulders stop. Its two joints settle at different rates.
	var trail := _lift * (-0.09 - 0.39 * smoothstep(1.0, 9.0, -v.y))
	var sweep := 0.20 * _pace + trail + 0.27 * launch + 0.44 * _fold - 0.35 * _rebound
	sweep += 0.12 * _turn - 0.18 * _salute - 0.12 * _bank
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
	# The ear hinge stays local to the head through the chin tuck.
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


static func _rise(skel: Skeleton3D, bone: StringName, height: float) -> void:
	if height < 0.001:
		return
	var index := skel.find_bone(bone)
	if index < 0:
		return
	var up := skel.get_bone_global_pose(skel.get_bone_parent(index)).basis.inverse().y
	skel.set_bone_pose_position(index, skel.get_bone_pose_position(index) + up * height)


# The returned left and right weights let the yoke take the paws back
# without snapping the elbows out of their airborne poses.
func pose(skel: Skeleton3D, weight: float, cheering: bool) -> Vector2:
	var motion := _pace + _lift + absf(_tip) + _salute + absf(_gaze) + absf(_bank) + _push
	if weight <= 0.001 or (_landing_s > LOOK_END and _flight_s == INF and motion < 0.001):
		return Vector2.ONE
	var kick := _beat(_kick_s, 0.0, 0.08, 0.15, 0.36) * weight
	# The saluting hand catches the yoke before the other hand pushes off.
	var salute := _salute * weight * (1.0 - kick)
	var bank := _bank * weight * float(_seat.bank)
	# Lead the shoulders until they catch up with the gaze.
	var gaze := clampf(_gaze * (1.0 + absf(_gaze - _bank)), -1.0, 1.0) * weight
	var press := _push * weight
	var turn := _turn * weight
	var left := turn if _seat.get("left_paw", false) else 0.0
	var right := turn - left
	var look := right - left
	var lift := _lift * weight
	var duck := (0.65 * _fold + 0.52 * _brace - 0.23 * _rebound) * weight * float(_seat.crouch)
	duck += 0.15 * press - 0.23 * salute - 0.18 * lift
	if not cheering:
		var rise := 0.046 * lift + 0.030 * turn + 0.026 * _rebound * weight + 0.046 * salute
		_rise(skel, &"spine_01", rise * float(_seat.rise))
	if _seat.has("scope_lift"):
		# The scope clears the round seat while the chest is still compressed.
		var pop := _impact * _beat(_landing_s, 0.095, 0.225, 0.30, 0.46) * weight
		_rise(skel, &"neck", float(_seat.scope_lift) * maxf(pop, maxf(turn, maxf(salute, lift))))
	_rotate(skel, &"spine_01", Vector3(
		-0.44 * duck,
		-0.41 * look - 0.18 * salute,
		-0.07 * lift - 0.37 * bank + 0.14 * salute + 0.19 * kick))
	_rotate(skel, &"spine_02", Vector3(-0.41 * duck, -0.59 * look - 0.33 * salute - 0.25 * bank, -0.13 * look - 0.30 * bank))
	_rotate(skel, &"neck", Vector3(-0.21 * duck, -0.74 * look - 0.66 * salute - 0.38 * gaze, 0.13 * bank))
	_rotate(skel, &"head", Vector3(
		-0.27 * duck + 0.11 * press,
		-1.15 * look - 1.08 * salute - 0.71 * gaze,
		0.10 * lift + 0.15 * look + (0.17 + float(_seat.get("fan", 0.0)) * 0.45) * bank + 0.03 * salute))
	_follow_through(skel, weight, bank, press, lift, duck)
	if _seat.has("roar"):
		_rotate(skel, &"jaw", Vector3.LEFT * float(_seat.roar) * turn)
	var spread := lift * (0.42 if cheering else 1.0)
	var shrug := 0.20 * spread + 0.30 * _rebound * weight - 0.30 * duck
	_rotate(skel, &"shoulder.L", Vector3(0.0, 0.0, -shrug - 0.28 * bank - 0.26 * kick))
	_rotate(skel, &"shoulder.R", Vector3(0.0, 0.0, shrug - 0.28 * bank + 0.22 * salute))
	_rotate(skel, &"upper_arm.L", _seat.air_l * spread + Vector3(0.21, 0.17, 0.0) * kick + _seat.wave * left)
	_rotate(skel, &"upper_arm.R", _seat.air_r * spread + _seat.salute * salute + _seat.wave * right)
	_rotate(skel, &"lower_arm.L", Vector3(0.10, 0.0, 0.28) * spread)
	_rotate(skel, &"lower_arm.R", Vector3(0.18, 0.0, -0.36) * spread + _seat.elbow * salute)
	_rotate(skel, &"hand.R", Vector3(-0.45 * spread + 0.22 * salute, -0.81 * salute, -0.19 * right - 0.39 * salute))
	if _seat.has("strut_kick"):
		# Splay both struts on compression, then catch the yoke again.
		var splay := _impact * _beat(_landing_s, 0.0, 0.07, 0.135, 0.30) * weight
		var recoil: Vector3 = _seat.strut_kick * splay
		_rotate(skel, &"upper_arm.L", recoil)
		_rotate(skel, &"upper_arm.R", recoil * Vector3(1, -1, -1))
		lift = maxf(lift, splay)
	return Vector2(1.0 - maxf(lift, maxf(kick, left)), 1.0 - maxf(lift, maxf(right, salute)))


func _follow_through(skel: Skeleton3D, weight: float, bank: float, press: float, lift: float, duck: float) -> void:
	var pin := float(_seat.ear_pin)
	if pin > 0.0:
		var splay := (0.43 * _brace + 0.14 * _lift) * weight + 0.25 * press
		_pin_ear(skel, &"ear.L", splay - 0.22 * bank + pin * _ear(_landing_s, 0.0) * weight)
		_pin_ear(skel, &"ear.R", -splay - 0.22 * bank - pin * _ear(_landing_s, 0.095) * weight)
	if _seat.has("tail"):
		var sweep: Vector3 = _seat.tail * _brush
		sweep.y += float(_seat.get("tail_lift", 0.0)) * _lift
		_rotate(skel, &"tail.01", sweep * weight)
		if _seat.has("tip"):
			_rotate(skel, &"tail.02", _seat.tip * _tip * weight)
	if _seat.has("fan"):
		var fan := float(_seat.fan)
		var flare := maxf(lift, maxf(_turn, _salute) * weight)
		_rotate(skel, &"crest", Vector3(fan * (flare - duck * 1.70), 0.0, -0.18 * bank))
		_rotate(skel, &"hand.L", Vector3(fan * lift, 0.0, -fan * lift))
		_rotate(skel, &"hand.R", Vector3(fan * lift, 0.0, fan * lift))
	if _seat.has("claws"):
		var rake := float(_seat.claws) * (maxf(lift, _turn * weight) - duck)
		_rotate(skel, &"curl.L", Vector3(rake, 0.0, -0.42 * rake))
		_rotate(skel, &"curl.R", Vector3(rake, 0.0, 0.42 * rake))
