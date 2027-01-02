extends SceneTree

# PLANT --plant-hard-cart -> [no push takes speed from the ball, 60 Hz]
# PLANT --plant-lie-there -> [nothing they knock over is between ball and camera, 26 m/s, 60 Hz]
# PLANT --plant-burns-anywhere -> [a cart that gets away straight at the first bottle tips before it]
# PLANT --plant-rolls-in -> [a cart that gets away straight at the third bottle tips before it]
# PLANT --plant-no-strip -> [below_the_steps: no cart and no coal in front of a bottle's door, 60 Hz]
# PLANT --plant-moved-bottle -> [each bottle stands in its own free place]
# PLANT --plant-works-on -> [machines fight near by: the cart stands and all four are behind it, 60 Hz]
# PLANT --plant-late-pots -> [no pot comes down beside or behind a ball that rolls past, 25 m/s]

const T := preload("res://tests/support/t.gd")
const HeatWorks := preload("res://src/world/heat_works.gd")
const Stokers := preload("res://src/world/stokers.gd")
const CrewDefs := preload("res://src/world/crew_defs.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")

# The cart crew (world/stokers.gd) and a ball that is really moved: in front of a ball they hide behind the cart and it tips
# into a hearth that makes the ball glow, a pot comes down ahead of the ball, and no push ever slows it.

const RATES := [60, 90, 120]
# A park's baked ground: so many heights a side, so many metres apart.
const SIDE := 801
const STEP_M := 2.0
# The slope the crew's yard has.
const SLOPE := 0.14
# One more door for the carts that get away: it looks up at them from right below, whatever the park has there.
const DOOR_BELOW := {"at": Vector2(0.0, -27.0), "yaw_deg": 180.0, "house_m": 22.0, "free_m": 25.0}


# Throws at where a ball will be a second later, near or far, like they did at first.
class Late:
	extends Stokers

	func aim(here: Vector3, velocity: Vector3, from: Vector3) -> Vector3:
		return from + (here + velocity * 1.7 - from).limit_length(row.pots.reach_m)


class Ball:
	var at := Vector3.ZERO
	var state := {"velocity": Vector3.ZERO}
	var kit: Variant = null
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
			var _r1 := _t.check("the cart takes a ball from the front and tips, %d m/s, %d Hz" % [speed, rate], told.tipped_at > 0.0 and told.over == 0, "%.2f s, %d over" % [told.tipped_at, told.over])
			var _r2 := _t.check("the hearth makes it glow, %d m/s, %d Hz" % [speed, rate], told.heat >= HeatWorks.BallGlow.HOT, "%.2f" % told.heat)
		for speed: float in [0.0, 5.0]:
			var slow := _run(rate, speed, 4, 0.4, 14.0 if speed > 0.0 else 3.0)
			lost = minf(lost, slow.lost)
			var _r3 := _t.check("the cart pushes a slow ball aside and does not tip, %d m/s, %d Hz" % [speed, rate], slow.shoved > 0 and slow.tipped_at == 0.0, "%d times" % slow.shoved)
		var _r4 := _t.check("no push takes speed from the ball, %d Hz" % rate, lost > -0.001, str(lost))
	for i in 3:
		var _r5 := _t.check("it tips at the same moment at 60 and 120 Hz, %d" % i, absf(tips[i] - tips[6 + i]) < 0.12, "%.2f and %.2f s" % [tips[i], tips[6 + i]])
	var _r6 := _t.check("the same seed does the same", str(_run(90, 25.0, 9, 6.0)) == str(_run(90, 25.0, 9, 6.0)))
	_check_pots()
	_check_past()
	_check_standing()
	for rate: int in RATES:
		_check_runaway(rate)
		_check_from_above(rate)
		_check_pusher(rate)
		_check_view(rate)
		_check_watch(rate)
	_check_place()
	_check_bottles()
	quit(_t.verdict())


func _crew(ball: Ball, seed_value: int, from := Vector3(0, 0, -30), to := Vector3(0, 0, 30), falls := 0.0, place := "", ground := Callable()) -> Stokers:
	var works := HeatWorks.new()
	root.add_child(works)
	works.setup(ball, [])
	works.set_physics_process(false)
	var crew: Stokers = Late.new() if T.plant_active("--plant-late-pots") else Stokers.new()
	root.add_child(crew)
	var row: Dictionary = CrewDefs.STOKERS.duplicate(true) if place == "" else CrewDefs.crew_at(place)
	if place != "":
		row.doors = CrewDefs.doors(_heat_rows(CrewDefs.PLACES[place].map))
	if T.plant_active("--plant-burns-anywhere") or T.plant_active("--plant-rolls-in"):
		row.cold = []
	if T.plant_active("--plant-no-strip") or T.plant_active("--plant-rolls-in"):
		row.doors = []
	if T.plant_active("--plant-lie-there"):
		row.flung.body_m = 0.0
		row.flung.cart_m = 0.0
	crew.setup(ball, works, row, ground if ground.is_valid() else func(_x: float, z: float) -> float: return -falls * z, from, to, seed_value)
	return crew


func _drop(crew: Stokers) -> void:
	var works: Node = crew.works
	works.free()
	crew.free()


func _run(rate: int, speed: float, seed_value: int, beside: float, far := 55.0) -> Dictionary:
	var ball := Ball.new()
	var crew := _crew(ball, seed_value)
	var told := {"lost": 0.0, "tipped_at": 0.0, "over": 0, "heat": 0.0, "shoved": 0}
	var _r7 := crew.tipped.connect(func(_at: Vector3, _way: Vector3, _closing: float) -> void: told.tipped_at = crew.clock)
	var _r8 := crew.shoved.connect(func(_side: int) -> void: told.shoved += 1)
	var _r9 := crew.knocked_over.connect(func(_who: int, _v: Vector3) -> void:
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
		var works: HeatWorks = crew.works
		works.step(dt)
		var v: Vector3 = ball.state.velocity
		told.lost = minf(told.lost, Vector3(ball.pull.x, 0, ball.pull.z).dot(Vector3(v.x, 0, v.z).normalized()))
		told.heat = maxf(told.heat, works.glow.value)
		v += Vector3(ball.pull.x, 0, ball.pull.z) * dt
		ball.at += v * dt
		ball.state.velocity = v
	_drop(crew)
	return told


func _check_pots() -> void:
	var ball := Ball.new()
	var crew := _crew(ball, 2)
	var drops := []
	var fell_for := []
	var _r10 := crew.thrown.connect(func(_who: int, _from: Vector3, to: Vector3, seconds: float) -> void:
		drops.append(to)
		fell_for.append(seconds))
	# It rolls past, twelve metres off.
	ball.at = crew.cart_at + Vector3(12, 1, -80)
	ball.state.velocity = Vector3(0, 0, 14)
	var nearest := INF
	var _r11 := crew.landed.connect(func(to: Vector3) -> void: drops.append(to.distance_to(ball.at)))
	for i in 9 * 90:
		crew.step(1.0 / 90)
		ball.at += Vector3(0, 0, 14) / 90.0
	for drop: Variant in drops:
		if drop is float:
			nearest = minf(nearest, drop)
	var _r12 := _t.check("they throw at a ball that rolls past", fell_for.size() >= 1, "%d pots" % fell_for.size())
	var _r13 := _t.check("a pot never comes down on the ball", nearest > CrewDefs.STOKERS.fire.across * 0.5 + 1.0, "%.1f m" % nearest)
	var _r14 := _t.check("a pot is seen for 0.9 s", CrewDefs.STOKERS.pots.fly_s >= 0.9)
	_drop(crew)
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
			var _r15 := crew.landed.connect(func(to: Vector3) -> void:
				ahead.append(ball.at.z - to.z)
				wide.append(absf(to.x - ball.at.x)))
			for i in int(150.0 / speed * 90):
				crew.step(1.0 / 90)
				ball.at += ball.state.velocity / 90.0
			thrown += ahead.size()
			for i in ahead.size():
				least = minf(least, ahead[i])
				widest = maxf(widest, wide[i])
			_drop(crew)
		var _r16 := _t.check("they throw at a ball that rolls past, %d m/s" % speed, thrown > 0, "%d pots in 6 passes" % thrown)
		var _r17 := _t.check("no pot comes down beside or behind a ball that rolls past, %d m/s" % speed, least > CrewDefs.STOKERS.pots.ahead_least_m - 0.8 and widest < 0.5, "%.1f m ahead at least, %.1f m beside" % [least, widest])


# A ball that stands 20 m from them: pots in front of it, and never on it.
func _check_standing() -> void:
	var ball := Ball.new()
	var crew := _crew(ball, 3)
	var at := []
	var _r18 := crew.landed.connect(func(to: Vector3) -> void: at.append(to))
	ball.at = Vector3(20, 1, 0)
	var nearest := INF
	for i in 15 * 90:
		crew.step(1.0 / 90)
	var in_front := 0
	for to: Vector3 in at:
		nearest = minf(nearest, Vector2(to.x - 20.0, to.z).length())
		in_front += int(to.x < 20.0)
	var _r19 := _t.check("a ball that stands 20 m away gets pots in front of it", at.size() >= 2 and in_front == at.size(), "%d of %d" % [in_front, at.size()])
	var _r20 := _t.check("and never on it", nearest > CrewDefs.STOKERS.fire.across * 0.5 + 1.0, "%.1f m" % nearest)
	_drop(crew)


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
	# When one of them comes by the ball, and how far beside it.
	var by := {"at": 0.0, "beside": 0.0}
	var _r21 := crew.ran_away.connect(func() -> void:
		told.ran = crew.clock
		told.from = crew.cart_at.z)
	var _r22 := crew.tipped.connect(func(at: Vector3, _way: Vector3, _closing: float) -> void:
		told.tipped = crew.clock
		told.to = at.z
		told.burns = crew.fires.size()
		told.behind = crew.folk.filter(func(one: Dictionary) -> bool: return one.at.z < at.z and at.z - one.at.z < 25.0).size())
	var _r23 := crew.righted.connect(func() -> void: told.righted = true)
	for i in 14 * rate:
		ball.pull = Vector3.ZERO
		crew.step(1.0 / rate)
		ball.state.velocity += Vector3(ball.pull.x, 0, ball.pull.z) / rate
		ball.at += ball.state.velocity / rate
		if told.ran > 0.0 and by.at == 0.0:
			var one: Vector3 = crew.folk[CrewDefs.STOKERS.passer.who].at
			if one.z > ball.at.z:
				by.at = crew.clock - told.ran
				by.beside = absf(one.x - ball.at.x)
	var _r24 := _t.check("one of them comes by close beside the ball, %d Hz" % rate, by.at > 0.0 and by.at < 1.6 and by.beside < 6.0 and by.beside > 2.0, "%.1f m beside after %.2f s" % [by.beside, by.at])
	var _r25 := _t.check("on a slope the cart pushes a slow ball aside and gets away, %d Hz" % rate, told.ran > 0.0)
	var _r26 := _t.check("it tips by itself further down and burns there, %d Hz" % rate, told.tipped > told.ran and told.to - told.from > 20.0 and told.burns >= CrewDefs.STOKERS.hearth.pieces, "%.0f m in %.1f s" % [told.to - told.from, told.tipped - told.ran])
	var _r27 := _t.check("all four are after it, and then they set it up again, %d Hz" % rate, told.behind == 4 and told.righted, "%d behind it" % told.behind)
	_drop(crew)


# On the slope a ball rolls down faster and faster.
func _roll_down(crew: Stokers, ball: Ball, dt: float) -> void:
	ball.pull = Vector3.ZERO
	crew.step(dt)
	ball.state.velocity += (Vector3(ball.pull.x, 0, ball.pull.z) + Vector3(0, 0, 26.0 * SLOPE * 5.0 / 7.0)) * dt
	ball.at += ball.state.velocity * dt
	ball.at.y = 1.0 - SLOPE * ball.at.z


# Slowly down at them: the cart is away before the ball is there and runs on ahead of it with the four between. Fast: it is hit.
func _check_from_above(rate: int) -> void:
	for speed: float in [8.0, 12.0, 17.0, 26.0]:
		for up: bool in [false, true]:
			var ball := Ball.new()
			var crew := _crew(ball, 4, Vector3(0, 0, -30), Vector3(0, 0, 30), SLOPE)
			while (crew.cart_way.z < 0.0) != up:
				crew.reset()
			ball.at = crew.cart_at + Vector3(0.3, 1.0, -45.0)
			ball.state.velocity = Vector3(0, -SLOPE * speed, speed)
			var told := {"ran": 0.0, "hit": false}
			var _r28 := crew.ran_away.connect(func() -> void: told.ran = crew.clock)
			var _r29 := crew.tipped.connect(func(_at: Vector3, _way: Vector3, closing: float) -> void: told.hit = told.hit or closing > 0.0)
			var nearest := INF
			var between := 0
			for i in int(8.0 * rate):
				_roll_down(crew, ball, 1.0 / rate)
				if told.ran > 0.0 and crew.clock - told.ran < 2.0:
					nearest = minf(nearest, crew.cart_at.z - ball.at.z)
					between = maxi(between, crew.folk.filter(func(one: Dictionary) -> bool: return one.at.z > ball.at.z and one.at.z < crew.cart_at.z).size())
			var how := "%d m/s, on its way %s, %d Hz" % [speed, "up" if up else "down", rate]
			if speed < CrewDefs.STOKERS.runaway.slower_than - 3.0 + 0.1:
				var _r30 := _t.check("the cart runs ahead of a ball that comes down, " + how, told.ran > 0.0 and nearest > 4.0, "%.1f m ahead at least" % nearest)
				var _r31 := _t.eq("with the four between, " + how, between, 4)
			else:
				var _r32 := _t.check("a fast one from above hits it, " + how, told.hit and told.ran == 0.0)
			_drop(crew)


# From above past the cart and into one of them: it slips from the others' hands.
func _check_pusher(rate: int) -> void:
	var ball := Ball.new()
	var crew := _crew(ball, 4, Vector3(0, 0, -30), Vector3(0, 0, 30), SLOPE)
	while crew.cart_way.z < 0.0:
		crew.reset()
	var told := {"ran": 0.0, "over": 0}
	var _r33 := crew.ran_away.connect(func() -> void: told.ran = crew.clock)
	var _r34 := crew.knocked_over.connect(func(_who: int, _v: Vector3) -> void: told.over += 1)
	ball.at = crew.folk[1].at + Vector3(-1.9, 1.0, -7.0)
	ball.state.velocity = Vector3(0, -SLOPE * 24.0, 24.0)
	for i in rate:
		_roll_down(crew, ball, 1.0 / rate)
	var _r35 := _t.check("one of them goes over and the cart gets away, %d Hz" % rate, told.over >= 1 and told.ran > 0.0, "%d over" % told.over)
	_drop(crew)


# Machines that fight beside them, on either side of the line: they stop work and stand behind the cart, a ball still comes
# first, and afterwards they go on.
func _check_watch(rate: int) -> void:
	var dt := 1.0 / rate
	var stood := true
	var behind := true
	var braced := true
	var again := true
	for side: float in [-1.0, 1.0]:
		var ball := Ball.new()
		var crew := _crew(ball, 4)
		ball.at = Vector3(0, 1, 400)
		var fight := Vector3(25.0 * side, 0.0, 0.0)
		for i in 4 * rate:
			if not T.plant_active("--plant-works-on"):
				crew.mind(fight)
			crew.step(dt)
		var at := crew.cart_at
		var most := 0.0
		for i in 2 * rate:
			if not T.plant_active("--plant-works-on"):
				# It goes to and fro there.
				crew.mind(fight + Vector3(0, 0, 3.0 * sin(TAU * i * dt)))
			crew.step(dt)
			most = maxf(most, crew.cart_at.distance_to(at))
		stood = stood and most < 0.01
		for one in crew.folk:
			behind = behind and Vector3(one.at).distance_to(fight) > crew.cart_at.distance_to(fight) + 1.5
		ball.at = crew.cart_at + Vector3(0, 1, 30)
		ball.state.velocity = Vector3(0, 0, -20)
		crew.mind(fight)
		crew.step(dt)
		braced = braced and crew.state == Stokers.BRACE
		ball.at = Vector3(0, 1, 400)
		ball.state.velocity = Vector3.ZERO
		for i in roundi((crew.row.watch.stay_s + 3.0) * rate):
			crew.step(dt)
		again = again and crew.state == Stokers.WORK and crew.cart_at.distance_to(at) > 1.0
		_drop(crew)
	var _r36 := _t.check("machines fight near by: the cart stands and all four are behind it, %d Hz" % rate, stood and behind, "stands %s, behind %s" % [stood, behind])
	var _r37 := _t.check("a ball that comes at them counts before the fight, %d Hz" % rate, braced)
	var _r38 := _t.check("when it is over they go on with their work, %d Hz" % rate, again)


# From the ball back to where the camera hangs lies nothing of theirs, once the ball is through.
func _check_view(rate: int) -> void:
	for speed: float in [15.0, 26.0, 40.0]:
		var least := INF
		var over := 0
		var sides := {}
		for beside: float in [-0.9, 0.0, 0.7]:
			var ball := Ball.new()
			var crew := _crew(ball, 4)
			ball.at = crew.cart_at + Vector3(beside, 1.0, 55.0)
			ball.state.velocity = Vector3(0, 0, -speed)
			var hit := {"yes": false}
			var _r39 := crew.tipped.connect(func(_at: Vector3, _way: Vector3, _closing: float) -> void: hit.yes = true)
			for i in int((60.0 / speed + 2.0) * rate):
				ball.pull = Vector3.ZERO
				crew.step(1.0 / rate)
				ball.at += ball.state.velocity / rate
				if not hit.yes:
					continue
				var things := crew.folk.filter(func(one: Dictionary) -> bool: return one.down > 0.0).map(func(one: Dictionary) -> Array: return [one.at, CrewDefs.STOKERS.wide * 0.5]) + [[crew.cart_at, CrewDefs.STOKERS.cart.size[2] * 0.5]]
				over = maxi(over, things.size() - 1)
				for one in crew.folk:
					if one.down > 0.0 and absf(one.at.x - ball.at.x) > 5.0:
						sides[signf(one.at.x - ball.at.x)] = true
				for thing: Array in things:
					var behind: float = thing[0].z - ball.at.z
					if behind > 4.0 and behind < 11.0:
						least = minf(least, absf(thing[0].x - ball.at.x) - thing[1])
			_drop(crew)
		var _r40 := _t.check("nothing they knock over is between ball and camera, %d m/s, %d Hz" % [speed, rate], least > 5.0 and over > 0, "%.1f m beside the line at least, %d over" % [least, over])
		var _r41 := _t.eq("they part to both sides, %d m/s, %d Hz" % [speed, rate], sides.size(), 2)


# A ball that goes round and round them at 17 m for twelve seconds: one pot after another, never two at once.
func _check_pace() -> void:
	var ball := Ball.new()
	var crew := _crew(ball, 2)
	var at := []
	var _r42 := crew.thrown.connect(func(_who: int, _from: Vector3, _to: Vector3, _seconds: float) -> void: at.append(crew.clock))
	for i in 12 * 90:
		var turn := 14.0 / 17.0 * i / 90.0
		ball.at = crew.cart_at + Vector3(17.0 * cos(turn), 1.0, 17.0 * sin(turn))
		ball.state.velocity = Vector3(-14.0 * sin(turn), 0.0, 14.0 * cos(turn))
		crew.step(1.0 / 90)
	var least := INF
	for i in range(1, at.size()):
		least = minf(least, at[i] - at[i - 1])
	var _r43 := _t.check("one pot every %.1f s while the ball stays near" % CrewDefs.STOKERS.pots.every_s, at.size() >= 4 and least > CrewDefs.STOKERS.pots.every_s - 0.05, str(at))
	_drop(crew)


# Every place, with a ball that comes at the cart again and again from every side for two minutes: however often it is drawn
# away, the cart keeps to its line and out of every spot where no crew goes, and nothing burns there.
func _check_place() -> void:
	for id: String in CrewDefs.PLACES:
		var yard: Dictionary = CrewDefs.PLACES[id]
		var ground := _ground_of(yard.map)
		var carts := PackedVector2Array()
		var burns := PackedVector2Array()
		var strayed := 0.0
		var thrown := 0.0
		for seed_value in 3:
			var far := _tease(id, seed_value, carts, burns, ground)
			strayed = maxf(strayed, far.x)
			thrown = maxf(thrown, far.y)
		if yard.has("runs"):
			_check_way_down(id, ground)
			for rate: int in RATES:
				_check_runs(id, ground, rate)
		var _r44 := _t.check("%s: the cart keeps to its line" % id, strayed < CrewDefs.STOKERS.cart.strays + 0.2, "%.1f m" % strayed)
		var _r45 := _t.check("%s: a cart that is hit lands no farther from it than it is thrown" % id, thrown < CrewDefs.STOKERS.cart.strays + CrewDefs.STOKERS.flung.cart_m + 0.2, "%.1f m" % thrown)
		if yard.has("level"):
			var out := 0.0
			for at in carts:
				out = maxf(out, at.distance_to(yard.level.at))
			var _r46 := _t.check("%s: the cart stays on the level" % id, out < yard.level.radius_m - 2.0, "%.1f m from its middle" % out)  # gone-name-ok
		for spot: Dictionary in CrewDefs.KEEP_OUT[yard.map]:
			var things := carts + (PackedVector2Array() if spot.get("fires", false) else burns)
			var nearest := INF
			for at in things:
				nearest = minf(nearest, at.distance_to(spot.at) - spot.radius_m)  # gone-name-ok
			var _r47 := _t.check("%s: they stay out of the %s" % [id, spot.id], nearest > 1.8, "%.1f m" % nearest)
			if spot.has("line_m"):
				var off: float = Vector2(spot.at).distance_to(Geometry2D.get_closest_point_to_segment(spot.at, yard.from, yard.to))
				var _r48 := _t.check("%s: its line keeps away from the %s" % [id, spot.id], off >= spot.line_m, "%.1f m" % off)
		for door: Dictionary in CrewDefs.doors(_heat_rows(yard.map)):
			var _r49 := _t.check("%s: no line ends in front of the door at %s" % [id, door.at], minf(CrewDefs.off_the_door(door, yard.from), CrewDefs.off_the_door(door, yard.to)) > 0.0)
	_check_doors("park_kilns")
	var top: Dictionary = CrewDefs.PLACES.top_yard
	var burnt := PackedVector2Array()
	var _r50 := _tease("top_yard", 0, PackedVector2Array(), burnt, _ground_of(top.map))
	var gifts := Array(burnt).filter(func(at: Vector2) -> bool: return at.x > top.hearth.x and at.x < 0.0 and at.y > 440.0 and at.y < 500.0).size()
	var _r51 := _t.check("some of it burns between the hearth and the middle of the top yard", gifts > 0, str(gifts))
	# Eleven metres out a door's strip begins, 36 m out it ends.
	var south := {"at": Vector2.ZERO, "yaw_deg": 180.0, "house_m": 22.0, "free_m": 25.0}
	var _r52 := _t.check("a door's free strip lies in front of it", CrewDefs.off_the_door(south, Vector2(0, -20)) == 0.0 and CrewDefs.off_the_door(south, Vector2(0, 20)) > 0.0
		and is_equal_approx(CrewDefs.off_the_door(south, Vector2(0, -40)), 4.0))


func _heat_rows(map: String) -> Array:
	return ParkSchema.read_file("res://src/world/park/%s.json" % map).data.heat_rows


# Whoever moves a bottle has to move its free place too, and its door has to be reached over open ground.
func _check_doors(map: String) -> void:
	var places: Array = CrewDefs.no_packs(map)
	var glass: Dictionary = Array(CrewDefs.KEEP_OUT[map]).filter(func(spot: Dictionary) -> bool: return spot.id == "round glass in the middle")[0]
	var doors: Array = CrewDefs.doors(_heat_rows(map))
	var off := 0.0
	var clear := INF
	for door: Dictionary in doors:
		var here := Vector2.ZERO if T.plant_active("--plant-moved-bottle") else Vector2(door.at)
		off = maxf(off, places.map(func(spot: Dictionary) -> float: return Vector2(spot.at).distance_to(here)).min())
		var look := Vector2.DOWN.rotated(-deg_to_rad(door.yaw_deg))
		for ahead in range(int(door.house_m * 0.5), int(door.house_m * 0.5 + door.free_m) + 1):
			clear = minf(clear, Vector2(glass.at).distance_to(door.at + look * ahead) - glass.radius_m)  # gone-name-ok
	var _r53 := _t.check("each bottle stands in its own free place", places.size() == doors.size() and off < 0.1, "%.1f m off" % off)
	var _r54 := _t.check("the way to each door lies clear of the round glass", clear > 0.0, "%.1f m" % clear)


# The ground of a park as it is baked, by the same numbers the game reads.
func _ground_of(map: String) -> Callable:
	var file := FileAccess.open_compressed("res://assets/park/%s/ground.bin" % map, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	var heights := file.get_buffer(SIDE * SIDE * 4).to_float32_array()
	return func(x: float, z: float) -> float:
		var u := clampf(x / STEP_M + floori(SIDE / 2.0), 0.0, SIDE - 1.001)
		var v := clampf(z / STEP_M + floori(SIDE / 2.0), 0.0, SIDE - 1.001)
		var i := int(v) * SIDE + int(u)
		return lerpf(lerpf(heights[i], heights[i + 1], u - int(u)), lerpf(heights[i + SIDE], heights[i + SIDE + 1], u - int(u)), v - int(v))


# Whoever rolls down the way beside them, as fast as it makes a ball, has the cart and all four in front.
func _check_way_down(id: String, ground: Callable) -> void:
	var yard: Dictionary = CrewDefs.PLACES[id]
	var carts := PackedVector2Array()
	for speed: float in [17.0, 25.0, 36.0]:
		var least := INF
		var fewest := 4
		var ran := 0
		for seed_value in 6:
			var ball := Ball.new()
			var from := Vector3(yard.from.x, ground.call(yard.from.x, yard.from.y), yard.from.y)
			var to := Vector3(yard.to.x, ground.call(yard.to.x, yard.to.y), yard.to.y)
			var crew := _crew(ball, seed_value + 1, from, to, 0.0, id, ground)
			ball.at = Vector3(4.0, 0.0, -190.0)
			ball.state.velocity = Vector3(0, 0, speed)
			var told := {"ran": 0.0}
			var _r55 := crew.ran_away.connect(func() -> void: told.ran = crew.clock)
			for i in int(110.0 / speed * 60.0):
				ball.at += ball.state.velocity / 60.0
				ball.at.y = ground.call(ball.at.x, ball.at.z) + 1.0
				ball.pull = Vector3.ZERO
				crew.step(1.0 / 60)
				var _r56 := carts.append(Vector2(crew.cart_at.x, crew.cart_at.z))
				if told.ran > 0.0 and crew.clock - told.ran < 2.0:
					least = minf(least, crew.cart_at.z - ball.at.z)
					fewest = mini(fewest, crew.folk.filter(func(one: Dictionary) -> bool: return one.at.z > ball.at.z).size())
			ran += int(told.ran > 0.0)
			_drop(crew)
		var _r57 := _t.check("%s: the cart runs ahead of whoever comes down the way, %d m/s" % [id, speed], ran == 6 and least > 10.0 and fewest == 4, "%d of 6, %.0f m ahead at least, %d in front" % [ran, least, fewest])
	for spot: Dictionary in CrewDefs.KEEP_OUT[yard.map]:
		var nearest := INF
		for at in carts:
			nearest = minf(nearest, at.distance_to(spot.at) - spot.radius_m)  # gone-name-ok
		var _r58 := _t.check("%s: running ahead of somebody it stays out of the %s" % [id, spot.id], nearest > 1.8, "%.1f m" % nearest)


# Set off by balls of every speed and from every side: how far the cart runs if nobody hits it, and where it and its coals end.
func _check_runs(id: String, ground: Callable, rate: int) -> void:
	var yard: Dictionary = CrewDefs.PLACES[id]
	var doors: Array = CrewDefs.doors(_heat_rows(yard.map)) + [DOOR_BELOW]
	var tries := 0
	var away := 0
	var hit: Array[float] = []
	var lengths: Array[float] = []
	var whole := true
	var nearest := INF
	for speed: float in [10.0, 17.0, 25.0, 36.0]:
		for from: Vector2 in [Vector2(4, 0), Vector2(-14, 0), Vector2(8, 0), Vector2(0, -12), Vector2(-34, 8), Vector2(24, -18)]:
			tries += 1
			var ball := Ball.new()
			var crew := _crew(ball, tries, Vector3(yard.from.x, ground.call(yard.from.x, yard.from.y), yard.from.y),
				Vector3(yard.to.x, ground.call(yard.to.x, yard.to.y), yard.to.y), 0.0, id, ground)
			if not T.plant_active("--plant-no-strip"):
				crew.row.doors = doors
			ball.at = Vector3(from.x, 0.0, -190.0)
			ball.state.velocity = Vector3(0, 0, speed).rotated(Vector3.UP, deg_to_rad(from.y))
			var told := {"away": false, "run": 0.0, "tipped": false, "by_itself": false}
			var _r59 := crew.ran_away.connect(func() -> void: told.away = true)
			var _r60 := crew.tipped.connect(func(_at: Vector3, _way: Vector3, closing: float) -> void:
				told.tipped = true
				told.by_itself = closing == 0.0)
			var was := crew.cart_at
			for i in int((130.0 / speed + 4.0) * rate):
				ball.at += ball.state.velocity / rate
				ball.at.y = ground.call(ball.at.x, ball.at.z) + 1.0
				ball.pull = Vector3.ZERO
				crew.step(1.0 / rate)
				if crew.state == Stokers.RUNAWAY:
					told.run += crew.cart_at.distance_to(was)
				was = crew.cart_at
				for door: Dictionary in doors:
					nearest = minf(nearest, CrewDefs.off_the_door(door, Vector2(was.x, was.z)) - crew.row.cart.size[2] * 0.5)
				if told.tipped:
					whole = whole and crew.fires.size() >= int(crew.row.hearth.pieces)
					for fire in crew.fires:
						for door: Dictionary in doors:
							nearest = minf(nearest, _corners(fire).map(func(at: Vector2) -> float: return CrewDefs.off_the_door(door, at)).min())
					if crew.tip >= 1.0:
						break
			away += int(told.away)
			if told.by_itself:
				lengths.append(told.run)
			elif told.tipped:
				hit.append(told.run)
			_drop(crew)
	var _r61 := _t.check("%s: no cart and no coal in front of a bottle's door, %d Hz" % [id, rate], nearest > 0.0, "%.1f m off" % nearest)
	var _r62 := _t.check("%s: the cart gets away from a ball of any speed and side, %d Hz" % [id, rate], away >= 20, "%d of %d" % [away, tries])
	var whole_metres := func(m: float) -> int: return roundi(m)
	var _r63 := _t.check("%s: one that nobody hits runs thirty metres, %d Hz" % [id, rate], not lengths.is_empty() and lengths.min() >= 30.0,
		"%s m, the others hit after %s m" % [lengths.map(whole_metres), hit.map(whole_metres)])
	var _r64 := _t.check("%s: and leaves all its coals, %d Hz" % [id, rate], whole)


static func _corners(fire: Dictionary) -> Array:
	var side: Vector3 = Vector3(fire.way).cross(Vector3.UP) * fire.size.x * 0.5
	var on: Vector3 = fire.way * fire.size.z * 0.5
	return [side + on, side - on, on - side, -side - on].map(func(off: Vector3) -> Vector2: return Vector2(fire.at.x + off.x, fire.at.z + off.z))


# Here the ground falls straight to each bottle, steeper than the park's, and the cart gets away from every side with the run of
# the place below the steps: it still tips outside.
func _check_bottles() -> void:
	for spot: Dictionary in CrewDefs.KEEP_OUT.park_kilns.filter(func(one: Dictionary) -> bool: return String(one.id).ends_with("bottle")):
		var middle := Vector3(spot.at.x, 0.0, spot.at.y)
		var ground := func(x: float, z: float) -> float: return 0.12 * Vector2(spot.at).distance_to(Vector2(x, z))
		var nearest := INF
		var burns := INF
		var ran := 0
		for seed_value in 12:
			var out := Vector3.FORWARD.rotated(Vector3.UP, TAU * seed_value / 12.0)
			var ball := Ball.new()
			var line := [middle + out * 48.0, middle + out * 40.0].map(func(at: Vector3) -> Vector3: return Vector3(at.x, ground.call(at.x, at.z), at.z))
			var crew := _crew(ball, seed_value + 1, line[0], line[1], 0.0, "below_the_steps", ground)
			ball.at = crew.cart_at + out * 40.0 + Vector3.UP
			ball.state.velocity = -out * 17.0
			var told := {"ran": false}
			var _r65 := crew.ran_away.connect(func() -> void: told.ran = true)
			for i in 8 * 60:
				ball.at += ball.state.velocity / 60.0
				ball.pull = Vector3.ZERO
				crew.step(1.0 / 60)
				if told.ran and crew.state in [Stokers.RUNAWAY, Stokers.TIPPED]:
					nearest = minf(nearest, Vector2(crew.cart_at.x, crew.cart_at.z).distance_to(spot.at) - spot.radius_m)  # gone-name-ok
				for fire in crew.fires:
					burns = minf(burns, Vector2(fire.at.x, fire.at.z).distance_to(spot.at) - spot.radius_m)  # gone-name-ok
			ran += int(told.ran)
			_drop(crew)
		var _r66 := _t.check("a cart that gets away straight at the %s tips before it" % spot.id, ran == 12 and nearest > 1.8 and burns > 0.0, "%d of 12 got away, %.1f m outside, fire %.1f m outside" % [ran, nearest, burns])


# How far the cart strays from its line: pushed, and from being hit until it is back. Where it goes and what burns is added to `carts` and `burns`.
func _tease(id: String, seed_value: int, carts: PackedVector2Array, burns: PackedVector2Array, ground: Callable) -> Vector2:
	var yard: Dictionary = CrewDefs.PLACES[id]
	var from := Vector3(yard.from.x, 0, yard.from.y)
	var to := Vector3(yard.to.x, 0, yard.to.y)
	var ball := Ball.new()
	from.y = ground.call(from.x, from.z)
	to.y = ground.call(to.x, to.z)
	var crew := _crew(ball, seed_value + 1, from, to, 0.0, id, ground)
	var strayed := Vector2.ZERO
	var hit := false
	var away := false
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
		var far := crew.cart_at.distance_to(Geometry3D.get_closest_point_to_segment(crew.cart_at, from, to))
		# One that has got away is off its line on purpose, until they have brought it back.
		if crew.state == Stokers.RUNAWAY:
			away = true
		elif away and far < CrewDefs.STOKERS.cart.strays:
			away = false
		var _r67 := carts.append(Vector2(crew.cart_at.x, crew.cart_at.z))
		for fire in crew.fires:
			var at := Vector2(fire.at.x, fire.at.z)
			if not burns.has(at):
				var _r68 := burns.append(at)
		if away:
			continue
		hit = crew.state == Stokers.TIPPED or (hit and far > CrewDefs.STOKERS.cart.strays)
		if hit:
			strayed.y = maxf(strayed.y, far)
		else:
			strayed.x = maxf(strayed.x, far)
	_drop(crew)
	return strayed
