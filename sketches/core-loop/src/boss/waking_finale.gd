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
const KNOCK := 6.6
# How long it waits for the next blow. If none comes, the bolts lie still and the scene goes on.
const PATIENCE := 1.5
const GAP := 0.698
# The bolts lie still again before anybody says a word.
const REST := 0.4
const LINE_TIME := 2.0
# The hall lets everybody go by itself this long after the hit, less than ten seconds after the way out
# has opened, whatever the scene has waited for.
const LAST := 10.2
# Nobody is taken on before this, so whoever is thrown out through the way out by the last blow itself
# still sees and hears what it did.
const SEEN := 3.0
# The hop is for the eyes. It waits until it is in the picture, but never longer than this:
# whoever looks away on purpose is not kept.
const HELD := 0.3
# The bolt springs out when the ball has come back far enough for the machine to be in the picture. A slow ball
# takes longer over that. This wait is taken out of the silence before the knock, so the scene is no longer for it.
const HELD_PICK := 1.0
const LONG_BEAT := 0.6
const SHORT_BEAT := 0.3

var clock := 0.0
# The same with every wait counted in.
var _spent := 0.0
var _said_at := INF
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
	return _spent >= _said_at + LINE_TIME


# What the blow did has been seen, so whoever has left may go.
func seen() -> bool:
	return _spent >= SEEN


# What must be in the picture before the clock goes on past now: "pick", "knock" or "".
func needs(delta: float) -> String:
	if clock < SPRING and SPRING <= clock + delta:
		return "pick"
	return "knock" if clock < knock_at() and knock_at() <= clock + delta else ""


# When the scene asks for the knock, on its own clock.
func knock_at() -> float:
	return KNOCK - minf(_held.get("pick", 0.0), HELD_PICK)


# Each beat once, in order, whatever the clock rate.
func tick(delta: float, in_picture := true) -> Array[String]:
	waiting = ""
	var was_over := over()
	_spent += delta
	var gate := needs(delta)
	if gate != "" and not in_picture and _held.get(gate, 0.0) < (HELD_PICK if gate == "pick" else HELD):
		_held[gate] = _held.get(gate, 0.0) + delta
		waiting = gate
		return []
	var from := clock
	clock += delta
	if not is_finite(_done_at) and clock > (_long_at if is_finite(_long_at) else knock_at()) + PATIENCE:
		_done_at = clock
	var out: Array[String] = []
	for beat: Array in [["win", WIN], ["go", GO], ["place", PLACE], ["knock", knock_at()]]:
		if from < beat[1] and beat[1] <= clock:
			out.append(beat[0])
	# The line has its full time, whatever came before it took.
	if not is_finite(_said_at) and (clock >= _done_at + REST or _spent >= LAST - LINE_TIME):
		_said_at = _spent
		out.append("speak")
	if over() and not was_over:
		out.append("over")
	return out


# True from the end of the silence until the short blow has landed.
func waits() -> bool:
	return clock >= knock_at() and not is_finite(_done_at)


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
