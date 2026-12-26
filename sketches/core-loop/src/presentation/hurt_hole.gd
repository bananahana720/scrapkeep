extends RefCounted

# A bad hurt is told by what goes missing: for a moment everything beside it is dull and low (mix_rows.gd FIGHT_MIXES,
# `hurt_hole`). The small effects only go dull here: the hurt's own room lowers them (MAKE_ROOM). The hurt, what the ball
# strikes, every warning and the stingers, on which a warning can wait for its beat, are on other buses and stay whole.
const MixRows := preload("res://src/presentation/mix_rows.gd")
const MusicDsp := preload("res://src/presentation/music_dsp.gd")

const FILTER := "hurt_dull"
const LEVEL := "hurt_low"
# Up here the filter changes nothing that is heard. It stays on, for switching it on mid-play would click.
const OPEN_HZ := 20500.0

var _filters: Array[AudioEffectLowPassFilter] = []
var _levels: Array[AudioEffectAmplify] = []
# By level: the key of its `_row` that says how far it goes down.
var _depths: Array[String] = []
var _row := {}
var _age := INF


static func buses() -> Array:
	return ["Music", "Ambient", MixRows.REST_BUS, MixRows.LANES["shots"]["bus"]]


func setup() -> void:
	_filters.clear()
	_levels.clear()
	_depths.clear()
	for name: String in buses():
		var bus := AudioServer.get_bus_index(name)
		if bus < 0:
			continue
		var filter: AudioEffectLowPassFilter = _effect(bus, FILTER, func(): return AudioEffectLowPassFilter.new())
		filter.resonance = 0.707
		_filters.append(filter)
		_levels.append(_effect(bus, LEVEL, func(): return AudioEffectAmplify.new()))
		_depths.append("rest_db" if name == MixRows.REST_BUS else "db")
	reset()


static func _effect(bus: int, name: String, make: Callable) -> AudioEffect:
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i).resource_name == name:
			return AudioServer.get_bus_effect(bus, i)
	var made: AudioEffect = make.call()
	made.resource_name = name
	AudioServer.add_bus_effect(bus, made)
	return made


## Opens at once, with the hurt's first sample. False within `gap_s` of the last one, so hurts in a row cannot pump.
func open(row: Dictionary) -> bool:
	if row.is_empty() or _filters.is_empty() or not is_inf(_age):
		return false
	_row = row
	_age = 0.0
	_set_share(1.0)
	return true


## Every frame, in real time, also while the game stands still.
func step(delta: float) -> void:
	if is_inf(_age):
		return
	_age += delta
	_set_share(clampf(1.0 - (_age - float(_row["hold_s"])) / float(_row["back_s"]), 0.0, 1.0))
	if _age >= maxf(float(_row["gap_s"]), float(_row["hold_s"]) + float(_row["back_s"])):
		_age = INF


## The way back begins now: the run ended, the game stands still, or the ball is somewhere else. It is never cut short, for
## a filter that jumps open clicks.
func close() -> void:
	_age = maxf(_age, float(_row.get("hold_s", 0.0)))


## Everything is whole again at once. Only where nothing sounds: it clicks.
func reset() -> void:
	_age = INF
	_set_share(0.0)


func _set_share(share: float) -> void:
	for filter in _filters:
		filter.cutoff_hz = MusicDsp.playable_hz(OPEN_HZ * pow(float(_row.get("hz", OPEN_HZ)) / OPEN_HZ, share))
	for i in _levels.size():
		_levels[i].volume_db = float(_row.get(_depths[i], 0.0)) * share


## Per bus: where the filter is and how far the level is down.
func snapshot() -> Array:
	return range(_filters.size()).map(func(i): return [_filters[i].cutoff_hz, _levels[i].volume_db])
