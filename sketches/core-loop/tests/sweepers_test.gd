extends SceneTree

# PLANT --plant-head-wind -> [no push takes speed from the ball, 60 Hz]
# PLANT --plant-swing-on -> [the brush is under the ball when it comes down, swinging, 60 Hz]

const T := preload("res://tests/support/t.gd")
const GreatPath := preload("res://src/world/great_path.gd")
const Sweepers := preload("res://src/world/sweepers.gd")
const GreatBall := preload("res://src/world/great_ball.gd")
const CrewDefs := preload("res://src/world/crew_defs.gd")

# The brush crew (world/sweepers.gd) against a ball that is really moved, on flat ground: from the front it goes off
# sideways and past the brush, from behind over the heads and onto it. There it
# stays while nobody drives it, and goes along to the rim. Whichever way they work, they get the brush under it in time. A
# hard one breaks somebody, and no push ever slows the ball.

const ROUND := [[0, 0, 0, 40], [0, 0, 600, 40], [300, 0, 600, 40], [0, 0, 0, 40]]
const GRAVITY := 26.0
# So early that the great ball reaches the crew about four seconds into the run.
const STONE_COMES_S := 2.2
# The great ball has passed the crew by then and is far off for the whole run.
const STONE_GONE_S := 8.0
# Where a crew is met, in metres of the lap, so that a swing is caught on every side of the groove.
const MET_AT := [200.0, 212.0, 229.0]
# Down on the brush so near its middle, and so long on it.
const NEAR_M := 1.2
const RIDES_S := 2.0
# Long enough to catch them up, fly and ride.
const CATCH_S := 9.0
# The round falls no steeper than this anywhere on their stretch.
const STEEPEST := 0.12


# Goes on working in its own way while the ball is in the air.
class Stubborn:
	extends Sweepers

	func _catch(_here: Vector3, _velocity: Vector3) -> void:
		pass


class Rows:
	func f(_key: String) -> float:
		return GRAVITY


class Ball:
	var at := Vector3.ZERO
	var state := {"velocity": Vector3.ZERO}
	var kit: Variant = null
	var tuning := Rows.new()
	var pull := Vector3.ZERO

	# Which way it is driven.
	var drive := Vector3.ZERO

	func drive_heading() -> Vector3:
		return drive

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
			var _r1 := _t.check("from the front it goes off to its side, %d m/s, %d Hz" % [speed, rate], _heard.has("swept") and not _heard.has("bounced") and not _heard.has("broke") and told.beside > 5.0, "%.1f m" % told.beside)
		for speed: float in [15.0, 25.0]:
			for beside: float in [-1.5, 0.0, 2.0]:
				var told := _run(rate, -20.0, speed, beside)
				lost = minf(lost, told.lost)
				var _r2 := _t.check("from behind, not driven, it stays on the brush, %d m/s, %.1f m beside, %d Hz" % [speed, beside, rate], _heard.has("bounced") and told.ridden > 1.5 and not _heard.has("swept"), "%.2f s on it" % told.ridden)
		var driven := _run(rate, -20.0, 15.0, 0.0, Vector3.BACK)
		var _r3 := _t.check("driven on it leaves at the front, %d Hz" % rate, driven.ridden > 0.1 and driven.ridden < 1.5 and driven.ahead > CrewDefs.SWEEPERS.brush.ahead, "%.2f s on it, %.1f m ahead" % [driven.ridden, driven.ahead])
		var lifted := _run(rate, -8.0, 15.0, 0.0, Vector3.ZERO, STONE_COMES_S)
		lost = minf(lost, lifted.lost)
		var _r4 := _t.check("on the brush at the step it is on the rim when the great ball passes, %d Hz" % rate, _heard.has("tossed") and lifted.rim > GreatBall.RADIUS + 2.0 and lifted.rim < 16.0, "%.1f m off the groove, %s" % [lifted.rim, _heard])
		var hard := _run(rate, -40.0, 45.0, 0.0)
		lost = minf(lost, hard.lost)
		var _r5 := _t.check("a hard one breaks and the ball rolls on, %d Hz" % rate, _heard.has("broke") and hard.speed >= 45.0 - 0.01, str(_heard))
		var _r6 := _t.check("no push takes speed from the ball, %d Hz" % rate, lost > -0.001, str(lost))
		_check_catch(rate)
	for speed: int in [15, 25, 40]:
		var a: float = ends["%d at 60" % speed]
		var b: float = ends["%d at 120" % speed]
		var _r7 := _t.check("the shove is the same at 60 and 120 Hz, %d m/s" % speed, absf(a - b) < 1.2, "%.2f and %.2f m" % [a, b])
	quit(_t.verdict())


# Hands off, from behind, at the speeds of the yard's lanes, on the flat and down a slope: the four ways of working, each
# met at three places.
func _check_catch(rate: int) -> void:
	for way: Dictionary in CrewDefs.SWEEPERS.manners:
		var off := 0.0
		var least := INF
		for met: float in MET_AT:
			for from: Array in [[-13.0, 16.0, 0.0], [-20.0, 15.0, 0.0], [-20.0, 25.0, 0.0], [-13.0, 16.0, STEEPEST]]:
				var told := _run(rate, from[0], from[1], 0.0, Vector3.ZERO, STONE_GONE_S, way, met, from[2], CATCH_S)
				off = maxf(off, told.off)
				least = minf(least, told.ridden)
		var _r8 := _t.check("the brush is under the ball when it comes down, %s, %d Hz" % [way.manner, rate], off < NEAR_M, "%.2f m off its middle at worst" % off)
		var _r9 := _t.check("and carries it for %.0f s, %s, %d Hz" % [RIDES_S, way.manner, rate], least >= RIDES_S, "%.2f s at least" % least)


# The ball starts so many metres ahead of the crew, `beside` its middle, and rolls along +z.
func _run(rate: int, ahead: float, speed: float, beside: float, drive := Vector3.ZERO, clock := STONE_GONE_S, way := {}, met := 200.0, falls := 0.0, watched_s := 6.0) -> Dictionary:
	_heard = {}
	var path := GreatPath.new()
	path.setup(ROUND)
	var ball := Ball.new()
	var crew: Sweepers = Stubborn.new() if T.plant_active("--plant-swing-on") else Sweepers.new()
	var ground := func(_x: float, z: float) -> float: return -falls * z
	root.add_child(crew)
	crew.setup(ball, path, CrewDefs.SWEEPERS, ground, 100.0, 500.0, 3)
	crew.walk.setup(path, CrewDefs.SWEEPERS.walk.merged(way), 100.0, 500.0, met, 1, 1)
	for heard: String in ["swept", "bounced", "broke"]:
		var _r10 := crew.connect(heard, func(_a: Variant, _b: Variant) -> void: _heard[heard] = true)
	ball.at = Vector3(beside, 1.0 - falls * (met + ahead), met + ahead)
	ball.state.velocity = Vector3(0, -falls * speed, speed)
	ball.drive = drive
	var _r11 := crew.tossed.connect(func() -> void: _heard["tossed"] = true)
	var told := {"lost": 0.0, "beside": 0.0, "ridden": 0.0, "speed": 0.0, "ahead": 0.0, "rim": 0.0, "off": INF}
	var _r12 := crew.landed.connect(func(off: float) -> void: told.off = off if told.off == INF else maxf(told.off, off))
	var dt := 1.0 / rate
	for i in int(watched_s * rate):
		ball.pull = Vector3.ZERO
		crew.step(dt, clock + i * dt)
		if T.plant_active("--plant-head-wind") and ball.pull != Vector3.ZERO:
			ball.pull -= ball.state.velocity
		var v: Vector3 = ball.state.velocity
		var flat := Vector3(v.x, 0, v.z)
		told.lost = minf(told.lost, Vector3(ball.pull.x, 0, ball.pull.z).dot(flat.normalized()))
		v += (ball.pull + Vector3.DOWN * GRAVITY) * dt
		ball.at += v * dt
		var foot: float = 1.0 + ground.call(0.0, ball.at.z)
		if ball.at.y < foot:
			ball.at.y = foot
			v.y = maxf(-falls * v.z, v.y)
		ball.state.velocity = v
		told.ridden += dt if crew.riding and crew.on_brush(ball.at) else 0.0
		told.ahead = maxf(told.ahead, ball.at.z - crew.body_at(1).z)
		var stone: Vector3 = path.where(clock + i * dt).at
		if told.rim == 0.0 and stone.x == 0.0 and stone.z > ball.at.z:
			told.rim = absf(ball.at.x)
		told.beside = maxf(told.beside, absf(ball.at.x))
	told.speed = Vector2(ball.state.velocity.x, ball.state.velocity.z).length()
	crew.free()
	return told
