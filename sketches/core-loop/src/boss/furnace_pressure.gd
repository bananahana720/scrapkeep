extends RefCounted

const BossModel := preload("res://src/boss/boss_model.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Heat := preload("res://src/boss/furnace_pressure.gdshader")

var _ring
var _preview := false
var _heat := ShaderMaterial.new()
var _banks: Array[MeshInstance3D] = []


# The rolling boiler is still driving in when it vents. The leading edge
# starts under its wheels and meets the stationary annulus on the cue tick.
class Wave extends MeshInstance3D:
	const TRAVEL := 0.54

	func _init() -> void:
		name = "PressureWave"
		visible = false
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var rim := TorusMesh.new()
		rim.inner_radius = 0.935
		rim.outer_radius = 1.0
		rim.rings = 80
		rim.ring_segments = 6
		mesh = rim
		var brass := StandardMaterial3D.new()
		brass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		brass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		brass.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		material_override = brass

	func travel(ring, base: Vector3, calm: bool) -> void:
		var t: float = 1.0 - ring.seconds_until_live() / TRAVEL
		visible = not calm and t > 0.0 and t < 1.0
		if not visible:
			return
		var radius: float = lerpf(4.2, ring.r_in, t)
		var at: Vector3 = base.lerp(ring.centre, t)
		at.y = ring.centre.y + 0.20
		global_transform = Transform3D(Basis.from_scale(Vector3(radius, 5.0, radius)), at)
		var fade := smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.88, 1.0, t))
		material_override.albedo_color = Color(1.0, 0.78, 0.38, fade * FlashGuard.spike(0.32, 0.94))


func fit(stack: MeshInstance3D, cached: Callable) -> void:
	if _banks.is_empty():
		_heat.shader = Heat
	var bank := MeshInstance3D.new()
	bank.name = "Pressure"
	bank.mesh = cached.call("pressure_bands", _bands)
	bank.material_override = _heat
	bank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bank.visible = false
	stack.add_child(bank)
	_banks.append(bank)


func follow(ring, preview: bool) -> void:
	_ring = ring
	_preview = preview


# The pilot rings have their own tell length. Both they and the actual slag
# annulus drive the stacks straight from the hazard clock, including reprises.
func step(calm: bool) -> float:
	var on: bool = is_instance_valid(_ring) and not _ring.is_queued_for_deletion() and not _ring.is_done()
	if _banks.is_empty():
		return 0.0
	if on != _banks[0].visible:
		for bank in _banks:
			bank.visible = on
	if not on:
		return 0.0
	var warn: float = _ring.warn_fraction()
	var pressure := smoothstep(0.16, 0.94, warn)
	var jet := 0.0
	var pitch := pressure
	if not _preview:
		# Blow off steam as the stripes appear, then reload for the damaging pulse.
		var strike: float = _ring.age - _ring.warn_seconds
		var vent := 1.0 - smoothstep(0.12, 0.72, _ring.age)
		var release := smoothstep(-0.09, 0.0, strike) * (1.0 - smoothstep(0.16, 0.72, strike))
		jet = maxf(0.8 * vent, release)
		pressure = maxf(vent, 0.53 + 0.47 * pressure) * (1.0 - smoothstep(0.06, 0.80, _ring.live_fraction()))
		pitch = pressure - 1.4 * smoothstep(0.0, 0.14, _ring.age) * jet
	var quiet := calm or FlashGuard.on
	_heat.set_shader_parameter("heat", Vector4(pressure, 0.0 if quiet else jet,
		0.0 if quiet else _ring.age, FlashGuard.spike(0.28, 1.0)))
	return 0.0 if calm else pitch


static func mouth(k: int) -> Vector3:
	return Vector3(0.0, 2.6 + 0.72 * k, (k - 1) * 1.3)


static func _bands(st: SurfaceTool) -> void:
	for k in 3:
		var lip := mouth(k)
		for i in 6:
			var at := -3.10 + 0.59 * i
			var radius := 0.54 if i >= 4 else 0.44
			# Red indexes the pressure at which each collar lights, bottom first.
			var id := Color(0.12 * i + 0.044 * k, 0.0, 0.0)
			BossModel.turn_profile(st, lip, Vector2.ONE, 8, [[at - 0.13, radius, id], [at + 0.12, radius, id]])
		for j in 9:
			var a := TAU * j / 9.0
			var ray := Vector3(cos(a), 0.0, sin(a))
			var side := ray.cross(Vector3.UP)
			var span := 1.86 + 0.48 * ((j * 7 + k) % 5)
			var root := lip + ray * 0.21
			# Green carries nozzle-to-tip travel, blue identifies the tongue.
			for p: Vector3 in [Vector3(-0.20, 0.0, 0.0), Vector3(0.20, 0.0, 0.0), Vector3(0.0, span, 0.85)]:
				var t := p.y / span
				st.set_color(Color(0.0, t, (j + 1.0) / 10.0))
				st.set_uv(Vector2(t, 0.0))
				st.set_uv2(Vector2.ZERO)
				st.add_vertex(root + side * p.x + Vector3.UP * p.y + ray * p.z)
