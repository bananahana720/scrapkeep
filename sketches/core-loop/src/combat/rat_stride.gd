extends "res://src/combat/planted_stride.gd"

const SOLES := [Vector3(-0.46, -1.5, 0.04), Vector3(0.46, -1.5, 0.04)]

var ears := Transform3D.IDENTITY
var _root: Node3D
var _claws: MeshInstance3D
var _paws: Array[Node3D] = []
var _pair := MultiMesh.new()
var _last := Vector3.INF
var _loaded := false


func _init(root: Node3D, boot: Mesh, claws: MeshInstance3D) -> void:
	super(SOLES, 1.08, 0.44, Vector2(0.23, 0.17))
	_root = root
	_claws = claws
	_pair.transform_format = MultiMesh.TRANSFORM_3D
	_pair.mesh = boot
	_pair.instance_count = 2
	var shoes := MultiMeshInstance3D.new()
	shoes.name = "Paws"
	shoes.multimesh = _pair
	shoes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(shoes)
	for index in 2:
		var paw := Node3D.new()
		paw.name = "LeftPaw" if index == 0 else "RightPaw"
		root.add_child(paw)
		_paws.append(paw)
	reset()


func reset() -> void:
	_last = Vector3.INF
	_loaded = false
	_claws.set_blend_shape_value(0, 0.0)
	_claws.set_blend_shape_value(1, 0.0)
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
	advance(delta, motion, _root.global_transform, amount if running else 0.0)
	if _mix > 0.0:
		var swing := -cos(PI * _phase) * _mix
		_claws.set_blend_shape_value(0, maxf(swing, 0.0))
		_claws.set_blend_shape_value(1, maxf(-swing, 0.0))
		var dip := cos(TAU * (_phase - 0.16)) * _mix
		var roll := cos(PI * (_phase - 0.16)) * _mix
		ears = Transform3D(Basis(Vector3.BACK, 0.26 * roll) * Basis(Vector3.RIGHT, -0.42 * dip), Vector3.DOWN * 0.13 * dip)


func _place(index: int, point: Vector3, roll: float) -> void:
	var hip: Vector3 = SOLES[index] + Vector3.UP * 1.15 + weight
	var leg := Basis(Vector3.RIGHT, -0.43 * roll)
	leg.y = (hip - point) / 1.15
	_paws[index].transform = Transform3D(leg, point)
	_pair.set_instance_transform(index, _paws[index].transform)
