extends Node3D

# Twin grounded wind-signal gateposts standing 25 m to each side of an Islands Warden rope wheel.
# Origin sits at wheel.mouth under Basis.looking_at(way) (+Z faces the approaching bowl, -Z follows the cable).
# Posts stand bare at spawn; run(true) hoists sails and banner, run(false) coasts down, lowers them,
# folds the spars parallel to the mast, and wraps them in a rolled sail sleeve.
# Each post (including its stone foot) registers as a passable park destructible sized to the foot;
# hitting it topples timber/stone chunks away from the ball like stay_mast.gd without stopping the ball.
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
const FOOT_R := 1.65
const POST_R := 0.42
const TOP_Y := 21.6
const HUB_UP_Y := 19.2
const YARD_UP_OFFSET := -6.1
const YARD_W := 5.6
const BANNER_H := 4.2
const ROTOR_R := 5.4
const BLADE_COUNT := 4
const PLINTH_H := 1.15
const RUBBLE_MAX_H := 0.25
const STOW_HUB_ABOVE_GROUND := 2.6
const STOW_YARD_ABOVE_GROUND := 1.8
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

# Topple debris constants: parts rest on the ground for 6 s, then shrink out cleanly (no popping).
const DEBRIS_FALL := 22.0
const DEBRIS_HOLD_S := 6.0
const DEBRIS_FADE_S := 1.2
const DEBRIS_FLY_S := DEBRIS_HOLD_S + DEBRIS_FADE_S
const DEBRIS_MAX_PARTS := 6
# Cloth sinks this fast at most, and from the top of a raised post it still lies down before it shrinks away.
const FLUTTER_DOWN_MPS := 4.4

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
var _debris_batches: Array[Dictionary] = []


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
	var post_w := (target["node"] as Node3D).to_global(Vector3(0.0, float(target["foot_y"]) + 1.0, 0.0))
	var push := (post_w - point)
	push.y = 0.0
	if push.length_squared() < 0.01:
		push = -global_basis.z
	_play_break_sound(post_w)
	_break_post_visual(best_idx, push.normalized(), 12.0)


func _ready() -> void:
	if not _posts.is_empty():
		return
	_ensure_assets()
	_build_post(-1.0)
	_build_post(1.0)
	_spin_phase = fposmod(absf(global_position.x * 0.13 + global_position.z * 0.07), TAU)
	_sway_t = _spin_phase * 1.7
	_apply_pose()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_settle_all_posts()


func _settle_all_posts() -> void:
	if _destructibles == null or not is_instance_valid(_destructibles):
		return
	if not _destructibles.has_method("settle_broken"):
		return
	for p: Dictionary in _posts:
		var pid := String(p["piece_id"])
		if pid != "" and not bool(p["broken"]):
			_destructibles.settle_broken(pid)


func _process(delta: float) -> void:
	_step_debris(delta)
	if _posts.is_empty():
		return
	var target_spin := _target_spin() if _on else 0.0
	var rate := SPIN_ACCEL if _on else COAST_DECEL
	if not is_equal_approx(_spin_speed, target_spin):
		_spin_speed = move_toward(_spin_speed, target_spin, delta * rate)
	# At run(false), let the last turn run down before the carriage lowers and furls.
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
	var spread := smoothstep(0.20, 0.90, eased)
	var roll_vis := eased < 0.65
	var roll_scale := lerpf(1.0, 0.45, smoothstep(0.15, 0.65, eased))
	for p: Dictionary in _posts:
		if bool(p["broken"]):
			continue
		var carriage: Node3D = p["carriage"]
		var yard: Node3D = p["yard"]
		var rotor: Node3D = p["rotor"]
		var rope_ring: Node3D = p["rope_ring"]
		var furled_roll: Node3D = p["furled_roll"]
		var arms: Array = p["arms"]
		var banner: Node3D = p["banner"]
		var spin_dir: float = p["spin_dir"]
		var foot_y: float = p["foot_y"]
		carriage.position.y = lerpf(foot_y + STOW_HUB_ABOVE_GROUND, HUB_UP_Y, eased)
		yard.position.y = lerpf((foot_y + STOW_YARD_ABOVE_GROUND) - carriage.position.y, YARD_UP_OFFSET, eased)
		# Inwards at the top: left post (side -1) rotates CW (-angle), right post (+1) rotates CCW (+angle).
		rotor.rotation.z = _spin_phase * spin_dir * spread
		rotor.position.z = lerpf(0.0, 0.82, spread)
		rope_ring.visible = spread > 0.30
		rope_ring.scale = Vector3(spread, spread, 1.0)
		var furl := lerpf(0.10, 1.0, spread)
		for arm_row: Dictionary in arms:
			var pivot: Node3D = arm_row["pivot"]
			var up_b: Basis = arm_row["up_basis"]
			var down_b: Basis = arm_row["down_basis"]
			var blade: Node3D = arm_row["blade"]
			pivot.basis = down_b.slerp(up_b, spread)
			blade.scale = Vector3(1.0, furl, 1.0)
			blade.visible = spread > 0.08
		furled_roll.visible = roll_vis
		furled_roll.scale = Vector3(roll_scale, 1.0, roll_scale)
		var drop_y := lerpf(0.16, 1.0, eased)
		var sway := (0.015 if calm else 0.095) * eased
		banner.scale = Vector3(1.0, drop_y, 1.0)
		banner.rotation.x = sin(_sway_t + spin_dir) * sway + 0.05 * eased
		banner.visible = spread > 0.12
		yard.visible = spread > 0.12


func _build_post(side: float) -> void:
	var tag := "Right" if side > 0.0 else "Left"
	var local_x := side * POST_X
	var foot_y := _sample_local_ground_y(local_x, 0.0)
	var post_h := TOP_Y - foot_y

	var post := Node3D.new()
	post.name = tag + "Post"
	post.position = Vector3(local_x, 0.0, 0.0)
	add_child(post)

	# Low rubble stones <= 0.25 m tall left behind after the foot & post shatter.
	var st_rubble := SurfaceTool.new()
	st_rubble.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rubble_specs := [
		[Vector3(0.0, 0.08, 0.0), Vector3(1.25, 0.20, 1.10)],
		[Vector3(1.15, 0.06, 0.72), Vector3(0.84, 0.22, 0.68)],
		[Vector3(-1.20, 0.06, 0.58), Vector3(0.90, 0.20, 0.72)],
		[Vector3(0.42, 0.06, -1.25), Vector3(0.82, 0.21, 0.66)],
		[Vector3(-0.98, 0.07, -0.92), Vector3(0.76, 0.22, 0.70)],
		[Vector3(1.38, 0.05, -0.32), Vector3(0.68, 0.18, 0.62)],
	]
	for spec: Array in rubble_specs:
		var sp: Vector3 = spec[0]
		var sz: Vector3 = spec[1]
		sz.y = minf(sz.y, RUBBLE_MAX_H)
		_add_box(st_rubble, Vector3(sp.x, foot_y + sz.y * 0.5 - 0.04, sp.z), sz)
	var rubble_mi := _add_mesh(post, "Rubble", st_rubble.commit(), _mats["stone"], true)
	rubble_mi.visible = false

	# Entire standing post INCLUDING the stout stone foot breaks together when hit.
	var shaft := Node3D.new()
	shaft.name = tag + "Shaft"
	post.add_child(shaft)

	var st_stone := SurfaceTool.new()
	st_stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_ash := SurfaceTool.new()
	st_ash.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_iron := SurfaceTool.new()
	st_iron.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_rope := SurfaceTool.new()
	st_rope.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Tiered stout stone plinth sunk 1.0 m into terrain so feet never float on slopes.
	_add_cyl(st_stone, Vector3(0.0, foot_y - 1.0, 0.0), Vector3(0.0, foot_y + 0.52, 0.0), FOOT_R, 1.38, 10)
	_add_cyl(st_stone, Vector3(0.0, foot_y + 0.52, 0.0), Vector3(0.0, foot_y + PLINTH_H, 0.0), 1.12, 0.78, 10)
	# Flat surround stones (<= 0.25 m tall so balls roll cleanly over them).
	for spec: Array in rubble_specs:
		var sp: Vector3 = spec[0]
		var sz: Vector3 = spec[1]
		if sp.length() > 0.5:
			_add_box(st_stone, Vector3(sp.x, foot_y + minf(sz.y, RUBBLE_MAX_H) * 0.5 - 0.04, sp.z), Vector3(sz.x, minf(sz.y, RUBBLE_MAX_H), sz.z))

	# Iron collar & 4 anchor straps clamping the mast into the plinth.
	_add_cyl(st_iron, Vector3(0.0, foot_y + PLINTH_H - 0.10, 0.0), Vector3(0.0, foot_y + PLINTH_H + 0.55, 0.0), 0.72, 0.58, 10)
	for i in 4:
		var a := TAU * float(i) / 4.0 + PI * 0.25
		var d := Vector3(cos(a), 0.0, sin(a))
		_add_box(st_iron, d * 0.82 + Vector3(0.0, foot_y + PLINTH_H - 0.25, 0.0), Vector3(0.22, 0.88, 0.22))
	var stay_anchors := [
		Vector3(side * 3.1, foot_y, 0.0),
		Vector3(side * 0.4, foot_y, -3.2),
		Vector3(side * 0.4, foot_y, 3.2),
	]
	for anc: Vector3 in stay_anchors:
		_add_box(st_iron, anc + Vector3(0.0, 0.08, 0.0), Vector3(0.34, 0.82, 0.34))
		_add_cyl(st_ash, anc + Vector3(0.0, 0.25, 0.0), Vector3(0.0, foot_y + 5.6, 0.0), 0.12, 0.10, 6)
		_add_cyl(st_rope, anc + Vector3(0.0, 0.38, 0.0), Vector3(0.0, foot_y + 6.0, 0.0), 0.06, 0.06, 6)

	_add_cyl(st_ash, Vector3(0.0, foot_y + 0.7, 0.0), Vector3(0.0, TOP_Y, 0.0), POST_R + 0.04, 0.21, 10)
	for h_frac: float in [0.22, 0.44, 0.66, 0.88]:
		var hh := lerpf(foot_y + 2.2, TOP_Y - 1.0, h_frac)
		var hr := lerpf(POST_R + 0.04, 0.21, h_frac) + 0.055
		_add_cyl(st_iron, Vector3(0.0, hh - 0.16, 0.0), Vector3(0.0, hh + 0.16, 0.0), hr, hr, 10)
	_add_cyl(st_iron, Vector3(0.0, TOP_Y - 0.12, 0.0), Vector3(0.0, TOP_Y + 0.95, 0.0), 0.26, 0.05, 8)
	_add_mesh(shaft, "Foot", st_stone.commit(), _mats["stone"], true)
	_add_mesh(shaft, "MastAsh", st_ash.commit(), _mats["ash"], true)
	_add_mesh(shaft, "MastIron", st_iron.commit(), _mats["iron"], true)
	_add_mesh(shaft, "MastStays", st_rope.commit(), _mats["rope"], true)

	# Sliding hoist carriage: rotor + folding arms + rolled sail sleeve + sliding lower banner yard.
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

	var furled_roll := _build_furled_roll(carriage)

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
	var st_hub := SurfaceTool.new()
	st_hub.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st_hub, Vector3(0.0, 0.0, -0.34), Vector3(0.0, 0.0, 0.56), 0.96, 0.90, 12)
	_add_cyl(st_hub, Vector3(0.0, 0.0, 0.56), Vector3(0.0, 0.0, 0.96), 0.45, 0.24, 10)
	_add_mesh(rotor, "RotorHub", st_hub.commit(), _mats["iron"], true)
	var rope_ring := _add_mesh(rotor, "RotorRope", _make_rotor_rope_mesh(ROTOR_R), _mats["rope"], true)

	# Each arm folds cleanly straight UP parallel to the mast when stowed inside the furled roll.
	var light_mesh := _make_blade_mesh(ROTOR_R, false)
	var dark_mesh := _make_blade_mesh(ROTOR_R, true)
	var arm_ash_mesh := _make_single_arm_ash_mesh(ROTOR_R)
	var arm_iron_mesh := _make_single_arm_iron_mesh(ROTOR_R)
	var arms: Array[Dictionary] = []
	for i in BLADE_COUNT:
		var a := TAU * float(i) / float(BLADE_COUNT)
		var pivot := Node3D.new()
		pivot.name = "ArmPivot%d" % (i + 1)
		rotor.add_child(pivot)
		_add_mesh(pivot, "SparAsh", arm_ash_mesh, _mats["ash"], true)
		_add_mesh(pivot, "SparIron", arm_iron_mesh, _mats["iron"], true)
		var blade := _add_mesh(pivot, "Sail%d" % (i + 1), dark_mesh if i == 0 else light_mesh, _mats["cloth"], true)
		var up_basis := Basis(Vector3.BACK, a)
		# Folded basis points local +X straight UP (+Y along the mast), tucked neatly against the mast.
		var fold_offset_a := a
		var fold_x := Vector3(0.0, 1.0, 0.0)
		var fold_z := Vector3(cos(fold_offset_a), 0.0, sin(fold_offset_a))
		var fold_y := fold_z.cross(fold_x).normalized()
		var down_basis := Basis(fold_x, fold_y, fold_z)
		pivot.basis = down_basis
		arms.append({
			"pivot": pivot,
			"up_basis": up_basis,
			"down_basis": down_basis,
			"blade": blade,
		})

	var idx := _posts.size()
	var piece_id := _register_breakable(post, tag, foot_y, post_h, idx)
	_posts.append({
		"node": post,
		"shaft": shaft,
		"rubble": rubble_mi,
		"carriage": carriage,
		"yard": yard,
		"rotor": rotor,
		"rope_ring": rope_ring,
		"furled_roll": furled_roll,
		"arms": arms,
		"banner": banner,
		"spin_dir": side,
		"foot_y": foot_y,
		"piece_id": piece_id,
		"broken": false,
	})


# Rolled linen canvas sleeve wrapped with three dark tarred-hemp rope lashings around the folded arms.
func _build_furled_roll(parent: Node3D) -> Node3D:
	var roll := Node3D.new()
	roll.name = "FurledRoll"
	roll.position = Vector3(0.0, 2.75, 0.0)
	parent.add_child(roll)
	var st_cloth := SurfaceTool.new()
	st_cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_colored_cyl(st_cloth, Vector3(0.0, -2.55, 0.0), Vector3(0.0, 2.85, 0.0), 0.78, 0.62, 10, COL_LINEN)
	_add_mesh(roll, "RollCanvas", st_cloth.commit(), _mats["cloth"], true)
	var st_rope := SurfaceTool.new()
	st_rope.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ry: float in [-1.7, 0.15, 2.0]:
		var rr := lerpf(0.80, 0.64, (ry + 2.55) / 5.4) + 0.03
		_add_cyl(st_rope, Vector3(0.0, ry - 0.16, 0.0), Vector3(0.0, ry + 0.16, 0.0), rr, rr, 10)
	_add_mesh(roll, "RollLashings", st_rope.commit(), _mats["rope"], true)
	return roll


func _register_breakable(post: Node3D, tag: String, foot_y: float, post_h: float, idx: int) -> String:
	var dest = _find_destructibles()
	if dest == null or not dest.has_method("add_piece"):
		if _find_ctx() != null:
			push_warning("WheelSign: post %s could not register as breakable (no destructibles on ctx)" % tag)
		return ""
	var foot_w := post.to_global(Vector3(0.0, foot_y, 0.0))
	# Unique per instance so retries against the same destructibles never collide with a broken id.
	var piece_id := "wheel_sign_%s_%d_%d_%d" % [tag.to_lower(), roundi(foot_w.x), roundi(foot_w.z), get_instance_id()]
	var dummy := Node3D.new()
	dummy.name = "WheelSignVisualProxy"
	var self_ref: WeakRef = weakref(self)
	var ok := bool(dest.add_piece({
		"id": piece_id,
		"tier": 2,
		"family": "timber",
		"at": foot_w + Vector3.UP * (post_h * 0.5),
		# Sized to the stout stone foot at the bottom so it breaks where the ball touches what it sees.
		"size": Vector3(FOOT_R * 2.0, post_h, FOOT_R * 2.0),
		"passable": true,
		"scrap_reward": SCRAP_ON_RAM,
		"visual": dummy,
		"on_break": func(_id: String, at_w: Vector3) -> void:
			var me = self_ref.get_ref()
			if is_instance_valid(me):
				me._on_piece_broken(idx, at_w),
	}))
	if not ok:
		dummy.free()
		if _find_ctx() != null:
			push_warning("WheelSign: destructibles.add_piece rejected post %s (%s)" % [tag, piece_id])
		return ""
	return piece_id


func _on_piece_broken(idx: int, at_w: Vector3) -> void:
	if idx < 0 or idx >= _posts.size():
		return
	var p: Dictionary = _posts[idx]
	var post_w := (p["node"] as Node3D).to_global(Vector3(0.0, float(p["foot_y"]) + 1.0, 0.0))
	var push := (post_w - at_w)
	push.y = 0.0
	var spd := 18.0
	var player = _find_player()
	if player != null and "state" in player and player.state != null:
		var v: Vector3 = player.state.velocity
		v.y = 0.0
		if v.length() > 0.5:
			push = v
			spd = v.length()
	if push.length_squared() < 0.01:
		push = -global_basis.z
	_break_post_visual(idx, push.normalized(), spd)


# Replaces the standing post with tumbling stone/timber/rotor chunks flying away from the hit,
# then removes them cleanly after DEBRIS_FLY_S (leaving only flat <= 0.25 m rubble on the ground).
func _break_post_visual(idx: int, push_dir: Vector3, speed_mps: float) -> void:
	if idx < 0 or idx >= _posts.size():
		return
	var p: Dictionary = _posts[idx]
	if bool(p["broken"]):
		return
	p["broken"] = true
	(p["shaft"] as Node3D).visible = false
	(p["rubble"] as MeshInstance3D).visible = true

	var post_node := p["node"] as Node3D
	var foot_y := float(p["foot_y"])
	var holder := Node3D.new()
	holder.name = "BrokenDebris_%d" % idx
	post_node.add_child(holder)

	var dest = _find_destructibles()
	if dest != null and dest.has_method("raise_dust"):
		var foot_w := post_node.to_global(Vector3(0.0, foot_y + 0.3, 0.0))
		dest.raise_dust(foot_w, Vector3(1.8, 0.9, 1.8), "rock", push_dir, 9.0, 12)

	var going := global_basis.inverse() * push_dir
	going.y = 0.0
	going = going.normalized() if going.length_squared() > 0.01 else Vector3.FORWARD
	var aside := going.cross(Vector3.UP).normalized()
	var launch_v := clampf(speed_mps, 7.0, 26.0)
	var calm_k := 0.35 if MotionPrefs.reduced_motion else 1.0
	var rolled := _deploy <= 0.35

	var parts: Array[Dictionary] = []

	# 1. Broken stone plinth chunk (same stone material, low outward bounce).
	var st_foot := SurfaceTool.new()
	st_foot.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st_foot, Vector3(0.0, -0.45, 0.0), Vector3(0.0, 0.45, 0.0), FOOT_R * 0.72, FOOT_R * 0.56, 8)
	var foot_chunk := _add_mesh(holder, "FootChunk", st_foot.commit(), _mats["stone"], true)
	foot_chunk.position = Vector3(0.0, foot_y + 0.55, 0.0)
	parts.append({
		"node": foot_chunk,
		"vel": going * launch_v * 0.36 + aside * 3.2 + Vector3.UP * 5.2,
		"spin_axis": (aside + Vector3.UP * 0.3).normalized(),
		"spin_rad_s": 3.4 * calm_k,
		"gravity": DEBRIS_FALL,
		"drag": 0.25,
		"rest_y": 0.46,
		"flat_y": 0.46,
		"bounce": 0.22,
		"flutter": 0.0,
		"delay": 0.0,
		"roll_on_land": false,
		"flatten_on_land": false,
		"flat_q": Quaternion.IDENTITY,
	})

	# 2-4. Three snapped lengths of this post's own tapered ash wood + iron bands.
	var spans := [
		[foot_y + 0.9, foot_y + 7.2, 0.0, 0.28, 3.8, 1.8],
		[foot_y + 7.2, foot_y + 14.2, 0.08, 0.38, 4.6, 2.4],
		[foot_y + 14.2, TOP_Y, 0.16, 0.50, 5.2, 3.0],
	]
	for si in spans.size():
		var sp: Array = spans[si]
		var y0 := float(sp[0])
		var y1 := float(sp[1])
		var mid_y := (y0 + y1) * 0.5
		var half_len := (y1 - y0) * 0.5
		var r0 := lerpf(POST_R + 0.04, 0.21, clampf((y0 - foot_y) / maxf(TOP_Y - foot_y, 1.0), 0.0, 1.0))
		var r1 := lerpf(POST_R + 0.04, 0.21, clampf((y1 - foot_y) / maxf(TOP_Y - foot_y, 1.0), 0.0, 1.0))
		var seg_node := Node3D.new()
		seg_node.name = "MastLen%d" % (si + 1)
		seg_node.position = Vector3(0.0, mid_y, 0.0)
		holder.add_child(seg_node)
		var st_seg := SurfaceTool.new()
		st_seg.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_cyl(st_seg, Vector3(0.0, -half_len, 0.0), Vector3(0.0, half_len, 0.0), r0, r1, 10)
		_add_mesh(seg_node, "Wood", st_seg.commit(), _mats["ash"], true)
		var st_band := SurfaceTool.new()
		st_band.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_cyl(st_band, Vector3(0.0, -0.16, 0.0), Vector3(0.0, 0.16, 0.0), (r0 + r1) * 0.5 + 0.055, (r0 + r1) * 0.5 + 0.055, 10)
		if si == 2:
			_add_cyl(st_band, Vector3(0.0, half_len - 0.12, 0.0), Vector3(0.0, half_len + 0.95, 0.0), 0.26, 0.05, 8)
		_add_mesh(seg_node, "IronBand", st_band.commit(), _mats["iron"], true)
		var side_sign := 1.0 if si % 2 == 0 else -1.0
		var seg_r := maxf(0.28, (r0 + r1) * 0.5)
		var seg_yaw := (0.45 + float(si) * 0.72) * side_sign
		parts.append({
			"node": seg_node,
			"vel": going * launch_v * float(sp[3]) + aside * side_sign * float(sp[5]) + Vector3.UP * float(sp[4]),
			"spin_axis": (aside + Vector3.UP * side_sign * 0.15).normalized(),
			"spin_rad_s": (1.6 + float(si) * 0.35) * calm_k,
			"gravity": DEBRIS_FALL * 0.88,
			"drag": 0.18,
			"rest_y": seg_r,
			"flat_y": seg_r,
			"bounce": 0.16,
			"flutter": 0.0,
			"delay": float(sp[2]),
			"roll_on_land": false,
			"flatten_on_land": true,
			"flat_q": Quaternion(Vector3.UP, seg_yaw) * Quaternion(Vector3.RIGHT, PI * 0.5),
		})

	if rolled:
		# 5. Broken while rolled down: detach the REAL furled roll; never spawn an open rotor!
		var furled_roll := p["furled_roll"] as Node3D
		if is_instance_valid(furled_roll):
			var roll_xf := furled_roll.global_transform
			furled_roll.reparent(holder, true)
			furled_roll.global_transform = roll_xf
			furled_roll.visible = true
			parts.append({
				"node": furled_roll,
				"vel": going * launch_v * 0.32 + aside * 2.2 + Vector3.UP * 3.8,
				"spin_axis": aside,
				"spin_rad_s": 2.2 * calm_k,
				"gravity": DEBRIS_FALL * 0.85,
				"drag": 0.22,
				"rest_y": 0.78,
				"flat_y": 0.78,
				"bounce": 0.18,
				"flutter": 0.0,
				"delay": 0.06,
				"roll_on_land": false,
				"flatten_on_land": true,
				"flat_q": Quaternion(Vector3.UP, 0.35) * Quaternion(Vector3.RIGHT, PI * 0.5),
			})
	else:
		# 5. Real rotor comes off as ONE turning piece, sails slightly tattered, sailing away & rolling on rim.
		var rotor := p["rotor"] as Node3D
		if is_instance_valid(rotor):
			var r_xf := rotor.global_transform
			rotor.reparent(holder, true)
			rotor.global_transform = r_xf
			rotor.visible = true
			# Tatter two sails lightly using their existing meshes (no new textures/models).
			var arms: Array = p["arms"]
			if arms.size() >= 3:
				(arms[0]["blade"] as Node3D).scale = Vector3(0.92, 0.72, 1.0)
				(arms[2]["blade"] as Node3D).scale = Vector3(0.86, 0.65, 1.0)
			var out_sign := float(p["spin_dir"])
			parts.append({
				"node": rotor,
				"vel": going * (launch_v * 0.32 + 3.0) + aside * (3.8 * out_sign) + Vector3.UP * 3.8,
				"spin_axis": (rotor.basis.z.normalized() if rotor.basis.z.length_squared() > 0.01 else Vector3.BACK),
				"spin_rad_s": maxf(2.6, absf(_spin_speed)) * out_sign * calm_k,
				"gravity": DEBRIS_FALL * 0.90,
				"drag": 0.14,
				"rest_y": ROTOR_R * 0.90,
				"flat_y": 0.42,
				"bounce": 0.18,
				"flutter": 0.0,
				"delay": 0.10,
				"roll_on_land": true,
				"flatten_on_land": true,
				"flat_q": Quaternion(Vector3.UP, 0.35 * out_sign) * Quaternion(Vector3.RIGHT, -PI * 0.5),
			})
		# 6. Real striped banner tears loose and flutters down slowly.
		var banner := p["banner"] as Node3D
		if is_instance_valid(banner):
			var b_xf := banner.global_transform
			banner.reparent(holder, true)
			banner.global_transform = b_xf
			banner.visible = true
			parts.append({
				"node": banner,
				"vel": going * (launch_v * 0.20 + 2.0) + aside * 3.6 + Vector3.UP * 3.2,
				"spin_axis": Vector3.RIGHT,
				"spin_rad_s": 0.9 * calm_k,
				"gravity": 5.2,
				"drag": 1.45,
				# It hangs from its yard: its hem meets the ground first, and then it folds down.
				"rest_y": BANNER_H * 0.9,
				"flat_y": 0.22,
				"bounce": 0.0,
				"flutter": 2.4 * calm_k,
				"delay": 0.12,
				"roll_on_land": false,
				"flatten_on_land": true,
				"flat_q": Quaternion(Vector3.UP, -0.25) * Quaternion(Vector3.RIGHT, PI * 0.5),
			})

	_launch_parts(holder, foot_y, parts)


# Reusable list-based ballistic thrower (takes generic part dictionaries, no post-specific names).
# Each part lands on the ground under itself: a deck slopes. `foot_y` stands in only where the ground has no height.
func _launch_parts(holder: Node3D, foot_y: float, entries: Array[Dictionary]) -> void:
	var count := mini(entries.size(), DEBRIS_MAX_PARTS)
	var active: Array[Dictionary] = []
	for i in count:
		var row: Dictionary = entries[i].duplicate()
		row["grounded"] = false
		row["base_scale"] = (row["node"] as Node3D).scale
		row["phase"] = float(i) * 1.37
		row["lies"] = false
		active.append(row)
	_debris_batches.append({"holder": holder, "foot_y": foot_y, "parts": active, "age": 0.0})


func _step_debris(delta: float) -> void:
	for i in range(_debris_batches.size() - 1, -1, -1):
		var batch: Dictionary = _debris_batches[i]
		var age := float(batch["age"]) + delta
		batch["age"] = age
		var foot_y := float(batch["foot_y"])
		var shrink := clampf(1.0 - smoothstep(DEBRIS_HOLD_S, DEBRIS_FLY_S, age), 0.01, 1.0)
		for row: Dictionary in batch["parts"]:
			var view := row["node"] as Node3D
			if not is_instance_valid(view):
				continue
			if age < float(row["delay"]):
				continue
			# A part that lies still keeps the ground it has.
			if not bool(row["lies"]):
				row["ground_y"] = _debris_ground_y(view.global_position, foot_y)
			var ground_y := float(row["ground_y"])
			var min_y := ground_y + float(row["rest_y"])
			var vel: Vector3 = row["vel"]
			var spin_r: float = float(row["spin_rad_s"])
			var grounded := bool(row["grounded"])
			if not grounded:
				var drag: float = float(row["drag"])
				if drag > 0.0:
					vel.x *= exp(-drag * delta)
					vel.z *= exp(-drag * delta)
				vel.y -= float(row["gravity"]) * delta
				if drag > 0.5 and vel.y < -FLUTTER_DOWN_MPS:
					vel.y = move_toward(vel.y, -FLUTTER_DOWN_MPS, 12.0 * delta)
				var flutter: float = float(row["flutter"])
				if flutter > 0.0:
					var ph := float(row["phase"])
					view.position.x += sin(age * 3.8 + ph) * flutter * delta
					view.rotation.z = sin(age * 2.9 + ph) * 0.28 * clampf(flutter / 2.4, 0.2, 1.0)
				view.position += vel * delta
				var axis: Vector3 = row["spin_axis"]
				if axis.length_squared() > 0.01 and absf(spin_r) > 0.01:
					view.rotate(axis.normalized(), spin_r * delta)
				if view.position.y <= min_y:
					view.position.y = min_y
					var bounce: float = float(row["bounce"])
					if vel.y < -2.4 and bounce > 0.01:
						vel.y = -vel.y * bounce
						vel.x *= 0.65
						vel.z *= 0.65
						spin_r *= 0.65
					else:
						grounded = true
						vel.y = 0.0
						if not bool(row["roll_on_land"]):
							vel.x = 0.0
							vel.z = 0.0
							spin_r = 0.0
			else:
				var rolling_fast := false
				if bool(row["roll_on_land"]):
					vel.x *= exp(-1.6 * delta)
					vel.z *= exp(-1.6 * delta)
					view.position.x += vel.x * delta
					view.position.z += vel.z * delta
					spin_r *= exp(-1.6 * delta)
					rolling_fast = Vector2(vel.x, vel.z).length() > 1.8
					var axis2: Vector3 = row["spin_axis"]
					if axis2.length_squared() > 0.01 and absf(spin_r) > 0.05:
						view.rotate(axis2.normalized(), spin_r * delta)
				var flat_y := float(row.get("flat_y", row["rest_y"]))
				if bool(row["flatten_on_land"]) and not rolling_fast:
					if not row.has("tilt"):
						row["tilt"] = _debris_tilt(view.global_position, foot_y)
					var flat_q: Quaternion = (row["tilt"] as Quaternion) * (row.get("flat_q", Quaternion(Vector3.RIGHT, PI * 0.5)) as Quaternion)
					view.basis = Basis(view.basis.get_rotation_quaternion().slerp(flat_q, minf(1.0, delta * 3.5)))
					view.position.y = lerpf(view.position.y, ground_y + flat_y, minf(1.0, delta * 3.5))
				else:
					view.position.y = maxf(view.position.y, min_y)
			row["vel"] = vel
			row["spin_rad_s"] = spin_r
			row["grounded"] = grounded
			row["lies"] = grounded and Vector2(vel.x, vel.z).length_squared() < 0.0001
			view.scale = (row["base_scale"] as Vector3) * shrink
		if age >= DEBRIS_FLY_S:
			(batch["holder"] as Node).queue_free()
			_debris_batches.remove_at(i)


# The height of the ground under a place in the world, in this sign's own space.
func _debris_ground_y(at: Vector3, foot_y: float) -> float:
	var terr = _find_terrain()
	var high := float(terr.height(at.x, at.z)) if terr != null and terr.has_method("height") else NAN
	return to_local(Vector3(at.x, high, at.z)).y if is_finite(high) else foot_y


# How the ground leans there, so that a long part lies along it and not in it.
func _debris_tilt(at: Vector3, foot_y: float) -> Quaternion:
	var right := global_basis.x.normalized()
	var back := global_basis.z.normalized()
	var x_rise := (_debris_ground_y(at + right, foot_y) - _debris_ground_y(at - right, foot_y)) * 0.5
	var z_rise := (_debris_ground_y(at + back, foot_y) - _debris_ground_y(at - back, foot_y)) * 0.5
	var lean := Vector3(-x_rise, 1.0, -z_rise).normalized()
	# At the edge of a deck the two sides are far apart: that is no slope.
	return Quaternion(Vector3.UP, lean) if lean.y > 0.8 else Quaternion.IDENTITY


func _find_ctx():
	var n: Node = self
	while n != null:
		if "ctx" in n and n.ctx != null:
			return n.ctx
		n = n.get_parent()
	return null


func _find_destructibles():
	if _destructibles != null and is_instance_valid(_destructibles):
		return _destructibles
	var c = _find_ctx()
	if c != null and c.get("destructibles") != null:
		_destructibles = c.get("destructibles")
		return _destructibles
	return null


func _find_terrain():
	if _terrain != null:
		return _terrain
	var c = _find_ctx()
	if c != null and c.get("terrain") != null:
		_terrain = c.get("terrain")
		return _terrain
	return null


func _find_player():
	var c = _find_ctx()
	if c != null and c.get("player") != null:
		return c.get("player")
	return null


func _play_break_sound(at_w: Vector3) -> void:
	var n: Node = self
	while n != null:
		if "presentation" in n and n.presentation != null and n.presentation.audio != null:
			n.presentation.audio.play_at("slammed", at_w, 0.0, 0.9, "SFX", "smash_crack")
			return
		n = n.get_parent()


func _sample_local_ground_y(local_x: float, local_z: float) -> float:
	var wp := to_global(Vector3(local_x, 0.0, local_z))
	var terr = _find_terrain()
	if terr != null and terr.has_method("height"):
		var hy := float(terr.height(wp.x, wp.z))
		if is_finite(hy):
			return to_local(Vector3(wp.x, hy, wp.z)).y
	var has_ctx := _find_ctx() != null
	if is_inside_tree() and get_world_3d() != null:
		var space := get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(wp + Vector3.UP * 45.0, wp + Vector3.DOWN * 45.0, 1)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			if has_ctx:
				push_warning("WheelSign: ctx.terrain missing or non-finite at (%.1f, %.1f); using physics ray fallback" % [wp.x, wp.z])
			return to_local(hit.position).y
	if has_ctx:
		push_warning("WheelSign: no terrain or ground hit at (%.1f, %.1f); falling back to %.2f" % [wp.x, wp.z, FALLBACK_FOOT_Y])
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


static func _make_single_arm_ash_mesh(rotor_r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w_scale := rotor_r / 7.6
	_add_cyl(st, Vector3(0.65, 0.0, 0.0), Vector3(rotor_r, 0.0, 0.0), 0.23, 0.13, 8)
	for f: float in [0.36, 0.68, 0.94]:
		var x := rotor_r * f
		var w := lerpf(2.2, 4.4, f) * w_scale
		_add_cyl(st, Vector3(x, -0.18, 0.0), Vector3(x, w, 0.0), 0.09, 0.07, 6)
	return st.commit()


static func _make_single_arm_iron_mesh(rotor_r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_cyl(st, Vector3(0.80, 0.0, 0.0), Vector3(1.50, 0.0, 0.0), 0.29, 0.26, 8)
	_add_cyl(st, Vector3(rotor_r - 0.50, 0.0, 0.0), Vector3(rotor_r + 0.16, 0.0, 0.0), 0.17, 0.15, 8)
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


static func _add_colored_cyl(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, segs: int, col: Color) -> void:
	st.set_color(col)
	_add_cyl(st, a, b, ra, rb, segs)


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
