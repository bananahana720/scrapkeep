extends RefCounted

# The rules of riding a flood down a trough: where the water is, how it pushes, which spans have dropped,
# and how the ride ends. It holds no node, so a test can step it with made-up balls.
#
# The water only ever pushes along the trough. It never aims or slows the ball, and a ball rolling against it is
# lifted and let through.
#
# One ride may use both lines: a ball that leaves the trough goes on along the ground below, with the same marks to pass.

const Route := preload("res://src/world/route.gd")
const Trough := preload("res://src/world/trough.gd")

enum { DRY, RUNNING, DRAINED }

const ENTER_M := Vector2(6.0, 60.0)
const MARKS := 6
const MARK_REACH_M := 0.5

# Faster than a ball that takes its time, slower than one that boosts.
const FRONT_MPS := 27.0
const CHASE_MPS := 50.0
# A ride's water starts this far behind the ball, near enough to be seen and heard at once.
const STARTS_BEHIND_M := 50.0
# Behind a ball that is faster it hurries, the more the further ahead that is, and so it stays between these two.
const HURRIES_M := Vector2(40.0, 60.0)
const SURF_AHEAD_M := 14.0
const SURF_BEHIND_M := 8.0
# Off the fast line the front leaves you behind: a ball that nobody steers must not keep up with it.
const SURF_PUSH := Vector2(3.0, 19.0)
const SURF_CAP_MPS := 40.0
const BODY_M := 300.0
const BODY_MPS := Vector2(21.0, 35.0)
const BODY_PUSH := Vector2(7.0, 15.0)
const FAST_LINE_DEG := 18.0
const CREST_M := 4.6
const BODY_DEEP_M := 2.6
const RIDE_HEADROOM_M := 13.0
# How the water is drawn, as trough_water.gdshader has it: over how many metres it goes from as wide as the ground to as
# wide as the trough, how much of its lean stays and between which distances behind the front it loses the rest, and how
# much lower it stands at its edges.
const WIDE_ENDS_M := 12.0
const LEAN_STAYS := 0.2
const LEAN_SINKS_M := Vector2(8.0, 40.0)
const WATER_ROUNDS := 0.35
# Shallower than this it wets nobody. The ground lies up to so far under the line the water runs on.
const WET_DEEP_M := 0.5
const GROUND_ROUGH_M := 3.0
const BALL_M := 1.0

const SPAN_CLEAR_M := 20.0
const SPAN_LAG_M := 6.0
const SPAN_GAP_S := 0.55
# The first leg under the bridge goes when the ball is this near the edge, where the bend still shows the legs from the side.
# A fast ball needs the seconds instead.
const BREAK_NEAR_M := 88.0
const BREAK_LEAD_S := 3.0
# It groans this much earlier.
const GROAN_S := 0.6
# After the first leg: when the deck sags, and when the far half tears off and falls.
const SAG_S := Vector2(0.55, 1.9)
const SNAP_S := 2.05
# The near half comes down behind a rider who fell into the canyon: it groans no sooner than this after they are down, so
# that they can turn round, and falls this long after that. A groan longer ago than the last is forgotten.
const NEAR_WAITS_S := 0.5
const NEAR_GROANS_S := 1.0
const NEAR_FORGETS_S := 4.0
# The near half tips up as the ball rolls over its last metres, and never faster than this share of the way a second.
const TIP_RUN_M := 20.0
const TIP_PER_S := 2.0
# The water hurries so that it goes over the edge this long before the ball.
const WATER_FIRST_S := 0.35
const FLOAT_ACCEL := 40.0
const FLOAT_DAMP := 5.0

const OUT_BELOW_M := 4.0
const OUT_S := 0.5
const GROUND_HALF_M := 16.0
const GROUND_OUT_M := 75.0
const MOUTH_OUT_M := 34.0
const DRY_FINISH_S := 40.0

var trough: Trough
var ring := Vector2.ZERO
var route
var gates: Array[Vector2] = []
var gate_distances: Array[float] = []
var gate_heights: Array[float] = []
var next_gate := 0
var phase := DRY
var front := 0.0
# The same water, measured along the trough. It is `front` until the ball goes on below.
var trough_front := 0.0
# The payout asks whether you finished further ahead of the water than this.
var front_start := -SURF_AHEAD_M
var elapsed := 0.0
var caught := false
var fallen := PackedByteArray()
var on_ground_line := false
# Seconds since the first leg under the bridge went, or -1. `sag` and `tip` are how far the deck has bent, 0 to 1.
var breaking_s := -1.0
var sag := 0.0
var tip := 0.0
# Seconds since the near half began to groan, or -1.
var near_groans_s := -1.0

# Where the water of the next ride starts.
var _from := 0.0
var _out_s := 0.0
var _since_span := 0.0
var _ended := false
# How long the rider has been down there, or -1.
var _below_s := -1.0
var _at := Vector3.ZERO
var _speed := 0.0


func _init(from: Trough) -> void:
	trough = from
	fallen.resize(trough.spans.size())
	_take_line(false)


func _take_line(ground: bool) -> void:
	on_ground_line = ground
	var over := line()
	var flat := PackedVector2Array()
	for p in over.points:
		flat.append(Vector2(p.x, p.z))
	route = Route.new(flat)
	var mouth := over.at(trough.mouth_m)
	ring = Vector2(mouth.x, mouth.z)
	gates.clear()
	gate_distances.clear()
	gate_heights.clear()
	for i in MARKS:
		var d := lerpf(trough.mouth_m + 60.0, over.total - 8.0, float(i) / (MARKS - 1))
		var p := over.at(d)
		gate_distances.append(d)
		gates.append(Vector2(p.x, p.z))
		gate_heights.append(p.y)


func line() -> Trough.Line:
	return trough.ground_line if on_ground_line else trough.line


func comes_behind(ball: Vector3) -> void:
	_from = maxf(trough.line.locate(ball).x - STARTS_BEHIND_M, 0.0)


# The trestle decides the line: while it stands you ride the trough, afterwards you ride where it stood.
func begin() -> void:
	_take_line(standing() == 0)
	next_gate = 0
	phase = RUNNING
	front = _from
	trough_front = _from
	elapsed = 0.0
	caught = false
	_ended = false
	_below_s = -1.0
	near_groans_s = -1.0
	_out_s = 0.0


# The spans the flood still has to take. The held ones behind them do not count.
func standing() -> int:
	return fallen.slice(0, _floods()).count(0)


func _floods() -> int:
	return trough.spans.size() - trough.held_spans


# Drops the first held span that is clear of every one of these places, and says which, or -1.
func drop_held(places: Array[Vector3]) -> int:
	for i in range(_floods(), trough.spans.size()):
		if fallen[i] == 0 and _is_clear(i, places):
			fallen[i] = 1
			return i
	return -1


func held_standing() -> int:
	return fallen.slice(_floods()).count(0)


# Out of the trough and still in the canyon: the ride goes on below, as far ahead of the water as it was.
func _go_on_below(ball: Vector3) -> bool:
	var below := trough.ground_line.locate(ball)
	if on_ground_line or absf(below.y) > GROUND_OUT_M:
		return false
	var lead := trough.line.locate(ball).x - trough_front
	_take_line(true)
	front = below.x - lead
	_at = below
	_out_s = 0.0
	while next_gate < MARKS - 1 and below.x >= gate_distances[next_gate]:
		next_gate += 1
	return true


# Back on the trough from below, by a throw.
func _back_up(ball: Vector3) -> void:
	if not on_ground_line or standing() == 0:
		return
	var at := trough.line.locate(ball)
	if not in_trough(at) or at.x < trough.spans[0].x or span_at(at.x) < 0 or fallen[span_at(at.x)] == 1:
		return
	var passed := next_gate
	_take_line(false)
	front = trough_front
	_at = at
	next_gate = 0
	while next_gate < MARKS - 1 and (next_gate < passed or at.x >= gate_distances[next_gate]):
		next_gate += 1


func span_at(d: float) -> int:
	for i in trough.spans.size():
		if d >= trough.spans[i].x and d <= trough.spans[i].y:
			return i
	return -1


# Won or lost, though the water may still be running.
func finished() -> bool:
	return _ended


# The water has gone and nobody is still on the way down.
func over() -> bool:
	return phase == DRAINED and _ended


func ready_again() -> void:
	phase = DRY


# A ball well inside the mouth, on its floor. One rolling past the outside of a wing starts nothing.
func enters(ball: Vector3) -> bool:
	var at := trough.line.locate(ball)
	return at.x >= trough.mouth_m + ENTER_M.x and at.x <= trough.mouth_m + ENTER_M.y and absf(at.y) <= trough.inside_half(at.x) and at.z > 0.0 and at.z < RIDE_HEADROOM_M


func in_trough(at: Vector3) -> bool:
	return absf(at.y) <= trough.radius + trough.flat + 1.0 and at.z > -1.5 and at.z < RIDE_HEADROOM_M


# "won" at the end of the line, "lost" when the ride is over any other way, "" while it goes on.
func step(delta: float, ball: Vector3, velocity: Vector3) -> String:
	if phase == DRY:
		return ""
	elapsed += delta
	_speed = velocity.length()
	if not _ended:
		_back_up(ball)
	var over := line()
	_at = over.locate(ball)
	_bend(delta)
	var ran := _front_mps() * delta
	front += ran
	trough_front += ran
	caught = not _ended and _in_water(_at)
	if front - BODY_M > over.total and trough_front - BODY_M > trough.line.total:
		phase = DRAINED
	if _ended:
		return ""
	while next_gate < MARKS and _at.x >= gate_distances[next_gate] - MARK_REACH_M and _riding():
		next_gate += 1
	if next_gate == MARKS:
		_ended = true
		return "won"
	_out_s = 0.0 if _riding() else _out_s + delta
	if _out_s >= OUT_S and _go_on_below(ball):
		return ""
	if _out_s >= OUT_S or front > over.total + FRONT_MPS * DRY_FINISH_S:
		_ended = true
		return "lost"
	return ""


func _front_mps() -> float:
	if breaking_s >= 0.0 and not on_ground_line and trough_front < trough.spans[trough.break_span].x:
		var edge := trough.spans[trough.break_span].x
		var left := (edge - _at.x) / maxf(_speed, 1.0) - WATER_FIRST_S
		return clampf((edge - trough_front) / maxf(left, 0.1), FRONT_MPS, CHASE_MPS)
	return FRONT_MPS if _ended else lerpf(FRONT_MPS, CHASE_MPS, smoothstep(HURRIES_M.x, HURRIES_M.y, _at.x - front))


func _bend(delta: float) -> void:
	if breaking_s < 0.0:
		return
	breaking_s += delta
	sag = pow(clampf(inverse_lerp(SAG_S.x, SAG_S.y, breaking_s), 0.0, 1.0), 1.6)
	if breaking_s >= SNAP_S and not on_ground_line:
		var edge := trough.spans[trough.break_span].x
		tip = maxf(tip, move_toward(tip, clampf((_at.x - edge + TIP_RUN_M) / TIP_RUN_M, 0.0, 1.0), TIP_PER_S * delta))


func _riding() -> bool:
	if on_ground_line and _at.x > trough.spans[0].x:
		return absf(_at.y) <= GROUND_OUT_M
	return in_trough(_at) or (_at.x < trough.mouth_m + trough.mouth_len_m and absf(_at.y) < MOUTH_OUT_M) or _at.z > 0.0 and absf(_at.y) < GROUND_HALF_M


# The one span that goes in front of the rider, early enough to be seen going.
func _breaks_ahead(at: Vector3, early_s := 0.0) -> bool:
	var i := trough.break_span
	if i < 0 or breaking_s >= 0.0 or fallen[i] == 1 or on_ground_line or _ended or not in_trough(at):
		return false
	var ahead := trough.spans[i].x - at.x
	return ahead > SPAN_CLEAR_M and ahead < maxf(BREAK_NEAR_M, _speed * BREAK_LEAD_S) + _speed * early_s


# The span ahead is about to go.
func groans(ball: Vector3) -> bool:
	return phase == RUNNING and _breaks_ahead(trough.line.locate(ball), GROAN_S)


# Drops at most one span, and says which, or -1. `finished` lets the rest go once nobody is riding.
# `soon` is where the ball and the lens are and will be while a span comes down. It counts for a rider who is down in
# the canyon; over one in the trough only the ball does.
func drop_span(delta: float, ball: Vector3, soon: Array[Vector3] = []) -> int:
	_since_span += delta
	if phase == DRY or standing() == 0:
		return -1
	var at := trough.line.locate(ball)
	var riding := in_trough(at)
	if _breaks_ahead(at):
		breaking_s = 0.0
	if breaking_s >= SNAP_S and fallen[trough.break_span] == 0:
		fallen[trough.break_span] = 1
		return trough.break_span
	var places: Array = [ball] if riding or soon.is_empty() else soon
	if _near_half_goes(delta, at, places):
		_since_span = 0.0
		fallen[trough.break_span - 1] = 1
		return trough.break_span - 1
	if _since_span < SPAN_GAP_S:
		return -1
	for i in _floods():
		if fallen[i] == 1 or i == trough.break_span - 1 and _is_below(at):
			continue
		var span := trough.spans[i]
		if trough_front < span.y + SPAN_LAG_M:
			return -1
		# A ball below may still be thrown back up, so what lies ahead of it stands.
		if (riding or on_ground_line and not _ended) and at.x < span.y + SPAN_CLEAR_M:
			return -1
		if not _is_clear(i, places):
			continue
		fallen[i] = 1
		_since_span = 0.0
		return i
	return -1


# The far half has torn off and the rider is down in the canyon: the near half, whose legs are gone, does not wait for
# the water, only until nobody is near. It groans before it falls.
func _near_half_goes(delta: float, at: Vector3, soon: Array) -> bool:
	if not _is_below(at) or fallen[trough.break_span - 1] == 1:
		_below_s = -1.0
		near_groans_s = -1.0
		return false
	_below_s = _below_s + delta if _below_s >= 0.0 else 0.0
	if near_groans_s >= 0.0:
		near_groans_s += delta
	if near_groans_s > NEAR_FORGETS_S:
		near_groans_s = -1.0
	if _below_s < NEAR_WAITS_S or not _is_clear(trough.break_span - 1, soon):
		return false
	near_groans_s = maxf(near_groans_s, 0.0)
	return near_groans_s >= NEAR_GROANS_S


# Whether the bridge has broken and the rider is down beside or under it.
func _is_below(at: Vector3) -> bool:
	return trough.break_span > 0 and fallen[trough.break_span] == 1 and breaking_s >= SNAP_S + SPAN_GAP_S and (on_ground_line or _ended) and not in_trough(at)


func _is_clear(i: int, places: Array) -> bool:
	return places.all(func(p: Vector3) -> bool: return span_distance(i, p) >= SPAN_CLEAR_M)


# Metres, on the flat, from the ball to the nearest edge of a span.
func span_distance(i: int, ball: Vector3) -> float:
	var span := trough.spans[i]
	var best := INF
	var count := ceili((span.y - span.x) / Trough.STEP_M)
	for k in count + 1:
		var p := trough.line.at(lerpf(span.x, span.y, float(k) / count))
		best = minf(best, Vector2(p.x - ball.x, p.z - ball.z).length())
	return best - trough.radius - trough.flat * 0.5


# How far along the trough has come down, from its first span on. No water runs through the air there. The
# breaking span is not one of them while the one before it stands: over that gap the water falls.
func gone_until() -> float:
	var to := trough.spans[0].x
	for i in trough.spans.size():
		if fallen[i] == 0:
			break
		to = trough.spans[i].y
	return to


# Both halves of the bridge, once both are down: no water falls over that gap any more. Else nothing.
func bridge_gone() -> Vector2:
	var i := trough.break_span
	return Vector2(trough.spans[i - 1].x, trough.spans[i].y) if i > 0 and fallen[i] == 1 and fallen[i - 1] == 1 else Vector2.ZERO


# Whether a ball on the trough's line is over a stretch that is gone, where there is no water to wet or push it.
func over_a_hole(d: float) -> bool:
	var bridge := bridge_gone()
	return not on_ground_line and (d > trough.spans[0].x and d < gone_until() or d > bridge.x and d < bridge.y)


func depth_at(d: float) -> float:
	if phase != RUNNING:
		return 0.0
	return depth_behind(front - d)


# Whether a ball here is in the water as trough_water.gdshader draws it: between the walls, as wide as it stands there and
# tilted up the outside wall behind its front, or spread out on the ground.
func _in_water(at: Vector3) -> bool:
	var deep := depth_at(at.x)
	if deep <= WET_DEEP_M or over_a_hole(at.x):
		return false
	var closed_m := trough.mouth_m + trough.mouth_len_m
	var wide := 1.0 if on_ground_line else 1.0 - smoothstep(closed_m - WIDE_ENDS_M, closed_m, at.x)
	var z := at.z if on_ground_line else at.z - trough.bow(at.x, sag, tip)
	if on_ground_line or at.x < trough.mouth_m + Trough.APRON_M:
		if z < -GROUND_ROUGH_M:
			return false
	elif z < trough.radius and Vector2(maxf(absf(at.y) - trough.half_width(at.x) + trough.radius, 0.0), z - trough.radius).length() > trough.radius:
		return false
	var lean := 0.0 if on_ground_line else trough.lean(at.x) * (1.0 - wide) * lerpf(1.0, LEAN_STAYS, smoothstep(LEAN_SINKS_M.x, LEAN_SINKS_M.y, front - at.x))
	var off := Vector2(at.y - sin(lean) * trough.flat * 0.5, z - trough.radius).rotated(-lean)
	var held := sqrt(maxf(pow(trough.radius, 2.0) - pow(trough.radius - minf(deep, trough.radius), 2.0), 0.0)) + trough.flat * 0.5
	var share := off.x / maxf(held, GROUND_HALF_M * wide)
	return absf(share) <= 1.0 and off.y + trough.radius - BALL_M < deep * (1.0 - share * share * WATER_ROUNDS)


# How deep the water stands this far behind its front. The shader draws the same curve.
static func depth_behind(back: float) -> float:
	if back <= 0.0 or back >= BODY_M:
		return 0.0
	var crest := CREST_M * smoothstep(0.0, 5.0, back)
	return lerpf(crest, BODY_DEEP_M, smoothstep(5.0, 26.0, back)) * smoothstep(BODY_M, BODY_M - 40.0, back)


func push(ball: Vector3, velocity: Vector3) -> Vector3:
	if phase != RUNNING:
		return Vector3.ZERO
	var over := line()
	var at := over.locate(ball)
	var half := trough.radius + trough.flat
	if at.x < trough.mouth_m + trough.mouth_len_m:
		half = trough.half_width(at.x)
	elif on_ground_line:
		half = GROUND_HALF_M
	if absf(at.y) > half or at.z < -2.0 or at.z > RIDE_HEADROOM_M or over_a_hole(at.x):
		return Vector3.ZERO
	var along := over.tangent(at.x)
	var back := front - at.x
	if velocity.dot(along) < -0.5:
		return Vector3.UP * floats(depth_behind(back) - at.z + 1.0, velocity.y)
	var fast := on_fast_line(at)
	if back > -SURF_AHEAD_M and back < SURF_BEHIND_M:
		return along * lerpf(SURF_PUSH.x, SURF_PUSH.y, fast) if velocity.length() < SURF_CAP_MPS else Vector3.ZERO
	if back >= SURF_BEHIND_M and depth_behind(back) > at.z - 1.0:
		return along * clampf((lerpf(BODY_MPS.x, BODY_MPS.y, fast) - velocity.dot(along)) * 2.0, 0.0, lerpf(BODY_PUSH.x, BODY_PUSH.y, fast))
	return Vector3.ZERO


# How hard water this deep over the ball's underside lifts it. It bobs up and is let down again, never thrown.
static func floats(under_m: float, rising: float) -> float:
	return clampf(FLOAT_ACCEL * clampf(under_m / 1.5, 0.0, 1.0) - FLOAT_DAMP * maxf(rising, 0.0), 0.0, FLOAT_ACCEL)


# 1 on the fast water, falling to 0 a few metres off it. The hollow is wide and has no fast line to find.
func on_fast_line(at: Vector3) -> float:
	if on_ground_line or at.x < trough.mouth_m + trough.mouth_len_m:
		return 0.6
	var off := rad_to_deg(trough.angle_of(at) - trough.lean(at.x)) / FAST_LINE_DEG
	return exp(-off * off)


func progress() -> float:
	return float(next_gate) / MARKS


func spike() -> bool:
	return false


func front_point() -> Vector2:
	var p := line().at(front)
	return Vector2(p.x, p.z)


func front_tangent() -> Vector2:
	var t := line().tangent(front)
	return Vector2(t.x, t.z).normalized()


func take_facts() -> Array:
	return []
