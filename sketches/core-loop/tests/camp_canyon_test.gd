extends SceneTree

# Rule: at full boost along the canyon, both ways and hard against its walls, a ball either starts the run or meets
# ground that climbs and turns it back. It is never put back and never gets out, at 60 Hz as at 90 and 120.
const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

const RATES := [60, 90, 120]
const DRIVE_S := 6.5
# More than any ball rolls in one step: this one was set somewhere.
const SET_BACK_M := 4.0
# From where, which way in degrees from north, and whether the run waits there.
const WAYS := [[Vector2(-34.0, -66.0), 336.0, true], [Vector2(0.0, -84.0), 0.0, true], [Vector2(44.0, -66.0), 24.0, true],
	[Vector2(-40.0, 66.0), 204.0, false], [Vector2(0.0, 80.0), 180.0, false], [Vector2(44.0, 66.0), 156.0, false]]

var _t := T.new("camp_canyon_test")
var _game
var _hub
var _source := Intent.Scripted.new()


func _initialize() -> void:
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run.call_deferred()


func _run() -> void:
	while _game.flow == null:
		await process_frame
	for i in 5:
		await process_frame
	_game.ctx.calm = true
	_game.screens.prologue_enabled = false
	_game.player.source = _source
	_game.launch_take.force_live = true
	_hub = _game.camp_hub
	var usual := Engine.physics_ticks_per_second
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		for row: Array in WAYS:
			await _drive(rate, row[0], row[1], row[2])
	Engine.physics_ticks_per_second = usual
	quit(_t.verdict())


func _drive(rate: int, from: Vector2, bearing: float, out: bool) -> void:
	if not _hub.walking:
		_game.screen_key(KEY_K)
		for i in 3:
			await process_frame
	var way := Vector3(sin(deg_to_rad(bearing)), 0.0, -cos(deg_to_rad(bearing)))
	var spot: Vector3 = _hub.HUB_ORIGIN + Vector3(from.x, _hub.land.height(from.x, from.y) + 1.05, from.y)
	_game.player.reset_to(spot)
	_game.player.body().global_position = spot
	_game.player.set_velocity_now(way * 34.0)
	await physics_frame
	var last: Vector3 = _hub.to_local_point(_game.player.ball_position())
	var set_back := ""
	for i in int(DRIVE_S * rate):
		_game.camera.snap(way)
		_source.hold = {"move": Vector2(0.0, 1.0), "shift_held": true}
		_source.press = {"shift_pressed": true} if i % (rate / 2) == 0 else {}
		await physics_frame
		if _game.launch_take.busy() or _game.flow.state_name() != "title":
			break
		var here: Vector3 = _hub.to_local_point(_game.player.ball_position())
		if here.distance_to(last) > SET_BACK_M or _hub.has_node("CampRescue"):
			set_back = "after %.1f s at %s" % [i / float(rate), last.round()]
			break
		last = here
	_source.hold = {}
	_source.press = {}
	var label := "%d Hz, from %s towards %.0f" % [rate, from, bearing]
	_t.check(label + ": nothing sets the ball back", set_back.is_empty(), set_back)
	var started: bool = _game.launch_take.busy() or _game.flow.state_name() != "title"
	_t.eq(label + (": the run starts" if out else ": the ground holds it"), started, out)
	if not out:
		_t.check(label + ": and it is still on the ground there", last.y > _hub.land.height(last.x, last.z) - 1.0
			and maxf(absf(last.x), last.z) < _hub.land.SOLID_M - 3.0, str(last.round()))
	if started:
		for i in 600:
			if not _game.launch_take.busy():
				break
			_game.launch_take.advance(1.0 / rate)
			await process_frame
		_game.flow.show_title()
		for i in 3:
			await process_frame
