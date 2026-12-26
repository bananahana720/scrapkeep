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
# Coarser than this, a ball jolts from face to face in the tight bend and loses its speed there.
const BANK_STEPS := Vector2i(16, 32)

# A ball that is thrown out over the lip, as by a kick off the wall, is turned back in before the outer edge.
# One steady push does it, the same on its way out and on its way back, so it comes back with the speed it had.
# It adds to what the ball has. It writes nothing, and it leaves a ball alone that lies or rolls in the rim. On the edge it holds.
const EDGE := 35.0
const FROM := 31.0
const LEAST_ROOM := 0.6

# The bend turns a fast ball by many degrees in one step of the engine, and grip and steps eat up to half its speed,
# however smooth the bend is. The rim gives that back along the ball's own way: what it brought in, less the climb,
# and never more. What cannot be given back, as against a machine in the way, is forgotten after this long.
const CARRIES_FROM := 8.0
const FORGETS_S := 0.5

# The push begins this high above the deck, over the lip.
var above := lip_height() + 0.8
# The most speed it went out with, and the push that turns it.
var _owed := 0.0
var _push := 0.0
# What the last push gives, in metres a second. The speed this rule is told does not hold it yet.
var _sent := 0.0
# Half the square of the speed the ball has in the bend, and of the speed its height would give it.
var _brought := 0.0
var _gave := 0.0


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


# The push on a ball in the bend that has less speed than it brought in and the climb leaves it.
func carry(flat: Vector3, height: float, velocity: Vector3, gravity: float, delta: float) -> Vector3:
	var speed := velocity.length()
	if flat.length() < BANK_IN or height > above or speed < CARRIES_FROM:
		put_down()
		return Vector3.ZERO
	speed += _gave
	_brought = maxf(_brought, speed * speed * 0.5 + gravity * height)
	var short := sqrt(maxf(0.0, 2.0 * (_brought - gravity * height))) - speed
	if short <= 0.0:
		_gave = 0.0
		return Vector3.ZERO
	_brought -= short * speed * minf(1.0, delta / FORGETS_S)
	_gave = short
	return velocity.normalized() * short / delta


func put_down() -> void:
	_brought = 0.0
	_gave = 0.0
