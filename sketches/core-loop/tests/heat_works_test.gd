extends SceneTree

# PLANT --plant-weak-bottle -> [steam lifts a ball over the neck]
# PLANT --plant-old-lift -> [90 Hz: a ball that is hot but not white gets over the neck too]
# PLANT --plant-draught-holds -> [90 Hz: a ball rolling down through the draught keeps its speed]

# The heat works that hold more than one rule (world/heat_works.gd): a bottle kiln, driven tick by tick with a ball
# that only has a place and a speed, and a fuse that opens its gate.

const T := preload("res://tests/support/t.gd")
const Works := preload("res://src/world/heat_works.gd")
const GRAVITY := 26.0
const SIZE := [22.0, 26.0, 22.0]

var now := 0.0


class Ball extends RefCounted:
	var at := Vector3.ZERO
	var state := {"velocity": Vector3.ZERO}
	var kit = null
	var pushed := Vector3.ZERO

	func add_external_accel(by: Vector3) -> void:
		pushed += by

	func ball_position() -> Vector3:
		return at


func _initialize() -> void:
	var t := T.new("heat_works_test")
	for rate: int in [60, 90, 120]:
		_bottle(t, rate)
		_not_white(t, rate)
		_flue(t, rate)
		_ridden(t, rate)
		_falls_short(t, rate)
		_firing(t, rate)
		_ajar(t, rate)
	_door(t)
	_shut_in(t)
	_fuse(t)
	for rate in [60, 90, 120]:
		_bubble(t, rate)
	_eye(t)
	_sheets(t)
	quit(t.verdict())


func _bottle(t, rate: int) -> void:
	var ball := Ball.new()
	var works := Works.new()
	works.setup(ball, [{"kind": "bottle", "id": "b", "at": [0, 13, 0], "size": SIZE, "shots": 3},
		{"kind": "pool", "id": "p", "at": [0, 0, 0], "size": [14, 1, 14]}])
	works.thrown.connect(func(_at, _heat, velocity: Vector3) -> void: ball.state.velocity = velocity)
	var bursts := []
	works.burst.connect(func(at: Vector3) -> void: bursts.append(at))
	var bottle: Dictionary = works.rows[0]
	var weak := "--plant-weak-bottle" in OS.get_cmdline_user_args()
	for shot in 3:
		ball.at = Vector3(5, 1, -3)
		ball.state.velocity = Vector3(12, 0, 0)
		works.glow.value = 0.3 if weak else 0.9
		var high := 0.0
		var neck_m := INF
		var kept := 0.0
		for i in 3 * rate:
			works.step(1.0 / rate)
			ball.state.velocity.y -= GRAVITY / rate
			ball.at += ball.state.velocity / rate
			high = maxf(high, ball.at.y)
			if ball.at.y > 28.0:
				kept = Vector2(ball.state.velocity.x, ball.state.velocity.z).length()
			if absf(ball.at.y - 24.0) < 0.6 and ball.state.velocity.y > 0.0:
				neck_m = Vector2(ball.at.x, ball.at.z).length()
		t.check("%d Hz: steam lifts a ball over the neck" % rate, high > 28.0, "%.1f m" % high)
		t.check("%d Hz: through the middle of it" % rate, neck_m < 2.4, "%.1f m off" % neck_m)
		t.check("%d Hz: and the ball has its speed back up there" % rate, kept >= 12.0, "%.1f m/s" % kept)
		t.check("%d Hz: it holds %d times, then bursts" % [rate, 2], bottle.open == (shot == 2) and bursts.size() == (1 if shot == 2 else 0), "shot %d" % (shot + 1))
	works.reset()
	t.check("%d Hz: a retry finds it whole" % rate, not bottle.open and bottle.shots == 0)
	works.free()


# Four fifths of white, as after one quick crossing of the hearth. It once left the water at 36 m/s and fell back in from the
# very edge of the neck. In the game the air takes a little more than its weight off it.
func _not_white(t, rate: int) -> void:
	const HEAT := 0.807
	const SLOWS := 27.2
	const LIFTED := 1.4
	var ball := Ball.new()
	var works := Works.new()
	works.setup(ball, [{"kind": "bottle", "id": "b", "at": [0, 13, 0], "size": SIZE, "shots": 3},
		{"kind": "pool", "id": "p", "at": [0, 0, 0], "size": [14, 1, 14]}])
	var old := "--plant-old-lift" in OS.get_cmdline_user_args()
	works.thrown.connect(func(_at, _heat, velocity: Vector3) -> void:
		ball.state.velocity = Vector3(velocity.x, velocity.y * (LIFTED / Works.BOTTLE_UP if old else 1.0), velocity.z))
	ball.at = Vector3(0, 1, -6)
	ball.state.velocity = Vector3(0, 0, 21)
	works.glow.value = HEAT
	var high := 0.0
	for i in 2 * rate:
		works.step(1.0 / rate)
		ball.state.velocity.y -= SLOWS / rate
		ball.at += ball.state.velocity / rate
		high = maxf(high, ball.at.y)
	t.check("%d Hz: a ball that is hot but not white gets over the neck too" % rate, high > SIZE[1] + 1.5, "%.1f m" % high)
	works.free()


# A ball that only crosses the hearth at the foot of a flue is lifted out all the same, the way the flue leans.
func _flue(t, rate: int) -> void:
	var row := {"kind": "draught", "at": [0, 0], "y": 9, "size": [20, 20, 17], "yaw_deg": 0, "pitch_deg": 70, "push": 130, "speed": 40}
	for way: Vector3 in [Vector3(15, 0, 0), Vector3(0, 0, 15), Vector3(0, 0, -15), Vector3.ZERO]:
		var ball := Ball.new()
		var works := Works.new()
		works.setup(ball, [Works.on_ground(row, func(_x, _z): return 9.0)])
		ball.at = Vector3(0, 10, 0) - way.normalized() * 6.0
		ball.state.velocity = way
		var fast := 0.0
		var high := 0.0
		var land := Vector3.ZERO
		for i in 5 * rate:
			works.step(1.0 / rate)
			ball.state.velocity += (ball.pushed + Vector3.DOWN * GRAVITY) / rate
			ball.pushed = Vector3.ZERO
			ball.at += ball.state.velocity / rate
			if ball.at.y < 10.0:
				ball.at.y = 10.0
				ball.state.velocity.y = maxf(0.0, ball.state.velocity.y)
			fast = maxf(fast, ball.state.velocity.length())
			high = maxf(high, ball.at.y)
			if high > 35.0 and ball.at.y < 35.0:
				land = ball.at
				break
		t.check("%d Hz: the flue lifts a ball going %s" % [rate, way], high > 38.0 and fast < 46.0, "%.1f m high, %.1f m/s" % [high, fast])
		t.check("%d Hz: and leans its way" % rate, land.z > way.z * 2.5 + 20.0, "down at %s" % land)
		works.free()


# A draught on a slope carries a ball that stands or climbs, up to a top speed whatever it pulls, and lets one that comes
# down go its way.
func _ridden(t, rate: int) -> void:
	const SLOPE_DEG := 17.0
	const LONG := 296.0
	var row := {"kind": "draught", "id": "d", "at": [0, 0], "y": 0, "size": [20, 50, LONG], "yaw_deg": 0, "pitch_deg": SLOPE_DEG, "push": 14, "speed": null}
	var holds := "--plant-draught-holds" in OS.get_cmdline_user_args()
	for case: Array in [["down", -30.0, 1.0], ["stands", 0.0, 1.0], ["climbs", 12.0, 1.0], ["climbs, fired", 12.0, 3.0]]:
		var ball := Ball.new()
		var works := Works.new()
		works.setup(ball, [Works.on_ground(row, func(_x, _z): return 0.0)])
		works.strengthen("d", case[2])
		var draught: Dictionary = works.rows[0]
		var way: Vector3 = draught.frame.basis.z
		ball.at = way * (LONG * 0.9 if case[1] < 0.0 else 4.0)
		var speed: float = case[1]
		var fast := 0.0
		for i in 12 * rate:
			ball.state.velocity = way * speed
			works.step(1.0 / rate)
			if holds:
				ball.pushed = way * 14.0 * float(Works.within(draught, ball.at))
			speed += (ball.pushed.dot(way) - GRAVITY * sin(deg_to_rad(SLOPE_DEG))) / rate
			ball.pushed = Vector3.ZERO
			ball.at += way * speed / rate
			fast = maxf(fast, absf(speed))
			if not Works.within(draught, ball.at):
				break
		if case[0] == "down":
			t.check("%d Hz: a ball rolling down through the draught keeps its speed" % rate, speed <= -30.0, "%.1f m/s" % speed)
		else:
			t.check("%d Hz: one that %s is carried up" % [rate, case[0]], speed > 30.0, "%.1f m/s" % speed)
			t.check("%d Hz: one that %s stays under the top speed" % [rate, case[0]], fast <= Works.DRAUGHT_FADES.y, "%.1f m/s" % fast)
		works.free()


# A ball too cool for the neck comes back down with the speed it came in with, not dead in the pool.
func _falls_short(t, rate: int) -> void:
	var ball := Ball.new()
	var works := Works.new()
	works.setup(ball, [{"kind": "bottle", "id": "b", "at": [0, 13, 0], "size": SIZE, "shots": 3},
		{"kind": "pool", "id": "p", "at": [0, 0, 0], "size": [14, 1, 14]}])
	works.thrown.connect(func(_at, _heat, velocity: Vector3) -> void: ball.state.velocity = velocity)
	ball.at = Vector3(0, 1, -6)
	ball.state.velocity = Vector3(0, 0, 21)
	works.glow.value = 0.3
	var high := 0.0
	for i in 4 * rate:
		works.step(1.0 / rate)
		ball.state.velocity.y -= GRAVITY / rate
		ball.at += ball.state.velocity / rate
		high = maxf(high, ball.at.y)
		if ball.state.velocity.y < 0.0 and ball.at.y < 3.0:
			break
	t.check("%d Hz: a cool ball does not reach the neck" % rate, high < SIZE[1], "%.1f m" % high)
	t.check("%d Hz: and has its speed again when it drops" % rate, ball.state.velocity.z >= 21.0, "%.1f m/s" % ball.state.velocity.z)
	works.free()


# Kilns are fired in turn: lit part by part, then pulling twice as hard, then out. A fired bottle takes a cold ball.
func _firing(t, rate: int) -> void:
	var ball := Ball.new()
	ball.at = Vector3(0, 0, 500)
	var works := Works.new()
	works.chance.seed = 7
	works.setup(ball, [{"kind": "fire", "id": "h1", "at": [0, 0, 0], "size": [4, 4, 4]}, {"kind": "fire", "id": "h2", "at": [0, 0, 20], "size": [4, 4, 4]},
		{"kind": "draught", "id": "d", "at": [0, 0, 500], "size": [20, 20, 20], "push": 10}, {"kind": "bottle", "id": "b", "at": [0, 13, 900], "size": SIZE, "shots": 3},
		{"kind": "firing", "id": "f", "of": [["h1", "h2", "d"], ["b"]], "every_s": [90, 150], "rise_s": 6, "for_s": 20}])
	var lit := []
	var fired := []
	works.kiln_lit.connect(func(at: Vector3) -> void: lit.append([now, at]))
	works.kiln_fired.connect(func(at: Vector3) -> void: fired.append([now, at]))
	works.thrown.connect(func(_at, _heat, velocity: Vector3) -> void: ball.state.velocity = velocity)
	now = 0.0
	var order := []
	var pushes := {}
	var shot := false
	for i in 400 * rate:
		now += 1.0 / rate
		ball.pushed = Vector3.ZERO
		var pulls: bool = works.rows[2].fired
		works.step(1.0 / rate)
		if pulls:
			pushes[ball.pushed.z] = true
		if works.rows[0].share > 0.0 and works.rows[1].share == 0.0:
			order.append("low first")
		if works.rows[1].share > 0.0 and works.rows[0].share < 1.0:
			order.append("wrong")
		if works.rows[3].fired and not shot:
			ball.at = Vector3(0, 1, 900)
			ball.state.velocity = Vector3.ZERO
			works.step(1.0 / rate)
			shot = ball.state.velocity.y > 30.0
			ball.at = Vector3(0, 0, 500)
	t.check("%d Hz: the first firing comes within the first minute" % rate, lit.size() > 1 and lit[0][0] < 60.0, str(lit))
	t.check("%d Hz: each burns 6 s after it is lit" % rate, fired.size() > 1 and absf(fired[0][0] - lit[0][0] - 6.0) < 0.05, str(fired))
	t.check("%d Hz: the next is another kiln, 90 to 150 s after the last went out" % rate, lit[1][1] != lit[0][1] and lit[1][0] - lit[0][0] > 115.0 and lit[1][0] - lit[0][0] < 177.0)
	t.check("%d Hz: it lights up from its foot" % rate, "low first" in order and not "wrong" in order)
	t.check("%d Hz: the draught pulls twice as hard" % rate, pushes.keys() == [20.0], str(pushes))
	t.check("%d Hz: a fired bottle shoots a cold ball" % rate, shot)
	works.free()


# The second blow opens the wax a hand wide, and the fire in the gap is enough to go through it.
func _ajar(t, rate: int) -> void:
	var ball := Ball.new()
	var works := Works.new()
	works.setup(ball, [{"kind": "melt", "id": "m", "at": [0, 4, 0], "size": [15, 8, 1.2], "back_s": 20, "loose": "room"}])
	var told := []
	works.loosened.connect(func(place: String, _at: Vector3) -> void: told.append(place))
	ball.at = Vector3(0, 1, -4)
	for i in rate:
		works.step(1.0 / rate)
	works.beat_struck(1)
	works.step(1.0 / rate)
	t.check("%d Hz: the first blow only warns" % rate, told.is_empty() and works.glow.value == 0.0)
	works.beat_struck(2)
	for i in rate / 2:
		works.step(1.0 / rate)
	var hot := works.glow.hot()
	ball.at = Vector3(0, 1, -2)
	works.step(1.0 / rate)
	t.check("%d Hz: the second lets the door go" % rate, told == ["room"] and hot and works.rows[0].open, "heat %.2f" % works.glow.value)
	works.reset()
	works.beat_struck(2)
	ball.at = Vector3(0, 1, -30)
	for i in rate + 2:
		works.step(1.0 / rate)
	ball.at = Vector3(0, 1, -3)
	works.step(1.0 / rate)
	t.check("%d Hz: who comes too late stays outside" % rate, not works.rows[0].open and works.glow.value == 0.0)
	works.free()


# The door is on +z, wide and high enough for a ball, and nowhere else is there a way in.
func _door(t) -> void:
	var size := Vector3(SIZE[0], SIZE[1], SIZE[2])
	var faces := Works.bottle_faces(size, 0, Works.BOTTLE.size() - 1)
	var stopped := func(from: Vector3, to: Vector3) -> bool:
		for i in range(0, faces.size(), 3):
			if Geometry3D.segment_intersects_triangle(from, to, faces[i], faces[i + 1], faces[i + 2]) != null:
				return true
		return false
	var low := -size.y * 0.5
	for x: float in [-2.6, 0.0, 2.6]:
		for y: float in [0.3, 3.0, 6.5]:
			t.check("the door is open at %.1f, %.1f" % [x, y], not stopped.call(Vector3(x, low + y, 0), Vector3(x, low + y, 20)))
	for deg in range(25, 336, 10):
		var way := Vector3(sin(deg_to_rad(deg)), 0, cos(deg_to_rad(deg)))
		if not stopped.call(Vector3.UP * (low + 2.0), Vector3.UP * (low + 2.0) + way * 20.0):
			t.check("the wall is whole at %d degrees" % deg, false)
	t.check("the neck is open", not stopped.call(Vector3.ZERO, Vector3.UP * 30.0))


# The door of a kiln holds a ball outside and lets out one that is shut in. A gate that stands alone gives way to nobody.
func _shut_in(t) -> void:
	var ball := Ball.new()
	var works := Works.new()
	works.setup(ball, [{"kind": "bottle", "id": "b", "at": [0, 13, 0], "size": SIZE, "shots": 3},
		{"kind": "gate", "id": "door", "at": [0, 3.7, 10.7], "size": [7.4, 7.4, 1.2]},
		{"kind": "gate", "id": "alone", "at": [60, 3.7, 0], "size": [7.4, 7.4, 1.2]}])
	var names := []
	works.opened.connect(func(id: String) -> void: names.append(id))
	for place: Vector3 in [Vector3(0, 1, 12.5), Vector3(60, 1, 1.4), Vector3(60, 1, -1.4), Vector3.UP]:
		ball.at = place
		works.step(1.0 / 60.0)
	t.eq("a shut door stays shut from outside", names, [])
	ball.at = Vector3(1, 1, 9.0)
	works.step(1.0 / 60.0)
	t.eq("a ball shut in pushes its door open", names, ["door"])
	works.free()


func _fuse(t) -> void:
	var ball := Ball.new()
	var works := Works.new()
	works.setup(ball, [{"kind": "fuse", "id": "f", "points": [[0, 0, 0], [60, 0, 0]], "opens": "g"},
		{"kind": "gate", "id": "g", "at": [60, 0, 5], "size": [4, 4, 1]}])
	for i in 60:
		works.step(1.0 / 60.0)
	t.check("a cold ball lights no fuse", works.spark(works.rows[0]) == Vector3.INF)
	works.glow.value = 1.0
	works.step(1.0 / 60.0)
	ball.at = Vector3(0, 0, 50)
	for i in 110:
		works.step(1.0 / 60.0)
	t.check("the gate waits for the spark", not works.rows[1].open)
	for i in 20:
		works.step(1.0 / 60.0)
	t.check("then it opens", works.rows[1].open)
	works.free()


# A bubble is no wall: it bursts, heats a cold ball, and is blown again only once the ball is away.
func _bubble(t, rate: int) -> void:
	var ball := Ball.new()
	var works := Works.new()
	var pops := []
	works.popped.connect(func(at: Vector3) -> void: pops.append(at))
	works.setup(ball, [{"kind": "bubble", "id": "b", "at": [0, 1.5, 0], "size": [2, 3, 2], "back_s": 2}])
	t.check("%d Hz: a bubble stops nobody" % rate, works.get_child_count() == 0)
	ball.at = Vector3(0, 1, -9)
	works.step(1.0 / rate)
	t.check("%d Hz: it waits for a touch" % rate, pops.is_empty() and works.glow.value == 0.0)
	ball.at = Vector3(0, 1, -1)
	for i in rate * 3:
		works.step(1.0 / rate)
	t.check("%d Hz: touched, it bursts once" % rate, pops.size() == 1 and works.rows[0].open, str(pops.size()))
	works.reset()
	works.step(1.0 / rate)
	t.check("%d Hz: and the ball glows" % rate, works.glow.hot(), "heat %.2f" % works.glow.value)
	ball.at = Vector3(0, 1, 60)
	for i in int(rate * 2.1):
		works.step(1.0 / rate)
	t.check("%d Hz: then there is a new one" % rate, not works.rows[0].open)
	works.free()


func _eye(t) -> void:
	var works := Works.new()
	works.setup(Ball.new(), [{"kind": "eye", "id": "e", "at": [0, 0, 0], "size": [30, 1, 30]}])
	works.beat_struck(1)
	var first: float = works.rows[0].share
	works.beat_struck(2)
	t.check("the second blow lights the eye brighter", first > 0.0 and works.rows[0].share > first)
	for i in 60:
		works.step(1.0 / 60.0)
	t.check("and it is dark a second later", works.rows[0].share == 0.0)
	works.free()


# On a round hill a flat sheet stood in the air at its corners, and in a trough its ends were under the ground.
func _sheets(t: T) -> void:
	for shape: Array in [["hill", -0.02], ["trough", 0.02]]:
		var ground := func(x: float, z: float) -> float: return 10.0 + shape[1] * (x * x + z * z)
		for kind: String in ["fire", "pool"]:
			var row := Works.on_ground({"kind": kind, "id": "s", "at": [0, 0], "size": [40, 1, 10], "yaw_deg": 30, "y": null}, ground)
			var over := -INF
			var under := INF
			for p: Vector3 in row.sheet.points:
				over = maxf(over, p.y - ground.call(p.x, p.z))
				under = minf(under, p.y - ground.call(p.x, p.z))
			var _r1 := t.check("%s on a %s: no edge in the air" % [kind, shape[0]], over <= Works.SHEET_UP_M + 0.001, "%.2f" % over)
			if kind == "fire":
				var _r2 := t.check("fire on a %s: none of it is buried" % shape[0], under > 0.0, "%.2f" % under)
			var level: Array = Array(row.sheet.points).map(func(p: Vector3) -> float: return p.y)
			if kind == "pool" and shape[0] == "trough":
				var _r3 := t.check("water in a trough is level", level.max() - level.min() < 0.001)
	# A plan's fires burn in level boxes. Drawn as such they cut through a slope and stood out of it as wedges.
	var climb := func(_x: float, z: float) -> float: return 3.0 + 0.2 * z
	var plan := {"fires": [{"kind": "red", "x": 4, "y": 7.0, "z": 20, "w": 14, "l": 16}], "pools": []}
	var bed: Dictionary = Works.laid(Works.rows_of(plan), climb)[0]
	var off := 0.0
	for p: Vector3 in bed.sheet.points:
		off = maxf(off, absf(p.y - climb.call(p.x, p.z) - Works.SHEET_UP_M))
	var points: PackedVector3Array = bed.sheet.points
	var _r4 := t.check("a plan's fire is drawn on its slope", points.size() > 20 and off < 0.001, "%.2f" % off)
