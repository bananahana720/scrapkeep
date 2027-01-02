extends RefCounted

const EPS := 0.00001
const WINDOW_IDLE := "idle"
const WINDOW_WAITING := "waiting"
const WINDOW_OPEN := "open"
const WINDOW_SPENT := "spent"
const WINDOW_HIT := "hit"

var active: bool = false
var kind: String = ""
var t: float = 0.0
var duration_s: float = 0.0
var vent_state: String = WINDOW_IDLE
var vent_range: Vector2 = Vector2.ZERO


func reset() -> void:
	active = false
	kind = ""
	t = 0.0
	duration_s = 0.0
	vent_state = WINDOW_IDLE
	vent_range = Vector2.ZERO


func start(fault_kind: String, seconds: float, vent_win: Vector2) -> bool:
	if seconds <= 0.0:
		return false
	active = true
	kind = fault_kind
	t = 0.0
	duration_s = seconds
	vent_range = vent_win
	vent_state = WINDOW_WAITING if vent_win.y > vent_win.x else WINDOW_IDLE
	return true


func step(delta: float, pressed: bool, rate_mult: float, on_mech: Callable) -> String:
	if not active:
		return ""
	t += delta * maxf(rate_mult, 0.1)
	if vent_state != WINDOW_SPENT and vent_state != WINDOW_HIT:
		if vent_range.y <= vent_range.x:
			vent_state = WINDOW_IDLE
		elif t + EPS < vent_range.x:
			vent_state = WINDOW_WAITING
		elif t <= vent_range.y + EPS:
			if vent_state != WINDOW_OPEN:
				vent_state = WINDOW_OPEN
				on_mech.call("vent_open", 0.75)
		else:
			vent_state = WINDOW_SPENT
	if pressed:
		if vent_state == WINDOW_OPEN:
			active = false
			t = 0.0
			duration_s = 0.0
			vent_state = WINDOW_HIT
			return "vent_hit"
		if vent_state == WINDOW_WAITING:
			vent_state = WINDOW_SPENT
			on_mech.call("vent_miss", 0.5)
			return "vent_miss"
	if t + EPS >= duration_s:
		active = false
		t = 0.0
		duration_s = 0.0
		vent_state = WINDOW_IDLE
		return "fault_done"
	return "faulting"


func frac() -> float:
	return clampf(t / duration_s, 0.0, 1.0) if active and duration_s > 0.0 else 0.0
