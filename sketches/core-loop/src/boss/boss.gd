extends Node

const PictureLayers := preload("res://src/core/picture_layers.gd")
const DamageRule := preload("res://src/core/damage_rule.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const HotFloor := preload("res://src/combat/hot_floor.gd")
const BigBlow := preload("res://src/boss/big_blow.gd")
const OpeningBeat := preload("res://src/boss/opening_beat.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Arena := preload("res://src/boss/arena.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const SafeReturn := preload("res://src/boss/safe_return.gd")
const Requisition := preload("res://src/boss/requisition.gd")
const Target := preload("res://src/boss/boss_target.gd")
const BankFlood := preload("res://src/boss/bank_flood.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const NextBlow := preload("res://src/boss/next_blow.gd")
const CHARGE_REACH := 1.5
# His bow at the wall jolts a ball off the top of the bank. The mark lies up to there.
const LIP_REACH := 2.5
const SHOULDER := 0.5
const DODGE_M := 2.0
const CREEP := 5.0
const NEW_PUSH := 0.35
const FLEE_LEAD := 3.0
const CHARGE_RIM_CLEAR := 1.0
const CHARGE_MIN_LANE := 4.0
const PICKUP_HULL_MARGIN := 0.25
const PICKUP_PATH := "res://assets/models/bosses/boss_pickup.glb"
const CodexEntries := preload("res://src/boss/codex_entries.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const BossModel := preload("res://src/boss/boss_model.gd")
const Field := preload("res://src/build/scrap_field.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const PackPressure := preload("res://src/combat/pack_pressure.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const Worlds := preload("res://src/core/worlds.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const EnemyBossCraft := preload("res://src/presentation/craft/enemy_boss_craft.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")

enum { IDLE, FIGHT, EJECT, DEFEATED }
const STATE_NAMES := ["idle", "fight", "eject", "defeated"]
const CHASE_PHASE := 4
const CHASE_NAME := "chase"
const RESCUE_DEPTH := 10.0
const RESCUE_CLEAR := 14.0
const LOAD_CLEAR := 5.0
const SCOOTER_CLEAR := 5.0
const PLATE_SHORT := Color("9fb0bf")
static var _pickup_materials := {}
static var _pickup_mesh: Mesh

const Works := preload("res://src/boss/brindle_works.gd")
const Backout := preload("res://src/boss/brindle_backout.gd")
const ScooterRush := preload("res://src/boss/scooter_rush.gd")
const ScooterRoute := preload("res://src/boss/scooter_route.gd")
const Toss := preload("res://src/boss/crate_toss.gd")
const CRATE_DECK := Vector3(0.0, 6.2, -3.0)
const CRATE_CLEAR := 11.0
const CRATE_FIRST := 3.5
const CRATE_SCRAP := 3
const OUTER_RING := 1
# How often he looks which wheel to show, how far apart the way to it is tested, and how much nearer another one must be.
const WHEEL_LOOK_S := 0.05
const WHEEL_STEP := 1.0
const WHEEL_NEARER := 2.0
const SIGN_LIFT_M := 2.0
# So long a wheel stays marked before he pours again: the roll from a stand in the middle of the bowl to a wheel. The iron
# waits for the way and not the other way round, so nobody is shut in.
const WAY_OUT_S := 4.5
# A crate comes down so long before a ring burns, or after it: who runs from the one still has time for the other.
const CRATE_BEFORE_IRON_S := 1.5
const CASE_PILES := 7
var works: Works
var _backout := Backout.new()
var ctx
# Its helpers pay an upgrade only when the player had a hand in their fall.
var grows_by_hand := true
var state := IDLE
var phase := 0
var hp := Rules.MAX_HP
var max_hp := Rules.MAX_HP
var clock := 0.0
var phase_clock := 0.0
var arena
var ship
var scooter
var _scooter_anim: AnimationPlayer
var hazards: Array = []
var stuns := 0
# From here on a ram counts while he is open.
var _ram_from := INF
# He runs this many times more before the wall burns again.
var _runs_before_fire := 0
var clashes := 0
var catches := 0

var _delta := 1.0 / 90.0
var _next_attack := 0.0
var _unasked := 0.0
var _last_open := -INF
var _rebuffed_at := -INF
var _opening := OpeningBeat.new()
var _big_blow := BigBlow.new()
var _crane_turn := 0
var _braked_until := 0.0
var _breath_until := 0.0
var _wave: Requisition.FurnacePressure.Wave
var _combo_left := -1
var _cranes: Array = [{}, {}]
var _pickups: Array = []
var _claims := {}
var _slag_turn := 0
var _outer_last := false
const CHARGE_REST := "rest"
const CHARGE_BRACE := "brace"
const CHARGE_RUN := "run"
const CHARGE_RECOVER := "recover"
const CHARGE_STUN := "stun"
const CHARGE_HOOK := "hook"
# How long the two gates after the win wait for the ball. Then the win goes on and the first part is given, as when no gate is taken.
const CHOICE_LIMIT_S := 45.0
var _charge := {}
var _hook_token := 0
var _slag := HotFloor.new()
var _eject := {}
var _rush := ScooterRush.new()
var _rush_ghost := false
# One of his blows sent the ball rolling and the player has done nothing since.
var _knocked := false
var _push_then := Vector3.ZERO
var _route := ScooterRoute.new()
var _ship_angle := 0.0
var _crest: Node3D
var _ghost_until := -1.0
var _posture := BossPosture.new(Rules.POSTURE)
var _phases: FightPhases
var _reprise := {}
var _wheel: Node3D
var _wheel_look := -INF
var _wheel_from := INF
var _reel_hits := 0
var _reel_last := -INF
var _preview: Node3D
var _reprise_preview: Node3D
var _hit_at := -INF
var _last_commit_at := -INF
var _was_reeling := false
var _reel_plant := ""
var brindle_cobalt_offers: Array = []
var brindle_cobalt_picked := ""
var _cobalt_gates: Node3D = null
var _choice_s := 0.0
# Since the last crash a ram has stopped him once, so his bow is set against the next. On his last plate it always is.
var bow_set := false
# The first of his two last crashes is behind him.
var came_back := false
var _prepared_ship: Requisition
var _arrival_frame := -1
var _samples: Node3D
var _surfaces: Array[Node] = []


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	name = "Boss"
	if "boss" in ctx:
		ctx.boss = self
	else:
		ctx.set_meta("boss", self)
	if ctx.codex != null and ctx.codex.has_method("declare"):
		for entry in CodexEntries.all():
			var declared: Dictionary = entry.duplicate()
			declared["category"] = CodexEntries.CATEGORY
			ctx.codex.declare(declared)
	ctx.events.stage_entered.connect(func(stage: int, _retry: bool):
		exit_arena()
		_schedule_arena(stage)
		_sync_crest())
	ctx.events.run_started.connect(func(_class_id: String):
		exit_arena()
		_sync_crest())
	ctx.events.flow_changed.connect(_on_flow_changed)
	ctx.events.enemy_struck.connect(_on_enemy_struck)
	ctx.events.enemy_killed.connect(_on_enemy_killed)
	ctx.events.shot_fired.connect(func(_tool: String, from: Vector3, to: Vector3): _at_admiral(from, to))
	set_process(false)
	# The module can be loaded by the first stage_entered signal itself.
	if not AppShell.headless() and ctx.run.stage > 0:
		_schedule_arena(ctx.run.stage)


func _schedule_arena(stage: int) -> void:
	set_process(false)
	if AppShell.headless() or not ctx.stages.is_world_last(stage):
		_drop_preparation()
	if AppShell.headless() or ctx.stages.BOSS == "":
		return
	var row: Dictionary = ctx.flow.boss_row(ctx.stages.world_of(stage))
	if row.get("built", false) and row.get("script", "") == ctx.flow.SCENE_BOSS:
		if _pickup_mesh == null and ResourceLoader.exists(PICKUP_PATH):
			BackgroundLoads.claim(_claims, PICKUP_PATH)
		# The crest changes stage in physics, before this frame's _process.
		_arrival_frame = Engine.get_frames_drawn()
		set_process(true)


func _exit_tree() -> void:
	_drop_preparation()
	BackgroundLoads.drop_claims(_claims)


func _drop_preparation() -> void:
	set_process(false)
	if is_instance_valid(_prepared_ship):
		_prepared_ship.free()
		_prepared_ship = null
	_surfaces.clear()
	if _samples != null:
		_samples.queue_free()
		_samples = null


func _process(_delta: float) -> void:
	if active() or not ctx.flow.in_stage() or ctx.flow.calm() or Engine.get_frames_drawn() == _arrival_frame:
		return
	# A short run through the Flume may end before the last ship sample.
	if _pickup_mesh == null and BackgroundLoads.status(PICKUP_PATH) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		ensure_pickup_assets()
		return
	if ctx.stages.is_world_last(ctx.run.stage):
		prepare_arena_frame()
	elif Requisition.warm(true) and _pickup_mesh != null:
		# Prepare individual meshes here. Assembly waits for the last park.
		set_process(false)


func prepare_arena_frame() -> void:
	if _prepared_ship == null:
		var started := Time.get_ticks_usec()
		for i in 12:
			if Arena.warm_ahead():
				_prepared_ship = Requisition.new()
				break
			if Time.get_ticks_usec() - started >= 2000:
				return
		if _prepared_ship == null:
			return
	if _samples == null:
		if not _prepared_ship.prepare_geometry_step(self):
			return
		_surfaces = Arena.prepared_geometry()
		_surfaces.append_array(_prepared_ship.find_children("*", "GeometryInstance3D", true, false))
		_surfaces.append_array(Requisition.scooter_geometry())
		_samples = Node3D.new()
		_samples.name = "ArenaSurfaceSamples"
		add_child(_samples)
		return
	# Only render resources go into the live park. Keep collision bodies,
	# combat groups and the arena's event bindings off the tree until entry.
	for i in 12:
		if _surfaces.is_empty():
			if _pickup_mesh != null:
				set_process(false)
			return
		var source := _surfaces.pop_back() as GeometryInstance3D
		if source is MeshInstance3D and source.mesh != null:
			var sample := MeshInstance3D.new()
			PictureLayers.put(sample, 0)
			sample.mesh = source.mesh
			sample.material_override = source.material_override
			sample.material_overlay = source.material_overlay
			for slot in source.get_surface_override_material_count():
				sample.set_surface_override_material(slot, source.get_surface_override_material(slot))
			_samples.add_child(sample)
		elif source is MultiMeshInstance3D and source.multimesh != null:
			var batch := MultiMeshInstance3D.new()
			PictureLayers.put(batch, 0)
			batch.multimesh = source.multimesh
			batch.material_override = source.material_override
			_samples.add_child(batch)


func state_name() -> String:
	return STATE_NAMES[state]


func active() -> bool:
	return state == FIGHT or state == EJECT


func enter_arena(entry_velocity: Vector3) -> void:
	exit_arena()
	arena = Arena.take_ahead()
	arena.position = Arena.place_ahead(ctx.terrain, ctx.run.stage)
	ctx.root.add_child(arena)
	ship = _prepared_ship if _prepared_ship != null else Requisition.new()
	_prepared_ship = null
	_drop_preparation()
	arena.add_child(ship)
	# Register the solids in their starting pose, including on retry.
	_ship_angle = deg_to_rad(Arena.ENTRY_ANGLE) + PI
	_move_ship_on_circle(0.0)
	ship.build(self)
	works = Works.new()
	works.build(arena, ship, ctx, FxLibrary.burst)
	works.struck.connect(_machine_hit)
	ctx.camera.set_contact_subject(ship)
	state = FIGHT
	_posture = BossPosture.new(Rules.POSTURE)
	_phases = FightPhases.boss("brindle", ctx.events)
	hp = Rules.MAX_HP
	max_hp = Rules.MAX_HP
	clock = 0.0
	stuns = 0
	clashes = 0
	catches = 0
	_knocked = false
	_push_then = Vector3.ZERO
	_place_ball(entry_velocity)
	ctx.flow.boss_active = true
	ctx.flow.boss_plating = Rules.HULL_PLATING
	ensure_pickup_assets()
	_warm_pickup_views()
	_publish("boss_arena_entered")
	_enter_phase(1)
	_update_readout()


func _place_ball(entry_velocity: Vector3) -> void:
	var flat := maxf(Vector2(entry_velocity.x, entry_velocity.z).length(), ctx.tuning.f("cruise"))
	var heading: Vector3 = arena.entry_heading()
	var velocity := heading * flat + Vector3.UP * clampf(entry_velocity.y, -8.0, 0.0)
	var at: Vector3 = arena.entry_point()
	ctx.player.reset_to(at, velocity)
	ctx.camera.snap(heading)
	var world = ctx.root.get("world") if ctx.root != null else null
	if world != null and world.has_method("mark_arrival"):
		var ground: RefCounted = arena.ground_query()
		world.mark_arrival(at, velocity, Callable(ground, "height"))


func arrival_heading() -> Vector3:
	return Arena.arrival_heading()


func exit_arena() -> void:
	if is_instance_valid(arena):
		arena.get_parent().remove_child(arena)
		arena.queue_free()
	arena = null
	works = null
	if ctx.camera != null:
		ctx.camera.clear_contact_subject(ship)
	ship = null
	scooter = null
	_scooter_anim = null
	hazards.clear()
	_pickups.clear()
	_cranes = [{}, {}]
	_wave = null
	_braked_until = 0.0
	_charge = {}
	_eject = {}
	_preview = null
	_reprise_preview = null
	_last_commit_at = -INF
	_hit_at = -INF
	_big_blow = BigBlow.new()
	_last_open = -INF
	_rebuffed_at = -INF
	_was_reeling = false
	_ghost_until = -1.0
	_close_cobalt_gates()
	brindle_cobalt_offers = []
	if state != DEFEATED:
		state = IDLE
	phase = 0


# The next run has not beaten this boss.
func forget_run() -> void:
	state = IDLE


func _on_flow_changed(flow_state: String) -> void:
	if flow_state in ["title", "class_select", "summary"]:
		_drop_preparation()
		exit_arena()
		state = IDLE


func _physics_process(delta: float) -> void:
	if active() and ctx.flow.state_name() == "boss":
		advance(delta)
	elif state == DEFEATED and is_instance_valid(arena):
		_delta = delta
		_step_trail(ctx.player.shown_position())
		_choice_s += delta
		if _cobalt_gates == null and not brindle_cobalt_offers.is_empty() and not get_tree().has_group("brindle_rout_focus"):
			_open_cobalt_gates()
		if is_instance_valid(_cobalt_gates):
			_cobalt_gates.step(ctx.player.shown_position(), _reward_heading())


func advance(delta: float) -> void:
	if not active() or not is_instance_valid(arena) or not is_instance_valid(ship):
		return
	_delta = maxf(delta, 0.0001)
	clock += delta
	phase_clock += delta
	if _phases != null:
		_phases.tick(clock)
	ship.step_turn(delta)
	var ball: Vector3 = ctx.player.shown_position()
	_watch_hands()
	_rescue(ball)
	arena.step(clock)
	var focus: Node3D = works.nearest(ball, phase) if phase < 3 else (scooter if phase == 4 else ship.hull)
	works.nudge(delta, focus, phase_clock)
	if _open_to_gain():
		works.no_gain(delta)
	works.cooling(delta, phase, ball)
	works.step_horns(delta)
	_step_vents(ball)
	_step_hazards(delta, ball)
	if not _stands():
		return
	_at_admiral(ball, ball)
	works.step_lamps(delta)
	_step_trail(ball)
	_step_preview(delta)
	if state == FIGHT:
		_step_posture(delta)
		match phase:
			1:
				_step_cranes(delta, ball)
			2:
				_step_furnace(delta)
			3:
				_step_charges(delta, ball)
		if not _stands():
			return
		_was_reeling = reeling()
		_maybe_turn_phase()
	elif state == EJECT:
		_step_scooter(delta)
		if not _stands():
			return
	_shoulder_open()
	_present_opening(delta)
	_step_ghost()
	ctx.flow.boss_plating = live_plating()
	_update_readout()


# A blow that ends the run takes the bowl, the ship and the works away in the middle of the step. The slag, a crate,
# a crane's sweep, his run and the scooter's rush can deal one, and nothing of the step may go on after it.
func _stands() -> bool:
	return is_instance_valid(arena)


func _maybe_turn_phase() -> void:
	if state != FIGHT or _chunks_lost() < phase:
		return
	if phase < 3:
		_enter_phase(phase + 1)
	else:
		_begin_eject()


func music_state() -> Dictionary:
	if phase < 1 or phase > 3:
		return {}
	var held := _held()
	return {
		"in_phase": 1.0 if held else clampf(_posture.posture / BossPosture.FULL, 0.0, 1.0),
		"held": held,
		"phase_seconds": phase_clock / maxf(float(Rules.PHASE_MIN_SECONDS[phase - 1]), 1.0),
	}


func _chunks_lost() -> int:
	return BossPosture.CHUNKS - _posture.chunks


func _held() -> bool:
	return state == FIGHT and _chunks_lost() >= phase


func banking() -> bool:
	return _held() and phase < 3 and not _in_transition()


func reeling() -> bool:
	return _held() and not _in_transition()


func _reel_hit() -> void:
	if not reeling() or _reel_hits >= Rules.REEL_HITS or clock - _reel_last < Rules.REEL_GAP:
		return
	_reel_hits += 1
	_reel_last = clock
	var here: Vector3 = ship.global_position
	var ball: Vector3 = ctx.player.shown_position()
	var toward := Vector3(ball.x - here.x, 0.0, ball.z - here.z)
	toward = toward.normalized() if toward.length() > 0.5 else Vector3(ship.heading.x, 0.0, ship.heading.z).normalized()
	var side := toward.cross(Vector3.UP).normalized()
	var centre: Vector3 = arena.global_position
	var mid := here + toward * Rules.REEL_REACH
	for k in Rules.REEL_PICKUPS:
		var t := (k + 0.5) / float(Rules.REEL_PICKUPS) * 2.0 - 1.0
		var spot := mid + side * t * Rules.REEL_SPREAD
		var out := Vector2(spot.x - centre.x, spot.z - centre.z).limit_length(Arena.FLOOR_R - 4.0)
		spot = Vector3(centre.x + out.x, 0.0, centre.z + out.y)
		var value := Rules.REEL_SCRAP / Rules.REEL_PICKUPS + (1 if k < Rules.REEL_SCRAP % Rules.REEL_PICKUPS else 0)
		_place_pickup(Vector3(spot.x, arena.ground(spot) + 0.9, spot.z), value, "reel")
	_publish("boss_reeled", [Vector3(mid.x, arena.ground(mid), mid.z), Rules.REEL_SCRAP])


func bank_cap() -> float:
	return Rules.HELD_BANK / BossPosture.FULL


func _bank(result: Dictionary) -> void:
	result["gain"] = clampf(float(result.get("gain", 0.0)), 0.0, maxf(0.0, Rules.HELD_BANK - _posture.posture)) if banking() else 0.0
	result["crack"] = false
	result["shatter"] = false
	result["dealt"] = 0.0


func _enter_phase(next: int) -> void:
	_cancel_hazards()
	if next > 1:
		_spill_break()
	phase = next
	_backout.stop()
	if next == 2 and phase_clock > 0.0:
		works.drop_booms(ship)
	works.enter(next)
	phase_clock = 0.0
	_reel_hits = 0
	_reel_last = -INF
	_last_commit_at = clock
	_was_reeling = false
	ship.set_hook_brace(false)
	if next != 2 or clock >= _braked_until:
		ship.show_cranes(next == 1)
	ship.open_caps(next == 2)
	ship.hull.set_meta("head", "cog" if next == 2 else "rogue_crane")
	match next:
		1:
			_cranes = [{}, {}]
			_next_attack = clock + Rules.INTRO_SECONDS
			_opening.reset()
			_breath_until = 0.0
			_crane_turn = 0
			_unasked = 0.0
			_combo_left = -1
		2:
			_next_attack = clock + 2.0
			works.toss.open(clock + CRATE_FIRST)
			_slag_turn = 0
			_wheel_look = -INF
			_wheel_from = INF
			_wheel = null
			_outer_last = false
			_combo_left = -1
		3:
			_next_attack = clock
			_runs_before_fire = Rules.RUNS_PER_FIRE
			bow_set = false
			came_back = false
			ship.shed_armour()
			ship.cockpit_open(true, "enter_scuttle")
			_combo_left = -1
			_charge = {"state": CHARGE_REST, "timer": ChallengeDials.period("brindle", Rules.CHARGE_REST, 3)}
	ship.cue_phase(next)
	_publish("boss_phase_changed", [next, Rules.PHASE_NAMES[next - 1]])
	if _phases != null:
		_phases.enter(next, clock)
	_show_preview(next)


func _bone_ring(id: String, band: Vector2, warn_s: float, floor_s := -1.0) -> Node3D:
	var h = Hazard.new()
	h.ground = arena.ground
	h.color = Palette.SAND
	if floor_s > 0.0:
		h.warn_floor = floor_s
	h.commit_annulus(id, Hazard.Threat.Type.INSTANT, arena.global_position, band, 0.0, warn_s, 0.01)
	h.excluded = works.cooled
	arena.add_child(h)
	if not is_instance_valid(_wave):
		_wave = Requisition.FurnacePressure.Wave.new()
		arena.add_child(_wave)
	return h


func _show_preview(next: int) -> void:
	_clear_preview()
	if not _in_transition() or not next in [2, 3]:
		return
	var beat: float = _phases.transition()
	if next == 2:
		_preview = _bone_ring("preview_slag", Arena.RING_A, beat)
		ship.stoke(_preview, true)
		return
	var h = Hazard.new()
	h.ground = arena.ground
	h.color = Palette.SAND
	var from: Vector3 = ship.global_position
	var heading := _aim_at(ctx.player.shown_position())
	var half := Requisition.HULL.z * 0.5
	var length := minf(Rules.CHARGE_STOP_R, Works.travel_to_rim(arena, from, heading))
	h.commit_lane("preview_charge", Hazard.Threat.Type.LANE, from, heading, half, length + half, Requisition.HULL.x * 0.5 + 1.0,
		0.0, beat, 0.01)
	arena.add_child(h)
	_preview = h


func preview() -> Node3D:
	return _preview if is_instance_valid(_preview) else null


func reprise_preview() -> Node3D:
	return _reprise_preview if is_instance_valid(_reprise_preview) else null


func _show_reprise_preview(turn: int) -> void:
	_clear_reprise_preview()
	if state != FIGHT or phase != 2 or not is_instance_valid(arena):
		return
	_reprise_preview = _bone_ring("preview_reprise_slag", _slag_band(turn), FightPhases.CUE_LEAD, FightPhases.CUE_LEAD)
	ship.stoke(_reprise_preview, true)


func _clear_reprise_preview() -> void:
	if is_instance_valid(_reprise_preview):
		_reprise_preview.queue_free()
		_wave.visible = false
	_reprise_preview = null


func _step_preview(delta: float) -> void:
	if _preview != null:
		if not is_instance_valid(_preview) or state != FIGHT or not _in_transition():
			_clear_preview()
		else:
			_preview.step(delta)
			if phase == 2:
				_wave.travel(_preview, ship.global_position, MotionPrefs.reduced_motion or EnemyMotion.motion_scale <= 0.0)
	if _reprise_preview != null:
		if not is_instance_valid(_reprise_preview) or state != FIGHT or phase != 2 \
				or _reprise.is_empty() or not bool(_reprise.get("cued", false)):
			_clear_reprise_preview()
		else:
			_reprise_preview.step(delta)
			_wave.travel(_reprise_preview, ship.global_position, MotionPrefs.reduced_motion or EnemyMotion.motion_scale <= 0.0)


func _clear_preview() -> void:
	if is_instance_valid(_preview):
		_preview.queue_free()
		if is_instance_valid(_wave):
			_wave.visible = false
	_preview = null


func jump_to_phase(next: int) -> void:
	if not active():
		return
	_braked_until = 0.0
	if next >= 1:
		_posture.chunks = BossPosture.CHUNKS - (mini(next, 4) - 1)
		hp = float(_posture.chunks)
	if next > 3:
		_begin_eject()
	else:
		_enter_phase(next)


func _orbit_after(seconds: float) -> float:
	return _ship_angle + Rules.CIRCLE_SPEED / Rules.CIRCLE_RADIUS * seconds


func _move_ship_on_circle(delta: float) -> void:
	_ship_angle = _orbit_after(delta)
	ship.move_to(arena.point_at(_ship_angle, Rules.CIRCLE_RADIUS), Arena.tangent(_ship_angle))


func _paced(normal: float) -> float:
	_combo_left = ChallengeDials.combo_step("brindle", _combo_left)
	if _combo_left > 0:
		return ChallengeDials.WARN_GAP
	_combo_left = -1
	return normal


func _rest_time() -> float:
	if _combo_left > 0:
		return ChallengeDials.WARN_GAP
	_combo_left = -1
	var rest := ChallengeDials.period("brindle", Rules.CHARGE_REST, 3)
	if reeling():
		return minf(rest * Rules.REEL_PERIOD_MULT, Rules.REEL_MAX_GAP)
	return rest


func _brake_cranes() -> void:
	_braked_until = clock + Requisition.BrindleBreach.BREAK_HOLD + Requisition.REWIND_SECONDS
	if is_instance_valid(ship):
		ship.quench_cranes()
	for i in 2:
		_stop_crane(i, Requisition.BrindleBreach.BREAK_HOLD)


# An arm drops its mark, stands for `hold` seconds and goes back.
func _stop_crane(i: int, hold: float) -> void:
	var c: Dictionary = _cranes[i]
	var h = c.get("hazard")
	if not is_instance_valid(h) or h.is_done():
		return
	h.state = Hazard.DONE
	h.visible = false
	hazards.erase(h)
	h.queue_free()
	c.erase("hazard")
	c["hold_at"] = ship.magnets[i].global_position
	c["stopped"] = true
	c["rewind"] = -hold
	ship.set_magnet(i, c.hold_at, 0.0)


func _step_cranes(delta: float, ball: Vector3) -> void:
	# Ease the orbit once cargo is suspended so a second pass can catch it.
	_move_ship_on_circle(delta * works.orbit_rate())
	if reeling() and not _was_reeling and _reel_plant != "stop":
		var base_period := ChallengeDials.period("brindle", Rules.CRANE_PERIOD, 1)
		_next_attack = minf(_next_attack, clock + minf(base_period * Rules.REEL_PERIOD_MULT, Rules.REEL_MAX_GAP))
	_step_patience(delta, ball)
	if clock >= maxf(maxf(_next_attack, _braked_until), _breath_until) and not (reeling() and _reel_plant == "stop") \
			and not _opening.holding(ctx, ship, clock, Rules.INTRO_SECONDS):
		var committed := _commit_crane(_crane_turn, ball)
		if not committed:
			committed = _commit_crane(1 - _crane_turn, ball)
		if committed:
			_crane_turn = 1 - _crane_turn
			var base_period := ChallengeDials.period("brindle", Rules.CRANE_PERIOD, 1)
			var cadence := minf(base_period * Rules.REEL_PERIOD_MULT, Rules.REEL_MAX_GAP) if reeling() else _paced(base_period)
			# Both hands should offer cargo before a rolling player loses sight.
			cadence = minf(cadence, Rules.CRANE_PERIOD)
			_next_attack = clock + cadence
		else:
			_next_attack = clock + 0.25
	ship.brace_cranes(_cranes[0].get("hazard"), _cranes[1].get("hazard"), delta)
	for i in 2:
		_step_crane(i, delta, ball)
		if not ctx.flow.in_play():
			return


# Two hanging loads keep both cranes busy. He never lets that stand as a truce.
func _step_patience(delta: float, ball: Vector3) -> void:
	var asking := clock < _braked_until
	for c in _cranes:
		asking = asking or (is_instance_valid(c.get("hazard")) and not c["hazard"].is_done())
	if asking:
		_unasked = 0.0
		return
	var before := _unasked
	_unasked += delta
	var tell := Rules.SHAKE_AFTER - Rules.SHAKE_TELL
	if before < tell and _unasked >= tell:
		works.rattle_load(ball)
	if _unasked < Rules.SHAKE_AFTER:
		return
	var freed: int = works.shake_loose(ball)
	if freed >= 0:
		_unasked = 0.0
		_crane_turn = freed
		_next_attack = clock


func _commit_crane(i: int, ball: Vector3) -> bool:
	var c: Dictionary = _cranes[i]
	if c.has("hazard") and is_instance_valid(c["hazard"]) and not c["hazard"].is_done():
		return false
	if c.has("hold_at") or works.loads[i].busy():
		return false
	var h = _new_hazard()
	h.fine_lines = true
	h.big = _big_blow.due()
	_aim_crane(h, i)
	h.take_aim(Rules.aim_of(h.warn_seconds, h.big), _aim_crane.bind(i))
	var previous = _cranes[1 - i].get("hazard")
	h.hold_fill_until_clear(previous)
	var handover := 0.0
	if is_instance_valid(previous) and previous.is_live():
		handover = clampf((previous.warn_seconds + previous.live_seconds - previous.age) / h.warn_seconds, 0.0, 0.42)
	_add_hazard(h)
	_last_commit_at = clock
	ship.cue("crane_warn", h.get_instance_id())
	_cranes[i] = {"hazard": h, "caught": false, "raised": _hoist(i, h), "handover": handover}
	# The next one warns as long as this one did, or less after a big one.
	_breath_until = clock + h.live_seconds + Rules.CRANE_BREATH + BigBlow.longer(h.big)
	_told(h, h.centre)
	_publish("boss_attack_telegraphed", ["crane_sweep", h.warn_seconds])
	return true


func _aim_crane(h, i: int) -> void:
	var ball: Vector3 = ctx.player.shown_position()
	var pivot: Vector3 = ship.sweep_origin(i)
	var centre := Vector3(pivot.x, arena.ground(pivot), pivot.z)
	var to_ball := works.sweep_line(centre, ball, ctx.player.planar_velocity())
	var bearing: float = atan2(to_ball.z, to_ball.x) if to_ball.length() > 0.5 else arena.angle_of(pivot)
	var sweep := 1.0 if i == 0 else -1.0
	h.commit_sector("crane_%d" % i, Hazard.Threat.Type.WAVE, centre, Works.sweep_band(to_ball.length()), bearing - sweep * Rules.CRANE_SPAN * 0.5,
		bearing + sweep * Rules.CRANE_SPAN * 0.5, Rules.CRANE_REACH, _crane_warn() + BigBlow.longer(h.big), Rules.CRANE_SWEEP)
	h.hatched = true
	h.tall = true  # The boom swings overhead and is not stopped by the lie of the ground.


# Load the end nearest the first strike after the ship has travelled through the wind-up.
func _hoist(i: int, h) -> Vector3:
	var release := _orbit_after(h.seconds_until_live() * works.orbit_rate())
	var landing: Vector3 = _head(h, h.a_from, (h.r_in + h.r_out) * 0.5) - arena.point_at(release, Rules.CIRCLE_RADIUS)
	return ship.hoist_offset(i, Basis.looking_at(Arena.tangent(release)).transposed() * landing)


func _step_crane(i: int, delta: float, ball: Vector3) -> void:
	var c: Dictionary = _cranes[i]
	var at: Vector3 = ship.magnet_rest(i)
	var glow := 0.0
	var h = c.get("hazard")
	if h != null and is_instance_valid(h) and not h.is_done():
		var head_r: float = (h.r_in + h.r_out) * 0.5
		if h.state == Hazard.WARN:
			var wind: float = h.warn_fraction()
			if h.aiming():
				c["raised"] = _hoist(i, h)
			glow = 0.05 + 1.05 * smoothstep(0.42, 0.76, wind)
			var raised: Vector3 = c["raised"]
			if not MotionPrefs.reduced_motion and EnemyMotion.motion_scale > 0.0:
				# Draw the drum up and outboard, clear of the lifted cockpit.
				raised += Vector3(signf(raised.x) * 5.2, 2.05, -signf(raised.z) * 2.2)
			at = at.lerp(ship.to_global(raised), smoothstep(0.04, 0.52, wind))
			if c.get("handover", 0.0) > 0.0 and wind < 0.60:
				at = ship.slack_magnet(i, at, wind, c.handover)
			at = at.lerp(_head(h, h.a_from, head_r), smoothstep(0.78, 1.0, wind))
			if wind > 0.78:
				at = ship.guide_magnet(i, at, delta)
		else:
			glow = 1.0
			ship.cue("crane_sweep", h.get_instance_id())
			at = _head(h, h.sweep_angle(), head_r)
			if not c["caught"] and h.contains(ball) and _swept(h, ball) and _marked_hit("crane", h.big):
				c["caught"] = true
				catches += 1
				if not ctx.flow.in_play():
					return
			at = ship.guide_magnet(i, at, delta)
			c["hold_at"] = at
	elif c.has("hold_at"):
		var elapsed: float = c.get("rewind", 0.0) + delta
		c["rewind"] = elapsed
		if elapsed < Requisition.REWIND_SECONDS:
			at = ship.rewind_magnet(c["hold_at"], at, null if c.get("stopped", false) else h, elapsed)
		else:
			c.erase("hold_at")
			if phase == 1:
				works.lift(i, ball, ctx.run)
	if phase == 1 and works.loads[i].busy():
		var arm := signf(Requisition.CRANE_PIVOTS[i].x)
		var extend := works.loads[i].extension()
		at += (ship.global_basis.x * arm * 8.0 + ship.global_basis.z * arm * 8.0) * extend
		at = works.loads[i].offer(at, ship.global_position, ball, delta, arm * (1.0 - Works.impatience(phase_clock)))
		if c.has("dropped"):
			var elapsed := clock - float(c.dropped)
			at.y -= 3.0 * smoothstep(0.0, 0.6, elapsed)
			at = at.lerp(ship.magnet_rest(i), smoothstep(3.0, 4.0, elapsed))
		if works.loads[i].step(delta, at, works.mouth(), ball, _own_way(), ctx.player.kit):
			c["dropped"] = clock
			_discover(CodexEntries.CRANE_DROP, works.mouth())
			works.score(phase, works.mouth(), ship.magnets[i].point_id)
			if clock < _braked_until:
				return
	ship.set_magnet(i, at, glow * FlashGuard.spike(0.5, 1.0), h)


func _head(h, angle: float, r: float) -> Vector3:
	var p: Vector3 = h.centre + Arena.dir(angle) * r
	return Vector3(p.x, h.centre.y + 3.5, p.z)


func _swept(h, ball: Vector3) -> bool:
	var span := absf(h.a_to - h.a_from)
	var margin := 1.0 / maxf(1.0, Vector2(ball.x - h.centre.x, ball.z - h.centre.z).length())
	var u: float = h.sweep_offset(ball)
	return u >= span * h.prev_fraction - margin and u <= span * h.live_fraction() + margin


func _machine_hit(part: String, done: bool) -> void:
	_publish("boss_weak_point_hit", [part])
	if phase == 1:
		ship.jolt()
	if phase == 1 and not done:
		_apply_posture({"gain": BossPosture.FULL})
	if done:
		if phase == 1:
			_brake_cranes()
		ship.shatter_cockpit()
		var before := _posture_signature()
		_posture = BossPosture.new(Rules.POSTURE)
		_posture.chunks = BossPosture.CHUNKS - phase
		ship.cockpit_open(false)
		hp = float(_posture.chunks)
		_publish_posture(before)


# One mistake costs one blow. Then he spares the ball for a while, whatever of his still burns, swings or flies.
func _marked_hit(source: String, big: bool) -> bool:
	if spares() or not ctx.run.big_hit(source, ChallengeDials.damage("brindle", 1.0, phase), BigBlow.cost("brindle", big)):
		return false
	_hit_at = clock
	# A hit that took the last health has ended the fight already, and he is gone.
	if is_instance_valid(ship):
		_hold_back()
	return true


# One more blow of his lies marked. The big one says so from where it comes.
func _told(h: Hazard, from: Vector3) -> void:
	_big_blow.marked(h.big)
	if h.big:
		@warning_ignore("unsafe_method_access")
		BigBlow.sound(ctx.root.audio(), from)


func spares() -> bool:
	return clock < _hit_at + DamageRule.BOSS_SPARES_S


# What still warns and would land too soon is taken back: the other arm, a ring, a bank. Nothing new is marked that would.
func _hold_back() -> void:
	var until := _hit_at + DamageRule.BOSS_SPARES_S
	for item: Variant in hazards.duplicate():
		if not is_instance_valid(item) or not item is Hazard:
			continue
		var mark: Hazard = item
		if mark.state != Hazard.WARN or clock + mark.seconds_until_live() >= until:
			continue
		var arm := _cranes.find_custom(func(c: Dictionary) -> bool: return c.get("hazard") == mark)
		if arm >= 0:
			_stop_crane(arm, 0.0)
		elif mark is BankFlood or mark.attack_id.begins_with("slag_ring_"):
			mark.finish()
			mark.visible = false
			mark.queue_free()
	var warning := _crane_warn() if phase == 1 else _slag_warn(0, false)
	_next_attack = maxf(_next_attack, until - warning)
	if not _reprise.is_empty() and not _reprise["cued"]:
		var later := maxf(0.0, until - _slag_warn(int(_reprise["turn"]), true) - float(_reprise["at"]))
		_reprise["at"] += later
		_reprise["cue_at"] += later
		_next_attack += later


func _crane_warn() -> float:
	return ChallengeDials.tell("brindle", Rules.CRANE_WARN, Hazard.MIN_WARN)


# The ball's speed as far as it is the player's doing. What his own blow sends rolling knocks no load loose
# and opens no valve.
func _own_way() -> Vector3:
	return ctx.player.planar_velocity() if not _knocked else Vector3.ZERO


# Where the player pushes, in the world: the stick, turned by where they look.
func _push() -> Vector3:
	var stick: Vector2 = ctx.player.intent.move
	return Vector3(stick.x, 0.0, -stick.y).rotated(Vector3.UP, ctx.camera.yaw)


# A stick that is only held, before the blow as after it, is no answer to it. A new push, a turn or a jump is.
func _watch_hands() -> void:
	var push := _push()
	var acts: bool = ctx.player.intent.starts_a_move()
	if acts or push.length() > 0.2 and push.distance_to(_push_then) > NEW_PUSH:
		_knocked = false
	if push.length() <= 0.2:
		_push_then = Vector3.ZERO
	if _charge.has("push"):
		if acts or push.length() > 0.2 and push.distance_to(_charge["push"]) > NEW_PUSH:
			_charge["acted"] = true
		if push.length() <= 0.2:
			_charge["push"] = Vector3.ZERO


func _shove_ball(kind: String, dv: Vector3) -> void:
	if not dv.is_finite() or dv == Vector3.ZERO or not ctx.player.crowd_control(kind, Vector3.ZERO, false):
		return
	ctx.player.shove(dv)
	_knocked = true
	_push_then = _push()


func _pickup_hull_extents() -> Vector2:
	return Vector2(Requisition.HULL.x * 0.5 + Tuning.RADIUS + PICKUP_HULL_MARGIN,
		Requisition.HULL.z * 0.5 + Tuning.RADIUS + PICKUP_HULL_MARGIN)


func _inside_hull(at: Vector3) -> bool:
	if not is_instance_valid(ship):
		return false
	var loc: Vector3 = ship.to_local(at)
	var ext := _pickup_hull_extents()
	return absf(loc.x) < ext.x and absf(loc.z) < ext.y


func _clear_of_hull(at: Vector3, floor_only: bool) -> Vector3:
	if not is_instance_valid(ship) or not is_instance_valid(arena) or not _inside_hull(at):
		return at
	var loc: Vector3 = ship.to_local(at)
	var push := _pickup_hull_extents() + Vector2(0.05, 0.05)
	var centre: Vector3 = arena.global_position
	var max_r := Arena.FLOOR_R - 4.0 if floor_only else Arena.BANK_R - 4.0
	var candidates: Array[Vector3] = [
		Vector3(push.x, 0.0, loc.z),
		Vector3(-push.x, 0.0, loc.z),
		Vector3(loc.x, 0.0, push.y),
		Vector3(loc.x, 0.0, -push.y),
		Vector3(push.x, 0.0, push.y),
		Vector3(push.x, 0.0, -push.y),
		Vector3(-push.x, 0.0, push.y),
		Vector3(-push.x, 0.0, -push.y),
	]
	var best := Vector3.INF
	var best_d := INF
	for c in candidates:
		var w: Vector3 = ship.to_global(c)
		if Vector2(w.x - centre.x, w.z - centre.z).length() > max_r:
			continue
		var d := Vector2(w.x - at.x, w.z - at.z).length()
		if d < best_d:
			best_d = d
			best = w
	if best == Vector3.INF:
		var ship_pos: Vector3 = ship.global_position
		var inward := Vector3(centre.x - ship_pos.x, 0.0, centre.z - ship_pos.z)
		inward = inward.normalized() if inward.length() > 0.1 else Vector3.FORWARD
		var spot: Vector3 = ship_pos + inward * (push.length() + 0.5)
		var out := Vector2(spot.x - centre.x, spot.z - centre.z).limit_length(max_r)
		best = Vector3(centre.x + out.x, 0.0, centre.z + out.y)
	return Vector3(best.x, arena.ground(best) + 0.9, best.z)


func _place_pickup(at: Vector3, value: int, source: String) -> void:
	_spawn_pickup(_clear_of_hull(at, source in ["shed", "reel"]), value, source)


func ensure_pickup_assets() -> void:
	if _pickup_mesh == null:
		var packed := BackgroundLoads.take_claimed(_claims, PICKUP_PATH) as PackedScene
		if packed == null and ResourceLoader.exists(PICKUP_PATH):
			packed = load(PICKUP_PATH) as PackedScene
		var scene := packed.instantiate() if packed != null else null
		var part := scene.find_child("ScrapChunk", true, false) as MeshInstance3D if scene != null else null
		if part != null and part.mesh != null and part.mesh.get_surface_count() == 1:
			var mat := part.mesh.surface_get_material(0)
			if mat != null and mat.resource_name == "field":
				_pickup_mesh = part.mesh
		if scene != null:
			scene.free()
	if _pickup_mesh == null:
		var fallback := BoxMesh.new()
		fallback.size = Vector3.ONE * 0.7
		_pickup_mesh = fallback
	if not _pickup_materials.has("reward"):
		var made: ShaderMaterial = Field._pickup_material(Palette.AMBER)
		made.resource_name = "field"
		_pickup_materials["reward"] = made
	if not _pickup_materials.has("canister_mesh"):
		var canister_mesh := CylinderMesh.new()
		canister_mesh.top_radius = 0.38
		canister_mesh.bottom_radius = 0.38
		canister_mesh.height = 0.72
		canister_mesh.radial_segments = 12
		var mesh_arrays := canister_mesh.get_mesh_arrays()
		var vertices := mesh_arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var colors := PackedColorArray()
		colors.resize(vertices.size())
		colors.fill(Palette.AMBER)
		mesh_arrays[Mesh.ARRAY_COLOR] = colors
		var painted_mesh := ArrayMesh.new()
		painted_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh_arrays)
		_pickup_materials["canister_mesh"] = painted_mesh
	if not _pickup_materials.has("band_mesh"):
		var band_mesh := CylinderMesh.new()
		band_mesh.top_radius = 0.405
		band_mesh.bottom_radius = 0.405
		band_mesh.height = 0.12
		band_mesh.radial_segments = 12
		_pickup_materials["band_mesh"] = band_mesh
	if not _pickup_materials.has("band_material"):
		_pickup_materials["band_material"] = Palette.solid(Palette.SAND)


func _warm_pickup_views() -> void:
	if arena == null or not is_instance_valid(arena) or AppShell.headless():
		return
	var holder := Node3D.new()
	holder.name = "BrindleRewardWarm"
	holder.process_mode = Node.PROCESS_MODE_DISABLED
	holder.position = Vector3(0.0, -10000.0, 0.0)
	var reward_material: ShaderMaterial = _pickup_materials["reward"]
	var core := MeshInstance3D.new()
	core.name = "ScrapCore"
	core.mesh = _pickup_mesh
	core.scale = Vector3.ONE * 0.14
	core.position.y = 0.12
	core.material_override = reward_material
	holder.add_child(core)
	var canister := MeshInstance3D.new()
	canister.name = "RewardCanister"
	canister.mesh = EnemyBossCraft.reward_canister_shell(0.38, 0.72)
	canister.material_override = reward_material
	canister.position.y = 0.36
	holder.add_child(canister)
	var band := MeshInstance3D.new()
	band.name = "BoneBand"
	band.mesh = EnemyBossCraft.reward_canister_band(0.405, 0.12)
	band.material_override = EnemyBossCraft.reward_bone_band_material()
	band.position.y = 0.12
	canister.add_child(band)
	if ship != null and is_instance_valid(ship) and ship.has_method("flash_warm_materials"):
		for base_mat in ship.flash_warm_materials():
			if base_mat is StandardMaterial3D:
				var glow_mat := (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				glow_mat.emission_enabled = true
				glow_mat.emission = Requisition.FIRE
				glow_mat.emission_energy_multiplier = 1.0
				var sample := MeshInstance3D.new()
				sample.mesh = BoxMesh.new()
				sample.material_override = glow_mat
				holder.add_child(sample)
	arena.add_child(holder)
	for geo in holder.find_children("*", "GeometryInstance3D", true, false):
		(geo as GeometryInstance3D).extra_cull_margin = 16384.0
	Threat.Painter.warm_env(arena)
	_drop_warm_pickup_later(holder)


func _drop_warm_pickup_later(holder: Node3D) -> void:
	var tree := get_tree()
	if tree == null:
		return
	for _i in 3:
		await tree.process_frame
	if is_instance_valid(holder):
		holder.queue_free()


func _spawn_pickup(at: Vector3, value: int, source: String) -> void:
	var node := Node3D.new()
	node.name = "BrindleReward"
	ensure_pickup_assets()
	var reward_material: ShaderMaterial = _pickup_materials["reward"]
	var core := MeshInstance3D.new()
	core.name = "ScrapCore"
	core.mesh = _pickup_mesh
	core.scale = Vector3.ONE * 0.14
	core.position.y = 0.12
	core.material_override = reward_material
	node.add_child(core)
	var canister := MeshInstance3D.new()
	canister.name = "RewardCanister"
	canister.mesh = _pickup_materials["canister_mesh"]
	canister.material_override = reward_material
	canister.position.y = 0.36
	node.add_child(canister)
	var band := MeshInstance3D.new()
	band.name = "BoneBand"
	band.mesh = _pickup_materials["band_mesh"]
	band.material_override = _pickup_materials["band_material"]
	band.position.y = 0.12
	canister.add_child(band)
	arena.add_child(node)
	node.global_position = Vector3(at.x, at.y - 0.9, at.z)
	_pickups.append({"node": node, "value": value, "at": at, "age": 0.0, "source": source})


# The spill trail pays stolen mass back through add_scrap, the one way scrap is gained.
# Spill and kill pickups also pay cogs one for one; a returned pickup is the ball's own
# stolen mass, so it pays mass only and never mints cogs. A shed pile (take_spill) pays
# through recover_mass and rings the stage spill's reclaim chime.
func _step_trail(ball: Vector3) -> void:
	var kept: Array = []
	for p in _pickups:
		p["age"] += _delta
		var node: Node3D = p["node"]
		if _inside_hull(p["at"]):
			var moved := _clear_of_hull(p["at"], p["source"] in ["shed", "reel"])
			p["at"] = moved
			node.global_position = Vector3(moved.x, moved.y - 0.9, moved.z)
		if ball.distance_to(p["at"]) <= Rules.PICKUP_REACH:
			if p["source"] == "shed":
				ctx.run.recover_mass(p["value"])
				var field = ctx.build.get("scrap") if ctx.get("build") != null else null
				if field != null and field.has_signal("recovered"):
					field.recovered.emit(int(p["value"]))
			else:
				ctx.run.add_scrap(p["value"], p["at"], 1.0 if p["source"] == "returned" else ctx.run.LOOSE_WEIGHT)
			if not p["source"] in ["returned", "shed"]:
				ctx.run.add_cogs(p["value"])
				ctx.events.cogs_collected.emit(p["value"], ctx.run.cogs)
			node.queue_free()
			continue
		if p["age"] >= Rules.PICKUP_LIFE:
			if p["source"] == "shed":
				ctx.run.note_spill_expired(p["value"])
			node.queue_free()
			continue
		node.rotate_y(_delta * 2.5)
		kept.append(p)
	_pickups = kept


func _spill_break() -> void:
	var at: Vector3 = ship.global_position
	for k in Rules.BREAK_PICKUPS:
		var p: Vector3 = at + Arena.dir(TAU * k / Rules.BREAK_PICKUPS) * Rules.BREAK_RADIUS
		var value := Rules.BREAK_SPILL / Rules.BREAK_PICKUPS + (1 if k < Rules.BREAK_SPILL % Rules.BREAK_PICKUPS else 0)
		_place_pickup(Vector3(p.x, arena.ground(p) + 0.9, p.z), value, "spill")


func take_spill(from: Vector3, heading: Vector3, spill: int) -> bool:
	if not active() or not is_instance_valid(arena) or spill <= 0:
		return false
	var flat := Vector3(heading.x, 0.0, heading.z).normalized()
	if flat.length() < 0.1:
		flat = Vector3.FORWARD
	var side := flat.cross(Vector3.UP).normalized()
	var centre: Vector3 = arena.global_position
	var n := mini(Rules.SPILL_PILES, spill)
	for k in n:
		var t := (k + 0.5) / float(n)
		var spot := from + flat * Rules.SPILL_AHEAD + side * (t * 2.0 - 1.0) * Rules.SPILL_SIDE
		var out := Vector2(spot.x - centre.x, spot.z - centre.z).limit_length(Arena.FLOOR_R - 4.0)
		spot = Vector3(centre.x + out.x, 0.0, centre.z + out.y)
		var value := spill / n + (1 if k < spill % n else 0)
		_place_pickup(Vector3(spot.x, arena.ground(spot) + 0.9, spot.z), value, "shed")
	return true


func _on_enemy_killed(kind: String, at: Vector3, scrap_value: int) -> void:
	if not active() or kind != "lobber" or not is_instance_valid(arena):
		return
	_place_pickup(Vector3(at.x, arena.ground(at) + 0.9, at.z), maxi(1, scrap_value), "kill")


func pickups_left() -> Array:
	return _pickups.map(func(p): return {"at": p["at"], "value": p["value"], "source": p["source"]})


func _step_furnace(delta: float) -> void:
	var here: Vector3 = ship.global_position
	var to_centre := Vector3(arena.global_position.x - here.x, 0.0, arena.global_position.z - here.z)
	var parked := to_centre.length() <= 0.2
	if not parked:
		var move := minf(to_centre.length(), Rules.CIRCLE_SPEED * delta)
		var at := here + to_centre.normalized() * move
		ship.move_to(Vector3(at.x, arena.ground(at), at.z), ship.heading)
	# Finish the stopped sweep while the Furnace phase is already live.
	if clock < _braked_until:
		ship.brace_cranes(null, null, delta)
		for i in 2:
			_step_crane(i, delta, ctx.player.shown_position())
	elif _braked_until > 0.0:
		_braked_until = 0.0
		ship.show_cranes(false)
	if reeling() and not _was_reeling and _reel_plant != "stop":
		if _reprise.is_empty() or not bool(_reprise.get("cued", false)):
			_reprise = {}
			_next_attack = minf(_next_attack, clock + Rules.REEL_SLAG_PERIOD)
	_step_reprise()
	_step_crates(delta)
	# The first ring was announced as the phase began and comes at once.
	if clock >= _next_attack and not _in_transition() and not (reeling() and _reel_plant == "stop") \
			and (_slag_turn == 0 or not _way_out_due()):
		var slot := _pick_slag_slot(Works.ahead(arena, ctx.player.shown_position(), ctx.player.planar_velocity(), Rules.SLAG_WARN + BigBlow.longer(_ring_big())), _slag_turn)
		if _crate_in_way(slot):
			return
		if reeling():
			_commit_slag(slot, false, Rules.REEL_SLAG_LIVE)
			_slag_turn += 1
			_combo_left = -1
			_next_attack = clock + Rules.REEL_SLAG_PERIOD
		else:
			var slag_warn := _commit_slag(slot, false)
			_slag_turn += 1
			var gap := ChallengeDials.period("brindle", Rules.SLAG_GAP, 2)
			if _follow_ups() > 0:
				var at := clock + slag_warn + Rules.SLAG_LIVE
				# Never twice in a row over the wheels here either.
				var reprise_slot := 0 if _slag_turn % 3 == OUTER_RING and _outer_last else _slag_turn % 3
				_reprise = {"at": at, "cue_at": at - FightPhases.CUE_LEAD, "cued": false, "turn": reprise_slot}
				_combo_left = -1
				_next_attack = at + _slag_warn(reprise_slot, true) + Rules.SLAG_LIVE + gap
			else:
				_next_attack = clock + _paced(slag_warn + Rules.SLAG_LIVE + gap)


func _step_crates(delta: float) -> void:
	for at in works.toss.step(delta):
		_crate_down(at)
	if _in_transition() or not works.toss.due(clock) or _burns_at(clock + Toss.WARN) or clock + Toss.WARN < _hit_at + DamageRule.BOSS_SPARES_S:
		return
	works.toss.forget()
	var spot := _crate_spot(Toss.WARN)
	if spot == Vector3.INF:
		works.toss.skip(clock)
		return
	works.toss.begin(arena, ctx.player.shown_position(), spot, _iron(Toss.WARN), works.cooled)
	var h = _new_hazard()
	_mark_crate(h, spot)
	h.take_aim(Rules.aim_of(h.warn_seconds), _aim_crate)
	_aim_crate(h)
	_add_hazard(h)
	works.toss.throw(h, ship, CRATE_DECK, clock)
	_told(h, ship.global_position)
	_publish("boss_attack_telegraphed", ["crate", h.warn_seconds])


func _aim_crate(h) -> void:
	var spot := _crate_spot(h.seconds_until_live() if h.is_inside_tree() else Toss.WARN)
	if spot != Vector3.INF:
		_mark_crate(h, works.toss.slide(arena, ctx.player.shown_position(), spot, (h.age + _delta) / h.aim_seconds))


func _mark_crate(h, at: Vector3) -> void:
	h.commit_annulus(Toss.ATTACK, Hazard.Threat.Type.INSTANT, Vector3(at.x, arena.ground(at), at.z), Vector2(0.0, Toss.RADIUS),
		Toss.REACH, Toss.WARN, Toss.LIVE)


# Whether a ring burns when a crate thrown now comes down. One danger at a time: he throws between two rings.
func _burns_at(landing: float) -> bool:
	if not _reprise.is_empty() and float(_reprise["at"]) + _slag_warn(int(_reprise["turn"]), true) <= landing + Toss.LIVE + CRATE_BEFORE_IRON_S:
		return true
	return hazards.any(func(h): return is_instance_valid(h) and not h.is_done() and h.attack_id.begins_with("slag_ring_") \
		and clock + h.warn_seconds - h.age <= landing + Toss.LIVE + CRATE_BEFORE_IRON_S and clock + h.warn_seconds + h.live_seconds - h.age >= landing)


# Where the ball will be, or the next dry place to it.
func _crate_spot(left: float) -> Vector3:
	var at := Works.ahead(arena, ctx.player.shown_position(), ctx.player.planar_velocity(), left)
	var off: Vector3 = (at - ship.global_position).slide(Vector3.UP)
	if off.length() < CRATE_CLEAR:
		at = ship.global_position + (off.normalized() if off.length() > 0.1 else ship.heading) * (CRATE_CLEAR + 0.01)
	return works.toss.place(arena, at, _crate_clears_him, _iron(left), works.cooled)


func _crate_clears_him(at: Vector3) -> bool:
	return (at - ship.global_position).slide(Vector3.UP).length() >= CRATE_CLEAR


# Every band where iron burns when a crate comes down in `left`, and the one he announces before a crate that lands in `left` is down.
func _iron(left: float) -> Array[Vector2]:
	var bands: Array[Vector2] = []
	for turn in 3:
		var due: bool = not _reprise.is_empty() and int(_reprise.turn) % 3 == turn and _reprise.cue_at <= clock + left + Toss.LIVE
		if due or _slag_burns_at(turn, clock + left):
			bands.append(_slag_band(turn))
	return bands


# Iron that is out when the crate comes down keeps no crate away from the ball.
func _slag_burns_at(turn: int, landing: float) -> bool:
	return _lying(_slag_id(turn)).any(func(h): return clock + h.warn_seconds + h.live_seconds - h.age >= landing)


func _slag_lies(turn: int) -> bool:
	return _lying(_slag_id(turn)).size() > 0


# He pours nothing over the ring of a crate that is still in the air, and nothing while a ring still slides.
func _crate_in_way(turn: int) -> bool:
	var band: Array[Vector2] = [_slag_band(turn)]
	for h in _lying(Toss.ATTACK):
		if h.aiming() or not Toss.dry(arena, h.centre, band, works.cooled):
			return true
	return false


func _lying(id: String) -> Array:
	return hazards.filter(func(h): return is_instance_valid(h) and not h.is_done() and h.attack_id == id)


# A crate that comes down open. What was in it was the ball's in the first place.
func _crate_down(at: Vector3) -> void:
	for side: float in [-1.0, 1.0]:
		var spot: Vector3 = at + arena.tangent(arena.angle_of(at)) * side * 1.6
		_place_pickup(Vector3(spot.x, arena.ground(spot) + 0.9, spot.z), CRATE_SCRAP, "crate")


func _crate_hit(ball: Vector3) -> void:
	if not _marked_hit(Toss.SOURCE, false) or not ctx.flow.in_play() or ctx.calm:
		return
	var drift: Vector3 = ctx.player.planar_velocity()
	var along: Vector3 = drift.normalized() if drift.length() > 2.0 else ship.global_position.direction_to(ball).slide(Vector3.UP).normalized()
	_shove_ball(Toss.SOURCE, along * 5.0 + Vector3.UP * maxf(0.0, 10.0 - ctx.player.state.velocity.y))


func _ball_slag_slot(ball: Vector3) -> int:
	var r: float = arena.radius_of(ball)
	if r < Arena.RING_A.x:
		return 2
	if r < (Arena.RING_A.y + Arena.RING_B.x) * 0.5:
		return 0
	return 1


# He pours where the ball will be, but never twice in a row over the wheels.
func _pick_slag_slot(ball: Vector3, turn: int) -> int:
	if turn == 0:
		return 0
	var slot := _ball_slag_slot(ball)
	for offset in 3:
		var cand := (slot + offset) % 3
		if cand == OUTER_RING and _outer_last:
			continue
		if not _slag_lies(cand) and not _crate_in_way(cand):
			return cand
	return 0 if slot == OUTER_RING and _outer_last else slot


func _slag_band(turn: int) -> Vector2:
	match turn % 3:
		0:
			return Arena.RING_A
		1:
			return Vector2(Arena.RING_B.x - 3.0, Arena.FLOOR_R)
		_:
			return Rules.FURNACE_CLOSE_BAND


func _slag_id(turn: int) -> String:
	match turn % 3:
		0:
			return "slag_ring_a"
		1:
			return "slag_ring_b"
		_:
			return "slag_ring_inner"


# The outer ring lies over two wheels and the way to them, so it never comes on the short warning.
func _slag_warn(turn: int, cued: bool) -> float:
	if cued and turn % 3 != OUTER_RING:
		return maxf(Rules.CUED_WARN, FightPhases.CUED_WARN)
	return ChallengeDials.tell("brindle", Rules.SLAG_WARN, Hazard.MIN_WARN)


# His deck shows the first ring of the phase before it lies, and a reeling boss has no time for more, so neither is the big one.
func _ring_big() -> bool:
	return _slag_turn > 0 and not reeling() and _big_blow.due()


func _commit_slag(turn: int, cued: bool, live_override := -1.0) -> float:
	var band := _slag_band(turn)
	var id := _slag_id(turn)
	var h = _new_hazard()
	h.big = not cued and _ring_big()
	var slag_warn := _slag_warn(turn, cued) + BigBlow.longer(h.big)
	_outer_last = turn % 3 == OUTER_RING
	var live := live_override if live_override > 0.0 else Rules.SLAG_LIVE
	if cued:
		h.warn_floor = minf(slag_warn, Hazard.MIN_WARN)
		h.cued = true
	h.commit_annulus(id, Hazard.Threat.Type.INSTANT, arena.global_position, band, Rules.SLAG_REACH, slag_warn, live)
	h.excluded = works.cooled
	h.gathers = true
	# His deck already showed him the first ring of the phase, and the ones he cues.
	if not cued and _slag_turn > 0:
		h.take_aim(Rules.aim_of(h.warn_seconds, h.big), _slide_ring.bind(band))
		_slide_ring(h, band)
	_add_hazard(h)
	_last_commit_at = clock
	_told(h, ship.global_position)
	ship.cue("slag_warn", turn)
	ship.stoke(h, false)
	_publish("boss_attack_telegraphed", [id, h.warn_seconds])
	return h.warn_seconds


# The empty edge runs out from the furnace and stops where the iron will lie.
func _slide_ring(h, band: Vector2) -> void:
	var out := smoothstep(0.0, 1.0, (h.age + _delta) / h.aim_seconds)
	h.r_out = lerpf(Rules.FURNACE_CLOSE_BAND.x + 1.5, band.y, out)
	h.r_in = lerpf(Rules.FURNACE_CLOSE_BAND.x, band.x, out)


# While he visibly changes nothing counts. He waits longer than that before he attacks, and those are free hits.
# However slowly the change plays, it never shuts him for longer than that wait.
func _turning() -> bool:
	return state == FIGHT and phase > 1 and ship.turning() and _in_transition()


func _in_transition() -> bool:
	return _phases != null and _phases.in_transition()


func trace_snapshot() -> Dictionary:
	return {
		"charge_state": String(_charge.get("state", "")),
		"charge_timer": float(_charge.get("timer", 0.0)),
		"held": _held(),
		"in_transition": _in_transition(),
	}


func _follow_ups() -> int:
	return _phases.follow_ups() if _phases != null else 0


func _step_reprise() -> void:
	if _reprise.is_empty():
		return
	if reeling() and not _reprise["cued"]:
		_reprise = {}
		return
	if not _reprise["cued"] and clock >= _reprise["cue_at"]:
		_reprise["cued"] = true
		var reprise_turn := int(_reprise["turn"])
		_phases.cue("slag_ring_a" if reprise_turn % 3 == 0 else ("slag_ring_b" if reprise_turn % 3 == 1 else "slag_ring_inner"))
		_show_reprise_preview(reprise_turn)
	if clock >= _reprise["at"]:
		var turn: int = _reprise["turn"]
		_reprise = {}
		_clear_reprise_preview()
		_commit_slag(turn, true, Rules.REEL_SLAG_LIVE if reeling() else Rules.SLAG_LIVE)
		if reeling() and _reel_plant != "stop":
			_next_attack = minf(_next_attack, clock + Rules.REEL_SLAG_PERIOD)


func _aim_bank(mark) -> void:
	Works.heat_bank(mark, arena, ctx.player.shown_position(), ctx.player.planar_velocity(), phase == CHASE_PHASE)


func _step_vents(ball: Vector3) -> void:
	if clock >= _next_attack and Works.bank_ready(phase, phase_clock) and not _in_transition() and not _cockpit_exposed() and not stunned() and not _lane_due() \
			and (phase != 3 or _runs_before_fire <= 0):
		var mark = _new_hazard(BankFlood)
		mark.big = _big_blow.due()
		_aim_bank(mark)
		mark.take_aim(Rules.aim_of(mark.warn_seconds, mark.big), _aim_bank)
		_add_hazard(mark)
		_told(mark, ball)
		_publish("boss_attack_telegraphed", [mark.attack_id, mark.warn_seconds])
		_next_attack = clock + mark.warn_seconds + Works.BANK_LIVE + Works.BANK_GAP
		_runs_before_fire = Rules.RUNS_PER_FIRE
	if phase == 2 and not _in_transition() and works.open_vent(ball, _own_way()):
		works.score(phase, ball, "cap_1")


# Two dangers never share the red. A charge lane that lies, or that he owes before the bank could
# burn, keeps the bank cold.
func _lane_due() -> bool:
	return charge_coming() or _charge.get("state", "") == CHARGE_HOOK or (phase == 3 and reeling() \
		and _last_commit_at >= 0.0 and clock + Rules.SLAG_WARN + BigBlow.longer(_big_blow.due()) > _last_commit_at + Rules.REEL_MAX_GAP)


func _slag_hit(h, ball: Vector3) -> void:
	if not _marked_hit("brindle_slag", h.big) or not ctx.flow.in_play():
		return
	if ctx.calm:
		return
	var way: Vector3 = works.slag_exit(h, ball, ctx.player.planar_velocity(), _clear_arc)
	var v: Vector3 = ctx.player.state.velocity
	var up := maxf(0.0, Rules.SLAG_BOUNCE_UP - v.y)
	_shove_ball("brindle_slag", Vector3.UP * up + way * Rules.SLAG_BOUNCE_OUT)


func _clear_arc(from: Vector3, launch: Vector3) -> bool:
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = Tuning.RADIUS * 0.95
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.collision_mask = 1 | 4
	query.exclude = [ctx.player.body().get_rid()]
	var g: float = ctx.tuning.f("gravity")
	var at := from
	for k in range(1, 16):
		var t := k * 0.08
		var next := from + Vector3(launch.x, 0.0, launch.z) * t + Vector3.UP * (launch.y * t - 0.5 * g * t * t)
		var lands: bool = t > 0.3 and next.y <= arena.ground(next) + Tuning.RADIUS
		if lands:
			next.y = arena.ground(next) + Tuning.RADIUS + 0.1
		query.transform = Transform3D(Basis.IDENTITY, at)
		query.motion = next - at
		if space.cast_motion(query)[1] < 1.0:
			return false
		if lands:
			return true
		at = next
	return true


func _step_charges(delta: float, ball: Vector3) -> void:
	match _charge.get("state", CHARGE_REST):
		CHARGE_REST, CHARGE_RECOVER, CHARGE_STUN, CHARGE_HOOK:
			# At hull contact, turn only during the warning so the wind-up cannot sweep the ball.
			var clearance := Requisition.HULL.length() * 0.5 + Tuning.RADIUS
			if _backout.busy():
				var stand := _backout.step(delta, ball)
				ship.move_to(Vector3(stand.x, arena.ground(stand) + _backout.height(), stand.z), ship.heading)
				if _charge["state"] == CHARGE_STUN:
					_keep_dry()
			elif _charge["state"] == CHARGE_REST and not _in_transition() and ship.global_position.distance_to(ball) > clearance:
				_turn_ship(_aim_at(ball), Rules.CHARGE_TURN_RATE, delta)
				var at: Vector3 = ship.global_position + ship.heading * Rules.CIRCLE_SPEED * 0.45 * delta
				if at.distance_to(arena.global_position) < Rules.CIRCLE_RADIUS:
					ship.move_to(Vector3(at.x, arena.ground(at), at.z), ship.heading)
				_sidle(delta)
			if _charge["state"] == CHARGE_HOOK:
				if _reel_plant != "no_brace" and not ship.bracing():
					ship.set_hook_brace(true, _hook_token)
				_turn_ship(_aim_at(ball), Rules.CHARGE_TURN_RATE, delta)
			if _charge["state"] == CHARGE_STUN:
				_last_commit_at = clock
			_charge["timer"] -= delta
			# He never starts a run out of the wall while a ball still keeps him in it.
			if _charge["state"] == CHARGE_STUN and _backout.walled() or _charge["state"] == CHARGE_REST and _backout.busy():
				_charge["timer"] = maxf(_charge["timer"], delta)
			if _charge["state"] == CHARGE_REST and reeling() and _reel_plant != "stop" and not _in_transition() \
					and _last_commit_at >= 0.0 and clock + float(_charge["timer"]) - _last_commit_at > Rules.REEL_MAX_GAP:
				_charge["timer"] = maxf(0.0, _last_commit_at + Rules.REEL_MAX_GAP - clock)
			if _charge["timer"] <= 0.0:
				if _charge["state"] == CHARGE_REST:
					if _in_transition() or (reeling() and _reel_plant == "stop") or clock - _last_open < Rules.SHUT_BEAT:
						return
					if _holds_charge(delta):
						return
					_commit_charge()
				elif _charge["state"] == CHARGE_HOOK:
					_commit_charge(true)
				else:
					_charge = {"state": CHARGE_REST, "timer": _rest_time()}
		CHARGE_BRACE:
			var h = _charge.get("hazard")
			if h == null or not is_instance_valid(h) or h.is_done():
				_charge = {"state": CHARGE_REST, "timer": _rest_time()}
				return
			_brace_turn(delta)
			if h.aiming() or not _charge.has("stood"):
				_charge["stood"] = ball
				_charge["push"] = _push()
				_charge["acted"] = false
			if h.is_live():
				_charge["state"] = CHARGE_RUN
		CHARGE_RUN:
			_run_charge(delta, ball)
		_:
			push_error("brindle charge in unknown state %s" % _charge.get("state"))
			_charge = {"state": CHARGE_REST, "timer": _rest_time()}


# He waits until a bank has burned out, then a moment longer until the player has him in the
# picture and his lane lies on the ball. Meanwhile he scrapes and revs where he stands.
func _holds_charge(delta: float) -> bool:
	if reeling() and clock - _last_commit_at >= Rules.REEL_MAX_GAP:
		return false
	var burns := _bank_burns()
	_charge["held"] = float(_charge.get("held", 0.0)) + (0.0 if burns else delta)
	# He gets longer to find a lane that ends in the wall than to be seen: a dodge out of any other lane earns nothing.
	var clear: bool = _charge.get("clear", false)
	var early: bool = _charge["held"] < (Rules.CHARGE_HOLD if clear else Rules.CHARGE_SEEK) and not (_in_picture() and clear)
	if not early and not burns:
		works.rev(ship, false)
		return false
	works.rev(ship, true)
	return true


# A mast stands in every lane at the ball: he rolls round the bowl to the nearest place that has one.
func _sidle(delta: float) -> void:
	_charge["look"] = float(_charge.get("look", 0.0)) - delta
	if _charge["look"] <= 0.0:
		_charge["look"] = 0.1
		_charge["clear"] = _charge_line(_charge_warn(false)).into_wall
		_charge["berth"] = Vector3.INF if _charge["clear"] else _open_berth()
	var berth: Vector3 = _charge.get("berth", Vector3.INF)
	if berth.is_finite():
		var at: Vector3 = (ship.global_position as Vector3).move_toward(berth, Rules.CHARGE_SIDLE * delta)
		ship.move_to(Vector3(at.x, arena.ground(at), at.z), ship.heading)


func _open_berth() -> Vector3:
	var here: Vector3 = ship.global_position
	var radius: float = arena.radius_of(here)
	var half := Vector2(Requisition.HULL.x, Requisition.HULL.z) * 0.5
	for step in range(1, 6):
		for side: float in [1.0, -1.0]:
			var there: Vector3 = arena.point_at(arena.angle_of(here) + side * step * 3.0 / maxf(radius, 8.0), radius)
			if arena.stands_clear(there, ship.heading, half) and _charge_line(_charge_warn(false), there).into_wall:
				return there
	return Vector3.INF


func holds_charge() -> bool:
	return state == FIGHT and phase == 3 and is_instance_valid(ship) and ship.revving()


func _in_picture() -> bool:
	var camera: Camera3D = arena.get_viewport().get_camera_3d()
	return camera == null or camera.is_position_in_frustum(ship.global_position + Vector3.UP * Requisition.HULL.y * 0.5)


func _bank_burns() -> bool:
	return hazards.any(func(h): return is_instance_valid(h) and h is BankFlood and not h.is_done())


func _aim_at(ball: Vector3) -> Vector3:
	var to_ball := Vector3(ball.x - ship.global_position.x, 0.0, ball.z - ship.global_position.z)
	return to_ball.normalized() if to_ball.length() > 2.0 else ship.heading


func _turn_ship(heading: Vector3, rate: float, delta: float) -> void:
	var owed := Vector2(ship.heading.x, ship.heading.z).angle_to(Vector2(heading.x, heading.z))
	var step := clampf(owed, -rate * delta, rate * delta)
	var arrives := absf(owed - step) < Rules.CHARGE_TURN_SNAP
	ship.move_to(ship.global_position, heading if arrives else (ship.heading as Vector3).rotated(Vector3.UP, -step))


func _brace_turn(delta: float) -> void:
	var h = _charge["hazard"]
	var heading: Vector3 = _charge.get("wanted", _charge["heading"])
	var owed := absf(Vector2(ship.heading.x, ship.heading.z).angle_to(Vector2(heading.x, heading.z)))
	if owed <= 0.0:
		return
	var time_left := maxf(delta, h.warn_seconds - h.age - Rules.CHARGE_TURN_SETTLE)
	_turn_ship(heading, maxf(Rules.CHARGE_TURN_RATE, owed / time_left), delta)


func _commit_charge(cued := false) -> void:
	if not cued:
		_combo_left = ChallengeDials.combo_step("brindle", _combo_left)
		_runs_before_fire -= 1
	var from: Vector3 = ship.global_position
	var h = _new_hazard()
	if cued:
		h.warn_floor = maxf(Rules.CUED_WARN, FightPhases.CUED_WARN)
		h.cued = true
	h.big = not cued and _big_blow.due()
	_charge = {"state": CHARGE_BRACE, "hazard": h, "from": from, "travelled": 0.0, "cued": cued}
	_draw_lane(h, _charge_line(_charge_warn(cued) + BigBlow.longer(h.big)))
	if not cued:
		_charge["bow"] = ship.heading
		h.take_aim(Rules.aim_of(h.warn_seconds, h.big), _slide_lane)
		_slide_lane(h)
	_add_hazard(h)
	_last_commit_at = clock
	ship.set_hook_brace(false)
	ship.cue("charge_warn", h.get_instance_id())
	_told(h, from)
	works.horn(from)
	if _runs_twice():
		works.horn(from, Rules.SECOND_HORN)
	_publish("boss_attack_telegraphed", ["charge_wall" if _charge.into_wall else "charge", h.warn_seconds])


static func _charge_warn(cued: bool) -> float:
	return maxf(Rules.CUED_WARN, FightPhases.CUED_WARN) if cued else ChallengeDials.tell("brindle", Rules.CHARGE_WARN, Hazard.MIN_WARN)


# Stands him where he is with nothing left of the last run, `timer` seconds before the next one.
func ready_charge(from_state: String, timer: float) -> void:
	_backout.stop()
	_charge = {"state": from_state, "timer": timer, "held": Rules.CHARGE_HOLD}


# Where the run starts and the heading he means, while he is still swinging the lane there.
func charge_aim() -> Dictionary:
	return {"from": _charge.get("from", ship.global_position), "heading": _charge.get("wanted", _charge.get("heading", ship.heading))}


# The empty lane swings from his bow to where the ball is going, and the last step is the lane he runs.
# The hull turns for that one from the first moment.
func _slide_lane(h) -> void:
	var line := _charge_line(h.seconds_until_live())
	# A mast slid in between. He keeps the last lane that ran through to the wall.
	if line.into_wall:
		_charge["open"] = line.duplicate()
	elif _charge.has("open"):
		line = _charge["open"].duplicate()
	_charge["wanted"] = line.heading
	var bow: Vector3 = _charge["bow"]
	line.heading = bow.rotated(Vector3.UP, bow.signed_angle_to(line.heading, Vector3.UP) * smoothstep(0.0, 1.0, (h.age + _delta) / h.aim_seconds))
	_draw_lane(h, line)


func _draw_lane(h, line: Dictionary) -> void:
	_charge.merge(line, true)
	var half := Requisition.HULL.z * 0.5
	h.commit_lane("charge", Hazard.Threat.Type.LANE, _charge["from"], line.heading, half, line.length + half + (CHARGE_REACH + LIP_REACH if line.into_wall else 0.0), Requisition.HULL.x * 0.5 + 1.0,
		Requisition.HULL.y + 0.5, _charge_warn(_charge["cued"]) + BigBlow.longer(h.big), line.length / Rules.CHARGE_SPEED + 0.2)
	h.lane_front = half + CHARGE_REACH


# The run he would make at this ball. It ends in the wall. Only where no such lane lies on the ball
# does he pull up on the floor, and then the mark is that short.
func _charge_line(warn: float, from: Vector3 = ship.global_position) -> Dictionary:
	var half := Vector2(Requisition.HULL.x, Requisition.HULL.z) * 0.5
	var ball: Vector3 = ctx.player.shown_position()
	var reach := half.y + CHARGE_REACH
	var body := half.y + Tuning.RADIUS
	var aim: Vector3
	if PackPressure.lead_plant != "":
		aim = PackPressure.lead_aim(ctx.player, from, maxf(warn, PackPressure.LEAD_TELL_FULL), Rules.CHARGE_SPEED, reach, body)
	else:
		aim = Works.cut_off(arena, ball, ctx.player.planar_velocity(), from, warn, reach, body, PackPressure.turn_rate())
	var run := Works.wall_run(arena, from, _aim_at(aim), aim, half)
	if run.is_empty():
		run = Works.short_run(arena, from, _aim_at(aim), (aim - from).slide(Vector3.UP).length() + Works.run_on(phase_clock), half, CHARGE_MIN_LANE)
	return run

func _run_charge(delta: float, ball: Vector3) -> void:
	var h = _charge["hazard"]
	var half := Requisition.HULL.z * 0.5
	if _pulls_up(h, ball):
		_charge["off"] = true
		_brake_charge(h, true)
	var front_before: float = _charge["travelled"] + half
	var pace := Rules.CHARGE_SPEED
	if _charge.get("off", false):
		# The ball drifted along with him. He rolls on until it is out from under the hull.
		if _over_ball():
			_charge["length"] = maxf(_charge["length"], minf(_charge["room"], float(_charge["travelled"]) + 2.0))
		pace = maxf(2.0, sqrt(2.0 * Rules.CHARGE_BRAKE * (float(_charge["length"]) - float(_charge["travelled"]))))
	_charge["travelled"] = minf(_charge["length"], _charge["travelled"] + minf(pace, Rules.CHARGE_SPEED) * delta)
	var at: Vector3 = _charge["from"] + _charge["heading"] * _charge["travelled"]
	ship.move_to(Vector3(at.x, arena.ground(at), at.z), _charge["heading"])
	works.plough(ship.global_position, _charge["heading"], half, Requisition.HULL.x * 0.5)
	var front: float = _charge["travelled"] + half
	if not _charge.get("off", false):
		h.lane_front = front + CHARGE_REACH
	if not _charge.get("off", false) and h.contains(ball) \
			and (not h.cued or h.age >= h.warn_seconds + 0.025):
		var along: float = h.lane_along(ball)
		var at_wall: bool = _charge["into_wall"] and _charge["travelled"] >= _charge["length"]
		if along >= front_before - half and along <= front + CHARGE_REACH + (LIP_REACH if at_wall else 0.0):
			_charge_hit(h, ball)
			if not ctx.flow.in_play():
				return
			if _charge.get("off", false):
				_brake_charge(h)
	var will_hook: bool = not _charge["into_wall"] and not _charge.get("off", false) and not _charge.get("cued", false) \
		and _follow_ups() > 0 and not (reeling() and _reel_plant == "stop")
	var rem_s: float = maxf(0.0, (float(_charge["length"]) - float(_charge["travelled"])) / Rules.CHARGE_SPEED)
	if will_hook and rem_s <= Rules.HOOK_BRACE_LEAD and _reel_plant != "no_brace":
		ship.set_hook_brace(true, h.get_instance_id())
	if _charge["travelled"] >= _charge["length"]:
		if not _charge.get("off", false):
			h.finish()
		if _charge["into_wall"]:
			works.crash(ship.global_position + _charge.heading * half)
			var run: float = _charge["length"]
			bow_set = false
			if _runs_twice():
				_come_back(run)
				return
			came_back = false
			_stun(ChallengeDials.punish("brindle", Rules.WALL_STUN))
			_backout.begin(arena, ship.global_position, ship.heading, Vector2(Requisition.HULL.x, Requisition.HULL.z) * 0.5, run)
			_discover(CodexEntries.WALL_BAIT, ship.global_position)
		elif will_hook:
			_phases.cue("charge")
			if _reel_plant != "no_brace":
				ship.set_hook_brace(true, h.get_instance_id())
			_hook_token = h.get_instance_id()
			_charge = {"state": CHARGE_HOOK, "timer": FightPhases.CUE_LEAD}
		else:
			ship.set_hook_brace(false)
			# A run that got the ball at the wall leaves him in it, with no way to turn on anyone.
			var hull := Vector2(Requisition.HULL.x, Requisition.HULL.z) * 0.5
			if not Backout.off_wall(arena, ship.global_position, ship.heading, hull):
				_backout.begin(arena, ship.global_position, ship.heading, hull, _charge["travelled"])
				_backout.hurry(Rules.CHARGE_RECOVER)
			_charge = {"state": CHARGE_RECOVER, "timer": Rules.CHARGE_RECOVER}


# His last plate asks for two crashes. A second run that misses does not take the first one back.
func _runs_twice() -> bool:
	return state == FIGHT and phase == 3 and works.last_ask(phase) and not came_back


# The wall does not hold him this time. He tears loose, shut, and his next run is the one that opens him.
func _come_back(run: float) -> void:
	came_back = true
	var hull := Vector2(Requisition.HULL.x, Requisition.HULL.z) * 0.5
	_backout.begin(arena, ship.global_position, ship.heading, hull, run)
	_backout.hurry(Rules.CHARGE_RECOVER)
	_charge = {"state": CHARGE_RECOVER, "timer": Rules.CHARGE_RECOVER}


# The wall is what a dodge earns: the ball has left the place it had when the lane stood still, and the
# player did it, with a new move since then or on a roll of their own. A ball that one of his blows sent off,
# or that only creeps along under a held stick, has dodged nothing.
func _dodged(ball: Vector3) -> bool:
	if ball.distance_to(_charge.get("stood", ball)) <= DODGE_M:
		return false
	return _charge.get("acted", false) or (not _knocked and ctx.player.planar_velocity().length() >= CREEP)


# Nothing stands before him any more and nobody dodged: he brakes while there is still room. A ball that
# still lies in his lane he goes for, up to the wall.
func _pulls_up(h, ball: Vector3) -> bool:
	if _charge.get("off", false) or _dodged(ball) or not _charge["into_wall"]:
		return false
	if h.contains(ball) and h.lane_along(ball) > float(_charge["travelled"]) - Requisition.HULL.z * 0.5:
		return false
	return float(_charge["length"]) - float(_charge["travelled"]) - CHARGE_RIM_CLEAR \
		<= Rules.CHARGE_SPEED * Rules.CHARGE_SPEED / (2.0 * Rules.CHARGE_BRAKE)


# This run pays nothing: the mark goes out and he brakes. If he got the ball he comes to rest past
# the ball or in front of it, never on top of it.
func _brake_charge(h, clear := false) -> void:
	h.finish()
	var room := float(_charge["length"]) - float(_charge["travelled"]) - CHARGE_RIM_CLEAR
	var stop := minf(room, Rules.CHARGE_SPEED * Rules.CHARGE_SPEED / (2.0 * Rules.CHARGE_BRAKE))
	var passes := clear or room >= Rules.CHARGE_PASS
	end_run_after(stop if passes else clampf(room, 0.0, 0.5))
	_charge["room"] = float(_charge["travelled"]) + room if passes else float(_charge["length"])


# He runs so many metres more at most and stops there, short of the wall.
func end_run_after(metres: float) -> void:
	_charge["length"] = minf(_charge["length"], float(_charge["travelled"]) + metres)
	_charge["into_wall"] = false


func _charge_hit(h, ball: Vector3) -> void:
	if not _marked_hit("brindle_charge", h.big):
		if ctx.flow.in_play():
			# Another blow came just before and he may not hurt the ball again so soon. He has it all the same.
			# A shielded ball he has not got, and his hull goes over it: a solid one takes it along through the wall.
			_charge["off"] = not ctx.run.shielded()
			_let_ball_through()
		return
	if not ctx.flow.in_play():
		return
	_charge["hit"] = true
	_charge["off"] = true
	if ctx.calm:
		return
	_let_ball_through()
	_throw_aside(h, ball)


# The physics counts every time it is told, and _step_ghost takes it back once.
func _let_ball_through() -> void:
	if _ghost_until < 0.0:
		ship.hull.add_collision_exception_with(ctx.player.body())
	ship.follow_shoved_rider(ctx.player.body())
	_ghost_until = clock + Rules.CHARGE_GRACE


func _throw_aside(h, ball: Vector3) -> void:
	var away := Works.charge_exit(h, ball, ctx.player.planar_velocity())
	var v: Vector3 = ctx.player.state.velocity
	var up := maxf(0.0, Rules.CHARGE_SHOVE_UP - v.y)
	_shove_ball("brindle_charge", away * Rules.CHARGE_SHOVE_SIDE + Vector3.UP * up)


func _step_ghost() -> void:
	if _ghost_until < 0.0 or clock < _ghost_until or _over_ball():
		return
	ship.hull.remove_collision_exception_with(ctx.player.body())
	ship.follow_shoved_rider(null)
	_ghost_until = -1.0


func _over_ball() -> bool:
	var local: Vector3 = ship.hull.to_local(ctx.player.shown_position())
	var half := Requisition.HULL * 0.5 + Vector3.ONE * (Tuning.RADIUS + 0.3)
	return absf(local.x) < half.x and absf(local.y) < half.y and absf(local.z) < half.z


func _stun(seconds: float, ram_after := 0.0) -> void:
	_combo_left = -1
	if is_instance_valid(ship):
		ship.set_hook_brace(false)
	if _charge.has("hazard") and is_instance_valid(_charge["hazard"]):
		_charge["hazard"].finish()
	_charge = {"state": CHARGE_STUN, "timer": seconds}
	_dry_ground()
	_last_commit_at = clock
	stuns += 1
	_ram_from = clock + ram_after
	ship.cue("wall_stun", stuns)


# The opening is an invitation. Whatever he poured stays clear of him, and an order not yet poured is off.
func _dry_ground() -> void:
	for h in hazards:
		if not is_instance_valid(h) or not h is BankFlood:
			continue
		if h.is_live():
			h.part(ship.global_position, Rules.OPEN_DRY_R)
		else:
			h.finish()


# He backs out while he is still open.
func _keep_dry() -> void:
	for h in hazards:
		if is_instance_valid(h) and h is BankFlood and h.is_live():
			h.widen(ship.global_position, Rules.OPEN_DRY_R)


# What the bar counts: one pip for each ask left in this phase.
func tally() -> Dictionary:
	return works.tally(phase) if state in [FIGHT, EJECT] and is_instance_valid(works) else {}


func stunned() -> bool:
	return state == FIGHT and phase == 3 and _charge.get("state", "") == CHARGE_STUN


func take_hint() -> String:
	return ""


func charging() -> bool:
	return state == FIGHT and phase == 3 and _charge.get("state", "") == CHARGE_RUN


func _begin_eject() -> void:
	_cancel_hazards()
	_spill_break()
	state = EJECT
	_next_attack = minf(_next_attack, clock + Works.BANK_GAP) if phase == 3 else clock
	phase = CHASE_PHASE
	works.enter(phase)
	phase_clock = 0.0
	ship.hull.set_solid(true, true)
	ship.cockpit_open(true)
	ship.show_cranes(false)
	ship.open_caps(false)
	ship.cue("eject")
	scooter = Target.new()
	scooter.setup(self, "scooter", "scooter", Vector3(3.0, 2.0, 4.2), Vector2(2.2, 1.4))
	arena.add_child(scooter)
	scooter.set_solid(false)
	_scooter_anim = works.fit_scooter(scooter, EnemyBossCraft)
	var ball: Vector3 = ctx.player.shown_position()
	_route.plan(arena, ship.global_position, ship.heading, Vector2(Requisition.HULL.x, Requisition.HULL.z) * 0.5)
	var land := Works.landing(arena, ball, ctx.player.planar_velocity())
	land = _route.open_spot(land, 1.0 if angle_difference(arena.angle_of(ball), land) >= 0.0 else -1.0)
	var from: Vector3 = works.board_scooter(ship.to_global(Vector3(0.0, Requisition.DECK + 1.5, 4.8)))
	scooter.move_to(from)
	_eject = {"t": 0.0, "from": from, "angle": land, "landed": false, "dir": 1.0, "slow_until": -1.0}
	_eject["mark"] = works.landing_mark(arena, land)
	_rush = ScooterRush.new()
	_rush_ghost = false
	_publish("boss_phase_changed", [CHASE_PHASE, CHASE_NAME])
	_publish("boss_attack_telegraphed", ["eject", Rules.EJECT_FLIGHT])


func eject_mark() -> Node3D:
	var h = _eject.get("mark")
	return h if is_instance_valid(h) else null


func _step_eject_mark(delta: float) -> void:
	var h = eject_mark()
	if h == null:
		return
	h.step(delta)
	if h.is_done():
		h.queue_free()
		_eject.erase("mark")


func _step_scooter(delta: float) -> void:
	_step_eject_mark(delta)
	if not is_instance_valid(scooter):
		return
	if not _eject["landed"]:
		_eject["t"] += delta
		var f := clampf(_eject["t"] / Rules.EJECT_FLIGHT, 0.0, 1.0)
		var to: Vector3 = arena.point_at(_eject["angle"], Rules.SCOOTER_RING, 0.7)
		var at: Vector3 = Works.flight(arena, _eject["from"], to, f)
		var angle: float = arena.angle_of(ctx.player.shown_position())
		_eject.dir = -1.0 if angle_difference(_eject.angle, angle) > 0.0 else 1.0
		var tangent: Vector3 = Arena.tangent(_eject.angle) * _eject.dir
		scooter.move_to(at, Works.scooter_facing(scooter.rotation.y, tangent, delta))
		if f >= 1.0:
			_eject["landed"] = true
			_eject["puff_t"] = 0.0
			BossModel.play(_scooter_anim, "chase")
			scooter.set_solid(true)
			if is_instance_valid(arena):
				FxLibrary.burst(arena, "slam_dust", to, 14)
				FxLibrary.burst(arena, "brass_spark", to + Vector3.UP * 0.4, 10)
		return
	_step_rush_ghost()
	# Matching his speed on the back tyre makes no ram, and still catches him.
	if ctx.player.touches(scooter):
		_catch_scooter("ram")
		if state == DEFEATED:
			return
	var speed := _seek_speed(scooter_speed(), delta)
	works.settle_seat(scooter, phase_clock - Rules.EJECT_FLIGHT,
		(_rush.speed() if _rush.away() else speed) * delta)
	works.rider_passes(clock < _eject.get("boost_until", -1.0))
	if _step_rush(delta):
		return
	if _route.shut(_eject["angle"] + _eject["dir"] * Rules.SCOOTER_STOP / Rules.SCOOTER_RING):
		_eject["dir"] *= -1.0
		works.about_turn(scooter.global_position)
	_eject["radius"] = move_toward(float(_eject.get("radius", Rules.SCOOTER_RING)), _route.radius(_eject["angle"]),
		maxf(Rules.RUSH_RETURN, speed * 0.75) * delta)
	_eject["angle"] += _eject["dir"] * speed / Rules.SCOOTER_RING * delta
	var at: Vector3 = arena.point_at(_eject["angle"], _eject["radius"], 0.7)
	var ahead: Vector3 = Arena.tangent(_eject["angle"]) * _eject["dir"]
	var drift: Vector3 = (at - scooter.global_position).slide(Vector3.UP)
	if drift.length() > 0.02:
		ahead = drift.normalized()
	var slowed: bool = clock < float(_eject.get("slow_until", -1.0))
	var roll := sin(clock * 24.0) * 0.14 * EnemyMotion.motion_scale if slowed else 0.0
	_eject["yaw"] = Works.facing_on_ring(_eject, float(_eject.get("yaw", scooter.rotation.y)), ahead, speed, delta)
	scooter.move_to(at, Basis(Vector3.UP, _eject["yaw"]) * Basis(Vector3.FORWARD, roll))
	works.honk(at, ctx.player.shown_position(), delta)
	_eject["puff_t"] = float(_eject.get("puff_t", 0.0)) + delta
	if float(_eject["puff_t"]) >= 0.22 and is_instance_valid(arena):
		_eject["puff_t"] = 0.0
		var tail := at - ahead.normalized() * 1.6 + Vector3.UP * 0.5
		FxLibrary.burst(arena, "steam_puff", tail, 4)


# Metres a second along the ring. Bored by a slow ball, he rides to the nearest open line and stops there.
func _seek_speed(ride: float, delta: float) -> float:
	if _rush.away():
		return 0.0
	var ball: Vector3 = ctx.player.shown_position()
	_rush.watch(delta, ctx.player.planar_velocity().length())
	if clock < _eject.get("boost_until", -1.0):
		return ride
	var spot: float = _rush.spot(arena, _eject["angle"], ball, _open_run)
	if is_nan(spot):
		return ride
	var left := angle_difference(_eject["angle"], spot) * Rules.SCOOTER_RING
	if absf(left) > 0.3:
		_eject["dir"] = signf(left)
		return minf(ScooterRush.approach(left), absf(left) / delta)
	var lane := ScooterRush.chord(arena, scooter.global_position, ball, _open_run)
	if lane.is_empty():
		_rush.look_again()
		return ride
	_commit_rush(scooter.global_position, lane)
	return 0.0


# True while he stands on his lane or runs down it. The ring ride has the rest of the time.
func _step_rush(delta: float) -> bool:
	var ball: Vector3 = ctx.player.shown_position()
	var drift: Vector3 = ctx.player.planar_velocity()
	var at: Vector3 = scooter.global_position
	if not _rush.away():
		return false
	# On his run the ball passes through the scooter, and into him it is still a ram.
	if _rush_ghost and works.meets_rider(ball) and ScooterRush.rammed_by(drift, ball, at):
		_rush.answer()
		_catch_scooter("ram")
		if state == DEFEATED:
			return true
	if _rush.meets(ball):
		if ScooterRush.rammed_by(drift, ball, at):
			_rush.answer()
			_catch_scooter("ram")
			if state == DEFEATED:
				return true
		elif _marked_hit("brindle_charge", _rush.mark.big):
			_rush.answer()
			if not ctx.flow.in_play():
				return true
			if not ctx.calm:
				_throw_aside(_rush.mark, ball)
	_eject.erase("yaw")
	_eject.erase("spin_left")
	var next := _rush.advance(delta)
	if _rush.running() and not _rush_ghost:
		_rush_ghost = true
		scooter.add_collision_exception_with(ctx.player.body())
	next.y = arena.ground(next) + 0.7
	scooter.move_to(next, Works.scooter_facing(scooter.rotation.y, _rush.heading, delta * (2.0 if _rush.aiming() else 1.0)))
	if _rush.running():
		FxLibrary.burst(arena, "brass_spark", next - _rush.heading * 1.8, 2)
	if _rush.arrived():
		_eject["angle"] = arena.angle_of(next)
		_eject["radius"] = arena.radius_of(next)
		if _rush.running():
			_eject["dir"] = 1.0 if Arena.tangent(_eject["angle"]).dot(_rush.heading) >= 0.0 else -1.0
		_rush.stop()
	return true


# Metres he can drive before something solid: ramps, masts, kickers and the wreck all count.
func _open_run(from: Vector3, heading: Vector3, length: float) -> float:
	var space: PhysicsDirectSpaceState3D = arena.get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = 1.6
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.collision_mask = 1 | 4
	query.exclude = [ctx.player.body().get_rid(), scooter.get_rid()]
	var at := from
	at.y = arena.ground(from) + 2.4
	var steps := ceili(length / 3.0)
	for k in range(1, steps + 1):
		var next := from + heading * length * k / steps
		next.y = arena.ground(next) + 2.4
		query.transform = Transform3D(Basis.IDENTITY, at)
		query.motion = next - at
		var share := space.cast_motion(query)
		if share[1] < 1.0:
			return length * (k - 1.0 + share[0]) / steps
		at = next
	return length


func _commit_rush(at: Vector3, lane: Dictionary) -> void:
	var h = _new_hazard()
	h.big = _big_blow.due()
	_draw_rush(h, at, lane)
	h.take_aim(Rules.aim_of(h.warn_seconds, h.big), _slide_rush)
	_add_hazard(h)
	_last_commit_at = clock
	_told(h, at)
	works.horn(at)
	_rush.aim(h, at, lane)
	_publish("boss_attack_telegraphed", ["charge", h.warn_seconds])


# The lane swings after the ball while he aims. It keeps its last good line where a new one is blocked.
func _slide_rush(h) -> void:
	var lane := ScooterRush.chord(arena, h.centre, ctx.player.shown_position(), _open_run)
	if lane.is_empty():
		return
	_draw_rush(h, h.centre, lane)
	_rush.redraw(lane)


func _draw_rush(h, at: Vector3, lane: Dictionary) -> void:
	h.commit_lane("charge", Hazard.Threat.Type.LANE, at, lane.heading, 0.0, lane.length + Rules.RUSH_REACH, Rules.RUSH_HALF_WIDTH,
		Rules.RUSH_HIGH, ChallengeDials.tell("brindle", Rules.RUSH_WARN, Hazard.MIN_WARN) + BigBlow.longer(h.big), lane.length / Rules.RUSH_SPEED + 0.2)
	h.lane_front = Rules.RUSH_REACH


# On his run the bumper is the hit, never a wall. He is solid again once the ball is clear of him.
func _step_rush_ghost() -> void:
	if _rush_ghost and not _rush.running() and ctx.player.shown_position().distance_to(scooter.global_position) > Rules.RUSH_REACH + 1.5:
		_rush_ghost = false
		scooter.remove_collision_exception_with(ctx.player.body())


func scooter_speed() -> float:
	var gap: float = ctx.player.shown_position().distance_to(scooter.global_position)
	return Works.pace(_eject, clock, phase_clock, gap)


# He is off his ring, on the lane he drew through a ball that waited.
func rushing() -> bool:
	return state == EJECT and _rush.away()


func scooter_landed() -> bool:
	return state == EJECT and _eject.get("landed", false)


func _on_enemy_struck(enemy: Node3D, kind: String, _force: float) -> void:
	if enemy == null or enemy != scooter or not scooter_landed():
		return
	if kind in Rules.CONTACT_KINDS and ctx.player.touches(scooter):
		_catch_scooter(kind)
	else:
		_eject["slow_until"] = clock + Rules.SCOOTER_SLOW_SECONDS
		if is_instance_valid(arena):
			FxLibrary.burst(arena, "brass_spark", scooter.global_position + Vector3.UP * 0.6, 12)


func _catch_scooter(kind: String) -> void:
	if clock < _eject.get("boost_until", -1.0):
		return
	if _rush.aiming():
		_rush.stop()
	if ctx.player.smash_landing == scooter:
		ctx.player.roll_through(scooter, Works.smash_way(arena, ctx.player.shown_position(), ctx.player.pre_contact_velocity(), _eject.get("dir", 1.0)))
	elif kind != "stomp" and not _from_above(scooter):
		ctx.player.roll_through(scooter)
	if works.shed_case(scooter.global_position):
		scooter_flees()
		_spill_case()
		return
	_defeat("stomp" if kind == "stomp" or _from_above(scooter) else kind, scooter.global_position, scooter.last_damage_source)


# He spins out and drives off, faster than the ball that came at him.
func scooter_flees() -> void:
	_eject["flee"] = maxf(Works.FLEE_SPEED, ctx.player.planar_velocity().length() + FLEE_LEAD)
	_eject["boost_until"] = clock + Works.FLEE_S
	Works.spin(_eject)


# The case bursts and the ball's own scrap rains down on its line.
func _spill_case() -> void:
	var drift: Vector3 = ctx.player.planar_velocity()
	for i in CASE_PILES:
		var at := Works.ahead(arena, ctx.player.shown_position(), drift, 0.35 + 0.22 * i)
		at += drift.normalized().cross(Vector3.UP) * sin(i * 2.4) * 1.8
		_place_pickup(Vector3(at.x, arena.ground(at) + 0.9, at.z), CRATE_SCRAP, "returned")
		var node: Node3D = _pickups.back().node
		var rest := node.position.y
		node.position.y += 3.0 + 0.5 * i
		node.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).tween_property(node, "position:y", rest, 0.3 + 0.05 * i)


func _defeat(kind: String, at: Vector3, source := "") -> void:
	if state == DEFEATED:
		return
	state = DEFEATED
	_posture.chunks = 0
	hp = 0.0
	_cancel_hazards()
	if is_instance_valid(scooter):
		scooter.set_solid(false)
	_publish("boss_weak_point_hit", ["scooter"])
	if kind == "stomp":
		_discover(CodexEntries.SCOOTER_STOMP, at)
	_rain_back(at)
	ctx.run.record_kill("brindle", at, 0, source)
	ctx.run.add_part(Rules.CREST_PART, "boss")
	_sync_crest()
	_offer_cobalt_pick()
	ctx.flow.boss_active = false
	if is_instance_valid(ship):
		ctx.camera.clear_contact_subject(ship)
		ship.follow_shoved_rider(null)
	_publish("boss_defeated")
	if is_instance_valid(works):
		works.shutdown()
	if is_instance_valid(scooter):
		scooter.visible = false


func _rain_back(at: Vector3) -> void:
	var stolen := works.loads[0].stolen + works.loads[1].stolen
	var heading: Vector3 = ctx.player.planar_velocity().normalized()
	for i in mini(18, stolen):
		var n := mini(18, stolen)
		var spot := at + heading * (2.0 + i * 1.25) + heading.cross(Vector3.UP) * sin(i * 2.2)
		if not arena.contains(spot):
			spot = arena.point_at(arena.angle_of(spot), Rules.SCOOTER_RING)
		_place_pickup(Vector3(spot.x, arena.ground(spot) + 0.9, spot.z), stolen / n + int(i < stolen % n), "returned")
		var node: Node3D = _pickups.back().node
		node.position.y += 4.0 + i * 0.4
		node.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).tween_property(node, "position:y", node.position.y - 4.0 - i * 0.4, 0.32 + i * 0.025)


func _offer_cobalt_pick() -> void:
	_close_cobalt_gates()
	brindle_cobalt_offers = []
	brindle_cobalt_picked = ""
	_choice_s = 0.0
	if not Worlds.BRINDLE_COBALT_PICK or ctx == null or ctx.flow == null or ctx.run == null:
		return
	if ctx.flow.run_ends_after(ctx.run.stage):
		return
	if ctx.build != null and ctx.build.has_method("scrapless") and ctx.build.scrapless():
		return
	if String(ctx.run.extra.get("brindle_cobalt_picked", "")) != "":
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([ctx.rng.seed if ctx.rng != null else 0, ctx.flow.run_key(), ctx.run.stage, "brindle_cobalt"])
	var class_id: String = ctx.run.class_id() if ctx.run.has_method("class_id") else ""
	var picks := RewardGates.roll_cobalt_boss_picks(rng, class_id, ctx.run.parts, 2)
	if picks.is_empty():
		return
	brindle_cobalt_offers = picks
	ctx.run.extra["brindle_cobalt_pending"] = String(picks[0])


func _open_cobalt_gates() -> void:
	_cobalt_gates = RewardGates.new()
	_cobalt_gates.name = "BrindleCobaltGates"
	arena.add_child(_cobalt_gates)
	_cobalt_gates.setup(arena.ground_query())
	_cobalt_gates.chosen.connect(_on_cobalt_pick_chosen)
	if ctx.player.has_signal("put_elsewhere"):
		ctx.player.put_elsewhere.connect(_cobalt_gates.ball_put_down)
	SignalWire.listen(ctx.events, "blink_used", Callable(_cobalt_gates, "ball_dashed"))
	_cobalt_gates.unbarred.connect(func(_index: int, at: Vector3) -> void: ctx.events.world_fact.emit("gate_unbarred", at))
	_cobalt_gates.open(brindle_cobalt_offers, ctx.player.shown_position(), _reward_heading(), ctx.run.parts)


# The two gates still wait for the ball, inside their time. The win waits with them.
func choice_open() -> bool:
	return state == DEFEATED and is_instance_valid(arena) and not brindle_cobalt_offers.is_empty() \
		and brindle_cobalt_picked == "" and _choice_s < CHOICE_LIMIT_S


func choice_points() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if choice_open() and is_instance_valid(_cobalt_gates):
		for offer in _cobalt_gates.offers:
			out.append(offer["at"])
	return out


func _reward_heading() -> Vector3:
	var roll: Vector3 = ctx.player.planar_velocity()
	return roll.normalized() if roll.length() > 0.5 else ctx.heading()


func _on_cobalt_pick_chosen(part_id: String) -> void:
	if part_id == "" or ctx == null or ctx.run == null:
		return
	if String(ctx.run.extra.get("brindle_cobalt_picked", "")) != "":
		return
	brindle_cobalt_picked = part_id
	ctx.run.extra.erase("brindle_cobalt_pending")
	ctx.run.extra["brindle_cobalt_picked"] = part_id
	if ctx.build == null or not ctx.build.has_method("scrapless") or not ctx.build.scrapless():
		ctx.run.add_part(part_id, "boss_cobalt")
	if ctx.flow != null and ctx.flow.has_method("save_boss_won"):
		ctx.flow.save_boss_won()


func _close_cobalt_gates() -> void:
	if is_instance_valid(_cobalt_gates):
		_cobalt_gates.close()
		_cobalt_gates.queue_free()
	_cobalt_gates = null


func _sync_crest() -> void:
	var wanted: bool = ctx.run.parts.has(Rules.CREST_PART)
	if wanted and not is_instance_valid(_crest):
		_crest = Node3D.new()
		_crest.name = "AdmiralsCrest"
		var badge := MeshInstance3D.new()
		badge.name = "AdmiralsCrestBadge"
		badge.mesh = EnemyBossCraft.admirals_crest_badge(0.5, 0.14)
		badge.material_override = EnemyBossCraft.craft_shader_material("admirals_crest_brass", "oxidized_hull_plating", Palette.BRASS, Palette.AMBER, 0.38, 0.76, Palette.AMBER, 1.1)
		badge.rotation.x = PI * 0.5
		_crest.add_child(badge)
		_crest.position = Vector3(0.0, 0.0, Tuning.RADIUS + 0.02)
		ctx.player.roll_node().add_child(_crest)
	elif not wanted and is_instance_valid(_crest):
		_crest.queue_free()
		_crest = null
	if not wanted and state == DEFEATED:
		state = IDLE


func crest() -> Node3D:
	return _crest if is_instance_valid(_crest) else null


func _new_hazard(kind := Hazard) -> Variant:
	var h = kind.new()
	h.struck_by = String(Worlds.BOSSES["brindle"]["kind"])
	h.ground = arena.ground
	return h


func _add_hazard(h) -> void:
	arena.add_child(h)
	hazards.append(h)
	works.signal_order(h)


func _cancel_hazards() -> void:
	_slag = HotFloor.new()
	_clear_preview()
	_clear_reprise_preview()
	if is_instance_valid(ship):
		ship.set_hook_brace(false)
		ship.rev(false)
	var mark = eject_mark()
	if mark != null:
		mark.queue_free()
		_eject.erase("mark")
	if is_instance_valid(_wave):
		_wave.hide_pulse()
	for h in hazards:
		if is_instance_valid(h):
			h.queue_free()
	hazards.clear()
	_reprise = {}
	for c in _cranes:
		if c.has("hazard"):
			c.erase("hazard")
		if clock >= _braked_until:
			c.erase("hold_at")


func active_hazards() -> Array:
	return hazards.filter(func(h): return is_instance_valid(h) and not h.is_done())


# For the mark at the edge of the picture (edge_markers.gd).
func coming_blow() -> Dictionary:
	var ball: PlayerBall = ctx.player
	return NextBlow.on(active_hazards(), ball.shown_position(), ball.planar_velocity())


func _step_hazards(delta: float, ball: Vector3) -> void:
	var kept: Array = []
	var pulsed := false
	var hot: Node3D
	var calm := MotionPrefs.reduced_motion or EnemyMotion.motion_scale <= 0.0
	for h in hazards:
		if not is_instance_valid(h):
			continue
		h.step(delta)
		if h is BankFlood:
			if h.is_live():
				h.light_near(ball)
		elif h.shape == Hazard.Shape.ANNULUS and h.attack_id.begins_with("slag_ring_") and not h.is_done() and is_instance_valid(_wave) and is_instance_valid(ship):
			_wave.pulse_at(h, ship.global_position, calm)
			pulsed = true
			if h.is_live() and not calm and not h.has_meta("slag_sparks"):
				h.set_meta("slag_sparks", true)
				for k in 8:
					var ang := TAU * float(k) / 8.0
					var rim_pt: Vector3 = h.centre + Vector3(cos(ang), 0.0, sin(ang)) * h.r_out
					if h.excluded.is_valid() and h.excluded.call(rim_pt):
						continue
					FxLibrary.burst(arena, "brass_spark", Vector3(rim_pt.x, arena.ground(rim_pt) + 0.5, rim_pt.z), 5)
		if h.is_live() and h.is_hostile() and h.type != Hazard.Threat.Type.WAVE and not h.has_meta("fx27_flashed"):
			h.set_meta("fx27_flashed", true)
			if is_instance_valid(ship) and ship.has_method("trigger_strike_flash"):
				ship.trigger_strike_flash()
		if (h.shape == Hazard.Shape.ANNULUS or h is BankFlood) and h.is_live() \
				and (not h.cued or h.age >= h.warn_seconds + 0.025):
			if h.attack_id == Toss.ATTACK:
				if h.contains(ball) and not h.has_meta("struck"):
					h.set_meta("struck", true)
					_crate_hit(ball)
					if not _stands():
						return
			elif h.contains(ball):
				hot = h
			elif _on_crust(h, ball):
				_discover(CodexEntries.QUENCH_RIDE, ball)
		if h.is_done() and h.age >= h.warn_seconds + h.live_seconds + 0.5:
			h.queue_free()
			continue
		kept.append(h)
	if not pulsed and is_instance_valid(_wave):
		_wave.hide_pulse()
	hazards = kept
	# One contact clock even where two rings overlap.
	if _slag.step(delta, hot != null):
		_slag_hit(hot, ball)


func _on_crust(h, ball: Vector3) -> bool:
	var r: float = arena.radius_of(ball)
	return r >= h.r_in and r <= h.r_out and ball.y - arena.ground(ball) <= h.reach and h.excluded.is_valid() and h.excluded.call(ball)


func floor_y() -> float:
	return arena.global_position.y - RESCUE_DEPTH if is_instance_valid(arena) else -INF


func rescue_point(near = null) -> Vector3:
	var from: Vector3 = near if near is Vector3 else ctx.player.shown_position()
	if not is_instance_valid(arena):
		return from
	var bowl: Arena = arena
	var middle := bowl.global_position
	var him: Node3D = ship if is_instance_valid(ship) else bowl
	return SafeReturn.place(bowl.get_world_3d().direct_space_state, bowl.point_at(bowl.angle_of(from), Arena.RESCUE_R, 2.0), middle, may_set_down,
		him.global_position, active_hazards())


# On along the bowl's round, the way it was going.
func rescue_velocity(landing: Vector3, rolling: Vector3) -> Vector3:
	var level := rolling.slide(Vector3.UP)
	if not is_instance_valid(arena):
		return level
	var bowl: Arena = arena
	var player: PlayerBall = ctx.player
	var left := player.ball_position()
	# Where it lands, which may be far round the bowl, its old heading can point the other way round.
	var turning := -1.0 if level.dot(Arena.tangent(bowl.angle_of(left))) < 0.0 else 1.0
	return SafeReturn.way(bowl.get_world_3d().direct_space_state, landing, Arena.tangent(bowl.angle_of(landing)) * level.length() * turning,
		bowl.global_position, active_hazards())


# Whether a ball may come down at this point of the bowl now: clear of him, of every mark, his lane and the pour among them,
# of his scooter, and of a load that hangs or falls.
func may_set_down(at: Vector3) -> bool:
	if _near(ship, at) <= RESCUE_CLEAR or _near(scooter, at) < SCOOTER_CLEAR:
		return false
	if works.loads.any(func(hung: Works.Load) -> bool: return hung.visible and _near(hung, at) < LOAD_CLEAR):
		return false
	return SafeReturn.clear_of(active_hazards(), at)


# How far this point is from it, seen from above. INF if it is not there.
static func _near(what: Variant, at: Vector3) -> float:
	if not is_instance_valid(what):
		return INF
	var body: Node3D = what
	return (at - body.global_position).slide(Vector3.UP).length()


func _rescue(ball: Vector3) -> void:
	if arena.contains(ball):
		return
	var at := rescue_point(ball)
	ctx.player.reset_to(at, rescue_velocity(at, ctx.player.state.velocity))


func target_live(target) -> bool:
	match target.role:
		"hull":
			return state == FIGHT
		"magnet":
			return state == FIGHT and phase == 1
		"cap":
			return state == FIGHT and phase == 2
		"scooter":
			return scooter_landed()
	return false


func plating_for(target, kind: String, part: String) -> float:
	match target.role:
		"hull":
			if part.begins_with("cap_"):
				return plating_for(_cap(part), kind, "")
			if stunned():
				return Rules.OPEN_PLATING
			if charging():
				return Rules.BOW_SET if bow_set or works.last_ask(phase) else Rules.CLASH_PUNCH
			return Rules.HULL_PLATING
		"magnet":
			return Rules.HULL_PLATING if kind in Rules.CONTACT_KINDS else 0.0
		"cap":
			if kind == "":
				return 0.0
			return Rules.OPEN_PLATING if _landing(target, kind) else Rules.HULL_PLATING
	return 0.0


func hit_mult(target, kind: String, part: String) -> float:
	if part.begins_with("cap_"):
		return hit_mult(_cap(part), kind, "")
	if target.role == "cap" and _landing(target, kind):
		return Rules.CAP_MULT
	return 1.0


func _landing(target, kind: String) -> bool:
	if kind in Rules.CAP_KINDS:
		return _over(target) and ctx.player.shown_position().y >= target.global_position.y - 0.5
	return kind == "ram" and _from_above(target)


func _from_above(target) -> bool:
	if target == scooter and works.meets_rider(ctx.player.ball_position()):
		return works.over_rider(ctx.player.ball_position())
	return ctx.player.shown_position().y - target.global_position.y >= Rules.ABOVE and _over(target)


func contact_part(target, _ball: Vector3, kind: String) -> String:
	if target.role != "hull" or phase != 2:
		return ""
	for cap in ship.caps:
		if _landing(cap, kind) and _over(cap):
			return cap.point_id
	return ""


func _over(target) -> bool:
	var ball: Vector3 = ctx.player.shown_position()
	var at: Vector3 = target.global_position
	return Vector2(ball.x - at.x, ball.z - at.z).length() <= Rules.CAP_REACH


func _cap(part: String) -> Variant:
	for cap in ship.caps:
		if cap.point_id == part:
			return cap
	return ship.caps[0]


func on_struck(target, kind: String, part: String, result: Dictionary) -> void:
	if target.role == "hull" and kind == "ram" and charging() \
			and float(result.get("punch", 0.0)) >= float(result.get("plating", INF)):
		clashes += 1
		bow_set = true
		_stun(ChallengeDials.punish("brindle", Rules.CLASH_STUN), Rules.CLASH_RAM_AFTER)
	if state != FIGHT:
		return
	if target.role == "hull" and kind in Rules.CONTACT_KINDS:
		_reel_hit()
		_ram_open()
		# The ram that stopped his run took nothing, but it did not bounce off either.
		var clashed := stunned() and clock < _ram_from
		if not _cockpit_exposed() and not clashed and clock - _rebuffed_at >= Rules.REBUFF_GAP:
			_rebuffed_at = clock
			works.rebuff(ctx.player.shown_position(), ship.hull.global_position, phase)
	if target.role == "hull" and result.has("gain"):
		_apply_posture(result)
	elif target.role == "hull" and not part.begins_with("cap_"):
		_apply_posture(judge_hit(target, kind, float(result.get("punch", 0.0)), false, 0))
	elif target.role in ["magnet", "cap"] or part.begins_with("cap_"):
		_pressure(kind, result)


# A ball that already lies against him needs no run-up: pushing at him is a ram as well.
func _shoulder_open() -> void:
	if stunned() and ctx.player.touches(ship.hull) and _push().dot(_aim_at_hull()) > SHOULDER:
		_ram_open()


func _aim_at_hull() -> Vector3:
	return (ship.hull.global_position - ctx.player.shown_position()).slide(Vector3.UP).normalized()


func _ram_counts() -> bool:
	return stunned() and not _charge.has("rammed") and clock >= _ram_from


# The crash opens him, the ram is what counts: one for each opening. Then he shuts.
func _ram_open() -> void:
	if not _ram_counts():
		return
	_charge["rammed"] = true
	_charge["shut_at"] = clock + Rules.OPEN_AFTER_RAM
	_charge["timer"] = minf(_charge["timer"], Rules.OPEN_AFTER_RAM)
	_backout.hurry(Rules.OPEN_AFTER_RAM)
	works.score(phase, ctx.player.shown_position())


func take_damage(target, _amount: float, full: bool, part: String) -> float:
	if state != FIGHT or not target_live(target):
		return 0.0
	var before := hp
	hp = float(_posture.chunks)
	if full:
		match target.role:
			"magnet":
				_publish("boss_weak_point_hit", [target.point_id])
			"cap":
				_publish("boss_weak_point_hit", [target.point_id])
			"hull":
				if part.begins_with("cap_"):
					_publish("boss_weak_point_hit", [part])
				elif hp < before:
					_publish("boss_weak_point_hit", ["cockpit"])
	_maybe_turn_phase()
	return before - hp


func fight(target) -> String:
	return "posture" if target.role == "hull" or (target.role == "cap" and _turning()) else "plating"


func posture() -> float:
	return _posture.posture


func staggered() -> bool:
	return state == FIGHT and _posture.staggered


func stagger_left() -> float:
	return _posture.stagger_left if staggered() else 0.0


func chunks_left() -> int:
	return _posture.chunks


func glances() -> int:
	return _posture.glances


func chunk_cracked() -> bool:
	return _posture.cracked


func judge_hit(target, kind: String, punch: float, smash: bool, tier: int) -> Dictionary:
	if target.role in ["hull", "cap"] and _turning():
		return {"kind": kind, "punch": punch, "plating": plating_for(target, kind, ""), "full": false, "dealt": 0.0, "part": "", "shred": false,
			"gain": 0.0, "glance": false, "shatter": false, "crack": false, "contact": kind in Rules.CONTACT_KINDS, "futile": true}
	if target.role != "hull" or state != FIGHT:
		return {}
	var part := ""
	if not _posture.staggered and kind in Rules.CONTACT_KINDS:
		part = contact_part(target, ctx.player.shown_position(), kind)
	var result := _posture.judge({"kind": kind, "punch": punch, "plating": plating_for(target, kind, part), "smash": smash,
			"tier": tier, "charging": charging(), "frame": Engine.get_physics_frames(), "hp": hp, "max_hp": max_hp})
	# In the third phase nothing but his own crash opens him. A stagger would hold the green window open for blows that
	# take nothing, and keep him from his next run.
	if phase == 3 or phase == 1 and kind in Rules.CONTACT_KINDS:
		result.gain = 0.0
	if part != "":
		result["part"] = part
	if result.get("shatter", false):
		result["shatter"] = false
		result["dealt"] = 0.0
		result["crack"] = true
	if _held():
		_bank(result)
	return result


func _pressure(kind: String, result: Dictionary) -> void:
	if _posture.staggered or (_held() and not banking()) or _turning() or not bool(result.get("full", false)):
		return
	var judged := _posture.judge({"kind": kind, "punch": float(result.get("punch", 0.0)),
			"plating": float(result.get("plating", 0.0)), "charging": charging(), "frame": Engine.get_physics_frames()})
	if banking():
		_bank(judged)
	_apply_posture(judged)


func _apply_posture(result: Dictionary) -> void:
	var before := _posture_signature()
	var was_staggered: bool = _posture.staggered
	if _held() or _turning():
		result = result.duplicate()
		_bank(result)
	if result.get("shatter", false):
		result = result.merged({"shatter": false, "crack": true, "dealt": 0.0}, true)
	_posture.apply(result, Engine.get_physics_frames())
	_sync_stagger(was_staggered)
	if was_staggered or _posture.staggered:
		_present_opening(0.0)
	_publish_posture(before)


func _step_posture(delta: float) -> void:
	var before := _posture_signature()
	var was_staggered: bool = _posture.staggered
	if (_held() or _turning()) and not _posture.staggered:
		_posture.idle = 0.0
	_posture.step(delta)
	_sync_stagger(was_staggered)
	_publish_posture(before)


func _posture_signature() -> Array:
	return [floori(_posture.posture), _posture.staggered, _posture.chunks, _posture.cracked]


func _publish_posture(before: Array) -> void:
	if before != _posture_signature() and is_instance_valid(ship) and is_instance_valid(ship.hull):
		ctx.events.posture_changed.emit(ship.hull, _posture.posture, _posture.staggered)


func _sync_stagger(was_staggered: bool) -> void:
	if _posture.staggered == was_staggered or not is_instance_valid(ship):
		return
	ship.cockpit_open(_posture.staggered or phase >= 3)


func hull_plating_now() -> float:
	if not active() or not is_instance_valid(ship):
		return Rules.HULL_PLATING
	var plating := plating_for(ship.hull, "", "")
	if ctx.spawner != null and ctx.spawner.has_method("shred_of"):
		plating = maxf(0.0, plating - ctx.spawner.shred_of(ship.hull))
	return plating


func readout_text() -> String:
	if state == EJECT:
		return "BRINDLE · on the run"
	if charging():
		return "BRINDLE · bow plating %d" % int(hull_plating_now())
	if stunned():
		return "BRINDLE · plating 0 · stunned"
	return "BRINDLE · plating %d" % int(hull_plating_now())


func _update_readout() -> void:
	if not is_instance_valid(ship):
		return
	var beats: bool = state == EJECT or live_punch() >= live_plating()
	var anchor: Node3D = scooter if state == EJECT and is_instance_valid(scooter) else null
	ship.set_readout(readout_text(), Palette.AMBER if beats else PLATE_SHORT, anchor, 2.5 if anchor != null else Requisition.PLATE_LIFT)


func _cockpit_exposed() -> bool:
	if charge_coming():
		return false
	# Not before a ram counts, and a ball behind him can hold him in the wall longer than he is open.
	return staggered() or stunned() and clock >= _ram_from and clock < float(_charge.get("shut_at", INF))


func backing_out() -> bool:
	return _backout.busy()


# Whether the green window stands open.
func exposed() -> bool:
	return _cockpit_exposed()


func _present_opening(delta: float) -> void:
	if not is_instance_valid(ship) or not is_instance_valid(arena):
		return
	var open := _cockpit_exposed()
	if open:
		_last_open = clock
	var seconds := maxf(stagger_left(), float(_charge.timer) if stunned() else 0.0)
	ship.step_cockpit(open, chunk_cracked(), seconds, delta)
	arena.step_lighting(phase, works.exposed() if phase == 1 else charge_coming(), delta)


func plate_reading() -> Dictionary:
	# The open cockpit takes no hit of its own, so it is never what the plate asks for.
	var reading := {"phase": phase if active() else 0, "open": false, "stuck": active() and works.stuck(),
		"line": "%d%s" % [phase, works.telling(phase)] if active() else ""}
	# He is lured from the wall. While the wall is about to burn, or burns, that order would lead into the fire.
	# A job is named only then: an empty one would wipe the order of a warden's fight.
	if active() and phase == 3 and hazards.any(_heats_bank):
		reading.job = "leave_wall"
	elif active() and _runs_twice():
		reading.job = "bait_twice"
	return reading


static func _heats_bank(h: Variant) -> bool:
	return is_instance_valid(h) and h is BankFlood and h.age < h.warn_seconds + h.live_seconds - BankFlood.CRUST_S


# Whether the player could gain something now: not while he is down, turns to the next phase or warns.
func _open_to_gain() -> bool:
	return not (_in_transition() or stunned() or staggered() or active_hazards().any(func(h): return not h.is_live()))


# A shot, or the ball itself, at the admiral on his chair.
func _at_admiral(from: Vector3, to: Vector3) -> void:
	if state == FIGHT and works != null:
		var ball: Vector3 = ctx.player.shown_position()
		works.hit_admiral(from, to, ball, _counts(ball))


# What a hit counts on now. Before the first load hangs it is the machine that will lift it.
func _counts(ball: Vector3) -> Node3D:
	if phase == 2:
		return _wheel_to_show()
	var near_load := works.nearest(ball, 1) if phase == 1 else null
	return near_load if near_load != null else ship.hull


func charge_coming() -> bool:
	return state == FIGHT and phase == 3 and _charge.get("state", "") in [CHARGE_BRACE, CHARGE_RUN]


# The wheel to show: the nearest one that stands dry, with a dry straight way to it. None while all lie in the red.
func _wheel_to_show() -> Node3D:
	if clock < _wheel_look and (_wheel == null or _wheel.visible):
		return _wheel
	_wheel_look = clock + WHEEL_LOOK_S
	var ball: Vector3 = ctx.player.shown_position()
	var by_way: Array = works.vents.filter(func(vent): return vent.visible and _way_is_dry(ball, vent.global_position))
	by_way.sort_custom(func(a, b): return a.global_position.distance_squared_to(ball) < b.global_position.distance_squared_to(ball))
	if not _wheel in by_way or by_way[0].global_position.distance_to(ball) + WHEEL_NEARER < _wheel.global_position.distance_to(ball):
		_wheel = by_way[0] if not by_way.is_empty() else null
	_wheel_from = INF if _wheel == null else minf(_wheel_from, clock)
	return _wheel


# Whether the player still waits for a way to a wheel. In the middle of the bowl every way crosses every ring.
func _way_out_due() -> bool:
	return _wheel_to_show() == null or clock < _wheel_from + WAY_OUT_S


# Where the sign at the edge of the picture leads in the second phase: to the next wheel, also while it lies in the
# red, for the machine in the middle is no place to wait. Null: to the machine.
func whereabouts() -> Variant:
	if state != FIGHT or phase != 2:
		return null
	var wheel: Node3D = _wheel if is_instance_valid(_wheel) and _wheel.visible else works.nearest(ctx.player.shown_position(), 2)
	if wheel == null:
		return null
	return wheel.global_position + Vector3.UP * SIGN_LIFT_M


func _way_is_dry(from: Vector3, to: Vector3) -> bool:
	var steps := maxi(1, ceili((to - from).slide(Vector3.UP).length() / WHEEL_STEP))
	return range(steps + 1).all(func(i): return not _is_red(from.lerp(to, float(i) / steps), from))


# Iron that burns, or whose mark lies already, and a crate's mark. The crate over the ball itself does not count: every
# way leads out of it.
func _is_red(at: Vector3, ball: Vector3) -> bool:
	var out: float = arena.radius_of(at)
	if not _reprise.is_empty() and bool(_reprise["cued"]) and not works.cooled(at):
		var band := _slag_band(int(_reprise["turn"]))
		if out >= band.x and out <= band.y:
			return true
	for h in hazards:
		if not is_instance_valid(h) or h.is_done() or h.shape != Hazard.Shape.ANNULUS:
			continue
		if h.attack_id == Toss.ATTACK and h.contains(ball):
			continue
		var off: float = (at - h.centre).slide(Vector3.UP).length()
		if off >= h.r_in and off <= h.r_out and not (h.excluded.is_valid() and h.excluded.call(at)):
			return true
	return false


func plate_targets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if state == EJECT and is_instance_valid(scooter):
		out.append({"at": _drawn_at(scooter), "what": "scooter", "show_tag": scooter_landed()})
	elif _ram_counts():
		out.append({"at": _drawn_at(ship.hull) + Vector3.UP * Requisition.HULL.y * 0.5, "what": "ram", "show_tag": true})
	elif state == FIGHT and phase < 3:
		var target := works.nearest(ctx.player.shown_position(), 1) if phase == 1 else _wheel_to_show()
		if is_instance_valid(target) and target.visible:
			out.append({"at": _drawn_at(target), "what": "magnet" if phase == 1 else "cap", "show_tag": false})
	return out


# Where the picture shows it this frame, not where the last physics step left it.
static func _drawn_at(node: Node3D) -> Vector3:
	return node.get_global_transform_interpolated().origin if node.is_inside_tree() else node.global_position


func objective_text() -> String:
	return ""


func live_plating() -> float:
	if state == EJECT or state == DEFEATED:
		return 0.0
	return hull_plating_now()


func live_punch() -> float:
	return ram_punch_now() if charging() else ctx.flow.punch_now()


func ram_punch_now() -> float:
	var spawner = ctx.spawner
	if spawner != null and spawner.has_method("ram_punch_now"):
		return spawner.ram_punch_now()
	if spawner == null or not spawner.has_method("punch_of") or ctx.player.speed_tier() < 1:
		return 0.0
	return spawner.punch_of("ram", ctx.player.planar_velocity().length())


func ground_height_at(point: Vector3) -> float:
	if is_instance_valid(arena):
		return arena.ground(point)
	if ctx.terrain != null and ctx.terrain.has_method("height"):
		return ctx.terrain.height(point.x, point.z)
	return point.y


func tint_for(target, suggested: String) -> String:
	if target.role == "hull" and phase == 1 and suggested == "slate":
		return "guarded"
	if target.role == "hull" and charging():
		return "amber" if ram_punch_now() >= hull_plating_now() else "slate"
	return suggested


func _publish(signal_name: String, args: Array = []) -> void:
	if ctx.events.has_signal(signal_name):
		ctx.events.callv("emit_signal", [signal_name] + args)


func _row(kind: String) -> Dictionary:
	var kinds = load("res://src/core/event_kinds.gd")
	return kinds.ROWS.get(kind, {})


func _discover(id: String, at: Vector3) -> void:
	if ctx.codex != null and ctx.codex.has_method("mark_discovered"):
		ctx.codex.mark_discovered(id, at)
