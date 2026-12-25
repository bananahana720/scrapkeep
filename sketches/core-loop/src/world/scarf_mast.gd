extends Node3D

# The scarf of a freed pilot on a mast beside the cage: a long torn cloth, seen from across the park. It goes up when the
# cage opens, however it was opened, and stands from then on. It has no body, so a ball goes through it.

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Cloth := preload("res://src/world/scarf_cloth.gdshader")

const TALL_M := 15.0
const FOOT_M := 0.2
const TIP_M := 0.09
const BURY_M := 0.8
const LONG_M := 10.0
const WIDE_M := 2.8
# The scarf is torn in two from here on, and the lower tail is the shorter one.
const TEAR := 0.45
const LOWER := 0.72
const CELLS := Vector2i(28, 6)
const CLOTH := Color("4a5766")
const SEEN_M := 520.0
const RISE_S := 0.9
const LENS_GROUP := &"lens_stand"

static var _mesh: ArrayMesh

var _scarf: MeshInstance3D


static func reset_for_tests() -> void:
	_mesh = null


# `out` is the side the wind carries the cloth to.
func setup(band: Color, out: Vector3) -> void:
	name = "ScarfMast"
	rotation.y = atan2(-out.z, out.x)
	var pole := CylinderMesh.new()
	pole.top_radius = TIP_M
	pole.bottom_radius = FOOT_M
	pole.height = TALL_M + BURY_M
	pole.radial_segments = 10
	pole.rings = 1
	var post := MeshInstance3D.new()
	post.name = "Pole"
	post.mesh = pole
	post.position.y = (TALL_M - BURY_M) * 0.5
	post.material_override = PropMeshes.weathered_material(Palette.CHARCOAL.lightened(0.08), 0.7, 0.4, 0.0, "scarf_mast")
	post.visibility_range_end = SEEN_M
	post.add_to_group(LENS_GROUP)
	add_child(post)
	_scarf = MeshInstance3D.new()
	_scarf.name = "Scarf"
	_scarf.mesh = cloth_mesh()
	_scarf.position.y = TALL_M - WIDE_M * 0.5
	_scarf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scarf.visibility_range_end = SEEN_M
	_scarf.extra_cull_margin = 1.0
	var paint := ShaderMaterial.new()
	paint.shader = Cloth
	paint.set_shader_parameter("cloth", CLOTH)
	paint.set_shader_parameter("band", band)
	paint.set_shader_parameter("sway", 0.0 if MotionPrefs.reduced_motion else 1.0)
	_scarf.material_override = paint
	add_child(_scarf)


# Up from the ground, the cloth opening last.
func rise() -> void:
	if MotionPrefs.reduced_motion or not is_inside_tree():
		return
	scale = Vector3(1.0, 0.05, 1.0)
	_scarf.scale = Vector3(0.1, 1.0, 1.0)
	var up := create_tween()
	up.tween_property(self, "scale", Vector3.ONE, RISE_S * 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	up.tween_property(_scarf, "scale", Vector3.ONE, RISE_S * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


# Two tails that hang together as far as the tear. Each ends in a ragged point.
static func cloth_mesh() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tail in 2:
		var first := tail * CELLS.y / 2
		for x in CELLS.x:
			for y in range(first, first + CELLS.y / 2):
				for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
					_point(st, tail, (x + corner.x) / float(CELLS.x), (y + corner.y) / float(CELLS.y))
	st.index()
	_mesh = st.commit()
	return _mesh


static func _point(st: SurfaceTool, tail: int, u: float, v: float) -> void:
	var torn := maxf(u - TEAR, 0.0) / (1.0 - TEAR)
	var long := LONG_M * (u if tail == 1 or u <= TEAR else TEAR + (u - TEAR) * LOWER)
	# Gathered at the knot, full width a metre on, and each tail narrows to its own ragged end.
	var wide := WIDE_M * lerpf(0.3, 1.0, smoothstep(0.0, 0.2, u))
	var middle := 0.25 if tail == 0 else 0.75
	var across := lerpf(v, middle, 0.75 * torn * torn)
	var part := (0.22 if tail == 1 else -0.34) * torn
	var rag := 0.05 * sin(v * 47.0 + u * 61.0) * torn
	st.set_normal(Vector3.BACK)
	st.set_uv(Vector2(u, v))
	st.set_uv2(Vector2(long, 0.0))
	st.add_vertex(Vector3(long, (across - 0.5) * wide + part + rag, 0.0))
