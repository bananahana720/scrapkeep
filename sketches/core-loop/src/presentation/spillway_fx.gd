extends Node3D

const Specs := preload("res://src/presentation/world_fx/world_fx_specs.gd")
const Anchor := preload("res://src/presentation/world_fx/world_fx_anchor.gd")
const ParkSites := preload("res://src/presentation/park_sites.gd")
const Palette := preload("res://src/core/palette.gd")
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")

const SEEK_EVERY := 0.25
const PLACER_READY := 3
const MIST_COLOR := Color("dbe7e4")

const MIST_SHADER_META := "_spillway_fx_mist_shader"

var _mist_shader: Shader

var stage_root: Node3D
var map_id := ""
var landmark_kind := ""
var placed: Array[Node3D] = []
var mist_veils: Array[Dictionary] = []
var _mist_clock := 0.0
var _rows: Node
var _wait := 0.0


static func place(parent: Node3D, stage_root_ref: Node3D, map, sites: ParkSites) -> Node3D:
	var fx: Node3D = load("res://src/presentation/spillway_fx.gd").new()
	fx.name = "SpillwayFx"
	fx.stage_root = stage_root_ref
	fx.map_id = String(map.park.get("map", ""))
	fx.landmark_kind = String(map.park.get("landmark", {}).get("kind", ""))
	parent.add_child(fx)
	var rows := {}
	for row in map.park["park_rows"]:
		rows[String(row["id"])] = row
	for row_place in Specs.places_for_park(fx.map_id):
		for id in row_place.get("rows", []):
			if rows.has(id):
				fx._stand(row_place, rows[id], sites)
	fx.set_process(fx._landmark_place() != {})
	return fx


func _stand(spot: Dictionary, row: Dictionary, sites: ParkSites) -> void:
	var f := ParkSites.frame(row)
	var at: Vector2 = f["at"]
	if spot.get("foot", false):
		at += f["run"] * float(f["half_length"])
	var base := float(row["y"]) if row.get("y") != null else sites.height(at)
	var top := base + (0.0 if spot.get("foot", false) else float(row["size"][1]))
	var a := Anchor.make(String(spot["set"]))
	a.name = "WorldFx_%s_%s" % [spot["set"], row["id"]]
	a.transform = Transform3D(Basis(Vector3.UP, ParkSites.yaw_toward(-f["run"])), Vector3(at.x, top + float(spot.get("lift", 0.0)), at.y) + spot.get("offset", Vector3.ZERO))
	add_child(a)
	placed.append(a)
	if spot.get("unseen", false):
		# A chimney with smoke of its own only wants the breath. No camera draws layer 0, and the voice goes on.
		for puff: VisualInstance3D in a.emitters + a.impostors:
			puff.layers = 0
		return
	_attach_mist_veil(self, a.transform.origin, Vector3(-f["run"].x, 0.0, -f["run"].y))


func _attach_mist_veil(parent_node: Node3D, origin: Vector3, flow_dir: Vector3) -> void:
	var veil := MeshInstance3D.new()
	veil.name = "SpillwayMistVeil_%d" % mist_veils.size()
	veil.mesh = PropMeshes.spillway_mist_veil()
	veil.scale = Vector3(4.2, 1.35, 2.2)
	var mat := _make_mist_material(float(mist_veils.size()) * 1.3)
	veil.material_override = mat
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	veil.position = origin + Vector3.UP * 1.6
	parent_node.add_child(veil)
	var dir := flow_dir.normalized() if flow_dir.length_squared() > 0.001 else Vector3.FORWARD
	mist_veils.append({"node": veil, "base": veil.position, "dir": dir, "mat": mat, "phase": float(mist_veils.size()) * 1.3})


func _make_mist_material(phase: float) -> ShaderMaterial:
	var loop := Engine.get_main_loop()
	if _mist_shader == null and loop != null and loop.has_meta(MIST_SHADER_META):
		var cached: Variant = loop.get_meta(MIST_SHADER_META)
		if cached is Shader:
			_mist_shader = cached as Shader
	if _mist_shader == null:
		_mist_shader = Shader.new()
		_mist_shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
uniform sampler2D foam_map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 foam_hi : source_color = vec3(0.89, 0.91, 0.83);
uniform vec3 foam_mid : source_color = vec3(0.36, 0.63, 0.61);
uniform vec3 foam_ink : source_color = vec3(0.16, 0.21, 0.23);
uniform float alpha_scale = 0.28;
uniform float phase = 0.0;
uniform float motion = 1.0;

void fragment() {
	float t = TIME * 0.26 * motion + phase;
	vec2 p = UV * 2.0 - 1.0;
	float rad = (1.0 - smoothstep(0.10, 0.94, length(p))) * (1.0 - smoothstep(0.62, 0.98, UV.y));
	vec2 uv_a = UV * vec2(1.8, 1.4) + vec2(t * 0.34, -t * 0.22);
	vec2 uv_b = UV * vec2(2.8, 2.0) + vec2(-t * 0.18, -t * 0.30);
	float foam = texture(foam_map, uv_a).g * 0.64 + texture(foam_map, uv_b).g * 0.36;
	float field = smoothstep(0.10, 0.62, foam) * rad;
	float near_fade = smoothstep(1.8, 5.2, length(VERTEX));
	float raw_z = texture(scene_depth, SCREEN_UV).r;
	float soft_depth = 1.0;
	if (raw_z > 0.00001) {
		vec4 view_p = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_z, 1.0);
		float scene_dist = -view_p.z / max(view_p.w, 0.00001);
		soft_depth = smoothstep(0.0, 3.2, scene_dist + VERTEX.z);
	}
	float hi_t = smoothstep(0.18, 0.74, field + (1.0 - UV.y) * 0.18);
	vec3 col = mix(foam_mid, foam_hi * vec3(1.05, 1.04, 1.0), hi_t);
	ALBEDO = col;
	ALPHA = clamp(field * (0.44 + alpha_scale * 0.72) * near_fade * soft_depth, 0.0, 0.62);
}
"""
		if loop != null:
			loop.set_meta(MIST_SHADER_META, _mist_shader)
	var mat := ShaderMaterial.new()
	mat.shader = _mist_shader
	var wind := FxLibrary.wind_ribbon()
	if wind != null:
		mat.set_shader_parameter("foam_map", wind)
	mat.set_shader_parameter("phase", phase)
	mat.set_shader_parameter("alpha_scale", 0.28)
	mat.set_shader_parameter("motion", 1.0)
	return mat


func step_mist(delta: float, reduced_motion := false) -> void:
	if reduced_motion:
		for row in mist_veils:
			var n: MeshInstance3D = row["node"]
			if is_instance_valid(n):
				n.position = row["base"]
			var m = row["mat"]
			if m is ShaderMaterial:
				(m as ShaderMaterial).set_shader_parameter("motion", 0.0)
		return
	_mist_clock += delta
	for row in mist_veils:
		var n: MeshInstance3D = row["node"]
		if not is_instance_valid(n):
			continue
		var phase: float = float(row["phase"])
		var drift := sin(_mist_clock * 0.9 + phase) * 1.4
		var rise := (0.5 + 0.5 * sin(_mist_clock * 1.3 + phase * 0.7)) * 0.65
		n.position = (row["base"] as Vector3) + (row["dir"] as Vector3) * drift + Vector3.UP * rise
		var m = row["mat"]
		var a := 0.24 + 0.12 * (0.5 + 0.5 * cos(_mist_clock * 1.1 + phase))
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("motion", 1.0)
			(m as ShaderMaterial).set_shader_parameter("alpha_scale", a)
		elif m is StandardMaterial3D:
			(m as StandardMaterial3D).albedo_color.a = a


func _landmark_place() -> Dictionary:
	for spot in Specs.places_for_park(map_id):
		if String(spot.get("landmark", "")) == landmark_kind and landmark_kind != "":
			return spot
	return {}


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = SEEK_EVERY
	prepare_landmark()


func prepare_landmark() -> void:
	if not is_instance_valid(_rows):
		_rows = stage_root.get_node_or_null("ParkRows") if is_instance_valid(stage_root) else null
		if _rows == null:
			return
	var landmark = _rows.get("landmark")
	if landmark is Node3D and is_instance_valid(landmark):
		set_process(false)
		stand_on_landmark(landmark)
	elif int(_rows.get("phase")) == PLACER_READY:
		set_process(false)


func stand_on_landmark(landmark: Node3D) -> Node3D:
	var spot := _landmark_place()
	if spot.is_empty():
		return null
	var local: Vector3 = spot["local"]
	var nodes: Array = spot.get("nodes", [])
	var found := nodes.map(func(n): return landmark.get_node_or_null(String(n))).filter(func(n): return n is Node3D)
	if not nodes.is_empty() and found.size() == nodes.size():
		local = Vector3.ZERO
		for n: Node3D in found:
			local += n.position
		local /= float(found.size())
	var a := Anchor.make(String(spot["set"]))
	a.position = local + (spot["offset"] as Vector3)
	landmark.add_child(a)
	var rig = landmark.get_node_or_null("DamRig")
	if rig != null:
		rig.bind_curtain(a)
	placed.append(a)
	return a
