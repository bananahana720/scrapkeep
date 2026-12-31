extends RefCounted
# Where something heavy is that rolls the same closed way on and on. The clock alone decides, so every tick rate and
# every machine agrees, and anyone can ask where it will be. Knows nothing of nodes: world/great_ball.gd carries it.

var points := PackedVector3Array()
var speeds := PackedFloat64Array()
# How far along the way and how late each point is reached.
var metres := PackedFloat64Array()
var times := PackedFloat64Array()
# The second half of the lap is the first one backwards, so that every spot is passed twice.
var returns := false


# Rows of [x, y, z, speed]. The last one is the first one again. Between two points the speed changes evenly.
func setup(rows: Array, there_and_back := false) -> void:
	returns = there_and_back
	for row in rows:
		var at := Vector3(row[0], row[1], row[2])
		if not points.is_empty() and at.distance_to(points[-1]) < 0.01:
			continue
		var gone := 0.0 if points.is_empty() else at.distance_to(points[-1])
		var took := 0.0 if points.is_empty() else 2.0 * gone / (speeds[-1] + float(row[3]))
		metres.append(gone + (0.0 if metres.is_empty() else metres[-1]))
		times.append(took + (0.0 if times.is_empty() else times[-1]))
		points.append(at)
		speeds.append(row[3])


func lap_s() -> float:
	return times[-1]


func lap_m() -> float:
	return metres[-1]


# "at" on the ground, "way" it is heading, "speed", "gone": metres since the clock started, laps included, and "back" on the way back.
func where(clock: float) -> Dictionary:
	var laps := floorf(clock / lap_s())
	var t := clock - laps * lap_s()
	var i := clampi(times.bsearch(t, false), 1, times.size() - 1)
	var long := metres[i] - metres[i - 1]
	var pull := (speeds[i] * speeds[i] - speeds[i - 1] * speeds[i - 1]) / (2.0 * long)
	var into := t - times[i - 1]
	var gone := clampf(speeds[i - 1] * into + 0.5 * pull * into * into, 0.0, long)
	return {"at": points[i - 1].lerp(points[i], gone / long), "way": points[i - 1].direction_to(points[i]),
		"speed": speeds[i - 1] + pull * into, "gone": laps * lap_m() + metres[i - 1] + gone, "back": returns and i > points.size() >> 1}


# The spot so many metres along the first lap.
func along(gone: float) -> Dictionary:
	var m := clampf(gone, 0.0, lap_m())
	var i := clampi(metres.bsearch(m, false), 1, metres.size() - 1)
	return {"at": points[i - 1].lerp(points[i], (m - metres[i - 1]) / (metres[i] - metres[i - 1])), "way": points[i - 1].direction_to(points[i])}


# When a point on the way is reached next, in seconds from `clock`.
func wait_for(place: Vector3, clock: float) -> float:
	var best := 0
	for i in points.size():
		if points[i].distance_squared_to(place) < points[best].distance_squared_to(place):
			best = i
	return fposmod(times[best] - clock, lap_s())


# When the spot so many metres along the lap is reached next, in seconds from `clock`. Exact between the points too, and
# on the way back as well where there is one.
func wait_at(gone: float, clock: float) -> float:
	var wait := wait_on_lap(gone, clock)
	return minf(wait, wait_on_lap(lap_m() - gone, clock)) if returns else wait


# The same for that one mark of the lap only, the way there or the way back.
func wait_on_lap(gone: float, clock: float) -> float:
	return fposmod(_time_at(gone) - clock, lap_s())


# How long it takes from `clock` on to roll so many metres more, less than a lap.
func takes(metres_more: float, clock: float) -> float:
	return wait_on_lap(fposmod(where(clock).gone + metres_more, lap_m()), clock)


# The mark of the lap nearest to a place, in metres. On a way there and back the one of the way there.
func nearest(place: Vector3) -> float:
	var best := 0
	for i in (points.size() + 1) >> 1 if returns else points.size():
		if points[i].distance_squared_to(place) < points[best].distance_squared_to(place):
			best = i
	return metres[best]


func _time_at(gone: float) -> float:
	var m := clampf(gone, 0.0, lap_m())
	var i := clampi(metres.bsearch(m, false), 1, metres.size() - 1)
	var into := m - metres[i - 1]
	var pull := (speeds[i] * speeds[i] - speeds[i - 1] * speeds[i - 1]) / (2.0 * (metres[i] - metres[i - 1]))
	var speed := sqrt(maxf(speeds[i - 1] * speeds[i - 1] + 2.0 * pull * into, 0.0))
	return times[i - 1] + 2.0 * into / (speeds[i - 1] + speed)
