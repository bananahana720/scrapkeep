extends RefCounted

# The Pit hoist's arithmetic with no scene: the skip and the cage move against each other, weight and speed both
# count, a guarded skip barely gives, the machine walks its phases, and every tick rate gives the same fight.

const Hoist := preload("res://src/combat/pit_hoist.gd")
const Look := preload("res://src/combat/pit_hoist_look.gd")

const RATES := [60, 90, 120]
const HEFT := 3.0
const SLAM := 46.0


func run(t) -> void:
	_opposite(t)
	_change_skips(t)
	_weight_and_speed(t)
	_guarded(t)
	_adds_up(t)
	_phases(t)
	_nudge(t)
	_window(t)
	_rates(t)
	_sign(t)


func _run(hoist: Hoist, seconds: float, hz := 90) -> Array:
	var seen := []
	for i in roundi(seconds * hz):
		hoist.step(1.0 / hz)
		for event: Dictionary in hoist.drain():
			seen.append([event["kind"], (i + 1.0) / hz])
	return seen


func _peak(punch: float, heft: float, guarded := false) -> float:
	var hoist := Hoist.new(2)
	hoist.strike(0, punch, heft, guarded)
	var top := 0.0
	for i in 180:
		hoist.step(1.0 / 90.0)
		top = maxf(top, hoist.height)
	return top


func _opposite(t) -> void:
	var hoist := Hoist.new(2)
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
		var hoist := Hoist.new(2)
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
	var hoist := Hoist.new(2)
	var blows := 0
	while not hoist.is_open() and blows < 9:
		hoist.strike(0, 22.0, HEFT)
		blows += 1
		_run(hoist, 0.8)
	t.check("softer blows in a row add up to level", hoist.is_open() and blows in [2, 3, 4], "%d blows" % blows)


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
	t.eq("the last timber drops it", hoist.hit_prop(6.0, HEFT), true)
	var fell := _run(hoist, 4.0).map(func(e): return e[0])
	t.eq("it falls through the deck to the bottom", [fell.slice(-2), hoist.settled(), hoist.height], [[Hoist.THROUGH, Hoist.BOTTOM], true, Hoist.DEEP])
	var fast := Hoist.new(2)
	fast.lose_chunk(1)
	_run(fast, 3.0)
	t.eq("one fast hit takes the whole prop", fast.hit_prop(24.0, HEFT), true)


func _nudge(t) -> void:
	var hoist := Hoist.new(2)
	var seen := _run(hoist, Hoist.IDLE_SECONDS + 1.0)
	t.eq("after twenty quiet seconds it moves by itself, once", seen.map(func(e): return e[0]), [Hoist.NUDGED])
	t.check("and the player sees it rise", hoist.height > 2.0, "%.2f m" % hoist.height)


# The window's clock waits for the ball to move, three seconds after the blow at most.
func _window(t) -> void:
	for hz: int in RATES:
		var still := Hoist.new(2)
		still.strike(0, SLAM, HEFT)
		var seen := _run(still, 12.0, hz)
		var away := Hoist.new(2)
		away.strike(0, SLAM, HEFT)
		var opened := _run(away, 1.5, hz)
		var open: float = away.open_left
		away.release()
		var after := _run(away, 9.0, hz)
		var sank := float(seen.filter(func(e): return e[0] == Hoist.SANK)[0][1])
		var released := float(after.filter(func(e): return e[0] == Hoist.SANK)[0][1])
		t.check("a ball that has not moved gets the whole window three seconds after the blow, at %d Hz" % hz,
			absf(sank - (Hoist.HOLD_MOST + open)) <= 0.05, "shut %.3f s after the blow, window %.2f s" % [sank, open])
		t.check("a moving ball starts the window at once, at %d Hz" % hz,
			opened.any(func(e): return e[0] == Hoist.ARRIVED) and absf(released - open) <= 0.05, "shut %.3f s after release" % released)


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
