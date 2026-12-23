extends RefCounted

# The weighing plate in front of Brindle's hut: did the ball roll over it, how far the beam swings, and what he
# writes down. It only listens. The weight is the ball's own heft, and the last entry comes from whoever keeps the save.

const PLATE := Vector2(4.0, 6.0)
# A ball that flies over higher than this is not weighed.
const PLATE_REACH_M := 1.6
# Heft at which the beam stands at its stop. A bare ball is 1.0 and already moves it well.
const FULL_HEFT := 4.0
const REST := 0.0
const SAME := 0.02
const MUCH_MORE := 1.25
# The beam: a spring with little brake, so it is thrown up, swings and settles while you can still look back.
const STIFF := 60.0
const BRAKE := 3.2
const HOLD_S := 5.0
const STEP_S := 1.0 / 240.0

var beam := REST
var _speed := 0.0
var _aim := REST
var _hold := 0.0
var _spare := 0.0


# from, to: the ball's skin where it touches the ground, in the plate's own frame, on two frames in a row.
static func rolled_over(from: Vector3, to: Vector3) -> bool:
	if minf(from.y, to.y) > PLATE_REACH_M:
		return false
	var half := PLATE * 0.5
	var plate := Rect2(-half, PLATE)
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	if plate.has_point(a) or plate.has_point(b):
		return true
	var corners := [plate.position, plate.position + Vector2(PLATE.x, 0), plate.end, plate.position + Vector2(0, PLATE.y)]
	for i in 4:
		if Geometry2D.segment_intersects_segment(a, b, corners[i], corners[(i + 1) % 4]) != null:
			return true
	return false


# How far the beam stands out for this weight, 0 to 1. Every bit heavier shows, also near the stop.
static func reading(heft: float) -> float:
	return clampf(1.0 - exp(-2.2 * maxf(heft, 0.0) / FULL_HEFT), 0.0, 1.0)


# last: the heft in his book, 0 when the page is empty.
static func entry(heft: float, last: float) -> Dictionary:
	var found := "first"
	if last > 0.0:
		found = "heavier" if heft > last + SAME else ("lighter" if heft < last - SAME else "same")
		if heft >= last * MUCH_MORE:
			found = "much_heavier"
	return {"heft": heft, "found": found, "charged": found != "much_heavier"}


func weigh(heft: float) -> void:
	_aim = reading(heft)
	_hold = HOLD_S


# Steps in equal small pieces, so the beam swings alike at every frame rate.
func step(dt: float) -> void:
	_spare += dt
	while _spare >= STEP_S:
		_spare -= STEP_S
		_hold = maxf(0.0, _hold - STEP_S)
		if _hold == 0.0:
			_aim = REST
		_speed += ((_aim - beam) * STIFF - _speed * BRAKE) * STEP_S
		beam += _speed * STEP_S
		if beam < 0.0 or beam > 1.15:
			beam = clampf(beam, 0.0, 1.15)
			_speed *= -0.3
