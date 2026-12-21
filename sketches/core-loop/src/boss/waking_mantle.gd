extends Node3D

const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const AttackRupture := preload("res://src/boss/attack_rupture.gd")

# Shoulder lift, elbow bend, spread and twist at full tension, in radians.
const TELLS := {
	"": Vector4(0.34, -0.23, 0.22, 0.0),
	"burrow": Vector4(0.30, -0.24, 0.26, 0.0),
	"cave_in": Vector4(0.54, 0.34, -0.16, 0.0),
	"bore": Vector4(-0.20, 0.15, 0.04, 0.52),
}
const PAIRS := [1.16, 1.99, 2.78]
const ROOT := Vector3(2.22, 8.60, 0.0)
const HINGE := Vector3(4.24, 2.26, 0.0)
const IRON := Color("293b43")
const PETROL := Color("22615d")
const CERAMIC := Color("fff2cf")
const COPPER := Color("ffad64")
const SLOT := Color(1.0, 0.7, 0.3, 0.0)
const GLASS := Color(0.9, 0.7, 0.28, 0.5)
const PROFILE := [
	Vector2(-0.65, -1), Vector2(0.65, -1), Vector2(1, -0.64), Vector2(1, 0.64),
	Vector2(0.65, 1), Vector2(-0.65, 1), Vector2(-1, 0.64), Vector2(-1, -0.64),
]

var _head := MeshInstance3D.new()
var _shoulders: MultiMesh
var _cutters: MultiMesh
var _material := ShaderMaterial.new()
var _leading_tip := Vector3.ZERO
var _chips := MultiMesh.new()
var _dust := MultiMesh.new()
var _dust_view := MultiMeshInstance3D.new()
var _dust_mat := ShaderMaterial.new()
var _shadow_ring := MeshInstance3D.new()
var _shadow_mat := ShaderMaterial.new()
var _strike_ring := MeshInstance3D.new()
var _strike_mat := ShaderMaterial.new()
var _impact_age := INF
var _yaw := 0.0
var _opening := 0.0
var _last_stroke := Vector4.INF
var _last_ball := Vector3.INF


func _init(core_height: float) -> void:
	name = "WakingMantle"
	_material.shader = preload("res://src/boss/waking_mantle.gdshader")
	_material.set_shader_parameter("wear", Palette.look_texture("rusted-salvaged-plate-worn", true))
	_shoulders = _batch("Shoulders", _shoulder)
	_cutters = _batch("Cutters", _cutter)
	_head.name = "PressureGauge"
	_head.position.y = core_height
	_head.mesh = PropMeshes.cached_mesh("waking_pressure_gauge", _gauge)
	_head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_head.material_override = _material
	add_child(_head)
	var debris := MultiMeshInstance3D.new()
	debris.name = "Spall"
	debris.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_chips.transform_format = MultiMesh.TRANSFORM_3D
	_chips.use_colors = true
	_chips.mesh = PropMeshes.cached_mesh("waking_slag_chunk", _slag_chunk)
	_chips.instance_count = 72
	_chips.visible_instance_count = 0
	var slag := StandardMaterial3D.new()
	slag.roughness = 0.72
	slag.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	slag.distance_fade_min_distance = 4.0
	slag.distance_fade_max_distance = 7.0
	slag.metallic = 0.28
	slag.vertex_color_use_as_albedo = true
	debris.material_override = slag
	debris.multimesh = _chips
	add_child(debris)
	_build_slam_dust()
	_build_shadow_ring()
	_build_strike_ring()


func _batch(label: String, builder: Callable) -> MultiMesh:
	var view := MultiMeshInstance3D.new()
	view.name = label
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = PropMeshes.cached_mesh("waking_mantle_" + label, builder)
	batch.instance_count = 2 * PAIRS.size()
	batch.custom_aabb = AABB(Vector3(-13, -1, -13), Vector3(26, 19, 26))
	view.multimesh = batch
	view.material_override = _material
	add_child(view)
	return batch


func pose(delta: float, phase: int, stroke: AttackRupture.Motion, exposed: bool, ball_at: Vector3) -> void:
	var calm := MotionPrefs.reduced_motion
	var arms := 2 if phase == 4 else PAIRS.size() * 2
	_shoulders.visible_instance_count = arms
	_cutters.visible_instance_count = arms
	var aim := to_local(ball_at if stroke.family.is_empty() else stroke.target)
	# Seat the cutters before the collider fires, then prise them free under load.
	_impact_age += delta
	if stroke.recoil > 0.98 and _impact_age > 0.12:
		_impact_age = 0.0
	var drive := maxf(smoothstep(0.78, 1.0, stroke.wind), 1.0 - smoothstep(0.14, 0.90, _impact_age))
	if calm or exposed:
		drive = 0.0
	if drive < 0.05 and Vector2(aim.x, aim.z).length_squared() > 1.0:
		var bearing := atan2(aim.x, aim.z)
		_yaw = lerp_angle(_yaw, bearing, 1.0 - exp(-delta * 3.6))
		_head.rotation.y = _yaw
	var tell: Vector4 = TELLS.get(stroke.family, TELLS[""])
	var tension := smoothstep(0.0, 0.78, stroke.wind) * (0.32 if calm else 1.0)
	var kick := 0.0 if calm else stroke.recoil
	# Raise the carriage under tension, seat it with the teeth, then rebound heavily on the springs.
	var rebound := smoothstep(0.14, 0.34, _impact_age) * (1.0 - smoothstep(0.34, 0.86, _impact_age))
	position.y = 0.0 if calm or exposed else 3.7 * tension * (1.0 - drive) + 1.85 * rebound
	_opening = move_toward(_opening, 1.0 if exposed else 0.0, delta * 3.5)
	var raise := tell.x * tension - 0.16 * kick + 0.18 * _opening
	var hull_lean := 0.0 if calm or exposed else (0.045 * tension * (1.0 - drive) - 0.065 * kick)
	for i in 2 * PAIRS.size():
		var pair := i >> 1
		var side := 1.0 if i % 2 == 0 else -1.0
		var swing := (pair - 1) * (0.08 + 0.04 * float(phase - 1))
		# Stagger arm lift/spread subtly so limbs sweep asymmetrically instead of a flat vertical piston.
		var asym := 0.0 if (calm or i == 0) else (sin(float(pair) * 1.45 + side * 0.95) * 0.12 * (tension + kick * 0.55) * (1.0 - drive))
		var arm_lean := 0.0 if i == 0 else cos(side * PAIRS[pair]) * hull_lean
		var spread := (tell.z * tension + 0.07 * kick + 0.30 * _opening) * (1.0 - pair * 0.5) * (1.0 - drive) + asym * 0.45
		var radial := Basis(Vector3.UP, _yaw + tell.w * tension * (1.0 - drive) - PI * 0.5 + side * (PAIRS[pair] + spread))
		var lift := lerpf(raise + swing + asym + arm_lean, -0.98, drive)
		var upper := Transform3D(radial * Basis(Vector3.BACK, lift), radial * ROOT)
		var angle := tell.y * tension + 0.07 * kick + 0.54 * _opening - swing - asym * 0.6
		var lower := Transform3D(upper.basis * Basis(Vector3.BACK, lerpf(angle, 0.74, drive)), upper * HINGE)
		_shoulders.set_instance_transform(i, upper)
		_cutters.set_instance_transform(i, lower)
		if i == 0:
			_leading_tip = position + lower * Vector3(1.50, -6.12, 0.0)
	_step_spall(calm or exposed)
	_step_slam_dust(calm or exposed)
	_step_shadow_ring(calm or exposed, tension, drive)
	_step_strike_ring(calm or exposed, stroke.wind)
	if ball_at != _last_ball:
		_last_ball = ball_at
		_material.set_shader_parameter("ball_at", ball_at)
	_material.set_shader_parameter("magma", FlashGuard.emit(2.4 if calm else 3.8) if phase == 4 else 0.0)
	var state := Vector4(FlashGuard.info(stroke.wind), FlashGuard.info(kick), _opening, float(phase - 1))
	if state != _last_stroke:
		_last_stroke = state
		_material.set_shader_parameter("stroke", state)


func leading_tip() -> Vector3:
	return _leading_tip


func _build_strike_ring() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
uniform float progress = 1.0;
uniform float energy = 1.0;
uniform float charge = 0.0;
void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r = length(d);
	float ang = atan(d.y, d.x);
	// Break up the flat donut with Balteus-style radial electric filaments and turbulent edge modulation.
	float wobble = 0.024 * sin(ang * 7.0 + progress * 11.0) + 0.014 * sin(ang * 15.0 - progress * 19.0);
	float wave_r = mix(0.24, 0.94, progress) + wobble;
	float arc_break = 0.58 + 0.42 * sin(ang * 6.0 - progress * 6.5) * cos(ang * 11.0 + progress * 4.0);
	float streak = pow(max(0.0, abs(sin(ang * 12.0 + r * 8.0))), 6.0) * smoothstep(wave_r - 0.14, wave_r, r) * (1.0 - smoothstep(wave_r, wave_r + 0.12, r));
	float ring = exp(-pow((r - wave_r) / 0.042, 2.0)) * arc_break;
	float halo = exp(-pow((r - wave_r) / 0.11, 2.0)) * 0.45;
	float inner = exp(-pow((r - wave_r * 0.68) / 0.08, 2.0)) * (1.0 - progress);
	float rim_arc = exp(-pow((r - (0.34 + 0.015 * sin(ang * 9.0))) / 0.036, 2.0)) * charge * (0.68 + 0.32 * sin(ang * 12.0));
	float fade = (1.0 - smoothstep(0.18, 1.0, progress)) * energy;
	vec3 cyan = vec3(0.28, 0.88, 1.0);
	vec3 electric = vec3(0.55, 0.95, 1.0);
	vec3 gold = vec3(1.0, 0.58, 0.14);
	vec3 col = mix(cyan, gold, smoothstep(0.0, 0.42, progress)) * (inner * 1.15 + halo * 0.95)
		+ mix(vec3(1.65, 1.35, 0.88), electric, smoothstep(0.16, 0.78, progress)) * (ring * 1.85 + streak * 1.45)
		+ electric * rim_arc * 1.45;
	ALBEDO = col;
	ALPHA = clamp((ring * 0.78 + halo * 0.42 + streak * 0.62 + inner * 0.38) * fade + rim_arc * 0.58 * energy, 0.0, 0.88)
		* (1.0 - smoothstep(0.90, 1.0, r));
}
"""
	_strike_mat.shader = sh
	var q := QuadMesh.new()
	q.size = Vector2(36.0, 36.0)
	_strike_ring.name = "StrikePulseRing"
	_strike_ring.mesh = q
	_strike_ring.material_override = _strike_mat
	_strike_ring.rotation.x = -PI * 0.5
	_strike_ring.position.y = 0.24
	_strike_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_strike_ring.visible = false
	add_child(_strike_ring)


func _step_strike_ring(quiet: bool, wind: float) -> void:
	var t := _impact_age / 0.82
	var charge := 0.0 if quiet else clampf(wind, 0.0, 1.0)
	if quiet or (t >= 1.0 and charge < 0.15):
		_strike_ring.visible = false
		return
	_strike_ring.visible = true
	_strike_ring.position.y = 0.24 - position.y
	_strike_mat.set_shader_parameter("progress", clampf(t, 0.0, 1.0))
	_strike_mat.set_shader_parameter("charge", charge * (1.0 if t >= 1.0 else 0.0))
	_strike_mat.set_shader_parameter("energy", FlashGuard.info(1.0))


static func _slag_chunk() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := [
		Vector3(-0.62, -0.35, -0.45), Vector3(0.58, -0.42, -0.52),
		Vector3(0.72, 0.28, -0.22), Vector3(-0.48, 0.45, -0.38),
		Vector3(-0.55, -0.25, 0.58), Vector3(0.64, -0.30, 0.48),
		Vector3(0.32, 0.52, 0.55), Vector3(-0.35, 0.38, 0.62),
	]
	var tris := [
		0, 2, 1, 0, 3, 2, 4, 5, 6, 4, 6, 7,
		0, 1, 5, 0, 5, 4, 2, 3, 7, 2, 7, 6,
		1, 2, 6, 1, 6, 5, 3, 0, 4, 3, 4, 7,
	]
	for idx in tris:
		st.add_vertex(pts[idx])
	st.generate_normals()
	return st.commit()


func _build_slam_dust() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float progress = 1.0;
uniform float energy = 1.0;
#include "res://assets/shaders/horde_effects.gdshaderinc"
varying vec3 plume_eye;
void vertex() {
	vec3 center = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec4 eye = VIEW_MATRIX * vec4(center, 1.0);
	float scale = length(MODEL_MATRIX[0].xyz);
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	eye.xy += (UV * 2.0 - 1.0) * scale;
	plume_eye = eye.xyz;
	POSITION = PROJECTION_MATRIX * eye;
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float fluff = 1.0 - smoothstep(0.18, 0.96, r + 0.14 * sin(atan(p.y, p.x) * 5.0));
	float fade = (1.0 - smoothstep(0.32, 1.0, progress)) * smoothstep(0.0, 0.045, progress);
	vec3 backlit = vec3(0.76, 0.44, 0.24) * energy;
	vec3 dust_col = vec3(0.22, 0.19, 0.18);
	float warm = smoothstep(-0.35, 0.55, -p.y) * (1.0 - smoothstep(0.0, 0.65, progress));
	ALBEDO = mix(dust_col, backlit, warm * 0.85);
	ALPHA = friendly_coverage(plume_eye, horde_ball_view) * fluff * fade * 0.22;
}
"""
	_dust_mat.shader = sh
	var q := QuadMesh.new()
	q.size = Vector2(2.0, 2.0)
	_dust.transform_format = MultiMesh.TRANSFORM_3D
	_dust.mesh = q
	_dust.instance_count = 24
	_dust.visible_instance_count = 0
	_dust.custom_aabb = AABB(Vector3(-24, -1, -24), Vector3(48, 12, 48))
	_dust_view.name = "SlamDustPlumes"
	_dust_view.multimesh = _dust
	_dust_view.material_override = _dust_mat
	_dust_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dust_view)


func _step_slam_dust(quiet: bool) -> void:
	var t := _impact_age / 1.15
	if quiet or t >= 1.0:
		_dust.visible_instance_count = 0
		return
	_dust.visible_instance_count = _dust.instance_count
	_dust_mat.set_shader_parameter("progress", clampf(t, 0.0, 1.0))
	_dust_mat.set_shader_parameter("energy", FlashGuard.info(1.0))
	for i in _dust.instance_count:
		var seed := fposmod(float(i) * 0.618034, 1.0)
		var bearing := TAU * float(i) / float(_dust.instance_count) + (seed - 0.5) * 0.18
		var ease_t := 1.0 - pow(1.0 - clampf(t, 0.0, 1.0), 2.4)
		var radius := 5.8 + ease_t * (6.2 + seed * 8.2)
		var height := 0.8 + ease_t * (2.6 + seed * 3.8)
		var puff_r := (1.8 + ease_t * 3.4) * (0.72 + seed * 0.56)
		var at := Vector3(sin(bearing) * radius, height, cos(bearing) * radius)
		_dust.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * puff_r), at - position))


func _build_shadow_ring() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float density = 0.0;
void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r = length(d);
	float core = smoothstep(0.62, 0.22, r);
	float feet = exp(-pow((r - 0.52) / 0.16, 2.0));
	float mask = clamp(core * 0.45 + feet * 0.72, 0.0, 0.88);
	ALBEDO = vec3(0.02, 0.025, 0.032);
	ALPHA = mask * density * (1.0 - smoothstep(0.85, 1.0, r));
}
"""
	_shadow_mat.shader = sh
	var q := QuadMesh.new()
	q.size = Vector2(22.0, 22.0)
	_shadow_ring.name = "ContactShadowAO"
	_shadow_ring.mesh = q
	_shadow_ring.material_override = _shadow_mat
	_shadow_ring.rotation.x = -PI * 0.5
	_shadow_ring.position.y = 0.11
	_shadow_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow_ring)


func _step_shadow_ring(quiet: bool, tension: float, drive: float) -> void:
	var t := clampf(_impact_age / 0.85, 0.0, 1.0)
	var slam_ao := (1.0 - smoothstep(0.0, 0.9, t)) if not quiet else 0.0
	var lift_ao := 0.28 + 0.32 * (1.0 - tension * (1.0 - drive))
	_shadow_ring.position.y = 0.11 - position.y
	_shadow_mat.set_shader_parameter("density", clampf(maxf(lift_ao, 0.42 + 0.52 * slam_ao), 0.22, 0.86))


func _step_spall(quiet: bool) -> void:
	var t := _impact_age / 1.05
	if quiet or t >= 1.0:
		_chips.visible_instance_count = 0
		return
	_chips.visible_instance_count = _chips.instance_count
	for i in _chips.instance_count:
		var heavy := i >= 48
		var arm := i % 6
		var seed := fposmod(i * 0.618034, 1.0)
		var speed := (4.2 + seed * 8.5) if heavy else (7.0 + seed * 16.5)
		var arc_h := (4.8 + seed * 6.4) if heavy else (6.5 + seed * 10.5)
		var radius := 6.15 + t * speed
		var side := 1.0 if arm % 2 == 0 else -1.0
		var bearing: float = _yaw + side * PAIRS[arm >> 1] + t * (fposmod(float(i) * 0.31, 1.0) - 0.5) * 1.15
		var y := maxf(0.12, 0.18 + t * (1.0 - t) * arc_h)
		var at := Vector3(sin(bearing) * radius, y, cos(bearing) * radius)
		var base_size := (0.48 + seed * 0.72) if heavy else (0.18 + seed * 0.38)
		var size := base_size * (1.0 - smoothstep(0.72, 1.0, t))
		var spin_rate := 5.5 if heavy else 11.5
		var basis := Basis(Vector3(1, 2, seed).normalized(), seed * 8.0 + t * spin_rate).scaled_local(
			Vector3(1.1, 0.72, 1.35) * size if heavy else Vector3(0.85, 0.45, 1.95) * size)
		_chips.set_instance_transform(i, Transform3D(basis, at - position))
		if heavy:
			var basalt := Color(0.12, 0.11, 0.12).lerp(Color(0.68, 0.28, 0.08), FlashGuard.info(0.45 * (1.0 - smoothstep(0.0, 0.65, t))))
			_chips.set_instance_color(i, basalt)
		else:
			var hot_col := Color(1.0, 0.88, 0.46).lerp(Color(1.0, 0.38, 0.08), smoothstep(0.0, 0.48, t))
			_chips.set_instance_color(i, IRON.lerp(hot_col, FlashGuard.info(1.0 - smoothstep(0.0, 0.72, t))))


static func _gauge() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_uv2(Vector2.ZERO)
	_axle(st, IRON, Vector3(0, 0, 2.03), 1.68, 1.42)
	_axle(st, COPPER, Vector3(0, 0, 2.68), 1.45, 0.54)
	_axle(st, IRON, Vector3(0, 0, 2.92), 1.25, 0.36)
	_axle(st, SLOT, Vector3(0, 0, 3.09), 1.05, 0.19)
	_axle(st, IRON, Vector3(0, 0, 3.16), 0.86, 0.21)
	_axle(st, GLASS, Vector3(0, 0, 3.28), 0.69, 0.18)
	for side in [-1.0, 1.0]:
		_plate(st, PETROL, Vector3(side * 1.51, 0, 2.24), Vector3(0.95, 1.7, 1.35), side * 0.15)
		_plate(st, CERAMIC, Vector3(side * 0.94, 1.19, 2.56), Vector3(2.05, 0.45, 1.26), side * 0.24)
		for i in 3:
			_plate(st, SLOT, Vector3(side * 1.56, 0.40 - i * 0.38, 2.93), Vector3(0.38, 0.16, 0.08), 0)
	st.index()
	return st.commit()


static func _shoulder() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Both pieces of an arm clear the chase camera together at their common joint.
	st.set_uv2(Vector2(HINGE.x, HINGE.y))
	_cast(st, IRON, [Vector4(-0.62, -0.15, 0.72, 0.84), Vector4(1.0, 0.36, 0.88, 0.98),
		Vector4(2.7, 1.64, 0.73, 0.88), Vector4(4.25, 2.22, 0.64, 0.86)])
	_cast(st, PETROL, [Vector4(-0.66, 0.15, 0.5, 0.9), Vector4(0.38, 1.24, 0.82, 1.13),
		Vector4(1.95, 2.55, 1.02, 1.32), Vector4(3.05, 3.04, 0.81, 1.24), Vector4(3.72, 2.92, 0.44, 1.08)])
	_cast(st, CERAMIC, [Vector4(0.15, 1.69, 0.24, 1.08), Vector4(1.56, 2.88, 0.42, 1.34),
		Vector4(3.18, 3.91, 0.38, 1.20), Vector4(4.18, 4.32, 0.08, 0.58)])
	for side in [-1.0, 1.0]:
		var z: float = side * 1.04
		_strut(st, IRON, Vector3(0.16, -0.17, z), Vector3(3.64, 1.25, z), 0.19)
		_strut(st, COPPER, Vector3(0.15, -0.16, z), Vector3(1.80, 0.5, z), 0.27)
		for j in 3:
			var centre := Vector3(1.40 + j * 0.48, 1.97 + j * 0.28, side * 1.30)
			_plate(st, IRON, centre, Vector3(0.28, 0.9, 0.14), -0.48)
			_plate(st, SLOT, centre + Vector3.BACK * side * 0.08, Vector3(0.15, 0.59, 0.07), -0.48)
	_axle(st, IRON, HINGE, 1.05, 2.74)
	_axle(st, COPPER, HINGE, 0.78, 2.9)
	_axle(st, SLOT, HINGE, 0.55, 3.0)
	_axle(st, IRON, HINGE, 0.38, 3.12)
	st.index()
	return st.commit()


static func _cutter() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_uv2(Vector2.ZERO)
	_cast(st, IRON, [Vector4(-0.3, 0.18, 0.72, 0.90), Vector4(1.45, -0.03, 0.88, 1.04),
		Vector4(2.64, -1.62, 0.98, 0.99), Vector4(3.02, -3.42, 0.70, 0.80), Vector4(2.52, -5.12, 0.4, 0.55)])
	_cast(st, CERAMIC, [Vector4(0.45, 0.55, 0.6, 1.02), Vector4(1.8, 0.57, 0.84, 1.21),
		Vector4(3.05, -0.43, 0.78, 1.13), Vector4(3.84, -2.22, 0.49, 0.78), Vector4(3.80, -2.63, 0.23, 0.65)])
	_cast(st, COPPER, [Vector4(3.46, -2.76, 0.62, 0.85), Vector4(3.43, -3.86, 0.69, 0.94),
		Vector4(2.83, -5.22, 0.55, 0.68), Vector4(1.50, -6.12, 0.10, 0.16)])
	_cast(st, PETROL, [Vector4(2.37, -1.78, 0.52, 1.00), Vector4(2.57, -3.05, 0.61, 1.05),
		Vector4(2.28, -4.23, 0.44, 0.85), Vector4(1.76, -4.91, 0.10, 0.54)])
	for side in [-1.0, 1.0]:
		_strut(st, COPPER, Vector3(0.48, -0.29, side * 0.95), Vector3(2.23, -2.76, side * 1.01), 0.13)
		_plate(st, SLOT, Vector3(2.78, -3.1, side * 1.04), Vector3(0.20, 1.22, 0.09), -0.15)
		_plate(st, IRON, Vector3(2.06, -0.06, side * 1.17), Vector3(1.38, 0.30, 0.09), -0.65)
		_plate(st, SLOT, Vector3(2.06, -0.06, side * 1.22), Vector3(1.06, 0.13, 0.05), -0.65)
	for i in 3:
		_plate(st, IRON, Vector3(3.72, -1.53 - i * 0.33, 0), Vector3(0.50, 0.19, 1.10), 0.42)
	_plate(st, SLOT, Vector3(3.99, -3.29, 0), Vector3(0.19, 0.54, 0.95), -0.03)
	st.index()
	return st.commit()


static func _plate(st: SurfaceTool, color: Color, at: Vector3, size: Vector3, tilt: float) -> void:
	st.set_color(color.srgb_to_linear())
	PropMeshes.bevel_box(st, Vector3.ZERO, size, 0.04, 0.35, Transform3D(Basis(Vector3.BACK, tilt), at))


static func _strut(st: SurfaceTool, color: Color, a: Vector3, b: Vector3, radius: float) -> void:
	st.set_color(color.srgb_to_linear())
	var axis := (b - a).normalized()
	var xf := Transform3D(Basis(Quaternion(Vector3.UP, axis)), (a + b) * 0.5)
	PropMeshes.bevel_cyl(st, Vector3.ZERO, radius, radius, a.distance_to(b), 8, 0.025, 0.35, xf)


static func _axle(st: SurfaceTool, color: Color, at: Vector3, radius: float, width: float) -> void:
	st.set_color(color.srgb_to_linear())
	var xf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), at)
	PropMeshes.bevel_cyl(st, Vector3.ZERO, radius, radius, width, 14, 0.055, 0.35, xf)


# Loft bevelled sections along the arc of each casting. The cut faces keep their own normals.
static func _cast(st: SurfaceTool, color: Color, sections: Array[Vector4]) -> void:
	var previous: Array[Vector3] = []
	st.set_color(color.srgb_to_linear())
	for i in sections.size():
		var s := sections[i]
		var axis := sections[mini(i + 1, sections.size() - 1)] - sections[maxi(i - 1, 0)]
		var up := Vector3(-axis.y, axis.x, 0).normalized()
		var at := Vector3(s.x, s.y, 0)
		var ring: Array[Vector3] = []
		for corner in PROFILE:
			ring.append(at + up * corner.x * s.z + Vector3.BACK * corner.y * s.w)
		for j in PROFILE.size():
			var k := (j + 1) % PROFILE.size()
			if i > 0:
				var tint := color.lightened(0.11) if j % 2 == 1 else color
				st.set_color(tint.srgb_to_linear())
				_face(st, previous[j], previous[k], ring[k], ring[j])
			if i == 0:
				_face(st, at, ring[k], ring[j], at)
			elif i == sections.size() - 1:
				_face(st, at, ring[j], ring[k], at)
		previous = ring


static func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.set_normal((b - a).cross(c - a).normalized())
	for point in [a, c, b] if a == d else [a, c, b, a, d, c]:
		st.set_uv(Vector2(point.x + point.z * 0.55, point.y + point.z * 0.7) * 0.35)
		st.add_vertex(point)
