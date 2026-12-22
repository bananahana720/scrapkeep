extends SceneTree
# The bracket sits on what it names in the picture the player gets. The bowl corrects the lens late
# in the frame, so a mark placed before that trails its load by metres on the bank.
# PLANT --plant-early-marks -> [the bracket stays on the hanging load]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")
const T := preload("res://tests/support/t.gd")
const FRAMES := 90
const SLIP_PX := 1.5

var _t := T.new("brindle_bracket_test")
var _game
var _worst := 0.0
var _seen := 0


class Last extends Node:
	var each: Callable

	func _process(_delta: float) -> void:
		each.call()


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
	var marks = _game.hud.edge_markers
	if T.plant_active("--plant-early-marks"):
		marks.process_priority = 0
	boss.set_physics_process(false)
	Harness.put_ball(_game, boss.arena.point_at(0.4, 53.0, 1.05))
	boss.works.lift(0, _game.player.shown_position(), _game.run)
	var dt := 1.0 / Engine.physics_ticks_per_second
	for i in roundi(2.0 / dt):
		boss.advance(dt)
	boss.set_physics_process(true)
	marks.objective_id = "break_brindle"
	_game.camera.snap((boss.works.loads[0].global_position - _game.player.shown_position()).slide(Vector3.UP).normalized())
	var last := Last.new()
	last.process_priority = 1000
	last.each = _measure.bind(boss, marks)
	root.add_child(last)
	for i in FRAMES:
		await process_frame
	_t.check("the bracket stays on the hanging load", _seen > 0 and _worst < SLIP_PX, "%d frames, worst %.1f px" % [_seen, _worst])
	last.free()
	_game.free()
	quit(_t.verdict())


func _measure(boss, marks) -> void:
	var cam: Camera3D = root.get_camera_3d()
	for target in boss.plate_targets():
		if cam.is_position_behind(target.at):
			continue
		var want := cam.unproject_position(target.at)
		if not root.get_visible_rect().has_point(want):
			continue
		for mark in marks.shown():
			if mark.has("box"):
				_seen += 1
				_worst = maxf(_worst, mark.box.get_center().distance_to(want))
