extends Node3D

# A diametral bridge can turn either end towards the job. The hoist
# crosses the centre on a signed track instead of spinning half a turn.
const Parts := preload("res://src/presentation/brindle_parts.gd")
const TRACK := preload("res://assets/models/world_one/fd_rail_bay.glb")
const BAY := preload("res://assets/models/world_one/fd_bridge_bay.glb")
const BOGIE := preload("res://assets/models/world_one/fd_bridge_end.glb")
const TRUCK := preload("res://assets/models/world_one/fd_trolley.glb")
const Motion := preload("res://src/core/motion_prefs.gd")
const Fx := preload("res://src/presentation/fx_library.gd")
const ClearViewProps := preload("res://src/world/clear_view_props.gd")
const RAIL := 60.0
const HEIGHT := 22.0
const TRAVEL := 57.0
const TURN := 1.35
const RUN := 42.0
var _span := Node3D.new()
var _truck := Node3D.new()
var _lines: Array[MeshInstance3D] = []
var _wheels: Array[Node3D] = []
var _drums: Array[Node3D] = []
var _slew := 0.0
var _run := 0.0
var _cool := 0.0
var _started := false


func build(origin: Vector3, iron: Material) -> void:
	name = "PolarCrane"
	top_level = true
	global_transform = Transform3D(Basis.IDENTITY, origin)
	var rail: Array[Transform3D] = []
	for i in 48:
		var turn := Basis(Vector3.UP, TAU * i / 48.0)
		var rim := turn.z * RAIL
		rail.append(Transform3D(turn, rim + Vector3.UP * (HEIGHT - 0.75)))
	Parts.repeat_bay(self, TRACK, rail)
	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color("25282c")
	pillar_mat.roughness = 0.54
	pillar_mat.metallic = 0.72
	# They stand on the rim itself, between the lens and a ball high on the bank.
	_boxes(self, pillars(), ClearViewProps.material(pillar_mat))
	_span.name = "Bridge"
	add_child(_span)
	_span.position.y = HEIGHT
	var truss: Array[Transform3D] = []
	for i in 12:
		truss.append(Transform3D(Basis.IDENTITY, Vector3(10 * i - 55, 0, 0)))
	Parts.repeat_bay(_span, BAY, truss)
	for end in [-1, 1]:
		var bogie := Parts.mount(_span, BOGIE)
		bogie.position.x = end * RAIL
		bogie.rotation.y = PI if end < 0 else 0.0
		for id in ["Wheel_1", "Wheel_2"]:
			_wheels.append(bogie.find_child(id, true, false))
	_truck.name = "Trolley"
	_span.add_child(_truck)
	var hoist := Parts.mount(_truck, TRUCK)
	for id in ["Drum_1", "Drum_2"]:
		_drums.append(hoist.find_child(id, true, false))
	for side in [-1, 1]:
		var cable := MeshInstance3D.new()
		var line := BoxMesh.new()
		line.size = Vector3(0.115, 1, 0.115)
		cable.mesh = line
		cable.material_override = iron
		add_child(cable)
		_lines.append(cable)


# Where the rail's pillars stand, from the middle of the bowl.
static func pillars() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in 16:
		var turn := Basis(Vector3.UP, TAU * i / 16.0)
		out.append(Transform3D(turn.scaled_local(Vector3(1.4, 12, 1.0)), turn.z * RAIL + Vector3.UP * 15.0))
	return out


static func _boxes(host: Node3D, frames: Array[Transform3D], material: Material) -> void:
	var view := MultiMeshInstance3D.new()
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = BoxMesh.new()
	batch.instance_count = frames.size()
	for i in frames.size():
		batch.set_instance_transform(i, frames[i])
	view.name = "Pillars"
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
	if not Motion.reduced_motion:
		for wheel in _wheels:
			wheel.rotate_x(_slew * RAIL * dt / 0.5)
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
		if not Motion.reduced_motion:
			_drums[i].rotation.x = side * link.length() / 0.45
		var axis := link.normalized()
		var right := axis.cross(Vector3.FORWARD).normalized()
		_lines[i].global_transform = Transform3D(Basis(right, link, right.cross(axis)), foot.lerp(top, 0.5))
