extends "res://src/combat/triggers/trigger_controller.gd"

const Weapons := preload("res://src/combat/weapons.gd")

var lock_rail_damage: float = 0.0
var lock_barrage_damage: float = 0.0
var lock_pulse_reach: float = 0.0
var lock_rail_reach: float = 0.0
var lock_pulse_width_mult: float = 1.0
var lock_rail_width_mult: float = 1.0
var lock_barrage_width_mult: float = 1.0
var lock_rail_breaks_props: bool = false

var lane_painted: bool = false
var breech_primed: bool = false


func trigger_id() -> String:
	return Pattern.TRIGGER_LOCK


func sync_pattern(pattern: Pattern, reset_chamber: bool = true) -> void:
	super(pattern, reset_chamber)
	lock_rail_damage = float(pattern.lock_rail_damage)
	lock_barrage_damage = float(pattern.lock_barrage_damage)
	lock_pulse_reach = float(pattern.lock_pulse_reach)
	lock_rail_reach = float(pattern.lock_rail_reach)
	lock_pulse_width_mult = float(pattern.lock_pulse_width_mult)
	lock_rail_width_mult = float(pattern.lock_rail_width_mult)
	lock_barrage_width_mult = float(pattern.lock_barrage_width_mult)
	lock_rail_breaks_props = bool(pattern.lock_rail_breaks_props)


func reset() -> void:
	super()
	lane_painted = false
	reset_mech_state()


func reset_mech_state() -> void:
	breech_primed = false


func interrupt(reason: String) -> void:
	super(reason)
	if reason == INTERRUPT_ULTIMATE:
		lane_painted = false


func is_ready() -> bool:
	return not lane_painted


func fill_snapshot(state: DriverState, snap: WeaponSnapshot) -> void:
	snap.painted = lane_painted
	snap.lock_stage = _lock_stage_for(state, state.hold_s) if lane_painted else "idle"
	snap.lock_bracket = _lock_bracket_gap(state) if lane_painted else 1.0
	snap.breech_primed = breech_primed


func step(state: DriverState, delta: float, weapon: String, pattern: Pattern,
		_rate_hz: float, pressed: bool, held: bool, released: bool, context: Dictionary) -> Array:
	var shots: Array = []
	state.tick_clamped_timers(delta, true)
	if pattern == null:
		return shots
	var rate_mult: float = maxf(float(context.get("rate_mult", 1.0)), 0.1)
	var recover_s: float = recover_cfg_s / rate_mult
	var recoil_airborne: bool = bool(context.get("recoil_airborne", false))
	var airborne: bool = recoil_airborne or bool(context.get("airborne", false))
	var profile: WeaponFeelProfile = state.feel_profile
	var breech_cycle: bool = state.active_mech() == WeaponFeelProfile.MECHANIC_BREECH_CYCLE and profile != null

	if breech_cycle:
		if not state.fault.active and not lane_painted:
			var cool: float = float(profile.heat_reload_cool_per_s) if (airborne or state.recover_s > 0.0) else float(profile.heat_cool_per_s)
			state.heat = maxf(0.0, state.heat - cool * delta)
		if state.fault.active:
			var fres: String = state.step_fault(delta, pressed, rate_mult)
			if fres == "vent_hit":
				state.heat = float(profile.vent_heat_reset)
				breech_primed = true
				state.recover_s = 0.0
				state.rhythm_state = WINDOW_IDLE
				state.note_mech("vent_hit", 1.0)
			elif fres == "fault_done":
				state.heat = 0.35
				breech_primed = false
				state.rhythm_state = WINDOW_IDLE
			return shots
		if not lane_painted and state.recover_s > 0.0 \
				and (state.rhythm_state == WINDOW_WAITING or state.rhythm_state == WINDOW_OPEN):
			var rres: String = state.step_rhythm_notch(delta, pressed, rate_mult)
			if rres == "hit":
				state.recover_s = maxf(0.0, state.recover_s - float(profile.cycle_recover_trim_s))
				state.heat = maxf(0.0, state.heat - 0.35)
				breech_primed = true
				state.note_mech("breech_cycle", 1.0)
				return shots
			if rres == "miss":
				return shots
		elif state.recover_s <= 0.0 and state.rhythm_state != WINDOW_IDLE:
			state.clear_rhythm()

	if not lane_painted:
		if state.recover_s <= 0.0 and window_state == WINDOW_HIT:
			window_state = WINDOW_IDLE
		if (pressed or state.buffered) and state.recover_s <= 0.0:
			state.clear_buffer()
			lane_painted = true
			state.hold_s = 0.0
			window_t = 0.0
			var eff_win: Vector2 = _effective_lock_window(state)
			window_state = WINDOW_WAITING if eff_win.y > eff_win.x else WINDOW_IDLE
			if not held or released:
				shots.append(_release_lock(state, weapon, pattern, recover_s, recoil_airborne, airborne))
			return shots
		if pressed and state.recover_s > 0.0 and state.recover_s <= BUFFER_S + EPS:
			state.latch_buffer()
		return shots

	if held and not released:
		state.hold_s += delta
		window_t = state.hold_s
		var eff_win: Vector2 = _effective_lock_window(state)
		if eff_win.y <= eff_win.x:
			window_state = WINDOW_IDLE
		elif state.hold_s + EPS < eff_win.x:
			window_state = WINDOW_WAITING
		elif state.hold_s <= eff_win.y + EPS:
			window_state = WINDOW_OPEN
		else:
			window_state = WINDOW_SPENT
		return shots

	shots.append(_release_lock(state, weapon, pattern, recover_s, recoil_airborne, airborne))
	return shots


func _effective_lock_window(state: DriverState) -> Vector2:
	if state.active_mech() == WeaponFeelProfile.MECHANIC_BREECH_CYCLE and breech_primed and window_s.y > window_s.x:
		return Vector2(maxf(0.18, window_s.x - 0.02), window_s.y + 0.03)
	return window_s


func _lock_stage_for(state: DriverState, hold_s: float) -> String:
	var win: Vector2 = _effective_lock_window(state)
	if win.y <= win.x:
		return SHOT_PULSE
	if hold_s + EPS < win.x:
		return SHOT_PULSE
	if hold_s <= win.y + EPS:
		return SHOT_RAIL
	return SHOT_BARRAGE


func _lock_bracket_gap(state: DriverState) -> float:
	var win: Vector2 = _effective_lock_window(state)
	if win.y <= win.x:
		return 1.0
	if state.hold_s + EPS < win.x:
		return clampf(1.0 - state.hold_s / maxf(win.x, 0.001), 0.0, 1.0)
	if state.hold_s <= win.y + EPS:
		return 0.0
	return clampf((state.hold_s - win.y) / 0.16, 0.25, 1.0)


func _release_lock(state: DriverState, weapon: String, pattern: Pattern, recover_s: float,
		recoil_airborne: bool = false, airborne: bool = false) -> Dictionary:
	var stage: String = _lock_stage_for(state, state.hold_s)
	var pulse_dmg: float = maxf(float(pattern.damage), 0.001)
	var rail_dmg: float = lock_rail_damage if lock_rail_damage > 0.0 else pulse_dmg
	var barrage_dmg: float = lock_barrage_damage if lock_barrage_damage > 0.0 else pulse_dmg
	var pulse_reach: float = lock_pulse_reach if lock_pulse_reach > 0.0 else float(pattern.range_m)
	var rail_reach: float = lock_rail_reach if lock_rail_reach > 0.0 else float(pattern.range_m)
	var barrage_reach: float = float(pattern.range_m)
	var dmg: float = pulse_dmg
	var reach: float = pulse_reach
	var width_mult: float = lock_pulse_width_mult
	var knock_mult: float = 1.0
	var pierce: bool = false
	var breaks: bool = false
	var air_lock_overpen: bool = false
	var in_seam: bool = false
	var profile: WeaponFeelProfile = state.feel_profile
	var breech_cycle: bool = state.active_mech() == WeaponFeelProfile.MECHANIC_BREECH_CYCLE and profile != null
	if breech_cycle:
		var seam: Vector2 = profile.heat_seam_range
		in_seam = seam.y > seam.x and state.heat + EPS >= seam.x and state.heat <= seam.y + EPS
	if stage == SHOT_RAIL:
		dmg = rail_dmg
		reach = rail_reach
		width_mult = lock_rail_width_mult
		pierce = true
		breaks = lock_rail_breaks_props
		if recoil_airborne and weapon == Weapons.CANNON_LANE:
			width_mult *= Weapons.CANNON_AIR_RAIL_WIDTH_MULT
			breaks = true
			air_lock_overpen = true
		if in_seam:
			width_mult *= float(profile.heat_seam_width_mult)
			breaks = true
			state.note_mech("heat_seam", 0.85)
	elif stage == SHOT_BARRAGE:
		dmg = barrage_dmg
		reach = barrage_reach
		width_mult = lock_barrage_width_mult
		if in_seam:
			knock_mult = float(profile.sweet_knock_mult)
			state.note_mech("heat_seam", 0.85)
	var was_primed: bool = breech_primed
	breech_primed = false
	lane_painted = false
	state.hold_s = 0.0
	window_t = 0.0
	window_state = WINDOW_HIT if stage == SHOT_RAIL else WINDOW_IDLE
	state.recover_s = recover_s
	if breech_cycle:
		var heat_add: float = float(profile.heat_per_shot)
		if stage == SHOT_RAIL:
			heat_add = float(profile.heat_per_alt_shot) * (0.5 if airborne else 1.0)
		elif stage == SHOT_BARRAGE:
			heat_add = float(profile.heat_per_finisher_shot)
		state.heat = minf(1.0, state.heat + heat_add)
		if state.heat >= 1.0 - EPS:
			state.heat = 1.0
			state.rhythm_state = WINDOW_IDLE
			state.start_fault("thermal_lock", float(profile.fault_duration_s), profile.vent_window_s)
			state.note_mech("thermal_lock", 1.0)
		elif (stage == SHOT_RAIL or stage == SHOT_BARRAGE) and profile.cycle_window_s.y > profile.cycle_window_s.x:
			state.start_rhythm(recover_cfg_s, profile.cycle_window_s)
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
		"breaks_props": breaks,
		"heat_seam": in_seam,
		"breech_primed": was_primed,
		"spread_deg": 0.0,
	}
