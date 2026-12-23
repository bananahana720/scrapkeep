extends RefCounted

const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")


const TURN_RATE := 6.0
const CATCH := 0.04
const WALK_REF := 3.8
const LEAN_TRAVEL := 0.07
const LEAN_LAG := 0.09
const LEAN_MAX := 0.16
const SPEED_FOLLOW := 6.0
const TILT_FOLLOW := 14.0
const SETTLED := 0.002
const STEP_LENGTH := 0.7
const STEP_LIFT := 0.06
const STEP_ROLL := 0.095
const GROUND_FOLLOW := 12.0
const GROUND_MAX := 0.6
const GLANCE := 0.6
const HOP_LIFT := 0.14
const HOP := 0.3
const FLINCH_RISE := 0.03
const FLINCH_DURATION := 0.26
const FLINCH_ANGLE := 0.31
const FLINCH_KICK := 0.17
const BANK_GAIN := 0.048
const BANK_MAX := 0.145
const STEP_SMOOTH := 0.0
const STEP_24 := 24.0
const STEP_30 := 30.0
const STEP_RATES := [STEP_SMOOTH, STEP_24, STEP_30]
const STEP_HZ := STEP_30


static func effective_step_hz(rate := STEP_HZ) -> float:
	if MotionPrefs.reduced_motion or EnemyMotion.motion_scale <= 0.0 or rate <= 0.0:
		return 0.0
	return rate

var steps := true
var step_hz := STEP_HZ
var tilt := Transform3D.IDENTITY
var turn := Transform3D.IDENTITY

var _yaw := 0.0
var _aim := NAN
var _catching := false
var _committed := NAN
var _root_yaw := NAN
var _felt := Vector3.ZERO
var _tilt := Vector3.ZERO
var _travel := 0.0
var _step_mix := 0.0
var _glance := 0.0
var _glance_left := 0.0
var _hop_age := -1.0
var _ground := Vector3.UP
var _recoil_dir := Vector3.ZERO
var _recoil_age := -1.0
var _recoil_strength := 0.0
var _bank := 0.0
var _step_clock := 0.0
var _step_bucket := -1
var _held_tilt := Transform3D.IDENTITY
var _held_turn := Transform3D.IDENTITY
var _held_root := 0.0
var _has_held := false


func aim(yaw: float) -> void:
	_aim = yaw
	_catching = false


func glance(yaw: float) -> void:
	_glance = yaw
	_glance_left = GLANCE


func hop() -> void:
	_hop_age = 0.0


func flinch(direction: Vector3, strength := 1.0) -> void:
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.0001:
		flat = Vector3(sin(_yaw), 0.0, cos(_yaw))
	_recoil_dir = flat.normalized()
	_recoil_strength = clampf(strength, 0.15, 1.5)
	_recoil_age = 0.0


func flinching() -> bool:
	return _recoil_age >= 0.0 and _recoil_age < FLINCH_DURATION


func hold() -> void:
	_aim = NAN
	_glance_left = 0.0


# The visible body settles on `yaw` at once. The solid one takes most of the wind-up to turn there.
func committed(yaw: float) -> void:
	_catching = true
	_committed = yaw
	_aim = NAN
	_has_held = false


func step(delta: float, body: Node3D, velocity: Vector3, foot: float, walking := true, ground := Vector3.UP, girth := 0.0) -> void:
	tilt = Transform3D.IDENTITY
	turn = Transform3D.IDENTITY
	if not EnemyMotion.active() or delta <= 0.0:
		_aim = NAN
		_step_clock = 0.0
		_step_bucket = -1
		_has_held = false
		return
	var root_yaw := body.global_basis.get_euler().y
	if not is_nan(_root_yaw):
		_yaw = wrapf(_yaw - angle_difference(_root_yaw, root_yaw), -PI, PI)
	_root_yaw = root_yaw
	var prev_yaw := _yaw
	_glance_left = maxf(0.0, _glance_left - delta)
	if _glance_left > 0.0 and not _catching:
		_aim = _glance
	if not is_nan(_aim):
		var want := angle_difference(root_yaw, _aim)
		_yaw += clampf(angle_difference(_yaw, want), -TURN_RATE * delta, TURN_RATE * delta)
	elif _catching:
		var left := 0.0 if is_nan(_committed) else angle_difference(root_yaw, _committed)
		if absf(left) < 0.001:
			_committed = NAN
			left = 0.0
		_yaw = left + angle_difference(left, _yaw) * exp(-delta / CATCH)
		if absf(_yaw) < 0.001:
			_yaw = 0.0
	_aim = NAN
	var yaw_rate := angle_difference(prev_yaw, _yaw) / delta
	var spin := Basis(Vector3.UP, _yaw)
	var scale := EnemyMotion.motion_scale
	var planar := Vector3(velocity.x, 0.0, velocity.z)
	_felt = _felt.lerp(planar, 1.0 - exp(-SPEED_FOLLOW * delta))
	var goal := (_felt * LEAN_TRAVEL - (planar - _felt) * LEAN_LAG) / WALK_REF
	goal = goal.limit_length(LEAN_MAX)
	_tilt = _tilt.lerp(goal, 1.0 - exp(-TILT_FOLLOW * delta))
	if goal.length() < SETTLED and _tilt.length() < SETTLED:
		_tilt = Vector3.ZERO
		_felt = planar
	var speed := planar.length()
	_step_mix = move_toward(_step_mix, clampf(speed / WALK_REF, 0.0, 1.0) if steps and walking else 0.0, delta * 6.0)
	if walking:
		_travel = fmod(_travel + speed * delta, STEP_LENGTH * 2.0)
	var phase := PI * _travel / STEP_LENGTH
	var lift := STEP_LIFT * absf(sin(phase)) * _step_mix * scale
	if _hop_age >= 0.0:
		lift += HOP_LIFT * sin(PI * _hop_age / HOP) * scale
		_hop_age += delta
		if _hop_age >= HOP:
			_hop_age = -1.0
	var target_bank := clampf(-yaw_rate * BANK_GAIN * clampf(speed / WALK_REF, 0.0, 1.0), -BANK_MAX, BANK_MAX) if walking else 0.0
	_bank = lerpf(_bank, target_bank, 1.0 - exp(-10.0 * delta))
	if absf(_bank) < 0.0005 and absf(target_bank) < 0.0005:
		_bank = 0.0
	var recoil_k := 0.0
	var is_flinching := _recoil_age >= 0.0
	if is_flinching:
		if _recoil_age < FLINCH_RISE:
			recoil_k = _recoil_age / FLINCH_RISE
		else:
			var rem := clampf((_recoil_age - FLINCH_RISE) / (FLINCH_DURATION - FLINCH_RISE), 0.0, 1.0)
			recoil_k = (1.0 - rem * rem * (3.0 - 2.0 * rem)) - 0.16 * sin(PI * rem) * (1.0 - rem)
		_recoil_age += delta
		if _recoil_age >= FLINCH_DURATION:
			_recoil_age = -1.0
	var recoil_offset := Vector3.ZERO
	var recoil_basis := Basis.IDENTITY
	if absf(recoil_k) > 0.0001 and scale > 0.0 and _recoil_dir.length_squared() > 0.0001:
		var local_dir := body.global_basis.inverse() * _recoil_dir
		local_dir.y = 0.0
		if local_dir.length_squared() > 0.0001:
			local_dir = local_dir.normalized()
			recoil_offset = local_dir * (FLINCH_KICK * _recoil_strength * recoil_k * scale)
			var recoil_axis := Vector3.UP.cross(local_dir)
			if recoil_axis.length_squared() > 0.0001:
				recoil_basis = Basis(recoil_axis.normalized(), FLINCH_ANGLE * _recoil_strength * recoil_k * scale)
	var roll := (STEP_ROLL * sin(phase) * _step_mix + _bank) * scale
	var raw_turn := Transform3D(spin * Basis(Vector3.BACK, roll), Vector3(recoil_offset.x, lift, recoil_offset.z))
	var pivot := Vector3(0.0, -foot, 0.0)
	var lay := Basis.IDENTITY
	var sink := 0.0
	if ground.length_squared() > 0.0:
		var followed := _ground.lerp(ground.normalized(), 1.0 - exp(-GROUND_FOLLOW * delta))
		_ground = followed.normalized() if followed.length_squared() > 0.000001 else ground.normalized()
	var slope := minf(_ground.angle_to(Vector3.UP), GROUND_MAX)
	if slope > 0.001:
		var up := body.global_basis.inverse() * _ground
		lay = Basis(Vector3.UP.cross(up).normalized(), slope)
		sink = girth * (1.0 / cos(slope) - 1.0)
	var angle := _tilt.length() * scale
	var lean := Basis.IDENTITY
	if angle > 0.0001:
		var local := body.global_basis.inverse() * _tilt
		lean = Basis(Vector3.UP.cross(local).normalized(), angle)
	var raw_tilt := Transform3D.IDENTITY
	if slope > 0.001 or angle > 0.0001 or recoil_basis != Basis.IDENTITY:
		raw_tilt = Transform3D(Basis.IDENTITY, pivot + Vector3.DOWN * sink) * Transform3D(lay * lean * recoil_basis, Vector3.ZERO) * Transform3D(Basis.IDENTITY, -pivot)
	var hz := effective_step_hz(step_hz)
	if hz <= 0.0 or is_flinching:
		_step_clock = 0.0
		_step_bucket = -1
		_has_held = false
		turn = raw_turn
		tilt = raw_tilt
	else:
		var bucket := int(floorf(_step_clock * hz + 1e-6))
		_step_clock += delta
		if not _has_held or bucket != _step_bucket:
			_held_turn = raw_turn
			_held_tilt = raw_tilt
			_held_root = root_yaw
			_step_bucket = bucket
			_has_held = true
		turn = unturned(angle_difference(_held_root, root_yaw)) * _held_turn
		tilt = _held_tilt


# What is drawn looks where it looked, however far the solid body turned under it.
func unturned(by: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, -by), Vector3.ZERO) if EnemyMotion.active() else Transform3D.IDENTITY


func yaw() -> float:
	return _yaw
