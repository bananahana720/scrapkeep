# smoke: timeout=600s fixed-fps=90
extends SceneTree
# The run recorder on one ordinary blow: below cruise it finds the ball and costs health; from cruise up it
# finds the ball, slides off and costs nothing.
# PLANT --plant-unheard-glance -> [at 24 m/s: found]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tools/support/boss_harness.gd")
const DangerLog := preload("res://tools/danger_log.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("danger_log_test")


func _initialize() -> void:
	_run()


func _run() -> void:
	var game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	game.flow.force_warden = false
	Harness.start_run(game)
	game.flow.enter_stage(1, Vector3.ZERO, false)
	for i in 180:
		await physics_frame
	game.run.set_max_hp(100000.0)
	game.run.hp = 100000.0
	var spot: Vector3 = game.player.ball_position()
	var mini = game.ctx.spawner.spawn_enemy("miniboss", spot + Vector3(60.0, 2.0, 60.0))
	mini.set_physics_process(false)
	mini.set_process(false)
	var rows := []
	var recorder := DangerLog.new()
	recorder.setup(game, func(row: Dictionary): rows.append(row), func() -> String: return "test")
	if T.plant_active("--plant-unheard-glance"):
		for link: Dictionary in game.run.blow_spared.get_connections():
			game.run.blow_spared.disconnect(link["callable"])
	for case in [[12.0, true], [24.0, false]]:
		for i in 270:
			await physics_frame
		game.run.advance(3.0)
		rows.clear()
		game.player.reset_to(spot, Vector3.RIGHT * case[0])
		mini.hit_player.emit(10.0, Vector3.BACK)
		var found := rows.filter(func(r): return r["row"] == "hit" or (r["row"] == "spared" and r["why"] == "speed"))
		var cost := rows.filter(func(r): return r["row"] == "hit" and r["lost"] > 0.0)
		_t.eq("at %d m/s: found" % case[0], found.size(), 1)
		_t.eq("at %d m/s: cost health" % case[0], cost.size() == 1, case[1])
	recorder.close()
	game.free()
	quit(_t.verdict())
