extends "res://src/combat/enemy.gd"

const TelegraphRecord := preload("res://src/combat/telegraph_record.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const PackMind := preload("res://src/combat/pack_mind.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const OwlSling := preload("res://src/combat/owl_sling.gd")
const Projectile := preload("res://src/combat/projectile.gd")

const CYCLE := 3.6
const TELEGRAPH := 1.3
const FLIGHT := 1.9
const SHOT_RANGE := 75.0
const LEAD := 0.5
# How far beside a rolling ball one of a pack drops its shell. Nearer than BAT_REACH (combat.gd) the ball
# would send it back by rolling on, further than the blast it would hurt nobody.
const BESIDE := 3.0
# From further on the other side of the ball's line the shell would come down through the ball, so it falls on the near side.
const REACH_OVER := 14.0
const HP := 26.0
const SCRAP := 4
const BODY_PAINT := Palette.RUST
const POUCH := Vector3.UP * 2.6
const LENS_CLEARANCE := 2.5
const CLUSTER_RANGE := 10.0
const CLUSTER_MIN_RANGE := 4.5
const CLUSTER_COVER_RANGE := 28.0
const CLUSTER_COVER_SPEED := 9.0
const CLUSTER_TELEGRAPH := 0.85
const CLUSTER_SPREAD_DEG := 35.0
const CLUSTER_COUNT := 3
const CLUSTER_FLIGHT := 1.15
const CLUSTER_MIN_DIST := 4.0
const CLUSTER_MAX_DIST := 14.0
const CHAIN_BLAST_RADIUS := 7.0
const CHAIN_BLAST_DAMAGE := 40.0
const CHAIN_BAT_MIN_SPEED := 14.0
const BOWL_RADIUS := 5.5
const BOWL_KNOCK := 14.0
const COVER_MASK := 1

signal fired(origin: Vector3, landing: Vector3, flight: float)
signal released(ring: Dictionary)

var shots := 0
var beside := BESIDE
var cluster_shots := 0
var chain_detonations := 0
var reel_interrupts := 0
var bowl_scatters := 0
var _was_harpooned := false
var charge := 0.0
var recovery_seconds := TelegraphRecord.RECOVERY
var recover_left := 0.0

var _clock := 0.0
var _cluster_active := false
var _cluster_clock := 0.0
var _cluster_dir := Vector3.FORWARD
var _cluster_dist := 8.0
var _cluster_tele: Node3D
var _prime_cue: Node3D
var _muzzle: MeshInstance3D
var _muzzle_material: StandardMaterial3D
var windup_pose_enabled := true
var _swivel: Node3D
var _cart: MeshInstance3D
var _barrel: OwlSling.Rig
var _contacts: OwlSling.Contacts
var _cart_rest := Transform3D.IDENTITY
var _barrel_rest := Transform3D.IDENTITY
var _muzzle_at_rest := false
var _watch_flight := 0.0
var _watch_landing := Vector3.ZERO
var _watch_launch := Vector3.ZERO
var _parts_off_rest := false
var _built := false

const TUBE_RAISE := deg_to_rad(26.0)
const CART_SETTLE := deg_to_rad(4.0)
const POSE_RECOVERY := OwlSling.Rig.SETTLED
const RELOAD := 0.32
const SEARCH_END := 1.8


func setup(target_ref, terrain_ref, root_ref, live_ref: Callable, threat: float, spec_ref := {}) -> void:
	_setup_common(target_ref, terrain_ref, root_ref, live_ref, spec_ref)
	kind = "lobber"
	accepts_crowd_steering = false
	_set_health(HP * threat)
	scrap_value = SCRAP
	weight = 3.0
	radius = 1.3
	half_height = 2.0
	shots = 0
	cluster_shots = 0
	chain_detonations = 0
	reel_interrupts = 0
	bowl_scatters = 0
	_was_harpooned = false
	charge = 0.0
	recover_left = 0.0
	_clock = 0.0
	_cluster_active = false
	_cluster_clock = 0.0
	_muzzle_at_rest = false
	_watch_flight = 0.0
	_parts_off_rest = false
	if _built:
		_swivel.rotation = Vector3.ZERO
		if machine != null:
			machine.settle()
			return
		_parts_off_rest = true
		_reset_parts()
		_show_charge(0.0)
		return
	_built = true

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.4, 4.0, 2.4)
	shape.shape = box
	add_child(shape)
	_base_color = Palette.VERDIGRIS
	if EnemyClips.has_machine(kind):
		_swivel = Node3D.new()
		_swivel.name = "LobberBody"
		_visual_parent().add_child(_swivel)
		machine = EnemyClips.stand_machine(kind, _swivel, -half_height)
		_steers_far_mesh = _swivel
		return
	var parts := _parts()
	_material = Palette.solid(BODY_PAINT, 0.0, false)
	OwlSling.finish(_material, parts.finishes)
	_material.emission_on_uv2 = true
	_material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	EnemyModelKit.fade_at_lens(_material, LENS_CLEARANCE)
	_swivel = Node3D.new()
	_swivel.name = "LobberBody"
	_visual_parent().add_child(_swivel)
	var cart := MeshInstance3D.new()
	cart.name = "Carriage"
	cart.mesh = parts.cart
	cart.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cart.set_surface_override_material(0, _material)
	_swivel.add_child(cart)
	_cart = cart
	_contacts = OwlSling.Contacts.new(self, parts.patch, -half_height, 1.18, 0.52)
	_cart_rest = _cart.transform
	_barrel = OwlSling.Rig.new(parts, _material)
	_cart.add_child(_barrel)
	_barrel_rest = _barrel.transform
	_barrel.spread(0.0, _barrel_rest.affine_inverse() * POUCH)
	_muzzle_material = Palette.solid(Color("fff2d0"), 0.2)
	_muzzle_material.emission = Palette.HAZARD
	_muzzle_material.roughness = 0.12
	_muzzle_material.metallic_specular = 0.90
	_muzzle_material.rim_enabled = true
	_muzzle_material.rim = 1.0
	_muzzle_material.rim_tint = 0.80
	EnemyModelKit.fade_at_lens(_muzzle_material, LENS_CLEARANCE)
	_muzzle = MeshInstance3D.new()
	_muzzle.name = "LobberBulb"
	_muzzle.mesh = parts.bulb
	_muzzle.position = POUCH
	_muzzle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_muzzle.set_meta("no_shadow", true)
	_muzzle.set_surface_override_material(0, _muzzle_material)
	_visual_parent().add_child(_muzzle)


func reset_for_pool() -> void:
	_cancel_cluster()
	if _contacts != null:
		_contacts.hide()
	_watch_flight = 0.0
	_muzzle_at_rest = false
	_show_charge(0.0)
	super.reset_for_pool()


static var _shared: Dictionary = {}


static func _reset() -> void:
	_shared.clear()


static func _parts() -> Dictionary:
	if not _shared.is_empty():
		return _shared
	var scene := (load(ModelVariants.path("res://assets/models/world_one/enemy_lobber.glb")) as PackedScene).instantiate()
	var bulb := scene.find_child("LobberBulb*", true, false) as MeshInstance3D
	var bulb_radius := maxf(0.32, bulb.mesh.get_aabb().size.x * 0.5 * 0.61)
	var shot := preload("res://src/movement/rolling_shell.gd").mesh(bulb_radius, 3)
	var gradient := []
	for index in 32:
		gradient.append(Color.WHITE * (index / 31.0))
	_shared = {"cart": OwlSling.new().cart(), "wings": OwlSling.new().wings(), "band": OwlSling.new().band(),
		"cup": OwlSling.new().cradle(), "bulb": shot, "finishes": OwlSling.owl_finishes(BODY_PAINT), "bounce": mask_texture(gradient, 32),
		"patch": OwlSling.Contacts.patch()}
	scene.free()
	return _shared


func _apply_rest_look() -> void:
	super()
	if _material != null:
		_material.albedo_color = BODY_PAINT


# Its shot goes over a wall; only a roof over the ball stops it.
func lobs() -> bool:
	return true


func muzzle_point() -> Vector3:
	return machine.mouth() if machine != null else _pouch_point()


# It judges cover from here, whatever its arm does.
func _pouch_point() -> Vector3:
	return global_position + POUCH * body_size


func recovering() -> bool:
	return recover_left > 0.0


func is_clustering() -> bool:
	return _cluster_active


func knockdown(seconds: float, direction := Vector3.UP, force := 14.0) -> void:
	if _dead:
		return
	if _cluster_active:
		_cancel_cluster()
	else:
		AttackBudget.withdraw(self)
	_clock = minf(_clock, CYCLE - TELEGRAPH)
	recover_left = maxf(recover_left, seconds)
	_show_charge(0.0)
	super(seconds, direction, force)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	var step_dt := should_step_lod(delta)
	if step_dt <= 0.0:
		return
	_update_flash(step_dt)
	_move(step_dt, Vector3.ZERO)
	if _knockdown_left > 0.0:
		recover_left = maxf(recover_left, _knockdown_left)
		_show_charge(0.0)
		return
	_step_attack(step_dt)
	if machine != null:
		return
	if lod_tier == LodTier.NEAR and is_on_floor():
		_contacts.project(reaction_pivot.transform * _swivel.transform * _cart.transform,
			get_floor_normal(), OwlSling.WHEEL_LEFT, OwlSling.WHEEL_RIGHT)
	else:
		_contacts.hide()


# The crowd draws it turned the same way, so nothing jumps when the near body takes over.
func proxy_transform() -> Transform3D:
	return global_transform * _swivel.transform if machine != null else global_transform


func _step_attack(step_dt: float) -> void:
	if not _in_play() or target == null or not is_on_floor():
		_was_harpooned = false
		if _cluster_active:
			_cancel_cluster()
		else:
			_stand_down()
		_pose(0.0)
		return
	var player = target.get("player") if "player" in target else target
	var hooked_now := PackPressure.is_harpooned_by(self, player)
	if hooked_now:
		if not _was_harpooned:
			reel_interrupts += 1
			if world_root != null and is_inside_tree():
				FxLibrary.burst(world_root, "brass_spark", global_position + Vector3.UP * 1.2, 8)
		_was_harpooned = true
		if _cluster_active:
			_cancel_cluster()
		else:
			_stand_down()
		_clock = minf(_clock, CYCLE - TELEGRAPH)
		_show_charge(0.0)
		_pose(0.0)
		return
	_was_harpooned = false
	var to_ball: Vector3 = _ball() - global_position
	if to_ball.length_squared() > SHOT_RANGE * SHOT_RANGE:
		if _cluster_active:
			_cancel_cluster()
		else:
			_stand_down()
		_clock = 0.0
		if _watch_flight > 0.0:
			_watch_flight = 0.0
			_muzzle_at_rest = false
		_show_charge(0.0)
		return
	if windup_pose_enabled and to_ball.length_squared() > 0.25:
		var focus := to_ball
		if _watch_flight > 0.0:
			focus = (_watch_landing - global_position).lerp(to_ball, smoothstep(_watch_flight, _watch_flight + RELOAD, _clock))
		var local := global_basis.inverse() * focus
		# A built machine faces -Z like every hull. The old carriage faces +Z.
		var ahead := -local if machine != null else local
		_swivel.rotation.y = rotate_toward(_swivel.rotation.y, atan2(ahead.x, ahead.z), 4.6 * step_dt)
		if machine != null and is_proxy_rendered():
			_proxy.follow(self)
	if _cluster_active:
		_step_cluster(step_dt)
		return
	_clock += step_dt
	if charge <= 0.0 and AttackBudget.clocked_out(self):
		_stand_down()
		_clock = minf(_clock, CYCLE - TELEGRAPH)
	if recovering():
		_stand_down()
		recover_left = maxf(0.0, recover_left - step_dt)
		_show_charge(0.0)
		return
	if charge <= 0.0:
		if _clock < CYCLE - TELEGRAPH:
			AttackBudget.withdraw(self)
		elif _wants_cluster(to_ball):
			if AttackBudget.ask(self, CLUSTER_TELEGRAPH + CLUSTER_FLIGHT):
				_begin_cluster(to_ball)
			else:
				_clock = CYCLE - TELEGRAPH
			return
		elif _leads() and PackPressure.predict(target, TELEGRAPH + FLIGHT).distance_squared_to(global_position) > SHOT_RANGE * SHOT_RANGE:
			_clock = CYCLE - TELEGRAPH
			return
		elif not AttackBudget.ask_if_slow(self, TELEGRAPH + FLIGHT):
			_clock = CYCLE - TELEGRAPH
			return
	_show_charge(clampf((_clock - (CYCLE - TELEGRAPH)) / TELEGRAPH, 0.0, 1.0))
	if _clock < CYCLE:
		return
	_clock = 0.0
	_show_charge(0.0)
	var aim := _aim()
	var landing := Vector3(aim.x, Telegraph.ground_under(terrain, aim), aim.z)
	shots += 1
	_watch_shot(landing, FLIGHT)
	_pose(1.0)
	recover_left = recovery_seconds
	AttackBudget.loose(self)
	fired.emit(muzzle_point(), landing, FLIGHT)
	released.emit(_shell_ring())


func _in_pack() -> bool:
	return int(get_meta(AttackBudget.PACK_META, -1)) >= 0


func _leads() -> bool:
	return _in_pack() and not LandingBook.slow()


# A ball below cruise tier rolls under a shell without sending it back (combat.gd _bat_by_ball), so there the
# shell may fall right where it will be.
func _sends_back() -> bool:
	return target.speed_tier() >= SpeedTier.CRUISE


func _aim() -> Vector3:
	if _in_pack():
		return _spot_beside() if _sends_back() else PackPressure.predict(target, FLIGHT)
	return _ball() + target.planar_velocity() * FLIGHT * clampf(float(spec.get("lead", LEAD)), 0.0, 1.0)


# Beside where the ball will be, on the side it turns to when it gets out of the pack's way. Rolling
# on hurts, the other side is free, and turning into the shell sends it back.
func _spot_beside() -> Vector3:
	var at: Vector3 = PackPressure.predict(target, FLIGHT)
	var way: Vector3 = at - PackPressure.predict(target, FLIGHT - 0.1)
	var right := Vector3(way.x, 0.0, way.z).normalized().cross(Vector3.UP)
	var side := PackMind.way_out(self, int(get_meta(AttackBudget.PACK_META)), _ball(), right)
	if side * right.dot(global_position - at) < -REACH_OVER:
		side = -side
	return at + right * side * beside


func break_attack() -> void:
	if _cluster_active:
		_cancel_cluster()
	# What a cluster had drawn would go on as an ordinary shot.
	if charge > 0.0:
		_clock = 0.0
		_show_charge(0.0)


func _stand_down() -> void:
	AttackBudget.release(self)
	AttackBudget.withdraw(self)


static func should_cluster(flat_dist: float, speed: float, behind_cover: bool) -> bool:
	if flat_dist < CLUSTER_MIN_RANGE or flat_dist > CLUSTER_COVER_RANGE:
		return false
	if speed >= CLUSTER_COVER_SPEED:
		return false
	if flat_dist < CLUSTER_RANGE:
		return true
	return behind_cover


func _wants_cluster(to_ball: Vector3) -> bool:
	var flat_dist := Vector2(to_ball.x, to_ball.z).length()
	var speed := 0.0
	if target != null and target.has_method("planar_velocity"):
		var pv: Vector3 = target.planar_velocity()
		speed = Vector2(pv.x, pv.z).length()
	return should_cluster(flat_dist, speed, false if flat_dist < CLUSTER_RANGE or flat_dist > CLUSTER_COVER_RANGE or speed >= CLUSTER_COVER_SPEED else _behind_cover())


func _behind_cover() -> bool:
	if not is_inside_tree() or get_world_3d() == null:
		return false
	var from := _pouch_point()
	var to := _ball() + Vector3.UP * 0.5
	if from.distance_to(to) < 2.5:
		return false
	var query := PhysicsRayQueryParameters3D.create(from, to, COVER_MASK)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	return (hit["position"] as Vector3).distance_to(to) > 2.0


func _begin_cluster(to_ball: Vector3) -> void:
	_clear_prime_cue()
	_cluster_active = true
	_cluster_clock = 0.0
	var flat := Vector3(to_ball.x, 0.0, to_ball.z)
	_cluster_dir = flat.normalized() if flat.length() > 0.05 else Vector3.FORWARD
	_cluster_dist = clampf(flat.length(), CLUSTER_MIN_DIST, CLUSTER_MAX_DIST)
	_clear_cluster_tele()
	_cluster_tele = Telegraph.secondary_wedge(world_root, terrain, Threat.Type.INSTANT, global_position,
		_cluster_dir, _cluster_dist + 3.0, CLUSTER_SPREAD_DEG * 0.5 + 6.0, CLUSTER_TELEGRAPH, 3.5, CLUSTER_FLIGHT)
	_cluster_tele.owner_voice = "clank"
	_cluster_tele.mechanic_tag = "vault_rise"
	if machine == null and world_root != null and is_inside_tree():
		FxLibrary.burst(world_root, "steam_puff", muzzle_point(), 6)


func _step_cluster(delta: float) -> void:
	_cluster_clock += delta
	var prog := clampf(_cluster_clock / CLUSTER_TELEGRAPH, 0.0, 1.0)
	_show_charge(prog)
	if is_instance_valid(_cluster_tele):
		_cluster_tele.set_progress(prog)
	if _cluster_clock < CLUSTER_TELEGRAPH:
		return
	_fire_cluster()


func _fire_cluster() -> void:
	_clear_cluster_tele()
	_cluster_active = false
	_cluster_clock = 0.0
	_clock = 0.0
	_show_charge(0.0)
	recover_left = recovery_seconds
	AttackBudget.loose(self)
	var half_rad := deg_to_rad(CLUSTER_SPREAD_DEG * 0.5)
	var bungs: Array = []
	var before_ids := {}
	if is_inside_tree():
		for s in get_tree().get_nodes_in_group("enemy_shot"):
			before_ids[s.get_instance_id()] = true
	var dist := _cluster_dist
	if target != null:
		var now_flat := Vector3(_ball().x - global_position.x, 0.0, _ball().z - global_position.z)
		if now_flat.length() > 1.0:
			dist = clampf(now_flat.length(), CLUSTER_MIN_DIST, CLUSTER_MAX_DIST)
	var center := global_position + _cluster_dir * dist
	_watch_shot(Vector3(center.x, Telegraph.ground_under(terrain, center), center.z), CLUSTER_FLIGHT)
	_pose(1.0)
	for i in CLUSTER_COUNT:
		var frac := (float(i) / float(maxi(CLUSTER_COUNT - 1, 1))) * 2.0 - 1.0
		var dir := _cluster_dir.rotated(Vector3.UP, half_rad * frac)
		var aim := global_position + dir * dist
		var landing := _watch_landing if is_zero_approx(frac) else Vector3(aim.x, Telegraph.ground_under(terrain, aim), aim.z)
		fired.emit(muzzle_point(), landing, CLUSTER_FLIGHT)
	if is_inside_tree():
		for s in get_tree().get_nodes_in_group("enemy_shot"):
			if not before_ids.has(s.get_instance_id()) and s.get("lobber") == self:
				bungs.append(s)
	shots += 1
	cluster_shots += 1
	released.emit(_shell_ring())
	if bungs.size() >= 2 and world_root != null and is_inside_tree():
		var watcher := ClusterWatcher.new()
		watcher.name = "BungClusterWatcher"
		world_root.add_child(watcher)
		watcher.bind(self, bungs, target, world_root)


func _cancel_cluster() -> void:
	_cluster_active = false
	_cluster_clock = 0.0
	_clear_cluster_tele()
	_stand_down()


func _clear_cluster_tele() -> void:
	if is_instance_valid(_cluster_tele):
		_cluster_tele.queue_free()
	_cluster_tele = null


class PrimeCue extends Node3D:
	var owner_voice := "clank"
	var mechanic_tag := "vault_rise"
	var warn_seconds := TELEGRAPH
	var _anchor: WeakRef

	func bind(lobber: Node3D) -> void:
		_anchor = weakref(lobber)
		position = lobber.global_position
		add_to_group(Threat.GROUP)

	func threat_kind() -> String:
		return "threat_projectile"

	func threat_at() -> Vector3:
		var host = _anchor.get_ref() if _anchor != null else null
		return (host as Node3D).global_position if host != null and is_instance_valid(host) else global_position


func _begin_prime_cue() -> void:
	if is_instance_valid(_prime_cue) or _cluster_active or world_root == null or not is_inside_tree():
		return
	var cue := PrimeCue.new()
	cue.name = "LobberPrimeCue"
	cue.bind(self)
	world_root.add_child(cue)
	_prime_cue = cue
	if machine == null:
		FxLibrary.burst(world_root, "steam_puff", muzzle_point(), 4)


func _clear_prime_cue() -> void:
	if is_instance_valid(_prime_cue):
		_prime_cue.queue_free()
	_prime_cue = null


class ClusterWatcher extends Node:
	var _lobber: WeakRef
	var _bungs: Array = []
	var _target
	var _root: Node
	var _chained := false
	var _hit_player := false

	func bind(owner_lobber: Node3D, bungs: Array, target_ref, root_ref: Node) -> void:
		_lobber = weakref(owner_lobber)
		_target = target_ref
		_root = root_ref
		for b in bungs:
			b.claim_cluster_hit = _claim_hit
			_bungs.append(weakref(b))

	func _claim_hit() -> bool:
		var first := not _hit_player
		_hit_player = true
		return first

	func _physics_process(_delta: float) -> void:
		var alive: Array = []
		var any_returned := false
		for ref in _bungs:
			var shell = (ref as WeakRef).get_ref()
			if shell != null and is_instance_valid(shell):
				alive.append(shell)
				if bool(shell.get("returned")):
					any_returned = true
		if alive.is_empty():
			queue_free()
			return
		if any_returned and not _chained:
			if _bat_was_fast():
				_trigger_chain(alive)
			else:
				_chained = true

	func _bat_was_fast() -> bool:
		if _target == null:
			return false
		var player = _target.get("player") if "player" in _target else _target
		if player == null or not is_instance_valid(player) or not player.has_method("planar_velocity"):
			return false
		var pv: Vector3 = player.planar_velocity()
		return Vector2(pv.x, pv.z).length() >= CHAIN_BAT_MIN_SPEED

	func _trigger_chain(alive: Array) -> void:
		_chained = true
		var owner_lobber = _lobber.get_ref() if _lobber != null else null
		if owner_lobber != null and is_instance_valid(owner_lobber):
			owner_lobber.chain_detonations += 1
		for shell in alive:
			if not bool(shell.get("returned")) and shell.has_method("bat"):
				shell.bat()
			if shell.has_signal("returned_landed") and not shell.returned_landed.is_connected(_on_chain_landed):
				shell.returned_landed.connect(_on_chain_landed, CONNECT_ONE_SHOT)

	func _on_chain_landed(shell: Node3D) -> void:
		if not is_inside_tree():
			return
		var at: Vector3 = shell.landing if "landing" in shell else shell.global_position
		if _root != null and is_instance_valid(_root):
			FxLibrary.burst(_root, "brass_spark", at, 12)
			FxLibrary.burst(_root, "spark_core", at, 12, Palette.AMBER)
		var combat = _target.get("combat") if _target != null and "combat" in _target else null
		var sh = combat.get("spatial_hash") if combat != null else null
		var pool: Array = sh.query_radius(at, CHAIN_BLAST_RADIUS) if sh != null and sh.size() > 24 else get_tree().get_nodes_in_group("enemy")
		for enemy in pool:
			if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
				continue
			var offset: Vector3 = enemy.global_position - at
			if Vector2(offset.x, offset.z).length() > CHAIN_BLAST_RADIUS:
				continue
			var push := Vector3(offset.x, 0.0, offset.z)
			push = push.normalized() if push.length() > 0.05 else Vector3.FORWARD
			if enemy.has_method("knock"):
				enemy.knock(push + Vector3.UP * 0.35, 10.0)
			if combat != null and is_instance_valid(combat) and combat.has_method("strike"):
				combat.strike(enemy, "shell", CHAIN_BLAST_DAMAGE)
			elif enemy.has_method("take_damage"):
				enemy.take_damage(CHAIN_BLAST_DAMAGE)


# The cluster shot marks the ground it is about to hit, and that mark says "leave" by its own sound.
func mark_warns() -> bool:
	return _cluster_active


func _shell_ring() -> Dictionary:
	var shells := get_tree().get_nodes_in_group("enemy_shot")
	for i in range(shells.size() - 1, -1, -1):
		var shell = shells[i]
		if shell.get("lobber") == self and is_instance_valid(shell.get("ring")):
			return shell.ring.descriptor()
	return {}


func _watch_shot(landing: Vector3, duration: float) -> void:
	_watch_flight = duration
	_watch_landing = landing
	_watch_launch = muzzle_point()
	if machine != null:
		machine.show_load(0.0)
		if world_root != null and is_inside_tree():
			FxLibrary.burst(world_root, "steam_puff", _watch_launch, 6)
		return
	_muzzle.visible = false


func _reload() -> void:
	var fill := smoothstep(_watch_flight, _watch_flight + RELOAD, _clock)
	if machine != null:
		machine.show_load(fill)
		if fill >= 1.0:
			_watch_flight = 0.0
		return
	_muzzle.visible = fill > 0.0
	if _muzzle.visible:
		_muzzle.scale = Vector3.ONE * fill
	if fill >= 1.0:
		_watch_flight = 0.0


func _reflect_charge(value: float) -> void:
	var reacting := flash_amount() > 0.0 or strike_flashing()
	if value <= 0.0 or reacting:
		_material.emission_texture = null
		if not reacting:
			_material.emission_enabled = false
		return
	_material.emission_enabled = true
	_material.emission_texture = _shared.bounce
	_material.emission = Color("ff8d39")
	_material.emission_energy_multiplier = FlashGuard.spike(0.0, 4.6 * smoothstep(0.05, 1.0, value))


func _show_charge(value: float) -> void:
	if machine != null:
		_charge_machine(value)
		return
	if value <= 0.0 and charge <= 0.0 and _muzzle_at_rest and _prime_cue == null:
		if _watch_flight > 0.0:
			_reload()
		if _parts_off_rest or _watch_flight > 0.0 or _clock < SEARCH_END:
			_pose()
		return
	var was_charging := charge > 0.0
	charge = value
	_reflect_charge(value)
	if value <= 0.0:
		if was_charging or _prime_cue != null:
			_clear_prime_cue()
		if not _muzzle_at_rest:
			_muzzle_at_rest = true
			_muzzle.visible = true
			_muzzle_material.emission_energy_multiplier = FlashGuard.spike(0.8, 0.8)
			_muzzle.scale = Vector3.ONE
	else:
		if not was_charging and not _cluster_active:
			_begin_prime_cue()
		_muzzle_at_rest = false
		_muzzle_material.emission_energy_multiplier = FlashGuard.spike(0.8, 0.8 + value * 5.0)
		_muzzle.scale = Vector3.ONE * (1.0 + value * 0.9)
	_pose()


func _charge_machine(value: float) -> void:
	var was_charging := charge > 0.0
	charge = value
	if value <= 0.0:
		_clear_prime_cue()
		if _watch_flight > 0.0:
			_reload()
	elif not was_charging and not _cluster_active:
		_begin_prime_cue()


func on_struck(hit_kind: String, _part: String, _result: Dictionary) -> void:
	note_player_bait(hit_kind)
	if hit_kind in ["ram", "stomp", "slam"] and (_was_harpooned or _knocked_speed() >= 4.0):
		_bowl_nearby_enemies()


func _bowl_nearby_enemies() -> void:
	if not is_inside_tree():
		return
	var origin := global_position
	var peers := AttackBudget.nearby_units(origin, BOWL_RADIUS, get_tree())
	peers.sort_custom(func(a, b):
		var pa: Vector3 = (a as Node3D).global_position
		var pb: Vector3 = (b as Node3D).global_position
		var da := pa.distance_squared_to(origin)
		var db := pb.distance_squared_to(origin)
		if not is_equal_approx(da, db):
			return da < db
		if not is_equal_approx(pa.x, pb.x):
			return pa.x < pb.x
		return pa.z < pb.z)
	var hits := 0
	for peer in peers:
		if peer == self or not is_instance_valid(peer) or not (peer is Node3D):
			continue
		if peer.has_method("is_dead") and peer.is_dead():
			continue
		var away: Vector3 = peer.global_position - global_position
		away.y = 0.0
		var dir := away.normalized() if away.length_squared() > 0.01 else Vector3.RIGHT
		if peer.has_method("knock"):
			peer.knock(dir, BOWL_KNOCK)
			hits += 1
	if hits > 0:
		bowl_scatters += 1
		if world_root != null:
			FxLibrary.burst(world_root, "steam_puff", global_position + Vector3.UP * 0.8, 8)


func _reset_parts() -> void:
	if not _parts_off_rest:
		return
	_parts_off_rest = false
	_cart.transform = _cart_rest
	_cart.set_blend_shape_value(0, 0.0)
	_cart.set_blend_shape_value(1, 0.0)
	_cart.set_blend_shape_value(2, 0.0)
	_cart.set_blend_shape_value(3, 0.0)
	_cart.set_blend_shape_value(4, 0.0)
	_barrel.transform = _barrel_rest
	_barrel.spread(0.0, _barrel_rest.affine_inverse() * POUCH)


func _pose(progress := -1.0) -> void:
	if _cart == null or _barrel == null:
		return
	if not windup_pose_enabled or _dead or not _in_play() or not is_instance_valid(target) or not is_on_floor() or _line_lean_goal < 0.0:
		_reset_parts()
		return
	if (_ball() - global_position).length_squared() > SHOT_RANGE * SHOT_RANGE:
		_reset_parts()
		return
	var lift := smoothstep(0.0, 1.0, charge if progress < 0.0 else progress)
	var kick := 0.0
	var rock := 0.0
	var spread := OwlSling.DRAW * lift
	var squat := smoothstep(0.0, 0.85, lift)
	var retreat := 0.0
	var opened := 0.0
	var sight := smoothstep(0.025, 0.42, lift) - smoothstep(0.64, 0.96, lift)
	var blink := 0.0
	var tuck := 0.0
	var expression := EnemyMotion.motion_scale if lod_tier == LodTier.NEAR else 0.0
	var track := 0.0
	if progress < 0.0 and charge == 0.0 and shots > 0 and _clock < POSE_RECOVERY:
		sight = -0.28 * (smoothstep(0.02, 0.125, _clock) - smoothstep(0.13, 0.275, _clock))
		blink = smoothstep(0.0, 0.055, _clock) - smoothstep(0.15, 0.245, _clock)
		spread = _barrel.rebound(_clock)
		lift = 1.0 - smoothstep(0.0, 0.21, _clock)
		kick = (smoothstep(0.0, 0.065, _clock) - smoothstep(0.065, 0.23, _clock)) * 0.36
		var plunge := smoothstep(0.0, 0.095, _clock) - smoothstep(0.095, 0.22, _clock)
		var spring := smoothstep(0.145, 0.22, _clock) - smoothstep(0.22, 0.29, _clock)
		rock = deg_to_rad(-(6.0 + 20.0 * expression) * plunge + 7.0 * spring)
		retreat = 0.62 * (smoothstep(0.0, 0.09, _clock) - smoothstep(0.11, 0.29, _clock))
		squat = 1.0 - smoothstep(0.0, 0.105, _clock)
		tuck = -0.66 * plunge + (smoothstep(0.075, 0.175, _clock) - smoothstep(0.175, 0.33, _clock))
		tuck -= 0.26 * (smoothstep(0.245, 0.33, _clock) - smoothstep(0.33, 0.41, _clock))
	elif lift == 0.0 and shots == 0 and _clock > 0.0 and _clock < SEARCH_END and expression > 0.0:
		sight = 0.92 * (smoothstep(0.12, 0.46, _clock) - smoothstep(0.8, 1.17, _clock))
		sight -= 0.38 * (smoothstep(0.94, 1.23, _clock) - smoothstep(1.48, SEARCH_END, _clock))
		blink = smoothstep(0.74, 0.82, _clock) - smoothstep(0.86, 0.96, _clock)
	elif lift == 0.0 and _watch_flight == 0.0:
		_reset_parts()
		return
	if _watch_flight > 0.0:
		opened = 1.0 - smoothstep(_watch_flight, _watch_flight + RELOAD, _clock)
	if _watch_flight > 0.0 and _clock > 0.25 and expression > 0.0:
		var age := minf(_clock, _watch_flight)
		var orb := _watch_launch.lerp(_watch_landing, age / _watch_flight)
		orb.y += 0.5 * Projectile.GRAVITY * age * (_watch_flight - age)
		var gaze := orb - global_position - OwlSling.NECK
		var pitch := atan2(gaze.y, Vector2(gaze.x, gaze.z).length())
		var follow := smoothstep(0.25, 0.55, _clock) - smoothstep(_watch_flight, _watch_flight + RELOAD, _clock)
		track = clampf(pitch / OwlSling.TRACK_PITCH, -0.5, 1.0) * follow
	_parts_off_rest = true
	var axle := Vector3(0.0, -1.5, -0.68)
	var cart_turn := Basis(Vector3.RIGHT, -CART_SETTLE * lift + rock)
	_cart.transform = Transform3D(cart_turn, axle - cart_turn * axle) * _cart_rest
	_cart.position.z -= retreat
	_cart.set_blend_shape_value(4, squat)
	_cart.set_blend_shape_value(0, sight * expression)
	_cart.set_blend_shape_value(1, blink * expression)
	_cart.set_blend_shape_value(2, tuck * expression)
	_cart.set_blend_shape_value(3, track * expression)
	_barrel.transform = _barrel_rest * Transform3D(Basis(Vector3.RIGHT, -TUBE_RAISE * lift), Vector3.ZERO)
	_barrel.position -= (_barrel.basis * Vector3(0.0, cos(0.35), sin(0.35))) * kick
	var pouch := POUCH.lerp(_cart.transform * POUCH, smoothstep(0.0, 0.07, _clock) * opened)
	_barrel.spread(spread, (_cart.transform * _barrel.transform).affine_inverse() * pouch, 1.0 + 0.9 * lift, opened, squat)


func _die() -> void:
	_clear_prime_cue()
	_cancel_cluster()
	_pose(0.0)
	super._die()


func _exit_tree() -> void:
	_clear_prime_cue()
	_cancel_cluster()
	_pose(0.0)
	super._exit_tree()
