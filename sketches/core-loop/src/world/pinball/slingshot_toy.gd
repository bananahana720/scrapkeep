class_name SlingshotToy
extends KineticToyBase

## Triangular Slingshot: high-velocity directional wall-kick for players and enemies,
## force-ricocheting player Bolts with front-hemisphere homing and deflecting mortar shells.
## Local orientation: active elastic face lies along local X at z = 0, firing along local +Z.

const SlingshotConfigScript := preload("res://src/world/pinball/slingshot_config.gd")
const PinMath := preload("res://src/world/pinball/pinball_math.gd")
const Projectile := preload("res://src/combat/projectile.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")

var _cfg: SlingshotConfig
var _local_a: Vector3 = Vector3(-3.2, 0.0, 0.0)
var _local_b: Vector3 = Vector3(3.2, 0.0, 0.0)
var _local_c: Vector3 = Vector3(-0.65, 0.0, -2.8)
var _player_prev: Vector3 = Vector3.INF
var _player_inside: bool = false
var _player_cd: float = 0.0
var _enemy_tracked: Dictionary = {} # enemy_id -> {node, inside, cd, prev}
var _shell_prev: Dictionary = {}
var _last_enemies: Array = []

var _band_deflect: float = 0.0
var _band_vel: float = 0.0
var _flash_left: float = 0.0
var _flash_color: Color = Palette.ARC
var _band_mat: StandardMaterial3D
var _band_plate: Node3D
var _left_strap: Node3D
var _right_strap: Node3D
var _chevrons: Node3D


func _init() -> void:
	toy_kind = "slingshot"


func _make_default_config() -> KineticToyConfig:
	return SlingshotConfigScript.new()


func active_face_world() -> Dictionary:
	var a := global_transform * _local_a
	var b := global_transform * _local_b
	var ab := Vector3(b.x - a.x, 0.0, b.z - a.z)
	var t := ab.normalized() if ab.length_squared() > 1e-4 else Vector3.RIGHT
	var n := (global_basis * Vector3.BACK).slide(Vector3.UP).normalized()
	return {"a": a, "b": b, "t": t, "n": n, "len": ab.length()}


func _build_toy_geometry() -> void:
	_cfg = config as SlingshotConfig
	if _cfg == null:
		_cfg = SlingshotConfigScript.new()
		config = _cfg

	var half_len := _cfg.face_length_m * 0.5
	var apex_x := -_cfg.apex_offset_x_m if _cfg.mirror_x else _cfg.apex_offset_x_m
	_local_a = Vector3(-half_len, 0.0, 0.0)
	_local_b = Vector3(half_len, 0.0, 0.0)
	_local_c = Vector3(apex_x, 0.0, -_cfg.apex_depth_m)

	var h := _cfg.height_m
	var pr := _cfg.post_radius_m

	# 1. Active kicker face StaticBody3D (Layer 1, tagged "slingshot_active" for bolt force-ricochet)
	var active_body := StaticBody3D.new()
	active_body.name = "SlingshotActiveFace"
	active_body.collision_layer = 1
	active_body.collision_mask = 0
	var pmat := PhysicsMaterial.new()
	pmat.friction = 0.0
	pmat.bounce = 0.85
	active_body.physics_material_override = pmat
	var face_cs := CollisionShape3D.new()
	var face_box := BoxShape3D.new()
	face_box.size = Vector3(_cfg.face_length_m, h, 0.52)
	face_cs.shape = face_box
	face_cs.position = Vector3(0.0, h * 0.5, -0.18)
	active_body.add_child(face_cs)
	add_child(active_body)
	_register_collider(active_body, "slingshot_active")

	# 2. Passive posts & angled back walls (Layer 1, solid triangle chassis)
	var frame_body := StaticBody3D.new()
	frame_body.name = "SlingshotFrame"
	frame_body.collision_layer = 1
	frame_body.collision_mask = 0
	var frame_pmat := PhysicsMaterial.new()
	frame_pmat.friction = 0.08
	frame_pmat.bounce = 0.6
	frame_body.physics_material_override = frame_pmat
	for post_pt: Vector3 in [_local_a, _local_b, _local_c]:
		var pcs := CollisionShape3D.new()
		var pcyl := CylinderShape3D.new()
		pcyl.radius = pr
		pcyl.height = h
		pcs.shape = pcyl
		pcs.position = Vector3(post_pt.x, h * 0.5, post_pt.z)
		frame_body.add_child(pcs)
	for edge in [[_local_a, _local_c], [_local_b, _local_c]]:
		var p0: Vector3 = edge[0]
		var p1: Vector3 = edge[1]
		var mid := (p0 + p1) * 0.5
		var span := p1 - p0
		var wcs := CollisionShape3D.new()
		var wbox := BoxShape3D.new()
		wbox.size = Vector3(span.length(), h * 0.85, 0.42)
		wcs.shape = wbox
		wcs.position = Vector3(mid.x, h * 0.425, mid.z)
		wcs.rotation.y = atan2(-span.z, span.x)
		frame_body.add_child(wcs)
	add_child(frame_body)
	_register_collider(frame_body, "slingshot_frame")

	# 3. Visual welded frame + posts + passive dark armor walls
	var frame_mi := MeshInstance3D.new()
	frame_mi.name = "FrameMesh"
	frame_mi.mesh = CraftPropMeshes.cached_mesh("pinball_sling_frame_%.2f_%.2f_%.2f" % [_cfg.face_length_m, _cfg.apex_depth_m, apex_x], func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for pt: Vector3 in [_local_a, _local_b, _local_c]:
			CraftPropMeshes.bevel_cyl(st, Vector3(pt.x, h * 0.5, pt.z), pr, pr * 0.94, h, 12, 0.04)
			CraftPropMeshes.bevel_cyl(st, Vector3(pt.x, h + 0.14, pt.z), pr * 1.12, pr * 0.82, 0.28, 12, 0.04)
		for edge in [[_local_a, _local_c], [_local_b, _local_c]]:
			var p0: Vector3 = edge[0]
			var p1: Vector3 = edge[1]
			var mid := (p0 + p1) * 0.5
			var span := p1 - p0
			var xf := Transform3D(Basis(Vector3.UP, atan2(-span.z, span.x)), Vector3(mid.x, h * 0.42, mid.z))
			CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(span.length(), h * 0.82, 0.44), 0.04, 0.5, xf)
		# Recessed floor launch-zone indicator strip in front of active face (+Z)
		CraftPropMeshes.bevel_box(st, Vector3(0.0, 0.03, 0.72), Vector3(_cfg.face_length_m * 0.88, 0.06, 0.82), 0.02, 0.6)
		st.generate_tangents()
		return st.commit())
	frame_mi.material_override = CraftPropMeshes.weathered_material(Palette.VERDIGRIS, 0.78, 0.32, 0.0, "sling_frame")
	add_child(frame_mi)

	# 4. Articulated twin elastic bands (left strap + center kicker plate + right strap)
	_band_mat = CraftPropMeshes.weathered_material(Palette.LEDGER_CREAM, 0.36, 0.2, 0.85, "sling_band").duplicate() as StandardMaterial3D
	_band_mat.emission_enabled = true
	_band_mat.emission = _cfg.accent_color
	FlashGuard.set_emission(_band_mat, 0.55, 0.9)

	_band_plate = Node3D.new()
	_band_plate.name = "BandKickerPlate"
	_band_plate.position = Vector3(0.0, 1.35, 0.16)
	add_child(_band_plate)
	var plate_mi := MeshInstance3D.new()
	plate_mi.mesh = CraftPropMeshes.cached_mesh("pinball_sling_plate_%.2f" % _cfg.face_length_m, func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		CraftPropMeshes.bevel_box(st, Vector3(0.0, -0.42, 0.0), Vector3(_cfg.face_length_m * 0.32, 0.34, 0.24), 0.03, 0.6)
		CraftPropMeshes.bevel_box(st, Vector3(0.0, 0.42, 0.0), Vector3(_cfg.face_length_m * 0.32, 0.34, 0.24), 0.03, 0.6)
		CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.42, 1.15, 0.28), 0.03, 0.6)
		st.generate_tangents()
		return st.commit())
	plate_mi.material_override = _band_mat
	_band_plate.add_child(plate_mi)

	var strap_mesh := CraftPropMeshes.cached_mesh("pinball_sling_strap_unit", func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		CraftPropMeshes.bevel_box(st, Vector3(0.5, -0.42, 0.0), Vector3(1.0, 0.26, 0.16), 0.02, 0.8)
		CraftPropMeshes.bevel_box(st, Vector3(0.5, 0.42, 0.0), Vector3(1.0, 0.26, 0.16), 0.02, 0.8)
		st.generate_tangents()
		return st.commit())

	_left_strap = Node3D.new()
	_left_strap.name = "LeftElasticStrap"
	_left_strap.position = Vector3(-half_len, 1.35, 0.16)
	var left_mi := MeshInstance3D.new()
	left_mi.mesh = strap_mesh
	left_mi.material_override = _band_mat
	_left_strap.add_child(left_mi)
	add_child(_left_strap)

	_right_strap = Node3D.new()
	_right_strap.name = "RightElasticStrap"
	_right_strap.position = Vector3(half_len, 1.35, 0.16)
	var right_mi := MeshInstance3D.new()
	right_mi.mesh = strap_mesh
	right_mi.material_override = _band_mat
	_right_strap.add_child(right_mi)
	add_child(_right_strap)

	# 5. Embossed directional >>> chevron carrier on top rail pointing along +Z (colour-independent)
	_chevrons = Node3D.new()
	_chevrons.name = "DirectionChevrons"
	_chevrons.position = Vector3(0.0, h * 0.86, 0.26)
	add_child(_chevrons)
	var chev_mi := MeshInstance3D.new()
	chev_mi.mesh = CraftPropMeshes.cached_mesh("pinball_sling_chevrons_%.2f" % _cfg.face_length_m, func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for offset_x: float in [-_cfg.face_length_m * 0.26, 0.0, _cfg.face_length_m * 0.26]:
			var lxf := Transform3D(Basis(Vector3.UP, deg_to_rad(-34.0)), Vector3(offset_x - 0.26, 0.0, 0.16))
			var rxf := Transform3D(Basis(Vector3.UP, deg_to_rad(34.0)), Vector3(offset_x + 0.26, 0.0, 0.16))
			CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.62, 0.16, 0.18), 0.02, 0.8, lxf)
			CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.62, 0.16, 0.18), 0.02, 0.8, rxf)
		st.generate_tangents()
		return st.commit())
	chev_mi.material_override = _band_mat
	_chevrons.add_child(chev_mi)
	_sync_band_mesh()


func _reset_toy_state() -> void:
	_player_prev = Vector3.INF
	_player_inside = false
	_player_cd = 0.0
	_enemy_tracked.clear()
	_shell_prev.clear()
	_last_enemies.clear()
	_band_deflect = 0.0
	_band_vel = 0.0
	_flash_left = 0.0
	_sync_band_mesh()


func _step_toy_physics(delta: float, player: Node3D, enemies: Array) -> void:
	_player_cd = maxf(0.0, _player_cd - delta)
	_flash_left = maxf(0.0, _flash_left - delta)
	_last_enemies = enemies

	var face := active_face_world()
	if _player_active(player):
		_step_player(player, face)
	_step_enemies(delta, enemies, face)
	_step_mortar_shells(face)


func _step_player(player: Node3D, face: Dictionary) -> void:
	var ball := _player_position(player)
	if not ball.is_finite():
		return
	var vel := _player_velocity(player)
	var from := ball if _player_prev == Vector3.INF or _player_prev.distance_to(ball) > PinMath.SWEEP_MAX_M else _player_prev
	_player_prev = ball

	var a: Vector3 = face["a"]
	var b: Vector3 = face["b"]
	var n_out: Vector3 = face["n"]
	var tangent: Vector3 = face["t"]
	var in_y := ball.y >= global_position.y - 0.8 and ball.y <= global_position.y + _cfg.height_m
	var signed_d := (ball - a).dot(n_out)
	var leave_d := _cfg.trigger_depth_m + PinMath.BALL_RADIUS + _cfg.rearm_leave_margin_m

	if _player_inside:
		var near_seg := PinMath.nearest_point_on_segment_xz(ball, a, b)
		if not in_y or signed_d > leave_d or sqrt(float(near_seg["dist_sq"])) > leave_d:
			_player_inside = false
		return

	if not in_y or _player_cd > 0.0 or _global_cd > 0.0:
		return

	var sweep := PinMath.sweep_segment_vs_face_xz(
		from, ball, a, b, n_out, _cfg.endcap_margin_m, _cfg.trigger_depth_m + PinMath.BALL_RADIUS
	)
	if not bool(sweep["hit"]):
		return

	_player_inside = true
	_player_cd = _cfg.target_cooldown_s
	_global_cd = _cfg.cooldown_s
	trigger_count += 1

	var esc := PinMath.apply_corner_escape(_corner_history, _clock_s, ball, n_out, escape_hint)
	var kick_n: Vector3 = esc["dir"]
	var extra_lift := float(esc["extra_lift"])
	var dv := _compute_slingshot_player_kick(vel, kick_n, tangent, extra_lift)
	if player.has_method("add_velocity"):
		player.add_velocity(dv)
	var pre_flat := Vector3(vel.x, 0.0, vel.z)
	var post_flat := pre_flat + Vector3(dv.x, 0.0, dv.z)
	if pre_flat.length_squared() > 1.0 and post_flat.length_squared() > 1.0 \
			and pre_flat.normalized().dot(post_flat.normalized()) < 0.35 and player.has_method("match_roll"):
		player.match_roll()

	_snap_band(1.0, Palette.ARC)
	player_launched.emit(self, dv, "slingshot")
	toy_triggered.emit(self, "player_wall_kick", sweep["point"] as Vector3)


func _compute_slingshot_player_kick(vel: Vector3, n_out: Vector3, tangent: Vector3, extra_lift: float) -> Vector3:
	var v_flat := Vector3(vel.x, 0.0, vel.z)
	var pre_speed := v_flat.length()
	var v_n := v_flat.dot(n_out)
	var v_t_scalar := v_flat.dot(tangent)
	var oc_mult := _cfg.overcharge_force_mult if _overcharge_left > 0.0 else 1.0

	var tang_bonus := 0.0
	if absf(v_t_scalar) > 2.0:
		tang_bonus = signf(v_t_scalar) * _cfg.player_tangent_boost_mps * clampf((40.0 - pre_speed) / 12.0, 0.0, 1.0)
	var v_t := tangent * (v_t_scalar + tang_bonus)

	var slow_t := clampf(pre_speed / 14.0, 0.0, 1.0)
	var min_n := lerpf(_cfg.player_slow_kick, _cfg.player_fast_kick, slow_t) * oc_mult
	var out_n := maxf(min_n, -v_n * _cfg.player_normal_bounce_mult) if v_n < 0.0 else maxf(min_n, v_n + 5.0)
	var v_out := v_t + n_out * out_n

	var cap := maxf(_cfg.player_max_exit_speed, pre_speed)
	if v_out.length() > cap:
		v_out = v_out.normalized() * cap
	elif v_out.length() < pre_speed and v_out.length_squared() > 1e-4:
		v_out = v_out.normalized() * pre_speed

	var dv := v_out - v_flat
	var target_y := maxf(vel.y, _cfg.player_lift + extra_lift)
	dv.y = clampf(target_y - vel.y, 0.0, _cfg.player_lift + extra_lift)
	return dv


func _step_enemies(delta: float, enemies: Array, face: Dictionary) -> void:
	for id in _enemy_tracked.keys():
		var row: Dictionary = _enemy_tracked[id]
		row["cd"] = maxf(0.0, float(row["cd"]) - delta)
		var node: Variant = row["node"]
		if not is_instance_valid(node) or (node.has_method("is_dead") and bool(node.is_dead())):
			_enemy_tracked.erase(id)

	var a: Vector3 = face["a"]
	var b: Vector3 = face["b"]
	var n_out: Vector3 = face["n"]
	var snapped := false

	for enemy: Node3D in enemies:
		var id: int = enemy.get_instance_id()
		var pos: Vector3 = enemy.global_position
		var row: Dictionary = _enemy_tracked.get(id, {"node": enemy, "inside": false, "cd": 0.0, "prev": Vector3.INF})
		var prev: Vector3 = row["prev"]
		var from := pos if prev == Vector3.INF or prev.distance_to(pos) > PinMath.SWEEP_MAX_M else prev
		row["prev"] = pos
		_enemy_tracked[id] = row

		var er := float(enemy.get("radius")) if enemy.get("radius") != null else 1.0
		var in_y := pos.y >= global_position.y - 1.0 and pos.y <= global_position.y + _cfg.height_m
		var leave_d := _cfg.trigger_depth_m + er + _cfg.rearm_leave_margin_m

		if bool(row["inside"]):
			var near_seg := PinMath.nearest_point_on_segment_xz(pos, a, b)
			if not in_y or (pos - a).dot(n_out) > leave_d or sqrt(float(near_seg["dist_sq"])) > leave_d:
				row["inside"] = false
			continue

		if not in_y or float(row["cd"]) > 0.0:
			continue

		var sweep := PinMath.sweep_segment_vs_face_xz(
			from, pos, a, b, n_out, _cfg.endcap_margin_m * 0.5, _cfg.trigger_depth_m + er
		)
		if not bool(sweep["hit"]):
			continue

		row["inside"] = true
		row["cd"] = _cfg.target_cooldown_s
		_fling_enemy(enemy, n_out, 1.0)
		snapped = true

	if snapped:
		trigger_count += 1
		if _global_cd <= 0.0:
			_global_cd = _cfg.cooldown_s
		_snap_band(1.15, Palette.ARC)
		toy_triggered.emit(self, "enemy_fling", global_position + Vector3.UP * 1.2)


func _fling_enemy(enemy: Node3D, n_out: Vector3, force_mult: float) -> void:
	if force_mult <= 1.0 and not _was_thrown(enemy):
		_nudge_off(enemy, n_out)
		return
	var fling_dir := n_out
	if enemy.get("velocity") is Vector3:
		var ev := Vector3(enemy.velocity.x, 0.0, enemy.velocity.z)
		if ev.length_squared() > 1.0:
			var refl := ev.normalized().bounce(n_out)
			if refl.dot(n_out) > 0.1:
				fling_dir = (n_out * (1.0 - _cfg.enemy_tangent_blend) + refl * _cfg.enemy_tangent_blend).normalized()
	var oc_f := _cfg.overcharge_force_mult if _overcharge_left > 0.0 else 1.0
	var oc_d := _cfg.overcharge_damage_mult if _overcharge_left > 0.0 else 1.0
	var worth := _throw_worth(enemy)
	var res := PinMath.launch_enemy_chain(
		enemy,
		fling_dir,
		_cfg.enemy_impulse * force_mult * oc_f,
		_cfg.enemy_weight_exp,
		_cfg.chain_speed_mult,
		_cfg.chain_speed_floor,
		_cfg.max_chain_speed,
		_cfg.enemy_lift,
		_chain_state,
		_clock_s,
		_cfg.chain_window_s,
		_cfg.max_chain_stacks
	)
	var stacks := int(res["stacks"])
	var dmg := (_cfg.contact_damage + float(stacks) * _cfg.chain_damage_step) * oc_d * worth
	var dealt := _apply_enemy_damage(enemy, dmg, "slingshot")
	enemy_launched.emit(self, enemy, res["velocity"] as Vector3, dealt, stacks)


func sync_live_enemies(enemies: Array) -> void:
	_last_enemies = _sorted_live_enemies(enemies)


func on_shot_hit(bolt: Dictionary, collider: Object, hit_pos: Vector3, hit_normal: Vector3) -> bool:
	if not (collider is Node) or String((collider as Node).get_meta("pinball_face", "")) != "slingshot_active":
		return false
	var ric_count := int(bolt.get("slingshot_ricochets", 0))
	if ric_count >= _cfg.max_bolt_ricochets:
		return false
	var face := active_face_world()
	var n_out: Vector3 = face["n"]
	var oc_d := _cfg.overcharge_damage_mult if _overcharge_left > 0.0 else 1.0
	bolt["slingshot_ricochets"] = ric_count + 1
	bolt["extra_bounces"] = maxi(int(bolt.get("extra_bounces", 0)), 1)
	bolt["damage"] = float(bolt.get("damage", 10.0)) * _cfg.ricochet_damage_mult * oc_d
	bolt["speed"] = float(bolt.get("speed", 120.0)) * _cfg.ricochet_speed_mult
	bolt["knock"] = maxf(float(bolt.get("knock", 0.0)) * 1.25, _cfg.ricochet_min_knock)
	bolt["width_scale"] = minf(float(bolt.get("width_scale", 1.0)) * 1.25, 2.2)
	bolt["max_dist"] = float(bolt.get("travelled", 0.0)) + _cfg.ricochet_bonus_range_m
	bolt["color"] = Palette.ARC
	# Use strict front-hemisphere homing inside on_bolt_post_bounce to prevent rear self-intersection.
	bolt["ricochet_home"] = false
	bolt["slingshot_toy"] = self
	bolt["slingshot_normal"] = n_out

	# Shooting the elastic band also snaps any enemy hugging the rail right now!
	var a: Vector3 = face["a"]
	var b: Vector3 = face["b"]
	for raw in _last_enemies:
		if not is_instance_valid(raw) or not (raw is Node3D):
			continue
		var enemy := raw as Node3D
		if enemy.has_method("is_dead") and bool(enemy.is_dead()):
			continue
		var near := PinMath.nearest_point_on_segment_xz(enemy.global_position, a, b)
		var signed_d: float = (enemy.global_position - a).dot(n_out)
		if signed_d >= -0.2 and signed_d <= 2.6 and sqrt(float(near["dist_sq"])) <= 2.6:
			_fling_enemy(enemy, n_out, 1.1)

	trigger_count += 1
	_snap_band(0.95, Palette.ARC)
	bolt_ricocheted.emit(self, hit_pos, hit_normal)
	toy_triggered.emit(self, "bolt_ricochet", hit_pos)
	return true


func on_bolt_post_bounce(bolt: Dictionary, at: Vector3, enemies: Array) -> void:
	var n_out: Vector3 = bolt.get("slingshot_normal", Vector3.ZERO)
	bolt.erase("slingshot_toy")
	bolt.erase("slingshot_normal")
	if n_out.length_squared() < 0.01:
		return
	var origin: Vector3 = bolt.get("origin", at)
	var refl: Vector3 = (bolt["dir"] as Vector3).normalized()
	var pool := _sorted_live_enemies(enemies)
	var target := _best_front_enemy(origin, n_out, _cfg.ricochet_home_reach_m, bolt.get("exclude", []), pool)
	var out_dir := refl
	if target != null:
		var to_enemy := (target.global_position + Vector3.UP * 0.9 - origin).normalized()
		out_dir = refl.lerp(to_enemy, _cfg.ricochet_home_turn).normalized()
	# Strictly guarantee bolt exits into the front hemisphere (never bends back into own Layer-1 body!)
	if out_dir.dot(n_out) < 0.22:
		out_dir = (out_dir + n_out * (0.22 - out_dir.dot(n_out))).normalized()
	bolt["dir"] = out_dir
	var up_hint := Vector3.UP if absf(out_dir.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	bolt["right"] = out_dir.cross(up_hint).normalized()
	bolt["up"] = (bolt["right"] as Vector3).cross(out_dir).normalized()


func _best_front_enemy(origin: Vector3, n_out: Vector3, reach: float, exclude: Array, pool: Array) -> Node3D:
	var best: Node3D = null
	var best_d2 := reach * reach
	for enemy: Node3D in pool:
		if enemy.get_instance_id() in exclude:
			continue
		var to: Vector3 = enemy.global_position - origin
		var d2 := to.length_squared()
		if d2 <= 0.01 or d2 >= best_d2:
			continue
		if (to / sqrt(d2)).dot(n_out) < 0.22:
			continue
		best_d2 = d2
		best = enemy
	return best


func _step_mortar_shells(face: Dictionary) -> void:
	if not is_inside_tree():
		return
	var shells := _active_mortar_shells(get_tree())
	if shells.is_empty():
		_shell_prev.clear()
		return
	var live_ids := {}
	for shell: Node3D in shells:
		var sid: int = shell.get_instance_id()
		live_ids[sid] = true
		var cur: Vector3 = shell.global_position
		var prev: Vector3 = _shell_prev.get(sid, cur)
		_shell_prev[sid] = cur
		if cur.y < global_position.y - 0.5 or cur.y > global_position.y + _cfg.height_m + 1.2:
			continue
		var sweep := PinMath.sweep_segment_vs_face_xz(
			prev, cur, face["a"], face["b"], face["n"], 0.0, _cfg.trigger_depth_m + Projectile.SHELL_RADIUS
		)
		if bool(sweep["hit"]) and shell.has_method("bat") and bool(shell.bat()):
			_snap_band(1.2, Palette.ARC)
			shell_deflected.emit(self, shell, cur)
			toy_triggered.emit(self, "mortar_deflect", cur)
	for sid in _shell_prev.keys():
		if not live_ids.has(sid):
			_shell_prev.erase(sid)


func _snap_band(intensity: float, color: Color) -> void:
	var calm := 0.45 if MotionPrefs.reduced_motion else 1.0
	_band_deflect = -0.36 * calm * minf(intensity, 1.3)
	_band_vel = 14.5 * calm * minf(intensity, 1.3)
	_flash_left = 0.20
	_flash_color = color


func _step_toy_visuals(delta: float) -> void:
	_band_vel += (-320.0 * _band_deflect - 14.0 * _band_vel) * delta
	_band_deflect += _band_vel * delta
	_sync_band_mesh()
	if _band_mat != null:
		if _flash_left > 0.0:
			_band_mat.emission = _flash_color
			FlashGuard.set_emission(_band_mat, 0.7, _cfg.active_emission)
		elif _overcharge_left > 0.0:
			_band_mat.emission = Palette.ARC
			var phase := 0.5 + 0.5 * sin(TAU * FlashGuard.rate(2.0) * _clock_s)
			FlashGuard.set_emission(_band_mat, 0.75, lerpf(0.75, _cfg.active_emission, phase))
		else:
			_band_mat.emission = _cfg.accent_color
			FlashGuard.set_emission(_band_mat, 0.5, 0.85)


func _sync_band_mesh() -> void:
	if _cfg == null:
		return
	var half_len := _cfg.face_length_m * 0.5
	var center_z := 0.16 + _band_deflect
	if is_instance_valid(_band_plate):
		_band_plate.position.z = center_z
	if is_instance_valid(_left_strap):
		var span_l := Vector2(half_len, _band_deflect)
		_left_strap.rotation.y = atan2(-span_l.y, span_l.x)
		_left_strap.scale.x = span_l.length()
	if is_instance_valid(_right_strap):
		var span_r := Vector2(-half_len, _band_deflect)
		_right_strap.rotation.y = atan2(-span_r.y, span_r.x)
		_right_strap.scale.x = span_r.length()
