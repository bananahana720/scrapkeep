extends Node3D

# The Lockhouse (Strongbox No. 4): articulated fortress/vault bash toy graybox.
# Double-duty centerpiece: satisfies BossContract.MODULE (with BossTarget sub-bodies)
# and mounts cleanly in the dev sandbox yard (--yard=lockhouse_bash) or as a stage mega-objective.
#
# Determinism: KeepAnim runs in MANUAL mode and advances strictly inside step_sim(delta, ...),
# keeping 60 / 90 / 120 Hz poses, drawbridge clearance gating, and same-tick contact ordering identical.

const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Augments := preload("res://src/movement/augments.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const CraftGeo := preload("res://src/combat/elite_affixes.gd")
const BossTarget := preload("res://src/boss/boss_target.gd")
const BossModel := preload("res://src/boss/boss_model.gd")
const WeakPoints := preload("res://src/boss/weak_points.gd")
const ThroughLane := preload("res://src/boss/through_lane.gd")
const GameContext := preload("res://src/core/context.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")

enum State { IDLE, DAMAGED, CORE_EXPOSED, JACKPOT_MELTDOWN, REARM, COLLAPSED }
const STATE_NAMES := ["idle", "damaged", "core_exposed", "jackpot_meltdown", "rearm", "collapsed"]

# Warm furnace orange for damaged seams (never signal red HAZARD).
const FURNACE_ORANGE := Color("ff8a2a")
const DEFAULT_CRUISE := 14.0

# Geometry constants (metres, local space; front Vault Mouth faces +Z).
const HULL_SIZE := Vector3(22.0, 15.0, 20.0)
const SANCTUM_Y := 3.0
const SANCTUM_HALF_W := 4.8
const BRIDGE_WIDTH := 7.6
const BRIDGE_LEN := 12.0
const BRIDGE_THICK := 0.55
const BRIDGE_LEAD_M := 2.4
const BRIDGE_BURIED_M := 0.6
const BRIDGE_HINGE_Z := 10.2
const BRIDGE_CLOSED_RAD := deg_to_rad(-88.0)
const BRIDGE_OPEN_RAD := 0.2526802551 # asin(SANCTUM_Y / BRIDGE_LEN) -> ~14.48 deg; far toe meets y = 0.0
const BRIDGE_CLEAR_MARGIN := 1.2

# Gameplay tuning constants.
const BASE_PLATING := 95.0
const PLATE_BONUS_SHARE := 0.22
const PLATE_SEAL_HP := 55.0
const LOCK_NOTCHES_BASE := 2
const BRIDGE_OPEN_SECONDS := 7.5
const BRIDGE_DROP_LAND_S := 0.95
const DAMAGED_CLIP_S := 0.65
const MELTDOWN_CLIP_S := 2.80
const REARM_CLIP_S := 1.20
const COLLAPSE_CLIP_S := 1.80
const TURRET_BASE_CD := 3.2
const TURRET_STALL_CADENCE := 1.85
const TURRET_JAM_S := 6.0
const STALL_ENTER_RATIO := 0.45
const STALL_EXIT_RATIO := 0.62
const STALL_BUILD_S := 0.85
const SCRAP_PER_PLATE := 18
const SCRAP_PER_JACKPOT := 75
const COGS_PER_JACKPOT := 12
const HUD_SHOW_M := 110.0
const HUD_HIDE_M := 130.0

const PLATE_OFFSETS := [
	Vector3(-7.4, 3.0, 10.7),
	Vector3(-2.6, 8.6, 10.7),
	Vector3(2.6, 8.6, 10.7),
	Vector3(7.4, 3.0, 10.7),
]
# The two middle plates ride up out of the doorway while the way is open.
const PLATE_CLEAR_M := 5.0
const LOCK_OFFSETS := {
	"lock_l": Vector3(-12.6, 2.3, 10.8),
	"lock_r": Vector3(12.6, 2.3, 10.8),
}
const TURRET_OFFSETS := {
	"turret_l": Vector3(-9.6, 15.2, 6.2),
	"turret_r": Vector3(9.6, 15.2, 6.2),
}
const WINCH_EYES := [
	Vector3(-9.2, 20.4, 6.5),
	Vector3(9.2, 20.4, 6.5),
]
const LOCK_PITCH_STEPS := [0, 2, 4, 7, 9, 12]
const OBJECTIVES := {
	"lockhouse_locks": "Hit both vault locks",
	"lockhouse_plates": "Rip the bolted plates",
	"lockhouse_bridge": "Ride the lowered bridge",
	"lockhouse_core": "Ram the vault core",
	"lockhouse_meltdown": "Take the vault jackpot",
}

signal state_changed(from_state: String, to_state: String)
signal lock_notched(side: String, notches: int, required: int)
signal plate_changed(plate_id: String, plate_state: String)
signal bridge_dropped(early_shortcut: bool)
signal turret_fired(turret_id: String, origin: Vector3, target: Vector3, stalled_ball: bool)
signal jackpot_triggered(cycle: int, chunks_taken: int, kickout: Vector3)

# Animated emission driver properties driven by AnimationPlayer TYPE_VALUE tracks (clamped through FlashGuard).
var keep_lamp_driver := 0.5
var seam_glow_driver := 0.0
var core_glow_driver := 0.0

# BossContract / BossTarget backing properties.
var hp := 1200.0
var max_hp := 1200.0
var state: int = State.IDLE
var cycle := 1
var max_cycles := 4
var clock := 0.0
var state_clock := 0.0
var jackpots := 0
var kicks_applied := 0
var early_drops := 0
var turret_shots := 0

var _ctx: GameContext
var _audio: Node
var _effects: Node
var _spec := {}
var _active := false
var _floor_y := 0.0
var _cruise := DEFAULT_CRUISE
var _posture: BossPosture
var _weak: WeakPoints
var _tick_index := 0

# Lock & turret runtime state.
var _locks_required := LOCK_NOTCHES_BASE
var _lock_notches := {"lock_l": 0, "lock_r": 0}
var _lock_yaw_target := {"lock_l": 0.0, "lock_r": 0.0}
var _lock_yaw_now := {"lock_l": 0.0, "lock_r": 0.0}
var _plate_pop_t := {"plate_0": 0.0, "plate_1": 0.0, "plate_2": 0.0, "plate_3": 0.0}
var _plate_shed_t := {"plate_0": 0.0, "plate_1": 0.0, "plate_2": 0.0, "plate_3": 0.0}
var _turrets_raised := false
var _turret_jam := {"turret_l": 0.0, "turret_r": 0.0}
var _turret_cd := {"turret_l": TURRET_BASE_CD * 0.5, "turret_r": TURRET_BASE_CD}
var _turret_yaw := {"turret_l": 0.0, "turret_r": 0.0}

# Ball stall tracking with hysteresis (never flickers at threshold).
var _ball_stalled := false
var _stall_t := 0.0
var _hud_shown := false

# Drawbridge physical state & safety gates.
var _bridge_solid := false
var _bridge_landed := false
var _rearm_waiting_clear := false
var _lane: ThroughLane
var _ball_now := Vector3.INF
var _ball_vel := Vector3.ZERO
var _brow_up := 0.0
var _exposed_loop_active := false
var _exposed_hold_left := 0.0

# Deterministic same-tick hit queue (sorted before resolution).
var _pending_hits: Array[Dictionary] = []

# Node references.
var keep_anim: AnimationPlayer
var _bastion_hull: Node3D
var _drawbridge_hinge: Node3D
var _drawbridge_body: AnimatableBody3D
var _drawbridge_heap: CollisionShape3D
var _portcullis_body: AnimatableBody3D
var _vault_dial_l: Node3D
var _vault_dial_r: Node3D
var _counterweight_l: Node3D
var _counterweight_r: Node3D
var _bell_l: Node3D
var _bell_r: Node3D
var _core_shaft: Node3D
var _core_visual: Node3D
var _kickout_piston: Node3D
var _lintel_view: MeshInstance3D

var _targets: Dictionary[String, BossTarget] = {} # part_id -> BossTarget
var _visual_anchors: Dictionary[String, Node3D] = {} # part_id -> Node3D
var _lock_semaphores: Dictionary[String, Node3D] = {} # lock_id -> MeshInstance3D
var _plate_slots: Dictionary[String, Node3D] = {} # plate_id -> Node3D
var _plate_shackles: Dictionary[String, AnimatableBody3D] = {} # plate_id -> Node3D
var _turret_heads: Dictionary[String, Node3D] = {} # turret_id -> Node3D
var _turret_hatches := {} # turret_id -> [Node3D, Node3D]
var _winch_nodes: Array[Node3D] = []

# Owned materials (emission updated strictly via FlashGuard).
var _keep_lamp_mat: StandardMaterial3D
var _seam_mat: StandardMaterial3D
var _core_mat: StandardMaterial3D
var _ramp_chevron_mat: StandardMaterial3D
var _lock_mats: Dictionary[String, StandardMaterial3D] = {}


func setup(spec_in: Dictionary = {}, ctx_ref: Variant = null, audio_ref: Variant = null, effects_ref: Variant = null) -> void:
	_spec = spec_in.duplicate(true)
	_ctx = ctx_ref
	_audio = audio_ref
	_effects = effects_ref
	max_cycles = maxi(1, int(_spec.get("cycles", 4)))
	max_hp = float(_spec.get("hp", 300.0 * max_cycles))
	hp = max_hp
	_cruise = float(_spec.get("cruise_speed", DEFAULT_CRUISE))
	_floor_y = global_position.y
	if keep_anim == null:
		_build_rig()
		_build_animations()
	_active = true
	reset_state()


func reset_state() -> void:
	clock = 0.0
	state_clock = 0.0
	cycle = 1
	hp = max_hp
	jackpots = 0
	kicks_applied = 0
	early_drops = 0
	turret_shots = 0
	_tick_index = 0
	_locks_required = maxi(1, int(_spec.get("locks_per_side", LOCK_NOTCHES_BASE)))
	_lock_notches = {"lock_l": 0, "lock_r": 0}
	_lock_yaw_target = {"lock_l": 0.0, "lock_r": 0.0}
	_lock_yaw_now = {"lock_l": 0.0, "lock_r": 0.0}
	_turrets_raised = false
	_turret_jam = {"turret_l": 0.0, "turret_r": 0.0}
	_turret_cd = {"turret_l": TURRET_BASE_CD * 0.5, "turret_r": TURRET_BASE_CD}
	_turret_yaw = {"turret_l": 0.0, "turret_r": 0.0}
	_ball_stalled = false
	_stall_t = 0.0
	_hud_shown = false
	_bridge_solid = false
	_bridge_landed = false
	_rearm_waiting_clear = false
	_ball_now = Vector3.INF
	_ball_vel = Vector3.ZERO
	_exposed_loop_active = false
	_exposed_hold_left = 0.0
	_pending_hits.clear()
	_init_combat_models()
	for plate_id: String in _plate_pop_t.keys():
		_plate_pop_t[plate_id] = 0.0
		_plate_shed_t[plate_id] = 0.0
		_reset_plate_visual(plate_id)
	for lock_id: String in _lock_semaphores:
		_lock_semaphores[lock_id].position.y = 0.8
	_set_state(State.IDLE, true)
	_sync_all_colliders(Vector3.INF)


func _exit_tree() -> void:
	if _lintel_view != null:
		BossModel.give_back([_lintel_view])


func _init_combat_models() -> void:
	var posture_cfg: Dictionary = {
		"curve": 1.6,
		"ram_shatters": true,
		"stagger_seconds": float(_spec.get("bridge_open_s", BRIDGE_OPEN_SECONDS)),
		"heavy_ratio": 1.6,
		"drain_rate_scale": 0.0,
	}
	_posture = BossPosture.new(posture_cfg)
	_posture.chunks = max_cycles
	var parts: Array = []
	for i in PLATE_OFFSETS.size():
		parts.append({"id": "plate_%d" % i, "seal_hp": PLATE_SEAL_HP, "removes": "plate_armor"})
	_weak = WeakPoints.new(parts, {"chip": 0.4, "open_seconds": 12.0, "fit_seconds": 99.0}, true)


# ---- Public queries (narrow module API) ----

func bash_toy_id() -> String:
	return "lockhouse"


func world_id() -> int:
	return 1


func toy_label() -> String:
	return "The Lockhouse"


func state_name() -> String:
	return STATE_NAMES[clampi(state, 0, STATE_NAMES.size() - 1)]


func drawbridge_angle_deg() -> float:
	return rad_to_deg(_drawbridge_hinge.rotation.x) if _drawbridge_hinge != null else rad_to_deg(BRIDGE_CLOSED_RAD)


func drawbridge_solid() -> bool:
	return _bridge_solid


func ramp_angle_deg() -> float:
	return drawbridge_angle_deg()


func ramp_solid() -> bool:
	return drawbridge_solid()


func core_exposed_offset() -> float:
	return _core_shaft.position.z if _core_shaft != null else 0.0


func locks_required() -> int:
	return _locks_required


func plate_states() -> Dictionary:
	var out := {}
	for i in PLATE_OFFSETS.size():
		var id := "plate_%d" % i
		var st := _weak.state(id) if _weak != null else WeakPoints.SHUT
		out[id] = "broken" if st == WeakPoints.BROKEN else ("open" if st == WeakPoints.OPEN else "shut")
	return out


func intact_plate_count() -> int:
	var count := 0
	for i in PLATE_OFFSETS.size():
		if _weak != null and _weak.state("plate_%d" % i) != WeakPoints.BROKEN:
			count += 1
	return count


func turret_raised(turret_id: String) -> bool:
	if not _turrets_raised or float(_turret_jam.get(turret_id, 0.0)) > 0.0:
		return false
	return state in [State.DAMAGED, State.IDLE] and _turret_heads.has(turret_id) \
		and _turret_heads[turret_id].position.y > -0.2


func hud_visible() -> bool:
	return _hud_shown


func target_node(part_id: String) -> Node3D:
	var found: BossTarget = _targets.get(part_id, null)
	return found


func all_targets() -> Array:
	return _targets.values()


func current_clip() -> String:
	return String(keep_anim.assigned_animation) if keep_anim != null else ""


func objective_key() -> String:
	match state:
		State.CORE_EXPOSED:
			return "lockhouse_core" if _bridge_solid else "lockhouse_bridge"
		State.JACKPOT_MELTDOWN:
			return "lockhouse_meltdown"
		State.DAMAGED:
			if intact_plate_count() > 2 and int(_lock_notches["lock_l"]) == 0 and int(_lock_notches["lock_r"]) == 0:
				return "lockhouse_plates"
			return "lockhouse_locks"
		State.COLLAPSED:
			return ""
		_:
			return "lockhouse_locks"


func snapshot() -> Dictionary:
	return {
		"id": "lockhouse",
		"world": 1,
		"label": "The Lockhouse",
		"state": state_name(),
		"clip": current_clip(),
		"cycle": cycle,
		"chunks_left": chunks_left(),
		"hp": hp,
		"posture": posture(),
		"locks": _lock_notches.duplicate(),
		"locks_required": _locks_required,
		"plates": plate_states(),
		"drawbridge_deg": snappedf(drawbridge_angle_deg(), 0.01),
		"drawbridge_solid": _bridge_solid,
		"ramp_deg": snappedf(drawbridge_angle_deg(), 0.01),
		"ramp_solid": _bridge_solid,
		"core_z": snappedf(core_exposed_offset(), 0.01),
		"core_offset": snappedf(core_exposed_offset(), 0.01),
		"ball_stalled": _ball_stalled,
		"jackpots": jackpots,
	}


# Dev / sandbox helper: cycle or force articulated AnimationPlayer state directly for live inspection.
func force_state(target_state: String) -> bool:
	var idx := STATE_NAMES.find(target_state)
	if idx < 0:
		return false
	_rearm_waiting_clear = false
	if idx == State.DAMAGED:
		_turrets_raised = true
	elif idx == State.CORE_EXPOSED:
		_exposed_loop_active = false
		_exposed_hold_left = float(_spec.get("bridge_open_s", BRIDGE_OPEN_SECONDS))
		_bridge_solid = false
		_bridge_landed = false
		_posture.open(_exposed_hold_left, _tick_index)
	_set_state(idx, false)
	_sync_all_colliders(Vector3.INF)
	return true


func advance_preview_state() -> String:
	match state:
		State.IDLE:
			var _forced := force_state("damaged")
		State.DAMAGED:
			var _forced := force_state("core_exposed")
		State.CORE_EXPOSED:
			var _forced := force_state("jackpot_meltdown")
		_:
			reset_state()
	return state_name()


# ---- BossContract.MODULE surface ----

func enter_arena(_entry_velocity: Vector3) -> void:
	_active = true
	visible = true
	if keep_anim == null:
		setup(_spec, _ctx, _audio, _effects)
	else:
		reset_state()


func exit_arena() -> void:
	_active = false
	visible = false
	for target: BossTarget in _targets.values():
		target.set_solid(false)
	if _drawbridge_body != null:
		_drawbridge_body.collision_layer = 0
	if _portcullis_body != null:
		_portcullis_body.collision_layer = 0
	if _lintel_view != null:
		BossModel.give_back([_lintel_view])


func active() -> bool:
	return _active


func ground_height_at(point: Vector3) -> float:
	if not _active:
		return _floor_y
	var local := _to_local_point(point)
	if _bridge_solid and absf(local.x) <= BRIDGE_WIDTH * 0.5:
		var flat_len := BRIDGE_LEN * cos(BRIDGE_OPEN_RAD)
		var along := local.z - BRIDGE_HINGE_Z
		if along >= 0.0 and along <= flat_len + BRIDGE_LEAD_M:
			var t := clampf(along / flat_len, 0.0, 1.0)
			return global_position.y + SANCTUM_Y * (1.0 - t)
	if state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN, State.COLLAPSED] \
			and absf(local.x) <= SANCTUM_HALF_W and local.z >= -3.0 and local.z <= BRIDGE_HINGE_Z:
		return global_position.y + SANCTUM_Y
	return _floor_y


func music_state() -> Dictionary:
	return {
		"active": _active,
		"phase": cycle,
		"state": state_name(),
		"staggered": staggered(),
		"intensity": clampf(float(cycle - 1) * 0.25 + (0.35 if state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN] else 0.0), 0.0, 1.0),
	}


func objective_text() -> String:
	var key := objective_key()
	return String(OBJECTIVES.get(key, "")) if key != "" else ""


# ---- Physics stepping (deterministic 60 / 90 / 120 Hz) ----

func _physics_process(delta: float) -> void:
	if not _active:
		return
	var ball_pos := Vector3.INF
	var ball_vel := Vector3.ZERO
	if _ctx != null and is_instance_valid(_ctx.player):
		ball_pos = _ctx.player.shown_position()
		ball_vel = _ctx.player.state.velocity
	step_sim(delta, ball_pos, ball_vel)


func step_sim(delta: float, ball_pos: Vector3 = Vector3.INF, ball_vel: Vector3 = Vector3.ZERO) -> void:
	if not _active or delta <= 0.0:
		return
	_tick_index += 1
	clock += delta
	state_clock += delta
	_posture.step(delta)
	_weak.step(clock)
	_ball_now = _to_local_point(ball_pos) if ball_pos.is_finite() else Vector3.INF
	_ball_vel = ball_vel
	_step_lane(delta)
	flush_hits()
	_update_hud_hysteresis(ball_pos)
	_update_stall_pressure(delta, ball_pos, ball_vel)
	_step_state_machine(delta, ball_pos)
	_advance_animation(delta)
	_step_part_kinematics(delta, ball_pos)
	_step_turrets(delta, ball_pos)
	_apply_emissive_drivers()
	_sync_all_colliders(ball_pos)
	_update_camera_cutaway()


# ---- Deterministic same-tick hit queue & BossTarget delegation ----

func queue_hit(part_id: String, strike_kind: String, punch: float, smash := false, tier := 1, reel := false) -> void:
	_pending_hits.append({
		"part_id": part_id,
		"kind": strike_kind,
		"punch": punch,
		"smash": smash,
		"tier": tier,
		"reel": reel,
	})


func flush_hits() -> void:
	if _pending_hits.is_empty():
		return
	_pending_hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa := String(a["part_id"])
		var pb := String(b["part_id"])
		if pa != pb:
			return pa < pb
		var ka := String(a["kind"])
		var kb := String(b["kind"])
		if ka != kb:
			return ka < kb
		return snappedf(float(a["punch"]), 0.01) > snappedf(float(b["punch"]), 0.01)
	)
	var batch := _pending_hits.duplicate()
	_pending_hits.clear()
	for item: Dictionary in batch:
		var target: BossTarget = _targets.get(String(item["part_id"]), null)
		if target == null or not target_live(target):
			continue
		var judged := judge_hit(target, String(item["kind"]), float(item["punch"]), bool(item["smash"]), int(item["tier"]), bool(item["reel"]))
		on_struck(target, String(item["kind"]), String(item["part_id"]), judged)


func target_live(target: Variant) -> bool:
	if not _active or state == State.COLLAPSED or target == null:
		return false
	var id := String(target.point_id)
	if id.begins_with("plate_"):
		return _weak.state(id) != WeakPoints.BROKEN
	if id == "core_drum":
		return state == State.CORE_EXPOSED
	if id.begins_with("turret_"):
		return _turrets_raised and float(_turret_jam.get(id, 0.0)) <= 0.0 and state in [State.IDLE, State.DAMAGED]
	return true


func charging() -> bool:
	return state == State.CORE_EXPOSED


func plating_for(target: Variant, strike_kind: String, _part: String) -> float:
	var id := String(target.point_id) if target != null else ""
	if id == "core_drum" and state == State.CORE_EXPOSED:
		return 0.01
	var plate_bonus := 1.0 + float(intact_plate_count()) * PLATE_BONUS_SHARE
	var mult := 0.72 if strike_kind in ["arc", "special", "slam"] else 1.0
	return BASE_PLATING * plate_bonus * mult


func hit_mult(target: Variant, strike_kind: String, _part: String) -> float:
	var id := String(target.point_id) if target != null else ""
	if id == "core_drum" and state == State.CORE_EXPOSED:
		return 2.0 if strike_kind in ["ram", "slam", "stomp"] else 1.25
	if id.begins_with("plate_") and strike_kind in ["arc", "special"]:
		return 1.25
	return 1.0


func fight(_target: Variant) -> String:
	return "posture"


func posture() -> float:
	return _posture.posture if _posture != null else 0.0


func staggered() -> bool:
	return _posture != null and _posture.staggered


func stagger_left() -> float:
	return _posture.stagger_left if _posture != null else 0.0


func tally() -> Dictionary:
	return {"cycle": cycle, "jackpots": jackpots, "plates_left": intact_plate_count(), "locks": _lock_notches.duplicate()}


func chunks_left() -> int:
	return _posture.chunks if _posture != null else 0


func glances() -> int:
	return _posture.glances if _posture != null else 0


func chunk_cracked() -> bool:
	return _posture != null and _posture.cracked


func contact_part(target: Variant, _ball: Vector3, _strike_kind: String) -> String:
	return String(target.point_id) if target != null else "hull"


func tint_for(target: Variant, wanted: String) -> String:
	var id := String(target.point_id) if target != null else ""
	if id == "core_drum" and state == State.CORE_EXPOSED:
		return "amber"
	return wanted


func judge_hit(target: Variant, strike_kind: String, punch: float, smash: bool, tier: int, reel := false) -> Dictionary:
	var id := String(target.point_id) if target != null else "hull"
	var hit := {
		"kind": strike_kind,
		"punch": punch,
		"plating": plating_for(target, strike_kind, id),
		"frame": _tick_index,
		"smash": smash,
		"tier": tier,
		"hp": hp,
		"max_hp": max_hp,
		"point": id,
		"reel": reel or strike_kind == "harpoon",
		"speed_ratio": 1.0,
	}
	var result := _posture.judge(hit)
	result["part"] = id
	result["reel"] = hit["reel"]
	if id.begins_with("plate_"):
		result["weak"] = _weak.judge(hit)
	return result


func on_struck(target: Variant, strike_kind: String, part: String, result: Dictionary) -> void:
	if not _active or state == State.COLLAPSED:
		return
	var id := part if part != "" else (String(target.point_id) if target != null else "hull")
	if id == "lock_l" or id == "lock_r":
		_hit_lock(id, strike_kind)
		return
	if id.begins_with("plate_"):
		_hit_plate(id, strike_kind, result)
		return
	if id == "turret_l" or id == "turret_r":
		_hit_turret(id, strike_kind)
		return
	if id == "core_drum" and state == State.CORE_EXPOSED:
		_hit_core(strike_kind, result)
		return
	# Hull / counterweight shortcut bash.
	if state in [State.IDLE, State.DAMAGED]:
		if _center_plates_cleared() and strike_kind in ["slam", "harpoon"]:
			early_drops += 1
			_open_core_window(true)
			return
		_turrets_raised = true
		_posture.apply(result, _tick_index)
		_set_state(State.DAMAGED, false)
		if _posture.staggered:
			_open_core_window(false)


func take_damage(_target: Variant, amount: float, _full: bool, part: String) -> float:
	if not _active or state == State.COLLAPSED or amount <= 0.0:
		return 0.0
	var applied := amount if (part == "core_drum" and state == State.CORE_EXPOSED) else amount * 0.15
	hp = maxf(0.0, hp - applied)
	return applied


# ---- Sub-part impact handlers ----

func _hit_lock(lock_id: String, strike_kind: String) -> void:
	if state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN, State.REARM, State.COLLAPSED]:
		return
	_turrets_raised = true
	var step := 2 if strike_kind == "slam" else 1
	var now_count := mini(_locks_required, int(_lock_notches[lock_id]) + step)
	_lock_notches[lock_id] = now_count
	_lock_yaw_target[lock_id] = float(now_count) * (PI * 0.5)
	var total_notches := int(_lock_notches["lock_l"]) + int(_lock_notches["lock_r"])
	var pitch_idx := mini(total_notches, LOCK_PITCH_STEPS.size() - 1)
	_play_sfx("warden_gate_clunk", _targets[lock_id].global_position, pow(2.0, float(LOCK_PITCH_STEPS[pitch_idx]) / 12.0))
	lock_notched.emit(lock_id, now_count, _locks_required)
	var share := float(total_notches) / float(_locks_required * 2)
	_posture.hold(share)
	if int(_lock_notches["lock_l"]) >= _locks_required and int(_lock_notches["lock_r"]) >= _locks_required:
		_open_core_window(false)
	else:
		_set_state(State.DAMAGED, false)


func _hit_plate(plate_id: String, strike_kind: String, result: Dictionary) -> void:
	# Only a shut keep is opened plate by plate. A late touch must not shut the open way.
	if state not in [State.IDLE, State.DAMAGED]:
		return
	_turrets_raised = true
	var cur := _weak.state(plate_id)
	if cur == WeakPoints.BROKEN:
		return
	if cur == WeakPoints.SHUT:
		var _opened := _weak.open(plate_id, clock)
		_expose_plate_shackle(plate_id, true)
		_play_sfx("reveal_clank", _targets[plate_id].global_position, 1.0)
		plate_changed.emit(plate_id, "open")
		_set_state(State.DAMAGED, false)
		return
	# Already OPEN: Harpoon reel, heavy Ram, Slam, or high punch rips the plate clean off.
	var rip: bool = bool(result.get("reel", false)) or strike_kind in ["ram", "slam", "harpoon", "arc", "special"]
	var weak_ans: Dictionary = result.get("weak", {})
	if not weak_ans.is_empty():
		_weak.apply(weak_ans, clock)
	if rip or _weak.state(plate_id) == WeakPoints.BROKEN:
		var force_break := {"point": plate_id, "gain_scale": 1.0, "damage": PLATE_SEAL_HP * 2.0, "broke": true}
		_weak.apply(force_break, clock)
		_expose_plate_shackle(plate_id, false)
		_targets[plate_id].set_solid(false)
		_play_sfx("warp_snapped", _targets[plate_id].global_position, 1.12)
		_spawn_ring(_targets[plate_id].global_position, 4.5, Palette.AMBER)
		plate_changed.emit(plate_id, "broken")
		if _center_plates_cleared() and state in [State.IDLE, State.DAMAGED]:
			early_drops += 1
			_open_core_window(true)
			return
	_set_state(State.DAMAGED, false)


func _hit_turret(turret_id: String, strike_kind: String) -> void:
	if not _turrets_raised or state in [State.JACKPOT_MELTDOWN, State.COLLAPSED]:
		return
	if strike_kind in ["slam", "ram", "harpoon", "arc", "special"]:
		_turret_jam[turret_id] = TURRET_JAM_S
		_play_sfx("works_stopped", _targets[turret_id].global_position, 0.9)
		_spawn_ring(_targets[turret_id].global_position, 3.6, Palette.ARC)


func _step_lane(delta: float) -> void:
	if _lane == null:
		return
	_lane.step(delta, _ball_now)
	if _lane.crosses(_ball_now, _core_local()) and state == State.CORE_EXPOSED:
		queue_hit("core_drum", "ram", _ball_vel.length() * 4.0)


func _core_local() -> Vector3:
	return _to_local_point(_core_shaft.global_position)


func _lane_open() -> bool:
	return _lane != null and (state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN, State.COLLAPSED] \
		or (state == State.REARM and _lane.inside(_ball_now)))


# The ball goes through the core. A pass counts by speed and line, a slam by its timing, a shot as one plate.
func _hit_core(strike_kind: String, _result: Dictionary) -> void:
	var clean := false
	var take := 2 if strike_kind in ["slam", "stomp"] else 1
	if strike_kind == "ram" and _ball_now.is_finite():
		var verdict := ThroughLane.judge(_ball_now, global_basis.inverse() * _ball_vel, _core_local())
		clean = bool(verdict["clean"])
		take = int(verdict["plates"])
		_lane.count(clean)
	take = mini(maxi(1, _posture.chunks), take)
	var dealt := max_hp * float(take) / float(max_cycles)
	hp = maxf(0.0, hp - dealt)
	_posture.apply({"shatter": true, "take": take, "dealt": dealt}, _tick_index)
	jackpots += 1
	var push := ThroughLane.push_for(_ball_vel) if clean else Vector3.ZERO
	if push != Vector3.ZERO and _ctx != null and is_instance_valid(_ctx.player):
		_ctx.player.add_velocity(push)
		kicks_applied += 1
	var exit_dir := global_basis.z.normalized()
	if strike_kind == "ram" and (global_basis.inverse() * _ball_vel).z < 0.0:
		exit_dir = -exit_dir
	_play_sfx("rockfall_boom", _targets["core_drum"].global_position, 1.15)
	_spawn_ring(_targets["core_drum"].global_position, 9.0, Palette.CUT_GOLD)
	_drop_jackpot_loot(exit_dir, take)
	jackpot_triggered.emit(cycle, take, push)
	_set_state(State.JACKPOT_MELTDOWN, false)


func _center_plates_cleared() -> bool:
	return _weak.state("plate_1") == WeakPoints.BROKEN and _weak.state("plate_2") == WeakPoints.BROKEN


func _open_core_window(early_shortcut: bool) -> void:
	_exposed_loop_active = false
	_exposed_hold_left = float(_spec.get("bridge_open_s", BRIDGE_OPEN_SECONDS))
	_bridge_solid = false
	_bridge_landed = false
	_posture.open(_exposed_hold_left, _tick_index)
	_play_sfx("prop_crew_collapse", global_position + global_basis * Vector3(0.0, 2.0, BRIDGE_HINGE_Z), 0.85)
	bridge_dropped.emit(early_shortcut)
	_set_state(State.CORE_EXPOSED, false)


# ---- State machine & AnimationPlayer stepping ----

func _set_state(next: int, immediate: bool) -> void:
	var prev_name := state_name()
	state = next
	state_clock = 0.0
	if keep_anim != null:
		var clip := _clip_for_state(next)
		if keep_anim.has_animation(clip):
			keep_anim.stop()
			keep_anim.play(clip, 0.0 if immediate else 0.08, 1.0, false)
			keep_anim.advance(0.0)
	if not immediate and prev_name != state_name():
		state_changed.emit(prev_name, state_name())


func _clip_for_state(st: int) -> String:
	match st:
		State.IDLE:
			return "idle"
		State.DAMAGED:
			return "damaged"
		State.CORE_EXPOSED:
			return "core_exposed"
		State.JACKPOT_MELTDOWN:
			return "jackpot_meltdown"
		State.REARM:
			return "rearm"
		State.COLLAPSED:
			return "collapse"
	return "idle"


func _step_state_machine(delta: float, ball_pos: Vector3) -> void:
	match state:
		State.DAMAGED:
			if state_clock >= DAMAGED_CLIP_S:
				_set_state(State.IDLE, false)
		State.CORE_EXPOSED:
			if state_clock >= BRIDGE_DROP_LAND_S:
				_bridge_landed = true
				if not _bridge_solid and not _ball_under_bridge(ball_pos):
					_bridge_solid = true
			if not _exposed_loop_active and keep_anim != null and keep_anim.assigned_animation == "core_exposed" \
					and state_clock >= keep_anim.get_animation("core_exposed").length:
				_exposed_loop_active = true
				keep_anim.play("core_exposed_loop", 0.06, 1.0, false)
				keep_anim.advance(0.0)
			_exposed_hold_left -= delta
			if _exposed_hold_left <= 0.0:
				_begin_rearm(ball_pos)
		State.JACKPOT_MELTDOWN:
			if state_clock >= MELTDOWN_CLIP_S:
				if chunks_left() <= 0 or hp <= 0.0:
					_bridge_landed = true
					if not _ball_under_bridge(ball_pos):
						_bridge_solid = true
					_set_state(State.COLLAPSED, false)
				else:
					cycle += 1
					_locks_required = mini(4, int(_spec.get("locks_per_side", LOCK_NOTCHES_BASE)) + cycle - 1)
					_begin_rearm(ball_pos)
		State.REARM:
			if _rearm_waiting_clear:
				if not _ball_under_bridge(ball_pos):
					_rearm_waiting_clear = false
					_bridge_solid = false
					_bridge_landed = false
					_set_state(State.REARM, false)
				return
			if state_clock >= REARM_CLIP_S and not (_lane != null and _lane.inside(_ball_now)): # it never shuts on the ball
				_lock_notches = {"lock_l": 0, "lock_r": 0}
				_lock_yaw_target = {"lock_l": 0.0, "lock_r": 0.0}
				_posture.close()
				_set_state(State.IDLE, false)


func _begin_rearm(ball_pos: Vector3) -> void:
	if _ball_under_bridge(ball_pos):
		_rearm_waiting_clear = true
		state = State.REARM
		state_clock = 0.0
		return
	_rearm_waiting_clear = false
	_bridge_solid = false
	_bridge_landed = false
	_set_state(State.REARM, false)


func _advance_animation(delta: float) -> void:
	if keep_anim == null or _rearm_waiting_clear:
		return
	if keep_anim.is_playing():
		keep_anim.advance(delta)


func _step_part_kinematics(delta: float, ball_pos: Vector3) -> void:
	# Smooth deterministic lock drum snaps & colour-independent semaphore bar rise.
	for lock_id: String in ["lock_l", "lock_r"]:
		var cur := float(_lock_yaw_now[lock_id])
		var want := float(_lock_yaw_target[lock_id])
		cur = move_toward(cur, want, delta * 9.0)
		_lock_yaw_now[lock_id] = cur
		var anchor := _visual_anchors[lock_id]
		anchor.rotation.y = cur
		var sema := _lock_semaphores[lock_id]
		var target_y := 0.8 + float(_lock_notches[lock_id]) * 1.55
		sema.position.y = move_toward(sema.position.y, target_y, delta * 7.0)
		var lmat := _lock_mats[lock_id]
		var primed: bool = int(_lock_notches[lock_id]) >= _locks_required
		lmat.albedo_color = Palette.ARC if primed else Palette.AMBER
		lmat.emission = lmat.albedo_color
		_emit(lmat, 0.35, 1.1 if primed else 0.55)

	# Layered physical armor plates: pop outward when OPEN, arc off & disappear when BROKEN.
	_brow_up = move_toward(_brow_up, PLATE_CLEAR_M if _lane_open() else 0.0, delta * 12.0)
	for i in PLATE_OFFSETS.size():
		var pid := "plate_%d" % i
		var st := _weak.state(pid)
		var slot := _plate_slots[pid]
		var home: Vector3 = PLATE_OFFSETS[i]
		if i in [1, 2]:
			home.y += _brow_up
		var side := -1.0 if home.x < 0.0 else 1.0
		if st == WeakPoints.OPEN:
			_plate_pop_t[pid] = minf(1.0, float(_plate_pop_t[pid]) + delta / 0.25)
			var u := smoothstep(0.0, 1.0, float(_plate_pop_t[pid]))
			slot.position = home + Vector3(0.0, 0.0, 0.65 * u)
			slot.rotation.z = deg_to_rad(11.0 * side * u)
			slot.visible = true
		elif st == WeakPoints.BROKEN:
			_plate_shed_t[pid] = minf(1.0, float(_plate_shed_t[pid]) + delta / 0.45)
			var s := float(_plate_shed_t[pid])
			slot.position = home + Vector3(side * 2.2 * s, -3.2 * s * s, 4.2 * s)
			slot.rotation.x = deg_to_rad(65.0 * s)
			slot.scale = Vector3.ONE * maxf(0.01, 1.0 - s)
			slot.visible = s < 0.99
		else:
			_plate_pop_t[pid] = maxf(0.0, float(_plate_pop_t[pid]) - delta / 0.25)
			slot.position = home
			slot.rotation = Vector3.ZERO
			slot.scale = Vector3.ONE
			slot.visible = true

	# Turret raise/stow & yaw tracking toward ball without clamping camera.
	for tid: String in ["turret_l", "turret_r"]:
		_turret_jam[tid] = maxf(0.0, float(_turret_jam[tid]) - delta)
		var head := _turret_heads[tid]
		var hatches: Array = _turret_hatches[tid]
		var left: Node3D = hatches[0]
		var right: Node3D = hatches[1]
		var active_turret: bool = _turrets_raised and float(_turret_jam[tid]) <= 0.0 and state in [State.IDLE, State.DAMAGED]
		var want_y := 0.45 if active_turret else -1.6
		var want_hatch := 1.05 if active_turret else 0.1
		head.position.y = move_toward(head.position.y, want_y, delta * 4.5)
		left.position.x = move_toward(left.position.x, -want_hatch, delta * 3.8)
		right.position.x = move_toward(right.position.x, want_hatch, delta * 3.8)
		if active_turret and ball_pos.is_finite():
			var local_ball := _to_local_point(ball_pos)
			var offset: Vector3 = TURRET_OFFSETS[tid]
			var delta_xz := Vector2(local_ball.x - offset.x, local_ball.z - offset.z)
			if delta_xz.length_squared() > 0.25:
				var want_yaw := atan2(delta_xz.x, delta_xz.y)
				_turret_yaw[tid] = lerp_angle(float(_turret_yaw[tid]), want_yaw, clampf(delta * 4.2, 0.0, 1.0))
				head.rotation.y = float(_turret_yaw[tid])


func _update_hud_hysteresis(ball_pos: Vector3) -> void:
	if not ball_pos.is_finite():
		return
	var dist := Vector2(ball_pos.x - global_position.x, ball_pos.z - global_position.z).length()
	if _hud_shown:
		if dist > HUD_HIDE_M:
			_hud_shown = false
	elif dist <= HUD_SHOW_M:
		_hud_shown = true


func _update_stall_pressure(delta: float, ball_pos: Vector3, ball_vel: Vector3) -> void:
	if not ball_pos.is_finite():
		_ball_stalled = false
		_stall_t = 0.0
		return
	var ratio := Vector2(ball_vel.x, ball_vel.z).length() / maxf(1.0, _cruise)
	var slow_now := ratio < (STALL_EXIT_RATIO if _ball_stalled else STALL_ENTER_RATIO)
	if slow_now:
		_stall_t = minf(STALL_BUILD_S, _stall_t + delta)
		if _stall_t >= STALL_BUILD_S:
			_ball_stalled = true
	else:
		_stall_t = maxf(0.0, _stall_t - delta * 2.0)
		if _stall_t <= 0.0:
			_ball_stalled = false


func _step_turrets(delta: float, ball_pos: Vector3) -> void:
	if not _turrets_raised or not ball_pos.is_finite() or state not in [State.IDLE, State.DAMAGED]:
		return
	var cadence := TURRET_STALL_CADENCE if _ball_stalled else 1.0
	cadence *= 1.0 + float(cycle - 1) * 0.15
	for tid: String in ["turret_l", "turret_r"]:
		if not turret_raised(tid):
			continue
		_turret_cd[tid] = float(_turret_cd[tid]) - delta * cadence
		if float(_turret_cd[tid]) > 0.0:
			continue
		_turret_cd[tid] = TURRET_BASE_CD
		var origin := _targets[tid].global_position + Vector3.UP * 0.8
		turret_shots += 1
		turret_fired.emit(tid, origin, ball_pos, _ball_stalled)
		_spawn_ring(ball_pos + Vector3.UP * 0.15, 3.6 if _ball_stalled else 4.8, Palette.HAZARD)
		_play_sfx("weapon_zap", origin, 1.25 if _ball_stalled else 0.92)


func _drop_jackpot_loot(exit_dir: Vector3, plates: int) -> void:
	if _ctx == null or _ctx.build == null or _ctx.build.get("scrap") == null:
		return
	var start := global_position + exit_dir * (BRIDGE_HINGE_Z + 2.0) + Vector3.UP * 2.2
	var field: ScrapField = _ctx.build.get("scrap")
	field.begin_batch()
	field.drop_line(start, exit_dir, 22.0, SCRAP_PER_JACKPOT * plates, _ctx.rng)
	field.drop_cogs_line(start, exit_dir, 22.0, COGS_PER_JACKPOT * plates)
	field.end_batch()


func _apply_emissive_drivers() -> void:
	var dim := 0.55 if MotionPrefs.reduced_motion else 1.0
	if _keep_lamp_mat != null:
		var lamp_col := Palette.ARC if state == State.CORE_EXPOSED else (Palette.CUT_GOLD if state == State.JACKPOT_MELTDOWN else Palette.AMBER)
		_keep_lamp_mat.albedo_color = lamp_col
		_keep_lamp_mat.emission = lamp_col
		_emit(_keep_lamp_mat, 0.35, maxf(0.25, keep_lamp_driver * 1.25 * dim))
	if _seam_mat != null:
		_seam_mat.emission = FURNACE_ORANGE
		_emit(_seam_mat, 0.15, seam_glow_driver * 1.35 * dim)
	if _core_mat != null:
		var core_col := Palette.CUT_GOLD if state == State.JACKPOT_MELTDOWN else Palette.ARC
		_core_mat.albedo_color = core_col
		_core_mat.emission = core_col
		_emit(_core_mat, 0.3, core_glow_driver * 1.6 * dim)
	if _ramp_chevron_mat != null:
		var live_ramp := state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN, State.COLLAPSED]
		_ramp_chevron_mat.albedo_color = Palette.ARC if live_ramp else Palette.AMBER
		_ramp_chevron_mat.emission = _ramp_chevron_mat.albedo_color
		_emit(_ramp_chevron_mat, 0.2, (1.15 if live_ramp else 0.25) * dim)


func _sync_all_colliders(_ball_pos: Vector3) -> void:
	for id: String in _targets:
		var target := _targets[id]
		var anchor := _visual_anchors[id]
		target.move_to(anchor.global_position, anchor.global_basis)
		target.set_solid(target_live(target) and not (_lane_open() and (id == "hull" or id.begins_with("plate_"))))
	if _lane != null and _lane.open != _lane_open():
		_lane.set_open(_lane_open())

	# Drawbridge collision layers:
	# - Closed upright: Layer 3 combat barrier (blocks Vault Mouth)
	# - Falling / Winching: Layer 0 (never crushes ball underneath)
	# - Lowered & clear of ball: Layer 1 terrain ramp + buried under-fill heap
	if _drawbridge_body != null:
		if state in [State.IDLE, State.DAMAGED]:
			_drawbridge_body.collision_layer = 1 << 2
			_drawbridge_heap.disabled = true
		elif _bridge_solid and not _rearm_waiting_clear:
			_drawbridge_body.collision_layer = 1
			_drawbridge_heap.disabled = false
		else:
			_drawbridge_body.collision_layer = 0
			_drawbridge_heap.disabled = true
		_drawbridge_body.force_update_transform()

	if _portcullis_body != null:
		var gate_closed := state in [State.IDLE, State.DAMAGED] or (state == State.REARM and not _rearm_waiting_clear and state_clock > REARM_CLIP_S * 0.6 and not _lane.inside(_ball_now))
		_portcullis_body.collision_layer = (1 << 2) if gate_closed else 0
		_portcullis_body.force_update_transform()


func _ball_under_bridge(ball_pos: Vector3) -> bool:
	if not ball_pos.is_finite():
		return false
	var local := _to_local_point(ball_pos)
	var flat_len := BRIDGE_LEN * cos(BRIDGE_OPEN_RAD)
	var along := local.z - BRIDGE_HINGE_Z
	if absf(local.x) > BRIDGE_WIDTH * 0.5 + BRIDGE_CLEAR_MARGIN:
		return false
	if along < -BRIDGE_CLEAR_MARGIN or along > flat_len + BRIDGE_LEAD_M + BRIDGE_CLEAR_MARGIN:
		return false
	var t := clampf(along / flat_len, 0.0, 1.0)
	var deck_y := SANCTUM_Y * (1.0 - t)
	return local.y < deck_y + 0.6 and local.y > -2.0


func _update_camera_cutaway() -> void:
	if _lintel_view == null or not is_inside_tree():
		return
	var viewport := get_viewport()
	var cam := viewport.get_camera_3d() if viewport != null else null
	if cam != null:
		BossModel.clear_around([_lintel_view], cam.global_position, 3.0, 14.0)


func _to_local_point(world_pos: Vector3) -> Vector3:
	return to_local(world_pos) if is_inside_tree() else (global_transform.affine_inverse() * world_pos)


func _expose_plate_shackle(plate_id: String, exposed: bool) -> void:
	var shackle := _plate_shackles[plate_id]
	shackle.visible = exposed
	shackle.scale = Vector3.ONE if exposed else Vector3.ONE * 0.01
	shackle.collision_layer = Augments.GRAPPLE_HANDLE_MASK if exposed else 0
	var target := _targets[plate_id]
	if exposed:
		target.set_meta(Augments.HANDLES, [shackle])
	else:
		target.remove_meta(Augments.HANDLES)


func _reset_plate_visual(plate_id: String) -> void:
	var slot := _plate_slots[plate_id]
	var idx := int(plate_id.trim_prefix("plate_"))
	slot.position = PLATE_OFFSETS[idx]
	slot.rotation = Vector3.ZERO
	slot.scale = Vector3.ONE
	slot.visible = true
	_expose_plate_shackle(plate_id, false)


func _play_sfx(cue: String, at: Vector3, pitch := 1.0) -> void:
	if _audio != null and is_instance_valid(_audio) and _audio.has_method("play_at"):
		_audio.call("play_at", cue, at, 0.0, pitch)


func _spawn_ring(at: Vector3, radius: float, color: Color) -> void:
	if _effects != null and is_instance_valid(_effects) and _effects.has_method("ring"):
		_effects.call("ring", at, radius, color)


# ---- Procedural graybox geometry builder ----

func _build_rig() -> void:
	var steel := Palette.solid(Palette.STEEL, 0.0)
	var charcoal := Palette.solid(Palette.CHARCOAL, 0.0)
	var rust := Palette.solid(Palette.RUST, 0.0)
	var copper := Palette.solid(Palette.COPPER, 0.0)
	var brass := Palette.solid(Palette.BRASS, 0.0)
	brass.metallic = float(Palette.BRASS_FINISH["metallic"])
	brass.roughness = float(Palette.BRASS_FINISH["roughness"])
	_keep_lamp_mat = Palette.solid(Palette.AMBER, 0.5)
	_seam_mat = Palette.solid(FURNACE_ORANGE, 0.0)
	_core_mat = Palette.solid(Palette.ARC, 0.4)
	_ramp_chevron_mat = Palette.solid(Palette.AMBER, 0.3)

	_bastion_hull = Node3D.new()
	_bastion_hull.name = "BastionHull"
	add_child(_bastion_hull)

	# Stepped fortress wings framing the open-topped Inner Sanctum.
	for side: float in [-1.0, 1.0]:
		_put_mesh(_bastion_hull, "Wing_%s" % ("L" if side < 0.0 else "R"),
			CraftGeo.bevel_box(Vector3(6.2, 15.0, 20.0), 0.18), steel, Vector3(side * 7.9, 7.5, 0.0))
		_put_mesh(_bastion_hull, "Trim_%s" % ("L" if side < 0.0 else "R"),
			CraftGeo.bevel_box(Vector3(6.5, 0.65, 20.4), 0.08), charcoal, Vector3(side * 7.9, 14.7, 0.0))
		_put_mesh(_bastion_hull, "Tower_%s" % ("L" if side < 0.0 else "R"),
			CraftGeo.bevel_cyl(1.75, 1.55, 10.0, 10), rust, Vector3(side * 8.4, 19.5, 5.2))
		_put_mesh(_bastion_hull, "BoilerSeam_%s" % ("L" if side < 0.0 else "R"),
			CraftGeo.bevel_box(Vector3(0.45, 9.0, 0.45), 0.04), _seam_mat, Vector3(side * 5.2, 7.5, 10.1))

	# Rear wall & sanctum floor deck + camera-cleared overhead lintel arch.
	var rear_wall := _add_mesh(_bastion_hull, "RearWall", CraftGeo.bevel_box(Vector3(10.4, 15.0, 5.0), 0.16), steel, Vector3(0.0, 7.5, -7.5))
	_put_mesh(_bastion_hull, "SanctumFloor", CraftGeo.bevel_box(Vector3(10.0, SANCTUM_Y, 15.0), 0.08), charcoal, Vector3(0.0, SANCTUM_Y * 0.5, 2.5))
	_lintel_view = _add_mesh(_bastion_hull, "LintelArch", CraftGeo.bevel_box(Vector3(10.6, 3.2, 2.4), 0.12), charcoal, Vector3(0.0, 13.4, 9.2))
	_put_mesh(_bastion_hull, "KeepBeaconLamp", CraftGeo.bevel_cyl(0.85, 0.65, 1.4, 8), _keep_lamp_mat, Vector3(0.0, 16.0, 9.2))

	# Belfry cross-beam, swinging twin bells, counterweights, and Harpoon Winch Eyes.
	var belfry := Node3D.new()
	belfry.name = "BelfryGantry"
	_bastion_hull.add_child(belfry)
	_put_mesh(belfry, "CrossBeam", CraftGeo.bevel_box(Vector3(19.0, 1.2, 1.8), 0.08), charcoal, Vector3(0.0, 23.8, 5.2))
	_bell_l = _build_bell(belfry, "BellL", Vector3(-4.2, 23.0, 5.2), brass)
	_bell_r = _build_bell(belfry, "BellR", Vector3(4.2, 23.0, 5.2), brass)
	_counterweight_l = _add_mesh(belfry, "CounterweightL", CraftGeo.bevel_box(Vector3(1.6, 2.8, 1.6), 0.08), copper, Vector3(-6.4, 15.2, 8.8))
	_counterweight_r = _add_mesh(belfry, "CounterweightR", CraftGeo.bevel_box(Vector3(1.6, 2.8, 1.6), 0.08), copper, Vector3(6.4, 15.2, 8.8))
	for i in WINCH_EYES.size():
		var eye := Node3D.new()
		eye.name = "WinchEye%d" % i
		eye.position = WINCH_EYES[i]
		eye.add_to_group(Augments.ANCHOR_GROUP)
		_put_mesh(eye, "Ring", CraftGeo.bevel_ring(1.1, 0.28, 0.22, 14), brass, Vector3.ZERO)
		belfry.add_child(eye)
		_winch_nodes.append(eye)

	# Hull BossTarget (behind the gate apron, solid big body).
	var hull_anchor := Node3D.new()
	hull_anchor.name = "HullAnchor"
	hull_anchor.position = Vector3(0.0, 7.5, -1.0)
	_bastion_hull.add_child(hull_anchor)
	_register_target("hull", "hull", hull_anchor, Vector3(21.0, 14.5, 16.0), Vector2(10.0, 7.2))

	# Flanking Lock Tumbler Drums + colour-independent rising Semaphore Bars.
	var locks_root := Node3D.new()
	locks_root.name = "FlankingLocks"
	_bastion_hull.add_child(locks_root)
	for lock_id: String in LOCK_OFFSETS:
		var base := Node3D.new()
		base.name = "Bastion_" + lock_id
		base.position = LOCK_OFFSETS[lock_id]
		locks_root.add_child(base)
		var lmat := Palette.solid(Palette.AMBER, 0.55)
		_lock_mats[lock_id] = lmat
		var drum := Node3D.new()
		drum.name = "Drum"
		base.add_child(drum)
		_put_mesh(drum, "GearBody", CraftGeo.bevel_cyl(2.2, 2.2, 4.4, 6), lmat, Vector3.ZERO)
		_put_mesh(drum, "ToothRing", CraftGeo.bevel_box(Vector3(4.9, 1.1, 1.1), 0.08), charcoal, Vector3.ZERO)
		_put_mesh(drum, "ToothCross", CraftGeo.bevel_box(Vector3(1.1, 1.1, 4.9), 0.08), charcoal, Vector3.ZERO)
		var sema := _add_mesh(base, "Semaphore", CraftGeo.bevel_box(Vector3(0.8, 3.6, 0.8), 0.06), brass, Vector3(0.0, 0.8, -2.1))
		_lock_semaphores[lock_id] = sema
		_register_target(lock_id, "lock", drum, Vector3(4.8, 4.6, 4.8), Vector2(2.4, 2.3))

	# Layered Physical Armor Plates (x4) + pop-out Harpoon Shackle Handles.
	var plates_root := Node3D.new()
	plates_root.name = "ArmorPlates"
	_bastion_hull.add_child(plates_root)
	for i in PLATE_OFFSETS.size():
		var pid := "plate_%d" % i
		var slot := Node3D.new()
		slot.name = "ArmorSlot%d" % i
		slot.position = PLATE_OFFSETS[i]
		plates_root.add_child(slot)
		_put_mesh(slot, "PlateSlab", CraftGeo.bevel_box(Vector3(4.4, 4.8, 0.85), 0.10), rust, Vector3.ZERO)
		_put_mesh(slot, "ChevronRib", CraftGeo.bevel_box(Vector3(3.4, 0.55, 1.05), 0.05), brass, Vector3(0.0, 1.1, 0.05))
		_put_mesh(slot, "ChevronRibLow", CraftGeo.bevel_box(Vector3(3.4, 0.55, 1.05), 0.05), brass, Vector3(0.0, -1.1, 0.05))
		var shackle := AnimatableBody3D.new()
		shackle.name = "ShackleHandle"
		shackle.sync_to_physics = false
		shackle.collision_layer = 0
		shackle.collision_mask = 0
		shackle.position = Vector3(0.0, 0.0, 0.65)
		shackle.visible = false
		var sh_col := CollisionShape3D.new()
		var sh_sphere := SphereShape3D.new()
		sh_sphere.radius = 1.05
		sh_col.shape = sh_sphere
		shackle.add_child(sh_col)
		_put_mesh(shackle, "HookLoop", CraftGeo.bevel_ring(0.75, 0.22, 0.16, 10), Palette.solid(Palette.ARC, 0.7), Vector3.ZERO)
		slot.add_child(shackle)
		_plate_slots[pid] = slot
		_plate_shackles[pid] = shackle
		_register_target(pid, "plate", slot, Vector3(4.5, 4.9, 1.0), Vector2(2.3, 2.4))

	# Pop-Up Barbican Turrets (x2) under splitting octagonal iris hatches.
	var turrets_root := Node3D.new()
	turrets_root.name = "TurretBays"
	_bastion_hull.add_child(turrets_root)
	for tid: String in TURRET_OFFSETS:
		var bay := Node3D.new()
		bay.name = "Bay_" + tid
		bay.position = TURRET_OFFSETS[tid]
		turrets_root.add_child(bay)
		var hatch_a := _add_mesh(bay, "HatchA", CraftGeo.bevel_box(Vector3(1.8, 0.35, 3.6), 0.05), charcoal, Vector3(-0.1, 0.2, 0.0))
		var hatch_b := _add_mesh(bay, "HatchB", CraftGeo.bevel_box(Vector3(1.8, 0.35, 3.6), 0.05), charcoal, Vector3(0.1, 0.2, 0.0))
		_turret_hatches[tid] = [hatch_a, hatch_b]
		var head := Node3D.new()
		head.name = "Head"
		head.position = Vector3(0.0, -1.6, 0.0)
		bay.add_child(head)
		_put_mesh(head, "Yoke", CraftGeo.bevel_box(Vector3(2.4, 2.0, 2.6), 0.10), copper, Vector3.ZERO)
		for bx: float in [-0.55, 0.55]:
			var barrel := _add_mesh(head, "Barrel_%s" % ("L" if bx < 0.0 else "R"),
				CraftGeo.bevel_cyl(0.28, 0.24, 2.6, 8), brass, Vector3(bx, 0.25, 1.9))
			barrel.rotation.x = PI * 0.5
		_turret_heads[tid] = head
		_register_target(tid, "turret", head, Vector3(2.8, 2.4, 3.2), Vector2(1.5, 1.2))

	# Gate Assembly: Articulated Drawbridge Ramp + Portcullis + Split Combination Vault Dials.
	var gate_root := Node3D.new()
	gate_root.name = "GateAssembly"
	_bastion_hull.add_child(gate_root)

	_drawbridge_hinge = Node3D.new()
	_drawbridge_hinge.name = "DrawbridgeHinge"
	_drawbridge_hinge.position = Vector3(0.0, SANCTUM_Y, BRIDGE_HINGE_Z)
	_drawbridge_hinge.rotation.x = BRIDGE_CLOSED_RAD
	gate_root.add_child(_drawbridge_hinge)

	_drawbridge_body = AnimatableBody3D.new()
	_drawbridge_body.name = "DrawbridgeBody"
	_drawbridge_body.sync_to_physics = false
	_drawbridge_body.collision_mask = 0
	var ramp_shape := CollisionShape3D.new()
	var ramp_hull := ConvexPolygonShape3D.new()
	ramp_hull.points = _bridge_ramp_corners()
	ramp_shape.shape = ramp_hull
	_drawbridge_body.add_child(ramp_shape)
	_drawbridge_heap = CollisionShape3D.new()
	var heap_hull := ConvexPolygonShape3D.new()
	heap_hull.points = _bridge_heap_corners()
	_drawbridge_heap.shape = heap_hull
	_drawbridge_heap.disabled = true
	_drawbridge_body.add_child(_drawbridge_heap)
	_put_mesh(_drawbridge_body, "DeckSlab", CraftGeo.bevel_box(Vector3(BRIDGE_WIDTH, BRIDGE_THICK, BRIDGE_LEN + BRIDGE_LEAD_M), 0.08),
		charcoal, Vector3(0.0, -BRIDGE_THICK * 0.5, (BRIDGE_LEN + BRIDGE_LEAD_M) * 0.5))
	for curb: float in [-1.0, 1.0]:
		_put_mesh(_drawbridge_body, "Curb_%s" % ("L" if curb < 0.0 else "R"),
			CraftGeo.bevel_box(Vector3(0.45, 0.55, BRIDGE_LEN), 0.05), brass, Vector3(curb * (BRIDGE_WIDTH * 0.5 - 0.22), 0.22, BRIDGE_LEN * 0.5))
	for k in 3:
		_put_mesh(_drawbridge_body, "ArrowChevron%d" % k,
			CraftGeo.bevel_box(Vector3(3.4, 0.08, 0.75), 0.02), _ramp_chevron_mat, Vector3(0.0, 0.05, 2.5 + float(k) * 3.4))
	_drawbridge_hinge.add_child(_drawbridge_body)

	_portcullis_body = AnimatableBody3D.new()
	_portcullis_body.name = "PortcullisGate"
	_portcullis_body.sync_to_physics = false
	_portcullis_body.position = Vector3(0.0, SANCTUM_Y + 3.4, 9.0)
	var gate_col := CollisionShape3D.new()
	var gate_box := BoxShape3D.new()
	gate_box.size = Vector3(8.2, 6.8, 0.8)
	gate_col.shape = gate_box
	_portcullis_body.add_child(gate_col)
	for bar in 5:
		_put_mesh(_portcullis_body, "Bar%d" % bar, CraftGeo.bevel_box(Vector3(0.45, 6.6, 0.55), 0.05),
			charcoal, Vector3(-3.2 + float(bar) * 1.6, 0.0, 0.0))
	gate_root.add_child(_portcullis_body)

	_vault_dial_l = _add_mesh(gate_root, "VaultDialL", CraftGeo.bevel_box(Vector3(3.6, 6.6, 0.7), 0.10), copper, Vector3(-1.9, SANCTUM_Y + 3.4, 8.1))
	_vault_dial_r = _add_mesh(gate_root, "VaultDialR", CraftGeo.bevel_box(Vector3(3.6, 6.6, 0.7), 0.10), copper, Vector3(1.9, SANCTUM_Y + 3.4, 8.1))

	# Inner Sanctum: Spinning Bullion Core Drum + Pneumatic Kickout Piston.
	var sanctum := Node3D.new()
	sanctum.name = "InnerSanctum"
	sanctum.position = Vector3(0.0, SANCTUM_Y + 2.4, 2.2)
	_bastion_hull.add_child(sanctum)

	_core_shaft = Node3D.new()
	_core_shaft.name = "CoreShaft"
	sanctum.add_child(_core_shaft)

	_core_visual = Node3D.new()
	_core_visual.name = "CoreDrumVisual"
	_core_shaft.add_child(_core_visual)
	var drum_mesh := _add_mesh(_core_visual, "CoreFlywheel", CraftGeo.bevel_cyl(2.4, 2.4, 3.2, 8), _core_mat, Vector3.ZERO)
	drum_mesh.rotation.x = PI * 0.5
	_add_mesh(_core_visual, "CoreBand", CraftGeo.bevel_ring(2.55, 0.65, 0.25, 16), brass, Vector3.ZERO).rotation.x = PI * 0.5
	_register_target("core_drum", "core", _core_shaft, Vector3(5.2, 5.2, 3.8), Vector2(2.7, 2.6))
	_lane = ThroughLane.new()
	add_child(_lane)
	_lane.setup(SANCTUM_Y, SANCTUM_HALF_W, 10.5, -9.0, 7.0, 11.0, charcoal, rear_wall)
	if _ctx != null and is_instance_valid(_ctx.player):
		_targets["core_drum"].add_collision_exception_with(_ctx.player.body())

	_kickout_piston = Node3D.new()
	_kickout_piston.name = "KickoutPiston"
	_kickout_piston.position = Vector3(0.0, -3.4, -1.6)
	_put_mesh(_kickout_piston, "RamHead", CraftGeo.bevel_box(Vector3(3.2, 1.8, 1.4), 0.10), brass, Vector3.ZERO)
	sanctum.add_child(_kickout_piston)


func _build_bell(parent: Node3D, node_name: String, at: Vector3, mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = node_name
	pivot.position = at
	parent.add_child(pivot)
	_put_mesh(pivot, "BellBody", CraftGeo.bevel_cyl(1.1, 0.55, 1.8, 10), mat, Vector3(0.0, -1.2, 0.0))
	return pivot


func _register_target(part_id: String, role_name: String, anchor: Node3D, box_size: Vector3, capsule: Vector2) -> void:
	var target := BossTarget.new()
	target.setup(self, role_name, part_id, box_size, capsule)
	target.name = "Lockhouse_" + part_id
	add_child(target)
	_targets[part_id] = target
	_visual_anchors[part_id] = anchor


static func _add_mesh(parent: Node3D, node_name: String, mesh: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
	return mi


# TipDeck-inspired zero-snag convex ramp profile: tapers down into the floor along +Z so fast balls never hop.
static func _put_mesh(parent: Node3D, node_name: String, mesh: Mesh, mat: Material, at: Vector3) -> void:
	var _mesh := _add_mesh(parent, node_name, mesh, mat, at)


static func _emit(mat: BaseMaterial3D, rest: float, peak: float) -> void:
	var _energy := FlashGuard.set_emission(mat, rest, peak)


static func _bridge_ramp_corners() -> PackedVector3Array:
	var half := BRIDGE_WIDTH * 0.5
	var full := BRIDGE_LEN + BRIDGE_LEAD_M
	return PackedVector3Array([
		Vector3(-half, 0.0, 0.0),
		Vector3(half, 0.0, 0.0),
		Vector3(-half, 0.0, BRIDGE_LEN),
		Vector3(half, 0.0, BRIDGE_LEN),
		Vector3(-half, -BRIDGE_BURIED_M, full),
		Vector3(half, -BRIDGE_BURIED_M, full),
		Vector3(-half, -BRIDGE_THICK, 0.0),
		Vector3(half, -BRIDGE_THICK, 0.0),
	])


static func _bridge_heap_corners() -> PackedVector3Array:
	var half := BRIDGE_WIDTH * 0.5
	var down := Basis(Vector3.RIGHT, -BRIDGE_OPEN_RAD)
	var out := PackedVector3Array()
	for x: float in [-half, half]:
		out.append_array([
			Vector3(x, -BRIDGE_THICK, 0.0),
			Vector3(x, -BRIDGE_THICK, BRIDGE_LEN),
			down * Vector3(x, -SANCTUM_Y - 0.5, 0.0),
			down * Vector3(x, -SANCTUM_Y - 0.5, BRIDGE_LEN),
		])
	return out


# ---- Procedural AnimationPlayer library (Idle -> Damaged -> Core Exposed -> Jackpot Meltdown + Rearm / Collapse) ----

func _build_animations() -> void:
	keep_anim = AnimationPlayer.new()
	keep_anim.name = "KeepAnim"
	keep_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	add_child(keep_anim)

	var lib := AnimationLibrary.new()
	_add_clip(lib, "idle", _clip_idle())
	_add_clip(lib, "damaged", _clip_damaged())
	_add_clip(lib, "core_exposed", _clip_core_exposed())
	_add_clip(lib, "core_exposed_loop", _clip_core_exposed_loop())
	_add_clip(lib, "jackpot_meltdown", _clip_jackpot_meltdown())
	_add_clip(lib, "rearm", _clip_rearm())
	_add_clip(lib, "collapse", _clip_collapse())
	var _added := keep_anim.add_animation_library("", lib)


func _clip_idle() -> Animation:
	var a := Animation.new()
	a.length = 4.0
	a.loop_mode = Animation.LOOP_LINEAR
	_val_track(a, "BastionHull:position", [[0.0, Vector3.ZERO], [4.0, Vector3.ZERO]])
	_val_track(a, "BastionHull:rotation:x", [[0.0, 0.0], [4.0, 0.0]])
	_val_track(a, "BastionHull/GateAssembly/DrawbridgeHinge:rotation:x", [[0.0, BRIDGE_CLOSED_RAD], [4.0, BRIDGE_CLOSED_RAD]])
	_val_track(a, "BastionHull/GateAssembly/PortcullisGate:position:y", [[0.0, SANCTUM_Y + 3.4], [4.0, SANCTUM_Y + 3.4]])
	_val_track(a, "BastionHull/GateAssembly/VaultDialL:position:x", [[0.0, -1.9], [4.0, -1.9]])
	_val_track(a, "BastionHull/GateAssembly/VaultDialR:position:x", [[0.0, 1.9], [4.0, 1.9]])
	_val_track(a, "BastionHull/GateAssembly/VaultDialL:rotation:z", [[0.0, 0.0], [4.0, TAU]])
	_val_track(a, "BastionHull/GateAssembly/VaultDialR:rotation:z", [[0.0, 0.0], [4.0, -TAU]])
	_val_track(a, "BastionHull/BelfryGantry/CounterweightL:position:y", [[0.0, 15.2], [2.0, 15.65], [4.0, 15.2]])
	_val_track(a, "BastionHull/BelfryGantry/CounterweightR:position:y", [[0.0, 15.2], [2.0, 15.65], [4.0, 15.2]])
	_val_track(a, "BastionHull/BelfryGantry/BellL:rotation:x", [[0.0, 0.0], [4.0, 0.0]])
	_val_track(a, "BastionHull/BelfryGantry/BellR:rotation:x", [[0.0, 0.0], [4.0, 0.0]])
	_val_track(a, "BastionHull/InnerSanctum/CoreShaft:position:z", [[0.0, 0.0], [4.0, 0.0]])
	_val_track(a, "BastionHull/InnerSanctum/CoreShaft/CoreDrumVisual:scale", [[0.0, Vector3.ONE], [4.0, Vector3.ONE]])
	_val_track(a, "BastionHull/InnerSanctum/KickoutPiston:position:z", [[0.0, -1.6], [4.0, -1.6]])
	_val_track(a, ".:keep_lamp_driver", [[0.0, 0.4], [2.0, 0.85], [4.0, 0.4]])
	_val_track(a, ".:seam_glow_driver", [[0.0, 0.1], [4.0, 0.1]])
	_val_track(a, ".:core_glow_driver", [[0.0, 0.15], [4.0, 0.15]])
	return a


func _clip_damaged() -> Animation:
	var a := Animation.new()
	a.length = DAMAGED_CLIP_S
	_val_track(a, "BastionHull:position", [
		[0.0, Vector3.ZERO],
		[0.10, Vector3(0.0, -0.14, -0.45)],
		[0.28, Vector3(0.0, 0.06, 0.10)],
		[DAMAGED_CLIP_S, Vector3.ZERO],
	])
	_val_track(a, "BastionHull:rotation:x", [
		[0.0, 0.0],
		[0.10, deg_to_rad(-2.6)],
		[0.32, deg_to_rad(0.6)],
		[DAMAGED_CLIP_S, 0.0],
	])
	_val_track(a, "BastionHull/GateAssembly/DrawbridgeHinge:rotation:x", [[0.0, BRIDGE_CLOSED_RAD], [DAMAGED_CLIP_S, BRIDGE_CLOSED_RAD]])
	_val_track(a, "BastionHull/BelfryGantry/BellL:rotation:x", [[0.0, 0.0], [0.16, deg_to_rad(10.0)], [0.42, deg_to_rad(-6.0)], [DAMAGED_CLIP_S, 0.0]])
	_val_track(a, "BastionHull/BelfryGantry/BellR:rotation:x", [[0.0, 0.0], [0.16, deg_to_rad(-10.0)], [0.42, deg_to_rad(6.0)], [DAMAGED_CLIP_S, 0.0]])
	_val_track(a, ".:seam_glow_driver", [[0.0, 0.25], [0.12, 1.0], [DAMAGED_CLIP_S, 0.55]])
	_val_track(a, ".:keep_lamp_driver", [[0.0, 0.6], [0.15, 1.0], [DAMAGED_CLIP_S, 0.75]])
	return a


func _clip_core_exposed() -> Animation:
	var a := Animation.new()
	a.length = 1.10
	# Gravity-accelerated drawbridge drop from -88 deg upright down to +14.48 deg flush ramp + settle bounce.
	_val_track(a, "BastionHull/GateAssembly/DrawbridgeHinge:rotation:x", [
		[0.0, BRIDGE_CLOSED_RAD],
		[0.35, lerpf(BRIDGE_CLOSED_RAD, BRIDGE_OPEN_RAD, 0.14)],
		[0.70, lerpf(BRIDGE_CLOSED_RAD, BRIDGE_OPEN_RAD, 0.58)],
		[BRIDGE_DROP_LAND_S, BRIDGE_OPEN_RAD + deg_to_rad(1.4)],
		[1.10, BRIDGE_OPEN_RAD],
	])
	_val_track(a, "BastionHull/BelfryGantry/CounterweightL:position:y", [[0.0, 15.2], [0.55, 21.8], [1.10, 21.8]])
	_val_track(a, "BastionHull/BelfryGantry/CounterweightR:position:y", [[0.0, 15.2], [0.55, 21.8], [1.10, 21.8]])
	_val_track(a, "BastionHull/GateAssembly/PortcullisGate:position:y", [[0.0, SANCTUM_Y + 3.4], [0.15, SANCTUM_Y + 3.4], [0.70, SANCTUM_Y + 8.8], [1.10, SANCTUM_Y + 8.8]])
	_val_track(a, "BastionHull/GateAssembly/VaultDialL:position:x", [[0.0, -1.9], [0.25, -1.9], [0.85, -5.2], [1.10, -5.2]])
	_val_track(a, "BastionHull/GateAssembly/VaultDialR:position:x", [[0.0, 1.9], [0.25, 1.9], [0.85, 5.2], [1.10, 5.2]])
	_val_track(a, "BastionHull/InnerSanctum/CoreShaft:position:z", [[0.0, 0.0], [0.40, 0.0], [0.95, 2.2], [1.10, 2.2]])
	_val_track(a, "BastionHull/InnerSanctum/CoreShaft/CoreDrumVisual:rotation:z", [[0.0, 0.0], [1.10, PI]])
	_val_track(a, ".:keep_lamp_driver", [[0.0, 0.6], [1.10, 1.0]])
	_val_track(a, ".:core_glow_driver", [[0.0, 0.25], [0.95, 1.0], [1.10, 1.0]])
	return a


func _clip_core_exposed_loop() -> Animation:
	var a := Animation.new()
	a.length = 2.0
	a.loop_mode = Animation.LOOP_LINEAR
	_val_track(a, "BastionHull/GateAssembly/DrawbridgeHinge:rotation:x", [[0.0, BRIDGE_OPEN_RAD], [2.0, BRIDGE_OPEN_RAD]])
	_val_track(a, "BastionHull/InnerSanctum/CoreShaft:position:z", [[0.0, 2.2], [2.0, 2.2]])
	_val_track(a, "BastionHull/InnerSanctum/CoreShaft/CoreDrumVisual:rotation:z", [[0.0, 0.0], [2.0, TAU]])
	_val_track(a, "BastionHull/InnerSanctum/CoreShaft/CoreDrumVisual:scale", [
		[0.0, Vector3.ONE],
		[1.0, Vector3.ONE * 1.06],
		[2.0, Vector3.ONE],
	])
	_val_track(a, ".:core_glow_driver", [[0.0, 0.75], [1.0, 1.0], [2.0, 0.75]])
	return a


func _clip_jackpot_meltdown() -> Animation:
	var a := Animation.new()
	a.length = MELTDOWN_CLIP_S
	_val_track(a, "BastionHull/GateAssembly/DrawbridgeHinge:rotation:x", [[0.0, BRIDGE_OPEN_RAD], [MELTDOWN_CLIP_S, BRIDGE_OPEN_RAD]])
	_val_track(a, "BastionHull/InnerSanctum/CoreShaft:position:z", [[0.0, 2.2], [0.45, 2.6], [MELTDOWN_CLIP_S, 2.2]])
	_val_track(a, "BastionHull/InnerSanctum/CoreShaft/CoreDrumVisual:rotation:z", [[0.0, 0.0], [MELTDOWN_CLIP_S, 3.0 * TAU]])
	_val_track(a, "BastionHull/InnerSanctum/CoreShaft/CoreDrumVisual:scale", [
		[0.0, Vector3.ONE],
		[0.20, Vector3.ONE * 1.38],
		[0.48, Vector3.ONE * 0.84],
		[0.85, Vector3.ONE * 1.12],
		[MELTDOWN_CLIP_S, Vector3.ONE],
	])
	_val_track(a, "BastionHull/InnerSanctum/KickoutPiston:position:z", [
		[0.0, -1.6],
		[0.20, -1.6],
		[0.42, 2.6],
		[0.95, 2.6],
		[1.45, -1.6],
		[MELTDOWN_CLIP_S, -1.6],
	])
	# Twin belfry bells tolling dynamically during Jackpot Meltdown (<= 2 Hz cadence, FlashGuard-safe).
	_val_track(a, "BastionHull/BelfryGantry/BellL:rotation:x", [
		[0.0, 0.0],
		[0.35, deg_to_rad(32.0)],
		[0.90, deg_to_rad(-28.0)],
		[1.50, deg_to_rad(20.0)],
		[2.10, deg_to_rad(-12.0)],
		[MELTDOWN_CLIP_S, 0.0],
	])
	_val_track(a, "BastionHull/BelfryGantry/BellR:rotation:x", [
		[0.0, 0.0],
		[0.35, deg_to_rad(-32.0)],
		[0.90, deg_to_rad(28.0)],
		[1.50, deg_to_rad(-20.0)],
		[2.10, deg_to_rad(12.0)],
		[MELTDOWN_CLIP_S, 0.0],
	])
	_val_track(a, "BastionHull:position", [
		[0.0, Vector3.ZERO],
		[0.40, Vector3(0.0, 0.18, -0.18)],
		[0.85, Vector3(0.0, -0.14, 0.14)],
		[1.35, Vector3(0.0, 0.14, -0.10)],
		[1.85, Vector3(0.0, -0.08, 0.08)],
		[MELTDOWN_CLIP_S, Vector3.ZERO],
	])
	_val_track(a, ".:core_glow_driver", [[0.0, 1.0], [0.5, 0.65], [1.0, 1.0], [1.5, 0.65], [2.0, 1.0], [MELTDOWN_CLIP_S, 0.7]])
	_val_track(a, ".:seam_glow_driver", [[0.0, 1.0], [1.4, 0.75], [MELTDOWN_CLIP_S, 0.4]])
	return a


func _clip_rearm() -> Animation:
	var a := Animation.new()
	a.length = REARM_CLIP_S
	_val_track(a, "BastionHull/GateAssembly/DrawbridgeHinge:rotation:x", [[0.0, BRIDGE_OPEN_RAD], [REARM_CLIP_S, BRIDGE_CLOSED_RAD]])
	_val_track(a, "BastionHull/GateAssembly/PortcullisGate:position:y", [[0.0, SANCTUM_Y + 8.8], [REARM_CLIP_S, SANCTUM_Y + 3.4]])
	_val_track(a, "BastionHull/GateAssembly/VaultDialL:position:x", [[0.0, -5.2], [REARM_CLIP_S, -1.9]])
	_val_track(a, "BastionHull/GateAssembly/VaultDialR:position:x", [[0.0, 5.2], [REARM_CLIP_S, 1.9]])
	_val_track(a, "BastionHull/InnerSanctum/CoreShaft:position:z", [[0.0, 2.2], [REARM_CLIP_S, 0.0]])
	_val_track(a, "BastionHull/BelfryGantry/CounterweightL:position:y", [[0.0, 21.8], [REARM_CLIP_S, 15.2]])
	_val_track(a, "BastionHull/BelfryGantry/CounterweightR:position:y", [[0.0, 21.8], [REARM_CLIP_S, 15.2]])
	_val_track(a, ".:core_glow_driver", [[0.0, 0.7], [REARM_CLIP_S, 0.15]])
	return a


func _clip_collapse() -> Animation:
	var a := Animation.new()
	a.length = COLLAPSE_CLIP_S
	# Drawbridge stays locked down at BRIDGE_OPEN_RAD as a permanent stunt ramp after collapse.
	_val_track(a, "BastionHull/GateAssembly/DrawbridgeHinge:rotation:x", [[0.0, BRIDGE_OPEN_RAD], [COLLAPSE_CLIP_S, BRIDGE_OPEN_RAD]])
	_val_track(a, "BastionHull:position", [[0.0, Vector3.ZERO], [COLLAPSE_CLIP_S, Vector3(0.0, -0.55, 0.0)]])
	_val_track(a, "BastionHull:rotation:x", [[0.0, 0.0], [COLLAPSE_CLIP_S, deg_to_rad(-3.5)]])
	_val_track(a, "BastionHull/InnerSanctum/CoreShaft:position:z", [[0.0, 2.2], [COLLAPSE_CLIP_S, 0.4]])
	_val_track(a, ".:keep_lamp_driver", [[0.0, 0.7], [COLLAPSE_CLIP_S, 0.1]])
	_val_track(a, ".:seam_glow_driver", [[0.0, 0.5], [COLLAPSE_CLIP_S, 0.0]])
	_val_track(a, ".:core_glow_driver", [[0.0, 0.8], [COLLAPSE_CLIP_S, 0.05]])
	return a


static func _add_clip(lib: AnimationLibrary, clip: String, anim: Animation) -> void:
	var _added := lib.add_animation(clip, anim)


static func _val_track(anim: Animation, path: String, keys: Array) -> void:
	var idx := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(idx, NodePath(path))
	anim.track_set_interpolation_type(idx, Animation.INTERPOLATION_LINEAR)
	for entry: Array in keys:
		var _key := anim.track_insert_key(idx, float(entry[0]), entry[1])
