# smoke: fixed-fps=60 (every wait is counted in physics frames; none reads the wall clock)
extends "res://tests/support/stay_company_rig.gd"

# What a stay asks of a crowded park (src/world/stay_place.gd): never more machines than there is room for. Each one that
# landed counts, also one broken at once, and a missing one is not forgotten when it could not be sent at first.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start("stay_room_test")
	await _broken_at_once()
	await _refused_once()
	await _one_free()
	g.free()
	quit(t.verdict())


func _broken_at_once() -> void:
	var at := await _beside(5)
	var count := int(_of(1).count)
	_place().raise()
	await _hold(at, _hz(), COME_S, func(): return _came(1).size() >= count)
	t.eq("they come", _came(1).size(), count)
	for enemy in _came(1):
		enemy.queue_free()
	t.eq("machines broken as they land are not sent again at once", await _hold(at, _hz(), 5.0, _on_the_way), -1.0)


# One finds no place to land, and just then nobody else can be sent.
func _refused_once() -> void:
	var at := await _beside(5)
	var director = g.world.director
	var count := int(_of(1).count)
	_place().raise()
	director.arrivals.erase(director.arrivals.filter(func(arrival): return arrival.has("tag"))[0])
	var field: Rect2 = director.play_rect
	director.play_rect = Rect2()
	await _hold(at, _hz(), 2.0, func(): return false)
	director.play_rect = field
	t.eq("one of them is missing", _came(1).size(), count - 1)
	await _hold(at, _hz(), COME_S, func(): return _came(1).size() >= count)
	t.eq("and it is not forgotten when it could not be sent at first", _came(1).size(), count)


func _one_free() -> void:
	var at := await _beside(5)
	var director = g.world.director
	var limit: int = director.total_cap()
	director.arrivals.clear()
	for i in limit * 2:
		if g.world.director_held() >= limit - 1:
			break
		var way := Vector2.from_angle(i * 2.4) * 45.0
		var spot := _on_ground([at.x + way.x, at.z + way.y])
		if spot.y > g.ctx.terrain.map().sky_below():
			g.ctx.spawner.spawn_enemy("chaser", spot + Vector3.UP * 2.0)
	var held: int = g.world.director_held()
	t.check("a step is raised when there is room for one machine", held == limit - 1 and _place().raise(), "%d of %d" % [held, limit])
	t.eq("and asks for that one only", director.arrivals.size(), 1)
