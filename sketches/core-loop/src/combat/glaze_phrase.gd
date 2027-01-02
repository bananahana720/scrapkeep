extends RefCounted
# The glazed Warden's phrase, without a picture, a ball's body or a Warden: what it does when, where it stands and what it
# marks. Whoever has it steps it and listens. The same plates left always give the same phrase.
#
# It is hot or cold by turns. Hot it breathes a fan of fire over one side of the yard, cold it curls and rolls through the
# middle. A mark is {"id", "shape", "from", "dir", "reach", "half", "wait", "left", "live"}: a wedge has half an angle, a lane
# half a width. `marked` comes when it is laid down, `struck` when its time has come, `spent` when it does nothing any more.

signal began(state: StringName)
signal marked(mark: Dictionary)
signal struck(mark: Dictionary)
signal spent(mark: Dictionary)
signal embers(places: Array[Vector3])

const PLATES := 4
const FULL: Array[StringName] = [&"stand", &"turn", &"breath", &"fan", &"open", &"cool", &"curl", &"roll", &"uncurl", &"look", &"warm"]
const TWICE: Array[StringName] = [&"stand", &"turn", &"breath", &"fan", &"open", &"cool", &"curl", &"roll", &"swerve", &"cross", &"uncurl", &"look", &"warm"]
const POOL: Array[StringName] = [&"stand", &"turn", &"breath", &"fan", &"open", &"curl", &"run", &"leap", &"soak", &"thrown", &"stun", &"rise", &"warm"]
const LAST: Array[StringName] = [&"give", &"curl", &"home", &"hop", &"sit"]
# By plates left.
const PHRASES: Array[Array] = [LAST, POOL, TWICE, FULL, FULL]
const LONG := {&"sleep": INF, &"wake": 1.4, &"stand": 0.4, &"turn": 1.0, &"breath": 1.2, &"fan": 1.4, &"open": 5.0, &"backfire": 2.5,
	&"cool": 1.5, &"warm": 1.5, &"curl": 1.2, &"swerve": 0.6, &"uncurl": 0.6, &"look": 2.0, &"snap": 0.6, &"leap": 1.1, &"soak": 1.0,
	&"thrown": 1.6, &"stun": 3.0, &"rise": 0.8, &"give": 1.8, &"hop": 1.3, &"sit": INF}
const CURLED: Array[StringName] = [&"sleep", &"curl", &"roll", &"swerve", &"cross", &"run", &"home"]
const FLIES: Array[StringName] = [&"leap", &"thrown", &"hop"]

# On its post it turns round, step by step, before it sits.
const TURNS_BACK_S := 3.4
const ROLL_MPS := 18.0
const GOES_S := 0.5
const BRAKES_M := 10.0
const BRAKES_S := 2.0 * BRAKES_M / ROLL_MPS
const WHEEL_M := 3.0
# The middle of a ball that the wheel just touches is this far from its line, and its lane is as wide.
const LANE_HALF_M := 2.7
const FAN_M := 60.0
const FAN_HALF := PI / 4.0
# The fire runs out over the ground this fast, and passes every place for so long. It is drawn and it burns by these.
const FAN_MPS := 115.0
const FAN_BLOWS_S := 1.0
# From the middle of the yard it breathes over a whole half, and gives that much more time to leave it.
const MIDDLE_M := 12.0
const FAN_HALF_MIDDLE := PI / 2.0
const TURN_MIDDLE_S := 1.4
# So far past the middle the first of two rolls ends, and so far the second goes.
const PAST_M := 20.0
const CROSS_M := 41.0
# The second line is marked this long before anything moves on it.
const CROSS_WARN_S := 1.2
# Whoever stands at its flank gets out of the ring in time: 7 m at 17 m/s2, a quarter of a second late.
const TAIL_M := 9.0
const TAIL_WARN_S := 1.2
const TAIL_LIVE_S := 0.2
const LEAP_M := 14.0
const LEAP_UP_M := 3.0
const THROWN_UP_M := 14.0
const LANDS_M := 8.0
const HOP_UP_M := 6.0
# What the fan leaves behind, as shares of its half angle and its reach.
const EMBERS: Array[Vector2] = [Vector2(-0.62, 0.42), Vector2(0.10, 0.34), Vector2(0.66, 0.50), Vector2(-0.22, 0.68), Vector2(0.36, 0.80)]

var plates := PLATES
var state := &"sleep"
var t := 0.0
var long := INF
var hot := false
# Where it stands or began to move, where it moves to, and which way it looks. Yaw 0 looks along +z.
var from := Vector3.ZERO
var to := Vector3.ZERO
var yaw := 0.0
var yaw_to := 0.0
# Which side the fan covers: 1 its left. Chosen when the head begins to turn, a second before the breath, and kept.
var side := 1.0
var marks: Array[Dictionary] = []
var middle := Vector3.ZERO
var pool := Vector3.ZERO
var gate := Vector3.ZERO
var gate_up := 0.0
# Right hits since it last changed. The first takes a plate, and it answers with its tail.
var paid := 0
var _cross_side := 1.0
var _cross_marked := false
var _tail_at := INF
var _serial := 0


func setup(yard: Dictionary) -> void:
	middle = yard.middle
	pool = yard.pool
	gate = yard.get("gate", middle)
	gate_up = yard.get("gate_up", 0.0)
	from = yard.at
	to = from
	yaw = _towards(from, middle)
	yaw_to = yaw


static func _towards(a: Vector3, b: Vector3) -> float:
	return atan2(b.x - a.x, b.z - a.z)


static func ahead(turn: float) -> Vector3:
	return Vector3(sin(turn), 0.0, cos(turn))


# How long it rolls over so many metres, and how far it is after `s` seconds of that.
static func roll_s(metres: float) -> float:
	return GOES_S + BRAKES_S + maxf(0.0, metres - ROLL_MPS * GOES_S * 0.5 - BRAKES_M) / ROLL_MPS


static func rolled(metres: float, s: float) -> float:
	var all := roll_s(metres)
	if s < GOES_S:
		return 0.5 * ROLL_MPS / GOES_S * s * s
	var left := all - s
	if left < BRAKES_S:
		return metres - 0.5 * ROLL_MPS / BRAKES_S * maxf(0.0, left) * maxf(0.0, left)
	return ROLL_MPS * (s - GOES_S * 0.5)


func asleep() -> bool:
	return state == &"sleep"


func wake() -> void:
	if asleep():
		_begin(&"wake", Vector3.ZERO)


func curled() -> bool:
	return state in CURLED


# Hot now, as a ball that meets it finds it: while it changes, by the half the front has passed.
func is_hot() -> bool:
	if state == &"warm":
		return through() > 0.5
	if state == &"cool":
		return through() < 0.5
	return hot


# How far the front has run from the tail to the head, 1 when nothing changes.
func through() -> float:
	return clampf(t / long, 0.0, 1.0) if state == &"warm" or state == &"cool" else 1.0


# What a hit does: "shut" while it is curled or in the air, "right" for the other heat, "wrong" for its own.
func takes(hot_ball: bool) -> StringName:
	if curled() or state in FLIES or plates == 0:
		return &"shut"
	if state == &"stun":
		return &"right"
	return &"right" if hot_ball != is_hot() else &"wrong"


# A plate has gone. What it does now goes on; the next part follows the new row.
func lose_plate() -> void:
	plates -= 1
	paid += 1
	if state == &"look" or state == &"uncurl":
		_answer()
	if plates == 0:
		_drop_marks()
		_begin(&"give", Vector3.ZERO)


# A second hit in the same window costs it no plate but it answers all the same.
func hit_again() -> void:
	paid += 1
	if state == &"look" or state == &"uncurl":
		_answer()


func _answer() -> void:
	if _tail_at < INF:
		return
	_tail_at = maxf(float(LONG[&"look"]) - TAIL_WARN_S, (t if state == &"look" else 0.0) + 0.05)
	if state == &"look":
		long = maxf(long, _tail_at + TAIL_WARN_S)


# The breath cannot leave: it goes off inside, and the fan does not come.
func choke() -> bool:
	if state != &"breath" and not (state == &"fan" and t < 0.35):
		return false
	_drop_marks()
	_begin(&"backfire", Vector3.ZERO)
	return true


func step(delta: float, ball: Vector3) -> void:
	if state == &"sleep" or state == &"sit":
		t += delta
		return
	t += delta
	_step_marks(delta)
	_lay_late(ball)
	while t >= long:
		var over := t - long
		_begin(_next(), ball)
		t = over


func _next() -> StringName:
	if state == &"wake":
		return &"warm"
	if state == &"backfire":
		return &"open"
	if state == &"look" and _tail_at < INF:
		return &"snap"
	if state == &"snap":
		return &"warm"
	var row: Array = PHRASES[plates]
	var i := row.find(state)
	if i < 0:
		return &"warm" if not hot else &"cool"
	return row[(i + 1) % row.size()]


func _begin(next: StringName, ball: Vector3) -> void:
	var was := place()
	from = Vector3(was.at.x, 0.0, was.at.z)
	to = from
	yaw = was.yaw
	yaw_to = yaw
	if state == &"warm":
		hot = true
	elif state == &"cool" or state == &"leap":
		hot = false
	if next == &"stand" or next == &"cool" or next == &"curl":
		paid = 0
	state = next
	t = 0.0
	long = LONG.get(next, 1.0)
	match next:
		&"turn":
			if from.distance_to(Vector3(middle.x, 0.0, middle.z)) < MIDDLE_M:
				long = TURN_MIDDLE_S
			_aim_fan(ball)
		&"fan":
			_cross_marked = false
		&"open":
			if plates <= 3 and was.state == &"fan":
				embers.emit(ember_places())
		&"curl":
			_aim_roll()
		&"roll", &"run", &"cross", &"home":
			to = _goal(next)
			yaw = _towards(from, to)
			yaw_to = yaw if next == &"run" or (next == &"roll" and plates == 2) or next == &"home" else _towards(to, middle)
			long = roll_s(from.distance_to(to))
			_cross_marked = false
		&"swerve":
			yaw_to = yaw + _cross_side * PI / 2.0
		&"look":
			if _tail_at < INF:
				long = maxf(long, _tail_at + TAIL_WARN_S)
		&"leap":
			to = Vector3(pool.x, 0.0, pool.z)
		&"thrown":
			to = Vector3(middle.x, 0.0, middle.z)
			_mark("land", "ring", to, Vector3.ZERO, LANDS_M, 0.0, long, 0.0)
		&"hop":
			to = Vector3(gate.x, 0.0, gate.z)
		&"warm", &"cool":
			_tail_at = INF
	began.emit(next)


# Where a roll ends. Asked twice: for its mark, and when it goes.
func _goal(kind: StringName) -> Vector3:
	var mid := Vector3(middle.x, 0.0, middle.z)
	match kind:
		&"run":
			var sink := Vector3(pool.x, 0.0, pool.z)
			return sink - (sink - from).normalized() * LEAP_M
		&"home":
			var post := Vector3(gate.x, 0.0, gate.z)
			return post - (post - from).normalized() * LEAP_M
		&"cross":
			return from + ahead(yaw) * CROSS_M
	if plates == 2:
		return mid + (mid - from).normalized() * PAST_M
	return mid * 2.0 - from


# At four and three plates it always breathes over the side away from the pool. After that over the side the ball is on.
func _aim_fan(ball: Vector3) -> void:
	var left := Vector3(cos(yaw), 0.0, -sin(yaw))
	var at := pool if plates >= 3 else ball
	side = 1.0 if left.dot(at - from) >= 0.0 else -1.0
	if plates >= 3:
		side = -side
	_mark("fan", "wedge", from, fan_way(), FAN_M, fan_half(), long + float(LONG[&"breath"]), LONG[&"fan"])


func fan_half() -> float:
	return FAN_HALF_MIDDLE if from.distance_to(Vector3(middle.x, 0.0, middle.z)) < MIDDLE_M else FAN_HALF


# The middle of the fan. From an end of the yard its one edge runs through the middle.
func fan_way() -> Vector3:
	return ahead(yaw + side * fan_half())


func ember_places() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var turn := atan2(fan_way().x, fan_way().z)
	for share in EMBERS:
		out.append(from + ahead(turn + share.x * fan_half()) * share.y * FAN_M)
	return out


func _aim_roll() -> void:
	var goal := _goal([&"home", &"run", &"roll"][mini(plates, 2)])
	var way := (goal - from).normalized()
	yaw_to = _towards(from, goal)
	if plates == 0:
		return
	# Where it leaps it touches nobody, so its lane ends where it leaves the ground.
	var reach := goal.distance_to(from)
	_mark("roll", "lane", from, way, reach, LANE_HALF_M, long, roll_s(reach))


# What is laid down in the middle of a state: the second line before the first roll ends, and the tail's ring.
func _lay_late(ball: Vector3) -> void:
	if state == &"roll" and plates == 2 and not _cross_marked and long - t <= CROSS_WARN_S - float(LONG[&"swerve"]):
		_cross_marked = true
		var left := Vector3(cos(yaw), 0.0, -sin(yaw))
		_cross_side = 1.0 if left.dot(ball - to) >= 0.0 else -1.0
		_mark("cross", "lane", to, left * _cross_side, CROSS_M, LANE_HALF_M, long - t + float(LONG[&"swerve"]), roll_s(CROSS_M))
	if state == &"look" and _tail_at < INF and t >= _tail_at - TAIL_WARN_S + 0.0001 and not marks.any(func(m: Dictionary) -> bool: return m.id == "tail"):
		if long - t <= TAIL_WARN_S:
			_mark("tail", "ring", from, Vector3.ZERO, TAIL_M, 0.0, long - t, TAIL_LIVE_S)


func _mark(id: String, shape: String, at: Vector3, way: Vector3, reach: float, half: float, wait: float, live: float) -> void:
	_serial += 1
	var mark := {"id": id, "serial": _serial, "shape": shape, "from": at, "dir": way, "reach": reach, "half": half, "wait": wait, "left": wait, "live": live, "on": false}
	marks.append(mark)
	marked.emit(mark)


func _step_marks(delta: float) -> void:
	for i in range(marks.size() - 1, -1, -1):
		var mark := marks[i]
		mark.left -= delta
		if not mark.on and mark.left <= 0.0:
			mark.on = true
			struck.emit(mark)
		if mark.on and mark.left <= -float(mark.live):
			marks.remove_at(i)
			spent.emit(mark)


func _drop_marks() -> void:
	while not marks.is_empty():
		var mark: Dictionary = marks.pop_back()
		spent.emit(mark)


# Whether the fire of a fan is at a place: not before it gets there, and not once it has passed.
static func burns(mark: Dictionary, at: Vector3) -> bool:
	var mouth: Vector3 = mark.from
	var since := -float(mark.left) - (mouth - at).slide(Vector3.UP).length() / FAN_MPS
	return since >= 0.0 and since <= FAN_BLOWS_S


# The marked blow that falls next on a ball that rolls on as it does. When none would, the next one of all.
func coming_blow(ball := Vector3.INF, going := Vector3.ZERO) -> Dictionary:
	var next := {}
	var next_hits := false
	for mark in marks:
		if mark.on:
			continue
		var hits := ball.is_finite() and within(mark, ball + going * float(mark.left), 1.0)
		if next.is_empty() or (hits and not next_hits) or (hits == next_hits and mark.left < next.left):
			next = mark
			next_hits = hits
	return next


# Whether a place lies in a mark, or no farther from it than `margin`.
static func within(mark: Dictionary, at: Vector3, margin := 0.0) -> bool:
	return (nearest_of(mark, at) - at).slide(Vector3.UP).length() <= margin


# The place of a mark that is nearest to another place.
static func nearest_of(mark: Dictionary, at: Vector3) -> Vector3:
	var start: Vector3 = mark.from
	var way: Vector3 = mark.dir
	var off := (at - start).slide(Vector3.UP)
	var reach: float = mark.reach
	if mark.shape == "ring":
		return start + off.limit_length(reach)
	if mark.shape == "lane":
		var across := way.cross(Vector3.UP)
		var half: float = mark.half
		return start + way * clampf(off.dot(way), 0.0, reach) + across * clampf(off.dot(across), -half, half)
	var turn := way.signed_angle_to(off, Vector3.UP) if off.length() > 0.001 else 0.0
	var wide: float = mark.half
	if absf(turn) <= wide:
		return start + off.limit_length(reach)
	var edge := way.rotated(Vector3.UP, wide * signf(turn))
	return start + edge * clampf(off.dot(edge), 0.0, reach)


# Where it is, `more` seconds from now: "at" with y its height over the ground, "yaw", "spin" of the wheel, "lean" of a turn.
func place(more := 0.0) -> Dictionary:
	var s := minf(t + more, long)
	var k := s / long if long < INF else 0.0
	var out := {"at": from, "yaw": yaw, "spin": 0.0, "lean": 0.0, "state": state}
	match state:
		&"roll", &"cross", &"run", &"home":
			var metres := from.distance_to(to)
			var gone := rolled(metres, s)
			out.at = from + (to - from).normalized() * gone
			var turn := smoothstep(long - BRAKES_S, long - 0.12, s)
			# It skids the last bit, so that its back is up when it stops.
			out.spin = gone / WHEEL_M + (TAU * roundf(metres / WHEEL_M / TAU) - metres / WHEEL_M) * turn
			out.yaw = lerp_angle(yaw, yaw_to, turn) if absf(angle_difference(yaw, yaw_to)) < 3.0 else yaw + PI * turn
			out.lean = 0.5 * sin(turn * PI) * (1.0 if yaw_to != yaw else 0.0)
		&"curl":
			out.yaw = lerp_angle(yaw, yaw_to, smoothstep(0.62, 0.97, k))
		&"swerve":
			var turn := smoothstep(0.0, 1.0, k)
			out.yaw = lerp_angle(yaw, yaw_to, turn)
			out.lean = -0.35 * _cross_side * sin(turn * PI)
		&"leap":
			out.at = from.lerp(to, k) + Vector3.UP * (4.0 * LEAP_UP_M * k * (1.0 - k) - 0.8 * smoothstep(0.8, 1.0, k))
		&"soak":
			out.at = from + Vector3.DOWN * 0.8
		&"thrown":
			out.at = from.lerp(to, k) + Vector3.UP * (4.0 * THROWN_UP_M * k * (1.0 - k) - 0.8 * (1.0 - smoothstep(0.0, 0.1, k)))
		&"hop":
			out.at = from.lerp(to, k) + Vector3.UP * (gate_up * k + 4.0 * HOP_UP_M * k * (1.0 - k))
		&"sit":
			out.at = from + Vector3.UP * gate_up
			out.yaw = lerp_angle(yaw, _towards(from, middle), smoothstep(0.0, TURNS_BACK_S, t))
	return out
