extends RefCounted

# Why a try at the drum of the Dam's Warden came to nothing, in one word per try, for the sign the player sees.
# It only watches: neither the water nor the ball ever waits for it.

const Count := preload("res://src/combat/dam_count.gd")
# No water yet, no water any more, under the 10 m/s the water carries, and beside, under or over the wave.
const EARLY := "early"
const LATE := "late"
const SLOW := "slow"
const OFF := "off"
# This long after the gate closed the player came for the wave that is gone. After that they are early for the next.
const JUST_SHUT := 1.6
# So far up the dry ramp nobody is only waiting any more.
const DEEP := 0.5
const COMES_UP := 4.0
# So long before standing water, pressing on, is a try.
const TRIED := 0.6
const PRESSES := 0.3
const BESIDE := 3.0
# One try gets one word, and a blow that counted gets none.
const REST := 2.5

var why := ""
# Goes up with every word, so that the same one twice is two.
var told := 0
var _rest := 0.0
var _rode := false
var _slow := 0.0
var _wide := 0.0


# `rel` is the ball from the foot of the water, `held` the level way the player asks for.
func watch(dt: float, rel: Vector3, velocity: Vector3, held: Vector3, count: Count, riding: bool) -> void:
	_rest = maxf(0.0, _rest - dt)
	if riding:
		_rode = true
		_slow = 0.0
		_wide = 0.0
		return
	if _rode:
		_rode = false
		tell(OFF)
	var beside := 0.0 if count.jammed else absf(rel.x) - Count.SPAN - BESIDE
	var on_ramp := beside <= 0.0 and rel.z > 0.0 and rel.z < Count.RUN
	if on_ramp and count.live():
		if held.z > PRESSES:
			if Count.skims(Vector2(velocity.x, velocity.z).length()):
				_wide += dt
			else:
				_slow += dt
		return
	if _slow + _wide >= TRIED:
		tell(SLOW if _slow >= _wide else OFF)
	_slow = 0.0
	_wide = 0.0
	if on_ramp and rel.z > Count.RUN * DEEP and velocity.z > COMES_UP:
		tell(when(count))


# A blow at the drum, or one that just missed it, that no water carried.
func went_for_it(count: Count) -> void:
	tell(OFF if count.live() else when(count))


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
	_rode = false
	_slow = 0.0
	_wide = 0.0
	_rest = REST
