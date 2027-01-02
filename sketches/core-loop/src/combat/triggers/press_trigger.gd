extends "res://src/combat/triggers/trigger_controller.gd"

const Weapons := preload("res://src/combat/weapons.gd")

var mag: int = 0
var chamber: int = 0
var hot_rounds: int = 0
var hot_pierce: bool = false
var reloading: bool = false
var reload_t: float = 0.0
var reload_s: float = 0.0
var fan: bool = false
var last_shot_gap: float = 0.0


func trigger_id() -> String:
	return Pattern.TRIGGER_PRESS


func sync_pattern(pattern: Pattern, reset_chamber: bool = true) -> void:
	super(pattern, reset_chamber)
	mag = int(pattern.mag)
	reload_s = float(pattern.reload_s)
	fan = bool(pattern.fan)
	if reset_chamber:
		chamber = mag
		hot_rounds = 0
		hot_pierce = false
		return
	if mag <= 0:
		chamber = 0
		hot_rounds = 0
		hot_pierce = false
		reloading = false
		reload_t = 0.0
		window_state = WINDOW_IDLE
	else:
		chamber = mini(chamber, mag)
		hot_rounds = mini(hot_rounds, chamber)
		if hot_rounds <= 0:
			hot_pierce = false
		if reloading:
			_update_reload_window()


func reset() -> void:
	super()
	hot_rounds = 0
	hot_pierce = false
	reloading = false
	reload_t = 0.0
	last_shot_gap = 0.0
	chamber = mag


func reset_mech_state() -> void:
	last_shot_gap = 0.0


func is_ready() -> bool:
	return not reloading


func is_reloading() -> bool:
	return reloading


func top_up_cylinder(state: DriverState) -> bool:
	if mag <= 0:
		return false
	if reloading:
		reloading = false
		reload_t = 0.0
		window_t = 0.0
		window_state = WINDOW_IDLE
		chamber = mag
		hot_rounds = 0
		hot_pierce = false
		state.cooldown = 0.0
		return true
	if chamber < mag:
		chamber = mag
		return true
	return false


func hot_reload_cylinder(state: DriverState) -> int:
	var _topped: bool = top_up_cylinder(state)
	if mag > 0:
		chamber = mag
		hot_rounds = mag
		hot_pierce = true
	return hot_rounds


func fill_snapshot(_state: DriverState, snap: WeaponSnapshot) -> void:
	snap.chamber = chamber
	snap.mag = mag
	snap.hot = hot_rounds
	snap.hot_pierce = hot_pierce
	snap.reloading = reloading
	snap.reload = clampf(reload_t / reload_s, 0.0, 1.0) if reloading and reload_s > 0.0 else 0.0
	snap.reload_t = reload_t
	snap.reload_s = reload_s


func step(state: DriverState, delta: float, weapon: String, pattern: Pattern,
		_rate_hz: float, pressed: bool, held: bool, _released: bool, context: Dictionary) -> Array:
	var shots: Array = []
	state.update_hold_s(delta, pressed, held)
	state.tick_clamped_timers(delta, true)
	if pattern == null:
		return shots
	var rate_mult: float = maxf(float(context.get("rate_mult", 1.0)), 0.1)
	var reload_rate_mult: float = maxf(float(context.get("reload_rate_mult", 1.0)), 0.1)
	var eff_floor_s: float = floor_s / rate_mult
	var sprinting: bool = bool(context.get("sprinting", false))
	var profile: WeaponFeelProfile = state.feel_profile
	var iron_heat: bool = state.active_mech() == WeaponFeelProfile.MECHANIC_IRON_HEAT and profile != null

	if iron_heat:
		last_shot_gap += delta
		var cool_rate: float = float(profile.heat_reload_cool_per_s) if reloading else (
			float(profile.heat_cool_per_s) * (1.35 if last_shot_gap >= 0.22 else 0.45))
		if not state.fault.active:
			state.heat = maxf(0.0, state.heat - cool_rate * delta)
		if state.fault.active:
			var fres: String = state.step_fault(delta, pressed, reload_rate_mult)
			if fres == "vent_hit":
				state.heat = float(profile.vent_heat_reset)
				reloading = false
				reload_t = 0.0
				chamber = mag
				hot_rounds = mini(2, mag)
				hot_pierce = hot_rounds > 0
				state.cooldown = 0.0
				window_state = WINDOW_IDLE
				state.note_mech("vent_hit", 1.0)
			elif fres == "fault_done":
				state.heat = 0.25
				reloading = false
				reload_t = 0.0
				chamber = mag
				hot_rounds = 0
				hot_pierce = false
				state.cooldown = 0.0
				window_state = WINDOW_IDLE
			return shots

	if reloading:
		reload_t += delta * reload_rate_mult
		window_t = reload_t
		_update_reload_window()
		if pressed:
			if window_state == WINDOW_OPEN:
				reloading = false
				reload_t = 0.0
				window_t = 0.0
				window_state = WINDOW_HIT
				chamber = mag
				hot_rounds = mag
				hot_pierce = mag > 0
				state.clear_buffer()
				if iron_heat:
					state.heat = maxf(0.0, state.heat - 0.45)
					state.note_mech("vent_hit", 0.85)
				shots.append(_fire_round(state, weapon, eff_floor_s, false, rate_mult))
				return shots
			if window_state == WINDOW_WAITING:
				window_state = WINDOW_SPENT
				if iron_heat and float(profile.fumble_penalty_s) > 0.0:
					reload_t = maxf(0.0, reload_t - float(profile.fumble_penalty_s))
					state.note_mech("vent_miss", 0.5)
			elif reload_s - reload_t <= BUFFER_S * reload_rate_mult + EPS:
				state.latch_buffer()
		if reload_t + EPS >= reload_s:
			reloading = false
			reload_t = 0.0
			window_t = 0.0
			window_state = WINDOW_IDLE
			chamber = mag
			hot_rounds = 0
			hot_pierce = false
			state.cooldown = 0.0
			if state.buffered and chamber > 0:
				state.clear_buffer()
				shots.append(_fire_round(state, weapon, eff_floor_s, false, rate_mult))
		return shots

	if pressed:
		if state.cooldown <= 0.0 and _loaded():
			window_state = WINDOW_IDLE
			state.clear_buffer()
			shots.append(_fire_round(state, weapon, eff_floor_s, false, rate_mult))
			return shots
		if state.cooldown > 0.0 and state.cooldown <= BUFFER_S + EPS and _loaded():
			state.latch_buffer()
			return shots
	elif state.buffered and state.cooldown <= 0.0 and _loaded():
		window_state = WINDOW_IDLE
		state.clear_buffer()
		shots.append(_fire_round(state, weapon, eff_floor_s, false, rate_mult))
		return shots

	if (fan or sprinting) and held and not pressed and state.cooldown <= 0.0 and _loaded():
		window_state = WINDOW_IDLE
		shots.append(_fire_round(state, weapon, eff_floor_s, true, rate_mult))
	return shots


func _loaded() -> bool:
	return mag <= 0 or chamber > 0


func _fire_round(state: DriverState, weapon: String, eff_floor_s: float, is_fan: bool, rate_mult: float) -> Dictionary:
	var is_hot: bool = hot_rounds > 0
	var sixth_hot: bool = is_hot and hot_rounds == 1
	var pierce: bool = sixth_hot and hot_pierce
	if mag > 0:
		chamber = maxi(0, chamber - 1)
	if is_hot:
		hot_rounds -= 1
		if hot_rounds <= 0:
			hot_pierce = false
	var mult: float = window_mult if is_hot else 1.0
	var spread: float = 0.0
	var next_floor: float = eff_floor_s
	var kind: String = SHOT_HOT if is_hot else SHOT_PLAIN
	if is_fan:
		spread = Weapons.RIVET_FAN_SPREAD_DEG
		kind = SHOT_FAN
		if not fan:
			mult *= Weapons.RIVET_FAN_DAMAGE
			next_floor = Weapons.RIVET_FAN_FLOOR_S / rate_mult
	var in_seam: bool = false
	var profile: WeaponFeelProfile = state.feel_profile
	if state.active_mech() == WeaponFeelProfile.MECHANIC_IRON_HEAT and profile != null:
		var seam: Vector2 = profile.heat_seam_range
		if seam.y > seam.x and state.heat + EPS >= seam.x and state.heat <= seam.y + EPS:
			in_seam = true
			mult *= float(profile.heat_seam_damage_mult)
			state.note_mech("heat_seam", 0.8)
		var heat_add: float = float(profile.heat_per_finisher_shot) if is_fan else (
			float(profile.heat_per_alt_shot) if is_hot else float(profile.heat_per_shot))
		state.heat = minf(1.0, state.heat + heat_add)
		last_shot_gap = 0.0
		if state.heat >= 1.0 - EPS:
			state.heat = 1.0
			reloading = false
			reload_t = 0.0
			state.cooldown = 0.0
			state.start_fault("breech_lock", float(profile.fault_duration_s), profile.vent_window_s)
			state.note_mech("breech_lock", 1.0)
			return {"kind": kind, "weapon": weapon, "damage_mult": mult, "pierce": pierce, "spread_deg": spread,
				"hot": is_hot, "sixth_hot": sixth_hot, "fan": is_fan, "breaks_props": breaks_props, "heat_seam": in_seam}
	if mag > 0 and chamber <= 0:
		reloading = true
		reload_t = 0.0
		window_t = 0.0
		window_state = WINDOW_WAITING if window_s.y > window_s.x else WINDOW_IDLE
		state.cooldown = 0.0
	else:
		state.cooldown = next_floor
	return {"kind": kind, "weapon": weapon, "damage_mult": mult, "pierce": pierce, "spread_deg": spread,
		"hot": is_hot, "sixth_hot": sixth_hot, "fan": is_fan, "breaks_props": breaks_props, "heat_seam": in_seam}


func _update_reload_window() -> void:
	if window_state == WINDOW_SPENT or window_state == WINDOW_HIT:
		return
	if window_s.y <= window_s.x:
		window_state = WINDOW_IDLE
		return
	if reload_t < window_s.x:
		window_state = WINDOW_WAITING
	elif reload_t <= window_s.y:
		window_state = WINDOW_OPEN
	else:
		window_state = WINDOW_SPENT
