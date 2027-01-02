extends "res://tests/support/rule_breakers_yard.gd"
@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_call_argument", "unsafe_cast")

# Two rule-breaking items in one hand. A wall that is down is down for the other item too: No Floor throws the pack off it
# and drives it back into it, and the Ramrod's shot goes past those that fall already and turns the next wall down.
# guards: src/combat/crew_fitter.gd redirect_knock

const LEVEL := Vector2(14.0, -385.0)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _stand("rule_breakers_pairs_test")
	_base = _game.ctx.terrain.drop_point(LEVEL.x, LEVEL.y, 1.1)
	var near_wall := _block(_base + Vector3(18.0, 2, 0))
	near_wall.rotation.y = PI / 2.0
	var side_wall := _block(_base + Vector3(0, 2, 17.0))
	await _off_the_wall()
	await _off_the_second_wall()
	await _with_the_boulder()
	await _fitter_at_work()
	await _past_the_falling()
	near_wall.free()
	side_wall.free()
	await _close()


func _row(count: int) -> Array[Node3D]:
	var pack: Array[Node3D] = []
	for i in count:
		pack.append(_game.ctx.spawner.spawn_enemy("chaser", _game.ctx.terrain.drop_point(_base.x + 9.0, _base.z - 4.0 + 2.5 * i, 0.5)))
	for enemy: Node3D in pack:
		enemy.set("hp", 9999.0)
	return pack


# The least that any of them was hurt since it was made whole.
static func _least(pack: Array[Node3D]) -> float:
	return pack.map(func(enemy: Node3D) -> float: return 9999.0 - enemy.get("hp")).min()


func _off_the_wall() -> void:
	var wall: Node3D = _hold("wrong_way_down")
	var floor_item: Node3D = _hold("no_floor")
	var hurt: Array[float] = []
	for wait: float in [0.15, 0.8]:
		await _still()
		var pack := _row(4)
		await _ticks(3)
		wall.turn_down(_base + Vector3(16.9, 1, 0), Vector3.LEFT)
		_t.eq("off: the pack falls to the wall", wall.falling().size(), 4)
		await _seconds(0.4)
		var x: float = pack.map(func(enemy: Node3D) -> float: return enemy.global_position.x).max()
		floor_item.throw_up()
		_t.check("off: a jumped slam lifts nobody off the ground now", floor_item.in_air().is_empty(), "")
		await _seconds(wait)
		_t.check("off: they fly out from the wall", pack.all(func(enemy: Node3D) -> bool: return enemy.global_position.x < x - wait * 15.0), "")
		for enemy: Node3D in pack:
			enemy.set("hp", 9999.0)
		await _slam()
		_t.eq("off: the slam up there drives them all back", floor_item.caught, 4)
		await _seconds(1.2)
		hurt.append(_least(pack))
		_t.check("off: it strikes each of them", hurt[-1] > 0.0, "%.0f" % hurt[-1])
		wall.forget()
		floor_item.forget()
		_clear(pack)
		await _ticks(3)
	_t.check("off: harder from further out", hurt[1] > hurt[0] * 1.3, "%.0f after %.0f" % [hurt[1], hurt[0]])
	# Nobody slams: they come back to the wall by themselves and it lets go.
	await _still()
	var left := _row(3)
	await _ticks(3)
	wall.turn_down(_base + Vector3(16.9, 1, 0), Vector3.LEFT)
	await _seconds(0.3)
	floor_item.throw_up()
	await _seconds(3.6)
	_t.check("off: without a slam it ends by itself", wall.falling().is_empty() and not wall.lifted(), "")
	_clear(left)
	_drop("no_floor")
	_drop("wrong_way_down")
	await _ticks(3)


# They come to a second wall faster than they are thrown off it, and still they turn round.
func _off_the_second_wall() -> void:
	var wall: Node3D = _hold("wrong_way_down")
	for wait: float in [0.35, 0.45]:
		await _still()
		var pack := _row(4)
		await _ticks(3)
		wall.turn_down(_base + Vector3(16.9, 1, 0), Vector3.LEFT)
		await _seconds(0.25)
		wall.turn_down(_base + Vector3(0, 1, 15.9), Vector3.FORWARD)
		await _seconds(wait)
		wall.lift(30.0)
		await _seconds(0.9)
		_t.check("second: they are thrown off that one too", pack.all(func(enemy: Node3D) -> bool: return enemy.global_position.z < _base.z + 4.0), "")
		for enemy: Node3D in pack:
			enemy.set("hp", 9999.0)
		_t.eq("second: and all are driven back", wall.drive(), 4)
		await _seconds(1.6)
		_t.check("second: from far out they still get there", _least(pack) > 60.0, "%.0f" % _least(pack))
		wall.forget()
		_clear(pack)
		await _ticks(3)
	_drop("wrong_way_down")


# The boulder keeps out of it unless the ball sends it.
func _with_the_boulder() -> void:
	var wall: Node3D = _hold("wrong_way_down")
	var pot: Node3D = _hold("the_pot")
	await _still()
	pot.take(_base + Vector3(6, 0, 8), 60)
	await _seconds(0.6)
	var pack := _row(4)
	await _ticks(3)
	wall.turn_down(_base + Vector3(16.9, 1, 0), Vector3.LEFT)
	await _seconds(0.4)
	wall.lift(30.0)
	await _seconds(0.7)
	for enemy: Node3D in pack:
		enemy.set("hp", 9999.0)
	wall.drive()
	await _seconds(1.5)
	_t.eq("boulder: it starts no game of its own", wall.volleys(), 0)
	_t.check("boulder: and takes nothing off the blow", _least(pack) > 90.0, "%.0f" % _least(pack))
	pot.forget()
	_clear(pack)
	_drop("the_pot")
	_drop("wrong_way_down")
	await _ticks(3)


# A fitter at work holds on, whether it is pushed or turned round. On its way there it goes with the others.
func _fitter_at_work() -> void:
	var wall: Node3D = _hold("wrong_way_down")
	await _still()
	var pack := _row(2)
	var fitter: Node3D = _game.ctx.spawner.spawn_enemy("crew_fitter", _base + Vector3(9, 2, 4))
	pack.append(fitter)
	for at_work: bool in [false, true]:
		fitter.assign("test", fitter.global_position)
		if at_work:
			fitter.fit_state = fitter.State.FITTING
		wall.turn_down(_base + Vector3(16.9, 1, 0), Vector3.LEFT)
		_t.check("fitter: the wall has hold of it", fitter in wall.falling(), "")
		var was: int = fitter.knocks
		wall.lift(30.0)
		_t.eq("fitter: %s" % ("at work it is not turned round" if at_work else "on its way it is thrown along"), fitter.knocks - was, 0 if at_work else 1)
		wall.forget()
		await _ticks(3)
	_clear(pack)
	_drop("wrong_way_down")
	await _ticks(3)


func _past_the_falling() -> void:
	var wall: Node3D = _hold("wrong_way_down")
	var rod: Node3D = _hold("ramrod")
	await _still()
	_game.camera.yaw = PI
	_game.camera.pitch = -0.1
	await _seconds(0.5)
	var pack: Array[Node3D] = []
	for i in 5:
		pack.append(_game.ctx.spawner.spawn_enemy("chaser", _game.ctx.terrain.drop_point(_base.x, _base.z + 3.5 + 2.2 * i, 0.5)))
	for enemy: Node3D in pack:
		enemy.set("hp", 9999.0)
	await _ticks(2)
	rod.load_round(20.0)
	rod.fire()
	_t.check("past: a crowd that stands stops the shot before the wall", await _flown(rod) and wall.swings() == 0, "%d" % wall.swings())
	_clear(pack)
	await _ticks(3)
	pack.clear()
	for i in 5:
		pack.append(_game.ctx.spawner.spawn_enemy("chaser", _game.ctx.terrain.drop_point(_base.x, _base.z + 3.5 + 2.2 * i, 0.5)))
	for enemy: Node3D in pack:
		enemy.set("hp", 9999.0)
	await _ticks(2)
	wall.turn_down(_base + Vector3(16.9, 1, 0), Vector3.LEFT)
	rod.load_round(20.0)
	rod.fire()
	_t.check("past: those that fall let it through, and the next wall is down", await _flown(rod) and wall.swings() == 2, "%d" % wall.swings())
	_t.check("past: it grazes them on its way", _least(pack) > 0.0, "%.0f" % _least(pack))
	_clear(pack)
	_drop("ramrod")
	_drop("wrong_way_down")


func _flown(rod: Node3D) -> bool:
	while rod.in_flight():
		await physics_frame
	return true
