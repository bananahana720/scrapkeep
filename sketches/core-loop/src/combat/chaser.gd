extends "res://src/combat/enemy.gd"

const SolidWatch := preload("res://src/movement/solid_watch.gd")
const TelegraphRecord := preload("res://src/combat/telegraph_record.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const OnTheHook := preload("res://src/combat/on_the_hook.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const WaitingPlaces := preload("res://src/combat/waiting_places.gd")
const BodyWords := preload("res://src/combat/body_words.gd")
const SideStep := preload("res://src/combat/side_step.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const HordeSkin := preload("res://src/combat/horde_skin.gd")
const PackRat := preload("res://src/combat/pack_rat.gd")
const RatStride := preload("res://src/combat/rat_stride.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const Footprint := preload("res://src/combat/enemy_footprint.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# The solid at its back follows the picture this fast, in radians per second, and only when they are so far apart.
const REAR_TURN := 4.0
const REAR_STEP := 0.06
const REAR_NEAR := 12.0
const REAR_STEP_FAR := 0.5
const SPEED := 4.8
const SPEED_CEILING := 12.0
const ENTRY_GRACE_S := 2.0
const ROW_DEPTH := 2.6
const SHOULDER := 1.05
const SHOULDER_SEARCH := 5.4
const PROXY_SPACING := 2.65
const FRONT_SPACING := 2.45
const FAR_RANK_TICKS := 16
const LUNGE_RANGE := 10.0
const WINDUP := 0.6
# A ball this slow gets a longer warning: whoever answers half a second late still steers or jumps clear.
const PATIENT_BELOW := 12.0
const PATIENT_WINDUP := 0.9
const LUNGE_TIME := 0.34
const LUNGE_LENGTH := 11.0
const LUNGE_PAST := 1.0
const LUNGE_WIDTH := 2.8
const RECOVER := TelegraphRecord.RECOVERY
const REST := 0.8
const DAMAGE := 9.0
const SHOVE := 6.0
const INTERRUPT := 10.0
const HP := 60.0
const SCRAP := 3
const ACCENT := Color("ffb070")
const BODY_PAINT := Color("3c658c")

const REAR_SHIFT := Vector3(0.0, 0.3, 0.7)
const REAR_PITCH := 42.0
# Haunches down and head low, the opposite of the rearing wind-up that follows.
const GATHER_SHIFT := Vector3(0.0, -0.42, 0.4)
const GATHER_PITCH := -22.0
const GATHER_FLARE := -26.0
const VAULT_WINDUP := 0.70
const VAULT_FLIGHT := 0.42
# The flight always takes the same time, so a ball far up a cliff asked for 120 m/s. A leap that needs more than
# SolidWatch.MOST_MPS does not begin, and it looks again after this long.
const VAULT_AGAIN_S := 1.0
const VAULT_AIR_MIN := 1.5
const VAULT_BALL_RADIUS := 1.05
const VAULT_BANK_DIST := 10.0
const VAULT_BANK_RISE := 4.5
const VAULT_RANGE := 20.0
const VAULT_COOLDOWN := 4.5
const VAULT_RADIUS := 3.2
const VAULT_REACH := 3.5
const VAULT_DAMAGE := 12.0
const VAULT_SHOVE := 7.0
const VAULT_SLOW_LEAD_S := 0.35
const VAULT_SLOW_CAP := 12.0
const AIR_PARRY_KICK := 8.0
const AIR_PARRY_REACH := 2.6
const VAULT_COIL_SHIFT := Vector3(0.0, -0.32, 0.28)
const VAULT_COIL_PITCH := -18.0

enum State { CHASE, WINDUP, LUNGE, RECOVER, CALL, ASIDE, GATHER }

var _rear: Array[int] = []
var _rear_yaw := 0.0
var pressure := {}
signal pressure_cue(cue: String, at: Vector3, seconds_until: float)
const LUNGE_SPEED := LUNGE_LENGTH / LUNGE_TIME
const FLANK_AHEAD_S := 1.6
const FLANK_SIDE := 5.0
const FLANK_CALL_S := 1.1
# Where a chaser waits its turn on a slow ball: far enough out that its lunge is
# seen coming.
const WAIT_RING := 5.5
const STANDS_S := 0.6
const LANE_LOOK_S := 0.25
# How far outside the way out a chaser walks as it leaves from under the ball.
const UNDER_MARGIN := PI / 9.0

var state := State.CHASE:
	set(v):
		if state != v:
			state = v
			soa_dirty = true
var lunges := 0
var vaults := 0
var air_parries := 0
var landed_attack := ""
var run_speed := SPEED
var _age := 0.0

var _clock := 0.0
var _rest := 0.0
# It stands still by the rock for so long after it last met it.
var _stands_left := 0.0
var _lane_look_left := 0.0
var _lane_open := true
var _vault_cd := 0.0
var _landed := false
var _vaulting := false
var _vault_from := Vector3.ZERO
var _vault_to := Vector3.ZERO
var _vault_launch := Vector3.ZERO
var _vault_parried := false
var _mesh: Node3D
var windup_pose_enabled := true
# How long this wind-up warns. Read by the cues that go with it.
var wind_s := WINDUP
var _pose_parts: Dictionary = {}
var _boots: RatStride
var _parts_off_rest := false
static var _vault_ground_frame := -1
static var _vault_ground_terrain_id := 0
static var _vault_ground_ball := Vector3.INF
static var _vault_ground_y := 0.0
const INTERRUPT_SHOWN := 0.9
var body_cue_enabled := true
var _interrupted_left := 0.0
var aside := SideStep.new()
var _words := BodyWords.new()
var _hops_left := false
# Seconds it gathers itself in plain sight before its next lane appears. 0: at once.
var _gather := 0.0
# How low it is as the wind-up begins: 1 when it has gathered itself.
var _low := 0.0
var _cue_clock := 0.0
var _cue_painted := false


func setup(target_ref, terrain_ref, root_ref, live_ref: Callable, threat: float, spec_ref := {}) -> void:
	_setup_common(target_ref, terrain_ref, root_ref, live_ref, spec_ref)
	kind = "chaser"
	_set_health(HP * threat)
	scrap_value = SCRAP
	weight = 1.0
	radius = 1.0
	half_height = 1.5
	pressure = spec_ref.get("pressure", {})
	run_speed = clampf(float(spec_ref.get("run_speed", SPEED)), SPEED, SPEED_CEILING)
	state = State.CHASE
	_clock = 0.0
	_age = 0.0
	_rest = 0.0
	_stands_left = 0.0
	_lane_look_left = 0.0
	_vault_cd = 0.0
	_landed = false
	_vaulting = false
	_vault_parried = false
	_interrupted_left = 0.0
	aside.reset()
	_gather = 0.0
	_low = 0.0
	_cue_clock = 0.0
	_cue_painted = false
	_parts_off_rest = false
	_base_color = BODY_PAINT
	if _mesh != null and is_instance_valid(_mesh):
		_steers_far_mesh = _mesh
		_mesh.rotation = Vector3.ZERO
		if machine != null:
			machine.settle()
		for part_name in _pose_parts:
			var part: Dictionary = _pose_parts[part_name]
			if is_instance_valid(part.node):
				part.node.transform = part.rest
		_apply_rest_look()
		return
	if _material == null:
		_material = Palette.solid(BODY_PAINT)
	var col_shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius
	capsule.height = half_height * 2.0
	col_shape.shape = capsule
	add_child(col_shape)
	_rear = Footprint.attach(self, "chaser", half_height)
	_mesh = Node3D.new()
	_mesh.name = "ChaserBody"
	_steers_far_mesh = _mesh
	_visual_parent().add_child(_mesh)
	if EnemyClips.has_machine(kind):
		machine = EnemyClips.stand_machine(kind, _mesh, -half_height)
		sync_shader_instances(true)
		return
	var arch_body := EnemyModelKit.shared_archetype_material("chaser_body", {
		"use_vertex_color": true,
		"mask_reaction": true,
		"tex_scale": 0.5,
		"roughness": 0.36,
		"metallic": 0.1,
		"specular": 0.75,
	})
	for part in _parts():
		var mi := MeshInstance3D.new()
		mi.name = part.name
		mi.mesh = part.mesh
		mi.transform = part.xform
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mesh.add_child(mi)
		_pose_parts[part.name] = {"node": mi, "rest": part.xform}
		if part.has("boot"):
			_boots = RatStride.new(_mesh, part.boot, mi)
		if part.body >= 0:
			mi.set_surface_override_material(part.body, arch_body)
	sync_shader_instances(true)


func reset_for_pool() -> void:
	super.reset_for_pool()
	_words = BodyWords.new()
	if _boots != null:
		_boots.reset()
	state = State.CHASE
	_clock = 0.0
	_age = 0.0
	_rest = 0.0
	_stands_left = 0.0
	_lane_look_left = 0.0
	_vault_cd = 0.0
	_landed = false
	_vaulting = false
	_vault_parried = false
	_interrupted_left = 0.0
	aside.reset()
	_gather = 0.0
	_low = 0.0
	_cue_clock = 0.0
	_cue_painted = false
	_parts_off_rest = false
	lunges = 0
	vaults = 0
	air_parries = 0
	landed_attack = ""
	if _mesh != null and is_instance_valid(_mesh):
		_steers_far_mesh = _mesh
		_mesh.rotation = Vector3.ZERO
		for part_name in _pose_parts:
			var part: Dictionary = _pose_parts[part_name]
			if is_instance_valid(part.node):
				part.node.transform = part.rest
	_apply_rest_look()


static var _warned_asset := false
static var _shared: Array = []


static func _dress_painted(mat: StandardMaterial3D, tile := 2.0) -> StandardMaterial3D:
	Palette.smooth(mat)
	mat.albedo_texture = Palette.painted_texture()
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE / maxf(tile, 0.25)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


static func reset_for_tests() -> void:
	_shared.clear()
	_warned_asset = false
	_vault_ground_frame = -1
	_vault_ground_terrain_id = 0
	_vault_ground_ball = Vector3.INF
	_vault_ground_y = 0.0


static func _reset() -> void:
	reset_for_tests()


static func _parts() -> Array:
	if not _shared.is_empty():
		return _shared
	var authored := "res://assets/models/world_one/enemy_chaser.glb"
	var selected := ModelVariants.path(authored)
	if selected == authored:
		var steel := EnemyModelKit.shared_archetype_material("chaser_steel", {
			"use_vertex_color": true,
			"use_painted_tex": false,
			"use_finish_rows": true,
			"finish_rows": PackRat.finish_rows(),
			"metallic": 1.0,
			"roughness": 1.0,
			"specular": 0.85,
		})
		_shared = PackRat.parts(steel)
		return _shared
	var scene := (load(selected) as PackedScene).instantiate()
	var charcoal := EnemyModelKit.shared_archetype_material("chaser_charcoal", {
		"albedo": Palette.CHARCOAL,
		"tex_scale": 1.0 / 1.8,
		"roughness": 0.8,
		"metallic": 0.0,
	})
	var visor := _dress_painted(Palette.solid(Palette.BRASS, 0.28, false), 1.6)
	Palette.brass_finish(visor)
	if EnemyModelKit.single_pass_outline_enabled:
		visor.set_meta("no_ink", true)
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var mesh: Mesh = mi.mesh.duplicate()
		var body := -1
		var skin := HordeSkin.new()
		for i in mesh.get_surface_count():
			var surface_material := mesh.surface_get_material(i)
			if surface_material == null and not _warned_asset:
				_warned_asset = true
				push_warning("chaser: surface has no material; using default finish")
			var slot := surface_material.resource_name if surface_material != null else ""
			# The visor carries the charge. Keep the same dim hull reflection as the pack rat.
			var color := Color(Palette.CHARCOAL, 0.0)
			match slot:
				"fleet_paint":
					body = i
					color = Color(BODY_PAINT, PackRat.HULL_GLOW)
				"requisition_tag":
					color = Palette.BRASS
			skin.add_surface(mesh, i, Transform3D.IDENTITY, color)
			mesh.surface_set_material(i, visor if slot == "requisition_tag" else charcoal)
		if body >= 0:
			mesh = skin.bake()
			body = 0
		_shared.append({"name": String(mi.name), "mesh": mesh, "xform": mi.transform, "body": body})
	scene.free()
	return _shared


static func stage_speed(stage: int) -> float:
	var dial := ChallengeDials.by_stage_or("mobs.chaser_speed_by_stage", stage, 0.0)
	return clampf(dial, SPEED, SPEED_CEILING) if dial > 0.0 else SPEED


func _pace() -> float:
	return SPEED if _age < ENTRY_GRACE_S else run_speed


func state_name() -> String:
	return ["chase", "windup", "lunge", "recover", "call", "aside", "gather"][state]


func knockdown(seconds: float, direction := Vector3.UP, force := 14.0) -> void:
	if _dead:
		return
	AttackBudget.withdraw(self)
	# What it was winding up is off: its lane goes and its turn is free for another.
	if state in [State.WINDUP, State.LUNGE, State.CALL, State.GATHER]:
		_end_attack(State.RECOVER)
	state = State.RECOVER
	_rest = maxf(_rest, seconds)
	_interrupted_left = maxf(_interrupted_left, seconds)
	_vaulting = false
	_low = 0.0
	aside.stop()
	super(seconds, direction, force)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	var step_dt := should_step_lod(delta)
	if step_dt <= 0.0:
		return
	_update_flash(step_dt)
	if not _in_play() or target == null:
		AttackBudget.withdraw(self)
		_cue_step(step_dt)
		_move(step_dt, Vector3.ZERO)
		return
	_cue_advance(step_dt)
	if _knockdown_left > 0.0:
		AttackBudget.withdraw(self)
		_move(step_dt, Vector3.ZERO)
		return
	_clock += step_dt
	_age += step_dt
	_rest = maxf(0.0, _rest - step_dt)
	_vault_cd = maxf(0.0, _vault_cd - step_dt)
	aside.rest(step_dt)
	var to_ball := _flat_to_ball()
	if lod_tier == LodTier.FAR:
		if state != State.CHASE:
			aside.stop()
			_end_attack(State.CHASE)
			_tell_body()
		var far_desired := Vector3.ZERO
		var far_reach := radius + 1.4
		if to_ball.length_squared() > far_reach * far_reach:
			far_desired = to_ball.normalized() * _pace()
		_move(step_dt, _pack_approach(far_desired))
		return
	if state == State.CHASE and OnTheHook.holds(self):
		AttackBudget.withdraw(self)
		_move(step_dt, Vector3.ZERO)
		_pose()
		_paint_cue()
		return
	if state == State.CHASE and drawn_near() and _on_its_feet() and _knocked_speed() < 1.0 and not is_rallying() and aside.watches(self, target, radius):
		AttackBudget.withdraw(self)
		if aside.phase == SideStep.Phase.NONE:
			_move(step_dt, Vector3.ZERO)
			_pose()
			_paint_cue()
			return
		state = State.ASIDE
		_clock = 0.0
	match state:
		State.ASIDE:
			_step_aside(step_dt)
		State.CHASE:
			# Flanking and cutting ahead are for a ball that is going somewhere.
			var slow := LandingBook.slow()
			var lead := 0.0 if slow else PackPressure.lead_now(pressure, target)
			if pressure.get("flanker", false) and not slow:
				_flank(step_dt, to_ball)
			elif lead > 0.0:
				_lead_chase(step_dt, to_ball, lead)
			else:
				var ball_sq := to_ball.length_squared()
				_move(step_dt, _approach(to_ball, slow))
				# A stopped ball's hits are paced by their bookings, so the rest after
				# an attack runs inside the next one's warning.
				var ready := _rest <= 0.0 or LandingBook.stopped()
				# A vault takes longer to arrive, so a booking made for a lunge stays a lunge.
				if ready and _wants_vault(to_ball) and not LandingBook.too_late(self, _gather + VAULT_WINDUP + VAULT_FLIGHT):
					if AttackBudget.ask(self, _gather + VAULT_WINDUP + VAULT_FLIGHT):
						_begin_vault()
				elif ready and ball_sq < LUNGE_RANGE * LUNGE_RANGE and (lod_tier != LodTier.NEAR or is_on_floor()) and _knocked_speed() < 1.0:
					if AttackBudget.ask(self, _lunge_lead(to_ball), true, _gather + _wind_for()):
						_begin_windup(to_ball)
				elif LandingBook.entry_of(self).is_empty() or ball_sq >= LUNGE_RANGE * LUNGE_RANGE:
					# A booked attacker a bump has lifted off the floor keeps its booking.
					AttackBudget.withdraw(self)
		State.CALL:
			_move(step_dt, _toward(_flat(_flank_point() - global_position)))
			if _knocked_speed() >= INTERRUPT:
				_end_attack(State.RECOVER)
			elif _clock >= PackPressure.PRESSURE_CUE_S:
				if (lod_tier != LodTier.NEAR or is_on_floor()) and _knocked_speed() < 1.0:
					_begin_windup(_led_aim(1.0))
				else:
					_end_attack(State.RECOVER)
		State.GATHER:
			_step_gather(step_dt)
		State.WINDUP:
			_move(step_dt, Vector3.ZERO)
			var tele := telegraph()
			var dur := VAULT_WINDUP if _vaulting else wind_s
			if tele != null:
				tele.set_progress(_clock / dur)
			if _knocked_speed() >= INTERRUPT or tele == null:
				if _knocked_speed() >= INTERRUPT and tele != null:
					_show_interrupted()
				_end_attack(State.RECOVER)
			elif _clock >= dur:
				state = State.LUNGE
				_clock = 0.0
				if _vaulting:
					velocity = _vault_launch
					if world_root != null and is_inside_tree():
						FxLibrary.burst(world_root, "steam_puff", global_position, 5)
		State.LUNGE:
			var tele := telegraph()
			if tele == null:
				_end_attack(State.RECOVER)
				_paint_cue()
				return
			if _vaulting:
				_step_vault(step_dt, tele)
			else:
				_move(step_dt, tele.dir * LUNGE_LENGTH / LUNGE_TIME)
				var along: float = (global_position - tele.center).dot(tele.dir)
				tele.run_body(along, hit_reach())
				_check_hit(tele)
				# On a ball too slow to ram the blow is where the charge ends.
				if _clock >= LUNGE_TIME or along >= tele.length or (_landed and _ball_is_slow()):
					_end_attack(State.RECOVER)
		State.RECOVER:
			_move(step_dt, Vector3.ZERO)
			if _clock >= RECOVER:
				state = State.CHASE
				_clock = 0.0
	if drawn_near():
		if not _lod_horde_active or _lod_horde_rank < 6 or state != State.CHASE or (Engine.get_physics_frames() & 1) == 0:
			_pose()
	_paint_cue()


# Distant proxies take a cheap straight stride between steering decisions.
func _far_approach(desired: Vector3, tick: int) -> Vector3:
	if pressure.get("flanker", false):
		return desired
	if _lod_steer == Vector3.ZERO or tick % FAR_RANK_TICKS == _unit_serial % FAR_RANK_TICKS:
		_lod_steer = _pack_approach(desired)
	return _lod_steer


# Alternate slots run behind a shoulder. Picking only from the front slots
# prevents cycles and lets the runner close a gap on its next decision.
func _pack_approach(desired: Vector3) -> Vector3:
	if desired == Vector3.ZERO:
		return desired
	if not _lod_horde_active:
		# Beside an awake Warden or boss the waiting places keep them apart.
		var apart := drawn_near() and LandingBook.fight_cap() <= 0
		return _spaced_approach(desired, Engine.get_physics_frames()) if apart else desired
	var follows := _unit_serial % 2 != 0
	var avoid := lod_tier != LodTier.MID
	var spacing := PROXY_SPACING if lod_tier == LodTier.FAR else FRONT_SPACING
	if (not follows and not avoid) or pressure.get("flanker", false):
		return desired
	var at := global_position
	var forward := desired.normalized()
	var side := Vector3(-forward.z, 0.0, forward.x)
	var spread := Vector3.ZERO
	var best := INF
	var lead_id := 0
	var gap := 0.0
	var offset := 0.0
	var own_type: Script = get_script()
	for peer in AttackBudget.nearby_units(at, SHOULDER_SEARCH if follows else spacing, get_tree()):
		if peer == self or not peer is EnemyBase or peer.is_hitstop_frozen() or peer.is_dead():
			continue
		var serial: int = peer.lod_slot_id()
		var delta: Vector3 = peer.global_position - at
		if absf(delta.y) > 2.0:
			continue
		# Only runners steer. Leave a winding-up neighbour's position free
		# without following a committed lunge or doubling the mid-rank push.
		var runner: bool = peer.get_script() == own_type
		if avoid and (not runner or peer.state != State.LUNGE):
			delta.y = 0.0
			var distance := delta.length()
			if distance < spacing:
				# A neighbour moving on the same tick may already be one small
				# step ahead. Split side by side instead of pushing the second
				# runner backwards for its whole steering interval.
				var lateral := delta.dot(side)
				var away: Vector3
				if absf(delta.dot(forward)) < 0.75:
					away = side * (signi(serial - _unit_serial) if absf(lateral) < 0.08 else -signf(lateral))
				else:
					away = -delta / distance
				spread += away * (spacing - distance) * 3.0
		if not runner or not follows or peer.state != State.CHASE or serial % 2 != 0 or not peer.can_rally() or peer.pressure.get("flanker", false):
			continue
		var ahead := delta.dot(forward)
		if ahead < -0.35 or ahead > 4.8:
			continue
		var across := delta.dot(side)
		var error := Vector2(ahead - ROW_DEPTH, absf(across) - SHOULDER)
		var score := error.length_squared()
		if score > best or (score == best and serial > lead_id):
			continue
		best = score
		lead_id = serial
		gap = ahead
		offset = across
	if lod_tier == LodTier.NEAR:
		spread = side * spread.dot(side)
	var approach := desired
	if lead_id != 0:
		var shoulder := SHOULDER if offset > 0.0 or (offset == 0.0 and _unit_serial % 4 == 1) else -SHOULDER
		var advance := clampf(1.0 + (gap - ROW_DEPTH) * 0.5, 0.16, 1.0)
		approach = desired * advance + side * (offset - shoulder) * 2.8
	return (approach + spread.limit_length(3.5)).limit_length(desired.length())


func _lead_chase(delta: float, to_ball: Vector3, lead: float) -> void:
	var own := _to_place()
	_move(delta, _give_room(own) if own != Vector3.INF else _pack_approach(_give_room(
		WaitingPlaces.spread(self, _toward(_intercept(lead)), _pace()))))
	if not drawn_near():
		AttackBudget.withdraw(self)
		return
	if _rest <= 0.0 and _wants_vault(to_ball):
		if AttackBudget.ask(self, _gather + VAULT_WINDUP + VAULT_FLIGHT):
			_begin_vault()
		return
	var aim := _led_aim(lead)
	if _rest <= 0.0 and aim.length() < LUNGE_RANGE and _still_there() and _on_its_feet() and _knocked_speed() < 1.0:
		if AttackBudget.ask(self, _lunge_lead(aim), true, _gather + _wind_for()):
			_begin_windup(aim)
	else:
		AttackBudget.withdraw(self)


func _flank(delta: float, to_ball: Vector3) -> void:
	var own := _to_place()
	_move(delta, _give_room(own if own != Vector3.INF else
		WaitingPlaces.spread(self, _toward(_flat(_flank_point() - global_position)), _pace())))
	var ahead := _flat(PackPressure.predict(target, FLANK_CALL_S) - global_position)
	var coming: bool = target.planar_velocity().dot(-to_ball) > 0.0
	if _rest <= 0.0 and ahead.length() < LUNGE_RANGE and coming and _on_its_feet() and _knocked_speed() < 1.0:
		if AttackBudget.ask(self, PackPressure.PRESSURE_CUE_S + _lunge_lead(ahead), true, PackPressure.PRESSURE_CUE_S + _gather + _wind_for()):
			state = State.CALL
			_clock = 0.0
			pressure_cue.emit("flank_call", global_position, PackPressure.PRESSURE_CUE_S + _wind_for())
	else:
		AttackBudget.withdraw(self)


# The way to its own place for a chaser that would cut ahead of a rolling ball but has no turn in
# sight, beside an awake Warden or boss. INF when it may go.
func _to_place() -> Vector3:
	if LandingBook.fight_cap() <= 0 or (_rest <= 0.0 and AttackBudget.may_come_in(self)):
		return Vector3.INF
	return WaitingPlaces.toward(self, _ball(), PackPressure.WAIT_M + 0.5, _pace())


# Beside an awake Warden or boss a chaser makes for its own place on the ring, and
# not in a file behind another. Elsewhere it closes in, circling a slow ball.
func _approach(to_ball: Vector3, slow: bool) -> Vector3:
	if LandingBook.fight_cap() > 0:
		var own := WaitingPlaces.toward(self, _ball(), PackPressure.WAIT_M + 0.5, _pace())
		if own != Vector3.INF:
			return _give_room(own)
	var desired := Vector3.ZERO
	var reach := radius + 1.4
	if slow:
		desired = _circle(to_ball)
	elif to_ball.length_squared() > reach * reach:
		desired = to_ball.normalized() * _pace()
	return _pack_approach(_give_room(desired))


# Beside an awake Warden or boss a chaser waits for its turn further out. Its
# lunge reaches from there.
func _give_room(desired: Vector3) -> Vector3:
	var room := PackPressure.WAIT_M if LandingBook.fight_cap() > 0 else 0.0
	return PackPressure.elbow_room(desired, global_position, target, _pace(), room)


# The warning a lunge at the ball gives if it is laid now.
func _wind_for() -> float:
	var rolls: Vector3 = target.planar_velocity() if target != null and target.has_method("planar_velocity") else Vector3.ZERO
	return PATIENT_WINDUP if _flat(rolls).length() <= PATIENT_BELOW else WINDUP


# In the longer warning a ball that rolls straight on may be past the end of the lane: then it runs on until it is nearer.
func _still_there() -> bool:
	return _wind_for() == WINDUP or _led_aim(1.0).length() < LUNGE_LENGTH


func _lunge_lead(to_ball: Vector3) -> float:
	return _gather + _wind_for() + maxf(0.0, to_ball.length() - hit_reach()) / LUNGE_SPEED


# Close to the waiting ring and go round it, leaving the way out open.
func _circle(to_ball: Vector3) -> Vector3:
	var far := to_ball.length()
	var spin := 1.0 if _unit_serial % 2 == 0 else -1.0
	# Right under a hanging ball there is no way round: walk out from the wall
	# first, along the edge of the way out and not down the middle of it.
	if far < 1.0 and LandingBook.exit_open():
		var yaw := LandingBook.exit_yaw() + spin * (LandingBook.exit_half() + UNDER_MARGIN)
		return Vector3(sin(yaw), 0.0, cos(yaw)) * _pace()
	if far < 0.1:
		return Vector3.ZERO
	var closing := to_ball / far * clampf((far - WAIT_RING) * 0.5, -0.6, 1.0)
	var drift := LandingBook.around(global_position, spin) if far < LandingBook.EXIT_REACH else Vector3.ZERO
	return ((closing if drift.length() < 0.9 else Vector3.ZERO) + drift).limit_length(1.0) * _pace()


func needs_whole_step() -> bool:
	return super() or target != null and aside.busy(self, target, radius)


# One that waits beside a slow ball goes nowhere, so where rock stops its drift it stands. Going round, it would walk
# off through the way out and miss its turn. One that still stands in the way out may go round to leave it, and so may
# one with rock between it and the ball: its lunge would end there.
func _round_block(way: Vector3, delta: float) -> Vector3:
	var to_ball := _flat_to_ball()
	if state == State.CHASE and not _off_ball and LandingBook.slow() and to_ball.length() < LUNGE_RANGE and way.dot(to_ball.normalized()) < way.length() * 0.5 and not LandingBook.in_exit(global_position) and _lane_is_open(to_ball, delta):
		_skirt_left = 0.0
		return _stand_apart(way, delta)
	_stands_left = 0.0
	return super(way, delta)


# Nothing solid stands where its body would run to reach the ball. Looked up a few times a second.
func _lane_is_open(to_ball: Vector3, delta: float) -> bool:
	_lane_look_left -= delta
	if _lane_look_left > 0.0:
		return _lane_open
	_lane_look_left = LANE_LOOK_S
	_lane_open = true
	var far := to_ball.length() - hit_reach()
	if far <= 0.0:
		return true
	var ahead := to_ball.normalized()
	var beside := Vector3(ahead.z, 0.0, -ahead.x) * radius * 0.8
	var up := (_ball().y - global_position.y) * far / to_ball.length()
	for side: Vector3 in [beside, -beside]:
		var from := global_position + side
		var ray := PhysicsRayQueryParameters3D.create(from, from + ahead * far + Vector3.UP * up, 1)
		if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			_lane_open = false
	return _lane_open


# It leans on the rock no longer once it has met it, and whoever stands too near to another steps away from them.
func _stand_apart(way: Vector3, delta: float) -> Vector3:
	_stands_left -= delta
	var pace := way.length()
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		if hit.get_normal().y < 0.5 and hit.get_collider() is StaticBody3D and -way.dot(hit.get_normal()) > pace * 0.5:
			_stands_left = STANDS_S
	if _stands_left <= 0.0 or _movement_index == null:
		return way
	@warning_ignore("unsafe_method_access")
	var push: Vector3 = _movement_index.separation_for(global_position, radius * 2.0 + 1.0, 0.0, self, way.normalized())
	push.y = 0.0
	if push.length() < 0.05:
		return Vector3.ZERO
	var off := push.normalized() * pace * 0.4
	return off if not LandingBook.in_exit(global_position + off * 0.3) else Vector3.ZERO


# A jump aside ends at the wall it meets.
func _committed() -> bool:
	return state not in [State.CHASE, State.RECOVER] or super()


# Lean, hop, stand there off balance. A hit or something in the way ends it early.
func _step_aside(delta: float) -> void:
	if _knocked_speed() >= 1.0:
		aside.stop()
		_end_attack(State.RECOVER)
		return
	var hopping := aside.phase == SideStep.Phase.HOP
	_move(delta, aside.way * aside.speed() if hopping else Vector3.ZERO)
	if hopping and _bumped():
		aside.land(true)
		_show_interrupted()
	elif aside.step(self, target, radius, delta):
		match aside.phase:
			SideStep.Phase.HOP:
				velocity.y = GRAVITY * SideStep.HOP_S * 0.5
			SideStep.Phase.OPEN:
				if aside.stumbled():
					_show_interrupted()
			_:
				state = State.CHASE
				_clock = 0.0
				_gather = aside.gather


func _bumped() -> bool:
	for i in get_slide_collision_count():
		var normal := get_slide_collision(i).get_normal()
		if normal.y < 0.5 and normal.dot(aside.way) < -0.5:
			return true
	return false


# Called together it goes, but not out of a jump or with a blow already in its legs.
func can_rally() -> bool:
	return state != State.ASIDE and state != State.GATHER and super()


func break_attack() -> void:
	if state == State.ASIDE:
		aside.stop()
		_end_attack(State.RECOVER)
	elif state == State.WINDUP or state == State.LUNGE or state == State.CALL or state == State.GATHER:
		_end_attack(State.RECOVER)


func _flank_point() -> Vector3:
	var ahead := PackPressure.predict(target, FLANK_AHEAD_S)
	var v: Vector3 = target.planar_velocity()
	if v.length() < 1.0:
		return ahead
	var side := Vector3(-v.z, 0.0, v.x).normalized()
	if side.dot(global_position - ahead) < 0.0:
		side = -side
	return ahead + side * FLANK_SIDE


func _led_aim(lead: float) -> Vector3:
	var now := _ball()
	var wind := _wind_for()
	var t := wind + _flat(now - global_position).length() / LUNGE_SPEED
	var at := PackPressure.predict(target, t)
	t = wind + _flat(at - global_position).length() / LUNGE_SPEED
	at = PackPressure.predict(target, t)
	return _flat(now.lerp(at, lead) - global_position)


func _intercept(lead: float) -> Vector3:
	var steps := 5 if (_lod_horde_active and _lod_horde_rank >= 4) else 10
	var max_t := clampf(PackPressure.MAX_LEAD_S * lead, 0.0, PackPressure.MAX_LEAD_S)
	var ball_at := _ball()
	var ball_v: Vector3 = target.planar_velocity()
	var pace := _pace()
	var my_pos := global_position
	var reach := LUNGE_RANGE * 0.8
	var w := PackPressure.turn_rate()
	var straight := absf(w) < 0.05
	var best: Vector3 = ball_at + ball_v * max_t if straight else PackPressure.predict_from(ball_at, ball_v, max_t)
	var dt_step := max_t / float(steps)
	for i in range(steps + 1):
		var t := dt_step * float(i)
		var at: Vector3 = ball_at + ball_v * t if straight else PackPressure.predict_from(ball_at, ball_v, t)
		var dx := at.x - my_pos.x
		var dz := at.z - my_pos.z
		var limit := reach + pace * t
		if dx * dx + dz * dz <= limit * limit:
			best = at
			break
	return Vector3(best.x - my_pos.x, 0.0, best.z - my_pos.z)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _toward(offset: Vector3) -> Vector3:
	return offset.normalized() * _pace() if offset.length() > radius + 1.4 else Vector3.ZERO


func is_vaulting() -> bool:
	return _vaulting and (state == State.WINDUP or state == State.LUNGE)


func _wants_vault(to_ball: Vector3) -> bool:
	if target == null or _vault_cd > 0.0 or not _on_its_feet() or _knocked_speed() >= 1.0:
		return false
	if target.has_method("sees") and not target.sees():
		return false
	var dist := to_ball.length()
	if dist > VAULT_RANGE or dist < 0.5:
		return false
	var ball := _ball()
	var rise := ball.y - global_position.y
	var up_bank := (dist > VAULT_BANK_DIST and rise >= VAULT_BANK_RISE) or rise > VAULT_BANK_DIST
	if up_bank:
		return true
	var ground_y := 0.0
	if terrain != null:
		var frame := Engine.get_physics_frames()
		var tid: int = terrain.get_instance_id()
		if frame == _vault_ground_frame and tid == _vault_ground_terrain_id and ball == _vault_ground_ball:
			ground_y = _vault_ground_y
		else:
			ground_y = Telegraph.ground_under(terrain, ball)
			_vault_ground_frame = frame
			_vault_ground_terrain_id = tid
			_vault_ground_ball = ball
			_vault_ground_y = ground_y
	var player = _real_player()
	var grounded: bool = player != null and player.get("state") != null and bool(player.state.grounded)
	var clearance := (ball.y - ground_y) - VAULT_BALL_RADIUS
	return (not grounded or clearance > VAULT_AIR_MIN + 1.0) and clearance > VAULT_AIR_MIN


# Down on its haunches, head low, towards the ball: whoever looks sees who strikes next.
func _step_gather(delta: float) -> void:
	_move(delta, Vector3.ZERO)
	if _knocked_speed() >= INTERRUPT:
		_end_attack(State.RECOVER)
	elif _clock >= _gather:
		_gather = 0.0
		_low = 1.0
		var aim := _flat_to_ball() if LandingBook.slow() else _led_aim(PackPressure.lead_now(pressure, target))
		if _vaulting:
			_begin_vault()
		elif aim.length() < LUNGE_RANGE:
			_begin_windup(aim)
		else:
			_end_attack(State.CHASE)


func _gathers(for_vault: bool) -> bool:
	if _gather <= 0.0:
		return false
	state = State.GATHER
	cancel_rally()
	_vaulting = for_vault
	_clock = 0.0
	return true


func _begin_windup(to_ball: Vector3) -> void:
	if _gathers(false):
		return
	state = State.WINDUP
	_vaulting = false
	_vault_parried = false
	_clock = 0.0
	_landed = false
	wind_s = _wind_for()
	# At a stopped ball the lunge ends just past it, so the body stays on its own side and
	# out of the way the pack leaves open.
	var length := minf(to_ball.length() + LUNGE_PAST, LUNGE_LENGTH) if LandingBook.stopped() else LUNGE_LENGTH
	_commit_lane(Threat.Type.LANE, global_position, to_ball, length, LUNGE_WIDTH, 3.5, wind_s).run_body(0.0, hit_reach())


# Winds up its lunge now, whatever its own clock says.
func begin_lunge(to_ball: Vector3) -> void:
	_begin_windup(to_ball)


func _begin_vault() -> void:
	if _gathers(true):
		return
	var ball := _ball()
	var pv: Vector3 = target.planar_velocity() if target != null and target.has_method("planar_velocity") else Vector3.ZERO
	var aim := ball
	if Vector2(pv.x, pv.z).length() < VAULT_SLOW_CAP:
		var offset := _flat((ball + pv * VAULT_SLOW_LEAD_S) - global_position)
		if offset.length() > VAULT_RANGE:
			offset = offset.normalized() * VAULT_RANGE
		aim = Vector3(global_position.x + offset.x, ball.y, global_position.z + offset.z)
	var land_y: float = Telegraph.ground_under(terrain, aim) if terrain != null else aim.y
	var to := Vector3(aim.x, land_y + half_height, aim.z)
	var launch := (to - global_position) / VAULT_FLIGHT + Vector3.UP * 0.5 * GRAVITY * VAULT_FLIGHT
	if launch.length() > SolidWatch.MOST_MPS:
		_end_attack(State.CHASE)
		_vault_cd = VAULT_AGAIN_S
		return
	state = State.WINDUP
	_vaulting = true
	_vault_parried = false
	_clock = 0.0
	_landed = false
	_vault_from = global_position
	_vault_to = to
	var landing := Vector3(aim.x, land_y, aim.z)
	_vault_launch = launch
	_clear_telegraph()
	_telegraph = Telegraph.secondary_ring(world_root, terrain, Threat.Type.PROJECTILE, landing, grown(VAULT_RADIUS), VAULT_WINDUP, VAULT_REACH)
	_telegraph.owner_voice = "clank"
	_telegraph.mechanic_tag = "vault_rise"
	_telegraph.set_flight(_vault_from + Vector3.UP * 0.5, Threat.lob_bump(GRAVITY, VAULT_FLIGHT))
	_facts_begin(_telegraph)


func _step_vault(_delta: float, ring: Node3D) -> void:
	velocity.x = _vault_launch.x
	velocity.z = _vault_launch.z
	velocity.y = _vault_launch.y - GRAVITY * _clock
	_sweep()
	if _check_air_parry():
		return
	if _clock >= VAULT_FLIGHT:
		var real_ball := _real_ball()
		if not _landed and ring.contains(real_ball):
			_landed = true
			landed_attack = "spring_vault"
			var away := _flat(real_ball - ring.center)
			var dir := away.normalized() if away.length() > 0.1 else Vector3.FORWARD
			hit_player.emit(VAULT_DAMAGE, dir * VAULT_SHOVE + Vector3.UP * 2.5)
		_end_attack(State.RECOVER)


func _real_player() -> Variant:
	if target == null:
		return null
	return target.get("player") if "player" in target else target


func _real_ball() -> Vector3:
	var player = _real_player()
	if player != null and player.has_method("ball_position"):
		return player.ball_position()
	return _ball()


func _check_air_parry() -> bool:
	if _vault_parried or _dead:
		return false
	var player = _real_player()
	if player == null or not player.has_method("ball_position"):
		return false
	var ball: Vector3 = player.ball_position()
	if ball.distance_to(global_position) > AIR_PARRY_REACH * body_size:
		return false
	var kit = player.get("kit")
	var grapple_bump: bool = (kit != null and kit.hooked and kit.anchor_body == self) or _line_lean_goal != 0.0
	var pv: Vector3 = player.planar_velocity() if player.has_method("planar_velocity") else Vector3.ZERO
	var fast_ram: bool = Vector2(pv.x, pv.z).length() >= 12.0
	if not (grapple_bump or fast_ram):
		return false
	_air_parry(true)
	return true


func on_struck(hit_kind: String, _part: String, result: Dictionary) -> void:
	if state == State.LUNGE and _vaulting and not _vault_parried and hit_kind in ["ram", "stomp", "slam"]:
		result["dealt"] = maxf(float(result.get("dealt", 0.0)), hp + 1.0)
		_air_parry(false)


func _air_parry(kill_now: bool) -> void:
	if _vault_parried or _dead:
		return
	_vault_parried = true
	air_parries += 1
	_vaulting = false
	_clear_telegraph()
	AttackBudget.release(self)
	var player = _real_player()
	if player != null and is_instance_valid(player):
		var v: Vector3 = player.planar_velocity() if player.has_method("planar_velocity") else Vector3.ZERO
		var fwd := Vector3(v.x, 0.0, v.z)
		if fwd.length() < 0.5 and player.has_method("ball_position"):
			fwd = _flat(player.ball_position() - global_position)
		if fwd.length() < 0.1:
			fwd = Vector3.FORWARD
		var step := maxf(get_physics_process_delta_time(), 1.0 / Engine.physics_ticks_per_second)
		if player.has_method("add_external_accel"):
			player.add_external_accel((fwd.normalized() * AIR_PARRY_KICK + Vector3.UP * 3.0) / step)
		if player.has_method("refresh_air"):
			player.refresh_air()
	if world_root != null and is_inside_tree():
		FxLibrary.burst(world_root, "brass_spark", global_position, 14)
		FxLibrary.burst(world_root, "spark_core", global_position, 10, Palette.SAND)
	if kill_now:
		take_damage(hp + 1.0)


func _keeps_charging() -> bool:
	return state == State.LUNGE


func hit_reach() -> float:
	return radius + 1.4


func _check_hit(lane: Node3D) -> void:
	if _landed:
		return
	var ball := _real_ball()
	var flat := Vector3(ball.x - global_position.x, 0.0, ball.z - global_position.z)
	if flat.length() > hit_reach() or not lane.contains(ball):
		return
	_landed = true
	landed_attack = "lunge"
	hit_player.emit(DAMAGE, lane.dir * SHOVE + Vector3.UP * 2.0)


func _end_attack(next: int) -> void:
	if _vaulting:
		_vault_cd = VAULT_COOLDOWN
	_gather = 0.0
	_low = 0.0
	if state == State.LUNGE:
		if _vaulting:
			vaults += 1
		else:
			lunges += 1
	_vaulting = false
	_vault_parried = false
	state = next
	_clock = 0.0
	_rest = REST * float(pressure.get("rest", 1.0))
	_clear_telegraph()
	AttackBudget.release(self)


func _move(delta: float, desired: Vector3) -> void:
	# Moving the hull submits its proxy immediately, including scheduled FAR steps.
	if lod_tier != LodTier.NEAR and desired != Vector3.ZERO and desired != _lod_steer and is_instance_valid(_mesh):
		var local := global_basis.transposed() * desired
		var yaw := atan2(-local.x, -local.z)
		if absf(angle_difference(_mesh.rotation.y, yaw)) > 0.005:
			_mesh.rotation.y = yaw
	super._move(delta, desired)


func proxy_transform() -> Transform3D:
	# ReactionPivot only animates up close. Leave its last bob and recoil there.
	return global_transform * _mesh.transform if is_instance_valid(_mesh) else global_transform


# The side it hops to is settled in the lean, before the turn in the air.
func _tell_body() -> void:
	if state == State.ASIDE and aside.phase == SideStep.Phase.LEAN:
		_hops_left = aside.way.dot(_mesh.global_basis.x) < 0.0
	var pose := aside.pose_name() if state == State.ASIDE else ("gather" if state == State.GATHER else "")
	_words.tell(get("machine"), pose, _hops_left and state == State.ASIDE)


func _pose() -> void:
	if _mesh == null:
		return
	var dt := get_physics_process_delta_time()
	var tele := telegraph() if state == State.WINDUP or state == State.LUNGE else null
	var face: Vector3 = _flat(_vault_to - global_position) if _vaulting and tele != null else (tele.dir if tele != null else _flat_to_ball())
	_tell_body()
	if state == State.ASIDE and aside.phase == SideStep.Phase.HOP:
		_mesh.rotation.y += aside.spin * TAU / SideStep.HOP_S * dt
	elif face.length_squared() > 0.0001:
		_mesh.rotation.y = lerp_angle(_mesh.rotation.y, atan2(-face.x, -face.z), 1.0 - exp(-14.0 * dt))
	_turn_rear(dt)
	if machine != null:
		_mesh.rotation.x = _vault_tilt()
		return
	var shift := Vector3.ZERO
	var pitch := 0.0
	var flare := 0.0
	if windup_pose_enabled and tele != null and not _dead and not is_queued_for_deletion():
		if _vaulting:
			if state == State.WINDUP:
				var t := smoothstep(0.0, 1.0, clampf(_clock / VAULT_WINDUP, 0.0, 1.0))
				shift = VAULT_COIL_SHIFT * t
				pitch = deg_to_rad(VAULT_COIL_PITCH) * t
				flare = deg_to_rad(40.0) * t
			elif state == State.LUNGE:
				var arc_t := clampf(_clock / VAULT_FLIGHT, 0.0, 1.0)
				shift = Vector3(0.0, 0.12 * sin(PI * arc_t), 0.0)
				pitch = lerpf(deg_to_rad(24.0), deg_to_rad(-28.0), arc_t)
				flare = deg_to_rad(20.0) * (1.0 - arc_t)
		elif state == State.WINDUP:
			var t := smoothstep(0.0, 1.0, clampf(_clock / wind_s, 0.0, 1.0))
			shift = (GATHER_SHIFT * _low).lerp(REAR_SHIFT, t)
			pitch = deg_to_rad(lerpf(GATHER_PITCH * _low, REAR_PITCH, t))
			flare = deg_to_rad(lerpf(GATHER_FLARE * _low, 32.0, t))
		elif state == State.LUNGE:
			var snap := smoothstep(0.0, 1.0, clampf(_clock / 0.08, 0.0, 1.0))
			shift = REAR_SHIFT.lerp(Vector3(0.0, -0.08, -0.25), snap)
			pitch = lerpf(deg_to_rad(REAR_PITCH), deg_to_rad(-12.0), snap)
			flare = deg_to_rad(32.0) * (1.0 - snap)
	var bank := 0.0
	if state == State.ASIDE and windup_pose_enabled and not _dead:
		var pose := _aside_pose()
		shift = pose.shift
		pitch = pose.pitch
		flare = pose.flare
		bank = pose.bank
	elif state == State.GATHER and windup_pose_enabled and not _dead:
		var t := smoothstep(0.0, 0.5, _clock / _gather)
		shift = GATHER_SHIFT * t
		pitch = deg_to_rad(GATHER_PITCH) * t
		flare = deg_to_rad(GATHER_FLARE) * t
	var ears := Transform3D.IDENTITY
	var hips := Transform3D.IDENTITY
	if _boots != null:
		var run := windup_pose_enabled and not _dead and (state == State.CHASE or state == State.CALL)
		var pull := flare / deg_to_rad(32.0)
		var trail := 1.0 - pull if state == State.LUNGE and windup_pose_enabled else 0.0
		_boots.pose(dt, global_position, run, pull, trail, EnemyMotion.motion_scale)
		shift += _boots.weight
		bank += _boots.bank
		ears = _boots.ears
		hips = _boots.hips
	if pitch == 0.0 and shift == Vector3.ZERO and flare == 0.0 and ears == Transform3D.IDENTITY and hips == Transform3D.IDENTITY:
		if _parts_off_rest:
			_parts_off_rest = false
			for part in _pose_parts.values():
				part.node.transform = part.rest
		return
	_parts_off_rest = true
	var body_pose := Transform3D(Basis(Vector3.BACK, bank) * Basis(Vector3.RIGHT, pitch) * hips.basis, shift + hips.origin)
	for part_name in _pose_parts:
		var part: Dictionary = _pose_parts[part_name]
		var node: Node3D = part.node
		var rest: Transform3D = part.rest
		match part_name:
			"ChaserBody":
				node.transform = body_pose * rest
			"ChaserFin":
				node.transform = body_pose * rest * ears * Transform3D(Basis(Vector3.RIGHT, flare), Vector3.ZERO)
			_:
				node.transform = _boots.shoulders * rest if _boots != null else rest


# Its back is solid for the ball. On its own way it is no part of the body: to test it
# against the park in every step is dear. Only out of iron it comes whole.
func _slide_body() -> void:
	if _fresh_near or iron_exit.inside:
		super()
		return
	for owner_id in _rear:
		shape_owner_set_disabled(owner_id, true)
	super()
	for owner_id in _rear:
		shape_owner_set_disabled(owner_id, false)


# The body never turns, only its picture does. The solid at its back goes after the picture and waits for the ball. Out
# of the ball's reach it follows in few, big steps, because a crowd turns all the time.
func _turn_rear(dt: float) -> void:
	var off := angle_difference(_rear_yaw, _mesh.rotation.y)
	if absf(off) < REAR_STEP:
		return
	var ball := _real_ball()
	if global_position.distance_squared_to(ball) > REAR_NEAR * REAR_NEAR:
		if absf(off) < REAR_STEP_FAR:
			return
	else:
		off = clampf(off, -REAR_TURN * dt, REAR_TURN * dt)
	if Footprint.swing_to(self, kind, half_height / body_size, _rear, _rear_yaw + off, ball, Tuning.RADIUS):
		_rear_yaw += off


# A vaulting machine goes up nose first and comes down nose first.
func _vault_tilt() -> float:
	if not (_vaulting and state == State.LUNGE) or _dead:
		return 0.0
	return lerpf(deg_to_rad(24.0), deg_to_rad(-28.0), clampf(_clock / VAULT_FLIGHT, 0.0, 1.0))


func _dangle(delta: float) -> void:
	if _mesh == null:
		return
	_words.tell(get("machine"), "hang")
	var face := global_basis.transposed() * _flat_to_ball()
	if face.length_squared() > 0.0001:
		_mesh.rotation.y = lerp_angle(_mesh.rotation.y, atan2(-face.x, -face.z), 1.0 - exp(-6.0 * delta))
	if _boots != null:
		_boots.kick(delta, EnemyMotion.motion_scale)


# The head tilts to the side it will jump to and one leg takes the weight. In
# the air it turns once round. After that it sways, and stays low on its back foot.
func _aside_pose() -> Dictionary:
	var u := aside.share()
	var beside := aside.way.dot(_mesh.global_basis.x)
	match aside.phase:
		SideStep.Phase.LEAN:
			var t := smoothstep(0.0, 0.7, u)
			return {"shift": Vector3(0.45 * beside, -0.38, 0.0) * t, "pitch": deg_to_rad(-8.0) * t, "flare": deg_to_rad(36.0) * t,
				"bank": deg_to_rad(-34.0) * beside * t}
		SideStep.Phase.HOP:
			return {"shift": Vector3(0.0, 0.25 * sin(PI * u), 0.0), "pitch": deg_to_rad(-14.0), "flare": deg_to_rad(20.0), "bank": 0.0}
		_:
			var sway := sin(TAU * 2.0 * u) * (1.0 - u)
			var low := aside.crouch()
			return {"shift": Vector3(0.22 * sway, -0.1 * low, 0.3 * low), "pitch": deg_to_rad(22.0) * low,
				"flare": deg_to_rad(28.0) * low, "bank": deg_to_rad(26.0) * sway}


func cue_state() -> String:
	if not body_cue_enabled or _dead:
		return ""
	if state == State.WINDUP:
		return "will_break"
	if _interrupted_left > 0.0:
		return "interrupted"
	return ""


func _show_interrupted() -> void:
	if not body_cue_enabled:
		return
	_interrupted_left = INTERRUPT_SHOWN
	react("launch", _knock)


func _cue_step(delta: float) -> void:
	_cue_advance(delta)
	_paint_cue()


func _cue_advance(delta: float) -> void:
	_interrupted_left = maxf(0.0, _interrupted_left - delta)
	_cue_clock += delta


func _paint_cue() -> void:
	if _flash > 0.0 or machine != null:
		return
	var row := cue_state()
	if row == "":
		if _cue_painted:
			_cue_painted = false
			_apply_rest_look()
		return
	_cue_painted = true
	var emit_c := EventKinds.state_color(row)
	var swing := 1.0
	if String(EventKinds.state_row(row).get("motion", "none")) == "pulse":
		swing += PULSE_DEPTH * sin(TAU * PULSE_HZ * _cue_clock)
	var energy := FlashGuard.spike(PLATE_GLOW_LIVE, PLATE_GLOW_LIVE * swing)
	_push_instance_shader(Color(1.0, 1.0, 0.85), 0.0, emit_c, energy)
	if _material != null:
		if not _material.emission_enabled:
			_material.emission_enabled = true
		if _material.emission != emit_c:
			_material.emission = emit_c
		if not is_equal_approx(_material.emission_energy_multiplier, energy):
			_material.emission_energy_multiplier = energy


func _apply_rest_look() -> void:
	super()
	_paint_cue()
