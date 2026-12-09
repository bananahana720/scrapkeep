extends Node3D


const Palette := preload("res://src/core/palette.gd")
const RubbleFall := preload("res://src/world/events/rubble_fall.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const _EROSION_ATLAS := preload("res://assets/textures/fx/nb3_fx_erosion_atlas.png")
const _RADIAL_MASKS := preload("res://assets/textures/fx/nb3_fx_radial_masks.png")

const RADIUS_M := 4.5
const WARN_S := 1.2
const DAMAGE := 6
const GAP_S := 4.0
const MAX_LIVE := 1
const LIFT_MPS := 6.0

var world
var active := false
var falls_started := 0
var balls_hit := 0
var last_at := Vector3.INF
var _seen := {}
var _live: Array = []
var _plume_materials: Array[ShaderMaterial] = []
var _plume_shader: Shader
var _since_last := INF


static func reset_for_tests() -> void:
	CraftPropMeshes.reset_for_tests()


func setup(world_ref) -> void:
	world = world_ref
	name = "CaveIns"
	add_to_group("world_telegraphs")
	var map = world.terrain.map()
	if not "park" in map or map.park.is_empty():
		return
	for home in map.park.get("home_rows", []):
		if String(home.get("enemy", "")) == "burrower":
			active = true


func telegraphs(ball: Vector3) -> Array:
	var out: Array = []
	for fall in _live:
		if is_instance_valid(fall) and fall.hazard != null and is_instance_valid(fall.hazard):
			out.append({"id": fall.hazard.get_instance_id(), "cause": "cave_in", "covers": fall.hazard.contains(ball)})
	return out


func handle(_action: String, _row: Dictionary, _ctx: Dictionary) -> void:
	pass


func _physics_process(delta: float) -> void:
	var motion := 0.0 if MotionPrefs.reduced_motion else 1.0
	for mat in _plume_materials:
		if mat != null:
			mat.set_shader_parameter("motion", motion)
	if not active or world == null or not is_inside_tree():
		return
	_since_last += delta
	_live = _live.filter(func(fall) -> bool: return is_instance_valid(fall))
	for burrower in get_tree().get_nodes_in_group("enemy"):
		if String(burrower.get("kind")) != "burrower":
			continue
		if burrower.has_method("is_dead") and burrower.is_dead():
			continue
		if _surfaced(burrower):
			surface_at(burrower.global_position)


func _surfaced(burrower) -> bool:
	var id: int = burrower.get_instance_id()
	var now := {"bursts": int(burrower.get("bursts") if burrower.get("bursts") != null else 0),
		"hidden": bool(burrower.get("hidden") if burrower.get("hidden") != null else true)}
	var was: Dictionary = _seen.get(id, now)
	_seen[id] = now
	return now.bursts > was.bursts or (was.hidden and not now.hidden)


func surface_at(at: Vector3) -> Node3D:
	if _live.size() >= MAX_LIVE or _since_last < GAP_S:
		return null
	var player = world.ctx.player if "ctx" in world and world.ctx != null else null
	var ground_y: float = world.terrain.height(at.x, at.z)
	var fall = RubbleFall.new()
	fall.configure("cave_in_%d" % falls_started, Vector3(at.x, ground_y, at.z), RADIUS_M, WARN_S, world.terrain, player,
		Callable(self, "_hit_ball"), 0.0, _debris(Vector3(at.x, ground_y + 9.0, at.z)))
	fall.voice = "clank"
	fall.warn_sound = "cave_in_rumble"
	fall.land_sound = "cave_in_debris"
	add_child(fall)
	_live.append(fall)
	_since_last = 0.0
	falls_started += 1
	last_at = at
	return fall


func _debris(at: Vector3) -> Node3D:
	var debris := Node3D.new()
	debris.name = "CaveInDebris"

	var rock_dark := CraftPropMeshes.weathered_material(Palette.SANDSTONE.darkened(0.45), 0.9, 0.06, 0.0, "cavein_rock_dark")
	var rock_mid := CraftPropMeshes.weathered_material(Palette.SANDSTONE.darkened(0.32), 0.88, 0.05, 0.0, "cavein_rock_mid")
	var slag_mat := CraftPropMeshes.weathered_material(Palette.CHARCOAL.lightened(0.14), 0.78, 0.32, 0.0, "cavein_slag")

	var specs := [
		{"pos": Vector3(0.0, 0.15, 0.0), "rad": Vector3(1.65, 0.95, 1.45), "rot": Vector3(0.2, 0.7, -0.15), "seed": 13, "mat": rock_dark},
		{"pos": Vector3(-1.45, -0.1, 0.85), "rad": Vector3(1.15, 0.78, 1.05), "rot": Vector3(-0.35, 1.4, 0.25), "seed": 29, "mat": rock_mid},
		{"pos": Vector3(1.5, 0.05, -0.65), "rad": Vector3(1.25, 0.82, 0.95), "rot": Vector3(0.45, -0.8, 0.3), "seed": 47, "mat": rock_dark},
		{"pos": Vector3(0.65, -0.18, 1.45), "rad": Vector3(0.95, 0.65, 1.1), "rot": Vector3(0.15, 2.2, -0.4), "seed": 61, "mat": rock_mid},
		{"pos": Vector3(-0.95, 0.22, -1.35), "rad": Vector3(1.05, 0.7, 0.9), "rot": Vector3(-0.5, 0.3, 0.6), "seed": 79, "mat": slag_mat},
		{"pos": Vector3(2.05, -0.25, 0.75), "rad": Vector3(0.75, 0.52, 0.72), "rot": Vector3(0.7, 1.1, -0.2), "seed": 97, "mat": rock_dark},
		{"pos": Vector3(-2.0, -0.22, -0.45), "rad": Vector3(0.78, 0.55, 0.68), "rot": Vector3(-0.2, 2.7, 0.5), "seed": 113, "mat": rock_mid},
		{"pos": Vector3(0.1, 0.55, -0.25), "rad": Vector3(0.88, 0.58, 0.82), "rot": Vector3(0.35, -1.6, 0.1), "seed": 131, "mat": slag_mat},
	]
	for i in specs.size():
		var s: Dictionary = specs[i]
		var chunk := MeshInstance3D.new()
		chunk.name = "RubbleChunk_%d" % i
		chunk.mesh = _rubble_chunk_mesh(s.rad, s.seed)
		chunk.material_override = s.mat
		chunk.position = s.pos
		chunk.rotation = s.rot
		chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		debris.add_child(chunk)

	var rebar := MeshInstance3D.new()
	rebar.name = "RubbleRebar"
	rebar.mesh = _rebar_cluster_mesh()
	rebar.material_override = CraftPropMeshes.weathered_material(Palette.RUST.darkened(0.25), 0.72, 0.48, 0.0, "cavein_rebar")
	rebar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	debris.add_child(rebar)

	var plume := MeshInstance3D.new()
	plume.name = "WarningDustPlume"
	plume.mesh = _dust_plume_mesh(RADIUS_M * 0.92, 4.4)
	var plume_mat := _make_plume_material()
	plume.material_override = plume_mat
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plume.position = Vector3(0.0, -0.45, 0.0)
	debris.add_child(plume)
	_plume_materials.append(plume_mat)

	debris.position = at
	return debris


func _hit_ball() -> void:
	balls_hit += 1
	if world == null or not "ctx" in world or world.ctx == null or world.ctx.run == null:
		return
	var player = world.ctx.player
	var ball: Vector3 = player.ball_position()
	var taken: int = world.ctx.run.lose_scrap(DAMAGE, ball, "cave_in")
	if taken < DAMAGE:
		var velocity: Vector3 = player.state.velocity
		velocity.y = maxf(velocity.y, LIFT_MPS)
		player.set_velocity_now(velocity, "cave_in")


func release() -> void:
	for fall in _live:
		if is_instance_valid(fall):
			fall.free()
	_live.clear()
	_plume_materials.clear()
	_seen.clear()
	world = null
	active = false


static func _rubble_chunk_mesh(radii: Vector3, seed_val: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var phi := (1.0 + sqrt(5.0)) * 0.5
	var base_verts: Array[Vector3] = [
		Vector3(-1, phi, 0), Vector3(1, phi, 0), Vector3(-1, -phi, 0), Vector3(1, -phi, 0),
		Vector3(0, -1, phi), Vector3(0, 1, phi), Vector3(0, -1, -phi), Vector3(0, 1, -phi),
		Vector3(phi, 0, -1), Vector3(phi, 0, 1), Vector3(-phi, 0, -1), Vector3(-phi, 0, 1),
	]
	var verts: Array[Vector3] = []
	for i in base_verts.size():
		var dir := base_verts[i].normalized()
		var jitter := 0.72 + 0.46 * (0.5 + 0.5 * sin(float(i * 19 + seed_val) * 2.13))
		verts.append(Vector3(dir.x * radii.x * jitter, dir.y * radii.y * jitter, dir.z * radii.z * jitter))
	var faces := [
		[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11],
		[1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
		[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1],
	]
	for f in faces:
		_add_faceted_tri(st, verts[f[0]], verts[f[1]], verts[f[2]])
	st.generate_tangents()
	return st.commit()


static func _rebar_cluster_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var xf_a := Transform3D(Basis(Vector3(0.4, 0.6, 0.7).normalized(), 0.75), Vector3(0.75, 0.25, 0.35))
	CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 0.08, 0.08, 2.9, 6, 0.01, 0.5, xf_a)
	var xf_b := Transform3D(Basis(Vector3(-0.6, 0.3, 0.5).normalized(), 0.9), Vector3(-0.85, 0.15, -0.45))
	CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 0.07, 0.07, 2.5, 6, 0.01, 0.5, xf_b)
	st.generate_tangents()
	return st.commit()


static func _dust_plume_mesh(radius: float, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 18
	var rings := 4
	for ring in rings:
		var v0 := float(ring) / float(rings)
		var v1 := float(ring + 1) / float(rings)
		var r0 := lerpf(radius * 0.56, radius * 1.15, v0)
		var r1 := lerpf(radius * 0.56, radius * 1.15, v1)
		var y0 := lerpf(-height * 0.45, height * 0.92, v0)
		var y1 := lerpf(-height * 0.45, height * 0.92, v1)
		for s in segs:
			var u0 := float(s) / float(segs)
			var u1 := float(s + 1) / float(segs)
			var a0 := u0 * TAU
			var a1 := u1 * TAU
			var w0 := 1.0 + 0.14 * sin(a0 * 5.0 + v0 * 3.0)
			var w1 := 1.0 + 0.14 * sin(a1 * 5.0 + v0 * 3.0)
			var w2 := 1.0 + 0.14 * sin(a1 * 5.0 + v1 * 3.0)
			var w3 := 1.0 + 0.14 * sin(a0 * 5.0 + v1 * 3.0)
			var p0 := Vector3(cos(a0) * r0 * w0, y0, sin(a0) * r0 * w0)
			var p1 := Vector3(cos(a1) * r0 * w1, y0, sin(a1) * r0 * w1)
			var p2 := Vector3(cos(a1) * r1 * w2, y1, sin(a1) * r1 * w2)
			var p3 := Vector3(cos(a0) * r1 * w3, y1, sin(a0) * r1 * w3)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p0)
			st.set_uv(Vector2(u1, v0))
			st.add_vertex(p1)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p2)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(p0)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(p2)
			st.set_uv(Vector2(u0, v1))
			st.add_vertex(p3)
	st.generate_normals()
	return st.commit()


func _make_plume_material() -> ShaderMaterial:
	if _plume_shader == null:
		_plume_shader = Shader.new()
		_plume_shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never;
uniform sampler2D erosion_map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D radial_map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 dust_hi : source_color = vec3(0.88, 0.72, 0.46);
uniform vec3 dust_mid : source_color = vec3(0.62, 0.48, 0.34);
uniform vec3 dust_shadow : source_color = vec3(0.28, 0.20, 0.15);
uniform vec3 ink_col : source_color = vec3(0.11, 0.08, 0.06);
uniform float motion = 1.0;

void fragment() {
	float t = TIME * 0.48 * motion;
	float billow = texture(erosion_map, vec2(UV.x * 2.4 + t * 0.22, UV.y * 1.35 - t * 0.55)).r;
	float puffs = texture(radial_map, vec2(fract(UV.x * 3.0), fract(UV.y * 1.6 - t * 0.45))).r;
	float crown_wave = 0.72 + 0.26 * sin(UV.x * 18.8495 + t * 1.2) * (0.5 + 0.5 * puffs);
	float edge_y = smoothstep(0.0, 0.14, UV.y) * (1.0 - smoothstep(crown_wave - 0.16, crown_wave, UV.y));
	float field = (billow * 0.58 + puffs * 0.52) * edge_y;
	float aa = max(fwidth(field), 0.015);
	float cut = 0.22;
	if (field < cut) {
		discard;
	}
	float band = field - cut;
	float hi_t = smoothstep(0.22 - aa, 0.34 + aa, band);
	float mid_t = smoothstep(0.09 - aa, 0.18 + aa, band);
	float rim_ink = 1.0 - smoothstep(0.0, max(0.095, aa * 1.5), band);
	vec3 col = mix(dust_shadow, dust_mid, mid_t);
	col = mix(col, dust_hi, hi_t * (0.45 + 0.55 * UV.y));
	col = mix(col, ink_col, rim_ink * 0.94);
	ALBEDO = col;
	ALPHA = clamp(smoothstep(0.0, 0.06 + aa, band) * 0.92, 0.0, 0.94);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _plume_shader
	mat.set_shader_parameter("erosion_map", _EROSION_ATLAS)
	mat.set_shader_parameter("radial_map", _RADIAL_MASKS)
	mat.set_shader_parameter("dust_hi", Palette.SANDSTONE.lerp(Palette.SAND, 0.35))
	mat.set_shader_parameter("dust_mid", Palette.SANDSTONE.darkened(0.24))
	mat.set_shader_parameter("motion", 0.0 if MotionPrefs.reduced_motion else 1.0)
	return mat


static func _add_faceted_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (c - a).cross(b - a).normalized()
	if n.length_squared() < 0.0001:
		return
	if n.dot(a + b + c) < 0.0:
		n = -n
	var p1 := b
	var p2 := c
	if (p1 - a).cross(p2 - a).dot(n) > 0.0:
		var tmp := p1
		p1 = p2
		p2 = tmp
	for v in [a, p1, p2]:
		st.set_normal(n)
		st.set_uv(Vector2(v.x + v.z, v.y) * 0.35)
		st.add_vertex(v)
