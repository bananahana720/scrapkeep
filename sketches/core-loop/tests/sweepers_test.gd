extends SceneTree

# PLANT --plant-head-wind -> [no push takes speed from the ball, 60 Hz]

const T := preload("res://tests/support/t.gd")
const GreatPath := preload("res://src/world/great_path.gd")
const Sweepers := preload("res://src/world/sweepers.gd")
const CrewDefs := preload("res://src/world/crew_defs.gd")

# The brush crew (world/sweepers.gd) against a ball that is really moved, on flat ground: from the front it goes off
# sideways and past the brush, from behind over the heads and onto it, a slam breaks one, and no push ever slows it.

const ROUND := [[0, 0, 0, 40], [0, 0, 600, 40], [300, 0, 600, 40], [0, 0, 0, 40]]
const GRAVITY := 26.0
# The great ball has passed the crew by then and is far off for the whole run.
const STONE_GONE_S := 8.0


class Rows:
	func f(_key: String) -> float:
		return GRAVITY


class Ball:
	var at := Vector3.ZERO
	var state := {"velocity": Vector3.ZERO}
	var kit = null
	var tuning := Rows.new()
	var pull := Vector3.ZERO

	func ball_position() -> Vector3:
		return at

	func add_external_accel(more: Vector3) -> void:
		pull += more


var _t := T.new("sweepers_test")
var _heard := {}


func _initialize() -> void:
	await process_frame
	var ends := {}
	for rate: int in [60, 90, 120]:
		var lost := 0.0
		for speed: float in [6.0, 15.0, 25.0, 40.0]:
			var told := _run(rate, 60.0, -speed, 0.8)
			lost = minf(lost, told.lost)
			ends["%d at %d" % [speed, rate]] = told.beside
			_t.check("from the front it goes off to its side, %d m/s, %d Hz" % [speed, rate], _heard.has("swept") and not _heard.has("bounced") and told.beside > 5.0, "%.1f m" % told.beside)
		for speed: float in [15.0, 25.0]:
			var told := _run(rate, -20.0, speed, 0.0)
			lost = minf(lost, told.lost)
			_t.check("from behind it comes down on the brush, %d m/s, %d Hz" % [speed, rate], _heard.has("bounced") and told.ridden > 0.0 and not _heard.has("swept"), "%.2f s on it" % told.ridden)
		var hard := _run(rate, -40.0, 45.0, 0.0)
		lost = minf(lost, hard.lost)
		_t.check("a hard one breaks and the ball rolls on, %d Hz" % rate, _heard.has("broke") and hard.speed >= 45.0 - 0.01, str(_heard))
		_t.check("no push takes speed from the ball, %d Hz" % rate, lost > -0.001, str(lost))
	for speed in [15, 25, 40]:
		var a: float = ends["%d at 60" % speed]
		var b: float = ends["%d at 120" % speed]
		_t.check("the shove is the same at 60 and 120 Hz, %d m/s" % speed, absf(a - b) < 1.2, "%.2f and %.2f m" % [a, b])
	quit(_t.verdict())


# The ball starts so many metres ahead of the crew, `beside` its middle, and rolls along +z for six seconds.
func _run(rate: int, ahead: float, speed: float, beside: float) -> Dictionary:
	_heard = {}
	var path := GreatPath.new()
	path.setup(ROUND)
	var ball := Ball.new()
	var crew := Sweepers.new()
	root.add_child(crew)
	crew.setup(ball, path, CrewDefs.SWEEPERS, func(_x, _z): return 0.0, 100.0, 500.0, 3)
	crew.walk.setup(path, CrewDefs.SWEEPERS.walk, 100.0, 500.0, 200.0, 1, 1)
	for heard: String in ["swept", "bounced", "broke"]:
		crew.connect(heard, func(_a, _b): _heard[heard] = true)
	ball.at = Vector3(beside, 1.0, 200.0 + ahead)
	ball.state.velocity = Vector3(0, 0, speed)
	var told := {"lost": 0.0, "beside": 0.0, "ridden": 0.0, "speed": 0.0}
	var dt := 1.0 / rate
	for i in 6 * rate:
		ball.pull = Vector3.ZERO
		crew.step(dt, STONE_GONE_S + i * dt)
		if T.plant_active("--plant-head-wind") and ball.pull != Vector3.ZERO:
			ball.pull -= ball.state.velocity
		var v: Vector3 = ball.state.velocity
		var flat := Vector3(v.x, 0, v.z)
		told.lost = minf(told.lost, Vector3(ball.pull.x, 0, ball.pull.z).dot(flat.normalized()))
		v += (ball.pull + Vector3.DOWN * GRAVITY) * dt
		ball.at += v * dt
		if ball.at.y < 1.0:
			ball.at.y = 1.0
			v.y = maxf(0.0, v.y)
		ball.state.velocity = v
		told.ridden += dt if crew.riding and crew.on_brush(ball.at) else 0.0
		told.beside = maxf(told.beside, absf(ball.at.x))
	told.speed = Vector2(ball.state.velocity.x, ball.state.velocity.z).length()
	crew.free()
	return told
