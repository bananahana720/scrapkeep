extends RefCounted

# How long one column of rising air carries the same ball. The clock runs while the air lifts an open sail and
# stops while the ball is elsewhere. Only touching something it can roll on sets it back. A ball that hangs at the
# top hops out of the air and in again all the time, so a hop shorter than HOP_S counts as time in the air.
#   lift()   the share of its strength: whole for carries_s, then gone within FADE_S
#   shown    how thick and how fast the air is drawn, and how loud it is. It sinks from SIGN_S before the lift does
#   lag_s    how far the slowed air is behind the clock it is drawn by
# A Warden near it hushes it: the air goes within HUSH_S, with its lift. A ball it carries by then rides to the end first.
const CARRIES_S := 8.0
const SIGN_S := 2.0
const FADE_S := 1.0
const HOP_S := 0.5
# A park row may name another time, but never one that shows the sign earlier than this.
const UNTOUCHED_S := 5.0
const LEAST_SHOWN := 0.2
const RECOVER_S := 1.5
const HUSH_S := 0.8

var carries_s := CARRIES_S
var shown := 1.0
var lag_s := 0.0
var _tired := 1.0
var _gone := 0.0
var _ridden_s := 0.0
var _away_s := INF


func _init(row := {}) -> void:
	carries_s = float(row.get("carries_s", CARRIES_S))


func carry(delta: float) -> void:
	var hop := _away_s if _away_s < HOP_S else 0.0
	_ridden_s = minf(_ridden_s + hop + delta, carries_s + FADE_S)
	_away_s = 0.0


func rest() -> void:
	_ridden_s = 0.0
	_away_s = INF


# The ball is not in this air.
func leave(delta: float) -> void:
	_away_s += delta


func hush(on: bool, delta: float) -> void:
	var goes := on and (_gone > 0.0 or _away_s >= HOP_S)
	_gone = move_toward(_gone, 1.0 if goes else 0.0, delta / (HUSH_S if goes else RECOVER_S))


func lift() -> float:
	return (1.0 - _gone) * clampf((carries_s + FADE_S - _ridden_s) / FADE_S, 0.0, 1.0)


func step_shown(delta: float) -> void:
	var sinks := clampf((_ridden_s - carries_s + SIGN_S) / (SIGN_S + FADE_S), 0.0, 1.0)
	var to := lerpf(1.0, LEAST_SHOWN, sinks)
	_tired = minf(move_toward(_tired, 1.0, delta / RECOVER_S), to)
	shown = _tired * (1.0 - _gone)
	lag_s += (1.0 - shown) * delta
