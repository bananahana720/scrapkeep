extends RefCounted

# Notices a ground trace the ball saw coming and then passed: the trace lay ahead of its travel
# within SEEN_M for SEEN_S in all, and the ball later came within PASS_M. Told once per trace and
# run. A park's `trace_rows` name the traces, each with a place `at`, or a line `points`.
const PASS_M := 12.0
const SEEN_M := 40.0
const SEEN_S := 1.0
# A ball too fast to have anything within SEEN_M ahead of it for SEEN_S needs this share of the
# time SEEN_M takes it, so no speed is too high to be told.
const FAST_SHARE := 0.75

var _rows: Array = []
var _park := ""
var _seen_s := {}
var _told := {}


func new_run() -> void:
	_told.clear()
	_seen_s.clear()


func enter(park: Dictionary) -> void:
	_park = String(park.get("map", ""))
	_rows = park.get("trace_rows", [])
	_seen_s.clear()


# One tick of the ball at `ball` (x, z) with `velocity` (x, z). Returns what to tell about each
# trace passed on this tick: {"by": kind, "beside": thing or "", "id"}.
func step(delta: float, ball: Vector2, velocity: Vector2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var speed := velocity.length()
	var need := minf(SEEN_S, FAST_SHARE * SEEN_M / maxf(speed, 0.001))
	for row: Dictionary in _rows:
		var key := "%s/%s" % [_park, row["id"]]
		if _told.has(key):
			continue
		var to := _nearest(row, ball) - ball
		var gap := to.length()
		if gap > SEEN_M:
			continue
		var seen := float(_seen_s.get(key, 0.0))
		if to.dot(velocity) > 0.0:
			seen += delta
			_seen_s[key] = seen
		# Half a tick of slack, so sixty sixtieths count as a second.
		if gap <= PASS_M and seen > need - delta * 0.5:
			_told[key] = true
			out.append({"by": String(row["kind"]), "beside": String(row.get("beside", "")), "id": String(row["id"])})
	return out


static func _nearest(row: Dictionary, ball: Vector2) -> Vector2:
	var points: Array = row.get("points", [])
	if points.size() < 2:
		return Vector2(float(row["at"][0]), float(row["at"][1]))
	var best := Vector2.INF
	for i in range(1, points.size()):
		var on := Geometry2D.get_closest_point_to_segment(ball, Vector2(float(points[i - 1][0]), float(points[i - 1][1])),
			Vector2(float(points[i][0]), float(points[i][1])))
		if on.distance_squared_to(ball) < best.distance_squared_to(ball):
			best = on
	return best
