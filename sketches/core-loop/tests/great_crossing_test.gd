extends SceneTree

# PLANT --plant-short-sign -> [both signs are up 2.5 s and more before the great ball is at the road, 0 degrees]
# PLANT --plant-roads-forgotten -> [nobody of the crew stands beside the groove on the road, 60 Hz]
# PLANT --plant-half-turn -> [it comes to rest on its flat side at both ends]
# PLANT --plant-turns-round -> [it rolls back without turning round, 60 Hz]

const T := preload("res://tests/support/t.gd")
const GreatPath := preload("res://src/world/great_path.gd")
const GreatBall := preload("res://src/world/great_ball.gd")
const GreatCrossing := preload("res://src/world/great_crossing.gd")
const GrooveRound := preload("res://src/world/groove_round.gd")
const GrooveWalk := preload("res://src/world/groove_walk.gd")
const CrewDefs := preload("res://src/world/crew_defs.gd")
const GreatBody := preload("res://src/world/great_body.gd")
const SolidWatch := preload("res://src/movement/solid_watch.gd")
const GreatView := preload("res://src/presentation/great_view.gd")

# The great ball to and fro in a round groove (world/groove_round.gd) over a road (world/great_crossing.gd): it rests on its flat
# side at both ends, the signs show early enough and on the side it comes from, the road is free most of the time, and the
# crew of the groove waits at the road's edge or hurries over it, but is never on it when they step aside for the great ball.

# Both signs all the way up, before the front edge of the great ball is at the near edge of the road.
const WARNED_S := 2.5
# A road in the middle of its way, where it is fastest, and one near each end, where it slows down.
const ROADS_DEG := [0.0, -52.0, 52.0]
# Whoever sees the sign from here still has a choice.
const SEEN_FROM_M := 60.0
const WATCHED_S := 80.0
const STARTS := 12


func _initialize() -> void:
	var t := T.new("great_crossing_test")
	await process_frame
	for id: String in CrewDefs.ROUNDS:
		_check(t, CrewDefs.ROUNDS[id])
	quit(t.verdict())


func _check(t: T, row: Dictionary) -> void:
	var shape: Dictionary = row.round
	var round_row: Dictionary = shape.duplicate()
	var path := GreatPath.new()
	path.setup(GrooveRound.rows(round_row, func(_x: float, _z: float) -> float: return 34.0), true)
	var half := path.lap_m() * 0.5
	var rest := GreatBall.turned(half + (GreatBall.TURN_M * 0.5 if T.plant_active("--plant-half-turn") else 0.0))
	var _r1 := t.check("it comes to rest on its flat side at both ends", absf(rest) < 0.01 and absf(GreatBall.turned(path.lap_m())) < 0.01, "%.3f" % rest)
	var end := path.where(path.lap_s() * 0.5)
	var _r2 := t.check("and there it is slow", end.speed < 2.0, "%.1f m/s" % end.speed)
	for rate: int in [60, 90, 120]:
		_check_skin(t, path, rate)
	var off := 0.0
	for i in path.points.size():
		off = maxf(off, absf(Vector2(path.points[i].x, path.points[i].z).distance_to(round_row.at) - round_row.radius_m))  # gone-name-ok
	var _r3 := t.check("all of its way is in the groove", off < 0.05, "%.2f m off" % off)
	for i in 40:
		var gone := half * (i + 0.5) / 40.0
		var clock := path.lap_s() * fposmod(i * 0.37, 1.0)
		var wait := path.wait_at(gone, clock)
		var there: Vector3 = path.where(clock + wait).at
		if there.distance_to(path.along(gone).at) > 0.1 or absf(path.wait_at(half * 2.0 - gone, clock) - wait) > 0.001:
			var _r4 := t.check("it is where it says, on both ways", false, "%.1f m" % there.distance_to(path.along(gone).at))
	for road: Dictionary in row.roads:
		_check_road(t, row, path, road)
		for deg: float in ROADS_DEG:
			_check_signs(t, row, path, road.merged({"deg": deg}, true))


# A whole lap, tick by tick: what touches the ball is moved by its skin.
func _check_skin(t: T, path: GreatPath, rate: int) -> void:
	var fastest := 0.0
	var was := Basis.IDENTITY
	for i in ceili(path.lap_s() * rate) + 2:
		var now := path.where(float(i) / rate)
		var basis := GreatBody.posture(now.way, GreatBall.turned(now.gone), now.back and not T.plant_active("--plant-turns-round"))
		if i > 0:
			fastest = maxf(fastest, (was.inverse() * basis).get_rotation_quaternion().get_angle() * rate * GreatBall.RADIUS)
		was = basis
	var _r5 := t.check("it rolls back without turning round, %d Hz" % rate, fastest < SolidWatch.LIMIT_MPS, "skin at most %.0f m/s" % fastest)


func _crossing(row: Dictionary, path: GreatPath, road: Dictionary) -> GreatCrossing:
	var out := GreatCrossing.new()
	var mine := road.duplicate()
	if T.plant_active("--plant-short-sign"):
		mine.then_s = CrewDefs.BEAT_S * 2.0
	out.setup(path, mine, GrooveRound.metre(row.round, road.deg), Vector3(row.round.at.x, 0.0, row.round.at.y))
	return out


# By its place alone, not by what the crossing says of itself.
func _check_signs(t: T, row: Dictionary, path: GreatPath, road: Dictionary) -> void:
	var crossing := _crossing(row, path, road)
	var right: Vector3 = crossing.way.cross(Vector3.UP)
	var dt := 1.0 / 120.0
	var up := {-1: INF, 1: INF}
	var least := INF
	var speeds := Vector2(INF, 0.0)
	var arrived := 0
	var gone_on := 0
	var was := 0.0
	for i in int(path.lap_s() * 2.0 / dt):
		var clock := i * dt
		var there := path.where(clock)
		var there_at: Vector3 = there.at
		var off: float = absf((there_at - crossing.at).dot(right)) - GreatBall.RADIUS - road.half_m
		for side: int in up:
			if not crossing.shows(side, clock):
				up[side] = INF
				gone_on += int(off < 0.0 and was >= 0.0)
			elif up[side] == INF:
				up[side] = clock + GreatView.SIGN_SWINGS_S
		if off < 0.0 and was >= 0.0 and i > int(5.0 / dt):
			arrived += 1
			speeds = Vector2(minf(speeds.x, there.speed), maxf(speeds.y, there.speed))
			for side: int in up:
				least = minf(least, clock - up[side])
		was = off
	var _r6 := t.check("both signs are up %.1f s and more before the great ball is at the road, %.0f degrees" % [WARNED_S, road.deg], arrived >= 3 and least >= WARNED_S and gone_on == 0,
		"%.2f s, %d times, at %.0f to %.0f m/s" % [least, arrived, speeds.x, speeds.y])


func _check_road(t: T, row: Dictionary, path: GreatPath, road: Dictionary) -> void:
	var crossing := _crossing(row, path, road)
	var bearing := deg_to_rad(road.deg)
	var middle: Vector2 = row.round.at
	var there := Vector2(crossing.at.x, crossing.at.z) - middle
	var _r7 := t.check("the crossing lies on the road", there.distance_to(Vector2(sin(bearing), cos(bearing)) * row.round.radius_m) < 0.5, str(there))  # gone-name-ok
	var dt := 1.0 / 120.0
	var shown := {-1: -1.0, 1: -1.0}
	var wrong := 0
	var passes := 0
	var busy := 0.0
	var free := 0.0
	var least_free := INF
	var was := crossing.passing(0.0)
	# From a moment on when it is not near, two laps long.
	for i in int(path.lap_s() * 2.0 / dt):
		var clock := i * dt
		for side: int in shown:
			if not crossing.shows(side, clock):
				shown[side] = -1.0
			elif shown[side] < 0.0:
				shown[side] = clock
		var now := crossing.passing(clock)
		if now:
			busy += dt
			var at: Vector3 = path.where(clock).at
			if at.distance_to(crossing.at) > GreatBall.RADIUS + 1.6:
				wrong += 1
		else:
			free += dt
		if now and not was and i > 0:
			passes += 1
			var from: Vector3 = path.where(clock - 0.5).at
			var came := 1 if (from - crossing.at).dot(crossing.way.cross(Vector3.UP)) > 0.0 else -1
			if shown[came] < 0.0 or shown[came] > shown[-came]:
				wrong += 1
			least_free = minf(least_free, free)
			free = 0.0
		was = now
	var _r8 := t.check("it comes by", passes >= 3, "%d times in %.0f s" % [passes, path.lap_s() * 2.0])
	var _r9 := t.eq("first the sign on the side it comes from, and only the great ball is ever on the road", wrong, 0)
	var _r10 := t.check("the road is free nearly always", busy / (path.lap_s() * 2.0) < 0.05 and least_free > 0.0, "taken %.1f %% of the time" % (100.0 * busy / (path.lap_s() * 2.0)))
	for rate: int in [60, 90, 120]:
		var told := _crew(row, path, crossing, road, rate)
		var _r11 := t.check("nobody of the crew stands beside the groove on the road, %d Hz" % rate, told.aside > road.half_m, "%.1f m from its middle at least" % told.aside)
		var _r12 := t.check("nobody of the crew is on the road when the great ball is, %d Hz" % rate, told.with_it > road.half_m, "%.1f m" % told.with_it)
		var _r13 := t.check("nobody is in the groove when it comes by, %d Hz" % rate, told.air > 0.25, "%.2f m of air" % told.air)
		var _r14 := t.check("and they do brush the road, %d Hz" % rate, told.over >= STARTS, "%d times over it" % told.over)


# How near to the middle of the road somebody comes: standing aside, and while the great ball is on it.
func _crew(row: Dictionary, path: GreatPath, crossing: GreatCrossing, road: Dictionary, rate: int) -> Dictionary:
	var told := {"aside": INF, "with_it": INF, "air": INF, "over": 0}
	var from := GrooveRound.metre(row.round, row.stretch_deg[0])
	var to := GrooveRound.metre(row.round, row.stretch_deg[1])
	var strip := Vector2(crossing.metre - road.half_m - road.stand_m, crossing.metre + road.half_m + road.stand_m)
	var strips := [] if T.plant_active("--plant-roads-forgotten") else [strip]
	for start in STARTS:
		var manners: Array = row.crew.manners
		var walk := GrooveWalk.new()
		var pace: Dictionary = row.crew.walk
		walk.setup(path, pace.merged(manners[start % manners.size()]), from, to, lerpf(from, to, (start + 0.5) / STARTS), 1 if start % 2 == 0 else -1, 1 if start % 3 == 0 else -1, strips)
		if start == 0 and rate == 60 and not walk.fits():
			told.air = -1.0
		var clock := path.lap_s() * start / STARTS
		var was := walk.gone
		# Whoever starts with the great ball upon them is not counted.
		var began := false
		for i in int(WATCHED_S * rate):
			clock += 1.0 / rate
			walk.step(1.0 / rate, clock)
			began = began or (walk.on_the_groove() and walk.beat_in(clock) > 4.0)
			if (walk.gone - crossing.metre) * (was - crossing.metre) < 0.0:
				told.over += 1
			was = walk.gone
			if not began:
				continue
			var stone: Vector3 = path.where(clock).at
			for right: float in row.crew.spots:
				var at := walk.spot(right, 0.0)
				var beside := absf((at - crossing.at).dot(crossing.way.cross(Vector3.UP)))
				if not walk.on_the_groove():
					told.aside = minf(told.aside, beside)
				if crossing.passing(clock):
					told.with_it = minf(told.with_it, beside)
				told.air = minf(told.air, Vector2(at.x - stone.x, at.z - stone.z).length() - GreatBall.RADIUS - row.crew.wide * 0.5)
	return told
