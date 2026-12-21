extends Node3D

# A steam jet on a beat (park file `hall_rows`, `jet`): a rising whistle, then a blast across a box. Speed is the answer
# to it: a ball at `harmless_mps` or faster rolls through untouched. The beat waits for the first ball inside `wake_m`,
# so the first blast a player sees is timed to their arrival.

const HazardHits := preload("res://src/world/events/hazard_hits.gd")

const CAUSE := "boiler_burst"
const IDLE := "idle"
const WARN := "warn"
const LIVE := "live"

signal turned(phase: String, at: Vector3)

var box := AABB()
var _row := {}
var _awake := false
var _clock := 0.0
var _phase := IDLE
var _hit := false
var _struck := {}


func build(row: Dictionary) -> void:
	_row = row
	var size := Vector3(float(row.size[0]), float(row.size[1]), float(row.size[2]))
	box = AABB(Vector3(float(row.at[0]), float(row.at[1]), float(row.at[2])) - size * 0.5, size)
	add_to_group("world_telegraphs")


func phase() -> String:
	return _phase


# 0 to 1 through the whistle, 1 while the jet blows, 0 between.
func pressure() -> float:
	if _phase == LIVE:
		return 1.0
	return clampf(1.0 - (float(_row.every_s) - float(_row.live_s) - _clock) / float(_row.warn_s), 0.0, 1.0)


func telegraphs(ball: Vector3) -> Array:
	return [{"id": get_instance_id(), "cause": CAUSE, "covers": box.has_point(ball)}] if _phase == WARN else []


func step(delta: float, ball: Vector3, velocity: Vector3, run) -> void:
	if not _awake:
		_awake = ball.distance_to(box.get_center()) <= float(_row.wake_m)
		if not _awake:
			return
		_clock = float(_row.first_s)
	_clock = fmod(_clock + delta, float(_row.every_s))
	var live_from := float(_row.every_s) - float(_row.live_s)
	var now := LIVE if _clock >= live_from else (WARN if _clock >= live_from - float(_row.warn_s) else IDLE)
	if now != _phase:
		_phase = now
		_hit = false
		_struck.clear()
		turned.emit(now, box.get_center())
	if _phase != LIVE:
		return
	if HazardHits.applies_to(run):
		HazardHits.strike(get_tree(), box.has_point, CAUSE, float(_row.enemy_damage), float(_row.enemy_toss), _struck)
	if not _hit and box.has_point(ball) and velocity.length() < float(_row.harmless_mps):
		_hit = true
		run.lose_scrap(ceili(float(_row.damage)), ball, CAUSE)
