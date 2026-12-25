extends "res://src/combat/enemy.gd"

const TelegraphRecord := preload("res://src/combat/telegraph_record.gd")
const EnemyBase := preload("res://src/combat/enemy.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const OnTheHook := preload("res://src/combat/on_the_hook.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const WaitingPlaces := preload("res://src/combat/waiting_places.gd")
const BodyWords := preload("res://src/combat/body_words.gd")
const SideStep := preload("res://src/combat/side_step.gd")
const WayRound := preload("res://src/combat/way_round.gd")
const PackMind := preload("res://src/combat/pack_mind.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const HordeSkin := preload("res://src/combat/horde_skin.gd")
const PackRat := preload("res://src/combat/pack_rat.gd")
const RatStride := preload("res://src/combat/rat_stride.gd")
const EnemyModelKit := preload("res://src/combat/enemy_model_kit.gd")
const Tuning := preload("res://src/movement/tuning.gd")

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
const LUNGE_TIME := 0.34
const LUNGE_LENGTH := 11.0
const LUNGE_PAST := 1.0
# What a lunge leaves between itself and the ball: a hand's breadth.
const LUNGE_CLEAR := 0.1
# A lunge that landed on a stopped ball springs back this far off it, out of the way the next push sends it.
const RECOIL_CLEAR := 1.6
const RECOIL_SPEED := 8.0
const LUNGE_WIDTH := 2.8
# A ball that has rolled this far within reach, was never going to be where a lunge gets to, and has
# turned this far round one way, circles it. A slow ball rolling straight on can have the machine
# beside it for longer than that, but it does not turn.
const CIRCLED_M := LUNGE_RANGE * 2.5
const CIRCLED_TURN := PI * 0.75
# How much of its reach it uses then: a ball too fast to be led within it is struck at all the same.
const CIRCLED_REACH := 0.95
const RECOVER := TelegraphRecord.RECOVERY
const REST := 0.8
const DAMAGE := 9.0
const SHOVE := 6.0
# A lunge is timed for the pace the ball had when the mark appeared. One that has gained this much since, as with a
# boost, is through before the blow. The chaser pulls up this far off it, so that everybody sees it was too late, and
# runs on behind the ball. One that boosts into it rams it.
const QUICKER := 6.0
const LATE_CLEAR := 1.0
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

var pressure := {}
signal pressure_cue(cue: String, at: Vector3, seconds_until: float)
const LUNGE_SPEED := LUNGE_LENGTH / LUNGE_TIME
# It plans to be this near to the place where it meets the ball.
const CORNER_REACH := LUNGE_RANGE * 0.8
const FLANK_AHEAD_S := 1.6
const FLANK_SIDE := 5.0
const FLANK_CALL_S := 1.1
# Where a chaser waits its turn on a slow ball: far enough out that its lunge is
# seen coming.
const WAIT_RING := 5.5
# How far outside the way out a chaser walks as it leaves from under the ball.
const UNDER_MARGIN := PI / 9.0

var state := State.CHASE:
	set(v):
		if state != v:
			state = v
			soa_dirty = true
			way_round.stop()
			if v == State.CHASE:
				_circled = 0.0
				_turned = 0.0
				_ball_way = Vector3.ZERO
var lunges := 0
var vaults := 0
var air_parries := 0
var landed_attack := ""
var run_speed := SPEED
var _age := 0.0

var _clock := 0.0
var _rest := 0.0
var _vault_cd := 0.0
var _landed := false
var _circled := 0.0
var _turned := 0.0
var _ball_way := Vector3.ZERO
# This lunge was aimed at a stopped ball: a short lane, and it springs back off the ball after.
var _halts := false
# The ball's pace when the mark appeared, and whether it has got away from it since.
var read_pace := 0.0
var _quickened := false
var _vaulting := false
var _vault_from := Vector3.ZERO
var _vault_to := Vector3.ZERO
var _vault_launch := Vector3.ZERO
var _vault_parried := false
var _mesh: Node3D
var windup_pose_enabled := true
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
var way_round := WayRound.new()
var _words := BodyWords.new()
var _hops_left := false
var attack_range := LUNGE_RANGE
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
	_vault_cd = 0.0
	_landed = false
	_circled = 0.0
	_turned = 0.0
	_vaulting = false
	_vault_parried = false
	_interrupted_left = 0.0
	aside.reset()
	way_round.stop()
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
	_vault_cd = 0.0
	_landed = false
	_circled = 0.0
	_turned = 0.0
	_vaulting = false
	_vault_parried = false
	_interrupted_left = 0.0
	aside.reset()
	way_round.stop()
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


func _round_pace() -> float:
	return _pace() if state == State.CHASE and is_on_floor() else 0.0


func state_name() -> String:
	return ["chase", "windup", "lunge", "recover", "call", "aside", "gather"][state]


func knockdown(seconds: float, direction := Vector3.UP, force := 14.0) -> void:
	if _dead:
		return
	AttackBudget.withdraw(self)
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
	if state == State.CHASE and lod_tier == LodTier.NEAR and is_on_floor() and _knocked_speed() < 1.0 and not is_rallying() and aside.watches(self, target, radius):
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
			_watch_circling(step_dt, to_ball)
			# Flanking and cutting ahead are for a ball that is going somewhere.
			var slow := LandingBook.slow()
			var lead := 0.0 if slow else PackPressure.lead_now(pressure, target)
			var cuts := lead <= 0.0 and lod_tier == LodTier.NEAR and cuts_corners()
			if cuts:
				lead = 1.0
			if pressure.get("flanker", false) and not slow:
				_flank(step_dt, to_ball)
			elif lead > 0.0:
				_lead_chase(step_dt, to_ball, lead, CORNER_REACH / LUNGE_SPEED + aside.gather + WINDUP if cuts else 0.0)
			else:
				var ball_sq := to_ball.length_squared()
				var desired := _approach(to_ball, slow)
				if lod_tier == LodTier.NEAR:
					desired = way_round.steer(self, desired, LandingBook.side_from(global_position, _spin()), step_dt)
				_move(step_dt, desired)
				# A stopped ball's hits are paced by their bookings, so the rest after
				# an attack runs inside the next one's warning.
				var ready := _rest <= 0.0 or LandingBook.stopped()
				var aim := _strike_aim(aside.gather)
				# A vault takes longer to arrive, so a booking made for a lunge stays a lunge.
				if ready and _wants_vault(to_ball) and not LandingBook.too_late(self, aside.gather + VAULT_WINDUP + VAULT_FLIGHT):
					if AttackBudget.ask(self, aside.gather + VAULT_WINDUP + VAULT_FLIGHT):
						_strike(aim, true)
				elif ready and aim.length_squared() < LUNGE_RANGE * LUNGE_RANGE and (lod_tier != LodTier.NEAR or is_on_floor()) and _knocked_speed() < 1.0:
					if AttackBudget.ask(self, _lunge_lead(aim)):
						_strike(aim, false)
				elif LandingBook.entry_of(self).is_empty() or aim.length_squared() >= LUNGE_RANGE * LUNGE_RANGE:
					# A booked attacker a bump has lifted off the floor keeps its booking.
					AttackBudget.withdraw(self)
		State.CALL:
			_move(step_dt, _toward(_flat(_flank_point() - global_position)))
			if _knocked_speed() >= INTERRUPT:
				_end_attack(State.RECOVER)
			elif _clock >= PackPressure.PRESSURE_CUE_S:
				if (lod_tier != LodTier.NEAR or is_on_floor()) and _knocked_speed() < 1.0:
					_strike(_led_aim(1.0), false)
				else:
					_end_attack(State.RECOVER)
		State.GATHER:
			_step_gather(step_dt)
		State.WINDUP:
			_move(step_dt, Vector3.ZERO)
			var tele := telegraph()
			if not _vaulting:
				_heed_pace(tele)
			var dur := VAULT_WINDUP if _vaulting else WINDUP
			if tele != null:
				tele.set_progress(_clock / dur)
			if _knocked_speed() >= INTERRUPT or tele == null:
				if _knocked_speed() >= INTERRUPT and tele != null:
					_show_interrupted()
				_end_attack(State.RECOVER)
			elif _clock >= dur:
				state = State.LUNGE
				_clock = 0.0
				PackMind.struck(self, int(get_meta(AttackBudget.PACK_META, -1)), target)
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
				_heed_pace(tele)
				_move(step_dt, tele.dir * _pace_short_of_ball(step_dt, tele.dir, LUNGE_LENGTH / LUNGE_TIME))
				var along: float = (global_position - tele.center).dot(tele.dir)
				tele.run_body(along, hit_reach())
				_check_hit(tele)
				if _clock >= LUNGE_TIME or along >= tele.length or (_halts and _landed):
					_end_attack(State.RECOVER)
		State.RECOVER:
			_move(step_dt, _recoil())
			if _clock >= RECOVER:
				state = State.CHASE
				_clock = 0.0
	if lod_tier == LodTier.NEAR:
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
	if not _lod_horde_active or desired == Vector3.ZERO:
		return desired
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


# `strikes_after` is what it needs between standing in its place and landing the blow.
func _lead_chase(delta: float, to_ball: Vector3, lead: float, strikes_after := 0.0) -> void:
	var own := _to_place()
	_move(delta, _give_room(own) if own != Vector3.INF else _pack_approach(_give_room(
		WaitingPlaces.spread(self, _toward(_intercept(lead, strikes_after)), _pace()))))
	if lod_tier != LodTier.NEAR:
		AttackBudget.withdraw(self)
		return
	if _rest <= 0.0 and _wants_vault(to_ball):
		if AttackBudget.ask(self, aside.gather + VAULT_WINDUP + VAULT_FLIGHT):
			_strike(to_ball, true)
		return
	var aim := _strike_aim(aside.gather)
	if _rest <= 0.0 and aim.length() < LUNGE_RANGE and is_on_floor() and _knocked_speed() < 1.0:
		if AttackBudget.ask(self, _lunge_lead(aim)):
			_strike(aim, false)
	else:
		AttackBudget.withdraw(self)


func _flank(delta: float, to_ball: Vector3) -> void:
	var own := _to_place()
	_move(delta, _give_room(own if own != Vector3.INF else
		WaitingPlaces.spread(self, _toward(_flat(_flank_point() - global_position)), _pace())))
	var ahead := _flat(PackPressure.predict(target, FLANK_CALL_S) - global_position)
	var coming: bool = target.planar_velocity().dot(-to_ball) > 0.0
	if _rest <= 0.0 and ahead.length() < LUNGE_RANGE and coming and is_on_floor() and _knocked_speed() < 1.0:
		if AttackBudget.ask(self, PackPressure.PRESSURE_CUE_S + _lunge_lead(ahead)):
			state = State.CALL
			_clock = 0.0
			pressure_cue.emit("flank_call", global_position, PackPressure.PRESSURE_CUE_S + WINDUP)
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


func _lunge_lead(to_ball: Vector3) -> float:
	return aside.gather + WINDUP + maxf(0.0, to_ball.length() - hit_reach()) / LUNGE_SPEED


# Which way round it goes, the ball as well as a wall.
func _spin() -> float:
	return 1.0 if _unit_serial % 2 == 0 else -1.0


# Close to the waiting ring and go round it, leaving the way out open.
func _circle(to_ball: Vector3) -> Vector3:
	var far := to_ball.length()
	var spin := _spin()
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


func strike_point() -> Vector3:
	return global_position + _strike_aim(aside.gather)


# Where to lunge at if the wind-up begins `before` seconds from now. One of a pack aims at where
# the ball will be, so rolling straight on is not a way out. Nor is crawling, whoever comes.
func _strike_aim(before: float) -> Vector3:
	if circled():
		return _led_aim(PackPressure.lead_now(pressure, target), before).limit_length(LUNGE_RANGE * CIRCLED_REACH)
	return _full_aim(before)


# Whether it now strikes at the ball itself, having waited long enough for one that only circles it.
func circled() -> bool:
	return _circled >= CIRCLED_M and absf(_turned) >= CIRCLED_TURN


func _full_aim(before: float) -> Vector3:
	var crawls: bool = LandingBook.slow() or target.planar_velocity().length() < LandingBook.SLOW_SPEED
	return _led_aim(1.0 if crawls or _in_pack() else PackPressure.lead_now(pressure, target), before)


# Round a ball that circles it, it would wait for ever. It strikes at the ball itself then, which
# takes it out onto the ball's way.
func _watch_circling(step_dt: float, to_ball: Vector3) -> void:
	var reach := LUNGE_RANGE * LUNGE_RANGE
	if to_ball.length_squared() >= reach or _full_aim(aside.gather).length_squared() < reach:
		_circled = 0.0
		_turned = 0.0
	else:
		var way: Vector3 = target.planar_velocity()
		_circled += way.length() * step_dt
		if not way.is_zero_approx() and not _ball_way.is_zero_approx():
			_turned += _ball_way.signed_angle_to(way, Vector3.UP)
	_ball_way = target.planar_velocity()


func _in_pack() -> bool:
	return int(get_meta(AttackBudget.PACK_META, -1)) >= 0


# Whether it runs to where the ball is going instead of after it.
func cuts_corners() -> bool:
	return PackMind.cuts_corner(self, int(get_meta(AttackBudget.PACK_META, -1)), target)


func strikes_in() -> float:
	if state == State.GATHER:
		return aside.gather - _clock + WINDUP
	return maxf(0.0, WINDUP - _clock) if state == State.WINDUP else 0.0


# Whoever means to jump out of the ball's way will not strike at it.
func ready_to_strike(soon := 0.0) -> bool:
	return state == State.CHASE and _rest <= soon and _knocked_speed() < 1.0 and is_on_floor() and not aside.means_to(self, target, radius)


func _led_aim(lead: float, before := 0.0) -> Vector3:
	var now := _ball()
	var t := before + WINDUP + _flat(now - global_position).length() / LUNGE_SPEED
	var at := PackPressure.predict(target, t)
	t = before + WINDUP + _flat(at - global_position).length() / LUNGE_SPEED
	at = PackPressure.predict(target, t)
	return _flat(now.lerp(at, lead) - global_position)


func _intercept(lead: float, strikes_after := 0.0) -> Vector3:
	var steps := 5 if (_lod_horde_active and _lod_horde_rank >= 4) else 10
	var max_t := clampf(PackPressure.MAX_LEAD_S * lead, 0.0, PackPressure.MAX_LEAD_S)
	var ball_at := _ball()
	var ball_v: Vector3 = target.planar_velocity()
	var pace := _pace()
	var my_pos := global_position
	var reach := CORNER_REACH
	var w := PackPressure.turn_rate()
	var straight := absf(w) < 0.05
	var best: Vector3 = ball_at + ball_v * max_t if straight else PackPressure.predict_from(ball_at, ball_v, max_t)
	var dt_step := max_t / float(steps)
	for i in range(steps + 1):
		var t := dt_step * float(i)
		var at: Vector3 = ball_at + ball_v * t if straight else PackPressure.predict_from(ball_at, ball_v, t)
		var dx := at.x - my_pos.x
		var dz := at.z - my_pos.z
		var limit := reach + pace * (t - strikes_after)
		if limit < 0.0:
			continue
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
	if target == null or _vault_cd > 0.0 or not is_on_floor() or _knocked_speed() >= 1.0:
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
	elif _clock >= aside.gather:
		_low = 1.0
		var aim := _strike_aim(0.0)
		PackMind.aimed(self, int(get_meta(AttackBudget.PACK_META, -1)), target,
			VAULT_WINDUP + VAULT_FLIGHT if _vaulting else _lunge_lead(aim) - aside.gather)
		if _vaulting:
			_begin_vault()
		elif aim.length() < LUNGE_RANGE:
			_begin_windup(aim)
		else:
			_end_attack(State.CHASE)


# It gathers itself before every attack, so the one whose turn it is stands out from the rest.
func _strike(aim: Vector3, vaults: bool) -> void:
	if aside.gather > 0.0:
		state = State.GATHER
		cancel_rally()
		_vaulting = vaults
		_clock = 0.0
	elif vaults:
		_begin_vault()
	else:
		_begin_windup(aim)


# The body does not see the ball, so a lunge that ran on into it would drag it along. It stops a
# hand short of where the ball will be, and only the hit's push moves the ball.
func _pace_short_of_ball(step_dt: float, way: Vector3, pace: float) -> float:
	var player = _real_player()
	var to := _real_ball() - global_position
	if player != null and player.has_method("planar_velocity"):
		to += player.planar_velocity() * step_dt
	var reach := radius + Tuning.RADIUS + (LATE_CLEAR if _quickened else LUNGE_CLEAR)
	if absf(to.y) >= reach:
		return pace
	to.y = 0.0
	var along := to.dot(way)
	var aside := (to - way * along).length_squared()
	if along <= 0.0 or aside >= reach * reach:
		return pace
	return clampf((along - sqrt(reach * reach - aside)) / step_dt, 0.0, pace)


func _recoil() -> Vector3:
	if not (_halts and _landed) or is_knocked_down() or _knocked_speed() >= 1.0:
		return Vector3.ZERO
	var to_ball := _real_ball() - global_position
	to_ball.y = 0.0
	var clear := radius + Tuning.RADIUS + RECOIL_CLEAR
	# Never back to a place in the way out the pack leaves open.
	if to_ball.length() >= clear or LandingBook.in_exit(_real_ball() - to_ball.normalized() * clear):
		return Vector3.ZERO
	return -to_ball.normalized() * RECOIL_SPEED


func _begin_windup(to_ball: Vector3) -> void:
	state = State.WINDUP
	_vaulting = false
	_vault_parried = false
	_clock = 0.0
	_landed = false
	read_pace = _ball_pace()
	_quickened = false
	# At a stopped ball the warning ends just past it, so the body stays on its own side and out
	# of the way the pack leaves open.
	_halts = LandingBook.stopped()
	var length := minf(to_ball.length() + LUNGE_PAST, LUNGE_LENGTH) if _halts else LUNGE_LENGTH
	_commit_lane(Threat.Type.LANE, global_position, to_ball, length, LUNGE_WIDTH, 3.5, WINDUP).run_body(0.0, hit_reach())


func _begin_vault() -> void:
	state = State.WINDUP
	_vaulting = true
	_vault_parried = false
	_clock = 0.0
	_landed = false
	var ball := _ball()
	var pv: Vector3 = target.planar_velocity() if target != null and target.has_method("planar_velocity") else Vector3.ZERO
	var aim := ball
	if Vector2(pv.x, pv.z).length() < VAULT_SLOW_CAP:
		var offset := _flat((ball + pv * VAULT_SLOW_LEAD_S) - global_position)
		if offset.length() > VAULT_RANGE:
			offset = offset.normalized() * VAULT_RANGE
		aim = Vector3(global_position.x + offset.x, ball.y, global_position.z + offset.z)
	var land_y: float = Telegraph.ground_under(terrain, aim) if terrain != null else aim.y
	_vault_from = global_position
	_vault_to = Vector3(aim.x, land_y + half_height, aim.z)
	var landing := Vector3(aim.x, land_y, aim.z)
	_vault_launch = (_vault_to - _vault_from) / VAULT_FLIGHT
	_vault_launch.y += 0.5 * GRAVITY * VAULT_FLIGHT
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
	move_and_slide()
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


func called_off() -> bool:
	return _quickened and not _vaulting and (state == State.WINDUP or state == State.LUNGE)


# A ball that has sped up since the warning is through before the lunge. The red goes at once: it cannot hurt any more.
func _heed_pace(mark: Node3D) -> void:
	if _quickened or _ball_pace() < read_pace + QUICKER:
		return
	_quickened = true
	if mark != null:
		mark.call_off()


func _ball_pace() -> float:
	return target.planar_velocity().length() if target != null and target.has_method("planar_velocity") else 0.0


func _real_player():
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
	if state == State.GATHER and hit_kind in ["ram", "stomp", "slam"]:
		if _in_pack():
			PackMind.stopped(self, int(get_meta(AttackBudget.PACK_META)))
		_end_attack(State.RECOVER)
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
		var step := maxf(get_physics_process_delta_time(), 1.0 / 90.0)
		if player.has_method("add_external_accel"):
			player.add_external_accel((fwd.normalized() * AIR_PARRY_KICK + Vector3.UP * 3.0) / step)
		if player.has_method("refresh_air"):
			player.refresh_air()
	if world_root != null and is_inside_tree():
		FxLibrary.burst(world_root, "brass_spark", global_position, 14)
		FxLibrary.burst(world_root, "spark_core", global_position, 10, Palette.SAND)
	if kill_now:
		take_damage(hp + 1.0)


func hit_reach() -> float:
	return radius + 1.4


func _check_hit(lane: Node3D) -> void:
	if _landed or _quickened:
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
			var t := smoothstep(0.0, 1.0, clampf(_clock / WINDUP, 0.0, 1.0))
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
		var t := smoothstep(0.0, 0.5, _clock / maxf(aside.gather, 0.01))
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
