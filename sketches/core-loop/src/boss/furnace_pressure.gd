extends RefCounted

const BossModel := preload("res://src/boss/boss_model.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Heat := preload("res://src/boss/furnace_pressure.gdshader")

var _ring
var _preview := false
var _heat := ShaderMaterial.new()
var _banks: Array[MeshInstance3D] = []


static func warm_views() -> Array[Node3D]:
	var wave := Wave.new()
	wave.visible = true
	# The boss mounts it beside the wave only when he vents.
	var pulse := wave._pulse_ring.duplicate() as MeshInstance3D
	pulse.visible = true
	return [wave, pulse]


# The rolling boiler is still driving in when it vents. The leading edge
# starts under its wheels and meets the stationary annulus on the cue tick.
# Everything it lays on the floor is flat: the ring's own light says where it burns.
class Wave extends MeshInstance3D:
	const TRAVEL := 0.54
	const PULSE_TRAVEL := 0.48
	const PULSE_LIFE := 0.96

	var _pulse_ring: MeshInstance3D
	var _pulse_mat: StandardMaterial3D
	var _mounted := false

	func _init() -> void:
		name = "PressureWave"
		visible = false
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var rim := TorusMesh.new()
		rim.inner_radius = 0.88
		rim.outer_radius = 1.0
		rim.rings = 80
		rim.ring_segments = 6
		mesh = rim
		var brass := StandardMaterial3D.new()
		brass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		brass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		brass.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		material_override = brass
		_pulse_ring = MeshInstance3D.new()
		_pulse_ring.name = "DischargePulse"
		_pulse_ring.visible = false
		_pulse_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_pulse_ring.mesh = _build_pulse_mesh()
		_pulse_mat = StandardMaterial3D.new()
		_pulse_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_pulse_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_pulse_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_pulse_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_pulse_mat.disable_fog = true
		_pulse_mat.vertex_color_use_as_albedo = true
		_pulse_ring.material_override = _pulse_mat

	func mount_pulse() -> void:
		if _mounted:
			return
		var host := get_parent()
		if host == null:
			return
		# Mounted beside it on the arena, so hiding PressureWave after the preview keeps the live pulse.
		_mounted = true
		host.add_child(_pulse_ring)

	func _exit_tree() -> void:
		if not _mounted and is_instance_valid(_pulse_ring) and _pulse_ring.get_parent() == null:
			_pulse_ring.free()

	static func _build_pulse_mesh() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs := 64
		# Wide soft trailing wake and a bright low crest near the outer edge (r=1.0).
		var rings := [
			[0.72, 0.0, Color(0.95, 0.25, 0.03, 0.0)],
			[0.86, 0.06, Color(1.0, 0.45, 0.08, 0.52)],
			[0.95, 0.22, Color(1.0, 0.84, 0.36, 0.96)],
			[0.985, 0.38, Color(1.0, 0.96, 0.78, 1.0)],
			[1.0, 0.04, Color(1.0, 0.55, 0.14, 0.0)],
		]
		for r_i in rings.size() - 1:
			var a_r: float = rings[r_i][0]
			var a_y: float = rings[r_i][1]
			var a_c: Color = rings[r_i][2]
			var b_r: float = rings[r_i + 1][0]
			var b_y: float = rings[r_i + 1][1]
			var b_c: Color = rings[r_i + 1][2]
			for i in segs:
				var th0 := TAU * float(i) / float(segs)
				var th1 := TAU * float(i + 1) / float(segs)
				var p00 := Vector3(cos(th0) * a_r, a_y, sin(th0) * a_r)
				var p10 := Vector3(cos(th1) * a_r, a_y, sin(th1) * a_r)
				var p11 := Vector3(cos(th1) * b_r, b_y, sin(th1) * b_r)
				var p01 := Vector3(cos(th0) * b_r, b_y, sin(th0) * b_r)
				st.set_color(a_c)
				st.add_vertex(p00)
				st.set_color(a_c)
				st.add_vertex(p10)
				st.set_color(b_c)
				st.add_vertex(p11)
				st.set_color(a_c)
				st.add_vertex(p00)
				st.set_color(b_c)
				st.add_vertex(p11)
				st.set_color(b_c)
				st.add_vertex(p01)
		return st.commit()

	func travel(ring, base: Vector3, calm: bool) -> void:
		var t: float = 1.0 - ring.seconds_until_live() / TRAVEL
		visible = not calm and t > 0.0 and t < 1.0
		if not visible:
			return
		var radius: float = lerpf(4.2, ring.r_in, t)
		var at: Vector3 = base.lerp(ring.centre, t)
		at.y = ring.centre.y + 0.12
		global_transform = Transform3D(Basis.from_scale(Vector3(radius, 1.5, radius)), at)
		var fade := smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.88, 1.0, t))
		material_override.albedo_color = Color(1.0, 0.82, 0.42, fade * FlashGuard.spike(0.36, 0.98))

	func pulse_at(ring, base: Vector3, calm: bool) -> void:
		if calm or not is_instance_valid(ring) or ring.is_done():
			hide_pulse()
			return
		mount_pulse()
		if not _mounted:
			return
		var live: bool = ring.is_live()
		var elapsed: float = ring.age - ring.warn_seconds if live else ring.age
		var strength := 1.0 if live else 0.72
		if elapsed < 0.0 or elapsed >= PULSE_LIFE:
			_pulse_ring.visible = false
			return
		var move_t := clampf(elapsed / PULSE_TRAVEL, 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - move_t, 2.2)
		var target_r: float = ring.r_out if live else ring.r_in
		var radius := lerpf(4.2, maxf(4.6, target_r), eased)
		var at: Vector3 = base.lerp(ring.centre, eased)
		at.y = ring.centre.y + 0.06
		# The pulse mesh stands 0.38 high at a scale of one: its crest stays under 0.3 m.
		var crest_h := lerpf(0.6, 0.35, eased)
		_pulse_ring.top_level = true
		_pulse_ring.global_transform = Transform3D(Basis.from_scale(Vector3(radius, crest_h, radius)), at)
		var alpha := smoothstep(0.0, 0.08, elapsed) * (1.0 - smoothstep(PULSE_TRAVEL * 0.75, PULSE_LIFE, elapsed))
		_pulse_mat.albedo_color = Color(1.0, 0.92, 0.72, alpha * strength * FlashGuard.spike(0.40, 1.0))
		_pulse_ring.visible = true

	func hide_pulse() -> void:
		if is_instance_valid(_pulse_ring):
			_pulse_ring.visible = false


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
