extends Node3D

# Shared deep-module foundation for Scrapkeep's 4-world mechanical Bash Toy centerpieces.
# Conforms to BossContract.MODULE and manages BossTarget sub-bodies (BossContract.TARGET).
#
# Guarantees enforced across all world centerpieces:
# - Manual-advance AnimationPlayer driven strictly inside step_sim(delta, ...) for 60 / 90 / 120 Hz parity.
# - Deterministic same-tick hit queue (sorted by part_id, kind, punch before resolution).
# - Zero-snag hinged access ramp with under-ramp no-crush gating on both drop and rearm.
# - Anti-stall speed hysteresis (presses slowed/stopped balls harder; never stops or clamps rolling balls).
# - Spatial HUD hysteresis (separate show/hide thresholds), FlashGuard-clamped emissions,
#   and BossModel.clear_around camera cutaway on overhead arches/brows.

const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Augments := preload("res://src/movement/augments.gd")
const BossPosture := preload("res://src/combat/boss_posture.gd")
const CraftGeo := preload("res://src/combat/elite_affixes.gd")
const BossTarget := preload("res://src/boss/boss_target.gd")
const BossModel := preload("res://src/boss/boss_model.gd")
const ThroughLane := preload("res://src/boss/through_lane.gd")
const GameContext := preload("res://src/core/context.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")

enum State { IDLE, DAMAGED, CORE_EXPOSED, JACKPOT_MELTDOWN, REARM, COLLAPSED }
const STATE_NAMES := ["idle", "damaged", "core_exposed", "jackpot_meltdown", "rearm", "collapsed"]

const FURNACE_ORANGE := Color("ff8a2a")
const DEFAULT_CRUISE := 14.0
const HUD_SHOW_M := 110.0
const HUD_HIDE_M := 130.0
const STALL_ENTER_RATIO := 0.45
const STALL_EXIT_RATIO := 0.62
const STALL_BUILD_S := 0.85
const RAMP_CLOSED_RAD := deg_to_rad(-86.0)
const RAMP_OPEN_RAD := 0.2526802551 # asin(3.0 / 12.0) -> ~14.48 deg; far toe meets y = 0.0
const RAMP_CLEAR_MARGIN := 1.2
const PITCH_STEPS := [0, 2, 4, 7, 9, 12]

signal state_changed(from_state: String, to_state: String)
signal ramp_lowered(early_shortcut: bool)
signal jackpot_triggered(cycle: int, chunks_taken: int, kickout: Vector3)

# Animated emission driver properties driven by AnimationPlayer TYPE_VALUE tracks (clamped through FlashGuard).
var beacon_glow_driver := 0.5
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
var early_opens := 0

# Identity & geometry configuration (set by subclass in _configure_toy).
var _toy_id := "bash_toy"
var _toy_world := 1
var _toy_label := "Bash Toy"
var _core_part_id := "core"
var _target_prefix := "BashToy_"
var _anim_name := "ToyAnim"
var _sanctum_y := 3.0
var _sanctum_half_w := 4.8
var _sanctum_min_z := -3.0
var _ramp_width := 7.6
var _ramp_len := 12.0
var _ramp_thick := 0.55
var _ramp_lead := 2.4
var _ramp_buried := 0.6
var _ramp_hinge_z := 10.2
var _ramp_closed_rad := RAMP_CLOSED_RAD
var _ramp_open_rad := RAMP_OPEN_RAD
var _exposed_open_s := 7.5
var _ramp_land_s := 0.95
var _damaged_clip_s := 0.65
var _meltdown_clip_s := 2.80
var _rearm_clip_s := 1.20
var _base_plating := 95.0
var _scrap_jackpot := 75
var _cogs_jackpot := 12

var _ctx: GameContext
var _audio: Node
var _effects: Node
var _spec := {}
var _active := false
var _floor_y := 0.0
var _cruise := DEFAULT_CRUISE
var _posture: BossPosture
var _tick_index := 0

# Hysteresis & ramp safety runtime state.
var _ball_stalled := false
var _stall_t := 0.0
var _hud_shown := false
var _ramp_solid := false
var _ramp_landed := false
var _rearm_waiting_clear := false
var _exposed_loop_active := false
var _exposed_hold_left := 0.0

# Deterministic same-tick hit queue.
var _pending_hits: Array[Dictionary] = []

# Shared node references.
var anim_player: AnimationPlayer
var _ramp_hinge: Node3D
var _ramp_body: AnimatableBody3D
var _ramp_heap: CollisionShape3D
var _core_anchor: Node3D
var _cutaway_meshes: Array = []

var _lane: ThroughLane
var _ball_now := Vector3.INF
var _ball_vel := Vector3.ZERO

var _targets: Dictionary[String, BossTarget] = {} # part_id -> BossTarget
var _visual_anchors: Dictionary[String, Node3D] = {} # part_id -> Node3D
var _ramp_chevron_mat: StandardMaterial3D


func setup(spec_in: Dictionary = {}, ctx_ref: Variant = null, audio_ref: Variant = null, effects_ref: Variant = null) -> void:
	_configure_toy()
	_spec = spec_in.duplicate(true)
	_ctx = ctx_ref
	_audio = audio_ref
	_effects = effects_ref
	max_cycles = maxi(1, int(_spec.get("cycles", 4)))
	max_hp = float(_spec.get("hp", 300.0 * max_cycles))
	hp = max_hp
	_cruise = float(_spec.get("cruise_speed", DEFAULT_CRUISE))  # gone-name-ok
	_floor_y = global_position.y
	if anim_player == null:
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
	early_opens = 0
	_tick_index = 0
	_ball_stalled = false
	_stall_t = 0.0
	_hud_shown = false
	_ramp_solid = false
	_ramp_landed = false
	_rearm_waiting_clear = false
	_exposed_loop_active = false
	_exposed_hold_left = 0.0
	_ball_now = Vector3.INF
	_ball_vel = Vector3.ZERO
	_pending_hits.clear()
	_init_posture()
	_reset_toy_state()
	_set_state(State.IDLE, true)
	_sync_all_colliders(Vector3.INF)


func _exit_tree() -> void:
	if not _cutaway_meshes.is_empty():
		BossModel.give_back(_cutaway_meshes)


func _init_posture() -> void:
	var posture_cfg: Dictionary = {
		"curve": 1.6,
		"ram_shatters": true,
		"stagger_seconds": float(_spec.get("exposed_open_s", _exposed_open_s)),
		"heavy_ratio": 1.6,
		"drain_rate_scale": 0.0,
	}
	_posture = BossPosture.new(posture_cfg)
	_posture.chunks = max_cycles


# ---- Uniform public queries ----

func bash_toy_id() -> String:
	return _toy_id


func world_id() -> int:
	return _toy_world


func state_name() -> String:
	return STATE_NAMES[clampi(state, 0, STATE_NAMES.size() - 1)]


func ramp_angle_deg() -> float:
	return rad_to_deg(_ramp_hinge.rotation.x) if _ramp_hinge != null else rad_to_deg(_ramp_closed_rad)


func ramp_solid() -> bool:
	return _ramp_solid


func core_exposed_offset() -> float:
	return _core_anchor.position.z if _core_anchor != null else 0.0


func hud_visible() -> bool:
	return _hud_shown


func target_node(part_id: String) -> Node3D:
	var found: BossTarget = _targets.get(part_id, null)
	return found


func all_targets() -> Array:
	return _targets.values()


func current_clip() -> String:
	return String(anim_player.assigned_animation) if anim_player != null else ""


func objective_key() -> String:
	return ""


func snapshot() -> Dictionary:
	var base := {
		"id": _toy_id,
		"world": _toy_world,
		"label": _toy_label,
		"state": state_name(),
		"clip": current_clip(),
		"cycle": cycle,
		"chunks_left": chunks_left(),
		"hp": hp,
		"posture": posture(),
		"ramp_deg": snappedf(ramp_angle_deg(), 0.01),
		"ramp_solid": _ramp_solid,
		"core_offset": snappedf(core_exposed_offset(), 0.01),
		"ball_stalled": _ball_stalled,
		"jackpots": jackpots,
		"lane_open": _lane != null and _lane.open,
		"clean_passes": _lane.clean_passes if _lane != null else 0,
	}
	base.merge(_extra_snapshot(), true)
	return base


func force_state(target_state: String) -> bool:
	var idx := STATE_NAMES.find(target_state)
	if idx < 0:
		return false
	_rearm_waiting_clear = false
	if idx == State.CORE_EXPOSED:
		_exposed_loop_active = false
		_exposed_hold_left = float(_spec.get("exposed_open_s", _exposed_open_s))
		_ramp_solid = false
		_ramp_landed = false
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
	if _lane != null:
		_lane.set_there(true)
	if anim_player == null:
		setup(_spec, _ctx, _audio, _effects)
	else:
		reset_state()


func exit_arena() -> void:
	_active = false
	visible = false
	if _lane != null:
		_lane.set_there(false)
	for target: BossTarget in _targets.values():
		target.set_solid(false)
	if _ramp_body != null:
		_ramp_body.collision_layer = 0
	if _lane != null:
		_lane.set_open(false)
	if not _cutaway_meshes.is_empty():
		BossModel.give_back(_cutaway_meshes)


func active() -> bool:
	return _active


func ground_height_at(point: Vector3) -> float:
	if not _active:
		return _floor_y
	var local := _to_local_point(point)
	if _ramp_solid and absf(local.x) <= _ramp_width * 0.5:
		var flat_len := _ramp_len * cos(_ramp_open_rad)
		var along := local.z - _ramp_hinge_z
		if along >= 0.0 and along <= flat_len + _ramp_lead:
			var t := clampf(along / flat_len, 0.0, 1.0)
			return global_position.y + _sanctum_y * (1.0 - t)
	if state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN, State.COLLAPSED] \
			and absf(local.x) <= _sanctum_half_w and local.z >= _sanctum_min_z and local.z <= _ramp_hinge_z:
		return global_position.y + _sanctum_y
	return _floor_y


func music_state() -> Dictionary:
	return {
		"active": _active,
		"world": _toy_world,
		"phase": cycle,
		"state": state_name(),
		"staggered": staggered(),
		"intensity": clampf(float(cycle - 1) * 0.25 + (0.35 if state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN] else 0.0), 0.0, 1.0),
	}


func objective_text() -> String:
	var key := objective_key()
	var table := _objective_table()
	return String(table.get(key, "")) if key != "" else ""


# ---- Deterministic physics stepping (60 / 90 / 120 Hz parity) ----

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
	_ball_now = _to_local_point(ball_pos) if ball_pos.is_finite() else Vector3.INF
	_ball_vel = ball_vel
	_step_lane(delta)
	flush_hits()
	_update_hud_hysteresis(ball_pos)
	_update_stall_pressure(delta, ball_pos, ball_vel)
	_step_state_machine(delta, ball_pos)
	_advance_animation(delta)
	_step_toy(delta, ball_pos, ball_vel)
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
	return _is_part_live(String(target.point_id))


func charging() -> bool:
	return state == State.CORE_EXPOSED


func plating_for(target: Variant, strike_kind: String, _part: String) -> float:
	var id := String(target.point_id) if target != null else ""
	if id == _core_part_id and state == State.CORE_EXPOSED:
		return 0.01
	return _part_plating(id, strike_kind)


func hit_mult(target: Variant, strike_kind: String, _part: String) -> float:
	var id := String(target.point_id) if target != null else ""
	if id == _core_part_id and state == State.CORE_EXPOSED:
		return 2.0 if strike_kind in ["ram", "slam", "stomp"] else 1.25
	return _part_hit_mult(id, strike_kind)


func fight(_target: Variant) -> String:
	return "posture"


func posture() -> float:
	return _posture.posture if _posture != null else 0.0


func staggered() -> bool:
	return _posture != null and _posture.staggered


func stagger_left() -> float:
	return _posture.stagger_left if _posture != null else 0.0


func tally() -> Dictionary:
	var base := {"id": _toy_id, "world": _toy_world, "cycle": cycle, "jackpots": jackpots}
	base.merge(_extra_tally(), true)
	return base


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
	if id == _core_part_id and state == State.CORE_EXPOSED:
		return "amber"
	return _part_tint(id, wanted)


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
	return result


func on_struck(target: Variant, strike_kind: String, part: String, result: Dictionary) -> void:
	if not _active or state == State.COLLAPSED:
		return
	var id := part if part != "" else (String(target.point_id) if target != null else "hull")
	if id == _core_part_id and state == State.CORE_EXPOSED:
		_trigger_core_jackpot(strike_kind, result)
		return
	_handle_part_hit(id, strike_kind, result)


func take_damage(_target: Variant, amount: float, _full: bool, part: String) -> float:
	if not _active or state == State.COLLAPSED or amount <= 0.0:
		return 0.0
	var applied := amount if (part == _core_part_id and state == State.CORE_EXPOSED) else amount * 0.15
	hp = maxf(0.0, hp - applied)
	return applied


# ---- Shared core choreography ----

func _open_core_window(early_shortcut: bool) -> void:
	if state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN, State.COLLAPSED]:
		return
	if early_shortcut:
		early_opens += 1
	_exposed_loop_active = false
	_exposed_hold_left = float(_spec.get("exposed_open_s", _exposed_open_s))
	_ramp_solid = false
	_ramp_landed = false
	_rearm_waiting_clear = false
	_posture.open(_exposed_hold_left, _tick_index)
	_set_state(State.CORE_EXPOSED, false)
	ramp_lowered.emit(early_shortcut)
	_play_sfx("boss_stagger", global_position)


# The ball goes through the core. A pass counts by speed and line, a slam by its timing, a shot as one plate.
func _step_lane(delta: float) -> void:
	if _lane == null:
		return
	_lane.step(delta, _ball_now)
	if _lane.crosses(_ball_now, _core_local(), global_transform) and state == State.CORE_EXPOSED:
		queue_hit(_core_part_id, "ram", _ball_vel.length() * 4.0)


func _core_local() -> Vector3:
	return _to_local_point(_core_anchor.global_position) if _core_anchor != null else Vector3.INF


func _trigger_core_jackpot(strike_kind: String, _result: Dictionary) -> void:
	var clean := false
	var chunks_taken := 2 if strike_kind in ["slam", "stomp"] else 1
	if strike_kind == "ram" and _ball_now.is_finite():
		var verdict := ThroughLane.judge(_ball_now, global_basis.inverse() * _ball_vel, _core_local())
		clean = bool(verdict["clean"])
		chunks_taken = int(verdict["plates"])
		_lane.count(clean)
	chunks_taken = mini(chunks_taken, maxi(1, _posture.chunks))
	_posture.chunks = maxi(0, _posture.chunks - chunks_taken)
	_posture.cracked = true
	hp = maxf(0.0, hp - (max_hp / float(max_cycles)) * float(chunks_taken))
	jackpots += 1
	var push := ThroughLane.push_for(_ball_vel) if clean else Vector3.ZERO
	if push != Vector3.ZERO and _ctx != null and is_instance_valid(_ctx.player):
		_ctx.player.add_velocity(push)
		kicks_applied += 1
	# The winnings lie where the ball is going: out at the back for a pass, before the ramp for a shot.
	var exit_dir := global_basis.z.normalized()
	if strike_kind == "ram" and (global_basis.inverse() * _ball_vel).z < 0.0:
		exit_dir = -exit_dir
	_drop_jackpot_loot(exit_dir, chunks_taken)
	_set_state(State.JACKPOT_MELTDOWN, false)
	jackpot_triggered.emit(cycle, chunks_taken, push)
	_play_sfx("boss_chunk_crack", global_position, 1.0 + float(jackpots) * 0.06)
	_spawn_ring(global_position + Vector3.UP * (_sanctum_y + 1.0), 14.0, Palette.CUT_GOLD)


func _set_state(next: int, immediate: bool) -> void:
	var prev := state
	state = next
	state_clock = 0.0
	if anim_player != null:
		var clip := _clip_for_state(next)
		if anim_player.has_animation(clip):
			anim_player.play(clip)
			anim_player.seek(0.0, true)
	_on_enter_state(next, immediate)
	if not immediate and prev != next:
		state_changed.emit(STATE_NAMES[prev], STATE_NAMES[next])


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
			if state_clock >= _damaged_clip_s:
				_set_state(State.IDLE, false)
		State.CORE_EXPOSED:
			if not _ramp_landed and state_clock >= _ramp_land_s:
				# Never solidify ramp down onto a ball standing under its span.
				if not _ball_under_ramp(ball_pos):
					_ramp_landed = true
					_ramp_solid = true
			var exposed_len := anim_player.get_animation("core_exposed").length \
				if (anim_player != null and anim_player.has_animation("core_exposed")) else (_ramp_land_s + 0.35)
			if not _exposed_loop_active and state_clock >= exposed_len:
				_exposed_loop_active = true
				if anim_player != null and anim_player.has_animation("core_exposed_loop"):
					anim_player.play("core_exposed_loop")
					anim_player.seek(0.0, true)
			_exposed_hold_left = maxf(0.0, _exposed_hold_left - delta)
			if _exposed_hold_left <= 0.0:
				_begin_rearm(ball_pos)
		State.JACKPOT_MELTDOWN:
			if state_clock >= _meltdown_clip_s:
				if _posture.chunks <= 0 or hp <= 0.01:
					_set_state(State.COLLAPSED, false)
				else:
					cycle = mini(max_cycles, cycle + 1)
					_begin_rearm(ball_pos)
		State.REARM:
			if _rearm_waiting_clear:
				if not _ball_under_ramp(ball_pos):
					_rearm_waiting_clear = false
					_ramp_solid = false
					state_clock = 0.0
					if anim_player != null and anim_player.has_animation("rearm"):
						anim_player.play("rearm")
						anim_player.seek(0.0, true)
				else:
					state_clock = 0.0
			elif state_clock >= _rearm_clip_s and not (_lane != null and _lane.inside(_ball_now)): # it never shuts on the ball
				_on_rearm_reset()
				_set_state(State.IDLE, false)
		State.COLLAPSED:
			_ramp_solid = true


func _begin_rearm(ball_pos: Vector3) -> void:
	_exposed_loop_active = false
	_rearm_waiting_clear = _ball_under_ramp(ball_pos)
	_ramp_solid = _rearm_waiting_clear
	_ramp_landed = false
	_set_state(State.REARM, false)
	if _rearm_waiting_clear and anim_player != null:
		anim_player.pause()


func _advance_animation(delta: float) -> void:
	if anim_player == null or _rearm_waiting_clear:
		return
	if anim_player.is_playing():
		anim_player.advance(delta)


func _update_hud_hysteresis(ball_pos: Vector3) -> void:
	if not ball_pos.is_finite():
		return
	var dist := Vector2(ball_pos.x - global_position.x, ball_pos.z - global_position.z).length()
	if not _hud_shown and dist <= HUD_SHOW_M:
		_hud_shown = true
	elif _hud_shown and dist >= HUD_HIDE_M:
		_hud_shown = false


func _update_stall_pressure(delta: float, ball_pos: Vector3, ball_vel: Vector3) -> void:
	if not ball_pos.is_finite():
		_ball_stalled = false
		_stall_t = 0.0
		return
	var speed := Vector2(ball_vel.x, ball_vel.z).length()
	var ratio := speed / maxf(_cruise, 1.0)
	if not _ball_stalled:
		if ratio < STALL_ENTER_RATIO:
			_stall_t = minf(STALL_BUILD_S, _stall_t + delta)
			if _stall_t >= STALL_BUILD_S:
				_ball_stalled = true
		else:
			_stall_t = maxf(0.0, _stall_t - delta * 2.0)
	else:
		if ratio >= STALL_EXIT_RATIO:
			_ball_stalled = false
			_stall_t = 0.0


func _drop_jackpot_loot(exit_dir: Vector3, plates: int) -> void:
	if _ctx == null or _ctx.build == null or _ctx.build.get("scrap") == null:
		return
	var start := global_position + exit_dir * (_ramp_hinge_z + 2.0) + Vector3.UP * 2.2
	var field: ScrapField = _ctx.build.get("scrap")
	field.begin_batch()
	field.drop_line(start, exit_dir, 22.0, _scrap_jackpot * plates, _ctx.rng)
	field.drop_cogs_line(start, exit_dir, 22.0, _cogs_jackpot * plates)
	field.end_batch()


func _apply_emissive_drivers() -> void:
	var dim := 0.55 if MotionPrefs.reduced_motion else 1.0
	_apply_toy_emissives(dim)


func _sync_all_colliders(ball_pos: Vector3) -> void:
	for id: String in _targets:
		var target := _targets[id]
		var anchor := _visual_anchors[id]
		target.move_to(anchor.global_position, anchor.global_basis)
		target.set_solid(target_live(target) and not (id == "hull" and _lane_open()))
	if _lane != null and _lane.open != _lane_open():
		_lane.set_open(_lane_open())

	if _ramp_body != null:
		if state in [State.IDLE, State.DAMAGED]:
			_ramp_body.collision_layer = 1 << 2
			if _ramp_heap != null:
				_ramp_heap.disabled = true
		elif _ramp_solid and not _rearm_waiting_clear:
			_ramp_body.collision_layer = 1
			if _ramp_heap != null:
				_ramp_heap.disabled = false
		else:
			_ramp_body.collision_layer = 0
			if _ramp_heap != null:
				_ramp_heap.disabled = true
		_ramp_body.force_update_transform()

	_sync_extra_colliders(ball_pos)


func _lane_open() -> bool:
	return _lane != null and (state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN, State.COLLAPSED] \
		or (state == State.REARM and _lane.inside(_ball_now)))


# The ball goes through the core; a shot still meets it.
func _build_lane(wall_out: float, back: float, front: float, wall_h: float, deck_mat: Material, door: Node3D) -> void:
	_lane = ThroughLane.new()
	add_child(_lane)
	_lane.setup(_sanctum_y, _sanctum_half_w, wall_out, back, front, wall_h, deck_mat, door)
	if _ctx != null and is_instance_valid(_ctx.player):
		_targets[_core_part_id].add_collision_exception_with(_ctx.player.body())


func _ball_under_ramp(ball_pos: Vector3) -> bool:
	if not ball_pos.is_finite():
		return false
	var local := _to_local_point(ball_pos)
	var flat_len := _ramp_len * cos(_ramp_open_rad)
	var along := local.z - _ramp_hinge_z
	if absf(local.x) > _ramp_width * 0.5 + RAMP_CLEAR_MARGIN:
		return false
	if along < -RAMP_CLEAR_MARGIN or along > flat_len + _ramp_lead + RAMP_CLEAR_MARGIN:
		return false
	var t := clampf(along / flat_len, 0.0, 1.0)
	var deck_y := _sanctum_y * (1.0 - t)
	return local.y < deck_y + 0.6 and local.y > -2.0


func _update_camera_cutaway() -> void:
	if _cutaway_meshes.is_empty() or not is_inside_tree():
		return
	var viewport := get_viewport()
	var cam := viewport.get_camera_3d() if viewport != null else null
	if cam != null:
		BossModel.clear_around(_cutaway_meshes, cam.global_position, 3.0, 14.0)


func _to_local_point(world_pos: Vector3) -> Vector3:
	return to_local(world_pos) if is_inside_tree() else (global_transform.affine_inverse() * world_pos)


func _set_glow(mat: StandardMaterial3D, color: Color, base_energy: float, peak_energy: float) -> void:
	if mat == null:
		return
	mat.albedo_color = color
	mat.emission = color
	var _energy := FlashGuard.set_emission(mat, base_energy, peak_energy)


func _play_sfx(cue: String, at: Vector3, pitch := 1.0) -> void:
	if _audio != null and is_instance_valid(_audio) and _audio.has_method("play_at"):
		_audio.call("play_at", cue, at, 0.0, pitch)


func _spawn_ring(at: Vector3, radius: float, color: Color) -> void:
	if _effects != null and is_instance_valid(_effects) and _effects.has_method("ring"):
		_effects.call("ring", at, radius, color)


# ---- Shared procedural geometry & AnimationPlayer helpers ----

func _build_ramp_assembly(parent: Node3D, hinge_name: String, deck_mat: Material, curb_mat: Material, chevron_mat: StandardMaterial3D) -> void:
	_ramp_chevron_mat = chevron_mat
	_ramp_hinge = Node3D.new()
	_ramp_hinge.name = hinge_name
	_ramp_hinge.position = Vector3(0.0, _sanctum_y, _ramp_hinge_z)
	_ramp_hinge.rotation.x = _ramp_closed_rad
	parent.add_child(_ramp_hinge)

	_ramp_body = AnimatableBody3D.new()
	_ramp_body.name = "RampBody"
	_ramp_body.sync_to_physics = false
	_ramp_body.collision_mask = 0
	var ramp_shape := CollisionShape3D.new()
	var ramp_hull := ConvexPolygonShape3D.new()
	ramp_hull.points = _ramp_corners()
	ramp_shape.shape = ramp_hull
	_ramp_body.add_child(ramp_shape)

	_ramp_heap = CollisionShape3D.new()
	var heap_hull := ConvexPolygonShape3D.new()
	heap_hull.points = _ramp_heap_corners()
	_ramp_heap.shape = heap_hull
	_ramp_heap.disabled = true
	_ramp_body.add_child(_ramp_heap)

	_put_mesh(_ramp_body, "DeckSlab", CraftGeo.bevel_box(Vector3(_ramp_width, _ramp_thick, _ramp_len + _ramp_lead), 0.08),
		deck_mat, Vector3(0.0, -_ramp_thick * 0.5, (_ramp_len + _ramp_lead) * 0.5))
	for curb: float in [-1.0, 1.0]:
		_put_mesh(_ramp_body, "Curb_%s" % ("L" if curb < 0.0 else "R"),
			CraftGeo.bevel_box(Vector3(0.45, 0.52, _ramp_len), 0.05), curb_mat,
			Vector3(curb * (_ramp_width * 0.5 - 0.22), 0.22, _ramp_len * 0.5))
	for k in 3:
		_put_mesh(_ramp_body, "ArrowChevron%d" % k,
			CraftGeo.bevel_box(Vector3(_ramp_width * 0.45, 0.08, 0.72), 0.02), chevron_mat,
			Vector3(0.0, 0.05, 2.5 + float(k) * 3.4))
	_ramp_hinge.add_child(_ramp_body)


func _ramp_corners() -> PackedVector3Array:
	var half := _ramp_width * 0.5
	var full := _ramp_len + _ramp_lead
	return PackedVector3Array([
		Vector3(-half, 0.0, 0.0),
		Vector3(half, 0.0, 0.0),
		Vector3(-half, 0.0, _ramp_len),
		Vector3(half, 0.0, _ramp_len),
		Vector3(-half, -_ramp_buried, full),
		Vector3(half, -_ramp_buried, full),
		Vector3(-half, -_ramp_thick, 0.0),
		Vector3(half, -_ramp_thick, 0.0),
	])


# The far lower edge lies under the floor too. Raised, it stood out of the ramp and stopped the ball.
func _ramp_heap_corners() -> PackedVector3Array:
	var half := _ramp_width * 0.5
	var down := Basis(Vector3.RIGHT, -_ramp_open_rad)
	var out := PackedVector3Array()
	for x: float in [-half, half]:
		out.append_array([
			Vector3(x, -_ramp_thick, 0.0),
			Vector3(x, -_ramp_thick, _ramp_len),
			down * Vector3(x, -_sanctum_y - 0.5, 0.0),
			down * Vector3(x, -_sanctum_y - 0.5, _ramp_len),
		])
	return out


func _register_target(part_id: String, role_name: String, anchor: Node3D, box_size: Vector3, capsule: Vector2) -> void:
	var target := BossTarget.new()
	target.setup(self, role_name, part_id, box_size, capsule)
	target.name = _target_prefix + part_id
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


func _build_animations() -> void:
	anim_player = AnimationPlayer.new()
	anim_player.name = _anim_name
	anim_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	add_child(anim_player)
	var lib := AnimationLibrary.new()
	_build_anim_clips(lib)
	var _added := anim_player.add_animation_library("", lib)


# For the parts nothing keeps a hold of.
static func _put_mesh(parent: Node3D, node_name: String, mesh: Mesh, mat: Material, at: Vector3) -> void:
	var _mesh := _add_mesh(parent, node_name, mesh, mat, at)


static func _add_clip(lib: AnimationLibrary, clip: String, anim: Animation) -> void:
	var _added := lib.add_animation(clip, anim)


static func _add_val_track(anim: Animation, path: String, keys: Array) -> void:
	var idx := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(idx, NodePath(path))
	anim.track_set_interpolation_type(idx, Animation.INTERPOLATION_LINEAR)
	for pair: Array in keys:
		var _key := anim.track_insert_key(idx, float(pair[0]), pair[1])


# ---- Subclass hooks ----

func _configure_toy() -> void:
	pass


func _reset_toy_state() -> void:
	pass


func _build_rig() -> void:
	pass


func _build_anim_clips(_lib: AnimationLibrary) -> void:
	pass


func _is_part_live(_id: String) -> bool:
	return true


func _part_plating(_id: String, _strike_kind: String) -> float:
	return _base_plating


func _part_hit_mult(_id: String, _strike_kind: String) -> float:
	return 1.0


func _part_tint(_id: String, wanted: String) -> String:
	return wanted


func _handle_part_hit(_id: String, _strike_kind: String, _result: Dictionary) -> void:
	pass


func _on_enter_state(_next: int, _immediate: bool) -> void:
	pass


func _on_rearm_reset() -> void:
	pass


func _step_toy(_delta: float, _ball_pos: Vector3, _vel: Vector3) -> void:
	pass


func _apply_toy_emissives(_motion_scale: float) -> void:
	pass


func _sync_extra_colliders(_ball_pos: Vector3) -> void:
	pass


func _objective_table() -> Dictionary:
	return {}


func _extra_snapshot() -> Dictionary:
	return {}


func _extra_tally() -> Dictionary:
	return {}


# Wind round a toy hurries a rolling ball along the ball's own way and never bends it. A ball at rest is set off down the wind.
static func hurried(ball_vel: Vector3, wind: Vector3) -> Vector3:
	var flat := Vector3(ball_vel.x, 0.0, ball_vel.z)
	return flat.normalized() if flat.length() > 2.0 else wind
