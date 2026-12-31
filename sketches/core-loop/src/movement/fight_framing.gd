extends RefCounted

# How far the picture has gone over to a fight and to shooting, each from 0 to 1. Both start at once and wait before they
# let go, so the gap between two shots or two blows never moves the picture. In between they move like a critically damped
# spring: no jump, no overshoot, and the same at every frame rate.

const GO_RATE := 9.0
const BACK_RATE := 3.5
const SHOT_WAIT_S := 1.0
# In a fight the next shot is never far, so the lens stays beside the ball for longer.
const SHOT_WAIT_FIGHT_S := 3.0
const FIGHT_WAIT_S := 0.5

var fight := 0.0
var shoot := 0.0

var _fight_speed := 0.0
var _shoot_speed := 0.0
var _fight_left := 0.0
var _shoot_left := 0.0


# What is so now. It counts until the wait after it is over.
func tell(shooting: bool, fighting: bool) -> void:
	if fighting:
		_fight_left = FIGHT_WAIT_S
	if shooting:
		_shoot_left = SHOT_WAIT_FIGHT_S if _fight_left > 0.0 else SHOT_WAIT_S


func step(delta: float) -> void:
	var to_shoot := 1.0 if _shoot_left > 0.0 else 0.0
	var to_fight := 1.0 if _fight_left > 0.0 else 0.0
	_shoot_left = maxf(0.0, _shoot_left - delta)
	_fight_left = maxf(0.0, _fight_left - delta)
	var moved := _spring(shoot, _shoot_speed, to_shoot, delta)
	shoot = moved.x
	_shoot_speed = moved.y
	moved = _spring(fight, _fight_speed, to_fight, delta)
	fight = moved.x
	_fight_speed = moved.y


func clear() -> void:
	fight = 0.0
	shoot = 0.0
	_fight_speed = 0.0
	_shoot_speed = 0.0
	_fight_left = 0.0
	_shoot_left = 0.0


# Place and speed after `delta`, by the exact solution and not by small steps.
static func _spring(at: float, speed: float, goal: float, delta: float) -> Vector2:
	var rate := GO_RATE if goal > at else BACK_RATE
	var gap := at - goal
	var pull := (speed + rate * gap) * delta
	var left := exp(-rate * delta)
	return Vector2(clampf(goal + (gap + pull) * left, 0.0, 1.0), (speed - rate * pull) * left)
