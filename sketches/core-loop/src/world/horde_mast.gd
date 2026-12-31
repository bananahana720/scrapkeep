extends Node3D

# The crew's alarm mast. It shoots up out of the ground where a horde comes in: a red lamp between two horns on a pole as
# high as a house, so that it is seen over every machine and from across the park. It stands while the horde is on its
# way and sinks when the horde is there. Nothing here is solid, and every part thins out before the lens reaches it.

const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const HIGH_M := 18.0
const RISE_S := 0.45
const SINK_S := 0.8
const TURN_RPS := 0.6
const PIECES := 3
const IRON := Color(0.2, 0.2, 0.22)
const LAMP_R := 2.1

var up := 0.0
var _wanted := false
var _clock := 0.0
var _pieces: Array[Node3D] = []
var _head: Node3D


func _init() -> void:
	name = "HordeMast"
	visible = false
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for i in PIECES:
		var piece := Node3D.new()
		add_child(piece)
		_pieces.append(piece)
		var long := HIGH_M / PIECES
		var thick := 0.75 - 0.15 * i
		var tube := _pipe(thick, thick, long, IRON)
		tube.position.y = long * 0.5
		piece.add_child(tube)
		# danger: a horde that lands here in three seconds
		var collar := _pipe(thick + 0.3, thick + 0.3, 1.2, Palette.HAZARD, 0.4)
		collar.position.y = long - 0.6
		piece.add_child(collar)
	_head = Node3D.new()
	add_child(_head)
	var lamp := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = LAMP_R
	ball.height = LAMP_R * 2.0
	ball.radial_segments = 16
	ball.rings = 8
	lamp.mesh = ball
	# danger: a horde that lands here in three seconds
	lamp.material_override = Palette.unshaded(Palette.HAZARD)
	Palette.fade_scenery(lamp.material_override)
	_head.add_child(lamp)
	for side: float in [-1.0, 1.0]:
		var horn := _pipe(1.9, 0.5, 3.4, IRON)
		horn.rotation.z = -side * PI * 0.5
		horn.position.x = side * (LAMP_R + 1.5)
		_head.add_child(horn)
	_pose()


func raise_at(ground: Vector3) -> void:
	position = ground
	_wanted = true
	visible = true


func sink() -> void:
	_wanted = false


func away() -> void:
	_wanted = false
	up = 0.0
	visible = false


func step(delta: float) -> void:
	if not visible:
		return
	_clock += delta
	up = move_toward(up, 1.0 if _wanted else 0.0, delta / (RISE_S if _wanted else SINK_S))
	visible = _wanted or up > 0.0
	_pose()


# The pieces slide out of each other from the ground up.
func _pose() -> void:
	var long := HIGH_M / PIECES
	var out := up * HIGH_M
	for i in PIECES:
		_pieces[i].position.y = minf(out - long, long * i) - 0.02 * i
	_head.position.y = out + LAMP_R * 0.7
	_head.rotation.y = 0.0 if MotionPrefs.reduced_motion else TAU * TURN_RPS * _clock


static func _pipe(top: float, bottom: float, long: float, colour: Color, glow := 0.0) -> MeshInstance3D:
	var pipe := CylinderMesh.new()
	pipe.top_radius = top
	pipe.bottom_radius = bottom
	pipe.height = long
	pipe.radial_segments = 12
	pipe.rings = 0
	var part := MeshInstance3D.new()
	part.mesh = pipe
	var paint := Palette.solid(colour, glow, false)
	Palette.fade_scenery(paint)
	part.material_override = paint
	return part
