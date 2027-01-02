extends RefCounted

# A heavy thing that stands loose on the ground. The ball never goes through it and pays nothing for the meeting: the
# thing is shoved ahead and aside, out of the ball's way, turns a little and grinds to a stop. Where it cannot go any
# further it is tossed up and comes down behind the ball. It moves this thing only, never the ball.

const Tuning := preload("res://src/movement/tuning.gd")

const FULL_SPEED := 24.0
const BOUNCE := 0.05
# How fast it goes aside, as a share of the ball's speed: it is out of the way before it is pushed far.
const ASIDE := 0.55
# What the ground takes from it in a second, and more of it the faster it goes: a hard hit throws it hardly farther.
const DRAG := 50.0
const DRAG_RATE := 7.0
const TURN_SHARE := 0.15
const TURN_TOP := 5.0
const TURN_DRAG := 14.0
const TURN_MOST := 0.6
const GRAVITY := 40.0
const FRESH_S := 0.25
# A ball this close above the lid lies on it.
const LID_SLACK := 0.2

var at := Vector3.ZERO
var turn := 0.0
var lift := 0.0

# Upright blocks: {"low", "high", "half": Vector2 across and deep}. The first one has a lid a ball can lie on.
var _parts: Array[Dictionary] = []
# No part of it reaches a ball farther off than this, on the level.
var _reach_m := 0.0
# (from, to) -> whether it may stand there, and the ground's height at a place.
var _free: Callable
var _ground: Callable
var _home_turn := 0.0
var _going := Vector2.ZERO
var _spin := 0.0
var _rise := 0.0
var _apart_s := FRESH_S


func _init(place: Vector3, turned: float, parts: Array[Dictionary], free: Callable, ground: Callable) -> void:
	at = place
	turn = turned
	_home_turn = turned
	_parts = parts
	for part in parts:
		var half: Vector2 = part["half"]
		_reach_m = maxf(_reach_m, half.length() + Tuning.RADIUS + 0.01)
	_free = free
	_ground = ground


func still() -> bool:
	return _going == Vector2.ZERO and _spin == 0.0 and lift == 0.0


# The ball lies on the lid, or is about to.
func over_lid(ball: Vector3) -> bool:
	return lift == 0.0 and ball.y - at.y >= float(_parts[0]["high"]) + Tuning.RADIUS - LID_SLACK


# One tick, before the ball moves. How hard the ball ran into it, 0 to 1: once for each time it comes.
func step(delta: float, ball: Vector3, velocity: Vector3) -> float:
	if not still():
		_slide(delta)
	_apart_s += delta
	var next := ball + velocity * delta
	if Vector2(next.x - at.x, next.z - at.z).length_squared() > _reach_m * _reach_m:
		return 0.0
	var dv := _meet(next, velocity, over_lid(ball))
	if dv < 0.0:
		return 0.0
	var fresh := _apart_s >= FRESH_S
	_apart_s = 0.0
	return clampf(dv / FULL_SPEED, 0.05, 1.0) if fresh else 0.0


func _slide(delta: float) -> void:
	if lift > 0.0:
		_rise -= GRAVITY * delta
		lift = maxf(0.0, lift + _rise * delta)
		if lift == 0.0:
			_rise = 0.0
	var slower := _going.move_toward(Vector2.ZERO, (DRAG + DRAG_RATE * _going.length()) * delta)
	var next := at + _deep((_going + slower) * 0.5 * delta)
	_going = slower
	if next != at:
		if _free.call(at, next):
			_stand(next)
		else:
			_going = Vector2.ZERO
	var calmer := move_toward(_spin, 0.0, TURN_DRAG * delta)
	turn += (_spin + calmer) * 0.5 * delta
	_spin = calmer
	if absf(turn - _home_turn) > TURN_MOST:
		turn = clampf(turn, _home_turn - TURN_MOST, _home_turn + TURN_MOST)
		_spin *= -0.3


# Gets out of the ball. The speed it was struck with, or -1 where they do not touch.
func _meet(ball: Vector3, velocity: Vector3, on_lid: bool) -> float:
	var seen := ball - at - Vector3.UP * lift
	var local := Vector2(seen.x, seen.z).rotated(turn)
	var deepest := 0.0
	var out := Vector2.ZERO
	var touch := Vector2.ZERO
	var toss := 0.0
	for i in _parts.size():
		var part := _parts[i]
		var over := maxf(maxf(float(part["low"]) - seen.y, seen.y - float(part["high"])), 0.0)
		if over >= Tuning.RADIUS or (i == 0 and on_lid):
			continue
		var reach := sqrt(Tuning.RADIUS * Tuning.RADIUS - over * over)
		var half: Vector2 = part["half"]
		var spot := local.clamp(-half, half)
		var gap := local - spot
		var depth := reach - gap.length()
		var way := -gap.normalized()
		if gap == Vector2.ZERO:
			var to_x := half.x - absf(local.x)
			var to_y := half.y - absf(local.y)
			way = Vector2(-1.0 if local.x >= 0.0 else 1.0, 0.0) if to_x < to_y else Vector2(0.0, -1.0 if local.y >= 0.0 else 1.0)
			depth = reach + minf(to_x, to_y)
		if depth > deepest:
			deepest = depth
			out = way
			touch = spot
			toss = seen.y + sqrt(maxf(0.0, Tuning.RADIUS * Tuning.RADIUS - gap.length_squared())) - float(part["low"])
	if deepest <= 0.0:
		return -1.0
	out = out.rotated(-turn)
	touch = touch.rotated(-turn)
	var to := at + _deep(out * deepest)
	if _free.call(at, to):
		_stand(to)
	else:
		lift += maxf(0.0, toss)
		_rise = maxf(_rise, 2.0)
	var flat := Vector2(velocity.x, velocity.z)
	var struck := maxf(0.0, (flat - _going).dot(out))
	_going += out * struck * (1.0 + BOUNCE)
	_spin = clampf(_spin - touch.cross(out) * struck * TURN_SHARE, -TURN_TOP, TURN_TOP)
	var speed := flat.length()
	if speed > 0.1:
		var side := (flat / speed).orthogonal()
		if side.dot(Vector2(at.x - ball.x, at.z - ball.z)) < 0.0:
			side = -side
		_going += side * maxf(0.0, ASIDE * speed - _going.dot(side))
	return struck


func _stand(place: Vector3) -> void:
	at = Vector3(place.x, float(_ground.call(place.x, place.z)), place.z)


static func _deep(flat: Vector2) -> Vector3:
	return Vector3(flat.x, 0.0, flat.y)
