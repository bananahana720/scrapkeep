extends Node3D

# "Hit here" on the hand that the Islands' Warden holds out: the glass of the eye before his palm turns warm cream from
# inside, in a dark iron ring, and a little steam comes out from behind it. It sits on the eye and turns with it. Nothing
# else on him is lit meanwhile.

const Paint := preload("res://assets/shaders/eye_light.gdshader")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

# From the eye's middle: the glass before his own, and the iron over the pale rim round that. Out and forward, in metres.
const GLASS_M := 1.12
const PROFILE: Array[Vector2] = [Vector2(0.0, 1.5), Vector2(0.4, 1.49), Vector2(0.8, 1.45), Vector2(1.12, 1.4),
		Vector2(1.14, 1.5), Vector2(1.3, 1.54), Vector2(1.9, 1.46), Vector2(2.1, 1.3), Vector2(2.1, 0.7), Vector2(1.86, 0.6)]
const ROUND := 36
const COMES_S := 0.35
# The cream, the brightness and the slow beat are the ones every opened Warden has (CoreDischarge.OPEN_COLOR).
const CREAM := Color("edd096")
const ENERGY := Vector2(1.15, 1.55)
const BEAT_HZ := 2.4

var _paint := ShaderMaterial.new()
var _steam: GPUParticles3D
var _lit := 0.0
var _clock := 0.0


func _init() -> void:
	name = "EyeLight"
	visible = false
	_paint.shader = Paint
	_paint.set_shader_parameter("glass_m", GLASS_M)
	_paint.set_shader_parameter("cream", CREAM)
	var eye := MeshInstance3D.new()
	eye.name = "Glass"
	eye.mesh = _turned()
	eye.material_override = _paint
	eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(eye)
	_steam = _wisps()
	add_child(_steam)


# `place`: the middle of the eye, z out of it toward what it looks at.
func shine(place: Transform3D, on: bool, delta: float) -> void:
	global_transform = place
	_lit = move_toward(_lit, 1.0, delta / COMES_S) if on else 0.0
	_clock = fmod(_clock + delta * BEAT_HZ, 1.0)
	visible = on
	_steam.visible = on
	_steam.emitting = on
	_paint.set_shader_parameter("lit", smoothstep(0.0, 1.0, _lit))
	var beat := 1.0 if MotionPrefs.reduced_motion else 0.5 + 0.5 * sin(TAU * _clock)
	_paint.set_shader_parameter("energy", FlashGuard.emit(lerpf(ENERGY.x, ENERGY.y, beat)))


func lit() -> bool:
	return visible


static func _turned() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in PROFILE.size():
		for k in ROUND + 1:
			var turn := TAU * k / ROUND
			st.set_uv(Vector2(PROFILE[row].x, float(k) / ROUND))
			st.add_vertex(Vector3(cos(turn) * PROFILE[row].x, sin(turn) * PROFILE[row].x, PROFILE[row].y))
	for row in PROFILE.size() - 1:
		for k in ROUND:
			var a := row * (ROUND + 1) + k
			var b := a + ROUND + 1
			for index: int in ([] if row == 0 else [a, a + 1, b]) + [a + 1, b + 1, b]:
				st.add_index(index)
	st.generate_normals()
	return st.commit()


# A few soft wisps that come out over the iron and rise.
static func _wisps() -> GPUParticles3D:
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	soft.gradient = Gradient.new()
	soft.gradient.offsets = PackedFloat32Array([0.0, 1.0])
	soft.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var look := StandardMaterial3D.new()
	look.albedo_texture = soft
	look.vertex_color_use_as_albedo = true
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.billboard_keep_scale = true
	look.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	look.distance_fade_min_distance = 6.0
	look.distance_fade_max_distance = 11.0
	var card := QuadMesh.new()
	card.material = look
	var way := ParticleProcessMaterial.new()
	way.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	way.emission_box_extents = Vector3(1.0, 0.1, 0.05)
	way.emission_shape_offset = Vector3(0.0, 1.9, 1.2)
	way.direction = Vector3(0, 1, 0.3)
	way.spread = 14.0
	way.initial_velocity_min = 0.8
	way.initial_velocity_max = 1.8
	way.gravity = Vector3(0, 1.6, 0)
	way.scale_min = 0.7
	way.scale_max = 1.5
	way.color = CREAM
	var fades := GradientTexture1D.new()
	fades.gradient = Gradient.new()
	fades.gradient.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	fades.gradient.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0)])
	way.color_ramp = fades
	var wisps := GPUParticles3D.new()
	wisps.name = "Steam"
	wisps.process_material = way
	wisps.draw_pass_1 = card
	wisps.amount = 9
	wisps.lifetime = 1.4
	wisps.emitting = false
	wisps.visibility_aabb = AABB(Vector3(-6, -4, -6), Vector3(12, 12, 12))
	wisps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return wisps
