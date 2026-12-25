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
# Here the music goes, and the place it moves aside to is chosen for the time until then.
const HUSH := 5.1
# Then nothing at all happens until the scene asks for the knock. It lands about seven seconds after the hit.
const KNOCK := 6.6
# How long it waits for the next blow. If none comes, the bolts lie still and the scene goes on.
const PATIENCE := 1.5
const GAP := 0.698
# The bolts lie still again before anybody says a word.
const REST := 0.4
const LINE_TIME := 2.0
# The last word has been said this long after the hit, whatever the scene has waited for. The hall lets
# everybody go then, or when the small bolt is back and has been seen there: less than eleven seconds after
# the way out has opened.
const LAST := 10.2
# Nobody is taken on before this, so whoever is thrown out through the way out by the last blow itself
# still sees and hears what it did.
const SEEN := 3.0
# The hop is for the eyes. It waits until it is in the picture, but never longer than this:
# whoever looks away on purpose is not kept.
const HELD := 0.3
# The knock shakes the small bolt out of the machine's brow. It waits until the machine has been in the
# picture this long, but goes by itself this long after the hit: a ball rolls back slowly from the rim.
const LOOKED := 0.3
const SPRING_BY := 8.0
# From then on: it lies there, is picked up, and is back in its place.
const LOOSE := 0.5
const PICK := 1.1
const PLACE := 2.5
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
# When the small bolt springs out at the latest, and when it did.
var spring_by := SPRING_BY
var _looked := 0.0
var _sprung_at := INF
var _placed_at := INF


func running() -> bool:
	return clock > 0.0


# Its last word has been said, and the machine has its bolt back.
func over() -> bool:
	return _spent >= maxf(_said_at + LINE_TIME, _placed_at + REST)


# Seconds since the small bolt sprang out, below 0 before.
func bolt() -> float:
	return clock - _sprung_at if is_finite(_sprung_at) else -1.0


# What the blow did has been seen, so whoever has left may go.
func seen() -> bool:
	return _spent >= SEEN


# What must be in the picture before the clock goes on past now: "knock" or "".
func needs(delta: float) -> String:
	return "knock" if clock < knock_at() and knock_at() <= clock + delta else ""


# When the scene asks for the knock, on its own clock.
func knock_at() -> float:
	return KNOCK


# Each beat once, in order, whatever the clock rate. `machine_seen`: whether the machine is in the picture.
func tick(delta: float, in_picture := true, machine_seen := true) -> Array[String]:
	waiting = ""
	var was_over := over()
	_spent += delta
	_looked = _looked + delta if machine_seen else 0.0
	var gate := needs(delta)
	if gate != "" and not in_picture and _held.get(gate, 0.0) < HELD:
		_held[gate] = _held.get(gate, 0.0) + delta
		waiting = gate
		return []
	var from := clock
	clock += delta
	if not is_finite(_done_at) and clock > (_long_at if is_finite(_long_at) else knock_at()) + PATIENCE:
		_done_at = clock
	var out: Array[String] = []
	for beat: Array in [["win", WIN], ["go", GO], ["hush", HUSH], ["knock", knock_at()]]:
		if from < beat[1] and beat[1] <= clock:
			out.append(beat[0])
	if not is_finite(_sprung_at) and (_spent >= spring_by or is_finite(_done_at) and _looked >= LOOKED):
		_sprung_at = clock
	# The line has its full time, whatever came before it took.
	if not is_finite(_said_at) and (clock >= _done_at + REST or _spent >= LAST - LINE_TIME):
		_said_at = _spent
		out.append("speak")
	if not is_finite(_placed_at) and bolt() >= PLACE:
		_placed_at = _spent
		out.append("place")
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
