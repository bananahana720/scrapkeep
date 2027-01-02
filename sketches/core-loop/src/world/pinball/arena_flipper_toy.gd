class_name ArenaFlipperToy
extends Node3D

## Giant mechanical Arena Flipper embedded in the arena floor.
## Triggered via integrated Pressure Plate (with spatial hysteresis + floor conduit gauge),
## elevated Shot Switch target (shoot from across the arena), or fast roll-on Auto-Spring.
## Sweeps deterministically across 60 / 90 / 120 Hz to swat entire enemy squads with lever-arm
## tip amplification or vault riding players into high aerial launches.
## Whoever places it calls step_toy, notify_player_jump_or_boost and on_shot_hit, and hears its signals.

const ArenaFlipperConfigScript := preload("res://src/world/pinball/arena_flipper_config.gd")
const PinballShotTargetScript := preload("res://src/world/pinball/pinball_shot_target.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Projectile := preload("res://src/combat/projectile.gd")
const SpatialHash := preload("res://src/combat/spatial_hash.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")

enum Phase { IDLE, SNAPPING, HOLDING, RETURNING, COOLING }


# How often one machine was thrown in a row, and when last.
class Chain:
	var at_s: float
	var stacks: int


# Where the blade meets a body: how early in the sweep, how far out along the blade, and which way it throws.
class Hit:
	var enemy: EnemyBase
	var sweep_order: float
	var s: float
	var lever_t: float
	var tangent: Vector3
	var radial: Vector3


signal fired(source: StringName, at: Vector3)
signal enemy_launched(enemy: EnemyBase, impulse: Vector3)
signal player_launched(impulse: Vector3)
signal bolt_ricocheted(at: Vector3, normal: Vector3)
signal shell_deflected(at: Vector3)

## +1.0 = left flipper (blade extends +X, swings CCW toward -Z);
## -1.0 = right flipper (mirrored: blade extends -X, swings CW toward -Z).
@export var handedness: float = 1.0

var config: ArenaFlipperConfig = ArenaFlipperConfigScript.new()
var phase := Phase.IDLE
var plate_pressed := false
var trigger_count := 0

var _clock_s := 0.0
var _chains: Dictionary[int, Chain] = {}
var _phase_t: float = 0.0
var _angle_rad: float = 0.0
var _blade_home := true
var _blade_moved_at := -2
var _rest_rad: float = 0.0
var _apex_rad: float = 0.0
var _struck_ids: Dictionary[int, bool] = {}
var _player_launched_this_cycle: bool = false
var _plate_latched: bool = false
var _player_boost_window: float = 0.0

var _blade_body: AnimatableBody3D
var _hinge_collar: MeshInstance3D
var _plate_disc: MeshInstance3D
var _plate_mat: StandardMaterial3D
var _tip_mat: StandardMaterial3D
var _conduit_mats: Array[StandardMaterial3D] = []
var _shot_switch: PinballShotTarget


static func drop(_result: Variant) -> void:
	pass


# Two flippers that share `chains` throw one machine to and fro harder each time.
func setup_toy(chains: Dictionary[int, Chain] = {}) -> void:
	_chains = chains
	for child in get_children():
		child.free()
	_build_toy_geometry()
	reset_toy()


func step_toy(delta: float, player: PlayerBall, enemies: Array[EnemyBase]) -> void:
	_clock_s += delta
	_step_toy_physics(delta, null if player == null or player.is_frozen() else player, enemies)
	_step_toy_visuals(delta)


func _sign_x() -> float:
	return 1.0 if handedness >= 0.0 else -1.0


func _plate_local() -> Vector3:
	return Vector3(config.plate_local_offset.x * _sign_x(), config.plate_local_offset.y, config.plate_local_offset.z)


func _switch_local() -> Vector3:
	return Vector3(config.shot_switch_local_offset.x * _sign_x(), config.shot_switch_local_offset.y, config.shot_switch_local_offset.z)


func notify_player_jump_or_boost() -> void:
	_player_boost_window = config.player_timing_window_s
	if plate_pressed and phase == Phase.IDLE:
		drop(fire(&"plate_jump"))


func fire(source: StringName = &"manual") -> bool:
	if phase != Phase.IDLE:
		return false
	phase = Phase.SNAPPING
	_phase_t = 0.0
	_struck_ids.clear()
	_player_launched_this_cycle = false
	trigger_count += 1
	_apply_blade_transform(_angle_rad, false)
	fired.emit(source, global_position + Vector3.UP * 0.8)
	return true


func _build_toy_geometry() -> void:
	var sgn := _sign_x()
	_rest_rad = deg_to_rad(config.rest_angle_deg) * sgn
	_apex_rad = _rest_rad + deg_to_rad(config.sweep_angle_deg) * sgn
	_angle_rad = _rest_rad

	# 1. Hinge Housing (solid Layer-1 StaticBody3D)
	var hinge_body := StaticBody3D.new()
	hinge_body.name = "FlipperHinge"
	hinge_body.collision_layer = 1
	hinge_body.collision_mask = 0
	var hcs := CollisionShape3D.new()
	var hcyl := CylinderShape3D.new()
	hcyl.radius = config.hinge_radius_m
	hcyl.height = 1.5
	hcs.shape = hcyl
	hcs.position = Vector3(0.0, 0.75, 0.0)
	hinge_body.add_child(hcs)
	var hinge_mi := MeshInstance3D.new()
	hinge_mi.mesh = CraftPropMeshes.cached_mesh("pinball_flipper_hinge_%.2f" % config.hinge_radius_m, func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		CraftPropMeshes.bevel_cyl(st, Vector3(0.0, 0.65, 0.0), config.hinge_radius_m, config.hinge_radius_m * 0.94, 1.3, 12, 0.05)
		CraftPropMeshes.bolt_ring(st, Vector3(0.0, 1.32, 0.0), config.hinge_radius_m * 0.76, 8, 0.09, 0.08)
		st.generate_tangents()
		return st.commit())
	hinge_mi.material_override = CraftPropMeshes.weathered_material(Palette.CHARCOAL, 0.78, 0.36, 0.0, "flipper_hinge")
	hinge_body.add_child(hinge_mi)
	add_child(hinge_body)

	_hinge_collar = MeshInstance3D.new()
	_hinge_collar.name = "HingeRecoilCollar"
	_hinge_collar.position = Vector3(0.0, 1.24, 0.0)
	_hinge_collar.mesh = CraftPropMeshes.cached_mesh("pinball_flipper_collar_%.2f" % config.hinge_radius_m, func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		CraftPropMeshes.bevel_ring(st, Vector3.ZERO, config.hinge_radius_m * 0.65, config.hinge_radius_m * 1.08, 0.24, 16, 0.03)
		st.generate_tangents()
		return st.commit())
	_hinge_collar.material_override = CraftPropMeshes.weathered_material(Palette.BRASS, 0.44, 0.55, 0.0, "flipper_collar")
	add_child(_hinge_collar)

	# 2. Tapered Steel Flipper Blade (AnimatableBody3D, sync_to_physics=false)
	_blade_body = AnimatableBody3D.new()
	_blade_body.name = "FlipperBlade"
	_blade_body.sync_to_physics = false
	_blade_body.collision_layer = 1
	_blade_body.collision_mask = 0
	var bcs := CollisionShape3D.new()
	var bbox := BoxShape3D.new()
	bbox.size = Vector3(config.blade_length_m, config.blade_height_m, (config.blade_root_width_m + config.blade_tip_width_m) * 0.5)
	bcs.shape = bbox
	bcs.position = Vector3(config.blade_length_m * 0.5 * sgn, config.blade_height_m * 0.5, 0.0)
	_blade_body.add_child(bcs)

	var blade_mi := MeshInstance3D.new()
	blade_mi.name = "BladeSteel"
	blade_mi.mesh = CraftPropMeshes.cached_mesh("pinball_flipper_blade_%.2f_%.0f" % [config.blade_length_m, sgn], func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var segs := 4
		for i in segs:
			var t0 := float(i) / float(segs)
			var t1 := float(i + 1) / float(segs)
			var tm := (t0 + t1) * 0.5
			var seg_len := config.blade_length_m / float(segs)
			var w := lerpf(config.blade_root_width_m, config.blade_tip_width_m, tm)
			CraftPropMeshes.bevel_box(st, Vector3(tm * config.blade_length_m * sgn, config.blade_height_m * 0.5, 0.0), Vector3(seg_len + 0.08, config.blade_height_m, w), 0.06, 0.5)
		st.generate_tangents()
		return st.commit())
	blade_mi.material_override = CraftPropMeshes.weathered_material(Palette.STEEL_PLATE, 0.68, 0.42, 0.0, "flipper_blade")
	_blade_body.add_child(blade_mi)

	# Sweet-spot tip collar + directional top chevrons (colour + shape carrier)
	_tip_mat = CraftPropMeshes.weathered_material(Palette.LEDGER_CREAM, 0.38, 0.25, 0.65, "flipper_tip").duplicate() as StandardMaterial3D
	_tip_mat.emission_enabled = true
	_tip_mat.emission = config.accent_color
	drop(FlashGuard.set_emission(_tip_mat, 0.35, 0.65))

	var tip_mi := MeshInstance3D.new()
	tip_mi.name = "BladeTipSweetSpot"
	tip_mi.mesh = CraftPropMeshes.cached_mesh("pinball_flipper_tip_%.2f_%.0f" % [config.blade_length_m, sgn], func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var tip_len := config.blade_length_m * 0.28
		var tip_x := (config.blade_length_m - tip_len * 0.5) * sgn
		CraftPropMeshes.bevel_box(st, Vector3(tip_x, config.blade_height_m * 0.54, 0.0), Vector3(tip_len, config.blade_height_m * 0.96, config.blade_tip_width_m + 0.16), 0.05, 0.6)
		for k in 3:
			var cx := lerpf(2.2, config.blade_length_m - 1.4, float(k) / 2.0) * sgn
			CraftPropMeshes.bevel_box(st, Vector3(cx, config.blade_height_m + 0.06, -0.08), Vector3(0.42, 0.10, 0.64), 0.02, 0.8)
		st.generate_tangents()
		return st.commit())
	tip_mi.material_override = _tip_mat
	_blade_body.add_child(tip_mi)
	add_child(_blade_body)

	# 3. Floor Sweep-Arc Guide Rail (diegetic footprint showing exact blade sweep)
	var arc_mi := MeshInstance3D.new()
	arc_mi.name = "SweepArcTrack"
	arc_mi.mesh = CraftPropMeshes.cached_mesh("pinball_flipper_arc_%.2f_%.0f" % [config.blade_length_m, sgn], func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var steps := 10
		for i in steps:
			var u := (float(i) + 0.5) / float(steps)
			var ang := lerpf(_rest_rad, _apex_rad, u)
			var bx := cos(ang) * config.blade_length_m * sgn
			var bz := -sin(ang) * config.blade_length_m * sgn
			var xf := Transform3D(Basis(Vector3.UP, ang), Vector3(bx, 0.03, bz))
			CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.32, 0.06, 0.92), 0.015, 0.8, xf)
		st.generate_tangents()
		return st.commit())
	arc_mi.material_override = CraftPropMeshes.weathered_material(Palette.BRASS, 0.62, 0.35, 0.0, "flipper_arc")
	add_child(arc_mi)

	# 4. Integrated Floor Pressure Plate + Segmented Conduit Cooldown Gauge
	var plate_pos := _plate_local()
	var curb_mi := MeshInstance3D.new()
	curb_mi.name = "PressurePlateCurb"
	curb_mi.position = plate_pos
	curb_mi.mesh = CraftPropMeshes.cached_mesh("pinball_plate_curb_%.2f" % config.plate_enter_radius_m, func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		CraftPropMeshes.bevel_ring(st, Vector3(0.0, 0.06, 0.0), config.plate_enter_radius_m - 0.05, config.plate_enter_radius_m + 0.30, 0.12, 16, 0.03)
		st.generate_tangents()
		return st.commit())
	curb_mi.material_override = CraftPropMeshes.weathered_material(Palette.CHARCOAL, 0.80, 0.35, 0.0, "plate_curb")
	add_child(curb_mi)

	_plate_mat = CraftPropMeshes.weathered_material(Palette.LEDGER_CREAM, 0.42, 0.22, 0.60, "flipper_plate").duplicate() as StandardMaterial3D
	_plate_mat.emission_enabled = true
	_plate_mat.emission = Palette.ARC
	drop(FlashGuard.set_emission(_plate_mat, 0.30, 0.60))

	_plate_disc = MeshInstance3D.new()
	_plate_disc.name = "PressurePlateDisc"
	_plate_disc.position = plate_pos + Vector3(0.0, 0.14, 0.0)
	_plate_disc.mesh = CraftPropMeshes.cached_mesh("pinball_plate_disc_%.2f" % config.plate_enter_radius_m, func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, config.plate_enter_radius_m * 0.94, config.plate_enter_radius_m * 0.88, 0.14, 16, 0.03)
		st.generate_tangents()
		return st.commit())
	_plate_disc.material_override = _plate_mat
	add_child(_plate_disc)

	# 5-segment floor power conduit connecting Pressure Plate -> Hinge
	_conduit_mats.clear()
	var to_hinge := -plate_pos
	var conduit_len := maxf(to_hinge.length() - config.plate_enter_radius_m * 0.5, 0.8)
	var conduit_dir := to_hinge.normalized() if to_hinge.length_squared() > 0.01 else Vector3.FORWARD
	var conduit_yaw := atan2(-conduit_dir.z, conduit_dir.x)
	var seg_mesh := CraftPropMeshes.cached_mesh("pinball_conduit_seg", func() -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		CraftPropMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.48, 0.07, 0.36), 0.015, 0.8)
		st.generate_tangents()
		return st.commit())
	for i in 5:
		var u := (float(i) + 0.5) / 5.0
		var seg_mi := MeshInstance3D.new()
		seg_mi.name = "ConduitBar_%d" % i
		seg_mi.position = plate_pos + conduit_dir * (config.plate_enter_radius_m * 0.55 + u * conduit_len * 0.72) + Vector3(0.0, 0.04, 0.0)
		seg_mi.rotation.y = conduit_yaw
		seg_mi.mesh = seg_mesh
		var smat := CraftPropMeshes.weathered_material(Palette.ARC, 0.38, 0.20, 0.65, "flipper_conduit").duplicate() as StandardMaterial3D
		smat.emission_enabled = true
		smat.emission = Palette.ARC
		drop(FlashGuard.set_emission(smat, 0.35, 0.65))
		seg_mi.material_override = smat
		_conduit_mats.append(smat)
		add_child(seg_mi)

	# 5. Elevated Shot Switch Target (shoot from across the arena to snap-fire!)
	_shot_switch = PinballShotTargetScript.new()
	_shot_switch.name = "FlipperShotSwitch"
	_shot_switch.position = _switch_local()
	_shot_switch.setup_target(config.shot_switch_radius_m, config.shot_switch_height_m, config.accent_color)
	add_child(_shot_switch)

	_apply_blade_transform(_rest_rad, true)


func on_shot_hit(bolt: Dictionary, collider: Object, hit_pos: Vector3, hit_normal: Vector3) -> void:
	if collider != _shot_switch:
		return
	_shot_switch.kick()
	drop(fire(&"shot_switch"))
	if config.bolt_ricochet_bounces <= 0:
		return
	bolt["extra_bounces"] = maxi(int(bolt.get("extra_bounces", 0)), config.bolt_ricochet_bounces)
	bolt["ricochet_home"] = true
	bolt_ricocheted.emit(hit_pos, hit_normal)


func reset_toy() -> void:
	_clock_s = 0.0
	trigger_count = 0
	phase = Phase.IDLE
	_phase_t = 0.0
	_angle_rad = _rest_rad
	_struck_ids.clear()
	_player_launched_this_cycle = false
	plate_pressed = false
	_plate_latched = false
	_player_boost_window = 0.0
	_blade_home = true
	_apply_blade_transform(_rest_rad, true)
	_shot_switch.reset_target()


func _step_toy_physics(delta: float, player: PlayerBall, enemies: Array[EnemyBase]) -> void:
	_player_boost_window = maxf(0.0, _player_boost_window - delta)
	var has_ball := player != null
	var ball_pos := player.ball_position() if has_ball else Vector3.INF
	var ball_vel := player.state.velocity if has_ball else Vector3.ZERO

	_step_pressure_plate(ball_pos, has_ball)
	if phase == Phase.IDLE and has_ball and config.auto_spring_enabled:
		_check_auto_spring(ball_pos, ball_vel)

	match phase:
		Phase.IDLE:
			# It waits to turn solid until the ball is out of it, and then stays solid.
			_blade_home = _blade_home or not has_ball or _ball_clear_of_blade(ball_pos, _rest_rad)
			_apply_blade_transform(_rest_rad, _blade_home)
		Phase.SNAPPING:
			var prev_angle := _angle_rad
			_phase_t += delta
			var u := clampf(_phase_t / maxf(config.snap_duration_s, 0.001), 0.0, 1.0)
			var eased := 1.0 - pow(1.0 - u, 3.0)
			_angle_rad = lerpf(_rest_rad, _apex_rad, eased)
			_blade_home = false
			_apply_blade_transform(_angle_rad, false)
			_sweep_actors(prev_angle, _angle_rad, player, ball_pos, ball_vel, enemies)
			if _phase_t >= config.snap_duration_s:
				phase = Phase.HOLDING
				_phase_t = 0.0
		Phase.HOLDING:
			_phase_t += delta
			var clear := not has_ball or _ball_clear_of_blade(ball_pos, _apex_rad)
			_apply_blade_transform(_apex_rad, clear)
			if has_ball and not _player_launched_this_cycle:
				_check_late_ramp_ride(player, ball_pos, ball_vel)
			if _phase_t >= config.hold_duration_s:
				phase = Phase.RETURNING
				_phase_t = 0.0
		Phase.RETURNING:
			_phase_t += delta
			var u := clampf(_phase_t / maxf(config.return_duration_s, 0.001), 0.0, 1.0)
			_angle_rad = lerpf(_apex_rad, _rest_rad, u * u * (3.0 - 2.0 * u))
			_apply_blade_transform(_angle_rad, false)
			if _phase_t >= config.return_duration_s:
				_angle_rad = _rest_rad
				phase = Phase.COOLING
				_phase_t = 0.0
		Phase.COOLING:
			_phase_t += delta
			var clear := not has_ball or _ball_clear_of_blade(ball_pos, _rest_rad)
			_apply_blade_transform(_rest_rad, clear)
			if _phase_t >= config.cooldown_s:
				phase = Phase.IDLE
				_phase_t = 0.0


## Exact continuous swept-sector intersection test across [theta_prev -> theta_next].
## Handles both handedness = +1 (blade along +X, sweeping CCW toward -Z) and -1 (mirrored along -X).
func _swept_hit_info(
		world_pos: Vector3,
		actor_radius: float,
		actor_half_h: float,
		theta_prev: float,
		theta_next: float,
		max_height: float
) -> Hit:
	var lp := global_transform.affine_inverse() * world_pos
	if lp.y + actor_half_h < -0.25 or lp.y - actor_half_h > max_height:
		return null
	var sgn := _sign_x()
	# Mirror X into canonical +X right-handed frame so left & right flippers share identical math!
	var u := lp.x * sgn
	var v := -lp.z
	var a_prev := theta_prev * sgn
	var a_next := theta_next * sgn
	var r := sqrt(u * u + v * v)
	var tip_half_w := config.blade_tip_width_m * 0.5
	if r > config.blade_length_m + actor_radius + tip_half_w or r < 0.0001:
		return null

	var phi := atan2(v, u)
	var d_sweep := maxf(0.0, a_next - a_prev)
	var rel := angle_difference(a_prev, phi)

	var s_approx := clampf(r, 0.0, config.blade_length_m)
	var half_w := lerpf(config.blade_root_width_m, config.blade_tip_width_m, s_approx / maxf(config.blade_length_m, 0.01)) * 0.5
	var n_prev := Vector2(-sin(a_prev), cos(a_prev))
	if rel < 0.0 and Vector2(u, v).dot(n_prev) < -half_w * 0.25:
		return null

	var hit_a: float
	var sweep_order: float
	if rel >= 0.0 and rel <= d_sweep:
		hit_a = phi
		sweep_order = rel
	else:
		var err_prev := absf(angle_difference(a_prev, phi))
		var err_next := absf(angle_difference(a_next, phi))
		if err_prev <= err_next:
			hit_a = a_prev
			sweep_order = 0.0
		else:
			hit_a = a_next
			sweep_order = d_sweep

	var blade_dir := Vector2(cos(hit_a), sin(hit_a))
	var p2 := Vector2(u, v)
	var s := clampf(p2.dot(blade_dir), 0.0, config.blade_length_m)
	var closest := blade_dir * s
	var exact_half_w := lerpf(config.blade_root_width_m, config.blade_tip_width_m, s / maxf(config.blade_length_m, 0.01)) * 0.5
	var reach := actor_radius + exact_half_w
	if p2.distance_squared_to(closest) > reach * reach:
		return null

	var lever_t := clampf((s - config.hinge_dead_radius_m) / maxf(config.blade_length_m - config.hinge_dead_radius_m, 0.01), 0.0, 1.0)
	# Map canonical sweep tangent (-sin(a), +cos(a)) & radial (cos(a), sin(a)) back from mirrored local space
	var tangent_local := Vector3(-sin(hit_a) * sgn, 0.0, -cos(hit_a))
	var radial_local := Vector3(cos(hit_a) * sgn, 0.0, -sin(hit_a))
	var hit := Hit.new()
	hit.sweep_order = sweep_order
	hit.s = s
	hit.lever_t = lever_t
	hit.tangent = (global_basis * tangent_local).slide(Vector3.UP).normalized()
	hit.radial = (global_basis * radial_local).slide(Vector3.UP).normalized()
	return hit


func _sweep_actors(theta_prev: float, theta_next: float, player: PlayerBall, ball_pos: Vector3, ball_vel: Vector3, enemies: Array[EnemyBase]) -> void:
	if player != null and not _player_launched_this_cycle:
		var p_hit := _swept_hit_info(ball_pos, Tuning.RADIUS, Tuning.RADIUS, theta_prev, theta_next, config.blade_height_m + 1.2)
		if p_hit != null:
			_launch_player(player, ball_vel, p_hit, 1.0)

	var hits: Array[Hit] = []
	for enemy in enemies:
		if enemy.is_dead() or _struck_ids.has(enemy.get_instance_id()):
			continue
		var hit := _swept_hit_info(enemy.global_position, enemy.radius, enemy.half_height, theta_prev, theta_next, config.enemy_hit_height_m)
		if hit != null:
			hit.enemy = enemy
			hits.append(hit)

	hits.sort_custom(func(a: Hit, b: Hit) -> bool:
		if not is_equal_approx(a.sweep_order, b.sweep_order):
			return a.sweep_order < b.sweep_order
		if not is_equal_approx(a.s, b.s):
			return a.s < b.s
		return SpatialHash.target_before(a.enemy, b.enemy))

	for hit in hits:
		_struck_ids[hit.enemy.get_instance_id()] = true
		_swat_enemy(hit)

	for shell: Projectile in get_tree().get_nodes_in_group("enemy_shot"):
		if not shell.returned and _swept_hit_info(shell.global_position, 0.9, 0.9, theta_prev, theta_next, config.shell_hit_height_m) != null and shell.bat():
			shell_deflected.emit(shell.global_position)


func _swat_enemy(hit: Hit) -> void:
	var enemy := hit.enemy
	var curve := pow(hit.lever_t, config.lever_exponent)
	var mult := lerpf(1.0, config.enemy_tip_multiplier, curve)
	var base_spd := minf(config.enemy_impulse * mult, config.enemy_max_launch_mps)
	var flat_dir := (hit.tangent + hit.radial * (config.enemy_tip_fan_share * hit.lever_t)).normalized()
	var pitch := deg_to_rad(config.enemy_launch_pitch_deg)
	var lift_spd := minf(base_spd * sin(pitch), config.enemy_lift * mult)

	# A machine still flying from the last throw leaves faster than it came.
	var id := enemy.get_instance_id()
	var in_speed := maxf(Vector2(enemy.velocity.x, enemy.velocity.z).length(), enemy.knocked_speed())
	var last: Chain = _chains.get(id)
	var chained := last != null and _clock_s - last.at_s <= config.chain_window_s and (in_speed >= 4.0 or enemy.is_knocked())
	var chain := Chain.new()
	chain.at_s = _clock_s
	chain.stacks = mini(last.stacks + 1, config.max_chain_stacks) if chained else 0
	_chains[id] = chain
	var speed := base_spd * cos(pitch) / pow(maxf(enemy.weight, 0.5), config.enemy_weight_exp)
	if chained:
		speed = minf(maxf(speed, in_speed * config.chain_speed_mult + config.chain_speed_floor), config.max_chain_speed)
	enemy.redirect_knock(flat_dir, speed, lift_spd)
	if enemy.weight <= 3.5:
		enemy.knockdown(config.enemy_knockdown_s + config.enemy_tip_knockdown_bonus_s * curve, flat_dir, 0.01) # stagger reaction; redirect_knock set exact speed!
	enemy.last_damage_source = "arena_flipper"
	drop(enemy.take_damage(config.contact_damage * lerpf(1.0, config.enemy_tip_damage_mult, curve) + float(chain.stacks) * config.chain_damage_step))
	enemy_launched.emit(enemy, flat_dir * speed + Vector3.UP * lift_spd)


func _launch_player(player: PlayerBall, ball_vel: Vector3, hit: Hit, scale_mult: float) -> void:
	_player_launched_this_cycle = true
	var lever_t := hit.lever_t
	var curve := pow(lever_t, config.lever_exponent)
	var p_mult := lerpf(1.0, config.player_tip_multiplier, curve)
	var f_hat := hit.tangent
	var v_flat := Vector3(ball_vel.x, 0.0, ball_vel.z)
	var v_along := v_flat.dot(f_hat)

	# The timing is the skill: jump or boost as the bat swings. Speed alone does not earn it.
	var apex_boosted := _player_boost_window > 0.0
	var bonus_fwd := config.player_apex_boost_fwd_mps if apex_boosted else 0.0
	var bonus_up := config.player_apex_boost_up_mps if apex_boosted else 0.0

	var speed_top := maxf(v_flat.length(), config.player_max_exit_speed)
	var min_target := (config.player_base_forward_mps * p_mult + bonus_fwd) * scale_mult
	var target_along := maxf(absf(v_along) + (config.player_min_kick_mps * p_mult) * scale_mult, min_target)
	target_along = minf(target_along, speed_top)
	var push_flat := f_hat * (target_along - v_along)

	var target_up := (config.player_base_up_mps + config.player_tip_up_bonus_mps * lever_t + bonus_up) * scale_mult
	target_up = minf(target_up, config.player_top_up_mps if apex_boosted else config.player_plain_up_mps)
	var push_y := maxf(target_up - ball_vel.y, 0.0) if ball_vel.y >= 0.0 else (target_up - ball_vel.y)
	var push := Vector3(push_flat.x, push_y, push_flat.z)

	player.end_smash()
	player.refresh_air()
	player.add_velocity(push)
	player_launched.emit(push)


func _step_pressure_plate(ball_pos: Vector3, has_ball: bool) -> void:
	if not has_ball:
		plate_pressed = false
		_plate_latched = false
		return
	var lp := global_transform.affine_inverse() * ball_pos
	var p_local := _plate_local()
	var d_xz := Vector2(lp.x - p_local.x, lp.z - p_local.z).length()
	var y_ok := lp.y >= p_local.y - 0.5 and lp.y <= p_local.y + 1.8
	# Spatial hysteresis: enter at 2.15 m, release only beyond 2.65 m
	if plate_pressed:
		plate_pressed = y_ok and d_xz <= config.plate_exit_radius_m
		if not plate_pressed:
			_plate_latched = false
	elif y_ok and d_xz <= config.plate_enter_radius_m:
		plate_pressed = true
		if not _plate_latched:
			_plate_latched = true
			drop(fire(&"pressure_plate"))


func _check_auto_spring(ball_pos: Vector3, ball_vel: Vector3) -> void:
	if Vector2(ball_vel.x, ball_vel.z).length() < config.auto_spring_min_speed_mps:
		return
	var hit := _swept_hit_info(ball_pos, Tuning.RADIUS + 0.35, Tuning.RADIUS, _rest_rad, _rest_rad + 0.04 * _sign_x(), config.blade_height_m + 0.8)
	if hit != null:
		drop(fire(&"auto_spring"))


func _check_late_ramp_ride(player: PlayerBall, ball_pos: Vector3, ball_vel: Vector3) -> void:
	if player.speed_tier() < SpeedTier.CRUISE:
		return
	var hit := _swept_hit_info(ball_pos, Tuning.RADIUS + 0.25, Tuning.RADIUS, _apex_rad - 0.03 * _sign_x(), _apex_rad, config.blade_height_m + 1.0)
	if hit == null:
		return
	var flat_v := Vector3(ball_vel.x, 0.0, ball_vel.z)
	if flat_v.length() > 0.5 and flat_v.normalized().dot(hit.tangent) >= -0.25:
		_launch_player(player, ball_vel, hit, config.player_ramp_ride_scale)


func _ball_clear_of_blade(ball_pos: Vector3, angle: float) -> bool:
	return _swept_hit_info(ball_pos, Tuning.RADIUS + 0.25, Tuning.RADIUS + 0.25, angle, angle, config.blade_height_m + 0.6) == null


func _apply_blade_transform(angle: float, solid: bool) -> void:
	# A blade that turns solid in the step it swings would hit the ball at the speed of its jump.
	if absf(angle_difference(_blade_body.rotation.y, angle)) > 0.001:
		_blade_moved_at = Engine.get_physics_frames()
	_blade_body.rotation.y = angle
	_blade_body.collision_layer = 1 if solid and Engine.get_physics_frames() > _blade_moved_at + 1 else 0


func _recovery_ratio() -> float:
	var total := maxf(config.return_duration_s + config.cooldown_s, 0.01)
	match phase:
		Phase.IDLE:
			return 1.0
		Phase.RETURNING:
			return clampf(_phase_t / total, 0.0, 1.0)
		Phase.COOLING:
			return clampf((config.return_duration_s + _phase_t) / total, 0.0, 1.0)
		_:
			return 0.0


func _step_toy_visuals(delta: float) -> void:
	var ready_now := phase == Phase.IDLE
	var snapping := phase == Phase.SNAPPING
	var rec := _recovery_ratio()
	_shot_switch.step_visual(delta, rec)
	_plate_disc.position.y = move_toward(_plate_disc.position.y, 0.03 if plate_pressed else 0.14, delta * 2.2)
	var collar_y := 1.56 if snapping else (1.36 if phase == Phase.HOLDING else 1.24)
	_hinge_collar.position.y = move_toward(_hinge_collar.position.y, collar_y, delta * 3.8)
	if snapping:
		for mat: StandardMaterial3D in [_plate_mat, _tip_mat] + _conduit_mats:
			_glow(mat, Palette.LEDGER_CREAM, 0.80, config.active_emission)
		return
	if ready_now:
		_glow(_plate_mat, Palette.ARC, 0.30, 0.65)
		_glow(_tip_mat, config.accent_color, 0.35, 0.65)
	else:
		_glow(_plate_mat, Palette.SLATE, 0.08, 0.18)
		if phase == Phase.HOLDING:
			_glow(_tip_mat, Palette.ARC, 0.45, 1.15)
		else:
			_glow(_tip_mat, Palette.SLATE, 0.08, 0.18)
	var lit_bars := int(round(rec * float(_conduit_mats.size())))
	for i in _conduit_mats.size():
		if i < lit_bars:
			_glow(_conduit_mats[i], Palette.ARC, 0.35, 0.70)
		else:
			_glow(_conduit_mats[i], Palette.SLATE, 0.06, 0.12)


static func _glow(mat: StandardMaterial3D, color: Color, guarded: float, full: float) -> void:
	mat.emission = color
	drop(FlashGuard.set_emission(mat, guarded, full))
