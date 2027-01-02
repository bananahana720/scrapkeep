extends "res://src/combat/triggers/trigger_controller.gd"

const Weapons := preload("res://src/combat/weapons.gd")

var beat_floors_s: Array = []
var beat_window_s: float = 0.0
var beat_mults: Array = []
var beat_speed_mult: float = 0.0
var beat_knock_mult: float = 1.0
var beat_range_mult: float = 1.0
var pierce_every: int = 0
var beat_breaks_props: bool = false

var beat: int = 0
var beat_t: float = 0.0
var hit_seq: int = 0
var piston_latched: bool = false
var return_pressurized: bool = false


func trigger_id() -> String:
	return Pattern.TRIGGER_BEATS


func sync_pattern(pattern: Pattern, reset_chamber: bool = true) -> void:
	super(pattern, reset_chamber)
	beat_floors_s = pattern.beat_floors_s.duplicate()
	beat_window_s = float(pattern.beat_window_s)
	beat_mults = pattern.beat_mults.duplicate()
	beat_speed_mult = float(pattern.beat_speed_mult)
	beat_knock_mult = float(pattern.beat_knock_mult)
	beat_range_mult = float(pattern.beat_range_mult)
	pierce_every = clampi(int(pattern.pierce_every), 0, Pattern.MAX_PIERCE_EVERY)
	beat_breaks_props = bool(pattern.beat_breaks_props)


func reset() -> void:
	super()
	beat = 0
	beat_t = 0.0
	hit_seq = 0
	reset_mech_state()


func reset_mech_state() -> void:
	piston_latched = false
	return_pressurized = false


func interrupt(reason: String) -> void:
	super(reason)
	if reason == INTERRUPT_ULTIMATE:
		beat = 0
		beat_t = 0.0
		piston_latched = false


func fill_snapshot(_state: DriverState, snap: WeaponSnapshot) -> void:
	snap.beat = beat
	snap.hit_seq = hit_seq
	snap.piston_latched = piston_latched
	snap.return_pressurized = return_pressurized


func step(state: DriverState, delta: float, weapon: String, pattern: Pattern,
		_rate_hz: float, pressed: bool, held: bool, _released: bool, context: Dictionary) -> Array:
	var shots: Array = []
	state.update_hold_s(delta, pressed, held)
	state.tick_clamped_timers(delta, true)
	if pattern == null:
		return shots
	var rate_mult: float = maxf(float(context.get("rate_mult", 1.0)), 0.1)
	var planar_speed: float = clampf(float(context.get("planar_speed", 0.0)), 0.0, Weapons.BEAT_SPEED_CAP)
	var carving: bool = bool(context.get("carving", false))
	var profile: WeaponFeelProfile = state.feel_profile
	var piston_latch: bool = state.active_mech() == WeaponFeelProfile.MECHANIC_PISTON_LATCH and profile != null
	var floor1: float = _beat_floor(0, rate_mult)
	var floor2: float = _beat_floor(1, rate_mult)
	var recover: float = recover_cfg_s / rate_mult

	if piston_latch and beat == 0 and state.recover_s > 0.0 \
			and (state.rhythm_state == WINDOW_WAITING or state.rhythm_state == WINDOW_OPEN):
		var rres: String = state.step_rhythm_notch(delta, pressed, rate_mult)
		if rres == "hit":
			return_pressurized = true
			state.recover_s = minf(state.recover_s, 0.06)
			state.note_mech("return_vent", 1.0)
			return shots
		if rres == "miss":
			return shots
	elif state.recover_s <= 0.0 and state.rhythm_state != WINDOW_IDLE:
		state.clear_rhythm()

	if beat == 1:
		beat_t += delta
		if beat_window_s > 0.0 and beat_t > beat_window_s + EPS:
			beat = 0
			beat_t = 0.0
			piston_latched = false

	if beat == 2:
		window_t += delta * rate_mult
		var b3_win: Vector2 = window_s
		if piston_latch and piston_latched and b3_win.y > b3_win.x:
			b3_win = Vector2(maxf(0.12, b3_win.x - 0.03), b3_win.y + 0.03)
		if window_state != WINDOW_SPENT and window_state != WINDOW_HIT:
			if b3_win.y <= b3_win.x:
				window_state = WINDOW_IDLE
			elif window_t < b3_win.x:
				window_state = WINDOW_WAITING
			elif window_t <= b3_win.y + EPS:
				window_state = WINDOW_OPEN
			else:
				window_state = WINDOW_SPENT
		if pressed:
			if window_state == WINDOW_OPEN:
				var mult: float = _beat_mult(2) + beat_speed_mult * planar_speed
				var p3: bool = _next_hit_pierces()
				var was_latched: bool = piston_latch and piston_latched
				var k_mult: float = float(profile.sweet_knock_mult) if was_latched else beat_knock_mult
				var r_mult: float = maxf(beat_range_mult, float(profile.sweet_radius_mult)) if was_latched else beat_range_mult
				var b3_pierce: bool = p3 or (was_latched and bool(profile.sweet_pierce))
				var b3_breaks: bool = breaks_props or beat_breaks_props or (was_latched and bool(profile.sweet_breaks_props))
				beat = 0
				beat_t = 0.0
				state.cooldown = 0.0
				state.recover_s = recover
				window_state = WINDOW_HIT
				window_t = 0.0
				piston_latched = false
				state.clear_buffer()
				if piston_latch and profile.cycle_window_s.y > profile.cycle_window_s.x:
					state.start_rhythm(recover_cfg_s, profile.cycle_window_s)
				shots.append({
					"kind": SHOT_BEAT_3, "weapon": weapon, "beat": 3,
					"damage_mult": mult, "knock_mult": k_mult, "range_mult": r_mult,
					"pierce": b3_pierce, "pierce_pass": 1 if b3_pierce else 0,
					"breaks_props": b3_breaks, "spread_deg": 0.0,
					"piston_latched": was_latched, "overclock_skilled": true,
				})
				return shots
			if window_state == WINDOW_WAITING:
				window_state = WINDOW_SPENT
				if piston_latch:
					piston_latched = false
					state.cooldown = maxf(state.cooldown, float(profile.fumble_penalty_s))
					state.note_mech("vent_miss", 0.5)
			elif state.cooldown > 0.0 and state.cooldown <= BUFFER_S + EPS:
				state.latch_buffer()
		var window_active: bool = window_state == WINDOW_WAITING or window_state == WINDOW_OPEN
		if state.cooldown <= 0.0 and not window_active:
			beat = 0
			beat_t = 0.0
			window_t = 0.0
			window_state = WINDOW_IDLE
			piston_latched = false
			if pressed or state.buffered:
				shots.append(_fire_beat_1(state, weapon, floor1, piston_latch))
		return shots

	if beat == 0 and state.cooldown <= 0.0 and state.recover_s <= 0.0:
		if window_state == WINDOW_HIT or window_state == WINDOW_SPENT:
			window_state = WINDOW_IDLE
	var ready_now: bool = state.cooldown <= 0.0 and state.recover_s <= 0.0
	if (pressed or state.buffered) and ready_now:
		state.clear_buffer()
		if beat == 1:
			var p2: bool = _next_hit_pierces()
			var latched: bool = false
			if piston_latch:
				var latch_span: float = float(profile.sweet_window_s.y) + (
					float(profile.mobility_window_bonus_s) if (carving or planar_speed >= 14.0) else 0.0)
				if latch_span > 0.0 and beat_t <= floor1 + latch_span + EPS:
					latched = true
					state.note_mech("piston_latch", 0.85)
			piston_latched = latched
			beat = 2
			beat_t = 0.0
			state.cooldown = floor2
			window_t = 0.0
			window_state = WINDOW_WAITING if window_s.y > window_s.x else WINDOW_IDLE
			var b2_mult: float = _beat_mult(1) * (float(profile.sweet_damage_mult) if latched else 1.0)
			shots.append({
				"kind": SHOT_BEAT_2, "weapon": weapon, "beat": 2,
				"damage_mult": b2_mult, "knock_mult": 1.25 if latched else 1.0,
				"range_mult": 1.20 if latched else 1.0,
				"pierce": p2, "pierce_pass": 1 if p2 else 0,
				"breaks_props": breaks_props, "spread_deg": 0.0,
				"piston_latched": latched,
			})
		else:
			shots.append(_fire_beat_1(state, weapon, floor1, piston_latch))
		return shots
	if pressed and not ready_now:
		var wait_s: float = maxf(state.cooldown, state.recover_s)
		if wait_s <= BUFFER_S + EPS:
			state.latch_buffer()
	return shots


func _fire_beat_1(state: DriverState, weapon: String, floor1: float, piston_latch: bool) -> Dictionary:
	var p1: bool = _next_hit_pierces()
	state.clear_buffer()
	beat = 1
	beat_t = 0.0
	state.cooldown = floor1
	window_state = WINDOW_IDLE
	window_t = 0.0
	piston_latched = false
	var press_b1: bool = piston_latch and return_pressurized
	return_pressurized = false
	return {
		"kind": SHOT_BEAT_1, "weapon": weapon, "beat": 1,
		"damage_mult": _beat_mult(0), "knock_mult": 1.30 if press_b1 else 1.0,
		"range_mult": 1.18 if press_b1 else 1.0,
		"pierce": p1, "pierce_pass": 1 if p1 else 0,
		"breaks_props": breaks_props, "spread_deg": 0.0, "pressurized": press_b1,
	}


func _beat_mult(idx: int) -> float:
	if idx >= 0 and idx < beat_mults.size():
		return float(beat_mults[idx])
	return 1.0


func _beat_floor(idx: int, rate_mult: float) -> float:
	var raw: float = floor_s
	if idx >= 0 and idx < beat_floors_s.size():
		raw = float(beat_floors_s[idx])
	elif not beat_floors_s.is_empty():
		raw = float(beat_floors_s[-1])
	return raw / maxf(rate_mult, 0.1)


func _next_hit_pierces() -> bool:
	if pierce_every <= 0:
		return false
	hit_seq += 1
	if hit_seq >= pierce_every:
		hit_seq = 0
		return true
	return false
