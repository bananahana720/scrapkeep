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
		for speed: float in [0.0, 5.0]:
			var slow := _run(rate, speed, 4, 0.4, 14.0 if speed > 0.0 else 3.0)
			lost = minf(lost, slow.lost)
			_t.check("the cart pushes a slow ball aside and does not tip, %d m/s, %d Hz" % [speed, rate], slow.shoved > 0 and slow.tipped_at == 0.0, "%d times" % slow.shoved)
		_t.check("no push takes speed from the ball, %d Hz" % rate, lost > -0.001, str(lost))
	for i in 3:
		_t.check("it tips at the same moment at 60 and 120 Hz, %d" % i, absf(tips[i] - tips[6 + i]) < 0.12, "%.2f and %.2f s" % [tips[i], tips[6 + i]])
	_t.check("the same seed does the same", str(_run(90, 25.0, 9, 6.0)) == str(_run(90, 25.0, 9, 6.0)))
	_check_pots()
	_check_place()
	quit(_t.verdict())


func _crew(ball: Ball, seed_value: int, from := Vector3(0, 0, -30), to := Vector3(0, 0, 30)) -> Stokers:
	var works := HeatWorks.new()
	root.add_child(works)
	works.setup(ball, [])
	works.set_physics_process(false)
	var crew := Stokers.new()
	root.add_child(crew)
	crew.setup(ball, works, CrewDefs.STOKERS, func(_x, _z): return 0.0, from, to, seed_value)
	return crew


func _run(rate: int, speed: float, seed_value: int, beside: float, far := 55.0) -> Dictionary:
	var ball := Ball.new()
	var crew := _crew(ball, seed_value)
	var told := {"lost": 0.0, "tipped_at": 0.0, "over": 0, "heat": 0.0, "shoved": 0}
	crew.tipped.connect(func(_at, _way, _closing): told.tipped_at = crew.clock)
	crew.shoved.connect(func(_side): told.shoved += 1)
	crew.knocked_over.connect(func(_who, _v):
		if told.tipped_at == 0.0:
			told.over += 1)
	ball.at = crew.cart_at + Vector3(beside, 1.0, far) if speed > 0.0 else crew.cart_at + crew.cart_way * far + Vector3(beside, 1.0, 0.0)
	ball.state.velocity = Vector3(0, 0, -speed)
	var dt := 1.0 / rate
	for i in 7 * rate:
		ball.pull = Vector3.ZERO
		crew.step(dt)
		if T.plant_active("--plant-hard-cart") and ball.pull != Vector3.ZERO:
			ball.pull -= ball.state.velocity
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
	_t.check("they throw at a ball that rolls past", fell_for.size() >= 1, "%d pots" % fell_for.size())
	_t.check("a pot never comes down on the ball", nearest > CrewDefs.STOKERS.fire.across * 0.5 + 1.0, "%.1f m" % nearest)
	_t.check("a pot is seen for 0.9 s", CrewDefs.STOKERS.pots.fly_s >= 0.9)
	crew.works.free()
	crew.free()
	_check_pace()


# A ball that goes round and round them at 20 m for twelve seconds: one pot after another, never two at once.
func _check_pace() -> void:
	var ball := Ball.new()
	var crew := _crew(ball, 2)
	var at := []
	crew.thrown.connect(func(_who, _from, _to, _seconds): at.append(crew.clock))
	for i in 12 * 90:
		var turn := 14.0 / 20.0 * i / 90.0
		ball.at = crew.cart_at + Vector3(20.0 * cos(turn), 1.0, 20.0 * sin(turn))
		ball.state.velocity = Vector3(-14.0 * sin(turn), 0.0, 14.0 * cos(turn))
		crew.step(1.0 / 90)
	var least := INF
	for i in range(1, at.size()):
		least = minf(least, at[i] - at[i - 1])
	_t.check("one pot every %.1f s while the ball stays near" % CrewDefs.STOKERS.pots.every_s, at.size() >= 4 and least > CrewDefs.STOKERS.pots.every_s - 0.05, str(at))
	crew.works.free()
	crew.free()


# In the top yard, with a ball that comes at the cart again and again from every side for two minutes: the cart keeps to its
# line however often it is drawn away from it and out of the gate's place, and nothing burns near the climb or the road's mouth.
func _check_place() -> void:
	var yard: Dictionary = CrewDefs.PLACES.top_yard
	var from := Vector3(yard.from.x, 0, yard.from.y)
	var to := Vector3(yard.to.x, 0, yard.to.y)
	var strayed := 0.0
	var gate := INF
	var climb := INF
	var mouth := INF
	var gifts := 0
	for seed_value in 3:
		var ball := Ball.new()
		var crew := _crew(ball, seed_value + 1, from, to)
		var burns := []
		var rounds := 0
		for i in 120 * 60:
			if i % 150 == 0:
				# It comes at them for a second and a half and is gone before it is there.
				var side := Vector3.FORWARD.rotated(Vector3.UP, rounds * 0.7 + seed_value)
				ball.at = crew.cart_at + side * 42.0 + Vector3.UP
				ball.state.velocity = -side * 22.0
				rounds += 1
			ball.pull = Vector3.ZERO
			crew.step(1.0 / 60)
			ball.at += ball.state.velocity / 60.0 if i % 150 < 95 else Vector3.ZERO
			strayed = maxf(strayed, crew.cart_at.distance_to(Geometry3D.get_closest_point_to_segment(crew.cart_at, from, to)))
			gate = minf(gate, Vector2(crew.cart_at.x + 20.0, crew.cart_at.z - 507.0).abs().max(Vector2(6, 9)).distance_to(Vector2(6, 9)))
			for fire in crew.fires:
				if not burns.has(fire.at):
					burns.append(fire.at)
		for at in burns:
			climb = minf(climb, Vector2(maxf(0.0, absf(at.x) - 9.0), maxf(0.0, at.z - 400.0)).length())
			mouth = minf(mouth, Vector2(at.x, at.z).distance_to(Vector2(-72, 375)))
			if at.x > yard.hearth.x and at.x < 0.0 and at.z > 440.0 and at.z < 500.0:
				gifts += 1
		crew.works.free()
		crew.free()
	_t.check("the cart keeps to its line", strayed < 12.0, "%.1f m" % strayed)
	_t.check("the cart stays out of the gate's place", gate > 1.8, "%.1f m" % gate)
	_t.check("nothing burns on the climb", climb > 20.0, "%.0f m" % climb)
	_t.check("nothing burns at the road's mouth", mouth > 40.0, "%.0f m" % mouth)
	_t.check("some of it burns between the hearth and the middle", gifts > 0, str(gifts))
