extends Node3D

# A diametral bridge can turn either end towards the job. The hoist
# crosses the centre on a signed track instead of spinning half a turn.
const Motion := preload("res://src/core/motion_prefs.gd")
const Fx := preload("res://src/presentation/fx_library.gd")
const RAIL := 60.0
const HEIGHT := 22.0
const TRAVEL := 57.0
const TURN := 1.35
const RUN := 42.0
var _span := Node3D.new()
var _truck := Node3D.new()
var _lines: Array[MeshInstance3D] = []
var _slew := 0.0
var _run := 0.0
var _cool := 0.0
var _started := false


func build(origin: Vector3, iron: Material, brass: Material) -> void:
	name = "PolarCrane"
	top_level = true
	global_transform = Transform3D(Basis.IDENTITY, origin)
	var rail: Array[Transform3D] = []
	for i in 96:
		var angle := TAU * i / 96
		var turn := Basis(Vector3.UP, angle)
		var rim := turn.x * RAIL
		rail.append(Transform3D(turn.scaled_local(Vector3(1.25, 0.68, 4.0)), rim + Vector3.UP * (HEIGHT - 1.1)))
		if i % 6 == 0:
			rail.append(Transform3D(turn.scaled_local(Vector3(1.0, 12, 1.4)), rim + Vector3.UP * 15.0))
	_boxes(self, rail, iron)
	_span.name = "Bridge"
	add_child(_span)
	_span.position.y = HEIGHT
	var truss: Array[Transform3D] = []
	var cabs: Array[Transform3D] = []
	for side in [-1.0, 1.0]:
		for h in [0.0, 2.8]:
			truss.append(Transform3D(Basis.from_scale(Vector3(120, 0.55, 0.6)), Vector3(0, h, side * 1.65)))
		for i in 24:
			var lean := 0.51 if i % 2 == 0 else -0.51
			var brace := Basis(Vector3.BACK, lean).scaled_local(Vector3(5.8, 0.28, 0.31))
			truss.append(Transform3D(brace, Vector3(i * 5 - 57.5, 1.4, side * 1.65)))
		cabs.append(Transform3D(Basis.from_scale(Vector3(2.6, 1.2, 5.6)), Vector3(side * RAIL, 0.1, 0)))
		for z in [-1.7, 1.7]:
			var wheel := MeshInstance3D.new()
			var roller := CylinderMesh.new()
			roller.top_radius = 0.5
			roller.bottom_radius = 0.5
			roller.height = 1.5
			wheel.mesh = roller
			wheel.rotation.z = PI * 0.5
			wheel.material_override = iron
			wheel.position = Vector3(side * RAIL, -0.25, z)
			_span.add_child(wheel)
	_boxes(_span, truss, iron)
	_boxes(_span, cabs, brass)
	_truck.name = "Trolley"
	_span.add_child(_truck)
	var blocks: Array[Transform3D] = [Transform3D(Basis.from_scale(Vector3(4.5, 1.65, 4.1)), Vector3.DOWN * 0.56)]
	_boxes(_truck, blocks, brass)
	for side in [-1, 1]:
		var cable := MeshInstance3D.new()
		var line := BoxMesh.new()
		line.size = Vector3(0.115, 1, 0.115)
		cable.mesh = line
		cable.material_override = iron
		add_child(cable)
		_lines.append(cable)


static func _boxes(host: Node3D, frames: Array[Transform3D], material: Material) -> void:
	var view := MultiMeshInstance3D.new()
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = BoxMesh.new()
	batch.instance_count = frames.size()
	for i in frames.size():
		batch.set_instance_transform(i, frames[i])
	view.multimesh = batch
	view.material_override = material
	host.add_child(view)


func follow(destination: Vector3, dt: float, empty: bool) -> Vector3:
	var offset := (destination - global_position).slide(Vector3.UP)
	var yaw := atan2(-offset.z, offset.x)
	var error := wrapf(yaw - _span.rotation.y, -PI * 0.5, PI * 0.5)
	if not _started:
		_span.rotation.y = yaw
		_truck.position.x = minf(offset.length(), TRAVEL)
		_started = true
	else:
		var desired := 0.0 if empty else clampf(error * 10.0, -TURN, TURN)
		_slew = move_toward(_slew, desired, 7.5 * dt)
		_span.rotation.y += _slew * dt
		var gap := offset.dot(_span.basis.x) - _truck.position.x
		_run = move_toward(_run, 0.0 if empty else clampf(gap * 10.0, -RUN, RUN), 190.0 * dt)
		_truck.position.x = clampf(_truck.position.x + _run * dt, -TRAVEL, TRAVEL)
	_truck.rotation.z = 0.0 if Motion.reduced_motion else -0.12 * _run / RUN
	_cool -= dt
	if not Motion.reduced_motion and absf(_slew) > 0.8 and _cool <= 0.0:
		_cool = 0.21
		Fx.burst(self, "brass_spark", _span.to_global(Vector3(signf(_truck.position.x) * RAIL, -0.72, 0)), 6)
	return _truck.global_position


func rig(seat: Node3D) -> void:
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var foot := seat.to_global(Vector3(side * 1.56, 1.45, 0.97))
		var top := _truck.to_global(Vector3(side * 1.6, -0.58, 0))
		var link := top - foot
		var axis := link.normalized()
		var right := axis.cross(Vector3.FORWARD).normalized()
		_lines[i].global_transform = Transform3D(Basis(right, link, right.cross(axis)), foot.lerp(top, 0.5))
