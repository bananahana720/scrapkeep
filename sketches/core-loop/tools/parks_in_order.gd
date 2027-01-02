extends "res://tools/crossing_check.gd"

# Plays the parks of a run in order from the menu and names every long picture (scripts/parks-in-order.mjs).
# The game's own machines come at their own time. The ball rolls a circle where it landed, the machine nearest to it falls
# now and then, and after STAY_S the next park is entered behind the shut spray. The bosses between them are left out, so
# the game has less time for the next park than with a player.
# --parks=N goes no further than park N.

const Intent := preload("res://src/movement/intent.gd")
const STAY_S := 60.0
const LONG_MS := 50.0
const FALL_S := 1.5
const FALL_NEAR_M := 60.0
const TURN_S := 3.0

var _stage := 0
var _entered_at := 0.0
var _before := 0
var _made := 0
var _longs: Array[float] = []
var _parks := 3


@warning_ignore_start("return_value_discarded", "unsafe_method_access", "unsafe_property_access", "unsafe_cast", "untyped_declaration", "integer_division")
func _drawn() -> void:
	var now := Time.get_ticks_usec()
	var made := 0
	for kind: int in KINDS:
		made += RenderingServer.get_rendering_info(kind)
	var ms := (now - _before) / 1000.0
	if _before > 0 and _stage > 0 and ms >= LONG_MS:
		_longs.append(ms)
		print("PARKS park %d, %.1f s after control: picture of %.0f ms, %d new pipelines, %s, %d machines" % [_stage, now / 1e6 - _entered_at, ms,
			made - _made, _readiness(), get_tree().get_nodes_in_group("enemy").size()])
	_made = made
	_before = now
	_frames += 1


func _readiness() -> String:
	var warm: Node = game.get_node_or_null("BakeWarm")
	return "all ready" if warm != null and warm.is_warmed() else "not all ready"


func _play(stage: int) -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--parks="):
			_parks = int(arg.get_slice("=", 1))
	var pressed := Time.get_ticks_msec()
	await super(stage)
	print("PARKS %.1f s from the button to control" % ((Time.get_ticks_msec() - pressed) / 1000.0))
	game.player.source = Intent.Scripted.new()
	await _stay(stage)
	while stage < _parks:
		stage += 1
		_stage = 0
		pressed = Time.get_ticks_msec()
		var enter: Callable = game.flow.enter_stage.bind(stage, Vector3.ZERO, false)
		if not game.cross_under_spray(enter):
			enter.call()
		await super(stage)
		print("PARKS %.1f s behind the spray before park %d" % [(Time.get_ticks_msec() - pressed) / 1000.0, stage])
		await _stay(stage)
	print("PARKS_RESULT parks=%d" % stage)
	get_tree().quit()


func _stay(stage: int) -> void:
	game.run.set_max_hp(999999.0)
	_stage = stage
	_longs.clear()
	_entered_at = Time.get_ticks_usec() / 1e6
	var home: Vector3 = game.player.ball_position()
	var began := Time.get_ticks_msec()
	var fell := 0.0
	var ready_at := -1.0
	while Time.get_ticks_msec() - began < STAY_S * 1000.0:
		await get_tree().physics_frame
		var s := (Time.get_ticks_msec() - began) / 1000.0
		if ready_at < 0.0 and _readiness() == "all ready":
			ready_at = s
		if get_tree().paused:
			await _press(KEY_1)
			continue
		var turn := TAU * fmod(s, TURN_S) / TURN_S
		game.player.source.hold = {"move": Vector2(cos(turn), sin(turn)) * 0.35}
		game.run.hp = game.run.max_hp
		if game.player.ball_position().distance_to(home) > 25.0:
			game.player.reset_to(home, Vector3.ZERO)
		if s - fell >= FALL_S:
			fell = s
			_beat_one()
	_longs.sort()
	print("PARKS_SUM park %d: %d pictures over %d ms in %d s, longest %.0f ms, all ready after %.1f s" % [stage, _longs.size(), LONG_MS, STAY_S,
		_longs[-1] if not _longs.is_empty() else 0.0, ready_at])


func _beat_one() -> void:
	var ball: Vector3 = game.player.ball_position()
	var nearest: Node3D = null
	for enemy: Node3D in get_tree().get_nodes_in_group("enemy"):
		if int(enemy.get_meta("pack_seq", -1)) < 0 or enemy.is_queued_for_deletion() or enemy.is_dead():
			continue
		var gap := enemy.global_position.distance_to(ball)
		if gap < FALL_NEAR_M and (nearest == null or gap < nearest.global_position.distance_to(ball)):
			nearest = enemy
	if nearest != null:
		nearest.take_damage(1.0e6)
