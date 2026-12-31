# smoke: solo timeout=180s fixed-fps=90
extends SceneTree

# guards: src/combat/enemy.gd _heard _step_arrival
# guards: src/combat/plated_brute.gd _affix_warn attack_lead
# PLANT --plant-silent -> [it calls out before anything else]
# PLANT --plant-no-wait -> [its first mark comes only when the call has had its time]
# PLANT --plant-short -> [the big machine's longer warning is whole]
#
# A big elite behind the ball that the player has not seen: it calls out from its side, then gives the player time to turn,
# and only then lays the mark of its trick, with the whole warning a mark of that size has.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Affixes := preload("res://src/combat/elite_affixes.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const Enemy := preload("res://src/combat/enemy.gd")
const Brute := preload("res://src/combat/plated_brute.gd")
const T := preload("res://tests/support/t.gd")
const TRICK := "cave_tremor"
# It waits so far behind the ball that the camera, which hangs behind it too, does not see it. Then it stands close by.
const AWAY_M := 22.0
const CLOSE_M := 4.5
const LIMIT_S := 10.0
const PLANTS := {
	"--plant-silent": ["res://src/combat/enemy.gd", "		_reaction_bus.world_fact.emit(\"machine_calls\", global_position)\n", ""],
	"--plant-no-wait": ["res://src/combat/enemy.gd", "_called_left = CALL_LEAD_S", "_called_left = 0.0"],
	"--plant-short": ["res://src/combat/plated_brute.gd", " + (mark_size - 1.0) * AFFIX_GROWN_WARN", ""],
}

var t := T.new("elite_call_test")


func _initialize() -> void:
	for plant: String in PLANTS:
		if T.plant_active(plant):
			var script: GDScript = load(PLANTS[plant][0])
			assert(script.source_code.contains(PLANTS[plant][1]), "the planted line is gone")
			script.source_code = script.source_code.replace(PLANTS[plant][1], PLANTS[plant][2])
			@warning_ignore("return_value_discarded")
			script.reload()
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null or game.combat == null:
		await physics_frame
	game.ctx.rng.seed = 11
	game.player.source = Intent.Scripted.new()
	@warning_ignore("unsafe_method_access")
	game.flow.press_start()
	@warning_ignore("unsafe_method_access")
	game.flow.choose_class(0)
	for frame in 30:
		await physics_frame
	@warning_ignore("unsafe_method_access")
	game.run.set_max_hp(99999.0)
	Enemy.reset_for_tests()
	@warning_ignore("unsafe_method_access")
	var ball: Vector3 = game.ctx.terrain.drop_point(169.0, 481.0, 1.05)
	var rate := float(Engine.physics_ticks_per_second)
	var now := [0.0, INF]
	game.events.world_fact.connect(func(fact: String, at: Vector3) -> void:
		if fact == "machine_calls" and at.distance_to(ball) < AWAY_M * 1.5:
			now[1] = minf(now[1], now[0]))
	@warning_ignore("unsafe_method_access")
	game.player.reset_to(ball)
	@warning_ignore("unsafe_method_access")
	game.camera.snap(Vector3.FORWARD)
	@warning_ignore("unsafe_method_access")
	var brute: Brute = game.combat.spawn_enemy("plated_brute", ball + Vector3(0.0, 0.8, AWAY_M))
	@warning_ignore("return_value_discarded")
	Affixes.apply_to_enemy(brute, TRICK, 2)
	brute.take_rank({"size": PackMuster.size_of("plated_brute", true), "lead": true})
	brute.walk_speed = 0.0
	for frame in int(LIMIT_S * rate):
		if brute.in_play():
			break
		await physics_frame
	var marked := INF
	var struck := INF
	game.player.source.hold = {"brake_held": true}
	while now[0] < LIMIT_S and struck == INF:
		@warning_ignore("unsafe_method_access")
		game.camera.snap(Vector3.FORWARD)
		@warning_ignore("unsafe_method_access")
		game.player.reset_to(ball)
		brute.global_position.x = ball.x
		brute.global_position.z = ball.z + (AWAY_M if brute.get_meta("arrival_state") == "entering" else CLOSE_M)
		await physics_frame
		now[0] += 1.0 / rate
		if marked == INF and brute.telegraph() != null:
			marked = now[0]
		if brute.affix_attacks > 0:
			struck = now[0]
	@warning_ignore("return_value_discarded")
	t.check("it calls out before anything else", now[1] < marked, "call %.2f s, mark %.2f s" % [now[1], marked])
	@warning_ignore("return_value_discarded")
	t.check("its first mark comes only when the call has had its time", marked >= Enemy.CALL_AFTER_S + Enemy.CALL_LEAD_S, "%.2f s" % marked)
	var whole: float = Affixes.row(TRICK)["warn_seconds"] + (brute.mark_size - 1.0) * Brute.AFFIX_GROWN_WARN
	@warning_ignore("return_value_discarded")
	t.near("the big machine's longer warning is whole", struck - marked, whole, 0.03)
	@warning_ignore("return_value_discarded")
	t.check("and longer than that of a small one", whole > Affixes.row(TRICK)["warn_seconds"] + 0.1, "%.2f s" % whole)
	game.free()
	quit(t.verdict())
