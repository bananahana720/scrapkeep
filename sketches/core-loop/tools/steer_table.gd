extends SceneTree

# How far a fast ball can be steered, on flat ground, in the real PlayerBall.
# Run it on two branches to compare them:
#   godot --headless --fixed-fps 90 --path sketches/core-loop --script res://tools/steer_table.gd [-- --pilot=<id>]
# "after|" rows: one second after the key is pressed, the radius of the circle that
#   leaves along the old heading and passes through the ball, its heading and speed.
# "way|" rows: metres sideways, and metres from where a ball left alone would be.
# "held|" rows: 1.43 s after the key, sideways and how far short of rolling on.

const GameEvents := preload("res://src/core/game_events.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const Intent := preload("res://src/movement/intent.gd")
const ClassDef := preload("res://src/core/class_def.gd")

const FPS := 90
const SETTLE := 30

const W := {"move": Vector2(0.0, 1.0)}
const A := {"move": Vector2(-1.0, 0.0)}
const D := {"move": Vector2(1.0, 0.0)}
const S := {"move": Vector2(0.0, -1.0)}
const WA := {"move": Vector2(-1.0, 1.0)}
const WD := {"move": Vector2(1.0, 1.0)}
const CTRL_A := {"move": Vector2(-1.0, 0.0), "brake_held": true}
const CTRL_WA := {"move": Vector2(-1.0, 1.0), "brake_held": true}
const CTRL_D := {"move": Vector2(1.0, 0.0), "brake_held": true}

const AFTER_SPEEDS := [10.0, 14.0, 20.0, 25.0, 30.0, 40.0]
const AFTER_CASES := [["W", W], ["A", A], ["W+A", WA], ["W+D", WD], ["Ctrl+A", CTRL_A]]
const AFTER_TICK := FPS

const WAY_SPEEDS := [14.0, 20.0, 24.0, 28.0]
const WAY_AT := [90, 108, 135]
# name, keys, whether it jumps as the key goes down
const WAY_CASES := [["none", {}, false], ["W+A", WA, false], ["A", A, false], ["jump", {}, true], ["jump, W+A", WA, true],
	["jump, A", A, true], ["Ctrl+A", CTRL_A, false], ["Ctrl+W+A", CTRL_WA, false]]

const HELD := [[20.8, "W+D", WD], [13.8, "W+D", WD], [19.9, "D", D], [18.4, "S", S]]
const HELD_TICK := 129

var _player
var _source := Intent.Scripted.new()
var _queue: Array[Dictionary] = []
var _run := {}
var _straight := {}


func _initialize() -> void:
	var pilot := "pylon_engineer"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pilot="):
			pilot = arg.trim_prefix("--pilot=")
	var world := Node3D.new()
	root.add_child(world)
	var floor_body := StaticBody3D.new()
	floor_body.position = Vector3(0.0, -1.0, 0.0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2000.0, 2.0, 2000.0)
	shape.shape = box
	floor_body.add_child(shape)
	world.add_child(floor_body)
	var events = GameEvents.new()
	world.add_child(events)
	_player = PlayerBall.new()
	world.add_child(_player)
	_player.setup(Tuning.new(), events, Vector3(0.0, 1.0, 0.0))
	_player.source = _source
	_player.fit_class(ClassDef.by_id(pilot))
	for speed in AFTER_SPEEDS:
		for c in AFTER_CASES:
			_add("after", speed, c[0], c[1], false)
	for speed in WAY_SPEEDS:
		for c in WAY_CASES:
			_add("way", speed, c[0], c[1], c[2])
	for row in HELD:
		_add("held", row[0], "none", {}, false)
		_add("held", row[0], row[1], row[2], false)
		_add("held", row[0], "Ctrl+D", CTRL_D, false)


func _add(kind: String, speed: float, keys: String, hold: Dictionary, jump: bool) -> void:
	_queue.append({"kind": kind, "speed": speed, "keys": keys, "hold": hold, "jump": jump})


func _physics_process(_delta: float) -> bool:
	if _run.is_empty():
		if _queue.is_empty():
			quit(0)
			return true
		_run = _queue.pop_front()
		_player.reset_to(Vector3(0.0, 1.0, 500.0))
		_source.hold = {}
		_source.press = {}
		_run["ticks"] = -SETTLE
		_run["at"] = {}
		return false
	_run.ticks += 1
	if _run.ticks < 0:
		return false
	if _run.ticks == 0:
		_player.reset_to(_player.ball_position(), Vector3(0.0, 0.0, -float(_run.speed)))
		_run["from"] = _player.ball_position()
		_source.hold = _run.hold
		if _run.jump:
			_source.press = {"jump_pressed": true}
		return false
	# Metres to the side of the old heading, and along it.
	var gone: Vector3 = _player.ball_position() - _run.from
	var side := absf(gone.x)
	var on := -gone.z
	var v: Vector3 = _player.planar_velocity()
	match String(_run.kind):
		"after":
			if _run.ticks < AFTER_TICK:
				return false
			var radius := "straight" if side < 0.2 else "%6.0f" % ((side * side + on * on) / (2.0 * side))
			var turned := rad_to_deg(absf(atan2(v.x, -v.z)))
			print("after|%4.0f  %-7s radius %8s  heading %4.0f deg  speed %5.1f  sideways %5.1f" % [_run.speed, _run.keys, radius, turned, v.length(), side])
		"way":
			if _run.ticks in WAY_AT:
				_run.at[_run.ticks] = [gone.x, on, v.length()]
			if _run.ticks < WAY_AT[-1]:
				return false
			if _run.keys == "none":
				_straight[_run.speed] = _run.at
			var line := "way|%4.0f  %-10s" % [_run.speed, _run.keys]
			for t in WAY_AT:
				line += "  %6.1f" % absf(_run.at[t][0])
			for t in WAY_AT:
				var s: Array = _straight[_run.speed][t]
				line += "  %6.1f" % Vector2(_run.at[t][0] - s[0], _run.at[t][1] - s[1]).length()
			print(line + "  %6.1f" % _run.at[WAY_AT[1]][2])
		"held":
			if _run.ticks < HELD_TICK:
				return false
			if _run.keys == "none":
				_straight["held"] = on
			else:
				print("held|%5.1f  %-7s sideways %5.1f  short of rolling on %5.1f" % [_run.speed, _run.keys, side, float(_straight["held"]) - on])
	_run = {}
	return false
