extends Node3D

const Director := preload("res://src/world/event_director.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const Schema := preload("res://src/world/park/park_schema.gd")
const Rows := preload("res://src/core/event_kinds.gd")
const ActivityView := preload("res://src/world/activity_view.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const _EROSION_ATLAS := preload("res://assets/textures/fx/nb3_fx_erosion_atlas.png")
const _WIND_RIBBON := preload("res://assets/textures/fx/nb3_fx_wind_ribbon.png")
const FOG_ALPHA := 0.14
const RIM_FEATHER_M := 2.4

class Map extends RefCounted:
	var park := {}

var director
var committed := {}
var active := false
var announced := false
var damage_per_s := 0.0
var _seed := 0
var _centre := Vector3.ZERO
var _size := Vector3.ZERO
var _safe_radius := 0.0
var _visual: MeshInstance3D
var _material: ShaderMaterial
static var _fog_shader: Shader
static var _mist_meshes: Dictionary[Vector3, ArrayMesh] = {}
var safe_ring: ActivityView.Ring
var _last_motion_on := -1
var facts: Array = []


static func reset_for_tests() -> void:
	_fog_shader = null
	_mist_meshes.clear()


static func warm_materials() -> Array[Material]:
	return [_build_fog_material(Vector3.ZERO, Vector3(10.0, 4.0, 10.0))]


func setup(at: Vector3, size: Vector3, safe_radius: float, damage: float, seed_value: int) -> void:
	_centre = at
	_size = size
	_safe_radius = safe_radius
	damage_per_s = damage
	_seed = seed_value
	_visual = MeshInstance3D.new()
	_visual.name = "PocketFogVolume"
	if not _mist_meshes.has(_size):
		_mist_meshes[_size] = _mist_volume_mesh(_size)
	_visual.mesh = _mist_meshes[_size]
	_material = _build_fog_material(_centre + Vector3.UP * _size.y * 0.5, _size * 0.5)
	_visual.material_override = _material
	_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_visual)
	var vpos := _centre + Vector3.UP * _size.y * 0.5
	if _visual.is_inside_tree():
		_visual.global_position = vpos
	else:
		_visual.position = vpos
	_visual.visible = false


func begin(round_number: int) -> void:
	stop()
	var safe := _centre + Vector3((round_number - 2) * _safe_radius, 0, 0)
	committed = {"site": {"at": [_centre.x, _centre.z], "size": [_size.z, _size.y, _size.x], "yaw_deg": 0.0},
		"safe_at": safe, "safe_radius": _safe_radius, "floor_y": _centre.y, "height": _size.y}
	var map := Map.new()
	map.park = {"map": "pocket", "park_rows": [committed.site.merged({"id": "fog", "y": _centre.y})],
		"event_rows": [event_row()], "weather_rows": [],
		"routes": [{"id": "main", "from": "drop_in", "to": "landmark", "via": []}]}
	director = Director.new(_seed + round_number, {}, map, 0.0, func(_x, _z): return _centre.y)
	director.register_family("natural", _event)
	_material.set_shader_parameter("safe_at", Vector2(safe.x, safe.z))
	_material.set_shader_parameter("safe_radius", committed.safe_radius)
	_sync_motion()
	safe_ring = ActivityView.make_ring(committed.safe_radius, Rows.color("event_ended"))
	add_child(safe_ring)
	if safe_ring.is_inside_tree():
		safe_ring.global_position = safe
	else:
		safe_ring.position = safe
	safe_ring.visible = false


func event_row() -> Dictionary:
	return {"id": "pocket_veil", "kind": "lightning", "family": "natural", "site": "fog",
		"trigger": {"on": "clock_tier", "value": 1}, "weight": 1.0,
		"telegraph": {"lead_s": Schema.LEAD_HAZARD_S, "form": "lightning_charge", "on_bar": false},
		"live_s": 0.0, "effect": {"fog": committed.duplicate(true)},
		"route_change": {"closes": [], "opens": []}, "hold_clear_m": 0.0,
		"cooldown_s": 0.0, "once": true,
		"music_cue": {"telegraph": "riser_natural", "land": "drop_natural"}}


func _event(action: String, row: Dictionary, _context: Dictionary) -> void:
	match action:
		"telegraph":
			committed = row.effect.fog
			announced = true
			safe_ring.visible = true
		"land":
			active = true
			var tint: Color = Rows.world_row("lightning_landed").color
			tint.a = FOG_ALPHA
			_material.set_shader_parameter("tint", tint)
			_sync_motion()
			_visual.visible = true
		"end":
			active = false
			_visual.visible = false


var _pfog_accum := 0.0


func _process(_delta: float) -> void:
	if not active and not announced:
		return
	var tree := get_tree() if is_inside_tree() else null
	var root := tree.root if tree != null else null
	if root != null and bool(root.get_meta("horde_active", false)):
		_pfog_accum += _delta
		if _pfog_accum < 0.064:
			return
		_pfog_accum = 0.0
	_sync_motion()


func advance(delta: float, ball: Vector3) -> Array:
	_sync_motion()
	if director == null:
		return []
	var result: Array = director.advance(delta, ball, Vector3.ZERO, {"clock_tier": 1})
	facts.append_array(result)
	return result


func damage_at(ball: Vector3) -> float:
	if not active or committed.is_empty():
		return 0.0
	if ball.y < float(committed.floor_y) or ball.y > float(committed.floor_y) + float(committed.height):
		return 0.0
	var flat := Vector2(ball.x, ball.z)
	if not ParkMap.footprint_contains(committed.site, flat):
		return 0.0
	var safe: Vector3 = committed.safe_at
	if flat.distance_to(Vector2(safe.x, safe.z)) <= float(committed.safe_radius):
		return 0.0
	return damage_per_s


func stop() -> void:
	if director != null:
		facts.append_array(director.end_all())
	director = null
	active = false
	announced = false
	if _visual != null:
		_visual.visible = false
	if is_instance_valid(safe_ring):
		safe_ring.queue_free()
	safe_ring = null


func _sync_motion() -> void:
	var want := 0 if MotionPrefs.reduced_motion else 1
	if want == _last_motion_on:
		return
	if _material != null:
		_last_motion_on = want
		_material.set_shader_parameter("motion", float(want))


static func _mist_volume_mesh(size: Vector3) -> ArrayMesh:
	# Tight low-hugging cel fog bank layers emitted top-down so the ground layer (-0.94) + safe-zone ring draws LAST on top!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := size * 0.5
	var layer_fracs := [-0.54, -0.70, -0.84, -0.94]
	var grid := 10
	for frac in layer_fracs:
		var y: float = half.y * float(frac)
		for iz in grid:
			var v0 := float(iz) / float(grid)
			var v1 := float(iz + 1) / float(grid)
			var z0 := lerpf(-half.z, half.z, v0)
			var z1 := lerpf(-half.z, half.z, v1)
			for ix in grid:
				var u0 := float(ix) / float(grid)
				var u1 := float(ix + 1) / float(grid)
				var x0 := lerpf(-half.x, half.x, u0)
				var x1 := lerpf(-half.x, half.x, u1)
				_add_plane_quad(st, Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1),
					Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1))
	st.generate_normals()
	return st.commit()


static func _add_plane_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	st.set_uv(ua)
	st.add_vertex(a)
	st.set_uv(ub)
	st.add_vertex(b)
	st.set_uv(uc)
	st.add_vertex(c)
	st.set_uv(ua)
	st.add_vertex(a)
	st.set_uv(uc)
	st.add_vertex(c)
	st.set_uv(ud)
	st.add_vertex(d)


static func _build_fog_material(volume_center: Vector3, volume_half: Vector3) -> ShaderMaterial:
	if _fog_shader == null:
		_fog_shader = Shader.new()
		_fog_shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
uniform sampler2D fog_mask : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D curl_mask : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec2 safe_at;
uniform float safe_radius = 6.0;
uniform float rim_feather = 2.4;
uniform vec3 volume_center = vec3(0.0);
uniform vec3 volume_half = vec3(10.0, 4.0, 10.0);
uniform float motion = 1.0;
uniform vec4 tint : source_color = vec4(0.6, 0.8, 0.78, 0.14);
varying vec3 world_at;

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float dist = length(world_at.xz - safe_at);
	// Low-hugging billowing cel cloud bank framing cleanly OUTSIDE the 100% unobstructed ground safe-zone ring!
	float floor_y = volume_center.y - volume_half.y;
	float height_above = max(0.0, world_at.y - floor_y);
	float open_r = safe_radius + 0.65 + height_above * 0.35;
	float safe_mask = smoothstep(open_r, open_r + 0.55, dist);
	// Render ONE razor-crisp unobstructed solid luminous safe-zone border ring on the lowest layer (emitted LAST so always on top!).
	float ground_band = 1.0 - smoothstep(-0.92, -0.87, (world_at.y - volume_center.y) / max(volume_half.y, 0.01));
	float rim_d = abs(dist - safe_radius);
	float rim_fill = (1.0 - smoothstep(0.36, 0.46, rim_d)) * ground_band;
	float rim_core = (1.0 - smoothstep(0.14, 0.24, rim_d)) * ground_band;
	float rim_border = (1.0 - smoothstep(0.52, 0.62, rim_d)) * smoothstep(0.30, 0.38, rim_d) * ground_band;
	vec3 rel = abs(world_at - volume_center) / max(volume_half, vec3(0.01));
	float t = TIME * 0.14 * motion;
	vec2 uv_a = world_at.xz * 0.068 + vec2(t * 0.40, -t * 0.24) + vec2(world_at.y * 0.05);
	vec2 uv_b = world_at.xz * 0.110 + vec2(-t * 0.30, t * 0.36) - vec2(world_at.y * 0.04);
	float billow = texture(fog_mask, uv_a).r;
	float curl = texture(curl_mask, uv_b).g;
	// Organic scalloped cel cloud bank perimeter (ZERO straight box edges, ZERO vertical shark-fins!).
	float radial_outer = length(rel.xz) + (billow - 0.5) * 0.22;
	float outer_mask = 1.0 - smoothstep(0.86, 1.08, radial_outer);
	float mist_field = (0.26 + billow * 0.52 + curl * 0.32) * safe_mask * outer_mask;
	float aa = clamp(fwidth(mist_field), 0.015, 0.055);
	float fog_cut = 0.22;
	float on_ring = max(rim_fill, rim_border);
	if (mist_field < fog_cut && on_ring < 0.05) {
		discard;
	}
	float band = max(mist_field - fog_cut, 0.0);
	float cel_a = smoothstep(0.12 - aa, 0.18 + aa, band);
	float cel_b = smoothstep(0.32 - aa, 0.40 + aa, band);
	float fog_ink = 1.0 - smoothstep(0.06, max(0.13, aa * 1.9), band);
	vec3 deep_fog = vec3(0.075, 0.215, 0.235);
	vec3 mid_fog = vec3(0.220, 0.460, 0.440);
	vec3 hi_fog = vec3(0.680, 0.780, 0.690);
	vec3 col = mix(deep_fog, mid_fog, cel_a);
	col = mix(col, hi_fog, cel_b);
	col = mix(col, vec3(0.018, 0.042, 0.052), fog_ink * 0.96);
	float fog_a = mist_field >= fog_cut ? 0.92 * smoothstep(0.0, aa * 1.1, band) : 0.0;
	// Bold true-linear luminous aqua-mint (#93EBD0) -> bright ivory (#E2E7D4) safe-zone ring framed by dark petrol (#203B44)!
	vec3 safe_ring_col = mix(vec3(0.160, 0.880, 0.680), vec3(0.860, 0.940, 0.820), rim_core);
	safe_ring_col = mix(safe_ring_col, vec3(0.014, 0.036, 0.046), rim_border * 0.98);
	col = mix(col, safe_ring_col, clamp(on_ring * 1.2, 0.0, 1.0));
	float rim_a = clamp(on_ring * 0.98, 0.0, 0.98);
	float a_gate = clamp(tint.a / 0.14, 0.0, 1.0);
	ALBEDO = col;
	ALPHA = clamp(max(fog_a, rim_a) * a_gate, 0.0, 0.98);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _fog_shader
	mat.set_shader_parameter("fog_mask", _EROSION_ATLAS)
	mat.set_shader_parameter("curl_mask", _WIND_RIBBON)
	mat.set_shader_parameter("rim_feather", RIM_FEATHER_M)
	mat.set_shader_parameter("volume_center", volume_center)
	mat.set_shader_parameter("volume_half", volume_half)
	mat.set_shader_parameter("motion", 0.0 if MotionPrefs.reduced_motion else 1.0)
	return mat
