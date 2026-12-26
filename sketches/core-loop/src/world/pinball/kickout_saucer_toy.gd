class_name KickoutSaucerToy
extends KineticToyBase

## Recessed glowing Kickout Saucer: swallows a player ball or enemy into its scoop dish,
## charges up with rising glow and spin (or snaps early when shot!), then violently
## cannon-ejects them down an illuminated chevron bowling lane.
## Uses closed-form critically-damped external_accel + add_velocity (zero set_velocity_now,
## zero camera clamping, instant player jump/boost early breakout).

const KickoutSaucerConfigScript := preload("res://src/world/pinball/kickout_saucer_config.gd")
const PinMath := preload("res://src/world/pinball/pinball_math.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")

enum State { IDLE, CHARGING, COOLDOWN }

signal saucer_swallowed(toy: KickoutSaucerToy, occupant_kind: String, at: Vector3)
signal saucer_overloaded(toy: KickoutSaucerToy, at: Vector3)
signal saucer_ejected(toy: KickoutSaucerToy, occupant_kind: String, velocity: Vector3, overloaded: bool)
signal saucer_bowled(toy: KickoutSaucerToy, victim: Node3D, damage: float)

var state: int = State.IDLE
var charge_t: float = 0.0
var overloaded: bool = false

var _cfg: KickoutSaucerConfig
var _occupant: Node3D = null
var _occupant_is_player: bool = false
var _entry_speed: float = 0.0
var _breakout_requested: bool = false
var _breakout_dir: Vector3 = Vector3.ZERO
var _reentry: Dictionary = {} # instance_id -> {until: float, cleared: bool}
var _active_bowlers: Array[Dictionary] = []

var _dish_mat: StandardMaterial3D
var _chevron_mats: Array[StandardMaterial3D] = []
var _plunger_node: Node3D
var _plunger_pop_t: float = 0.0


func _init() -> void:
	toy_kind = "kickout_saucer"


func _make_default_config() -> KineticToyConfig:
	return KickoutSaucerConfigScript.new()


## Local -Z (forward) is the cannon ejection lane direction.
func lane_direction() -> Vector3:
	return (global_basis * Vector3.FORWARD).slide(Vector3.UP).normalized()


func pocket_center() -> Vector3:
	return global_position + Vector3.UP * 0.25


func notify_player_breakout(dir := Vector3.ZERO) -> void:
	if state == State.CHARGING and _occupant_is_player:
		_breakout_requested = true
		_breakout_dir = Vector3(dir.x, 0.0, dir.z)


func trigger_overload() -> bool:
	if state != State.CHARGING or overloaded:
		return false
	overloaded = true
	charge_t = maxf(charge_t, _cfg.charge_duration_s - _cfg.overload_snap_s)
	saucer_overloaded.emit(self, pocket_center())
	toy_triggered.emit(self, "saucer_overload", pocket_center())
	return true


func query_state() -> Dictionary:
	var out := super.query_state()
	out["state"] = state
	out["charge_fraction"] = clampf(charge_t / maxf(_cfg.charge_duration_s, 0.05), 0.0, 1.0)
	out["overloaded"] = overloaded
	out["occupied"] = is_instance_valid(_occupant)
	out["ready"] = state == State.IDLE
	return out


func _build_toy_geometry() -> void:
	_cfg = config as KickoutSaucerConfig
	if _cfg == null:
		_cfg = KickoutSaucerConfigScript.new()
		config = _cfg

	var r_in := _cfg.inner_pocket_radius_m
	var r_out := r_in + 0.72

	# 1. Rear backstop hood (Layer-1 StaticBody3D, marks firing direction -Z by silhouette!)
	var hood_body := StaticBody3D.new()
	hood_body.name = "SaucerBackstop"
	hood_body.collision_layer = 1
	hood_body.collision_mask = 0
	var hcs := CollisionShape3D.new()
	var hbox := BoxShape3D.new()
	hbox.size = Vector3(r_out * 1.4, 1.15, 0.65)
	hcs.shape = hbox
	hcs.position = Vector3(0.0, 0.58, r_out - 0.15)
	hood_body.add_child(hcs)
	add_child(hood_body)
	_register_collider(hood_body, "saucer_hood")

	# 2. Riveted saucer rim collar + rear hood mesh
	var chassis_mi := MeshInstance3D.new()
	chassis_mi.name = "SaucerChassis"
	chassis_mi.mesh = CraftPropMeshes.cached_mesh("pinball_saucer_chassis_%.2f" % r_in, func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		CraftPropMeshes.bevel_ring(st, Vector3(0.0, 0.12, 0.0), r_in, r_out, 0.24, 24, 0.04)
		CraftPropMeshes.bolt_ring(st, Vector3(0.0, 0.26, 0.0), (r_in + r_out) * 0.5, 10, 0.08, 0.07)
		# Curved rear backstop hood opposite exit lane (-Z -> backstop at +Z)
		for i in 5:
			var ang := deg_to_rad(-52.0 + float(i) * 26.0)
			var hx := sin(ang) * (r_out - 0.12)
			var hz := cos(ang) * (r_out - 0.12)
			var xf := Transform3D(Basis(Vector3.UP, ang), Vector3(hx, 0.58, hz))
			CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.95, 1.12, 0.44), 0.05, 0.5, xf)
		st.generate_tangents()
		return st.commit())
	chassis_mi.material_override = CraftPropMeshes.weathered_material(Palette.CHARCOAL, 0.78, 0.36, 0.0, "saucer_chassis")
	add_child(chassis_mi)

	# 3. Recessed glowing fluted brass dish floor + 3-vane hydraulic kick-plunger
	_dish_mat = CraftPropMeshes.weathered_material(Palette.BRASS, 0.36, 0.42, 0.75, "saucer_dish").duplicate() as StandardMaterial3D
	_dish_mat.emission_enabled = true
	_dish_mat.emission = _cfg.accent_color
	FlashGuard.set_emission(_dish_mat, 0.35, 0.75)

	var dish_mi := MeshInstance3D.new()
	dish_mi.name = "SaucerDish"
	dish_mi.mesh = CraftPropMeshes.cached_mesh("pinball_saucer_dish_%.2f" % r_in, func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 0.03, 0.0), r_in + 0.04, r_in + 0.04, 0.06, 20, 0.015)
		st.generate_tangents()
		return st.commit())
	dish_mi.material_override = _dish_mat
	add_child(dish_mi)

	_plunger_node = Node3D.new()
	_plunger_node.name = "KickPlunger"
	_plunger_node.position = Vector3(0.0, 0.12, 0.0)
	add_child(_plunger_node)
	var plunger_mi := MeshInstance3D.new()
	plunger_mi.mesh = CraftPropMeshes.cached_mesh("pinball_saucer_plunger_%.2f" % r_in, func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, r_in * 0.42, r_in * 0.36, 0.22, 12, 0.03)
		for i in 3:
			var ang := TAU * float(i) / 3.0
			var xf := Transform3D(Basis(Vector3.UP, ang), Vector3.ZERO)
			CraftPropMeshes.bevel_box(st, Vector3(r_in * 0.56, 0.02, 0.0), Vector3(r_in * 0.62, 0.14, 0.26), 0.02, 0.6, xf)
		st.generate_tangents()
		return st.commit())
	plunger_mi.material_override = CraftPropMeshes.weathered_material(Palette.COPPER, 0.42, 0.58, 0.0, "saucer_plunger")
	_plunger_node.add_child(plunger_mi)

	# 4. Five glowing directional floor lane chevrons along local -Z
	_chevron_mats.clear()
	var chev_mesh := CraftPropMeshes.cached_mesh("pinball_saucer_chevron", func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var lxf := Transform3D(Basis(Vector3.UP, deg_to_rad(32.0)), Vector3(-0.72, 0.0, 0.42))
		var rxf := Transform3D(Basis(Vector3.UP, deg_to_rad(-32.0)), Vector3(0.72, 0.0, 0.42))
		CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(1.55, 0.08, 0.34), 0.02, 0.8, lxf)
		CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(1.55, 0.08, 0.34), 0.02, 0.8, rxf)
		st.generate_tangents()
		return st.commit())
	for i in 5:
		var z_off := -(r_out + 1.2 + float(i) * (_cfg.exit_lane_length_m - r_out) / 5.0)
		var cmi := MeshInstance3D.new()
		cmi.name = "LaneChevron_%d" % i
		cmi.position = Vector3(0.0, 0.04, z_off)
		cmi.mesh = chev_mesh
		var cmat := CraftPropMeshes.weathered_material(Palette.ARC, 0.36, 0.22, 0.75, "saucer_chevron").duplicate() as StandardMaterial3D
		cmat.emission_enabled = true
		cmat.emission = Palette.ARC
		FlashGuard.set_emission(cmat, 0.25, 0.75)
		cmi.material_override = cmat
		_chevron_mats.append(cmat)
		add_child(cmi)


func _reset_toy_state() -> void:
	if is_instance_valid(_occupant) and _occupant.has_method("clear_field_velocity"):
		_occupant.clear_field_velocity()
	state = State.IDLE
	charge_t = 0.0
	overloaded = false
	_occupant = null
	_occupant_is_player = false
	_entry_speed = 0.0
	_breakout_requested = false
	_breakout_dir = Vector3.ZERO
	_reentry.clear()
	_active_bowlers.clear()
	_plunger_pop_t = 0.0
	if is_instance_valid(_plunger_node):
		_plunger_node.position.y = 0.12
		_plunger_node.rotation.y = 0.0


func on_shot_hit(_bolt: Dictionary, _collider: Object, _hit_pos: Vector3, _hit_normal: Vector3) -> bool:
	return trigger_overload()


func on_bolt_flight(_bolt: Dictionary, from: Vector3, to: Vector3) -> bool:
	if state != State.CHARGING or overloaded:
		return false
	var c := pocket_center() + Vector3.UP * 0.75
	var near := Geometry3D.get_closest_point_to_segment(c, from, to)
	var reach := _cfg.inner_pocket_radius_m + 0.65
	if near.distance_squared_to(c) <= reach * reach:
		return trigger_overload()
	return false


func _step_toy_physics(delta: float, player: Node3D, enemies: Array) -> void:
	_step_reentry_hysteresis(player)
	_step_active_bowlers(delta, enemies)

	match state:
		State.IDLE:
			_try_capture(player, enemies)
		State.CHARGING:
			_step_charging(delta)
		State.COOLDOWN:
			if _global_cd <= 0.0:
				state = State.IDLE


func _is_actor_blocked(actor: Node3D, pos: Vector3) -> bool:
	var id := actor.get_instance_id()
	if not _reentry.has(id):
		return false
	var rec: Dictionary = _reentry[id]
	var flat_d := Vector2(pos.x - global_position.x, pos.z - global_position.z).length()
	if flat_d >= _cfg.reentry_exit_radius_m:
		rec["cleared"] = true
	if _clock_s < float(rec["until"]) or not bool(rec["cleared"]):
		return true
	_reentry.erase(id)
	return false


func _mark_reentry(actor: Node3D) -> void:
	_reentry[actor.get_instance_id()] = {
		"until": _clock_s + _cfg.actor_reentry_cooldown_s,
		"cleared": false,
	}


func _step_reentry_hysteresis(player: Node3D) -> void:
	for id in _reentry.keys():
		var obj := instance_from_id(id)
		if obj == null or not is_instance_valid(obj):
			_reentry.erase(id)
			continue
		var pos: Vector3 = _player_position(player) if (player != null and obj == player) else (obj as Node3D).global_position
		if Vector2(pos.x - global_position.x, pos.z - global_position.z).length() >= _cfg.reentry_exit_radius_m:
			_reentry[id]["cleared"] = true
		if _clock_s >= float(_reentry[id]["until"]) and bool(_reentry[id]["cleared"]):
			_reentry.erase(id)


func _try_capture(player: Node3D, enemies: Array) -> void:
	var c := pocket_center()
	if _player_active(player):
		var hooked := false
		var slamming := false
		var kit = player.get("kit")
		if kit != null:
			hooked = bool(kit.get("hooked"))
			slamming = bool(kit.get("slamming"))
		var in_sp := player.has_method("in_set_piece") and bool(player.in_set_piece())
		if not hooked and not slamming and not in_sp:
			var ball := _player_position(player)
			if ball.is_finite() and not _is_actor_blocked(player, ball):
				var off := Vector3(c.x - ball.x, 0.0, c.z - ball.z)
				var dist := off.length()
				var dy := absf(ball.y - c.y)
				if dy <= _cfg.capture_height_m and dist <= _cfg.inner_pocket_radius_m:
					_begin_charge(player, true)
					return
				# Gentle outer bevel funnel ONLY for slow balls; never brakes rolling balls!
				if dy <= _cfg.capture_height_m and dist <= _cfg.outer_funnel_radius_m and dist > 0.05:
					var pvel := _player_velocity(player)
					var flat_spd := Vector2(pvel.x, pvel.z).length()
					if flat_spd < _cfg.slow_funnel_max_speed_mps and player.has_method("add_external_accel"):
						var funnel := (off / dist) * _cfg.slow_funnel_accel
						player.add_external_accel(DamageRule.never_brake(funnel, pvel))

	var best: Node3D = null
	var best_d2 := _cfg.inner_pocket_radius_m * _cfg.inner_pocket_radius_m
	for enemy in enemies:
		if enemy.has_method("is_field_capturable") and not bool(enemy.is_field_capturable()):
			continue
		if _is_actor_blocked(enemy, enemy.global_position):
			continue
		var eh := float(enemy.get("half_height")) if enemy.get("half_height") != null else 1.5
		if absf(enemy.global_position.y - c.y) > _cfg.capture_height_m + eh:
			continue
		var d2 := Vector2(enemy.global_position.x - c.x, enemy.global_position.z - c.z).length_squared()
		if d2 < best_d2 or (is_equal_approx(d2, best_d2) and best != null and SpatialHash.target_before(enemy, best)):
			best_d2 = d2
			best = enemy
	if best != null:
		_begin_charge(best, false)


func _begin_charge(actor: Node3D, is_player: bool) -> void:
	state = State.CHARGING
	charge_t = 0.0
	overloaded = false
	_occupant = actor
	_occupant_is_player = is_player
	_breakout_requested = false
	if is_player:
		var v := _player_velocity(actor)
		_entry_speed = Vector2(v.x, v.z).length()
		if actor.has_method("grant_immunity"):
			actor.grant_immunity(_cfg.player_seat_immunity_s)
	else:
		var ev: Vector3 = actor.velocity if actor.get("velocity") is Vector3 else Vector3.ZERO
		_entry_speed = Vector2(ev.x, ev.z).length()
	saucer_swallowed.emit(self, "player" if is_player else "enemy", pocket_center())
	toy_triggered.emit(self, "saucer_swallow", pocket_center())


func _step_charging(delta: float) -> void:
	if not is_instance_valid(_occupant):
		_finish_cycle()
		return
	var c := pocket_center()
	charge_t += delta
	var u := clampf(charge_t / maxf(_cfg.charge_duration_s, 0.05), 0.0, 1.0)

	if _occupant_is_player:
		var player := _occupant
		var kit = player.get("kit")
		var hooked := kit != null and bool(kit.get("hooked"))
		var slamming := kit != null and bool(kit.get("slamming"))
		if _breakout_requested or hooked or slamming:
			_release_player_breakout(u)
			return
		var ball := _player_position(player)
		var vel := _player_velocity(player)
		var off := Vector3(ball.x - c.x, 0.0, ball.z - c.z)
		var vel_xz := Vector3(vel.x, 0.0, vel.z)
		var accel := PinMath.critically_damped_accel(off, vel_xz, _cfg.pocket_omega, delta, _cfg.max_capture_accel)
		if player.has_method("add_external_accel"):
			player.add_external_accel(accel)
		if charge_t >= _cfg.charge_duration_s:
			_eject_player()
	else:
		var enemy := _occupant
		if enemy.has_method("is_dead") and bool(enemy.is_dead()):
			_finish_cycle()
			return
		var to_c := Vector3(c.x - enemy.global_position.x, 0.0, c.z - enemy.global_position.z)
		var pull_vel := to_c.limit_length(2.5) * 9.5
		var spin := 0.0 if MotionPrefs.reduced_motion else lerpf(4.5, _cfg.enemy_spin_rad_s, u)
		if enemy.has_method("apply_field_velocity"):
			enemy.apply_field_velocity(pull_vel, 0.0, spin, delta * 2.5)
		if charge_t >= _cfg.charge_duration_s:
			_eject_enemy(enemy)


func _release_player_breakout(charge_u: float) -> void:
	var player := _occupant
	var dir := _breakout_dir.normalized() if _breakout_dir.length_squared() > 0.01 else Vector3.ZERO
	if dir == Vector3.ZERO and player.has_method("drive_heading"):
		var dh: Vector3 = player.drive_heading()
		dir = Vector3(dh.x, 0.0, dh.z).normalized() if Vector2(dh.x, dh.z).length_squared() > 0.01 else lane_direction()
	if dir == Vector3.ZERO:
		dir = lane_direction()
	var target_speed := maxf(_entry_speed, lerpf(16.0, _cfg.eject_speed_mps * 0.85, charge_u))
	var v := _player_velocity(player)
	var cur_flat := Vector3(v.x, 0.0, v.z)
	var push := dir * target_speed - cur_flat + Vector3.UP * 3.0
	if player.has_method("add_velocity"):
		player.add_velocity(push)
	if player.has_method("match_roll"):
		player.match_roll()
	_mark_reentry(player)
	trigger_count += 1
	_plunger_pop_t = 0.28
	player_launched.emit(self, push, "saucer_breakout")
	saucer_ejected.emit(self, "player_breakout", dir * target_speed, false)
	_finish_cycle()


func _eject_player() -> void:
	var player := _occupant
	var dir := lane_direction()
	var base_speed := maxf(_cfg.eject_speed_mps, _entry_speed * _cfg.entry_carry_mult + _cfg.eject_speed_bonus_mps)
	var mult := _cfg.overload_speed_mult if overloaded else 1.0
	var launch_speed := minf(base_speed, _cfg.eject_speed_cap_mps) * mult
	var target_vel := dir * launch_speed + Vector3.UP * _cfg.eject_lift_mps
	var delta_v := target_vel - _player_velocity(player)
	if player.has_method("add_velocity"):
		player.add_velocity(delta_v)
	if player.has_method("match_roll"):
		player.match_roll()
	_mark_reentry(player)
	trigger_count += 1
	_plunger_pop_t = 0.34
	player_launched.emit(self, delta_v, "saucer_eject")
	saucer_ejected.emit(self, "player", target_vel, overloaded)
	toy_triggered.emit(self, "saucer_eject_player", pocket_center())
	_finish_cycle()


func _eject_enemy(enemy: Node3D) -> void:
	var dir := lane_direction()
	var mult := _cfg.overload_speed_mult if overloaded else 1.0
	var dmg_mult := _cfg.overload_damage_mult if overloaded else 1.0
	if enemy.has_method("clear_field_velocity"):
		enemy.clear_field_velocity()
	var res := PinMath.launch_enemy_chain(
		enemy,
		dir,
		_cfg.enemy_impulse * mult,
		_cfg.enemy_weight_exp,
		_cfg.chain_speed_mult,
		_cfg.chain_speed_floor,
		_cfg.max_chain_speed * mult,
		_cfg.enemy_lift,
		_chain_state,
		_clock_s,
		_cfg.chain_window_s,
		_cfg.max_chain_stacks
	)
	if enemy.has_method("knockdown"):
		enemy.knockdown(_cfg.enemy_knockdown_s, dir, 0.01)
	var stacks := int(res["stacks"])
	var dmg := (_cfg.contact_damage + float(stacks) * _cfg.chain_damage_step) * dmg_mult
	var dealt := _apply_enemy_damage(enemy, dmg, "kickout_saucer")
	_mark_reentry(enemy)
	_active_bowlers.append({
		"enemy": weakref(enemy),
		"left": _cfg.lane_bowl_duration_s,
		"hit_ids": {enemy.get_instance_id(): true},
		"dmg": _cfg.lane_bowl_damage * dmg_mult,
		"dir": dir,
	})
	trigger_count += 1
	_plunger_pop_t = 0.34
	enemy_launched.emit(self, enemy, res["velocity"] as Vector3, dealt, stacks)
	saucer_ejected.emit(self, "enemy", res["velocity"] as Vector3, overloaded)
	toy_triggered.emit(self, "saucer_eject_enemy", pocket_center())
	_finish_cycle()


func _step_active_bowlers(delta: float, enemies: Array) -> void:
	for i in range(_active_bowlers.size() - 1, -1, -1):
		var rec: Dictionary = _active_bowlers[i]
		rec["left"] = float(rec["left"]) - delta
		var bowler: Node3D = rec["enemy"].get_ref() as Node3D
		if float(rec["left"]) <= 0.0 or bowler == null or not is_instance_valid(bowler):
			_active_bowlers.remove_at(i)
			continue
		if bowler.has_method("is_dead") and bool(bowler.is_dead()):
			_active_bowlers.remove_at(i)
			continue
		var b_spd := float(bowler.knocked_speed()) if bowler.has_method("knocked_speed") else 0.0
		if b_spd < 6.0:
			_active_bowlers.remove_at(i)
			continue
		var hit_ids: Dictionary = rec["hit_ids"]
		var dir: Vector3 = rec["dir"]
		var br := float(bowler.get("radius")) if bowler.get("radius") != null else 1.0
		for v: Node3D in enemies:
			var vid: int = v.get_instance_id()
			if hit_ids.has(vid):
				continue
			var off: Vector3 = v.global_position - bowler.global_position
			if absf(off.y) > 2.5:
				continue
			var flat := Vector3(off.x, 0.0, off.z)
			var vr := float(v.get("radius")) if v.get("radius") != null else 1.0
			var reach := br + vr + 0.85
			if flat.length_squared() > reach * reach:
				continue
			hit_ids[vid] = true
			var side := flat.normalized() if flat.length_squared() > 0.01 else dir
			var knock_dir := (dir * 0.65 + side * 0.35).normalized()
			if v.has_method("redirect_knock"):
				v.redirect_knock(knock_dir, 24.0, 5.2)
			elif v.has_method("knock"):
				var vw := maxf(float(v.get("weight")) if v.get("weight") != null else 1.0, 0.5)
				v.knock((knock_dir + Vector3.UP * 0.25).normalized(), 24.0 * vw)
			var dealt := _apply_enemy_damage(v, float(rec["dmg"]), "kickout_bowl")
			saucer_bowled.emit(self, v, dealt)


func _finish_cycle() -> void:
	_occupant = null
	_occupant_is_player = false
	overloaded = false
	charge_t = 0.0
	_breakout_requested = false
	state = State.COOLDOWN
	_global_cd = _cfg.cooldown_s


func _step_toy_visuals(delta: float) -> void:
	_plunger_pop_t = maxf(0.0, _plunger_pop_t - delta)
	var u := clampf(charge_t / maxf(_cfg.charge_duration_s, 0.05), 0.0, 1.0)
	if is_instance_valid(_plunger_node):
		if _plunger_pop_t > 0.0:
			_plunger_node.position.y = lerpf(0.12, 0.54, _plunger_pop_t / 0.34)
		elif state == State.CHARGING:
			_plunger_node.position.y = lerpf(0.12, -0.04, u)
			if not MotionPrefs.reduced_motion:
				_plunger_node.rotate_y(lerpf(3.0, 14.0, u) * delta)
		else:
			_plunger_node.position.y = move_toward(_plunger_node.position.y, 0.12, delta * 2.0)

	var tone := _cfg.accent_color
	var peak := 0.80
	if state == State.CHARGING:
		tone = Palette.CUT_HOT if overloaded else Palette.AMBER.lerp(Palette.SODIUM, u)
		peak = _cfg.active_emission * (1.25 if overloaded else lerpf(0.5, 1.05, u))
	elif state == State.COOLDOWN:
		tone = Palette.SLATE
		peak = 0.10

	if _dish_mat != null:
		_dish_mat.emission = tone
		FlashGuard.set_emission(_dish_mat, 0.35 if state != State.COOLDOWN else 0.05, peak)

	var hz := FlashGuard.rate(lerpf(1.4, 3.0, u) if state == State.CHARGING else 1.0)
	for i in _chevron_mats.size():
		var phase := 0.5 + 0.5 * sin(TAU * (_clock_s * hz - float(i) * 0.20)) if not MotionPrefs.reduced_motion else 1.0
		_chevron_mats[i].emission = tone
		FlashGuard.pulse_emission(_chevron_mats[i], 0.18 if state != State.COOLDOWN else 0.04, peak, phase)
