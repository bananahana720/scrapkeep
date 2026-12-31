extends RefCounted

# What is dangerous in a horde: the leaders of its packs, the big ones. While it is on, one of them throws a small
# machine every few seconds to where the ball will be if it rolls on as it does. A ring shows the place for the whole
# flight. Speed is no armour against it: turn, brake or jump, or meet it at speed and it flies back to the one who threw it.

const EVERY_S := 3.2
# Each throws twice, and the second is aimed anew: who dodged once has to do it again.
const PAIR_S := 0.7
const FIRST_S := 1.5
# It calls and shows its sign so long before the first of the two.
const WIND_S := 0.6
# It flies as long as a warning of the park lasts, and no shorter than this: a ball at 16 m/s that begins to turn 0.6 s after
# the throw, with the way ahead still held, just gets out of the ring.
const FLIGHT_S := 1.6
const NEAR_M := 14.0
const FAR_M := 85.0
# Only one inside the picture throws: at most 53 degrees off the way the camera looks, as a dot product.
const IN_VIEW := 0.6
# Nobody could throw. It asks again soon, not a whole beat later.
const AGAIN_S := 0.25

## How many flew in this park, and how many moments passed in which a throw was due and nobody could.
var thrown := 0
var wanting := 0.0

var _left := FIRST_S
var _next: Node3D = null
# Apart from `_next`, because one that is gone reads as null.
var _called := false
var _second := false


## Told every step. `leaders` are the living leaders near. `winds` is (leader, seconds) as it begins to swing, `throw` is
## (leader, landing: Vector3, flight: float).
func step(delta: float, on: bool, ball: Vector3, velocity: Vector3, heading: Vector3, warn: float, leaders: Array[Node3D],
		throw: Callable, winds: Callable) -> void:
	var share := ChallengeDials.f("mobs.leader_throws")
	if not on or share <= 0.0:
		_left = FIRST_S
		_next = null
		_called = false
		_second = false
		return
	_left -= delta
	if not _called:
		if _left > WIND_S:
			return
		_next = _thrower(ball, heading, leaders)
		if _next == null:
			_left = WIND_S + AGAIN_S
			wanting += AGAIN_S
			return
		_called = true
		winds.call(_next, WIND_S)
	if _left > 0.0:
		return
	if not is_instance_valid(_next) or not _next in leaders:
		_next = null
		_called = false
		_second = false
		_left = WIND_S + AGAIN_S
		return
	thrown += 1
	var flight := maxf(warn, FLIGHT_S)
	throw.call(_next, ball + Vector3(velocity.x, 0.0, velocity.z) * flight, flight)
	_left = (EVERY_S - PAIR_S) / share if _second else PAIR_S
	_called = not _second
	_second = not _second


# The one most in the ball's way, so that the shot comes at the player and not from behind.
static func _thrower(ball: Vector3, heading: Vector3, leaders: Array[Node3D]) -> Node3D:
	var ahead := Vector3(heading.x, 0.0, heading.z).normalized()
	var best: Node3D = null
	var most := IN_VIEW
	for leader in leaders:
		var off := leader.global_position - ball
		off.y = 0.0
		var far := off.length()
		if far < NEAR_M or far > FAR_M:
			continue
		var share := off.dot(ahead) / far
		if share > most:
			most = share
			best = leader
	return best
