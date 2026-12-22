extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const T := preload("res://tests/support/t.gd")

var t := T.new("crown_crews_test")
var g


func _initialize() -> void:
	SimClock.ticks = true
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = 90
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	g.ctx.calm = true
	g.player.source = Intent.Scripted.new()
	g.flow.press_start()
	g.flow.choose_class(0)
	await physics_frame
	g.flow.enter_stage(6, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	var d = g.world.director
	var pieces = g.ctx.destructibles
	var works = g.world.crown_works
	var id := "alcove_anchor_crew"
	var home: Dictionary = d.home_row(id)
	t.check("live anchor crew", d.home_live(id) and home.enemy == "anchor_crew" and pieces.has_piece("camp_" + id))
	d.arrivals.append({"kind": d.KIND_NAMES.find(home.enemy), "at": home.at, "left": 5.0})
	if not T.plant_active("--plant-home"):
		pieces.hit_piece("camp_" + id, "ram", 100, Vector3.ZERO, Vector3.LEFT, 18)
	t.check("winch shuts down the crew", not d.home_live(id) and d.arrivals.is_empty() and d.request_arrivals(home.enemy, 1, Vector2.ZERO, Vector2.UP) == 0)
	works.step(1.0)
	t.check("winch lowers corner", works.ledge_open() and pieces.state_of("yard_peg_1") == "shattered")
	g.flow.enter_stage(6, Vector3.ZERO, true)
	works = g.world.crown_works
	pieces = g.ctx.destructibles
	t.check("retry restores", not works.ledge_open() and g.world.director.home_live(id))
	for i in 4:
		if i == 3 and T.plant_active("--plant-peg"):
			continue
		pieces.hit_piece("yard_peg_%d" % (i + 1), "ram", 100, Vector3.ZERO, Vector3.LEFT, 18)
		works.step(1.0)
		t.eq("peg %d" % (i + 1), works.ledge_open(), i == 3)
	t.check("last tie releases ledge", works.ledge_open())
	g.free()
	quit(t.verdict())
