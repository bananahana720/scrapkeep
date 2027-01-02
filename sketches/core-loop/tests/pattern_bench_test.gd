extends SceneTree
# smoke: fixed-fps=60
# guards: src/combat/patterns/danger.gd room
# guards: src/combat/patterns/pattern_field.gd wanted
# guards: tests/support/pattern_reader.gd steer
# The ruler for bullet patterns, held against patterns whose answer is known: grey rows with one gap. A fair set must let
# the robot through and hit a ball that rolls straight on; a wall without a gap must hit everybody. It also prints how far
# the real ball gets aside, which is what every pattern has to fit.
# PLANT --plant-no-gap -> [the robot passes fair rows at 30 m/s]

const Bench := preload("res://tests/support/pattern_bench.gd")
const Danger := preload("res://src/combat/patterns/danger.gd")
const PatternField := preload("res://src/combat/patterns/pattern_field.gd")
const PatternSystem := preload("res://src/combat/patterns/pattern_system.gd")
const Reader := preload("res://tests/support/pattern_reader.gd")
const T := preload("res://tests/support/t.gd")

const SPEEDS := [16.0, 30.0, 45.0]
const ASIDE_AT := [0.5, 1.0, 1.5, 2.0]
const RUN_S := 10.5


class Rows:
	extends PatternSystem

	const WIDE := 32.0
	const TOWARDS := 8.0
	var gap := 8.0
	# Seconds between two rows as the ball meets them, and the most a gap moves to the side.
	var every := 1.4
	var shift := 6.0
	var lead := 2.6
	var count := 6
	var rows: Array[Dictionary] = []
	var ball: Callable
	var clock := 0.0

	func lay(ball_at: Callable, speed: float, seed_value: int) -> Rows:
		ball = ball_at
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var at: Vector3 = ball.call()
		var middle := at.x + rng.randf_range(-shift, shift)
		for i in count:
			var meets := lead + every * i
			rows.append({"z": at.z - (speed + TOWARDS) * meets, "gap": middle})
			middle = clampf(middle + rng.randf_range(-shift, shift), at.x - 10.0, at.x + 10.0)
		return self

	func step(delta: float) -> void:
		clock += delta

	func dangers(within_s: float) -> Array[Danger]:
		var out: Array[Danger] = []
		var at: Vector3 = ball.call()
		for i in rows.size():
			var z: float = rows[i].z + TOWARDS * clock
			if z > at.z + 4.0 or at.z - z > 60.0 * within_s + 4.0:
				continue
			var left: float = rows[i].gap - gap * 0.5
			var right: float = rows[i].gap + gap * 0.5
			out.append(Danger.make(i * 2, Vector3(left - WIDE, 0, z), Vector3(left - 0.3, 0, z), 0.3, Vector3(0, 0, TOWARDS)))
			out.append(Danger.make(i * 2 + 1, Vector3(right + 0.3, 0, z), Vector3(right + WIDE, 0, z), 0.3, Vector3(0, 0, TOWARDS)))
		return out


var t: T
var _bench: Bench
var _aside: Array[Bench.Pass] = []
var _sets := {}
var _clock := 0.0
var _ready_to_roll := false


func _initialize() -> void:
	t = T.new("pattern_bench_test")
	if t.refused:
		return
	var _quiet := t.check("no trial plays unless the dial asks", PatternField.wanted() == "", "'%s'" % PatternField.wanted())
	ChallengeDials.set_overrides({PatternField.DIAL: 2.0})
	var _asked := t.check("the dial names the trial", PatternField.wanted() == "wheels", "'%s'" % PatternField.wanted())
	ChallengeDials.reset()
	_bench = Bench.new(root)
	for speed: float in SPEEDS:
		_aside.append(_bench.ball(121 + _aside.size(), speed, {"move": Vector2(1.0, 1.0)}))


func _rows(speed: float, gap: float, every: float, shift: float) -> Callable:
	return func(ball_at: Callable, _ahead: Vector3, _root: Node, seed_value: int) -> PatternSystem:
		var rows := Rows.new()
		rows.gap = gap
		rows.every = every
		rows.shift = shift
		return rows.lay(ball_at, speed, seed_value)


func _physics_process(delta: float) -> bool:
	_clock += delta
	if not _ready_to_roll:
		_note_aside(delta)
		if _clock > ASIDE_AT[-1] + 0.1:
			_send()
		return false
	for bench: Bench in _sets.values():
		bench.step(delta)
	if _clock < RUN_S:
		return false
	_judge()
	quit(t.verdict())
	return true


func _note_aside(delta: float) -> void:
	for i in _aside.size():
		for when: float in ASIDE_AT:
			if _clock >= when and _clock - delta < when:
				var gone := _aside[i].player.ball_position() - _aside[i].from
				print("aside: at %.0f m/s, %.1f s after the key: %.1f m to the side, now %.0f m/s" % [SPEEDS[i], when, gone.x,
					_aside[i].player.planar_velocity().length()])
				if when == 1.0:
					var push := 2.0 * gone.x
					var _as_told := t.check("the robot knows how the ball steers at %.0f m/s" % SPEEDS[i],
						absf(push - Reader.push_at(SPEEDS[i])) < 1.0, "%.1f m/s each second" % push)


func _send() -> void:
	_ready_to_roll = true
	_clock = 0.0
	var fair_gap := 0.0 if T.plant_active("--plant-no-gap") else 8.0
	for speed: float in SPEEDS:
		_bench.send(_rows(speed, fair_gap, 1.4, 6.0), speed, true, 20)
		_bench.send(_rows(speed, fair_gap, 1.4, 6.0), speed, false, 20)
	_sets["fair"] = _bench


func _judge() -> void:
	var fair := _bench.table()
	for speed: float in SPEEDS:
		var row: Array = fair[speed]
		print("fair rows at %.0f m/s: robot clean %d of %d, straight ball hit %d of %d, close passes %d" % ([speed] + row))
		var _clean := t.check("the robot passes fair rows at %.0f m/s" % speed, row[0] >= 18, "%d of %d" % [row[0], row[1]])
		var _hurts := t.check("fair rows hit a ball that rolls straight on at %.0f m/s" % speed, row[2] >= 10, "%d of %d" % [row[2], row[3]])
