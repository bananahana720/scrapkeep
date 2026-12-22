extends RefCounted

const WARN := 1.05
const SPRAY := 0.32
const LENGTH := 16.0
const WIDTH := 12.0
const STAMP_RADIUS := 7.0
const WALL := 30.0
const RISE := 1.5
const FLOOD := 3.0
const WATER_TOP := 1.11
const DRY := 3.5
const Tuning := preload("res://src/movement/tuning.gd")
const HotFloor := preload("res://src/combat/hot_floor.gd")

enum Wash { CLEAR, LOW, HIGH }

var origin := Vector3.ZERO
var strike := Vector3.ZERO
var stamp := false
var heading := Vector3.ZERO
var warning := 0.0
var spray := 0.0
var surge
var _cool := 0.40
var _count := 0
var _met := false
var _floor := HotFloor.new()
var _opening := Vector3.ZERO


# Vent to the far side of the incoming line. A rider can keep rolling
# straight through the eye, even if the first pass already broke the lid.
func approach(ball: Vector3, motion: Vector3) -> void:
	var side := motion.cross(Vector3.UP)
	if side.is_zero_approx():
		side = (origin - ball).cross(Vector3.UP)
	if side.is_zero_approx():
		side = Vector3.RIGHT
	if side.dot(ball - origin) > 0.0:
		side = -side
	_opening = side.normalized() * 24.0
	_cool = 2.0


func change(next_surge) -> void:
	warning = 0.0
	spray = 0.0
	if _opening.is_zero_approx():
		_cool = 0.40
	surge = next_surge


func step_strike(dt: float, phase: int, ball: Vector3, v: Vector3, swinging: bool) -> bool:
	spray = maxf(0.0, spray - dt)
	if warning > 0.0:
		warning = maxf(0.0, warning - dt)
		if warning > 0.0:
			return false
		spray = SPRAY
		var offset := ball - strike
		if stamp:
			return Vector2(offset.x, offset.z).length() <= STAMP_RADIUS and absf(offset.y) < 2.5
		return absf(offset.dot(heading)) <= LENGTH * 0.5 and absf(offset.cross(heading).y) <= WIDTH * 0.5 \
				and absf(offset.y) < 2.5
	# Once the pipe breaks the surge owns the wet floor. Give the
	# returning jet a full warning on dry ground.
	if surge != null and (surge.elapsed < RISE + FLOOD or surge.front > surge.route.total):
		return false
	_cool -= dt
	if _cool <= 0.0:
		_count += 1
		# The broken pipe vents through the floor. Mark the predicted
		# landing once, then leave it there for the rider to dodge.
		stamp = _opening.is_zero_approx() and _count % 4 != 1
		var aim := ball - origin
		if not _opening.is_zero_approx():
			aim = _opening
			_opening = Vector3.ZERO
		elif stamp or phase >= 2:
			if swinging:
				aim.y = 0.0
				var radius := maxf(aim.length(), 6.0)
				var spin := aim.cross(v).y / (radius * radius)
				aim = aim.rotated(Vector3.UP, spin * WARN).limit_length(16.0)
			else:
				aim += v * WARN
		aim.y = 0.0
		heading = aim.normalized() if aim.length() > 0.1 else Vector3.RIGHT
		strike = origin + (aim.limit_length(33.0) if stamp else heading * clampf(aim.length(), 8.0, 30.0))
		warning = WARN
		_cool = 1.4 if phase != 2 else 1.05
	return false


# The mark now warning, as the recorder reads it.
func mark() -> Dictionary:
	if stamp:
		return {"at": strike, "r": STAMP_RADIUS, "warn": WARN}
	return {"at": strike, "heading": heading, "length": LENGTH, "width": WIDTH, "warn": WARN}


func flood_level() -> float:
	if surge == null:
		return 0.0
	var t: float = surge.elapsed
	if t < RISE:
		return t / RISE
	return 1.0 - smoothstep(RISE + FLOOD, RISE + FLOOD + 0.35, t)


func flooded() -> bool:
	return surge != null and surge.elapsed >= RISE and surge.elapsed < RISE + FLOOD


func step_surge(dt: float, ball: Vector3, v: Vector3) -> Wash:
	if surge == null:
		return Wash.CLEAR
	surge.step(dt, ball, v)
	if surge.front > surge.route.total + surge.front_speed * DRY:
		surge.begin()
		_met = false
	var radius := Vector2(ball.x - origin.x, ball.z - origin.z).length()
	var high := radius >= WALL or ball.y > origin.y + 2.8
	# A small jump can clear the water without qualifying for a crest ride.
	var touching := radius < WALL and ball.y - Tuning.RADIUS <= origin.y + WATER_TOP
	if _floor.step(dt, flooded() and touching):
		return Wash.LOW
	if _met or surge.front < 0.0 or surge.front > surge.route.total or radius > 37.0 or not high:
		return Wash.CLEAR
	if not surge.push(ball, v).is_zero_approx():
		_met = true
		return Wash.HIGH
	return Wash.CLEAR
