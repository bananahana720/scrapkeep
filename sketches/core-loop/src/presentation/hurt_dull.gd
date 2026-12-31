extends RefCounted
## Being hurt is heard in the whole mix (mix_rows.gd HURT_DULL): for a moment the music and every effect that is no warning
## and no blow of the ball go dull, and after a bad hurt those effects step back further.
## Its filters are off the rest of the time, so they cost nothing and nothing can stay closed.

const MixRows := preload("res://src/presentation/mix_rows.gd")

const PLACES := ["Music", "StingerMusic", "Ambient", MixRows.OTHERS_BUS]
const MARK := "HurtDull"
const OPEN_HZ := 20000.0

# Bus name to [low-pass, level].
var _effects := {}
var _dull_age := INF
var _bad_age := INF
var _since := INF
var _last_was_bad := false
var _on := false


# The buses must exist. A second call finds what the first one made.
func setup() -> void:
	_effects.clear()
	for place: String in PLACES:
		var bus := AudioServer.get_bus_index(place)
		if bus < 0:
			continue
		var mine := _marked(bus)
		if mine.is_empty():
			var low := AudioEffectLowPassFilter.new()
			low.resonance = sqrt(0.5)
			for effect: AudioEffect in [low, AudioEffectAmplify.new()]:
				effect.resource_name = MARK
				AudioServer.add_bus_effect(bus, effect)
			mine = _marked(bus)
		_effects[place] = mine.map(func(i: int) -> AudioEffect: return AudioServer.get_bus_effect(bus, i))
	_on = true
	stop()


## A hurt. `closing`: it also brings health to low, whose own moment closes the music, so this one goes dull no second time.
func start(bad: bool, closing := false) -> void:
	if bad:
		_bad_age = 0.0
	if not closing and (_since >= float(MixRows.HURT_DULL["gap_s"]) or (bad and not _last_was_bad)):
		_dull_age = 0.0
		_since = 0.0
		_last_was_bad = bad
	_apply()


# Every frame, in real time.
func step(delta: float) -> void:
	_since += delta
	if not _on:
		return
	_dull_age += delta
	_bad_age += delta
	_apply()


## Everything is open at once: the scene, the run or the play has ended.
func stop() -> void:
	_dull_age = INF
	_bad_age = INF
	_since = INF
	_apply()


# 1 from the hurt on, for hold_s, then down to 0 over back_s.
static func _share(age: float) -> float:
	return clampf(1.0 - (age - float(MixRows.HURT_DULL["hold_s"])) / float(MixRows.HURT_DULL["back_s"]), 0.0, 1.0)


func _apply() -> void:
	var dull := _share(_dull_age)
	var bad := _share(_bad_age)
	var on := dull > 0.0 or bad > 0.0
	if not on and not _on:
		return
	_on = on
	for place: String in _effects:
		var low: AudioEffectLowPassFilter = _effects[place][0]
		var level: AudioEffectAmplify = _effects[place][1]
		low.cutoff_hz = OPEN_HZ * pow(float(MixRows.HURT_DULL["hz"]) / OPEN_HZ, dull)
		level.volume_db = float(MixRows.HURT_DULL["db"]) * dull + (float(MixRows.HURT_DULL["bad_db"]) * bad if place == MixRows.OTHERS_BUS else 0.0)
		var bus := AudioServer.get_bus_index(place)
		for i: int in _marked(bus):
			AudioServer.set_bus_effect_enabled(bus, i, on)


# By the mark, not the place: a recorder puts its tap in front.
static func _marked(bus: int) -> Array:
	return range(AudioServer.get_bus_effect_count(bus)).filter(func(i: int) -> bool: return AudioServer.get_bus_effect(bus, i).resource_name == MARK)


## Bus name to {hz, db, on}, as the buses have it.
func snapshot() -> Dictionary:
	var out := {}
	for place: String in _effects:
		var bus := AudioServer.get_bus_index(place)
		out[place] = {"hz": _effects[place][0].cutoff_hz, "db": _effects[place][1].volume_db,
			"on": _marked(bus).any(func(i: int) -> bool: return AudioServer.is_bus_effect_enabled(bus, i))}
	return out
