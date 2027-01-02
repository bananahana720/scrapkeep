extends "res://tests/support/rule_breakers_yard.gd"
@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_call_argument", "unsafe_cast")

# Wrong Way Down and No Floor keep their promises: the ball is never slowed, stopped or turned, each asks for its moment
# of skill, and nothing goes on without end.

const Parts := preload("res://src/build/parts.gd")
const RuleEffect := preload("res://src/build/rule_breakers/effect.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _stand("rule_breakers_test")
	_offers()
	await _wall()
	await _floor()
	_arena()
	await _close()


func _offers() -> void:
	for id: String in ["wrong_way_down", "no_floor", "the_pot", "ramrod"]:
		for pilot: String in ["pylon_engineer", "line_splicer"]:
			_t.check("offer: a rare find can be %s for %s" % [id, pilot], id in Parts.offer_pool(pilot, ["rare"]), "")
		_t.check("offer: one of %s is enough" % id, Parts.stacked_out(id, [id]), "")
	# Each pilot can ram, jump, hit a wall and shoot, so a pilot's own kind of part makes none of the four rarer.
	for pilot: String in Parts.KITS:
		var pool: Array = Parts.offer_pool(pilot, ["rare"])
		var odds: Dictionary = Parts.slot_weights("rare", pilot, pool, {})["weights"]
		var all := 0.0
		for id: String in odds:
			all += odds[id]
		var four: Array = ["wrong_way_down", "no_floor", "the_pot", "ramrod"].map(func(id: String) -> float: return snappedf(odds.get(id, 0.0) / all, 0.001))
		_t.eq("offer: a rare card is as often one of the four for %s as for any other pilot" % pilot, four, [0.06, 0.06, 0.06, 0.06])
	_t.check("offer: nothing is on the ball before it is held", _game.build.rules.item("the_pot") == null, "")


func _wall() -> void:
	var it: Node3D = _hold("wrong_way_down")
	var pack := _crowd(12, 5.0)
	await _seconds(0.5)
	for enemy: Node3D in pack:
		enemy.hp = 9999.0
	var far := _block(_base + Vector3(0, 2, 18.0))
	var near := _block(_base + Vector3(0, 2, -18.0))
	_game.events.bumped.emit(_base + Vector3(0, 1, 16.9), Vector3(0, 0, -1), 6.0)
	_t.eq("wall: a soft touch does nothing", it.falling().size(), 0)
	var before: Vector3 = _game.player.state.velocity
	_game.events.bumped.emit(_base + Vector3(0, 1, 16.9), Vector3(0, 0, -1), 20.0)
	_t.check("wall: it takes hold of machines, up to its most", it.falling().size() > 2 and it.falling().size() <= int(it.p("most")), "%d" % it.falling().size())
	_t.check("wall: the ball feels nothing", (_game.player.state.velocity - before).length() < 0.01, "")
	var first: Node3D = it.falling()[0]
	var z: float = first.global_position.z
	it.turn_down(_base + Vector3(0, 1, 16.9), Vector3(0, 0, -1))
	_t.eq("wall: the same wall is no second swing", it.swings(), 1)
	await _seconds(0.12)
	var pulled: Array = it.falling().duplicate()
	_t.check("wall: they have all begun to tip over at once", pulled.all(func(enemy: Node3D) -> bool: return _leans(enemy) > 12.0 and _leans(enemy) < 60.0), "")
	await _seconds(0.38)
	_t.check("wall: they lie with their heads to it", pulled.all(func(enemy: Node3D) -> bool: return enemy.visual_root().global_basis.y.normalized().z > 0.8), "")
	_t.check("wall: they fall side by side, not to one spot", pulled.all(func(enemy: Node3D) -> bool: return absf(enemy.velocity.x) < 3.0), "%s" % [pulled.map(func(enemy: Node3D) -> float: return snappedf(enemy.velocity.x, 0.1))])
	_t.check("wall: they fall towards the wall", first.global_position.z > z + 2.0, "%.1f m" % (first.global_position.z - z))
	z = first.global_position.z
	it.turn_down(_base + Vector3(0, 1, -16.9), Vector3(0, 0, 1))
	_t.eq("wall: another wall while they fall is a swing", it.swings(), 2)
	await _seconds(0.6)
	_t.check("wall: they swing across to it", first.global_position.z < z - 4.0, "%.1f m" % (first.global_position.z - z))
	it.turn_down(_base + Vector3(0, 1, 16.9), Vector3(0, 0, -1))
	it.turn_down(_base + Vector3(0, 1, -16.9), Vector3(0, 0, 1))
	_t.eq("wall: three walls are the most", it.swings(), 3)
	await _seconds(it.p("seconds") + 0.1)
	_t.check("wall: the walls they fell on hurt them", first.hp < 9999.0, "%.0f lost" % (9999.0 - first.hp))
	_t.eq("wall: it lets go by itself", it.falling().size(), 0)
	it.turn_down(_base + Vector3(0, 1, 16.9), Vector3(0, 0, -1))
	_t.eq("wall: then it rests", it.swings(), 0)
	_t.check("wall: nothing stays let through the ball", await _none_held(pack), "")
	_t.check("wall: they stand up again", pack.all(func(enemy: Variant) -> bool: return not is_instance_valid(enemy) or _leans(enemy) < 45.0), "")
	await _seconds(it.p("rest"))
	_clear(pack)
	# The same by riding.
	pack = _crowd(6, 6.0)
	_game.player.reset_to(_base + Vector3(0, 0, 9), Vector3(0, 0, 24))
	var held := 0
	for i in ceili(0.8 * Engine.physics_ticks_per_second):
		await physics_frame
		held = maxi(held, it.falling().size())
	_t.check("wall: riding into a wall turns it", held > 2, "%d" % held)
	far.free()
	near.free()
	_clear(pack)
	_drop("wrong_way_down")


# Degrees between what is drawn of it and upright.
static func _leans(enemy: Node3D) -> float:
	return rad_to_deg(enemy.visual_root().global_basis.y.angle_to(Vector3.UP))


func _floor() -> void:
	var it: Node3D = _hold("no_floor")
	_game.player.reset_to(_base + Vector3(-4, 9, 0), Vector3(12, 0, 0))
	var pack := _crowd(8, 5.0)
	await _ticks(3)
	await _slam()
	_t.check("floor: a slam opens the moment to jump", it.window_left() > 0.0, "%.2f s" % it.window_left())
	_source.press["jump_pressed"] = true
	var top := 0.0
	var after := Vector3.ZERO
	for i in ceili(0.3 * Engine.physics_ticks_per_second):
		await physics_frame
		if _game.player.state.velocity.y > top:
			top = _game.player.state.velocity.y
			after = _flat(_game.player.state.velocity)
	_t.check("floor: slam and jump throws the ball as hard as its number says", it.throws == 1 and absf(top - it.p("throw_speed")) < 3.0, "%d throw, %.1f m/s" % [it.throws, top])
	_t.check("floor: it goes on the way it came, as fast as it came", after.distance_to(Vector3(12, 0, 0)) < 2.0, "%s" % after)
	_t.check("floor: machines go up with it", it.in_air().size() > 2 and it.in_air().size() <= int(it.p("most")), "%d" % it.in_air().size())
	await _seconds(3.5)
	_t.eq("floor: nobody is kept", it.in_air().size(), 0)
	_t.check("floor: nothing stays let through the ball", await _none_held(pack), "")
	_clear(pack)
	# Too late is a plain slam.
	_game.player.reset_to(_base + Vector3(0, 9, 0))
	await _ticks(3)
	await _slam()
	await _seconds(it.p("window") + 0.1)
	_source.press["jump_pressed"] = true
	await _seconds(0.2)
	_t.eq("floor: a late jump is only a jump", it.throws, 0)
	# Those over the ring come down where the ball does, the others do not.
	await _still()
	pack = _crowd(6, 3.0)
	await _seconds(0.5)
	it.throw_up()
	for enemy: Node3D in pack:
		enemy.hp = 9999.0
	await _seconds(0.5)
	var apart: Node3D = it.in_air()[0]
	apart.global_position += Vector3(it.p("catch_radius") + 4.0, 0, 0)
	_game.player.kit.slamming = true
	await _ticks(2)
	_game.player.kit.slamming = false
	_t.check("floor: a slam catches those over the ring", it.caught >= 2, "%d of %d" % [it.caught, pack.size()])
	_t.check("floor: and drives them down", pack.any(func(enemy: Node3D) -> bool: return enemy.velocity.y < -20.0), "")
	_t.check("floor: not the one beside it", apart.velocity.y > -20.0, "%.0f m/s" % apart.velocity.y)
	_t.check("floor: a catch earns the next throw", it.may_throw(), "")
	await _seconds(1.5)
	_t.check("floor: the ground hurts them", pack.any(func(enemy: Node3D) -> bool: return enemy.hp < 9999.0), "")
	it.throws = 1
	it.caught = 0
	_t.check("floor: without a catch there is no second throw", not it.may_throw(), "")
	it.throws = int(it.p("most_throws"))
	it.caught = 5
	_t.check("floor: nor a fourth", not it.may_throw(), "")
	# Turned round between the slam and the jump: the throw must not turn it back.
	it.forget()
	_game.player.kit.slam_velocity = Vector3(20, -40, 0)
	_game.events.slammed.emit(_base, 1.0, 1.0)
	_game.player.reset_to(_base + Vector3(0, 3, 0), Vector3(0, 0, 30))
	await _ticks(2)
	it.throw_up()
	await _ticks(2)
	after = _flat(_game.player.state.velocity)
	_t.check("floor: the throw neither turns nor slows the ball", after.distance_to(Vector3(0, 0, 30)) < 1.5, "%s" % after)
	_clear(pack)
	await _ticks(4)
	_drop("no_floor")


# Some Warden bodies have no weight of their own: they are left alone, without an error.
func _arena() -> void:
	var target: Node = load("res://src/boss/boss_target.gd").new()
	_t.eq("arena: a Warden's body is not thrown", RuleEffect.throwable(target, 99.0), false)
	target.free()
