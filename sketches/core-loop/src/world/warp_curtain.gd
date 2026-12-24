extends Node3D

# Loom curtain of loose warp threads: one gateway of weathered ash posts and crossbar bound with
# tarred hemp bands, hung with 40 thin round pale undyed hemp strands.
# - Threads have zero collision and zero effect on the ball's speed or direction.
# - Posts carry solid smashable colliders. Breaking either post drops BOTH that post and the
#   crossbar flat beside the road (outside x = -6..6) within 1 s, threads draped limp over the
#   edge, leaving zero obstacle across the road.
# - Plays existing soft airy brush sound `res://assets/audio/baked_sfx/near_whoosh.wav` from the
#   touched threads on pass, louder and brisker with speed.

signal post_broken(side: int, at: Vector3)
signal threads_brushed(speed: float, at: Vector3)

const SHADER := preload("res://assets/materials/highdraft/warp_curtain.gdshader")
const AppShell := preload("res://src/core/app_shell.gd")
const ASH_SPAR_ALBEDO := preload("res://assets/textures/pbr/w3_ash_spar_albedo.png")
const ASH_SPAR_NORMAL := preload("res://assets/textures/pbr/w3_ash_spar_normal.png")
const ASH_SPAR_ROUGH := preload("res://assets/textures/pbr/w3_ash_spar_roughness.png")
const ASH_BEAM_ALBEDO := preload("res://assets/textures/pbr/w3_ash_beam_albedo.png")
const ASH_BEAM_NORMAL := preload("res://assets/textures/pbr/w3_ash_beam_normal.png")
const ASH_BEAM_ROUGH := preload("res://assets/textures/pbr/w3_ash_beam_roughness.png")
const ROPE_ALBEDO := preload("res://assets/textures/pbr/w3_tarred_rope_albedo.png")
const ROPE_NORMAL := preload("res://assets/textures/pbr/w3_tarred_rope_normal.png")
const ROPE_ROUGH := preload("res://assets/textures/pbr/w3_tarred_rope_roughness.png")
const BRUSH_SFX := preload("res://assets/audio/baked_sfx/near_whoosh.wav")
const BRUSH_SFX_PATH := "res://assets/audio/baked_sfx/near_whoosh.wav"

const CLEAR_OPENING_M := 8.8
const POST_SIZE_M := Vector3(0.50, 6.50, 0.50)
const POST_HALF_SPAN_M := (CLEAR_OPENING_M + POST_SIZE_M.x) * 0.5
const BAR_HEIGHT_M := 6.0
const BAR_SIZE_M := Vector3(CLEAR_OPENING_M + POST_SIZE_M.x * 2.0 + 0.8, 0.34, 0.36)
const STRAND_COUNT := 40
const STRAND_RADIUS_M := 0.015
const STRAND_SPAN_M := CLEAR_OPENING_M - 0.35
const STRAND_MIN_LEN_M := 4.95
const STRAND_MAX_LEN_M := 5.65
const STRAND_SEGS := 20
const STRAND_SIDES := 6
const BALL_RADIUS_M := 1.05
# Within 1 s, broken post and crossbar lie flat beside the road outside x = -6..6.
const FALL_S := 0.78
const FALL_POST_X_M := 6.65
const FALL_BAR_X_M := 7.35
const FALL_BAR_Z_M := 5.6
const PULSE_LIFE_S := 2.60
const CROSS_BAND_Z_M := 1.15
const SEEN_M := 340.0

# Pale raw undyed hemp (clearly lighter than ash wood, greyer/darker than cream).
const HEMP_PALETTE := [
	Color(0.66, 0.61, 0.51),
	Color(0.61, 0.56, 0.46),
	Color(0.56, 0.51, 0.42),
	Color(0.64, 0.59, 0.49),
]
const ASH_TINT := Color(0.95, 0.92, 0.87)
const ROPE_TINT := Color(0.82, 0.78, 0.72)

var _origin := Vector3.ZERO
var _yaw := 0.0
var _with_colliders := true
var _standing := true
var _fall_side := -1.0
var _fall_dir := 1.0
var _post_up := {-1: true, 1: true}
# How far each post is on its way down, 0 to 1, and which way along the road it goes.
var _post_fall := {-1: 0.0, 1: 0.0}
var _post_dir := {-1: 1.0, 1: 1.0}
var _post_nodes := {}
var _post_bodies := {}
var _bar_node: Node3D
var _threads: MultiMeshInstance3D
var _mat: ShaderMaterial
var _brush: AudioStreamPlayer3D
var _time := 0.0
var _fall_t := 0.0
var _last_ball_z := 999.0
var _pulses: Array[Vector4] = [Vector4(0.0, -1.0, 1.0, 0.0), Vector4(0.0, -1.0, 1.0, 0.0)]
var _pulse_slot := 0
var _last_step_usec := 0
var _brush_count := 0
var _last_brush_db := -80.0
var _built := false


func setup(origin: Vector3, yaw_rad: float = 0.0, with_post_colliders: bool = true) -> void:
	_origin = origin
	_yaw = yaw_rad
	_with_colliders = with_post_colliders
	global_position = _origin
	rotation = Vector3(0.0, _yaw, 0.0)
	if not _built:
		_build()
	reset()


func clear_opening_m() -> float:
	return CLEAR_OPENING_M


func strand_count() -> int:
	return STRAND_COUNT


func is_standing() -> bool:
	return _standing


func has_thread_collider() -> bool:
	return false


func brush_sound_path() -> String:
	return BRUSH_SFX_PATH


func brush_count() -> int:
	return _brush_count


func last_brush_db() -> float:
	return _last_brush_db


func post_collider_count() -> int:
	var n := 0
	for side: int in [-1, 1]:
		if _post_bodies.has(side) and is_instance_valid(_post_bodies[side]):
			var body := _post_bodies[side] as StaticBody3D
			if body.collision_layer != 0:
				n += 1
	return n


func fallen_bounds_local() -> Dictionary:
	# Returns local X bounds (min_x, max_x) and max_y of the broken post and crossbar.
	var s := -1 if _fall_side < 0.0 else 1
	var pn := _post_nodes.get(s) as Node3D
	var p_min_x := 0.0
	var p_max_x := 0.0
	var p_max_y := 0.0
	if pn != null:
		var aabb := _node_local_aabb(pn)
		p_min_x = aabb.position.x
		p_max_x = aabb.end.x
		p_max_y = aabb.end.y
	var b_min_x := 0.0
	var b_max_x := 0.0
	var b_max_y := 0.0
	if _bar_node != null:
		var baabb := _node_local_aabb(_bar_node)
		b_min_x = baabb.position.x
		b_max_x = baabb.end.x
		b_max_y = baabb.end.y
	return {
		"post_min_x": p_min_x, "post_max_x": p_max_x, "post_max_y": p_max_y,
		"bar_min_x": b_min_x, "bar_max_x": b_max_x, "bar_max_y": b_max_y,
	}


func last_step_usec() -> int:
	return _last_step_usec


func reset() -> void:
	_standing = true
	_fall_t = 0.0
	_fall_side = -1.0
	_fall_dir = 1.0
	_time = 0.0
	_last_ball_z = 999.0
	_brush_count = 0
	_last_brush_db = -80.0
	_pulses = [Vector4(0.0, -1.0, 1.0, 0.0), Vector4(0.0, -1.0, 1.0, 0.0)]
	_pulse_slot = 0
	for side: int in [-1, 1]:
		_post_up[side] = true
		_post_fall[side] = 0.0
		var pn := _post_nodes.get(side) as Node3D
		if pn != null:
			pn.position = Vector3(float(side) * POST_HALF_SPAN_M, 0.0, 0.0)
			pn.rotation = Vector3.ZERO
			pn.visible = true
		var body := _post_bodies.get(side) as StaticBody3D
		if body != null:
			body.collision_layer = 1 if _with_colliders else 0
	if _bar_node != null:
		_bar_node.position = Vector3(0.0, BAR_HEIGHT_M, 0.0)
		_bar_node.rotation = Vector3.ZERO
	if _threads != null:
		_threads.position = Vector3(0.0, BAR_HEIGHT_M - BAR_SIZE_M.y * 0.45, 0.0)
	if _mat != null:
		_mat.set_shader_parameter("u_fall", 0.0)
		_mat.set_shader_parameter("u_pulse0", _pulses[0])
		_mat.set_shader_parameter("u_pulse1", _pulses[1])
		_mat.set_shader_parameter("u_ball_local", Vector3(0.0, -100.0, -100.0))


func break_post(side: int, going: Vector3 = Vector3.BACK) -> void:
	var s := -1 if side < 0 else 1
	if not bool(_post_up.get(s, false)):
		return
	_post_up[s] = false
	var body := _post_bodies.get(s) as StaticBody3D
	if body != null:
		body.collision_layer = 0
	var local_going := global_transform.basis.inverse() * going
	_post_dir[s] = -1.0 if local_going.z < 0.0 else 1.0
	_post_fall[s] = 0.001
	if _standing:
		_fall_side = float(s)
		_fall_dir = _post_dir[s]
		_fall_t = 0.001
		_standing = false
		if _mat != null:
			_mat.set_shader_parameter("u_fall_side", _fall_side)
			_mat.set_shader_parameter("u_fall_dir", _fall_dir)
			_mat.set_shader_parameter("u_fall_bar_x", _fall_side * FALL_BAR_X_M)
			_mat.set_shader_parameter("u_fall_bar_z", _fall_dir * FALL_BAR_Z_M)
	post_broken.emit(s, to_global(Vector3(float(s) * POST_HALF_SPAN_M, 1.0, 0.0)))


func step(delta: float, ball_pos: Vector3, ball_vel: Vector3, cam_pos: Vector3) -> void:
	var t0 := Time.get_ticks_usec()
	_time += delta
	var inv := global_transform.basis.inverse()
	var ball_local := inv * (ball_pos - global_position)
	var vel_local := inv * ball_vel
	var cam_local := inv * (cam_pos - global_position)
	var bar_y := _threads.position.y if _threads != null else BAR_HEIGHT_M - BAR_SIZE_M.y * 0.45
	ball_local.y -= bar_y
	cam_local.y -= bar_y

	# Detect crossing through the curtain plane: trigger speed-scaled wake + soft rope brush SFX.
	var in_opening := absf(ball_local.x) < POST_HALF_SPAN_M + 0.35 and ball_local.y < 1.2 and ball_local.y > -BAR_HEIGHT_M - 1.0
	if _standing and in_opening:
		var crossed := (_last_ball_z < 0.0 and ball_local.z >= 0.0) or (_last_ball_z > 0.0 and ball_local.z <= 0.0)
		var entered := absf(_last_ball_z) >= CROSS_BAND_Z_M and absf(ball_local.z) < CROSS_BAND_Z_M
		if (crossed or entered) and absf(vel_local.z) > 1.0:
			var speed := ball_vel.length()
			var speed_norm := clampf(speed / 30.0, 0.25, 1.35)
			var dir_z := 1.0 if vel_local.z >= 0.0 else -1.0
			_pulses[_pulse_slot] = Vector4(ball_local.x, 0.0, dir_z, speed_norm)
			_pulse_slot = (_pulse_slot + 1) % _pulses.size()
			_play_brush(ball_local.x, speed)
	_last_ball_z = ball_local.z

	for i in _pulses.size():
		if _pulses[i].y >= 0.0:
			var next_age := _pulses[i].y + delta
			_pulses[i].y = next_age if next_age <= PULSE_LIFE_S else -1.0

	if _mat != null:
		_mat.set_shader_parameter("u_time", _time)
		_mat.set_shader_parameter("u_ball_local", ball_local)
		_mat.set_shader_parameter("u_ball_vel_local", vel_local)
		_mat.set_shader_parameter("u_cam_local", cam_local)
		_mat.set_shader_parameter("u_pulse0", _pulses[0])
		_mat.set_shader_parameter("u_pulse1", _pulses[1])

	for side: int in [-1, 1]:
		if _post_fall[side] > 0.0 and _post_fall[side] < 1.0:
			_post_fall[side] = minf(_post_fall[side] + delta / FALL_S, 1.0)
			_lay_post(side)
	if not _standing and _fall_t < 1.0:
		_fall_t = minf(_fall_t + delta / FALL_S, 1.0)
		var f := _fall_t * _fall_t * (3.0 - 2.0 * _fall_t)
		if _bar_node != null:
			# Crossbar drops and swings outward to rest lengthwise beside the fallen post (outside x = -6..6).
			_bar_node.position = Vector3(
				lerpf(0.0, _fall_side * FALL_BAR_X_M, f),
				lerpf(BAR_HEIGHT_M, BAR_SIZE_M.y * 0.5, f),
				lerpf(0.0, _fall_dir * FALL_BAR_Z_M, f)
			)
			_bar_node.rotation = Vector3(0.0, PI * 0.5 * f * _fall_side * _fall_dir, 0.0)
		if _mat != null:
			_mat.set_shader_parameter("u_fall", _fall_t)

	_last_step_usec = Time.get_ticks_usec() - t0


# A broken post swings outward and lies flat beside the road (outside x = -6..6).
func _lay_post(side: int) -> void:
	var post := _post_nodes.get(side) as Node3D
	if post == null:
		return
	var fall: float = _post_fall[side]
	var dir: float = _post_dir[side]
	var f := fall * fall * (3.0 - 2.0 * fall)
	post.position = Vector3(lerpf(side * POST_HALF_SPAN_M, side * FALL_POST_X_M, f), POST_SIZE_M.x * 0.5 * f, dir * 0.35 * f)
	post.rotation = Vector3(dir * PI * 0.5 * f, 0.0, 0.0)


func _play_brush(local_x: float, speed: float) -> void:
	var k := clampf((speed - 6.0) / 26.0, 0.0, 1.0)
	var db := lerpf(-18.0, -4.5, k)
	_brush_count += 1
	_last_brush_db = db
	var at := to_global(Vector3(local_x, 2.2, 0.0))
	if _brush != null and is_inside_tree():
		_brush.position = Vector3(local_x, 2.2, 0.0)
		_brush.volume_db = db
		_brush.pitch_scale = lerpf(0.86, 1.18, k)
		if not AppShell.headless():
			_brush.play()
	threads_brushed.emit(speed, at)


func _node_local_aabb(node: Node3D) -> AABB:
	var combined := AABB()
	var first := true
	var self_inv := global_transform.affine_inverse()
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var rel_xf := self_inv * mi.global_transform
		var local_box := mi.mesh.get_aabb()
		for corner_i in 8:
			var pt := rel_xf * local_box.get_endpoint(corner_i)
			if first:
				combined = AABB(pt, Vector3.ZERO)
				first = false
			else:
				combined = combined.expand(pt)
	return combined


func _build() -> void:
	_built = true
	# Match World 3 loom frame materials: ash spar posts, ash beam bar, tarred rope bands.
	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_texture = ASH_SPAR_ALBEDO
	post_mat.normal_enabled = true
	post_mat.normal_texture = ASH_SPAR_NORMAL
	post_mat.roughness_texture = ASH_SPAR_ROUGH
	post_mat.albedo_color = ASH_TINT
	post_mat.uv1_scale = Vector3(1.0, 2.4, 1.0)
	post_mat.uv1_triplanar = true

	var bar_mat := StandardMaterial3D.new()
	bar_mat.albedo_texture = ASH_BEAM_ALBEDO
	bar_mat.normal_enabled = true
	bar_mat.normal_texture = ASH_BEAM_NORMAL
	bar_mat.roughness_texture = ASH_BEAM_ROUGH
	bar_mat.albedo_color = ASH_TINT
	bar_mat.uv1_scale = Vector3(0.45, 0.45, 0.45)
	bar_mat.uv1_triplanar = true

	var rope_mat := StandardMaterial3D.new()
	rope_mat.albedo_texture = ROPE_ALBEDO
	rope_mat.normal_enabled = true
	rope_mat.normal_texture = ROPE_NORMAL
	rope_mat.roughness_texture = ROPE_ROUGH
	rope_mat.albedo_color = ROPE_TINT
	rope_mat.uv1_scale = Vector3(2.5, 2.5, 2.5)
	rope_mat.uv1_triplanar = true

	for side: int in [-1, 1]:
		var post := Node3D.new()
		post.name = "PostL" if side < 0 else "PostR"
		post.position = Vector3(float(side) * POST_HALF_SPAN_M, 0.0, 0.0)
		var timber := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = POST_SIZE_M
		timber.mesh = box
		timber.material_override = post_mat
		timber.position = Vector3(0.0, POST_SIZE_M.y * 0.5, 0.0)
		timber.visibility_range_end = SEEN_M
		post.add_child(timber)
		# Tarred rope lashing bands matching the loom frames beside it.
		for band_y: float in [0.65, 5.65, 5.95]:
			var band := MeshInstance3D.new()
			var rbox := BoxMesh.new()
			rbox.size = Vector3(POST_SIZE_M.x + 0.09, 0.16, POST_SIZE_M.z + 0.09)
			band.mesh = rbox
			band.material_override = rope_mat
			band.position = Vector3(0.0, band_y, 0.0)
			band.visibility_range_end = SEEN_M
			post.add_child(band)
		add_child(post)
		_post_nodes[side] = post

		var body := StaticBody3D.new()
		body.name = "PostColL" if side < 0 else "PostColR"
		body.position = Vector3(float(side) * POST_HALF_SPAN_M, POST_SIZE_M.y * 0.5, 0.0)
		body.collision_layer = 1 if _with_colliders else 0
		body.collision_mask = 0
		body.set_meta("warp_curtain_post", true)
		body.set_meta("warp_curtain_side", side)
		var shape := CollisionShape3D.new()
		var cs := BoxShape3D.new()
		cs.size = POST_SIZE_M
		shape.shape = cs
		body.add_child(shape)
		add_child(body)
		_post_bodies[side] = body

	_bar_node = Node3D.new()
	_bar_node.name = "Crossbar"
	_bar_node.position = Vector3(0.0, BAR_HEIGHT_M, 0.0)
	var bar_mesh := MeshInstance3D.new()
	var bbox := BoxMesh.new()
	bbox.size = BAR_SIZE_M
	bar_mesh.mesh = bbox
	bar_mesh.material_override = bar_mat
	bar_mesh.visibility_range_end = SEEN_M
	_bar_node.add_child(bar_mesh)
	# Tarred rope wraps over each post joint.
	for side: int in [-1, 1]:
		for dx: float in [-0.24, 0.0, 0.24]:
			var lash := MeshInstance3D.new()
			var lbox := BoxMesh.new()
			lbox.size = Vector3(0.11, BAR_SIZE_M.y + 0.09, BAR_SIZE_M.z + 0.09)
			lash.mesh = lbox
			lash.material_override = rope_mat
			lash.position = Vector3(float(side) * POST_HALF_SPAN_M + dx, 0.0, 0.0)
			lash.visibility_range_end = SEEN_M
			_bar_node.add_child(lash)
	add_child(_bar_node)

	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("u_ball_radius", BALL_RADIUS_M)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _build_strand_mesh()
	mm.instance_count = STRAND_COUNT
	var rng := RandomNumberGenerator.new()
	rng.seed = 360048
	for i in STRAND_COUNT:
		var u := float(i) / float(STRAND_COUNT - 1) - 0.5
		var sx := u * STRAND_SPAN_M + rng.randf_range(-0.02, 0.02)
		var slen := rng.randf_range(STRAND_MIN_LEN_M, STRAND_MAX_LEN_M)
		var phase := rng.randf_range(0.0, TAU)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(sx, 0.0, 0.0)))
		mm.set_instance_color(i, HEMP_PALETTE[i % HEMP_PALETTE.size()])
		mm.set_instance_custom_data(i, Color(sx, slen, phase, 0.0))

	_threads = MultiMeshInstance3D.new()
	_threads.name = "WarpThreads"
	_threads.multimesh = mm
	_threads.material_override = _mat
	_threads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_threads.visibility_range_end = SEEN_M
	_threads.extra_cull_margin = 12.0
	_threads.position = Vector3(0.0, BAR_HEIGHT_M - BAR_SIZE_M.y * 0.45, 0.0)
	add_child(_threads)

	_brush = AudioStreamPlayer3D.new()
	_brush.name = "RopeBrush"
	_brush.stream = BRUSH_SFX
	_brush.unit_size = 10.0
	_brush.max_distance = 45.0
	_brush.bus = &"SFX"
	add_child(_brush)


static func _build_strand_mesh() -> ArrayMesh:
	# Smooth 6-sided round hemp cord, 20 vertical segments so close bends never show corners.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in STRAND_SEGS:
		var y0 := -float(k) / float(STRAND_SEGS)
		var y1 := -float(k + 1) / float(STRAND_SEGS)
		for s in STRAND_SIDES:
			var a0 := TAU * float(s) / float(STRAND_SIDES)
			var a1 := TAU * float(s + 1) / float(STRAND_SIDES)
			var n0 := Vector3(cos(a0), 0.0, sin(a0))
			var n1 := Vector3(cos(a1), 0.0, sin(a1))
			var p00 := Vector3(n0.x * STRAND_RADIUS_M, y0, n0.z * STRAND_RADIUS_M)
			var p10 := Vector3(n1.x * STRAND_RADIUS_M, y0, n1.z * STRAND_RADIUS_M)
			var p11 := Vector3(n1.x * STRAND_RADIUS_M, y1, n1.z * STRAND_RADIUS_M)
			var p01 := Vector3(n0.x * STRAND_RADIUS_M, y1, n0.z * STRAND_RADIUS_M)
			st.set_normal(n0)
			st.add_vertex(p00)
			st.set_normal(n1)
			st.add_vertex(p10)
			st.set_normal(n1)
			st.add_vertex(p11)
			st.set_normal(n0)
			st.add_vertex(p00)
			st.set_normal(n1)
			st.add_vertex(p11)
			st.set_normal(n0)
			st.add_vertex(p01)
	return st.commit()
