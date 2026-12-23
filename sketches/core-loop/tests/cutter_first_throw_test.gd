extends SceneTree
# smoke: fixed-fps=60 timeout=300s
# The line cutter goes for lines. A ball that only stands there gets the ring dropped on it after a while, from
# an ordinary and from a grown cutter, also as the first attack of all; one that rolls out of the mark is not hurt.
# A ball rolling by without a line is none of its business. The boomerang cuts a line as the ring goes by the
# ball, so leaving the lane before that saves it.

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const T := preload("res://tests/support/t.gd")

const START := Vector2(-45.0, -40.0)
const AWAY := 14.0
const SPEED := 16.0
const ROUND := 8.0
const LIMIT_S := 5.0
const HIGH := 8.0

var t := T.new("cutter_first_throw_test")
var plant := T.plant_active("--plant-old-cutter")
var game
var hurt: Array[String] = []


class YardGame extends Game:
	func _chosen_table():
		return YardTable


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _boot() -> void:
	game = YardGame.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null or game.camera == null or game.presentation == null:
		await physics_frame
	var yard = Yard.hook(game, "one_hooker")
	while yard.pack.is_empty():
		await physics_frame
	yard.set_physics_process(false)
	game.player.source = Intent.Scripted.new()
	game.run.set_max_hp(99999.0)
	game.presentation.juice.hit_stop_sink = func(_seconds: float): pass
	game.events.player_hit.connect(func(amount: float, source: String):
		if amount > 0.0:
			hurt.append(source))


# In a circle about the start, so it stays in reach of the machine and on the floor.
func _roll_on() -> void:
	var out: Vector3 = game.player.ball_position() - Vector3(START.x, 0.0, START.y)
	out.y = 0.0
	out = out.normalized()
	var way := out.cross(Vector3.UP)
	var off: float = Vector2(game.player.ball_position().x - START.x, game.player.ball_position().z - START.y).length() - ROUND
	game.player.set_velocity_now((way - out * clampf(off * 0.3, -0.6, 0.6)).normalized() * SPEED)


func _spawn(at: Vector3):
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	return game.combat.spawn_enemy("line_cutter", at)


func _place() -> Vector3:
	return game.ctx.terrain.drop_point(START.x, START.y + AWAY, 1.25)


# On the move first, so that the wait begins with the test.
func _roll_in(hz: int) -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	game.player.reset_to(game.ctx.terrain.drop_point(START.x + ROUND, START.y, 1.05))
	for tick in hz:
		_roll_on()
		await physics_frame


func _rolls_by(hz: int) -> void:
	await _roll_in(hz)
	var cutter = _spawn(_place())
	cutter.prime_attack()
	var red := false
	var in_the_air := 0
	for tick in roundi(LIMIT_S * hz):
		_roll_on()
		await physics_frame
		in_the_air += 0 if game.player.state.on_floor() else 1
		red = red or cutter.phase != cutter.Phase.ROAM
	t.check("%d Hz: a ball rolling by without a line is left alone" % hz, not red and in_the_air == 0,
		"red %s, %d ticks off the floor, %.1f m/s, slow %s" % [red, in_the_air, game.player.planar_velocity().length(), LandingBook.slow()])


func _stands(hz: int, grown: bool, leaves: bool) -> void:
	var label := "%d Hz, %s cutter, ball %s" % [hz, "grown" if grown else "ordinary", "leaves" if leaves else "stands"]
	await _roll_in(hz)
	game.player.reset_to(game.ctx.terrain.drop_point(START.x, START.y, 1.05))
	var cutter = _spawn(_place())
	if grown:
		cutter.set_meta("elite_pack", true)
	cutter.prime_attack()
	var red_after := -1.0
	for tick in roundi(LIMIT_S * hz):
		if plant and not leaves and LandingBook.slow_for(cutter.IDLE_BALL_S - 0.1):
			cutter.next_attack = "boomerang"
		await physics_frame
		if cutter.phase == cutter.Phase.WARN:
			red_after = float(tick + 1) / hz
			break
	var mark = cutter.telegraph()
	var ball: Vector3 = game.player.ball_position()
	t.check("%s: attacked within five seconds, not at once" % label, red_after >= cutter.IDLE_BALL_S, "red after %.2f s" % red_after)
	if mark == null:
		return
	var off := Vector2(mark.center.x - ball.x, mark.center.z - ball.z).length()
	t.check("%s: the ring lies on the ball" % label, mark.type == Threat.Type.PROJECTILE and cutter.aim == "landing" and off < 0.3,
		"aim %s, %.2f m off" % [cutter.aim, off])
	hurt.clear()
	var hit_after := -1.0
	for tick in 3 * hz:
		if leaves and tick >= hz / 2:
			game.player.set_velocity_now(Vector3.RIGHT * 8.0)
			if plant and is_instance_valid(mark):
				mark.center = game.player.ball_position()
		await physics_frame
		if hit_after < 0.0 and not hurt.is_empty():
			hit_after = float(tick + 1) / hz
		if cutter.phase == cutter.Phase.ROAM:
			break
	var facts := "hurt by %s after %.2f s, landing hits %d, idle throws %d, line throws %d, boomerangs %d" % [
		hurt, hit_after, cutter.landing_hits, cutter.idle_throws, cutter.throws, cutter.boomerangs]
	if leaves:
		t.check("%s: the ring lands and hurts nobody" % label, cutter.idle_throws == 1 and cutter.landing_hits == 0 and hurt.is_empty(), facts)
	else:
		t.check("%s: hurt once, as the ring lands" % label, hurt == ["line_cutter"] and cutter.landing_hits == 1
			and absf(hit_after - cutter.PRIMARY_WARN - cutter.FLIGHT) < 0.06, facts)


# The ball hangs on its line in the middle of the lane, or is out of it from before the ring comes until it has gone by.
func _hangs(hz: int, leaves: bool) -> void:
	var label := "%d Hz, boomerang, ball %s" % [hz, "leaves the lane" if leaves else "stays in the lane"]
	var player = game.player
	var at: Vector3 = game.ctx.terrain.drop_point(START.x, START.y, 1.05) + Vector3.UP * HIGH
	player.reset_to(at)
	player.set_frozen(true)
	var cutter = _spawn(_place())
	await _frames(hz / 2)
	cutter.next_attack = "boomerang"
	cutter.prime_attack()
	player.kit.line_end = ""
	player.kit.hooked = true
	var cut_at := INF
	var before := 0.0
	var step := 0.0
	var gone := false
	var out_there := 0
	var began := false
	for tick in 5 * hz:
		var away: bool = leaves and cutter.phase == cutter.Phase.LIVE and before > AWAY * 0.4 and before < AWAY + 4.0
		player.reset_to(at + (Vector3.RIGHT * 4.0 if away else Vector3.ZERO))
		player.kit.gliding = false
		if not gone:
			player.kit.hooked = true
		await physics_frame
		if cutter.phase == cutter.Phase.ROAM:
			if began:
				break
			continue
		if cutter.phase != cutter.Phase.LIVE:
			continue
		if plant and not began and cutter.telegraph().contains(player.ball_position()):
			player.cut_line("line_cutter")
			cutter.cuts += 1
		began = true
		var ring: Node3D = cutter.find_child("CutterRing", true, false)
		var out := Vector2(ring.global_position.x - cutter.global_position.x, ring.global_position.z - cutter.global_position.z).length()
		if not cutter.returning_disc:
			step = out - before
			before = out
			out_there += 1
		if not gone and not player.kit.hooked:
			gone = true
			cut_at = out
	player.set_frozen(false)
	var facts := "cut with the ring %.2f m out, ball at %.1f m, %.2f m a tick, %d ticks out, cuts %d, grazed %d, line end '%s'" % [
		cut_at, AWAY, step, out_there, cutter.cuts, cutter.grazed, player.kit.line_end]
	if leaves:
		t.check("%s: the line is still whole" % label, began and out_there > hz / 2 and cutter.cuts == 0 and player.kit.line_end != "line_cutter", facts)
	else:
		t.check("%s: cut once, as the ring goes by" % label, cutter.cuts == 1 and player.kit.line_end == "line_cutter"
			and absf(cut_at - AWAY) <= cutter.DISC_RADIUS + 1.0, facts)
	player.kit.hooked = false


func _run() -> void:
	await _boot()
	var rate := Engine.physics_ticks_per_second
	var rates := [60, 90, 120]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hz="):
			rates = [int(arg.trim_prefix("--hz="))]
	for hz in rates:
		Engine.physics_ticks_per_second = hz
		await _rolls_by(hz)
		await _stands(hz, false, false)
		await _stands(hz, true, false)
		await _stands(hz, false, true)
		await _hangs(hz, false)
		await _hangs(hz, true)
	Engine.physics_ticks_per_second = rate
	game.free()
	quit(t.verdict())
