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
	const PULSE_TRAVEL := 0.48
	const PULSE_LIFE := 0.96

	var _pulse_ring: MeshInstance3D
	var _pulse_mat: StandardMaterial3D
	var _wall_in: MeshInstance3D
	var _wall_out: MeshInstance3D
	var _wall_mat: ShaderMaterial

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
		_wall_mat = _build_wall_material()
		var wall_mesh := _build_wall_mesh()
		_wall_in = _make_wall("SlagWallInner", wall_mesh)
		_wall_out = _make_wall("SlagWallOuter", wall_mesh)

	func _make_wall(label: String, wall_mesh: ArrayMesh) -> MeshInstance3D:
		var wall := MeshInstance3D.new()
		wall.name = label
		wall.visible = false
		wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wall.mesh = wall_mesh
		wall.material_override = _wall_mat
		return wall

	func _ensure_mounted() -> void:
		if _mounted:
			return
		var host := get_parent()
		if host == null:
			return
		# Mount as siblings on the arena so PressureWave hiding after preview never hides the live ring FX.
		_mounted = true
		host.add_child(_pulse_ring)
		host.add_child(_wall_in)
		host.add_child(_wall_out)

	func _exit_tree() -> void:
		if not _mounted:
			for node in [_pulse_ring, _wall_in, _wall_out]:
				if is_instance_valid(node) and node.get_parent() == null:
					node.free()

	static func _build_wall_material() -> ShaderMaterial:
		var shader := Shader.new()
		shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_opaque;
uniform float clock = 0.0;
uniform float gain = 1.0;
uniform float rise = 1.0;
uniform vec4 quenched = vec4(0.0);
void vertex() {
	float a = UV.x * 6.2831853;
	float h = UV.y;
	float swell = sin(a * 17.0 + clock * 2.4) * cos(a * 9.0 - clock * 1.9);
	float lip = sin(a * 43.0 - clock * 3.6 + h);
	VERTEX.xz *= 1.0 + 0.033 * sin(h * 3.8 + swell) + 0.009 * lip;
	VERTEX.y *= 0.45 + 0.19 * swell + 0.16 * lip;
}
void fragment() {
	if (quenched[min(3, int(UV.x * 4.0))] > 0.5) { discard; }
	float a = UV.x * 6.2831853;
	float h = UV.y;
	float flow = a * 37.0 + sin(a * 19.0 - clock * 2.0) + h * 3.0;
	float clots = sin(flow + clock * 3.4) * cos(a * 51.0 - h * 7.0 - clock);
	float cracks = 1.0 - smoothstep(0.02, 0.21, abs(clots - 0.33 + 0.09 * sin(h * 14.0)));
	float heat = (1.0 - smoothstep(0.0, 0.68, h)) + 0.52 * cracks;
	vec3 crust = mix(vec3(0.22,0.027,0.012), vec3(0.78,0.12,0.016), clots * 0.5 + 0.5);
	ALBEDO = (crust + vec3(1.5,0.58,0.055) * heat) * gain;
	ALPHA = rise * (1.0 - smoothstep(0.68 + clots * 0.16, 1.0, h));
}
"""
		var mat := ShaderMaterial.new()
		mat.shader = shader
		return mat

	static func _build_wall_mesh() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs := 192
		var rows := 4
		for r_i in rows:
			var v0 := float(r_i) / float(rows)
			var v1 := float(r_i + 1) / float(rows)
			for i in segs:
				var u0 := float(i) / float(segs)
				var u1 := float(i + 1) / float(segs)
				var a0 := TAU * u0
				var a1 := TAU * u1
				var p00 := Vector3(cos(a0), v0, sin(a0))
				var p10 := Vector3(cos(a1), v0, sin(a1))
				var p11 := Vector3(cos(a1), v1, sin(a1))
				var p01 := Vector3(cos(a0), v1, sin(a0))
				st.set_uv(Vector2(u0, v0))
				st.add_vertex(p00)
				st.set_uv(Vector2(u1, v0))
				st.add_vertex(p10)
				st.set_uv(Vector2(u1, v1))
				st.add_vertex(p11)
				st.set_uv(Vector2(u0, v0))
				st.add_vertex(p00)
				st.set_uv(Vector2(u1, v1))
				st.add_vertex(p11)
				st.set_uv(Vector2(u0, v1))
				st.add_vertex(p01)
		return st.commit()

	static func _build_pulse_mesh() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs := 64
		# Wide soft trailing wake + bright raised crest near outer edge (r=1.0).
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
		at.y = ring.centre.y + 0.22
		global_transform = Transform3D(Basis.from_scale(Vector3(radius, 3.2, radius)), at)
		var fade := smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.88, 1.0, t))
		material_override.albedo_color = Color(1.0, 0.82, 0.42, fade * FlashGuard.spike(0.36, 0.98))

	func pulse_at(ring, base: Vector3, calm: bool) -> void:
		if calm or not is_instance_valid(ring) or ring.is_done():
			hide_pulse()
			return
		_ensure_mounted()
		if not _mounted:
			return
		var quenched := Vector4.ZERO
		if ring.excluded.is_valid():
			for i in 4:
				var radial := Vector3.RIGHT.rotated(Vector3.UP, -(i + 0.5) * PI / 2)
				if ring.excluded.call(ring.centre + radial * ring.r_in):
					quenched[i] = 1.0
		_wall_mat.set_shader_parameter("quenched", quenched)
		var live: bool = ring.is_live()
		var bank: bool = ring.attack_id == "slag_ring_bank"
		var floor_y: float = ring.ground_at(ring.centre + Vector3.RIGHT * ring.r_in) + 0.08
		var outer_y: float = ring.ground_at(ring.centre + Vector3.RIGHT * ring.r_out) + 0.08
		if live:
			var live_age: float = maxf(0.0, ring.age - ring.warn_seconds)
			var remain: float = maxf(0.0, ring.live_seconds - live_age)
			var rise := smoothstep(0.0, 0.14, live_age) * smoothstep(0.0, 0.18, remain)
			var wall_h := (0.36 if bank else 3.15) * rise
			_wall_mat.set_shader_parameter("clock", ring.age)
			_wall_mat.set_shader_parameter("gain", FlashGuard.spike(0.35, 1.05))
			_wall_mat.set_shader_parameter("rise", rise)
			_wall_in.global_transform = Transform3D(Basis.from_scale(Vector3(ring.r_in, maxf(0.05, wall_h), ring.r_in)), Vector3(ring.centre.x, floor_y, ring.centre.z))
			_wall_out.global_transform = Transform3D(Basis.from_scale(Vector3(ring.r_out, maxf(0.05, wall_h * 1.18), ring.r_out)), Vector3(ring.centre.x, outer_y, ring.centre.z))
			_wall_in.visible = rise > 0.02
			_wall_out.visible = not bank and rise > 0.02
		else:
			# Rising waist-high heat containment curtain gives the striped danger ring unmistakable 3D volume as it charges.
			var warn: float = ring.warn_fraction()
			var warn_rise := smoothstep(0.05, 0.55, warn)
			var wall_h := (0.28 if bank else lerpf(1.25, 2.55, warn)) * warn_rise
			_wall_mat.set_shader_parameter("clock", ring.age)
			_wall_mat.set_shader_parameter("gain", FlashGuard.spike(0.22, lerpf(0.48, 0.85, warn)))
			_wall_mat.set_shader_parameter("rise", warn_rise)
			_wall_in.global_transform = Transform3D(Basis.from_scale(Vector3(ring.r_in, maxf(0.05, wall_h), ring.r_in)), Vector3(ring.centre.x, floor_y, ring.centre.z))
			_wall_out.global_transform = Transform3D(Basis.from_scale(Vector3(ring.r_out, maxf(0.05, wall_h * 1.15), ring.r_out)), Vector3(ring.centre.x, outer_y, ring.centre.z))
			_wall_in.visible = warn_rise > 0.02
			_wall_out.visible = not bank and warn_rise > 0.02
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
		at.y = ring.centre.y + 0.16
		var crest_h := lerpf(2.8, 1.25, eased) * (1.0 if live else 0.65)
		_pulse_ring.top_level = true
		_pulse_ring.global_transform = Transform3D(Basis.from_scale(Vector3(radius, crest_h, radius)), at)
		var alpha := smoothstep(0.0, 0.08, elapsed) * (1.0 - smoothstep(PULSE_TRAVEL * 0.75, PULSE_LIFE, elapsed))
		_pulse_mat.albedo_color = Color(1.0, 0.92, 0.72, alpha * strength * FlashGuard.spike(0.40, 1.0))
		_pulse_ring.visible = true

	func hide_pulse() -> void:
		if is_instance_valid(_pulse_ring):
			_pulse_ring.visible = false
		if is_instance_valid(_wall_in):
			_wall_in.visible = false
		if is_instance_valid(_wall_out):
			_wall_out.visible = false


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
