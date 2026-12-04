extends Node3D

const EventKinds := preload("res://src/core/event_kinds.gd")


enum { IDLE, CHARGING, READY }

var phase := IDLE
var progress := 0.0
var duration := 25.0
var radius := 30.0
var sealed := true
var look


func place(at: Vector3, seconds: float, ring_radius: float) -> void:
	global_position = at
	duration = seconds
	radius = ring_radius
	phase = IDLE
	progress = 0.0
	sealed = true
	look.fit(radius)
	_refresh()


func state_id() -> String:
	return "beacon_sealed" if sealed else "beacon_open"


func tint_color() -> Color:
	return EventKinds.state_color(state_id())


func in_ring(ball: Vector3) -> bool:
	return Vector2(ball.x - global_position.x, ball.z - global_position.z).length() <= radius


func fraction() -> float:
	return clampf(progress / maxf(0.01, duration), 0.0, 1.0)


func advance(delta: float, ball: Vector3, is_sealed := false) -> bool:
	if phase == READY:
		return false
	var was_sealed := sealed
	sealed = is_sealed
	if was_sealed != sealed:
		_refresh()
	if not in_ring(ball):
		return false
	phase = CHARGING
	if is_sealed:
		return false
	progress = minf(duration, progress + delta)
	_refresh()
	if progress >= duration:
		phase = READY
		return true
	return false


func show_progress(value: float) -> void:
	progress = clampf(value, 0.0, duration)
	_refresh()


func open() -> void:
	phase = READY
	sealed = false
	show_progress(duration)


func _refresh() -> void:
	if look == null:
		return
	look.paint(tint_color(), fraction())
