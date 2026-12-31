extends "res://tests/graze_test.gd"
# smoke: solo fixed-fps=60 timeout=300s

# What a hit takes from a rolling ball, in a few fixed numbers at 60, 90 and 120 ticks a second. The table says what they
# are meant to be, and a number that has moved is red until somebody says that it was meant. The limits stand in graze_test.
# PLANT --plant-slow -> [rams a lobber at 26 m/s that lives: m/s ahead]

const PlayerBall := preload("res://src/movement/player_ball.gd")
const Table := preload("res://tests/support/handling_table.gd")

const HIT_MPS := 26.0


func _suite() -> String:
	return "handling_hits_test"


func _all() -> void:
	var table := Table.new(_suite())
	_t = table.t
	_game.combat.heft_override = 1.0
	for hz: int in rates:
		Engine.physics_ticks_per_second = hz
		var out := await _pass("chaser", DEEP_M[1], hz)
		table.note("grazes a chaser at %.0f m/s: per cent kept" % GRAZE_MPS, hz, 100.0 * out.left)
		for kind: String in ["chaser", "lobber", "ballast_heavy"]:
			table.note("rams a %s at %.0f m/s that ends: m/s ahead" % [kind, HIT_MPS], hz, await _rams(kind, 5.0, hz))
			table.note("rams a %s at %.0f m/s that lives: m/s ahead" % [kind, HIT_MPS], hz, await _rams(kind, 100000.0, hz))
	table.compare()


func _rams(kind: String, hp: float, hz: int) -> float:
	var spot := _spot("open")
	var player: PlayerBall = _game.player
	# The ball goes back first, or the next machine is set down on it.
	player.reset_to(spot)
	var enemy: Enemy = _place(kind, spot)
	enemy.set_physics_process(false)
	enemy.max_hp = hp
	enemy.hp = hp
	_stand(enemy, spot.x, spot.z + 9.0)
	for i in 2:
		await physics_frame
	player.reset_to(spot, Vector3(0.0, 0.0, HIT_MPS * (0.98 if T.plant_active("--plant-slow") else 1.0)))
	var least := INF
	for i in roundi(0.5 * hz):
		await physics_frame
		least = minf(least, player.state.velocity.z)
	return least
