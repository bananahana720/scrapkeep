extends RefCounted

# Why a try at the drum of the Dam's Warden came to nothing, in one word per try, for the sign the player sees.
# It only watches: neither the water nor the ball ever waits for it.

const Count := preload("res://src/combat/dam_count.gd")
# No water yet, no water any more, under the 10 m/s the water carries, not on the wave, off it again before the drum,
# carried up but past the drum, and waiting between the drum and the gates while the water runs.
const EARLY := "early"
const LATE := "late"
const SLOW := "slow"
const OFF := "off"
const STAY := "stay"
const PAST := "past"
const SIDE := "side"
# This long after the gate closed the player came for the wave that is gone. After that they are early for the next.
const JUST_SHUT := 1.6
const COMES_UP := 4.0
# So long before standing water, pressing on, is a try.
const TRIED := 0.6
# Who comes out behind the drum has gone all the way: then less is enough, for the gate may open when they are half way up.
const WENT_THROUGH := 0.25
const PRESSES := 0.3
const BESIDE := 3.0
# So far to either side of the middle a ball that comes up is on its way to the drum, whichever gate has the water.
const GATES := 33.0
# So long behind the drum with the water running, and not on the way out, nobody has understood where to come from.
const LINGERS := 1.2
const GOES_OUT := -4.0
const YARD := 45.0
# A ball that only just crossed over the drum still counts for the side it came from.
const CROSSED := 0.5
# One try gets one word, and a blow that counted gets none.
const REST := 2.5

var why := ""
# Goes up with every word, so that the same one twice is two.
var told := 0
var _rest := 0.0
var _rode := false
var _slow := 0.0
var _wide := 0.0
var _behind := 0.0
var _is_behind := false
var _crossed := 0.0


# `rel` is the ball from the foot of the water, `held` the level way the player asks for,
# `wide` how far to either side the water takes a ball.
func watch(dt: float, rel: Vector3, velocity: Vector3, held: Vector3, count: Count, wide: float, riding: bool) -> void:
	_rest = maxf(0.0, _rest - dt)
	var behind := rel.z > Count.RUN and absf(rel.x) <= YARD
	_crossed = _crossed + dt if behind != _is_behind else 0.0
	if _crossed >= CROSSED:
		_is_behind = behind
		_crossed = 0.0
	# The next water is there: what was said about the time no longer holds.
	if count.live() and (why == EARLY or why == LATE):
		why = ""
	if riding:
		# Being carried is a try of its own, whatever was said on the way to it.
		if not _rode:
			_rest = 0.0
			why = ""
		_rode = true
		_slow = 0.0
		_wide = 0.0
		return
	if _rode:
		_rode = false
		if rel.z > Count.RUN:
			tell(PAST)
		elif velocity.z > 0.0:
			tell(STAY)
	_wait_behind(dt, velocity, count)
	var coming := rel.z > 0.0 and rel.z < Count.RUN
	var on_ramp := coming and absf(rel.x) <= wide + BESIDE
	var before_gates := coming and absf(rel.x + count.lane * Count.PITCH) <= GATES
	if count.live() and (on_ramp or before_gates):
		if held.z > PRESSES:
			# Up the ground beside the water, or over it.
			if absf(rel.x) > wide or rel.y > Count.RISE:
				# Right beside the water every push at it counts, farther off only the way up.
				if velocity.z > (COMES_UP if on_ramp else maxf(COMES_UP, absf(velocity.x))):
					_wide += dt
			elif not Count.skims(Vector2(velocity.x, velocity.z).length()):
				_slow += dt
		return
	if _slow + _wide >= (WENT_THROUGH if rel.z >= Count.RUN else TRIED):
		tell(SLOW if _slow >= _wide else OFF)
	_slow = 0.0
	_wide = 0.0
	# Before that the water may still come in time and take it along.
	if on_ramp and rel.z > Count.TAKES_TO and velocity.z > maxf(COMES_UP, absf(velocity.x)) and held.z > PRESSES:
		tell(when(count))


# Once for every opening.
func _wait_behind(dt: float, velocity: Vector3, count: Count) -> void:
	if not count.live():
		_behind = 0.0
	elif _behind < LINGERS:
		_behind = _behind + dt if _is_behind and velocity.z > GOES_OUT else 0.0
		if _behind >= LINGERS:
			if _rest > 0.0:
				_behind -= dt
			else:
				tell(SIDE)


# A blow at the drum, or one that just missed it, that no water carried. The end of a ride is told by watch.
func went_for_it(count: Count) -> void:
	if _rode:
		return
	if count.live():
		tell(SIDE if _is_behind else OFF)
	else:
		tell(when(count))


static func when(count: Count) -> String:
	return LATE if count.just_shut(JUST_SHUT) else EARLY


func tell(reason: String) -> void:
	if _rest > 0.0:
		return
	_rest = REST
	why = reason
	told += 1


# A piece is off: whatever that try looked like, it was none that missed.
func hit() -> void:
	why = ""
	_rode = false
	_slow = 0.0
	_wide = 0.0
	_rest = REST
