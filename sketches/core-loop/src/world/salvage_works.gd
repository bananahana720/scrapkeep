extends Node3D

const Hardware := preload("res://src/world/salvage_hardware.gd")
const Shower := preload("res://src/world/salvage_shower.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

const PRIME_M := 38.0
const REST_M := 44.0
const PRIME_S := 0.42
const OPEN_S := 0.58
const COOL_S := 1.45
const TRAVEL_M := 4.8

var _right: MeshInstance3D
var _left: MeshInstance3D
var _seals: Array[MeshInstance3D] = []
var _hardware: Array[MeshInstance3D] = []
var _primed := false
var _turn := 0.0
var _age := -1.0
var _calm := false
# How hot its iron still is, 1 to 0.04.
var glow := 1.0


func build(depleted := false) -> void:
	_age = COOL_S if depleted else -1.0
	name = "SalvageWorks"
	_hardware.append(Hardware.part(self, "PenstockArch", Hardware.new().arch, 420.0, true))
	_hardware.append(Hardware.part(self, "PressureRace", Hardware.new().race, 220.0, true))
	_right = Hardware.part(self, "PressureJaw", Hardware.new().jaw, 420.0, true)
	_left = _right.duplicate()
	_left.name = "ReturnJaw"
	add_child(_left)
	_hardware.append_array([_right, _left])
	for side: float in [-1.0, 1.0]:
		var seal := Hardware.badge(self, "diamond", 220.0)
		seal.name = "LockSeal" if side > 0.0 else "ReturnSeal"
		seal.position = Hardware.CENTRE + Vector3.BACK * side * 2.42
		_seals.append(seal)
	_hardware.append_array(_seals)
	_apply()


func prompt_offset() -> Vector3:
	return global_basis.x * Hardware.CHANNEL_X


func release(side: float) -> void:
	_age = COOL_S if MotionPrefs.reduced_motion else 0.0
	_apply()
	Shower.spill(self, Hardware.CENTRE + Vector3.BACK * side * 2.72, side)


func step(delta: float, distance_sq: float) -> void:
	var calm := MotionPrefs.reduced_motion or FlashGuard.on
	if _age < 0.0:
		var reach := REST_M if _primed else PRIME_M
		_primed = distance_sq <= reach * reach
		var target := 1.0 if _primed else 0.0
		if _turn == target and calm == _calm:
			return
		_turn = target if calm else move_toward(_turn, target, delta / PRIME_S)
	elif _age < COOL_S:
		_age = COOL_S if MotionPrefs.reduced_motion else minf(COOL_S, _age + delta)
	elif calm == _calm:
		return
	_apply()


func _apply() -> void:
	_calm = MotionPrefs.reduced_motion or FlashGuard.on
	var t := smoothstep(0.05, OPEN_S, _age)
	var lift := 0.35 * sin(t * PI)
	_right.position = Hardware.CENTRE + Vector3(TRAVEL_M * t, lift, 0)
	_left.position = Hardware.CENTRE + Vector3(-TRAVEL_M * t, lift, 0)
	_right.rotation.z = -0.36 * t
	_left.rotation.z = PI + 0.36 * t
	# The square key makes one quarter turn as the rider approaches, then unseats.
	var priming := smoothstep(0.0, 1.0, _turn)
	var snap := smoothstep(0.01, 0.24, _age)
	for seal in _seals:
		seal.visible = snap < 1.0
		seal.rotation.z = (priming + snap) * PI * 0.5
		seal.scale = Vector3.ONE * maxf(0.02, (1.21 + 0.35 * priming) * (1.0 - snap) + 0.45 * sin(snap * PI))
	glow = 1.0 - smoothstep(0.4, COOL_S, _age) * 0.96
	var stroke := smoothstep(0.0, 0.12, _age) * (1.0 - smoothstep(0.12, 0.66, _age))
	for child in _hardware:
		child.set_instance_shader_parameter("motion", 0.0 if _calm or _age >= COOL_S else 1.0)
		child.set_instance_shader_parameter("lit", glow)
		child.set_instance_shader_parameter("stroke", FlashGuard.spike(0.0, stroke))
