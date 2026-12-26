extends "res://src/combat/creature_counter.gd"

# It throws a magnet disc on the floor. The disc draws loose scrap and the small machines near it into a pile
# (magnet_pile.gd), never the ball. Then the field turns round, with a warning of its own, and throws the pile
# outwards: a ball that stands there is hurt and shoved. A ball that rolls into the pile first takes it along
# and leaves the magnet without its disc.

const FxLibrary := preload("res://src/presentation/fx_library.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const Pile := preload("res://src/combat/magnet_pile.gd")

const PIT_RADIUS := 4.5
const PIT_REACH := 1.4
const LEAD := 0.7
# The pile stands about when a rolling ball gets there.
const LEAD_ROLLING := 1.9
const LEAD_MOST := 24.0
const HP := 50.0

const BASE_LIVE_SECONDS := 3.0
const GATHER_S := 1.9
const PILE_RADIUS := 2.2
const PILE_HIGH := 3.0
const PILE_AHEAD_S := 0.08
const BARE_S := 2.2
const BARE_SAG := 0.26
const REPULSE_WARN := 0.9
const REPULSE_RADIUS := 6.0
const REPULSE_REACH := 2.4
const REPULSE_DAMAGE := 12.0
const REPULSE_SHOVE := 14.0
const PUNT_SPEED := 36.0
const PUNT_SEARCH_RANGE := 40.0
const PUNT_HIT_RADIUS := 2.4
const PUNT_BLAST_RADIUS := 7.0
const PUNT_DAMAGE := 55.0
const PUNT_KNOCK := 22.0
const PUNT_LIFE := 1.6

signal disc_punted(at: Vector3, hits: int)

var windup_pose_enabled := true
var polarity_flips := 0
var repulse_blasts := 0
var disc_punts := 0
var last_punt_hits := 0
var piles_taken := 0
var _stack: Node3D
var _body: MeshInstance3D
var _top_disc: MeshInstance3D
var _top_rest := Vector3.ZERO
var _disc_material: StandardMaterial3D
var _top_link: MeshInstance3D
var _polarity_flip := false
var _flip_t := 0.0
var _flip_warn := REPULSE_WARN
var _flip_center := Vector3.ZERO
var _deployed_disc: MeshInstance3D
var _deployed_base := Transform3D.IDENTITY
var _thrown_from := Transform3D.IDENTITY
var _disc_wide := DISC_RADIUS
var _disc_top := 0.0
var _sunk := 0.0
var _rim: MeshInstance3D
var _slam_bus: Node
var _pile: Pile
var _taken := false
var _bare := false


func setup(target_ref, terrain_ref, root_ref, live_ref: Callable, threat: float, spec_ref := {}) -> void:
	super(target_ref, terrain_ref, root_ref, live_ref, threat, spec_ref)
	_slam_bus = world_root.get_node_or_null("GameEvents") if world_root != null else null
	if _slam_bus != null and not _slam_bus.slammed.is_connected(_on_player_slammed):
		_slam_bus.slammed.connect(_on_player_slammed)


func reset_for_pool() -> void:
	if is_instance_valid(_slam_bus) and _slam_bus.slammed.is_connected(_on_player_slammed):
		_slam_bus.slammed.disconnect(_on_player_slammed)
	_slam_bus = null
	super.reset_for_pool()


func _configure(threat: float) -> void:
	_set_health(HP * threat)
	scrap_value = 4
	weight = 1.2
	warn_seconds = 1.1
	live_seconds = BASE_LIVE_SECONDS
	rest_seconds = 3.5
	attack_range = 26.0


const BODY_LEAN := 0.22
const HOIST := 1.4
const SPIN := TAU * 1.25
const CORE_EMISSION := 0.6
const LINK_FOOT := 0.5
const LINK_RADIUS := 0.16
const CASING_HALF_HEIGHT := 0.10
const DEPLOYED_PROFILE := 1.5
const DISC_RADIUS := 1.05
# The disc is in the air for the last part of the warning: it flies up over the mark, hangs there for a moment and drops,
# so that it lands as the warning ends.
const FLIGHT_S := 0.5
const HANG_HIGH := 3.4
const OVER_AT := 0.5
# The hanger stays up until the disc is out from under it.
const CLEAR_AT := 0.2
const DROP_AT := 0.75
# The disc has no solid. So deep it may reach into the ball (a slow ball rolls 0.1 m more before the next step at 60 Hz), so far from a ball that stands it lands, and so fast it
# comes up again when the ball is gone.
const DISC_IN_BALL := 0.2
const BESIDE := 1.1
const DISC_RISES := 3.0
# Where a rolling ball takes the pile along: a cream rim on the floor, with points that show the way in.
const RIM_WIDE := 0.2
const RIM_HIGH := 0.07
const RIM_POINTS := 6

static func _dress_painted(mat: StandardMaterial3D) -> StandardMaterial3D:
	mat.albedo_texture = Palette.painted_texture()
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE / 1.4
	return mat


func _build_tool() -> void:
	if EnemyClips.has_machine(kind):
		_crew.free()
		_crew = null
		machine = EnemyClips.stand_machine(kind, _visual_parent(), -half_height, PI)
		return
	_crew.free()
	_crew = null
	_dress_painted(_material)
	var parts := _parts()
	var meshes: Dictionary = parts["meshes"]
	var paints: Dictionary = parts["paint_indices"]
	var positions: Dictionary = parts["positions"]
	var dress := Node3D.new()
	dress.name = "MagTrapperBody"
	_visual_parent().add_child(dress)
	_body = MeshInstance3D.new()
	_body.name = "Cart"
	_body.mesh = meshes["MagTrapperBody"]
	_body.set_surface_override_material(parts["flash"], _material)
	dress.add_child(_body)
	_stack = Node3D.new()
	_stack.name = "MagStack"
	_stack.position = positions["MagStack"]
	dress.add_child(_stack)
	var discs := MeshInstance3D.new()
	discs.name = "MagDiscs"
	discs.mesh = meshes["MagDiscs"]
	_disc_material = EnemyModelKit.painted_material()
	discs.set_surface_override_material(int(paints.get("MagDiscs", 0)), _disc_material)
	_stack.add_child(discs)
	_top_disc = MeshInstance3D.new()
	_top_disc.name = "MagTopDisc"
	_top_disc.mesh = meshes["MagTopDisc"]
	_top_rest = positions["MagTopDisc"]
	_top_disc.position = _top_rest
	_top_disc.set_surface_override_material(int(paints.get("MagTopDisc", 0)), _disc_material)
	_stack.add_child(_top_disc)
	var mast := preload("res://src/core/craft_prop_meshes.gd").beam_cylinder_shell(LINK_RADIUS, 1.0, 10)
	_top_link = MeshInstance3D.new()
	_top_link.name = "MagTopLink"
	_top_link.mesh = mast
	_top_link.material_override = _dress_painted(Palette.solid(Palette.CHARCOAL))
	_stack.add_child(_top_link)


static func _parts() -> Dictionary:
	return EnemyModelKit.slot_meshes(ModelVariantPaths.path("res://assets/models/world_one/enemy_mag_trapper.glb"), "mag_trapper", {
		"accent": _dress_painted(Palette.solid(Palette.HAZARD, CORE_EMISSION)),
		"track_paint": ["MagDiscs", "MagTopDisc"],
		"positions": ["MagTopDisc", "MagStack"],
	})


func _update_flash(delta: float) -> void:
	super(delta)
	if _disc_material == null:
		return
	if strike_flashing():
		_show_strike(_disc_material, Color.WHITE)
		return
	var light := _hit_light()
	_disc_material.albedo_color = Color.WHITE.lerp(Color(1.0, 1.0, 0.85), FlashGuard.whiten(light))
	_disc_material.emission_enabled = _flash > 0.0
	_disc_material.emission = EventKinds.role_color("neutral")
	_disc_material.emission_energy_multiplier = FlashGuard.spike(0.0, light * 2.0 * _hit_profile.y)


func _commit(_to_ball: Vector3) -> Node3D:
	var motion: Vector3 = target.planar_velocity()
	var aim: Vector3 = _ball() + (motion * LEAD_ROLLING).limit_length(LEAD_MOST) if _player().speed_tier() >= SpeedTier.CRUISE else _ball() + motion * LEAD
	_facing(aim - global_position)
	var pit := Telegraph.ring(world_root, terrain, Threat.Type.INSTANT, aim, grown(PIT_RADIUS), PIT_REACH, Palette.HAZARD, true)
	pit.lands_dry = true
	return _seat_strike(pit)


# The arm lets go when the disc leaves, so it is told only once the length of the warning is settled.
func _makes_room(mark: Node3D) -> bool:
	var room := super(mark)
	if room and machine != null:
		machine.throw_at(1.0 - FLIGHT_S / warn_seconds, CLEAR_AT * FLIGHT_S / warn_seconds)
	return room


func _go_live() -> void:
	if not is_instance_valid(_deployed_disc):
		_throw_disc()
	_sunk = 0.0
	_lay_disc(0.0)
	_show_rim()


# Under a ball that rolls over it the disc goes down into the floor: the machine gives way, never the ball.
func _lay_disc(delta: float) -> void:
	if not is_instance_valid(_deployed_disc):
		return
	var ball := _ball()
	var deep := 0.0
	var beside := maxf(0.0, _off_disc(ball) - _disc_wide)
	var keep := Tuning.RADIUS - DISC_IN_BALL
	if beside < keep:
		deep = clampf(_deployed_base.origin.y + _disc_top - (ball.y - sqrt(keep * keep - beside * beside)), 0.0, _disc_top * 2.0)
	_sunk = deep if deep > _sunk else move_toward(_sunk, deep, DISC_RISES * delta)
	_deployed_disc.global_transform = _deployed_base.translated(Vector3.DOWN * _sunk)


func _off_disc(point: Vector3) -> float:
	return Vector2(point.x - _deployed_base.origin.x, point.z - _deployed_base.origin.z).length()


# A ball that got under the falling disc after all: the disc slips off its side.
func _slip_off(high: float) -> void:
	var ball := _ball()
	var over := maxf(0.0, _deployed_base.origin.y + high - _disc_top - ball.y)
	var keep := Tuning.RADIUS - DISC_IN_BALL
	if over >= keep:
		return
	var short := _disc_wide + sqrt(keep * keep - over * over) - _off_disc(ball)
	if short > 0.0:
		var away := _deployed_base.origin - ball
		away.y = 0.0
		if away.length() < 0.05:
			away = _flat_way(global_position - ball)
		_deployed_base.origin += away.normalized() * short


static func _flat_way(way: Vector3) -> Vector3:
	way.y = 0.0
	return way.normalized() if way.length() > 0.05 else Vector3.FORWARD


# The middle of the mark, or beside a ball that will stand there or roll slowly, to the crane's side if there is room.
func _seat_spot(middle: Vector3) -> Vector3:
	var player = _player()
	if player != null and player.speed_tier() >= SpeedTier.CRUISE:
		return middle
	var ball: Vector3 = _ball() + target.planar_velocity() * FLIGHT_S - middle
	ball.y = 0.0
	var room := _disc_wide + BESIDE
	if ball.length() >= room:
		return middle
	var way := _flat_way(global_position - middle)
	var near := ball + way * room
	var far := ball - way * room
	return middle + (near if near.length() <= maxf(far.length(), grown(PIT_RADIUS) - _disc_wide) else far)


func _show_rim() -> void:
	var pit := telegraph()
	if pit == null:
		return
	_rim = MeshInstance3D.new()
	_rim.name = "RollInRim"
	_rim.mesh = EnemyModelKit.cached_mesh("mag_roll_in_rim", _build_rim)
	_rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pit.add_child(_rim)
	_rim.global_transform = Transform3D(_floor_turn(pit.center, PILE_RADIUS), pit.center + Vector3.UP * RIM_HIGH * 0.5)


static func _build_rim() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(CraftGeo.bevel_ring(PILE_RADIUS, RIM_HIGH, RIM_WIDE, 36), 0, Transform3D.IDENTITY)
	var point := PrismMesh.new()
	point.size = Vector3(0.75, 0.7, RIM_HIGH)
	# The ring has no index list, so the points must not have one either.
	var loose := SurfaceTool.new()
	loose.create_from(point, 0)
	loose.deindex()
	var flat_point := loose.commit()
	for i in RIM_POINTS:
		# A prism points up: laid on the floor it points to the middle.
		var at := Transform3D(Basis(Vector3.UP, TAU * i / RIM_POINTS), Vector3.ZERO) \
			* Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.BACK * (PILE_RADIUS + 0.65))
		st.append_from(flat_point, 0, at)
	st.set_material(_dress_painted(Palette.solid(Palette.LEDGER_CREAM)))
	return st.commit()


func _floor_turn(at: Vector3, reach: float) -> Basis:
	var x := Vector3.RIGHT * reach
	var z := Vector3.BACK * reach
	var rise_x := Telegraph.ground_under(terrain, at + x) - Telegraph.ground_under(terrain, at - x)
	var rise_z := Telegraph.ground_under(terrain, at + z) - Telegraph.ground_under(terrain, at - z)
	return Basis(Quaternion(Vector3.UP, Vector3(-rise_x, 2.0 * reach, -rise_z).normalized()))


# Only a picture on its way to where it will lie. It touches nothing.
func _fly_disc() -> void:
	var u := 1.0 - (warn_seconds - _t) / FLIGHT_S
	if u < 0.0:
		return
	if not is_instance_valid(_deployed_disc):
		_throw_disc()
	if not is_instance_valid(_deployed_disc):
		return
	var down := clampf((u - DROP_AT) / (1.0 - DROP_AT), 0.0, 1.0)
	if down > 0.0:
		_slip_off(HANG_HIGH * (1.0 - down * down))
	var over := _deployed_base.translated(Vector3.UP * HANG_HIGH)
	var on := _thrown_from.interpolate_with(over, smoothstep(0.0, OVER_AT, u))
	on.basis = on.basis * Basis(Vector3.UP, TAU * u * _creature_motion())
	on.origin.y -= HANG_HIGH * down * down
	_deployed_disc.global_transform = on


func _throw_disc() -> void:
	_deployed_disc = null
	var pit := telegraph()
	if pit == null or not windup_pose_enabled:
		return
	_thrown_from = machine.load_spot() if machine != null else _top_disc.global_transform
	var disc: MeshInstance3D
	if machine != null:
		disc = machine.shot()
		if disc == null:
			return
		disc.name = "DeployedDisc"
		machine.show_load(0.0)
	else:
		disc = MeshInstance3D.new()
		disc.name = "DeployedDisc"
		disc.mesh = _top_disc.mesh
	pit.add_child(disc)
	var box := disc.mesh.get_aabb()
	_disc_wide = box.size.x * 0.5 * mark_size
	var at := _seat_spot(pit.center)
	at.y = Telegraph.ground_under(terrain, at)
	var turn := _floor_turn(at, DISC_RADIUS)
	var basis := turn.scaled_local(Vector3(1.0, DEPLOYED_PROFILE, 1.0) * mark_size)
	_disc_top = box.size.y * 0.5 * basis.y.length()
	var lift := basis.y * CASING_HALF_HEIGHT
	if machine != null:
		# The machine's disc is thicker than the old one: raised by its own underside, and straight up, so it
		# lies on the slope and stays on the pit's centre.
		lift = Vector3.UP * (-disc.mesh.get_aabb().position.y * basis.y.length() / turn.y.y)
	_deployed_disc = disc
	_deployed_base = Transform3D(basis, at + lift)


func _start_pile(centre: Vector3) -> void:
	_pile = Pile.new()
	world_root.add_child(_pile)
	_pile.start(self, centre, terrain, _loose_scrap(), _creature_motion())


func _loose_scrap():
	var ctx = fleet.ctx if fleet != null else null
	return ctx.build.scrap if ctx != null and ctx.get("build") != null else null


# A rolling ball at the pile, or as good as there.
func _rolled_in(player, centre: Vector3) -> bool:
	if player.speed_tier() < SpeedTier.CRUISE:
		return false
	var way := centre - _real_ball()
	if absf(way.y) > PILE_HIGH:
		return false
	way.y = 0.0
	var motion: Vector3 = player.planar_velocity()
	return way.length() <= PILE_RADIUS or (way.length() <= PILE_RADIUS + motion.length() * PILE_AHEAD_S and motion.dot(way) > 0.0)


func _lose_pile(player) -> void:
	piles_taken += 1
	_taken = true
	broken_by = "speed"
	_pile.take_along(player.planar_velocity(), player.heft(), fleet.combat)
	fleet.discover("heavy_roll", _real_ball())
	FxLibrary.burst(world_root, "brass_spark", _real_ball(), 14)


# False when the ball stands where it could not get out in time: the magnet then lets go without a second blow.
func _start_polarity_flip(pit: Node3D) -> bool:
	var center: Vector3 = pit.center
	var saved_disc: MeshInstance3D = _deployed_disc if is_instance_valid(_deployed_disc) else null
	if saved_disc != null and saved_disc.get_parent() == pit:
		pit.remove_child(saved_disc)
	_clear_telegraph()
	_telegraph = Telegraph.ring(world_root, terrain, Threat.Type.INSTANT, center, grown(REPULSE_RADIUS), REPULSE_REACH, Palette.HAZARD)
	_flip_warn = REPULSE_WARN + _room_for(_telegraph, REPULSE_WARN)
	if _flip_warn == INF:
		_flip_warn = REPULSE_WARN
		if saved_disc != null:
			saved_disc.queue_free()
		return false
	_telegraph.warn_seconds = _flip_warn
	_voice(_telegraph)
	if saved_disc != null:
		_telegraph.add_child(saved_disc)
		saved_disc.global_transform = _deployed_base.translated(Vector3.DOWN * _sunk)
	_show_rim()
	_polarity_flip = true
	_flip_t = 0.0
	_flip_center = center
	polarity_flips += 1
	live_seconds = maxf(live_seconds, _t + _flip_warn + 0.15)
	if world_root != null and is_inside_tree():
		FxLibrary.burst(world_root, "brass_spark", center + Vector3.UP * 0.4, 12)
	return true


class PuntedDisc extends Node3D:
	var owner_ref: WeakRef
	var target_enemy: Node3D
	var heading := Vector3.FORWARD
	var terrain_ref
	var combat_ref
	var root_ref: Node3D
	var speed := 36.0
	var blast_radius := 7.0
	var hit_radius := 2.4
	var damage := 55.0
	var knock_force := 22.0
	var life := 1.6
	var _age := 0.0
	var _visual: MeshInstance3D

	func setup_visual(disc_mesh: Mesh) -> void:
		if disc_mesh == null:
			return
		_visual = MeshInstance3D.new()
		_visual.name = "PuntedDiscMesh"
		_visual.mesh = disc_mesh
		# The player's own now.
		var disc_mat := Palette.solid(Palette.ARC, 1.4)
		disc_mat.albedo_texture = Palette.painted_texture()
		disc_mat.uv1_triplanar = true
		disc_mat.uv1_scale = Vector3.ONE / 1.4
		_visual.material_override = disc_mat
		_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_visual)

	func _physics_process(delta: float) -> void:
		_age += delta
		var goal_valid: bool = is_instance_valid(target_enemy) and (not target_enemy.has_method("is_dead") or not bool(target_enemy.is_dead()))
		if goal_valid:
			var to_goal := target_enemy.global_position - global_position
			to_goal.y = 0.0
			if to_goal.length() > 0.1:
				heading = to_goal.normalized()
		global_position += heading * speed * delta
		if terrain_ref != null and terrain_ref.has_method("height"):
			global_position.y = float(terrain_ref.height(global_position.x, global_position.z)) + 0.35
		if _visual != null:
			_visual.rotate_y(TAU * 4.0 * delta)
		if goal_valid:
			var flat := Vector2(target_enemy.global_position.x - global_position.x, target_enemy.global_position.z - global_position.z).length()
			if flat <= hit_radius:
				_detonate()
				return
		if _age >= life:
			_detonate()

	func _detonate() -> void:
		var hits := 0
		if is_inside_tree():
			for enemy in get_tree().get_nodes_in_group("enemy"):
				if not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
					continue
				var flat := Vector2(enemy.global_position.x - global_position.x, enemy.global_position.z - global_position.z).length()
				if flat > blast_radius:
					continue
				hits += 1
				var out: Vector3 = enemy.global_position - global_position
				out.y = 0.0
				var dir := out.normalized() if out.length() > 0.1 else heading
				if combat_ref != null and is_instance_valid(combat_ref) and combat_ref.has_method("strike"):
					combat_ref.strike(enemy, "ram", damage, "", "disc_punt")
				elif enemy.has_method("take_damage"):
					enemy.take_damage(damage)
				if enemy.has_method("knock"):
					enemy.knock(dir + Vector3.UP * 0.25, knock_force)
		if root_ref != null and is_instance_valid(root_ref):
			FxLibrary.burst(root_ref, "brass_spark", global_position + Vector3.UP * 0.3, 18)
			FxLibrary.burst(root_ref, "slam_dust", global_position, 14)
		var trapper = owner_ref.get_ref() if owner_ref != null else null
		if trapper != null and is_instance_valid(trapper):
			trapper.last_punt_hits = hits
			trapper.disc_punted.emit(global_position, hits)
		queue_free()


func _nearest_pack_target(from: Vector3) -> Node3D:
	if not is_inside_tree():
		return null
	var best: Node3D = null
	var best_d := PUNT_SEARCH_RANGE
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy == self or not is_instance_valid(enemy) or (enemy.has_method("is_dead") and enemy.is_dead()):
			continue
		var d := Vector2(enemy.global_position.x - from.x, enemy.global_position.z - from.z).length()
		if d < best_d:
			best_d = d
			best = enemy as Node3D
	if best == null and not _dead:
		var self_d := Vector2(global_position.x - from.x, global_position.z - from.z).length()
		if self_d <= PUNT_SEARCH_RANGE:
			best = self
	return best


func _punt_disc() -> void:
	if not _polarity_flip:
		return
	_polarity_flip = false
	disc_punts += 1
	broken_by = "smash"
	if world_root != null and is_inside_tree():
		var puck := PuntedDisc.new()
		puck.name = "PuntedMagDisc"
		puck.owner_ref = weakref(self)
		puck.terrain_ref = terrain
		puck.combat_ref = fleet.combat if fleet != null and is_instance_valid(fleet) else null
		puck.root_ref = world_root
		puck.speed = PUNT_SPEED
		puck.blast_radius = PUNT_BLAST_RADIUS
		puck.hit_radius = PUNT_HIT_RADIUS
		puck.damage = PUNT_DAMAGE
		puck.knock_force = PUNT_KNOCK
		puck.life = PUNT_LIFE
		var pack_target := _nearest_pack_target(_flip_center)
		puck.target_enemy = pack_target
		if pack_target != null:
			var to_pack := pack_target.global_position - _flip_center
			to_pack.y = 0.0
			puck.heading = to_pack.normalized() if to_pack.length() > 0.1 else Vector3.FORWARD
		else:
			var player = _player()
			var pvel: Vector3 = player.planar_velocity() if player != null else Vector3.FORWARD
			puck.heading = pvel.normalized() if pvel.length() > 0.5 else Vector3.FORWARD
		world_root.add_child(puck)
		puck.global_position = _flip_center + Vector3.UP * 0.35
		var puck_mesh: Mesh = null
		if is_instance_valid(_deployed_disc):
			puck_mesh = _deployed_disc.mesh
		elif _top_disc != null:
			puck_mesh = _top_disc.mesh
		elif machine != null:
			var shot_node: MeshInstance3D = machine.shot()
			if shot_node != null:
				puck_mesh = shot_node.mesh
				shot_node.free()
		puck.setup_visual(puck_mesh)
		FxLibrary.burst(world_root, "brass_spark", _flip_center + Vector3.UP * 0.4, 14)


func _on_player_slammed(at: Vector3, _strength: float, _flatness: float) -> void:
	if not _polarity_flip or _dead or phase != Phase.LIVE:
		return
	var flat := Vector2(at.x - _flip_center.x, at.z - _flip_center.z).length()
	if flat <= grown(REPULSE_RADIUS) + 1.5:
		_punt_disc()


func _live(delta: float) -> bool:
	var pit := telegraph()
	if pit == null:
		return false
	var player = _player()
	var ball := _real_ball()
	if _pile == null:
		_start_pile(pit.center)
	if player != null and _rolled_in(player, pit.center):
		_lose_pile(player)
		return false
	_pile.draw_in(delta, ball)
	if _polarity_flip:
		if player != null and player.kit.slamming and player.state.on_floor():
			var flat := Vector2(ball.x - _flip_center.x, ball.z - _flip_center.z).length()
			if flat <= grown(REPULSE_RADIUS) + 1.5:
				_punt_disc()
				return false
		_flip_t += delta
		var u := clampf(_flip_t / _flip_warn, 0.0, 1.0)
		pit.set_progress(u)
		_lay_disc(delta)
		if is_instance_valid(_deployed_disc):
			# It turns over as far as the ball leaves it room.
			var free := smoothstep(_disc_wide + Tuning.RADIUS - DISC_IN_BALL, _disc_wide + BESIDE - 0.05, _off_disc(ball)) if ball.y < _deployed_base.origin.y + _disc_wide + Tuning.RADIUS + 0.75 else 1.0
			var flip_basis := _deployed_base.basis.rotated(Vector3.RIGHT, PI * u * free).rotated(Vector3.UP, TAU * 2.0 * u)
			_deployed_disc.global_transform = Transform3D(flip_basis, _deployed_base.origin + Vector3.UP * (0.75 * sin(u * PI) * free - _sunk))
		if _flip_t >= _flip_warn:
			repulse_blasts += 1
			var rolls: bool = player != null and player.speed_tier() >= SpeedTier.CRUISE
			_pile.throw_out(pit.center if rolls else ball)
			if pit.contains(ball) and not rolls:
				var out: Vector3 = ball - pit.center
				out.y = 0.0
				var dir := out.normalized() if out.length() > 0.1 else Vector3.FORWARD
				hit_player.emit(REPULSE_DAMAGE, dir * REPULSE_SHOVE + Vector3.UP * 4.0)
			if world_root != null and is_inside_tree():
				FxLibrary.burst(world_root, "brass_spark", pit.center + Vector3.UP * 0.4, 16)
				FxLibrary.burst(world_root, "slam_dust", pit.center, 12)
			return false
		return true
	_lay_disc(delta)
	if _t >= GATHER_S and AttackBudget.ask_follow_up(self, REPULSE_WARN):
		return _start_polarity_flip(pit)
	return true


func _on_end() -> void:
	_polarity_flip = false
	_flip_t = 0.0
	if phase == Phase.WARN and is_instance_valid(_deployed_disc) and _deployed_disc.is_inside_tree():
		FxLibrary.burst(world_root, "brass_spark", _deployed_disc.global_position, 8)
	_deployed_disc = null
	if machine != null:
		machine.show_load(0.0 if _taken else 1.0)
	live_seconds = BASE_LIVE_SECONDS
	if is_instance_valid(_pile):
		_pile.drop()
	_pile = null
	_bare = _taken
	if _taken:
		recover_left = BARE_S
	_taken = false


# The magnet is solid only while it is down.
func solid_part_out(part: String) -> bool:
	var striking := solid_pose() == "strike"
	var spent := solid_pose() == "spent"
	match part:
		"tail":
			return spent
		"magnet_down":
			return not striking
	return not spent


func _exit_tree() -> void:
	if is_instance_valid(_slam_bus) and _slam_bus.slammed.is_connected(_on_player_slammed):
		_slam_bus.slammed.disconnect(_on_player_slammed)
	if is_instance_valid(_pile):
		_pile.queue_free()
	super._exit_tree()


func _pose() -> void:
	if phase == Phase.WARN and not is_dead():
		_fly_disc()
	if machine != null and _bare and not recovering():
		_bare = false
		machine.show_load(1.0)
	if _top_disc == null:
		return
	var t := 0.0
	if windup_pose_enabled and not is_dead() and not is_queued_for_deletion():
		if phase == Phase.WARN:
			t = clampf(_warn_progress(), 0.0, 1.0)
		elif phase == Phase.LIVE and _t == 0.0:
			t = 1.0
	_bare = _bare and recovering()
	var raised := t * t * (3.0 - 2.0 * t)
	# Without its disc the cart hangs forward until it has a new one.
	var sag := smoothstep(0.0, 0.3, minf(recover_left, BARE_S - recover_left)) if _bare else 0.0
	_body.rotation.x = -BODY_LEAN * raised + BARE_SAG * sag
	_top_disc.position = _top_rest + Vector3.UP * HOIST * raised
	_top_disc.rotation.y = SPIN * t * t
	var head := _top_disc.position.y
	_top_link.scale = Vector3(1.0, maxf(head - LINK_FOOT, 0.0001), 1.0)
	_top_link.position = Vector3(_top_disc.position.x, (head + LINK_FOOT) * 0.5, _top_disc.position.z)
	_top_disc.visible = not windup_pose_enabled or (phase != Phase.LIVE and not _bare and not is_instance_valid(_deployed_disc)) or is_dead() or is_queued_for_deletion()
	_top_link.visible = _top_disc.visible
