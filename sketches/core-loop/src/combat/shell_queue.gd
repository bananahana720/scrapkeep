extends RefCounted

# One blow can beat a whole crowd. Every machine is dead, counted and paid in that very tick, but taking its body apart
# costs the most of all, and a wreck stands still for its first moment anyway. So the first one comes apart at once, and
# the others stand there as they were struck and come apart in the next ticks, a few in each. Their last second runs from
# the blow, so nobody breaks up later than before.

const A_TICK := 4

static var _tick := -1
static var _due: Array[Array] = []


# Whether this body waits for its turn. `apart` takes the seconds it has waited.
static func waits(body: Node3D, apart: Callable) -> bool:
	if not body.is_inside_tree():
		return false
	var tick := Engine.get_physics_frames()
	if tick != _tick:
		_tick = tick
		return false
	_due.append([body, apart, tick, false])
	var turn := body.get_tree().physics_frame
	if not turn.is_connected(_next):
		@warning_ignore("return_value_discarded")
		turn.connect(_next)
	return true


# Whether it waits. If so it has its turn before all that did not ask, and behind those that did.
static func goes_first(body: Node3D) -> bool:
	for i in _due.size():
		if _due[i][0] == body:
			if not _due[i][3]:
				var row: Array = _due.pop_at(i)
				row[3] = true
				var place := 0
				while place < _due.size() and _due[place][3]:
					place += 1
				_due.insert(place, row)
			return true
	return false


static func waiting() -> int:
	return _due.size()


static func _next() -> void:
	var left := A_TICK
	while left > 0 and not _due.is_empty():
		var row: Array = _due.pop_front()
		var body: Variant = row[0]
		if is_instance_valid(body) and (body as Node).is_inside_tree() and not (body as Node).is_queued_for_deletion():
			(row[1] as Callable).call(float(Engine.get_physics_frames() - int(row[2])) / Engine.physics_ticks_per_second)
			left -= 1
	if _due.is_empty():
		(Engine.get_main_loop() as SceneTree).physics_frame.disconnect(_next)


static func reset_for_tests() -> void:
	_tick = -1
	_due.clear()
