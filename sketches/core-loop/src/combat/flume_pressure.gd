extends RefCounted

const SurgeRun := preload("res://src/world/surge_run.gd")
const WARN := 1.05
const LENGTH := 18.0
const WIDTH := 12.0
const LOOP := 26.0
const WALL := 30.0

enum Wash { CLEAR, LOW, HIGH }

var origin := Vector3.ZERO
var jet := Vector3.ZERO
var heading := Vector3.ZERO
var warning := 0.0
var spray := 0.0
var surge: SurgeRun
var _cool := 0.40
var _count := 0
var _met := false


func change(phase: int) -> void:
	warning = 0.0
	spray = 0.0
	_cool = 0.40
	if phase != 3:
		return
	# Continue the mouth around the drum, along the inside of the bank.
	var centre := Vector2(origin.x, origin.z)
	var mouth := Vector2(-26, -22).normalized()
	var route := PackedVector2Array()
	for i in 49:
		route.append(centre + mouth.rotated(-TAU * i / 48.0) * LOOP)
	surge = SurgeRun.new({"route": route, "ring": route[0]}, 24.0)
	surge.front_start = -32.0
	surge.begin()


func step_jet(dt: float, phase: int, ball: Vector3, v: Vector3, swinging: bool) -> bool:
	spray = maxf(0.0, spray - dt)
	if warning > 0.0:
		warning = maxf(0.0, warning - dt)
		if warning > 0.0:
			return false
		spray = 0.32
		var offset := ball - jet
		return absf(offset.dot(heading)) <= LENGTH * 0.5 and absf(offset.cross(heading).y) <= WIDTH * 0.5 \
				and absf(offset.y) < 2.5
	_cool -= dt
	if _cool <= 0.0:
		_count += 1
		var aim := ball - origin
		if phase >= 2 and _count % 3 != 0:
			if swinging:
				var radius := maxf(aim.length(), 6.0)
				var spin := aim.cross(v).y / (radius * radius)
				aim = aim.rotated(Vector3.UP, spin * WARN).limit_length(12.0)
			else:
				aim += v * WARN
		aim.y = 0.0
		heading = aim.normalized() if aim.length() > 0.1 else Vector3.RIGHT
		jet = origin + heading * clampf(aim.length(), 8.0, 30.0)
		warning = WARN
		_cool = 0.85 if phase == 1 else 0.46
	return false


func step_surge(dt: float, ball: Vector3, v: Vector3) -> Wash:
	if surge == null:
		return Wash.CLEAR
	surge.step(dt, ball, v)
	if surge.front > surge.route.total:
		surge.begin()
		_met = false
	if surge.front < 0.0 or _met or surge.push(ball, v).is_zero_approx():
		return Wash.CLEAR
	var radius := Vector2(ball.x - origin.x, ball.z - origin.z).length()
	if radius < 16.0 or radius > 37.0:
		return Wash.CLEAR
	_met = true
	return Wash.HIGH if radius >= WALL or ball.y > origin.y + 3.0 else Wash.LOW
