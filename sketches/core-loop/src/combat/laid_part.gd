extends RefCounted
# A plate or a jaw that a machine lays down at the ball. While it stands between the lens and the ball its face goes
# thin, so that the ball and the danger ring behind it can be read.

const SHADER := preload("res://assets/shaders/laid_part.gdshader")
const THIN := 0.2
const FADE_S := 0.1
# A part that swings through the view does not come and go with each swing.
const HOLD_S := 0.15
# It goes thin below the first figure and is whole again above the second, in metres.
# How far the lens is above its upper side:
const ABOVE := Vector2(0.2, 0.9)
# How far the line from the ball to the lens passes from it:
const BESIDE := Vector2(0.5, 0.95)
# How far it may lie beyond the ball and still hide the ring:
const BEYOND := Vector2(1.0, 2.5)
# Lying flat it is ground.
const FLAT := 0.985

var above := ABOVE
var hold_s := HOLD_S
var _parts: Array[MeshInstance3D] = []
var _kept: Array[float] = []
var _hold: Array[float] = []


func _init(parts: Array, half_size: Vector2, rim: float, round_rim := false) -> void:
	for part: Node3D in parts:
		if part is MeshInstance3D and part.mesh != null and _paint(part, half_size, rim, round_rim):
			_parts.append(part)
			_kept.append(1.0)
			_hold.append(0.0)


# `laid` is false while the machine carries it.
func step(laid: bool, ball: Vector3, delta: float) -> void:
	for i in _parts.size():
		var part := _parts[i]
		if not is_instance_valid(part) or not part.is_inside_tree():
			continue
		var view := part.get_viewport().get_camera_3d()
		var hides := laid and view != null and _hides(part, view.global_position, ball, _hold[i] > 0.0)
		_hold[i] = hold_s if hides else maxf(0.0, _hold[i] - delta)
		var kept := move_toward(_kept[i], THIN if _hold[i] > 0.0 else 1.0, delta * (1.0 - THIN) / FADE_S)
		if kept != _kept[i]:
			_kept[i] = kept
			part.set_instance_shader_parameter(&"kept", kept)


# For a machine that is beaten: nobody asks for the next step any more.
func make_whole() -> void:
	for i in _parts.size():
		_hold[i] = 0.0
		if _kept[i] < 1.0 and is_instance_valid(_parts[i]):
			_kept[i] = 1.0
			_parts[i].set_instance_shader_parameter(&"kept", 1.0)


func kept(part: MeshInstance3D) -> float:
	var i := _parts.find(part)
	return _kept[i] if i >= 0 else 1.0


func _hides(part: MeshInstance3D, eye: Vector3, ball: Vector3, thin: bool) -> bool:
	var up := part.global_basis.y.normalized()
	if up.y > FLAT or part.global_position.distance_to(eye) > ball.distance_to(eye) + (BEYOND.y if thin else BEYOND.x):
		return false
	# Seen from below it stands up like a wall, before the ball or before its own ring.
	if (eye - part.global_position).dot(up) < (above.y if thin else above.x):
		return true
	var home := part.global_transform.affine_inverse()
	var margin := (BESIDE.y if thin else BESIDE.x) / maxf(part.global_basis.y.length(), 0.01)
	return part.get_aabb().grow(margin).intersects_segment(home * ball, home * eye) != null


# The same paint as before in a shader that can go thin.
static func _paint(part: MeshInstance3D, half_size: Vector2, rim: float, round_rim: bool) -> bool:
	for i in part.mesh.get_surface_count():
		var own := part.get_active_material(i) as BaseMaterial3D
		if own == null or own.albedo_texture != null:
			return false
		var paint := ShaderMaterial.new()
		paint.shader = SHADER
		paint.resource_name = "laid_part"
		paint.set_meta("no_ink", true)
		# The far silhouettes read these two.
		paint.set_shader_parameter("base_albedo", own.albedo_color)
		paint.set_shader_parameter("use_vertex_color", own.vertex_color_use_as_albedo)
		paint.set_shader_parameter("roughness", own.roughness)
		if own.detail_enabled:
			paint.set_shader_parameter("bake", own.detail_albedo)
			paint.set_shader_parameter("bake_place", Vector4(own.uv2_scale.x, own.uv2_scale.y, own.uv2_offset.x, own.uv2_offset.y))
		paint.set_shader_parameter("half_size", half_size)
		paint.set_shader_parameter("rim", rim)
		paint.set_shader_parameter("round_rim", round_rim)
		part.set_surface_override_material(i, paint)
	return true
