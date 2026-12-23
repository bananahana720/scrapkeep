# smoke: solo timeout=180s fixed-fps=90 (waits on a mark until the water comes, then ends the fight)
# PLANT --plant-dry -> [the water stands in the tick of the hit]
extends SceneTree

# The burst that hits the player is the burst that is drawn: at the mark, in the same tick, and gone with the fight.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const View := preload("res://src/presentation/flume_pump.gd")
const WaterBurst := preload("res://src/presentation/water_burst.gd")
const T := preload("res://tests/support/t.gd")
var t := T.new("flume_blast_test")
var hz := Engine.physics_ticks_per_second
var game
var hits := 0


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		game.run.hp = game.run.max_hp


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await _frames(3)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(6)
	var w = game.flow.warden
	var driver = w.mount_driver
	var view := View.new()
	w.add_child(view)
	view.build(w)
	driver.bind_pump(view)
	var water := view.find_child("WaterBurst", true, false) as WaterBurst
	game.ctx.events.player_hit.connect(func(_amount: float, _source: String) -> void: hits += 1)
	var at: Vector3 = driver.pressure.origin + Vector3.RIGHT.rotated(Vector3.UP, 2.0) * 22.0 + Vector3.UP * 1.05
	game.player.reset_to(at)
	var early := 0
	var struck := false
	for tick in hz * 20:
		await _frames(1)
		if driver.pressure.warning > 0.0:
			game.player.reset_to(driver.pressure.strike + Vector3.UP * 1.05)
		if hits > 0:
			struck = true
			break
		early += water.standing()
	if T.plant_active("--plant-dry"):
		water.clear()
	t.check("the water hits a ball that waits on the mark", struck)
	t.eq("no water before the hit", early, 0)
	t.eq("the water stands in the tick of the hit", water.standing(), 1)
	var shown := water.get_children().filter(func(burst: Node3D) -> bool: return burst.visible)
	var apart: float = shown[0].global_position.distance_to(driver.pressure.strike) if not shown.is_empty() else INF
	t.check("and at the mark", apart < 0.01, "%.2f m" % apart)
	for i in 3:
		w.posture_model().chunks -= 1
		await _frames(2)
	t.check("the fight is over", w == null or not is_instance_valid(w) or w.posture_model().chunks == 0)
	t.eq("no water is left after the fight", water.get_children().filter(func(burst: Node3D) -> bool: return burst.visible).size(), 0)
	game.free()
	await physics_frame
	quit(t.verdict())
