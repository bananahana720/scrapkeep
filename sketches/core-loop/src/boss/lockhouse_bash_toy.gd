extends "res://src/boss/bash_toy_base.gd"

# The Lockhouse (Strongbox No. 4): articulated fortress/vault bash toy centerpiece.
# Extends BashToyBase for BossContract.MODULE, BossTarget orchestration, MANUAL AnimationPlayer
# stepping, zero-snag hinged drawbridge ramp, under-ramp no-crush gating, and anti-stall hysteresis.

const WeakPoints := preload("res://src/boss/weak_points.gd")

# Geometry constants (metres, local space; front Vault Mouth faces +Z).
const SANCTUM_Y := 3.0
const SANCTUM_HALF_W := 4.8
const BRIDGE_WIDTH := 7.6
const BRIDGE_LEN := 12.0
const BRIDGE_HINGE_Z := 10.2
const BRIDGE_CLOSED_RAD := deg_to_rad(-88.0)
const BRIDGE_OPEN_RAD := RAMP_OPEN_RAD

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
const OBJECTIVES := {
	"lockhouse_locks": "Hit both vault locks",
	"lockhouse_plates": "Rip the bolted plates",
	"lockhouse_bridge": "Ride the lowered bridge",
	"lockhouse_core": "Ram the vault core",
	"lockhouse_meltdown": "Take the vault jackpot",
}

signal lock_notched(side: String, notches: int, required: int)
signal plate_changed(plate_id: String, plate_state: String)
signal bridge_dropped(early_shortcut: bool)
signal turret_fired(turret_id: String, origin: Vector3, target: Vector3, stalled_ball: bool)

var turret_shots := 0

var _weak: WeakPoints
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
var _brow_up := 0.0

var _bastion_hull: Node3D
var _portcullis_body: AnimatableBody3D
var _lock_semaphores: Dictionary[String, Node3D] = {}
var _plate_slots: Dictionary[String, Node3D] = {}
var _plate_shackles: Dictionary[String, AnimatableBody3D] = {}
var _turret_heads: Dictionary[String, Node3D] = {}
var _turret_hatches := {}

var _keep_lamp_mat: StandardMaterial3D
var _seam_mat: StandardMaterial3D
var _core_mat: StandardMaterial3D
var _lock_mats: Dictionary[String, StandardMaterial3D] = {}


func _configure_toy() -> void:
	_toy_id = "lockhouse"
	_toy_world = 1
	_toy_label = "The Lockhouse"
	_core_part_id = "core_drum"
	_target_prefix = "Lockhouse_"
	_anim_name = "KeepAnim"
	_sanctum_y = SANCTUM_Y
	_sanctum_half_w = SANCTUM_HALF_W
	_ramp_width = BRIDGE_WIDTH
	_ramp_len = BRIDGE_LEN
	_ramp_hinge_z = BRIDGE_HINGE_Z
	_ramp_closed_rad = BRIDGE_CLOSED_RAD
	_ramp_open_rad = BRIDGE_OPEN_RAD
	_exposed_open_s = BRIDGE_OPEN_SECONDS
	_ramp_land_s = BRIDGE_DROP_LAND_S
	_damaged_clip_s = DAMAGED_CLIP_S
	_meltdown_clip_s = MELTDOWN_CLIP_S
	_rearm_clip_s = REARM_CLIP_S
	_base_plating = BASE_PLATING


func setup(spec_in: Dictionary = {}, ctx_ref: Variant = null, audio_ref: Variant = null, effects_ref: Variant = null) -> void:
	var spec_norm := spec_in
	if spec_in.has("bridge_open_s") and not spec_in.has("exposed_open_s"):
		spec_norm = spec_in.duplicate(true)
		spec_norm["exposed_open_s"] = spec_in["bridge_open_s"]
	super.setup(spec_norm, ctx_ref, audio_ref, effects_ref)


func step_sim(delta: float, ball_pos: Vector3 = Vector3.INF, ball_vel: Vector3 = Vector3.ZERO) -> void:
	if _active and delta > 0.0 and _weak != null:
		_weak.step(clock + delta)
	super.step_sim(delta, ball_pos, ball_vel)


func exit_arena() -> void:
	super.exit_arena()
	if _portcullis_body != null:
		_portcullis_body.collision_layer = 0


func _reset_toy_state() -> void:
	turret_shots = 0
	_locks_required = maxi(1, int(_spec.get("locks_per_side", LOCK_NOTCHES_BASE)))
	_lock_notches = {"lock_l": 0, "lock_r": 0}
	_lock_yaw_target = {"lock_l": 0.0, "lock_r": 0.0}
	_lock_yaw_now = {"lock_l": 0.0, "lock_r": 0.0}
	_turrets_raised = false
	_turret_jam = {"turret_l": 0.0, "turret_r": 0.0}
	_turret_cd = {"turret_l": TURRET_BASE_CD * 0.5, "turret_r": TURRET_BASE_CD}
	_turret_yaw = {"turret_l": 0.0, "turret_r": 0.0}
	_brow_up = 0.0
	var parts: Array = []
	for i in PLATE_OFFSETS.size():
		parts.append({"id": "plate_%d" % i, "seal_hp": PLATE_SEAL_HP, "removes": "plate_armor"})
	_weak = WeakPoints.new(parts, {"chip": 0.4, "open_seconds": 12.0, "fit_seconds": 99.0}, true)
	for plate_id: String in _plate_pop_t.keys():
		_plate_pop_t[plate_id] = 0.0
		_plate_shed_t[plate_id] = 0.0
		_reset_plate_visual(plate_id)
	for lock_id: String in _lock_semaphores:
		_lock_semaphores[lock_id].position.y = 0.8


# ---- Lockhouse public queries ----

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


func objective_key() -> String:
	match state:
		State.CORE_EXPOSED:
			return "lockhouse_core" if _ramp_solid else "lockhouse_bridge"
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


func _objective_table() -> Dictionary:
	return OBJECTIVES


func _extra_snapshot() -> Dictionary:
	return {
		"locks": _lock_notches.duplicate(),
		"locks_required": _locks_required,
		"plates": plate_states(),
		"drawbridge_deg": snappedf(ramp_angle_deg(), 0.01),
		"drawbridge_solid": _ramp_solid,
		"core_z": snappedf(core_exposed_offset(), 0.01),
	}


func _extra_tally() -> Dictionary:
	return {
		"plates_left": intact_plate_count(),
		"locks": _lock_notches.duplicate(),
	}


# ---- BossTarget live / plating / hit overrides ----

func _is_part_live(id: String) -> bool:
	if id.begins_with("plate_"):
		return _weak != null and _weak.state(id) != WeakPoints.BROKEN
	if id == _core_part_id:
		return state == State.CORE_EXPOSED
	if id.begins_with("turret_"):
		return _turrets_raised and float(_turret_jam.get(id, 0.0)) <= 0.0 and state in [State.IDLE, State.DAMAGED]
	return true


func _part_plating(_id: String, strike_kind: String) -> float:
	var plate_bonus := 1.0 + float(intact_plate_count()) * PLATE_BONUS_SHARE
	var mult := 0.72 if strike_kind in ["arc", "special", "slam"] else 1.0
	return BASE_PLATING * plate_bonus * mult


func _part_hit_mult(id: String, strike_kind: String) -> float:
	if id.begins_with("plate_") and strike_kind in ["arc", "special"]:
		return 1.25
	return 1.0


func judge_hit(target: Variant, strike_kind: String, punch: float, smash: bool, tier: int, reel := false) -> Dictionary:
	var result := super.judge_hit(target, strike_kind, punch, smash, tier, reel)
	var id := String(result.get("part", "hull"))
	if id.begins_with("plate_"):
		result["weak"] = _weak.judge({
			"kind": strike_kind,
			"punch": punch,
			"plating": plating_for(target, strike_kind, id),
			"frame": _tick_index,
			"smash": smash,
			"tier": tier,
			"hp": hp,
			"max_hp": max_hp,
			"point": id,
			"reel": bool(result.get("reel", false)),
			"speed_ratio": 1.0,
		})
	return result


func _handle_part_hit(id: String, strike_kind: String, result: Dictionary) -> void:
	if id == "lock_l" or id == "lock_r":
		_hit_lock(id, strike_kind)
		return
	if id.begins_with("plate_"):
		_hit_plate(id, strike_kind, result)
		return
	if id == "turret_l" or id == "turret_r":
		_hit_turret(id, strike_kind)
		return
	if state in [State.IDLE, State.DAMAGED]:
		if _center_plates_cleared() and strike_kind in ["slam", "harpoon"]:
			_open_core_window(true)
			return
		_turrets_raised = true
		_posture.apply(result, _tick_index)
		_set_state(State.DAMAGED, false)
		if _posture.staggered:
			_open_core_window(false)


func _hit_lock(lock_id: String, strike_kind: String) -> void:
	if state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN, State.REARM, State.COLLAPSED]:
		return
	_turrets_raised = true
	var step := 2 if strike_kind == "slam" else 1
	var now_count := mini(_locks_required, int(_lock_notches[lock_id]) + step)
	_lock_notches[lock_id] = now_count
	_lock_yaw_target[lock_id] = float(now_count) * (PI * 0.5)
	var total_notches := int(_lock_notches["lock_l"]) + int(_lock_notches["lock_r"])
	var pitch_idx := mini(total_notches, PITCH_STEPS.size() - 1)
	_play_sfx("warden_gate_clunk", _targets[lock_id].global_position, pow(2.0, float(PITCH_STEPS[pitch_idx]) / 12.0))
	lock_notched.emit(lock_id, now_count, _locks_required)
	_posture.hold(float(total_notches) / float(_locks_required * 2))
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
		_spawn_ring(_targets[plate_id].global_position, 4.5, Palette.ARC)
		plate_changed.emit(plate_id, "broken")
		if _center_plates_cleared() and state in [State.IDLE, State.DAMAGED]:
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


func _center_plates_cleared() -> bool:
	return _weak.state("plate_1") == WeakPoints.BROKEN and _weak.state("plate_2") == WeakPoints.BROKEN


func _open_core_window(early_shortcut: bool) -> void:
	if state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN, State.COLLAPSED]:
		return
	super._open_core_window(early_shortcut)
	bridge_dropped.emit(early_shortcut)
	_play_sfx("prop_crew_collapse", global_position + global_basis * Vector3(0.0, 2.0, BRIDGE_HINGE_Z), 0.85)


func _on_enter_state(next: int, _immediate: bool) -> void:
	if next == State.DAMAGED:
		_turrets_raised = true
	elif next == State.REARM:
		_locks_required = mini(4, int(_spec.get("locks_per_side", LOCK_NOTCHES_BASE)) + cycle - 1)


func _on_rearm_reset() -> void:
	_lock_notches = {"lock_l": 0, "lock_r": 0}
	_lock_yaw_target = {"lock_l": 0.0, "lock_r": 0.0}
	_posture.close()


# ---- Per-tick Lockhouse kinematics, turrets, emissives & extra colliders ----

func _step_toy(delta: float, ball_pos: Vector3, _vel: Vector3) -> void:
	_step_part_kinematics(delta, ball_pos)
	_step_turrets(delta, ball_pos)


func _step_part_kinematics(delta: float, ball_pos: Vector3) -> void:
	for lock_id: String in ["lock_l", "lock_r"]:
		var cur := move_toward(float(_lock_yaw_now[lock_id]), float(_lock_yaw_target[lock_id]), delta * 9.0)
		_lock_yaw_now[lock_id] = cur
		_visual_anchors[lock_id].rotation.y = cur
		var sema := _lock_semaphores[lock_id]
		sema.position.y = move_toward(sema.position.y, 0.8 + float(_lock_notches[lock_id]) * 1.55, delta * 7.0)
		var primed: bool = int(_lock_notches[lock_id]) >= _locks_required
		_set_glow(_lock_mats[lock_id], Palette.ARC if primed else Palette.LEDGER_CREAM,
			0.35 if primed else 0.0, 1.1 if primed else 0.06)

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


func _step_turrets(delta: float, ball_pos: Vector3) -> void:
	if not _turrets_raised or not ball_pos.is_finite() or state not in [State.IDLE, State.DAMAGED]:
		return
	var cadence := (TURRET_STALL_CADENCE if _ball_stalled else 1.0) * (1.0 + float(cycle - 1) * 0.15)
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


func _apply_toy_emissives(dim: float) -> void:
	var lamp_col := Palette.ARC if state == State.CORE_EXPOSED else (Palette.CUT_GOLD if state == State.JACKPOT_MELTDOWN else Palette.COPPER)
	_set_glow(_keep_lamp_mat, lamp_col, 0.35, maxf(0.25, beacon_glow_driver * 1.25 * dim))
	_set_glow(_seam_mat, FURNACE_ORANGE, 0.15, seam_glow_driver * 1.35 * dim)
	var core_col := Palette.CUT_GOLD if state == State.JACKPOT_MELTDOWN else Palette.ARC
	_set_glow(_core_mat, core_col, 0.3, core_glow_driver * 1.6 * dim)
	var live_ramp := state in [State.CORE_EXPOSED, State.JACKPOT_MELTDOWN, State.COLLAPSED]
	_set_glow(_ramp_chevron_mat, Palette.ARC if live_ramp else Palette.COPPER, 0.2, (1.15 if live_ramp else 0.25) * dim)


func _sync_extra_colliders(_ball_pos: Vector3) -> void:
	if _lane_open():
		for i in PLATE_OFFSETS.size():
			var target: BossTarget = _targets.get("plate_%d" % i, null)
			if target != null:
				target.set_solid(false)
	if _portcullis_body != null:
		var gate_closed := state in [State.IDLE, State.DAMAGED] \
			or (state == State.REARM and not _rearm_waiting_clear and state_clock > REARM_CLIP_S * 0.6 and not (_lane != null and _lane.inside(_ball_now)))
		_portcullis_body.collision_layer = (1 << 2) if gate_closed else 0
		_portcullis_body.force_update_transform()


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


# ---- Procedural graybox geometry builder ----

func _build_rig() -> void:
	var steel := Palette.solid(Palette.STEEL, 0.0)
	var charcoal := Palette.solid(Palette.CHARCOAL, 0.0)
	var rust := Palette.solid(Palette.RUST, 0.0)
	var copper := Palette.solid(Palette.COPPER, 0.0)
	var brass := Palette.solid(Palette.BRASS, 0.0)
	brass.metallic = float(Palette.BRASS_FINISH["metallic"])
	brass.roughness = float(Palette.BRASS_FINISH["roughness"])
	_keep_lamp_mat = Palette.solid(Palette.COPPER, 0.5)
	_seam_mat = Palette.solid(FURNACE_ORANGE, 0.0)
	_core_mat = Palette.solid(Palette.ARC, 0.4)
	var chevron_mat := Palette.solid(Palette.COPPER, 0.3)

	_bastion_hull = Node3D.new()
	_bastion_hull.name = "BastionHull"
	add_child(_bastion_hull)

	for side: float in [-1.0, 1.0]:
		var suffix := "L" if side < 0.0 else "R"
		_put_mesh(_bastion_hull, "Wing_" + suffix, CraftGeo.bevel_box(Vector3(6.2, 15.0, 20.0), 0.18), steel, Vector3(side * 7.9, 7.5, 0.0))
		_put_mesh(_bastion_hull, "Trim_" + suffix, CraftGeo.bevel_box(Vector3(6.5, 0.65, 20.4), 0.08), charcoal, Vector3(side * 7.9, 14.7, 0.0))
		_put_mesh(_bastion_hull, "Tower_" + suffix, CraftGeo.bevel_cyl(1.75, 1.55, 10.0, 10), rust, Vector3(side * 8.4, 19.5, 5.2))
		_put_mesh(_bastion_hull, "BoilerSeam_" + suffix, CraftGeo.bevel_box(Vector3(0.45, 9.0, 0.45), 0.04), _seam_mat, Vector3(side * 5.2, 7.5, 10.1))

	var rear_wall := _add_mesh(_bastion_hull, "RearWall", CraftGeo.bevel_box(Vector3(10.4, 15.0, 5.0), 0.16), steel, Vector3(0.0, 7.5, -7.5))
	_put_mesh(_bastion_hull, "SanctumFloor", CraftGeo.bevel_box(Vector3(10.0, SANCTUM_Y, 15.0), 0.08), charcoal, Vector3(0.0, SANCTUM_Y * 0.5, 2.5))
	var lintel_view := _add_mesh(_bastion_hull, "LintelArch", CraftGeo.bevel_box(Vector3(10.6, 3.2, 2.4), 0.12), charcoal, Vector3(0.0, 13.4, 9.2))
	_cutaway_meshes.append(lintel_view)
	_put_mesh(_bastion_hull, "KeepBeaconLamp", CraftGeo.bevel_cyl(0.85, 0.65, 1.4, 8), _keep_lamp_mat, Vector3(0.0, 16.0, 9.2))

	var belfry := Node3D.new()
	belfry.name = "BelfryGantry"
	_bastion_hull.add_child(belfry)
	_put_mesh(belfry, "CrossBeam", CraftGeo.bevel_box(Vector3(19.0, 1.2, 1.8), 0.08), charcoal, Vector3(0.0, 23.8, 5.2))
	_build_bell(belfry, "BellL", Vector3(-4.2, 23.0, 5.2), brass)
	_build_bell(belfry, "BellR", Vector3(4.2, 23.0, 5.2), brass)
	_put_mesh(belfry, "CounterweightL", CraftGeo.bevel_box(Vector3(1.6, 2.8, 1.6), 0.08), copper, Vector3(-6.4, 15.2, 8.8))
	_put_mesh(belfry, "CounterweightR", CraftGeo.bevel_box(Vector3(1.6, 2.8, 1.6), 0.08), copper, Vector3(6.4, 15.2, 8.8))
	for i in WINCH_EYES.size():
		var eye := Node3D.new()
		eye.name = "WinchEye%d" % i
		eye.position = WINCH_EYES[i]
		eye.add_to_group(Augments.ANCHOR_GROUP)
		_put_mesh(eye, "Ring", CraftGeo.bevel_ring(1.1, 0.28, 0.22, 14), brass, Vector3.ZERO)
		belfry.add_child(eye)

	var hull_anchor := Node3D.new()
	hull_anchor.name = "HullAnchor"
	hull_anchor.position = Vector3(0.0, 7.5, -1.0)
	_bastion_hull.add_child(hull_anchor)
	_register_target("hull", "hull", hull_anchor, Vector3(21.0, 14.5, 16.0), Vector2(10.0, 7.2))

	var locks_root := Node3D.new()
	locks_root.name = "FlankingLocks"
	_bastion_hull.add_child(locks_root)
	for lock_id: String in LOCK_OFFSETS:
		var base := Node3D.new()
		base.name = "Bastion_" + lock_id
		base.position = LOCK_OFFSETS[lock_id]
		locks_root.add_child(base)
		var lmat := Palette.solid(Palette.LEDGER_CREAM, 0.05)
		_lock_mats[lock_id] = lmat
		var drum := Node3D.new()
		drum.name = "Drum"
		base.add_child(drum)
		_put_mesh(drum, "GearBody", CraftGeo.bevel_cyl(2.2, 2.2, 4.4, 6), lmat, Vector3.ZERO)
		_put_mesh(drum, "ToothRing", CraftGeo.bevel_box(Vector3(4.9, 1.1, 1.1), 0.08), charcoal, Vector3.ZERO)
		_put_mesh(drum, "ToothCross", CraftGeo.bevel_box(Vector3(1.1, 1.1, 4.9), 0.08), charcoal, Vector3.ZERO)
		_lock_semaphores[lock_id] = _add_mesh(base, "Semaphore", CraftGeo.bevel_box(Vector3(0.8, 3.6, 0.8), 0.06), brass, Vector3(0.0, 0.8, -2.1))
		_register_target(lock_id, "lock", drum, Vector3(4.8, 4.6, 4.8), Vector2(2.4, 2.3))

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

	var gate_root := Node3D.new()
	gate_root.name = "GateAssembly"
	_bastion_hull.add_child(gate_root)
	_build_ramp_assembly(gate_root, "DrawbridgeHinge", charcoal, brass, chevron_mat)
	_ramp_body.name = "DrawbridgeBody"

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

	_put_mesh(gate_root, "VaultDialL", CraftGeo.bevel_box(Vector3(3.6, 6.6, 0.7), 0.10), copper, Vector3(-1.9, SANCTUM_Y + 3.4, 8.1))
	_put_mesh(gate_root, "VaultDialR", CraftGeo.bevel_box(Vector3(3.6, 6.6, 0.7), 0.10), copper, Vector3(1.9, SANCTUM_Y + 3.4, 8.1))

	var sanctum := Node3D.new()
	sanctum.name = "InnerSanctum"
	sanctum.position = Vector3(0.0, SANCTUM_Y + 2.4, 2.2)
	_bastion_hull.add_child(sanctum)

	_core_anchor = Node3D.new()
	_core_anchor.name = "CoreShaft"
	sanctum.add_child(_core_anchor)

	var core_visual := Node3D.new()
	core_visual.name = "CoreDrumVisual"
	_core_anchor.add_child(core_visual)
	var drum_mesh := _add_mesh(core_visual, "CoreFlywheel", CraftGeo.bevel_cyl(2.4, 2.4, 3.2, 8), _core_mat, Vector3.ZERO)
	drum_mesh.rotation.x = PI * 0.5
	_add_mesh(core_visual, "CoreBand", CraftGeo.bevel_ring(2.55, 0.65, 0.25, 16), brass, Vector3.ZERO).rotation.x = PI * 0.5
	_register_target(_core_part_id, "core", _core_anchor, Vector3(5.2, 5.2, 3.8), Vector2(2.7, 2.6))
	_build_lane(10.5, -9.0, 7.0, 11.0, charcoal, rear_wall)

	var kickout_piston := Node3D.new()
	kickout_piston.name = "KickoutPiston"
	kickout_piston.position = Vector3(0.0, -3.4, -1.6)
	_put_mesh(kickout_piston, "RamHead", CraftGeo.bevel_box(Vector3(3.2, 1.8, 1.4), 0.10), brass, Vector3.ZERO)
	sanctum.add_child(kickout_piston)


func _build_bell(parent: Node3D, node_name: String, at: Vector3, mat: Material) -> void:
	var pivot := Node3D.new()
	pivot.name = node_name
	pivot.position = at
	parent.add_child(pivot)
	_put_mesh(pivot, "BellBody", CraftGeo.bevel_cyl(1.1, 0.55, 1.8, 10), mat, Vector3(0.0, -1.2, 0.0))


# ---- Procedural AnimationPlayer clips ----

func _build_anim_clips(lib: AnimationLibrary) -> void:
	_add_clip(lib, "idle", _clip_idle())
	_add_clip(lib, "damaged", _clip_damaged())
	_add_clip(lib, "core_exposed", _clip_core_exposed())
	_add_clip(lib, "core_exposed_loop", _clip_core_exposed_loop())
	_add_clip(lib, "jackpot_meltdown", _clip_jackpot_meltdown())
	_add_clip(lib, "rearm", _clip_rearm())
	_add_clip(lib, "collapse", _clip_collapse())


func _clip_idle() -> Animation:
	var a := Animation.new()
	a.length = 4.0
	a.loop_mode = Animation.LOOP_LINEAR
	_add_val_track(a, "BastionHull:position", [[0.0, Vector3.ZERO], [4.0, Vector3.ZERO]])
	_add_val_track(a, "BastionHull:rotation:x", [[0.0, 0.0], [4.0, 0.0]])
	_add_val_track(a, "BastionHull/GateAssembly/DrawbridgeHinge:rotation:x", [[0.0, BRIDGE_CLOSED_RAD], [4.0, BRIDGE_CLOSED_RAD]])
	_add_val_track(a, "BastionHull/GateAssembly/PortcullisGate:position:y", [[0.0, SANCTUM_Y + 3.4], [4.0, SANCTUM_Y + 3.4]])
	_add_val_track(a, "BastionHull/GateAssembly/VaultDialL:position:x", [[0.0, -1.9], [4.0, -1.9]])
	_add_val_track(a, "BastionHull/GateAssembly/VaultDialR:position:x", [[0.0, 1.9], [4.0, 1.9]])
	_add_val_track(a, "BastionHull/GateAssembly/VaultDialL:rotation:z", [[0.0, 0.0], [4.0, TAU]])
	_add_val_track(a, "BastionHull/GateAssembly/VaultDialR:rotation:z", [[0.0, 0.0], [4.0, -TAU]])
	_add_val_track(a, "BastionHull/BelfryGantry/CounterweightL:position:y", [[0.0, 15.2], [2.0, 15.65], [4.0, 15.2]])
	_add_val_track(a, "BastionHull/BelfryGantry/CounterweightR:position:y", [[0.0, 15.2], [2.0, 15.65], [4.0, 15.2]])
	_add_val_track(a, "BastionHull/BelfryGantry/BellL:rotation:x", [[0.0, 0.0], [4.0, 0.0]])
	_add_val_track(a, "BastionHull/BelfryGantry/BellR:rotation:x", [[0.0, 0.0], [4.0, 0.0]])
	_add_val_track(a, "BastionHull/InnerSanctum/CoreShaft:position:z", [[0.0, 0.0], [4.0, 0.0]])
	_add_val_track(a, "BastionHull/InnerSanctum/CoreShaft/CoreDrumVisual:scale", [[0.0, Vector3.ONE], [4.0, Vector3.ONE]])
	_add_val_track(a, "BastionHull/InnerSanctum/KickoutPiston:position:z", [[0.0, -1.6], [4.0, -1.6]])
	_add_val_track(a, ".:beacon_glow_driver", [[0.0, 0.4], [2.0, 0.85], [4.0, 0.4]])
	_add_val_track(a, ".:seam_glow_driver", [[0.0, 0.1], [4.0, 0.1]])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 0.15], [4.0, 0.15]])
	return a


func _clip_damaged() -> Animation:
	var a := Animation.new()
	a.length = DAMAGED_CLIP_S
	_add_val_track(a, "BastionHull:position", [
		[0.0, Vector3.ZERO],
		[0.10, Vector3(0.0, -0.14, -0.45)],
		[0.28, Vector3(0.0, 0.06, 0.10)],
		[DAMAGED_CLIP_S, Vector3.ZERO],
	])
	_add_val_track(a, "BastionHull:rotation:x", [
		[0.0, 0.0],
		[0.10, deg_to_rad(-2.6)],
		[0.32, deg_to_rad(0.6)],
		[DAMAGED_CLIP_S, 0.0],
	])
	_add_val_track(a, "BastionHull/GateAssembly/DrawbridgeHinge:rotation:x", [[0.0, BRIDGE_CLOSED_RAD], [DAMAGED_CLIP_S, BRIDGE_CLOSED_RAD]])
	_add_val_track(a, "BastionHull/BelfryGantry/BellL:rotation:x", [[0.0, 0.0], [0.16, deg_to_rad(10.0)], [0.42, deg_to_rad(-6.0)], [DAMAGED_CLIP_S, 0.0]])
	_add_val_track(a, "BastionHull/BelfryGantry/BellR:rotation:x", [[0.0, 0.0], [0.16, deg_to_rad(-10.0)], [0.42, deg_to_rad(6.0)], [DAMAGED_CLIP_S, 0.0]])
	_add_val_track(a, ".:seam_glow_driver", [[0.0, 0.25], [0.12, 1.0], [DAMAGED_CLIP_S, 0.55]])
	_add_val_track(a, ".:beacon_glow_driver", [[0.0, 0.6], [0.15, 1.0], [DAMAGED_CLIP_S, 0.75]])
	return a


func _clip_core_exposed() -> Animation:
	var a := Animation.new()
	a.length = 1.10
	_add_val_track(a, "BastionHull/GateAssembly/DrawbridgeHinge:rotation:x", [
		[0.0, BRIDGE_CLOSED_RAD],
		[0.35, lerpf(BRIDGE_CLOSED_RAD, BRIDGE_OPEN_RAD, 0.14)],
		[0.70, lerpf(BRIDGE_CLOSED_RAD, BRIDGE_OPEN_RAD, 0.58)],
		[BRIDGE_DROP_LAND_S, BRIDGE_OPEN_RAD + deg_to_rad(1.4)],
		[1.10, BRIDGE_OPEN_RAD],
	])
	_add_val_track(a, "BastionHull/BelfryGantry/CounterweightL:position:y", [[0.0, 15.2], [0.55, 21.8], [1.10, 21.8]])
	_add_val_track(a, "BastionHull/BelfryGantry/CounterweightR:position:y", [[0.0, 15.2], [0.55, 21.8], [1.10, 21.8]])
	_add_val_track(a, "BastionHull/GateAssembly/PortcullisGate:position:y", [[0.0, SANCTUM_Y + 3.4], [0.15, SANCTUM_Y + 3.4], [0.70, SANCTUM_Y + 8.8], [1.10, SANCTUM_Y + 8.8]])
	_add_val_track(a, "BastionHull/GateAssembly/VaultDialL:position:x", [[0.0, -1.9], [0.25, -1.9], [0.85, -5.2], [1.10, -5.2]])
	_add_val_track(a, "BastionHull/GateAssembly/VaultDialR:position:x", [[0.0, 1.9], [0.25, 1.9], [0.85, 5.2], [1.10, 5.2]])
	_add_val_track(a, "BastionHull/InnerSanctum/CoreShaft:position:z", [[0.0, 0.0], [0.40, 0.0], [0.95, 2.2], [1.10, 2.2]])
	_add_val_track(a, "BastionHull/InnerSanctum/CoreShaft/CoreDrumVisual:rotation:z", [[0.0, 0.0], [1.10, PI]])
	_add_val_track(a, ".:beacon_glow_driver", [[0.0, 0.6], [1.10, 1.0]])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 0.25], [0.95, 1.0], [1.10, 1.0]])
	return a


func _clip_core_exposed_loop() -> Animation:
	var a := Animation.new()
	a.length = 2.0
	a.loop_mode = Animation.LOOP_LINEAR
	_add_val_track(a, "BastionHull/GateAssembly/DrawbridgeHinge:rotation:x", [[0.0, BRIDGE_OPEN_RAD], [2.0, BRIDGE_OPEN_RAD]])
	_add_val_track(a, "BastionHull/InnerSanctum/CoreShaft:position:z", [[0.0, 2.2], [2.0, 2.2]])
	_add_val_track(a, "BastionHull/InnerSanctum/CoreShaft/CoreDrumVisual:rotation:z", [[0.0, 0.0], [2.0, TAU]])
	_add_val_track(a, "BastionHull/InnerSanctum/CoreShaft/CoreDrumVisual:scale", [
		[0.0, Vector3.ONE],
		[1.0, Vector3.ONE * 1.06],
		[2.0, Vector3.ONE],
	])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 0.75], [1.0, 1.0], [2.0, 0.75]])
	return a


func _clip_jackpot_meltdown() -> Animation:
	var a := Animation.new()
	a.length = MELTDOWN_CLIP_S
	_add_val_track(a, "BastionHull/GateAssembly/DrawbridgeHinge:rotation:x", [[0.0, BRIDGE_OPEN_RAD], [MELTDOWN_CLIP_S, BRIDGE_OPEN_RAD]])
	_add_val_track(a, "BastionHull/InnerSanctum/CoreShaft:position:z", [[0.0, 2.2], [0.45, 2.6], [MELTDOWN_CLIP_S, 2.2]])
	_add_val_track(a, "BastionHull/InnerSanctum/CoreShaft/CoreDrumVisual:rotation:z", [[0.0, 0.0], [MELTDOWN_CLIP_S, 3.0 * TAU]])
	_add_val_track(a, "BastionHull/InnerSanctum/CoreShaft/CoreDrumVisual:scale", [
		[0.0, Vector3.ONE],
		[0.20, Vector3.ONE * 1.38],
		[0.48, Vector3.ONE * 0.84],
		[0.85, Vector3.ONE * 1.12],
		[MELTDOWN_CLIP_S, Vector3.ONE],
	])
	_add_val_track(a, "BastionHull/InnerSanctum/KickoutPiston:position:z", [
		[0.0, -1.6],
		[0.20, -1.6],
		[0.42, 2.6],
		[0.95, 2.6],
		[1.45, -1.6],
		[MELTDOWN_CLIP_S, -1.6],
	])
	_add_val_track(a, "BastionHull/BelfryGantry/BellL:rotation:x", [
		[0.0, 0.0],
		[0.35, deg_to_rad(32.0)],
		[0.90, deg_to_rad(-28.0)],
		[1.50, deg_to_rad(20.0)],
		[2.10, deg_to_rad(-12.0)],
		[MELTDOWN_CLIP_S, 0.0],
	])
	_add_val_track(a, "BastionHull/BelfryGantry/BellR:rotation:x", [
		[0.0, 0.0],
		[0.35, deg_to_rad(-32.0)],
		[0.90, deg_to_rad(28.0)],
		[1.50, deg_to_rad(-20.0)],
		[2.10, deg_to_rad(12.0)],
		[MELTDOWN_CLIP_S, 0.0],
	])
	_add_val_track(a, "BastionHull:position", [
		[0.0, Vector3.ZERO],
		[0.40, Vector3(0.0, 0.18, -0.18)],
		[0.85, Vector3(0.0, -0.14, 0.14)],
		[1.35, Vector3(0.0, 0.14, -0.10)],
		[1.85, Vector3(0.0, -0.08, 0.08)],
		[MELTDOWN_CLIP_S, Vector3.ZERO],
	])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 1.0], [0.5, 0.65], [1.0, 1.0], [1.5, 0.65], [2.0, 1.0], [MELTDOWN_CLIP_S, 0.7]])
	_add_val_track(a, ".:seam_glow_driver", [[0.0, 1.0], [1.4, 0.75], [MELTDOWN_CLIP_S, 0.4]])
	return a


func _clip_rearm() -> Animation:
	var a := Animation.new()
	a.length = REARM_CLIP_S
	_add_val_track(a, "BastionHull/GateAssembly/DrawbridgeHinge:rotation:x", [[0.0, BRIDGE_OPEN_RAD], [REARM_CLIP_S, BRIDGE_CLOSED_RAD]])
	_add_val_track(a, "BastionHull/GateAssembly/PortcullisGate:position:y", [[0.0, SANCTUM_Y + 8.8], [REARM_CLIP_S, SANCTUM_Y + 3.4]])
	_add_val_track(a, "BastionHull/GateAssembly/VaultDialL:position:x", [[0.0, -5.2], [REARM_CLIP_S, -1.9]])
	_add_val_track(a, "BastionHull/GateAssembly/VaultDialR:position:x", [[0.0, 5.2], [REARM_CLIP_S, 1.9]])
	_add_val_track(a, "BastionHull/InnerSanctum/CoreShaft:position:z", [[0.0, 2.2], [REARM_CLIP_S, 0.0]])
	_add_val_track(a, "BastionHull/BelfryGantry/CounterweightL:position:y", [[0.0, 21.8], [REARM_CLIP_S, 15.2]])
	_add_val_track(a, "BastionHull/BelfryGantry/CounterweightR:position:y", [[0.0, 21.8], [REARM_CLIP_S, 15.2]])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 0.7], [REARM_CLIP_S, 0.15]])
	return a


func _clip_collapse() -> Animation:
	var a := Animation.new()
	a.length = COLLAPSE_CLIP_S
	_add_val_track(a, "BastionHull/GateAssembly/DrawbridgeHinge:rotation:x", [[0.0, BRIDGE_OPEN_RAD], [COLLAPSE_CLIP_S, BRIDGE_OPEN_RAD]])
	_add_val_track(a, "BastionHull:position", [[0.0, Vector3.ZERO], [COLLAPSE_CLIP_S, Vector3(0.0, -0.55, 0.0)]])
	_add_val_track(a, "BastionHull:rotation:x", [[0.0, 0.0], [COLLAPSE_CLIP_S, deg_to_rad(-3.5)]])
	_add_val_track(a, "BastionHull/InnerSanctum/CoreShaft:position:z", [[0.0, 2.2], [COLLAPSE_CLIP_S, 0.4]])
	_add_val_track(a, ".:beacon_glow_driver", [[0.0, 0.7], [COLLAPSE_CLIP_S, 0.1]])
	_add_val_track(a, ".:seam_glow_driver", [[0.0, 0.5], [COLLAPSE_CLIP_S, 0.0]])
	_add_val_track(a, ".:core_glow_driver", [[0.0, 0.8], [COLLAPSE_CLIP_S, 0.05]])
	return a
