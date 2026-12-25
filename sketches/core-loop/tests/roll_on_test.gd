extends "res://tests/graze_test.gd"
# smoke: solo fixed-fps=60 timeout=300s

# A light machine that lives through a ram gives way: the ball rolls on with most of its speed, straight ahead, and the
# machine flies to the side, out of its way. A row of them slows the ball, one after another. The side of one costs less.
# PLANT --plant-stands -> [90 Hz, a ram at 26 m/s: the ball rolls on]: no machine gives way, so the ball bounces back

const LIGHT := "chaser"
const SHARE := 0.85
const SHARE_OFF := 0.03
const STRAIGHT := 0.05
# Where the machine is a third of a second after the ram: this far beside the ball's way.
const ASIDE_M := 1.5
const ROW := 4
const ROW_GAP_M := 5.0

var _rams := {}


func _suite() -> String:
	return "roll_on_test"


func _all() -> void:
	_game.player.heft_of = func() -> float: return 1.0
	_game.events.enemy_struck.connect(func(enemy: Node3D, kind: String, _force: float):
		if kind == "ram":
			_rams[enemy] = int(_rams.get(enemy, 0)) + 1)
	for hz in rates:
		Engine.physics_ticks_per_second = hz
		for speed: float in [14.0, 26.0, 34.0]:
			await _one(speed, 0.0, hz)
		await _one(26.0, 1.6, hz)
		await _row(hz)


func _light(at: Vector3) -> Node3D:
	var enemy = _game.ctx.spawner.muster(PackMuster.recruit(LIGHT), at + Vector3(0.0, 30.0, 0.0))
	enemy.velocity = Vector3.ZERO
	enemy.set_physics_process(false)
	enemy.max_hp = 100000.0
	enemy.hp = enemy.max_hp
	_stand(enemy, at.x, at.z)
	if T.plant_active("--plant-stands"):
		enemy.kind = "warden"
	return enemy


# The ball goes back first, or the next machine is set down on it.
func _clear_ground() -> void:
	_game.player.reset_to(_spot("open"))
	for enemy in get_nodes_in_group("enemy"):
		enemy.free()


func _one(speed: float, beside: float, hz: int) -> void:
	_clear_ground()
	var spot := _spot("open")
	var enemy := _light(spot + Vector3(beside, 0.0, 9.0))
	for i in 2:
		await physics_frame
	_rams.clear()
	_game.player.reset_to(spot, Vector3(0.0, 0.0, speed))
	var came := speed
	var met := -1
	for i in hz:
		if met < 0:
			came = _game.player.planar_velocity().length()
		await physics_frame
		if met < 0 and _rams.has(enemy):
			met = i
			# From here on it flies by its own rules.
			enemy.set_physics_process(true)
		if met >= 0 and i >= met + hz / 3:
			break
	var now: Vector3 = _game.player.planar_velocity()
	var label := "%d Hz, a ram at %.0f m/s%s: " % [hz, speed, " on its side" if beside > 0.0 else ""]
	var share := now.length() / came
	_t.check(label + "the ball rolls on", met >= 0 and now.z > 0.0 and share >= SHARE - SHARE_OFF and share <= (1.0 if beside > 0.0 else SHARE + SHARE_OFF), "%.0f %% left" % (share * 100.0))
	_t.check(label + "straight ahead", absf(now.x) <= now.length() * STRAIGHT, "%.1f m/s to the side" % now.x)
	_t.check(label + "the machine lies beside its way", absf(enemy.global_position.x - spot.x) >= ASIDE_M, "%.1f m" % (enemy.global_position.x - spot.x))
	_t.check(label + "it took its damage, once", enemy.hp < enemy.max_hp and _rams.get(enemy, 0) == 1, "%d rams" % _rams.get(enemy, 0))


func _row(hz: int) -> void:
	_clear_ground()
	var spot := _spot("open")
	var row := range(ROW).map(func(k: int) -> Node3D: return _light(spot + Vector3(0.0, 0.0, 8.0 + ROW_GAP_M * k)))
	for i in 2:
		await physics_frame
	_rams.clear()
	_game.player.reset_to(spot, Vector3(0.0, 0.0, 30.0))
	for i in 2 * hz:
		await physics_frame
		if _game.player.ball_position().z > spot.z + 8.0 + ROW_GAP_M * ROW:
			break
	var left: float = _game.player.planar_velocity().length()
	var least := 30.0 * pow(SHARE - SHARE_OFF, ROW)
	_t.check("%d Hz, a row of %d: each is rammed once and each costs its share" % [hz, ROW],
		row.all(func(enemy) -> bool: return _rams.get(enemy, 0) == 1) and left >= least and left <= 30.0 * pow(SHARE + SHARE_OFF, ROW),
		"%.1f m/s left of 30, rams %s" % [left, str(_rams.values())])
