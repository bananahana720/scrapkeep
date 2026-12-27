extends RefCounted

# Tank floats of the waterworks: copper balls with a brass rod that shows how full the tank is. They take the rolling
# ball for the water. They run beside it where the camera sees them, fall back and catch up in big hops, jump when it
# jumps, overrun it when it brakes, scatter when something breaks and come back. Dry they lie stranded and hobble. In
# water they swim. They have no body: nothing here ever pushes, slows or steers the ball.

const RADIUS := 0.27
const BALL_M := 1.0
const MOST := 7
const GRAVITY := 22.0

# Whoever the ball will pass within about a second notices it and starts.
const NOTICE_S := 0.9
const NOTICE_M := Vector2(9.0, 36.0)
# In a quiet stretch they start only once the ball has come past, this far beside or behind it.
const PASSED_M := Vector2(20.0, 8.0)
const JOIN_MPS := 5.0
const SEE_M := 60.0
const SEE_S := 2.4
const BREAK_M := 14.0

# Places beside the ball: ahead of its middle, and out to the side. Three on one side, the next three on the other. All
# on one side when a wall is in the way.
const PLACES := [Vector2(0.4, 4.4), Vector2(-0.2, 5.5), Vector2(0.4, 6.5), Vector2(-1.5, 4.8), Vector2(-1.4, 7.0), Vector2(0.9, 5.8), Vector2(-2.0, 6.0)]
const ON_ONE_SIDE := 3
const WARY_M := 1.2
const TURN_RATE := 5.0
# Beside means beside in the picture: they go by the way the camera looks, as long as the ball goes roughly there too.
const LOOK_MOST := 0.8
const BACK_FROM := 1.9
const WALL_UP_M := 2.0
const WALL_SOON_S := 0.35
# To the other side they go over the ball, one after the other, so high that none lies across it in the picture. The
# camera looks down from behind: whoever crosses nearer to it has to go higher.
const VAULT_OVER_M := 3.5
const VAULT_NEARER := 0.4
const VAULT_MORE_M := 0.3
const ROUND_LOW_M := 1.1
const VAULT_GAP_S := 0.16
const VAULT_BACK_M := 5.0
const FASTEST := 66.0
const REACH := 3.4
const LAG_M := 1.9
const SPRINT := 3

const STOP_MPS := 1.5
const STOP_S := 0.9
const RING_M := 2.5
const RING_FROM_M := 6.0
const PERCH_S := Vector2(1.5, 2.6)
const BRAKE_LOSS := 7.0
# How far past a braking ball they slide. Further on nobody could tell what they are.
const PAST_M := Vector2(3.5, 6.5)
const LOOK_ROUND_S := 0.8
const SLIDE_DRAG := Vector2(26.0, 160.0)

const SMASH_M := 24.0
const SCATTER_GAP_S := 3.5
const SCATTER_S := 1.0
const SCATTER_FAR_M := 7.0
const LEVEL_M := 1.0
# Quiet stretches and ends count from this long before the ball is there.
const QUIET_SOON_S := 1.5
const END_SOON_S := 2.0
# Where they may run ahead beside a quiet stretch, they say goodbye earlier.
const END_SOON_AHEAD_S := 3.2
# At an end they brake so that they stand this far before it, wave, and hang their rods once the ball is gone.
const END_DRAG := 90.0
# On the way to the end they run this far ahead of the ball, turned back to it and waving: further off they are too small
# to be told, and behind the camera nobody sees them.
const BYE_AHEAD_M := 3.0
const BYE_REACH := 4.0
const BYE_LEAPS := Vector2(4.2, 6.6)
const END_MPS := 42.0
# Over what stands in the way: how long before it they leave the ground, and how high their middle is above it there.
const HURDLE_S := 0.45
const HURDLE_M := 2.7
# Closer to the ball's line than this nobody overtakes it.
const PASS_M := 3.2
const PASS_ASIDE_MPS := 9.0
# How far aside they look for such ground beside a quiet stretch, and how fast they go there.
const AHEAD_LOOK_M := 12
const AHEAD_ASIDE_MPS := 14.0
const END_KEEP_M := 1.2
const BYE_LEAP := 8.5
const BYE_GONE_M := 45.0
# A rival this near the ball has the ground to itself: they clear off this far from both and watch.
const RIVAL_M := 35.0
const ROOM_M := 15.0
const CLEAR_MPS := 17.0
const LOST_M := 120.0
const LOST_S := 8.0
const SAD_S := 1.6
const HOME_M := 70.0
const WALL_M := 0.9
const SLOPE_MOST := 0.5
# A wall is no ramp: going up, the ground throws them no higher than this.
const RAMP_MPS := 2.0
const AFLOAT_M := 0.08
const LIE := 1.15
const ROCK := 0.3
const ENEMY_M := 25.0
const LINE_M := 1.8
const LINE_M_SQ := LINE_M * LINE_M
const SOON_SHARES := [0.0, 0.25, 0.5, 0.75, 1.0]
const DODGE_LOOKAHEAD := [0.1, 0.4, 0.7]

enum { REST, JOIN, BESIDE, SCATTERED, OVERRUN, KNOCKED, RING, PERCHED, SAD, AWAY, BYE }

const KNOCKS := ["lob", "skip", "top", "perch", "up"]
# Whoever runs along already is thrown on with the ball, never left standing.
const KNOCKS_ALONG := ["lob", "skip", "perch"]


class Tin:
	extends RefCounted
	var id := 0
	var home := Vector3.ZERO
	var state := REST
	var t := 0.0
	var wait := 0.0
	var slot := -1
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var landed := false
	var side := 1.0
	# How far it has fallen back, how many big hops it still has to catch up, and when it copies the ball's jump.
	var lag := 0.0
	var sprint := 0
	var leap_in := -1.0
	var aloft := false
	# How far past the braking ball it means to stop.
	var past := 0.0
	# How fast it crosses while it is over the ball, zero when it is not.
	var vault := 0.0
	var side_wait := 0.0
	var hop := 0.0
	var hop_v := 0.0
	# Where it goes instead, because its place is marked or in a line of fire.
	var dodge := Vector3.ZERO
	var shy := 0.0
	var awake := false
	# What is left of a jump in place when the way of moving changes, so nothing ever pops.
	var ease_off := Vector3.ZERO
	var phase := 0.0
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
	var along := false
	var touched := 0.0
	var fade := 1.0
	# Which side it limps on, and how far it leans that way.
	var limp := 1.0
	var rock := 0.0
	var afloat := false
	var swam := false


var tins: Array[Tin] = []
# What they jump over on the way ahead to a goodbye.
var hurdles: Array[Rect2] = []
# What happened since the last read: [what, where, how hard].
var happened: Array = []

var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _still := 0.0
var _scatter_wait := 0.0
var _way := Vector3.BACK
var _foot := Vector3.ZERO
var _placed := false
var _was_fast := 0.0
var _pace := 0.0
var _in_air := false
var _leap := 0.0
var _side := 1.0
var _vault_wait := 0.0
var _apart := false
var _wary := false
var _enemies := PackedVector3Array()
var _marked: Callable
var _floor: Callable
var _water: Callable
var _behind: Array[Rect2] = []
var _hold_back := false
var _ends: Array[Rect2] = []
var _ahead: Array[Rect2] = []
var _ending := false
var _rival := Vector3.INF


# rows: where groups wait, {"at": [x, z], "count": [least, most]}. The seed decides how many stand where in the group.
# water_at: how high the water stands at a point, -INF where it is dry. behind: quiet stretches, where nobody gets ahead of the ball or
# over it. ends: where none of them ever goes; before one they wave the ball goodbye. ahead: beside a quiet stretch, where
# they may run ahead to do so.
func setup(rows: Array, seed_number: int, floor_at: Callable, water_at := Callable(), behind: Array[Rect2] = [], ends: Array[Rect2] = [], ahead: Array[Rect2] = []) -> void:
	_rng.seed = hash([seed_number, "floats"])
	_floor = floor_at
	_water = water_at
	_behind = behind
	_ends = ends
	_ahead = ahead
	tins.clear()
	happened.clear()
	_placed = false
	_was_fast = 0.0
	for row in rows:
		var middle := Vector2(row["at"][0], row["at"][1])
		var turn := _rng.randf_range(0.0, TAU)
		var count := _rng.randi_range(int(row["count"][0]), int(row["count"][1]))
		for i in count:
			var tin := Tin.new()
			tin.id = tins.size()
			var spot := middle + Vector2.from_angle(turn + TAU * i / count) * _rng.randf_range(0.7, 1.3)
			tin.home = Vector3(spot.x, float(floor_at.call(spot.x, spot.y)) + RADIUS, spot.y)
			tin.phase = _rng.randf_range(0.0, TAU)
			tins.append(tin)
			_go_home(tin)


func following() -> int:
	var n := 0
	for tin in tins:
		if tin.state in [JOIN, BESIDE, SCATTERED, OVERRUN, KNOCKED, RING, PERCHED]:
			n += 1
	return n


func beside() -> Array[Tin]:
	var bunch: Array[Tin] = tins.filter(func(tin: Tin) -> bool: return tin.state == BESIDE)
	bunch.sort_custom(func(a: Tin, b: Tin) -> bool: return a.slot < b.slot)
	return bunch


# ball: its middle. enemies: nobody stands between one of these and the ball. marked: whether something is about to
# land on a point. look: which way the camera looks, zero for the way the ball goes.
# rival: where the travelling rival is, INF for nowhere.
func step(dt: float, ball: Vector3, velocity: Vector3, grounded: bool, enemies := PackedVector3Array(), marked := Callable(), look := Vector3.ZERO, rival := Vector3.INF) -> void:
	if dt <= 0.0:
		return
	_clock += dt
	_scatter_wait -= dt
	_vault_wait -= dt
	_marked = marked
	_hold_back = _soon_in(_behind, ball, velocity, QUIET_SOON_S)
	_ending = _soon_in(_ends, ball, velocity, END_SOON_AHEAD_S if _hold_back and not _ahead.is_empty() else END_SOON_S)
	_rival = rival if rival.is_finite() and rival.distance_to(ball) < RIVAL_M else Vector3.INF
	_follow_ball(dt, ball, velocity, grounded, _flat(look))
	_enemies.clear()
	for enemy in enemies:
		if enemy.distance_squared_to(ball) < ENEMY_M * ENEMY_M:
			_enemies.append(enemy)
	_wary = not _enemies.is_empty()
	if _ending or _rival.is_finite():
		for tin in tins:
			if tin.state in [JOIN, BESIDE, SCATTERED, OVERRUN, KNOCKED, RING, PERCHED]:
				_say_goodbye(tin)
	for tin in tins:
		_pick_side(tin, dt)
		_wet(tin)
		_step_tin(tin, dt, ball, velocity)
		_body(tin, dt)
	if _apart and following() > 0 and following() == beside().size() + (1 if _somebody(PERCHED) else 0):
		_apart = false
		happened.append(["back", _foot, 1.0])


static func _within(places: Array[Rect2], at: Vector3) -> bool:
	var pt := Vector2(at.x, at.z)
	for place: Rect2 in places:
		if place.has_point(pt):
			return true
	return false


static func _soon_in(places: Array[Rect2], ball: Vector3, velocity: Vector3, soon: float) -> bool:
	if places.is_empty():
		return false
	for share: float in SOON_SHARES:
		if _within(places, ball + velocity * (soon * share)):
			return true
	return false


# Which way it goes, whether it brakes, and whether it jumps.
func _follow_ball(dt: float, ball: Vector3, velocity: Vector3, grounded: bool, look: Vector3) -> void:
	var foot := ball - Vector3.UP * BALL_M
	if _placed and foot.distance_to(_foot) > BREAK_M:
		for tin in tins:
			if tin.state != REST:
				_go_home(tin)
		_was_fast = 0.0
	_placed = true
	_foot = foot
	var level := Vector3(velocity.x, 0.0, velocity.z)
	var pace := level.length()
	_pace = pace
	_still = _still + dt if velocity.length() < STOP_MPS else 0.0
	if pace > STOP_MPS:
		var to := level
		if look.length() > 0.1:
			var off := level.signed_angle_to(look, Vector3.UP)
			# A ball that rolls towards the camera, thrown back by a hit: the picture has not turned, so neither do they.
			to = look if absf(off) > BACK_FROM else level.rotated(Vector3.UP, clampf(off, -LOOK_MOST, LOOK_MOST))
		var turn := _way.signed_angle_to(to, Vector3.UP)
		_way = _way.rotated(Vector3.UP, turn * (1.0 - exp(-TURN_RATE * dt))).normalized()
	_was_fast = maxf(pace, _was_fast - 9.0 * dt)
	if grounded and _was_fast > 9.0 and _was_fast - pace > BRAKE_LOSS and not _hold_back:
		for tin in beside():
			tin.vel = _way * _was_fast * _rng.randf_range(0.8, 1.05) + Vector3.UP * 1.5
			_turn_to(tin, OVERRUN)
			tin.wait = _rng.randf_range(0.5, 0.9)
			tin.past = _rng.randf_range(PAST_M.x, PAST_M.y)
		_was_fast = pace
	if not grounded and not _in_air and velocity.y > 3.0:
		_leap = clampf(velocity.y, 5.0, 16.0)
		for tin in beside():
			tin.leap_in = 0.08 + tin.slot * 0.12
	_in_air = not grounded


# Something broke or hit hard. They fly apart, look, and come back.
func scare(at: Vector3, force := 1.0) -> void:
	if _scatter_wait > 0.0:
		return
	var any := false
	for tin in tins:
		if not tin.state in [BESIDE, JOIN, RING, PERCHED, OVERRUN] or tin.pos.distance_to(at) > SMASH_M:
			continue
		any = true
		var out := Vector3(tin.pos.x - at.x, 0.0, tin.pos.z - at.z)
		out = out.normalized() if out.length() > 0.2 else Vector3.RIGHT.rotated(Vector3.UP, tin.phase)
		out = out.rotated(Vector3.UP, _rng.randf_range(-1.1, 1.1))
		# Apart, but not so far back that the camera loses them: who lags is thrown level with the ball.
		var forward := out.dot(_way)
		out += _way * ((0.0 if _hold_back else absf(forward) * 0.6) - forward)
		out *= clampf((7.5 - absf((tin.pos - _foot).dot(_across()))) / 4.0, 0.1, 1.0)
		var on := _way * (maxf(_pace, tin.vel.dot(_way)) + maxf(0.0, -LEVEL_M - (tin.pos - _foot).dot(_way)) / SCATTER_S)
		tin.vel = out * _rng.randf_range(2.0, 4.5) * force + on + Vector3.UP * _rng.randf_range(5.0, 7.5)
		tin.spin_v = Vector3(_rng.randf_range(-9.0, 9.0), _rng.randf_range(-4.0, 4.0), _rng.randf_range(-9.0, 9.0))
		_turn_to(tin, SCATTERED)
		tin.wait = _rng.randf_range(0.35, 0.6)
		tin.lag *= 0.3
		tin.sprint = 0
	if any:
		_apart = true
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
	tin.vault = 0.0


func _go_home(tin: Tin) -> void:
	_turn_to(tin, REST)
	tin.pos = tin.home
	tin.vel = Vector3.ZERO
	tin.slot = -1
	tin.lag = 0.0
	tin.sprint = 0
	tin.leap_in = -1.0
	tin.aloft = false
	tin.awake = false
	tin.hop = 0.0
	tin.hop_v = 0.0
	tin.ease_off = Vector3.ZERO
	tin.spin = Quaternion.IDENTITY
	tin.gauge = 0.0
	tin.fade = 1.0


# The lowest place nobody has. Whoever runs along keeps theirs, so they do not cross over all the time.
func _free_slot() -> int:
	for slot in MOST:
		if not tins.any(func(tin: Tin) -> bool: return tin.slot == slot):
			return slot
	return MOST - 1


# Where a wall comes, it changes over to the other side and stays there until a wall comes on that one.
func _pick_side(tin: Tin, dt: float) -> void:
	tin.side_wait -= dt
	if tin.slot >= 0 and tin.state != BESIDE and _wants_over(tin):
		tin.side = -tin.side
		tin.side_wait = 1.5


func _wants_over(tin: Tin) -> bool:
	return tin.side_wait <= 0.0 and _walled(tin.side, _spot(tin).y) and not _walled(-tin.side, PLACES[0].y)


# On the wrong side of the ball, and near enough to hop across.
func _strayed(tin: Tin) -> bool:
	var from := tin.pos - _foot
	return from.dot(_across()) * tin.side < -1.5 and from.dot(_way) > -VAULT_BACK_M


func _vault(tin: Tin) -> void:
	_vault_wait = VAULT_GAP_S
	tin.side_wait = 1.5
	var from := tin.pos - _foot
	var start := absf(from.dot(_across()))
	var over := (place_of(tin) - tin.pos).dot(_across())
	# So high at the moment it is over the ball, which is not always the top of the jump.
	var clear := VAULT_OVER_M + VAULT_NEARER * maxf(0.0, -from.dot(_way)) - from.y
	var rise := maxf(clear, 0.4)
	var seconds := 0.0
	for i in 4:
		seconds = sqrt(2.0 * rise / GRAVITY) + sqrt(2.0 * maxf(from.y + rise, 0.0) / GRAVITY)
		var late := seconds * clampf(start / maxf(absf(over), 0.1), 0.0, 1.0) - sqrt(2.0 * rise / GRAVITY)
		rise = minf(rise + maxf(0.0, clear - (rise - GRAVITY * 0.5 * late * late)), maxf(clear, 0.4) + VAULT_MORE_M)
	tin.vault = over / seconds
	tin.vel.y = sqrt(2.0 * rise * GRAVITY)
	tin.landed = false
	tin.squash_v += 8.0
	tin.spin_v = _way * signf(tin.vault) * 7.0
	happened.append(["hop", tin.pos, 1.0])


func _walled(side: float, out: float) -> bool:
	var at := _foot + _across() * side * out + _way * maxf(3.0, _pace * WALL_SOON_S)
	return float(_floor.call(at.x, at.z)) - _foot.y > WALL_UP_M


func _across() -> Vector3:
	return _way.cross(Vector3.UP)


func _spot(tin: Tin) -> Vector2:
	var taken := tin.slot >= ON_ONE_SIDE * 2 or tins.any(func(other: Tin) -> bool:
		return other.slot >= 0 and other.slot < tin.slot and other.slot % ON_ONE_SIDE == tin.slot % ON_ONE_SIDE and other.side == tin.side)
	return PLACES[tin.slot if taken else tin.slot % ON_ONE_SIDE]


# Its place on the ground beside the ball right now.
func place_of(tin: Tin) -> Vector3:
	var spot := _spot(tin)
	var along := spot.x - tin.lag
	var out := spot.y + sin(_clock * 1.7 + tin.phase) * 0.45 + (WARY_M if _wary else 0.0)
	var now := (tin.pos - _foot).dot(_across())
	var ahead := (tin.pos - _foot).dot(_way)
	# Left far behind, perhaps by a wall: along the way the ball took.
	if ahead < -9.0:
		return _foot - _way * 3.6 + _across() * tin.side * 1.6
	# On the wrong side of the ball: round behind it.
	if tin.vault == 0.0 and now * tin.side < 1.5:
		along = -3.6
		if ahead > -2.4:
			return _foot + _way * along + _across() * signf(now) * maxf(absf(now), 2.6)
	return _foot + _way * along + _across() * tin.side * out


func _step_tin(tin: Tin, dt: float, ball: Vector3, velocity: Vector3) -> void:
	tin.t += dt
	tin.touched -= dt
	tin.shy -= dt
	var gap := tin.pos - ball
	var far := Vector2(gap.x, gap.z).length()
	var pace := velocity.length()
	if tin.touched <= 0.0 and pace > 3.0 and not tin.state in [PERCHED, AWAY] and gap.length() < BALL_M + RADIUS + 0.12:
		_knock(tin, ball, velocity)
	match tin.state:
		REST:
			_rest(tin, dt, ball, velocity, far)
		JOIN:
			_join(tin, dt, velocity)
		BESIDE:
			_beside(tin, dt, velocity)
			if _still > STOP_S:
				tin.vel = Vector3.ZERO
				_turn_to(tin, RING)
				tin.wait = _rng.randf_range(0.0, 0.5)
		SCATTERED:
			_fly(tin, dt)
			_stay_near(tin, dt, velocity)
			if (tin.landed and tin.t > tin.wait) or tin.t > SCATTER_S or (tin.t > 0.45 and absf((tin.pos - _foot).dot(_across())) > SCATTER_FAR_M):
				tin.spin_v = Vector3.ZERO
				_start(tin, 0.0)
		OVERRUN:
			_overrun(tin, dt, ball, velocity)
		KNOCKED:
			_knocked(tin, dt)
			if tin.along:
				_stay_near(tin, dt, velocity)
		RING:
			_ring(tin, dt, ball, pace)
		PERCHED:
			tin.pos = ball + Vector3.UP * (BALL_M + RADIUS + absf(sin(_clock * 9.0)) * 0.07) + tin.ease_off
			tin.ease_off *= exp(-7.0 * dt)
			if tin.t > tin.wait or _in_air:
				tin.vel = velocity * 0.75 + Vector3.UP * 6.0 - _way * 3.0
				tin.spin_v = _way.cross(Vector3.UP) * 9.0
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
		BYE:
			_wave(tin, dt, ball, velocity, far)
	if tin.state in [JOIN, BESIDE, SCATTERED, OVERRUN, KNOCKED] and far > LOST_M:
		_lose(tin)


func _rest(tin: Tin, dt: float, ball: Vector3, velocity: Vector3, far: float) -> void:
	var to := ball - tin.pos
	var pace := velocity.length()
	var see := far < clampf(pace * SEE_S, 44.0, SEE_M)
	if see and not tin.awake:
		tin.t = 0.0
		tin.wait = 0.05 + (tin.id % 4) * 0.13
		tin.awake = true
	elif not see and far > SEE_M + 8.0:
		tin.awake = false
	if tin.awake:
		tin.yaw = lerp_angle(tin.yaw, atan2(to.x, to.z), 1.0 - exp(-9.0 * dt))
	if tin.afloat:
		tin.pos = Vector3(tin.home.x, maxf(tin.home.y, _surface(tin.home)) + AFLOAT_M + sin(_clock * 2.6 + tin.phase) * 0.06, tin.home.z)
	else:
		_hop(tin, dt, (4.6 if tin.t < 0.7 else 2.4) if tin.awake else 0.0, 0.25)
		tin.pos = tin.home + Vector3.UP * tin.hop
	var closing := Vector3(velocity.x, 0.0, velocity.z).dot(Vector3(tin.pos.x - ball.x, 0.0, tin.pos.z - ball.z)) > 0.0
	var behind := -(tin.pos - _foot).dot(_way)
	var noticed := behind > 0.0 and behind < PASSED_M.y and far < PASSED_M.x if _hold_back else closing and far < clampf(pace * NOTICE_S, NOTICE_M.x, NOTICE_M.y)
	if noticed and pace > JOIN_MPS and following() < MOST and not _ending and not _rival.is_finite():
		if following() == 0:
			_side = 1.0 if (tin.pos - ball).dot(_across()) >= 0.0 else -1.0
		for other in tins:
			if other.state == REST and other.home.distance_to(tin.home) < 5.0 and following() < MOST:
				tin_starts(other, 0.04 + (other.id % 4) * 0.07)
		happened.append(["join", tin.pos, 1.0])


func tin_starts(tin: Tin, after: float) -> void:
	tin.vel = Vector3.ZERO
	_start(tin, after)


func _start(tin: Tin, after: float) -> void:
	if tin.slot < 0:
		tin.slot = _free_slot()
		tin.side = _side * (1.0 if (tin.slot / ON_ONE_SIDE) % 2 == 0 else -1.0)
	_turn_to(tin, JOIN)
	tin.wait = after


# On their own feet until they are beside the ball. If it is not there yet, they set off the way it is going.
func _join(tin: Tin, dt: float, velocity: Vector3) -> void:
	tin.wait -= dt
	_fly(tin, dt)
	var level := Vector3(velocity.x, 0.0, velocity.z)
	var to := _flat(place_of(tin) - tin.pos)
	if to.length() < 2.0 and _flat(tin.vel - level).length() < 12.0 and tin.wait <= 0.0:
		_turn_to(tin, BESIDE)
		tin.sprint = 0
		return
	if tin.wait > 0.0:
		return
	if _still > STOP_S and _flat(tin.pos - _foot).length() < RING_FROM_M:
		_turn_to(tin, RING)
		return
	var ahead := -to.dot(_way)
	var want := level + to * REACH
	if ahead > 0.0 and level.length() > JOIN_MPS:
		want = level * clampf(1.0 - ahead * 0.06, 0.25, 0.9) + (to + _way * ahead) * REACH
	var steer := 90.0
	var leap := _rng.randf_range(3.2, 5.0)
	if _hold_back and (tin.pos - _foot).dot(_across()) * tin.side < 1.5:
		leap = minf(leap, 3.0)
	if _hold_back and _too_high_to_cross(tin):
		want -= _across() * want.dot(_across())
		steer = 400.0
	_leg(tin, dt, want.limit_length(minf(maxf(15.0, level.length() + 20.0), FASTEST)), leap, steer)
	if tin.t > LOST_S:
		_lose(tin)


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


# Off the ground again when it lands, and steering a little in the air.
func _leg(tin: Tin, dt: float, want: Vector3, leap: float, steer: float) -> void:
	var now := _flat(tin.vel).move_toward(want, (steer * 0.12 if tin.landed else steer * dt))
	tin.vel = Vector3(now.x, tin.vel.y, now.z)
	if tin.landed and not tin.afloat:
		tin.limp = -tin.limp
		tin.vel.y += leap
		tin.landed = false
		tin.squash_v += 4.0
		happened.append(["hop", tin.pos, clampf(leap / 7.0, 0.2, 1.0)])


func _lose(tin: Tin) -> void:
	_turn_to(tin, SAD)
	tin.slot = -1
	happened.append(["lost", tin.pos, 1.0])
	if following() == 0:
		_apart = false
		happened.append(["left", tin.pos, 1.0])


# It works to keep up: small hops lose ground, then three big ones win it back.
func _beside(tin: Tin, dt: float, velocity: Vector3) -> void:
	_fly(tin, dt)
	if _flat(tin.pos - _foot).length() > 16.0:
		_start(tin, 0.0)
		return
	var level := _flat(velocity)
	var crossing := (tin.pos - _foot).dot(_across()) * tin.side < 1.5
	var leaps := tin.leap_in > 0.0 and tin.leap_in <= dt and not (crossing and _hold_back)
	tin.leap_in -= dt
	if leaps:
		tin.vel.y = maxf(tin.vel.y, _leap * _rng.randf_range(0.92, 1.08))
		tin.landed = false
		tin.aloft = true
		tin.squash_v += 7.0
		tin.spin_v = _across() * -_rng.randf_range(5.0, 11.0)
	if tin.vault != 0.0:
		var over := level + _across() * tin.vault
		tin.vel = Vector3(over.x, tin.vel.y, over.z)
		if tin.landed or (tin.pos - _foot).dot(_across()) * tin.side > (PLACES[0] as Vector2).y and tin.vel.y < 0.0:
			tin.vault = 0.0
			tin.spin_v = Vector3.ZERO
			tin.lag = 0.0
		return
	if tin.landed and _vault_wait <= 0.0 and tin.leap_in <= 0.0:
		var over := _wants_over(tin)
		if over:
			tin.side = -tin.side
			tin.side_wait = 1.5
		if not _hold_back and (over or _strayed(tin)):
			_vault(tin)
			return
	var pace := level.length()
	if tin.aloft and tin.landed:
		tin.aloft = false
		tin.spin_v = Vector3.ZERO
		tin.squash_v -= 9.0
	if tin.sprint == 0 and not tin.afloat:
		tin.lag += dt * clampf((pace - 8.0) / 17.0, 0.0, 1.3) * (0.7 + 0.5 * absf(sin(tin.phase)))
		if tin.lag > LAG_M * (0.8 + 0.4 * absf(cos(tin.phase))):
			tin.sprint = SPRINT
	var leap := lerpf(2.0, 3.0, clampf(pace / 24.0, 0.0, 1.0)) * _rng.randf_range(0.8, 1.15)
	if tin.landed:
		tin.dodge = _dodge(tin, level)
		if tin.dodge != Vector3.ZERO:
			tin.shy = 0.5
		if tin.sprint > 0:
			leap = _rng.randf_range(4.8, 6.4)
			tin.lag *= 1.0 - 1.0 / tin.sprint
			tin.sprint -= 1
	var to := _flat(place_of(tin) + tin.dodge - tin.pos)
	if _hold_back:
		to -= _way * maxf(0.0, to.dot(_way) + (tin.pos - _foot).dot(_way))
	var steer := 400.0 if _hold_back and (tin.vel - level).dot(_way) > 3.0 else 80.0
	if crossing:
		# Round behind the ball, and low: high up it would lie across the ball in the picture.
		leap = minf(leap, 3.0)
		if _too_high_to_cross(tin):
			to -= _across() * to.dot(_across())
			steer = 400.0
	_leg(tin, dt, (level + to * (REACH if tin.shy <= 0.0 else REACH * 2.0)).limit_length(FASTEST), leap, steer)
	var look := _foot - tin.pos if tin.sprint == 0 and tin.lag < 0.5 else _way
	tin.yaw = lerp_angle(tin.yaw, atan2(look.x, look.z), 1.0 - exp(-7.0 * dt))


# About to pass behind the ball at a height where the camera, further back, would have it before the ball.
func _too_high_to_cross(tin: Tin) -> bool:
	var from := tin.pos - _foot
	var out := from.dot(_across()) * tin.side
	return from.y > ROUND_LOW_M and out < 1.5 and out > -6.0 and absf(from.dot(_way)) < 9.0


# Out of the marks on the ground they are about to reach, and out of the line between the ball and whoever is after it.
func _dodge(tin: Tin, level: Vector3) -> Vector3:
	var has_marks := _marked.is_valid()
	if _enemies.is_empty() and not has_marks:
		return Vector3.ZERO
	var place := place_of(tin)
	var out := _across() * tin.side
	for way: Vector3 in [Vector3.ZERO, out * 3.0, _way * -3.0, out * 6.0, out * 6.0 - _way * 4.0, out * 10.0]:
		var target := place + way
		if not _out_of_line(target):
			continue
		if has_marks:
			var hit := false
			for soon: float in DODGE_LOOKAHEAD:
				if _marked.call(target + level * soon):
					hit = true
					break
			if hit:
				continue
		return way
	return out * 12.0 - _way * 4.0


func _out_of_line(at: Vector3) -> bool:
	if _enemies.is_empty():
		return true
	var at2 := Vector2(at.x, at.z)
	var foot2 := Vector2(_foot.x, _foot.z)
	for enemy in _enemies:
		if Geometry2D.get_closest_point_to_segment(at2, foot2, Vector2(enemy.x, enemy.z)).distance_squared_to(at2) < LINE_M_SQ:
			return false
	return true


# However it got ahead of the ball, it comes to rest no further on than past. Returns how fast it still slides.
func _slow_down(tin: Tin, dt: float, velocity: Vector3, past: float, least_drag: float) -> float:
	var with := _way * maxf(0.0, velocity.dot(_way))
	var slide := _flat(tin.vel) - with
	var left := maxf(past - (tin.pos - _foot).dot(_way), 0.3)
	var drag := clampf(slide.length_squared() / (2.0 * left), least_drag, SLIDE_DRAG.y)
	slide = slide.move_toward(Vector3.ZERO, drag * dt)
	tin.vel = Vector3(slide.x + with.x, tin.vel.y, slide.z + with.z)
	return slide.length()


# Only what carries it away from the ball: on its way back it is as fast as it likes.
func _stay_near(tin: Tin, dt: float, velocity: Vector3) -> void:
	var ahead := (tin.pos - _foot).dot(_way)
	if ahead > 0.0 and (_flat(tin.vel) - _way * maxf(0.0, velocity.dot(_way))).dot(_way) > 0.0:
		_slow_down(tin, dt, velocity, 0.0 if _hold_back else PAST_M.y, 0.0)
	if ahead > 0.0 and _hold_back:
		# To the side and back, never lying before the ball.
		var out := (tin.pos - _foot).dot(_across())
		var side := signf(out) if absf(out) > 0.2 else tin.side
		var want := _flat(velocity) - _way * 4.0 + _across() * side * (6.0 if absf(out) < 4.0 else 0.0)
		var now := _flat(tin.vel).move_toward(want, 90.0 * dt)
		tin.vel = Vector3(now.x, tin.vel.y, now.z)


# The ball braked and they did not. They slide past, turn round and look at it.
func _overrun(tin: Tin, dt: float, ball: Vector3, velocity: Vector3) -> void:
	_fly(tin, dt)
	if _slow_down(tin, dt, velocity, tin.past, SLIDE_DRAG.x if tin.landed else 0.0) > 3.0:
		tin.wait = maxf(tin.wait, tin.t + LOOK_ROUND_S) if tin.t < 1.5 else tin.wait
		return
	var look := ball - tin.pos
	tin.yaw = lerp_angle(tin.yaw, atan2(look.x, look.z), 1.0 - exp(-12.0 * dt))
	if tin.t > tin.wait:
		_start(tin, 0.0)


# Their way ends here and the ball's does not.
func _say_goodbye(tin: Tin) -> void:
	var turn := maxi(tin.slot, 0)
	if tin.state == PERCHED:
		tin.vel = Vector3.UP * 5.0
	tin.spin_v = Vector3.ZERO
	tin.slot = -1
	tin.lag = 0.0
	tin.sprint = 0
	tin.leap_in = -1.0
	tin.aloft = false
	_turn_to(tin, BYE)
	tin.wait = 0.1 + turn * 0.16
	_apart = false
	happened.append(["bye", tin.pos, 1.0])


# They run ahead to the end, waving back at the ball with their rods, and stop there side by side.
func _wave(tin: Tin, dt: float, ball: Vector3, velocity: Vector3, far: float) -> void:
	var level := _flat(velocity)
	if not _ending and not _rival.is_finite() and tin.t > 1.0 and far < NOTICE_M.y and level.length() > JOIN_MPS:
		_start(tin, 0.0)
		return
	if far > BYE_GONE_M and tin.t > 3.0:
		_turn_to(tin, AWAY)
		return
	_fly(tin, dt)
	if _rival.is_finite():
		_clear_off(tin, dt, ball)
		return
	var room := _room(tin.pos, _way)
	var pace := _flat(tin.vel).length()
	var along := maxf(level.dot(_way), 6.0)
	var from := tin.pos - _foot
	var out := from.dot(_across())
	var ahead := from.dot(_way)
	var want := minf(clampf(along + (BYE_AHEAD_M - ahead) * BYE_REACH, 0.0, END_MPS), sqrt(2.0 * END_DRAG * room))
	var aside := Vector3.ZERO
	if _hold_back and not _within(_ahead, tin.pos):
		want = minf(want, along if ahead < -0.5 else maxf(0.0, along - 2.0))
		aside = _across() * _aside_to_ahead(tin.pos, 1.0 if out >= 0.0 else -1.0) * AHEAD_ASIDE_MPS
	elif absf(out) < PASS_M and ahead < PASS_M and room > 0.0:
		want = minf(want, along - 1.0)
		aside = _across() * (signf(out) if out != 0.0 else 1.0) * PASS_ASIDE_MPS
	var run := _flat(tin.vel).move_toward(_way * want + aside, 160.0 * dt)
	tin.vel = Vector3(run.x, tin.vel.y, run.z)
	var look := ball - tin.pos
	tin.yaw = lerp_angle(tin.yaw, atan2(look.x, look.z), 1.0 - exp(-10.0 * dt))
	if ahead > 0.0 and _hurdle(tin):
		return
	if not tin.landed:
		return
	var leap := _rng.randf_range(2.2, 3.4)
	if tin.wait > 0.0 and tin.t > tin.wait:
		tin.wait = 0.0
		leap = BYE_LEAP
	elif pace < 2.0 or ahead > PASS_M:
		leap = _rng.randf_range(BYE_LEAPS.x, BYE_LEAPS.y)
	tin.limp = -tin.limp
	tin.vel.y += leap
	tin.landed = false
	tin.squash_v += leap
	happened.append(["hop", tin.pos, clampf(leap / 7.0, 0.2, 1.0)])


# Whether something stands so close before it that it has to jump now. In the air already it jumps higher.
func _hurdle(tin: Tin) -> bool:
	var seconds := 0.0
	while seconds < HURDLE_S:
		seconds += 0.03
		var there := tin.pos + _flat(tin.vel) * seconds
		if not hurdles.any(func(place: Rect2) -> bool: return place.grow(RADIUS).has_point(Vector2(there.x, there.z))):
			continue
		var rise := float(_floor.call(there.x, there.z)) + HURDLE_M - tin.pos.y
		var leap := rise / seconds + GRAVITY * 0.5 * seconds
		if tin.vel.y > leap - 0.8:
			return false
		tin.vel.y = leap
		tin.landed = false
		tin.squash_v += leap * 0.5
		happened.append(["hop", tin.pos, 1.0])
		return true
	return false


# Which way out on this side of the ball the ground begins where they may run ahead, 0 for nowhere near.
func _aside_to_ahead(at: Vector3, side: float) -> float:
	for metres in range(1, AHEAD_LOOK_M + 1):
		if _within(_ahead, at + _across() * side * metres):
			return side
	return 0.0


# Away from the rival and the ball, back rather than on, and then they watch from there.
func _clear_off(tin: Tin, dt: float, ball: Vector3) -> void:
	var off := _flat(tin.pos - _rival)
	var from_ball := _flat(tin.pos - ball)
	var near := minf(off.length(), from_ball.length())
	var way := (off.normalized() + from_ball.normalized() - _way * 0.6).normalized()
	var run := _flat(tin.vel).move_toward(way * CLEAR_MPS if near < ROOM_M else Vector3.ZERO, 90.0 * dt)
	tin.vel = Vector3(run.x, tin.vel.y, run.z)
	tin.yaw = lerp_angle(tin.yaw, atan2(-off.x, -off.z) if near >= ROOM_M else atan2(way.x, way.z), 1.0 - exp(-10.0 * dt))
	if tin.landed:
		tin.limp = -tin.limp
		tin.vel.y += 2.6 if near < ROOM_M else 1.4
		tin.landed = false


# How far it is from here to where they have to stand, looking this way.
func _room(at: Vector3, way: Vector3) -> float:
	for metres in 40:
		if _within(_ends, at + way * metres):
			return maxf(0.0, metres - 1.0 - END_KEEP_M)
	return 40.0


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
	var round_it := Vector3(sin(tin.id * 2.4), 0.0, cos(tin.id * 2.4))
	if _hold_back:
		round_it -= _way * maxf(0.0, round_it.dot(_way)) * 2.0
	var place := ball + round_it * RING_M
	var to := Vector3(place.x - tin.pos.x, 0.0, place.z - tin.pos.z)
	var look := ball - tin.pos
	tin.yaw = lerp_angle(tin.yaw, atan2(look.x, look.z), 1.0 - exp(-8.0 * dt))
	if not tin.landed or tin.wait > 0.0:
		return
	if to.length() < 0.7 and tin.t > 1.6 and not _hold_back and not _somebody(PERCHED):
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


func _knock(tin: Tin, ball: Vector3, velocity: Vector3) -> void:
	tin.along = tin.slot >= 0 and tin.state != RING
	var kinds := (KNOCKS_ALONG if tin.along else KNOCKS).filter(func(kind: String) -> bool: return kind != tin.knock and not (kind == "perch" and (_hold_back or _somebody(PERCHED))))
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
	if tin.along:
		happened.append(["shout", tin.pos, 1.0])
		_start(tin, 0.0)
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
	tin.ease_off = Vector3.ZERO
	tin.vel.y -= GRAVITY * dt
	var next := tin.pos + tin.vel * dt
	if _within(_ends, next) and not _within(_ends, tin.pos):
		tin.vel = Vector3(tin.vel.x * -0.3, tin.vel.y, tin.vel.z * -0.3)
		next = tin.pos + tin.vel * dt
	var floor_y := float(_floor.call(next.x, next.z)) + RADIUS
	var step_up := maxf(WALL_M, _flat(tin.vel).length() * dt * 1.6)
	if floor_y - next.y > step_up:
		# Along the wall if there is a way, otherwise straight up on the spot.
		for slide: Vector3 in [Vector3(tin.vel.x, tin.vel.y, 0.0), Vector3(0.0, tin.vel.y, tin.vel.z), Vector3(0.0, tin.vel.y, 0.0)]:
			next = tin.pos + slide * dt
			floor_y = float(_floor.call(next.x, next.z)) + RADIUS
			if floor_y - next.y <= step_up or slide.x == slide.z:
				tin.vel = slide
				break
	var surface := _surface(next)
	if surface > floor_y - RADIUS:
		floor_y = maxf(floor_y, surface + AFLOAT_M)
	tin.landed = next.y <= floor_y
	if tin.landed:
		next.y = floor_y
		# On a slope the ground itself rises or falls under them. They bounce off that, not off the level.
		var most := _flat(tin.vel).length() * SLOPE_MOST
		var slope := 0.0 if surface > floor_y - RADIUS - AFLOAT_M else clampf((floor_y - float(_floor.call(tin.pos.x, tin.pos.z)) - RADIUS) / dt, -most, minf(most, RAMP_MPS))
		var hit := tin.vel.y - slope
		if hit < -2.5:
			happened.append(["land", next, clampf(-hit / 14.0, 0.2, 1.0)])
			tin.squash_v += hit * 0.9
			tin.vel.y = slope - hit * 0.48
			tin.landed = hit > -3.3
		else:
			tin.vel.y = slope
	tin.pos = next
	var flat := Vector2(tin.vel.x, tin.vel.z)
	if flat.length() > 1.5 and tin.state == JOIN:
		tin.yaw = lerp_angle(tin.yaw, atan2(flat.x, flat.y), 1.0 - exp(-10.0 * dt))


# What the copper and the rod do with it all.
func _body(tin: Tin, dt: float) -> void:
	var h := minf(dt, 0.02)
	tin.squash_v += (-tin.squash * 420.0 - tin.squash_v * 17.0) * h
	tin.squash = clampf(tin.squash + tin.squash_v * h, -0.35, 0.3)
	var loose: bool = tin.state in [SCATTERED, KNOCKED] or (tin.state == BESIDE and (tin.aloft or tin.vault != 0.0))
	if loose and tin.spin_v.length_squared() > 0.01:
		tin.spin = (Quaternion(tin.spin_v.normalized(), tin.spin_v.length() * dt) * tin.spin).normalized()
	else:
		var lying := tin.state in [REST, SAD, AWAY] and not tin.afloat
		var rest_on := Quaternion(Vector3.RIGHT.rotated(Vector3.UP, tin.phase), LIE * (1.0 - tin.gauge)) if lying else Quaternion.IDENTITY
		tin.spin = tin.spin.slerp(rest_on, 1.0 - exp(-11.0 * dt))
	var limping := tin.state in [BESIDE, JOIN, REST] and (tin.hop > 0.0 or not tin.landed) and not tin.afloat and not tin.aloft
	tin.rock = lerpf(tin.rock, tin.limp * ROCK if limping else 0.0, 1.0 - exp(-14.0 * dt))
	var full := 1.0
	match tin.state:
		REST:
			full = 1.0 if tin.awake and tin.t > tin.wait else 0.0
		SAD, AWAY:
			full = 0.0
		BYE:
			full = 0.0 if _flat(tin.pos - _foot).length() > BYE_GONE_M * 0.7 else 1.0
	if tin.shy > 0.0:
		full = 0.0
	tin.gauge = lerpf(tin.gauge, full, 1.0 - exp(-(3.0 if tin.state == SAD else 8.0) * dt))
	var drag := Vector2(sin(tin.phase + _clock * 5.0) * 0.05, -clampf(_flat(tin.vel).length() * 0.02, 0.0, 0.6) if tin.state in [BESIDE, JOIN] else 0.0)
	if tin.state == KNOCKED and tin.landed:
		drag = Vector2(sin(_clock * 17.0), cos(_clock * 17.0)) * 0.6
	elif tin.state == SCATTERED and tin.t > tin.wait:
		drag = Vector2(sin(_clock * 13.0) * 0.7, 0.0)
	elif tin.state == BYE:
		drag = Vector2(sin(_clock * 9.0 + tin.phase) * 0.9, 0.0)
	tin.swing_v += ((drag - tin.swing) * 160.0 - tin.swing_v * 9.0) * h
	tin.swing_v.y += tin.squash_v * 0.12 * h * 60.0
	tin.swing = (tin.swing + tin.swing_v * h).limit_length(1.2)
