# smoke: solo timeout=1200s fixed-fps=90 (fights the pump through all three rounds without ever throwing the hook)
extends SceneTree

# The line is the quick way. Whoever never finds it can still tear every horn off by ramming, but only by meaning to: this
# pilot rolls from cap to cap, and with one left past it and back. At first it only rolls, and nothing breaks. Then it
# boosts into the caps. It looks where it goes and turns its view no faster than a hand does.
# In a first fight its health is filled up all the time, to see that every round can be won this way. Then it rams from the
# start in ten fights on the health of a real run, among helpers, and hardly ever lives to see the end.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const TURNS := deg_to_rad(150.0)
const LONGEST := 120.0
const FIGHTS := 10
# More wins than this, and nobody would need the line.
const MAY_WIN := 2
const ROLLS := 45.0
# From here, with the cap straight ahead, the boost still carries into it.
const BOOSTS := Vector2(6.0, 14.0)
# The run-up that brings a ball back to speed, and where it still keeps clear of the drum's wall.
const PAST := 20.0
const KEEPS_IN := 33.0
# So near counts as there. The end of the run-up may be passed wide, or the ball circles round it for good.
const AT_CAP := 5.0
const AT_END := 10.0
var t := T.new("flume_ram_only_test")
var hz := Engine.physics_ticks_per_second


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for tick in n:
		await physics_frame


func _run() -> void:
	await _fight(0, false)
	var won := 0
	for number in range(1, FIGHTS + 1):
		won += int(await _fight(number, true))
	t.check("ramming alone hardly ever wins on real health", won <= MAY_WIN, "%d of %d won" % [won, FIGHTS])
	quit(t.verdict())


# Each fight has its own draw and begins at another place of the drum. Says whether the pump fell to a living player.
func _fight(number: int, mortal: bool) -> bool:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = not mortal
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.run.run_seed_override = number
	game.flow.press_start()
	game.flow.choose_class(1)
	await _frames(3)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(6)
	var w = game.flow.warden
	var driver = w.mount_driver
	var middle: Vector3 = driver.pressure.origin
	var p = game.player
	var look := Vector3.RIGHT.rotated(Vector3.UP, TAU * number / FIGHTS)
	var from := middle - look * 30.0
	p.reset_to(game.ctx.terrain.drop_point(from.x, from.z, 1.05))
	p.source.hold = {"move": Vector2(0, 1)}
	game.camera.snap(look)
	var goal: Vector3 = middle + driver.booms.horn_point(driver.booms.nearest(p.shown_position() - middle))
	var rounds := {}
	var chunks: int = w.posture_model().chunks
	var began := 0.0
	var lost := 0.0
	var clock := 0.0
	var rolling := 0.0 if mortal else ROLLS
	var lowest: float = game.run.hp
	while clock < LONGEST * 1.5 and is_instance_valid(w) and w.hp > 0.0:
		var ball: Vector3 = p.shown_position()
		var caps: Array[Vector3] = []
		for i in driver.booms.COUNT:
			if driver.booms.standing[i]:
				var cap: Vector3 = middle + driver.booms.horn_point(i)
				caps.append(Vector3(cap.x, ball.y, cap.z))
		# The next cap is the one farthest off. With one left the way back to it starts with a run-up.
		var there := AT_CAP if caps.any(func(cap: Vector3) -> bool: return cap.distance_to(goal) < 1.0) else AT_END
		if ball.distance_to(goal) < there or (ball.distance_to(goal) < 12.0 and look.dot(ball.direction_to(goal)) < 0.3):
			caps.sort_custom(func(one: Vector3, other: Vector3) -> bool: return ball.distance_to(one) > ball.distance_to(other))
			goal = caps[0]
			if ball.distance_to(goal) < PAST:
				goal = middle + (ball + look * PAST - middle).limit_length(KEEPS_IN)
				goal.y = ball.y
		var way := ball.direction_to(goal)
		look = look.rotated(Vector3.UP, clampf(look.signed_angle_to(way, Vector3.UP), -TURNS / hz, TURNS / hz))
		game.camera.snap(look)
		var far := ball.distance_to(goal)
		var at_cap := caps.any(func(cap: Vector3) -> bool: return (cap - goal).slide(Vector3.UP).length() < 1.0)
		if rolling <= 0.0 and at_cap and far > BOOSTS.x and far < BOOSTS.y and look.dot(way) > 0.98 and p.state.boost_cooldown <= 0.0:
			p.source.press = {"boost_pressed": true}
		lowest = minf(lowest, game.run.hp)
		if mortal:
			if game.run.hp <= 0.0:
				break
		else:
			lost += game.run.max_hp - game.run.hp
			game.run.hp = game.run.max_hp
		await _frames(1)
		if rolling > 0.0:
			rolling -= 1.0 / hz
			if rolling <= 0.0:
				t.eq("rolling from cap to cap breaks nothing", w.posture_model().chunks, chunks)
				t.check("but it costs health", lost > 0.0, "%.0f in %.0f s" % [lost, ROLLS])
				lost = 0.0
			continue
		clock += 1.0 / hz
		if is_instance_valid(w) and w.posture_model().chunks != chunks:
			chunks = w.posture_model().chunks
			rounds[rounds.size() + 1] = clock - began
			began = clock
	var won: bool = (not is_instance_valid(w) or w.hp <= 0.0) and game.run.hp > 0.0
	print("RAMMING fight %d on %s health: %s after %.1f s, rounds %s, lost %.0f, lowest %.0f of %.0f, pieces left %d" % [number, "real" if mortal else "endless",
			"won" if won else "lost", clock, rounds, lost, lowest, game.run.max_hp, w.posture_model().chunks if is_instance_valid(w) else 0])
	if not mortal:
		for i in range(1, 4):
			t.check("round %d is won by ramming" % i, rounds.has(i) or (i == 3 and won), "%.0f s" % rounds.get(i, clock - began))
		t.check("the whole fight without the line", clock <= LONGEST, "%.0f s, %.0f of %.0f health lost on the way" % [clock, lost, game.run.max_hp])
	game.free()
	await physics_frame
	return won
