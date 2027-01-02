extends RefCounted

const MixRows := preload("res://src/presentation/mix_rows.gd")

const MUSIC_BUS := "Music"
const STINGER_BUS := "StingerMusic"
const SFX_BUS := "SFX"

# The music in a warning: a little more bass, less of the tune and its edge, so that the warning stands out. The bus carries
# these filters all the time, and one at 0 dB changes nothing, so a warning comes and goes without a step. Not an
# AudioEffectEQ: with every band at 0 dB it is still 1 to 2 dB louder than none.
const WARNING_SHELVES := {
	"warning_bass": {"high": false, "hz": 1350.0, "db": 1.6},
	"warning_tune": {"high": true, "hz": 635.0, "db": -1.55},
	"warning_air": {"high": true, "hz": 6900.0, "db": 2.5},
}

# The gap a fight's music leaves for warnings (mix_rows.gd FIGHT_MIXES, `music_gap`): one shelf lowers all above its
# lower edge, the other gives it back above the upper one.
const GAP_SHELVES := ["gap_from", "gap_to"]

const LPF_REST_HZ := 20500.0
const LPF_SLOW_HZ := 2500.0
const LPF_CLOSED_HZ := 2800.0

const HPF_REST_HZ := 20.0
const HPF_BUILD_MAX_HZ := 320.0

const GLIDE_DOWN_S := 0.08
const GLIDE_UP_S := 0.45

const REVERB_ROOM_SIZE := 0.35
const REVERB_DAMPING := 0.6
const REVERB_WET := 0.14
const REVERB_DRY := 0.92

var _music_idx := -1
var _lpf_idx := -1
var _hpf_idx := -1
var _warning_shelves := {}
var _gap_shelves: Array[AudioEffectFilter] = []
var _gap_row := {}
var _gap_share := 0.0
# How far the gap has opened for a warning, 0 to 1, and how long ago the last one began.
var _gap_warned := 0.0
var _gap_age := INF
var _lpf: AudioEffectLowPassFilter
var _hpf: AudioEffectHighPassFilter
var _kick: AudioEffectLowShelfFilter
var _kick_row := {}
# The stems of a recorded band that a hit pushes back, each by its share of the whole.
var _kick_stems: Array[AudioEffectAmplify] = []
var _kick_shares: Array[float] = []
# The drums over their kick.
var _kick_drums: AudioEffectHighShelfFilter
var _kick_drums_share := 0.0
var _kick_db := 0.0
var _kick_on_stems := false
var _kick_age := INF
var _dip_age := INF
var _open_hz := LPF_REST_HZ
var _was_low := false
var _low_age := INF

var _stinger_idx := -1
var _reverb: AudioEffectReverb

var warned := 0.0
var lpf_hz := LPF_REST_HZ
var hpf_hz := HPF_REST_HZ
var _dirty := true


func setup() -> void:
	_music_idx = AudioServer.get_bus_index(MUSIC_BUS)
	if _music_idx >= 0:
		_lpf_idx = _ensure_effect(_music_idx, func(e): return e is AudioEffectLowPassFilter, func(): return AudioEffectLowPassFilter.new())
		_hpf_idx = _ensure_effect(_music_idx, func(e): return e is AudioEffectHighPassFilter, func(): return AudioEffectHighPassFilter.new())
		_kick = _shelf("kick", false) as AudioEffectLowShelfFilter
		for name: String in WARNING_SHELVES:
			_warning_shelves[name] = _shelf(name, WARNING_SHELVES[name]["high"])
			_warning_shelves[name].cutoff_hz = WARNING_SHELVES[name]["hz"]
		_gap_shelves.assign(GAP_SHELVES.map(func(name): return _shelf(name, true)))
		_lpf = AudioServer.get_bus_effect(_music_idx, _lpf_idx) as AudioEffectLowPassFilter
		_hpf = AudioServer.get_bus_effect(_music_idx, _hpf_idx) as AudioEffectHighPassFilter
	_ensure_stinger_bus()
	reset()


# `row`: the hit's row of the mix, with the shares of the stems' buses. Those are made after setup().
func setup_stems(row: Dictionary) -> void:
	var shares: Dictionary = row["stems"]
	_kick_stems.clear()
	_kick_shares.clear()
	for bus: String in shares:
		var idx := AudioServer.get_bus_index(bus)
		if idx < 0:
			continue
		var at := _ensure_effect(idx, func(e: AudioEffect) -> bool: return e is AudioEffectAmplify, func() -> AudioEffect: return AudioEffectAmplify.new())
		_kick_stems.append(AudioServer.get_bus_effect(idx, at) as AudioEffectAmplify)
		_kick_shares.append(float(shares[bus]))
	var drums: Dictionary = row["drums"]
	var drums_bus := AudioServer.get_bus_index(String(drums["bus"]))
	if drums_bus >= 0:
		var at := _ensure_effect(drums_bus, func(e: AudioEffect) -> bool: return e is AudioEffectHighShelfFilter, func() -> AudioEffect: return AudioEffectHighShelfFilter.new())
		_kick_drums = AudioServer.get_bus_effect(drums_bus, at) as AudioEffectHighShelfFilter
		_kick_drums.cutoff_hz = float(drums["hz"])
		_kick_drums_share = float(drums["share"])
	_kick_on_stems = true
	_kick_level(0.0)


func _ensure_stinger_bus() -> void:
	_stinger_idx = AudioServer.get_bus_index(STINGER_BUS)
	if _stinger_idx < 0:
		AudioServer.add_bus()
		_stinger_idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_stinger_idx, STINGER_BUS)
	var send_target := SFX_BUS if AudioServer.get_bus_index(SFX_BUS) >= 0 else "Master"
	AudioServer.set_bus_send(_stinger_idx, send_target)
	AudioServer.set_bus_volume_db(_stinger_idx, 0.0)
	var rev_idx := _ensure_effect(_stinger_idx, func(e): return e is AudioEffectReverb, func(): return AudioEffectReverb.new())
	_reverb = AudioServer.get_bus_effect(_stinger_idx, rev_idx) as AudioEffectReverb
	_reverb.room_size = REVERB_ROOM_SIZE
	_reverb.damping = REVERB_DAMPING
	_reverb.wet = REVERB_WET
	_reverb.dry = REVERB_DRY


# The music bus has several shelves, so each is known by its name.
func _shelf(name: String, high: bool) -> AudioEffectFilter:
	var made := func() -> AudioEffectFilter:
		var shelf: AudioEffectFilter = AudioEffectHighShelfFilter.new() if high else AudioEffectLowShelfFilter.new()
		shelf.resource_name = name
		return shelf
	return AudioServer.get_bus_effect(_music_idx, _ensure_effect(_music_idx, func(e): return e.resource_name == name, made))


static func _ensure_effect(bus_idx: int, match_fn: Callable, factory: Callable) -> int:
	for i in AudioServer.get_bus_effect_count(bus_idx):
		if match_fn.call(AudioServer.get_bus_effect(bus_idx, i)):
			return i
	var idx := AudioServer.get_bus_effect_count(bus_idx)
	AudioServer.add_bus_effect(bus_idx, factory.call())
	return idx


func reset() -> void:
	warned = 0.0
	lpf_hz = LPF_REST_HZ
	hpf_hz = HPF_REST_HZ
	_kick_age = INF
	_kick_level(0.0)
	_gap_age = INF
	_gap_warned = 0.0
	_gap_level()
	_dip_age = INF
	_open_hz = LPF_REST_HZ
	_was_low = false
	_low_age = INF
	_dirty = true
	_apply()


# Opens a hole in the music for a hit (mix_rows.gd FIGHT_MIXES, `kick`), `strength` 0 to 1 deep. It opens at once, with
# the hit's first sample; step_moments() closes it. A hit within gap_s of the last one gets none, so a flurry never holds
# it open. Only a clearly harder one does, or a light blow would take the room of the heavy one behind it.
func kick(row: Dictionary, strength := 1.0, on_stems := false) -> bool:
	if _kick == null:
		return false
	var db := lerpf(float(row["least_db"]), float(row["db"]), strength)
	if _kick_age < float(row["gap_s"]) and db > _kick_db - float(row["deeper_db"]):
		return false
	_kick_level(0.0)
	_kick_row = row
	_kick_age = 0.0
	_kick_db = db
	_kick_on_stems = on_stems and not _kick_stems.is_empty()
	_kick.cutoff_hz = float(row["hz"])
	_kick_level(db)
	return true


# `share` 1 is the whole gap, 0 or an empty row none.
func set_gap(row: Dictionary, share: float) -> void:
	_gap_row = row
	_gap_share = share
	_gap_level()


# A warning of an attack begins: the gap opens for it, before the fight's own mix is in too.
func warn_gap() -> void:
	_gap_age = 0.0


func _gap_level() -> void:
	if _gap_shelves.is_empty():
		return
	var rest := float(_gap_row.get("db", 0.0)) * _gap_share
	var db := lerpf(rest, float(_gap_row.get("warned_db", rest)), _gap_warned)
	_gap_shelves[0].cutoff_hz = float(_gap_row.get("from_hz", 1000.0))
	_gap_shelves[1].cutoff_hz = float(_gap_row.get("to_hz", 6000.0))
	_gap_shelves[0].gain = shelf_gain(db)
	_gap_shelves[1].gain = shelf_gain(-db)


func _step_gap(delta: float) -> void:
	if is_inf(_gap_age):
		return
	_gap_age += delta
	var held := _gap_age <= float(_gap_row.get("hold_s", 0.0))
	_gap_warned = move_toward(_gap_warned, 1.0 if held else 0.0, delta / float(_gap_row.get("open_s" if held else "back_s", 1.0)))
	_gap_level()
	if not held and _gap_warned == 0.0:
		_gap_age = INF


# Every frame, in real time: step() comes too seldom in a crowded fight for what must sit on a blow.
func step_moments(delta: float) -> void:
	_step_kick(delta)
	_step_gap(delta)
	_step_dip(delta)


func _step_kick(delta: float) -> void:
	if is_inf(_kick_age):
		return
	_kick_age += delta
	var back := (_kick_age - float(_kick_row["hold_s"])) / float(_kick_row["back_s"])
	_kick_level(_kick_db * clampf(1.0 - back, 0.0, 1.0))
	if back >= 1.0 and _kick_age >= float(_kick_row["gap_s"]):
		_kick_age = INF


# The filters stay on their buses at 0 dB, where they change nothing: switching one on mid-play would click.
func _kick_level(db: float) -> void:
	if _kick_on_stems:
		for i in _kick_stems.size():
			_kick_stems[i].volume_db = db * _kick_shares[i]
		if _kick_drums != null:
			_kick_drums.gain = shelf_gain(db * _kick_drums_share)
	elif _kick != null:
		_kick.gain = shelf_gain(db)


# The engine's shelves apply their gain twice: 0.5 is 12 dB down, not 6.
static func shelf_gain(db: float) -> float:
	return db_to_linear(db * 0.5)


func _step_dip(delta: float) -> void:
	if is_inf(_dip_age):
		return
	_dip_age += delta
	var row: Dictionary = MixRows.LOW_HEALTH["moment"]
	var back := (_dip_age - float(row["hold_s"])) / float(row["back_s"])
	var deep := minf(float(row["hz"]), _open_hz)
	_glide_lpf(deep * pow(_open_hz / deep, clampf(back, 0.0, 1.0)), delta)
	_apply()
	if back >= 1.0:
		_dip_age = INF


func _glide_lpf(want: float, dt: float) -> void:
	lpf_hz = _glide_hz(lpf_hz, want, dt, GLIDE_DOWN_S if want < lpf_hz else GLIDE_UP_S)


# Falling to low health closes the music for a moment; health back above the line opens it at once.
func _tend_low_health(low: bool, dt: float) -> void:
	_low_age += dt
	if low and not _was_low and _low_age >= float(MixRows.LOW_HEALTH["gap_s"]):
		_dip_age = 0.0
		_low_age = 0.0
	elif not low:
		_dip_age = INF
	_was_low = low


## Whether falling to low health now would close the music.
func closes_when_low() -> bool:
	return not _was_low and _low_age >= float(MixRows.LOW_HEALTH["gap_s"])


func step(delta: float, state: Dictionary) -> void:
	if _music_idx < 0 or _lpf == null or _hpf == null:
		return
	var dt := maxf(delta, 0.0)
	var prev_warned := warned
	var prev_lpf := lpf_hz
	var prev_hpf := hpf_hz

	var want_warned := 1.0 if bool(state.get("focus", false)) else 0.0
	warned = move_toward(warned, want_warned, dt / (GLIDE_DOWN_S if want_warned > warned else GLIDE_UP_S))

	_tend_low_health(bool(state.get("low_hull", false)), dt)
	var want_lpf := LPF_REST_HZ
	if bool(state.get("slowed", false)):
		want_lpf = minf(want_lpf, LPF_SLOW_HZ)
	var closed := clampf(float(state.get("closed", 0.0)), 0.0, 1.0)
	want_lpf = minf(want_lpf, LPF_REST_HZ * pow(LPF_CLOSED_HZ / LPF_REST_HZ, closed))
	_open_hz = want_lpf
	if is_inf(_dip_age):
		_glide_lpf(want_lpf, dt)

	var tension := clampf(float(state.get("build_tension", 0.0)), 0.0, 1.0)
	var want_hpf := lerpf(HPF_REST_HZ, HPF_BUILD_MAX_HZ, tension)
	var hpf_time := GLIDE_UP_S if want_hpf > hpf_hz else GLIDE_DOWN_S
	hpf_hz = _glide_hz(hpf_hz, want_hpf, dt, hpf_time)

	if _dirty or not is_equal_approx(warned, prev_warned) or not is_equal_approx(lpf_hz, prev_lpf) or not is_equal_approx(hpf_hz, prev_hpf):
		_apply()


static func _glide_hz(now: float, want: float, dt: float, duration: float) -> float:
	if dt <= 0.0 or is_equal_approx(now, want):
		return now
	var log_span := log(LPF_REST_HZ) - log(HPF_REST_HZ)
	var step_log := (log_span / maxf(duration, 0.001)) * dt
	var target_log := log(maxf(want, 1.0))
	var next_log := move_toward(log(maxf(now, 1.0)), target_log, step_log)
	if is_equal_approx(next_log, target_log):
		return want
	return exp(next_log)


func _apply() -> void:
	_dirty = false
	if _music_idx < 0:
		return
	for name: String in _warning_shelves:
		_warning_shelves[name].gain = shelf_gain(WARNING_SHELVES[name]["db"] * warned)
	if _lpf != null:
		_lpf.cutoff_hz = clampf(lpf_hz, 20.0, LPF_REST_HZ)
		AudioServer.set_bus_effect_enabled(_music_idx, _lpf_idx, lpf_hz < LPF_REST_HZ - 100.0)
	if _hpf != null:
		_hpf.cutoff_hz = clampf(hpf_hz, HPF_REST_HZ, 2000.0)
		AudioServer.set_bus_effect_enabled(_music_idx, _hpf_idx, hpf_hz > HPF_REST_HZ + 5.0)


func snapshot() -> Dictionary:
	return {
		"warned": warned,
		"warning_db": _warning_shelves.values().map(func(shelf): return linear_to_db(shelf.gain) * 2.0),
		"gap_db": _gap_shelves.map(func(shelf): return linear_to_db(shelf.gain) * 2.0),
		"lpf_hz": _lpf.cutoff_hz if _lpf != null else LPF_REST_HZ,
		"lpf_enabled": _music_idx >= 0 and _lpf_idx >= 0 and AudioServer.is_bus_effect_enabled(_music_idx, _lpf_idx),
		"hpf_hz": _hpf.cutoff_hz if _hpf != null else HPF_REST_HZ,
		"hpf_enabled": _music_idx >= 0 and _hpf_idx >= 0 and AudioServer.is_bus_effect_enabled(_music_idx, _hpf_idx),
		"kick_db": linear_to_db(_kick.gain) * 2.0 if _kick != null else 0.0,
		"drums_db": linear_to_db(_kick_drums.gain) * 2.0 if _kick_drums != null else 0.0,
		"stems_db": _kick_stems.map(func(stem: AudioEffectAmplify) -> float: return stem.volume_db),
		"stinger_bus": STINGER_BUS,
		"stinger_send": AudioServer.get_bus_send(_stinger_idx) if _stinger_idx >= 0 else "",
		"stinger_reverb": _reverb != null,
	}
