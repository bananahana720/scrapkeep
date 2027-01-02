extends "res://src/combat/enemy.gd"

const Roster := preload("res://src/combat/roster.gd")
const Swarm := preload("res://src/combat/swarm.gd")
const OnTheHook := preload("res://src/combat/on_the_hook.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# One swarm-remnant drone (DESIGN-V2 section 10): a small flat cast triangle, the only
# identical things in the game on purpose (VISUAL-LANGUAGE section 11). Alone it is
# weak: low health, light enough to crush, harmless to touch. Its formation (swarm.gd)
# decides where it flies and when it dives; a hard knock on any drone of a forming or
# locked rack scatters the whole rack (a diving drone meeting the ball does not). While the rack is scattered it follows the ball with its blue seam dark
# (C11), and a follower that reaches another enemy launches into it as a pin carrier.

const HP := 12.0
# At rest the drone sits on the ground (its box's half height), so its shadow touches it.
const HOVER := 0.3
const HOVER_HIGH := 3.4
const CLIMB := 6.0
# Ground that rises in one step under a drone near the ball, like the edge of a tipped skip, lifts it no faster than this.
const CLIMB_MOST := 40.0
const SLOT_GAIN := 5.0
const MAX_SPEED := 26.0
const FOLLOW_GAP := 4.5
const FOLLOW_CLOSE := 2.5
# It keeps this far from a slow ball, and it brakes to so many m/s for each metre still to go, or backs away as fast.
const TOUCH_GAP := 0.1
const TOUCH_BRAKE := 12.0
const DIVE_REACH := 1.6
const DIVE_DAMAGE := 8.0
const DIVE_SHOVE := 3.0
const SCATTER_FORCE := 5.0
const PIN_REACH := 2.2
const PIN_LAUNCH := 4.0
const SIZE := 0.75
# Scattered drones keep SPREAD metres apart, so a broken rack reads as broken, not stacked.
const SPREAD := 1.5
const SPREAD_GAIN := 16.0
# The slab stands SLAB_HEIGHT tall on the floor of its box; the faces toward its heading
# carry the threat stripe. Scattered, each tilts by its own angle and the inlay dims.
const SLAB_HEIGHT := 0.42
const LEADING := 0.3
const SCATTER_TILT := [16.0, 23.0, 30.0]
# Before the dive the rack stands up on its noses, the last row first and the lead last, so the carved faces rise toward
# the ball one row after another. Then every tail drops at once and that throws them forward.
const STAND := 62.0
const STAND_SECONDS := 0.34
const STAND_OVER := 7.0
const ROW_LATE := 0.2
const DROP_SECONDS := 0.14
const DIVE_NOSE := 13.0
const CLIMB_NOSE := -34.0
const TURN_MOST := 900.0
# A broken rack falls out of line this quickly.
const LOOSE_SECONDS := 0.12
# How far the nose and the tail reach from the middle of the slab, and how low its floor lies.
const NOSE := 0.74
const TAIL := 0.37
const SEAM_LIT := 2.2
const SEAM_DIM := 0.3

var swarm
var fleet
var index := 0
var _seam: MeshInstance3D
var _body: MeshInstance3D
var _slab: Node3D
var _seam_material: StandardMaterial3D
var _seamless := false
var _flight := Vector3.ZERO
var _wing_state := -1
var _nose := 0.0
var _loose := 0.0
static var _shared: Array = []
static var _asset_warned := false
static var _hazard_stripe: StandardMaterial3D


func setup(target_ref, terrain_ref, root_ref, live_ref: Callable, threat: float, spec_ref := {}) -> void:
	_setup_common(target_ref, terrain_ref, root_ref, live_ref, spec_ref)
	kind = "swarm_remnant"
	faction = Roster.SWARM
	fleet = spec.get("fleet")
	swarm = spec.get("swarm")
	is_swarm = swarm != null
	_set_health(HP * threat)
	scrap_value = 1
	weight = 0.4
	radius = SIZE
	half_height = 0.3
	_seamless = false
	_flight = Vector3.ZERO
	_wing_state = -1
	_nose = 0.0
	_loose = 0.0
	rotation = Vector3.ZERO
	if _slab != null and is_instance_valid(_slab):
		_slab.transform = Transform3D.IDENTITY
		if _seam_material != null:
			_seam_material.emission_energy_multiplier = FlashGuard.emit(SEAM_LIT)
			_seam_material.albedo_color = Roster.ANCIENT_LIGHT
	else:
		_build_body()
		_material.emission_enabled = true
		EnemyModelKit.fade_at_lens(_material)
		EnemyModelKit.fade_at_lens(_seam_material)
	_apply_rest_look()
	if swarm != null:
		index = swarm.add(self)


func _apply_rest_look() -> void:
	# Keep the dithered flash shader resident between strikes, even on the last drone.
	if _material != null:
		_material.albedo_color = _base_color
		_material.emission_energy_multiplier = 0.0


func reset_for_pool() -> void:
	super.reset_for_pool()
	swarm = null
	is_swarm = false
	fleet = null
	index = 0
	_seamless = false
	_flight = Vector3.ZERO
	_wing_state = -1
	_nose = 0.0
	_loose = 0.0
	rotation = Vector3.ZERO
	if _slab != null and is_instance_valid(_slab):
		_slab.transform = Transform3D.IDENTITY
	if _seam_material != null:
		_seam_material.emission_energy_multiplier = FlashGuard.emit(SEAM_LIT)
		_seam_material.albedo_color = Roster.ANCIENT_LIGHT
	_apply_rest_look()


func state_name() -> String:
	return ["forming", "locked", "diving", "scattered"][swarm.state] if swarm != null else "idle"


func knock(direction: Vector3, force: float) -> void:
	super.knock(direction, force)
	if swarm != null and force / weight >= SCATTER_FORCE and swarm.state in [swarm.State.FORMING, swarm.State.LOCKED]:
		swarm.scatter(global_position)


# The seam goes dark while the drone follows: hue alone never flips a hostile into an
# ally, so its edge stays and only the ancient light leaves it.
func set_seamless(on: bool) -> void:
	_seamless = on
	if _seam_material != null:
		_seam_material.emission_energy_multiplier = FlashGuard.emit(SEAM_DIM if on else SEAM_LIT)
		_seam_material.albedo_color = Roster.ANCIENT_LIGHT.darkened(0.6) if on else Roster.ANCIENT_LIGHT


# The whole rack is one attack: each drone of it is drawn whole and moves in every step while it strikes.
func is_telegraphing() -> bool:
	var rack: Swarm = swarm
	return super.is_telegraphing() or (rack != null and rack.striking())


## Until it dives it keeps its face to the ball, also when it backs away to its place. The rack asks it in every step,
## for one that flies to its place in the shared table of a horde takes no steps of its own.
func look_along(yaw: float) -> void:
	if not _dead and _knocked_speed() < 1.0 and absf(angle_difference(rotation.y, yaw)) > 0.01:
		_turn_body(yaw, 1.0 / SLOT_GAIN)


## Turns the slab to where the attack stands. Degrees, nose down is positive.
func strike_pose(delta: float, row: int) -> void:
	if _dead or _slab == null:
		return
	var want := _nose_wanted(row)
	var loose := 1.0 if _seamless else 0.0
	if want == _nose and loose == _loose:
		return
	_nose = move_toward(_nose, want, TURN_MOST * delta)
	_loose = move_toward(_loose, loose, delta / LOOSE_SECONDS)
	_slab.transform = nose_transform(_nose)
	if _loose > 0.0:
		var heading := Vector3.RIGHT.rotated(Vector3.UP, float(index) * 2.4)
		_slab.basis *= Basis(heading, deg_to_rad(float(SCATTER_TILT[index % SCATTER_TILT.size()])) * _loose)


func _nose_wanted(row: int) -> float:
	var rack: Swarm = swarm
	match rack.state:
		Swarm.State.LOCKED:
			return stand_at(rack.t, row, rack.rows.size())
		Swarm.State.DIVING:
			return DIVE_NOSE
		Swarm.State.SCATTERED:
			return 0.0
	if rack.flying_high():
		return CLIMB_NOSE * clampf(velocity.y / CLIMB, 0.0, 1.0)
	return 0.0


## The nose of a drone in this row, so many seconds after the lock.
static func stand_at(t: float, row: int, row_count: int) -> float:
	var up := clampf((t - ROW_LATE * (row_count - 1 - row)) / STAND_SECONDS, 0.0, 1.0)
	var stood := STAND * smoothstep(0.0, 1.0, up) + STAND_OVER * sin(PI * up) * up
	var drop := clampf((t - Swarm.LOCK_WARN + DROP_SECONDS) / DROP_SECONDS, 0.0, 1.0)
	return lerpf(stood, DIVE_NOSE, drop * drop)


# It turns on the ground, not through it.
static func nose_transform(degrees: float) -> Transform3D:
	var turn := deg_to_rad(degrees)
	var reach := NOSE if turn > 0.0 else TAIL
	return Transform3D(Basis(Vector3.RIGHT, turn), Vector3.UP * (reach * absf(sin(turn)) + HOVER * (cos(turn) - 1.0)))


func _go_dark() -> void:
	set_seamless(true)


func seam_lit() -> bool:
	return not _seamless


func commit_formation_lane(from: Vector3, heading: Vector3, lane_length: float, lane_width: float) -> Node3D:
	var lane := _commit_lane(Threat.Type.LANE, from, heading, lane_length, lane_width, 3.5, Swarm.LOCK_WARN)
	lane.owner_voice = String(Roster.faction(Roster.SWARM)["voice"])
	lane.mechanic_tag = String(Roster.row("swarm_remnant")["tag"])
	return lane


func drop_formation_lane() -> void:
	_clear_telegraph()


func _physics_process(delta: float) -> void:
	if _dead:
		return
	var step_dt := should_step_lod(delta)
	if step_dt <= 0.0:
		return
	_update_flash(delta)
	_move(step_dt, Vector3.ZERO)


func _far_approach(_desired: Vector3, _tick: int) -> Vector3:
	return Vector3.ZERO


# Each rack shares a clock. Step it once on the movement tick, including
# between steering decisions, so staggered slots cannot multiply its age.
func _move_body(delta: float, _desired: Vector3) -> void:
	_hover(delta, _batch_stride(delta, _in_play()))


func _batch_stride(delta: float, playing: bool) -> Vector3:
	if not playing or target == null or swarm == null:
		return Vector3.ZERO
	var tick := Engine.get_physics_frames()
	if swarm.step_due(tick):
		swarm.step(delta, _ball(), target.planar_velocity().length())
	if _lod_horde_active and _lod_horde_rank >= 2 and not _is_priority and not is_telegraphing() and swarm.state != Swarm.State.DIVING and _knocked_speed() < 1.0:
		var stride := 8 if _lod_horde_rank >= 8 else 6
		if _wing_state == swarm.state and (lod_slot_id() + tick) % stride != 0:
			return _flight
	_wing_state = swarm.state
	var desired := Vector3.ZERO
	match swarm.state:
		swarm.State.SCATTERED:
			var ball := _ball()
			var speed: float = target.planar_velocity().length()
			if lod_tier == LodTier.FAR or (_lod_horde_active and (lod_tier != LodTier.NEAR or _lod_horde_rank >= 2)):
				desired = _follow(ball, speed).limit_length(MAX_SPEED)
				if _lod_horde_active:
					desired = _spaced_approach(desired, Engine.get_physics_frames())
			else:
				desired = (_follow(ball, speed) + _spread()).limit_length(MAX_SPEED)
				if not _lod_horde_active or (Engine.get_physics_frames() + _unit_serial) % 3 == 0:
					_lead_into_pin()
		_:
			var to_slot: Vector3 = swarm.slot(index) - global_position
			to_slot.y = 0.0
			desired = (to_slot * SLOT_GAIN).limit_length(MAX_SPEED)
			if lod_tier != LodTier.FAR and swarm.state == swarm.State.DIVING:
				_dive_check(_ball())
	_flight = desired
	return desired


# At the ball's heels: its speed, plus FOLLOW_CLOSE a metre of gap still to close.
func _follow(ball: Vector3, speed: float) -> Vector3:
	var to := Vector3(ball.x - global_position.x, 0.0, ball.z - global_position.z)
	if to.length() <= FOLLOW_GAP:
		return Vector3.ZERO
	return to.normalized() * minf(speed + (to.length() - FOLLOW_GAP) * FOLLOW_CLOSE, MAX_SPEED)


func _spread() -> Vector3:
	var push := Vector3.ZERO
	for other in swarm.alive():
		if other == self:
			continue
		var away: Vector3 = global_position - other.global_position
		away.y = 0.0
		var gap := away.length()
		if gap < SPREAD:
			var dir := away / gap if gap > 0.01 else Vector3.RIGHT.rotated(Vector3.UP, float(index))
			push += dir * (SPREAD - gap) * SPREAD_GAIN
	return push


func break_attack() -> void:
	if swarm != null and swarm.lead() == self:
		swarm.break_off()


func _dive_check(ball: Vector3) -> void:
	if swarm.stung or OnTheHook.holds(self):
		return
	var lane = swarm.lane()
	if lane == null or not lane.contains(ball) or global_position.distance_to(ball) > DIVE_REACH + radius:
		return
	swarm.stung = true
	hit_player.emit(DIVE_DAMAGE, lane.dir * DIVE_SHOVE)
	swarm.end_dive()


# A follower that reaches another enemy launches into it, fast enough for combat's pin
# rule to count it: the ball led the drone there.
func _lead_into_pin() -> void:
	if _knocked_speed() > Weapons.PIN_MIN_SPEED:
		return
	var candidates: Array = fleet.combat.spatial_hash.query_radius(global_position, PIN_REACH + 2.5, 0.0, self) \
		if (fleet != null and fleet.get("combat") != null and fleet.combat.get("spatial_hash") != null) \
		else get_tree().get_nodes_in_group("enemy")
	for enemy in candidates:
		if enemy == self or enemy.get("kind") == "swarm_remnant" or not is_instance_valid(enemy) or enemy.is_dead():
			continue
		var to: Vector3 = enemy.global_position - global_position
		to.y = 0.0
		if to.length() - float(enemy.get("radius")) > PIN_REACH:
			continue
		_knock = to.normalized() * (Weapons.PIN_MIN_SPEED + PIN_LAUNCH)
		velocity = Vector3(_knock.x, velocity.y, _knock.z)
		_track_knocked()
		if fleet != null:
			fleet.on_follower_launched(self, enemy)
		return


func _hover(delta: float, desired: Vector3) -> void:
	var horizontal := Vector3(_knock.x, 0.0, _knock.z)
	if horizontal.length() < 1.0:
		horizontal = desired
	var pos := global_position
	var next_x := pos.x + horizontal.x * delta
	var next_z := pos.z + horizontal.z * delta
	var ground: float = terrain.height(next_x, next_z) if terrain != null else pos.y - HOVER
	if lod_tier == LodTier.NEAR and pos.y - ground > HOVER + BUILT_M:
		ground = maxf(ground, _over_deck(Vector3(next_x, pos.y, next_z)))
	_apply_hover(delta, horizontal, ground)


# The height of a built floor under it, or -INF over bare ground. The crowd's step knows only the ground.
func _over_deck(at: Vector3) -> float:
	if terrain == null:
		return -INF
	var low := _ground_below(at) + FLOOR_OVER_M
	var down := PhysicsRayQueryParameters3D.create(Vector3(at.x, maxf(at.y, low) + FLOOR_LOOK_M, at.z), Vector3(at.x, low, at.z), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(down)
	# What it finds over the drone is a ceiling.
	return hit["position"].y if not hit.is_empty() and hit["position"].y <= at.y else -INF


func soa_swarm_state() -> int:
	return _wing_state


func soa_swarm_flight() -> Vector3:
	return _flight


func soa_apply_swarm_flight(flight_v: Vector3, ws: int) -> void:
	_flight = flight_v
	_wing_state = ws


func soa_finish_swarm_scatter_fast(slot_tick: int, elapsed: float, move_dt: float, is_far: bool) -> void:
	if _dead or _hitstop_frozen:
		return
	_flush_soa_clocks()
	_lod_last_step_tick = slot_tick
	_lod_manual_frame = slot_tick
	if not is_far:
		_lod_pending_dt += elapsed
	_bait_clock += elapsed
	if _soaked_left > 0.0:
		_soaked_left = maxf(0.0, _soaked_left - elapsed)
	if _flash > 0.0:
		_fade_hit(elapsed)
	var desired := _batch_stride(move_dt, _in_play())
	var pos := position if _flat_parent else global_position
	var nx := pos.x + desired.x * move_dt
	var nz := pos.z + desired.z * move_dt
	var ground: float = terrain.height(nx, nz) if terrain != null else pos.y - HOVER
	_apply_hover(move_dt, desired, ground)


# A rack that has called its dive flies it with every step, all of it.
func needs_whole_step() -> bool:
	return super() or swarm != null and swarm.state in [swarm.State.LOCKED, swarm.State.DIVING] or _over_deck(global_position) > -INF


func _apply_hover(delta: float, horizontal: Vector3, ground: float) -> void:
	var pos := global_position
	var hover := HOVER_HIGH if swarm != null and swarm.flying_high() else HOVER
	var target_y := lerpf(pos.y, ground + hover, minf(1.0, CLIMB * delta))
	var climb := (maxf(target_y, ground + HOVER) - pos.y) / maxf(delta, 0.000001)
	if lod_tier == LodTier.NEAR:
		climb = minf(climb, CLIMB_MOST)
	velocity = Vector3(horizontal.x, climb + maxf(0.0, _knock.y), horizontal.z)
	_knock.y = 0.0
	if lod_tier != LodTier.NEAR:
		global_position += velocity * delta
	else:
		if _knocked_speed() < 1.0 and _ball_is_slow() and not _stings_next():
			velocity = _round_the_ball(velocity)
		_step_clear_of_iron()
	_knock = _knock.move_toward(Vector3.ZERO, KNOCK_DECAY * delta)
	if is_proxy_rendered():
		return
	if swarm != null and swarm.state in [Swarm.State.FORMING, Swarm.State.LOCKED] and _knocked_speed() < 1.0:
		return
	if horizontal.length() > 0.5:
		_turn_body(atan2(horizontal.x, horizontal.z), 1.0 / SLOT_GAIN)


# In a dive it comes on until it has struck the ball in its lane.
func _stings_next() -> bool:
	if swarm == null or swarm.state != Swarm.State.DIVING or swarm.stung:
		return false
	var lane = swarm.lane()
	return lane != null and lane.contains(_ball())


# It is harmless to touch: on its way it stops at a slow ball and slides round it, from above and below too. The engine
# would give the ball the whole speed of a body that moves itself. Knocked or pulled into the ball it comes as it is sent.
func _round_the_ball(flight: Vector3) -> Vector3:
	if _ball_owner().exceptions.holding(self):
		return flight
	var to := _ball() - global_position
	# As if it were round: it may turn, and its corners reach farthest.
	var flat := Vector3(to.x, 0.0, to.z).limit_length(SIZE * sqrt(2.0))
	var gap := to - Vector3(flat.x, clampf(to.y, -half_height, half_height), flat.z)
	var room := gap.length() - Tuning.RADIUS - TOUCH_GAP
	var way := gap.normalized()
	# A ball that comes on it does not drive before it: a corner that turns in the ball would throw it.
	var comes := minf(target.planar_velocity().dot(way), 0.0)
	var excess := flight.dot(way) - comes - room * TOUCH_BRAKE
	if excess <= 0.0:
		return flight
	# The ground is under it, so it cannot dive away below the ball: it stops short of it.
	var off := Vector3(way.x, minf(way.y, 0.0), way.z)
	if off.length() < 0.1:
		return Vector3(flight.x, minf(flight.y, 0.0), flight.z)
	return flight - off * excess / off.length_squared()


func _build_body() -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(SIZE * 2.0, 0.6, SIZE * 2.0)
	shape.shape = box
	add_child(shape)
	_slab = Node3D.new()
	_slab.name = "Slab"
	_visual_parent().add_child(_slab)
	var parts := _parts()
	if not parts.is_empty():
		_base_color = Color.WHITE
		_material = Palette.solid(Color.WHITE)
		_material.vertex_color_use_as_albedo = true
		_material.roughness = 0.42
		_material.metallic = 0.14
		Palette.surface_grain(_material)
		for part in parts:
			var mi := MeshInstance3D.new()
			mi.name = part.name
			mi.mesh = part.mesh
			mi.transform = part.xform
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if part.flash >= 0:
				mi.set_surface_override_material(part.flash, _material)
			_slab.add_child(mi)
			if part.name == "RemnantBody":
				_body = mi
			elif part.name == "RemnantSeam":
				_seam = mi
				_seam_material = (mi.mesh.surface_get_material(0) as StandardMaterial3D).duplicate()
				mi.set_surface_override_material(0, _seam_material)
		return
	var craft = load("res://src/presentation/craft/enemy_boss_craft.gd")
	_base_color = Roster.ANCIENT_ENAMEL
	_material = Palette.solid(Roster.ANCIENT_ENAMEL)
	_material.roughness = 0.42
	_material.metallic = 0.14
	Palette.surface_grain(_material)
	_body = MeshInstance3D.new()
	_body.name = "RemnantBody"
	_body.mesh = craft.swarm_remnant_body(SIZE, 0.22)
	_body.material_override = _material
	_body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_slab.add_child(_body)
	_seam = MeshInstance3D.new()
	_seam.name = "RemnantSeam"
	_seam.mesh = craft.swarm_remnant_seam(SIZE * 0.55, 0.24)
	_seam_material = Palette.solid(Roster.ANCIENT_LIGHT, SEAM_LIT)
	_seam.material_override = _seam_material
	_seam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_seam.position = Vector3.UP * 0.02
	_slab.add_child(_seam)


static func hazard_stripe() -> StandardMaterial3D:
	if _hazard_stripe == null:
		_hazard_stripe = StandardMaterial3D.new()
		EnemyModelKit.fade_at_lens(_hazard_stripe)
		_hazard_stripe.albedo_texture = Threat.Painter.stripe_texture()
		_hazard_stripe.uv1_triplanar = true
		_hazard_stripe.uv1_scale = Vector3.ONE / (Threat.STRIPE_PITCH * sqrt(2.0))
		_hazard_stripe.roughness = 0.6
	return _hazard_stripe


static func _parts() -> Array:
	if not _shared.is_empty():
		return _shared
	var path := "res://assets/models/world_one/enemy_swarm_remnant.glb"
	var packed := load(path) as PackedScene if ResourceLoader.exists(path) else null
	if packed == null:
		_asset_warning()
		return []
	var scene := packed.instantiate()
	var parts: Array = []
	var names := []
	var valid := scene != null
	var low := INF
	var high := -INF
	if scene != null:
		for node in scene.find_children("*", "MeshInstance3D", true, false):
			var mi := node as MeshInstance3D
			if mi.mesh == null or mi.mesh.get_surface_count() == 0:
				valid = false
				continue
			var mesh: Mesh = mi.mesh.duplicate()
			var flash := -1
			var slots := []
			for i in mesh.get_surface_count():
				var source := mesh.surface_get_material(i)
				if source == null:
					valid = false
					continue
				var slot := source.resource_name
				slots.append(slot)
				if slot == "ancient_enamel":
					flash = i
				var mat := Palette.solid(Roster.ANCIENT_LIGHT, SEAM_LIT) if slot == "ancient_light" else Palette.solid(Color.WHITE)
				mat.vertex_color_use_as_albedo = slot == "paint"
				mesh.surface_set_material(i, mat)
			valid = valid and ((mi.name == "RemnantBody" and slots.size() == 2 and "ancient_enamel" in slots and "paint" in slots)
				or (mi.name == "RemnantSeam" and slots == ["ancient_light"]))
			var xform := mi.transform
			var ancestor := mi.get_parent()
			while ancestor != scene and ancestor is Node3D:
				xform = ancestor.transform * xform
				ancestor = ancestor.get_parent()
			if valid and mi.name == "RemnantBody":
				var bounds: AABB = xform * mesh.get_aabb()
				low = bounds.position.y
				high = bounds.end.y
				mesh = _leading_split(mesh, slots)
				flash = 0
			names.append(String(mi.name))
			parts.append({"name": mi.name, "mesh": mesh, "xform": xform, "flash": flash})
		scene.free()
	names.sort()
	if not valid or names != ["RemnantBody", "RemnantSeam"] or high <= low:
		_asset_warning()
		return []
	var stand := SLAB_HEIGHT / (high - low)
	var lift := Transform3D(Basis.from_scale(Vector3(1.0, stand, 1.0)), Vector3.UP * (-0.3 - low * stand))
	for part in parts:
		part.xform = lift * part.xform
	_shared = parts
	return _shared


static func _leading_split(mesh: Mesh, slots: Array) -> ArrayMesh:
	var hull := SurfaceTool.new()
	var edge := SurfaceTool.new()
	hull.begin(Mesh.PRIMITIVE_TRIANGLES)
	edge.begin(Mesh.PRIMITIVE_TRIANGLES)
	var enamel := Roster.ANCIENT_ENAMEL.srgb_to_linear()
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var cs = arrays[Mesh.ARRAY_COLOR]
		var ix = arrays[Mesh.ARRAY_INDEX]
		var count: int = ix.size() if ix != null else vs.size()
		for k in range(0, count, 3):
			var tri := [ix[k], ix[k + 1], ix[k + 2]] if ix != null else [k, k + 1, k + 2]
			var n: Vector3 = (ns[tri[0]] + ns[tri[1]] + ns[tri[2]]).normalized()
			var tool := edge if n.z > LEADING and absf(n.y) < 0.5 else hull
			for v in tri:
				tool.set_normal(ns[v])
				tool.set_color(enamel if slots[i] == "ancient_enamel" or cs == null else cs[v])
				tool.add_vertex(vs[v])
	var painted := Palette.solid(Color.WHITE)
	painted.vertex_color_use_as_albedo = true
	painted.roughness = 0.42
	painted.metallic = 0.14
	Palette.surface_grain(painted)
	hull.set_material(painted)
	edge.set_material(hazard_stripe())
	var out := hull.commit()
	return edge.commit(out)


static func _asset_warning() -> void:
	if not _asset_warned:
		_asset_warned = true
		push_warning("swarm_remnant: missing or malformed model; using cast triangle fallback")
