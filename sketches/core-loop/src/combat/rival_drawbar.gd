extends Node3D

# What makes a rogue on the ball's rope look dragged: a bar on its foot with a big light ring at its end, where the rope is
# made fast, two furrows in the ground behind its foot, and the dust it throws up. Only drawn, nothing of it is solid.

const Palette := preload("res://src/core/palette.gd")
const NearLens := preload("res://src/combat/near_lens.gd")

const BAR_M := 2.4
const BAR := Vector3(0.22, 0.22, 1.0)
const SPREAD_M := 0.9
const RING := Vector2(0.45, 0.8)
const KNOT := Vector2(0.17, 0.36)
const FURROWS_M := 1.3
const FURROW_WIDE_M := 0.55
const STEP_M := 0.7
const STEPS := 60
const LIES_M := 0.05
const FADES_S := 2.5
const DUST_FROM_MPS := 4.0
const DUST_KEEPS := 0.65
const DUST_RISES_MPS := 0.8
const CLEAR_M := Vector2(1.5, 3.5)

var _arms: Array[MeshInstance3D] = []
var _ring: MeshInstance3D
var _knot: MeshInstance3D
var _furrows: MeshInstance3D
var _cut := ImmediateMesh.new()
var _paint := Palette.solid(Palette.CHARCOAL)
var _dust: CPUParticles3D
var _trail: Array = []
var _left := 0.0
var _way := Vector3.BACK


func _init() -> void:
	name = "Drawbar"
	top_level = true
	for i in 2:
		var arm := MeshInstance3D.new()
		arm.name = "Arm%d" % i
		arm.mesh = BoxMesh.new()
		arm.mesh.size = BAR
		arm.material_override = Palette.solid(Palette.BRASS)
		add_child(arm)
		_arms.append(arm)
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = RING.x
	torus.outer_radius = RING.y
	_ring.mesh = torus
	# Bare metal, rubbed bright, so that it is found in the shade too.
	_ring.material_override = Palette.solid(Palette.MAST_STEEL, 0.45)
	add_child(_ring)
	_knot = MeshInstance3D.new()
	_knot.mesh = TorusMesh.new()
	_knot.mesh.inner_radius = KNOT.x
	_knot.mesh.outer_radius = KNOT.y
	_knot.material_override = Palette.solid(Palette.CABLE)
	add_child(_knot)
	_furrows = MeshInstance3D.new()
	_furrows.top_level = true
	_furrows.mesh = _cut
	_paint.albedo_color.a = 0.6
	_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_furrows.material_override = _paint
	_furrows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_furrows)
	_dust = CPUParticles3D.new()
	_dust.top_level = true
	_dust.emitting = false
	_dust.amount = 36
	_dust.lifetime = 0.7
	_dust.mesh = QuadMesh.new()
	_dust.mesh.material = _soft()
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_dust.emission_sphere_radius = 0.7
	_dust.spread = 12.0
	_dust.gravity = Vector3.ZERO
	_dust.scale_amount_min = 0.8
	_dust.scale_amount_max = 1.5
	var grows := Curve.new()
	grows.add_point(Vector2(0.0, 0.5))
	grows.add_point(Vector2(1.0, 1.0))
	_dust.scale_amount_curve = grows
	_dust.color_ramp = Gradient.new()
	_dust.color_ramp.offsets = PackedFloat32Array([0.0, 1.0])
	_dust.color_ramp.colors = PackedColorArray([Color(Palette.SAND, 0.55), Color(Palette.SAND, 0.0)])
	add_child(_dust)
	for part: GeometryInstance3D in [_arms[0], _arms[1], _ring, _knot]:
		NearLens.leave_to_itself(part)
	visible = false


# Low dust with no edge, gone before it reaches the lens.
static func _soft() -> StandardMaterial3D:
	var disc := GradientTexture2D.new()
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5, 0.5)
	disc.fill_to = Vector2(1.0, 0.5)
	disc.gradient = Gradient.new()
	disc.gradient.offsets = PackedFloat32Array([0.0, 1.0])
	disc.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var look := Palette.solid(Color.WHITE, 0.0, false)
	look.albedo_texture = disc
	look.vertex_color_use_as_albedo = true
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.billboard_keep_scale = true
	look.proximity_fade_enabled = true
	look.proximity_fade_distance = 0.6
	look.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	look.distance_fade_min_distance = CLEAR_M.x
	look.distance_fade_max_distance = CLEAR_M.y
	return look


# The middle of the ring: at the end of the bar from `foot` towards the ball.
static func ring_at(foot: Vector3, ball: Vector3) -> Vector3:
	return foot + (ball - foot).limit_length(BAR_M)


# Where the rope is made fast: round the ring, on the ball's side.
static func knot_at(foot: Vector3, ball: Vector3) -> Vector3:
	var ring := ring_at(foot, ball)
	return ring + (ball - ring).limit_length((RING.x + RING.y) * 0.5)


func ring() -> Vector3:
	return _ring.global_position


# `foot`: the middle of its foot. `ground`: the ground under a point.
func drag(foot: Vector3, ball: Vector3, speed: Vector3, ground: Callable) -> void:
	visible = true
	_left = FADES_S
	_paint.albedo_color.a = 0.6
	var ring_mid := ring_at(foot, ball)
	var diff := ring_mid - foot
	var way := diff.normalized() if diff.length_squared() > 1e-4 else _way
	var flat_way := Vector3(way.x, 0.0, way.z)
	if flat_way.length_squared() > 1e-4:
		_way = flat_way.normalized()
	var across_raw := way.cross(Vector3.UP)
	if across_raw.length_squared() <= 1e-4:
		across_raw = _way.cross(Vector3.UP)
	if across_raw.length_squared() <= 1e-4:
		across_raw = Vector3.RIGHT
	var across := across_raw.normalized()
	for i in 2:
		_arms[i].visible = true
		var from := foot + across * SPREAD_M * (1.0 if i == 0 else -1.0)
		var to := ring_mid - way * RING.x
		var arm_dir := to - from
		var arm_len := arm_dir.length()
		var fwd := arm_dir / arm_len if arm_len > 1e-4 else way
		var arm_up := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.99 else across
		_arms[i].global_transform = Transform3D(Basis.looking_at(fwd, arm_up).scaled_local(Vector3(1.0, 1.0, maxf(arm_len, 1e-3))), (from + to) * 0.5)
	_ring.visible = true
	var ring_basis := Basis(way, across, way.cross(across)).orthonormalized()
	_ring.global_transform = Transform3D(ring_basis, ring_mid)
	_knot.visible = true
	_knot.global_transform = Transform3D(ring_basis * Basis(Vector3.RIGHT, PI * 0.5), knot_at(foot, ball))
	var under: Vector3 = ground.call(foot)
	# The dust stays behind the load, so it never comes before the ball.
	var thrown := speed * DUST_KEEPS + Vector3.UP * DUST_RISES_MPS
	_dust.emitting = speed.length() > DUST_FROM_MPS
	_dust.direction = thrown.normalized() if thrown.length_squared() > 1e-6 else Vector3.UP
	_dust.initial_velocity_min = thrown.length() * 0.92
	_dust.initial_velocity_max = thrown.length() * 1.06
	_dust.global_position = under + Vector3.UP * 0.4
	if _trail.is_empty() or under.distance_to(_trail[-1][3]) > STEP_M:
		_trail.append([ground.call(foot + across * FURROWS_M), ground.call(foot - across * FURROWS_M), across, under])
		if _trail.size() > STEPS:
			_trail.pop_front()
		_carve()


# The ball is off the rope: only the furrows stay a while.
func let_go(delta: float) -> void:
	if not visible:
		return
	_dust.emitting = false
	_ring.visible = false
	_knot.visible = false
	for arm in _arms:
		arm.visible = false
	_left -= delta
	_paint.albedo_color.a = 0.6 * clampf(_left / FADES_S, 0.0, 1.0)
	if _left <= 0.0:
		_trail.clear()
		_cut.clear_surfaces()
		visible = false


func _carve() -> void:
	_cut.clear_surfaces()
	var segments: int = _trail.size() - 1
	if segments <= 0:
		return
	_cut.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_cut.surface_set_normal(Vector3.UP)
	for i in segments:
		for side in 2:
			var a: Vector3 = _trail[i][side] + Vector3.UP * LIES_M
			var b: Vector3 = _trail[i + 1][side] + Vector3.UP * LIES_M
			var wide_a: Vector3 = _trail[i][2] * FURROW_WIDE_M * 0.5
			var wide_b: Vector3 = _trail[i + 1][2] * FURROW_WIDE_M * 0.5
			for corner: Vector3 in [a - wide_a, b - wide_b, b + wide_b, a - wide_a, b + wide_b, a + wide_a]:
				_cut.surface_add_vertex(corner)
	_cut.surface_end()
