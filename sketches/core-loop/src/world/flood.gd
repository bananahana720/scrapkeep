extends Node3D

const SimClock := preload("res://src/core/sim_clock.gd")
const Palette := preload("res://src/core/palette.gd")
const ModelKit := preload("res://src/world/model_kit.gd")
const SIREN_MAST := preload("res://assets/models/world_one/poi_siren_mast.glb")
const FloodCycle := preload("res://src/world/flood_cycle.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const SluiceValves := preload("res://src/world/sluice_valves.gd")
const EventDirector := preload("res://src/world/event_director.gd")
const _EROSION_ATLAS := preload("res://assets/textures/fx/nb3_fx_erosion_atlas.png")
const _WIND_RIBBON := preload("res://assets/textures/fx/nb3_fx_wind_ribbon.png")


const DRAG := 2.6
const CURRENT := 6.0
const LIFT := 12.0
const WET_DEPTH := 2.5

var cycle: FloodCycle
var basin := {}
var sluice_valves: SluiceValves

var _floor_y := 0.0
var _plane: MeshInstance3D
var _quad: PlaneMesh
var _mast: Node3D
var _lamp: OmniLight3D
var _lamp_mesh: MeshInstance3D
var _lamp_material: StandardMaterial3D
var _klaxon_housing: MeshInstance3D
var _klaxon_beam: MeshInstance3D
var _beam_material: ShaderMaterial
var _water_material: ShaderMaterial
static var _water_shader: Shader
static var _beam_shader: Shader


static func reset_for_tests() -> void:
	CraftPropMeshes.reset_for_tests()
	_water_shader = null
	_beam_shader = null


static func warm_materials() -> Array[Material]:
	return [water_material(), _build_beam_material()]


func setup() -> void:
	visible = false
	_plane = MeshInstance3D.new()
	_quad = PlaneMesh.new()
	_plane.name = "WaterSurface"
	_plane.mesh = _quad
	_water_material = water_material()
	_plane.material_override = _water_material
	_plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_plane)

	_mast = Node3D.new()
	_mast.name = "KlaxonMast"
	_mast.scale = Vector3.ONE * (16.0 / 6.0)
	add_child(_mast)
	if ModelKit.whole(SIREN_MAST.resource_path, _mast) == null:
		var fallback := MeshInstance3D.new()
		fallback.name = "KlaxonTrussFallback"
		fallback.mesh = CraftPropMeshes.crane_mast(6.0)
		fallback.material_override = CraftPropMeshes.weathered_material(Palette.RUST, 0.74, 0.38, 0.0, "klaxon_mast_fallback")
		_mast.add_child(fallback)

	_lamp_material = Palette.solid(Palette.AMBER, 1.0)
	_lamp_mesh = MeshInstance3D.new()
	_lamp_mesh.name = "KlaxonBulb"
	_lamp_mesh.mesh = _klaxon_lens_mesh()
	_lamp_mesh.material_override = _lamp_material
	add_child(_lamp_mesh)

	_klaxon_housing = MeshInstance3D.new()
	_klaxon_housing.name = "KlaxonHousing"
	_klaxon_housing.mesh = _klaxon_housing_mesh()
	_klaxon_housing.material_override = CraftPropMeshes.weathered_material(Palette.CHARCOAL.lightened(0.14), 0.64, 0.52, 0.0, "klaxon_housing")
	_lamp_mesh.add_child(_klaxon_housing)

	_klaxon_beam = MeshInstance3D.new()
	_klaxon_beam.name = "KlaxonBeam"
	_klaxon_beam.mesh = _klaxon_beam_mesh()
	_beam_material = _make_beam_material()
	_klaxon_beam.material_override = _beam_material
	_klaxon_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_klaxon_beam.visible = false
	_lamp_mesh.add_child(_klaxon_beam)

	_lamp = OmniLight3D.new()
	_lamp.light_color = Palette.AMBER
	_lamp.omni_range = 70.0
	_lamp.light_energy = 0.0
	add_child(_lamp)

	sluice_valves = SluiceValves.new()
	add_child(sluice_valves)


func configure(basin_record: Dictionary, floor_y: float, mast: Vector3) -> void:
	basin = basin_record
	_floor_y = floor_y
	if sluice_valves != null:
		var host_ctx = _resolve_ctx()
		var stage_live: bool = host_ctx != null and host_ctx.get("world") != null and host_ctx.world.get("events") != null
		if stage_live:
			sluice_valves.sync_stage(host_ctx)
		else:
			sluice_valves.clear_valves()
	visible = not basin.is_empty() and cycle != null
	if not visible:
		return
	_quad.size = basin["plane_size"]
	var centre: Vector2 = basin["plane_centre"]
	_plane.position = Vector3(centre.x, _floor_y, centre.y)
	_mast.position = mast
	_lamp_mesh.position = mast + Vector3.UP * 17.0
	_lamp.position = _lamp_mesh.position


func surface_y() -> float:
	if basin.is_empty() or cycle == null:
		return -INF
	return _floor_y + cycle.depth(basin["depth"])


func render() -> void:
	if not visible:
		return
	_plane.position.y = surface_y()
	var motion := 0.0 if MotionPrefs.reduced_motion else 1.0
	if _water_material != null:
		_water_material.set_shader_parameter("motion", motion)
	var pulse := 0.0
	var active_klaxon := cycle.klaxon()
	if active_klaxon:
		pulse = 0.5 + 0.5 * sin(SimClock.display_msec() * 0.009)
	_lamp.light_energy = FlashGuard.spike(0.0, pulse * 9.0)
	_lamp_material.emission_energy_multiplier = FlashGuard.spike(0.4, 0.4 + pulse * 5.0)
	if _klaxon_beam != null:
		_klaxon_beam.visible = active_klaxon
		if active_klaxon:
			if not MotionPrefs.reduced_motion:
				_klaxon_beam.rotation.y = SimClock.display_msec() * 0.0022
			if _beam_material != null:
				_beam_material.set_shader_parameter("motion", motion)
				_beam_material.set_shader_parameter("intensity", FlashGuard.spike(0.18, 0.18 + pulse * 0.44))


func in_basin(point: Vector3) -> bool:
	if basin.is_empty() or cycle == null:
		return false
	return Vector2(point.x, point.z).distance_to(basin["centre"]) < basin["radius"]


func submersion(point: Vector3) -> float:
	if not in_basin(point):
		return 0.0
	return clampf((surface_y() - point.y) / WET_DEPTH, 0.0, 1.0)


func external_accel(point: Vector3, velocity: Vector3) -> Vector3:
	var wet := submersion(point)
	if wet <= 0.0:
		return Vector3.ZERO
	var centre: Vector2 = basin["centre"]
	var to_centre := Vector3(centre.x - point.x, 0.0, centre.y - point.z)
	var current := to_centre.normalized() if to_centre.length() > 1.0 else Vector3.ZERO
	# The water catches a fall and never holds down a leap, and along the ground
	# it never brakes a ball that rolls: it only carries, turns and lifts it.
	var drag := -velocity * DRAG
	drag.y = maxf(drag.y, 0.0)
	return EventDirector.never_brake((drag + current * CURRENT + Vector3.UP * LIFT) * wet, velocity)


func _resolve_ctx():
	var p := get_parent()
	while p != null:
		if "ctx" in p and p.get("ctx") != null:
			return p.get("ctx")
		p = p.get_parent()
	return null


static func _cached_mesh(_key: String, builder: Callable) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.call(st)
	st.generate_tangents()
	return st.commit()


static func _klaxon_lens_mesh() -> ArrayMesh:
	return _cached_mesh("klaxon_lens", func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, -0.62, 0.0), 1.05, 1.24, 0.56, 8, 0.08, 0.5)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 0.0, 0.0), 1.26, 1.26, 0.72, 8, 0.1, 0.5)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 0.62, 0.0), 1.24, 0.96, 0.54, 8, 0.08, 0.5)
	)


static func _klaxon_housing_mesh() -> ArrayMesh:
	return _cached_mesh("klaxon_housing", func(st: SurfaceTool) -> void:
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, -1.18, 0.0), 1.62, 1.48, 0.54, 10, 0.06, 0.45)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 1.22, 0.0), 1.72, 1.12, 0.62, 10, 0.08, 0.45)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 1.72, 0.0), 0.34, 0.16, 0.48, 8, 0.03, 0.5)
		for k in 6:
			var a := TAU * float(k) / 6.0
			var xf := Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * 1.46, 0.02, sin(a) * 1.46))
			CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.16, 2.25, 0.18), 0.025, 0.5, xf)
		for sx in [-1.0, 1.0]:
			var horn_xf := Transform3D(Basis(Vector3.FORWARD, sx * PI * 0.5), Vector3(sx * 1.95, -1.05, 0.0))
			CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 0.28, 0.76, 1.15, 8, 0.04, 0.5, horn_xf)
	)


static func _klaxon_beam_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 14
	var length := 13.5
	var r0 := 0.88
	var r1 := 3.4
	for side in [-1.0, 1.0]:
		for s in segs:
			var a0 := TAU * float(s) / float(segs)
			var a1 := TAU * float(s + 1) / float(segs)
			var p0 := Vector3(side * 1.1, cos(a0) * r0, sin(a0) * r0)
			var p1 := Vector3(side * 1.1, cos(a1) * r0, sin(a1) * r0)
			var p2 := Vector3(side * length, cos(a1) * r1 - 1.6, sin(a1) * r1)
			var p3 := Vector3(side * length, cos(a0) * r1 - 1.6, sin(a0) * r1)
			st.set_uv(Vector2(0.0, float(s) / float(segs)))
			st.add_vertex(p0)
			st.set_uv(Vector2(0.0, float(s + 1) / float(segs)))
			st.add_vertex(p1)
			st.set_uv(Vector2(1.0, float(s + 1) / float(segs)))
			st.add_vertex(p2)
			st.set_uv(Vector2(0.0, float(s) / float(segs)))
			st.add_vertex(p0)
			st.set_uv(Vector2(1.0, float(s + 1) / float(segs)))
			st.add_vertex(p2)
			st.set_uv(Vector2(1.0, float(s) / float(segs)))
			st.add_vertex(p3)
	st.generate_normals()
	return st.commit()


static func water_material(banks := false) -> ShaderMaterial:
	if _water_shader == null:
		_water_shader = Shader.new()
		_water_shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
uniform sampler2D foam_map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D streak_map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 deep_col : source_color = vec3(0.18, 0.40, 0.42);
uniform vec3 mid_col : source_color = vec3(0.36, 0.63, 0.61);
uniform vec3 seafoam_col : source_color = vec3(0.68, 0.82, 0.78);
uniform vec3 crest_col : source_color = vec3(0.89, 0.91, 0.83);
uniform vec3 ink_col : source_color = vec3(0.16, 0.21, 0.23);
uniform float motion = 1.0;
uniform bool banks = false;
varying vec3 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * 0.16 * motion;
	vec2 uv_a = v_world.xz * 0.08 + vec2(t * 0.55, t * 0.32);
	vec2 uv_b = v_world.xz * 0.14 + vec2(-t * 0.35, t * 0.48);
	float foam_a = texture(foam_map, uv_a).g;
	float foam_b = texture(foam_map, uv_b).g;
	float flow = texture(streak_map, v_world.xz * 0.09 + vec2(t * 0.8, -t * 0.25)).a;
	float f = foam_a * 0.60 + foam_b * 0.26 + flow * 0.24;
	float aa = max(fwidth(f), 0.015);
	float mid_t = smoothstep(0.40 - aa, 0.48 + aa, f);
	float sea_t = smoothstep(0.60 - aa, 0.66 + aa, f);
	float crest_t = smoothstep(0.73 - aa, 0.78 + aa, f);
	float ink_t = smoothstep(0.68 - aa, 0.72, f) * (1.0 - smoothstep(0.72, 0.76 + aa, f));
	vec3 col = mix(deep_col, mid_col, mid_t);
	col = mix(col, seafoam_col, sea_t);
	col = mix(col, crest_col, crest_t);
	col = mix(col, ink_col, ink_t * 0.85);
	float opacity = clamp(mix(0.78, 0.95, crest_t), 0.0, 0.96);
	if (banks) {
		float edge = min(min(UV.x, 1.0 - UV.x), 3.0 * min(UV.y, 1.0 - UV.y));
		float shore = edge - 0.028 * (flow + foam_b);
		opacity *= smoothstep(0.0, 0.05, shore);
		col = mix(col, crest_col, 0.78 * (1.0 - smoothstep(0.04, 0.08, shore)));
	}
	ALBEDO = col;
	ALPHA = opacity;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _water_shader
	mat.set_shader_parameter("banks", banks)
	mat.set_shader_parameter("foam_map", _WIND_RIBBON)
	mat.set_shader_parameter("streak_map", _EROSION_ATLAS)
	mat.set_shader_parameter("motion", 0.0 if MotionPrefs.reduced_motion else 1.0)
	return mat


func _make_beam_material() -> ShaderMaterial:
	return _build_beam_material()


static func _build_beam_material() -> ShaderMaterial:
	if _beam_shader == null:
		_beam_shader = Shader.new()
		_beam_shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform sampler2D streak_map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 beam_color : source_color = vec3(0.95, 0.66, 0.24);
uniform float intensity = 0.45;
uniform float motion = 1.0;

void fragment() {
	// Clean longitudinal taper (zero bleed past cone tip) + opaque solid-plateau #1F1D19 comic edge accent!
	float along = smoothstep(0.0, 0.07, UV.x) * (1.0 - smoothstep(0.50, 0.92, UV.x));
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float cone_edge = smoothstep(0.02, 0.08, facing);
	float edge_ink = 1.0 - smoothstep(0.14, 0.25, facing);
	// Crisp hard-stepped radiating amber-orange acoustic arcs (#F4C155 -> #F09736) framed by #1F1D19!
	float pulse_wave = sin((UV.x * 4.5 - TIME * 1.4 * motion) * 6.283185) * 0.5 + 0.5;
	float ray = texture(streak_map, vec2(UV.y * 2.2, UV.x * 1.1 - TIME * 0.42 * motion)).a;
	float band_t = smoothstep(0.42, 0.50, pulse_wave * 0.68 + ray * 0.32);
	float core_t = smoothstep(0.68, 0.78, pulse_wave * 0.58 + facing * 0.42);
	vec3 deep_orange = vec3(0.840, 0.220, 0.024);
	vec3 warm_amber = vec3(0.920, 0.500, 0.070);
	vec3 gold_core = vec3(0.980, 0.780, 0.220);
	vec3 col = mix(deep_orange, warm_amber, band_t);
	col = mix(col, gold_core, core_t * 0.75);
	col = mix(col, vec3(0.014, 0.012, 0.010), edge_ink * 0.96);
	float wave_alpha = mix(0.72, 1.0, band_t);
	ALBEDO = col;
	ALPHA = clamp(along * cone_edge * max(wave_alpha, edge_ink) * clamp(0.56 + intensity * 0.80, 0.0, 0.92), 0.0, 0.92);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _beam_shader
	mat.set_shader_parameter("streak_map", _EROSION_ATLAS)
	mat.set_shader_parameter("beam_color", Palette.AMBER.lerp(Palette.SODIUM, 0.35))
	mat.set_shader_parameter("intensity", 0.0)
	mat.set_shader_parameter("motion", 0.0 if MotionPrefs.reduced_motion else 1.0)
	return mat
