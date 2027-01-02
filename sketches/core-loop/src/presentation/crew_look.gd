extends Node3D

# How one of Tally's helpers looks (combat/tally_crew.gd). Three marks that no enemy has, each in its own shape: a tall whip
# with a swallow-tailed flag, paint as dull as scrap's, and a row of dots on the ground between it and the ball. The dots run
# towards the ball: who stands on them is who a whistle strikes. Before the ball, or while it runs, there are no dots.
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const CLOTH_NORMAL := preload("res://assets/textures/pbr/nb3_w3_sailcloth_canopy_normal.png")
const CLOTH_ROUGH := preload("res://assets/textures/pbr/nb3_w3_sailcloth_canopy_roughness.png")

const WHIP_M := 2.6
const FLAG := Vector2(1.5, 0.85)
const SLICES := 8
const DOT_M := 0.24
const GAP_M := 2.4
const MOST_DOTS := 16
# From the ball and from the helper the row keeps so far.
const OFF_BALL_M := 3.0
const OFF_SELF_M := 2.0
const LIFT_M := 0.2
const RUNS_MPS := 4.0
# The ground is looked up for so many dots in a step.
const LOOKS := 4
const DIM := &"inst_dim"

static var _flag_mesh: ArrayMesh
static var _dot_mesh: ArrayMesh
static var _paints := {}

var _flag: MeshInstance3D
var _whip: Node3D
var _dots: MultiMeshInstance3D
var _clock := 0.0
var _was := Vector3.ZERO
var _heights := PackedFloat32Array()
var _next := 0


static func reset_for_tests() -> void:
	_flag_mesh = null
	_dot_mesh = null
	_paints.clear()


func fit(body: Node3D, half_height: float, radius: float) -> void:
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		part.set_instance_shader_parameter(DIM, 1.0)
	_whip = Node3D.new()
	_whip.position = Vector3(0.0, half_height * 1.6, radius * 0.4)
	add_child(_whip)
	var pole := MeshInstance3D.new()
	var rod := CylinderMesh.new()
	rod.top_radius = 0.03
	rod.bottom_radius = 0.07
	rod.height = WHIP_M
	rod.radial_segments = 8
	pole.mesh = rod
	pole.position.y = WHIP_M * 0.5
	pole.material_override = _paint(Palette.CHARCOAL, false)
	_whip.add_child(pole)
	_flag = MeshInstance3D.new()
	_flag.mesh = _flag_of()
	_flag.position.y = WHIP_M - FLAG.y * 0.5
	_flag.material_override = _paint(Palette.ARC, true)
	_whip.add_child(_flag)
	_dots = MultiMeshInstance3D.new()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _dot_of()
	many.instance_count = MOST_DOTS
	many.visible_instance_count = 0
	_dots.multimesh = many
	_dots.top_level = true
	_dots.custom_aabb = AABB(Vector3(-60.0, -30.0, -60.0), Vector3(120.0, 60.0, 120.0))
	_dots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dots.material_override = _paint(Palette.ARC, true)
	add_child(_dots)
	var _sized := _heights.resize(MOST_DOTS)
	_heights.fill(INF)
	_was = global_position


## `ball` is where a whistle would bring it, or Vector3.INF. `ground` gives the floor at a place.
func show_line(ball: Vector3, left: float, ground: Callable, delta: float) -> void:
	_clock += delta
	var speed := (global_position - _was).length() / maxf(delta, 0.001)
	_was = global_position
	# It streams behind a runner and hangs on one that waits. In its last moments it droops.
	var calm := 0.35 if MotionPrefs.reduced_motion else 1.0
	_flag.rotation = Vector3(0.0, PI * 0.5 + sin(_clock * (3.0 + minf(speed, 30.0) * 0.5)) * 0.35 * calm, 0.0)
	_whip.rotation.x = lerpf(_whip.rotation.x, clampf(speed * 0.025, 0.0, 0.7), minf(1.0, delta * 8.0))
	_flag.rotation.z = lerpf(-1.1, 0.0, clampf(left / 2.0, 0.0, 1.0))
	var many := _dots.multimesh
	if not ball.is_finite():
		many.visible_instance_count = 0
		_heights.fill(INF)
		return
	var to := ball - global_position
	var flat := to.slide(Vector3.UP)
	var length := flat.length() - OFF_BALL_M - OFF_SELF_M
	var count := clampi(ceili(length / GAP_M), 0, MOST_DOTS)
	many.visible_instance_count = count
	if count == 0:
		return
	_dots.global_transform = Transform3D(Basis.IDENTITY, global_position)
	var way := flat.normalized()
	var gap := maxf(GAP_M, length / MOST_DOTS)
	var runs := fposmod(_clock * RUNS_MPS * calm, gap)
	for n in LOOKS:
		_next = (_next + 1) % MOST_DOTS
		if _next < count:
			var place := global_position + way * (OFF_SELF_M + _next * gap)
			place.y = global_position.y + to.y * (_next * gap / maxf(flat.length(), 1.0))
			var floor_at: Vector3 = ground.call(place)
			_heights[_next] = floor_at.y
	for n in count:
		var along := n * gap + runs
		var share := along / maxf(flat.length(), 1.0)
		var high := _heights[n] if _heights[n] != INF else global_position.y + to.y * share
		var size := 1.0 if along < length else 0.0
		many.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3(way.x * (OFF_SELF_M + along), high - global_position.y + LIFT_M, way.z * (OFF_SELF_M + along))))


static func _paint(colour: Color, shines: bool) -> StandardMaterial3D:
	var key := [colour, shines]
	if not _paints.has(key):
		var paint := StandardMaterial3D.new()
		paint.albedo_color = colour
		paint.normal_enabled = true
		paint.normal_texture = CLOTH_NORMAL
		paint.roughness_texture = CLOTH_ROUGH
		paint.uv1_triplanar = true
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		if shines:
			paint.emission_enabled = true
			paint.emission = colour
			paint.emission_energy_multiplier = 0.15
		_paints[key] = paint
	return _paints[key]


# A swallow-tail with one wave in it, so it never vanishes edge on.
static func _flag_of() -> ArrayMesh:
	if _flag_mesh != null:
		return _flag_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in SLICES:
		var a := float(n) / SLICES
		var b := float(n + 1) / SLICES
		for up: float in [1.0, -1.0]:
			for corner: Vector3 in [_cloth(a, 0.0), _cloth(a, up), _cloth(b, up), _cloth(a, 0.0), _cloth(b, up), _cloth(b, 0.0)]:
				st.add_vertex(corner)
	st.generate_normals()
	_flag_mesh = st.commit()
	return _flag_mesh


static func _cloth(along: float, up: float) -> Vector3:
	# The middle ends before the two tails do.
	var length := FLAG.x * (along if up != 0.0 else along * 0.62)
	return Vector3(length, up * FLAG.y * 0.5, sin(along * TAU) * 0.2)


static func _dot_of() -> ArrayMesh:
	if _dot_mesh != null:
		return _dot_mesh
	var ball := SphereMesh.new()
	ball.radius = DOT_M
	ball.height = DOT_M
	ball.radial_segments = 12
	ball.rings = 4
	_dot_mesh = ArrayMesh.new()
	_dot_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ball.get_mesh_arrays())
	return _dot_mesh
