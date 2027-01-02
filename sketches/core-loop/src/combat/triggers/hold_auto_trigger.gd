extends "res://src/combat/triggers/trigger_controller.gd"

var combo_count: int = 0


func trigger_id() -> String:
	return Pattern.TRIGGER_HOLD_AUTO


func reset() -> void:
	super()
	combo_count = 0


func reset_mech_state() -> void:
	combo_count = 0


func fill_snapshot(_state: DriverState, snap: WeaponSnapshot) -> void:
	snap.combo_count = combo_count


func step(state: DriverState, delta: float, weapon: String, pattern: Pattern,
		rate_hz: float, pressed: bool, held: bool, _released: bool, context: Dictionary) -> Array:
	var shots: Array = []
	var mech: String = state.active_mech()
	var profile: WeaponFeelProfile = state.feel_profile
	if mech != WeaponFeelProfile.MECHANIC_PHASE_SNAP or profile == null:
		state.update_hold_s(delta, pressed, held)
		state.cooldown -= delta
		if state.recover_s > 0.0:
			state.recover_s = maxf(0.0, state.recover_s - delta)
		if rate_hz > 0.0:
			if held and state.cooldown <= 0.0 and pattern != null:
				shots.append({"kind": SHOT_PLAIN, "weapon": weapon, "damage_mult": 1.0, "pierce": false, "spread_deg": 0.0})
				state.cooldown += 1.0 / rate_hz
		elif pressed and state.cooldown <= 0.0 and pattern != null:
			shots.append({"kind": SHOT_PRESS, "weapon": weapon, "damage_mult": 1.0, "pierce": false, "spread_deg": 0.0})
		if not held:
			state.cooldown = maxf(state.cooldown, 0.0)
		return shots

	state.update_hold_s(delta, pressed, held)
	state.tick_clamped_timers(delta, true)
	if pattern == null:
		return shots

	var rate_mult: float = maxf(float(context.get("rate_mult", 1.0)), 0.1)
	var mobile: bool = bool(context.get("airborne", false)) or bool(context.get("carving", false))
	if state.fault.active:
		var fres: String = state.step_fault(delta, pressed, rate_mult)
		if fres == "vent_hit":
			state.heat = float(profile.vent_heat_reset)
			combo_count = 1
			state.cooldown = 0.0
			state.rhythm_state = WINDOW_IDLE
			state.note_mech("vent_hit", 1.0)
		elif fres == "fault_done":
			state.heat = 0.0
			combo_count = 0
			state.rhythm_state = WINDOW_IDLE
		return shots

	var base_win: Vector2 = profile.sweet_window_s
	var bonus_half: float = float(profile.mobility_window_bonus_s) * 0.5 if mobile else 0.0
	var eff_win := Vector2(maxf(0.08, base_win.x - bonus_half), base_win.y + bonus_half)
	var sweep_s: float = maxf(float(profile.cycle_window_s.y), eff_win.y + 0.04)

	if state.rhythm_state == WINDOW_WAITING or state.rhythm_state == WINDOW_OPEN \
			or state.rhythm_state == WINDOW_SPENT or state.rhythm_state == WINDOW_HIT:
		state.rhythm_t += delta
		state.rhythm_s = sweep_s
		state.rhythm_range = eff_win
		if state.rhythm_state == WINDOW_WAITING or state.rhythm_state == WINDOW_OPEN:
			if state.rhythm_t + EPS < eff_win.x:
				state.rhythm_state = WINDOW_WAITING
			elif state.rhythm_t <= eff_win.y + EPS:
				if state.rhythm_state != WINDOW_OPEN:
					state.rhythm_state = WINDOW_OPEN
					state.note_mech("phase_open", 0.75)
			else:
				state.rhythm_state = WINDOW_SPENT
				combo_count = 0
		if state.rhythm_t >= sweep_s - EPS:
			state.rhythm_state = WINDOW_IDLE
			state.rhythm_t = 0.0
			if not held:
				combo_count = 0

	if not held:
		state.heat = maxf(0.0, state.heat - float(profile.heat_cool_per_s) * delta)

	if pressed:
		if state.rhythm_state == WINDOW_OPEN:
			combo_count += 1
			state.heat = 0.0
			state.clear_buffer()
			var fin_cap: int = maxi(int(profile.finisher_combo_count), 2)
			var is_short: bool = combo_count >= fin_cap
			var shot_kind: String = SHOT_SHORT_CIRCUIT if is_short else SHOT_PHASE_SNAP
			var dmg_mult: float = float(profile.finisher_damage_mult) if is_short else float(profile.sweet_damage_mult)
			var chain_b: int = (int(profile.sweet_chain_bonus) + 1) if is_short else int(profile.sweet_chain_bonus)
			var chain_r: float = (float(profile.sweet_chain_range_bonus) + 1.5) if is_short else float(profile.sweet_chain_range_bonus)
			var knock_m: float = 1.35 if is_short else float(profile.sweet_knock_mult)
			var combo_now: int = combo_count
			if is_short:
				combo_count = 0
				state.note_mech("short_circuit", 1.0)
			else:
				state.note_mech("phase_snap", 0.9)
			state.start_rhythm(sweep_s, eff_win)
			state.cooldown = (1.0 / rate_hz) * 0.85 if rate_hz > 0.0 else 0.20
			shots.append({
				"kind": shot_kind, "weapon": weapon, "damage_mult": dmg_mult,
				"pierce": is_short, "pierce_pass": 1 if is_short else 0,
				"chain_bonus": chain_b, "chain_range_bonus": chain_r,
				"knock_mult": knock_m, "spread_deg": 0.0,
				"breaks_props": is_short, "phase_snap": true,
				"short_circuit": is_short, "overclock_skilled": true, "combo": combo_now,
			})
			return shots
		if state.rhythm_state == WINDOW_WAITING and state.cooldown > 0.0:
			state.rhythm_state = WINDOW_SPENT
			combo_count = 0
			state.note_mech("vent_miss", 0.4)

	if rate_hz > 0.0 and (held or pressed) and state.cooldown <= 0.0:
		shots.append({
			"kind": SHOT_PLAIN, "weapon": weapon, "damage_mult": 1.0,
			"pierce": false, "spread_deg": 0.0, "drift": state.heat,
		})
		state.cooldown = 1.0 / rate_hz
		var drift_add: float = float(profile.heat_per_alt_shot) if mobile else float(profile.heat_per_shot)
		state.heat = minf(1.0, state.heat + drift_add)
		if state.rhythm_state == WINDOW_IDLE or state.rhythm_state == WINDOW_HIT or state.rhythm_state == WINDOW_SPENT:
			state.start_rhythm(sweep_s, eff_win)
		if state.heat >= 1.0 - EPS:
			state.heat = 1.0
			combo_count = 0
			state.rhythm_state = WINDOW_IDLE
			state.rhythm_t = 0.0
			state.start_fault("lead_whip", float(profile.fault_duration_s), profile.vent_window_s)
			state.note_mech("lead_whip", 1.0)
	return shots
