extends RefCounted

# Which thing of a park the goal lamp shows before the Warden. One at a time, and it stays until it is done or gone, the
# player begins another, or has clearly left it behind. Rolling past it is none of these: a fast ball overshoots and turns.
# Then the next one is chosen, or the lamp goes to the Warden for the rest of the stay: it changes from the park to him
# once and never back. It knows nothing of the world: `look()` is told ten times a second where the ball is and what is on offer.
#
# The limits are one row (world/lock_rows.gd):
#   take_m, leave_m    how near along the road the next thing must be, and how far off a thing once near is given up.
#                      The first thing of a stay may be any distance away.
#   ahead_m, pass_m    how much nearer to the Warden a thing must lie than the ball to be taken, and how much
#                      farther from him it must lie to count as passed.
#   near_m, pass_s     a ball this close has not passed it, and a pass must last this long. The time in which the ball
#                      rolls back towards it does not count.
#   on_m, on_s         a ball that rolls on, away from it, for this long has left it, from this much farther on. While the
#                      player steers back, or the ball rests or comes back by road, it has not: a fast one needs three seconds and 80 m to turn.
#   begun_m, begun_s   another thing the ball is this near to, and that the player has begun, takes the lamp after this
#                      long, unless the ball is as near to the one shown.
#   aside_m            how much longer the way to the Warden may become.
#   roll_mps           above this speed the next thing must lie before the ball, not behind it.
#   turn_cost          how much farther a thing across the ball's way counts, as a share of its distance.
#   warden_m           a ball this near to the Warden ends it, whatever is still open.
#   warden_clear_m     a thing this near to him is not shown at all.
#   most, passes       things shown in one stay, and how many passed in a row leave the lamp to the Warden for good.

const LOOK_S := 0.1
# The road back may first lead away from the thing. So a ball that has come back this far by road is on its way to it, and
# a stick pressed against the roll by more than this share turns it.
const BACK_M := 16.0
const AGAINST := 0.5

var _row := {}
var _held := {}
var _came := false
var _off_s := 0.0
var _on_s := 0.0
# How near to the Warden, by road, the ball has come since it is `on_m` past the thing held.
var _least_left := INF
var _other_s := 0.0
# How much farther behind the ball the held thing may lie: more than none only for a prize left from before.
var _behind_m := 0.0
var _shown := 0
var _passed := 0
var _gone := {}
var _over := false
var _met := false
var _wait_s := 0.0


func _init(row: Dictionary) -> void:
	_row = row


# True when it is time to look again. The same at every tick rate.
func due(delta: float) -> bool:
	_wait_s += delta
	if _wait_s + 0.000001 < LOOK_S:
		return false
	_wait_s = maxf(0.0, _wait_s - LOOK_S)
	return true


# What the lamp shows: the offer as it was given, or {} for the Warden.
func leading() -> Dictionary:
	return _held


# Whether the lamp has shown this thing in this stay and gone on.
func has_left(key: String) -> bool:
	return _gone.has(key)


# The lamp is the Warden's for the rest of the stay.
func is_over() -> bool:
	return _over


# Whether the ball has been near the Warden in this stay, now included. That ends it.
func meet(warden_m: float) -> bool:
	if warden_m < _row.warden_m:
		_met = true
		_over = true
		if not _held.is_empty():
			_let_go()
	return _met


# `ball`: at, velocity, steers (the way the stick presses it), left (metres along the road to the Warden), warden_m (as the crow flies), fight.
# `waits`: another leads for now, so nothing new is chosen. `behind_rock`, where given, says of an offer that the way to it is far
# longer than it looks: that one is not chosen. It is asked only in the moment of choosing.
# Each offer: key, at, road (metres from the ball), left, warden_m, `spent` when only its prize is left, `begun` when
# the player has started on it, and whatever else its owner wants back.
func look(ball: Dictionary, offers: Array) -> void:
	if _over:
		return
	if meet(ball.warden_m):
		return
	if ball.fight:
		return
	if not _held.is_empty():
		_follow(ball, offers)
	if _held.is_empty() and not ball.get("waits", false):
		if _shown < int(_row.most) and _passed < int(_row.passes):
			_take(ball, offers)
		_over = _held.is_empty()


func _follow(ball: Dictionary, offers: Array) -> void:
	var now := offers.filter(func(offer): return offer.key == _held.key)
	if now.is_empty():
		_passed = 0
		_let_go()
		return
	_held = now[0]
	_came = _came or _held.road <= _row.take_m
	var behind: bool = _held.left > ball.left + _row.pass_m + _behind_m and _flat(_held.at - ball.at).length() > _row.near_m
	var strayed: bool = _came and _held.road > _row.leave_m
	if not behind and not strayed:
		_off_s = 0.0
	elif not _rolls_to(ball, _held):
		_off_s += LOOK_S
	_least_left = ball.left if _held.left <= ball.left + _row.on_m + _behind_m else minf(_least_left, ball.left)
	var rolls_on: bool = _held.left > ball.left + _row.on_m + _behind_m and ball.left < _least_left + BACK_M and _rolls_from(ball, _held)
	_on_s = _on_s + LOOK_S if rolls_on else 0.0
	if _off_s + 0.000001 >= _row.pass_s or _on_s + 0.000001 >= _row.on_s:
		_passed += 1
		_let_go()
		return
	var other := _begun_elsewhere(offers)
	_other_s = _other_s + LOOK_S if not other.is_empty() else 0.0
	if _other_s + 0.000001 >= _row.begun_s:
		var _was_gone := _gone.erase(other.key)
		_hold(other)


# The nearest thing the player has begun while the one shown lies untouched and far. A prize is fetched first.
func _begun_elsewhere(offers: Array) -> Dictionary:
	var best := {}
	if _held.get("spent", false) or _held.road <= _row.begun_m:
		return best
	for offer: Dictionary in offers:
		if offer.key != _held.key and offer.get("begun", false) and offer.road <= _row.begun_m \
				and offer.warden_m >= _row.warden_clear_m and (best.is_empty() or offer.road < best.road):
			best = offer
	return best


func _rolls_to(ball: Dictionary, offer: Dictionary) -> bool:
	var roll := _flat(ball.velocity)
	return roll.length() >= _row.roll_mps and roll.dot(_flat(offer.at - ball.at)) > 0.0


func _rolls_from(ball: Dictionary, offer: Dictionary) -> bool:
	var roll := _flat(ball.velocity)
	var way := _flat(offer.at - ball.at)
	var stick := _flat(ball.steers).normalized()
	return roll.length() >= _row.roll_mps and roll.dot(way) < 0.0 and stick.dot(way) <= 0.0 and stick.dot(roll.normalized()) > -AGAINST


func _let_go() -> void:
	_gone[_held.key] = true
	_held = {}


func _take(ball: Dictionary, offers: Array) -> void:
	var costs := []
	for i in offers.size():
		var cost := _cost(ball, offers[i])
		if is_finite(cost):
			costs.append([cost, i])
	costs.sort()
	var behind_rock: Callable = ball.get("behind_rock", Callable())
	for row: Array in costs:
		var offer: Dictionary = offers[row[1]]
		if not behind_rock.is_valid() or not behind_rock.call(offer):
			_hold(offer)
			_shown += 1
			return


func _hold(offer: Dictionary) -> void:
	_held = offer
	_came = false
	_off_s = 0.0
	_on_s = 0.0
	_least_left = INF
	_other_s = 0.0
	_behind_m = 0.0


# The lamp stays with this one, though it was not chosen here: the prize of what led before. It does not count.
func stay_with(offer: Dictionary) -> void:
	if not _met:
		_over = false
		_hold(offer)
		_came = true


# The run was closed with this prize won and not taken: wherever the ball starts, the lamp leads there first. It is
# given up like any other thing once the ball was near, or once it has rolled on towards the Warden by `take_m`.
func fetch(offer: Dictionary, left: float) -> void:
	stay_with(offer)
	_came = false
	_behind_m = maxf(0.0, offer.left - left) + _row.take_m


# INF for a thing the lamp may not show now.
func _cost(ball: Dictionary, offer: Dictionary) -> float:
	if _gone.has(offer.key) or offer.get("spent", false) or not is_finite(offer.road) or not is_finite(offer.left):
		return INF
	if offer.left > ball.left - _row.ahead_m or offer.road >= ball.left or offer.warden_m < _row.warden_clear_m:
		return INF
	if offer.road + offer.left - ball.left > _row.aside_m:
		return INF
	var first := _gone.is_empty()
	if not first and offer.road > _row.take_m:
		return INF
	var roll := _flat(ball.velocity)
	if roll.length() < _row.roll_mps:
		return offer.road
	var ahead := roll.normalized().dot(_flat(offer.at - ball.at).normalized())
	if not first and ahead < 0.0:
		return INF
	return offer.road * (1.0 + _row.turn_cost * (1.0 - ahead) * 0.5)


static func _flat(way: Vector3) -> Vector3:
	return Vector3(way.x, 0.0, way.z)
