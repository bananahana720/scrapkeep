extends SceneTree

# smoke: timeout=600s fixed-fps=60 (every wait is counted in physics frames)

# PLANT --plant-no-push -> [the rim gives back enough, 13 m/s]
# PLANT --plant-no-end -> [the rim gives no more than the ball brought]
# PLANT --plant-shot -> [the push is a slope and not a shot]
# PLANT --plant-shot -> [the push stays under its limit]
# PLANT --plant-after-win -> [the push ends with the winning blow]
# PLANT --plant-goes-on -> [a boost ends the push for good]
# PLANT --plant-goes-on -> [a slam ends the push for good]
# PLANT --plant-long -> [the push is over half a second after the curl]
# PLANT --plant-jerk -> [the push fades out]

# The rim of the Waking gives a ball back evenly: rolled straight out at every speed from 10 to 30 m/s in three
# directions on the first floor, it has at least 60 % of its speed when it is back on the deck, and no speed is a hole
# beside its neighbours. What it lacks comes as a soft push inwards, never as more than the ball brought.
# The other two floors are in waking_rim_even_floors_test, 60 and 120 Hz in waking_rim_even_60_test and _120.
# The push is so soft that its whole share would take 0.18 s, and never harder than 40 m/s per second. It is over half
# a second after the ball left the curl, fades out over 0.15 s and ends with the winning blow.
# With the stick outwards or the brake held there is no push, and none on a ball that never was in the curl.
# Evidence limit: straight rolls with nobody at the controls. It says nothing about the picture.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Waking := preload("res://src/boss/waking.gd")
const Rim := preload("res://src/boss/waking_rim.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const SPEEDS := [10.0, 11.0, 12.0, 13.0, 14.0, 15.0, 16.0, 17.0, 18.0, 19.0, 20.0, 23.0, 26.0, 30.0]
const WAYS := [0.0, 30.0, 90.0]
const GIVES := 0.6
const STEP := 0.15
# On the deck, all its landings behind it.
const BACK_AT := 24.0
const SOFT_FOR := 0.18
const OVER_BY := 0.5
# No tick takes more of the push than three times what an even fade over 0.15 s would.
const FADE_MOST := 3.0 / 0.15
# A push that never gets this hard is measured against this, in m/s per second.
const FADE_FROM := 10.0
# The limits of the push itself: m/s per second, and m/s from one tick to the next.
const PUSH_MOST := 40.0
const TICK_MOST := 0.7

var t := T.new(get_script().resource_path.get_file().get_basename())
var game
var boss
var ball
var hands := Intent.Scripted.new()
# How hard the push was at the most: the share of what the ball brought that 0.18 s of it would give. And its shortest time.
var hardest := 0.0
# The same in m/s per second.
var greatest := 0.0
var shortest := INF
var pushed := 0
# For each roll: the seconds of the push, the seconds from leaving the curl to its end, and how far out it ended.
var spans := PackedStringArray()
var most := 0.0
# The latest end after the curl in seconds, and the steepest fall of a push, in shares of its greatest per second.
var latest := 0.0
var steepest := 0.0
var steepest_at := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	Harness.enter_world(game, 2)
	boss = Harness.module(game, 2)
	ball = game.player
	ball.source = hands
	Engine.physics_ticks_per_second = _hz()
	var least := {}
	for phase: int in _floors():
		if phase > 1:
			boss.jump_to_phase(phase)
			for i in Engine.physics_ticks_per_second:
				await physics_frame
		for speed: float in SPEEDS:
			var shares := PackedStringArray()
			spans.clear()
			for way: float in WAYS:
				var share := await _roll(deg_to_rad(way), speed)
				shares.append("%d" % roundi(share * 100.0))
				least[speed] = minf(least.get(speed, INF), share)
			print("even %3d Hz floor %d, %2d m/s: %s %%, pushed %s" % [_hz(), phase, speed, " ".join(shares), ", ".join(spans)])
	var steps: Array[String] = []
	for i in SPEEDS.size():
		var speed: float = SPEEDS[i]
		t.check("the rim gives back enough, %d m/s" % speed, least[speed] >= GIVES, "least %.2f, wanted %.2f" % [least[speed], GIVES])
		if i > 0 and absf(least[speed] - least[SPEEDS[i - 1]]) > STEP:
			steps.append("%d to %d m/s: %.2f to %.2f" % [SPEEDS[i - 1], speed, least[SPEEDS[i - 1]], least[speed]])
	t.check("no speed is a hole beside its neighbours", steps.is_empty(), "; ".join(steps))
	t.check("the rim gives no more than the ball brought", most <= 1.0, "%.2f of it at the most" % most)
	t.check("the push is a slope and not a shot", pushed > 0 and hardest <= Rim.GIVES_BACK,
		"%d pushes, 0.18 s of the hardest give %.2f of the speed, the shortest ends after %.2f s" % [pushed, hardest, shortest])
	var jump := greatest / Engine.physics_ticks_per_second
	print("even %3d Hz: the greatest push is %.1f m/s per second, %.2f m/s in one tick" % [_hz(), greatest, jump])
	t.check("the push stays under its limit", greatest <= PUSH_MOST + 0.01 and jump <= TICK_MOST,
		"%.1f m/s per second, %.2f m/s in one tick" % [greatest, jump])
	t.check("the push is over half a second after the curl", pushed > 0 and latest <= OVER_BY + 1.5 / Engine.physics_ticks_per_second, "%.2f s" % latest)
	t.check("the push fades out", pushed > 0 and steepest <= FADE_MOST, "%.1f of its greatest per second, at most %.1f: %s" % [steepest, FADE_MOST, steepest_at])
	await _leaves_alone()
	await _ends_by_hand()
	await _ends_with_the_win()
	Engine.physics_ticks_per_second = 90
	game.free()
	quit(t.verdict())


func _hz() -> int:
	return 90


func _floors() -> Array:
	return [1]


func _start(out: Vector3, speed: float) -> void:
	game.run.max_hp = 100000.0
	game.run.hp = 100000.0
	boss.floors.next_attack = boss.floors.age + 1000.0
	boss.floors.age = minf(boss.floors.age, 1.0)
	boss.floors.stray = -INF
	hands.hold = {}
	boss.rim.forget()
	ball.reset_to(boss.arena_center() + Vector3.UP * (boss.floors.floor_height(boss.phase) + 1.02) + out * 25.0, out * speed)


# The share of its speed the ball has once it is back on the deck, 0 when it does not come back.
func _roll(angle: float, speed: float) -> float:
	var out := Vector3(sin(angle), 0.0, cos(angle))
	_start(out, speed)
	if T.plant_active("--plant-shot"):
		boss.rim.softer = 0.2
	if T.plant_active("--plant-long"):
		boss.rim.over_after = 2.0
	if T.plant_active("--plant-jerk"):
		boss.rim.fades = 0.001
	var brought := 0.0
	var gave := 0.0
	var ball_brought := 0.0
	var left_curl := -1
	var ended := -1
	var ended_at := 0.0
	var peak := 0.0
	var was := 0.0
	for i in 5 * Engine.physics_ticks_per_second:
		await physics_frame
		var flat: Vector3 = (ball.body().global_position - boss.arena_center()) * Vector3(1, 0, 1)
		var away: float = ball.body().linear_velocity.dot(out)
		if flat.length() > Rim.BANK_IN:
			brought = maxf(brought, away)
			ball_brought = maxf(ball_brought, ball.body().linear_velocity.length()) if away > 0.0 else ball_brought
		if T.plant_active("--plant-no-push"):
			boss.rim.forget()
		if T.plant_active("--plant-no-end") and brought > 0.0 and away < 0.0:
			ball.add_external_accel(-out * 20.0)
		if away < 0.0 and left_curl < 0 and flat.length() < Rim.CURL_FAR:
			left_curl = i
		peak = maxf(peak, boss.gave)
		var fall: float = (was - boss.gave) / maxf(peak, FADE_FROM) * Engine.physics_ticks_per_second
		if was > 0.0 and fall > steepest:
			steepest = fall
			steepest_at = "%.0f m/s at %.1f m, %.1f to %.1f, going out with %.1f" % [speed, flat.length(), was, boss.gave, away]
		was = boss.gave
		if boss.gave > 0.0:
			gave += 1.0
			ended = i
			ended_at = flat.length()
			greatest = maxf(greatest, boss.gave)
			hardest = maxf(hardest, boss.gave * SOFT_FOR / maxf(ball_brought, 0.01))
		if brought > 0.0 and away < 0.0:
			most = maxf(most, -away / brought)
			if flat.length() < BACK_AT:
				var hz := float(Engine.physics_ticks_per_second)
				spans.append("%.2f s until %.2f s after the curl at %.1f m" % [gave / hz, (ended - left_curl) / hz, ended_at] if ended >= 0 else "never")
				if gave > 0.0:
					pushed += 1
					latest = maxf(latest, (ended - left_curl) / hz)
					shortest = minf(shortest, gave / Engine.physics_ticks_per_second)
				return -away / speed
	return 0.0


# Whether the rim pushes a ball at 13 m/s at all, with these hands from the lip on.
func _leaves_alone() -> void:
	for row: Array in [["nobody at the controls", {}, true], ["the stick outwards", {"move": Vector2(0, 1)}, false],
			["the brake held", {"brake_held": true}, false]]:
		_start(Vector3.FORWARD, 13.0)
		game.ctx.camera.snap(Vector3.FORWARD)
		var gave := false
		var back := false
		for i in 3 * Engine.physics_ticks_per_second:
			await physics_frame
			var flat: Vector3 = (ball.body().global_position - boss.arena_center()) * Vector3(1, 0, 1)
			back = back or (flat.length() > 32.0 and ball.body().linear_velocity.dot(Vector3.FORWARD) < 0.0)
			if back:
				hands.hold = row[1]
			gave = gave or boss.gave > 0.0
		t.check("a ball that comes back slow with %s is %s" % [row[0], "pushed on" if row[2] else "left alone"], back and gave == row[2], "")
	# The rule itself, asked with a ball that rolls along the edge and never was in the curl.
	var rim := Rim.new()
	var given := Vector3.ZERO
	var tick := 1.0 / Engine.physics_ticks_per_second
	for i in Engine.physics_ticks_per_second:
		var at := Vector3(sin(i * 0.004), 0.0, cos(i * 0.004)) * (31.5 - i * 0.02)
		given += rim.give_back(at, 1.3, Vector3(4.0, 0.0, -1.8 if i > 10 else 1.0), false, tick)
	t.check("a ball that never was in the curl is left alone", given == Vector3.ZERO, str(given))
	rim.give_back(Vector3.BACK * 32.8, 2.5, Vector3(9.0, 0.0, 9.0), false, tick)
	var push := rim.give_back(Vector3.BACK * 32.6, 3.6, Vector3(5.0, 0.0, -3.0), false, tick)
	t.check("the push is straight inwards, the speed along the rim stays", push.z < 0.0 and is_zero_approx(push.x) and is_zero_approx(push.y), str(push))


# Boost and slam in the middle of the push: it ends within two ticks and does not come back.
func _ends_by_hand() -> void:
	for way: String in ["boost", "slam"]:
		_start(Vector3.FORWARD, 13.0)
		var before := false
		for i in 3 * Engine.physics_ticks_per_second:
			await physics_frame
			if boss.gave > 0.0:
				before = true
				break
		if T.plant_active("--plant-goes-on"):
			pass
		elif way == "boost":
			game.ctx.events.boosted.emit(Vector3.FORWARD)
		else:
			game.player.kit.slamming = true
			await physics_frame
			game.player.kit.slamming = false
		await physics_frame
		await physics_frame
		var after := 0
		for i in Engine.physics_ticks_per_second:
			await physics_frame
			after += int(boss.gave > 0.0)
		t.check("a %s ends the push for good" % way, before and after == 0, "pushed before %s, %d ticks after" % [before, after])


# The last blow falls while the rim is pushing a ball back in.
func _ends_with_the_win() -> void:
	boss.jump_to_phase(4)
	for i in Engine.physics_ticks_per_second:
		await physics_frame
	# In the open lane beside the foot of the climb.
	var lane: Vector3 = boss.floors.ramp_line.rotated(Vector3.UP, -0.5)
	for speed: float in [13.0, 20.0]:
		var share := await _roll(atan2(lane.x, lane.z), speed)
		t.check("the rim of the last floor gives back enough, %d m/s" % speed, share >= GIVES, "%.2f" % share)
	_start(lane, 13.0)
	var before := false
	for i in 3 * Engine.physics_ticks_per_second:
		await physics_frame
		if boss.gave > 0.0:
			before = true
			break
	boss.seat_bolt()
	var after := 0
	for i in 2 * Engine.physics_ticks_per_second:
		await physics_frame
		if T.plant_active("--plant-after-win"):
			var flat: Vector3 = (ball.shown_position() - boss.arena_center()) * Vector3(1, 0, 1)
			boss.give_back(flat, ball.shown_position().y - boss.arena_center().y, 1.0 / Engine.physics_ticks_per_second)
		after += int(boss.gave > 0.0)
	t.check("the push ends with the winning blow", before and after == 0, "pushed before %s, %d ticks after" % [before, after])
