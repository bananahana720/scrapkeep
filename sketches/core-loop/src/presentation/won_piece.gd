extends Node3D

# The piece a ball breaks off a Warden it flies past. The ball loses no speed on him and he may be out of the picture, so
# the piece shows the player that it was their blow: it flies on with the ball from where they met, into the picture and
# beside the ball, tumbles there and drops back. Only drawn: it touches neither the ball nor the camera.

const LoosePaint := preload("res://src/core/loose_paint.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

# After the ball and the lens have taken their places for this picture.
const AFTER_LENS := 120
const LASTS_S := 1.2
# So soon it is beside the ball.
const COMES_S := 0.2
# From the ball, as the lens looked at the break: aside, up and ahead.
const BESIDE_M := Vector3(4.6, 2.2, 5.0)
# From there it goes on ahead and falls.
const AHEAD_MPS := 9.0
const FALLS := 7.0
const SHRINKS_S := 0.25
const TURNS := Vector3(3.1, 1.7, 4.3)
# How stiffly the place it flies beside follows the ball: a bounce of the ball is no jerk of the piece.
const FOLLOWS := 9.0
# A break is seen where they met, and never further off than this.
const FROM_MOST_M := 6.0
const OVER_FLOOR_M := 1.2

var _ball: Node3D
var _ground: Object
var _view: MeshInstance3D
var _age := 0.0
var _from := Vector3.ZERO
var _aside := Vector3.RIGHT
var _ahead := Vector3.FORWARD
var _anchor := Vector3.ZERO
var _travel := Vector3.ZERO


# The part of a body that hangs on `bones`, as a mesh of its own about its middle.
static func cut(view: MeshInstance3D, skel: Skeleton3D, bones: Array) -> ArrayMesh:
	var out := ArrayMesh.new()
	var held := {}
	for bind in view.skin.get_bind_count():
		var bone := String(view.skin.get_bind_name(bind))
		if bone.is_empty():
			bone = skel.get_bone_name(view.skin.get_bind_bone(bind))
		held[bind] = bone in bones
	var found: Array[Array] = []
	var box := AABB()
	for surface in view.mesh.get_surface_count():
		var arrays: Array = view.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		@warning_ignore("integer_division")
		var each: int = joints.size() / points.size()
		var kept := PackedInt32Array()
		for i in range(0, index.size(), 3):
			var most := index[i] * each
			for k in range(most + 1, index[i] * each + each):
				if weights[k] > weights[most]:
					most = k
			if held[joints[most]]:
				kept.append_array(index.slice(i, i + 3))
		if kept.is_empty():
			continue
		for i in kept:
			box = box.expand(points[i]) if box.has_volume() else AABB(points[i], Vector3.ONE * 0.001)
		arrays[Mesh.ARRAY_INDEX] = kept
		arrays[Mesh.ARRAY_BONES] = null
		arrays[Mesh.ARRAY_WEIGHTS] = null
		var format: int = view.mesh.surface_get_format(surface)
		format &= Mesh.ARRAY_FORMAT_CUSTOM_MASK << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		found.append([arrays, view.get_active_material(surface), format])
	for row in found:
		var points: PackedVector3Array = row[0][Mesh.ARRAY_VERTEX]
		for i in points.size():
			points[i] -= box.get_center()
		row[0][Mesh.ARRAY_VERTEX] = points
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, row[0], [], {}, row[2])
		out.surface_set_material(out.get_surface_count() - 1, row[1])
	return out


# `at` is where the ball met him.
func fly(mesh: Mesh, ball: Node3D, at: Vector3, lens: Camera3D, ground: Object) -> void:
	name = "WonPiece"
	process_priority = AFTER_LENS
	_ball = ball
	_ground = ground
	_view = MeshInstance3D.new()
	_view.mesh = mesh
	_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_view)
	LoosePaint.wear(_view)
	_anchor = ball.shown_position()
	_travel = ball.body().linear_velocity
	_from = (at - _anchor).limit_length(FROM_MOST_M)
	_ahead = (-lens.global_basis.z).slide(Vector3.UP).normalized()
	_aside = _ahead.cross(Vector3.UP)
	if _from.dot(_aside) < 0.0:
		_aside = -_aside
	_place()


func _process(delta: float) -> void:
	_age += delta
	if _age >= LASTS_S or not is_instance_valid(_ball):
		queue_free()
		return
	_travel = _travel.lerp(_ball.body().linear_velocity, 1.0 - exp(-FOLLOWS * delta))
	_anchor += _travel * delta
	_anchor = _anchor.lerp(_ball.shown_position(), 1.0 - exp(-FOLLOWS * delta))
	_place()


func _place() -> void:
	var beside := _aside * BESIDE_M.x + Vector3.UP * BESIDE_M.y + _ahead * BESIDE_M.z
	var share := 1.0 - pow(1.0 - clampf(_age / COMES_S, 0.0, 1.0), 2.0)
	var on := maxf(0.0, _age - COMES_S)
	var at := _anchor + _from.lerp(beside, share) + _ahead * AHEAD_MPS * on + Vector3.DOWN * FALLS * on * on
	if _ground != null and _ground.has_method("height"):
		at.y = maxf(at.y, _ground.height(at.x, at.z) + OVER_FLOOR_M)
	global_position = at
	if not MotionPrefs.reduced_motion:
		_view.rotation = TURNS * _age
	scale = Vector3.ONE * maxf(0.01, minf(1.0, (LASTS_S - _age) / SHRINKS_S))
