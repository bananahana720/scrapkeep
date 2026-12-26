extends RefCounted

# The Pit hoist's arithmetic with no scene: the skip and the cage move against each other, weight and speed both
# count, a guarded skip barely gives, the machine walks its phases, and every tick rate gives the same fight.

const Hoist := preload("res://src/combat/pit_hoist.gd")
const Look := preload("res://src/combat/pit_hoist_look.gd")
const Mark := preload("res://src/combat/pit_mark.gd")
const Perch := preload("res://src/combat/skip_perch.gd")

const RATES := [60, 90, 120]
const HEFT := 3.0
const SLAM := 46.0


func run(t) -> void:
	_opposite(t)
	_change_skips(t)
	_weight_and_speed(t)
	_guarded(t)
	_adds_up(t)
	_only_stirs(t)
	_phases(t)
	_nudge(t)
	_window(t)
	_first_window(t)
	_answers(t)
	_mark_stays(t)
	_mark_goes_over(t)
	_flies_round(t)
	_rates(t)
	_sign(t)


func _run(hoist: Hoist, seconds: float, hz := 90) -> Array:
	var seen := []
	for i in roundi(seconds * hz):
		hoist.step(1.0 / hz)
		for event: Dictionary in hoist.drain():
			seen.append([event["kind"], (i + 1.0) / hz])
	return seen


# After the first piece, when every touch lifts the cage by what it is worth.
func _swarmed() -> Hoist:
	var hoist := Hoist.new(2)
	hoist.lose_chunk(3)
	return hoist


func _peak(punch: float, heft: float, guarded := false) -> float:
	var hoist := _swarmed()
	hoist.strike(0, punch, heft, guarded)
	var top := 0.0
	for i in 180:
		hoist.step(1.0 / 90.0)
		top = maxf(top, hoist.height)
	return top


func _opposite(t) -> void:
	var hoist := _swarmed()
	hoist.strike(0, SLAM * 0.6, HEFT)
	var wrong := 0
	var moved := 0
	for i in 500:
		var cage := hoist.height
		var skip := hoist.drops[0]
		hoist.step(1.0 / 90.0)
		var up := hoist.height - cage
		var down := hoist.drops[0] - skip
		if absf(up) > 0.0001:
			moved += 1
			wrong += int(signf(up) != signf(down) or absf(down / up - Hoist.SKIP_DROP / Hoist.LEVEL) > 0.001)
	t.check("the struck skip pays out exactly as the cage rises, and winds in as it sinks", wrong == 0 and moved > 60, "%d of %d ticks wrong" % [wrong, moved])
	t.eq("the other skip stays up", hoist.drops[1], 0.0)


# A partial lift can still be hanging when the other skip takes the rope.
func _change_skips(t) -> void:
	for hz: int in RATES:
		var hoist := _swarmed()
		hoist.strike(0, 22.0, HEFT)
		_run(hoist, 0.8, hz)
		hoist.strike(1, SLAM, HEFT)
		var fastest := 0.0
		for tick in hz:
			var before := hoist.drops[1]
			hoist.step(1.0 / hz)
			fastest = maxf(fastest, absf(hoist.drops[1] - before) * hz)
		t.check("the second skip takes the load without jumping at %d Hz" % hz,
			fastest <= 15.001 and hoist.drops[1] == Hoist.SKIP_DROP and hoist.is_open(), "%.2f m/s" % fastest)


func _weight_and_speed(t) -> void:
	t.check("a heavier ball throws the cage higher", _peak(20.0, 5.0) > _peak(20.0, 1.5) + 0.5, "%.2f m against %.2f m" % [_peak(20.0, 5.0), _peak(20.0, 1.5)])
	t.check("a faster ball throws the cage higher", _peak(24.0, HEFT) > _peak(16.0, HEFT) + 0.5, "%.2f m against %.2f m" % [_peak(24.0, HEFT), _peak(16.0, HEFT)])
	var tap := _peak(8.0, HEFT)
	t.check("a light tap shows the link and no more", tap > 0.15 and tap < 1.5, "%.2f m" % tap)
	t.eq("one slam brings the Warden level", _peak(SLAM, HEFT), Hoist.LEVEL)


func _guarded(t) -> void:
	t.check("a skip with a crew on it barely gives", _peak(SLAM, HEFT, true) < 0.8, "%.2f m" % _peak(SLAM, HEFT, true))


func _adds_up(t) -> void:
	var hoist := _swarmed()
	var blows := 0
	while not hoist.is_open() and blows < 9:
		hoist.strike(0, 22.0, HEFT)
		blows += 1
		_run(hoist, 0.8)
	t.check("softer blows in a row add up to level", hoist.is_open() and blows in [2, 3, 4], "%d blows" % blows)


# Before the first piece a lid that hangs half way up would be taken for the opening: a touch only stirs it, however
# many there are in a row, and a slam right after one still opens it.
func _only_stirs(t) -> void:
	for hz: int in RATES:
		var hoist := Hoist.new(2)
		var top := 0.0
		for blow in 12:
			hoist.strike(blow % 2, 22.0, HEFT)
			for i in roundi(0.4 * hz):
				hoist.step(1.0 / hz)
				top = maxf(top, hoist.height)
		t.check("rolling over the first skip stirs the cage and no more, at %d Hz" % hz, top > 0.3 and top <= Hoist.STIR + 0.05 and not hoist.is_open(), "%.2f m" % top)
		hoist.strike(0, 22.0, HEFT)
		hoist.raise(hoist.slam_speed())
		t.check("a slam that begins with a touch is on its way to level, at %d Hz" % hz, hoist.coming())
		_run(hoist, 1.5, hz)
		t.check("and opens it, at %d Hz" % hz, hoist.is_open())


func _phases(t) -> void:
	var hoist := Hoist.new(2)
	t.eq("a new hoist waits for a slam", hoist.phase, Hoist.Phase.SKIP)
	hoist.lose_chunk(3)
	t.eq("the first piece brings the swarm", hoist.phase, Hoist.Phase.SWARM)
	hoist.lose_chunk(2)
	hoist.strike(0, SLAM, HEFT)
	_run(hoist, 1.0)
	hoist.lose_chunk(1)
	var hung := _run(hoist, 3.0)
	t.eq("the third piece snaps the rope and it hangs", [hung.map(func(e): return e[0]), hoist.height, hoist.hanging()], [[Hoist.SNAPPED, Hoist.HANGS], Hoist.HUNG, true])
	t.eq("a slam moves nothing once the rope is gone", hoist.strike(0, SLAM, HEFT), 0.0)
	t.eq("slow hits knock one timber out at a time", [hoist.hit_prop(6.0, HEFT), hoist.hit_prop(6.0, HEFT), hoist.phase], [false, false, Hoist.Phase.PROP])
	_run(hoist, 1.0)
	t.check("and it hangs a step lower for each", absf(hoist.height - (Hoist.HUNG - 2.0 * Hoist.SETTLE)) < 0.01 and hoist.hanging(), "%.2f m" % hoist.height)
	t.eq("the last timber drops it", hoist.hit_prop(6.0, HEFT), true)
	var fell := _run(hoist, 4.0).map(func(e): return e[0])
	t.eq("it falls through the deck to the bottom", [fell.slice(-2), hoist.settled(), hoist.height], [[Hoist.THROUGH, Hoist.BOTTOM], true, Hoist.DEEP])
	var fast := Hoist.new(2)
	fast.lose_chunk(1)
	_run(fast, 3.0)
	t.eq("one fast hit takes the whole prop", fast.hit_prop(24.0, HEFT), true)
	var high := Hoist.new(2)
	high.from_above = true
	high.lose_chunk(1)
	_run(high, 3.0)
	t.eq("let down from above, three fast hits take three", range(3).map(func(_k: int) -> bool: return high.hit_prop(24.0, HEFT)), [false, false, true])


# It calls. Nothing but a ball moves the cage.
func _nudge(t) -> void:
	for hz: int in RATES:
		var hoist := Hoist.new(2)
		var seen := []
		var top := 0.0
		for i in roundi((2.0 * Hoist.IDLE_SECONDS + 1.0) * hz):
			hoist.step(1.0 / hz)
			top = maxf(top, hoist.height)
			seen.append_array(hoist.drain().map(func(e): return e["kind"]))
		t.eq("every twenty quiet seconds it calls, and the cage stays down, at %d Hz" % hz, [seen, top], [[Hoist.NUDGED, Hoist.NUDGED], 0.0])


# The window's clock waits for the ball to move, three seconds after the blow at most. The first piece is the longest.
func _window(t) -> void:
	for hz: int in RATES:
		var still := Hoist.new(2)
		still.strike(0, SLAM, HEFT)
		var seen := _run(still, 15.0, hz)
		var away := Hoist.new(2)
		away.strike(0, SLAM, HEFT)
		var opened := _run(away, 1.5, hz)
		var open: float = away.open_left
		away.release()
		var after := _run(away, 12.0, hz)
		var sank := float(seen.filter(func(e): return e[0] == Hoist.SANK)[0][1])
		var released := float(after.filter(func(e): return e[0] == Hoist.SANK)[0][1])
		t.check("a ball that has not moved gets the whole window three seconds after the blow, at %d Hz" % hz,
			absf(sank - (Hoist.HOLD_MOST + open)) <= 0.05, "shut %.3f s after the blow, window %.2f s" % [sank, open])
		t.check("a moving ball starts the window at once, at %d Hz" % hz,
			opened.any(func(e): return e[0] == Hoist.ARRIVED) and absf(released - open) <= 0.05, "shut %.3f s after release" % released)


# The first piece stays up for about nine seconds. Every later one as long as it always did.
func _first_window(t) -> void:
	for hz: int in RATES:
		var up := []
		for left in [4, 3, 2]:
			var hoist := Hoist.new(2)
			if left < 4:
				hoist.lose_chunk(left)
			hoist.strike(0, SLAM, HEFT)
			_run(hoist, 1.5, hz)
			hoist.release()
			var opened := hoist.is_open()
			var sank := _run(hoist, 12.0, hz).filter(func(e): return e[0] == Hoist.SANK)
			up.append(float(sank[0][1]) if opened and not sank.is_empty() else -1.0)
		t.check("the first piece stays up about nine seconds and later ones no longer than before, at %d Hz" % hz,
			absf(up[0] - 9.0) <= 0.05 and up[1] >= Hoist.OPEN_SECONDS - 0.05 and up[1] <= Hoist.OPEN_MAX + 0.05
			and absf(up[2] - up[1]) <= 0.001, "up for %s s" % str(up))


func _answers(t) -> void:
	var told := func(punch: float, guard: bool, at_least: float) -> String:
		var hoist := Hoist.new(2)
		hoist.strike(0, punch, HEFT, guard, at_least)
		return hoist.drain()[0]["answer"]
	t.eq("a pass that brings the cage level counts, a soft one is weak, a guarded one is nothing and a slam always counts",
		[told.call(SLAM, false, 0.0), told.call(8.0, false, 0.0), told.call(SLAM, true, 0.0), told.call(0.0, false, 6.0)],
		[Hoist.COUNTED, Hoist.WEAK, Hoist.NOTHING, Hoist.COUNTED])
	var wrong := []
	for punch in range(2, 60, 2):
		var hoist := Hoist.new(2)
		hoist.strike(0, punch, HEFT)
		var event: Dictionary = hoist.drain()[0]
		var top := 0.0
		for i in 180:
			hoist.step(1.0 / 90.0)
			top = maxf(top, hoist.height)
		if (event["answer"] == Hoist.COUNTED) != (top >= Hoist.LEVEL) or (top < Hoist.LEVEL and absf(event["reach"] * Hoist.LEVEL - top) > 0.05):
			wrong.append(punch)
	t.eq("the answer given at the blow is what the cage then does", wrong, [])


# One ball's way, and what the mark stands on at each step.
func _marked(hz: int, points: Array, open_at := Callable()) -> Array:
	var mark := Mark.new()
	var outs: Array[Vector3] = [Vector3.FORWARD, Vector3.RIGHT]
	var marks: Array[Vector3] = [Vector3.FORWARD * 40.0, Vector3.RIGHT * 40.0]
	var seen := []
	var clock := 0.0
	for k in points.size() - 1:
		var from: Vector3 = points[k][0]
		var to: Vector3 = points[k + 1][0]
		var seconds: float = points[k][1]
		for i in roundi(seconds * hz):
			var open: Array[bool] = [true, true]
			if open_at.is_valid():
				open.assign(open_at.call(clock))
			mark.step(1.0 / hz, from.lerp(to, (i + 1.0) / (seconds * hz)), (to - from) / seconds, marks, outs, open)
			clock += 1.0 / hz
			seen.append([clock, mark.held])
	return seen


# The ramps the mark stood on, one after the other.
static func _stands(seen: Array) -> Array:
	var out := []
	for row in seen:
		if out.is_empty() or out[-1] != row[1]:
			out.append(row[1])
	return out


func _mark_stays(t) -> void:
	# Each way of a ball and the ramps the mark may stand on. Ramp 0 runs out towards -z, ramp 1 towards +x.
	var ways := {
		"up the ramp, off its side, over the shaft": [[[Vector3(0, 0, -130), 2.0], [Vector3(4, 0, -62), 1.0], [Vector3(14, 0, -42), 1.0], [Vector3(6, 0, -10), 1.0], [Vector3(0, 0, 0), 0.0]], [0]],
		"a short turn towards the other ramp on the way": [[[Vector3(0, 0, -130), 1.5], [Vector3(0, 0, -90), 1.0], [Vector3(20, 0, -70), 1.0], [Vector3(0, 0, -55), 0.0]], [0]],
		"slid off to the other ramp's side, and back": [[[Vector3(0, 0, -90), 1.5], [Vector3(6, 0, -45), 1.0], [Vector3(24, 0, -30), 1.0], [Vector3(20, 0, -45), 1.0], [Vector3(0, 0, -60), 0.0]], [0]],
		"out past the edge for a moment and back": [[[Vector3(0, 0, -120), 1.0], [Vector3(0, 0, -80), 1.0], [Vector3(0, 0, -135), 0.5], [Vector3(0, 0, -112), 0.0]], [0]],
		"stopped on the way": [[[Vector3(0, 0, -110), 1.0], [Vector3(10, 0, -70), 6.0], [Vector3(10.1, 0, -70), 0.0]], [0]],
		"to and fro between both, heading for neither": [[[Vector3(50, 0, -62), 1.0], [Vector3(53, 0, -59), 1.0], [Vector3(50, 0, -62), 1.0], [Vector3(53, 0, -59), 1.0], [Vector3(50, 0, -62), 0.0]], [0]],
		"on to the other ramp, for good": [[[Vector3(0, 0, -110), 2.0], [Vector3(0, 0, -70), 1.0], [Vector3(60, 0, -60), 1.0], [Vector3(110, 0, -20), 1.5], [Vector3(80, 0, 0), 1.5], [Vector3(45, 0, 0), 0.0]], [0, 1]],
	}
	for hz: int in RATES:
		for way: String in ways:
			t.eq("the mark, a ball %s, at %d Hz" % [way, hz], _stands(_marked(hz, ways[way][0])), ways[way][1])
		var in_only: Array = [[Vector3(0, 0, -90), 1.0], [Vector3(0, 0, -60), 1.0], [Vector3(0, 0, -44), 0.0]]
		t.eq("a machine that lands on the ramp does not take the mark off a ball on its way there, at %d Hz" % hz,
			_stands(_marked(hz, in_only, func(clock): return [clock < 0.5, true])), [0])
		t.eq("a held ramp nobody goes for gives the mark to a free one, at %d Hz" % hz,
			_stands(_marked(hz, [[Vector3(-90, 0, -90), 2.0], [Vector3(-90, 0, -91), 0.0]], func(clock): return [clock < 0.5, true])), [0, 1])
	var mark := Mark.new()
	var outs: Array[Vector3] = [Vector3.FORWARD, Vector3.RIGHT]
	var marks: Array[Vector3] = [Vector3.FORWARD * 40.0, Vector3.RIGHT * 40.0]
	var open: Array[bool] = [true, true]
	mark.step(0.01, Vector3(0, 0, -60), Vector3(0, 0, 20), marks, outs, open)
	mark.struck(0)
	for i in 60:
		mark.step(0.05, Vector3(0, 0, 5), Vector3.ZERO, marks, outs, open)
	t.eq("a blow that was not enough leaves the mark where it is", mark.held, 0)


# From one place to the next the mark is seen to go, and then it is there.
func _mark_goes_over(t) -> void:
	for hz: int in RATES:
		var mark := Mark.new()
		var a := Vector3(0, 6, -40)
		var b := Vector3(0, 2, 0)
		mark.point_at("skip0", a, 1.0 / hz)
		var first := mark.at
		var widest := 0.0
		var before := mark.at
		for i in roundi(Mark.GLIDE_SECONDS * hz) + 2:
			mark.point_at("ram", b, 1.0 / hz)
			widest = maxf(widest, mark.at.distance_to(before))
			before = mark.at
		t.check("the mark goes over to the next place in one glide, at %d Hz" % hz,
			first == a and widest * hz < 2.0 * a.distance_to(b) / Mark.GLIDE_SECONDS and mark.at.is_equal_approx(b), "widest step %.2f m, ends %s" % [widest, mark.at])
		mark.lead_from(Vector3(9, 0, 9))
		var from := mark.at
		for i in roundi(Mark.GLIDE_SECONDS * hz) + 2:
			mark.point_at("ram", b, 1.0 / hz)
		t.check("a blow gone wide sends it from there back to its place, at %d Hz" % hz, from == Vector3(9, 0, 9) and mark.at.is_equal_approx(b))


# A small machine on its way back to its skip passes the ball at a distance, however the ball lies, and arrives.
func _flies_round(t) -> void:
	for hz: int in RATES:
		var nearest := INF
		var late := 0
		for aside in range(-7, 8):
			var at := Vector3.ZERO
			var home := Vector3(0.0, 0.0, 33.0)
			var ball := Vector3(aside, 0.0, 15.0)
			for i in 4 * hz:
				var to := Perch.way_round(at, home, ball)
				at = at.move_toward(to, 26.0 / hz)
				nearest = minf(nearest, at.distance_to(ball))
			late += int(at.distance_to(home) > 0.5)
		t.check("a small machine going home flies round the ball, at %d Hz" % hz, nearest >= 5.0 and late == 0, "nearest %.1f m, %d late" % [nearest, late])


func _rates(t) -> void:
	var logs := []
	for hz: int in RATES:
		var hoist := Hoist.new(2)
		var seen := []
		hoist.strike(1, SLAM * 0.5, HEFT)
		seen.append_array(_run(hoist, 1.0, hz))
		hoist.strike(1, SLAM, HEFT)
		seen.append_array(_run(hoist, 2.0, hz))
		hoist.lose_chunk(1)
		seen.append_array(_run(hoist, 3.0, hz))
		hoist.hit_prop(24.0, HEFT)
		seen.append_array(_run(hoist, 3.0, hz))
		logs.append(seen)
	for k in [0, 2]:
		var same: bool = logs[k].size() == logs[1].size()
		var worst := 0.0
		if same:
			for i in logs[k].size():
				same = same and logs[k][i][0] == logs[1][i][0]
				worst = maxf(worst, absf(logs[k][i][1] - logs[1][i][1]))
		t.check("%d Hz plays the same fight as 90 Hz" % RATES[k], same and logs[1].size() == 8 and worst <= 2.0 / 60.0, "%d events, worst %.3f s apart" % [logs[k].size(), worst])


func _sign(t) -> void:
	var paint := Look.ore_warning().surface_get_material(0) as BaseMaterial3D
	t.check("the sign over falling ore is gone right before the lens and whole across the yard",
		paint.distance_fade_mode != BaseMaterial3D.DISTANCE_FADE_DISABLED
		and paint.distance_fade_min_distance >= 4.0 and paint.distance_fade_max_distance <= 12.0,
		"%.1f to %.1f m" % [paint.distance_fade_min_distance, paint.distance_fade_max_distance])
