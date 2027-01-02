extends SceneTree
# smoke: fixed-fps=60
# slow: eighty real balls, half of them steered by a robot that weighs up every blade ten times a second
# guards: src/combat/patterns/march/march_crowd.gd dangers
# guards: src/combat/patterns/march/march_crowd.gd _waits
# guards: src/combat/patterns/march/figures.gd post
# The marching crowd, held against the ruler every trial shares (support/pattern_bench.gd): balls of the real game roll at
# each figure. A robot that reads the blades must come through, and a ball that rolls straight on must be cut.
# By itself it plays ten balls of each sort at one speed. The whole table: -- --figure=1 --speeds=16,30,45 --times=20
# PLANT --plant-no-blades -> [the files at 30 m/s cut a ball that rolls straight on]

const Bench := preload("res://tests/support/pattern_bench.gd")
const Danger := preload("res://src/combat/patterns/danger.gd")
const Figures := preload("res://src/combat/patterns/march/figures.gd")
const MarchCrowd := preload("res://src/combat/patterns/march/march_crowd.gd")
const PatternSystem := preload("res://src/combat/patterns/pattern_system.gd")
const T := preload("res://tests/support/t.gd")
# As far off as the game calls a figure.
const AHEAD_S := 3.6
const NEAREST_M := 52.0


class Alone:
	extends PatternSystem

	var crowd := MarchCrowd.new()
	var ball: Callable
	var was := Vector3.INF
	var speed := Vector3.ZERO

	func stand(figure: int, ball_at: Callable, ahead: Vector3, root: Node, pace: float, seed_value: int) -> Alone:
		ball = ball_at
		speed = ahead * pace
		root.add_child(crowd)
		crowd.setup(_flat, null, 1.0, seed_value)
		# Each ball comes at another side of the figure and on another part of the beat.
		var aside := (fposmod(seed_value * 0.618034, 1.0) - 0.5) * 30.0
		crowd.clock.left *= fposmod(seed_value * 0.371, 1.0) + 0.05
		var at: Vector3 = ball.call() + ahead * maxf(NEAREST_M, pace * AHEAD_S) + ahead.cross(Vector3.UP) * aside
		crowd.muster(figure, Vector3(at.x, 0.0, at.z), ahead)
		return self

	func step(delta: float) -> void:
		var at: Vector3 = ball.call()
		if was != Vector3.INF:
			speed = (at - was) / delta
		was = at
		crowd.step(delta, at, speed)
		if T.plant_active("--plant-no-blades"):
			crowd.falter()

	func dangers(within_s: float) -> Array[Danger]:
		return crowd.dangers(within_s, ball.call(), speed)

	static func _flat(points: PackedVector2Array) -> PackedFloat64Array:
		var out := PackedFloat64Array()
		var _sized := out.resize(points.size())
		return out


var t: T
var _speeds: Array[float] = [30.0]
var _benches: Dictionary[int, Bench] = {}
var _clock := 0.0
var _times := 10
var _figures: Array[int] = []


func _initialize() -> void:
	t = T.new("march_pattern_test")
	if t.refused:
		return
	var figures: Array[int] = [0, 1, 2, 3]
	for said in OS.get_cmdline_user_args():
		if said.begins_with("--figure="):
			figures.assign([int(said.get_slice("=", 1))])
		elif said.begins_with("--times="):
			_times = int(said.get_slice("=", 1))
		elif said.begins_with("--speeds="):
			_speeds.assign(Array(said.get_slice("=", 1).split_floats(",")))
	_figures = figures


func _send() -> void:
	for figure in _figures:
		var bench := Bench.new(root)
		_benches[figure] = bench
		for speed in _speeds:
			bench.send(_stand(figure, speed), speed, true, _times)
			bench.send(_stand(figure, speed), speed, false, _times)


func _stand(figure: int, speed: float) -> Callable:
	return func(ball_at: Callable, ahead: Vector3, at: Node, seed_value: int) -> PatternSystem:
		return Alone.new().stand(figure, ball_at, ahead, at, speed, seed_value)


func _physics_process(delta: float) -> bool:
	if _benches.is_empty():
		_send()
		return false
	_clock += delta
	for bench: Bench in _benches.values():
		bench.step(delta)
	if _clock < AHEAD_S + 50.0 / float(_speeds.min()) + 0.4:
		return false
	for figure in _benches:
		_judge(figure)
	quit(t.verdict())
	return true


func _judge(figure: int) -> void:
	var table := _benches[figure].table()
	for speed in _speeds:
		var row: Array = table[speed]
		var what := "%s at %.0f m/s" % [Figures.NAMES[figure], speed]
		var cuts := 0
		var fell := 0
		var uncut := 0
		for one: Bench.Pass in _benches[figure].passes:
			if one.speed == speed and not one.steers:
				cuts += int((one.pattern as Alone).crowd.cuts > 0)
			if one.speed == speed and one.steers:
				fell += (one.pattern as Alone).crowd.fallen
				uncut += int((one.pattern as Alone).crowd.cuts == 0)
		print("%s: robot clean %d of %d, uncut %d, and mows %.1f, straight ball hit %d of %d, cut %d" % [what, row[0], row[1], uncut,
			float(fell) / _times, row[2], row[3], cuts])
		var _clean := t.check("a reader comes through the %s" % what, uncut * 10 >= _times * 9, "%d of %d" % [uncut, row[1]])
		var _hurts := t.check("the %s cut a ball that rolls straight on" % what, cuts * 2 >= _times, "%d of %d" % [cuts, row[3]])
