extends RefCounted

# A blink carries the ball further in one step than it can roll, yet it went all the way. What watches where the ball
# goes asks here, so that it takes no blink for a ball that was put down elsewhere.

# With a crowd alive, some places look only at every sixth tick. Two blinks fit in between.
const LOOKS_EVERY := 6

static var _blinks: Array[Blink] = []


class Blink:
	var from: Vector3
	var to: Vector3
	var tick: int

	func _init(went_from: Vector3, went_to: Vector3, at_tick: int) -> void:
		from = went_from
		to = went_to
		tick = at_tick


static func blinked(from: Vector3, to: Vector3) -> void:
	var now := Engine.get_physics_frames()
	while not _blinks.is_empty() and now - _blinks[0].tick > LOOKS_EVERY:
		_blinks.pop_front()
	_blinks.append(Blink.new(from, to, now))


static func put_down() -> void:
	_blinks.clear()


static func reset_for_tests() -> void:
	_blinks.clear()


# Whether the ball went from `was` to `now` on its own way. `most` is the furthest it can roll between two looks. Who
# keeps the places in a space of their own says which.
static func rolled(was: Vector3, now: Vector3, most: float, space := Transform3D.IDENTITY) -> bool:
	return was.is_finite() and (was.distance_to(now) <= most or by_blink(was, now, most, space))


# Whether it took a blink, or two in a row, to come that far.
static func by_blink(was: Vector3, now: Vector3, most: float, space := Transform3D.IDENTITY) -> bool:
	if _blinks.is_empty() or was.distance_to(now) <= most:
		return false
	var left := false
	for blink in _blinks:
		if Engine.get_physics_frames() - blink.tick > LOOKS_EVERY:
			continue
		left = left or (space * was).distance_to(blink.from) <= most
		if left and (space * now).distance_to(blink.to) <= most:
			return true
	return false


# Whether the ball blinked in the last `ticks` ticks, however short: its speed over them says nothing about its roll.
static func blinked_in(ticks: int) -> bool:
	return not _blinks.is_empty() and Engine.get_physics_frames() - _blinks[-1].tick < ticks
