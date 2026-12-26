extends SceneTree

# The three rule breakers keep their promises to the player: the ball is never slowed, stopped or turned, nothing goes on
# without end, and taken off they leave the game as it was.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const RuleEffect := preload("res://src/build/rule_breakers/effect.gd")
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
	await _by_play()
	_arena()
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
	_game.player.put_down(it.falling().pop_back())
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
	_t.eq("pot: ahead of the ball it is solid", it.seen_through(), false)
	_t.check("pot: the ram sends it off faster than the ball", it.speed.length() > alone * 1.15, "%.1f" % it.speed.length())
	_t.check("pot: the ball rolls on through", slowest > alone * 0.8, "%.1f of %.1f m/s" % [slowest, alone])
	# One that lands on the ball: the boulder is the one that moves.
	it.global_position = _game.player.ball_position() + Vector3(0.5, 0.3, 0)
	it.speed = Vector3.ZERO
	await _ticks(2)
	var deepest: float = it.radius() + 1.0 - it.global_position.distance_to(_game.player.ball_position())
	var eye: Vector3 = root.get_camera_3d().global_position
	var ball: Vector3 = _game.player.ball_position()
	it.global_position = ball + (eye - ball).normalized() * (it.radius() + 2.0)
	it.speed = Vector3.ZERO
	await _ticks(1)
	_t.eq("pot: before the eye it never hides the ball", it.seen_through(), true)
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
	_clear(pack)
	pack = _crowd(6, 5.0)
	await _seconds(0.5)
	it.throw_up()
	var one = it.in_air()[0]
	one.hp = 9999.0
	await _seconds(0.4)
	_game.player.kit.slamming = true
	await _ticks(2)
	var falling: float = one.velocity.y
	_game.player.kit.slamming = false
	await _seconds(1.5)
	_t.check("floor: a slam up there drives them down", falling < -20.0 and one.hp < 9999.0, "%.0f m/s, %.0f lost" % [falling, 9999.0 - one.hp])
	it.throws = int(it.p("most_throws"))
	_game.events.slammed.emit(_game.player.ball_position(), 1.0, 1.0)
	_game.events.jumped.emit(false)
	_t.eq("floor: after the last throw a slam is only a slam", it.throws, int(it.p("most_throws")))
	it.free()
	_clear(pack)


# The same by playing: a real ride into a real wall, a real slam with a real jump.
func _by_play() -> void:
	var wall = load(ITEMS % "wrong_way_down").fit(_game.ctx)
	var block := _block(_base + Vector3(0, 2, 18.0))
	var pack := _crowd(6, 6.0)
	_game.player.reset_to(_base + Vector3(0, 0, 9), Vector3(0, 0, 24))
	var held := 0
	for i in ceili(0.8 * Engine.physics_ticks_per_second):
		await physics_frame
		held = maxi(held, wall.falling().size())
	_t.check("play: riding into a wall turns it", held > 2, "%d" % held)
	wall.free()
	block.free()
	_clear(pack)
	var it = load(ITEMS % "no_floor").fit(_game.ctx)
	pack = _crowd(8, 5.0)
	_game.player.reset_to(_base + Vector3(-4, 9, 0), Vector3(12, 0, 0))
	await _ticks(3)
	_source.hold["brake_held"] = true
	var slams := [0]
	_game.events.slammed.connect(func(_at, _s, _f): slams[0] += 1)
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
		if slams[0] > 0:
			break
	_source.hold["brake_held"] = false
	await _ticks(2)
	_source.press["jump_pressed"] = true
	var top := 0.0
	var after := Vector3.ZERO
	for i in ceili(0.3 * Engine.physics_ticks_per_second):
		await physics_frame
		if _game.player.state.velocity.y > top:
			top = _game.player.state.velocity.y
			after = _flat(_game.player.state.velocity)
	var want: float = it.p("throw_speed")
	_t.check("play: slam and jump throws the ball as hard as its number says", it.throws == 1 and absf(top - want) < 3.0, "%d throw, %.1f of %.1f m/s" % [it.throws, top, want])
	_t.check("play: it rolls on the way it came, as fast as it came", after.distance_to(Vector3(12, 0, 0)) < 2.0, "%s" % after)
	# Turned round between the slam and the jump: the throw must not turn it back.
	_game.player.kit.slam_velocity = Vector3(20, -40, 0)
	_game.events.slammed.emit(_base, 1.0, 1.0)
	_game.player.reset_to(_base + Vector3(0, 3, 0), Vector3(0, 0, 30))
	await _ticks(2)
	it.throw_up()
	await _ticks(2)
	after = _flat(_game.player.state.velocity)
	_t.check("play: the throw neither turns nor slows the ball", after.distance_to(Vector3(0, 0, 30)) < 1.5, "%s" % after)
	# A machine that is taken away in mid-air leaves nothing behind.
	_game.player.kit.slamming = true
	await _ticks(2)
	_game.player.kit.slamming = false
	_clear(pack)
	await _ticks(4)
	it.free()
	# A boulder does not outlive the try it was made in.
	var pot = load(ITEMS % "the_pot").fit(_game.ctx)
	pot.take(_base + Vector3(0, 0, 14), 60)
	_game.events.stage_entered.emit(_game.run.stage, true)
	_t.eq("play: a new try starts without the old boulder", pot.worth, 0)
	pot.free()


# Some Warden bodies have no weight of their own: they are left alone, without an error.
func _arena() -> void:
	var target: Node = load("res://src/boss/boss_target.gd").new()
	_t.eq("arena: a Warden's body is not thrown", RuleEffect.throwable(target, 99.0), false)
	target.free()


static func _flat(speed: Vector3) -> Vector3:
	return Vector3(speed.x, 0.0, speed.z)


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
