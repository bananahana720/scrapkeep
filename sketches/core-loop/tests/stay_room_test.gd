# smoke: fixed-fps=60 (every wait is counted in physics frames; none reads the wall clock)
extends "res://tests/support/stay_company_rig.gd"
# guards: src/world/stay_place.gd _see_wave
# guards: src/world/director.gd landed note_landed

# What a stay asks of a crowded park (src/world/stay_place.gd): never more machines than there is room for. Each one that
# landed counts, also one broken at once, and a missing one is not forgotten when it could not be sent at first. The
# wheel says it: it stands still, without its plate, for as long as a hit would be refused for want of room.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start("stay_room_test")
	await _broken_at_once()
	await _refused_once()
	await _one_free()
	await _full_wheel()
	g.free()
	quit(t.verdict())


# A fresh stage with the ball at rest beside the place. These checks need no opening: nobody is held back in this park.
# The ball stays there for a moment before a step is raised, or the machines are called to where it entered the park.
func _fresh() -> Vector3:
	await _enter(5, true)
	var hit: Vector3 = _place().hit_at()
	var at := _on_ground([hit.x, hit.z + 12.0]) + Vector3.UP * 1.2
	await _hold(at, _hz(), 1.0, func(): return false)
	return at


func _free() -> int:
	var director = g.world.director
	# Who stays asked for more: that many over the park's own limit.
	return director.total_cap() + StayPlace.STAY_MORE - g.world.director_held() - director.arrivals.size()


# Leave this much room in the park, for some seconds: the rest is taken by machines on their way that never land in calm.
# The park's own that are on their way take as long, or each would leave its room behind.
func _leave_room(free: int, seconds: float) -> void:
	var director = g.world.director
	for arrival in director.arrivals:
		if not arrival.has("tag"):
			arrival.left = maxf(arrival.left, seconds)
	for i in _free() - free:
		director.arrivals.append({"kind": 0, "at": Vector2.ZERO, "left": seconds})


func _broken_at_once() -> void:
	var at := await _fresh()
	var count := int(_of(1).count)
	_place().raise()
	await _hold(at, _hz(), COME_S, func(): return _came(1).size() >= count)
	t.eq("they come", _came(1).size(), count)
	for enemy in _came(1):
		enemy.queue_free()
	t.eq("machines broken as they land are not sent again at once", await _hold(at, _hz(), 5.0, _on_the_way), -1.0)


# One finds no place to land, and just then the park has no room for another.
func _refused_once() -> void:
	var at := await _fresh()
	var director = g.world.director
	var count := int(_of(1).count)
	_place().raise()
	director.arrivals.erase(director.arrivals.filter(func(arrival): return arrival.has("tag"))[0])
	_leave_room(0, 2.5)
	await _hold(at, _hz(), 2.0, func(): return false)
	t.eq("one of them is missing, and nobody else can come", [_came(1).size(), _on_the_way()], [count - 1, false])
	await _hold(at, _hz(), COME_S, func(): return _came(1).size() >= count)
	t.eq("and it is not forgotten: it comes when there is room", _came(1).size(), count)


func _one_free() -> void:
	await _fresh()
	_leave_room(0, 5.0)
	t.check("a full park takes no step", not _place().raise() and _place().step == 0 and not _on_the_way())
	g.world.director.arrivals.pop_back()
	t.check("a step is raised when there is room for one machine", _place().raise())
	t.eq("and asks for that one only", g.world.director.arrivals.filter(func(arrival): return arrival.has("tag")).size(), 1)


func _full_wheel() -> void:
	var at := await _fresh()
	var axle := _place().find_child("Axle", true, false) as Node3D
	var idle := func(): return false
	# How many the park takes grows with time, so it is filled again every tick.
	var full := func():
		_leave_room(0, 0.5)
		return false
	t.check("the wheel turns while there is room", await _turned(axle, at, idle) > 0.3 and _place().can_raise())
	await _hold(at, _hz(), 0.5, full)
	var turned := await _turned(axle, at, full)
	t.check("it stands still while the park is full", turned == 0.0 and not _place().can_raise(), "%.2f rad, room %d" % [turned, _free()])
	t.eq("but no plate closes it: a hit will count again", _place().closed(), 0.0)
	await _hold(at, _hz(), 1.0, idle)
	t.check("and it turns again when there is room", await _turned(axle, at, idle) > 0.3 and _place().can_raise(), "room %d" % _free())


# How far the wheel turns in a second.
func _turned(axle: Node3D, at: Vector3, each_tick: Callable) -> float:
	var before := axle.rotation.z
	await _hold(at, _hz(), 1.0, each_tick)
	return absf(angle_difference(before, axle.rotation.z))
