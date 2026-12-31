# smoke: fixed-fps=60 timeout=300s (two parks, from the gates into what comes after them)
extends SceneTree
# guards: src/ui/hud.gd _drop_owed setup

# A message that waits behind a gate's name belongs to that place. Whoever rolls on through the gate leaves it behind: it
# does not come up in the flight, over the next boss or in the next park. Park 2 leads into a boss, park 1 into a park.
# That it does come when the gates only close is asked in screen_layers_test.
# PLANT --plant-comes-along -> [park 1: the message stays behind], [park 2: the message stays behind]

const Game := preload("res://src/game.gd")
const Hud := preload("res://src/ui/hud.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const ClearScreen := preload("res://tests/support/clear_screen.gd")
const ScreenBoxes := preload("res://tests/support/screen_boxes.gd")

const MESSAGE := "Said before the gates"
const NEAR := 8.0
const LIFT := 1.05
const SPEED := 22.0
const CHOOSE_S := 5.0
# From the gate into the next place, and long enough there for a kept message to come up.
const FLIGHT_S := 40.0
const AFTER_S := 12.0
# Drawn frames in a second at the fixed rate this test runs at.
const DRAWN := 60.0
const DROP := "	if _toast.has(\"owed\") and not _toast.has(\"queued\"):"

var _t := T.new("message_left_behind_test")
var _game
var _shown := 0


func _initialize() -> void:
	if T.plant_active("--plant-comes-along"):
		var script: GDScript = Hud
		_t.check("the plant finds its place", script.source_code.count(DROP) == 1)
		script.source_code = script.source_code.replace(DROP, "	if false:")
		script.reload()
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await process_frame
	root.size = Vector2i(1600, 900)
	_game.ctx.calm = true
	_game.player.source = Intent.Scripted.new()
	_game.flow.press_start()
	_game.flow.choose_class(0)
	ClearScreen.openings_heard(_game)
	for stage in [1, 2]:
		await _leave(stage)
	quit(_t.verdict())


func _leave(stage: int) -> void:
	_game.flow.enter_stage(stage, Vector3(0.0, 0.0, 14.0), false)
	while _game.run.stage != stage or not _game.ctx.terrain.is_ready(stage):
		await physics_frame
	await _watch(2.0)
	var slots: Array = _game.ctx.terrain.map().gate_slots
	var slot: Dictionary = slots[slots.size() >> 1]
	var facing: Vector3 = slot["facing"]
	var at := Vector3(slot["at"].x, 0.0, slot["at"].y) - facing * NEAR
	var foot: Vector3 = _game.ctx.terrain.drop_point(at.x, at.z, LIFT)
	_put(foot, facing)
	ClearScreen.hold_ball(_game)
	await _watch(0.2)
	_game.flow.unseal()
	await _watch(5.0)
	ClearScreen.now(_game)
	_game.hud.clear_toasts()
	_game.hud.toast(MESSAGE)
	_shown = 0
	await _watch(CHOOSE_S)
	_t.check("park %d: the message waits behind the gate's name" % stage, _shown == 0 and _game.hud.toast_on_screen() == MESSAGE, "%d frames, '%s'" % [_shown, _game.hud.toast_on_screen()])
	ClearScreen.hold_ball(_game, false)
	_game.player.reset_to(foot, facing * SPEED)
	_game.player.source.hold = {"move": Vector2(0.0, 1.0)}
	var left := FLIGHT_S
	while left > 0.0 and not (_game.flow.state_name() == "boss" or _game.run.stage != stage):
		await _watch(0.25)
		left -= 0.25
	_game.player.source.hold = {}
	_t.check("park %d: the ball is through the gate and in the next place" % stage, left > 0.0, "%s, stage %d" % [_game.flow.state_name(), _game.run.stage])
	await _watch(AFTER_S)
	_t.check("park %d: the message stays behind" % stage, _shown == 0, "%d frames" % _shown)


func _put(foot: Vector3, facing: Vector3) -> void:
	_game.player.reset_to(foot, Vector3.ZERO)
	_game.player.body().global_position = foot
	_game.camera.snap(facing)


func _watch(seconds: float) -> void:
	for i in roundi(seconds * DRAWN):
		await process_frame
		if _game.hud.toast_on_screen() == MESSAGE and ScreenBoxes.of(_game).any(func(one: Dictionary) -> bool: return one.name == "message"):
			_shown += 1
