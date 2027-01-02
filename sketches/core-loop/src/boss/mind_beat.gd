extends RefCounted

# The count the Mind fights by. One count is half a bar of the track that is playing, so a cycle of eight counts is
# four bars. It keeps its own time when no music is heard and leans on the heard bar when there is one.

const CYCLE := 8
const TRACK_BPM := [150.0, 160.0, 170.0]
const BEATS_PER_COUNT := 2.0
const LEAN := 0.08
const LEAN_GAIN := 2.0
const DEAF_SECONDS := 0.25
const WAIT_COUNTS := 2.5
const SKIPPED := 1

var seconds := 0.8
var position := 0.0
var running := false

var _waiting := 0.0
var _heard := -1.0
var _heard_still := 0.0
var _wrapped := false
var _skip := false
var _held := 0.0


# Use the phase's own tempo until a bar is heard.
func tempo(phase: int) -> void:
	seconds = BEATS_PER_COUNT * 60.0 / float(TRACK_BPM[clampi(phase, 1, TRACK_BPM.size()) - 1])


# `bar` is {"bar": seconds in a bar, "at": seconds into it}, or empty when nothing is heard.
func hear(bar: Dictionary, delta: float) -> void:
	var before := _heard
	_wrapped = false
	if bar.is_empty() or float(bar["bar"]) <= 0.0:
		_heard = -1.0
		return
	var now := 2.0 * float(bar["at"]) / float(bar["bar"])
	_heard_still = _heard_still + delta if is_equal_approx(now, before) else 0.0
	if _heard_still >= DEAF_SECONDS:
		_heard = -1.0
		return
	_heard = now
	_wrapped = before >= 0.0 and now < before
	seconds = float(bar["bar"]) * 0.5


# The next cycle begins on the next bar line, or after a short wait when no bar is heard.
func arm() -> void:
	running = false
	position = 0.0
	_skip = false
	_held = 0.0
	_waiting = WAIT_COUNTS * seconds


# What is `warn` seconds off by the count comes no sooner than this, however far the clock leans on the music.
static func soonest(warn: float) -> float:
	return warn / (1.0 + LEAN)


func stop() -> void:
	running = false
	_waiting = INF


# Miss one count of the next wind-up. The two counts a mark is shown for are never the ones missed.
func drop() -> void:
	_skip = true


func dropping() -> bool:
	return _skip


# The hand sticks where it is for some counts.
func hold(counts: float) -> void:
	_held = maxf(_held, counts)


# Something broke the clock: it stands at `at` with its hand down for some counts, then runs on.
func jam(at: int, counts: float) -> void:
	running = true
	position = at
	_skip = false
	_held = counts


func release() -> void:
	_held = 0.0


func held() -> bool:
	return _held > 0.0


# The counts passed this tick, in order.
func step(delta: float) -> Array[int]:
	var out: Array[int] = []
	if not running:
		_waiting -= delta
		if (_wrapped and _heard >= 0.0) or _waiting <= 0.0:
			running = true
			position = _heard if _wrapped else 0.0
			out.append(0)
		return out
	var rate := 1.0
	if _heard >= 0.0:
		rate += clampf(wrapf(_heard - position, -0.5, 0.5) * LEAN_GAIN, -LEAN, LEAN)
	var gone := delta / seconds * rate
	if _held > 0.0:
		var stuck := minf(_held, gone)
		_held -= stuck
		gone -= stuck
	var was := floori(position)
	position += gone
	for count in range(was + 1, floori(position) + 1):
		out.append(count % CYCLE)
		if count % CYCLE == SKIPPED and _skip:
			_skip = false
			position += 1.0
			out.append(SKIPPED + 1)
	position = fposmod(position, CYCLE)
	return out


# How far through the cycle's wind-up or open spell the clock is, for the drawing.
func count() -> int:
	return floori(position) if running else -1


func within() -> float:
	return position - floorf(position)
