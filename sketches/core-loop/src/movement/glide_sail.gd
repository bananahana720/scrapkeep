class_name GlideSail
extends Node3D

# Patched twin-wing sail mounted on ash spars above the ball's claw-arm shoulders.
# Picture only: zero colliders, zero physics or steering changes.
# Clearances (ball radius 1.0 m, Godot space +X right / +Y up / -Z forward):
# - Rolling rims at x = +-0.50 (r = 0.96): sockets bolt at (+-0.72, 0.72, 0.12).
# - Weapon ring (hook y -0.37..-0.12, gun y -0.16..0.12): kept completely free.
# - Pilot back (x -0.55..+0.55): cloth sweeps outward & upward only, never across view ahead.
# - 4 draws total (2x SailCloth + 2x SailRig), down from 6 draws on the old GlideWings plates.

const GREY_PREVIEW := true
const CLOTH_NORMAL_PATH := "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_normal.png"
const CLOTH_ROUGH_PATH := "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_roughness.png"
const RIG_NORMAL_PATH := "res://assets/textures/pbr/w3_ash_spar_normal.png"
const RIG_ROUGH_PATH := "res://assets/textures/pbr/w3_ash_spar_roughness.png"
const SPAN_X := 1.88
const ROOT_X := 0.72
const ROOT_Y := 0.72
const ROOT_Z := 0.12
const TIP_Y := 1.46
const TIP_Z := 0.56
const CHORD_ROOT := 0.76
const CHORD_MID := 1.18
const CHORD_TIP := 0.48
const SEGS_SPAN := 10
const SEGS_CHORD := 6

var cloth_color := Color(0.84, 0.79, 0.69)

var _cloth_mesh: MeshInstance3D
var _rig_mesh: MeshInstance3D
var _cloth_mat: StandardMaterial3D
var _rig_mat: StandardMaterial3D
var _open_blend := 1.0
var _time := 0.0
var _hinge_l: Node3D
var _hinge_r: Node3D


func _init() -> void:
	name = "GlideWings"
	_cloth_mat = StandardMaterial3D.new()
	_cloth_mat.resource_name = "glide_sail_cloth"
	_cloth_mat.vertex_color_use_as_albedo = true
	_cloth_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cloth_mat.roughness = 0.92
	_cloth_mat.metallic = 0.0
	_cloth_mat.albedo_color = Color(0.72, 0.72, 0.72) if GREY_PREVIEW else cloth_color
	_cloth_mat.normal_enabled = true
	_cloth_mat.normal_scale = 0.45 if GREY_PREVIEW else 0.75
	_cloth_mat.normal_texture = load(CLOTH_NORMAL_PATH)
	_cloth_mat.roughness_texture = load(CLOTH_ROUGH_PATH)

	_rig_mat = StandardMaterial3D.new()
	_rig_mat.resource_name = "glide_sail_rig"
	_rig_mat.vertex_color_use_as_albedo = true
	_rig_mat.roughness = 0.84
	_rig_mat.metallic = 0.08
	_rig_mat.albedo_color = Color(0.42, 0.42, 0.42) if GREY_PREVIEW else Color(0.62, 0.54, 0.44)
	_rig_mat.normal_enabled = true
	_rig_mat.normal_scale = 0.4 if GREY_PREVIEW else 0.65
	_rig_mat.normal_texture = load(RIG_NORMAL_PATH)
	_rig_mat.roughness_texture = load(RIG_ROUGH_PATH)

	_hinge_l = _build_wing(-1.0)
	_hinge_r = _build_wing(1.0)
	add_child(_hinge_l)
	add_child(_hinge_r)
	visible = false


func set_cloth_color(color: Color) -> void:
	cloth_color = color
	if _cloth_mat != null and not GREY_PREVIEW:
		_cloth_mat.albedo_color = color


func update_sail(open: bool, speed: float, delta: float) -> void:
	visible = open
	if not open:
		_open_blend = move_toward(_open_blend, 0.0, delta * 5.0)
		return
	var target := 1.0 if speed > 4.0 else 0.25
	_open_blend = move_toward(_open_blend, target, delta * 4.5)
	_time += delta * lerpf(2.2, 5.2, clampf(speed / 28.0, 0.0, 1.0))
	var droop := lerpf(-0.52, 0.0, _open_blend)
	var flap := sin(_time) * lerpf(0.015, 0.045, _open_blend)
	_hinge_l.rotation = Vector3(flap, 0.0, -droop)
	_hinge_r.rotation = Vector3(-flap, 0.0, droop)


func _build_wing(side: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "SailL" if side < 0.0 else "SailR"
	pivot.position = Vector3(side * ROOT_X, ROOT_Y, ROOT_Z)

	var cloth_st := SurfaceTool.new()
	cloth_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grid: Array = []
	for i in SEGS_SPAN + 1:
		var u := float(i) / float(SEGS_SPAN)
		var lead := _spar_pt(side, u)
		var chord := _chord_at(u)
		var scallop := 0.08 * sin(u * PI * 3.0)
		var row: Array = []
		for j in SEGS_CHORD + 1:
			var v := float(j) / float(SEGS_CHORD)
			var belly := sin(v * PI) * (0.14 + 0.16 * sin(u * PI))
			var drooped_v := v * v * (0.06 + 0.08 * u)
			var pt := lead + Vector3(0.0, belly - drooped_v, v * (chord - scallop))
			row.append([pt, Vector2(u, v)])
		grid.append(row)

	for i in SEGS_SPAN:
		for j in SEGS_CHORD:
			var a: Array = grid[i][j]
			var b: Array = grid[i + 1][j]
			var c: Array = grid[i + 1][j + 1]
			var d: Array = grid[i][j + 1]
			var vc := _panel_color(float(i) / SEGS_SPAN, float(j) / SEGS_CHORD)
			_emit_quad(cloth_st, a[0], b[0], c[0], d[0], a[1], b[1], c[1], d[1], vc)
	cloth_st.generate_normals()
	var cloth_mi := MeshInstance3D.new()
	cloth_mi.name = "SailCloth"
	cloth_mi.mesh = cloth_st.commit()
	cloth_mi.material_override = _cloth_mat
	cloth_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(cloth_mi)

	var rig_st := SurfaceTool.new()
	rig_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var spar_col := Color(0.55, 0.55, 0.55) if GREY_PREVIEW else Color(0.76, 0.67, 0.54)
	var iron_col := Color(0.28, 0.28, 0.28) if GREY_PREVIEW else Color(0.26, 0.25, 0.24)
	var rope_col := Color(0.38, 0.38, 0.38) if GREY_PREVIEW else Color(0.46, 0.36, 0.24)

	# Iron shoulder mounting bracket + 2 bolt bosses at socket root (0, 0, 0)
	_add_box(rig_st, Vector3(0.0, -0.04, 0.0), Vector3(0.18, 0.14, 0.22), iron_col)
	_add_box(rig_st, Vector3(side * -0.09, -0.06, -0.06), Vector3(0.05, 0.05, 0.05), iron_col)
	_add_box(rig_st, Vector3(side * -0.09, -0.06, 0.06), Vector3(0.05, 0.05, 0.05), iron_col)
	# Swept curved ash main spar along leading edge
	for i in SEGS_SPAN:
		var u0 := float(i) / float(SEGS_SPAN)
		var u1 := float(i + 1) / float(SEGS_SPAN)
		_add_tube(rig_st, _spar_pt(side, u0), _spar_pt(side, u1), lerpf(0.048, 0.024, u0), lerpf(0.048, 0.024, u1), spar_col)
	# 3 slender curved ash ribs (battens) stiffening the cloth belly
	for rib_u in [0.22, 0.54, 0.84]:
		var ri := int(round(rib_u * float(SEGS_SPAN)))
		for j in SEGS_CHORD:
			var p0: Vector3 = grid[ri][j][0]
			var p1: Vector3 = grid[ri][j + 1][0]
			_add_tube(rig_st, p0, p1, 0.016, 0.014, spar_col)
	# Trailing & outer bolt-rope edging framing the scalloped cloth silhouette
	for i in SEGS_SPAN:
		_add_tube(rig_st, grid[i][SEGS_CHORD][0], grid[i + 1][SEGS_CHORD][0], 0.018, 0.018, rope_col)
	for j in SEGS_CHORD:
		_add_tube(rig_st, grid[SEGS_SPAN][j][0], grid[SEGS_SPAN][j + 1][0], 0.016, 0.016, rope_col)
	rig_st.generate_normals()
	var rig_mi := MeshInstance3D.new()
	rig_mi.name = "SailRig"
	rig_mi.mesh = rig_st.commit()
	rig_mi.material_override = _rig_mat
	rig_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(rig_mi)
	return pivot


func _spar_pt(side: float, u: float) -> Vector3:
	var dx := (SPAN_X - ROOT_X) * u
	var dy := (TIP_Y - ROOT_Y) * pow(u, 0.78)
	var dz := (TIP_Z - ROOT_Z) * u * u
	return Vector3(side * dx, dy, dz)


func _chord_at(u: float) -> float:
	if u < 0.45:
		return lerpf(CHORD_ROOT, CHORD_MID, u / 0.45)
	return lerpf(CHORD_MID, CHORD_TIP, (u - 0.45) / 0.55)


func _panel_color(u: float, v: float) -> Color:
	if GREY_PREVIEW:
		return Color(0.76, 0.76, 0.76)
	# Ochre leading strip + stitched patch panels on raw linen
	if v < 0.20:
		return Color(0.74, 0.56, 0.30)
	if (u > 0.32 and u < 0.52 and v > 0.42 and v < 0.72):
		return Color(0.76, 0.68, 0.55)
	if (u > 0.68 and u < 0.82 and v > 0.28 and v < 0.52):
		return Color(0.68, 0.52, 0.32)
	return Color(0.92, 0.88, 0.79)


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
