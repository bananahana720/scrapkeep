extends Node3D

# "Hit here" on the hand that the Islands' Warden holds out: a gap low in the middle of his palm, with soft warm cream
# behind it and a little steam out of it. It sits on the palm and turns with it. Nothing else on him says the same.

const Paint := preload("res://assets/shaders/palm_light.gdshader")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const SIZE := Vector2(7.0, 4.4)
const COMES_S := 0.35
const STEAM := Color(0.93, 0.88, 0.78)

var _paint := ShaderMaterial.new()
var _steam: GPUParticles3D
var _lit := 0.0
var _clock := 0.0


func _init() -> void:
	name = "PalmLight"
	visible = false
	var card := QuadMesh.new()
	card.size = SIZE
	_paint.shader = Paint
	_paint.set_shader_parameter("size", SIZE)
	card.material = _paint
	var gap := MeshInstance3D.new()
	gap.name = "Gap"
	gap.mesh = card
	gap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(gap)
	_steam = _wisps()
	add_child(_steam)


# `place`: x across the palm, y toward the fingers, z out of it.
func shine(place: Transform3D, on: bool, delta: float) -> void:
	global_transform = place
	_lit = move_toward(_lit, 1.0, delta / COMES_S) if on else 0.0
	_clock = fmod(_clock + delta, TAU * 10.0)
	visible = on
	_steam.visible = on
	_steam.emitting = on
	_paint.set_shader_parameter("lit", smoothstep(0.0, 1.0, _lit) * (1.0 if MotionPrefs.reduced_motion else 0.92 + 0.08 * sin(_clock * 2.0)))


func lit() -> bool:
	return visible


# A few soft wisps that leave the gap toward the ball and rise.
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
	way.emission_box_extents = Vector3(1.8, 0.1, 0.05)
	way.direction = Vector3(0, 0.5, 1)
	way.spread = 14.0
	way.initial_velocity_min = 0.8
	way.initial_velocity_max = 1.8
	way.gravity = Vector3(0, 1.6, 0)
	way.scale_min = 0.7
	way.scale_max = 1.5
	way.color = STEAM
	var fades := GradientTexture1D.new()
	fades.gradient = Gradient.new()
	fades.gradient.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	fades.gradient.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0)])
	way.color_ramp = fades
	var wisps := GPUParticles3D.new()
	wisps.name = "Steam"
	wisps.process_material = way
	wisps.draw_pass_1 = card
	wisps.amount = 12
	wisps.lifetime = 1.4
	wisps.emitting = false
	wisps.visibility_aabb = AABB(Vector3(-6, -4, -6), Vector3(12, 12, 12))
	wisps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return wisps
