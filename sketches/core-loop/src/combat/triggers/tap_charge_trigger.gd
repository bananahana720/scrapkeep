extends "res://src/combat/triggers/trigger_controller.gd"

const Weapons := preload("res://src/combat/weapons.gd")

var charge_s: float = 0.0
var charge_min: float = 0.0
var tap_threshold_s: float = 0.0
var spark_count: int = 1
var charge_bolt_mult: float = 0.0
var charge_pulses: int = 1
var charge_pulse_span_s: float = 0.0
var charge_pierce: int = 0
var charge_no_chain: bool = false

var charge: float = 0.0
var charging: bool = false
var charge_armed: bool = false
var pending_pulses: Array[Dictionary] = []
var instant_charge_left: float = 0.0
var overcharge_t: float = 0.0
var overcharge_state: String = "idle"
var primed_stacks: int = 0
var primed_decay_t: float = 0.0


func trigger_id() -> String:
	return Pattern.TRIGGER_TAP_CHARGE


func sync_pattern(pattern: Pattern, reset_chamber: bool = true) -> void:
	super(pattern, reset_chamber)
	charge_s = float(pattern.charge_s)
	charge_min = float(pattern.charge_min)
	tap_threshold_s = float(pattern.tap_threshold_s)
	spark_count = clampi(int(pattern.spark_count), 1, Pattern.MAX_VOLLEY)
	charge_bolt_mult = float(pattern.charge_bolt_mult)
	charge_pulses = clampi(int(pattern.charge_pulses), 1, Pattern.MAX_CHARGE_PULSES)
	charge_pulse_span_s = float(pattern.charge_pulse_span_s)
	charge_pierce = clampi(int(pattern.charge_pierce), 0, Pattern.MAX_PIERCE)
	charge_no_chain = bool(pattern.charge_no_chain)


func reset() -> void:
	super()
	charge = 0.0
	charging = false
	charge_armed = false
	instant_charge_left = 0.0
	pending_pulses.clear()
	reset_mech_state()


func reset_mech_state() -> void:
	overcharge_t = 0.0
	overcharge_state = "idle"
	primed_stacks = 0
	primed_decay_t = 0.0


func interrupt(reason: String) -> void:
	super(reason)
	if reason == INTERRUPT_ULTIMATE:
		charge = 0.0
		charging = false
		charge_armed = false
		instant_charge_left = 0.0
		pending_pulses.clear()
		overcharge_t = 0.0
		overcharge_state = "idle"
	elif reason == INTERRUPT_MOUNT:
		charge = 0.0
		charging = false
		charge_armed = false
		pending_pulses.clear()
		overcharge_t = 0.0
		overcharge_state = "idle"


func charge_fraction() -> float:
	return clampf(charge, 0.0, 1.0)


func arm_instant_max_charge(duration_s: float) -> void:
	instant_charge_left = maxf(instant_charge_left, maxf(duration_s, 0.0))
	if charge_armed:
		charging = true
		charge = 1.0


func set_held_charge(level: float) -> void:
	charge_armed = false
	charging = level > 0.0
	charge = clampf(level, 0.0, 1.0)


func fill_snapshot(state: DriverState, snap: WeaponSnapshot) -> void:
	snap.charge = charge
	snap.charging = charging
	snap.charge_armed = charge_armed
	snap.instant_charge = instant_charge_left > 0.0
	snap.instant_charge_left = instant_charge_left
	snap.pending_pulses = pending_pulses.size()
	snap.overcharge_state = overcharge_state
	snap.primed_stacks = primed_stacks
	var profile: WeaponFeelProfile = state.feel_profile
	var mech: String = state.active_mech()
	if mech == WeaponFeelProfile.MECHANIC_COIL_PEAK and profile != null:
		snap.primed_max = int(profile.finisher_combo_count)
		if charge >= 1.0 - EPS:
			var total_span: float = maxf(float(profile.sweet_window_s.y) + float(profile.overcook_span_s), 0.01)
			snap.overcharge = clampf(overcharge_t / total_span, 0.0, 1.0)


func step(state: DriverState, delta: float, weapon: String, pattern: Pattern,
		_rate_hz: float, pressed: bool, held: bool, released: bool, context: Dictionary) -> Array:
	var shots: Array = []
	if not pending_pulses.is_empty():
		var remaining: Array[Dictionary] = []
		for entry: Dictionary in pending_pulses:
			var left: float = float(entry["delay"]) - delta
			if left <= EPS:
				var out: Dictionary = entry["shot"] as Dictionary
				out["weapon"] = weapon
				shots.append(out)
			else:
				entry["delay"] = left
				remaining.append(entry)
		pending_pulses = remaining
	state.tick_clamped_timers(delta, true)
	if instant_charge_left > 0.0:
		instant_charge_left = maxf(0.0, instant_charge_left - delta)
	if pattern == null:
		return shots
	var rate_mult: float = maxf(float(context.get("rate_mult", 1.0)), 0.1)
	var eff_floor_s: float = floor_s / rate_mult
	var charge_rate: float = maxf(float(context.get("charge_rate", 1.0)), 0.1)
	var profile: WeaponFeelProfile = state.feel_profile
	var coil_peak: bool = state.active_mech() == WeaponFeelProfile.MECHANIC_COIL_PEAK and profile != null
	var mounted: bool = bool(context.get("mounted", weapon == Weapons.PYLON_TURRET))
	var fired_spark: bool = false

	if coil_peak:
		if not charging:
			state.heat = maxf(0.0, state.heat - float(profile.heat_cool_per_s) * delta)
		if primed_stacks > 0 and not charging:
			primed_decay_t = maxf(0.0, primed_decay_t - delta)
			if primed_decay_t <= EPS:
				primed_stacks = 0
		if state.fault.active:
			var fres: String = state.step_fault(delta, pressed, rate_mult)
			if fres == "vent_hit":
				state.heat = 0.0
				primed_stacks = 1
				primed_decay_t = 1.6
				state.cooldown = 0.0
				state.recover_s = 0.0
				overcharge_state = "idle"
				state.note_mech("vent_hit", 1.0)
			elif fres == "fault_done":
				state.heat = 0.0
				primed_stacks = 0
				overcharge_state = "idle"
			return shots

	var ready_now: bool = state.cooldown <= 0.0 and state.recover_s <= 0.0
	if (pressed or state.buffered) and ready_now:
		if instant_charge_left > 0.0 and weapon == Weapons.ARC_CASTER:
			instant_charge_left = 0.0
			_emit_charged_shot(state, weapon, 1.0, true, shots, "peak" if coil_peak else "normal")
			state.cooldown = eff_floor_s
			state.recover_s = recover_cfg_s
			state.clear_buffer()
			charge_armed = false
			charging = false
			charge = 0.0
			state.hold_s = 0.0
			overcharge_t = 0.0
			overcharge_state = "idle"
			primed_stacks = 0
			return shots
		shots.append({"kind": SHOT_SPARK, "weapon": weapon, "damage_mult": 1.0,
			"spark_count": spark_count, "pierce": false, "spread_deg": 0.0, "breaks_props": breaks_props})
		if coil_peak:
			var max_prime: int = maxi(int(profile.finisher_combo_count), 1)
			primed_stacks = mini(primed_stacks + 1, max_prime)
			primed_decay_t = 1.6
			state.heat = minf(0.85, state.heat + float(profile.heat_per_shot))
		state.cooldown = eff_floor_s
		state.clear_buffer()
		charge_armed = held
		state.hold_s = 0.0
		charging = false
		charge = 0.0
		overcharge_t = 0.0
		overcharge_state = "idle"
		fired_spark = true
	elif pressed:
		var wait_s: float = maxf(state.cooldown, state.recover_s)
		if wait_s <= BUFFER_S + EPS:
			state.latch_buffer()

	if charge_armed:
		if held and not released:
			if not fired_spark:
				state.hold_s += delta
				if state.hold_s > tap_threshold_s:
					var fill_dt: float = minf(delta, state.hold_s - tap_threshold_s)
					charging = true
					var eff_rate: float = charge_rate
					if coil_peak and primed_stacks > 0:
						eff_rate = minf(float(profile.max_effective_charge_rate),
							charge_rate * (1.0 + float(primed_stacks) * float(profile.prime_charge_bonus)))
					var was_full: bool = charge >= 1.0 - EPS
					var overflow_dt: float = 0.0
					if charge_s > 0.0:
						var need: float = (1.0 - charge) * charge_s / maxf(eff_rate, 0.01)
						if fill_dt > need:
							charge = 1.0
							overflow_dt = fill_dt - need
						else:
							charge = minf(1.0, charge + (fill_dt * eff_rate) / charge_s)
					else:
						charge = 1.0
						overflow_dt = fill_dt
					if coil_peak and charge >= 1.0 - EPS:
						overcharge_t += overflow_dt if not was_full else delta
						var peak_end: float = float(profile.sweet_window_s.y) + (float(profile.mounted_window_bonus_s) if mounted else 0.0)
						var cook_end: float = peak_end + float(profile.overcook_span_s)
						if overcharge_t <= peak_end + EPS:
							if overcharge_state != "peak":
								overcharge_state = "peak"
								state.note_mech("coil_peak_open", 0.9)
						elif overcharge_t <= cook_end + EPS:
							overcharge_state = "cook"
						else:
							overcharge_state = "blowback"
							_emit_charged_shot(state, weapon, 1.0, false, shots, "blowback")
							charge_armed = false
							charging = false
							charge = 0.0
							state.hold_s = 0.0
							overcharge_t = 0.0
							primed_stacks = 0
							state.heat = 1.0
							state.start_fault("coil_purge", float(profile.fault_duration_s), profile.vent_window_s)
							state.note_mech("coil_blowback", 1.0)
		else:
			if charging and charge >= charge_min:
				var was_instant: bool = instant_charge_left > 0.0 and weapon == Weapons.ARC_CASTER
				var release_charge: float = 1.0 if was_instant else charge
				if was_instant:
					instant_charge_left = 0.0
				var mode_tag: String = "normal"
				if coil_peak:
					if overcharge_state == "peak" or was_instant:
						mode_tag = "peak"
						state.heat = maxf(0.0, state.heat - 0.25)
						state.note_mech("coil_overcharge", 1.0)
					elif overcharge_state == "cook":
						mode_tag = "cook"
					primed_stacks = 0
				_emit_charged_shot(state, weapon, release_charge, was_instant, shots, mode_tag)
				state.recover_s = recover_cfg_s
			charge_armed = false
			charging = false
			charge = 0.0
			state.hold_s = 0.0
			overcharge_t = 0.0
			overcharge_state = "idle"
	elif not held:
		state.hold_s = 0.0
		overcharge_t = 0.0
		overcharge_state = "idle"
	return shots


func _emit_charged_shot(state: DriverState, weapon: String, charge_value: float, instant: bool,
		shots: Array, mode_tag: String = "normal") -> void:
	var base_mult: float = charge_bolt_mult if charge_bolt_mult > 0.0 else Weapons.charge_bolt_mult(weapon)
	var pulses: int = maxi(charge_pulses, 1)
	var pulse_mult: float = (base_mult * charge_value) / float(pulses)
	var shot_kind: String = SHOT_CHARGED
	var pierce_flag: bool = charge_pierce > 0
	var pierce_pass: int = charge_pierce
	var no_chain: bool = charge_no_chain
	var breaks: bool = breaks_props
	var spread: float = 0.0
	var chain_bonus: int = 0
	var chain_range_bonus: float = 0.0
	var knock_mult: float = 1.0
	var skilled: bool = false
	var profile: WeaponFeelProfile = state.feel_profile
	if mode_tag == "peak" and profile != null:
		shot_kind = SHOT_OVERCHARGE
		pulse_mult *= float(profile.sweet_damage_mult)
		pierce_flag = pierce_flag or bool(profile.sweet_pierce)
		pierce_pass = maxi(pierce_pass, 1 if bool(profile.sweet_pierce) else 0)
		breaks = breaks or bool(profile.sweet_breaks_props)
		chain_bonus = int(profile.sweet_chain_bonus)
		chain_range_bonus = float(profile.sweet_chain_range_bonus)
		knock_mult = float(profile.sweet_knock_mult)
		skilled = true
	elif mode_tag == "cook" and profile != null:
		pulse_mult *= 0.88
	elif mode_tag == "blowback" and profile != null:
		shot_kind = SHOT_MISFIRE
		pulse_mult = base_mult * float(profile.misfire_damage_mult)
		pulses = 1
		pierce_flag = false
		pierce_pass = 0
		no_chain = true
	var charged_shot: Dictionary = {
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
		var span: float = maxf(charge_pulse_span_s, 0.0)
		var step_s: float = span / float(pulses - 1)
		var cap: int = Pattern.MAX_CHARGE_PULSES * 2
		for k: int in range(1, pulses):
			if pending_pulses.size() >= cap:
				break
			pending_pulses.append({"delay": step_s * float(k), "shot": charged_shot.duplicate()})
