@abstract
extends RefCounted

const Pattern := preload("res://src/combat/pattern.gd")
const WeaponFeelProfile := preload("res://src/core/weapon_feel_profile.gd")
const FaultVentState := preload("res://src/combat/triggers/fault_vent_state.gd")
const WeaponSnapshot := preload("res://src/combat/triggers/weapon_snapshot.gd")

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


class DriverState extends RefCounted:
	var weapon: String = ""
	var feel_profile: WeaponFeelProfile = null
	var cooldown: float = 0.0
	var recover_s: float = 0.0
	var press_held: bool = false
	var hold_s: float = 0.0
	var buffered: bool = false
	var buffer_s: float = 0.0
	var buffer_latched: bool = false
	var fire_seq: int = 0
	var last_shot_kind: String = ""
	var heat: float = 0.0
	var fault: FaultVentState = FaultVentState.new()
	var rhythm_state: String = WINDOW_IDLE
	var rhythm_t: float = 0.0
	var rhythm_s: float = 0.0
	var rhythm_range: Vector2 = Vector2.ZERO
	var mech_event_seq: int = 0
	var mech_event_kind: String = ""
	var mech_intensity: float = 0.0

	func active_mech() -> String:
		if feel_profile == null or not bool(feel_profile.active_mechanics_enabled):
			return WeaponFeelProfile.MECHANIC_LEGACY
		return String(feel_profile.mechanic_kind)

	func note_mech(kind: String, intensity: float = 1.0) -> void:
		mech_event_seq += 1
		mech_event_kind = kind
		mech_intensity = clampf(intensity, 0.0, 1.0)

	func latch_buffer() -> void:
		buffered = true
		buffer_s = BUFFER_S
		buffer_latched = true

	func clear_buffer() -> void:
		buffered = false
		buffer_s = 0.0

	func start_fault(kind: String, duration_s: float, vent_win: Vector2) -> void:
		if fault.start(kind, duration_s, vent_win):
			clear_buffer()

	func step_fault(delta: float, pressed: bool, rate_mult: float = 1.0) -> String:
		var res: String = fault.step(delta, pressed, rate_mult, note_mech)
		if res == "vent_hit":
			clear_buffer()
		return res

	func clear_rhythm() -> void:
		rhythm_state = WINDOW_IDLE
		rhythm_t = 0.0
		rhythm_s = 0.0

	func start_rhythm(duration_s: float, win: Vector2) -> void:
		rhythm_t = 0.0
		rhythm_s = duration_s
		rhythm_range = win
		rhythm_state = WINDOW_WAITING

	func step_rhythm_notch(delta: float, pressed: bool, rate_mult: float = 1.0) -> String:
		rhythm_t += delta * rate_mult
		var rwin: Vector2 = rhythm_range
		if rwin.y <= rwin.x:
			rhythm_state = WINDOW_IDLE
		elif rhythm_t + EPS < rwin.x:
			rhythm_state = WINDOW_WAITING
		elif rhythm_t <= rwin.y + EPS:
			if rhythm_state != WINDOW_OPEN:
				rhythm_state = WINDOW_OPEN
				note_mech("vent_open", 0.7)
		else:
			rhythm_state = WINDOW_SPENT
		if pressed:
			if rhythm_state == WINDOW_OPEN:
				rhythm_state = WINDOW_HIT
				clear_buffer()
				return "hit"
			if rhythm_state == WINDOW_WAITING:
				rhythm_state = WINDOW_SPENT
				note_mech("vent_miss", 0.4)
				return "miss"
		return ""

	func reset_mech() -> void:
		heat = 0.0
		fault.reset()
		rhythm_state = WINDOW_IDLE
		rhythm_t = 0.0
		rhythm_s = 0.0
		rhythm_range = Vector2.ZERO
		mech_event_kind = ""
		mech_intensity = 0.0

	func reset_all() -> void:
		cooldown = 0.0
		recover_s = 0.0
		press_held = false
		hold_s = 0.0
		buffered = false
		buffer_s = 0.0
		buffer_latched = false
		fire_seq = 0
		last_shot_kind = ""
		reset_mech()

	func heat_zone() -> String:
		if fault.active:
			return "fault"
		if feel_profile != null:
			var seam: Vector2 = feel_profile.heat_seam_range
			if seam.y > seam.x and heat + EPS >= seam.x and heat <= seam.y + EPS:
				return "seam"
			if seam.y > seam.x and heat > seam.y + EPS:
				return "hot"
		if heat >= 0.75:
			return "hot"
		return "cool"

	func phase_gap() -> float:
		if rhythm_s <= 0.0 or rhythm_state == WINDOW_IDLE:
			return 1.0
		if rhythm_state == WINDOW_OPEN or rhythm_state == WINDOW_HIT:
			return 0.0
		if rhythm_range.x > 0.0 and rhythm_t < rhythm_range.x:
			return clampf(1.0 - rhythm_t / rhythm_range.x, 0.0, 1.0)
		return clampf((rhythm_t - rhythm_range.y) / maxf(rhythm_s - rhythm_range.y, 0.05), 0.2, 1.0)

	func update_hold_s(delta: float, pressed: bool, held: bool) -> void:
		if pressed:
			hold_s = 0.0
		elif held:
			hold_s += delta
		else:
			hold_s = 0.0

	func tick_clamped_timers(delta: float, tick_recover: bool = true) -> void:
		cooldown = maxf(0.0, cooldown - delta)
		if cooldown <= EPS:
			cooldown = 0.0
		if tick_recover and recover_s > 0.0:
			recover_s = maxf(0.0, recover_s - delta)
			if recover_s <= EPS:
				recover_s = 0.0


var floor_s: float = 0.0
var window_s: Vector2 = Vector2.ZERO
var window_mult: float = 1.0
var recover_cfg_s: float = 0.0
var breaks_props: bool = false
var window_state: String = WINDOW_IDLE
var window_t: float = 0.0


@abstract func trigger_id() -> String


@abstract func step(state: DriverState, delta: float, weapon: String, pattern: Pattern,
		rate_hz: float, pressed: bool, held: bool, released: bool, context: Dictionary) -> Array


@abstract func fill_snapshot(state: DriverState, snap: WeaponSnapshot) -> void


func sync_pattern(pattern: Pattern, _reset_chamber: bool = true) -> void:
	floor_s = float(pattern.floor_s)
	window_s = pattern.window_s
	window_mult = float(pattern.window_mult)
	recover_cfg_s = float(pattern.recover_s)
	breaks_props = bool(pattern.breaks_props)


func reset() -> void:
	window_state = WINDOW_IDLE
	window_t = 0.0


func reset_mech_state() -> void:
	pass


func interrupt(reason: String) -> void:
	if reason == INTERRUPT_ULTIMATE and (window_state == WINDOW_WAITING or window_state == WINDOW_OPEN):
		window_state = WINDOW_SPENT


func is_ready() -> bool:
	return true


func is_reloading() -> bool:
	return false


func charge_fraction() -> float:
	return 0.0
