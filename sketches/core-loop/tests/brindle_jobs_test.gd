# Brindle at his desk: he is up before the ball is there, greets once, and goes back to work
extends SceneTree

const Jobs := preload("res://src/core/brindle_jobs.gd")
const BallSense := preload("res://src/combat/ball_sense.gd")
const MomentRows := preload("res://src/core/moment_rows.gd")
const T := preload("res://tests/support/t.gd")

const LENGTHS := {"desk_rise": 1.2, "desk_salute": 1.3, "desk_after_free": 4.0, "desk_bill": 1.4, "desk_after_bill": 4.0}
const RATES := [60, 90, 120]
const MISS_M := 12.0

var _t := T.new("brindle_jobs_test")


func _init() -> void:
	for hz in RATES:
		_rolls_past(hz, 19.5, true)
		_rolls_past(hz, 44.0, true)
		_rolls_past(hz, 44.0, false)
	_stays_at_the_desk()
	_comes_back_early()
	_far_away_is_nothing()
	_speaks_of_known_moments()
	for hz in RATES:
		_weighs(hz, "heavier", "scale_write")
		_weighs(hz, "much_heavier", "scale_impressed")
		_weighs(hz, "", "scale_missed")
		_carries_coal(hz)
		for speed in [20.0, 33.0, 44.0]:
			_waves_ahead(hz, speed)
	_puts_nothing_down_twice()
	for hz in RATES:
		_covers_his_book(hz)
	_a_fight_has_no_flicker()
	quit(_t.verdict())


# A straight roll past the desk. Returns [seconds before the pass, move] for every move he starts.
func _roll(hz: int, speed: float, hooked: bool, miss := MISS_M, seconds := 14.0) -> Array:
	var mind := Jobs.Mind.new(Jobs.JOBS.desk["hooked" if hooked else "singed"], LENGTHS)
	var out := []
	var start := speed * 5.0
	for i in int(seconds * hz):
		var t := float(i) / hz
		var at := Vector3(miss, 1.0, start - speed * t)
		var near := BallSense.sense(at, Vector3(0, 0, -speed), 0.0, Vector3.ZERO, 0.0, Jobs.SEES_S)
		var move := mind.step(1.0 / hz, near.seconds, near.gap, Vector2(at.x, at.z).length())
		if move != "":
			out.append([5.0 - t, move])
	return out


func _rolls_past(hz: int, speed: float, hooked: bool) -> void:
	var what := "%d Hz, %.0f m/s, %s" % [hz, speed, "hooked" if hooked else "singed"]
	var moves := _roll(hz, speed, hooked)
	var names := moves.map(func(m): return m[1])
	var expected := ["desk_rise", "desk_offer", "desk_salute", "desk_after_free", "desk_work"] if hooked else ["desk_bill", "desk_bill_hold", "desk_after_bill", "desk_work"]
	var once := []
	for m in names:
		if not once.has(m):
			once.append(m)
	_t.eq("he does everything in its order, " + what, once, expected)
	_t.eq("he greets once, " + what, names.count("desk_salute"), 1 if hooked else 0)
	_t.check("the strip or the bill is out half a second before you pass, " + what, moves[1][0] >= 0.5, "%.2f s" % moves[1][0])


func _stays_at_the_desk() -> void:
	var mind := Jobs.Mind.new(Jobs.JOBS.desk.hooked, LENGTHS)
	var greeted := 0
	for i in 90 * 20:
		if mind.step(1.0 / 90.0, 0.0, 3.0, 4.0) == "desk_salute":
			greeted += 1
	_t.eq("a ball that stops at the desk is served all the while", mind.state, "hold")
	_t.eq("and saluted once", greeted, 1)


func _comes_back_early() -> void:
	var mind := Jobs.Mind.new(Jobs.JOBS.desk.hooked, LENGTHS)
	for i in 200:
		mind.step(1.0 / 90.0, 0.0, 3.0, 4.0)
	for i in 200:
		mind.step(1.0 / 90.0, 0.0, 60.0, 60.0)
	_t.eq("he is busy with the strip nobody took", mind.state, "after")
	_t.eq("whoever comes back is served again at once", mind.step(1.0 / 90.0, 1.5, 4.0, 40.0), "desk_rise")


func _far_away_is_nothing() -> void:
	_t.eq("a ball that goes by far off leaves him at work", _roll(90, 30.0, true, 60.0), [])


# Past the scales at 33 m/s, over the plate when found says something and beside it when not.
func _weighs(hz: int, found: String, last_move: String) -> void:
	var lengths := {"scale_rise": 0.7, "scale_look": 2.2, "scale_write": 3.4, "scale_impressed": 3.8, "scale_missed": 2.4}
	var mind := Jobs.Mind.new(Jobs.JOBS.scales.hooked, lengths)
	var names := []
	var eyes := []
	for i in 14 * hz:
		var t := float(i) / hz
		var at := Vector3(7.3, 1.0, 165.0 - 33.0 * t)
		var near := BallSense.sense(at, Vector3(0, 0, -33.0), 0.0, Vector3.ZERO, 0.0, Jobs.SEES_S)
		var move := mind.step(1.0 / hz, near.seconds, near.gap, Vector2(at.x, at.z).length())
		if found != "" and i == 5 * hz:
			move = mind.weighed(found)
		if move != "" and not names.has(move):
			names.append(move)
		if mind.state == "look" and (eyes.is_empty() or eyes[-1] != mind.attention()):
			eyes.append(mind.attention())
	var what := "%d Hz, %s" % [hz, found if found != "" else "beside the plate"]
	_t.eq("his moves at the scales, " + what, names, ["scale_rise", "scale_watch"] + (["scale_look"] if found != "" else []) + [last_move, "scale_work"])
	_t.eq("he looks at the arm, at you, at the arm, " + what, eyes, [0.0, 1.0, 0.0] if found != "" else [])


# He walks to and fro, stops for whoever comes, and goes on where he was.
func _carries_coal(hz: int) -> void:
	var kilns := Jobs.row("park_kilns")
	var a: Vector2 = kilns.at
	var walk := Jobs.Walk.new(a, kilns.walks_to, kilns.looks_at)
	var dt := 1.0 / hz
	var far := 0.0
	var fastest := 0.0
	var home := 0
	var second_ago := a
	for i in 60 * hz:
		if i % hz == 0:
			fastest = maxf(fastest, second_ago.distance_to(walk.at))
			second_ago = walk.at
		var before := walk.at
		walk.step(dt, "work")
		far = maxf(far, walk.at.distance_to(a))
		if walk.at.is_equal_approx(a) and not before.is_equal_approx(a):
			home += 1
	_t.near("he goes the whole way and no further, %d Hz" % hz, far, 5.0, 0.01)
	_t.check("never faster than his feet, %d Hz" % hz, fastest <= Jobs.Walk.MPS + 0.005, "%.3f m/s" % fastest)
	_t.eq("two rounds and a half in a minute, %d Hz" % hz, home, 2)
	var greets := Jobs.Walk.toward(kilns.looks_at - a)
	walk.yaw = greets + PI * 0.98
	var stood := walk.at
	for i in int(0.45 * hz):
		walk.step(dt, "rise")
	_t.near("he faces you before he bends down, %d Hz" % hz, angle_difference(walk.yaw, greets), 0.0, 0.001)
	for state in ["hold", "after"]:
		for i in hz:
			walk.step(dt, state)
	_t.check("and stays where the bucket stands, %d Hz" % hz, walk.at == stood and is_zero_approx(angle_difference(walk.yaw, greets)))


# The bucket is down and he waves while the ball still has him in front of it, not beside it.
func _waves_ahead(hz: int, speed: float) -> void:
	var mind := Jobs.Mind.new(Jobs.JOBS.coal.hooked, {"coal_down": 1.5, "coal_up": 2.6})
	var kilns := Jobs.row("park_kilns")
	var place := Vector3(kilns.at.x, 0.0, kilns.at.y)
	var waves := 0.0
	for i in 8 * hz:
		var before := 6.0 - float(i) / hz
		var at := Vector3(0.0, 1.0, place.z - speed * before)
		var near := BallSense.sense(at, Vector3(0, 0, speed), 0.0, place, 0.0, mind.sees_s)
		if mind.step(1.0 / hz, near.seconds, near.gap, Vector2(at.x - place.x, at.z - place.z).length()) == "coal_wave":
			waves = before
	_t.check("he waves two seconds before you are there, %d Hz, %.0f m/s" % [hz, speed], waves >= 2.0, "%.2f s" % waves)


# Whoever comes back while the bucket stands on the ground is waved at again. Once he has it in his paws he finishes lifting it.
func _puts_nothing_down_twice() -> void:
	for back in [[1.0, ["coal_wave"]], [1.6, ["coal_walk", "coal_down"]]]:
		var mind := Jobs.Mind.new(Jobs.JOBS.coal.hooked, {"coal_down": 1.5, "coal_up": 2.6})
		for i in 270:
			mind.step(1.0 / 90.0, 0.0, 3.0, 4.0)
		while mind.state != "after":
			mind.step(1.0 / 90.0, 0.0, 60.0, 60.0)
		for i in int(back[0] * 90):
			mind.step(1.0 / 90.0, 0.0, 60.0, 60.0)
		var moves := []
		for i in 180:
			var move := mind.step(1.0 / 90.0, 0.0, 3.0, 4.0)
			if move != "":
				moves.append(move)
		_t.eq("back %.1f s after you left" % back[0], moves.slice(0, back[1].size()), back[1])


# A fight beside the desk: he covers the book, lets the ball roll by, and still takes the weight when it rolls over the plate.
func _covers_his_book(hz: int) -> void:
	var lengths := {"scale_rise": 0.7, "scale_shield": 1.6, "scale_guard": 4.0, "scale_ease": 2.0, "scale_look": 2.2, "scale_write": 3.4}
	var mind := Jobs.Mind.new(Jobs.JOBS.scales.hooked, lengths)
	var moves := []
	var peers := 0
	var saw := 0.0
	for i in 24 * hz:
		var t := float(i) / hz
		var move := mind.step(1.0 / hz, 1.0 if t > 1.0 and t < 9.0 else 0.0, 9.0, 12.0 if t < 9.0 else 60.0, t > 2.0 and t < 20.0)
		if i == 11 * hz:
			move = mind.weighed("heavier")
		if move != "":
			moves.append(move)
		if mind.state == "guard" and mind.attention() > saw:
			peers += 1
		saw = mind.attention()
	_t.eq("a fight comes first, then the weight, then the fight again, %d Hz" % hz, moves,
		["scale_rise", "scale_watch", "scale_shield", "scale_guard", "scale_look", "scale_write", "scale_work", "scale_shield", "scale_guard", "scale_ease", "scale_work"])
	_t.eq("he peers at them once every four seconds, %d Hz" % hz, peers, 2)
	var desk := Jobs.Mind.new(Jobs.JOBS.desk.hooked, LENGTHS)
	_t.eq("nobody else has a book to cover, %d Hz" % hz, desk.step(1.0 / hz, 0.0, 60.0, 60.0, true), "")


func _a_fight_has_no_flicker() -> void:
	var fight := Jobs.Fight.new()
	var turns := 0
	var was := false
	for i in 90 * 10:
		if fight.step(1.0 / 90.0, 20.0 + 5.0 * sin(i * 0.4)) != was:
			was = not was
			turns += 1
	_t.eq("somebody at the edge starts it once", turns, 1)
	for i in 90:
		fight.step(1.0 / 90.0, INF)
	_t.check("a second of quiet is not the end", fight.on)
	for i in 100:
		fight.step(1.0 / 90.0, INF)
	_t.check("two are", not fight.on)


func _speaks_of_known_moments() -> void:
	_t.eq("what you did for him counts once a stage", [Jobs.moments(true), Jobs.moments(false)], [["gave_away", "quiet_long"], ["quiet_long"]])
	for moment in Jobs.moments(true):
		_t.check("%s has a row" % moment, MomentRows.ROWS.has(moment))
