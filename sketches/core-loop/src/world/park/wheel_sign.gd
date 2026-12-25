extends Node3D

# Twin grounded wind-signal gateposts standing 25 m to each side of an Islands Warden rope wheel.
# Origin sits at wheel.mouth under Basis.looking_at(way) (+Z faces the approaching bowl, -Z follows the cable).
# Posts stand bare at spawn; run(true) hoists sails and banner, run(false) coasts down and lowers them.
# Each post registers as a passable park destructible (no ball is ever stopped dead); break_at() breaks
# the nearest post with zero scrap when the Warden's palm comes down.
# Public API: run(on: bool), ball_away(metres: float), break_at(point: Vector3).

const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const TEX_SAIL_ALB := "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_albedo.png"
const TEX_SAIL_NRM := "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_normal.png"
const TEX_SAIL_RGH := "res://assets/textures/pbr/nb3_w3_sailcloth_canopy_roughness.png"
const TEX_ASH_ALB := "res://assets/textures/pbr/w3_ash_beam_albedo.png"
const TEX_ASH_NRM := "res://assets/textures/pbr/w3_ash_beam_normal.png"
const TEX_ASH_RGH := "res://assets/textures/pbr/w3_ash_beam_roughness.png"
const TEX_ROPE_ALB := "res://assets/textures/pbr/w3_tarred_rope_albedo.png"
const TEX_ROPE_NRM := "res://assets/textures/pbr/w3_tarred_rope_normal.png"
const TEX_ROPE_RGH := "res://assets/textures/pbr/w3_tarred_rope_roughness.png"
const TEX_IRON_NRM := "res://assets/textures/pbr/w3_cast_bronze_normal.png"
const TEX_IRON_RGH := "res://assets/textures/pbr/w3_cast_bronze_roughness.png"

# High-contrast neutral signal tones: raw linen + deep tarred charcoal, weathered ash, stone, iron.
# No red, no amber, no teal, no glow.
const COL_LINEN := Color(0.96, 0.93, 0.85)
const COL_TAR := Color(0.11, 0.11, 0.10)
const COL_IRON := Color(0.17, 0.18, 0.19)
const COL_ASH := Color(0.76, 0.70, 0.59)
const COL_HEMP := Color(0.30, 0.26, 0.20)
const COL_STONE := Color(0.54, 0.51, 0.46)

# Gatepost layout in wheel-local space.
const POST_X := 25.0
const POST_R := 0.42
const TOP_Y := 21.6
const HUB_UP_Y := 19.2
const YARD_UP_OFFSET := -6.1
const YARD_W := 5.6
const BANNER_H := 4.2
const ROTOR_R := 5.4
const BLADE_COUNT := 4
const PLINTH_H := 1.15
const STOW_HUB_ABOVE_GROUND := 4.4
const STOW_YARD_ABOVE_GROUND := 2.4
const FALLBACK_FOOT_Y := -3.0
const BREAK_REACH_M := 8.5
const SCRAP_ON_RAM := 2

# Motion constants: 3 rad/s base, up to 1.5x within 40 m, coast down before lowering in ~1.4 s.
const SPIN_RAD_S := 3.0
const CALM_SPIN_RAD_S := 0.75
const BALL_BOOST_M := 40.0
const BALL_BOOST_MAX := 1.5
const COAST_DECEL := 3.0
const SPIN_ACCEL := 4.5
const DEPLOY_SPEED := 0.72
const FOLD_SPIN_THRESHOLD := 0.45
const SWAY_SPEED := 2.4

var _terrain = null
var _destructibles = null
var _mats := {}
var _on := false
var _deploy := 0.0
var _spin_speed := 0.0
var _spin_phase := 0.0
var _ball_m := INF
var _sway_t := 0.0
var _posts: Array[Dictionary] = []


func run(on: bool) -> void:
	if on == _on:
		return
	_on = on
	if not is_inside_tree():
		_deploy = 1.0 if on else 0.0
		_spin_speed = _target_spin() if on else 0.0
		if not _posts.is_empty():
			_apply_pose()


func ball_away(metres: float) -> void:
	_ball_m = maxf(0.0, metres)


func break_at(point: Vector3) -> void:
	var best_idx := -1
	var best_d := BREAK_REACH_M
	for i in _posts.size():
		var p: Dictionary = _posts[i]
		if bool(p["broken"]):
			continue
		var foot_w: Vector3 = (p["node"] as Node3D).to_global(Vector3(0.0, float(p["foot_y"]), 0.0))
		var top_w: Vector3 = (p["node"] as Node3D).to_global(Vector3(0.0, TOP_Y, 0.0))
		var seg := top_w - foot_w
		var t := clampf((point - foot_w).dot(seg) / maxf(seg.length_squared(), 0.01), 0.0, 1.0)
		var d := point.distance_to(foot_w + seg * t)
		if d <= best_d:
			best_d = d
			best_idx = i
	if best_idx < 0:
		return
	var target: Dictionary = _posts[best_idx]
	var dest = _find_destructibles()
	var pid := String(target["piece_id"])
	if dest != null and pid != "" and dest.has_method("settle_broken"):
		dest.settle_broken(pid)
	_break_post_visual(best_idx)


func _ready() -> void:
	if not _posts.is_empty():
		return
	_ensure_assets()
	_build_post(-1.0)
	_build_post(1.0)
	_spin_phase = fposmod(absf(global_position.x * 0.13 + global_position.z * 0.07), TAU)
	_sway_t = _spin_phase * 1.7
	_apply_pose()


func _process(delta: float) -> void:
	if _posts.is_empty():
		return
	var target_spin := _target_spin() if _on else 0.0
	var rate := SPIN_ACCEL if _on else COAST_DECEL
	if not is_equal_approx(_spin_speed, target_spin):
		_spin_speed = move_toward(_spin_speed, target_spin, delta * rate)
	# At run(false), let the last turn run down before the carriage slides lower.
	var target_deploy := 1.0 if _on else 0.0
	var slide_allowed := _on or _spin_speed <= FOLD_SPIN_THRESHOLD
	var changed := false
	if slide_allowed and not is_equal_approx(_deploy, target_deploy):
		_deploy = move_toward(_deploy, target_deploy, delta * DEPLOY_SPEED)
		changed = true
	if _deploy <= 0.0001 and _spin_speed <= 0.0001 and not changed:
		return
	_spin_phase = fposmod(_spin_phase + _spin_speed * delta, TAU)
	var calm := MotionPrefs.reduced_motion
	_sway_t = fposmod(_sway_t + (0.7 if calm else SWAY_SPEED) * delta, TAU * 8.0)
	_apply_pose()


func _target_spin() -> float:
	var base := CALM_SPIN_RAD_S if MotionPrefs.reduced_motion else SPIN_RAD_S
	if is_inf(_ball_m) or _ball_m >= BALL_BOOST_M:
		return base
	var close := 1.0 - smoothstep(0.0, BALL_BOOST_M, _ball_m)
	return base * lerpf(1.0, BALL_BOOST_MAX, close)


func _apply_pose() -> void:
	var eased := smoothstep(0.0, 1.0, _deploy)
	var calm := MotionPrefs.reduced_motion
	for p: Dictionary in _posts:
		if bool(p["broken"]):
			continue
		var carriage: Node3D = p["carriage"]
		var yard: Node3D = p["yard"]
		var rotor: Node3D = p["rotor"]
		var sail_ring: Node3D = p["sail_ring"]
		var banner: Node3D = p["banner"]
		var spin_dir: float = p["spin_dir"]
		var foot_y: float = p["foot_y"]
		carriage.position.y = lerpf(foot_y + STOW_HUB_ABOVE_GROUND, HUB_UP_Y, eased)
		yard.position.y = lerpf((foot_y + STOW_YARD_ABOVE_GROUND) - carriage.position.y, YARD_UP_OFFSET, eased)
		# Inwards at the top: left post (side -1) rotates CW (-angle), right post (+1) rotates CCW (+angle).
		rotor.rotation.z = _spin_phase * spin_dir
		var furl := lerpf(0.14, 1.0, eased)
		for i in sail_ring.get_child_count():
			var sail := sail_ring.get_child(i) as Node3D
			sail.scale = Vector3(1.0, furl, 1.0)
		var drop_y := lerpf(0.18, 1.0, eased)
		var sway := (0.015 if calm else 0.095) * eased
		banner.scale = Vector3(1.0, drop_y, 1.0)
		banner.rotation.x = sin(_sway_t + spin_dir) * sway + 0.05 * eased


func _build_post(side: float) -> void:
	var tag := "Right" if side > 0.0 else "Left"
	var local_x := side * POST_X
	var foot_y := _sample_local_ground_y(local_x, 0.0)
	var post_h := TOP_Y - foot_y

	var post := Node3D.new()
	post.name = tag + "Post"
	post.position = Vector3(local_x, 0.0, 0.0)
	add_child(post)

	# Grounded base (stays visible even if the upper mast is broken).
	var st_stone := SurfaceTool.new()
	st_stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_base_iron := SurfaceTool.new()
	st_base_iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_stump := SurfaceTool.new()
	st_stump.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Tiered stout stone plinth sunk 1.0 m into terrain so feet never float on slopes.
	_add_cyl(st_stone, Vector3(0.0, foot_y - 1.0, 0.0), Vector3(0.0, foot_y + 0.52, 0.0), 1.65, 1.38, 10)
	_add_cyl(st_stone, Vector3(0.0, foot_y + 0.52, 0.0), Vector3(0.0, foot_y + PLINTH_H, 0.0), 1.12, 0.78, 10)
	# Natural stones nestled tightly round the plinth foot.
	var stone_specs := [
		[Vector3(1.38, 0.12, 0.85), Vector3(0.88, 0.58, 0.74)],
		[Vector3(-1.42, 0.06, 0.65), Vector3(0.95, 0.50, 0.78)],
		[Vector3(0.45, 0.08, -1.48), Vector3(0.84, 0.48, 0.68)],
		[Vector3(-1.12, 0.14, -1.05), Vector3(0.76, 0.62, 0.72)],
		[Vector3(1.58, 0.04, -0.35), Vector3(0.68, 0.42, 0.66)],
	]
	for spec: Array in stone_specs:
		var sp: Vector3 = spec[0]
		var sz: Vector3 = spec[1]
		_add_box(st_stone, Vector3(sp.x, foot_y + sp.y, sp.z), sz)
	# Iron collar & 4 anchor straps clamping the mast into the plinth.
	_add_cyl(st_base_iron, Vector3(0.0, foot_y + PLINTH_H - 0.10, 0.0), Vector3(0.0, foot_y + PLINTH_H + 0.55, 0.0), 0.72, 0.58, 10)
	for i in 4:
		var a := TAU * float(i) / 4.0 + PI * 0.25
		var d := Vector3(cos(a), 0.0, sin(a))
		_add_box(st_base_iron, d * 0.82 + Vector3(0.0, foot_y + PLINTH_H - 0.25, 0.0), Vector3(0.22, 0.88, 0.22))
	# Short broken stump inside the collar (hidden only when whole, revealed when broken).
	_add_cyl(st_stump, Vector3(0.0, foot_y + 0.6, 0.0), Vector3(0.0, foot_y + PLINTH_H + 1.05, 0.0), POST_R + 0.04, POST_R - 0.04, 10)
	# Grounded stay-anchor stakes on the outer side & aft/fore Z so stays never encroach on the ring.
	var stay_anchors := [
		Vector3(side * 3.1, foot_y, 0.0),
		Vector3(side * 0.4, foot_y, -3.2),
		Vector3(side * 0.4, foot_y, 3.2),
	]
	for anc: Vector3 in stay_anchors:
		_add_box(st_base_iron, anc + Vector3(0.0, 0.10, 0.0), Vector3(0.36, 0.90, 0.36))
	_add_mesh(post, "Foot", st_stone.commit(), _mats["stone"], true)
	_add_mesh(post, "BaseIron", st_base_iron.commit(), _mats["iron"], true)
	var stump_mi := _add_mesh(post, "Stump", st_stump.commit(), _mats["ash"], true)
	stump_mi.visible = false

	# Upper breakable shaft + stays + hoist carriage.
	var shaft := Node3D.new()
	shaft.name = tag + "Shaft"
	post.add_child(shaft)

	var st_ash := SurfaceTool.new()
	st_ash.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_iron := SurfaceTool.new()
	st_iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_rope := SurfaceTool.new()
	st_rope.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st_ash, Vector3(0.0, foot_y + 0.7, 0.0), Vector3(0.0, TOP_Y, 0.0), POST_R + 0.04, 0.21, 10)
	for anc: Vector3 in stay_anchors:
		_add_cyl(st_ash, anc + Vector3(0.0, 0.25, 0.0), Vector3(0.0, foot_y + 5.6, 0.0), 0.12, 0.10, 6)
		_add_cyl(st_rope, anc + Vector3(0.0, 0.38, 0.0), Vector3(0.0, foot_y + 6.0, 0.0), 0.06, 0.06, 6)
	for h_frac: float in [0.22, 0.44, 0.66, 0.88]:
		var hh := lerpf(foot_y + 2.2, TOP_Y - 1.0, h_frac)
		var hr := lerpf(POST_R + 0.04, 0.21, h_frac) + 0.055
		_add_cyl(st_iron, Vector3(0.0, hh - 0.16, 0.0), Vector3(0.0, hh + 0.16, 0.0), hr, hr, 10)
	_add_cyl(st_iron, Vector3(0.0, TOP_Y - 0.12, 0.0), Vector3(0.0, TOP_Y + 0.95, 0.0), 0.26, 0.05, 8)
	_add_mesh(shaft, "MastAsh", st_ash.commit(), _mats["ash"], true)
	_add_mesh(shaft, "MastIron", st_iron.commit(), _mats["iron"], true)
	_add_mesh(shaft, "MastStays", st_rope.commit(), _mats["rope"], true)

	# Sliding hoist carriage: rotor + independent-sliding lower yard/banner.
	var carriage := Node3D.new()
	carriage.name = tag + "Carriage"
	carriage.position = Vector3(0.0, foot_y + STOW_HUB_ABOVE_GROUND, 0.0)
	shaft.add_child(carriage)

	var st_c_iron := SurfaceTool.new()
	st_c_iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st_c_iron, Vector3(0.0, -0.56, 0.0), Vector3(0.0, 0.56, 0.0), 0.52, 0.52, 10)
	_add_box(st_c_iron, Vector3(0.0, 0.0, 0.30), Vector3(1.02, 1.08, 1.02))
	_add_cyl(st_c_iron, Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.32), 0.32, 0.28, 10)
	_add_mesh(carriage, "CarriageIron", st_c_iron.commit(), _mats["iron"], true)

	var yard := Node3D.new()
	yard.name = tag + "Yard"
	yard.position = Vector3(0.0, STOW_YARD_ABOVE_GROUND - STOW_HUB_ABOVE_GROUND, 0.0)
	carriage.add_child(yard)
	var st_y_iron := SurfaceTool.new()
	st_y_iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_y_ash := SurfaceTool.new()
	st_y_ash.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_y_rope := SurfaceTool.new()
	st_y_rope.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st_y_iron, Vector3(0.0, -0.28, 0.0), Vector3(0.0, 0.28, 0.0), 0.52, 0.52, 10)
	_add_box(st_y_iron, Vector3(0.0, 0.0, 0.08), Vector3(0.76, 0.52, 0.64))
	_add_cyl(st_y_ash, Vector3(-YARD_W * 0.5, 0.0, 0.14), Vector3(YARD_W * 0.5, 0.0, 0.14), 0.19, 0.19, 8)
	for sx: float in [-1.0, 1.0]:
		_add_cyl(st_y_rope, Vector3(sx * YARD_W * 0.46, 0.06, 0.14), Vector3(0.0, 2.4, 0.0), 0.06, 0.06, 6)
	_add_mesh(yard, "YardIron", st_y_iron.commit(), _mats["iron"], true)
	_add_mesh(yard, "YardAsh", st_y_ash.commit(), _mats["ash"], true)
	_add_mesh(yard, "YardRope", st_y_rope.commit(), _mats["rope"], true)

	var banner := Node3D.new()
	banner.name = tag + "Banner"
	banner.position = Vector3(0.0, -0.26, 0.16)
	yard.add_child(banner)
	_add_mesh(banner, "BannerCloth", _make_banner_mesh(YARD_W * 0.88, BANNER_H), _mats["cloth"], true)

	var rotor := Node3D.new()
	rotor.name = tag + "Rotor"
	rotor.position = Vector3(0.0, 0.0, 0.82)
	carriage.add_child(rotor)
	_add_mesh(rotor, "RotorAsh", _make_rotor_ash_mesh(ROTOR_R), _mats["ash"], true)
	_add_mesh(rotor, "RotorIron", _make_rotor_iron_mesh(ROTOR_R), _mats["iron"], true)
	_add_mesh(rotor, "RotorRope", _make_rotor_rope_mesh(ROTOR_R), _mats["rope"], true)

	var sail_ring := Node3D.new()
	sail_ring.name = tag + "Sails"
	rotor.add_child(sail_ring)
	var light_mesh := _make_blade_mesh(ROTOR_R, false)
	var dark_mesh := _make_blade_mesh(ROTOR_R, true)
	for i in BLADE_COUNT:
		var blade := _add_mesh(sail_ring, "Sail%d" % (i + 1), dark_mesh if i == 0 else light_mesh, _mats["cloth"], true)
		blade.rotation.z = TAU * float(i) / float(BLADE_COUNT)

	var idx := _posts.size()
	var piece_id := _register_breakable(post, tag, foot_y, post_h, idx)
	_posts.append({
		"node": post,
		"shaft": shaft,
		"stump": stump_mi,
		"carriage": carriage,
		"yard": yard,
		"rotor": rotor,
		"sail_ring": sail_ring,
		"banner": banner,
		"spin_dir": side,
		"foot_y": foot_y,
		"piece_id": piece_id,
		"broken": false,
	})


func _register_breakable(post: Node3D, tag: String, foot_y: float, post_h: float, idx: int) -> String:
	var dest = _find_destructibles()
	if dest == null or not dest.has_method("add_piece"):
		return ""
	var foot_w := post.to_global(Vector3(0.0, foot_y, 0.0))
	var piece_id := "wheel_sign_%s_%d_%d" % [tag.to_lower(), roundi(foot_w.x), roundi(foot_w.z)]
	var dummy := Node3D.new()
	dummy.name = "WheelSignVisualProxy"
	var ok := bool(dest.add_piece({
		"id": piece_id,
		"tier": 2,
		"family": "timber",
		"at": foot_w + Vector3.UP * (post_h * 0.5),
		"size": Vector3(POST_R * 2.2, post_h, POST_R * 2.2),
		"passable": true,
		"scrap_reward": SCRAP_ON_RAM,
		"visual": dummy,
		"on_break": func(_id: String, _at: Vector3) -> void: _break_post_visual(idx),
	}))
	if not ok:
		dummy.free()
		return ""
	return piece_id


func _break_post_visual(idx: int) -> void:
	if idx < 0 or idx >= _posts.size():
		return
	var p: Dictionary = _posts[idx]
	if bool(p["broken"]):
		return
	p["broken"] = true
	(p["shaft"] as Node3D).visible = false
	(p["stump"] as MeshInstance3D).visible = true


func _find_destructibles():
	if _destructibles != null and is_instance_valid(_destructibles):
		return _destructibles
	var n: Node = self
	while n != null:
		if "ctx" in n and n.ctx != null and n.ctx.get("destructibles") != null:
			_destructibles = n.ctx.destructibles
			return _destructibles
		n = n.get_parent()
	return null


func _sample_local_ground_y(local_x: float, local_z: float) -> float:
	var wp := to_global(Vector3(local_x, 0.0, local_z))
	if _terrain != null and _terrain.has_method("height"):
		var hy := float(_terrain.height(wp.x, wp.z))
		if hy > 10.0:
			return to_local(Vector3(wp.x, hy, wp.z)).y
	if is_inside_tree() and get_world_3d() != null:
		var space := get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(wp + Vector3.UP * 45.0, wp + Vector3.DOWN * 45.0, 1)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			return to_local(hit.position).y
	return FALLBACK_FOOT_Y


func _add_mesh(parent: Node3D, node_name: String, mesh: ArrayMesh, mat: Material, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _ensure_assets() -> void:
	if not _mats.is_empty():
		return
	_mats["cloth"] = _make_cloth_mat()
	_mats["ash"] = _make_pbr_mat(TEX_ASH_ALB, TEX_ASH_NRM, TEX_ASH_RGH, COL_ASH, 0.90, 0.0, 0.65)
	_mats["rope"] = _make_pbr_mat(TEX_ROPE_ALB, TEX_ROPE_NRM, TEX_ROPE_RGH, COL_HEMP, 0.96, 0.0, 0.85)
	_mats["iron"] = _make_pbr_mat("", TEX_IRON_NRM, TEX_IRON_RGH, COL_IRON, 0.56, 0.72, 0.45)
	_mats["stone"] = _make_pbr_mat("", TEX_ASH_NRM, TEX_ASH_RGH, COL_STONE, 0.94, 0.0, 0.75)


static func _make_cloth_mat() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = load(TEX_SAIL_ALB) as Texture2D
	mat.normal_enabled = true
	mat.normal_texture = load(TEX_SAIL_NRM) as Texture2D
	mat.normal_scale = 0.40
	mat.roughness = 0.95
	mat.roughness_texture = load(TEX_SAIL_RGH) as Texture2D
	mat.metallic = 0.0
	mat.metallic_specular = 0.08
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.emission_enabled = false
	mat.uv1_scale = Vector3(1.5, 1.5, 1.0)
	return mat


static func _make_pbr_mat(alb: String, nrm: String, rgh: String, tint: Color, rough: float, metal: float, nrm_depth: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	if alb != "":
		mat.albedo_texture = load(alb) as Texture2D
	if nrm != "":
		mat.normal_enabled = true
		mat.normal_texture = load(nrm) as Texture2D
		mat.normal_scale = nrm_depth
	if rgh != "":
		mat.roughness_texture = load(rgh) as Texture2D
	mat.roughness = rough
	mat.metallic = metal
	mat.metallic_specular = 0.14 if metal < 0.1 else 0.45
	mat.emission_enabled = false
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE * 0.45
	return mat


static func _make_banner_mesh(width: float, total_h: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half_w := width * 0.5
	var cols := 8
	var rows := 8
	var verts: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	for j in rows + 1:
		var v := float(j) / float(rows)
		for i in cols + 1:
			var u := float(i) / float(cols)
			var x := lerpf(-half_w, half_w, u)
			var notch := total_h * 0.20 * (1.0 - absf(u * 2.0 - 1.0)) * smoothstep(0.68, 1.0, v)
			var y := -(v * total_h - notch)
			var belly := 0.48 * sin(PI * v) * (1.0 - pow(absf(u * 2.0 - 1.0), 2.5))
			verts.append(Vector3(x, y, belly))
			uvs.append(Vector2(u, v))
	for j in rows:
		var cell_col := COL_TAR if ((j / 2) % 2 == 0) else COL_LINEN
		for i in cols:
			var a := j * (cols + 1) + i
			var b := a + 1
			var c := a + cols + 1
			var d := c + 1
			_add_colored_quad(st, verts[a], verts[b], verts[d], verts[c], uvs[a], uvs[b], uvs[d], uvs[c], cell_col)
	return st.commit()


static func _make_rotor_ash_mesh(rotor_r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w_scale := rotor_r / 7.6
	for i in BLADE_COUNT:
		var a := TAU * float(i) / float(BLADE_COUNT)
		var dir := Vector3(cos(a), sin(a), 0.0)
		_add_cyl(st, dir * 0.65, dir * rotor_r, 0.23, 0.13, 8)
		var side := Vector3(-sin(a), cos(a), 0.0)
		for f: float in [0.36, 0.68, 0.94]:
			var p := dir * (rotor_r * f)
			var w := lerpf(2.2, 4.4, f) * w_scale
			_add_cyl(st, p - side * 0.18, p + side * w, 0.09, 0.07, 6)
	return st.commit()


static func _make_rotor_iron_mesh(rotor_r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st, Vector3(0.0, 0.0, -0.34), Vector3(0.0, 0.0, 0.56), 0.96, 0.90, 12)
	_add_cyl(st, Vector3(0.0, 0.0, 0.56), Vector3(0.0, 0.0, 0.96), 0.45, 0.24, 10)
	for i in BLADE_COUNT:
		var a := TAU * float(i) / float(BLADE_COUNT)
		var dir := Vector3(cos(a), sin(a), 0.0)
		_add_cyl(st, dir * 0.80, dir * 1.50, 0.29, 0.26, 8)
		_add_cyl(st, dir * (rotor_r - 0.50), dir * (rotor_r + 0.16), 0.17, 0.15, 8)
	return st.commit()


static func _make_rotor_rope_mesh(rotor_r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring_r: float in [rotor_r * 0.52, rotor_r * 0.90]:
		var thick := 0.09 if ring_r > rotor_r * 0.7 else 0.07
		for i in BLADE_COUNT:
			var a0 := TAU * float(i) / float(BLADE_COUNT)
			var a1 := TAU * float(i + 1) / float(BLADE_COUNT)
			var p0 := Vector3(cos(a0) * ring_r, sin(a0) * ring_r, 0.0)
			var p1 := Vector3(cos(a1) * ring_r, sin(a1) * ring_r, 0.0)
			_add_cyl(st, p0, p1, thick, thick, 6)
	return st.commit()


static func _make_blade_mesh(rotor_r: float, dark_blade: bool) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r0 := 1.45
	var r1 := rotor_r - 0.22
	var w_scale := rotor_r / 7.6
	var segs_r := 8
	var segs_w := 6
	var verts: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	for j in segs_r + 1:
		var u := float(j) / float(segs_r)
		var r := lerpf(r0, r1, u)
		var width := lerpf(2.20, 4.55, u) * w_scale
		for i in segs_w + 1:
			var v := float(i) / float(segs_w)
			var y := v * width
			var z := -v * lerpf(0.28, 0.85, u) + sin(PI * v) * 0.36 * sin(PI * (0.15 + u * 0.75))
			verts.append(Vector3(r, y, z))
			uvs.append(Vector2(u, v))
	for j in segs_r:
		var cell_col := COL_LINEN
		if dark_blade:
			cell_col = COL_LINEN if j == 4 else COL_TAR
		else:
			cell_col = COL_TAR if ((j / 2) % 2 == 0) else COL_LINEN
		for i in segs_w:
			var a := j * (segs_w + 1) + i
			var b := a + 1
			var c := a + segs_w + 1
			var d := c + 1
			_add_colored_quad(st, verts[a], verts[c], verts[d], verts[b], uvs[a], uvs[c], uvs[d], uvs[b], cell_col)
	return st.commit()


static func _add_colored_quad(
	st: SurfaceTool,
	a: Vector3, b: Vector3, c: Vector3, d: Vector3,
	ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2,
	col: Color,
) -> void:
	var n := (c - a).cross(b - a).normalized()
	if n.length_squared() < 0.01:
		n = Vector3.BACK
	st.set_normal(n)
	st.set_color(col)
	st.set_uv(ua); st.add_vertex(a)
	st.set_uv(ub); st.add_vertex(b)
	st.set_uv(uc); st.add_vertex(c)
	st.set_uv(ua); st.add_vertex(a)
	st.set_uv(uc); st.add_vertex(c)
	st.set_uv(ud); st.add_vertex(d)


static func _add_box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var h := size * 0.5
	var p := [
		center + Vector3(-h.x, -h.y, -h.z),
		center + Vector3(h.x, -h.y, -h.z),
		center + Vector3(h.x, h.y, -h.z),
		center + Vector3(-h.x, h.y, -h.z),
		center + Vector3(-h.x, -h.y, h.z),
		center + Vector3(h.x, -h.y, h.z),
		center + Vector3(h.x, h.y, h.z),
		center + Vector3(-h.x, h.y, h.z),
	]
	var faces := [
		[4, 7, 6, 5],
		[1, 2, 3, 0],
		[5, 6, 2, 1],
		[0, 3, 7, 4],
		[7, 3, 2, 6],
		[0, 4, 5, 1],
	]
	for f: Array in faces:
		var a: Vector3 = p[f[0]]
		var b: Vector3 = p[f[1]]
		var c: Vector3 = p[f[2]]
		var d: Vector3 = p[f[3]]
		var n := (c - a).cross(b - a).normalized()
		st.set_normal(n)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(a)
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(b)
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(c)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(a)
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(c)
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(d)


static func _add_cyl(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, segs: int) -> void:
	var span := b - a
	var length := span.length()
	if length < 0.001:
		return
	var axis := span / length
	var ref := Vector3.UP if absf(axis.y) < 0.92 else Vector3.RIGHT
	var u := axis.cross(ref).normalized()
	var v := u.cross(axis).normalized()
	for i in segs:
		var t0 := TAU * float(i) / float(segs)
		var t1 := TAU * float(i + 1) / float(segs)
		var d0 := u * cos(t0) + v * sin(t0)
		var d1 := u * cos(t1) + v * sin(t1)
		var p0 := a + d0 * ra
		var p1 := a + d1 * ra
		var p2 := b + d1 * rb
		var p3 := b + d0 * rb
		var n := (d0 + d1).normalized()
		st.set_normal(n)
		st.set_uv(Vector2(float(i) / float(segs), 0.0)); st.add_vertex(p0)
		st.set_uv(Vector2(float(i + 1) / float(segs), 0.0)); st.add_vertex(p1)
		st.set_uv(Vector2(float(i + 1) / float(segs), 1.0)); st.add_vertex(p2)
		st.set_uv(Vector2(float(i) / float(segs), 0.0)); st.add_vertex(p0)
		st.set_uv(Vector2(float(i + 1) / float(segs), 1.0)); st.add_vertex(p2)
		st.set_uv(Vector2(float(i) / float(segs), 1.0)); st.add_vertex(p3)
	for cap in [[a, ra, -axis, true], [b, rb, axis, false]]:
		var ctr: Vector3 = cap[0]
		var rad: float = cap[1]
		var n: Vector3 = cap[2]
		var flip: bool = cap[3]
		st.set_normal(n)
		for i in segs:
			var t0 := TAU * float(i) / float(segs)
			var t1 := TAU * float(i + 1) / float(segs)
			var q0 := ctr + (u * cos(t0) + v * sin(t0)) * rad
			var q1 := ctr + (u * cos(t1) + v * sin(t1)) * rad
			st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(ctr)
			if flip:
				st.set_uv(Vector2(0.5 + 0.5 * cos(t1), 0.5 + 0.5 * sin(t1))); st.add_vertex(q1)
				st.set_uv(Vector2(0.5 + 0.5 * cos(t0), 0.5 + 0.5 * sin(t0))); st.add_vertex(q0)
			else:
				st.set_uv(Vector2(0.5 + 0.5 * cos(t0), 0.5 + 0.5 * sin(t0))); st.add_vertex(q0)
				st.set_uv(Vector2(0.5 + 0.5 * cos(t1), 0.5 + 0.5 * sin(t1))); st.add_vertex(q1)
