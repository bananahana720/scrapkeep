extends RefCounted

# A half-round water channel on stilts, built from one trough_rows entry of a park file.
# Everything along it is measured in metres down the floor line, from where the water starts to the end.
# Safe to build on a worker: it touches no node.

const Self := preload("res://src/world/trough.gd")

const STEP_M := 3.0
const PROFILE := 20
# Ring step and wall step of the two triangles between four points.
const CUT: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]
# The solid wall of a trough that is ridden has this many facets for each drawn one. On the drawn ones alone a fast ball
# that climbs a bend lost over 1 m/s at an edge.
const SOLID_CUT := 4
# The flat floor ends this far up the curl. Farther up, the wall would start with an edge of its own.
const FOOT_RAD := 0.05
# The bridge that breaks keeps the drawn facets. Over this far on both sides of it the finer ones straighten into them, or
# there would be a lip of 5 cm across the ball's way.
const SEAM_M := 12.0
const LEAN_OVER_M := 15.0
const LEAN_FULL_RADIUS_M := 90.0
const MOUTH_FLAT_M := 44.0
# Where the floor lies so low over the ground that a ball would wedge under it, a boarded slope runs from the walls out
# to the ground on both sides: from this far up a wall, this many times as far out as it is high, and in a curve, so a
# fast ball meets no edge at its foot. It ends where this much room is under the floor.
const SKIRT_FROM_DEG := 75.0
const SKIRT_OUT := 2.4
const SKIRT_STEPS := 8
const SKIRT_ROOM_M := 2.1
const SKIRT_SUNK_M := 0.3
# How deep the foot goes under the ground, so it meets the ground at an angle and never lies on it like a flap.
const SKIRT_END_M := 0.3
# Under a wall this high the slope bends up into it. Where the wall is low it stays flat, to roll over.
const SKIRT_BEND_WALL := Vector2(0.4, 1.6)
# Over this last stretch the slopes draw in to this share of their width.
const SKIRT_CLOSES_M := 15.0
const SKIRT_CLOSED := 0.3
# Where a trough comes down to the ground at its end, the slopes start as a keel under the middle of the floor, this far
# before and after the place with too little room, so a ball that rolls along under the floor is led out to a side.
const KEEL_M := Vector2(15.0, 12.0)
const MOUTH_ARC_DEG := 80.0
# Over these first metres the wings of the mouth rise out of the ground.
const APRON_M := 10.0
const APRON_SUNK_M := 0.25
# How far up the curl still counts as inside, as a share of the radius.
const INSIDE_SHARE := 0.5
# The inside wall of a bend drops as the outside one is needed: from this share of the full lean, down to low by that one.
# How the stretch before the breaking span bends when its legs go: it sinks over this share of its length, comes back up
# by this share of the sag to its edge, and tips up from here on.
const SINKS := 0.46
const RISES := 0.75
const TIPS_FROM := 0.27
# How the water leaves the broken edge.
const FALL_MPS := 7.0
const FALL_GRAVITY := 14.0
const FALL_STEPS := 14
const LOW_FROM_TO := Vector2(0.12, 0.45)
const BANK_ARC_DEG := 90.0
# How far off the staves the lens of a rider stays. It is held there while the ball is over the floor by the second of
# these heights, and let go under the first; held when it looks along the trough by the second of these shares, and let
# go across it by the first; and let go this angle past the rim, where it looks over the wall.
const LENS_OFF_M := 0.6
const LENS_BALL_UP_M := Vector2(-2.5, -0.5)
const LENS_ALONG := Vector2(0.5, 0.8)
const LENS_RIM := 0.25
const THICK_M := 0.35
# So far before the mouth nobody stands in the way of a ball that rolls in.
const WAY_IN_M := 20.0
# The bridge sags and its near end tips. Down to here a place still belongs to the floor, and the canyon lies far deeper.
const UNDER_FLOOR_M := 4.0
const HOOP_EVERY_M := 6.0
# Where the slack water stood for years before today's flood: this far up each wall, and up the outside one in a bend.
const OLD_WATER_ANGLE := 0.62
const OLD_WATER_LEAN := 0.35

var id := ""
var line: Line
var ground_line: Line
var radius := 7.0
var flat := 2.0
var arc_deg := 115.0
var mouth_m := 0.0
var mouth_len_m := 20.0
var spans: Array[Vector2] = []
# The span that falls in front of a rider, as an index into spans, or -1. The one before it sags, tips up under the ball
# and stands until the ball is far away.
var break_span := -1
var sag_m := 0.0
var lip_m := 0.0
# The wall on the inside of the bend stays low up to the edge, so the rider sees the far half go.
var _open_arc := PI
# The last spans, which the flood leaves standing for the fight at the end of the ride.
var held_spans := 0
var low_arc_deg := 115.0
# Up to here the inside wall stands at least upright: the bend begins where the ground outside lies nearly level with a
# low rim, and a ball that cuts the corner would be out of the ride before the water has come.
var bank_until_m := 0.0
# The lift that throws a fallen ball back up, or "".
var lift_id := ""
# Where the fast water runs, as an angle up the wall from the middle of the floor, positive to the right.
# It lies along the floor on a straight and climbs the outside wall of a bend.
var lean_deg := 0.0
var _lean := PackedFloat32Array()
var _apron := PackedFloat32Array()
# For every STEP_M from the mouth on: the left slope and the right one, from the wall to the ground, and what closes the
# space under the floor behind the last one.
var _skirts := []
var _skirts_from := 0.0
var _skirt_end := PackedVector3Array()


# A polyline with rounded corners, sampled every few metres.
class Line extends RefCounted:
	const NEAR_SEGMENTS := 5
	const NEAR_M := 12.0
	const ARC_STEPS := 20
	const LIE_REACH := 2
	const LIE_DOWN_M := 30.0

	var _near := 0
	var points := PackedVector3Array()
	var runs := PackedFloat32Array()
	var total := 0.0

	func _init(corners: Array, bend_radius: float, ease_m := 0.0, lead := PackedVector3Array()) -> void:
		points = lead + _eased(_resample(_rounded(corners, bend_radius)), ease_m)
		if not lead.is_empty() or ease_m > 0.0:
			points = _resample(points)
		runs.resize(points.size())
		_measure()

	# From here to there the floor falls away under a flying ball, and stays that much lower to the end.
	func step_down(from: float, to: float, drop_m: float) -> void:
		for i in points.size():
			points[i].y -= drop_m * smoothstep(from, to, runs[i])
		_measure()

	# From here on the line lies on the ground, and comes down to it over the first metres. The bumps are rounded off.
	func lie_on(ground: Callable, from: float) -> void:
		var first := _index(from) + 1
		var heights := PackedFloat32Array()
		for p in points:
			heights.append(float(ground.call(p.x, p.z)))
		for i in range(first, points.size()):
			var sum := 0.0
			for k in range(-LIE_REACH, LIE_REACH + 1):
				sum += heights[clampi(i + k, 0, points.size() - 1)]
			points[i].y = lerpf(points[i].y, sum / (LIE_REACH * 2 + 1), smoothstep(from, from + LIE_DOWN_M, runs[i]))
		_measure()

	# Up to `foot` the line comes down to `under_m` below the ground wherever it hangs over it. From there it leaves the
	# ground so gently that a fast ball feels no ramp, and is back at its own height at `up`. The runs stay as they are,
	# so every place given in metres stays where it is.
	func rise_from(ground: Callable, foot: float, up: float, under_m: float) -> void:
		var over := func(p: Vector3) -> float: return maxf(p.y - float(ground.call(p.x, p.z)) + under_m, 0.0)
		var most: float = over.call(at(foot))
		for i in points.size():
			if runs[i] >= up:
				break
			points[i].y -= over.call(points[i]) if runs[i] <= foot else most * (1.0 - smoothstep(foot, up, runs[i]))

	func _measure() -> void:
		total = 0.0
		for i in range(1, points.size()):
			total += points[i].distance_to(points[i - 1])
			runs[i] = total

	# Each corner becomes an arc of this radius, or the widest one its legs have room for.
	static func _rounded(corners: Array, bend_radius: float) -> PackedVector3Array:
		var out := PackedVector3Array([corners[0]])
		for i in range(1, corners.size() - 1):
			var corner: Vector3 = corners[i]
			var back: Vector3 = corners[i - 1] - corner
			var on: Vector3 = corners[i + 1] - corner
			var turn := Vector2(-back.x, -back.z).angle_to(Vector2(on.x, on.z))
			var cut := minf(bend_radius * tan(absf(turn) * 0.5), minf(back.length(), on.length()) * 0.49)
			var from := corner + back.normalized() * cut
			var radius := cut / maxf(tan(absf(turn) * 0.5), 0.001)
			var heading := Vector2(-back.x, -back.z).normalized()
			var centre := Vector2(from.x, from.z) + heading.orthogonal() * -radius * signf(turn)
			var to := corner + on.normalized() * cut
			for k in ARC_STEPS + 1:
				var share := float(k) / ARC_STEPS
				var p := centre + (Vector2(from.x, from.z) - centre).rotated(turn * share)
				var y := lerpf(lerpf(from.y, corner.y, share), lerpf(corner.y, to.y, share), share)
				out.append(Vector3(p.x, y, p.y))
		out.append(corners[corners.size() - 1])
		return out

	# A bend that starts and stops at once drops the ball off its wall. Averaging along the line lets it build up and fade.
	static func _eased(raw: PackedVector3Array, reach_m: float) -> PackedVector3Array:
		var out := raw.duplicate()
		for turn in 2:
			var from := out.duplicate()
			for i in from.size():
				var reach := mini(roundi(reach_m / STEP_M), mini(i, from.size() - 1 - i))
				var sum := Vector3.ZERO
				for k in range(-reach, reach + 1):
					sum += from[i + k]
				out[i] = sum / (reach * 2 + 1)
		return out

	static func _resample(raw: PackedVector3Array) -> PackedVector3Array:
		var length := 0.0
		for i in range(1, raw.size()):
			length += raw[i].distance_to(raw[i - 1])
		var count := maxi(2, roundi(length / STEP_M) + 1)
		var gap := length / (count - 1)
		var out := PackedVector3Array([raw[0]])
		var want := gap
		var run := 0.0
		for i in range(1, raw.size()):
			var leg := raw[i].distance_to(raw[i - 1])
			while want <= run + leg and out.size() < count - 1:
				out.append(raw[i - 1].lerp(raw[i], (want - run) / leg))
				want += gap
			run += leg
		out.append(raw[raw.size() - 1])
		return out

	# The points stand evenly except where the floor steps down, so the even guess is walked to the right one.
	func _index(d: float) -> int:
		var i := clampi(floori(d / total * (points.size() - 1)), 0, points.size() - 2)
		while i > 0 and runs[i] > d:
			i -= 1
		while i < points.size() - 2 and runs[i + 1] < d:
			i += 1
		return i

	func until(d: float) -> PackedVector3Array:
		var out := points.slice(0, _index(d) + 1)
		out.append(at(d))
		return out

	func at(d: float) -> Vector3:
		var held := clampf(d, 0.0, total)
		var i := _index(held)
		return points[i].lerp(points[i + 1], clampf((held - runs[i]) / maxf(runs[i + 1] - runs[i], 0.001), 0.0, 1.0))

	func tangent(d: float) -> Vector3:
		var i := _index(clampf(d, 0.0, total))
		var before := (points[i + 1] - points[maxi(i - 1, 0)]).normalized()
		var after := (points[mini(i + 2, points.size() - 1)] - points[i]).normalized()
		return before.lerp(after, clampf((d - runs[i]) / maxf(runs[i + 1] - runs[i], 0.001), 0.0, 1.0)).normalized()

	func side(d: float) -> Vector3:
		var t := tangent(d)
		return Vector3(-t.z, 0.0, t.x).normalized()

	# x: metres along, y: metres to the right of the floor line, z: metres above it.
	func locate(p: Vector3) -> Vector3:
		var out := _locate(p, maxi(_near - NEAR_SEGMENTS, 0), mini(_near + NEAR_SEGMENTS, points.size() - 1))
		var floor_at := at(out.x)
		if Vector2(p.x - floor_at.x, p.z - floor_at.z).length() > NEAR_M:
			out = _locate(p, 0, points.size() - 1)
		_near = _index(out.x)
		return out

	func _locate(p: Vector3, from: int, to: int) -> Vector3:
		var best := INF
		var out := Vector3.ZERO
		for i in range(from, to):
			var a := points[i]
			var ab := Vector2(points[i + 1].x - a.x, points[i + 1].z - a.z)
			var ap := Vector2(p.x - a.x, p.z - a.z)
			var t := clampf(ap.dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
			var off := ap - ab * t
			if off.length_squared() < best:
				best = off.length_squared()
				out = Vector3(lerpf(runs[i], runs[i + 1], t), signf(ab.cross(ap)) * off.length(), p.y - lerpf(a.y, points[i + 1].y, t))
		return out


static func row_in(park: Dictionary, id: String) -> Dictionary:
	for row in park.get("trough_rows", []):
		if String(row["id"]) == id:
			return row
	return {}


static func from_row(row: Dictionary) -> Self:
	var out := Self.new()
	out.id = String(row["id"])
	out.radius = float(row["radius_m"])
	out.flat = float(row["flat_m"])
	out.arc_deg = float(row["arc_deg"])
	out.mouth_m = float(row["mouth_m"])
	out.mouth_len_m = float(row["mouth_len_m"])
	out.line = Line.new(_corners(row["points"]), float(row["bend_radius_m"]), float(row["ease_m"]))
	var from := float(row["stands_m"])
	var gap: Dictionary = row.get("gap", {})
	if not gap.is_empty():
		out.line.step_down(float(gap["at_m"]), float(gap["at_m"]) + float(gap["len_m"]), float(gap["drop_m"]))
		out.sag_m = float(gap["sag_m"])
		out.lip_m = float(gap["lip_m"])
		out._open_arc = acos(1.0 - float(gap["open_wall_m"]) / out.radius)
	out.ground_line = Line.new(_corners(row["ground_points"]), float(row["bend_radius_m"]), 0.0, out.line.until(from))
	out.held_spans = int(row["held_spans"])
	out._cut_spans(from, int(row["spans"]), gap)
	out.lean_deg = float(row["lean_deg"])
	out.lift_id = String(row.get("lift", ""))
	out.low_arc_deg = rad_to_deg(acos(1.0 - float(row["low_wall_m"]) / out.radius))
	out._lean_bends()
	out.bank_until_m = out._bend_end(from)
	return out


# Where the bend at this place is over, or the place itself when the trough runs straight there.
func _bend_end(d: float) -> float:
	var least := deg_to_rad(maxf(lean_deg, 1.0)) * LOW_FROM_TO.x
	var way := signf(lean(d))
	while d < line.total and lean(d) * way > least:
		d += STEP_M
	return d


# `count` equal spans, or as near to equal as the breaking one between them allows. The held ones are what lies behind it.
func _cut_spans(from: float, count: int, gap: Dictionary) -> void:
	var stretches := [Vector2(from, line.total)]
	if not gap.is_empty():
		var at := float(gap["at_m"])
		stretches = [Vector2(from, at - float(gap["sags_m"])), Vector2(at + float(gap["len_m"]), line.total)]
	for stretch: Vector2 in stretches:
		var parts := maxi(1, roundi(count * (stretch.y - stretch.x) / (line.total - from)))
		if held_spans > 0 and break_span >= 0:
			parts = held_spans
		for i in parts:
			spans.append(Vector2(lerpf(stretch.x, stretch.y, float(i) / parts), lerpf(stretch.x, stretch.y, float(i + 1) / parts)))
		if not gap.is_empty() and break_span < 0:
			var edge := stretch.y + float(gap["sags_m"])
			break_span = spans.size() + 1
			spans.append_array([Vector2(stretch.y, edge), Vector2(edge, edge + float(gap["len_m"]))])


static func _corners(raw: Array) -> Array:
	return raw.map(func(p: Array) -> Vector3: return Vector3(float(p[0]), float(p[1]), float(p[2])))


# Where the bend begins, the edge, and the far end of what falls.
func bow_span() -> Vector3:
	return Vector3(spans[break_span - 1].x, spans[break_span].x, spans[break_span].y)


# How far the deck stands over or under its line here, while the bridge breaks. `sag` and `tip` go from 0 to 1.
# trough_bow.gdshaderinc bends the picture the same way.
func bow(d: float, sag: float, tip: float) -> float:
	if break_span < 1 or d <= spans[break_span - 1].x or d >= spans[break_span].y:
		return 0.0
	var from := spans[break_span - 1].x
	var edge := spans[break_span].x
	if d > edge:
		return -sag * sag_m * (1.0 - RISES) * (1.0 - smoothstep(edge, spans[break_span].y, d))
	var share := (d - from) / (edge - from)
	return -sag * sag_m * (smoothstep(0.0, SINKS, share) - RISES * smoothstep(SINKS, 1.0, share)) \
		+ tip * (lip_m + sag_m * (1.0 - RISES)) * pow(maxf(share - TIPS_FROM, 0.0) / (1.0 - TIPS_FROM), 2.0)


# The mouth is a wide shallow apron that closes up into the full half round.
func _closed(d: float) -> float:
	return smoothstep(mouth_m, mouth_m + mouth_len_m, d)


func half_width(d: float) -> float:
	return radius + lerpf(MOUTH_FLAT_M, flat, _closed(d)) * 0.5


# How far off the middle a ball is still between the walls, and not leaning on them from outside.
func inside_half(d: float) -> float:
	return radius * INSIDE_SHARE + lerpf(MOUTH_FLAT_M, flat, _closed(d)) * 0.5


# How many metres inside the trough this place in the world lies, up to its nearest wall, its mouth or its end. Under zero
# it lies that far outside. What is over the floor counts as inside at any height, what stands under the trough does not.
# It is asked of the trough as it was built, broken bridge and fallen spans included.
func room_inside(place: Vector3) -> float:
	var at := line._locate(place, 0, line.points.size() - 1)
	var past_end := (place - line.at(line.total)).dot(line.tangent(line.total))
	return minf(minf(half_width(at.x) - absf(at.y), at.z + UNDER_FLOOR_M), minf(at.x - mouth_m, -past_end))


# This place, or the nearest one beside the trough when a body of this radius would stand in it, on it or under it.
# Before the mouth the way in stays free too. Heights are left as they were.
func beside(place: Vector3, body_radius: float) -> Vector3:
	var at := line._locate(place, 0, line.points.size() - 1)
	var before := (line.at(mouth_m) - place).dot(line.tangent(mouth_m)) if at.x <= mouth_m else 0.0
	var past := (place - line.at(line.total)).dot(line.tangent(line.total))
	var free := half_width(maxf(at.x, mouth_m)) + body_radius + _skirt_out(at.x, at.y)
	if before > WAY_IN_M + body_radius or past > body_radius or absf(at.y) >= free:
		return place
	return place + line.side(at.x) * ((free if at.y >= 0.0 else -free) - at.y)


# Lays the mouth's floor on the real ground up to its front edge and lets it rise to the first stand, then sinks what is
# left of that edge. `ground` is asked here and never again.
func seat_mouth(ground: Callable) -> void:
	_apron.clear()
	for way: Line in [line, ground_line]:
		way.rise_from(ground, mouth_m, spans[0].x, APRON_SUNK_M)
	for p in ring(mouth_m):
		_apron.append(minf(float(ground.call(p.x, p.z)) - APRON_SUNK_M - p.y, 0.0))


# Lays the way along the canyon floor on the real ground, so water that runs there never hangs over it.
func seat_ground_line(ground: Callable) -> void:
	ground_line.lie_on(ground, spans[0].x)


# Lays the two boarded slopes beside the low part of the floor. The mouth must be seated. `ground` is asked here only.
func seat_skirts(ground: Callable) -> void:
	_skirts.clear()
	_skirt_end.clear()
	_skirts_from = mouth_m
	var last := mouth_m
	while last + STEP_M <= spans[0].x and _under_floor(last, ground) < SKIRT_ROOM_M:
		last += STEP_M
	for i in roundi((last - mouth_m) / STEP_M) + 1:
		var d := mouth_m + i * STEP_M
		var wide := lerpf(SKIRT_CLOSED, 1.0, smoothstep(0.0, SKIRT_CLOSES_M, last - d))
		_skirts.append([_skirt(d, -1, wide, ground), _skirt(d, 1, wide, ground)])
	_close_skirts(last, ground)


# The same slopes at the other end, where the floor comes down to the ground.
func seat_end_skirts(ground: Callable) -> void:
	_skirts.clear()
	_skirt_end.clear()
	var low := line.total
	while low > KEEL_M.x and _under_floor(low - STEP_M, ground) < SKIRT_ROOM_M:
		low -= STEP_M
	_skirts_from = low - KEEL_M.x
	for i in floori((line.total - _skirts_from) / STEP_M) + 1:
		var d := _skirts_from + i * STEP_M
		var share := clampf((d - _skirts_from) / (KEEL_M.x + KEEL_M.y), 0.0, 1.0)
		var up_wall := rad_to_deg(asin(share * sin(deg_to_rad(SKIRT_FROM_DEG))))
		var wide := SKIRT_CLOSED * share + (1.0 - SKIRT_CLOSED) * smoothstep(0.0, SKIRT_CLOSES_M, d - _skirts_from - KEEL_M.x - KEEL_M.y)
		_skirts.append([_skirt(d, -1, wide, ground, up_wall), _skirt(d, 1, wide, ground, up_wall)])


# The stations of both slopes down the trough: [left, right], each from the wall to the foot.
func slopes() -> Array:
	return _skirts.duplicate(true)


func _under_floor(d: float, ground: Callable) -> float:
	var at := line.at(d)
	return at.y - float(ground.call(at.x, at.z))


func _skirt(d: float, way: int, wide: float, ground: Callable, up_wall := SKIRT_FROM_DEG) -> PackedVector3Array:
	var from := _up_wall(d, way, deg_to_rad(up_wall))
	var tall := from.y - float(ground.call(from.x, from.z))
	var bend := smoothstep(SKIRT_BEND_WALL.x, SKIRT_BEND_WALL.y, _up_wall(d, way, PI).y - from.y)
	var sunk := minf(SKIRT_END_M, tall * 0.15)
	var out := PackedVector3Array()
	for i in SKIRT_STEPS + 1:
		var share := float(i) / SKIRT_STEPS
		var turned := share * PI * 0.5
		var off := lerpf(share, 1.0 - cos(turned), bend)
		var up := lerpf((1.0 - share) * (1.0 - share), 1.0 - sin(turned), bend)
		var p := from + line.side(d) * way * maxf(tall, 0.0) * SKIRT_OUT * wide * off
		p.y = float(ground.call(p.x, p.z)) + tall * up - sunk * off * off if tall > 0.0 else from.y - SKIRT_SUNK_M
		out.append(p)
	return out


# The place on the drawn wall this far up it, or on its rim.
func _up_wall(d: float, way: int, angle: float) -> Vector3:
	var full := deg_to_rad(lerpf(MOUTH_ARC_DEG, arc_deg, _closed(d)))
	var k := PROFILE * 0.5 * (1.0 + way * minf(angle, full) / full)
	var points := ring(d)
	return points[int(k)].lerp(points[mini(int(k) + 1, PROFILE)], k - int(k))


# A boarded wall across, from the ground up to the floor and to both slopes.
func _close_skirts(d: float, ground: Callable) -> void:
	var over := PackedVector3Array(_skirts[-1][0])
	over.reverse()
	for i in range(1, PROFILE):
		var angle := deg_to_rad(SKIRT_FROM_DEG) * (float(i) / PROFILE * 2.0 - 1.0)
		over.append(_up_wall(d, -1 if angle < 0.0 else 1, absf(angle)))
	over.append_array(_skirts[-1][1])
	for i in over.size() - 1:
		var a := over[i]
		var b := over[i + 1]
		var under_a := Vector3(a.x, minf(float(ground.call(a.x, a.z)) - SKIRT_SUNK_M, a.y), a.z)
		var under_b := Vector3(b.x, minf(float(ground.call(b.x, b.z)) - SKIRT_SUNK_M, b.y), b.z)
		_skirt_end.append_array([a, b, under_b, a, under_b, under_a])


# How far the slope on this side of the trough reaches out from the wall here.
func _skirt_out(d: float, across: float) -> float:
	var i := roundi((d - _skirts_from) / STEP_M)
	if i < 0 or i >= _skirts.size():
		return 0.0
	var slope: PackedVector3Array = _skirts[i][0 if across < 0.0 else 1]
	return Vector2(slope[0].x - slope[-1].x, slope[0].z - slope[-1].z).length()


# {"faces": for collision, "arrays": for drawing}, or nothing where no slope is needed.
func skirts() -> Dictionary:
	if _skirts.size() < 2:
		return {}
	var faces := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var across := PackedVector2Array()
	for way in 2:
		for i in _skirts.size() - 1:
			var here: PackedVector3Array = _skirts[i][way]
			var next: PackedVector3Array = _skirts[i + 1][way]
			for k in SKIRT_STEPS:
				var corners := [here[k], next[k], next[k + 1], here[k], next[k + 1], here[k + 1]]
				var up: Vector3 = (corners[2] - corners[0]).cross(corners[1] - corners[0]).normalized()
				up *= -1.0 if up.y < 0.0 else 1.0
				for c in 6:
					var further: bool = c in [1, 2, 4]
					var p: Vector3 = corners[c]
					var start: Vector3 = next[0] if further else here[0]
					faces.append(p)
					normals.append(up)
					uvs.append(Vector2(_skirts_from + (i + int(further)) * STEP_M, way * 2.0 - 1.0))
					across.append(Vector2((way * 2.0 - 1.0) * (radius * deg_to_rad(SKIRT_FROM_DEG) + p.distance_to(start)), radius))
	var last := _skirts_from + (_skirts.size() - 1) * STEP_M
	var middle := line.at(last)
	for p in _skirt_end:
		faces.append(p)
		normals.append(line.tangent(last))
		uvs.append(Vector2((p - middle).dot(line.side(last)), 1.0))
		across.append(Vector2(p.y - middle.y, radius))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = faces
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = across
	return {"faces": faces, "arrays": arrays}


# A place on the left of the mouth's front edge, this far outside its wing. Its height is the floor's.
func beside_mouth(off: float) -> Vector3:
	return line.at(mouth_m) - line.side(mouth_m) * (half_width(mouth_m) + off)


func wall_height() -> float:
	return radius * (1.0 - cos(deg_to_rad(arc_deg)))


# How far up each wall goes here, left and right, as angles. In a bend the outside one stands and curls, and over the
# inside one you see out.
func arcs(d: float) -> Vector2:
	var full := lerpf(MOUTH_ARC_DEG, arc_deg, _closed(d))
	var lean_share := lean(d) / deg_to_rad(maxf(lean_deg, 1.0))
	var lowest := maxf(low_arc_deg, BANK_ARC_DEG) if d < bank_until_m else low_arc_deg
	var low := func(share: float) -> float: return deg_to_rad(lerpf(full, minf(full, lowest), smoothstep(LOW_FROM_TO.x, LOW_FROM_TO.y, share)))
	var out := Vector2(low.call(lean_share), low.call(-lean_share))
	if break_span > 0 and d >= spans[break_span - 1].x and d <= spans[break_span].x:
		var side := inner_side()
		out[side] = minf(out[side], _open_arc)
	return out


# Which wall the rider looks over on the way to the breaking span: 0 the left one, 1 the right one.
func inner_side() -> int:
	return 0 if lean(spans[break_span - 1].x) > 0.0 else 1


# With `cut` each facet is that many, on the same curve.
func ring(d: float, cut := 1) -> PackedVector3Array:
	var arc := arcs(d)
	var floor_half := lerpf(MOUTH_FLAT_M, flat, _closed(d)) * 0.5
	var at := line.at(d)
	var side := line.side(d)
	var out := PackedVector3Array()
	for k in PROFILE * cut + 1:
		var a := _angle(d, float(k) / cut, arc)
		out.append(at + side * (radius * sin(a) + floor_half * clampf(a / FOOT_RAD, -1.0, 1.0)) + Vector3.UP * radius * (1.0 - cos(a)))
	if d < mouth_m + APRON_M and not _apron.is_empty():
		var sunk := 1.0 - smoothstep(mouth_m, mouth_m + APRON_M, d)
		for k in out.size():
			out[k].y += lerpf(_apron[k / cut], _apron[mini(k / cut + 1, PROFILE)], float(k % cut) / cut) * sunk
	var straight := _beside_bridge(d) if cut > 1 else 0.0
	if straight > 0.0:
		var drawn := ring(d)
		for k in out.size():
			out[k] = out[k].lerp(drawn[k / cut].lerp(drawn[mini(k / cut + 1, PROFILE)], float(k % cut) / cut), straight)
	return out


# 1 at the ends of the bridge that breaks and on it, falling to 0 beside it.
func _beside_bridge(d: float) -> float:
	if break_span < 1:
		return 0.0
	var bridge := bow_span()
	return smoothstep(bridge.x - SEAM_M, bridge.x, d) * (1.0 - smoothstep(bridge.z, bridge.z + SEAM_M, d))


# The outer face of the staves, one thickness off the inner one.
func _skin(d: float) -> PackedVector3Array:
	var out := ring(d)
	var arc := arcs(d)
	var side := line.side(d)
	for k in out.size():
		var a := _angle(d, k, arc)
		out[k] += (side * sin(a) + Vector3.DOWN * cos(a)) * THICK_M
	return out


# The points sit at the same angles however high the wall goes, and the ones past its top fall together on the rim.
# Points that spread and closed with the height made waves in the planks between them.
func _angle(d: float, k: float, arc: Vector2) -> float:
	var a := (k / PROFILE * 2.0 - 1.0) * deg_to_rad(lerpf(MOUTH_ARC_DEG, arc_deg, _closed(d)))
	return clampf(a, -arc.x, arc.y)


# Straight off the wall into the trough, at each point of a ring.
func _inward(d: float) -> PackedVector3Array:
	var arc := arcs(d)
	var side := line.side(d)
	var out := PackedVector3Array()
	for k in PROFILE + 1:
		var a := _angle(d, k, arc)
		out.append(side * -sin(a) + Vector3.UP * cos(a))
	return out


# At each point of a ring: metres along the wall from the middle of the floor, positive to the right, and how many metres
# up the wall it is from where the water used to stand.
func _marks(d: float, points: PackedVector3Array) -> PackedVector2Array:
	var arc := arcs(d)
	var over := lean(d)
	var out := PackedVector2Array()
	out.resize(PROFILE + 1)
	for way: int in [-1, 1]:
		var run := 0.0
		for i in PROFILE / 2 + 1:
			var k: int = PROFILE / 2 + i * way
			if i > 0:
				run += points[k].distance_to(points[k - way])
			out[k] = Vector2(run * way, (absf(_angle(d, k, arc) - over * OLD_WATER_LEAN) - OLD_WATER_ANGLE) * radius)
	return out


func _lean_bends() -> void:
	var raw := PackedFloat32Array()
	for i in line.points.size():
		var before := line.points[i] - line.points[maxi(i - 1, 0)]
		var after := line.points[mini(i + 1, line.points.size() - 1)] - line.points[i]
		var turn := Vector2(before.x, before.z).angle_to(Vector2(after.x, after.z)) if before != Vector3.ZERO and after != Vector3.ZERO else 0.0
		raw.append(-clampf(turn / STEP_M * LEAN_FULL_RADIUS_M, -1.0, 1.0) * deg_to_rad(lean_deg))
	var reach := roundi(LEAN_OVER_M / STEP_M)
	for i in raw.size():
		var sum := 0.0
		for k in range(-reach, reach + 1):
			sum += raw[clampi(i + k, 0, raw.size() - 1)]
		_lean.append(sum / (reach * 2 + 1))


func lean(d: float) -> float:
	var i := line._index(clampf(d, 0.0, line.total))
	return lerpf(_lean[i], _lean[i + 1], clampf((d - line.runs[i]) / STEP_M, 0.0, 1.0))


# The point on the inside face at this angle up the wall.
func on_wall(d: float, angle: float) -> Vector3:
	return line.at(d) + line.side(d) * (radius * sin(angle) + signf(angle) * flat * 0.5) + Vector3.UP * radius * (1.0 - cos(angle))


# How far up the wall a ball stands, as the same angle, from what Line.locate says about it.
func angle_of(at: Vector3) -> float:
	return atan2(signf(at.y) * maxf(absf(at.y) - flat * 0.5, 0.0), radius - at.z)


# Where the lens goes that follows this ball and looks this way: off the outside of a wall and back between the two.
# In a bend the ball rides the outside wall, and the straight line behind it runs out through the staves.
func eye_inside(eye: Vector3, ball: Vector3, looks: Vector3, sag: float, tip: float) -> Vector3:
	var rides := line.locate(ball)
	var at := line.locate(eye)
	at.z -= bow(at.x, sag, tip)
	var along := absf(Vector3(looks.x, 0.0, looks.z).normalized().dot(line.tangent(rides.x)))
	var hold := smoothstep(mouth_m, mouth_m + APRON_M, at.x) * smoothstep(LENS_BALL_UP_M.x, LENS_BALL_UP_M.y, rides.z) \
		* smoothstep(LENS_ALONG.x, LENS_ALONG.y, along) * (1.0 - smoothstep(0.0, 1.0, absf(rides.y) - half_width(rides.x)))
	var off := Vector2(maxf(absf(at.y) - half_width(at.x) + radius, 0.0), at.z - radius)
	var rim := arcs(at.x)[0 if at.y < 0.0 else 1]
	hold *= 1.0 - smoothstep(rim, rim + LENS_RIM, atan2(off.x, -off.y))
	var over := off.length() - (radius - LENS_OFF_M)
	if over <= 0.0 or hold <= 0.0:
		return eye
	var back := off.normalized() * over * hold
	return eye - line.side(at.x) * signf(at.y) * back.x - Vector3.UP * back.y


# The inner face to roll on, finer than the drawn one.
func solid(from: float, to: float, origin := Transform3D.IDENTITY) -> PackedVector3Array:
	var count := maxi(1, roundi((to - from) / STEP_M))
	var inverse := origin.affine_inverse()
	var out := PackedVector3Array()
	var last := inverse * ring(from, SOLID_CUT)
	for i in range(1, count + 1):
		var next := inverse * ring(lerpf(from, to, float(i) / count), SOLID_CUT)
		for k in PROFILE * SOLID_CUT:
			# Past a rim the points of a ring lie on each other.
			if not (last[k].is_equal_approx(last[k + 1]) and next[k].is_equal_approx(next[k + 1])):
				out.append_array([last[k], next[k + 1], next[k], last[k], last[k + 1], next[k + 1]])
		last = next
	return out


# {"faces": for collision, corner for corner the inner face of "arrays", which is for drawing}, in the frame of `origin`.
func piece(from: float, to: float, origin := Transform3D.IDENTITY) -> Dictionary:
	var count := maxi(1, roundi((to - from) / STEP_M))
	var inverse := origin.affine_inverse()
	var rings: Array[PackedVector3Array] = []
	var skins: Array[PackedVector3Array] = []
	var inward: Array[PackedVector3Array] = []
	var marks: Array[PackedVector2Array] = []
	for i in count + 1:
		var d := lerpf(from, to, float(i) / count)
		rings.append(inverse * ring(d))
		skins.append(inverse * _skin(d))
		inward.append(Transform3D(inverse.basis) * _inward(d))
		marks.append(_marks(d, rings[i]))
	var faces := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var across := PackedVector2Array()
	for i in count:
		var along := [lerpf(from, to, float(i) / count), lerpf(from, to, float(i + 1) / count)]
		for k in PROFILE:
			for corner: Vector2i in CUT:
				var r := i + corner.x
				var c := k + corner.y
				faces.append(rings[r][c])
				normals.append(inward[r][c])
				uvs.append(Vector2(along[corner.x], float(c) / PROFILE * 2.0 - 1.0))
				across.append(marks[r][c])
	var drawn := faces.duplicate()
	for i in count:
		var starts := lerpf(from, to, float(i) / count)
		var ends := lerpf(from, to, float(i + 1) / count)
		for q in PROFILE + 2:
			# The two rims first, then the outer face.
			var k := q - 2
			var j := k + 1
			var c: PackedVector3Array
			if q == 0:
				k = 0
				j = 0
				c = PackedVector3Array([rings[i][0], skins[i][0], skins[i + 1][0], rings[i + 1][0]])
			elif q == 1:
				k = PROFILE
				j = PROFILE
				c = PackedVector3Array([skins[i][k], rings[i][k], rings[i + 1][k], skins[i + 1][k]])
			else:
				c = PackedVector3Array([skins[i][k], skins[i][j], skins[i + 1][j], skins[i + 1][k]])
			drawn.append_array([c[0], c[1], c[2], c[0], c[2], c[3]])
			if q < 2:
				var up := (c[3] - c[0]).cross(c[1] - c[0]).normalized()
				normals.append_array([up, up, up, up, up, up])
			else:
				normals.append_array([-inward[i][k], -inward[i][j], -inward[i + 1][j], -inward[i][k], -inward[i + 1][j], -inward[i + 1][k]])
			var left := float(k) / PROFILE * 2.0 - 1.0
			var right := float(j) / PROFILE * 2.0 - 1.0
			uvs.append_array([Vector2(starts, left), Vector2(starts, right), Vector2(ends, right), Vector2(starts, left), Vector2(ends, right), Vector2(ends, left)])
			across.append_array([marks[i][k], marks[i][j], marks[i + 1][j], marks[i][k], marks[i + 1][j], marks[i + 1][k]])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = drawn
	arrays[Mesh.ARRAY_TEX_UV2] = across
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	return {"faces": faces, "arrays": arrays}


# Where each pair of legs stands under a stretch: the floor point and its side direction.
func bents(from: float, to: float, count: int) -> Array:
	return range(count).map(func(i: int) -> Dictionary: return _frame_at(lerpf(from, to, (i + 0.5) / count)))


# Where the iron hoops of a stretch go round the outside, in step with the ones the shell's shader draws inside.
func hoops(from: float, to: float) -> Array:
	# trough_shell.gdshader paints one every 3 m from 1.5 m on, and every second one has its iron outside too.
	return range(ceili(from / HOOP_EVERY_M - 0.25), ceili(to / HOOP_EVERY_M - 0.25)).map(func(i: int) -> Dictionary:
		return _frame_at((i + 0.25) * HOOP_EVERY_M))


func _frame_at(d: float) -> Dictionary:
	var arc := arcs(d)
	return {"d": d, "at": line.at(d), "side": line.side(d), "walls": Vector2(radius * (1.0 - cos(arc.x)), radius * (1.0 - cos(arc.y)))}


# The water sheet: each vertex holds its floor point, the way across it, [metres along, -1 to 1 across]
# and the lean of the fast water there.
static func sheet(over: Line, from: float, lean_at := Callable()) -> Array:
	const ACROSS := 28
	const ROW_M := 0.75
	var points := PackedVector3Array()
	var sides := PackedVector3Array()
	var uvs := PackedVector2Array()
	var leans := PackedVector2Array()
	var indices := PackedInt32Array()
	var count := maxi(2, roundi((over.total - from) / ROW_M))
	for i in count + 1:
		var d := lerpf(from, over.total, float(i) / count)
		var at := over.at(d)
		var side := over.side(d)
		var lean := Vector2(lean_at.call(d) if lean_at.is_valid() else 0.0, 0.0)
		for k in ACROSS + 1:
			points.append(at)
			sides.append(side)
			uvs.append(Vector2(d, lerpf(-1.0, 1.0, float(k) / ACROSS)))
			leans.append(lean)
		if i == 0:
			continue
		for k in ACROSS:
			var b := i * (ACROSS + 1) + k
			var a := b - ACROSS - 1
			indices.append_array([a, b, a + 1, a + 1, b, b + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = sides
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = leans
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


# The curtain off the broken edge: UV holds [-1 to 1 across, metres fallen], UV2.x how high over the floor it leaves.
func fall_sheet(drop_m: float) -> Array:
	var from := spans[break_span].x
	var edge := ring(from)
	var along := line.tangent(from)
	var flat := Vector3(along.x, 0.0, along.z).normalized()
	var floor_at := line.at(from).y
	var last := sqrt(2.0 * drop_m / FALL_GRAVITY)
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var heights := PackedVector2Array()
	var indices := PackedInt32Array()
	for j in FALL_STEPS + 1:
		var time := last * j / FALL_STEPS
		var fallen := 0.5 * FALL_GRAVITY * time * time
		for k in edge.size():
			points.append(edge[k] + flat * FALL_MPS * time + Vector3.DOWN * fallen)
			normals.append(flat)
			uvs.append(Vector2(float(k) / (edge.size() - 1) * 2.0 - 1.0, fallen))
			heights.append(Vector2(edge[k].y - floor_at, 0.0))
			if j > 0 and k > 0:
				var b := j * edge.size() + k
				var a := b - edge.size()
				indices.append_array([a - 1, b - 1, a, a, b - 1, b])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = heights
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays
