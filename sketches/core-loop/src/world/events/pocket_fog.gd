extends Node3D

const Director := preload("res://src/world/event_director.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const Schema := preload("res://src/world/park/park_schema.gd")
const Rows := preload("res://src/core/event_kinds.gd")
const ActivityView := preload("res://src/world/activity_view.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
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
var _safe_view: Node3D
var facts: Array = []


static func reset_for_tests() -> void:
	pass


func setup(at: Vector3, size: Vector3, safe_radius: float, damage: float, seed_value: int) -> void:
	_centre = at
	_size = size
	_safe_radius = safe_radius
	damage_per_s = damage
	_seed = seed_value
	_visual = MeshInstance3D.new()
	_visual.name = "PocketFogVolume"
	_visual.mesh = _mist_volume_mesh(_size)
	_material = _make_fog_material(_centre + Vector3.UP * _size.y * 0.5, _size * 0.5)
	_visual.material_override = _material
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
	_safe_view = ActivityView._ring(committed.safe_radius, Rows.color("event_ended"))
	add_child(_safe_view)
	if _safe_view.is_inside_tree():
		_safe_view.global_position = safe
	else:
		_safe_view.position = safe
	_safe_view.visible = false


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
			_safe_view.visible = true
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


func _process(_delta: float) -> void:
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
	if is_instance_valid(_safe_view):
		_safe_view.queue_free()
	_safe_view = null


func _sync_motion() -> void:
	if _material != null:
		_material.set_shader_parameter("motion", 0.0 if MotionPrefs.reduced_motion else 1.0)


static func _mist_volume_mesh(size: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := size * 0.5
	var layer_fracs := [-0.34, -0.08, 0.18, 0.42]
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
	for sx in [-1.0, 1.0]:
		var x: float = float(sx) * half.x
		_add_plane_quad(st, Vector3(x, -half.y, -half.z), Vector3(x, -half.y, half.z),
			Vector3(x, half.y, half.z), Vector3(x, half.y, -half.z),
			Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0))
	for sz in [-1.0, 1.0]:
		var z: float = float(sz) * half.z
		_add_plane_quad(st, Vector3(-half.x, -half.y, z), Vector3(half.x, -half.y, z),
			Vector3(half.x, half.y, z), Vector3(-half.x, half.y, z),
			Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0))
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


static func _make_fog_material(volume_center: Vector3, volume_half: Vector3) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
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
	float safe_mask = smoothstep(safe_radius - 0.55, safe_radius + rim_feather, dist);
	float rim_glow = exp(-pow((dist - safe_radius) / max(0.5, rim_feather * 0.45), 2.0));
	vec3 rel = abs(world_at - volume_center) / max(volume_half, vec3(0.01));
	float edge_x = 1.0 - smoothstep(0.76, 1.0, rel.x);
	float edge_z = 1.0 - smoothstep(0.76, 1.0, rel.z);
	float edge_y = 1.0 - smoothstep(0.72, 1.0, rel.y);
	float t = TIME * 0.42 * motion;
	float wisp_a = 0.5 + 0.5 * sin(world_at.x * 0.24 + t * 1.6 + sin(world_at.z * 0.19 - t * 1.1) * 1.5);
	float wisp_b = 0.5 + 0.5 * cos(world_at.z * 0.31 - t * 1.3 + world_at.y * 0.45);
	float mist = mix(0.55, 1.15, wisp_a * 0.62 + wisp_b * 0.38);
	vec3 col = mix(tint.rgb * 0.88, tint.rgb * 1.24, wisp_a * 0.5 + rim_glow * 0.5);
	ALBEDO = col;
	ALPHA = clamp((safe_mask * mist + rim_glow * 0.32) * edge_x * edge_z * edge_y * tint.a, 0.0, 0.65);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("rim_feather", RIM_FEATHER_M)
	mat.set_shader_parameter("volume_center", volume_center)
	mat.set_shader_parameter("volume_half", volume_half)
	mat.set_shader_parameter("motion", 0.0 if MotionPrefs.reduced_motion else 1.0)
	return mat
