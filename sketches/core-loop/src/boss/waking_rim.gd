extends RefCounted

# The cut of the rim round every floor of the Waking. The floors build it and the last scene foretells by it
# where a ball rolls, so both read it here.

# The level deck ends this far out.
const BANK_IN := 30.0
# The rim is one curve, all of it in the picture: it rises gently, bends over like a wave and sends a fast
# ball back in with its speed. First a wide bend this far, then a tight one until it points inwards. It is
# low, because every metre a ball climbs costs it speed. Above the lip a slope leads up to the wall.
const BANK_BEND := 5.0
const BANK_TURN := deg_to_rad(40.0)
const BANK_CURL := 2.2
const BANK_LIP := deg_to_rad(165.0)
const BANK_STEPS := Vector2i(8, 16)

# A ball that is thrown out over the lip, as by a kick off the wall, is turned back in before the outer edge.
# One steady push does it, the same on its way out and on its way back, so it comes back with the speed it had.
# It adds to what the ball has. It writes nothing, and it leaves a ball alone that lies up there or rolls in the rim.
const EDGE := 35.9
const FROM := 31.0
const LEAST_ROOM := 0.6

# A ball that comes back from the curl with less than this share of the speed it brought is pushed on inwards until it
# has it, over this many seconds at the least. A ball that just gets round spends its speed on the height and drops.
const GIVES_BACK := 0.7
const GIVES_FOR := 0.3
# And never harder than this, in m/s per second.
const HARDEST := 40.0
# Where the middle of a ball is when it touches the curl or is over it, and how far in the rim's part ends.
const CURL_FAR := BANK_IN + (BANK_BEND - 1.0) * sin(BANK_TURN) - 0.1
const CURL_UP := BANK_BEND - (BANK_BEND - 1.0) * cos(BANK_TURN)
const HOME := BANK_IN - 6.0
const TURNS := 0.5

# The push begins this high above the deck, over the lip.
var above := lip_height() + 0.8
# The most speed it went out with, and the push that turns it.
var _owed := 0.0
var _push := 0.0
# What the last push gives, in metres a second. The speed this rule is told does not hold it yet.
var _sent := 0.0
# The most speed the ball came into the rim with, whether it was in the curl, whether it is on its way back, and the push.
var _brought := 0.0
var _curled := false
var _back := false
var _gives := 0.0
# For the test's planted fault.
var softer := 1.0


static func lip_height() -> float:
	return BANK_BEND - (BANK_BEND - BANK_CURL) * cos(BANK_TURN) - BANK_CURL * cos(BANK_LIP)


# The push on a ball this far from the middle, this high above the deck and with this speed.
func lead_back(flat: Vector3, height: float, velocity: Vector3, delta: float) -> Vector3:
	var far := flat.length()
	if height < above or far < FROM:
		let_go()
		return Vector3.ZERO
	var out := flat / far
	var leaving := velocity.dot(out) - _sent
	_sent = 0.0
	if leaving > 0.0:
		_owed = maxf(_owed, leaving)
		_push = maxf(_push, leaving * leaving * 0.5 / maxf(EDGE - far, LEAST_ROOM))
	if _push == 0.0:
		return Vector3.ZERO
	# On its way back it gets what it had on its way out, and not more.
	var push := clampf((_owed + leaving) / delta, 0.0, _push)
	if push == 0.0:
		return Vector3.ZERO
	_sent = push * delta
	# What it takes to go round the hall that far out comes on top.
	var round := (velocity - out * velocity.dot(out)) * Vector3(1, 0, 1)
	return -out * (push + round.length_squared() / far)


func let_go() -> void:
	_owed = 0.0
	_push = 0.0
	_sent = 0.0


# The push on a ball that comes back slow from the curl: straight inwards, so its speed along the rim stays. It only adds,
# never to more than its share, and never while the pilot holds against it.
func give_back(flat: Vector3, height: float, velocity: Vector3, held: bool, delta: float) -> Vector3:
	var far := flat.length()
	var leaving := velocity.dot(flat) / maxf(far, 0.01)
	if far < HOME or (_back and leaving > TURNS):
		forget()
	if leaving > 0.0 and far > BANK_IN:
		_brought = maxf(_brought, velocity.length())
	_curled = _curled or (_brought > 0.0 and far > CURL_FAR and height > CURL_UP)
	if not _curled or leaving > -TURNS:
		return Vector3.ZERO
	_back = true
	var lacks := GIVES_BACK * _brought - velocity.length()
	if held or lacks <= 0.0:
		return Vector3.ZERO
	_gives = minf(maxf(_gives, lacks / (GIVES_FOR * softer)), HARDEST / softer)
	return -flat / far * minf(_gives, lacks / delta)


func forget() -> void:
	_brought = 0.0
	_curled = false
	_back = false
	_gives = 0.0
