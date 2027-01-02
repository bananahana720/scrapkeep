extends "res://src/combat/triggers/trigger_controller.gd"

var slot_ready: bool = true
var cast_cost: float = 1.0
var refund: float = 0.0
var stamp_streak: int = 0
var stamp_streak_bonus: float = 0.0
var stamp_streak_cap: float = 0.0


func trigger_id() -> String:
	return Pattern.TRIGGER_STAMP


func sync_pattern(pattern: Pattern, reset_chamber: bool = true) -> void:
	super(pattern, reset_chamber)
	cast_cost = maxf(float(pattern.cast_cost), Pattern.MIN_CAST_COST)
	refund = clampf(float(pattern.refund), 0.0, minf(Pattern.MAX_REFUND, cast_cost))
	stamp_streak_bonus = float(pattern.stamp_streak_bonus)
	stamp_streak_cap = float(pattern.stamp_streak_cap)


func reset() -> void:
	super()
	slot_ready = true
	stamp_streak = 0


func interrupt(reason: String) -> void:
	super(reason)
	if reason == INTERRUPT_ULTIMATE:
		stamp_streak = 0


func is_ready() -> bool:
	return slot_ready


func commit_stamp(state: DriverState, paid: bool, rate_mult: float = 1.0) -> void:
	var profile: WeaponFeelProfile = state.feel_profile
	var escapement: bool = state.active_mech() == WeaponFeelProfile.MECHANIC_ESCAPEMENT_SNAP and profile != null
	if paid:
		stamp_streak += 1
		if escapement:
			var cap_count: int = int(profile.finisher_combo_count)
			if cap_count > 0 and stamp_streak >= cap_count:
				stamp_streak = 0
	else:
		stamp_streak = 0
	var eff_floor: float = floor_s
	if escapement:
		var compress: float = minf(float(stamp_streak) * 0.015, float(profile.tempo_compress_max))
		eff_floor = maxf(0.18, floor_s - compress)
	state.cooldown = eff_floor / maxf(rate_mult, 0.1)
	window_t = 0.0
	window_state = WINDOW_WAITING if window_s.y > window_s.x else WINDOW_IDLE
	state.clear_buffer()


func fill_snapshot(_state: DriverState, snap: WeaponSnapshot) -> void:
	var safe_cost: float = maxf(cast_cost, Pattern.MIN_CAST_COST)
	snap.stamp_streak = stamp_streak
	snap.cast_cost = safe_cost
	snap.refund = clampf(refund, 0.0, safe_cost)


func step(state: DriverState, delta: float, weapon: String, pattern: Pattern,
		_rate_hz: float, pressed: bool, held: bool, _released: bool, context: Dictionary) -> Array:
	var shots: Array = []
	state.update_hold_s(delta, pressed, held)
	state.tick_clamped_timers(delta, false)
	if pattern == null:
		return shots
	var rate_mult: float = maxf(float(context.get("rate_mult", 1.0)), 0.1)
	var managed: bool = bool(context.get("managed_commit", false))
	slot_ready = bool(context.get("slot_ready", true)) if managed else true
	var profile: WeaponFeelProfile = state.feel_profile
	var escapement: bool = state.active_mech() == WeaponFeelProfile.MECHANIC_ESCAPEMENT_SNAP and profile != null
	var mobile: bool = bool(context.get("carving", false)) or bool(context.get("airborne", false))

	if escapement and state.fault.active:
		var fres: String = state.step_fault(delta, pressed, rate_mult)
		if fres == "vent_hit":
			stamp_streak = 1
			state.cooldown = 0.0
			window_state = WINDOW_IDLE
			state.note_mech("vent_hit", 1.0)
		elif fres == "fault_done":
			stamp_streak = 0
			window_state = WINDOW_IDLE
		return shots

	var eff_win: Vector2 = window_s
	if escapement and eff_win.y > eff_win.x:
		var compress: float = minf(float(stamp_streak) * 0.015, float(profile.tempo_compress_max))
		var mob_trail: float = float(profile.mobility_window_bonus_s) if mobile else 0.0
		eff_win = Vector2(maxf(0.18, eff_win.x - compress), eff_win.y - compress + mob_trail)

	if window_state == WINDOW_WAITING or window_state == WINDOW_OPEN:
		window_t += delta * rate_mult
		if eff_win.y <= eff_win.x:
			window_state = WINDOW_IDLE
		elif window_t + EPS < eff_win.x:
			window_state = WINDOW_WAITING
		elif window_t <= eff_win.y + EPS:
			window_state = WINDOW_OPEN
		else:
			window_state = WINDOW_SPENT
			stamp_streak = 0

	if pressed:
		if window_state == WINDOW_WAITING:
			if escapement and stamp_streak >= 2 and float(profile.fault_duration_s) > 0.0:
				window_state = WINDOW_SPENT
				stamp_streak = 0
				state.start_fault("ribbon_jam", float(profile.fault_duration_s), profile.vent_window_s)
				state.note_mech("ribbon_jam", 1.0)
				return shots
			window_state = WINDOW_SPENT
			stamp_streak = 0
			if state.cooldown > 0.0:
				if state.cooldown <= BUFFER_S + EPS:
					state.latch_buffer()
				return shots
			shots.append(_make_stamp_shot(state, weapon, false, managed, rate_mult))
			return shots
		if state.cooldown <= 0.0:
			var is_paid: bool = window_state == WINDOW_OPEN
			state.clear_buffer()
			shots.append(_make_stamp_shot(state, weapon, is_paid, managed, rate_mult))
			return shots
		if state.cooldown <= BUFFER_S + EPS:
			state.latch_buffer()
		return shots
	if state.buffered and state.cooldown <= 0.0:
		state.clear_buffer()
		shots.append(_make_stamp_shot(state, weapon, false, managed, rate_mult))
	return shots


func _make_stamp_shot(state: DriverState, weapon: String, is_paid: bool,
		managed: bool, rate_mult: float) -> Dictionary:
	var safe_cost: float = maxf(cast_cost, Pattern.MIN_CAST_COST)
	var safe_refund: float = clampf(refund, 0.0, safe_cost) if is_paid else 0.0
	var next_streak: int = (stamp_streak + 1) if is_paid else 0
	var dmg_mult: float = window_mult if is_paid else 1.0
	var bonus: float = (float(next_streak) * stamp_streak_bonus) if (is_paid and stamp_streak_bonus > 0.0) else 0.0
	var cap: float = stamp_streak_cap if (is_paid and stamp_streak_bonus > 0.0) else 0.0
	var shot_kind: String = SHOT_STAMP if is_paid else SHOT_PLAIN
	var radius_mult: float = 1.0
	var knock_mult: float = 1.0
	var pierce: bool = false
	var audit_close: bool = false
	var profile: WeaponFeelProfile = state.feel_profile
	if is_paid and state.active_mech() == WeaponFeelProfile.MECHANIC_ESCAPEMENT_SNAP and profile != null:
		var fin_cap: int = int(profile.finisher_combo_count)
		if fin_cap > 0 and next_streak >= fin_cap:
			audit_close = true
			shot_kind = SHOT_AUDIT_CLOSE
			dmg_mult *= float(profile.finisher_damage_mult)
			radius_mult = float(profile.finisher_radius_mult)
			safe_refund = clampf(float(profile.finisher_refund), 0.0, safe_cost)
			knock_mult = float(profile.sweet_knock_mult)
			pierce = bool(profile.sweet_pierce)
			state.note_mech("audit_close", 1.0)
	if not managed:
		commit_stamp(state, is_paid, rate_mult)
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
