extends RefCounted

# Tank floats of the waterworks: copper balls with a brass rod that shows how full the tank is. They take the rolling
# ball for the water. They hop behind it along the way it took, jump where it jumped, scatter when something breaks
# and come back. Dry they lie stranded and hobble. In water they swim. They have no body: nothing here ever pushes, slows or steers the ball.

const RADIUS := 0.27
const BALL_M := 1.0
const MOST := 7
const GRAVITY := 22.0

const JOIN_M := 11.0
const JOIN_MPS := 5.0
const SEE_M := 60.0
const FIRST_GAP := 2.3
const GAP := 0.95
const SWAY_M := 0.4
const SWAY_PER_M := 0.32
const QUICKEN := 75.0
const BRAKE := 24.0
const FASTEST := 64.0

const STOP_MPS := 1.5
const STOP_S := 0.9
const RING_M := 2.5
const PERCH_S := Vector2(1.5, 2.6)

const SMASH_M := 24.0
const SCATTER_GAP_S := 2.2
const LOST_M := 120.0
const LOST_S := 8.0
const SAD_S := 1.6
const HOME_M := 70.0
const WALL_M := 0.9
const AFLOAT_M := 0.08
const LIE := 1.15
const ROCK := 0.3

enum { REST, JOIN, FOLLOW, SCATTERED, COVER, KNOCKED, RING, PERCHED, SAD, AWAY }

const KNOCKS := ["lob", "skip", "top", "perch", "up"]


# The way the ball took: where it touched, which way was up there, and whether it was in the air.
class Trail:
	const STEP_M := 0.25
	const BREAK_M := 14.0
	const KEEP := 720
	var points := PackedVector3Array()
	var ups := PackedVector3Array()
	var air := PackedByteArray()
	var marks := PackedFloat32Array()
	var tip := Vector3.ZERO
	var tip_up := Vector3.UP
	var tip_air := false
	var tip_m := 0.0
	var way := Vector3.FORWARD

	func clear() -> void:
		points.clear()
		ups.clear()
		air.clear()
		marks.clear()

	# False when the ball was put somewhere else and the old way is worth nothing.
	func push(foot: Vector3, up: Vector3, airborne: bool) -> bool:
		var whole := points.is_empty() or foot.distance_to(tip) <= BREAK_M
		if not whole:
			clear()
		if points.is_empty():
			tip_m = 0.0
			_keep(foot, up, airborne)
		else:
			tip_m = marks[marks.size() - 1] + foot.distance_to(points[points.size() - 1])
		var moved := foot - tip
		if whole and Vector2(moved.x, moved.z).length() > 0.02:
			way = Vector3(moved.x, 0.0, moved.z).normalized()
		tip = foot
		tip_up = up
		tip_air = airborne
		if tip_m - marks[marks.size() - 1] >= STEP_M or airborne != (air[air.size() - 1] == 1):
			_keep(foot, up, airborne)
		return whole

	func _keep(foot: Vector3, up: Vector3, airborne: bool) -> void:
		points.append(foot)
		ups.append(up)
		air.append(1 if airborne else 0)
		marks.append(tip_m)
		if points.size() > KEEP + 200:
			points = points.slice(200)
			ups = ups.slice(200)
			air = air.slice(200)
			marks = marks.slice(200)

	func start_m() -> float:
		return marks[0] if not marks.is_empty() else 0.0

	func at(m: float) -> Vector3:
		if m >= tip_m or points.is_empty():
			return tip + way * maxf(0.0, m - tip_m)
		var i := marks.bsearch(m)
		if i <= 0:
			return points[0]
		if i >= marks.size():
			return points[marks.size() - 1].lerp(tip, inverse_lerp(marks[marks.size() - 1], tip_m, m))
		return points[i - 1].lerp(points[i], inverse_lerp(marks[i - 1], marks[i], m))

	func up_at(m: float) -> Vector3:
		if m >= tip_m or points.is_empty():
			return tip_up
		return ups[clampi(marks.bsearch(m), 0, ups.size() - 1)]

	func air_at(m: float) -> bool:
		if m >= tip_m or points.is_empty():
			return tip_air
		return air[clampi(marks.bsearch(m) - 1, 0, air.size() - 1)] == 1

	func along(m: float) -> Vector3:
		var d := at(m + 0.6) - at(m - 0.6)
		return d.normalized() if d.length_squared() > 0.0001 else way


class Tin:
	extends RefCounted
	var id := 0
	var home := Vector3.ZERO
	var state := REST
	var t := 0.0
	var wait := 0.0
	var slot := 0
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var landed := false
	var along := 0.0
	var speed := 0.0
	var side := 0.0
	var hop := 0.0
	var hop_v := 0.0
	var aloft := false
	# What is left of a jump in place when the way of moving changes, so nothing ever pops.
	var ease_off := Vector3.ZERO
	var keen := 3.0
	var phase := 0.0
	var up := Vector3.UP
	var yaw := 0.0
	var spin := Quaternion.IDENTITY
	var spin_v := Vector3.ZERO
	var squash := 0.0
	var squash_v := 0.0
	# The rod: 1 stands up (full), 0 lies down (empty), and how far it swings after the body.
	var gauge := 0.0
	var swing := Vector2.ZERO
	var swing_v := Vector2.ZERO
	var knock := ""
	var knocks := 0
	var touched := 0.0
	var fade := 1.0
	# Which side it limps on, and how far it leans that way.
	var limp := 1.0
	var rock := 0.0
	var afloat := false
	var swam := false


var tins: Array[Tin] = []
var trail := Trail.new()
# What happened since the last read: [what, where, how hard].
var happened: Array = []

var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _still := 0.0
var _scatter_wait := 0.0
var _up := Vector3.UP
var _floor: Callable
var _water: Callable
var _behind: Array[Rect2] = []
var _hold_back := false


# rows: where groups wait, {"at": [x, z], "count": [least, most]}. The seed decides how many stand where in the group.
# water_at: how high the water stands at a point, -INF where it is dry. behind: where nobody may get ahead of the ball.
func setup(rows: Array, seed_number: int, floor_at: Callable, water_at := Callable(), behind: Array[Rect2] = []) -> void:
	_rng.seed = hash([seed_number, "floats"])
	_floor = floor_at
	_water = water_at
	_behind = behind
	tins.clear()
	happened.clear()
	trail.clear()
	for row in rows:
		var middle := Vector2(row["at"][0], row["at"][1])
		var turn := _rng.randf_range(0.0, TAU)
		var count := _rng.randi_range(int(row["count"][0]), int(row["count"][1]))
		for i in count:
			var tin := Tin.new()
			tin.id = tins.size()
			var spot := middle + Vector2.from_angle(turn + TAU * i / count) * _rng.randf_range(0.7, 1.3)
			tin.home = Vector3(spot.x, float(floor_at.call(spot.x, spot.y)) + RADIUS, spot.y)
			tin.keen = _rng.randf_range(2.6, 4.2)
			tin.phase = _rng.randf_range(0.0, TAU)
			tins.append(tin)
			_go_home(tin)


func following() -> int:
	var n := 0
	for tin in tins:
		if tin.state in [JOIN, FOLLOW, SCATTERED, COVER, KNOCKED, RING, PERCHED]:
			n += 1
	return n


func in_row() -> Array[Tin]:
	var row: Array[Tin] = tins.filter(func(tin: Tin) -> bool: return tin.state == FOLLOW)
	row.sort_custom(func(a: Tin, b: Tin) -> bool: return a.slot < b.slot)
	return row


# ball: its middle. up: the way out of the ground it rolls on. dangers: what they hide from.
func step(dt: float, ball: Vector3, velocity: Vector3, grounded: bool, up: Vector3, dangers: PackedVector3Array) -> void:
	if dt <= 0.0:
		return
	_clock += dt
	_scatter_wait -= dt
	_up = _up.lerp(up if grounded else Vector3.UP, 1.0 - exp(-10.0 * dt)).normalized()
	if not trail.push(ball - _up * BALL_M, _up, not grounded):
		for tin in tins:
			if tin.state != REST:
				_go_home(tin)
	var pace := velocity.length()
	_still = _still + dt if pace < STOP_MPS else 0.0
	_hold_back = _behind.any(func(place: Rect2) -> bool: return place.has_point(Vector2(ball.x, ball.z)))
	_line_up()
	for tin in tins:
		_wet(tin)
		_step_tin(tin, dt, ball, velocity, dangers)
		_body(tin, dt)


# Something broke or hit hard. They fly apart, look, and come back.
func scare(at: Vector3, force := 1.0) -> void:
	if _scatter_wait > 0.0:
		return
	var any := false
	for tin in tins:
		if not tin.state in [FOLLOW, JOIN, RING, PERCHED] or tin.pos.distance_to(at) > SMASH_M:
			continue
		any = true
		var out := Vector3(tin.pos.x - at.x, 0.0, tin.pos.z - at.z)
		out = out.normalized() if out.length() > 0.2 else Vector3.RIGHT.rotated(Vector3.UP, tin.phase)
		out = out.rotated(Vector3.UP, _rng.randf_range(-1.1, 1.1))
		if _hold_back and out.dot(trail.way) > 0.0:
			out -= trail.way * out.dot(trail.way) * 1.6
		tin.vel = out * _rng.randf_range(5.0, 10.0) * force + trail.way * (0.0 if _hold_back else minf(tin.speed, 20.0) * 0.4) + Vector3.UP * _rng.randf_range(4.0, 7.5)
		tin.spin_v = Vector3(_rng.randf_range(-9.0, 9.0), _rng.randf_range(-4.0, 4.0), _rng.randf_range(-9.0, 9.0))
		_turn_to(tin, SCATTERED)
		tin.wait = _rng.randf_range(0.8, 1.5)
	if any:
		_scatter_wait = SCATTER_GAP_S
		happened.append(["scatter", at, force])


func _surface(at: Vector3) -> float:
	return float(_water.call(at)) if _water.is_valid() else -INF


# The first water since the tank ran dry is the best thing that ever happened to them.
func _wet(tin: Tin) -> void:
	if tin.state == AWAY:
		return
	var afloat := _surface(tin.pos) > tin.pos.y - RADIUS + 0.1
	if afloat and not tin.afloat:
		happened.append(["swim" if tin.swam else "first_swim", tin.pos, 1.0])
		tin.swam = true
	tin.afloat = afloat


func _turn_to(tin: Tin, state: int) -> void:
	tin.state = state
	tin.t = 0.0


func _go_home(tin: Tin) -> void:
	_turn_to(tin, REST)
	tin.pos = tin.home
	tin.vel = Vector3.ZERO
	tin.speed = 0.0
	tin.hop = 0.0
	tin.hop_v = 0.0
	tin.ease_off = Vector3.ZERO
	tin.spin = Quaternion.IDENTITY
	tin.up = Vector3.UP
	tin.gauge = 0.0
	tin.fade = 1.0


# Places in the row, the nearest first. Whoever is in it keeps their order.
func _line_up() -> void:
	var taken := 0
	for tin in in_row():
		tin.slot = taken
		taken += 1
	for tin in tins:
		if tin.state in [JOIN, RING, PERCHED, SCATTERED, KNOCKED, COVER]:
			tin.slot = taken
			taken += 1


func _step_tin(tin: Tin, dt: float, ball: Vector3, velocity: Vector3, dangers: PackedVector3Array) -> void:
	tin.t += dt
	tin.touched -= dt
	var gap := tin.pos - ball
	var far := Vector2(gap.x, gap.z).length()
	var pace := velocity.length()
	if tin.touched <= 0.0 and pace > 3.0 and not tin.state in [FOLLOW, PERCHED, AWAY] and gap.length() < BALL_M + RADIUS + 0.12:
		_knock(tin, ball, velocity)
	elif tin.state in [JOIN, FOLLOW, RING, PERCHED] and _in_danger(tin.pos, dangers):
		_hide(tin, ball, dangers)
	match tin.state:
		REST:
			_rest(tin, dt, ball, velocity, far)
		JOIN:
			_join(tin, dt, ball, velocity)
		FOLLOW:
			_follow(tin, dt, pace)
			if _still > STOP_S:
				tin.vel = Vector3.ZERO
				_turn_to(tin, RING)
				tin.wait = _rng.randf_range(0.0, 0.5)
		SCATTERED:
			_fly(tin, dt)
			if tin.landed and tin.t > tin.wait:
				tin.vel *= exp(-9.0 * dt)
				tin.spin_v *= exp(-9.0 * dt)
				if tin.t > tin.wait + 0.55:
					_start(tin, 0.0)
		COVER:
			_fly(tin, dt)
			if tin.t > 0.7:
				tin.vel.x *= exp(-8.0 * dt)
				tin.vel.z *= exp(-8.0 * dt)
			if _in_danger(tin.pos, dangers) or _in_danger(ball, dangers):
				tin.wait = 0.8
			else:
				tin.wait -= dt
				if tin.wait <= 0.0:
					_start(tin, 0.0)
		KNOCKED:
			_knocked(tin, dt)
		RING:
			_ring(tin, dt, ball, pace)
		PERCHED:
			tin.pos = ball + Vector3.UP * (BALL_M + RADIUS + absf(sin(_clock * 9.0)) * 0.07) + tin.ease_off
			tin.ease_off *= exp(-7.0 * dt)
			tin.speed = pace
			if tin.t > tin.wait or trail.tip_air:
				tin.vel = velocity * 0.75 + Vector3.UP * 6.0 - trail.way * 3.0
				tin.spin_v = trail.way.cross(Vector3.UP) * 9.0
				_start(tin, 0.0)
				tin.touched = 0.8
		SAD:
			_fly(tin, dt)
			tin.vel.x *= exp(-5.0 * dt)
			tin.vel.z *= exp(-5.0 * dt)
			if tin.t > SAD_S:
				_turn_to(tin, AWAY)
		AWAY:
			tin.fade = move_toward(tin.fade, 0.0, dt / 0.5)
			var way_home := tin.home - ball
			if tin.fade <= 0.0 and Vector2(way_home.x, way_home.z).length() > HOME_M:
				_go_home(tin)
	if tin.state in [JOIN, SCATTERED, COVER, KNOCKED] and far > LOST_M:
		_lose(tin)


func _in_danger(at: Vector3, dangers: PackedVector3Array) -> bool:
	for danger in dangers:
		if at.distance_squared_to(danger) < 20.0 * 20.0:
			return true
	return false


func _rest(tin: Tin, dt: float, ball: Vector3, velocity: Vector3, far: float) -> void:
	var to := ball - tin.pos
	if far < SEE_M:
		tin.yaw = lerp_angle(tin.yaw, atan2(to.x, to.z), 1.0 - exp(-6.0 * dt))
	var eager := far < SEE_M * 0.6
	if tin.afloat:
		tin.pos = Vector3(tin.home.x, maxf(tin.home.y, _surface(tin.home)) + AFLOAT_M + sin(_clock * 2.6 + tin.phase) * 0.06, tin.home.z)
	else:
		_hop(tin, dt, 2.2 if eager else 0.0, 0.25)
		tin.pos = tin.home + Vector3.UP * tin.hop
	if far < JOIN_M and velocity.length() > JOIN_MPS and following() < MOST:
		for other in tins:
			if other.state == REST and other.home.distance_to(tin.home) < 5.0 and following() < MOST:
				tin_starts(other, other.pos.distance_to(ball) * 0.035)
		happened.append(["join", tin.pos, 1.0])


func tin_starts(tin: Tin, after: float) -> void:
	tin.vel = Vector3.ZERO
	_start(tin, after)


func _start(tin: Tin, after: float) -> void:
	_turn_to(tin, JOIN)
	tin.wait = after


# On their own feet, in leaps, until they are behind the ball.
func _join(tin: Tin, dt: float, _ball: Vector3, velocity: Vector3) -> void:
	tin.wait -= dt
	_fly(tin, dt)
	var goal_m := maxf(trail.tip_m - FIRST_GAP - tin.slot * GAP, trail.start_m())
	var goal := trail.at(goal_m)
	var to := Vector3(goal.x - tin.pos.x, 0.0, goal.z - tin.pos.z)
	var off := to.length()
	if off < 1.5 and tin.t > 0.15 and tin.wait <= 0.0:
		var was := tin.pos
		tin.along = goal_m
		tin.speed = clampf(Vector2(tin.vel.x, tin.vel.z).length(), 0.0, FASTEST)
		tin.side = 0.0
		tin.hop = 0.0
		tin.hop_v = 0.0
		tin.aloft = trail.air_at(goal_m)
		tin.ease_off = Vector3.ZERO
		_turn_to(tin, FOLLOW)
		_place(tin)
		tin.ease_off = was - tin.pos
		tin.pos = was
		return
	if tin.wait > 0.0:
		return
	var level := Vector3(velocity.x, 0.0, velocity.z)
	var want := (level + to * 2.4).limit_length(minf(maxf(15.0, level.length() + 18.0), FASTEST))
	if tin.landed:
		tin.vel = want + Vector3.UP * _rng.randf_range(2.6, 3.8)
		tin.squash_v += 5.0
	else:
		var now := Vector3(tin.vel.x, 0.0, tin.vel.z).move_toward(want, 55.0 * dt)
		tin.vel = Vector3(now.x, tin.vel.y, now.z)
	if tin.t > LOST_S:
		_lose(tin)


func _lose(tin: Tin) -> void:
	_turn_to(tin, SAD)
	happened.append(["lost", tin.pos, 1.0])


func _follow(tin: Tin, dt: float, pace: float) -> void:
	var goal := trail.tip_m - FIRST_GAP - tin.slot * GAP
	var want := clampf(pace + (goal - tin.along) * tin.keen, -5.0, FASTEST)
	tin.speed = move_toward(tin.speed, want, (QUICKEN if want > tin.speed else BRAKE) * dt)
	tin.along = maxf(tin.along + tin.speed * dt, trail.start_m())
	if _hold_back and tin.along > trail.tip_m - BALL_M - 0.5:
		tin.along = trail.tip_m - BALL_M - 0.5
		tin.speed = minf(tin.speed, pace)
	var out := sin(tin.along * SWAY_PER_M + tin.slot * 0.9) * SWAY_M + (0.3 if tin.slot % 2 == 0 else -0.3)
	# A ball that brakes is in their way. They go round it, and look back.
	if tin.along > trail.tip_m - BALL_M - 1.0:
		out = 1.75 if tin.slot % 2 == 0 else -1.75
	tin.side = lerpf(tin.side, out, 1.0 - exp(-9.0 * dt))
	var aloft := trail.air_at(tin.along)
	if aloft != tin.aloft:
		tin.aloft = aloft
		if aloft:
			tin.squash_v += 7.0
			tin.spin_v = trail.along(tin.along).cross(Vector3.UP) * -_rng.randf_range(5.0, 11.0)
		else:
			tin.squash_v -= 9.0
			tin.spin_v = Vector3.ZERO
			happened.append(["land", tin.pos, 1.0])
	if aloft or tin.afloat:
		tin.hop = maxf(0.0, tin.hop - 3.0 * dt)
		tin.hop_v = 0.0
	else:
		_hop(tin, dt, lerpf(2.0, 3.6, clampf(tin.speed / 24.0, 0.0, 1.0)), 0.0)
	_place(tin)
	tin.ease_off *= exp(-6.0 * dt)
	var ahead := trail.along(tin.along)
	tin.yaw = lerp_angle(tin.yaw, atan2(ahead.x, ahead.z), 1.0 - exp(-10.0 * dt))
	tin.vel = ahead * tin.speed


func _place(tin: Tin) -> void:
	tin.up = trail.up_at(tin.along)
	var across := trail.along(tin.along).cross(tin.up).normalized()
	tin.pos = trail.at(tin.along) + across * tin.side + tin.up * (RADIUS + tin.hop) + tin.ease_off
	if tin.afloat and not tin.aloft:
		tin.pos.y = maxf(tin.pos.y, _surface(tin.pos) + AFLOAT_M + sin(_clock * 7.0 + tin.phase) * 0.07)


func _hop(tin: Tin, dt: float, leap: float, rest_s: float) -> void:
	tin.hop_v -= GRAVITY * dt
	tin.hop += tin.hop_v * dt
	if tin.hop > 0.0:
		return
	if tin.hop_v < -1.0:
		tin.squash_v -= 3.5
		tin.wait = _rng.randf_range(0.5, 2.0) * rest_s
		happened.append(["hop", tin.pos, clampf(-tin.hop_v / 5.0, 0.2, 1.0)])
	tin.hop = 0.0
	tin.hop_v = 0.0
	tin.wait -= dt
	if leap > 0.0 and tin.wait <= 0.0:
		tin.limp = -tin.limp
		tin.hop_v = leap * _rng.randf_range(0.85, 1.1) * (1.25 if tin.limp > 0.0 else 0.6)
		tin.squash_v += 3.0


# The ball stands still. They stand round it and one climbs up, because on top of the water is where they belong.
func _ring(tin: Tin, dt: float, ball: Vector3, pace: float) -> void:
	if pace > 3.0:
		_start(tin, tin.slot * 0.05)
		return
	_fly(tin, dt)
	tin.wait -= dt
	var place := ball + Vector3(sin(tin.id * 2.4), 0.0, cos(tin.id * 2.4)) * RING_M
	var to := Vector3(place.x - tin.pos.x, 0.0, place.z - tin.pos.z)
	var look := ball - tin.pos
	tin.yaw = lerp_angle(tin.yaw, atan2(look.x, look.z), 1.0 - exp(-8.0 * dt))
	if not tin.landed or tin.wait > 0.0:
		return
	if to.length() < 0.7 and tin.t > 1.6 and not _somebody(PERCHED):
		tin.ease_off = tin.pos - (ball + Vector3.UP * (BALL_M + RADIUS))
		_turn_to(tin, PERCHED)
		tin.wait = _rng.randf_range(2.5, 5.0)
		happened.append(["climb", tin.pos, 1.0])
		return
	tin.vel = (to * 2.6).limit_length(7.0) + Vector3.UP * _rng.randf_range(2.0, 3.4)
	tin.wait = _rng.randf_range(0.3, 0.9) + (0.0 if to.length() > 0.7 else 0.5)


func _somebody(state: int) -> bool:
	for tin in tins:
		if tin.state == state:
			return true
	return false


# Aside and flat, away from the ball's line, so nothing that hurts is ever behind one of them.
func _hide(tin: Tin, ball: Vector3, dangers: PackedVector3Array) -> void:
	var across := trail.way.cross(Vector3.UP)
	var sign_of := signf((tin.pos - ball).dot(across))
	for danger in dangers:
		if tin.pos.distance_to(danger) < 20.0:
			sign_of = -signf((danger - tin.pos).dot(across))
			break
	if sign_of == 0.0:
		sign_of = 1.0
	tin.vel = across * sign_of * _rng.randf_range(7.0, 10.0) + trail.way * minf(tin.speed, 14.0) * 0.5 + Vector3.UP * 4.0
	tin.wait = 0.8
	_turn_to(tin, COVER)


func _knock(tin: Tin, ball: Vector3, velocity: Vector3) -> void:
	var kinds := KNOCKS.filter(func(kind: String) -> bool: return kind != tin.knock and not (kind == "perch" and _somebody(PERCHED)))
	tin.knock = kinds[_rng.randi() % kinds.size()]
	tin.knocks += 1
	tin.touched = 0.5
	var level := Vector3(velocity.x, 0.0, velocity.z)
	var pace := level.length()
	var ahead := level.normalized()
	var across := ahead.cross(Vector3.UP) * (1.0 if (tin.pos - ball).dot(ahead.cross(Vector3.UP)) >= 0.0 else -1.0)
	tin.landed = false
	tin.squash_v -= 14.0
	happened.append(["knock", tin.pos, clampf(pace / 25.0, 0.3, 1.0)])
	_turn_to(tin, KNOCKED)
	match tin.knock:
		"lob":
			tin.vel = ahead * pace * 1.15 + across * 2.5 + Vector3.UP * (6.0 + pace * 0.22)
			tin.spin_v = across * -16.0
		"skip":
			tin.vel = ahead * (pace * 1.35 + 4.0) + across * pace * 0.25 + Vector3.UP * 2.4
			tin.spin_v = Vector3.UP * 26.0
		"top":
			tin.vel = across * (4.0 + pace * 0.15) + ahead * 2.0 + Vector3.UP * 1.5
			tin.spin_v = Vector3.UP * 38.0
		"up":
			tin.vel = ahead * pace * 0.55 + Vector3.UP * (9.0 + pace * 0.18)
			tin.spin_v = ahead * 20.0
		"perch":
			tin.ease_off = tin.pos - (ball + Vector3.UP * (BALL_M + RADIUS))
			tin.wait = _rng.randf_range(PERCH_S.x, PERCH_S.y)
			_turn_to(tin, PERCHED)


func _knocked(tin: Tin, dt: float) -> void:
	_fly(tin, dt)
	if tin.knock == "top" and tin.t < 1.6:
		return
	if not tin.landed:
		return
	tin.vel.x *= exp(-2.6 * dt)
	tin.vel.z *= exp(-2.6 * dt)
	tin.spin_v *= exp(-3.0 * dt)
	if Vector2(tin.vel.x, tin.vel.z).length() < 3.0 or tin.t > 3.5:
		tin.squash_v += 8.0
		happened.append(["shout", tin.pos, 1.0])
		_start(tin, _rng.randf_range(0.25, 0.6))


# Loose in the air and over the ground, off anything steeper than a step.
func _fly(tin: Tin, dt: float) -> void:
	tin.up = tin.up.lerp(Vector3.UP, 1.0 - exp(-8.0 * dt)).normalized()
	tin.ease_off = Vector3.ZERO
	tin.vel.y -= GRAVITY * dt
	var next := tin.pos + tin.vel * dt
	var floor_y := float(_floor.call(next.x, next.z)) + RADIUS
	if floor_y - next.y > WALL_M:
		tin.vel = Vector3(-tin.vel.x * 0.5, tin.vel.y, -tin.vel.z * 0.5)
		next = Vector3(tin.pos.x, tin.pos.y + tin.vel.y * dt, tin.pos.z)
		floor_y = float(_floor.call(next.x, next.z)) + RADIUS
	var surface := _surface(next)
	if surface > floor_y - RADIUS:
		floor_y = maxf(floor_y, surface + AFLOAT_M)
	tin.landed = next.y <= floor_y
	if tin.landed:
		next.y = floor_y
		if tin.vel.y < -2.5:
			happened.append(["land", next, clampf(-tin.vel.y / 14.0, 0.2, 1.0)])
			tin.squash_v += tin.vel.y * 0.9
			tin.vel.y *= -0.48
			tin.landed = tin.vel.y < 1.6
		else:
			tin.vel.y = 0.0
	tin.pos = next
	var flat := Vector2(tin.vel.x, tin.vel.z)
	if flat.length() > 1.5 and tin.state == JOIN:
		tin.yaw = lerp_angle(tin.yaw, atan2(flat.x, flat.y), 1.0 - exp(-10.0 * dt))


# What the copper and the rod do with it all.
func _body(tin: Tin, dt: float) -> void:
	var h := minf(dt, 0.02)
	tin.squash_v += (-tin.squash * 420.0 - tin.squash_v * 17.0) * h
	tin.squash = clampf(tin.squash + tin.squash_v * h, -0.35, 0.3)
	var loose: bool = tin.state in [SCATTERED, KNOCKED] or (tin.state == FOLLOW and tin.aloft)
	if loose and tin.spin_v.length_squared() > 0.01:
		tin.spin = (Quaternion(tin.spin_v.normalized(), tin.spin_v.length() * dt) * tin.spin).normalized()
	else:
		var lying := tin.state in [REST, SAD, AWAY] and not tin.afloat
		var rest_on := Quaternion(Vector3.RIGHT.rotated(Vector3.UP, tin.phase), LIE * (1.0 - tin.gauge)) if lying else Quaternion.IDENTITY
		tin.spin = tin.spin.slerp(rest_on, 1.0 - exp(-11.0 * dt))
	var limping := tin.state in [FOLLOW, JOIN, REST] and tin.hop > 0.0 and not tin.afloat and not tin.aloft
	tin.rock = lerpf(tin.rock, tin.limp * ROCK if limping else 0.0, 1.0 - exp(-14.0 * dt))
	var full := 1.0
	match tin.state:
		REST:
			full = clampf(inverse_lerp(SEE_M, JOIN_M * 1.6, tin.pos.distance_to(trail.tip)), 0.0, 1.0)
		COVER:
			full = 0.0
		SAD, AWAY:
			full = 0.0
	tin.gauge = lerpf(tin.gauge, full, 1.0 - exp(-(3.0 if tin.state == SAD else 8.0) * dt))
	var drag := Vector2(sin(tin.phase + _clock * 5.0) * 0.05, -clampf(tin.speed * 0.022, 0.0, 0.7) if tin.state == FOLLOW else 0.0)
	if tin.state == KNOCKED and tin.landed:
		drag = Vector2(sin(_clock * 17.0), cos(_clock * 17.0)) * 0.6
	elif tin.state == SCATTERED and tin.t > tin.wait:
		drag = Vector2(sin(_clock * 13.0) * 0.7, 0.0)
	tin.swing_v += ((drag - tin.swing) * 160.0 - tin.swing_v * 9.0) * h
	tin.swing_v.y += tin.squash_v * 0.12 * h * 60.0
	tin.swing = (tin.swing + tin.swing_v * h).limit_length(1.2)
