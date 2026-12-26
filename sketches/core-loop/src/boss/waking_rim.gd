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
# however smooth the bend is. The rim gives that back along the ball's own way, once, on one pass out and in: what the
# bend took in a step, less the climb, and no more than it brought in. What a boost, a blow or the player's own
# steering changes is theirs: then the pass is over.
const CARRIES_FROM := 8.0
const PASS_S := 1.2
# So far in from the bend the ball must have been before the next pass. Who rides round in it dips out of it a little.
const CLEAR := 3.5
# The way of the ball's middle in the tight bend turns this sharply, in metres. What a step takes beyond that turn and
# a little grip is a blow.
const TURNS_IN := BANK_CURL - 1.0
const GRIP_TAKES := 0.08
const SHARPEST := 1.2
# How much of its way the stick must point along, or the player wants the ball elsewhere.
const ALONG := 0.5
# More speed than this in one step comes from a boost.
const BOOST_GIVES := 1.5

# The push begins this high above the deck, over the lip.
var above := lip_height() + 0.8
# The most speed it went out with, and the push that turns it.
var _owed := 0.0
var _push := 0.0
# What the last push gives, in metres a second. The speed this rule is told does not hold it yet.
var _sent := 0.0
# The pass: how long it still lasts, below zero once it is over until the ball is out of the rim. What the ball brought
# in and what it had in the last step, each as half the square of its speed and of the speed its height would give it.
var _pass_s := 0.0
var _brought := 0.0
var _had := 0.0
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


# The push on a ball that rolls through the bend for the first time since it came in, for what the last steps of the bend
# took. `wish` is where the player steers it, level, or nothing.
func carry(flat: Vector3, height: float, velocity: Vector3, wish: Vector3, gravity: float, delta: float) -> Vector3:
	if flat.length() < BANK_IN:
		_gave = 0.0
		_pass_s = 0.0 if _pass_s == 0.0 or flat.length() < BANK_IN - CLEAR else -1.0
		return Vector3.ZERO
	var speed := velocity.length() + _gave
	if _pass_s < 0.0 or height > above or speed < CARRIES_FROM:
		end_pass()
		return Vector3.ZERO
	var now := speed * speed * 0.5 + gravity * height
	if _pass_s == 0.0:
		_pass_s = PASS_S
		_brought = now
		_had = now
		return Vector3.ZERO
	_pass_s -= delta
	var took := sqrt(maxf(0.0, 2.0 * (_had - gravity * height))) - speed
	var turn := minf(speed * delta / TURNS_IN, SHARPEST)
	if _pass_s <= 0.0 or took < -BOOST_GIVES or took > speed * (1.0 / cos(turn) - 1.0 + GRIP_TAKES):
		end_pass()
		return Vector3.ZERO
	_gave = 0.0
	if _wants_elsewhere(velocity, wish):
		_brought = minf(_brought, now)
	var short := sqrt(maxf(0.0, 2.0 * (_brought - gravity * height))) - speed
	_had = maxf(now, _brought) if short > 0.0 else now
	if short <= 0.0:
		return Vector3.ZERO
	_gave = short
	return velocity.normalized() * short / delta


# Nothing more is given back until the ball has been out of the rim.
func end_pass() -> void:
	_pass_s = -1.0
	_gave = 0.0


# Where the bend stands steep the ball goes up or over, and no stick points along that.
func _wants_elsewhere(velocity: Vector3, wish: Vector3) -> bool:
	var level := velocity * Vector3(1, 0, 1)
	if wish == Vector3.ZERO or level.length() < velocity.length() * ALONG:
		return false
	return wish.normalized().dot(level.normalized()) < ALONG
