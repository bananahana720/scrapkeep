extends RefCounted

# Ends a wait in which nothing gets done any more. Whoever waits tells it once a picture how far things are. As long as
# that changes, the wait may go on for any time. While the graphics driver compiles, something does get done, so that
# time counts for a part only. Once it is over it stays over until the next start.

const LIMIT_S := 30.0
# One standing picture says little about whether work goes on, however long it stands.
const LONGEST_PICTURE_S := 1.0
const BUSY_SHARE := 0.15

var limit_s := LIMIT_S
var _seen := []
var _still_s := 0.0
var _asked_usec := 0
var _over := false


func start() -> void:
	_seen = []
	_still_s = 0.0
	_over = false


# True once `how_far` has been the same for the whole limit.
func is_over(how_far: Array, driver_busy := false) -> bool:
	if _over:
		return true
	var now := Time.get_ticks_usec()
	if how_far != _seen:
		_seen = how_far
		_still_s = 0.0
	else:
		_still_s += minf((now - _asked_usec) / 1000000.0, LONGEST_PICTURE_S) * (BUSY_SHARE if driver_busy else 1.0)
	_asked_usec = now
	_over = _still_s >= limit_s
	if _over:
		push_warning("Nothing moved for %d s, so the wait ends: %s" % [int(limit_s), how_far])
	return _over
