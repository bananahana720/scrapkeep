extends Node3D

const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Finishes := preload("res://src/presentation/highdraft_finishes.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const FlashGuard := preload("res://src/presentation/flash_guard.gd")
const Kit := preload("res://src/presentation/world_fx/world_fx_kit.gd")
const LoreRows := preload("res://src/core/lore_rows.gd")
const StageBeats := preload("res://src/core/stage_beats.gd")
const SHADER_DIR := "res://assets/materials/highdraft/"
const CATCH_SECONDS := 0.4
const CATCH_DEPTH := 0.15
const CAPTURE_DEPTH := 0.05
const CAPTURE_AT := 0.2
const VISUAL_CATCH_GAIN := 2.0
const RIPPLE_SECONDS := 0.5
const CAPTURE_RIPPLE_SECONDS := 0.3
const CAPTURE_RIPPLE_SCALE := 0.5
const PULSE_SECONDS := 0.2
const CATCH_RADIUS := 6.0
const CHUNK := 32.0
const CLOUD_WRAP := 650.0
const CLOUD_STEP := 0.1
static var MOTE_COUNTS: Array = EventKinds.juice("thermal_ride")["motes"]
static var STREAK_COUNTS: Array = EventKinds.juice("thermal_ride")["streaks"]

static var shader_dir := SHADER_DIR
var thermals: Array[Dictionary] = []
var chunks := {}
var active_catches: Array[Dictionary] = []
var clouds: MultiMeshInstance3D
var cloud_origins: Array[Transform3D] = []
var cloud_placements: Array[Transform3D] = []
var cloud_velocities: Array[Vector3] = []
var clock := 0.0
var frozen := false
static var preferred: bool:
	get:
		return Kit.reduced_motion
	set(on):
		Kit.reduced_motion = on
var reduced_motion := preferred
var low := false
var _map
var _last_ball := Vector3.INF
var _cloud_wait := 0.0
var _warned_net := false
var _net_dust: Array[GPUParticles3D] = []
var _net_dust_next := 0
const RING_SPIN := 0.3
const BUCKET_SPEED := 3.2
const GYPSUM_PERIOD := 26.0
const STRIKE_BEATS := 8
const STRIKE_FALLBACK_S := 4.0
const STRIKE_REACH := 160.0
const BOLT_SECONDS := 0.32
const BOLT_HEIGHT := 140.0
const BOLT_SEGMENTS := 9
const BOLT_WIDTH := 1.1
const BOLT_COLOUR := Color("e4ecff")
const CARD_LAYER := 34
var rings: Array[Dictionary] = []
var buckets: Array[Dictionary] = []
var rods: Array[Dictionary] = []
var gypsum: MultiMeshInstance3D
var gypsum_rest: Array[Transform3D] = []
var shear_streaks: MultiMeshInstance3D
var shear_transforms: Array[Transform3D] = []
var _shear_seeds: Array[Dictionary] = []
var bolts: Array[Dictionary] = []
var beat_offset := Callable()
var _last_offset := INF
var _beats := 0
var _strike_wait := 0.0
var _strike_next := 0
var _bolt_material: Material
static var _shear_shader: Shader
static var _thermal_shader: Shader


static func reset_for_tests() -> void:
	_shear_shader = null
	_thermal_shader = null


static func warm_materials() -> Array[Material]:
	var shear := _build_shear_material()
	var thermal := ShaderMaterial.new()
	thermal.shader = _build_thermal_shader()
	var wind := FxLibrary.wind_ribbon()
	if wind != null:
		thermal.set_shader_parameter("wind_ribbon_map", wind)
	return [shear, thermal]
var _card_layer: CanvasLayer
var _card_title: Label
var _card_line: Label
var _card_left := 0.0
var _tint: ColorRect
var _tint_from := Color(0, 0, 0, 0)
var _tint_to := Color(0, 0, 0, 0)
var _tint_left := 0.0
var _tint_seconds := 0.0
var _events


func bind_events(events) -> void:
	if _events == events or events == null:
		return
	_events = events
	if events.has_signal("boss_arena_entered") and not events.boss_arena_entered.is_connected(_dismiss_cards):
		events.boss_arena_entered.connect(_dismiss_cards)
	if events.has_signal("stage_content_cleared") and not events.stage_content_cleared.is_connected(_on_content_cleared):
		events.stage_content_cleared.connect(_on_content_cleared)
	if events.has_signal("flow_changed") and not events.flow_changed.is_connected(_on_flow_changed):
		events.flow_changed.connect(_on_flow_changed)


func _on_content_cleared(_reason: String) -> void:
	_dismiss_cards()


func _on_flow_changed(flow_state: String) -> void:
	if flow_state not in ["stage", "beacon", "gates"]:
		_dismiss_cards()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_dismiss_cards()


static func install(scenery: Node3D, presence: Node, map) -> Node3D:
	var rise := _shader("thermal_rise.gdshader")
	var sag := _shader("net_catch.gdshader")
	if rise == null or sag == null:
		push_warning("highdraft_fx: shaders unavailable; existing Highdraft scenery retained")
		return null
	var fx := new()
	fx.name = "WindEffects"
	fx._map = map
	scenery.add_child(fx)
	for i in int(FxLibrary.spec("net_dust")["pool"]):
		var dust := FxLibrary.build("net_dust")
		dust.name = "NetDust%d" % i
		fx.add_child(dust)
		fx._net_dust.append(dust)
	for row in presence.thermals:
		fx._thermal(row, rise)
	var deck := scenery.get_node_or_null("NetDeck")
	if deck != null:
		for chunk: MultiMeshInstance3D in deck.find_children("Tiles_*", "MultiMeshInstance3D", false, false):
			fx._net_chunk(chunk, sag)
	fx.clouds = scenery.get_node_or_null("Sky/CloudDeck") as MultiMeshInstance3D
	fx._clouds()
	fx._valley(presence)
	fx._build_shear_streaks()
	Kit.follow_quality(fx)
	return fx


func _build_shear_streaks() -> void:
	var count := 24
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = count
	mm.mesh = _shear_ribbon_mesh(6.4, 0.42)
	var mat := _make_shear_material()
	var view := MultiMeshInstance3D.new()
	view.name = "HighdraftWindShear"
	view.multimesh = mm
	view.material_override = mat
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x816D
	_shear_seeds.clear()
	shear_transforms.clear()
	for i in count:
		var origin := Vector3(rng.randf_range(-160.0, 160.0), rng.randf_range(8.0, 44.0), rng.randf_range(-160.0, 160.0))
		var speed := rng.randf_range(16.0, 32.0)
		var phase := rng.randf_range(0.0, TAU)
		_shear_seeds.append({"origin": origin, "speed": speed, "phase": phase})
		var xf := Transform3D(Basis.IDENTITY, origin)
		shear_transforms.append(xf)
		mm.set_instance_transform(i, xf)
		mm.set_instance_color(i, Color(0.89, 0.88, 0.80, 0.58))
	add_child(view)
	shear_streaks = view


static func _shear_ribbon_mesh(length: float, max_width: float) -> ArrayMesh:
	# Calligraphic curved taper-ribbon mesh (no raw BoxMesh!) tapering to needle whip-tails at both ends.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 8
	for i in segs:
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var x0 := (u0 - 0.5) * length
		var x1 := (u1 - 0.5) * length
		var w0 := max_width * sin(u0 * PI)
		var w1 := max_width * sin(u1 * PI)
		var bow0 := sin(u0 * TAU) * 0.24
		var bow1 := sin(u1 * TAU) * 0.24
		var a0 := Vector3(x0, bow0 - w0 * 0.5, 0.0)
		var b0 := Vector3(x0, bow0 + w0 * 0.5, 0.0)
		var a1 := Vector3(x1, bow1 - w1 * 0.5, 0.0)
		var b1 := Vector3(x1, bow1 + w1 * 0.5, 0.0)
		for vtx in [[a0, Vector2(0.0, u0)], [b0, Vector2(1.0, u0)], [b1, Vector2(1.0, u1)],
				[a0, Vector2(0.0, u0)], [b1, Vector2(1.0, u1)], [a1, Vector2(0.0, u1)]]:
			st.set_normal(Vector3.BACK)
			st.set_uv(vtx[1])
			st.add_vertex(vtx[0])
	return st.commit()


func _make_shear_material() -> ShaderMaterial:
	return _build_shear_material()


static func _build_shear_material() -> ShaderMaterial:
	if _shear_shader == null:
		_shear_shader = Shader.new()
		_shear_shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
uniform sampler2D wind_map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 ivory_col : source_color = vec3(0.89, 0.88, 0.80);
uniform vec3 sky_col : source_color = vec3(0.67, 0.76, 0.78);
uniform vec3 slate_ink : source_color = vec3(0.16, 0.21, 0.24);

void fragment() {
	float rib = texture(wind_map, vec2(UV.x * 0.24 + 0.04, UV.y)).r;
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float along = sin(clamp(UV.y, 0.0, 1.0) * 3.14159);
	float field = (0.68 * across + 0.34 * rib * across) * smoothstep(0.0, 0.14, along);
	float aa = clamp(fwidth(field), 0.015, 0.055);
	float cut = 0.22;
	if (field < cut) {
		discard;
	}
	float band = field - cut;
	float cel_face = smoothstep(0.42 - aa, 0.54 + aa, UV.x);
	vec3 col = mix(sky_col, ivory_col, cel_face);
	float rim = 1.0 - smoothstep(0.08, max(0.16, aa * 2.0), band);
	col = mix(col, slate_ink, rim * 0.98);
	float near_fade = smoothstep(2.5, 6.5, length(VERTEX));
	ALBEDO = col;
	ALPHA = clamp(smoothstep(0.0, aa * 1.1, band) * 0.95 * near_fade, 0.0, 0.96);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _shear_shader
	var wind := FxLibrary.wind_ribbon()
	if wind != null:
		mat.set_shader_parameter("wind_map", wind)
	return mat


func _make_thermal_shader() -> Shader:
	return _build_thermal_shader()


static func _build_thermal_shader() -> Shader:
	if _thermal_shader == null:
		_thermal_shader = Shader.new()
		_thermal_shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;

uniform sampler2D wind_ribbon_map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float fx_time = 0.0;
uniform float column_height = 40.0;
uniform float column_radius = 5.0;
uniform float occupied = 0.0;
uniform vec4 lift_tint : source_color;
uniform vec4 edge_tint : source_color;
uniform float idle_opacity = 0.72;
uniform float occupied_opacity = 0.92;
instance uniform float is_ribbon = 1.0;

varying float fade;
varying float rise_t;
varying vec2 ribbon_uv;
varying vec2 mesh_uv;

void vertex() {
	float speed = 4.0 * mix(0.82, 1.24, INSTANCE_CUSTOM.w);
	float y = mod(INSTANCE_CUSTOM.x * column_height + fx_time * speed, column_height);
	float rise = y / max(column_height, 0.001);
	float swirl = mix(0.45, 0.95, occupied);
	float twist = rise * mix(3.2, 4.6, occupied);
	float base_angle = INSTANCE_CUSTOM.y * 6.283185 + fx_time * swirl + twist;
	float base_r = mix(0.58, 1.12, pow(rise, 0.72)) * column_radius;
	float radius = mix(0.66, 1.04, INSTANCE_CUSTOM.z) * base_r;

	if (is_ribbon > 0.5) {
		// Wrap EVERY wind ribbon concentrically around the thermal cylinder in a smooth 150 deg helical arc (ZERO cornstalk blades!).
		float u_len = UV.y;
		float u_wid = UV.x * 2.0 - 1.0;
		float taper = 0.14 + 0.86 * sin(clamp(u_len, 0.0, 1.0) * 3.14159);
		float arc_span = mix(2.25, 2.75, occupied) * mix(0.85, 1.15, INSTANCE_CUSTOM.w);
		float theta = base_angle + (u_len - 0.5) * arc_span;
		float r_cyl = radius * (0.94 + 0.08 * sin(u_len * 3.14159));
		float climb = mix(3.8, 5.0, occupied);
		float ribbon_h = mix(1.05, 1.42, occupied) * taper;
		float y_cyl = y + (u_len - 0.5) * climb + u_wid * ribbon_h * 0.5;
		VERTEX = vec3(cos(theta) * r_cyl, y_cyl, sin(theta) * r_cyl);
		NORMAL = normalize(vec3(cos(theta), 0.18, sin(theta)));
	} else {
		// Compact floating Highdraft grit chips hugging the spiral (ZERO tall vertical teardrop/cone specks!).
		float c = cos(base_angle);
		float s = sin(base_angle);
		vec3 chip = vec3(VERTEX.x * 0.95, VERTEX.y * 0.42, VERTEX.z * 0.95);
		VERTEX = vec3(chip.x * c - chip.z * s, chip.y, chip.x * s + chip.z * c) + vec3(c * radius, y, s * radius);
	}

	fade = smoothstep(0.0, 0.06, rise) * (1.0 - smoothstep(0.84, 1.0, rise));
	rise_t = rise;
	mesh_uv = UV;
	float lane = floor(INSTANCE_CUSTOM.y * 4.0) * 0.24 + 0.03;
	ribbon_uv = vec2(
		lane + UV.x * 0.20,
		UV.y * 0.90 - fx_time * 0.55 + INSTANCE_CUSTOM.x * 1.4
	);
}

void fragment() {
	float op = mix(idle_opacity, occupied_opacity, occupied);
	// Bold true-linear #3A444B slate-ink outline so ribbons & chips pop cleanly on both sky blue and sunlit sand!
	vec3 slate_ink = vec3(0.025, 0.036, 0.044);
	if (is_ribbon < 0.5) {
		float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
		float aa_m = max(fwidth(facing), 0.02);
		float rim_m = 1.0 - smoothstep(0.32 - aa_m, 0.52 + aa_m, facing);
		vec3 grit_col = mix(vec3(0.407, 0.533, 0.578), vec3(0.768, 0.720, 0.520), smoothstep(0.44, 0.68, facing));
		grit_col = mix(grit_col, mix(lift_tint.rgb, vec3(0.84, 0.82, 0.68), 0.45), occupied * 0.35);
		ALBEDO = mix(grit_col, slate_ink, rim_m * 0.96);
		ALPHA = clamp(fade * clamp(op * 1.08, 0.0, 0.96), 0.0, 0.96);
	} else {
		float brush = texture(wind_ribbon_map, ribbon_uv).r;
		float across = 1.0 - abs(mesh_uv.x * 2.0 - 1.0);
		float along = sin(clamp(mesh_uv.y, 0.0, 1.0) * 3.14159);
		// Higher across weight + clamped fwidth eliminates grazing stipple speckles; fade erodes cleanly instead of smudging!
		float field = (0.68 * across + 0.34 * brush * across) * smoothstep(0.0, 0.14, along);
		float aa = clamp(fwidth(field), 0.015, 0.055);
		float cut = mix(0.72, 0.20, fade);
		if (field < cut) {
			discard;
		}
		float band = field - cut;
		vec3 ivory = vec3(0.768, 0.753, 0.610);
		vec3 sky_under = vec3(0.407, 0.533, 0.578);
		float face_t = smoothstep(0.40 - aa, 0.54 + aa, mesh_uv.x * 0.80 + band * 0.28);
		vec3 col = mix(sky_under, ivory, face_t);
		col = mix(col, mix(lift_tint.rgb * 0.92, ivory, 0.55), occupied * 0.34);
		// Solid-plateau #3A444B slate-ink outline stays crisp & opaque even on idle thermals over sky & bright sand!
		float ink_rim = 1.0 - smoothstep(0.085, max(0.18, aa * 2.0), band);
		col = mix(col, slate_ink, ink_rim * 0.98);
		ALBEDO = col;
		ALPHA = clamp(smoothstep(0.0, aa * 1.1, band) * clamp(max(op, 0.90), 0.0, 0.97), 0.0, 0.97);
	}
}
"""
	return _thermal_shader


static func _shader(file: String) -> Shader:
	var path := shader_dir + file
	return load(path) as Shader if ResourceLoader.exists(path) else null


func _thermal(row: Dictionary, shader: Shader) -> void:
	var material := ShaderMaterial.new()
	material.shader = _make_thermal_shader() if shader != null else null
	material.set_shader_parameter("column_height", row.height)
	material.set_shader_parameter("column_radius", row.radius)
	material.set_shader_parameter("lift_tint", EventKinds.world_row("thermal_ride").color)
	material.set_shader_parameter("edge_tint", Kit.dressing_colour("hd_thermal_edge"))
	material.set_shader_parameter("idle_opacity", Kit.dressing_alpha("hd_thermal_idle"))
	material.set_shader_parameter("occupied_opacity", Kit.dressing_alpha("hd_thermal_occupied"))
	var wind_tex := FxLibrary.wind_ribbon()
	if wind_tex != null:
		material.set_shader_parameter("wind_ribbon_map", wind_tex)
	var mote := preload("res://src/presentation/world23_chunk_craft.gd").get_thermal_mote_mesh()
	var streak := _lift_chevron()
	var rng := RandomNumberGenerator.new()
	rng.seed = 6_310_006 + thermals.size()
	var views: Array[MultiMeshInstance3D] = []
	for kind in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = mote if kind == 0 else streak
		mm.instance_count = MOTE_COUNTS[1] if kind == 0 else STREAK_COUNTS[1]
		var idle_n: int = MOTE_COUNTS[0] if kind == 0 else STREAK_COUNTS[0]
		var extra_n: int = maxi(1, mm.instance_count - idle_n)
		for i in mm.instance_count:
			mm.set_instance_transform(i, Transform3D.IDENTITY)
			# Stratify vertical & angular phases across BOTH idle subset [0..idle_n) and occupied additions so spirals stay continuous!
			var y_slot: float = ((float(i) + 0.30 + rng.randf() * 0.40) / float(idle_n)) if i < idle_n \
				else ((float(i - idle_n) + 0.25 + rng.randf() * 0.50) / float(extra_n))
			var ang_slot: float = fposmod((float(i) * 0.381966 + rng.randf() * 0.12), 1.0)
			mm.set_instance_custom_data(i, Color(clampf(y_slot, 0.04, 0.96), ang_slot, sqrt(rng.randf()), rng.randf()))
		var view := MultiMeshInstance3D.new()
		view.name = "Motes_%d" % thermals.size() if kind == 0 else "Streaks_%d" % thermals.size()
		view.multimesh = mm
		view.material_override = material
		view.set_instance_shader_parameter("is_ribbon", float(kind))
		view.position = row.base
		view.custom_aabb = AABB(Vector3(-row.radius, -1.0, -row.radius), Vector3(row.radius * 2.0, row.height + 2.0, row.radius * 2.0))
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(view)
		GraphicsPreset.register_scenery(view)
		views.append(view)
	thermals.append({"presence": row, "material": material, "views": views, "occupied": false})


static func _lift_chevron() -> ArrayMesh:
	# Bold sweeping helical calligraphic wind-ribbon banner (~40 deg helical diagonal pitch, broad camera-readable face!).
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 12
	var arc_span := PI * 0.72
	var arc_r := 1.48
	var rise_h := 2.35
	var ribbon_w := 1.22
	for i in segs:
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var a0 := (t0 - 0.5) * arc_span
		var a1 := (t1 - 0.5) * arc_span
		var w0 := ribbon_w * (0.20 + 0.80 * sin(t0 * PI))
		var w1 := ribbon_w * (0.20 + 0.80 * sin(t1 * PI))
		var c0 := Vector3(sin(a0) * arc_r, (t0 - 0.5) * rise_h, (cos(a0) - 0.72) * arc_r)
		var c1 := Vector3(sin(a1) * arc_r, (t1 - 0.5) * rise_h, (cos(a1) - 0.72) * arc_r)
		# Orient ribbon breadth cleanly perpendicular to both spiral tangent and outward radial normal so side views see full width!
		var tan0 := Vector3(cos(a0) * arc_r * arc_span, rise_h, -sin(a0) * arc_r * arc_span).normalized()
		var tan1 := Vector3(cos(a1) * arc_r * arc_span, rise_h, -sin(a1) * arc_r * arc_span).normalized()
		var out0 := Vector3(sin(a0), 0.0, cos(a0)).normalized()
		var out1 := Vector3(sin(a1), 0.0, cos(a1)).normalized()
		var off0 := out0.cross(tan0).normalized() * w0 * 0.5
		var off1 := out1.cross(tan1).normalized() * w1 * 0.5
		var p0 := c0 - off0
		var p1 := c0 + off0
		var p2 := c1 + off1
		var p3 := c1 - off1
		for vtx in [[p0, Vector2(0.0, t0)], [p1, Vector2(1.0, t0)], [p2, Vector2(1.0, t1)],
				[p0, Vector2(0.0, t0)], [p2, Vector2(1.0, t1)], [p3, Vector2(0.0, t1)]]:
			st.set_uv(vtx[1])
			st.add_vertex(vtx[0])
	st.generate_normals()
	return st.commit()


func _net_chunk(view: MultiMeshInstance3D, shader: Shader) -> void:
	var source := view.multimesh.mesh.surface_get_material(0) as StandardMaterial3D
	if source == null:
		if not _warned_net:
			_warned_net = true
			push_warning("highdraft_fx: net material unavailable; affected chunks retain their original weave")
		return
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("atlas", source.albedo_texture)
	material.set_shader_parameter("tint", source.albedo_color)
	material.set_shader_parameter("finish_roughness", source.roughness)
	material.set_shader_parameter("finish_metallic", source.metallic)
	material.set_shader_parameter("cord_tint", Finishes.LOOK["bone"])
	material.set_shader_parameter("fade_end", 0.5)
	material.set_shader_parameter("catch_point", Vector4(0.0, 0.0, 0.0, CATCH_RADIUS))
	material.set_shader_parameter("visual_catch_gain", VISUAL_CATCH_GAIN)
	material.set_shader_parameter("ring_glow", Kit.dressing_colour("hd_net_ring"))
	view.material_override = material
	view.custom_aabb = view.custom_aabb.grow(CATCH_DEPTH * VISUAL_CATCH_GAIN)
	var at: Vector3 = (view.get_meta("placements") as Array[Transform3D])[0].origin
	chunks[Vector2i(floori(at.x / CHUNK), floori(at.z / CHUNK))] = material


func _clouds() -> void:
	if clouds == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 6_310_036
	var placements: Array[Transform3D] = clouds.get_meta("placements")
	for i in clouds.multimesh.instance_count:
		cloud_origins.append(placements[i])
		cloud_placements.append(placements[i])
		cloud_velocities.append(Vector3(rng.randf_range(0.08, 0.14), 0.0, rng.randf_range(0.025, 0.055)))
	clouds.custom_aabb = AABB(Vector3(-900.0, -34.0, -900.0), Vector3(1800.0, 16.0, 1800.0))


func _sync_dressing() -> void:
	low = Kit.low_preset()
	for row in thermals:
		_density(row)


func _density(row: Dictionary) -> void:
	var state := 1 if row.occupied else 0
	for kind in 2:
		var view: MultiMeshInstance3D = row.views[kind]
		var id := "hd_thermal_motes" if kind == 0 else "hd_thermal_streaks"
		var amount: int = MOTE_COUNTS[state] if kind == 0 else STREAK_COUNTS[state]
		view.multimesh.visible_instance_count = Kit.dressing_count(id, amount, low)
		view.visible = Kit.dressing_shown(id)


func step(delta: float, ball: Vector3) -> void:
	if frozen:
		return
	clock += delta
	for row in thermals:
		var occupied: bool = row.presence.state == "occupied"
		if occupied != row.occupied:
			row.occupied = occupied
			row.material.set_shader_parameter("occupied", 1.0 if occupied else 0.0)
			_density(row)
		row.material.set_shader_parameter("fx_time", clock)
	_step_catches(delta)
	_step_valley(delta)
	_step_shear_streaks()
	if ball != Vector3.INF and _map.has_method("net_deck_height"):
		var contact: float = _map.net_deck_height() + Tuning.RADIUS
		if _last_ball != Vector3.INF and ball.y <= contact + 0.15 and ball.y >= contact - 0.2 \
				and (_last_ball.y > contact + 0.15 or _last_ball.y < contact - 0.2):
			catch_at(ball)
	_last_ball = ball
	_cloud_wait += delta
	if clouds != null and _cloud_wait >= CLOUD_STEP / Kit.dressing_share("hd_cloud_drift", low):
		_cloud_wait = 0.0
		for i in cloud_origins.size():
			var xf: Transform3D = cloud_origins[i]
			xf.origin += cloud_velocities[i] * clock
			xf.origin.x = wrapf(xf.origin.x, -CLOUD_WRAP, CLOUD_WRAP)
			xf.origin.z = wrapf(xf.origin.z, -CLOUD_WRAP, CLOUD_WRAP)
			cloud_placements[i] = xf
			clouds.multimesh.set_instance_transform(i, xf)


func _step_shear_streaks() -> void:
	if not is_instance_valid(shear_streaks) or shear_streaks.multimesh == null:
		return
	var mm := shear_streaks.multimesh
	var calm := reduced_motion or FlashGuard.on
	for i in _shear_seeds.size():
		var row: Dictionary = _shear_seeds[i]
		var origin: Vector3 = row["origin"]
		if calm:
			var rest_xf := Transform3D(Basis.IDENTITY, origin)
			shear_transforms[i] = rest_xf
			mm.set_instance_transform(i, rest_xf)
			continue
		var phase: float = float(row["phase"])
		var speed: float = float(row["speed"])
		var x := wrapf(origin.x + clock * speed, -180.0, 180.0)
		var y := origin.y + sin(clock * 1.6 + phase) * 0.65
		var stretch := 1.0 + 0.25 * sin(clock * 2.4 + phase)
		var next_xf := Transform3D(Basis.IDENTITY.scaled(Vector3(stretch, 1.0, 1.0)), Vector3(x, y, origin.z))
		shear_transforms[i] = next_xf
		mm.set_instance_transform(i, next_xf)


func catch_at(ball: Vector3) -> void:
	if not _map.has_method("net_deck_height"):
		return
	var deck: float = _map.net_deck_height()
	if absf(ball.y - (deck + Tuning.RADIUS)) > 0.3 or absf(float(_map.sample(ball.x, ball.z)[0]) - deck) > 0.05:
		return
	var point := Vector2(ball.x, ball.z)
	var corner := Vector2i(floori(ball.x / CHUNK), floori(ball.z / CHUNK))
	for x in range(corner.x - 1, corner.x + 2):
		for z in range(corner.y - 1, corner.y + 2):
			var key := Vector2i(x, z)
			if not chunks.has(key):
				continue
			var nearest := Vector2(clampf(point.x, x * CHUNK, (x + 1) * CHUNK), clampf(point.y, z * CHUNK, (z + 1) * CHUNK))
			if nearest.distance_squared_to(point) > CATCH_RADIUS * CATCH_RADIUS:
				continue
			var material: ShaderMaterial = chunks[key]
			active_catches = active_catches.filter(func(row): return row.material != material)
			var row := {"material": material, "at": point, "age": 0.0, "front": 0.0, "capture_front": -1.0, "captured": false}
			active_catches.append(row)
			material.set_shader_parameter("catch_point", Vector4(point.x, point.y, CATCH_DEPTH, CATCH_RADIUS))
			_glow(row)
	if not _net_dust.is_empty() and Kit.dressing_share("hd_net_dust", low, reduced_motion) > 0.0:
		var puff := _net_dust[_net_dust_next]
		_net_dust_next = (_net_dust_next + 1) % _net_dust.size()
		FxLibrary.fire(puff, "net_dust", "net_caught", int(FxLibrary.effects("net_caught")["net_dust"]), Vector3(ball.x, deck + 0.1, ball.z))


func on_landed(_impact: float, player: Node3D) -> void:
	if frozen or not is_visible_in_tree() or not is_instance_valid(player):
		return
	var body: RigidBody3D = player.active_body()
	var physics := PhysicsServer3D.body_get_direct_state(body.get_rid())
	if physics != null:
		catch_at(physics.transform.origin)


func _sink(age: float) -> float:
	if age < CAPTURE_AT:
		return lerpf(CATCH_DEPTH, CAPTURE_DEPTH, smoothstep(0.0, 1.0, age / CAPTURE_AT))
	var phase := clampf((age - CAPTURE_AT) / (CATCH_SECONDS - CAPTURE_AT), 0.0, 1.0)
	return CAPTURE_DEPTH * pow(1.0 - phase, 2.0) * (0.75 + 0.25 * cos(phase * TAU * 1.5))


func _glow(row: Dictionary) -> void:
	var at: Vector2 = row.at
	var material: ShaderMaterial = row.material
	if Kit.dressing_share("hd_net_ring", low, reduced_motion) == 0.0:
		var level := clampf(1.0 - row.age / PULSE_SECONDS, 0.0, 1.0)
		material.set_shader_parameter("pulse", Vector4(at.x, at.y, CATCH_RADIUS, FlashGuard.spike(0.0, level)))
		return
	var first := clampf(row.age / RIPPLE_SECONDS, 0.0, 1.0)
	row.front = CATCH_RADIUS * first
	material.set_shader_parameter("ring_a", Vector4(at.x, at.y, row.front, FlashGuard.spike(0.0, 1.0 - first if first < 1.0 else 0.0)))
	if row.captured:
		var second := clampf((row.age - CAPTURE_AT) / CAPTURE_RIPPLE_SECONDS, 0.0, 1.0)
		row.capture_front = CATCH_RADIUS * CAPTURE_RIPPLE_SCALE * second
		material.set_shader_parameter("ring_b", Vector4(at.x, at.y, row.capture_front, FlashGuard.spike(0.0, 1.0 - second if second < 1.0 else 0.0)))


func _glow_end(row: Dictionary) -> void:
	var material: ShaderMaterial = row.material
	material.set_shader_parameter("ring_a", Vector4.ZERO)
	material.set_shader_parameter("ring_b", Vector4.ZERO)
	material.set_shader_parameter("pulse", Vector4.ZERO)


func _step_catches(delta: float) -> void:
	if active_catches.is_empty():
		return
	for row in active_catches:
		row.age += delta
		if row.age >= CAPTURE_AT:
			row.captured = true
		row.material.set_shader_parameter("catch_point", Vector4(row.at.x, row.at.y, _sink(row.age), CATCH_RADIUS))
		_glow(row)
	var live: Array[Dictionary] = []
	for row in active_catches:
		if row.age < maxf(RIPPLE_SECONDS, CAPTURE_AT + CAPTURE_RIPPLE_SECONDS):
			live.append(row)
		else:
			_glow_end(row)
	active_catches = live


func _valley(presence: Node) -> void:
	if presence.get("rings") == null:
		return
	rings = presence.rings
	buckets = presence.buckets
	rods = presence.rods
	gypsum = presence.gypsum
	if gypsum != null:
		gypsum_rest = gypsum.get_meta("placements")
	_bolt_material = preload("res://src/presentation/world23_chunk_craft.gd").build_lightning_bolt_material()


static func along(path: Array[Vector3], t: float) -> Vector3:
	var total := 0.0
	for i in path.size() - 1:
		total += path[i].distance_to(path[i + 1])
	var want := clampf(t, 0.0, 1.0) * total
	for i in path.size() - 1:
		var leg := path[i].distance_to(path[i + 1])
		if want <= leg:
			return path[i].lerp(path[i + 1], want / maxf(leg, 0.001))
		want -= leg
	return path[-1]


func _step_valley(delta: float) -> void:
	if not reduced_motion:
		for ring in rings:
			var rest: Transform3D = ring["rest"]
			var turned := Transform3D(rest.basis.rotated(Vector3.UP, clock * RING_SPIN * float(ring["spin"])),
				rest.origin + Vector3.UP * sin(clock * 0.7 + float(ring["index"])) * 0.6)
			(ring["view"] as MultiMeshInstance3D).multimesh.set_instance_transform(int(ring["index"]), turned)
	for line in buckets:
		var path: Array[Vector3] = line["path"]
		var span := 0.0
		for i in path.size() - 1:
			span += path[i].distance_to(path[i + 1])
		for k in int(line["count"]):
			var t := fposmod(float(line["phase"]) + (k + 0.5) / float(line["count"]) + (0.0 if reduced_motion else clock * BUCKET_SPEED / maxf(span, 1.0)), 1.0)
			(line["view"] as MultiMeshInstance3D).multimesh.set_instance_transform(k, Transform3D(Basis.IDENTITY, along(path, t)))
	if gypsum != null and not reduced_motion:
		var rise := float(gypsum.get_meta("rise", 0.0))
		for i in gypsum_rest.size():
			var xf := gypsum_rest[i]
			xf.origin.y += rise * 0.5 * (1.0 + sin(TAU * clock / GYPSUM_PERIOD + i * 0.4))
			gypsum.multimesh.set_instance_transform(i, xf)
	_step_strikes(delta)
	_step_bolts(delta)
	_step_cards(delta)


func _step_strikes(delta: float) -> void:
	if rods.is_empty() or reduced_motion:
		return
	var offset := float(beat_offset.call()) if beat_offset.is_valid() else INF
	if is_inf(offset):
		_strike_wait += delta
		if _strike_wait >= STRIKE_FALLBACK_S:
			_strike_wait = 0.0
			_strike_ambient()
		_last_offset = INF
		return
	if not is_inf(_last_offset) and _last_offset < 0.0 and offset >= 0.0:
		_beats += 1
		if _beats % STRIKE_BEATS == 0:
			_strike_ambient()
	_last_offset = offset


func _strike_ambient() -> void:
	strike_rod(_strike_next % rods.size())
	_strike_next = (_strike_next * 7 + 3) % maxi(1, rods.size() * 5)


func on_world_fact(kind: String, at: Vector3) -> void:
	if kind != "lightning_landed" and kind != "lightning_mark_landed" or rods.is_empty() or not is_inside_tree():
		return
	var local := to_local(at)
	var best := -1
	var best_d := STRIKE_REACH
	for i in rods.size():
		var d := Vector2(local.x - (rods[i]["tip"] as Vector3).x, local.z - (rods[i]["tip"] as Vector3).z).length()
		if d < best_d:
			best_d = d
			best = i
	if best >= 0:
		strike_rod(best)


func strike_rod(i: int) -> void:
	if i < 0 or i >= rods.size() or _bolt_material == null:
		return
	var tip: Vector3 = rods[i]["tip"]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(i, int(clock * 10.0)))
	var points: Array[Vector3] = []
	for k in BOLT_SEGMENTS + 1:
		var t := float(k) / BOLT_SEGMENTS
		var wander := Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)) * 9.0 * sin(PI * t)
		points.append(tip + Vector3.UP * BOLT_HEIGHT * (1.0 - t) + wander)
	var vertices := PackedVector3Array()
	for k in BOLT_SEGMENTS:
		var a := points[k]
		var b := points[k + 1]
		var width := BOLT_WIDTH * (1.0 - 0.6 * float(k) / BOLT_SEGMENTS)
		for side in [Vector3.RIGHT, Vector3.BACK]:
			var off: Vector3 = side * width * 0.5
			for p in [a - off, b - off, b + off, a - off, b + off, a + off]:
				vertices.append(p)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var view := MeshInstance3D.new()
	view.name = "Bolt_%d" % i
	view.mesh = mesh
	var material := _bolt_material.duplicate() as ShaderMaterial
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	bolts.append({"view": view, "material": material, "age": 0.0})


func _step_bolts(delta: float) -> void:
	if bolts.is_empty():
		return
	var live: Array[Dictionary] = []
	for bolt in bolts:
		bolt["age"] = float(bolt["age"]) + delta
		var view: MeshInstance3D = bolt["view"]
		if float(bolt["age"]) >= BOLT_SECONDS or not is_instance_valid(view):
			if is_instance_valid(view):
				view.queue_free()
			continue
		var level := FlashGuard.spike(0.0, 1.0 - float(bolt["age"]) / BOLT_SECONDS)
		var mat = bolt["material"]
		if mat is ShaderMaterial:
			(mat as ShaderMaterial).set_shader_parameter("fade_alpha", level)
		elif mat is StandardMaterial3D:
			(mat as StandardMaterial3D).albedo_color.a = level
		live.append(bolt)
	bolts = live


func on_stage_entered(kind: String, retry: bool) -> void:
	_dismiss_cards()
	if retry or kind.is_empty():
		return
	var card: Dictionary = LoreRows.world_three_cold_open(kind)
	if not card.is_empty():
		_show_card(String(card["title"]), "%s: %s" % [String(card["speaker"]), String(card["line"])], float(card["duration_s"]))
	var fade: Dictionary = StageBeats.LAUNCH_CROSSFADE
	if kind == String(fade["to_landmark"]):
		_start_tint(fade["from_tint"], fade["to_tint"], float(fade["seconds"]))


func _ensure_layer() -> void:
	if is_instance_valid(_card_layer):
		return
	_card_layer = CanvasLayer.new()
	_card_layer.name = "HighdraftStoryCard"
	_card_layer.layer = CARD_LAYER
	add_child(_card_layer)


func _show_card(title: String, line: String, seconds: float) -> void:
	_ensure_layer()
	var panel := PanelContainer.new()
	panel.name = "ColdOpen"
	panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	panel.offset_left = 28.0
	panel.offset_right = 520.0
	panel.offset_top = -268.0
	panel.offset_bottom = -172.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.14, 0.16, 0.16, 0.86)
	style.border_color = Kit.dressing_colour("hd_thermal_edge")
	style.border_width_left = 5
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	panel.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	_card_title = Label.new()
	_card_title.text = title
	_card_title.add_theme_font_size_override("font_size", 18)
	_card_title.add_theme_color_override("font_color", Color(0.90, 0.63, 0.27))
	box.add_child(_card_title)
	_card_line = Label.new()
	_card_line.text = line
	_card_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_line.add_theme_font_size_override("font_size", 15)
	_card_line.add_theme_color_override("font_color", Color(0.82, 0.77, 0.65))
	box.add_child(_card_line)
	_card_layer.add_child(panel)
	_card_left = seconds


func _start_tint(from: Color, to: Color, seconds: float) -> void:
	_ensure_layer()
	_tint = ColorRect.new()
	_tint.name = "GoldenDuskTint"
	_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tint.color = from
	_card_layer.add_child(_tint)
	_card_layer.move_child(_tint, 0)
	_tint_from = from
	_tint_to = to
	_tint_seconds = maxf(0.1, seconds)
	_tint_left = _tint_seconds


func _step_cards(delta: float) -> void:
	if _card_left > 0.0:
		_card_left -= delta
		var panel := _card_layer.get_node_or_null("ColdOpen") as Control if is_instance_valid(_card_layer) else null
		if panel != null:
			panel.modulate.a = clampf(_card_left / 0.4, 0.0, 1.0)
			if _card_left <= 0.0:
				panel.queue_free()
	if _tint_left > 0.0 and is_instance_valid(_tint):
		_tint_left -= delta
		var t := 1.0 - clampf(_tint_left / _tint_seconds, 0.0, 1.0)
		_tint.color = _tint_from.lerp(_tint_to, smoothstep(0.0, 1.0, t))
		if _tint_left <= 0.0:
			_tint.queue_free()
			_tint = null


func _dismiss_cards() -> void:
	_card_left = 0.0
	_tint_left = 0.0
	_tint = null
	if is_instance_valid(_card_layer):
		_card_layer.free()
	_card_layer = null


func _input(event: InputEvent) -> void:
	if _card_left <= 0.0 and _tint_left <= 0.0:
		return
	var accept := InputMap.has_action("ui_accept") and event.is_action_pressed("ui_accept")
	var cancel := InputMap.has_action("ui_cancel") and event.is_action_pressed("ui_cancel")
	var jump := InputMap.has_action("cl_jump") and event.is_action_pressed("cl_jump")
	if accept or cancel or jump:
		_dismiss_cards()


func _exit_tree() -> void:
	if _events != null and is_instance_valid(_events):
		if _events.has_signal("boss_arena_entered") and _events.boss_arena_entered.is_connected(_dismiss_cards):
			_events.boss_arena_entered.disconnect(_dismiss_cards)
		if _events.has_signal("stage_content_cleared") and _events.stage_content_cleared.is_connected(_on_content_cleared):
			_events.stage_content_cleared.disconnect(_on_content_cleared)
		if _events.has_signal("flow_changed") and _events.flow_changed.is_connected(_on_flow_changed):
			_events.flow_changed.disconnect(_on_flow_changed)
	_events = null
	_dismiss_cards()
