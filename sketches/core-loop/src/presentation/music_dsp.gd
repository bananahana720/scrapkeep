extends RefCounted

const MUSIC_BUS := "Music"
const STINGER_BUS := "StingerMusic"
const SFX_BUS := "SFX"

const EQ_BAND_1K := 3
const EQ_BAND_3K2 := 4
const EQ_1K_WARNING_DB := -2.5
const EQ_3K2_WARNING_DB := -4.0

const LPF_REST_HZ := 20500.0
const LPF_SLOW_HZ := 2500.0
const LPF_LOW_HULL_HZ := 700.0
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
var _eq_idx := -1
var _lpf_idx := -1
var _hpf_idx := -1
var _eq: AudioEffectEQ6
var _lpf: AudioEffectLowPassFilter
var _hpf: AudioEffectHighPassFilter
var _kick: AudioEffectLowShelfFilter
var _kick_row := {}
var _kick_age := INF

var _stinger_idx := -1
var _reverb: AudioEffectReverb

var eq_amount := 0.0
var lpf_hz := LPF_REST_HZ
var hpf_hz := HPF_REST_HZ
var _dirty := true


func setup() -> void:
	_music_idx = AudioServer.get_bus_index(MUSIC_BUS)
	if _music_idx >= 0:
		_eq_idx = _ensure_effect(_music_idx, func(e): return e is AudioEffectEQ6, func(): return AudioEffectEQ6.new())
		_lpf_idx = _ensure_effect(_music_idx, func(e): return e is AudioEffectLowPassFilter, func(): return AudioEffectLowPassFilter.new())
		_hpf_idx = _ensure_effect(_music_idx, func(e): return e is AudioEffectHighPassFilter, func(): return AudioEffectHighPassFilter.new())
		var kick_idx := _ensure_effect(_music_idx, func(e): return e is AudioEffectLowShelfFilter, func(): return AudioEffectLowShelfFilter.new())
		_kick = AudioServer.get_bus_effect(_music_idx, kick_idx) as AudioEffectLowShelfFilter
		_eq = AudioServer.get_bus_effect(_music_idx, _eq_idx) as AudioEffectEQ6
		_lpf = AudioServer.get_bus_effect(_music_idx, _lpf_idx) as AudioEffectLowPassFilter
		_hpf = AudioServer.get_bus_effect(_music_idx, _hpf_idx) as AudioEffectHighPassFilter
	_ensure_stinger_bus()
	reset()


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


static func _ensure_effect(bus_idx: int, match_fn: Callable, factory: Callable) -> int:
	for i in AudioServer.get_bus_effect_count(bus_idx):
		if match_fn.call(AudioServer.get_bus_effect(bus_idx, i)):
			return i
	var idx := AudioServer.get_bus_effect_count(bus_idx)
	AudioServer.add_bus_effect(bus_idx, factory.call())
	return idx


func reset() -> void:
	eq_amount = 0.0
	lpf_hz = LPF_REST_HZ
	hpf_hz = HPF_REST_HZ
	_kick_age = INF
	_kick_level(0.0)
	_dirty = true
	_apply()


# Opens a hole in the music's lows for a hit (mix_rows.gd FIGHT_MIXES, `kick`). It opens at once, with the hit's
# first sample; step_kick() closes it. A hit within gap_s of the last one gets none, so a flurry never holds it open.
func kick(row: Dictionary) -> bool:
	if _kick == null or _kick_age < float(row["gap_s"]):
		return false
	_kick_row = row
	_kick_age = 0.0
	_kick.cutoff_hz = float(row["hz"])
	_kick_level(float(row["db"]))
	return true


func step_kick(delta: float) -> void:
	if is_inf(_kick_age):
		return
	_kick_age += delta
	var back := (_kick_age - float(_kick_row["hold_s"])) / float(_kick_row["back_s"])
	_kick_level(float(_kick_row["db"]) * clampf(1.0 - back, 0.0, 1.0))
	if back >= 1.0 and _kick_age >= float(_kick_row["gap_s"]):
		_kick_age = INF


# The filter stays on the bus at 0 dB, where it changes nothing: switching it on mid-play would click.
func _kick_level(db: float) -> void:
	if _kick != null:
		_kick.gain = shelf_gain(db)


# The engine's shelves apply their gain twice: 0.5 is 12 dB down, not 6.
static func shelf_gain(db: float) -> float:
	return db_to_linear(db * 0.5)


func step(delta: float, state: Dictionary) -> void:
	if _music_idx < 0 or _eq == null or _lpf == null or _hpf == null:
		return
	var dt := maxf(delta, 0.0)
	var prev_eq := eq_amount
	var prev_lpf := lpf_hz
	var prev_hpf := hpf_hz

	var want_eq := 1.0 if bool(state.get("focus", false)) else 0.0
	var eq_rate := (1.0 / GLIDE_DOWN_S) if want_eq > eq_amount else (1.0 / GLIDE_UP_S)
	eq_amount = move_toward(eq_amount, want_eq, dt * eq_rate)

	var want_lpf := LPF_REST_HZ
	if bool(state.get("low_hull", false)):
		want_lpf = minf(want_lpf, LPF_LOW_HULL_HZ)
	if bool(state.get("slowed", false)):
		want_lpf = minf(want_lpf, LPF_SLOW_HZ)
	var closed := clampf(float(state.get("closed", 0.0)), 0.0, 1.0)
	want_lpf = minf(want_lpf, LPF_REST_HZ * pow(LPF_CLOSED_HZ / LPF_REST_HZ, closed))
	var lpf_time := GLIDE_DOWN_S if want_lpf < lpf_hz else GLIDE_UP_S
	lpf_hz = _glide_hz(lpf_hz, want_lpf, dt, lpf_time)

	var tension := clampf(float(state.get("build_tension", 0.0)), 0.0, 1.0)
	var want_hpf := lerpf(HPF_REST_HZ, HPF_BUILD_MAX_HZ, tension)
	var hpf_time := GLIDE_UP_S if want_hpf > hpf_hz else GLIDE_DOWN_S
	hpf_hz = _glide_hz(hpf_hz, want_hpf, dt, hpf_time)

	if _dirty or not is_equal_approx(eq_amount, prev_eq) or not is_equal_approx(lpf_hz, prev_lpf) or not is_equal_approx(hpf_hz, prev_hpf):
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
	if _eq != null:
		for band in 6:
			_eq.set_band_gain_db(band, 0.0)
		_eq.set_band_gain_db(EQ_BAND_1K, EQ_1K_WARNING_DB * eq_amount)
		_eq.set_band_gain_db(EQ_BAND_3K2, EQ_3K2_WARNING_DB * eq_amount)
		AudioServer.set_bus_effect_enabled(_music_idx, _eq_idx, eq_amount > 0.005)
	if _lpf != null:
		_lpf.cutoff_hz = clampf(lpf_hz, 20.0, LPF_REST_HZ)
		AudioServer.set_bus_effect_enabled(_music_idx, _lpf_idx, lpf_hz < LPF_REST_HZ - 100.0)
	if _hpf != null:
		_hpf.cutoff_hz = clampf(hpf_hz, HPF_REST_HZ, 2000.0)
		AudioServer.set_bus_effect_enabled(_music_idx, _hpf_idx, hpf_hz > HPF_REST_HZ + 5.0)


func snapshot() -> Dictionary:
	return {
		"eq_amount": eq_amount,
		"eq_1k_db": _eq.get_band_gain_db(EQ_BAND_1K) if _eq != null else 0.0,
		"eq_3k2_db": _eq.get_band_gain_db(EQ_BAND_3K2) if _eq != null else 0.0,
		"eq_enabled": _music_idx >= 0 and _eq_idx >= 0 and AudioServer.is_bus_effect_enabled(_music_idx, _eq_idx),
		"lpf_hz": _lpf.cutoff_hz if _lpf != null else LPF_REST_HZ,
		"lpf_enabled": _music_idx >= 0 and _lpf_idx >= 0 and AudioServer.is_bus_effect_enabled(_music_idx, _lpf_idx),
		"hpf_hz": _hpf.cutoff_hz if _hpf != null else HPF_REST_HZ,
		"hpf_enabled": _music_idx >= 0 and _hpf_idx >= 0 and AudioServer.is_bus_effect_enabled(_music_idx, _hpf_idx),
		"kick_db": linear_to_db(_kick.gain) * 2.0 if _kick != null else 0.0,
		"stinger_bus": STINGER_BUS,
		"stinger_send": AudioServer.get_bus_send(_stinger_idx) if _stinger_idx >= 0 else "",
		"stinger_reverb": _reverb != null,
	}
