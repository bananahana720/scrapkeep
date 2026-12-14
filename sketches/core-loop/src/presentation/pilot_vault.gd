extends RefCounted

const Motion := preload("res://src/presentation/pilot_motion.gd")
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
var _boost_s := INF
var _rail_s := INF
var _rail := 0.0
var _rush := 0.0
var _stride := 0.0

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
	SignalLifetime.listen(owner, events.boosted, _boosted)
	SignalLifetime.listen(owner, events.dashed, _boosted)
	SignalLifetime.listen(owner, events.world_fact, _ride)


func reset() -> void:
	_scrap.reset()
	_clock_s = 0.0
	_salute_s = INF
	_salute = 0.0
	_salute_ready_s = 0.0
	_gaze = 0.0
	_bank = 0.0
	_push = 0.0
	_boost_s = INF
	_rail_s = INF
	_rail = 0.0
	_rush = 0.0
	_stride = 0.0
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


func _boosted(_direction: Vector3) -> void:
	if _boost_s > 0.42:
		_boost_s = 0.0


func _ride(kind: String, _at: Vector3) -> void:
	# Both the park cables and Rivet's grind announce this mount.
	if kind == "ride_grapple_line":
		_rail_s = 0.0
		_flight_s = INF


func _vaulted(_at: Vector3, _speed: float) -> void:
	_jumped(true)
	_kick_s = 0.0


func _jumped(air: bool) -> void:
	# A wall kick can also emit jumped in this same tick.
	if not air:
		_kick_s = INF
	_rail_s = INF
	_boost_s = INF
	_flight_s = 0.0
	_ground_s = 0.0
	_landing_s = INF
	_celebrate = false


func _landed(speed: float) -> void:
	_rail_s = INF
	_boost_s = INF
	if _landing_s < 0.30 or speed < 5.0 or (_celebrate and _landing_s < LOOK_END and speed < HARD_LANDING):
		return
	_celebrate = _flight_s < INF and _flight_s >= 0.28 and speed >= HARD_LANDING and _cooldown_s <= 0.0
	_flight_s = INF
	_landing_s = 0.0
	_impact = smoothstep(3.5, 10.5, speed)


# Keep one hand on the controls when a scrap streak earns a salute.
func _collected(_amount: int, _at: Vector3, _total: int) -> void:
	_scrap.bump(roundi(_clock_s * 1000.0))
	if _scrap.length != 3 or _clock_s < _salute_ready_s or _ground_s < 0.16:
		return
	_salute_s = 0.0


func yoke_roll() -> float:
	return -0.43 * _bank * _seat.bank - 0.20 * _rail * signf(_seat.balance.y)


func _drive(dt: float, driving: bool, v: Vector3, speed: float) -> void:
	_clock_s += dt
	var free: bool = driving and _flight_s == INF and _turn < 0.01 and _landing_s >= 0.32
	if free and (_boost_s == 0.0 or _rail_s == 0.0):
		_face.trigger("rush")
	_boost_s += dt
	_rail_s += dt
	var grinding: bool = _rail_s < 1.20 or (_rail_s < 4.0 and not _state.grounded and absf(v.y) < 3.0)
	var balance := smoothstep(4.0, 11.0, speed) if free and (grinding or _state.carving) else 0.0
	_rail = move_toward(_rail, balance, dt * (5.0 if free else 12.0))
	var seated: bool = free and _state.grounded and _rail < 0.01
	if not seated:
		_salute_s = INF
	elif _salute_s == 0.0:
		if _face.trigger("salvage"):
			_salute_ready_s = _clock_s + SALUTE_COOLDOWN
		else:
			_salute_s = INF
	_salute_s += dt * float(_seat.tempo)
	_salute = move_toward(_salute, Motion.beat(_salute_s, 0.0, 0.20, 0.49, 0.82), dt * 8.0)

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
	# One shoulder leads each push. Counting distance lets the rhythm subside
	# as the ball slows without a second idle loop running at rest.
	var burst := Motion.beat(_boost_s, 0.0, 0.12, 0.44, 0.84)
	var speed_tuck := smoothstep(9.5, 16.5, speed) * _push
	var effort_now := maxf(speed_tuck, burst) * (1.0 - maxf(_salute, _rail)) if free else 0.0
	_rush = move_toward(_rush, effort_now, dt * 9.0)
	_stride = fmod(_stride + minf(speed, 20.0) * dt * 0.63 * float(_seat.tempo), TAU)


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
	var launch := Motion.beat(_flight_s, 0.0, 0.055, 0.115, 0.25)
	var aloft: bool = not _state.grounded and _landing_s > 0.35 and _rail < 0.01
	var hang := smoothstep(0.105, 0.26, _flight_s) if aloft else 0.0
	if _flight_s == INF:
		hang *= smoothstep(2.0, 8.0, absf(v.y))
	_lift = lerpf(_lift, hang * (1.0 - 0.55 * smoothstep(6.0, 14.0, -v.y)), 1.0 - exp(-18.0 * dt))
	_fold = _impact * Motion.beat(_landing_s, 0.0, 0.055, 0.145, 0.32)
	_rebound = _impact * Motion.beat(_landing_s, 0.17, 0.32, 0.36, 0.57)
	if not driving:
		_celebrate = false
	if _celebrate and _landing_s >= GRIN_AT and _landing_s - recovery < GRIN_AT:
		_celebrate = _face.trigger("vault_grin")
		_cooldown_s = LOOK_COOLDOWN
	var window: Vector2 = _seat.get("look_window", Vector2(0.16, 0.51))
	var look := Motion.beat(_landing_s, window.x, window.y, 0.94, LOOK_END) if _celebrate else 0.0
	_turn = move_toward(_turn, look, dt * 6.0)
	_drive(dt, driving, v, speed)
	_brace = maxf(launch, _pace * 0.31 * (1.0 - _lift)) * (1.0 - maxf(_turn, _fold))
	# The tail trails low on takeoff, floats up in the fall and catches up
	# after the shoulders stop. Its two joints settle at different rates.
	var trail := _lift * (-0.09 - 0.39 * smoothstep(1.0, 9.0, -v.y))
	var sweep := 0.20 * _pace + trail + 0.27 * launch + 0.44 * _fold - 0.35 * _rebound
	sweep += 0.12 * _turn - 0.18 * _salute - 0.12 * _bank
	sweep += 0.22 * _rush - 0.28 * _rail + 0.09 * _rush * sin(_stride)
	_brush = lerpf(_brush, sweep, 1.0 - exp(-14.0 * dt))
	_tip = lerpf(_tip, _brush, 1.0 - exp(-6.0 * dt))


func _ear(time: float, delay: float) -> float:
	var pin := Motion.beat(time, 0.0, 0.05, 0.12 + delay, 0.235 + delay)
	var flick := Motion.beat(time, 0.18 + delay, 0.26 + delay, 0.285 + delay, 0.42 + delay)
	return (pin - 0.24 * flick) * _impact


# The returned left and right weights let the yoke take the paws back
# without snapping the elbows out of their airborne poses.
func pose(skel: Skeleton3D, weight: float, cheering: bool) -> Vector2:
	var motion := _pace + _lift + absf(_tip) + _salute + absf(_gaze) + absf(_bank) + _push + _rush + _rail
	if weight <= 0.001 or (_landing_s > LOOK_END and _flight_s == INF and motion < 0.001):
		return Vector2.ONE
	var kick := Motion.beat(_kick_s, 0.0, 0.08, 0.15, 0.36) * weight
	# The saluting hand catches the yoke before the other hand pushes off.
	var salute := _salute * weight * (1.0 - kick)
	var flick := Motion.beat(_salute_s, 0.16, 0.32, 0.39, 0.60) * salute
	var bank := _bank * weight * float(_seat.bank)
	# Lead the shoulders until they catch up with the gaze.
	var gaze := clampf(_gaze * (1.0 + absf(_gaze - _bank)), -1.0, 1.0) * weight
	var press := _push * weight
	var turn := _turn * weight
	var left := turn if _seat.get("left_paw", false) else 0.0
	var right := turn - left
	var look := right - left
	var lift := _lift * weight
	var rush := _rush * weight
	var rail := _rail * weight * (1.0 - kick)
	# Even at top speed the initial shove rocks the chest back, then
	# the shoulders settle into a low, sustained racing crouch.
	var shove := Motion.beat(_boost_s, 0.0, 0.065, 0.12, 0.26) * rush
	var crouch := Motion.beat(_boost_s, 0.12, 0.28, 0.44, 0.77) * rush
	var reach: Vector3 = _seat.balance * rail
	var counter := signf(_seat.balance.y) * rail
	var stride := sin(_stride) * rush
	var drive: Vector3 = _seat.rush * rush
	var duck := (0.65 * _fold + 0.52 * _brace - 0.23 * _rebound) * weight * float(_seat.crouch)
	duck += 0.15 * press - 0.23 * salute - 0.18 * lift
	duck += drive.x + 0.09 * stride - 0.16 * rail - 0.44 * shove + 0.12 * crouch
	if not cheering:
		var rise := 0.046 * lift + 0.030 * turn + 0.026 * _rebound * weight + 0.046 * salute
		rise += 0.048 * rail + 0.030 * absf(stride) + 0.035 * flick
		rise -= 0.074 * crouch
		Motion.rise(skel, &"spine_01", rise * float(_seat.rise))
	if _seat.has("scope_lift"):
		# The scope clears the round seat while the chest is still compressed.
		var pop := _impact * Motion.beat(_landing_s, 0.095, 0.225, 0.30, 0.46) * weight
		var extend := maxf(maxf(pop, rail), maxf(turn, maxf(salute, lift)))
		Motion.rise(skel, &"neck", float(_seat.scope_lift) * extend)
	Motion.rotate(skel, &"spine_01", Vector3(
		-0.44 * duck,
		-0.41 * look - 0.18 * salute + drive.y,
		-0.07 * lift - 0.37 * bank + 0.14 * salute + 0.19 * kick - 0.34 * counter + 0.10 * stride))
	Motion.rotate(skel, &"spine_02", Vector3(
		-0.41 * duck, -0.59 * look - 0.33 * salute - 0.25 * bank - 0.44 * counter,
		-0.13 * look - 0.30 * bank - 0.17 * counter))
	Motion.rotate(skel, &"neck", Vector3(-0.21 * duck + 0.44 * drive.x,
		-0.74 * look - 0.66 * salute - 0.38 * gaze - 0.45 * drive.y, 0.13 * bank))
	Motion.rotate(skel, &"head", Vector3(
		-0.27 * duck + 0.11 * press + drive.x,
		-1.15 * look - 1.08 * salute - 0.71 * gaze - 0.55 * drive.y - 0.34 * counter,
		0.10 * lift + 0.15 * look + (0.17 + float(_seat.get("fan", 0.0)) * 0.45) * bank + 0.03 * salute + drive.z + 0.38 * counter))
	_follow_through(skel, weight, bank, press, lift, duck)
	if _seat.has("roar"):
		Motion.rotate(skel, &"jaw", Vector3.LEFT * float(_seat.roar) * turn)
	var spread := lift * (0.42 if cheering else 1.0)
	var shrug := 0.20 * spread + 0.30 * _rebound * weight - 0.30 * duck + 0.55 * rush
	Motion.rotate(skel, &"shoulder.L", Vector3(0.0, 0.0, -shrug - 0.28 * bank - 0.26 * kick))
	Motion.rotate(skel, &"shoulder.R", Vector3(0.0, 0.0, shrug - 0.28 * bank + 0.22 * salute))
	Motion.rotate(skel, &"upper_arm.L", _seat.air_l * spread + Vector3(0.21, 0.17, 0.0) * kick + _seat.wave * left)
	Motion.rotate(skel, &"upper_arm.R", _seat.air_r * spread + _seat.salute * salute + _seat.wave * right)
	Motion.rotate(skel, &"lower_arm.L", Vector3(0.10, 0.0, 0.28) * spread)
	Motion.rotate(skel, &"lower_arm.R", Vector3(0.18, 0.0, -0.36) * spread + _seat.elbow * salute + _seat.wave * (0.39 * flick))
	Motion.rotate(skel, &"hand.R", Vector3(-0.45 * spread + 0.22 * salute, -0.81 * salute, -0.19 * right - 0.39 * salute + 0.08 * flick))
	if reach.y > 0.0:
		Motion.rotate(skel, &"upper_arm.L", reach)
		left = maxf(left, rail)
	elif reach.y < 0.0:
		Motion.rotate(skel, &"upper_arm.R", reach)
		right = maxf(right, rail)
	if _seat.has("strut_kick"):
		# Splay both struts on compression, then catch the yoke again.
		var splay := _impact * Motion.beat(_landing_s, 0.0, 0.07, 0.135, 0.30) * weight
		var recoil: Vector3 = _seat.strut_kick * splay
		Motion.rotate(skel, &"upper_arm.L", recoil)
		Motion.rotate(skel, &"upper_arm.R", recoil * Vector3(1, -1, -1))
		lift = maxf(lift, splay)
	return Vector2(1.0 - maxf(lift, maxf(kick, left)), 1.0 - maxf(lift, maxf(right, salute)))


func _follow_through(skel: Skeleton3D, weight: float, bank: float, press: float, lift: float, duck: float) -> void:
	var pin := float(_seat.ear_pin)
	if pin > 0.0:
		var splay := (0.43 * _brace + 0.14 * _lift + 0.49 * pin * _rush) * weight + 0.25 * press
		Motion.pin_ear(skel, &"ear.L", splay - 0.22 * bank + pin * _ear(_landing_s, 0.0) * weight)
		Motion.pin_ear(skel, &"ear.R", -splay - 0.22 * bank - pin * _ear(_landing_s, 0.095) * weight)
	if _seat.has("tail"):
		var sweep: Vector3 = _seat.tail * _brush
		sweep.y += float(_seat.get("tail_lift", 0.0)) * _lift
		Motion.rotate(skel, &"tail.01", sweep * weight)
		if _seat.has("tip"):
			Motion.rotate(skel, &"tail.02", _seat.tip * _tip * weight)
	if _seat.has("fan"):
		var fan := float(_seat.fan)
		var flare := maxf(lift, maxf(_turn, _salute) * weight)
		Motion.rotate(skel, &"crest", Vector3(fan * (flare - duck * 1.70), 0.0, -0.18 * bank))
		Motion.rotate(skel, &"hand.L", Vector3(fan * lift, 0.0, -fan * lift))
		Motion.rotate(skel, &"hand.R", Vector3(fan * lift, 0.0, fan * lift))
	if _seat.has("claws"):
		var rake := float(_seat.claws) * (maxf(lift, _turn * weight) - duck)
		Motion.rotate(skel, &"curl.L", Vector3(rake, 0.0, -0.42 * rake))
		Motion.rotate(skel, &"curl.R", Vector3(rake, 0.0, 0.42 * rake))
