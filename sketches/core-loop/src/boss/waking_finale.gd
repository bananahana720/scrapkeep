extends RefCounted

# The end of the Waking, as one clock that starts in the tick in which the ball meets the bolt.
# The blow and the win come first. The quiet scene after them asks nothing of the player: the ball
# rolls on throughout, and whoever wants to leave does.
# The knock near its end, one long blow and one short, belongs to ctx.deep_beat. This clock
# only asks for it and lets the bolts hop when it lands.

# The bar stands empty this long before the word of the win comes.
const WIN := 0.4
# The machine stands still where it was stilled, then moves aside to free ground.
const GO := 0.9
const GLIDE := 1.5
# The small bolt springs out of its brow, lies there, is picked up and put back.
const SPRING := 2.6
const LOOSE := 3.1
const PICK := 3.7
const PLACE := 5.1
# Then nothing at all happens until the scene asks for the knock. It lands about seven seconds after the hit.
const KNOCK := 6.85
# How long it waits for the next blow. If none comes, the bolts lie still and the scene goes on.
const PATIENCE := 1.5
const GAP := 0.698
# The bolts lie still again before anybody says a word.
const REST := 1.2
const LINE_TIME := 2.6
# The hop and the line are for the eyes. Each waits until it is in the picture,
# but never longer than this: whoever looks away on purpose is not kept.
const HELD := 1.0
const LONG_BEAT := 0.6
const SHORT_BEAT := 0.3

var clock := 0.0
# The beat it waits with right now.
var waiting := ""
var _held := {}
var _long_at := INF
var _short_at := INF
var _done_at := INF


func running() -> bool:
	return clock > 0.0


# Its last word has been said.
func over() -> bool:
	return clock >= _done_at + REST + LINE_TIME


# What must be in the picture before the clock goes on past now: "knock", "speak" or "".
func needs(delta: float) -> String:
	for gate: Array in [["knock", KNOCK], ["speak", _done_at + REST]]:
		if clock < gate[1] and gate[1] <= clock + delta:
			return gate[0]
	return ""


# Each beat once, in order, whatever the clock rate.
func tick(delta: float, in_picture := true) -> Array[String]:
	waiting = ""
	var gate := needs(delta)
	if gate != "" and not in_picture and _held.get(gate, 0.0) < HELD:
		_held[gate] = _held.get(gate, 0.0) + delta
		waiting = gate
		return []
	var from := clock
	clock += delta
	if not is_finite(_done_at) and clock > (_long_at if is_finite(_long_at) else KNOCK) + PATIENCE:
		_done_at = clock
	var speak := _done_at + REST
	var out: Array[String] = []
	for beat: Array in [["win", WIN], ["go", GO], ["place", PLACE], ["knock", KNOCK], ["speak", speak], ["over", speak + LINE_TIME]]:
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


# Height of the floor's bolts: a high hop on the long blow, a low one on the short.
func hop() -> float:
	return 2.2 * _arch((clock - _long_at) / LONG_BEAT) + 0.9 * _arch((clock - _short_at) / SHORT_BEAT)


static func _arch(u: float) -> float:
	return 4.0 * u * (1.0 - u) if u > 0.0 and u < 1.0 else 0.0
