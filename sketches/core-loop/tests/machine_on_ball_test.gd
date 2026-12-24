extends "res://tests/machine_falls_on_ball_test.gd"
# smoke: solo fixed-fps=60 timeout=300s

# What a machine that gives way leaves as it was: a ram on it while it falls and one from the side, and a chaser's own
# announced leap. And a machine that stays on a wedged ball for seconds never gets the ball set beside it.

const Chaser := preload("res://src/combat/chaser.gd")
const LIES_S := 3.6

var _struck := {}
var _hits := 0


func _suite() -> String:
	return "machine_on_ball_test"


func _all() -> void:
	_game.player.struck.connect(func(enemy: Node3D, kind: String, _force: float):
		if kind == "ram":
			_struck[enemy.get_instance_id()] = int(_struck.get(enemy.get_instance_id(), 0)) + 1)
	for hz in rates:
		Engine.physics_ticks_per_second = hz
		for kind in ["chaser", "plated_brute"]:
			for speed in [14.0, 22.0]:
				for feet in [0.0, 0.4, 0.8, 1.3, 1.8]:
					await _rammed(kind, speed, feet, hz)
		await _leap(hz)
		await _lies(hz)


func _place(kind: String, at: Vector3) -> Node3D:
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()
	var enemy = _game.ctx.spawner.muster(PackMuster.recruit(kind), at + Vector3(0.0, 30.0, 0.0))
	enemy.hp = 100000.0
	enemy.max_hp = 100000.0
	enemy.velocity = Vector3.ZERO
	return enemy


# A ball wedged between two walls, and a body kept on it for longer than any hold's clock, then left alone.
func _lies(hz: int) -> void:
	var spot := _spot("wall")
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 40.0, 2.0)
	var fence := _solid(box, Transform3D(Basis.IDENTITY, spot + Vector3.BACK * (Tuning.RADIUS + 1.0)))
	_game.player.reset_to(spot)
	for i in hz * 2:
		await physics_frame
	var rest: Vector3 = _game.player.ball_position()
	for kind in ["chaser", "ballast_heavy"]:
		var enemy := _place(kind, rest)
		enemy.knockdown(6.0, Vector3.UP, 0.01)
		enemy.global_position = rest + Vector3.UP * (Tuning.RADIUS + enemy.half_height + 0.3)
		var before: Vector3 = _game.player.ball_position()
		var step := 0.0
		var fastest := 0.0
		var held := 0
		for i in int(LIES_S * hz):
			var ball: Vector3 = _game.player.ball_position()
			enemy.global_position.x = ball.x
			enemy.global_position.z = ball.z
			await physics_frame
			step = maxf(step, _game.player.ball_position().distance_to(ball))
			fastest = maxf(fastest, _game.player.state.velocity.length())
			held += int(_game.player.exceptions.holding(enemy))
		var gone := 0
		while _game.player.exceptions.holding(enemy) and gone < hz * 3:
			await physics_frame
			gone += 1
		var label := "%d Hz, a %s kept on a wedged ball for %.1f s: " % [hz, kind, LIES_S]
		_t.check(label + "the ball is not moved", step < 0.05 and _game.player.ball_position().distance_to(before) < 0.3 and fastest < SLACK,
			"one step %.3f m, all %.2f m, %.2f m/s" % [step, _game.player.ball_position().distance_to(before), fastest])
		_t.check(label + "it gave way all the while and is off within a second", held > 3 * hz and gone < hz, "held %.2f s, then %.2f s" % [float(held) / hz, float(gone) / hz])
	fence.free()


func _rammed(kind: String, speed: float, feet: float, hz: int) -> void:
	var spot := _spot("open")
	_game.player.reset_to(spot)
	var enemy := _place(kind, spot)
	enemy.knockdown(2.0, Vector3.UP, 0.01)
	var apart := 7.0
	var arrives: float = (apart - Tuning.RADIUS - enemy.radius) / speed
	var ground: float = _game.ctx.terrain.height(spot.x, spot.z + apart)
	enemy.global_position = Vector3(spot.x, ground + enemy.half_height + feet + (0.5 * Enemy.GRAVITY * arrives * arrives if feet > 0.0 else 0.02), spot.z + apart)
	_game.player.reset_to(spot, Vector3(0.0, 0.0, speed))
	_struck.clear()
	var before: float = enemy.hp
	var deepest := -INF
	for i in int(0.7 * hz):
		await physics_frame
		var at: Vector3 = _game.player.ball_position()
		deepest = maxf(deepest, _game.ctx.terrain.height(at.x, at.z) - at.y)
	var rams := int(_struck.get(enemy.get_instance_id(), 0))
	var after: Vector3 = _game.player.state.velocity
	print("RAM %d %s %.0f m/s feet=%.1f rams=%d damage=%.1f after=%.1f (%.1f ahead) deepest=%.2f" % [
		hz, kind, speed, feet, rams, before - enemy.hp, Vector2(after.x, after.z).length(), after.z, deepest])
	_t.check("%d Hz, %s, feet %.1f m up: a ram at %.0f m/s counts once" % [hz, kind, feet, speed], rams == 1 and before > enemy.hp,
		"%d rams, %.1f damage" % [rams, before - enemy.hp])


func _leap(hz: int) -> void:
	var spot := _spot("open")
	_game.player.reset_to(spot)
	var enemy := _place("chaser", spot)
	var at: Vector3 = _game.ctx.terrain.drop_point(spot.x, spot.z + 6.0, enemy.half_height)
	enemy.global_position = at
	_hits = 0
	enemy.hit_player.connect(func(_damage, _push): _hits += 1)
	for i in hz / 6:
		await physics_frame
	enemy._begin_vault()
	enemy._begin_vault()
	var vaults := 0
	var deepest := -INF
	var fastest := 0.0
	for i in hz * 3:
		await physics_frame
		if not is_instance_valid(enemy):
			break
		vaults = enemy.vaults
		var ball: Vector3 = _game.player.ball_position()
		deepest = maxf(deepest, _game.ctx.terrain.height(ball.x, ball.z) - ball.y)
		fastest = maxf(fastest, _game.player.state.velocity.length())
	print("LEAP %d vaults=%d hits=%d fastest=%.1f deepest=%.2f" % [hz, vaults, _hits, fastest, deepest])
	_t.check("%d Hz: a chaser's leap still lands as one blow" % hz, vaults == 1 and _hits == 1, "%d leaps, %d hits" % [vaults, _hits])
