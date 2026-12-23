extends SceneTree

# The Sinkhole's roof, what it leaves behind: a still ball at twelve places under each slab is never
# inside the pieces and can roll away, and the falls end the same at 60, 90 and 120 Hz. A shoring set
# comes down whole whichever of its posts is knocked out, without a script error.

const Game := preload("res://src/game.gd")
const PitProps := preload("res://src/world/pit_props.gd")
const Destructibles := preload("res://src/world/destructibles.gd")
const T := preload("res://tests/support/t.gd")

const STAGE := 4
const SET := "sink_set_mouth_door"
const SLABS := ["great_roof_crew", "great_roof_east"]

var _t := T.new("sink_roof_rest_test")
var _game
var _errors := ScriptErrors.new()


class ScriptErrors:
	extends Logger
	var lines: Array[String] = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool,
			error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == Logger.ERROR_TYPE_SCRIPT:
			lines.append("%s:%d %s %s" % [file, line, code, rationale])


class StubState:
	var velocity := Vector3.ZERO


class StubPlayer extends RefCounted:
	var state := StubState.new()
	var at := Vector3(0, 500, 0)

	func shown_position() -> Vector3:
		return at

	func shift_to(point: Vector3) -> void:
		at = point

	func add_velocity(push: Vector3) -> void:
		state.velocity += push


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	await _until(func() -> bool: return _game.flow != null)
	_game.ctx.calm = true
	_game.flow.press_start()
	_game.flow.choose_class(0)
	await _ticks(20)

	await _check_sets()
	for i in SLABS.size():
		await _check_resting(i)
	await _check_rates()
	_game.queue_free()
	await process_frame
	await process_frame
	quit(_t.verdict())


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame


func _until(done: Callable, ticks := 900) -> bool:
	for i in ticks:
		if done.call():
			return true
		await physics_frame
	return done.call()


func _fresh() -> void:
	for enemy in get_nodes_in_group("enemy"):
		enemy.queue_free()
	_game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	await _ticks(4)


func _falls() -> Node:
	return _game.world.falls


func _dest() -> Node:
	return _game.ctx.destructibles


func _on_ground(x: float, z: float, lift := 1.05) -> Vector3:
	return Vector3(x, _game.ctx.terrain.height(x, z) + lift, z)


func _timbers() -> Array:
	return _falls().parts_of(SLABS[0])


func _strike(id: String) -> void:
	_dest().hit_piece(id, "ram", 1000.0, _dest().bounds_of(id).get_center(), Vector3.FORWARD, 14.0)


func _check_sets() -> void:
	for post in 2:
		await _fresh()
		var at: Vector3 = _falls().rest_of(SET)
		_game.player.reset_to(_on_ground(at.x + 30.0, at.z), Vector3.ZERO)
		await _ticks(2)
		_errors.lines.clear()
		OS.add_logger(_errors)
		_strike(_falls().parts_of(SET)[post])
		var down: bool = await _until(func() -> bool: return _falls().state_of(SET) == "down")
		OS.remove_logger(_errors)
		_t.check("post %d of the shoring set at the mouth door brings it down, with no script error" % post,
			down and _errors.lines.is_empty(), "%s %s" % [_falls().state_of(SET), _errors.lines])


func _rolls_away() -> bool:
	var from: Vector3 = _game.player.ball_position()
	for dir: Vector3 in [Vector3.BACK, Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD]:
		_game.player.reset_to(from, dir * 12.0)
		await _ticks(60)
		var to: Vector3 = _game.player.ball_position()
		if Vector2(to.x - from.x, to.z - from.z).length() > 4.0:
			return true
	return false


func _check_resting(slab: int) -> void:
	var stuck: Array = []
	var pushed := 0
	for i in 12:
		await _fresh()
		var mid: Vector3 = _falls().rest_of(SLABS[slab])
		var spot := _on_ground(mid.x - 4.5 + (i % 4) * 3.0, mid.z - 3.0 + (i / 4) * 3.0)
		_game.player.reset_to(spot, Vector3.ZERO)
		await _ticks(2)
		for k in (slab + 1) * 2:
			_strike(_timbers()[k])
		await _until(func() -> bool: return _falls().state_of(SLABS[slab]) == "down")
		await _ticks(90)
		var ball: Vector3 = _game.player.ball_position()
		if Vector2(ball.x - spot.x, ball.z - spot.z).length() > 1.0:
			pushed += 1
		var sunk: bool = ball.y < _game.ctx.terrain.height(ball.x, ball.z) + 0.6
		if _falls().state_of(SLABS[slab]) != "down" or sunk or not await _rolls_away():
			stuck.append("%d %s->%s sunk=%s" % [i, str(spot), str(ball), str(sunk)])
	print("MEASURE %s still ball underneath: %d of 12 free, %d pushed on" % [SLABS[slab], 12 - stuck.size(), pushed])
	_t.check("%s on a still ball at twelve places leaves it free" % SLABS[slab], stuck.is_empty(), str(stuck))


# The module alone at three physics rates: where everything ends up must not depend on the rate.
func _check_rates() -> void:
	await _fresh()
	var rows: Array = _game.ctx.terrain.map().park.fall_rows
	var ends := {}
	for hz: float in [60.0, 90.0, 120.0]:
		var pieces := Destructibles.new()
		root.add_child(pieces)
		pieces.build({"destructible_rows": []}, {"no_visuals": true})
		var falls := PitProps.new()
		root.add_child(falls)
		var player := StubPlayer.new()
		falls.build(rows, {"height": Callable(_game.ctx.terrain, "height"), "pieces": pieces, "player": player,
			"gravity": _game.ctx.tuning.f("gravity"), "draw": false}, {})
		for part: String in falls.parts_of(SLABS[0]).slice(0, 4):
			pieces.hit_piece(part, "ram", 1000.0, pieces.bounds_of(part).get_center(), Vector3.FORWARD, 14.0)
		var took := 0
		for i in int(8.0 * hz):
			falls.step(1.0 / hz)
			if took == 0 and falls.state_of(SLABS[0]) == "down":
				took = i + 1
		var at: Array = [falls.state_of(SLABS[0]), falls.state_of(SLABS[1]), falls.state_of("great_roof_east")]
		for body: StaticBody3D in falls.find_children("*", "StaticBody3D", true, false):
			at.append([body.collision_layer, body.global_position.snapped(Vector3.ONE * 0.05)])
		ends[hz] = at
		_t.check("at %d Hz the slab lands in %.2f s" % [int(hz), took / hz], took > 0 and took / hz > 1.0 and took / hz < 3.5)
		falls.free()
		pieces.free()
	_t.eq("same end at 90 Hz as at 60", ends[90.0], ends[60.0])
	_t.eq("same end at 120 Hz as at 60", ends[120.0], ends[60.0])
