extends Node3D

# Loom curtain of loose warp threads: one gateway of weathered ash posts and a high crossbar
# hung with thin raw undyed hemp strands. Threads have zero collision and zero effect on the
# ball's speed or direction; posts carry solid smashable colliders so a ball never passes
# through a solid-looking post. Breaking either post drops the crossbar and threads to the deck.

signal post_broken(side: int, at: Vector3)

const SHADER := preload("res://assets/materials/highdraft/warp_curtain.gdshader")
const ASH_ALBEDO := preload("res://assets/textures/pbr/w3_ash_beam_albedo.png")
const ASH_NORMAL := preload("res://assets/textures/pbr/w3_ash_beam_normal.png")
const ASH_ROUGH := preload("res://assets/textures/pbr/w3_ash_beam_roughness.png")
const IRON_ALBEDO := preload("res://assets/textures/pbr/nb3_w1_sluice_iron_albedo.png")
const IRON_NORMAL := preload("res://assets/textures/pbr/nb3_w1_sluice_iron_normal.png")
const IRON_ROUGH := preload("res://assets/textures/pbr/nb3_w1_sluice_iron_roughness.png")

const CLEAR_OPENING_M := 8.8
const POST_SIZE_M := Vector3(0.50, 6.50, 0.50)
const POST_HALF_SPAN_M := (CLEAR_OPENING_M + POST_SIZE_M.x) * 0.5
const BAR_HEIGHT_M := 6.0
const BAR_SIZE_M := Vector3(CLEAR_OPENING_M + POST_SIZE_M.x * 2.0 + 0.8, 0.34, 0.36)
const STRAND_COUNT := 28
const STRAND_THICK_M := 0.048
const STRAND_SPAN_M := CLEAR_OPENING_M - 0.35
const STRAND_MIN_LEN_M := 4.95
const STRAND_MAX_LEN_M := 5.65
const BALL_RADIUS_M := 1.05
const FALL_S := 0.65
const TOPPLE_S := 0.60
const TOPPLE_RAD := 1.50
const PULSE_LIFE_S := 1.55
const CROSS_BAND_Z_M := 1.15
const SEEN_M := 340.0

# Raw undyed hemp & weathered ash (no cream, no stripes, zero glow).
const HEMP_PALETTE := [
	Color(0.44, 0.38, 0.29),
	Color(0.39, 0.33, 0.25),
	Color(0.35, 0.30, 0.23),
	Color(0.46, 0.40, 0.31),
]
const POST_COLOR := Color(0.82, 0.77, 0.70)
const BAR_COLOR := Color(0.88, 0.83, 0.76)
const IRON_COLOR := Color(0.72, 0.73, 0.75)

var _origin := Vector3.ZERO
var _yaw := 0.0
var _with_colliders := true
var _standing := true
var _post_up := {-1: true, 1: true}
var _post_nodes := {}
var _post_bodies := {}
var _bar_node: Node3D
var _threads: MultiMeshInstance3D
var _mat: ShaderMaterial
var _time := 0.0
var _fall_t := 0.0
var _topple_t := {-1: 0.0, 1: 0.0}
var _topple_dir := {-1: 1.0, 1: 1.0}
var _last_ball_z := 999.0
var _pulses: Array[Vector4] = [Vector4(0.0, -1.0, 1.0, 0.0), Vector4(0.0, -1.0, 1.0, 0.0)]
var _pulse_slot := 0
var _last_step_usec := 0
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


func post_collider_count() -> int:
	var n := 0
	for side: int in [-1, 1]:
		if _post_bodies.has(side) and is_instance_valid(_post_bodies[side]):
			var body := _post_bodies[side] as StaticBody3D
			if body.collision_layer != 0:
				n += 1
	return n


func last_step_usec() -> int:
	return _last_step_usec


func reset() -> void:
	_standing = true
	_fall_t = 0.0
	_time = 0.0
	_last_ball_z = 999.0
	_pulses = [Vector4(0.0, -1.0, 1.0, 0.0), Vector4(0.0, -1.0, 1.0, 0.0)]
	_pulse_slot = 0
	for side: int in [-1, 1]:
		_post_up[side] = true
		_topple_t[side] = 0.0
		_topple_dir[side] = 1.0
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
		_mat.set_shader_parameter("u_bar_y_left", 0.0)
		_mat.set_shader_parameter("u_bar_y_right", 0.0)
		_mat.set_shader_parameter("u_bar_half_span", POST_HALF_SPAN_M)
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
	_topple_dir[s] = -1.0 if local_going.z < 0.0 else 1.0
	_topple_t[s] = 0.001
	_standing = false
	post_broken.emit(s, to_global(Vector3(float(s) * POST_HALF_SPAN_M, 1.0, 0.0)))


func step(delta: float, ball_pos: Vector3, ball_vel: Vector3, cam_pos: Vector3) -> void:
	var t0 := Time.get_ticks_usec()
	_time += delta
	var inv := global_transform.basis.inverse()
	var ball_local := inv * (ball_pos - global_position)
	var vel_local := inv * ball_vel
	var cam_local := inv * (cam_pos - global_position)
	# Shift local Y into bar-pinned space (y = 0 at crossbar underside).
	var bar_y := _threads.position.y if _threads != null else BAR_HEIGHT_M - BAR_SIZE_M.y * 0.45
	ball_local.y -= bar_y
	cam_local.y -= bar_y

	# Detect crossing through the curtain plane to kick the damped swing wake.
	var in_opening := absf(ball_local.x) < POST_HALF_SPAN_M + 0.5 and ball_local.y < 1.5 and ball_local.y > -BAR_HEIGHT_M - 1.0
	if _standing and in_opening:
		var crossed := (_last_ball_z < 0.0 and ball_local.z >= 0.0) or (_last_ball_z > 0.0 and ball_local.z <= 0.0)
		var entered := absf(_last_ball_z) >= CROSS_BAND_Z_M and absf(ball_local.z) < CROSS_BAND_Z_M
		if (crossed or entered) and absf(vel_local.z) > 1.0:
			var speed_norm := clampf(ball_vel.length() / 30.0, 0.25, 1.2)
			var dir_z := 1.0 if vel_local.z >= 0.0 else -1.0
			_pulses[_pulse_slot] = Vector4(ball_local.x, 0.0, dir_z, speed_norm)
			_pulse_slot = (_pulse_slot + 1) % _pulses.size()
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
		if float(_topple_t[side]) > 0.0 and float(_topple_t[side]) < 1.0:
			_topple_t[side] = minf(float(_topple_t[side]) + delta / TOPPLE_S, 1.0)
			var u := float(_topple_t[side])
			var ease_u := u * u * (1.0 + 0.06 * sin(u * PI))
			var pn := _post_nodes[side] as Node3D
			pn.rotation.x = float(_topple_dir[side]) * TOPPLE_RAD * minf(ease_u, 1.0)
	if not _standing and _fall_t < 1.0:
		_fall_t = minf(_fall_t + delta / FALL_S, 1.0)
		var f := _fall_t * _fall_t
		var y_left := BAR_HEIGHT_M if bool(_post_up[-1]) else lerpf(BAR_HEIGHT_M, 0.22, f)
		var y_right := BAR_HEIGHT_M if bool(_post_up[1]) else lerpf(BAR_HEIGHT_M, 0.22, f)
		if _bar_node != null:
			_bar_node.position.y = (y_left + y_right) * 0.5
			_bar_node.rotation.z = atan2(y_right - y_left, POST_HALF_SPAN_M * 2.0)
		if _threads != null:
			_threads.position.y = BAR_HEIGHT_M - BAR_SIZE_M.y * 0.45
		if _mat != null:
			_mat.set_shader_parameter("u_fall", f)
			_mat.set_shader_parameter("u_bar_y_left", y_left - BAR_HEIGHT_M)
			_mat.set_shader_parameter("u_bar_y_right", y_right - BAR_HEIGHT_M)

	_last_step_usec = Time.get_ticks_usec() - t0


func _build() -> void:
	_built = true
	var post_mat := StandardMaterial3D.new()
	post_mat.albedo_texture = ASH_ALBEDO
	post_mat.normal_enabled = true
	post_mat.normal_texture = ASH_NORMAL
	post_mat.roughness_texture = ASH_ROUGH
	post_mat.albedo_color = POST_COLOR
	post_mat.uv1_scale = Vector3(1.0, 2.5, 1.0)
	post_mat.uv1_triplanar = true
	var bar_mat := StandardMaterial3D.new()
	bar_mat.albedo_texture = ASH_ALBEDO
	bar_mat.normal_enabled = true
	bar_mat.normal_texture = ASH_NORMAL
	bar_mat.roughness_texture = ASH_ROUGH
	bar_mat.albedo_color = BAR_COLOR
	bar_mat.uv1_scale = Vector3(0.45, 0.45, 0.45)
	bar_mat.uv1_triplanar = true
	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_texture = IRON_ALBEDO
	iron_mat.normal_enabled = true
	iron_mat.normal_texture = IRON_NORMAL
	iron_mat.roughness_texture = IRON_ROUGH
	iron_mat.albedo_color = IRON_COLOR
	iron_mat.metallic = 0.65
	iron_mat.uv1_triplanar = true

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
		for band_y: float in [0.65, 5.75]:
			var collar := MeshInstance3D.new()
			var cbox := BoxMesh.new()
			cbox.size = Vector3(POST_SIZE_M.x + 0.06, 0.22, POST_SIZE_M.z + 0.06)
			collar.mesh = cbox
			collar.material_override = iron_mat
			collar.position = Vector3(0.0, band_y, 0.0)
			collar.visibility_range_end = SEEN_M
			post.add_child(collar)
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
	# Compact iron lashing straps over each post joint.
	for side: int in [-1, 1]:
		var strap := MeshInstance3D.new()
		var sbox := BoxMesh.new()
		sbox.size = Vector3(0.58, BAR_SIZE_M.y + 0.08, BAR_SIZE_M.z + 0.08)
		strap.mesh = sbox
		strap.material_override = iron_mat
		strap.position = Vector3(float(side) * POST_HALF_SPAN_M, 0.0, 0.0)
		strap.visibility_range_end = SEEN_M
		_bar_node.add_child(strap)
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
		var sx := u * STRAND_SPAN_M + rng.randf_range(-0.025, 0.025)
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
	_threads.extra_cull_margin = 4.0
	_threads.position = Vector3(0.0, BAR_HEIGHT_M - BAR_SIZE_M.y * 0.45, 0.0)
	add_child(_threads)


static func _build_strand_mesh() -> ArrayMesh:
	# Two crossed vertical ribbons (8 segments tall) so each thread reads cleanly from any yaw.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 8
	var half := STRAND_THICK_M * 0.5
	for plane in 2:
		var ax := Vector3(half, 0.0, 0.0) if plane == 0 else Vector3(0.0, 0.0, half)
		var n := Vector3(0.0, 0.0, 1.0) if plane == 0 else Vector3(1.0, 0.0, 0.0)
		for k in SEGS:
			var y0 := -float(k) / float(SEGS)
			var y1 := -float(k + 1) / float(SEGS)
			var a := Vector3(0.0, y0, 0.0) - ax
			var b := Vector3(0.0, y0, 0.0) + ax
			var c := Vector3(0.0, y1, 0.0) + ax
			var d := Vector3(0.0, y1, 0.0) - ax
			st.set_normal(n)
			st.add_vertex(a)
			st.add_vertex(b)
			st.add_vertex(c)
			st.add_vertex(a)
			st.add_vertex(c)
			st.add_vertex(d)
	return st.commit()
