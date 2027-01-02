extends RefCounted

# Long enough, for a ring this small, that a ball steered aside gets out of it even when the turn comes 0.8 s late.
const WARN := 1.5
const SPRAY := 0.32
# From one mark to the next.
const EVERY := 2.5
# In the first round, for a ball that only rolls: time to look at the pump and find the wheel.
const ROLLS_EVERY := 5.0
# A lost piece buys the player this long to look at it before the next mark is laid.
const REST := 1.4
# From the second round on the marks come in threes, one right after the other, and then a quiet: the time to take the
# wheel or a cap. The third lies before the cap the ball rolls at, so nobody simply rams on through.
const IN_A_ROW := 3
const QUIET := 2.4
# A shot at the relief valve ends the three, and the quiet is that much longer.
const SHUT_QUIET := 3.0
# A cap counts as the ball's goal this near and this close to straight ahead.
const CAP_NEAR := 30.0
const CAP_AHEAD := 0.7
const RADIUS := 5.0
const HEIGHT := 2.5
# Whoever swings round on the line must not be asked to brake just when it is time to let go. The next mark waits until the
# ball has been off the line this long, so a good throw is in the mouth by then. But a line is no shelter: once a mark is
# due, one full circle, or this many seconds for a ball that hardly goes round, is the longest it waits. Only once the lid
# is up does it wait for the throw itself: the line parts soon after, so nobody hangs there for long.
const OFF_LINE := 0.7
const LONGEST := 6.0
# The drum's floor is flat for 40 m around the pump. A mark ends where the wall begins.
const FLOOR := 40.0 - RADIUS
# Past this speed a mark no longer runs further ahead.
const LEAD_SPEED := 30.0
# The line draws the ball in this near and then round.
const DRAWN := 12.0
# How much of the way a rolling ball bends is seen, in radians a second, and how fast it is noticed.
const BEND := 1.0
const NOTICE := 0.15
const STEPS := 12
# The bank starts here. Whoever rides it stays above the water.
const WALL := 28.0
const RIM := 40.0
# The flood ends here: against the bank at its own height, and at the way out where the floor stays level.
const SHORE := 36.0
# And in front of the leaves in the outlet: whoever is held by a raised one stands dry. The outlet lies on the X side.
const SILL := 32.0
# A ball that rolls toward the pump, seen half a second late, still turns and reaches the bank before the first burn.
const RISE := 3.1
# One burn for whoever stays in it from the first drop to the last, never a second.
const FLOOD := 1.6
const WATER_TOP := 1.11
# From the end of one wave to the next rise. With the rise it is the time to work at the wheel.
const DRY := 1.5
const Tuning := preload("res://src/movement/tuning.gd")
const HotFloor := preload("res://src/combat/hot_floor.gd")

enum Wash { CLEAR, LOW, HIGH }

var origin := Vector3.ZERO
var strike := Vector3.ZERO
var warning := 0.0
var spray := 0.0
var surge
# Whether a place is in the picture. What the player cannot see is not laid: the mark then lies where the ball is.
var shows := Callable()
# The caps that still stand, on the floor.
var caps: Array[Vector3] = []
var _row := 0
var _cool := 0.40
var _rest := 0.0
var _met := false
var _laid := false
var _due := false
var _off_line := INF
var _circled := 0.0
var _throws := false
var _waited := 0.0
var _last_at := Vector2.ZERO
var _floor := HotFloor.new()
var _opening := Vector3.ZERO
var _way := Vector3.ZERO
var _bend := 0.0


# Vent to the far side of the incoming line. A rider can keep rolling
# straight through the eye, even if the first pass already broke the lid.
func approach(ball: Vector3, motion: Vector3) -> void:
	var side := motion.cross(Vector3.UP)
	if side.is_zero_approx():
		side = (origin - ball).cross(Vector3.UP)
	if side.is_zero_approx():
		side = Vector3.RIGHT
	if side.dot(ball - origin) > 0.0:
		side = -side
	_opening = side.normalized() * 24.0
	_cool = 2.0


func change(next_surge) -> void:
	warning = 0.0
	spray = 0.0
	if _opening.is_zero_approx():
		_cool = 0.40
	_rest = REST
	_row = 0
	surge = next_surge
	if surge != null:
		# The wave comes out of the mouth when the water is up.
		var wave: Object = surge
		var pace: float = wave.get(&"front_speed")
		wave.set(&"front_start", -RISE * pace)
		wave.call(&"begin")
	_wait_anew()


# Water bursts up through one round piece of floor. The mark is laid once and never moves again. The next one waits
# until the player can see the ball: `seen` is false while something hides it. `circling` says that the ball is on the line
# and goes round the way that winds; then the next one waits too. `open` says that the lid is up while it does.
func step_strike(dt: float, phase: int, ball: Vector3, v: Vector3, swinging: bool, seen := true, circling := false, open := false) -> bool:
	spray = maxf(0.0, spray - dt)
	_rest -= dt
	_follow(dt, v)
	var held := _holds_back(dt, ball, circling, open)
	if warning > 0.0:
		warning = maxf(0.0, warning - dt)
		if warning > 0.0:
			return false
		spray = SPRAY
		return bursts_on(ball)
	# Once the pipe breaks the surge owns the wet floor. Give the
	# next burst a full warning on dry ground.
	if surge != null and (surge.elapsed < RISE + FLOOD or surge.front > surge.route.total):
		return false
	_cool -= dt
	var longer := ROLLS_EVERY - EVERY if phase == 1 and not swinging and _laid else 0.0
	_due = _due or _cool <= -longer
	if _due and held:
		# The place meant for the entrance is past by the time the swing is over.
		_opening = Vector3.ZERO
	elif _due and _rest <= 0.0 and seen:
		var aim := ball - origin
		if not _opening.is_zero_approx():
			aim = _opening
			_opening = Vector3.ZERO
		elif phase > 1 or not swinging:
			# Only the first ride on the line gets its marks behind it. Whoever just drives about has them on the way.
			var place := ahead(ball, v, swinging)
			if phase == 2 and _row == IN_A_ROW - 1 and not swinging:
				place = _before_cap(ball, v, place)
			if not shows.is_valid() or shows.call(place):
				aim = place - origin
		aim.y = 0.0
		strike = origin + aim.limit_length(FLOOR)
		warning = WARN
		_cool = EVERY - WARN
		if phase == 2:
			_row = (_row + 1) % IN_A_ROW
			_cool = QUIET if _row == 0 else 0.0
		_laid = true
		_wait_anew()
	return false


func bursts_on(ball: Vector3) -> bool:
	var offset := ball - strike
	return Vector2(offset.x, offset.z).length() <= RADIUS and absf(offset.y) < HEIGHT


# The water comes up, and is not down again yet.
func rises() -> bool:
	return surge != null and surge.elapsed > 0.0 and surge.elapsed < RISE + FLOOD


# Whether the flood burns a ball here.
func wets(ball: Vector3) -> bool:
	return _touches(ball) and Vector2(ball.x - origin.x, ball.z - origin.z).length() < SHORE and ball.x - origin.x < SILL


func _touches(ball: Vector3) -> bool:
	return ball.y - Tuning.RADIUS <= origin.y + WATER_TOP


# In the middle of the three: a mark lies or the next one follows at once.
func calls(phase: int) -> bool:
	return phase == 2 and surge == null and (_row > 0 or warning > 0.0)


# The valve was shot: what is marked does not come, and nothing new for a while.
func call_off() -> void:
	open_up()
	_cool += SHUT_QUIET


# He lies open: the opening is earned, so the three end with it and the next ones wait for a whole quiet.
func open_up() -> void:
	warning = 0.0
	_row = 0
	_cool = QUIET
	_wait_anew()


func _before_cap(ball: Vector3, v: Vector3, otherwise: Vector3) -> Vector3:
	var way := v.slide(Vector3.UP).normalized()
	var best := otherwise
	var nearest := CAP_NEAR
	for cap: Vector3 in caps:
		var to := (cap - ball).slide(Vector3.UP)
		if to.length() < nearest and to.normalized().dot(way) >= CAP_AHEAD:
			nearest = to.length()
			best = cap
	return best


func _wait_anew() -> void:
	_due = false
	_circled = 0.0
	_waited = 0.0


# Whether the swing holds the next mark back.
func _holds_back(dt: float, ball: Vector3, circling: bool, open: bool) -> bool:
	var at := Vector2(ball.x - origin.x, ball.z - origin.z)
	_off_line = 0.0 if circling else _off_line + dt
	if _due:
		_circled += absf(_last_at.angle_to(at))
		_waited += dt
	_last_at = at
	_throws = _off_line < OFF_LINE and (_throws or open)
	return _throws or (_off_line < OFF_LINE and _circled < TAU and _waited < LONGEST)


# How the ball's way over the floor bends, as a yaw.
func _follow(dt: float, v: Vector3) -> void:
	var way := Vector3(v.x, 0.0, v.z)
	var rate := 0.0
	if _way.length() > 1.0 and way.length() > 1.0:
		rate = clampf(_way.signed_angle_to(way, Vector3.UP) / dt, -BEND, BEND)
	_bend = lerpf(_bend, rate, 1.0 - exp(-dt / NOTICE))
	_way = way


# Where the ball will be when the water comes, if the player changes nothing. Rolling, it goes on in the same bend. On the
# line it is drawn in and goes round faster the nearer it gets, as a skater does who pulls the arms in.
func ahead(ball: Vector3, v: Vector3, swinging: bool) -> Vector3:
	var motion := Vector3(v.x, 0.0, v.z).limit_length(LEAD_SPEED)
	var dt := WARN / STEPS
	if not swinging:
		for step in STEPS:
			motion = motion.rotated(Vector3.UP, _bend * dt)
			ball += motion * dt
		return ball
	var arm := ball - origin
	arm.y = 0.0
	var reach := maxf(arm.length(), RADIUS)
	var round_it := arm.cross(motion).y
	var closing := minf(0.0, arm.dot(motion) / reach)
	var near := reach
	var turned := 0.0
	for step in STEPS:
		turned += round_it / (near * near) * dt
		near = maxf(minf(near, DRAWN), near + closing * dt)
	return origin + arm.rotated(Vector3.UP, turned) * (near / reach)


func flood_level() -> float:
	if surge == null:
		return 0.0
	var t: float = surge.elapsed
	if t < RISE:
		return t / RISE
	return 1.0 - smoothstep(RISE + FLOOD, RISE + FLOOD + 0.35, t)


func flooded() -> bool:
	return surge != null and surge.elapsed >= RISE and surge.elapsed < RISE + FLOOD


func step_surge(dt: float, ball: Vector3, v: Vector3) -> Wash:
	if surge == null:
		return Wash.CLEAR
	surge.step(dt, ball, v)
	if surge.front > surge.route.total + surge.front_speed * DRY:
		surge.begin()
		_met = false
	var radius := Vector2(ball.x - origin.x, ball.z - origin.z).length()
	var touching := _touches(ball)
	# A small jump can clear the water without qualifying for a crest ride.
	var high := ball.y > origin.y + 2.8 or (radius >= WALL and not touching)
	if _floor.step(dt, flooded() and wets(ball)):
		return Wash.LOW
	if _met or surge.front < 0.0 or surge.front > surge.route.total or radius > RIM or not high:
		return Wash.CLEAR
	if not surge.push(ball, v).is_zero_approx():
		_met = true
		return Wash.HIGH
	return Wash.CLEAR
