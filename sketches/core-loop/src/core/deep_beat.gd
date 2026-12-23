extends RefCounted

# The double beat from below: one long blow, one short, always GAP_S apart. The first warns, the
# second frees, and for LOOSE_S after it whatever is stuck is loose.
#
# Everything that sounds, hops or comes loose listens here and keeps no clock of its own:
#   falls   as soon as it is certain, a moment ahead; `beat.first_s` and `beat.second_s` say how
#           many real seconds are left until each blow, `beat.at` where the first one lies in the music
#   struck  on the tick of each blow, 1 and then 2
#   dropped the beat ends early, its blows or its free second do not come; whoever booked something
#           ahead or opened something for it takes it back
#   is_loose()  true for the free second after the second blow
#   freed   something let go in that second and says where; whoever lets go calls let_go()
# Anyone may let it fall with fall(). It takes the next beat of the music by itself, and it says no
# while another one falls or its free second runs. `beat.strength` is how loud both blows are, 1 for a
# whole one. A weaker beat frees as much as a whole one.
signal falls(beat: Dictionary)
signal struck(blow: int, beat: Dictionary)
signal dropped(beat: Dictionary)
signal freed(place: String, at: Vector3)

# Two beats of the band at 172, three eighths of the fight's 129.
const GAP_S := 120.0 / 172.0
const LEAD_S := 0.12
const LOOSE_S := 1.0

# (lead_s) -> {"in_s", "at"}: the next beat of the music at least lead_s away. The sound service sets it.
var next_beat := Callable()
# A scene outside the stages holds this while it runs. Without it no beat falls there.
var in_scene := false

var _beat := {}
var _blow := 0
var _left_s := 0.0
var _loose_s := 0.0
var _held := {}


func fall(place := "", at := Vector3.INF, strength := 1.0) -> bool:
	if falling() or is_loose():
		return false
	var grid := upcoming()
	_blow = 1
	_left_s = float(grid["in_s"])
	_beat = {"place": place, "from": at, "first_s": _left_s, "second_s": _left_s + GAP_S, "at": int(grid["at"]), "strength": strength}
	falls.emit(_beat)
	return true


# When the first blow would come if it were asked for now.
func upcoming() -> Dictionary:
	return next_beat.call(LEAD_S) if next_beat.is_valid() else {"in_s": LEAD_S, "at": -1}


# Whatever comes loose because of the beat says so here, once, where the player would see it.
func let_go(place: String, at: Vector3) -> void:
	freed.emit(place, at)


func falling() -> bool:
	return _blow > 0


func is_loose() -> bool:
	return _loose_s > 0.0


# The blows keep the music's time, which no slow motion stretches. The free second belongs to the
# ball and stretches with it.
func step(delta: float, time_scale := 1.0) -> void:
	_loose_s = maxf(_loose_s - delta, 0.0)
	if _blow == 0:
		return
	_left_s -= delta / maxf(time_scale, 0.01)
	while _blow > 0 and _left_s <= 0.0:
		var blow := _blow
		_blow = 2 if blow == 1 else 0
		if blow == 1:
			_left_s += GAP_S
		else:
			_loose_s = LOOSE_S
		struck.emit(blow, _beat)


func drop() -> void:
	_held = {}
	_end_early()


# The music plays on while the game is paused, so blows not yet struck would lie elsewhere in it
# afterwards. The beat is dropped, and falls anew, from its first blow, when the game goes on.
func hold() -> void:
	if falling():
		_held = _beat
		_end_early()


func go_on() -> void:
	if _held.is_empty():
		return
	var held := _held
	_held = {}
	fall(held["place"], held["from"], held["strength"])


func _end_early() -> void:
	if not falling() and not is_loose():
		return
	var beat := _beat
	_blow = 0
	_loose_s = 0.0
	_beat = {}
	dropped.emit(beat)
