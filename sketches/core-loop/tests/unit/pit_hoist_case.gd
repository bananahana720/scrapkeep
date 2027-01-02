extends RefCounted

# The Pit hoist's arithmetic with no scene: the skip and the cage move against each other, weight and speed both
# count, a guarded skip barely gives, the machine walks its phases, and every tick rate gives the same fight.

const T := preload("res://tests/support/t.gd")
const Hoist := preload("res://src/combat/pit_hoist.gd")
const Look := preload("res://src/combat/pit_hoist_look.gd")
const Mark := preload("res://src/combat/pit_mark.gd")
const Perch := preload("res://src/combat/skip_perch.gd")

const RATES := [60, 90, 120]
const HEFT := 3.0
const SLAM := 46.0
const WIDEST_STONE := 1.75
const STEPS := 100


func run(t) -> void:
	_opposite(t)
	_change_skips(t)
	_weight_and_speed(t)
	_guarded(t)
	_adds_up(t)
	_phases(t)
	_nudge(t)
	_window(t)
	_first_window(t)
	_answers(t)
	_mark_stays(t)
	_flies_round(t)
	_rates(t)
	_sign(t)
	_far_stones(t)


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
	_run(hoist, 1.0)
	t.check("and it hangs a step lower for each", absf(hoist.height - (Hoist.HUNG - 2.0 * Hoist.SETTLE)) < 0.01 and hoist.hanging(), "%.2f m" % hoist.height)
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


# One ball's way in and out, and what the mark stands on at each step.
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


func _mark_stays(t) -> void:
	for hz: int in RATES:
		# In up the first ramp, thrown off the hollow to the side, over the shaft and well away.
		var in_and_out := _marked(hz, [[Vector3(0, 0, -130), 2.0], [Vector3(4, 0, -62), 1.0], [Vector3(14, 0, -42), 1.0], [Vector3(6, 0, -10), 1.0],
			[Vector3(0, 0, 30), 1.0], [Vector3(0, 0, 60), 4.0], [Vector3(0, 0, 64), 0.0]])
		var taken := in_and_out.filter(func(row): return row[1] >= 0)
		t.check("the mark is taken on the way in, never leaves that skip and lets go only when the ball has gone, at %d Hz" % hz,
			taken.size() > 0 and taken.all(func(row): return row[1] == 0) and absf(taken[0][0] - 1.0) < 0.35
			and in_and_out[-1][1] == -1 and taken[-1][0] - taken[0][0] > 5.0, "held %.2f to %.2f s" % [taken[0][0], taken[-1][0]] if not taken.is_empty() else "never")
		# Out past the edge for less than half a second and back, but not so near that it would be taken anew.
		var brief := _marked(hz, [[Vector3(0, 0, -120), 1.0], [Vector3(0, 0, -80), 1.0], [Vector3(0, 0, -135), 0.5], [Vector3(0, 0, -112), 0.0]])
		t.eq("a ball gone for a moment keeps its mark, at %d Hz" % hz, brief[-1][1], 0)
		# The crew comes back onto the skip while the ball is on its ramp.
		var crew := _marked(hz, [[Vector3(0, 0, -90), 1.0], [Vector3(0, 0, -60), 1.0], [Vector3(0, 0, -44), 0.0]], func(clock): return [clock < 1.2, true])
		t.eq("and a crew landing on the skip does not take the mark off a ball on its ramp, at %d Hz" % hz, crew[-1][1], 0)
	var mark := Mark.new()
	var outs: Array[Vector3] = [Vector3.FORWARD, Vector3.RIGHT]
	var marks: Array[Vector3] = [Vector3.FORWARD * 40.0, Vector3.RIGHT * 40.0]
	var open: Array[bool] = [true, true]
	mark.step(0.01, Vector3(0, 0, -60), Vector3(0, 0, 20), marks, outs, open)
	mark.struck(0)
	mark.step(0.5, Vector3(0, 0, -20), Vector3(0, 0, 20), marks, outs, open)
	var while_answered := mark.held
	mark.step(1.0, Vector3(0, 0, 5), Vector3(0, 0, 20), marks, outs, open)
	t.eq("a struck skip keeps the mark while it answers and then lets go", [while_answered, mark.held], [0, -1])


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


func _far_stones(t: T) -> void:
	for turn in Look.STONES.size():
		var mesh := Look.stone(turn)
		var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var levels: Array = RenderingServer.mesh_get_surface(mesh.get_rid(), 0).get("lods", [])
		var _ok1 := t.eq("stone %d has its far shapes" % turn, levels.size(), Look.FAR_STONES.size())
		for splits: int in Look.FAR_STONES:
			var allowed: float = Look.FAR_STONES[splits]
			var name := "stone %d split %d times" % [turn, splits]
			var found := levels.filter(func(level: Dictionary) -> bool: return is_equal_approx(level["edge_length"], allowed))
			if found.size() != 1:
				var _ok2 := t.check(name + " is there", false, "%d levels at %.2f m" % [found.size(), allowed])
				continue
			var far := _corners(points, found[0]["index_data"])
			var most := 8 * int(pow(4, splits))
			var _ok3 := t.check(name + " has few triangles", far.size() >= 12 and far.size() <= most * 3, "%d corners of %d at most" % [far.size(), most * 3])
			var _ok4 := t.check(name + " is closed and faces outward", _open_edges(far) == 0 and _volume(far) > 0.0, "%d edges do not meet, volume %.2f" % [_open_edges(far), _volume(far)])
			var off := _outline_gap(points, far) * WIDEST_STONE
			var _ok5 := t.check(name + " keeps its outline", off <= allowed, "%.3f m off, %.2f m allowed" % [off, allowed])


func _corners(points: PackedVector3Array, indices: PackedByteArray) -> PackedVector3Array:
	var wide := 2 if points.size() <= 65536 else 4
	var out := PackedVector3Array()
	for at in range(0, indices.size(), wide):
		out.append_array([points[indices.decode_u16(at) if wide == 2 else indices.decode_u32(at)]])
	return out


# In a closed shape wound one way, every edge is walked as often there as back.
func _open_edges(faces: PackedVector3Array) -> int:
	var walked := {}
	for i in faces.size():
		var from := faces[i]
		var to := faces[i + 1 if i % 3 < 2 else i - 2]
		walked[[from, to]] = walked.get([from, to], 0) + 1
		walked[[to, from]] = walked.get([to, from], 0) - 1
	return walked.values().filter(func(left: int) -> bool: return left > 0).size()


# Above zero when the faces run clockwise seen from outside.
func _volume(faces: PackedVector3Array) -> float:
	var sum := 0.0
	for i in range(0, faces.size(), 3):
		sum -= faces[i].dot(faces[i + 1].cross(faces[i + 2])) / 6.0
	return sum


# How far the stone reaches past its far shape in the worst direction. Each corner walks its nearest point in the far
# shape closer. What a direction shows on the way is never more than the truth.
func _outline_gap(stone: PackedVector3Array, far: PackedVector3Array) -> float:
	var ends := _once(far)
	var worst := 0.0
	for corner in _once(stone):
		var at := ends[0]
		for i in STEPS:
			var way := corner - at
			if way.length() <= worst:
				break
			var most := _outermost(ends, way)
			worst = maxf(worst, (corner - most).dot(way.normalized()))
			var along := most - at
			if along.is_zero_approx():
				break
			at += along * clampf(way.dot(along) / along.length_squared(), 0.0, 1.0)
	return worst


func _once(points: PackedVector3Array) -> PackedVector3Array:
	var found := {}
	for point in points:
		found[point] = true
	return PackedVector3Array(found.keys())


func _outermost(points: PackedVector3Array, way: Vector3) -> Vector3:
	var best := points[0]
	for point in points:
		if point.dot(way) > best.dot(way):
			best = point
	return best
