extends RefCounted

# The way out of a park over open sky, for a ball that got behind its arches without a card. There is only the deck's far
# edge there. So a ball that last rolled behind their line leaves the park as soon as it touches the net, with the card of
# the arch nearest to where it left the deck, and does not sink through the ropes. One that last rolled before the line, or
# not at all since the arches stand, is the net's to throw back, and so is one that sailed or hung on a hook since: its
# player steers and is not lost.

const NET_CATCH := "net_catch"
# The net has stopped the fall when the ball sinks no faster than this.
const HELD_MPS := 1.0

var _rolled := Vector3.INF
var _caught := false


func note(fact: String) -> void:
	if fact == NET_CATCH:
		_caught = true


# The arch whose card the ball leaves with now, or -1. `offers` are the arches as they stand, `own_flight` says that a sail or a
# hook carries the ball. It is said once for each catch.
func step(ball: Vector3, velocity: Vector3, grounded: bool, own_flight: bool, offers: Array) -> int:
	if offers.is_empty():
		_caught = false
		return -1
	if grounded:
		# A deep fall touches the ground under the net before it is stopped. That is no deck.
		if not _caught:
			_rolled = ball
	elif own_flight:
		_rolled = Vector3.INF
	if not _caught:
		return -1
	var facing: Vector3 = offers[0]["facing"]
	if not _rolled.is_finite() or (_rolled - offers[0]["at"]).dot(facing) < 0.0:
		_caught = velocity.y < -HELD_MPS
		return -1
	_caught = false
	var side := facing.cross(Vector3.UP)
	var nearest := 0
	for i in offers.size():
		if absf((offers[i]["at"] - _rolled).dot(side)) < absf((offers[nearest]["at"] - _rolled).dot(side)):
			nearest = i
	return nearest
