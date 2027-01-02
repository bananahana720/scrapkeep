extends RefCounted

# A blink carries the ball further in one step than it can roll, yet it went all the way. Everything that watches where
# the ball goes asks here, so that no place takes a blink for a ball that was put down elsewhere.

# With a crowd alive, some places look only at every sixth tick.
const LOOKS_EVERY := 6

static var _from := Vector3.INF
static var _to := Vector3.INF
static var _tick := -1


static func blinked(from: Vector3, to: Vector3) -> void:
	_from = from
	_to = to
	_tick = Engine.get_physics_frames()


static func put_down() -> void:
	_tick = -1


static func reset_for_tests() -> void:
	_from = Vector3.INF
	_to = Vector3.INF
	_tick = -1


# Whether the ball went from `was` to `now` on its own way. `most` is the furthest it can roll between two looks.
static func rolled(was: Vector3, now: Vector3, most: float) -> bool:
	return was.is_finite() and (was.distance_to(now) <= most or by_blink(was, now, most))


static func by_blink(was: Vector3, now: Vector3, most: float) -> bool:
	return (_tick >= 0 and Engine.get_physics_frames() - _tick <= LOOKS_EVERY and was.distance_to(_from) <= most
		and now.distance_to(_to) <= most and was.distance_to(now) > most)
