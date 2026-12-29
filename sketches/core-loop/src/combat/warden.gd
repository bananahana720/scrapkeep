extends "res://src/combat/enemy.gd"

const MOUNT_SPEED_MAX: float = preload("res://src/movement/contact.gd").SOFT_CAP_SPEED
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const WardenLook := preload("res://src/combat/warden_look.gd")
const WardenKit := preload("res://src/combat/warden_kit.gd")
const CoreDischarge := preload("res://src/combat/core_discharge.gd")
const Roster := preload("res://src/combat/roster.gd")
const Habits := preload("res://src/combat/habits.gd")
const FieldTools := preload("res://src/core/field_tools.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const Augments := preload("res://src/movement/augments.gd")
const MonsterHeft := preload("res://src/combat/monster_heft.gd")
const TelegraphRecord := preload("res://src/combat/telegraph_record.gd")
const HotFloor := preload("res://src/combat/hot_floor.gd")
const PitFight := preload("res://src/combat/pit_fight.gd")
const WardenSolid := preload("res://src/combat/warden_solid.gd")

signal counter_hit(amount: float, shove: Vector3)

const HALF_HEIGHT := 1.6
# How long his finished body lies after his death. His own row may ask for another time with "lies_s", and INF is until the stage goes.
const LIES_S := 8.0
const RADIUS := 2.8
const DEFAULT_REACH := 30.0
const PULSE_CYCLE := 6.0
const PULSE_TELEGRAPH := 2.0
const PULSE_LIFT := 10.0
const REST_FLOOR := 1.0
const CORE_RADIUS := 6.0
const LIFT_REACH_UP := 8.0
const GUARD_RESPAWN := 10.0
const GUARD_OFFSET := 9.0
const GUARD_RACK_POSTURE := 25.0
const COUNTER_DAMAGE := [5.0, 7.0, 7.0, 9.0, 9.0, 11.0]
const FAMILY_POINT_RADIUS := 1.3
const FAMILY_REACH := 3.2
const FAMILY_POINTS := {Roster.REACTOR: "core", Roster.SWARM: "queen", Roster.MIND: "lens"}
const CONTACT_KINDS := ["stomp", "slam"]
const VARIANTS := ["", "meltdown", "brood", "choir"]
const VARIANT_FAMILIES := {"meltdown": Roster.REACTOR, "brood": Roster.SWARM, "choir": Roster.MIND}
const MELTDOWN_WINDOW := 1.5
const SLAG_LENGTH := 14.0
const SLAG_WIDTH := 4.0
const SLAG_SECONDS := 6.0
const SLAG_WARN := 1.0
const SLAG_HOP_HEIGHT := 8.0
const ADAPT_CYCLE := 8.0
const CHOIR_RADIUS := 1.6
const CHOIR_BRACE_MULT := 1.6
const MOUNTINGS := {"reactor:": "dam_face", "reactor:meltdown": "flume", "swarm:": "headframe",
		"swarm:brood": "sinkhole", "mind:": "under_island", "mind:choir": "spires"}
const SHRUG_DELAYS := {"under_island": 1.2}
# How strongly the ball tells that its weight took a second piece, or only spared a step of the round.
const HEAVY_TOLD := 0.6
const MIDDLING_TOLD := 0.35
const CENTRE_BITE := 0.5
const HARDPOINTS := [Vector3(0.0, HALF_HEIGHT, 0.0), Vector3(RADIUS, 0.0, 0.0), Vector3(-RADIUS, 0.0, 0.0)]

static var warned_variants := {}
# Godot main-thread load() of warden_swarm.gd stalls ~20 ms; pre-request on loader thread.
static var _drivers_requested := false
# path -> true while asked for and not yet taken, then path -> the script, kept for the session.
static var _driver_asks := {}
static var _drivers := {}


static func reset_for_tests() -> void:
	warned_variants.clear()
	_drivers_requested = false
	BackgroundLoads.drop_claims(_driver_asks)
	_driver_asks.clear()
	_drivers.clear()

var stage := 1
# Its helpers pay an upgrade only when the player had a hand in their fall.
var grows_by_hand := true
var reach := DEFAULT_REACH
var pulses := 0
var counters := 0
var last_pulse_lifted := false
# Which of its attacks the blow it deals belongs to; the blow carries the name on.
var landed_attack := ""
var min_pulse_telegraph := INF
var family := Roster.REACTOR
var fleet
var guard
var family_opens := 0
var variant := ""
var slag_lanes: Array = []
var open_lens := 0
var braced_kinds: Array = []
var mounting := ""
var hardpoints: Array = []
var pulse_radius := DEFAULT_REACH
var shrug_delay := 0.0
var mount_driver = null
# Given by a fight that sends the ball from place to place: where to go now, from where the ball is.
var goal := Callable()
# What the goal line says while the guard holds, or empty for the usual words.
var guard_words := ""
# The place this fight sends the ball to is where its bolt lies.
var fetch_bolt := false
var home := Vector3.ZERO
var mount_velocity := Vector3.ZERO
var shrugs := 0
var harpoon_anchor := false

var _pulse_clock := 0.0
var _lost_peak := 0
var _cycle_lost := 0
var _charging := false
var _charge_time := 0.0
var _core_ring: Node3D
var _stagger_time := 0.0
var _counter_spent := false
var _counter_ring: Node3D
var _counter_time := 0.0
var _counter_instance := 0
var _counter_phase := ""
var _since_pulse := INF
var _discharge: CoreDischarge
var _look: Node3D
var _kit: Node3D
var _guard_wait := 0.0
var _charge_len := PULSE_TELEGRAPH
var _posture: BossPosture
var _armed := 0.0
var _judged := 0
var _guard_scatter_frame := -1
var _guard_paid_scatters := 0
var _slag_floor := HotFloor.new()
var _lens_clock := 0.0
var _mount_clock := 0.0
var _frozen_tick := -1
var _second_piece_in := 0.0
var _flaring := -1
var _shrug_left := -1.0
var _flare_picked := false
var _bitten := -1


func _harder(dial: String) -> float:
	return ChallengeDials.stage_mult(dial if dial != "" else "warden.pulse_damage", stage) * float(spec.get("hit_scale", 1.0))


func setup(target_ref, terrain_ref, root_ref, live_ref: Callable, _threat: float, spec_ref := {}) -> void:
	kind = "warden"
	_hero_dress_sig = -1
	_hero_dress_dirty = true
	_setup_common(target_ref, terrain_ref, root_ref, live_ref, spec_ref)
	_request_drivers()
	stage = spec.get("stage", 1)
	reach = spec.get("reach", DEFAULT_REACH)
	pulse_radius = DEFAULT_REACH if spec.get("park_landmark", false) else reach
	family = spec.get("family", Roster.warden_family(stage))
	variant = _read_variant(String(spec.get("variant", "")))
	mounting = String(spec.get("mounting", MOUNTINGS.get(family + ":" + variant, "")))
	hardpoints = hardpoints_for(spec)
	shrug_delay = float(spec.get("shrug_delay", SHRUG_DELAYS.get(mounting, 0.0)))
	mount_driver = _driver_or_null(spec.get("mount_driver"))
	set_harpoon_anchor(anchor_from(spec))
	if mount_driver == null and harpoon_anchor and not spec.has("mount_driver"):
		mount_driver = _kind_driver()
	var numbers: Dictionary = spec.get("posture", {})
	if variant == "meltdown" and not numbers.has("stagger_seconds"):
		numbers = numbers.duplicate()
		numbers["stagger_seconds"] = BossPosture.STAGGER_SECONDS * MELTDOWN_WINDOW
	_posture = BossPosture.new(numbers)
	faction = family
	fleet = spec.get("fleet")
	if family == Roster.SWARM and fleet != null:
		fleet.events().enemy_struck.connect(_on_guard_struck)
	plating = spec.get("plating", 30.0)
	_set_health(spec.get("hp", 400.0))
	scrap_value = 30 * stage
	weight = 1000.0
	radius = RADIUS
	half_height = HALF_HEIGHT
	if spec.get("park_landmark", false) and spec.has("anchor"):
		var anchor: Array = spec["anchor"]
		global_position = Vector3(float(anchor[0]), float(anchor[1]), float(anchor[2]))
	else:
		global_position = Vector3(global_position.x, terrain.height(global_position.x, global_position.z) + HALF_HEIGHT, global_position.z)
	home = global_position
	_build_body()
	if mount_driver != null and mount_driver.has_method("install"):
		mount_driver.install(self)
	PitFight.mark(self)


func state_name() -> String:
	return "charging" if _charging else "idle"


func is_charging() -> bool:
	return _charging


func pulse_clock() -> float:
	return _pulse_clock


func sync_charge_elapsed(elapsed: float) -> void:
	_charge_time = maxf(0.0, elapsed)


func posture_model() -> BossPosture:
	return _posture


func owned_materials() -> Array:
	var out := super()
	if _look != null and _look.has_method("owned_materials"):
		out.append_array(_look.owned_materials())
	if _kit != null and _kit.has_method("seam_material") and is_instance_valid(_kit.seam_material()):
		out.append(_kit.seam_material())
	return out


func look_node() -> Node3D:
	return _look


func kit_node() -> Node3D:
	return _kit


func hide_placeholder_body() -> void:
	if _look != null:
		_look.visible = false
	if _kit != null:
		_kit.visible = false


# A Warden that is part of its place is drawn there. Any other wears its body under itself.
func figure() -> Array:
	var drawn: Array = mount_driver.figure() if mount_driver != null and mount_driver.has_method("figure") else []
	return drawn if not drawn.is_empty() else [self]


func knock(_direction: Vector3, _force: float) -> void:
	pass


func seconds_since_pulse() -> float:
	return _since_pulse


func plating_for(hit_kind: String, part: String) -> float:
	if part == family_point() and family_open():
		return 0.0
	if family_open() and hit_kind in braced_kinds:
		return plating * CHOIR_BRACE_MULT
	return plating


func _read_variant(value: String) -> String:
	if value == "":
		return ""
	if value in VARIANTS and VARIANT_FAMILIES[value] == family:
		return value
	if not warned_variants.has(value):
		warned_variants[value] = true
		push_warning("warden: variant '%s' does not fit a %s Warden, reading it as ''" % [value, family])
	return ""


func weak_points() -> Array:
	var points := []
	if family_open():
		points.append({"id": family_point(), "at": family_point_at(), "radius": FAMILY_POINT_RADIUS})
	return points


func family_point() -> String:
	return FAMILY_POINTS.get(family, "core")


func family_point_at() -> Vector3:
	if mount_driver != null and mount_driver.has_method("open_point"):
		var held_out: Vector3 = mount_driver.open_point(self)
		if held_out.is_finite():
			return held_out
	if mount_driver != null and mount_driver.has_method("core_point"):
		return mount_driver.core_point()
	var at: Vector3 = global_position + (_kit.point_offset() if _kit != null else Vector3.UP * 4.0)
	if variant == "choir":
		at += (Vector3.RIGHT * CHOIR_RADIUS).rotated(Vector3.UP, open_lens * TAU / 3.0)
	return at


# The one place the ball should go to now, or INF for none. Null: the machine is the mark.
func where_now() -> Variant:
	if goal.is_valid():
		return goal.call(target.shown_position()) if not _dead else null
	return mount_driver.where_now(self) if mount_driver != null and mount_driver.has_method("where_now") else null


# Whether the water at that place runs now. Null: the way there is not water.
func where_open() -> Variant:
	return mount_driver.where_open(self) if mount_driver != null and mount_driver.has_method("where_open") else null


# Where the ball has to meet it. A place's machine names it when that is not the family's point.
func strike_point_at() -> Vector3:
	return mount_driver.strike_point() if _machine_runs() and mount_driver.has_method("strike_point") else family_point_at()


# Whether the way to that place should be kept clear: from the first sign that it will open until it has shut.
# Null: this Warden gives no such sign.
func where_clears() -> Variant:
	return mount_driver.where_clears(self) if mount_driver != null and mount_driver.has_method("where_clears") else null


func family_open() -> bool:
	return _posture.staggered


func replace_posture(next) -> void:
	for property in _posture.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			next.set(property.name, _posture.get(property.name))
	next.mounted_warden = weakref(self)
	_posture = next


func on_guard_scattered(swarm, _at: Vector3) -> void:
	if swarm == guard and family == Roster.SWARM:
		_guard_scatter_frame = Engine.get_physics_frames()


func _on_guard_struck(enemy: Node3D, hit_kind: String, force: float) -> void:
	if hit_kind != "ram" or guard == null or not is_instance_valid(enemy):
		return
	if enemy.get("swarm") != guard or not guard.following() \
			or _guard_scatter_frame != Engine.get_physics_frames() or guard.scatters <= _guard_paid_scatters:
		return
	if SpeedTier.of(force, target.tuning.tier_cruise()) < SpeedTier.CRUISE:
		return
	_guard_paid_scatters = guard.scatters
	_apply_posture(judge_hit("guard_rack", 0.0, false, 0))


func _step_guard(delta: float) -> void:
	if fleet == null:
		return
	if guard != null and not guard.alive().is_empty():
		return
	if guard != null and variant == "brood" and guard_kind() == "lamp_swarm" and _guard_wait >= GUARD_RESPAWN:
		fleet.discover("brood_dark", global_position)
	_guard_wait -= delta
	if _guard_wait > 0.0:
		return
	_guard_wait = GUARD_RESPAWN
	var out := flat_to_ball()
	var at := global_position + (out.normalized() if out.length() > 0.1 else Vector3.FORWARD) * GUARD_OFFSET
	guard = fleet.spawn_guard(global_position, terrain.drop_point(at.x, at.z, 1.4), guard_kind())
	_guard_scatter_frame = -1
	_guard_paid_scatters = 0


func guard_kind() -> String:
	if variant == "brood" and fleet != null and fleet.makes("lamp_swarm"):
		return "lamp_swarm"
	return "swarm_remnant"


func contact_part(ball: Vector3, hit_kind: String) -> String:
	if family_open() and family != Roster.MIND and hit_kind in CONTACT_KINDS \
			and Vector2(ball.x - global_position.x, ball.z - global_position.z).length() <= FAMILY_REACH:
		return family_point()
	return ""


func on_struck(hit_kind: String, part: String, result: Dictionary) -> void:
	if variant == "choir" and family_open() and not braced_kinds.is_empty() and not hit_kind in braced_kinds and fleet != null:
		fleet.discover("choir_switch", family_point_at())
	var weak_judge = spec.get("weak_judge")
	if weak_judge is Callable and weak_judge.is_valid() and not staggered():
		result = weak_judge.call(result, part, hit_kind)
	if staggered() and _machine_runs() and mount_driver.has_method("machine_blow"):
		result = mount_driver.machine_blow(result, hit_kind)
	_judged += 1
	_apply_posture(result)
	_judged -= 1


func _physics_process(delta: float) -> void:
	_update_flash(delta)
	_pose(delta)
	if _frozen_tick != Engine.get_physics_frames():
		_step_encounter(delta)
	if _solid != null:
		_solid_waited += delta
		if _solid_waited + delta > FAR_SOLID_S + 0.0001 or target == null \
				or global_position.distance_squared_to(target.shown_position()) < FAR_SOLID_M * FAR_SOLID_M:
			_solid.follow()
			_solid_waited = 0.0


# The open core and park machinery keep stage time even while a hit holds the pose.
func advance_frozen_time(delta: float) -> void:
	if is_hitstop_frozen() and (staggered() or spec.get("park_landmark", false)):
		_frozen_tick = Engine.get_physics_frames()
		_step_encounter(delta)


func _step_encounter(delta: float) -> void:
	if not _in_play() or target == null:
		return
	if _second_piece_in > 0.0:
		_second_piece_in -= delta
		if _second_piece_in <= 0.0:
			_second_piece_in = 0.0
			_break_second_piece()
	_since_pulse += delta
	_step_mounting(delta)
	_hook("step", [self, delta])
	var inside := _flat_to_ball().length() <= reach
	_step_posture(delta)
	if family == Roster.SWARM and not _machine_runs():
		_step_guard(delta)
	if not (_is_mounted_dam() or _is_mounted_flume() or _is_moored_isle()):
		_step_pulse(delta, inside)
	_step_shrug(delta)
	_step_slag(delta)
	_step_choir(delta)
	# A fight with a light of its own for the place to hit wants no second one.
	var own_light: bool = mount_driver != null and mount_driver.has_method("open_point")
	_discharge.step(delta, charge_fraction(), staggered() and not own_light, open_share())
	if _discharge.visible:
		_discharge.global_position = family_point_at()


func _step_slag(delta: float) -> void:
	for lane in slag_lanes.duplicate():
		lane["left"] = float(lane["left"]) - delta
		lane["age"] = float(lane["age"]) + delta
		if lane["phase"] == PHASE_WINDUP:
			if is_instance_valid(lane["node"]):
				lane["node"].set_progress(float(lane["age"]) / SLAG_WARN)
			if float(lane["age"]) >= SLAG_WARN:
				_slag_phase(lane, PHASE_STRIKE)
		if float(lane["left"]) <= 0.0:
			_slag_phase(lane, PHASE_RECOVER)
			if is_instance_valid(lane["node"]):
				lane["node"].queue_free()
			slag_lanes.erase(lane)
	var ball_state = target.get("state") if target != null and not staggered() and not slag_lanes.is_empty() else null
	if ball_state != null and not ball_state.on_floor() and fleet != null and _over_slag(_ball()):
		fleet.discover("slag_hop", _ball())
	var touching: bool = ball_state != null and ball_state.on_floor() and _slag_burns(_ball())
	if _slag_floor.step(delta, touching):
		deal_big_hit(Vector3.ZERO, "warden.slag_damage")


func _is_mounted_dam() -> bool:
	return spec.get("park_landmark", false) and family == Roster.REACTOR and mounting == "dam_face"


# The Wardens of the first two parks are built of the works they hang in, and wear no body. `at` is where a Warden hangs.
static func wears_works(at: String) -> bool:
	return at in ["dam_face", "flume"]


func _is_mounted_flume() -> bool:
	return spec.get("park_landmark", false) and variant == "meltdown"


# A fight whose blows are none of the called ones offers no call.
func takes_calls() -> bool:
	return not _is_moored_isle()


func _is_moored_isle() -> bool:
	return spec.get("park_landmark", false) and mounting == "under_island"


func in_slag(point: Vector3) -> bool:
	for lane in slag_lanes:
		var node = lane["node"]
		if is_instance_valid(node) and node.contains(Vector3(point.x, node.ground_under(node.terrain, point), point.z)):
			return true
	return false


func _slag_burns(point: Vector3) -> bool:
	for lane in slag_lanes:
		if lane["phase"] == PHASE_STRIKE and is_instance_valid(lane["node"]) and lane["node"].contains(point):
			return true
	return false


func _over_slag(point: Vector3) -> bool:
	for lane in slag_lanes:
		var node = lane["node"]
		if lane["phase"] != PHASE_STRIKE or not is_instance_valid(node):
			continue
		var ground: float = node.ground_under(node.terrain, point)
		if point.y - ground <= SLAG_HOP_HEIGHT and node.contains(Vector3(point.x, ground, point.z)):
			return true
	return false


func _slag_phase(lane: Dictionary, phase: String) -> void:
	if lane["phase"] == phase:
		return
	lane["phase"] = phase
	if phase == PHASE_STRIKE and not _dead:
		_strike_frames = STRIKE_FRAMES
	var node = lane["node"]
	var geometry: Dictionary = node.descriptor() if is_instance_valid(node) else {}
	attack_phase.emit({"instance": lane["instance"], "row": "W01", "owner": kind, "phase": phase,
		"committed": not geometry.is_empty(), "progress": 1.0 if phase != PHASE_WINDUP else 0.0,
		"geometry": geometry, "at": lane["from"]})


func _leave_slag() -> void:
	var origin := global_position
	if mount_driver != null and mount_driver.has_method("lane_origin"):
		origin = mount_driver.lane_origin(self)
	var out := Vector3.ZERO
	if target != null:
		var ball: Vector3 = target.ball_position()
		out = Vector3(ball.x - origin.x, 0.0, ball.z - origin.z)
	var dir := out.normalized() if out.length() > 0.1 else Vector3.FORWARD
	var node := Telegraph.lane(world_root, terrain, Threat.Type.LANE, origin, dir, SLAG_LENGTH, SLAG_WIDTH)
	node.struck_by = kind
	node.set_progress(0.0)
	_attack_serial += 1
	var lane := {"from": origin, "dir": dir, "length": SLAG_LENGTH, "width": SLAG_WIDTH,
			"left": SLAG_SECONDS, "age": 0.0, "phase": "", "instance": _attack_serial, "node": node}
	slag_lanes.append(lane)
	_slag_phase(lane, PHASE_WINDUP)


func advance_choir_clock(delta: float) -> void:
	if variant == "choir" and not staggered() and delta > 0.0:
		_lens_clock += delta


func _step_choir(delta: float) -> void:
	if variant != "choir" or staggered():
		return
	_lens_clock += delta
	while _lens_clock >= ADAPT_CYCLE:
		_lens_clock -= ADAPT_CYCLE
		open_lens = (open_lens + 1) % 3
		_emit_faction_event("W06", family_point_at())


func _emit_ring_phase(id: int, row: String, phase: String, progress: float, ring: Node3D) -> void:
	if row == "" or id <= 0:
		return
	var geometry: Dictionary = ring.descriptor() if is_instance_valid(ring) else {}
	attack_phase.emit({"instance": id, "row": row, "owner": kind, "phase": phase,
		"committed": not geometry.is_empty(), "progress": progress, "geometry": geometry, "at": global_position})


func _emit_faction_event(row: String, at: Vector3) -> void:
	_attack_serial += 1
	var id := _attack_serial
	for phase in [PHASE_STRIKE, PHASE_RECOVER]:
		attack_phase.emit({"instance": id, "row": row, "owner": kind, "phase": phase,
			"committed": true, "progress": 1.0, "geometry": {}, "at": at})


func hardpoint_at(index: int) -> Vector3:
	return global_position + (hardpoints[index] as Vector3)


func anchor_point(point: Vector3, from = null) -> Vector3:
	if mount_driver != null and mount_driver.has_method("grip_point"):
		return mount_driver.grip_point()
	if from is Vector3:
		var bite := point - global_position
		_bitten = _nearest_hardpoint(bite if bite.length() > CENTRE_BITE else (from as Vector3) - global_position)
	if _bitten < 0 or _bitten >= hardpoints.size():
		_bitten = _nearest_hardpoint(point - global_position)
	return hardpoint_at(_bitten)


func anchor_velocity() -> Vector3:
	if mount_driver != null and mount_driver.has_method("grip_velocity"):
		return mount_driver.grip_velocity().limit_length(MOUNT_SPEED_MAX)
	return mount_velocity


# The hook means this Warden before the small machines around it. One whose fight says when it lies open is no target
# for the hook until then, and it may say that apart.
func draws_hook() -> bool:
	if mount_driver != null and mount_driver.has_method("draws_hook"):
		return mount_driver.draws_hook()
	return mount_driver == null or not mount_driver.has_method("laid_open") or mount_driver.laid_open()


# Its fight has marked the place where the hook belongs now, and the hook can use it. See Harpoon._marked_first().
func marks_hook() -> bool:
	return mount_driver != null and mount_driver.has_method("marks_hook") and mount_driver.marks_hook(self)


# In such a fight the ball rolls right through the Warden, so a hook on it never turns the ball.
func hook_keeps_line() -> bool:
	return mount_driver != null and mount_driver.has_method("laid_open")


# What only a held pull opens. Empty: this one asks for none. "there": there is something to pull, lit or dark. "on": the hook is
# in it. "share": how far this pull has come, 1 when it is done. "let_go": it is done and waits for the release.
# "times": pulls done in this fight. "dark": a pull does nothing now, whatever the key does. "comes_back": and that ends by itself.
# "turn": the ball swings the wrong way round, and this is where it has to go. Zero while it does not.
func held_pull() -> Dictionary:
	return mount_driver.held_pull(self) if mount_driver != null and mount_driver.has_method("held_pull") else {}


var _hook_staggered := false
var _hook_chunks := -1


func _hook(method: String, args: Array) -> void:
	if mount_driver != null and mount_driver.has_method(method):
		mount_driver.callv(method, args)


# A Warden whose fight waits until the player has it before them says so here. Every other one is always ready.
func in_sight_of(ball: Vector3) -> bool:
	return mount_driver == null or not mount_driver.has_method("in_sight_of") or mount_driver.in_sight_of(self, ball)


# The same for its announcement: one that must be seen for it says whether it is.
func in_plain_view() -> bool:
	return mount_driver == null or not mount_driver.has_method("in_plain_view") or mount_driver.in_plain_view(self)


func _charge_allowed() -> bool:
	var gate = spec.get("charge_allowed")
	if gate is Callable and gate.is_valid() and not gate.call():
		return false
	if mount_driver == null or not mount_driver.has_method("charge_allowed"):
		return true
	return mount_driver.charge_allowed(self) == true


func _hook_posture() -> void:
	if _hook_chunks < 0:
		_hook_chunks = _posture.chunks
	if _posture.staggered != _hook_staggered:
		_hook_staggered = _posture.staggered
		_hook("on_stagger", [self, _hook_staggered])
	if _posture.chunks < _hook_chunks:
		_hook_chunks = _posture.chunks
		_hook("on_chunk_lost", [self, _hook_chunks])
	_hook_chunks = _posture.chunks


static func _driver_path(fam: String) -> String:
	return "res://src/combat/warden_%s.gd" % fam


static func _request_drivers() -> void:
	if _drivers_requested:
		return
	_drivers_requested = true
	for fam in Roster.WARDEN_FAMILIES:
		var path := _driver_path(fam)
		if ResourceLoader.exists(path) and not ResourceLoader.has_cached(path):
			BackgroundLoads.claim(_driver_asks, path)
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and not _driver_asks.is_empty() and not tree.process_frame.is_connected(_keep_drivers):
		tree.process_frame.connect(_keep_drivers)


# Each driver is taken as it arrives, so the door is left holding no ask.
static func _keep_drivers() -> void:
	for path: String in _driver_asks.keys():
		if BackgroundLoads.status(path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_keep_driver(path)
	if _driver_asks.is_empty():
		(Engine.get_main_loop() as SceneTree).process_frame.disconnect(_keep_drivers)


static func _keep_driver(path: String) -> void:
	var script := BackgroundLoads.take_claimed(_driver_asks, path)
	if script != null:
		_drivers[path] = script


# A driver still on its way is joined here, through the door.
static func _driver_script(path: String) -> Resource:
	if _driver_asks.has(path):
		_keep_driver(path)
	return _drivers[path] if _drivers.has(path) else load(path)


func _kind_driver() -> Variant:
	if _is_mounted_flume():
		return preload("res://src/combat/warden_flume.gd").new()
	if _is_mounted_dam():
		return preload("res://src/combat/warden_dam.gd").new()
	if _is_moored_isle():
		return preload("res://src/combat/warden_islands.gd").new()
	var path := _driver_path(family)
	if not ResourceLoader.exists(path):
		return null
	var script = _driver_script(path)
	if not script is GDScript:
		return null
	return _driver_or_null(script.new())


func set_mount_driver(driver) -> void:
	mount_driver = _driver_or_null(driver)
	_mount_clock = 0.0


static func anchor_from(spec_in: Dictionary) -> bool:
	var value = spec_in.get("harpoon_anchor", false)
	return value is bool and value


# The authored body keeps its sockets when a line can latch or release.
func uses_anchor_body() -> bool:
	return anchor_from(spec)


func set_harpoon_anchor(on: bool) -> void:
	harpoon_anchor = on
	if on:
		add_to_group(Augments.ANCHOR_GROUP)
	elif is_in_group(Augments.ANCHOR_GROUP):
		remove_from_group(Augments.ANCHOR_GROUP)


static func _driver_or_null(driver) -> Variant:
	if is_instance_valid(driver) and driver.has_method("mount_offset"):
		return driver
	return null


func lined_hardpoint() -> int:
	var kit = target.get("kit") if target != null else null
	if kit == null or not kit.hooked or not kit.on_body or kit.anchor_body != self:
		return -1
	if kit.line_state != Augments.LINE_LATCHED or _bitten >= hardpoints.size():
		return -1
	return _bitten


func shrug_flare() -> float:
	if _flaring < 0:
		return 0.0
	return 1.0 if _shrug_left >= 0.0 else maxf(charge_fraction(), 0.01)


func flaring_hardpoint() -> int:
	return _flaring


static func hardpoints_for(spec_in: Dictionary) -> Array:
	var count_in = spec_in.get("hardpoints", HARDPOINTS.size())
	var count := HARDPOINTS.size()
	if count_in is int or count_in is float:
		count = clampi(int(count_in), 1, HARDPOINTS.size())
	var offsets_in = spec_in.get("hardpoint_offsets", HARDPOINTS.slice(0, count))
	var offsets: Array = []
	if offsets_in is Array:
		for entry in offsets_in:
			var point = _offset_of(entry)
			if point != null:
				offsets.append(point)
	if offsets.is_empty():
		return HARDPOINTS.duplicate()
	return offsets


static func _offset_of(entry) -> Variant:
	if entry is Vector3:
		return entry
	if entry is Array and entry.size() == 3:
		for n in entry:
			if not (n is int or n is float):
				return null
		return Vector3(float(entry[0]), float(entry[1]), float(entry[2]))
	return null


func _nearest_hardpoint(offset: Vector3) -> int:
	var best := 0
	for i in hardpoints.size():
		if offset.distance_to(hardpoints[i]) < offset.distance_to(hardpoints[best]):
			best = i
	return best


var _mount_home := Vector3.INF


func _step_mounting(delta: float) -> void:
	if mount_driver == null or delta <= 0.0:
		mount_velocity = Vector3.ZERO
		return
	_mount_clock += delta
	var offset = mount_driver.mount_offset(self, _mount_clock)
	if not offset is Vector3:
		mount_velocity = Vector3.ZERO
		return
	var before := global_position
	global_position = home + offset
	var shift := global_position - before
	var placed := _mount_home != home or _mount_clock <= delta
	_mount_home = home
	mount_velocity = Vector3.ZERO if placed else (shift / delta).limit_length(MOUNT_SPEED_MAX)
	var flat := Vector3(shift.x, 0.0, shift.z)
	if flat.length_squared() > 0.0:
		_carry_ring(telegraph(), flat)
		_carry_ring(_core_ring, flat)


# Where its mount puts it right now, for whoever brings it there.
func stand_point() -> Vector3:
	var offset = mount_driver.mount_offset(self, _mount_clock) if mount_driver != null else Vector3.ZERO
	return home + offset if offset is Vector3 else home


func _carry_ring(ring: Node3D, flat: Vector3) -> void:
	if not is_instance_valid(ring):
		return
	ring.center += flat
	ring.global_position += flat


func _step_shrug(delta: float) -> void:
	if _flaring >= 0 and lined_hardpoint() != _flaring:
		_flaring = -1
		_shrug_left = -1.0
	if _shrug_left < 0.0 or staggered():
		return
	_shrug_left -= delta
	if _shrug_left <= 0.0:
		_shrug()


func _shrug() -> void:
	var flared := _flaring
	_flaring = -1
	_shrug_left = -1.0
	if flared < 0 or lined_hardpoint() != flared or not target.has_method("cut_line"):
		return
	target.cut_line("shrugged")
	_hook("on_shrug", [self])
	shrugs += 1


func pulse_lands_within(delta: float) -> bool:
	return _charging and _charge_time + delta >= _charge_len


func _step_pulse(delta: float, inside: bool) -> void:
	if staggered():
		_step_counter(delta)
		return
	_end_counter()
	if _charging:
		_charge_time += delta
		if _flaring < 0 and not _flare_picked:
			_flaring = lined_hardpoint()
			_flare_picked = _flaring >= 0
		var ring := telegraph()
		if ring != null:
			ring.set_progress(_charge_time / _charge_len)
		if is_instance_valid(_core_ring):
			_core_ring.set_progress(_charge_time / _charge_len)
		if pulse_lands_within(0.0):
			_pulse()
		return
	if not inside:
		return
	_pulse_clock += delta
	var first_tilt_due := mount_driver != null and family == Roster.MIND and pulses == 0 and family_opens > 0
	if (first_tilt_due or _pulse_clock + 0.000001 >= pulse_rest()) and _charge_allowed():
		_charging = true
		_charge_time = 0.0
		_charge_len = pulse_telegraph(stage)
		_flaring = lined_hardpoint()
		_flare_picked = _flaring >= 0
		if _strikes_relay():
			_charge_len = mount_driver.MARK_S
			_commit_ring(Threat.Type.INSTANT, mount_driver.aim(self), mount_driver.MARK_M, 3.0, Palette.HAZARD)
			var crossing: Vector3 = mount_driver.crossing(self)
			if crossing.is_finite():
				_core_ring = Telegraph.ring(world_root, terrain, Threat.Type.INSTANT, crossing, mount_driver.MARK_M, 3.0)
				_core_ring.struck_by = kind
		else:
			_commit_ring(Threat.Type.INSTANT, global_position, pulse_radius, LIFT_REACH_UP, Palette.SAND)
			_core_ring = Telegraph.ring(world_root, terrain, Threat.Type.INSTANT, global_position, CORE_RADIUS)
			_core_ring.struck_by = kind
			_core_ring.owner_voice = String(Roster.faction(family)["voice"]) if family != Roster.MIND else ""
		_facts_manage(telegraph())
		if family == Roster.REACTOR and fleet != null:
			fleet.events().vent_charging.emit(global_position, _charge_len)
		_hook("on_charge", [self, _charge_len])


func _step_counter(delta: float) -> void:
	if spec.get("colossal", false) or counter_damage(stage) <= 0.0 or _machine_runs():
		return
	# The counter answers a ball that hammers the open core. Here the machine takes the piece before one could land.
	if spec.get("strike_relay", false):
		return
	_stagger_time += delta
	if is_instance_valid(_counter_ring):
		_counter_time += delta
		var charge := counter_telegraph(stage)
		_counter_ring.set_progress(_counter_time / charge)
		if _counter_time >= charge:
			if not _dead:
				_strike_frames = STRIKE_FRAMES
			_emit_ring_phase(_counter_instance, _facts_row(false), PHASE_STRIKE, 1.0, _counter_ring)
			_counter_phase = PHASE_STRIKE
			if _counter_ring.contains(_ball()):
				target.crowd_control("warden_counter", Vector3.UP * PULSE_LIFT / get_physics_process_delta_time())
				counter_hit.emit(counter_damage(stage), Vector3.ZERO)
			_cancel_counter(false)
		return
	if _counter_spent or _stagger_time < counter_delay(stage):
		return
	_counter_spent = true
	_counter_time = 0.0
	counters += 1
	var escalation := mini(2, BossPosture.CHUNKS - chunks_left())
	var reach_bonus := {"meltdown": 2.0, "brood": 1.0, "choir": 1.5}
	var radius_m := CORE_RADIUS + 0.75 * escalation + float(reach_bonus.get(variant, 0.0))
	_counter_ring = Telegraph.ring(world_root, terrain, Threat.Type.INSTANT, global_position, radius_m)
	_counter_ring.struck_by = kind
	_counter_ring.owner_voice = String(Roster.faction(family)["voice"]) if family != Roster.MIND else ""
	_attack_serial += 1
	_counter_instance = _attack_serial
	_counter_phase = PHASE_WINDUP
	_emit_ring_phase(_counter_instance, _facts_row(false), PHASE_WINDUP, 0.0, _counter_ring)
	if family == Roster.REACTOR and fleet != null:
		fleet.events().vent_charging.emit(global_position, counter_telegraph(stage))


func _end_counter() -> void:
	_cancel_counter(true)
	_stagger_time = 0.0
	_counter_spent = false


func _cancel_counter(cancel := true) -> void:
	if _counter_instance > 0:
		var closing := PHASE_CANCELLED if (cancel or _dead or _counter_phase == PHASE_WINDUP) else PHASE_RECOVER
		_emit_ring_phase(_counter_instance, _facts_row(false), closing, 1.0 if closing == PHASE_RECOVER else clampf(_counter_time / maxf(counter_telegraph(stage), 0.001), 0.0, 1.0), _counter_ring)
		_counter_instance = 0
		_counter_phase = ""
	if is_instance_valid(_counter_ring):
		_counter_ring.queue_free()
	_counter_ring = null


static func counter_damage(at_stage := 0) -> float:
	const KEY := "warden.counter_damage_by_stage"
	if at_stage < 1 or at_stage > COUNTER_DAMAGE.size():
		return 0.0
	# ChallengeDials returns constant defaults and builds fresh arrays for explicit overrides, including zero.
	if ChallengeDials.value(KEY).is_read_only():
		return COUNTER_DAMAGE[at_stage - 1]
	return ChallengeDials.by_stage_or(KEY, at_stage, 0.0)


static func counter_telegraph(at_stage := 0) -> float:
	return maxf(ChallengeDials.TELL_FLOOR, ChallengeDials.by_stage_or("warden.counter_telegraph_by_stage", at_stage, 0.8))


static func counter_delay(at_stage := 0) -> float:
	const KEY := "warden.counter_delay_by_stage"
	if ChallengeDials.value(KEY).is_read_only():
		return 0.55
	return ChallengeDials.by_stage_or(KEY, at_stage, 1.0)


static func pulse_cycle(at_stage := 0) -> float:
	return ChallengeDials.floored(PULSE_CYCLE, ChallengeDials.stage_mult("warden.pulse_cycle", at_stage))


func chunk_count() -> int:
	return 3 if _is_mounted_dam() or _is_mounted_flume() or _is_moored_isle() else BossPosture.CHUNKS


# How far the piece in work is broken, 0..1, where the fight counts that itself.
func work() -> float:
	var done = spec.get("work")
	return done.call() if done is Callable and done.is_valid() else 0.0


func chunks_lost() -> int:
	_lost_peak = maxi(_lost_peak, chunk_count() - phase_chunks_left())
	return _lost_peak


func pulse_rest() -> float:
	# The first hop teaches a single strike. After the first delivery
	# the five seconds on a post hold two separate, fully warned strikes.
	if spec.get("strike_relay", false) and chunks_left() < BossPosture.CHUNKS:
		return REST_FLOOR
	return cycle_now() - pulse_telegraph(stage)


func cycle_now() -> float:
	var base := pulse_cycle(stage)
	var ratchet := ChallengeDials.by_stage_or("warden.pulse_ratchet_by_stage", stage, 1.0)
	return maxf(minf(base, pulse_telegraph(stage) + REST_FLOOR), base * pow(ratchet, _cycle_lost))


static func pulse_telegraph(at_stage := 0) -> float:
	var base := float(TelegraphRecord.window_of("W01").get("startup", PULSE_TELEGRAPH))
	return minf(base, pulse_cycle(at_stage))


# No blow opens this guard, only what the ball brings to its place.
func opened_by_machine() -> bool:
	return bool(spec.get("strike_relay", false)) and not staggered()


# The bolt is aimed by the mount driver. A Warden without one keeps the ordinary pulse.
func _strikes_relay() -> bool:
	return bool(spec.get("strike_relay", false)) and mount_driver != null


func _pulse() -> void:
	var ball := _ball()
	var ring := telegraph()
	var lightning := _strikes_relay()
	if lightning and is_instance_valid(ring):
		_strike_frames = STRIKE_FRAMES
		mount_driver.strike_ground(self, ring, _core_ring)
	if is_instance_valid(_core_ring) and not _dead:
		_strike_frames = STRIKE_FRAMES
	# In the core the pulse is one blow: a refused one lifts nothing either.
	var refused := false
	if not lightning and is_instance_valid(_core_ring) and _core_ring.contains(ball):
		refused = not deal_big_hit(Vector3.ZERO)
	last_pulse_lifted = not lightning and not refused and ring != null and ring.contains(ball)
	if last_pulse_lifted:
		var lift := DamageRule.shove(target.state.velocity, Vector3.UP * PULSE_LIFT)
		target.crowd_control("warden_pulse", lift / get_physics_process_delta_time())
	if _flaring >= 0:
		_shrug_left = shrug_delay
		if shrug_delay <= 0.0:
			_shrug()
	pulses += 1
	_discharge.burst(CoreDischarge.Beat.PULSE)
	if family == Roster.REACTOR:
		if fleet != null:
			fleet.events().vent_erupted.emit(global_position)
		if variant == "meltdown":
			_leave_slag()
	min_pulse_telegraph = minf(min_pulse_telegraph, _charge_time)
	_since_pulse = 0.0
	_charging = false
	_pulse_clock = 0.0
	_cycle_lost = chunks_lost()
	_facts_phase(PHASE_STRIKE)
	_clear_telegraph()
	if family == Roster.REACTOR and last_pulse_lifted:
		_emit_faction_event("W07", global_position)
	if is_instance_valid(_core_ring):
		_core_ring.queue_free()
	_core_ring = null
	_hook("on_pulse", [self, last_pulse_lifted])


# With him his guard goes, and his fight is over for everybody else.
func _die() -> void:
	if guard != null:
		for own in guard.alive():
			own.drop_out()
	guard = null
	var combat = fleet.get("combat") if fleet != null else null
	if is_instance_valid(combat) and combat.has_method("warden_fell"):
		combat.warden_fell(global_position)
	super._die()


func _exit_tree() -> void:
	super._exit_tree()
	_cancel_counter()
	_hook("on_exit", [self])
	if is_instance_valid(_core_ring):
		_core_ring.queue_free()
	for lane in slag_lanes:
		if is_instance_valid(lane["node"]):
			lane["node"].queue_free()


# No ball reaches him within a second from here, and no hook, so his solid takes the shape of his picture less often.
const FAR_SOLID_M := 200.0
const FAR_SOLID_S := 0.05

var _drum: CollisionShape3D
var _solid: WardenSolid
var _solid_waited := 0.0


# The picture brings its bones, and the solid body takes their shape. Without a picture it is the plain drum again.
func wear_solid(skeleton: Skeleton3D) -> void:
	if _solid != null:
		_solid.release()
		_solid = null
		_drum.disabled = false
	if WardenSolid.fits(mounting, skeleton):
		_solid = WardenSolid.new(self, mounting, skeleton)
		_drum.disabled = true


# The point of him that is nearest to this one: of his picture, or of the plain drum when he wears none.
func nearest_point(point: Vector3) -> Vector3:
	if _solid != null:
		return _solid.nearest(point)
	var local := global_transform.affine_inverse() * point
	var flat := Vector2(local.x, local.z).limit_length(RADIUS)
	return global_transform * Vector3(flat.x, clampf(local.y, -HALF_HEIGHT, HALF_HEIGHT), flat.y)


# Where this bone of his picture is, or he himself when he wears none.
func bone_place(bone: String) -> Transform3D:
	return _solid.place_of(bone) if _solid != null else global_transform


# Where a blow on his picture lights up, or INF when the plain drum says it.
func struck_point(from: Vector3) -> Vector3:
	return _solid.nearest(from) if _solid != null else Vector3.INF


# His last part was broken a while ago and he has finished falling.
func give_out() -> void:
	_armed = hp
	take_damage(hp)


func _build_body() -> void:
	var shape := CollisionShape3D.new()
	_drum = shape
	var cylinder := CylinderShape3D.new()
	cylinder.radius = RADIUS
	cylinder.height = HALF_HEIGHT * 2.0
	shape.shape = cylinder
	add_child(shape)
	var _rp := _visual_parent()
	_look = WardenLook.new()
	add_child(_look)
	_look.build(self, HALF_HEIGHT)
	_kit = WardenKit.new()
	add_child(_kit)
	_kit.build(self, family)
	_base_color = Palette.CHARCOAL
	_material = _look.body_material
	_discharge = CoreDischarge.new(family)
	if variant == "brood":
		_discharge.open_color = CoreDischarge.ZINC_CREAM
		_discharge.rest_color = CoreDischarge.ZINC_REST
		_discharge.mask_rest = CoreDischarge.ZINC_REST_SHARE
	add_child(_discharge)
	fit_camera_shell()


static func camera_shell_reach() -> float:
	return RADIUS + Tuning.RADIUS - ChaseCamera.PROBE_RADIUS - 0.05


var _hero_dress_sig := -1
var _hero_dress_dirty := true
var _hero_dress_frame := 0
var _hero_dressed_mats := {}


func _dress_hero_materials() -> void:
	if not _hero_dress_dirty and _hero_dress_sig >= 0:
		_hero_dress_frame += 1
		if _hero_dress_frame % 120 != 0:
			return
	_hero_dress_dirty = false
	var hero := get_node_or_null("HeroWarden")
	if hero == null:
		_hero_dress_sig = 0
		return
	if variant != "" and not spec.get("colossal", false):
		_kit.fit_variant(hero)
	var meshes := hero.find_children("*", "MeshInstance3D", true, false)
	if meshes.size() == _hero_dress_sig:
		return
	_hero_dress_sig = meshes.size()
	var tex := Palette.painted_texture()
	for node in meshes:
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		if mi.material_override is StandardMaterial3D:
			var ov := mi.material_override as StandardMaterial3D
			if ov.albedo_texture == null and not ov.vertex_color_use_as_albedo:
				ov.albedo_texture = tex
				ov.uv1_triplanar = true
				ov.uv1_scale = Vector3.ONE / 1.8
				ov.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(s) as StandardMaterial3D
			# Anchor bodies own their enamel. Keep its vertex paint and outline pass.
			if mat != null and mat.resource_name == "ancient_enamel" and uses_anchor_body():
				_discharge.bind_armour(mat)
				continue
			if mat == null or mat.albedo_texture != null or mat.vertex_color_use_as_albedo:
				continue
			if mat.emission_enabled:
				# Per-Warden owned emissive slot (ancient_light*): dress in place to preserve HeroAssets identity.
				mat.albedo_texture = tex
				mat.uv1_triplanar = true
				mat.uv1_scale = Vector3.ONE / 1.8
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			else:
				var key := mat.get_instance_id()
				var dressed: StandardMaterial3D = _hero_dressed_mats.get(key)
				if dressed == null:
					dressed = mat.duplicate() as StandardMaterial3D
					dressed.next_pass = mat.next_pass
					dressed.albedo_color = dressed.albedo_color.lightened(0.25)
					dressed.emission_enabled = true
					dressed.emission = dressed.albedo_color
					dressed.emission_energy_multiplier = 0.28
					dressed.albedo_texture = tex
					dressed.uv1_triplanar = true
					dressed.uv1_scale = Vector3.ONE / 1.8
					dressed.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					_hero_dressed_mats[key] = dressed
				mi.set_surface_override_material(s, dressed)


# How far what you see of it reaches under its middle.
func foot_drop() -> float:
	var shell := get_node_or_null("CameraShell")
	if shell == null:
		return half_height
	return ((shell.get_child(0) as CollisionShape3D).shape as CylinderShape3D).height * 0.5 - shell.position.y


func fit_camera_shell() -> void:
	_hero_dress_dirty = true
	_dress_hero_materials()
	if family == Roster.MIND:
		var old := get_node_or_null("CameraShell")
		if old != null:
			old.queue_free()
		return
	var inverse := global_transform.affine_inverse()
	var badge := _look.get_node_or_null("Badge")
	var box := AABB()
	var any := false
	for view in find_children("*", "MeshInstance3D", true, false):
		var mesh := view as MeshInstance3D
		if mesh.mesh == null or mesh.layers == 0 or not mesh.is_visible_in_tree() or (badge != null and badge.is_ancestor_of(mesh)):
			continue
		var local: AABB = inverse * mesh.global_transform * mesh.get_aabb()
		box = local if not any else box.merge(local)
		any = true
	var shell := get_node_or_null("CameraShell")
	if not any:
		if shell != null:
			shell.queue_free()
		return
	var radius := 0.0
	for corner in 8:
		var point: Vector3 = box.get_endpoint(corner)
		radius = maxf(radius, maxf(absf(point.x), absf(point.z)))
	radius = minf(radius, camera_shell_reach())
	if shell == null:
		shell = ChaseCamera.camera_body()
		shell.name = "CameraShell"
		shell.add_child(CollisionShape3D.new())
		add_child(shell)
		if has_meta("aside_layers"):
			# It is set aside (combat.gd), so its new body is too, and comes back with it.
			(get_meta("aside_layers") as Array).append([shell, shell.collision_layer, shell.collision_mask])
			shell.collision_layer = 0
	var drum := CylinderShape3D.new()
	drum.radius = radius
	drum.height = box.size.y
	(shell.get_child(0) as CollisionShape3D).shape = drum
	shell.position = Vector3(0.0, box.get_center().y, 0.0)


func _pose(_delta: float) -> void:
	pass


func _process(delta: float) -> void:
	_dress_hero_materials()
	if _look != null:
		_look.update(delta)
	if _kit != null:
		_kit.update(delta)


func charge_fraction() -> float:
	return TelegraphRecord.phase_progress(_charge_time, _charge_len) if _charging else 0.0


func flat_to_ball() -> Vector3:
	return _flat_to_ball() if target != null else Vector3.ZERO


func fight() -> String:
	return "posture"


func posture() -> float:
	return _posture.posture


func _is_open() -> bool:
	return staggered()


func staggered() -> bool:
	return _posture.staggered


# Whether "hit this now" stands on him. A fight that knows when a blow counts says so itself.
func shows_open() -> bool:
	return mount_driver.shows_open() if mount_driver != null and mount_driver.has_method("shows_open") else staggered()


# Whether his own lamps are dark now, because one light alone says where to hit.
func lamps_out() -> bool:
	return mount_driver != null and mount_driver.has_method("lamps_out") and mount_driver.lamps_out()


func laid_open() -> bool:
	return staggered() or (mount_driver != null and mount_driver.has_method("laid_open") and mount_driver.laid_open())


func stagger_left() -> float:
	return _posture.stagger_left


func chunks_left() -> int:
	return _posture.chunks


func pieces_lost() -> int:
	return BossPosture.CHUNKS - _posture.chunks


# A Warden whose fight takes the ball round a bend turns the held keys with it: by how much, or null.
func keys_turn(ball: Vector3) -> Variant:
	if mount_driver != null and mount_driver.has_method("keys_turn"):
		return mount_driver.keys_turn(ball)
	return null


# How much of a timed opening is left, 1 to 0; below zero where no machine times it.
func open_share() -> float:
	return float(mount_driver.open_share()) if mount_driver != null and mount_driver.has_method("open_share") else -1.0


# "" leaves the boss bar to the game's own rule; "wait" shows none; "warden" shows this one's.
func plate_claim() -> String:
	if mount_driver != null and mount_driver.has_method("plate_claim"):
		return mount_driver.plate_claim()
	return ""


func tip_row() -> String:
	return mount_driver.tip_row() if mount_driver != null and mount_driver.has_method("tip_row") else ""


func phase_chunks_left() -> int:
	if mount_driver != null and mount_driver.has_method("phase_chunks_left"):
		return mount_driver.phase_chunks_left(self)
	return chunks_left()


func glances() -> int:
	return _posture.glances


func chunk_cracked() -> bool:
	return _posture.cracked


func judge_hit(hit_kind: String, punch: float, smash: bool, tier: int, part := "") -> Dictionary:
	_posture.set_monster(monster_build())
	_posture.takes = blow_takes()
	var result := _posture.judge({"kind": hit_kind, "punch": punch, "plating": plating_for(hit_kind, part), "smash": smash, "tier": tier,
			"charging": _charging, "frame": Engine.get_physics_frames(), "hp": hp, "max_hp": max_hp, "point": family_point(),
			"circuit": hit_kind == "arc" and part == FieldTools.RELAY,
			"body_contact": target != null and target.has_method("resolving_contact") and target.resolving_contact(self, hit_kind),
			"heft": pilot_heft(), "speed_ratio": _ball_speed_ratio(hit_kind), "mount": family if mount_driver != null and not spec.get("colossal", false) else ""})
	if hit_kind == "guard_rack":
		result["gain"] = GUARD_RACK_POSTURE if not staggered() and Engine.get_physics_frames() != _posture.shatter_frame else 0.0
		result["glance"] = false
		result["full"] = true
	# Shut, a blow has no number, no light and no kick: it cost him nothing.
	var is_shut = spec.get("is_shut")
	if is_shut is Callable and is_shut.is_valid() and is_shut.call():
		result.merge({"gain": 0.0, "full": false, "absorbed": true, "futile": true}, true)
	if _machine_runs() and mount_driver.has_method("machine_judge"):
		return mount_driver.machine_judge(result, hit_kind)
	return result


func pilot_heft() -> float:
	var run = fleet.ctx.run if fleet != null and fleet.ctx != null else null
	if run != null and run.has_method("heft"):
		return float(run.heft())
	var source = spec.get("heft")
	if source is Callable and source.is_valid():
		return float(source.call())
	return 0.0


func monster_threshold() -> float:
	var given = spec.get("monster_heft")
	if given is float or given is int:
		return float(given)
	var run = fleet.ctx.run if fleet != null and fleet.ctx != null else null
	if run != null and "stage" in run:
		return MonsterHeft.threshold_for_stage(int(run.stage))
	if spec.has("stage"):
		return MonsterHeft.threshold_for_stage(int(spec["stage"]))
	return INF


func monster_build() -> bool:
	return pilot_heft() > monster_threshold()


# How many of his pieces a blow of this ball breaks now. Only a round that repeats the one before can be cut short, so
# every different one is played, however heavy the ball is.
func blow_takes() -> int:
	return BossPosture.HEAVY_CHUNKS if _before_repeat() and pilot_heft() >= MonsterHeft.heavy_for_stage(_own_stage()) else 1


# A ball of half that weight breaks one piece, and its blow knocks the first step out of the round that repeats. What
# falls away is the machine's to show.
func blow_spares() -> bool:
	return middling() and _before_repeat()


func middling() -> bool:
	var heft := pilot_heft()
	return heft >= MonsterHeft.middling_for_stage(_own_stage()) and heft < MonsterHeft.heavy_for_stage(_own_stage())


func _before_repeat() -> bool:
	var fight: Variant = mount_driver.caisson if mount_driver != null and "caisson" in mount_driver else mount_driver
	return fight != null and fight.has_method("repeats") and fight.repeats(self)


func _own_stage() -> int:
	var run: Variant = fleet.ctx.run if fleet != null and fleet.ctx != null else null
	return int(run.stage) if run != null and "stage" in run else int(spec.get("stage", 0))


func apply_posture_hit(result: Dictionary) -> void:
	_apply_posture(result)


# Use the normal stagger, chunk and death hooks. In flight the charge stays
# on the hand until it has finished falling.
func receive_strike() -> bool:
	if not spec.get("strike_relay", false) or staggered() or chunks_left() == 0:
		return false
	_apply_posture({"gain": BossPosture.FULL}, true)
	if not staggered():
		return false
	if mount_driver.phase != "knocked":
		finish_strike()
	return true


func finish_strike() -> void:
	if not spec.get("strike_relay", false) or not staggered():
		return
	var take := blow_takes()
	var amount := hp - max_hp * (chunks_left() - take) / BossPosture.CHUNKS
	_apply_posture({"shatter": true, "take": take, "dealt": amount}, true)
	take_damage(amount)


func _apply_posture(result: Dictionary, strike := false) -> void:
	if not strike and spec.get("strike_relay", false):
		# A ram can scratch the shell. Only the machine opens it.
		result = {"glance": true, "gain": clampf(BossPosture.HOLD_CAP - posture(), 0.0, minf(2.0, result.get("gain", 0.0)))}
	if spec.get("weak_judge_all", false) and _judged == 0 and not _posture.staggered:
		var weak_judge = spec.get("weak_judge")
		if weak_judge is Callable and weak_judge.is_valid():
			result = weak_judge.call(result, "", "")
	var gate = spec.get("posture_gate")
	if gate is Callable and gate.is_valid() and not _posture.staggered and gate.call():
		result = result.duplicate()
		result["gain"] = 0.0
		result["crack"] = false
		result["shatter"] = false
	if _machine_runs() and not _posture.staggered:
		return
	var before := _posture_signature()
	var was_staggered := _posture.staggered
	var chunks_before: int = _posture.chunks
	_posture.apply(result, Engine.get_physics_frames())
	if _posture.cracked and result.get("crack", false) and _is_mounted_flume():
		_armed = float(result["dealt"])
	if _posture.chunks < chunks_before:
		_discharge.burst(CoreDischarge.Beat.BREAK)
		_armed = float(result["dealt"])
		if fleet != null:
			fleet.discover("warden_shatter", global_position)
		if chunks_before - _posture.chunks > 1:
			# The second piece goes a moment after the first, from the same blow.
			_second_piece_in = BossPosture.SECOND_PIECE_S
	if _posture.staggered and not was_staggered:
		_begin_stagger()
	_publish_posture(before)
	_hook_posture()


func _break_second_piece() -> void:
	_discharge.burst(CoreDischarge.Beat.BREAK)
	tell_weight(HEAVY_TOLD)


# The player sees at the ball that its weight did this.
func tell_weight(strength := MIDDLING_TOLD) -> void:
	if fleet != null and fleet.events() != null:
		fleet.events().weight_told.emit(strength)


# True while the place's own machine decides when the guard opens. A blow on the body then only scratches.
func _machine_runs() -> bool:
	return mount_driver != null and mount_driver.has_method("machine_runs") and mount_driver.machine_runs()


# The blows a place's machine wants before its guard gives: {"of", "done"}, or empty for a guard that fills by force.
func guard_fields() -> Dictionary:
	return mount_driver.guard_fields() if _machine_runs() and mount_driver.has_method("guard_fields") else {}


# Its guard shut on a blow that counted, so for a moment nothing calls it guarded.
func just_struck() -> bool:
	return _machine_runs() and mount_driver.has_method("just_struck") and mount_driver.just_struck()


func show_guard(share: float) -> void:
	var before := _posture_signature()
	_posture.hold(share)
	_publish_posture(before)


func open_guard(seconds: float) -> void:
	var before := _posture_signature()
	var was_open := _posture.staggered
	_posture.open(seconds, Engine.get_physics_frames())
	if not was_open:
		_begin_stagger()
	_publish_posture(before)
	_hook_posture()


func _ball_speed_ratio(hit_kind := "") -> float:
	if target == null:
		return 0.0
	var tuning = target.get("tuning")
	if tuning == null:
		return 0.0
	var cruise: float = float(tuning.f("cruise"))
	if cruise <= 0.0:
		return 0.0
	if (hit_kind == "ram" or hit_kind == "stomp") and target.has_method("contact_speed_for"):
		return target.contact_speed_for(self, hit_kind) / cruise
	var vel_len := 0.0
	var ball_state = target.get("state")
	if ball_state != null and "velocity" in ball_state:
		vel_len = (ball_state.velocity as Vector3).length()
	elif target.has_method("planar_velocity"):
		vel_len = float(target.planar_velocity().length())
	return vel_len / cruise


func close_guard() -> void:
	var before := _posture_signature()
	_posture.close()
	braced_kinds = []
	_publish_posture(before)
	_hook_posture()


func _ball_latched() -> bool:
	if target == null:
		return false
	var ball_kit = target.get("kit")
	return ball_kit != null and ball_kit.hooked and ball_kit.on_body and ball_kit.anchor_body == self


func _step_posture(delta: float) -> void:
	if _posture.drain_engaged_pause:
		_posture.drain_rate_scale = 0.0 if (_ball_latched() or _ball_speed_ratio() >= 1.0) else 1.0
	var before := _posture_signature()
	_posture.step(delta)
	if not _posture.staggered:
		braced_kinds = []
	_publish_posture(before)
	_hook_posture()


func _begin_stagger() -> void:
	_discharge.burst(CoreDischarge.Beat.OPEN)
	_end_counter()
	_flaring = -1
	_shrug_left = -1.0
	_charging = false
	_charge_time = 0.0
	_pulse_clock = 0.0
	_cycle_lost = chunks_lost()
	_facts_end(true)
	_clear_telegraph()
	if is_instance_valid(_core_ring):
		_core_ring.queue_free()
	_core_ring = null
	family_opens += 1
	if variant == "choir" and fleet != null:
		var habit: String = fleet.habits.top()
		if habit != "":
			var brace: Dictionary = Habits.BRACES[habit]
			braced_kinds = brace["kinds"]
			fleet.mind_adapt(habit, String(brace["icon"]), family_point_at())
			_emit_faction_event("W06", family_point_at())
	if fleet != null:
		fleet.events().weak_point_opened.emit(family_point(), family_point_at(), _posture.stagger_seconds)


func _posture_signature() -> Array:
	return [floori(_posture.posture), _posture.staggered, _posture.chunks, _posture.cracked]


func _publish_posture(before: Array) -> void:
	if fleet != null and _posture_signature() != before:
		fleet.events().posture_changed.emit(self, _posture.posture, _posture.staggered)


# There is one of him, however many machines are about.
func dies_in_crowd() -> bool:
	return false


# A Warden whose row lets him lie for no time leaves nothing behind.
func shed_shell() -> void:
	if lies_seconds() > 0.0:
		super.shed_shell()


func lies_seconds() -> float:
	return float(spec.get("lies_s", LIES_S))


# Told where he was struck, it says where he comes to lie and how high the floor stands there. Without one he falls straight down.
func resting_place() -> Callable:
	return spec.get("resting_place", Callable())


func take_damage(_amount: float) -> float:
	var armed := _armed
	_armed = 0.0
	return super.take_damage(armed)


func set_tint(_state: String) -> void:
	super.set_tint("")


func integrity() -> float:
	return clampf(hp / max_hp, 0.0, 1.0) if max_hp > 0.0 else 0.0
