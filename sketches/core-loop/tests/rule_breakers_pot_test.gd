extends "res://tests/support/rule_breakers_yard.gd"
@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_call_argument", "unsafe_cast")

# The Pot keeps its promises: the ball rolls on through its boulder, the scrap in it is paid, and the other rule-breaking
# items throw it about. Taken off, they leave the game as it was.

const Flow := preload("res://src/core/flow.gd")

# A wide level place, with nothing for the boulder to bank off.
const LEVEL := Vector2(14.0, -385.0)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _stand("rule_breakers_pot_test")
	await _pot()
	await _together()
	await _squash()
	await _driven_down()
	await _close()


func _pot() -> void:
	var it: Node3D = _hold("the_pot")
	await _still()
	it.take(_base + Vector3(0, 0, 14), 500)
	_t.eq("pot: it holds no more than its full worth", it.worth, int(it.p("full")))
	_t.eq("pot: what does not fit is left to the ball", it.take(_base, 9), 0)
	await _seconds(1.0)
	_game.player.reset_to(Vector3(it.global_position.x, _base.y, it.global_position.z - 12.0), Vector3(0, 0, 24))
	var slowest := 99.0
	for i in ceili(0.7 * Engine.physics_ticks_per_second):
		await physics_frame
		slowest = minf(slowest, _game.player.planar_velocity().length())
	_t.check("pot: the ram sends it off faster than the ball", it.speed.length() > 24.0 * 1.1, "%.1f" % it.speed.length())
	_t.check("pot: the ball rolls on through", slowest > 24.0 * 0.8, "%.1f m/s" % slowest)
	_t.eq("pot: a hard ram breaks a hoop", it.hoops, int(it.p("hoops")) - 1)
	# One that lands on the ball: the boulder is the one that moves.
	it.global_position = _game.player.ball_position() + Vector3(0.5, 0.3, 0)
	it.speed = Vector3.ZERO
	await _ticks(2)
	var deepest: float = it.radius() + 1.0 - it.global_position.distance_to(_game.player.ball_position())
	_t.check("pot: it never swallows the ball", deepest < 0.8, "%.2f m at most" % deepest)
	var eye: Vector3 = root.get_camera_3d().global_position
	var ball: Vector3 = _game.player.ball_position()
	it.global_position = ball + (eye - ball).normalized() * (it.radius() + 2.0)
	it.speed = Vector3.ZERO
	await _ticks(1)
	_t.eq("pot: before the eye it never hides the ball", it.seen_through(), true)
	# The last hoop: the next thing it hits bursts it.
	await _still()
	var pack := _crowd(3, 2.0, Vector3(0, 0, 20))
	await _seconds(0.4)
	for enemy: Node3D in pack:
		enemy.hp = 9999.0
	it.global_position = _base + Vector3(0, it.radius(), 8)
	it.speed = Vector3(0, 0, 30)
	it.hoops = 0
	await _seconds(0.9)
	_t.eq("pot: with no hoop left it bursts on what it hits", it.worth, 0)
	_t.check("pot: and the burst hurts more than one", pack.filter(func(enemy: Node3D) -> bool: return enemy.hp < 9999.0).size() >= 2, "")
	_clear(pack)
	# A slam beside a full one pays half as much again. What the logbook pays for a discovery in between is not the pot's.
	var found := [0]
	var count_find := func(_id: String, _category: String, _first: bool) -> void: found[0] += Flow.BURST_PER_STAGE * _game.run.stage
	_game.events.synergy_discovered.connect(count_find)
	for full: bool in [true, false]:
		it.take(_base + Vector3(3, 0, 0), 500 if full else 60)
		var had: int = it.worth
		_game.build.scrap.clear()
		_game.events.slammed.emit(it.global_position + Vector3(2, 0, 0), 1.0, 1.0)
		_t.eq("pot: a slam beside it bursts it", it.worth, 0)
		var purse: int = _game.run.scrap
		found[0] = 0
		await _seconds(0.2)
		var paid: int = _lying() + _game.run.scrap - purse - int(found[0])
		_t.check("pot: a %s one pays what it says" % ("full" if full else "small"), absi(paid - roundi(had * (it.p("full_bonus") if full else 1.0))) <= 2, "%d for %d" % [paid, had])
	_game.events.synergy_discovered.disconnect(count_find)
	it.take(_base + Vector3(0, 0, 25), 60)
	_game.events.slammed.emit(_base, 1.0, 1.0)
	_t.eq("pot: a slam far off leaves it alone", it.worth, 60)
	_game.build.scrap.clear()
	var before: int = _game.run.scrap
	_game.events.stage_cleared.emit(_game.run.stage)
	_t.eq("pot: leaving the park pays what it holds", _game.run.scrap - before, 60)
	it.take(_base + Vector3(0, 0, 14), 60)
	_game.events.stage_entered.emit(_game.run.stage, true)
	_t.eq("pot: a new try starts without the old boulder", it.worth, 0)
	_drop("the_pot")
	_t.eq("pot: taken off, scrap goes to the ball again", _game.build.rules.take_scrap(_base, 9), 0)


# What one item throws about, the others throw on: no pair needs a rule of its own.
func _together() -> void:
	var pot: Node3D = _hold("the_pot")
	var wall: Node3D = _hold("wrong_way_down")
	var spring: Node3D = _hold("no_floor")
	await _still()
	pot.take(_base + Vector3(0, 0, 4), 500)
	await _ticks(3)
	wall.turn_down(_base + Vector3(0, 1, 16.9), Vector3(0, 0, -1))
	await _seconds(0.2)
	_t.check("both: the boulder falls onto the wall too", pot.speed.z > 10.0, "%.1f m/s" % pot.speed.z)
	pot.speed = Vector3.ZERO
	wall.forget()
	spring.throw_up()
	await _ticks(2)
	_t.check("both: the boulder goes up with the pack", pot.speed.y > 15.0, "%.1f m/s" % pot.speed.y)
	for id: String in ["the_pot", "wrong_way_down", "no_floor"]:
		_drop(id)
	_t.check("both: taken off, nothing is left on the ball", _game.player.pod_mount().get_children().all(func(node: Node) -> bool: return node.is_queued_for_deletion() or not (node.name.contains("PlumbLine") or node.name.contains("SpringCollar"))), "")


# The boulder and a wall: each ram that sends it back keeps the wall down, and a boulder nobody rams ends it.
func _squash() -> void:
	var pot: Node3D = _hold("the_pot")
	var wall: Node3D = _hold("wrong_way_down")
	var yard := _base
	_base = _game.ctx.terrain.drop_point(LEVEL.x, LEVEL.y, 1.1)
	var block := _block(_base + Vector3(18.0, 2, 0))
	block.rotation.y = PI / 2.0
	await _still()
	pot.take(_base + Vector3(9, 0, 0), 500)
	await _seconds(0.8)
	# They come for the ball, so they stand there only now.
	var pack := _crowd(5, 2.5, Vector3(13.0, 0, 0))
	var thrower: Node3D = _game.ctx.spawner.spawn_enemy("bola_thrower", _base + Vector3(14.0, 0.5, 2.0))
	pack.append(thrower)
	for enemy: Node3D in pack:
		enemy.hp = 9999.0
	await _serve(pot)
	_t.eq("squash: a rammed boulder turns the wall it strikes", wall.swings(), 1)
	_t.eq("squash: that is the first volley", wall.volleys(), 1)
	_t.check("squash: the pack falls to it", wall.falling().size() >= 3, "%d" % wall.falling().size())
	await _ticks(20)
	_t.check("squash: the boulder comes back free", pot.speed.x < -10.0, "%.1f m/s" % pot.speed.x)
	await _seconds(0.3)
	var fell := {}
	var count := func(enemy: Node3D, _at: Vector3, normal: Vector3, _speed: float) -> void:
		if normal.x < -0.7:
			fell[enemy] = true
	await _serve(pot)
	_t.eq("squash: sent again in time it goes on", wall.volleys(), 2)
	await _ticks(8)
	_t.check("squash: and shakes them off the wall", pack.any(func(enemy: Node3D) -> bool: return enemy.velocity.x < -6.0), "")
	_game.events.enemy_walled.connect(count)
	await _seconds(0.9)
	_game.events.enemy_walled.disconnect(count)
	_t.check("squash: they fall on it again", fell.size() >= 2, "%d" % fell.size())
	_t.check("squash: and none of them can strike meanwhile", thrower in wall.falling() and thrower.stunned() and not thrower.is_telegraphing(), "")
	pot.speed = Vector3(25, 0, 0)
	pot.global_position = _base + Vector3(12, 1, 0)
	await _seconds(0.4)
	_t.eq("squash: one that nobody rammed is no volley", wall.volleys(), 2)
	await _seconds(wall.p("volley_seconds"))
	_t.eq("squash: too late and the wall lets go", wall.falling().size(), 0)
	await _serve(pot)
	_t.eq("squash: and then it rests", wall.volleys(), 0)
	await _seconds(wall.p("rest"))
	pot.forget()
	pot.take(_base + Vector3(9, 0, 0), 500)
	pot.hoops = 1
	await _seconds(0.4)
	await _serve(pot)
	await _ticks(3)
	_t.eq("squash: the last hoop goes off on the wall", pot.worth, 0)
	block.free()
	_clear(pack)
	_drop("wrong_way_down")
	_drop("the_pot")
	_base = yard


# Rams it at the wall, and waits until it is there.
func _serve(pot: Node3D) -> void:
	if pot.worth <= 0:
		pot.take(_base + Vector3(9, 0, 0), 500)
	pot.global_position = _base + Vector3(9, pot.radius(), 0)
	pot.speed = Vector3.ZERO
	_game.player.reset_to(_base + Vector3(9.0 - pot.radius() - 1.3, 0, 0), Vector3(24, 0, 0))
	for i in Engine.physics_ticks_per_second:
		await physics_frame
		if pot.worth <= 0 or pot.speed.x < 0.0:
			break
	_game.player.reset_to(_base + Vector3(-6, 0, 0))


func _driven_down() -> void:
	var pot: Node3D = _hold("the_pot")
	var rod: Node3D = _hold("ramrod")
	await _still()
	pot.take(_base + Vector3(0, 0, 6), 500)
	await _seconds(0.9)
	_game.player.reset_to(_base + Vector3(0, 0, 6.0 - pot.radius() - 1.3), Vector3(0, 0, 24))
	await _ticks(3)
	_t.check("both: ramming the boulder loads the gun", rod.loaded(), "")
	pot.global_position = _base + Vector3(0, 14, 9)
	pot.smash(Vector3.DOWN * 30.0)
	await _ticks(5)
	_t.check("both: driven down it holds until it lands", pot.worth > 0, "")
	await _seconds(0.7)
	_t.eq("both: and goes off there", pot.worth, 0)
	_drop("the_pot")
	_drop("ramrod")
