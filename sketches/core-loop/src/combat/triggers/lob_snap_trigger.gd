extends "res://src/combat/triggers/trigger_controller.gd"

const Weapons := preload("res://src/combat/weapons.gd")

var lob_charging: bool = false
var snap_token: int = 0
var snap_hold_lock: bool = false
var slot_ready: bool = true
var primer_hot: bool = false
var airburst_ready: bool = false
var snap_window_override: Vector2 = Vector2.ZERO


func trigger_id() -> String:
	return Pattern.TRIGGER_LOB_SNAP


func reset() -> void:
	super()
	lob_charging = false
	snap_token = 0
	snap_hold_lock = false
	slot_ready = true
	reset_mech_state()


func reset_mech_state() -> void:
	primer_hot = false
	airburst_ready = false
	snap_window_override = Vector2.ZERO


func interrupt(reason: String) -> void:
	super(reason)
	if reason == INTERRUPT_ULTIMATE:
		lob_charging = false
		snap_hold_lock = false


func is_ready() -> bool:
	return slot_ready


func commit_lob_throw(state: DriverState, rate_mult: float = 1.0,
		p_primer_hot: bool = false, airborne_throw: bool = false) -> int:
	state.cooldown = floor_s / maxf(rate_mult, 0.1)
	snap_token += 1
	window_t = 0.0
	var hot_used: bool = p_primer_hot or primer_hot
	primer_hot = hot_used
	airburst_ready = airborne_throw
	if state.active_mech() == WeaponFeelProfile.MECHANIC_PRIMER_SKIM and hot_used and window_s.y > window_s.x:
		snap_window_override = Vector2(maxf(0.16, window_s.x - 0.04), window_s.y + 0.04)
		state.note_mech("primer_hot", 0.9)
	else:
		snap_window_override = Vector2.ZERO
	window_state = WINDOW_WAITING if window_s.y > window_s.x else WINDOW_IDLE
	lob_charging = false
	state.hold_s = 0.0
	state.clear_buffer()
	return snap_token


func consume_snap_window(token: int) -> bool:
	if token <= 0 or token != snap_token or window_state != WINDOW_OPEN:
		return false
	window_state = WINDOW_HIT
	primer_hot = false
	airburst_ready = false
	snap_window_override = Vector2.ZERO
	return true


func notify_lob_charge_gone(token: int) -> void:
	if token <= 0 or token != snap_token:
		return
	if window_state == WINDOW_WAITING or window_state == WINDOW_OPEN or window_state == WINDOW_SPENT:
		window_state = WINDOW_IDLE
		window_t = 0.0
		primer_hot = false
		airburst_ready = false
		snap_window_override = Vector2.ZERO


func set_lob_charging(state: DriverState, active: bool) -> void:
	if lob_charging and not active:
		state.hold_s = 0.0
		primer_hot = false
	lob_charging = active


func fill_snapshot(_state: DriverState, snap: WeaponSnapshot) -> void:
	snap.lob_charging = lob_charging
	snap.snap_locked = snap_hold_lock
	snap.snap_token = snap_token
	snap.primer_hot = primer_hot
	snap.airburst_ready = airburst_ready
	if snap_window_override.y > snap_window_override.x:
		snap.window_range = snap_window_override


func step(state: DriverState, delta: float, weapon: String, pattern: Pattern,
		_rate_hz: float, pressed: bool, held: bool, released: bool, context: Dictionary) -> Array:
	var shots: Array = []
	state.tick_clamped_timers(delta, false)
	if not held:
		snap_hold_lock = false
	if pattern == null:
		return shots
	var managed: bool = bool(context.get("managed_gauge", false))
	slot_ready = bool(context.get("slot_ready", true)) if managed else true
	if managed:
		lob_charging = bool(context.get("lob_charging", false))
	var rate_mult: float = maxf(float(context.get("rate_mult", 1.0)), 0.1)
	var profile: WeaponFeelProfile = state.feel_profile
	var primer_skim: bool = state.active_mech() == WeaponFeelProfile.MECHANIC_PRIMER_SKIM and profile != null
	var mobile: bool = bool(context.get("airborne", false)) or bool(context.get("carving", false))
	var eff_win: Vector2 = snap_window_override if (primer_skim and snap_window_override.y > snap_window_override.x) else window_s

	if window_state == WINDOW_WAITING or window_state == WINDOW_OPEN:
		window_t += delta
		if eff_win.y <= eff_win.x:
			window_state = WINDOW_IDLE
		elif window_t < eff_win.x:
			window_state = WINDOW_WAITING
		elif window_t <= eff_win.y + EPS:
			window_state = WINDOW_OPEN
		else:
			window_state = WINDOW_SPENT

	if pressed:
		if window_state == WINDOW_OPEN:
			var was_primer: bool = primer_hot
			var air_snap: bool = primer_skim and (bool(context.get("airborne", false))
				or bool(context.get("charge_in_flight", false)) or airburst_ready)
			window_state = WINDOW_HIT
			snap_hold_lock = held
			lob_charging = false
			state.hold_s = 0.0
			state.clear_buffer()
			primer_hot = false
			airburst_ready = false
			snap_window_override = Vector2.ZERO
			if air_snap:
				state.note_mech("airburst", 1.0)
				shots.append({
					"kind": SHOT_SNAP_AIRBURST, "weapon": weapon,
					"damage_mult": float(profile.sweet_damage_mult),
					"radius_mult": float(profile.sweet_radius_mult),
					"knock_mult": float(profile.sweet_knock_mult),
					"pierce": false, "spread_deg": 0.0, "token": snap_token,
					"breaks_props": bool(profile.sweet_breaks_props),
					"airburst": true, "primer_hot": was_primer, "overclock_skilled": true,
				})
			else:
				shots.append({
					"kind": SHOT_SNAP, "weapon": weapon, "damage_mult": window_mult,
					"radius_mult": Weapons.STICKY_SNAP_RADIUS_MULT, "knock_mult": Weapons.STICKY_SNAP_KNOCK_MULT,
					"pierce": false, "spread_deg": 0.0, "token": snap_token,
					"breaks_props": was_primer and primer_skim and bool(profile.sweet_breaks_props),
					"primer_hot": was_primer,
				})
			return shots
		if window_state == WINDOW_WAITING:
			window_state = WINDOW_SPENT

	if managed:
		if primer_skim:
			if lob_charging:
				state.hold_s = float(context.get("lob_hold_s", state.hold_s + delta))
				var misfire: Dictionary = _step_primer_hold(state, profile, weapon, rate_mult, mobile, true)
				if not misfire.is_empty():
					shots.append(misfire)
					return shots
			else:
				state.hold_s = 0.0
				if window_state == WINDOW_IDLE or window_state == WINDOW_SPENT:
					primer_hot = false
		if pressed and not lob_charging and window_state != WINDOW_OPEN and window_state != WINDOW_WAITING:
			var ready_now: bool = slot_ready and (floor_s <= 0.601 or state.cooldown <= 0.0)
			if not ready_now and state.cooldown > 0.0 and state.cooldown <= BUFFER_S + EPS:
				state.latch_buffer()
		return shots

	if not lob_charging:
		var want_start: bool = pressed or state.buffered or (held and not snap_hold_lock)
		if want_start and state.cooldown <= 0.0 and not snap_hold_lock:
			state.clear_buffer()
			if not held:
				var tok: int = commit_lob_throw(state, rate_mult, false, bool(context.get("airborne", false)))
				shots.append({"kind": SHOT_THROW, "weapon": weapon, "damage_mult": 1.0,
					"pierce": false, "spread_deg": 0.0, "tail_drop": true, "fraction": 0.0, "token": tok, "primer_hot": false})
				return shots
			lob_charging = true
			state.hold_s = 0.0
			primer_hot = false
		elif pressed and state.cooldown > 0.0 and state.cooldown <= BUFFER_S + EPS \
				and window_state != WINDOW_OPEN and window_state != WINDOW_WAITING:
			state.latch_buffer()
		return shots

	if held and not released:
		state.hold_s += delta
		if primer_skim:
			var misfire: Dictionary = _step_primer_hold(state, profile, weapon, rate_mult, mobile, false)
			if not misfire.is_empty():
				shots.append(misfire)
			return shots
		if state.hold_s < Weapons.STICKY_CHARGE_MAX + 0.5:
			return shots
	var hold_used: float = state.hold_s
	var tail_drop: bool = hold_used < Weapons.STICKY_TAIL_HOLD_S
	var frac: float = clampf(hold_used / Weapons.STICKY_CHARGE_MAX, 0.0, 1.0)
	var hot_now: bool = primer_hot if primer_skim else false
	var throw_tok: int = commit_lob_throw(state, rate_mult, hot_now, bool(context.get("airborne", false)))
	shots.append({"kind": SHOT_THROW, "weapon": weapon, "damage_mult": 1.0,
		"pierce": false, "spread_deg": 0.0, "tail_drop": tail_drop, "fraction": frac, "token": throw_tok, "primer_hot": hot_now})
	return shots


func _step_primer_hold(state: DriverState, profile: WeaponFeelProfile, weapon: String,
		rate_mult: float, mobile: bool, managed: bool) -> Dictionary:
	var sw: Vector2 = profile.sweet_window_s
	var mob_b: float = float(profile.mobility_window_bonus_s) * 0.5 if mobile else 0.0
	primer_hot = state.hold_s + EPS >= maxf(0.10, sw.x - mob_b) and state.hold_s <= sw.y + mob_b + EPS
	var overcook_at: float = sw.y + float(profile.overcook_span_s)
	if float(profile.overcook_span_s) <= 0.0 or state.hold_s <= overcook_at + EPS:
		return {}
	var tok_oc: int = snap_token
	if managed:
		primer_hot = false
		lob_charging = false
		state.hold_s = 0.0
		state.cooldown = floor_s / rate_mult + float(profile.fumble_penalty_s)
	else:
		tok_oc = commit_lob_throw(state, rate_mult, false, false)
		state.cooldown += float(profile.fumble_penalty_s)
	state.note_mech("overcook", 1.0)
	return {
		"kind": SHOT_MISFIRE, "weapon": weapon,
		"damage_mult": float(profile.misfire_damage_mult),
		"pierce": false, "spread_deg": 0.0, "tail_drop": true,
		"overcooked": true, "fraction": 0.0, "token": tok_oc,
	}
