extends SceneTree

# The three workers and their pipe (pipe_crew.gd): they always get out of the way in time, judge how the ball went by, and
# when it hits the pipe that rolls off to the side, never along with the ball or beyond its room.

const T := preload("res://tests/support/t.gd")
const PipeCrew := preload("res://src/presentation/pipe_crew.gd")

const ROW := {"at": [14.0, 0.0], "yaw_deg": 0.0, "road": 1.0, "near_m": 15.0, "room": [12.0, -8.0, 20.0, 60.0]}

# tuning.gd, jump_speed.
const JUMP_MPS := 13.0

var _t := T.new("pipe_crew_test")


func _initialize() -> void:
	for hz: int in [30, 60, 90, 120]:
		for pace: float in [9.0, 16.0, 22.0, 34.0]:
			for lane: float in [0.0, 6.0, 10.5]:
				_passes(hz, pace, lane)
		for pace: float in [9.0, 22.0, 34.0]:
			for lane: float in [12.1, 13.0, 14.0, 15.0, 15.9]:
				_rams(hz, pace, lane)
		# At 30 pictures a second one step is a third of the time they hesitate.
		if hz > 30:
			_jumps(hz, 12.8, false)
		_jumps(hz, 10.5, true)
		_lands_on_its_end(hz)
		_creeps(hz)
		_fight(hz)
		for pace: float in [9.0, 22.0, 34.0]:
			for lane: float in [0.0, 10.5, 14.0]:
				_asks_for_quiet(hz, pace, lane)
	_scores()
	_again()
	_comes_back_from_the_other_side()
	_somebody_else()
	quit(_t.verdict())


func _crew(seed_number := 4) -> PipeCrew:
	var crew := PipeCrew.new()
	crew.setup(ROW, seed_number, func(_x: float, _z: float) -> float: return 0.0)
	return crew


# Rolls a ball along +Z, or against it, and tells what happened. each: called after every step.
func _roll(crew: PipeCrew, hz: int, pace: float, lane: float, each := Callable(), way := 1.0, seconds := -1.0) -> Array:
	var told := []
	var ball := Vector3(lane, 1.0, -70.0 * way)
	for i in int(hz * (seconds if seconds > 0.0 else maxf(150.0 / pace, 8.0))):
		ball.z += way * pace / hz
		crew.step(1.0 / hz, ball, Vector3(0.0, 0.0, way * pace))
		for thing in crew.happened:
			told.append(thing[0])
		crew.happened.clear()
		if each.is_valid():
			each.call(ball)
	return told


func _passes(hz: int, pace: float, lane: float) -> void:
	var crew := _crew()
	var seen := {"late": 0, "read": 0.0, "end": 0.0}
	var told := _roll(crew, hz, pace, lane, func(ball: Vector3) -> void:
		if absf(ball.z) < PipeCrew.HALF_M + 1.0 and crew.inside < 1.0:
			seen["late"] += 1
		if crew.out >= 1.0 and ball.z < -PipeCrew.HALF_M:
			seen["read"] += 1.0 / hz
			seen["end"] = crew.end)
	var what := "%d m/s at x %.1f, %d Hz" % [pace, lane, hz]
	_t.eq(what + ": they dive once and show one lot of numbers", told.filter(func(one: String) -> bool: return one != "gift"), ["dive", "numbers"])
	_t.eq(what + ": in before the ball is there", seen["late"], 0)
	_t.check(what + ": the numbers can be read before it is past", seen["read"] > 0.7, "%.2f s" % seen["read"])
	_t.eq(what + ": out of the end that faces it", seen["end"], -1.0)
	_t.eq(what + ": and then they sit there again", [crew.state, crew.inside, crew.out], [PipeCrew.SIT, 0.0, 0.0])


func _rams(hz: int, pace: float, lane: float) -> void:
	var crew := _crew()
	var seen := {"touch": 0.0, "west": 0, "out_of_room": 0, "hit": -1.0, "early": 0.0}
	var told := _roll(crew, hz, pace, lane, func(ball: Vector3) -> void:
		if crew.state == PipeCrew.IN:
			seen["early"] = crew.inside
		if crew.state == PipeCrew.ROLL and seen["hit"] < 0.0:
			seen["hit"] = crew.t
		if crew.state in [PipeCrew.ROLL, PipeCrew.DIZZY]:
			var from := Vector3(ball.x - crew.pos.x, 0.0, ball.z - crew.pos.z)
			var beside := from - crew.along() * clampf(from.dot(crew.along()), -PipeCrew.HALF_M, PipeCrew.HALF_M)
			if crew.t > 0.9 or crew.state == PipeCrew.DIZZY:
				seen["touch"] = maxf(seen["touch"], PipeCrew.RADIUS_M + 1.0 - beside.length())
		seen["west"] += 1 if crew.pos.x < 12.0 else 0
		seen["out_of_room"] += 0 if Rect2(11.9, -8.1, 20.2, 60.2).has_point(Vector2(crew.pos.x, crew.pos.z)) else 1)
	var what := "rammed at %d m/s at x %.1f, %d Hz" % [pace, lane, hz]
	_t.eq(what + ": once, and they come to rest dizzy", told, ["dive", "rammed", "dizzy"])
	_t.check(what + ": in the pipe before it is hit", seen["early"] > 0.99, "%.2f" % seen["early"])
	_t.check(what + ": the pipe is out of the ball's line within a second", seen["touch"] <= 0.0, "%.2f m" % seen["touch"])
	_t.eq(what + ": rolls away from the road, and stays in its room", [seen["west"], seen["out_of_room"]], [0, 0])
	_t.eq(what + ": and nothing is given for that", told.count("gift"), 0)
	for i in hz * 12:
		crew.step(1.0 / hz, Vector3(0.0, 1.0, 200.0), Vector3.ZERO)
	_t.check(what + ": later it lies where it was", crew.pos.distance_to(Vector3(14.0, 0.0, 0.0)) < 0.01 and crew.state == PipeCrew.SIT, str(crew.pos))


# With the ball's own jump: before they lose their nerve, or so late that they are in the pipe already.
func _jumps(hz: int, before_m: float, dives: bool) -> void:
	var crew := _crew()
	var seen := _jump(crew, hz, before_m)
	var told: Array = seen[0]
	var most_in: float = seen[1]
	var what := "jumped over from %.1f m, %d Hz" % [before_m, hz]
	_t.check(what + ": they judge that and the pipe stays", crew.trick == "jump" and not told.has("rammed"), "%s %s" % [crew.trick, told])
	_t.eq(what + ": in the pipe or not", most_in > 0.0, dives)
	_t.check(what + ": a high score", crew.best() >= PipeCrew.HIGH, str(crew.marks))


# What they told, and how far they were in the pipe at most.
func _jump(crew: PipeCrew, hz: int, before_m: float, pace := 22.0) -> Array:
	var ball := Vector3(14.0, 1.0, -40.0)
	var v := Vector3(0.0, 0.0, pace)
	var told := []
	var most_in := 0.0
	while ball.z < 40.0:
		if ball.z > -before_m and ball.z < 0.0 and ball.y <= 1.0:
			v.y = JUMP_MPS
		v.y -= PipeCrew.GRAVITY / hz if ball.y > 1.0 or v.y > 0.0 else 0.0
		ball += v / hz
		if ball.y < 1.0:
			ball.y = 1.0
			v.y = 0.0
		crew.step(1.0 / hz, ball, v)
		most_in = maxf(most_in, crew.inside)
		told += crew.happened.map(func(one: Array) -> String: return one[0])
		crew.happened.clear()
	return [told, most_in]


# Slower, the same jump comes down on the far end: the pipe rolls off, and the numbers for the jump stay as they are.
func _lands_on_its_end(hz: int) -> void:
	var crew := _crew()
	var told: Array = _jump(crew, hz, 12.8, 20.0)[0]
	_t.eq("down on the far end of the pipe, %d Hz: judged once, paid, and not taken for a hit" % hz, [told, crew.trick], [["numbers", "gift"], "jump"])
	_t.check("down on the far end of the pipe, %d Hz: it has rolled off" % hz, crew.pos.x > 15.0, str(crew.pos))
	_t.check("down on the far end of the pipe, %d Hz: upright and high" % hz, crew.best() >= PipeCrew.HIGH, str(crew.marks))


func _creeps(hz: int) -> void:
	var crew := _crew()
	var most := [0.0]
	var told := _roll(crew, hz, 3.0, 9.0, func(_ball: Vector3) -> void: most[0] = maxf(most[0], crew.inside))
	_t.eq("%d Hz: nobody dives for a ball that creeps by" % hz, [told, most[0]], [["numbers"], 0.0])
	_t.eq("%d Hz: and it gets next to nothing" % hz, [crew.trick, crew.best()], ["slow", 2])


func _fight(hz: int) -> void:
	var crew := _crew()
	var ball := Vector3(10.0, 1.0, -60.0)
	var outside := 0
	for i in hz * 5:
		ball.z += 22.0 / hz
		crew.step(1.0 / hz, ball, Vector3.BACK * 22.0, false)
		if i > hz:
			outside += 1 if crew.inside < 1.0 or crew.out > 0.0 or crew.showing else 0
	_t.eq("%d Hz: during a fight they stay in the pipe" % hz, [outside, crew.trick], [0, ""])


# Whoever chooses the spoken lines waits while this is true.
func _asks_for_quiet(hz: int, pace: float, lane: float) -> void:
	var crew := _crew()
	var seen := {"covered": 0, "past": 0, "far": 0, "ahead": 0.0}
	_roll(crew, hz, pace, lane, func(ball: Vector3) -> void:
		var to_go := crew.pos.z - ball.z
		if crew.out > 0.0 and to_go > 0.0 and crew.state != PipeCrew.BACK and not crew.showing:
			seen["covered"] += 1
		if crew.showing and crew.out <= 0.0 and crew.trick == "":
			seen["ahead"] += 1.0 / hz
		if crew.showing and to_go < 0.0:
			seen["past"] += 1
		if crew.showing and to_go > pace * 2.6:
			seen["far"] += 1)
	var what := "%d m/s at x %.1f, %d Hz" % [pace, lane, hz]
	_t.eq(what + ": quiet for as long as the numbers face the ball, and not before or after", [seen["covered"], seen["past"], seen["far"]], [0, 0, 0])
	_t.check(what + ": and a moment before they come out", seen["ahead"] > 0.4, "%.2f s" % seen["ahead"])
	var other := _crew()
	var asked := [0]
	_roll(other, hz, pace, -12.0, func(_ball: Vector3) -> void: asked[0] += 1 if other.showing else 0)
	_t.eq(what + ": a ball that goes by out of their reach may be spoken to", asked[0], 0)


func _scores() -> void:
	var last := 0
	for gap: float in [14.0, 8.0, 3.0, 0.6]:
		var points := PipeCrew.points_for_passing(gap, 24.0, 15.0)
		_t.check("%.1f m away: nearer is worth no less" % gap, points >= last, str(points))
		last = points
	_t.eq("as near and fast as can be: one short of the top", last, 4)
	_t.check("and slower is worth less", PipeCrew.points_for_passing(1.0, 9.0, 15.0) < last)
	_t.eq("plain speed far off: a middling number all the same", PipeCrew.points_for_passing(14.5, 22.0, 15.0), PipeCrew.MIDDLE)
	_t.eq("and at a crawl far off next to nothing", PipeCrew.points_for_passing(14.5, 10.0, 15.0), 1)
	for points in range(-3, 9):
		for seed_number in 6:
			var marks := PipeCrew.verdict(points, seed_number)
			_t.check("%d points: numbers from 1 to 5, two a point apart, and the strict one never at the top" % points,
				marks.all(func(mark: int) -> bool: return mark >= 1 and mark <= PipeCrew.TOP) and absi(marks[0] - marks[1]) == 1
				and marks[2] <= PipeCrew.STRICT_TOP and marks[2] <= mini(marks[0], marks[1]), str(marks))


# The same again gets one less each time, and something new more than it would have.
func _again() -> void:
	var crew := _crew()
	var got := []
	var gifts := 0
	for time in 4:
		gifts += _roll(crew, 60, 24.0, 10.8).count("gift")
		got.append(crew.best())
	_t.eq("the same trick four times", got, [4, 3, 2, 2])
	_roll(crew, 60, 3.0, 9.0)
	_t.eq("creeping up is nothing new", crew.best(), 2)
	gifts += _roll(crew, 60, 24.0, 10.8).count("gift")
	_t.eq("but the first trick is new once more", crew.best(), PipeCrew.TOP)
	_t.eq("the gift comes once", gifts, 1)
	crew = _crew()
	var got_so_far := []
	_roll(crew, 60, 24.0, 7.5)
	got_so_far.append([crew.best(), snappedf(crew.given, 0.01)])
	_jump(crew, 60, 12.8)
	got_so_far.append([crew.best(), snappedf(crew.given, 0.01)])
	_t.eq("a middling number gets a third of it, and a better one later only the rest", got_so_far, [[3, 0.33], [5, 1.0]])


func _comes_back_from_the_other_side() -> void:
	var crew := _crew()
	_roll(crew, 60, 22.0, 6.0)
	var ends := [0.0]
	_roll(crew, 60, 22.0, 6.0, func(ball: Vector3) -> void:
		if crew.out >= 1.0 and ball.z > PipeCrew.HALF_M:
			ends[0] = crew.end, -1.0)
	_t.eq("from the other side the numbers come out of the other end", ends[0], 1.0)


# With somebody about whom they find more interesting, nobody is judged. When that one has gone, all is as before.
func _somebody_else() -> void:
	var crew := _crew()
	var ball := Vector3(0.0, 1.0, -70.0)
	for i in 60 * 6:
		ball.z += 22.0 / 60.0
		crew.step(1.0 / 60.0, ball, Vector3.BACK * 22.0, true, Vector3(-14.0, 0.0, -10.0))
	_t.eq("they look out of the pipe, at its end nearer to that one", [crew.inside, crew.peek, crew.end, crew.trick], [1.0, 1.0, -1.0, ""])
	_t.eq("and afterwards judge the ball", _roll(crew, 60, 22.0, 6.0).count("numbers"), 1)
