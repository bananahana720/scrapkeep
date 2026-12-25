# smoke: fixed-fps=60 timeout=400s (fifteen wins at the Dam, each watched for up to 15 s)
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

# The Dam's arches stand in the river that carries the ball out. A player who lets go of the stick in front of them
# after the Warden breaks, at rest or still rolling away from them, keeps the choice for LOOK_S after the arches show:
# the water takes no ball that does not press on (the idle pickup comes only later). A player who holds the stick
# toward the arches gets a card. Turning the view counts as choosing: whoever only looks round keeps the choice past the
# idle pickup too. --plant-blind takes the look away from the river: that ride goes red. --part=<n> of 2 runs every second start.

const LOOK_S := 15.0
const SHOWN_LATEST_S := 6.0
const PRESS_S := 8.0
# Metres to the arches' line, metres aside, and speed toward the arches when the Warden breaks.
const LETS_GO := [[-30.0, 0.0, 0.0], [-30.0, -8.0, 0.0], [-30.0, 16.0, 0.0], [-18.0, 16.0, 0.0], [-15.0, 0.0, 0.0],
	[-15.0, -30.0, 0.0], [-8.0, 0.0, 0.0], [-8.0, 16.0, 0.0], [-8.0, -30.0, 0.0], [-12.0, 0.0, -14.0], [-12.0, 20.0, -14.0]]
# The river takes an idle ball after 20 s. The one who looks round turns the view for a moment every LOOK_EVERY_S.
const LOOKS := [-15.0, 0.0, 0.0]
const LOOKS_S := 32.0
const LOOK_EVERY_S := 5.0
const PRESSES := [[-30.0, 0.0, 0.0], [-15.0, 16.0, 0.0], [-40.0, -16.0, 14.0]]

var _t := T.new("dam_rest_choice_test")
var _game
var _source := Intent.Scripted.new()
var _taken := ""


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	var part := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			part = int(arg.trim_prefix("--part="))
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.LAUNCH_TABLE
	root.add_child(_game)
	for i in 2:
		await process_frame
	_game.ctx.calm = true
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.ctx.events.reward_chosen.connect(func(id: String) -> void: _taken = id)
	for i in 3:
		await process_frame
	for i in LETS_GO.size():
		if part < 0 or i % 2 == part:
			await _win(LETS_GO[i], false)
	if part <= 0:
		await _win(LOOKS, false, true)
	for i in PRESSES.size():
		if part < 0 or i % 2 == part:
			await _win(PRESSES[i], true)
	quit(_t.verdict())


func _win(start: Array, presses: bool, looks := false) -> void:
	_source.hold = {}
	_game.flow.enter_stage(1, Vector3(0.0, 0.0, 14.0), false)
	for i in 900:
		if _game.run.stage == 1 and _game.ctx.terrain.is_ready(1):
			break
		await physics_frame
	for i in 3:
		await physics_frame
	var slots: Array = _game.ctx.terrain.map().gate_slots
	var slot: Dictionary = slots[slots.size() >> 1]
	var facing: Vector3 = slot["facing"]
	var line := Vector3(slot["at"].x, 0.0, slot["at"].y)
	var at: Vector3 = line + facing * start[0] + facing.cross(Vector3.UP) * start[1]
	_game.player.reset_to(_game.ctx.terrain.drop_point(at.x, at.z, 1.05), facing * start[2])
	_game.camera.snap(facing)
	_taken = ""
	_game.flow.unseal()
	if presses:
		_source.hold = {"move": Vector2(0.0, 1.0)}
	if looks and T.plant_active("--plant-blind"):
		_game.flow._exit_ride.looks = Callable()
	var hz := Engine.physics_ticks_per_second
	var watched := LOOKS_S if looks else PRESS_S if presses else LOOK_S
	var shown := -1
	var took := -1
	for i in roundi((SHOWN_LATEST_S + maxf(LOOK_S, watched)) * hz):
		await physics_frame
		if shown < 0 and _game.ctx.build.gates.is_open() and _game.ctx.build.gates.visible:
			shown = i
		if looks and i % roundi(LOOK_EVERY_S * hz) == 0:
			_game.camera.look(Vector2(40.0 if i % roundi(2.0 * LOOK_EVERY_S * hz) == 0 else -40.0, 0.0))
		if _taken != "":
			took = i
			break
		if shown >= 0 and i - shown >= roundi(watched * hz):
			break
	var label := "%.0f m from the arches, %.0f m aside, %.0f m/s" % [-start[0], start[1], start[2]]
	var ends: Vector3 = _game.player.shown_position() - line
	var told := "shown after %.1f s, card %s, ends %.0f m from them" % [float(shown) / hz, "after %.1f s more" % (float(took - shown) / hz) if took >= 0 else "none", -ends.dot(facing)]
	if presses:
		_t.check("%s, pressing on: gets a card" % label, shown >= 0 and took >= 0, told)
	else:
		_t.check("%s, %s: keeps the choice for %.0f s" % [label, "only looking round" if looks else "stick let go", watched], shown >= 0 and took < 0, told)
