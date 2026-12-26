extends SceneTree

# The three rule breakers keep their promises to the player: the ball is never slowed, stopped or turned, nothing goes on
# without end, and taken off they leave the game as it was.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const T := preload("res://tests/support/t.gd")

const ITEMS := "res://src/build/resources/rule_breakers/%s.tres"

var _t := T.new("rule_breakers_test")
var _game
var _source := Intent.Scripted.new()
var _base := Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = int(AppShell.flag_value("--hz=", "90", true))
	_game = Game.new()
	_game.test_mode = true
	if not _game.table:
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
	await _wall()
	await _pot()
	await _floor()
	_game.queue_free()
	await process_frame
	quit(_t.verdict())


func _wall() -> void:
	var it = load(ITEMS % "wrong_way_down").fit(_game.ctx)
	var pack := _crowd(12, 5.0)
	await _seconds(0.5)
	for enemy in pack:
		enemy.hp = 9999.0
	var block := _block(_base + Vector3(0, 2, 18.0))
	var before: Vector3 = _game.player.state.velocity
	it.turn_down(_base + Vector3(0, 1, 16), Vector3(0, 0, -1))
	_t.check("wall: it takes hold of machines, up to its most", it.falling().size() > 2 and it.falling().size() <= int(it.p("most")), "%d" % it.falling().size())
	_t.check("wall: the ball feels nothing", (_game.player.state.velocity - before).length() < 0.01, "")
	var first = it.falling()[0]
	var z: float = first.global_position.z
	var held: int = it.falling().size()
	it.falling().pop_back()
	it.turn_down(_base + Vector3(0, 1, 16), Vector3(0, 0, -1))
	_t.eq("wall: the same wall does not start again", it.falling().size(), held - 1)
	await _seconds(0.5)
	_t.check("wall: they fall towards the wall", first.global_position.z > z + 2.0, "%.1f m" % (first.global_position.z - z))
	await _seconds(it.p("seconds"))
	_t.check("wall: they are hurt by the wall they fall on", first.hp < 9999.0, "%.0f lost" % (9999.0 - first.hp))
	_t.eq("wall: it lets go by itself", it.falling().size(), 0)
	_t.check("wall: nothing stays let through the ball", await _none_held(pack), "")
	it.free()
	block.free()
	_clear(pack)


func _pot() -> void:
	var it = load(ITEMS % "the_pot").fit(_game.ctx)
	await _ticks(2)
	it.take(_base + Vector3(0, 0, 14), 500)
	_t.eq("pot: it holds no more than its full worth", it.worth, int(it.p("full")))
	_t.eq("pot: what does not fit is left to the ball", it.take(_base, 9), 0)
	await _seconds(1.0)
	_game.player.reset_to(Vector3(it.global_position.x, _base.y, it.global_position.z - 12.0), Vector3(0, 0, 24))
	var slowest := 99.0
	var alone := 24.0
	for i in ceili(0.7 * Engine.physics_ticks_per_second):
		await physics_frame
		slowest = minf(slowest, _game.player.planar_velocity().length())
	_t.check("pot: the ram sends it off faster than the ball", it.speed.length() > alone * 1.15, "%.1f" % it.speed.length())
	_t.check("pot: the ball rolls on through", slowest > alone * 0.8, "%.1f of %.1f m/s" % [slowest, alone])
	# One that lands on the ball: the boulder is the one that moves.
	it.global_position = _game.player.ball_position() + Vector3(0.5, 0.3, 0)
	it.speed = Vector3.ZERO
	await _ticks(2)
	var deepest: float = it.radius() + 1.0 - it.global_position.distance_to(_game.player.ball_position())
	_t.check("pot: it never swallows the ball", deepest < 0.8, "%.2f m at most" % deepest)
	var lying: int = _game.build.scrap.count()
	await _seconds(it.p("idle_seconds") + 9.0)
	_t.eq("pot: left alone it falls apart", it.worth, 0)
	_t.check("pot: and leaves a part of its scrap", _game.build.scrap.count() > lying or _game.run.scrap > 0, "")
	it.free()
	_t.eq("pot: taken off, scrap goes to the ball again", _game.build.scrap_taker.is_valid(), false)


func _floor() -> void:
	var it = load(ITEMS % "no_floor").fit(_game.ctx)
	_game.player.reset_to(_base)
	var pack := _crowd(12, 5.0)
	await _seconds(0.5)
	it.throw_up()
	_t.check("floor: machines go up with the ball, up to its most", it.in_air().size() > 2 and it.in_air().size() <= int(it.p("most")), "%d" % it.in_air().size())
	await _ticks(3)
	_t.check("floor: the ball goes up", _game.player.state.velocity.y > 15.0, "%.1f" % _game.player.state.velocity.y)
	await _seconds(3.5)
	_t.eq("floor: nobody is kept", it.in_air().size(), 0)
	_t.check("floor: nothing stays let through the ball", await _none_held(pack), "")
	# The second half: up again, and a slam up there drives them into the ground.
	_game.player.reset_to(_base)
	pack += _crowd(6, 5.0)
	await _seconds(0.5)
	for enemy in pack.slice(-6):
		enemy.hp = 9999.0
	it.throw_up()
	await _seconds(0.4)
	_game.player.kit.slamming = true
	await _ticks(2)
	var falling: float = pack[-1].velocity.y
	_game.player.kit.slamming = false
	await _seconds(1.5)
	_t.check("floor: a slam up there drives them down", falling < -20.0 and pack[-1].hp < 9999.0, "%.0f m/s, %.0f lost" % [falling, 9999.0 - pack[-1].hp])
	it.throws = int(it.p("most_throws"))
	_game.events.slammed.emit(_game.player.ball_position(), 1.0, 1.0)
	_game.events.jumped.emit(false)
	_t.eq("floor: after the last throw a slam is only a slam", it.throws, int(it.p("most_throws")))
	it.free()
	_clear(pack)


func _crowd(count: int, out: float) -> Array:
	var pack := []
	for i in count:
		var turn := TAU * i / count
		var at := _base + Vector3(cos(turn), 0, sin(turn)) * out
		pack.append(_game.ctx.spawner.spawn_enemy("chaser", _game.ctx.terrain.drop_point(at.x, at.z, 1.5)))
	return pack


func _block(at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(40, 12, 2)
	body.add_child(shape)
	_game.ctx.root.add_child(body)
	body.global_position = at
	return body


func _clear(pack: Array) -> void:
	for enemy in pack:
		if is_instance_valid(enemy):
			enemy.queue_free()


# A machine let go inside the ball is only given back once it is clear of it.
func _none_held(pack: Array) -> bool:
	await _seconds(2.0)
	return pack.all(func(enemy): return not is_instance_valid(enemy) or not _game.player.exceptions.holding(enemy))


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _seconds(count: float) -> void:
	await _ticks(ceili(count * Engine.physics_ticks_per_second))
