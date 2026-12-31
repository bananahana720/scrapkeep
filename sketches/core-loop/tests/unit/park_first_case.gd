extends RefCounted

# Which thing of a park the goal lamp shows before the Warden (src/core/park_first.gd), on a straight road of
# 2000 m with the Warden at its end. Every ride is driven at 60, 90 and 120 ticks a second and must change the
# lamp at the same places. A limit with two distances is ridden to and fro across the first one.
#
# PLANT --plant-lamp-turns-back -> [60 Hz: a thing passed at speed is gone, and the next lies ahead]
# PLANT --plant-one-leave-limit -> [90 Hz: to and fro at the taking distance does not let go]
# PLANT --plant-short-pass -> [120 Hz: a look back shorter than a pass does not let go]
# PLANT --plant-comes-back -> [60 Hz: from the park to the Warden once, never back]
# PLANT --plant-holds-what-is-gone -> [90 Hz: a job that is skipped, lost or gone hands the lamp on]
# PLANT --plant-no-end -> [60 Hz: three things in one stay, then the Warden]
# PLANT --plant-never-tired -> [90 Hz: two passed in a row leave the lamp to the Warden]
# PLANT --plant-leaves-the-prize -> [60 Hz: a job is done when its prize is taken, not when it is won]
# PLANT --plant-forgets-the-prize -> [60 Hz: a prize left from before leads, also from far beyond it]
# PLANT --plant-takes-in-a-fight -> [120 Hz: nothing new while a fight runs]
# PLANT --plant-lets-go-at-once -> [90 Hz: a ball that overshoots and turns keeps its goal]
# PLANT --plant-counts-the-way-back -> [60 Hz: nor does the way back to it count as leaving]
# PLANT --plant-stays-behind -> [60 Hz: a ball that rolls on lets go soon, with no key held or a key held onward]
# PLANT --plant-blind-to-the-stick -> [120 Hz: a ball that overshoots and turns keeps its goal]
# PLANT --plant-rest-is-rolling -> [90 Hz: a ball that rests past it keeps its goal, and short rolls do not add up]
# PLANT --plant-rolls-off -> [120 Hz: a ball that rolls back to it by itself keeps its goal]
# PLANT --plant-no-way-back -> [60 Hz: a ball that comes back by a road that first leads away keeps its goal]
# PLANT --plant-lets-the-stick-go -> [90 Hz: a stick held against the roll keeps a goal that lies aside]
# PLANT --plant-stays-on-bends -> [120 Hz: a ball that rolls on over that road lets go soon, also with the stick a little aside]
# PLANT --plant-no-other -> [120 Hz: another thing the player has begun takes the lamp]
# PLANT --plant-forgets-what-it-left -> [90 Hz: what the lamp leaves for the Warden it has left]
# PLANT --plant-nearer-is-enough -> [60 Hz: another thing that is only near does not]

const ParkFirst := preload("res://src/core/park_first.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const T := preload("res://tests/support/t.gd")

const ROAD_M := 2000.0
const FAST := 28.0
# A ball at that speed is no farther than this past a thing when the lamp lets go.
const ON_M := 125.0
const RATES := [60, 90, 120]
# Metres on, every half second, of a real ball on flat ground at 40 m/s from the moment the stick is held back.
const TOP := 40.0
const TURN_M := [0.0, 19.4, 37.8, 55.0, 70.3, 81.0, 83.5, 79.7, 74.0, 68.4]
const SLIDE_M := [0.0, 13.7, 26.7, 38.8, 49.5, 55.0, 54.6, 50.2]
# Two seconds at 28 m/s from where the winding road leads away, and what a stick held aside may delay it.
const ON_BENDS_M := 85.0


# One ride: the ball's place on the road as a function of time, the things beside it, and what is done or fought when.
class Ride extends RefCounted:
	var things := {}
	# Which way along the road the player presses at a time: 1 onward, -1 back. Without it no key is held.
	var steers := Callable()
	# How far aside of the road that press is, in radians.
	var aside := 0.0
	# Where a place along the road lies. Without it the road is straight.
	var bends := Callable()
	# How many metres of road are left to the Warden from there. Without it every metre along the road is one less.
	var lefts := Callable()
	var done_at := {}
	var won_at := {}
	var begun_at := {}
	var fight := Vector2(INF, INF)
	# Planted: the choice is made anew all the time, or what is gone is still on offer.
	var forgets := false
	var clings := false
	var changes: Array = []
	var places: Array = []
	var farthest := 0.0
	var times: Array = []

	func thing(key: String, along: float, side := 0.0) -> Ride:
		things[key] = Vector2(side, along)
		return self

	func go(row: Dictionary, tps: int, seconds: float, where: Callable) -> Ride:
		var choice := ParkFirst.new(row)
		var last := ""
		var least := INF
		for tick in int(seconds * tps):
			var now := tick / float(tps)
			if not choice.due(1.0 / tps):
				continue
			var along: float = where.call(now)
			farthest = maxf(farthest, along)
			var before: float = where.call(now - 0.05)
			var left: float = lefts.call(along) if lefts.is_valid() else ROAD_M - along
			least = minf(least, left)
			var ball := {"at": _place(along), "velocity": (_place(along) - _place(before)) / 0.05,
				"steers": _ahead(along).rotated(Vector3.UP, aside) * (steers.call(now) if steers.is_valid() else 0.0),
				"left": least if T.plant_active("--plant-no-way-back") else left, "warden_m": ROAD_M - along, "fight": now >= fight.x and now < fight.y}
			if forgets and choice.is_over():
				choice = ParkFirst.new(row)
			choice.look(ball, _on_offer(ball, 0.0 if clings else now))
			var key := String(choice.leading().get("key", ""))
			if key != last:
				last = key
				changes.append(key)
				places.append(along)
				times.append(now)
		return self

	func _place(along: float) -> Vector3:
		return bends.call(along) if bends.is_valid() else Vector3(0.0, 0.0, along)

	func _ahead(along: float) -> Vector3:
		return (_place(along + 0.1) - _place(along - 0.1)).normalized()

	func _on_offer(ball: Dictionary, now: float) -> Array:
		var out := []
		for key in things:
			if now < done_at.get(key, INF):
				if T.plant_active("--plant-leaves-the-prize") and now >= won_at.get(key, INF):
					continue
				var at := Vector3(things[key].x, 0.0, things[key].y)
				out.append({"key": key, "at": at, "road": at.distance_to(ball.at), "left": ROAD_M - at.z,
					"spent": now >= won_at.get(key, INF),
					"begun": now >= begun_at.get(key, INF) or T.plant_active("--plant-nearer-is-enough"), "warden_m": at.distance_to(Vector3(0.0, 0.0, ROAD_M))})
		return out


func run(t) -> void:
	_rows(t)
	for tps in RATES:
		_choosing(t, tps)
		_borders(t, tps)
		_ends(t, tps)
		_left_over(t, tps)
		_holding(t, tps)
		_on_bends(t, tps)
	_same_everywhere(t)


func _row(change := {}) -> Dictionary:
	var row: Dictionary = LockRows.PARK_FIRST.duplicate()
	row.merge(change, true)
	return row


func _rolling(now: float) -> float:
	return FAST * now


# There and back across one place, 4 m to either side, twice a second.
static func _to_and_fro(place: float) -> Callable:
	return func(now: float) -> float: return place + 4.0 * sin(now * TAU * 2.0)


func _rows(t) -> void:
	for id in LockRows.ROWS:
		var row := LockRows.park_first(id)
		if row.is_empty():
			continue
		t.check(id + ": every limit has a farther one to leave by", row.take_m < row.leave_m and row.warden_m < row.warden_clear_m \
			and row.ahead_m > 0.0 and row.pass_m > row.near_m)
		var on := Vector2(row.get("on_m", INF), row.get("on_s", INF))
		@warning_ignore("unsafe_method_access")
		t.check(id + ": a ball that rolls on lets go sooner than one that lingers", on.x > row.near_m and on.x < row.pass_m and on.y > 0.0 and on.y < row.pass_s)
	t.eq("a place without the row asks for its Warden", LockRows.park_first("no_such_park"), {})


func _choosing(t, tps: int) -> void:
	var hz := "%d Hz: " % tps
	var far := Ride.new().thing("far", 544.0).go(_row(), tps, 1.0, _rolling)
	t.eq(hz + "the first thing may be any distance away", far.changes, ["far"])
	var near := Ride.new().thing("far", 400.0).thing("near", 200.0).go(_row(), tps, 1.0, _rolling)
	t.eq(hz + "the nearest one is shown", near.changes, ["near"])
	var bare := Ride.new().go(_row(), tps, 1.0, _rolling)
	t.eq(hz + "a park with nothing to show asks for its Warden from the start", bare.changes, [])
	var none := Ride.new().thing("by_him", ROAD_M - 100.0).thing("aside", 300.0, 500.0).go(_row(), tps, 1.0, _rolling)
	t.eq(hz + "nothing beside the Warden, and nothing a long way off the road", none.changes, [])
	# "beside" lies nearer than "b" when the lamp lets go of "a", but the ball has rolled past it.
	var row := _row({"ahead_m": -INF, "aside_m": INF, "roll_mps": INF} if T.plant_active("--plant-lamp-turns-back") else {})
	var ride := Ride.new().thing("a", 200.0, 20.0).thing("beside", 305.0, -45.0).thing("b", 600.0).go(row, tps, 17.0, _rolling)
	t.eq(hz + "a thing passed at speed is gone, and the next lies ahead", ride.changes, ["a", "b"])


func _borders(t, tps: int) -> void:
	var hz := "%d Hz: " % tps
	var row := _row({"leave_m": 300.0, "pass_s": 0.1} if T.plant_active("--plant-one-leave-limit") else {})
	var held := Ride.new().thing("a", 600.0).go(row, tps, 6.0, _to_and_fro(300.0))
	t.eq(hz + "to and fro at the taking distance does not let go", held.changes, ["a"])
	var second := Ride.new().thing("a", 320.0).thing("b", 591.0)
	second.done_at = {"a": 1.0}
	second.go(_row(), tps, 6.0, _to_and_fro(289.0))
	t.eq(hz + "to and fro at the same border keeps the next thing", second.changes, ["a", "b"])
	row = _row({"pass_s": 0.0} if T.plant_active("--plant-short-pass") else {})
	var look := Ride.new().thing("a", 200.0).go(row, tps, 6.0, _to_and_fro(240.0))
	t.eq(hz + "nothing behind the ball is taken", look.changes, [])
	look = Ride.new().thing("a", 200.0).go(row, tps, 8.0, func(now: float) -> float:
		return 100.0 if now < 1.0 else 238.0 + 4.0 * sin(now * TAU * 1.5))
	t.eq(hz + "a look back shorter than a pass does not let go", look.changes, ["a"])
	var back := Ride.new().thing("a", 1700.0).thing("b", 1720.0)
	back.forgets = T.plant_active("--plant-comes-back")
	back.go(_row(), tps, 6.0, func(now: float) -> float:
		return 1600.0 if now < 1.0 else _to_and_fro(1800.0).call(now) if now < 5.0 else 1500.0)
	t.eq(hz + "from the park to the Warden once, never back", back.changes, ["a", ""])
	# Nothing lies within reach when "a" is done. What comes within reach later stays unlit.
	var later := Ride.new().thing("a", 60.0).thing("b", 500.0)
	later.done_at = {"a": 1.0}
	later.go(_row(), tps, 14.0, _rolling)
	t.eq(hz + "what comes within reach later does not take the lamp back", later.changes, ["a", ""])


func _ends(t, tps: int) -> void:
	var hz := "%d Hz: " % tps
	var many := Ride.new().thing("a", 100.0).thing("b", 200.0).thing("c", 300.0).thing("d", 400.0)
	many.done_at = {"a": 2.0, "b": 4.0, "c": 6.0}
	many.go(_row({"most": 9} if T.plant_active("--plant-no-end") else {}), tps, 8.0, func(now: float) -> float: return 40.0 * now)
	t.eq(hz + "three things in one stay, then the Warden", many.changes, ["a", "b", "c", ""])
	var passer := Ride.new().thing("a", 100.0).thing("b", 450.0).thing("c", 800.0)
	@warning_ignore("return_value_discarded")
	passer.go(_row({"passes": 9} if T.plant_active("--plant-never-tired") else {}), tps, 26.0, _rolling)
	t.eq(hz + "two passed in a row leave the lamp to the Warden", passer.changes, ["a", "b", ""])
	var mixed := Ride.new().thing("a", 100.0).thing("b", 450.0).thing("c", 650.0)
	mixed.done_at = {"b": 14.0}
	@warning_ignore("return_value_discarded")
	mixed.go(_row(), tps, 16.0, _rolling)
	t.eq(hz + "a finished one in between forgives a passed one", mixed.changes, ["a", "b", "c"])
	var gone := Ride.new().thing("skipped", 100.0).thing("lost", 450.0).thing("gone", 650.0)
	gone.done_at = {"lost": 14.0, "gone": 20.0}
	gone.clings = T.plant_active("--plant-holds-what-is-gone")
	@warning_ignore("return_value_discarded")
	gone.go(_row(), tps, 21.0, _rolling)
	t.eq(hz + "a job that is skipped, lost or gone hands the lamp on", gone.changes, ["skipped", "lost", "gone", ""])
	var prize := Ride.new().thing("a", 100.0).thing("b", 250.0)
	prize.won_at = {"a": 2.0}
	prize.done_at = {"a": 4.0}
	prize.go(_row(), tps, 5.0, func(now: float) -> float: return minf(_rolling(now), 95.0))
	t.eq(hz + "a job is done when its prize is taken, not when it is won", [prize.changes, prize.times.back() >= 3.95], [["a", "b"], true])
	var left := Ride.new().thing("a", 100.0).thing("b", 500.0)
	left.won_at = {"a": 2.0}
	@warning_ignore("return_value_discarded")
	left.go(_row(), tps, 13.0, _rolling)
	t.eq(hz + "a prize left lying is passed like anything else", left.changes, ["a", "b"])
	var fought := Ride.new().thing("a", 100.0).thing("b", 300.0)
	fought.done_at = {"a": 2.0}
	fought.fight = Vector2(1.5, 5.0) if not T.plant_active("--plant-takes-in-a-fight") else Vector2(INF, INF)
	fought.go(_row(), tps, 6.0, _rolling)
	t.eq(hz + "nothing new while a fight runs", [fought.changes, fought.places.back() >= 5.0 * FAST - 0.01], [["a", "b"], true])


# "a" lies at 200 m. The ball passes it at top speed, and `late` seconds after that the player holds back until it is there again.
func _turned(late: float, row: Dictionary, tps: int) -> Ride:
	var from := 200.0 / TOP + late
	var ride := Ride.new().thing("a", 200.0).thing("b", 500.0)
	ride.steers = func(now: float) -> float: return -1.0 if now >= from and not T.plant_active("--plant-blind-to-the-stick") else 0.0
	return ride.go(row, tps, from + 14.0, func(now: float) -> float:
		if now < from:
			return TOP * now
		var half := (now - from) * 2.0
		var i := mini(int(half), TURN_M.size() - 2)
		return TOP * from + lerpf(TURN_M[i], TURN_M[i + 1], half - i))


# What lets go of a thing that is still open: the player, never the ball's own speed. "a" lies at 200 m, and the next
# thing lies in reach behind it all the while.
func _holding(t: Variant, tps: int) -> void:
	var hz := "%d Hz: " % tps
	var row := _row({"pass_m": 40.0, "pass_s": 0.5} if T.plant_active("--plant-lets-go-at-once") else {})
	# The player holds back 1.3 s after rolling past it, and the ball slides on to 135 m beyond.
	var over := _turned(1.3, row, tps)
	@warning_ignore("unsafe_method_access")
	t.eq(hz + "a ball that overshoots and turns keeps its goal", [over.changes, over.farthest > 330.0], [["a"], true])
	# Later still, so that it spends more than a pass beyond the passing distance, but less than one on the way out.
	row = _row({"roll_mps": INF} if T.plant_active("--plant-counts-the-way-back") else {})
	var back := _turned(1.8, row, tps)
	@warning_ignore("unsafe_method_access")
	t.eq(hz + "nor does the way back to it count as leaving", [back.changes, back.farthest > 350.0], [["a"], true])
	# A ball that just rolls on, with the stick free or held onward: 4 s and 120 m past it the lamp is ahead again.
	row = _row({"on_m": INF} if T.plant_active("--plant-stays-behind") else {})
	var on := [0.0, 1.0].map(func(press: float) -> Array:
		var ride := Ride.new().thing("a", 200.0).thing("b", 600.0)
		ride.steers = func(_now: float) -> float: return press
		@warning_ignore("return_value_discarded")
		ride.go(row, tps, 17.0, _rolling)
		return [ride.changes, ride.places.back() > 260.0 and ride.places.back() < 200.0 + ON_M])
	@warning_ignore("unsafe_method_access")
	t.eq(hz + "a ball that rolls on lets go soon, with no key held or a key held onward", on, [[["a", "b"], true], [["a", "b"], true]])
	# It creeps 90 m past it for five seconds, rolls on a little and creeps again, no key held.
	row = _row({"roll_mps": 0.5} if T.plant_active("--plant-rest-is-rolling") else {})
	var rest := Ride.new().thing("a", 200.0).thing("b", 500.0).go(row, tps, 24.0, func(now: float) -> float:
		return minf(_rolling(now), 290.0) + clampf((now - 16.0) * 12.0, 0.0, 18.0) + 0.6 * maxf(0.0, now - 11.0))
	@warning_ignore("unsafe_method_access")
	t.eq(hz + "a ball that rests past it keeps its goal, and short rolls do not add up", rest.changes, ["a"])
	# A slope: 90 m past it the ball turns by itself, no key held.
	var pace := 10.0 if T.plant_active("--plant-rolls-off") else -10.0
	var slope := Ride.new().thing("a", 200.0).thing("b", 500.0).go(_row(), tps, 18.0, func(now: float) -> float:
		return minf(_rolling(now), 290.0) + pace * maxf(0.0, now - 290.0 / FAST))
	@warning_ignore("unsafe_method_access")
	t.eq(hz + "a ball that rolls back to it by itself keeps its goal", slope.changes, ["a"])
	var stops_by := func(place: float) -> Callable: return func(now: float) -> float: return minf(_rolling(now), place)
	row = _row({"begun_s": INF} if T.plant_active("--plant-no-other") else {})
	var other := Ride.new().thing("a", 200.0).thing("b", 320.0, 60.0)
	other.begun_at = {"b": 14.0}
	@warning_ignore("return_value_discarded")
	other.go(row, tps, 18.0, stops_by.call(310.0))
	@warning_ignore("unsafe_method_access")
	t.eq(hz + "another thing the player has begun takes the lamp", [other.changes, other.times.back() >= 14.9], [["a", "b"], true])
	var idle := Ride.new().thing("a", 200.0).thing("b", 320.0, 60.0).go(_row(), tps, 18.0, stops_by.call(310.0))
	@warning_ignore("unsafe_method_access")
	t.eq(hz + "another thing that is only near does not", idle.changes, ["a"])
	var both := Ride.new().thing("a", 200.0).thing("b", 260.0, 40.0)
	both.begun_at = {"b": 9.0}
	@warning_ignore("return_value_discarded")
	both.go(_row(), tps, 18.0, stops_by.call(230.0))
	@warning_ignore("unsafe_method_access")
	t.eq(hz + "nor one begun while the ball is still at its goal", both.changes, ["a"])
	var prize := Ride.new().thing("a", 200.0).thing("b", 320.0, 60.0)
	prize.won_at = {"a": 6.0}
	prize.begun_at = {"b": 9.0}
	@warning_ignore("return_value_discarded")
	prize.go(_row(), tps, 18.0, stops_by.call(310.0))
	@warning_ignore("unsafe_method_access")
	t.eq(hz + "nor anything while a prize still lies there", prize.changes, ["a"])
	var near := ParkFirst.new(_row())
	near.look({"at": Vector3.ZERO, "velocity": Vector3.ZERO, "steers": Vector3.ZERO, "left": ROAD_M, "warden_m": ROAD_M, "fight": false}, [_left_prize(0.0).merged({"spent": false}, true)])
	var held: String = near.leading().get("key", "")
	if not T.plant_active("--plant-forgets-what-it-left"):
		@warning_ignore("return_value_discarded")
		near.meet(100.0)
	@warning_ignore("unsafe_method_access")
	t.eq(hz + "what the lamp leaves for the Warden it has left", [held, near.has_left(held)], ["prize", true])


# A road that turns back beside "a": 70 m past it, it comes down again 30 m aside and goes on the other way. From 340 m on it leads
# away from "a", and so does the way back from there up to the turn.
static func _hairpin(along: float) -> Vector3:
	return Vector3(clampf(along - 255.0, 0.0, 30.0), 0.0, minf(along, 540.0 - along))


# A road that leaves "a" to the side for 100 m and then goes on beside it.
static func _corner(along: float) -> Vector3:
	return Vector3(clampf(along - 200.0, 0.0, 100.0), 0.0, minf(along, 200.0) + maxf(0.0, along - 300.0))


func _on_bends(t: T, tps: int) -> void:
	var hz := "%d Hz: " % tps
	# 130 m past it by road and back, pressing along the road all the while.
	var turns := 330.0 / FAST
	var back := Ride.new().thing("a", 200.0)
	back.bends = _hairpin
	back.steers = func(now: float) -> float: return 1.0 if now < turns else -1.0
	@warning_ignore("return_value_discarded")
	back.go(_row(), tps, turns + 6.0, func(now: float) -> float: return _rolling(now) if now < turns else 330.0 - 20.0 * (now - turns))
	@warning_ignore("return_value_discarded")
	t.eq(hz + "a ball that comes back by a road that first leads away keeps its goal", back.changes, ["a"])
	# It slides on for 2.5 s with the stick held back, 30 degrees off, on the side away from the thing.
	var slides := 300.0 / FAST
	var held := Ride.new().thing("a", 200.0)
	held.bends = _corner
	held.aside = -PI / 6.0
	held.steers = func(now: float) -> float: return -1.0 if now >= slides and not T.plant_active("--plant-lets-the-stick-go") else 0.0
	@warning_ignore("return_value_discarded")
	held.go(_row(), tps, slides + 3.0, func(now: float) -> float: return _rolling(now) if now < slides else 300.0 + _slid(now - slides))
	@warning_ignore("return_value_discarded")
	t.eq(hz + "a stick held against the roll keeps a goal that lies aside", held.changes, ["a"])
	var row := _row({"on_m": INF} if T.plant_active("--plant-stays-on-bends") else {})
	var on := []
	for aside: float in [0.0, 0.5, -0.5]:
		var ride := Ride.new().thing("a", 200.0)
		ride.bends = _hairpin
		ride.aside = aside
		ride.steers = func(_now: float) -> float: return 1.0
		@warning_ignore("return_value_discarded")
		ride.go(row, tps, 18.0, _rolling)
		var let_go: float = ride.places.back()
		on.append([ride.changes, let_go > 390.0 and let_go < 340.0 + ON_BENDS_M])
	@warning_ignore("return_value_discarded")
	t.eq(hz + "a ball that rolls on over that road lets go soon, also with the stick a little aside", on, [[["a", ""], true], [["a", ""], true], [["a", ""], true]])
	# The last 120 m up to it lead away from the Warden. Beyond it every metre leads to him again.
	var straight := Ride.new().thing("a", 400.0).go(_row(), tps, 24.0, _rolling)
	var side := Ride.new().thing("a", 400.0)
	side.lefts = func(along: float) -> float: return ROAD_M - along if along >= 400.0 else ROAD_M - 520.0 + absf(along - 280.0)
	@warning_ignore("return_value_discarded")
	side.go(_row(), tps, 24.0, _rolling)
	@warning_ignore("return_value_discarded")
	t.eq(hz + "a goal up a side road is let go of as soon as one on a straight road", [side.changes, side.places], [["a", ""], straight.places])


# Metres on of a ball at 28 m/s, measured like TURN_M.
static func _slid(since: float) -> float:
	var half := since * 2.0
	var i := mini(int(half), SLIDE_M.size() - 2)
	return lerpf(SLIDE_M[i], SLIDE_M[i + 1], half - i)


# A prize left from before the run was closed: the lamp leads there from wherever the ball starts, also back.
func _left_over(t, tps: int) -> void:
	var led := func(start: float, pace: float, seconds: float) -> Array:
		var choice := ParkFirst.new(_row())
		if not T.plant_active("--plant-forgets-the-prize"):
			choice.fetch(_left_prize(start), ROAD_M - start)
		for tick in int(seconds * tps):
			if choice.due(1.0 / tps):
				var along := start + pace * tick / tps
				choice.look({"at": Vector3(0.0, 0.0, along), "velocity": Vector3(0.0, 0.0, pace), "steers": Vector3.ZERO, "left": ROAD_M - along,
					"warden_m": ROAD_M - along, "fight": false}, [_left_prize(along)])
		return [choice.leading().get("key", ""), choice.is_over()]
	t.eq("%d Hz: a prize left from before leads, also from far beyond it" % tps, [led.call(0.0, 5.0, 4.0), led.call(500.0, -20.0, 10.0)], [["prize", false], ["prize", false]])
	@warning_ignore("unsafe_method_access")
	t.eq("%d Hz: and is given up once the ball has rolled on without it" % tps, led.call(500.0, 28.0, 21.0), ["", true])


static func _left_prize(along: float) -> Dictionary:
	return {"key": "prize", "at": Vector3(0.0, 0.0, 200.0), "road": absf(along - 200.0), "left": ROAD_M - 200.0, "spent": true, "warden_m": ROAD_M - 200.0}


# The same ride changes the lamp within one look of the same place at every rate.
func _same_everywhere(t) -> void:
	var all := RATES.map(func(tps: int) -> Array:
		return Ride.new().thing("a", 100.0).thing("b", 450.0).go(_row(), tps, 28.0, _rolling).places)
	for other in all.slice(1):
		t.eq("every rate changes as often", other.size(), all[0].size())
		for i in mini(other.size(), all[0].size()):
			t.near("and at the same place", other[i], all[0][i], FAST * ParkFirst.LOOK_S + 0.01)
