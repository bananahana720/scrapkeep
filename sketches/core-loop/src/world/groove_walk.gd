extends RefCounted
# Somebody who works to and fro along the way of something heavy (great_path.gd) and is off it whenever it comes by. They
# do not look and nothing pushes them: they know the time. Knows nothing of nodes and nothing of who walks.

const GreatPath := preload("res://src/world/great_path.gd")

enum { WORK, TURN, OFF, BACK }

# Half the length the way is smoothed over, for the heading.
const HEADING_M := 5.0
# On their stretch the heavy thing is this much faster than they are. Behind a slower one they would walk back into it.
const FASTER := 1.5
# They are over a road this much sooner than they have to be.
const SPARE_S := 0.2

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
# How fast they go just now, and how fast somebody on their brush takes them along, 0 for nobody.
var pace := 0.0
var rush := 0.0
# Two beats before they are due off, a beat before they go: nothing to see yet, but they work without a sound.
var hushed := false
# 1 or -1: which side a manner starts on.
var hand := 1
# Metres off the middle of the groove, along the side they step to.
var beside := 0.0
# Hurrying to get the brush under something that falls: how fast and how far to the side. Asked for anew on every tick.
var _under_pace := NAN
var _under_beside := 0.0
var _stands_until := -INF
var _from := 0.0
var _to := 0.0
var _since := 0.0
var _passes := 0.0
var _clear_s := 0.0
# Roads across their stretch, metres from and to. They wait at the edge or hurry over, and never step off on one.
var _roads: Array = []


# They work the stretch between two marks of the lap, in metres.
func setup(way: GreatPath, walk: Dictionary, from: float, to: float, start: float, face: int, step_side: int, roads: Array = []) -> void:
	path = way
	row = walk
	_from = from
	_to = to
	_roads = roads
	gone = clampf(start, from, to)
	facing = face
	for road: Vector2 in _roads:
		if gone > road.x and gone < road.y:
			gone = road.x if facing > 0 else road.y
	side = step_side
	state = WORK
	out = 0.0
	turned = 0.0
	steps = 0
	pace = row.speed
	rush = 0.0
	hushed = false
	beside = _wanted_beside()
	_under_pace = NAN
	_stands_until = -INF


# Whether this is a stretch they can work on.
func fits() -> bool:
	for i in path.points.size():
		if path.metres[i] >= _from and path.metres[i] <= _to and path.speeds[i] < maxf(row.speed * FASTER, row.rushed):
			return false
	return true


# Seconds until the heavy thing is where they stand. The one place that knows it: a beat that others hear too can take over
# here. It goes by the metre they stand on, not by the nearest mark of the way: on a way with few marks the nearest one can
# be far round a bend, and they would step off half a lap too soon.
func beat_in(clock: float) -> float:
	return path.wait_at(gone, clock)


func step(delta: float, clock: float) -> void:
	match state:
		WORK:
			pace = move_toward(pace, _wanted(clock), row.gets_going * delta)
			beside = move_toward(beside, _wanted_beside(), _sidles() * delta)
			_under_pace = NAN
			_mind_the_road(delta, clock)
			gone = clampf(gone + pace * facing * delta, _from, _to)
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


# Some push in even strokes, some in heaves with a rest between.
func _wanted(clock: float) -> float:
	if not is_nan(_under_pace):
		return _under_pace
	if clock < _stands_until:
		return 0.0
	if rush > 0.0:
		return clampf(rush, row.speed, row.rushed)
	var heave := pow(sin(PI * clock / row.heave_s), 4.0) if row.has("heave_s") else 0.0
	return row.speed * (1.0 - heave)


# Something comes down at `place` in so many seconds: they hurry there, so that what they push `ahead` of them is under it.
# Their own way of working rests until nobody asks for this any more.
func get_under(place: Vector3, ahead: float, seconds: float) -> void:
	var look := heading()
	var left := maxf(seconds, 0.03)
	var here: Vector3 = path.along(gone).at
	_under_pace = clampf(((place - here).dot(look) - ahead) / left, 0.0, row.rushed)
	var then: Vector3 = path.along(clampf(gone + _under_pace * facing * left, _from, _to)).at + look * ahead
	_under_beside = clampf((place - then).dot(aside()), -row.reach_m, row.reach_m)


func _sidles() -> float:
	if not is_nan(_under_pace):
		return row.sidles_under
	return row.sidles_ridden if rush > 0.0 else row.sidles


# They stop work for so long where they are. The beat still counts.
func stand(seconds: float, clock: float) -> void:
	_stands_until = clock + seconds


func stands(clock: float) -> bool:
	return state == WORK and clock < _stands_until


# Over a road only when there is time to get to its other side at their own pace. On it they go as fast as that takes.
func _mind_the_road(delta: float, clock: float) -> void:
	for road: Vector2 in _roads:
		var near := road.x if facing > 0 else road.y
		var far := road.y if facing > 0 else road.x
		var left := (far - gone) * facing
		var into := (gone - near) * facing
		if left <= 0.0 or into + pace * delta <= 0.0:
			continue
		if into > 0.0:
			var time := path.wait_at(far, clock) - _before_s(clock, far) - SPARE_S
			pace = maxf(pace, minf(left / maxf(time, 0.01), row.rushed))
		elif path.wait_at(near, clock) < _before_s(clock, near) + SPARE_S or path.wait_at(far, clock) < left / row.speed + _before_s(clock, far) + SPARE_S:
			pace = 0.0
			gone = near


# So long before the heavy thing is at a spot they have to be off it.
func _before_s(clock: float, metre: float) -> float:
	return row.lead_s + row.clear_m / maxf(path.where(clock + path.wait_at(metre, clock)).speed, 1.0)


func _mind_the_beat(clock: float) -> void:
	var wait := beat_in(clock)
	var clear: float = row.clear_m / maxf(path.where(clock + wait).speed, 1.0)
	hushed = wait <= row.lead_s + clear + row.hush_s
	if wait > row.lead_s + clear:
		return
	_clear_s = clear
	_passes = clock + wait
	_since = clock
	steps += 1
	pace = 0.0
	hushed = false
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
	return here + look * ahead + look.cross(Vector3.UP) * right + aside() * lerpf(beside, row.step_m, out)


# How far off the middle of the groove they work: some keep to one side, some swing from side to side.
func _wanted_beside() -> float:
	if not is_nan(_under_pace):
		return _under_beside
	var off: float = row.get("beside_m", 0.0)
	if row.has("swing_m"):
		off += row.swing_m * sin(TAU * gone / row.swing_every_m)
	return off * hand


func velocity() -> Vector3:
	return heading() * pace if state == WORK else Vector3.ZERO
