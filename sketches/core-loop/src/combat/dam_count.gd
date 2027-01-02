extends RefCounted

# One clock for the gate, the clunks, the moving winch and the pilot.
const COUNT := 3.0
const OPEN := 3.0
const RESET := 3.5
const HELP := 20.0
const HELP_OPEN := 6.0
# This long since the start or the last piece and every opening comes to the ball's lane and lasts, until two are broken.
const STUCK := 40.0
# Whoever goes for the drum itself is shown the water: the lamps of the gate nearest to them run this much faster,
# and it stays open long enough to roll back, turn and come in. After that the drum gives no second hint for a while.
const ASKED_PACE := 1.5
const ASKED_OPEN := 12.0
const ASKED_PAUSE := 12.0
# The water that a shot has brought forward runs this long.
const HURRIED_OPEN := 5.0
const JAM := 12.0
const PITCH := 22.0
# What a ball at rest reaches within ten metres without boost, so holding forward is enough to ride.
const SKIM := 10.0
# The water takes a ball that comes at the gates: at most 45 degrees off, and not while its player steers out. As
# shares of the ball's way and of the held way that point at the gates.
const COMES := 0.7
const STEERS_IN := 0.2
const RUN := 34.0
# Up to here the water still takes a ball that is already on the ramp.
const TAKES_TO := RUN - 7.0
const LAMP_RUN := 18.0
const FIRST_LIGHT := 1.7
const RISE := 10.0
const RUNOUT_RISE := 4.8
const SPAN := 9.0
# The breaking wave runs out from the gates over this much ground. It is drawn and it strikes by these.
const SPLASH_FROM := 9.5
const SPLASH_M := 9.0
const SPLASH_WIDTH := 16.5
# The timber that comes down with it in the second phase.
const TIMBER_TIME := 1.2
const TIMBER_WIDTH := 16.0
# How near to its middle it strikes, and where that stops before the gates.
const TIMBER_REACH := 2.0
const TIMBER_ENDS := 5.0
const TIMBER_HEIGHT := 4.5
# It rolls down the ride high over the ground. From here on it is low enough to strike, until it stops.
const TIMBER_FROM := 20.0
const TIMBER_ROLLS_M := TIMBER_FROM + TIMBER_ENDS + TIMBER_REACH

var phase := 1
var lane := 0
var from_x := 0.0
var time := 0.0
var duration := OPEN
var idle := 0.0
# Seconds since the start or the last piece.
var dry := 0.0
var turns := 0
var jammed := false
var helped := false
var broken := false
var _pending := 0.0
var _delay := RESET
var _followed := false
var _asked := false
var _hurried := false
var _pause := 0.0
# Seconds since the last water stopped, endless before the first.
var _dry_for := INF


func live() -> bool:
	return time >= COUNT and time < COUNT + duration


func just_shut(seconds: float) -> bool:
	return not live() and _dry_for < seconds


func lit_steps() -> int:
	return clampi(1 + floori((time - FIRST_LIGHT) * 3.0 / (COUNT - FIRST_LIGHT)), 0, 3)


func lamps() -> int:
	return clampi(3 - floori(time + 0.000001), 0, 3)


func travel() -> float:
	return lerpf(from_x, PITCH * lane, smoothstep(-_delay, 0.7, time))


func stuck() -> bool:
	return phase <= 2 and dry >= STUCK


# The gate stays open under a ball that is already on the water.
func hold(dt: float) -> void:
	duration = maxf(duration, time - COUNT + 2.0 * dt)


func jam(seconds: float) -> void:
	if seconds > 0.0:
		broken = true
		_pending = maxf(_pending, seconds)


func _begin(next: int, delay: float) -> void:
	from_x = travel()
	lane = next
	time = -delay
	_delay = delay
	_followed = false
	jammed = phase == 3 or _pending > 0.0
	if jammed:
		lane = 0
	duration = (_pending if _pending > 0.0 else JAM) if jammed else OPEN
	_pending = 0.0
	if _asked:
		_pause = ASKED_PAUSE
	_asked = false
	_hurried = false
	helped = false
	turns += 1


# In the dark before the lamps another gate is taken, without a new count.
func _steer(next: int) -> void:
	from_x = travel()
	_delay = -time
	lane = 0 if jammed else next


# The keeper can see an incoming roll before the fight banner. Count
# down to one second short of the lip, then let the clock run normally.
func approach(distance: float, across: float, velocity: Vector3) -> void:
	if jammed or phase != 1 or turns != 0 or time >= COUNT or velocity.z < 6.0 or distance < -22.0 or distance > 135.0:
		return
	var eta := maxf(0.0, distance / velocity.z)
	var aim := across + velocity.x * minf(eta, 2.0)
	if absf(aim) > 42.0:
		return
	lane = clampi(roundi(aim / PITCH), -1, 1)
	from_x = lane * PITCH
	time = clampf(COUNT + 1.0 - eta, maxf(0.01, time), COUNT)


# Nobody is looking: the lamps an approaching ball had started go out again.
func rest() -> void:
	time = 0.0
	from_x = travel()


# Somebody went for the drum where no water stands. Brings the next opening forward and to them; true if it did.
func ask(across: float) -> bool:
	if live() or _asked or _pause > 0.0:
		return false
	var near := 0 if phase == 3 else nearest(across)
	if near != lane or time < 0.0:
		_begin(near, 0.0)
	_asked = true
	_followed = true
	duration = maxf(ASKED_OPEN, duration)
	idle = 0.0
	return true


# His steam is out: the lamps run faster and the water runs longer.
func hurry() -> void:
	_hurried = true
	duration = maxf(HURRIED_OPEN, duration)


static func nearest(across: float) -> int:
	return clampi(roundi(across / PITCH), -1, 1)


func advance(dt: float, across: float) -> void:
	idle += dt
	dry += dt
	_dry_for = 0.0 if live() else _dry_for + dt
	_pause = maxf(0.0, _pause - dt)
	time += dt * (ASKED_PACE if (_asked and time >= 0.0 or _hurried) and time < COUNT else 1.0)
	if absf(time - COUNT) < 0.000001:
		time = COUNT
	if _pending > 0.0:
		_begin(lane, 0.0)
	if stuck() and not jammed:
		duration = maxf(HELP_OPEN, duration)
		# The last look at the ball before the first lamp. After it the lamps keep their word.
		if time >= 0.0 and time < dt and not _followed:
			if absf(across - PITCH * lane) > 0.6 * PITCH and nearest(across) != lane:
				if phase == 1:
					_begin(nearest(across), 1.0)
				else:
					_steer(nearest(across))
			_followed = true
	# Lamps that count keep their word: before the ball the help is a longer opening, elsewhere it waits for the dark.
	elif idle >= HELP - 0.000001 and not helped and (time < 0.0 or time < COUNT and lane == (0 if jammed else nearest(across))):
		if time < 0.0:
			# With beats of steam in the dark the clock keeps its time, and only the gate changes.
			if phase == 1:
				_begin(nearest(across), 0.0)
			else:
				_steer(nearest(across))
		helped = true
		duration = maxf(HELP_OPEN, duration)
		idle = 0.0
	if time >= COUNT + duration - 0.000001:
		_begin(nearest(across) if stuck() else (-lane if lane != 0 else 1) if phase == 2 else 0, RESET)


func lose_chunk() -> void:
	phase += 1
	idle = 0.0
	dry = 0.0
	if phase == 3 and not broken:
		jam(JAM)
	_begin(1 if phase == 2 else 0, RESET)


static func in_splash(relative: Vector3) -> bool:
	return relative.y < 2.0 and absf(relative.x) <= SPLASH_WIDTH * 0.5 and relative.z <= SPLASH_FROM and relative.z >= SPLASH_FROM - SPLASH_M


static func skims(speed: float) -> bool:
	return speed >= SKIM


# `held` is the level way the player asks for, zero with no key held.
static func takes(velocity: Vector3, held: Vector3) -> bool:
	var speed := Vector2(velocity.x, velocity.z).length()
	return skims(speed) and velocity.z >= speed * COMES and (held.is_zero_approx() or held.z >= held.length() * STEERS_IN)


static func lift(distance: float, height: float, velocity: Vector3, gravity: float, top := RISE) -> Vector3:
	# Water supports the underside of the ball. Leaving the crest or
	# jumping above it gives control straight back to gravity.
	var u := clampf(1.0 - distance / RUN, 0.0, 1.0)
	var slope := 2.0 * top * u / RUN
	var rise := slope * velocity.z + 7.0 * (top * u * u - height)
	var up := gravity + 22.0 * (rise - velocity.y)
	return Vector3.UP * clampf(up, 0.0, 110.0)


# How far before the gates' foot the timber is, on the clock of the gate.
static func timber_at(clock: float) -> float:
	var t := clampf((clock - COUNT) / TIMBER_TIME, 0.0, 1.0)
	return RUN * (1.0 - t) - TIMBER_ENDS * t


# When it is low enough to strike, on the clock of the gate.
static func timber_lands() -> float:
	var way := RUN - TIMBER_FROM - TIMBER_REACH
	return COUNT + TIMBER_TIME * way / (RUN + TIMBER_ENDS)
