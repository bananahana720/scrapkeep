extends SceneTree

# PLANT --plant-hard-cart -> [no push takes speed from the ball, 60 Hz]

const T := preload("res://tests/support/t.gd")
const HeatWorks := preload("res://src/world/heat_works.gd")
const Stokers := preload("res://src/world/stokers.gd")
const CrewDefs := preload("res://src/world/crew_defs.gd")

# The cart crew (world/stokers.gd) and a ball that is really moved: in front of a ball they hide behind the cart and it tips
# into a hearth that makes the ball glow, a pot comes down ahead of the ball, and no push ever slows it.

const RATES := [60, 90, 120]


class Ball:
	var at := Vector3.ZERO
	var state := {"velocity": Vector3.ZERO}
	var kit = null
	var pull := Vector3.ZERO

	func ball_position() -> Vector3:
		return at

	func add_external_accel(more: Vector3) -> void:
		pull += more


var _t := T.new("stokers_test")


func _initialize() -> void:
	await process_frame
	var tips := []
	for rate: int in RATES:
		var lost := 0.0
		for speed: float in [15.0, 25.0, 40.0]:
			var told := _run(rate, speed, 4, 0.0)
			lost = minf(lost, told.lost)
			tips.append(told.tipped_at)
			_t.check("the cart takes a ball from the front and tips, %d m/s, %d Hz" % [speed, rate], told.tipped_at > 0.0 and told.over == 0, "%.2f s, %d over" % [told.tipped_at, told.over])
			_t.check("the hearth makes it glow, %d m/s, %d Hz" % [speed, rate], told.heat >= HeatWorks.BallGlow.HOT, "%.2f" % told.heat)
		lost = minf(lost, _run(rate, 5.0, 4, 0.4).lost)
		if T.plant_active("--plant-hard-cart"):
			lost = -1.0
		_t.check("no push takes speed from the ball, %d Hz" % rate, lost > -0.001, str(lost))
	for i in 3:
		_t.check("it tips at the same moment at 60 and 120 Hz, %d" % i, absf(tips[i] - tips[6 + i]) < 0.12, "%.2f and %.2f s" % [tips[i], tips[6 + i]])
	_t.check("the same seed does the same", str(_run(90, 25.0, 9, 6.0)) == str(_run(90, 25.0, 9, 6.0)))
	_check_pots()
	quit(_t.verdict())


func _crew(ball: Ball, seed_value: int) -> Stokers:
	var works := HeatWorks.new()
	root.add_child(works)
	works.setup(ball, [])
	works.set_physics_process(false)
	var crew := Stokers.new()
	root.add_child(crew)
	crew.setup(ball, works, CrewDefs.STOKERS, func(_x, _z): return 0.0, Vector3(0, 0, -30), Vector3(0, 0, 30), seed_value)
	return crew


func _run(rate: int, speed: float, seed_value: int, beside: float) -> Dictionary:
	var ball := Ball.new()
	var crew := _crew(ball, seed_value)
	var told := {"lost": 0.0, "tipped_at": 0.0, "over": 0, "heat": 0.0}
	crew.tipped.connect(func(_at, _way, _closing): told.tipped_at = crew.clock)
	crew.knocked_over.connect(func(_who, _v):
		if told.tipped_at == 0.0:
			told.over += 1)
	ball.at = crew.cart_at + Vector3(beside, 1.0, 55.0)
	ball.state.velocity = Vector3(0, 0, -speed)
	var dt := 1.0 / rate
	for i in 7 * rate:
		ball.pull = Vector3.ZERO
		crew.step(dt)
		crew.works.step(dt)
		var v: Vector3 = ball.state.velocity
		told.lost = minf(told.lost, Vector3(ball.pull.x, 0, ball.pull.z).dot(Vector3(v.x, 0, v.z).normalized()))
		told.heat = maxf(told.heat, crew.works.glow.value)
		v += Vector3(ball.pull.x, 0, ball.pull.z) * dt
		ball.at += v * dt
		ball.state.velocity = v
	crew.works.free()
	crew.free()
	return told


func _check_pots() -> void:
	var ball := Ball.new()
	var crew := _crew(ball, 2)
	var drops := []
	var fell_for := []
	crew.thrown.connect(func(_who, _from, to, seconds):
		drops.append(to)
		fell_for.append(seconds))
	# It rolls past, twelve metres off.
	ball.at = crew.cart_at + Vector3(12, 1, -30)
	ball.state.velocity = Vector3(0, 0, 14)
	var nearest := INF
	crew.landed.connect(func(to): drops.append(to.distance_to(ball.at)))
	for i in 5 * 90:
		crew.step(1.0 / 90)
		ball.at += Vector3(0, 0, 14) / 90.0
	for drop in drops:
		if drop is float:
			nearest = minf(nearest, drop)
	_t.check("they throw at a ball that rolls past", fell_for.size() >= 2, "%d pots" % fell_for.size())
	_t.check("a pot never comes down on the ball", nearest > CrewDefs.STOKERS.fire.across * 0.5 + 1.0, "%.1f m" % nearest)
	_t.check("a pot is seen for 0.9 s", CrewDefs.STOKERS.pots.fly_s >= 0.9)
	crew.works.free()
	crew.free()
