extends RefCounted

const Pattern := preload("res://src/combat/pattern.gd")
const SpeedTier := preload("res://src/movement/speed_tier.gd")
const WeaponFeelProfile := preload("res://src/core/weapon_feel_profile.gd")
const Weapons := preload("res://src/combat/weapons.gd")

const BUFFER_S := 0.10
const EPS := 0.00001

const WINDOW_IDLE := "idle"
const WINDOW_WAITING := "waiting"
const WINDOW_OPEN := "open"
const WINDOW_SPENT := "spent"
const WINDOW_HIT := "hit"

const INTERRUPT_ATTEMPT := "attempt"
const INTERRUPT_ULTIMATE := "ultimate"
const INTERRUPT_MOUNT := "mount"
const INTERRUPT_SWAP := "swap"

const SHOT_PLAIN := "plain"
const SHOT_PRESS := "press"
const SHOT_HOT := "hot"
const SHOT_FAN := "fan"
const SHOT_SPARK := "spark"
const SHOT_CHARGED := "charged"
const SHOT_OVERCHARGE := "overcharge"
const SHOT_MISFIRE := "misfire"
const SHOT_THROW := "throw"
const SHOT_SNAP := "snap"
const SHOT_SNAP_AIRBURST := "snap_airburst"
const SHOT_BEAT_1 := "beat_1"
const SHOT_BEAT_2 := "beat_2"
const SHOT_BEAT_3 := "beat_3"
const SHOT_STAMP := "stamp"
const SHOT_AUDIT_CLOSE := "audit_close"
const SHOT_PULSE := "pulse"
const SHOT_RAIL := "rail"
const SHOT_BARRAGE := "barrage"
const SHOT_PHASE_SNAP := "phase_snap"
const SHOT_SHORT_CIRCUIT := "short_circuit"

var _shown_in := -1
var _shown_state := {}
var _weapon := ""
var _trigger: String = Pattern.DEFAULT_TRIGGER
var _feel_profile: WeaponFeelProfile = null
var _cooldown := 0.0
var _recover_s := 0.0
var _press_held := false
var _hold_s := 0.0
var _buffered := false
var _buffer_s := 0.0
var _buffer_latched := false
var _chamber := 0
var _mag := 0
var _hot_rounds := 0
var _hot_pierce := false
var _reloading := false
var _reload_t := 0.0
var _reload_s := 0.0
var _floor_s := 0.0
var _beat_floors_s: Array = []
var _beat_window_s := 0.0
var _beat_mults: Array = []
var _beat_speed_mult := 0.0
var _beat_knock_mult := 1.0
var _beat_range_mult := 1.0
var _window_mult := 1.0
var _charge_s := 0.0
var _charge_min := 0.0
var _tap_threshold_s := 0.0
var _recover_cfg_s := 0.0
var _charge := 0.0
var _charging := false
var _charge_armed := false
var _lob_charging := false
var _snap_token := 0
var _snap_hold_lock := false
var _slot_ready := true
var _beat := 0
var _beat_t := 0.0
var _window_state := WINDOW_IDLE
var _window_t := 0.0
var _window_s := Vector2.ZERO
var _lane_painted := false
var _cast_cost := 1.0
var _refund := 0.0
var _stamp_streak := 0
var _stamp_streak_bonus := 0.0
var _stamp_streak_cap := 0.0
var _lock_rail_damage := 0.0
var _lock_barrage_damage := 0.0
var _lock_pulse_reach := 0.0
var _lock_rail_reach := 0.0
var _lock_pulse_width_mult := 1.0
var _lock_rail_width_mult := 1.0
var _lock_barrage_width_mult := 1.0
var _lock_rail_breaks_props := false
var _fan := false
var _spark_count := 1
var _charge_bolt_mult := 0.0
var _charge_pulses := 1
var _charge_pulse_span_s := 0.0
var _charge_pierce := 0
var _charge_no_chain := false
var _pierce_every := 0
var _breaks_props := false
var _beat_breaks_props := false
var _hit_seq := 0
var _pending_pulses: Array = []
var _instant_charge_left := 0.0
var _fire_seq := 0
var _last_shot_kind := ""
# Mechanical active-loop state (inactive when _feel_profile is null or legacy).
var _heat := 0.0
var _overcharge_t := 0.0
var _overcharge_state := "idle"
var _primed_stacks := 0
var _primed_decay_t := 0.0
var _primer_hot := false
var _airburst_ready := false
var _snap_window_override := Vector2.ZERO
var _fault_active := false
var _fault_kind := ""
var _fault_t := 0.0
var _fault_s := 0.0
var _vent_state := WINDOW_IDLE
var _vent_range := Vector2.ZERO
var _rhythm_state := WINDOW_IDLE
var _rhythm_t := 0.0
var _rhythm_s := 0.0
var _rhythm_range := Vector2.ZERO
var _combo_count := 0
var _piston_latched := false
var _return_pressurized := false
var _breech_primed := false
var _last_shot_gap := 0.0
var _mech_event_seq := 0
var _mech_event_kind := ""
var _mech_intensity := 0.0


func set_feel_profile(profile: WeaponFeelProfile) -> void:
	if _feel_profile == profile:
		return
	var prev_mech := _active_mech()
	_feel_profile = profile
	if _active_mech() != prev_mech:
		_reset_mech_state()


func _active_mech() -> String:
	if _feel_profile == null or not bool(_feel_profile.active_mechanics_enabled):
		return WeaponFeelProfile.MECHANIC_LEGACY
	return String(_feel_profile.mechanic_kind)


func _reset_mech_state() -> void:
	_heat = 0.0
	_overcharge_t = 0.0
	_overcharge_state = "idle"
	_primed_stacks = 0
	_primed_decay_t = 0.0
	_primer_hot = false
	_airburst_ready = false
	_snap_window_override = Vector2.ZERO
	_fault_active = false
	_fault_kind = ""
	_fault_t = 0.0
	_fault_s = 0.0
	_vent_state = WINDOW_IDLE
	_vent_range = Vector2.ZERO
	_rhythm_state = WINDOW_IDLE
	_rhythm_t = 0.0
	_rhythm_s = 0.0
	_rhythm_range = Vector2.ZERO
	_combo_count = 0
	_piston_latched = false
	_return_pressurized = false
	_breech_primed = false
	_last_shot_gap = 0.0
	_mech_event_kind = ""
	_mech_intensity = 0.0


func _note_mech(kind: String, intensity := 1.0) -> void:
	_mech_event_seq += 1
	_mech_event_kind = kind
	_mech_intensity = clampf(intensity, 0.0, 1.0)


func _start_fault(kind: String, duration_s: float, vent_win: Vector2) -> void:
	if duration_s <= 0.0:
		return
	_fault_active = true
	_fault_kind = kind
	_fault_t = 0.0
	_fault_s = duration_s
	_vent_range = vent_win
	_vent_state = WINDOW_WAITING if vent_win.y > vent_win.x else WINDOW_IDLE
	_buffered = false
	_buffer_s = 0.0


func _step_fault(delta: float, pressed: bool, rate_mult := 1.0) -> String:
	if not _fault_active:
		return ""
	_fault_t += delta * maxf(rate_mult, 0.1)
	if _vent_state != WINDOW_SPENT and _vent_state != WINDOW_HIT:
		if _vent_range.y <= _vent_range.x:
			_vent_state = WINDOW_IDLE
		elif _fault_t + EPS < _vent_range.x:
			_vent_state = WINDOW_WAITING
		elif _fault_t <= _vent_range.y + EPS:
			if _vent_state != WINDOW_OPEN:
				_vent_state = WINDOW_OPEN
				_note_mech("vent_open", 0.75)
		else:
			_vent_state = WINDOW_SPENT
	if pressed:
		if _vent_state == WINDOW_OPEN:
			_fault_active = false
			_fault_t = 0.0
			_fault_s = 0.0
			_vent_state = WINDOW_HIT
			_buffered = false
			_buffer_s = 0.0
			return "vent_hit"
		if _vent_state == WINDOW_WAITING:
			_vent_state = WINDOW_SPENT
			_note_mech("vent_miss", 0.5)
			return "vent_miss"
	if _fault_t + EPS >= _fault_s:
		_fault_active = false
		_fault_t = 0.0
		_fault_s = 0.0
		_vent_state = WINDOW_IDLE
		return "fault_done"
	return "faulting"


func step(delta: float, intent, weapon: String, pattern: Resource, rate_hz: float, context: Dictionary = {}) -> Array:
	var trigger: String = String(pattern.trigger) if pattern != null else Pattern.DEFAULT_TRIGGER
	if _weapon != weapon or _trigger != trigger:
		_switch_weapon(weapon, pattern, trigger)
	elif pattern != null:
		_sync_pattern(pattern, false)
	var was_held := _press_held
	var held: bool = bool(intent.fire_held) if intent != null else false
	var pressed: bool = bool(intent.fire_pressed) if intent != null else false
	if context.get("silent", false):
		held = false
		pressed = false
	var released: bool = (bool(intent.fire_released) if intent != null else false) or (was_held and not held)
	_press_held = held
	_buffer_latched = false
	var shots: Array
	if _trigger == Pattern.TRIGGER_PRESS:
		shots = _step_press(delta, weapon, pattern, pressed, held, context)
	elif _trigger == Pattern.TRIGGER_TAP_CHARGE:
		shots = _step_tap_charge(delta, weapon, pattern, pressed, held, released, context)
	elif _trigger == Pattern.TRIGGER_LOB_SNAP:
		shots = _step_lob_snap(delta, weapon, pattern, pressed, held, released, context)
	elif _trigger == Pattern.TRIGGER_BEATS:
		shots = _step_beats(delta, weapon, pattern, pressed, held, context)
	elif _trigger == Pattern.TRIGGER_STAMP:
		shots = _step_stamp(delta, weapon, pattern, pressed, held, context)
	elif _trigger == Pattern.TRIGGER_LOCK:
		shots = _step_lock(delta, weapon, pattern, pressed, held, released, context)
	else:
		shots = _step_hold_auto(delta, weapon, pattern, rate_hz, pressed, held, context)
	if _buffered and not _buffer_latched:
		_buffer_s -= delta
		if _buffer_s <= EPS:
			_buffered = false
			_buffer_s = 0.0
	if not shots.is_empty():
		_fire_seq += 1
		_last_shot_kind = String(shots[0].get("kind", SHOT_PLAIN))
	return shots


func sync_pattern(weapon: String, pattern: Resource) -> void:
	if pattern == null or (_weapon != "" and _weapon != weapon):
		return
	var trigger: String = String(pattern.trigger)
	if _weapon != weapon or _trigger != trigger:
		_switch_weapon(weapon, pattern, trigger)
		return
	_sync_pattern(pattern, false)


func top_up_cylinder() -> bool:
	if _trigger != Pattern.TRIGGER_PRESS or _mag <= 0:
		return false
	if _reloading:
		_reloading = false
		_reload_t = 0.0
		_window_t = 0.0
		_window_state = WINDOW_IDLE
		_chamber = _mag
		_hot_rounds = 0
		_hot_pierce = false
		_cooldown = 0.0
		return true
	if _chamber < _mag:
		_chamber = _mag
		return true
	return false


func hot_reload_cylinder(weapon: String, pattern: Resource) -> int:
	if pattern != null and (_weapon != weapon or _mag <= 0):
		step(0.0, null, weapon, pattern, 0.0)
	top_up_cylinder()
	if _mag > 0:
		_chamber = _mag
		_hot_rounds = _mag
		_hot_pierce = true
	return _hot_rounds


func commit_recovery(seconds: float) -> void:
	_cooldown = maxf(_cooldown, 0.0) + maxf(seconds, 0.0)


func commit_stamp(paid: bool, rate_mult := 1.0) -> void:
	if paid:
		_stamp_streak += 1
		if _active_mech() == WeaponFeelProfile.MECHANIC_ESCAPEMENT_SNAP and _feel_profile != null:
			var cap_count: int = int(_feel_profile.finisher_combo_count)
			if cap_count > 0 and _stamp_streak >= cap_count:
				_stamp_streak = 0
	else:
		_stamp_streak = 0
	var eff_floor: float = _floor_s
	if _active_mech() == WeaponFeelProfile.MECHANIC_ESCAPEMENT_SNAP and _feel_profile != null:
		var compress: float = minf(float(_stamp_streak) * 0.015, float(_feel_profile.tempo_compress_max))
		eff_floor = maxf(0.18, _floor_s - compress)
	_cooldown = eff_floor / maxf(rate_mult, 0.1)
	_window_t = 0.0
	_window_state = WINDOW_WAITING if _window_s.y > _window_s.x else WINDOW_IDLE
	_buffered = false
	_buffer_s = 0.0


func commit_lob_throw(rate_mult := 1.0, primer_hot := false, airborne_throw := false) -> int:
	var floor_s: float = _floor_s / maxf(rate_mult, 0.1)
	_cooldown = floor_s
	_snap_token += 1
	_window_t = 0.0
	var hot_used: bool = primer_hot or _primer_hot
	_primer_hot = hot_used
	_airburst_ready = airborne_throw
	if _active_mech() == WeaponFeelProfile.MECHANIC_PRIMER_SKIM and hot_used and _window_s.y > _window_s.x:
		_snap_window_override = Vector2(maxf(0.16, _window_s.x - 0.04), _window_s.y + 0.04)
		_note_mech("primer_hot", 0.9)
	else:
		_snap_window_override = Vector2.ZERO
	_window_state = WINDOW_WAITING if _window_s.y > _window_s.x else WINDOW_IDLE
	_lob_charging = false
	_hold_s = 0.0
	_buffered = false
	_buffer_s = 0.0
	return _snap_token


func consume_snap_window(token: int) -> bool:
	if _trigger != Pattern.TRIGGER_LOB_SNAP or token <= 0 or token != _snap_token:
		return false
	if _window_state != WINDOW_OPEN:
		return false
	_window_state = WINDOW_HIT
	_primer_hot = false
	_airburst_ready = false
	_snap_window_override = Vector2.ZERO
	return true


func notify_lob_charge_gone(token: int) -> void:
	if _trigger != Pattern.TRIGGER_LOB_SNAP or token <= 0 or token != _snap_token:
		return
	if _window_state == WINDOW_WAITING or _window_state == WINDOW_OPEN or _window_state == WINDOW_SPENT:
		_window_state = WINDOW_IDLE
		_window_t = 0.0
		_primer_hot = false
		_airburst_ready = false
		_snap_window_override = Vector2.ZERO


func consume_buffer() -> void:
	_buffered = false
	_buffer_s = 0.0


func set_lob_charging(active: bool) -> void:
	if _lob_charging and not active:
		_hold_s = 0.0
		_primer_hot = false
	_lob_charging = active


func arm_instant_max_charge(duration_s := Weapons.VAULT_INSTANT_CHARGE_S) -> void:
	_instant_charge_left = maxf(_instant_charge_left, maxf(duration_s, 0.0))
	if _trigger == Pattern.TRIGGER_TAP_CHARGE and _charge_armed:
		_charging = true
		_charge = 1.0


func reset(pattern: Resource = null) -> void:
	_cooldown = 0.0
	_recover_s = 0.0
	_press_held = false
	_hold_s = 0.0
	_buffered = false
	_buffer_s = 0.0
	_buffer_latched = false
	_hot_rounds = 0
	_hot_pierce = false
	_reloading = false
	_reload_t = 0.0
	_charge = 0.0
	_charging = false
	_charge_armed = false
	_instant_charge_left = 0.0
	_lob_charging = false
	_snap_token = 0
	_snap_hold_lock = false
	_slot_ready = true
	_beat = 0
	_beat_t = 0.0
	_window_state = WINDOW_IDLE
	_window_t = 0.0
	_lane_painted = false
	_stamp_streak = 0
	_hit_seq = 0
	_pending_pulses.clear()
	_fire_seq = 0
	_last_shot_kind = ""
	_reset_mech_state()
	if pattern != null:
		_sync_pattern(pattern, true)
	else:
		_chamber = _mag


func interrupt(reason: String) -> void:
	match reason:
		INTERRUPT_ATTEMPT, INTERRUPT_SWAP:
			reset()
		INTERRUPT_ULTIMATE:
			_charge = 0.0
			_charging = false
			_charge_armed = false
			_instant_charge_left = 0.0
			_pending_pulses.clear()
			_lob_charging = false
			_snap_hold_lock = false
			_beat = 0
			_beat_t = 0.0
			_hold_s = 0.0
			_lane_painted = false
			_stamp_streak = 0
			_buffered = false
			_buffer_s = 0.0
			_overcharge_t = 0.0
			_overcharge_state = "idle"
			_piston_latched = false
			_rhythm_state = WINDOW_IDLE
			_rhythm_t = 0.0
			_rhythm_s = 0.0
			if _window_state == WINDOW_WAITING or _window_state == WINDOW_OPEN:
				_window_state = WINDOW_SPENT
		INTERRUPT_MOUNT:
			_charge = 0.0
			_charging = false
			_charge_armed = false
			_pending_pulses.clear()
			_hold_s = 0.0
			_buffered = false
			_buffer_s = 0.0
			_overcharge_t = 0.0
			_overcharge_state = "idle"


func is_reloading() -> bool:
	return _reloading


func charge_fraction() -> float:
	return clampf(_charge, 0.0, 1.0)


func _heat_zone() -> String:
	if _fault_active:
		return "fault"
	if _feel_profile != null:
		var seam: Vector2 = _feel_profile.heat_seam_range
		if seam.y > seam.x and _heat + EPS >= seam.x and _heat <= seam.y + EPS:
			return "seam"
		if seam.y > seam.x and _heat > seam.y + EPS:
			return "hot"
	if _heat >= 0.75:
		return "hot"
	return "cool"


func _phase_gap() -> float:
	if _rhythm_s <= 0.0 or _rhythm_state == WINDOW_IDLE:
		return 1.0
	if _rhythm_state == WINDOW_OPEN or _rhythm_state == WINDOW_HIT:
		return 0.0
	if _rhythm_range.x > 0.0 and _rhythm_t < _rhythm_range.x:
		return clampf(1.0 - _rhythm_t / _rhythm_range.x, 0.0, 1.0)
	return clampf((_rhythm_t - _rhythm_range.y) / maxf(_rhythm_s - _rhythm_range.y, 0.05), 0.2, 1.0)


# For those who draw it: all of them see the same state in a picture, and it is put together once. Only for reading, and
# only from _process: it changes in the steps before.
func shown_state() -> Dictionary:
	var picture := Engine.get_process_frames()
	if picture != _shown_in:
		_shown_in = picture
		_shown_state = state_snapshot()
	return _shown_state


func state_snapshot() -> Dictionary:
	var reload_frac := clampf(_reload_t / _reload_s, 0.0, 1.0) if _reloading and _reload_s > 0.0 else 0.0
	var slot_ok := _slot_ready if (_trigger == Pattern.TRIGGER_LOB_SNAP or _trigger == Pattern.TRIGGER_STAMP) else true
	var ready := _cooldown <= 0.0 and not _reloading and _recover_s <= 0.0 and not _lane_painted and not _fault_active and slot_ok
	var safe_cost: float = maxf(_cast_cost, Pattern.MIN_CAST_COST)
	var mech := _active_mech()
	var mech_on := mech != WeaponFeelProfile.MECHANIC_LEGACY
	var seam: Vector2 = _feel_profile.heat_seam_range if _feel_profile != null else Vector2.ZERO
	var combo_max: int = int(_feel_profile.finisher_combo_count) if _feel_profile != null else 0
	var overcharge_frac := 0.0
	if mech == WeaponFeelProfile.MECHANIC_COIL_PEAK and _feel_profile != null and _charge >= 1.0 - EPS:
		var total_span := maxf(float(_feel_profile.sweet_window_s.y) + float(_feel_profile.overcook_span_s), 0.01)
		overcharge_frac = clampf(_overcharge_t / total_span, 0.0, 1.0)
	var eff_window := _snap_window_override if (_trigger == Pattern.TRIGGER_LOB_SNAP and _snap_window_override.y > _snap_window_override.x) else _window_s
	return {
		"weapon": _weapon,
		"trigger": _trigger,
		"ready": ready,
		"cooldown": maxf(_cooldown, 0.0),
		"recover": maxf(_recover_s, 0.0),
		"held": _press_held,
		"hold": _hold_s,
		"buffered": _buffered,
		"chamber": _chamber,
		"mag": _mag,
		"hot": _hot_rounds,
		"hot_pierce": _hot_pierce,
		"reloading": _reloading,
		"reload": reload_frac,
		"reload_t": _reload_t,
		"reload_s": _reload_s,
		"charge": _charge,
		"charging": _charging,
		"charge_armed": _charge_armed,
		"instant_charge": _instant_charge_left > 0.0,
		"instant_charge_left": _instant_charge_left,
		"lob_charging": _lob_charging,
		"snap_locked": _snap_hold_lock,
		"snap_token": _snap_token,
		"beat": _beat,
		"window": _window_state,
		"window_open": _window_state == WINDOW_OPEN,
		"window_spent": _window_state == WINDOW_SPENT,
		"window_t": _window_t,
		"window_range": eff_window,
		"painted": _lane_painted,
		"lock_stage": _lock_stage_for(_hold_s) if _lane_painted else "idle",
		"lock_bracket": _lock_bracket_gap() if _lane_painted else 1.0,
		"stamp_streak": _stamp_streak,
		"cast_cost": safe_cost,
		"refund": clampf(_refund, 0.0, safe_cost),
		"pending_pulses": _pending_pulses.size(),
		"hit_seq": _hit_seq,
		"fire_seq": _fire_seq,
		"last_shot_kind": _last_shot_kind,
		"mechanical_mode": mech_on,
		"mechanic_kind": mech,
		"heat": _heat,
		"heat_zone": _heat_zone(),
		"heat_seam_range": seam,
		"overcharge": overcharge_frac,
		"overcharge_state": _overcharge_state,
		"primed_stacks": _primed_stacks,
		"primed_max": combo_max if mech == WeaponFeelProfile.MECHANIC_COIL_PEAK else 0,
		"primer_hot": _primer_hot,
		"airburst_ready": _airburst_ready,
		"fault_active": _fault_active,
		"fault_kind": _fault_kind,
		"fault_frac": clampf(_fault_t / _fault_s, 0.0, 1.0) if _fault_active and _fault_s > 0.0 else 0.0,
		"vent_state": _vent_state,
		"vent_t": _fault_t,
		"vent_s": _fault_s,
		"vent_range": _vent_range,
		"rhythm_state": _rhythm_state,
		"rhythm_frac": clampf(_rhythm_t / _rhythm_s, 0.0, 1.0) if _rhythm_s > 0.0 else 0.0,
		"rhythm_t": _rhythm_t,
		"rhythm_s": _rhythm_s,
		"rhythm_range": _rhythm_range,
		"phase_gap": _phase_gap(),
		"combo_count": _combo_count,
		"combo_max": combo_max,
		"piston_latched": _piston_latched,
		"return_pressurized": _return_pressurized,
		"breech_primed": _breech_primed,
		"mech_event_seq": _mech_event_seq,
		"mech_event_kind": _mech_event_kind,
		"mech_intensity": _mech_intensity,
	}


func cooldown_s() -> float:
	return _cooldown


func set_cooldown_s(seconds: float) -> void:
	_cooldown = seconds


static func charge_rate_for_tier(tier: int) -> float:
	if tier >= SpeedTier.BLAZING:
		return Weapons.CHARGE_BLAZING_RATE
	if tier >= SpeedTier.FAST:
		return Weapons.CHARGE_FAST_RATE
	return 1.0


static func base_dps(pattern: Resource) -> float:
	if pattern == null:
		return 0.0
	var dmg: float = float(pattern.damage)
	match String(pattern.trigger):
		Pattern.TRIGGER_PRESS:
			var mag: int = int(pattern.mag)
			var floor_s: float = float(pattern.floor_s)
			var reload_s: float = float(pattern.reload_s)
			if mag > 0 and floor_s > 0.0:
				var cycle: float = float(maxi(mag - 1, 0)) * floor_s + maxf(reload_s, 0.0)
				return (float(mag) * dmg / cycle) if cycle > 0.0 else 0.0
			return (dmg / floor_s) if floor_s > 0.0 else dmg * float(pattern.rate)
		Pattern.TRIGGER_TAP_CHARGE:
			var floor_s: float = float(pattern.floor_s)
			var sparks: float = float(maxi(int(pattern.spark_count), 1))
			return (dmg * sparks / floor_s) if floor_s > 0.0 else dmg * sparks * float(pattern.rate)
		Pattern.TRIGGER_LOB_SNAP:
			var floor_s: float = float(pattern.floor_s)
			var charges: float = float(maxi(int(pattern.count), 1))
			return (dmg * charges / floor_s) if floor_s > 0.0 else dmg * charges * float(pattern.rate)
		Pattern.TRIGGER_BEATS:
			var floors: Array = pattern.beat_floors_s
			var mults: Array = pattern.beat_mults
			var f1: float = float(floors[0]) if floors.size() >= 1 else float(pattern.floor_s)
			var f2: float = float(floors[1]) if floors.size() >= 2 else f1
			var m1: float = float(mults[0]) if mults.size() >= 1 else 1.0
			var m2: float = float(mults[1]) if mults.size() >= 2 else m1
			var cycle: float = f1 + f2
			return (dmg * (m1 + m2) / cycle) if cycle > 0.0 else dmg * float(pattern.rate)
		Pattern.TRIGGER_STAMP:
			var cost: float = maxf(float(pattern.cast_cost), Pattern.MIN_CAST_COST)
			return (dmg / (Weapons.PRESSURE_ROLL_S * cost)) if Weapons.PRESSURE_ROLL_S > 0.0 else 0.0
		Pattern.TRIGGER_LOCK:
			var recover_s: float = float(pattern.recover_s)
			return (dmg / recover_s) if recover_s > 0.0 else dmg * float(pattern.rate)
		_:
			return dmg * float(pattern.rate)


func _step_hold_auto(delta: float, weapon: String, pattern: Resource, rate_hz: float, pressed: bool, held: bool, context: Dictionary) -> Array:
	var shots: Array = []
	var mech := _active_mech()
	if mech != WeaponFeelProfile.MECHANIC_PHASE_SNAP or _feel_profile == null:
		if pressed:
			_hold_s = 0.0
		elif held:
			_hold_s += delta
		else:
			_hold_s = 0.0
		_cooldown -= delta
		if _recover_s > 0.0:
			_recover_s = maxf(0.0, _recover_s - delta)
		if rate_hz > 0.0:
			if held and _cooldown <= 0.0 and pattern != null:
				shots.append({"kind": SHOT_PLAIN, "weapon": weapon, "damage_mult": 1.0, "pierce": false, "spread_deg": 0.0})
				_cooldown += 1.0 / rate_hz
		elif pressed and _cooldown <= 0.0 and pattern != null:
			shots.append({"kind": SHOT_PRESS, "weapon": weapon, "damage_mult": 1.0, "pierce": false, "spread_deg": 0.0})
		if not held:
			_cooldown = maxf(_cooldown, 0.0)
		return shots

	# Patch — Phase-Snap (hold-auto baseline with phase drift, tap-release/tap bridge snap, 3rd-snap Short Circuit, Lead Whip vent).
	if pressed:
		_hold_s = 0.0
	elif held:
		_hold_s += delta
	else:
		_hold_s = 0.0
	_cooldown = maxf(0.0, _cooldown - delta)
	if _cooldown <= EPS:
		_cooldown = 0.0
	if _recover_s > 0.0:
		_recover_s = maxf(0.0, _recover_s - delta)
		if _recover_s <= EPS:
			_recover_s = 0.0
	if pattern == null:
		return shots

	var rate_mult: float = maxf(float(context.get("rate_mult", 1.0)), 0.1)
	var mobile: bool = bool(context.get("airborne", false)) or bool(context.get("carving", false))
	if _fault_active:
		var fres := _step_fault(delta, pressed, rate_mult)
		if fres == "vent_hit":
			_heat = float(_feel_profile.vent_heat_reset)
			_combo_count = 1
			_cooldown = 0.0
			_rhythm_state = WINDOW_IDLE
			_note_mech("vent_hit", 1.0)
		elif fres == "fault_done":
			_heat = 0.0
			_combo_count = 0
			_rhythm_state = WINDOW_IDLE
		return shots

	var base_win: Vector2 = _feel_profile.sweet_window_s
	var bonus_half: float = float(_feel_profile.mobility_window_bonus_s) * 0.5 if mobile else 0.0
	var eff_win := Vector2(maxf(0.08, base_win.x - bonus_half), base_win.y + bonus_half)
	var sweep_s: float = maxf(float(_feel_profile.cycle_window_s.y), eff_win.y + 0.04)

	if _rhythm_state == WINDOW_WAITING or _rhythm_state == WINDOW_OPEN or _rhythm_state == WINDOW_SPENT or _rhythm_state == WINDOW_HIT:
		_rhythm_t += delta
		_rhythm_s = sweep_s
		_rhythm_range = eff_win
		if _rhythm_state == WINDOW_WAITING or _rhythm_state == WINDOW_OPEN:
			if _rhythm_t + EPS < eff_win.x:
				_rhythm_state = WINDOW_WAITING
			elif _rhythm_t <= eff_win.y + EPS:
				if _rhythm_state != WINDOW_OPEN:
					_rhythm_state = WINDOW_OPEN
					_note_mech("phase_open", 0.75)
			else:
				_rhythm_state = WINDOW_SPENT
				_combo_count = 0
		if _rhythm_t >= sweep_s - EPS:
			_rhythm_state = WINDOW_IDLE
			_rhythm_t = 0.0
			if not held:
				_combo_count = 0

	if not held:
		_heat = maxf(0.0, _heat - float(_feel_profile.heat_cool_per_s) * delta)

	if pressed:
		if _rhythm_state == WINDOW_OPEN:
			_combo_count += 1
			_heat = 0.0
			_buffered = false
			_buffer_s = 0.0
			var fin_cap: int = maxi(int(_feel_profile.finisher_combo_count), 2)
			var is_short := _combo_count >= fin_cap
			var shot_kind := SHOT_SHORT_CIRCUIT if is_short else SHOT_PHASE_SNAP
			var dmg_mult: float = float(_feel_profile.finisher_damage_mult) if is_short else float(_feel_profile.sweet_damage_mult)
			var chain_b: int = (int(_feel_profile.sweet_chain_bonus) + 1) if is_short else int(_feel_profile.sweet_chain_bonus)
			var chain_r: float = (float(_feel_profile.sweet_chain_range_bonus) + 1.5) if is_short else float(_feel_profile.sweet_chain_range_bonus)
			var knock_m: float = 1.35 if is_short else float(_feel_profile.sweet_knock_mult)
			var combo_now := _combo_count
			if is_short:
				_combo_count = 0
				_note_mech("short_circuit", 1.0)
			else:
				_note_mech("phase_snap", 0.9)
			_rhythm_t = 0.0
			_rhythm_s = sweep_s
			_rhythm_range = eff_win
			_rhythm_state = WINDOW_WAITING
			_cooldown = (1.0 / rate_hz) * 0.85 if rate_hz > 0.0 else 0.20
			shots.append({
				"kind": shot_kind, "weapon": weapon, "damage_mult": dmg_mult,
				"pierce": is_short, "pierce_pass": 1 if is_short else 0,
				"chain_bonus": chain_b, "chain_range_bonus": chain_r,
				"knock_mult": knock_m, "spread_deg": 0.0,
				"breaks_props": is_short, "phase_snap": true,
				"short_circuit": is_short, "overclock_skilled": true, "combo": combo_now,
			})
			return shots
		if _rhythm_state == WINDOW_WAITING and _cooldown > 0.0:
			_rhythm_state = WINDOW_SPENT
			_combo_count = 0
			_note_mech("vent_miss", 0.4)

	if rate_hz > 0.0 and (held or pressed) and _cooldown <= 0.0:
		shots.append({
			"kind": SHOT_PLAIN, "weapon": weapon, "damage_mult": 1.0,
			"pierce": false, "spread_deg": 0.0, "drift": _heat,
		})
		_cooldown = 1.0 / rate_hz
		var drift_add: float = float(_feel_profile.heat_per_alt_shot) if mobile else float(_feel_profile.heat_per_shot)
		_heat = minf(1.0, _heat + drift_add)
		if _rhythm_state == WINDOW_IDLE or _rhythm_state == WINDOW_HIT or _rhythm_state == WINDOW_SPENT:
			_rhythm_t = 0.0
			_rhythm_s = sweep_s
			_rhythm_range = eff_win
			_rhythm_state = WINDOW_WAITING
		if _heat >= 1.0 - EPS:
			_heat = 1.0
			_combo_count = 0
			_rhythm_state = WINDOW_IDLE
			_rhythm_t = 0.0
			_start_fault("lead_whip", float(_feel_profile.fault_duration_s), _feel_profile.vent_window_s)
			_note_mech("lead_whip", 1.0)
	return shots


func _step_press(delta: float, weapon: String, pattern: Resource, pressed: bool, held: bool, context: Dictionary) -> Array:
	var shots: Array = []
	if pressed:
		_hold_s = 0.0
	elif held:
		_hold_s += delta
	else:
		_hold_s = 0.0
	_cooldown = maxf(0.0, _cooldown - delta)
	if _cooldown <= EPS:
		_cooldown = 0.0
	if _recover_s > 0.0:
		_recover_s = maxf(0.0, _recover_s - delta)
		if _recover_s <= EPS:
			_recover_s = 0.0
	if pattern == null:
		return shots
	var rate_mult: float = maxf(float(context.get("rate_mult", 1.0)), 0.1)
	var reload_rate_mult: float = maxf(float(context.get("reload_rate_mult", 1.0)), 0.1)
	var floor_s: float = _floor_s / rate_mult
	var sprinting: bool = bool(context.get("sprinting", false))
	var iron_heat := _active_mech() == WeaponFeelProfile.MECHANIC_IRON_HEAT and _feel_profile != null

	if iron_heat:
		_last_shot_gap += delta
		var cool_rate: float = float(_feel_profile.heat_reload_cool_per_s) if _reloading else (
			float(_feel_profile.heat_cool_per_s) * (1.35 if _last_shot_gap >= 0.22 else 0.45))
		if not _fault_active:
			_heat = maxf(0.0, _heat - cool_rate * delta)
		if _fault_active:
			var fres := _step_fault(delta, pressed, reload_rate_mult)
			if fres == "vent_hit":
				_heat = float(_feel_profile.vent_heat_reset)
				_reloading = false
				_reload_t = 0.0
				_chamber = _mag
				_hot_rounds = mini(2, _mag)
				_hot_pierce = _hot_rounds > 0
				_cooldown = 0.0
				_window_state = WINDOW_IDLE
				_note_mech("vent_hit", 1.0)
			elif fres == "fault_done":
				_heat = 0.25
				_reloading = false
				_reload_t = 0.0
				_chamber = _mag
				_hot_rounds = 0
				_hot_pierce = false
				_cooldown = 0.0
				_window_state = WINDOW_IDLE
			return shots

	if _reloading:
		_reload_t += delta * reload_rate_mult
		_window_t = _reload_t
		_update_reload_window()
		if pressed:
			if _window_state == WINDOW_OPEN:
				_reloading = false
				_reload_t = 0.0
				_window_t = 0.0
				_window_state = WINDOW_HIT
				_chamber = _mag
				_hot_rounds = _mag
				_hot_pierce = _mag > 0
				_buffered = false
				_buffer_s = 0.0
				if iron_heat:
					_heat = maxf(0.0, _heat - 0.45)
					_note_mech("vent_hit", 0.85)
				shots.append(_fire_press_round(weapon, floor_s, false, rate_mult))
				return shots
			if _window_state == WINDOW_WAITING:
				_window_state = WINDOW_SPENT
				if iron_heat and float(_feel_profile.fumble_penalty_s) > 0.0:
					_reload_t = maxf(0.0, _reload_t - float(_feel_profile.fumble_penalty_s))
					_note_mech("vent_miss", 0.5)
			elif _reload_s - _reload_t <= BUFFER_S * reload_rate_mult + EPS:
				_latch_buffer()
		if _reload_t + EPS >= _reload_s:
			_reloading = false
			_reload_t = 0.0
			_window_t = 0.0
			_window_state = WINDOW_IDLE
			_chamber = _mag
			_hot_rounds = 0
			_hot_pierce = false
			_cooldown = 0.0
			if _buffered and _chamber > 0:
				_buffered = false
				_buffer_s = 0.0
				shots.append(_fire_press_round(weapon, floor_s, false, rate_mult))
		return shots

	if pressed:
		if _cooldown <= 0.0 and _loaded():
			_window_state = WINDOW_IDLE
			_buffered = false
			_buffer_s = 0.0
			shots.append(_fire_press_round(weapon, floor_s, false, rate_mult))
			return shots
		if _cooldown > 0.0 and _cooldown <= BUFFER_S + EPS and _loaded():
			_latch_buffer()
			return shots
	elif _buffered and _cooldown <= 0.0 and _loaded():
		_window_state = WINDOW_IDLE
		_buffered = false
		_buffer_s = 0.0
		shots.append(_fire_press_round(weapon, floor_s, false, rate_mult))
		return shots

	if (_fan or sprinting) and held and not pressed and _cooldown <= 0.0 and _loaded():
		_window_state = WINDOW_IDLE
		shots.append(_fire_press_round(weapon, floor_s, true, rate_mult))
	return shots


func _loaded() -> bool:
	return _mag <= 0 or _chamber > 0


func _latch_buffer() -> void:
	_buffered = true
	_buffer_s = BUFFER_S
	_buffer_latched = true


func _fire_press_round(weapon: String, floor_s: float, fan: bool, rate_mult: float) -> Dictionary:
	var is_hot := _hot_rounds > 0
	var sixth_hot := is_hot and _hot_rounds == 1
	var pierce := sixth_hot and _hot_pierce
	if _mag > 0:
		_chamber = maxi(0, _chamber - 1)
	if is_hot:
		_hot_rounds -= 1
		if _hot_rounds <= 0:
			_hot_pierce = false
	var mult := _window_mult if is_hot else 1.0
	var spread := 0.0
	var next_floor := floor_s
	var kind := SHOT_HOT if is_hot else SHOT_PLAIN
	if fan:
		spread = Weapons.RIVET_FAN_SPREAD_DEG
		kind = SHOT_FAN
		if not _fan:
			mult *= Weapons.RIVET_FAN_DAMAGE
			next_floor = Weapons.RIVET_FAN_FLOOR_S / rate_mult
	var in_seam := false
	if _active_mech() == WeaponFeelProfile.MECHANIC_IRON_HEAT and _feel_profile != null:
		var seam: Vector2 = _feel_profile.heat_seam_range
		if seam.y > seam.x and _heat + EPS >= seam.x and _heat <= seam.y + EPS:
			in_seam = true
			mult *= float(_feel_profile.heat_seam_damage_mult)
			_note_mech("heat_seam", 0.8)
		var heat_add: float = float(_feel_profile.heat_per_finisher_shot) if fan else (
			float(_feel_profile.heat_per_alt_shot) if is_hot else float(_feel_profile.heat_per_shot))
		_heat = minf(1.0, _heat + heat_add)
		_last_shot_gap = 0.0
		if _heat >= 1.0 - EPS:
			_heat = 1.0
			_reloading = false
			_reload_t = 0.0
			_cooldown = 0.0
			_start_fault("breech_lock", float(_feel_profile.fault_duration_s), _feel_profile.vent_window_s)
			_note_mech("breech_lock", 1.0)
			return {"kind": kind, "weapon": weapon, "damage_mult": mult, "pierce": pierce, "spread_deg": spread,
				"hot": is_hot, "sixth_hot": sixth_hot, "fan": fan, "breaks_props": _breaks_props, "heat_seam": in_seam}
	if _mag > 0 and _chamber <= 0:
		_reloading = true
		_reload_t = 0.0
		_window_t = 0.0
		_window_state = WINDOW_WAITING if _window_s.y > _window_s.x else WINDOW_IDLE
		_cooldown = 0.0
	else:
		_cooldown = next_floor
	return {"kind": kind, "weapon": weapon, "damage_mult": mult, "pierce": pierce, "spread_deg": spread,
		"hot": is_hot, "sixth_hot": sixth_hot, "fan": fan, "breaks_props": _breaks_props, "heat_seam": in_seam}


func _update_reload_window() -> void:
	if _window_state == WINDOW_SPENT or _window_state == WINDOW_HIT:
		return
	if _window_s.y <= _window_s.x:
		_window_state = WINDOW_IDLE
		return
	if _reload_t < _window_s.x:
		_window_state = WINDOW_WAITING
	elif _reload_t <= _window_s.y:
		_window_state = WINDOW_OPEN
	else:
		_window_state = WINDOW_SPENT


func _step_tap_charge(delta: float, weapon: String, pattern: Resource, pressed: bool, held: bool, released: bool, context: Dictionary) -> Array:
	var shots: Array = []
	if not _pending_pulses.is_empty():
		var remaining: Array = []
		for entry in _pending_pulses:
			var left: float = float(entry["delay"]) - delta
			if left <= EPS:
				var out: Dictionary = entry["shot"]
				out["weapon"] = weapon
				shots.append(out)
			else:
				entry["delay"] = left
				remaining.append(entry)
		_pending_pulses = remaining
	_cooldown = maxf(0.0, _cooldown - delta)
	if _cooldown <= EPS:
		_cooldown = 0.0
	if _recover_s > 0.0:
		_recover_s = maxf(0.0, _recover_s - delta)
		if _recover_s <= EPS:
			_recover_s = 0.0
	if _instant_charge_left > 0.0:
		_instant_charge_left = maxf(0.0, _instant_charge_left - delta)
	if pattern == null:
		return shots
	var rate_mult: float = maxf(float(context.get("rate_mult", 1.0)), 0.1)
	var floor_s: float = _floor_s / rate_mult
	var charge_rate: float = maxf(float(context.get("charge_rate", 1.0)), 0.1)
	var coil_peak := _active_mech() == WeaponFeelProfile.MECHANIC_COIL_PEAK and _feel_profile != null
	var mounted: bool = bool(context.get("mounted", weapon == Weapons.PYLON_TURRET))
	var fired_spark := false

	if coil_peak:
		if not _charging:
			_heat = maxf(0.0, _heat - float(_feel_profile.heat_cool_per_s) * delta)
		if _primed_stacks > 0 and not _charging:
			_primed_decay_t = maxf(0.0, _primed_decay_t - delta)
			if _primed_decay_t <= EPS:
				_primed_stacks = 0
		if _fault_active:
			var fres := _step_fault(delta, pressed, rate_mult)
			if fres == "vent_hit":
				_heat = 0.0
				_primed_stacks = 1
				_primed_decay_t = 1.6
				_cooldown = 0.0
				_recover_s = 0.0
				_overcharge_state = "idle"
				_note_mech("vent_hit", 1.0)
			elif fres == "fault_done":
				_heat = 0.0
				_primed_stacks = 0
				_overcharge_state = "idle"
			return shots

	if pressed:
		if _cooldown <= 0.0 and _recover_s <= 0.0:
			if _instant_charge_left > 0.0 and weapon == Weapons.ARC_CASTER:
				_instant_charge_left = 0.0
				_emit_charged_shot(weapon, 1.0, true, shots, "peak" if coil_peak else "normal")
				_cooldown = floor_s
				_recover_s = _recover_cfg_s
				_buffered = false
				_buffer_s = 0.0
				_charge_armed = false
				_charging = false
				_charge = 0.0
				_hold_s = 0.0
				_overcharge_t = 0.0
				_overcharge_state = "idle"
				_primed_stacks = 0
				return shots
			shots.append({"kind": SHOT_SPARK, "weapon": weapon, "damage_mult": 1.0,
				"spark_count": _spark_count, "pierce": false, "spread_deg": 0.0, "breaks_props": _breaks_props})
			if coil_peak:
				var max_prime: int = maxi(int(_feel_profile.finisher_combo_count), 1)
				_primed_stacks = mini(_primed_stacks + 1, max_prime)
				_primed_decay_t = 1.6
				_heat = minf(0.85, _heat + float(_feel_profile.heat_per_shot))
			_cooldown = floor_s
			_buffered = false
			_buffer_s = 0.0
			_charge_armed = held
			_hold_s = 0.0
			_charging = false
			_charge = 0.0
			_overcharge_t = 0.0
			_overcharge_state = "idle"
			fired_spark = true
		else:
			var wait_s := maxf(_cooldown, _recover_s)
			if wait_s <= BUFFER_S + EPS:
				_latch_buffer()
	elif _buffered and _cooldown <= 0.0 and _recover_s <= 0.0:
		if _instant_charge_left > 0.0 and weapon == Weapons.ARC_CASTER:
			_instant_charge_left = 0.0
			_emit_charged_shot(weapon, 1.0, true, shots, "peak" if coil_peak else "normal")
			_cooldown = floor_s
			_recover_s = _recover_cfg_s
			_buffered = false
			_buffer_s = 0.0
			_charge_armed = false
			_charging = false
			_charge = 0.0
			_hold_s = 0.0
			_overcharge_t = 0.0
			_overcharge_state = "idle"
			_primed_stacks = 0
			return shots
		shots.append({"kind": SHOT_SPARK, "weapon": weapon, "damage_mult": 1.0,
			"spark_count": _spark_count, "pierce": false, "spread_deg": 0.0, "breaks_props": _breaks_props})
		if coil_peak:
			var max_prime: int = maxi(int(_feel_profile.finisher_combo_count), 1)
			_primed_stacks = mini(_primed_stacks + 1, max_prime)
			_primed_decay_t = 1.6
			_heat = minf(0.85, _heat + float(_feel_profile.heat_per_shot))
		_cooldown = floor_s
		_buffered = false
		_buffer_s = 0.0
		_charge_armed = held
		_hold_s = 0.0
		_charging = false
		_charge = 0.0
		_overcharge_t = 0.0
		_overcharge_state = "idle"
		fired_spark = true

	if _charge_armed:
		if held and not released:
			if not fired_spark:
				_hold_s += delta
				if _hold_s > _tap_threshold_s:
					var fill_dt: float = minf(delta, _hold_s - _tap_threshold_s)
					_charging = true
					var eff_rate := charge_rate
					if coil_peak and _primed_stacks > 0:
						eff_rate = minf(float(_feel_profile.max_effective_charge_rate),
							charge_rate * (1.0 + float(_primed_stacks) * float(_feel_profile.prime_charge_bonus)))
					var was_full := _charge >= 1.0 - EPS
					var overflow_dt := 0.0
					if _charge_s > 0.0:
						var need := (1.0 - _charge) * _charge_s / maxf(eff_rate, 0.01)
						if fill_dt > need:
							_charge = 1.0
							overflow_dt = fill_dt - need
						else:
							_charge = minf(1.0, _charge + (fill_dt * eff_rate) / _charge_s)
					else:
						_charge = 1.0
						overflow_dt = fill_dt
					if coil_peak and _charge >= 1.0 - EPS:
						_overcharge_t += overflow_dt if not was_full else delta
						var peak_end: float = float(_feel_profile.sweet_window_s.y) + (float(_feel_profile.mounted_window_bonus_s) if mounted else 0.0)
						var cook_end: float = peak_end + float(_feel_profile.overcook_span_s)
						if _overcharge_t <= peak_end + EPS:
							if _overcharge_state != "peak":
								_overcharge_state = "peak"
								_note_mech("coil_peak_open", 0.9)
						elif _overcharge_t <= cook_end + EPS:
							_overcharge_state = "cook"
						else:
							_overcharge_state = "blowback"
							_emit_charged_shot(weapon, 1.0, false, shots, "blowback")
							_charge_armed = false
							_charging = false
							_charge = 0.0
							_hold_s = 0.0
							_overcharge_t = 0.0
							_primed_stacks = 0
							_heat = 1.0
							_start_fault("coil_purge", float(_feel_profile.fault_duration_s), _feel_profile.vent_window_s)
							_note_mech("coil_blowback", 1.0)
		else:
			if _charging and _charge >= _charge_min:
				var was_instant := _instant_charge_left > 0.0 and weapon == Weapons.ARC_CASTER
				var release_charge := 1.0 if was_instant else _charge
				if was_instant:
					_instant_charge_left = 0.0
				var mode_tag := "normal"
				if coil_peak:
					if _overcharge_state == "peak" or was_instant:
						mode_tag = "peak"
						_heat = maxf(0.0, _heat - 0.25)
						_note_mech("coil_overcharge", 1.0)
					elif _overcharge_state == "cook":
						mode_tag = "cook"
					_primed_stacks = 0
				_emit_charged_shot(weapon, release_charge, was_instant, shots, mode_tag)
				_recover_s = _recover_cfg_s
			_charge_armed = false
			_charging = false
			_charge = 0.0
			_hold_s = 0.0
			_overcharge_t = 0.0
			_overcharge_state = "idle"
	elif not held:
		_hold_s = 0.0
		_overcharge_t = 0.0
		_overcharge_state = "idle"
	return shots


func _emit_charged_shot(weapon: String, charge_value: float, instant: bool, shots: Array, mode_tag := "normal") -> void:
	var base_mult: float = _charge_bolt_mult if _charge_bolt_mult > 0.0 else Weapons.charge_bolt_mult(weapon)
	var pulses: int = maxi(_charge_pulses, 1)
	var pulse_mult: float = (base_mult * charge_value) / float(pulses)
	var shot_kind := SHOT_CHARGED
	var pierce_flag := _charge_pierce > 0
	var pierce_pass := _charge_pierce
	var no_chain := _charge_no_chain
	var breaks := _breaks_props
	var spread := 0.0
	var chain_bonus := 0
	var chain_range_bonus := 0.0
	var knock_mult := 1.0
	var skilled := false
	if mode_tag == "peak" and _feel_profile != null:
		shot_kind = SHOT_OVERCHARGE
		pulse_mult *= float(_feel_profile.sweet_damage_mult)
		pierce_flag = pierce_flag or bool(_feel_profile.sweet_pierce)
		pierce_pass = maxi(pierce_pass, 1 if bool(_feel_profile.sweet_pierce) else 0)
		breaks = breaks or bool(_feel_profile.sweet_breaks_props)
		chain_bonus = int(_feel_profile.sweet_chain_bonus)
		chain_range_bonus = float(_feel_profile.sweet_chain_range_bonus)
		knock_mult = float(_feel_profile.sweet_knock_mult)
		skilled = true
	elif mode_tag == "cook" and _feel_profile != null:
		pulse_mult *= 0.88
	elif mode_tag == "blowback" and _feel_profile != null:
		shot_kind = SHOT_MISFIRE
		pulse_mult = base_mult * float(_feel_profile.misfire_damage_mult)
		pulses = 1
		pierce_flag = false
		pierce_pass = 0
		no_chain = true
	var charged_shot := {
		"kind": shot_kind, "weapon": weapon, "damage_mult": pulse_mult,
		"pierce": pierce_flag, "pierce_pass": pierce_pass,
		"no_chain": no_chain, "breaks_props": breaks,
		"spread_deg": spread, "charge": charge_value, "instant_charge": instant,
		"chain_bonus": chain_bonus, "chain_range_bonus": chain_range_bonus,
		"knock_mult": knock_mult, "overcharge": mode_tag == "peak",
		"misfire": mode_tag == "blowback", "overclock_skilled": skilled,
	}
	shots.append(charged_shot)
	if pulses > 1:
		var span: float = maxf(_charge_pulse_span_s, 0.0)
		var step_s: float = span / float(pulses - 1)
		var cap: int = Pattern.MAX_CHARGE_PULSES * 2
		for k in range(1, pulses):
			if _pending_pulses.size() >= cap:
				break
			_pending_pulses.append({"delay": step_s * float(k), "shot": charged_shot.duplicate()})


func _step_lob_snap(delta: float, weapon: String, pattern: Resource, pressed: bool, held: bool, released: bool, context: Dictionary) -> Array:
	var shots: Array = []
	_cooldown = maxf(0.0, _cooldown - delta)
	if _cooldown <= EPS:
		_cooldown = 0.0
	if not held:
		_snap_hold_lock = false
	if pattern == null:
		return shots
	var managed: bool = bool(context.get("managed_gauge", false))
	_slot_ready = bool(context.get("slot_ready", true)) if managed else true
	if managed:
		_lob_charging = bool(context.get("lob_charging", false))
	var rate_mult: float = maxf(float(context.get("rate_mult", 1.0)), 0.1)
	var primer_skim := _active_mech() == WeaponFeelProfile.MECHANIC_PRIMER_SKIM and _feel_profile != null
	var mobile: bool = bool(context.get("airborne", false)) or bool(context.get("carving", false))
	var eff_win := _snap_window_override if (_primer_skim_win_valid()) else _window_s

	if _window_state == WINDOW_WAITING or _window_state == WINDOW_OPEN:
		_window_t += delta
		if eff_win.y <= eff_win.x:
			_window_state = WINDOW_IDLE
		elif _window_t < eff_win.x:
			_window_state = WINDOW_WAITING
		elif _window_t <= eff_win.y + EPS:
			_window_state = WINDOW_OPEN
		else:
			_window_state = WINDOW_SPENT

	if pressed:
		if _window_state == WINDOW_OPEN:
			var was_primer := _primer_hot
			var air_snap: bool = primer_skim and (bool(context.get("airborne", false))
				or bool(context.get("charge_in_flight", false)) or _airburst_ready)
			_window_state = WINDOW_HIT
			_snap_hold_lock = held
			_lob_charging = false
			_hold_s = 0.0
			_buffered = false
			_buffer_s = 0.0
			_primer_hot = false
			_airburst_ready = false
			_snap_window_override = Vector2.ZERO
			if air_snap:
				_note_mech("airburst", 1.0)
				shots.append({
					"kind": SHOT_SNAP_AIRBURST, "weapon": weapon,
					"damage_mult": float(_feel_profile.sweet_damage_mult),
					"radius_mult": float(_feel_profile.sweet_radius_mult),
					"knock_mult": float(_feel_profile.sweet_knock_mult),
					"pierce": false, "spread_deg": 0.0, "token": _snap_token,
					"breaks_props": bool(_feel_profile.sweet_breaks_props),
					"airburst": true, "primer_hot": was_primer, "overclock_skilled": true,
				})
			else:
				shots.append({
					"kind": SHOT_SNAP, "weapon": weapon, "damage_mult": _window_mult,
					"radius_mult": Weapons.STICKY_SNAP_RADIUS_MULT, "knock_mult": Weapons.STICKY_SNAP_KNOCK_MULT,
					"pierce": false, "spread_deg": 0.0, "token": _snap_token,
					"breaks_props": was_primer and primer_skim and bool(_feel_profile.sweet_breaks_props),
					"primer_hot": was_primer,
				})
			return shots
		if _window_state == WINDOW_WAITING:
			_window_state = WINDOW_SPENT

	if managed:
		if primer_skim:
			if _lob_charging:
				_hold_s = float(context.get("lob_hold_s", _hold_s + delta))
				var sw: Vector2 = _feel_profile.sweet_window_s
				var mob_b: float = float(_feel_profile.mobility_window_bonus_s) * 0.5 if mobile else 0.0
				var lo: float = maxf(0.10, sw.x - mob_b)
				var hi: float = sw.y + mob_b
				_primer_hot = _hold_s + EPS >= lo and _hold_s <= hi + EPS
				var overcook_at: float = sw.y + float(_feel_profile.overcook_span_s)
				if float(_feel_profile.overcook_span_s) > 0.0 and _hold_s > overcook_at + EPS:
					_primer_hot = false
					_lob_charging = false
					_hold_s = 0.0
					_cooldown = _floor_s / rate_mult + float(_feel_profile.fumble_penalty_s)
					_note_mech("overcook", 1.0)
					shots.append({
						"kind": SHOT_MISFIRE, "weapon": weapon,
						"damage_mult": float(_feel_profile.misfire_damage_mult),
						"pierce": false, "spread_deg": 0.0, "tail_drop": true,
						"overcooked": true, "fraction": 0.0, "token": _snap_token,
					})
					return shots
			else:
				_hold_s = 0.0
				if _window_state == WINDOW_IDLE or _window_state == WINDOW_SPENT:
					_primer_hot = false
		if pressed and not _lob_charging and _window_state != WINDOW_OPEN and _window_state != WINDOW_WAITING:
			var ready_now: bool = _slot_ready and (_floor_s <= 0.601 or _cooldown <= 0.0)
			if not ready_now and _cooldown > 0.0 and _cooldown <= BUFFER_S + EPS:
				_latch_buffer()
		return shots

	if not _lob_charging:
		var want_start: bool = pressed or _buffered or (held and not _snap_hold_lock)
		if want_start and _cooldown <= 0.0 and not _snap_hold_lock:
			_buffered = false
			_buffer_s = 0.0
			if not held:
				var tok := commit_lob_throw(rate_mult, false, bool(context.get("airborne", false)))
				shots.append({"kind": SHOT_THROW, "weapon": weapon, "damage_mult": 1.0,
					"pierce": false, "spread_deg": 0.0, "tail_drop": true, "fraction": 0.0, "token": tok, "primer_hot": false})
				return shots
			_lob_charging = true
			_hold_s = 0.0
			_primer_hot = false
		elif pressed and _cooldown > 0.0 and _cooldown <= BUFFER_S + EPS \
				and _window_state != WINDOW_OPEN and _window_state != WINDOW_WAITING:
			_latch_buffer()
		return shots

	if held and not released:
		_hold_s += delta
		if primer_skim:
			var sw: Vector2 = _feel_profile.sweet_window_s
			var mob_b: float = float(_feel_profile.mobility_window_bonus_s) * 0.5 if mobile else 0.0
			_primer_hot = _hold_s + EPS >= maxf(0.10, sw.x - mob_b) and _hold_s <= sw.y + mob_b + EPS
			var overcook_at: float = sw.y + float(_feel_profile.overcook_span_s)
			if float(_feel_profile.overcook_span_s) > 0.0 and _hold_s > overcook_at + EPS:
				var tok_oc := commit_lob_throw(rate_mult, false, false)
				_cooldown += float(_feel_profile.fumble_penalty_s)
				_note_mech("overcook", 1.0)
				shots.append({
					"kind": SHOT_MISFIRE, "weapon": weapon,
					"damage_mult": float(_feel_profile.misfire_damage_mult),
					"pierce": false, "spread_deg": 0.0, "tail_drop": true,
					"overcooked": true, "fraction": 0.0, "token": tok_oc,
				})
				return shots
			return shots
		if _hold_s < Weapons.STICKY_CHARGE_MAX + 0.5:
			return shots
	var hold_used := _hold_s
	var tail_drop := hold_used < Weapons.STICKY_TAIL_HOLD_S
	var frac := clampf(hold_used / Weapons.STICKY_CHARGE_MAX, 0.0, 1.0)
	var hot_now := _primer_hot if primer_skim else false
	var tok := commit_lob_throw(rate_mult, hot_now, bool(context.get("airborne", false)))
	shots.append({"kind": SHOT_THROW, "weapon": weapon, "damage_mult": 1.0,
		"pierce": false, "spread_deg": 0.0, "tail_drop": tail_drop, "fraction": frac, "token": tok, "primer_hot": hot_now})
	return shots


func _primer_skim_win_valid() -> bool:
	return _active_mech() == WeaponFeelProfile.MECHANIC_PRIMER_SKIM and _snap_window_override.y > _snap_window_override.x


func _beat_mult(idx: int) -> float:
	if idx >= 0 and idx < _beat_mults.size():
		return float(_beat_mults[idx])
	return 1.0


func _beat_floor(idx: int, rate_mult: float) -> float:
	var raw := _floor_s
	if idx >= 0 and idx < _beat_floors_s.size():
		raw = float(_beat_floors_s[idx])
	elif not _beat_floors_s.is_empty():
		raw = float(_beat_floors_s[-1])
	return raw / maxf(rate_mult, 0.1)


func _next_hit_pierces() -> bool:
	if _pierce_every <= 0:
		return false
	_hit_seq += 1
	if _hit_seq >= _pierce_every:
		_hit_seq = 0
		return true
	return false


func _step_beats(delta: float, weapon: String, pattern: Resource, pressed: bool, held: bool, context: Dictionary) -> Array:
	var shots: Array = []
	if pressed:
		_hold_s = 0.0
	elif held:
		_hold_s += delta
	else:
		_hold_s = 0.0
	_cooldown = maxf(0.0, _cooldown - delta)
	if _cooldown <= EPS:
		_cooldown = 0.0
	if _recover_s > 0.0:
		_recover_s = maxf(0.0, _recover_s - delta)
		if _recover_s <= EPS:
			_recover_s = 0.0
	if pattern == null:
		return shots
	var rate_mult: float = maxf(float(context.get("rate_mult", 1.0)), 0.1)
	var planar_speed: float = clampf(float(context.get("planar_speed", 0.0)), 0.0, Weapons.BEAT_SPEED_CAP)
	var carving: bool = bool(context.get("carving", false))
	var piston_latch := _active_mech() == WeaponFeelProfile.MECHANIC_PISTON_LATCH and _feel_profile != null
	var floor1 := _beat_floor(0, rate_mult)
	var floor2 := _beat_floor(1, rate_mult)
	var recover := _recover_cfg_s / rate_mult

	# Beat-3 Recovery Return Vent Notch.
	if piston_latch and _beat == 0 and _recover_s > 0.0 and (_rhythm_state == WINDOW_WAITING or _rhythm_state == WINDOW_OPEN):
		_rhythm_t += delta * rate_mult
		var rwin: Vector2 = _rhythm_range
		if rwin.y <= rwin.x:
			_rhythm_state = WINDOW_IDLE
		elif _rhythm_t + EPS < rwin.x:
			_rhythm_state = WINDOW_WAITING
		elif _rhythm_t <= rwin.y + EPS:
			if _rhythm_state != WINDOW_OPEN:
				_rhythm_state = WINDOW_OPEN
				_note_mech("vent_open", 0.7)
		else:
			_rhythm_state = WINDOW_SPENT
		if pressed:
			if _rhythm_state == WINDOW_OPEN:
				_rhythm_state = WINDOW_HIT
				_return_pressurized = true
				_recover_s = minf(_recover_s, 0.06)
				_buffered = false
				_buffer_s = 0.0
				_note_mech("return_vent", 1.0)
				return shots
			if _rhythm_state == WINDOW_WAITING:
				_rhythm_state = WINDOW_SPENT
				_note_mech("vent_miss", 0.4)
				return shots
	elif _recover_s <= 0.0 and _rhythm_state != WINDOW_IDLE:
		_rhythm_state = WINDOW_IDLE
		_rhythm_t = 0.0
		_rhythm_s = 0.0

	if _beat == 1:
		_beat_t += delta
		if _beat_window_s > 0.0 and _beat_t > _beat_window_s + EPS:
			_beat = 0
			_beat_t = 0.0
			_piston_latched = false

	if _beat == 2:
		_window_t += delta * rate_mult
		var b3_win := _window_s
		if piston_latch and _piston_latched and b3_win.y > b3_win.x:
			b3_win = Vector2(maxf(0.12, b3_win.x - 0.03), b3_win.y + 0.03)
		if _window_state != WINDOW_SPENT and _window_state != WINDOW_HIT:
			if b3_win.y <= b3_win.x:
				_window_state = WINDOW_IDLE
			elif _window_t < b3_win.x:
				_window_state = WINDOW_WAITING
			elif _window_t <= b3_win.y + EPS:
				_window_state = WINDOW_OPEN
			else:
				_window_state = WINDOW_SPENT
		if pressed:
			if _window_state == WINDOW_OPEN:
				var mult := _beat_mult(2) + _beat_speed_mult * planar_speed
				var p3 := _next_hit_pierces()
				var was_latched := piston_latch and _piston_latched
				var k_mult := float(_feel_profile.sweet_knock_mult) if was_latched else _beat_knock_mult
				var r_mult := maxf(_beat_range_mult, float(_feel_profile.sweet_radius_mult)) if was_latched else _beat_range_mult
				var b3_pierce := p3 or (was_latched and bool(_feel_profile.sweet_pierce))
				var b3_breaks := _breaks_props or _beat_breaks_props or (was_latched and bool(_feel_profile.sweet_breaks_props))
				_beat = 0
				_beat_t = 0.0
				_cooldown = 0.0
				_recover_s = recover
				_window_state = WINDOW_HIT
				_window_t = 0.0
				_piston_latched = false
				_buffered = false
				_buffer_s = 0.0
				if piston_latch and _feel_profile.cycle_window_s.y > _feel_profile.cycle_window_s.x:
					_rhythm_t = 0.0
					_rhythm_s = _recover_cfg_s
					_rhythm_range = _feel_profile.cycle_window_s
					_rhythm_state = WINDOW_WAITING
				shots.append({
					"kind": SHOT_BEAT_3, "weapon": weapon, "beat": 3,
					"damage_mult": mult, "knock_mult": k_mult, "range_mult": r_mult,
					"pierce": b3_pierce, "pierce_pass": 1 if b3_pierce else 0,
					"breaks_props": b3_breaks, "spread_deg": 0.0,
					"piston_latched": was_latched, "overclock_skilled": true,
				})
				return shots
			if _window_state == WINDOW_WAITING:
				_window_state = WINDOW_SPENT
				if piston_latch:
					_piston_latched = false
					_cooldown = maxf(_cooldown, float(_feel_profile.fumble_penalty_s))
					_note_mech("vent_miss", 0.5)
			elif _cooldown > 0.0 and _cooldown <= BUFFER_S + EPS:
				_latch_buffer()
		var window_active := _window_state == WINDOW_WAITING or _window_state == WINDOW_OPEN
		if _cooldown <= 0.0 and not window_active:
			_beat = 0
			_beat_t = 0.0
			_window_t = 0.0
			_window_state = WINDOW_IDLE
			_piston_latched = false
			if pressed or _buffered:
				var p1 := _next_hit_pierces()
				_buffered = false
				_buffer_s = 0.0
				_beat = 1
				_beat_t = 0.0
				_cooldown = floor1
				var press_b1 := piston_latch and _return_pressurized
				_return_pressurized = false
				shots.append({
					"kind": SHOT_BEAT_1, "weapon": weapon, "beat": 1,
					"damage_mult": _beat_mult(0), "knock_mult": 1.30 if press_b1 else 1.0,
					"range_mult": 1.18 if press_b1 else 1.0,
					"pierce": p1, "pierce_pass": 1 if p1 else 0,
					"breaks_props": _breaks_props, "spread_deg": 0.0, "pressurized": press_b1,
				})
		return shots

	if _beat == 0 and _cooldown <= 0.0 and _recover_s <= 0.0:
		if _window_state == WINDOW_HIT or _window_state == WINDOW_SPENT:
			_window_state = WINDOW_IDLE
	var ready_now := _cooldown <= 0.0 and _recover_s <= 0.0
	if (pressed or _buffered) and ready_now:
		_buffered = false
		_buffer_s = 0.0
		if _beat == 1:
			var p2 := _next_hit_pierces()
			var latched := false
			if piston_latch:
				var latch_span: float = float(_feel_profile.sweet_window_s.y) + (
					float(_feel_profile.mobility_window_bonus_s) if (carving or planar_speed >= 14.0) else 0.0)
				if latch_span > 0.0 and _beat_t <= floor1 + latch_span + EPS:
					latched = true
					_note_mech("piston_latch", 0.85)
			_piston_latched = latched
			_beat = 2
			_beat_t = 0.0
			_cooldown = floor2
			_window_t = 0.0
			_window_state = WINDOW_WAITING if _window_s.y > _window_s.x else WINDOW_IDLE
			var b2_mult := _beat_mult(1) * (float(_feel_profile.sweet_damage_mult) if latched else 1.0)
			shots.append({
				"kind": SHOT_BEAT_2, "weapon": weapon, "beat": 2,
				"damage_mult": b2_mult, "knock_mult": 1.25 if latched else 1.0,
				"range_mult": 1.20 if latched else 1.0,
				"pierce": p2, "pierce_pass": 1 if p2 else 0,
				"breaks_props": _breaks_props, "spread_deg": 0.0,
				"piston_latched": latched,
			})
		else:
			var p1 := _next_hit_pierces()
			_beat = 1
			_beat_t = 0.0
			_cooldown = floor1
			_window_state = WINDOW_IDLE
			_window_t = 0.0
			_piston_latched = false
			var press_b1 := piston_latch and _return_pressurized
			_return_pressurized = false
			shots.append({
				"kind": SHOT_BEAT_1, "weapon": weapon, "beat": 1,
				"damage_mult": _beat_mult(0), "knock_mult": 1.30 if press_b1 else 1.0,
				"range_mult": 1.18 if press_b1 else 1.0,
				"pierce": p1, "pierce_pass": 1 if p1 else 0,
				"breaks_props": _breaks_props, "spread_deg": 0.0, "pressurized": press_b1,
			})
		return shots
	if pressed and not ready_now:
		var wait_s := maxf(_cooldown, _recover_s)
		if wait_s <= BUFFER_S + EPS:
			_latch_buffer()
	return shots


func _step_stamp(delta: float, weapon: String, pattern: Resource, pressed: bool, held: bool, context: Dictionary) -> Array:
	var shots: Array = []
	if pressed:
		_hold_s = 0.0
	elif held:
		_hold_s += delta
	else:
		_hold_s = 0.0
	_cooldown = maxf(0.0, _cooldown - delta)
	if _cooldown <= EPS:
		_cooldown = 0.0
	if pattern == null:
		return shots
	var rate_mult: float = maxf(float(context.get("rate_mult", 1.0)), 0.1)
	var managed: bool = bool(context.get("managed_commit", false))
	_slot_ready = bool(context.get("slot_ready", true)) if managed else true
	var escapement := _active_mech() == WeaponFeelProfile.MECHANIC_ESCAPEMENT_SNAP and _feel_profile != null
	var mobile: bool = bool(context.get("carving", false)) or bool(context.get("airborne", false))

	if escapement and _fault_active:
		var fres := _step_fault(delta, pressed, rate_mult)
		if fres == "vent_hit":
			_stamp_streak = 1
			_cooldown = 0.0
			_window_state = WINDOW_IDLE
			_note_mech("vent_hit", 1.0)
		elif fres == "fault_done":
			_stamp_streak = 0
			_window_state = WINDOW_IDLE
		return shots

	var eff_win := _window_s
	if escapement and eff_win.y > eff_win.x:
		var compress: float = minf(float(_stamp_streak) * 0.015, float(_feel_profile.tempo_compress_max))
		var mob_trail: float = float(_feel_profile.mobility_window_bonus_s) if mobile else 0.0
		eff_win = Vector2(maxf(0.18, eff_win.x - compress), eff_win.y - compress + mob_trail)

	if _window_state == WINDOW_WAITING or _window_state == WINDOW_OPEN:
		_window_t += delta * rate_mult
		if eff_win.y <= eff_win.x:
			_window_state = WINDOW_IDLE
		elif _window_t + EPS < eff_win.x:
			_window_state = WINDOW_WAITING
		elif _window_t <= eff_win.y + EPS:
			_window_state = WINDOW_OPEN
		else:
			_window_state = WINDOW_SPENT
			_stamp_streak = 0

	if pressed:
		if _window_state == WINDOW_WAITING:
			if escapement and _stamp_streak >= 2 and float(_feel_profile.fault_duration_s) > 0.0:
				_window_state = WINDOW_SPENT
				_stamp_streak = 0
				_start_fault("ribbon_jam", float(_feel_profile.fault_duration_s), _feel_profile.vent_window_s)
				_note_mech("ribbon_jam", 1.0)
				return shots
			_window_state = WINDOW_SPENT
			_stamp_streak = 0
			if _cooldown > 0.0:
				if _cooldown <= BUFFER_S + EPS:
					_latch_buffer()
				return shots
			shots.append(_make_stamp_shot(weapon, false, managed, rate_mult))
			return shots
		if _cooldown <= 0.0:
			var is_paid := _window_state == WINDOW_OPEN
			_buffered = false
			_buffer_s = 0.0
			shots.append(_make_stamp_shot(weapon, is_paid, managed, rate_mult))
			return shots
		if _cooldown <= BUFFER_S + EPS:
			_latch_buffer()
		return shots
	if _buffered and _cooldown <= 0.0:
		_buffered = false
		_buffer_s = 0.0
		shots.append(_make_stamp_shot(weapon, false, managed, rate_mult))
	return shots


func _make_stamp_shot(weapon: String, is_paid: bool, managed: bool, rate_mult: float) -> Dictionary:
	var safe_cost: float = maxf(_cast_cost, Pattern.MIN_CAST_COST)
	var safe_refund: float = clampf(_refund, 0.0, safe_cost) if is_paid else 0.0
	var next_streak := (_stamp_streak + 1) if is_paid else 0
	var dmg_mult := _window_mult if is_paid else 1.0
	var bonus := (float(next_streak) * _stamp_streak_bonus) if (is_paid and _stamp_streak_bonus > 0.0) else 0.0
	var cap := _stamp_streak_cap if (is_paid and _stamp_streak_bonus > 0.0) else 0.0
	var shot_kind := SHOT_STAMP if is_paid else SHOT_PLAIN
	var radius_mult := 1.0
	var knock_mult := 1.0
	var pierce := false
	var audit_close := false
	if is_paid and _active_mech() == WeaponFeelProfile.MECHANIC_ESCAPEMENT_SNAP and _feel_profile != null:
		var fin_cap: int = int(_feel_profile.finisher_combo_count)
		if fin_cap > 0 and next_streak >= fin_cap:
			audit_close = true
			shot_kind = SHOT_AUDIT_CLOSE
			dmg_mult *= float(_feel_profile.finisher_damage_mult)
			radius_mult = float(_feel_profile.finisher_radius_mult)
			safe_refund = clampf(float(_feel_profile.finisher_refund), 0.0, safe_cost)
			knock_mult = float(_feel_profile.sweet_knock_mult)
			pierce = bool(_feel_profile.sweet_pierce)
			_note_mech("audit_close", 1.0)
	if not managed:
		commit_stamp(is_paid, rate_mult)
	return {
		"kind": shot_kind,
		"weapon": weapon,
		"damage_mult": dmg_mult,
		"paid": is_paid,
		"audit_close": audit_close,
		"radius_mult": radius_mult,
		"knock_mult": knock_mult,
		"cast_cost": safe_cost,
		"refund": safe_refund,
		"streak": next_streak,
		"streak_bonus": bonus,
		"streak_cap": cap,
		"pierce": pierce,
		"overclock_skilled": audit_close or is_paid,
		"spread_deg": 0.0,
	}


func _effective_lock_window() -> Vector2:
	if _active_mech() == WeaponFeelProfile.MECHANIC_BREECH_CYCLE and _breech_primed and _window_s.y > _window_s.x:
		return Vector2(maxf(0.18, _window_s.x - 0.02), _window_s.y + 0.03)
	return _window_s


func _lock_stage_for(hold_s: float) -> String:
	var win := _effective_lock_window()
	if win.y <= win.x:
		return SHOT_PULSE
	if hold_s + EPS < win.x:
		return SHOT_PULSE
	if hold_s <= win.y + EPS:
		return SHOT_RAIL
	return SHOT_BARRAGE


func _lock_bracket_gap() -> float:
	var win := _effective_lock_window()
	if win.y <= win.x:
		return 1.0
	if _hold_s + EPS < win.x:
		return clampf(1.0 - _hold_s / maxf(win.x, 0.001), 0.0, 1.0)
	if _hold_s <= win.y + EPS:
		return 0.0
	return clampf((_hold_s - win.y) / 0.16, 0.25, 1.0)


func _step_lock(delta: float, weapon: String, pattern: Resource, pressed: bool, held: bool, released: bool, context: Dictionary) -> Array:
	var shots: Array = []
	_cooldown = maxf(0.0, _cooldown - delta)
	if _cooldown <= EPS:
		_cooldown = 0.0
	if _recover_s > 0.0:
		_recover_s = maxf(0.0, _recover_s - delta)
		if _recover_s <= EPS:
			_recover_s = 0.0
	if pattern == null:
		return shots
	var rate_mult: float = maxf(float(context.get("rate_mult", 1.0)), 0.1)
	var recover_s: float = _recover_cfg_s / rate_mult
	var recoil_airborne: bool = bool(context.get("recoil_airborne", false))
	var airborne: bool = recoil_airborne or bool(context.get("airborne", false))
	var breech_cycle := _active_mech() == WeaponFeelProfile.MECHANIC_BREECH_CYCLE and _feel_profile != null

	if breech_cycle:
		if not _fault_active and not _lane_painted:
			var cool: float = float(_feel_profile.heat_reload_cool_per_s) if (airborne or _recover_s > 0.0) else float(_feel_profile.heat_cool_per_s)
			_heat = maxf(0.0, _heat - cool * delta)
		if _fault_active:
			var fres := _step_fault(delta, pressed, rate_mult)
			if fres == "vent_hit":
				_heat = float(_feel_profile.vent_heat_reset)
				_breech_primed = true
				_recover_s = 0.0
				_rhythm_state = WINDOW_IDLE
				_note_mech("vent_hit", 1.0)
			elif fres == "fault_done":
				_heat = 0.35
				_breech_primed = false
				_rhythm_state = WINDOW_IDLE
			return shots
		if not _lane_painted and _recover_s > 0.0 and (_rhythm_state == WINDOW_WAITING or _rhythm_state == WINDOW_OPEN):
			_rhythm_t += delta * rate_mult
			var cwin: Vector2 = _rhythm_range
			if cwin.y <= cwin.x:
				_rhythm_state = WINDOW_IDLE
			elif _rhythm_t + EPS < cwin.x:
				_rhythm_state = WINDOW_WAITING
			elif _rhythm_t <= cwin.y + EPS:
				if _rhythm_state != WINDOW_OPEN:
					_rhythm_state = WINDOW_OPEN
					_note_mech("vent_open", 0.7)
			else:
				_rhythm_state = WINDOW_SPENT
			if pressed:
				if _rhythm_state == WINDOW_OPEN:
					_rhythm_state = WINDOW_HIT
					_recover_s = maxf(0.0, _recover_s - float(_feel_profile.cycle_recover_trim_s))
					_heat = maxf(0.0, _heat - 0.35)
					_breech_primed = true
					_buffered = false
					_buffer_s = 0.0
					_note_mech("breech_cycle", 1.0)
					return shots
				if _rhythm_state == WINDOW_WAITING:
					_rhythm_state = WINDOW_SPENT
					_note_mech("vent_miss", 0.4)
					return shots
		elif _recover_s <= 0.0 and _rhythm_state != WINDOW_IDLE:
			_rhythm_state = WINDOW_IDLE
			_rhythm_t = 0.0
			_rhythm_s = 0.0

	if not _lane_painted:
		if _recover_s <= 0.0 and _window_state == WINDOW_HIT:
			_window_state = WINDOW_IDLE
		if (pressed or _buffered) and _recover_s <= 0.0:
			_buffered = false
			_buffer_s = 0.0
			_lane_painted = true
			_hold_s = 0.0
			_window_t = 0.0
			var eff_win := _effective_lock_window()
			_window_state = WINDOW_WAITING if eff_win.y > eff_win.x else WINDOW_IDLE
			if not held or released:
				shots.append(_release_lock(weapon, pattern, recover_s, recoil_airborne, airborne))
			return shots
		if pressed and _recover_s > 0.0 and _recover_s <= BUFFER_S + EPS:
			_latch_buffer()
		return shots

	if held and not released:
		_hold_s += delta
		_window_t = _hold_s
		var eff_win := _effective_lock_window()
		if eff_win.y <= eff_win.x:
			_window_state = WINDOW_IDLE
		elif _hold_s + EPS < eff_win.x:
			_window_state = WINDOW_WAITING
		elif _hold_s <= eff_win.y + EPS:
			_window_state = WINDOW_OPEN
		else:
			_window_state = WINDOW_SPENT
		return shots

	shots.append(_release_lock(weapon, pattern, recover_s, recoil_airborne, airborne))
	return shots


func _release_lock(weapon: String, pattern: Resource, recover_s: float, recoil_airborne := false, airborne := false) -> Dictionary:
	var stage := _lock_stage_for(_hold_s)
	var pulse_dmg: float = maxf(float(pattern.damage), 0.001)
	var rail_dmg: float = _lock_rail_damage if _lock_rail_damage > 0.0 else pulse_dmg
	var barrage_dmg: float = _lock_barrage_damage if _lock_barrage_damage > 0.0 else pulse_dmg
	var pulse_reach: float = _lock_pulse_reach if _lock_pulse_reach > 0.0 else float(pattern.range_m)
	var rail_reach: float = _lock_rail_reach if _lock_rail_reach > 0.0 else float(pattern.range_m)
	var barrage_reach: float = float(pattern.range_m)
	var dmg := pulse_dmg
	var reach := pulse_reach
	var width_mult := _lock_pulse_width_mult
	var knock_mult := 1.0
	var pierce := false
	var breaks_props := false
	var air_lock_overpen := false
	var in_seam := false
	var breech_cycle := _active_mech() == WeaponFeelProfile.MECHANIC_BREECH_CYCLE and _feel_profile != null
	if breech_cycle:
		var seam: Vector2 = _feel_profile.heat_seam_range
		in_seam = seam.y > seam.x and _heat + EPS >= seam.x and _heat <= seam.y + EPS
	if stage == SHOT_RAIL:
		dmg = rail_dmg
		reach = rail_reach
		width_mult = _lock_rail_width_mult
		pierce = true
		breaks_props = _lock_rail_breaks_props
		if recoil_airborne and weapon == Weapons.CANNON_LANE:
			width_mult *= Weapons.CANNON_AIR_RAIL_WIDTH_MULT
			breaks_props = true
			air_lock_overpen = true
		if in_seam:
			width_mult *= float(_feel_profile.heat_seam_width_mult)
			breaks_props = true
			_note_mech("heat_seam", 0.85)
	elif stage == SHOT_BARRAGE:
		dmg = barrage_dmg
		reach = barrage_reach
		width_mult = _lock_barrage_width_mult
		if in_seam:
			knock_mult = float(_feel_profile.sweet_knock_mult)
			_note_mech("heat_seam", 0.85)
	var was_primed := _breech_primed
	_breech_primed = false
	_lane_painted = false
	_hold_s = 0.0
	_window_t = 0.0
	_window_state = WINDOW_HIT if stage == SHOT_RAIL else WINDOW_IDLE
	_recover_s = recover_s
	if breech_cycle:
		var heat_add: float = float(_feel_profile.heat_per_shot)
		if stage == SHOT_RAIL:
			heat_add = float(_feel_profile.heat_per_alt_shot) * (0.5 if airborne else 1.0)
		elif stage == SHOT_BARRAGE:
			heat_add = float(_feel_profile.heat_per_finisher_shot)
		_heat = minf(1.0, _heat + heat_add)
		if _heat >= 1.0 - EPS:
			_heat = 1.0
			_rhythm_state = WINDOW_IDLE
			_start_fault("thermal_lock", float(_feel_profile.fault_duration_s), _feel_profile.vent_window_s)
			_note_mech("thermal_lock", 1.0)
		elif (stage == SHOT_RAIL or stage == SHOT_BARRAGE) and _feel_profile.cycle_window_s.y > _feel_profile.cycle_window_s.x:
			_rhythm_t = 0.0
			_rhythm_s = _recover_cfg_s
			_rhythm_range = _feel_profile.cycle_window_s
			_rhythm_state = WINDOW_WAITING
	return {
		"kind": stage,
		"weapon": weapon,
		"damage": dmg,
		"damage_mult": dmg / pulse_dmg,
		"reach": reach,
		"width_mult": width_mult,
		"knock_mult": knock_mult,
		"pierce": pierce,
		"overpenetrate": air_lock_overpen,
		"air_lock_overpen": air_lock_overpen,
		"breaks_props": breaks_props,
		"heat_seam": in_seam,
		"breech_primed": was_primed,
		"spread_deg": 0.0,
	}


func _switch_weapon(weapon: String, pattern: Resource, trigger: String) -> void:
	var trigger_changed := _trigger != trigger
	var stay_hold_auto := _trigger == Pattern.TRIGGER_HOLD_AUTO and trigger == Pattern.TRIGGER_HOLD_AUTO
	var prev_weapon := _weapon
	_weapon = weapon
	_trigger = trigger
	if not stay_hold_auto and (prev_weapon != "" or trigger_changed):
		var mount_swap := not trigger_changed and ((prev_weapon == Weapons.ARC_CASTER and weapon == Weapons.PYLON_TURRET)
			or (prev_weapon == Weapons.PYLON_TURRET and weapon == Weapons.ARC_CASTER))
		var keep_cooldown := _cooldown if (not trigger_changed and (prev_weapon == "" or mount_swap)) else 0.0
		var keep_recover := _recover_s if mount_swap else 0.0
		reset(pattern)
		_cooldown = keep_cooldown
		_recover_s = keep_recover
	elif pattern != null:
		_sync_pattern(pattern, true)


func _sync_pattern(pattern: Resource, reset_chamber := true) -> void:
	_trigger = String(pattern.trigger)
	_mag = int(pattern.mag)
	_floor_s = float(pattern.floor_s)
	_beat_floors_s = pattern.beat_floors_s.duplicate()
	_beat_window_s = float(pattern.beat_window_s)
	_beat_mults = pattern.beat_mults.duplicate()
	_beat_speed_mult = float(pattern.beat_speed_mult)
	_beat_knock_mult = float(pattern.beat_knock_mult)
	_beat_range_mult = float(pattern.beat_range_mult)
	_reload_s = float(pattern.reload_s)
	_window_s = pattern.window_s
	_window_mult = float(pattern.window_mult)
	_charge_s = float(pattern.charge_s)
	_charge_min = float(pattern.charge_min)
	_tap_threshold_s = float(pattern.tap_threshold_s)
	_recover_cfg_s = float(pattern.recover_s)
	_cast_cost = maxf(float(pattern.cast_cost), Pattern.MIN_CAST_COST)
	_refund = clampf(float(pattern.refund), 0.0, minf(Pattern.MAX_REFUND, _cast_cost))
	_stamp_streak_bonus = float(pattern.stamp_streak_bonus)
	_stamp_streak_cap = float(pattern.stamp_streak_cap)
	_lock_rail_damage = float(pattern.lock_rail_damage)
	_lock_barrage_damage = float(pattern.lock_barrage_damage)
	_lock_pulse_reach = float(pattern.lock_pulse_reach)
	_lock_rail_reach = float(pattern.lock_rail_reach)
	_lock_pulse_width_mult = float(pattern.lock_pulse_width_mult)
	_lock_rail_width_mult = float(pattern.lock_rail_width_mult)
	_lock_barrage_width_mult = float(pattern.lock_barrage_width_mult)
	_lock_rail_breaks_props = bool(pattern.lock_rail_breaks_props)
	_fan = bool(pattern.fan)
	_spark_count = clampi(int(pattern.spark_count), 1, Pattern.MAX_VOLLEY)
	_charge_bolt_mult = float(pattern.charge_bolt_mult)
	_charge_pulses = clampi(int(pattern.charge_pulses), 1, Pattern.MAX_CHARGE_PULSES)
	_charge_pulse_span_s = float(pattern.charge_pulse_span_s)
	_charge_pierce = clampi(int(pattern.charge_pierce), 0, Pattern.MAX_PIERCE)
	_charge_no_chain = bool(pattern.charge_no_chain)
	_pierce_every = clampi(int(pattern.pierce_every), 0, Pattern.MAX_PIERCE_EVERY)
	_breaks_props = bool(pattern.breaks_props)
	_beat_breaks_props = bool(pattern.beat_breaks_props)
	if reset_chamber:
		_chamber = _mag
		_hot_rounds = 0
		_hot_pierce = false
		return
	if _mag <= 0:
		_chamber = 0
		_hot_rounds = 0
		_hot_pierce = false
		_reloading = false
		_reload_t = 0.0
		if _trigger == Pattern.TRIGGER_PRESS:
			_window_state = WINDOW_IDLE
	else:
		_chamber = mini(_chamber, _mag)
		_hot_rounds = mini(_hot_rounds, _chamber)
		if _hot_rounds <= 0:
			_hot_pierce = false
		if _reloading:
			_update_reload_window()
