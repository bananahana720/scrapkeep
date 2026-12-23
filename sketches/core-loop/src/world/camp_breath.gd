extends Node3D

# Soft clouds for Camp: the gate's steam, the dust of the fence. A few emitters take turns.

const TURNS := 6
const MOST := 14
const STEAM := Color(0.56, 0.47, 0.42, 0.46)
const DUST := Color(0.25, 0.135, 0.09, 0.62)
const SOOT := Color(0.05, 0.045, 0.042, 0.8)

var _emitters: Array[CPUParticles3D] = []
var _next := 0


func _init() -> void:
	name = "CampBreath"
	var paint := ShaderMaterial.new()
	paint.shader = load("res://assets/park/camp/camp_puff.gdshader")
	var card := QuadMesh.new()
	card.size = Vector2.ONE * 1.5
	card.material = paint
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.28))
	grow.add_point(Vector2(0.35, 0.72))
	grow.add_point(Vector2(1.0, 1.0))
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.10, 0.45, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	for k in TURNS:
		var cloud := CPUParticles3D.new()
		cloud.emitting = false
		cloud.one_shot = true
		cloud.mesh = card
		cloud.lifetime = 1.9
		cloud.explosiveness = 0.72
		cloud.randomness = 0.5
		cloud.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		cloud.emission_sphere_radius = 0.16
		cloud.direction = Vector3.UP
		cloud.spread = 48.0
		cloud.initial_velocity_min = 0.7
		cloud.initial_velocity_max = 2.4
		cloud.damping_min = 1.0
		cloud.damping_max = 1.8
		cloud.scale_amount_min = 0.6
		cloud.scale_amount_max = 1.25
		cloud.scale_amount_curve = grow
		cloud.color_ramp = fade
		cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cloud)
		_emitters.append(cloud)


# `at` is in Camp's own metres.
func blow(at: Vector3, many: int, colour := STEAM) -> void:
	var cloud := _emitters[_next]
	_next = (_next + 1) % TURNS
	cloud.position = at
	cloud.amount = clampi(many, 1, MOST)
	cloud.color = colour
	# Steam climbs and leans with the evening wind, dust hangs.
	cloud.gravity = Vector3(0.55, 0.75, 0.35) if colour == STEAM else Vector3(0.35, -0.25, 0.25)
	cloud.restart()
