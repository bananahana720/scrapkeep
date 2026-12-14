extends RefCounted

var weight := Vector3.ZERO
var _soles: Array
var _step: float
var _lift: float
var _sway: Vector2
var _anchors := [Vector3.ZERO, Vector3.ZERO]
var _phase := 0.5
var _mix := 0.0
var _heading := Vector3.ZERO


func _init(soles: Array, step: float, lift: float, sway: Vector2) -> void:
	_soles = soles
	_step = step
	_lift = lift
	_sway = sway


func reset() -> void:
	weight = Vector3.ZERO
	_mix = 0.0
	_phase = 0.5
	_heading = Vector3.ZERO
	for index in 2:
		_place(index, _soles[index], 0.0)


func advance(delta: float, motion: Vector3, frame: Transform3D, amount: float) -> void:
	motion.y = 0.0
	var distance := motion.length()
	if distance < 0.0001 or distance > _step:
		amount = 0.0
	if _mix == 0.0 and amount == 0.0:
		return
	if _mix == 0.0:
		for index in 2:
			_anchors[index] = frame * _soles[index] - motion
	_mix = move_toward(_mix, amount, delta * 9.0)
	if _mix == 0.0:
		reset()
		return
	var travel := distance / _step if amount > 0.0 else 0.0
	if travel > 0.0:
		_heading = motion / distance
	_phase = fmod(_phase + travel, 2.0)
	var sway := sin(PI * _phase) * _mix
	weight = Vector3(-_sway.x * sway, _sway.y * absf(sway), 0.0)
	var inverse := frame.affine_inverse()
	for index in 2:
		var phase := fmod(_phase + index, 2.0)
		var sole: Vector3 = frame * _soles[index]
		var anchor: Vector3 = _anchors[index]
		if phase < travel:
			anchor = sole + _heading * _step * (0.5 - phase)
			_anchors[index] = anchor
		var swing := clampf(phase - 1.0, 0.0, 1.0)
		if swing > 0.0:
			var landing := sole + _heading * _step * (1.5 - swing)
			anchor = anchor.lerp(landing, smoothstep(0.0, 1.0, swing))
		anchor.y = sole.y + _lift * sin(PI * swing)
		var offset: Vector3 = (inverse * anchor - _soles[index]).limit_length(_step * 0.73)
		_place(index, _soles[index] + offset * _mix, sin(TAU * swing) * _mix)


func _place(_index: int, _point: Vector3, _roll: float) -> void:
	pass
