extends SceneTree

# The Flume's ride rules (trough.gd, trough_ride.gd) with made-up balls and no world.
# (a) the shape: 16 m across, walls over 8 m that curl in at the top, and a mouth twice as wide; in a bend the outside
#     wall stays so and the inside one drops to under 2 m, so the ball sees out;
# (b) the water pushes along the trough only: never up, never sideways, never against the ball, and not above its cap;
#     it starts close behind the ball, catches a slow one and never overtakes a fast one;
# (c) a stopped ball is caught, carried, and never held;
#     a ball rolling against it is lifted, never braked;
# (d) a span drops never within 20 m of the ball, at 60, 90 and 120 Hz, riding, stopped or fallen out. One span drops in
#     front of the ball, all others behind it, and above a fallen ball what lies ahead still stands;
# (e) reaching the end wins; going over the wall carries on below and can still win; leaving the canyon loses; and the
#     water still drains and the rest still falls;
# (f) with the trestle down the next ride runs along the hollow, and it can be won;
# (g) the shader draws the depth the rules use;
# (h) no working machine stands in the trough, where the camera would fly through it;
# (s) no water is drawn that is not there: none in a dry trough, none in the air where a span has come down, and the
#     broken edge pours just as long as water runs over it, also under a ball that has gone on below;
# (i) the flood is announced: its roar and spray grow as it nears, jets go over both rims in front of it, the span that
#     breaks groans first and pours afterwards, and a dry trough is still;
# (k) the bridge breaks in time to be seen, at 60, 90 and 120 Hz and from 14 to 34 m/s: its first leg goes over two seconds
#     before the ball is at the edge and while the bend still shows it, the deck sags two metres before the ball is on it, the water is over the edge first,
#     the far half is out of the way, and the near half tips up under the ball without a jolt and without a step;
# (n) once the bridge has broken under a rider who fell into the canyon, its near half comes down within four seconds of
#     his being 20 m clear of it, no water falls or hangs there any more, and it waits for a ball or a lens under it; over a rider still in the
#     trough it stands until he is past it and the water has gone by;
# (l) the lens behind a ball on the outside wall of a bend stays between the walls, riding, sagging and tipping, and
#     moves smoothly; looking across the trough, over the rim, or from the canyon floor it is left alone;
# (r) the flood soaks a ball where water is drawn and nowhere else: not on the rock beside it, not under the trough, not
#     through its wall, not over the surface, and not in the air where a span has come down, at 60, 90 and 120 Hz.
#     Nor does it push one there;
# (j) the last three spans are kept from the flood and come down one a call, never one the player is near.

const Trough := preload("res://src/world/trough.gd")
const TroughRide := preload("res://src/world/trough_ride.gd")
const TroughCourse := preload("res://src/world/trough_course.gd")
const TroughBridge := preload("res://src/world/trough_bridge.gd")
const TroughFlood := preload("res://src/presentation/trough_flood.gd")
const ParkSchema := preload("res://src/world/park/park_schema.gd")
const EventDirector := preload("res://src/world/event_director.gd")
const WorkMachines := preload("res://src/presentation/work_machines.gd")

const MACHINE_CLEAR_M := 8.0
const HELD := 3
# As fast as the deck may move up or down where the ball rolls on it.
const DECK_MPS := 3.0
# How fast a ball rolls back off a broken edge, and how far it is followed down.
const OVER_A_HOLE := Vector2(8.0, 3.0)

var t := preload("res://tests/support/t.gd").new("trough_ride_test")
var row := {}


func _initialize() -> void:
	var park: Dictionary = ParkSchema.read_file("res://src/world/park/park_flume.json").data
	row = TroughCourse.Trough.row_in(park, "trough_big")
	t.check("the flume carries the trough", not row.is_empty())
	var broken := park.duplicate(true)
	broken.trough_rows[0].stands_m = 10.0
	t.check("a span that starts inside the mouth is named", ParkSchema.validate(broken).any(func(e): return e.id == "trough_big"))
	_shape()
	_behind()
	_push()
	for hz in [60, 90, 120]:
		_spans(hz)
		_over_a_hole(hz)
	_ends()
	_again()
	_shader()
	_no_ghost_water()
	_bent_in_the_picture()
	_clear_of_machines()
	_announced()
	_held()
	_soaked()
	_lens()
	for hz in [60, 90, 120]:
		for speed: float in [14.0, 17.0, 24.0, 34.0]:
			_bridge(hz, speed)
		_near_half(hz)
	quit(t.verdict())


func _ride() -> TroughRide:
	return TroughRide.new(Trough.from_row(row))


func _at(ride: TroughRide, d: float, up := 1.0) -> Vector3:
	return ride.line().at(d) + Vector3.UP * up


func _shape() -> void:
	var trough := Trough.from_row(row)
	var straight := _leaning(trough, false)
	var ring := trough.ring(straight)
	var side := trough.line.side(straight)
	var across := ring[0].distance_to(ring[Trough.PROFILE])
	var widest := 0.0
	for p in ring:
		widest = maxf(widest, absf((p - trough.line.at(straight)).dot(side)) * 2.0)
	t.check("(a) 16 m across", absf(widest - 16.0) < 0.2, str(widest))
	t.check("(a) walls over 8 m that curl in", trough.wall_height() > 8.0 and across < widest - 1.0, "%.1f m, %.1f at the lip" % [trough.wall_height(), across])
	var bend := _leaning(trough, true)
	var walls := _walls(trough, bend)
	t.check("(a) in a bend the outside wall stands and the inside one is 1.5 to 2 m", walls.x > 8.0 and walls.y >= 1.5 and walls.y <= 2.0, "%.2f and %.2f m at %.0f" % [walls.x, walls.y, bend])
	var closed := row.duplicate(true)
	closed.low_wall_m = 8.0
	t.check("(a) a bend walled in on both sides is caught", _walls(Trough.from_row(closed), bend).y > 2.0)
	var last := trough.line.total - 8.0
	trough.line.locate(trough.line.at(last - 60.0))
	t.near("(a) a ball that jumps straight ahead is found where it is", trough.line.locate(trough.line.at(last)).x, last, 0.5)
	var worst := 0.0
	for d in range(1, floori(trough.line.total)):
		worst = maxf(worst, absf(trough.line.locate(trough.line.at(d)).x - d))
	t.near("(a) every metre of the floor is found where it was asked for, past the step down too", worst, 0.0, 0.05)
	t.check("(a) a mouth at least twice as wide", trough.half_width(trough.mouth_m) * 2.0 > 32.0)
	var open_m := trough.mouth_m + 20.0
	var ride := TroughRide.new(trough)
	var wing := trough.line.at(open_m) + trough.line.side(open_m) * (trough.half_width(open_m) + 1.0) + Vector3.UP
	t.check("(a) a ball in the mouth starts the ride, one beside a wing does not", ride.enters(_at(ride, open_m)) and not ride.enters(wing))
	var low := func(x: float, z: float) -> float: return trough.line.at(trough.mouth_m).y - 1.4 + 0.0 * (x + z)
	trough.seat_mouth(low)
	var edge := trough.ring(trough.mouth_m)
	var highest := -INF
	for p in edge:
		highest = maxf(highest, p.y - low.call(p.x, p.z))
	t.check("(a) the front edge lies in the ground, not a step above it", highest < 0.0, "%.2f m" % highest)


# The place on the spans that leans the most, or the least.
func _leaning(trough: Trough, most: bool) -> float:
	var best := trough.spans[0].x
	for d in range(ceili(trough.spans[0].x), floori(trough.line.total), 3):
		if (absf(trough.lean(d)) > absf(trough.lean(best))) == most:
			best = d
	return best


# x: how high the outside wall stands over the floor here, y: the inside one.
func _walls(trough: Trough, d: float) -> Vector2:
	var ring := trough.ring(d)
	var left := ring[0].y - trough.line.at(d).y
	var right := ring[Trough.PROFILE].y - trough.line.at(d).y
	return Vector2(right, left) if trough.lean(d) > 0.0 else Vector2(left, right)


# Behind a ball that rides at one speed all the way, let go the way the course does it.
func _behind() -> void:
	for speed: float in [14.0, 22.0, 34.0, 45.0]:
		var ride := _ride()
		var d := ride.trough.mouth_m + 8.0
		ride.comes_behind(_at(ride, d))
		ride.begin()
		t.near("(b) at %.0f m/s the water starts 50 m behind" % speed, d - ride.front, 50.0, 1.0)
		var near := INF
		var far := 0.0
		while d < 600.0:
			d += speed / 90.0
			ride.step(1.0 / 90.0, _at(ride, d), ride.line().tangent(d) * speed)
			near = minf(near, d - ride.front)
			far = maxf(far, d - ride.front)
		if speed < TroughRide.FRONT_MPS:
			t.check("(b) and catches up with a slow ball", near < 0.0, "%.0f m" % near)
		else:
			t.check("(b) and stays 40 to 60 m behind a fast one", near >= 40.0 and far <= 60.0, "%.0f to %.0f m" % [near, far])


func _push() -> void:
	var ride := _ride()
	ride.begin()
	ride.front = 400.0
	for back in [-10.0, 0.0, 6.0, 20.0, 80.0]:
		for speed in [0.0, 10.0, 26.0, 45.0]:
			var d: float = 400.0 - back
			var along := ride.line().tangent(d)
			var push := ride.push(_at(ride, d), along * speed)
			t.check("(b) %d m behind at %d m/s pushes along the trough only" % [back, speed],
				push.length() < 0.01 or push.normalized().dot(along) > 0.999, str(push))
			var against := EventDirector.never_brake(ride.push(_at(ride, d), -along * 10.0), -along * 10.0)
			t.check("(b) rolling the wrong way it never brakes", against.dot(-along) >= -0.01, str(against))
	var lifted := ride.push(_at(ride, 380.0), ride.line().tangent(380.0) * -10.0)
	t.check("(b) water that meets a ball rolling against it lifts it", lifted.y > 5.0 and Vector2(lifted.x, lifted.z).length() < 0.01, str(lifted))
	t.eq("(b) and lets go of one already on top of it", TroughRide.floats(-0.5, 0.0), 0.0)
	t.check("(b) and never throws it", TroughRide.floats(3.0, 9.0) < 1.0, str(TroughRide.floats(3.0, 9.0)))
	var beside := ride.trough.on_wall(405.0, ride.trough.lean(405.0) + deg_to_rad(40.0))
	var on := ride.trough.on_wall(405.0, ride.trough.lean(405.0))
	t.check("(b) at the front the fast water pushes at least five times harder than the water beside it",
		ride.push(on, Vector3.ZERO).length() > 5.0 * ride.push(beside, Vector3.ZERO).length(),
		"%.1f and %.1f" % [ride.push(on, Vector3.ZERO).length(), ride.push(beside, Vector3.ZERO).length()])
	t.eq("(b) no push over the cap", ride.push(_at(ride, 405.0), ride.line().tangent(405.0) * 41.0), Vector3.ZERO)
	t.eq("(b) no push well ahead of the water", ride.push(_at(ride, 420.0), Vector3.ZERO), Vector3.ZERO)
	t.check("(c) a stopped ball in the water is carried", ride.push(_at(ride, 350.0), Vector3.ZERO).length() > 5.0)


# A ball on rails: it rides at `speed`, may stop, and may fall out.
func _spans(hz: int) -> void:
	for plan in ["ride", "stop", "fall"]:
		var ride := _ride()
		ride.begin()
		var d := ride.trough.mouth_m + 60.0
		var nearest := INF
		var ahead := INF
		var order := []
		var out := false
		var seen_ahead := INF
		var fell_ahead := 0
		for tick in 120 * hz:
			var time := float(tick) / hz
			var speed := 0.0 if plan == "stop" and time > 8.0 and time < 14.0 else 27.0
			out = out or plan == "fall" and d > 480.0
			if not out:
				d = minf(d + speed / hz, ride.trough.line.total + 60.0)
			var over := d - ride.trough.line.total
			var ball := _at(ride, d) if not out else _below(ride, minf(d + maxf(time - 20.0, 0.0) * 12.0, ride.trough.line.total))
			if out:
				over = d + maxf(time - 20.0, 0.0) * 12.0 - ride.trough.line.total
			ball += ride.trough.line.tangent(ride.trough.line.total) * clampf(over, 0.0, 60.0)
			ride.step(1.0 / hz, ball, ride.trough.line.tangent(d) * speed)
			var dropped := ride.drop_span(1.0 / hz, ball)
			if dropped < 0:
				continue
			order.append(dropped)
			nearest = minf(nearest, ride.span_distance(dropped, ball))
			if not ride.finished() and ride.trough.spans[dropped].x > ride.trough.line.locate(ball).x:
				fell_ahead += 1
				seen_ahead = ride.trough.spans[dropped].x - ride.trough.line.locate(ball).x
			elif not out:
				ahead = minf(ahead, d - ride.trough.spans[dropped].y)
		t.check("(d) %s at %d Hz: every span drops but the held ones" % [plan, hz], order.size() == ride.trough.spans.size() - HELD and ride.standing() == 0 and ride.held_standing() == HELD, str(order))
		t.check("(d) %s at %d Hz: none within 20 m of the ball" % [plan, hz], nearest >= 20.0 and ahead >= 20.0, "%.1f m, %.1f behind" % [nearest, ahead])
		if plan == "fall":
			t.eq("(d) fall at %d Hz: nothing ahead of a ball below comes down" % hz, fell_ahead, 0)
		else:
			t.check("(d) %s at %d Hz: one span drops in front, 30 to 60 m ahead" % [plan, hz], fell_ahead == 1 and seen_ahead >= 30.0 and seen_ahead <= 60.0, "%d, %.1f m" % [fell_ahead, seen_ahead])


# Rides to the bridge at 24 m/s. All but "rides" fall off there. "back" and "aside" then roll away up the canyon or across it and
# stay, "waits" does so after ten seconds under the near half, and with "lens" only the lens stays there that long.
func _near_half(hz: int) -> void:
	for plan: String in ["back", "aside", "waits", "lens", "rides"]:
		var ride := _ride()
		var trough := ride.trough
		var half := trough.break_span - 1
		var near := trough.spans[half]
		var under := trough.ground_line.locate(trough.line.at(near.y)).x
		var foot := trough.ground_line.at(under) + Vector3.UP
		var way := trough.line.side(near.y)
		if ride.span_distance(half, foot + way * 45.0) < ride.span_distance(half, foot - way * 45.0):
			way = -way
		var d := near.x - 160.0
		ride.comes_behind(_at(ride, d))
		ride.begin()
		var time := 0.0
		var broke := INF
		var out_s := INF
		var clear_s := INF
		var fell_s := INF
		var down_s := INF
		var groaned_s := INF
		var least := INF
		var went_by := false
		var rolled := 0.0
		while time < 40.0 and fell_s == INF:
			time += 1.0 / hz
			if plan != "rides" and out_s == INF and broke != INF and d > near.y - 1.0:
				out_s = time
			var held := out_s != INF and time < out_s + 10.0
			var ball := foot
			if out_s == INF:
				d = minf(d + 24.0 / hz, trough.line.total)
				ball = trough.line.at(d) + Vector3.UP
			elif plan != "waits" or not held:
				rolled += 12.0 / hz
				ball = foot + way * minf(rolled, 45.0) if plan == "aside" else trough.ground_line.at(under - minf(rolled, 90.0)) + Vector3.UP
			var lens := foot + Vector3.UP * 3.0 if plan == "lens" and held else ball
			var soon: Array[Vector3] = [ball, lens]
			ride.step(1.0 / hz, ball, trough.line.tangent(d) * 24.0)
			var nearest := minf(ride.span_distance(half, ball), ride.span_distance(half, lens))
			if nearest < TroughRide.SPAN_CLEAR_M:
				clear_s = INF
			elif clear_s == INF:
				clear_s = time
			if ride.on_ground_line and down_s == INF:
				down_s = time
			var dropped := ride.drop_span(1.0 / hz, ball, soon)
			if ride.near_groans_s == 0.0:
				groaned_s = time
			if dropped == trough.break_span:
				broke = time
			elif dropped == half:
				fell_s = time
				least = nearest
				went_by = ride.trough_front > near.y
		var name := "(n) %s at %d Hz: " % [plan, hz]
		t.check(name + "the far half breaks and the near half comes down", broke < INF and fell_s < INF, "%.1f and %.1f s" % [broke, fell_s])
		t.check(name + "never within 20 m of the ball or the lens", fell_s < INF and least >= TroughRide.SPAN_CLEAR_M, "%.1f m" % least)
		if plan == "rides":
			t.check(name + "and without a groan: nobody is below to hear it", groaned_s == INF, str(groaned_s))
			t.check(name + "only behind the rider, with the water gone by", went_by and d - near.y >= TroughRide.SPAN_CLEAR_M, "%.1f m past, water %s" % [d - near.y, went_by])
			continue
		t.check(name + "it groans half a second after the rider is down or later, and falls a second after that", groaned_s - down_s >= 0.49 and fell_s - groaned_s >= 0.99,
			"down %.2f, groans %.2f, falls %.2f s" % [down_s, groaned_s, fell_s])
		t.check(name + "within four seconds of being clear", fell_s - clear_s <= 4.0, "%.2f s" % (fell_s - clear_s))
		t.check(name + "and no water falls through the gap", ride.bridge_gone() == Vector2(near.x, trough.spans[trough.break_span].y), str(ride.bridge_gone()))
		if plan in ["waits", "lens"]:
			t.check(name + "not while it is under it", fell_s < INF and fell_s >= out_s + 10.0, "%.1f s after it fell" % (fell_s - out_s))
	var fresh := _ride()
	t.check("(n) at %d Hz: a new ride has its whole bridge again" % hz, fresh.fallen.count(1) == 0 and fresh.bridge_gone() == Vector2.ZERO)


# On the ground under this place on the trough.
func _below(ride: TroughRide, d: float) -> Vector3:
	var ground := ride.trough.ground_line
	return ground.at(ground.locate(ride.trough.line.at(d)).x) + Vector3.UP


func _ends() -> void:
	var ride := _ride()
	ride.begin()
	var end := ""
	var d := ride.trough.mouth_m
	while end == "" and d < ride.line().total:
		d += 0.3
		end = ride.step(1.0 / 90.0, _at(ride, d), Vector3.ZERO)
	t.eq("(e) the end of the trough wins", end, "won")
	ride = _ride()
	ride.begin()
	# The water has been under the ball once, and the ball is 20 m ahead of it again when it goes over the wall.
	while ride.front < 484.0:
		ride.step(1.0 / 90.0, _at(ride, minf(140.0 + ride.elapsed * 27.0, 480.0)), Vector3.ZERO)
	var over := ride.front + 20.0
	var lead := ride.trough.line.locate(_below(ride, over)).x - ride.front
	end = ""
	for i in 120:
		end = ride.step(0.01, _below(ride, over), Vector3.ZERO)
	var on := ride.line().locate(_below(ride, over)).x
	t.check("(e) over the wall the ride goes on below", end == "" and ride.on_ground_line and ride.phase == TroughRide.RUNNING)
	t.near("(e) with the water as far behind as it was", on - ride.front, lead - TroughRide.FRONT_MPS * 1.2, 2.0)
	while end == "" and on < ride.line().total:
		on += 0.3
		end = ride.step(1.0 / 90.0, _at(ride, on), Vector3.ZERO)
	t.eq("(e) and can still be won there", end, "won")
	ride = _ride()
	ride.begin()
	ride.step(0.01, _at(ride, 400.0), Vector3.ZERO)
	var far := Vector3(-700.0, 60.0, -700.0)
	end = ""
	for i in 120:
		end = ride.step(0.01, far, Vector3.ZERO)
		if end != "":
			break
	t.eq("(e) out of the canyon loses", end, "lost")
	for i in 120 * 90:
		ride.step(1.0 / 90.0, far, Vector3.ZERO)
		ride.drop_span(1.0 / 90.0, far)
	t.check("(e) the water drains and the rest still falls", ride.phase == TroughRide.DRAINED and ride.standing() == 0, str(ride.fallen))


func _again() -> void:
	var ride := _ride()
	for i in ride.trough.spans.size() - HELD:
		ride.fallen[i] = 1
	ride.ready_again()
	ride.begin()
	t.check("(f) the next ride runs along the hollow", ride.on_ground_line and ride.line().at(400.0).y < ride.trough.line.at(400.0).y - 8.0)
	t.check("(f) it still starts at the same mouth", ride.line().at(ride.trough.mouth_m).distance_to(ride.trough.line.at(ride.trough.mouth_m)) < 1.0)
	var end := ""
	var d := ride.trough.mouth_m
	while end == "" and d < ride.line().total:
		d += 0.3
		end = ride.step(1.0 / 90.0, _at(ride, d), Vector3.ZERO)
	t.eq("(f) and can be won", end, "won")


# The fight at the end drops the held spans, one a call, and never one the player is near.
func _held() -> void:
	var ride := _ride()
	var first := ride.trough.spans.size() - HELD
	t.eq("(j) the held spans are the last %d, behind the one that breaks" % HELD, first, ride.trough.break_span + 1)
	var away: Array[Vector3] = [Vector3(230.0, 0.0, 480.0)]
	var under: Array[Vector3] = [away[0], _below(ride, (ride.trough.spans[first].x + ride.trough.spans[first].y) * 0.5)]
	t.eq("(j) with somebody under the first one the next one goes", ride.drop_held(under), first + 1)
	t.eq("(j) with nobody near, the first", ride.drop_held(away), first)
	var on_last: Array[Vector3] = [_at(ride, ride.trough.spans[first + 2].x + 20.0)]
	t.eq("(j) nothing goes while the player is on the only one left", ride.drop_held(on_last), -1)
	t.eq("(j) and then the last", ride.drop_held(away), first + 2)
	t.eq("(j) and no more after that", ride.drop_held(away), -1)
	t.check("(j) none of it counts as the flood's work", ride.standing() == first and ride.held_standing() == 0)


# 60 m behind the front, where the water has levelled out, at every place along both lines. Right behind the front it
# climbs the outside wall, and a ball up there is wet.
func _soaked() -> void:
	for below: bool in [false, true]:
		var ride := _ride()
		if below:
			ride.fallen.fill(1)
		ride.begin()
		var trough := ride.trough
		var wrong := {}
		for d in range(int(trough.spans[0].x) + 40, int(ride.line().total) - 20, 7):
			var over := ride.line()
			var side := over.side(d)
			var up := trough.lean(d)
			var on_low_wall := trough.arcs(d)[0 if up > 0.0 else 1] * (-1.0 if up > 0.0 else 1.0)
			var in_water := {"in the middle": over.at(d) + Vector3.UP}
			var dry := {"over it": over.at(d) + Vector3.UP * 7.0}
			for way: float in [-1.0, 1.0]:
				if below:
					in_water["8 m beside the middle"] = over.at(d) + side * way * 8.0 + Vector3.UP
					for m: float in [18.0, 30.0, 74.0]:
						dry["on the rock %d m beside" % m] = over.at(d) + side * way * m + Vector3.UP
				else:
					for m: float in [9.4, 12.0, 15.0]:
						for high: float in [-1.0, 1.0, 2.5]:
							dry["outside the wall, %.1f m beside and %.1f m up" % [m, high]] = over.at(d) + side * way * m + Vector3.UP * high
			if not below:
				in_water["low on the outside wall"] = trough.on_wall(d, up * 0.3) + trough.line.side(d) * -sin(up * 0.3) + Vector3.UP * cos(up * 0.3)
				for m: float in [1.5, 5.0, 20.0]:
					dry["%.1f m under the floor" % m] = over.at(d) + Vector3.DOWN * m
				dry["over the rim of the low wall"] = trough.on_wall(d, on_low_wall) + side * signf(on_low_wall) * 1.5 + Vector3.UP
				var high := trough.on_wall(d, up) + trough.line.side(d) * -sin(up) + Vector3.UP * cos(up)
				if not _soaks(ride, d, high, 8.0):
					wrong["dry on the fast line"] = wrong.get("dry on the fast line", 0) + 1
				if up > 0.8 and _soaks(ride, d, trough.on_wall(d, on_low_wall) + side * -0.8 * signf(on_low_wall) + Vector3.UP, 8.0):
					wrong["wet on the inside wall"] = wrong.get("wet on the inside wall", 0) + 1
			for place: String in in_water:
				if not _soaks(ride, d, in_water[place]):
					wrong["dry " + place] = wrong.get("dry " + place, 0) + 1
			for place: String in dry:
				if _soaks(ride, d, dry[place]):
					wrong["wet " + place] = wrong.get("wet " + place, 0) + 1
		t.check("(r) %s it soaks a ball where water is drawn and nowhere else" % ("below" if below else "in the trough"), wrong.is_empty(), str(wrong))


# The first spans are down, the flood stands behind the next one, and the ball rolls back off that one's edge.
func _over_a_hole(hz: int) -> void:
	for down: int in [1, 3]:
		var ride := _ride()
		ride.begin()
		for i in down:
			ride.fallen[i] = 1
		var edge := ride.trough.spans[down].x
		ride.front = edge + 60.0
		ride.trough_front = ride.front
		var d := edge + 2.0
		var up := 1.0
		var fell := 0.0
		var on_deck := 0
		var in_air := 0
		var pushed_on_deck := 0
		var pushed_in_air := 0
		var ticks := 0
		while up > -OVER_A_HOLE.y and not ride.on_ground_line:
			d -= OVER_A_HOLE.x / hz
			if d < edge:
				fell += 9.8 / hz
				up -= fell / hz
				ticks += 1
			ride.step(1.0 / hz, _at(ride, d, up), ride.trough.line.tangent(d) * -OVER_A_HOLE.x)
			var pushed := [-1.0, 0.0, 1.0].any(func(way: float) -> bool: return ride.push(_at(ride, d, up), ride.trough.line.tangent(d) * OVER_A_HOLE.x * way) != Vector3.ZERO)
			if d >= edge:
				on_deck += int(ride.caught)
				pushed_on_deck += int(pushed)
			else:
				in_air += int(ride.caught)
				pushed_in_air += int(pushed)
		t.check("(r) %d down at %d Hz: a ball that rolls back off the edge is wet on the deck and dry over the hole" % [down, hz],
			on_deck > 0 and ticks > hz / 5 and in_air == 0, "wet for %d ticks on it, %.2f s over the hole" % [on_deck, float(in_air) / hz])
		t.check("(r) %d down at %d Hz: and the water pushes it on the deck and lets go of it over the hole" % [down, hz],
			pushed_on_deck > 0 and pushed_in_air == 0, "pushed for %d ticks on it, %.2f s over the hole" % [pushed_on_deck, float(pushed_in_air) / hz])
	var ride := _ride()
	ride.begin()
	ride.fallen[ride.trough.break_span] = 1
	var gap := ride.trough.spans[ride.trough.break_span]
	t.check("(r) at %d Hz: over the gap in the bridge, where the water still falls, it is wet" % hz, _soaks(ride, gap.x + 3.0, _at(ride, gap.x + 3.0)))


func _soaks(ride: TroughRide, d: float, ball: Vector3, behind := 60.0) -> bool:
	ride.front = d + behind
	ride.step(0.0, ball, Vector3.ZERO)
	return ride.caught


func _lens() -> void:
	var trough := Trough.from_row(row)
	var outside := 0
	var worst := 0.0
	var jump := 0.0
	for step: Vector2 in [Vector2.ZERO, Vector2(1.0, 0.0), Vector2(1.0, 1.0)]:
		var last := Vector3.INF
		var last_eye := Vector3.INF
		# Once the edge has tipped up there is no floor behind it to keep a lens over.
		var end := trough.spans[trough.break_span].x + 8.0 if step.y > 0.0 else trough.line.total - 10.0
		for d in range(120, int(end)):
			var up := trough.lean(d) * 1.4
			var ball := trough.on_wall(d, up) + (trough.line.side(d) * -sin(up) + Vector3.UP * (cos(up) + trough.bow(d, step.x, step.y)))
			var looks := (trough.line.at(d + 25.0) - ball) * Vector3(1.0, 0.0, 1.0)
			looks = looks.normalized()
			var eye := ball - looks * 8.0 + Vector3.UP * 1.5
			var kept := trough.eye_inside(eye, ball, looks, step.x, step.y)
			outside += int(_through_wall(trough, eye, step) > 0.0)
			worst = maxf(worst, _through_wall(trough, kept, step))
			if last != Vector3.INF:
				jump = maxf(jump, (kept - ball).distance_to(last) - (eye - ball).distance_to(last_eye))
			last = kept - ball
			last_eye = eye - ball
	t.check("(l) left alone the lens goes through the staves", outside > 20, "%d places" % outside)
	t.check("(l) it stays between the walls", worst <= 0.0, "%.2f m through" % worst)
	# The steepest place is the tipped edge passing under the lens; on the ride itself it is under 0.4 m.
	t.check("(l) and is moved by less than 0.6 m more for each metre of trough", jump < 0.6, "%.2f m" % jump)
	var ball := trough.on_wall(350.0, 0.0) + Vector3.UP
	var side := trough.line.side(350.0)
	for free: Array in [["looking across", ball - side * 9.0, ball, side], ["over the rim", ball + Vector3.UP * 14.0 - side * 9.0, ball, trough.line.tangent(350.0)],
			["on the canyon floor", ball + Vector3.DOWN * 6.0 - side * 8.0, ball + Vector3.DOWN * 8.0, trough.line.tangent(350.0)]]:
		t.check("(l) %s it is left alone" % free[0], trough.eye_inside(free[1], free[2], free[3], 0.0, 0.0) == free[1])


# How far behind the inner face of a wall that stands there. Over the rim nothing is behind it.
func _through_wall(trough: Trough, eye: Vector3, step: Vector2) -> float:
	var at := trough.line.locate(eye)
	at.z -= trough.bow(at.x, step.x, step.y)
	var off := Vector2(maxf(absf(at.y) - trough.half_width(at.x) + trough.radius, 0.0), at.z - trough.radius)
	return -1.0 if atan2(off.x, -off.y) > trough.arcs(at.x)[0 if at.y < 0.0 else 1] else off.length() - trough.radius


func _shader() -> void:
	var code: String = TroughFlood.WATER.code
	for line in ["crest_deep_m * smoothstep(0.0, 5.0, back)", "smoothstep(5.0, 26.0, back)", "smoothstep(body_m - 40.0, body_m, back)", "smoothstep(wide_until_m - 12.0, wide_until_m, UV.x)",
			"mix(1.0, 0.2, smoothstep(8.0, 40.0, back_m))", "1.0 - UV.y * UV.y * 0.35"]:
		t.check("(g) the shader keeps %s" % line, code.contains(line))
	t.check("(g) the depth peaks behind the front and runs out", is_equal_approx(TroughRide.depth_behind(5.0), TroughRide.CREST_M)
		and TroughRide.depth_behind(0.0) == 0.0 and TroughRide.depth_behind(TroughRide.BODY_M) == 0.0 and TroughRide.depth_behind(80.0) > 2.0)


func _no_ghost_water() -> void:
	var trough := Trough.from_row(row)
	var flood := TroughFlood.new()
	root.add_child(flood)
	var shell := ShaderMaterial.new()
	shell.shader = TroughCourse.SHELL
	flood.setup(trough, [_drawn(Trough.sheet(trough.line, 0.0, trough.lean)), _drawn(Trough.sheet(trough.ground_line, 0.0))], _drawn(trough.fall_sheet(24.0)), shell)
	var ride := TroughRide.new(trough)
	var edge := trough.spans[trough.break_span].x
	var show := func(seconds: float) -> void:
		for i in ceili(seconds * 10.0):
			flood.show_ride(ride, Vector3.ZERO, Vector3.ZERO, 0.1)
	show.call(0.1)
	t.eq("(s) before the ride the trough and the hollow are dry", _water_at(flood, 0) + _water_at(flood, 1), [])
	ride.begin()
	ride.front = edge + 60.0
	ride.trough_front = edge + 60.0
	for i in 3:
		ride.fallen[i] = 1
	ride.fallen[trough.break_span] = 1
	# First with the flood just past the three that are down, so that it would stand in the air over all of them.
	ride.front = trough.spans[2].y + 60.0
	ride.trough_front = ride.front
	show.call(0.1)
	var drawn := _water_at(flood, 0)
	# Nearer behind the front the water climbs the outside wall and leaves the middle dry.
	var level_until := ride.front - TroughRide.LEAN_SINKS_M.y
	var wrong := {"wet over the hole": 0, "dry on the deck": 0}
	for d in range(int(trough.spans[0].x) + 2, int(ride.front) - 6):
		ride.step(0.0, _at(ride, d), Vector3.ZERO)
		if d < trough.spans[2].y and ride.caught:
			wrong["wet over the hole"] += 1
		elif d > trough.spans[2].y and d < level_until and not ride.caught:
			wrong["dry on the deck"] += 1
	t.check("(s) over the three that are down no water is drawn and no ball is wet", wrong.values() == [0, 0]
		and not drawn.any(func(d: float) -> bool: return d > trough.spans[0].x and d < trough.spans[2].y), "%s, drawn at %s" % [wrong, drawn])
	ride.front = edge + 60.0
	ride.trough_front = ride.front
	show.call(2.0)
	var wet := _water_at(flood, 0)
	t.check("(s) no water hangs where a span has come down", wet.all(func(d: float) -> bool: return d < trough.spans[0].x or d > trough.spans[2].y) and wet.has(edge - 5.0), str(wet))
	t.check("(s) the broken edge pours while the water runs over it", flood.pour() > 0.5, str(flood.pour()))
	# The ball has gone on below.
	while not ride.on_ground_line:
		ride.step(0.01, _below(ride, edge + 30.0), Vector3.ZERO)
	show.call(2.0)
	t.check("(s) under a ball below the water still runs to the edge it pours from", _water_at(flood, 0).has(edge - 5.0) and flood.pour() > 0.5, "%s, %.2f" % [_water_at(flood, 0), flood.pour()])
	ride.fallen[trough.break_span - 1] = 1
	show.call(2.0)
	var bridge := ride.bridge_gone()
	var left := _water_at(flood, 0)
	t.check("(s) with both halves of the bridge down nothing pours, and no water hangs between their ends", flood.pour() == 0.0 and left.has(bridge.x - 5.0 + fposmod(edge - bridge.x, 5.0))
		and not left.any(func(d: float) -> bool: return d > bridge.x and d < bridge.y), "%s, %.2f" % [left, flood.pour()])
	for i in trough.break_span + 1:
		ride.fallen[i] = 1
	show.call(2.0)
	t.check("(s) with the edge gone nothing pours and the trough is dry", _water_at(flood, 0).is_empty() and flood.pour() == 0.0, "%s, %.2f" % [_water_at(flood, 0), flood.pour()])
	ride.begin()
	ride.front = edge + 60.0
	ride.trough_front = edge + 60.0
	show.call(2.0)
	t.check("(s) nor on a second ride, along the hollow", _water_at(flood, 0).is_empty() and flood.pour() == 0.0 and not _water_at(flood, 1).is_empty(), "%s, %.2f" % [_water_at(flood, 0), flood.pour()])
	flood.free()
	var code: String = TroughFlood.WATER.code
	for line in ["torn < -tongue_m || back_m > body_m", "UV.x > gone_m.x && UV.x < gone_m.y", "UV.x > bridge_gone_m.x && UV.x < bridge_gone_m.y"]:
		t.check("(s) the shader leaves out %s" % line, code.contains(line))


# Every 5 m from the edge where this sheet, 0 the trough and 1 the hollow, draws water, as its shader decides it.
func _water_at(flood: TroughFlood, sheet: int) -> Array:
	var look: ShaderMaterial = (flood.get_node(["TroughWater", "GroundWater"][sheet]) as MeshInstance3D).material_override
	var front := float(look.get_shader_parameter("front_m"))
	var gone: Vector2 = look.get_shader_parameter("gone_m") if look.get_shader_parameter("gone_m") != null else Vector2.ZERO
	var bridge: Vector2 = look.get_shader_parameter("bridge_gone_m") if look.get_shader_parameter("bridge_gone_m") != null else Vector2.ZERO
	var trough := Trough.from_row(row)
	var out := []
	var d := fmod(trough.spans[trough.break_span].x, 5.0)
	while d < trough.line.total:
		# The foam is torn by up to 2.5 m either way.
		if front - d + 2.5 >= -TroughRide.SURF_AHEAD_M and front - d <= TroughRide.BODY_M and not (d > gone.x and d < gone.y) and not (d > bridge.x and d < bridge.y):
			out.append(d)
		d += 5.0
	return out


func _clear_of_machines() -> void:
	var machines: Array = WorkMachines.rows_for("park_flume")
	if not t.check("(h) working machines stand in the park", not machines.is_empty()):
		return
	var gap := _machine_gap(row)
	t.check("(h) every working machine stands %.0f m clear of the trough" % MACHINE_CLEAR_M, gap > MACHINE_CLEAR_M, "%.1f m" % gap)
	# The whole trough moved, so that its middle runs over one corner of a machine that is really there.
	var line := Trough.from_row(row).line.points
	var middle := line[line.size() / 2]
	var corner: Vector2 = WorkMachines.footprint(machines[0])[0]
	var through := row.duplicate(true)
	for point: Array in through.points:
		point[0] += corner.x - middle.x
		point[2] += corner.y - middle.z
	t.check("(h) a trough laid through %s is caught" % machines[0].id, _machine_gap(through) < 0.0)


func _machine_gap(of: Dictionary) -> float:
	var trough := Trough.from_row(of)
	var best := INF
	for machine in WorkMachines.rows_for("park_flume"):
		for corner in WorkMachines.footprint(machine):
			for i in trough.line.points.size():
				var on := trough.line.points[i]
				best = minf(best, Vector2(on.x, on.z).distance_to(corner) - trough.half_width(trough.line.runs[i]))
	return best


func _announced() -> void:
	var trough := Trough.from_row(row)
	var ride := TroughRide.new(trough)
	var flood := TroughFlood.new()
	root.add_child(flood)
	var shell := ShaderMaterial.new()
	shell.shader = TroughCourse.SHELL
	flood.setup(trough, [_drawn(Trough.sheet(trough.line, 0.0, trough.lean)), _drawn(Trough.sheet(trough.ground_line, 0.0))],
		_drawn(trough.fall_sheet(24.0)), shell)
	t.check("(i) a dry trough is still", flood.still())
	ride.begin()
	var ball := _at(ride, 400.0)
	var levels := []
	for gap in [150.0, 80.0, 20.0]:
		ride.front = 400.0 - gap
		flood.show_ride(ride, ball, ride.line().tangent(400.0) * 26.0, 0.1)
		levels.append(flood.roar())
	t.check("(i) roar and spray grow as the water nears", levels[0] > 0.0 and levels[1] > levels[0] and levels[2] > levels[1] and not flood.still(), str(levels))
	var over := []
	for rim: Vector3 in flood.jets():
		var at := trough.line.locate(rim)
		over.append([at.x - ride.front, at.z])
	t.check("(i) jets stand on both rims in front of the water", over.all(func(o): return o[0] > 15.0 and o[1] > 1.0), str(over))
	t.eq("(i) nothing pours off a span that stands", flood.pour(), 0.0)
	var span := trough.spans[trough.break_span]
	var fast := ride.line().tangent(span.x) * 26.0
	var groaned := -1.0
	var broke := -1.0
	for i in 400:
		var d := span.x - 130.0 + i * 26.0 / 90.0
		ride.front = d - 10.0
		ride.trough_front = d - 10.0
		ride.step(1.0 / 90.0, _at(ride, d), fast)
		if groaned < 0.0 and ride.groans(_at(ride, d)):
			groaned = i / 90.0
		if ride.drop_span(1.0 / 90.0, _at(ride, d)) == trough.break_span:
			broke = i / 90.0
			break
	t.check("(i) the bridge groans over half a second before its first leg goes", groaned >= 0.0 and broke - TroughRide.SNAP_S - groaned > 0.5, "%.2f and %.2f s" % [groaned, broke])
	for i in 30:
		flood.show_ride(ride, ball, Vector3.ZERO, 0.1)
	t.check("(i) and pours off its edge afterwards", flood.pour() > 0.3, str(flood.pour()))
	ride.phase = TroughRide.DRAINED
	for i in 30:
		flood.show_ride(ride, ball, Vector3.ZERO, 0.1)
	t.check("(i) and all is still when the water has gone", flood.still() and flood.pour() == 0.0)
	t.eq("(i) a lift that throws nobody blows no plume", flood.plume(), 0.0)
	flood.show_lift(Vector3.ZERO, false)
	var idle := flood.plume()
	flood.show_lift(Vector3.ZERO, true)
	t.check("(i) and it blows highest for a rider who fell out", idle > 0.0 and flood.plume() > idle, "%.2f and %.2f" % [idle, flood.plume()])
	flood.free()


func _drawn(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# The picture bends by the same numbers as the ground under the ball.
func _bent_in_the_picture() -> void:
	var code := FileAccess.get_file_as_string("res://src/world/trough_bow.gdshaderinc")
	for row: Array in [["SINKS", Trough.SINKS], ["RISES", Trough.RISES], ["TIPS_FROM", Trough.TIPS_FROM]]:
		t.check("(k) the shader bends with the same %s" % row[0], code.contains("const float %s = %s;" % row))


func _bridge(hz: int, speed: float) -> void:
	var ride := _ride()
	var trough := ride.trough
	var near := trough.spans[trough.break_span - 1]
	var deck := StaticBody3D.new()
	var bridge := TroughBridge.new()
	bridge.setup(trough, TroughBridge.bake(trough, [[], []], [[], []], null), deck, ShaderMaterial.new(), null, func(_x: float, _z: float) -> float: return 0.0, func(_fact: String, _at: Vector3) -> void: pass)
	ride.begin()
	var d := near.y - speed * 6.0
	ride.front = d - 10.0
	ride.trough_front = ride.front
	var clock := 0.0
	var cracked := -1.0
	var cracked_at := INF
	var snapped := -1.0
	var sagged := INF
	var jolt := 0.0
	while d < near.y:
		clock += 1.0 / hz
		d += speed / hz
		var before := trough.bow(d, ride.sag, ride.tip)
		ride.step(1.0 / hz, _at(ride, d), ride.line().tangent(d) * speed)
		if ride.drop_span(1.0 / hz, _at(ride, d)) == trough.break_span:
			bridge.fall(trough.break_span)
			snapped = clock
		bridge.step(1.0 / hz, ride)
		if ride.breaking_s >= 0.0 and cracked < 0.0:
			cracked = clock
			cracked_at = d
		if sagged == INF and trough.bow(lerpf(near.x, near.y, TroughBridge.Trough.SINKS), ride.sag, ride.tip) < -1.7:
			sagged = d
		if d > near.x:
			jolt = maxf(jolt, absf(trough.bow(d, ride.sag, ride.tip) - before) * hz)
	var name := "(k) %.0f m/s at %d Hz: " % [speed, hz]
	t.check(name + "the first leg goes over two seconds before the edge", clock - cracked > 2.0, "%.2f s" % (clock - cracked))
	t.check(name + "and where the bend still shows it", near.y - cracked_at > 75.0, "%.0f m" % (near.y - cracked_at))
	t.check(name + "the deck has sagged before the ball is on it", sagged < near.x, "%.0f m" % sagged)
	t.check(name + "the water is over the edge first", ride.trough_front > near.y, "%.1f m" % (ride.trough_front - near.y))
	t.check(name + "the far half is out of the way", bridge.fallen_m(clock - snapped) > 5.0, "%.1f m" % bridge.fallen_m(clock - snapped))
	t.check(name + "the edge stands up under the ball", ride.tip > 0.95 and bridge.edge_up_m() > trough.lip_m * 0.9, "%.2f m" % bridge.edge_up_m())
	t.check(name + "the deck moves gently under it", jolt <= DECK_MPS, "%.1f m/s" % jolt)
	t.check(name + "and joins the standing one without a step", absf(trough.bow(near.x + 0.1, ride.sag, ride.tip)) < 0.01)
	bridge.free()
	deck.free()
