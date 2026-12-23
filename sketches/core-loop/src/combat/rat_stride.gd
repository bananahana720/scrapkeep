extends "res://src/combat/planted_stride.gd"

const SOLES := [Vector3(-0.46, -1.5, 0.04), Vector3(0.46, -1.5, 0.04)]
const KICK_RATE := 13.0

var ears := Transform3D.IDENTITY
var bank := 0.0
var shoulders := Transform3D.IDENTITY
var hips := Transform3D.IDENTITY
var _swing := 0.0
var _root: Node3D
var _claws: MeshInstance3D
var _pair: PawPair
var _last := Vector3.INF
var _loaded := false
var _kicked := 0.0


func _init(root: Node3D, boot: Mesh, claws: MeshInstance3D) -> void:
	super(SOLES, 1.08, 0.48, Vector2(0.42, -0.24))
	_root = root
	_claws = claws
	_pair = PawPair.new(boot)
	root.add_child(_pair)
	reset()


func reset() -> void:
	_last = Vector3.INF
	_loaded = false
	_reach(0.0)
	bank = 0.0
	shoulders = Transform3D.IDENTITY
	hips = Transform3D.IDENTITY
	ears = Transform3D.IDENTITY
	super()


func pose(delta: float, at: Vector3, running: bool, brace: float, trail: float, amount: float) -> void:
	if brace > 0.0 or trail > 0.0:
		if not _loaded:
			reset()
			_loaded = true
		for index in 2:
			var side := -1.0 if index == 0 else 1.0
			var spread := Vector3(side * 0.18, 0.0, side * 0.26) * brace
			var kick := Vector3(0.0, 0.27 + side * 0.14, 0.76 + side * 0.21) * trail
			_place(index, SOLES[index] + (spread + kick) * amount, trail * amount)
		return
	if _loaded:
		reset()
	var motion := at - _last if _last.is_finite() else Vector3.ZERO
	_last = at
	if _mix == 0.0 and (not running or amount == 0.0 or motion.is_zero_approx()):
		return
	advance(delta, motion, _root.global_transform, amount if running else 0.0)
	if _mix > 0.0:
		var swing := -cos(PI * _phase) * _mix
		_reach(swing)
		# The pelvis drops and counter-twists over each planted paw while the shoulder yoke swings ahead.
		var twist := cos(PI * (_phase - 0.14)) * _mix
		var dip := cos(TAU * (_phase - 0.16)) * _mix
		var roll := cos(PI * (_phase - 0.16)) * _mix
		shoulders = Transform3D(Basis(Vector3.BACK, bank * 1.12) * Basis(Vector3.UP, 0.44 * twist), weight)
		hips = Transform3D(Basis(Vector3.UP, -0.20 * twist) * Basis(Vector3.RIGHT, -0.04 * dip), Vector3.ZERO)
		ears = Transform3D(Basis(Vector3.BACK, 0.28 * roll) * Basis(Vector3.RIGHT, -0.44 * dip), Vector3.DOWN * 0.15 * dip)


# Both legs tread the air in turn.
func kick(delta: float, amount: float) -> void:
	_loaded = true
	_kicked += delta
	for index in 2:
		var beat := sin(_kicked * KICK_RATE + index * PI)
		_place(index, SOLES[index] + Vector3(0.0, 0.2 + 0.2 * beat, 0.6 * beat) * amount, beat * amount)
	_reach(sin(_kicked * KICK_RATE) * amount)


func _reach(swing: float) -> void:
	if swing == _swing:
		return
	if swing > 0.0 or _swing > 0.0:
		_claws.set_blend_shape_value(0, maxf(swing, 0.0))
	if swing < 0.0 or _swing < 0.0:
		_claws.set_blend_shape_value(1, maxf(-swing, 0.0))
	_swing = swing


func _place(index: int, point: Vector3, roll: float) -> void:
	var hip: Vector3 = SOLES[index] + Vector3.UP * 1.15 + weight
	bank = -weight.x * 0.8
	hip.y += SOLES[index].x * bank
	var leg := Basis(Vector3.RIGHT, -0.43 * roll)
	leg.y = (hip - point) / 1.15
	_pair.place(index, Transform3D(leg, point))


class PawPair extends MultiMeshInstance3D:
	# Keep the two local poses available even on the headless renderer.
	var _poses: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]

	func _init(boot: Mesh) -> void:
		name = "Paws"
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		multimesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = boot
		multimesh.instance_count = 2

	func place(index: int, pose: Transform3D) -> void:
		if pose != _poses[index]:
			_poses[index] = pose
			multimesh.set_instance_transform(index, pose)

	func paw_pose(index: int) -> Transform3D:
		return _poses[index]
