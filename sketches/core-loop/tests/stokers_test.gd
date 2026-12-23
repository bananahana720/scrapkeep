extends SceneTree

# PLANT --plant-hard-cart -> [no push takes speed from the ball, 60 Hz]
# PLANT --plant-late-pots -> [no pot comes down beside or behind a ball that rolls past, 25 m/s]

const T := preload("res://tests/support/t.gd")
const HeatWorks := preload("res://src/world/heat_works.gd")
const Stokers := preload("res://src/world/stokers.gd")
const CrewDefs := preload("res://src/world/crew_defs.gd")

# The cart crew (world/stokers.gd) and a ball that is really moved: in front of a ball they hide behind the cart and it tips
# into a hearth that makes the ball glow, a pot comes down ahead of the ball, and no push ever slows it.

const RATES := [60, 90, 120]
# The slope the crew's yard has.
const SLOPE := 0.14


# Throws at where a ball will be a second later, near or far, like they did at first.
class Late:
	extends Stokers

	func aim(here: Vector3, velocity: Vector3, from: Vector3) -> Vector3:
		return from + (here + velocity * 1.7 - from).limit_length(row.pots.reach_m)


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
	_check_past()
	_check_standing()
	for rate: int in RATES:
		_check_runaway(rate)
	_check_place()
	quit(_t.verdict())


func _crew(ball: Ball, seed_value: int, from := Vector3(0, 0, -30), to := Vector3(0, 0, 30), falls := 0.0) -> Stokers:
	var works := HeatWorks.new()
	root.add_child(works)
	works.setup(ball, [])
	works.set_physics_process(false)
	var crew: Stokers = Late.new() if T.plant_active("--plant-late-pots") else Stokers.new()
	root.add_child(crew)
	crew.setup(ball, works, CrewDefs.STOKERS, func(_x, z): return -falls * z, from, to, seed_value)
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


# Past them on both sides and at every speed: what they throw lies ahead of the ball, on its way, or they throw nothing.
func _check_past() -> void:
	for speed: float in [8.0, 15.0, 25.0, 40.0]:
		var thrown := 0
		var least := INF
		var widest := 0.0
		for seed_value in 6:
			var ball := Ball.new()
			var crew := _crew(ball, seed_value + 1)
			var beside := 9.0 if seed_value % 2 == 0 else -14.0
			ball.at = Vector3(beside, 1.0, crew.cart_at.z + 95.0)
			ball.state.velocity = Vector3(0, 0, -speed)
			var ahead := []
			var wide := []
			crew.landed.connect(func(to):
				ahead.append(ball.at.z - to.z)
				wide.append(absf(to.x - ball.at.x)))
			for i in int(150.0 / speed * 90):
				crew.step(1.0 / 90)
				ball.at += ball.state.velocity / 90.0
			thrown += ahead.size()
			for i in ahead.size():
				least = minf(least, ahead[i])
				widest = maxf(widest, wide[i])
			crew.works.free()
			crew.free()
		_t.check("they throw at a ball that rolls past, %d m/s" % speed, thrown > 0, "%d pots in 6 passes" % thrown)
		_t.check("no pot comes down beside or behind a ball that rolls past, %d m/s" % speed, least > CrewDefs.STOKERS.pots.ahead_least_m - 0.8 and widest < 0.5, "%.1f m ahead at least, %.1f m beside" % [least, widest])


# A ball that stands 20 m from them: pots in front of it, and never on it.
func _check_standing() -> void:
	var ball := Ball.new()
	var crew := _crew(ball, 3)
	var at := []
	crew.landed.connect(func(to): at.append(to))
	ball.at = Vector3(20, 1, 0)
	var nearest := INF
	for i in 15 * 90:
		crew.step(1.0 / 90)
	var in_front := 0
	for to: Vector3 in at:
		nearest = minf(nearest, Vector2(to.x - 20.0, to.z).length())
		in_front += int(to.x < 20.0)
	_t.check("a ball that stands 20 m away gets pots in front of it", at.size() >= 2 and in_front == at.size(), "%d of %d" % [in_front, at.size()])
	_t.check("and never on it", nearest > CrewDefs.STOKERS.fire.across * 0.5 + 1.0, "%.1f m" % nearest)
	crew.works.free()
	crew.free()


# Down a slope the cart pushes a slow ball aside and is gone: they run after it, and it tips by itself and burns there.
func _check_runaway(rate: int) -> void:
	var ball := Ball.new()
	var crew := _crew(ball, 4, Vector3(0, 0, -30), Vector3(0, 0, 30), SLOPE)
	# On their way down.
	while crew.cart_way.z < 0.0:
		crew.reset()
	crew.cart_at = Vector3.ZERO
	ball.at = Vector3(0.4, 1.0 - SLOPE * 14.0, 14.0)
	var told := {"ran": 0.0, "from": 0.0, "tipped": 0.0, "to": 0.0, "burns": 0, "behind": 0, "righted": false}
	crew.ran_away.connect(func():
		told.ran = crew.clock
		told.from = crew.cart_at.z)
	crew.tipped.connect(func(at, _way, _closing):
		told.tipped = crew.clock
		told.to = at.z
		told.burns = crew.fires.size()
		told.behind = crew.folk.filter(func(one): return one.at.z < at.z and at.z - one.at.z < 25.0).size())
	crew.righted.connect(func(): told.righted = true)
	for i in 14 * rate:
		ball.pull = Vector3.ZERO
		crew.step(1.0 / rate)
		ball.state.velocity += Vector3(ball.pull.x, 0, ball.pull.z) / rate
		ball.at += ball.state.velocity / rate
	_t.check("on a slope the cart pushes a slow ball aside and gets away, %d Hz" % rate, told.ran > 0.0)
	_t.check("it tips by itself further down and burns there, %d Hz" % rate, told.tipped > told.ran and told.to - told.from > 20.0 and told.burns >= CrewDefs.STOKERS.hearth.pieces, "%.0f m in %.1f s" % [told.to - told.from, told.tipped - told.ran])
	_t.check("all four are after it, and then they set it up again, %d Hz" % rate, told.behind == 4 and told.righted, "%d behind it" % told.behind)
	crew.works.free()
	crew.free()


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


# Every place, with a ball that comes at the cart again and again from every side for two minutes: however often it is drawn
# away, the cart keeps to its line and out of every spot where no crew goes, and nothing burns there.
func _check_place() -> void:
	for id: String in CrewDefs.PLACES:
		var yard: Dictionary = CrewDefs.PLACES[id]
		var carts := PackedVector2Array()
		var burns := PackedVector2Array()
		var strayed := 0.0
		for seed_value in 3:
			strayed = maxf(strayed, _tease(yard, seed_value, carts, burns))
		_t.check("%s: the cart keeps to its line" % id, strayed < CrewDefs.STOKERS.cart.strays + 0.2, "%.1f m" % strayed)
		var out := 0.0
		for at in carts:
			out = maxf(out, at.distance_to(yard.level.at))
		_t.check("%s: the cart stays on the level" % id, out < yard.level.radius_m - 2.0, "%.1f m from its middle" % out)
		for spot: Dictionary in CrewDefs.KEEP_OUT[yard.map]:
			var things := carts + (PackedVector2Array() if spot.get("fires", false) else burns)
			var nearest := INF
			for at in things:
				nearest = minf(nearest, at.distance_to(spot.at) - spot.radius_m)
			_t.check("%s: they stay out of the %s" % [id, spot.id], nearest > 1.8, "%.1f m" % nearest)
		for door: Dictionary in CrewDefs.DOORS[yard.map]:
			_t.check("%s: no line ends in front of the door at %s" % [id, door.at], minf(CrewDefs.off_the_door(door, yard.from), CrewDefs.off_the_door(door, yard.to)) > 0.0)
	var top: Dictionary = CrewDefs.PLACES.top_yard
	var burnt := PackedVector2Array()
	_tease(top, 0, PackedVector2Array(), burnt)
	var gifts := Array(burnt).filter(func(at): return at.x > top.hearth.x and at.x < 0.0 and at.y > 440.0 and at.y < 500.0).size()
	_t.check("some of it burns between the hearth and the middle of the top yard", gifts > 0, str(gifts))
	# Eleven metres out a door's strip begins, 36 m out it ends.
	var south := {"at": Vector2.ZERO, "yaw_deg": 180.0, "house_m": 22.0, "free_m": 25.0}
	_t.check("a door's free strip lies in front of it", CrewDefs.off_the_door(south, Vector2(0, -20)) == 0.0 and CrewDefs.off_the_door(south, Vector2(0, 20)) > 0.0
		and is_equal_approx(CrewDefs.off_the_door(south, Vector2(0, -40)), 4.0))


# How far the cart strays from its line. Where it goes and what burns is added to `carts` and `burns`.
func _tease(yard: Dictionary, seed_value: int, carts: PackedVector2Array, burns: PackedVector2Array) -> float:
	var from := Vector3(yard.from.x, 0, yard.from.y)
	var to := Vector3(yard.to.x, 0, yard.to.y)
	var ball := Ball.new()
	var crew := _crew(ball, seed_value + 1, from, to)
	var strayed := 0.0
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
		carts.append(Vector2(crew.cart_at.x, crew.cart_at.z))
		for fire in crew.fires:
			var at := Vector2(fire.at.x, fire.at.z)
			if not burns.has(at):
				burns.append(at)
	crew.works.free()
	crew.free()
	return strayed
