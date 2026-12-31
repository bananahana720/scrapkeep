extends "res://tests/machine_falls_on_ball_test.gd"
# guards: src/combat/enemy.gd _ball_is_slow
# guards: src/combat/camp_work.gd _play
# guards: src/combat/chaser.gd _keeps_charging
# smoke: solo fixed-fps=60 timeout=300s

# A chaser's charge on a ball too slow to ram gives the ball its written shove and no more: the body carries 32 m/s and
# a solid touch would throw the ball at 40. Beside its lane it gives nothing.

# With --plant-solid the charging body stays solid.
# PLANT --plant-solid

const Chaser := preload("res://src/combat/chaser.gd")
const FROM_M := 7.0
const WAITS_S := 8.0
const AFTER_S := 0.6
# In the lane, and beside it where the body still brushes the ball.
const BESIDE := [0.0, 1.65]
const TURNS := 3
# The slope and the ground's own hold change a slow ball by about 1 m/s in this time.
const SPARE := 1.5

var _hits := 0


func _suite() -> String:
	return "chaser_charge_test"


func _all() -> void:
	_game.ctx.calm = false
	for hz in rates:
		Engine.physics_ticks_per_second = hz
		for speed in speeds:
			for beside in BESIDE:
				await _charges(float(speed), float(beside), hz)


func _charges(speed: float, beside: float, hz: int) -> void:
	var over := -INF
	var least := INF
	var written := Chaser.SHOVE
	var hits := 0
	var met := 0
	for turn in TURNS:
		var got := await _charge(speed, beside, hz)
		over = maxf(over, got.change - (written if got.hits > 0 else 0.0))
		least = minf(least, got.change)
		hits += got.hits
		met += int(got.met)
		print("CHARGE %d %.0f m/s beside=%.2f change=%.2f hits=%d met=%s deepest=%.2f" % [hz, speed, beside, got.change, got.hits, got.met, got.deepest])
		_t.check("%d Hz, ball at %.0f m/s, %.2f m beside, turn %d: never under the ground" % [hz, speed, beside, turn], got.deepest <= 0.0)
	var label := "%d Hz, ball at %.0f m/s, %.2f m beside: " % [hz, speed, beside]
	_t.check(label + "the charge reaches the ball", met == TURNS, "%d of %d" % [met, TURNS])
	_t.check(label + "the push is the written one", over <= SPARE, "%.1f m/s more, may %.1f" % [over, SPARE])
	if beside == 0.0:
		_t.check(label + "the blow still lands and shoves", hits == TURNS and least > written * 0.5, "%d hits, %.1f m/s at least" % [hits, least])


func _charge(speed: float, beside: float, hz: int) -> Dictionary:
	for other in get_nodes_in_group("enemy"):
		other.free()
	var spot := _spot("open")
	_game.player.reset_to(spot)
	_game.player.set_frozen(true)
	# Longer than one blow blocks the next.
	for i in 2 * hz:
		await physics_frame
	var enemy = _game.ctx.spawner.muster(PackMuster.recruit("chaser"), _game.ctx.terrain.drop_point(spot.x, spot.z - FROM_M, 1.5))
	enemy.hp = 100000.0
	enemy.max_hp = 100000.0
	_hits = 0
	enemy.hit_player.connect(func(_amount: float, _shove: Vector3): _hits += 1)
	var out := {"change": 0.0, "hits": 0, "met": false, "deepest": -INF}
	for i in int(WAITS_S * hz):
		if enemy.state == Chaser.State.LUNGE:
			break
		await physics_frame
	var lane: Node3D = enemy.telegraph()
	if enemy.state != Chaser.State.LUNGE or lane == null:
		return out
	_game.player.set_frozen(false)
	var aside: Vector3 = lane.dir.cross(Vector3.UP)
	var at: Vector3 = lane.center + lane.dir * FROM_M * 0.8 + aside * beside
	_game.player.reset_to(_game.ctx.terrain.drop_point(at.x, at.z, Tuning.RADIUS + 0.02), lane.dir * speed)
	var before := Vector3(lane.dir.x, 0.0, lane.dir.z) * speed
	for i in int((Chaser.LUNGE_TIME + AFTER_S) * hz):
		await physics_frame
		if not is_instance_valid(enemy):
			break
		var ball: Vector3 = _game.player.ball_position()
		out.met = out.met or not _game.player.exceptions.clear_of(enemy)
		out.deepest = maxf(out.deepest, _game.ctx.terrain.height(ball.x, ball.z) - ball.y)
		var change: Vector3 = _game.player.state.velocity - before
		out.change = maxf(out.change, change.slide(Vector3.UP).length())
		if _trace:
			print("  %d ball %s going %s machine %s state %d held %s" % [i, ball - at, _game.player.state.velocity, enemy.global_position - at, enemy.state, _game.player.exceptions.holding(enemy)])
	out.hits = _hits
	out.met = out.met or _hits > 0
	return out
