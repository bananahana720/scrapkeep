extends RefCounted

# One clock for the gate, the clunks, the moving winch and the pilot.
const COUNT := 3.0
const OPEN := 3.0
const RESET := 0.5
const HELP := 20.0
const JAM := 12.0
const PITCH := 22.0
const SKIM := 16.0
const RUN := 34.0
const RUN_UP := 18.0
const RISE := 10.0
const RUNOUT_RISE := 4.8
const SPAN := 14.0

# The three ways to the drum, one a piece, in metres from the Warden's home. `crest` is where the water
# throws the ball, `across` moves it with the gate. The first runs up to the gate, the second along the
# dam's foot out of the gate that opened, the third up the river at a drum that swings from rail end to rail end.
const WAYS := [
	{"crest": Vector3(0, RISE, -12), "along": false},
	{"crest": Vector3(0, RISE, -32), "along": true},
	{"crest": Vector3(0, RUNOUT_RISE, -42), "along": false},
]
# How far past the middle a ride along the dam's foot ends, and one whole swing of the loose drum.
const PAST := 8.0
const SWING := 22.0
const SWING_TIME := 8.4
const SWING_REST := 2.0
# Longest the open gate waits for a ball that is already on its way up to it.
const HOLD := 4.0
# The one place where the gate wave hurts: where it breaks, at the foot of the ride, in the lane whose lamps count.
# In the ride's frame. Everywhere else the wave is a hill to ride.
const WAVE_AT := 5.0
const WAVE_WIDE := 10.0
const WAVE_DEEP := 9.0
const WAVE_HIGH := 2.0

var phase := 1
var lane := 0
var time := 0.0
var duration := OPEN
var idle := 0.0
var turns := 0
var jammed := false
var helped := false
var broken := false
# Nobody has met the clock yet: it opens gates for no one, and an incoming ball may set it.
var alone := true
var _from := Vector3.ZERO
var _pending := 0.0


func live() -> bool:
	return time >= COUNT and time < COUNT + duration


func lamps() -> int:
	return clampi(3 - floori(time + 0.000001), 0, 3)


# The direction the ball must come from: the way this ride runs, flat, one long.
func way() -> Vector3:
	return Vector3(-lane, 0, 0) if WAYS[phase - 1].along and lane != 0 else Vector3.BACK


func crest() -> Vector3:
	var at: Vector3 = WAYS[phase - 1].crest
	at.x = -PAST * lane if WAYS[phase - 1].along else PITCH * lane
	return at


# A point in the ride's own frame: x to its side, z along it, from its foot.
func ride_frame(from_home: Vector3) -> Vector3:
	var ahead := way()
	var rel := from_home - crest() + ahead * RUN
	return Vector3(rel.x * ahead.z - rel.z * ahead.x, from_home.y, rel.dot(ahead))


# Where the winch has hauled the drum: on its way from the last ride to this one, then swinging once loose.
func drum() -> Vector3:
	var at := _from.lerp(crest(), smoothstep(-RESET, 0.7, time))
	if phase == 3 and time > 0.0:
		at.x += swing(time)
	return at


# The loose drum runs along the rail and rests at each end while its cable takes up the slack.
static func swing(t: float) -> float:
	var half := SWING_TIME * 0.5
	var leg := fposmod(t + half * 0.5, SWING_TIME)
	var side := 1.0 if leg < half else -1.0
	return SWING * side * lerpf(-1.0, 1.0, smoothstep(0.0, half - SWING_REST, fposmod(leg, half)))


func jam(seconds: float) -> void:
	if seconds > 0.0:
		broken = true
		_pending = maxf(_pending, seconds)


func _begin(next: int, delay: float) -> void:
	_from = drum()
	lane = next
	time = -delay
	jammed = phase == 3 or _pending > 0.0
	if jammed and not WAYS[phase - 1].along:
		lane = 0
	duration = (_pending if _pending > 0.0 else JAM) if jammed else OPEN
	_pending = 0.0
	helped = false
	turns += 1


# The keeper can see an incoming roll before the fight banner. Count
# down to one second short of the lip, then let the clock run normally.
func approach(distance: float, across: float, velocity: Vector3) -> void:
	if not alone or jammed or phase != 1 or velocity.z < 6.0 or distance < -22.0 or distance > 135.0:
		return
	var eta := maxf(0.0, distance / velocity.z)
	var aim := across + velocity.x * minf(eta, 2.0)
	if absf(aim) > 42.0:
		return
	var gate := clampi(roundi(aim / PITCH), -1, 1)
	if time >= COUNT:
		if gate == lane and eta < HOLD:
			duration = maxf(duration, time - COUNT + eta + 1.0)
		return
	if gate != lane:
		lane = gate
		_from = crest()
	time = clampf(COUNT + 1.0 - eta, maxf(0.01, time), COUNT)


# Before the fight the gates keep opening by the clock, one after the other.
func run_alone(dt: float) -> void:
	time += dt
	if time >= COUNT + duration - 0.000001:
		_begin([0, 1, 0, -1][(turns + 1) % 4], RESET)


func meet() -> void:
	if alone:
		alone = false
		idle = 0.0


func advance(dt: float, across: float) -> void:
	idle += dt
	time += dt
	if absf(time - COUNT) < 0.000001:
		time = COUNT
	if _pending > 0.0:
		_begin(lane, 0.0)
	if idle >= HELP - 0.000001 and not helped and not live():
		var near := clampi(roundi(across / PITCH), -1, 1)
		if WAYS[phase - 1].along and near == 0:
			near = 1 if across >= 0.0 else -1
		_begin(near, 0.0)
		helped = true
		duration = maxf(6.0, duration)
		idle = 0.0
	elif time >= COUNT + duration - 0.000001:
		_begin((-lane if lane != 0 else 1) if phase == 2 else 0, RESET)


func lose_chunk() -> void:
	# Haul from where the drum hung, not from the next ride's own spot.
	var hung := drum()
	phase += 1
	idle = 0.0
	if phase == 3 and not broken:
		jam(JAM)
	_begin(1 if phase == 2 else 0, RESET)
	_from = hung


static func skims(speed: float) -> bool:
	return speed >= SKIM


static func lift(distance: float, height: float, velocity: Vector3, gravity: float, top := RISE) -> Vector3:
	# Water supports the underside of the ball. Leaving the crest or
	# jumping above it gives control straight back to gravity.
	var u := clampf(1.0 - distance / RUN, 0.0, 1.0)
	var slope := 2.0 * top * u / RUN
	var rise := slope * velocity.z + 7.0 * (top * u * u - height)
	var up := gravity + 22.0 * (rise - velocity.y)
	return Vector3.UP * clampf(up, 0.0, 110.0)
