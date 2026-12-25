extends Node3D

# "Faster", without a word: three cream arrowheads shoot out of the ball at the open eye, each quicker and with a higher
# tick than the one before, and stand in a row between the two. They touch nothing.

const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const NearLens := preload("res://src/combat/near_lens.gd")

# When each one sets off and how long it takes.
const RUNS := [Vector2(0.12, 0.26), Vector2(0.36, 0.18), Vector2(0.52, 0.1)]
const LASTS := 1.4
const PITCHES := [0.8, 1.05, 1.4]
# Of the way from over the ball to the middle of the eye: where each one stops, the first the farthest.
const STOPS := [1.0, 0.62, 0.24]
# From the ball's middle up in the picture to where they set off, so that it covers none of them.
const OVER := 2.3
# Half its width, its depth and its stroke, in metres at `NEAR` metres from the lens.
const HALF := 0.85
const DEEP := 0.7
const STROKE := 0.28
const RIM := 0.09
const NEAR := 12.0

var _drum: Node3D
var _sound: Callable
var _age := INF
var _ticked := 0
var _heads: Array[MeshInstance3D] = []


func build(drum: Node3D, sound: Callable) -> void:
	_drum = drum
	_sound = sound
	var mesh := ArrayMesh.new()
	_arrowhead(mesh, STROKE + RIM * 2.0, Palette.CHARCOAL, 5)
	_arrowhead(mesh, STROKE, Palette.LEDGER_CREAM, 6)
	for i in RUNS.size():
		var head := MeshInstance3D.new()
		head.name = "Faster_%d" % (i + 1)
		head.mesh = mesh
		head.top_level = true
		head.visible = false
		head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# It starts right before the camera, where other things fade.
		NearLens.leave_to_itself(head, true)
		add_child(head)
		_heads.append(head)


func start(_ball: Vector3) -> void:
	_age = 0.0
	_ticked = 0


# The blow has counted.
func stop() -> void:
	_age = INF
	for head in _heads:
		head.visible = false


func running() -> bool:
	return _age < LASTS


func pose(ball: Vector3, dt: float) -> void:
	if not running():
		return
	_age += dt
	var lens := get_viewport().get_camera_3d()
	var eye := _drum.global_position
	for i in _heads.size():
		var u: float = (_age - RUNS[i].x) / RUNS[i].y
		if u >= 0.0 and _ticked == i:
			_ticked += 1
			_sound.call("ride_cable_clink", ball, PITCHES[i])
		# With little motion they only appear.
		var along: float = 1.0 if MotionPrefs.reduced_motion else minf(u, 1.0)
		_heads[i].visible = lens != null and running() and u >= 0.0
		if _heads[i].visible:
			var from := ball + lens.global_basis.y * OVER
			_point(_heads[i], lens, from.lerp(eye, STOPS[i] * along), eye - from)


# Flat to the lens, its tip the way it runs in the picture.
static func _point(head: MeshInstance3D, lens: Camera3D, at: Vector3, way: Vector3) -> void:
	var back := lens.global_basis.z
	var up := way.slide(back)
	up = up.normalized() if up.length() > 0.2 else lens.global_basis.y
	var large := maxf(0.5, lens.global_position.distance_to(at) / NEAR)
	head.global_transform = Transform3D(Basis(up.cross(back), up, back).scaled_local(Vector3.ONE * large), at)


static func _arrowhead(mesh: ArrayMesh, stroke: float, tone: Color, over: int) -> void:
	var tris := PackedVector3Array()
	for side: float in [-1.0, 1.0]:
		var tip := Vector3(0.0, DEEP * 0.5, 0.0)
		var end := Vector3(side * HALF, -DEEP * 0.5, 0.0)
		var run := (end - tip).normalized()
		var across := Vector3(-run.y, run.x, 0.0) * stroke * 0.5
		tip -= run * stroke * 0.5
		end += run * stroke * 0.5
		tris.append_array([tip - across, tip + across, end + across, tip - across, end + across, end - across])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = tris
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var paint := Palette.solid(tone, 0.0, false)
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.no_depth_test = true
	paint.render_priority = over
	mesh.surface_set_material(mesh.get_surface_count() - 1, paint)
