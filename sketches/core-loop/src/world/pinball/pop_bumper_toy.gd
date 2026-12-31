class_name PopBumperToy
extends KineticToyBase

## Giant solenoid Pop Bumper: radial knockback blasts on player contact, enemy contact,
## or weapon shot hit. Preserves player momentum (pressing slow balls harder) while
## accelerating chained enemy pinball rebounds.

const PopBumperConfigScript := preload("res://src/world/pinball/pop_bumper_config.gd")
const PinMath := preload("res://src/world/pinball/pinball_math.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

var _cfg: PopBumperConfig
var _shot_cd: float = 0.0
var _player_prev: Vector3 = Vector3.INF
var _player_inside: bool = false
var _player_cd: float = 0.0
var _tracked_enemies: Dictionary = {} # enemy_id -> {node, inside, cd, prev}
var _last_enemies: Array = []

var _squash: float = 0.0
var _squash_vel: float = 0.0
var _shock_vis_t: float = INF
var _collar_mat: StandardMaterial3D
var _shock_mat: StandardMaterial3D
var _crown_node: Node3D
var _fins_node: Node3D
var _shock_ring: MeshInstance3D


func _init() -> void:
	toy_kind = "pop_bumper"


func _make_default_config() -> KineticToyConfig:
	return PopBumperConfigScript.new()


func _build_toy_geometry() -> void:
	_cfg = config as PopBumperConfig
	if _cfg == null:
		_cfg = PopBumperConfigScript.new()
		config = _cfg

	var r_core := _cfg.core_radius_m
	var r_trig := _cfg.trigger_radius_m
	var h := _cfg.height_m

	# Layer-1 solid core with bouncy low-friction material
	var body := StaticBody3D.new()
	body.name = "PopBumperCore"
	body.collision_layer = 1
	body.collision_mask = 0
	var pmat := PhysicsMaterial.new()
	pmat.friction = 0.0
	pmat.bounce = 0.85
	body.physics_material_override = pmat
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = r_core
	cyl.height = h
	cs.shape = cyl
	cs.position = Vector3(0.0, h * 0.5, 0.0)
	body.add_child(cs)
	add_child(body)
	_register_collider(body, "pop_bumper")

	# Anchor base flange + trigger halo ring (floor silhouette carrier)
	var base_mi := MeshInstance3D.new()
	base_mi.name = "AnchorBase"
	base_mi.mesh = CraftPropMeshes.cached_mesh("pinball_bumper_base_%.2f_%.2f" % [r_core, r_trig], func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 0.22, 0.0), r_core + 0.30, r_core + 0.16, 0.44, 12, 0.04)
		CraftPropMeshes.bolt_ring(st, Vector3(0.0, 0.46, 0.0), r_core + 0.12, 8, 0.09, 0.08)
		CraftPropMeshes.bevel_ring(st, Vector3(0.0, 0.04, 0.0), r_trig - 0.14, r_trig + 0.10, 0.08, 24, 0.02)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 1.0, 0.0), r_core * 0.46, r_core * 0.46, 1.4, 12, 0.03)
		st.generate_tangents()
		return st.commit())
	base_mi.material_override = CraftPropMeshes.weathered_material(Palette.CHARCOAL, 0.78, 0.34, 0.0, "bumper_base")
	add_child(base_mi)

	# Exposed solenoid copper coil rings
	var coil_mi := MeshInstance3D.new()
	coil_mi.name = "SolenoidCoils"
	coil_mi.mesh = CraftPropMeshes.cached_mesh("pinball_bumper_coils_%.2f" % r_core, func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 4:
			var y := 0.62 + float(i) * 0.28
			CraftPropMeshes.bevel_ring(st, Vector3(0.0, y, 0.0), r_core * 0.48, r_core * 0.74, 0.16, 16, 0.03)
		st.generate_tangents()
		return st.commit())
	coil_mi.material_override = CraftPropMeshes.weathered_material(Palette.COPPER, 0.42, 0.62, 0.0, "bumper_coil")
	add_child(coil_mi)

	# Animated mushroom bell crown
	_crown_node = Node3D.new()
	_crown_node.name = "BumperCrown"
	_crown_node.position = Vector3(0.0, 2.05, 0.0)
	add_child(_crown_node)

	var skirt_mi := MeshInstance3D.new()
	skirt_mi.name = "BumperSkirt"
	skirt_mi.mesh = CraftPropMeshes.cached_mesh("pinball_bumper_skirt_%.2f" % r_core, func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, -0.35, 0.0), r_core * 0.98, r_core * 1.04, 0.92, 18, 0.06)
		for i in 8:
			var ang := TAU * float(i) / 8.0
			var xf := Transform3D(Basis(Vector3.UP, ang), Vector3(cos(ang) * (r_core * 0.96), -0.36, sin(ang) * (r_core * 0.96)))
			CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.32, 0.56, 0.36), 0.04, 0.6, xf)
		st.generate_tangents()
		return st.commit())
	skirt_mi.material_override = CraftPropMeshes.weathered_material(Palette.LEDGER_CREAM, 0.58, 0.18, 0.0, "bumper_skirt")
	_crown_node.add_child(skirt_mi)

	# Domed brass cap with 8-point radial star silhouette (top-down radial carrier)
	var cap_mi := MeshInstance3D.new()
	cap_mi.name = "BumperCap"
	cap_mi.mesh = CraftPropMeshes.cached_mesh("pinball_bumper_cap_%.2f" % r_core, func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 0.36, 0.0), r_core * 1.06, r_core * 0.72, 0.54, 18, 0.08)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 0.72, 0.0), r_core * 0.45, r_core * 0.28, 0.24, 12, 0.04)
		for i in 8:
			var ang := TAU * float(i) / 8.0
			var xf := Transform3D(Basis(Vector3.UP, ang), Vector3.ZERO)
			CraftPropMeshes.bevel_box(st, Vector3(r_core * 0.52, 0.64, 0.0), Vector3(r_core * 0.68, 0.14, 0.22), 0.03, 0.6, xf)
		st.generate_tangents()
		return st.commit())
	cap_mi.material_override = CraftPropMeshes.weathered_material(_cfg.accent_color, 0.44, 0.45, 0.0, "bumper_cap")
	_crown_node.add_child(cap_mi)

	# Equatorial emissive charge collar (FlashGuard controlled)
	var collar_mi := MeshInstance3D.new()
	collar_mi.name = "ChargeCollar"
	collar_mi.mesh = CraftPropMeshes.cached_mesh("pinball_bumper_collar_%.2f" % r_core, func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		CraftPropMeshes.bevel_ring(st, Vector3(0.0, 0.02, 0.0), r_core * 0.92, r_core * 1.09, 0.28, 20, 0.03)
		st.generate_tangents()
		return st.commit())
	_collar_mat = CraftPropMeshes.weathered_material(Palette.ARC, 0.32, 0.2, 0.95, "bumper_collar").duplicate() as StandardMaterial3D
	_collar_mat.emission_enabled = true
	_collar_mat.emission = Palette.ARC
	drop(FlashGuard.set_emission(_collar_mat, 0.65, 1.0))
	collar_mi.material_override = _collar_mat
	_crown_node.add_child(collar_mi)

	# Telescopic overcharge fins (colour-independent silhouette expansion when boosted)
	_fins_node = Node3D.new()
	_fins_node.name = "OverchargeFins"
	_crown_node.add_child(_fins_node)
	var fin_mi := MeshInstance3D.new()
	fin_mi.mesh = CraftPropMeshes.cached_mesh("pinball_bumper_fins_%.2f" % r_core, func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 8:
			var ang := TAU * float(i) / 8.0 + PI / 8.0
			var xf := Transform3D(Basis(Vector3.UP, ang), Vector3.ZERO)
			CraftPropMeshes.bevel_box(st, Vector3(r_core * 0.92, 0.24, 0.0), Vector3(0.34, 0.24, 0.14), 0.02, 0.6, xf)
		st.generate_tangents()
		return st.commit())
	fin_mi.material_override = CraftPropMeshes.weathered_material(Palette.BRASS, 0.46, 0.55, 0.0, "bumper_fin")
	_fins_node.add_child(fin_mi)

	# Expanding radial blast shock-ring (material alpha fade, zero GeometryInstance3D.transparency writes)
	_shock_ring = MeshInstance3D.new()
	_shock_ring.name = "ShockRing"
	_shock_ring.position = Vector3(0.0, 0.35, 0.0)
	_shock_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shock_ring.mesh = CraftPropMeshes.cached_mesh("pinball_bumper_shock_ring", func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		CraftPropMeshes.bevel_ring(st, Vector3.ZERO, 0.86, 1.0, 0.22, 24, 0.02)
		st.generate_tangents()
		return st.commit())
	_shock_mat = CraftPropMeshes.weathered_material(Palette.ARC, 0.34, 0.18, _cfg.active_emission, "bumper_shock").duplicate() as StandardMaterial3D
	_shock_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shock_mat.albedo_color = Color(Palette.ARC.r, Palette.ARC.g, Palette.ARC.b, 0.0)
	_shock_mat.emission_enabled = true
	_shock_mat.emission = Palette.ARC
	drop(FlashGuard.set_emission(_shock_mat, 0.8, _cfg.active_emission))
	_shock_ring.material_override = _shock_mat
	_shock_ring.visible = false
	add_child(_shock_ring)


func _reset_toy_state() -> void:
	_shot_cd = 0.0
	_player_prev = Vector3.INF
	_player_inside = false
	_player_cd = 0.0
	_tracked_enemies.clear()
	_last_enemies.clear()
	_squash = 0.0
	_squash_vel = 0.0
	_shock_vis_t = INF
	if is_instance_valid(_shock_ring):
		_shock_ring.visible = false
	if is_instance_valid(_crown_node):
		_crown_node.position.y = 2.05
		_crown_node.scale = Vector3.ONE


func _step_toy_physics(delta: float, player: Node3D, enemies: Array) -> void:
	_shot_cd = maxf(0.0, _shot_cd - delta)
	_player_cd = maxf(0.0, _player_cd - delta)
	_last_enemies = enemies

	if _player_active(player):
		_step_player(player, enemies)
	_step_enemies(delta, enemies)


func _step_player(player: Node3D, enemies: Array) -> void:
	var ball := _player_position(player)
	if not ball.is_finite():
		return
	var vel := _player_velocity(player)
	var from := ball if _player_prev == Vector3.INF or _player_prev.distance_to(ball) > PinMath.SWEEP_MAX_M else _player_prev
	_player_prev = ball

	var center := global_position
	var hit := PinMath.nearest_point_on_segment_xz(center, from, ball)
	var near: Vector3 = hit["point"]
	var dist := sqrt(float(hit["dist_sq"]))
	var in_y := near.y >= center.y - 0.8 and near.y <= center.y + _cfg.height_m
	var trig_r := _cfg.trigger_radius_m + PinMath.BALL_RADIUS
	var leave_r := trig_r + _cfg.rearm_leave_margin_m

	if _player_inside:
		if not in_y or dist > leave_r:
			_player_inside = false
		return

	if not in_y or dist > trig_r or _player_cd > 0.0 or _global_cd > 0.0:
		return

	_player_inside = true
	_player_cd = _cfg.target_cooldown_s
	_global_cd = _cfg.cooldown_s
	trigger_count += 1

	var radial := Vector3(near.x - center.x, 0.0, near.z - center.z)
	if radial.length_squared() < 1e-4:
		var fallback := Vector3(-vel.x, 0.0, -vel.z)
		radial = fallback.normalized() if fallback.length_squared() > 1e-4 else Vector3.FORWARD
	else:
		radial = radial.normalized()

	var esc := PinMath.apply_corner_escape(_corner_history, _clock_s, ball, radial, escape_hint)
	var kick_dir: Vector3 = esc["dir"]
	var extra_lift := float(esc["extra_lift"])
	var oc_mult := _cfg.overcharge_force_mult if _overcharge_left > 0.0 else 1.0

	var dv := PinMath.momentum_preserving_kick(
		vel,
		kick_dir,
		_cfg.player_slow_kick * oc_mult,
		_cfg.player_fast_kick * oc_mult,
		_cfg.player_radial_bounce_mult,
		_cfg.player_speed_bonus_mps,
		_cfg.player_bonus_fade_low_mps,
		_cfg.player_bonus_fade_high_mps,
		_cfg.player_lift + extra_lift,
		_cfg.player_max_exit_speed
	)
	if player.has_method("add_velocity"):
		player.call("add_velocity", dv)
	var pre_flat := Vector3(vel.x, 0.0, vel.z)
	var post_flat := pre_flat + Vector3(dv.x, 0.0, dv.z)
	if pre_flat.length_squared() > 1.0 and post_flat.length_squared() > 1.0 \
			and pre_flat.normalized().dot(post_flat.normalized()) < 0.35 and player.has_method("match_roll"):
		player.call("match_roll")

	# A ball that is only shoved against it sets off nothing: the player has to bring the speed.
	if pre_flat.length() >= THROWN_MPS:
		drop(_detonate_enemy_blast(enemies, _cfg.blast_radius_m, 1.0, 0.0))
	_trigger_visual(1.0)
	_say_player_launched(dv, "pop_bumper")
	_say_triggered("player_contact", center + Vector3.UP * 1.4)


func _step_enemies(delta: float, enemies: Array) -> void:
	for id: int in _tracked_enemies.keys():
		var row: Dictionary = _tracked_enemies[id]
		row["cd"] = maxf(0.0, float(row["cd"]) - delta)
		var node: Variant = row["node"]
		if not is_instance_valid(node) or is_dead_actor(node):
			drop(_tracked_enemies.erase(id))

	var center := global_position
	var any_triggered := false
	for enemy: Node3D in enemies:
		var id: int = enemy.get_instance_id()
		var pos: Vector3 = enemy.global_position
		var row: Dictionary = _tracked_enemies.get(id, {"node": enemy, "inside": false, "cd": 0.0, "prev": Vector3.INF})
		var prev: Vector3 = row["prev"]
		var from := pos if prev == Vector3.INF or prev.distance_to(pos) > PinMath.SWEEP_MAX_M else prev
		row["prev"] = pos
		_tracked_enemies[id] = row

		var er := float(enemy.get("radius")) if enemy.get("radius") != null else 1.0
		var hit := PinMath.nearest_point_on_segment_xz(center, from, pos)
		var near: Vector3 = hit["point"]
		var dist := sqrt(float(hit["dist_sq"]))
		var in_y := near.y >= center.y - 1.0 and near.y <= center.y + _cfg.height_m
		var trig_r := _cfg.trigger_radius_m + er
		var leave_r := trig_r + _cfg.rearm_leave_margin_m

		if bool(row["inside"]):
			if not in_y or dist > leave_r:
				row["inside"] = false
			continue

		if not in_y or dist > trig_r or float(row["cd"]) > 0.0:
			continue

		row["inside"] = true
		row["cd"] = _cfg.target_cooldown_s
		_launch_single_enemy(enemy, near, 1.0, 0.0, false)
		any_triggered = true

	if any_triggered:
		trigger_count += 1
		if _global_cd <= 0.0:
			_global_cd = _cfg.cooldown_s
		_trigger_visual(1.0)
		_say_triggered("enemy_contact", center + Vector3.UP * 1.4)


func on_shot_hit(bolt: Dictionary, _collider: Object, hit_pos: Vector3, hit_normal: Vector3) -> bool:
	if _cfg.bolt_ricochet_bounces > 0:
		bolt["extra_bounces"] = maxi(int(bolt.get("extra_bounces", 0)), _cfg.bolt_ricochet_bounces)
		bolt["ricochet_home"] = true
		_say_ricocheted(hit_pos, hit_normal)
	if _shot_cd > 0.0:
		return true
	_shot_cd = _cfg.shot_cooldown_s
	_global_cd = _cfg.cooldown_s
	trigger_count += 1
	var bonus_dmg := float(bolt.get("damage", 10.0)) * _cfg.shot_damage_share
	var blast_r := _cfg.blast_radius_m * _cfg.shot_trigger_mult
	drop(_detonate_enemy_blast(_last_enemies, blast_r, _cfg.shot_trigger_mult, bonus_dmg))
	_trigger_visual(_cfg.shot_trigger_mult)
	_say_triggered("shot_blast", hit_pos)
	return true


func trigger_shot_blast(enemies: Array, bolt_damage := 12.0) -> int:
	_last_enemies = _sorted_live_enemies(enemies)
	_shot_cd = _cfg.shot_cooldown_s
	_global_cd = _cfg.cooldown_s
	trigger_count += 1
	var blast_r := _cfg.blast_radius_m * _cfg.shot_trigger_mult
	var launched := _detonate_enemy_blast(_last_enemies, blast_r, _cfg.shot_trigger_mult, bolt_damage * _cfg.shot_damage_share)
	_trigger_visual(_cfg.shot_trigger_mult)
	_say_triggered("shot_blast", global_position + Vector3.UP * 1.4)
	return launched


func sync_live_enemies(enemies: Array) -> void:
	_last_enemies = _sorted_live_enemies(enemies)


func _detonate_enemy_blast(enemies: Array, blast_r: float, force_mult: float, bonus_dmg: float) -> int:
	var launched := 0
	var center := global_position
	for raw: Variant in enemies:
		if not is_instance_valid(raw) or not (raw is Node3D):
			continue
		var enemy: Node3D = raw
		if enemy.has_method("is_dead") and bool(enemy.call("is_dead")):
			continue
		var pos: Vector3 = enemy.global_position
		if absf(pos.y - center.y) > _cfg.height_m + 1.5:
			continue
		var dist := Vector2(pos.x - center.x, pos.z - center.z).length()
		if dist > blast_r:
			continue
		var id: int = enemy.get_instance_id()
		var row: Dictionary = _tracked_enemies.get(id, {"node": enemy, "inside": false, "cd": 0.0, "prev": pos})
		if float(row["cd"]) > 0.0:
			continue
		row["cd"] = _cfg.target_cooldown_s
		_tracked_enemies[id] = row
		_launch_single_enemy(enemy, pos, force_mult, bonus_dmg)
		launched += 1
	return launched


func _launch_single_enemy(enemy: Node3D, near: Vector3, force_mult: float, bonus_dmg: float, set_off := true) -> void:
	var away := Vector3(near.x - global_position.x, 0.0, near.z - global_position.z)
	away = away.normalized() if away.length_squared() > 1e-4 else Vector3.FORWARD
	if not set_off and not _was_thrown(enemy):
		_nudge_off(enemy, away)
		return
	var oc_f := _cfg.overcharge_force_mult if _overcharge_left > 0.0 else 1.0
	var oc_d := _cfg.overcharge_damage_mult if _overcharge_left > 0.0 else 1.0

	var worth := _throw_worth(enemy)
	var res := PinMath.launch_enemy_chain(
		enemy,
		away,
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
	var dmg := (_cfg.contact_damage + float(stacks) * _cfg.chain_damage_step + bonus_dmg) * force_mult * oc_d * worth
	var dealt := _apply_enemy_damage(enemy, dmg, "pop_bumper")
	_say_enemy_launched(enemy, Vector3(res["velocity"]), dealt, stacks)


func _trigger_visual(intensity: float) -> void:
	var calm := 0.45 if MotionPrefs.reduced_motion else 1.0
	_squash = -0.35 * calm * minf(intensity, 1.35)
	_squash_vel = 11.5 * calm * minf(intensity, 1.35)
	_shock_vis_t = 0.0
	if is_instance_valid(_shock_ring):
		_shock_ring.visible = true
		_shock_ring.scale = Vector3(_cfg.core_radius_m, 1.0, _cfg.core_radius_m)


func _step_toy_visuals(delta: float) -> void:
	_squash_vel += (-260.0 * _squash - 14.0 * _squash_vel) * delta
	_squash += _squash_vel * delta
	if is_instance_valid(_crown_node):
		var ready_t := 1.0 - clampf(_global_cd / maxf(_cfg.cooldown_s, 0.01), 0.0, 1.0)
		_crown_node.position.y = lerpf(1.72, 2.05, ready_t) + _squash
		var sx := 1.0 - _squash * 0.45
		var sy := maxf(0.65, 1.0 + _squash * 0.55)
		_crown_node.scale = Vector3(sx, sy, sx)
	if is_instance_valid(_fins_node):
		var fin_s := 1.24 if _overcharge_left > 0.0 else 1.0
		_fins_node.scale = _fins_node.scale.lerp(Vector3(fin_s, 1.0, fin_s), 1.0 - exp(-14.0 * delta))
	if _collar_mat != null:
		if _overcharge_left > 0.0:
			var phase := 0.5 + 0.5 * sin(TAU * FlashGuard.rate(2.0) * _clock_s)
			_collar_mat.emission = Palette.ARC
			drop(FlashGuard.set_emission(_collar_mat, 0.85, lerpf(0.85, _cfg.active_emission, phase)))
		elif _global_cd > 0.0:
			_collar_mat.emission = Palette.LEDGER_CREAM
			drop(FlashGuard.set_emission(_collar_mat, 0.5, _cfg.active_emission))
		else:
			_collar_mat.emission = Palette.ARC
			drop(FlashGuard.set_emission(_collar_mat, 0.55, 0.95))
	if is_instance_valid(_shock_ring) and _shock_vis_t < 0.24:
		_shock_vis_t += delta
		var u := clampf(_shock_vis_t / 0.24, 0.0, 1.0)
		var r := lerpf(_cfg.core_radius_m, _cfg.blast_radius_m, 1.0 - pow(1.0 - u, 2.0))
		_shock_ring.scale = Vector3(r, maxf(0.15, 1.0 - u * 0.8), r)
		if _shock_mat != null:
			_shock_mat.albedo_color = Color(Palette.ARC.r, Palette.ARC.g, Palette.ARC.b, FlashGuard.alpha(0.85 * (1.0 - u)))
		if u >= 1.0:
			_shock_ring.visible = false
