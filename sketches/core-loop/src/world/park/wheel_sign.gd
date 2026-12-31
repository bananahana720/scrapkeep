extends Node3D

# Twin grounded wind-signal gateposts standing 25 m to each side of an Islands Warden rope wheel.
# Origin sits at wheel.mouth under Basis.looking_at(way) (+Z faces the approaching bowl, -Z follows the cable).
# Posts stand bare at spawn; run(true) hoists sails and banner, run(false) coasts down, lowers them,
# folds the spars parallel to the mast, and wraps them in a rolled sail sleeve.
# Each post registers as two passable park destructibles, its mast and its stone foot, each as wide as it is drawn;
# hitting either breaks both and topples timber/stone chunks away from the ball like stay_mast.gd without stopping the ball.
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
const STONE := preload("res://assets/shaders/gate_stone.gdshader")
# The dust of a broken post, two clouds at a time: at which angle to the ball's way, from how far off, and how fast. No two
# are alike, so it bursts and does not stand in two heaps.
const DUST: Array[Vector3] = [Vector3(-1.25, 1.6, 21.0), Vector3(-0.7, 3.4, 13.0), Vector3(0.95, 2.4, 26.0), Vector3(1.6, 1.2, 12.0), Vector3(0.55, 4.6, 17.0)]
const TEX_IRON_NRM := "res://assets/textures/pbr/w3_cast_bronze_normal.png"
const TEX_IRON_RGH := "res://assets/textures/pbr/w3_cast_bronze_roughness.png"

# High-contrast neutral signal tones: raw linen + deep tarred charcoal, weathered ash, stone, iron.
# No red, no amber, no teal, no glow.
const COL_LINEN := Color(0.96, 0.93, 0.85)
const COL_TAR := Color(0.11, 0.11, 0.10)
const COL_IRON := Color(0.17, 0.18, 0.19)
const COL_ASH := Color(0.76, 0.70, 0.59)
const COL_HEMP := Color(0.30, 0.26, 0.20)
# Where the wood has torn it is paler than its weathered outside.
const COL_TORN := Color(0.92, 0.80, 0.62)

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
# What a ball breaks: half as wide as this the mast up to its top, and the foot up to its step. Nowhere is it more than
# 0.4 m from what is drawn.
const MAST_HALF := 0.40
const FOOT_HALF := 1.20
const STEP_H := 0.52
# So much of the mast goes to splinters where the ball goes through. What falls comes from above the ball and the lens.
const SPLINTERS_TO_M := 4.5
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

# Topple debris constants: parts rest on the ground until 6 s are over, then shrink out cleanly (no popping).
const DEBRIS_FALL := 22.0
const DEBRIS_HOLD_S := 6.0
const DEBRIS_FADE_S := 1.2
const DEBRIS_FLY_S := DEBRIS_HOLD_S + DEBRIS_FADE_S
const DEBRIS_MAX_PARTS := 6
# Cloth sinks this fast, and from the top of a raised post it still lies down before it shrinks away.
const FLUTTER_DOWN_MPS := 4.4
# Where each part comes to lie: so far on along the ball's way, and so far beside it. The post falls the way the ball goes, but
# nothing falls into the ball's own lane, where the lens follows it, and no part lies on another one.
const LIES_AT := {
	"foot": Vector2(3.2, 3.6),
	"mast": [Vector2(8.0, -4.4), Vector2(13.5, 4.6), Vector2(19.5, -5.6)],
	"roll": Vector2(5.5, -8.4),
	"rotor": Vector2(23.0, 11.5),
	"banner": Vector2(8.0, -11.0),
}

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
	if dest != null and dest.has_method("settle_broken"):
		for pid: String in target["piece_ids"]:
			dest.settle_broken(pid)
	var post_w := (target["node"] as Node3D).to_global(Vector3(0.0, float(target["foot_y"]) + 1.0, 0.0))
	var push := (post_w - point)
	push.y = 0.0
	if push.length_squared() < 0.01:
		push = -global_basis.z
	_play_break_sound(post_w)
	_break_post_visual(best_idx, push.normalized())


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
		if not bool(p["broken"]):
			for pid: String in p["piece_ids"]:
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
		_add_rock(st_rubble, Vector3(sp.x, foot_y + sz.y * 0.5 - 0.04, sp.z), sz, sp.x + sp.z)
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
	_add_cyl(st_stone, Vector3(0.0, foot_y - 1.0, 0.0), Vector3(0.0, foot_y + STEP_H, 0.0), FOOT_R, 1.38, 10)
	_add_cyl(st_stone, Vector3(0.0, foot_y + STEP_H, 0.0), Vector3(0.0, foot_y + PLINTH_H, 0.0), 0.82, 0.70, 10)
	# Flat surround stones (<= 0.25 m tall so balls roll cleanly over them).
	for spec: Array in rubble_specs:
		var sp: Vector3 = spec[0]
		var sz: Vector3 = spec[1]
		if sp.length() > 0.5:
			_add_rock(st_stone, Vector3(sp.x, foot_y + minf(sz.y, RUBBLE_MAX_H) * 0.5 - 0.04, sp.z), Vector3(sz.x, minf(sz.y, RUBBLE_MAX_H), sz.z), sp.x + sp.z)

	# Iron collar & 4 anchor straps clamping the mast into the plinth.
	_add_cyl(st_iron, Vector3(0.0, foot_y + PLINTH_H - 0.10, 0.0), Vector3(0.0, foot_y + PLINTH_H + 0.55, 0.0), 0.66, 0.56, 10)
	for i in 4:
		var a := TAU * float(i) / 4.0 + PI * 0.25
		var d := Vector3(cos(a), 0.0, sin(a))
		_add_box(st_iron, d * 0.68 + Vector3(0.0, foot_y + PLINTH_H - 0.25, 0.0), Vector3(0.22, 0.88, 0.22))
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
	var piece_ids := [
		_register_breakable(post, "wheel_sign_" + tag.to_lower(), "timber", foot_y, Vector3(MAST_HALF * 2.0, post_h, MAST_HALF * 2.0), idx),
		_register_breakable(post, "wheel_foot_" + tag.to_lower(), "rock", foot_y, Vector3(FOOT_HALF * 2.0, STEP_H, FOOT_HALF * 2.0), idx),
	].filter(func(id: String) -> bool: return id != "")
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
		"piece_ids": piece_ids,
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


func _register_breakable(post: Node3D, kind: String, family: String, foot_y: float, size: Vector3, idx: int) -> String:
	var dest = _find_destructibles()
	if dest == null or not dest.has_method("add_piece"):
		if _find_ctx() != null:
			push_warning("WheelSign: post %s could not register as breakable (no destructibles on ctx)" % kind)
		return ""
	var foot_w := post.to_global(Vector3(0.0, foot_y, 0.0))
	# Named by its place and by how many stood there before it: after a retry the park still knows the broken ones.
	var place := "%s_%d_%d" % [kind, roundi(foot_w.x), roundi(foot_w.z)]
	var stood := 1
	while dest.has_piece("%s_%d" % [place, stood]):
		stood += 1
	var piece_id := "%s_%d" % [place, stood]
	var dummy := Node3D.new()
	dummy.name = "WheelSignVisualProxy"
	var self_ref: WeakRef = weakref(self)
	var ok := bool(dest.add_piece({
		"id": piece_id,
		"tier": 2,
		"family": family,
		"at": foot_w + Vector3.UP * (size.y * 0.5),
		"size": size,
		"yaw_deg": rad_to_deg(global_basis.get_euler().y),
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
			push_warning("WheelSign: destructibles.add_piece rejected post %s (%s)" % [kind, piece_id])
		return ""
	return piece_id


func _on_piece_broken(idx: int, at_w: Vector3) -> void:
	if idx < 0 or idx >= _posts.size():
		return
	var p: Dictionary = _posts[idx]
	# The mast and its foot are one thing: with the one the other is gone, and it pays once.
	if not bool(p["broken"]):
		for pid: String in p["piece_ids"]:
			_destructibles.settle_broken(pid)
	var post_w := (p["node"] as Node3D).to_global(Vector3(0.0, float(p["foot_y"]) + 1.0, 0.0))
	var push := (post_w - at_w)
	push.y = 0.0
	var player = _find_player()
	if player != null and "state" in player and player.state != null:
		var v: Vector3 = player.state.velocity
		v.y = 0.0
		if v.length() > 0.5:
			push = v
	if push.length_squared() < 0.01:
		push = -global_basis.z
	_break_post_visual(idx, push.normalized())


# Replaces the standing post with tumbling stone/timber/rotor chunks flying away from the hit,
# then removes them cleanly after DEBRIS_FLY_S (leaving only flat <= 0.25 m rubble on the ground).
func _break_post_visual(idx: int, push_dir: Vector3) -> void:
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
		# It rolls away to both sides, so the lane the ball flies on is free, and the lens behind it.
		for burst: Vector3 in DUST:
			var out := push_dir.rotated(Vector3.UP, burst.x)
			dest.raise_dust(foot_w + out * burst.y, Vector3(1.5, 0.9, 2.6), "rock", out, burst.z, 2, true)

	var going := global_basis.inverse() * push_dir
	going.y = 0.0
	going = going.normalized() if going.length_squared() > 0.01 else Vector3.FORWARD
	var aside := going.cross(Vector3.UP).normalized()
	# Across the ball's way, up, and back along it.
	var lane := Basis(aside, Vector3.UP, -going)
	# The wheel of sails falls away from the cable's own wheel.
	var hand := 1.0 if aside.x * float(p["spin_dir"]) >= 0.0 else -1.0
	var lies := func(at: Vector2) -> Vector3: return going * at.x + aside * at.y * hand
	var along_it := func(yaw: float) -> Quaternion: return (lane * Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -PI * 0.5)).get_rotation_quaternion()
	var parts: Array[Dictionary] = []

	# 1. What is left whole of the stone foot.
	var st_foot := SurfaceTool.new()
	st_foot.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_rock(st_foot, Vector3.ZERO, Vector3(1.7, 0.95, 1.4), 4.0)
	var foot_chunk := _add_mesh(holder, "FootChunk", st_foot.commit(), _mats["stone"], true)
	foot_chunk.position = Vector3(0.0, foot_y + 0.55, 0.0)
	parts.append({"node": foot_chunk, "lies": lies.call(LIES_AT.foot), "flat_q": lane.get_rotation_quaternion(), "up_mps": 4.0, "turns": 1.0})

	# 2-4. Three snapped lengths of this post's own tapered ash wood + iron bands.
	var low := foot_y + SPLINTERS_TO_M
	for si in 3:
		var y0 := lerpf(low, TOP_Y, si / 3.0)
		var y1 := lerpf(low, TOP_Y, (si + 1) / 3.0)
		var half_len := (y1 - y0) * 0.5
		var r0 := lerpf(POST_R + 0.04, 0.21, clampf((y0 - foot_y) / maxf(TOP_Y - foot_y, 1.0), 0.0, 1.0))
		var r1 := lerpf(POST_R + 0.04, 0.21, clampf((y1 - foot_y) / maxf(TOP_Y - foot_y, 1.0), 0.0, 1.0))
		var seg_node := Node3D.new()
		seg_node.name = "MastLen%d" % (si + 1)
		seg_node.position = Vector3(0.0, (y0 + y1) * 0.5, 0.0)
		holder.add_child(seg_node)
		var st_seg := SurfaceTool.new()
		st_seg.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_torn := SurfaceTool.new()
		st_torn.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_snapped_log(st_seg, st_torn, half_len, r0, r1, float(si) * 2.3, si < 2)
		_add_mesh(seg_node, "Wood", st_seg.commit(), _mats["ash"], true)
		_add_mesh(seg_node, "Torn", st_torn.commit(), _mats["torn"], true)
		var st_band := SurfaceTool.new()
		st_band.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_cyl(st_band, Vector3(0.0, -0.16, 0.0), Vector3(0.0, 0.16, 0.0), (r0 + r1) * 0.5 + 0.055, (r0 + r1) * 0.5 + 0.055, 10)
		if si == 2:
			_add_cyl(st_band, Vector3(0.0, half_len - 0.12, 0.0), Vector3(0.0, half_len + 0.95, 0.0), 0.26, 0.05, 8)
		_add_mesh(seg_node, "IronBand", st_band.commit(), _mats["iron"], true)
		parts.append({"node": seg_node, "lies": lies.call(LIES_AT.mast[si]), "flat_q": along_it.call([0.16, -0.22, 0.10][si] * hand),
				"up_mps": 3.0 + si, "delay": 0.05 * si})

	if _deploy <= 0.35:
		# 5. Broken while rolled down: detach the REAL furled roll; never spawn an open rotor!
		_let_go(p["furled_roll"], holder)
		parts.append({"node": p["furled_roll"], "lies": lies.call(LIES_AT.roll), "flat_q": along_it.call(-0.12 * hand), "up_mps": 4.0, "delay": 0.04})
	else:
		# 5. Real rotor comes off as ONE turning piece, sails slightly tattered.
		_let_go(p["rotor"], holder)
		var arms: Array = p["arms"]
		(arms[0]["blade"] as Node3D).scale = Vector3(0.92, 0.72, 1.0)
		(arms[2]["blade"] as Node3D).scale = Vector3(0.86, 0.65, 1.0)
		parts.append({"node": p["rotor"], "lies": lies.call(LIES_AT.rotor), "flat_q": along_it.call(0.35), "up_mps": 4.0, "delay": 0.10,
				"spins": maxf(2.6, absf(_spin_speed)) * float(p["spin_dir"])})
		# 6. Real striped banner tears loose, flutters down slowly and folds down when its hem meets the ground.
		_let_go(p["banner"], holder)
		parts.append({"node": p["banner"], "lies": lies.call(LIES_AT.banner), "flat_q": (lane * Basis(Vector3.RIGHT, PI * 0.5)).get_rotation_quaternion(),
				"delay": 0.12, "flutters": true})

	_launch_parts(holder, foot_y, parts)


# It hangs on the post no longer, and stays where it is until it is thrown.
static func _let_go(part: Node3D, holder: Node3D) -> void:
	var was := part.global_transform
	part.reparent(holder, true)
	part.global_transform = was
	part.visible = true


# Throws each part so that it comes to lie on the ground at `lies`, turned as `flat_q`. Its whole way is known when it is
# thrown, so it is the same at every rate. `foot_y` stands in only where the ground has no height.
func _launch_parts(holder: Node3D, foot_y: float, entries: Array[Dictionary]) -> void:
	for i in mini(entries.size(), DEBRIS_MAX_PARTS):
		var row := entries[i]
		var view := row["node"] as Node3D
		row["phase"] = float(i) * 1.37
		row["base_scale"] = view.scale
		row["from"] = view.position
		row["from_q"] = view.basis.get_rotation_quaternion()
		row["box"] = _box_of(view)
		row["to"] = (row["lies"] as Vector3) * Vector3(1, 0, 1)
		var there := holder.to_global(row["to"])
		var tilt := _debris_tilt(there, foot_y)
		row["lean"] = tilt * Vector3.UP
		row["flat_q"] = tilt * (row["flat_q"] as Quaternion)
		row["to"] += Vector3.UP * (_debris_ground_y(there, foot_y) + _stands_over(row, Basis(row["flat_q"])))
		var drop: float = row["from"].y - row["to"].y
		var up: float = row.get("up_mps", 0.0)
		if row.has("flutters"):
			row["lands_s"] = maxf(drop / FLUTTER_DOWN_MPS, 0.4)
		else:
			row["lands_s"] = (up + sqrt(maxf(up * up + 2.0 * DEBRIS_FALL * drop, 0.0))) / DEBRIS_FALL
	_debris_batches.append({"holder": holder, "foot_y": foot_y, "parts": entries.slice(0, DEBRIS_MAX_PARTS), "age": 0.0})


# All that is drawn of a part, in its own space.
static func _box_of(part: Node3D) -> AABB:
	var out := AABB()
	for view: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false) + ([part] if part is MeshInstance3D else []):
		if view.is_visible_in_tree():
			var here := part.global_transform.affine_inverse() * view.global_transform * view.get_aabb()
			out = here if out.size == Vector3.ZERO else out.merge(here)
	return out


# How high over the ground a part turned like this has its middle when it just touches it.
static func _stands_over(row: Dictionary, turned: Basis) -> float:
	var box: AABB = row["box"]
	var lean: Vector3 = row["lean"]
	var least := 0.0
	for i in 8:
		least = minf(least, (turned * box.get_endpoint(i)).dot(lean))
	return -least / lean.y


func _step_debris(delta: float) -> void:
	for i in range(_debris_batches.size() - 1, -1, -1):
		var batch: Dictionary = _debris_batches[i]
		var age := float(batch["age"]) + delta
		batch["age"] = age
		var shrink := clampf(1.0 - smoothstep(DEBRIS_HOLD_S, DEBRIS_FLY_S, age), 0.01, 1.0)
		for row: Dictionary in batch["parts"]:
			if is_instance_valid(row["node"]):
				_pose_part(row, age - float(row.get("delay", 0.0)), shrink, float(batch["foot_y"]))
		if age >= DEBRIS_FLY_S:
			(batch["holder"] as Node).queue_free()
			_debris_batches.remove_at(i)


# `since`: how long ago it was thrown.
func _pose_part(row: Dictionary, since: float, shrink: float, foot_y: float) -> void:
	if since < 0.0:
		return
	var view := row["node"] as Node3D
	var calm := 0.35 if MotionPrefs.reduced_motion else 1.0
	var lands_s: float = row["lands_s"]
	var share := minf(since / lands_s, 1.0)
	var from: Vector3 = row["from"]
	var to: Vector3 = row["to"]
	var at := from.lerp(to, share)
	var falls := share
	if row.has("flutters"):
		falls = smoothstep(0.55, 1.0, share)
		at += Vector3(sin(since * 3.8 + float(row["phase"])), 0.0, 0.0) * 0.6 * calm * sin(PI * share)
	else:
		var t := minf(since, lands_s)
		at.y = from.y + float(row["up_mps"]) * t - 0.5 * DEBRIS_FALL * t * t
	var turned := Basis((row["from_q"] as Quaternion).slerp(row["flat_q"], falls))
	if row.has("turns"):
		turned = Basis(turned.x, TAU * float(row["turns"]) * share) * turned
	if row.has("spins"):
		# It turns on while it falls, slower and slower.
		turned = turned * Basis(Vector3.BACK, float(row["spins"]) * calm * lands_s * (share - 0.5 * share * share))
	view.basis = turned
	if share < 1.0:
		var ground := _debris_ground_y(view.get_parent_node_3d().to_global(at), foot_y)
		at.y = maxf(at.y, ground + _stands_over(row, turned))
	else:
		# It jumps once more, a little, and lies.
		var after := since - lands_s
		if not row.has("flutters"):
			at.y += 0.22 * calm * absf(sin(TAU * 1.6 * after)) * exp(-7.0 * after)
		at.y -= _stands_over(row, turned) * (1.0 - shrink)
	view.position = at
	view.scale = (row["base_scale"] as Vector3) * shrink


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


func _find_ctx() -> Variant:
	var n: Node = self
	while n != null:
		if "ctx" in n and n.ctx != null:
			return n.ctx
		n = n.get_parent()
	return null


func _find_destructibles() -> Variant:
	if _destructibles != null and is_instance_valid(_destructibles):
		return _destructibles
	var c = _find_ctx()
	if c != null and c.get("destructibles") != null:
		_destructibles = c.get("destructibles")
		return _destructibles
	return null


func _find_terrain() -> Variant:
	if _terrain != null:
		return _terrain
	var c = _find_ctx()
	if c != null and c.get("terrain") != null:
		_terrain = c.get("terrain")
		return _terrain
	return null


func _find_player() -> Variant:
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
	_mats["torn"] = _make_pbr_mat(TEX_ASH_ALB, TEX_ASH_NRM, TEX_ASH_RGH, COL_TORN, 0.94, 0.0, 1.0)
	_mats["stone"] = ShaderMaterial.new()
	_mats["stone"].shader = STONE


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


# A broken stone of this size: no two of its faces are alike. `seed_m` makes it another one.
static func _add_rock(st: SurfaceTool, center: Vector3, size: Vector3, seed_m: float) -> void:
	var rows := 6
	var sides := 9
	var points: Array[Vector3] = []
	var box := AABB()
	for j in rows + 1:
		for i in sides:
			var a := TAU * (i + 0.5 * (j % 2)) / sides
			var b := PI * j / rows
			var d := Vector3(sin(b) * cos(a), cos(b), sin(b) * sin(a))
			# Between a ball and a block, and knocked off here and there. At its two ends all points of a row are one.
			d /= pow(maxf(absf(d.x), maxf(absf(d.y), absf(d.z))), 0.75)
			var k := 0.0 if j in [0, rows] else float(i)
			d *= 0.84 + 0.16 * sin(k * 2.7 + j * 1.9 + seed_m * 5.3) * cos(k * 1.3 - j * 2.3 + seed_m)
			points.append(d)
			box = AABB(d, Vector3.ZERO) if points.size() == 1 else box.expand(d)
	for i in points.size():
		points[i] = center + (points[i] - box.get_center()) / box.size * size
	for j in rows:
		for i in sides:
			var n := (i + 1) % sides
			var a := points[j * sides + i]
			var b := points[j * sides + n]
			var c := points[(j + 1) * sides + i]
			var d := points[(j + 1) * sides + n]
			if j % 2 == 0:
				_add_facet(st, a, b, c, center)
				_add_facet(st, b, d, c, center)
			else:
				_add_facet(st, a, b, d, center)
				_add_facet(st, a, d, c, center)


# A flat face that is seen from the side away from `inside`.
static func _add_facet(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, inside: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 0.0000001:
		return
	if n.dot((a + b + c) / 3.0 - inside) < 0.0:
		n = -n
		var was := b
		b = c
		c = was
	st.set_normal(n.normalized())
	for at: Vector3 in [a, b, c]:
		st.set_uv(Vector2(at.x, at.z))
		st.add_vertex(at)


# A length of the mast along y, torn off at its lower end, and at its upper end too if `both`. Long splinters stand out of it
# round a hollow, and in there the wood is pale (`torn`).
static func _add_snapped_log(st: SurfaceTool, torn: SurfaceTool, half: float, r0: float, r1: float, seed_m: float, both: bool) -> void:
	var sides := 14
	var rims := [[], []]
	for e in 2:
		var up := 1.0 if e == 1 else -1.0
		for i in sides:
			var a := TAU * i / sides
			var out := 0.0
			if e == 0 or both:
				# It tore along the grain: one side is longer, and every other splinter is short.
				out = 0.45 * cos(a + seed_m) + (0.38 if i % 2 == 0 else -0.30) * (0.6 + 0.4 * sin(i * 4.1 + seed_m))
			var r := r1 if e == 1 else r0
			rims[e].append(Vector3(cos(a) * r, up * (half - 0.45 + out if e == 0 or both else half), sin(a) * r))
	for i in sides:
		var n := (i + 1) % sides
		for row: Array in [[rims[0][i], rims[0][n], rims[1][n]], [rims[0][i], rims[1][n], rims[1][i]]]:
			var order := row if ((row[2] - row[0]) as Vector3).cross(row[1] - row[0]).dot(row[0] * Vector3(1, 0, 1)) > 0.0 else [row[0], row[2], row[1]]
			for at: Vector3 in order:
				st.set_normal((at * Vector3(1, 0, 1)).normalized())
				st.set_uv(Vector2(float(i) / sides, at.y))
				st.add_vertex(at)
		for e in 2:
			var up := 1.0 if e == 1 else -1.0
			var hollow := Vector3(0.0, up * (half - (0.85 if e == 0 or both else 0.0)), 0.0)
			# Seen from outside the end.
			_add_facet(torn, rims[e][i], rims[e][n], hollow, hollow - Vector3.UP * up * 9.0)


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
