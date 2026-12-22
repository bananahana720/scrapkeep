extends SceneTree
# The bowl's floor and bank stay in the picture. The see-through hole round the ball leaves them out
# by the same curve the ball rides on, and the lens always ends on the playing side of the bank.
# PLANT --plant-flat-curve -> [the shader's bowl is the bowl the ball rides on]
# PLANT --plant-sunk-lens -> [the lens stays above the bank]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const T := preload("res://tests/support/t.gd")

var _t := T.new("brindle_bank_view_test")
var _game


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.player.source = Intent.Scripted.new()
	_game.ctx.calm = true
	Harness.start_run(_game)
	Harness.enter(_game, Vector3.RIGHT * 18.0)
	var boss = _game.boss
	boss.set_physics_process(false)
	var arena = boss.arena
	var curve: Dictionary = arena.ground_curve()
	if T.plant_active("--plant-flat-curve"):
		curve.rise = 0.0
	var off := 0.0
	for r in range(0, 60, 2):
		var at: Vector3 = arena.point_at(r * 0.7, r)
		var run := maxf(Vector2(at.x - curve.flat.x, at.z - curve.flat.z).length() - curve.flat.w, 0.0)
		off = maxf(off, absf(curve.flat.y + curve.rise * run * run - arena.ground(at)))
	_t.check("the shader's bowl is the bowl the ball rides on", off < 0.05, "worst %.3f m" % off)
	_lens(boss)
	_game.free()
	quit(_t.verdict())


func _lens(boss) -> void:
	var view = boss.works.get_node("Sightline")
	var arena = boss.arena
	var lens := Camera3D.new()
	lens.fov = 65.0
	root.add_child(lens)
	var worst := INF
	var where := ""
	var views := 0
	for r in [30.0, 44.0, 49.0, 54.0, 58.0]:
		var ball: Vector3 = arena.point_at(0.8, r, 1.05)
		for turn in range(0, 360, 20):
			for pitch in [-35.0, -12.0, 0.0, 15.0]:
				lens.global_basis = Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(turn), 0.0))
				lens.global_position = ball + lens.global_basis.z * 8.5
				view.clear_view(lens, ball)
				if T.plant_active("--plant-sunk-lens"):
					lens.global_position.y -= 0.6
				var gap: float = lens.global_position.y - arena.ground(lens.global_position)
				views += 1
				if gap < worst:
					worst = gap
					where = "r %.0f turn %d pitch %.0f" % [r, turn, pitch]
	_t.check("the lens stays above the bank", worst > 0.3, "%d views, lowest %.2f m at %s" % [views, worst, where])
	lens.free()
