extends RefCounted

# How bright the lamps of this run still are: 1 until the Mind falls, a notch less from then on, because nobody keeps
# time any more. Whatever shows a lamp reads share() or listens to `changed`, and keeps no number of its own.
#
# owe() is said as soon as the notch is certain, sink() when it is seen. A run saved in between is continued dark.
signal changed(share: float)

const FULL := 1.0

var _share := FULL
var _kept := FULL
var _rate := 0.0


# What every lamp is multiplied with now.
func share() -> float:
	return _share


# What a run that is saved now comes back with.
func kept() -> float:
	return _kept


# A run begins, or is continued with what it had kept.
func begin(kept_share := FULL) -> void:
	_kept = clampf(kept_share, 0.0, FULL)
	_rate = 0.0
	_show(_kept)


func owe(to: float) -> void:
	_kept = clampf(to, 0.0, _kept)


# Every lamp goes down to what is owed, within `seconds`. Asking again changes nothing.
func sink(seconds: float) -> void:
	if _rate > 0.0 or is_equal_approx(_share, _kept):
		return
	_rate = (_share - _kept) / maxf(seconds, 0.001)


func step(delta: float) -> void:
	if _rate <= 0.0:
		return
	var to := maxf(_kept, _share - _rate * delta)
	if is_equal_approx(to, _kept):
		to = _kept
		_rate = 0.0
	_show(to)


func _show(to: float) -> void:
	if to == _share:
		return
	_share = to
	changed.emit(_share)
