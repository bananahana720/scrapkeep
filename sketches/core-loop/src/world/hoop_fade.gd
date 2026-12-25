extends Node

# Fades one takeoff hoop (both metal/glow and ash variants) as ONE single solid piece when the camera
# comes close or the ball lies behind the rim. Every distant hoop stays on its opaque material with zero
# transparent-pass cost and zero extra nodes; a fading hoop creates a sibling DepthPre copy beside each
# view (inheriting transform and visibility natively) and frees it as soon as the hoop is whole again.
# A post, such as the mast at a cable's end, fades by the same rules.

const DEPTH_SHADER := preload("res://src/world/hoop_fade_depth.gdshader")
const PBR_FADE_SHADER := preload("res://src/world/hoop_fade_pbr.gdshader")
const ASH_FADE_SHADER := preload("res://assets/materials/highdraft/ash_hoop_fade.gdshader")
const IRON_FADE_SHADER := preload("res://assets/materials/highdraft/iron_mast_fade.gdshader")

const DIST_GONE_M := 1.1
const DIST_WHOLE_M := 4.4
const OCC_MARGIN_M := 2.6
const OCC_MIN_ALPHA := 0.25
const ENTER_FADE := 0.985
const EXIT_FADE := 0.995

# A post is drawn after everything else that is see-through, first its depth and then its colour, or its depth would cut the
# glass out of the ball behind it.
const POST_DEPTH_TURN := 1
const POST_COLOUR_TURN := 2
const POST_GONE := 0.02

static var _depth_mat: ShaderMaterial
static var _post_depth_mat: ShaderMaterial
static var _fade_mats := {}
static var _ball_world := Vector4.ZERO

var _ring: Node3D
var _radius := 4.0
# How high the post stands above its foot, in its own metres. 0: this is a hoop.
var _post_h := 0.0
var _entries: Array[Dictionary] = []
var _is_fading := false
var _alpha := 1.0


static func reset_for_tests() -> void:
	_depth_mat = null
	_post_depth_mat = null
	_fade_mats.clear()
	_ball_world = Vector4.ZERO


static func set_ball(pos: Vector3, radius: float) -> void:
	_ball_world = Vector4(pos.x, pos.y, pos.z, radius)


static func attach(ring: Node3D, radius: float) -> void:
	if ring == null:
		return
	var ctrl := new()
	ctrl.name = "HoopFade"
	ctrl._ring = ring
	ctrl._radius = radius
	ring.add_child(ctrl)
	ctrl._prepare()


# `radius`: from the post's middle to its outside, in metres. `height`: in the post's own scale.
static func attach_post(post: Node3D, radius: float, height: float) -> void:
	var ctrl := new()
	ctrl.name = "PostFade"
	ctrl._ring = post
	ctrl._radius = radius
	ctrl._post_h = height
	post.add_child(ctrl)
	ctrl._prepare()


static func _get_depth_mat() -> ShaderMaterial:
	if _depth_mat == null or not is_instance_valid(_depth_mat):
		_depth_mat = ShaderMaterial.new()
		_depth_mat.shader = DEPTH_SHADER
		_depth_mat.render_priority = -1
	return _depth_mat


static func _get_post_depth_mat() -> ShaderMaterial:
	if _post_depth_mat == null or not is_instance_valid(_post_depth_mat):
		_post_depth_mat = ShaderMaterial.new()
		_post_depth_mat.shader = DEPTH_SHADER
		_post_depth_mat.render_priority = POST_DEPTH_TURN
	return _post_depth_mat


static func _post_material_for(src: Material) -> ShaderMaterial:
	var key := "post %d" % src.get_instance_id()
	if not _fade_mats.has(key) or not is_instance_valid(_fade_mats[key]):
		_fade_mats[key] = _fade_material_for(src).duplicate()
		_fade_mats[key].render_priority = POST_COLOUR_TURN
	return _fade_mats[key]


static func _fade_material_for(src: Material) -> ShaderMaterial:
	var key := src.get_instance_id()
	if _fade_mats.has(key) and is_instance_valid(_fade_mats[key]):
		return _fade_mats[key]
	var fmat := ShaderMaterial.new()
	fmat.render_priority = 0
	if src is ShaderMaterial and src.shader != null and src.shader.resource_path.ends_with("ash_hoop.gdshader"):
		fmat.shader = ASH_FADE_SHADER
		for param in ["ash", "ash_bumps", "ash_rough", "bronze", "cream"]:
			var val = (src as ShaderMaterial).get_shader_parameter(param)
			if val != null:
				fmat.set_shader_parameter(param, val)
	elif src is ShaderMaterial and src.shader != null and src.shader.resource_path.ends_with("iron_mast.gdshader"):
		fmat.shader = IRON_FADE_SHADER
		for field in src.shader.get_shader_uniform_list():
			fmat.set_shader_parameter(field.name, src.get_shader_parameter(field.name))
	elif src is StandardMaterial3D:
		var std := src as StandardMaterial3D
		fmat.shader = PBR_FADE_SHADER
		fmat.set_shader_parameter("base_tint", std.albedo_color)
		fmat.set_shader_parameter("emit_col", std.emission if std.emission_enabled else Color.BLACK)
		fmat.set_shader_parameter("emit_energy", std.emission_energy_multiplier if std.emission_enabled else 0.0)
		fmat.set_shader_parameter("rough_val", std.roughness)
		fmat.set_shader_parameter("metal_val", std.metallic)
		fmat.set_shader_parameter("rim_val", std.rim if std.rim_enabled else 0.0)
		fmat.set_shader_parameter("rim_tint_val", std.rim_tint)
	else:
		fmat.shader = PBR_FADE_SHADER
	_fade_mats[key] = fmat
	return fmat


func _prepare() -> void:
	for node in _ring.find_children("*", "MeshInstance3D", true, false):
		var view := node as MeshInstance3D
		if view == null or view.mesh == null or String(view.name).ends_with("_DepthPre"):
			continue
		var opaque: Array[Material] = []
		var faded: Array[ShaderMaterial] = []
		for i in view.mesh.get_surface_count():
			var mat := view.get_active_material(i)
			opaque.append(mat)
			var twin: ShaderMaterial = null
			if mat != null:
				twin = _post_material_for(mat) if _post_h > 0.0 else _fade_material_for(mat)
			faded.append(twin)
		_entries.append({
			"view": view,
			"depth_pre": null,
			"opaque": opaque,
			"faded": faded,
		})


func _process(_delta: float) -> void:
	if _ring == null or not is_instance_valid(_ring):
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		_apply(1.0)
		return
	var target := _compute_post_alpha(cam.global_position) if _post_h > 0.0 else _compute_alpha(cam.global_position)
	_apply(target)


func _compute_alpha(cam_pos: Vector3) -> float:
	var center := _ring.global_position
	var normal := _ring.global_basis.z.normalized()
	var cam_center_d := cam_pos.distance_to(center)
	var ball_pos := Vector3.ZERO
	var has_ball := false
	if _ball_world.w > 0.0:
		var candidate := Vector3(_ball_world.x, _ball_world.y, _ball_world.z)
		if candidate.is_finite():
			ball_pos = candidate
			has_ball = true
	if cam_center_d > _radius + DIST_WHOLE_M + 2.0 and not has_ball:
		return 1.0

	var to_cam := cam_pos - center
	var plane_z := to_cam.dot(normal)
	var in_plane := to_cam - normal * plane_z
	var radial_cam := in_plane.length()
	var rim_gap := absf(radial_cam - _radius)
	var rim_dist := sqrt(rim_gap * rim_gap + plane_z * plane_z)
	var by_dist := smoothstep(DIST_GONE_M, DIST_WHOLE_M, rim_dist)

	var by_occ := 1.0
	if has_ball:
		var seg := ball_pos - cam_pos
		var seg_len := seg.length()
		if seg_len > 0.05:
			var dir := seg / seg_len
			var denom := dir.dot(normal)
			if absf(denom) > 0.01:
				var t := (center - cam_pos).dot(normal) / denom
				if t > 0.0 and t < seg_len:
					var hit := cam_pos + dir * t
					var hit_r := (hit - center).length()
					var band_d := maxf(0.0, absf(hit_r - _radius) - _radius * 0.16)
					by_occ = lerpf(OCC_MIN_ALPHA, 1.0, smoothstep(0.0, OCC_MARGIN_M, band_d))
			else:
				var t_near := clampf((center - cam_pos).dot(dir), 0.0, seg_len)
				var near_pt := cam_pos + dir * t_near
				var nr := near_pt - center
				var nz := nr.dot(normal)
				var np := (nr - normal * nz).length()
				var edge_d := sqrt(pow(maxf(0.0, absf(np - _radius) - _radius * 0.16), 2.0) + nz * nz)
				by_occ = lerpf(OCC_MIN_ALPHA, 1.0, smoothstep(0.0, OCC_MARGIN_M, edge_d))

	return minf(by_dist, by_occ)


func _compute_post_alpha(eye: Vector3) -> float:
	var foot := _ring.global_position
	var top := _ring.to_global(Vector3.UP * _post_h)
	var off := eye.distance_to(Geometry3D.get_closest_point_to_segment(eye, foot, top)) - _radius
	var by_dist := smoothstep(DIST_GONE_M, DIST_WHOLE_M, off)
	var ball := Vector3(_ball_world.x, _ball_world.y, _ball_world.z)
	if _ball_world.w <= 0.0 or not ball.is_finite() or off > eye.distance_to(ball) + OCC_MARGIN_M:
		return by_dist
	var pair := Geometry3D.get_closest_points_between_segments(eye, ball, foot, top)
	var beside := pair[0].distance_to(pair[1]) - _radius
	# Beside the ball or behind it the post hides nothing. A ball that touches it from behind has it wholly before it.
	var before := smoothstep(0.0, _ball_world.w + _radius, pair[0].distance_to(ball))
	return minf(by_dist, lerpf(1.0, lerpf(OCC_MIN_ALPHA, 1.0, smoothstep(0.0, OCC_MARGIN_M, beside)), before))


func _apply(target: float) -> void:
	var want_fade := target < (EXIT_FADE if _is_fading else ENTER_FADE)
	if not want_fade:
		if _is_fading:
			for e in _entries:
				var view: MeshInstance3D = e["view"]
				var dp: MeshInstance3D = e["depth_pre"]
				if dp != null and is_instance_valid(dp):
					dp.queue_free()
				e["depth_pre"] = null
				if is_instance_valid(view):
					var opaque: Array = e["opaque"]
					for i in opaque.size():
						view.set_surface_override_material(i, opaque[i])
					view.set_instance_shader_parameter("hoop_alpha", 1.0)
			_is_fading = false
			_alpha = 1.0
		return

	if not _is_fading:
		for e in _entries:
			var view: MeshInstance3D = e["view"]
			if not is_instance_valid(view):
				continue
			var depth_pre := MeshInstance3D.new()
			depth_pre.name = String(view.name) + "_DepthPre"
			depth_pre.mesh = view.mesh
			depth_pre.transform = view.transform
			depth_pre.material_override = _get_post_depth_mat() if _post_h > 0.0 else _get_depth_mat()
			depth_pre.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			view.get_parent().add_child(depth_pre)
			e["depth_pre"] = depth_pre
			var faded: Array = e["faded"]
			for i in faded.size():
				if faded[i] != null:
					view.set_surface_override_material(i, faded[i])
		_is_fading = true

	_alpha = target
	for e in _entries:
		var view: MeshInstance3D = e["view"]
		if is_instance_valid(view):
			view.set_instance_shader_parameter("hoop_alpha", _alpha)
			if _post_h > 0.0:
				e["depth_pre"].visible = _alpha > POST_GONE
