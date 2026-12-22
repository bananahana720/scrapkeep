extends RefCounted
# Somebody who works to and fro along the way of something heavy (great_path.gd) and is off it whenever it comes by. They
# do not look and nothing pushes them: they know the time. Knows nothing of nodes and nothing of who walks.

const GreatPath := preload("res://src/world/great_path.gd")

enum { WORK, TURN, OFF, BACK }

# Half the length the way is smoothed over, for the heading.
const HEADING_M := 5.0
# On their stretch the heavy thing is this much faster than they are. Behind a slower one they would walk back into it.
const FASTER := 1.5

var path: GreatPath
var row := {}
# Metres along the lap, which way they work (1 with the heavy thing, -1 against it) and the side they step to.
var gone := 0.0
var facing := 1
var side := 1
var state := WORK
# 0 on the groove, 1 on its rim.
var out := 0.0
# 0 to 1 through a turn on the spot.
var turned := 0.0
var steps := 0
var _from := 0.0
var _to := 0.0
var _since := 0.0
var _passes := 0.0
var _clear_s := 0.0


# They work the stretch between two marks of the lap, in metres.
func setup(way: GreatPath, walk: Dictionary, from: float, to: float, start: float, face: int, step_side: int) -> void:
	path = way
	row = walk
	_from = from
	_to = to
	gone = clampf(start, from, to)
	facing = face
	side = step_side
	state = WORK
	out = 0.0
	turned = 0.0
	steps = 0


# Whether this is a stretch they can work on.
func fits() -> bool:
	for i in path.points.size():
		if path.metres[i] >= _from and path.metres[i] <= _to and path.speeds[i] < row.speed * FASTER:
			return false
	return true


# Seconds until the heavy thing is where they stand. The one place that knows it: a beat that others hear too can take over
# here. GreatPath.wait_for knows its own marks only, so the metres between are put right.
func beat_in(clock: float) -> float:
	var at: Vector3 = path.along(gone).at
	var wait := path.wait_for(at, clock)
	for i in 3:
		var there := path.where(clock + wait)
		wait += (at - there.at).dot(there.way) / maxf(there.speed, 1.0)
	return fposmod(wait, path.lap_s())


func step(delta: float, clock: float) -> void:
	match state:
		WORK:
			gone = clampf(gone + row.speed * facing * delta, _from, _to)
			if gone == (_to if facing > 0 else _from):
				state = TURN
			_mind_the_beat(clock)
		TURN:
			turned += delta / row.turn_s
			if turned >= 1.0:
				facing = -facing
				turned = 0.0
				state = WORK
			_mind_the_beat(clock)
		OFF:
			out = smoothstep(0.0, 1.0, (clock - _since) / row.step_s)
			if clock >= _passes + _clear_s + row.back_after_s:
				state = BACK
				_since = clock
		BACK:
			out = 1.0 - smoothstep(0.0, 1.0, (clock - _since) / row.step_s)
			if out <= 0.0:
				state = TURN if turned > 0.0 else WORK


func _mind_the_beat(clock: float) -> void:
	var wait := beat_in(clock)
	var clear: float = row.clear_m / maxf(path.where(clock + wait).speed, 1.0)
	if wait > row.lead_s + clear:
		return
	_clear_s = clear
	_passes = clock + wait
	_since = clock
	steps += 1
	state = OFF


func working() -> bool:
	return state == WORK


func on_the_groove() -> bool:
	return out < 0.05


func hop() -> float:
	return row.hop_m * sin(PI * out)


# Flat, one metre long, smooth round the bends: the heavy thing's way here.
func along() -> Vector3:
	var v: Vector3 = path.along(gone + HEADING_M).at - path.along(gone - HEADING_M).at
	return Vector3(v.x, 0.0, v.z).normalized()


# Where they look. It does not change when they step aside.
func heading() -> Vector3:
	return along().rotated(Vector3.UP, PI * turned) * facing


# To the side they step to. The same rim whichever way they work.
func aside() -> Vector3:
	return Vector3.UP.cross(along()) * side


# A spot of the crew, `right` and `ahead` as they see it, on the flat. The ground's height is not known here.
func spot(right: float, ahead: float) -> Vector3:
	var look := heading()
	var here: Vector3 = path.along(gone).at
	return here + look * ahead + look.cross(Vector3.UP) * right + aside() * out * float(row.step_m)


func velocity() -> Vector3:
	return heading() * float(row.speed) if state == WORK else Vector3.ZERO
