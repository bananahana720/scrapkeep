extends RefCounted
# Health does not mend by itself. A blow leaves part of what it took loose for a few seconds, and each hard hit at speed
# on the machine that dealt it, or on a heavy one, knocks a piece of it back on. The crowd pays nothing, unless nobody
# knows who dealt the blow. Waiting loses it. This only counts; RunState owns the health.

# How much of the health a blow took can be won back.
const SHARE := 0.7
# It stays whole this long, then slips away evenly until the window closes.
const STAYS_S := 1.5
const WINDOW_S := 6.0
# This many hits win all of it.
const HITS := 3
# A ram slows the ball, so a hit still counts as fast this long after the ball was.
const LINGER_S := 0.4

var loose := 0.0
var _piece := 0.0
var _slip := 0.0
var _wait := 0.0
var _fast_left := 0.0
var _dealer: WeakRef


## A blow by `dealer` took `health`. `scale` is for a harder run. A scratch does not shut the window of a bigger blow.
func took(health: float, scale := 1.0, dealer: Object = null) -> void:
	var fresh := health * SHARE * scale
	if fresh <= loose:
		return
	loose = fresh
	_piece = fresh / HITS
	_slip = fresh / (WINDOW_S - STAYS_S)
	_wait = STAYS_S
	_dealer = weakref(dealer) if dealer != null else null


func step(delta: float, fast: bool) -> void:
	_fast_left = LINGER_S if fast else maxf(0.0, _fast_left - delta)
	if loose <= 0.0:
		return
	var late := maxf(0.0, delta - _wait)
	_wait = maxf(0.0, _wait - delta)
	loose = maxf(0.0, loose - _slip * late)


## The health one hard hit on `struck` wins back: nothing from a slow ball, and nothing without a blow to answer.
func hit(struck: Object = null, heavy := false) -> float:
	if _fast_left <= 0.0 or not (heavy or _dealer == null or _dealer.get_ref() == struck):
		return 0.0
	var won := minf(loose, _piece)
	loose -= won
	return won


func forget() -> void:
	loose = 0.0
	_dealer = null
	_fast_left = 0.0
