# smoke: solo (bodies are timed tick by tick)
extends "res://tests/trough_wreck_test.gd"

# Halves of the Flume's trough come down on enemies in the running game.
# (a) the half goes to pieces, so nothing solid lands on a body;
# (b) no body leaves the spot faster than 30 m/s;
# (c) the enemy is beaten as if the player had smashed it: it counts as a kill and leaves its scrap.

const KIND := "boom_tender"
const SPANS: Array[int] = [0, 2, 5, 6, 7]
const MOST_MPS := 30.0
const SEE_S := 0.8
# The player looks on from here, metres to the side.
const LOOKS_ON_M := 45.0


func _run() -> void:
	_t = preload("res://tests/support/t.gd").new("trough_crush_test")
	await _boot()
	await _build()
	for i in SPANS:
		await _on_enemies(i)
	await _leave()


func _on_enemies(i: int) -> void:
	var halves := range(1 if _is_bridge(i) else 2)
	var spots := halves.map(func(half: int) -> Vector3: return _on_ground(_course.trough.line.at(_middle(i, half))))
	_game.player.reset_to(_on_ground(spots[0] + _course.trough.line.side(_middle(i, 0)) * LOOKS_ON_M), Vector3.ZERO)
	var kills := []
	var count := func(kind: String, _at: Vector3, scrap: int) -> void: kills.append([kind, scrap])
	_game.events.enemy_killed.connect(count)
	var bodies := spots.map(func(at: Vector3) -> Node3D: return _game.combat.spawn_enemy(KIND, at))
	_drop(i)
	var hz := Engine.physics_ticks_per_second
	var landed := halves.map(func(_half: int) -> int: return -1)
	var fastest := 0.0
	for tick in int(FALL_S * hz):
		var was := bodies.map(func(body) -> Vector3: return body.global_position if is_instance_valid(body) else Vector3.INF)
		await physics_frame
		for half: int in halves:
			var node: Node3D = _pieces(i, half)[0]
			if landed[half] < 0 and (not node.visible or _solid(_pieces(i, half)[1])):
				landed[half] = tick
			if not is_instance_valid(bodies[half]):
				continue
			if landed[half] < 0:
				bodies[half].global_position = Vector3(spots[half].x, bodies[half].global_position.y, spots[half].z)
			elif tick > landed[half]:
				fastest = maxf(fastest, was[half].distance_to(bodies[half].global_position) * hz)
		if not landed.has(-1) and tick > landed.max() + SEE_S * hz:
			break
	_game.events.enemy_killed.disconnect(count)
	var name := "span %d: " % i
	_t.check(name + "the halves go to pieces over the enemies", halves.all(func(half: int) -> bool: return not _pieces(i, half)[0].visible and not _solid(_pieces(i, half)[1])))
	_t.check(name + "no body leaves faster than 30 m/s", fastest < MOST_MPS, "%.0f m/s" % fastest)
	_t.check(name + "each is a kill with its scrap", kills.size() == bodies.size() and kills.all(func(k: Array) -> bool: return k[0] == KIND and k[1] > 0), str(kills))
