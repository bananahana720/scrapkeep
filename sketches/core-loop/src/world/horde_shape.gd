extends RefCounted

# The shape of one horde: it rises by a pack at a time, lets up before its peak, and the peak comes as two packs at once.
# It counts machines and metres and knows no time: a player who clears faster, or rolls on, meets the peak sooner.
enum Part { RISE, LET_UP, PEAK }

const RISE_PACKS := 2
# The second pack comes when so few of the first are left near the ball, so that the crowd grows.
const RISE_LEFT := 4
# The let-up ends when so few are left: there is hardly a target any more.
const FEW := 3
# It ends as well when the ball has rolled on so far. Whoever leaves the last ones alive meets the peak on the way.
const ROLLS_ON_M := 150.0
const PEAK_PACKS := 2

# A camp's crew that comes first may be smaller than this. It is no pack of the rise: the whole one follows it.
const WHOLE := 5

var part := Part.RISE
var _packs := 0
var _rolled := 0.0
# So many packs of the peak have not set out yet.
var _owed := 0


## So many machines of this horde set out together.
func sent(machines: int) -> void:
	_rolled = 0.0
	if part == Part.PEAK:
		_owed = maxi(0, _owed - 1)
	elif machines >= WHOLE:
		_packs += 1
		if _packs >= RISE_PACKS:
			part = Part.LET_UP


## The ball rolled so far in this step.
func rolls(metres: float) -> void:
	_rolled += metres


## The peak comes now. The park's table says so when it comes to its own, and the music with it.
func drop() -> void:
	if part != Part.PEAK:
		part = Part.PEAK
		_owed = PEAK_PACKS


## Packs of the peak are still to set out. In a park too full for both, one comes first and the other as soon as it can.
func peak_waits() -> bool:
	return _owed > 0


## No whole pack has set out yet.
func waits_for_first() -> bool:
	return _packs == 0


## For so many packs the park should have room, so that those of the peak can come together.
func room_for() -> int:
	return maxi(1, PEAK_PACKS if part == Part.LET_UP else _owed)


## How many packs may set out now. `near` machines of packs are left round the ball, `coming` are on their way and the park
## has room for `fit` packs.
func wanted(near: int, coming: int, fit: int) -> int:
	if part != Part.PEAK:
		if coming > 0:
			return 0
		var on := _rolled >= ROLLS_ON_M
		if part == Part.RISE:
			return int(on or near <= RISE_LEFT)
		if not on and near > FEW:
			return 0
		drop()
	return mini(_owed, fit) if _owed > 0 else 1
