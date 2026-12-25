extends SceneTree

const Game := preload("res://src/game.gd")

# The gate crane (combat/rogue_fisher.gd) marks no new throw while the ball is in the air: the mark could lie where
# a jump that can no longer be changed comes down. It holds and throws once the ball is down, also for a ball that
# keeps jumping. A throw already marked keeps its place and its hook does not go after a ball in the air.
# Plants, each a change to the source that turns it red: the aim asks for a spot whether the ball is down or not;
# after a leap it casts at a ball in the air; the hook goes after the ball whether it is down or not.

const AWAY_M := 24.0

var failures := 0
var game
var at := Vector3.ZERO
var step := 0.0


func _initialize() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", label])


func _run() -> void:
	while game.flow == null:
		await process_frame
	game.ctx.calm = true
	game.flow.press_start()
	game.flow.choose_class(1)
	await physics_frame
	at = game.ctx.terrain.drop_point(0.0, 0.0, 4.8)
	step = 1.0 / Engine.physics_ticks_per_second
	_holds_a_throw()
	_throws_at_a_hopper()
	_casts_after_the_landing()
	_keeps_its_place()
	print("crane_throw_air_test: %s" % ("PASS" if failures == 0 else "FAIL"))
	game.free()
	quit(0 if failures == 0 else 1)


# A crane that fights, and a ball at rest beside it.
func _crane() -> Node3D:
	var rogue = game.ctx.spawner.spawn_enemy("rogue_crane", at)
	rogue.set_physics_process(false)
	rogue.live = func(): return true
	rogue.meet(1)
	rogue.take_place({})
	rogue.started = true
	_ball_at(at.x + AWAY_M, at.z)
	game.player.state.grounded = true
	return rogue


func _ball_at(x: float, z: float) -> void:
	game.player.reset_to(game.ctx.terrain.drop_point(x, z, 1.05), Vector3.ZERO)


# Puts the ball on the ground where it is, or well over it.
func _ball_down(down: bool) -> void:
	var ball: Vector3 = game.player.ball_position()
	game.player.reset_to(game.ctx.terrain.drop_point(ball.x, ball.z, 1.05 if down else 6.0), Vector3.ZERO)
	game.player.state.grounded = down


func _marks(rogue: Node3D) -> bool:
	return rogue.act in [rogue.Act.CAST, rogue.Act.LIFT]


# Steps it until it has a mark, for so long at the most. `down` says for each tick whether the ball is down.
func _until_it_marks(rogue: Node3D, seconds: float, down: Callable) -> bool:
	for tick in int(seconds * Engine.physics_ticks_per_second):
		_ball_down(down.call(tick))
		rogue.step_sim(step)
		if _marks(rogue):
			return true
	return false


func _holds_a_throw() -> void:
	var rogue := _crane()
	rogue.begin_act(rogue.Act.AIM)
	var marked := _until_it_marks(rogue, 8.0, func(_tick): return false)
	_check(not marked and rogue.telegraph() == null, "with the ball in the air it marks nothing")
	_check(_until_it_marks(rogue, 1.0, func(_tick): return true), "the ball down again, it throws within a second")
	rogue.free()


func _throws_at_a_hopper() -> void:
	var rogue := _crane()
	rogue.begin_act(rogue.Act.AIM)
	# Down for a single tick, a third of a second apart.
	var apart := int(Engine.physics_ticks_per_second / 3.0)
	_check(_until_it_marks(rogue, 8.0, func(tick): return tick % apart == apart - 1), "a ball that keeps jumping gets its throw too")
	rogue.free()


func _casts_after_the_landing() -> void:
	var rogue := _crane()
	rogue.begin_act(rogue.Act.AIM)
	# It throws twice before it casts. From the second throw on, the ball is in the air whenever it leaps.
	var throws := 0
	var leapt := false
	var was: int = rogue.act
	for tick in 90 * Engine.physics_ticks_per_second:
		leapt = leapt or throws >= 2 and rogue.act == rogue.Act.LEAP
		_ball_down(not leapt)
		rogue.step_sim(step)
		if rogue.act != was:
			was = rogue.act
			throws += int(was == rogue.Act.LIFT)
		if leapt and rogue.act in [rogue.Act.AIM, rogue.Act.CAST]:
			break
	_check(leapt and rogue.act == rogue.Act.AIM, "(control) after two throws it comes down with the ball in the air")
	_check(not _until_it_marks(rogue, 4.0, func(_tick): return false), "with the ball in the air it casts nothing")
	_check(_until_it_marks(rogue, 0.2, func(_tick): return true) and rogue.act == rogue.Act.CAST, "the ball down, it casts")
	rogue.free()


func _keeps_its_place() -> void:
	var rogue := _crane()
	rogue.begin_act(rogue.Act.CAST)
	var mark: Vector3 = rogue.telegraph().center
	# The ball jumps off to the side of the mark.
	_ball_at(mark.x, mark.z + 15.0)
	_ball_down(false)
	var moved := 0.0
	for tick in 10 * Engine.physics_ticks_per_second:
		rogue.step_sim(step)
		if rogue.telegraph() == null:
			break
		moved = maxf(moved, rogue.telegraph().center.distance_to(mark))
	var hook: Vector3 = rogue.hook_at()
	var off := Vector2(hook.x - mark.x, hook.z - mark.z).length()
	_check(moved < 0.01, "its mark does not move (%.2f m)" % moved)
	_check(off < 0.3, "and its hook comes down on it, not toward the ball (%.2f m off)" % off)
	rogue.free()
