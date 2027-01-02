extends RefCounted

# The same measures for every bullet pattern: balls of the real game roll at it, half of them steered by the robot reader,
# half straight on. A pattern under test is a pattern_system.gd, built by
# `make(ball_at: Callable, ahead: Vector3, root: Node, seed: int)`. Every ball has a pattern and a lane of its own.

const Danger := preload("res://src/combat/patterns/danger.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const PatternSystem := preload("res://src/combat/patterns/pattern_system.gd")
const Reader := preload("res://tests/support/pattern_reader.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const AHEAD := Vector3.FORWARD
# The pattern under test keeps to its own lane.
const LANE_M := 160.0
const AGAIN_S := 0.6


class Pass:
	var player: PlayerBall
	var source: Intent.Scripted
	var reader: Reader
	var pattern: PatternSystem
	var speed := 0.0
	var steers := false
	var from := Vector3.ZERO
	var was := Vector3.ZERO
	var hits := 0
	var near := 0
	var top := 0.0
	var _deaf_until := 0.0
	var _close := {}

	func step(clock: float, delta: float) -> void:
		var at := player.ball_position()
		if steers:
			var right := reader.steer(clock, at, player.state.velocity, AHEAD, pattern.dangers)
			source.hold = {"move": Vector2(right, 1.0)}
		for one: Danger in pattern.dangers(delta * 2.0):
			var room := one.room(was, at, 0.0, delta)
			if room < 0.0 and clock >= _deaf_until:
				hits += 1
				_deaf_until = clock + AGAIN_S
			elif room < 1.5 and not _close.has(one.id):
				_close[one.id] = true
				near += 1
		pattern.step(delta)
		was = at


var root: Node
var passes: Array[Pass] = []
var clock := 0.0


func _init(root_: Node) -> void:
	root = root_
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40000.0, 4.0, 4000.0)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(0.0, -2.0, 0.0)
	root.add_child(floor_body)


func ball(lane: int, speed: float, hold: Dictionary) -> Pass:
	var one := Pass.new()
	var events := GameEvents.new()
	root.add_child(events)
	one.player = PlayerBall.new()
	root.add_child(one.player)
	one.from = Vector3(LANE_M * (lane - 60), Tuning.RADIUS + 0.02, 900.0)
	one.player.setup(Tuning.new(), events, one.from)
	one.source = Intent.Scripted.new()
	one.source.hold = hold
	one.player.source = one.source
	one.player.drive_basis = Basis.IDENTITY
	one.player.reset_to(one.from, AHEAD * speed)
	one.was = one.from
	one.speed = speed
	return one


func send(make: Callable, speed: float, steers: bool, times: int) -> void:
	for i in times:
		var one := ball(passes.size(), speed, {"move": Vector2(0.0, 1.0)})
		one.steers = steers
		one.reader = Reader.new()
		one.pattern = make.call(one.player.ball_position, AHEAD, root, i + 1)
		passes.append(one)


func step(delta: float) -> void:
	clock += delta
	for one in passes:
		one.step(clock, delta)


## speed -> [clean passes of the robot, of how many, straight balls hit, of how many, things passed closely by the robot]
func table() -> Dictionary:
	var out := {}
	for one in passes:
		var row: Array = out.get_or_add(one.speed, [0, 0, 0, 0, 0])
		if one.steers:
			row[0] += int(one.hits == 0)
			row[1] += 1
			row[4] += one.near
		else:
			row[2] += int(one.hits > 0)
			row[3] += 1
	return out


## The share of moments, in seconds from a beat, that lie within `window` seconds of one.
static func on_beat(moments: Array[float], beat_s: float, window: float) -> float:
	var on := 0
	for moment in moments:
		on += int(absf(wrapf(moment, -beat_s * 0.5, beat_s * 0.5)) <= window)
	return float(on) / maxf(1.0, moments.size())
