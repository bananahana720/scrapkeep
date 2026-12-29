extends RefCounted

# One clock for the gate, the clunks, the moving winch and the pilot.
const COUNT := 3.0
# The wave has run out into the yard after this long. The gate stands open longer: whoever sees the eye from the far side
# of the yard has the time to roll there.
const OPEN := 3.0
const STAYS := 6.0
const RESET := 3.5
# Every opening a player tried for and got nothing from makes the later ones this much longer, up to so many misses.
# From the second miss on the next gate is the one before the ball.
const MISS_STAYS := 1.5
const MISSES := 4
const MISSES_CALL := 2
# Until the water has carried the ball once every opening is a gift: all three gates together, so that whoever rolls at
# the dam ends on the wave, and long enough to see it from the far end of the yard and still roll up on it.
const GIFT_OPEN := 8.0
const HELP := 20.0
# But first the water before it has run off for this long, or two streams would be one.
const HELP_DARK := 1.0
const HELP_OPEN := 9.0
# This long since the start or the last piece and every opening comes to the ball's lane and lasts, until two are broken.
const STUCK := 40.0
# Whoever goes for the drum itself is shown the water: the lamps of the gate nearest to them run this much faster,
# and it stays open long enough to roll back, turn and come in. After that the drum gives no second hint for a while.
const ASKED_PACE := 1.5
const ASKED_OPEN := 12.0
const ASKED_PAUSE := 12.0
const JAM := 12.0
const PITCH := 22.0
# A ball this far to the side has left the yard. The next water calls it back, whichever gate's turn it was.
const AWAY_M := 48.0
# With this speed a ball breaks a timber instead of being hurt by it. The water asks for no speed.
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
# Here the count waits while a ball that heads for the gates is still too far away.
const FAR_OFF := 0.01
# The drum stands in the bed of the open gate's stream, its middle this high: a ball that rolls past beside the eye
# still strikes its rim. The wave before it is lower, so that one sees the eye over it.
const STANDS := 3.6
const RISE := 2.4
const SPAN := 9.0
# The wave runs out into the yard past its foot, slower and slower, and stands still this far out when the gate shuts.
# The stream before it ends there as well, and so does the wash of a ball that lies in its way.
const REACH := 48.0
# How deep the front takes hold of a ball, how hard, and up to what speed.
const WASH_M := 12.0
const WASH := 14.0
const WASH_MPS := 9.0
# Slower than this a ball lies still. A faster one is only washed along if this share of its way leads out already.
const LIES := 1.5
const LEADS_OUT := 0.8

var phase := 1
var lane := 0
var from_x := 0.0
var time := 0.0
var duration := STAYS
var idle := 0.0
# Seconds since the start or the last piece.
var dry := 0.0
var turns := 0
var misses := 0
var jammed := false
# This opening is a gift: all gates, but nothing has burst.
var given := false
var helped := false
var broken := false
var _pending := 0.0
var _delay := RESET
var _followed := false
var _asked := false
var _pause := 0.0
# Seconds since the last water stopped, endless before the first.
var _dry_for := INF
var _gift := false


func _init(gift := false) -> void:
	_gift = gift
	jammed = gift
	given = gift
	duration = GIFT_OPEN if gift else STAYS


func live() -> bool:
	return time >= COUNT and time < COUNT + duration


func just_shut(seconds: float) -> bool:
	return not live() and _dry_for < seconds


# The lamps count and the water has not come yet.
func counting() -> bool:
	return time > 0.0 and time < COUNT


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


# How long an ordinary opening lasts for this player.
func stays() -> float:
	return STAYS + MISS_STAYS * misses


func missed() -> void:
	misses = mini(misses + 1, MISSES)
	if not live() and not jammed:
		duration = maxf(duration, stays())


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
	given = _gift and _pending <= 0.0
	jammed = phase == 3 or _pending > 0.0 or _gift
	if jammed:
		lane = 0
	duration = _pending if _pending > 0.0 else GIFT_OPEN if _gift else JAM if jammed else stays()
	_pending = 0.0
	if _asked:
		_pause = ASKED_PAUSE
	_asked = false
	helped = false
	turns += 1


# The keeper can see an incoming roll before the fight banner. Count
# down to one second short of the lip, then let the clock run normally.
# A gift waits for its roll at every turn.
func approach(distance: float, across: float, velocity: Vector3) -> void:
	if (jammed and not _gift) or phase != 1 or (turns != 0 and not _gift) or time >= COUNT or velocity.z < 6.0 or distance < -22.0 or distance > 135.0:
		return
	var eta := maxf(0.0, distance / velocity.z)
	var aim := across + velocity.x * minf(eta, 2.0)
	if absf(aim) > 42.0:
		return
	# Up to the start of the count it may still be another gate, after that the lamps keep their word.
	if time <= FAR_OFF and not jammed:
		lane = nearest(aim)
		from_x = lane * PITCH
	time = clampf(COUNT + 1.0 - eta, maxf(FAR_OFF, time), COUNT)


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


static func nearest(across: float) -> int:
	return clampi(roundi(across / PITCH), -1, 1)


# Whether the next water goes to the gate before the ball instead of the one whose turn it is.
func _calls(across: float) -> bool:
	return phase == 1 or stuck() or (phase == 2 and misses >= MISSES_CALL) or (phase == 2 and absf(across) > AWAY_M)


func _next(across: float) -> int:
	if _calls(across):
		return nearest(across)
	return (-lane if lane != 0 else 1) if phase == 2 else 0


func advance(dt: float, across: float) -> void:
	var before := time
	idle += dt
	dry += dt
	_dry_for = 0.0 if live() else _dry_for + dt
	_pause = maxf(0.0, _pause - dt)
	time += dt * (ASKED_PACE if _asked and time >= 0.0 and time < COUNT else 1.0)
	if absf(time - COUNT) < 0.000001:
		time = COUNT
	if _pending > 0.0:
		_begin(lane, 0.0)
	# The last look at the ball before the first lamp. After it the lamps keep their word.
	if before <= 0.0 and time >= 0.0 and not jammed and not _followed and _calls(across):
		if absf(across - PITCH * lane) > 0.6 * PITCH and nearest(across) != lane:
			_begin(nearest(across), 1.0)
		_followed = true
	if stuck() and not jammed:
		duration = maxf(HELP_OPEN, duration)
	# Lamps that count keep their word: before the ball the help is a longer opening, elsewhere it waits for the dark.
	elif idle >= HELP - 0.000001 and not helped and (time < 0.0 and time >= HELP_DARK - _delay - 0.000001 or time >= 0.0 and time < COUNT and lane == (0 if jammed else nearest(across))):
		if time < 0.0:
			_begin(nearest(across), 0.0)
		helped = true
		duration = maxf(HELP_OPEN, duration)
		idle = 0.0
	if time >= COUNT + duration - 0.000001:
		_begin(_next(across), RESET)


# The water has the ball: whoever plays has seen what it does.
func carries() -> void:
	_gift = false


func lose_chunk() -> void:
	_gift = false
	phase += 1
	idle = 0.0
	dry = 0.0
	if phase == 3 and not broken:
		jam(JAM)
	_begin(1 if phase == 2 else 0, RESET)


# How far past its foot the front has come, so long after the gate opened.
static func past_m(open_s: float) -> float:
	var left := 1.0 - clampf(open_s / OPEN, 0.0, 1.0)
	return REACH * (1.0 - left * left)


static func front_mps(open_s: float) -> float:
	return 2.0 * REACH / OPEN * (1.0 - clampf(open_s / OPEN, 0.0, 1.0))


# What the front does to a ball `out` metres past the foot of the wave: it washes along one that lies still or rolls out
# already, never faster than the water. It neither slows nor turns one that rolls anywhere else, nor one that is steered.
static func washes(open_s: float, out: float, velocity: Vector3, held: Vector3) -> Vector3:
	var front := past_m(open_s)
	if open_s < 0.0 or out > front or out < front - WASH_M:
		return Vector3.ZERO
	var speed := Vector2(velocity.x, velocity.z).length()
	if speed > LIES and -velocity.z < speed * LEADS_OUT:
		return Vector3.ZERO
	if not held.is_zero_approx() and -held.z < held.length() * LEADS_OUT:
		return Vector3.ZERO
	return Vector3.FORWARD * (WASH if speed < minf(WASH_MPS, front_mps(open_s)) else 0.0)


static func skims(speed: float) -> bool:
	return speed >= SKIM


# `held` is the level way the player asks for, zero with no key held. One that lies still says by it where it wants to go.
static func takes(velocity: Vector3, held: Vector3) -> bool:
	var speed := Vector2(velocity.x, velocity.z).length()
	if speed < LIES:
		return not held.is_zero_approx() and held.z >= held.length() * COMES
	return velocity.z >= speed * COMES and (held.is_zero_approx() or held.z >= held.length() * STEERS_IN)


static func lift(distance: float, height: float, velocity: Vector3, gravity: float, top := RISE) -> Vector3:
	# Water supports the underside of the ball. Leaving the crest or
	# jumping above it gives control straight back to gravity.
	var u := clampf(1.0 - distance / RUN, 0.0, 1.0)
	var slope := 2.0 * top * u / RUN
	var rise := slope * velocity.z + 7.0 * (top * u * u - height)
	var up := gravity + 22.0 * (rise - velocity.y)
	return Vector3.UP * clampf(up, 0.0, 110.0)
