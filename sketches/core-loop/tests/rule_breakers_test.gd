extends SceneTree
@warning_ignore_start("untyped_declaration", "unsafe_method_access", "unsafe_property_access", "return_value_discarded", "unsafe_call_argument", "unsafe_cast")

# The rule-breaking items keep their promises: the ball is never slowed, stopped or turned, each asks for its moment of
# skill, nothing goes on without end, and taken off they leave the game as it was.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const Parts := preload("res://src/build/parts.gd")
const RuleEffect := preload("res://src/build/rule_breakers/effect.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("rule_breakers_test")
var _game: Game
var _source := Intent.Scripted.new()
var _base := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = int(AppShell.flag_value("--hz=", "90", true))
	_game = Game.new()
	_game.test_mode = true
	if _game.table == "":
		_game.table = "park"
	root.add_child(_game)
	await process_frame
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _ticks(8)
	_game.ctx.calm = true
	# The run begins with a drop from high up: put the ball down first.
	var at: Vector3 = _game.player.ball_position()
	_base = _game.ctx.terrain.drop_point(at.x, at.z, 1.1)
	_game.player.reset_to(_base)
	await _seconds(0.5)
	_offers()
	await _wall()
	await _floor()
	await _pot()
	await _together()
	_arena()
	_game.queue_free()
	await process_frame
	quit(_t.verdict())


func _offers() -> void:
	for id: String in ["wrong_way_down", "no_floor", "the_pot", "ramrod"]:
		for pilot: String in ["pylon_engineer", "line_splicer"]:
			_t.check("offer: a rare find can be %s for %s" % [id, pilot], id in Parts.offer_pool(pilot, ["rare"]), "")
		_t.check("offer: one of %s is enough" % id, Parts.stacked_out(id, [id]), "")
	_t.check("offer: nothing is on the ball before it is held", _game.build.rules.item("the_pot") == null, "")


func _hold(id: String) -> Node3D:
	_game.run.add_part(id, "test")
	_game.build.recompute()
	return _game.build.rules.item(id)


func _drop(id: String) -> void:
	_game.run.parts.erase(id)
	_game.build.recompute()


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
	await _seconds(0.5)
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
	# A slam beside a full one pays half as much again.
	for full: bool in [true, false]:
		it.take(_base + Vector3(3, 0, 0), 500 if full else 60)
		var had: int = it.worth
		_game.build.scrap.clear()
		_game.events.slammed.emit(it.global_position + Vector3(2, 0, 0), 1.0, 1.0)
		_t.eq("pot: a slam beside it bursts it", it.worth, 0)
		var purse: int = _game.run.scrap
		await _seconds(0.2)
		var paid: int = _lying() + _game.run.scrap - purse
		_t.check("pot: a %s one pays what it says" % ("full" if full else "small"), absi(paid - roundi(had * (it.p("full_bonus") if full else 1.0))) <= 2, "%d for %d" % [paid, had])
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
	await _ticks(3)
	_t.check("both: the boulder falls onto the wall too", pot.speed.z > 10.0, "%.1f m/s" % pot.speed.z)
	pot.speed = Vector3.ZERO
	wall.forget()
	spring.throw_up()
	await _ticks(2)
	_t.check("both: the boulder goes up with the pack", pot.speed.y > 15.0, "%.1f m/s" % pot.speed.y)
	for id: String in ["the_pot", "wrong_way_down", "no_floor"]:
		_drop(id)
	_t.check("both: taken off, nothing is left on the ball", _game.player.pod_mount().get_children().all(func(node: Node) -> bool: return node.is_queued_for_deletion() or not (node.name.contains("PlumbLine") or node.name.contains("SpringCollar"))), "")


# Some Warden bodies have no weight of their own: they are left alone, without an error.
func _arena() -> void:
	var target: Node = load("res://src/boss/boss_target.gd").new()
	_t.eq("arena: a Warden's body is not thrown", RuleEffect.throwable(target, 99.0), false)
	target.free()


func _lying() -> int:
	var sum := 0
	for piece: Array in _game.build.scrap.lying():
		if piece[0] != "plate":
			sum += int(piece[4])
	return sum


func _slam() -> void:
	var slams := [0]
	var count := func(_at: Vector3, _s: float, _f: float) -> void: slams[0] += 1
	_game.events.slammed.connect(count)
	_source.hold["brake_held"] = true
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
		if slams[0] > 0:
			break
	_source.hold["brake_held"] = false
	_game.events.slammed.disconnect(count)


func _still() -> void:
	_game.player.reset_to(_base)
	await _seconds(1.2)


static func _flat(speed: Vector3) -> Vector3:
	return Vector3(speed.x, 0.0, speed.z)


func _crowd(count: int, out: float, middle := Vector3.ZERO) -> Array[Node3D]:
	var pack: Array[Node3D] = []
	for i in count:
		var turn := TAU * i / count
		var at := _base + middle + Vector3(cos(turn), 0, sin(turn)) * out
		pack.append(_game.ctx.spawner.spawn_enemy("chaser", _game.ctx.terrain.drop_point(at.x, at.z, 1.5)))
	return pack


func _block(at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 12, 2)
	shape.shape = box
	body.add_child(shape)
	_game.ctx.root.add_child(body)
	body.global_position = at
	return body


func _clear(pack: Array[Node3D]) -> void:
	for enemy in pack:
		if is_instance_valid(enemy):
			enemy.queue_free()


# A machine let go inside the ball is only given back once it is clear of it.
func _none_held(pack: Array[Node3D]) -> bool:
	await _seconds(2.0)
	return pack.all(func(enemy: Variant) -> bool: return not is_instance_valid(enemy) or not _game.player.exceptions.holding(enemy))


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _seconds(count: float) -> void:
	await _ticks(ceili(count * Engine.physics_ticks_per_second))
