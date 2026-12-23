extends RefCounted

# The last scene of the Waking, as one clock that starts when the ball meets the bolt.
# It wins the fight at the end and asks nothing of the player: the ball rolls on throughout.
# The knock at its end, one long blow and one short, belongs to ctx.deep_beat. This clock
# only asks for it and lets the bolts hop when it lands.

const WIND := [0.45, 0.85, 1.2, 1.48, 1.7, 1.86]
const STRIKE := 2.05
const LOOSE := 2.6
const PICK := 3.5
const PLACE := 5.1
# Three seconds in which nothing at all happens. Then the scene asks for the knock.
const KNOCK := PLACE + 3.0
# How long it waits for the next blow. If none comes, the bolts lie still and the scene goes on.
const PATIENCE := 3.0
const GAP := 0.698
# The bolts lie still again before anybody says a word.
const REST := 1.2
const LINE_TIME := 2.6
# The blow, the hop and the line are for the eyes. Each waits until it is in the picture,
# but never longer than this: whoever looks away on purpose is not kept.
const HELD := 4.0
const HELD_IN_ALL := 8.0
# How long the machine takes to its place. It strikes standing, never on the way.
const GLIDE := 1.5
const LONG_BEAT := 0.6
const SHORT_BEAT := 0.3

var clock := 0.0
# The beat it waits with right now, and for how long already.
var waiting := ""
var waited := 0.0
var _held := {}
var _held_in_all := 0.0
var _long_at := INF
var _short_at := INF
var _done_at := INF


func running() -> bool:
	return clock > 0.0


# What must be in the picture before the clock goes on past now: "strike", "pick", "knock", "speak" or "".
func needs(delta: float) -> String:
	for gate: Array in [["strike", STRIKE - 0.12], ["pick", PICK], ["knock", KNOCK], ["speak", _done_at + REST]]:
		if clock < gate[1] and gate[1] <= clock + delta:
			return gate[0]
	return ""


# Whether it can still step aside and stand again before its patience for the blow runs out.
func time_to_step() -> bool:
	return waited + GLIDE < HELD - 0.1


# Each beat once, in order, whatever the clock rate.
func tick(delta: float, in_picture := true) -> Array[String]:
	var gate := needs(delta)
	if gate != "" and not in_picture and _held.get(gate, 0.0) < HELD and _held_in_all < HELD_IN_ALL:
		_held[gate] = _held.get(gate, 0.0) + delta
		_held_in_all += delta
		waiting = gate
		waited = _held[gate]
		return []
	waiting = ""
	waited = 0.0
	var from := clock
	clock += delta
	if not is_finite(_done_at) and clock > (_long_at if is_finite(_long_at) else KNOCK) + PATIENCE:
		_done_at = clock
	var speak := _done_at + REST
	var out: Array[String] = []
	for at: float in WIND:
		if from < at and at <= clock:
			out.append("wind")
	for beat: Array in [["strike", STRIKE], ["place", PLACE], ["knock", KNOCK], ["speak", speak], ["over", speak + LINE_TIME]]:
		if from < beat[1] and beat[1] <= clock:
			out.append(beat[0])
	return out


# True from the end of the silence until the short blow has landed.
func waits() -> bool:
	return clock >= KNOCK and not is_finite(_done_at)


# The knock from below landed: 1 the long blow, 2 the short one. Anything before
# the silence is over is not ours. A pause cuts a knock off and it comes again from its
# long blow, so the long one may land twice until the short one has.
func blow(which: int) -> bool:
	if not waits():
		return false
	if which == 1:
		_long_at = clock
	elif is_finite(_long_at):
		_short_at = clock
		_done_at = clock
	else:
		return false
	return true


# True from the first blow on. The eye opens for it.
func since_knock() -> float:
	return clock - _long_at if is_finite(_long_at) else -1.0


# How hard the ram is drawn back, 0..1, and 1 just before the strike.
static func drawn(t: float) -> float:
	return smoothstep(0.3, STRIKE - 0.12, t) if t < STRIKE - 0.07 else 0.0


# Height of the floor's bolts: a high hop on the long blow, a low one on the short.
func hop() -> float:
	return 2.2 * _arch((clock - _long_at) / LONG_BEAT) + 0.9 * _arch((clock - _short_at) / SHORT_BEAT)


static func _arch(u: float) -> float:
	return 4.0 * u * (1.0 - u) if u > 0.0 and u < 1.0 else 0.0
