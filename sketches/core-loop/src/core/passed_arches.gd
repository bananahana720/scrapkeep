extends RefCounted

# The way out of a park over open sky, for a ball that got behind its arches without a card. There is only the deck's far
# edge there. So a ball that last rolled behind their line leaves the park as soon as it touches the net, with the card of
# the arch nearest to where it left the deck, and does not sink through the ropes. One that last rolled before the line, or
# not at all since the arches stand, is the net's to throw back, and so is one that sailed or hung on a hook since: its
# player steers and is not lost.

const NET_CATCH := "net_catch"
# The net has stopped the fall when the ball sinks no faster than this.
const HELD_MPS := 1.0
# Behind the arches a ball is on its way out from the first speed on, and no longer once it has been slower than the second
# for DOUBT_S on the deck, or rolls back.
const LEAVES_MPS := 3.0
const LINGERS_MPS := 1.0
const DOUBT_S := 1.0
# So far below the place where it last rolled a ball falls, however slowly it went over the edge.
const FALLS_M := 3.0

# The ball is on its way over the edge and will leave the park there, so nothing needs to lead it to an arch.
var leaving := false
var _rolled := Vector3.INF
var _caught := false
var _doubt_s := 0.0


func note(fact: String) -> void:
	if fact == NET_CATCH:
		_caught = true


# The arch whose card the ball leaves with now, or -1. `offers` are the arches as they stand, `own_flight` says that a sail or a
# hook carries the ball. No deck lies under `net_y`. It is said once for each catch.
func step(delta: float, ball: Vector3, velocity: Vector3, grounded: bool, own_flight: bool, offers: Array, net_y := -INF) -> int:
	if offers.is_empty():
		_caught = false
		leaving = false
		return -1
	if grounded:
		# A deep fall touches the ground under the net, and may lie there while the net picks a deck. That is no deck.
		if not _caught and ball.y > net_y:
			_rolled = ball
	elif own_flight:
		_rolled = Vector3.INF
	var facing: Vector3 = offers[0]["facing"]
	var goes_with_card: bool = _rolled.is_finite() and (_rolled - offers[0]["at"]).dot(facing) >= 0.0
	_watch(delta, velocity.dot(facing), grounded, goes_with_card, goes_with_card and ball.y < _rolled.y - FALLS_M)
	if not _caught:
		return -1
	if not goes_with_card:
		_caught = velocity.y < -HELD_MPS
		return -1
	_caught = false
	var side := facing.cross(Vector3.UP)
	var nearest := 0
	for i in offers.size():
		if absf((offers[i]["at"] - _rolled).dot(side)) < absf((offers[nearest]["at"] - _rolled).dot(side)):
			nearest = i
	return nearest


# In the air nothing changes for a ball that rolled off behind the arches: it falls, and the net gives it its card.
func _watch(delta: float, out_mps: float, grounded: bool, goes_with_card: bool, falls: bool) -> void:
	if not goes_with_card:
		leaving = false
	elif not leaving:
		leaving = out_mps > LEAVES_MPS or falls
		_doubt_s = 0.0
	elif grounded:
		_doubt_s = _doubt_s + delta if out_mps < LINGERS_MPS else 0.0
		leaving = _doubt_s < DOUBT_S
