extends SceneTree
# guards: src/ui/hud.gd _process

# The mark on an open boss goes with the fight: 0.3 s after the boss has fallen nothing of it stands over
# the death scene, in slow motion either. The other marks of a fight are gone as well.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Harness := preload("res://tests/doubles/boss_harness.gd")

var _t := preload("res://tests/support/t.gd").new("boss_spot_end_test")
var _game
var _open_thing := Node3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	await physics_frame
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	Harness.start_run(_game)
	Harness.enter(_game, Vector3(18.0, 0.0, 0.0))
	for i in 3:
		await physics_frame
	_game.add_child(_open_thing)
	var spot = _game.hud.boss_spot
	_open(spot)
	_t.check("in the fight the mark stands on the open boss", _game.flow.in_play() and spot.shown() and spot.open())
	_game.events.boss_defeated.emit()
	_t.check("the boss has fallen, and play with it", not _game.flow.in_play() and _game.flow.state_name() == "victory", _game.flow.state_name())
	for pace: float in [1.0, 0.25]:
		_open(spot)
		Engine.time_scale = pace
		await _real(0.3)
		_t.check("at pace %.2f nothing stands 0.3 s later" % pace, not spot.shown() and not spot.open(), "%s" % spot.spot())
	Engine.time_scale = 1.0
	var hud = _game.hud
	var left := {"danger": hud.danger_mark.visible, "stop": hud.stop_ring.shown(), "way": hud.way_picture.visible,
		"keys": hud.key_glyphs.visible, "steps": hud.first_steps.visible, "part": hud.part_name.visible, "edge": hud.edge_markers.visible}
	_t.eq("no other mark of the fight stands either", left.keys().filter(func(what): return left[what]), [])
	_game.queue_free()
	quit(_t.verdict())


# The mark as a fight's last frame leaves it: fully there, on something in the middle of the picture.
func _open(spot) -> void:
	var cam: Camera3D = root.get_viewport().get_camera_3d()
	_open_thing.global_position = cam.global_position - cam.global_basis.z * 20.0 - Vector3.UP * spot.LIFT_M
	spot.step(1.0, _open_thing, cam, 0.0, 0.6)


# As a clock on the wall counts, whatever the game's pace.
func _real(seconds: float) -> void:
	while seconds > 0.0:
		await process_frame
		seconds -= root.get_process_delta_time() / Engine.time_scale
