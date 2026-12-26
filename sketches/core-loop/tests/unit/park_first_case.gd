extends RefCounted

# Which thing of a park the goal lamp shows before the Warden (src/core/park_first.gd), on a straight road of
# 1000 m with the Warden at its end. Every ride is driven at 60, 90 and 120 ticks a second and must change the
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

const ParkFirst := preload("res://src/core/park_first.gd")
const LockRows := preload("res://src/world/lock_rows.gd")
const T := preload("res://tests/support/t.gd")

const ROAD_M := 1000.0
const FAST := 28.0
const RATES := [60, 90, 120]


# One ride: the ball's place on the road as a function of time, the things beside it, and what is done or fought when.
class Ride extends RefCounted:
	var things := {}
	var done_at := {}
	var won_at := {}
	var fight := Vector2(INF, INF)
	# Planted: the choice is made anew all the time, or what is gone is still on offer.
	var forgets := false
	var clings := false
	var changes: Array = []
	var places: Array = []
	var times: Array = []

	func thing(key: String, along: float, side := 0.0) -> Ride:
		things[key] = Vector2(side, along)
		return self

	func go(row: Dictionary, tps: int, seconds: float, where: Callable) -> Ride:
		var choice := ParkFirst.new(row)
		var last := ""
		for tick in int(seconds * tps):
			var now := tick / float(tps)
			if not choice.due(1.0 / tps):
				continue
			var along: float = where.call(now)
			var before: float = where.call(now - 0.05)
			var ball := {"at": Vector3(0.0, 0.0, along), "velocity": Vector3(0.0, 0.0, (along - before) / 0.05),
				"left": ROAD_M - along, "warden_m": ROAD_M - along, "fight": now >= fight.x and now < fight.y}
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

	func _on_offer(ball: Dictionary, now: float) -> Array:
		var out := []
		for key in things:
			if now < done_at.get(key, INF):
				if T.plant_active("--plant-leaves-the-prize") and now >= won_at.get(key, INF):
					continue
				var at := Vector3(things[key].x, 0.0, things[key].y)
				out.append({"key": key, "at": at, "road": at.distance_to(ball.at), "left": ROAD_M - at.z,
					"spent": now >= won_at.get(key, INF), "warden_m": at.distance_to(Vector3(0.0, 0.0, ROAD_M))})
		return out


func run(t) -> void:
	_rows(t)
	for tps in RATES:
		_choosing(t, tps)
		_borders(t, tps)
		_ends(t, tps)
		_left_over(t, tps)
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
	t.eq("a place without the row asks for its Warden", LockRows.park_first("no_such_park"), {})


func _choosing(t, tps: int) -> void:
	var hz := "%d Hz: " % tps
	var far := Ride.new().thing("far", 544.0).go(_row(), tps, 1.0, _rolling)
	t.eq(hz + "the first thing may be any distance away", far.changes, ["far"])
	var near := Ride.new().thing("far", 400.0).thing("near", 200.0).go(_row(), tps, 1.0, _rolling)
	t.eq(hz + "the nearest one is shown", near.changes, ["near"])
	var bare := Ride.new().go(_row(), tps, 1.0, _rolling)
	t.eq(hz + "a park with nothing to show asks for its Warden from the start", bare.changes, [])
	var none := Ride.new().thing("by_him", 900.0).thing("aside", 300.0, 500.0).go(_row(), tps, 1.0, _rolling)
	t.eq(hz + "nothing beside the Warden, and nothing a long way off the road", none.changes, [])
	# "beside" lies nearer than "b" when the lamp lets go of "a", but the ball has rolled past it.
	var row := _row({"ahead_m": -INF, "roll_mps": INF} if T.plant_active("--plant-lamp-turns-back") else {})
	var ride := Ride.new().thing("a", 200.0, 20.0).thing("beside", 215.0, -45.0).thing("b", 420.0).go(row, tps, 9.3, _rolling)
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
	var back := Ride.new().thing("a", 700.0).thing("b", 720.0)
	back.forgets = T.plant_active("--plant-comes-back")
	back.go(_row(), tps, 6.0, func(now: float) -> float:
		return 600.0 if now < 1.0 else _to_and_fro(800.0).call(now) if now < 5.0 else 500.0)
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
	var passer := Ride.new().thing("a", 100.0).thing("b", 250.0).thing("c", 500.0)
	passer.go(_row({"passes": 9} if T.plant_active("--plant-never-tired") else {}), tps, 14.0, _rolling)
	t.eq(hz + "two passed in a row leave the lamp to the Warden", passer.changes, ["a", "b", ""])
	var mixed := Ride.new().thing("a", 100.0).thing("b", 250.0).thing("c", 500.0)
	mixed.done_at = {"b": 8.0}
	mixed.go(_row(), tps, 14.0, _rolling)
	t.eq(hz + "a finished one in between forgives a passed one", mixed.changes, ["a", "b", "c"])
	var gone := Ride.new().thing("skipped", 100.0).thing("lost", 250.0).thing("gone", 400.0)
	gone.done_at = {"lost": 6.0, "gone": 10.0}
	gone.clings = T.plant_active("--plant-holds-what-is-gone")
	gone.go(_row(), tps, 11.0, _rolling)
	t.eq(hz + "a job that is skipped, lost or gone hands the lamp on", gone.changes, ["skipped", "lost", "gone", ""])
	var prize := Ride.new().thing("a", 100.0).thing("b", 250.0)
	prize.won_at = {"a": 2.0}
	prize.done_at = {"a": 4.0}
	prize.go(_row(), tps, 5.0, func(now: float) -> float: return minf(_rolling(now), 95.0))
	t.eq(hz + "a job is done when its prize is taken, not when it is won", [prize.changes, prize.times.back() >= 3.95], [["a", "b"], true])
	var left := Ride.new().thing("a", 100.0).thing("b", 250.0)
	left.won_at = {"a": 2.0}
	left.go(_row(), tps, 6.5, _rolling)
	t.eq(hz + "a prize left lying is passed like anything else", left.changes, ["a", "b"])
	var fought := Ride.new().thing("a", 100.0).thing("b", 300.0)
	fought.done_at = {"a": 2.0}
	fought.fight = Vector2(1.5, 5.0) if not T.plant_active("--plant-takes-in-a-fight") else Vector2(INF, INF)
	fought.go(_row(), tps, 6.0, _rolling)
	t.eq(hz + "nothing new while a fight runs", [fought.changes, fought.places.back() >= 5.0 * FAST - 0.01], [["a", "b"], true])


# A prize left from before the run was closed: the lamp leads there from wherever the ball starts, also back.
func _left_over(t, tps: int) -> void:
	var led := func(start: float, pace: float, seconds: float) -> Array:
		var choice := ParkFirst.new(_row())
		if not T.plant_active("--plant-forgets-the-prize"):
			choice.fetch(_left_prize(start), ROAD_M - start)
		for tick in int(seconds * tps):
			if choice.due(1.0 / tps):
				var along := start + pace * tick / tps
				choice.look({"at": Vector3(0.0, 0.0, along), "velocity": Vector3(0.0, 0.0, pace), "left": ROAD_M - along,
					"warden_m": ROAD_M - along, "fight": false}, [_left_prize(along)])
		return [choice.leading().get("key", ""), choice.is_over()]
	t.eq("%d Hz: a prize left from before leads, also from far beyond it" % tps, [led.call(0.0, 5.0, 4.0), led.call(500.0, -20.0, 10.0)], [["prize", false], ["prize", false]])
	t.eq("%d Hz: and is given up once the ball has rolled on without it" % tps, led.call(500.0, 28.0, 14.0), ["", true])


static func _left_prize(along: float) -> Dictionary:
	return {"key": "prize", "at": Vector3(0.0, 0.0, 200.0), "road": absf(along - 200.0), "left": ROAD_M - 200.0, "spent": true, "warden_m": ROAD_M - 200.0}


# The same ride changes the lamp within one look of the same place at every rate.
func _same_everywhere(t) -> void:
	var all := RATES.map(func(tps: int) -> Array:
		return Ride.new().thing("a", 100.0).thing("b", 250.0).go(_row(), tps, 14.0, _rolling).places)
	for other in all.slice(1):
		t.eq("every rate changes as often", other.size(), all[0].size())
		for i in mini(other.size(), all[0].size()):
			t.near("and at the same place", other[i], all[0][i], FAST * ParkFirst.LOOK_S + 0.01)
