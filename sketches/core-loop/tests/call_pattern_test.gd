extends SceneTree
# smoke: fixed-fps=60
# guards: src/combat/patterns/call/phrase.gd rows
# guards: src/combat/patterns/call/rows.gd touches
# Trial 1 of travelling danger, on the shared bench: the robot must get through its rows at every speed, and a ball that
# only rolls straight on must be hit. What is told to the robot is also what hurts.
# PLANT --plant-straight -> [row hit a ball that rolls straight on at 30 m/s]

const Bench := preload("res://tests/support/pattern_bench.gd")
const PatternSystem := preload("res://src/combat/patterns/pattern_system.gd")
const Phrase := preload("res://src/combat/patterns/call/phrase.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const System := preload("res://src/combat/patterns/call/system.gd")
const T := preload("res://tests/support/t.gd")

const SPEEDS := [16.0, 30.0, 45.0]
const FIGURES := ["row", "gate", "ring"]
const RUN_S := 8.0


# The planted fault: every gap lies on the ball's own line, so nobody has to steer.
class Straight:
	extends System

	func _bars(figure: String, at: Vector2, way: Vector2, speed: float, beat_s: float) -> Array[Phrase.Bar]:
		var out: Array[Phrase.Bar] = []
		for bar in super(figure, at, way, speed, beat_s):
			out.append(Phrase.row(bar.at, way, 0.0, bar.raise_s, bar.meet_s, {}))
		return out


var t: T
var _benches := {}
var _systems := {}
var _clock := 0.0
var _figures: Array = FIGURES


func _initialize() -> void:
	t = T.new("call_pattern_test")
	if t.refused:
		return
	_send.call_deferred()


func _send() -> void:
	# --figure=ring plays only that one.
	for raw in OS.get_cmdline_user_args():
		if raw.begins_with("--figure="):
			_figures = [raw.trim_prefix("--figure=")]
	for figure: String in _figures:
		var bench := Bench.new(root)
		_benches[figure] = bench
		for speed: float in SPEEDS:
			for steers: bool in [true, false]:
				bench.send(_make(figure, speed), speed, steers, 20 if steers else 10)


func _make(figure: String, speed: float) -> Callable:
	return func(ball_at: Callable, _ahead: Vector3, _root: Node, seed_value: int) -> PatternSystem:
		var made: System = Straight.new() if T.plant_active("--plant-straight") else System.new()
		made.figures = [figure]
		made.ball = ball_at
		made.velocity = (ball_at.get_object() as PlayerBall).planar_velocity
		made.ground = func(_x: float, _z: float) -> float: return 0.0
		made.count = seed_value
		made.dice.seed = seed_value
		var made_before: Array = _systems.get_or_add(figure + str(speed), [])
		made_before.append(made)
		return made


func _physics_process(delta: float) -> bool:
	_clock += delta
	for bench: Bench in _benches.values():
		bench.step(delta)
	if _clock < RUN_S:
		return false
	for figure: String in _figures:
		var bench: Bench = _benches[figure]
		var table := bench.table()
		for speed: float in SPEEDS:
			var row: Array = table[speed]
			var calls := 0
			var felt := 0
			for made: System in _systems[figure + str(speed)]:
				calls += made.tally.calls
				felt += made.tally.hits
			print("%s at %.0f m/s: robot clean %d of %d, straight ball hit %d of %d, close passes %d, calls %d, hits by the trial's own count %d" % ([figure, speed] + row + [calls, felt]))
			var _clean := t.check("the robot passes %s at %.0f m/s" % [figure, speed], row[0] >= 18, "%d of %d" % [row[0], row[1]])
			var _hurts := t.check("%s hit a ball that rolls straight on at %.0f m/s" % [figure, speed], row[2] * 2 >= row[3], "%d of %d" % [row[2], row[3]])
	quit(t.verdict())
	return true
