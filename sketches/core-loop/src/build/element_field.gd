extends Node3D

const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Elements := preload("res://src/build/elements.gd")
const BlowRing := preload("res://src/core/blow_ring.gd")
const Dynamo := preload("res://src/build/fusion_dynamo.gd")
const Palette := preload("res://src/core/palette.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const AbilityState := preload("res://src/core/ability_state.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const ICE_BLINK_HZ := 28.0 / TAU


signal resolved(result: Dictionary)
signal fused(result: Dictionary)
signal extended_fused(result: Dictionary)
signal field_struck(key: String)
signal shard_cone(cone: Dictionary)

const ICE := Color("c8f0ff")
const FROST := Color("e9f8ff")
const HEAT := Color("ff7a29")
const STEAM := Color("e8edf2")
const ELEMENT_COLOURS := {"arc": Palette.ARC, "frost": FROST, "kinetic": Palette.COPPER, "heat": HEAT}
const REACH := 4.5
const MAX_SLABS := 64
const MAX_ZONES := 6
const MAX_STEAM_CLOUDS := 6
const MAX_PUFFS := 40
const MAX_SHARDS := 64
const BALL_CLEARANCE := 0.06
const SHARDS_PER_SLAB := 8
const SHARD_SECONDS := 0.45
const PUFF_SECONDS := 0.4
const MAX_ZAPS := 12
const ZAP_SECONDS := 0.12
const ZAP_SPACING := 0.105
const MAX_FUSIONS := 24
const ZONE_MAX_TARGETS := 6
const FUSION_MAX_TARGETS := 8
const FUSION_HORDE_MAX_TARGETS := 3
const SHARD_CONE_LENGTH := 7.0
const SHARD_CONE_DEG := 28.0
const CROSS_HEIGHT := 2.5
const CONE_HEIGHT := 3.0
const STAND_GAP := 1.0
const EVOLUTION_STRIKE := "synergy"
const WAVE_FORMS := {"kinetic": 0.0, "arc": 1.0, "frost": 2.0, "heat": 3.0}
const WAVE_SHADER := """
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled;
uniform vec4 focus_ball = vec4(0.0);
instance uniform vec4 wave : source_color = vec4(1.0);
instance uniform vec4 partner : source_color = vec4(1.0);
instance uniform vec2 forms = vec2(0.0);
instance uniform float life = 1.0;
varying flat vec3 ball_view;
varying vec2 spoke;
varying float rim;

void vertex() {
    ball_view = (VIEW_MATRIX * vec4(focus_ball.xyz, 1.0)).xyz;
    spoke = normalize(VERTEX.xz);
    rim = clamp((length(VERTEX.xz) - 0.9) * 10.0, 0.0, 1.0);
    VERTEX.xz = spoke * mix(0.88, 1.0, rim);
    VERTEX.y *= 0.5;
}

void fragment() {
    vec3 across = ball_view - VIEW * dot(ball_view, VIEW);
    float radius_sq = focus_ball.w * focus_ball.w;
    float clearance = radius_sq > 0.0 ? smoothstep(3.40 * radius_sq, 7.60 * radius_sq, dot(across, across)) : 1.0;
    float phase = (atan(spoke.y, spoke.x) / TAU + 0.5) * 8.0;
    float alternate = mod(floor(phase), 2.0);
    float form = mix(forms.x, forms.y, alternate);
    vec4 tint = mix(wave, partner, alternate);
    float along = fract(phase);
    float tooth = 1.0 - abs(along * 2.0 - 1.0);
    float edge = 0.48 + 0.49 * along;
    float width = 0.26 * along;
    if (form > 2.5) {
        edge = 0.56 + 0.31 * sin(along * PI) + 0.11 * sin(along * TAU * 2.0);
        width = 0.20 * tooth;
    } else if (form > 1.5) {
        edge = 0.36 + 0.63 * tooth;
        width = 0.13 + 0.19 * tooth;
    } else if (form > 0.5) {
        edge = 0.33 + 0.61 * along + (along < 0.49 ? 0.22 : -0.12);
        width = 0.15;
    }
    float gap = smoothstep(0.03, 0.10, tooth);
    float inset = edge - rim;
    float face = smoothstep(-0.02, 0.014, inset) * (1.0 - smoothstep(width * 0.70, width * 0.70 + 0.018, inset));
    float bevel = 1.0 - smoothstep(0.016, 0.050, abs(inset));
    float keyline = (1.0 - smoothstep(0.008, 0.024, abs(inset + 0.020))) * step(0.05, tooth);
    float track = (1.0 - smoothstep(0.010, 0.026, abs(rim - 0.16))) * step(0.28, along);
    float glint = max(bevel, track);
    float bloom = 0.08 * max(0.0, 1.0 - abs(inset) * 6.0);
    vec3 rim_col = mix(tint.rgb * 1.48, vec3(1.75, 1.72, 1.60), glint * 0.84);
    ALBEDO = mix(rim_col, vec3(0.022, 0.032, 0.075), keyline * 0.82);
    ALPHA = max(max(max(face * 0.88, glint), keyline * 0.78), bloom) * gap * clearance * tint.a * life;
}
"""
const FORKS := [
	[Vector2.ZERO, Vector2(0.21, 0.23), Vector2(0.32, -0.21), Vector2(0.46, -0.08), Vector2(0.58, 0.38), Vector2(0.65, 0.04), Vector2(0.83, -0.18), Vector2.RIGHT],
	[Vector2(0.21, 0.23), Vector2(0.35, 0.38), Vector2(0.38, 0.31), Vector2(0.47, 0.64)],
	[Vector2(0.65, 0.04), Vector2(0.67, -0.24), Vector2(0.73, -0.19), Vector2(0.81, -0.53)],
]
const BOLT_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform, depth_draw_never, shadows_disabled;
uniform vec4 focus_ball = vec4(0.0);
instance uniform float bend = 1.0;
instance uniform float life = 1.0;
varying flat vec3 ball_view;

void vertex() {
    ball_view = (VIEW_MATRIX * vec4(focus_ball.xyz, 1.0)).xyz;
    vec2 side = vec2(MODELVIEW_MATRIX[2].y, -MODELVIEW_MATRIX[2].x);
    side = length(side) > 0.001 ? normalize(side) : vec2(1.0, 0.0);
    VERTEX = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
    VERTEX.xy += side * (bend * UV2.x + UV.y * UV2.y);
}

void fragment() {
    float edge = abs(UV.y);
    float core = 1.0 - smoothstep(0.08, 0.28, edge);
    float corona = 1.0 - smoothstep(0.24, 0.62, edge);
    float keyline = smoothstep(0.62, 0.80, edge) * (1.0 - smoothstep(0.84, 0.98, edge));
    vec3 arc_hue = mix(vec3(0.06, 0.78, 1.25), vec3(0.18, 1.35, 1.55), corona);
    arc_hue = mix(arc_hue, vec3(2.1, 2.35, 2.45), core);
    ALBEDO = mix(arc_hue, vec3(0.02, 0.04, 0.10), keyline * 0.72);
    vec3 across = ball_view - VIEW * dot(ball_view, VIEW);
    float radius_sq = focus_ball.w * focus_ball.w;
    float clearance = radius_sq > 0.0 ? smoothstep(1.95 * radius_sq, 4.10 * radius_sq, dot(across, across)) : 1.0;
    ALPHA = life * clearance * (1.0 - smoothstep(0.72, 0.98, edge));
}
"""

var ctx
var shatter_scale := 1.0
var _spawner_cached: Node = null
var _sh_cached = null
var _terrain_cached: Node = null
var _horde_cache_frame := -1
var _horde_cache_val := false

var _providers := {}
var _dynamic_providers := {}
var _status_sources := {}
var _prov_dirty := true
var _dyn_dirty := true
var _prov_order: Array = []
var _dyn_order: Array = []
var _slabs: Array[Dictionary] = []
var _zones: Array[Dictionary] = []
var _steam_clouds: Array[Dictionary] = []
var _shards: Array[Dictionary] = []
var _puffs: Array[Dictionary] = []
var _zaps: Array[Dictionary] = []
var _shard_pool: Array[MeshInstance3D] = []
var _puff_pool: Array[MeshInstance3D] = []
var _zap_pool: Array[MeshInstance3D] = []
var _fx_lists := [_shards, _puffs, _zaps]
var _fx_pools := [_shard_pool, _puff_pool, _zap_pool]
var _preview_pool: Array[MeshInstance3D] = []
var _zone_pool: Array[MeshInstance3D] = []
var _slab_pool: Array[Dictionary] = []
var _shard_mesh: ArrayMesh
var _puff_mesh: ArrayMesh
var _shard_material: StandardMaterial3D
var _puff_material: ShaderMaterial
var _cone_meshes: Dictionary = {}
var _ring_mesh: TorusMesh
var _wave_material: ShaderMaterial
var _zap_tick := -1
var _zap_order := 0
var _bolt_mesh: ArrayMesh
var _bolt_material: ShaderMaterial
var _unshaded_cache: Dictionary = {}
var _flicker := 0.0
var _blink_accum := 0.0
var _clock := 0.0
var _statuses := {}
var _fusions: Array[Dictionary] = []
var _held := {}
var _status_prune_tick := 0
var _preview_mesh: ArrayMesh
var _dynamo: Dynamo
var _next_slab := 0
var _owner_seq := 0
var _slab_shapes := {}
var _mat_cache := {}
var _mat_cache_frame := -1
var _mat_cache_reach := 0.0
static var _rime_slab_meshes := {}
static var _arc_zone_meshes := {}
static var _steam_vent_meshes := {}
static var _rime_base_mat: StandardMaterial3D
static var _arc_zone_mat: StandardMaterial3D
static var _steam_vent_mat: StandardMaterial3D


static func reset_for_tests() -> void:
	_rime_slab_meshes.clear()
	_arc_zone_meshes.clear()
	_steam_vent_meshes.clear()
	_rime_base_mat = null
	_arc_zone_mat = null
	_steam_vent_mat = null


static func _reset() -> void:
	reset_for_tests()


func next_owner_key(prefix := "dyn") -> String:
	_owner_seq += 1
	return "%s_%d" % [prefix, _owner_seq]


static func warm_views_part(part: int) -> Array[Node3D]:
	var out: Array[Node3D] = []
	if part == 0:
		var slab_row: Dictionary = Elements.SURFACES.get("ice", {"radius": 3.5, "thickness": 0.45})
		if _rime_base_mat == null:
			_rime_base_mat = Palette.solid(ICE, 0.6)
			_rime_base_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_rime_base_mat.vertex_color_use_as_albedo = true
			_rime_base_mat.albedo_color = Color(ICE.r, ICE.g, ICE.b, 0.85)
			_rime_base_mat.roughness = 0.15
		var slab := MeshInstance3D.new()
		slab.mesh = build_rime_slab_mesh(float(slab_row.get("radius", 3.5)), float(slab_row.get("thickness", 0.45)))
		slab.material_override = _rime_base_mat
		slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(slab)
		if _arc_zone_mat == null:
			_arc_zone_mat = Palette.unshaded(Color(Palette.ARC.r, Palette.ARC.g, Palette.ARC.b, 0.55))
			_arc_zone_mat.vertex_color_use_as_albedo = true
		var arc := MeshInstance3D.new()
		arc.mesh = build_arc_zone_mesh(float(Elements.all_rows().get("arc:water", {}).get("radius", 5.0)))
		arc.material_override = _arc_zone_mat
		arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(arc)
	elif part == 1:
		var steam := MeshInstance3D.new()
		steam.mesh = build_steam_vent_mesh(float(Elements.all_rows().get("heat:water", {}).get("radius", 5.5)))
		steam.material_override = _steam_material()
		steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(steam)
	return out


static func warm_views() -> Array[Node3D]:
	var out: Array[Node3D] = []
	out.append_array(warm_views_part(0))
	out.append_array(warm_views_part(1))
	return out


static func extra_warm_views_part(part: int) -> Array[Node3D]:
	var out: Array[Node3D] = []
	match part:
		0:
			var cone := MeshInstance3D.new()
			var cst := SurfaceTool.new()
			cst.begin(Mesh.PRIMITIVE_TRIANGLES)
			cst.add_vertex(Vector3.ZERO)
			cst.add_vertex(Vector3(1.0, 0.0, -2.0))
			cst.add_vertex(Vector3(-1.0, 0.0, -2.0))
			cone.mesh = cst.commit()
			var cone_mat := Palette.unshaded(Color(ICE.r, ICE.g, ICE.b, 0.55))
			cone_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			cone.material_override = cone_mat
			cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			out.append(cone)
			var prev := MeshInstance3D.new()
			var pst := SurfaceTool.new()
			pst.begin(Mesh.PRIMITIVE_TRIANGLES)
			pst.add_vertex(Vector3.ZERO)
			pst.add_vertex(Vector3(0.5, 0.0, 0.0))
			pst.add_vertex(Vector3(0.0, 0.0, 0.5))
			prev.mesh = pst.commit()
			var prev_mat := Palette.unshaded(Color(Palette.ARC.r, Palette.ARC.g, Palette.ARC.b, 0.55))
			prev_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			prev.material_override = prev_mat
			prev.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			out.append(prev)
			var shard := MeshInstance3D.new()
			shard.mesh = build_rime_crystal_mesh()
			var shard_mat := Palette.solid(ICE, 2.2)
			shard_mat.vertex_color_use_as_albedo = true
			shard.material_override = shard_mat
			shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			out.append(shard)
			var puff_mi := MeshInstance3D.new()
			puff_mi.mesh = build_frost_cluster_mesh()
			var puff_mat := Palette.unshaded(Color(FROST.r, FROST.g, FROST.b, 0.7))
			puff_mat.vertex_color_use_as_albedo = true
			puff_mi.material_override = puff_mat
			puff_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			out.append(puff_mi)
			var ring_t := TorusMesh.new()
			ring_t.inner_radius = 0.9
			ring_t.outer_radius = 1.0
			ring_t.rings = 24
			ring_t.ring_segments = 8
			var ring_opaque := MeshInstance3D.new()
			ring_opaque.mesh = ring_t
			var ring_op_mat := Palette.unshaded(Color.WHITE)
			ring_op_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			ring_opaque.material_override = ring_op_mat
			ring_opaque.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			out.append(ring_opaque)
		1:
			var zap := MeshInstance3D.new()
			zap.mesh = _make_bolt_mesh()
			zap.material_override = _fx_material(BOLT_SHADER)
			zap.rotation.y = PI * 0.5
			zap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			out.append(zap)
		2:
			var ring_mi := MeshInstance3D.new()
			var ring_t := TorusMesh.new()
			ring_t.inner_radius = 0.9
			ring_t.outer_radius = 1.0
			ring_t.rings = 24
			ring_t.ring_segments = 8
			ring_mi.mesh = ring_t
			ring_mi.material_override = _fx_material(WAVE_SHADER)
			ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			out.append(ring_mi)
		3:
			var conductor := MeshInstance3D.new()
			conductor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			Dynamo.new().light(conductor, Vector2(1.0, 3.0), Palette.ARC, HEAT)
			out.append(conductor)
	return out


static func extra_warm_views() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for part in 4:
		out.append_array(extra_warm_views_part(part))
	return out


static func _st_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	st.set_color(col)
	st.add_vertex(a)
	st.set_color(col)
	st.add_vertex(b)
	st.set_color(col)
	st.add_vertex(c)


static func _st_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	_st_tri(st, a, b, c, col)
	_st_tri(st, a, c, d, col)


static func build_rime_crystal_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tip_col := Color("e6fbff")
	var mid_col := Palette.ARC
	var base_col := Palette.COBALT.lerp(Palette.ARC, 0.35)
	var sides := 6
	var r := 0.145
	var front := Vector3(0.0, 0.0, -0.62)
	var back := Vector3(0.0, 0.0, 0.38)
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var scale0 := 1.0 if i % 2 == 0 else 0.72
		var scale1 := 1.0 if (i + 1) % 2 == 0 else 0.72
		var p0 := Vector3(cos(a0) * r * scale0, sin(a0) * r * scale0, -0.05)
		var p1 := Vector3(cos(a1) * r * scale1, sin(a1) * r * scale1, -0.05)
		_st_tri(st, front, p1, p0, tip_col if i % 2 == 0 else mid_col)
		_st_tri(st, back, p0, p1, base_col)
	st.generate_normals()
	return st.commit()


static func build_frost_cluster_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lobes := [
		[Vector3(0.0, 0.0, 0.0), 0.38, FROST],
		[Vector3(0.24, 0.14, 0.10), 0.24, ICE],
		[Vector3(-0.22, 0.10, -0.14), 0.22, ICE],
	]
	for lobe in lobes:
		var c: Vector3 = lobe[0]
		var r: float = float(lobe[1])
		var col: Color = lobe[2]
		var top := c + Vector3(0.0, r * 1.15, 0.0)
		var bot := c - Vector3(0.0, r * 0.85, 0.0)
		for i in 6:
			var a0 := TAU * float(i) / 6.0
			var a1 := TAU * float(i + 1) / 6.0
			var p0 := c + Vector3(cos(a0) * r, 0.0, sin(a0) * r)
			var p1 := c + Vector3(cos(a1) * r, 0.0, sin(a1) * r)
			_st_tri(st, top, p1, p0, col)
			_st_tri(st, bot, p0, p1, col.lerp(ICE, 0.45))
	st.generate_normals()
	return st.commit()


static func build_rime_slab_mesh(radius: float, thickness: float) -> ArrayMesh:
	var key := "%.3f:%.3f" % [radius, thickness]
	if _rime_slab_meshes.has(key):
		return _rime_slab_meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 6
	var half_h := thickness * 0.5
	var top_r := radius * 0.88
	var top_col := FROST
	var bevel_col := ICE
	var side_col := ICE.lerp(Palette.SLATE, 0.25)
	for i in sides:
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var t0 := d0 * top_r + Vector3(0.0, half_h, 0.0)
		var t1 := d1 * top_r + Vector3(0.0, half_h, 0.0)
		var m0 := d0 * radius + Vector3(0.0, half_h * 0.45, 0.0)
		var m1 := d1 * radius + Vector3(0.0, half_h * 0.45, 0.0)
		var b0 := d0 * radius + Vector3(0.0, -half_h, 0.0)
		var b1 := d1 * radius + Vector3(0.0, -half_h, 0.0)
		_st_tri(st, Vector3(0.0, half_h + 0.04, 0.0), t1, t0, top_col)
		_st_quad(st, t0, t1, m1, m0, bevel_col)
		_st_quad(st, m0, m1, b1, b0, side_col)
		_st_tri(st, Vector3(0.0, -half_h, 0.0), b0, b1, side_col)
		if i % 2 == 0:
			var spire_base := d0 * (top_r * 0.86) + Vector3(0.0, half_h, 0.0)
			var spire_tip := d0 * (top_r * 0.96) + Vector3(0.0, half_h + 0.28, 0.0)
			var perp := Vector3(-d0.z, 0.0, d0.x) * minf(0.22, radius * 0.12)
			_st_tri(st, spire_base - perp, spire_base + perp, spire_tip, top_col)
			_st_tri(st, spire_base + perp, spire_base - perp, spire_tip, bevel_col)
	st.generate_normals()
	var built := st.commit()
	_rime_slab_meshes[key] = built
	return built


static func build_arc_zone_mesh(radius: float) -> ArrayMesh:
	var key := "%.3f" % radius
	if _arc_zone_meshes.has(key):
		return _arc_zone_meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 18
	var inner_r := radius * 0.78
	var mid_r := radius * 0.42
	var outer_col := Color(Palette.ARC, 0.58)
	var inner_col := Color(Palette.ARC, 0.25)
	var conductor := Color("ecfffa")
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var rim := Vector3.UP * 0.06
		_st_quad(st, d0 * inner_r, d1 * inner_r, d1 * radius + rim, d0 * radius + rim, outer_col)
		_st_quad(st, d0 * (radius - 0.20) + rim, d1 * (radius - 0.20) + rim, d1 * radius + rim, d0 * radius + rim, conductor)
		_st_tri(st, Vector3(0.0, 0.02, 0.0), d1 * mid_r, d0 * mid_r, inner_col)
		if i % 3 == 0:
			var perp := Vector3(-d0.z, 0.0, d0.x) * radius * 0.057
			var elbow := d0 * radius * 0.60 + rim
			_st_tri(st, d0 * mid_r - perp + rim, elbow + perp, elbow - perp * 0.40, conductor)
			_st_tri(st, elbow - perp, d0 * inner_r + perp + rim, elbow + perp * 0.40, conductor)
	st.generate_normals()
	var built := st.commit()
	_arc_zone_meshes[key] = built
	return built


static func _steam_material() -> StandardMaterial3D:
	if _steam_vent_mat == null:
		_steam_vent_mat = Palette.unshaded(Color(STEAM, 0.55))
		_steam_vent_mat.vertex_color_use_as_albedo = true
		# Fade the near side of the vent before it crosses the pilot in the chase view.
		_steam_vent_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		_steam_vent_mat.distance_fade_min_distance = 4.5
		_steam_vent_mat.distance_fade_max_distance = 7.5
	return _steam_vent_mat


static func build_steam_vent_mesh(radius: float) -> ArrayMesh:
	var key := "%.3f" % radius
	if _steam_vent_meshes.has(key):
		return _steam_vent_meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A narrow footprint stays on the ground. Winding steam leaves the centre open.
	var rim := Color(STEAM.lerp(HEAT, 0.33), 0.58)
	for i in 24:
		var a := TAU * i / 24.0
		var b := TAU * (i + 1) / 24.0
		var u := Vector3(cos(a), 0.0, sin(a)) * radius
		var v := Vector3(cos(b), 0.0, sin(b)) * radius
		_st_quad(st, u, v, v * 0.94, u * 0.94, rim)
	for wisp in 8:
		var phase := TAU * wisp / 8.0
		var height := 4.8 + 1.1 * sin(phase * 3.0)
		var left := Vector3.ZERO
		var right := Vector3.ZERO
		for i in 17:
			var t := i / 16.0
			var bend := sin(TAU * t) * 0.16 + 0.22 * t
			var a := phase + bend * (1.0 if wisp % 2 else -1.0)
			var out := Vector3(cos(a), 0.0, sin(a))
			var point := out * radius * (0.72 - 0.12 * sin(PI * t)) + Vector3.UP * height * t
			var wing := Vector3.UP.cross(out) * (0.1 * (1.0 - t) + 0.22 * sin(PI * t))
			if i > 0:
				var ink := Color(STEAM.lerp(HEAT, 0.4 * (1.0 - t)), 0.74 - 0.56 * t)
				_st_quad(st, left, right, point + wing, point - wing, ink)
			left = point - wing
			right = point + wing
	st.generate_normals()
	var built := st.commit()
	_steam_vent_meshes[key] = built
	return built


const PUFF_SHADER := """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_back, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.62, 0.93, 1.0, 0.55);
void fragment() {
    float fres = pow(max(dot(normalize(NORMAL), VIEW), 0.0), 1.65);
    vec3 core = mix(vec3(0.18, 0.72, 1.05), tint.rgb * 1.35, fres);
    ALBEDO = core * COLOR.rgb;
    ALPHA = fres * tint.a * 0.65;
}
"""


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	_shard_mesh = build_rime_crystal_mesh()
	_shard_material = Palette.solid(ICE, 0.58)
	_shard_material.vertex_color_use_as_albedo = true
	_shard_material.vertex_color_is_srgb = true
	_shard_material.metallic = 0.28
	_shard_material.roughness = 0.16
	_puff_mesh = build_frost_cluster_mesh()
	_puff_material = _fx_material(PUFF_SHADER)
	if ctx != null and ctx.events != null:
		ctx.events.enemy_struck.connect(_on_enemy_struck)


func register_material(material_id: String, provider: Callable) -> void:
	var list: Array = _providers.get(material_id, [])
	list.append(provider)
	_providers[material_id] = list
	_prov_dirty = true


func register_dynamic_material(material_id: String, owner_key: String, provider: Callable) -> void:
	if material_id == "" or owner_key == "" or not provider.is_valid():
		return
	var owners: Dictionary = _dynamic_providers.get(material_id, {})
	owners[owner_key] = provider
	_dynamic_providers[material_id] = owners
	_dyn_dirty = true


func unregister_material(material_id: String, owner_key: String) -> void:
	if not _dynamic_providers.has(material_id):
		return
	var owners: Dictionary = _dynamic_providers[material_id]
	owners.erase(owner_key)
	if owners.is_empty():
		_dynamic_providers.erase(material_id)
	_dyn_dirty = true


func clear_dynamic_materials() -> void:
	_dynamic_providers.clear()
	_dyn_dirty = true


func register_status_source(source_id: String, reader: Callable) -> void:
	if source_id != "" and reader.is_valid():
		_status_sources[source_id] = reader


func unregister_status_source(source_id: String) -> void:
	_status_sources.erase(source_id)


func clear_providers() -> void:
	_providers.clear()
	_dynamic_providers.clear()
	_status_sources.clear()
	_prov_dirty = true
	_dyn_dirty = true


func clear() -> void:
	_zap_tick = -1
	_zap_order = 0
	clear_dynamic_materials()
	for slab in _slabs:
		if is_instance_valid(slab["body"]):
			slab["body"].queue_free()
	_slabs.clear()
	for zone in _zones:
		if is_instance_valid(zone["node"]):
			zone["node"].queue_free()
	_zones.clear()
	for cloud in _steam_clouds:
		if is_instance_valid(cloud["node"]):
			cloud["node"].queue_free()
	_steam_clouds.clear()
	for list in [_shards, _puffs, _zaps]:
		for fx in list:
			if is_instance_valid(fx["node"]):
				fx["node"].queue_free()
		list.clear()
	for pool in [_shard_pool, _puff_pool, _zap_pool, _preview_pool, _zone_pool]:
		for node in pool:
			if is_instance_valid(node):
				node.queue_free()
		pool.clear()
	for entry in _slab_pool:
		if is_instance_valid(entry.get("body")):
			(entry["body"] as Node).queue_free()
	_slab_pool.clear()
	_statuses.clear()
	for fusion in _fusions:
		if is_instance_valid(fusion["preview"]):
			fusion["preview"].queue_free()
	_fusions.clear()
	_status_prune_tick = 0
	_mat_cache.clear()
	for id in _held.keys():
		_release(id)


func slab_count() -> int:
	return _slabs.size()


func zone_count() -> int:
	return _zones.size()


func steam_cloud_count() -> int:
	return _steam_clouds.size()


func steam_clouds() -> Array[Dictionary]:
	return _steam_clouds


func slabs() -> Array[Dictionary]:
	return _slabs


func _sync_provider_orders() -> void:
	if _dyn_dirty:
		_dyn_dirty = false
		_dyn_order.clear()
		var dyn_mats: Array = _dynamic_providers.keys()
		dyn_mats.sort()
		for material_id in dyn_mats:
			var owners: Dictionary = _dynamic_providers[material_id]
			var owner_keys: Array = owners.keys()
			owner_keys.sort()
			var list: Array = []
			for owner_key in owner_keys:
				list.append(owners[owner_key])
			_dyn_order.append({"mat": String(material_id), "callables": list})
	if _prov_dirty:
		_prov_dirty = false
		_prov_order.clear()
		var prov_mats: Array = _providers.keys()
		prov_mats.sort()
		for material_id in prov_mats:
			_prov_order.append({"mat": String(material_id), "callables": _providers[material_id]})


func _horde_active() -> bool:
	var frame := Engine.get_physics_frames()
	if frame == _horde_cache_frame:
		return _horde_cache_val
	_horde_cache_frame = frame
	var spawner := _spawner_ref()
	var sh = spawner.get("spatial_hash") if spawner != null else null
	_horde_cache_val = sh != null and sh.size() > 24
	return _horde_cache_val


func _spawner_ref() -> Node:
	if is_instance_valid(_spawner_cached):
		return _spawner_cached
	var spawner = ctx.get("spawner") if ctx != null else null
	if spawner is Node:
		_spawner_cached = spawner
		return _spawner_cached
	return spawner as Node


func _candidates_near(at: Vector3, radius: float, pad := 2.5) -> Array:
	if _sh_cached == null:
		var spawner := _spawner_ref()
		_sh_cached = spawner.get("spatial_hash") if spawner != null else null
	if _sh_cached != null and _sh_cached.size() > 0:
		return _sh_cached.query_radius(at, radius, pad)
	return get_tree().get_nodes_in_group("enemy") if is_inside_tree() else []


func material_at(point: Vector3, reach := REACH) -> Dictionary:
	var frame := Engine.get_physics_frames()
	if _dyn_dirty or _prov_dirty or frame != _mat_cache_frame or reach != _mat_cache_reach:
		_mat_cache.clear()
		_mat_cache_frame = frame
		_mat_cache_reach = reach
	var cache_key := Vector3i(roundi(point.x * 4.0), roundi(point.y * 4.0), roundi(point.z * 4.0))
	if _mat_cache.has(cache_key):
		return _mat_cache[cache_key]
	var out := _material_at_uncached(point, reach)
	_mat_cache[cache_key] = out
	return out


func _material_at_uncached(point: Vector3, reach: float) -> Dictionary:
	for slab in _slabs:
		var at: Vector3 = slab["at"]
		var r: float = float(slab["radius"])
		var dx := point.x - at.x
		var dz := point.z - at.z
		if dx * dx + dz * dz <= r * r \
				and point.y <= slab["top"] + reach and point.y >= slab["top"] - slab["thickness"] - 1.0:
			return {"material": "ice", "surface_y": slab["top"], "slab": slab}
	if _dyn_dirty or _prov_dirty:
		_sync_provider_orders()
	for entry in _dyn_order:
		var material_id: String = entry["mat"]
		for provider in entry["callables"]:
			if not (provider as Callable).is_valid():
				continue
			var hit: Dictionary = (provider as Callable).call(point)
			if hit.has("surface_y") and point.y <= float(hit["surface_y"]) + reach:
				return {"material": String(hit.get("material", material_id)), "surface_y": float(hit["surface_y"])}
	for entry in _prov_order:
		var material_id: String = entry["mat"]
		for provider in entry["callables"]:
			if not (provider as Callable).is_valid():
				continue
			var hit: Dictionary = (provider as Callable).call(point)
			if hit.has("surface_y") and point.y <= float(hit["surface_y"]) + reach:
				return {"material": String(hit.get("material", material_id)), "surface_y": float(hit["surface_y"])}
	var terrain = _terrain_cached if is_instance_valid(_terrain_cached) else (ctx.terrain if ctx != null else null)
	if terrain != null and _terrain_cached == null and terrain is Node and terrain.has_method("material_at"):
		_terrain_cached = terrain
	if terrain != null and (terrain == _terrain_cached or terrain.has_method("material_at")):
		var found: Dictionary = terrain.material_at(point)
		if found.has("material") and found.has("surface_y") and point.y <= float(found["surface_y"]) + reach:
			return {"material": String(found["material"]), "surface_y": float(found["surface_y"])}
	return {}


func apply(element_id: String, at: Vector3, source := "") -> Dictionary:
	if element_id in Elements.TOUCH_ELEMENTS_W50:
		_touch_near(element_id, at, Elements.TOUCH_RADIUS)
	return _resolve(element_id, at, source)


func _steam_cloud_at(point: Vector3, reach := REACH) -> int:
	var best := -1
	var best_d2 := INF
	for i in _steam_clouds.size():
		var cloud: Dictionary = _steam_clouds[i]
		var at: Vector3 = cloud["at"]
		var r: float = float(cloud["radius"])
		var dx := point.x - at.x
		var dz := point.z - at.z
		var d2 := dx * dx + dz * dz
		if d2 <= r * r and point.y >= at.y - 2.0 and point.y <= at.y + reach + 4.0 and d2 < best_d2:
			best = i
			best_d2 = d2
	return best


func _remove_steam_cloud(index: int) -> Dictionary:
	var cloud: Dictionary = _steam_clouds[index]
	_steam_clouds.remove_at(index)
	if is_instance_valid(cloud["node"]):
		cloud["node"].queue_free()
	return cloud


func _resolve(element_id: String, at: Vector3, source: String) -> Dictionary:
	var cloud_idx := _steam_cloud_at(at) if not _steam_clouds.is_empty() else -1
	if cloud_idx >= 0:
		var steam_row := Elements.resolve(element_id, "steam")
		if not steam_row.is_empty():
			var cloud_at: Vector3 = _steam_clouds[cloud_idx]["at"]
			var steam_result := {
				"element": element_id,
				"material": "steam",
				"behaviour": steam_row["behaviour"],
				"key": Elements.key(element_id, "steam"),
				"at": cloud_at,
				"source": source,
			}
			match steam_row["behaviour"]:
				"storm_pulse":
					_storm_pulse(cloud_idx, steam_row, steam_result)
				"flash_condense":
					_flash_condense(cloud_idx, steam_row, steam_result)
			resolved.emit(steam_result)
			return steam_result
	return _react(element_id, at, source, material_at(at))


func vent_steam(at: Vector3, source: String) -> Dictionary:
	return _react("heat", at, source, {"material": "water", "surface_y": at.y})


func _react(element_id: String, at: Vector3, source: String, hit: Dictionary) -> Dictionary:
	if hit.is_empty():
		return {}
	var row := Elements.resolve(element_id, hit["material"])
	if row.is_empty():
		return {}
	var result := {
		"element": element_id,
		"material": hit["material"],
		"behaviour": row["behaviour"],
		"key": Elements.key(element_id, hit["material"]),
		"at": Vector3(at.x, hit["surface_y"], at.z),
		"source": source,
	}
	match row["behaviour"]:
		"create_surface":
			_create_surface(Elements.SURFACES[row["surface"]], result)
		"electrify":
			_electrify(row, result)
		"shatter":
			_shatter(row, result)
		"steam_cloud":
			_steam_cloud(row, result)
		"flash_melt":
			_flash_melt(row, result)
		"slag_arc_chain":
			_slag_arc_chain(row, result)
		"quench_slag":
			_quench_slag(row, result)
		"slag_splash", "slag_flare":
			_slag_aoe(row, result, "heat")
		"fire_whirl":
			_wind_aoe(row, result, "heat", HEAT.lerp(STEAM, 0.35))
		"storm_gust":
			_wind_aoe(row, result, "arc", Palette.ARC)
		"chill_gale":
			_wind_aoe(row, result, "frost", FROST)
		"dust_burst":
			_wind_aoe(row, result, "kinetic", Palette.SAND)
	resolved.emit(result)
	return result


func _create_surface(surface: Dictionary, result: Dictionary) -> void:
	var at: Vector3 = result["at"]
	var radius: float = surface["radius"]
	var thickness: float = surface["thickness"]
	var top: float = at.y
	if ctx != null and ctx.player != null:
		var ball: Vector3 = ctx.player.ball_position()
		var bottom := ball.y - Tuning.RADIUS
		var dx := ball.x - at.x
		var dz := ball.z - at.z
		var rr := radius + Tuning.RADIUS
		if dx * dx + dz * dz < rr * rr and bottom < top + BALL_CLEARANCE and bottom > top - thickness - 2.0 * Tuning.RADIUS:
			top = bottom - BALL_CLEARANCE
	var slab_cap := 12 if _horde_active() else MAX_SLABS
	while _slabs.size() >= slab_cap:
		_remove_slab(0, false)
	if _rime_base_mat == null:
		_rime_base_mat = Palette.solid(ICE, 0.6)
		_rime_base_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_rime_base_mat.vertex_color_use_as_albedo = true
		_rime_base_mat.albedo_color = Color(ICE.r, ICE.g, ICE.b, 0.85)
		_rime_base_mat.roughness = 0.15
	var shape_key := "%.3f:%.3f" % [radius, thickness]
	var cylinder: CylinderShape3D = _slab_shapes.get(shape_key)
	if cylinder == null:
		cylinder = CylinderShape3D.new()
		cylinder.radius = radius
		cylinder.height = thickness
		_slab_shapes[shape_key] = cylinder
	var entry: Dictionary = {}
	while not _slab_pool.is_empty():
		var cand: Dictionary = _slab_pool.pop_back()
		if is_instance_valid(cand.get("body")):
			entry = cand
			break
	var body: StaticBody3D
	var shape: CollisionShape3D
	var mesh: MeshInstance3D
	if entry.is_empty():
		body = StaticBody3D.new()
		body.name = "Ice"
		body.collision_mask = 0
		shape = CollisionShape3D.new()
		body.add_child(shape)
		mesh = MeshInstance3D.new()
		mesh.name = "RimeSlabMesh"
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mesh)
		add_child(body)
		entry = {"body": body, "shape": shape, "mesh": mesh, "fade_mat": null}
	else:
		body = entry["body"] as StaticBody3D
		shape = entry["shape"] as CollisionShape3D
		mesh = entry["mesh"] as MeshInstance3D
	body.collision_layer = 0
	body.set_collision_layer_value(1, true)
	if not body.is_in_group("created_surface"):
		body.add_to_group("created_surface")
	shape.shape = cylinder
	mesh.mesh = build_rime_slab_mesh(radius, thickness)
	mesh.material_override = _rime_base_mat
	body.visible = true
	body.global_position = Vector3(at.x, top - thickness * 0.5, at.z)
	result["top"] = top
	result["body"] = body
	_next_slab += 1
	var slab := {
		"id": _next_slab, "body": body, "material": _rime_base_mat, "pool_entry": entry, "owns_mat": false,
		"at": Vector3(at.x, top, at.z), "top": top,
		"radius": radius, "thickness": thickness, "left": surface["seconds"], "fade": surface["fade"],
	}
	_slabs.append(slab)
	_mat_cache.clear()
	result["slab"] = slab


func _electrify(row: Dictionary, result: Dictionary) -> void:
	var at: Vector3 = result["at"]
	var merge_r := float(row["radius"]) * 0.5
	var merge_r2 := merge_r * merge_r
	for zone in _zones:
		if (zone["at"] as Vector3).distance_squared_to(at) < merge_r2:
			zone["left"] = row["seconds"]
			zone["node"].scale = Vector3.ONE
			result["zone"] = zone
			return
	var zone_cap := 3 if _horde_active() else MAX_ZONES
	while _zones.size() >= zone_cap:
		var old: Dictionary = _zones.pop_front()
		if is_instance_valid(old["node"]):
			var old_n := old["node"] as MeshInstance3D
			if old_n != null and _zone_pool.size() < 16:
				old_n.visible = false
				_zone_pool.append(old_n)
			else:
				old["node"].queue_free()
	var node: MeshInstance3D = null
	while not _zone_pool.is_empty():
		var cand: MeshInstance3D = _zone_pool.pop_back()
		if is_instance_valid(cand):
			node = cand
			break
	if node == null:
		node = MeshInstance3D.new()
		node.name = "ArcZoneMesh"
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if _arc_zone_mat == null:
			_arc_zone_mat = Palette.unshaded(Color(Palette.ARC.r, Palette.ARC.g, Palette.ARC.b, 0.55))
			_arc_zone_mat.vertex_color_use_as_albedo = true
		node.material_override = _arc_zone_mat
		add_child(node)
	node.mesh = build_arc_zone_mesh(float(row["radius"]))
	node.scale = Vector3.ONE
	node.visible = true
	node.global_position = at + Vector3.UP * 0.08
	var zone := {
		"at": at, "surface_y": at.y, "radius": row["radius"], "left": row["seconds"],
		"interval": row["interval"], "clock": 0.0, "damage": row["damage"], "node": node, "hits": 0,
	}
	_zones.append(zone)
	result["zone"] = zone


func _shatter(row: Dictionary, result: Dictionary) -> void:
	var at: Vector3 = result["at"]
	var radius: float = float(row["radius"])
	var r2 := radius * radius
	var shattered: Array[Vector3] = []
	var i := _slabs.size() - 1
	while i >= 0:
		var slab_at: Vector3 = _slabs[i]["at"]
		var dx := slab_at.x - at.x
		var dz := slab_at.z - at.z
		if dx * dx + dz * dz <= r2:
			shattered.append(slab_at)
			_remove_slab(i, true)
		i -= 1
	var struck := 0
	if ctx != null and ctx.spawner != null and not shattered.is_empty():
		var candidates := _candidates_near(at, radius * 2.5, 2.5)
		for enemy in candidates:
			if not is_instance_valid(enemy):
				continue
			var ep: Vector3 = (enemy as Node3D).global_position
			for spot in shattered:
				if ep.distance_squared_to(spot) <= r2:
					if not (enemy.has_method("is_dead") and enemy.is_dead()):
						ctx.spawner.strike(enemy, "arc", row["damage"] * shatter_scale)
						struck += 1
					break
	result["shattered"] = shattered.size()
	result["struck"] = struck


func _steam_cloud(row: Dictionary, result: Dictionary) -> void:
	var at: Vector3 = result["at"]
	var radius: float = float(row["radius"])
	var seconds: float = float(row["seconds"])
	var updraft: float = float(row["updraft"])
	var damage: float = float(row["damage"])
	while _steam_clouds.size() >= MAX_STEAM_CLOUDS:
		_remove_steam_cloud(0)
	var node := MeshInstance3D.new()
	node.name = "SteamCloud"
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.mesh = build_steam_vent_mesh(radius)
	if not MotionPrefs.reduced_motion:
		node.scale.y = 0.12
	node.material_override = _steam_material()
	add_child(node)
	node.global_position = at + Vector3.UP * 0.08
	flash_ring(at + Vector3.UP * 0.12, radius, HEAT.lerp(STEAM, 0.5), "heat")
	var struck := 0
	var r2 := radius * radius
	if is_inside_tree():
		for enemy in _candidates_near(at, radius, 4.0):
			var p: Vector3 = (enemy as Node3D).global_position
			var dx := p.x - at.x
			var dz := p.z - at.z
			if dx * dx + dz * dz <= r2 and absf(p.y - at.y) <= REACH + 1.5:
				if _evolution_strike(enemy, damage, "item_proc"):
					struck += 1
	var cloud := {
		"at": at, "radius": radius, "left": seconds, "updraft": updraft,
		"node": node, "lifts": 0,
	}
	_steam_clouds.append(cloud)
	result["cloud"] = cloud
	result["radius"] = radius
	result["updraft"] = updraft
	result["struck"] = struck
	result["source"] = "item_proc"


func _storm_pulse(cloud_idx: int, row: Dictionary, result: Dictionary) -> void:
	var cloud := _remove_steam_cloud(cloud_idx)
	var at: Vector3 = cloud["at"]
	var radius: float = float(cloud["radius"])
	var damage: float = float(row["damage"])
	flash_ring(at + Vector3.UP * 0.25, radius, Palette.ARC.lerp(STEAM, 0.35), "arc")
	var struck := 0
	var r2 := radius * radius
	if is_inside_tree():
		for enemy in _candidates_near(at, radius, 4.0):
			var node := enemy as Node3D
			if not is_instance_valid(node):
				continue
			var p: Vector3 = node.global_position
			var dx := p.x - at.x
			var dz := p.z - at.z
			if dx * dx + dz * dz <= r2 and absf(p.y - at.y) <= REACH + 4.0:
				if _evolution_strike(node, damage, "item_proc"):
					struck += 1
					zap_line(at + Vector3.UP * 0.6, p + Vector3.UP * 0.6)
					touch(node, "arc")
	result["radius"] = radius
	result["struck"] = struck
	result["discharged"] = true
	result["source"] = "item_proc"


func _flash_condense(cloud_idx: int, row: Dictionary, result: Dictionary) -> void:
	var cloud := _remove_steam_cloud(cloud_idx)
	var at: Vector3 = cloud["at"]
	var radius: float = float(cloud["radius"])
	var damage: float = float(row["damage"])
	_create_surface(Elements.SURFACES[row["surface"]], result)
	flash_ring(at + Vector3.UP * 0.15, radius, FROST.lerp(ICE, 0.5), "frost")
	puff(at + Vector3.UP * 0.3)
	var struck := 0
	var r2 := radius * radius
	if is_inside_tree():
		for enemy in _candidates_near(at, radius, 4.0):
			var node := enemy as Node3D
			if not is_instance_valid(node):
				continue
			var p: Vector3 = node.global_position
			var dx := p.x - at.x
			var dz := p.z - at.z
			if dx * dx + dz * dz <= r2 and absf(p.y - at.y) <= REACH + 4.0:
				if _evolution_strike(node, damage, "item_proc"):
					struck += 1
				touch(node, "frost")
	result["radius"] = radius
	result["struck"] = struck
	result["condensed"] = true
	result["source"] = "item_proc"


func _flash_melt(row: Dictionary, result: Dictionary) -> void:
	var at: Vector3 = result["at"]
	var radius: float = float(row["radius"])
	var damage: float = float(row["damage"]) * shatter_scale
	var r2 := radius * radius
	var melted: Array[Vector3] = []
	var i := _slabs.size() - 1
	while i >= 0:
		var slab_at: Vector3 = _slabs[i]["at"]
		var dx := slab_at.x - at.x
		var dz := slab_at.z - at.z
		if dx * dx + dz * dz <= r2:
			melted.append(slab_at)
			_remove_slab(i, true)
		i -= 1
	flash_ring(at + Vector3.UP * 0.12, radius, HEAT, "heat+frost")
	var struck := 0
	if not melted.is_empty():
		for enemy in _candidates_near(at, radius, 4.0):
			var p: Vector3 = (enemy as Node3D).global_position
			var dx := p.x - at.x
			var dz := p.z - at.z
			if dx * dx + dz * dz <= r2 and absf(p.y - at.y) <= REACH + 1.5:
				if _evolution_strike(enemy, damage, "item_proc"):
					struck += 1
	result["melted"] = melted.size()
	result["radius"] = radius
	result["struck"] = struck
	result["source"] = "item_proc"


func _slag_arc_chain(row: Dictionary, result: Dictionary) -> void:
	var at: Vector3 = result["at"]
	var radius: float = float(row.get("radius", 7.5))
	var damage: float = float(row.get("damage", 22.0))
	var hops: int = int(row.get("chain_hops", 3))
	flash_ring(at + Vector3.UP * 0.15, radius, Palette.ARC, "arc+heat")
	var struck := 0
	var r2 := radius * radius
	if is_inside_tree():
		var check_dead: bool = _sh_cached == null or int(_sh_cached.size()) == 0
		var targets: Array[Node3D] = []
		for enemy in _candidates_near(at, radius, 4.0):
			var node := enemy as Node3D
			if not is_instance_valid(node) or (check_dead and node.has_method("is_dead") and node.is_dead()):
				continue
			var p: Vector3 = node.global_position
			var dx := p.x - at.x
			var dz := p.z - at.z
			if dx * dx + dz * dz <= r2 and absf(p.y - at.y) <= REACH + 2.5:
				targets.append(node)
		targets.sort_custom(func(a: Node3D, b: Node3D) -> bool:
			return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
		var prev := at + Vector3.UP * 0.5
		for i in mini(hops, targets.size()):
			var node := targets[i]
			if _evolution_strike(node, damage * pow(0.85, float(i)), "item_proc"):
				struck += 1
			zap_line(prev, node.global_position + Vector3.UP * 0.5)
			touch(node, "arc")
			prev = node.global_position + Vector3.UP * 0.5
	result["radius"] = radius
	result["struck"] = struck
	result["source"] = "item_proc"


func _quench_slag(row: Dictionary, result: Dictionary) -> void:
	var at: Vector3 = result["at"]
	var radius: float = float(row.get("radius", 5.5))
	var damage: float = float(row.get("damage", 18.0))
	if row.has("surface") and Elements.SURFACES.has(row["surface"]):
		_create_surface(Elements.SURFACES[row["surface"]], result)
	flash_ring(at + Vector3.UP * 0.15, radius, ICE)
	puff(at + Vector3.UP * 0.25)
	var struck := 0
	var r2 := radius * radius
	if is_inside_tree():
		for enemy in _candidates_near(at, radius, 4.0):
			var node := enemy as Node3D
			if not is_instance_valid(node):
				continue
			var p: Vector3 = node.global_position
			var dx := p.x - at.x
			var dz := p.z - at.z
			if dx * dx + dz * dz <= r2 and absf(p.y - at.y) <= REACH + 2.5:
				if _evolution_strike(node, damage, "item_proc"):
					struck += 1
				touch(node, "frost")
	result["radius"] = radius
	result["struck"] = struck
	result["source"] = "item_proc"


func _slag_aoe(row: Dictionary, result: Dictionary, touch_elem: String) -> void:
	var at: Vector3 = result["at"]
	var radius: float = float(row.get("radius", 6.0))
	var damage: float = float(row.get("damage", 20.0))
	flash_ring(at + Vector3.UP * 0.15, radius, HEAT)
	var struck := 0
	var r2 := radius * radius
	if is_inside_tree():
		for enemy in _candidates_near(at, radius, 4.0):
			var node := enemy as Node3D
			if not is_instance_valid(node) or (node.has_method("is_dead") and node.is_dead()):
				continue
			var p: Vector3 = node.global_position
			var dx := p.x - at.x
			var dz := p.z - at.z
			if dx * dx + dz * dz <= r2 and absf(p.y - at.y) <= REACH + 2.5:
				if _evolution_strike(node, damage, "item_proc"):
					struck += 1
				touch(node, touch_elem)
	result["radius"] = radius
	result["struck"] = struck
	result["source"] = "item_proc"


func _wind_aoe(row: Dictionary, result: Dictionary, touch_elem: String, tint: Color) -> void:
	var at: Vector3 = result["at"]
	var radius: float = float(row.get("radius", 7.0))
	var damage: float = float(row.get("damage", 16.0))
	flash_ring(at + Vector3.UP * 0.25, radius, tint, touch_elem)
	puff(at + Vector3.UP * 0.4)
	var struck := 0
	var r2 := radius * radius
	if is_inside_tree():
		for enemy in _candidates_near(at, radius, 4.0):
			var node := enemy as Node3D
			if not is_instance_valid(node) or (node.has_method("is_dead") and node.is_dead()):
				continue
			var p: Vector3 = node.global_position
			var dx := p.x - at.x
			var dz := p.z - at.z
			if dx * dx + dz * dz <= r2 and absf(p.y - at.y) <= REACH + 4.0:
				if _evolution_strike(node, damage, "item_proc"):
					struck += 1
				if touch_elem == "arc":
					zap_line(at + Vector3.UP * 0.6, p + Vector3.UP * 0.6)
				touch(node, touch_elem)
	result["radius"] = radius
	result["struck"] = struck
	result["source"] = "item_proc"


func _remove_slab(index: int, burst: bool) -> void:
	var slab: Dictionary = _slabs[index]
	_slabs.remove_at(index)
	_mat_cache.clear()
	if burst:
		_burst(slab["at"])
	var body := slab["body"] as StaticBody3D
	if is_instance_valid(body):
		var entry: Dictionary = slab.get("pool_entry", {})
		if not entry.is_empty() and _slab_pool.size() < MAX_SLABS + 8:
			body.visible = false
			body.collision_layer = 0
			if body.is_in_group("created_surface"):
				body.remove_from_group("created_surface")
			var mesh := entry.get("mesh") as MeshInstance3D
			if mesh != null:
				mesh.material_override = _rime_base_mat
			_slab_pool.append(entry)
		else:
			body.queue_free()


func shard_burst(at: Vector3) -> void:
	_burst(at)


func frost_patch(at: Vector3, radius := 2.0, source := "item_proc") -> Dictionary:
	flash_ring(at + Vector3.UP * 0.08, radius, FROST)
	puff(at)
	_touch_near("frost", at, radius)
	var result := _resolve("frost", at, source)
	return result.get("slab", {})


func shatter_slabs_in_ring(at: Vector3, radius: float, source := "item_proc") -> Dictionary:
	var shattered := 0
	var i := _slabs.size() - 1
	while i >= 0:
		var slab: Dictionary = _slabs[i]
		var slab_at: Vector3 = slab["at"]
		if Vector2(slab_at.x - at.x, slab_at.z - at.z).length() <= radius and absf(slab_at.y - at.y) <= REACH:
			_remove_slab(i, true)
			shattered += 1
		i -= 1
	var struck := 0
	if shattered > 0:
		var check_dead: bool = _sh_cached == null or int(_sh_cached.size()) == 0
		for enemy in _candidates_near(at, radius, 0.0):
			if check_dead and (not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead())):
				continue
			if (enemy as Node3D).global_position.distance_to(at) <= radius and _evolution_strike(enemy, shatter_damage(), source):
				struck += 1
	return {"shattered": shattered, "struck": struck}


func detonate_crossed_slabs(from: Vector3, to: Vector3, dir: Vector3, exclude_at: Vector3, exclude_radius: float,
		source := "item_proc", spare: Array = []) -> Dictionary:
	var min_x := minf(from.x, to.x)
	var max_x := maxf(from.x, to.x)
	var min_z := minf(from.z, to.z)
	var max_z := maxf(from.z, to.z)
	var spots: Array[Vector3] = []
	var i := _slabs.size() - 1
	while i >= 0:
		var slab: Dictionary = _slabs[i]
		var at: Vector3 = slab["at"]
		var r: float = float(slab["radius"])
		if at.x + r >= min_x and at.x - r <= max_x and at.z + r >= min_z and at.z - r <= max_z \
				and not int(slab["id"]) in spare and crosses(slab, from, to) and not stands_on(slab, exclude_at, exclude_radius):
			spots.append(at)
			_remove_slab(i, false)
		i -= 1
	var cones: Array = []
	for spot in spots:
		cones.append(_shard_cone(spot, dir, source))
	return {"detonated": cones.size(), "cones": cones}


func shatter_damage() -> float:
	return float(Elements.all_rows()["kinetic:ice"]["damage"]) * shatter_scale


static func crosses(slab: Dictionary, from: Vector3, to: Vector3) -> bool:
	var centre: Vector3 = slab["at"]
	var r: float = float(slab["radius"])
	if centre.x + r < minf(from.x, to.x) or centre.x - r > maxf(from.x, to.x) \
			or centre.z + r < minf(from.z, to.z) or centre.z - r > maxf(from.z, to.z):
		return false
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var c := Vector2(centre.x, centre.z)
	var near := Geometry2D.get_closest_point_to_segment(c, a, b)
	if near.distance_to(c) > r:
		return false
	var span := a.distance_to(b)
	var y: float = lerpf(from.y, to.y, a.distance_to(near) / span) if span > 0.0001 else from.y
	return y >= float(slab["top"]) - float(slab["thickness"]) and y <= float(slab["top"]) + CROSS_HEIGHT


static func stands_on(slab: Dictionary, ball: Vector3, ball_radius: float) -> bool:
	var centre: Vector3 = slab["at"]
	return Vector2(ball.x - centre.x, ball.z - centre.z).length() <= float(slab["radius"]) + ball_radius \
		and absf(ball.y - ball_radius - float(slab["top"])) <= STAND_GAP


static func in_shard_cone(cone: Dictionary, point: Vector3) -> bool:
	var apex: Vector3 = cone["at"]
	var dir: Vector3 = cone["dir"]
	var offset := Vector3(point.x - apex.x, 0.0, point.z - apex.z)
	if absf(point.y - apex.y) > CONE_HEIGHT:
		return false
	var along := offset.dot(dir)
	if along < -AbilityState.FORGIVENESS or offset.length() > float(cone["length"]) + AbilityState.FORGIVENESS:
		return false
	var lateral := (offset - dir * along).length()
	return lateral <= maxf(along, 0.0) * tan(float(cone["half_angle"])) + AbilityState.FORGIVENESS


func _shard_cone(apex: Vector3, dir: Vector3, source: String) -> Dictionary:
	var flat := Vector3(dir.x, 0.0, dir.z)
	flat = flat.normalized() if flat.length() > 0.01 else Vector3.FORWARD
	var cone := {"at": apex, "dir": flat, "length": SHARD_CONE_LENGTH, "half_angle": deg_to_rad(SHARD_CONE_DEG),
		"damage": shatter_damage(), "struck": []}
	cone["node"] = _draw_cone(cone)
	_cone_shards(cone)
	for enemy in _candidates_near(apex, SHARD_CONE_LENGTH, 0.0):
		if in_shard_cone(cone, (enemy as Node3D).global_position) and _evolution_strike(enemy, float(cone["damage"]), source):
			(cone["struck"] as Array).append(enemy)
	shard_cone.emit(cone)
	return cone


func _unshaded_material(color: Color, double_sided := false) -> StandardMaterial3D:
	var key := (color.to_rgba32() << 1) | int(double_sided)
	var cached: StandardMaterial3D = _unshaded_cache.get(key)
	if cached != null:
		return cached
	var mat := Palette.unshaded(color)
	if double_sided:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_unshaded_cache[key] = mat
	return mat


const CONE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.45, 0.92, 1.0, 1.0);
varying float v_dist;
varying float v_side;
void vertex() {
    v_dist = clamp(-VERTEX.z / 7.0, 0.0, 1.0);
    v_side = abs(UV.x * 2.0 - 1.0);
}
void fragment() {
    float edge = 1.0 - smoothstep(0.72, 0.99, v_side);
    float leading = smoothstep(0.76, 0.94, v_dist) * (1.0 - smoothstep(0.95, 1.0, v_dist));
    float wash = smoothstep(0.08, 0.42, v_dist) * (1.0 - smoothstep(0.86, 1.0, v_dist)) * 0.28;
    float rim_ink = smoothstep(0.90, 0.97, v_dist) * (1.0 - smoothstep(0.97, 1.0, v_dist));
    vec3 col = mix(tint.rgb * 1.25, vec3(1.8, 2.1, 2.2), leading * 0.78);
    ALBEDO = mix(col, vec3(0.04, 0.08, 0.16), rim_ink * 0.55);
    ALPHA = edge * max(wash, leading * 0.78) * tint.a;
}
"""


func _cone_mesh(length: float, half: float) -> ArrayMesh:
	var key := "%.3f:%.4f" % [length, half]
	var cached: ArrayMesh = _cone_meshes.get(key)
	if cached != null:
		return cached
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 14
	for n in steps:
		var u0 := float(n) / steps
		var u1 := float(n + 1) / steps
		var a := Vector3.FORWARD.rotated(Vector3.UP, lerpf(-half, half, u0)) * length
		var b := Vector3.FORWARD.rotated(Vector3.UP, lerpf(-half, half, u1)) * length
		surface.set_uv(Vector2(lerpf(u0, u1, 0.5), 0.0))
		surface.add_vertex(Vector3.ZERO)
		surface.set_uv(Vector2(u0, 1.0))
		surface.add_vertex(a)
		surface.set_uv(Vector2(u1, 1.0))
		surface.add_vertex(b)
	var mesh := surface.commit()
	_cone_meshes[key] = mesh
	return mesh


static func _fx_material(code: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = code
	return material


static func _make_bolt_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for branch in FORKS.size():
		var path: Array = FORKS[branch]
		for segment in path.size() - 1:
			for corner in [0, 1, 2, 2, 1, 3]:
				var index: int = segment + (corner >> 1)
				var point: Vector2 = path[index]
				var width := 0.105 if branch == 0 else 0.060 * (1.0 - float(index) / (path.size() - 1))
				surface.set_uv(Vector2(point.x, float(corner % 2) * 2.0 - 1.0))
				surface.set_uv2(Vector2(point.y, width))
				surface.add_vertex(Vector3.FORWARD * point.x)
	return surface.commit()


func _flash_ring_mesh() -> TorusMesh:
	if _ring_mesh == null:
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.9
		_ring_mesh.outer_radius = 1.0
		_ring_mesh.rings = 24
		_ring_mesh.ring_segments = 8
	return _ring_mesh


func _evict_puffs() -> void:
	var cap := 8 if _horde_active() else MAX_PUFFS
	while _puffs.size() >= cap:
		var old: Dictionary = _puffs.pop_front()
		var old_node = old.get("node")
		if is_instance_valid(old_node):
			var mi := old_node as MeshInstance3D
			if mi != null and _puff_pool.size() < MAX_PUFFS * 2:
				mi.visible = false
				_puff_pool.append(mi)
			else:
				old_node.queue_free()


var _cone_material: ShaderMaterial


func _draw_cone(cone: Dictionary) -> MeshInstance3D:
	var apex: Vector3 = cone["at"]
	var dir: Vector3 = cone["dir"]
	var length: float = cone["length"]
	var half: float = cone["half_angle"]
	_evict_puffs()
	var node := MeshInstance3D.new()
	node.name = "ShardCone"
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.mesh = _cone_mesh(length, half)
	if _cone_material == null:
		_cone_material = _fx_material(CONE_SHADER)
	node.material_override = _cone_material
	add_child(node)
	node.global_position = apex + Vector3.UP * 0.1
	node.rotation.y = atan2(-dir.x, -dir.z)
	_puffs.append({"node": node, "left": PUFF_SECONDS})
	return node


func _cone_shards(cone: Dictionary) -> void:
	var apex: Vector3 = cone["at"]
	var dir: Vector3 = cone["dir"]
	var half: float = cone["half_angle"]
	var horde_on := _horde_active()
	var shard_cap := 12 if horde_on else MAX_SHARDS
	var n_shards := 4 if horde_on else SHARDS_PER_SLAB
	for n in n_shards:
		if _shards.size() >= shard_cap:
			break
		var heading := dir.rotated(Vector3.UP, lerpf(-half, half, float(n) / float(maxi(n_shards - 1, 1))))
		var shard := _acquire_shard()
		shard.global_position = apex + Vector3.UP * 0.5
		shard.look_at(apex + heading * 4.0 + Vector3.UP * 0.5, Vector3.UP)
		_shards.append({"node": shard, "velocity": (heading + Vector3.UP * 0.2).normalized() * 22.0, "left": SHARD_SECONDS})


var _spawner_strike_id := 0
var _spawner_strike_argc := -1


func _evolution_strike(enemy: Node3D, damage: float, source: String) -> bool:
	if ctx == null or ctx.spawner == null or damage <= 0.0 or not is_instance_valid(enemy) \
			or (enemy.has_method("is_dead") and enemy.is_dead()):
		return false
	var sp_id: int = ctx.spawner.get_instance_id()
	if sp_id != _spawner_strike_id:
		_spawner_strike_id = sp_id
		_spawner_strike_argc = ctx.spawner.get_method_argument_count(&"strike")
	if _spawner_strike_argc >= 5:
		ctx.spawner.strike(enemy, EVOLUTION_STRIKE, damage, "", source)
	else:
		ctx.spawner.strike(enemy, EVOLUTION_STRIKE, damage)
	return true


func _acquire_shard() -> MeshInstance3D:
	while not _shard_pool.is_empty():
		var cached: MeshInstance3D = _shard_pool.pop_back()
		if is_instance_valid(cached):
			cached.visible = true
			return cached
	var shard := MeshInstance3D.new()
	shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shard.mesh = _shard_mesh
	shard.material_override = _shard_material
	add_child(shard)
	return shard


func _acquire_puff() -> MeshInstance3D:
	while not _puff_pool.is_empty():
		var cached: MeshInstance3D = _puff_pool.pop_back()
		if is_instance_valid(cached):
			cached.basis = Basis.IDENTITY
			cached.visible = true
			return cached
	var node := MeshInstance3D.new()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _acquire_zap() -> MeshInstance3D:
	while not _zap_pool.is_empty():
		var cached: MeshInstance3D = _zap_pool.pop_back()
		if is_instance_valid(cached):
			cached.visible = true
			return cached
	var node := MeshInstance3D.new()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _bolt_mesh == null:
		_bolt_mesh = _make_bolt_mesh()
		_bolt_material = _fx_material(BOLT_SHADER)
	node.mesh = _bolt_mesh
	node.material_override = _bolt_material
	node.extra_cull_margin = 0.9
	add_child(node)
	return node


func _burst(at: Vector3) -> void:
	var horde_on := _horde_active()
	var shard_cap := 12 if horde_on else MAX_SHARDS
	var n_shards := 4 if horde_on else SHARDS_PER_SLAB
	for n in n_shards:
		if _shards.size() >= shard_cap:
			break
		var angle := TAU * float(n) / n_shards
		var dir := Vector3(cos(angle), 0.55, sin(angle)).normalized()
		var shard := _acquire_shard()
		shard.global_position = at + Vector3.UP * 0.5
		shard.look_at(at + dir * 4.0 + Vector3.UP * 0.5, Vector3.UP)
		_shards.append({"node": shard, "velocity": dir * 22.0, "left": SHARD_SECONDS})


func puff(at: Vector3) -> void:
	var puff_cap := 8 if _horde_active() else MAX_PUFFS
	if _puffs.size() >= puff_cap:
		return
	var node := _acquire_puff()
	node.mesh = _puff_mesh
	node.material_override = _puff_material
	if is_inside_tree():
		node.global_position = at
	else:
		node.position = at
	_puffs.append({"node": node, "left": PUFF_SECONDS, "grow": 1.0})


func zap_line(from: Vector3, to: Vector3) -> void:
	var zap_cap := 4 if _horde_active() else MAX_ZAPS
	var span := to - from
	if _zaps.size() >= zap_cap or span.is_zero_approx():
		return
	var node := _acquire_zap()
	var up := Vector3.RIGHT if absf(span.normalized().y) > 0.99 else Vector3.UP
	var axes := Basis.looking_at(span, up)
	axes.z = -span
	node.global_transform = Transform3D(axes, from)
	var side := 1.0 if _zaps.size() % 2 == 0 else -1.0
	node.set_instance_shader_parameter(&"bend", side * minf(span.length() * 0.27, 1.0))
	var tick := Engine.get_physics_frames()
	if tick != _zap_tick:
		_zap_tick = tick
		_zap_order = 0
	var delay := 0.0 if MotionPrefs.reduced_motion else mini(_zap_order, 3) * ZAP_SPACING
	_zap_order += 1
	node.visible = delay == 0.0
	var life := FlashGuard.info(1.0)
	node.set_instance_shader_parameter(&"life", life)
	_zaps.append({"node": node, "left": ZAP_SECONDS + delay, "life": life})


static func wave_form(element: String, color: Color) -> float:
	if element != "":
		return WAVE_FORMS.get(element, 0.0)
	if color == ICE or color == FROST:
		return WAVE_FORMS.frost
	if color == Palette.ARC:
		return WAVE_FORMS.arc
	return WAVE_FORMS.heat if color == HEAT else WAVE_FORMS.kinetic


func flash_ring(at: Vector3, radius: float, color: Color, element := "") -> void:
	_evict_puffs()
	var node := _acquire_puff()
	if _wave_material == null:
		_wave_material = _fx_material(WAVE_SHADER)
	if node.material_override != _wave_material:
		node.mesh = _flash_ring_mesh()
		node.material_override = _wave_material
	var first := element.get_slice("+", 0)
	var second := element.get_slice("+", 1) if element.contains("+") else first
	var main := wave_form(first, color)
	if first == second and radius > 2.0 and radius < 6.0 and not MotionPrefs.reduced_motion:
		radius *= 0.68
		color.a *= 0.64
	# Leave the first contact clear when several reactions share a frame.
	if not _puffs.is_empty() and first == second and not MotionPrefs.reduced_motion:
		color.a *= 0.42
	var tint := BlowRing.colour(Color(color, FlashGuard.info(color.a)))
	var partner: Color = ELEMENT_COLOURS.get(second, color) if second != first else color
	partner = BlowRing.colour(partner)
	node.set_instance_shader_parameter(&"wave", tint)
	node.set_instance_shader_parameter(&"partner", Color(partner, tint.a))
	node.set_instance_shader_parameter(&"forms", Vector2(main, wave_form(second, color)))
	if is_inside_tree():
		node.global_position = at
	else:
		node.position = at
	var turn := 0.0 if main == WAVE_FORMS.frost else (0.88 if main == WAVE_FORMS.kinetic else -0.32)
	_pose_wave(node, radius, turn, 0.0)
	var ring := {"node": node, "left": PUFF_SECONDS, "grow": radius, "turn": turn}
	_puffs.append(ring)
	if not BlowRing.take(at, radius, _drop_puff.bind(ring)):
		_drop_puff(ring)


func _drop_puff(puff: Dictionary) -> void:
	# By identity: two rings of one size compare equal.
	var index := 0
	while index < _puffs.size() and not is_same(_puffs[index], puff):
		index += 1
	if index == _puffs.size():
		return
	_puffs.remove_at(index)
	var node: MeshInstance3D = puff.node
	node.visible = false
	_puff_pool.append(node)


static func _pose_wave(node: MeshInstance3D, radius: float, turn: float, age: float) -> void:
	var travel := 1.0 if MotionPrefs.reduced_motion else 1.0 - (1.0 - age) * (1.0 - age) * 0.48
	var reach := maxf(0.01, radius * travel)
	var angle := 0.0 if MotionPrefs.reduced_motion else turn * age
	node.basis = Basis(Vector3.UP, angle).scaled(Vector3(reach, 1.0, reach))
	node.set_instance_shader_parameter(&"life", 1.0 - smoothstep(0.44, 1.0, age))


func status_of(enemy: Node3D) -> String:
	if not is_instance_valid(enemy):
		return ""
	var status: Dictionary = _statuses.get(enemy.get_instance_id(), {})
	return String(status.get("element", "")) if float(status.get("until", -INF)) > _clock else ""


func enemy_statuses(enemy: Node3D, combat_ref = null) -> Dictionary:
	var out := query_enemy_statuses(enemy, combat_ref, self)
	var source_keys: Array = _status_sources.keys()
	source_keys.sort()
	for source_id in source_keys:
		var reader: Callable = _status_sources[source_id]
		if not reader.is_valid():
			continue
		var extra: Variant = reader.call(enemy)
		if extra is Dictionary:
			for key in extra:
				if bool(extra[key]):
					out[String(key)] = true
	return out


static func query_enemy_statuses(enemy: Node3D, combat_ref = null, field_ref = null) -> Dictionary:
	var out := {}
	if not is_instance_valid(enemy):
		return out
	if enemy.has_method("wet") and bool(enemy.wet()):
		out["frost"] = true
	var stun = enemy.get("stun_left")
	if stun != null and float(stun) > 0.0:
		out["stagger"] = true
	if enemy.has_method("staggered") and bool(enemy.staggered()):
		out["stagger"] = true
	if enemy.has_method("is_line_held") and bool(enemy.is_line_held()):
		out["stagger"] = true
	var arc_mark := enemy.get_node_or_null("ArcMark")
	if arc_mark != null and not arc_mark.is_queued_for_deletion():
		out["arc"] = true
	if field_ref != null:
		if field_ref.has_method("status_of"):
			var elem := String(field_ref.status_of(enemy))
			if elem == "frost":
				out["frost"] = true
			elif elem == "arc":
				out["arc"] = true
			elif elem == "heat":
				out["slag"] = true
			elif elem == "kinetic":
				out["stagger"] = true
		if field_ref.has_method("is_held") and bool(field_ref.is_held(enemy)):
			out["stagger"] = true
	if combat_ref != null:
		if combat_ref.has_method("heated") and bool(combat_ref.heated(enemy)):
			out["slag"] = true
		var consumables = combat_ref.get("consumables")
		if consumables != null and consumables.has_method("memo_exposed") and bool(consumables.memo_exposed(enemy)):
			out["slag"] = true
		if combat_ref.has_method("primed") and bool(combat_ref.primed(enemy)):
			out["arc"] = true
		if combat_ref.has_method("prow_staggered") and bool(combat_ref.prow_staggered(enemy)):
			out["stagger"] = true
	if enemy.has_meta("diegetic_status_override"):
		var extra = enemy.get_meta("diegetic_status_override")
		if extra is Dictionary:
			for key in extra:
				if bool(extra[key]):
					out[String(key)] = true
	return out


func is_held(enemy: Node3D) -> bool:
	return is_instance_valid(enemy) and _held.has(enemy.get_instance_id())


func active_count() -> int:
	return _fusions.size()


func _on_enemy_struck(enemy: Node3D, kind: String, _force: float) -> void:
	if Elements.STATUS_KINDS.has(kind):
		touch(enemy, Elements.STATUS_KINDS[kind])


func _touch_near(element_id: String, at: Vector3, radius: float) -> void:
	if not is_inside_tree():
		return
	var r2 := radius * radius
	var y_lim := radius + 1.5
	var check_dead: bool = _sh_cached == null or int(_sh_cached.size()) == 0
	for enemy in _candidates_near(at, radius, 0.0):
		if check_dead and (not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead())):
			continue
		var p: Vector3 = (enemy as Node3D).global_position
		var dx := p.x - at.x
		var dz := p.z - at.z
		if dx * dx + dz * dz <= r2 and absf(p.y - at.y) <= y_lim:
			touch(enemy, element_id)


func _acquire_preview() -> MeshInstance3D:
	while not _preview_pool.is_empty():
		var cached: MeshInstance3D = _preview_pool.pop_back()
		if is_instance_valid(cached):
			cached.visible = true
			return cached
	var preview := MeshInstance3D.new()
	preview.name = "FusionPreview"
	preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(preview)
	return preview


func _recycle_preview(preview) -> void:
	if is_instance_valid(preview):
		var mi := preview as MeshInstance3D
		if mi != null:
			mi.visible = false
			_preview_pool.append(mi)
		else:
			preview.queue_free()


func touch(enemy: Node3D, element_id: String) -> Dictionary:
	if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
		return {}
	var id := enemy.get_instance_id()
	var held := status_of(enemy)
	var row := Elements.fuse(held, element_id) if held != "" else {}
	if row.is_empty():
		_statuses[id] = {"element": element_id, "until": _clock + Elements.STATUS_SECONDS}
		return {}
	_statuses.erase(id)
	return _commit_fusion(row, Elements.fusion_key(held, element_id), enemy)


func _commit_fusion(row: Dictionary, key: String, enemy: Node3D) -> Dictionary:
	var at := enemy.global_position
	for existing in _fusions:
		if not existing["landed"] and existing["key"] == key and (existing["at"] as Vector3).distance_squared_to(at) <= 2.25:
			return existing
	while _fusions.size() >= MAX_FUSIONS:
		var old: Dictionary = _fusions.pop_front()
		_recycle_preview(old.get("preview"))
	var preview := _acquire_preview()
	var colour := fusion_colour(key)
	preview.mesh = _preview_ring()
	preview.material_override = _unshaded_material(Color(colour, FlashGuard.info(0.72)))
	preview.global_position = at + Vector3.UP * 0.1
	preview.scale = Vector3(row["radius"], 1.0, row["radius"])
	var result := {
		"key": key, "behaviour": row["behaviour"], "kind": row["kind"], "at": at,
		"radius": float(row["radius"]), "seconds": float(row.get("seconds", 0.0)), "damage": float(row["damage"]),
		"interval": float(row.get("interval", 0.0)), "elite_share": float(row.get("elite_share", 1.0)),
		"commit_s": _clock,
		"land_s": _clock + Elements.FUSION_LEAD_S,
		"lead_left": Elements.FUSION_LEAD_S,
		"preview": preview, "colour": colour, "landed": false, "left": 0.0, "beat": 0.0,
	}
	_fusions.append(result)
	if Elements.FUSIONS.has(key):
		fused.emit(result)
	else:
		extended_fused.emit(result)
		if ctx != null and ctx.codex != null and ctx.codex.has_method("mark_found"):
			ctx.codex.mark_found(Elements.card_text(row), "synergy", ["player"])
	return result


func _in_area(fusion: Dictionary) -> Array:
	var at: Vector3 = fusion["at"]
	var radius: float = float(fusion["radius"])
	var r2 := radius * radius
	var found := []
	var check_dead: bool = _sh_cached == null or int(_sh_cached.size()) == 0
	for enemy in _candidates_near(at, radius, 0.0):
		if check_dead and (not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead())):
			continue
		var p: Vector3 = (enemy as Node3D).global_position
		var dx := p.x - at.x
		var dz := p.z - at.z
		if dx * dx + dz * dz <= r2 and absf(p.y - at.y) <= radius:
			found.append(enemy)
	return found


static func _elite(enemy: Node3D) -> bool:
	return Elements.elite_rules(String(enemy.get("kind")) if "kind" in enemy else "",
		enemy.has_meta("elite_pack") or enemy.has_meta("elite_affix"))


static func fusion_colour(key: String) -> Color:
	var pair := key.split("+")
	return ELEMENT_COLOURS[pair[0]].lerp(ELEMENT_COLOURS[pair[1]], 0.5)


func _fusion_strike(enemy: Node3D, damage: float) -> void:
	if ctx != null and ctx.spawner != null and damage > 0.0:
		if _horde_active() and ctx.spawner.has_method("deal_proc_hit"):
			ctx.spawner.deal_proc_hit(enemy, Elements.FUSION_STRIKE, damage, Vector3.ZERO, 0.0, "", "item_proc")
		else:
			ctx.spawner.strike(enemy, Elements.FUSION_STRIKE, damage, "", "item_proc")


func _land(fusion: Dictionary) -> void:
	fusion["landed"] = true
	fusion["left"] = fusion["seconds"]
	var key: String = fusion["key"]
	var first := key.get_slice("+", 0)
	var second := key.get_slice("+", 1)
	if fusion["seconds"] > 0.0:
		if _dynamo == null:
			_dynamo = Dynamo.new()
		_dynamo.light(fusion["preview"], Vector2(WAVE_FORMS[first], WAVE_FORMS[second]), ELEMENT_COLOURS[first], ELEMENT_COLOURS[second])
	else:
		flash_ring(fusion["at"], fusion["radius"], ELEMENT_COLOURS[first], key)
	if fusion["behaviour"] == "grind":
		_grind(fusion)
		return
	var cap := FUSION_HORDE_MAX_TARGETS if _horde_active() else 9999
	var struck := 0
	for enemy in _in_area(fusion):
		if struck >= cap:
			break
		match fusion["behaviour"]:
			"lock":
				if struck == 0:
					_aim_field(fusion, enemy)
				_fusion_strike(enemy, fusion["damage"])
				if not _elite(enemy):
					_hold(enemy, fusion["seconds"])
				struck += 1
			"overload":
				_fusion_strike(enemy, fusion["damage"])
				struck += 1


func _aim_field(fusion: Dictionary, target: Node3D) -> void:
	var node: MeshInstance3D = fusion["preview"]
	var offset := target.global_position + Vector3.UP * 0.55 - node.global_position if target != null else Vector3.ZERO
	node.set_instance_shader_parameter(&"strike", offset)
	if target != null:
		field_struck.emit(fusion["key"])


func _grind(fusion: Dictionary) -> void:
	fusion["beat"] = fusion["interval"]
	var cap := FUSION_HORDE_MAX_TARGETS if _horde_active() else 9999
	var victims := _in_area(fusion)
	var count := mini(cap, victims.size())
	if count > 0:
		var next := 0
		for index in count:
			if victims[index].get_instance_id() == fusion.get("last_focus", 0):
				next = (index + 1) % count
				break
		fusion["last_focus"] = victims[next].get_instance_id()
		_aim_field(fusion, victims[next])
	else:
		_aim_field(fusion, null)
	for index in count:
		var enemy: Node3D = victims[index]
		var dmg := float(fusion["damage"]) * (float(fusion["elite_share"]) if _elite(enemy) else 1.0)
		_fusion_strike(enemy, dmg)


func _hold(enemy: Node3D, seconds: float) -> void:
	var id := enemy.get_instance_id()
	var resume: bool = _held[id]["resume"] if _held.has(id) else enemy.is_physics_processing()
	_held[id] = {"enemy": enemy, "until": _clock + seconds, "resume": resume}
	enemy.set_physics_process(false)
	if enemy.has_method("flash"):
		enemy.flash()


func _release(id: int) -> void:
	var hold: Dictionary = _held[id]
	_held.erase(id)
	if is_instance_valid(hold["enemy"]) and hold["resume"]:
		hold["enemy"].set_physics_process(true)


func _step_fusions(delta: float) -> void:
	if _fusions.is_empty() and _held.is_empty() and _statuses.is_empty():
		return
	var horde_on := _horde_active()
	var batches_done := 0
	var i := _fusions.size() - 1
	while i >= 0:
		var fusion: Dictionary = _fusions[i]
		if not fusion["landed"]:
			fusion["lead_left"] = float(fusion["lead_left"]) - delta
			if float(fusion["lead_left"]) <= 1.0e-6 and (not horde_on or batches_done < 1):
				_land(fusion)
				batches_done += 1
		else:
			fusion["left"] -= delta
			if fusion["behaviour"] == "grind" and fusion["left"] > 0.0:
				fusion["beat"] -= delta
				if fusion["beat"] <= 0.0 and (not horde_on or batches_done < 1):
					_grind(fusion)
					batches_done += 1
		if fusion["landed"] and fusion["left"] <= 0.0:
			_recycle_preview(fusion["preview"])
			_fusions.remove_at(i)
		elif fusion["landed"]:
			Dynamo.pose(fusion)
		i -= 1
	if not _held.is_empty():
		for id in _held.keys():
			if float(_held[id]["until"]) <= _clock or not is_instance_valid(_held[id]["enemy"]):
				_release(id)
	_status_prune_tick += 1
	if (_status_prune_tick & 7) == 0 and not _statuses.is_empty():
		for id in _statuses.keys():
			if float(_statuses[id]["until"]) <= _clock:
				_statuses.erase(id)


func _preview_ring() -> ArrayMesh:
	if _preview_mesh != null:
		return _preview_mesh
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for segment in 24:
		var start := TAU * segment / 24.0
		var end := start + TAU * 0.69 / 24.0
		var inner := 0.89 if segment % 3 == 0 else 0.965
		for corner in [Vector2(start, inner), Vector2(end, 0.97), Vector2(start, 1.0), Vector2(end, 0.97), Vector2(end, 1.0), Vector2(start, 1.0)]:
			surface.add_vertex(Vector3(cos(corner.x) * corner.y, 0.0, sin(corner.x) * corner.y))
	_preview_mesh = surface.commit()
	return _preview_mesh


func step(delta: float) -> void:
	_clock += delta
	var horde_on := _horde_active()
	var step_mod := int(Engine.get_physics_frames() % 3) if horde_on else 0
	if horde_on and step_mod == 0:
		return
	var env_dt := delta * 3.0 if horde_on else delta
	if not horde_on or step_mod == 1:
		_step_fusions(env_dt)
	if horde_on and step_mod != 2:
		return
	var i := _slabs.size() - 1
	while i >= 0:
		_slabs[i]["left"] -= env_dt
		if _slabs[i]["left"] <= 0.0:
			_remove_slab(i, false)
		i -= 1
	var zaps_done := 0
	i = _zones.size() - 1
	while i >= 0:
		var zone: Dictionary = _zones[i]
		zone["left"] -= env_dt
		if zone["left"] < 0.24 and not MotionPrefs.reduced_motion:
			var collapse := 1.0 - smoothstep(0.0, 0.24, zone["left"])
			zone["node"].scale = Vector3(1.0, 1.0 + 5.0 * collapse, 1.0) * (1.0 - 0.95 * collapse)
		zone["clock"] -= env_dt
		if zone["clock"] <= 0.0:
			if not horde_on or zaps_done < 1:
				zone["clock"] += zone["interval"]
				_zap_zone(zone)
				zaps_done += 1
			else:
				zone["clock"] = 0.0
		if zone["left"] <= 0.0:
			if is_instance_valid(zone["node"]):
				var zn := zone["node"] as MeshInstance3D
				if zn != null and _zone_pool.size() < 16:
					zn.visible = false
					_zone_pool.append(zn)
				else:
					zone["node"].queue_free()
			_zones.remove_at(i)
		i -= 1
	i = _steam_clouds.size() - 1
	while i >= 0:
		var cloud: Dictionary = _steam_clouds[i]
		cloud["left"] -= env_dt
		var vent := cloud["node"] as MeshInstance3D
		if is_instance_valid(vent):
			if vent.scale.y < 1.0:
				vent.scale.y = 1.0 if MotionPrefs.reduced_motion else minf(1.0, vent.scale.y + 2.0 * env_dt)
			if not MotionPrefs.reduced_motion:
				vent.rotate_y(0.32 * env_dt)
		if ctx != null and ctx.player != null:
			var ball: Vector3 = ctx.player.ball_position()
			var at: Vector3 = cloud["at"]
			var r_cloud := float(cloud["radius"])
			var dx_c := ball.x - at.x
			var dz_c := ball.z - at.z
			if dx_c * dx_c + dz_c * dz_c <= r_cloud * r_cloud \
					and ball.y >= at.y - 1.0 and ball.y <= at.y + 8.0:
				if ctx.player.has_method("add_external_accel"):
					ctx.player.add_external_accel(Vector3.UP * float(cloud["updraft"]))
				cloud["lifts"] = int(cloud.get("lifts", 0)) + 1
		if cloud["left"] <= 0.0:
			if is_instance_valid(cloud["node"]):
				cloud["node"].queue_free()
			_steam_clouds.remove_at(i)
		i -= 1


func _zap_zone(zone: Dictionary) -> void:
	if ctx == null or ctx.spawner == null:
		return
	var at: Vector3 = zone["at"]
	var radius: float = float(zone["radius"])
	var max_y := float(zone["surface_y"]) + 1.6
	var horde_on := _horde_active()
	var cap := 2 if horde_on else 9999
	var struck := 0
	for enemy in _candidates_near(at, radius, 0.0):
		if struck >= cap:
			break
		if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
			continue
		var p: Vector3 = (enemy as Node3D).global_position
		var dx_z := p.x - at.x
		var dz_z := p.z - at.z
		if dx_z * dx_z + dz_z * dz_z > radius * radius or p.y > max_y:
			continue
		if material_at(p, 1.6).get("material", "") != "water":
			continue
		if horde_on and ctx.spawner.has_method("deal_proc_hit"):
			ctx.spawner.deal_proc_hit(enemy, "arc", zone["damage"], Vector3.ZERO, 0.0, "", "item_proc", "", 0.0)
		else:
			ctx.spawner.strike(enemy, "arc", zone["damage"])
		zone["hits"] += 1
		struck += 1


func _process(delta: float) -> void:
	_flicker += delta
	if _slabs.is_empty() and _zones.is_empty() and _shards.is_empty() and _puffs.is_empty() and _zaps.is_empty() and _fusions.is_empty():
		_blink_accum = 0.0
		return
	var horde_on := _horde_active()
	if ctx != null and ctx.get("player") is Node3D and ctx.player.has_method("shown_position"):
		var ball: Vector3 = ctx.player.shown_position()
		var focus := Vector4(ball.x, ball.y, ball.z, Tuning.RADIUS)
		if _dynamo != null and not _fusions.is_empty():
			_dynamo.focus(focus)
		if _wave_material != null and not _puffs.is_empty():
			_wave_material.set_shader_parameter(&"focus_ball", focus)
		if _bolt_material != null and not _zaps.is_empty():
			_bolt_material.set_shader_parameter(&"focus_ball", focus)
	_blink_accum += delta
	var blink_every := 0.064 if horde_on else 0.032
	if _blink_accum >= blink_every:
		_blink_accum = 0.0
		for slab in _slabs:
			if slab["left"] < slab["fade"]:
				if not bool(slab.get("owns_mat", false)):
					var entry: Dictionary = slab.get("pool_entry", {})
					var fade_mat := entry.get("fade_mat") as StandardMaterial3D
					if fade_mat == null:
						fade_mat = _rime_base_mat.duplicate() as StandardMaterial3D
						if not entry.is_empty():
							entry["fade_mat"] = fade_mat
					slab["material"] = fade_mat
					slab["owns_mat"] = true
					var mesh := entry.get("mesh") as MeshInstance3D
					if mesh != null:
						mesh.material_override = fade_mat
				var mat: StandardMaterial3D = slab["material"]
				var alpha := 0.35 + 0.5 * (0.5 + 0.5 * sin(_flicker * TAU * FlashGuard.rate(ICE_BLINK_HZ)))
				if absf(mat.albedo_color.a - alpha) > 0.002:
					mat.albedo_color.a = alpha
			elif bool(slab.get("owns_mat", false)):
				var mat: StandardMaterial3D = slab["material"]
				if absf(mat.albedo_color.a - 0.85) > 0.002:
					mat.albedo_color.a = 0.85
	for li in 3:
		var list: Array[Dictionary] = _fx_lists[li]
		var pool: Array[MeshInstance3D] = _fx_pools[li]
		var i: int = list.size() - 1
		while i >= 0:
			var fx: Dictionary = list[i]
			fx["left"] -= delta
			var node: Node3D = fx["node"]
			if fx["left"] <= 0.0 or not is_instance_valid(node):
				if is_instance_valid(node) and node is MeshInstance3D:
					var mi := node as MeshInstance3D
					if li == 0 and mi.mesh != _shard_mesh:
						mi.queue_free()
					else:
						mi.visible = false
						pool.append(mi)
				elif is_instance_valid(node):
					node.queue_free()
				list.remove_at(i)
			else:
				if li == 2:
					var bolt := node as MeshInstance3D
					if fx["left"] <= ZAP_SECONDS:
						if not bolt.visible:
							bolt.visible = true
						var life := FlashGuard.info(smoothstep(0.0, ZAP_SECONDS * 0.75, fx["left"]))
						if life != fx["life"]:
							fx["life"] = life
							bolt.set_instance_shader_parameter(&"life", life)
				elif fx.has("velocity"):
					node.global_position += fx["velocity"] * delta
					fx["velocity"] += Vector3.DOWN * 30.0 * delta
				elif fx.has("grow"):
					var t: float = 1.0 - fx["left"] / PUFF_SECONDS
					var grow: float = fx.get("grow", 1.0)
					if fx.has("turn"):
						_pose_wave(node, grow, fx["turn"], t)
					else:
						node.scale = Vector3.ONE * (1.4 - t)
			i -= 1
