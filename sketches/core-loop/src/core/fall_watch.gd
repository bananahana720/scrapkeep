extends RefCounted

# What is seen and heard while a park has lost the ball. From the moment nothing leads it back the wind rises. When it
# is to be set back the picture closes first, the ball goes back in the dark, and the picture opens again.
# Whoever sets the ball back asks `lost()` on every tick on which it is lost, and calls `went_back()` once it has moved it.
# A ball that is no longer lost before the picture is dark stays where it is, and the picture opens.
# Within AGAIN_S of the last time a ball goes back at once and nothing is shown. A picture that broke off closing goes on
# with it instead, while that keeps the whole of it within MOST_S.
# All times are real ones, which no slow motion stretches.

# The ball is back where it stood. `shown` says whether its landing is to be seen and heard.
signal back(shown: bool)
signal forgotten

const DARK_S := 0.15
const HOLD_S := 0.06
const LIGHT_S := 0.25
const AGAIN_S := 2.0
const MOST_S := 0.5
const WIND_UP_S := 0.8
const WIND_OUT_S := 0.3
const EPS := 0.0001

# Both from 0 to 1.
var dark := 0.0
var wind := 0.0
var _closing := false
var _asked := false
var _broke_off := false
var _shown_s := 0.0
var _hold_s := 0.0
var _since_s := AGAIN_S
var _wind_to := 0.0


func step(delta: float, time_scale := 1.0) -> void:
	delta /= maxf(time_scale, 0.05)
	_since_s += delta
	_shown_s = _shown_s + delta if dark > 0.0 else 0.0
	if _closing and not _asked:
		_closing = false
		_broke_off = true
		_since_s = 0.0
	_asked = false
	if _closing:
		dark = minf(dark + delta / DARK_S, 1.0)
	elif _hold_s > EPS:
		_hold_s -= delta
	else:
		dark = maxf(dark - delta / LIGHT_S, 0.0)
	wind = move_toward(wind, _wind_to, delta / (WIND_UP_S if _wind_to > wind else WIND_OUT_S))
	_wind_to = 0.0


# How far gone the ball is on this tick, 0 while something leads it back and 1 when it is lost.
func gone(share: float) -> void:
	_wind_to = clampf(share, 0.0, 1.0)


# True on the tick on which the ball is to go back.
func lost() -> bool:
	_asked = true
	if not _closing and _since_s < AGAIN_S and not _goes_on():
		return true
	_closing = true
	return dark >= 1.0 - EPS


# False for AGAIN_S after a picture that broke off or a ball that went back: lost() would send the ball back in plain
# light then. A ball that only lies held has the time to wait for the dark.
func may_close() -> bool:
	return _closing or _since_s >= AGAIN_S or _goes_on()


func _goes_on() -> bool:
	return _broke_off and dark > 0.0 and _shown_s + (1.0 - dark) * DARK_S + HOLD_S + LIGHT_S <= MOST_S


func went_back() -> void:
	var shown := _closing or _since_s >= AGAIN_S
	if shown:
		dark = 1.0
		_hold_s = HOLD_S
	_closing = false
	_broke_off = false
	_since_s = 0.0
	back.emit(shown)


# The ball was set down where the picture must stay open, as in a boss's arena: only the landing is seen and heard.
func set_down() -> void:
	back.emit(true)


# The ball is somewhere else now, or its run is over: the picture opens, and the next fall is the first one.
func forget() -> void:
	_closing = false
	_broke_off = false
	_hold_s = 0.0
	_wind_to = 0.0
	_since_s = AGAIN_S
	forgotten.emit()
