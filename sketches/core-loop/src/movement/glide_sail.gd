class_name GlideSail
extends Node3D

# Rigged twin-wing glide sail mounted on the pilot ball's level arms.
# Picture only: zero colliders, zero physics or steering changes.
#
# Mount lookup:
# - Searches PodMount for named SailMountL / SailMountR sockets (for new pilot balls).
# - Falls back to (+-ROOT_X, ROOT_Y, ROOT_Z) on today's arm outside the glass,
#   outside the x = +-0.50 rolling rims, and above the weapon ring (y <= 0.12).
#
# Budget & look:
# - 4 draws total (2x SailCloth + 2x SailRig), cast_shadow = OFF.
# - Nothing drawn when closed (visible = false).
# - Raw linen in worn cream, single narrow ochre leading strip, 2-3 asymmetric stitched
#   patches, dark tarred bolt rope and ash battens tucked cleanly underneath the cloth.
# - Visual motion: ~0.25 s open with one overshoot, trailing-edge flutter with speed,
#   up to 25 deg bank into turns (both wings lean together; inner wing slackens slightly),
#   and ~60 % folded slack hang when falling slowly.

const SAIL_SHADER_PATH := "res://assets/materials/highdraft/glide_sail.gdshader"
const CLOTH_ALBEDO_PATH := "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_albedo.png"
const CLOTH_NORMAL_PATH := "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_normal.png"
const CLOTH_ROUGH_PATH := "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_roughness.png"
const RIG_NORMAL_PATH := "res://assets/textures/pbr/w3_ash_spar_normal.png"
const RIG_ROUGH_PATH := "res://assets/textures/pbr/w3_ash_spar_roughness.png"

const MOUNT_L := "SailMountL"
const MOUNT_R := "SailMountR"
const ROOT_X := 1.00
const ROOT_Y := 0.56
const ROOT_Z := 0.08
const REST_L := Transform3D(Basis.IDENTITY, Vector3(-ROOT_X, ROOT_Y, ROOT_Z))
const REST_R := Transform3D(Basis.IDENTITY, Vector3(ROOT_X, ROOT_Y, ROOT_Z))

# Wider swept back, NOT higher: upper edge stays below the play crosshair & hook mark.
# On Sable's new arms each wing is ~2.4 m wide from the SailMount collar.
const WING_LEN := 2.38
const TIP_RISE := 0.54
const TIP_SWEEP := 1.68
const CHORD_ROOT := 0.56
const CHORD_MID := 1.12
const CHORD_TIP := 0.08
const SCALLOP_DEPTH := 0.26
const BATTEN_DROP := 0.030
const ROPE_DROP := 0.012
const SEGS_SPAN := 24
const SEGS_CHORD := 8

const OPEN_DURATION := 0.25
const MAX_BANK_RAD := 0.4363 # 25 degrees
const SLACK_DROOP_RAD := 0.72 # folds down & inward (~60 % of open wing length)
const SLACK_SCALE_X := 0.64

var cloth_color := Color(0.91, 0.85, 0.72)

var _cloth_mat_l: ShaderMaterial
var _cloth_mat_r: ShaderMaterial
var _rig_mat: StandardMaterial3D
var _hinge_l: Node3D
var _hinge_r: Node3D
var _wing_l: Node3D
var _wing_r: Node3D
var _mount_l: Node3D
var _mount_r: Node3D
var _using_mounts := false
var _mounts_probed := false
var _probed_pod: Node
var _probed_pod_child: Node

var _was_open := false
var _open_t := 0.0
var _taut := 1.0
var _bank := 0.0
var _has_prev_fwd := false
var _prev_fwd := Vector3.FORWARD


func _init() -> void:
	name = "GlideWings"
	var shader := load(SAIL_SHADER_PATH) as Shader
	var c_alb := load(CLOTH_ALBEDO_PATH) as Texture2D
	var c_nrm := load(CLOTH_NORMAL_PATH) as Texture2D
	var c_rgh := load(CLOTH_ROUGH_PATH) as Texture2D

	_cloth_mat_l = _make_cloth_mat(shader, c_alb, c_nrm, c_rgh, -1.0)
	_cloth_mat_r = _make_cloth_mat(shader, c_alb, c_nrm, c_rgh, 1.0)

	_rig_mat = StandardMaterial3D.new()
	_rig_mat.resource_name = "glide_sail_rig"
	_rig_mat.vertex_color_use_as_albedo = true
	_rig_mat.roughness = 0.86
	_rig_mat.metallic = 0.14
	_rig_mat.normal_enabled = true
	_rig_mat.normal_scale = 0.55
	_rig_mat.normal_texture = load(RIG_NORMAL_PATH)
	_rig_mat.roughness_texture = load(RIG_ROUGH_PATH)

	_hinge_l = Node3D.new()
	_hinge_l.name = "SailMountRootL"
	_wing_l = _build_wing(-1.0, _cloth_mat_l)
	_hinge_l.add_child(_wing_l)

	_hinge_r = Node3D.new()
	_hinge_r.name = "SailMountRootR"
	_wing_r = _build_wing(1.0, _cloth_mat_r)
	_hinge_r.add_child(_wing_r)

	add_child(_hinge_l)
	add_child(_hinge_r)
	visible = false


func _make_cloth_mat(shader: Shader, alb: Texture2D, nrm: Texture2D, rgh: Texture2D, side: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.resource_name = "glide_sail_cloth_l" if side < 0.0 else "glide_sail_cloth_r"
	mat.shader = shader
	mat.set_shader_parameter("weave_albedo", alb)
	mat.set_shader_parameter("weave_normal", nrm)
	mat.set_shader_parameter("weave_rough", rgh)
	mat.set_shader_parameter("cloth_color", cloth_color)
	mat.set_shader_parameter("wing_side", side)
	mat.set_shader_parameter("flutter_amp", 0.0)
	mat.set_shader_parameter("flutter_speed", 8.0)
	mat.set_shader_parameter("slack_k", 0.0)
	return mat


func set_cloth_color(color: Color) -> void:
	# Keep raw linen firmly in worn cream (no mint/red bleed from class colours);
	# paint-page customization can swap cloth_color directly later.
	cloth_color = color
	var worn := Color(0.94, 0.87, 0.72)
	if _cloth_mat_l != null:
		_cloth_mat_l.set_shader_parameter("cloth_color", worn)
	if _cloth_mat_r != null:
		_cloth_mat_r.set_shader_parameter("cloth_color", worn)


func update_sail(open: bool, speed: float, delta: float) -> void:
	var dt := maxf(delta, 0.0)
	if not open:
		visible = false
		_was_open = false
		_open_t = 0.0
		_taut = 0.0
		_bank = 0.0
		_has_prev_fwd = false
		return

	_sync_mounts(not _was_open)
	visible = true
	if not _was_open:
		_was_open = true
		_open_t = 0.0
		_has_prev_fwd = false

	_open_t = minf(_open_t + dt, OPEN_DURATION)
	var open_k := _ease_out_back(_open_t / OPEN_DURATION)
	var taut_target := clampf((speed - 1.5) / 5.5, 0.0, 1.0)
	_taut = move_toward(_taut, taut_target, dt * 5.0)

	# Compute turn bank purely from heading delta (reads ball state, never changes it).
	var ref_basis := _hinge_l.global_basis if _using_mounts else global_basis
	var fwd := Vector3(-ref_basis.z.x, 0.0, -ref_basis.z.z)
	var bank_target := 0.0
	if fwd.length_squared() > 1e-4:
		fwd = fwd.normalized()
		if _has_prev_fwd and dt > 1e-4:
			var yaw_rate := _prev_fwd.signed_angle_to(fwd, Vector3.UP) / dt
			# Turning left (yaw_rate > 0) -> positive Z rotation -> left wing dips, right rises.
			bank_target = clampf(yaw_rate * 0.24, -MAX_BANK_RAD, MAX_BANK_RAD) * _taut
		_prev_fwd = fwd
		_has_prev_fwd = true
	_bank = lerpf(_bank, bank_target, 1.0 - exp(-dt * 9.0))

	var bank_norm := clampf(_bank / MAX_BANK_RAD, -1.0, 1.0)
	var slack_base := 1.0 - _taut
	# Inner wing slackens slightly when leaning into a turn.
	var slack_l := clampf(slack_base + maxf(bank_norm, 0.0) * 0.28, 0.0, 1.0)
	var slack_r := clampf(slack_base + maxf(-bank_norm, 0.0) * 0.28, 0.0, 1.0)

	var droop_l := lerpf(SLACK_DROOP_RAD, 0.0, _taut) + maxf(bank_norm, 0.0) * 0.08
	var droop_r := lerpf(-SLACK_DROOP_RAD, 0.0, _taut) - maxf(-bank_norm, 0.0) * 0.08

	_wing_l.rotation = Vector3(0.0, 0.0, droop_l + _bank)
	_wing_r.rotation = Vector3(0.0, 0.0, droop_r + _bank)
	var span_s := lerpf(SLACK_SCALE_X, 1.0, _taut) * maxf(open_k, 0.05)
	var chord_s := maxf(lerpf(0.75, 1.0, open_k), 0.1)
	_wing_l.scale = Vector3(span_s, lerpf(0.85, 1.0, clampf(open_k, 0.0, 1.2)), chord_s)
	_wing_r.scale = Vector3(span_s, lerpf(0.85, 1.0, clampf(open_k, 0.0, 1.2)), chord_s)

	var spd_k := clampf(speed / 26.0, 0.0, 1.0)
	var amp := lerpf(0.010, 0.058, spd_k) * clampf(open_k, 0.2, 1.0)
	var freq := lerpf(5.0, 16.0, spd_k)
	_cloth_mat_l.set_shader_parameter("flutter_amp", amp)
	_cloth_mat_l.set_shader_parameter("flutter_speed", freq)
	_cloth_mat_l.set_shader_parameter("slack_k", slack_l)
	_cloth_mat_r.set_shader_parameter("flutter_amp", amp)
	_cloth_mat_r.set_shader_parameter("flutter_speed", freq)
	_cloth_mat_r.set_shader_parameter("slack_k", slack_r)


func _invalidate_mounts() -> void:
	_mounts_probed = false


func _sync_mounts(force_lookup: bool) -> void:
	var ball := get_parent()
	if ball == null:
		return
	if force_lookup:
		_mounts_probed = false
	var mounts_valid := is_instance_valid(_mount_l) and is_instance_valid(_mount_r)
	if force_lookup or not _mounts_probed or not mounts_valid:
		var pod: Node = ball.call("pod_mount") if ball.has_method("pod_mount") else null
		var pod_sig: Node = pod.get_child(0) if pod != null and pod.get_child_count() > 0 else null
		var same_pod := _mounts_probed and (pod == null if _probed_pod == null else (is_instance_valid(_probed_pod) and pod == _probed_pod))
		var same_child := pod_sig == null if _probed_pod_child == null else (is_instance_valid(_probed_pod_child) and pod_sig == _probed_pod_child)
		if not (same_pod and same_child):
			if _probed_pod != null and is_instance_valid(_probed_pod) and _probed_pod != pod and _probed_pod.child_order_changed.is_connected(_invalidate_mounts):
				_probed_pod.child_order_changed.disconnect(_invalidate_mounts)
			if pod != null and not pod.child_order_changed.is_connected(_invalidate_mounts):
				pod.child_order_changed.connect(_invalidate_mounts)
			_probed_pod = pod
			_probed_pod_child = pod_sig
			_mounts_probed = true
			_mount_l = pod.find_child(MOUNT_L, true, false) as Node3D if pod != null else null
			_mount_r = pod.find_child(MOUNT_R, true, false) as Node3D if pod != null else null
			mounts_valid = is_instance_valid(_mount_l) and is_instance_valid(_mount_r)
	if mounts_valid:
		_using_mounts = true
		_hinge_l.global_transform = _mount_l.global_transform
		_hinge_r.global_transform = _mount_r.global_transform
	else:
		_using_mounts = false
		if _hinge_l.transform != REST_L:
			_hinge_l.transform = REST_L
		if _hinge_r.transform != REST_R:
			_hinge_r.transform = REST_R


static func _ease_out_back(t: float) -> float:
	if t >= 1.0:
		return 1.0
	if t <= 0.0:
		return 0.0
	const C1 := 1.70158
	const C3 := C1 + 1.0
	var p := t - 1.0
	return 1.0 + C3 * p * p * p + C1 * p * p


# Direct MeshInstance3D probes so stage-start warm compiles glide_sail.gdshader and
# keeps both materials alive in BakeWarm._stage_kept before the player's first jump.
static func warm_views() -> Array[Node3D]:
	var sail := new()
	var wing_l := sail.find_child("SailL", true, false)
	var out: Array[Node3D] = []
	for child_name: String in ["SailCloth", "SailRig"]:
		var mi := wing_l.get_node_or_null(child_name) as MeshInstance3D if wing_l != null else null
		if mi != null:
			mi.get_parent().remove_child(mi)
			mi.visible = true
			out.append(mi)
	sail.free()
	return out


func _build_wing(side: float, cloth_mat: ShaderMaterial) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "SailL" if side < 0.0 else "SailR"

	var cloth_st := SurfaceTool.new()
	cloth_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grid: Array = []
	for i in SEGS_SPAN + 1:
		var u := float(i) / float(SEGS_SPAN)
		var lead := _spar_pt(side, u)
		var chord := _chord_at(u)
		# Three deep scallops between the 4 spanwise stations (0, 0.33, 0.67, 1.0).
		var sc_env := sin(u * PI)
		var scallop := SCALLOP_DEPTH * absf(sin(u * PI * 3.0)) * sc_env
		var row: Array = []
		for j in SEGS_CHORD + 1:
			var v := float(j) / float(SEGS_CHORD)
			var cell_billow := absf(sin(u * PI * 3.0))
			# Under wind load each bay between ribs billows UP cleanly while ribs hold it flat.
			var belly := sin(v * PI) * (0.09 + 0.14 * sin(u * PI) + 0.15 * cell_billow)
			var droop_v := v * v * (0.04 + 0.05 * u)
			var pt := lead + Vector3(0.0, belly - droop_v, v * maxf(chord - scallop, 0.05))
			row.append([pt, Vector2(u, v)])
		grid.append(row)

	for i in SEGS_SPAN:
		for j in SEGS_CHORD:
			var a: Array = grid[i][j]
			var b: Array = grid[i + 1][j]
			var c: Array = grid[i + 1][j + 1]
			var d: Array = grid[i][j + 1]
			_emit_quad(cloth_st, a[0], b[0], c[0], d[0], a[1], b[1], c[1], d[1], Color.WHITE)
	cloth_st.generate_normals()
	var cloth_mi := MeshInstance3D.new()
	cloth_mi.name = "SailCloth"
	cloth_mi.mesh = cloth_st.commit()
	cloth_mi.material_override = cloth_mat
	cloth_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(cloth_mi)

	var rig_st := SurfaceTool.new()
	rig_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spar_col := Color(0.68, 0.59, 0.46) # weathered ash
	var iron_col := Color(0.20, 0.19, 0.18) # forged dark iron collar
	var rope_col := Color(0.11, 0.09, 0.08) # dark tarred bolt rope

	# Iron arm collar reaching inward from mount to clamp round the arm centerline
	_add_box(rig_st, Vector3(side * -0.06, -0.03, 0.0), Vector3(0.24, 0.14, 0.19), iron_col)
	_add_box(rig_st, Vector3(side * -0.13, -0.06, 0.0), Vector3(0.11, 0.18, 0.21), iron_col)
	_add_box(rig_st, Vector3(side * -0.01, 0.045, 0.0), Vector3(0.16, 0.04, 0.20), iron_col)
	_add_box(rig_st, Vector3(side * -0.01, -0.075, 0.0), Vector3(0.16, 0.04, 0.20), iron_col)
	_add_box(rig_st, Vector3(side * 0.09, 0.01, 0.02), Vector3(0.10, 0.09, 0.12), iron_col)
	_add_box(rig_st, Vector3(side * -0.17, -0.06, -0.06), Vector3(0.04, 0.04, 0.04), iron_col)
	_add_box(rig_st, Vector3(side * -0.17, -0.06, 0.06), Vector3(0.04, 0.04, 0.04), iron_col)

	# Swept ash leading spar (slightly under the cloth fold so seam looks sewn round it)
	for i in SEGS_SPAN:
		var u0 := float(i) / float(SEGS_SPAN)
		var u1 := float(i + 1) / float(SEGS_SPAN)
		var s0 := _spar_pt(side, u0) + Vector3(0.0, -0.010, -0.012)
		var s1 := _spar_pt(side, u1) + Vector3(0.0, -0.010, -0.012)
		_add_tube(rig_st, s0, s1, lerpf(0.042, 0.016, u0), lerpf(0.042, 0.016, u1), spar_col)

	# Two inner ash battens tucked cleanly underneath the cloth belly (zero z-fighting)
	for rib_u in [0.333, 0.667]:
		var ri := int(round(rib_u * float(SEGS_SPAN)))
		for j in SEGS_CHORD:
			var p0: Vector3 = grid[ri][j][0] + Vector3(0.0, -BATTEN_DROP, 0.0)
			var p1: Vector3 = grid[ri][j + 1][0] + Vector3(0.0, -BATTEN_DROP, 0.0)
			_add_tube(rig_st, p0, p1, 0.017, 0.012, spar_col)

	# Dark tarred bolt rope wrapping the scalloped trailing edge (overlapped slightly for smooth bends)
	for i in SEGS_SPAN:
		var r0: Vector3 = grid[i][SEGS_CHORD][0] + Vector3(0.0, -ROPE_DROP, 0.016)
		var r1: Vector3 = grid[i + 1][SEGS_CHORD][0] + Vector3(0.0, -ROPE_DROP, 0.016)
		var rd := (r1 - r0).normalized() * 0.014
		_add_tube(rig_st, r0 - rd, r1 + rd, 0.024, 0.024, rope_col)
	# Inner root edge bolt rope tying back toward the collar
	for j in SEGS_CHORD:
		var e0: Vector3 = grid[0][j][0] + Vector3(0.0, -ROPE_DROP, 0.0)
		var e1: Vector3 = grid[0][j + 1][0] + Vector3(0.0, -ROPE_DROP, 0.0)
		var ed := (e1 - e0).normalized() * 0.010
		_add_tube(rig_st, e0 - ed, e1 + ed, 0.019, 0.019, rope_col)

	rig_st.generate_normals()
	var rig_mi := MeshInstance3D.new()
	rig_mi.name = "SailRig"
	rig_mi.mesh = rig_st.commit()
	rig_mi.material_override = _rig_mat
	rig_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(rig_mi)
	return pivot


func _spar_pt(side: float, u: float) -> Vector3:
	var dx := WING_LEN * u
	var dy := TIP_RISE * pow(u, 0.85)
	var dz := TIP_SWEEP * pow(u, 1.45)
	return Vector3(side * dx, dy, dz)


func _chord_at(u: float) -> float:
	if u < 0.36:
		return lerpf(CHORD_ROOT, CHORD_MID, sin(u / 0.36 * PI * 0.5))
	var k := (u - 0.36) / 0.64
	return lerpf(CHORD_MID, CHORD_TIP, pow(k, 1.15))


static func _emit_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, col: Color) -> void:
	for pair: Array in [[a, ua], [b, ub], [c, uc], [a, ua], [c, uc], [d, ud]]:
		st.set_color(col)
		st.set_uv(pair[1])
		st.add_vertex(pair[0])


static func _add_box(st: SurfaceTool, ctr: Vector3, sz: Vector3, col: Color) -> void:
	var h := sz * 0.5
	var c := [
		ctr + Vector3(-h.x, -h.y, -h.z), ctr + Vector3(h.x, -h.y, -h.z),
		ctr + Vector3(h.x, h.y, -h.z), ctr + Vector3(-h.x, h.y, -h.z),
		ctr + Vector3(-h.x, -h.y, h.z), ctr + Vector3(h.x, -h.y, h.z),
		ctr + Vector3(h.x, h.y, h.z), ctr + Vector3(-h.x, h.y, h.z),
	]
	for face: Array in [[0, 1, 2, 3], [5, 4, 7, 6], [4, 0, 3, 7], [1, 5, 6, 2], [3, 2, 6, 7], [4, 5, 1, 0]]:
		_emit_quad(st, c[face[0]], c[face[1]], c[face[2]], c[face[3]], Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN, col)


static func _add_tube(st: SurfaceTool, p0: Vector3, p1: Vector3, r0: float, r1: float, col: Color) -> void:
	var axis := p1 - p0
	if axis.length_squared() < 1e-8:
		return
	var dir := axis.normalized()
	var ref := Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT
	var u := dir.cross(ref).normalized()
	var v := dir.cross(u).normalized()
	const SIDES := 6
	for k in SIDES:
		var a0 := TAU * float(k) / float(SIDES)
		var a1 := TAU * float(k + 1) / float(SIDES)
		var d0 := u * cos(a0) + v * sin(a0)
		var d1 := u * cos(a1) + v * sin(a1)
		_emit_quad(st, p0 + d0 * r0, p0 + d1 * r0, p1 + d1 * r1, p1 + d0 * r1, Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN, col)
