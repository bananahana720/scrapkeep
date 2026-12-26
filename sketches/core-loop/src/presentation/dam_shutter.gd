extends MultiMeshInstance3D

# Steel slats over both dials of the drum. They lie shut like a roller blind while a blow would only bounce off
# and fold away while one counts, so the drum and the water say the same thing. The water carries a ball only from
# the yard, so the dial towards the gates stays shut for good.

const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const SLATS := 10
# The slats end within the drum's rim.
const RIM := 4.5
const TOP := 4.0
const HIGH := TOP * 2.0 / SLATS
# In front of the dial and its hands. The lower edge of each slat stands proud of the next.
const OUT := 2.74
const PROUD := 0.34
const SECONDS := 0.22
# A shot shakes them this far for so long.
const SHAKES := 0.22
const SHAKES_S := 0.28
const STEEL := Color("c2c8ca")
const EDGE := Color("30383c")

var _shut := 1.0
var _shaking := 0.0


func _init() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := Palette.solid(Color.WHITE)
	paint.vertex_color_use_as_albedo = true
	# The grain rides on the slats, not through them.
	paint.uv1_world_triplanar = false
	paint.uv2_world_triplanar = false
	material_override = paint
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = _slat()
	multimesh.instance_count = SLATS * 2
	_lay()


# 1 while the slats towards the yard lie shut, 0 while that dial is free.
func shut() -> float:
	return _shut


func rattle() -> void:
	_shaking = SHAKES_S


func pose(open: bool, dt: float) -> void:
	_shaking = maxf(0.0, _shaking - dt)
	position.x = 0.0 if MotionPrefs.reduced_motion else SHAKES * _shaking / SHAKES_S * sin(_shaking * 90.0)
	var was := _shut
	_shut = move_toward(_shut, 0.0 if open else 1.0, dt / SECONDS)
	if _shut != was:
		_lay()


func _lay() -> void:
	for i in SLATS * 2:
		var front := i < SLATS
		var top := TOP - HIGH * (i % SLATS)
		var far := maxf(absf(top), absf(top - HIGH))
		var turn := Basis(Vector3.UP, PI if front else 0.0)
		multimesh.set_instance_transform(i, Transform3D(
			turn * Basis.from_scale(Vector3(sqrt(RIM * RIM - far * far), _shut if front else 1.0, 1.0)), Vector3.UP * top + turn.z * OUT))


# One slat, a metre to each side, hanging from its upper edge and leaning outward, with a dark lower edge.
func _slat() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lean := Vector3(0.0, PROUD, HIGH).normalized()
	_strip(st, [Vector3.ZERO, Vector3(0.0, -HIGH * 0.86, PROUD)], lean, STEEL)
	_strip(st, [Vector3(0.0, -HIGH * 0.86, PROUD), Vector3(0.0, -HIGH, PROUD * 0.8)], Vector3.BACK, EDGE)
	_strip(st, [Vector3(0.0, -HIGH, PROUD * 0.8), Vector3(0.0, -HIGH, 0.0)], Vector3.DOWN, EDGE)
	return st.commit()


static func _strip(st: SurfaceTool, edge: Array, normal: Vector3, color: Color) -> void:
	st.set_normal(normal)
	st.set_color(color)
	for corner in [[-1, 0], [1, 0], [-1, 1], [-1, 1], [1, 0], [1, 1]]:
		st.add_vertex(edge[corner[1]] + Vector3(corner[0], 0.0, 0.0))
